"""uepak.job with a decoder: an Unreal pak whose shaders are Oodle-compressed, decoded while the archive is read.

This is the path FINAL FANTASY RESONANCE (IoStore libraries) and OCTOPATH TRAVELER 0 (a version 11 pak whose shaders are
Oodle) take on a machine with no Mac: tools/gamedec.exe answers the same protocol as the Mac host's DM_OODLE_SERVE
(OodleHost), so a decoder is passed in and every compressed shader is decoded before the archive is written -- no job file,
no host run afterwards. Synthetic data only: the decoder here is zlib behind the two Oodle magic bytes uepak records.
"""
from pathlib import Path
import os
import struct
import sys
import tempfile
import unittest
import zlib

REPO = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(REPO / 'dm/gfx/tools'))
import uepak


def fstr(s):
    b = s.encode() + b'\0'
    return struct.pack('<i', len(b)) + b


def entry(off, size, raw, meth, blocks, bsz):
    return (struct.pack('<qqqB', off, size, raw, meth) + bytes(20)
            + (struct.pack('<i', len(blocks)) + b''.join(struct.pack('<qq', s, e) for s, e in blocks) if meth else b'')
            + struct.pack('<BI', 0, bsz))


def pak(path, files, *, version=8):
    """Write (name, raw bytes, stored or a compression function) entries to a legacy pak."""
    body, index = b'', b''
    for name, data, comp in files:
        off = len(body)
        if comp:
            z = comp(data)
            head = len(entry(0, 0, 0, 1, [(0, 0)], 0))
            body += entry(off, len(z), len(data), 1, [(head, head + len(z))], 0x10000) + z
        else:
            body += entry(off, len(data), len(data), 0, [], 0) + data
        index += fstr(name) + entry(off, len(body) if comp else len(data), len(data), 1 if comp else 0,
                                    [(0, 0)] if comp else [], 0x10000 if comp else 0)
    index = fstr('../../../') + struct.pack('<i', len(files)) + index
    foot = bytes(16) + b'\0' + struct.pack('<IIQQ', uepak.PAK_MAGIC, version, len(body), len(index)) + bytes(20) + bytes(32 * 4)
    path.write_bytes(body + index + foot)


def oodle_stream(raw):
    """What stands in for an Oodle block: two bytes uepak leaves to the decoder, then zlib. Not an LZ4 block and not an
    LSLG record as stored, which is exactly why lz4_shaders gives up on it."""
    return b'\x8c\x0a' + zlib.compress(raw)


def archive2(payloads):
    """A version 2 shader code archive with no maps, no hashes and no indices: (raw bytes, stored or Oodle) in order."""
    code, entries = b'', b''
    for raw, stored in payloads:
        blob = raw if stored else oodle_stream(raw)
        entries += struct.pack('<QIIB', len(code), len(blob), len(raw), 0)
        code += blob
    return (struct.pack('<I', 2) + struct.pack('<I', 0) + struct.pack('<I', 0)
            + struct.pack('<I', 0) + struct.pack('<I', len(payloads)) + entries
            + struct.pack('<I', 0) + struct.pack('<I', 0) + code)


def oodle_decode(comp, n):
    assert comp[:2] == b'\x8c\x0a', comp[:2]
    out = zlib.decompress(comp[2:])
    assert len(out) == n, (len(out), n)
    return out


