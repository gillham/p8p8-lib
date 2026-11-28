#!/usr/bin/env python3
"""The NES target's font, from the library's 5 by 6 font.

    tools/nesfont.py targets/gametank/font5x6.bin targets/nes/font8x8.bin

128 characters of 8 rows each, one bit a pixel: the 5 by 6 character in the
upper left of an 8 by 8 cell, one empty row above it.  The NES library copies
them into the cartridge's CHR RAM as tiles 0 to 127.
"""
import sys

source, target = sys.argv[1], sys.argv[2]
data = open(source, "rb").read()[2:]            # (two bytes of load address)
assert len(data) == 128 * 6, len(data)
out = bytearray()
for char in range(128):
    rows = data[char * 6:char * 6 + 6]
    out.append(0)
    for row in rows:
        out.append((row & 0x1f) << 3)           # five pixels, from the left edge
    out.append(0)
open(target, "wb").write(out)
print("wrote", target, len(out), "bytes")
