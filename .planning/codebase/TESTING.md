# Testing Patterns

**Analysis Date:** 2026-07-27

EKA2L1 has **two distinct test systems** plus a hardware-level integration suite:

1. **Catch2 unit tests** (`src/tests/`) — host-runnable C++ tests, gated behind `-DEKA2L1_BUILD_TESTS=ON`.
2. **CPU 12l1r instruction tests** (`src/emu/cpu/src/12l1r/tests/`) — Catch2 tests embedded inside the `cpu` library, built only on ARM32 targets.
3. **Integration / hardware tests** (`src/intests/`) — a Symbian-side test app (`eintests.exe`) that runs on a real Symbian device and on EKA2L1; results are compared via expected-output files. NOT a Catch2 suite.

Coverage is **thin and concentrated in `common/`, `loader/`, and the ARM 12l1r recompiler**. Kernel/services/dispatch/drivers are largely untested by automated tests.

## Test Framework

**Runner:**
- Catch2 v2.13.8, vendored at `src/external/Catch2/`.
- Header: `<catch2/catch.hpp>` (the v2 single-header distribution).
- Config: no standalone Catch config file; enabled via `target_link_libraries(... Catch2)` in each test CMake target.

**Assertion Library:** Catch2 macros — `REQUIRE`, `REQUIRE_FALSE`, `CHECK`. No Google Test, no `assert()` in tests.

**Run Commands:**
```bash
# Build everything (host default target)
cmake -S . -B build -DCUSTOM_LINK_PATH=/usr/lib/x86_64-linux-gnu -DEKA2L1_BUILD_TESTS=ON
cmake --build build -j

# Run the host unit test suite (Catch2 runner)
./build/src/tests/ekatests

# Run a single Catch2 tag / test name
./build/src/tests/ekatests "[Bytes]"
./build/src/tests/ekatests "16-bit byte swapping"

# List available tests
./build/src/tests/ekatests --list-tests

# Console reporter with success output
./build/src/tests/ekatests --success
```

The MiyooFlip / TrimuiBrick device builds set `-DEKA2L1_BUILD_TESTS=OFF` implicitly (the option defaults to OFF in `CMakeLists.txt`).

**CI:** None detected in this fork (no `.github/` directory in the project root; the only `.github/` dirs belong to submodules under `src/external/`).

## Test File Organization

**Location:** Separate `src/tests/` tree, NOT co-located with production code. CPU tests are an exception — they live next to the CPU code under `src/emu/cpu/src/12l1r/tests/` because they need access to private internals of the recompiler.

**Layout:**
```
src/tests/
├── CMakeLists.txt                 # builds the ekatests executable
├── tests.cpp                      # main(): sets up spdlog, runs Catch::Session
├── common/                        # tests for the `common` utility library
│   ├── CMakeLists.txt             # defines COMMON_TEST_FILES list (PARENT_SCOPE)
│   ├── algorithm.cpp
│   ├── allocator.cpp
│   ├── bytes.cpp
│   ├── chunkyseri.cpp
│   ├── crypt.cpp
│   ├── ini.cpp
│   ├── paint.cpp
│   ├── path.cpp
│   ├── pystr.cpp
│   ├── runlen.cpp
│   └── assets/                    # small binary/text fixtures
└── epoc/                          # tests for emulator subsystems (loader, services, vfs)
    ├── CMakeLists.txt             # CORE_TEST_FILES list (PARENT_SCOPE)
    ├── mem.cpp
    ├── vfs.cpp
    ├── loader/
    │   ├── e32img.cpp
    │   ├── mbm.cpp
    │   ├── mif.cpp
    │   ├── rsc.cpp
    │   ├── spi.cpp
    │   └── assets/                # *.rsc, *.mbm, *.mif, *.bin expected-decode fixtures
    ├── services/
    │   ├── applist/
    │   │   ├── registeration.cpp
    │   │   └── assets/
    │   └── centralrepo/
    │       ├── crebinloader.cpp
    │       ├── creiniloader.cpp
    │       └── assets/            # *.cre, *.ini fixtures
    └── utils/
        └── sec.cpp

src/emu/cpu/src/12l1r/tests/       # CPU recompiler tests (built into libcpu on ARM32)
├── test_cpu.h                     # shared test_env / test_env_tlb harness
├── test_cpu.cpp                   # make_test_cpu() factory wiring
├── test_entry.cpp                 # register_all_tests() registry
├── imb_range.cpp
├── mem_stress.cpp
├── reg_cache_stress.cpp
└── vfp.cpp
```

