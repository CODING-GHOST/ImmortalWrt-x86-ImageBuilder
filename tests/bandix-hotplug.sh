#!/usr/bin/env bash
set -euo pipefail

hook=files/etc/hotplug.d/iface/96-bandix
sh -n "$hook"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# 将系统路径映射到临时目录，测试不接触真实网卡或服务。
sed -e 's|/var/run/|./var/run/|g' -e 's|/sys/class/|./sys/class/|g' \
    -e 's|/proc/|./proc/|g' -e 's|/etc/init.d/bandix|mock_bandix|g' "$hook" > "$tmp/hook"
cd "$tmp"
mkdir -p var/run sys/class/net/br-lan proc/123/fdinfo
echo 123 > var/run/bandix.pid
echo 35 > sys/class/net/br-lan/ifindex
echo bandix > proc/123/comm
uci() { echo br-lan; }
logger() { :; }
mock_bandix() { echo "$1" >> events; }

check() {
    local expected=$1
    : > events
    ( ACTION=$2 DEVICE=$3 . ./hook )
    if [[ $(cat events) != "$expected" ]]; then
        echo "Bandix 热插拔测试失败：$*，实际操作 $(cat events)" >&2
        exit 1
    fi
}

printf 'link_type:\ttcx\nifindex:\t35\n' > proc/123/fdinfo/20
printf 'link_type:\ttcx\nifindex:\t35\n' > proc/123/fdinfo/22
check '' ifup br-lan
printf 'link_type:\ttcx\nifindex:\t0\n' > proc/123/fdinfo/22
check restart ifup br-lan
check '' ifdown br-lan
check '' ifup WG
printf 'link_type:\ttcx\nifindex:\t30\n' > proc/123/fdinfo/20
check restart ifup br-lan
rm proc/123/fdinfo/20 proc/123/fdinfo/22
printf 'link_type:\tother\nifindex:\t0\n' > proc/123/fdinfo/19
check '' ifup br-lan
rm var/run/bandix.pid
check '' ifup br-lan
