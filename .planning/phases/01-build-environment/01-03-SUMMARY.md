---
phase: 01-build-environment
plan: 03
status: complete
requirements: [BUILD-03]
started: 2026-07-27T11:50:00-04:00
completed: 2026-07-27T14:30:00-04:00
deviation: true
---

# Plan 01-03 — R36S_DARKOS CMake target + on-device build of native/menu binaries

## What was built

The **de-risk gate passed**: the brownfield EKA2L1 fork builds end-to-end on the
physical R36S hardware, producing working `native` and `menu` aarch64 binaries.

Tasks 1 (CMake target + stubs) and 2 (build_r36s.sh) were committed in a prior
session and verified correct. Task 3 (the on-device build) was executed on the
R36S during this run, surfacing and fixing two real issues along the way.

## Tasks executed

| # | Task | Status |
|---|------|--------|
| 1 | Add R36S_DARKOS target to all CMake files + create stub sources | ✅ (commit `c5627ecc`, verified) |
| 2 | Create build_r36s.sh automation script | ✅ (commit `d6a300bc` + swap fix `3cc9131e`) |
| 3 | Build and verify native + menu binaries on R36S | ✅ (this run) |

## Task 1 — verification (committed code)

All 7 grep-based acceptance criteria pass: `elseif(R36S_DARKOS)` present in root
CMake, sdl2emu CMake, drivers CMake; R36S_DARKOS in ffmpeg CMake;
`SDL_VIDEODRIVER=kmsdrm` present; `main_r36s.cpp` + `menu_r36s.cpp` stubs present.

## Task 2 — build_r36s.sh

Executable, contains swap logic, apt deps, g++ version gate, submodule init,
conditional FFmpeg build, cmake with `-DR36S_DARKOS=ON -DLINUX_SDL2=ON
-DCUSTOM_LINK_PATH=/usr/lib/aarch64-linux-gnu`, `make native menu`, and logging
to `build_r36s.log`. **Swap logic was fixed** (see Issues) in commit `3cc9131e`.

## Task 3 — on-device build results

`./build_r36s.sh` ran on the R36S (~2h 40min total across two runs). Final result:

```
[100%] Built target menu
=== build_r36s.sh completed successfully at 2026-07-27T18:29:41Z ===
```

Binary verification:

| Binary | Size | file output | execute rc |
|--------|------|-------------|------------|
| build/native | 74K | ELF 64-bit LSB pie executable, ARM aarch64, dynamically linked | **0** |
| build/menu | 69K | ELF 64-bit LSB pie executable, ARM aarch64, dynamically linked | **0** |

Both binaries are ELF aarch64, execute and return 0 (stub `main()` exit clean).
They are small (69-74K) because `main_r36s.cpp`/`menu_r36s.cpp` are stubs that
return 0 — but they **link against the full emulator library stack**
(`native-lib`, `epocservs`, `epockern`, `epoc`, `dynarmic`, FFmpeg static libs,
drivers, etc.), which is exactly the de-risk this phase required: the entire
build chain compiles and links on R36S hardware.

## Issues encountered and fixed (2)

### Issue 1: build_r36s.sh swap logic incompatible with dArkOS (commit `3cc9131e`)

The script's Step 1 hardcoded a 4 GB `/swapfile`. On the R36S, the root
filesystem is btrfs on kernel 4.4.189 — swapfiles are unsupported (swapon
returns EINVAL). Under `set -e`, the script aborted before building.

**Fix:** rewrote Step 1 to (1) skip swap creation if any swap is already active
(zram, partition, or swapfile), (2) fall back to /swapfile creation, (3) fall
back to zram if swapfile creation fails, (4) only abort if NO swap can be
activated. Preserves the OOM-avoidance intent (threat T-01-09). dArkOS already
has zram active from plan 01-01, so the build now proceeds.

### Issue 2: missing `<algorithm>` include in pystr.h (commit `b9912bb2`)

The build failed at 89% with:
```
src/emu/common/include/common/pystr.h:178: error: 'remove_if' is not a member of 'std'
src/emu/common/include/common/pystr.h:178: error: no matching function for call to 'find(...)'
```

`pystr.h` uses `std::remove_if` and `std::find` (in `strip_reserverd()`) without
`#include <algorithm>`. This compiled on older toolchains via transitive
inclusion but **fails on the R36S's g++ 14.2 / libstdc++ 14** (Debian Trixie),
which is stricter about transitive includes.

**Fix:** added `#include <algorithm>` to `pystr.h`. Audited all other
`src/emu/common/include/` and `src/emu/` headers — `pystr.h` was the only one
with this missing-include pattern. After the fix, the build proceeded from 89%
to 100% with no further compile errors.

### Note: libGLESv2.so linker warning (benign)

The link stage emitted repeated `ld: libGLESv2.so: .dynsym local symbol at
index N (>= sh_info of 3)` warnings. These are **warnings, not errors** — the
shipped dArkOS `libGLESv2.so` has a malformed-but-functional `.dynsym` section.
The link completed and both binaries run. No action needed (would require a
fixed libGLESv2.so from the dArkOS image, out of scope for this build phase).

## Key files

- **CMake (committed `c5627ecc`):** root `CMakeLists.txt`,
  `src/emu/sdl2emu/CMakeLists.txt`, `src/emu/drivers/CMakeLists.txt`,
  `src/external/ffmpeg/CMakeLists.txt`
- **stubs (committed `c5627ecc`):** `src/emu/sdl2emu/src/main_r36s.cpp`,
  `src/emu/sdl2emu/src/menu_r36s.cpp`
- **scripts (committed `d6a300bc` + `3cc9131e`):** `build_r36s.sh`
- **fix (committed `b9912bb2`):** `src/emu/common/include/common/pystr.h`
- **artifacts (on-device, not in git):** `build/native`, `build/menu`,
  `build_r36s.log`

## Self-Check: PASSED

All plan acceptance criteria met (with the two documented fixes that were
required to make the dArkOS toolchain build the code). The R36S now has working
`native` and `menu` binaries built from the `R36S_DARKOS` CMake target. Phase 1
de-risk objective achieved.
