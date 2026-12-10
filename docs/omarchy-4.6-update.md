# Omarchy 4.5.0 -> 4.6.1: carrying the clones over

Started 2026-12-10. The shell plugins in `plugins/quadrille.*` are restyled copies of stock
Omarchy plugins. An update changes stock and leaves the copies behind. Last time (4.5, see
`plugins/NOTES.md`, "Omarchy 4.5") nothing failed to load and a lot still broke, so a clean log
proves little. This time the bar clone and the wallpaper clone do fail to load: 4.6 removed
`Ui/ScreenMoveRemap`, and the shell falls back to the stock bar without saying much.

## The goal

Everything the repo installs works on the Omarchy that is installed (4.6.1): it loads, it
answers every IPC call stock answers, it does what the stock plugin does when stock gained a
behaviour a user can reach, and it keeps the quadrille look (whole-pixel grid, Departure Mono,
the kit in `plugins/quadrille.bar/Q/`). It is not a goal to match stock feature for feature:
what the clones left out on purpose (`plugins/NOTES.md`, "Not ported") stays out unless 4.6
makes leaving it out break something.

## The tools (all read-only, none touch the session)

```
python3 -I plugins/tools/stock-audit/stock_audit.py report 4.5.0-3 4.6.1-1      everything below, once
python3 -I plugins/tools/stock-audit/stock_audit.py diff   4.5.0-3 4.6.1-1 quadrille.audio
python3 -I plugins/tools/stock-audit/stock_audit.py merge  4.5.0-3 4.6.1-1 quadrille.audio OUTDIR
python3 -I plugins/tools/stock-audit/stock_audit.py ipc / removed  4.5.0-3 4.6.1-1
plugins/tools/load-check/run.sh [quadrille.audio ...]     compile every QML file against stock 4.6
```

* `diff` is stock's own change (4.5 -> 4.6) in the plugin a clone copies. Read all of it: a
  merge that is clean can still be wrong, and a behaviour change in a function the clone
  copied is silent.
* `merge` writes the three-way merge of each clone file (`ours` = the clone, `base` = stock
  4.5, `theirs` = stock 4.6) with conflict markers, into OUTDIR (use the scratchpad). Resolve
  by hand, keeping the clone's drawing and taking stock's logic; then copy the result over the
  clone's file. Never merge in place.
* `removed` lists shared stock API (Commons, Ui, services, shell.qml, Bar.qml) that 4.5 had and
  4.6 does not, that a clone still names. Reading a removed property gives `undefined`, no error.
* `load-check` is the only test that fails loudly on a missing type. It cannot see a clone that
  loads and misbehaves; the diff reading is for that.
* The stock trees are in `~/.cache/quadrille-stock/{4.5.0-3,4.6.1-1}/usr/share/omarchy/`.

## Rules for every worker

* Own only the files named for your slice. If you need a change elsewhere (the kit in
  `plugins/quadrille.bar/Q/` belongs to the bar-core slice), say so in your report instead.
* No `git add / commit / stash / checkout / reset / restore`. The working tree already holds
  uncommitted work from the 4.5 round (that is the baseline: keep it). Read-only git is fine.
* No windows: nothing that maps a surface on the user's session, no nested compositor, no
  `omarchy-restart-shell`, `omarchy-shell` calls that change state, `omarchy plugin
  enable|disable`, `plugins/install.sh`, sudo or package commands. Verify with
  `load-check`, `plugins/tools/offscreen/run.sh` (offscreen Qt platform) and unit tests.
* Prefer the crates and tools already in the repo over hand-rolled code.
* Work in whole pixels: the clone's geometry comes from `Px` and the grid, never a raw `px`.
* Write a short status entry when you finish, with
  `cat >> docs/omarchy-4.6-update.md <<'EOF' ... EOF` (append, never an editor, since the
  other workers append too): what you changed, what you chose not to port and why, and what
  needs a look on the real session.

## Slices

| slice | owns | stock it copies |
|---|---|---|
| bar-core | `quadrille.bar/{Bar.qml,BarModel.js,Q/}` | `plugins/bar/{Bar.qml,BarModel.js}`, `Ui/PluginBarApi` |
| bar-skins | `quadrille.bar/skins/` | `plugins/bar/widgets/*`, `plugins/bar/indicators/*`, `Ui/Bar*`, `Ui/WidgetButton` |
| background | `quadrille.background/` | `plugins/background`, `services/Background{Intro,Switch}.qml` |
| menu | `quadrille.menu/` | `plugins/menu` |
| image-picker | `quadrille.image-picker/` | `plugins/image-picker` |
| notifications | `quadrille.notifications/` | `plugins/notifications` |
| panels-a | `quadrille.{audio,bluetooth,power,clock,weather}/` | `plugins/panels/*` |
| panels-b | `quadrille.{network,monitor,tailscale}/` | `plugins/panels/*` |
| agents | `quadrille.agents/` | `plugins/agents` |
| services-misc | `quadrille.{lock,idle,clipboard,emojis,reminders,osd,sysmon}/` | `plugins/{lock,services/idle,clipboard,emojis,reminders,osd}` |
| system | `themes/`, `tools/`, `plugins/{install,stock}.sh`, `terminal/`, `fontconfig/`, `layershell/` | `Commons/Color.qml`, `themes/` |

## What 4.6 changed that more than one slice meets

* `Ui/ScreenMoveRemap.qml` is gone, and stock's bar, background and dock dropped their guards.
  Drop ours (bar-core, background).
* The bar's "indicator peek" is gone: `bar.centerSectionRevealHeld`, `centerHoverRevealSuppressed`,
  `setCenterHoverRevealSuppressed`, `barHovered`, `setBarHovered` no longer exist on the bar or on
  the plugin bar API. The indicators reveal on hovering their own zone (`hiddenBlockZone`), and
  `alwaysShow`. The clock and weather popups called `setCenterHoverRevealSuppressed`.
