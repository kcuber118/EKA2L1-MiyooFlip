<!-- refreshed: 2026-07-27 -->
# Architecture

**Analysis Date:** 2026-07-27

## System Overview

EKA2L1 is a Symbian OS (EPOC) emulator. This fork (`EKA2L1-MiyooFlip`) ports the SDL2 desktop frontend to three Linux/SDL2 handheld targets: Miyoo Flip, Trimui Brick, and x86_64 Ubuntu. The emulator is structured as a layered C++20 codebase where a frontend (`sdl2emu`) drives a Pimpl facade (`system`) that owns all emulation subsystems (CPU, memory, kernel, HLE services, drivers).

```text
┌──────────────────────────────────────────────────────────────────────────┐
│                         SDL2 FRONTEND (per-target)                        │
│  `main_mflip.cpp` / `main_trimuiBrick.cpp` / `main_ubuntu.cpp`            │
│  SDL event loop, gamepad→Symbian key mapping, DRM/GBM surface handoff     │
├──────────────────────────────────────────────────────────────────────────┤
│                         native-lib C-style API                            │
│  `sdl2emu/src/native-lib.cpp`  (emu_Emulator_* free functions + globals)  │
│         │             │                                                  │
│         ▼             ▼                                                  │
│  `emulator` struct   `launcher`  class                                   │
│  `sdl2emu/.../state.h`   `sdl2emu/.../launcher.h`                         │
│  owns threads, drivers, system ptr                                       │
├──────────────────────────────────────────────────────────────────────────┤
│                          `eka2l1::system` FACADE                          │
│  `system/include/system/epoc.h` (header)  ▸  impl: `system/src/epoc.cpp`  │
│  Pimpl over `system_impl`; `loop()` = single OS emulation step            │
├──────────────┬───────────────┬──────────────┬────────────┬───────────────┤
│   KERNEL     │     CPU       │   MEMORY     │   I/O      │   SERVICES    │
│ `kernel/`    │  `cpu/`       │  `mem/`      │ `vfs/`     │ `services/`   │
│ scheduler,   │  dynarmic /   │  MMU, pages, │ virtual    │ HLE servers   │
│ threads, IPC │  12l1r JIT,   │  chunks      │ drives     │ (window,fbs,  │
│ syscalls     │  dyncom       │              │ (c/d/e/z)  │  fs, audio..) │
├──────────────┴───────────────┴──────────────┴────────────┴───────────────┤
│   DISPATCH (HLE host bridges)    │   DRIVERS (graphics/audio/sensor/...)  │
│   `dispatch/`                    │   `drivers/`  (OpenGL/GLES via ITC)     │
├──────────────────────────────────┴────────────────────────────────────────┤
│   SUPPORT: `common/` `loader/` `package/` `config/` `utils/` `j2me/`      │
└───────────────────────────────────────────────────────────────────────────┘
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

**Overall:** Layered emulator with a Pimpl facade + host-driven HLE.

**Key Characteristics:**
- **Pimpl facade:** `system` (`src/emu/system/include/system/epoc.h`) hides `system_impl` (`src/emu/system/src/epoc.cpp`); the frontend never touches subsystems directly, only via `system::get_*()` accessors.
- **C-style ABI boundary:** `native-lib.cpp` exposes `emu_Emulator_*` free functions over a single global `std::unique_ptr<eka2l1::sdl2::emulator> state` — the historical JNI surface (Android), now reused by the SDL2 `main_*.cpp` entry points.
- **Two-stage init:** `emulator::stage_one()` (logger, config, system construction, drive mounting) then `emulator::stage_two()` (device ROM load, audio/sensor drivers, package registry, draw callback) — see `src/emu/sdl2emu/src/state.cpp`.
- **Per-target source selection:** `src/emu/sdl2emu/CMakeLists.txt` picks `main_mflip.cpp`/`main_trimuiBrick.cpp`/`main_ubuntu.cpp` via `MIYOO_FLIP` / `TRIMUI_BRICK` defines.
- **Command-list rendering:** Graphics work is recorded in `drivers::graphics_command_builder` and submitted to the driver thread (`drivers/include/drivers/itc.h`).
- **Host-process HLE:** Symbian servers are reimplemented as C++ `service::server` subclasses registered centrally in `services::init_services` (`src/emu/services/src/init.cpp`).

## Layers

**Frontend (`src/emu/sdl2emu/`):**
- Purpose: Platform windowing, input, and the user-facing binary (`native` + `menu`).
- Contains: SDL2 window, launcher operations, thread orchestration, per-target `main_*.cpp`.
- Depends on: `system`, `drivers`, `services` (window), `config`, `common`, `cpu`, `package`, SDL2, EGL/GLES/Mali/DRM.
- Used by: The OS (process entry point).

**Facade (`src/emu/system/`):**
- Purpose: Single owning root of the emulator; lifecycle and `loop()`.
- Location: `src/emu/system/include/system/`, `src/emu/system/src/`.
- Contains: `system`/`system_impl`, `device_manager`, HAL, installation (ROM/RPKG/firmware).
- Depends on: every other emu module.
- Used by: frontend.

**Kernel (`src/emu/kernel/`):**
- Purpose: Emulated Symbian kernel: objects, scheduler, IPC, syscalls, library manager, timing.
- Depends on: `mem`, `cpu`, `common`, `loader`, `services`.
- Used by: `system_impl`, `services`.

**CPU (`src/emu/cpu/`):**
- Purpose: ARM execution. Backends in `src/emu/cpu/src/12l1r/` (JIT), `dynarmic`, `dyncom`; created via `arm::create_core` (`cpu/include/cpu/arm_factory.h`).
- Depends on: `mem`, `common`.
- Used by: `system_impl`, scheduler.

**Services / HLE (`src/emu/services/`):**
- Purpose: ~40 Symbian OS servers as C++ classes under `src/emu/services/include/services/<name>/`.
- Depends on: `kernel`, `mem`, `drivers`, `dispatch`, `utils`.
- Used by: kernel IPC dispatch, frontend (`window_server`, `fbs_server`, `applist_server`).

**Dispatch (`src/emu/dispatch/`):**
- Purpose: Host bridges for media/camera/video that the HLE services delegate to.
- Depends on: `drivers`, `kernel`.
- Used by: `services`, `system_impl`.

**Drivers (`src/emu/drivers/`):**
- Purpose: Graphics/audio/sensor/camera/video/input with a backend-agnostic command-list (ITC) interface; OpenGL backend under `drivers/src/graphics/backend/`.
- Depends on: external libs (SDL2, cubeb, glad), `common`.
- Used by: frontend, `dispatch`, `services/window`.

**Support (`src/emu/common|config|loader|package|utils|vfs|mem/`):**
- Purpose: Cross-cutting utilities, config, file format loaders, package manager, virtual FS, memory.

## Data Flow

### Primary Emulation Path (per frame / OS step)

1. **OS thread loop** — `os_thread` repeatedly calls `state.symsys->loop()` (`src/emu/sdl2emu/src/thread.cpp:128`).
2. **system_impl::loop** locks `mut`, picks current thread, runs CPU (`src/emu/system/src/epoc.cpp:685`).
3. **CPU run** executes guest ARM instructions for the thread's remaining screen ticks (`cpu->run(...)`).
4. **Reschedule** — `kern_->reschedule()` invokes `thread_scheduler` to pick the next ready thread by priority and switch context (`src/emu/kernel/src/scheduler.cpp:164`).
5. **Render callback** — when a screen's redraw flag flips, `emulator::register_draw_callback` builds a graphics command list via `launcher->draw(...)` and submits it to the graphics driver (`src/emu/sdl2emu/src/state.cpp:66`).
6. **Graphics thread** — `graphics_driver_thread` runs the driver loop, swapping buffers via the SDL2 window's display hook (`src/emu/sdl2emu/src/thread.cpp:97`).

### App Launch Path

1. Frontend calls `emu_Emulator_launchApp(uid)` (`src/emu/sdl2emu/src/native-lib.cpp:230`).
2. Delegates to `launcher::launch_app(uid)` (`src/emu/sdl2emu/src/launcher.cpp`).
3. `launcher` resolves the app via `applist_server` and asks the kernel/lib manager to load the E32 image and start the process.

### Device Install Path

1. Frontend calls `emu_Emulator_installDevice(rpkg, rom, install_rpkg)` (`src/emu/sdl2emu/src/native-lib.cpp:87`).
2. `launcher::install_device` → `system::install_package`/RPKG installer (`src/emu/system/src/installation/rpkg.cpp`).
3. ROM is parsed by `loader::rom` and mounted as drive Z.

### Input Path

1. SDL2 gamepad/keyboard event in `main_*.cpp` is translated through `key2key`/`joy2emu` to a Symbian keycode.
2. `emu_Emulator_pressKey` → `press_key(*state, ...)` builds a `drivers::input_event` and queues it on the `window_server` (`src/emu/sdl2emu/src/thread.cpp:244`).

**State Management:**
- All long-lived state lives in the global `eka2l1::sdl2::emulator state` (`src/emu/sdl2emu/src/native-lib.cpp:42`), created by `emu_Emulator_startNative`.
- Pause/resume is coordinated with atomics (`should_emu_pause`, `should_graphics_pause`) and `common::semaphore` objects (`pause_sema`, `pause_graphics_sema`, `graphics_sema`).

## Key Abstractions

**`eka2l1::system` facade:**
- Purpose: Single entry to all emulation subsystems.
- Examples: `src/emu/system/include/system/epoc.h` (interface), `src/emu/system/src/epoc.cpp` (`system_impl`).
- Pattern: Pimpl — `system` holds `system_impl *impl`; all methods forward.

**`kernel_system` + `thread_scheduler`:**
- Purpose: Guest OS kernel state and cooperative/preemptive scheduling.
- Examples: `src/emu/kernel/include/kernel/kernel.h:275`, `src/emu/kernel/include/kernel/scheduler.h`.
- Pattern: Central kernel object owns all `kernel_obj`s referenced through `object_ix` handles.

**`arm::core` (pluggable CPU):**
- Purpose: ARM execution backend, swappable via `arm::create_core(monitor, arm_type)`.
- Examples: `src/emu/cpu/include/cpu/arm_interface.h`, `arm_dynarmic.h`, `12l1r/` JIT.
- Pattern: Strategy/factory — backends implement `arm::core`.

**`service::server` (HLE servers):**
- Purpose: Reimplement a Symbian server; handle IPC opcodes.
- Examples: `src/emu/services/include/services/window/window.h`, `services/fbs/fbs.h`, `services/fs/fs.h`.
- Pattern: Registered centrally in `service::init_services(system*)` (`src/emu/services/src/init.cpp`).

**Drivers command-list (ITC):**
- Purpose: Decouple render/audio command recording from execution thread.
- Examples: `src/emu/drivers/include/drivers/itc.h` (`graphics_command_builder`, `command_list`).
- Pattern: Command buffer / immediate-mode recording then `submit_command_list`.

**`launcher` (frontend service layer):**
- Purpose: App/device/package/screen operations the UI needs.
- Examples: `src/emu/sdl2emu/include/launcher.h`.
- Pattern: Facade aggregating pointers to `system`, `applist_server`, `window_server`, `fbs_server`, `rights_server`.

## Entry Points

**Process `main`:**
- Location: `src/emu/sdl2emu/src/main_mflip.cpp:822` (Miyoo Flip), `main_trimuiBrick.cpp`, `main_ubuntu.cpp`.
- Triggers: OS launches the `native` binary with argv[1] = type (0=install firmware, 1=install app, 2/4=launch app, 3=list, 5=rescan).
- Responsibilities: Read `size.cfg`, init DRM/GBM, dispatch to `emu_Emulator_*`, run SDL2 event loop, translate input, teardown.

**`menu` binary:**
- Location: `src/emu/sdl2emu/src/menu_mflip.cpp` (+ trimui/ubuntu variants).
- Responsibilities: Symbian emulator settings UI (devices, packages, language) rendered with SDL2 + SDL2_ttf.

**`emu_Emulator_startNative` / `_install`:**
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

**What happens:** `src/emu/sdl2emu/src/native-lib.cpp:42` holds a single `std::unique_ptr<eka2l1::sdl2::emulator> state`, and every `emu_Emulator_*` function dereferences it with no null checks. `main_mflip.cpp` adds further globals (`gbm_device`, `g_gameControllers`, `joymouseX/Y`, keymap ints).
**Why it's wrong:** Cannot run two emulator instances; global lifecycle is implicit (created by `startNative`, recreated by `rescanDevices` at `native-lib.cpp:294`); tests/isolation impossible.
**Do this instead:** Keep the single-instance model but thread the `emulator&` explicitly into `emu_Emulator_*` functions (or a small context struct) rather than relying on the file-scope global; gate every access on `state != nullptr`.

### Commented-out JNI surface kept in source

**What happens:** `src/emu/sdl2emu/src/native-lib.cpp` retains large blocks of commented `Java_com_github_eka2l1_emu_Emulator_*` JNI functions (lines ~332–449) alongside the C functions that replaced them.
**Why it's wrong:** Dead code inflates the file and obscures the live ABI; risks accidental re-coupling to Android.
**Do this instead:** Delete the JNI blocks or move them to a documented `ATTIC`/`android-legacy` file with a pointer in the commit history.

### Per-target copy-paste `main_*.cpp` / `menu_*.cpp`

**What happens:** `main_mflip.cpp`, `main_trimuiBrick.cpp`, `main_ubuntu.cpp` (and the `menu_*` triple) are near-duplicate ~1200-line files differing mainly in DRM/GBM setup and keymap constants.
**Why it's wrong:** Bug fixes and behavior changes must be applied three times; divergence is likely.
**Do this instead:** Extract the shared SDL2 event loop, key mapping, and `emu_Emulator_*` dispatch into a common `main_common.cpp` and let each target file provide only its surface-init and keymap overrides.

### Mixed-language comments and console output

**What happens:** `main_mflip.cpp` / `native-lib.cpp` use Chinese-language comments and `printf`/`cout` debug strings (e.g. `printf("用法: ./natvie type arg1 arg2...\n")`) and a hand-rolled `wout` debug logger writing to `wlog.txt`.
**Why it's wrong:** Inconsistent with the English `LOG_*` framework (`common/log.h`) used elsewhere; debug spam on stdout/stderr in production.
**Do this instead:** Route all diagnostics through `common::log` (`LOG_INFO(FRONTEND_CMDLINE, ...)` as already used in `state.cpp`) and remove the `wout` helpers.

## Error Handling

**Strategy:** Mixed — exceptions are caught at the OS-thread boundary in debug builds only; most code uses boolean/enum return values and `LOG_ERROR`.

**Patterns:**
- `system_impl::loop()` wraps `symsys->loop()` in `try/catch (std::exception)` only under `#if !defined(NDEBUG)` (`src/emu/sdl2emu/src/thread.cpp:126`); release builds let exceptions propagate.
- Device/package install returns typed results: `package::installation_result`, `device_installation_error`, `zip_mount_error`, `ngage_game_card_install_error` (declared in `src/emu/system/include/system/epoc.h:94`–`108` and `src/emu/package/include/package/common.h`).
- `loadConfig`/`getUid`/`readResolutionAdvanced` in `main_mflip.cpp`/`native-lib.cpp` swallow exceptions and fall back to defaults rather than propagating.
- `LOG_ERROR(SYSTEM, ...)` / `LOG_INFO(FRONTEND_CMDLINE, ...)` via `common/log.h` is the dominant logging path in the core.

## Cross-Cutting Concerns

**Logging:** `common/log.h` with categorized log classes (`FRONTEND_CMDLINE`, `SYSTEM`, etc.); configured by `conf.log_filter` parsed in `emulator::stage_one` (`src/emu/sdl2emu/src/state.cpp:119`). Note: the MiyooFlip frontend largely bypasses this in favor of `printf`/`std::cout`.

**Validation:** Loader/parse functions validate formats and return bool/enum; the frontend (`native-lib.cpp` `readResolutionAdvanced`, `loadConfig`) validates text config with try/catch fallbacks.

**Authentication:** Not applicable (offline emulator). DRM/rights handling for N-Gage games lives in `services/drm/rights` and `launcher::install_ngage_game` / `install_ng2_game_licenses`.

**Configuration:** `config::state` (`src/emu/config/include/config/config.h`) serialized to `config.yml` (yaml-cpp); `keymap.cfg` (JSON via bundled cJSON in `sdl2emu/src/cJSON.c`) and `size.cfg` (plain text) are read directly by the frontend.

---

*Architecture analysis: 2026-07-27*
