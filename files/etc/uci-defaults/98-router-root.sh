#!/bin/sh
# 仅替换 root 记录，保留新系统 adguardhome、sshd 等服务账号。
[ -s /etc/router-root-entry ] || exit 0
umask 077
awk -F: 'NR==1 {if ($1!="root" || NF!=9 || $2=="") exit 1; root=$0; next}
    $1=="root" {print root; found=1; next} {print}
    END {if (!found) exit 1}' /etc/router-root-entry /etc/shadow > /etc/shadow.router &&
    chmod 600 /etc/shadow.router && mv /etc/shadow.router /etc/shadow &&
    rm /etc/router-root-entry || exit 1
exit 0