* New API on the plugin bar API: `barHidden`, `sessionLocked`. New: `Ui/PopupMenuRow`, `Ui/HeroButton`,
  `Ui/WheelScroll`, `Ui/EdgeMist`, `Commons/WatchedFile`, `Commons/InputMethodProfile.js`.
* `Commons/Color.qml` gained `warning` and `splash{Foreground,Background,Accent}`; the theme
  loader now resolves every key from the one file.
* The shell gained a startup cover (`startup-cover.qml`, a socket), a shutdown cover, and a
  background switch sequenced around an intro (`BackgroundIntro`, `BackgroundSwitch`): the
  background service is asked for `suspended`, `ready`, `displayedBackground`, `currentBackground`,
  `setBackground(path, false)`, `stillCacheEntry`, `stillPending` (the lock preload).
* New stock plugins the user may have in a layout: `omarchy.mv7plus`, `omarchy.fingerprint`,
  `omarchy.local-models`, `omarchy.camera`. The user's bar has `omarchy.mv7plus`.
* IPC stock gained that a clone of that target lacks: `lock.wake`, `omarchy.clock.resync`,
  `notifications.{expand,invokeAction,probe}`, `omarchy.network.{checkConnectivity,openCaptivePortal}`.

## Status

(Each worker appends below. Newest last.)

- 2026-12-10, setup: `stock_audit.py` and `load-check` written and run. Baseline: 104 QML files, 2
  fail to compile (`quadrille.bar/Bar.qml`, `quadrille.background/Background.qml`, both
  `ScreenMoveRemap is not a type`). 36 clone files copy stock files that changed; 130 stock shell
  files changed in all.

- 2026-12-10, image-picker (`plugins/quadrille.image-picker/ImagePicker.qml` only; `ImagePickerModel.js`
  unchanged; `load-check quadrille.image-picker` exits 0, offscreen render checked for themes, backgrounds
  and the file round-trip).
  * Ported: `{"source":"backgrounds"}` (stock's menu row, `Background.openSelector`, and so the Background
    menu entry all send it; before, the clone opened an empty grid via the stock `list.sh`). The rows come
    from `omarchy-theme-bg-switcher --print-rows`, the highlight from `readlink -f current/background`,
    choosing runs `omarchy-theme-bg-set`; `backgroundMode`, `backgroundRows`, generation counter, in-place
    refresh (lazy thumbnails land behind the open picker, selection kept) and the "no background"
    notification, all with stock's names so the next `merge` stays clean. Themes now open from cached rows
    too (first open waits on `omarchy-theme-switcher --print-rows`, later ones are instant), both through
    `omarchyPath + "/bin/..."` as stock. A theme change drops the cached background rows. The theme intro
    staging (`omarchy-theme-bg-boot-intro --prepare-theme`, 75 ms after the highlight moves) is carried too:
    it was in 4.5 stock but never in the clone, and 4.6 builds the background switch around that intro.
    The grid re-reveals the selection when the row list is replaced (a model reset jumps a GridView to the top).
  * Checked, nothing to do: the `image-selector` IPC target lives in stock `shell.qml` (not the plugin) and
    only forwards to `shell.summon("omarchy.image-picker")`, which `resolveEnabledId` routes to the clone, so
    no handler is missing. Its `preload` finds the picker under the stock id and is a silent no-op for a clone
    (`cancel` falls back to `hide`, so the clone's `close()` runs); no stock 4.6 script calls either.
    `omarchy-menu-images` makes its `selection`/`done` files under `mktemp -d`; the clone writes whatever path
    it is given (verified with a temp dir). `list.sh` (rewritten in python) is still run from
    `$OMARCHY_PATH/shell/plugins/image-picker/` for a summon without rows; same `image<TAB>thumb` output
    (verified). `Commons.Color.imagePicker` still has no `scrim`; the clone reads `image-picker.scrim` from the
    theme via `Color.composed`, which still exists, and the repo themes still state it. `Ui/SizedImage` is not used.
  * Not ported: the carousel's pointer scrub (`createScrubAnchor`, `PointerMoveGate`, scrub band): the clone is
    a grid and does not hover-select; `PreviewHold` and the visible window (thumbnails are 112 x 48 decodes);
    `layer.enabled` tweaks of the mask. Still not ported from before 4.6: deleting a user theme with Delete
    (`omarchy-theme-remove`).
  * Needs a look on the session: the menu's Background row opens the grid with the current
    wallpaper highlighted and Enter changes it with the intro/transition; the first theme open after login
    (waits on the script, no empty card); thumbnails settling while the background grid is open.

- 2026-12-10, background: `quadrille.background/Background.qml` now loads (`load-check` 44 files, 0
  failed) and carries stock's whole 4.5 -> 4.6 diff (three-way merge, one conflict resolved by hand,
  nothing else dropped): `remapGuard` gone; `seenPathSignatures` + the `stat` signature in the size
  probe (`reloadVersion` rises when a file is replaced in place); `panelForScreen`,
  `stillCacheEntry`, `stillPending`, `panel.backgroundFailed`; `incomingReady()`, the 250 ms
  `revealGraceTimer`, `beginReveal`, `maybeFinishTransition` (+ `onReadyChanged`, + the call after
  the reveal ends), layer masks only while a reveal runs; `openSelector` summons
  `omarchy.image-picker` `{"source":"backgrounds"}` (shell.summon, else `omarchy-shell shell summon`),
  `bgSwitchProc` dropped; double clicks through `DesktopClicks` and a second Bottom-layer panel
  while `suspended`. Kept: the graticule at each output's grid, `ready` counting it
  (`pictureReady`/`graticuleReady`), pixel wallpapers never reveal.
  What the shell asks of the service, all provided with stock's meaning: `suspended`, `ready`
  (`ready !== false`, so a missing one would pass silently), `displayedBackground`,
  `currentBackground`, `nativeSizes[path]` ({width,height,signature}, read by BackgroundIntro for the
  cover decode size), `setBackground(path, instant)` (BackgroundSwitch), `setPendingTheme` /
  `applyPendingTheme` (`shell applyTheme`), `stillCacheEntry` / `stillPending` (lock), and the
  `background` IPC target (unchanged in 4.6: refresh/set/setInstant/setSuspended/transition/
  themeTransition/prepare).
  Deliberate difference: while a panel draws the graticule `stillCacheEntry` is null and
  `stillPending` false, since `base` decodes nothing there; claiming a shared decode would make the
  lock skip its own preload and show no wallpaper on its first frame. Also fixed
  `hyprlandSession` (`!== ""` was true with the variable unset, leaving `monitor` null and `ready`
  false for ever off Hyprland; the offscreen harness hit it).
  Checked: `load-check quadrille.background`; node `wallpaper-test`, `physical-test`,
  `aperture/*-test` all pass (none exercise this file); an offscreen run of Background.qml
  (`offscreen/run.sh`, plain windows) walked graticule -> photo (reveal, finish) -> graticule, a
  `suspended` toggle, and `stillCacheEntry`/`stillPending` for both kinds.
  Not ported: nothing from the diff. Needs the real session: the startup cover and a theme switch
  with and without an intro (BackgroundIntro/BackgroundSwitch drive `ready`, `suspended`,
  `setBackground(still, true)`; the shader and the grim check cannot run offscreen); lock first
  frame on a graticule theme and on a photo; double click on the desktop (left: picker with
  backgrounds, right: themes) and over a playing video. Needs another slice: the clone
  `quadrille.image-picker` handles `source: "themes"` only, so `{"source":"backgrounds"}` (the
  desktop double click, stock `ImagePicker.qml` line ~752) opens it with the plain directory
  list and no way to set the choice (image-picker slice).

