# Coding Conventions

**Analysis Date:** 2026-07-27

This codebase is **EKA2L1**, a Symbian OS emulator (EKA1/EKA2 kernels, Epoc, S60).
Primary language is **C++20**. The "MiyooFlip" fork adds MiyooFlip / TrimuiBrick handheld build targets via CMake flags.

## Naming Patterns

**Files:**
- All lowercase `snake_case`. Headers `.h`, sources `.cpp`.
- One class/feature per file. File name matches the primary class it defines (e.g. `chunk.h` → `eka2l1::kernel::chunk`).
- Mirror layout: header in `include/<module>/<name>.h`, source in `src/<name>.cpp`.
  Examples: `src/emu/kernel/include/kernel/thread.h` ↔ `src/emu/kernel/src/thread.cpp`.
- Tests are lower-case, one file per unit under test: `src/tests/common/bytes.cpp`, `src/tests/common/allocator.cpp`.
- Lua patch scripts use `snake_case` with a `_crash_fix.lua` / `_patch.lua` suffix (e.g. `src/scripts/aq_crash_fix.lua`).
- Python tools use `snake_case` (`src/tools/idt_ext.py`).

**Functions / Methods:**
- Free functions and member functions: `snake_case`.
  Examples: `common::byte_swap`, `eka2l1::log::setup_log`, `ipc_arg::ipc_arg`, `kernel_obj::get_object`.
- Member accessors typically `get_*` / `set_*` (e.g. `get_reg`, `set_pc`, `get_raw_path`).
- Templates and type aliases follow standard library style (`lower_case`): `addition_callback_func`, `compare_func`.

**Variables / Members:**
- Locals and parameters: `snake_case`.
- Private/protected member variables end with a trailing underscore: `obj_name`, `code_`, `stack_`, `max_msg_length_`, `avail_callback_`, `wait_fast_sema`.
- Public member variables omit the trailing underscore (e.g. `kernel_obj *wait_obj;`, `std::string obj_name;` when exposed).
- Constants and enum-like values are `snake_case` (`error_none`, `prot_read_write`, `drive_a`).

**Types / Classes / Namespaces:**
- Classes and structs: `snake_case` (`kernel_obj`, `test_env`, `ipc_arg`, `central_repo`, `bitmap_allocator`).
- Enums / `enum class`: `snake_case` names with `snake_case` enumerators (`enum class epocver`, `enum class object_type`, `enum class thread_state`).
- Type aliases use `_ptr` / `_t` suffixes for pointers / POD-style types: `ipc_msg_ptr`, `thread_stack_ptr`, `uint128_t`. Pointer-to-kernel-obj typedefs live in `src/emu/kernel/include/kernel/thread.h` (`chunk_ptr`, `mutex_ptr`, `process_ptr`).
- All code lives under the root `namespace eka2l1`. Sub-namespaces mirror the module: `eka2l1::common`, `eka2l1::kernel`, `eka2l1::epoc`, `eka2l1::loader`, `eka2l1::arm`, `eka2l1::arm::r12l1`, `eka2l1::drivers`. Compact form `namespace eka2l1::epoc {` is used in newer files; older files nest braces.
- Macros are `UPPER_SNAKE_CASE`: `EKA2L1_EXPORT`, `EKA2L1_PLATFORM`, `LOG_ERROR`, `CATCH_CONFIG_RUNNER`.

## Code Style

**Formatting:**
- No `.clang-format` file is present in the project root (`.clang-format` files exist only inside `src/external/` submodules).
- 4-space indentation, no tabs. Namespace bodies are indented one level.
- Opening brace on the same line for functions and control flow.
- Includes use angle brackets for first-party headers (`#include <common/log.h>`) because module include dirs are exposed via `target_include_directories` in CMake.
- Header guard is always `#pragma once` (see `src/emu/common/include/common/log.h`, `src/emu/common/include/common/types.h`).
- One class per header in the kernel/services layer; `friend class kernel_system;` is the common pattern for privileged mutation.

**Linting:**
- No `.clang-tidy` in the project (only inside `src/external/thread-pool`).
- Compiler warnings are the de-facto linter: `-Wno-error` is added for Clang in `CMakeLists.txt`, and `-Wno-invalid-offsetof` is added in `src/emu/CMakeLists.txt` because offsetof is used on non-POD types deliberately.
- MSVC builds add `_CRT_SECURE_NO_DEPRECATE`, `_CRT_NONSTDC_NO_DEPRECATE`, `_DISABLE_VECTOR_ANNOTATION`.

