---
phase: 01-build-environment
verified: 2026-07-27T23:50:00Z
status: passed
score: 4/4 must-haves verified
behavior_unverified: 0
overrides_applied: 1
overrides:
  - must_have: "A 4GB swap file is active and cmake + all dev libraries install cleanly via apt"
    reason: "R36S root fs is btrfs on kernel 4.4.189, which cannot host swapfiles (swapon returns EINVAL 'swapfile has holes' — btrfs requires kernel >= 5.0 for swapfiles). Swap is provided via zram0 compressed swap (1.5 GB) instead. RAM(895MiB)+swap(1.5GB) = 2.37 GB effective, which exceeds the underlying >= 2 GB intent (preventing linker OOM on large static libraries, threat T-01-09). A persistent systemd unit zram-swap.service (enabled) recreates the swap on every boot. The full link stage of native + menu completed without OOM, proving the OOM-avoidance intent is satisfied."
    accepted_by: "human (per verifier task instructions — pre-documented deviation)"
    accepted_at: "2026-07-27T23:50:00Z"
---

# Phase 01: Build Environment — Verification Report

**Phase Goal:** A clean native build of EKA2L1 on the physical R36S — toolchain proven, submodules present, the new `R36S_DARKOS` CMake target produces a (stubbed) `native` + `menu` binary. This is the de-risk gate: no R36S-specific code yet, just "does the brownfield fork build here at all."
**Verified:** 2026-07-27T23:50:00Z
**Status:** passed
**Re-verification:** No — initial verification

## Methodology note: on-device verification

This phase's real deliverables (binaries, FFmpeg `.a` libs, provisioned
environment) live on a **physical R36S device**, not in the git repo. Per the
verification brief, on-device state was inspected directly via an SSH bridge
(`python3 /tmp/r36s.py run '...'` → `ark@192.168.1.238`), not inferred from
SUMMARY.md. Every truth below is backed by a command actually executed on the
R36S during this verification pass.

## MVP mode note

ROADMAP.md marks this phase `**Mode**: mvp`, but the phase goal is NOT in
user-story format ("As a [role], I want to [capability], so that [outcome].").
`gsd-tools query user-story.validate` returns `false`. Per
`references/verify-mvp-mode.md`, this is surfaced as a discrepancy. However,
the 4 explicit **Success Criteria** in ROADMAP.md are concrete and
machine-checkable, so verification proceeded against those (goal-backward,
not user-story-backward). Recommended follow-up (non-blocking for this phase):
run `/gsd mvp-phase 1` to reformat the goal if user-story framing is desired.

## Goal Achievement

### Observable Truths (from ROADMAP Success Criteria)

