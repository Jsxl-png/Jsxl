#!/usr/bin/env python3
"""Negative tests for the production artifact parser, including under python -O."""
import importlib.util,io,pathlib,struct,tarfile,unittest
spec=importlib.util.spec_from_file_location('checker',pathlib.Path(__file__).with_name('check-package.py'))
c=importlib.util.module_from_spec(spec);spec.loader.exec_module(c)

def thin(version=0xf0000,signature=True):
    commands=struct.pack('<6I',0x32,24,2,version,0x100000,0)
    if signature:commands+=struct.pack('<4I',0x1d,16,32+len(commands)+16,4)
    return struct.pack('<8I',0xfeedfacf,0x100000c,0,6,2 if signature else 1,len(commands),0,0)+commands+(b'test' if signature else b'')

def tar(name='Library/example',uid=0,mode=0o644,kind=tarfile.REGTYPE):
    b=io.BytesIO()
    with tarfile.open(fileobj=b,mode='w:gz') as t:
        m=tarfile.TarInfo(name);m.uid=m.gid=uid;m.mode=mode;m.type=kind
        data=b'data';m.size=len(data) if kind==tarfile.REGTYPE else 0;m.linkname='/etc'
        t.addfile(m,io.BytesIO(data) if m.size else None)
    return b.getvalue()

class ArchiveChecks(unittest.TestCase):
    def test_not_ar(self):
        with self.assertRaises(ValueError):c.ar_members(b'bad')
    def test_truncated_ar(self):
        with self.assertRaises(ValueError):c.ar_members(b'!<arch>\nshort')
    def test_safe_tar(self):self.assertEqual(c.tar_members(tar()),{'Library/example':b'data'})
    def test_tar_traversal(self):
        with self.assertRaises(ValueError):c.tar_members(tar('../etc/passwd'))
    def test_tar_absolute(self):
        with self.assertRaises(ValueError):c.tar_members(tar('/etc/passwd'))
    def test_tar_symlink(self):
        with self.assertRaises(ValueError):c.tar_members(tar(kind=tarfile.SYMTYPE))
    def test_tar_hardlink(self):
        with self.assertRaises(ValueError):c.tar_members(tar(kind=tarfile.LNKTYPE))
    def test_tar_owner(self):
        with self.assertRaises(ValueError):c.tar_members(tar(uid=501))
    def test_tar_writable(self):
        with self.assertRaises(ValueError):c.tar_members(tar(mode=0o666))
    def test_macho_object_rejected(self):
        b=bytearray(thin());struct.pack_into('<I',b,12,1)
        with self.assertRaises(ValueError):c.thin(bytes(b))
    def test_macho_valid_structural_fixture(self):self.assertEqual(c.thin(thin())['minimum_versions'],[0xf0000])
    def test_macho_new_minimum_rejected(self):
        with self.assertRaises(ValueError):c.thin(thin(0x100000))
    def test_macho_missing_signature_rejected(self):
        with self.assertRaises(ValueError):c.thin(thin(signature=False))
    def test_fat_bad_count(self):
        with self.assertRaises(ValueError):c.machos(b'\xca\xfe\xba\xbe'+struct.pack('>I',0))
    def test_macho_command_overrun(self):
        b=bytearray(thin());struct.pack_into('<I',b,36,0xffff)
        with self.assertRaises(ValueError):c.thin(bytes(b))
if __name__=='__main__':unittest.main(verbosity=2)
