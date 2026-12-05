// The game's own decoder in a tool, for the offline shader tools (dm/gfx/tools/shader_split.py), on Windows, Linux and
// macOS alike.
//
// On a Mac the same decoder runs natively: dm/host/hle_oodle.c loads the game's ARM64 modules and calls the copy of Oodle
// (or LZ5) linked into main. This tool executes that same ARM64 code with Ryujinx's ARMeilleure
// (dm/third_party/ryujinx/src/ARMeilleure), so it needs no Mac and no Apple silicon, and the bytes it decodes are the same
// ones -- by construction, since it is the same function running.
//
// Usage, on the same protocol as the Mac host's DM_OODLE_SERVE mode (shader_split.py's oodle_ask starts it and feeds it
// over a pipe):
//   gamedec <game>                    DM_OODLE_SERVE=1: stdin takes requests, stdout answers them, and the tool exits when
//                                     stdin ends (exit 1 if a request failed)
//   gamedec --verify <game> <dir>     checks every block named by <dir>/index.tsv against <dir>/<n>.c and <dir>/<n>.r,
//                                     printing how many matched, and how long it took
//   gamedec --locate <game>           prints which decoder was found and where, then exits
//
// Request: u64 compressed length, u64 raw length (bit 63 = the legacy LZNA mode), then the compressed bytes.
// Answer:  u64 bytes decoded (0 for a failure), then those bytes.
//
// <game> is the extracted game folder: a directory holding ExeFS/main (the paths nxn_pack.py's working folder uses), or
// exefs/main, or an NSO file itself. The decoder is main's export LZ5_decompress_safe when it has one, else the
// OodleLZ_Decompress that Locate.cs finds.
using System;
using System.Diagnostics;
using System.IO;

namespace Nxnative.GameDec
{
    sealed class Decoder : IDisposable
    {
        public readonly string Name; public readonly ulong Off;
        readonly Guest _g; readonly int _kind; readonly Locate? _L; readonly ulong _scratch, _base; int _need;
        const ulong ScratchSize = 16 << 20;

