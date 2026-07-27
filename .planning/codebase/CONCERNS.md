# Codebase Concerns

**Analysis Date:** 2026-07-27

**Scope note:** This is a port/fork of the EKA2L1 Symbian OS emulator targeting Linux handhelds (Trimui Brick, Miyoo Flip) and x64 Ubuntu. The fork is 4 commits old (commit `e31e2f41` "support TrimuiBrick、MiyooFlip、x64 Ubuntu20" + 3 follow-ups). Concerns below focus on code custom to this port (primarily under `src/emu/sdl2emu/`, plus targeted edits in `src/emu/dispatch/src/screen.cpp`, `src/emu/config/`, `src/emu/services/src/window/screen.cpp`), then upstream inherited issues that affect this port. Paths are repo-relative.

## Tech Debt

### Massive commented-out Android/JNI dead code in launcher
- Issue: `src/emu/sdl2emu/src/launcher.cpp` lines 103-309 and `src/emu/sdl2emu/src/native-lib.cpp` lines 332-449 contain ~350 lines of commented-out Android `JNI`/`JNIEnv` code (e.g. `make_new_bitmap`, `Java_com_github_eka2l1_emu_Emulator_*`, `AndroidBitmap_lockPixels`). These are leftovers from porting the Android frontend to SDL2. Native-lib.cpp still references Android types that no longer exist in the build (e.g. `camera::collection_android`).
- Files: `src/emu/sdl2emu/src/launcher.cpp`, `src/emu/sdl2emu/src/native-lib.cpp`
- Impact: Hurts readability/maintainability of the two largest custom files; obscures the actual SDL2 logic; risks accidental reintroduction of undefined JNI references.
- Fix approach: Delete the commented blocks. If preserving for reference, move to a `docs/android-reference.cpp` snippet or git history. Also remove the dead `collection_android` blocks in `native-lib.cpp`.

### Triplicated per-platform frontend source files
- Issue: The platform entry points and menus are duplicated three times with near-identical logic rather than being parameterized: `main_mflip.cpp` / `main_ubuntu.cpp` / `main_trimuiBrick.cpp` (each ~700-900 lines) and `menu_mflip.cpp` / `menu_ubuntu.cpp` / `menu_trimuiBrick.cpp` (each ~700 lines). CMake selects one per build via `TRIMUI_BRICK`/`MIYOO_FLIP`/else in `src/emu/sdl2emu/CMakeLists.txt`.
- Files: `src/emu/sdl2emu/src/main_*.cpp`, `src/emu/sdl2emu/src/menu_*.cpp`, `src/emu/sdl2emu/CMakeLists.txt`
- Impact: Any fix/improvement (input handling, keymap, file install flow, error handling) must be applied 3 times. Divergence is already visible (e.g. default screen params, render call counts). This is the single biggest source of maintenance risk in the port.
- Fix approach: Extract a shared `main_common.cpp` / `menu_common.cpp` parameterized by a small platform descriptor struct (screen backend, default scale/rotation, joystick mapping). Keep only the platform-specific bootstrap (GBM/DRM init for Miyoo Flip vs EGL/GLESv2 for Trimui/Ubuntu) in the per-platform files.

### `system()` shell calls for internal emulator orchestration
- Issue: The menu programs shell out to `./native` via `system()` to install games, scan games, and refresh firmware, instead of calling the C++ API directly in-process.
- Files: `src/emu/sdl2emu/src/menu_mflip.cpp:515-522,661-662,676-678`, `src/emu/sdl2emu/src/menu_trimuiBrick.cpp:499-522,644,659`, `src/emu/sdl2emu/src/menu_ubuntu.cpp:499-522,642,657`
- Impact: (1) Command-string injection vector — although the currently-interpolated values are integers (`std::to_string(v3Dev)`), the pattern invites future filename injection; (2) fragile inter-process orchestration with no structured error propagation (only `-1` detection); (3) spawns fresh emulator state per invocation, slow on low-end handhelds.
- Fix approach: Call the existing `emu_Emulator_*` functions in `src/emu/sdl2emu/src/native-lib.cpp` (e.g. `emu_Emulator_rescanDevices`, `getApps`) directly from the menu process, or share a common library target. If `system()` is kept, sanitize/quote all interpolated arguments.

