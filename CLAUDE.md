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
| `~/src/droidloom-insets` (Hyprland plugin: keyboard height for Android windows, `make`) | `rootfs/droidloom-insets/` |
| `/usr/local/bin/nx769j-*` | `rootfs/bin/`, `rootfs/greeter/`, ... (see `rootfs/README.md`) |
| `~/src/wvkbd` (on-screen keyboard) | `rootfs/wvkbd/` |
| `/usr/local/bin/nx769j-{greeter,charger,pin,rotate,radio-status,wait-sns}` (Rust binaries; the old Python ones are kept in `/usr/local/lib/nx769j-python/`) | `rust/` (Cargo workspace; built on the laptop, same aarch64 + glibc, `cargo build --release`, then copy `target/release/nx769j-*`; the greeter needs `gtk4-layer-shell` installed on the laptop too) |

Every new file gets a row in `rootfs/README.md` (destination and purpose,
EN / ES). Notable progress goes to `docs/PROGRESS.md` (EN and ES lines) and,
if it changes the status table, to `README.md` and `README.es.md`.

### 2027-01-01 (21:15): the reset after waking, caught: the modem crashes and its restart takes the phone down (on the phone)

- `rootfs/rastro/` and the short wakes (18:55 entry) are installed since 19:12; `rootfs/caja/` (new: the kernel log on disk, with fsync, each second for 30 s after waking) since about 20:45.
- Reset at 20:55, on unlocking. Last lines: modem `fatal error received: lte_rrc_llc.c:7712 … DS_3GPP_BEARER_SWITCH_COMPLETE_IND not rcvd from DS in 2600ms`, `recovering modem`, `ipa: received modem starting event`, then nothing. Wi-Fi had come back well: not PCIe. One case recorded; that the 12 before are the same is not proven.
- Main suspect, not tested: our IPA uses SM8550's `ipa_data_v5_5`, without `modem_halt_channels` (only Kaanapali has it).
- Steps, the OnePlus 12R's sleep work and what is left of nx769j-push: **`docs/PENDIENTE.md`**.

### 2027-01-01 (18:55): resets asleep and battery: a trace, a guard, short wakes; NOT INSTALLED yet (on the phone)

