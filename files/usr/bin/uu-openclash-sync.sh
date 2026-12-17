#!/bin/sh
# Keep OpenClash's access-control bypass list in sync with the devices that UU
# Game Booster is currently accelerating.
#
# UU creates per-device nft tables named XU_ACC_DEVICE_<ip>_* when it
# accelerates a console/host. OpenClash's DNS hijack and transparent proxy must
# not steal that traffic from UU's tun163 path, so those IPs are added to
# OpenClash's bypass list (lan_ac_black_ips, lan_ac_mode=0). Entries the user
# added manually are preserved; only entries owned by this script are removed
# again once UU stops accelerating that device.
#
# Intended to run from cron once a minute.

CONFIG=openclash.config
MANAGED_FILE=/etc/uu-openclash.managed
CHANGED=0

# IPs of devices UU is currently accelerating (from per-device nft tables).
DESIRED=$(nft list tables 2>/dev/null | awk '
	/XU_ACC_DEVICE_/ {
		sub(/^.*XU_ACC_DEVICE_/, "")
		sub(/_(filter|mangle|nat)$/, "")
		print
	}' | sort -u)

# Entries this script added on a previous run.
OLD_MANAGED=""
[ -f "$MANAGED_FILE" ] && OLD_MANAGED=$(cat "$MANAGED_FILE")

CUR_LIST=$(uci -q get "$CONFIG.lan_ac_black_ips" 2>/dev/null)

# Start from the user's own entries (current list minus previously managed ones).
NEW_LIST=""
for ip in $CUR_LIST; do
	skip=0
	for m in $OLD_MANAGED; do
		[ "$ip" = "$m" ] && skip=1 && break
	done
	[ "$skip" = 0 ] && NEW_LIST="$NEW_LIST $ip"
done
# Add devices UU is accelerating right now.
for ip in $DESIRED; do
	case " $NEW_LIST " in
		*" $ip "*) ;;
		*) NEW_LIST="$NEW_LIST $ip" ;;
	esac
done

normalize() {
	for x in $1; do echo "$x"; done | sort -u | tr '\n' ' '
}
NEW_NORM=$(normalize "$NEW_LIST"); NEW_NORM=${NEW_NORM% }
CUR_NORM=$(normalize "$CUR_LIST"); CUR_NORM=${CUR_NORM% }

if [ "$NEW_NORM" != "$CUR_NORM" ]; then
	uci -q delete "$CONFIG.lan_ac_black_ips" 2>/dev/null
	for ip in $NEW_NORM; do
		uci -q add_list "$CONFIG.lan_ac_black_ips=$ip"
	done
	uci -q commit openclash
	CHANGED=1
fi

# Bypass mode must be blacklist (0) for lan_ac_black_ips to be honoured.
if [ "$(uci -q get "$CONFIG.lan_ac_mode")" != "0" ]; then
	uci -q set "$CONFIG.lan_ac_mode=0"
	uci -q commit openclash
	CHANGED=1
fi

# Record what we own now (so user entries stay untouched next time).
printf '%s\n' $DESIRED > "$MANAGED_FILE" 2>/dev/null

if [ "$CHANGED" = "1" ]; then
	# Re-apply OpenClash's firewall/DNS rules without restarting the core.
	/etc/init.d/openclash reload manual >/dev/null 2>&1
fi

exit 0