"""ue_files() must hand over .ucas beside .utoc, or an IoStore title's containers open with no data in them.

2026-12-06: FINAL FANTASY RESONANCE stopped mid-pack on
    FileNotFoundError: r"...\FFRS\Content\Paks\FFRS-Switch.ucas"
because ue_files() collected only .pak and .utoc. The .utoc holds the tables and the .ucas holds every byte of
payload (5.98 GB of it here), and uepak.py opens both, so a list with the .utoc and not its .ucas cannot work.
"""
import os
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(REPO / 'dm' / 'tools'))
sys.path.insert(0, str(REPO / 'scripts'))


def ue_files_from_the_packer():
    """nxn_pack.ue_files, imported without running the script's main()."""
    import importlib.util
    spec = importlib.util.spec_from_file_location('nxn_pack_ue', str(REPO / 'scripts' / 'nxn_pack.py'))
    mod = importlib.util.module_from_spec(spec)
    src = Path(spec.origin).read_text(encoding='utf-8')
    # Only the two functions this test needs: the script parses argv at import time.
    keep = []
    for name in ('def ue_files(', 'def romfs_source('):
        at = src.index(name)
        keep.append(src[at:src.index('\ndef ', at + 1) + 1])
    ns = {'os': os, 'sys': sys, 'Path': Path, 'TOOLS': REPO / 'dm' / 'tools'}
    exec('\n'.join(keep), ns)     # noqa: S102 - the test's own source, not user input
    return ns['ue_files']


class IoStoreFiles(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix='uefiles-'))
        paks = self.tmp / 'FFRS' / 'Content' / 'Paks'
        paks.mkdir(parents=True)
        for name, size in (('FFRS-Switch.pak', 4096), ('FFRS-Switch.utoc', 1024), ('FFRS-Switch.ucas', 8192),
                           ('global.utoc', 64), ('global.ucas', 128)):
            (paks / name).write_bytes(b'\0' * size)
        (paks / 'readme.txt').write_bytes(b'not a container')

    def tearDown(self):
        import shutil
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_the_ucas_beside_each_utoc_is_collected(self):
        got = {rel.replace('\\', '/'): size for _, rel, size in ue_files_from_the_packer()(str(self.tmp))}
        self.assertEqual(got, {
            'FFRS/Content/Paks/FFRS-Switch.pak': 4096,
            'FFRS/Content/Paks/FFRS-Switch.utoc': 1024,
            'FFRS/Content/Paks/FFRS-Switch.ucas': 8192,
            'FFRS/Content/Paks/global.utoc': 64,
            'FFRS/Content/Paks/global.ucas': 128,
        })

    def test_a_utoc_without_its_ucas_is_what_the_old_filter_returned(self):
        """The control: the same walk with the old suffix list misses exactly the two .ucas files."""
        got = {rel.replace('\\', '/') for _, rel, _ in ue_files_from_the_packer()(str(self.tmp))}
        old = {p for p in got if not p.endswith('.ucas')}
        self.assertEqual(len(got) - len(old), 2)
        self.assertIn('FFRS/Content/Paks/FFRS-Switch.ucas', got)


if __name__ == '__main__':
    unittest.main()
