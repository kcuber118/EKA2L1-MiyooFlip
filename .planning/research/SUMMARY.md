# Project Research Summary: R36S dArkOS Port

**Synthesis Date:** 2026-07-27
**Sources synthesized:** STACK.md, FEATURES.md, ARCHITECTURE.md, PITFALLS.md (all 2026-07-27)
**Scope:** Port EKA2L1 (C++20 N-Gage/Symbian emulator) to the R36S handheld running dArkOS, built natively on-device, with EmulationStation integration.

This document cross-references the four research outputs. Where they agree, that is a strong recommendation. Where they diverge, the conflict is surfaced and a resolution based on evidence is given.

---

## Key Findings

### Stack

- **dArkOS is Debian Trixie (Debian 13 testing, 2025)** — *not* original ArkOS (Ubuntu 19.10). This is the single most load-bearing fact. It ships GCC 14.2 and CMake 3.31.6 via stock `apt`, both far above EKA2L1's hard floors (C++20, CMake ≥3.8). Native on-device build is viable with no cross-compile, no manual toolchain bring-up. Confidence: High.
- **42 vendored git submodules** (`src/external/`) provide all third-party code; there is no vcpkg/conan/package.json. Do not upgrade any pinned SHA (dynarmic, ext-boost, ffmpeg are forks).
- **Dev deps to apt-install:** `build-essential`, `libsdl2-dev`, `libsdl2-ttf-dev`, `libdrm-dev`, `libgbm-dev`, `libegl1-mesa-dev`, `libgles2-mesa-dev`, `libasound2-dev`, `ccache`, `python3`. The Mali blob (`libmali-bifrost-g31-rxp0-gbm.so`) and SDL2 runtime are pre-installed by the OS image.
- **FFmpeg must be hand-built before CMake** — `src/external/ffmpeg/linux_aarch64-build.sh` is not invoked by CMake and fails late at link if skipped. The script hardcodes `CUSTOM_LINK_PATH="/usr/lib-flip"` which is wrong for R36S and must be edited.
- **GLES selection: use `EGL`+`GLESv2` (Trimui Brick pattern), NOT `mali`+`drm` (Miyoo Flip pattern).** dArkOS exposes Mesa EGL/GLESv2 dev headers and the Mali blob surfaces as standard `libEGL.so`/`libGLESv2.so` symlinks. Confidence: High.
- **Hardware constraints:** 1GB RAM, quad Cortex-A53 @1.5GHz, SD-card I/O. Swap is *required* (4GB recommended, 2GB floor). `-j2` is the sweet spot; `-j4` risks OOM. Build inside `tmux`/`screen`.
- **CPU tuning:** `-march=armv8-a+crc -mcpu=cortex-a53 -mtune=cortex-a53` (clone Trimui Brick). Do NOT use the Miyoo Flip's `cortex-a55`/armv8.2 flags — R36S is ARMv8.0-A.
- **Cold build estimate:** 1.5–2.5 hours with `-j2` + swap (Medium confidence — analogy-based, needs hands-on verification).

### Features

- **Table stakes split into two buckets:** (1) porting the binary to R36S hardware (mostly inherited from Trimui Brick — same SoC/GPU), and (2) integrating into dArcOS EmulationStation (mostly NEW — Brick/Miyoo Flip use their own launchers, not ES).
- **ES integration (NEW work):** custom `<system>` entry in `/etc/emulationstation/es_systems.cfg`, binary placement under `/roms/ngage/`, a `run.sh` wrapper that `cd`s to the data dir, `gamelist.xml` + boxart, and clean exit-to-ES behavior.
- **Controller mapping:** SDL2 joystick (not raw evdev). R36S SDL codes documented (B=0,A=1,X=2,Y=3,L1=4,R1=5,L2=6,R2=2,Dpad 8-11,Select=12,Start=13,Fn=16; axes 0/1=L, 2/3=R). Must be hardcoded into `main_r36s.cpp`.
- **Avoid the force-quit bug** — `main_mflip.cpp`/`main_trimuiBrick.cpp` `default:` case force-quits on unmapped buttons; `main_r36s.cpp` must ignore unmapped buttons instead. This is table-stakes, not a differentiator.
- **Packaging finding (conflicts with brief):** dArkOS has NO single "pak module" format. Two coexisting patterns: (a) custom ES `<system>` entry + binaries under `/roms/`, and (b) PortMaster `.zip` port packages into `/roms/ports/`. Recommend shipping (a) as primary, (b) as optional.
- **Differentiators:** PortMaster `.zip` + `control.txt`/gptokeyb integration, self-contained `install.sh`, per-game rotation overrides, curated N-Gage boxart pack, multi-disc/multi-app handling.
- **Anti-features (explicitly cut):** netplay/btnet, J2ME/DRM feature work, `main_*.cpp` refactor (deferred tech-debt), cross-compile/CI, ArkOS/ROCKNIX support, overclock tuning, security fixes from CONCERNS.md.
- **Definition of Done:** "5+ N-Gage games playable" (boot + sound + save + no crash), NOT a specific FPS target.