### Excessive debug `printf`/`std::cout`/`std::cerr` left in production paths
- Issue: 192 occurrences of raw `printf`/`std::cout`/`std::cerr` across the custom SDL2 frontend (39 in `main_mflip.cpp`, 37 in `main_ubuntu.cpp`, 34 in `main_trimuiBrick.cpp`, 18 in `native-lib.cpp`, 12 in `thread.cpp`, plus per-frame prints like `printf("UP pressed\n")` in `main_mflip.cpp:659,663,667,671`). Many write to stdout every frame or every input event.
- Files: `src/emu/sdl2emu/src/*.cpp` (all custom files except `state.cpp`, `input_dialog.cpp`, `emu_window_sdl2.cpp`)
- Impact: (1) Console/stdout I/O stalls the render/input loop on handhelds where stdout may be a slow TTY or redirected to a file; (2) leaks internal app names/UIDs/icon paths to logs (`launcher.cpp:348` prints every icon path during scan); (3) bypasses the existing `LOG_*` framework (`LOG_INFO`, `LOG_ERROR`, `FRONTEND_CMDLINE`, `FRONTEND_UI`) used elsewhere in the codebase.
- Fix approach: Replace ad-hoc prints with `LOG_INFO`/`LOG_TRACE`/`LOG_ERROR(...)` so they respect `conf.log_filter` and `extensive_logging` gating. Remove per-frame/per-event prints or guard them behind a debug flag.

### C-style manual memory management (`malloc`/`free`) for icon pixel buffers
- Issue: Icon extraction in `launcher.cpp` uses `malloc()`/`free()` for pixel buffers and leaks on several error paths because `free` is only called on the success branch.
- Files: `src/emu/sdl2emu/src/launcher.cpp:464-479` (mif branch frees OK), `:504-525` (mbm branch: `malloc` at 504, `free` only at 520 inside the success `else` — leaked when `convert_to_rgba8888` fails), `:534-577` (else branch: `malloc` at 534, `free` only at 550; unreachable code at 554-575 after `return` at 551).
- Impact: Memory leak on every icon that fails to decode; unreachable mask-decoding block (dead code after early return).
- Fix approach: Replace `malloc`/`free` with `std::vector<std::uint8_t>` (RAII) sized to `width*height*4`, or `std::unique_ptr<std::uint8_t[]>`. Delete the unreachable mask block at lines 554-575.

### `cJSON.c` is a vendored third-party file with known upstream caveats
- Issue: `src/emu/sdl2emu/src/cJSON.c` is a copy of the cJSON library (78 KB) committed into `src/` rather than added as a submodule/git dependency. It carries its own `FIXME: Can overflow here` (line 1851) and `TODO This has O(n^2) runtime` (line 3084) markers, plus raw `sprintf`/`strcpy` (lines 127, 415, 568, 572, 577). It is only used to parse the tiny `keymap.cfg`.
- Files: `src/emu/sdl2emu/src/cJSON.c`, `src/emu/sdl2emu/src/cJSON.h`, consumed by `main_*.cpp::loadConfig()`
- Impact: Adds a heavy dependency for a trivial config; no path to security updates; duplicated in build.
- Fix approach: Either add cJSON as a submodule (consistent with the 30+ existing submodules in `.gitmodules`), or — preferred — replace the JSON keymap parser with a manual parse of the 10 fixed keys (the schema is fixed: `左键`/`右键`/`OK`/`*`/`#`/`0`/`1`/`3`/`7`/`9`), or use the already-linked `yaml-cpp`.

### `-fpermissive` and `-Wno-error` compile flags mask bugs
- Issue: `src/emu/sdl2emu/CMakeLists.txt` applies `-fpermissive` to both `native` and `menu` targets, and root `CMakeLists.txt:52-54` applies `-Wno-error` for Clang.
- Files: `src/emu/sdl2emu/CMakeLists.txt`, `CMakeLists.txt`
- Impact: `-fpermissive` downgrades many C++ standard violations (narrowing, missing `const`, invalid implicit conversions) to warnings or silence; `-Wno-error` means even flagged warnings won't fail the build. Together they let real bugs (and the JNI leftovers, void-pointer arithmetic, C-style casts) compile.
- Fix approach: Remove `-fpermissive`; fix the underlying violations (likely the `reinterpret_cast` on stream pointers and Android leftovers); keep `-Wno-error` only for specific upstream-heavy directories.

