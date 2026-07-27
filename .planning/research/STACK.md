# Stack Research: R36S dArkOS Port

**Research Date:** 2026-07-27
**Researcher:** ZCode research agent (web-verified)
**Subject:** Tech stack for porting EKA2L1 (C++20) to R36S handheld running dArkOS

## Summary

dArkOS is a **Debian Trixie (Debian 13 testing/2025)** fork of ArkOS for RK3326/RK3566 handhelds, and it ships a toolchain that is *dramatically newer* than original ArkOS (Ubuntu 19.10): **GCC 14.2, CMake 3.31.6**, both installable via stock `apt`. This fully satisfies EKA2L1's hard requirements (C++20, CMake ≥3.8) for **native on-device builds** — no cross-compile, no manual toolchain bring-up. The graphics stack is Mali-G31 backed by the ARM proprietary `libmali-bifrost-g31-rxp0-gbm.so` blob with Mesa EGL/GLESv2 dev headers, which means **the Trimui Brick pattern (`EGL`+`GLESv2`) is the correct clone source for R36S**, not the Miyoo Flip `mali`+`drm` pattern. The single biggest practical constraint is the 1GB RAM / quad A53 — expect multi-hour native builds and use a swap file.

## Toolchain

### Native build toolchain on dArkOS

**dArkOS base:** Debian Trixie (2025). This is the single most important fact. Original ArkOS is Ubuntu 19.10 (EOL, GCC 9, CMake 3.13). dArkOS is *not* ArkOS — it is a from-scratch Debian port by the same author (christianhaitian). `apt` is the package manager, ~64,000 packages available. **Confidence: High.**

Verified default versions on Debian Trixie aarch64 (these are what `apt install` gives you on dArkOS without any pinning):

| Tool | Trixie version | Source | Confidence |
|------|----------------|--------|------------|
| **gcc / g++** | **14.2.0-19** (default `gcc` → `gcc-14`) | packages.debian.org/trixie/gcc-14 | High |
| **cmake** | **3.31.6-2** | packages.debian.org/trixie/cmake | High (fetched package page directly) |
| **build-essential** | pulls gcc-14, g++-14, make, libc6-dev | Debian metapackage | High |
| **make** | GNU make 4.3 | Debian core | High |
| **ninja-build** | available (1.11+) | Trixie repo | High |
| **pkg-config** | available | Trixie repo | High |
| **python3** | 3.13 (Trixie default) | packages.debian.org | High |
| **git** | available | Trixie repo | High |
| **ccache** | 4.x available | Trixie repo | High |

**C++20 verdict: GCC 14 has complete, robust C++20 support** (concepts, ranges, modules, `<format>`, std::span, all of it). EKA2L1's root `CMakeLists.txt` comment recommends "Clang 14 or newer" — GCC 14 *exceeds* this. CMake 3.31 is far above the 3.8 floor. **The toolchain alone will not block the build.** Confidence: High.

**Important nuance:** The R36S commonly ships with *original ArkOS* (Ubuntu 19.10, GCC 9). GCC 9 has *partial* C++20 (no `<format>`, no `std::ranges` in usable form, concepts limited). **If the user's device is on ArkOS (not dArkOS), the build will fail on C++20 features.** The project scope explicitly targets dArkOS only, so this is acceptable — but verify the user is actually running dArkOS (`cat /etc/os-release`) before assuming the toolchain. Confidence on this warning: High.

## Dependencies

All EKA2L1 third-party code is vendored as git submodules (`src/external/`, 42 entries) — there is no package.json/conan/vcpkg. The only "dev dependencies" are the **platform graphics/audio/input libs** and a few build helpers. On dArkOS they split into three buckets:

### Pre-installed on dArkOS (no apt needed) — Confidence: Medium-High

