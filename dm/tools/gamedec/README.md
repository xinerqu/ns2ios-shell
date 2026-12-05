# gamedec — the game's own Oodle / LZ5 decoder, run on any machine

Five supported titles keep their shaders inside archives only the game's own decoder unpacks: Trinity's `arc/data.trpfs`
(Pokémon Legends: Z-A), PlatinumGames' PKZ entries (Bayonetta 3), and the Oodle-compressed blocks of Unreal 4.18 paks
(OCTOPATH TRAVELER 0, FINAL FANTASY RESONANCE). DRAGON QUEST XI S is the LZ5 case. The decoder is ARM64 code inside the
game's `ExeFS/main`, so until this tool existed the work could only be done by `dm/host` on an Apple-silicon Mac
(`dm/host/hle_oodle.c` runs the same functions natively). On Windows there was no path at all.

`gamedec` closes that: it loads the game's `main` and executes the decoder function with
[ARMeilleure](../../third_party/ryujinx/src/ARMeilleure), Ryujinx's ARM64 translator, which this repository already
vendored for the shader translator. Same function, same bytes out, no Mac.

## What it is, exactly

- **The same protocol as the Mac host.** `DM_OODLE_SERVE=1 gamedec <game folder>` speaks `hle_oodle.c`'s service
  protocol on stdin/stdout: `u64 compressed length`, `u64 raw length` (bit 63 = legacy LZNA), then the bytes; the answer
  is `u64` decoded length and the bytes. `dm/gfx/tools/shader_split.py` (`oodle_ask`) starts it exactly as it starts a
  Mac host, so nothing above it knows which one answered.
- **The same function choices.** `Locate.cs` is `hle_oodle.c`'s `dec_find` in C#: `LZ5_decompress_safe` if `main`
  exports it; else the function that references the literal `"OodleLZ_Decompress"` (adrp+add, unique definition); else
  the `OodleLZDecoder_*` streaming trio. `--locate <game folder>` prints what it found and where, which is the fastest
  way to answer "does this game link a decoder at all".
- **The allocators are the game's.** `Guest.cs` takes over `malloc`, `free`, `calloc`, `realloc`, `aligned_alloc`,
  `memalign`, `_Znwm`, `_Znam`, `_ZdlPv`, `_ZdaPv`, `_ZdlPvm` and `_ZdaPvm` — Oodle allocates its scratch space
  through them, and a host `malloc` on the other side of the translation is not where a game's decoder expects it.
  `memcpy`, `memmove`, `memset`, `memcmp` and `strlen` are answered too; anything else the decoder calls stops the run
  with the symbol named, rather than returning a plausible zero.

## Use

```
gamedec --locate "<extracted game folder>"        # what the decoder is, and where
DM_OODLE_SERVE=1 gamedec "<extracted game folder>"  # serve it (this is what the packer does)
gamedec --verify "<game folder>" "<ref folder>"     # decode ref/index.tsv's entries and diff them against .c/.r files
```

The folder is the one holding `ExeFS/main` (or `exefs/main`); the packer passes the extracted base version.

`scripts/nxn_pack.py` sets `DM_OODLE_GAME` and `DM_GAMEDEC` for the shader step whenever it finds `gamedec.exe` in
`--tools`, beside itself or on `PATH`, and `shader_split.py` then uses it for exactly the archives that ask for it. A
release's `nxnative-windows-tools.zip` carries the exe, so a packing machine needs nothing else.

## Known limit: LZ5

`LZ5_decompress_safe` takes 512 KB from the game's `malloc` on every call, and that allocator only exists once the SDK
has started (`nninitStartup`). The Mac host springs the same trap by serving LZ5 only after that point. `gamedec` does
not start enough of the SDK yet, so DRAGON QUEST XI S keeps its `needs_mac_shaders` mark and stops the packer with a
message. Oodle needs no such thing, which is why the other four are unmarked.

## Where the code came from

`Program.cs`, `Guest.cs`, `Nso.cs` and `Locate.cs` are the `gamedec` tool of [S2Arm](https://github.com/jhaizhou-ops/S2Arm)
(Apache-2.0), rewritten here with English comments and a few fixes (the service protocol's legacy-LZNA bit, and the
`ExeFS`-relative main lookup). The ARM64 execution itself is Ryujinx's (`dm/third_party/ryujinx/src/ARMeilleure`,
`Ryujinx.Cpu`, `Ryujinx.Memory`, MIT), taken at the same commit S2Arm vendors.
