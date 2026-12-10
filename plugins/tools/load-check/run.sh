#!/bin/bash
# Compile every QML file of the quadrille plugins against the installed stock
# shell, headless (QT_QPA_PLATFORM=offscreen: no window, no compositor, no D-Bus
# name), and print each file that does not compile with the reason.
#
#   plugins/tools/load-check/run.sh                     all plugins
#   plugins/tools/load-check/run.sh quadrille.bar ...   only these
#
# Run it after every Omarchy update: a stock type that was renamed or removed
# (ScreenMoveRemap in 4.6) makes a clone fail to load, and the shell then falls
# back to the stock widget without saying much. Exits 1 if any file fails.
#
# What it cannot find: a clone that loads and behaves wrongly. For that see
# plugins/tools/stock-audit.sh, which compares stock with itself.
set -u
here=$(cd "$(dirname "$0")" && pwd)
plugins=$(cd "$here/../.." && pwd)
shell=${OMARCHY_PATH:-/usr/share/omarchy}/shell

if [[ $# -gt 0 ]]; then
  want=("$@")
else
  want=()
  for d in "$plugins"/quadrille.*/; do want+=("$(basename "$d")"); done
fi

root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
cp "$here/shell.qml" "$root/"
for d in Commons Ui services; do ln -s "$shell/$d" "$root/$d"; done

# A plugin's own folder is imported by relative path, so each is copied whole
# (links resolved, which is how the shell sees them) under a folder of its own.
# A layer-shell window needs a Wayland backend that does not exist here, so it
# becomes a plain window, as in plugins/tools/offscreen/run.sh, and the
# properties only a layer-shell window has are dropped.
unpanel=(
  -e 's/\bPanelWindow \{/FloatingWindow {/'
  -e '/^\s*(mask: Region|margins) \{$/,/^\s*\}/d'
  -e '/^\s*anchors \{$/{N;/top: true/{:a;N;/\n\s*\}$/!ba;d}}'
  -e '/^\s*(anchors \{ top|WlrLayershell\.|exclusionMode|mask:|screen:)/d'
  -e '/^\s*margins \{/d'
)

mkdir "$root/p"
files=""
for id in "${want[@]}"; do
  [[ -d $plugins/$id ]] || { echo "no such plugin: $id" >&2; exit 2; }
  cp -rL "$plugins/$id" "$root/p/$id"
  while IFS= read -r f; do
    grep -q "PanelWindow\|WlrLayershell" "$f" && sed -E -i "${unpanel[@]}" "$f"
    # The kit is one folder linked into many plugins: it is checked with the first.
    case $f in */Q/*) [[ $id == "${kit_owner:=$id}" ]] || continue ;; esac
    files+="$f"$'\n'
  done < <(find "$root/p/$id" -name '*.qml' | sort)
done

cd "$root"
out=$(env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE QT_QPA_PLATFORM=offscreen \
  OMARCHY_PATH=${OMARCHY_PATH:-/usr/share/omarchy} LC_FILES="$files" \
  timeout -k 2 60 quickshell -p . 2>&1 | sed 's/\x1b\[[0-9;]*m//g')

# Paths in the report are the throwaway copy's; show them as the repo's.
report=$(echo "$out" | sed -E 's/^ *DEBUG qml: ?//' | grep -E "^(FAIL|CHECKED|     )" | sed "s#file://$root/p/#plugins/#; s#$root/p/#plugins/#")
echo "$report" | grep -v '^ *$'
echo "$report" | grep -q "^CHECKED" || { echo "load-check did not finish:"; echo "$out" | tail -20; exit 2; }
echo "$report" | grep -qE "^CHECKED [0-9]+ FAILED 0$"
