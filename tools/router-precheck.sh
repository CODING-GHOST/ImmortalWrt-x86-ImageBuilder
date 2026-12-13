#!/bin/sh
# 由 Mac 端 prepare.py 在旧系统上调用。只允许这台 EFI 设备的原分区布局。
folder=$1
image_hash=$2
backup_hash=$3
fail() { echo "$*" >&2; exit 1; }
[ -d /sys/firmware/efi ] || fail "不是 EFI 启动"
. /lib/functions.sh
. /lib/upgrade/common.sh
export_bootdevice && export_partdevice diskdev 0 || fail "无法定位系统盘"
[ "$diskdev" = nvme0n1 ] || fail "系统盘变化"
base=/sys/class/block
[ "$(cat "$base/$diskdev/queue/logical_block_size")" = 512 ] || fail "扇区大小不符"
check_part() {
    node="$base/${diskdev}p$1"
    [ "$(cat "$node/start")" = "$2" ] && [ "$(cat "$node/size")" = "$3" ] ||
        fail "分区 $1 已改变，停止升级"
}
check_part 1 512 65536
check_part 2 66048 4194304
check_part 3 4261888 245807759
check_part 128 34 478
[ -n "$folder" ] || exit 0
set -e
cd "$folder"
printf '%s  %s\n' "$image_hash" firmware.img.gz "$backup_hash" migration.tgz | sha256sum -c -
# sysupgrade -T 可能仅警告并返回成功，所以先独立检查两边分区和文件摘要。
sysupgrade -T "$folder/firmware.img.gz" </dev/null || fail "系统镜像测试失败"
