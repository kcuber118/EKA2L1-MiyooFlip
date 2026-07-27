# Phase 1: Build Environment — Research

**Research Date:** 2026-07-27
**Question Answered:** What do I need to know to PLAN this phase well?

---

## 1. Exact Requirements This Phase Must Satisfy

| Requirement | ID | What "done" looks like |
|---|---|---|
| Native build env on R36S | BUILD-01 | `g++ --version` >= 12, 4GB swap active, all apt dev packages installed, dArkOS confirmed |
| FFmpeg prebuild + link path fix | BUILD-02 | `linux_r36s-build.sh` produces aarch64 static libs; CMake no longer hardcodes `/usr/lib-flip`; `CUSTOM_LINK_PATH` defaults correctly for R36S |
| CMake target `R36S_DARKOS` | BUILD-03 | `cmake -DR36S_DARKOS=ON -DLINUX_SDL2=ON` configures and builds stubbed `native` + `menu` binaries successfully on R36S |

---

## 2. Files to Modify (Exact List)

### Must Edit (existing files)

1. **`/CMakeLists.txt`** (root)
   - Add `elseif(R36S_DARKOS)` compiler flag block after `TRIMUI_BRICK` block (line 14-15)
   - Add `R36S_DARKOS` default for `CUSTOM_LINK_PATH` (decision D-01: default to `/usr/lib/aarch64-linux-gnu`)
   - Current logic at lines 7-18:
     ```cmake
     if(NOT DEFINED CUSTOM_LINK_PATH)
         message(FATAL_ERROR ...)
     endif()
     if(MIYOO_FLIP) ... elseif(TRIMUI_BRICK) ... else() ... endif()
     ```

2. **`src/emu/sdl2emu/CMakeLists.txt`**
   - Add `elseif(R36S_DARKOS)` in the target-selection `if/elseif` chain (lines 5-17)
   - Select `main_r36s.cpp`, `menu_r36s.cpp`, `GLES2_LIB = EGL GLESv2`
   - Add `add_compile_definitions(SDL_VIDEODRIVER=kmsdrm)` when `R36S_DARKOS` is set (decision D-05)

3. **`src/emu/drivers/CMakeLists.txt`**
   - Add `R36S_DARKOS` to the EGL context selection at lines 134-149
   - R36S uses the same `context_egl_trimuiBrick.cpp` as Trimui Brick (EGL/GLESv2 stack, not Mali/DRM) — decision D-04
   - Current pattern:
     ```cmake
     if(TRIMUI_BRICK) → context_egl_trimuiBrick.cpp
     elseif(MIYOO_FLIP) → context_egl.cpp
     else() → context_egl_ubuntu.cpp
     endif()
     ```
     R36S should fall under the same branch as TRIMUI_BRICK for graphics context, or get its own `elseif(R36S_DARKOS)` that also selects `context_egl_trimuiBrick.cpp`

4. **`src/external/ffmpeg/CMakeLists.txt`**
   - Add `R36S_DARKOS` to the `if (TRIMUI_BRICK OR MIYOO_FLIP)` condition at line 36
   - This ensures FFmpeg links the aarch64 prebuilt static libs (same path `linux/aarch64/lib/...`) for R36S

### Must Create (new files)

5. **`src/external/ffmpeg/linux_r36s-build.sh`** — copy of `linux_aarch64-build.sh`, only change `CUSTOM_LINK_PATH` from `/usr/lib-flip` to `/usr/lib/aarch64-linux-gnu` (decision D-02)

6. **`src/emu/sdl2emu/src/main_r36s.cpp`** — stub: `int main(int argc, char** argv) { return 0; }` (decision D-09)

7. **`src/emu/sdl2emu/src/menu_r36s.cpp`** — stub: `int main(int argc, char** argv) { return 0; }` (decision D-10)

8. **`build_r36s.sh`** (repo root) — automation script per decision D-07

---

## 3. How the Per-Target Selection Pattern Works (Critical for Planning)

The codebase uses a simple CMake `if/elseif` chain to pick source files and link libraries. For every new target, **three files must stay in sync**:

### Pattern A: Root `CMakeLists.txt` — compiler flags
```cmake
if(MIYOO_FLIP)
    add_compile_options(... -march=armv8.2-a+crc+fp16 -mcpu=cortex-a55 ...)
elif(TRIMUI_BRICK)
    add_compile_options(... -march=armv8-a+crc -mcpu=cortex-a53 -mtune=cortex-a53 ...)
else()
    add_compile_options(... -DSDL_VIDEO_DRIVER_X11 ...)
endif()
```

**For R36S:** Add `elseif(R36S_DARKOS)` with the same flags as Trimui Brick:
```cmake
add_compile_options(-fPIC -DSDL_DISABLE_IMMINTRIN_H -march=armv8-a+crc -mcpu=cortex-a53 -mtune=cortex-a53 -Ofast)
```

### Pattern B: `src/emu/sdl2emu/CMakeLists.txt` — main/menu source + GLES libs
```cmake
if(TRIMUI_BRICK)
    set(MAIN_SRC "main_trimuiBrick.cpp")
    set(MENU_SRC "menu_trimuiBrick.cpp")
    set(GLES2_LIB "EGL" "GLESv2")
elif(MIYOO_FLIP)
    ...
else()
    ...
endif()
```

**For R36S:** Add `elseif(R36S_DARKOS)` with `main_r36s.cpp`, `menu_r36s.cpp`, `EGL`+`GLESv2`.

### Pattern C: `src/emu/drivers/CMakeLists.txt` — EGL context backend
```cmake
if(TRIMUI_BRICK)
    target_sources(drivers PRIVATE src/graphics/backend/context_egl_trimuiBrick.cpp ...)
elif(MIYOO_FLIP)
    target_sources(drivers PRIVATE src/graphics/backend/context_egl.cpp ...)
else()
    target_sources(drivers PRIVATE src/graphics/backend/context_egl_ubuntu.cpp ...)
endif()
```

**For R36S:** Add `elseif(R36S_DARKOS)` using `context_egl_trimuiBrick.cpp` (same as Trimui Brick — decision D-04).

### Pattern D: `src/external/ffmpeg/CMakeLists.txt` — prebuilt library path
```cmake
if (TRIMUI_BRICK OR MIYOO_FLIP)
    target_link_libraries(... linux/aarch64/lib/*.a ...)
```

**For R36S:** Change to `if (TRIMUI_BRICK OR MIYOO_FLIP OR R36S_DARKOS)`.

**Key insight for planning:** These four CMake edits are mechanical and follow the same `elseif` pattern. The risk is missing one file, not the complexity of any individual edit. A plan should treat them as a single atomic change set.

---

## 4. FFmpeg Pre-Build: Exact Mechanics

### Existing script (`linux_aarch64-build.sh` — used for Miyoo Flip)
- Hardcodes `CUSTOM_LINK_PATH="/usr/lib-flip"` at line 11
- Cross-compiles with `aarch64-none-linux-gnu-gcc/g++` (lines 110-111)
- Outputs to `src/external/ffmpeg/linux/aarch64/lib/` (prefix `./linux/aarch64` at line 93)
- The prebuilt path `linux/aarch64` is shared between Trimui Brick and Miyoo Flip (both aarch64), so R36S reuses the same output directory

### R36S script (`linux_r36s-build.sh`)
- Copy of `linux_aarch64-build.sh`
- Only change: `CUSTOM_LINK_PATH="/usr/lib/aarch64-linux-gnu"` (dArkOS standard Debian path)
- **On-device build** uses native `gcc/g++`, not cross-compiler — the script currently hardcodes `aarch64-none-linux-gnu-gcc` which is for cross-compilation. On the R36S, the user will be building natively, so the `--cc=` and `--cxx=` lines need to be `gcc` and `g++` (or the script should auto-detect). **This is an open question (see Section 7).**

### Build order dependency
FFmpeg MUST be built before CMake configure (documented in README). The `src/external/ffmpeg/linux/aarch64/lib/*.a` files must exist, or CMake will fail at link time with "cannot find -lavformat" etc.

---

## 5. Stub Source Files: What "Minimal" Means