- 2026-12-10, services-misc (lock, idle, clipboard, emojis, reminders, osd, sysmon). `load-check` on all
  seven: 50 files, 0 fail. Clipboard, emojis, reminders, osd and a LockView wrapper render offscreen
  (PNGs read). No node tests exist for these plugins.
  * **lock**: the clone's `Service.qml` was a stale pre-4.5 stock copy (no `FingerprintModel.js`), so
    the 8 conflicts were not worth resolving: it is now stock 4.6.1's file verbatim, plus
    `FingerprintModel.js` beside it. That brings `lock.wake`, `publishSessionLocked` (the shell's
    `sessionLocked`), the fingerprint pause/retry logic and the wallpaper preload. The preload asks the
    background service (`shell.serviceFor("omarchy.background")`, resolved to the clone) for
    `stillCacheEntry`/`stillPending` behind `typeof ... === "function"`, so `quadrille.background` may
    leave them out and the stock hidden preload stands (this view draws no wallpaper, so the preload is
    only RAM). `LockView.qml` gained the properties the service now assigns (`videoPosterPath`,
    `backgroundVersionPrefix`, `wallpaperDecodeSize`, `fingerprintUnavailable`; without them the
    service fails to load) and draws an unreachable reader as `READER UNAVAILABLE` in alarm. Not
    ported: stock's shake on a wrong password (the kit has no animation). `lock-nested-test.sh` now also
    copies `FingerprintModel.js`; its source substitutions were dry-run against the new Service.
    NEEDS `plugins/tools/lock-nested-test.sh` before anyone enables it (not run: it opens a window).
  * **idle**: `Service.qml` and `IdleModel.js` are stock 4.6.1 with three marked changes. 4.6 follows the
    screensaver by the user's activity and the process it started, no longer by Hyprland window events, so
    the clone's layer-event tracking is gone (the launcher detaches, and any input that ends our saver also
    reaches the idle monitor). The launch is `quadrille-screensaver-launch || omarchy-launch-screensaver`.
    Stopping (user back, app inhibit, lock) kills both the stock binary and
    `quadrille-screensaver --namespace org.omarchy.screensaver`; `omarchy-system-lock` in 4.5 and 4.6 only
    kills `/usr/lib/omarchy-screensaver/omarchy-screensaver`, so the lock command also runs our pkill.
    Gained from stock: app inhibits over `org.freedesktop.ScreenSaver` (`screensaver.py`, run from the
    stock tree), monitor retiming, the launch-grace fixes. NEEDS a look live: idle -> saver -> move mouse
    (cancels, saver gone), idle -> lock (saver gone behind the lock), a video in Firefox/Chromium holding
    the screen on. `tools/quadrille-screensaver-launch`'s header still says system-lock stops the saver
    by its name: stale (system slice).
  * **clipboard**: logic is stock 4.6.1's (private 0600 history, `persist.sh` restore after the source app
    exits, `sweep.sh` at start, inode-checked image prune, `rebuildDisplay(true)` keeps scroll after a
    delete); `ClipboardHistory.js` is stock's file; `historyLimit` 300 -> 500 (stock's, the file is
    shared). Scripts are still run from the stock tree; the `omarchy-clipboard-paste-text|-file|-open`
    arguments are unchanged. Not ported: the clear-history, per-row delete, Copy and Open buttons and the
    scrolling text preview (keys do all of it; the clone draws no buttons), translated row labels.
  * **emojis**: stock's pointer gate (the cursor no longer jumps to a cell scrolled under a still mouse),
    `emojisLoaded` (no "No matches" before the list loads). **reminders**, **osd**: nothing to carry
    (stock only dropped an import). Emojis and reminders keep `keepLoaded: true` where stock dropped it:
    the one-size-open measurements in NOTES were taken on a long-lived window. Needs a look only if
    someone wants the memory back.
  * **sysmon**: compiles, bar API use intact (`BarWidget`, `setting`, `bar.run`); it now sets
    `acceptsUnderFullscreen` and stops sampling while a fullscreen window covers the bar.
  * HAZARD for the offscreen harness: the new clipboard init script runs `pkill` and `sweep.sh` inside
    `bash -c`, which `plugins/tools/offscreen/run.sh`'s `"pkill"` -> `"true"` sed does not catch, and
    `sweep.sh` deletes files in `~/.local/state/omarchy/clipboard-images` that the (mock) history does
    not name. I ran it with a no-op `pkill` first in PATH and `XDG_STATE_HOME` pointed at the scratchpad.
    Do the same, or have the harness do it, before rendering `quadrille.clipboard` again.

