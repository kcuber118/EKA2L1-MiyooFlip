#!/usr/bin/env bash
#
# build_r36s.sh — full on-device R36S (dArkOS) build pipeline for EKA2L1.
#
# Implements decisions D-07 (automation pipeline) and D-08 (logging) from
# .planning/phases/01-build-environment/01-CONTEXT.md.
#
# Steps:
#   1. Ensure 4GB swapfile is active (the R36S ships with ~1GB RAM; the
#      emulator link step OOMs without swap — see plan 01-01, threat T-01-09).
#   2. apt-install missing build dependencies.
#   3. Verify g++ >= 12 (C++20 requirement of this fork).
#   4. Initialise git submodules.
#   5. Build FFmpeg aarch64 prebuilt static libs if missing.
#   6. CMake configure with -DR36S_DARKOS=ON.
#   7. Build `native` and `menu` targets.
#
# Everything is tee'd to build_r36s.log in the repo root. On failure the
# last 50 lines of the log are printed before the script exits non-zero.
#
set -euo pipefail

# Resolve repo root (where this script lives) so the script works regardless
# of the caller's cwd. All paths below are anchored to REPO_ROOT.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$SCRIPT_DIR"
LOG_FILE="$REPO_ROOT/build_r36s.log"

# Log the whole script to build_r36s.log while still streaming to stdout (D-08).
# exec replaces the file each run (no append) so each build starts clean.
exec > >(tee "$LOG_FILE") 2>&1

# Failure handler (D-08): on any error, dump the last 50 lines of the log to
# stderr/stdout (the tee already wrote them to disk) and exit non-zero. We
# cannot read from LOG_FILE directly here because the process substitution
# above holds the write end open until this shell exits — instead we capture
# the failing exit code and tail the log after disabling set -e in the trap.
on_error() {
    local code=$?
    echo >&2
    echo "=== build_r36s.sh FAILED (exit $code) at $(date -u +"%Y-%m-%dT%H:%M:%SZ") ===" >&2
    echo "--- last 50 lines of $LOG_FILE ---" >&2
    # Give the tee a moment to flush, then tail. tail reads the file directly.
    sleep 0.2
    tail -n 50 "$LOG_FILE" >&2 || true
    echo "-------------------------------------------------" >&2
    echo "Full log: $LOG_FILE" >&2
    exit "$code"
}
trap on_error ERR

echo "=== build_r36s.sh started at $(date -u +"%Y-%m-%dT%H:%M:%SZ") ==="
echo "REPO_ROOT=$REPO_ROOT"
echo "LOG_FILE=$LOG_FILE"
echo

# ---------------------------------------------------------------------------
# Step 1: Swap. Ensure some swap is active so the link stage does not OOM
# (threat T-01-09). The R36S ships with ~1GB RAM.
#
# Swap sources, in priority order:
#   1. Any already-active swap (zram, swap partition, or an existing
#      /swapfile) — if present, skip creation. dArkOS uses zram compressed
#      swap because its btrfs root on kernel 4.4 cannot host swapfiles.
#   2. Otherwise, try to create a 4GB /swapfile. On filesystems/kernels
#      where swapfiles are unsupported (btrfs < kernel 5.0), this fails
#      non-fatally — the script then errors out only if NO swap is active.
# ---------------------------------------------------------------------------
echo "=== Step 1: swap check ==="
SWAP_ACTIVE="$(swapon --show --noheadings 2>/dev/null)"
if [ -n "$SWAP_ACTIVE" ]; then
    echo "Swap already active — skipping creation:"
    swapon --show
elif swapon /swapfile 2>/dev/null; then
    echo "Existing /swapfile activated."
    swapon --show
else
    echo "No swap active — attempting to create a 4GB /swapfile."
    if fallocate -l 4G /swapfile 2>/dev/null \
        && chmod 600 /swapfile \
        && mkswap /swapfile >/dev/null 2>&1 \
        && swapon /swapfile 2>/dev/null; then
        echo "4GB /swapfile enabled."
        swapon --show
    else
        # btrfs-on-old-kernel etc.: swapfile unsupported. As a last resort try
        # zram (compressed RAM swap), the dArkOS default swap mechanism.
        echo "swapfile creation failed — trying zram fallback."
        sudo modprobe zram 2>/dev/null || true
        if [ -e /dev/zram0 ] && \
           echo 1536M > /sys/block/zram0/disksize 2>/dev/null && \
           mkswap /dev/zram0 >/dev/null 2>&1 && \
           swapon -p 100 /dev/zram0 2>/dev/null; then
            echo "zram0 swap (1.5G) enabled as fallback."
            swapon --show
        fi
    fi