| #  | Truth                                                                                                                                                                                                                                                  | Status                | Evidence (on-device unless noted)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1  | On the physical R36S, `g++ --version` reports >= 12 and `cat /etc/os-release` confirms dArkOS (Debian Trixie)                                                                                                                                          | ✓ VERIFIED            | R36S: `cat /etc/os-release` → `PRETTY_NAME="Debian GNU/Linux 13 (trixie)"`, `VERSION_ID="13"`, `VERSION_CODENAME=trixie`, `DEBIAN_VERSION_FULL=13.3`. `g++ --version` → `g++ (Debian 14.2.0-19) 14.2.0` (>= 12). Kernel `4.4.189 aarch64`, hostname `darkosre-r36`.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| 2  | A 4GB swap file is active and `cmake` + all dev libraries install cleanly via `apt`                                                                                                                                                                    | PASSED (override)     | Swap is zram0, not a swapfile (documented deviation — see frontmatter override). `swapon --show` → `/dev/zram0 partition 1.5G` priority 100. RAM(895MiB)+swap(1.5GiB) = 2.37 GB > 2 GB target. `dpkg -l` confirms all 10 packages installed: `build-essential cmake libsdl2-dev libsdl2-ttf-dev libgles2-mesa-dev libegl1-mesa-dev libdrm-dev libgbm-dev libsqlite3-dev libyaml-cpp-dev` (each returns `ii`). EGL/GLESv2/drm/gbm `.so` files present in `/usr/lib/aarch64-linux-gnu/`. The full project link stage completed without OOM, proving the underlying OOM-avoidance intent is satisfied.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| 3  | FFmpeg is hand-built for aarch64 and the hardcoded `/usr/lib-flip` path is fixed/parameterized so the link stage no longer fails late                                                                                                                  | ✓ VERIFIED            | R36S `ls -l` confirms all 5 static libs present in `src/external/ffmpeg/linux/aarch64/lib/`: `libavcodec.a` (22,022,394 B), `libavformat.a` (6,589,558 B), `libswscale.a` (4,744,000 B), `libavutil.a` (3,162,350 B), `libswresample.a` (531,788 B). `file` → `current ar archive` for each. Headers installed under `linux/aarch64/include/{libavcodec,libavformat,libavutil,libswresample,libswscale}/`. Repo-side (host): `src/external/ffmpeg/linux_r36s-build.sh:11` sets `CUSTOM_LINK_PATH="/usr/lib/aarch64-linux-gnu"` and `:110-111` set `--cc=gcc --cxx=g++` (native compiler, no cross-toolchain). Root `CMakeLists.txt:7-9` has `if(R36S_DARKOS AND NOT DEFINED CUSTOM_LINK_PATH)` defaulting `CUSTOM_LINK_PATH` BEFORE the `FATAL_ERROR` block at `:11-14`. The `native`/`menu` `link.txt` confirms all 5 FFmpeg `.a` libs are in the link line — link stage does not fail late.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| 4  | `cmake -DR36S_DARKOS=ON` configures and builds `native` + `menu` binaries (stubbed `main_r36s.cpp`), using `EGL`+`GLESv2` (Trimui Brick pattern) with `-march=armv8-a+crc -mtune=cortex-a53`                                                            | ✓ VERIFIED            | R36S: `build/CMakeCache.txt` shows `R36S_DARKOS=ON`, `LINUX_SDL2=ON`, `CUSTOM_LINK_PATH=/usr/lib/aarch64-linux-gnu`. `build_r36s.log` shows `-- Configuring done (5.9s)`, `-- Generating done (5.3s)`, `-- Build files have been written`, `[100%] Built target native`, `[100%] Built target menu`, `=== build_r36s.sh completed successfully at 2026-07-27T18:29:41Z ===`. No `error:`/`undefined reference`/`CMake Error` lines (only benign libGLESv2.so `.dynsym` warnings). `flags.make` shows actual compile flags `-march=armv8-a+crc -mcpu=cortex-a53 -mtune=cortex-a53`, `-DSDL_VIDEODRIVER=kmsdrm`, `-DSDL_DISABLE_IMMINTRIN_H` (matches Trimui Brick pattern). `link.txt` shows `-lEGL -lGLESv2` (NOT mali+drm). `build/native` (74K) and `build/menu` (69K) are `ELF 64-bit LSB pie executable, ARM aarch64`; `./build/native` rc=0, `./build/menu` rc=0. Full link stack proven: `libnative-lib.a libepoc.a libepockern.a libepocservs.a libdrivers.a libcpu.a libdynarmic.a libmcl.a libcubeb.a` + 5 FFmpeg `.a` + 40+ other static libs. 59 unique CMake targets built. |

**Score:** 4/4 truths verified (3 VERIFIED + 1 PASSED (override), 0 behavior-unverified)

### Required Artifacts

