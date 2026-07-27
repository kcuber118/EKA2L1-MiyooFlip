# Technology Stack

**Analysis Date:** 2026-07-27

## Languages

**Primary:**
- C++ 20 - The emulator core, services, drivers, kernel, loaders, and frontends. Mandated by `set(CMAKE_CXX_STANDARD 20)` in `/Volumes/khoadev/linhtinh/EKA2L1-MiyooFlip/CMakeLists.txt`. Clang 14 or newer is recommended per the root CMake comment.

**Secondary:**
- C - Vendored C dependencies (`src/external/sqlite3/sqlite3.c`, `src/external/glad/src/glad.c`, `src/external/miniz/miniz.c`, `src/external/ffmpeg`, `src/external/libtess2`, miniBAE C sources) plus `src/emu/sdl2emu/src/cJSON.c`.
- Objective-C++ - macOS GL context backend only (`src/emu/drivers/src/graphics/backend/context_agl.mm`).
- Python - Build helpers and optional scripting bindings. `src/patch/build.py`, `src/patch/patch_build.py`, `src/tools/idt_ext.py`, and `src/emu/scripting/setup.py` (the `symemu` CMakeExtension).
- Lua (LuaJIT) - Optional runtime scripting, enabled via `-DEKA2L1_ENABLE_SCRIPTING_ABILITY=ON`. Scripts live in `src/scripts/*.lua`.

## Runtime

**Environment:**
- Native Linux userland, no VM/runtime. Targets are bare executables (`native`, `menu`) linked against platform graphics/audio/input libs.
- Three explicitly supported target platforms (see README and `CMakeLists.txt` flags):
  - Ubuntu 20+ x86_64 - EGL/GLESv2 stack
  - Trimui Brick aarch64 - EGL/GLESv2 stack, `-mcpu=cortex-a53`
  - Miyoo Flip aarch64 - Mali/DRM stack, `-march=armv8.2-a+crc+fp16 -mcpu=cortex-a55 -mtune=cortex-a55`

**Package Manager:**
- None (no `package.json`, `requirements.txt`, `vcpkg.json`, `conanfile.*`). All third-party code is vendored as git submodules under `src/external/` (42 submodules per `.gitmodules`) plus a few in-tree single-file libraries.
- Lockfile: N/A. Submodule SHAs in `.gitmodules`/git index are the only lock mechanism.

## Frameworks

**Core:**
- SDL2 - Windowing, events, joysticks/game controllers, haptics. Consumed via system pkg (`LINUX_SDL2=ON`) or vendored (`src/external/sdl2`). See `src/emu/sdl2emu/src/main_*.cpp`, `src/emu/drivers/src/sdl2_scoping.cpp`.
- SDL2_ttf - Text rendering for the `menu` launcher only (`src/emu/sdl2emu/src/menu_*.cpp`).
- EGL / OpenGL ES - Primary rendering path on all three Linux targets. Loader: `glad` with `gladLoadGLES2Loader(eglGetProcAddress)` in `src/emu/drivers/src/graphics/backend/ogl/graphics_ogl.cpp`. Platform-specific EGL contexts: `context_egl.cpp` (Miyoo Flip), `context_egl_trimuiBrick.cpp`, `context_egl_ubuntu.cpp`.
- DRM / GBM / KMS - Miyoo Flip native display path (Mali blobs). Direct libdrm + libgbm usage in `src/emu/sdl2emu/src/main_mflip.cpp` (`drmModeGetResources`, `gbm_create_device`, etc.).
- Vulkan - Optional backend, gated by `-DEKA2L1_BUILD_VULKAN_BACKEND=ON` and presence of Vulkan SDK (`find_package(Vulkan QUIET)` in `src/external/CMakeLists.txt`); sources in `src/emu/drivers/src/graphics/backend/vulkan/`. Disabled by default on handhelds.
- dynarmic - ARM JIT CPU backend used on non-ARM32 hosts (`src/external/dynarmic`, EKA2L1 fork `EKA2L1/dynarmic`). Wired in `src/emu/cpu/CMakeLists.txt` and `src/emu/cpu/src/arm_factory.cpp`.
- 12l1r - In-tree ARM recompiler (alternative JIT), built only on `ARCHITECTURE_ARM32` (`src/emu/cpu/src/12l1r/`).

