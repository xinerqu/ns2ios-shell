#!/usr/bin/env python3
"""One invariant of this fork's own making: a pool chunk is indexed by BIG_IDX, never by the literal 24.

Upstream sizes a large pool's stride at 16 MB and writes the shift out as `>> 24` in every place that walks a
pool's chunk table. This fork makes the stride a knob -- BIG_MIN 4 MB, BIG_IDX 21, BIG_S / BIG_WIN 2 MB -- and
rewrites those shifts. Miss one and the file still compiles, the guards still pass (they only compare this tree
with upstream's), and a chunk lookup lands in the wrong stride: in pool_wired_bytes_locked that read as a wired
byte count off by up to 8x past every 16 MB boundary, in a diagnostic that nobody had looked at.

So the rule: a line that turns an address into a big-pool offset -- it names the pool's base (`bp->a` / `b->a`)
or indexes a chunk table (`chunk[`) -- and shifts must shift by BIG_IDX. A line that works from a variable
already derived from BIG_IDX (big_lookup's k) needs no shift and is left alone. pool_wired_bytes_locked's
step_end line is why the rule is not simply "must contain chunk[": it computes the next stride's end from bp->a
and shifts twice, and it was the other wrong line.

    python scripts/check_pool_stride.py            # this tree
    python scripts/check_pool_stride.py <path>     # one file

Exit is 0 when every such line shifts by BIG_IDX, 1 otherwise, and the report always names the count it looked
at -- a "0 problems" with no denominator says nothing.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
TARGET = 'dm/gfx/nvn/nvn_mtl.m'
SHIFT = re.compile(r'>>|<<')
# A big pool's base, as a whole member name: `b->a` but not `b->aid`.
OFFSET = re.compile(r'chunk\[|\b(?:bp|b)->a\b(?!\w)')


def check(text):
    """Return (lines examined, [(line number, line)]) for every big-pool offset that shifts by something else."""
    seen, bad = 0, []
    for i, line in enumerate(text.splitlines(), 1):
        if not OFFSET.search(line) or not SHIFT.search(line):
            continue
        seen += 1
        if 'BIG_IDX' not in line:
            bad.append((i, line.strip()))
    return seen, bad


def main(argv):
    rel = TARGET
    path = os.path.join(ROOT, rel)
    if argv:
        path = argv[0]
        rel = os.path.relpath(os.path.abspath(path), ROOT)
    with open(path, encoding='utf-8', errors='surrogateescape') as f:
        text = f.read()
    seen, bad = check(text)
    for n, line in bad:
        print(f'{rel}:{n}: a big-pool offset shifts by a literal, not BIG_IDX: {line}')
    print(f'{rel}: {seen} big-pool offset line(s) examined, {len(bad)} not on BIG_IDX')
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