| Artifact | Expected | Status | Details |
| -------- | -------- | ------ | ------- |
| `r36s-env.txt` | Repo root env-state doc | ✓ VERIFIED | Host: exists, 43 lines, 5 headers + Timestamp + Swap + Kernel sections, committed `3490f209` |
| `src/external/ffmpeg/linux_r36s-build.sh` | R36S FFmpeg build script, executable | ✓ VERIFIED | Host: exists, `-rwxrwxr-x`, `CUSTOM_LINK_PATH="/usr/lib/aarch64-linux-gnu"` (`:11`), `--cc=gcc`/`--cxx=g++` (`:110-111`), committed `838f51fc` |
| Root `CMakeLists.txt` R36S block | `elseif(R36S_DARKOS)` + CUSTOM_LINK_PATH default | ✓ VERIFIED | Host: `:7-9` default block before `FATAL_ERROR` (`:11-14`); `:20-21` `elseif(R36S_DARKOS)` with `-march=armv8-a+crc -mcpu=cortex-a53 -mtune=cortex-a53 -Ofast`, committed `c5627ecc` |
| `src/emu/sdl2emu/CMakeLists.txt` R36S block | selects `main_r36s.cpp`/`menu_r36s.cpp` + `EGL GLESv2` + kmsdrm def | ✓ VERIFIED | Host: `:13-16` `elseif(R36S_DARKOS)` selects stubs + `EGL GLESv2`; `:23-25` `if(R36S_DARKOS) add_compile_definitions(SDL_VIDEODRIVER=kmsdrm) endif()` |
| `src/emu/drivers/CMakeLists.txt` R36S block | selects `context_egl_trimuiBrick.cpp` | ✓ VERIFIED | Host: `:139-142` `elseif(R36S_DARKOS)` selects `context_egl_trimuiBrick.cpp` + `context_egl.h`; target file exists (12,541 B) |
| `src/external/ffmpeg/CMakeLists.txt` R36S condition | `R36S_DARKOS` in prebuilt condition | ✓ VERIFIED | Host: `:36` `if (TRIMUI_BRICK OR MIYOO_FLIP OR R36S_DARKOS)` |
| `src/emu/sdl2emu/src/main_r36s.cpp` | stub `int main(...) { return 0; }` | ✓ VERIFIED | Host: 3 lines, exact stub, committed `c5627ecc` |
| `src/emu/sdl2emu/src/menu_r36s.cpp` | stub `int main(...) { return 0; }` | ✓ VERIFIED | Host: 3 lines, exact stub, committed `c5627ecc` |
| `build_r36s.sh` | Full automation, executable | ✓ VERIFIED | Host: `-rwxrwxr-x`, 7,733 B, `set -euo pipefail`, swap logic (accepts existing/zram/swapfile fallback), apt install, g++ >= 12 gate, submodule init, conditional FFmpeg build, `cmake -DR36S_DARKOS=ON -DLINUX_SDL2=ON -DCUSTOM_LINK_PATH=/usr/lib/aarch64-linux-gnu`, `make native menu -j$(nproc)`, tee to `build_r36s.log`, on-error dumps last 50 lines, committed `d6a300bc` + swap fix `3cc9131e` |
| `src/emu/common/include/common/pystr.h` | missing `<algorithm>` include fix | ✓ VERIFIED | Host: `:22 #include <algorithm>`, committed `b9912bb2` |
| `src/external/ffmpeg/linux/aarch64/lib/libavformat.a` (+4 others) | FFmpeg static libs on R36S | ✓ VERIFIED | R36S: all 5 present, non-zero, `current ar archive` |
| `build/native` | ELF aarch64 executable | ✓ VERIFIED | R36S: 74K, `ELF 64-bit LSB pie executable, ARM aarch64`, rc=0 |
| `build/menu` | ELF aarch64 executable | ✓ VERIFIED | R36S: 69K, `ELF 64-bit LSB pie executable, ARM aarch64`, rc=0 |
| `/dev/zram0` swap (override for /swapfile) | active swap on R36S | ✓ VERIFIED | R36S: `swapon --show` → `/dev/zram0 partition 1.5G`, `/proc/swaps` confirms; `zram-swap.service` enabled |