**Naming:** lowercase `<unit_under_test>.cpp`. One source file per unit under test.

**Adding a new unit test:**
1. Create `src/tests/<module>/<thing>.cpp` (or `src/tests/common/<thing>.cpp`).
2. Add the filename to the matching `set(..._TEST_FILES ...)` list in `src/tests/<module>/CMakeLists.txt`.
3. Re-run CMake with `-DEKA2L1_BUILD_TESTS=ON` and rebuild.

## Test Structure

**Suite Organization** — Catch2 v2 `TEST_CASE(name, [tag])` form. Each `TEST_CASE` is independent (no shared `SCENARIO`/`GIVEN`/`WHEN` BDD style is used). Example from `src/tests/common/bytes.cpp`:

```cpp
#include <catch2/catch.hpp>
#include <common/bytes.h>

#include <cstddef>
#include <cstdint>

using namespace eka2l1;

TEST_CASE("16-bit byte swapping", "Bytes") {
    const std::uint16_t num = 0x125A;
    REQUIRE(common::byte_swap(num) == 0x5A12);
}
```

The first argument is the human-readable test name; the second is the tag used for filtering (`./ekatests "[Bytes]"`). Tags observed: `"Bytes"`, `"bitmap_allocator"`, `"detect_changes"`, `"base64"`, `"ini_test"`, `"rsc_file"`, `"centralrepo"`, `"vfs"`, `"imb_range"`, `"mem_stress"`, `"reg_cache_stress"`, `"vfp"`.

**Patterns:**
- `using namespace eka2l1;` at the top of each test file to keep assertions concise.
- Local helper functions / templates are defined above the `TEST_CASE`s when needed (e.g. `detect_change_vector` in `src/tests/common/algorithm.cpp`).
- No `setUp`/`tearDown`; per-test local variables are used instead.
- Inline comments document the expected binary state (especially in allocator tests):

```cpp
// src/tests/common/allocator.cpp
TEST_CASE("bitmap_alloc_no_best_fit_only_one_fit", "bitmap_allocator") {
    common::bitmap_allocator alloc(32);
    // Bitmap:              1000 0101 0001 0001 0101 0001 00[11 1]001
    alloc.set_word(0, 0b10000101000100010101000100111001);

    int to_alloc = 3;
    REQUIRE(alloc.allocate_from(0, to_alloc) == 26);
    // After allocate:      1000 0101 0001 0001 0101 0001 00[00 0]001
    REQUIRE(alloc.get_word(0) == 0b10000101000100010101000100000001);
}
```

## Mocking

**Framework:** None (no gmock, no FakeIt, no turtle). Mocking is **manual**, implemented as small in-test structs that satisfy the production interface.

**Patterns:**

1. **RAII scope guards** for stateful subsystems (file system mounts):

```cpp
// src/tests/epoc/vfs.cpp
struct io_scope_guard {
    eka2l1::io_system *io;
    io_scope_guard(eka2l1::io_system &io_sys) : io(&io_sys) {
        auto physical_fs = eka2l1::create_physical_filesystem(epocver::epoc94, "");
        io->add_filesystem(physical_fs);
    }
    ~io_scope_guard() {}
};

TEST_CASE("get_physical", "vfs") {
    eka2l1::io_system io;
    io_scope_guard guard(io);
    // ...
}
```

2. **Lambda-wired CPU environment** for the 12l1r recompiler. `test_env` and `test_env_tlb` (declared in `src/emu/cpu/src/12l1r/tests/test_cpu.h`) hold in-memory `code_` / `stack_` vectors; `make_test_cpu()` (in `test_cpu.cpp`) constructs a `r12l1_core` and wires every memory-access callback (`read_code`, `read_8bit`, `write_32bit`, ...) to a lambda capturing the environment pointer:

```cpp
// src/emu/cpu/src/12l1r/tests/test_cpu.cpp
core->read_32bit = [environment_ptr](const address addr, std::uint32_t *result) {
    *result = *reinterpret_cast<std::uint32_t*>(
        reinterpret_cast<std::uint8_t*>(environment_ptr->code_.data()) + addr);
    return true;
};
```

**What to Mock:**
- Memory subsystem when testing the CPU core (use `test_env` for flat memory, `test_env_tlb` for paged/TLB behavior).
- Filesystem when testing VFS / loader code (use `create_physical_filesystem` against the on-disk assets folder).

**What NOT to Mock:**
- The actual production class under test. Tests exercise the real `bitmap_allocator`, `chunkyseri`, `rsc_file`, `central_repo`, `ini_file`, etc. — they are not wrapped.

