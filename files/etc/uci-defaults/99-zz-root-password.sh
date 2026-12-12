#!/bin/sh

# LuCI 与 SSH 共用 root 密码，仅初始化出厂时为空的密码字段。
if grep -q '^root::' /etc/shadow; then
    sed -i 's|^root::|root:$6$M7YiQl5znKQ.JF5R$HlWdm37qfnDTSvDQfG9iV28N/k9N/8TpnMuhRWx.JcIebxl9UBmgZtZ59hh/9PFAIiz/Ldir36j8m/7dlbx2p1:|' /etc/shadow || exit 1
fi

exit 0