## Known Bugs

### `getUid()` returns `1` (silent wrong default) on file error
- Symptoms: Launching via `.st` file falls back to UID `1` instead of erroring, if the `.st` file can't be opened or parsed.
- Files: `src/emu/sdl2emu/src/main_mflip.cpp:776-795` (and equivalents in `main_ubuntu.cpp`, `main_trimuiBrick.cpp`)
- Trigger: Missing/empty `.st` file passed to `./native 4 <path.st>`. The function logs `Error opening file` but `return 1` runs unconditionally — `uid` is uninitialized on the error path, and `1` collides with valid low UIDs.
- Workaround: Ensure `.st` files always exist before launch.

### `get_app_icon_path` returns the wrong path (`.svg` cache path when it actually wrote a `.png`)
- Symptoms: The XML icon path written to `gamelist.xml` points at a `.svg` debinarized cache file even when a `.png` was the actual output. For `.mbm`/default icons the function returns `"default.svg"` regardless of the real written filename.
- Files: `src/emu/sdl2emu/src/launcher.cpp:342-582`
- Trigger: Any `getApps()` scan via `native-lib.cpp::getApps()` (line 185). The mif branch returns `cached_path` (a `.svg`) at line 491 even though line 478 wrote `pngname` (a `.png`); the mbm/else branches return the literal `"default.svg"`.
- Workaround: None; frontend must look for both extensions.

### `loadConfig()` calls `cJSON_Delete` on a NULL-then-parsed object
- Symptoms: If `keymap.cfg` parses but a key like `左键` is missing, `name->valuestring` dereferences NULL inside the `try` block; the `catch` falls back to default keymap but `cJSON_Delete(json)` and `free(data)` at lines 284-285 are skipped (memory leak) because of the early `return -1` at 279.
- Files: `src/emu/sdl2emu/src/main_mflip.cpp:210-288` (and equivalents in `main_ubuntu.cpp`, `main_trimuiBrick.cpp`)
- Trigger: `keymap.cfg` present but missing any of the 10 expected keys.

### Menu button handling — unknown buttons force-quit the emulator
- Symptoms: Pressing any unmapped controller button during gameplay exits the emulator immediately.
- Files: `src/emu/sdl2emu/src/main_mflip.cpp:1154-1158`
- Trigger: The `default:` case in the controller-button switch sets `capturing = false` and calls `sendKey(-1, ...)`. Any controller producing a button code outside the handled set (e.g. extra paddles, touchpad click) silently kills the running Symbian game.
- Workaround: Don't press unmapped buttons.

### Dead/unreachable code in launcher icon path (mbm/else branches)
- Symptoms: Mask bitmap decoding block can never execute.
- Files: `src/emu/sdl2emu/src/launcher.cpp:551-576` — `return "default.svg";` at line 551 makes lines 554-575 unreachable.

## Security Considerations

### Shell command construction in menu programs
- Risk: Potential command injection if filenames or firmware indices ever become non-integer, and fragile process orchestration.
- Files: `src/emu/sdl2emu/src/menu_mflip.cpp:515-519,661-662,676-677`, `src/emu/sdl2emu/src/menu_trimuiBrick.cpp:499-519,644,659`, `src/emu/sdl2emu/src/menu_ubuntu.cpp:499-519,642,657`
- Current mitigation: All currently-interpolated values are numeric (`std::to_string(v3Dev)`, `std::to_string(ngageDev)`), so no live injection vector today. The literal string `"./native 5"` is safe.
- Recommendations: Replace `system()` with `fork`/`execv` of `./native` with an explicit `argv[]` array (no shell), or call the in-process C API. Never interpolate future string inputs (filenames, paths) into a `system()` command.

### Hardcoded device path `/dev/dri/card0`
- Risk: Miyoo Flip build will fail/hang on devices where the DRM node is not `card0`, and gives no diagnostic.
- Files: `src/emu/sdl2emu/src/main_mflip.cpp:732`
- Current mitigation: None — `open()` failure prints only the fd number; subsequent `drmModeGetResources` is called on the bad fd.
- Recommendations: Enumerate `/dev/dri/*` or accept a device path from `config.yml`/argv; check `g_device_fd < 0` before proceeding and log a clear error.

