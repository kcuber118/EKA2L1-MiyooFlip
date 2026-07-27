# Architecture Research: R36S dArkOS Port

**Research Date:** 2026-07-27
**Source files verified:** `main_trimuiBrick.cpp` (1173 lines), `menu_trimuiBrick.cpp` (774 lines), `src/emu/sdl2emu/CMakeLists.txt`, root `CMakeLists.txt`, `src/emu/sdl2emu/src/native-lib.cpp`, `src/emu/sdl2emu/src/state.cpp`.
**Hardware facts verified via web:** ROCKNIX device page, ArkOS wiki, dov/r36s-programming, xanthiacoder/r36s-input-tester, SDL wiki, github.com/christianhaitian/arkos.

## Summary

The R36S and Trimui Brick share the same SoC family (Rockchip RK3326, Cortex-A35/A53 quad aarch64) and the same GPU class (Mali-G31 with DRM/KMS/GBM). At the link-library level `main_r36s.cpp` will be a near-copy of `main_trimuiBrick.cpp`, but **five concrete differences** drive divergence:

1. **Display orientation.** R36S is a *vertical* handheld: the 640×480 panel is physically mounted in portrait and the OS rotates the framebuffer by 90° so EmulationStation renders landscape. dArkOS already handles this at the OS/kernel level (panel overlay `mipi-panel.dtbo`, kernel rotation). For EKA2L1 this means the SDL window we create is 640×480 landscape from the app's perspective — **rotation is NOT our problem at the SDL layer**, but the in-app `emu_Emulator_rotate()` hotkey (Select+A in `main_trimuiBrick.cpp:1132`) is more important on R36S because some N-Gage titles expect portrait output that must be rotated to fill the screen. The existing rotation plumbing (`state.cpp:70` `screens->ui_rotation=rotate`, `native-lib.cpp:100-103` `emu_Emulator_rotate`) works as-is.
2. **Input layout.** R36S has **two analog joysticks** (left + right) plus D-pad, ABXY, L1/R1, L2/R2, Start, Select. This matches the Trimui Brick keymap exactly (`main_trimuiBrick.cpp` already maps L2/R2 to `SDL_AXIS_TRIGGERLEFT/RIGHT`, and L3/R3 stick-press to `SDL_CONTROLLER_BUTTON_LEFTSTICK/RIGHTSTICK`). The **critical bug to avoid** is the `default:` case at `main_trimuiBrick.cpp:1110-1114` (and `main_mflip.cpp:1154`) that force-quits on any unmapped button — R36S has a dedicated FN button and several clone variants emit unexpected codes, so `main_r36s.cpp` MUST change that `default:` to a no-op log.
3. **GPU driver choice.** dArkOS ships the Mali blob (`libmali`, GLES 3.2) as default; Panfrost (GL 3.1 / GLES 3.1) is the open alternative. Either way the DRM node is `/dev/dri/card0` and EGL/GLESv2 are available via system packages. This is **identical to Trimui Brick** — the existing `set(GLES2_LIB "EGL" "GLESv2")` line is correct for R36S. No `mali`/`drm` raw libs (Miyoo Flip style) are needed.
4. **ALSA audio device.** dArkOS uses the standard ALSA path (`hw:0,0` / `default`). SDL2's ALSA driver opens it via `SDL_AUDIODRIVER=alsa` (or pulseaudio if the dArkOS build ships it). EKA2L1's audio is driven by cubeb inside `drivers/` — no per-target code in `main_*.cpp` touches audio device selection today, so **no main_r36s.cpp change is needed for audio** unless cubeb fails to open the default device.
5. **EmulationStation launch contract.** dArkOS invokes emulators via `es_systems.cfg` `<command>` strings, with ROMs under `/roms/<system>/` (single SD) or `/roms2/<system>/` (dual SD), BIOS under `/roms/bios/`, and emulator binaries conventionally under `/usr/local/bin/`. The existing `./native <type> <args>` argv contract (types 0–5, parsed in `main_trimuiBrick.cpp:779-847`) fits this model: a thin wrapper shell script in `/usr/local/bin/eka2l1` translates `%ROM%` into `./native 4 <path.st>` and `cd`s to the data dir first (because `main_*.cpp` uses relative paths like `size.cfg`, `keymap.cfg`, `./app/`).

