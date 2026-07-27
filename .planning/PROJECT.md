# EKA2L1-MiyooFlip — Port R36S dArkOS

## What This Is

EKA2L1 là emulator mã nguồn mở cho Symbian OS / Nokia N-Gage. Repo này là fork đã được port sang các handheld ARM Linux (Miyoo Flip, Trimui Brick) và x64 Ubuntu. Mục tiêu của vòng làm việc này: **port tiếp sang R36S chạy dArkOS** (RK3326 aarch64), từ build được đến phát hành cho cộng đồng dArkOS dùng chung — để người dùng R36S có thể chơi game N-Gage/Symbian.

## Core Value

**EKA2L1 chạy được trên R36S dArkOS** — ít nhất 5 game N-Gage phổ biến boot, chơi được (có âm thanh, save/load, không crash), và phát hành dưới dạng cộng đồng có thể cài đặt.

Mọi thứ khác có thể chậm, có thể thiếu — nhưng mục tiêu này phải đạt được.

## Requirements

### Validated

<!-- Đã có trong code hiện tại — suy luận từ codebase map (STACK/ARCHITECTURE/STRUCTURE/CONCERNS) -->

- ✓ Emulator EKA2L1 build được cho x64 Ubuntu (target `main_ubuntu.cpp`) — existing
- ✓ Emulator build và chạy được trên Miyoo Flip (target `main_mflip.cpp`, Mali/DRM/GBM) — existing
- ✓ Emulator build và chạy được trên Trimui Brick (target `main_trimuiBrick.cpp`, EGL/GLESv2) — existing
- ✓ Cấu trúc CMake per-target qua flags `MIYOO_FLIP` / `TRIMUI_BRICK` chọn main/menu/GLES libs — existing
- ✓ Menu SDL2_ttf riêng per-target (`menu_<platform>.cpp`) cho UI lựa chọn game — existing
- ✓ Launcher quét + hiển thị icon game (`launcher.cpp`) — existing
- ✓ Tích hợp tùy chọn: netplay Bluetooth, UPnP, GDB stub, Discord RPC — existing (disabled trên Linux)
- ✓ Thêm target build `R36S_DARKOS` vào CMake (4 file CMake), chọn EGL+GLESv2 (Trimui Brick pattern), `-march=armv8-a+crc -mtune=cortex-a53` — **Validated in Phase 1** (BUILD-03)
- ✓ Tạo `main_r36s.cpp` + `menu_r36s.cpp` (stub khởi tạo, dựa trên pattern Trimui Brick vì gần phần cứng nhất) — **Validated in Phase 1** (BUILD-03)
- ✓ Native build EKA2L1 trên R36S vật lý thành công: `native` + `menu` ELF aarch64 link full emulator stack, execute rc=0 — **Validated in Phase 1** (de-risk gate PASSED)

### Active

<!-- Scope vòng này — port R36S dArkOS -->

- [ ] Map input đầy đủ cho R36S (D-pad vật lý, joystick analog, nút ABXY/L/R/Start/Select) — không force-quit khi bấm phím chưa map
- [ ] Hoạt động với màn hình 640×480 của R36S (xoay orientation đúng nếu cần, vì R36S là handheld dọc)
- [ ] Âm thanh hoạt động trên R36S (alsa/PulseAudio của dArkOS)
- [ ] Save/load state hoạt động
- [ ] Ít nhất 5 game N-Gage phổ biến boot + chơi được trên R36S vật lý (Snake, Asphalt, System Rush, Mile High Pinball, Path of a Ninja — hoặc danh sách tương đương)
- [ ] Phát hành binary aarch64 + hướng dẫn copy thủ công vào R36S
- [ ] Phát hành dạng pak/module cho dArkOS (tích hợp menu EmulationStation, quét ROM/boxart)

### Out of Scope

<!-- Ranh giới rõ ràng để không bị scope creep -->

- Mở rộng sang ArkOS gốc / ROCKNIX / các firmware RK3326 khác — vòng này chỉ dArkOS trên R36S, mở rộng sau nếu cộng đồng cần
- Refactor dọn code duplicate `main_*.cpp`/`menu_*.cpp` (~2400 dòng) — đã được CONCERNS.md flag, sẽ xử lý ở phase tech-debt riêng, KHÔNG trộn vào port R36S (rủi ro phá build 3 target hiện có, không có thiết bị test)
- Sửa các bug security/leak đã flag (OOB read trong DSA dirty-rect, `system()` shell calls, memory leaks trong launcher) — tách riêng, không cản trở việc port
- Cross-compile từ máy khác — vòng này build native trên R36S vật lý, cross-compile/CI để sau
- Tối ưu performance / overclock RK3326 — ưu tiên "chạy được" trước, "chạy nhanh" sau
- Port các tính năng J2ME/DRM riêng — ngoài scope N-Gage/Symbian cơ bản

## Context

**Phần cứng R36S:**
- SoC: Rockchip RK3326 (quad-core Cortex-A53 @ 1.5GHz, **aarch64**)
- GPU: Mali-G31 MP2 (OpenGL ES 3.2, DRM/KMS/GBM)
- Màn hình: 3.5" **640×480** IPS — handheld **dọc** (vertical), cần xử lý xoay màn hình
- Input: D-pad vật lý, 2 joystick analog, nút ABXY, L/R, Start/Select

