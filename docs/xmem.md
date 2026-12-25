# Sharing extended memory: regions by name (`xmem`)

For the C64 and the C128 with a RAM Expansion Unit, the C128's own second
64 KB, the Commander X16's banked RAM and the MEGA65's attic RAM ("Other
machines" below has what differs on each; the examples are the REU's).  Such memory has many users: the compiler's overlays, a library that saves the
screen under its menus, another that receives a download, an editor's text.
`xmem` is where they all ask for their part, so that none of them has to
know about the others, and so that what one program leaves for the next is
still there.

```prog8
%import xmem

main {
    sub start() {
        void xmem.init()
        long screens = xmem.reserve("screens", 16384)       ; for this run
        long text = xmem.keep("mytext", 65536)              ; stays
        if not xmem.require()
            return                                          ; it said what is needed
        if xmem.found {
            ; the text of an earlier run is there: xmem.region_used bytes of it
        }
        reu.stash($0400, screens, 1000)
    }
}
```

An address is a `long`.  The copies are `xmem.stash` and `xmem.fetch`, the
same on every machine; on the C64 and the C128 they are the `reu` module's
([reu.md](reu.md)), which can be called as well.

## Two kinds of region

| | A scratch region (`reserve`) | A kept region (`keep`) |
|---|---|---|
| whose | the program's, for this run | whoever knows its name |
| after the program ends | its entry is dropped when the next program starts | stays, with its contents, until `release` |
| after a reset | the same | stays (the REU keeps its memory over a reset, not over switching off) |
| where | upwards from behind the overlays | downwards from the REU's end |
| its address | the same in every run of the same program on the same REU | where it was made |

A kept region outlasts a reset, and so does everything in it.  That is
wrong for a record of what the machine was doing: a list of open network
connections or files kept there would still say "open" after a reset that
closed them, and the next program would act on it.  Such a record stays in
main memory, which a reset clears, or it carries something that tells a
reset has come in between (a number in main memory that is made anew at
every start, and compared).

A library reserves what it needs under a name of its own (start it with the
library's name: `uilib_save`).  Names are up to 12 characters; a longer one is cut to 12, so two that
start alike would be one region.  A region
starts at a multiple of 256 bytes and its size is rounded up to one.

## The routines

| | |
|---|---|
| `xmem.init() -> bool` | finds the REU and the catalog; false without an REU.  Call it once, first.  Nothing of what is kept is touched |
| `xmem.reserve(name, size) -> long` | a scratch region; 0 when there is no room, or when `size` is 0.  The same name again in the same run gives the same region |
| `xmem.keep(name, size) -> long` | the kept region of that name, or a new one; 0 when it cannot be made (no room, or a `size` of 0).  `xmem.found` says which it was; `xmem.region_size`, `xmem.region_used` and `xmem.region_id` describe the one that was found (it may be of another size than asked for) |
| `xmem.find(name) -> long` | the address of a region, 0 when there is none; sets the three `region_` values |
| `xmem.set_used(name, used, id)` | writes into the catalog how many bytes of the region are in use and a number for what they are (a format, a version), for whoever finds it later |
| `xmem.release(name)` | gives a region back |
| `xmem.require() -> bool` | true when everything asked for so far was there.  Otherwise prints what is wrong and returns false: `needs an reu of at least 512 kb` (the smallest it all fits in), `needs more memory than an reu has`, or `the reu is full of kept data` when it would fit were nothing kept there |
| `xmem.free() -> long` | the room between the scratch regions and the kept ones |
| `xmem.stash(address, at, count)`, `xmem.fetch(address, at, count)` | copies between main memory and an address of the extended memory |
| `xmem.stash_rect(address, width, height, stride, at)`, `xmem.fetch_rect(...)` | rectangles, as `reu`'s |
| `xmem.fill(at, count, value)` | |
| `xmem.map(at) -> uword`, `xmem.map_room(at) -> uword` | where `xmem.MAPPED`: the address in main memory where that byte can be used, and how many bytes from there on are in the same window; 0 elsewhere |
| `xmem.present() -> bool`, `xmem.size_kb() -> uword` | |
| `xmem.failed` | set when something asked for was not there |
| `xmem.AVAILABLE` | `true`: this machine's library has extended memory (see "Other machines") |
| `xmem.ALWAYS` | a constant: `true` where every machine of the kind has the memory (the X16), so that using it makes no program need more than before |
| `xmem.MAPPED` | a constant: `true` where the memory can be used in place (the X16), `false` where it is only copied (the REU) |
| `xmem.OVERLAYS` | a constant: `true` when the program has overlays and they are in this extended memory, so that it needs it in any case (see "A build with the REU and one without") |

`size` is a `long`, so a region may be larger than 64 KB.

**What a program does without an REU, or with one that is too small, is the
program's decision.**  The library never stops it.  `reserve` and `keep`
return 0 and set `failed`; a library that cannot do without returns an
error to its caller or does without the feature, and a program that needs
the REU calls `require()` after all the reservations and ends when it says
no.

## Other machines

`%import xmem`, `xstream`, `xrects` and `xpages` work for every target.
A device says how large its catalog is (`xdev.SLOTS`, 126 entries where it
has `$1000` bytes) and whether overlays can be in its memory
(`xdev.OVERLAYS`).

| Machine | Behind `xmem` | |
|---|---|---|
| C64 | the REU | copied; `ALWAYS` false; the area at 0 or $080000 |
| C128 | the REU when there is one, else RAM bank 1 (62 KB) | copied; `ALWAYS` true |
| Commander X16 | the banked RAM | used in place or copied; `ALWAYS` true |
| MEGA65 | the attic RAM | copied by DMA; `ALWAYS` false (some boards have none) |
| Picocomputer 6502 | XRAM, 64 KB | copied; `ALWAYS` true; an address is the far address |
| Foenix F256 | the RAM beyond the program's 64 KB: 448 KB, or 1936 KB of a machine with 2 MB | used in place or copied; `ALWAYS` true; an address is the address in the RAM |
| every other | nothing yet | `AVAILABLE` false |

**The C128.**  With an REU everything is as on the C64.  Without one, `xmem`
uses the machine's second 64 KB, RAM bank 1, from $0400 to $fbff: 62 KB, so
`xmem.init()` is true on every C128.  Which it is, is decided when the
program runs.  A copy to or from bank 1 changes banks for every byte and
takes about 25 ms a kilobyte, with interrupts off; its loop is put into
BASIC's input buffer at $0200, which a program does not use while it
runs.  Bank 1 keeps its contents over a reset.  A program with overlays
needs the REU as before.

**The MEGA65.**  The attic RAM is at $8000000 and is copied by the DMA
controller.  A program's overlays are its first 128 KB, so address 0 of
`xmem` is $8020000 in every program; `init()` finds how far the memory
reaches (8 MB on a MEGA65 and in xmega65: 8,064 KB for `xmem`).  A board
without attic RAM (the Nexys boards) has no extended memory: `init()` is
false there.  Tried in xmega65 only.

**The Foenix F256.**  The machine's RAM is in blocks of 8 KB; a program
has blocks 0 to 5 and the kernel 6 and 7, and `xmem` has blocks `$08` to
`$3f`, the 448 KB that every F256 has beyond that.  On an F256K2 or a
Jr.Jr. with a 2x core that reaches all 2 MB through the MMU (the Wildbits
cores from 02020109 on, October 2026; `xmem.init()` tries whether the MMU
takes it) the area goes on to `$1f3fff`, 1936 KB: the kernel's monitor
keeps the last 48 KB.  `xdev.wide` says which it is.  An address is the address in the RAM
itself, from `$010000`: the one the DMA controller, VICKY (a bitmap, a
tile map, a sprite's pixels) and `farmem` take.  So a bitmap can be a
region.  Copies go through the slot at `$a000`-`$bfff`: a program that
uses `xmem` ends below `$a000` (the assembler says so when it does not).
`xmem.map()` leaves the block there; `xdev.window(xdev.OWN_BLOCK)` is the
program's own memory again.  A program's overlays are in the first of
those blocks (overlay n is block 7+n) and the area begins after the
highest one, so programs that share kept regions have the same number
of overlays.  A program that has chosen RAM for itself sets
`xdev.first_block` and `xdev.end_block` before `xmem.init()`.  The RAM is
not cleared between programs, so a kept region should be there for the
next one: that was tried only as a second `init()` in one program.

**The Picocomputer 6502.**  XRAM is the extended memory, all 64 KB of it
by default, and on this machine it is also where the video, the keyboard's
bits and the sound chips have what the program gives them.  So a program
and its libraries ask `xmem` for those too:

```
void xmem.init()
long cells = xmem.reserve("screen", 80 * 30 * 2)
long config = xmem.reserve("screen.conf", 16)
rp6502_vga.chars_config(lsw(config), 80, 30, lsw(cells), rp6502_vga.BUILTIN, rp6502_vga.BUILTIN)
```

An address is the one the compiler has for XRAM as far memory, `$10000` to
`$1ffff`: `@(cells + 5)` is that byte, and the low word (`lsw`) is the
address that `rp6502_xram` and the machine's devices take.  A region
starts at a multiple of 256, which is even, as a config and a palette must
be.  What is different here:

- The catalog is 512 bytes (not 4 KB) at the start of the area, with room
  for 13 names; 65,024 bytes are left.
- `xdev.start`, set before `xmem.init()`, moves the area's start up and
  leaves the XRAM below it alone: `xdev.start = $9700` for a program that
  uses the `graphics` module, whose bitmap and config are at `$0000` to
  `$960d`.  Programs that share kept regions use the same start.
- A program's overlays are files in its ROM file and take nothing of XRAM:
  `xmem.OVERLAYS` is false.
- XRAM is not cleared when another program is loaded or started
  (`rp6502_process.exec`), so a kept region is found by the next program.
  It is gone when the machine is switched off, and the emulator starts
  with XRAM filled at random, which is no catalog.
- A program that does not use `xmem` writes where it likes.  Kept data is
  safe among programs that ask.

The copies go through the machine's portal 0 (`rp6502.ria_addr0`), so a
program that uses that portal itself sets it again after a copy.

**The Commander X16.**  An address of `xmem` counts through the RAM banks,
8 KB each, from the first bank that is not an overlay's: bank 1 in a
program without overlays, the bank after the highest overlay's in one with
(overlay n is RAM bank n).  A machine with 512 KB has 504 KB there.  What
differs from the REU:

- Copies go through the window at `$a000`: the bank is chosen, the bytes
  are moved, and the bank that was chosen before is chosen again.  So the
  main memory end of a copy must not itself be in `$a000-$bfff`.
- `xmem.map(at)` chooses the bank of that address and returns where the
  byte is; the bank stays chosen.  `xmem.map_room(at)` says how many bytes
  from there on are in the same bank.
- A program that chooses banks itself (`cx16.rambank`) and uses `xmem`
  keeps its own data in a region that it asks for, not in a bank it picked:
  nothing stops the two from meeting otherwise.
- The banked RAM keeps its contents over a reset, so kept regions work as
  on the REU.  There is no second place for the area.
- `xmem.OVERLAYS` is `true` in a program with overlays here too, and
  `xmem.ALWAYS` is `true` in every program, so a library's default can be
  `const bool USE_XMEM = xmem.OVERLAYS or xmem.ALWAYS`.

**Where there is none.**  `xmem.AVAILABLE` is `false`, `init()` returns false, `reserve`
and `keep` return 0, and the containers' `open` fails.  So code shared
between machines is written once:

```prog8
if xmem.AVAILABLE and want_xmem {
    ...                 ; left out of the program where AVAILABLE is false
}
```

`AVAILABLE` says what the machine's library has, not whether an REU is
plugged in (that is `xmem.init()`, when the program runs) and not whether
this program is meant to use it.

### A build with the REU and one without

Whether a program is built to use extended memory is the program's
choice, and it is a constant of its own, in a module of its own, which is
what the compiler folds:

```prog8
; myprog_features.p8
myprog_features {
    const bool USE_XMEM = true
}
```

```prog8
if xmem.AVAILABLE and myprog_features.USE_XMEM {
    void xrects.save(&under, corner, 20, 8, 40)
}
else {
    ...                 ; the buffer in main memory
}
```

With `USE_XMEM` false nothing of `xmem` is in the program.  A library does
the same with a features module of its own that has the default, and a
program that wants it otherwise puts its own copy of that module in a
directory that comes first in `-srcdirs` (a module is taken from the first
directory that has it).  Two builds of one program are then two
directories, each with one small file, and no second target.

**A default that follows the overlays.**  A program with overlays on the
C64 or the C128 needs the REU already.  `xmem.OVERLAYS` is a constant that
is `true` in such a program and `false` in every other (also with
`-nooverlays`, and on machines where overlays are somewhere else).  So a
library's default can be

```prog8
mylib_features {
    ; in the REU when the program needs one anyway
    const bool USE_XMEM = xmem.OVERLAYS
}
```

and a program with overlays gets the library's data out of main memory
without doing anything, a program without them stays as it was and has
nothing of `xmem` in it, and either can still say otherwise with its own
features module.  One thing changes for the program with overlays: the REU
has to have room for what the library reserves as well.  On an REU that
the overlays nearly fill, `xmem.require()` says what is missing.

(`xmem.OVERLAYS` is `p8c_build.OVERLAYS`, which p8p8's compiler sets; with
another compiler it is `false`.)

## Where things are

```
area + $0000    the catalog ($1000 bytes)
area + $1000    the program's overlays, $1000 bytes each (overlay n at n * $1000)
behind them     scratch regions, upwards
the REU's end   kept regions, downwards
```

`area` is address 0, or $080000 on an REU of 2 MB or more: the first 512 KB
are then left to programs that know no more than that (many of the time do
not), so that what is kept survives running one of them.  When a catalog is
found at either place, the area is there.  `xmem.base_bank` is 0 or 8 after
`init()`.  A program without overlays can say where a new area is to be by
setting `xmem.base_choice` to 0 or 8 before `init()`; one with overlays has
that in its target file (`overlay_store`).

A program that only looks for an REU by writing into each of its banks can
still damage a byte or two of every bank; the catalog's entries have
checksums, and an entry that does not add up is treated as not there.

## The next program

`init()` drops the entries of scratch regions that it finds: they were an
earlier program's.  Kept regions are left alone, and nothing new is put
where one is.  So

- an editor keeps its text in a kept region and finds it after a crash and
  a reset;
- a program leaves a download or a compiled file for the one that is
  started next;
- on the host, `tools/reucat.py` of the compiler's repository lists the
  catalog of an REU image (VICE's `-reuimage`, a C64 Ultimate's saved REU)
  and writes a region's bytes to a file:

```
$ tools/reucat.py reu.img
REU image of 2048 KB; the area starts at $080000; kept regions from $1ff000 up
name         kind     address       size      used     id
scratch      scratch  $081000     20000         0      0
note         kept     $1ff000      4096        19     42
$ tools/reucat.py reu.img note -o note.bin
```

(A name is stored as the C64 has it; the script shows and takes it in small
letters.)

A kept region's room is free again after `release` when no other kept
region lies below it.

## With overlays

Nothing to do: the regions start behind the program's overlays, and the
overlays' own code and `xmem` agree where the area is.  A program with
overlays that finds kept data where its overlays belong ends with
`?reu full: kept data where overlays go` at its first call into one.

## Containers

Two modules use a region for one thing each, so that a library does not
write that itself.  Each keeps its state in a few bytes of the caller's,
whose address is the first argument of every routine; a program has as
many streams and stacks as it has such arrays.

### A stream: `xstream`

Bytes appended at the end and read at any position, for what is longer
than main memory has room for: a download, a file on its way between two
devices, a log.

```prog8
%import xstream

ubyte[xstream.STATE] download
ubyte[512] buffer
...
if xstream.open(&download, "download", 200000) {
    ; each piece as it arrives
    void xstream.append(&download, &buffer, received)
    ...
    ; and later, out to a file
    long position = 0
    repeat {
        uword got = xstream.read(&download, position, &buffer, 512)
        if got == 0
            break
        void diskio.f_write(&buffer, got)
        position += got
    }
}
```

| | |
|---|---|
| `xstream.open(state, name, size) -> bool` | a stream in a scratch region of that name; false when there is no room |
| `xstream.open_kept(state, name, size) -> bool` | a stream in a kept region: what was left in it is its contents (`xmem.found`, `xmem.region_id`) |
| `xstream.keep(state, name, id)` | writes a kept stream's length and a number for its contents into the catalog; another program finds it from then on |
| `xstream.make(state, base, size)` | a stream in a region the caller has |
| `xstream.append(state, address, count) -> bool` | false, and nothing appended, when it does not fit |
| `xstream.read(state, position, address, count) -> uword` | up to `count` bytes from `position`; how many there were |
| `xstream.length(state) -> long`, `xstream.room(state) -> long` | |
| `xstream.truncate(state, length)`, `xstream.clear(state)` | |

`size`, `position` and the lengths are `long`; `count` is a `uword`.

### A stack of rectangles: `xrects`

What is under a menu, a dialog or a window, saved before it is drawn and
put back when it goes, with no buffer in main memory.

```prog8
%import xrects

ubyte[xrects.STATE] under
...
void xrects.open(&under, "under", 16384)
; a window of 20 columns and 8 rows at row 5, column 10: its characters, its colours
void xrects.save(&under, $0400 + 5*40 + 10, 20, 8, 40)
void xrects.save(&under, $d800 + 5*40 + 10, 20, 8, 40)
... draw the window, use it ...
void xrects.restore(&under)         ; the colours
void xrects.restore(&under)         ; the characters
```

| | |
|---|---|
| `xrects.open(state, name, size) -> bool` | a stack in a scratch region of that name |
| `xrects.make(state, base, size)` | a stack in a region the caller has |
| `xrects.save(state, address, width, height, stride) -> bool` | saves `height` rows of `width` bytes, `stride` apart; false, and nothing saved, when it does not fit (it takes `width * height + 6` bytes) |
| `xrects.restore(state) -> bool` | puts the rectangle saved last back where it came from; false when there is none |
| `xrects.drop(state) -> bool` | takes it off the stack without putting it back |
| `xrects.depth(state) -> uword`, `xrects.room(state) -> long`, `xrects.clear(state)` | |

(`push` and `pop` are words of the language, so the routines are `save` and
`restore`.)

### Pages: `xpages`

A large thing in pieces of one size, of which a few are in main memory at a
time: an editor's text, a table.  `map` gives a page's bytes to read and
write; only the page mapped last may be used.

```prog8
%import xpages

ubyte[xpages.STATE] text
uword slots = memory("slots", 4096, 1)      ; four slots of 1 KB
...
void xpages.open(&text, "text", 128, 1024, slots, 4)
uword ptr = xpages.map(&text, 17)
ptr[5] = 'x'
xpages.changed(&text)                       ; it was written to
```

On the REU a page is fetched into one of up to four slots of main memory,
and the slot used longest ago is written back, if it was changed, when its
place is needed.  On the X16 nothing is copied and no slots are needed:
`map` chooses the page's bank (a page size is a power of two there, 8192
at most).  The calls are the same.  A page's size is a multiple of 256
bytes everywhere.

The state of the pages used last is worked on in the module's own memory,
so a program with one set of pages pays nothing for the state being the
caller's; with several, 34 bytes are copied each way when it changes from
one to another.

| | |
|---|---|
| `xpages.open(state, name, pages, page_size, slots, slot_count) -> bool` | pages in a scratch region of that name.  `slots` is `slot_count * page_size` bytes of main memory in one piece |
| `xpages.slot(state, n, address)` | slot `n` (0 to 3) is at this address, not behind the one before: for a program whose free memory is in several pieces.  After `open` or `make` |
| `xpages.make(state, base, pages, page_size, slots, slot_count)` | pages in a region the caller has (a kept one, say), from `base` on; pass `xpages.aligned(base, page_size)` so that it also works where pages are used in place |
| `xpages.map(state, page) -> uword` | the page's bytes, until the next `map`; 0 for a page that is not there |
| `xpages.changed(state)` | the page mapped last was written to |
| `xpages.sync(state)` | writes every changed page back: extended memory then has what main memory has |
| `xpages.discard(state)` | forgets what is in the slots without writing it |
| `xpages.address_of(state, page) -> long` | where a page is in extended memory |
| `xpages.count(state)`, `xpages.page_size(state)` | |

Bytes from one page to another go through a buffer of the caller's, a
piece at a time.  Call `sync` before the program ends when the pages are in
a kept region.

## Not there yet

- More containers: a ring (a stream whose front is dropped as it is read);
  file to region and back.
- Extended memory behind the module on the Atari 130XE, the Apple II's
  auxiliary memory and the TRS-80 Model 4's second 64 KB: there it is the
  module that says no for now.  On a MEGA65 without attic RAM, its chip RAM
  banks 4 and 5.
- A smaller `xmem` still.  A program that finds the memory, keeps a
  region, has pages in it and copies both ways is larger by 3.0 KB on the
  C64 (C128 3.5, X16 2.9, MEGA65 4.7), of which some 590 bytes are the
  REU's driver; the catalog and the page cache are in assembly.  What is
  left is mostly `init`, `keep`/`reserve` and the REU's detection.

## Tested

`make reucheck` in the compiler's repository.  On the F256, in MAME's
F256K (`make f256cmp`) and on an F256K2 (there also the 2 MB, with the
core 02020113): regions, copies over a block's end, a region in
place, a second `init()`.  On the MEGA65, in xmega65,
and on the C128 without an REU, in x128: regions, pages (and on the MEGA65
the stream and the stack).  On the X16, in x16emu:
regions with a second `init()`, the stream and the stack, pages in place,
and regions beside a program's overlays.  In VICE: regions with an REU
of 128 KB to 16 MB and without one, on the C64 and the C128; a second
`init()` standing for the next program; programs with overlays and regions
in one REU with the area at 0 and at $080000; the REU's image read on the
host.  Not tried on a real REU or a C64 Ultimate yet, and no program of the
time has been run against a 16 MB REU with a catalog in it.

## The catalog's layout

For a tool that reads the catalog without this module (`tools/reucat.py`,
a control program on another machine).  It is version 1, and it stays: a
change that moves anything gets another version number in the header, so
a reader checks that byte.

The catalog is at the start of the area (on the Picocomputer: XRAM `$0000`,
or `xdev.start`).  All numbers have their low byte first.

| At | |
|---|---|
| `$10` | the header, 16 bytes: `P8XM`, the version (1), the area's 64 KB bank, two bytes of 0, the floor (4), two of 0, a checksum (2) |
| `$40 + 32 * n` | entry n, 32 bytes.  126 entries where the catalog is `$1000` bytes; 14 on the Picocomputer.  Entry 0 is the program's overlays |

| In an entry | |
|---|---|
| 0 | the name, 12 bytes, filled up with 0 |
| 12 | the region's address in the memory, 4 bytes (on the Picocomputer the far address: `$00`, the high byte of the XRAM address, `$01`, `$00`) |
| 16 | its size, 4 bytes |
| 20 | the bytes in use, 4 bytes (`set_used`) |
| 24 | the id, 2 bytes (`set_used`) |
| 26 | the kind: 0 free, 1 scratch, 2 kept, 3 the overlays |
| 27 | three bytes of 0 |
| 30 | a checksum, 2 bytes: the sum of the 30 bytes before it, and `$a55a` |

An address and a size are multiples of 256.
