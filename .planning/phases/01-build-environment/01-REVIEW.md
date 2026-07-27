---
phase: 01-build-environment
reviewed: 2026-07-27T14:35:00-04:00
status: clean
reviewer: inline (execute-phase code-review gate)
scope: source changes in gsd/phase-01-build-environment vs main (excl. planning docs)
---

# Code Review — Phase 01 (build-environment)

## Scope

Reviewed the non-planning source changes in this phase branch:
- `src/emu/sdl2emu/src/main_r36s.cpp` (new stub)
- `src/emu/sdl2emu/src/menu_r36s.cpp` (new stub)
- `CMakeLists.txt` (root — R36S_DARKOS block)
- `src/emu/sdl2emu/CMakeLists.txt` (R36S_DARKOS block + kmsdrm def)
- `src/emu/drivers/CMakeLists.txt` (R36S_DARKOS EGL context)
- `src/external/ffmpeg/CMakeLists.txt` (R36S in prebuilt condition)
- `src/external/ffmpeg/linux_r36s-build.sh` (new FFmpeg build script)
- `build_r36s.sh` (new automation script + swap fix)
- `src/emu/common/include/common/pystr.h` (1-line missing-include fix)

## Findings

**No issues found.**

| File | Verdict | Notes |
|------|---------|-------|
| main_r36s.cpp / menu_r36s.cpp | ✓ clean | Correct stubs per D-09/D-10: single `main` returning 0, LF endings, no BOM |
| root CMakeLists.txt | ✓ clean | `elseif(R36S_DARKOS)` after `elseif(TRIMUI_BRICK)`, flags identical to Trimui Brick per D-12; existing blocks untouched |
| sdl2emu CMakeLists.txt | ✓ clean | R36S selects main_r36s/menu_r36s/EGL+GLESv2 per D-04/D-11; kmsdrm def in separate guarded `if` per D-05 |
| drivers CMakeLists.txt | ✓ clean | R36S reuses Trimui Brick EGL context (context_egl_trimuiBrick.cpp) per D-04 |
| ffmpeg CMakeLists.txt | ✓ clean | Minimal condition extension; no logic change |
| linux_r36s-build.sh | ✓ clean | Copy of audited linux_aarch64-build.sh with only path (D-01) + compiler (D-02) changes |
| build_r36s.sh | ✓ clean | Swap logic correctly prioritizes any active swap, falls back to swapfile then zram, fails only if no swap possible — preserves OOM-safety intent |
| pystr.h | ✓ clean | Correct fix: missing `#include <algorithm>` for std::remove_if/std::find; required by g++14/libstdc++14; audited — only header in src/emu with this pattern |

## Substantive validation

The phase's real proof is not the code review but the **on-device build**: the
full emulator (dynarmic, epockern, epocservs, epoc, drivers, FFmpeg static libs,
etc.) compiles, links, and the resulting `native`/`menu` binaries execute with
rc=0 on the R36S hardware. This exercises every CMake target, every link
dependency, and the stub main functions — a stronger guarantee than static
review of mechanical edits.

## Notes / advisories (non-blocking)

- **libGLESv2.so linker warnings** (`.dynsym local symbol at index N`): emitted
  during the link stage from the dArkOS-shipped libGLESv2.so. Benign warnings,
  not errors; binaries link and run. Would need a fixed libGLESv2.so in the
  dArkOS image to silence — out of scope for this build phase.
- **Swap deviation** (zram vs /swapfile): documented in 01-01-SUMMARY; not a
  code defect, an environment constraint (btrfs + kernel 4.4).

## Result

**status: clean** — no fixes required. Proceed to phase verification.
