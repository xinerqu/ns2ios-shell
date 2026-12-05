// Runs a game's own code: main's image is executed under Ryujinx's ARMeilleure (dm/third_party/ryujinx/src/ARMeilleure,
// MIT), which is an AArch64 interpreter/JIT with no dependency on the host architecture or OS -- so the same decoder runs
// on a Windows packing machine as on a Mac.
//
// Only one self-contained function is run: no HLE kernel, no nnMain. The guest's address space:
//   image IMG  (main's code / rodata / data + bss, relocations resolved against IMG's base), stubs STUB (one pair per
//   import: "svc #n; ret", 0 being the return stub), stack STACK, TLS (TPIDRRO_EL0 points at it, cleared), heap HEAP
//   (the imports' malloc and friends allocate here, linearly, and every call gives its own allocations back
//   afterwards).
// Imports (symbols main leaves undefined) implement only the C runtime functions the decoder path really reaches; a call
// to any other stops there and names it, rather than guessing a return value.
using ARMeilleure.Memory;
using Ryujinx.Cpu;
using Ryujinx.Cpu.Jit;
using Ryujinx.Memory;
using System;
using System.Collections.Generic;

namespace Nxnative.GameDec
{
    sealed class Guest : IDisposable
    {
        public const ulong Img = 0x0800_0000, Stub = 0x7000_0000, StubSize = 0x8_0000, Stack = 0x7100_0000, StackSize = 8 << 20, Tls = 0x7200_0000, TlsSize = 0x1_0000, Heap = 0x1_0000_0000;
        readonly MemoryBlock _backing;
        readonly MemoryManager _mm;
        readonly ICpuContext _cpu;
        readonly ulong _heapSize;
        readonly List<string> _imports = new() { "<return>" };
        ulong _brk = Heap, _loop, _ret;
        string? _fault;
        bool _started;
        volatile bool _quit;
        (ulong Fn, ulong[] Args) _job;
        System.Threading.Thread? _worker;
        readonly System.Threading.SemaphoreSlim _go = new(0), _done = new(0);
        public bool Trace;

        public Guest(Nso m, ulong heapSize)
        {
            _heapSize = heapSize;
            ulong img = (ulong)m.Image.Length, total = img + StubSize + StackSize + TlsSize + heapSize;
            _backing = new MemoryBlock(total);
            _mm = new MemoryManager(_backing, 1ul << 39);
            ulong pa = 0;
            foreach (var (va, size) in new[] { (Img, img), (Stub, StubSize), (Stack, (ulong)StackSize), (Tls, TlsSize), (Heap, heapSize) }) { _mm.Map(va, pa, size, MemoryMapFlags.None); pa += size; }
            var image = (byte[])m.Image.Clone();
            var idx = new Dictionary<string, int>(StringComparer.Ordinal);
            foreach (var r in m.Relocs)
            {
                ulong v;
                if (r.Type == Nso.R_RELATIVE) v = Img + (ulong)r.Addend;
                else if (r.Defined) v = Img + r.Value + (ulong)r.Addend;
                else
                {
                    if (!idx.TryGetValue(r.Sym, out int i)) { i = _imports.Count; idx[r.Sym] = i; _imports.Add(r.Sym); }
                    if (i >= (int)(StubSize / 8)) throw new InvalidOperationException("main imports more symbols than the stub page can hold");
                    v = Stub + (ulong)i * 8 + (ulong)r.Addend;
                }
                BitConverter.TryWriteBytes(image.AsSpan((int)r.Off, 8), v);
            }
            // The C runtime allocators main defines and exports itself (DRAGON QUEST XI S: malloc / free / calloc /
            // realloc / aligned_alloc are all in main) are taken over by this tool's heap: the game's allocator is only
            // built once the SDK has started (nn::init), and malloc answers null before that -- LZ5_decompress_safe's
            // first act is malloc(512 KB), and null there means it returns -1 without calling a single import.
            // The entry point is rewritten to "svc #i; ret", the same shape the import stubs use, so both land in one
            // handler.
            foreach (var name in Taken)
                if (m.Exports.TryGetValue(name, out ulong at) && !idx.ContainsKey(name))
                {
                    int i = _imports.Count; idx[name] = i; _imports.Add(name);
                    BitConverter.TryWriteBytes(image.AsSpan((int)at, 4), 0xD4000001u | (uint)i << 5);   // svc #i
                    BitConverter.TryWriteBytes(image.AsSpan((int)at + 4, 4), 0xD65F03C0u);             // ret
                    TakenAt.Add(name);
                }
            _mm.Write(Img, image);
            var stubs = new byte[_imports.Count * 8 + 16];
            BitConverter.TryWriteBytes(stubs.AsSpan(_imports.Count * 8), 0xD4000001u);          // the dispatch loop: svc #0 (hand back the last result, take the next call)
            BitConverter.TryWriteBytes(stubs.AsSpan(_imports.Count * 8 + 4), 0xD63F0200u);      // blr x16
            BitConverter.TryWriteBytes(stubs.AsSpan(_imports.Count * 8 + 8), 0x17FFFFFEu);      // b back to svc #0
            _loop = Stub + (ulong)_imports.Count * 8;
            for (int i = 1; i < _imports.Count; i++)
            {
                BitConverter.TryWriteBytes(stubs.AsSpan(i * 8), 0xD4000001u | (uint)i << 5);   // svc #i
                BitConverter.TryWriteBytes(stubs.AsSpan(i * 8 + 4), 0xD65F03C0u);             // ret
            }
            _mm.Write(Stub, stubs);
            _cpu = new JitEngine(new TickSource(19_200_000)).CreateCpuContext(_mm, true);
        }

