import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class HomeProxy(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.client = self.root / 'etc/homeproxy/scripts/generate_client.uc'
        self.client.parent.mkdir(parents=True)
        self.client.write_text("action: 'hijack-dns'\naction: 'sniff'\n")
        self.client.with_name('migrate_config.uc').write_text('// upstream migration\n')
        for path in ['etc/config/homeproxy', 'www/luci-static/resources/view/homeproxy/client.js']:
            file = self.root / path
            file.parent.mkdir(parents=True)
            file.write_text('unchanged\n')
        # OpenWrt runs every dependency check with the first parsed makefile.
        (self.root / 'prereq.mk').write_text(
            'prereq:\n\t$(MAKE) -f $(firstword $(MAKEFILE_LIST)) check-coreutils\n'
            'check-coreutils:\n\t@command -v true\n')
        (self.root / 'Makefile').write_text(
            'TOPDIR := $(REPO)\nTARGET_DIR := $(CURDIR)\n'
            'image:\n\t(unset MAKEFLAGS; $(MAKE) -s _call_image)\n'
            '_call_image:\n\t$(MAKE) -s -f prereq.mk prereq\n\t$(MAKE) -s prepare_rootfs\n'
            'prepare_rootfs:\n\ttest -f "$(HOMEPROXY_CHECKED)"\n')

    def build(self, hook=True):
        env = dict(os.environ, REPO=str(ROOT), HOMEPROXY_CHECKED=str(self.root / 'checked'),
                   PASSWALL2_CHECKED='')
        cmd = ['bash', str(ROOT / 'shell/make-image.sh')]
        result = subprocess.run(cmd if hook else ['make', 'image'], cwd=self.root, env=env, capture_output=True)
        self.assertFalse((self.root / 'GNUmakefile').is_symlink())
        return result

    def test_already_fixed(self):
        before = self.client.read_bytes()
        result = self.build()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.client.read_bytes(), before)

    def test_unknown_legacy_package_is_untouched(self):
        data = 'sniff_override_destination: true\n'
        self.client.write_text(data)
        self.assertNotEqual(self.build().returncode, 0)
        self.assertEqual(self.client.read_text(), data)
        self.assertFalse((self.root / 'checked').exists())

    def test_comment_is_not_an_active_sniff_rule(self):
        self.client.write_text("action: 'hijack-dns'\n * action: 'sniff'\n")
        self.assertNotEqual(self.build().returncode, 0)

    def test_missing_hook(self):
        self.assertNotEqual(self.build(hook=False).returncode, 0)