| Lib | Location on dArkOS | Notes |
|-----|--------------------|-------|
| `libmali-bifrost-g31-rxp0-gbm.so` | `/usr/lib/aarch64-linux-gnu/` (or `/usr/local/lib/aarch64-linux-gnu/` per ArkOS wiki) | The ARM proprietary blob. Provides EGL + GLESv2 + GLESv3 via symlinks. **Confidence on exact path: Medium** — verify with `readlink -f /usr/lib/aarch64-linux-gnu/libGLESv2.so` on the device. The blob is `libmali.so_rk3326_gbm_arm64_r13p0_with_vulkan_and_cl` renamed (GBM backend, Vulkan+OpenCL included). |
| `libEGL.so.1`, `libGLESv2.so.2` | symlinks → libmali blob | Set up by the OS image, not by apt. |
| SDL2 runtime | `/usr/lib/aarch64-linux-gnu/libSDL2.so` | Comes with the OS for EmulationStation. |
| libdrm runtime | `/usr/lib/aarch64-linux-gnu/libdrm.so` | Kernel DRM is how the Mali blob talks to KMS. |

### Install via apt (these are the dev packages you actually need) — Confidence: High

Derived from the ArkOS `install_headers.sh` script and dov/r36s-programming guide, adapted for dArkOS/Trixie package names:

```bash
sudo apt update
sudo apt install -y \
  build-essential gcc g++ make cmake pkg-config ninja-build git \
  libsdl2-dev libsdl2-ttf-dev \
  libdrm-dev libgbm-dev \
  libegl1-mesa-dev libgles2-mesa-dev \
  libasound2-dev \
  python3 python3-pip \
  ccache
```

Per-package status and confidence:

| Package | Status on dArkOS | Used by EKA2L1 for | Confidence |
|---------|------------------|--------------------|------------|
| `build-essential` / `gcc` / `g++` | **Must install** (Trixie 14.2) | Compilers | High |
| `cmake` | **Must install** (3.31.6) | Sole build system | High |
| `libsdl2-dev` | **Must install** | Windowing, input, joysticks — `src/emu/sdl2emu/src/main_*.cpp` | High |
| `libsdl2-ttf-dev` | **Must install** | Menu text rendering — `src/emu/sdl2emu/src/menu_*.cpp` | High |
| `libdrm-dev` | **Must install** | DRM headers (needed even if you use EGL stack; libmali is DRM-backed) | High |
| `libgbm-dev` | **Must install** | GBM allocator (Mali blob is `-gbm` variant) | High |
| `libegl1-mesa-dev` | **Must install** | Provides `<EGL/egl.h>` headers (code in `context_egl_trimuiBrick.cpp` includes this) | High |
| `libgles2-mesa-dev` | **Must install** | Provides `<GLES2/gl2.h>` headers | High |
| `libasound2-dev` | **Must install** | ALSA audio for cubeb backend | Medium-High |
| `ccache` | Strongly recommended | EKA2L1 auto-detects via `find_program(CCACHE_PROGRAM ccache)` | High |
| `python3` | Must install | `src/patch/build.py`, build helpers | High |

### Vendored submodules — NOT apt (confidence: High, from codebase STACK.md)

These build from `src/external/` and do **not** need apt. They are pinned by submodule SHA — do not upgrade:

- `dynarmic`, `ext-boost` (yuzu-mirror/ext-boost), `spdlog`+`fmt`, `glad`, `glm`, `pugixml`, `yaml-cpp`, `sqlite3` (single .c in `src/external/sqlite3/`), `cubeb`, `capstone`, `mbedtls`, `miniupnp`, `libuv`+`uvw`, `re2`, `freetype`+`stb`, `TinySoundFont`+`miniBAE`, `lunasvg`, `libtess2`, `RectangleBinPack`, `xxHash`, `thread-pool`, `miniz`, `Catch2`, `SDL_GameControllerDB`.

### Needs manual pre-build — Confidence: High (from CONCERNS.md)

