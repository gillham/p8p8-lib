# Sharing the REU: regions by name (`xmem`)

For the C64 and the C128 (`-target c64`, `-target c128`).  The RAM Expansion
Unit has many users: the compiler's overlays, a library that saves the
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

An address is a `long`; the copies are the `reu` module's
([reu.md](reu.md)), which `xmem` imports.

## Two kinds of region

| | A scratch region (`reserve`) | A kept region (`keep`) |
|---|---|---|
| whose | the program's, for this run | whoever knows its name |
| after the program ends | its entry is dropped when the next program starts | stays, with its contents, until `release` |
| after a reset | the same | stays (the REU keeps its memory over a reset, not over switching off) |
| where | upwards from behind the overlays | downwards from the REU's end |
| its address | the same in every run of the same program on the same REU | where it was made |

A library reserves what it needs under a name of its own (start it with the
library's name: `uilib_save`).  Names are up to 12 characters.

## The routines

| | |
|---|---|
| `xmem.init() -> bool` | finds the REU and the catalog; false without an REU.  Call it once, first.  Nothing of what is kept is touched |
| `xmem.reserve(name, size) -> long` | a scratch region; 0 when there is no room.  The same name again in the same run gives the same region |
| `xmem.keep(name, size) -> long` | the kept region of that name, or a new one; 0 when it cannot be made.  `xmem.found` says which it was; `xmem.region_size`, `xmem.region_used` and `xmem.region_id` describe the one that was found (it may be of another size than asked for) |
| `xmem.find(name) -> long` | the address of a region, 0 when there is none; sets the three `region_` values |
| `xmem.set_used(name, used, id)` | writes into the catalog how many bytes of the region are in use and a number for what they are (a format, a version), for whoever finds it later |
| `xmem.release(name)` | gives a region back |
| `xmem.require() -> bool` | true when everything asked for so far was there.  Otherwise prints what is wrong and returns false: `needs an reu of at least 512 kb` (the smallest it all fits in), `needs more memory than an reu has`, or `the reu is full of kept data` when it would fit were nothing kept there |
| `xmem.free() -> long` | the room between the scratch regions and the kept ones |
| `xmem.present() -> bool`, `xmem.size_kb() -> uword` | |
| `xmem.failed` | set when something asked for was not there |
| `xmem.AVAILABLE` | `true`: this machine's library has extended memory (see "Other machines") |
| `xmem.OVERLAYS` | a constant: `true` when the program has overlays and they are in this extended memory, so that it needs it in any case (see "A build with the REU and one without") |

`size` is a `long`, so a region may be larger than 64 KB.

**What a program does without an REU, or with one that is too small, is the
program's decision.**  The library never stops it.  `reserve` and `keep`
return 0 and set `failed`; a library that cannot do without returns an
error to its caller or does without the feature, and a program that needs
the REU calls `require()` after all the reservations and ends when it says
no.

## Other machines

`%import xmem`, `xstream` and `xrects` work for every target.  Where the
library has no extended memory behind them (all but the C64 and the C128
for now), `xmem.AVAILABLE` is `false`, `init()` returns false, `reserve`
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

## Not there yet

- More containers: a ring (a stream whose front is dropped as it is read)
  and a cache of pages; file to region and back.
- Extended memory behind the module on the Commander X16 (banked RAM) and
  the MEGA65 (attic RAM): there it is the module that says no for now.
- Overlays that are found in the REU from an earlier run, without reading
  their file again.

## Tested

`make reucheck` in the compiler's repository, in VICE: regions with an REU
of 128 KB to 16 MB and without one, on the C64 and the C128; a second
`init()` standing for the next program; programs with overlays and regions
in one REU with the area at 0 and at $080000; the REU's image read on the
host.  Not tried on a real REU or a C64 Ultimate yet, and no program of the
time has been run against a 16 MB REU with a catalog in it.
