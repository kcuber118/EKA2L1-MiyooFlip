<!-- GSD:project-start source:PROJECT.md -->

## Project

**EKA2L1-MiyooFlip — Port R36S dArkOS**

EKA2L1 là emulator mã nguồn mở cho Symbian OS / Nokia N-Gage. Repo này là fork đã được port sang các handheld ARM Linux (Miyoo Flip, Trimui Brick) và x64 Ubuntu. Mục tiêu của vòng làm việc này: **port tiếp sang R36S chạy dArkOS** (RK3326 aarch64), từ build được đến phát hành cho cộng đồng dArkOS dùng chung — để người dùng R36S có thể chơi game N-Gage/Symbian.

**Core Value:** **EKA2L1 chạy được trên R36S dArkOS** — ít nhất 5 game N-Gage phổ biến boot, chơi được (có âm thanh, save/load, không crash), và phát hành dưới dạng cộng đồng có thể cài đặt.

Mọi thứ khác có thể chậm, có thể thiếu — nhưng mục tiêu này phải đạt được.

### Constraints

- **Tech stack (hard):** C++20, CMake ≥3.8, ~42 vendored git submodules (SDL2, dynarmic, ffmpeg prebuilts, mbedtls, v.v.) — phải giữ nguyên, không upgrade
- **Phần cứng (hard):** RK3326 aarch64, Mali-G31, 640×480, RAM giới hạn handheld — native build sẽ chậm (có thể 30–60 phút lần đầu)
- **OS (hard):** dArkOS chỉ — không test trên ArkOS/ROCKNIX vòng này
- **Build method (soft):** Native trên R36S vật lý — người dùng có thiết bị, không cross-compile
- **Pattern (soft):** Thêm target thứ 4 theo pattern hiện có, không refactor trộn lẫn
- **Definition of Done (hard):** 5+ game N-Gage chơi được thực trên R36S vật lý — không chỉ "build chạy được"
- **Phát hành (hard):** Cả binary + pak/module cho dArkOS

<!-- GSD:project-end -->

<!-- GSD:stack-start source:codebase/STACK.md -->

## Technology Stack

## Languages

- C++ 20 - The emulator core, services, drivers, kernel, loaders, and frontends. Mandated by `set(CMAKE_CXX_STANDARD 20)` in `/Volumes/khoadev/linhtinh/EKA2L1-MiyooFlip/CMakeLists.txt`. Clang 14 or newer is recommended per the root CMake comment.
- C - Vendored C dependencies (`src/external/sqlite3/sqlite3.c`, `src/external/glad/src/glad.c`, `src/external/miniz/miniz.c`, `src/external/ffmpeg`, `src/external/libtess2`, miniBAE C sources) plus `src/emu/sdl2emu/src/cJSON.c`.
- Objective-C++ - macOS GL context backend only (`src/emu/drivers/src/graphics/backend/context_agl.mm`).
- Python - Build helpers and optional scripting bindings. `src/patch/build.py`, `src/patch/patch_build.py`, `src/tools/idt_ext.py`, and `src/emu/scripting/setup.py` (the `symemu` CMakeExtension).
- Lua (LuaJIT) - Optional runtime scripting, enabled via `-DEKA2L1_ENABLE_SCRIPTING_ABILITY=ON`. Scripts live in `src/scripts/*.lua`.

## Runtime

- Native Linux userland, no VM/runtime. Targets are bare executables (`native`, `menu`) linked against platform graphics/audio/input libs.
- Three explicitly supported target platforms (see README and `CMakeLists.txt` flags):
- None (no `package.json`, `requirements.txt`, `vcpkg.json`, `conanfile.*`). All third-party code is vendored as git submodules under `src/external/` (42 submodules per `.gitmodules`) plus a few in-tree single-file libraries.
- Lockfile: N/A. Submodule SHAs in `.gitmodules`/git index are the only lock mechanism.

## Frameworks

