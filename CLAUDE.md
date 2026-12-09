# CLAUDE.md

Notes for Claude Code. This repo is worked on from two places:

- **the phone itself** (RedMagic 9S Pro, NX769J, Arch Linux ARM, Hyprland +
  Quickshell), where Claude Code runs inside kitty and changes the live
  system;
- **the laptop**, which has a clone of this repo.

The repo is the shared memory between both. Every change made on the phone
is copied here and logged below, so read the **Change log** before working
and add to it after.

The user writes in Spanish: answer in Spanish. Docs in the repo are
bilingual (EN / ES), commit messages in English.

## Where things live on the phone

Live files on the phone and their copy in the repo. After changing a live
file, copy it here (the repo is the source of truth for the laptop).

| Live on the phone | In the repo |
|---|---|
| `~/.config/quickshell/*.qml` (phone shell, reloads itself on save; log: `qs log`) | `rootfs/shell/` |
| `~/.config/hypr/nx769j.lua` (required from `hyprland.lua`) | `rootfs/hypr/nx769j.lua` |
| `~/.config/kitty/kitty.conf` | `rootfs/kitty/kitty.conf` |
| `~/src/hyprland-scroll-overview` (Hyprland plugin, aarch64 fork of ScrollOverview; our changes are uncommitted there, `PhoneTouch.cpp` = touch gestures) | `rootfs/hypr/scrolloverview-phone.patch`, regenerated with `git -C ~/src/hyprland-scroll-overview diff HEAD -- . ':!*.bak*' > rootfs/hypr/scrolloverview-phone.patch` |
| `~/src/nx769j-vpointer` (virtual mouse, `make`) | `rootfs/vpointer/` |
| `/usr/local/bin/nx769j-*` | `rootfs/bin/`, `rootfs/greeter/`, ... (see `rootfs/README.md`) |
| `~/src/wvkbd` (on-screen keyboard) | `rootfs/wvkbd/` |
| `/usr/local/bin/nx769j-{greeter,charger,pin,rotate,radio-status,wait-sns}` (Rust binaries; the old Python ones are kept in `/usr/local/lib/nx769j-python/`) | `rust/` (Cargo workspace; built on the laptop, same aarch64 + glibc, `cargo build --release`, then copy `target/release/nx769j-*`; the greeter needs `gtk4-layer-shell` installed on the laptop too) |

Every new file gets a row in `rootfs/README.md` (destination and purpose,
EN / ES). Notable progress goes to `docs/PROGRESS.md` (EN and ES lines) and,
if it changes the status table, to `README.md` and `README.es.md`.

### Working on the phone

- No passwordless sudo: anything for `/usr/local` or `/etc` must be run by
  the user (suggest `! sudo ...`).
- Plugin: `make` in `~/src/hyprland-scroll-overview` (~50 s), then
  `hyprctl plugin unload <path>/scrolloverview.so && hyprctl plugin load <path>/scrolloverview.so && hyprctl reload`
  (reload re-applies the plugin options). A crash in the plugin takes down
  Hyprland and the kitty running Claude Code: back up first
  (`PhoneTouch.cpp.bak-<date>`), write the docs before risky reloads.
- Hyprland headers: `/usr/include/hyprland/src`. No Hyprland sources on the
  phone; for the implementation fetch the file at the running commit
  (`hyprctl version -j` → `commit`) from GitHub.
- Before editing a config, keep a `.bak-<date>` next to it.
- Claude Code in kitty keeps redrawing while working: kitty clears a
  selection when the text under it changes, so test touch selection with
  `hyprctl kseltest` or ask the user to test when idle.

## Change log

Newest first. What changed, where, and why: what the laptop needs to know.

### 2026-12-09: shell widgets deaf to touch: root cause (Qt + touches on the last pixel row)