class OodleDecodedWhileRead(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(__import__('shutil').rmtree, self.tmp)
        self.shaders = [b'LSLG' + b'vertex shader' * 40, b'LSLG' + b'pixel shader' * 64]

    def build(self):
        name = 'Game/ShaderArchive-Game.ushaderbytecode'
        pak(self.tmp / 'game-Switch.pak', [(name, archive2([(self.shaders[0], True), (self.shaders[1], False)]), False)])
        return name

    def test_a_decoder_takes_every_compressed_shader_and_leaves_no_job(self):
        name = self.build()
        work, out = self.tmp / 'work', self.tmp / 'ue_shaders'
        calls = []

        def decode(comp, n):
            calls.append(n)
            return oodle_decode(comp, n)

        listing, queued = uepak.job(str(self.tmp), 'unused-main', str(work), decode=decode)
        self.assertEqual(queued, 0, 'the job must hold nothing: the decoder already answered')
        self.assertEqual(listing[0]['compression'], 'Oodle, decoded')
        self.assertEqual(calls, [len(self.shaders[1])])
        self.assertEqual(uepak.finish(str(work), str(out)), [Path(name).name])
        got = (out / Path(name).name).read_bytes()
        a = uepak.archive(got)
        self.assertEqual([raw for _, _, raw, _ in a['shaders']], [len(s) for s in self.shaders])
        self.assertEqual(got[a['code']:], b''.join(self.shaders), 'the archive holds the decoded bytes, shader for shader')

    def test_without_a_decoder_the_same_pak_is_queued_for_a_host_run(self):
        self.build()
        work = self.tmp / 'work'
        listing, queued = uepak.job(str(self.tmp), 'unused-main', str(work))
        self.assertEqual(queued, 1)
        self.assertEqual(listing[0]['compression'], 'Oodle')
        self.assertTrue((work / 'oodle.job').is_file())


# A stand-in for tools/gamedec.exe: the same DM_OODLE_SERVE protocol, zlib behind uepak's two Oodle bytes, and it writes the
# two arguments it was given to a file so the test can check the order the Unreal route passes them in.
FAKE_TOOL = '''import struct, sys, zlib
open(sys.argv[0] + ".args", "w").write("\\n".join(sys.argv[1:]))
i, o = sys.stdin.buffer, sys.stdout.buffer
while h := i.read(16):
    c, n = struct.unpack('<QQ', h); b = i.read(c)
    try: s = zlib.decompress(b[2:])
    except zlib.error: s = b''
    o.write(struct.pack('<Q', n if len(s) == n else 0) + (s if len(s) == n else b'')); o.flush()
'''


class OodleHostRunsTheTool(unittest.TestCase):
    """uepak.OodleHost(tool, game): the Unreal route's own decoder handle, over the wire protocol gamedec speaks."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(__import__('shutil').rmtree, self.tmp)
        self.script = self.tmp / 'tool.py'
        self.script.write_text(FAKE_TOOL)
        if os.name == 'nt':                       # CreateProcess runs a .cmd; it does not resolve associations for .py
            self.tool = self.tmp / 'tool.cmd'
            self.tool.write_text('@echo off\r\n"%s" "%s" %%*\r\n' % (sys.executable, self.script))
        else:
            self.tool = self.tmp / 'tool'
            self.tool.write_text('#!%s\n%s' % (sys.executable, FAKE_TOOL))
            self.tool.chmod(0o755)

    def test_the_tool_gets_the_folder_as_its_second_argument_and_answers_every_block(self):
        game = self.tmp / 'game'
        (game / 'ExeFS').mkdir(parents=True)
        (game / 'ExeFS' / 'main').write_bytes(b'NSO0')
        want = [b'LSLG' + b'shader' * 50, b'LSLG' + b'another' * 30]
        host = uepak.OodleHost(self.tool, game)
        try:
            got = [host(oodle_stream(w), len(w)) for w in want]
        finally:
            host.close()
        self.assertEqual(got, want)
        self.assertEqual(host.n, 2)
        args = Path(str(self.script) + '.args').read_text().split('\n')
        self.assertEqual([Path(a) for a in args], [game],
                         'the tool is handed the game folder and nothing else: that is what gamedec opens ExeFS/main in')

    def test_a_tool_that_exits_early_is_an_error_naming_it(self):
        script = self.tmp / 'gone.py'
        script.write_text('import sys; sys.stderr.write("no decoder in this game"); sys.exit(1)')
        if os.name == 'nt':
            tool = self.tmp / 'gone.cmd'
            tool.write_text('@echo off\r\n"%s" "%s" %%*\r\n' % (sys.executable, script))
        else:
            tool = self.tmp / 'gone'
            tool.write_text('#!%s\n%s' % (sys.executable, script.read_text()))
            tool.chmod(0o755)
        host = uepak.OodleHost(tool, self.tmp)
        try:
            with self.assertRaisesRegex(ValueError, 'own Oodle failed'):
                host(oodle_stream(b'x' * 100), 100)
        finally:
            host.close()


if __name__ == '__main__':
    unittest.main()