**Testing:**
- Catch2 - Vendored (`src/external/Catch2`). Test runner `ekatests` built only with `-DEKA2L1_BUILD_TESTS=ON`. Tests in `src/tests/`. Some CPU self-tests in `src/emu/cpu/src/12l1r/tests/`.

**Build/Dev:**
- CMake >= 3.8 - The sole build system. Root `CMakeLists.txt`; per-module `CMakeLists.txt` under `src/emu/*`. Helper modules in `cmake/` (`FileUtils.cmake`, `Symbian.cmake`, `FindGTK3.cmake`, `FindLibClang.cmake`, `FindWayland.cmake`, `PackageManager.cmake`, `DolphinPostprocessBundle.cmake`).
- ccache - Auto-detected via `find_program(CCACHE_PROGRAM ccache)` and used as `CMAKE_C(CXX)_COMPILER_LAUNCHER` when present.
- GCC with C++20 support - Default compiler; Clang is also supported (the build explicitly handles `CMAKE_CXX_COMPILER_ID MATCHES "Clang"`).
- Python - Required for `src/patch/build.py` and for the optional `symemu` pip extension.

## Key Dependencies

All vendored as git submodules under `src/external/`. Versions are pinned by submodule SHA; names below are the upstream projects.

**Critical (link into `native`/`menu`):**
- `dynarmic` (`src/external/dynarmic`) - ARMv4-v7 JIT, the default `cpu_backend` (`"dynarmic"` in `config.h`). Requires the forced `ext-boost` submodule as its Boost include dir.
- `spdlog` + `fmt` - Logging pipeline. `src/emu/common/include/common/log.h` holds a `std::shared_ptr<spdlog::logger> spd_logger`; built with `SPDLOG_FMT_EXTERNAL=ON` so `fmt` is shared.
- `SDL2` / `SDL2_ttf` - Input, windowing, and (menu only) TTF.
- `glad` - GLES2/GLES3 loader (`src/external/glad`, generated).
- `glm` - Math (matrices in graphics driver; `glm::mat4 projection_matrix`).
- `pugixml` - XML parsing for firmware install (`src/emu/system/src/installation/firmware.cpp`), SVG (`src/emu/common/src/svg.cpp`).
- `yaml-cpp` - `config.yml`, `devices.yml`, keybind profiles (`src/emu/config/src/config.cpp`, `src/emu/system/src/devices.cpp`). Built with `YAML_CPP_BUILD_TESTS=OFF`.
- `sqlite3` - On-device app lists. `src/emu/j2me/src/applist.cpp` (`sqlite3_open` etc.) and `src/emu/services/src/drm/rights/db.cpp`.
- `ffmpeg` - Pre-compiled static libs (`libavformat`, `libavcodec`, `libswscale`, `libavutil`, `libswresample`). Must be built first via `src/external/ffmpeg/linux_x64-build.sh` or `linux_aarch64-build.sh`. Prebuilts land in `src/external/ffmpeg/linux/{x86_64,aarch64}/lib/`.
- `cubeb` - Audio output backend (`src/emu/drivers/src/audio/backend/cubeb/`). Built with AAudio forcibly disabled (`set(USE_AAUDIO FALSE ...)`).
- `capstone` - Disassembler for the GDB stub / debug views (`src/emu/disasm/src/disasm.cpp`, `cs_disasm_iter`). Built static with only ARM support enabled; other architectures disabled in `src/external/CMakeLists.txt`.
- `mbedtls` - TLS/crypto primitives (built with `ENABLE_TESTING OFF`).
- `miniupnp` - UPnP port mapping for internet Bluetooth netplay (`src/emu/common/src/upnp.cpp`). Built shared=OFF, no install.
- `libuv` + `uvw` - Async networking/event loop for the Bluetooth/netplay service (`src/emu/services/include/services/internet/protocols/inet.h`).
- `re2` - Regex matching in filesystem helpers (`src/emu/common/src/fileutils.cpp`, `src/emu/common/src/wildcard.cpp`).
- `freetype` + `stb` (stb_truetype, stb_image, stb_image_write) - Font adapters and image loading (`src/emu/services/include/services/fbs/adapter/`, `src/emu/sdl2emu/src/launcher.cpp`).
- `TinySoundFont` + `miniBAE` - MIDI backends selectable via `midi-backend` config (`tsf` default or `minibae`).
- `lunasvg` - SVG rasterization.
- `libtess2` + `RectangleBinPack` - Tessellation and texture atlas packing.
- `xxHash` - Hashing of GLES1 shader state (`src/emu/dispatch/src/libraries/gles1/shaderman.cpp`).
- `thread-pool` (bshoshany) - Header-only concurrency.
- `miniz` - Compression.