- **Resets**: 25 since 9 Dec, all in s2idle: 13 in ~3,400 suspends with the Wi-Fi chip off (0.38 %), 10 in ~6,350 with Wi-Fi up (0.16 %). Cause not proven. Two candidates, both fixed upstream in `perpetua/v7.4`: (1) PCIe: no link on resume turns the controller off and the PCI core then reads it (20a2d2b2e3, from PR #398); (2) RPMh: a wait without limit for the power controller (`rpmh-rsc.c:665`; e26380a87d + ff3f8d782f, PR #401; seen by them on an Edge 70 and a OnePlus 12R after a sleep). (1) alone does not explain why 6 of the last 9 came at an RTC alarm after minutes without the usual wakes.
- **`rootfs/rastro/`** (new, `sudo sh ~/rastro.sh`; `quitar` removes it): module that writes in 6 bytes of the PMIC (stock's `alarm-log`, 0x7176, unused here) which device callback was running and when, read back at the next boot into `/var/log/nx769j-rastro.log`; notes which interrupt ends each sleep; and does (1) without a new kernel (`guard=1`). Built with W=1, all its symbols are exported by the running kernel, the name decoder checked. **Never loaded yet.** Not loaded after two deaths within a minute of loading it.
- **Wakes every ~51 s**: WhatsApp's server sends one small packet over a connection that is alive (8 disconnections in 1,485 suspends), most likely its `urn:xmpp:ping`. Wasap then threw that connection away and made another, and the phone stayed awake 18 s. Now (`~/src/wasap/src/nap.rs`, branch `push`) it keeps it and, if nothing else came, marks `$XDG_RUNTIME_DIR/nx769j-nap`; `nx769j-autosleep` then suspends at once. Any other wake keeps the 15 s. Checked: unit tests, autosleep with stand-in commands. Not checked: a real sleep. Install: `sh ~/siesta.sh` (`quitar` undoes it).
- **For the laptop**: `kernel/patches/0036` = (1); applies after 0035. (2) does not apply to our 7.3 base: better to move to `perpetua/v7.4`, which also has the WCN7850 sleep work tested on the OnePlus 12R. For XO (`aosd` is still 0) see 310c92f882, the 12R's "full SoC power collapse": BCM sleep votes, GDSCs, regulators in AUTO. SM8650 needs its own version of it. Also `CONFIG_PM_DEBUG=y`.

### 2027-01-01 (15:50): `negro`: cards, bar, dock, folders and icon tiles in kitty's background (on the phone)

- User request: `slab`, `slabTop`, `frost`, `iconTop`, `iconLow` (`Theme.qml`) are all `#1c1e26` (kitty's `dark-theme.auto.conf`), each with the opacity it had. The white veils of buttons and rows (`#24ffffff`) stay. A folder with an icon over it: the same colour, lighter (`Home.qml`).
- Checked with grim: bar pills, quick settings. Not looked at: home, dock, folders. Backup `~/.config/quickshell/.bak-kitty-2027-01-01/`.

### 2027-01-01 (15:45): `negro`: icons and folders in the quick settings' greys (on the phone)

- User request. Folders (tile, the one carried, the open card) in `Theme.frost` with the cards' hairline; the tiles of glyph icons in the grey of its buttons (`Theme.iconTop` / `iconLow`), lighter than the dock.
- `icons/negro/`: our own icons without their background (Teléfono and Mensajes in white), used by `AppIcon.qml` only in this theme; change them too when an icon changes. Android icons, Wasap, RMTube, Discord keep their own.
- Checked with grim: home, dock, an open folder. Widgets (`CryptoWidget.qml`, `MusicWidget.qml`) in `Theme.frost` too. Not checked: dragging. Backups `~/.config/quickshell/.bak-iconos-2027-01-01/`.

### 2027-01-01 (15:30): `negro`: the seconds rule is now the brightness; one tone for bar, island, dock and volume (on the phone)

- User request. `BrightnessRule.qml` replaces `SecondsRule.qml`: same 60 marks, filled up to the brightness; a sideways slide on it moves it with the finger, a tap does nothing. The hidden slide along the card's lower side stays.
- `Theme.frost` (#2e2e31): the quick settings' card as measured with grim over the darkened screen. Dock, volume bar, island (also open), the clock and icons pills (`barPill`, so the back / forward shape too) and the calendar use it, with the cards' hairline. Solid: translucent, the icons showed through even blurred, so the layer rule `nx769j-dock-blur` is gone.
- The gesture pill at the bottom (`Gestures.qml`) too, without its edge: over a black app it is hardly seen.
- Checked with grim. Not checked: a real finger on the bar. Backups `~/.config/quickshell/.bak-tono-2027-01-01/`, `nx769j.lua.bak-2027-01-01-tono`.

### 2027-01-01 (12:40): `negro` iPad-like: frosted cards, filled buttons, iOS lists (on the phone)

- User request ("toques iPad con iOS 27", above all the menus of the quick settings: settings, volume). No refraction nor waves: the liquid glass was turned down on 2026-12-29.
- `Theme.qml`: `pad` (negro with the quick settings or the island open) and `thin` (the thin-line drawing, now noctara only); `mango` is still both. `slab` translucent cards, `slabTop` nearly opaque for what opens over them. `hue("transparent", …)` gives a filled button.
- Quick settings: solid icons, pills on and off, heavier clock, date in lower case; a soft white ring instead of the orange corners (`Corners.qml` off).
- `SettingsPanel.qml`: groups in one block with a hairline between rows (`ruleAt`), iOS switches and sliders, large titles. Wi-Fi, Bluetooth, Tailscale: same titles and switches. Volume: plain capsules.
- `Dock.qml`: frosted plate, blurred by the layer rule `nx769j-dock-blur` in `nx769j.lua`.
- Checked with grim; noctara's sound page looks as before. Not checked: a finger, neo and tarjeta, on its side, the cost of the dock's blur. Backups `~/.config/quickshell/.bak-lineas-2027-01-01/`, `nx769j.lua.bak-2027-01-01-ipad`.

### 2027-01-01 (11:50): neo's magenta details in orange (on the phone)

- User request. `Theme.qml`: `magenta` / `magentaText` are now `neoOrange` #ff7a00 and `neoOrangeText` #b34700 (to be read on white); the middle CPU / memory line is #6a2a00. Older entries that say magenta in neo mean these.
- kitty `neo.conf`: errors and the magenta slots in orange too. Lock screen: the error text in `CSS_NEO` (needs building and `sudo sh ~/bloqueo.sh`).
- Backups `*.bak-2027-01-01-naranja`.

### 2027-01-01 (01:30): folding noctara's bar leaves the window in its place (on the phone)

- User report: with the bar hidden, a piece of the window before was seen on the left. Hyprland's scrolling layout gives the columns the new width but keeps the tape's offset, so the active one ends 46 px off for each window before it. `SideBar.qml`, `place()`: the active window is focused again as the room changes and once it has stopped, which puts it in its place; a workspace out of sight, when it is shown.
- Checked with `hyprctl clients`, folding and unfolding with the last and the middle window of three. Backup `SideBar.qml.bak-2027-01-01-plegar`.

### 2027-01-01 (01:20): back / forward shapes in each theme's looks; neo's backgrounds less colourful (on the phone)

- User request. `Gestures.qml`: the shape that comes out of the sides has the colour of the closed island (`Theme.barPill`). noctara and neo: a square slab with their line, hard shadow and an arrow that lights up once letting go does it (60 px); noctara's left one comes out of the side bar. negro and tarjeta keep the round one, with a thin line (kitty has the same background).
- neo: quick settings and app drawer over the blurred screen, its colours turned down (`Theme.veilFade`), under white at 62 % (`Theme.veil`), instead of cyan.
- Checked with grim, the shapes held out by hand in a temporary copy. Not checked: a real finger. Backups `*.bak-2027-01-01-bordes`.

### 2027-01-01 (01:15): no strip at the bottom, only the pill; orange details in noctara (on the phone)

- User request, for all the themes. `NavBar.qml` draws nothing and keeps no room (only the pinned dock's, `Theme.dockRoom`): apps and keyboard reach the bottom, and the pill of `Gestures.qml` lies over them, with a thin edge so it is seen on any colour. The lowest 18 px (`Theme.navHeight`) still belong to the gestures: an app gets no taps there.
- `nx769j.lua`: `nx769j-gestures` has order -1, or the keyboard covers the pill. The back strips end above the keyboard while it is shown.
- noctara: `sOrange` `#d2600a` (also what `Theme.orange` is there): pill, window in use, mark under the clock, notices' dot, the song's wave, calendar arrows.
- Checked with grim: the three looks, keyboard, pinned dock, overview. Not checked: a real finger, on its side. Backups `*.bak-2027-01-01-raya`.

### 2027-01-01 (01:10): noctara in blue, light only; the calendar out of the bar's clock (on the phone)

- User request. Accents `sPrimary` `#7fb2e6` and `sAccent` `#1f5fa8` in `Theme.qml` (the bar, its panels), the same blue round the window in use (`nx769j.lua`).
- The dark one is gone: no `sDark`, no "Aspecto" in the settings, no `theme look`; `nx769j-sidebar` says only "open" or "folded".
- `ClockCard.qml`, `onBar`: with the bar unfolded the calendar grows to the right from its clock (`Theme.sideClockY` / `sideClockH`), level with it, and is pushed back to the left. Above the keyboard while an event is written. Folded, or on its side, it still comes from the top.
- Checked with grim. Not checked: a real finger, the event form, on its side. kitty's `noctara.conf` still has green (not in use, see 19:50). Backups `*.bak-2027-01-01-azul`.

### 2026-12-31 (20:35): noctara light or dark, hard shadows, apps up to the top (on the phone)

- User request. Ajustes > Fondo y tema > Aspecto, or `qs ipc call theme look light|dark`. `Theme.sDark`; the `s*` palette has both, and `nx769j-sidebar` says "open|folded light|dark" (Hyprland reads it too, for borders and shadows).
- `HardShadow.qml` also in noctara (`Theme.hard`): near black, green on the dark one. A transparent button of the thin-line drawing is filled there (`sFill`): its shadow would show through.
- The bar is only on the left: the top position is gone (user request), and `SideCells.qml` with it.
- No room is kept at the top (`Theme.barRoom`, `gaps_out.top = 0`): the apps get there, under the arrow, the line and the icons. The strip is in the overlay layer and takes touches on the arrow only; the drawer is in the top layer, so it goes under them as well, and hides the keyboard as it opens.
- A maximized app (three fingers) has no border nor shadow, as before.
- Not checked: calls, alarms, notices, volume and screen on its side with the new shadows. Backups `*.bak-2026-12-31-oscuro`.

### 2026-12-31 (20:25): less memory for the shell (on the phone)

- `qs` used some 780 MB of its own and 700-760 MB of graphics after a day of edits. Not the theme: every reload leaves memory behind (a restart gives it back), and half of its own was huge pages (`AnonHugePages` 405 MB).
- The quick settings and the drawer have no window while closed (10 s after closing); the bar's pull zone is now in `Gestures.qml`. Graphics memory 649 -> 482 MB in the same process.
- `nx769j.lua` starts `qs` with `MALLOC_CONF` (Arch builds it with jemalloc). Measured after restarting it (20:32): own memory 788 -> 330 MB and huge pages 338 -> 10 MB, graphics 515 -> 487 MB, once everything had been opened; the system from 5634 to 4838 MB. How much is the restart and how much the options was not told apart.
- Backups `*.bak-2026-12-31-ram`.

### 2026-12-31 (20:15): each button of noctara's bar opens only its panel (on the phone)

- User request. `QuickPanelCard.openAlone(what, spot, page)`: Wi-Fi, Bluetooth, Tailscale, settings (mobile data and Tor go to "Red e internet", the battery to its page) or the power menu, beside the bar, without clock, buttons nor blur. `solo` says which; the bar stays in reach (the mask leaves it out): another button changes panel, the same one closes it. Pulling down still opens the whole quick settings.
- (20:20) Each panel grows out of its icon: `soloSpot` is the edge of the bar beside (or under) it, `soloTop()` keeps the lower side of the panel level with the icon where it fits; `topY` in the Wi-Fi, Bluetooth and Tailscale panels is the highest they may go. The icon stays lit while its panel is open. Backups `*.bak-2026-12-31-icono`.
- `soloChanging`: between one panel and the next none is shown, and that must not end the alone mode.
- The wallpaper button is gone from the bar (they are a page of the island's card). The line in the strip is `sAccent`, like the time, without border.
- Checked with grim and `taptest`, both positions. Not tapped: Bluetooth, Tailscale, Tor, mobile data. Backups `*.bak-2026-12-31-solo`.

### 2026-12-31 (19:50): noctara in light grey and green; its bar on the left or on top (on the phone)

- User request. The repo it comes from has no grey and green (its colours come from the wallpaper): the palette is ours, `s*` in `Theme.qml`. `sPrimary` fills (dark ink on it), `sAccent` is for lines and texts. The theme is light: `tone()` turns round the whites and blacks that "negro" says by number, inside `hue()`, `win()` and `pick()`; a colour written by hand elsewhere needs `Theme.tone("#ffffff")`; `Theme.onWall` is a text on the wallpaper.
- `SideBar.qml`: on the left or on top, under the strip (Ajustes > Fondo y tema > Posición de la barra; `qs ipc call theme sideAt top|left`). Position and whether it is open are kept in `~/.local/state/nx769j-sidebar`. Each workspace shows the icons of its apps (tap: that window; on the number shown: the overview).
- The island's line: in the top strip, or in the bar when it is unfolded on the left (pulled to the right). It is the same island: capsule, then the card (system, notices, GitHub, wallpapers). Tests: `qs ipc call island pull <px>`, `drop`.
- kitty does not follow this theme nor neo: `dark-theme.auto.conf` wins over `nx769j-theme.conf`. Not touched.
- Checked with grim and `taptest`. Not checked: a real finger, on its side, folders open. Backups `*.bak-2026-12-31-gris`.

### 2026-12-31 (19:00): a fourth theme, "noctara", with a bar on the left (on the phone)

- User request, after github.com/deadduck-09/Noctara-Dots (GPL-3.0; its look, kitty colours and wallpaper, none of its shell code). Chosen in Ajustes > Fondo y tema, or `qs ipc call theme set noctara`.
- `Theme.side`: palette `s*`, `sd(noctara, other)`; `flat` (neo or noctara) = square corners, also `r()`; `pick()` turns the blacks and greys of "negro" into its own (`tones`). The quick settings draw with the thin lines of "negro" (`mango`), in lilac.
- New `SideBar.qml`: apps, workspaces, clock (calendar), song, notices, network, battery, settings, power. Folded until the arrow at the top left is tapped (`StatusBar.qml`, 36 px strip; `Theme.sideOpen`, test: `qs ipc call theme side`); it reserves its room (`sideW`), and the home screen, the cards and the back edge move beside it. Two fingers up hide it too.
- The island has no circle here (only on the lock screen, now square): it opens from the bar. Quick settings: pulled from the top strip, right of the arrow.
- Hyprland: square windows, gaps 6 / 3, 2 px lilac line. Looks changed in the settings are kept as `noctara.*` in `nx769j-hypr.conf`. Own wallpaper file `nx769j-wallpaper-noctara`.
- Checked with grim and `taptest`; negro and neo look as before. Not done: keyboard, lock screen and Fondos app (they treat it as "negro"), on its side, the pixel font. Backups `*.bak-2026-12-31-noctara`.

### 2026-12-31 (18:10): the island is a circle when the lock screen goes (on the phone)

- User report: coming from the lock screen the island was over the two pills. It is a capsule there, and the shell only noticed the unlock by asking `hyprctl locked` every second.
- `Island.qml`: over the lock screen it is now the same circle in the same place as in the session (user request), so unlocking moves nothing. Pulled there it opens the notices, but never stays a capsule (`stays`, also cleared on locking).
- `nx769j-greeter` also calls `qs ipc call island leaving` as it starts to blur: only matters with the bar hidden (`lockLook`: the circle goes with the fade, not up to 1 s later). Built, not installed: `sudo sh ~/bloqueo.sh` (optional).
- Checked with grim, also on the real lock screen (circle in its place); the moment of unlocking not captured. Backups `*.bak-2026-12-31-desbloqueo`, `Island.qml.bak-2026-12-31-circulo`.

### 2026-12-31 (17:25): clock, island and icons in the middle of the screen (on the phone)

- User request. The three are centred together; the island grows to both sides of a still point (`Theme.islandMid`) and pushes the clock to the left and the icons to the right, up to the windows' distance from the edges, also when it opens into the card. `StatusBar.qml` places them from the island's edges as drawn (`Theme.islandStart` / `islandEnd`). Replaces the places of the 17:05 entry.
- Checked by calling the drag functions and with grim, also with Tor and without the cup. Not checked: a real finger, landscape, neo. Backups `*.bak-2026-12-31-centro`.

### 2026-12-31 (17:05): the calendar opens from the clock; the icons follow the island (on the phone)

- User request. `ClockCard.qml` (new): the calendar comes out of the clock's pill (pull or tap) with the island's springs; it lives in the island's window and is no longer one of its pages (`island page` 0 is now the system; `qs ipc call island calendar`). `ClockRow.qml` (new): time and cup, shared by the bar and the card. The bar's pill hides only once the card is over it (`Theme.clockOpen`): two windows, else it blinked.
- The icons' pill rests right of the island and goes with its right end as drawn (`Theme.islandEnd`), up to the screen's edge; the long island is as long as they leave room for (`Theme.islandRoom`). The clock is 10 px further in; 22 px between the three (`Theme.barGap`). The quick settings' pull zone starts at the icons (`Theme.islandRight`) and their icons fly from there.
- Checked by calling the drag functions and with grim. Not checked: a real finger, the lock screen, neo, a song or a price in the island, the event form.
- Backups `*.bak-2026-12-31-calendario`.

### 2026-12-31 (16:40): status bar in two pills, Tor's icon, the floating dock's window (on the phone)

- User request: the clock and the cup in a pill, the icons on the right in another, in kitty's background colour (`Theme.barPill`, #1c1e26), and the closed island too, which turns black as it opens; both stretch with what they hold. `BarPill.qml` (new), `StatusBar.qml`. Their distance to the sides is the windows' (`gaps_out` + `gaps_in`, read from `HyprSettings`; `Theme.barEdge`). The island pulled out ends before the icons' pill (`Theme.islandLong`). neo: white with a black line, not looked at.
- `BarIcons.qml`: `TorIcon` while Tor is on or connecting. Checked with a pretended state, not with the real service.
- Memory: a full-screen window costs ~60 MB even empty (40 of graphics), measured with a test shell; reloads leave little. `Dock.qml`: the floating dock has a window only while seen; `nx769j.lua` keeps it under the gestures (`order = 1`). The drawer and the quick settings could do the same.
- Backups `*.bak-2026-12-31-pildoras`.

### 2026-12-31 (16:20): the right time on the PIN screen (on the phone)

- The PIN screen at boot showed the time the phone went off (30 December: 11:06 when it was 15:24). The PMIC's clock counts with the phone off but from 1970 and cannot be set, so systemd started from timesyncd's last file.
- `rust/nx769j-clock`: `save` notes the difference after each network sync (`nx769j-clock-save.path`), `restore` adds it back before `sysinit.target`; only ever forwards, so a PMIC that lost its count is ignored (then the old time shows until there is network).
- Installed with `sudo sh ~/hora.sh`. Unit tests pass; not checked: a real boot.

### 2026-12-30: the island rests as a circle (on the phone, installed 18:51)

- User request. At rest: a 40 px circle with the orange line, 44 px right (first 10, then 22; more room asked for twice) of the coffee cup (of the clock without it; `StatusBar.qml` sets `Theme.islandX`). Pulled down, the first 90 px (`pillPull`) make it grow long to the right, its left end still, into a 248 px capsule (`Theme.islandLong`, `pill` 0..1); pulled to the right its end goes with the finger; then the capsule opens into the card (`progress`) on the page seen last. Let go past half way it stays a capsule (`stays`, user request 19:04), also after opening and closing the card, until it is dragged left or up; 40 px further down it opens. While it stays, the quick settings' pull zone starts at its right end. (A first version took a short capsule to the centre.) A tap opens the card.
- "Like dough, no cuts" (user, 18:59): no more chained animations. `mass` (a FrameAnimation in `Island.qml`) moves `progress`, `pill` and `mini` with springs that keep the finger's speed, and the four edges of the capsule each with its own spring; the corner between the two stretches is rounded (`soft()`), and the card's content scales with the capsule. Measured on the phone while dragging: 8 ms a frame (120 Hz), only the first one of each gesture about 20 ms.
- Trap: a TapHandler enabled again as a drag ends took the release for a tap and opened the card; `gripDrag.ended` guards it.
- With a song: its cover in the circle. With a price pinned in hyperV: a capsule next to the clock. Side switch: a capsule there for 2 s. Locked: the centred capsule, as before.
- Closed, tap and drag are on `capsuleHit` (8 px bigger); the capsule's own drag handler is for the open card. The quick settings' pull zone starts where it did (`Theme.islandRight`).
- Checked with a drag injected into the touch panel (/dev/input/event2) and grim: circle, capsule, release, card, closing, GitHub remembered, tap, quick settings. Not checked: a real finger, a song, a pinned price, the side switch, the lock screen, other themes. The last page is forgotten when qs restarts (calendar). Backup `.bak-isla-circulo/`.

### 2026-12-30: no Pegar pill on the home screen (on the phone, installed 18:44)

- A long press on the home screen brought the widget menu and the Pegar / Seleccionar todo pill together: any long press showed it if the clipboard had something. `SelectionMenu.qml`: the pill of a long press with nothing selected now needs a window with focus and a text field in use (`hyprctl textfield`), or a terminal. Selected text shows the full pill as before.
- Checked with `taptest` on the home screen: pill before, none after. Not checked: a finger, a text field in an app, kitty. Backup `SelectionMenu.qml.bak-2026-12-30-escritorio`.

### 2026-12-30 (17:43): pacman -Syu, Droidloom 75

- Droidloom 0.1.0-74 -> 75, linux-firmware, vim; no Hyprland, Qt, Quickshell or ModemManager, so nothing of ours to rebuild. Android starts; the firewall template is the same and the Tor button works on and off (tested over adb).
- Android's keyboard bridge: our patched APK (made for 74) replaced by the official one of 75, which brings the Firefox fix. Back to ours: `sh ~/src/droidloom-ime-fix/install.sh`. Not checked: typing in Firefox.

### 2026-12-30 (17:25): text selection menu and highlight (on the phone)

- User request: bigger Copiar / Pegar pill in grey, as in GrapheneOS, and a highlight that is seen. `SelectionMenu.qml`: `#3a3a3d` pill without border, 58 px high (was 44), text 17 (was 13), buttons 46 px, pressed `#5c5c61`, grows a little as it comes up; neo keeps its white and black line. The four buttons measure 435 of 558 px.
- Highlight in kitty: with a dark system kitty reads `dark-theme.auto.conf`, which wins over `kitty.conf` and `nx769j-theme.conf` (so neo's colours do not reach it either). Its selection was `#2e303e` on `#1c1e26`; now white on `#0a6fdb`, near the handles' blue. Copy in `rootfs/kitty/`.
- Checked with `hyprctl kseltest` and grim. Not checked: a finger, Android Firefox (its highlight is Firefox's own). Backups `~/.config/quickshell/.bak-menu-gris/`, `dark-theme.auto.conf.bak-2026-12-30-resaltado`.

### 2026-12-30: a Tor button for Android's Firefox (on the phone, installed 17:17)

- User request: Firefox through Tor from the quick settings, without Tor Browser; option chosen: the DNS of all of Android goes through Tor too while it is on.
- `rust/nx769j-tor` (service), `rootfs/systemd/nx769j-tor.service`, `rootfs/tor/` (`setup.sh`, polkit rule for start / stop without a password), `Tor.qml`, `TorIcon.qml` and the button (`QuickPanelCard.qml`, `QuickOrder.qml`). The user runs `sudo sh ~/tor.sh`, which installs, tests and leaves it off; until then the button is dimmed. `sudo sh ~/tor.sh quitar` removes it.
- First run by the user (15:50): "Firefox no está instalado". The path was wrong: Android's `/data` is `/var/lib/droidloom/users/1000/data/data` (seen in system_server's mountinfo). Fixed and rebuilt; an unreadable list now gives its own message.
- `TorIcon.qml` is now Tor Browser's logo (user request). Turning on: the three rings are drawn from the inside out, then the left half closes the disc (1.1 s); a wave through the rings while it still connects; a small beat when connected. Checked off-screen with `qmltestrunner`; live. Previous icon in `~/.config/quickshell/.bak-tor-icono/`.
- **Firefox opened nothing with Tor on (17:10).** Droidloom's own table drops all that Android sends to the host (`iifname "dlh1000" drop`, input chain; template inside `droidloomd`), and an accept in our table does not undo it: the redirected SYNs never reached tor. The service now puts a pass in that chain (`open_walls`, comment `nx769j-tor`, only `ct status dnat` to tor's two ports), looks again for 15 s after each Droidloom restart, and takes it out when turned off. Also: netd's encrypted DNS (TCP 443 / 853) is refused, or Google / Cloudflare would be asked for the .onion. Checked with real nft and tor in a simulated network, then on the phone (17:20): names over tor in ~1 s, other apps go out directly, all normal again when off; the user saw check.torproject.org say yes. To test from Android without root: `adb -s 10.177.0.2:5555 shell ping -c1 example.org`, `dumpsys dnsresolver`.
- .onion: tor answers those names (`AutomapHostsOnResolve`), but Firefox blocks them unless `network.dns.blockDotOnion` is `false`. `about:config` and `chrome://geckoview/content/config.xhtml` do not open in the normal version, so `rootfs/tor/onion.sh` (`sudo sh ~/onion.sh`, `quitar` undoes it) writes `user.js` in its profile and closes Firefox. Checked on a fake profile only.
- How: nft rules in Droidloom's network namespace label each packet (DSCP) by the app's user id; the host sends the labelled ones to tor (`TransPort`, `DNSPort`). The redirection has to be on the host: tor asks its own conntrack for the original address. The DNS is asked by netd for every app, so it cannot be split by app.
- Fails closed: what has no label does not leave (Droidloom just restarted), Firefox's UDP and IPv6 are refused, and if the service fails the rules stay until it is turned off.
- The kernel only allows changing a packet's DSCP from the initial user namespace (`nft_payload.c`), so an unprivileged test cannot load the real rules.
- Checked: host rules and labelling rules separately, in simulated networks without root; tor's settings, and that it connects from the phone (5 s). **Not checked: the whole thing with Droidloom and Firefox (`setup.sh` does), Droidloom restarting while it is on, battery while asleep, a finger on the button.** Previous version in `~/.config/quickshell/.bak-tor/`.

### 2026-12-29 (night): Android windows keep their size with the keyboard open (on the phone)

- Symptom: on Reddit's login the keyboard opened on the email field and closed at once. The keyboard's exclusive zone shrank the window, Android took it for a new screen size (`wm_relaunch_resume_activity ... 400`) and restarted the activity, so the field lost the focus.
- New Hyprland plugin `~/src/droidloom-insets` (`make`, 5 s; copy in `rootfs/droidloom-insets/`; loaded from `nx769j.lua`): offers Denial's `denial-insets-v1` protocol, which Droidloom already speaks. Android windows get the keyboard's height as an IME inset, as on any phone. `hyprctl kbdinset`: `1 <height>` = the focused window takes it, `0` = it does not.
- **wvkbd** `main.c` (patch regenerated): exclusive zone 0 while `kbdinset` says 1, checked on show and on focus changes; other windows still shrink. Backups `*.bak-2026-12-29-insets` (main.c, binary, `nx769j.lua`).
- **After a Hyprland update both plugins have to be rebuilt.** Droidloom binds the protocol only when it starts: after unloading or reloading this plugin, `droidloomctl restart`.
- Side effect: Droidloom now takes tiled windows for a phone's, so an app that hides the status bar (videos, games) asks for fullscreen by itself. Not tried.
- Checked: Reddit with real touches through Hyprland (email and password fields, no restart); nested Hyprland for a Linux window next to an Android one.

### 2026-12-29 (19:00): translator, offline (from the laptop)

- User request: something like the Android app Offline Translator, with the quick settings' "Traductor" button for the screen. New app in Rust + QML on its engine (translator-rs); its sources are on the laptop, `~/redboot/traductor`, not here.
- `Translator.qml`, `ScreenTranslate.qml` (new), the button in `QuickPanelCard.qml`: a tap translates the screen in its place (1.3 s), a long press opens the app. On the result: a tap = original and back, a swipe or the cross = close. The pictures live in `$XDG_RUNTIME_DIR/nx769j-translate` and go when it closes.
- Installed: Spanish and English; the rest are downloaded in the app.
- **New icon not found by the shell**: `~/.local/share/icons/hicolor/icon-theme.cache` was old; `gtk-update-icon-cache -f -t` and a restart of `qs` (a reload is not enough).
- `grim` gives a black picture only while the screen is off.
- Checked with `hyprctl touchtest` on the phone, over the app and over Android Firefox. Not checked: a finger, landscape, long press. Backups `*.bak-2026-12-29-traductor`.

### 2026-12-29 (night): `negro`, the side volume fader like the panel's (on the phone)

- User request. `VolumeOsd.qml`: thin line, cyan level, a faint scale, an orange mark on the level, no figure; muted, only its outline. `VolumeIcon.qml`: `thin`, with the same waves.
- Checked: headless, five levels in the three themes; on the phone with a 1 % change. Not checked: a finger. Previous version in `~/.config/quickshell/.bak-volumen/`.

### 2026-12-29 (night): `negro`, the quick buttons' icons move again (on the phone)

- User request: keep the thin icons, but with the motion they had when tapped. Wi-Fi, data, Bluetooth, rotation, microphone and coffee are again the icons that draw themselves (`WifiIcon.qml`...), now with `thin` for the line style; the Material Symbols that had replaced them jumped from one to the other.
- Checked: headless, frames of each motion, the three themes; the panel on the phone through IPC. Not checked: a finger. Previous version in `~/.config/quickshell/.bak-iconos/`.

### 2026-12-29 (night): `negro`, orange on the dock and a shorter island (on the phone)

- User request. `Dock.qml`: the four orange corners round the plate (`Corners.qml`, `on`); its window is 6 px taller for them, the plate stays where it was.
- `Island.qml`: closed and with nothing to say it is 124 px wide, not 180, with an orange line in the middle. A song or a pinned price still get 180. The pull zone of the quick settings follows its edge (`Theme.islandNow`).
- Checked: both headless in the three themes, the island on the phone too. Not checked: the dock on the phone (an app was open), a finger, a song. Previous version in `~/.config/quickshell/.bak-dock/`.

### 2026-12-29 (night): `negro`, the island's pages in the same thin lines (on the phone)

- User request: calendar, system, notices and GitHub like the quick settings. Only `negro`.
- `Theme.qml`: `islandCard` (set by `Island.qml` while its card is open) turns on the cyan, orange and line style as `cardOpen` does; `glass` follows it in `negro`.
- `Corners.qml` (new): the four orange corners, taken out of `FocusRing.qml`, now also round the open island. The page dots are dashes.
- `DatePage.qml`: thin day, a rule with a mark for each day of the month. `SysLines.qml` (new; a hot reload does not find `component`s added to `SysHtopView.qml`, which had none): the system in `negro` (three big figures, facts, processes), still without graphs. `NotifPage`, `NotifRow`, `UpdatesCard`, `GitHubView`: outlined; today in orange in the year of contributions.
- `MusicWidget.qml`: fixed mint, as it shows behind the open island.
- Checked: headless in the three themes, `negro` on its side too, with made-up data; on the phone through IPC, all but the notices. Not checked: a finger, the lock screen. Previous version in `~/.config/quickshell/.bak-isla/`.

### 2026-12-29 (night): `negro`, a touch of instrument panel (on the phone)

- User request: more futuristic without overdoing it, still minimal. Only `negro`.
- `FocusRing.qml`: instead of a whole edge, four orange corners that close on the card in focus.
- `SecondsRule.qml` (new): 60 marks under the hour that fill with the seconds; it counts only with the panel open and the clock wide, and is not there on its side. Hour in Roboto Thin with an orange colon.
- `SoundPanel.qml`: a faint scale on the volume faders, one mark each 10 %. Titles and date in spaced capitals.
- An Item's `right` is final: a property with that name does not load ("Cannot override FINAL property").
- Checked: headless in the three themes and on its side; on the phone through IPC. Not checked: a finger, the corners moving from card to card. Previous version in `~/.config/quickshell/.bak-lineas/`.

### 2026-12-29 (evening): `negro` drawn with lines and shapes; the liquid glass is gone (on the phone)

- User request, after trying the glass: no liquid, something more modern, line style and shapes. `LiquidGlass.qml`, `LiquidFill.qml`, `Jelly.qml` and their shaders removed (a copy of that version in `~/.config/quickshell/.bak-liquido/`).
- `Theme.slab` (black cards) and `Theme.hair` (a 1 px line round cards, rows and buttons, which have no fill). What is on or chosen is full: cyan, white or orange.
- Shapes tell the state: a quick button is an outlined pill when off and a full, squarer shape when on, with a small bounce between both (`QuickTile.qml`). Last row and power menu: circles and a pill; the one waiting for its second tap turns squarer. Volume and torch: a full pill inside an outlined one, squarer while held.
- Icons in thin line (Material Symbols, FILL 0, weight 300): `line` in `SymIcon.qml` and `QuickTile.qml`, `Lined.qml` (new) for the ones that draw themselves. `Badge.qml`, `Gauge.qml`: line too.
- Checked: headless in the three themes and on its side; on the phone through IPC. Not checked: a finger, the torch fader, the change of shape. No new `.bak` files: the previous version is `.bak-liquido/`, the one before `*.bak-2026-12-29-liquid`.

### 2026-12-29 (later): `negro`'s panels in dark liquid glass (on the phone)

- User request: power button black with an orange icon, no figures on the volume faders, every panel of this theme more modern, minimal and "liquid". Only `negro`; `tarjeta` and `neo` look as before.
- `LiquidGlass.qml` (new, `scripts/glass.*`): a card of dark glass that bends the blurred screen at its edge, with a line of light. It reads `Theme.backdrop`, a half-size texture of the blurred snapshot (`QuickPanelCard.qml`); the vertex shader works out where on the screen it is, so nothing follows the card. Without a snapshot: a plain dark card. `strength` = how black (cards 0.84, panels 0.88, last row 0.93).
- `LiquidFill.qml` (new, `scripts/liquid.frag`): the volume faders and the torch's; waves while the level moves, still after (nothing drawn). `Jelly.qml` (new): quick buttons squash and wobble under the finger.
- Less in sight: no plates behind the icons (`Badge.qml`), light hour, grey instead of deep cyan for what is off, "back" buttons no longer white (`Theme.qsPlain*`). Corners as in `tarjeta` again (`Theme.q` is gone).
- Checked: headless in the three themes and on its side; on the phone through IPC, 1 % of a core with the volume panel open and still. Not checked: a finger (wobble, waves while dragging), torch fader. Backups `*.bak-2026-12-29-liquid`.

### 2026-12-29: `negro` uses the card panel too, in cyan, orange, white and black (on the phone)

- User request: the panel and movements of `tarjeta` in the black theme, with the colours of github.com/yojeero/mango_astro, minimal. `shell.qml` has only `QuickPanelCard.qml` now, for the three themes; `QuickPanel.qml` is no longer loaded (kept, in case it has to come back).
- `Theme.qml`: `mango` (negro with the quick settings open), `hue(colour, other)` = its colour or the one of the other themes, `q(radius)` = a corner of the cards (half in negro), `focus` (the ring). `sky` #74c9c6: the repo's bar (#3b817f) made lighter; its menu's #a8d6c4 looked mint on black. `skyDeep`, `orange` #fb8b24. `glass` is now true in negro too.
- Cyan: on, main buttons, date. White: Wi-Fi, data, Bluetooth, hour. Orange: focus, arrows, power, Tailscale, torch, sliders, the second tap. Off: the deep cyan at 40 %.
- Only with the quick settings open: island, dock and app drawer in negro are as before.
- `Dock.qml`: after a reload the row could stay 76 px to the right: with the window still 0 px wide, `maxSlide` was negative and `onMaxSlideChanged` slid to it. Never under 0 now.
- **Hot reload trap**: installing `Theme.qml` with files that use its new functions left the old Theme loaded ("Property 'q' ... is not a function"). Write `Theme.qml` and `shell.qml` again once all are there.
- `quickshell` crashes now and then in the headless cage while the panel opens and closes (Qt's Wayland client), also with the files from before; never seen in the real shell.
- Checked: headless, the three themes, negro on its side; on the phone, the panel and the power menu through IPC. Not checked: a finger, torch, Bluetooth, profile and system panels in the new colours. Backups `*.bak-2026-12-29-mango`.

### 2026-12-28 (last): the bottom bar's four gestures, told apart by distance (on the phone)

- User request, as on Android: short swipe up = minimise, long one and let go = overview, left part upwards = new blank workspace, sideways = through the open apps.
- What failed, seen in the touch log (`qs log | grep TOUCH`): a short swipe slower than 350 ms opened the overview, and one drifting 28 px sideways became a walk through the apps. The user's short swipes: 60 .. 210 px up, 0.25 .. 2 s, often diagonal.
- `Gestures.qml`: time no longer counts. Up 28 .. 230 px minimises, from 230 (`longDistance`; the pill widens there) the overview. Sideways is decided at the start: past 60 px up (`turnHeight`) it stays an upward swipe (this undoes "up and then sideways" of 2026-12-28). The left part is 25 % of the width (was 18 %), and there only a clearly sideways swipe walks the apps. Short swipe with no app open: only closes panels (it opened the overview).
- Checked on the phone with `hyprctl touchtest` (a pretend finger): each gesture, slow and diagonal ones. Not checked: a real finger, landscape, swipes begun on the dock. Backup `Gestures.qml.bak-2026-12-28-barra`.

### 2026-12-28 (23:55): the island's GitHub and notices pages in the new look (on the phone)

- User request. `GitHubPage.qml` is now `GitHubView.qml` (a new name, so that the hot reload took it: see the trap below): contributions in a card, tabs with icons (the chosen one is wider and says its name), rows with `Badge.qml` joined in blocks. `NotifPage.qml`, `NotifRow.qml`, `UpdatesCard.qml`: same pieces, Roboto.
- Rows come in one by one (`Rise.qml`) as the page shows; in GitHub also after a touch (`fresh`), not when it answers again with the same.
- No names in the volume panel nor in the power buttons (user request): the button waiting for its second tap only widens and turns mint (magenta in neo).
- Checked in a headless cage, `tarjeta` and `neo`, GitHub with the real account, made-up notices. Not checked: a finger, the lock screen's notices, a notice's own icon, the updates unfolded. Backups `*.bak-2026-12-28-isla2`.

### 2026-12-28 (23:40): the `neo` theme uses the card panel too (on the phone)

- User request: same panels and movements as `tarjeta`, in the neobrutalist look. `shell.qml`: `QuickPanelCard.qml` for `tarjeta` and `neo`; only `negro` keeps `QuickPanel.qml`.
- neo: white cards, 3 px black lines, hard shadows, on the blurred screen under 82 % cyan. The focus (`FocusRing.qml`) is there a second, magenta shadow that slides from card to card, under them (`z`).
- `square` panels (Wi-Fi, Bluetooth, Tailscale, settings, last row) take their colours from `Theme.pick`.
- Brightness in neo: slide along the lower side of the clock card, as in `tarjeta`; no slider drawn.
- Checked in a headless cage: neo upright, `tarjeta` unchanged. Not checked: a finger, neo on its side, the real blur behind the cyan. Backups `*.bak-2026-12-28-neo`.

### 2026-12-28 (23:15): new look of the quick settings' panels (on the phone)

- User request: volume, settings and the panels of the last row, more like Android / Dank Material Shell, with icons as the quick buttons', round shapes and small animations on opening. How they open, close and drag did not change.
- `Badge.qml` (new): a thick icon in a squircle, mint / white / dark, as `QuickTile`. `Rise.qml` (new): an item's `k` goes 0 to 1 with a small bounce, later for each `order`; panels say `entering()`. `Gauge.qml` (new): ring with an icon.
- `SoundPanel.qml`: thick round faders growing out of their icon; the one held gets wider. The level now starts above the icon, and a press on the icon itself moves nothing until it slides. `VolumeOsd.qml`: same shapes.
- `SettingsPanel.qml`: a badge on the rows (live Wi-Fi, data, Bluetooth, mic... icons), bigger corners, thicker sliders, rows come in one by one. `PowerMenu.qml`: three big buttons; the one waiting for the second tap widens ("¿Seguro?"). `FetchPanel.qml`: header, three rings, tiles. `ProfilePanel.qml`: rows with badge.
- `Theme.qsTile` (new): a row that carries a dark badge.
- **Hot reload trap**: a new inline `component` in a file already loaded fails ("X is not a type") until qs restarts; a new file is fine.
- Thick Material Symbols (wght 700) need `renderType: Text.NativeRendering`, or cuts show where strokes cross.
- Checked in a headless cage: the three themes, `tarjeta` also on its side (volume, system, power). Not checked: a finger, the animations' feel on the real screen. Backups `*.bak-2026-12-28-expresivo`.

### 2026-12-28 (19:00): GitHub in the island (on the phone, from the laptop)

- `GitHubPage.qml`, the island's fourth page (hidden while locked), and `GitHub.qml` (singleton): contributions, repositories, open pull requests / issues / reviews, unread notices; a repository shows commits, Actions, pull requests, issues and release. The rest opens in the browser. User request.
- Everything goes through `gh` and its own session: no token read, nothing on disk. Asked only with the page open, again after 2 min. The only thing it writes is "read" on a notice, by a tap.
- `qs ipc call island github`; the icon runs `bin/nx769j-github` (terminal if the shell does not answer). Wallpapers are now pages 4...
- Checked with the real account: every tab and a repository in a headless cage; the page opened by the icon's script on the phone. Not checked: a finger, a notice (there were none), a repository with Actions. Backups `*.bak-2026-12-28-github` (the .desktop's in `~/.local/share/nx769j/`).

### 2026-12-28: different wallpapers for home and lock, moving wallpapers, new Fondos icon (on the phone, from the laptop)

- The lock screen has its own wallpaper: `~/.local/state/nx769j-wallpaper-lock` (`-neo`); without it, the home screen's. Fondos asks where ("Guardar y poner…", or a long press on a wallpaper) and shows the two in use. Setting only the home screen from Fondos leaves the lock as it was; the island's picker changes the home screen's file only.
- Moving ones: a video, GIF or WebP becomes a still `NAME.jpg` + `.live/NAME.jpg.mp4` (`apps/fondos/src/moving.rs`, 30 s at most, no sound), so whatever only knows the still picture keeps working. No layers on them.
- Home: `LiveWallpaper.qml` (new, needs `qt6-multimedia`, installed) in `Wallpaper.qml`; paused under an app and while locked (`locked` from `shell.qml`). Lock: `nx769j-greeter/src/live.rs` (new), ffmpeg in its own process, frames converted in Rust (2.9 ms each), stops with the keypad open or nothing drawn.
- Measured in a headless cage at 1116x2480: lock 30 frames/s with about 1.7 cores (5 % of one with a still picture); home under 0.4 of a core, 0 when locked. A broken video leaves the still picture.
- Icon: three sheets, the upper one blue, after the user's picture.
- Backups `*.bak-2026-12-28-fondos`. Build folder on the phone: `~/.cache/fondos-build`. After the hot reload `qs ipc` answered "Not ready to accept queries yet", and again after a second one: restart qs. Not checked: a finger, the real lock, the real home screen moving, battery.

### 2026-12-28 (17:30): Wi-Fi off while asleep, only the word on the keyboard's panel (on the phone, from the laptop)

- `bin/nx769j-wifi-sleep` + `systemd/systemd-suspend.service.d/50-wifi-sleep.conf`: without a cable and with mobile data up, Wi-Fi goes down before each sleep and comes back when the screen turns on. Asleep the phone drew 190-210 mA with it, about 150 without. Log: `/var/log/nx769j-wifi-sleep.log`. Tried with pretend cases; not measured over a night yet.
- `wvkbd`: the panel over the keys shows only the word being typed, empty after a space (user request). Not typed on yet.

### 2026-12-27 (21:40): smoother minimising, quick settings buttons that land, cards pushed up (on the phone)

- **Minimising**: the picture is asked for when the finger touches the edge (`Minimise.prepare`), not when the swipe starts: with a quick flick it used to arrive after the finger was gone. The flight takes over the speeds the picture had (also of its size), is shorter (0.6 s at most, was 0.9), and the home screen and dock come in from a little further away (`DockApps.reveal`) once the window is gone; the dock no longer pops up from its pill meanwhile.
- **Moving a button** (both quick settings): let go, all the buttons were made again and slid from the old places. Now each is made once and handed from place to place (`tileObject`, `QuickSlot.qml`).
- **`tarjeta`**: a panel of the last row that needs the room pushes the cards up (`sheet.push`).
- Checked with simulated touches and recordings, ~8 ms per frame. Not checked: a real finger, the other themes, landscape. Backups `*.bak-2026-12-27-noche`.

### 2026-12-27 (17:10): minimising with the finger, apps side by side, closing upwards, short swipes (on the phone)

- **Minimising** (`Minimise.qml` + `scripts/minimise.frag`, new): the app's picture goes with the finger from the bottom edge and flies into its icon on springs that keep the finger's speed; cut, not squashed. A long swipe hands it over to the overview. `hyprctl homenow` (plugin) goes to an empty workspace without the old one fading behind.
- **Where apps open** (`Status.qml`): minimising no longer counts as asking for a new workspace; only the corner swipe does. The home screen stays until the app has its window: a temporary window rule (`nx769j-join`) opens it at the right end of the last workspace used; after 2.5 s without a window, that workspace is shown.
- **Overview** (plugin): up on a window of the middle workspace pulls it along; let go fast or past 22 % it flies off the top and is closed then; one that does not close in 1.5 s comes back. So up scrolls the workspaces only beside the windows or on another workspace.
- **Short swipes**: overview columns and workspaces, home pages: a flick or a tenth of the way, 1:1 under the finger. Two fingers sideways: the next app at once, another workspace from 12 % (`nx769j.lua`, `gestures`). Bottom edge scrub: 56 px per app (was 80).
- Testing the plugin without risk: Hyprland inside a headless `cage` (it needs `xdg_wm_base` 6: preload a `wlr_xdg_shell_create` that asks for 6), then `hyprctl touchtest`, which now makes up a touchscreen when there is none.
- Checked with simulated touches, there and on the phone, and frame by frame in recordings. Tried by the user with real fingers: overview and scrolling work well. Not checked: neo, landscape, Android apps. Backups `*.bak-2026-12-27-fluido`.

### 2026-12-27 (later): moving the buttons, minimising into the icon, closing the last app (on the phone, from the laptop)

- `tarjeta` theme: long press a button and drag it, also from one card to the other (`QuickOrder`, shared with the other themes; the first four are the main card).
- Minimising: the window's picture shrinks into the app's icon (dock, else home screen or its folder, matched by `StartupWMClass`), with the soft bounce of the quick settings' panels.
- A workspace left without apps goes to the last one with some; none left anywhere: the overview closes and the home screen shows (`Status.qml`).
- Checked by screenshots, IPC and throwaway terminals; not with a finger.

### 2026-12-27: "tarjeta" theme, gestures, the island over the lock screen (on the phone, from the laptop)

- **Theme `tarjeta`** (on trial; `qs ipc call theme set tarjeta|negro|neo`): `QuickPanelCard.qml`, black cards in the middle of the screen (clock, four buttons, the rest on a longer pull), volume / Wi-Fi / Hyprland panels the clock makes way for, one mint edge that travels to what has the focus (`FocusRing`, `FocusFrame`, `GlassEdge`, `SoundPanel`, `Sounds`). `GrowPanel` (power, profile, fastfetch) grows without laying its content out again.
- **Bottom edge** with an app open: a short quick flick minimises it (its picture shrinks away), a long or held swipe opens the overview; from an empty workspace the overview goes back to the apps first. In the overview a flick up on a window closes it (`hypr/scrolloverview-phone.patch`: rebuild the plugin).
- **Island over the lock screen** (`hypr/nx769j.lua` layer rule `above_lock`, `greeter/nx769j-lock`): only the notifications and the song, nothing opens from it. Notification texts can be read without the PIN.
- **Lemon**: closing its window ends its service and takes it off the island.
- Kernel `0035` tried with `fastboot boot` (00:00): **does not wake the phone for Wi-Fi**; do not flash it as it is. `0034` not tried.
- Checked by screenshots and IPC; gestures and most touches not checked with a finger.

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

### 2026-12-31: a tap that drifts also brings the keyboard (on the phone)

- User report: in Traductor the keyboard did not open on touching the text. The app was right (the field was in use); `PhoneTouch.cpp` only took as a tap a finger that moved up to 10 px in under 450 ms, while Qt accepts more, so wvkbd was never told.
- Now, in every app: up to 16 px is a tap (`TAP_PX`); up to 28 px (`TAP_FIELD_PX`), or a slow one, only if that touch put a text field in use, so scrolling does not open it. A second finger or going further and back does not count (`noTap`).
- Back to the previous one: `PhoneTouch.cpp.bak-2026-12-31-tapslop` and `scrolloverview.so.bak-2026-12-31-tapslop` in `~/src/hyprland-scroll-overview`.

### 2026-12-29: Discord (Legcord) and Reddit (on the phone, from the laptop)

- Legcord 1.3.1 in `~/apps/legcord`, started by `~/.local/bin/legcord`, shown as "Discord" with a red icon (`legcord`, added to `bleed` in `AppIcon.qml`). User request: nothing left in the background. `minimizeToTray` false and `tray` disabled in `~/.config/legcord/storage/settings.json`; that file must be complete, missing keys are not filled in.
- Reddit official app in Droidloom, by `adb install-multiple` (split APKs; `droidloomctl install` takes only one).
- Checked: closing the window leaves no process. Not checked: a finger, logging in, voice. Backup `AppIcon.qml.bak-2026-12-29-legcord`.

### 2026-12-28 (night): the fingers in the screen recordings

- User request: a white circle under each finger, a mint trail behind it and a wave as it lifts, so that the video shows the gestures. The plugin draws them (`PhoneTouch.cpp`, "The fingers, drawn while the screen is recorded"; `hyprctl touchshow on|off|state`): it already sees every finger, they are over everything and in the capture, and no program needs to read the touchscreen. The recording's zoom keeps them under the finger and of the same size. Never on the lock screen.
- `RecordArea.qml`: a button over "Cancelar" turns them on or off for the video, kept in `~/.local/state/nx769j-record-touches` (on at first). `nx769j-record start GEOMETRY [touches]`; `qs ipc call record touches true|false`.
- What is typed on the on-screen keyboard can be read from the video, passwords too: turn them off for that.
- Checked with a uinput touchscreen and the videos: tap, swipes, two fingers with the zoom, off, nothing left on the screen after. Not checked: a real finger, landscape.

### 2026-12-28 (night, later): an open app comes back out of its icon

- `Dock.qml`: pinned, the dock stays while an app comes out of its icon or
  goes into it (it went with the home screen and came back late).
- `Gestures.qml: overview()`: with no app open it does nothing. The empty
  overview hid the home screen's icons until it was closed.
- User request: the reverse of minimising. `Minimise.qml: open()`: the
  window's picture grows out of the icon touched (dock, home screen, folder,
  drawer) to its place, the home screen fades, and the workspace changes
  under it. A swipe up on the way turns it back (`turnBack()`).
- `DockApps.raise(entry, spot, fresh)` now takes any app that is open, not
  only the Android ones: the icon brings its last used window. Not kitty,
  which always opens another one (`alwaysNew`, user request); another window
  of the rest: "Abrir" in the home screen's app sheet.
- Plugin: `hyprctl appnow 0x..` (window and workspace at once, no animation)
  and `appnow ready 0x..` (its tape centred out of sight: Hyprland gives no
  picture of a window that is off the screen).
- Tested with simulated touches and recordings, not yet with a finger.

### 2026-12-28 (night): how long until the screen goes off

- Settings > Pantalla > "Apagar la pantalla": 30 s, 1, 2, 5 or 10 min (user request). `ScreenTimeout.qml` (new) asks `scripts/nx769j-idle SECONDS` (new), which keeps the choice in `~/.local/state/nx769j-screen-timeout`, writes hypridle's file from `hypridle.conf` (the template, for 60 s) with every timeout moved alike (dim -10 s, lock, screen off +5 s, suspend +10 s) and starts hypridle again: it reads its file only then.
- `nx769j.lua` starts the session's hypridle through the same script, or plain hypridle without it.
- hypridle started again still respects "Pantalla siempre encendida" (it asks logind at start). An app's own inhibitor over D-Bus (ScreenSaver) is forgotten until it asks again.
- Checked: 30 s dims at 20.2 s and a touch brings the brightness back; kept on, nothing in 27 s; three choices in a row leave one hypridle, with the last. Not checked: the lock and the screen off themselves with a new time, a reboot. IPC: `qs ipc call screentimeout set <seconds> | get`.

### 2026-12-28 (night): quicker minimise, still edges, Android apps back from their icon

- `Minimise.qml`: the flight into the icon takes about a third less (0.32 s
  instead of 0.45 to get there), user request; same path.
- Bottom bar, sideways, user request: with no other app on that side nothing
  moves. `PhoneTouch.cpp` stops the tape at the first / last window (no
  stiff pull, no bounce), and the app's picture stays with its window
  (`Gestures.qml: appBeside()`). It was the picture that slid like a shadow.
- `Gestures.qml`: up a little and then sideways also walks the apps. Below
  40 px it only moved the picture and changed nothing.
- `DockApps.raise()`, used by `Dock`, `Home` and `AppDrawer`: the icon of an
  Android app that is already open focuses its window. Launched again,
  Droidloom only asks for the focus and Hyprland does not give it.
- Tested with simulated touches, not yet with a finger.

### 2026-12-28 (evening): the phone's settings, with Hyprland's inside

- `SettingsPanel.qml` (new, takes the place of `HyprMenu.qml`), user request: the panel that opened Hyprland's options is now the whole phone's settings, laid out as Android's: profile; network, devices; screen, sound, wallpaper and theme, Hyprland; battery, storage, security; updates, about. Hyprland's old pages are one level further in (`pages`, each with its `parent`; `keys` + `level` = the way to the one shown). "Restablecer" is only on Hyprland's pages.
- Every row uses what the shell already had (`Status`, `Sounds`, `ChargeLimit`, `KeepAwake`, `Updates`, `HyprSettings.setHz`). Only storage, the battery's health and the number of fingerprints are asked for here (`probe`).
- Wi-Fi, Bluetooth, Tailscale and the profile open their own panels over it (`signal ask`, `cover`), growing out of the row, and going back returns to it. In both quick settings `back()` and the focus ring look at the settings last, for that reason.
- `SwitchRow`, `SliderRow`, `ChoiceRow` take a Hyprland `option`, or a value (`on`, `value`, `current`) and a signal (`toggled`, `moved`, `picked`).
- IPC: `qs ipc call panel settings | hyprland | page <name>` (names in `pages`; it was a number).
- `Status.wallpapersAsked()`: the island shows its wallpaper picker.
- Checked with a uinput touchscreen and screenshots, the three themes and landscape. Not checked: a real finger; "Bloquear ahora", "Instalar" and the USB row were not pressed. Not there yet: adding a fingerprint, the PIN, apps.

### 2026-12-28 (later): the apps go with the finger; the whole way when minimising

- Walking the apps from the bottom edge: sideways at once, or up and then sideways. The plugin moves the scrolling layout's tape itself (`PhoneTouch.cpp`, "The tape under the finger"; the shell only says `tape start DX`), reading the finger frame by frame (1.5 px per px); let go, a spring takes it to the next window with the finger's speed. **The direction is now that of the finger** (left brings the app on the right; it was the other way round).
- Fullscreen flicker: each step left fullscreen, moved the focus and went back, and Hyprland faded the windows with the wallpaper behind. Now the others in the workspace are made fullscreen too when the walk begins and stay so (three fingers down takes them all out), their fade is skipped, and a workspace rule without gaps, border nor corners holds meanwhile. `focuscolumn` and the two finger column swipe use the same.
- A frame placed in `render.pre` takes its damage with it: ask for the next one in `doLater`, or the tape stops halfway (it does not show while recording the screen).
- `Minimise.qml`: the picture is seen all the way to the icon (slower spring, the icon only at the end); a fullscreen app's corners grow as it lifts off. `Status.askHyprland()`: requests over Hyprland's socket, no `hyprctl` process in the middle of a gesture.
- Checked with a uinput touchscreen, screen recordings and window positions. Not checked: a real finger, landscape.

### 2026-12-28: the bottom bar stays with an app fullscreen

- User request: `NavBar.qml` no longer hides and `Gestures.qml` keeps its bottom strip and pill while `Theme.appFullscreen` (replaces the choice of 2026-12-13). A three-finger fullscreen app is maximized, so it ends above the bar (18 px less) and nothing of it is covered.
- Plugin (`PhoneTouch.cpp`, patch regenerated): two fingers up / down also pin / unpin the dock over such an app (it loses its own two finger vertical scroll). Only real fullscreen (`FSMODE_FULLSCREEN`) still keeps it.
- Checked with a uinput touchscreen on two fullscreen kitty windows: scrub both ways, dock in and out, flick to minimise, long swipe to the overview. Not checked: a real finger, an app in real fullscreen.

### 2026-12-26 (18:20): the lock screen finds the fingerprint again sooner after a sleep (on the phone)

- `rust/nx769j-greeter` (`finger.rs`, `main.rs`): the sensor's service is stopped for each sleep (`nx769j-fp-sleep`); the lock screen took that for an error and waited 5 s before asking again, so people met the PIN. Now it looks every 0.2 s, for 10 s.
- Checked off screen with a pretend service away for 1.2 s: back 5.0 s after the stop before, 1.2 s now. Not checked: the real lock, a real sleep. Install: `sudo sh ~/huella.sh` (backup `nx769j-greeter.bak-2026-12-26-huella`).

### 2026-12-26 (17:00): why it draws ~190 mA asleep; kernel patches 0034 and 0035 to build (on the phone, for the laptop)

- The charge counter counts one cell of the two in series: 190 mA there is ~0.75 W from the pack. Awake with the screen off it draws about the same: a fixed load, not the CPU nor the wakes.
- **Wi-Fi, about half** (~190 mA with it, ~80 to 100 in most sleeps without; 18 December was ~220 without, not explained). Stock hands the PCIe link to the ADSP while suspended (`qcom,drv-supported`), so the chip can sleep. The running kernel has that code (linux-perpetua 86a6e912ff, 3664004f0d, c53368376f) and its driver is bound to the ADSP's `pcie_drv` channel, but our DTS lacks the property. On the OnePlus Ace 3 (same WCN7850) power save took the phone from 0.79-0.86 W to 0.305 W (7c98a10e6b).
- **`0035`**: the property, WAKE# active low, and for SM8650 the two clock changes the SM8550 got (PHY GDSC kept, TCSR refclk gate without XO; that vote may also be why `aosd` is always 0). The DTB and the clock files compile; not booted.
- **`0034`**: AUTO instead of forced PWM on 7 SMPS + 2 BOB. Stock forces a mode on none of them. How much it saves is not known. It can be tried now, without a reboot, with a test module (`sudo sh ~/ahorro.sh`, source in `~/.cache/nx769j-sueno`; not run yet).
- **To test 0035**: `fastboot boot` first, do not flash. 1) Power save still off (udev rule 92): suspend 5 min, look for `DRV command ... failed` in dmesg, no `link up` on resume, a Telegram call wakes it. 2) Only then `iw dev wlan0 set power_save on` and repeat: without the hand-off that hung 2 times out of 2, and that this cures it is only a guess. 3) A night; if good, rule 92 and `nx769j-wifi-ps` go.
- The running kernel's exact source (cameras, tee-fp) is only on the laptop: `kernel/BASE` + `kernel/patches` do not give the same configuration.

### 2026-12-26 (later): the home screen has pages, as on Android (on the phone)

- `Home.qml`, user request: something carried (app, folder, widget; also from the drawer or the dock) and held 0.6 s at the right edge goes to the next page, a new one past the last; at the left edge, back. That edge lights up. A swipe sideways on an empty place or on an icon changes page with the finger. Dots over the dock (on its side, right of it) with two pages or more.
- Each item of `nx769j-home.json` has a `page` (none: the first), the same upright and on its side. A page left empty goes away, but for the first. `qs ipc call home page N` shows one (0: the first).
- Checked off screen with simulated touches (headless cage, the home layer as a plain window), upright and on its side: new page, swipes, folder, widget, app onto app, emptied page. Not checked: a real finger, a drag from the drawer or the dock, neo. Backups `*.bak-2026-12-26-paginas`.

### 2026-12-26: the camera's flash as a torch, with a fader (on the phone)

- `leds-qcom-flash` was built but the PM8550's flash node is disabled. Stock tree (dtbo, Pineapple MTP): outputs 1 + 2 together, 500 mA at most each as a torch. Ours: 300 mA in total, `white:torch`.
- **For the laptop:** `kernel/patches/0033` enables the node. It compiles; not booted yet.
- Until then, new module `rootfs/torch/` applies the same as an overlay and makes the device again under the PMIC (the kernel puts it on the platform bus, where the driver finds no regmap). Loaded at boot by `/etc/modules-load.d/nx769j-torch.conf`. Built on the phone against `linux-perpetua` branch `perpetua/v7.3` with SUBLEVEL set to 7 and `/proc/config.gz`; a new kernel needs a new build, or the patch.
- Shell: `Torch.qml` (LED through `brightnessctl`, level kept in `~/.local/state/nx769j-torch.json`), `TorchFader.qml`, `QuickTile.qml` (`fader`), `QuickPanel.qml`. Tap: on / off. Long press: the button grows down to three times its height and the finger sets the level; sideways it still moves the button. The user tried it: works; adjustments to come.
- Known: the driver turns the LED off and on at each change, so it may flicker while the finger moves.

### 2026-12-26: into the repo: Lemon's music widget, no bar in Infinite Fusion (on the phone)

- Live on the phone since 23 / 24 December, only now in `rootfs/shell`.
- New `MusicWidget.qml` (4x1 cells, home screen): the song of Lemon or the last one, with heart, previous, play, next. Added from Lemon's menu or `WidgetSheet.qml` ("Música").
- `Media.qml` reads `~/.local/state/lemon-now.json` (written by Lemon's service: saved, next, lyrics, last song) and gives orders with `~/.local/bin/lemon --do`. The island's `MiniPlayer.qml` has a last row: heart, the line sung or what follows, open the app.
- `Status.qml`: a window of class `Game-arm64` (Infinite Fusion) opens with the bar and the island hidden; they come back when a window closes.

### 2026-12-26: the phone sleeps again with the fingerprint service on (on the phone)

- From 23 to 25 December every suspend failed (0 good, 1320 failed; `/sys/power/suspend_stats`, `last_failed_dev` = fingerprint): `tee-fp` returns `-EBUSY` while the sensor has power, and `nx769j-fingerd` keeps it on.
- New `rootfs/bin/nx769j-fp-sleep` -> `/usr/lib/systemd/system-sleep/`: stops the service before each suspend and starts it after. Installed.
- First night: 71 suspends, no failure, asleep ~98 % of the time, but still ~200 mA (23 % in 6 h). Wakes are no longer the problem, the current while asleep is.
- For the laptop: `retain_in_suspend = true` for `goodix,gf96xx` in `tee-fp.c` is the clean fix; the hook goes away then. Wi-Fi power save on while suspending hung the phone 2 times out of 2 (10 and 25 December).

### 2026-12-25: Wi-Fi level on the lock screen (on the phone)

- `nx769j-greeter` `wifi_signal`: from `iw dev wlan0 link`. The kernel has no `/proc/net/wireless` (`CONFIG_CFG80211_WEXT` off), so the icon always showed only its dot. Checked with `--preview`; goes in with `sudo sh ~/bloqueo.sh`.

### 2026-12-25: new Fondos icon (on the phone)

- `apps/fondos/nx769j-fondos.svg`: a landscape in silhouette (trees in bloom, snowy mountain, fence), own drawing after a picture the user chose. Installed; backup `~/.local/share/icons/hicolor/scalable/nx769j-fondos.svg.bak-2026-12-25`. A running qs may keep the old one in memory.

### 2026-12-25 (09:00): the lock screen's movements stuttered (on the phone)

- `scene.rs`: the timer took "asked for, not drawn yet" for a screen that was off and waited 500 ms: 2 pictures a second. Now each picture drawn asks for the next (`Part::arm`), and nothing runs while nothing is drawn.
- `main.rs`: the wallpaper is a cairo surface (`Photo`), not a texture: GTK's cairo renderer converted all of it for every picture, on every core. The hint breathes in steps (15 a second): that renderer paints the whole window for each picture, whatever changed, and it did so 120 times a second.
- Measured in a headless cage at 1116x2480, `--preview`: about 2 cores before (always, while lit), under half of one now with movements; "glitch" every 45 ms, its own step. Not checked: the real lock, battery. Installed with `sudo sh ~/bloqueo.sh`.

### 2026-12-25 (00:10): unlocking, the session comes out of the blur (on the phone)

- `nx769j-greeter` `leave()` (finger, PIN and password): class `leaving` on the layers: clock, icons and hint fade (160 ms) while the wallpaper turns into its blurred copy without the dark shade (200 ms, `BLUR`), then the window fades over the live session (420 ms, `FADE`, was 350). With the keypad open the blur is already there. What is blurred is the wallpaper, not the session. User request.
- Checked with a build of `--preview` that leaves by itself, with screenshots. Not checked: the real lock with a finger, neo theme. Goes in the same binary as the entry below: `sudo sh ~/bloqueo.sh`.

### 2026-12-25 (later): the Hyprland panel opens from the last row, upwards (on the phone)

- `HyprMenu.qml`, `QuickPanel.qml`, user request: it grows up from the Hyprland button like fastfetch's, the profile's and power's panels (same place, width, border and dimming; the power button stays in sight, the card no longer fades). `toY` is gone: `toBottom` and `topLimit`. The button's icon has no outline: thinner.
- Checked with screenshots (home page, border page, half open), opened by IPC. Not checked: touch, neo, landscape. Backups `*.bak-2026-12-25-hyprabajo`.

### 2026-12-25: the dock slides sideways to more apps (on the phone)

- `Dock.qml`: a sideways drag slides the row (snaps to whole icons); after the 4 fixed apps come `DockApps.more` and a "+". The "+", or a long press on one of the extra apps, opens the new `DockMoreSheet.qml`: a grid of every app, a tap puts it in or out, the number is its place. Hidden, or once an app is opened from it, the dock goes back to the fixed ones; an icon being dragged does so too.
- The list is `~/.local/state/nx769j-dock-more.json` (written on the first change; default Infinite Fusion, Firefox, Fondos, hyperV). A fixed app is not repeated in it.
- Checked in a copy of the shell in a headless cage (slide, snap, sheet, toggling), driven from QML. Not checked: touch, the drag to / from the dock, neo, landscape. After the hot reload `qs ipc` answered "Not ready to accept queries yet" (not known whether it did before); a qs restart should clear it. Backups `*.bak-2026-12-25-dockscroll`.

### 2026-12-24 (later): an app opened from an empty workspace goes to the right of the last one (on the phone)

- `Status.joinWindows()` is back, called by every launcher (dock, home screen, drawer, price and music widgets), with one difference: a workspace made by the corner swipe (`Status.newWorkspace()`), or one where a window already opened while shown, keeps its apps. Only an empty workspace reached by the overview or two fingers sends the app to the last used workspace with windows, in a new column on the right. User request.
- Tested with `hyprctl taptest`: dock then home icon, and home icon then dock after the corner swipe. Not tested: the drawer and the widgets. An app with a single window (Telegram) goes to the window it already has. Not in the repo: the music widget's line (`Media.qml` here is older). Backups `*.bak-2026-12-24-derecha`.

### 2026-12-24: apps open on the workspace shown, from everywhere (on the phone)

- `nx769j.lua`: `misc.initial_workspace_tracking = 0`. By default the first window could go to the workspace where qs was started. Dock, home screen and app drawer now all open on the workspace shown.
- `Dock.qml`: terminal tools (Terminal=true) open in kitty, as from the home screen and the drawer.
- Tried and undone the same day at the user's request: the corner swipe showing the home screen over the windows (`Status.homeOver`), and apps opened on an empty workspace joining the last one with windows (`Status.joinWindows()`). It felt like having only one workspace. The corner swipe goes to an empty workspace again. That version is in `*.bak-2026-12-24-deshecho`.

### 2026-12-24 (17:35): Fondos edits the lock screen: clock, icons, movements, framing (on the phone)

- `apps/fondos`: a wallpaper opens with three modes. **Capas**, as before. **Bloqueo** (`LockTools.qml`, replaces "Ver"): clock, date and any number of Nerd Font icons (up to 24 items); drag, stretch with the dots, pinch; font, weight, colour, border / glow, and 13 movements that can be mixed (speed, force, pause); behind or in front of the subject. **Encuadre** (`ViewTool.qml`): the whole picture and the part that the lock screen shows; the home screen is not changed. The first page shows each picture's size. User request.
- `rust/nx769j-scene` (new crate): the layout (`~/Pictures/wallpapers/.lock/<file>.json`, one for each wallpaper) and the only code that draws it, used by the app (`src/lockitem.rs`, a QQuickPaintedItem) and by the lock screen, so both look alike. A new movement: `fx.rs` (`KINDS`, `length`, `Pose::at`, `reach`) and its name in `LockTools.qml`. **It runs inside the lock with panic = "abort": no unwraps nor indexing; numbers from the file go through `Item::sane`.**
- `nx769j-greeter`: `scene.rs` (new), `depth::whole`, `load_wallpaper`. Without a file the lock screen is as before; with a call or an alarm, the ordinary clock. `Editor::ordinary` repeats the ordinary places: change both alike.
- Fonts: `rootfs/fonts/bloqueo/` (16, OFL) in `~/.local/share/fonts/nx769j-bloqueo/`. `apps/fondos/glyphs.txt`: icon names (nerd-fonts 3.5.1) present in the phone's CaskaydiaCove.
- Built on origin/main, whose greeter has the call card with Rechazar / Colgar.
- Checked off screen: the app's modes with simulated fingers, saving, going back to the ordinary screen; the lock with `--preview` in both themes and with a call. CPU no higher than the previous lock's. Not checked: a real finger, the real lock, the PIN pad and an alarm over a layout, battery. App installed (backup `nx769j-fondos.bak-2026-12-24-bloqueo`); lock screen not installed when this was written: `sudo sh ~/bloqueo.sh`, backup `nx769j-greeter.bak-2026-12-24-editor`.
- Tests with a copy of the home: copy `.depth`, do not link it (saving wrote through the link to the real one).

### 2026-12-23 (23:59, profile): the profile picture opens the user's own panel (on the phone)

- `ProfilePanel.qml` (new, on `GrowPanel.qml`): picture, name, number (hidden until tapped), a contact QR (vCard, `qr.js`), the next three calendar events and the last three notifications. The pencil: name, number and picture (newest of `~/Pictures`, `~/DCIM`, `~/Downloads`). User request.
- `Profile.qml` (new singleton): `~/.local/share/nx769j/profile.json` (mode 600) and `avatar.png` there, cut to 512 px with `vips thumbnail --crop attention`; the first picture is kept as `avatar-original.png`. The name is only the one shown, not the login. `ProfilePhoto.qml` (new) draws it round.
- `GrowPanel.qml`: `boxX`, `lift` (up, over the keyboard, while typing) and a height that changes smoothly.
- Tested with simulated touches (a photo, typing, saving, the QR drawn but not scanned). In a QML type, `left` / `right` / `top` / `bottom` cannot be property names (FINAL). Backups `*.bak-2026-12-23-perfil`.

### 2026-12-23 (23:59, icons): the bar's icons stay in the full quick settings (on the phone)

- `QuickPanel.qml`: with stage 2 the bar's icons no longer fade: they come down to the date's line, on the right, 1.2 times as big, ending where the brightness slider ends. They give way to a button's own panel. The cup (`KeepAwake`) leaves the clock and joins them, first on their left. User request. Backup `QuickPanel.qml.bak-2026-12-23-iconosbar`.

### 2026-12-23 (23:59, last): fastfetch in the quick settings (on the phone)

- `FetchPanel.qml` (new): a dark bar over the rest of the last row opens a small panel with what `fastfetch` says (the user's own config, no logo; "Terminal" left out), asked each time the quick settings open. User request.
- `GrowPanel.qml` (new): the growing panel that was in `PowerMenu.qml`, now shared by both. The profile picture is 36 px in its 50 px button (thicker ring).
- Hot reload with a new file fails the first time ("is not a type"): `touch QuickPanel.qml` loads it, no need to restart qs. Backups `*.bak-2026-12-23-fetch`.

### 2026-12-23 (23:59, later): the Hyprland button goes beside the power one (on the phone)

- `QuickPanel.qml`: Hyprland's options open from a round button (50 px) left of the power button (60 px) in the last row; both are the new `QuickRound.qml`. The row under the clock is gone, and "hypr" is no longer in `QuickOrder.qml` (a saved order drops it by itself): it cannot be dragged. User request.
- Then (user request): the Hyprland button is dark with a white icon (`dark` in `QuickRound.qml`), the power icon is 38 px (was 28), and left of them the profile picture is back, 42 px in a 50 px button of the same dark colour; a tap on it does nothing yet. Backups `*.bak-2026-12-23-foto`.
- An inline `component` at the end of `QuickPanel.qml` did not load ("is not a type"), hence the file. Backups `*.bak-2026-12-23-hypr`.

### 2026-12-23 (23:59): quick settings: thicker brightness slider, no profile picture (on the phone)

- `PillSlider.qml`: track 32 px (was 16), handle 50 (was 34), moon 32 (was 26). `QuickPanel.qml`: the picture beside the clock is gone (its file, `~/.local/share/nx769j/avatar.png`, is kept). User request. Backups `*.bak-2026-12-23-brillo`.

### 2026-12-23 (23:55): quick settings: rounder when off, bigger icons, over the keyboard (on the phone)

- `QuickPanel.qml` / `QuickTile.qml`: buttons 0.72 as tall as wide (was 0.82). Off is no longer smaller but rounder: corner 0.5 of the height (a pill), on 0.32 (was 0.4 for both). Icons 40 px (were 30). User request.
- The blur covers the on-screen keyboard too: `nx769j.lua` gives the quick settings' layer `order = -1` (the call, the alarm, notifications and the volume -2). In Hyprland 0.57 the lower number is drawn on top. While a Wi-Fi password or Bluetooth PIN is typed in it, the panel goes down to the Top layer, so the keyboard is over it.
- Backups `*.bak-2026-12-23-redondos`, `nx769j.lua.bak-2026-12-23-orden`.

### 2026-12-23 (23:45): quick settings: taller buttons, a power button with its own panel (on the phone)

- `QuickPanel.qml`: buttons 0.82 as tall as wide (`tileRatio`; was 0.62, kept on its side for lack of height). `QuickTile.qml`: those that are off are drawn at 88 %. User request.
- The row Bloquear / Reiniciar / Apagar is gone. At the very bottom of the screen (stage 2), a round power button at the right end opens `PowerMenu.qml` (new), which grows out of it with the three options; restart and power off still ask for a second tap (3 s).
- The rows no longer clip once open: a pressed button grew past the edge and was cut.
- Tested with simulated touches up to the first tap on Reiniciar; lock, restart and power off themselves not run. Not seen: neo, on its side. Backups `*.bak-2026-12-23-power`.

### 2026-12-23 (23:35): quick settings with a swipe down on the home screen (on the phone)

- `Home.qml`: a swipe down on an empty place of the home screen pulls the quick settings down with the finger (a longer pull, the second stage), as the bar's right part still does; `shell.qml` passes `panel`. User request.
- `AppDrawer.qml`: the search field is 482 px wide, in line with the icons' sides (was 526), and 32 px below the sheet's top (was 16).
- Tested with `hyprctl touchtest`. Backups `*.bak-2026-12-23-rapidos`.

### 2026-12-23 (23:25): app drawer up to the windows' top, icons as on the home screen (on the phone)

- `AppDrawer.qml`: the sheet stops at the top edge of the windows (`sheetTop`; if `gaps_out` changes in `nx769j.lua`, change it there), so the status bar and the island stay in sight and no longer fade (`Status.appDrawer` is gone; `StatusBar.qml`). Only what the sheet covers is blurred (`ClippingRectangle`), not the whole screen. User request.
- The search field goes from side to side, as wide as the windows (526 px, was 420; at most 720 on its side).
- Icons at `Theme.homeIcon` (76, were 52; `Theme.appIcon` is gone), rows of 118 as on the home screen, more columns with the phone on its side.
- Checked with screenshots and simulated touches in the dark theme, upright. Not seen: neo, on its side. Backups `*.bak-2026-12-23-iconosgrandes`.

### 2026-12-23 (23:10): the app drawer is a sheet from the bottom edge (on the phone)

- `AppDrawer.qml`: a sheet, round on top, that slides up from the bottom edge with the finger over the blurred screen (it used to fade in in place). Swipe down on the apps (list at its top) or the search field: it goes down with the finger, 1:1. A flick goes where it points; let go slowly, a quarter of the way decides. User request.
- The pull is a `PointHandler` (watches, no grab) in an item over the icons: under them, or straight in the window, it got no touches. While it pulls, the list is not `interactive` and the icons do not open. `Home.qml` passes a `gain`, so the sheet is full when the finger gets to the top.
- Fixed on the way: a tap under the last row did not close it, and a tap on the search text did not bring the keyboard.
- Tested with `hyprctl touchtest` / `taptest`: up, down, flicks, a scrolled list. Not with a finger, nor in the neo theme. Backups `*.bak-2026-12-23-panel`.

### 2026-12-23 (23:00): the keyboard goes when the app changes (on the phone)

- `Status.qml`: with the on-screen keyboard up, another window in front, the window in use closed, or another workspace hides it (Hyprland's `activewindowv2`, `closewindow`, `workspacev2`), until a text field is tapped again. Before, wvkbd kept it if the new app had a text field in use. User request.
- Tested with a second kitty window (`hyprctl taptest`, `focuscolumn`): tap shows it, switching hides it, coming back leaves it hidden, tapping shows it, closing hides it. Same edit in `rootfs/shell/`. Backup `Status.qml.bak-2026-12-23-teclado`.

### 2026-12-23 (22:50): app drawer with a swipe up on the home screen (on the phone)

- The app drawer opens with a swipe up on an empty place of the home screen (`Home.qml`, the `empty` MouseArea; the drawer follows the finger), no longer by pulling down left of the island: that pull zone is gone (`AppDrawer.qml`, `Theme.islandLeft`). User request.
- Over an open app there is no gesture for it: only `qs ipc call drawer open`.
- `Home` takes `drawer` in `shell.qml`. The same edits were made in `rootfs/shell/`; other live changes of today in those files are not copied here. Backups `*.bak-2026-12-23-cajon`.

### 2026-12-23 (21:10): Lemon in Rust + QML: heart and words in the island, a music widget (from the laptop)

- Lemon (`~/redboot/audiube/src/phone` on the laptop, github.com/idrode/lemon, not in this repo) is now a user service, `nx769j-lemon` (started by D-Bus when needed, ends alone after 10 min of silence), and a window that can be closed with the music going on. Binary `~/.local/bin/lemon`; the shell uses `lemon --do heart|lyrics|play|next|previous` and MPRIS. It keeps the phone from suspending only while it plays, and pauses for a call. **Never open the old one (`~/.local/bin/lemon-antigua`) beside it: both write the same library.**
- `Media.qml` also reads `~/.local/state/lemon-now.json` (saved, words, what follows, the last song). `MiniPlayer.qml`: a last row with the heart, the line being sung (or what follows) and the way to the app. `MusicWidget.qml` (new, 4 x 1 cells; its keys work in place), made in `WidgetSheet.qml` ("Música") or from Lemon's icon menu; `Home.qml`: widget type `music`.
- Lessons: `left` is final in QML (no property nor signal with that name); a `FileView` cannot watch a file in a folder that does not exist yet; Qt logs to the journal without `QT_FORCE_STDERR_LOGGING=1`, so a window that fails to load looks only black. New icons: `gtk-update-icon-cache -f -t ~/.local/share/icons/hicolor`.
- Checked: 19 checks of the service against YouTube in silence, every screen in a headless cage, the island's player and the widget with simulated taps; the shell reloaded without errors, the library (5 songs) is the same. Not checked: a finger, the real sound, the widget on the real home screen, the neo theme, a real call.
- Backups `*.bak-2026-12-23-lemon`. Back: those QML files, `lemon-antigua` over `lemon`, and remove `~/.local/share/dbus-1/services/org.nx769j.Lemon.service`.

### 2026-12-23 (20:20): our own Teléfono and Mensajes (from the laptop)

- New `apps/telefono/` (Rust + QML): calls and SMS in one program, `~/.local/bin/nx769j-telefono` (`--mensajes`, `--daemon`; see its README). The user service `nx769j-telefono` replaces `nx769j-call-bridge` and `nx769j-chatty` (both disabled; **never run Chatty beside it: both take the SMS out of the modem**). GNOME Calls and Chatty stay installed, hidden from the drawer; the dock has the new ones; their history was imported. Contactos calls and writes with them.
- The service sets the call audio itself. Before, only GNOME Calls did, and it was not running: answering from the shell's call screen probably gave no sound.
- `Notifs.qml`, `CallRinger.qml`: "Rechazar", for notifications with a `reject` action. `InCall.qml`: a modem call (`$XDG_RUNTIME_DIR/nx769j-call-active`) also counts for the proximity sensor and for staying awake. `nx769j-greeter`: Rechazar while it rings; Altavoz / Colgar and the time during a call, without unlocking.
- Lesson: a D-Bus method of ours must not ask others over the connection it is served on: it waits for itself.
- Checked: 29 checks against a pretend modem (`tests/service.sh`), every screen in a headless cage with simulated taps, the lock screen's cards with `--preview`, permission to create calls and SMS. Not checked: a real call (sound, speaker, mute, proximity), a real SMS, a finger. Backups `*.bak-2026-12-23-telefono`.
- Back: `systemctl --user disable --now nx769j-telefono; systemctl --user enable --now nx769j-chatty nx769j-call-bridge`.

### 2026-12-23 (19:45): ModemManager 1.24.2-2.2, security fixes (from the laptop)

- `rootfs/modemmanager/`: two more upstream patches. `0008` CVE-2026-95622 (a malformed cell broadcast, e.g. a fake emergency alert, killed the daemon; backported by hand to 1.24.2), `0009` control characters in an SMS sender's name.
- Checked: 31 of 31 tests; without 0008 its new test aborts. Installed: data back in 42 s, no SIM PIN asked. Not checked since: a call, an SMS, a suspend. Built in `~/src/modemmanager-2.2`; back: `pacman -U ~/src/modemmanager/modemmanager-1.24.2-2.1-aarch64.pkg.tar.xz`.

### 2026-12-23 (19:15): the keep-awake cup sits by the clock (from the laptop)

- The cup shown while "screen always on" is active moved from `BarIcons.qml` to the left, right after the time (`StatusBar.qml`, and `QuickPanel.qml` while the panel covers the bar).
- Checked on the home screen with a screenshot; not checked: pulling the quick settings down. Backups on the phone: `.bak-2026-12-23-cup`.

### 2026-12-23 (19:25): mobile data comes back by itself, also asleep (from the laptop)

- `nx769j-mobile-data`. Cause of the long outages (19 December: 2 h 15 min and 2 h 39 min): the phone went back to sleep 5 to 20 s into every attempt to reconnect, and Orange / Bouygues reject this SIM for a while (cause 17) without the modem leaving them. SFR (20810) appears in none of the ~640 rejections logged since 9 December.
- Now: a block sleep inhibitor while it recovers (240 s at most, then 90 s on later wakes, every 10 min at most); after 25 s without packet service it tries the other `PREFER_OPERATORS`; without Wi-Fi an RTC timer (`nx769j-data-retry`) wakes the phone to try again after 15 min, doubling up to 1 h. It looks every 8 s (was 15).
- Checked: radio off and on, back in 7 s; sent to Orange, rejected, back on SFR in 6 s; with a fake `mmcli`, the change of operator and all of them refusing. Not checked: an outage while really asleep, the RTC wake. Backup `/usr/local/bin/nx769j-mobile-data.bak-2026-12-23`.
- Battery asleep, 16 to 23 December: ~190 mA with Wi-Fi (~82 without, 16 December); Tailscale up: 82 wakes/h, down: 5.

### 2026-12-23 (19:10): our own camera app, cARMera, first version (from the laptop)

- `~/.local/bin/carmera` (Rust + QML, laptop `~/redboot/carmera`, not in this repo) on braun: four cameras, 1x / 2x and pinch zoom, tap to focus, timer, grid, viewer with bin. Photos in `~/Pictures/Cámara`. No video yet. Open Camera (Droidloom) removed, also from `nx769j-apk-update`'s list; back with `droidloomctl install` of its F-Droid APK.
- New icons for cARMera and Fondos (`apps/fondos/nx769j-fondos.svg`): full squares, named in `AppIcon.qml` (`bleed`). Backups `AppIcon.qml.bak-2026-12-23-iconos`, `nx769j-fondos.svg.bak-2026-12-23`.
- braun: the picture gets its light in ~1 s (was 3.5 s, front 5.5 s) and at once when a camera is opened again within 10 min. Backup `/usr/local/bin/braun.before-fast-light-23`.
- Checked in a headless cage with the real cameras: all four, both landscapes, photos upright, closing right after a photo. Not checked: a finger (taps, pinch, swipes, delete), the app on the real screen.

### 2026-12-23 (18:55): a black spot over the front camera while it is in use (from the laptop)

- The front camera is under the panel: lit pixels over it left a grid and a veil of colour in every picture. Found with white strips and the raw frames: a circle of ~15 px at the top centre, 30 px from the edge (portrait 279,30). `CameraCover.qml` (new, in `shell.qml`) draws a 44 px black disc there while `/run/braun/front` is 1; it follows `nx769j-rotation`.
- That file is written by braun (Denial's camera service, not in this repo; our changes are in the laptop's `nx769j-video` branch), with `RuntimeDirectory=braun` in its unit.
- Checked, landscape, white screen: stray light 36 -> 1.9 (black screen: 1.3). Not checked: portrait, the other landscape. Backups `shell.qml.bak-2026-12-23-camara`, `/root/braun.service.before-front-23`, `/usr/local/bin/braun.before-merge-23`.

### 2026-12-23 (18:15): a finger for sudo (from the laptop)

- New `nx769j-fp-pam` (in `rust/nx769j-fingerd`), run by `pam_exec` from `/etc/pam.d/sudo` (`rootfs/fingerprint/pam-sudo`), and its window `rootfs/fingerprint/ask.qml`: shows the command, a finger confirms. "Usar contraseña", Enter, 30 s or 5 wrong fingers: the password, as always. Not over ssh, nor without a terminal, nor for `su`.
- The match goes from the service to the root process; the window, run as the user, can only say `lit` and `cancel`.
- Backup on the phone: `/etc/pam.d-sudo.bak-2026-12-23`. **Try PAM changes under another service name, and `faillock --user ander` after: three failed tries lock the password for 10 minutes.**

### 2026-12-23 (18:05): fingerprint unlock (from the laptop)

- It works: the light for the sensor belongs at (558,1858), the centre ZTE gives; until now it covered half of the sensor. How it was found: `fingerprint/README.md`.
- New `rust/nx769j-fingerd` (service `nx769j-fingerd`, command `nx769j-fp enroll|verify|list|delete|status|reset`) with `systemd/nx769j-{fingerd,qtee-supplicant}.service`; enabled on the phone. It needs `libqcomtee.a` to build, so it is not in the workspace's default members.
- `nx769j-greeter` (`finger.rs`): a mark over the sensor while the keypad is hidden, a finger on it draws the light and unlocks. Paused with the keypad open; not after 5 wrong fingers nor with the PIN blocked, until the PIN or the password. The login after a boot still asks for the password.
- A finger must stay still 100 ms on the sensor (swipes do not count) and the panel must be on.
- Backup on the phone: `nx769j-greeter.bak-2026-12-23-huella`. The logs show no suspend nor 5 failures in a row yet, and no reboot with the service enabled.

### 2026-12-22 (19:05): charge up to 80 %, a quick settings button (from the laptop)

- New `ChargeLimit.qml` (singleton, `qs ipc call chargelimit set|get|read`) and the button `charge` in `QuickPanel.qml` / `QuickOrder.qml` (last place). On = thresholds 75/80, off = 95/100, in `qcom-battmgr-bat/charge_control_{start,end}_threshold`. State in `~/.local/state/nx769j-charge-limit`; written again when the shell starts and when a charger is plugged in, since the kernel forgets it on reboot.
- New `udev/95-nx769j-charge-limit.rules`: the video group may write both files.
- Checked: with the end at 65 % and the battery at 69 % the charge stopped within 6 s (1.3 A to ~0) and came back with 75/80; the button's state on and off over IPC. Not checked: a finger on the button, a reboot, stopping at 80 % while suspended (the kernel holds the charge itself, so it may need to be awake).
- Backups on the phone: `QuickPanel.qml` and `QuickOrder.qml` `.bak-2026-12-22-carga`.

### 2026-12-21 (23:10): bigger round PIN keys (on the phone)

- `rust/nx769j-greeter/src/main.rs`: PIN keys 96 px (were 84), digits 39 px, `PIN_BOTTOM` 176. negro: still white at 20 %. neo: now round and see-through too (white at 45 %, black line, no hard shadow); the rest of neo stays square.
- The sources copied here also bring that evening's work, built in `~/.cache/nx769j-depth` and not in the repo until now: `depth.rs` (the wallpaper's subject in front of the clock, masks in `~/Pictures/wallpapers/.depth/`) and the keypad as a layer of its own.
- **The keys were rectangles on the real lock**: `~/.config/gtk-4.0/gtk.css` (`button { border-radius: 20px; min-height: 40px }`) beats application styles. The greeter's CSS now loads at `PRIORITY_USER + 1`; this also gives the password keyboard and SOS their intended sizes back. `--preview` tests with another HOME must copy that gtk.css, or they do not show it.
- negro: pressed PIN key white with a black digit, typed dots white (both were mint).
- Checked off screen: both themes, with a call card, wrong and right PIN. Not installed when this was written: `sudo sh ~/pin.sh`; backup `nx769j-greeter.bak-2026-12-21-pin96`.

### 2026-12-21 (20:00): hyperV's price in the island, and its price alerts (from the laptop)

- `Island.qml`: closed and without a song, the pair pinned in hyperV nativa (its indicators sheet, "Precio en la isla"): coin, price, 24 h change. A long press opens the app on it; tap and pull as before. `Crypto.qml` reads it from `~/.config/hyperv-nativa/state.json` (`settings.island`). With a pair pinned `--feed` also runs outside the home screen, only for that pair, not while the bar is hidden nor with the screen off.
- Alerts: `Crypto.qml` runs `hyperv-nativa --alerts` while `alerts.json` has one waiting; it notifies with the hint `x-nx769j-hyperv` = symbol, and `Notifs.qml` opens the app on it when tapped. They do not wake a sleeping phone: what was crossed meanwhile is told when the screen comes on.
- Checked on the phone with simulated touches: price, alert, tap on its banner, network cut with the screen off. Not checked: a real finger, the long press, the neo theme, landscape, a night's drain. Backups `*.bak-2026-12-21-isla`.

### 2026-12-21 (19:35): lock screen: the PIN on a dark layer of its own (from the laptop)

- `nx769j-greeter`, lock mode: the keypad is an overlay of its own (`.sheet`), not the bottom of the column. Swipe up: blurred wallpaper darkened to 62 %, time / date / logo fade out, the PIN's glass circles rise a little below the middle (`PIN_BOTTOM`). The password keyboard stays at the bottom, now above SOS (it covered `?123`). A call or alarm card moves to the top, its buttons still work. Neo keeps its light layer and square keys.
- This replaces "keypad: the clock goes back up" of 19:15: it only does so for cards.
- Checked off screen with a test PIN: wrong, right (unlocks), every key's hit area, password, call card, closing. Not checked: a finger, the alarm card. Installed; backup `nx769j-greeter.bak-2026-12-21-pin`.

### 2026-12-21 (19:20): price widgets on the home screen (from the laptop)

- A long press on an empty place of the home screen (or hyperV nativa's icon menu: "Añadir widget") opens `WidgetSheet.qml`: one coin (2 x 1 cells: price, 24 h change, line) or a list of up to 8 (2 x 1, 2 x 2, or 4 x 2 past four). Tap: hyperV nativa on that coin. Long press: "Editar" / "Quitar"; drag moves it.
- New: `Crypto.qml` (prices), `CryptoWidget.qml`, `Sparkline.qml`, `WidgetSheet.qml`. `Home.qml`: items may be `widget: {type, symbols}` and take several cells (`span`, `fits`, `takenBut`; `placesFor` puts the big ones first).
- Prices come from `~/.local/bin/hyperv-nativa --feed SYMBOL...` (a separate project, not in this repo; without it the widgets show "—"). It runs only while the home screen is in sight (+20 s), and closes every connection within ~2 s of the screen going off: an incoming packet would wake the phone (WoWLAN).
- Lesson: in a `Repeater` whose model depends on `root.menu`, setting it to null destroys the button being tapped, and the ids are "not defined" in the next statement: do it all in one call to a function of `root`.
- Checked with touchsim and screenshots: add, edit, search with the keyboard, move, remove, an app dropped on a widget (nothing changes), folders still move, landscape, both themes. Not checked: a real finger, dragging a widget in landscape, a night's drain. Backups `*.bak-2026-12-21-widgets`.

### 2026-12-21 (19:15): lock screen: the wallpaper's subject in front of the clock (from the laptop)

- `rust/nx769j-greeter/src/depth.rs` (new): with a mask in `~/Pictures/wallpapers/.depth/<file>.png`, the clock goes down to the lowest place where the subject hides at most 32 % of a digit and 18 % of the time; date and logo above it. The subject is drawn by the clock, over the digits only. Keypad, call or alarm: the clock goes back up, whole. No mask or no good place: as before.
- `scripts/nx769j-depth` (new, computer only, rembg): makes the masks. A new wallpaper needs one; not automatic. The nine current ones are done; only `samur.png` has a subject at the right height.
- Checked off screen (`--preview` in a headless cage): both themes, call card, password keyboard. Not checked: a finger, the PIN pad, the alarm card. Built in `~/.cache/nx769j-depth` on the phone; installed with `~/profundidad.sh` (backup `nx769j-greeter.bak-2026-12-21-depth`; it also brought the pending 12-15 build of `bloqueo.sh`).

### 2026-12-21 (18:27): profile picture in the quick settings (from the laptop)

- `QuickPanel.qml`: a round picture at the right end of the big clock's row (stage 2), from `~/.local/share/nx769j/avatar.png` (already cut round, 512 px; not in the repo; without the file nothing shows). In landscape the Hyprland button moves left to leave it room. Edited on top of the phone's live file, which also has the "Pantalla encendida" button (KeepAwake) that this clone lacks. Backup `*.bak-2026-12-21-avatar`.

### 2026-12-21 (17:38): hyperV's icon fills its tile (from the laptop)

- `AppIcon.qml`: the icon `hyperv` (new drawing: a white silhouette of a bob-haired girl, empty face, on black) is treated like Droidloom's: edge to edge, no light tile. Another full-square Linux icon: add its name to `bleed`. Backup `AppIcon.qml.bak-2026-12-21-hyperv`.

### 2026-12-21 (17:30): home screen icons and folders as big as the dock's (from the laptop)

- `Theme.qml`: `homeIcon` 60 -> 76. `Home.qml`: a folder's tile is `iconSize` too (was 72, with the small icons sticking out to 80); now they stay inside it (`miniIcon` 32, 4 px round them; `miniPlace`). Open folder: cells 104 x 126. Landscape: at most 14 columns (was 16).
- Checked: screenshots with folders of 2, 3, 4 and 7 apps, closed and open, both ways up. Not checked: a real finger, dragging at the new size, the neo theme. Backups `*.bak-2026-12-21-big`.

### 2026-12-21 (17:25): dock like the iPad's: four bigger icons (from the laptop)

- `Theme.qml`: `dockIcon` 60 -> 76, `dockHeight` 86 -> 112, `dockPitch` 102, `dockPad` 5, new `dockRadius` 35 (was a full pill): the plate hugs its icons with 18 px all round. New `homeIcon` 60: the home screen and open folders (`Home.qml`) no longer take the dock's size.
- `DockApps.qml`: `max` 5 -> 4; kitty, the fifth, left the dock (still in the app drawer). The pinned dock reserves 26 px more.
- `Home.qml`: in landscape less room above and below the grid, so it keeps its three rows over the taller dock.
- Checked: screenshots both ways up, reorder with touchsim. Not checked: a real finger, the pinned dock, the neo theme. Backups `*.bak-2026-12-21-dock`.

### 2026-12-21 (17:15): home screen: not in the overview, usable behind floating windows, its own grid in landscape (from the laptop)

- **Overview** (plugin, `scrollOverview.cpp`; patch regenerated): the layer `nx769j-home` was drawn in every workspace's miniature. Now it fades out as the active workspace shrinks (scale 1 -> 0.85) and back in; never drawn in the others (`homeLayerAlpha`). If the namespace changes in `Home.qml`, change `HOME_LAYER_NAMESPACE`.
- **Floating windows** (`Home.qml`): `usable` replaces `workspaceEmpty`: icons take touches with no window or only floating ones. Behind a tiled one still not (a tap in a gap would open an app). Quickshell does not refresh `lastIpcObject.floating` by itself: `refreshToplevels()` on `openwindow`, `changefloatingmode`, `movewindowv2`, `workspacev2`. The dock is unchanged (empty workspace, or pinned).
- **Landscape** (`Home.qml`): the grid is 7 x 3 (more columns if they do not all fit); each item goes to the free cell most like its upright one (`places`, computed, never written), so upright again it is where it was. One moved in landscape keeps that place in `land` and its upright place does not change; moving it upright drops its `land`. Open folder: up to 5 columns in landscape.
- `qs ipc call home debug` also prints `usable`, the grid and the places.
- Checked with `tools/touchsim.py` and screenshots: tap and drag beside a floating kitty, eight items upright -> landscape -> upright, overview open / close. Not checked: a real finger, dragging in landscape. Backups `Home.qml.bak-2026-12-21-wide`, plugin `*.bak-2026-12-21-home`.

### 2026-12-21 (16:20): "screen always on" button in the quick settings (on the phone)

- **Cup button** (`QuickPanel.qml`, `QuickOrder.qml`; new `KeepAwake.qml`, `CupIcon.qml`): while on, the phone does not dim, lock, turn the screen off or suspend by itself. It holds a systemd inhibitor for `idle` only, which hypridle respects; the power key still locks and `nx769j-autosleep` still suspends then. Off again after a reboot. A cup in the bar while on (`BarIcons.qml`). `qs ipc call awake set true|false`, `get`.
- In landscape the lower row of buttons takes five columns instead of a new row (not checked on screen).
- Checked: over 80 s without input, no dimming nor lock; simulated tap on and off. Backups `*.bak-2026-12-21-awake`.

### 2026-12-20: home screen with folders; Contactos, our own address book app (from the laptop)

- **Home screen** (`Home.qml`, new; `DockApps.qml`, `DockDragLayer.qml`, `shell.qml`): apps dragged from the drawer onto a grid (4 columns, 7 in landscape) over the wallpaper, only on an empty workspace. Two dropped together make a folder; folders open where they sit; apps go in and out with spring animations (`SpringAnimation` 3.2 / 0.36), and a dropped icon glides to its slot (`DockApps.landing` / `landSize`). Long press: "Info de la app" / "Quitar". Kept in `~/.local/state/nx769j-home.json`; `qs ipc call home open N|close|debug|resync`. `HomeFolder.qml` (first single-folder version) is gone. Debug lines `HOME sync ...` are still in `Home.qml`.
- Lessons: a `ListModel` synced row by row keeps delegates (and their `Behavior`s); the duplicated-icon bug was a re-entered sync, now guarded and trimmed. **Install several QML files at once** (hidden temp names, then `mv`): one by one, a reload in the middle left the `DockApps` singleton "not defined" in every later reload. A file replaced by `mv` may not reload: `touch` it.
- **`apps/contactos/`** (new): Rust + QML with cxx-qt 0.8, built on the laptop (`cargo build --release`), binary `~/.local/bin/nx769j-contactos` (app id `nx769j-contactos`), own icon. Reads and writes evolution-data-server's `system-address-book` over D-Bus (the book GNOME Contacts, Calls and Chatty use); a save rewrites only the fields it edits and keeps the rest of the vCard. `--selftest` created, changed and deleted a test contact in the real book: OK, still 200 contacts. Backup of the book before any write: `~/.local/share/evolution/addressbook/system/contacts.db.bak-2026-12-20-contactos`.
- It replaces GNOME Contacts: the home folder now holds `nx769j-contactos` (`nx769j-home.json`, backup `.bak-2026-12-20-contactos`; also the default in `Home.qml`), and GNOME Contacts is hidden from the drawer (`~/.local/share/applications/org.gnome.Contacts.desktop` with `NoDisplay=true`).
- **Contact photos** (same night): tap the avatar in the form -> `PhotoPicker.qml` (Imágenes, Cámara = `~/Videos/Cámara`, Descargas, Inicio; folders and thumbnails) -> `PhotoCrop.qml` (drag, pinch, double tap) -> saved cropped to 480 px JPEG (`src/photo.rs`, crate `image`, camera rotation applied). `--selftest` now saves a photo too: OK. Screens checked off screen in a headless cage (`--test-*` options); with a real finger, not yet.
- Quickshell's PATH has no `~/.local/bin`: a `.desktop` for a program there needs the full path in `Exec=` (Contactos did not open from its icon until then).
- Not checked: the app with the real contacts on screen (the screen was off; seen only with the sample data), the buttons that open Calls / Chatty / mail.

### 2026-12-17 (12:15): videos from yazi with mpv and finger gestures (on the phone)

- `~/.config/yazi/yazi.toml`: audio and video open with mpv in its own window (yazi's default is `xdg-open`). `~/.config/mpv/`: `mpv.conf` and `scripts/tactil.lua`: tap the centre = pause, double tap a side = 10 s, drag sideways = seek, tap a side = progress.
- mpv's own controls are off (`osc=no`): with touch they sometimes hit-test at the previous tap's position, so buttons fail.
- Checked with a trial copy of mpv 0.42.0-3 (gestures sent over its IPC; GPU output, no dropped frames while visible). Not checked: a real finger. mpv installed on the phone on 2026-12-18; the script loads without errors.

### 2026-12-17 (12:00): screen recording from the quick settings, with zoom (on the phone)

- **"Grabar" button** (`QuickPanel.qml`): a finger draws the area (a tap: whole screen) and the recording starts; the button again stops it. New: `Recorder.qml`, `RecordArea.qml`, `scripts/nx769j-record`; red dot in `BarIcons.qml`; `InCall.qml` ignores the recorder's audio stream (`nx769j_record`), which counted as a call. Files: `~/Videos/Grabación de pantalla`, H.264 60 fps + the phone's sound, no microphone.
- **wf-recorder** 0.6.0-3, from Arch's `extra` (`pacman -S wf-recorder`); the script falls back to a copy in `~/.local/bin`.
- **Zoom while recording** (`PhoneTouch.cpp`, mode LENS): pinch / drag with two fingers; Hyprland's cursor zoom with a pinned anchor, so it is in the capture; touches are mapped. `hyprctl reclens on|off|state|set Z X Y`, and `hyprctl touchtest down|move|up ID X Y` for gestures without fingers. Needs `cursor.zoom_detached_camera = false` (`nx769j.lua`).
- Also in the plugin patch, from 2026-12-16 and not logged then: `isTouchGame` (Infinite Fusion, `Game-arm64`): no two-finger gestures nor long press there, only three fingers put down together; `Gestures.qml` drops the side strips while it is fullscreen.
- Locking the phone ends the recording (the PIN must not be in it). Rotation is locked meanwhile.
- Checked with simulated fingers (button, area, pinch, drag, stop) and in the videos; not with real ones, nor in landscape.
- Backups `*.bak-2026-12-17-rec`, plugin and `nx769j.lua` `*.bak-2026-12-17-lens`.

### 2026-12-17 (10:45): lower keys, flick characters as exponents, keyboard off the bottom edge (on the phone)

- **wvkbd** (`drw.c`, `drw.h`, `keyboard.c`, `keyboard.h`, `main.c`, `layout.mobintl.h`; patch regenerated), user request. The drag-down character is drawn raised beside the letter (e³, `drw_draw_text_sup`), not above it. Letter rows 88 -> 71 px. `KBD_BOTTOM_PAD` 40 (portrait only): empty board under the bottom row; a touch there counts for the key above it.
- Start it with `-H 370` (was 400): `hyprland.lua`, and `AppDrawer.qml` `keyboardHeight`. To raise the keys more: add the same px to `KBD_BOTTOM_PAD`, `-H` and `keyboardHeight`.
- Checked off screen, both themes, small and capital letters, touches down to the last pixel. Not checked: a real finger, landscape. Backups `*.bak-2026-12-17-sup`.

### 2026-12-17 (10:35): blurry keyboard the first time after a boot, fixed (on the phone)

- **wvkbd** `main.c` (patch regenerated): the first picture was drawn at scale 1 and stretched by Hyprland, because a surface is only told its scale (2) once it is on screen, and that event was just stored for the next `show()`. Now the first guess comes from `wl_output.scale` (bound at start), and `update_scale()` draws the board again if a later scale event differs.
- Checked with `WAYLAND_DEBUG=client` on a second instance (own `XDG_RUNTIME_DIR`, full path in `WAYLAND_DISPLAY`): first buffer 538x400 before, scale 2 from the first picture now. Not checked: a real boot. Installed in `~/.local/bin`; the running keyboard was not restarted.
- Backups: `~/src/wvkbd/main.c.bak-2026-12-17-scale`, `~/.local/bin/wvkbd-mobintl.bak-2026-12-17-scale`.

### 2026-12-17: modem calls: audio and incoming call screen (from the laptop; installed)

- **Call audio**: `/lib/firmware/qcom/sm8650/SM8650-NX769J-voice.bin` (not in the repo, factory calibration; recipe in `audio/voice/`), UCM `VoiceCall.conf` + `SM8650-NX769J.conf`. The kernel reads the profile at every call start: no reboot to change it, only the first time (PCM 13 and the "Voice Call" controls appear at probe).
- The first profile let the other side be heard but sent nothing; the installed one keeps module 0x4199 in the microphone chain. The user reports calls working with it. A TX graph the ADSP rejects shows as `voice command N TX OPEN failed: -121`.
- callaudiod switches the card profile at call start and end. Only AMIC4 works on this unit: keep it in any call or recording path.
- **`rust/nx769j-call-bridge`** (new, user unit, enabled): GNOME Calls sends no notification for incoming calls, so the shell never knew. Follows ModemManager, sends `category=call.incoming`, accepts with `mmcli`, holds a sleep / idle inhibitor while a call exists.
- Missing: echo cancellation / noise suppression (Fluence module served to the ADSP: needs `memory-region` + `qcom,vmids` in the ADSP fastrpc node and `adsprpcd audiopd`), speaker button, contact name on the call screen, hanging up from the lock screen.

### 2026-12-16: silence switch, notices and updates in the island, sensor packages (from the laptop; **nothing installed yet**)

- **Island**: new third page, "Avisos" (`NotifPage.qml`): the notifications kept, with × and "Borrar todo", and on top the packages to update (`UpdatesCard.qml`), unfolded with old -> new version and a note on the risky ones (modemmanager, quickshell, qt6, hyprland). Wallpapers are now page 3+. "Actualizar" opens `pacman -Syu` in kitty. `qs ipc call island notices`, `qs ipc call updates check|count|open`.
- A page with a list that scrolls sets `scrolls`: the card's DragHandlers then may not take the finger from it (`dragGrab`). Such a page closes from the dots or the dimmed screen. **In QML IPC a function cannot be called `show`**: `qs ipc call X show` lists the target instead.
- `nx769j-updates check` uses its own database copy in `~/.cache`: never `pacman -Sy` alone (partial upgrades).
- **Side switch = silence**: `nx769j-switch` (Rust), `Silence.qml`, udev rule 94.
- **Sensors**: the published `hexagonrpcd-registry-write.patch` lacked `hexagonfs_writable.c` and did not build; complete now (same files as on the phone). Arch's extra has libssc 0.4.4 and iio-sensor-proxy 3.9 built with it, so only hexagonrpc needs a PKGBUILD. Change over: `sudo sh ~/sensores/a.sh` on the phone, then reboot.
- **Kernel**: patch 0032 (drop `regulator_ignore_unused`) would turn nothing off: by reading the code, the 19 rails without a user report an unknown state, which `regulator_late_cleanup` takes as off. Suspect now: our DTS forces PWM on 9 supplies (7 SMPS + 2 BOB), also asleep.
- `nx769j-ipa-awake.service` and `90-nx769j-hung-task.conf`: workaround for the IPA suspend hang (see `rootfs/README.md`).
- Checked off screen (headless sway, mouse): both themes, landscape, scroll, dismiss. Not checked: the phone, a finger.
- `~/.local/bin` scripts and shell go in with `instalar-isla.sh` on the laptop (backups `*.bak-isla`).

### 2026-12-15 (18:56): song playing in the island, with a small player (from the laptop)

- `Media.qml` (new singleton): Lemon's MPRIS player (bus name `org.mpris.MediaPlayer2.sonora`, identity "Lemon"), and `shown`: while it plays and 60 s after a pause. Other players (browsers) are left out on purpose.
- `Island.qml`: closed, it shows the cover and title of that song; a tap then opens `MiniPlayer.qml` (new: previous / play / next, progress to drag) instead of the card; a pull down still opens the card. `expanded` now means card or small player, `cardOpen` only the card. `CoverArt.qml` (new): the rounded cover. Without a song the island is as before.
- `shell.qml`: `qs ipc call island player`.
- Icons of 32 px need `renderType: Text.NativeRendering`: the default renderer leaves holes in filled Material Symbols.
- Checked on the phone with `hyprctl taptest`: open, seek, play, tap outside. Not checked: the neo theme, landscape. Backups `{Island,shell}.qml.bak-2026-12-15-media`.

### 2026-12-15 (16:10): keyboard in Telegram only on its text field; paste menu in Firefox (on the phone)

- **Telegram Desktop** (`~/tg-stock-test`, started by `~/.local/bin/telegram-phone`) always has a text field in use ("Buscar" on opening, the message field in a chat), so any tap in its window showed the keyboard (wvkbd `--auto` + SIGRTMIN+1 from `PhoneTouch.cpp`). Now, for `org.telegram.desktop` only, the plugin sends the signal only if the tap is on the field (`tapOnTelegramField`: caret reported by text-input-v3; the comment there explains which carets are made up or out of date; the message field = bottom strip of the window). Coming to Telegram with the keyboard up from another app hides it (SIGUSR1 on `window.active`).
- **Firefox (Droidloom)**: Android 17 leaves the floating Copy / Paste menu to a SystemUI service that Droidloom's image does not have (logcat: `SysUiSelectionToolbarRenderService ... not found`), so a long press on a focused field showed the handles and no menu. The flag (`permissions/android.permission.flags.system_selection_toolbar_enabled`) cannot be changed from the adb shell. `SelectionMenu.qml`: in Firefox and `com.android.*`, a long press with a text field in use (`hyprctl textfield`) shows Cortar / Copiar / Pegar / Seleccionar todo (Ctrl+X / C / V / A). Droidloom ignores the modifiers of `send_shortcut` (a plain "v" arrives): `key()` presses Control_L itself with `hl.dsp.send_key_state`. The address bar without focus still shows Firefox's own Copiar / Pegar.
- New in the plugin: `hyprctl textfield` (`none`, `active [x,y wxh]`), `hyprctl taptest X Y [ms]` (a tap without a finger, no root; refuses while locked; a real finger at the same time mixes with it).
- Checked with `taptest`: Telegram (coming from kitty with the keyboard up, "Buscar", empty strip, chat background, message field empty and with text, emoji) and Firefox (long press on the focused address bar, Pegar). Once, just after a plugin reload, a simulated tap on Pegar did nothing; not seen again. Not checked: Cortar / Copiar / Seleccionar todo, fields inside web pages, Telegram's dialogs. Backups `PhoneTouch.cpp.bak-2026-12-15-field`, `SelectionMenu.qml.bak-2026-12-15-firefox`.

### 2026-12-15 (evening): neo back to cyan, white and black (on the phone)

- The user asked for the earlier palette again: `#00ffff`, white, black, some `#00ffb7`, magenta details. The colour names of the darkvoid version (next entry) are gone; those of the entry "the neo theme in cyan, white and black" are valid again: `cyan`, `mint`, `magenta`, `magentaText`, `white`, `ink` (black).
- Everywhere: shell, kitty `neo.conf`, Hyprland borders (black), wvkbd (patch regenerated, installed, restarted), lock screen `CSS_NEO` (built, **not installed**: `sudo sh ~/bloqueo.sh`). Kept from later: `gaps_in` 10 / 7, the login screen's check for greetd.
- The shell loaded without errors and the lock screen was seen with `--preview`; the rest not seen (the phone was locked). The dark version is kept in `*.bak-2026-12-15-oscuro`, `~/.config/quickshell-bak-2026-12-15-oscuro/`.

### 2026-12-15 (13:05): neo goes dark, with darkvoid's colours (on the phone)

- The cyan and white neo was too pastel for the user: same square shapes, now the palette of the Neovim theme darkvoid. `Theme.qml` names: `base` #1c1c1c, `card` #303030, `press` #404040, `ink` #585858 (lines), `shadow` black, `text` #e1e1e1, `textDim` #a1a1a1, `glow` #1bfd9c (what is on, **dark text over it**), `teal` #66b2b2 (VPN), `lime` #bdfe58 (errors, armed). `cyan`, `mint`, `magenta`, `white` are gone. darkvoid's light reds are not used (no reds, no pinks).
- Also: kitty `neo.conf` (its red is magenta), Hyprland borders (active green, inactive grey), wvkbd (patch regenerated, installed, restarted), lock screen `CSS_NEO` (built, **not installed**: `sudo sh ~/bloqueo.sh`).
- Default `gaps_in` (user's choice): 10 in neo, 7 in negro (`nx769j.lua`; Hyprland puts it on each side, so twice that between two windows).
- Checked with screenshots: bar, quick settings, theme page, drawer, island, keyboard, first lock screen (not its keypad). Backups `*.bak-2026-12-15-darkvoid`, `~/.config/quickshell-bak-2026-12-15-darkvoid/`.

### 2026-12-15 (12:50): a login screen over the open session, fixed (on the phone)

- A three-line `sudo install ... nx769j-greeter` given to the user lost its `\\` when pasted: zsh ran `nx769j-greeter` itself, twice. Without arguments it is the login screen; outside greetd it covered Hyprland and could not log in, so the user rebooted.
- `nx769j-greeter` now exits with a message when it has neither `--lock`, `--preview` nor `GREETD_SOCK`. **Give the user one short line for sudo** (the terminal is 61 columns wide), e.g. a script.
- The word suggestions seen over "Contraseña de ..." were not a leak: that was this login screen (it has its own keyboard), with wvkbd forced open by a test.

### 2026-12-15 (later): the neo theme in cyan, white and black (on the phone)

- The user changed neo's palette: `#00ffff`, white and black, some `#00ffb7` (actions, presses, VPN), small magenta details (armed, errors, wallpaper in use, selection handles). **No pinks, no light reds.** Named colours in `Theme.qml`: `cyan`, `mint`, `magenta`, `magentaText`, `white`.
- Same palette in `NeoPattern.qml`, `ThemeChoice.qml`, kitty (`neo.conf`), wvkbd (white board and keys, cyan buttons, mint presses; patch regenerated) and the lock screen (`CSS_NEO`, the clock's ghosts).
- wvkbd: new signal SIGRTMIN+2, sent by `scripts/nx769j-theme`: a keyboard on screen changes theme at once (an older wvkbd without it would be killed by the signal). Installed in `~/.local/bin` and restarted. nx769j-greeter is built, **not installed** (sudo).
- Checked with screenshots: status bar, quick settings, theme page, drawer, island, keyboard (switching both ways while shown). Backups `*.bak-2026-12-15-cian`, `~/.config/quickshell-bak-2026-12-15-cian/`.

### 2026-12-15: themes, and a neobrutalist one in red and white (on the phone)

- New page **Tema** (first) in the Hyprland menu of the quick settings: "negro" (as before) or "neo" (square corners, 3 px black lines, hard shadows; palette red / white, user's choice). Kept in `~/.local/state/nx769j-theme`. By IPC: `qs ipc call theme set negro|neo`, `theme get`; also new `panel page N`, `island page N`.
- Shell: `Theme.qml` holds both looks: `Theme.neo`, `pick(black, brutal)`, `r(radius)`, `line(width)`, `edge(colour)`. **New UI must use these and the `qs*` colours, not fixed colours / radii.** New files: `HardShadow.qml` (child of a Rectangle; beside it if it clips), `NeoPattern.qml` (neo's wallpaper when no picture is chosen), `ThemeChoice.qml`, `scripts/nx769j-theme` (reloads Hyprland, kitty colours).
- The wallpaper (`nx769j-wallpaper`, `nx769j-wallpaper-neo`) and the window looks (gaps, border, decoration: lines `neo.*` in `nx769j-hypr.conf`) are kept apart for each theme. In neo, tapping the wallpaper in use goes back to the pattern.
- `nx769j.lua`: neo = rounding 0, border 4 black, sharp shadow 6,6, gaps 10 / 7. Lua 5.5: a `for` variable cannot be assigned.
- kitty: `kitty.conf` includes `nx769j-theme.conf` last (written by the script from `neo.conf`); the background stays black in neo, for programs made for dark terminals.
- **wvkbd** (patch regenerated): reads the theme each time it is shown (`read_theme`, `drw_neo`). Built and in `~/.local/bin`; used from its next start.
- **nx769j-greeter**: `CSS_NEO` for the lock screen, hand-drawn clock / icons / logo black in neo. Built on the phone and seen with `--preview` (not its keypad); **not installed**: needs sudo.
- A type name that failed to load once stays "not a type" in the running qs, even after the file exists: copy new `.qml` files before the ones that use them.
- Checked with screenshots, both themes. Backups: `~/.config/quickshell-bak-2026-12-15-theme/`, `*.bak-2026-12-15-theme` (nx769j.lua, kitty.conf, wvkbd sources and binary).

### 2026-12-15: iOS-style app icons (rounded squares) (on the phone)

- `AppIcon.qml` (new): the icon as a rounded square, radius 22.4 % of the side (iOS curve), hairline border. Droidloom icons (`droidloom-*`, already square) fill the tile and are cropped with `MultiEffect` mask; Linux glyph icons (transparent) sit at 74 % on a light gradient tile. Used by `AppDrawer.qml` (52 px), `Dock.qml` (60 px) and `DockDragLayer.qml`, which keep their scale / opacity animations.
- Hot reload failed ("AppIcon is not a type": new file); restarting qs fixed it. Checked with grim (drawer + dock). Backups `*.bak-2026-12-15-squircle`. `Notifs.qml` icons not changed.

### 2026-12-14 (night): fingerprint enroll progress; **does not work yet** (from the laptop)

- `fingerprint/`: `gfctl` keeps the `enrollImage` struct across presses, waits for the contact to settle, sends `enrollEnd` per press, shows "Quedan N" + hints on screen (`/run/gf-status`, `fp-circle/shell.qml`), disc at (625,1915) (`GF_DISC_R` sets its radius). `fp-test.sh` holds an idle inhibitor.
- Result: the enroll reaches 20 of 21 templates and stalls at "1 remaining" (the TA counts no more presses: `increase_rate=0, overlay=100`), so `saveTemplates` returns 1049 and nothing is saved. Not tried yet: auth, daemon, lock screen. Notes and leads: `fingerprint/README.md` (last section).
- Kernel side already flashed earlier the same day: panel `fp_hbm` sysfs (patch 0002).

### 2026-12-14: fingerprint work moved into the repo (`fingerprint/`) (on the phone, for the laptop)

- So it can be worked on from the laptop: `fingerprint/` holds the tools (`gfctl.c`, `fpload.c`, `fp-test.sh`, `squash.py`, `vtables.py`, `cmds.py`, `annot.py`, `fn.sh`, extract scripts, `fp-circle/shell.qml`), `NOTES.md`, `re/{cmds,errors}.txt` and `patches/minkipc-gpfs-legacy-gp-cmds.patch` (qtee_supplicant gpfs: the TA uses the legacy gp cmds 0..3 with absolute paths). **`fingerprint/README.md` = status, build commands and next steps: read it first.**
- Not in the repo (proprietary / this sensor's calibration): `~/fp-re/{vendor,odm,firmware_mnt,persist}`, `goodixfp.mbn`, `re/*.dis`, `src/` clones, `prefix/`. Running anything needs the phone (QTEE, the sensor); the laptop can edit code and build the kernel.
- On the phone `~/fp-re/tools`, `~/fp-re/NOTES.md`, `~/fp-re/re/{cmds,errors}.txt` are symlinks into the repo; binaries `gfctl` / `fpload` are built there and git-ignored.

### 2026-12-13 (evening): panel HBM for the fingerprint sensor; kernel patch 0002 changed (on the phone, for the laptop)

- Context: native fingerprint unlock work: tools and notes in `fingerprint/` (see its README for status); proprietary extracts stay in `~/fp-re` on the phone. The Goodix optical under-display sensor needs the screen bright over it to capture ridges. Images came out at quality ~12-34 (good is 60-90) and the TA's anti-peeping kept rejecting them: not enough light. `build.prop` says `ro.vendor.feature.zte_fingerprint_global_hbm=true` — Android lights the whole panel with **global HBM** for the scan.
- Our `panel-raydium-rm692h0.c` capped brightness at `RM692H0_MAX_BRIGHTNESS 0xdbb`, the normal maximum; the panel's DCS 0x51 goes to **0xfff, which is the HBM level** (the comment already said so). We left that headroom out.
- **`kernel/patches/0002-drm-panel-Add-Raydium-RM692H0-DSC-panel.patch` edited** (not a new patch; `+1,632` hunk is now `+1,676`, 44 lines added): a write-only sysfs attribute **`fp_hbm`** on the DSI device. `echo 1 > /sys/class/backlight/ae94000.dsi.0/device/fp_hbm` sends DCS 0x51 = `RM692H0_HBM_BRIGHTNESS` (0xfff, new define) → global HBM; `echo 0` restores the backlight device's current level via `rm692h0_bl_update_status`. The normal backlight max stays 0xdbb, so the UI never sits at HBM. Verified the patch applies clean (`git apply` of the new-file hunk in a temp repo) and the generated code is coherent; **not built or booted yet**.
- **To build and flash** (on the laptop): the edit is inside patch 0002, so a fresh `git am $REPO/kernel/patches/*.patch` onto linux-perpetua picks it up with no special handling — build as in `docs/INSTALL.md` §7–8 and flash the new `Image` to `boot_b` (like patches 0031/0032; this is a kernel-only change, `init_boot_b` is untouched). Nothing else in the series changed.
- After building and flashing: the node must appear; `echo 1`/`0` should visibly brighten/restore the panel. In `~/fp-re`, `gfctl` now drives `fp_hbm` during a scan (falls back to normal max brightness when the node is absent), so re-run `sudo ~/fp-re/tools/fp-test.sh enroll` and check whether image quality rises above the anti-peeping threshold (`img_quality` in `~/fp-re/gfctl.log`, was ~12-34, needs > 21).
- If HBM alone is not enough, next is a precisely-sized lit region and/or passing a realistic ambient-light value to the capture; the sensor circle overlay is `~/fp-re/tools/fp-circle/shell.qml`.

### 2026-12-13 (13:45): no bottom edge gesture on a fullscreen app (on the phone)

- The swipe up for the overview was not recognised on a fullscreen app. User's choice: drop the bottom edge there for now. `Gestures.qml`: `bottomZone` height 0 while `Theme.appFullscreen` (the whole edge, corners included, goes to the app). Two fingers sideways (PhoneTouch, `focusColumn`) still walk the apps and keep them fullscreen.

### 2026-12-13 (13:30): switching apps from a fullscreen app (on the phone)

- Hyprland does not move the focus off a fullscreen / maximized window, so two fingers left / right and the bottom edge scrub did nothing on a fullscreen app.
- Plugin (`PhoneTouch.cpp`, patch regenerated): `focusColumn(right)` takes the window out of fullscreen, moves the focus and gives the new window the same modes (so the app you land on is fullscreen too). Used by the two finger column swipe and by a new `hyprctl focuscolumn left|right`.
- `Gestures.qml`: the bottom edge scrub calls `hyprctl focuscolumn` instead of `hl.dsp.focus({ direction })`.
- Tested with `hyprctl focuscolumn` on two kitty windows (fullscreen moved over). Not yet tested by touch. Overview from a fullscreen app opens when dispatched; whether the bottom swipe reaches it there is still to check. Backups `*.bak-2026-12-13-fsfocus`.

### 2026-12-13 (13:10): status bar icon order; Tailscale hidden while down (on the phone)

- `BarIcons.qml`: order is now Tailscale, Bluetooth, mobile network, wifi, battery (mobile network was after wifi). Tailscale's dots only show while up or connecting (no dimmed icon while down).
- Live, reloaded without errors. Backup `~/.config/quickshell/BarIcons.qml.bak-2026-12-13-order`.

### 2026-12-13 (11:15): Tailscale in the status bar; data off shows only the bars (on the phone)

- `BarIcons.qml`: Tailscale's nine dots (`TailscaleIcon`, now with `dot` / `gap` sizes: 4.5 / 2 in the bar) left of Bluetooth when Tailscale is installed; full while up (plays its animation while connecting), opacity 0.4 while down. Mobile data switch off: the cell icon shows only the bars at 0.4, no generation label (5G) and no R.
- `Status.qml`: `tailscale status` every 10 s and at start (it was only checked when the quick settings opened), so a `tailscale up / down` from a terminal shows too.
- Live; checked with a screenshot (Tailscale up, data off). Backups `~/.config/quickshell/{Status,BarIcons,TailscaleIcon}.qml.bak-2026-12-13-tsbar`.

### 2026-12-13 (11:00): app drawer and quick settings over fullscreen apps (on the phone)

- `AppDrawer.qml`: the pull zone no longer hides with an app fullscreen (`visible: !Theme.appFullscreen` removed, user request): pull down left of the island, bar shown or hidden.
- `AppDrawer.qml` / `QuickPanel.qml`: with the status bar hidden, the top-edge strip is `Theme.edgePull` (22 px, was 10): too thin to catch a finger over a fullscreen app. Live; backups `~/.config/quickshell/{AppDrawer,QuickPanel,Theme}.qml.bak-2026-12-13-fspull`.
- `Status.qml`: a window closed (Hyprland `closewindow`) while the bar is hidden brings the status bar and the island back (`barHidden = false`, the same animation as two fingers down), so the next app opens below them. Any window closing does it, not only the last one. Tested: `qs ipc call gestures up`, open + close a kitty, the status bar layer is back. Backup `Status.qml.bak-2026-12-13-closebar`.

### 2026-12-13 (10:45): the SoC sleeps now, still ~185 mA; kernel patch 0032 to build (on the phone, for the laptop)

- **0031 works.** Flashed, booted 02:36. dmesg: both interconnects "Timed out. Forcing sync_state()", nothing pending. `qcom_stats` at 09:09: `cxsd` 42365 / `ddr` 42366 entries, CX collapsed ~3.4 h of 6.5 h uptime (≈ all suspended time); DDR mostly 547 MHz, 4224 MHz ~15 % of active time. `aosd` still 0.
- **But the drain barely moved.** Overnight ~225 mA (Tailscale up, 80 suspends/h, asleep ~55 %). With `tailscale down` (09:11-10:29): 16 suspends/h, asleep 92 %, still ~190 mA, and **~185 mA through single sleeps of 5-14 min**. Fan 0 rpm, RGB LEDs off. So something outside the SoC draws ~1.5 W while suspended. Per-sleep mA from `/var/log/nx769j-sleep.log` is noise for short sleeps (charge counter in 2 mAh steps): use sleeps > 300 s.
- **To build and flash:** `kernel/patches/0032-...Turn-off-unused-r.patch` drops `regulator_ignore_unused` from `bootargs` (its context is 0031's result). Not built or booted. After boot check: display, touch, USB, Wi-Fi, sound, modem, fan, LEDs, cameras; dmesg `regulator` "disabling" lines (which rails went off); then ~1 h screen off and mA over long sleeps. If something breaks, drop 0032 and note which rail it needed (give it a consumer or `regulator-always-on`).
- Next after 0032: `pd_ignore_unused`, then `clk_ignore_unused`, one at a time. WoWLAN only for Telegram still worth doing (fewer wakes).

### 2026-12-12 (19:45): the SoC never sleeps; kernel patch 0031 to build (on the phone, for the laptop)

- **Measured.** Screen off, data off: ~230 mA while suspended, ~5 %/h. `qcom_stats` since boot: `cxsd`, `aosd`, `ddr` counts all **0** (no CX collapse, no AOSS sleep, ever) and DDR at 4224 MHz ~100 % of the time. dmesg: `qnoc-sm8650 interconnect-1` and `1700000.interconnect`: `sync_state() pending due to 1dfa000.crypto` (no driver: `CONFIG_CRYPTO_DEV_QCE` not built); `gcc-sm8650` and `sm8650-gpucc`: pending due to `3d6a000.gmu`. So the interconnects keep every path at max bandwidth for ever.
- **To build and flash:** `kernel/patches/0031-...Time-out-pending-.patch` adds `fw_devlink.sync_state=timeout` to `bootargs` (sync_state runs after the deferred probe timeout). Checked only that the series applies to the DTS. After boot check: dmesg `sync_state`, `cxsd` / `ddr` counts in `/sys/kernel/debug/qcom_stats` growing while suspended, mA in `/var/log/nx769j-sleep.log`. If the display glitches (a consumer without its own bandwidth vote), drop 0031.
- Next, one at a time: drop `clk_ignore_unused`, `pd_ignore_unused`, `regulator_ignore_unused` (patch 0009).
- Also found: WoWLAN wakes on any TCP packet, so Tailscale (DERP / control keepalives) woke the phone 84 times/h (17/h with `tailscale down`); the drain did not change, so it is secondary. Fix later: WoWLAN patterns only for Telegram's addresses.
- `rootfs/shell/BarIcons.qml` + `Status.qml`: the cell indicator (tech, bars, R) is dimmed while the mobile data switch is off; the switch file is watched. Live.

### 2026-12-12 (12:00): avoid Free in France; less awake time; accelerometer off with the screen (on the phone)

- **Modem.** Modes: all again (`NETWORK_MODES=` is now the default): 5G / LTE first for data, 3G / 2G for calls (no VoLTE). Free (20815) took the SIM, rejected data (cause 7 / 9) and the modem kept searching: 51 rejects and 414 registration changes in 4 h, which also kept waking the phone. `nx769j-mobile-data`: on an operator in `AVOID_OPERATORS` it runs `mmcli --3gpp-register-in-operator` with the first of `PREFER_OPERATORS` (Orange, SFR, Bouygues) of the same country that accepts; the connection then names the operator (`operator-id=`), because a plain `--simple-connect` registers again in automatic mode (that is why the manual registration never held). It does not connect on an avoided operator. Back to automatic after `NOSERVICE_AUTO` s without service (another country). Failed connects back off 30 s -> 10 min. Checked by hand: manual registration in 20801 holds, and connect with `operator-id` stays in manual on LTE + 5G. Script logic checked with a fake `mmcli`; the service itself is not installed yet (needs sudo).
- Careful: a second bearer left by a manual `--simple-connect` makes the script read `bearers.value[1]` (the dead one): delete it (`mmcli -m any --delete-bearer=N`).
- **Awake time.** Asleep only ~40 % of the time: woken every 8-30 s (RTC wake source 382 events / 195 suspends; the Free loop), then 35 s awake each. `nx769j.lua`: `GRACE=15 nx769j-autosleep` (was 30). `hypridle.conf`: suspend at 70 s (was 90; screen off at 65). Both live. Not checked yet: a Telegram call while asleep with 15 s.
- **Accelerometer.** `iio-sensor-proxy` was the second process by CPU time (1:11 in 4 h) and kept polling with the screen off. `nx769j-rotate` stops `monitor-sensor` on SIGUSR2 while the screen is off and starts it again when on; `nx769j-screen` sends SIGUSR2 after off / on. Checked live with the new binary (sensor stops / starts); then put back the installed one: the old `nx769j-rotate` dies on SIGUSR2, so install both together and restart it.
- Left as is: Droidloom (keeps Telegram connected; `system_server` 12 s CPU in 4 h). qs and Hyprland are low.

### 2026-12-11 (10:30): pacman -Syu (Hyprland 0.57.2-4); notification bridge's boot cycle fixed (from the laptop)

- `pacman -Syu`: Hyprland 0.57.2-3 -> -4 (same commit, same plugin ABI string), hyprutils 0.14.5, Neovim 0.13, Droidloom 0.1.0-64. scrolloverview loads without rebuilding; our ModemManager and Quickshell builds stay. Checked after a reboot.
- `nx769j-notif-bridge.service`: `After=graphical-session.target droidloom.service` (was only `droidloom.service`). `droidloom.service` starts after the target and the target waited for the bridge: systemd broke the cycle by dropping one of the two, Droidloom on one boot, the bridge on the next (no Telegram notices or call card). Checked: the target no longer waits for the bridge, which runs. Not checked: a reboot with the fix. Backup `*.bak-2026-12-11`.
- The internal microphone was muted in PipeWire, also after the reboot; unmuted with `wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 0`. Who muted it: unknown.

### 2026-12-11 (01:35): Hyprland menu: border colours, also for inactive windows (on the phone)

- `HyprMenu.qml`, `HyprSettings.qml`, `BorderSwatch.qml` (new), user request: the border page has a row for the active window and one for the inactive ones: Hyprland's default, `#00ffb7`, `#ffffff`, `#000000`, one's own in hex (`#`) and no border. No border = a transparent colour, so each row has its own; thickness 0 is still the slider.
- The hex keypad is inside the panel: the quick settings are drawn over the on-screen keyboard. Applied at the sixth digit.
- **A new inline `component` in a file already loaded failed on hot reload** (`Swatch is not a type`; the same file loads in a new process): as a file of its own it loaded.
- Checked off screen (portrait, landscape, fake `hyprctl`); loads live. Not checked: a real finger. Backups `*.bak-2026-12-11-borders`.

### 2026-12-11 (00:30): keyboard: terminal icon on Super, pressed buttons pure white (on the phone)

- **wvkbd** (`layout.mobintl.h`, `keyboard.c`, `drw.c`; patch regenerated), looks only, user request: the Super key shows U+F120 (terminal, `KBD_SUPER_FONT`) instead of the Hyprland logo of the entry below. Pressed buttons are `#FFFFFF` (were `#E4EBF5`) and the shadow under a pressed key is neutral black (was bluish): together they looked like the blue button still showing underneath. Checked off screen. Backups `*.bak-2026-12-11-press`.

### 2026-12-10 (23:15): keyboard: Spanish word suggestions, better aim, Hyprland logo on Super (on the phone)

- **wvkbd**, new `predict.c` / `predict.h` (no Wayland in them, testable alone): completions, corrections (missing accents, neighbouring keys, swaps, b/v, silent h...) and next words, at most 5 ms per key. Three on the typing panel of the top row, likeliest in the middle in bold; a tap writes it plus a space (which `, . ; : ! ? )` and a typed space replace). Nothing is corrected by itself. With no suggestions the panel shows the typing preview as before. Off in password, pin, number, phone, mail and url fields, and for words glued to other things (paths, options).
- Word lists in `~/.local/share/wvkbd/` (copy: `rootfs/wvkbd/words/`): `es.words` (120,000 words with counts: FrequencyWords es 2018, CC BY-SA 4.0, kept only if hunspell es_ES accepts them), `es.next` (followers, from Tatoeba, CC BY 2.0). Built by `words/build_dict.py`. Own words: `user.words` there, one per line, read at start. What is typed is never saved.
- Replacing the typed word: `delete_surrounding_text` + `commit_string` if the app reports its text (GTK); else (kitty) backspace keys and the text 60 ms later, as keys and text reach the app separately.
- Aim: (1) the keyboard ignored touch ids, so the first thumb's movement was taken as the second one's drag; now only the last finger down is followed. (2) Near the edge between two letters, the one that continues a word wins; the middle of a key is always that key. (3) The usual offset of the finger is learned (average only, `~/.local/state/wvkbd-touch`) and taken off. (4) Drag down for the grey character: 40 % of the key and mostly downwards. (5) A cancelled touch (gesture) types nothing. Simulated taps: wrong keys 5.7 % -> 2.5 % (14 px spread).
- Super key: the Hyprland logo (U+F359, CaskaydiaCove Nerd Font), as in the quick settings.
- Checked off screen with a mouse, not with a finger: Hyprland nested in a headless cage (cage needs an `LD_PRELOAD` that makes `wlr_xdg_shell_create` use version 6, and a short `XDG_RUNTIME_DIR`), GTK entry, password entry, kitty; address sanitizer clean. Not checked: a real finger, Firefox, Droidloom. Backups `*.bak-2026-12-10-predict`.

### 2026-12-10 (11:25): mobile data button turns data on and off (on the phone)

- `nx769j-mobile-data`: a switch. `on` / `off` written to `/run/nx769j-mobile-data.ctl` (FIFO, group wheel) acts at once; kept across reboots in `/var/lib/nx769j-mobile-data/switch`. Off only disconnects the bearer: the modem stays registered, for calls. Also configures the interface 1 s after connecting, not 15.
- `Status.qml` (`dataOn`, `setData`), `QuickPanel.qml`: a tap on the button uses it; with the old service it only shows the state, as before. Backups `*.bak-2026-12-10-mobiledata`.
- Checked: the service against a fake `mmcli`; `mmcli --simple-disconnect` for real (stays registered on LTE / 5G). Installed by the user at 11:23; the button turned data off for real (bearer gone in 1 s, still registered, no reconnection). Back on with the button too: connected and routed in 2 s, ping over qmapmux0.0 works. Not checked yet: off across a reboot.

### 2026-12-10 (11:00): Wi-Fi power save test: do not repeat (on the phone)

- `iw dev wlan0 set power_save on` at 10:58; the first suspend after it (11:00:31) never resumed: forced restart. The 263 suspends of the last three boots with it off all resumed. Likely the cause, seen once. A reboot sets it back to off (udev rule 92).

### 2026-12-10 (11:00): battery overnight, measured (on the phone); tests pending

- `/var/log/nx769j-sleep.log`, 02:45-09:00, s2idle: **208 mA asleep, 218 mA awake** (screen mostly off): suspend saves almost nothing, ~4 %/h. About 70 wakes, many after exactly 390 s asleep (source not found), ~144 mAh awake in all.
- From the journal, hours mostly asleep: `deep` ~2.9 %/h (7 h), s2idle ~3.7 %/h (15 h).
- Nothing changed. **To do**, unplugged, ~1 h asleep: mobile data off while on Wi-Fi (the modem stays connected to 5G). Wi-Fi power save was tried: do not repeat, see above.

### 2026-12-10 (10:40): Tailscale panel: devices and exit node (on the phone)

- `TailscalePanel.qml` (new): long press on the Tailscale button (let go without moving). On / off; exit node in use and choosing another; local network access while one is in use (turned on with it: otherwise an exit node cuts the laptop on usb0); this phone as an exit node (`--advertise-exit-node`, needs approval in the admin console); devices with their state, a tap copies the address. IPC: `qs ipc call panel tailscale`.
- `tailscale-setup.sh` was run by the user (it was missing its execute bit): operator set, service enabled. The button's `down` / `up` work without root.
- Checked off screen against a fake `tailscale` with exit nodes; `down` / `up` for real. Not checked: a real exit node (no device of the tailnet offers one yet), offering this phone for real. Backups `*.bak-2026-12-10-tspanel`.

### 2026-12-10 (10:20): Tailscale button: why it did not turn off (on the phone)

- Tailscale is installed and logged in, but `rootfs/tailscale-setup.sh` was never run: no operator, so `tailscale down` / `up` as the user answer "Access denied"; `tailscaled` is not enabled at boot and has no `nx769j.conf` drop-in either. Done later the same day, see above.
- `Status.qml`: `timeout 15 tailscale up` without options (with one, `up` wants every non-default setting repeated); errors go to `qs log`. The dots' animation is unchanged: only while connecting (user request). Backup `*.bak-2026-12-10-tailscale`.

### 2026-12-10 (10:10): Hyprland menu: one back button, below, and neutral colours (on the phone)

- `HyprMenu.qml`: the arrow at the top did not answer: the touch went to the app drawer's window (its pull zone on the bar's left part lies over the quick settings). It is gone; "Hecho" is now a white button with an arrow: page -> menu -> quick settings. **Nothing to tap in the top-left of the quick settings' panels.**
- Neutral greys instead of the green tints and the preview's gradient; white chosen option; mint only for sliders, switches and section titles.
- Checked off screen with simulated taps; loaded live. Backup `*.bak-2026-12-10-white`.

### 2026-12-10 (09:55): quick settings: buttons moved by dragging, Hyprland under the clock, its menu in DMS style (on the phone)

- Order: lock / restart / power off alone in the last row again; the Hyprland button in its own row under the clock (right of the clock in landscape, where a row more did not fit).
- `QuickOrder.qml` (new singleton): the order of the 13 buttons, in `~/.local/state/nx769j-quick.json`; `top` = how many go under the clock. `QuickSlot.qml` (new): a place that loads the button the order puts there. The buttons are Components in `QuickPanel.qml` (`tiles`): **a new button = a Component there and its id in `QuickOrder.defaults`**.
- `QuickTile.qml`: a MouseArea instead of the TapHandler: hold 380 ms and drag = move it (as in the dock). The Wi-Fi / Bluetooth panels now open when the finger is let go without having moved.
- `HyprPanel.qml` is now `HyprMenu.qml`, redrawn after Dank Material Shell's settings (sizes and curves from its source, MIT; none of its code): home page with categories, a page each, grouped rows, Material switches, sliders and joined buttons; mint palette, Roboto.
- `Gestures.qml`: the back gesture goes page -> menu -> quick settings (`panel.back()`); the same for the Wi-Fi and Bluetooth panels.
- Gotcha: a hot reload fails with "X is not a type" when an existing file gains a new `component X:` (Qt keeps the old file's types), although a fresh `qs` loads it. Rename the file, or restart qs.
- Checked off screen (cage, the shell's copy in a FloatingWindow, touch events from QtTest): drags across rows and in stage 1, drop outside, pull from a button, taps, sliders, scroll, reset, back, landscape. Live: loads, both screens captured. Not checked: a real finger. Backups `*.bak-2026-12-10-dank`.

### 2026-12-10 (09:35): quick settings: Hyprland button with an options menu; logo out of the bar (on the phone)

- `StatusBar.qml`, `QuickPanel.qml`: the Hyprland logo right of the clock is gone (user request).
- `QuickPanel.qml`: new button with that logo, first of the last row (stage 2, before lock / restart / power off). A tap grows it into `HyprPanel.qml` (new; same card as Wi-Fi / Bluetooth): preview, layout, column width, gaps, corners, border, animations, shadow, blur, opacity, overview, 60 / 90 / 120 Hz, external keyboard and mouse. IPC: `qs ipc call panel hyprland`.
- `HyprSettings.qml` (new singleton): reads with `hyprctl getoption`, applies live with `hyprctl eval 'hl.config(...)'` and keeps only what was changed in `~/.local/state/nx769j-hypr.conf` (`option.with.dots = Lua value`). **`nx769j.lua` applies that file last, so it wins over values edited in the config**; "Restablecer" empties it.
- Checked: the panel off screen (copy of the shell in a headless cage): drawing, live changes, saving, reset; the Lua loader on the real Hyprland with bad lines in the file. The user opened it and changed the border colour with a finger. Not checked: sliders with a finger inside the scrolling list, the other layouts with the touch gestures, landscape. Backups `*.bak-2026-12-10-hyprpanel`.

### 2026-12-10 (09:10): status bar: Hyprland's logo right of the clock (on the phone)

- `StatusBar.qml`: `BarGlyph` U+F359 (nf-linux-hyprland, from the bar's own Nerd Font), 6 px after the clock. `QuickPanel.qml`: the same glyph in the same place over the blur, fading out with the bar's icons.
- Checked: screenshot of the bar, qs reloaded clean. Not checked: the fade while pulling the quick settings. Backups `*.bak-2026-12-10-hyprlogo`.

### 2026-12-10: swipe up also from the dock; no dead zone in the bottom gesture (on the phone)

- Symptom (user): overview and walking the windows often failed since the dock grew. The dock does not cover the gesture strip (y 1222-1240); the log showed two other causes.
- `Gestures.qml`: a swipe up that drifted 40-80 px sideways became a scrub with no step made, so letting go did nothing (4 of 6 real swipes). Now only a scrub that made a step (`walked`) skips the overview. The swipe's logic is in `bottomZone.begin / follow / finish`; `swipeBegin / swipeMove / swipeEnd / swipeCancel` are for the dock.
- `Dock.qml`: a swipe up that starts on the dock (12 px up, `swipeStart`) is handed to `Gestures.qml` (new property `gestures`, set in `shell.qml`): overview or scrub, never opens the app; no new-workspace corner there. A moving finger no longer picks an icon up (the hold needs a still finger). The home dock's input area now reaches the bottom bar, so the 14 px gap under the plate swipes too.
- Checked: the real code extracted into an offscreen `qmltestrunner` test with a simulated mouse (tap, hold, drag out, straight / slanted / slow swipe, scrub both ways, gap); qs restarted clean. Not checked: a real finger. Backups `*.bak-2026-12-10-dockswipe`.

### 2026-12-10 (02:50): lock screen: translucent PIN keys (from the laptop)

- `rust/nx769j-greeter/src/main.rs`: in lock mode (class `lock` on the layers) the PIN pad's keys are white at 55 %, so the blurred wallpaper shows through; digits stay black, pressed keys mint. The login screen keeps them solid (it has no wallpaper).
- Checked off screen (`--preview` in a headless cage). Installed; backup `/usr/local/bin/nx769j-greeter.bak-2026-12-10-glass`.

### 2026-12-10 (02:40): dock: no messages while dragging (from the laptop)

- `DockDragLayer.qml`: the "Quitar" / "Dock lleno" label is gone (user request); only the icon is drawn. What a drop does is unchanged. Backup `*.bak-2026-12-10-nomsg`.

### 2026-12-10 (02:35): dock: at most 5 apps (from the laptop)

- `DockApps.qml`: `max` 8 -> 5 (a sixth is refused with "Dock lleno"); GitHub, the sixth, left the dock and stays in the app drawer. `Theme.qml`: `dockPitch` 88 -> 103, so five icons keep the plate as wide as six did. Backups `*.bak-2026-12-10-max5`.

### 2026-12-10 (02:20): dock: wider, bigger icons, editable by dragging (from the laptop)

- `DockApps.qml` (new singleton): the dock's list, no longer fixed in `Dock.qml`, kept in `~/.local/state/nx769j-dock.json` (id + name; at most 8). A Droidloom app whose id changed is found again by its name: Firefox was missing for that reason (`f4f9bb…` is gone, it is `70e834…` again).
- Long press (380 ms) an icon of the dock: drag along it to move it, drop it outside to remove it ("Quitar"). Long press an app in the drawer and drag it to the dock to add it; the drawer fades out and the dock comes up, also over an open app. Dropped anywhere else, nothing changes. An app already in the dock just moves.
- The touch stays with the window where it began; `DockDragLayer.qml` (new) draws the icon under the finger in an overlay without input.
- `Theme.qml`: `dockIcon` 52 -> 60, `dockHeight` 76 -> 86, `dockPitch` 88 (less when they do not fit), `dockMaxWidth` 534; `dockSpacing` is gone; `appIcon` 52 is the drawer's. The pinned dock reserves 10 px more.
- `tools/touchsim.py`: `drag X1 Y1 HOLDms X2 Y2 ms [X3 Y3 ms ...]`.
- Checked with touchsim: tap, reorder, remove, add over kitty, drop outside. Not checked: a real finger, the dock full, the floating dock, landscape, an id that changes. Backups `*.bak-2026-12-10-dockdrag`.

### 2026-12-10 (02:05): quick settings: rising blur, bar icons with the battery's number (from the laptop)

- `QuickPanel.qml`: the blur starts at the status bar's lower edge and that edge rises with the pull until it has the whole screen at stage 1.
- Stage 1 keeps Wi-Fi, mobile network and battery, sharp on the blur; the battery shows its percentage in black inside (no sign; Oswald, the lock screen clock's font). They fade as stage 2 begins.
- `BarIcons.qml` (new): the bar's right side, shared by `StatusBar.qml` and `QuickPanel.qml`; `BatteryGlyph.qml`: `numberK`.
- The big clock is Regular instead of ExtraLight.

### 2026-12-10 (01:55): quick settings: blur over the whole screen from the start, one clock font (from the laptop)

- `QuickPanel.qml`: the blur and the dimming cover the whole screen, status bar included, and grow from the first pixel of the pull; full at stage 1 (before, stage 1 left the bar sharp). The island and the bar's icons go; the clock stays and grows in stage 2.
- The big clock is CaskaydiaCove again, like the bar's (ExtraLight 56 px, 1.4x tall): same letters all the way, only thinner. Oswald is the lock screen's only.
- `StatusBar.qml`: `contentOpacity`: the bar hides only once the panel is down (the panel's picture covers it), no more missing clock for a frame.

### 2026-12-10 (01:45): quick settings without background, thin tall clock (from the laptop)

- `QuickPanel.qml`, `SectionCard.qml`: the black card, the sections' black and their shadows are gone: the buttons sit on the blurred, dimmed screen. The Wi-Fi and Bluetooth panels (long press) keep their own black card (`Theme.qsPanel`).
- The big clock: Oswald ExtraLight 64 px stretched 1.4x upwards (`bigPx`, `bigTall`); its place in the layout is only as tall as the digits.

### 2026-12-10 (01:30): quick settings: lock screen clock font, moon for the brightness (from the laptop)

- `QuickPanel.qml`: the big clock is Oswald Bold, as on the lock screen (needs `/usr/local/share/fonts/oswald`). The clock that flies from the bar shares baseline and width between its two fonts while they cross-fade.
- `PillSlider.qml`: no percentage, the track takes its room; its icon is the new `MoonIcon.qml`, the Touch Bar's (barux, `circle_fill = "moon"`): a white ring and a moon whose lit area is the brightness; follows the finger at once, other changes in 150 ms.

### 2026-12-10 (01:05): Chatty in the background (from the laptop)

- `rootfs/systemd/user/nx769j-chatty.service` (new, `~/.config/systemd/user/`, enabled, `graphical-session.target`): `chatty --gapplication-service`, so SMS are received and notified with the window closed. The unit Chatty ships requires gnome-session and never started here. Closing the window leaves the service running (tested).
- "Load secrets error" in its log: there is no secret service installed; Chatty reports it for its Matrix part.
- SMS tested, roaming on LTE, screen on: sending to another phone works; one sent to the phone's own number came back in 1 s and Chatty showed it. SMS from one other line never reached the modem (nothing in ModemManager's debug log): cause not established. Still to test: an SMS from another sender, and one while suspended.
- To debug SMS: `mmcli -G DEBUG`, look for `Got transfer-route MT message` in the journal, then `mmcli -G INFO` (the debug log holds message texts).

### 2026-12-10 (00:50): ModemManager no longer crashes on suspend / connect (from the laptop)

- It had 361 core dumps: 309 aborts on suspend with a multiplexed data connection (`mm_iface_modem_count_bearers: max >= ctx.count`) and 52 segfaults on connecting (a function pointer read after free in `mm-netlink.c`). Both are fixed in upstream's main branch, in no stable release yet.
- **`rootfs/modemmanager/`** (new; built in `~/src/modemmanager`): `PKGBUILD` + 7 upstream patches on 1.24.2, package `modemmanager 1.24.2-2.1` (its 31 tests pass). `0003` matters as well: without it authorization over D-Bus (connect, send SMS, call) breaks after the first suspend, which the abort used to hide. Build dependency added: `glib2-devel`. `libmm-glib` stays Arch's. No bash completion for `mmcli`.
- Tested: 11 suspends connected and 20 disconnect / connect cycles, same PID, `NRestarts=0`, ping over `qmapmux` fine. The suspends were short (under 1 s to ~20 s, USB cable plugged in, woken early; cause not established): a long sleep on battery is still to be checked.
- **A `pacman -Syu` to Arch's 1.24.2-3 or a 1.24.x without these fixes brings the crashes back**: rebuild then (`makepkg -f`, `pacman -U`). Back to Arch's: `pacman -U /var/cache/pacman/pkg/modemmanager-1.24.2-2-*.pkg.tar.xz`.
- SMS / calls, state: creating an SMS is authorized from the graphical session, not over SSH (polkit: active session only). No SMS or call tried yet. The LTE network tested reports "IMS voice support: no", so a call would need fallback to 3G / 2G. The kernel has no voice-call audio driver enabled (no `Q6VOICE`): call audio is the open question.

### 2026-12-10 (00:25): volume bar hides on a touch outside

- `VolumeOsd.qml`: besides the 2.5 s timer, a touch anywhere outside the bar hides it. While it shows it asks `hyprctl touchpos` every 120 ms (the first answer is the baseline), so it sees touches on apps, the keyboard and the shell's own windows (`phonetouch>>down` is not posted for layers) and the touch still reaches its target. A `Socket` to `Hyprland.requestSocketPath` worked too but logs a PeerClosedError per request. Checked with `tools/touchsim.py`.
- Backup: `VolumeOsd.qml.bak-2026-12-10-outside`.

### 2026-12-10 (00:17): Bluetooth panel (long press on the Bluetooth button)

- `BtPanel.qml` (new, child of `QuickPanel`): same card, morph and spring as `WifiPanel.qml`, black / white / mint. My devices (connected = white pill, with battery; tap = connect / disconnect; `⋯` = Desemparejar, armed mint, second tap within 3 s), nearby devices (tap = pair, trust, connect; three and an arrow), switch, search-again button. Searches 30 s when opened, only named devices, in the order found. Uses `Quickshell.Bluetooth`; logic from the laptop's `BluetoothPanel.qml`.
- `BtAgent.qml` (new, ported from the laptop): a `bluetoothctl` alive while the panel is open (or a pairing runs), as BlueZ's default agent; without one the bond is not kept. Codes / PINs are asked in a mint-edged card on top of the panel.
- `QuickPanel.qml`: `btTile` holdable, `subShown` / `subE` (either panel up), `openBluetooth()`; `shell.qml`: `qs ipc call panel bluetooth`.
- Checked with `tools/touchsim.py`: long press, connect, `⋯`, first tap of Desemparejar, disconnect, Hecho. Not checked: a real pairing, the code / PIN card, unpairing.
- Backups: `{QuickPanel,shell}.qml.bak-2026-12-10-btpanel`.

### 2026-12-10 (00:09): keyboard: ⇧ and the layer keys as Material buttons

- **wvkbd** (`keyboard.c`, `layout.mobintl.h`; patch regenerated), looks only: ⇧ (Material `shift`; blue while on, `shift_lock` with caps lock) and ?123 / #+= / 123 / ABC (text, `KBD_KEY_TEXT_FONT`) have `.icon` too, so every key around the letters is drawn by `kbd_draw_button`.
- Backups: `*.bak-2026-12-10-shift`, same places.

### 2026-12-10 (00:07): keyboard: space and delete as Material buttons too

- **wvkbd** (`keyboard.c`, `keyboard.h`, `layout.mobintl.h`; patch regenerated), looks only: the space bar (`.icon = ""`, keeps its ⌄ hide sign, "Tab" with shift) and delete (× inside) are drawn by `kbd_draw_button` like ❖ and ⏎. `.flat` and `KBD_FLAT_ICON_FONT` of the entry below are gone, and so is the old white space key code in `kbd_draw_key`.
- Backups: `*.bak-2026-12-10-space`, same places.

### 2026-12-10 (00:03): keyboard: ❖ and ⏎ as Material buttons, small × for delete

- **wvkbd** (`keyboard.c`, `keyboard.h`, `layout.mobintl.h`; patch regenerated), looks only: ❖ and ⏎ now have `.icon`, so `kbd_draw_button` draws them like the strip (❖ latched = blue; its small "…" hint is gone, the long press is not). Delete is a small × (`.flat = true`: no button behind it until pressed). Sizes: `KBD_KEY_ICON_FONT`, `KBD_FLAT_ICON_FONT`.
- Backups: `*.bak-2026-12-10-enter`, same places.

### 2026-12-10 (00:01): keyboard: Material buttons, shadow under the pressed key

- **wvkbd** (`drw.c`, `drw.h`, `keyboard.c`, `keyboard.h`, `layout.mobintl.h`; patch regenerated), looks only. Keys with the new `.icon` field (the strip: toggle, Esc, Tab, Ctrl, Alt, arrows; and the tiles of the long press on ❖) are drawn by `kbd_draw_button` as flat tonal Material 3 buttons: Material Symbols Rounded glyph (or short text in Roboto Medium), icon over label in the tiles. Pressed: lighter, corners from pill to squircle. Ctrl / Alt latched: blue. `.tone = 1` (Cerrar) = red. Colours, fonts and radii: the `KBD_BTN_*` / `KBD_TILE_*` defines.
- Any pressed key lifts on a small soft shadow (`drw_soft_shadow`, `KBD_PRESS_SHADOW`); letters, ⇧, ⌫ get a white key under them while pressed. `kbd_draw_key` now repaints the whole cell (`kbd_clear_cell`), and the shadow is clipped to it, so nothing is left behind on release.
- Backups: `~/src/wvkbd/*.bak-2026-12-10-material`, `~/.local/bin/wvkbd-mobintl.bak-2026-12-10-material`.

### 2026-12-10 (00:02): lock screen fades out over the session

- `rust/nx769j-greeter/src/main.rs`, `Greeter::leave()`: after a right PIN or password in lock mode the window's opacity goes to 0 in 350 ms (`FADE`), then it unlocks (by time, whatever the frames). To see the session under it and not black, `hyprctl eval` turns `misc:session_lock_xray` on only then, once authenticated, and off again after unlocking and when a lock starts. It must stay off otherwise: it would draw the session under a lock screen.
- Checked off screen (40 fps, surface no longer opaque while fading); the xray part only by setting the option. Not installed when this was written: `sudo sh ~/bloqueo.sh`, backup `nx769j-greeter.bak-2026-12-10-fade`.

### 2026-12-09 (23:56): lock screen: Oswald clock, shell's icons, PIN without OK, SOS button

- `icons.rs` (new): wifi, signal and battery as the shell's `WifiIcon` / `CellIcon` / `BatteryGlyph` (same thresholds). `clock.rs` (new, replaces `Glitch`): Oswald Bold 140 px drawn in cells of fixed width, so the glitch does not move the digits. Date against the right margin (`DATE_MARGIN` 28).
- PIN pad: white keys with black Oswald digits, pressed `#00ffb7` with white ones; no eye, no OK. The PIN is checked at its last digit; a wrong one clears everything. The eye stays on the password keyboard, the OK on the SIM PIN (3 tries only).
- `nx769j-auth`: PIN length in `~/.local/state/nx769j/pin-len` (0600, `len$salt`, void when the PIN changes), learnt at the first right PIN; until then the PIN is checked 1.2 s after the last digit (4 or more).
- "SOS" button, bottom left: **placeholder**, `Greeter::emergency()` only says it is not set up. To do: the real call (needs call audio).
- Font: `rootfs/fonts/oswald/` (OFL) -> `/usr/local/share/fonts/oswald/`.
- Checked off screen with a test PIN (wrong, right, known and unknown length). Not installed when this was written: `sudo sh ~/bloqueo.sh` on the phone; backup `nx769j-greeter.bak-2026-12-09-oswald`.

### 2026-12-09 (23:04): lock screen: Arch's logo glitches into Hyprland's, in a loop

- `rust/nx769j-greeter/src/logos.rs` (new), under the date, lock mode only: slices pushed sideways, mint / white copies, stray blocks; 25 steps of 45 ms, then 3.5 s still (no redraws). Back to Arch when the screen turns on (SIGUSR1). Both logos are glyphs of CaskaydiaCove NF (U+F303, U+F359) taken as cairo paths; Arch's "TM" is dropped. Hidden while an alarm or call card shows.
- `nx769j-greeter --preview` (new): the lock screen in an ordinary window, locks nothing. Off screen: `WLR_BACKENDS=headless WLR_RENDERER=pixman cage -- sh script` with `wlr-randr --output HEADLESS-1 --custom-mode 1116x2480 --scale 2` and `grim` in the script. Checked that way: animation, PIN pad, password keyboard.
- **Rust now builds on the phone too**: rustup in `~/.cargo` (not in PATH): `CARGO_TARGET_DIR=~/.cache/nx769j-rust ~/.cargo/bin/cargo build --release -p nx769j-greeter` in `rust/` (45 s from scratch, 5 s after). `Cargo.lock` updated by the build.
- Not installed when this was written (needs sudo); backup name `nx769j-greeter.bak-2026-12-09-logos`.

### 2026-12-09 (22:54): quick settings: all buttons in the bold style; Tailscale animation and setup

- New drawings `icons/{usb,flashlight,translate,alarm,record,qr}-bold.svg` (GPL-2.0). `MicIcon.qml` (slash; the capsule fills on unmute), `RotateIcon.qml` (dimmed with a slash when locked, like `BtIcon`; half turn on unlock).
- `TailscaleIcon.qml`: while connecting, the dots play the Android app's animation (frames and 300 ms step of `TailscaleLogoView.kt`, BSD-3), starting where they light up into the T; at least one pass, then the logo. `QuickTile.qml` lost `dots`.
- `Status.qml`: `setTailscale` runs `tailscale up --timeout=15s` / `down` and waits for it (`tailscaleConnecting`); if it fails or nobody is logged in the button goes off again.
- `rootfs/tailscale-setup.sh` (needs sudo: **not run yet when this was written**): package, `tailscaled.service.d/nx769j.conf` (`TS_DEBUG_FIREWALL_MODE=nftables`, the kernel has no `NFT_COMPAT`), service enabled, the user as operator. Then `tailscale login`.
- Backups: `{QuickPanel,QuickTile,Status}.qml.bak-2026-12-09-bold`.

### 2026-12-09 (22:48): quick settings: Bluetooth, data, lock, restart and power off in the same bold style

- `BtIcon.qml` (new): thick round rune; off = dimmed with a slash, turned on = the rune is traced in one stroke. Datos button: `CellIcon.qml`, like the bar (`cellSym()` gone from `QuickPanel.qml`). Power buttons: own drawings `icons/{lock,reboot,shutdown}-bold.svg` (GPL-2.0 like `wifi-bold-N`).
- `slash.js` (new): the slash shared by `WifiIcon`, `CellIcon` and `BtIcon`; `gap = false` for Bluetooth, whose rune has a diagonal right under the slash.
- Backups: `{QuickPanel,WifiIcon,CellIcon}.qml.bak-2026-12-09-btpower`.

### 2026-12-09 (22:44): status bar: wifi, signal and battery in the Wi-Fi button's style

- `StatusBar.qml`: wifi = `WifiIcon.qml`, mobile signal = `CellIcon.qml` (new: four thick rounded bars, empty ones dim, slash when there is no radio, animated fill), instead of the Nerd Font glyphs. `BatteryGlyph.qml` redrawn: solid rounded body, dim where empty (no outline). Bluetooth and the charging bolt are still font glyphs.
- `Status.qml`: `wifiBars()` (0-3, -60 / -70 dBm, moved from `QuickPanel.qml`; bar and button now agree), `cellOn`, `cellBars()` (0-4, quality 70 / 45 / 25, as the Datos button).
- The lock screen (`rust/nx769j-greeter`) still draws the old glyphs and battery. Backups: `{StatusBar,BatteryGlyph,QuickPanel,Status}.qml.bak-2026-12-09-baricons`.

### 2026-12-09 (22:41): Wi-Fi button: slashed when off, bands fill when turned on

- `WifiIcon.qml` (new): `wifi-bold-N.svg` redrawn on a Canvas (same dot and arcs) so it can move. Off = the same icon with a slash drawn across it (replaces `network-wireless-disabled`). On = the slash retracts and the bands fill one after another (750 ms, opening from the middle, like `VolumeIcon.qml`); it stays full until a network is known (8 s at most), then settles on the real signal.
- `QuickTile.qml`: new `glyph` (Component), an icon that draws itself instead of `icon`. `QuickPanel.qml`: the Wi-Fi tile uses it; `wifiSym()` became `wifiBars()` (same -60 / -70 dBm thresholds). `WifiPanel.qml` still uses the SVGs.
- Checked with an offscreen render of every phase and grim of the live panel with Wi-Fi on; the real radio was not toggled. Backups: `{QuickTile,QuickPanel}.qml.bak-2026-12-09-wifiicon`.

### 2026-12-09 (12:05): shell widgets deaf again: a second finger's lift never reached Qt (plugin: cancel sweep)

- Symptom again at 11:59 (widgets deaf, qs restart fixed it). `TouchLog` showed the last shell touch as `nx769j-gestures press id 1 546,687` with **no release**: a second finger on the right edge strip (gestures layer) while the first was on an app. From then on Qt routed every touch to that window (same mechanism as the y = 1240 case). Log saved on the phone: `/root/qslog-stuck-2026-12-09-1159.txt`.
- Why it can happen: Hyprland sends each `wl_touch` event to the client of the **last** down only (`CSeatManager` keeps one `touchFocusResource`; `sendTouchCancel()` also goes only there), and the plugin eats ups once a gesture took the touch. With fingers on two clients one of them can miss its finger's up and its cancel.
- Fix, plugin (`PhoneTouch.cpp`, patch regenerated): `onDown` / `onUp` are now wrappers around `onDownImpl` / `onUpImpl` that track the sequence (`STouchSeq T`: finger ids, the seat resource that had the touch focus after each down, recorded in `doLater`, down count, whether an up was eaten). When the last finger lifts, if the sequence had more than one down, more than one client or an eaten up, a `doLater` sends `wl_touch.cancel` to every touch resource of every client it touched (skipped if a new touch began meanwhile). A client that thinks a finger is still down drops it; for the others it is a no-op. `hyprctl touchstate` now ends with `sweeps <n>`. Backup: `~/src/hyprland-scroll-overview/PhoneTouch.cpp.bak-2026-12-09-sweep`.
- If it happens again: before restarting qs, `qs log | grep TOUCH | tail -40` and `hyprctl touchstate`.

### 2026-12-09 (11:45): lock screen redesigned: wallpaper, glitch clock, swipe up for the keypad (from the laptop)

- `rust/nx769j-greeter` (`main.rs`, `modem.rs`), lock mode: layers = the shell's wallpaper (`~/.local/state/nx769j-wallpaper` in `~/Pictures/wallpapers`, scaled to cover in a thread, `MemoryTexture`) + a 22 % black shade + a blurred copy (1/14 size, 3 box blur passes, scaled up) with 45 % black, faded in (CSS `opacity` 320 ms, class `open`) when the keypad shows. Blur made once: the lock runs with `GSK_RENDERER=cairo` (software), a live CSS blur would be slow.
- Status bar like `StatusBar.qml`: operator left; Wi-Fi (`/proc/net/wireless` dBm), tech + signal glyph + R (`modem::cell()`, new; `radio()` and its text bars are gone), battery drawn like `BatteryGlyph.qml` (cairo `DrawingArea`), charging bolt. Same nf-md codepoints and thresholds.
- Clock: CaskaydiaCove NF 116 px weight 200. `Glitch`: forms from random characters left to right (45 ms frames, ~0.6 s) with a mint and a white copy jittering behind (overlay labels moved by margins, monospaced so widths match); on start, on SIGUSR1 (screen on), on each new minute; a short flicker about every 9 s.
- Keypad hidden in a `Revealer` (slide up 380 ms); hint "Desliza hacia arriba para desbloquear" (mint chevron, breathing). Swipe up > 90 px anywhere (capture-phase `GestureDrag`) or tap on the hint opens it (keys shuffled again each time), swipe down > 180 px or 30 s untouched with nothing typed hides it, screen on hides it. Contestar on the call card opens it. Keys: translucent white circles 84 px with a thin border, mint on press, ✓ mint with black text; password keyboard the same; cards (alarm, call) black 62 % radius 28, main buttons mint.
- Login mode (greetd) keeps the keypad shown and no wallpaper (the greeter user cannot read the home).
- Installed `/usr/local/bin/nx769j-greeter`; backup `nx769j-greeter.bak-2026-12-09-look`. Built on the laptop as before (gtk4-layer-shell from the phone in a temporary prefix).
- Never `pkill -f "nx769j-greeter --lock"` over `ssh ... '...'`: the pattern is in the ssh shell's own command line and kills it (use `^/usr/local/bin/nx769j-greeter --lock`). Simulated touch for tests: `/root/touchsim.py`, logical coordinates (558 x 1240).

### 2026-12-09 (11:35): Wi-Fi wakes the phone from suspend (WoWLAN + s2idle); autosleep fixed (from the laptop)

- Goal: Telegram (Droidloom) calls and messages while the phone sleeps. Tested: with a Telegram call from another number, the locked, suspended phone woke, rang and the call was answered.
- With `mem_sleep` **deep** and WoWLAN on, the phone woke 1-2 s after every suspend (ath12k: "wow wakeup host reason -1 WOW_REASON_UNSPECIFIED"); with WoWLAN off it slept. With **s2idle** it sleeps and wakes in under a second on the packet. (While plugged in, every suspend undoes itself in 1-2 s anyway: USB; test unplugged.)
- `rootfs/bin/nx769j-wowlan` + `rootfs/systemd/nx769j-wowlan.service` (enabled): at boot `echo s2idle > /sys/power/mem_sleep` and `iw phy <wlan0's phy> wowlan enable magic-packet disconnect patterns 12+08:00:-:-:-:-:-:-:-:-:-:06 12+86:dd:-:-:-:-:-:-:06` (any TCP for us over IPv4 / IPv6, no address in the pattern: works on any network; the firmware answers ARP / NS itself). Undo: `echo deep > /sys/power/mem_sleep; iw phy phy0 wowlan disable`.
- `nx769j-autosleep` (`/usr/local/bin`, backup `.bak-2026-12-09`): counted 10 s ticks of `sleep`, which stops during suspend, so a wake carried the old count and it suspended again 0.9 s after a Wi-Fi wake (the first Telegram call only got through on the server's retry). Now wall-clock: a gap > 15 s between ticks = just woke, the wait restarts; every wake gets the full 30 s.
- `rootfs/bin/nx769j-sleeplog` -> `/usr/lib/systemd/system-sleep/`: logs `<time> pre|post <charge_counter uAh> <capacity> <usb>` to `/var/log/nx769j-sleep.log` around each suspend, to measure the drain asleep during normal use (to do: read it after a night). Awake with the screen off it draws ~150 mA.
- Researched first: linux-perpetua (RedMagic 11 Pro, OnePlus Pad 3) moved those to s2idle and patched PCIe / WCN7860 sleep (WAKE# storm, pwrctrl off when no endpoint wakes, PCIe GDSCs kept); no WoWLAN there. Useful if deep sleep with Wi-Fi is ever wanted.
- Seen meanwhile: ModemManager crashes around suspends (`mm_iface_modem_count_bearers: assertion failed (max >= ctx.count)`, 90 restarts this boot). To look at with SMS / calls over the modem.

### 2026-12-09 (10:50): calls: lock screen card, answer really opens the call screen, proximity at the ear (from the laptop)

- **Lock screen** (`rust/nx769j-greeter`, `/usr/local/bin`, backup `nx769j-greeter.bak-2026-12-09-call`): a call card like the alarm's, from `$XDG_RUNTIME_DIR/nx769j-call-ringing` (`app<TAB>who`, read every second in `tick()`): "Llamada de <app>", who, Silenciar / Contestar -> `nx769j-call-cmd` (`silence` / `answer`, read by `Notifs.qml`). Contestar shows "Desbloquea para contestar en la app": Telegram exports no receiver for its answer / decline actions (only `CallReceiver` for PHONE_STATE), so answering is in its own call screen, opened behind the lock. A running greeter keeps the old binary: kill it and run `nx769j-lock` again (session lock restore). Built on the laptop without `gtk4-layer-shell` installed: its headers, `.pc` and `.so` copied from the phone into a prefix and `PKG_CONFIG_PATH=<prefix>/usr/lib/pkgconfig RUSTFLAGS="-L <prefix>/usr/lib" cargo build --release -p nx769j-greeter`.
- **Answer** (`nx769j-notif-bridge`): the first `am start ... -a voip` opened Telegram's call screen, but Droidloom resizes the new window at once, Android relaunches the activity and the call layer is lost (`WindowLeaked` in logcat), so Telegram stayed in the chat. Now the same intent is sent again 2.5 s later (singleTask -> onNewIntent on the settled window) and the call screen stays. Tested by the user: answered, both ways audio fine.
- **`InCall.qml`** (new singleton, referenced from `shell.qml` as `inCall`): a call = an uncorked PipeWire source output other than `nx769j_mic.capture` (`pactl subscribe` + `pactl -f json list source-outputs`; any app: Telegram via droidloom-audio, later Calls; a voice note counts too). While active: `systemd-inhibit --what=sleep:idle` (the 50/60/65/90 s idle chain would dim, lock and suspend in the middle of a call) and `monitor-sensor --proximity`: near -> `nx769j-screen off` (panel and touchscreen off: the ear pressed the island), far or call over -> `nx769j-screen on`. Tested by the user (screen off at the ear). IPC: `qs ipc call incall state | near | far | test true|false`.
- Telegram's ongoing call notification is `ONGOING_EVENT|FOREGROUND_SERVICE` on channel `Other3` with no category, so the bridge skips it (fine: InCall does not need it).
- Android cell time zone was GMT (Telegram showed 09:33 at 10:33): `settings put global auto_time_zone 0; cmd alarm set-timezone <Area/City>`.
- Still missing (layer 3): calls do not arrive while the phone is in deep suspend (90 s idle); seen today: suspended at 10:28:56, calls at 10:30 never reached Telegram.
- Backup: `~/.config/quickshell/shell.qml.bak-2026-12-09-incall`.

### 2026-12-09 (10:10): Android notifications and incoming calls in the shell (from the laptop)

- Goal (user): phone-like background behaviour, without Google and without microG (the Droidloom cell is plain AOSP `aosp_cf_arm64_only_phone-user` 17, no signature spoofing permission, so microG cannot pose as Play Services). Plan: layer 1 = the app stays alive and connected in the background; layer 2 = its notifications / calls reach the shell (this entry); layer 3 = deep suspend (WoWLAN, modem wake, `nx769j-autosleep`); later UnifiedPush (ntfy) for other apps.
- **Layer 1, Telegram for Android** (over `adb -s 10.177.0.2:5555 shell`): `cmd deviceidle whitelist +org.telegram.messenger.web`, appops `RUN_ANY_IN_BACKGROUND` / `RUN_IN_BACKGROUND` / `SYSTEM_ALERT_WINDOW` allow, `am set-standby-bucket ... active`, `pm grant ... RECORD_AUDIO` (was denied: calls had no mic). The user turned on Telegram's own "keep alive" / "background connection" (Ajustes > Notificaciones y sonidos > Otros). Closing the window (Droidloom = Android "remove task") now kills only the `:widgets` helper; the main process stays (its `NotificationsService` is sticky) and gets calls: logcat showed the call arriving and Telegram posting its `incoming_calls40` notification (`category=call`) and ringtone, which Android 17 muted (`AudioHardening background playback muted ... USAGE_NOTIFICATION_RINGTONE`) and nobody showed (Android's SystemUI is not visible from Linux).
- **`rust/nx769j-notif-bridge`** (new, `~/.local/bin`, user unit `~/.config/systemd/user/nx769j-notif-bridge.service`, enabled, after `droidloom.service`): `adb logcat -b events` (`notification_enqueue` / `notification_canceled` / `notification_cancel_all`) -> title / text from `dumpsys notification --noredact` for that key -> `gdbus call ... Notify` (app name / icon / desktop-entry from the app's `droidloom-*.desktop`; hints `x-nx769j-android` = `pkg|id|tag`, calls `category` = `call.incoming` + urgency 2 + actions `default` "Abrir", `answer` "Contestar"); removal in Android -> `CloseNotification`. `gdbus monitor` -> `ActionInvoked`: `default` runs the app's launcher Exec, `answer` for Telegram `am start -n <pkg>/org.telegram.ui.LaunchActivity -a voip` (what its full-screen intent opens; not tested with a real call yet). Skips foreground-service / ongoing / group-summary notifications (except calls). Note: gdbus takes a bare `-1` for an option: the timeout is passed as `int32 -1`.
- **Shell**: `Notifs.qml` (new singleton): Quickshell's `NotificationServer` (the session had no notification server at all), `extraHints` category / x-nx769j-android. A call (hint `category` = `call.incoming`): `call`, ringtone `phone-incoming-call.oga` in a `pw-play` loop, `nx769j-screen on`, `systemd-inhibit sleep:idle`, `$XDG_RUNTIME_DIR/nx769j-call-ringing` = `app<TAB>who` and commands from `nx769j-call-cmd` (`answer` / `silence`) for the lock screen (greeter side NOT done yet), ends alone after 2 min or when the app withdraws it. `NotifBanner.qml` (new): black card springing out of the island (same spring as the island / dock), 5 s, tap = default action, drag up = hide. `CallRinger.qml` (new): full screen like `AlarmRinger.qml`, app icon, "Llamada de <app>", caller, Silenciar / Contestar. `shell.qml`: both after `AlarmRinger`. Tested: Android notification posted with `cmd notification post` shows in the banner; `qs ipc call notifs testCall "Ana"` rings (user heard it) and the buttons answer to the finger. IPC: `qs ipc call notifs test T B | testCall WHO | answer | silence | end | count`.
- Next: real Telegram call with Contestar; call card in `nx769j-greeter --lock`; notification list in the island; why Telegram posted no notification for a plain message (maybe the session open elsewhere).
- Backups: `~/.config/quickshell/shell.qml.bak-2026-12-09-notifs`.

### 2026-12-09 (09:35): permanent touch log in every shell window (TouchLog.qml)

- To catch the next "widgets deaf to touch" with evidence (entry below): `TouchLog.qml` (new) is a full-window Item, z 100000, with a passive `PointHandler` (touchscreen only; it never takes the touch from the items below) that logs each press / release / cancel: `TOUCH hh:mm:ss.mmm <namespace> press|release|cancel id <n> x,y`.
- Added as `TouchLog { name: ... }` right after the `WlrLayershell.namespace` line of every window: AlarmRinger, AppDrawer, Dock, Gestures, Island, NavBar, QuickPanel, Recents, SelectionHandles, SelectionMenu, StatusBar, VolumeOsd, Wallpaper. qs restarted clean; simulated taps log `nx769j-island press id 0 258,32` etc.
- **When it happens again** (before restarting qs): `qs log | grep TOUCH | tail -40`. A tap on the island logged by `nx769j-gestures` (or no line at all) = Qt misrouting; look at the presses just before the first wrong one (a press with no release, a press just before a lock / suspend, an edge position) for the trigger.
- To remove: delete the `TouchLog {` lines (`sed -i '/TouchLog {/d' ~/.config/quickshell/*.qml`) and `TouchLog.qml`. Backups: `~/.config/quickshell/*.qml.bak-2026-12-09-touchlog`.

### 2026-12-09 (09:30): widgets deaf to touch AGAIN, with the edge clamp loaded

- Recurred (user, from the laptop's session): island / quick settings / drawer / dock ignore taps, apps cannot be opened. qs had run since 02:21, no hot reloads since; plugin with `clampToOutput` loaded (built 01:10, Hyprland started 01:20). So the y = 1240 edge is **not the only trigger**.
- State while broken: `hyprctl touchstate` = `mode 0 down 0` (IDLE); `hyprctl layerhit 258 32` = island HIT (Hyprland routes right); `qs ipc call island open` draws fine; no QML errors in `qs log`; qs 66 fds, no zombies.
- Tried without effect: a simulated two-finger tap and a ten-finger tap (seat slots 0..9 down + up) on the gestures layer, to release a stale Qt touch point. So it is not a stale point with a low id that a new down / up clears.
- Fixed by restarting qs (`pkill -x qs; hyprctl dispatch 'hl.dsp.exec_cmd("qs")'`); a simulated tap on the island then opened it.
- Suspect next: the session lock / suspend taking touch focus while a finger is down on a qs surface (qs never gets up or cancel); the phone locked and suspended many times overnight. To catch it, keep a permanent, cheap press log per qs window (which window gets each press) so the next time shows the window without a hot reload.
- Tool: `/root/touchmulti.py N X Y` (N fingers down at once, then up).

### 2026-12-09: Wi-Fi panel: pills, icon with a dot (from the laptop)

- User request. `icons/wifi-bold-{0..3}.svg` redrawn: a dot and two round arcs (centre 8,12; radii 4.6 / 8.4; stroke 2.4, round caps), was a wedge and two arcs; same 0..3 levels (dim parts = weaker).
- `WifiPanel.qml`: the connected network is a white pill with black text (`Theme.qsWhite` / `qsWhiteInk`), the others grey pills (`#3a3a3c`, pressed `#55555a`) with white text; radius = half the height. Bottom: the QR button shows only its icon (26 px, no "Compartir"; `arrow_back` only in QR mode), "Hecho" without the tick. `PanelButton` hides an empty label.
- Done over ssh from the laptop; qs restarted clean, checked with `qs ipc call panel wifi` + grim. Backups: `~/.config/quickshell/WifiPanel.qml.bak-2026-12-09-pills`, `icons/.bak-2026-12-09-pills/`.
- Second pass (user): no open / close animation (too quick to see: `t` jumps to 1 / 0, `openAnim` / `closeAnim` gone); protected networks show no "Protegida", only a lock on the right, now `icons/lock-min.svg` (own minimal padlock: rounded body + thin shackle, no keyhole) through `SymIcon` 18 px. Backup: `WifiPanel.qml.bak-2026-12-09-noanim`.
- Third pass (user): the animation is back, now the same as the island's card and the dock: open = `SpringAnimation` spring 3.2 / damping 0.3 (bounce), close = OutCubic `Theme.animShrink` (300 ms); contents fade in over the last two thirds (`(e - 0.35) / 0.65`, like the island). Checked with grim frames. Backup: `WifiPanel.qml.bak-2026-12-09-spring`.
- Fourth pass (user): the bottom buttons take the size and squircle of a quick settings button (`tileW` / `tileH`, passed by `QuickPanel.qml` from `wifiTile`; radius 0.4 of the short side): QR on the left, white, icon 32 px; "Hecho" on the right, mint `Theme.qsMint` (#00ffb7) with black text. `PanelButton` gets `tile` (and `mint` = primary + tile); the password field's "Conectar" / "Crear" are unchanged. Backups: `{WifiPanel,QuickPanel}.qml.bak-2026-12-09-tiles`.
- Fifth pass (user): `targetH` changes (the `N más` arrow, switching to the QR view) use the island's spring (`SpringAnimation` 3.2 / 0.3) instead of OutCubic 260 ms, enabled while open and not opening. "Hecho" sits right after the QR button, the right side empty (spacer last). QR view asking for the password: only the field ("Contraseña" placeholder + "Crear"), the sentence above it is gone. Not seen on screen yet (phone locked): qs restarted clean, no QML errors. Backup: `WifiPanel.qml.bak-2026-12-09-more`.

### 2026-12-09: quick settings: Wi-Fi panel on long press, rounder corners

- User request: long press on Wi-Fi / Bluetooth / mobile data opens each one's own panel, grown out of the button pressed. Wi-Fi done first; Bluetooth and mobile data still to do (same pattern: `holdable: true` + `onHeld` on the `QuickTile`).
- `QuickTile.qml`: `holdable` (long press 0.45 s) and signal `held()`. Corner radius 0.275 -> 0.4 of the short side; `QuickPanel.qml` sheet radius 28 -> 40 (user request).
- `WifiPanel.qml` (new, child of `QuickPanel`): morphs from the tile (rect, radius, colour) to a panel 6 px outside the button grid (so the tiles' corners never peek out). Connected network (mint), then the 3 strongest others and an arrow (`N más`) unfolding the rest (scrolls past 5 rows), on/off switch, scan dot. Tap a saved/open network = join; a protected new one asks for the password in place (layer gets `OnDemand` keyboard focus while typing; `Status.setKeyboard`). Bottom: `Compartir` (QR) and `Hecho`. Tap outside closes only this panel; closing the quick settings dismisses it.
- `scripts/nx769j-wifi` (Python + gi, iwd D-Bus, no root): `list` (JSON), `scan`, `connect PATH` (registers an iwd agent; passphrase via `$NX769J_PSK`, never argv), `disconnect`, `forget`, `psk SSID`, `savepsk SSID`. iwd keeps passphrases root-only in `/var/lib/iwd`, so the QR uses the ones typed in the panel (`~/.local/share/nx769j/wifi.json`, mode 600); for a network joined before, the panel asks for it once.
- `qr.js`: QR encoder (byte mode, level M, versions 1-15). Checked bit for bit against npm `qrcode` 1.5.4 (344 cases, all 8 masks), and a screenshot of the panel decodes with jsQR to the right `WIFI:T:WPA;S:...;P:...;;` string.
- `shell.qml`: `qs ipc call panel wifi` opens the quick settings and then the Wi-Fi panel (for testing).
- Backups: `~/.config/quickshell/{QuickPanel,QuickTile}.qml.bak-2026-12-09-radius`, `shell.qml.bak-2026-12-09-wifi`.
- Second pass (user feedback): the quick settings card itself turns into the Wi-Fi panel: the panel grows out of the button on a spring (`SpringAnimation` 3.6 / 0.36; bounce in the height only, x / width stop at the card) up to the card's own rect and 40 px radius, black (`Theme.qsPanel`, no border, no dimming); the card fades out (`opacity * (1 - min(1, e * 1.6))`). Bottom buttons white with black text. New icons `icons/wifi-bold-{0..3}.svg` (own drawing, iOS-like: a wedge and two thick arcs, dim bands = weaker; thresholds -60 / -70 dBm) used in the panel and on the Wi-Fi tile. Backups: `WifiPanel.qml.bak-2026-12-09-v1`, `QuickPanel.qml.bak-2026-12-09-wifi1`.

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
- Restarting it by hand: use the full path `~/.local/bin/wvkbd-mobintl -H 370 -L 260 --hidden --auto` (as `hyprland.lua` does): a bare `wvkbd-mobintl` runs the old copy in `/usr/local/bin`. Backups: `~/src/wvkbd/{main,drw,keyboard}.c.bak-2026-12-07`, `drw.h.bak-2026-12-07`, `~/.local/bin/wvkbd-mobintl.bak-2026-12-07`.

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
