# Walking Skeleton — EKA2L1-MiyooFlip R36S dArkOS Port

**Phase:** 1 — Build Environment
**Generated:** 2026-07-27

## Capability Proven End-to-End

A developer can run `./build_r36s.sh` on a fresh dArkOS R36S and it produces `native` and `menu` binaries that execute and return 0, proving the full build pipeline (swap → apt → submodules → FFmpeg → CMake → make → binary) works end-to-end on the physical device.

## Architectural Decisions

| Decision | Choice | Rationale |
|---|---|---|
| GLES stack | `EGL` + `GLESv2` (Trimui Brick pattern) | Same SoC (RK3326/Mali-G31) as Trimui Brick, proven working, lowest risk. NOT `mali` + `drm` (Miyoo Flip pattern) — that path requires DRM/GBM init code rewrite. Per D-04. |
| Build method | Native on-device (gcc/g++) | User has physical R36S; no cross-toolchain needed. Cross-compile deferred to v2 (REFAC-03). Per D-02/D-03. |
| Automation | `build_r36s.sh` in repo root | One command handles swap, apt, submodules, FFmpeg, CMake, make. Logs to `build_r36s.log`. Per D-07/D-08. |
| Target pattern | CMake `elseif(R36S_DARKOS)` | Follows the existing per-target selection pattern (`MIYOO_FLIP` / `TRIMUI_BRICK`). No source-level `#ifdef`s needed. Per D-11. |
| Compiler flags | `-march=armv8-a+crc -mcpu=cortex-a53 -mtune=cortex-a53` | Same as Trimui Brick (same Cortex-A53 cores). `-Ofast` for performance. Per D-12. |
| SDL video driver | `kmsdrm` via compile definition | Baked at build time to prevent X11/wayland fallback at runtime. Per D-05. |
| SDL audio driver | Runtime auto-detection | cubeb backend auto-detects ALSA/PulseAudio. No compile-time override. Per D-06. |
| FFmpeg path | `/usr/lib/aarch64-linux-gnu` | dArkOS standard Debian library path. Replaces hardcoded `/usr/lib-flip`. Per D-01. |

## Stack Touched in Phase 1

- [x] Project scaffold (CMake 3.8+, existing repo with 42 submodules)
- [x] Build system (new `R36S_DARKOS` CMake target in 4 files)
- [x] One real build path (native on-device, not cross-compile)
- [x] Binary execution verification (`native` and `menu` stubs run and return 0)
- [x] Automation script (`build_r36s.sh`)
- [x] Prebuilt dependency (FFmpeg aarch64 static libs)

## Out of Scope (Deferred to Later Slices)

- R36S-specific input mapping (D-pad, ABXY, analog sticks, exit combo) — Phase 2 (PORT-03)
- Audio ALSA implementation and verification — Phase 3 (DARKOS-04)
- Screen orientation / rotation handling — Phase 2 (PORT-04)
- EmulationStation integration (`es_systems.cfg`, `run.sh`) — Phase 4 (DARKOS-01/02)
- Game validation (5+ N-Gage titles on real hardware) — Phase 5 (VAL-01/02)
- Release packaging (`.tar.gz`, PortMaster `.zip`) — Phase 6 (REL-01/02/03)
- Mali+DRM GPU path optimization — deferred indefinitely
- `config.yml` runtime audio backend selection — Phase 3
- Cross-compile toolchain / CI build — v2 (REFAC-03)
- Refactor duplicate `main_*.cpp`/`menu_*.cpp` code (~2400 lines) — v2 (REFAC-01)
- Fix security bugs (OOB read, `system()` calls, launcher leaks) — v2 (REFAC-02)

## Subsequent Slice Plan

Each later phase adds one vertical slice on top of this skeleton without altering its architectural decisions:

- **Phase 2: Boot on R36S** — Copy `main_trimuiBrick.cpp`/`menu_trimuiBrick.cpp` into `main_r36s.cpp`/`menu_r36s.cpp` (replacing stubs), force `SDL_VIDEODRIVER=kmsdrm`/`SDL_AUDIODRIVER=alsa`, fix force-quit `default:` bug to no-op, lock 640×480. Emulator boots, shows menu, can launch a game.
- **Phase 3: Playable** — Hardcode R36S SDL joystick button/axis map, verify ALSA audio output, verify save/load state persists across reboot, ensure clean exit via combo.
- **Phase 4: dArkOS Integration** — EmulationStation `<ngage>` system entry, `/roms/ngage/` binary tree, `run.sh` wrapper, `gamelist.xml` + curated boxart.
- **Phase 5: Validation** — Test 5+ N-Gage games on physical R36S hardware: boot, sound, input, save, 10-minute stability.
- **Phase 6: Release** — `eka2l1-r36s-darkos-<version>.tar.gz` + `install.sh`, PortMaster-compatible `EKA2L1.zip`, community README.
