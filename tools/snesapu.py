#!/usr/bin/env python3
"""Writes targets/snes/apu.bin: what the snes target's library sends to the SNES's sound
processor (an SPC700 with 64 KB of its own) when a program starts.

    python3 tools/snesapu.py targets/snes/apu.bin

64tass has no SPC700, so the few instructions of the driver are written here as bytes.
The block is loaded at $0200 of the sound processor's memory:

    $0200  the directory of samples: four entries of start and loop address
    $0210  four samples of one BRR block (16 steps) each, looped: a square wave, a
           pulse of a quarter, a triangle, a sawtooth
    $0240  the driver: it waits for port 0 to change, writes the value of port 2 to
           the DSP register whose number is in port 1, and answers by copying port 0

The library's syslib.p8 has the same numbers (APU_LOAD, APU_START, APU_READY).
"""
import sys

LOAD = 0x0200
SAMPLES = 0x0210
START = 0x0240
READY = 0x5a


def brr(steps):
    """one block of 16 steps (-8 to 7), with range 12, no filter, the last and looped"""
    assert len(steps) == 16 and all(-8 <= s <= 7 for s in steps)
    out = [0xc3]
    for at in range(0, 16, 2):
        out.append(((steps[at] & 15) << 4) | (steps[at + 1] & 15))
    return out


WAVES = [
    [7] * 8 + [-7] * 8,
    [7] * 4 + [-7] * 12,
    [0, 2, 4, 6, 7, 6, 4, 2, 0, -2, -4, -6, -7, -6, -4, -2],
    [-8, -7, -6, -5, -4, -3, -2, -1, 0, 1, 2, 3, 4, 5, 6, 7],
]

DRIVER = [
    0xe4, 0xf4,         # mov a,$f4      what the loader left in port 0
    0xc4, 0x00,         # mov $00,a
    0x8f, READY, 0xf5,  # mov $f5,#READY the main processor waits for this
    # loop:
    0xe4, 0xf4,         # mov a,$f4
    0x64, 0x00,         # cmp a,$00
    0xf0, 0xfa,         # beq loop
    0xc4, 0x00,         # mov $00,a
    0xe4, 0xf5,         # mov a,$f5      the register
    0xc4, 0xf2,         # mov $f2,a
    0xe4, 0xf6,         # mov a,$f6      its value
    0xc4, 0xf3,         # mov $f3,a
    0xe4, 0x00,         # mov a,$00
    0xc4, 0xf4,         # mov $f4,a      done
    0x2f, 0xea,         # bra loop
]


def main():
    block = []
    for n in range(len(WAVES)):
        at = SAMPLES + 9 * n
        block += [at & 255, at >> 8, at & 255, at >> 8]
    assert LOAD + len(block) == SAMPLES
    for wave in WAVES:
        block += brr(wave)
    block += [0] * (START - LOAD - len(block))
    block += DRIVER
    assert len(block) < 256
    with open(sys.argv[1], "wb") as f:
        f.write(bytes(block))
    print("%d bytes, loaded at $%04x, started at $%04x" % (len(block), LOAD, START))


main()