- SDL2 - Windowing, events, joysticks/game controllers, haptics. Consumed via system pkg (`LINUX_SDL2=ON`) or vendored (`src/external/sdl2`). See `src/emu/sdl2emu/src/main_*.cpp`, `src/emu/drivers/src/sdl2_scoping.cpp`.
- SDL2_ttf - Text rendering for the `menu` launcher only (`src/emu/sdl2emu/src/menu_*.cpp`).
- EGL / OpenGL ES - Primary rendering path on all three Linux targets. Loader: `glad` with `gladLoadGLES2Loader(eglGetProcAddress)` in `src/emu/drivers/src/graphics/backend/ogl/graphics_ogl.cpp`. Platform-specific EGL contexts: `context_egl.cpp` (Miyoo Flip), `context_egl_trimuiBrick.cpp`, `context_egl_ubuntu.cpp`.
- DRM / GBM / KMS - Miyoo Flip native display path (Mali blobs). Direct libdrm + libgbm usage in `src/emu/sdl2emu/src/main_mflip.cpp` (`drmModeGetResources`, `gbm_create_device`, etc.).
- Vulkan - Optional backend, gated by `-DEKA2L1_BUILD_VULKAN_BACKEND=ON` and presence of Vulkan SDK (`find_package(Vulkan QUIET)` in `src/external/CMakeLists.txt`); sources in `src/emu/drivers/src/graphics/backend/vulkan/`. Disabled by default on handhelds.
- dynarmic - ARM JIT CPU backend used on non-ARM32 hosts (`src/external/dynarmic`, EKA2L1 fork `EKA2L1/dynarmic`). Wired in `src/emu/cpu/CMakeLists.txt` and `src/emu/cpu/src/arm_factory.cpp`.
- 12l1r - In-tree ARM recompiler (alternative JIT), built only on `ARCHITECTURE_ARM32` (`src/emu/cpu/src/12l1r/`).
- Catch2 - Vendored (`src/external/Catch2`). Test runner `ekatests` built only with `-DEKA2L1_BUILD_TESTS=ON`. Tests in `src/tests/`. Some CPU self-tests in `src/emu/cpu/src/12l1r/tests/`.
- CMake >= 3.8 - The sole build system. Root `CMakeLists.txt`; per-module `CMakeLists.txt` under `src/emu/*`. Helper modules in `cmake/` (`FileUtils.cmake`, `Symbian.cmake`, `FindGTK3.cmake`, `FindLibClang.cmake`, `FindWayland.cmake`, `PackageManager.cmake`, `DolphinPostprocessBundle.cmake`).
- ccache - Auto-detected via `find_program(CCACHE_PROGRAM ccache)` and used as `CMAKE_C(CXX)_COMPILER_LAUNCHER` when present.
- GCC with C++20 support - Default compiler; Clang is also supported (the build explicitly handles `CMAKE_CXX_COMPILER_ID MATCHES "Clang"`).
- Python - Required for `src/patch/build.py` and for the optional `symemu` pip extension.

## Key Dependencies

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

- No `.env` files. Configuration is file-based, loaded at runtime from the emulator's working directory:
- Runtime data layout (relative to the emulator CWD, typically `Emu/NOKIA/`): `data/drives/{c,d,e,z}`, `data/roms/`, `app/`, `sis/`, `compat/`, `patch/`, `resources/`, `scripts/`.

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

## Platform Requirements

- CMake >= 3.8.
- GCC (>= 12 for full C++20) or Clang (>= 14 recommended).
- Python 3 (for patch/tool scripts and the optional `symemu` module).
- ccache (optional but auto-used).
- Pre-compiled FFmpeg static libs in `src/external/ffmpeg/linux/{x86_64,aarch64}/lib/` (produced by `linux_*-build.sh`).
- Initialized submodules (`git submodule update --init --recursive`) - 42 entries under `src/external/` plus `dynarmic` and `src/emu/drivers/resources/upscale`.
- For cross-compilation: `aarch64-none-linux-gnu-gcc/g++` toolchain and target sysroot libs at `CUSTOM_LINK_PATH` (e.g. `/usr/lib/lib-trimui`, `/usr/lib/lib-flip`).
- Target sysroot must provide: SDL2, SDL2_ttf, EGL, GLESv2 (Ubuntu/Trimui) or Mali + libdrm + libgbm (Miyoo Flip).
- Linux userland. Executables `native` and `menu` placed in the emulator data dir (e.g. `Emu/NOKIA/`).
- Required runtime libraries matching the link target: SDL2, SDL2_ttf, EGL, GLESv2 (or Mali/DRM/GBM on Miyoo Flip).
- Supplied by user: Symbian firmware ROM + RPKG files, device `data/` tree, optional game packages (`*.sis`, `*.sisx`, N-Gage folders).
- Fonts: `MiSans-Normal.ttf` expected next to `menu` for SDL_ttf (falls back to default if missing).

