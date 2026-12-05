#!/usr/bin/env python3
"""Run the local guards that say whether this tree is still a consistent shell, in one go.

The point is the one line at the end. Each guard answers a different question, and each one fails
only on something that is actually wrong, so a red line here is never noise:

  preflight      every `.shell-patches/*.patch` applies to the base commit in `.shell-base.txt`,
                 and applying them reproduces this tree byte for byte. That is the whole of "the
                 changes this fork carries do not get lost or half-applied".
  check_tree     every difference from an upstream checkout is declared in `.shell-overlay.txt`,
                 one of `+ ~ - !`. An edit nobody declared never reaches the shell, and nothing
                 else would notice.
  check_calls    every nx_extract option upstream's script passes is either passed here or
                 explained. Catches "upstream grew a flag and the packer silently ignores it".
  check_shell    `bash -n` on every `run: |` block in `.github/workflows/shell.yml`: a quoting
                 slip is caught here instead of on the runner, fifteen minutes in.
  check_stride   a big-pool offset shifts by BIG_IDX, never the literal 24 the stride used to be.
                 The guards above compare this tree with upstream's and are blind to an invariant
                 that is ours alone: this one caught a chunk lookup still on 16 MB after the
                 stride became 2 MB, which compiled and passed every other guard.
  check_binary   every file marked `-text` holds upstream's bytes exactly. Git calls a file binary
                 only when it finds a NUL in the first 8000 bytes, so a gzip stream or a fat
                 Mach-O usually gets line-ending converted on a Windows checkout, and the next
                 commit stores the damage. 151 files were hit that way and packing a game died on
                 the first one (`gzip.BadGzipFile: CRC check failed`). check_tree normalises CRLF,
                 so it saw nothing; this one compares the raw bytes.

`python scripts/verify_local.py` from the fork root, or from anywhere (it finds its own root).
`--quiet` prints only the table. Exit is 0 only if all of them pass.

What this does NOT answer: whether a game actually runs. That is the packer and a device, and no
check on this machine can stand in for it. `dm/tools/supported_list.py --tsv` says which games
this snapshot can pack at all; that is the other half.
"""

import os
import pathlib
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
FORK = HERE.parent
UP = FORK.parent / 'nx-orig'                     # the upstream checkout beside this repo
PREFLIGHT = FORK.parent / 'preflight.py'         # lives beside the fork: it moves files in a temp tree


def base_sha():
    """The upstream commit the patches were generated against, from .shell-base.txt."""
    for line in (FORK / '.shell-base.txt').read_text(encoding='utf-8').splitlines():
        line = line.strip()
        if len(line) == 40 and all(c in '0123456789abcdef' for c in line):
            return line
    return ''


def run(name, args, cwd, quiet):
    """Run one guard; return (name, ok, tail-lines, note)."""
    p = subprocess.run([sys.executable] + args, cwd=str(cwd), capture_output=True, text=True,
                       encoding='utf-8', errors='replace',
                       env=dict(os.environ, PYTHONUTF8='1', PYTHONIOENCODING='utf-8'))
    out = (p.stdout + p.stderr).replace('\r\n', '\n').strip().splitlines()
    if not quiet:
        print('\n=== %s ===' % name)
        print('\n'.join(out) if out else '(no output)')
    return name, p.returncode == 0, out


def summarize_preflight(lines):
    """'29 of 29 applied' and '29 files reproduce this tree byte for byte', or the failures."""
    applied = next((l.strip() for l in lines if 'applied' in l and ' of ' in l), '?')
    byte = next((l.strip() for l in lines if 'byte for byte' in l or 'files differ' in l), '?')
    bad = [l.strip() for l in lines if l.startswith('FAIL') or l.startswith('DIFFERS') or l.startswith('MISSING')]
    return '%s; %s' % (applied, byte), bad


def summarize_tree(lines):
    over = next((l.strip() for l in lines if l.startswith('overlay:')), '?')
    trees = next((l.strip() for l in lines if l.startswith('trees:')), '?')
    bad = [l.strip() for l in lines if 'PROBLEM' in l or l.strip().startswith('undeclared')]
    return '%s; %s' % (over, trees), bad


def summarize_calls(lines):
    theirs = next((l.strip() for l in lines if l.startswith('upstream ')), '?')
    ours = next((l.strip() for l in lines if l.startswith('this packer:')), '?')
    bad = [l.strip() for l in lines if l.startswith('[RED]')]
    return '%s; %s' % (theirs, ours), bad


def summarize_shell(lines):
    tail = lines[-1].strip() if lines else '?'
    return tail, [l.strip() for l in lines if l.strip() != tail and 'syntax' in l.lower() and 'error' in l.lower()]


def summarize_stride(lines):
    tail = lines[-1].strip() if lines else '?'
    return tail, [l.strip() for l in lines[:-1] if 'not on BIG_IDX' in l]


def summarize_binary(lines):
    """'3693 file(s) marked -text compared' plus the verdict, or the files themselves."""
    head = next((l.strip() for l in lines if 'marked -text compared' in l), '?')
    tail = lines[-1].strip() if lines else '?'
    return '%s; %s' % (head, tail), [l.strip() for l in lines if l.startswith('PROBLEM')]


def main(argv):
    quiet = '--quiet' in argv
    sha = base_sha()
    problems = []

    checks = []
    if not sha:
        problems.append('.shell-base.txt names no commit')
    elif not PREFLIGHT.is_file():
        problems.append('no preflight.py at %s (it lives beside the fork, not in it)' % PREFLIGHT)
    else:
        checks.append(('preflight', [str(PREFLIGHT), sha], FORK.parent, summarize_preflight))
    checks.append(('check_tree', [str(HERE / 'check_tree.py'), str(FORK), str(UP)], FORK, summarize_tree))
    checks.append(('check_calls', [str(HERE / 'check_reference_calls.py'), str(FORK), str(UP)], FORK, summarize_calls))
    checks.append(('check_shell', [str(HERE / 'check_workflow_shell.py')], FORK, summarize_shell))
    checks.append(('check_stride', [str(HERE / 'check_pool_stride.py')], FORK, summarize_stride))
    checks.append(('check_binary', [str(HERE / 'check_binary_files.py'), str(FORK), str(UP)], FORK, summarize_binary))

    rows = []
    for name, args, cwd, summ in checks:
        _, ok, lines = run(name, args, cwd, quiet)
        detail, bad = summ(lines)
        rows.append((name, ok, detail, bad))
        if not ok:
            problems.append(name)

    width = max(len(r[0]) for r in rows) if rows else 8
    print('\n' + '=' * 78)
    print('%-*s  %-5s  %s' % (width, 'guard', 'state', 'what it said'))
    print('-' * 78)
    for name, ok, detail, bad in rows:
        print('%-*s  %-5s  %s' % (width, name, 'PASS' if ok else 'FAIL', detail))
        for l in bad[:6]:
            print('%-*s         %s' % (width, '', l[:160]))
        if len(bad) > 6:
            print('%-*s         ... and %d more' % (width, '', len(bad) - 6))
    print('=' * 78)
    if problems:
        print('NOT READY: %s' % ', '.join(problems))
        print('Do not push this: CI would fail in Assemble or the shell would ship a change nobody declared.')
        return 1
    print('READY: the guards agree with this tree.')
    print('Next: the shell and a packer, then a game on the phone -- nothing here proves that.')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