**Infrastructure (build-time / optional):**
- `ext-boost` (`yuzu-mirror/ext-boost`) - Header-only Boost, force-fed to dynarmic via `Boost_INCLUDE_DIR`. LINUX_SDL2 builds define `BOOST_ALL_NO_LIB` etc.
- `libcxxabi` - Used on MSVC for demangling via `libdemangle`.
- `libclang` (system) - Only when `-DEKA2L1_BUILD_TOOLS=ON`; found with `find_package(LibClang QUIET)` via `cmake/FindLibClang.cmake`.
- `luajit` / `luajit-cmake` - Required when scripting is enabled; consumed through `liblua` interface target.
- `pybind11` - Referenced by `#include <pybind11/...>` under `#if ENABLE_PYTHON_SCRIPTING` in `src/emu/scripting/src/{thread,process,message}.cpp`. Pulled in transitively when building the `symemu` Python extension via `src/emu/scripting/setup.py`.
- `Catch2` - Test framework (see above).
- `glfw` - Submodule present (legacy desktop GL windowing).
- `microprofile` - Built but with `MICROPROFILE_ENABLED=0 MICROPROFILE_GPU_TIMERS=0` (effectively disabled at compile time).
- `mbedtls` - Available for crypto.
- `SDL_GameControllerDB` - Vendored controller mappings.

## Configuration

**Environment:**
- No `.env` files. Configuration is file-based, loaded at runtime from the emulator's working directory:
  - `config.yml` - Emulator settings, serialized/deserialized in `src/emu/config/src/config.cpp` via `yaml-cpp`. Option list in `src/emu/config/include/config/options.inl` (X-macro `OPTION(name, var, default)`).
  - `devices.yml` - Firmware registry, regenerated by `./native 5`; read/written in `src/emu/system/src/devices.cpp`.
  - `bindings/<profile>.yml` - Keybind profiles.
  - `keymap.cfg` - JSON handheld key remap (root-level file in this repo; format: `{"功能": "BUTTON"}`).
  - `size.cfg` - `<width> <height>` screen resolution (repo default `640 480`).
- Runtime data layout (relative to the emulator CWD, typically `Emu/NOKIA/`): `data/drives/{c,d,e,z}`, `data/roms/`, `app/`, `sis/`, `compat/`, `patch/`, `resources/`, `scripts/`.

**Build (CMake options defined in `/Volumes/khoadev/linhtinh/EKA2L1-MiyooFlip/CMakeLists.txt`):**

