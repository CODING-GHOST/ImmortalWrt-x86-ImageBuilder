"""Exercise concurrent archive pushes entirely against a temporary local remote."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / 'shell/archive-router-apks.sh'
WORKFLOW = '.github/workflows/build-x86-64-25.12.yml'
DIRS = ['packages/unishare', 'packages/turboacc', 'packages/kucat-config']
MANIFEST = 'packages/router-apks.sha256'


class Archive(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM='1',
                        GIT_AUTHOR_NAME='test', GIT_AUTHOR_EMAIL='test@example.invalid',
                        GIT_COMMITTER_NAME='test', GIT_COMMITTER_EMAIL='test@example.invalid',
                        ROUTER_APK_MANIFEST=MANIFEST, ROUTER_APK_CACHE_PATHS='\n'.join(DIRS))
        self.git('.', 'init', '--bare', '-b', 'main', 'remote')
        self.git('.', 'clone', 'remote', 'editor')
        editor = self.root/'editor'
        (editor/WORKFLOW).parent.mkdir(parents=True)
        shutil.copy(ROOT/WORKFLOW, editor/WORKFLOW)
        (editor/'shell').mkdir()
        (editor/'shell/build-router-apks.sh').write_text('original')
        self.publish()
        self.git('.', 'clone', '--depth=1', (self.root/'remote').as_uri(), 'runner')
        self.runner = self.root/'runner'
        self.base = self.git('runner', 'rev-parse', 'HEAD')
        for i, folder in enumerate(DIRS):
            d = self.runner/folder
            d.mkdir(parents=True)
            for j in range([3, 1, 2][i]):
                (d/f'package-{j}.apk').write_bytes(b'apk')
        (self.runner/MANIFEST).write_text('generated')
        (self.runner/'local.txt').write_text('do not push')
        self.git('runner', 'add', 'local.txt')

    def git(self, repo, *args):
        return subprocess.run(['git', *args], env=self.env, cwd=self.root/repo, check=True,
                              capture_output=True, text=True).stdout.strip()

    def publish(self):
        self.git('editor', 'add', '.')
        self.git('editor', 'commit', '-m', 'update')
        self.git('editor', 'push', 'origin', 'main')

    def archive(self, success=True):
        result = subprocess.run(['bash', str(SCRIPT)], env=self.env, cwd=self.runner,
                                capture_output=True, text=True, timeout=30)
        self.assertEqual(result.returncode == 0, success, result.stdout + result.stderr)
        self.assertEqual(self.git('runner', 'rev-parse', 'HEAD'), self.base)
        self.assertEqual(self.git('runner', 'diff', '--cached', '--name-only'), 'local.txt')
        return result.stdout

    def test_release_channel(self):
        output = self.root/'outputs'
        env = dict(self.env, GITHUB_SHA=self.base, GITHUB_OUTPUT=str(output),
                   GITHUB_REF='refs/heads/main', ROUTER_APK_MANIFEST='shell/archive/router-apks.sha256',
                   ROUTER_APK_CACHE_PATHS='shell/archive')
        def current():
            output.write_text('')
            subprocess.run(['bash', str(ROOT/'shell/check-release-inputs.sh')], cwd=self.runner,
                           env=env, capture_output=True, check=True)
            return output.read_text().strip()

        self.assertEqual(current(), 'current=true')
        editor = self.root/'editor'
        (editor/'README.md').write_text('docs')
        (editor/'shell/archive').mkdir()
        (editor/'shell/archive/router-apks.sha256').write_text('manifest')
        (editor/'shell/archive/test.apk').write_bytes(b'apk')
        self.publish()
        self.assertEqual(current(), 'current=true')
        env['GITHUB_REF'] = 'refs/heads/test'
        self.assertEqual(current(), 'current=false')
        env['GITHUB_REF'] = 'refs/heads/main'
        workflow = editor/WORKFLOW
        workflow.write_text(workflow.read_text().replace('LUCI_CCC_REF: ', 'LUCI_CCC_REF: updated-'))
        self.publish()
        self.assertEqual(current(), 'current=false')
        env['RELEASE_KERNEL'] = 'K618'
        self.assertEqual(current(), 'current=true')
        (workflow.parent/'release-x86-64.yml').write_text('shared installer changed')
        self.publish()
        self.assertEqual(current(), 'current=false')
        env['RELEASE_KERNEL'] = 'K612'
        self.assertEqual(current(), 'current=false')
        env['GITHUB_SHA'] = 'missing-commit'
        with self.assertRaises(subprocess.CalledProcessError):
            current()
        self.assertEqual(output.read_text(), '')

    def test_new_main_retry_and_duplicate(self):
        (self.root/'editor/README.md').write_text('manual')
        self.publish()
        # Simulate a second concurrent update between fetch and push.
        hook = self.runner/'.git/hooks/pre-push'
        hook.write_text('''#!/bin/sh
set -e
if [ ! -e ../raced ]; then
    touch ../raced
    unset GIT_INDEX_FILE GIT_DIR GIT_WORK_TREE GIT_PREFIX
    git -C ../editor commit --allow-empty -m race
    git -C ../editor push origin main
    exit 1
fi
''')
        hook.chmod(0o755)
        self.assertIn('2/4', self.archive())
        self.assertEqual(self.git('remote', 'show', 'main:README.md'), 'manual')
        self.assertEqual(self.git('remote', 'log', '-1', '--format=%s', 'main^'), 'race')
        files = self.git('remote', 'diff', '--name-only', 'main^', 'main').splitlines()
        self.assertEqual(len(files), 7)
        self.assertTrue(all(f.endswith('.apk') or f == MANIFEST for f in files))
        tip = self.git('remote', 'rev-parse', 'main')
        self.archive()
        self.assertEqual(self.git('remote', 'rev-parse', 'main'), tip)

    def test_sdk_change(self):
        (self.root/'editor/shell/build-router-apks.sh').write_text('changed')
        self.publish()
        self.assertIn('SDK 编译输入已变化', self.archive(False))

    def test_image_change(self):
        path = self.root/'editor'/WORKFLOW
        path.write_text(path.read_text().replace('sdk:x86-64', 'sdk:new'))
        self.publish()
        self.assertIn('SDK 编译输入已变化', self.archive(False))

    def test_remote_archive_conflict(self):
        path = self.root/'editor'/MANIFEST
        path.parent.mkdir()
        path.write_text('other')
        self.publish()
        self.assertIn('保留远端版本', self.archive(False))
        self.assertEqual(self.git('remote', 'show', 'main:'+MANIFEST), 'other')