### Architecture

- **R36S ≈ Trimui Brick at the link-library level.** Same RK3326 aarch64, same Mali-G31, same DRM/KMS/GBM. `main_r36s.cpp` is a near-copy of `main_trimuiBrick.cpp` with five concrete divergences.
- **Five divergences from Brick:** (1) Display orientation — OS handles rotation via `mipi-panel.dtbo`; app sees 640×480 landscape; in-app `emu_Emulator_rotate()` hotkey still needed for portrait N-Gage titles. (2) Input — two analog sticks + Fn button; fix the force-quit `default:` case. (3) GPU — same `EGL GLESv2` libs as Brick. (4) Audio — same ALSA/cubeb path, no per-target code. (5) ES launch contract — wrapper script translates `%ROM%` to `./native 4 <path.st>` and `cd`s to data dir.
- **Recommended approach: FULL COPY** of `main_trimuiBrick.cpp` → `main_r36s.cpp` and `menu_trimuiBrick.cpp` → `menu_r36s.cpp`, with surgical edits (not `#ifdef` litter). The triplication refactor stays out of scope per PROJECT.md.
- **Must-change list in `main_r36s.cpp`:** `default:` button case (no-op, not force-quit), default resolution to 640×480 (the Brick's 1024×768 fallback is wrong for R36S), SDL env-var forcing (`SDL_VIDEODRIVER=kmsdrm`, `SDL_AUDIODRIVER=alsa`), Guide-button remap (R36S has no Guide), rotation hint seeding.
- **Must-change in `menu_r36s.cpp`:** window dims to 640×480, ship `MiSans-Normal.ttf` (CJK glyphs needed for existing Chinese labels).
- **Integration layout:** binaries in `/usr/local/bin/eka2l1-native` + `eka2l1-menu`, wrapper `/usr/local/bin/eka2l1`, data dir under `/roms/eka2l1/` (survives OS reflashes), ROMs in `/roms/ngage/`, BIOS-equivalent firmware in `/roms/bios/`.
- **Build order:** 10 phases from environment setup → CMake scaffold → boot → input → orientation → audio → menu → ES integration → packaging → game validation. Phases 4/5/6 parallelize after boot; 8-10 are strictly sequential.

### Pitfalls

- **Top 5 critical pitfalls (by impact for a new native porter):**
  1. **B4 — C++20 unsupported by device g++** (ArkOS ships GCC 9; some dArkOS images may ship GCC 10/11 with C++20 gaps). Fix: `g++ --version` first, install g++-12/clang-14 if needed.
  2. **R4 — Force-quit on unmapped button** (replicating `main_mflip.cpp:1154`). The single highest-impact *behavioral* bug — R36S Fn button and clone variants constantly trigger it. The `default:` case must `break`, not `sendKey(-1)`.
  3. **B1/B3 — OOM kill / build-killed-midway** on 1GB RAM + slow SD. Without swap + `-j2` + `tmux`, the user loops on half-builds.
  4. **D1/R1 — Wrong GLES library variant + screen-orientation mismatch.** Produces "built but black screen"; hard to debug without EGL experience.
  5. **B5/B6 — Missing `build-essential`/`stdint.h` and unbuilt FFmpeg.** dArkOS is an end-user image, not a dev image; FFmpeg is a manual pre-step.
- **dynarmic supports AArch64 hosts** (lioncash/dynarmic confirms "AArch64" in supported architectures). R36S uses the *real dynarmic JIT*, not the slow interpreter fallback. Performance concerns are about RK3326's raw MHz, not about being forced onto an interpreter.
- **SDL_GameControllerDB is vendored but NOT wired in.** Grep of `src/emu/sdl2emu/` shows no `SDL_GameControllerAddMapping`/`SDL_GameControllerOpen` calls — the frontend uses raw `SDL_Joystick` positional indices. So SDL2's DB will NOT normalize R36S quirks; every mapping must be hardcoded.
- **R36S right-joystick axis-swap bug** (teamxnl) — known defect on ArkOS 2.0 units; right stick X/Y transposed. Since input is positional, this won't self-correct — needs a config flag.
- **Permissions gotcha:** dArkOS runs ES as user `ark` (not root); verify `ark` is in `input`/`video`/`audio`/`render` groups and that `/roms/` install dirs are writable.
- **Save-state corruption risk** from improper shutdown — document "use Select+Start to exit"; consider trapping SIGINT/SIGTERM.

---

## Cross-File Convergence

These are points where 3 or 4 files independently reach the same conclusion. Treat each as a strong, near-certain recommendation.

### 1. GLES selection: EGL + GLESv2 (Trimui Brick pattern) — *Stack + Architecture + Pitfalls agree*

All three technical files converge: R36S/dArkOS should use the Trimui Brick GLES pattern (`set(GLES2_LIB "EGL" "GLESv2")`), not the Miyoo Flip `mali`+`drm` pattern. Rationale converges across files:
- **Stack:** dArkOS ships Mesa EGL/GLESv2 dev headers via apt; the Mali blob exposes standard `libEGL.so`/`libGLESv2.so` symlinks; `-lmali` direct linking is the Miyoo Flip pattern and is wrong on Debian.
- **Architecture:** the existing Trimui Brick `set(GLES2_LIB "EGL" "GLESv2")` line is correct for R36S unchanged; no raw `mali`/`drm` libs needed.
- **Pitfalls (D1):** libmali ships in `gbm`/`x11`/`fbdev` variants — only one matches the dArkOS display backend; the user MUST verify with `readlink -f`/`dpkg -l | grep mali` before assuming, but the EGL+GLESv2 symlink layer is the right abstraction.

**Action:** clone the Trimui Brick CMake branch verbatim for the GLES lib list; verify symlinks resolve on the actual device before first link.

### 2. Force-quit bug is must-not-replicate — *all 4 files flag it*

Every file independently names the `default:` case force-quit (in `main_mflip.cpp:1154` and `main_trimuiBrick.cpp:1110-1114`) as the #1 behavioral bug to avoid:
- **Features:** calls it "table-stakes usability fix, not a feature."
- **Architecture:** details the exact lines and the required change (`default:` → log-and-ignore).
- **Pitfalls (R4):** ranks it #2 overall critical pitfall, the "single highest-impact behavioral pitfall," with a literal code comment (`//未识别的键也退出`) confirming intent.
- **Stack:** implicitly assumes the fix in its "What NOT to Do" framing.

**Action:** in `main_r36s.cpp`, the button-switch `default:` MUST `break;` (no `sendKey(-1)`, no `capturing=false`). Add a code comment explicitly noting "do NOT replicate main_mflip.cpp default-case force-quit bug." Re-verify by mashing Fn during gameplay in P6.

### 3. ES integration pattern — *Features + Architecture agree*

Both files prescribe the same EmulationStation integration:
- Custom `<system>` block in `/etc/emulationstation/es_systems.cfg` (Architecture provides exact XML).
- Binaries + data under `/roms/ngage/` (or `/roms/eka2l1/`).
- A `run.sh` wrapper that `cd`s to the data dir and translates `%ROM%` → `./native 4 <path.st>`.
- `gamelist.xml` + boxart for scraper/theme integration.
- Clean exit-to-ES teardown.

Architecture additionally specifies `/usr/local/bin/eka2l1` as the wrapper location and `/roms/bios/` for firmware. Features adds that PortMaster `.zip` is a viable *alternative* distribution format (see Conflicts below).

### 4. Full-copy approach for main_r36s.cpp/menu_r36s.cpp — *Architecture + Pitfalls agree*

- **Architecture:** recommends full copy of `main_trimuiBrick.cpp`/`menu_trimuiBrick.cpp` with surgical edits, because the divergence points are spread across the event loop and `#ifdef` litter would be fragile.
- **Pitfalls (G2):** confirms input must be hardcoded because SDL_GameControllerDB is vendored but not wired in — which means the existing positional `joy2emu(button)` pattern carries over, and the R36S button indices must be hardcoded (or read from `keymap.cfg`) rather than relying on SDL2 normalization.

**Action:** seed `main_r36s.cpp`/`menu_r36s.cpp` from the Brick equivalents; hardcode R36S button/axis indices; do not attempt the `main_common.cpp` refactor this round.

### 5. dynarmic = real JIT, performance is CPU-bound — *Pitfalls (with Architecture corroboration)*

Pitfalls confirms dynarmic supports AArch64 hosts, so R36S gets the real JIT, not the interpreter. Architecture corroborates that performance is inherited from the Brick (same SoC). The implication: performance tuning is out of scope; ship "playable" before "fast."

---

## Conflicts & Resolutions

### Conflict 1: GCC version risk — does the build work out of the box?

- **Stack:** dArkOS is Debian Trixie 2025 with GCC 14.2 default — C++20 fully supported, build works out of the box. Confidence: High.
- **Pitfalls (B4):** warns that *ArkOS* ships GCC 9 (incomplete C++20) and that *some dArkOS images* may ship GCC 10/11 with C++20 gaps; ranks this the #1 critical pitfall and says the user MUST verify `g++ --version` first.

**Resolution:** *Both are correct, and they do not actually contradict — they describe different images.* Stack's claim is specifically about dArkOS (Debian Trixie 2025), which ships GCC 14.2. Pitfalls' warning is about (a) original ArkOS (explicitly out of scope per PROJECT.md) and (b) the general risk that a new user won't verify. **Resolution: dArkOS specifically is fine, but the user must verify `g++ --version` and `cat /etc/os-release` on the actual device before assuming.** If on original ArkOS, the answer is "install dArkOS." Stack's smoke-test recommendation (build with `-DTRIMUI_BRICK=ON` first to validate the toolchain independently of the port work) is the right de-risking step.

### Conflict 2: Packaging format — is there a "pak module"?

- **Project brief (implicit):** assumes a single "pak/module" format.
- **Features:** explicitly states NO single pak format exists — two coexisting patterns: (a) custom ES `<system>` entry + `/roms/` tree, (b) PortMaster `.zip` port package. Notes DraStic/Kodi ship baked into firmware; community emulators typically use (a).
- **Architecture:** refers loosely to "pak/module packaging" and the "dArkOSRE pak/module pattern" when discussing `/roms/eka2l1/` data placement.

**Resolution:** Features' finding is the authoritative one (it investigated distribution formats directly). **There is no single pak format. Recommend shipping BOTH artifacts:**
1. **Primary:** `eka2l1-r36s-darkos-<version>.tar.gz` — `/roms/ngage/` tree (binaries + config + data + `run.sh`), `gamelist.xml`, boxart pack, and an `install.sh` that patches `es_systems.cfg` and restarts ES. This is the native dArkOS integration.
2. **Secondary (optional):** PortMaster-compatible `EKA2L1.zip` for cross-firmware reach and GUI install/update/uninstall.

Architecture's `/roms/eka2l1/` data-dir recommendation is compatible with both. The roadmap should treat the PortMaster package as a stretch/differentiator phase, not a table-stakes phase.

### Conflict 3: Build time estimates

- **Stack:** 1.5–2.5 hours cold (Medium confidence, analogy-based — "no authoritative EKA2L1-on-R36S timing exists yet").
- **Pitfalls (B1/B3):** refers to "30-60+ min" build windows and "multi-hour" native builds without a precise number.

**Resolution:** Not a true conflict — Pitfalls' numbers are looser and consistent with Stack's range. **Resolution: treat 1.5–2.5 hours as the planning estimate, but verify hands-on and update.** The risk to plan around is not the exact duration but the fragility (OOM, SSH drop, disk space) — all three of which Pitfalls details. Build inside `tmux`, with swap, on the larger SD card.

### Conflict 4: Screen rotation — whose job is it?

- **Architecture:** R36S rotation is handled at OS/kernel level (`mipi-panel.dtbo`, kernel DRM plane rotation); the app sees a 640×480 landscape surface. Do NOT rotate in `main_r36s.cpp` init. BUT the in-app `emu_Emulator_rotate()` hotkey (Select+A) is *more useful* on R36S because portrait N-Gage titles need rotation to fill the landscape screen.
- **Pitfalls (R1):** lists "screen orientation wrong" as a pitfall and suggests possibly rotating the GLES projection matrix in `main_r36s.cpp` if the panel is physically portrait but driven landscape.

**Resolution:** Not a true contradiction — they address different layers. **Resolution: rotation is owned by the OS (`mipi-panel.dtbo`); the app should NOT rotate at init. The in-app `emu_Emulator_rotate()` hotkey handles per-game portrait-to-landscape rotation and is the correct mechanism (it is backend-agnostic, wired through `state.cpp:70`).** Pitfalls' GLES-projection-matrix suggestion is a fallback *only* if testing shows an upside-down image (which would indicate a wrong dtbo, an OS-level fix). Do not rotate the framebuffer at the DRM level from app code.

---

## Implications for Roadmap

### Phase structure (synthesizing Architecture's 10 phases + Pitfalls' P1-P6 + Features' table-stakes/differentiators)

The phase orders from all three technical files are mutually consistent. Recommended structure:

1. **P1 — Environment/Build setup.** Flash dArkOS, verify `g++ --version` (≥12, ideally 14.x per Stack), apt-install dev deps + ccache, create 4GB swap, run FFmpeg prebuild (fix `CUSTOM_LINK_PATH`), clone + submodules (preferably rsync from a fast PC per Pitfalls B7). **De-risk:** smoke-test with `-DTRIMUI_BRICK=ON` build to validate toolchain + GLES stack before any R36S-specific code.

2. **P2 — CMake scaffold.** Add `R36S_DARKOS` branch to root `CMakeLists.txt` (clone Trimui Brick flags) and `src/emu/sdl2emu/CMakeLists.txt` (select `main_r36s.cpp`/`menu_r36s.cpp`/`EGL GLESv2`). Stub `main_r36s.cpp` = empty `main()`.

3. **P3 — Boot.** Copy `main_trimuiBrick.cpp` → `main_r36s.cpp`. Fix default resolution to 640×480. Add SDL env-var forcing. **Done:** black SDL window, DRM master acquired.

4. **P4/P5/P6 — Input, Orientation, Audio (parallelizable after P3).** Input: hardcode R36S indices, fix `default:` force-quit FIRST (Pitfalls R4), handle right-stick axis-swap flag. Orientation: verify OS rotation, test Select+A hotkey. Audio: verify ALSA/cubeb.

5. **P7 — Menu.** Copy `menu_trimuiBrick.cpp` → `menu_r36s.cpp`, window 640×480, ship `MiSans-Normal.ttf`.

6. **P8 — ES integration.** Wrapper script, `es_systems.cfg` `<system>` entry, `.st` files in `/roms/ngage/`, `gamelist.xml`. **Done:** boot → ES → N-Gage → game → clean return.

7. **P9 — Packaging.** Primary `.tar.gz` + `install.sh`; optional PortMaster `.zip` (stretch).

8. **P10 — Game validation.** Test 5 target games (Snake, Asphalt, System Rush, Mile High Pinball, Path of a Ninja) end-to-end.

### Dependencies to plan around
- P1 gates everything — the build is the single longest, most fragile step (Pitfalls B1-B8).
- P3 (boot) gates P4/P5/P6 (parallelizable).
- P2 gates P7 (menu doesn't need a booting game).
- P8 is strictly sequential after P3 + P7.
- P9 is strictly sequential after P8.
- P10 is strictly sequential after P9.

### Risks to plan around
- **Build fragility (Pitfalls B1-B8):** swap, `-j2`, `tmux`, build on the larger SD card, `rm -rf build/` on any interruption. Budget for at least one false start.
- **GLES variant mismatch (Pitfalls D1):** verify `readlink -f libGLESv2.so` and `dpkg -l | grep mali` before finalizing the CMake branch.
- **Force-quit bug (Pitfalls R4):** explicit code review + gameplay test (mash Fn) in P4 and again in P10.
- **Input positional layout (Pitfalls R2/R3, G2):** hardcode indices, add a calibration/test mode, watch the right-stick axis-swap bug.
- **Permissions (Pitfalls G4):** test as user `ark` from ES, not just root via SSH; verify group membership.
- **Audience expectations (Pitfalls C1-C4):** ship a "first-time setup" README (firmware install, `./native` subcommand codes), pin and document the exact dArkOS build version, state "not tested on ArkOS/ROCKNIX."
- **Packaging ambiguity (Features):** do not assume a single pak format; plan for the `.tar.gz` + `install.sh` as primary and treat PortMaster `.zip` as stretch.

### Out-of-scope items (do not expand into)
- Netplay/btnet, J2ME/DRM feature work, `main_*.cpp` refactor, cross-compile/CI, ArkOS/ROCKNIX support, overclock/perf tuning, security fixes from CONCERNS.md (DSA OOB, `system()` calls, launcher leaks) — only the force-quit bug is in-scope because it directly harms R36S usability.

---

## Sources

Consolidated from the four research files. Direct URLs:

- dArkOS repo: https://github.com/christianhaitian/dArkOS
- dArkOS is Debian Trixie: https://www.reddit.com/r/R36S/comments/1puxf12/new_debian_based_arkos_released_darkos/
- southoz/dArkOSRE-R36 (community fork): https://github.com/southoz/dArkOSRE-R36
- Debian Trixie gcc-14: https://packages.debian.org/trixie/gcc-14
- Debian Trixie cmake (3.31.6-2): https://packages.debian.org/trixie/cmake
- ArkOS Building wiki (Mali blob cp command): https://github.com/christianhaitian/arkos/wiki/Building
- ArkOS install_headers.sh (dev package list): https://github.com/christianhaitian/arkos/blob/main/Headers/install_headers.sh
- ArkOS "Building packages and modules on your device": https://github.com/christianhaitian/arkos/wiki/Building-packages-and-modules-on-your-device
- ArkOS "Emulators and Ports": https://github.com/christianhaitian/arkos/wiki/Emulators-and-Ports
- ArkOS issue #455 (stdint.h native-compile failure): https://github.com/christianhaitian/arkos/issues/455
- ArkOS issue #281 (es_systems.cfg location): https://github.com/christianhaitian/arkos/issues/281
- dov/r36s-programming (native compile + SDL2 button/axis map): https://github.com/dov/r36s-programming
- xanthiacoder/r36s-input-tester (R36S input codes): https://github.com/xanthiacoder/r36s-input-tester
- ROCKNIX R36S device page: https://github.com/ROCKNIX/distribution/wiki/RG353-Tree---R36S
- teamxnl.com (R36S right-stick axis-swap bug): https://teamxnl.com
- lumerk.com (R36S ALSA audio config): https://lumerk.com
- lioncash/dynarmic (AArch64 host support): https://github.com/lioncash/dynarmic
- tsukumijima/libmali-rockchip (Mali-G31 variants): https://github.com/tsukumijima/libmali-rockchip
- linux-sunxi.org Mali binary driver (symlink pattern): https://linux-sunxi.org/Mali_binary_driver
- Panfrost Mali-G31 context: https://www.reddit.com/r/linux/comments/nzqquq/
- Aloshi/EmulationStation GAMELISTS.md (gamelist.xml schema): https://github.com/Aloshi/EmulationStation/blob/master/GAMELISTS.md
- PortMaster packaging guide (build_release.py): https://github.com/PortMaster-New/PortMaster
- Debian Wiki ReduceBuildMemoryOverhead (swap/-j guidance): https://wiki.debian.org/ReduceBuildMemoryOverhead

Codebase references (read directly during research):
- `src/emu/sdl2emu/src/main_trimuiBrick.cpp` (1173 lines), `main_mflip.cpp` (`:1140-1170`, `:1154` force-quit), `menu_trimuiBrick.cpp` (774 lines)
- `src/emu/sdl2emu/CMakeLists.txt`, root `CMakeLists.txt` (`:12-18`)
- `src/emu/drivers/src/graphics/backend/context_egl_trimuiBrick.cpp`
- `src/external/ffmpeg/linux_aarch64-build.sh` (hardcoded `CUSTOM_LINK_PATH="/usr/lib-flip"`)
- Project files: `PROJECT.md`, `INTEGRATIONS.md`, `ARCHITECTURE.md`, `codebase/CONCERNS.md`, `codebase/STACK.md`, `STRUCTURE.md`

---

*Synthesis complete. Open items requiring hands-on verification on the physical R36S: (1) exact Mali blob path and `libGLESv2.so` symlink existence; (2) real cold-build wall-clock time; (3) whether `-j2` survives the dynarmic/link stage or `-j1` is needed; (4) right-stick axis-swap presence on the specific unit; (5) SDL2 controller GUID recognition (whether `SDL_IsGameController` returns true for the built-in pad).*