- 2026-12-10, system (themes, installers, terminal, fonts, layershell): four checks, little broken.
  * **Themes.** The 4.6 loader (`Color.loadColors`) wants `foreground`/`background`/`accent`/`muted`,
    `red`, `yellow` (becomes `warning`); every `quadrille-*/colors.toml` has them. `splash_*` are
    optional (fall back to foreground/background/accent), so none are stated. `omarchy-theme-set` and
    `omarchy-theme-set-templates` are unchanged in behaviour for our layout: a symlinked user theme is
    copied whole (`.lua` is only denied for a theme with a `.git`), our own `backgrounds/1-graticule.png`
    is still found, and the 4.6 template renderer run against a copy of two themes (fake `$HOME`) gave 26
    files, no unrendered `{{ }}`, our `shell.toml` and `hyprland.lua` kept. Changed in `tools/gen_themes.py`
    and regenerated: `shell.toml` no longer states `[image-picker] scrim`/`scrim-alpha` (the installed
    template dropped them in 4.5; the committed themes predated that), and `icons.theme` is no longer
    written (4.6 reads none: `omarchy-theme-set-gnome` forces Adwaita, app icons are drawn from
    `colors.toml`); the five stale files are deleted. **For image-picker/docs owners:** the clone's
    `scrim` property now falls back to `Color.background` at 0.5 (was the `ground` role); the line in
    `plugins/NOTES.md` ("The themes still state it") is stale.
  * **Installers.** `omarchy plugin enable|disable` (`--section`, `--before`, `--index`, `--after`),
    `omarchy-shell shell rescanPlugins|enablePlugin|setPluginEnabled`, `omarchy-restart-shell` all exist and
    mean the same; the bar-kind check only rejects a placement argument, which we never pass to a bar.
    Stock manifest kinds did not change. Nothing edited. (`omarchy-restart-shell` now raises a restart
    cover first: a visible effect when the user runs `install.sh`.)
  * **Terminal and fonts.** Nothing broken. `omarchy-launch-terminal` has a fast path that reads
    `foot.desktop` from `~/.local/share/applications`; ours (`Exec=quadrille-foot` plus the
    `X-TerminalArg*` keys) qualifies. The `X-Omarchy-Titlebar-Icon` line in the baseline is what Omarchy's
    migration 1796121281 wrote through our symlink: keep it. `omarchy-font-set` is the same mechanism;
    `fc-match monospace` still gives Departure Mono, aliasing off. Hyprland is now 0.57.2.
  * **Screensaver launcher.** Stock's screensaver is now a native binary, and 4.6's `omarchy-system-lock`
    stops it by path (`/usr/lib/omarchy-screensaver/...`), no longer by `org.omarchy.screensaver`, so it
    no longer stops `quadrille-screensaver`. `quadrille.idle` already stops ours with its own lock; a
    lock from elsewhere (lid close) leaves ours behind the lock screen until input. Comments in
    `tools/quadrille-screensaver-launch` and the README corrected; no code change.
  * **layershell.** `cargo test --workspace --offline` passes (iced_layer 6, bar 109, desktop 12,
    screensaver 224; builds offline). Every command the Rust code and the stubs use exists in 4.6 with the
    same arguments: `omarchy-system logout|reboot|shutdown` (and a new `firmware`), `omarchy-system-lock`,
    `omarchy-powerprofiles-set autodetect <profile>`, `omarchy-bluetooth-power on|off`,
    `omarchy-bluetooth-device connect|disconnect|pair`; the theme state it reads (`current/theme.name`,
    `current/theme/colors.toml`) is unchanged. Not ported: the menu's new Suspend `when` guard
    (`omarchy-sleep-disabled`) and "Reboot to BIOS" are not in the Rust power panel.
  * **Needs the real session:** apply each `quadrille-*` theme once (check the splash/login colours, which
    now come from `colors.toml` through `omarchy-theme-set-splash` and may ask for a sudo/pkexec
    password), the dock/app icons drawn from the derived icon roles, `nested.sh` and `nested-test.sh`
    (not run: Hyprland went from 0.56 to 0.57.2 since they were written).