<!-- GSD:stack-end -->

<!-- GSD:conventions-start source:CONVENTIONS.md -->

## Conventions

## Naming Patterns

- All lowercase `snake_case`. Headers `.h`, sources `.cpp`.
- One class/feature per file. File name matches the primary class it defines (e.g. `chunk.h` → `eka2l1::kernel::chunk`).
- Mirror layout: header in `include/<module>/<name>.h`, source in `src/<name>.cpp`.
- Tests are lower-case, one file per unit under test: `src/tests/common/bytes.cpp`, `src/tests/common/allocator.cpp`.
- Lua patch scripts use `snake_case` with a `_crash_fix.lua` / `_patch.lua` suffix (e.g. `src/scripts/aq_crash_fix.lua`).
- Python tools use `snake_case` (`src/tools/idt_ext.py`).
- Free functions and member functions: `snake_case`.
- Member accessors typically `get_*` / `set_*` (e.g. `get_reg`, `set_pc`, `get_raw_path`).
- Templates and type aliases follow standard library style (`lower_case`): `addition_callback_func`, `compare_func`.
- Locals and parameters: `snake_case`.
- Private/protected member variables end with a trailing underscore: `obj_name`, `code_`, `stack_`, `max_msg_length_`, `avail_callback_`, `wait_fast_sema`.
- Public member variables omit the trailing underscore (e.g. `kernel_obj *wait_obj;`, `std::string obj_name;` when exposed).
- Constants and enum-like values are `snake_case` (`error_none`, `prot_read_write`, `drive_a`).
- Classes and structs: `snake_case` (`kernel_obj`, `test_env`, `ipc_arg`, `central_repo`, `bitmap_allocator`).
- Enums / `enum class`: `snake_case` names with `snake_case` enumerators (`enum class epocver`, `enum class object_type`, `enum class thread_state`).
- Type aliases use `_ptr` / `_t` suffixes for pointers / POD-style types: `ipc_msg_ptr`, `thread_stack_ptr`, `uint128_t`. Pointer-to-kernel-obj typedefs live in `src/emu/kernel/include/kernel/thread.h` (`chunk_ptr`, `mutex_ptr`, `process_ptr`).
- All code lives under the root `namespace eka2l1`. Sub-namespaces mirror the module: `eka2l1::common`, `eka2l1::kernel`, `eka2l1::epoc`, `eka2l1::loader`, `eka2l1::arm`, `eka2l1::arm::r12l1`, `eka2l1::drivers`. Compact form `namespace eka2l1::epoc {` is used in newer files; older files nest braces.
- Macros are `UPPER_SNAKE_CASE`: `EKA2L1_EXPORT`, `EKA2L1_PLATFORM`, `LOG_ERROR`, `CATCH_CONFIG_RUNNER`.

## Code Style

- No `.clang-format` file is present in the project root (`.clang-format` files exist only inside `src/external/` submodules).
- 4-space indentation, no tabs. Namespace bodies are indented one level.
- Opening brace on the same line for functions and control flow.
- Includes use angle brackets for first-party headers (`#include <common/log.h>`) because module include dirs are exposed via `target_include_directories` in CMake.
- Header guard is always `#pragma once` (see `src/emu/common/include/common/log.h`, `src/emu/common/include/common/types.h`).
- One class per header in the kernel/services layer; `friend class kernel_system;` is the common pattern for privileged mutation.
- No `.clang-tidy` in the project (only inside `src/external/thread-pool`).
- Compiler warnings are the de-facto linter: `-Wno-error` is added for Clang in `CMakeLists.txt`, and `-Wno-invalid-offsetof` is added in `src/emu/CMakeLists.txt` because offsetof is used on non-POD types deliberately.
- MSVC builds add `_CRT_SECURE_NO_DEPRECATE`, `_CRT_NONSTDC_NO_DEPRECATE`, `_DISABLE_VECTOR_ANNOTATION`.

## Import Organization

#include <common/uid.h>
#include <utils/chunk.h>
#include <kernel/kernel.h>
#include <kernel/svc.h>
#include <loader/rom.h>
#include <config/config.h>
#include <common/algorithm.h>

- No source-level path aliases (no `#alias` or namespace aliases).
- CMake `target_include_directories(cpu PUBLIC include)` exposes headers as `<cpu/...>`, `<common/...>`, etc. Use this scheme everywhere.

## Error Handling

