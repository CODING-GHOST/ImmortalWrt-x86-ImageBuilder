#!/bin/sh
# 仅限本机控制台，按迁移前的物理 MAC 临时隔离原 eth3。
set -eu
[ -t 0 ] && [ -z "${SSH_CONNECTION:-}" ] || { echo "请在本地控制台操作"; exit 1; }
[ -s /root/.ssh/authorized_keys ] || { echo "没有可用公钥"; exit 1; }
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
    rm -f "$conf"
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
cat > "$conf" <<END
Port 22222
ListenAddress 192.168.99.1
AuthenticationMethods publickey
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin prohibit-password
AllowUsers root@192.168.99.2
PidFile $conf.pid
END
/usr/sbin/sshd -t -f "$conf"
ip link set "$nic" nomaster
ip link set "$nic" up
nft -f - <<END
insert rule inet fw4 forward iifname "$nic" drop comment "${conf##*/}"
insert rule inet fw4 input iifname "$nic" drop comment "${conf##*/}"
insert rule inet fw4 input iifname "$nic" ip saddr 192.168.99.2 ip daddr 192.168.99.1 tcp dport 22222 accept comment "${conf##*/}"
END
ip addr add 192.168.99.1/24 dev "$nic"
echo "ssh -p 22222 root@192.168.99.1"
/usr/sbin/sshd -D -e -f "$conf" &
pid=$!
wait "$pid"
