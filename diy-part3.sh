#!/bin/bash
#
# OpenWrt DIY script part 3 (after files/ copied, before make defconfig)
# Bundles the official NetEase UU Game Booster (UU加速器主机加速) plugin for
# OpenWrt x86_64 into the firmware image:
#   /usr/sbin/uu/uuplugin_monitor.sh      official self-updating monitor
#   /usr/sbin/uu/uuplugin_monitor.config  router=openwrt, model=x86_64
#   /usr/sbin/uu/uu.tar.gz (+ .md5)       pre-seeded plugin payload
#   /usr/sbin/uu/S99uuplugin              boot script (enabled via /etc/rc.d)
# Runs inside the openwrt source directory.
#
set -euo pipefail

UU_DIR="files/usr/sbin/uu"
mkdir -p "$UU_DIR" files/etc/rc.d

json_field() {
    # $1: json, $2: key  -> prints string field value
    printf '%s' "$1" | sed -n "s/.*\"$2\":\"\([^\"]*\)\".*/\1/p"
}

# 1) Plugin payload (uu.tar.gz) via official API, verified by md5.
PLUGIN_JSON=$(curl -fsSL --retry 3 --max-time 60 'https://router.uu.163.com/api/plugin?type=openwrt-x86_64')
PLUGIN_URL=$(json_field "$PLUGIN_JSON" url)
PLUGIN_MD5=$(json_field "$PLUGIN_JSON" md5)
if [ -z "$PLUGIN_URL" ] || [ -z "$PLUGIN_MD5" ]; then
    echo "failed to parse UU plugin API response: $PLUGIN_JSON" >&2
    exit 1
fi
echo "UU plugin payload: $PLUGIN_URL (md5 $PLUGIN_MD5)"
curl -fsSL --retry 3 --max-time 300 -o "$UU_DIR/uu.tar.gz" "$PLUGIN_URL"
ACTUAL_MD5=$(md5sum "$UU_DIR/uu.tar.gz" | cut -d' ' -f1)
if [ "$ACTUAL_MD5" != "$PLUGIN_MD5" ]; then
    echo "UU plugin md5 mismatch: $ACTUAL_MD5 != $PLUGIN_MD5" >&2
    exit 1
fi
printf '%s\n' "$PLUGIN_MD5" > "$UU_DIR/uu.tar.gz.md5"
# Write listing to a file first: `tar | grep -q` under pipefail can fail with
# SIGPIPE when grep exits early.
UU_TAR_LIST=$(tar -tzf "$UU_DIR/uu.tar.gz")
if ! printf '%s\n' "$UU_TAR_LIST" | grep -qx 'uuplugin'; then
    echo "UU plugin tarball does not contain uuplugin" >&2
    exit 1
fi

# 2) Monitor script (official, self-updating) via API, verified by md5.
MON_JSON=$(curl -fsSL --retry 3 --max-time 60 'https://router.uu.163.com/api/script/monitor?type=openwrt')
MON_URL=$(json_field "$MON_JSON" url)
MON_MD5=$(json_field "$MON_JSON" md5)
if [ -z "$MON_URL" ] || [ -z "$MON_MD5" ]; then
    echo "failed to parse UU monitor API response: $MON_JSON" >&2
    exit 1
fi
curl -fsSL --retry 3 --max-time 120 -o "$UU_DIR/uuplugin_monitor.sh" "$MON_URL"
ACTUAL_MD5=$(md5sum "$UU_DIR/uuplugin_monitor.sh" | cut -d' ' -f1)
if [ "$ACTUAL_MD5" != "$MON_MD5" ]; then
    echo "UU monitor md5 mismatch: $ACTUAL_MD5 != $MON_MD5" >&2
    exit 1
fi
chmod 0755 "$UU_DIR/uuplugin_monitor.sh"

# 3) Monitor config: openwrt + x86_64 (model string must contain x86_64).
printf 'router=openwrt\nmodel=x86_64\n' > "$UU_DIR/uuplugin_monitor.config"

# 4) Boot script, same as the official installer's /usr/sbin/uu/S99uuplugin.
cat > "$UU_DIR/S99uuplugin" <<'EOF'
#!/bin/sh /etc/rc.common

START=99

start() {
    /bin/sh /usr/sbin/uu/uuplugin_monitor.sh &
}
EOF
chmod 0755 "$UU_DIR/S99uuplugin"
ln -sf /usr/sbin/uu/S99uuplugin files/etc/rc.d/S99uuplugin

echo "Bundled NetEase UU Game Booster plugin into $UU_DIR"
ls -l "$UU_DIR"

# ===========================================================================
# Bundle subconverter (local Clash subscription conversion service, x86_64).
# Listens on 127.0.0.1:25500 only (pref.ini); started by /etc/init.d/subconverter.
# Binary is a locally patched static-musl subconverter-rs v0.3.2 (supports
# AnyTLS nodes and no longer forwards the local Host header upstream), shipped
# as files/usr/bin/subconverter.xz. The v0.9.0 tarball below is only used for
# its rules/config data dirs and pref.example.ini.
# The Aethersailor template files/etc/subconverter/config/Custom_Clash.ini is
# committed in this repo and preserved here.
# ===========================================================================
SC_VERSION="v0.9.0"
SC_URL="https://github.com/tindy2013/subconverter/releases/download/${SC_VERSION}/subconverter_linux64.tar.gz"
SC_SHA256="884a6d1168267eba076fcdd5171215bacf98c17948ab526e4cbbdcad5f7a0217"
SC_BIN="files/usr/bin/subconverter"
SC_ETC="files/etc/subconverter"
if [ ! -f "${SC_BIN}.xz" ]; then
    echo "Missing bundled ${SC_BIN}.xz" >&2
    exit 1
fi
mkdir -p "$(dirname "$SC_BIN")" "$SC_ETC"
xz -dc "${SC_BIN}.xz" > "$SC_BIN"
chmod 0755 "$SC_BIN"
rm -f "${SC_BIN}.xz"
SC_TMP=$(mktemp -d)
curl -fsSL --retry 3 --max-time 300 -o "$SC_TMP/sc.tar.gz" "$SC_URL"
if ! printf '%s  %s\n' "$SC_SHA256" "$SC_TMP/sc.tar.gz" | sha256sum -c -; then
    echo "subconverter tarball sha256 mismatch" >&2
    rm -rf "$SC_TMP"
    exit 1
fi
tar -xzf "$SC_TMP/sc.tar.gz" -C "$SC_TMP"
for d in base config profiles rules snippets; do
    if [ -d "$SC_TMP/subconverter/$d" ]; then
        cp -r "$SC_TMP/subconverter/$d" "$SC_ETC/"
    fi
done
# listen on loopback only unless the repo already ships a pref.ini
if [ ! -f "$SC_ETC/pref.ini" ]; then
    sed -e 's/^listen=.*/listen=127.0.0.1/' -e 's/^port=.*/port=25500/' \
        "$SC_TMP/subconverter/pref.example.ini" > "$SC_ETC/pref.ini"
fi
rm -rf "$SC_TMP"
echo "Bundled patched subconverter-rs into $SC_BIN and data from subconverter $SC_VERSION into $SC_ETC"