The stubs (`main_r36s.cpp`, `menu_r36s.cpp`) need only compile and link. They do NOT need to run the emulator. The `native` and `menu` executables are produced by CMake `add_executable()` which includes the source file directly. The stub must satisfy:

- `int main(int argc, char** argv) { return 0; }`
- Any `#include` dependencies that CMake pulls in via `target_include_directories`

Since `native` and `menu` also link against `native-lib` (a STATIC library containing all the real emulator code), the stub `main()` file is a thin wrapper. The real code is in `native-lib`, `native` just adds `src/${MAIN_SRC}` and links `native-lib`. So a stub `main()` that returns 0 is sufficient for the link stage to succeed.

**Same for `menu_r36s.cpp`**: `menu` links `native-lib` + `SDL2_ttf`, but the menu binary's entry point is just the `main()` in the selected `MENU_SRC` file.

---

## 6. Build Automation Script Requirements (Decision D-07)

The `build_r36s.sh` script must handle a fresh dArkOS install that may lack:

1. **Swap** — create 4GB swapfile if missing; warn if RAM+swap < 2GB
2. **Apt packages** — `build-essential cmake libsdl2-dev libsdl2-ttf-dev libgles2-mesa-dev libegl1-mesa-dev libdrm-dev libgbm-dev libsqlite3-dev libyaml-cpp-dev`
3. **Compiler version** — verify `g++ --version` >= 12 (dArkOS Trixie ships GCC 14.2)
4. **Git submodules** — `git submodule update --init --recursive`
5. **FFmpeg** — run `src/external/ffmpeg/linux_r36s-build.sh`
6. **CMake** — configure with `-DR36S_DARKOS=ON -DLINUX_SDL2=ON -DCUSTOM_LINK_PATH=/usr/lib/aarch64-linux-gnu`
7. **Build** — `make native menu`
8. **Logging** — tee everything to `build_r36s.log`; on failure, print last 50 lines

**R36S hardware context for planning:**
- SoC: RK3326 (quad Cortex-A53 @ 1.5GHz, aarch64)
- RAM: typically 1GB — **this is tight for a C++20 build with ~42 submodules**
- The 4GB swap is essential; without it, the linker will OOM on large static libraries
- Native build time estimate: 30–60 minutes first build (per PROJECT.md constraints)
- dArkOS is Debian Trixie-based, so `apt` repositories are standard Debian

---

## 7. Open Questions / Unknowns That Could Block the Plan

### Q1: FFmpeg build script — native vs cross-compile
`linux_aarch64-build.sh` hardcodes `aarch64-none-linux-gnu-gcc` (cross-compiler). For on-device native build, R36S has native `gcc`/`g++`. The script needs to either:
- (a) Auto-detect: if `aarch64-none-linux-gnu-gcc` exists, use it; else use `gcc`
- (b) Create a separate `linux_r36s-native-build.sh` with `gcc`/`g++`
- (c) Parameterize via env vars

**Decision needed in plan:** The simplest approach per D-02 is a copy with `CUSTOM_LINK_PATH` changed, but the compiler lines may also need changing for native build. The README shows cross-compile commands for Miyoo Flip/Trimui Brick (using `aarch64-none-linux-gnu-gcc`), but the user is building **native on R36S** (no cross toolchain). Plan must address this.

### Q2: `CUSTOM_LINK_PATH` default logic
Current root `CMakeLists.txt` does `if(NOT DEFINED CUSTOM_LINK_PATH) FATAL_ERROR`. D-01 says: "set via `if(R36S_DARKOS) set(CUSTOM_LINK_PATH "/usr/lib/aarch64-linux-gnu" CACHE STRING ...)"`. But CMake processes `if(R36S_DARKOS)` **after** the `CUSTOM_LINK_PATH` check at line 7. The plan must decide: move the `CUSTOM_LINK_PATH` default-setting block *before* the fatal-error check, or change the check to allow override.

**Recommended approach:** Set `CUSTOM_LINK_PATH` default before the fatal check:
```cmake
if(R36S_DARKOS AND NOT DEFINED CUSTOM_LINK_PATH)
    set(CUSTOM_LINK_PATH "/usr/lib/aarch64-linux-gnu" CACHE STRING "R36S library path")
