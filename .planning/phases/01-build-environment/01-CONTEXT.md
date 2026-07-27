# Phase 1: Build Environment - Context

**Gathered:** 2026-07-27
**Status:** Ready for planning

<domain>
## Phase Boundary

A clean native build of EKA2L1 on the physical R36S — toolchain proven, submodules present, the new `R36S_DARKOS` CMake target produces a (stubbed) `native` + `menu` binary. This is the de-risk gate: no R36S-specific code yet, just "does the brownfield fork build here at all."

In scope: CMake target addition, FFmpeg pre-build for R36S, on-device build script, stub source files, GLES library selection, compiler flags.
Out of scope: R36S-specific input mapping, audio implementation, screen orientation handling, EmulationStation integration, game validation, release packaging.

</domain>

<decisions>
## Implementation Decisions

### FFmpeg + Link Path Fix
- **D-01:** `CUSTOM_LINK_PATH` for R36S defaults to `/usr/lib/aarch64-linux-gnu` — set via `if(R36S_DARKOS) set(CUSTOM_LINK_PATH "/usr/lib/aarch64-linux-gnu" CACHE STRING "R36S library path")` in root `CMakeLists.txt`. User can override with `-DCUSTOM_LINK_PATH=...` at configure time. — **Reversibility:** reversible
- **D-02:** FFmpeg pre-build for R36S: create a new `src/external/ffmpeg/linux_r36s-build.sh` copied from `linux_aarch64-build.sh` with `CUSTOM_LINK_PATH="/usr/lib/aarch64-linux-gnu"` (replacing hardcoded `/usr/lib-flip`). The existing `linux_aarch64-build.sh` remains unchanged for Miyoo Flip/Trimui Brick. — **Reversibility:** reversible
- **D-03:** Build order: FFmpeg first (run `linux_r36s-build.sh` on-device), then CMake configure with the resulting prebuilt path. Document exact sequence in README. — **Reversibility:** reversible

### GLES Library Stack
- **D-04:** R36S uses `EGL` + `GLESv2` (Trimui Brick pattern), NOT `mali` + `drm` (Miyoo Flip pattern). Same SoC (RK3326/Mali-G31), proven working, lowest risk. — **Reversibility:** costly — switching to Mali+DRM later requires rewriting `main_r36s.cpp` DRM/GBM init code and changing CMake target libs.
- **D-05:** `SDL_VIDEODRIVER=kmsdrm` is baked as a compile definition via `add_compile_definitions(SDL_VIDEODRIVER=kmsdrm)` in `src/emu/sdl2emu/CMakeLists.txt` when `R36S_DARKOS` is set. This avoids X11/wayland fallback at runtime. — **Reversibility:** reversible
- **D-06:** SDL audio driver is left to runtime default / auto-detection. cubeb backend auto-detects ALSA/PulseAudio. No compile-time audio driver override. — **Reversibility:** reversible

### On-Device Build Automation
- **D-07:** Create `build_r36s.sh` in repo root — a full automation script that: (1) auto-creates 4GB swap if missing (warns if RAM+swap < 2GB), (2) auto-installs missing apt packages (`build-essential`, `cmake`, `libsdl2-dev`, `libsdl2-ttf-dev`, `libgles2-mesa-dev`, `libegl1-mesa-dev`, `libdrm-dev`, `libgbm-dev`, `libsqlite3-dev`, `libyaml-cpp-dev`), (3) verifies `g++ --version` ≥ 12, (4) initializes git submodules, (5) builds FFmpeg via `linux_r36s-build.sh`, (6) configures CMake with `R36S_DARKOS=ON`, (7) builds `native` + `menu`. — **Reversibility:** reversible
- **D-08:** Build script logs everything to `build_r36s.log` (repo root) while also printing to stdout. On failure, prints last 50 lines of log and suggests checking the full file. — **Reversibility:** reversible

### Stub Strategy
- **D-09:** `main_r36s.cpp` is a minimal stub: `int main(int argc, char** argv) { return 0; }` — just enough to compile and link the `native` binary. Phase 2 will replace with a copy of `main_trimuiBrick.cpp`. — **Reversibility:** reversible
- **D-10:** `menu_r36s.cpp` is a minimal stub: `int main(int argc, char** argv) { return 0; }` — just enough to compile and link the `menu` binary. Phase 2 will replace with a copy of `menu_trimuiBrick.cpp`. — **Reversibility:** reversible
- **D-11:** `R36S_DARKOS` target block in `src/emu/sdl2emu/CMakeLists.txt` is added after the `TRIMUI_BRICK` block: `elseif(R36S_DARKOS)` selecting `main_r36s.cpp`, `menu_r36s.cpp`, `GLES2_LIB = EGL + GLESv2`. — **Reversibility:** costly — reordering target blocks later risks breaking existing builds.
- **D-12:** Root `CMakeLists.txt` adds `elseif(R36S_DARKOS)` with compiler flags `-march=armv8-a+crc -mcpu=cortex-a53 -mtune=cortex-a53` (same as Trimui Brick). This is done now so the stub binary compiles with correct ARM flags. — **Reversibility:** reversible

