#!/usr/bin/env python3
"""Every file git must not treat as text has to be byte-identical to upstream's copy.

Why: `.gitattributes` says `* -text`, but that only stops a *future* checkout from folding line endings. It says nothing
about what is already stored. A Windows clone with core.autocrlf=true rewrote every LF inside 151 binary files on
checkout, and the next commit stored those damaged bytes as the blob. Git calls a file binary only when it finds a NUL in
the first 8000 bytes; a gzip stream, a fat Mach-O image and a .u32 fixture usually have none, so they went through:

    gzip.BadGzipFile: CRC check failed    (dm/gfx/tools/dmsh_chain.py inputs(), on the first pso_manifest.tsv.gz it read)

Nothing caught it. scripts/check_tree.py normalises CRLF before comparing, so the collapsed blob *looks* identical to
upstream's; and the shell is assembled from upstream's copy, so CI built a good shell while the packer in the fork -- and
the packer's own src/ tree, extracted from this repository -- carried the damage, and packing a game died 90 seconds in.

So: a file whose attribute is `-text` must be upstream's bytes exactly, unless .shell-overlay.txt declares it (a "~" or
"+" line, where our own change is the point, a "!" one that stays out of the shell, a "-" we drop) or this fork has it and
upstream does not. The two files a build regenerates -- the translator's fingerprint lock and the prebuilt translator --
are outside it, as they are outside packer_sync.py's reach.

The index is what is compared, not HEAD: that way the check is meaningful before a commit as well as after one.

    python scripts/check_binary_files.py [fork] [upstream]     # defaults: this repo, ../nx-orig
"""
import argparse
import pathlib
import subprocess
import sys

# A build regenerates these two on every machine (packer_sync.py ALWAYS_SKIP): the lock holds measured fingerprints of
# the native translator, and the prebuilt translator is that build's output. Neither is a copy of upstream's.
REGENERATED = {'dm/gfx/tools/dmsh_chain.lock', 'dm/gfx/tools/dmsh_xlate_bin'}


def git(repo, *args, data=None):
    return subprocess.run(['git', '-C', str(repo)] + list(args), input=data, capture_output=True)


def base_sha(fork):
    p = pathlib.Path(fork) / '.shell-base.txt'
    if not p.is_file(): sys.exit('no .shell-base.txt in %s' % fork)
    return p.read_text(encoding='utf-8').strip()[:40]


def overlay(fork):
    """Every path .shell-overlay.txt declares, of any kind.

    A "~" or "+" file differs from upstream because our change is the point; a "!" file is local only (upstream's Mac
    front end's tests, the screenshots the per-game READMEs embed) and never reaches the assembled tree, so neither can be
    judged against upstream's bytes; a "-" one we drop on purpose. Only an undeclared file has to match exactly."""
    out = []
    p = pathlib.Path(fork) / '.shell-overlay.txt'
    for line in p.read_text(encoding='utf-8').splitlines():
        line = line.split('#', 1)[0].strip()
        if len(line) < 2 or line[0] not in '~+-!': continue
        q = line[1:].strip().rstrip('/')
        if q: out.append(q)
    return out


def under(rel, prefixes):
    return any(rel == p or rel.startswith(p + '/') for p in prefixes)


def main(argv):
    ap = argparse.ArgumentParser(description="Check that files marked -text hold upstream's bytes exactly")
    ap.add_argument('fork', nargs='?', default=str(pathlib.Path(__file__).resolve().parents[1]))
    ap.add_argument('upstream', nargs='?', default=str(pathlib.Path(__file__).resolve().parents[2] / 'nx-orig'))
    a = ap.parse_args(argv)
    fork = pathlib.Path(a.fork).resolve()
    up = pathlib.Path(a.upstream)
    if not (up / '.git').exists(): sys.exit('upstream is not a git checkout: %s' % up)
    base = base_sha(fork)
    own = overlay(fork)

    # one `git check-attr` for the whole index: the attribute file is ours, so ask git rather than re-implement it
    tracked = [p for p in git(fork, 'ls-files').stdout.decode('utf-8', 'replace').split('\n') if p]
    if not tracked:
        sys.exit('nothing tracked in %s' % fork)
    attrs = git(fork, 'check-attr', '--stdin', '-z', 'text',
                data='\0'.join(tracked).encode()).stdout.split(b'\0')
    binary = set()
    for i in range(0, len(attrs) - 2, 3):
        path, _name, value = (x.decode('utf-8', 'replace') for x in attrs[i:i + 3])
        if value == 'unset': binary.add(path)

    problems, checked = [], 0
    for rel in sorted(binary):
        if under(rel, own) or under(rel, REGENERATED): continue
        theirs = git(up, 'cat-file', 'blob', '%s:%s' % (base, rel)).stdout
        if not theirs: continue                    # upstream does not have it: ours by definition
        ours = git(fork, 'cat-file', 'blob', ':' + rel).stdout     # the index, not HEAD: usable before a commit
        checked += 1
        if ours == theirs: continue
        if ours == theirs.replace(b'\r\n', b'\n'):
            problems.append('%s: stored with CRLF folded to LF inside a file marked -text (%d bytes, upstream %d) -- '
                            'restore upstream\'s blob' % (rel, len(ours), len(theirs)))
        else:
            problems.append('%s: differs from upstream at %s and is marked -text, so no overlay line can be the '
                            'reason -- restore upstream\'s blob, or declare it "~" with a patch' % (rel, base[:7]))

    print('%d file(s) marked -text compared against upstream %s' % (checked, base[:7]))
    for p in problems: print('PROBLEM: ' + p)
    print('\n%s' % ('%d problem(s): a -text file holds bytes upstream does not, and no line declares it' % len(problems)
                    if problems else 'every -text file holds upstream\'s bytes'))
    return 1 if problems else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
