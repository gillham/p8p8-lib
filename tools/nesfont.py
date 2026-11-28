#!/usr/bin/env python3
"""The NES target's font: OSCII, put into the order of the ISO character codes.

    tools/nesfont.py oscii.p8 targets/nes/oscii.bin

OSCII is the C64's lowercase character set with the ASCII characters that
PETSCII lacks, as C64 OS has them.  Its source is a list of `.byte` lines in
the order of the C64's screen codes (the first 1024 bytes are used: the
second half is the same characters reversed, which the NES library makes
itself).  What is written is 128 characters of 8 rows each, one bit a
pixel, the character with code c at 8 * c; the library copies them into the
cartridge's CHR RAM as tiles 0 to 127.  Codes 0 to 31 get the set's symbols
(screen codes 96 to 127) and 127 the hatched block (95).
"""
import re
import sys


def read_font(path):
    out = []
    for line in open(path, encoding="latin-1"):
        m = re.match(r'\s*\.byte\s+(.*?)\s*(;.*)?$', line)
        if m:
            out += [int(v.strip()[1:], 16) for v in m.group(1).split(',')]
    assert len(out) >= 1024, len(out)
    return [bytes(out[i * 8:i * 8 + 8]) for i in range(128)]


def screencode(c):
    if c < 0x20:
        return 96 + c
    if c == 0x40:
        return 0
    if 0x5b <= c <= 0x5f:
        return c - 0x40
    if c == 0x60:
        return 64
    if 0x61 <= c <= 0x7a:
        return c - 0x60
    if 0x7b <= c <= 0x7e:
        return c - 0x20
    if c == 0x7f:
        return 95
    return c            # the digits, the punctuation and A-Z are where ASCII has them


source, target = sys.argv[1], sys.argv[2]
glyphs = read_font(source)
out = b"".join(glyphs[screencode(c)] for c in range(128))
open(target, "wb").write(out)
print("wrote", target, len(out), "bytes")