- **Log + early return** is the dominant pattern in services/kernel:
- **`assert`** for programming invariants that should never fail in release — used sparingly (e.g. `src/emu/kernel/src/svc.cpp:1006` `assert(process);`, plus `static_assert` for struct sizes such as `static_assert(sizeof(thread_create_info_expand) == 64)`).
- **`std::optional<T>`** for lookup-style APIs (`io_system::get_raw_path` returns optional in `src/tests/epoc/vfs.cpp`).
- **Exceptions** are NOT used for flow control; the optional `EKA2L1_ENABLE_UNEXPECTED_EXCEPTION_HANDLER` flag (`CMakeLists.txt`) installs a top-level handler that dumps unexpected exceptions rather than propagating them.

## Logging

## Comments

- Use `// TODO`, `// TODO(<user>)`, `// FIXME` to mark known gaps (hundreds exist; e.g. `src/emu/kernel/src/svc.cpp:662` `// TODO (pent0): kernel's home time is currently not accurate enough.`).
- Inline `//` explanations accompany emulated ARM instruction encodings in CPU tests:
- Block `/* Behavior: ... */` comments document Symbian-specific quirks at the top of relevant test/source files (see `src/tests/epoc/services/centralrepo/crebinloader.cpp`).

## Function Design

- Take non-primitive arguments by `const &` (`const std::string &name`, `const std::vector<T> &old_`).
- Take ownership via `std::unique_ptr<T>` by value; return ownership via `std::unique_ptr<T>` (see `eka2l1::arm::make_test_cpu` in `src/emu/cpu/src/12l1r/tests/test_cpu.cpp`).
- Out-parameters are acceptable in legacy-style APIs (`bool read(..., std::uint32_t *result)`).
- `bool` for success/failure.
- `epoc::error` (int32) for syscall/service-style results.
- `std::optional<T>` for "value or not found".
- Raw pointer for non-owning views (`kernel_obj *`, `std::uint8_t *`).

## Module Design

- Headers in `<module>/include/<module>/` are the public surface; everything under `<module>/src/` is private.
- Prefer free functions inside `namespace eka2l1::<module>` for stateless helpers; classes for stateful components.
- One principal class per module is common (`io_system`, `kernel_system`, `r12l1_core`, `central_repo`).

## Build Configuration Notes

- `CMakeLists.txt` (root) sets C++20, requires `-DCUSTOM_LINK_PATH=...` (custom toolchain/sysroot path; build fails with a Chinese error message if unset).
- Device targets are selected by CMake flag: `-DMIYOO_FLIP=ON` (ARMv8.2-a, Cortex-A55), `-DTRIMUI_BRICK=ON` (ARMv8-a, Cortex-A53), default x86_64.
- Optimization is `-Ofast` everywhere.
- Tests are opt-in: `-DEKA2L1_BUILD_TESTS=ON` builds `src/tests/` (Catch2 runner `ekatests`); CPU 12l1r tests are compiled into the `cpu` library itself on ARM32 targets (see `src/emu/cpu/CMakeLists.txt`).

<!-- GSD:conventions-end -->

<!-- GSD:architecture-start source:ARCHITECTURE.md -->

## Architecture

## System Overview

```text

```

## Component Responsibilities