**File header:**
Every `.h`/`.cpp` carries the GPL-3.0 boilerplate (see top of any file in `src/emu/`). New files MUST start with this exact header:

```cpp
/*
 * Copyright (c) <year> EKA2L1 Team.
 *
 * This file is part of EKA2L1 project
 * (see bentokun.github.com/EKA2L1).
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <http://www.gnu.org/licenses/>.
 */
```

When a file is adapted from another project (Citra, RPCS3, Symbian), retain that project's attribution line above the EKA2L1 line (see `src/emu/common/src/log.cpp`, `src/emu/kernel/src/mutex.cpp`).

## Import Organization

**Order (top of `.cpp`):**
1. First-party headers (`<common/...>`, `<kernel/...>`, `<utils/...>`, `<loader/...>`, `<services/...>`).
2. `<common/configure.h>` / `<common/platform.h>` (when needed).
3. Third-party submodules (`<spdlog/spdlog.h>`, `<catch2/catch.hpp>`).
4. C++ standard library (`<cstdint>`, `<string>`, `<vector>`, `<memory>`, etc.).

Example from `src/emu/kernel/src/svc.cpp`:
```cpp
#include <common/uid.h>
#include <utils/chunk.h>
#include <kernel/kernel.h>
#include <kernel/svc.h>
#include <loader/rom.h>
#include <config/config.h>
#include <common/algorithm.h>
```

**Headers (`*.h`):** `#pragma once` first, then `<>` first-party includes, then stdlib. Forward-declare types where possible to keep include weight down (see `src/emu/kernel/include/kernel/kernel_obj.h`).

**Path Aliases:**
- No source-level path aliases (no `#alias` or namespace aliases).
- CMake `target_include_directories(cpu PUBLIC include)` exposes headers as `<cpu/...>`, `<common/...>`, etc. Use this scheme everywhere.

## Error Handling

**Strategy:** Mixed — prefer returning error codes / `bool` / `std::optional`; fall back to `assert` for invariants; never throw C++ exceptions across emulated-guest boundaries.

**Canonical Symbian error enum** lives in `src/emu/utils/include/utils/err.h`:
```cpp
enum error : std::int32_t {
    error_none = 0,
    error_not_found = -1,
    error_general = -2,
    error_no_memory = -4,
    error_argument = -6,
    error_bad_handle = -8,
    // ... negative values, matching Symbian's KErrXXX
};
```
Functions that emulate Symbian IPC/syscalls return `epoc::error` codes (negative on failure, `error_none` on success). When adding new syscall/service code, reuse these constants instead of inventing new ones.

**Patterns:**
- **Log + early return** is the dominant pattern in services/kernel:
  ```cpp
  // src/emu/kernel/src/svc.cpp
  if (!process) {
      LOG_ERROR(KERNEL, "process_exit_type: Invalid process");
      return;
  }
  ```
  (`LOG_ERROR(` appears 1000+ times across `src/emu/`; prefer it over throwing).
- **`assert`** for programming invariants that should never fail in release — used sparingly (e.g. `src/emu/kernel/src/svc.cpp:1006` `assert(process);`, plus `static_assert` for struct sizes such as `static_assert(sizeof(thread_create_info_expand) == 64)`).
- **`std::optional<T>`** for lookup-style APIs (`io_system::get_raw_path` returns optional in `src/tests/epoc/vfs.cpp`).
- **Exceptions** are NOT used for flow control; the optional `EKA2L1_ENABLE_UNEXPECTED_EXCEPTION_HANDLER` flag (`CMakeLists.txt`) installs a top-level handler that dumps unexpected exceptions rather than propagating them.

## Logging

**Framework:** `spdlog` (vendored at `src/external/spdlog`) wrapped by `src/emu/common/include/common/log.h` and `src/emu/common/src/log.cpp`.

**Setup:** Call `eka2l1::log::setup_log(...)` once at startup (the test entry does `eka2l1::log::setup_log(nullptr);` in `src/tests/tests.cpp`).

**Patterns:** Always route logging through the project macros, never call `spdlog` directly. The first argument is a `log_class` enumerator (defined via X-macro in `src/emu/common/include/common/logclass.def`):