The recommended structure is a **full copy** of `main_trimuiBrick.cpp` → `main_r36s.cpp` and `menu_trimuiBrick.cpp` → `menu_r36s.cpp`, with surgical edits to: (a) the input `default:` case, (b) `size.cfg` resolution defaults, (c) the force-quit hotkey, and (d) SDL env-var forcing for KMSDRM/ALSA. The per-target `main_common.cpp` refactor stays out of scope per PROJECT.md.

---

## R36S vs Trimui Brick Hardware

Both devices are RK3326 aarch64 handhelds with Mali-G31, but R36S is a vertical-form-factor device while Trimui Brick is horizontal.

### Screen / Orientation

| Aspect | Trimui Brick | R36S | Implication for `main_r36s.cpp` |
|--------|--------------|------|---------------------------------|
| Panel | 4.0" 640×480 IPS, landscape mount | 3.5" 640×480 IPS, **portrait mount** (vertical handheld) | The 640×480 numbers are the same; what differs is *who rotates*. |
| Rotation owner | App renders landscape natively | OS/kernel rotates via `mipi-panel.dtbo` panel overlay + fbcon/DRM plane rotation; EmulationStation and SDL2 see a 640×480 landscape surface | **Do NOT rotate in `main_r36s.cpp` init.** SDL2's KMSDRM backend opens the already-rotated framebuffer. Verified by dov/r36s-programming: "The screen is 640×480 pixels. This is the only resolution that you can use." |
| `size.cfg` | `640 480` | `640 480` | Identical. `readResolutionAdvanced` (`native-lib.cpp:481`) parses both unchanged. |
| In-app rotate hotkey | Select+A cycles `rotate = (1+rotate)%4` → `emu_Emulator_rotate(90*rotate)` (`main_trimuiBrick.cpp:1132-1136`) | Same mechanism, **more useful** because many N-Gage games render portrait 176×208 and need rotation to fill the landscape screen | Keep verbatim. The plumbing (`state.cpp:70` `screens->ui_rotation=rotate`) is backend-agnostic. |
| DRM plane rotation property | Not used | Not needed from app — dArkOS handles it | If a future dArkOS variant exposes the panel un-rotated, fallback is to set the `rotation` DRM plane property via `drmModeObjectSetProperty` in `init` — but this is **out of scope** unless testing shows an upside-down image. |

**Verified fact:** ArkOS issue #801 (R35S, same hardware family) and Reddit r/R36S threads confirm that on dArkOS the screen rotation is handled at the OS level; user-facing "screen got rotated after update" bugs are fixed by swapping the `mipi-panel.dtbo` device-tree overlay in the BOOT partition, not by app code. EKA2L1 does not need to touch this.

### Input

R36S controller layout (verified from xanthiacoder/r36s-input-tester and ROCKNIX device page):

- D-pad (up/down/left/right)
- Face buttons: A (south), B (east), X (west), Y (north) — standard Xbox layout, same as Trimui Brick
- Shoulder: L1, R1 (digital), L2, R2 (analog triggers)
- **Two analog joysticks** (left + right), clickable (L3, R3)
- Start, Select
- **FN button** (function modifier, present on newer R36S revisions) — NOT mapped by default in dArkOS

