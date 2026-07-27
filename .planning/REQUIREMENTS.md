# Requirements: EKA2L1-MiyooFlip — R36S dArkOS Port

**Defined:** 2026-07-27
**Core Value:** EKA2L1 chạy được trên R36S dArkOS — ít nhất 5 game N-Gage phổ biến boot, chơi được (âm thanh, save/load, không crash), và phát hành cho cộng đồng cài đặt được.

## v1 Requirements

Requirements cho bản phát hành R36S dArkOS. Mỗi requirement maps vào đúng 1 phase của roadmap.

### BUILD — Môi trường build native R36S

- [x] **BUILD-01**: Trên R36S dArkOS, setup được môi trường build native — tạo 4GB swap file (`/swapfile`), cài `build-essential`, `cmake`, `libsdl2-dev`, `libsdl2-ttf-dev`, `libgles2-mesa-dev`, `libegl1-mesa-dev`, `libdrm-dev`, `libgbm-dev`, `libsqlite3-dev`, `libyaml-cpp-dev` qua `apt`, verify `g++ --version` báo ≥ 12 (dArkOS Trixie có GCC 14.2)
- [x] **BUILD-02**: Pre-build FFmpeg submodule cho aarch64 trên R36S (per CONCERNS.md — FFmpeg yêu cầu manual pre-build), và sửa hardcoded `/usr/lib-flip` `CUSTOM_LINK_PATH` thành path đúng cho R36S (hoặc tham số hóa)
- [x] **BUILD-03**: Thêm target `R36S_DARKOS` vào `src/emu/sdl2emu/CMakeLists.txt` — chọn `main_r36s.cpp`/`menu_r36s.cpp`, link `EGL`+`GLESv2` (Trimui Brick pattern, NOT `mali`+`drm`), set `-march=armv8-a+crc -mtune=cortex-a53` compile flags, build thành công `native` + `menu` binary trên R36S

### PORT — Port code sang R36S

- [ ] **PORT-01**: Tạo `src/emu/sdl2emu/src/main_r36s.cpp` bằng cách copy `main_trimuiBrick.cpp` (gần phần cứng nhất — cùng RK3326/Mali-G31/DRM), với các surgical edits: set `SDL_VIDEODRIVER=kmsdrm` + `SDL_AUDIODRIVER=alsa` ở init, và fix force-quit bug (case `default:` ở `main_trimuiBrick.cpp:1110-1114` phải trở thành no-op/ignore, KHÔNG replicate bug `sendKey(-1)` — R36S có nút Fn và clone variants phát unmapped codes)
- [ ] **PORT-02**: Tương tự tạo `src/emu/sdl2emu/src/menu_r36s.cpp` từ `menu_trimuiBrick.cpp` — UI layout cho 640×480, font size phù hợp
- [ ] **PORT-03**: Hardcode R36S SDL joystick button/axis map vào `main_r36s.cpp` — buttons: 0=B, 1=A, 2=X, 3=Y, 4=L1, 5=R1, 6=L2, 7=R2, 8-11=D-pad Up/Down/Left/Right, 12=Select, 13=Start, 16=Fn; axes: 0/1=left stick X/Y, 2/3=right stick X/Y. Mapping đủ để chơi game (D-pad + ABXY + L/R + Start/Select + exit combo)
- [ ] **PORT-04**: Cấu hình screen cho R36S — `size.cfg` defaults 640×480, force `SDL_VIDEODRIVER=kmsdrm`, verify orientation đúng (rotation xử lý OS-level qua `mipi-panel.dtbo`, in-app `emu_Emulator_rotate()` hotkey — Select+A hoặc tương đương — còn dùng cho portrait N-Gage games)

### DARKOS — Tích hợp dArkOS

