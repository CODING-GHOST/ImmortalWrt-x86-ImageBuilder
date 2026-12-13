import gzip
import json
from pathlib import Path
import runpy
import struct
import subprocess
import sys
import tempfile
import time
import unittest
import zlib

from tools.check_image import layout

ROOT = Path(__file__).resolve().parents[1]
MIB = 1 << 20


def gpt(efi, root, data=0, sectors=None):
    first = 512 + efi*2048
    end = first + root*2048
    n = sectors or end+33
    table = bytearray(16384)
    entries = [(1,512,first-1),(2,first,end-1),(128,34,511)]
    if data:
        entries += [(3,data,n-4097),(4,n-4096,n-34)]
    for i,start,last in entries:
        struct.pack_into('<16s16sQQ',table,(i-1)*128,b'T',bytes([i]),start,last)
    def header(pos,other,lba):
        h=bytearray(512)
        struct.pack_into('<8sIIIIQQQQ16sQIII',h,0,b'EFI PART',65536,92,0,0,pos,other,34,n-34,
                         b'disk',lba,128,128,zlib.crc32(table))
        struct.pack_into('<I',h,16,zlib.crc32(h[:92]))
        return h
    mbr = bytearray(512)
    mbr[:2]=b'\xebH'
    mbr[510:]=b'\x55\xaa'
    return mbr+header(1,n-1,2)+table, table+header(n-1,1,n-33)


class Guard(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        work=tempfile.TemporaryDirectory()
        cls.addClassCleanup(work.cleanup)
        cls.d=Path(work.name)
        cls.grant=cls.d/'grant'
        cls.exe=cls.d/'guard'
        flags=[]
        if sys.platform=='darwin':
            ssl=subprocess.check_output(['brew','--prefix','openssl@3'],text=True).strip()
            flags=['-I'+ssl+'/include','-L'+ssl+'/lib']
        subprocess.run(['cc','-Wall','-Wextra','-Werror','-O2','-DTEST_DISK',
                        '-DGRANT="'+str(cls.grant)+'"',*flags,ROOT/'tools/router-gpt.c',
                        '-o',cls.exe,'-lz','-lcrypto'], check=True)
        cls.image=cls.d/'test.gz'
        cls.disk=cls.d/'disk'

    def setUp(self):
        self.grant.unlink(missing_ok=True)
        self.n=160*2048
        self.start=140*2048
        self.init_disk()
        self.make_image(128,4)

    def make_image(self,efi,root):
        h,tail=gpt(efi,root)
        with gzip.open(self.image,'wb',compresslevel=1) as f:
            f.write(h+bytes(512*512-len(h)))
            fat=bytearray(MIB)
            fat[54:57]=b'FAT'
            fat[510:512]=b'\x55\xaa'
            f.write(fat)
            for _ in range(efi-1):
                f.write(bytes(MIB))
            fs=bytearray(MIB)
            fs[1080:1082]=b'\x53\xef'
            f.write(fs)
            for _ in range(root-1):
                f.write(bytes(MIB))
            f.write(tail)
        with self.image.open('ab') as f:
            f.write(b'fwtool metadata')

    def init_disk(self):
        self.h,self.tail=gpt(32,2,self.start,self.n)
        with self.disk.open('wb') as f:
            f.write(self.h)
            f.seek(self.start*512)
            f.write(b'NAS')
            f.seek((self.n-4096)*512)
            f.write(b'other')
            f.seek(-len(self.tail)+self.n*512)
            f.write(self.tail)

    def call(self,mode,ok=True):
        r=subprocess.run([self.exe,mode,self.disk,self.image],capture_output=True,text=True)
        self.assertEqual(r.returncode==0,ok,r.stderr)
        return json.loads(r.stdout) if mode=='status' and ok else None

    def test_growth_and_unchanged(self):
        self.assertEqual(self.call('status')['loss'],0)
        self.call('write')
        self.call('check')
        with self.disk.open('rb') as f:
            header=f.read(len(self.h))
            self.assertEqual(header[1280:],self.h[1280:])
            self.assertEqual(struct.unpack_from('<Q',header,1184)[0],512+128*2048)
            f.seek(self.start*512)
            self.assertEqual(f.read(3),b'NAS')
        self.call('write')
        with self.disk.open('rb') as f:
            self.assertEqual(f.read(len(header)),header)

    def test_collision_and_bound_grant(self):
        self.start=40*2048
        self.init_disk()
        result=self.call('status')
        self.assertEqual(result['loss'],1)
        self.assertEqual((result['efi'],result['root']), (128,4))
        self.assertEqual((result['oldEfi'],result['oldRoot']), (32*2048,2*2048))
        self.assertEqual(result['free'], self.start-512-34*2048)
        self.call('check',False)
        self.call('write',False)
        for key,ttl in [(result['key'],-1),('0'*64,120)]:
            self.grant.write_text(f'{key} {int(time.clock_gettime(time.CLOCK_MONOTONIC))+ttl}')
            self.grant.chmod(0o600)
            self.call('write',False)
        with self.disk.open('rb') as f:
            self.assertEqual(f.read(len(self.h)),self.h)
            f.seek(self.start*512)
            self.assertEqual(f.read(3),b'NAS')
        self.grant.write_text(result['key']+' '+str(int(time.clock_gettime(time.CLOCK_MONOTONIC))+120))
        self.call('check')
        self.call('write')
        self.assertFalse(self.grant.exists())
        self.assertEqual(self.call('status')['loss'],0)
        with self.disk.open('rb') as f:
            f.seek((self.n-4096)*512)
            self.assertEqual(f.read(5),b'other')

    def test_disk_too_small(self):
        self.make_image(160,4)
        self.assertTrue(self.call('status')['tooLarge'])
        self.call('write',False)

    def test_other_layout_cannot_reuse_grant(self):
        self.start=40*2048
        self.init_disk()
        key=self.call('status')['key']
        self.grant.write_text(key+' '+str(int(time.clock_gettime(time.CLOCK_MONOTONIC))+120))
        self.grant.chmod(0o600)
        self.start+=2048
        self.init_disk()
        self.call('check',False)
        self.call('write',False)

    def test_damage(self):
        with self.image.open('r+b') as f:
            f.truncate(self.image.stat().st_size//2)
        self.call('write',False)
        with self.disk.open('r+b') as f:
            f.seek(512*512+54)
            self.assertEqual(f.read(3),bytes(3))
            f.seek(-512,2)
            f.write(b'bad')
        self.call('status',False)

    def test_efi_and_root(self):
        h,_=gpt(128,4096)
        self.assertEqual(layout(h,4096,128)[2],(262656,8388608))
        with self.assertRaises(ValueError):
            layout(h,4096)

    def test_auth(self):
        plugin=runpy.run_path(str(ROOT/'files/usr/libexec/rpcd/router.upgrade'))
        handle=plugin['handle']
        handle.__globals__.update(GRANT=self.grant,authenticate=lambda p:p=='mock',
                                  inspect=lambda:{'loss':1,'key':'x'})
        request={'confirm':True,'password':'mock','key':'x'}
        for field,value in [('confirm',False),('key','other'),('password','invalid')]:
            self.assertFalse(handle('authorize',{**request,field:value})['ok'])
            self.assertFalse(self.grant.exists())
        self.assertTrue(handle('authorize',request)['ok'])
        self.assertFalse(self.grant.stat().st_mode & 0o077)
        handle('cancel',{})
        self.assertFalse(self.grant.exists())
