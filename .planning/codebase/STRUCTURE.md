# Codebase Structure

**Analysis Date:** 2026-07-27

## Directory Layout

```
EKA2L1-MiyooFlip/
├── CMakeLists.txt          # Root build: C++20, per-target flags (MIYOO_FLIP/TRIMUI_BRICK), options
├── README.MD               # Bilingual (中文/English) build & usage docs
├── LICENSE                 # GPL-3.0
├── keymap.cfg              # JSON gamepad→Symbian keymap (read by main_*.cpp)
├── size.cfg                # Display resolution (e.g. "640 480"), read by readResolutionAdvanced
├── .gitmodules             # ~35 vendored submodules under src/external
├── cmake/                  # CMake helpers (FindWayland, Symbian.cmake, PackageManager, ...)
├── src/
│   ├── emu/                # ALL first-party emulator C++ modules
│   │   ├── sdl2emu/        # SDL2 frontend (entry points + launcher)  ◂ builds `native` + `menu`
│   │   ├── system/         # `system`/`system_impl` facade, devices, HAL, install
│   │   ├── kernel/         # Symbian kernel: scheduler, threads, IPC, syscalls
│   │   ├── cpu/            # ARM cores: 12l1r JIT, dynarmic, dyncom
│   │   ├── mem/            # Memory system / MMU / paging
│   │   ├── vfs/            # Virtual filesystem (drives c/d/e/z)
│   │   ├── services/       # ~40 HLE Symbian servers
│   │   ├── dispatch/       # Host-side HLE bridges (audio/camera/video)
│   │   ├── drivers/        # Graphics/audio/sensor/camera/video/input + ITC
│   │   ├── loader/         # ROM/E32/SIS/FPSX/MBM/RSC/SVG parsers
│   │   ├── package/        # SIS package manager + installers
│   │   ├── common/         # Shared utilities (log, path, cvt, container, sync, ...)
│   │   ├── config/         # YAML config + per-app settings
│   │   ├── utils/          # Symbian data-structure helpers (des, panic, ...)
│   │   ├── bridge/         # Bridge types between guest/host
│   │   ├── gdbstub/        # GDB remote debugging stub
│   │   ├── j2me/           # Java ME app list support
│   │   ├── ldd/            # Logical device drivers collection
│   │   ├── disasm/         # Capstone-backed disassembler
│   │   └── scripting/      # Lua scripting bindings (optional)
│   ├── external/           # Vendored 3rd-party libs (submodules): dynarmic, SDL2 deps,
│   │                       #   ffmpeg, cubeb, spdlog, fmt, mbedtls, lunasvg, glm, glad,
│   │                       #   pugixml, yaml-cpp, sqlite3, re2, miniz, capstone, ...
│   ├── patch/              # Symbian DLL patches built with Symbian SDK (build.py, per-dll dirs)
│   ├── tools/              # Optional CLI tools (exportyml, fpsxdump, gdrdump, mbm2bmp, ...)
│   ├── tests/              # Catch2 unit tests (EKA2L1_BUILD_TESTS)
│   ├── intests/            # Integration test assets + expected outputs
│   └── scripts/            # Game-specific Lua fix scripts (aq_crash_fix.lua, etc.)
└── .planning/codebase/     # Generated codebase-map docs (this file)
```

## Directory Purposes

**`src/emu/sdl2emu/` (the SDL2 frontend):**
- Purpose: Builds the user-facing `native` emulator binary and `menu` settings binary for Linux/SDL2 handhelds.
- Contains: per-target `main_*.cpp` / `menu_*.cpp` entry points, plus shared `native-lib.cpp`, `launcher.cpp`, `state.cpp`, `thread.cpp`, `emu_window_sdl2.cpp`, bundled `cJSON.c/.h`.
- Key files: `src/emu/sdl2emu/CMakeLists.txt` (selects per-target sources & link libs), `src/emu/sdl2emu/src/main_mflip.cpp`, `src/emu/sdl2emu/src/native-lib.cpp`, `src/emu/sdl2emu/include/state.h`, `src/emu/sdl2emu/include/launcher.h`.

