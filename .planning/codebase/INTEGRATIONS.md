# External Integrations

**Analysis Date:** 2026-07-27

EKA2L1-MiyooFlip is an offline emulator (Symbian/Nokia feature phones and N-Gage). It does not call paid SaaS APIs; "integrations" here are mostly emulated Symbian services bridged to host OS facilities (SDL2, EGL, libdrm, libuv, miniupnp), plus one optional central netplay rendezvous server.

## APIs & External Services

**Bluetooth / Netplay rendezvous (optional, emulated Symbian BT over IP):**
- Service: A central "btnet" server used for cross-internet Bluetooth-style multiplayer discovery (one of three `btnet-discovery-mode` values).
  - SDK/Client: `uvw` (libuv C++ wrapper) UDP/TCP handles in `src/emu/services/src/bluetooth/protocols/btmidman_inet.cpp` and `btmidman_proxserv_matching.cpp`.
  - Default host: `btnetplay.12z1.com` (config key `bt-central-server-url`, defined in `src/emu/config/include/config/config.h:149`).
  - Default port: `35689` (`internet-bluetooth-port`), or `HARBOUR_PORT` when discovery mode is proxy/LAN.
  - Port offset: `btnet-port-offset` (default `15000`).
  - Auth: optional shared `btnet-password`.
  - Discovery modes (`btnet-discovery-mode`): `0`=OFF, LAN, or proxy-server. LAN uses broadcast; proxy-server connects to the central host and can request UPnP port mapping.

**Discord Rich Presence (optional, NOT enabled in this Linux port):**
- Gated by CMake `EKA2L1_ENABLE_DISCORD_RICH_PRESENCE`. The root `CMakeLists.txt` explicitly disables it when `LINUX_SDL2` is set or the compiler is GNU, so it is dormant here.
- When enabled elsewhere it downloads Discord Game SDK 2.5.6 from `https://dl-game-sdk.discordapp.net/2.5.6/discord_game_sdk.zip` at CMake configure time (`src/external/CMakeLists.txt`).

**CPU/Disassembler (vendored libraries, not network):**
- `dynarmic` (EKA2L1 fork) - ARM JIT; selected when `cpu_backend == "dynarmic"` in `src/emu/cpu/src/arm_factory.cpp`.
- `capstone` - disassembly for GDB stub and debug output.

## Data Storage

**Databases:**
- SQLite3 (vendored `src/external/sqlite3`, compiled into the `native` executable).
  - Connection: file path resolved relative to the emulator working dir.
  - Client: raw `sqlite3` C API (no ORM).
  - Uses:
    - J2ME app list DB - `src/emu/j2me/src/applist.cpp` (`sqlite3_open`, `CREATE_APP_LIST_TABLE`, prepared statements `INSERT_APP_ENTRY_STMT`, `SELECT_SINGLE_STMT`, etc.).
    - DRM rights DB - `src/emu/services/src/drm/rights/db.cpp` (`sqlite3_open16`).

**File Storage:**
- Local filesystem only. The emulated Symbian filesystem is backed by directories under `<storage>/drives/{c,d,e,z}` (config key `data-storage`, default `"data"`). See `src/emu/system/src/devices.cpp` and `src/emu/system/src/installation/rpkg.cpp`.
- ROM/RPKG firmware files read from `data/roms/` and unpacked into `drives/z/<firmcode>/` by `install_rom` in `src/emu/system/src/installation/rpkg.cpp`.
- Game packages (`*.sis`, `*.sisx`) parsed by `src/emu/loader/src/sis*.cpp` and installed via `./native 1 <file>` or the `menu` launcher.
- Configuration files (`config.yml`, `devices.yml`, `bindings/*.yml`, `keymap.cfg`, `size.cfg`) are written next to the executable - no XDG/`~/.config` paths.

**Caching:**
- In-process only. Notable caches: GLES1 shader cache keyed by xxHash (`src/emu/dispatch/src/libraries/gles1/shaderman.cpp`), SVG icon cache (`svg-icon-cache-reset` config), JIT block caches inside dynarmic/12l1r.
- No Redis/memcached/external cache.

## Authentication & Identity

**Auth Provider:**
- None. No user authentication, no login, no OAuth.
- Emulated device identity only: `imei` (default `540806859904945`) and `mmc-id` (default `00000000-00000000-00000000-00000000`) in `src/emu/config/include/config/config.h`. These are Symbian-side identifiers, not real credentials.
- Optional `btnet-password` for joining a netplay session.

## Monitoring & Observability

**Error Tracking:**
- None (no Sentry, Bugsnag, Crashlytics).
- Optional in-process crash handler: `-DEKA2L1_ENABLE_UNEXPECTED_EXCEPTION_HANDLER=ON` sets `ENABLE_SEH_HANDLER` (intended for MSVC; a no-op on the Linux handheld builds here).