```cpp
LOG_TRACE(SERVICE, "...");
LOG_DEBUG(KERNEL, "value={}", x);
LOG_INFO(KERNEL, "Mounting drive {}", letter);
LOG_WARN(KERNEL, "Allocator is not available.");
LOG_ERROR(KERNEL, "Invalid slot (slot: {} >= 16 or < 0)", slot);
LOG_CRITICAL(SERVICE, "...");
```

Format strings use `{}`-style `fmt`/`spdlog` placeholders, NOT printf-style. Macros auto-prepend `__FILE__`, `__LINE__`, and the log class short name. `LOG_*_IF` variants gate on an extra flag.

## Comments

**When to Comment:**
- Use `// TODO`, `// TODO(<user>)`, `// FIXME` to mark known gaps (hundreds exist; e.g. `src/emu/kernel/src/svc.cpp:662` `// TODO (pent0): kernel's home time is currently not accurate enough.`).
- Inline `//` explanations accompany emulated ARM instruction encodings in CPU tests:
  ```cpp
  env.code_ = {
      0xe1a0900d,       // MOV R9, SP
      0xE2490004,       // SUB R0, R9, #4
      ...
  };
  ```
- Block `/* Behavior: ... */` comments document Symbian-specific quirks at the top of relevant test/source files (see `src/tests/epoc/services/centralrepo/crebinloader.cpp`).

**Doxygen:** `\brief` / `/*! */` blocks are used on public class and method declarations in core headers (`src/emu/common/include/common/algorithm.h`, `src/emu/common/include/common/log.h`, `src/emu/kernel/include/kernel/kernel_obj.h`). New public APIs should include a `\brief` doc-comment; private/internal code is typically undocumented.

## Function Design

**Size:** No hard rule. Emulator dispatch / service-code functions can run long; keep helpers small and prefer splitting by responsibility (e.g. `svc.cpp` is large but each `Svc*` function is short).

**Parameters:**
- Take non-primitive arguments by `const &` (`const std::string &name`, `const std::vector<T> &old_`).
- Take ownership via `std::unique_ptr<T>` by value; return ownership via `std::unique_ptr<T>` (see `eka2l1::arm::make_test_cpu` in `src/emu/cpu/src/12l1r/tests/test_cpu.cpp`).
- Out-parameters are acceptable in legacy-style APIs (`bool read(..., std::uint32_t *result)`).

**Return Values:**
- `bool` for success/failure.
- `epoc::error` (int32) for syscall/service-style results.
- `std::optional<T>` for "value or not found".
- Raw pointer for non-owning views (`kernel_obj *`, `std::uint8_t *`).

## Module Design

**Exports:**
- Headers in `<module>/include/<module>/` are the public surface; everything under `<module>/src/` is private.
- Prefer free functions inside `namespace eka2l1::<module>` for stateless helpers; classes for stateful components.
- One principal class per module is common (`io_system`, `kernel_system`, `r12l1_core`, `central_repo`).

**CMake targets** (one library per module):
`common`, `cpu`, `kernel` (`epockern`), `epocio` (vfs), `epocloader`, `epocservs`, `dispatch`, `drivers`, etc. Each module's `CMakeLists.txt` lists its headers and sources explicitly (no `file(GLOB)`), so when adding a new file you MUST also register it in the corresponding `CMakeLists.txt`.

**Barrel Files:** Not used. Headers are imported directly from their module subdirectory (`<common/log.h>`, `<kernel/kernel.h>`).

## Build Configuration Notes

- `CMakeLists.txt` (root) sets C++20, requires `-DCUSTOM_LINK_PATH=...` (custom toolchain/sysroot path; build fails with a Chinese error message if unset).
- Device targets are selected by CMake flag: `-DMIYOO_FLIP=ON` (ARMv8.2-a, Cortex-A55), `-DTRIMUI_BRICK=ON` (ARMv8-a, Cortex-A53), default x86_64.
- Optimization is `-Ofast` everywhere.
- Tests are opt-in: `-DEKA2L1_BUILD_TESTS=ON` builds `src/tests/` (Catch2 runner `ekatests`); CPU 12l1r tests are compiled into the `cpu` library itself on ARM32 targets (see `src/emu/cpu/CMakeLists.txt`).

---

*Convention analysis: 2026-07-27*
