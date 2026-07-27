---
phase: 01-build-environment
plan: 02
status: complete
requirements: [BUILD-02]
started: 2026-07-27T11:15:00-04:00
completed: 2026-07-27T11:50:00-04:00
---

# Plan 01-02 — R36S FFmpeg build script + static libraries

## What was built

1. `src/external/ffmpeg/linux_r36s-build.sh` — aarch64 FFmpeg native build script
   for the R36S (committed earlier in `838f51fc`).
2. Root `CMakeLists.txt` R36S `CUSTOM_LINK_PATH` default (committed earlier).
3. **FFmpeg static libraries built on-device** (this plan's on-device task).

Task 1 (file edits) was committed in a prior session and verified correct against
the plan's acceptance criteria. Task 2 (the on-device FFmpeg build) was executed
on the R36S during this run.

## Tasks executed

| # | Task | Status |
|---|------|--------|
| 1 | Create R36S FFmpeg script and fix CMake link path default | ✅ (commit `838f51fc`, verified) |
| 2 | Run FFmpeg build on R36S and verify static libraries | ✅ (this run) |

## Task 1 — verification (committed code)

| Criterion | Result |
|-----------|--------|
| `linux_r36s-build.sh` exists and is executable | ✅ |
| `CUSTOM_LINK_PATH="/usr/lib/aarch64-linux-gnu"` exactly once | ✅ line 11 |
| `--cc=gcc` exactly once | ✅ line 110 |
| `--cxx=g++` exactly once | ✅ line 111 |
| Root CMake `if(R36S_DARKOS AND NOT DEFINED CUSTOM_LINK_PATH)` before `FATAL_ERROR` | ✅ lines 6-8 (FATAL_ERROR at line 12) |
| `CACHE STRING "R36S library path"` in new block | ✅ |
| Existing `FATAL_ERROR` block still present, unchanged | ✅ |

## Task 2 — on-device FFmpeg build results

Run on the physical R36S via `cd src/external/ffmpeg && ./linux_r36s-build.sh`.
Build took ~25 minutes (configure + single-threaded `make install`, gcc 12).

All 5 static libraries produced and installed to
`src/external/ffmpeg/linux/aarch64/lib/`:

| Library | Size | Threshold | OK |
|---------|------|-----------|----|
| libavformat.a | 6,589,558 B (~6.3 MB) | > 100 KB | ✅ |
| libavcodec.a | 22,022,394 B (~21 MB) | > 1 MB | ✅ |
| libswscale.a | 4,744,000 B (~4.5 MB) | > 100 KB | ✅ |
| libavutil.a | 3,162,350 B (~3.0 MB) | > 100 KB | ✅ |
| libswresample.a | 531,788 B (~519 KB) | > 100 KB | ✅ |

- `file libavformat.a` → `current ar archive` ✅
- Headers installed for all 5 libs under `linux/aarch64/include/{libavcodec,libavformat,libavutil,libswresample,libswscale}/` ✅
- No configure or make errors.

## Git tracking note

The `.a` files are **build artifacts**, intentionally NOT committed to git —
matching the existing repo convention where the ffmpeg submodule tracks
`linux/aarch64/include/` (143 header files, committed upstream in
`eka2l1/ffmpeg`) but `linux/aarch64/lib/` is generated per-build. The `.a` files
exist on the R36S build device and are consumed by the project link step
(plan 01-03). This mirrors how the existing Trimui Brick / Miyoo Flip builds
work.

## Key files

- **script (committed `838f51fc`):** `src/external/ffmpeg/linux_r36s-build.sh`
- **cmake (committed `838f51fc`):** `CMakeLists.txt` (R36S CUSTOM_LINK_PATH default)
- **artifacts (on-device, not in git):**
  `src/external/ffmpeg/linux/aarch64/lib/{libavformat,libavcodec,libswscale,libavutil,libswresample}.a`

## Issues encountered

None. The FFmpeg build completed cleanly on the first run with the committed
script. gcc 12.4.0 was used (the native dArkOS compiler selected by `--cc=gcc`).

## Self-Check: PASSED

All plan acceptance criteria met. FFmpeg static libraries are ready for the
project CMake link stage (plan 01-03).
