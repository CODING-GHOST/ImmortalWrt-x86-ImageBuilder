#!/bin/sh
# 在 sysupgrade 恢复配置之后执行。LuCI 和 Dropbear 共用一份授权公钥。
sh -e <<'SETUP' || exit 1
    umask 077
    mkdir -p /etc/dropbear
    keys=/etc/dropbear/authorized_keys
    # 兼容旧迁移包，只在没有 LuCI 公钥文件时导入，避免恢复已撤销的公钥。
    if [ ! -e "$keys" ] && [ -s /root/.ssh/authorized_keys ]; then
        cp /root/.ssh/authorized_keys "$keys"
    fi
    touch "$keys"
    chown 0:0 "$keys"
    chmod 600 "$keys"

    if ! uci -q get 'dropbear.@dropbear[0]' >/dev/null; then
        touch /etc/config/dropbear
        uci set dropbear.main=dropbear
    fi
    # 不修改已配置的接口限制，也不新增 WAN 防火墙放行规则。
    uci set 'dropbear.@dropbear[0].enable=1'
    uci set 'dropbear.@dropbear[0].Port=22222'
    uci set 'dropbear.@dropbear[0].PasswordAuth=off'
    uci set 'dropbear.@dropbear[0].RootPasswordAuth=off'
    uci commit dropbear
    /etc/init.d/dropbear enable
    if [ -x /etc/init.d/sshd ] && /etc/init.d/sshd enabled; then
        /etc/init.d/sshd disable
    fi
SETUP
exit 0