- [ ] **DARKOS-01**: Tích hợp EmulationStation — thêm entry `<ngage>` vào `/etc/emulationstation/es_systems.cfg` (backup trước khi patch): `<name>ngage</name>`, `<fullname>Nokia N-Gage</fullname>`, `<path>/roms/ngage</path>`, `<extension>.sis .sisx .st .n-gage</extension>`, `<command>` trỏ tới `run.sh %BASENAME%</command>`, `<platform>ngage</platform>`, `<theme>ngage</theme>`
- [ ] **DARKOS-02**: Đặt binary tree vào `/roms/ngage/` (native, menu, config.yml, keymap.cfg, size.cfg, data/), tạo `run.sh` wrapper: `cd /roms/ngage/` → `exec ./native 4 "<st path>" <rotation> <fw index>` → return to ES on exit. `chmod +x` cả wrapper và binaries
- [ ] **DARKOS-03**: Tạo `gamelist.xml` tại `/roms/ngage/gamelist.xml` với metadata cho 5+ game N-Gage target, kèm bộ boxart `.png` trong `/roms/ngage/downloaded_images/ngage/` (curated thủ công vì scraper công cộng thiếu N-Gage — Screenscraper/HashCrop under-cover)
- [ ] **DARKOS-04**: Audio ALSA hoạt động — verify cubeb backend target ALSA device (KHÔNG PulseAudio — dArkOS discourages), âm thanh phát ra loa R36S khi chơi game
- [ ] **DARKOS-05**: Save/load state hoạt động — EKA2L1 ghi save vào `data/drives/c|e/...` (Symbian FS model, KHÔNG cố ép `.srm` per-ROM); document rõ save location, verify save persist qua reboot R36S
- [ ] **DARKOS-06**: Clean exit → EmulationStation — khi exit combo (Fn+Start hoặc mapped combo), emulator terminate sạch, return control tới ES, ES relaunch đúng không crash

### VALIDATION — Test game thực tế

- [ ] **VAL-01**: Test thực tế trên R36S vật lý: ít nhất 5 game N-Gage phổ biến boot + chơi được — danh sách đề xuất: Snake, Asphalt (Urban GT), System Rush, Mile High Pinball, Path of a Ninja (hoặc danh sách tương đương nếu game không dump được). Mỗi game: boot được, có âm thanh, save/load state được, không crash trong 10 phút chơi
- [ ] **VAL-02**: Verify performance "playable" — không có FPS target cứng (PROJECT.md ghi nhận playable, không fast), nhưng game phải chạy đủ mượt để chơi được (không stutter nặng, không drop input). dynarmic JIT hỗ trợ AArch64 nên performance là CPU-bound, không arch-bound

### RELEASE — Phát hành cộng đồng

- [ ] **REL-01**: Đóng gói `eka2l1-r36s-darkos-<version>.tar.gz` chứa: `/roms/ngage/` tree (binaries + config + data + `run.sh`), `/roms/ngage/gamelist.xml`, `/roms/ngage/downloaded_images/` boxart pack, `install.sh` (tự patch `es_systems.cfg` + restart ES). User chỉ cần `tar -xzf` + `./install.sh`
- [ ] **REL-02**: Đóng gói PortMaster-compatible `EKA2L1.zip` chứa: `EKA2L1.sh` launcher (tên có chữ in hoa, đuôi `.sh`), `port.json` metadata, `README.md`, `screenshot.png` (4:3, ≥640×480, gameplay shot), `gameinfo.xml`, `licenses/`, `eka2l1/` dir với native/menu/config/data. Cross-firmware reach (ArkOS, AmberELEC, ROCKNIX) qua PortManager GUI
- [ ] **REL-03**: README hướng dẫn cộng đồng — hướng dẫn từng bước cho người mới: yêu cầu phần cứng/firmware, cách copy `.tar.gz` vào R36S (network share hoặc mount SD), chạy `install.sh`, đặt BIOS/ROM/firmware vào đúng thư mục (`/roms/bios/`, `/roms/ngage/`), troubleshooting build errors thường gặp, cách report issue

## v2 Requirements

Deferred cho release sau. Tracked nhưng không trong roadmap hiện tại.

### REFAC — Tech Debt