| Component | Responsibility | File |
|-----------|----------------|------|
| SDL frontend (`main_*.cpp`) | Process argv "type" dispatch, SDL2 input loop, DRM/GBM/EGL surface setup, gamepad→key translation | `src/emu/sdl2emu/src/main_mflip.cpp` |
| `native-lib` C API | C-style entry surface (`emu_Emulator_*`) wrapping the global `emulator` state; exposes functions called from `main_*.cpp` | `src/emu/sdl2emu/src/native-lib.cpp` |
| `emulator` struct | Top-level state: owns `system`, drivers, `launcher`, window, pause/quit atomics, semaphores; `stage_one`/`stage_two` init | `src/emu/sdl2emu/include/state.h`, `src/emu/sdl2emu/src/state.cpp` |
| `launcher` | High-level operations (list/launch apps, install devices/packages, screenshots, screen params) bound to `system` | `src/emu/sdl2emu/include/launcher.h`, `src/emu/sdl2emu/src/launcher.cpp` |
| `thread` module | OS thread + graphics thread lifecycle, input event injection | `src/emu/sdl2emu/src/thread.cpp`, `src/emu/sdl2emu/include/thread.h` |
| `system` facade | Pimpl interface exposing the whole emulator to the frontend | `src/emu/system/include/system/epoc.h` |
| `system_impl` | Owns CPU, memory, kernel, device manager, io, timer, disasm, gdbstub, dispatcher, packages; implements `loop()` | `src/emu/system/src/epoc.cpp` |
| `kernel_system` | Symbian kernel objects (threads, processes, chunks, mutexes, semaphores, IPC, syscalls), scheduler | `src/emu/kernel/include/kernel/kernel.h`, `src/emu/kernel/src/kernel.cpp` |
| `thread_scheduler` | Priority-based ready-queue scheduler, context switching | `src/emu/kernel/include/kernel/scheduler.h`, `src/emu/kernel/src/scheduler.cpp` |
| CPU core (`arm::core`) | ARM interpreter/JIT backends: dynarmic, 12l1r JIT, dyncom | `src/emu/cpu/include/cpu/arm_factory.h`, `src/emu/cpu/src/arm_factory.cpp` |
| `memory_system` | Virtual memory, MMU, paging, chunks, host pointers | `src/emu/mem/include/mem/mem.h` |
| `io_system` / vfs | Virtual filesystem with drives c/d/e/z, mounting, file proxying | `src/emu/vfs/include/vfs/vfs.h` |
| `services` (HLE) | ~40 Symbian OS servers reimplemented in C++ (window, fbs, fs, audio, drm, applist, …) | `src/emu/services/src/init.cpp` |
| `dispatch::dispatcher` | Host-side HLE bridges for audio/camera/video/HUI that back certain syscalls | `src/emu/dispatch/include/dispatch/dispatcher.h`, `src/emu/dispatch/src/dispatcher.cpp` |
| `drivers` | Graphics (OpenGL/GLES), audio (cubeb), sensor, camera, video, input; command-list (ITC) based | `src/emu/drivers/include/drivers/itc.h`, `src/emu/drivers/src/driver.cpp` |
| `loader` | Parsers for ROM, E32 images, SIS/SISX, FPSX, MBM, RSC, SVG, etc. | `src/emu/loader/include/loader/*.h` |
| `manager::packages` | SIS package install/uninstall/registry | `src/emu/package/include/package/manager.h` |
| `device_manager` | Installed Symbian device firmware list + current device | `src/emu/system/include/system/devices.h` |
| `config::state` | YAML-backed emulator config (`config.yml`) | `src/emu/config/include/config/config.h` |

## Pattern Overview

- **Pimpl facade:** `system` (`src/emu/system/include/system/epoc.h`) hides `system_impl` (`src/emu/system/src/epoc.cpp`); the frontend never touches subsystems directly, only via `system::get_*()` accessors.
- **C-style ABI boundary:** `native-lib.cpp` exposes `emu_Emulator_*` free functions over a single global `std::unique_ptr<eka2l1::sdl2::emulator> state` — the historical JNI surface (Android), now reused by the SDL2 `main_*.cpp` entry points.
- **Two-stage init:** `emulator::stage_one()` (logger, config, system construction, drive mounting) then `emulator::stage_two()` (device ROM load, audio/sensor drivers, package registry, draw callback) — see `src/emu/sdl2emu/src/state.cpp`.
- **Per-target source selection:** `src/emu/sdl2emu/CMakeLists.txt` picks `main_mflip.cpp`/`main_trimuiBrick.cpp`/`main_ubuntu.cpp` via `MIYOO_FLIP` / `TRIMUI_BRICK` defines.
- **Command-list rendering:** Graphics work is recorded in `drivers::graphics_command_builder` and submitted to the driver thread (`drivers/include/drivers/itc.h`).
- **Host-process HLE:** Symbian servers are reimplemented as C++ `service::server` subclasses registered centrally in `services::init_services` (`src/emu/services/src/init.cpp`).

## Layers

