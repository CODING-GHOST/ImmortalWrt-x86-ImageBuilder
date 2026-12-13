#!/bin/sh
# 在旧路由器通过 ssh ... 'sh -s' 执行。标准输出只发送归档。
set -eu
umask 077
fail() { echo "$*" >&2; exit 1; }
[ "$(uci -q get network.wan.proto)" = pppoe ] || fail "仅支持当前 PPPoE 迁移方案"
[ "$(uci -q get network.lan.ipaddr)" = 10.10.10.10 ] || fail "管理地址不匹配"
[ "$(uci -q get dropbear.main.Port)" = 22222 ] || fail "SSH 端口不匹配"
for cfg in network firewall dhcp dropbear; do
    pending=$(uci changes "$cfg")
    [ -z "$pending" ] || fail "请先处理 $cfg 的未提交变更"
done
[ -s /etc/AdGuardHome.yaml ] || fail "没有旧版主 YAML"
stage=$(mktemp -d /tmp/router-backup.XXXXXX)
trap 'rm -rf "$stage"' EXIT
dest=$stage/rootfs
mkdir -p "$dest/etc" "$dest/root/.ssh"
# 沿用 sysupgrade 的配置文件清单。排除系统账号、旧包管理器、旧服务、
# 可重新下载的 OpenClash 大文件和所有 AdGuardHome 文件，再单独加入主 YAML。
sysupgrade -l > "$stage/list"
while IFS= read -r file; do
    case "$file" in
        /etc/*|/usr/share/bandix/*) ;;
        *) continue ;;
    esac
    case "$file" in
        *[Aa][Dd][Gg][Uu][Aa][Rr][Dd][Hh][Oo][Mm][Ee]*|/etc/dropbear/*|/etc/ssh/*|/etc/opkg/*|\
        /etc/passwd|/etc/group|/etc/shadow|/etc/gshadow|/etc/inittab|/etc/shells|/etc/profile|/etc/shinit|\
        /etc/openclash/core/*|/etc/openclash/*.dat|/etc/openclash/*.mmdb|/etc/openclash/rule_provider/*|\
        /etc/config/.*|/etc/config/*-opkg|*/../*|/etc/router-*) continue ;;
    esac
    [ -f "$file" ] && [ ! -L "$file" ] || continue
    mkdir -p "$dest${file%/*}"
    cp -p "$file" "$dest$file"
done < "$stage/list"
for f in network firewall dhcp; do test -s "$dest/etc/config/$f" || fail "缺失 $f"; done
cp /etc/AdGuardHome.yaml "$dest/etc/AdGuardHome.yaml"
awk -F: '$1=="root" && NF==9 && $2!="" {print; found=1} END{exit !found}' /etc/shadow > "$dest/etc/router-root-entry"
keys=$dest/root/.ssh/authorized_keys
cp /etc/dropbear/authorized_keys "$keys"
if [ -s /root/.ssh/authorized_keys ]; then
    printf '\n' >> "$keys"
    cat /root/.ssh/authorized_keys >> "$keys"
fi
grep -Eq '^(ssh-rsa|ssh-ed25519|ecdsa-sha2-nistp(256|384|521)) ' "$keys" || fail "缺少兼容的公钥"
chmod 600 "$keys" "$dest/etc/AdGuardHome.yaml"
cat /sys/class/net/eth3/address > "$dest/etc/router-preserve"
# 只归档文件，不改变新固件 /etc、/root 等系统目录的权限。
cd "$dest"
find etc root -type f > "$stage/files"
tar -czf "$stage/migration.tgz" -T "$stage/files"
tar -tzf "$stage/migration.tgz" >/dev/null
cat "$stage/migration.tgz"