### Claude's Discretion
- No "you decide" responses were given — all decisions were user-selected.

</decisions>

<canonical_refs>
## Canonical References

**Downstream agents MUST read these before planning or implementing.**

### Project & Requirements
- `.planning/PROJECT.md` — Core value, constraints, key decisions, hardware specs (RK3326, Mali-G31, 640×480), dArkOS context
- `.planning/REQUIREMENTS.md` — BUILD-01, BUILD-02, BUILD-03 requirements mapped to this phase
- `.planning/ROADMAP.md` — Phase 1 goal, success criteria, plan breakdown (01-01, 01-02, 01-03)
- `.planning/STATE.md` — Current phase tracking

### Codebase Maps
- `.planning/codebase/STACK.md` — CMake options (`MIYOO_FLIP`, `TRIMUI_BRICK`, `CUSTOM_LINK_PATH`), SDL2/GLES stack, FFmpeg prebuild requirement
- `.planning/codebase/ARCHITECTURE.md` — Per-target `main_*.cpp`/`menu_*.cpp` pattern, Pimpl facade, thread model
- `.planning/codebase/INTEGRATIONS.md` — Audio (cubeb/ALSA), GPU (EGL/GLES2 vs Mali/DRM), build artifacts

### Key Source Files
- `CMakeLists.txt` — Root CMake with `CUSTOM_LINK_PATH` fatal-error and compiler flags per target
- `src/emu/sdl2emu/CMakeLists.txt` — Per-target source/lib selection (`TRIMUI_BRICK` → `main_trimuiBrick.cpp` + `EGL`/`GLESv2`)
- `src/external/ffmpeg/linux_aarch64-build.sh` — Existing FFmpeg build script (to copy for R36S)
- `src/emu/sdl2emu/src/main_trimuiBrick.cpp` — Source template for Phase 2 `main_r36s.cpp`
- `src/emu/sdl2emu/src/menu_trimuiBrick.cpp` — Source template for Phase 2 `menu_r36s.cpp`

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `src/emu/sdl2emu/CMakeLists.txt` — The per-target selection pattern (`TRIMUI_BRICK` / `MIYOO_FLIP`) is the exact pattern to replicate for `R36S_DARKOS`
- `src/external/ffmpeg/linux_aarch64-build.sh` — Copy this for `linux_r36s-build.sh`, only changing `CUSTOM_LINK_PATH`
- `CMakeLists.txt` compiler flags — Copy the `TRIMUI_BRICK` block for `R36S_DARKOS` flags

### Established Patterns
- **Per-target source selection:** CMake `if()`/`elseif()` chain picks `main_*.cpp` and `menu_*.cpp` plus GLES libs. This is the pattern for adding target #4.
- **Prebuild-first FFmpeg:** FFmpeg static libs must exist before CMake configure. `linux_*-build.sh` scripts handle this.
- **Minimal stub → full implementation:** Phase 1 creates empty stubs; Phase 2 copies from the nearest existing target (Trimui Brick for R36S).

### Integration Points
- Root `CMakeLists.txt` lines 7-21: `CUSTOM_LINK_PATH` validation + `link_directories` + `CMAKE_EXE_LINKER_FLAGS`. The `R36S_DARKOS` block should set a sensible default here.
- `src/emu/sdl2emu/CMakeLists.txt` lines 5-17: target selection block. Add `R36S_DARKOS` here.

</code_context>

<specifics>
## Specific Ideas

- Build script should handle fresh dArkOS installs that may lack swap and dev packages
- `g++ --version` must report ≥ 12 (dArkOS Trixie has GCC 14.2)
- Compile definition `SDL_VIDEODRIVER=kmsdrm` prevents X11/wayland fallback on R36S
- The user is new to cross-platform C++ build — README needs to be detailed and step-by-step

</specifics>

<deferred>
## Deferred Ideas

- Switching from EGL+GLESv2 to Mali+DRM for GPU performance optimization — deferred to Phase 3 or a dedicated tech-debt phase
- `config.yml` runtime audio backend selection (ALSA vs PulseAudio) — Phase 3 (DARKOS-04)
- Cross-compile toolchain / CI — deferred to v2 (REFAC-03)
- Refactor `main_*.cpp`/`menu_*.cpp` duplicate code — deferred to v2 (REFAC-01)
- Fix security bugs (OOB read, `system()` calls, launcher leaks) — deferred to v2 (REFAC-02)

### Reviewed Todos (not folded)
- No todo matches for this phase.

</deferred>

---

*Phase: 1-Build Environment*
*Context gathered: 2026-07-27*