        public Decoder(string game)
        {
            var m = Nso.Load(MainOf(game));
            _g = new Guest(m, 1ul << 30) { Trace = Environment.GetEnvironmentVariable("GAMEDEC_TRACE") == "1" };
            if (m.Exports.TryGetValue("LZ5_decompress_safe", out ulong lz5)) { _kind = 3; Off = lz5; Name = "LZ5_decompress_safe"; }
            else
            {
                _L = Locate.Run(m);
                Console.Error.WriteLine($"Oodle found: OodleLZ_Decompress main+{_L.Decompress:x} ({_L.NDecompress} candidate(s)), DecodeSome main+{_L.DecSome:x} ({_L.NDecSome}), MemorySizeNeeded main+{_L.Msn:x} ({_L.NMsn}), Create main+{_L.Create:x} ({_L.NCreate})");
                _kind = _L.Pick(out string why);
                if (_kind <= 0) throw new InvalidOperationException("no decoder of its own found in the game -- " + why);
                Console.Error.WriteLine("using " + why);
                Off = _kind == 1 ? _L.Decompress : _L.DecSome;
                Name = _kind == 1 ? "OodleLZ_Decompress" : "OodleLZDecoder_MemorySizeNeeded / Create / DecodeSome";
            }
            _scratch = _g.Alloc(ScratchSize, 64);
            _base = _g.Mark;
            Console.Error.WriteLine($"decoder: {Name} at main+{Off:x} (run by ARMeilleure; main imports {_g.Imports - _g.TakenAt.Count}, and the C runtime functions the decoder path reaches are implemented here{(_g.TakenAt.Count > 0 ? $"; took over main's own allocators: {string.Join(" / ", _g.TakenAt)}" : "")})");
        }

        // The NSO to run: the game folder's ExeFS/main (the extraction's own, not the rewritten module), exefs/main, a
        // folder holding main directly, or the file itself.
        static string MainOf(string game)
        {
            if (File.Exists(game)) return game;
            if (!Directory.Exists(game)) throw new DirectoryNotFoundException($"{game} is neither a file nor a directory");
            foreach (var rel in new[] { Path.Combine("ExeFS", "main"), Path.Combine("exefs", "main"), "main" })
            {
                var p = Path.Combine(game, rel);
                if (File.Exists(p)) return p;
            }
            if (File.Exists(Path.Combine(game, "main.patched.bin")))
                throw new InvalidOperationException($"{game} holds the rewritten module only: point this at the extracted game folder (ExeFS/main), not at the working folder's rewritten main");
            throw new FileNotFoundException($"no ExeFS/main (or exefs/main, or main) under {game}");
        }

        // One block: the decoded length, or -1 when the decoder refuses it.
        public long Run(ReadOnlySpan<byte> comp, Span<byte> raw, bool legacyLzna = false)
        {
            try
            {
                ulong c = _g.Alloc((ulong)Math.Max(comp.Length, 1)), r = _g.Alloc((ulong)raw.Length + 0x10000);
                _g.Write(c, comp);
                long got = _kind switch
                {
                    3 => comp.Length > int.MaxValue || raw.Length > int.MaxValue ? -1 : (int)(uint)_g.Call(Guest.Img + Off, c, r, (ulong)comp.Length, (ulong)raw.Length),
                    // fuzzSafe (0 for a legacy LZNA stream, which predates it), no CRC check, silent, single-threaded
                    1 => (long)_g.Call(Guest.Img + Off, c, (ulong)comp.Length, r, (ulong)raw.Length, legacyLzna ? 0ul : 1ul, 0, 0, 0, 0, 0, 0, _scratch, ScratchSize, 3),
                    _ => Api(c, comp.Length, r, raw.Length),
                };
                if (got == raw.Length) _g.Read(r, raw);
                return got;
            }
            finally { _g.Release(_base); }
        }

        // The Decoder trio, as dm/host/hle_oodle.c's lzd_run calls it: the work memory is asked for once with "neither the
        // compressor nor the raw length" (both -1), then every block makes its own decoder on top of it and drives
        // DecodeSome until the output is full.
        long Api(ulong c, long cl, ulong r, long rl)
        {
            if (_need == 0)
            {
                _need = (int)(uint)_g.Call(Guest.Img + _L!.Msn, unchecked((ulong)-1L), unchecked((ulong)-1L));
                Console.Error.WriteLine($"Oodle: MemorySizeNeeded(-1, -1) = {_need} bytes");
                if (_need <= 0 || (ulong)_need + 64 > ScratchSize) throw new InvalidOperationException($"OodleLZDecoder_MemorySizeNeeded answered {_need}");
            }
            ulong dec = _g.Call(Guest.Img + _L!.Create, unchecked((ulong)-1L), (ulong)rl, _scratch, (ulong)_need + 64);
            if (dec == 0) return -3;
            ulong outp = _g.Alloc(16); long pos = 0, cpos = 0; int rounds = 0; var o = new byte[16];
            while (pos < rl)
            {
                _g.Write(outp, new byte[16]);
                uint ok = (uint)_g.Call(Guest.Img + _L.DecSome, dec, outp, r, (ulong)pos, (ulong)rl, (ulong)(rl - pos), c + (ulong)cpos, (ulong)(cl - cpos), 1, 0, 0, 3);
                if (ok == 0) return -4;
                _g.Read(outp, o); int done = BitConverter.ToInt32(o, 0), used = BitConverter.ToInt32(o, 4);
                if (done <= 0 || used < 0 || cpos + used > cl || ++rounds > 1_000_000) return -5;
                pos += done; cpos += used;
            }
            return pos;
        }

        public void Dispose() => _g.Dispose();
    }