## Fixtures and Factories

**Test Data:** Inline literals are preferred for small inputs. Larger binary fixtures live in `assets/` subdirectories and are copied into the build tree at CMake configure time.

**Asset wiring** (`src/tests/CMakeLists.txt` uses a custom `add_assets()` CMake helper from `cmake/FileUtils`):
```cmake
set(EPOC_LOADER_ASSETS_PATH "${CMAKE_CURRENT_SOURCE_DIR}/epoc/loader/assets/")
add_assets(ekatests ${EPOC_LOADER_ASSETS_PATH} "loaderassets")
set(COMMON_ASSETS_PATH "${CMAKE_CURRENT_SOURCE_DIR}/common/assets/")
add_assets(ekatests ${COMMON_ASSETS_PATH} "commonassets")
set(SERVICES_CENTRALREPO_ASSETS_PATH "${CMAKE_CURRENT_SOURCE_DIR}/epoc/services/centralrepo/assets/")
add_assets(ekatests ${SERVICES_CENTRALREPO_ASSETS_PATH} "centralrepoassets")
set(SERVICES_APPLIST_ASSETS_PATH "${CMAKE_CURRENT_SOURCE_DIR}/epoc/services/applist/assets/")
add_assets(ekatests ${SERVICES_APPLIST_ASSETS_PATH} "applistassets")
```

Tests reference assets by a relative path matching the asset tag, with double-slash separator:
```cpp
// src/tests/epoc/loader/rsc.cpp
const char *rsc_name = "loaderassets//sample_0xed3e09d5.rsc";
std::ifstream fi("loaderassets//obscurersc.seg1", std::ios::ate | std::ios::binary);
ini.load("commonassets/test.ini");
std::ifstream fi("centralrepoassets/101f876f.cre", std::ios::binary | std::ios::ate);
```

**Location:**
- `src/tests/common/assets/` — `.ini` text fixtures.
- `src/tests/epoc/loader/assets/` — `.rsc` / `.mbm` / `.mif` / `.spi` Symbian binaries plus `SAMPLE_*_IDX_*.bin` expected-decoded outputs.
- `src/tests/epoc/services/centralrepo/assets/` — `.cre` / `.ini`.
- `src/tests/epoc/services/applist/assets/` — registration `.rsc` files.

**Factories:** CPU tests use the `make_test_cpu(env)` factory (overloaded for `test_env` and `test_env_tlb`). No data factory; ARM instruction words are written as hex literals with inline `//` disassembly comments.

## Coverage

**Requirements:** None enforced. No coverage tooling is configured.

**View Coverage:** Not applicable (no `-fprofile-arcs` / `lcov` / `gcovr` wiring).

**Coverage reality (as of analysis):**
- Well covered: `common/` utilities (allocator, algorithm, bytes, crypt, ini, path, chunkyseri, runlen, paint, pystr).
- Well covered: Symbian file loaders (`e32img`, `mbm`, `mif`, `rsc`, `spi`) and central repo / applist loaders.
- Moderately covered: ARM 12l1r recompiler (imb_range, mem_stress, reg_cache_stress, vfp) — but only on ARM32 builds.
- **Effectively untested by automation:** `kernel/`, `services/` (except centralrepo/applist loaders), `dispatch/`, `drivers/`, `mem/`, `j2me/`, `gdbstub/`, `package/`, scripting. These rely on the integration suite below.

## Test Types

**Unit Tests:** All `src/tests/` and `src/emu/cpu/src/12l1r/tests/` files. Pure host-side, sub-second runtime, no I/O except reading the bundled asset files.

