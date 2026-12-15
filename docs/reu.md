# The RAM Expansion Unit (`reu`)

For the C64 and the C128 (`-target c64`, `-target c128`): finding a RAM
Expansion Unit (a 1700, 1764 or 1750, or what is compatible with them, up to
16 MB) and copying between main memory and its own.

```prog8
%import reu

main {
    ubyte[200] text
    sub start() {
        if reu.detect() == 0 {
            txt.print("no reu\n")
            return
        }
        reu.stash(&text, $012000, 200)      ; main memory to the REU
        reu.fetch(&text, $012000, 200)      ; and back
    }
}
```

An address in the REU is a `long`, from 0 to the REU's size.

**This is the lowest layer.**  Nothing here says who may use which part of
the REU.  That is `xmem` ([xmem.md](xmem.md)): it gives out regions by name,
keeps them apart from each other, from the compiler's overlays and from
what an earlier program left, and returns the address to use with the
copies below.  A program or a library that keeps anything in the REU asks
there.

## Finding it

| | |
|---|---|
| `reu.detect() -> uword` | the size in KB, 0 without an REU.  Sets `reu.present` and `reu.banks` |
| `reu.present` | `bool` |
| `reu.banks` | the number of 64 KB banks: 2 (128 KB) to 256 (16 MB) |
| `reu.size_kb() -> uword`, `reu.size() -> long` | the size again, in KB and as the first address past the end |

`detect()` leaves the REU's memory as it was: it swaps a marker into the
last 8 bytes of bank 1, 2, 4 ... and swaps it out again.  So what an
earlier program left in the REU, or the same program before a reset, is
still there.

## Copies

| | |
|---|---|
| `reu.stash(address, reuaddress, count)` | main memory to the REU |
| `reu.fetch(address, reuaddress, count)` | the REU to main memory |
| `reu.exchange(address, reuaddress, count)` | the two change places (`swap` is a word of the language) |
| `reu.verify(address, reuaddress, count) -> bool` | are they the same? |
| `reu.fill(reuaddress, count, value)` | set bytes of the REU; `count` is a `long` |
| `reu.stash_rect(address, width, height, stride, reuaddress)` | `height` rows of `width` bytes, each `stride` bytes after the one before, to consecutive bytes in the REU |
| `reu.fetch_rect(address, width, height, stride, reuaddress)` | the other way |

- `count` is a `uword`, up to 65535; 0 copies nothing.
- A copy may cross from one 64 KB bank of the REU into the next: it is made
  in two parts.
- A rectangle is for a piece of the screen: `reu.stash_rect($0400 + 5*40 +
  10, 20, 8, 40, at)` saves 20 columns of 8 rows from row 5, column 10
  (160 bytes), and the same call with `$d800` saves their colours.

## What the copy sees of main memory

What the processor sees.  I/O is always there, since the REU's registers
are I/O: `$d000-$dfff` is the chips and the colour RAM, never the RAM under
them.  For the RAM under a ROM set `reu.memory_config` to the value of the
processor port (`$01`) that the copy is to be made with, and back to 0:

```prog8
reu.memory_config = $35             ; all RAM, and I/O
reu.stash($e000, at, $2000)         ; the RAM under the KERNAL
reu.memory_config = 0
```

The value has to keep I/O in.  A Prog8 program has BASIC's ROM out already
unless it uses floats.  On the C128 the MMU decides what is where and
`memory_config` does nothing.

## Interrupts and other users

Every copy writes all of the REU's registers it depends on and then starts
the transfer, with interrupts off from the first to the last.  So

- it does not matter what someone else left in the registers (another
  library, a call into an overlay, which fetches code from the REU);
- an interrupt routine that writes the REU's registers itself does not
  disturb a copy of the main program;
- an NMI routine cannot be held off: one that uses the REU by its registers
  has to save `$df02-$df0a` first and put them back.

The routines themselves are not for an interrupt routine to call while the
main program may be inside one of them: like every subroutine of Prog8
they keep their arguments in fixed places, and the second call would
overwrite the first one's.  A program that copies from an interrupt
routine and from the main program turns interrupts off around the main
program's copies (`sys.irqsafe_set_irqd()`, `sys.irqsafe_clear_irqd()`).

Do not write the REU's registers yourself around these routines.

## Speed

The REU moves about a byte a microsecond on a C64: a kilobyte in a
millisecond, during which the processor stands still.  On a machine with a
turbo mode the transfer does not get as much faster as the processor does,
so there a copy weighs more against the code around it.

Measured on a C64 Ultimate (fetches of 3.8 KB): about 1.25 microseconds a
byte at 1 MHz and about 0.27 at its 64 MHz, so the transfer is some 4.6
times faster where the processor is 64 times faster.  As a guide for what a
copy costs beside other work: a network receive of 892 bytes that is
stashed at once takes about 0.24 ms more at 64 MHz (some 7% of a download
at that machine's full speed of about 240 KB a second) and about 1.1 ms
more at 1 MHz.

## Tested

`make reucheck` in the compiler's repository: in VICE's `x64sc` with an REU
of 128, 256, 512, 1024, 2048, 4096, 8192 and 16384 KB and without one, and
in `x128` with 512 KB and without.  Not tried on a real REU or a C64
Ultimate yet.
