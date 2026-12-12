#!/bin/sh

# 确保 root 的 SSH 公钥与权限正确。
#
# 说明：openssh-server 自带 /lib/upgrade/keep.d/openssh-server，已声明
# /etc/ssh/sshd_config.d/ 与 /root/.ssh/authorized_keys，sysupgrade 会原样保留，
# 因此这里只修正所有权和权限，保留用户已有的公钥。

mkdir -p /root/.ssh

# ImageBuilder 以 root 运行且用 cp -p 复制 files/，镜像里的文件会保留宿主 uid；
# 这里强制改回 root，否则 sshd 的 StrictModes 会拒绝使用该 authorized_keys。
chown -R 0:0 /root/.ssh 2>/dev/null
chown -R 0:0 /etc/ssh/sshd_config.d 2>/dev/null

chmod 700 /root/.ssh
touch /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys

exit 0