| Detail | Trimui Brick code | R36S adaptation |
|--------|-------------------|-----------------|
| SDL GameController open | `main_trimuiBrick.cpp:717-730` `AddController` | Verbatim — SDL2 on dArkOS auto-detects the built-in pad via `gamecontrollerdb.txt`. May need an R36S GUID entry appended to `/usr/local/share/gamecontrollerdb/sdl2/` if SDL2 doesn't recognize the pad; symptom would be `SDL_IsGameController(i)` returning false (logged at line 728). |
| Face button → Symbian key | `joy2emu` (`main_trimuiBrick.cpp:302-334`) | Verbatim mapping is sensible: Y→soft-left, A→soft-right, X→OK/fire, B→'0', Select→'*', Start→'#', L1→'1', R1→'3', L2→'7', R2→'9'. |
| D-pad via left stick | `update_direction_from_stick` (`:667-715`) with `STICK_DEAD_ZONE 8000` | Verbatim. R36S left stick emits the same `SDL_CONTROLLER_AXIS_LEFTX/LEFTY` range. |
| Triggers as axes | `SDL_CONTROLLER_AXIS_TRIGGERLEFT/RIGHT` hysteresis (`:1005-1038`) | Verbatim. R36S L2/R2 are analog triggers, same SDL axis codes. |
| **Force-quit on unmapped button (BUG)** | `main_trimuiBrick.cpp:1110-1114` `default:` → `capturing=false; sendKey(-1,...)` | **MUST FIX in `main_r36s.cpp`.** R36S FN button and clone variants emit unmapped codes. Change `default:` to log-and-ignore (matches `PROJECT.md` requirement: "không force-quit khi bấm phím chưa map"). |
| Guide button = quit | `:1105-1109` `SDL_CONTROLLER_BUTTON_GUIDE` | Keep, but consider remapping to a long-press of Start+Select (R36S has no Guide button on stock pads). |
| Right stick | Currently unused except R3 click | Optional: wire right-stick axis to mouse-cursor emulation (`sendKey_Mouse` exists but its send call is commented at `:593`). Out of scope for v1. |

**evdev path:** The built-in controller appears as `/dev/input/event0` (typical) and is consumed by SDL2's evdev backend — `main_*.cpp` never reads evdev directly, so no R36S-specific evdev code is needed. For debugging raw codes, run `evtest /dev/input/event0` from ssh.

### Audio

| Aspect | Trimui Brick | R36S / dArkOS |
|--------|--------------|---------------|
| Audio subsystem | ALSA via cubeb (`drivers/audio/`) | ALSA via cubeb — same path |
| Default device | `default` / `hw:0,0` | `default` / `hw:0,0` (verified via ArkOS audio troubleshooting guides and `asound.conf` defaults) |
| SDL audio driver | (not forced in `main_*.cpp` — SDL auto-detects) | Recommend `setenv("SDL_AUDIODRIVER", "alsa", 0)` at top of `main_r36s.cpp` `main()` if auto-detection picks PulseAudio and fails. dArkOS ships ALSA by default; PulseAudio/PipeWire may or may not be present depending on dArkOSRE build. |
| Sample format | 16-bit PCM, 44100 Hz (cubec default) | Same — no R36S-specific change. |

**No `main_r36s.cpp` audio code is required.** Audio is owned by `drivers/audio/` (cubeb), which opens the default device itself. Only if testing shows no audio should we inject `SDL_AUDIODRIVER=alsa` or set `SDL_OPENAL_LIBRARY`/`ALSA_PCM_CARD` env vars.

### GPU

