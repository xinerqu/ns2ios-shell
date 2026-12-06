#!/usr/bin/env python3
"""Keep the packer's copies in step with the tree the shell is built from.

The shell is built from upstream's tree plus this fork's patches (`.shell-overlay.txt`), but the packer a user runs reads
this repository's own copies of dm/tools, dm/gfx/tools and dm/games. Nothing compared the two, so the shell could be
current while the packer's rewriter was months old -- silently, until a game needed something the snapshot did not have.

    python3 dm/tools/packer_sync.py <fork> <tree>            # report drift, exit 1 when there is any
    python3 dm/tools/packer_sync.py <fork> <tree> --sync     # copy upstream's version over ours

What it will not touch: files this fork patches or adds (the "~" and "+" entries -- those need a human when upstream
moves them), the prebuilt translator, the toolchain lock, and the per-profile build outputs upstream does not commit.
"""
import os
import shutil
import sys

# Every folder this repository compiles or ships and does not patch: dm/gfx covers the graphics layer the Mac host
# compiles (dm/gfx, dm/gfx/nvn, dm/gfx/tex, dm/gfx/vk, dm/gfx/gl), dm/third_party the shader translator's own copy of
# Ryujinx's library. Both drifted unnoticed until a build failed on something upstream had added -- a header, and then
# TranslationFlags.Msl23ImageAtomics, which the CI tools job compiles from this tree and not from upstream's.
TOPS = ('dm/tools', 'dm/gfx', 'dm/games', 'dm/host', 'dm/third_party')
ALWAYS_SKIP = {'dm/gfx/tools/dmsh_xlate_bin', 'dm/gfx/tools/dmsh_chain.lock'}
SKIP_NAMES = {'c1_full.tsv', 'cb_extent.tsv', 'dmsh_chain.h'}   # made per profile at build time, not sources


def ours(fork):
    keep = set(ALWAYS_SKIP)
    for line in open(os.path.join(fork, '.shell-overlay.txt'), encoding='utf-8'):
        # "!" belongs here as much as "~" and "+": it says this fork keeps its own copy and ships none of it, which is a
        # decision, not drift. Leaving it out let the sync job copy upstream's version over a file this fork had changed
        # -- 2026-12-06: test_aes.py, test_rpf6.py and test_uepak_iostore.py came back as upstream's, and the assertions
        # in them then failed against a message this fork had reworded.
        if line[:1] in ('~', '+', '!'):
            keep.add(line[1:].split('#')[0].strip().rstrip('/'))
    return keep


def wanted(rel, keep):
    if os.path.basename(rel) in SKIP_NAMES or rel.endswith(('.pyc', '.old')): return False
    if '__pycache__' in rel or '/.git' in rel: return False
    if '/obj/' in rel or '/bin/' in rel: return False          # dotnet build output
    if rel.endswith('.rej'): return False                     # a git apply leftover, never a source file
    return not (rel in keep or any(rel.startswith(k + '/') for k in keep))


def binary(b):
    """Whether git itself would call these bytes binary: a NUL in the first 8000, git's own rule.

    It matters because the line-ending folding below must never touch such a file. A gzip stream, a fat Mach-O image and
    a .u32 fixture usually have no NUL there, so git calls them text and converts them like any other -- and this script
    used to hand-copy upstream's copy with CRLF folded to LF (normal() below), which for those files is not a line
    ending but data: 151 tracked files were stored collapsed that way, 148 of them dm/games/*/pso_manifest.tsv.gz, and a
    packing run died on the first one (gzip.BadGzipFile: CRC check failed, dm/gfx/tools/dmsh_chain.py inputs())."""
    return b'\0' in b[:8000]


def normal(b):
    """Bytes with CRLF folded to LF, for the text files only: a Windows checkout may still hold CRLF, and that is not a
    difference from upstream. Binary files come back unchanged."""
    return b if binary(b) else b.replace(b'\r\n', b'\n')


def walk(root):
    for top in TOPS:
        base = os.path.join(root, top)
        for d, _, files in os.walk(base):
            for f in files:
                full = os.path.join(d, f)
                yield os.path.relpath(full, root).replace(os.sep, '/')


def main(argv):
    if len(argv) < 2: sys.exit(__doc__)
    fork, tree, sync = argv[0], argv[1], '--sync' in argv
    keep = ours(fork)
    changed, added = [], []
    for rel in sorted(walk(fork)):
        if not wanted(rel, keep): continue
        mine, theirs = os.path.join(fork, rel), os.path.join(tree, rel)
        if not os.path.isfile(theirs): changed.append(rel + ' (gone upstream)'); continue
        if normal(open(mine, 'rb').read()) != normal(open(theirs, 'rb').read()): changed.append(rel)
    for rel in sorted(walk(tree)):
        if wanted(rel, keep) and not os.path.exists(os.path.join(fork, rel)): added.append(rel)

    for rel in changed + added:
        print(('sync ' if sync else 'drift ') + rel)
    if sync:
        for rel in changed:
            theirs = os.path.join(tree, rel)
            if os.path.isfile(theirs):
                dst = os.path.join(fork, rel)
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                with open(theirs, 'rb') as a, open(dst, 'wb') as b: b.write(normal(a.read()))
        for rel in added:
            dst = os.path.join(fork, rel)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            with open(os.path.join(tree, rel), 'rb') as a, open(dst, 'wb') as b: b.write(normal(a.read()))
        print('%d updated, %d added' % (len([c for c in changed if 'gone upstream' not in c]), len(added)))
        return 0

    print('%d file(s) differ, %d upstream-only' % (len(changed), len(added)))
    return 1 if (changed or added) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