fi
# Fail hard ONLY if there is still no swap at all (the link stage would OOM).
if ! swapon --show --noheadings 2>/dev/null | grep -q .; then
    echo "ERROR: no swap could be activated — build will OOM. Aborting." >&2
    exit 1
fi
echo

# ---------------------------------------------------------------------------
# Step 2: apt dependencies. Install only the ones dpkg-query cannot find.
# ---------------------------------------------------------------------------
echo "=== Step 2: apt dependencies check ==="
APT_PKGS=(
    build-essential
    cmake
    libsdl2-dev
    libsdl2-ttf-dev
    libgles2-mesa-dev
    libegl1-mesa-dev
    libdrm-dev
    libgbm-dev
    libsqlite3-dev
    libyaml-cpp-dev
)
MISSING_PKGS=()
for pkg in "${APT_PKGS[@]}"; do
    if ! dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q "install ok installed"; then
        MISSING_PKGS+=("$pkg")
    fi
done
if [ "${#MISSING_PKGS[@]}" -gt 0 ]; then
    echo "Missing packages, installing: ${MISSING_PKGS[*]}"
    sudo apt-get update
    sudo apt-get install -y "${MISSING_PKGS[@]}"
else
    echo "All required apt packages already installed."
fi
echo

# ---------------------------------------------------------------------------
# Step 3: g++ version gate. This fork requires C++20, so g++ >= 12.
# ---------------------------------------------------------------------------
echo "=== Step 3: g++ version check ==="
GXX_VERSION="$(g++ --version | head -n1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n1)"
GXX_MAJOR="$(printf '%s' "$GXX_VERSION" | cut -d. -f1)"
echo "Detected g++ version: $GXX_VERSION (major: $GXX_MAJOR)"
if [ -z "$GXX_MAJOR" ] || [ "$GXX_MAJOR" -lt 12 ]; then
    echo "ERROR: g++ >= 12 is required for C++20 support (found '$GXX_VERSION')." >&2
    echo "Install a newer toolchain, e.g.: sudo apt-get install -y g++-12" >&2
    exit 1
fi
echo "g++ >= 12 — OK."
echo

# ---------------------------------------------------------------------------
# Step 4: git submodules.
# ---------------------------------------------------------------------------
echo "=== Step 4: git submodules ==="
cd "$REPO_ROOT"
git submodule update --init --recursive
echo

# ---------------------------------------------------------------------------
# Step 5: FFmpeg aarch64 prebuilt static libs. Build them on-device if the
# expected libavformat.a is missing (plan 01-02 produced linux_r36s-build.sh).
# ---------------------------------------------------------------------------
echo "=== Step 5: FFmpeg prebuilt check ==="
FFMPEG_LIB="$REPO_ROOT/src/external/ffmpeg/linux/aarch64/lib/libavformat.a"
if [ ! -f "$FFMPEG_LIB" ]; then
    echo "FFmpeg prebuilt missing ($FFMPEG_LIB) — running linux_r36s-build.sh."
    bash "$REPO_ROOT/src/external/ffmpeg/linux_r36s-build.sh"
else
    echo "FFmpeg prebuilt present — skipping build."
fi
echo

# ---------------------------------------------------------------------------
# Step 6 & 7: CMake configure, then build native + menu.
# ---------------------------------------------------------------------------
echo "=== Step 6: CMake configure ==="
mkdir -p "$REPO_ROOT/build"
cd "$REPO_ROOT/build"
cmake .. \
    -DLINUX_SDL2=ON \
    -DR36S_DARKOS=ON \
    -DCUSTOM_LINK_PATH=/usr/lib/aarch64-linux-gnu \
    -DCI=OFF \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_C_COMPILER=gcc \
    -DCMAKE_CXX_COMPILER=g++
echo

echo "=== Step 7: build native + menu ==="
make native menu -j"$(nproc)"
echo

echo "=== build_r36s.sh completed successfully at $(date -u +"%Y-%m-%dT%H:%M:%SZ") ==="