**`src/emu/<module>/include/<module>/` + `src/<module>/src/` (every emu module):**
- Purpose: Each module follows a uniform `include/<module_name>/` (public headers, included as `<module_name>/foo.h`) + `src/` (implementation) split.
- Contains: Headers expose the public API; `.cpp` files are private to the module's CMake target.

**`src/external/`:**
- Purpose: Third-party dependencies vendored as git submodules (see `.gitmodules`).
- Contains: dynarmic, ext-boost, ffmpeg (must be prebuilt), cubeb, spdlog, fmt, mbedtls, lunasvg, freetype, glad, glfw, glm, libtess2, libuv, miniupnp, miniz, pugixml, re2, sdl2 (+ cmake scripts), SDL_GameControllerDB, sqlite3, stb, thread-pool, TinySoundFont, uvlooper, uvw, xxHash, yaml-cpp, capstone, Catch2, RectangleBinPack, miniBAE, libcxxabi, libdemangle, libfat.
- Note: Do not edit here; treat as read-only upstream code.

**`src/patch/`:**
- Purpose: Replacement Symbian DLLs (built with the Symbian SDK) copied into the ROM drive at stage two to fix emulator gaps.
- Contains: `build.py` / `patch_build.py` build scripts, one subdir per patched DLL (`avkonfep/`, `scdv/`, `mediaclientaudio/`, `goommonitor/`, ...) each with Symbian-style `group/`, `inc/`, `src/`, `eabi/` layout, plus `priv/` private components.
- Build: gated by `EKA2L1_BUILD_PATCH` and `cmake/Symbian.cmake` (`add_symbian_patch`, `add_symbian_project`).

**`src/tools/`:**
- Purpose: Standalone CLI utilities for inspecting Symbian file formats.
- Contains: `exportyml`, `fpsxdump`, `gdrdump`, `mbm2bmp`, `rofsdump`, `skninfo` (each with its own `src/`).
- Build: gated by `EKA2L1_BUILD_TOOLS`.

**`src/tests/` and `src/intests/`:**
- Purpose: Catch2 unit tests (`tests/common`, `tests/epoc/`) and integration tests with assets/expected outputs (`intests/assets`, `intests/expected`).
- Build: gated by `EKA2L1_BUILD_TESTS` (`enable_testing()`).

**`src/scripts/`:**
- Purpose: Lua fix scripts applied at runtime to specific games (e.g. `aq_crash_fix.lua`, `hero_of_sparta_crash_fix.lua`).
- Used only when `EKA2L1_ENABLE_SCRIPTING_ABILITY` is on.

**`cmake/`:**
- Purpose: CMake modules — `Symbian.cmake` (patch build macros), `FindWayland.cmake`, `FindGTK3.cmake`, `FindLibClang.cmake`, `PackageManager.cmake`, `FileUtils.cmake`, `DolphinPostprocessBundle.cmake`.

## Key File Locations

**Entry Points:**
- `src/emu/sdl2emu/src/main_mflip.cpp`: `main()` for Miyoo Flip (argv-type dispatch + SDL2 loop).
- `src/emu/sdl2emu/src/main_trimuiBrick.cpp`: `main()` for Trimui Brick.
- `src/emu/sdl2emu/src/main_ubuntu.cpp`: `main()` for x86_64 Ubuntu.
- `src/emu/sdl2emu/src/menu_mflip.cpp` (+ trimui/ubuntu): `menu` settings binary entry.
- `src/emu/sdl2emu/src/native-lib.cpp:93`: `emu_Emulator_startNative` — constructs global `emulator` state and spawns OS/graphics threads.
- `src/emu/sdl2emu/src/thread.cpp:147`: `emulator_entry(emulator&, ...)` — the real init orchestrator (stage_one → stage_two → spawn threads).