endif()
if(NOT DEFINED CUSTOM_LINK_PATH)
    message(FATAL_ERROR ...)
endif()
```

### Q3: `LINUX_SDL2` flag dependency
For all Linux targets, `LINUX_SDL2=ON` is required (adds `src/emu/sdl2emu` subdirectory). The plan must ensure the build script passes both `-DLINUX_SDL2=ON -DR36S_DARKOS=ON`.

### Q4: `R36S_DARKOS` in other CMake locations
A grep shows `TRIMUI_BRICK`/`MIYOO_FLIP` appear in only 4 CMake files (root, sdl2emu, drivers, ffmpeg). No other conditional logic exists. But a planner should verify no other `if(MIYOO_FLIP)` or `if(TRIMUI_BRICK)` exists in `.cpp` source files that might need an R36S equivalent.

**Result of grep:** No `.cpp` files use `#ifdef MIYOO_FLIP` or `#ifdef TRIMUI_BRICK`. The per-target differences are entirely handled at CMake level by selecting different source files. This is good — it means adding R36S is purely a CMake/build change for Phase 1.

### Q5: `libdrm-dev` and `libgbm-dev` necessity for R36S
Decision D-04 says R36S uses EGL+GLESv2 (NOT Mali+DRM). But D-07 lists `libdrm-dev` and `libgbm-dev` in apt packages. Are these needed?

**Answer:** They are likely installed as dependencies of Mesa's EGL/GLESv2 on dArkOS, and the Miyoo Flip path uses them directly. For R36S Phase 1, they are not directly linked (EGL+GLESv2 path), but installing them is harmless and may be needed if we ever switch to Mali+DRM in a future phase. Decision: install them anyway for forward-compatibility, per D-07.

---

## 8. CMake Target Flag Summary

After all edits, the R36S build command will be:
```bash
mkdir -p build && cd build
cmake .. -DLINUX_SDL2=ON \
         -DR36S_DARKOS=ON \
         -DCUSTOM_LINK_PATH=/usr/lib/aarch64-linux-gnu \
         -DCI=OFF \
         -DCMAKE_BUILD_TYPE=Release \
         -DCMAKE_C_COMPILER=gcc \
         -DCMAKE_CXX_COMPILER=g++
make native menu
```

Note: native compiler (`gcc`/`g++`) because this is an on-device build, not cross-compile. The `-march` flags from the `R36S_DARKOS` block will target Cortex-A53 correctly.

---

## 9. Risk Assessment for Planning

| Risk | Likelihood | Impact | Mitigation in plan |
|---|---|---|---|
| OOM during link | High | Build fails | 4GB swap mandatory; script checks RAM+swap |
| Missing apt package on fresh dArkOS | Medium | Build fails early | Script auto-installs all deps; log to file |
| FFmpeg script fails due to native vs cross compiler | Medium | Build blocks at step 1 | Plan should include compiler auto-detection in `linux_r36s-build.sh` |
| CMake `elseif` chain ordering breaks existing targets | Low | Regression on Miyoo/Trimui | Add `R36S_DARKOS` as last `elseif` before `else()`, matching D-11 |
| Missing one of the 4 CMake files | Medium | Link error or wrong backend selected | Plan should list all 4 files as a checklist |

---

## 10. What the Plan Must Contain

Based on this research, a well-formed plan for Phase 1 should include:

1. **Plan 01-01:** Environment provisioning on R36S (swap, apt, verify)
2. **Plan 01-02:** FFmpeg prebuild — create `linux_r36s-build.sh`, handle native compiler, run it on-device
3. **Plan 01-03:** CMake target addition — edit all 4 CMake files + create 2 stub source files
4. **Plan 01-04:** Build automation script `build_r36s.sh`
5. **Plan 01-05:** Verification — run `native` and `menu` stubs, confirm they exist and return 0

Each plan should specify:
- Exact file paths
- Exact diffs or code snippets
- On-device execution commands
- Expected output / success criteria
- Rollback steps (since all decisions are reversible per D-01 through D-12)

---

*Research complete. Ready for planning.*
