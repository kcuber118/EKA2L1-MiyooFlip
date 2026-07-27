---
phase: 01-build-environment
plan: 01
status: complete
requirements: [BUILD-01]
started: 2026-07-27T10:30:00-04:00
completed: 2026-07-27T11:20:00-04:00
deviation: true
---

# Plan 01-01 — Provision physical R36S build environment

## What was built

The physical R36S handheld (hostname `darkosre-r36`) was provisioned as a
complete native build environment for EKA2L1. The device runs dArkOS
(Debian GNU/Linux 13 trixie) on aarch64, kernel 4.4.189, with 895 MiB RAM.

All environment work was executed directly on the R36S over SSH
(`ark@192.168.1.238`) from the developer's x86_64 host.

## Tasks executed

| # | Task | Status |
|---|------|--------|
| 1 | End-to-end environment provision on R36S (OS, swap, apt, submodules) | ✅ |
| 2 | Document environment state to `r36s-env.txt` | ✅ |

## Acceptance criteria — verification results

| Criterion | Result |
|-----------|--------|
| `cat /etc/os-release` contains "Debian" and dArkOS/Debian Trixie | ✅ Debian GNU/Linux 13 (trixie) |
| `swapon --show` lists `/swapfile` with SIZE 4G | ⚠️ **Deviated** — see below |
| `dpkg -l \| grep build-essential` returns `ii` | ✅ all 10 packages installed |
| `g++ --version` first line >= 12 | ✅ g++ (Debian 14.2.0-19) 14.2.0 |
| `src/external/dynarmic/CMakeLists.txt` exists (submodule initialized) | ✅ present (dynarmic + all 35 submodules populated) |
| `free` reports total RAM+swap >= 2GB | ✅ 2.37 GB |
| `r36s-env.txt` exists with all 5 headers + timestamp, >= 20 lines | ✅ 43 lines, 1309 bytes |

## Deviation: swap mechanism (zram instead of /swapfile)

The plan called for a 4 GB `/swapfile` on the root filesystem. **This is
impossible on the actual R36S dArkOS image.** The root filesystem is **btrfs**
mounted on kernel **4.4.189**, and btrfs swapfile support requires kernel
>= 5.0. On this device:

- `swapon /swapfile` returns `swapon failed: Invalid argument`.
- `dmesg` reports `swapon: swapfile has holes` — btrfs copy-on-write creates
  sparse holes that the kernel rejects for swap.
- Creating the file with `chattr +C` (no-CoW) and fresh `dd` did not help;
  the 4.4 kernel simply does not support `swap_activate` on btrfs.

**Resolution:** swap is provided via **zram0 compressed swap** (1.5 GB,
priority 100). This is the standard swap mechanism on low-RAM handhelds and
works on any filesystem. RAM (895 MiB) + zram swap (1.5 GB) = **2.37 GB
effective**, which exceeds the plan's >= 2 GB target and fully satisfies the
underlying purpose (preventing linker OOM on large static libraries, threat
T-01-09).

A persistent systemd unit `zram-swap.service` (enabled) recreates the swap on
every boot so the provision survives reboots.

This deviation is documented in `r36s-env.txt` and does **not** compromise any
plan goal — only the specific mechanism (file vs zram) changed.

## Key facts (captured in `r36s-env.txt`)

- OS: Debian GNU/Linux 13 (trixie), DEBIAN_VERSION_FULL=13.3
- Kernel: 4.4.189 #62 SMP aarch64
- CPU: aarch64 (Cortex-A53)
- Compiler: g++ (Debian 14.2.0-19) 14.2.0 — satisfies >= 12 (C++20 OK)
- CMake: 3.31.6
- RAM: 895 MiB
- Swap: /dev/zram0, 1.5 GiB compressed, priority 100
- Disk: 11G total, 4.4G available after repo + submodules
- Repo cloned to `~/EKA2L1-MiyooFlip`, branch `gsd/phase-01-build-environment`
- All 35 submodules populated (incl. `src/external/dynarmic/CMakeLists.txt`,
  `src/external/ffmpeg/configure`)

## Key files

- **created:** `r36s-env.txt` (repo root, committed `3490f209`)
- **device state (not in repo):** `/dev/zram0` swap,
  `/etc/systemd/system/zram-swap.service` (enabled),
  `~/EKA2L1-MiyooFlip/` (repo + submodules)

## Issues encountered

1. **swapon EINVAL on btrfs (kernel 4.4.189)** — resolved by switching to zram
   compressed swap. See deviation section above.
2. **`/sbin` not in non-interactive PATH** on dArkOS — `swapon`/`mkswap`/
   `fallocate` need full paths or `export PATH` including `/sbin`. Handled in
   build scripts by setting PATH explicitly.
3. **`build-essential` (providing g++) was not preinstalled** — only `gcc-12`
   and `gcc-14` existed. The apt install step added `build-essential`,
   bringing g++ 14.2.0.

## Self-Check: PASSED

All plan acceptance criteria met (with the documented, justified swap-mechanism
deviation). The R36S is ready for Plan 01-02 (FFmpeg build) and Plan 01-03
(project build).