- **REFAC-01**: Trích `main_common.cpp`/`menu_common.cpp` từ 4 bản duplicate (`main_mflip/trimuiBrick/ubuntu/r36s.cpp` + `menu_*.cpp`, ~2400 dòng duplicate) — phase tech-debt riêng, test trên cả 4 thiết bị
- **REFAC-02**: Fix bug security/leak từ CONCERNS.md — OOB read trong DSA dirty-rect (`screen.cpp:236-273`), `system()` shell calls trong menus, memory leaks trong launcher icon extraction
- **REFAC-03**: Cross-compile toolchain aarch64 + CI build binary phát hành (GitHub Actions ARM runner hoặc Docker cross) — thay build native chậm 1.5-2.5h

### EXPAND — Mở rộng nền tảng

- **EXPAND-01**: Hỗ trợ ArkOS gốc + AeolusUX/ArkOS-R3XS (cùng RK3326) — mở rộng từ dArkOS
- **EXPAND-02**: Hỗ trợ ROCKNIX — firmware retro-gaming Linux khác cho RK3326
- **EXPAND-03**: Netplay/Bluetooth btnet (đã có optional trong codebase, enable cho R36S khi cộng đồng cần)

## Out of Scope

Explicitly excluded vòng này. Documented để chống scope creep.

| Feature | Reason |
|---------|--------|
| Refactor dọn `main_*.cpp`/`menu_*.cpp` duplicate (~2400 dòng) | Refactor đúng cần test trên cả 3 thiết bị vật lý hiện có (Miyoo Flip, Trimui Brick) mà không có; rủi ro phá build cao; tách sang phase tech-debt riêng |
| Fix bug security/leak (OOB read DSA, `system()` calls, launcher leaks) | Trộn vào port = khó review, khó rollback; flag trong CONCERNS.md, xử lý phase riêng |
| J2ME/DRM feature extension | Codebase có J2ME app list DB + DRM rights DB nhưng không cần cho 5 N-Gage target; emulated DRM cho N-Gage license install đã chạy (`install_ng2_game_licenses`) |
| Netplay/Bluetooth btnet | Thêm network deps + central server dependency + test burden; single-player N-Gage là goal; đã disabled trong Linux builds |
| Cross-compile / CI | Vòng này build native trên R36S vật lý; cross-compile/CI để phase sau (REFAC-03) |
| Mở rộng ArkOS / ROCKNIX / AeolusUX | Chỉ dArkOS vòng này; mở rộng sau nếu cộng đồng cần (EXPAND-01/02) |
| Overclock / performance tuning | Ship "playable" trước "fast"; CPU governor/GPU clock tuning để sau |
| Tối ưu build time | Native build 1.5-2.5h chấp nhận được vòng này; ccache/distcc/icecream để sau |

## Traceability

Phases nào cover requirements nào. Cập nhật trong lúc tạo roadmap.

| Requirement | Phase | Status |
|-------------|-------|--------|
| BUILD-01 | Phase 1 — Build Environment | Complete |
| BUILD-02 | Phase 1 — Build Environment | Complete |
| BUILD-03 | Phase 1 — Build Environment | Complete |
| PORT-01 | Phase 2 — Boot on R36S | Pending |
| PORT-02 | Phase 2 — Boot on R36S | Pending |
| PORT-03 | Phase 3 — Playable | Pending |
| PORT-04 | Phase 2 — Boot on R36S | Pending |
| DARKOS-01 | Phase 4 — dArkOS Integration | Pending |
| DARKOS-02 | Phase 4 — dArkOS Integration | Pending |
| DARKOS-03 | Phase 4 — dArkOS Integration | Pending |
| DARKOS-04 | Phase 3 — Playable | Pending |
| DARKOS-05 | Phase 3 — Playable | Pending |
| DARKOS-06 | Phase 3 — Playable | Pending |
| VAL-01 | Phase 5 — Validation | Pending |
| VAL-02 | Phase 5 — Validation | Pending |
| REL-01 | Phase 6 — Release | Pending |
| REL-02 | Phase 6 — Release | Pending |
| REL-03 | Phase 6 — Release | Pending |

**Coverage:**

- v1 requirements: 18 total
- Mapped to phases: 18 (100%)
- Unmapped: 0

---
*Requirements defined: 2026-07-27*
*Last updated: 2026-07-27 after initial definition*
