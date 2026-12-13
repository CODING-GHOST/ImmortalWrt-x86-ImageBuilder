#!/bin/sh
# 只报告状态，不因外网或 DNS 异常重置本地网络。
status=0
check() {
    label=$1
    shift
    if "$@" >/dev/null 2>&1; then echo "OK   $label"
    else echo "FAIL $label"; status=1; fi
}
check LAN sh -c 'ip -4 addr show dev br-lan | grep -Fq "10.10.10.10/"'
check PPPoE sh -c 'ifstatus wan | jsonfilter -e "@.up" | grep -qx true && [ "$(uci -q get network.wan.proto)" = pppoe ]'
check DHCP pidof dnsmasq
check 'Dropbear 自启' /etc/init.d/dropbear enabled
check 'OpenSSH 服务关闭' sh -c '! /etc/init.d/sshd enabled && ! pidof sshd'
check 'Dropbear 仅公钥' sh -c 'test -s /etc/dropbear/authorized_keys &&
    [ "$(uci -q get dropbear.@dropbear[0].PasswordAuth)" = off ] &&
    [ "$(uci -q get dropbear.@dropbear[0].RootPasswordAuth)" = off ]'
check 'Dropbear 22222' sh -c 'netstat -lntp | grep -q ":22222 .*[/]dropbear"'
check AdGuardHome pidof AdGuardHome
check 'AdGuardHome 5300' sh -c 'netstat -lnu | grep -q ":5300 "'
check 'DNS 解析' nslookup downloads.immortalwrt.org 127.0.0.1
check 'NAS D120' grep -q ' /mnt/Nas/D120 ' /proc/mounts
check 'NAS D240' grep -q ' /mnt/Nas/D240 ' /proc/mounts
exit "$status"