        public int Imports => _imports.Count - 1;
        static readonly string[] Taken = { "malloc", "free", "calloc", "realloc", "aligned_alloc", "memalign", "_Znwm", "_Znam", "_ZdlPv", "_ZdaPv", "_ZdlPvm", "_ZdaPvm" };
        public readonly List<string> TakenAt = new();   // main's allocator functions this tool took over (by export name)
        public void Write(ulong va, ReadOnlySpan<byte> data) => _mm.Write(va, data);
        public void Read(ulong va, Span<byte> data) => _mm.Read(va, data);
        public ulong Mark => _brk;
        public void Release(ulong mark) => _brk = mark;
        public ulong Alloc(ulong n, ulong align = 16)
        {
            ulong a = (_brk + align - 1) & ~(align - 1);
            if (a + n > Heap + _heapSize) throw new OutOfMemoryException($"the guest heap is full: {n} bytes asked for, {_brk - Heap} / {_heapSize} used");
            _brk = a + n; return a;
        }

        // Call a guest function (AAPCS64: the first 8 integer arguments in x0-x7, the rest each 8 bytes on the stack) and
        // return x0.
        //   ARMeilleure's translator tears itself down when the last executing thread leaves, so a call cannot be
        //   Execute-per-call: instead one thread stays parked in the dispatch loop (the end of the stub page); every
        //   svc #0 hands back the previous call's x0 and takes the next call's arguments (x16 = the entry), and blr goes
        //   there. On an error (an unimplemented import, an undefined instruction) that call is failed and the thread
        //   returns to the loop as usual.
        public ulong Call(ulong fn, params ulong[] args)
        {
            if (_worker == null)
            {
                _worker = new System.Threading.Thread(() =>
                {
                    var ctx = _cpu.CreateExecutionContext(new ExceptionCallbacks(null, OnBreak, null, OnSvc, OnUndefined));
                    ctx.TpidrroEl0 = (long)Tls; ctx.TpidrEl0 = (long)Tls; ctx.SetX(31, (Stack + StackSize - 0x100) & ~0xFul);
                    _cpu.Execute(ctx, _loop);
                }, 64 << 20) { IsBackground = true, Name = "gamedec guest" };
                _worker.Start();
            }
            _fault = null; _job = (fn, args);
            _go.Release(); _done.Wait();
            if (_fault != null) throw new InvalidOperationException(_fault);
            return _ret;
        }

        void Dispatch(IExecutionContext ctx)   // svc #0: the previous call has returned here
        {
            if (_started) { _ret = ctx.GetX(0); _done.Release(); }
            _started = true;
            if (!_quit) _go.Wait();
            if (_quit) { ctx.StopRunning(); ctx.SetX(16, Stub + 12); return; }   // shutdown: stop, blr into a bare ret (the ret of stub 1)
            var (fn, args) = _job;
            int stackArgs = Math.Max(0, args.Length - 8);
            ulong sp = (Stack + StackSize - 0x100 - (ulong)stackArgs * 8) & ~0xFul;
            for (int i = 0; i < args.Length; i++)
                if (i < 8) ctx.SetX(i, args[i]);
                else _mm.Write(sp + (ulong)(i - 8) * 8, BitConverter.GetBytes(args[i]));
            ctx.SetX(31, sp); ctx.SetX(16, fn);
        }

