# x86-64 EFI only. Loaded by validate_firmware_image, stage2 and do_stage2.
RAMFS_COPY_BIN='router-gpt'

router_disk() {
    [ -d /sys/firmware/efi ] && export_bootdevice && export_partdevice diskdev 0 &&
        export_partdevice bootdev 1 && export_partdevice rootdev 2
}

platform_check_image() {
    [ "$#" -eq 1 ] && router_disk || return 74
    if [ -e /etc/partition-manager/state.json ]; then
        python3 -I -c 'import json,sys
sys.exit(json.load(open("/etc/partition-manager/state.json")).get("phase") not in ("idle","done","failed"))' || {
            echo '分区维护未完成，已阻止升级' >&2
            return 74
        }
    fi
    # Verify the running root belongs to the selected disk before leaving userspace.
    local devno
    devno="$(cat /sys/class/block/"$rootdev"/dev)" || return 74
    awk -v dev="$devno" '$3==dev && ($5=="/" || $5=="/rom") {found=1} END {exit !found}' /proc/self/mountinfo || {
        echo '无法确认系统根分区，已停止' >&2
        return 74
    }
    /usr/sbin/router-gpt check "/dev/$diskdev" "$1" || return 74
}

router_stop() {
    echo "升级停止：$*" >&2
    sync
    exit 1
}

platform_do_upgrade() {
    router_disk || router_stop "无法确定系统盘"
    sync
    # Keep disk and partition GUIDs, then point the new GRUB at the original p2.
    local id cfg
    id="$(/usr/sbin/router-gpt write "/dev/$diskdev" "$1")" || router_stop "分区保护或写入失败"
    [ "${#id}" = 36 ] || router_stop "读取 PARTUUID 失败"
    mkdir -p /tmp/router-efi
    mount -t vfat -o rw,noatime "/dev/$bootdev" /tmp/router-efi || router_stop "EFI 挂载失败"
    cfg=/tmp/router-efi/boot/grub/grub.cfg
    [ -f "$cfg" ] || cfg=/tmp/router-efi/grub/grub.cfg
    sed -i "s/PARTUUID=[a-fA-F0-9-]\\{36\\}/PARTUUID=$id/g" "$cfg" &&
        grep -Fq "root=PARTUUID=$id" "$cfg" || router_stop "GRUB 根分区校验失败"
    if [ -n "$UPGRADE_BACKUP" ]; then
        cp "$UPGRADE_BACKUP" "/tmp/router-efi/$BACKUP_FILE" || router_stop "配置备份写入失败"
    fi
    sync
    umount /tmp/router-efi || router_stop "EFI 卸载失败"
}
