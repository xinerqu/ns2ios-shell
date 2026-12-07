"""A GL library is a folder, and packing the same game twice must not refuse the folder the first run left.

Why: a GL package has no _b.metallib, so shader_library() copies the library folder in as it stands (msl/gl holds
the table and the MSL sources). A one-game package's data folder lives on beside the IPA, so a second run finds
b-<chain>/ already there and copytree raised FileExistsError (WinError 183) after the image was written: Balatro's
2026-12-08 run died in step_assemble with the data folder half-filled.
"""
import importlib.util
import pathlib
import tempfile
import unittest

REPO = pathlib.Path(__file__).resolve().parents[2]      # scripts/tests/ -> the repository root
_spec = importlib.util.spec_from_file_location('nxn_pack', REPO / 'scripts' / 'nxn_pack.py')
nxn = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(nxn)

CHAIN = '000000000000'
LIB = 'b-' + CHAIN


def gl_library(root):
    """What step_gl_shaders() leaves behind, and nothing a .img can be built from (no _b.metallib)."""
    lib = root / LIB
    (lib / 'gl' / 'src').mkdir(parents=True)
    (lib / 'inputs.tsv').write_text('game\t0100CD801CE5E000\n', encoding='utf-8')
    (lib / 'gl' / 'gl_shaders.tsv').write_text(
        '# GL shader ABI 5\nabcd1234abcd1234\tvert\tr:-1:0\tglyph\n', encoding='utf-8')
    (lib / 'gl' / 'src' / 'abcd1234abcd1234_v.metal').write_text('// vertex\n', encoding='utf-8')
    return lib


class GlLibrary(unittest.TestCase):
    def test_the_folder_is_copied_where_the_app_reads_it(self):
        with tempfile.TemporaryDirectory() as t:
            root = pathlib.Path(t)
            data = root / 'game_data'
            lib = gl_library(root / 'build')
            self.assertEqual(nxn.shader_library(lib, data, into=''), 0)   # 0: no compiled library, a folder
            copy = data / LIB
            self.assertTrue((copy / 'gl' / 'gl_shaders.tsv').is_file())
            self.assertTrue((copy / 'gl' / 'src' / 'abcd1234abcd1234_v.metal').is_file())
            self.assertTrue((copy / 'inputs.tsv').is_file())
            self.assertFalse((data / (LIB + '.img')).exists())            # a folder, not an image

    def test_a_second_run_replaces_the_copy_instead_of_failing(self):
        with tempfile.TemporaryDirectory() as t:
            root = pathlib.Path(t)
            data = root / 'game_data'
            lib = gl_library(root / 'build')
            nxn.shader_library(lib, data, into='')
            stale = data / LIB / 'left-by-the-first-run.txt'
            stale.write_text('gone after the second run\n', encoding='utf-8')
            nxn.shader_library(lib, data, into='')                        # used to raise FileExistsError here
            self.assertFalse(stale.exists())
            self.assertTrue((data / LIB / 'gl' / 'gl_shaders.tsv').is_file())

    def test_the_app_tree_is_still_the_default_place(self):
        with tempfile.TemporaryDirectory() as t:
            root = pathlib.Path(t)
            app = root / 'DmIOS.app'
            nxn.shader_library(gl_library(root / 'build'), app)
            self.assertTrue((app / 'msl' / LIB / 'gl' / 'gl_shaders.tsv').is_file())


if __name__ == '__main__':
    unittest.main()
