#!/bin/bash
#
# OpenWrt DIY script part 1 (before feeds update/install)
# Runs inside the openwrt source directory.
#
set -euo pipefail

mkdir -p package/three-party

# Argon theme. Since v3.0 the settings page is built into the theme package;
# the old luci-app-argon-config is no longer needed.
rm -rf package/three-party/luci-theme-argon
git clone --depth 1 https://github.com/jerrykuku/luci-theme-argon.git \
	package/three-party/luci-theme-argon

# OpenClash. The package Makefile lives in the luci-app-openclash/ subdirectory,
# so copy that directory into package/ instead of cloning the repo as a package.
rm -rf package/three-party/luci-app-openclash /tmp/OpenClash
git clone --depth 1 https://github.com/vernesong/OpenClash.git /tmp/OpenClash
cp -r /tmp/OpenClash/luci-app-openclash package/three-party/luci-app-openclash
rm -rf /tmp/OpenClash