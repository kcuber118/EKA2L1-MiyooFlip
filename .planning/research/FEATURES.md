# Features Research: R36S dArkOS Port

**Research date:** 2026-07-27
**Sources:** WebSearch + WebFetch on dArkOS/ArkOS wikis, EmulationStation docs, PortMaster packaging guide, R36S community guides, EKA2L1-MiyooFlip repo. Cross-referenced with project files (PROJECT.md, INTEGRATIONS.md, ARCHITECTURE.md).

## Summary

The R36S dArkOS port sits at the intersection of two existing things: (1) the EKA2L1-MiyooFlip codebase already builds and runs on RK3326 aarch64 via the Trimui Brick target (same SoC, same Mali-G31, DRM/GBM), and (2) dArkOS is a standard EmulationStation + ArkOS-derivative firmware with well-documented conventions for wiring in standalone emulators. "Table stakes" split into two buckets: porting the binary to R36S hardware (mostly inherited from Brick) and integrating it into the dArkOS EmulationStation experience (mostly NEW work, since Brick/Miyoo Flip use their own launchers, not EmulationStation). The differentiators are about packaging cleanly enough that a community user can `unzip && play` rather than copy a folder tree by hand. Anti-features deliberately cut scope so the release can ship.

Key finding: dArkOS does NOT have a single "pak module" format the way the project brief implied. There are two coexisting distribution patterns on ArkOS-family firmware: (a) a custom `<system>` entry in `/etc/emulationstation/es_systems.cfg` pointing at a binary/script under `/roms/<system>/`, and (b) the PortMaster port package format (a `.zip` containing a `Port Name.sh` launcher + `portname/` dir + `port.json` metadata, installed into `/roms/ports/`). DraStic and Kodi ship baked into the firmware image; community emulators typically use pattern (a). EKA2L1 should target pattern (a) for the primary release (full EmulationStation system with boxart) and optionally provide a PortMaster-style package for discoverability.

Key finding on existing distribution: the current EKA2L1-MiyooFlip releases (v1.1) ship as source-build only with a manual `Emu/NOKIA/` folder tree the user copies by hand, launched via `./native 4 <.st> <rotation> <fw>` and `./menu`. There is no EmulationStation entry, no boxart, no scraper support, no installer script. This is the gap the R36S release must close.

---

## Table Stakes (must have)

### EmulationStation Integration (NEW for R36S — Brick does not do this)

- **Custom `<system>` entry in `es_systems.cfg`** — Add an `<ngage>` (or `symbian`) block to `/etc/emulationstation/es_systems.cfg` so EmulationStation discovers and launches EKA2L1. XML schema: `<systemList>` → `<system>` with `<name>`, `<fullname>`, `<path>`, `<extension>`, `<command>`, `<platform>`, `<theme>`. The `<command>` tag accepts `%ROM%` (quoted absolute path to the selected file) and `%BASENAME%` (filename without extension). For a standalone binary, point `<command>` at a shell wrapper, e.g. `/roms/ports/eka2l1/run.sh %BASENAME%`. `<path>` = ROM folder (e.g. `/roms/ngage`), `<extension>` = `.sis .sisx .st .n-gage`. Complexity: L | Depends: binary placement, ROM folder convention | In Brick: no (Brick uses own launcher).

- **Binary placement convention** — dArkOS expects emulator binaries either in a system path or under `/roms/<system>/`. The dov/r36s-programming guide documents the "native" pattern: binaries go in `/roms/native/` (or `/roms2/native/` for dual-SD) with a `.exec` extension so EmulationStation treats them as launchable. For EKA2L1 the cleaner approach is a dedicated `/roms/eka2l1/` (or `/roms/ngage/`) holding `native`, `menu`, `config.yml`, `keymap.cfg`, `size.cfg`, `data/`, with a `run.sh` wrapper. Complexity: L | Depends: nothing | In Brick: no.

