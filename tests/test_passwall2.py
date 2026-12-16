import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class PassWall2(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.template = self.root / 'usr/share/passwall2/0_default_config'
        self.template.parent.mkdir(parents=True)
        self.template.write_text("""config global
    option enabled '0'
config shunt_rules 'China'
    option remarks 'old'
config shunt_rules 'Iran'
    option remarks 'Iran'
config nodes 'examplenode'
    option protocol 'socks'
config nodes 'rulenode'
    option protocol '_shunt'
    option default_node 'examplenode'
""")
        loader = self.root / 'lib/ld-musl-x86_64.so.1'
        loader.parent.mkdir()
        loader.write_text("""#!/bin/sh
while [ "$#" -gt 0 ]; do
    case "$1" in
        -input) data=$2 ;;
        -list) list=$2 ;;
        -output) out=$2 ;;
    esac
    shift
done
grep -Fx "$list" "$data" > "$out"
""")
        loader.chmod(0o755)
        (self.root / 'GeoIP.dat').write_text('cn\n')
        self.site = self.root / 'GeoSite.dat'
        self.site.write_text('category-games@cn category-games openai google github '
                             'telegram netflix microsoft gfw cn'.replace(' ', '\n') + '\n')
        (self.root / 'Makefile').write_text(
            'TOPDIR := $(REPO)\nTARGET_DIR := $(CURDIR)\n'
            'image:\n\t$(MAKE) -s prepare_rootfs\n'
            'prepare_rootfs:\n\ttest -f "$(PASSWALL2_CHECKED)"\n')

    def build(self):
        env = dict(os.environ, REPO=str(ROOT), PASSWALL2_CHECKED=str(self.root / 'checked'),
                   PASSWALL2_GEO=str(self.root), HOMEPROXY_CHECKED='')
        cmd = ['bash', str(ROOT / 'shell/make-image.sh')]
        result = subprocess.run(cmd, cwd=self.root, env=env, capture_output=True)
        self.assertFalse((self.root / 'GNUmakefile').is_symlink())
        return result

    def test_template_and_preserved_config(self):
        config = self.root / 'etc/config/passwall2'
        config.parent.mkdir(parents=True)
        config.write_text("config shunt_rules 'Custom'\n")
        result = self.build()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(config.read_text(), "config shunt_rules 'Custom'\n")
        data = self.template.read_text()
        self.assertEqual(re.findall(r"config shunt_rules '(.+)'", data),
                         'DirectGame ProxyGame Direct GooglePlay Netflix OpenAI Proxy Google '
                         'GitHub Telegram Microsoft GFW China QUIC UDP Iran'.split())
        self.assertIn("option enabled '0'", data)
        for name in ('default_node', 'DirectGame', 'Direct', 'China'):
            self.assertIn(f"option {name} '_direct'", data)
        for name in ('ProxyGame', 'GooglePlay', 'Netflix', 'OpenAI', 'Proxy',
                     'Google', 'GitHub', 'Telegram', 'GFW'):
            self.assertIn(f"option {name} 'examplenode'", data)
        sections = re.split(r"config shunt_rules '(.+)'", data)
        rules = dict(zip(sections[1::2], sections[2::2]))
        for name, value in [('DirectGame', '45.121.184.0/24'), ('ProxyGame', 'domain:steamcommunity.com'),
                            ('Direct', '223.5.5.5'), ('GooglePlay', 'domain:googleapis.cn'),
                            ('Proxy', '2606:4700:4700::1111'), ('GFW', 'geosite:gfw')]:
            self.assertIn(value, rules[name])
        self.assertNotRegex(data, r'option (QUIC|UDP|Microsoft) ')
        self.assertEqual((self.root / 'usr/share/v2ray/geosite.dat').read_bytes(),
                         self.site.read_bytes())

    def test_grouped_snapshot_template(self):
        grouped = ''.join(f"config shunt_rules '{name}'\n    option group 'CN'\n"
                          for name in ['DirectFront', 'ProxyFront', 'DirectGame', 'ProxyGame', 'CN'])
        self.template.write_text(self.template.read_text().replace(
            "config shunt_rules 'China'\n    option remarks 'old'\n", grouped
        ).replace("option protocol '_shunt'", "option protocol '_shunt'\n    option shunt_group 'CN'"))
        result = self.build()
        self.assertEqual(result.returncode, 0, result.stderr)
        data = self.template.read_text()
        self.assertEqual(data.count("option group 'CN'"), 15)
        self.assertEqual(data.count("config shunt_rules 'DirectGame'"), 1)
        self.assertNotIn("config shunt_rules 'DirectFront'", data)
        self.assertIn("config shunt_rules 'Iran'", data)
        self.assertIn("option default_node '_direct'", data)

    def test_missing_gfw(self):
        self.site.write_text(self.site.read_text().replace('gfw\n', ''))
        before = self.template.read_bytes()
        self.assertNotEqual(self.build().returncode, 0)
        self.assertEqual(before, self.template.read_bytes())
        self.assertFalse((self.root / 'checked').exists())

    def test_unknown_template(self):
        self.template.write_text("config global\n")
        self.assertNotEqual(self.build().returncode, 0)