- **FFmpeg** — `src/external/ffmpeg/linux_aarch64-build.sh` **must be run before CMake**. It produces static libs in `src/external/ffmpeg/linux/aarch64/lib/`. CMake will not invoke it. **This is the #1 trap for new porters** — the build will fail at link time with no clear cause if you skip it. The script hardcodes `CUSTOM_LINK_PATH="/usr/lib-flip"` at the top — **this is wrong for R36S**; edit it to the R36S sysroot path or empty before running. Decoders enabled: h264, mpeg4, h263, h263p, mpeg2video, mjpeg, mjpegb, aac (see the script).
- **mbedtls submodule** is polluted with generated files (commit `84ebf396`). A `git submodule update --init` on a fresh clone is fine, but be aware it diverges from upstream ARMmbed.

## Build Environment

### RK3326 hardware limits (hard facts) — Confidence: High

- **CPU:** Quad-core Cortex-A53 @ 1.5GHz (no out-of-order, no SMT — slow single-thread).
- **RAM:** **1GB** DDR3/DDR4 (Micron). This is the binding constraint.
- **GPU:** Mali-G31 MP2 (irrelevant to compile, only runtime).
- **Storage:** SD card (often Class 10, ~20-40 MB/s sequential, worse for small random writes — the build will be I/O bound as much as CPU bound).

### Expected native build time

EKA2L1 is a large C++20 codebase (~42 submodules, dynarmic is template-heavy, ffmpeg static libs are sizable). Estimates for a clean first build on RK3326 with 1GB RAM:

| Build step | Est. time (RK3326, -j2, swap on) | Confidence |
|------------|----------------------------------|------------|
| FFmpeg aarch64 static libs | 15–25 min | Medium |
| Submodule init + cmake configure | 3–8 min | Medium |
| First `native` + `menu` build (incl. dynarmic) | **45–90 min** | Medium |
| Total cold build | **1.5–2.5 hours** | Medium |
| Incremental rebuild (ccache warm, 1 file changed) | 1–4 min | High |
| Full rebuild with ccache warm (same flags) | 10–20 min | Medium |

These are educated estimates from analogous projects (RetroArch, duckstation native builds on RG351MP / RK3326). **No authoritative EKA2L1-on-R36S timing exists yet** — confidence is Medium. Verify on the actual device and update this doc.

### Swap — REQUIRED, not optional

With 1GB RAM, the linker stage (especially linking `native` against dynarmic + all epoc modules) and any single heavy TU (dynarmic emits a lot of instantiations) **will OOM-kill the compiler without swap.** Create a swap file before building:

```bash
sudo fallocate -l 4G /swapfile   # or: sudo dd if=/dev/zero of=/swapfile bs=1M count=4096
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
```

4GB is comfortable; 2GB is the bare minimum. **Do not skip this** — a mid-build OOM leaves broken .o files that confuse ccache. Confidence: High.

### Parallelism (`-j`)

- `-j4` (one per core) **risks OOM** during concurrent heavy TU compilation. Avoid on 1GB.
- **`-j2` is the sweet spot** for first build with swap. Confidence: Medium-High.
- `-j1` is safe but ~1.4x slower; use only if `-j2` OOMs even with swap.

### ccache

EKA2L1 auto-enables ccache if present (`find_program(CCACHE_PROGRAM ccache)` in root CMake). Install it and set a large cache dir:

```bash
ccache -M 5G  # default cache size; SD card permitting
ccache --set-config=cache_dir=/path/to/ccache  # put on fastest storage you have
```

The second and later builds (the port iteration loop) drop from ~2 hours to ~15 minutes. **Strongly recommended** — you will rebuild many times while debugging input/orientation. Confidence: High.

### Disk space

- Source + submodules: ~600MB
- FFmpeg prebuilts: ~80MB
- Build dir (Debug): ~1.5–2.5GB
- ccache: up to 5GB
- **Total budget: ~8GB free on the build partition.** A 16GB+ SD card for the OS partition is the practical floor (matches community guidance). Confidence: Medium.

### distcc — out of scope for this port

