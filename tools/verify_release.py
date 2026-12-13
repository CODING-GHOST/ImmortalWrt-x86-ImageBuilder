"""Fail closed before publishing an immutable GitHub release."""
import hashlib
import json
import os
from pathlib import Path
import sys

IMAGES = ('immortalwrt-x86-64-generic-ext4-combined-efi.img.gz', 'custom-installer-x86_64.iso')


def digest(path):
    sha = hashlib.sha256()
    with path.open('rb') as src:
        for chunk in iter(lambda: src.read(1024 * 1024), b''):
            sha.update(chunk)
    return sha.hexdigest()


def verify(release, tag, commit, directory):
    if (release['draft'] is not True or release['tag_name'] != tag
            or release['target_commitish'] != commit):
        raise ValueError('草稿状态、标签或构建提交不符，停止发布')
    assets = {a['name']: a for a in release['assets']}
    expected = {image + suffix for image in IMAGES for suffix in ('', '.sha256')}
    if set(assets) != expected or len(release['assets']) != len(expected):
        raise ValueError('草稿必须包含两个镜像及各自的 SHA-256 文件')
    for name, asset in assets.items():
        path = directory / name
        if (asset['state'] != 'uploaded' or not asset['size'] or asset['size'] != path.stat().st_size
                or asset.get('digest') != 'sha256:' + digest(path)):
            raise ValueError(f'{name} 上传未完成、大小或摘要不符')
    for image in IMAGES:
        checksum = (directory / (image + '.sha256')).read_text().strip()
        sha = assets[image]['digest'].split(':', 1)[1]
        if checksum not in (f'{sha}  {image}', f'{sha} *{image}'):
            raise ValueError(f'{image} 与校验文件不符')


if __name__ == '__main__':
    verify(json.load(sys.stdin), os.environ['RELEASE_TAG'], os.environ['GITHUB_SHA'], Path('dist'))
    print('已核实发布草稿和 4 个附件')
