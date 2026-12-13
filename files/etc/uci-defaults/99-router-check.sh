#!/bin/sh
[ -f /etc/router-preserve ] || exit 0
/etc/init.d/router-check enable || exit 1
# 首次运行 rcS 时可能已经完成了启动项枚举。
/etc/init.d/router-check boot
