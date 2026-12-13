#!/bin/sh
# 仅限本机控制台，按迁移前的物理 MAC 临时隔离原 eth3。
set -eu
[ -t 0 ] && [ -z "${SSH_CONNECTION:-}" ] || { echo "请在本地控制台操作"; exit 1; }
[ -s /etc/dropbear/authorized_keys ] || { echo "没有可用公钥"; exit 1; }
mac=$(cat /etc/router-preserve)
nic=
for f in /sys/class/net/eth*/address; do
    [ -f "$f" ] && [ "$(cat "$f")" = "$mac" ] || continue
    path=${f%/*}
    nic=${path##*/}
done
[ -n "$nic" ] && [ "$nic" != "$(uci -q get network.wan.device)" ] || exit 1
master=$(readlink "/sys/class/net/$nic/master" || :)
case "$master" in ''|*/br-lan) ;; *) exit 1 ;; esac
echo "请将 $nic 直连电脑，电脑设为 192.168.99.2/24。输入 YES 开始，Ctrl+C 结束。"
read -r answer
[ "$answer" = YES ] || exit 1
ip -4 route show | grep -q '^192\.168\.99\.' && { echo "救援网段冲突"; exit 1; }
nft list chain inet fw4 input >/dev/null
conf=$(mktemp /tmp/rescue.XXXXXX)
cleanup() {
    set +e
    if [ -n "${pid:-}" ]; then kill "$pid" 2>/dev/null; fi
    ip addr del 192.168.99.1/24 dev "$nic" 2>/dev/null
    for chain in input forward; do
        nft -a list chain inet fw4 "$chain" | awk -v tag="${conf##*/}" 'index($0,tag){print $NF}' |
        while read -r handle; do nft delete rule inet fw4 "$chain" handle "$handle"; done
    done
    [ -z "$master" ] || ip link set "$nic" master br-lan
    rm -f "$conf" "$conf.pid"
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
# 常规 Dropbear 可能已占用全部地址的 22222，救援实例只绑定直连地址。
[ -x /usr/sbin/dropbear ] || exit 1
ip link set "$nic" nomaster
ip link set "$nic" up
nft -f - <<END
insert rule inet fw4 forward iifname "$nic" drop comment "${conf##*/}"
insert rule inet fw4 input iifname "$nic" drop comment "${conf##*/}"
insert rule inet fw4 input iifname "$nic" ip saddr 192.168.99.2 ip daddr 192.168.99.1 tcp dport 22223 accept comment "${conf##*/}"
END
ip addr add 192.168.99.1/24 dev "$nic"
echo "ssh -p 22223 root@192.168.99.1"
/usr/sbin/dropbear -F -E -s -g -k -l "$nic" -p 192.168.99.1:22223 -P "$conf.pid" &
pid=$!
wait "$pid"