    static class Program
    {
        static int Main(string[] a)
        {
            try
            {
                if (a.Length == 3 && a[0] == "--verify") return Verify(a[1], a[2]);
                if (a.Length == 2 && a[0] == "--locate")
                {
                    using var d = new Decoder(a[1]);
                    Console.WriteLine($"{d.Name} main+{d.Off:x}");
                    return 0;
                }
                if (a.Length == 1 && Environment.GetEnvironmentVariable("DM_OODLE_SERVE") is { Length: > 0 }) return Serve(a[0]);
                Console.Error.WriteLine("usage: gamedec <game folder>          (DM_OODLE_SERVE=1, requests on stdin)");
                Console.Error.WriteLine("       gamedec --verify <game folder> <reference folder>");
                Console.Error.WriteLine("       gamedec --locate <game folder>");
                return 2;
            }
            catch (Exception e) { Console.Error.WriteLine("[RED] gamedec: " + e.Message); return 1; }
        }

        static bool ReadAll(Stream s, Span<byte> b) { while (b.Length > 0) { int k = s.Read(b); if (k <= 0) return false; b = b[k..]; } return true; }

        static int Serve(string game)
        {
            using var d = new Decoder(game);
            using var stdin = Console.OpenStandardInput(); using var stdout = Console.OpenStandardOutput();
            var hdr = new byte[16]; long n = 0, bad = 0;
            Console.Error.WriteLine($"DM_OODLE_SERVE: {d.Name} at main+{d.Off:x}, waiting for requests on stdin");
            while (ReadAll(stdin, hdr))
            {
                ulong cl = BitConverter.ToUInt64(hdr, 0), rl = BitConverter.ToUInt64(hdr, 8);
                bool legacy = (rl >> 63) != 0; rl &= long.MaxValue;
                if (cl > 1ul << 32 || rl > 1ul << 32) throw new InvalidDataException($"request too large ({cl:x} -> {rl:x})");
                var comp = new byte[cl]; var raw = new byte[rl];
                if (!ReadAll(stdin, comp)) throw new InvalidDataException("request cut short");
                long got = d.Run(comp, raw, legacy);
                ulong outLen = got == (long)rl ? rl : 0;
                if (outLen == 0 && rl != 0 && bad++ < 8) Console.Error.WriteLine($"[RED] DM_OODLE_SERVE: request {n} ({cl} -> {rl} bytes) failed (the decoder returned {got})");
                stdout.Write(BitConverter.GetBytes(outLen)); if (outLen != 0) stdout.Write(raw); stdout.Flush();
                n++;
            }
            Console.Error.WriteLine($"DM_OODLE_SERVE: {n} requests, {bad} failed");
            return bad != 0 ? 1 : 0;
        }

        static int Verify(string game, string refDir)
        {
            using var d = new Decoder(game);
            int ok = 0, bad = 0; long raw = 0; var sw = Stopwatch.StartNew();
            foreach (var line in File.ReadAllLines(Path.Combine(refDir, "index.tsv")))
            {
                var f = line.Split('\t'); if (f.Length < 3) continue;
                var comp = File.ReadAllBytes(Path.Combine(refDir, f[0] + ".c")); var want = File.ReadAllBytes(Path.Combine(refDir, f[0] + ".r"));
                var got = new byte[long.Parse(f[2])];
                long n = d.Run(comp, got);
                if (n == want.Length && got.AsSpan().SequenceEqual(want)) { ok++; raw += n; }
                else if (bad++ < 5) Console.Error.WriteLine($"block {f[0]} differs ({comp.Length} -> {want.Length}): the decoder returned {n}{(n == want.Length ? ", and the bytes differ" : "")}");
            }
            Console.WriteLine($"{(bad == 0 ? "ok" : "FAILED")} gamedec check: {ok} block(s) byte for byte, {bad} different (of {ok + bad}, {raw / 1048576.0:F1} MB, {sw.Elapsed.TotalSeconds:F1} s; decoder {d.Name})");
            return bad == 0 && ok > 0 ? 0 : 1;
        }
    }
}