- **ROM folder layout** — Conventional ArkOS layout: ROMs in `/roms/<systemname>/` (network share) or `EASYROMS/<systemname>/` (when SD card mounted on PC); `/roms2/` for second SD card. For N-Gage, folder name should be `ngage` (matches `<platform>` and `<theme>` used by scrapers/themes). Firmware files go in `/roms/bios/` per ArkOS convention (EKA2L1's `data/roms/` RPKG/ROM files are firmware-equivalent). Complexity: L | Depends: es_systems entry | In Brick: partial (Brick has its own `Emu/NOKIA/data/roms/` layout, not the ArkOS one).

- **Shell launcher wrapper (`run.sh`)** — A bash script invoked by the `<command>` tag that: cds into the EKA2L1 working dir (so `config.yml`/`data/` resolve correctly), maps `%BASENAME%` to a `.st` launch file, calls `./native 4 "<st path>" <rotation> <fw index>`, then returns to EmulationStation on exit. Must `chmod +x`. This is required because EKA2L1 reads config relative to CWD, not XDG paths. Complexity: L | Depends: binary placement, exit behavior | In Brick: no.

### Boxart / Scraper (NEW for R36S)

- **`gamelist.xml` per system** — EmulationStation reads `<systempath>/gamelist.xml` for metadata. Schema (Aloshi/EmulationStation GAMELISTS.md): `<gameList>` → `<game>` with `<path>`, `<name>`, `<desc>`, `<image>`, `<rating>`, `<releasedate>`, `<developer>`, `<publisher>`, `<genre>`, `<players>`, `<playcount>`, `<lastplayed>`. Image paths can be absolute, `~/`-relative (home), or `./`-relative (system games folder). Complexity: L | Depends: ROM folder | In Brick: no.

- **Boxart image folder + naming** — Default scraper convention: images in `~/.emulationstation/downloaded_images/<system>/` or `./downloaded_images/<system>/` beside the ROMs, named `<game name>-image.png`. For N-Gage this likely needs a hand-curated pack since N-Gage is poorly covered by Screenscraper/HashCrop. Keep images small (ES auto-resizes via OpenGL; large PNGs slow the theme). Complexity: M (curating art is the work) | Depends: gamelist.xml | In Brick: no.

### Controller Mapping (partially inherited)

- **SDL2 joystick/gamecontroller input (NOT raw evdev)** — dArkOS/R36S exposes all controls as standard SDL2 joystick buttons and axes; the codebase already uses SDL2 (`SDL_Init(SDL_INIT_VIDEO | SDL_INIT_JOYSTICK)`, `SDL_JoystickOpen(0)`). No evdev needed. ARCHITECTURE.md confirms SDL2 game controller + haptics via `drivers/src/hwrm/backend/vibration_sdl2.cpp`. Complexity: L | Depends: R36S button map | In Brick: yes (pattern), no (R36S codes differ).

- **R36S-specific button map** — Documented R36S SDL joystick codes: buttons 0-1 = B,A; 2-3 = X,Y; 4-7 = L1,R1,L2,R2; 8-11 = D-pad Up/Down/Left/Right; 12-13 = Select,Start; 16 = Fn. Axes: 0/1 = left stick X/Y, 2/3 = right stick X/Y. Must be encoded into `main_r36s.cpp` keymap (mirroring how `main_mflip.cpp`/`main_trimuiBrick.cpp` hold keymap constants). Complexity: M | Depends: SDL2 init | In Brick: no (different device codes).

- **Avoid the force-quit bug** — PROJECT.md flags that `main_mflip.cpp:1154` force-quits on unmapped controller buttons. `main_r36s.cpp` must NOT replicate this — unmapped buttons should be ignored, not exit. This is a table-stakes usability fix, not a feature. Complexity: L | Depends: R36S button map | In Brick: no (Brick inherits the bug pattern).

- **`gamecontrollerdb.txt` entry (optional but recommended)** — The default SDL mapping file at `/opt/system/Tools/PortMaster/gamecontrollerdb.txt` resets on every boot, so a baked-in mapping in `main_r36s.cpp` (or a mapping shipped alongside and loaded at startup) is more reliable than editing the global db. Complexity: L | Depends: R36S button map | In Brick: pattern exists.

### Audio (mostly inherited)

- **ALSA audio output** — dArkOS uses ALSA as the audio driver (Settings → Audio → Audio Driver = "alsa"; PulseAudio is NOT the default and is explicitly discouraged). EKA2L1's `cubeb` backend (`drivers/src/audio/backend/cubeb/audio_cubeb.cpp`, `cubeb_init(&context_, "EKA2L1 Audio Driver", ...)`) must target the ALSA device, not PulseAudio. Verify cubeb picks the right default device on R36S. Complexity: L | Depends: cubeb build | In Brick: yes (cubeb already wired).

### Save / Load State (inherited)

- **Save state + SRM conventions** — EKA2L1 writes saves into its virtual drives (`data/drives/c|e/...`), not next to ROMs. For EmulationStation compatibility this is acceptable (DraStic on ArkOS also uses a dedicated `nds/backup/` folder rather than per-ROM). Document the save location clearly; do NOT try to force per-ROM `.srm` naming — EKA2L1's Symbian FS model doesn't fit it. Complexity: L | Depends: working dir layout | In Brick: yes.

### Exit / Return-to-Menu (NEW behavior)

- **Clean exit to EmulationStation** — On exit (Fn+Start per R36S convention, or a mapped combo), the emulator must terminate cleanly and return control to EmulationStation. The shell wrapper's exit code and the SDL quit event handling in `main_r36s.cpp` must cooperate so ES relaunches cleanly. PortMaster's `gptokeyb` / `pm_finish` pattern is the reference for clean teardown. Complexity: L | Depends: launcher wrapper | In Brick: partial (Brick returns to its own menu, not ES).

### Vertical Handheld / Screen

- **640x480 vertical orientation handling** — R36S panel is 640x480 physically vertical. dArkOS EmulationStation itself renders in the correct orientation via the firmware; the question is whether EKA2L1's SDL2 surface comes up rotated. `size.cfg` (WIDTH HEIGHT) plus the rotation arg in `./native 4 <st> <rotation> <fw>` already exist in the codebase — R36S needs the correct defaults baked in. Note: there are at least 5 R36S panel variants; the dArkOS DeviceType selector handles panel-specific config. Complexity: M | Depends: GLES context init | In Brick: pattern exists (Brick is also vertical, 720x720).

- **TATE mode for N-Gage** — N-Gage was a horizontal device; many games expect landscape. On a vertical R36S screen this means letterboxing or rotation. ArkOS supports per-game TATE/portrait via EmulationStation options — EKA2L1's per-game rotation arg (0/90/180/270) maps onto this. Complexity: M | Depends: orientation handling | In Brick: partial.

### Performance (inherited, tuning is new)

- **Target FPS / playability** — Project definition of done is "5+ N-Gage games playable" (boot + sound + save + no crash), NOT a specific FPS target. RK3326 is the same SoC as Trimui Brick where the port already runs, so baseline performance is inherited. No overclock this round. Complexity: M (verification, not build) | Depends: working build | In Brick: yes.

### Build Target (inherited pattern)

- **`R36S_DARKOS` CMake target** — Add a 4th target alongside `MIYOO_FLIP`/`TRIMUI_BRICK`/Ubuntu, selecting `main_r36s.cpp`/`menu_r36s.cpp` and the GLES/DRM libs. Per PROJECT.md, R36S is closest to Brick (same RK3326, Mali-G31, DRM/GBM), so init from Brick. Must set `-march=armv8-a+crc ... cortex-a53` flags. Complexity: M | Depends: nothing | In Brick: yes (pattern; R36S files are new).

### Power Management Cooperation

- **Don't fight the firmware's power state** — No explicit CPU governor / backlight control this round. The emulator should simply not block suspend when idle and should not peg all cores unnecessarily (dynarmic JIT is single-threaded for the guest). Complexity: L | Depends: nothing | In Brick: yes.

---

## Differentiators (nice to have — makes release clean/competitive)

### Packaging

- **PortMaster-style `.zip` port package** — Package EKA2L1 as a PortMaster-compatible port: a `.zip` containing `EKA2L1.sh` launcher, `port.json` metadata, `README.md`, `screenshot.png` (4:3, min 640x480, gameplay shot), `gameinfo.xml`, `licenses/`, and the `eka2l1/` dir with `native`/`menu`/config/data. Built via PortMaster's `python3 tools/build_release.py`. This makes it discoverable/installable via the PortMaster GUI on ArkOS-family firmware. PortMaster searches `/roms/ports/PortMaster` on ArkOS. Complexity: M | Depends: launcher wrapper, binary placement | In Brick: no.

- **`control.txt` / gptokeyb integration** — Source the PortMaster `control.txt` to get `$sdl_controllerconfig`, `$DEVICE_ARCH`, `$CFW_NAME`, and run gptokeyb for clean exit-hotkey handling. This is the "done right" way to integrate with the broader handheld-ports ecosystem rather than rolling a bespoke launcher. Complexity: M | Depends: PortMaster package | In Brick: no.

- **Self-contained installer script** — A `install.sh` (mirroring dov/r36s-programming's `install-native-emulator.py`) that copies the binary tree, patches `es_systems.cfg`, drops the `gamelist.xml`, and reboots/restarts ES. Reduces install to one command for community users. Complexity: L | Depends: es_systems entry, gamelist.xml | In Brick: no.

### Per-Game Config

- **Per-game config overrides** — EKA2L1 already supports a rotation arg per launch (`./native 4 <st> <rotation> <fw>`); expose this via per-game `.st` metadata or a per-game override file so TATE/landscape games rotate correctly without global config changes. Could ride on ArkOS's per-game EmulationStation config system. Complexity: M | Depends: TATE mode, launcher wrapper | In Brick: partial (rotation arg exists, no per-game override file).

- **Per-game theme/boxart** — Ship a curated N-Gage boxart pack since public scrapers under-cover N-Gage. Tied to the gamelist.xml work but is the differentiator that makes the release feel polished vs. a bare binary. Complexity: M (content work) | Depends: gamelist.xml | In Brick: no.

### N-Gage-Specific

- **Multiple disc / multi-app game support** — Some N-Gage titles ship as multiple SIS packages or app folders. The launcher/menu should handle installing and grouping these. The codebase already has `install_ngage_game` / `install_ng2_game_licenses` (INTEGRATIONS.md) — expose this cleanly in the R36S menu flow. Complexity: M | Depends: menu_r36s.cpp | In Brick: yes (logic), no (R36S UX).

- **N-Gage 1 vs N-Gage 2 install paths** — README documents N-Gage 1 games go in `data/drives/e/system/apps`, N-Gage 2 in `data/drives/c/data/n-gage`. The R36S menu/wrapper should auto-detect or guide the user. Complexity: L | Depends: menu | In Brick: yes (logic).

---

## Anti-Features (NOT this round)

- **Netplay / Bluetooth btnet** — EKA2L1 has optional Bluetooth-over-IP netplay (`btnetplay.12z1.com:35689`, UPnP, proxy discovery). Out of scope: single-player N-Gage is the goal; netplay adds network deps, a central server dependency, and test burden the R36S release cannot carry. Already gated/disabled in Linux builds. Complexity: would be H.

- **J2ME / DRM feature work** — The codebase has a J2ME app list DB (`j2me/src/applist.cpp`) and DRM rights DB (`services/drm/rights/db.cpp`). These exist for broader Symbian/J2ME support but are NOT needed for the 5 N-Gage games target. Do not extend or fix J2ME/DRM this round. (The emulated DRM needed for N-Gage license install already works via `install_ng2_game_licenses` — that path is in scope; new DRM features are not.)

- **Refactoring `main_*.cpp`/`menu_*.cpp` duplication** — ~2400 lines of triplicated code (flagged in ARCHITECTURE.md and CONCERNS.md). Extracting a shared `main_common.cpp` is correct but risks breaking the 3 existing targets with no test hardware. Explicitly deferred to a separate tech-debt phase per PROJECT.md Key Decisions.

- **Cross-compile / CI** — Native build on R36S hardware only this round. Cross-compile toolchain and CI artifacts are a later phase.

- **ArkOS / ROCKNIX / other RK3326 firmware support** — dArkOS only this round. Expanding to upstream ArkOS, AeolusUX/ArkOS-R3XS, or ROCKNIX is post-release if community asks.

- **Overclock / performance tuning** — Ship "playable" before "fast". CPU governor / governor tweaking, GPU clock tuning, dynarmic backend selection tuning all deferred.

- **Security/leak fixes from CONCERNS.md** — OOB read in DSA dirty-rect (`screen.cpp:236-273`), `system()` shell calls in menus, launcher memory leaks. Tracked separately; do not mix into the R36S port. (Only the force-quit-on-unmapped-button bug is in-scope because it directly harms R36S usability and must not be replicated.)

---

## Community Distribution Format

**How dArkOS community releases ship (findings):**

1. **Full firmware images (`.img`)** — dArkOSRE (southoz/dArkOSRE-R36) and the base dArkOS ship as `.img` files flashed to SD. This is for the OS itself, NOT for individual emulator add-ons. EKA2L1 will NOT ship this way.

2. **EmulationStation system entries (primary recommendation for EKA2L1)** — The standard community pattern for adding a standalone emulator to ArkOS/dArkOS: edit `/etc/emulationstation/es_systems.cfg` (back up first; edits can be overwritten by OTA updates), add a `<system>` block, place binaries under `/roms/<system>/`, and ship a `gamelist.xml` + boxart. Distribute as a `.tar.gz` or `.zip` the user extracts into `/roms/` plus an install snippet for `es_systems.cfg`. This is the most native dArkOS integration and what the project should target as the primary release format.

3. **PortMaster `.zip` port packages (secondary / discoverability)** — PortMaster is the cross-CFW port manager (works on ArkOS, AmberELEC, ROCKNIX, etc.). Ports ship as `.zip` packages containing: `Port Name.sh` (launcher, must end `.sh`, capital letters in name), `port.json` (metadata), `README.md`, `screenshot.{jpg,png}` (4:3, min 640x480), `gameinfo.xml` (ES metadata), `licenses/` folder, and the `portname/` dir with the actual executable. Optional `libs.<DEVICE_ARCH>` subfolders for bundled `.so`s. Build via `python3 tools/build_release.py` from the PortMaster-New repo; large files (>90MB) chunked via `build_data.py`. On ArkOS, PortMaster core lives at `/roms/ports/PortMaster`. This is a strong secondary format because it gives GUI install/update/uninstall and cross-firmware reach, but adds the PortMaster runtime dependency.

4. **`.deb` packages** — NOT a community convention on dArkOS. dArkOS is Debian-based but the community does not distribute emulators as `.deb`s; there's no shared apt repo. Avoid.

**Install docs conventions:**
- R36S users access the filesystem over network share (Samba) or by mounting the SD card on a PC (where ROMs appear under `EASYROMS/`).
- Dual-SD setups: OS on card 1, games/ROMs on card 2 (`/roms2/`).
- After editing `es_systems.cfg`, restart EmulationStation (Options menu → "Restart Emulation System") or reboot.
- Firmware/BIOS files conventionally in `/roms/bios/`.

**How existing EKA2L1 handheld releases are distributed (current state):**
- Repo: `aweigit/EKA2L1-MiyooFlip`. Release v1.1 (Jun 2025) supports Trimui Brick + Miyoo Flip.
- NO pre-built binaries / NO `.zip`/`.tar.gz` artifacts documented on the releases page — release is effectively source-build only.
- Install is manual: user builds `native` + `menu`, copies the entire `Emu/NOKIA/` tree (binary, `config.yml`, `keymap.cfg`, `size.cfg`, `data/`, `app/`, `sis/`, `compat/`, `patch/`, `resources/`, `scripts/`) to the device, then runs `./native 0 <rom> <rpkg>` to install firmware and `./menu` to install/launch games.
- Launch: `./native 4 <.st path> <rotation 0/90/180/270> <firmware index>`.
- Games: SIS/SISX in `Emu/NOKIA/app/`; N-Gage 2 in `data/drives/c/data/n-gage`; N-Gage 1 in `data/drives/e/system/apps` (all lowercase). Launch shortcuts (`.st`) in `sis/`.
- No EmulationStation entry, no boxart, no scraper support, no installer script. **This is exactly the gap the R36S dArkOS release must close** to reach "community-distribution-level support."

**Recommended R36S release artifact (synthesis):**
Ship two artifacts:
1. `eka2l1-r36s-darkos-<version>.tar.gz` — contains `/roms/ngage/` tree (binaries + config + data + a `run.sh` wrapper), `/roms/ngage/gamelist.xml`, `/roms/ngage/downloaded_images/` boxart pack, and an `install.sh` that patches `es_systems.cfg` and restarts ES. This is the primary, native dArkOS format.
2. Optionally a PortMaster-compatible `EKA2L1.zip` for cross-firmware reach and GUI install.

---

*Research complete. Cross-check against PROJECT.md Active requirements before scoping the build plan.*
