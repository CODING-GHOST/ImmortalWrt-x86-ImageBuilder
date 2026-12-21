#!/bin/bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
cd "${1:?缺少 ImageBuilder 根文件系统路径}"
backend=usr/share/watchdog/watchdog
original=9563b4abf12455a98b8d818894a143102f7c5bc0e23f2965fe7d33e0b2a7ab09
patched=09e868d1fbf5e8a605f62e8619abb2b02b990e24dc4ff8bbbbacafed96748e98

# 仅修改已核对的后端版本，重复执行时验证已补丁的文件。
checksum=$(sha256sum < "$backend")
case "${checksum%% *}" in
    "$original")
        patch -p1 -F0 -f --no-backup-if-mismatch < "$here/watchdog-fw4.patch"
        ;;
    "$patched")
        ;;
    *)
        echo "看门狗后端摘要不匹配，请核对 APK 后更新构建补丁：$checksum" >&2
        exit 1
        ;;
esac
printf '%s  %s\n' "$patched" "$backend" | sha256sum -c -
bash -n "$backend"
echo '看门狗 fw4 兼容补丁验证通过'
