# Roadmap: EKA2L1-MiyooFlip — R36S dArkOS Port

## Overview

This roadmap traces the journey from a brownfield emulator fork — already ported to Miyoo Flip, Trimui Brick, and x64 Ubuntu — to a community-installable dArkOS release for the R36S handheld (RK3326 aarch64). The path runs: prove the toolchain builds natively on-device, clone the closest-existing target (Trimui Brick) into an R36S binary that boots and fixes the force-quit bug, harden it into something actually playable (input + audio + save + clean exit), wire it into EmulationStation so it launches like a native dArkOS system, validate it against 5+ real N-Gage games on physical hardware, and finally package it (`.tar.gz` + PortMaster `.zip`) so the dArkOS community can install and play. Every phase ships an end-to-end user-visible capability; nothing is "infrastructure only."

## Phases

- [x] **Phase 1: Build Environment** - Get the native R36S toolchain building EKA2L1 from source (swap, deps, FFmpeg, CMake target) — the longest, most fragile step. (completed 2026-07-28)
- [ ] **Phase 2: Boot on R36S** - Scaffold `main_r36s.cpp`/`menu_r36s.cpp` from Trimui Brick, force kmsdrm/alsa, fix the force-quit bug, lock 640×480 — emulator boots, shows a menu, can launch a game.
- [ ] **Phase 3: Playable** - Hardcode R36S input map, get ALSA audio working, verify save/load state, ensure clean exit — a real game can be played with sound and saved progress.
- [ ] **Phase 4: dArkOS Integration** - EmulationStation entry, `/roms/ngage/` binary tree, `run.sh` wrapper, `gamelist.xml` + curated boxart — launches from ES like a native dArkOS system.
- [ ] **Phase 5: Validation** - Test 5+ N-Gage games on physical R36S hardware, verify playable performance — the Definition of Done is met on real metal.
- [ ] **Phase 6: Release** - Package `.tar.gz` + `install.sh` and PortMaster `.zip` + community README — anyone in the dArkOS community can install and play.

## Phase Details

### Phase 1: Build Environment

**Goal**: A clean native build of EKA2L1 on the physical R36S — toolchain proven, submodules present, the new `R36S_DARKOS` CMake target produces a (stubbed) `native` + `menu` binary. This is the de-risk gate: no R36S-specific code yet, just "does the brownfield fork build here at all."
**Mode**: mvp
**Depends on**: Nothing (first phase)
**Requirements**: BUILD-01, BUILD-02, BUILD-03
**Success Criteria** (what must be TRUE):

  1. On the physical R36S, `g++ --version` reports ≥ 12 and `cat /etc/os-release` confirms dArkOS (Debian Trixie).
  2. A 4GB swap file is active and `cmake` + all dev libraries (`libsdl2-dev`, `libsdl2-ttf-dev`, `libgles2-mesa-dev`, `libegl1-mesa-dev`, `libdrm-dev`, `libgbm-dev`, `libsqlite3-dev`, `libyaml-cpp-dev`) install cleanly via `apt`.
  3. FFmpeg is hand-built for aarch64 and the hardcoded `/usr/lib-flip` path is fixed/parameterized so the link stage no longer fails late.
  4. `cmake -DR36S_DARKOS=ON` configures and builds `native` + `menu` binaries (stubbed `main_r36s.cpp`), using `EGL`+`GLESv2` (Trimui Brick pattern) with `-march=armv8-a+crc -mtune=cortex-a53`.

**Plans**: 3 plans

Plans:

- [ ] `01-01-PLAN.md` — Provision R36S: swap, apt dev packages, compiler verify, submodule init (BUILD-01)
- [ ] `01-02-PLAN.md` — Create `linux_r36s-build.sh`, fix hardcoded `CUSTOM_LINK_PATH`, build FFmpeg aarch64 static libs on-device (BUILD-02)
- [ ] `01-03-PLAN.md` — Add `R36S_DARKOS` CMake target (4 CMake files), stub `main_r36s.cpp`/`menu_r36s.cpp`, create `build_r36s.sh`, build and verify `native` + `menu` binaries (BUILD-03)

### Phase 2: Boot on R36S