**Integration Tests:** `src/intests/` — a Symbian-side test harness. Per `src/intests/README.md`:
- Tests behavior that "can't be tested using the gtest framework" (real Symbian kernel/server IPC).
- Workflow:
  1. Build `eintests.exe` as an installable SIS/SISX with `GEN_TESTS=1`, run on a real (hacked) Symbian phone; the phone writes "expected" output to `?:\Private\e6f75ec0\expected\`.
  2. Copy that folder into `src/intests/expected/`.
  3. Rebuild with `GEN_TESTS=0`, install the SIS on EKA2L1, run "EKA2L1 Hardware Tests", and `DebugPrint` reports mismatches.
- Expected-output files are committed under `src/intests/expected/<Suite>/<TestName>.expected` (e.g. `EComServer/GetCdlPluginInstall.expected`, `Chunk/ChunkCodeExecution.expected`, `WindowServer/`, `FbsBitmap/`, `IPC/`, `FileIO/`, `CodeSeg/`, `CmdAndParams/`, `FbsFontStore/`).
- The test sources themselves are Symbian C++ under `src/intests/src/` (`main.cpp`, `testmanager.cpp`, `kern/chunk.cpp`, `kern/codeseg.cpp`, `io/file.cpp`, `ipc/ipc.cpp`, `fbs/bitmap.cpp`, `fbs/font.cpp`, `ecom.cpp`, `ws.cpp`, `absorber.cpp`, plus the `ext/dummyserv` + `ext/dummycli` test server/client pair).
- Build definitions are Symbian `.mmp` / `bld.inf` under `src/intests/group/` — NOT CMake.

**E2E / UI Tests:** Not used.

## Common Patterns

**File-loading pattern** (loader tests): read the Symbian binary into a buffer, construct a `common::ro_buf_stream`, instantiate the loader under test, then assert fields / decoded bytes:

```cpp
// src/tests/epoc/services/centralrepo/crebinloader.cpp
central_repo repo;
std::ifstream fi("centralrepoassets/101f876f.cre", std::ios::binary | std::ios::ate);
std::vector<char> buf;
buf.resize(fi.tellg());
fi.seekg(0, std::ios::beg);
fi.read(&buf[0], buf.size());

common::chunkyseri seri(reinterpret_cast<std::uint8_t *>(&buf[0]), buf.size(), common::SERI_MODE_READ);
do_state_for_cre(seri, repo);

REQUIRE(repo.uid == 0x101F876F);
REQUIRE(repo.entries.size() == 19);
```

**Golden-file comparison pattern** (loader/rsc): decode each resource and compare against a sibling `.bin` file shipped in `assets/`:

```cpp
// src/tests/epoc/loader/rsc.cpp
for (int i = 1; i <= total_res; i++) {
    std::stringstream ss;
    ss << "loaderassets//SAMPLE_RESOURCE_DATA_IDX_" << i << ".bin";
    std::ifstream fi(ss.str(), std::ios::ate | std::ios::binary);
    // ... read expected_res ...
    REQUIRE(res_from_eka2l1.size() == res_size);
    REQUIRE(expected_res == res_from_eka2l1);
}
```

**CPU instruction-sequence pattern** (12l1r tests): embed ARM/Thumb opcodes as `std::vector<std::uint32_t> code_`, set initial registers, run N cycles, then assert every affected register and CPSR:

```cpp
// src/emu/cpu/src/12l1r/tests/reg_cache_stress.cpp
TEST_CASE("use_full_regs", "reg_cache_stress") {
    eka2l1::arm::test_env env;
    env.code_ = { 0xe1a0900d, 0xE2490004, /* ... */ };
    env.stack_.resize(104);
    auto core = eka2l1::arm::make_test_cpu(env);

    for (int i = 0; i <= 14; i++) core->set_reg(i, i);
    core->set_reg(13, 0);
    core->set_pc(0);
    core->set_cpsr(0x000001d0);
    core->run(10);

    REQUIRE(env.stack_[0] == 0xFFFFFFFC);
    REQUIRE(core->get_reg(2) == 18);
    REQUIRE(core->get_cpsr() == 0x000001D0);
}
```

The infinite-loop sentinel `0xeafffffe` (`b +#0`) terminates instruction sequences without branching away.

**Async Testing:** Not used — the emulator is single-threaded per test and uses explicit `core->run(N)` cycle counts rather than async/await.

**Error Testing:** Direct assertions on return codes / sizes; no `REQUIRE_THROWS` (the codebase avoids exceptions).

## CPU Test Registration Detail

The 12l1r test files each define a `namespace eka2l1::arm::r12l1 { void register_<name>_test() { return; } }` stub at the bottom (see `imb_range.cpp`, `reg_cache_stress.cpp`). `src/emu/cpu/src/12l1r/tests/test_entry.cpp` declares and calls all of them from `register_all_tests()`:

```cpp
namespace eka2l1::arm::r12l1 {
    void register_imb_range_test();
    void register_reg_cache_stress_test();
    void register_vfp_tests();
    void register_mem_stress_tests();

    void register_all_tests() {
        register_imb_range_test();
        register_reg_cache_stress_test();
        register_vfp_tests();
        register_mem_stress_tests();
    }
}
```

When adding a new 12l1r test file, add a matching `register_*_test()` declaration + call here. (Currently these registration functions are empty — Catch2 auto-registers `TEST_CASE`s at static-init — but the registry is wired so a future non-Catch custom runner could be dropped in.)

---

*Testing analysis: 2026-07-27*
