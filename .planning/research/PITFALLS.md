# Pitfalls Research: R36S dArkOS Port

**Research date:** 2026-07-27
**Sources:** WebSearch + WebFetch (real-world porting reports), `PROJECT.md`, `codebase/CONCERNS.md`, `codebase/STACK.md`, plus direct read of `main_mflip.cpp:1140-1170` and `sdl2emu/CMakeLists.txt`.

## Summary

This port adds a 4th CMake target (`R36S_DARKOS`) to a fork that already builds on Miyoo Flip (RK3326/Mali/DRM), Trimui Brick (RK3326/EGL/GLESv2), and x64 Ubuntu. The user is **new to cross-platform C++ handheld porting** and will **build natively on the R36S device** (1 GB RAM, Cortex-A53 @ 1.5 GHz, slow SD-card I/O). Both constraints dominate the pitfall list: the build itself is the most likely failure point, and mistakes that an experienced porter would avoid (wrong `-j`, no swap, missing `build-essential`, killed mid-build) will hit this user.

Five facts from the research harden the picture:

1. **ArkOS (the older Ubuntu-2019 base) ships GCC 9**, which has *incomplete* C++20 support and is below EKA2L1's stated requirement (GCC >= 12 or Clang >= 14, per `STACK.md`). **dArkOS uses a newer Debian-2023 base** and is more likely to have a usable g++, but the user MUST verify `g++ --version` before the first build — a new user will not intuit this.
2. **ArkOS is documented to fail native compiles with `fatal error: stdint.h: No such file or directory`** (christianhaitian/arkos#455) because `build-essential` / `libstdc++-dev` are not pre-installed. dArkOS inherits this risk.
3. **dynarmic DOES support AArch64 hosts** (lioncash/dynarmic: "Supported host architectures: x86-64; AArch64"). So R36S will use the real dynarmic JIT, NOT the slow interpreter fallback. Performance concerns are about RK3326's raw speed, not about being forced onto an interpreter.
4. **The R36S ships with a known "right joystick swapped axis X with Y" bug on ArkOS 2.0** (teamxnl). This is exactly the kind of hardware-specific axis swap that will make analog input feel broken unless `main_r36s.cpp` maps axes explicitly.
5. **The existing code does NOT use `SDL_GameControllerAddMapping` or the vendored `SDL_GameControllerDB`** (confirmed by grep of `src/emu/sdl2emu/`). Input is positional raw-joystick (`joy2emu(button_index)`). So SDL2's controller DB will NOT auto-correct R36S quirks — every mapping must be hardcoded or read from `keymap.cfg`.

Phase references below assume the standard port phase order: **P1 Environment/Build**, **P2 Display/GLES**, **P3 Input**, **P4 Audio/Save**, **P5 dArkOS Integration (pak/es_systems)**, **P6 Game Validation/Release**.

---

## Build-Time Pitfalls (RK3326 native)

### B1. OOM kill mid-compile (cc1plus / ld killed)
- **Warning signs**: Build runs 20-40 min then dies silently, or `g++: internal compiler error: Killed (program cc1plus)`. `dmesg | tail` shows `Out of memory: Killed process <pid> (cc1plus)` or `(ld)`. The terminal just returns to prompt with no obvious compile error. Linking the final `native` binary (large, many vendored static libs) is the peak RAM consumer.
- **Prevention**: (1) Create a 2-4 GB swap file BEFORE the first build: `sudo fallocate -l 4G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile`, add to `/etc/fstab`. (2) Build with `make -j2` maximum (NOT `-j$(nproc)` which gives 4 parallel cc1plus on a 1 GB box). (3) Consider `-j1` for the link step. (4) Close EmulationStation / other apps during build (`sudo systemctl stop emulationstation` if needed). (5) Add `-gsplit-dwarf` to reduce per-process linker memory if needed.
- **Phase**: P1 (Environment/Build) — must be set up before `cmake --build`.

### B2. Out of disk space on SD card
- **Warning signs**: `No space left on device`; CMake fails mid-write; `cmake --build` aborts with write errors to `.o` files; object files appear then vanish. The R36S boot/root SD card is often small (8-16 GB) and dArkOS + ROMs already consume most of it. 42 git submodules + build artifacts can exceed 3-5 GB.
- **Prevention**: (1) Check `df -h` on BOTH cards before starting — build on the larger card or an external USB drive. (2) Build in a directory on the ROMs SD card (usually larger) rather than the root filesystem: e.g. `/roms/build/eka2l1`. (3) Set CMake build dir explicitly: `cmake -B /roms/build/eka2l1-build -S .`. (4) Run `make clean` between experimental builds. (5) Remove old `.o` artifacts and the ccache dir (`~/.ccache`) if disk gets low.
- **Phase**: P1.

### B3. Build killed midway (battery dies / SSH drops / accidental Ctrl-C) leaving broken state
- **Warning signs**: Re-running `make` produces cascading "missing dependency" errors that weren't there before; CMake cache is half-written; `CMakeCache.txt` references stale paths. A new user will assume the code is broken rather than that the build state is corrupt.
- **Prevention**: (1) Always build over `tmux` or `screen` so an SSH drop doesn't kill the build: `tmux new -s build`, run cmake/make inside, detach with Ctrl-B d. (2) Plug in the charger for the whole build (30-60+ min). (3) After any interrupted build, blow away the build dir entirely: `rm -rf build/ && cmake -B build -S .` — do NOT trust incremental recovery. (4) Use `make -k` only if you understand which targets failed; for a new user, full clean rebuild is safer.
- **Phase**: P1.

### B4. C++20 not supported by the device's g++ (version too old)
- **Warning signs**: Errors like `error: 'std::format' is not a member of 'std'`, `error: expected ',' or '...' before '<' token` on concepts/`requires` clauses, `error: 'c++20' is not a valid standard`, or `/usr/include/c++/9/...` paths in errors. The single most common cause: ArkOS's older images ship GCC 9; even some dArkOS images may ship GCC 10/11 which still have GAPS in C++20 (concepts, ranges, `<format>`). EKA2L1 root `CMakeLists.txt` mandates `set(CMAKE_CXX_STANDARD 20)` and `STACK.md` says GCC >= 12 or Clang >= 14.
- **Prevention**: (1) FIRST thing on device: `g++ --version`. If < 12, install a newer one BEFORE attempting the build: on dArkOS (Debian base) try `sudo apt update && sudo apt install g++-12` (or `g++-13`), then tell CMake: `cmake -DCMAKE_C_COMPILER=gcc-12 -DCMAKE_CXX_COMPILER=g++-12 ...`. (2) If apt doesn't have g++-12, add the Debian testing/toolchain repo or fall back to Clang 14+: `sudo apt install clang-14`. (3) Do NOT try to "downgrade" EKA2L1 to C++17 — the codebase uses C++20 features pervasively; fixing them is out of scope and will break the other 3 targets.
- **Phase**: P1 — verify before first `cmake` invocation. This is the #1 thing a new user will waste hours on.

### B5. Missing toolchain headers / `fatal error: stdint.h: No such file or directory`
- **Warning signs**: The very first `#include <cstdint>` or `<stdint.h>` fails; errors reference `# include_next <stdint.h>`. Documented on ArkOS (christianhaitian/arkos#455) — the development toolchain is NOT pre-installed because ArkOS/dArkOS are end-user OS images, not dev images.
- **Prevention**: (1) Install the full dev meta-package up front: `sudo apt update && sudo apt install -y build-essential cmake git python3 pkg-config libstdc++-dev linux-libc-dev`. (2) Verify with a hello-world C++ compile before touching EKA2L1: `echo 'int main(){return 0;}' | g++-12 -std=c++20 -x c++ - -o /tmp/t && /tmp/t; echo $?` should print `0`. (3) Only proceed to EKA2L1 once that works.
- **Phase**: P1.

### B6. FFmpeg not pre-built (manual step) → link errors late in build
- **Warning signs**: After 30+ min of compiling, the link step fails with `cannot find -lavcodec -lavformat -lavutil -lswscale -lswresample` or unresolved `av_*` symbols. `STACK.md` / `CONCERNS.md` confirm: FFmpeg static libs must be hand-built FIRST via `src/external/ffmpeg/linux_aarch64-build.sh` — CMake will not invoke or validate it.
- **Prevention**: (1) Run `bash src/external/ffmpeg/linux_aarch64-build.sh` as the FIRST step after submodule init, BEFORE `cmake`. (2) Verify output exists: `ls src/external/ffmpeg/linux/aarch64/lib/` should show `libavcodec.a` etc. (3) This script itself may take 15-30 min on R36S and needs its own dev deps (`yasm`/`nasm`, `pkg-config`). Install those up front.
- **Phase**: P1 — before `cmake`.

### B7. Submodule init fails / hangs / corrupts on slow SD-card I/O
- **Warning signs**: `git submodule update --init --recursive` hangs for hours, or dies with `fatal: failed to clone` for one of the 42 submodules. `.git/modules/` ends up partially populated; later CMake can't find `src/external/dynarmic`, `src/external/ext-boost`, etc. The R36S SD card is the bottleneck — sustained clone throughput is low. `CONCERNS.md` also warns the mbedtls submodule is polluted with generated files and several submodule upstreams (dynarmic, ffmpeg, libcxxabi, ext-boost) point at forks/mirrors that may disappear.
- **Prevention**: (1) Prefer cloning the repo + submodules on a fast PC, then `rsync`/`scp` the fully-populated tree to the R36S — this single step can save hours and avoid SD-card corruption. (2) If cloning on-device, use shallow submodules: `git clone --depth 1 --shallow-submodules <repo>` then `git submodule update --init --recursive --depth 1`. (3) Run submodule init inside `tmux` so it survives SSH drops. (4) After init, run `git submodule status` and confirm no entry shows `-` (uninitialized) or `+` (different SHA) unexpectedly. (5) If mbedtls fails, follow `CONCERNS.md`: revert its working tree to the pinned SHA rather than re-running update (the submodule has committed generated files that conflict).
- **Phase**: P1.

### B8. Linker errors from missing ARM libraries (SDL2_ttf, EGL, GLESv2, dynarmic deps)
- **Warning signs**: `cannot find -lSDL2`, `-lSDL2_ttf`, `-lEGL`, `-lGLESv2`, `-ldrm`, `-lgbm`; or undefined references to `SDL_*` / `TTF_*`. The `CUSTOM_LINK_PATH` CMake variable is required with no default (`STACK.md`) — if unset or wrong for R36S, the build fails at link.
- **Prevention**: (1) Install dev packages: `sudo apt install libsdl2-dev libsdl2-ttf-dev libegl1-mesa-dev libgles2-mesa-dev libdrm-dev libgbm-dev`. (2) Determine R36S's actual GLES path (see D1 below — do NOT assume) and pass it via `-DCUSTOM_LINK_PATH=/usr/lib/aarch64-linux-gnu` (or wherever `libGLESv2.so` lives). (3) Verify each lib with `pkg-config --libs glesv2 egl sdl2 SDL2_ttf` and `ldconfig -p | grep -E 'GLESv2|EGL|SDL2'`. (4) dynarmic needs `ext-boost` headers; confirm `src/external/ext-boost/boost/` is populated.
- **Phase**: P1 / P2 boundary.

---

## dArkOS-Specific Pitfalls

### D1. Wrong GLES library path / variant (mali vs mali-fbdev vs EGL+GLESv2)
- **Warning signs**: CMake configures fine but link fails with `cannot find -lGLESv2` / `-lEGL`; OR binary builds but crashes at runtime with `eglInitialize failed`, `eglGetDisplay returned EGL_NO_DISPLAY`, or a black screen. On Mali-G31 (RK3326), libmali ships in three variants — `gbm`, `x11`, `fbdev` — and only ONE is correct for the dArkOS display backend. The package is named like `libmali-rk-bifrost-g31-rxp0-{gbm,x11,wayland-gbm,fbdev}`. Linking the wrong variant gives runtime EGL failures even when the link "succeeds" (symlinks may resolve but the backend doesn't match). The existing Trimui Brick target uses `EGL`+`GLESv2`; Miyoo Flip uses `mali`+`drm`. R36S/dArkOS is closest to Trimui Brick but the user MUST verify.
- **Prevention**: (1) Before writing the CMake branch, inspect the actual device: `ls -l /usr/lib/aarch64-linux-gnu/libMali* /usr/lib/libmali* /usr/lib/aarch64-linux-gnu/libGLESv2* /usr/lib/aarch64-linux-gnu/libEGL*` and `readlink -f /usr/lib/aarch64-linux-gnu/libGLESv2.so`. (2) Check the installed variant: `dpkg -l | grep -i mali` or `apt list --installed | grep mali`. (3) If only `libMali.so` exists without `libGLESv2.so`/`libEGL.so` symlinks, create them: `sudo ln -s $(readlink -f /usr/lib/aarch64-linux-gnu/libMali.so) /usr/lib/aarch64-linux-gnu/libGLESv2.so` and the same for `libEGL.so` — but PREFER installing the proper `-dev` package over hand-symlinking. (4) Pick the GLES lib list for the CMake `R36S_DARKOS` branch based on what the device actually has, not on assumption. (5) Test EGL init in a tiny standalone program before wiring it into EKA2L1.
- **Phase**: P2 (Display/GLES).

### D2. Audio device mismatch (wrong ALSA device / driver set to pulseaudio / muted)
- **Warning signs**: Game boots, video works, but no sound. OR `alsamixer` shows channels muted (`MM`). OR RetroArch-style config points the audio driver at `pulseaudio`/`null`. Lumerk Tech documents that on R36S the audio driver MUST read `alsa`, not `null` or `pulseaudio`. EKA2L1 uses `cubeb` (`STACK.md`); cubeb will pick the ALSA backend but needs the right default device.
- **Prevention**: (1) Verify ALSA works before EKA2L1: `speaker-test -t sine -l 1` or `aplay /usr/share/sounds/alsa/Front_Center.wav`. (2) Run `alsamixer`, unmute (`m`) any `MM` channels, set Master/Speaker above 50, then `sudo alsactl store`. (3) Identify the card: `aplay -l` — note `card 0` device name. If cubeb/EKA2L1 has a config option, point it at `default` or `hw:0,0`/`plughw:0,0` (prefer `plughw` for sample-rate conversion). (4) Make sure no PulseAudio daemon is grabbing the device: `pactl info` should either work cleanly or PulseAudio shouldn't be running. (5) Use dArkOS's "Audio Reset" tool (Settings → Tools → Audio Reset) if the mixer state is corrupted. (6) Confirm the user account has permission to access `/dev/snd/*` (group `audio`).
- **Phase**: P4 (Audio).

### D3. EmulationStation config mistakes (es_systems.cfg syntax, emulator not detected)
- **Warning signs**: After installing the binary, the N-Gage system doesn't appear in the dArkOS menu; OR EmulationStation fails to start with an XML parse error; OR the system appears but launching a game does nothing / drops back to ES. Common causes: malformed `<system>` XML, wrong `<extension>` list, wrong `<command>` path, or the `.pak`/launcher not being executable / not on `PATH`. Also: on dual-SD setups the ACTIVE `es_systems.cfg` may live under `/usr/local/bin` rather than `/etc/emulationstation/` — editing the wrong file silently does nothing (reported on r/R36S, r/SBCGaming).
- **Prevention**: (1) ALWAYS back up first: `sudo cp /etc/emulationstation/es_systems.cfg /etc/emulationstation/es_systems.cfg.bak`. (2) On dual-SD dArkOS, find the real config: `sudo find / -name es_systems.cfg 2>/dev/null` and check which one ES actually reads (the `/usr/local/bin` one often wins). (3) Add a `<system>` block mirroring an existing working one (e.g. copy the `gba` block and change `name`, `path`, `extension`, `command`). (4) Validate XML before restarting ES: `xmllint --noout es_systems.cfg`. (5) Make the launch command absolute and test it manually from SSH first: `/roms/.../eka2l1/native 4 "/roms/ngage/Game.sis"` must work before ES calls it. (6) Restart EmulationStation (`sudo systemctl restart emulationstation`) to pick up changes. (7) For the pak/module form, follow the ArkOS wiki "Emulators and Ports" structure.
- **Phase**: P5 (dArkOS Integration).

### D4. Filesystem layout assumptions (/storage vs /roms, EKA2L1 working dir)
- **Warning signs**: Emulator launches but can't find `config.yml`, `devices.yml`, `data/roms/`, the `MiSans-Normal.ttf` font, or save states — because it expects them in CWD. EKA2L1 loads everything relative to the executable's working dir (`STACK.md` config section: `config.yml`, `devices.yml`, `bindings/`, `keymap.cfg`, `size.cfg`, `data/drives/...`). dArkOS convention is `/roms/<system>/` for games but EKA2L1 needs its whole data tree alongside `native`.
- **Prevention**: (1) Decide on ONE install location and make ES `cd` into it before launching (the `<command>` can be a wrapper script: `cd /roms/Emu/NOKIA && ./native ...`). (2) Ship `config.yml`, `devices.yml`, `keymap.cfg`, `size.cfg` (set to `640 480`) and the `data/` tree in the install package. (3) Document where saves land (`data/drives/e/...`) so users can back them up. (4) Test that `./menu` and `./native` find their assets when launched from ES, not just from SSH.
- **Phase**: P5 / P6.

### D5. dArkOS update breaks binary compatibility (libstdc++.so / libc / Mali blob bump)
- **Warning signs**: Binary built on dArkOS version X crashes on dArkOS version Y with `GLIBC_2.xx not found`, `libstdc++.so.6: version not found`, or segfault in Mali/EGL init. dArkOSRE ships frequent community updates.
- **Prevention**: (1) Pin and DOCUMENT the dArkOS build version in the release notes (e.g. "Built on dArkOSRE 2026-xx-xx, g++-12, libmali ..."). (2) Prefer static linking of bundled deps (EKA2L1 already statically links most vendored libs) — only glibc/libstdc++/SDL2/Mali remain dynamic. (3) Do NOT over-pin glibc to an old version; build on a reasonably current dArkOS so the binary runs on both old and new images (building against too-old libc and running on new is safe; the reverse is not). (4) Provide a fallback "build it yourself" doc for users on mismatched dArkOS versions.
- **Phase**: P6 (Release).

---

## R36S Handheld Pitfalls

### R1. Screen orientation wrong (game sideways / upside-down)
- **Warning signs**: Game renders rotated 90°/180° in the 640×480 panel; or the SDL2 window is landscape while the physical panel is mounted portrait (the R36S panel is physically a portrait module driven as landscape, but TATE/vertical handling is a known r/R36S and r/SBCGaming pain point). `size.cfg` defaults to `640 480` per the repo — if the panel reports the other orientation, content flips.
- **Prevention**: (1) Check what the DRM/EGL backend reports as native resolution BEFORE writing the R36S main: query `eglQuerySurface(EGL_WIDTH/HEIGHT)` or the DRM connector mode. (2) Set `size.cfg` to match native (`640 480` if landscape, `480 640` if portrait). (3) If the panel is physically portrait but driven landscape by the blob, you may need to rotate the GLES projection matrix in `main_r36s.cpp` (the existing code uses `glm::mat4 projection_matrix` in the OGL driver — a 90° rotation can be applied there). (4) Test with a known square-ish N-Gage game first (e.g. Snake) so distortion is obvious. (5) Do NOT try to fix this by physically rotating the framebuffer at the DRM level unless you understand the dArkOS display stack — do it in-app to avoid breaking other emulators.
- **Phase**: P2.

### R2. Input mapping wrong — D-pad/ABXY/axes swapped (R36S positional layout differs)
- **Warning signs**: D-pad moves wrong direction; A/B or X/Y swapped vs expectation; analog stick axes transposed; triggers don't register. The R36S SDL2 layout (from dov/r36s-programming, verified) is: **Buttons** — B=0, A=1, X=2, Y=3, L1=4, R1=5, L2=6, R2=7, Dpad-Up=8, Dpad-Down=9, Dpad-Left=10, Dpad-Right=11, Select=12, Start=13, Fn=16. **Axes** — Left stick X=0/Y=1, Right stick X=2/Y=3. CRITICAL: the existing code does NOT use `SDL_GameControllerAddMapping` (verified by grep) — it consumes raw `SDL_JoyButtonEvent`/`SDL_Joystick` indices via `joy2emu(button)`, so SDL2's controller DB will NOT normalize R36S quirks. Every mapping must be set explicitly.
- **Prevention**: (1) Hardcode the R36S button indices above (or load from `keymap.cfg`) in `main_r36s.cpp` — do NOT assume the Miyoo Flip or Trimui Brick indices carry over. (2) Add a calibration/test mode that prints `e.jbutton.button` and `e.jaxis.axis` for each physical press so the user can verify on their specific hardware (clone variants differ!). (3) Set an analog deadzone (~0.15-0.25) on axes 0-3 to avoid stick drift — the existing code's lack of deadzone handling is a likely pain point. (4) See R3 for the right-stick axis-swap bug.
- **Phase**: P3 (Input).

### R3. R36S right-joystick axis-swap bug (known dArkOS/ArkOS 2.0 defect)
- **Warning signs**: Right analog stick moves the cursor in the wrong direction (push right → moves up, etc.). teamxnl documents a specific "Right joystick swapped axis X with Y" defect on R36S units shipped with ArkOS 2.0. Because EKA2L1 reads axes positionally (R2), this will not self-correct.
- **Prevention**: (1) Detect/compensate in `main_r36s.cpp`: if the right-stick behavior is wrong, swap the axis indices (read axis 3 as X, axis 2 as Y) behind a config flag (`config.yml` or `keymap.cfg`) so users with fixed units aren't affected. (2) Document the swap as a known issue and provide a toggle. (3) Test BOTH sticks on the physical device early — don't discover this during game validation (P6).
- **Phase**: P3.

### R4. Force-quit when an unmapped button is pressed (MUST NOT replicate main_mflip.cpp:1154)
- **Warning signs**: During gameplay, pressing any button not in the handled set (e.g. Fn, touchpad, an extra paddle, or a trigger the switch doesn't cover) immediately kills the running Symbian game and returns to menu. `CONCERNS.md` and direct read of `main_mflip.cpp:1148-1158` confirm the cause: the `default:` case in the controller-button switch sets `capturing = false` and calls `sendKey(-1, ...)`. The comment literally says `//未识别的键也退出` ("unrecognized keys also quit"). This is destructive on R36S because the Fn button (index 16) and other hardware buttons will trigger it constantly.
- **Prevention**: (1) When creating `main_r36s.cpp` from `main_trimuiBrick.cpp`, the `default:` case in the button switch MUST just `break;` (do nothing) — NOT call `sendKey(-1)` and NOT set `capturing = false`. (2) Only the Guide/Menu button should exit (and even then, prefer Select+Start combo to avoid accidental exits). (3) Add a code comment in `main_r36s.cpp` explicitly noting "do NOT replicate main_mflip.cpp default-case force-quit bug". (4) Manually test by mashing every button including Fn during gameplay — the emulator must stay running. (5) This is the single highest-impact behavioral pitfall for this port.
- **Phase**: P3 — and re-verify in P6.

### R5. Performance: RK3326 too slow for some N-Gage games; thermal/battery
- **Warning signs**: Frame rates of 10-25 FPS in heavier titles (e.g. System Rush, Asphalt); audio crackle/stutter; device gets hot; battery drains fast. RK3326 is a low-end quad-A53 @ 1.5 GHz. dynarmic runs (it supports AArch64 hosts — confirmed), but raw MHz limits per-frame CPU budget. The upstream DSA busy-wait (`CONCERNS.md`: `window.cpp:1986`) burns extra CPU and hurts battery.
- **Prevention**: (1) Set realistic expectations in release notes — "5 bootable games" is the bar, NOT "60 FPS everywhere". (2) Avoid scope creep into performance optimization (PROJECT.md explicitly defers this). (3) If a game is unplayable, pick a lighter one for the validation set (Snake, Mile High Pinball tend to be lighter than full-3D titles). (4) Ensure the device is in "performance" CPU governor during play if dArkOS exposes it (`echo performance | sudo tee /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor`). (5) Do NOT try to fix the upstream DSA busy-wait in this port — out of scope.
- **Phase**: P6 (Game Validation) — expectation management.

### R6. Save-state corruption from improper shutdown / power loss
- **Warning signs**: Save states fail to load after a crash or forced power-off; or the emulator hangs on resume. The existing `init_gbm`/cleanup path leaks DRM/GBM handles on non-rendering invocations (`CONCERNS.md`) and `cleanup()` dereferences globals that may be NULL — a forced quit mid-save can leave a half-written state file. Handheld users power off without clean shutdown frequently.
- **Prevention**: (1) Write save states atomically: write to `state.sav.tmp`, `fsync`, then `rename` over `state.sav` — if the existing `state.cpp` doesn't do this, note it but do NOT refactor in this port (scope). (2) At minimum, document "use Select+Start to exit, do not hold power" in the user guide. (3) Trap `SIGINT`/`SIGTERM` in `main_r36s.cpp` to flush state before exit. (4) Keep a backup of the previous save on each new save if cheap.
- **Phase**: P4 / P6.

---

## General C++ aarch64 Pitfalls

### G1. Endianness/alignment assumptions (mostly safe on aarch64, but watch packed structs)
- **Warning signs**: Subtle data corruption in loaded ROM/SIS images, wrong magic numbers, misaligned-access crashes (`SIGBUS` on `arm64` is stricter than x86). aarch64 is little-endian like x86-64, so byte-order is fine; the risk is unaligned access (x86 tolerates it silently, aarch64 `SIGBUS`es unless `SCTLR_EL1.A` is clear) and struct-packing differences.
- **Prevention**: (1) This is mostly inherited upstream code that already runs on the Trimui Brick (RK3326 aarch64) — so the heavy lifting is done. The risk is in any NEW R36S-specific code. (2) In new code, use `memcpy` for type-punning (not `*(uint32_t*)ptr`), and use `alignas`/`#pragma pack` deliberately. (3) If you see `SIGBUS` in a loader, suspect alignment. (4) Compile new files with `-fsanitize=address,undefined` during P3/P4 dev to catch UB early (NOT for the release build — too slow).
- **Phase**: P2-P4 dev cycles.

### G2. SDL2 gamecontroller mapping DB is vendored but NOT wired in
- **Warning signs**: Same as R2 — inconsistent button IDs across R36S clone variants; mappings work on one unit but not another. `STACK.md` lists `SDL_GameControllerDB` as a vendored submodule, BUT grep of `src/emu/sdl2emu/` shows NO call to `SDL_GameControllerAddMapping` or `SDL_GameControllerOpen` — the code uses the raw `SDL_Joystick` API and positional button indices. So the vendored DB is dead weight for this frontend.
- **Prevention**: (1) Treat the R36S as a RAW joystick — hardcode indices as in R2. (2) Optionally, in `main_r36s.cpp`, add an R36S-specific `SDL_GameControllerAddMapping` call with a GUID + mapping string if you want SDL2 normalization — but only do this if you also switch to `SDL_GameController*` API (bigger change). For the first port, raw-joystick + hardcoded indices is simpler and matches the existing pattern. (3) Print the joystick GUID on startup (`SDL_JoystickGetGUID`) so users with clone variants can report it.
- **Phase**: P3.

### G3. Thread priority / scheduling (real-time audio thread starvation)
- **Warning signs**: Audio pops/stutter under load even though CPU isn't pinned; video smooth but audio choppy. The emu runs several threads (CPU, render, audio via cubeb, services). On a 4-core A53, contention is real; Linux default scheduling may not favor the audio thread.
- **Prevention**: (1) First check the ALSA path (D2) and CPU governor (R5) — most "scheduling" issues are actually buffer-size or governor issues. (2) If still stuttering, try a larger cubeb/ALSA buffer (latency 64-128 ms per Lumerk). (3) Avoid `SCHED_FIFO` unless you understand it — it can lock up the device. (4) The upstream DSA busy-wait (R5) is a bigger CPU hog than thread scheduling; don't chase scheduling until DSA is ruled out.
- **Phase**: P4 / P6.

### G4. Permissions (/dev/input, /dev/dri, /dev/snd, ROM/save dirs)
- **Warning signs**: Emulator runs as root via SSH but fails when launched from EmulationStation as the `ark` user — "permission denied" on `/dev/input/event*`, `/dev/dri/card0`, `/dev/snd/*`, or can't write to `/roms/...`. dArkOS runs ES as user `ark` (default password `ark`), not root. The hardcoded `/dev/dri/card0` in `main_mflip.cpp` (`CONCERNS.md`) is a clue that this code assumes ready access to DRM nodes.
- **Prevention**: (1) Run EKA2L1 from ES exactly as the end user will (as `ark`), not just as root via SSH. (2) Verify `ark` is in groups `input`, `video`, `audio`, `render`: `groups ark`. Add if missing: `sudo usermod -aG input,video,audio,render ark`. (3) Ensure install dirs under `/roms/` are owned/writable by `ark`, not root. (4) In `main_r36s.cpp`, do NOT hardcode `/dev/dri/card0` — enumerate or read from config (the `CONCERNS.md` fix for the mflip bug). (5) If a udev rule is needed for input events, ship it in the install package.
- **Phase**: P3 / P5.

---

## Community Distribution Pitfalls

### C1. Wrong audience expectations ("install and play" vs BIOS/ROM setup)
- **Warning signs**: Negative feedback "doesn't work" / "black screen" when the real issue is missing firmware. dArkOS users expect ArkOS-style one-tap play. EKA2L1 REQUIRES a Symbian firmware ROM + RPKG (NOT included, for legal reasons) plus device `data/` — this is a multi-step setup that will confuse users expecting RetroArch-style auto-config.
- **Prevention**: (1) Write a clear "First-time setup" section in the release README: where to put the firmware ROM, where to put games, how to run `./native 0 <ROM> <RPKG>` to install firmware, how to run `./native 5` to scan. (2) Make `./menu` detect missing firmware and show a friendly message instead of a blank list. (3) Set the Definition of Done (PROJECT.md: 5 bootable games) as the marketing claim — don't promise the full N-Gage library. (4) Provide a known-good game list that the user has actually tested.
- **Phase**: P6 (Release docs).

### C2. Missing N-Gage ROM/BIOS setup documentation
- **Warning signs**: Same as C1, specifically around firmware. EKA2L1's `devices.yml` is regenerated by `./native 5` and the firmware index changes as devices are added/removed (`CONCERNS.md` flags `conf->device` can go out of bounds). New users will not know what a `.RPKG` is.
- **Prevention**: (1) Ship a step-by-step firmware install guide with screenshots. (2) Document the `./native` subcommand codes (0=install firmware, 1=install game, 2=?, 3=scan, 4=launch by .st, 5=rescan devices) — these are not in the README and a new user cannot discover them. (3) Warn that the firmware index may change and how to re-pick the device in `config.yml`. (4) Provide a checksum/format hint so users don't feed in junk files.
- **Phase**: P6.

### C3. License/legal issues (firmware, ROMs, the package itself)
- **Warning signs**: Takedown requests, or users asking you to ship firmware in the pak. EKA2L1 itself is GPL-ish (free to redistribute), but Nokia/Symbian firmware and N-Gage game ROMs are copyrighted — you CANNOT bundle them.
- **Prevention**: (1) Ship ONLY the binary + assets you have rights to. (2) README must state firmware/ROMs are the user's responsibility. (3) Do not link to piracy sites in docs. (4) Respect EKA2L1's upstream license (attribute the upstream project and the fork). (5) If the dArkOS pak is redistributed, check the ArkOS/dArkOS packaging conventions for attribution.
- **Phase**: P6.

### C4. Version pinning and "which dArkOS?" confusion (multiple forks)
- **Warning signs**: "Works on my R36S but not my friend's" — because they run different dArkOS forks (dArkOS, dArkOSRE, southoz/dArkOSRE-R36, AeolusUX/ArkOS-R3XS, plus clones). Each has slightly different lib versions, Mali blob, and filesystem layout. PROJECT.md scopes this port to "dArkOS on R36S" only, but users will still try it on ArkOS/ROCKNIX.
- **Prevention**: (1) In the release notes, state EXACTLY which dArkOS build you tested on (image name/date). (2) Explicitly say "not tested on ArkOS/ROCKNIX — may work, unsupported". (3) Provide the "build it yourself" path for users on other forks (P1 steps). (4) Track the dArkOSRE release you built against and re-test when it updates (D5).
- **Phase**: P6.

---

## Top 5 Critical Pitfalls (sorted by impact)

These are the five most likely to BLOCK the port or destroy the user experience for a NEW porter building NATIVELY. Addressed first, they prevent 80% of the pain.

1. **B4 — C++20 unsupported by the device's g++ (GCC 9/10/11 vs required >= 12).**
   *Why first:* A new user will run `cmake` and get a wall of C++20 errors with no clue why. Wasted hours. **Fix: `g++ --version` and install g++-12/clang-14 BEFORE anything else.** Phase P1.

2. **R4 — Force-quit when an unmapped button is pressed (replicating `main_mflip.cpp:1154`).**
   *Why #2:* It will make the emulator unplayable on R36S (Fn button, triggers, etc. constantly kill the game) and it's a SILENT behavioral bug — the build "works" but the UX is broken. Must explicitly NOT replicate the `default:` force-quit in `main_r36s.cpp`. Phase P3, re-verify P6.

3. **B1/B3 — OOM kill / build-killed-midway on a 1 GB RAM device with slow SD I/O.**
   *Why #3:* The build itself is the single longest, most fragile step for a native porter (30-60+ min, dies easily). Without swap + `make -j2` + `tmux`, the user will be stuck in a loop of half-builds. Phase P1.

4. **D1/R1 — Wrong GLES library path/variant and screen-orientation mismatch.**
   *Why #4:* These produce "binary built but black screen / crash" — a hard blocker that's hard to debug without EGL experience. Must inspect the device's actual libmali variant AND native panel orientation before finalizing the CMake branch and `size.cfg`. Phase P2.

5. **B5/B6 — Missing `build-essential`/`stdint.h` and unbuilt FFmpeg.**
   *Why #5:* These are the two "environment isn't a dev environment" blockers that hit immediately. A new user won't know dArkOS isn't pre-equipped for compilation or that FFmpeg is a manual pre-step. **Fix: install dev deps and run the FFmpeg aarch64 build script BEFORE `cmake`.** Phase P1.

---

*Sources: dov/r36s-programming (SDL2 button/axis map), christianhaitian/arkos#455 (stdint.h native-compile failure), teamxnl.com (R36S right-stick axis swap), lumerk.com (R36S ALSA audio config), tsukumijima/libmali-rockchip (Mali-G31 variants), linux-sunxi.org/Mali_binary_driver (libmali symlink pattern), lioncash/dynarmic (AArch64 host support), Debian Wiki ReduceBuildMemoryOverhead (swap/-j guidance), plus `PROJECT.md`, `codebase/CONCERNS.md`, `codebase/STACK.md`, and direct inspection of `src/emu/sdl2emu/src/main_mflip.cpp:1140-1170` and `src/emu/sdl2emu/CMakeLists.txt`.*