**Goal**: The R36S boots the emulator end-to-end — copy `main_trimuiBrick.cpp`/`menu_trimuiBrick.cpp` into R36S variants, force `SDL_VIDEODRIVER=kmsdrm`/`SDL_AUDIODRIVER=alsa`, fix the force-quit `default:` bug, lock the screen to 640×480. A user running `./native` sees the menu, can navigate it, and can launch a game (input/audio/orientation may still be imperfect).
**Mode**: mvp
**Depends on**: Phase 1
**Requirements**: PORT-01, PORT-02, PORT-04
**Success Criteria** (what must be TRUE):

  1. Running `./native` on the R36S produces a visible SDL window at 640×480 via the kmsdrm backend (not a black screen, not a crash).
  2. The game-selection menu (`menu_r36s.cpp`) renders with readable fonts at 640×480 and a game can be launched from it.
  3. Pressing an unmapped/unknown button (e.g. mashing Fn) does NOT force-quit the emulator — the `default:` case is a no-op, explicitly NOT replicating `main_mflip.cpp:1154` / `main_trimuiBrick.cpp:1110-1114`.
  4. The screen orientation is correct as driven by the OS (`mipi-panel.dtbo`); the in-app `emu_Emulator_rotate()` hotkey still toggles per-game portrait rotation.

**Plans**: TBD

Plans:

- [ ] 02-01: Copy `main_trimuiBrick.cpp` → `main_r36s.cpp` with surgical edits — force kmsdrm/alsa, fix force-quit `default:` to no-op, default 640×480, drop Miyoo-Flip Guide button remap (PORT-01)
- [ ] 02-02: Copy `menu_trimuiBrick.cpp` → `menu_r36s.cpp` — 640×480 window, font sizing, ship `MiSans-Normal.ttf` for CJK glyphs (PORT-02)
- [ ] 02-03: Configure screen — `size.cfg` defaults 640×480, verify OS-level rotation, confirm in-app `emu_Emulator_rotate()` hotkey works for portrait N-Gage titles (PORT-04)

### Phase 3: Playable

**Goal**: A game is actually playable — R36S joystick/axis map hardcoded, ALSA audio coming out of the speaker, save/load state persists, and an exit combo returns cleanly without crashing. This is the phase where "boots" becomes "I can play."
**Mode**: mvp
**Depends on**: Phase 2
**Requirements**: PORT-03, DARKOS-04, DARKOS-05, DARKOS-06
**Success Criteria** (what must be TRUE):

  1. D-pad, ABXY, L1/R1 (and L2/R2), Start/Select, and both analog sticks all map to in-game actions per the documented R36S SDL indices; a game is controllable (including an exit combo like Fn+Start).
  2. Audio plays from the R36S speaker during gameplay via the ALSA/cubeb backend (NOT PulseAudio), at audible volume without dropouts severe enough to ruin play.
  3. Save/load state works: progress saved into `data/drives/c|e/...` (Symbian FS model, not per-ROM `.srm`) survives a full R36S power cycle.
  4. The exit combo terminates the emulator cleanly — no hang, no leftover DRM master, no corrupt save; a relaunch works without a reboot.

**Plans**: TBD

Plans:

- [ ] 03-01: Hardcode R36S SDL joystick button/axis indices into `main_r36s.cpp` (B=0/A=1/X=2/Y=3/L1=4/R1=5/L2=6/R2=2/Dpad 8-11/Select=12/Start=13/Fn=16; axes 0/1=L, 2/3=R), wire exit combo (PORT-03)
- [ ] 03-02: Verify ALSA/cubeb audio output on the R36S speaker during gameplay (DARKOS-04)
- [ ] 03-03: Verify Symbian-FS save/load state persists across reboot; document save location (DARKOS-05)
- [ ] 03-04: Verify clean exit via combo returns control cleanly with no hang/corruption; re-launch works (DARKOS-06)

### Phase 4: dArkOS Integration

**Goal**: EKA2L1 launches from EmulationStation like a native dArkOS system — an `<ngage>` entry in `es_systems.cfg`, the binary tree under `/roms/ngage/`, a `run.sh` wrapper translating `%ROM%`, and curated `gamelist.xml` + boxart. A user picking "Nokia N-Gage" from the dArkOS UI gets the game list with art and launches straight in.
**Mode**: mvp
**Depends on**: Phase 3
**Requirements**: DARKOS-01, DARKOS-02, DARKOS-03
**Success Criteria** (what must be TRUE):

  1. EmulationStation shows a "Nokia N-Gage" system populated with 5+ games (with boxart) under `/roms/ngage/`; selecting a game runs it.
  2. The `run.sh` wrapper correctly translates `%BASENAME%`/`%ROM%` into `./native 4 "<path.st>" <rotation> <fw index>`, `cd`s to the data dir, and returns control to ES on exit without crashing ES.
  3. `gamelist.xml` + boxart render in the ES theme, and the `/roms/ngage/` tree (binaries, `config.yml`, `keymap.cfg`, `size.cfg`, `data/`) is correctly placed and executable as user `ark`.