### Trusting firmware/package paths from argv without validation
- Risk: `./native 0 <ROM> <RPKG>` and `./native 1 <game>` pass argv straight into firmware install / package install with no existence or extension checks.
- Files: `src/emu/sdl2emu/src/main_mflip.cpp:840,845` (and equivalents in other `main_*.cpp`)
- Current mitigation: Underlying `install_*` functions do their own file opens; failures surface as installation errors rather than crashes.
- Recommendations: Validate file existence and extension (`.ROM`/`.RPKG`/`.sis`/`.sisx`) before dispatching to give clearer UX on handhelds.

## Performance Bottlenecks

### Per-frame `printf` and `std::cout` inside input/render paths
- Problem: Stdout writes happen on every direction change, every trigger edge, every graphics-thread init step, and during app scans (per-icon).
- Files: `src/emu/sdl2emu/src/main_mflip.cpp:44,51,60,68,80-83,659,663,667,671,683,687,690,1053,1059,1071,1076` (and equivalents in other mains); `src/emu/sdl2emu/src/thread.cpp:44,51,60,68,80,83,93,105,110,155,177,198`; `src/emu/sdl2emu/src/launcher.cpp:348,712`
- Cause: Console I/O is synchronous and unbuffered to a potentially slow sink on handhelds; `std::endl` forces flush.
- Improvement path: Route through the existing `LOG_*` macros (gated by `extensive_logging`); remove per-event prints.

### `gbm_create_device` / DRM master taken unconditionally on every `main` invocation
- Problem: Even non-rendering invocations (`./native 0`, `./native 1`, `./native 3`, `./native 5`) call `init_gbm()` at `main_mflip.cpp:834` before dispatching on `type`, grabbing DRM/GBM resources that are never released (those code paths `return 0` before `cleanup()`).
- Files: `src/emu/sdl2emu/src/main_mflip.cpp:834` (called before the `switch(type)`), `:841,845,862,890` (early returns skip `cleanup()` at 1214)
- Cause: Resource leak of `g_device_fd`, `gbm_device`, `connector`, `encoder`, `crtc`, `res` on every install/scan invocation.
- Improvement path: Move `init_gbm()` into the rendering branches (cases 2 and 4) only, or call `cleanup()` before each early `return`.

### Busy-wait DSA synchronization (inherited from upstream)
- Problem: `src/emu/services/src/window/window.cpp:1986` carries an upstream `TODO: Make a proper code handling DSA synchronization. For now infinite loop busy waiting.`
- Files: `src/emu/services/src/window/window.cpp:1986`
- Cause: Direct Screen Access busy-waits, burning CPU on the handhelds this port targets.
- Improvement path: Upstream fix — convert to condition-variable wait. Out of scope for this port but impacts battery life.

## Fragile Areas

### DSA sub-rectangle texture update (commit `40a1434e`)
- Files: `src/emu/dispatch/src/screen.cpp:236-273`
- Why fragile: The new dirty-rectangle path does manual row-stride `memcpy` from `screen_buffer_ptr()` into a `thread_local` `packed_data` vector, but does NOT validate that each `rect_list[i]` lies within `screen_size`. A guest-supplied rect with `r.top.x + r.size.x > screen_size.x` or `r.top.y + r.size.y > screen_size.y` reads out of bounds on `data_ptr`. The `rect_list` pointer and `num_rects` come from guest memory (guest-controlled). The 50% dirty-area heuristic also sums unsigned areas with no overflow guard for pathological rect lists.
- Safe modification: Add bounds clamping per rect (`r.top.x = clamp(r.top.x, 0, screen_size.x)`, etc.) before the `memcpy` loop; validate `data_ptr != nullptr`; guard the dirty-area sum against overflow.
- Test coverage: None — `EKA2L1_BUILD_TESTS` defaults OFF and no test covers `dispatch::update_screen`.

