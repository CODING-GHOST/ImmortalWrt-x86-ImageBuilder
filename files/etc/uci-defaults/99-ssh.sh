#!/bin/sh
# 旧版 Dropbear 公钥在迁移包生成时已放到 OpenSSH 路径。
sh -e <<'MIGRATE' || exit 1
    umask 077
    mkdir -p /root/.ssh
    touch /root/.ssh/authorized_keys
    chmod 700 /root/.ssh
    chmod 600 /root/.ssh/authorized_keys
    chown -R 0:0 /root/.ssh /etc/ssh/sshd_config.d
    if [ -f /etc/router-preserve ]; then
        test -s /root/.ssh/authorized_keys
        # 用当前 LAN 地址，保持旧机只允许公钥、端口 22222 的策略。
        lan=$(uci -q get network.lan.ipaddr)
        case "$lan" in ''|*[!0-9.]*) exit 1 ;; esac
        cat > /etc/ssh/sshd_config.d/10-custom.conf <<END
Port 22222
ListenAddress $lan
PermitRootLogin prohibit-password
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitEmptyPasswords no
END
    fi
MIGRATE
exit 0