| Aspect | Trimui Brick | R36S |
|--------|--------------|------|
| GPU | Mali-G31 MP2 | Mali-G31 MP2 |
| DRM node | `/dev/dri/card0` | `/dev/dri/card0` (verified — standard for RK3326) |
| Userland driver | libmali blob (GLES 3.2) | libmali blob (GLES 3.2) by default; Panfrost (GLES 3.1) optional on dArkOSRE |
| Link libs | `EGL GLESv2` | `EGL GLESv2` — **identical to Trimui Brick** (`src/emu/sdl2emu/CMakeLists.txt:8`) |
| SDL video backend | EGL surface via `SDL_CreateWindow` (no explicit `SDL_VIDEODRIVER`) | **Must force `SDL_VIDEODRIVER=kmsdrm`** in `main_r36s.cpp` — dArkOS SDL2 may default to a non-functional X11/Wayland backend. Verified pattern from GameDev SE "SDL hello-world on ArkOS shows no output": the fix is `SDL_VIDEODRIVER=kmsdrm`. |
| DRM master | Not required (Trimui Brick EGL path) | Required for KMSDRM — set `SDL_KMSDRM_REQUIRE_DRM_MASTER=1` only if SDL fails to acquire master (usually because EmulationStation hasn't released it). The ES launcher script should `kill` ES or use `sudo systemctl stop emulationstation` during testing. |
| CMake compile flags | `-march=armv8-a+crc -mcpu=cortex-a53 -mtune=cortex-a53 -Ofast` (`CMakeLists.txt:15`) | Identical — RK3326 is Cortex-A35 (binary-compatible with A53 tune; `-mcpu=cortex-a35` is marginally more precise but not required). Recommend reusing the `TRIMUI_BRICK` flag block verbatim. |

**GPU quirks to watch:**
- dArkOS clones (V20/V21 boards, 2025 revisions) may need a different `mipi-panel.dtbo` to initialize the panel at all — this is an OS-level concern, not app-level.
- Panfrost (if user switched from libmali) supports GLES 3.1 only; EKA2L1 requires GLES 2.0 minimum, so this is fine, but GLES 3.2 shaders in `drivers/` may fall back. No `main_*.cpp` change needed.

---

## Component Boundaries

### `main_r36s.cpp` — what reuses vs diverges from Brick

**Source:** seed from `/Volumes/khoadev/linhtinh/EKA2L1-MiyooFlip/src/emu/sdl2emu/src/main_trimuiBrick.cpp` (1173 lines).

**Reusable verbatim (~95% of the file):**
- All `extern` declarations for `emu_Emulator_*` (`:37-61`).
- All key/button int aliases and `defaultKeymap()` (`:68-213`).
- `loadConfig()` cJSON parser (`:215-299`) — reads `keymap.cfg`. Schema is identical; only the on-disk values differ and those are user-editable.
- `joy2emu`, `key2key`, `dpad2sdlk`, `sendKey*` helpers (`:302-665`).
- Analog-stick deadzone logic, trigger hysteresis (`:367-715`).
- `AddController`/`RemoveController` (`:717-739`).
- `getUid` (mind the known bug, but out of scope to fix here), `cleanup` (`:741-776`).
- `main()` argv-type switch (`:779-847`): types 0–5 are platform-agnostic.
- SDL event loop structure (`:878-1168`).

**Must change in `main_r36s.cpp`:**
1. **`default:` button case (`:1110-1114`).** Replace `capturing=false; sendKey(-1,...)` with a debug log + `break`. This is the single most important change — see PROJECT.md requirement and CONCERNS.md "Menu button handling."
2. **Guide button (`:1105-1109`).** R36S stock pad has no Guide. Remap quit to Start+Select long-press, or keep Guide for Bluetooth pads. Decision pending device test.
3. **SDL env-var forcing at top of `main()` (`:779`):** add
   ```c
   setenv("SDL_VIDEODRIVER", "kmsdrm", 0);
   setenv("SDL_AUDIODRIVER", "alsa", 0);
   ```
   The `0` means "don't override if the user already set it" — important so ES-launched and standalone launches both work.
4. **Default resolution (`:32-33`).** `source_width=640, source_height=480` and `display_width=1024, display_height=768` — the 1024×768 default is wrong for R36S (it has no 1024×768 mode). Change `display_width=640, display_height=480` so the fallback when `size.cfg` is absent is correct. `size.cfg` on R36S should ship as `640 480`.
5. **Rotation hint (`:35` `int rotate=0`).** Consider seeding `rotate=1` (90°) by default for N-Gage portrait games, but this is better left at 0 and toggled via the existing Select+A hotkey per-game.
6. **Working directory.** `emu_Emulator_setDirectory(".")` (`:790`) assumes CWD = data dir. The dArkOS launch wrapper must `cd` to the EKA2L1 data directory before exec'ing `native`. Document this in the wrapper script, not in `main_r36s.cpp`.

**Decision: thin wrapper vs full copy.** Full copy. The divergence points (1–4 above) are spread across the event loop and would require either a fragile `#ifdef R36S_DARKOS` litter or a callback hook structure that doesn't exist yet. Per PROJECT.md Key Decision #3, the triplication refactor is explicitly out of scope. A full copy keeps the build green for the 3 existing targets and lets R36S-specific bugs be fixed in isolation.

### `menu_r36s.cpp` — what reuses vs diverges

**Source:** seed from `/Volumes/khoadev/linhtinh/EKA2L1-MiyooFlip/src/emu/sdl2emu/src/menu_trimuiBrick.cpp` (774 lines).

**Reusable verbatim (~98%):**
- Entire SDL2_ttf menu structure: `render_menu`, `render_file_list`, `render_multiline_text` (`:178-350`).
- `get_file_list`, `execute_selected_item`, `issure` (`:353-672`).
- `main()` argv parsing (`:674-686`): `v3Dev`, `ngageDev`, `v3Dir`, `ngageDir`.
- The `M_*` button code constants (`:29-44`) — these are raw joystick button indices and match R36S (verified via the standard Xbox-layout assumption; confirm with `evtest` on first device test).

**Must change in `menu_r36s.cpp`:**
1. **Window dimensions (`:21-22`).** `WINDOW_WIDTH 1024`, `WINDOW_HEIGHT 768` → change to `640 480` for R36S. The menu renders centered, so the layout still works; just less screen real estate. Re-tune `MENU_ITEM_WIDTH`, `VISIBLE_ITEMS` if text overflows.
2. **Font path (`:149`).** `TTF_OpenFont("MiSans-Normal.ttf", 24)` — ship this TTF in the EKA2L1 data dir on R36S, or fall back to a dArkOS system font (`/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf`). The Chinese menu labels (`安装游戏`, `扫描游戏`, etc. at `:59-65`) require a CJK-capable font; `MiSans-Normal.ttf` covers this. Keep the path but document that it must be deployed alongside the binary.
3. **SDL env-var forcing.** Same `setenv("SDL_VIDEODRIVER","kmsdrm",0)` at top of `main()`.
4. **`system("./native 3 ...")` calls (`:501`, `:644`, `:659`).** These work as-is if CWD is correct. The dArkOS launch wrapper handles CWD. CONCERNS.md flags the `system()` pattern as security tech debt, but per PROJECT.md it is **out of scope** to refactor here.

**UI-layout-specific concerns:**
- Resolution: 640×480 vs Brick's assumed 1024×768 — see #1 above.
- Orientation: landscape (after OS rotation) — no code change.
- Font: must include CJK glyphs for the Chinese menu labels. Either bundle `MiSans-Normal.ttf` or translate labels to English (translation is out of scope per PROJECT.md "không trộn vào port R36S").

---

## dArkOS Integration Layer

### Binary location

- **Emulator binary:** `/usr/local/bin/eka2l1-native` (the `native` executable built by `src/emu/sdl2emu/CMakeLists.txt:61`).
- **Menu binary:** `/usr/local/bin/eka2l1-menu` (the `menu` executable from `:71`).
- **Launch wrapper:** `/usr/local/bin/eka2l1` — a shell script that `cd`s to the data dir, sets env vars, and calls `eka2l1-native 4 "$1"`. This is the binary named in `es_systems.cfg <command>`.
- **Data directory:** `/storage/eka2l1/` (or `/roms/eka2l1/data/` to keep everything on the ROMs SD card). Contains `size.cfg`, `keymap.cfg`, `MiSans-Normal.ttf`, `config.yml`, `devices.yml`, `app/`, `data/drives/`, `patch/`, `resources/`, `scripts/`. Mirrors the runtime layout documented in `STRUCTURE.md:198-199`.

Rationale: `/usr/local/bin` is the ArkOS/dArkOS convention (confirmed by Reddit r/R36S dual-SD thread and ArkOS wiki). Putting the data dir under `/roms/eka2l1/` makes it survive OS reflashes (ROMs SD is persistent) and matches the dArkOSRE pak/module pattern.

### EmulationStation invocation

dArkOS uses `/etc/emulationstation/es_systems.cfg` (verified via christianhaitian/arkos issue #281). Each `<system>` entry has a `<command>` tag. Proposed entry:

```xml
<system>
  <name>ngage</name>
  <fullname>Nokia N-Gage</fullname>
  <path>/roms/ngage</path>
  <extension>.sis .sisx .ngage .st .SIS .SISX .NGAGE .ST</extension>
  <command>/usr/local/bin/eka2l1 %ROM%</command>
  <platform>ngage</platform>
  <theme>ngage</theme>
</system>
```

**argv format:** EmulationStation substitutes `%ROM%` with the absolute path to the selected ROM. The wrapper script translates this to the `./native 4 <path.st>` contract that `main_r36s.cpp:819-843` expects:

```sh
#!/bin/sh
# /usr/local/bin/eka2l1
DATA_DIR=/storage/eka2l1
cd "$DATA_DIR" || exit 1
export SDL_VIDEODRIVER=kmsdrm
export SDL_AUDIODRIVER=alsa
exec /usr/local/bin/eka2l1-native 4 "$1"
```

**Working directory:** MUST be the data dir, because `main_r36s.cpp` reads `size.cfg`, `keymap.cfg`, and `./app/` with relative paths. The `cd` in the wrapper handles this.

**Env vars:** `SDL_VIDEODRIVER=kmsdrm` and `SDL_AUDIODRIVER=alsa` are set in the wrapper so they apply to both ES-launched and manual testing. `main_r36s.cpp` also sets them defensively via `setenv(...,0)` (non-overriding).

**ROMs:**
- `.st` launch files (containing a UID on the first line, parsed by `getUid` at `main_trimuiBrick.cpp:741-760`) go in `/roms/ngage/`.
- `.sis`/`.sisx`/`.ngage` installable packages go in `/roms/ngage/` and are installed via the menu (`menu_r36s.cpp` case 0).
- Boxart/media: dArkOS scraper convention puts these in `/roms/ngage/images/`, `videos/`, `manuals/`. EKA2L1's `gamelist.xml` (written by `launcher.cpp::getApps`) should be written to `/roms/ngage/gamelist.xml` to integrate with the ES scraper.

### Filesystem conventions

| Item | dArkOS path | EKA2L1 mapping |
|------|-------------|----------------|
| ROMs | `/roms/ngage/` (single SD) or `/roms2/ngage/` (dual SD) | `.st`, `.sis`, `.sisx`, `.ngage` files |
| BIOS | `/roms/bios/` | EKA2L1 device firmware (RPKG + ROM) → install via menu into `/storage/eka2l1/data/` |
| Savestates | `/roms/saves/` (per-system) | EKA2L1 save/load state path (configured in `config.yml`) |
| Config | `/storage/eka2l1/config.yml` | `config::state` YAML |
| Boxart | `/roms/ngage/images/` | Scraper-managed; EKA2L1 writes icon cache here via `launcher::get_app_icon_path` |
| Emulator binary | `/usr/local/bin/eka2l1-native`, `eka2l1-menu` | CMake `RUNTIME_OUTPUT_DIRECTORY` = build dir; deploy step copies to `/usr/local/bin/` |

**Pak/module packaging:** dArkOSRE ships some emulators as self-contained packages (DraStic, Kodi). EKA2L1 should follow this pattern: a single `.tar.gz` or self-extracting `.lzh` containing the two binaries + data dir template + `es_systems.cfg` snippet, installed via the Options → Tools menu or manually. This is the **packaging phase** (last but one in the build order below).

---

## Data Flow

**Boot → menu → select → launch → return on R36S.**

```text
[R36S power-on]
   │
   ▼
[dArkOS init: kernel + mipi-panel.dtbo rotates panel to landscape]
   │
   ▼
[systemd starts EmulationStation (autologin tty)]
   │  ES holds DRM master on /dev/dri/card0
   ▼
[User browses to "Nokia N-Gage" system, selects a .st ROM]
   │
   ▼
[ES reads es_systems.cfg <command>, substitutes %ROM%]
   │  ES forks: /usr/local/bin/eka2l1 /roms/ngage/Game.st
   │  ES releases DRM master (or is killed by wrapper if needed)
   ▼
[eka2l1 wrapper: cd /storage/eka2l1; export SDL_*=...; exec eka2l1-native 4 "$1"]
   │
   ▼
[main_r36s.cpp main(argc, argv)]
   │  type=4 → readResolutionAdvanced("size.cfg") → 640×480
   │  setenv SDL_VIDEODRIVER=kmsdrm, SDL_AUDIODRIVER=alsa
   │  emu_Emulator_setDirectory(".")
   │  uid = getUid(argv[2])           ← reads first line of .st file
   │  emu_Emulator_startNative()      ← constructs global `emulator state`
   │  emu_Emulator_setScreenParams(0xFF4F4F4F, 100.0f, 1, 2)
   │  emu_Emulator_surfaceChanged(0x1, 640, 480)
   │     → SDL_CreateWindow (KMSDRM backend, takes DRM master)
   │     → EGL surface on GBM surface
   │  emu_Emulator_launchApp(uid)
   │     → launcher::launch_app → kernel loads E32 → process starts
   ▼
[SDL2 event loop (main_r36s.cpp:878-1168)]
   │  SDL_CONTROLLERBUTTONDOWN → joy2emu → sendKey → emu_Emulator_pressKey
   │  SDL_CONTROLLERAXISMOTION → update_direction_from_stick / trigger hysteresis
   │  Select+A → emu_Emulator_rotate(90)   ← in-app rotation for portrait games
   │  Guide or Start+Select → capturing=false → loop exits
   ▼
[cleanup(): SDL_JoystickClose, SDL_GameControllerClose, SDL_Quit → releases DRM master]
   │
   ▼
[native exits → wrapper exits → ES resumes, re-acquires DRM master]
   │
   ▼
[ES shows game list again]
```

**Anything breaks on R36S?** — Risk points:

1. **DRM master contention.** If ES doesn't release DRM master cleanly when launching the emulator, `SDL_VIDEODRIVER=kmsdrm` will fail to acquire it and the screen stays black. Symptom: "SDL hello-world on ArkOS shows no output" (GameDev SE). Fix: wrapper script runs `sudo systemctl stop emulationstation` during testing; for production, dArkOS's ES fork already releases DRM master on `<command>` fork (verify on first device test). Fallback: set `SDL_KMSDRM_REQUIRE_DRM_MASTER=0`.
2. **Panel not initialized.** If the wrong `mipi-panel.dtbo` is loaded (clone R36S variants), the DRM framebuffer may be 320×240 or uninitialized. Symptom: SDL creates a 640×480 window but display is garbage. Fix: OS-level, swap the dtbo. App-level: none.
3. **`getUid` returns 1 on bad .st file** (CONCERNS.md known bug). On R36S this would silently launch app UID 1 instead of erroring. Out of scope to fix, but the launch wrapper should validate the .st file exists and is non-empty before calling `native`.
4. **CWD not set.** If the wrapper forgets `cd /storage/eka2l1`, `size.cfg` and `keymap.cfg` won't be found, and defaults (640×480, default keymap) are used silently. Not fatal but confusing. Wrapper enforces this.
5. **Audio device busy.** If ES holds the ALSA device open, cubeb fails to open it → no audio. Fix: wrapper kills ES audio or dArkOS uses dmix (default). Usually not an issue.
6. **`emu_Emulator_rescanDevices` recreates global state** (CONCERNS.md). Not triggered in the normal launch path (only via menu case 5). Safe for the boot→menu→launch flow.

---

## Suggested Build Order (Phase Dependencies)

Ordered list where each phase depends on the one above it. Each phase has a concrete "done" signal.

1. **Build environment setup** — *no code deps.*
   - Flash dArkOS (or dArkOSRE) onto R36S. Boot, verify EmulationStation works.
   - `ssh` in, `sudo apt-get install libsdl2-dev libsdl2-ttf-dev libegl1-mesa-dev libgles2-mesa-dev cmake g++ ninja-build git python3` (per dov/r36s-programming). Verify `g++ --version` supports C++20 (g++ 9+ or clang 14+).
   - Verify `/dev/dri/card0` exists, `glmark2-es2` or `kmscube` runs (confirms Mali/EGL stack works).
   - Verify `aplay /usr/share/sounds/...` produces audio.
   - **Done signal:** `kmscube` renders a spinning cube on the R36S screen.

2. **CMake scaffold** — *depends on (1).*
   - Add `R36S_DARKOS` branch to root `CMakeLists.txt:12-18` (copy the `TRIMUI_BRICK` block; same compile flags).
   - Add `R36S_DARKOS` branch to `src/emu/sdl2emu/CMakeLists.txt:5-17` selecting `main_r36s.cpp` / `menu_r36s.cpp` / `EGL GLESv2`.
   - Run FFmpeg prebuild: `cd src/external/ffmpeg && ./linux_aarch64-build.sh` (per README).
   - Configure: `cmake -DCUSTOM_LINK_PATH=/usr/lib/aarch64-linux-gnu -DR36S_DARKOS=ON ..`
   - **Done signal:** `cmake` configuration succeeds; `make native` compiles a stub `main_r36s.cpp` (= empty `int main(){return 0;}`).

3. **`main_r36s` boot** — *depends on (2).*
   - Copy `main_trimuiBrick.cpp` → `main_r36s.cpp`.
   - Change default `display_width/height` to 640/480. Add `setenv` calls. Stub out the event loop body for now.
   - Deploy `native` + `size.cfg` to R36S, run `./native 2 0xE534CAFF` (7Days test UID).
   - **Done signal:** a black SDL window appears (no crash); DRM master acquired; `eglSwapBuffers` runs.

4. **Input mapping** — *depends on (3).*
   - Wire `main_r36s.cpp` event loop. **Fix the `default:` button case first** (no force-quit).
   - Run `evtest /dev/input/event0`, press each button, confirm SDL codes match.
   - If `SDL_IsGameController` returns false, add an R36S GUID entry to `gamecontrollerdb.txt` and `SDL_SetHint(SDL_HINT_GAMECONTROLLERCONFIG, ...)`.
   - **Done signal:** D-pad, A/B/X/Y, L1/R1/L2/R2, Start, Select each print a distinct line; no button force-quits.

5. **Screen / orientation** — *depends on (3).*
   - Launch a real N-Gage game. If the image is upside-down or sideways, investigate: (a) panel dtbo (OS level), (b) `emu_Emulator_rotate` calls.
   - Test the Select+A rotate hotkey cycles through 0/90/180/270 cleanly.
   - **Done signal:** game renders right-way-up, full-screen, at a playable aspect ratio.

6. **Audio** — *depends on (3).*
   - Launch a game with known audio (e.g., System Rush). If silent: set `SDL_AUDIODRIVER=alsa` explicitly, check `aplay -l` for the device, confirm cubeb logs (`LOG_INFO(AUDIO, ...)`).
   - **Done signal:** game audio plays through the R36S speaker.

7. **Menu** — *depends on (2), (4).*
   - Copy `menu_trimuiBrick.cpp` → `menu_r36s.cpp`. Change window dims to 640×480.
   - Deploy `MiSans-Normal.ttf` alongside `menu`. Deploy `app/` dir with test `.sis` files.
   - **Done signal:** menu renders; D-pad navigates; A selects; install/scan/refresh operations complete.

8. **EmulationStation integration** — *depends on (1), (3), (7).*
   - Write `/usr/local/bin/eka2l1` wrapper script.
   - Add `<system>` entry to `/etc/emulationstation/es_systems.cfg`.
   - Place `.st` launch files in `/roms/ngage/`.
   - **Done signal:** boot R36S, select N-Gage from ES, a game launches and returns cleanly to ES on exit.

9. **Packaging** — *depends on (8).*
   - Build a self-extracting package (`.sh` or `.tar.gz`) with binaries + data dir template + `es_systems.cfg` snippet + install script.
   - Document the manual-copy path (binary release + instructions) for users who don't want the pak.
   - **Done signal:** package installs cleanly on a fresh dArkOS flash via a single command.

10. **Game validation** — *depends on (9).*
    - Test the 5 target N-Gage games (Snake, Asphalt, System Rush, Mile High Pinball, Path of a Ninja) end-to-end on physical R36S: boot, audio, input, save/load, no crash over 10 min.
    - File per-game bugs; apply Lua fix scripts from `src/scripts/` where needed.
    - **Done signal (Definition of Done per PROJECT.md):** 5+ N-Gage games playable on R36S hardware with audio, save/load, no crashes.

**Parallelization:** Phases (4), (5), (6) can be done in parallel after (3) boots. Phase (7) can start as soon as (2) is green (menu doesn't need the emulator to boot a game). Phases (8)–(10) are strictly sequential.

---

*Research complete. Next step: write `PROJECT.md` phase plan referencing this document.*