- Purpose: Platform windowing, input, and the user-facing binary (`native` + `menu`).
- Contains: SDL2 window, launcher operations, thread orchestration, per-target `main_*.cpp`.
- Depends on: `system`, `drivers`, `services` (window), `config`, `common`, `cpu`, `package`, SDL2, EGL/GLES/Mali/DRM.
- Used by: The OS (process entry point).
- Purpose: Single owning root of the emulator; lifecycle and `loop()`.
- Location: `src/emu/system/include/system/`, `src/emu/system/src/`.
- Contains: `system`/`system_impl`, `device_manager`, HAL, installation (ROM/RPKG/firmware).
- Depends on: every other emu module.
- Used by: frontend.
- Purpose: Emulated Symbian kernel: objects, scheduler, IPC, syscalls, library manager, timing.
- Depends on: `mem`, `cpu`, `common`, `loader`, `services`.
- Used by: `system_impl`, `services`.
- Purpose: ARM execution. Backends in `src/emu/cpu/src/12l1r/` (JIT), `dynarmic`, `dyncom`; created via `arm::create_core` (`cpu/include/cpu/arm_factory.h`).
- Depends on: `mem`, `common`.
- Used by: `system_impl`, scheduler.
- Purpose: ~40 Symbian OS servers as C++ classes under `src/emu/services/include/services/<name>/`.
- Depends on: `kernel`, `mem`, `drivers`, `dispatch`, `utils`.
- Used by: kernel IPC dispatch, frontend (`window_server`, `fbs_server`, `applist_server`).
- Purpose: Host bridges for media/camera/video that the HLE services delegate to.
- Depends on: `drivers`, `kernel`.
- Used by: `services`, `system_impl`.
- Purpose: Graphics/audio/sensor/camera/video/input with a backend-agnostic command-list (ITC) interface; OpenGL backend under `drivers/src/graphics/backend/`.
- Depends on: external libs (SDL2, cubeb, glad), `common`.
- Used by: frontend, `dispatch`, `services/window`.
- Purpose: Cross-cutting utilities, config, file format loaders, package manager, virtual FS, memory.

## Data Flow

### Primary Emulation Path (per frame / OS step)

### App Launch Path

### Device Install Path

### Input Path

- All long-lived state lives in the global `eka2l1::sdl2::emulator state` (`src/emu/sdl2emu/src/native-lib.cpp:42`), created by `emu_Emulator_startNative`.
- Pause/resume is coordinated with atomics (`should_emu_pause`, `should_graphics_pause`) and `common::semaphore` objects (`pause_sema`, `pause_graphics_sema`, `graphics_sema`).

## Key Abstractions

- Purpose: Single entry to all emulation subsystems.
- Examples: `src/emu/system/include/system/epoc.h` (interface), `src/emu/system/src/epoc.cpp` (`system_impl`).
- Pattern: Pimpl — `system` holds `system_impl *impl`; all methods forward.
- Purpose: Guest OS kernel state and cooperative/preemptive scheduling.
- Examples: `src/emu/kernel/include/kernel/kernel.h:275`, `src/emu/kernel/include/kernel/scheduler.h`.
- Pattern: Central kernel object owns all `kernel_obj`s referenced through `object_ix` handles.
- Purpose: ARM execution backend, swappable via `arm::create_core(monitor, arm_type)`.
- Examples: `src/emu/cpu/include/cpu/arm_interface.h`, `arm_dynarmic.h`, `12l1r/` JIT.
- Pattern: Strategy/factory — backends implement `arm::core`.
- Purpose: Reimplement a Symbian server; handle IPC opcodes.
- Examples: `src/emu/services/include/services/window/window.h`, `services/fbs/fbs.h`, `services/fs/fs.h`.
- Pattern: Registered centrally in `service::init_services(system*)` (`src/emu/services/src/init.cpp`).
- Purpose: Decouple render/audio command recording from execution thread.
- Examples: `src/emu/drivers/include/drivers/itc.h` (`graphics_command_builder`, `command_list`).
- Pattern: Command buffer / immediate-mode recording then `submit_command_list`.
- Purpose: App/device/package/screen operations the UI needs.
- Examples: `src/emu/sdl2emu/include/launcher.h`.
- Pattern: Facade aggregating pointers to `system`, `applist_server`, `window_server`, `fbs_server`, `rights_server`.

## Entry Points

- Location: `src/emu/sdl2emu/src/main_mflip.cpp:822` (Miyoo Flip), `main_trimuiBrick.cpp`, `main_ubuntu.cpp`.
- Triggers: OS launches the `native` binary with argv[1] = type (0=install firmware, 1=install app, 2/4=launch app, 3=list, 5=rescan).
- Responsibilities: Read `size.cfg`, init DRM/GBM, dispatch to `emu_Emulator_*`, run SDL2 event loop, translate input, teardown.
- Location: `src/emu/sdl2emu/src/menu_mflip.cpp` (+ trimui/ubuntu variants).
- Responsibilities: Symbian emulator settings UI (devices, packages, language) rendered with SDL2 + SDL2_ttf.
- Location: `src/emu/sdl2emu/src/native-lib.cpp:93`, `:106`.
- Triggers: Called from `main_*.cpp` for each operation type.
- Responsibilities: Construct the global `emulator` state, run `stage_one`/`stage_two`, spawn the OS and graphics threads.

