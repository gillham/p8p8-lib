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
| `xmem.require() -> bool` | true when everything asked for so far was there.  Otherwise prints what the program needs (`needs an reu of at least 512 kb`, or `the reu is full of kept data`) and returns false |
| `xmem.free() -> long` | the room between the scratch regions and the kept ones |
| `xmem.present() -> bool`, `xmem.size_kb() -> uword` | |
| `xmem.failed` | set when something asked for was not there |
| `xmem.AVAILABLE` | `true`: this target has the module |

`size` is a `long`, so a region may be larger than 64 KB.

**What a program does without an REU, or with one that is too small, is the
program's decision.**  The library never stops it.  `reserve` and `keep`
return 0 and set `failed`; a library that cannot do without returns an
error to its caller or does without the feature, and a program that needs
the REU calls `require()` after all the reservations and ends when it says
no.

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

## Not there yet

- Containers on top of a region (a stream, a ring, a stack of saved
  rectangles, a cache of pages): the next step of the compiler's
  `docs/XMEM-DESIGN.md`.
- The same module for the Commander X16's banked RAM and the MEGA65's attic
  RAM.
- Overlays that are found in the REU from an earlier run, without reading
  their file again.

## Tested

`make reucheck` in the compiler's repository, in VICE: regions with an REU
of 128 KB to 16 MB and without one, on the C64 and the C128; a second
`init()` standing for the next program; programs with overlays and regions
in one REU with the area at 0 and at $080000; the REU's image read on the
host.  Not tried on a real REU or a C64 Ultimate yet, and no program of the
time has been run against a 16 MB REU with a catalog in it.