**dArkOS:**
- Fork Debian/Ubuntu LTS của ArkOS, dành riêng cho R36S
- Frontend: EmulationStation, mỗi hệ emulator có config riêng
- Tích hợp qua thư mục ROM + boxart; một số emulator đóng gói dạng pak/module (như DraStic, Kodi trong dArkOSRE)
- dArkOSRE (southoz/dArkOSRE-R36) là phiên bản cộng đồng phổ biến

**Pattern port hiện có (rất đơn giản):**
- `src/emu/sdl2emu/CMakeLists.txt:5-17` — switch per-target, mỗi target chỉ khác: file main, file menu, bộ GLES libs
- Miyoo Flip: `mali` + `drm` libs
- Trimui Brick & Ubuntu: `EGL` + `GLESv2` libs
- R36S sẽ gần Trimui Brick nhất (cùng RK3326 Mali/DRM/GBM)

**Code brownfield — đã có sẵn:**
- ARM build plumbing đã tồn tại (cả Miyoo Flip & Trimui Brick đều ARM)
- Tích hợp GPU DRM/GBM đã tồn tại
- Menu/launcher SDL2 đã tồn tại
- → Port R36S chủ yếu là thêm config + adapt input/orientation, không phải xây lại từ đầu

**Vấn đề đã biết (CONCERNS.md) — không sửa vòng này:**
- OOB read trong DSA dirty-rectangle texture update (`src/emu/dispatch/src/screen.cpp:236-273`)
- `system()` shell calls trong 3 file menu
- Memory leaks trong `launcher.cpp` icon extraction
- Force-quit khi bấm controller button chưa map (`main_mflip.cpp:1154`) — **cần tránh replicate bug này trong `main_r36s.cpp`**
- Triplicated `main_*.cpp`/`menu_*.cpp` (~2400 dòng)
- FFmpeg cần pre-build thủ công; mbedtls submodule polluted với generated files
- Không có tests/CI trong default build

**Trình độ người dùng:** Mới làm quen cross-platform C++ build → hướng dẫn cần chi tiết (toolchain, debug trên thiết bị, xử lý lỗi build).

## Constraints

- **Tech stack (hard):** C++20, CMake ≥3.8, ~42 vendored git submodules (SDL2, dynarmic, ffmpeg prebuilts, mbedtls, v.v.) — phải giữ nguyên, không upgrade
- **Phần cứng (hard):** RK3326 aarch64, Mali-G31, 640×480, RAM giới hạn handheld — native build sẽ chậm (có thể 30–60 phút lần đầu)
- **OS (hard):** dArkOS chỉ — không test trên ArkOS/ROCKNIX vòng này
- **Build method (soft):** Native trên R36S vật lý — người dùng có thiết bị, không cross-compile
- **Pattern (soft):** Thêm target thứ 4 theo pattern hiện có, không refactor trộn lẫn
- **Definition of Done (hard):** 5+ game N-Gage chơi được thực trên R36S vật lý — không chỉ "build chạy được"
- **Phát hành (hard):** Cả binary + pak/module cho dArkOS

## Key Decisions

| Decision | Rationale | Outcome |
|----------|-----------|---------|
| Thêm target `R36S_DARKOS` thứ 4 theo pattern (KHÔNG refactor gộp target chung) | Refactor đúng cần test trên cả 3 thiết bị vật lý mà không có; rủi ro phá build 3 target hiện có cao; lợi ích thấp cho mục tiêu R36S | ✓ Resolved Phase 1 — target hoạt động, build PASS |
| Khởi tạo `main_r36s.cpp`/`menu_r36s.cpp` từ bản Trimui Brick (không phải Miyoo Flip) | Cùng SoC RK3326, cùng Mali-G31 DRM/GBM — gần nhất về phần cứng | ✓ Resolved Phase 1 — EGL+GLESv2 pattern đã build/link thành công (stub) |
| Xử lý duplicate code `main_*.cpp`/`menu_*.cpp` tách sang phase tech-debt riêng, không trộn vào port R36S | Trộn hai việc = khó review, khó rollback; flag đã có trong CONCERNS.md | — Pending |
| Chỉ hỗ trợ dArkOS, không mở rộng ArkOS/ROCKNIX vòng này | Giữ scope nhỏ, ship được nhanh; mở rộng sau nếu cộng đồng cần | — Pending |
| Build native trên R36S, không cross-compile vòng này | Người dùng có thiết bị, build native test chính xác hơn; cross-compile/CI để phase sau | — Pending |

## Evolution

This document evolves at phase transitions and milestone boundaries.

**After each phase transition** (via `/gsd-transition`):
1. Requirements invalidated? → Move to Out of Scope with reason
2. Requirements validated? → Move to Validated with phase reference
3. New requirements emerged? → Add to Active
4. Decisions to log? → Add to Key Decisions
5. "What This Is" still accurate? → Update if drifted

**After each milestone** (via `/gsd-complete-milestone`):
1. Full review of all sections
2. Core Value check — still the right priority?
3. Audit Out of Scope — reasons still valid?
4. Update Context with current state

---
*Last updated: 2026-07-28 — Phase 1 (build-environment) complete; de-risk gate passed (native build + native/menu binaries on R36S)*