## Architectural Constraints

- **Threading:** Three host threads — OS emulation thread (`os_thread`, `src/emu/sdl2emu/src/thread.cpp:120`), graphics driver thread (`graphics_driver_thread`, `:97`), and the SDL2 event/main thread in `main_*.cpp`. They synchronize with `common::semaphore`/`common::event` and atomics in the `emulator` struct. The OS thread holds `system_impl::mut` during each `loop()`.
- **Global state:** The single `std::unique_ptr<eka2l1::sdl2::emulator> state` global in `src/emu/sdl2emu/src/native-lib.cpp:42` plus module-level globals in `main_*.cpp` (e.g. `gbm_device`, `g_gameControllers`, keymap ints). `eka2l1::drivers::ui::launcher_instance` (`state.cpp:162`) is a global pointer used by dialog code.
- **Per-platform code via CMake defines:** `MIYOO_FLIP`, `TRIMUI_BRICK`, `LINUX_SDL2` select source files and link libraries (`src/emu/sdl2emu/CMakeLists.txt`); `CMakeLists.txt:12` sets per-target compiler flags (`-march=armv8.2-a+crc+fp16 -mcpu=cortex-a55` for Miyoo Flip, `armv8-a+crc ... cortex-a53` for Trimui Brick).
- **C++20 required:** `set(CMAKE_CXX_STANDARD 20)` (`CMakeLists.txt:24`); Clang 14+ recommended.
- **`CUSTOM_LINK_PATH` mandatory:** Root `CMakeLists.txt:7` hard-fails if the external link library path is unset.
- **FFmpeg prebuild required:** `src/external/ffmpeg/linux_*-build.sh` must run before CMake (see README).
- **Pimpl boundary:** Frontend includes only `system/epoc.h`; `system_impl` is fully hidden in `system/src/epoc.cpp`.

## Anti-Patterns

### Global mutable `state` singleton + module-level globals

### Commented-out JNI surface kept in source

### Per-target copy-paste `main_*.cpp` / `menu_*.cpp`

### Mixed-language comments and console output

## Error Handling

- `system_impl::loop()` wraps `symsys->loop()` in `try/catch (std::exception)` only under `#if !defined(NDEBUG)` (`src/emu/sdl2emu/src/thread.cpp:126`); release builds let exceptions propagate.
- Device/package install returns typed results: `package::installation_result`, `device_installation_error`, `zip_mount_error`, `ngage_game_card_install_error` (declared in `src/emu/system/include/system/epoc.h:94`–`108` and `src/emu/package/include/package/common.h`).
- `loadConfig`/`getUid`/`readResolutionAdvanced` in `main_mflip.cpp`/`native-lib.cpp` swallow exceptions and fall back to defaults rather than propagating.
- `LOG_ERROR(SYSTEM, ...)` / `LOG_INFO(FRONTEND_CMDLINE, ...)` via `common/log.h` is the dominant logging path in the core.

## Cross-Cutting Concerns

<!-- GSD:architecture-end -->

<!-- GSD:skills-start source:skills/ -->

## Project Skills

No project skills found. Add skills to any of: `.claude/skills/`, `.agents/skills/`, `.cursor/skills/`, `.github/skills/`, or `.codex/skills/` with a `SKILL.md` index file.
<!-- GSD:skills-end -->

<!-- GSD:workflow-start source:GSD defaults -->

## GSD Workflow Enforcement

Before using Edit, Write, or other file-changing tools, start work through a GSD command so planning artifacts and execution context stay in sync.

Use these entry points:

- `/gsd-quick` for small fixes, doc updates, and ad-hoc tasks
- `/gsd-debug` for investigation and bug fixing
- `/gsd-execute-phase` for planned phase work

Do not make direct repo edits outside a GSD workflow unless the user explicitly asks to bypass it.
<!-- GSD:workflow-end -->

<!-- GSD:profile-start -->

## Developer Profile

> Profile not yet configured. Run `/gsd-profile-user` to generate your developer profile.
> This section is managed by `generate-claude-profile` -- do not edit manually.
<!-- GSD:profile-end -->