### Key Link Verification

| From | To | Via | Status | Details |
| ---- | -- | --- | ------ | ------- |
| `linux_r36s-build.sh` output | CMake link stage input | `linux/aarch64/lib/lib*.a` referenced in `native`/`menu` `link.txt` | ✓ WIRED | R36S `link.txt` contains all 5 `libavformat.a libavcodec.a libswscale.a libavutil.a libswresample.a` absolute paths |
| `CUSTOM_LINK_PATH` default | prevents `FATAL_ERROR` on fresh configure | R36S CMakeCache sets it; configure succeeds | ✓ WIRED | CMakeCache `CUSTOM_LINK_PATH:UNINITIALIZED=/usr/lib/aarch64-linux-gnu`; configure done (5.9s), no FATAL_ERROR |
| `R36S_DARKOS` CMake target | EGL+GLESv2 + kmsdrm + march/mtune flags | sdl2emu CMake → flags.make | ✓ WIRED | `flags.make` shows `-lEGL -lGLESv2`, `-DSDL_VIDEODRIVER=kmsdrm`, `-march=armv8-a+crc -mtune=cortex-a53` |
| `main_r36s.cpp` stub | links against native-lib → native executable | sdl2emu CMake → `make native` | ✓ WIRED | `link.txt` shows `main_r36s.cpp.o` + `libnative-lib.a` + full emulator stack |
| `menu_r36s.cpp` stub | links against native-lib → menu executable | sdl2emu CMake → `make menu` | ✓ WIRED | `menu.dir/link.txt` shows `menu_r36s.cpp.o` + `libnative-lib.a` + FFmpeg libs + `-lEGL -lGLESv2` |
| zram swap (override) | link stage does not OOM | `make native menu` completes | ✓ WIRED | Build completed 100%, both binaries produced; link log shows no OOM |
| dynarmic submodule | CPU JIT compiles + links | git submodule → dynarmic target → libdynarmic.a | ✓ WIRED | Build log: `Built target dynarmic` (+ `mcl`, `priv`); `link.txt` includes `libdynarmic.a libmcl.a` |

### Data-Flow Trace (Level 4)

N/A — this phase produces build artifacts (binaries, static libs, scripts), not
runtime data-rendering components. The "data" is the build pipeline itself,
traced end-to-end via `build_r36s.log` (CMake configure → 59 targets built →
`native`/`menu` linked → executed rc=0).

### Behavioral Spot-Checks

| Behavior | Command (on R36S) | Result | Status |
| -------- | ----------------- | ------ | ------ |
| `native` executes and exits cleanly | `./build/native; echo rc=$?` | `rc=0` | ✓ PASS |
| `menu` executes and exits cleanly | `./build/menu; echo rc=$?` | `rc=0` | ✓ PASS |
| `native` is aarch64 ELF | `file build/native \| grep aarch64` | `ELF 64-bit LSB pie executable, ARM aarch64` | ✓ PASS |
| `menu` is aarch64 ELF | `file build/menu \| grep aarch64` | `ELF 64-bit LSB pie executable, ARM aarch64` | ✓ PASS |
| FFmpeg libs are valid archives | `file libavformat.a \| grep "ar archive"` | `current ar archive` (all 5) | ✓ PASS |
| CMake configure succeeds | grep `Configuring done\|Build files have been written` in `build_r36s.log` | both present | ✓ PASS |
| Full emulator stack links | grep `Built target` count in `build_r36s.log` | 59 unique targets, incl. dynarmic, epoc*, drivers, FFmpeg-adjacent | ✓ PASS |

### Probe Execution

No conventional `scripts/*/tests/probe-*.sh` probes declared in the phase
PLAN/SUMMARY. The behavioral spot-checks above serve the same role (on-device
binary execution + build log inspection).

### Requirements Coverage

