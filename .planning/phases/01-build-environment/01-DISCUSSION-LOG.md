# Phase 1: Build Environment - Discussion Log

> **Audit trail only.** Do not use as input to planning, research, or execution agents.
> Decisions are captured in CONTEXT.md — this log preserves the alternatives considered.

**Date:** 2026-07-27
**Phase:** 1-Build Environment
**Areas discussed:** FFmpeg + Link Path Fix, GLES Library Stack, On-Device Build Automation, Stub Strategy

---

## FFmpeg + Link Path Fix

| Option | Description | Selected |
|--------|-------------|----------|
| CMake default per target | Add `if(R36S_DARKOS) set(CUSTOM_LINK_PATH "/usr/lib/aarch64-linux-gnu" CACHE STRING ...)` in CMakeLists.txt — hardcoded default, user can override | ✓ |
| Script + CMake parameter | Parameterize `linux_aarch64-build.sh` to accept `$1` as `CUSTOM_LINK_PATH`; also update CMake to not fatal-error when target sets its own default | |

**User's choice:** CMake default per target
**Notes:** The hardcoded `/usr/lib-flip` in `linux_aarch64-build.sh` and CMake `CUSTOM_LINK_PATH` must change for R36S. User prefers CMake to set a sensible default per target rather than parameterizing the build script.

---

| Option | Description | Selected |
|--------|-------------|----------|
| Add prefix/env to script | Modify `linux_aarch64-build.sh` to accept `--prefix` or env var `FFMPEG_PREFIX` | |
| Keep generic path | Build once with generic path, adjust CMake `FindFFmpeg` or link logic | |
| New R36S build script | Create `linux_r36s-build.sh` copied from `linux_aarch64-build.sh` with R36S-specific defaults | ✓ |

**User's choice:** New R36S build script
**Notes:** A separate script avoids risk of breaking Miyoo Flip / Trimui Brick builds. The new script will have `CUSTOM_LINK_PATH="/usr/lib/aarch64-linux-gnu"` replacing `/usr/lib-flip`.

---

| Option | Description | Selected |
|--------|-------------|----------|
| Only in new script | Keep `linux_aarch64-build.sh` unchanged for Miyoo Flip/Trimui Brick | ✓ |
| Fix both scripts | Also parameterize `linux_aarch64-build.sh` to accept override path | |

**User's choice:** Only in new script
**Notes:** User wants to minimize changes to existing working scripts.

---

| Option | Description | Selected |
|--------|-------------|----------|
| FFmpeg first, then CMake | Build FFmpeg on-device first, then run CMake with resulting path. Document exact sequence in README | ✓ |
| CMake error + manual build | Modify CMake to check if FFmpeg prebuilts exist and emit helpful error telling user to run build script first | |

**User's choice:** FFmpeg first, then CMake
**Notes:** Existing pattern in REQUIREMENTS.md BUILD-02. Document exact sequence.

---

## GLES Library Stack

| Option | Description | Selected |
|--------|-------------|----------|
| EGL + GLESv2 (Trimui pattern) | Same as Trimui Brick: link `EGL` + `GLESv2`, use standard Mesa GLES2 headers. SDL2 video driver `kmsdrm` via env var. Lowest risk — proven on RK3326. | ✓ |
| Mali + DRM (Miyoo pattern) | Same as Miyoo Flip: link `mali` + `drm` via libdrm/libgbm directly. Better performance potential but requires DRM init code. Higher risk. | |
| EGL now, Mali later | Use EGL+GLESv2 for CMake target now, keep door open to switch to Mali+DRM in later optimization phase | |

**User's choice:** EGL + GLESv2 (Trimui pattern)
**Notes:** R36S has Mali-G31 with DRM/GBM support, but EGL+GLESv2 is simpler and already proven on the same SoC (Trimui Brick). Reversibility: costly to switch later (requires rewriting main_r36s.cpp DRM/GBM init code).

---

| Option | Description | Selected |
|--------|-------------|----------|
| Compile definition | Add `add_compile_definitions(SDL_VIDEODRIVER=kmsdrm)` in `src/emu/sdl2emu/CMakeLists.txt` when `R36S_DARKOS` is set — bakes driver into binary | ✓ |
| Runtime env var | Set `SDL_VIDEODRIVER=kmsdrm` in `run.sh` wrapper (Phase 4) — keeps binary flexible | |
| Both (CMake + runtime) | Add to CMake but allow runtime override | |

**User's choice:** Compile definition
**Notes:** Baking it into the binary avoids X11/wayland fallback issues. No flexibility loss is expected since dArkOS always uses kmsdrm.

---

| Option | Description | Selected |
|--------|-------------|----------|
| Compile definition (ALSA) | Add `SDL_AUDIODRIVER=alsa` as compile definition in CMake when `R36S_DARKOS` is set | |
| Runtime default / auto | Leave audio driver to runtime default or config; cubeb auto-detects ALSA/PulseAudio | ✓ |
| Runtime env var in wrapper | Set `SDL_AUDIODRIVER=alsa` in `run.sh` wrapper (Phase 4) | |

