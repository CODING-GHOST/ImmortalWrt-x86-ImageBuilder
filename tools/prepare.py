"""Prepare a local backup and stage a verified upgrade. Never flash automatically."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import subprocess
import tarfile
from io import BytesIO

from check_image import check, require, MIB

HERE = Path(__file__).resolve().parent
SSH = ['ssh', '-o', 'BatchMode=yes', '-o', 'StrictHostKeyChecking=yes',
       '-p', '22222', 'root@10.10.10.10']


def remote(cmd, **kw):
    return subprocess.run(SSH + [cmd], stdout=subprocess.PIPE, check=True, **kw).stdout


def validate(blob):
    with tarfile.open(fileobj=BytesIO(blob), mode='r:gz') as tar:
        files = {m.name: m for m in tar}
        require(len(files) == len(tar.getmembers()), '归档存在重复路径')
        for name, m in files.items():
            require(m.isfile() and not name.startswith('/') and '..' not in name.split('/'), '归档路径异常')
            if 'adguardhome' in name.lower():
                require(name == 'etc/AdGuardHome.yaml', '包含额外 AdGuardHome 数据')
        for name in ['etc/config/network', 'etc/config/dhcp', 'etc/config/firewall',
                     'etc/router-preserve', 'etc/router-root-entry', 'etc/AdGuardHome.yaml',
                     'etc/dropbear/authorized_keys']:
            require(name in files and files[name].size > 0, f'迁移包缺少 {name}')
        keys = tar.extractfile('etc/dropbear/authorized_keys').read()
        subprocess.run(['ssh-keygen', '-lf', '-'], input=keys, stdout=subprocess.DEVNULL, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('image', type=Path)
    parser.add_argument('sha256', help='本次可信构建的 64 位镜像 SHA-256')
    parser.add_argument('backup', type=Path, help='仓库外的新文件，禁止覆盖')
    args = parser.parse_args()
    os.umask(0o077)
    require(HERE.parent not in args.backup.resolve().parents, '备份必须保存在仓库外')
    with args.image.open('rb') as f:
        digest = hashlib.sha256()
        for chunk in iter(lambda: f.read(MIB), b''):
            digest.update(chunk)
    require(digest.hexdigest() == args.sha256.lower(), '镜像摘要错误')
    free = check(args.image)
    precheck = (HERE / 'router-precheck.sh').read_bytes()
    remote("sh -s -- ''", input=precheck)
    blob = remote('sh -s', input=(HERE / 'router-backup.sh').read_bytes())
    validate(blob)
    with args.backup.open('xb') as out:
        out.write(blob)
    require(args.backup.read_bytes() == blob, '本地备份写入失败')
    print(f'本地已保存 {args.backup}，{len(blob)} 字节。请妥善保管。')
    require(len(blob) + 2*MIB <= free, '新 EFI 分区容纳不下迁移包及 2 MiB 余量')
    folder = remote('umask 077; mktemp -d /tmp/router-upgrade.XXXXXX').decode().strip()
    require(re.fullmatch(r'/tmp/router-upgrade\.[a-zA-Z0-9]+', folder), '错误的临时目录')
    print('路由器临时目录', folder)
    with args.image.open('rb') as f:
        remote(f'umask 077; cat > {folder}/firmware.img.gz', stdin=f)
    remote(f'umask 077; cat > {folder}/migration.tgz', input=blob)
    hashes = digest.hexdigest() + ' ' + hashlib.sha256(blob).hexdigest()
    remote(f'sh -s -- {folder} {hashes}', input=precheck)
    print('预检通过。尚未刷写。确认独立备份和本地控制台可用后，在路由器执行')
    print(f'sysupgrade -f {folder}/migration.tgz {folder}/firmware.img.gz')


if __name__ == '__main__':
    main()