| Requirement | Source Plan | Description | Status | Evidence |
| ----------- | ----------- | ----------- | ------ | -------- |
| BUILD-01 | 01-01-PLAN | Setup native build env: 4GB swap, apt packages, g++ >= 12 | ✓ SATISFIED | OS = Debian Trixie; g++ 14.2.0; all 10 apt packages `ii`; swap active via zram (override — OOM intent met, full link completed) |
| BUILD-02 | 01-02-PLAN | Pre-build FFmpeg aarch64 + fix hardcoded `/usr/lib-flip` path | ✓ SATISFIED | 5 FFmpeg `.a` built on-device; `linux_r36s-build.sh` uses `/usr/lib/aarch64-linux-gnu` + native gcc/g++; root CMake defaults `CUSTOM_LINK_PATH` for R36S |
| BUILD-03 | 01-03-PLAN | Add `R36S_DARKOS` CMake target: main_r36s/menu_r36s, EGL+GLESv2, `-march=armv8-a+crc -mtune=cortex-a53`, build `native` + `menu` | ✓ SATISFIED | All 4 CMake files have R36S blocks; both binaries built, aarch64 ELF, rc=0; flags.make confirms exact compile flags; link.txt confirms EGL+GLESv2 |

No orphaned requirements — REQUIREMENTS.md traceability table maps exactly
BUILD-01/02/03 to Phase 1, all three covered by plans 01-01/02/03.

### Anti-Patterns Found

| File | Line | Pattern | Severity | Impact |
| ---- | ---- | ------- | -------- | ------ |
| (none) | — | — | — | — |

No `TBD`/`FIXME`/`XXX`/`TODO`/`HACK`/`PLACEHOLDER` markers in any of the 10
phase-modified files. The `main_r36s.cpp`/`menu_r36s.cpp` stubs (`return 0;`)
are **intentional** by design (D-09/D-10 in 01-CONTEXT.md: the de-risk gate
explicitly wants no R36S-specific logic yet — the stub's purpose is to prove
the link chain, not to implement features). The benign libGLESv2.so `.dynsym`
linker warnings are emitted by the dArkOS-shipped shared library, not by phase
code, and do not prevent linking.

### Human Verification Required

None.

All truths are verified programmatically against the on-device state (via the
SSH bridge). The swap deviation is a documented override, not a human-decision
item. The MVP-mode user-story-format discrepancy is a planning-format note
(non-blocking for this build-environment phase whose deliverables are binary
artifacts, not a user-facing feature slice).

### Gaps Summary

No gaps. All 4 Success Criteria are satisfied:

- SC1 (g++ >= 12, dArkOS/Trixie) — fully met.
- SC2 (swap active + apt packages) — met via documented zram swap override
  (RAM+swap = 2.37 GB > 2 GB target; full link completed without OOM); all
  10 apt packages installed.
- SC3 (FFmpeg hand-built + path fixed) — fully met; all 5 static libs built
  on-device, path parameterized for R36S, link stage succeeds.
- SC4 (`cmake -DR36S_DARKOS=ON` builds native+menu with EGL+GLESv2 +
  armv8-a+crc/cortex-a53) — fully met; both binaries built, aarch64 ELF, rc=0,
  exact compile flags and link libraries confirmed via `flags.make` and
  `link.txt`.

The phase's stated de-risk intent ("does the brownfield fork build here at
all?") is conclusively proven: the `native` and `menu` link lines include the
full emulator stack (`libnative-lib libepoc libepockern libepocservs libdrivers
libcpu libdynarmic libmcl libcubeb` + 5 FFmpeg `.a` + 40+ other static libs),
and 59 unique CMake targets compiled cleanly. This is exactly the de-risk gate
the phase set out to be.

---

_Verified: 2026-07-27T23:50:00Z_
_Verifier: Claude (gsd-verifier)_
_Method: on-device inspection via SSH bridge (`ark@192.168.1.238`) + host-side repo/git audit_