### Firmware/device index dereferences without bounds checks
- Files: `src/emu/sdl2emu/src/launcher.cpp:658-659` (`dvcs[id]` in `set_current_device`), `:683-684` (`dvcs[id]` in `set_device_name` has a size check at 683 but `set_current_device` does not), `:997` and `:1011` (`dvcs[conf->device]` only guarded by `!dvcs.empty()`, not by `conf->device < dvcs.size()`)
- Why fragile: If `devices.yml` changes (firmware added/removed — the README explicitly warns "the firmware index may change"), `conf->device` can point past the end of `dvcs`, causing undefined behavior in `get_language_ids`/`get_language_names`. `set_current_device` trusts caller-supplied `id` unconditionally.
- Safe modification: Add `if (id >= dvcs.size()) return;` guards mirroring the one in `set_device_name`.
- Test coverage: None.

### Keymap loading depends on Chinese-string JSON keys
- Files: `src/emu/sdl2emu/src/main_mflip.cpp:243-271` (keys `左键`, `右键`, `OK`, `*`, `#`, `0`, `1`, `3`, `7`, `9`)
- Why fragile: The on-disk `keymap.cfg` schema uses UTF-8 Chinese literals as JSON object keys; any editor that re-encodes or any cJSON parse hiccup on multibyte keys yields NULL dereferences caught only by a broad `try/catch`. The `keymap.cfg` format is undocumented in the README.
- Safe modification: Validate each `cJSON_GetObjectItem` result for NULL before dereferencing; document the schema; consider migrating to YAML via the already-linked `yaml-cpp`.
- Test coverage: None.

### GBM/DRM global state with no error recovery
- Files: `src/emu/sdl2emu/src/main_mflip.cpp:28-34` (module-level globals `gbm_device`, `gbm_surface`, `g_device_fd`, `connector`, `crtc`, `encoder`, `res`), `:726-774` (`init_gbm`), `:797-819` (`cleanup`)
- Why fragile: `init_gbm` does not check return values of `drmModeGetResources`, `drmModeGetConnector`, `drmModeGetEncoder`, `drmModeGetCrtc`, or `gbm_create_device` before dereferencing. `cleanup()` dereferences all of them unconditionally — if `init_gbm` partially failed, `cleanup` crashes on NULL `drmModeFree*`/`gbm_*_destroy` calls.
- Safe modification: Null-check every DRM/GBM return; guard `cleanup()` to skip NULL handles.
- Test coverage: None.

### Per-platform `main` and `menu` files diverge silently
- Files: `src/emu/sdl2emu/src/main_{mflip,ubuntu,trimuiBrick}.cpp`, `src/emu/sdl2emu/src/menu_{mflip,ubuntu,trimuiBrick}.cpp`
- Why fragile: No shared header/contract enforces that the three `main` functions handle the same `type` codes (0-5) identically. A fix in one platform's file (e.g. DSA, render-scale, keymap) will not propagate.
- Safe modification: Extract shared logic (see Tech Debt "Triplicated per-platform frontend" above).
- Test coverage: None.

## Scaling Limits

### Single-screen, single-controller assumptions
- Current capacity: Hardcoded to one DRM connector (first connected), one joystick (`g_joystick`), and `g_gameControllers[0]` for mouse emulation (`main_mflip.cpp:391-392`).
- Limit: Multi-monitor or multi-controller handhelds not supported; second connected controller is ignored for mouse emulation.
- Scaling path: Iterate connectors in `init_gbm`; index controllers explicitly.

### Fixed 10-key Symbian keypad mapping
- Current capacity: 10 emulated keys (left/right/ok/star/pound/0/1/3/7/9) plus D-pad.
- Limit: Symbian apps needing full 0-9 keypad or alphanumeric input beyond `switch_ok` toggle have no mapping; no way to type arbitrary text from controller.
- Scaling path: Add an on-screen keypad (the SDL2_ttf dependency in `menu` already supports text rendering).

## Dependencies at Risk

### mbedtls submodule contains locally-generated files committed to git
- Risk: Commit `84ebf396` ("移除降采样限制") accidentally committed 4,500 lines of mbedtls *generated* files (`library/error.c`, `library/version_features.c`, `programs/psa/psa_constant_names_generated.c`, `programs/test/query_config.c`) plus modified `.gitignore` entries inside the submodule.
- Impact: Submodule state diverges from upstream `ARMmbed/mbedtls`; future `git submodule update` may conflict; generated files may be stale relative to mbedtls config; makes the mbedtls submodule non-reproducible.
- Migration plan: Revert the mbedtls working-tree changes (`git checkout HEAD -- src/external/mbedtls` from a clean submodule pointer), regenerate via mbedtls's normal build, and avoid committing generated C inside submodules.

