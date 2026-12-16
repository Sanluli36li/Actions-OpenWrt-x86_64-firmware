#!/bin/bash
#
# OpenWrt DIY script part 2 (after feeds install, before make defconfig)
# Runs inside the openwrt source directory.
#
set -euo pipefail

# bnx2x 2.5G SGMII patch for BCM57810S + MA5671A (SFP stick @ 2.5G).
# Mainline 6.12 still lacks SPEED_2500 in the Warpcore/BCM8727 paths, so the
# LEDE patch (kernel 6.12 variant, pinned copy in this repo) is required.
PATCH_SRC="${GITHUB_WORKSPACE:-$(cd "$(dirname "$0")" && pwd)}/patches/993-bnx2x_warpcore_8727_2_5g_sgmii_txfault.patch"
PATCH_DST="target/linux/x86/patches-6.12/993-bnx2x_warpcore_8727_2_5g_sgmii_txfault.patch"

[ -f "$PATCH_SRC" ] || { echo "bnx2x patch not found: $PATCH_SRC" >&2; exit 1; }
mkdir -p "$(dirname "$PATCH_DST")"
install -m 0644 "$PATCH_SRC" "$PATCH_DST"
echo "Installed bnx2x 2.5G patch -> $PATCH_DST"