**Configuration:**
- `CMakeLists.txt`: root build config, C++20, per-target flags & options.
- `src/emu/sdl2emu/CMakeLists.txt`: per-target source selection + link libraries.
- `keymap.cfg`: JSON gamepad keymap (consumed by `main_*.cpp::loadConfig` via cJSON).
- `size.cfg`: display resolution text.
- `src/emu/config/include/config/config.h`: `config::state` (serialized to `config.yml`).
- `src/emu/common/include/common/configure.h.in`: generated `configure.h` (build-time defines).

**Core Logic:**
- `src/emu/system/include/system/epoc.h`: `system` facade interface.
- `src/emu/system/src/epoc.cpp`: `system_impl` (owns everything) + `loop()`.
- `src/emu/kernel/include/kernel/kernel.h`: `kernel_system`.
- `src/emu/kernel/include/kernel/scheduler.h` / `src/emu/kernel/src/scheduler.cpp`: `thread_scheduler`.
- `src/emu/cpu/include/cpu/arm_factory.h`: `arm::create_core` (CPU backend factory).
- `src/emu/services/src/init.cpp`: `service::init_services` registers all HLE servers.
- `src/emu/dispatch/include/dispatch/dispatcher.h`: HLE host dispatcher.
- `src/emu/drivers/include/drivers/itc.h`: graphics command-list / driver interface.

**Testing:**
- `src/tests/`: Catch2 unit tests.
- `src/intests/`: integration test harness, assets, expected outputs.

## Naming Conventions

**Files (first-party):**
- Headers: lowercase, snake_case, `.h` — e.g. `kernel.h`, `arm_factory.h`, `chunkyseri.h`.
- Sources: lowercase, snake_case, `.cpp` — e.g. `scheduler.cpp`, `arm_dynarmic.cpp`.
- C sources: `.c` for vendored C (e.g. `src/emu/sdl2emu/src/cJSON.c`).
- Per-target variants suffixed with the platform: `main_mflip.cpp`, `main_trimuiBrick.cpp`, `main_ubuntu.cpp`, `menu_*.cpp`.

**Include paths:**
- Public headers are included as `<module_name>/<file>.h` (the `include/<module_name>/` dir maps 1:1 to the include prefix), e.g. `#include <kernel/kernel.h>`, `#include <drivers/itc.h>`, `#include <services/window/window.h>`, `#include <system/epoc.h>`. Frontend-internal headers use bare names: `#include <state.h>`, `#include <launcher.h>`.

**Directories:**
- Module name = lowercase single word (`kernel`, `cpu`, `mem`, `vfs`, `services`, `drivers`, `dispatch`, `loader`, `package`, `common`, `config`, `utils`).
- Each module has exactly `include/<module>/` + `src/`.

**Namespaces:**
- Root: `eka2l1`.
- Sub-namespaces mirror modules/layers: `eka2l1::kernel`, `eka2l1::arm`, `eka2l1::drivers`, `eka2l1::epoc`, `eka2l1::dispatch`, `eka2l1::service`, `eka2l1::loader`, `eka2l1::manager`, `eka2l1::j2me`, `eka2l1::hle`, `eka2l1::common`, `eka2l1::config`, `eka2l1::sdl2` (frontend).

**CMake targets:**
- Module libraries: short names (`common`, `cpu`, `drivers`, `epoc`, `epockern`, `epocservs`, `epocpkg`) — see `src/emu/sdl2emu/CMakeLists.txt` `target_link_libraries`.
- Executables: `native` (emulator) and `menu` (settings).