### Many submodules pinned to archived/renamed upstreams
- Risk: `.gitmodules` points at forks/mirrors that may disappear: `src/external/dynarmic` → `EKA2L1/dynarmic`, `src/external/ffmpeg` → `eka2l1/ffmpeg`, `src/external/libcxxabi` → `llvm-mirror/libcxxabi` (known archived mirror), `src/external/ext-boost` → `yuzu-mirror/ext-boost`, `src/external/luajit-cmake` → `zhaozg/luajit-cmake`.
- Impact: A `git submodule update --init` failure on any of these blocks the build entirely.
- Migration plan: Mirror critical submodules under the project's own org; pin commits (not branches) in `.gitmodules`; document a vendored fallback for the build-blocking ones (dynarmic, ffmpeg, boost).

### FFmpeg must be pre-compiled by hand before CMake
- Risk: Build is non-reproducible — `src/external/ffmpeg/linux_x64-build.sh` / `linux_aarch64-build.sh` must be run manually first (README step 1). CMake will not invoke or validate them.
- Impact: New contributors / CI hit link errors with no clear cause.
- Migration plan: Invoke the FFmpeg build script from CMake as a pre-build step with a stamp file, or vendor pre-built artifacts per arch.

## Missing Critical Features

### No automated test gate in the default build
- Problem: `EKA2L1_BUILD_TESTS` defaults `OFF` (`CMakeLists.txt:27`); `src/tests/` (Catch2 unit tests for loaders, sec) and `src/intests/` (integration tests with `.expected` golden files) are never compiled or run unless explicitly opted in. No CI is configured (`.github/`, `.gitlab-ci.yml` absent).
- Blocks: Any safe refactor of the fragile areas above (DSA sub-rect, firmware index bounds, keymap) cannot be validated automatically.

### No Vulkan backend on handhelds
- Problem: `EKA2L1_BUILD_VULKAN_BACKEND` defaults `OFF`; the port is GLESv2/Mali-DRM only.
- Blocks: Games/applications that benefit from Vulkan upscale shaders (`src/emu/drivers/resources/upscale` submodule) can't use them on the target devices.

### No touch/mouse input wired for Trimui Brick / Miyoo Flip
- Problem: `sendKey_Mouse` in `main_mflip.cpp:566-577` constructs a 5-byte mouse packet but the actual send call is commented out (`//emu_Emulator_mouseKey`); `touch_screen` in `thread.cpp:252-263` exists but is never invoked from any `main_*.cpp`.
- Blocks: Symbian apps requiring pointer/touch input are unplayable from the handheld controls.

## Test Coverage Gaps

### Custom SDL2 frontend has zero tests
- What's not tested: All of `src/emu/sdl2emu/` — launcher, native-lib, state, thread, menu, main entry points, keymap parsing, icon extraction, DSA screen update.
- Files: `src/emu/sdl2emu/src/*.cpp` (entire directory)
- Risk: The fragile areas (DSA sub-rect OOB read, firmware index OOB access, keymap NULL deref, GBM null-handle cleanup) can all regress silently. The 4-commit history shows these were hand-tested only.
- Priority: High — at minimum add unit tests for `launcher::get_app_icon_path` return values, `launcher::set_current_device`/`get_language_ids` bounds, `loadConfig`/`keymap.cfg` parsing, and the `dispatch::update_screen` dirty-rect bounds.

### No test for the DSA dirty-rectangle bounds (security-relevant)
- What's not tested: `src/emu/dispatch/src/screen.cpp:236-273` — guest-controlled `rect_list` values fed into `memcpy` against `screen_buffer_ptr()`.
- Files: `src/emu/dispatch/src/screen.cpp`
- Risk: Out-of-bounds read exploitable from guest Symbian code; no fuzzing or unit test.
- Priority: High.

---

*Concerns audit: 2026-07-27*
