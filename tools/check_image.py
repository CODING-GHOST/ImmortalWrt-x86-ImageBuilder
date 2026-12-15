"""Validate the actual x86 EFI image, including the space for sysupgrade.tgz."""
import argparse
import gzip
from pathlib import Path
import struct
import zlib

MIB = 1024 * 1024


def require(ok, message):
    if not ok:
        raise ValueError(message)


def layout(header, root_mib, efi_mib=32):
    require(header[510:512] == b'\x55\xaa' and header[512:520] == b'EFI PART', '需要 EFI/GPT 镜像')
    gpt = bytearray(header[512:604])
    crc = struct.unpack_from('<I', gpt, 16)[0]
    gpt[16:20] = bytes(4)
    require(struct.unpack_from('<I', gpt, 12)[0] == 92 and zlib.crc32(gpt) == crc, 'GPT 头校验失败')
    lba, count, size, expected = struct.unpack_from('<QIII', gpt, 72)
    table = header[1024:17408]
    require((lba, count, size) == (2, 128, 128) and zlib.crc32(table) == expected, 'GPT 分区表校验失败')
    parts = {}
    for i in range(count):
        entry = table[i*size:(i+1)*size]
        if any(entry[:16]):
            first, last = struct.unpack_from('<QQ', entry, 32)
            parts[i+1] = (first, last-first+1)
    require(parts == {1: (512, efi_mib*2048), 2: (512+efi_mib*2048, root_mib*2048), 128: (34, 478)},
            f'镜像分区不匹配，禁止升级: {parts}')
    return parts


def free_bytes(boot):
    # gen_image_generic.sh 使用 FAT。按实际分配表计数，不使用旧 /boot 的空间。
    sector, cluster, reserved, copies, entries, total = struct.unpack_from('<HBHBHH', boot, 11)
    fat = struct.unpack_from('<H', boot, 22)[0] or struct.unpack_from('<I', boot, 36)[0]
    total = total or struct.unpack_from('<I', boot, 32)[0]
    require(sector == 512 and cluster and fat and copies and total*sector <= len(boot), '无效的 EFI FAT 分区')
    clusters = (total - reserved - copies*fat - (entries*32+511)//512)//cluster
    width = 12 if clusters < 4085 else 16 if clusters < 65525 else 32
    data = boot[reserved*sector:(reserved+fat)*sector]
    require(clusters > 0 and (clusters+2)*width <= len(data)*8, 'FAT 长度错误')
    def empty(n):
        pos = n*width//8
        word = int.from_bytes(data[pos:pos+(width+7)//8], 'little')
        return ((word >> (n*width % 8)) & ((1 << min(width, 28))-1)) == 0
    return sum(empty(i) for i in range(2, clusters+2))*sector*cluster


def partition_markdown(parts, space):
    roles = {128: '引导保留区', 1: 'EFI 启动分区（FAT）', 2: '系统根分区（ext4）'}
    lines = [
        '### 固件镜像分区表（GPT）',
        '',
        '每个逻辑扇区为 512 字节。按磁盘位置排列，结束扇区包含在分区内。',
        '',
        '| 分区 | 用途 | 起始扇区 | 结束扇区 | 扇区数 | 容量 |',
        '| --- | --- | ---: | ---: | ---: | ---: |',
    ]
    for number, (start, count) in sorted(parts.items(), key=lambda item: item[1][0]):
        size = f'{count // 2048} MiB' if count % 2048 == 0 else f'{count / 2:g} KiB'
        lines.append(f'| p{number} | {roles[number]} | {start} | {start + count - 1} | {count} | {size} |')
    lines += [
        '',
        f'镜像内 EFI 分区剩余 {space / MIB:.2f} MiB。升级前请核对目标盘的分区边界。',
        '本表只列出镜像内的分区，不含设备已有的 NAS 数据分区。使用安装器 ISO 会覆盖目标盘。',
        '',
    ]
    return '\n'.join(lines)


def check(path, root_mib=2048, efi_mib=32, require_guard=False, partition_report=None):
    with gzip.open(path, 'rb') as image:
        parts = layout(image.read(17408), root_mib, efi_mib)
        image.seek(512*512)
        boot = image.read(efi_mib*MIB)
        require(len(boot) == efi_mib*MIB, 'EFI 分区不完整')
        space = free_bytes(boot)
        require(space >= 8*MIB, 'EFI 可用空间小于 8 MiB')
        require(image.read(1082)[1080:1082] == b'\x53\xef', '缺少 ext 文件系统')
        # 本项目是未压缩的 ext4。排除尺寸相同但没有迁移逻辑的旧镜像。
        needed = {b'/etc/router-root-entry', b'adguardhome.config.config_file=',
                  b'router-preserve', b'router-healthcheck.sh', b'/etc/dropbear/authorized_keys',
                  b'/etc/init.d/dropbear enable', b'/etc/init.d/sshd disable', b'.PasswordAuth=off'}
        if require_guard:
            needed.update({b'router-gpt:', b'guardPartitions', b'/tmp/router-loss.grant',
                           b'router_disk()', b'router.upgrade', b'partition.manager',
                           b'/usr/lib/partition-manager/manager.py', b'luci-app-partition-manager',
                           b'admin/status/btop', b'ccc.btop', b'luci-app-btop',
                           b'admin/system/ota', b'github.sysupgrade', b'luci-app-github-sysupgrade',
                           b'admin/vpn/strongswan-manager', b'strongswan.manager',
                           b'luci-app-strongswan-manager', b'luci-app-ipsec-vpnd'})
        tail = b''
        for chunk in iter(lambda: image.read(MIB), b''):
            if needed:
                block = tail + chunk
                needed = {key for key in needed if key not in block}
                tail = block[-64:]
        require(not needed, f'缺少迁移脚本特征: {needed}')
        require(image.tell() >= parts[2][0]*512 + root_mib*MIB, '根分区不完整')
    if partition_report is not None:
        Path(partition_report).write_text(partition_markdown(parts, space), encoding='utf-8')
    return space


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('image')
    parser.add_argument('--root-mib', type=int, default=2048)
    parser.add_argument('--efi-mib', type=int, default=32)
    parser.add_argument('--require-guard', action='store_true')
    parser.add_argument('--partition-report', type=Path, help='将校验后的 GPT 分区表写入 Markdown 文件')
    args = parser.parse_args()
    print('EFI 可用字节', check(args.image, args.root_mib, args.efi_mib, args.require_guard, args.partition_report))