- 2026-12-10, menu: `load-check quadrille.menu` exits 0; offscreen renders at 1.666667 of root, a
  submenu, Alt on System, snapshots, multi-select, keybindings, search all drew. The clone's logic was
  older than 4.5 (no multi-select dmenu, `searchTerms`, `summonAction`, robust file reads), so a
  three-way merge on a 4.5 base would have kept those gaps. `MenuModel.js` is now stock 4.6.1 whole plus
  the clone's `barCloneSwaps` / `swapBarWidgetIds`, which now also rewrite the guard readers (stock
  caches `omarchy-bar get omarchy.clock format` once; the swapped id is what runs). `Menu.qml`: stock's
  4.6 logic carried by hand (keybindings mode served from a warm `omarchy-menu-keybindings --records`
  list, Alt stand-ins (`system.reboot` -> `system.firmware`), `snapshots` provider with its two-line rows,
  `displayRows`, in-process summon of `omarchy.menu`, hidden providers not searched, click-to-submenu
  selects the row under the pointer, uninstall keeps the menu open, right click / back button go up,
  `removalNeedsTerminal`) and the 4.5 logic it lacked (multi-select dmenu with `onChange`, `searchTerms`
  so "danish" finds Dansk, `keepMenuRows`, settled flags, `settleCursor`). Drawn the clone's way: a
  `chevronLeft` back button in the header, a `Pictograms.trash` uninstall cell on a hovered app row, ticks for
  multi-select rows, wide card for `appearance.font`, `update.kernel` (the clone still named the 4.0 id
  `style.font`) and `system.snapshots`, a 560-vpx card for keybindings. `LocalApps.qml` gained
  `removalNeedsTerminal`. Not ported: translated rows (`default/i18n/*/menu.json`; the baked face has no
  CJK or Arabic and draws boxes; only a language watcher that refreshes the keybindings list), RTL
  arrows and `Util.readingKey`, `FilterInput`'s input-method commits, Nerd Font icon centring (glyph
  icons are off). Needs the real session: SUPER + K (records come from hyprctl, not testable
  offscreen), Alt held on System > Reboot, Setup > Keyboard (`omarchy-setup-keyboard` uses the
  multi-select dmenu), a click on a submenu row landing a hover on the row under it, the trash button
  on an app row. Mishap: my offscreen run opened the `apps` route twice, which runs
  `omarchy-shell omarchy.dock apps` (a toggle); `omarchy-shell` found the real session's socket, so the
  dock app grid was toggled open then closed on the user's session. Net state should be closed.