**CMake options/defines:**
- `EKA2L1_BUILD_TOOLS`, `EKA2L1_BUILD_TESTS`, `EKA2L1_ENABLE_SCRIPTING_ABILITY`, `EKA2L1_BUILD_VULKAN_BACKEND`, `EKA2L1_BUILD_PATCH`, `EKA2L1_ENABLE_DISCORD_RICH_PRESENCE`, `EKA2L1_ENABLE_UNEXPECTED_EXCEPTION_HANDLER`, `LINUX_SDL2`, `MIYOO_FLIP`, `TRIMUI_BRICK`, `CUSTOM_LINK_PATH`, `CI`.

## Where to Add New Code

**New HLE Symbian server:**
- Headers: `src/emu/services/include/services/<server_name>/<server_name>.h`.
- Source: `src/emu/services/src/<server_name>/<server_name>.cpp`.
- Register it in `service::init_services` (`src/emu/services/src/init.cpp`) — add the `#include` and the construction call alongside the existing ~40 servers.
- Add the subdir to `src/emu/services/CMakeLists.txt`.

**New Symbian kernel object / kernel feature:**
- Header under `src/emu/kernel/include/kernel/`, source under `src/emu/kernel/src/`; integrate with `kernel_system` in `src/emu/kernel/include/kernel/kernel.h`.

**New file-format loader:**
- Header in `src/emu/loader/include/loader/<format>.h`, source in `src/emu/loader/src/<format>.cpp` (see existing `rom.h`, `e32img.h`, `sis.h`).

**New CPU backend:**
- Implement `arm::core` (`src/emu/cpu/include/cpu/arm_interface.h`); wire into `arm::create_core` in `src/emu/cpu/src/arm_factory.cpp` and the `arm_emulator_type` enum.

**New driver backend (graphics/audio/...):**
- Add under `src/emu/drivers/src/<subsystem>/backend/`; expose via the existing factory (e.g. `drivers::create_graphics_driver`).

**New frontend operation (callable from `main_*.cpp`):**
- Add a method to `launcher` (`src/emu/sdl2emu/include/launcher.h` → `src/emu/sdl2emu/src/launcher.cpp`).
- Expose it as an `emu_Emulator_*` free function in `src/emu/sdl2emu/src/native-lib.cpp` (this is the C-style ABI the entry points call).
- If it needs a new argv "type", add a case in all three `main_*.cpp` files (`main_mflip.cpp`, `main_trimuiBrick.cpp`, `main_ubuntu.cpp`).

**New shared utility:**
- `src/emu/common/include/common/<util>.h` + `src/emu/common/src/<util>.cpp` (e.g. `log.h`, `path.h`, `sync.h`, `container.h`).

**New game-specific Lua fix script:**
- `src/scripts/<game>_fix.lua` (only loaded when scripting is enabled).

**New Symbian DLL patch:**
- `src/patch/<dll_name>/` with `group/`+`inc/`+`src/`+`eabi/` Symbian layout; register via `add_symbian_patch(<name>)` in `src/patch/CMakeLists.txt` and add to the `add_dependencies` lists in `src/emu/sdl2emu/CMakeLists.txt`.

**Tests:**
- Unit: `src/tests/<module>/<thing>_test.cpp` (Catch2); integration: `src/intests/src/<area>/`.

## Special Directories

**`src/external/`:**
- Purpose: Vendored third-party libraries as git submodules.
- Generated: No (submodules, pinned in `.gitmodules`).
- Committed: Yes (submodule pointers only; run `git submodule update --init`).

**`build/` (and `build-*/`):**
- Purpose: CMake build output.
- Generated: Yes.
- Committed: No (gitignored).

**`.planning/codebase/`:**
- Purpose: Output of the GSD `map-codebase` command (this document and siblings).
- Generated: Yes.
- Committed: Yes (intended as checked-in reference).

**Runtime data directory (not in repo; created at runtime on the device):**
- Per README: `Emu/NOKIA/` with `compat/`, `patch/`, `resources/`, `scripts/`, `data/` (`devices.yml`, `drives/`, `roms/`), `config.yml`, `app/`. Drives c/d/e/z are mounted from `data/drives/`.

---

*Structure analysis: 2026-07-27*