| Option | Default | Effect |
|--------|---------|--------|
| `CUSTOM_LINK_PATH` | (required, no default) | Library search path; build fails fast if unset. Used for `-L` and `-Wl,-rpath-link`. |
| `LINUX_SDL2` | OFF | Enables the SDL2 frontend (`add_subdirectory(src/emu/sdl2emu)`) and `SDL2`/`SDL2_ttf` linking. Required for all three Linux targets. |
| `MIYOO_FLIP` | OFF | Adds `-march=armv8.2-a+crc+fp16 -mcpu=cortex-a55`, selects `main_mflip.cpp`/`menu_mflip.cpp`, links `mali` + `drm`. |
| `TRIMUI_BRICK` | OFF | Adds `-march=armv8-a+crc -mcpu=cortex-a53`, selects `main_trimuiBrick.cpp`/`menu_trimuiBrick.cpp`, links `EGL` + `GLESv2`. |
| `CI` | OFF | Sets `BUILD_FOR_USER=1` (controls log filter defaults and asset packaging). |
| `EKA2L1_BUILD_TOOLS` | OFF | Builds `src/tools` (exportyml, fpsxdump, rofsdump, mbm2bmp, skninfo, gdrdump). |
| `EKA2L1_BUILD_TESTS` | OFF | Builds `src/tests` -> `ekatests` and enables CTest. |
| `EKA2L1_ENABLE_SCRIPTING_ABILITY` | OFF | Builds `src/emu/scripting`, links LuaJIT, registers Python bindings. |
| `EKA2L1_BUILD_VULKAN_BACKEND` | OFF | Compiles Vulkan graphics backend. |
| `EKA2L1_ENABLE_UNEXPECTED_EXCEPTION_HANDLER` | OFF | Enables SEH-style dump handler (`ENABLE_SEH_HANDLER`). |
| `EKA2L1_DEPLOY_DMG` | OFF | macOS `.dmg` packaging. |
| `EKA2L1_BUILD_PATCH` | OFF | Builds Symbian DLL patches via the Symbian SDK (`src/patch/`). |
| `EKA2L1_ENABLE_DISCORD_RICH_PRESENCE` | OFF | Downloads Discord Game SDK 2.5.6 at configure time and links `discord-rpc`. Disabled when `LINUX_SDL2` is set or compiler is GNU, so not active in this Linux port. |

Generated compile-time config header: `src/emu/common/include/common/configure.h` (from `configure.h.in`, defines `ENABLE_SCRIPTING`, `BUILD_WITH_VULKAN`, `BUILD_FOR_USER`, `ENABLE_DISCORD_RICH_PRESENCE`, `CURRENT_EKA2L1_VERSION_STRING "0.0.9"`, etc.).

## Platform Requirements

**Development (host build machine):**
- CMake >= 3.8.
- GCC (>= 12 for full C++20) or Clang (>= 14 recommended).
- Python 3 (for patch/tool scripts and the optional `symemu` module).
- ccache (optional but auto-used).
- Pre-compiled FFmpeg static libs in `src/external/ffmpeg/linux/{x86_64,aarch64}/lib/` (produced by `linux_*-build.sh`).
- Initialized submodules (`git submodule update --init --recursive`) - 42 entries under `src/external/` plus `dynarmic` and `src/emu/drivers/resources/upscale`.
- For cross-compilation: `aarch64-none-linux-gnu-gcc/g++` toolchain and target sysroot libs at `CUSTOM_LINK_PATH` (e.g. `/usr/lib/lib-trimui`, `/usr/lib/lib-flip`).
- Target sysroot must provide: SDL2, SDL2_ttf, EGL, GLESv2 (Ubuntu/Trimui) or Mali + libdrm + libgbm (Miyoo Flip).

**Production (runtime on handheld/desktop):**
- Linux userland. Executables `native` and `menu` placed in the emulator data dir (e.g. `Emu/NOKIA/`).
- Required runtime libraries matching the link target: SDL2, SDL2_ttf, EGL, GLESv2 (or Mali/DRM/GBM on Miyoo Flip).
- Supplied by user: Symbian firmware ROM + RPKG files, device `data/` tree, optional game packages (`*.sis`, `*.sisx`, N-Gage folders).
- Fonts: `MiSans-Normal.ttf` expected next to `menu` for SDL_ttf (falls back to default if missing).

---

*Stack analysis: 2026-07-27*
