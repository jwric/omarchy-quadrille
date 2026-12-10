#!/usr/bin/env python3
"""Compare stock Omarchy with itself, to see what an update moved under the clones.

A clone is a copy of a stock plugin, restyled, so an update changes stock and leaves
the copy behind. This extracts two cached packages, and for every clone finds the
stock plugin it was cloned from (manifest `omarchy.clonedFrom`) and reports what stock
changed there, whether carrying that change over merges cleanly, and which IPC
functions and commands stock gained or lost.

    stock_audit.py extract VERSION          unpack omarchy + omarchy-settings VERSION
    stock_audit.py report OLD NEW           the whole audit, as a table
    stock_audit.py diff OLD NEW ID          stock's own change in the plugin ID clones
    stock_audit.py merge OLD NEW ID OUTDIR  three-way merge of each clone file into OUTDIR
                                            (conflict markers kept: `ours` is the clone)
    stock_audit.py ipc OLD NEW              IPC targets and functions, stock and clones
    stock_audit.py removed OLD NEW          shared stock API that went away and a clone still names

VERSION is a pacman version as in /var/cache/pacman/pkg (`4.5.0-3`, `4.6.1-1`), or
`installed` for /usr/share/omarchy. Trees go to ~/.cache/quadrille-stock/VERSION.
Keep the previous package in the pacman cache before updating; this needs it.
Nothing here touches the repo or the session.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
PLUGINS = HERE.parents[1]
CACHE = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "quadrille-stock"
PKGS = Path("/var/cache/pacman/pkg")
SOURCE_SUFFIXES = {".qml", ".js", ".py", ".sh", ".json"}


def tree(version):
    """The unpacked /usr/share/omarchy of VERSION, extracting it first if needed."""
    if version == "installed":
        return Path("/usr/share/omarchy")
    root = CACHE / version
    if (root / "usr/share/omarchy/shell").is_dir():
        return root / "usr/share/omarchy"
    found = False
    for name in ("omarchy", "omarchy-settings"):
        pkgs = sorted(PKGS.glob(f"{name}-{version}-*.pkg.tar.zst"))
        if not pkgs:
            if name == "omarchy":
                sys.exit(f"no {name}-{version}-*.pkg.tar.zst in {PKGS}")
            continue
        root.mkdir(parents=True, exist_ok=True)
        subprocess.run(["tar", "-C", str(root), "-xf", str(pkgs[-1]), "--zstd"],
                       check=True, stderr=subprocess.DEVNULL)
        found = True
    if not found:
        sys.exit(f"nothing to extract for {version}")
    return root / "usr/share/omarchy"


def stock_dirs(shell):
    """Plugin id -> its directory under shell/plugins, from the manifests."""
    out = {}
    for manifest in (shell / "plugins").rglob("manifest.json"):
        try:
            out[json.loads(manifest.read_text())["id"]] = manifest.parent
        except (ValueError, KeyError):
            pass
    return out


# A clone that does not say what it copies, because saying it would change how the shell
# treats it: the bar is chosen by `bar.id` in shell.json, not swapped in for a stock id.
UNSAID = {"quadrille.bar": "omarchy.bar"}


def clones():
    """Clone id -> (directory, stock id it was cloned from)."""
    out = {}
    for d in sorted(PLUGINS.glob("quadrille.*")):
        try:
            cf = json.loads((d / "manifest.json").read_text()).get("omarchy", {}).get("clonedFrom")
        except (OSError, ValueError):
            cf = None
        cf = cf or UNSAID.get(d.name)
        if cf:
            out[d.name] = (d, cf)
    return out


def clone_files(d):
    return sorted(p.relative_to(d) for p in d.rglob("*")
                  if p.is_file() and not p.is_symlink() and p.suffix in SOURCE_SUFFIXES
                  and "Q" not in p.relative_to(d).parts[:1])


def merge(ours, old, new):
    """Text of the three-way merge and its number of conflicts."""
    with tempfile.NamedTemporaryFile("w", suffix=ours.suffix) as tmp:
        tmp.write(ours.read_text())
        tmp.flush()
        r = subprocess.run(["git", "merge-file", "-p", "--diff3", tmp.name, str(old), str(new)],
                           capture_output=True, text=True)
    return r.stdout, r.returncode


def same(a, b):
    return a.read_bytes() == b.read_bytes()


def cmd_report(old_v, new_v):
    old, new = tree(old_v), tree(new_v)
    so, sn = old / "shell", new / "shell"
    do, dn = stock_dirs(so), stock_dirs(sn)
    print(f"== stock {old_v} -> {new_v}: shell files changed, added, removed")
    changed = added = removed = 0
    for p in sorted(sn.rglob("*")):
        if p.is_file():
            q = so / p.relative_to(sn)
            if not q.exists():
                added += 1
                print(f"  added    {p.relative_to(sn)}")
            elif not same(p, q):
                changed += 1
    for p in sorted(so.rglob("*")):
        if p.is_file() and not (sn / p.relative_to(so)).exists():
            removed += 1
            print(f"  removed  {p.relative_to(so)}")
    print(f"  ({changed} changed, {added} added, {removed} removed)")

    print("\n== clones: stock files they copy that changed (conflicts of a three-way merge)")
    for cid, (d, sid) in clones().items():
        if sid not in dn:
            print(f"  {cid}: stock {sid} no longer exists in {new_v}")
            continue
        for rel in clone_files(d):
            o, n = do.get(sid, Path("/nonexistent")) / rel, dn[sid] / rel
            if o.exists() and n.exists():
                if same(o, n):
                    continue
                _, conflicts = merge(d / rel, o, n)
                print(f"  {cid}/{rel}: changed, {conflicts} conflicts")
            elif o.exists() != n.exists():
                print(f"  {cid}/{rel}: {'removed' if o.exists() else 'added'} in stock")

    print("\n== commands the repo calls that stock's bin lacks")
    bins = {p.name for p in (new / "bin").iterdir()} | {p.name for p in Path("/usr/bin").glob("omarchy*")}
    gone = {p.name for p in (old / "bin").iterdir()} - bins
    root = PLUGINS.parent
    called = {}
    for p in root.rglob("*"):
        if p.is_file() and p.suffix in SOURCE_SUFFIXES | {".rs", ".toml", ".desktop"} \
                and ".git" not in p.parts and "target" not in p.parts and p.name != "NOTES.md":
            for m in re.findall(r"\bomarchy-[a-z0-9]+(?:-[a-z0-9]+)*", p.read_text(errors="ignore")):
                called.setdefault(m, p.relative_to(root))
    for cmd, where in sorted(called.items()):
        if cmd in gone:
            print(f"  REMOVED in {new_v}: {cmd}  (first seen in {where})")
    print("  (a name that is not removed but is absent from bin is an id or a namespace, not a call)")

    print()
    cmd_ipc(old_v, new_v)
    print()
    cmd_removed(old_v, new_v)


def declared(shell, rels):
    """Names a stock file declares: properties, functions, signals, and what sits in a qmldir."""
    names = set()
    for rel in rels:
        base = shell / rel
        files = [base] if base.is_file() else list(base.rglob("*.qml")) + list(base.rglob("*.js"))
        for f in files:
            t = f.read_text(errors="ignore")
            names.update(re.findall(r"\bproperty\s+[\w.<>]+\s+(\w+)", t))
            names.update(re.findall(r"\b(?:function|signal)\s+(\w+)", t))
            names.update(re.findall(r"\bproperty\s+alias\s+(\w+)", t))
    return names


def cmd_removed(old_v, new_v):
    """A clone reading a property stock no longer has gets undefined, not an error."""
    so, sn = tree(old_v) / "shell", tree(new_v) / "shell"
    shared = ["Commons", "Ui", "services", "shell.qml", "plugins/bar/Bar.qml"]
    gone = {n for n in declared(so, shared) - declared(sn, shared) if len(n) >= 5}
    # A name another stock file still declares anywhere is not gone, only moved.
    gone -= declared(sn, ["plugins", "Commons", "Ui", "services", "shell.qml"])
    # A clone that copied the declaration keeps it working, as dead logic; one that only
    # shares the name (focusedScreen) never read stock's. The hit says which.
    own = declared(PLUGINS, [d.name for d in PLUGINS.glob("quadrille.*")])
    print(f"== shared stock API declared in {old_v} and nowhere in {new_v}, still named by a clone")
    hits = 0
    for p in sorted(PLUGINS.glob("quadrille.*/**/*")):
        if not p.is_file() or p.is_symlink() or p.suffix not in {".qml", ".js"}:
            continue
        for no, line in enumerate(p.read_text(errors="ignore").splitlines(), 1):
            if line.lstrip().startswith("//"):
                continue
            for name in sorted(gone):
                if re.search(rf"\b{name}\b", line):
                    hits += 1
                    note = "  (the clone declares it too)" if name in own else ""
                    print(f"  {p.relative_to(PLUGINS)}:{no}: {name}{note}")
    if not hits:
        print("  none")


def scan_ipc(root):
    out = {}
    for p in Path(root).rglob("*.qml"):
        t = p.read_text(errors="ignore")
        for m in re.finditer(r"(?:IpcHandler|ShellIpc)\s*\{", t):
            i, depth = m.end(), 1
            while i < len(t) and depth:
                depth += (t[i] == "{") - (t[i] == "}")
                i += 1
            body = t[m.end():i]
            target = re.search(r'target:\s*"([^"]+)"', body)
            if target:
                out.setdefault(target.group(1), set()).update(re.findall(r"\bfunction\s+(\w+)\s*\(", body))
    return out


def cmd_ipc(old_v, new_v):
    old, new = scan_ipc(tree(old_v) / "shell"), scan_ipc(tree(new_v) / "shell")
    ours = scan_ipc(PLUGINS)
    print(f"== IPC: stock {old_v} -> {new_v}")
    for t in sorted(new):
        if t not in old:
            print(f"  new target {t}: {sorted(new[t])}")
        elif new[t] - old[t] or old[t] - new[t]:
            print(f"  {t}: gained {sorted(new[t] - old[t])} lost {sorted(old[t] - new[t])}")
    for t in sorted(set(old) - set(new)):
        print(f"  target removed {t}: {sorted(old[t])}")
    print("== IPC: functions stock declares and a clone of that target does not")
    for t in sorted(new):
        if t in ours and new[t] - ours[t]:
            print(f"  {t}: {sorted(new[t] - ours[t])}")


def cmd_diff(old_v, new_v, cid):
    so, sn = tree(old_v) / "shell", tree(new_v) / "shell"
    sid = clones()[cid][1] if cid in clones() else cid
    do, dn = stock_dirs(so), stock_dirs(sn)
    if sid not in dn:
        sys.exit(f"{sid} is not a stock plugin in {new_v}")
    subprocess.run(["diff", "-ruN", str(do.get(sid, so / "plugins/_none")), str(dn[sid])])
    if sid == "omarchy.bar":
        print("\n(bar widgets and indicators are in the same folder; shared types are `diff -ru` of shell/Ui)")


def cmd_merge(old_v, new_v, cid, outdir):
    so, sn = tree(old_v) / "shell", tree(new_v) / "shell"
    d, sid = clones()[cid]
    do, dn = stock_dirs(so), stock_dirs(sn)
    out = Path(outdir)
    for rel in clone_files(d):
        o, n = do[sid] / rel, dn[sid] / rel
        if not (o.exists() and n.exists()) or same(o, n):
            continue
        text, conflicts = merge(d / rel, o, n)
        (out / rel).parent.mkdir(parents=True, exist_ok=True)
        (out / rel).write_text(text)
        print(f"{out / rel}  ({conflicts} conflicts)")


def main(argv):
    if len(argv) >= 2 and argv[0] == "extract":
        print(tree(argv[1]))
    elif len(argv) == 3 and argv[0] == "report":
        cmd_report(argv[1], argv[2])
    elif len(argv) == 3 and argv[0] == "ipc":
        cmd_ipc(argv[1], argv[2])
    elif len(argv) == 3 and argv[0] == "removed":
        cmd_removed(argv[1], argv[2])
    elif len(argv) == 4 and argv[0] == "diff":
        cmd_diff(*argv[1:])
    elif len(argv) == 5 and argv[0] == "merge":
        cmd_merge(*argv[1:])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