**User's choice:** Runtime default / auto
**Notes:** cubeb backend auto-detects the best audio backend. dArkOS may have PulseAudio available; forcing ALSA at compile time could limit flexibility.

---

## On-Device Build Automation

| Option | Description | Selected |
|--------|-------------|----------|
| Full automation script | Create `build_r36s.sh` that does everything: swap, deps, submodules, FFmpeg, CMake, make | ✓ |
| Setup only script | Create `setup_r36s.sh` for environment provisioning only; keep actual build manual | |
| Manual README only | Document every step manually in README | |

**User's choice:** Full automation script
**Notes:** User wants a one-command experience for building on R36S.

---

| Option | Description | Selected |
|--------|-------------|----------|
| Auto-create swap | Script checks for 4GB+ swap and creates if missing, warns if RAM+swap < 2GB | ✓ |
| Verify only, warn | Script assumes swap exists; verifies with `free -h` and warns if insufficient | |
| Smart detect | Detects existing swap via `swapon --show`; creates 4GB if none, offers to add more if < 4GB | |

**User's choice:** Auto-create swap
**Notes:** Handles fresh dArkOS installs that may not have swap configured.

---

| Option | Description | Selected |
|--------|-------------|----------|
| Auto-install missing | Script checks each required package and auto-installs missing ones via `apt-get install -y` | ✓ |
| Check and report | Script checks for packages and lists missing, exits with helpful error telling user to run `sudo apt install ...` | |
| Verify only | Script assumes all deps installed; just verifies versions | |

**User's choice:** Auto-install missing
**Notes:** Most one-command experience; requires `sudo` on the device.

---

| Option | Description | Selected |
|--------|-------------|----------|
| Log + stdout | Script pipes all output to `build_r36s.log` plus stdout; saves in repo root; prints last 50 lines on failure | ✓ |
| Stdout only | Just prints to stdout/stderr; no log file | |
| Summary log only | Captures summary log (timestamps, flags, exit code, binary sizes) but full output goes to stdout | |

**User's choice:** Log + stdout
**Notes:** Live progress visible + log file for post-failure analysis.

---

## Stub Strategy

| Option | Description | Selected |
|--------|-------------|----------|
| Minimal empty main | `int main(int argc, char** argv) { return 0; }` — just enough to compile and link | ✓ |
| Copy Trimui Brick main | Copy `main_trimuiBrick.cpp` wholesale; binary actually tries to init SDL and run | |
| Struct-only stub | Copy `main_trimuiBrick.cpp` but comment out everything inside `main()` except return 0 | |

**User's choice:** Minimal empty main
**Notes:** Phase 2 will replace the stub with a proper copy from Trimui Brick. Minimal stubs minimize Phase 1 risk.

---

| Option | Description | Selected |
|--------|-------------|----------|
| Minimal empty main | Same as main stub — minimal return 0 for menu binary compilation | ✓ |
| Copy Trimui Brick menu | Copy `menu_trimuiBrick.cpp` wholesale; menu binary actually tries to init SDL2_ttf and render UI | |

**User's choice:** Minimal empty main
**Notes:** Phase 2 will replace with proper menu implementation.

---

| Option | Description | Selected |
|--------|-------------|----------|
| After TRIMUI_BRICK block | Add `elseif(R36S_DARKOS)` right after TRIMUI_BRICK block | ✓ |
| At end (after else) | Add after the `else()` (Ubuntu) block | |
| Refactor ordering | Refactor CMakeLists.txt to single elseif chain with clear ordering | |

**User's choice:** After TRIMUI_BRICK block
**Notes:** Natural extension of existing target ordering.

---

| Option | Description | Selected |
|--------|-------------|----------|
| Add now with ARM flags | Add `elseif(R36S_DARKOS)` with `-march=armv8-a+crc -mcpu=cortex-a53 -mtune=cortex-a53` (same as Trimui Brick) | ✓ |
| Leave for Phase 2 | Only add target selection in SDL2emu CMakeLists.txt; leave root CMake flags for Phase 2 | |

**User's choice:** Add now with ARM flags
**Notes:** Ensures stub binary compiles with correct ARM flags now; Phase 2 doesn't need to touch root CMake.

---

## Claude's Discretion

No "you decide" responses were given — all decisions were user-selected.

## Deferred Ideas

- Switching from EGL+GLESv2 to Mali+DRM for GPU performance optimization — deferred to Phase 3 or tech-debt phase
- `config.yml` runtime audio backend selection (ALSA vs PulseAudio) — Phase 3 (DARKOS-04)
- Cross-compile toolchain / CI — deferred to v2 (REFAC-03)
- Refactor `main_*.cpp`/`menu_*.cpp` duplicate code — deferred to v2 (REFAC-01)
- Fix security bugs (OOB read, `system()` calls, launcher leaks) — deferred to v2 (REFAC-02)