- Symptom: now and then the island, quick settings, app drawer and dock stop answering touch (the bottom-edge gestures, plugin gestures and the keyboard still work); only a `qs` restart fixed it. **Not** hot reloads and **not** the input masks (see the two entries below, both wrong guesses).
- Found with `WAYLAND_DEBUG=client` on qs (filtered to `wl_touch` / `get_layer_surface`) plus a QML `PointHandler` trace in every shell window: Hyprland always sent `wl_touch.down` to the right surface (island, dock...), but Qt delivered the touch to the **gestures** window. It started right after a series of touches at **y = 1240.0** on a 1240 px tall output (swipes starting on the panel's very last row): one pixel past the surface, no Qt item saw them, and Qt kept routing every later touch to that window.
- Fix, plugin (`PhoneTouch.cpp`, patch regenerated): `clampToOutput()` at the top of `onDown` / `onMotion`: a touch at or past the output edge (normalized >= 1 - 0.5 px, or < 0) is cancelled and fed again to `g_pInputManager->onTouchDown()` / `onTouchMove()` (device from the last down) half a pixel inside. Backup: `PhoneTouch.cpp.bak-2026-12-09-edge`.
- Debug tools kept in the plugin: `hyprctl touchstate` (gesture state) and `hyprctl layerhit X Y` (per overlay / top layer: mapped, acceptsInput, committed input region, hit; plus IME popup / focus-priority window / layer popup that would win). Hyprland's layer hit test was fine every time.
- Kept from the wrong guesses: `Island.qml` mask uses `capsuleHit` (untransformed copy of the capsule's geometry): Quickshell's `Region` maps the item with its transforms but is not told when the Scale changes, so after the show animation the region stayed at 35 % x 55 % (same bug the dock had). Dropped: `MaskCommit.qml` (forced redraw after mask changes) and the debug traces.
- If it ever happens again: restart qs (`pkill -x qs; hyprctl dispatch 'hl.dsp.exec_cmd("qs")'`) and check whether some other edge (x = 558?) still reaches Qt.

### 2026-12-09: touches sometimes stop reaching the island / quick settings (plugin heal)

- Symptom (intermittent, user): the island does not open and the quick settings do not come down by touch, while `qs ipc call island open` / `panel open` work (so Quickshell and its masks are fine; layers in `hyprctl layers` as expected). Likely cause: `PhoneTouch.cpp` lost a finger's up and stayed busy (`S.mode` != IDLE): in CONSUME every new touch is eaten; in PASS / TWO a new touch skips the `onLayerSurface()` test, so the shell's layers never get it. Only a plugin reload cleared it.
- Fix (plugin, patch regenerated): in `onDown`, a down whose touch id is still held by a tracked finger means that finger's up was lost: end any drag / swipe, `reset()`, count it (`g_heals`) and post `phonetouch>>heal,<mode>`, then handle the touch fresh. New `hyprctl touchstate`: `mode <n> down <n> ids <ids> heals <n>` (mode = `eMode` index: 0 IDLE, 1 PASS, 4 TWO, 11 SWAPPED, 12 CONSUME). If it happens again: `hyprctl touchstate` while it is stuck. Backup: `~/src/hyprland-scroll-overview/PhoneTouch.cpp.bak-2026-12-09-heal`.
- Follow-up, same night: it was **not** the plugin (`hyprctl touchstate` showed IDLE while it failed). Drags on the gestures layer (overview, back) and plugin gestures worked; taps / drags on the island, quick settings, app drawer and dock did not. `qs` had been running since the day before with dozens of hot reloads (each save of a QML file); a clean restart fixed it (user confirmed): `pkill -x qs; hyprctl dispatch 'hl.dsp.exec_cmd("qs")'`. So Quickshell's hot reload (windows reused across reloads) can leave those layers deaf to touch. Root cause not found yet. After a session of QML edits, restart `qs` instead of trusting the hot reload. The heal in the plugin stays (harmless, guards a real lost-up case).

### 2026-12-09: bottom edge swipe up = overview only (no floating dock)

- User request: the dock now comes with two fingers up in the lower half, so the bottom-edge gesture no longer shows the floating dock. `Gestures.qml`: a swipe up past `homeDistance` (40 px, the short swipe that used to show the dock) opens the overview; `overviewDistance` (160) is gone, the pill widens past `homeDistance`. Bottom-left corner (new workspace) and up-then-sideways scrubbing unchanged. `showDock()` and the floating `Dock` stay, reachable only over IPC (`qs ipc call gestures dock`). Backup: `~/.config/quickshell/Gestures.qml.bak-2026-12-09-nodock`.

### 2026-12-09: window no longer trails the island; status bar fades smoothly

- grim frames showed the island and the dock already take the same time (gone by ~180 ms, same spring 5.0 / 220 ms); what made the island feel slower was the window starting to rise only once it was nearly gone. `Status.zoneLag` 45 -> 0: on hide the zone starts with the island / dock (Hyprland's window spring trails enough to keep a margin). Applies to the dock too.
- Status bar text: its own `Status.barFade` (0..1), `Easing.InOutSine`, 260 ms out / 320 ms in, started with the zone, instead of following the island's spring (`barShow`), which made the clock and icons drop abruptly. `StatusBar.qml` contents' opacity = `barOpacity * barFade`; mapped while `barFade` or `barZoneP` > 0.
- Backups: `~/.config/quickshell/{Status,StatusBar}.qml.bak-2026-12-09-fade`.

### 2026-12-09: island / dock show-hide animation a bit faster

- User request. `Status.qml`: `barShow` spring 3.2 -> 5.0 (same damping 0.3, same bounce), hide 300 -> 220 ms, `zoneMs` 300 -> 220, `zoneLag` 60 -> 45, `showLag` 110 -> 80. `Dock.qml`: plate `openAnim` spring 3.2 -> 5.0, `closeAnim` 220 ms (was `Theme.animShrink`). The island's own card (widgets) keeps its spring 3.2. Backups: `~/.config/quickshell/{Status,Dock}.qml.bak-2026-12-09-fast`.

### 2026-12-09: window moves together with the island / dock (animated exclusive zones)

- User request: not one after the other (previous entry) but together, the window filling the room the island / dock leave, with a small margin. `Status.qml`: `barZoneP` / `dockZoneP` (0..1) are animated (OutCubic, `zoneMs` 300) and drive the exclusive zones every frame: `StatusBar.qml` `exclusiveZone: round(barHeight * barZoneP)`, `NavBar.qml` `navHeight + round((dockHeight + dockMargin) * dockZoneP)`; Hyprland re-tiles each step, so the window follows. Lead to keep them apart: hiding, the island / dock start at once and the zone `zoneLag` (60 ms) later; showing, the zone opens at once and the island (`barShow` spring) / dock (`dockShown`) come `showLag` (110 ms) later. `barZone` / `dockZone` and their timers are gone.
- `StatusBar.qml` stays mapped while `barZoneP` > 0 (an unmapped layer drops its zone: the window would jump at the end).
- Checked with grim frames: the window's top edge rises just below the shrinking island, no overlap. Backups: `~/.config/quickshell/{Status,NavBar,StatusBar}.qml.bak-2026-12-09-sync`.

### 2026-12-09: window and island / dock animate one after the other

- The window slid over the island (and over the dock) while they were still shrinking. `Status.qml` now sequences them. Hiding: the shell part animates out first (300 ms), then `barZone` / `dockZone` go false and the window grows into the room. Showing: the zone is reserved first (the window shrinks, Hyprland's `windows` spring), and after `showDelay` (200 ms) the island / dock spring in (`barShow` animation, `dockShown`). If the zone was still reserved (quick back and forth) it shows at once.
- `StatusBar.qml` `exclusiveZone` uses `Status.barZone`; `NavBar.qml` uses `Status.dockZone`; `Dock.qml` `shown` uses `Status.dockShown` (not `dockPinned`). `dockPinned` / `barHidden` stay the intent (gestures, IPC, `Gestures.qml`).
- Backups: `~/.config/quickshell/{Status,Dock,NavBar,StatusBar}.qml.bak-2026-12-09-seq`.

### 2026-12-09: island hide animation fixed (smooth); status bar fades with it

- Bug: `Island.qml` had `property real showP: Status.barHidden ? 0 : 1`, a binding, so on hide it jumped to 0 before the animation started (no visible shrink). Now the animated value is `Status.barShow` (plain property, 1 at start) with the dock's `SpringAnimation` / OutCubic 300 ms, started from `onBarHiddenChanged`; `Island.qml` reads it (`showP: Status.barShow`).
- `StatusBar.qml`: stays mapped while `barShow` > 0.01 and its contents' opacity is multiplied by `min(1, barShow)`, so the clock and icons fade out / in with the island instead of vanishing. Its `exclusiveZone` still changes at once (the window starts growing at the same time, like the dock).
- Backups: `~/.config/quickshell/{Status,Island,StatusBar}.qml.bak-2026-12-09-smooth`.

### 2026-12-09: island hides / shows with the dock's animation; kitty background black

- `Island.qml`: `showP` (0 hidden .. 1 shown) follows `Status.barHidden` with the dock's animations: `SpringAnimation` (spring 3.2, damping 0.3, bounces past 1) to show, OutCubic `Theme.animShrink` to hide. The closed capsule gets a `Scale` from its top centre (x 0.35 -> 1, y 0.55 -> 1) and opacity `min(1, showP * 2.5)`; `showK` = 1 while the card is open, so the open card is never scaled. Input mask unchanged (empty while the bar is hidden). Backup: `~/.config/quickshell/Island.qml.bak-2026-12-09-anim`.
- `kitty.conf`: `background #000000` and `active_tab_background #000000` after the theme include (noirblaze's is `#121212`), pure black like the island and the dock. Live reload: `pkill -USR1 -x kitty`. Backup: `~/.config/kitty/kitty.conf.bak-2026-12-09-black`.

### 2026-12-08: each half of the screen drives its own edge (two fingers up / down)

- User request, replaces the step-by-step levels of the two entries below: `Status.dockStep(up, low)` is now `low ? dockPinned = up : barHidden = up`. Two fingers in the **upper half**: up hides the status bar + island (window grows to the top), down brings them back. In the **lower half**: up shows the pinned dock (window shrinks above it), down hides it. The two are independent. Tested over IPC on kitty: 1146 -> upper up 1206 (y 8) -> lower up 1116 -> upper down 1056 (y 68) -> lower down 1146.
- IPC: `qs ipc call gestures up|down` (upper half), `upLow|downLow` (lower half). Plugin unchanged (it already sends `,low|high`).
- Backups: `~/.config/quickshell/{Status,Dock,shell}.qml.bak-2026-12-08-zones`.

### 2026-12-08: two fingers down in the lower half hide only the dock

- Plugin (`PhoneTouch.cpp`, patch regenerated): the two-finger vertical event has a third field, `phonetouch>>dock,up|down,low|high`; `low` = the fingers' start midpoint is in the lower half of the monitor. Backup: `~/src/hyprland-scroll-overview/PhoneTouch.cpp.bak-2026-12-08-half`.
- `Status.qml`: `dockPinned` and `barHidden` are now independent (unpinning no longer brings the bar back). `dockStep(up, low)`: up = pin the dock, then hide the bar; down + low = hide the dock first (with the bar hidden the window then takes the whole screen: kitty y 8 h 1206), then bring the bar back; down + high = bring the bar back first, then hide the dock. An old plugin (no third field) behaves as `high`. IPC: `qs ipc call gestures up|down|downLow`.
- Backups: `~/.config/quickshell/{Status,Dock,shell}.qml.bak-2026-12-08-half`.

### 2026-12-08: second two fingers up hides the status bar and the island

- `Status.qml`: `barHidden` and `dockStep(up)`, three levels: 0 nothing, 1 dock pinned, 2 dock pinned + no status bar / island. Two fingers up go one level up, down one level down (so from 2: down brings the bar back, down again hides the dock). Unpinning always clears `barHidden`. `Dock.qml` calls `Status.dockStep()` on `phonetouch>>dock`; the plugin is unchanged.
- `StatusBar.qml`: `exclusiveZone` 0 and `visible: false` while hidden, so Hyprland lets the tiled windows grow to the top (kitty: y 68 h 1056 -> y 8 h 1116). `Island.qml`: capsule opacity 0 and an empty input mask (`noInput`) while hidden and closed (it still opens over IPC). `QuickPanel.qml` / `AppDrawer.qml`: their pull zones shrink to a 10 px strip at the top edge while hidden, so they do not cover the app but a pull from the very edge still works.
- Test without a finger: `qs ipc call gestures up|down`. Backups: `~/.config/quickshell/{Status,Dock,StatusBar,Island,QuickPanel,AppDrawer,shell}.qml.bak-2026-12-08-barhide`.

### 2026-12-08: keyboard full width and square over fullscreen apps

- **wvkbd** `main.c` (patch regenerated): the side margin is now `side_margin`, set on every `show()`: 0 when Hyprland's focused window is fullscreen (`j/activewindow` over `.socket.sock`, `"fullscreen"` >= 1; the three-finger app fullscreen is mode 1), else `KBD_SIDE_MARGIN` (10). So over a fullscreen app the keyboard covers the whole width (x 0..558) and no wallpaper shows beside it; tiled windows keep the 10 px margins. wvkbd also listens on `.socket2.sock` (third poll fd; `fullscreen>>` / `workspacev2>>`): if the keyboard is shown and the margin no longer matches, it re-creates the layer (keeping `im_shown`). No Hyprland: margins as before. Tested with `hyprctl dispatch` maximized on/off: 538 px at x 10 -> 558 px at x 0 -> back.
- Backups: `~/src/wvkbd/main.c.bak-2026-12-08-fsmargin`, `~/.local/bin/wvkbd-mobintl.bak-2026-12-08-fsmargin`.
- Same night, user request: over a fullscreen app the board is square too. `KBD_BOARD_ROUNDING` (28, `layout.mobintl.h`) is now `kb->board_rounding` in `keyboard.c` (new field in `keyboard.h`), set in `show()`: 28 normally, 0 when `side_margin` is 0. Backups: `~/src/wvkbd/{main,keyboard}.c.bak-2026-12-08-fsround`, `keyboard.h.bak-2026-12-08-fsround`, `~/.local/bin/wvkbd-mobintl.bak-2026-12-08-fsround`.

### 2026-12-08: Firefox back in the dock (Droidloom id changed again)

- Firefox for Android's desktop entry is now `droidloom-f4f9bb365ee1c8a24aa94a12a2b0354c` (launches `org.mozilla.firefox.App`, no longer `AppMinimal`); the old `70e834…` id had vanished, so the dock hid the icon. `Dock.qml` updated; `xdg-mime default` for http/https/text/html (and `~/.config/mimeapps.list`) point to the new id.

### 2026-12-08: keyboard as wide as the windows

- **wvkbd** `main.c` (patch regenerated): `KBD_SIDE_MARGIN` 10. In full-width mode (no `-W`) `keyboard.w` = output width - 2 x 10 and the layer gets `set_margin(0, 10, 0, 10)`, so it spans x 10..548 like the tiled windows' frame (windows at x = 12, width 534, 2 px border outside). If gaps or border change in `nx769j.lua`, change the define. Backups: `~/src/wvkbd/main.c.bak-2026-12-08-width`, `~/.local/bin/wvkbd-mobintl.bak-2026-12-08-width`.
- Note: grim hangs while the screen is off (DPMS); check `hyprctl monitors` (`dpmsStatus`) first.

### 2026-12-08: dock icons did not launch anything (home / pinned dock)

- Two causes, found with a simulated touchscreen (`/root/touchsim.py` on the phone, python-evdev + uinput, copies the Goodix axes: `tap X Y`, `swipe X1 Y1 X2 Y2 [ms]`, `swipe2 ...` for two fingers; kept in the repo as `tools/touchsim.py`; run it as root, uinput):
  1. `Dock.qml` input mask: `Region { item: plate }`. The plate's open animation is a `Scale` transform, which is not part of its geometry; the region was taken when the dock appeared (plate at 35 % x 55 %) and never updated, so only a small middle strip took taps. Now the mask uses `hitArea`, an invisible Item with the plate's untransformed geometry.
  2. The home / pinned dock lived on the Bottom layer: the plugin's `onLayerSurface()` only treats Top / Overlay layers as the shell's (and Hyprland's touch focus follows the same order), so it is now on `WlrLayer.Top` (hidden: no input region, draws nothing).
- The floating dock already worked (its mask is the whole screen while shown). DesktopEntry `execute()` itself was fine (tested over IPC).

### 2026-12-08: Telegram for Android (Droidloom) instead of telegram-desktop

- Official APK `https://telegram.org/dl/android/apk` (standalone, 98 MB; package `org.telegram.messenger.web` 13.4.6, the website build: it updates itself in the app, so it is not in `nx769j-apk-update`'s list), kept in `~/Downloads/Telegram.apk`, `droidloomctl install`. Desktop entry `droidloom-36f590886c41d1c5d8c8dab319762dd3`.
- `pacman -R telegram-desktop` (only the package: `-Rs` would also take ffmpeg, qt6-imageformats and ~40 libraries; they stay, orphaned). The libjxl 0.12 workaround is gone (`~/.local/opt/libjxl-0.12`, `~/.local/bin/telegram-libjxl012`, the `.desktop` and D-Bus overrides in `~/.local/share`). The Linux client's data `~/.local/share/TelegramDesktop` (75 MB) is kept.
- The Firefox for Android entry had changed id (now `droidloom-70e834d7a99062fa43a9f672aa62a7d8`, launches `org.mozilla.firefox.AppMinimal`), so it had vanished from the dock and http/https/text/html had no default. `Dock.qml` and `xdg-mime default` updated. Droidloom can regenerate these ids: if an Android app disappears from the dock, check `grep ^Name= ~/.local/share/applications/droidloom-*.desktop`.

### 2026-12-08: keyboard corners transparent again

- **wvkbd** `main.c`: the `drw_corner_fill = schemes[0].fg` line (2026-12-07, white corners) is commented out (user request), so `drw_corner_fill` stays transparent and the code it gates (`kbd_draw_layout` full white fill, `drw_fill_rounded_clipped` white clip) does nothing: the desktop shows beside the rounded top corners again. To bring the white back: uncomment that line. Backups: `~/src/wvkbd/main.c.bak-2026-12-08-corners`, `~/.local/bin/wvkbd-mobintl.bak-2026-12-08-corners`.

### 2026-12-08: two fingers up / down pin the dock (apps and dock side by side)

- Plugin (`PhoneTouch.cpp`, patch regenerated): in the TWO state, both fingers moving vertically the same way (> `DOCK_START_PX` 40 px each, 1.5x more vertical than horizontal; a pinch moves them apart, so it still goes to the app) on a window that is not fullscreen: the app gets a touch cancel and socket2 `phonetouch>>dock,down|up` is posted. Two fingers left / right (columns / workspaces) unchanged. Before, two fingers vertical went to the app (a plain scroll).
- `Status.qml`: `dockPinned`. `Dock.qml`: the home (non-floating) dock listens for `phonetouch>>dock`; pinned = shown on every workspace, sitting on the bottom bar (`margins.bottom` = `navHeight`); `NavBar.qml` then reserves `navHeight` + the dock's height, so Hyprland shrinks the tiled windows above it. (First try: the dock's own exclusive zone; Hyprland then stacked the black NavBar above the dock, a black line between app and dock.) The home dock has no `exclusiveZone` line at all, only `exclusionMode: Ignore` and `margins.bottom: navHeight`: in Quickshell setting `exclusiveZone` (even 0) switches the mode back to Normal, and the pinned dock was pushed above the whole reserved zone, hidden behind the windows.
- Direction (user request, after trying it): **two fingers up = pin (show), down = unpin (hide)**; decided in `Dock.qml` (`d[1] === "up"`), the plugin just reports the direction. Test without a finger: `qs ipc call gestures pin|unpin` (`shell.qml`). unpinned as before (only on an empty workspace, below the windows). `Gestures.qml` `showDock()`: no floating dock while pinned.
- The state lives in the shell only: after a `qs` restart the dock is unpinned.
- Dock look (user request): plate `#000000` with no border, like the island (`Theme.dockBg` is now unused). It opens like the island's card: `plate.p` 0 -> 1 with the island's `SpringAnimation` (spring 3.2, damping 0.3, bounces past 1), as a `Scale` from the bottom centre (x 0.35 -> 1, y 0.55 -> 1) with opacity; each icon fades in and drops 10 px, 0.07 of `p` later than the one before; closes with OutCubic `animShrink`. Same for the home, pinned and floating dock (the floating one no longer slides up). Backup: `~/.config/quickshell/Dock.qml.bak-2026-12-08-anim`.
- Backups: `~/src/hyprland-scroll-overview/PhoneTouch.cpp.bak-2026-12-08-dock`, `~/.config/quickshell/{Status,Dock,Gestures,NavBar,shell}.qml.bak-2026-12-08-dock`.

### 2026-12-08: keyboard: symbols, digits and accents as text (Droidloom apps)

- In Android apps (Droidloom) only letters typed: wvkbd sends every character that has no key of its own (symbols layer `Copy` keys, the iPad layout's drag-down digits / symbols, accent alts) by uploading a temporary keymap with that character on keycode 127 and pressing it; Droidloom maps keys to Android through its own layout and drops them.
- **wvkbd** (`keyboard.c`, `keyboard.h`, `main.c`; patch regenerated): with `--auto` it keeps the `zwp_input_method_v2` (`kb->im`) and whether a text field is active (`im_active`, updated on each `done`, which also counts `im_serial`). While a field is active, `kbd_type_unicode` and `Copy` keys send the character with `commit_string` + `commit(serial)` (Droidloom's `HostInputMethod` gets it as text). No active field, or Ctrl / Alt / Super / AltGr held: the old keymap trick. Letters, digits on their own keys, Enter, Backspace, arrows stay key events.
- Backups: `~/src/wvkbd/{main,keyboard}.c.bak-2026-12-08-im`, `keyboard.h.bak-2026-12-08-im`, `~/.local/bin/wvkbd-mobintl.bak-2026-12-08-im`.

### 2026-12-08: APK updater for Droidloom; Quickshell rebuilt against Qt 6.12.1

- `rust/nx769j-apk-update` (new, in `~/.local/bin`): reads `~/.config/nx769j-apk-update/apps.conf` (`<package> <source> [filter]`; created with Firefox on first run), sources `mozilla` (product-details `mobile_versions.json` -> archive.mozilla.org fenix arm64 APK), `fdroid` (`f-droid.org/api/v1/packages/<pkg>`, compares versionCode), `github:owner/repo` (latest release, APK asset with the filter text, else arm64 / universal / any). Installed version from Android over adb (`10.177.0.2:5555`, the Droidloom cell; `dumpsys package`), install with `droidloomctl install` (keeps data; Android refuses another signing key). HTTP via `curl --proto =https`, downloads in `~/.cache/nx769j-apk-update/`. Commands `update` (default), `check`, `list`, `install <apk|https-url>`.
- `rootfs/bin/nx769j-apk-update-window` + `nx769j-apk-update.desktop` + `nx769j-apk-update.svg` (our robot penguin): the updater in a kitty window from the app drawer.
- Quickshell: ALARM's 0.3.2-1 was built against Qt 6.12.0 (warning in the log, panels sometimes stopped taking touches). Rebuilt on the phone from Arch's PKGBUILD (`~/src/quickshell-pkg`, pkgrel 1.1; source switched to the GitHub mirror `quickshell-mirror/quickshell#tag=v0.3.2` because git.outfoxxed.me answered 500), installed with `pacman -U`. A new ALARM release (pkgrel 2+) replaces it normally. Rebuild again when Qt changes and ALARM lags: `makepkg -sf` there.

### 2026-12-08: shorter island

- `Theme.qml`: `islandWidth` 210 -> 180 (same centre, `islandShift` -20). The drawer / quick-settings pull zones follow it (`islandLeft` / `islandRight`).

### 2026-12-08: default gradient border back; rounder corners

- `nx769j.lua`: the `border_size = 0` override is gone, so `hyprland.lua`'s default applies again (2 px, `rgba(33ccffee)` -> `rgba(00ff99ee)` 45 deg on the focused window, `rgba(595959aa)` on the others). `decoration.rounding = 30` (was 12; 20 first). Shadow stays off.

### 2026-12-08: smaller window gaps

- `nx769j.lua`: `general.gaps_out = 6`, `gaps_in = 4` (were `hyprland.lua`'s 20 / 5): the windows use more of the screen. Fullscreen (`f[1]`) keeps 0.

### 2026-12-08: volume bar on the right edge (hardware keys); no volume in quick settings

- The volume keys already worked: `pmic_resin` = KEY_VOLUMEDOWN, `gpio-keys` = KEY_VOLUMEUP, bound in `hyprland.lua` to `wpctl set-volume` 5 % (repeating, also locked).
- `VolumeOsd.qml` (new; in `shell.qml` before the alarm ringer): slides in from the right (260 ms OutCubic) on any change of the default sink's volume or mute (not in the first 3 s after start), hides 2.5 s after the last change / touch. A black pill (60 x 300) with the mint `#00ffb7` level inside it, 8 px of black all round like a border (white 40 % when muted), never shorter than a circle at the bottom, which holds the speaker icon; the percentage at the top. (Tried the other way round first: a slim track with the level wider than it.) Drag on it sets the volume (`Status.setVolume`, which also unmutes); a tap on the icon end mutes / unmutes (`Status.toggleMute()`, new), a tap elsewhere sets the volume. (First version, same night: a separate round white mute button below; dropped by the user.)
- `VolumeIcon.qml` (new): the laptop island's speaker icon (`~/.config/quickshell/modules/VolumeIcon.qml`, the volume pill under the calendar button), copied as is (only default colours), with the laptop's animation: `level` smoothed 220 ms OutCubic, so the three waves fill one after another.
- `QuickPanel.qml`: the volume `PillSlider` is gone (brightness stays).
- Backup: `~/.config/quickshell.bak-2026-12-08-volumen.tgz`.

### 2026-12-08: Droidloom (Android apps as Wayland windows), Firefox for Android

- `/etc/pacman.conf`: repo `[droidloom]` (`SigLevel = Never`: upstream ships no pacman key; `Server = https://denialwm.github.io/droidloom/$arch`), backup `/etc/pacman.conf.bak-2026-12-08`. Installed `droidloom-runtime` / `droidloom-image` 0.1.0-63 (+ `droidloom-base`, `android-tools`), ~2.6 GB. No Google apps (user choice; adding them later needs the Android data reset).
- First setup as root (no polkit agent in the session): `/usr/lib/droidloom/droidloom-package-helper setup --uid 1000 --data-home ~/.local/share --state-home ~/.local/state`. Renders natively on the Adreno (`msm`, renderD128, Mesa). `droidloomctl start` from the Hyprland session (needs its env); the user unit `droidloom.service` is enabled and hangs off `graphical-session.target` <- `hyprland-session.target`, so it starts with the session. Boot ~1 min.
- Firefox for Android 161.0.1 (official `archive.mozilla.org/pub/fenix/releases/.../fenix-*.multi.android-arm64-v8a.apk`, kept in `~/Downloads/`): `droidloomctl install <apk>`, `droidloomctl launch org.mozilla.firefox`. Each app gets `~/.local/share/applications/droidloom-<hash>.desktop` (so it shows in the app drawer; the Linux Firefox is also called "Firefox").
- The Linux Firefox is gone (user request): `make uninstall` of mobile-config-firefox (`~/src/mobile-config-firefox`), `pacman -Rns firefox`, `/usr/lib/firefox` leftovers removed. The old profile `~/.config/mozilla/` is kept (the user's data). `Dock.qml`: "firefox" -> `droidloom-f4f9bb365ee1c8a24aa94a12a2b0354c` (Firefox for Android; id changed later the same day, see above). `xdg-mime` default for http / https / text/html -> that entry. `SelectionMenu.qml` already lists `org.mozilla.firefox` (the Android window's class) as having its own menu.
- Useful: `droidloomctl stop|logs -n 500|crashes|applications|window-mode|dpi`. Text fields use the compositor's IME (`zwp_text_input_v3`, wvkbd); Android keyboard apps are not supported.

### 2026-12-08: Firefox "minimal" tried and reverted

- A `user.js` + `chrome/userChrome.css` in the profile (dark theme, one bottom bar: address pill, tab counter, menu). The user saw little difference and asked to undo it: both files removed and `prefs.js` restored from `prefs.js.bak-2026-12-08` (with Firefox closed). Note: closing the window leaves Firefox running; profile changes need the process to quit (`pkill -TERM -x firefox` saves the session).

### 2026-12-08: touches lost to the shell's invisible strips

- Calendar ‹ › did nothing: the bar's pull zones (app drawer left, quick settings right, `barHeight + 6` = 66 px tall, layers above the island) covered the island card's top row. `Status.islandOpen` (set by `Island.qml`); `QuickPanel.qml` / `AppDrawer.qml` pull zones are 0 px tall while it is true.
- Firefox fullscreen, menu button (bottom right) did nothing: the NavBar reserves nothing in fullscreen, so the app's toolbar reached the bottom gesture strip and the right edge strip. `Gestures.qml`: side edge strips end `edgeClear` (80 px) above the bottom bar; in fullscreen the bottom strip is only the middle 40 % (no new-workspace corner there).
- Backup: `~/.config/quickshell.bak-2026-12-08-toques.tgz`.

### 2026-12-08: bottom bar: up, then sideways, walks the open windows

- `Gestures.qml`: the bottom DragHandler now tracks both axes. Once the finger has gone up more than `homeDistance` (40 px) and then sideways half a `scrubStep` (80 px), it is "scrubbing": every 80 px left / right dispatches `hl.dsp.focus({ direction = "left"|"right" })`, so the scrolling layout slides to the next column's window; the floating dock is hidden. Let go while scrubbing: nothing else (no overview, no dock); you stay on the window reached. The pill shrinks to 60 px and slides with the finger meanwhile. Not in the bottom-left corner (new workspace). Backup: `~/.config/quickshell/Gestures.qml.bak-2026-12-08`.

### 2026-12-08: no window border, no shadow

- `nx769j.lua`: `general.border_size = 0`, `decoration.shadow` off. Tried before, the same night, and dropped by the user: a 2 px black border on the focused window (overrides `hyprland.lua`'s gradient border; `require("nx769j")` is at its end). Before that, the same night: a shadow only on the focused window (range 26, then 10), dropped by the user.
- Tried first and dropped the same night: `FocusScale.cpp` in the plugin, a `Render::IWindowTransformer` drawing the unfocused tiled windows at 96 / 98 %. In the overview the shrunk windows showed a frame at their real size, and after a fix (off while `scrollOverviews()` is not empty) the long swipe stopped opening the overview. Removed from the plugin (`main.cpp` / `Makefile` back from `.bak-2026-12-08`); the code is kept on the phone in `~/src/focusscale-retirado/`.

### 2026-12-08: island system view, text only

- `SysHtopView.qml`: the CPU / memory `MiniGraph`s and the per-core bars are gone (user request); only the htop-like text is left (CPU total %, Mem / Swp, Tasks / Load, Uptime, top 3), full width. `MiniGraph.qml` and the history in `SysInfo.qml` are now unused. Backup: `~/.config/quickshell/SysHtopView.qml.bak-2026-12-08`.

### 2026-12-07: wallpaper rotation without a jump; no GIF in quick settings

- `Wallpaper.qml` rewritten: on rotation both `Image`s re-decoded (their `sourceSize` was bound to the width) and the hidden one still held the *previous* wallpaper, so it showed for a moment, then the current one jumped in. Now every change (new file or new size, debounced 60 ms) loads into the hidden `Image` with `sourceSize` = screen size in pixels (both axes + `PreserveAspectCrop`: decoded already cropped, sharp), fades it in (450 ms new file, 280 ms rotation) and only then empties the old one. Quickshell stays (no hyprpaper).
- `QuickPanel.qml` / `Status.qml` / `shell.qml`: the GIF next to the big clock, its picker, `clockGif` and `qs ipc call panel gifs` are gone (user request). `~/Pictures/gifs` and `~/.local/state/nx769j-clock-gif` stay on the phone, unused.
- Backup on the phone: `~/.config/quickshell.bak-2026-12-07-gif-rotacion.tgz`.

### 2026-12-07: wallpapers by Quickshell, picker in the island

- No hyprpaper on the phone (until now Hyprland's default wallpaper showed): `Wallpaper.qml`, a `WlrLayer.Background` full-screen layer, image cropped to fill (`PreserveAspectCrop`, decoded at screen size), cross-fade 450 ms between two `Image`s, black when none. File name in `Status.wallpaper`, kept in `~/.local/state/nx769j-wallpaper` (`Status.setWallpaper()`), folder `~/Pictures/wallpapers` (the laptop's 21 copied there).
- `WallpaperPicker.qml`: after the laptop island's picker (thumbnails radius 12, faint outline, white outline + white dot on the one in use, zoom 1.04 on press, timer-sand placeholder while decoding) but portrait thumbnails 112 x 224 in two rows that scroll sideways (`GridView` `FlowTopToBottom`, horizontal flick only), so the island's vertical open / close drag never fights the scrolling. `FolderListModel`: new files show up alone. Opened at the one in use.
- `Island.qml`: `mode` "sys" (default) / "wallpaper" (`openWallpapers()`), back to "sys" once closed; `SysInfo` polls only in "sys". `QuickPanel.qml`: "Fondo" button (`image-x-generic` from MacTahoe, white + thickened) in the Más card (a fifth tile, so a second row), closes the panel and opens the picker; gets `island` from `shell.qml`. IPC: `qs ipc call island wallpapers`.
- Backup on the phone: `~/.config/quickshell.bak-2026-12-07-fondos.tgz`.

### 2026-12-07: keyboard corners filled white

- **wvkbd** (`drw.c`, `drw.h`, `keyboard.c`, `main.c`; patch regenerated): outside the board's rounded top corners the surface is now the space bar's white (`drw_corner_fill` = `schemes[0].fg`) instead of transparent, so with an app fullscreen no desktop shows beside the corners. `kbd_draw_layout` fills the whole surface white before the rounded board; `drw_fill_rounded_clipped` (partial redraws) paints the clip white instead of clearing it.
- Tried first and reverted: exclusive zone minus the rounding (windows reaching behind the corners). It hid the bottom 28 px of the app, Firefox's address bar text included.
- Restarting it by hand: use the full path `~/.local/bin/wvkbd-mobintl -H 400 -L 260 --hidden --auto` (as `hyprland.lua` does): a bare `wvkbd-mobintl` runs the old copy in `/usr/local/bin`. Backups: `~/src/wvkbd/{main,drw,keyboard}.c.bak-2026-12-07`, `drw.h.bak-2026-12-07`, `~/.local/bin/wvkbd-mobintl.bak-2026-12-07`.

### 2026-12-07: the island follows the finger (elastic)

- `Island.qml`: `expanded` is now read-only (`progress > 0 || dragging`); `progress` 0..1 drives size, centre offset, y, radius, scrim and fades (`mix()`); past 1 a rubber band (`1 + 0.25 * (1 - 1 / (1 + 2.5 * over))`, `stretchPx` = (progress - 1) x 220: taller, 6 % of it wider, the card kept in the middle). Drag on the capsule (closed or open) and on the scrim (open, anywhere): finger px / `openDistance` (open height - closed height). Let go: past a quarter in the pulled direction goes on. Open = `SpringAnimation` (spring 3.2, damping 0.3: the bounce), close = OutCubic. A watchdog settles a drag whose release got lost. The card is a column: future panels go in it and the open height follows.
- Backup on the phone: `~/.config/quickshell/Island.qml.bak-2026-12-07b`.

### 2026-12-07: no battery % in the status bar

- `StatusBar.qml`: the percentage next to the battery icon is gone (user request); the icon's fill still shows the level.

### 2026-12-07: iPhone-like island with the laptop's system view; taller bar

- `Island.qml`: capsule black, no border, 210 x 48 (was ~92 x 22), stays with an app fullscreen (the fullscreen pull strip is gone), 20 px left of the centre while closed (`Theme.islandWidth/Height/Shift`; the app drawer and quick settings pull zones now end at its edges, `Theme.islandLeft/Right`), compact icon 21 / text 16; open: black card, radius 40. Its content is now the laptop island's SysInfo pill (the one under the player in the intermediate menu): `SysHtopView.qml` (CPU / memory `MiniGraph`s on the left, htop-like header on the right: a bar per core + total, Mem / Swp, Tasks / Load, Uptime, top 3 processes; labels mint, colours by threshold `Theme.cpuLine/cpuFill/memLine/memFill`). Font 14, graphs 150 px wide (the island is wider than the laptop's).
- `SysInfo.qml`: the laptop's backend, polling only while the island is open (1 s `/proc/stat` + meminfo + loadavg + uptime, 2 s `top -bn2` for the processes); total CPU from `/proc/stat` (the laptop takes `top`'s user %). History kept between openings.
- The old card (Meter rows, temperatures, battery watts) and `nx769j-sysmon` are gone (`Meter.qml`, `shell/nx769j-sysmon` removed; `/usr/local/bin/nx769j-sysmon` is still on the phone, unused).
- `Theme.qml`: `barHeight` 36 -> 60 (room for the 48 px island; apps lose 24 px of height), `barFontSize` 16, `barGlyph` 19. Everything else follows `Theme.barHeight`.
- Planned: the island as a control centre for the open apps.

### 2026-12-07: quick settings restyled after the laptop's island

- Reference: the laptop's `~/.config/quickshell` (island `AccessPill` of calendar / volume / wifi / Tailscale, `M3.qml` dark palette, `M3Card` entrance, `BatteryPanel` session buttons, `VolumePanel` M3 slider). Read only, never edited.
- `Theme.qml`: `qs*` palette. Panel and cards all black (user request), mint `#00ffb7` accent, pills: mint / `#000` icon, white / `#121212` icon, Tailscale on `#0d1a0d` with white icon and border, off `#1a1a1a` / `#666` icon / `#333` border.
- `QuickTile.qml` rewritten: icon only (no label shown; user request), squircle radius 0.275 x side like the island pills, 1 px border, `kind` = mint (default) / white (Wi‑Fi, Datos, Bluetooth) / vpn (Tailscale) / action (Bloquear, Reiniciar, Apagar: always white; armed = mint + mint ring growing in with OutBack, instead of the "¿Seguro?" text). Press: lighter (x1.35) and scale 1.06, the island's hover. The old oval / square morph and per-tile pop-in are gone.
- `SectionCard.qml` (new): the island's M3Card entrance (fade + 10 px drop, OutCubic, 70 + order x 55 ms) each time its stage shows; no titles, no padding, black (only groups and staggers). Stage 1: the 8 buttons; stage 2: sliders, Más grid, power row (8 px apart).
- `PillSlider.qml` rewritten as the island's M3 slider: icon, thick track, vertical pill handle (thinner while dragging), stop dot, value in %; mint, grey when muted. 44 px tall for the finger.
- `QuickPanel.qml`: black rounded sheet with shadow, 14 px margins, 10 px gaps everywhere; the flying clock now includes `clockRow` in its target position. Backups on the phone: `~/.config/quickshell.bak-2026-12-07-isla.tgz`.
- Deploying several files: copy them to `~/.cache/qs-stage/` first, then `cp` them together (one reload, no half-updated set) and `touch` one.

### 2026-12-07: side edges: a black membrane; left = back, right = forward

- `Gestures.qml`: the round button with an arrow is gone. A black bulge (`Shape`, two cubic curves, CurveRenderer) grows out of the edge under the finger and follows it up and down; depth = 58 x (1 - e^(-pull/75)) (rubber band), taller as it stretches; let go, it springs back into the edge (`SpringAnimation` spring 4.5, damping 0.32). No outline, no colour change (user request).
- Left edge = back (as before: closes the island / recents / keyboard, else `XF86Back`); right edge = forward (`XF86Forward`, the browser's next page). Backup: `~/.config/quickshell/Gestures.qml.bak-2026-12-07`.

### 2026-12-07: GIF next to the big clock; Spanish date on the lock screen

- `QuickPanel.qml`: in stage 2 the clock row has the chosen GIF (`AnimatedImage`, 58 px, plays only while the panel is in stage 2) at its right edge, on the line of the time. Tapping it opens a picker over the card (`gifPicking`; `FolderListModel` of `~/Pictures/gifs`, 4 columns, first frame only as thumbnails, "Ninguno" first); it closes when the panel leaves stage 2. Nothing chosen: a dim outlined square with a `gif_box` icon. IPC for tests: `qs ipc call panel gifs`.
- `Status.qml`: `clockGif` (file name, "" = none) kept in `~/.local/state/nx769j-clock-gif` (FileView, `setClockGif()`).
- `rootfs/greeter/nx769j-lock`: `export LANG=es_ES.UTF-8`. The lock inherited Hyprland's `LANG=C` and showed "Monday, 7 de December" (the Python greeter did the same; the login screen already set it in `nx769j-greeter-session`).
- Deploying from the laptop: `tar x` replaces the file (new inode) and Quickshell sometimes misses it; `touch` the file afterwards to reload.

### 2026-12-07: quick settings icons from MacTahoe

- `rootfs/shell/icons/`: 32 symbolic SVGs from vinceliuice/MacTahoe-icon-theme (GPL-3.0, `COPYING` + `README.md` in the folder; commit `839848b`), every fill set to white; `flashlight.svg` drawn by us (the theme has no torch). Names are the theme's without `-symbolic`.
- `SymIcon.qml` (new): `Image` (sourceSize x2 for the scale-2 panel) + `MultiEffect` colorization 1.0 with `color`, so the white SVG takes the ink colour and keeps its own alpha (dim signal bars, slashed icons); the colour animates like before.
- `QuickTile.qml` / `PillSlider.qml`: `SymIcon` (28 / 20 px) instead of the Material Symbols `Icon`; `icon` is now an icon file name. `QuickPanel.qml`: every button and slider uses a MacTahoe name; `wifiSym()` / `cellSym()` pick the signal icon (same thresholds as `Status.wifiIcon/cellIcon`, which the status bar still uses). Volume icon has low / medium / high. Rotation uses `budgie-rotation-button` (the theme's `rotation-allowed` is the same arrow as Reiniciar). Bluetooth connected shows the plain icon (the device name is the label). Tailscale keeps its dots.
- Backup on the phone: `~/.config/quickshell.bak-2026-12-07-iconos.tgz`.
- Bolder (user request): `tools/thicken-icons.py 0.4 SRC DST` adds a white outline to every shape (and drops the `stroke-width`s Inkscape leaves on shapes without stroke, which otherwise turned into blobs). The theme's own `bold/` variant covers only 16 of the 32. `flashlight.svg` stroke 1.4.

### 2026-12-07: nx769j-greeter in Rust (no Python left on the phone)

- `rust/nx769j-greeter` (gtk4 0.11 + gtk4-session-lock 0.5): `greetd.rs` (greetd IPC), `modem.rs` (ModemManager over D-Bus: wait for the modem, SIM PIN), `main.rs` (UI: login and `--lock`, scrambled PIN keypad, password keyboard, status line). Same screens, files and app id as the Python one.
- `rust/nx769j-auth`: shared library (PAM conversation + scrypt PIN file) used by `nx769j-pin` and the greeter; `pam.rs` and the test vector moved here from `nx769j-pin`.
- Tested on the phone: lock (wrong PIN shows the attempts left, password keyboard, unlock) and a full reboot as greetd greeter (modem search, SIM PIN, password, Hyprland session).
- Never wrap the lock in `timeout`: killing it leaves the session locked with no surface (recovered with `nx769j-lock`, `allow_session_lock_restore`).
- Python version in `/usr/local/lib/nx769j-python/nx769j-greeter`; removed from `rootfs/greeter/`.

### 2026-12-07: nx769j-charger in Rust

- `rust/nx769j-charger`: same logic (screen off, LED trigger, EVIOCGRAB on `pmic_pwrkey`, poll, 2 s long press -> reboot, 4 s unplugged -> poweroff, SIGTERM restores). Tested on the phone: green LED when full, unplug powers off, long press boots.
- Fix (also a latent bug of the Python one): restore now unblanks `fb0` before `bl_power` / `brightness`. After ~1 min blanked the DPU disables the DSI encoder (`encoder is disabled`) and the backlight writes fail with EINVAL; the old order only worked in short charges. `systemd-backlight` still saved 844, so no harm done.
- Python version in `/usr/local/lib/nx769j-python/`. Only `nx769j-greeter` is left in Python.

### 2026-12-07: four Python tools rewritten in Rust (from the laptop)

- `rust/`: Cargo workspace with `nx769j-wait-sns` (raw AF_QIPCRTR socket), `nx769j-radio-status` (`iw` + `mmcli -J`, serde_json; same JSON, keys in another order), `nx769j-rotate` (`monitor-sensor` thread + SIGUSR1 via signal-hook, same files and `hyprctl reload`), `nx769j-pin` (rpassword, scrypt N=2^14 r=8 p=1 like `hashlib.scrypt`, own libpam FFI in `pam.rs`; test vector from Python in `tests/`, `examples/pamcheck.rs` to test the PAM conversation).
- Installed in `/usr/local/bin` on the phone; Python versions moved to `/usr/local/lib/nx769j-python/` (to go back: copy them over). Python scripts removed from `rootfs/` (still in git history).
- Tested: rotation both ways, bar wifi/cell, SNS wait, PIN set with the Rust tool unlocks the lock screen. RSS: rotate 15.3 -> 5.9 MB, radio-status 1.9 MB.
- Left in Python: `nx769j-greeter` (GTK4 + session lock + PAM) and `nx769j-charger` (done later the same day); `tools/` dev scripts.

### 2026-12-07: fix: only the first button of each stage popped in

- `QuickTile.qml`: `pop` had a binding (`shownIn ? 1 : 0`) that set it
  back to 1 right after `popIn` reset it to 0, so the tiles with a delay
  (`order > 0`) animated from 1 to 1. Now `pop` is a plain value
  (initialised in `Component.onCompleted`) and the animation has `from: 0`.

### 2026-12-07: button pop-in with a fixed duration

- `QuickTile.qml`: the pop-in is now a `NumberAnimation` (750 ms,
  `Easing.OutBack`, overshoot 2.2) instead of a `SpringAnimation` (too
  fast and hard to tune), stagger 70 ms per tile.

### 2026-12-07: slower button spring

- `QuickTile.qml`: pop-in slower: spring 2.2, damping 0.18, mass 1.4,
  stagger 55 ms per tile; pop-out 220 ms.

### 2026-12-07: quick settings: more blur, buttons spring in

- `QuickPanel.qml`: background blur `blurMax` 64, `blurMultiplier` 0.6,
  near full already in stage 1 (`0.8 * p1 + 0.2 * e`); dim 0.3 + 0.2.
- `QuickTile.qml`: `shownIn` / `order` / `pop`. When its row appears
  (stage 1 tiles at `p1 > 0.3`, stage 2 tiles and power buttons at
  `e > 0.3`) each tile pops in with a `SpringAnimation` (scale 0.55 -> 1
  past and back, small drop from above, fade), staggered 28 ms per
  `order`, so each stage unfolds as a wave; it pops out in 140 ms. Done
  with `transform` (Scale + Translate), so it never relayouts.

### 2026-12-07: gap above the power buttons

- `QuickPanel.qml`: the Bloquear / Reiniciar / Apagar row has
  `Layout.topMargin: 14` (24 px from the toggles instead of 10), to set
  the actions apart from the toggles.

### 2026-12-07: quick settings buttons shorter, bordered

- `QuickTile.qml`: height = 0.74 x width. 1.5 px border in the ink colour
  (white when off, `#121212` when on), animated like the icon and text.

### 2026-12-07: quick settings buttons, oval off / square on

- `QuickTile.qml`: height = 0.86 x width (a little wider than tall).
  Off: fully rounded (oval, radius = height / 2); on (or power buttons):
  radius 26, a rounded square; the radius animates (`animNormal`).

### 2026-12-07: square quick settings buttons

- `QuickTile.qml`: square (`implicitHeight` = its width from the grid),
  radius 26, icon 30 px, label 12 px. Power buttons (`QuickPanel.qml`)
  stay wide, 76 px tall.

### 2026-12-07: quick settings in two stages

- `QuickPanel.qml` rewritten. `progress` now goes 0 (hidden) -> 1 (stage
  1) -> 2 (full), past 2 rubber band (`stretchPx`). Stage 1: the card
  stops just below the status bar, which stays sharp (blur and dim start
  under it), with 8 buttons in a 4x2 grid: USB, Wi‑Fi, Datos, Tailscale /
  Linterna, Bluetooth, Traductor, Rotación. Pulling on grows stage 2 (`e`
  0..1): the bar fades (`Status.quickPanel = e`), its clock flies into a
  big Caskaydia clock with the date below, then brightness and volume
  (`PillSlider`, side to side), the 8 buttons, Alarma, Grabar, Micro, QR,
  and Bloquear / Reiniciar / Apagar (second tap to confirm). Finger px <->
  progress via `toPx`/`fromPx` (`_d1` stage 1 height, `_d2` sections'
  height, fixed per drag); let go: next stage past a quarter in the pulled
  direction. Spring (`SpringAnimation`) into stage 1 from above (overshoot
  only moves the card down, `bouncing1`) and into stage 2; eased otherwise.
  Drag works on the bar zone, on the card and on the dimmed screen
  (`QuickDrag.qml`, separate file: inline `component`s in these
  PanelWindows fail with "is not a type"). IPC: `qs ipc call panel full`.
- `QuickTile.qml` (new): square button, icon + label inside; on = white
  (`Theme.btnOn`) with `#121212` text (`Theme.btnOnText`), off = dark,
  `available: false` = dimmed placeholder. Power buttons always white,
  red when armed. `PillSlider.qml`: white fill, dark icon.
- `Status.qml`: mic mute (PipeWire default source), `usbLinked` (usb0
  operstate; tapping USB copies `ssh user@<usb0 address>` with wl-copy),
  Tailscale (`tailscale status` / `up` / `down`, dimmed while not installed).
- No backend yet (dimmed): Tailscale (not installed), Linterna (no torch
  LED in /sys/class/leds), Traductor, Alarma, Grabar (no wf-recorder), QR.
  Datos only shows state: switching it needs a flag in the root
  `nx769j-mobile-data` loop.
- `Tile.qml` and `VSlider.qml` are no longer used.

### 2026-12-07: status bar stays in fullscreen, Caskaydia font

- `StatusBar.qml`: no longer hidden when an app is fullscreen (three
  fingers); it keeps its exclusive zone, so the maximized app starts below
  it. Clock, glyphs and battery % now use kitty's font (`Theme.barFont`,
  CaskaydiaCove NF) via the new `BarText.qml` / `BarGlyph.qml`; Bluetooth,
  wifi, mobile network and the charging bolt are Nerd Font `nf-md-*`
  codepoints instead of Material Symbols. Bigger (`barFontSize` 15,
  `barGlyph` 18) and lower: `barHeight` 28 -> 36 with `Theme.barTop` (8 px)
  of room above the content. (Inline `component`s inside this
  PanelWindow failed with "is not a type", hence the separate files.)
- `BatteryGlyph.qml`: fill always white (no green when charging, no red
  at low level).
- `Island.qml`: in fullscreen the capsule stays hidden; a pull down on the
  top centre (`pullStrip`, 30 % wide) opens the card. Closed capsule moved
  down by `barTop` to stay centred on the bar's content.
- `QuickPanel.qml`: its pull zone now also works in fullscreen; the flying
  clock starts in the bar's font/size/position.

### 2026-12-07: GitHub CLI on the dock

- `nx769j-gh` (`~/.local/bin`, repo `rootfs/bin/`): opens kitty in
  `~/src/9SproARCH`, runs `gh auth login` if there is no account, then an
  interactive zsh. Desktop entry `nx769j-github` + icon (GitHub mark from
  primer/octicons `mark-github-24`, MIT, on a dark tile) in `~/.local/share`, added last to the
  `apps` list in `Dock.qml`. `github-cli` comes from pacman (needs sudo).
- No git identity on the phone clone: commits are made with
  `git -c user.name=idrode -c user.email=312248870+idrode@users.noreply.github.com`.

### 2026-12-07: keyboard shows on a tapped text field only

- **wvkbd** (`~/src/wvkbd/main.c`, patch regenerated with
  `git -C ~/src/wvkbd diff > rootfs/wvkbd/0001-phone-keyboard.patch`):
  `--auto` is back. Auto-show needs a tap: the plugin's SIGRTMIN+1
  (`PhoneTouch.cpp`, sent ~150 ms after a short tap on a window) within
  1 s of the activate, in either order. Debounce: show once the field stays
  active 120 ms, hide once it stays inactive 800 ms (was 300). Before,
  Firefox flipped activate/deactivate when the keyboard resized it, each
  flip destroyed/created the layer, and the fading old layers kept their
  space: three keyboards stacked, windows pushed up.
- **`~/.config/hypr/hyprland.lua`** (not in the repo): starts
  `wvkbd-mobintl -H 400 -L 260 --hidden --auto` and adds
  `hl.layer_rule({ name = "wvkbd-no-anim", match = { namespace = "^wvkbd$" }, no_anim = true })`.
- **`Gestures.qml`**: the bottom-right corner swipe that toggled the
  keyboard is removed (user request); that corner now acts like the rest of
  the bottom edge. Hiding by hand: the back swipe from a side edge.

### 2026-12-06: Termux-style text selection

Goal: copy / paste on the touchscreen as comfortable as in Termux, in kitty
and the other apps.

- **kitty** (plugin `PhoneTouch.cpp`): a one-finger long press (450 ms, still)
  on kitty sends kitty a double click held down with *super*, so the word
  under the finger is selected and moving on extends it word by word. On
  lift the plugin posts socket2 `phonetouch>>ksel,ax,ay,bx,by` (ends of the
  selection). A touch near a handle sends a *super + right button* drag
  (`mouse_selection extend`). `kitty.conf` maps `super+left press /
  doublepress / click` and `super+right press` in `grabbed,ungrabbed`, so
  it works inside apps that grab the mouse (nvim, Claude Code).
- **Other socket2 events** from the plugin, for every app: `phonetouch>>down,x,y`
  (touch outside the shell layers), `phonetouch>>hold,x,y` (one-finger long
  press), `hgrab` (handle grabbed), `kclear` (kitty selection dropped).
  hyprctl commands: `touchpos`, `kselclear` (drops the kitty selection via
  `kitty @ action clear_selection` and the handles), `kseltest X Y [X2 Y2]`
  (tests the kitty selection without a finger, prints focus info).
- **Virtual mouse** `nx769j-vpointer` (`rootfs/vpointer/`, built in
  `~/src/nx769j-vpointer`, started from `nx769j.lua`): the phone has no
  pointer device, and Hyprland's `setPointerFocus` refuses without one
  (`anyHidHasCap(POINTER)`), so the synthetic clicks never reached kitty.
  Should be installed to `/usr/local/bin` eventually (needs sudo).
- **Quickshell**: `SelectionMenu.qml` no longer hides after 5 s (only on a
  touch elsewhere, an action, a window change or a cleared selection);
  long press with nothing selected → "Pegar" bubble (plus "Seleccionar
  todo" outside terminals) if the clipboard has something; in kitty that is
  decided on lift (`ksel`), since kitty sets the primary selection then.
  Copiar / Pegar in kitty call `hyprctl kselclear`. Not shown at all in
  Firefox / Chromium (they have their own touch menu; two menus were
  confusing). New `SelectionHandles.qml`: two click-through drops at the
  ends (the plugin catches the touch before the layer).
- Known limits: the handles sit at the finger positions, not at the exact
  cell edges (kitty gives no selection geometry); while the app in kitty
  redraws the selected text, kitty clears the selection.