**Plans**: TBD

Plans:

- [ ] 04-01: Patch `/etc/emulationstation/es_systems.cfg` with the `<ngage>` system block (back up first) (DARKOS-01)
- [ ] 04-02: Lay out `/roms/ngage/` binary tree + `run.sh` wrapper, `chmod +x`, verify `ark` user permissions (DARKOS-02)
- [ ] 04-03: Author `gamelist.xml` + curate boxart pack for 5+ target N-Gage games (DARKOS-03)

### Phase 5: Validation

**Goal**: The Definition of Done is met on real metal — at least 5 popular N-Gage games boot and are playable on the physical R36S (sound + save + no crash in 10 min of play), and performance is "playable" (no severe stutter/input drop). This is where claims become evidence.
**Mode**: mvp
**Depends on**: Phase 4
**Requirements**: VAL-01, VAL-02
**Success Criteria** (what must be TRUE):

  1. At least 5 popular N-Gage games (e.g. Snake, Asphalt Urban GT, System Rush, Mile High Pinball, Path of a Ninja — or equivalents) each boot, produce sound, accept input, and run without crashing for ≥ 10 minutes of real play on the physical R36S.
  2. For each validated game, save/load state works and persists across a reboot.
  3. Gameplay is "playable" — no hard FPS target, but no severe stutter or input drops that prevent normal play (dynarmic JIT is AArch64-native, so this is CPU-bound, not arch-bound).

**Plans**: TBD

Plans:

- [ ] 05-01: Run 5+ N-Gage target games through the boot/play/save/crash matrix on physical R36S hardware (VAL-01)
- [ ] 05-02: Assess playable performance — stutter/input-drop sweep across the validated set (VAL-02)

### Phase 6: Release

**Goal**: The community can install and play. Ship a primary `eka2l1-r36s-darkos-<version>.tar.gz` with `install.sh`, a secondary PortMaster-compatible `EKA2L1.zip` for cross-firmware reach, and a step-by-step README written for newcomers to cross-platform C++ builds.
**Mode**: mvp
**Depends on**: Phase 5
**Requirements**: REL-01, REL-02, REL-03
**Success Criteria** (what must be TRUE):

  1. `eka2l1-r36s-darkos-<version>.tar.gz` extracts and `./install.sh` patches `es_systems.cfg`, lays out `/roms/ngage/`, restarts ES — a fresh dArkOS R36S reaches a playable game with no manual CMake.
  2. PortMaster-compatible `EKA2L1.zip` (`EKA2L1.sh` launcher, `port.json`, `README.md`, `screenshot.png` 4:3 ≥640×480, `gameinfo.xml`, `licenses/`, `eka2l1/` dir) installs via the PortManager GUI.
  3. The community README walks a newcomer through hardware/firmware requirements, copying the package to the R36S, running `install.sh`, placing BIOS/ROMs/firmware in the right dirs, troubleshooting common build errors, and reporting issues.

**Plans**: TBD

Plans:

- [ ] 06-01: Build primary `eka2l1-r36s-darkos-<version>.tar.gz` + `install.sh` (patches ES, restarts) (REL-01)
- [ ] 06-02: Build PortMaster-compatible `EKA2L1.zip` with launcher/metadata/screenshot/licenses (REL-02)
- [ ] 06-03: Author the community README (hardware/firmware, install, BIOS/ROM placement, troubleshooting, issue reporting) (REL-03)

## Progress

**Execution Order:**
Phases execute in numeric order: 1 → 2 → 3 → 4 → 5 → 6

| Phase | Plans Complete | Status | Completed |
|-------|----------------|--------|-----------|
| 1. Build Environment | 3/3 | Complete    | 2026-07-28 |
| 2. Boot on R36S | 0/3 | Not started | - |
| 3. Playable | 0/4 | Not started | - |
| 4. dArkOS Integration | 0/3 | Not started | - |
| 5. Validation | 0/2 | Not started | - |
| 6. Release | 0/3 | Not started | - |

---
*Roadmap created: 2026-07-27*
*Mode: mvp (vertical MVP — every phase ships end-to-end capability)*
*Granularity: standard (6 phases)*
*Requirements coverage: 18/18 v1 (100%)*
