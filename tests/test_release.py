import hashlib
from pathlib import Path
import tempfile
import unittest

from tools.verify_release import IMAGES, verify


class Release(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.dist = Path(temp.name)
        self.release = dict(draft=True, tag_name='test', target_commitish='abc', assets=[])
        for image, mode in zip(IMAGES, (' *', '  ')):
            data = image.encode()
            checksum = hashlib.sha256(data).hexdigest() + mode + image + '\n'
            for name, content in [(image, data), (image+'.sha256', checksum.encode())]:
                (self.dist/name).write_bytes(content)
                self.release['assets'].append(dict(name=name, state='uploaded', size=len(content),
                                                   digest='sha256:'+hashlib.sha256(content).hexdigest()))

    def test_complete_draft(self):
        verify(self.release, 'test', 'abc', self.dist)

    def test_incomplete_or_published(self):
        for change in [dict(draft=False), dict(tag_name='other'), dict(target_commitish='old'),
                       dict(assets=self.release['assets'][:-1])]:
            with self.assertRaises(ValueError):
                verify({**self.release, **change}, 'test', 'abc', self.dist)

    def test_interrupted_or_corrupt_upload(self):
        for change in [dict(state='starter'), dict(size=0), dict(digest='sha256:bad')]:
            self.release['assets'][0].update(change)
            with self.assertRaises(ValueError):
                verify(self.release, 'test', 'abc', self.dist)
            self.release['assets'][0].update(state='uploaded', size=len(IMAGES[0]))