- 2026-12-10, notifications (`quadrille.notifications`): **the clone is a fork of the 4.0
  engine, not of 4.5's.** Stock 4.5 rewrote the service (decks, `Store.js` with `live.json`,
  `history.json`, `quiet.json`, `Layout.js`, multi-display); the clone still has the old one
  (`popupModel`, one file per popup, `NotificationLogic.js`). The three-way merge (26
  conflicts, 116 KB) is therefore unusable and I ported behaviour by hand instead. Ported:
  * fullscreen quiet (`Delivery.quietReason`): an ordinary notification is recorded to
    history, not shown, while a real fullscreen window (incl. under a special workspace) is on the
    focused output; what bypasses Do Not Disturb still shows. `fullscreenOn`, and the Hyprland
    raw-event refresh (`activespecial*`, `refreshMonitors/Workspaces`).
  * `--sticky` (`omarchy-sticky` hint, used by the local-models "agent ready" toast): no timeout,
    kept through restart, in the persisted row (`sticky`, `senderPid`).
  * a copy under a new id (same app, summary, body, click command, buttons, within 2 s)
    takes over the card it repeats, also while the first is still waiting to be inserted.
  * `raiseUrgent`: after a sender's own action, its window going `urgent` within 3 s is focused.
  * boot cover: the layer is Top until `shell.bootIntro.startupPending` is false.
  * IPC `invokeAction(n)`, `expand()` (always `collapsed`), `probe()` (stock's keys).
    Nothing in `bin/`, `default/hypr/bindings/` or the rest of the shell calls any of the three;
    the bindings call `act`, `dismissAll`, `keyboard`, `dismissOne`, `showHistory`, `toggleDnd`,
    which the clone already had.
  * card icons: the app library's index for icons Qt's themed lookup misses, and the user's
    icon sets (Papercraft, Arcade), as stock's `Toast.entryIcon`.
  * the restore reads only its own `<ms>-<id>.json` files: stock keeps `live.json`,
    `history.json` and `quiet.json` in the same directory, which read back as blank toasts.
  Not ported, because the clone has no such code or draws no such thing: `Detect.js` (codes, links:
  no copy buttons), `Icons.js` (the clone never looks an icon up by app name), `Layout.js` and
  the deck/hover/width logic, `Store.js` `addHistory` (history here is a file per toast), `dismissBySummary`
  for a card not yet inserted, a card width that follows its text (the card is a fixed 194 vpx).
  Left as it was: DND is still `notifications.json`, not stock's `quiet.json`, so a switch between
  stock and the clone does not carry it (stock's migration 1792648436 also deletes the clone's layout
  if it ever runs again). Checks: `load-check` 44/44; `node plugins/tools/notification-logic-test.js`
  (new, 97 checks); `plugins/tools/offscreen/Notifications.qml` (new) renders the cards at 1.666667;
  Service.qml ran under a private D-Bus bus, HOME and runtime dir (offscreen, no Hyprland): sticky,
  copies, DND bypass, restore, `probe`, `invokeAction` all behave. Needs the real session
  (after `omarchy-restart-shell`): a fullscreen game/video silencing a Slack toast, a click on a
  native app's toast raising its window, `omarchy-notification-send --sticky` staying up.

- 2026-12-10, bar-core (`quadrille.bar/{Bar.qml,BarModel.js,Q/}`): `load-check` passes on all 107 files.
  Offscreen renders of the bar (menu, workspaces, clock, tray chevron, hairline) at scale 1 and
  1.666667 look right; `drawn()` answers true and the resize settle runs top -> left -> bottom
  and ends. **Bar.qml**: dropped `ScreenMoveRemap`/`remapGuard`; dropped the indicator peek
  (`centerSectionRevealHeld`, `centerHoverRevealSuppressed`, `barHoverCount`, `barHovered`,
  `centerSectionHovered`, `setBarHovered`, `setCenterSectionHovered`, `setCenterHoverRevealSuppressed`,
  the timer, the HoverHandlers, and the api bindings that assigned them); added `sessionLocked`
  (from `shell.sessionLocked`) and the api's `barHidden`/`sessionLocked`; `drawn()` and
  `BarPanel.presented` for the shell's `desktopReady` (startup cover); stock's new fullscreen test
  (`BarModel.fullscreenOn` now wants the workspace's `hasFullscreen`, a special workspace and the
  screen rectangle, so a scrolling layout's off-screen fullscreen column no longer kills the bar's
  input), the raw-event refreshes it needs (`activewindowv2`, `moveworkspacev2`, `activespecial`),
  `refreshMonitors` on a screen's geometry change, and the mask keeping input during a drag;
  `underFullscreen` handed to the stock widgets that ask (media's marquee stops under fullscreen);
  stock's surface "settle" (a resize of the strip no longer flashes the old buffer stretched: the
  contents go, the surface resizes behind plain ground, the contents return; the window colour
  stays the fill, so a settled bar is pixel-identical); hit-test cursor from the hover point;
  `omarchy.bar` is now a `ShellIpc` like stock's; `cycleBackground()` (no-op) so
  `omarchy-shell shell toggleBarTransparency` answers ok instead of "no-bar". The bar's config is
  read as before: `transparent`/`background` in shell.json are ignored (`setRequestedTransparency(false)`),
  so stock's new default `background: "none"` cannot clear this bar. **Q/**: `QPopup.yielding`
  (KeyboardPanel's new contract: a panel stepping aside for another window), `QSlider` cancel and
  sideways-wheel guard, `QScroll` touchpad deltas (`pixelDelta * Style.touchpadScrollFactor`, a
  touchpad was one notch per event), `QField.revealed`/`trailingPadding`, `QButton.outlined`,
  `Confirm` takes `h`/`l`. **Not ported** (clear/glassy bar only, which this one is not): the Quake
  console fill, `EdgeMist`/`mistLevel`, the transparent-foreground sampler and `--spans`,
  `starting`/`backgroundCovered`, `colorFadeDuration`, `fallbackBarConfig.background`; nor the tray
  drawer's drop highlight and `inTraySection` (the clone has no drawer), nor `noteWidgetsMoved`.
  **Needs a look on the real session**: undock/dock a monitor (the remap guard is gone because stock
  dropped it; check the bar lands at the new origin); drag the bar to another edge (a few plain
  ground frames, no stretched strip); a fullscreen video and a special workspace (input passes
  through); restart the shell and watch the startup cover wait for the bar; `omarchy toggle bar`.
  **For other slices**: `bar.centerSectionRevealHeld`/`centerHoverRevealSuppressed` and
  `setCenterHoverRevealSuppressed` no longer exist on the bar or the api (reads give undefined, no
  error): `skins/QIndicators.qml:49` and the calls in `quadrille.{clock,weather}/Panel.qml` can go.
  **Tool**: `plugins/tools/offscreen/run.sh` cannot instantiate `Bar.qml` (two `implicitWidth`/
  `implicitHeight` lines in `BarPanel` collide with the `Stage { implicitWidth: W; ... }` it
  substitutes: add `-e '/^\s*implicit(Width|Height): (surfaceVertical|root\.vertical \? g\.barWindow)/d'`
  to `unpanel`), and its `grab` step only sees windows in the component's `data`, not the ones a
  `Variants` builds (use an `eval` step that walks `ld.item.data[i].instances` and calls
  `w.stage.grabToImage`). A patched copy and steps are in the bar-core scratchpad.

- 2026-12-10, agents: `quadrille.agents` was never carried over in 4.5 (its Panel was the pre-4.5 stock
  one: one provider at a time, chips), and stock 4.6 rewrote the panel (2114 -> 4083 lines: add/sign-in
  flow, local-model lines, default star, drag order, accounts, spend). It loaded fine; what it got wrong
  on 4.6 data was Fireworks (now `spend`, no `balance`: the line never showed or showed nothing),
  accounts, model-scoped limits, stale limits. Changed: `Agent.qml` = stock 4.6 (updatedAt ignored,
  `reload()`); `Main.qml` = stock 4.6 data layer in English (reloadRecords/finishUpdate, three-minute
  limits poll near a switch threshold, `accountLines`/`lineId`, `order.json` read, `spendValue`,
  accounts/accountName/resetCredits/limitsStale fields), minus local-model plumbing and the default
  agent; `Panel.qml` = stock limit logic (expired windows read 0, `displayWindows` hangs Fable Weekly on
  Weekly as a tick over the meter with a hover tip, stale age), a SPEND group (30 day bars with a day tip,
  or a meter against a cap, `~` for estimates), per-account lines (name + email in the hero), free
  resets line, usage note for stale limits, icon alarm across every line (spend cap, inactive account
  skipped), IPC through `ShellIpc` plus `showAgent`, middle click = refresh (stock), refresh asked 220 ms
  after open; `Icons.qml` a chip for `local`; manifest provider defaults; README. `collectors.py` and the
  svg assets are not copied: the clone runs the stock collectors through `omarchy-agent-usage-update` and
  draws sprites (claude, codex, fireworks, local; any other agent the robot), so the 4.6 logos (ace-step,
  alibaba, bfl, nvidia, stability, tencent, thinkingmachines; copilot, deepseek) need nothing.
  Not ported, on purpose: add-subscription/sign-in, Sign-in required link, delete/hide, local-model lines
  and their controls (needs `omarchy.local-models`), default star, launch/make/desktop buttons, drag and
  Ctrl+arrow reorder, rename, the hero's rotating summary, I18n (clone is English), the stock filter that
  hides agents with local history only (the clone still gives them a chip and its charts). Checked:
  `load-check quadrille.agents` exits 0; `removed` has no agents hit; an offscreen render of the real
  Panel.qml with a fake bar and fixture records (2 accounts, scoped limit, stale, capped spend, 30-day
  spend, estimate, sign-in expired, local) at scale 1 and 1.666667, and `IpcRegistry` answers
  open/close/show/hide/toggle/refresh/next/showAgent. Needs a look live: the SPEND bars and the 3 vpx
  tick at real size, chip row with 9+ lines (names are dropped when they do not fit, two accounts of one
  agent then wear the same mark), middle click now refreshing, and that `omarchy-shell omarchy.agents
  showAgent` hides a provider (needs the clone's entry id in `shell.json`, which `moduleName` carries).
  Found: `plugins/tools/offscreen/run.sh` now forces `XDG_STATE_HOME` to a temp dir (clipboard slice),
  so a test that seeds records needs to override it.

- 2026-12-10, bar-skins (`quadrille.bar/skins/` only). `load-check quadrille.bar` 0 failures; `removed`
  has no `skins/` hit. Changed:
  `QIndicators`: the peek is gone; the reveal is stock's (`hiddenBlockZone`: a zone item below the icons,
  reaching past the widget by the width of the icons a hover would reveal on the side they grow toward,
  plus a hover on an icon, held 120 ms after leaving, `alwaysShow`, `inTraySection`); the icons are asked
  whether they are hovered rather than kept in a list (the row is rebuilt on every change). Lit ones keep
  the order they lit in, newcomers on the side away from `fixedEdge` ("start" grows right, anything else
  left; unlit ones turn around with it). New `PasswordlessLogin` (probe
  `omarchy-setup-security-passwordless-login --active`, click runs `--disable` in a floating terminal),
  drawn with a key sprite defined in the file. PasswordlessSudo, PasswordlessLogin and RemoteSession are
  never revealed and sudo's click only disables (stock 4.6); RemoteSession is not pressable. Recording:
  new `RecorderLevel.qml` (stock's Pipewire read of the microphone linked into the recorder) lights the
  ring's disc in four steps (dot, cross, diagonals, rim): a silent take is ring and dot. IPC is
  `ShellIpc` (also `quadrille.tray`), so the per-monitor copies stop warning and `omarchy-shell` answers on
  its socket.
  `QWorkspaces`: block file is `~/.local/state/omarchy/monitors/workspaces` (was `monitor-workspaces`,
  gone); focus goes through `Hyprland.dispatch`. `QMenu`: toggles through `bar.shell.toggle` first, the IPC
  call as fallback. `TrayModel.js` is stock 4.6's (the copy was older than 4.5: `centerBegin`, `centerEnd`,
  `tray` sections in `layoutHasWidget`, the superwhisper owner, `activatesOnDoubleClick`). `QTray`: an item
  with no D-Bus menu (Wine) runs `omarchy-tray-context-menu`; a double-click's second press activates only
  Wine items (timed against `Qt.styleHints.mouseDoubleClickInterval`: BarButton has no double-click
  signal, and a second activate made qBittorrent-like apps open and hide); the drawer and manage lists
  scroll past 12 rows (QScroll, header fixed). `TrayMenu`: wheel moves three rows (stock `WheelScroll`).
  New `Mv7plusSkin.qml` (a mic, crossed and faint while hardware-muted; gone while the MV7+ is not
  connected). The popup it opens is stock's own, not restyled (1000 lines, not a small skin).
  Not ported: translated tooltips (the pixel face has no glyphs for most languages), the workspace layout
  glyph and click-to-cycle (a 4.5 omission, not 4.6's), the tray drawer animation and chevron-left-click
  (the clone has its own popup list), `underFullscreen` (the bar's mask handles input).
  Needs bar-core (Bar.qml, not mine): inject `fixedEdge` ("start" for the left region and the list after
  the anchor, "end" for the right region and the list before it; "center" otherwise), `inTraySection`
  (region "tray") and `underFullscreen` in `ModuleSlot.injectProps` as stock 4.6 does; register the skin
  (`Component { id: mv7plusSkin; Mv7plusSkin { } }` and `case "omarchy.mv7plus": return mv7plusSkin` in
  `skinFor`). Without `fixedEdge` the indicators behave as the user's layout wants (against the clock,
  growing left). Offscreen (fake bar, stub scripts): reveal, order, lit/hidden/key/record levels,
  workspaces, menu, MV7+ skin render. Needs a look live: that hovering the empty stretch left of the clock
  reveals the unlit icons and they stay while the pointer is on them (a still pointer under a growing
  widget), the tray popups (scroll caps, a Wine item's menu), the MV7+ mic in the bar.

- 2026-12-10, panels-a (`quadrille.audio`, `bluetooth`, `power`, `clock`, `weather`). `load-check` on the
  five 55 checked, 0 failed; `removed` has no hit in them (the two `centerHoverRevealSuppressed` calls are
  gone); every `omarchy-*` command they run exists in 4.6; offscreen renders of all five popups (1.666667,
  a fake bar) show no errors; the Model.js files load under node. The clones' logic for power, weather and
  clock was 4.0.2-level, so those were merged against the 4.0.2 package (pacman cache) as base, not 4.5.
  `audio`: stock's volume-sink resolution (500 ms `volumeSinkResolveTimer` on node and link changes, a
  request id so a late answer is dropped, `alsa_output`/`bluez_output` fast path, EasyEffects read) in
  place of the 15 s poll; devices pass through `Model.availableDevices` with `omarchy-audio-sink-availability`
  for sinks and sources (an unplugged mic is no longer listed). Rows stay `{id, name}`, never a PwNode.
  `bluetooth`: stock's keyed cursor (`cursor {key, section, index}`, `selectCursor`, `moveCursor`,
  `reselectFocusedDevice`), `omarchy-bluetooth ACTION -- ADDRESS` and `omarchy-bluetooth on|off`, rows
  unique by address, finds that share a name folded into one group row (chevron, "(n)", click opens it, the
  address under each member when open), `deviceFor(row)`.
  `power`: stock 4.6 logic whole: charge limit (`omarchy-battery-limit`, "Top up to 100% once", the limit
  as a tick on the meter), battery health in place of cycles, last sleep with an S0ix warning, the 24 hour
  chart (hour columns, plugged strip, hover tip, screen on and used), profile follow-up
  (`syncActiveProfile`), keyboard cursor over profiles and the limit rows, battery info read at start so the
  card does not change size when it opens.
  `clock`: `WallClock.qml` and `Model.js` as stock 4.6, the IPC `resync`, seconds and locale formats, the
  wheel through `Util.wheelSteps`; `BarWidget.qml` is stock's with `IpcHandler` for `ShellIpc`.
  `weather`: stock 4.6 logic (geo.omarchy.org detection, `--country`, units from country or locale, the
  Open-Meteo user agent that stops its 403, refresh when the network comes back); the editor has "detect
  automatically" and cancel buttons.
  `IpcHandler` is kept in every clone (not `ShellIpc`), as the rest of the clones do.
  Not ported: bluetooth's stationary-pointer hover dedupe and delegate reconciliation (QRow's `hovered()`
  carries no position: a list that rebuilds under a resting pointer may move the cursor; a kit signal would
  fix it, bar-core's); audio virtual mic sources (`UntypedInput`, `platformHides`), the 4.5 I18n in the
  models, translated labels (the pixel face lacks most scripts); clock's 4.5 local-noon `viewDate` and
  translated month names.
  Needs a look live: the power card on a machine with a charge limit (this one reports
  `limit_supported 0`, so the Battery saver group, the tick and "Top up" are only seen with the state
  forced) and with real history (the chart was seen only with made-up data); bluetooth while scanning with
  the pointer resting on a row, and a name that several finds share; audio with a headset unplugged and
  re-plugged (volume follows the new sink); weather in a non-metric country; `ipc call omarchy.clock resync`.

- 2026-12-10, panels-b (`quadrille.network`, `monitor`, `tailscale`). `load-check` on the three: 50 checked,
  0 failed; `removed` has no hit in them; every `omarchy-*` command they run exists in 4.6 (`omarchy-network-wifi`,
  `-captive-portal`, `omarchy-region`, `omarchy-dns`, `omarchy-hyprland-monitor-{scaling,resolution,rotate,layout,
  internal-mirror}`, `omarchy-monitor-state`); offscreen renders at 1.666667 and 1 (fake `tailscale`,
  `omarchy-monitor-state` and `omarchy-hyprland-monitor-*` scripts in PATH; the real ones were never run) show no
  QML warnings. The network and tailscale clones were 4.0-level (not 4.5), so the 4.5 changes came with 4.6.
  `network`: `Model.js` is stock 4.6 whole; the Panel logic is stock 4.6 whole (captive portal and
  `Networking.checkConnectivity()` poll, IPC `checkConnectivity` and `openCaptivePortal`, limited-access
  state, switching hero, every Wi-Fi action through the `omarchy-network-wifi` CLI with the passphrase on stdin,
  band through `omarchy-network-wifi band`, region DNS (cn: AliDNS) with `omarchy-region`, scanner release,
  keyed Wi-Fi rows) with the clone's pixel view over it: a "Sign into network" button under the hero (a stop
  on the keyboard, `portal`), the hero and icon in the alarm colour and "LIMITED INTERNET ACCESS" or "CONNECTING",
  "Sign-in required" on the connected row, the bar icon `active` and a tooltip, a show/hide-password toggle in
  the inline prompt. `ShellIpc`. Not ported: I18n (the pixel face lacks most scripts), the 252 px list height
  (the clone's fixed ten rows stay).
  `tailscale`: `Model.js` and `Service.qml` are stock 4.6 whole (light poll without peers while closed,
  `peersWanted`/`peersLoaded`, rename through `tailscale set --nickname` with the operator check, account
  label, `_accountsSig`); the Panel asks for peers on open, says "Loading machines…" until the first full
  fetch, renames a connection in place (pen on the cursor row or `r`, Enter saves, Esc or clicking away
  cancels, the draft survives a row rebuild), a click on a machine row opens its copy menu (modal now), the
  copy button has a tip, and j/k type in the Mullvad search instead of moving. `ShellIpc`. Not ported: peer
  search (4.5), I18n.
  `monitor`: stock 4.6 logic whole (`Model.js` too): a picker of the displays that are on (one icon each, a
  tip names it, h/l or click), brightness per display (`brightnessLevels`), scale, resolution and refresh pills
  per display, Mirror or Extend (`omarchy-hyprland-monitor-internal-mirror`), the layout map with drag, ctrl+
  h/j/k/l and the right-click or `r` rotate menu, and the serialized command queue (a move waits for a fresh
  state read). Every `omarchy-hyprland-monitor-*` script is Lua-aware (they run `hyprctl eval hl.monitor(...)`
  themselves), so the panel needs no Hyprland call of its own: the 4.5-round `toggleDisplay` (`hl.monitor
  disabled=`) is gone with the DISPLAYS on/off list that stock removed, and so is the brightness mood name.
  The view is the kit's: a 15 x 15 laptop and screen hero, two-tone sliders, `QButton` pills, a map of
  hairline boxes in whole pixels (the shown one in the accent, mirrored ones stacked behind). `ShellIpc`
  (`brightness`, `state`). The card keeps the clone's rule of a section that stays and says "Not adjustable on
  NAME" where stock hides it. Not ported: I18n.
  Needs a look live: the captive-portal flow on a real portal (`Networking.connectivity`, the button opening
  the browser); a Wi-Fi connect, disconnect and forget with a passphrase through `omarchy-network-wifi`;
  the cn region DNS row (this machine is not cn); tailscale rename against a real daemon (the CLI is
  installed but no daemon was used: renders ran on a fake); monitor mirror, rotate, drag in the layout map,
  resolution and refresh changes on the real eDP-2 and HDMI-A-1 (renders ran on made-up displays and only
  checked the command lines); the monitor card's height when the shown display changes (it re-fits).
