import gzip
import io
import os
from pathlib import Path
import struct
import subprocess
import sys
import tarfile
import tempfile
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from check_image import check, free_bytes, layout, partition_markdown, MIB
from prepare import validate


def partition_table(boot_mib, root_mib=2048):
    h = bytearray(17408)
    h[510:520] = b'\x55\xaaEFI PART'
    struct.pack_into('<I', h, 524, 92)
    start = 512 + boot_mib*2048
    for i, a, b in [(1, 512, start-1), (2, start, start+root_mib*2048-1), (128, 34, 511)]:
        offset = 1024+(i-1)*128
        h[offset] = 1
        struct.pack_into('<QQ', h, offset+32, a, b)
    struct.pack_into('<QIII', h, 584, 2, 128, 128, zlib.crc32(h[1024:]))
    struct.pack_into('<I', h, 528, zlib.crc32(h[512:604]))
    return h


class Upgrade(unittest.TestCase):
    def test_release_partitions(self):
        for efi, root, start, end in [(32, 2048, 66048, 4260351), (128, 4096, 262656, 8651263)]:
            parts = layout(partition_table(efi, root), root, efi)
            report = partition_markdown(parts, 12*MIB)
            self.assertIn('| 34 | 511 | 478 | 239 KiB |', report)
            self.assertIn(f'| 512 | {start-1} | {efi*2048} | {efi} MiB |', report)
            self.assertIn(f'| {start} | {end} | {root*2048} | {root} MiB |', report)
            self.assertIn('12.00 MiB', report)
            self.assertNotIn('| p3 |', report)

    def test_layout(self):
        h = partition_table(32)
        self.assertEqual(layout(h, 2048)[2], (66048, 4194304))
        with self.assertRaises(ValueError):
            layout(partition_table(128), 2048)
        with self.assertRaises(ValueError):
            layout(h, 4096)
        h[1024] ^= 1
        with self.assertRaises(ValueError):
            layout(h, 2048)

    def test_fat(self):
        boot = bytearray(32*MIB)
        struct.pack_into('<HBHBHHxH', boot, 11, 512, 4, 4, 2, 512, 0, 64)
        struct.pack_into('<I', boot, 32, 65536)
        initial = free_bytes(boot)
        self.assertGreater(initial, 31*MIB)
        boot[4*512+4] = 1
        self.assertEqual(free_bytes(boot), initial-2048)

    def test_image(self):
        image = self.d/'test.img.gz'
        root = bytearray(MIB)
        root[1080:1082] = b'\x53\xef'
        def write():
            with gzip.open(image, 'wb', compresslevel=1) as out:
                h = partition_table(32, 1)
                out.write(h + bytes(512*512-len(h)))
                boot = bytearray(32*MIB)
                struct.pack_into('<HBHBHHxH', boot, 11, 512, 4, 4, 2, 512, 0, 64)
                struct.pack_into('<I', boot, 32, 65536)
                out.write(boot)
                out.write(root)
        write()
        report = self.d/'partitions.md'
        with self.assertRaisesRegex(ValueError, '缺少迁移'):
            check(image, 1, partition_report=report)
        self.assertFalse(report.exists())
        scripts = b''.join(p.read_bytes() for p in (ROOT/'files/etc').rglob('*') if p.is_file())
        root[4096:4096+len(scripts)] = scripts
        write()
        report.write_text('old')
        self.assertGreater(check(image, 1, partition_report=report), 8*MIB)
        self.assertIn('| 66048 | 68095 | 2048 | 1 MiB |', report.read_text())
        self.assertNotIn('old', report.read_text())

    def setUp(self):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        self.d = Path(d.name)
        for name in ['etc/config', 'etc/init.d', 'etc/ssh/sshd_config.d', 'etc/dropbear',
                     'etc/AdGuardHome/data', 'root/.ssh', 'sys/class/net/eth3', 'usr/bin', 'tmp']:
            (self.d/name).mkdir(parents=True, exist_ok=True)
        self.env = dict(os.environ, COPYFILE_DISABLE="1", PATH=str(self.d/'usr/bin')+':'+os.environ['PATH'])
        for name in ['chown', 'logger', 'AdGuardHome']:
            self.mock(name, 'exit 0')
        self.mock('uci', """echo "$@" >> calls
case "$*" in
 *network.wan.proto) echo pppoe ;;
 *network.lan.ipaddr) echo 10.10.10.10 ;;
 *dropbear.main.Port) echo 22222 ;;
esac""")

    def mock(self, name, body):
        path = self.d/'usr/bin'/name
        path.write_text('#!/bin/sh\n'+body+'\n')
        path.chmod(0o755)

    def run_script(self, name):
        script = (ROOT/name).read_text()
        if Path(name).name == '99-ssh.sh':
            for name in ['dropbear', 'sshd']:
                service = self.d/'etc/init.d'/name
                service.write_text('#!/bin/sh\necho "' + name + ' $*" >> calls\n')
                service.chmod(0o755)
        # Run against a temporary filesystem only. Preserve relative tar member names.
        import re
        script = re.sub(r'(?<![\w$}#])/(etc|sys|root|tmp|usr)/', str(self.d)+r'/\1/', script)
        return subprocess.run(['sh'], input=script.encode(), cwd=self.d, env=self.env,
                              stdout=subprocess.PIPE, check=True).stdout

    def assert_ssh_defaults(self):
        calls = (self.d/'calls').read_text().splitlines()
        for opt in ['enable=1', 'Port=22222', 'PasswordAuth=off', 'RootPasswordAuth=off']:
            self.assertIn('set dropbear.@dropbear[0].'+opt, calls)
        self.assertIn('commit dropbear', calls)
        self.assertIn('dropbear enable', calls)
        self.assertIn('sshd disable', calls)
        self.assertFalse(any('Interface=' in c or 'firewall' in c for c in calls))
        self.assertEqual((self.d/'etc/dropbear/authorized_keys').stat().st_mode & 0o777, 0o600)

    def test_ssh_imagebuilder(self):
        build = (ROOT/'x86-64/build.sh').read_text()
        self.assertIn('disabled_services="sshd turboacc"', build)
        self.assertIn('disabled_services="sshd"', build)
        self.assertIn('dropbear openssh-server openssh-sftp-server', build)
        self.assertNotIn('disabled_services="dropbear', build)
        self.assertIn('DISABLED_SERVICES="$disabled_services"', build)

    def test_ssh_clean_install(self):
        self.mock('uci', 'echo "$@" >> calls\nif [ "$1" = -q ]; then exit 1; fi')
        self.run_script('files/etc/uci-defaults/99-ssh.sh')
        self.assertIn('set dropbear.main=dropbear', (self.d/'calls').read_text())
        self.assertEqual((self.d/'etc/dropbear/authorized_keys').read_bytes(), b'')
        self.assert_ssh_defaults()

    def test_ssh_keep_luci_keys(self):
        keys = self.d/'etc/dropbear/authorized_keys'
        (self.d/'root/.ssh/authorized_keys').write_text('old-key')
        for existing in ['luci-key', '']:
            keys.write_text(existing)
            self.run_script('files/etc/uci-defaults/99-ssh.sh')
            self.assertEqual(keys.read_text(), existing)
        self.assert_ssh_defaults()

    def test_migration(self):
        (self.d/'etc/router-preserve').write_text('marker')
        (self.d/'root/.ssh/authorized_keys').write_text('test-key')
        self.run_script('files/etc/uci-defaults/99-custom.sh')
        self.assertFalse((self.d/'calls').exists())
        self.run_script('files/etc/uci-defaults/99-ssh.sh')
        self.assertEqual((self.d/'etc/dropbear/authorized_keys').read_text(), 'test-key')
        self.assert_ssh_defaults()
        orig = self.d/'etc/AdGuardHome.yaml'
        orig.write_text('dns: {}')
        service = self.d/'etc/init.d/adguardhome'
        service.write_text('#!/bin/sh\nexit 0\n')
        service.chmod(0o755)
        self.run_script('files/etc/uci-defaults/99-migrate-adguardhome.sh')
        self.assertEqual((self.d/'etc/adguardhome/adguardhome.yaml').read_text(), 'dns: {}')
        self.assertFalse(orig.exists())
        self.assertIn('adguardhome.config.enabled=1', (self.d/'calls').read_text())
        (self.d/'etc/shadow').write_text('root::1::::::\nadguardhome:!:1::::::\n')
        (self.d/'etc/router-root-entry').write_text('root:hash:1::::::\n')
        self.run_script('files/etc/uci-defaults/98-router-root.sh')
        self.assertEqual((self.d/'etc/shadow').read_text(), 'root:hash:1::::::\nadguardhome:!:1::::::\n')

    def test_backup(self):
        for file in ['config/network', 'config/dhcp', 'config/firewall', 'config/adguardhome',
                     'config/AdGuardHome', 'AdGuardHome/data/querylog.json', 'AdGuardHome.yaml']:
            (self.d/'etc'/file).write_text('fixture')
        (self.d/'etc/shadow').write_text('root:hash:1::::::\n')
        (self.d/'sys/class/net/eth3/address').write_text('00:11:22:33:44:55')
        subprocess.run(['ssh-keygen', '-q', '-t', 'ed25519', '-N', '', '-f', str(self.d/'test')], check=True)
        (self.d/'etc/dropbear/authorized_keys').write_bytes((self.d/'test.pub').read_bytes())
        (self.d/'root/.ssh/authorized_keys').write_text('inactive-key')
        self.mock('sysupgrade', 'find "'+str(self.d)+'/etc" -type f')
        # Absolute mock source paths must not be used as archive paths.
        s = (ROOT/'tools/router-backup.sh').read_text()
        s = s.replace('cp -p "$file" "$dest$file"', 'cp -p "$file" "$dest${file#'+str(self.d)+'}"')
        s = s.replace('"$dest${file%/*}"','"$dest/etc/config"')
        (self.d/'backup.sh').write_text(s)
        blob = self.run_script(self.d/'backup.sh')
        validate(blob)
        with tarfile.open(fileobj=io.BytesIO(blob)) as archive:
            self.assertEqual(archive.extractfile('etc/dropbear/authorized_keys').read(), (self.d/'test.pub').read_bytes())
            self.assertNotIn('root/.ssh/authorized_keys', archive.getnames())
            self.assertEqual([n for n in archive.getnames() if 'adguard' in n.lower()], ['etc/AdGuardHome.yaml'])
