#!/bin/sh

# 99-custom.sh 就是 immortalwrt 固件首次启动时运行的脚本 位于固件内的 /etc/uci-defaults/99-custom.sh
LOGFILE="/etc/config/uci-defaults-log.txt"
echo "Starting 99-custom.sh at $(date)" >>$LOGFILE

# 保留配置升级时也要显示新镜像的构建时间。仅修改已知的 LuCI 概览字段列表。
overview=/www/luci-static/resources/view/status/include/10_system.js
built_at=$(jsonfilter -i /www/router-release.json -e '@.built_at' 2>/dev/null)
if [ -f "$overview" ] && [ "${#built_at}" -eq 25 ] &&
    printf '%s\n' "$built_at" | grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2} UTC\+8$' &&
    grep -Fq "_('Kernel Version'),boardinfo.kernel" "$overview" && ! grep -Fq '固件构建时间' "$overview"; then
    sed -i "s/_('Kernel Version'),boardinfo.kernel/'固件构建时间','$built_at',&/" "$overview"
fi

# 迁移包自带标记。旧版普通备份里已配置的 PPPoE 也不能重置。
if [ -f /etc/router-preserve ] || [ "$(uci -q get network.wan.proto)" = pppoe ]; then
    logger -t router-upgrade "保留已有网络、网桥和防火墙配置"
    exit 0
fi

# 按内核接口索引识别有线网口，排除无线接口、桥和 VLAN。
set -- $(
    for nic in /sys/class/net/*; do
        [ -e "$nic/device" ] && [ ! -d "$nic/wireless" ] && [ ! -e "$nic/phy80211" ] || continue
        [ "$(cat "$nic/type")" = 1 ] || continue
        printf '%s %s\n' "$(cat "$nic/ifindex")" "${nic##*/}"
    done | sort -n | awk '{print $2}'
)
bridge=$(uci -q show network | sed -n "s/^\(network\.[^.]*\)\.name='br-lan'$/\1/p" | head -n 1)
wan_zone=$(uci -q show firewall | sed -n "s/^\(firewall\.[^.]*\)\.name='wan'$/\1/p" | head -n 1)
[ -n "$wan_zone" ] || exit 1
uci set "$wan_zone.input=REJECT" && uci commit firewall || exit 1

if [ "$#" -gt 0 ]; then
    wan_device=$1
    shift
    if [ -n "$bridge" ]; then
        uci -q delete "$bridge.ports"
    fi

    if [ "$#" -eq 0 ]; then
        lan_device=$wan_device
        # netifd 使用点分设备名创建 802.1Q VLAN。
        wan_device="$wan_device.10"
    else
        if [ -z "$bridge" ]; then
            bridge="network.$(uci add network device)" || exit 1
        fi
        uci set "$bridge.name=br-lan" && uci set "$bridge.type=bridge" || exit 1
        for nic in "$@"; do
            uci add_list "$bridge.ports=$nic" || exit 1
        done
        lan_device=br-lan
    fi

    uci set "network.lan.device=$lan_device" || exit 1
    uci set network.wan=interface && uci set network.wan.proto=dhcp &&
        uci set "network.wan.device=$wan_device" || exit 1
    uci set network.wan6=interface && uci set network.wan6.proto=dhcpv6 &&
        uci set "network.wan6.device=$wan_device" || exit 1
fi

uci set network.lan.proto=static && uci set network.lan.ipaddr=10.10.10.10 &&
    uci set network.lan.netmask=255.255.255.0 && uci commit network || exit 1

# 若安装了 dockerd 则设置 docker 的防火墙规则
if command -v dockerd >/dev/null 2>&1; then
    echo "检测到 Docker，正在配置防火墙规则..." >>$LOGFILE
    FW_FILE="/etc/config/firewall"

    uci delete firewall.docker 2>/dev/null

    for idx in $(uci show firewall | grep "=forwarding" | cut -d[ -f2 | cut -d] -f1 | sort -rn); do
        src=$(uci get firewall.@forwarding[$idx].src 2>/dev/null)
        dest=$(uci get firewall.@forwarding[$idx].dest 2>/dev/null)
        if [ "$src" = "docker" ] || [ "$dest" = "docker" ]; then
            uci delete firewall.@forwarding[$idx]
        fi
    done
    uci commit firewall

    cat <<EOF >>"$FW_FILE"

config zone 'docker'
  option input 'ACCEPT'
  option output 'ACCEPT'
  option forward 'ACCEPT'
  option name 'docker'
  list subnet '172.16.0.0/12'

config forwarding
  option src 'docker'
  option dest 'lan'

config forwarding
  option src 'docker'
  option dest 'wan'

config forwarding
  option src 'lan'
  option dest 'docker'
EOF
fi

# 设置编译作者信息
FILE_PATH="/etc/openwrt_release"
NEW_DESCRIPTION="Compiled by Charles Chin"
if [ -f "$FILE_PATH" ]; then
    sed -i "s/DISTRIB_DESCRIPTION='[^']*'/DISTRIB_DESCRIPTION='$NEW_DESCRIPTION'/" "$FILE_PATH"
fi

exit 0