**Logs:**
- `spdlog` routed through `src/emu/common/include/common/log.h` (`eka2l1::log::spd_logger`). Filtered per `log_class` enum defined by the X-macro in `src/emu/common/include/common/logclass.def`.
- Active filter stored in `log-filter` config key; default presets:
  - Normal use: `*:trace Emulated.Stdout:off Service.EFsrv:warn Service.Cenrep:off Kernel:Warn Service.Track:error`
  - Debug: `*:trace`
- `extensive-logging` toggle widens the filter at deserialize time.
- `microprofile` is vendored but compiled with `MICROPROFILE_ENABLED=0 MICROPROFILE_GPU_TIMERS=0`, so it is effectively disabled.

## CI/CD & Deployment

**Hosting:**
- None. Distributes as binaries that the user copies to an SD card; no container, no app store, no hosting platform.

**CI Pipeline:**
- Not present in this repository (no `.github/`, `.gitlab-ci.yml`, `.travis.yml`, or `Dockerfile`).
- The root CMake exposes a `CI` flag (sets `BUILD_FOR_USER=1` and asset packaging) intended to be consumed by upstream CI in the parent EKA2L1 project; this fork has no CI config of its own.
- Build commands (manual) documented in `README.MD`; summary:
  - Pre-build FFmpeg: `cd src/external/ffmpeg && ./linux_x64-build.sh` (or `linux_aarch64-build.sh`).
  - Configure: `cmake .. -DLINUX_SDL2=True -DMIYOO_FLIP=True -DCUSTOM_LINK_PATH=/usr/lib/lib-flip -DCI=OFF -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=aarch64-none-linux-gnu-gcc -DCMAKE_CXX_COMPILER=aarch64-none-linux-gnu-g++`
  - Build: `make`
- Artifacts: `native` (emulator) and `menu` (settings launcher) in the build dir.

## Environment Configuration

**Required env vars:**
- None. All configuration is via CMake flags (build time) and YAML/JSON files (runtime).

**CMake variables that must be supplied (treated as required):**
- `CUSTOM_LINK_PATH` - build aborts with `FATAL_ERROR` if missing.
- `LINUX_SDL2=True` - mandatory to build the SDL2 frontend for any Linux target.
- Exactly one of `MIYOO_FLIP` / `TRIMUI_BRICK` for handheld targets (neither = generic Ubuntu x64).

**Runtime config files (next to the executable):**
- `config.yml` - emulator state (see `options.inl`).
- `devices.yml` - firmware registry.
- `keymap.cfg` - JSON handheld key remap.
- `size.cfg` - `WIDTH HEIGHT`.
- `bindings/<profile>.yml` - keybind profiles.

**Secrets location:**
- None. No secrets are stored or read. (No `.env`, credentials files, or PEM/keys are read by the codebase.)

## Webhooks & Callbacks

**Incoming:**
- None (no HTTP server, no webhook endpoints).

**Outgoing:**
- Optional UDP/TCP to `btnetplay.12z1.com` (see Bluetooth/netplay above) when `btnet-discovery-mode` is set to proxy-server.
- Optional UPnP SSDP/ SOAP requests to the local LAN router via `miniupnp` (`src/emu/common/src/upnp.cpp`, `UPnP::TryPortMapping`) when `enable-upnp=true` and proxy discovery is active.
- Optional GDB stub listens on TCP `gdb-port` (default `24689`) - inbound, for developer debugging only. Enabled with `enable-gdb-stub: true` in `config.yml`. Implementation in `src/emu/gdbstub/`.

## Emulated Symbian Services (host-bridged)

These are not external dependencies but are the "integrations" the emulated OS exposes to its guest apps. They bridge to host hardware/OS through the driver layer (`src/emu/drivers/`):

- Audio out: `cubeb` backend (`src/emu/drivers/src/audio/backend/cubeb/audio_cubeb.cpp`, `cubeb_init(&context_, "EKA2L1 Audio Driver", ...)`). MIDI via TinySoundFont or miniBAE.
- Video decode: FFmpeg (`src/emu/drivers/src/video/backend/ffmpeg/video_player_ffmpeg.cpp`).
- Graphics: GLES2/GLES3 via glad, or optional Vulkan; GL context created per-platform in `src/emu/drivers/src/graphics/backend/context_egl*.cpp`.
- Input / haptics: SDL2 game controller + `SDL_Haptic*` rumble (`src/emu/drivers/src/hwrm/backend/vibration_sdl2.cpp`); the Miyoo Flip main loop also reads DRM/SDL joystick events directly.
- Filesystem: Symbian `c:/d:/e:/z:` drives mapped to `data/drives/{c,d,e,z}` on host.
- Telephony/Bluetooth/SMS/DRM/etc.: emulated purely in `src/emu/services/` with optional IP networking via libuv for Bluetooth netplay.

---

*Integration audit: 2026-07-27*