PROJECT.md explicitly scopes this to native build on the physical device. distcc (offload to a networked x86 box with an ARM cross-toolchain) is the *biggest* speed win for RK3326 builds but violates the "build native on R36S" decision. Documented here only so future phases can revisit. Confidence: High that it's out of scope.

## GLES Library Selection

**Recommendation: use `EGL` + `GLESv2` for R36S (clone the Trimui Brick target, NOT Miyoo Flip).** Confidence: High.

### Rationale

1. **dArkOS provides Mesa EGL/GLESv2 dev headers via apt** (`libegl1-mesa-dev`, `libgles2-mesa-dev`). These are the same headers Trimui Brick uses. The code in `src/emu/drivers/src/graphics/backend/context_egl_trimuiBrick.cpp` does `#include <EGL/egl.h>` and `#include "context_egl.h"` — this compiles unchanged on dArkOS.

2. **The Mali blob on R36S exposes itself as standard EGL/GLESv2** through symlinks (`libEGL.so.1` → `libmali-bifrost-g31-rxp0-gbm.so`, `libGLESv2.so.2` → same blob). At link time, `-lEGL -lGLESv2` resolves against these symlinks. You do **not** link `-lmali` directly on R36S — that's the Miyoo Flip pattern and it's wrong here.

3. **Miyoo Flip uses `mali` + `drm` because its OS (Miyoo's stock firmware) does NOT ship the standard EGL/GLESv2 symlink layer** — it only ships the raw `libmali.so` blob, so the CMake must link `mali` directly. dArkOS, being Debian, ships the proper symlink layer. **Using the Miyoo Flip pattern on dArkOS would either fail to find `-lmali` or link the wrong thing.**

4. **Trimui Brick is the same SoC family** (RK3326, Cortex-A53, Mali-G31) and uses `EGL`+`GLESv2`. R36S is the closest hardware twin to Trimui Brick in the existing target set. The PROJECT.md Key Decision to "initialize `main_r36s.cpp`/`menu_r36s.cpp` from Trimui Brick" is correct on both the GLES-lib axis and the CPU-tuning axis (`-mcpu=cortex-a53`).

5. **SDL2 on dArkOS uses the kmsdrm/GBM video driver** under the hood (`SDL_VIDEODRIVER=kmsdrm`), but that is transparent to EKA2L1 — SDL2 creates the window, EKA2L1's `context_egl_trimuiBrick.cpp` gets an `EGLNativeWindowType` from `SDL_SysWMinfo`, and EGL does the rest. You do not need to write raw DRM/GBM code in `main_r36s.cpp` the way `main_mflip.cpp` does. **This is a major simplification vs. the Miyoo Flip path.**

### The one thing to verify on-device

The exact path of the Mali blob and whether `libGLESv2.so` resolves. Run this on the R36S before assuming the link works:

```bash
readlink -f /usr/lib/aarch64-linux-gnu/libGLESv2.so
readlink -f /usr/lib/aarch64-linux-gnu/libEGL.so
ls /usr/local/lib/aarch64-linux-gnu/libmali*  # may be here instead
```

If `libGLESv2.so` does not exist, install `libgles2-mesa-dev` (apt) which sets up the alternatives. If the blob is in `/usr/local/lib/...`, ensure that path is on the linker search path (`/etc/ld.so.conf.d/` or `LD_LIBRARY_PATH`). Confidence: Medium on the exact path (varies by image build), High on the overall EGL+GLESv2 strategy.

### CMake change required

In `src/emu/sdl2emu/CMakeLists.txt`, add a 4th branch mirroring Trimui Brick:

```cmake
if(TRIMUI_BRICK)
    set(MAIN_SRC "main_trimuiBrick.cpp")
    set(MENU_SRC "menu_trimuiBrick.cpp")
    set(GLES2_LIB "EGL" "GLESv2")
elseif(R36S_DARKOS)
    set(MAIN_SRC "main_r36s.cpp")
    set(MENU_SRC "menu_r36s.cpp")
    set(GLES2_LIB "EGL" "GLESv2")      # <-- SAME as Trimui Brick
elseif(MIYOO_FLIP)
    set(MAIN_SRC "main_mflip.cpp")
    set(MENU_SRC "menu_mflip.cpp")
    set(GLES2_LIB "mali" "drm")
else()
    ...
```

And in the root `CMakeLists.txt`, add the CPU tuning branch (clone Trimui Brick exactly — both are Cortex-A53):

```cmake
elseif(R36S_DARKOS)
    add_compile_options(-fPIC -DSDL_DISABLE_IMMINTRIN_H -march=armv8-a+crc -mcpu=cortex-a53 -mtune=cortex-a53 -Ofast)
```

Confidence on these exact edits: High (they match the established pattern at `CMakeLists.txt:12-15` and `src/emu/sdl2emu/CMakeLists.txt:5-17`).

## Recommended Build Sequence

Concrete commands a new porter runs on the R36S itself (over SSH, in a `tmux`/`screen` session so a dropped connection doesn't kill a 2-hour build):

```bash
# 0. Confirm you're on dArkOS, not ArkOS. Expect: VERSION="...trixie..." or similar Debian
cat /etc/os-release
gcc --version    # expect 14.x
cmake --version  # expect 3.31.x

# 1. One-time: swap file (REQUIRED — do not skip on 1GB RAM)
sudo fallocate -l 4G /swapfile && sudo chmod 600 /swapfile \
  && sudo mkswap /swapfile && sudo swapon /swapfile
free -h  # confirm Swap: 4.0G

# 2. Install build deps
sudo apt update
sudo apt install -y build-essential gcc g++ make cmake pkg-config ninja-build git \
  libsdl2-dev libsdl2-ttf-dev libdrm-dev libgbm-dev \
  libegl1-mesa-dev libgles2-mesa-dev libasound2-dev \
  python3 python3-pip ccache
ccache -M 5G

# 3. Verify the GLES stack resolves (critical — see GLES section)
readlink -f /usr/lib/aarch64-linux-gnu/libGLESv2.so
readlink -f /usr/lib/aarch64-linux-gnu/libEGL.so
# If empty: sudo apt install -y libgles2-mesa-dev libegl1-mesa-dev
#           sudo ldconfig

# 4. Clone + submodules (run from wherever you keep source, e.g. ~/EKA2L1)
git clone <your-fork-url> EKA2L1 && cd EKA2L1
git submodule update --init --recursive   # ~600MB, 42 submodules, slow on SD

# 5. Build FFmpeg static libs FIRST (CMake will not do this).
#    Edit src/external/ffmpeg/linux_aarch64-build.sh: the hardcoded
#    CUSTOM_LINK_PATH="/usr/lib-flip" is WRONG for R36S — point it at your
#    R36S sysroot or set it to the empty string.
cd src/external/ffmpeg
nano linux_aarch64-build.sh   # fix CUSTOM_LINK_PATH
./linux_aarch64-build.sh      # ~15-25 min
cd -  # back to repo root

# 6. Configure (note: the project REQUIRES CUSTOM_LINK_PATH to be set or build fails fast)
mkdir -p build && cd build
cmake .. \
  -DR36S_DARKOS=ON \
  -DLINUX_SDL2=ON \
  -DCUSTOM_LINK_PATH="/usr/lib/aarch64-linux-gnu" \
  -DCMAKE_BUILD_TYPE=Release \
  -G Ninja
# (Once R36S_DARKOS branch is added to CMake — until then use -DTRIMUI_BRICK=ON
#  to smoke-test the toolchain with the existing Trimui target.)

# 7. Build (use -j2 with swap; -j1 if -j2 OOMs)
cmake --build . -j2     # 45-90 min cold; ~15 min with warm ccache

# 8. Binaries land in build/: ./native and ./menu
ls -la native menu
```

**Until the `R36S_DARKOS` CMake branch exists**, step 6 will fail. To validate the toolchain + deps independently of the port work, run the configure/build with `-DTRIMUI_BRICK=ON` instead — it uses the same `EGL`+`GLESv2` libs and same `-mcpu=cortex-a53` tuning, so a successful Trimui build on the R36S proves the stack is sound. Confidence: High that this is a valid smoke test.

## What NOT to Do

- **Do NOT use the Miyoo Flip GLES pattern (`mali` + `drm`) for R36S.** dArkOS exposes EGL/GLESv2 symlinks to the Mali blob; linking `-lmali` directly will either fail or double-resolve. Use `EGL`+`GLESv2` like Trimui Brick. Confidence: High.

- **Do NOT build without a swap file on 1GB RAM.** You will get OOM-killed mid-link, leaving corrupt artifacts that confuse ccache on the next run. 4GB swap is the safe default. Confidence: High.

- **Do NOT use `-j4` on the first build.** Four Cortex-A53 cores each spawning a GCC 14 process on heavy dynarmic TUs will exhaust 1GB before linking completes. Use `-j2` (or `-j1` if OOM persists). Confidence: Medium-High.

- **Do NOT assume the build works on original ArkOS.** ArkOS is Ubuntu 19.10 with GCC 9, which lacks complete C++20. The project scope is dArkOS-only for a reason. If a user reports "build fails on ArkOS," the answer is "install dArkOS." Confidence: High.

- **Do NOT forget to run `linux_aarch64-build.sh` before CMake.** CMake will not invoke it and the failure mode is a late-stage link error with no obvious cause. The script also has a hardcoded wrong `CUSTOM_LINK_PATH="/usr/lib-flip"` — fix it before running. Confidence: High.

- **Do NOT upgrade any of the 42 vendored submodules.** They are pinned by SHA for a reason (dynarmic is an EKA2L1 fork, ext-boost is a yuzu mirror, ffmpeg is eka2l1/ffmpeg). A `git submodule update --remote` will break the build in ways that are very hard to debug on a slow device. Confidence: High.

- **Do NOT use `-march=armv8.2-a` / `-mcpu=cortex-a55` (Miyoo Flip tuning) on R36S.** R36S is Cortex-A53 (ARMv8.0-A). Use `-march=armv8-a+crc -mcpu=cortex-a53 -mtune=cortex-a53` (same as Trimui Brick). The `-fp16` and armv8.2 flags will either be ignored or emit inefficient code on A53. Confidence: High.

- **Do NOT skip ccache.** The port iteration loop (tweak input map, rebuild, test on device) will be brutal without it. Each rebuild drops from ~2 hours to ~15 minutes. Confidence: High.

- **Do NOT build in Debug unless you need a debugger.** Debug binaries are 3-5x larger and the linker is more memory-hungry; on 1GB RAM this matters. Use `-DCMAKE_BUILD_TYPE=Release` (the CMake already adds `-Ofast` per-platform). Confidence: High.

- **Do NOT run the build over a bare SSH session without `tmux`/`screen`.** A 2-hour build will be killed by a dropped Wi-Fi connection. Confidence: High (from painful community experience).

- **Do NOT refactor the triplicated `main_*.cpp`/`menu_*.cpp` while adding R36S.** PROJECT.md Key Decision explicitly defers this to a separate tech-debt phase. Adding the 4th target by copy is the prescribed pattern; resist the urge to "clean up while I'm in here." Confidence: High (project decision).

## Confidence Summary

| Finding | Confidence | Basis |
|---------|------------|-------|
| dArkOS is Debian Trixie (not Ubuntu 19.10) | **High** | Reddit r/R36S + github.com/christianhaitian/dArkOS README |
| GCC 14.2 is the default on dArkOS | **High** | packages.debian.org/trixie/gcc-14 (fetched directly) |
| CMake 3.31.6 is the default on dArkOS | **High** | packages.debian.org/trixie/cmake (fetched directly, version string confirmed) |
| C++20 + CMake 3.8 build natively on R36S | **High** | Both requirements vastly exceeded by Trixie defaults |
| `apt` is the package manager (~64k packages) | **High** | dArkOS README |
| Use `EGL`+`GLESv2` (Trimui Brick pattern), not `mali`+`drm` | **High** | Mesa dev headers available via apt; Mali blob exposes EGL/GLES symlinks; same SoC as Trimui |
| Mali blob filename `libmali-bifrost-g31-rxp0-gbm.so` | **High** | ArkOS Building wiki (exact cp command) |
| Exact Mali blob path (`/usr/lib/...` vs `/usr/local/lib/...`) | **Medium** | ArkOS wiki says `/usr/local/lib/aarch64-linux-gnu/`; community scripts say `/usr/lib/aarch64-linux-gnu/`. **Verify on device.** |
| 1GB RAM requires 2-4GB swap | **High** | Hardware spec + general embedded build practice |
| Cold build time 1.5-2.5 hours | **Medium** | Analogy to similar C++ projects on RK3326; no direct EKA2L1 measurement |
| `-j2` is the right parallelism | **Medium-High** | 1GB RAM + 4 A53 cores; community practice |
| FFmpeg pre-build is mandatory and its `CUSTOM_LINK_PATH` is wrong for R36S | **High** | CONCERNS.md + read of `linux_aarch64-build.sh` |
| Use `-mcpu=cortex-a53` (clone Trimui), not cortex-a55 | **High** | RK3326 datasheet + existing CMake pattern |
| ArkOS (Ubuntu 19.10, GCC 9) will NOT build EKA2L1 C++20 | **High** | Ubuntu 19.10 EOL + GCC 9 C++20 partial |
| `install_headers.sh` (ArkOS) installs libsdl2-dev, libsdl2-ttf-dev, libdrm-dev, etc. | **High** | Fetched the raw script from christianhaitian/arkos |
| dArkOS dev lib package names match Debian Trixie (`libegl1-mesa-dev` etc.) | **High** | Standard Debian package names + dov/r36s-programming confirms same set |

### Open items to verify on the actual R36S device (Medium confidence, needs hands-on)

1. Exact path of `libmali-bifrost-g31-rxp0-gbm.so` and whether `libGLESv2.so` symlink exists by default or needs `libgles2-mesa-dev`.
2. Whether `libEGL.so` resolves through Mesa or directly to the blob (affects whether you need `libegl1-mesa-dev` or a rockchip-specific package).
3. Real cold-build wall-clock time on the user's specific SD card (I/O dominates).
4. Whether `-j2` survives the dynarmic/link stage on this specific unit, or whether `-j1` is needed.
5. Audio: whether `libasound2-dev` is the right package on Trixie (package was renamed `libasound2-dev` → stays in Trixie, but verify).

---

## Sources

- dArkOS repo: https://github.com/christianhaitian/dArkOS
- dArkOS is Debian Trixie: https://www.reddit.com/r/R36S/comments/1puxf12/new_debian_based_arkos_released_darkos/
- Debian Trixie gcc-14: https://packages.debian.org/trixie/gcc-14
- Debian Trixie cmake (3.31.6-2): https://packages.debian.org/trixie/cmake
- ArkOS Building wiki (Mali blob cp command): https://github.com/christianhaitian/arkos/wiki/Building
- ArkOS install_headers.sh (dev package list): https://github.com/christianhaitian/arkos/blob/main/Headers/install_headers.sh
- ArkOS "Building packages and modules on your device": https://github.com/christianhaitian/arkos/wiki/Building-packages-and-modules-on-your-device
- dov/r36s-programming (native compile guide): https://github.com/dov/r36s-programming
- southoz/dArkOSRE-R36 (community dArkOS fork for R36S): https://github.com/southoz/dArkOSRE-R36
- Mali binary driver symlink pattern: https://linux-sunxi.org/Mali_binary_driver
- Panfrost open-source Mali-G31 context: https://www.reddit.com/r/linux/comments/nzqquq/

*Research complete. Update the "Open items" section after first hands-on build on the physical R36S.*