        // An error: this call fails (_fault), the guest stack and registers are re-placed and control jumps back to the
        // dispatch loop (x30 = the loop's entry, whose ret goes back into it).
        void Stop(IExecutionContext ctx, string why) { _fault ??= why; ctx.SetX(30, _loop); ctx.SetX(0, 0); }
        void OnBreak(IExecutionContext ctx, ulong address, int imm) => Fatal($"the guest ran into a breakpoint, brk #{imm} (main+{address - Img:x})");
        void OnUndefined(IExecutionContext ctx, ulong address, int opcode) => Fatal($"the guest ran into an undefined instruction {opcode:x8} (main+{address - Img:x})");
        void Fatal(string why) { _fault ??= why; _done.Release(); System.Threading.Thread.Sleep(System.Threading.Timeout.Infinite); }   // after a breakpoint / undefined instruction the thread cannot safely go on: hand back the failure and park it

        void OnSvc(IExecutionContext ctx, ulong address, int imm)
        {
            if (imm == 0) { Dispatch(ctx); return; }   // the dispatch loop
            if (imm >= _imports.Count) { Stop(ctx, $"the guest executed svc #{imm:x} (main+{address - Img:x}): game code is asking the kernel for a service, and the decoder path does not"); return; }
            string name = _imports[imm];
            if (Trace) Console.Error.WriteLine($"  import {name}(x0={ctx.GetX(0):x}, x1={ctx.GetX(1):x}, x2={ctx.GetX(2):x}) from x30={ctx.GetX(30) - Img:x}");
            ulong a0 = ctx.GetX(0), a1 = ctx.GetX(1), a2 = ctx.GetX(2);
            try
            {
                switch (name)
                {
                    case "memcpy": case "memmove": Copy(a0, a1, a2); break;   // x0 comes back unchanged
                    case "memset": Fill(a0, (byte)a1, a2); break;
                    case "memcmp": ctx.SetX(0, (ulong)(long)Compare(a0, a1, a2)); break;
                    case "strlen": ctx.SetX(0, Strlen(a0)); break;
                    case "malloc": case "_Znwm": case "_Znam": ctx.SetX(0, Alloc(Math.Max(a0, 1))); break;
                    case "calloc": { ulong n = Math.Max(a0 * a1, 1); ulong p = Alloc(n); Fill(p, 0, n); ctx.SetX(0, p); break; }
                    case "aligned_alloc": case "memalign": ctx.SetX(0, Alloc(Math.Max(a1, 1), Math.Max(a0, 16))); break;
                    case "realloc": { ulong p = Alloc(Math.Max(a1, 1)); if (a0 != 0) Copy(p, a0, Math.Min(a1, _brk - a0)); ctx.SetX(0, p); break; }
                    case "free": case "_ZdlPv": case "_ZdaPv": case "_ZdlPvm": case "_ZdaPvm": break;   // a linear heap: every allocation is given back when the call ends
                    default: Stop(ctx, $"the decoder path called an import this tool does not implement: {name} (main does not define it; only the C runtime's memory functions are implemented)"); break;
                }
            }
            catch (Exception e) { Stop(ctx, $"import {name} failed: {e.Message}"); }
        }

        void Copy(ulong dst, ulong src, ulong n) { if (n == 0) return; var t = new byte[n]; _mm.Read(src, t); _mm.Write(dst, t); }
        void Fill(ulong dst, byte v, ulong n) { if (n == 0) return; var t = new byte[n]; if (v != 0) Array.Fill(t, v); _mm.Write(dst, t); }
        int Compare(ulong a, ulong b, ulong n) { var x = new byte[n]; var y = new byte[n]; _mm.Read(a, x); _mm.Read(b, y); return x.AsSpan().SequenceCompareTo(y); }
        ulong Strlen(ulong a) { ulong n = 0; var c = new byte[1]; for (; ; n++) { _mm.Read(a + n, c); if (c[0] == 0) return n; } }

        // Shutdown: let the parked thread leave the dispatch loop (Execute returns and the translator's thread count drops
        // to zero, which is what stops its background translation thread), then free the translator and the backing memory.
        // Without this the process never exits on Windows: a 0.8 s LZ5 check hung on exit, its background thread still
        // parked in the guest.
        public void Dispose()
        {
            if (_worker == null) return;
            _quit = true; _go.Release();
            if (!_worker.Join(10_000)) return;   // the guest is stuck somewhere else: leave the translator alone, it is still in use, and let the process exit
            _cpu.Dispose(); _backing.Dispose();
        }
    }
}
