# MEGA65 game development in Prog8: SDK reference

What p8p8's `mega65` target gives a program today, how to reach the rest of
the machine by hand until the library has routines for it, and the list of
what is still to be added before a game moves over from the GameTank, the
NES, the SNES or the Genesis as easily as it does between those.

**The target is a beginning.**  It has what a text program needs, memory
beyond 64 KB, code in overlays, the frame interrupt, the DMA controller's
jobs, colours, a screen of tiles that scrolls, a picture of pixels with two
pages, the sprites, the joysticks, the SIDs' voices and files from the SD
card (section 5).  Sections 6 to 9 show how these work underneath, done with
the registers, and section 11 is what is still to come.

Every statement about the machine is marked by where it comes from:

- **run**: a program in this document was built with `p8c -target mega65` and
  run in xmega65 (Xemu), and did what is said.  Nothing here has run on a
  MEGA65 itself.
- no mark: from the MEGA65 Book or the core's register list (section 13),
  not tried here.
- **open**: the sources disagree or say nothing; try it before relying on it.

## 1. The machine in one page

| | |
|---|---|
| CPU | 45GS02 at 40.5 MHz: a 65CE02 (Z register, base page, 16-bit stack pointer, long branches) with a 32-bit Q register made of A, X, Y, Z.  p8c writes its `long` arithmetic with the Q instructions and multiplies and divides with the machine's arithmetic unit; `-cpu 6502` writes plain 6502 code |
| Address space | 28 bits.  A program sees 64 KB of it at a time, and reaches the rest with far addresses (section 4) |
| Chip RAM | 384 KB, `$0000000-$005ffff` (banks 0 to 5).  Banks 2 and 3 hold the ROM (write protected RAM).  The picture and the sound can only come from chip RAM |
| Attic RAM | 8 MB at `$8000000`, on the MEGA65 and in Xemu (not on the Nexys boards).  Slower, and not visible to the picture or the sound: a store, to copy from |
| Colour RAM | 32 KB at `$ff80000`; its first 2 KB are also at `$d800` |
| Picture | 320 or 640 by 200 or 400; 40 or 80 columns of characters, or any number up to 1024 in a row |
| Characters | the C64's, or full colour: 8 by 8 pixels of 256 colours (64 bytes), or 16 by 8 of 16 colours.  8192 of them, anywhere in the first 512 KB; each cell can be flipped both ways |
| Layers | as many as fit in a raster line: a row of cells can go back and draw over itself (the raster rewrite buffer), which also makes any number of software sprites |
| Sprites | 8, each up to 64 pixels wide of 2 colours or 16 wide of 16 colours, and up to 255 high |
| Colours | 256 of 16 million (8 bits each of red, green, blue), in four palettes: one each for the characters, the sprites and the alternate characters |
| DMA | copies 20 MB a second and fills 40 MB a second anywhere in the 28 bits, with a transparent value, steps of fractions (scaling) and line drawing: about 400 KB copied in a frame |
| Sound | four SIDs; four channels that play samples of 8 or 16 bits from chip RAM by themselves; a mixer |
| Arithmetic | 32 by 32 bit multiplication in one cycle, division in 20 |
| Controllers | two joystick ports (one button; two more on pads that have them), the keyboard with a queue of typed characters |
| Storage | the SD card (files loaded to any address by the hypervisor), disk images and the floppy drive through the KERNAL |
| Frame | 50 or 60 a second (PAL or NTSC, the user's choice) |

## 2. A program

### 2.1 Skeleton

```prog8
%import textio
%zeropage basicsafe

main {
    sub start() {
        txt.print("hello from the mega65\n")
    }
}
```

The program is a `.prg` that loads at `$2001` and starts with `RUN` from
BASIC 65.  Before `start` the library switches the registers of the VIC-IV on
(the "MEGA65 personality": `$47`, `$53` into `$d02f`), maps the KERNAL at
`$e000`, makes `$d000-$dfff` the I/O registers and turns the function keys'
texts off.  At the end the program returns to BASIC; if it used zero page
that BASIC needs (`%zeropage` other than `basicsafe`) it resets the machine
instead.

A game never returns: it ends `start` with its `repeat { }`.

### 2.2 Build and run

```
p8c -target mega65 game.p8
xmega65 -prg game.prg                                   # in a window
xmega65 -prg game.prg -hdosvirt -hdosdir assets         # the directory "assets" is the SD card
xmega65 -headless -sleepless -besure -prg t.prg -prgexit -dumpscreen t.txt
```

The last line is for tests: no window, full speed, and when the program is
back at `READY.` Xemu ends and writes the text screen to a file (**run**:
`make emucmp65` runs p8p8's test programs this way).  A program that does
not end is stopped with `kill -TERM`, and Xemu then still writes
`-dumpscreen`, `-dumpmem` (the 384 KB of chip RAM) and, when it has a window,
`-screenshot` (**run**).  `-videostd 0` is PAL, `1` NTSC.

On the machine: copy the `.prg` (and the data files) to the SD card, or send
it with `m65 -F -r game.prg` over the serial adapter.

### 2.3 Space

| | |
|---|---|
| The program and its variables | `$2001` to `$bfff`: 40 KB.  With overlays (section 4.3) it ends below `$a000` |
| Variables in the zero page | `%zeropage basicsafe`: 13 bytes; `kernalsafe`: about 120; `full`: about 230 (then neither BASIC nor the KERNAL's interrupt may run) |
| `$1600-$1eff` | free in bank 0 by the KERNAL's promise: a place for tables that must sit at a fixed, aligned address (sections 6.3 and 9.1) |
| `$1fe0-$1fff` | the virtual registers `cx16.r0` to `cx16.r15` |
| `$c000-$cfff` | free RAM, as long as the program does not map the ROM there |
| Banks 4 and 5 | 128 KB of chip RAM that only BASIC's graphics use: for characters, screens, sprites and samples (section 4) |
| Bank 1 | `$12000-$1f6ff` is free; the DOS has the first 8 KB, and the colour RAM shows through at `$1f800`.  `mega65_fb` keeps its cells at `$1a000-$1afff`, which leaves `$12000-$19fff` in one piece: room for a network stack mapped in at `$12000` |
| Attic RAM | 8 MB at `$8000000` |

## 3. Rules

1. **Disk access by the KERNAL switches the VIC-IV's registers off.**  After
   every `diskio` call or KERNAL `LOAD`, write `$47` and `$53` to `$d02f`
   again before touching a register above `$d030`.
2. **The base page register must be 0 and `$e000` must be the KERNAL
   whenever a KERNAL routine runs**, its interrupt included.  The library
   leaves both as they are.
3. **Z is 0 when the program returns**: BASIC and the KERNAL want it so.
   The code p8c writes leaves Z at 0 wherever it used it and does not count
   on finding it 0; the library's routines set it before they use it
   (**run**: in a program compiled as 6502 code it was 8 at one point, and a
   `sta [zp],z` of the library's went eight bytes wrong).  Assembly of the
   program's own does the same: `ldz #0` before `(zp),z` or `[zp],z`, and
   again at its end if it changed Z.
4. **No `nop` before an instruction with `(zp),z`**: `$ea` in front of it
   makes it take a 32-bit pointer.  After a hypervisor call the Book writes
   `clv` for this reason.
5. **`map` holds every interrupt off until `eom`**, the NMI too, and `eom`
   lets them in even if they were off before.  Neither the mapping nor B nor
   Z is saved when an interrupt comes: a handler that changes one puts it
   back.
6. **The VIC-II's registers move the VIC-IV's** ("hot registers"): a write to
   `$d011`, `$d016`, `$d018`, `$d031` or the bank bits of `$dd00` sets the
   borders, the screen's address and size, the character address and the
   sprite pointers' address again from the C64's meaning of them.  A program
   that sets those itself first clears bit 7 of `$d05d`.
7. **A program runs at 40 MHz**: the library's start sets it (BASIC 65 has
   it so already, unless `SPEED` was typed) and the end puts back what was.
   `mega65.speed(1)` and `mega65.speed(40)` change it meanwhile, for a sound
   routine that counts on the C64's timing.  The sample channels need 40.
8. **The list of sprite pointers is at an address that is a multiple of
   16** (**run**: at another address the sprites show something else).
9. **A DMA copy stops the CPU and every interrupt until it is done.**  A
   raster interrupt that must not be late wants copies of a few thousand
   bytes, not one of 200 KB.
10. **`@(...)` of a far address is several instructions and a zero page
    pointer** (about 20 cycles); a loop over far memory is for setting
    things up.  In a frame, move far memory with `farmem.copy` (the DMA
    controller) or map it in.

## 4. Memory beyond 64 KB

### 4.1 Far addresses

An address of more than 16 bits is written as it is, and is a `long`:

```prog8
&ubyte border = $ffd3020            ; a register by its 28-bit address
const long TILES = $40000           ; bank 4
@(TILES + 64) = 17                  ; poke
ubyte b = @($8000000 + offset)      ; peek, from the attic RAM
```

p8c writes these with the CPU's 32-bit pointers (`lda [zp],z`), which do not
depend on what is mapped.  **run**: all the examples below use them.

### 4.2 Copying and filling (module `farmem`)

```prog8
%import farmem

farmem.copy(source, target, count)      ; long, long, uword: the blocks may overlap
farmem.fill(target, count, value)       ; long, uword, ubyte
```

One job of the DMA controller each: up to 65535 bytes, staying inside one
64 KB bank.  **run**: 16 bytes from the program to `$8000000` and back.

`farmem.run(command, source, target, count)` is the job itself.  The
transparent value, steps and lists of jobs are `mega65_dma`'s (section 5.2).

### 4.3 Code in overlays

A block with `%overlay n` has its code kept beyond 64 KB and runs in the
window `$a000-$bfff`, brought in by DMA when it is called; up to 16
overlays.  The program's file of overlays (`name.non`) is read at the first
call, from the device that was used last (`$ba`: the one the program was
loaded from, unless it has used another since).  The compiler's `docs/DESIGN.md` has the mechanism;
`tests/overlay/` has programs.

**Overlays are kept in the attic RAM, from `$8000000` on** (8 KB each, so
128 KB for sixteen), which leaves banks 4 and 5 to the picture.  A program
with overlays keeps its own data in the attic RAM from `$8020000` on.  **run**: the
six overlay test programs, as 45GS02 code and as 6502 code.  A machine
without attic RAM (a core on a Nexys board) cannot run such a program: for
those a second target that keeps the overlays in bank 4 is planned (section
11).

## 5. What the library has

| Module | What |
|---|---|
| `syslib` (always there) | `sys.waitvsync`, `sys.wait`, `sys.memcopy`, `sys.memset`, `sys.set_irq`, `sys.set_rasterirq`, `sys.restore_irq`, `sys.exit` and the rest of `sys`; the KERNAL's routines in `cbm`; the registers by name in `c64`, `c65` and `mega65`; `mega65.speed(1, 3 or 40)`, `mega65.get_speed()`; the frame (section 5.1) |
| `textio` | `txt.print` and its family, through the KERNAL.  The routines that read and write the screen's cells themselves (`txt.setchr`, `setclr`, `setcc`, `getchr`, `getclr`, the `scroll_` four, `fill_screen`, `clear_screenchars`, `clear_screencolors`) take the screen's place and width from the picture chip at every call: **run** in 40 by 25, 80 by 25 and 80 by 50.  `txt.width()` and `txt.height()` are the numbers of columns and rows |
| `diskio` | files on drive 8 and up through the KERNAL: a disk image mounted from the SD card, or a drive |
| `farmem` | section 4.2 |
| `mega65_dma` | section 5.2 |
| `mega65_palette` | section 5.3 |
| `mega65_tiles` | section 5.4 |
| `mega65_sprites` | section 5.5 |
| `mega65_input` | section 5.6 |
| `mega65_fb` | section 5.7 |
| `mega65_audio` | section 5.8 |
| `mega65_files` | section 5.9 |
| `mega65_music` | section 5.10 |
| `mega65_random` | section 5.11 |
| `mega65_save` | section 5.12 |
| `mega65_machine` | section 5.13 |
| `math`, `strings`, `conv`, `sorting`, `buffers`, `lists`, `bcd`, `compression`, `coroutines`, `petgfx` | as on the other machines |

Not there: `floats`, `graphics`, `monogfx`, `sprites`, `psid` and every other
module that is the C64's or the X16's own.

`mega65` names the VIC-IV's registers (`$d048-$d07c`), the keyboard and port
registers (`$d609-$d629`), the SD card's, the mixer's and the Ethernet
controller's, the DMA controller's (`DMA_ADDRMSB`, `DMA_ETRIG` ...), the
arithmetic unit's (`MULTINA`, `MULTINB`, `MULTOUT`, `DIVOUT`, as longs), the
frame count (`FRAMECOUNT`), the sample channels' switch and first address
(`AUDEN`, `AUDIO_CHANNEL0`) and the hypervisor's call (`HTRAP00`).

The tool `p8m65assets` makes tiles, maps, sheets, sprites, palettes and
samples out of PNG and WAV files: section 5.14.

`cbm.COLOR` is the text colour (`$f1` on this machine; **run**).

**The KERNAL's screens** (**run**, ROM 920413): 40 by 25 and 80 by 25 are at
`$0800`, one byte a cell; 80 by 50 (`ESC 5`) is at `$40800`, in bank 4.  The
colours are at the start of the colour RAM (`$ff80000`).  `txt` follows all
three; a program that keeps things of its own in bank 4 stays out of 80 by
50.

### 5.1 The frame

```prog8
mega65.on_vblank(&each_frame)   ; from now on: each_frame() at the end of every frame
...
uword now = mega65.frames       ; counted since on_vblank() was called
mega65.wait_frame()             ; until the frame being shown is done
mega65.wait_frames(50)
ubyte frames = mega65.await_frame()     ; a game loop's wait: see below
ubyte ticks = mega65.await_ticks()
ubyte rate = mega65.frame_rate()        ; 50 or 60
if mega65.is_ntsc() ...         ; 60 frames a second, or 50
mega65.screen_off()             ; a blank picture while it is being set up
mega65.screen_on()
mega65.on_vblank(0)             ; count only
sys.restore_irq()               ; the KERNAL's interrupt alone again
```

`on_vblank` puts a routine in front of the KERNAL's own interrupt routine,
which is driven by the picture chip at raster line 255, just below a
picture of 25 rows: clock and keyboard go on.  The routine runs inside the
interrupt: it is short, and it leaves `cx16.r0` to `cx16.r15` as they were.
What the interrupted code has in the multiplier's registers is kept by the
library.  `wait_frame` needs no interrupt: it watches the chip's own count.
With `-cpu 6502` a routine in the interrupt that multiplies or divides
spoils a multiplication or division the program was in the middle of
(**run**: a sum of `n * 3 / 7` came out wrong while such a routine ran;
with the 45GS02 generator it was right).
**run**: 50 calls in 50 frames, PAL, with both code generators.

**A game's loop** ends with `await_frame()`: it waits until the frame is
over in which the last call returned, or not at all when the loop's work
took longer, and says how many frames went by (1 when the game keeps up).
`await_ticks()` is the same wait and says how much time went by in
sixtieths of a second on any machine: at 50 frames a second every fifth
frame counts for two.  A game that moves its things once for every tick
runs at one speed on PAL and NTSC.  **run**: 1 for a loop that does
nothing, 3 or 4 after three frames' wait, 60 ticks in 50 frames (PAL).

```prog8
repeat {
    repeat mega65.await_ticks()
        game.move()
    game.draw()
    mega65_music.tick()
}
```

`sys.set_irq(&handler)` and `sys.set_rasterirq(&handler, line)` are the
routines underneath, as on the C64: the handler returns true to let the
KERNAL's routine follow, false to leave without it.  The library's end
takes a handler away again.

### 5.2 The DMA controller (module `mega65_dma`)

```prog8
%import mega65_dma

mega65_dma.copy(source, target, count)      ; long, long, uword
mega65_dma.fill(target, count, value)

mega65_dma.transparent(0)                   ; from now on bytes of 0 are not copied
mega65_dma.opaque()                         ; ... all of them again
mega65_dma.steps($0100, $0800)              ; the source moves 1 byte a byte, the target 8
mega65_dma.plain()                          ; no transparent value, steps of one byte

ubyte[mega65_dma.JOB_SIZE * 16] list        ; many jobs, run in one go:
mega65_dma.list_begin(&list)
mega65_dma.list_copy(source, target, count) ; (takes the options as they are now)
mega65_dma.list_fill(target, count, value)
mega65_dma.list_run()                       ; and again whenever wanted
```

A step is in 256ths of a byte: `$0200` takes every second byte, `$0080`
every byte twice (an enlarged copy), `$0800` on the target's side writes
down a column of a full colour character picture.  A job stays inside one
64 KB bank on each side.  Blocks that overlap are `farmem.copy`'s.  **run**:
chip RAM to bank 5 to the attic RAM and back; zeros left out; steps of 4, 2
and a half; a list of two columns and a fill, run twice.

### 5.3 Colours (module `mega65_palette`)

```prog8
%import mega65_palette

ubyte[] colours = [255, 255, 0,   32, 64, 192,   255, 48, 48]    ; red, green, blue

mega65_palette.set(32, 255, 128, 0)                 ; colour 32
mega65_palette.load(33, 3, &colours)                ; three colours from a table
mega65_palette.load_dimmed(33, 3, &colours, 8)      ; ... at half brightness (0 to 16)
mega65_palette.edit(1)                              ; set() and load() now change palette 1
mega65_palette.characters(1)                        ; the characters and tiles show it
mega65_palette.sprites(3)
mega65_palette.alternate(3)
```

Every part of the picture uses palette 3 when a program starts; its colours
0 to 31 are the system's, so a game that takes 32 to 255 leaves the text as
it is.  **run**: `load`, on the tiles of the next section.

```prog8
mega65_palette.fade_in(32, 16, &colours, 30)    ; from black to the table in 30 frames
while mega65_palette.fade_step()                ; one step a frame; true until it is done
    mega65.wait_frame()
mega65_palette.fade_out(32, 16, &colours, 30)   ; and to black
if mega65_palette.fading() ...
mega65_palette.cycle(40, 8, true)               ; colours 40 to 47 move one place up (false: down)
```

`fade_in` and `fade_out` begin a fade of 1 to 255 frames and set its first
colours at once; `fade_step` is its next frame, called from the game's loop
or from the routine given to `mega65.on_vblank`.  It writes the colours
only when the brightness changes (16 times in a fade, whatever its length)
and neither multiplies nor divides, so it may run in the interrupt.  One
fade at a time; it writes to the palette that `edit` chose.  `cycle` moves
what the palette has now, so it works on dimmed colours too.  **run**: the
colours read back from the chip at the start, the middle and the end of a
fade each way, a fade driven by the interrupt while the program did
arithmetic, and a cycle up and down.

### 5.4 A screen of tiles (module `mega65_tiles`)

```prog8
%import mega65_tiles

mega65_tiles.init(40, 25)                       ; 40 or 80 columns, up to 30 rows; blank
mega65_tiles.load(0, &pixels, 3)                ; tiles 0 to 2: 64 bytes each, a pixel a byte
mega65_tiles.load_far(3, $8000000, 200)         ; ... from the attic RAM
mega65_tiles.cell(10, 5, 2)                     ; column 10, row 5 shows tile 2
mega65_tiles.attr(10, 5, mega65_tiles.FLIP_X, 7) ; flipped; its pixels of 255 are colour 7
mega65_tiles.text(1, 0, sc:"score", 1)          ; characters of the font, in white
mega65_tiles.print(1, 1, "Lives", 1)            ; a string as the program has it (PETSCII)
mega65_tiles.number(8, 0, score, 6, sc:'0', 7)  ; 6 cells, zeros in front (sc:' ': blanks)
mega65_tiles.char(12, 0, sc:'*', 2)
mega65_tiles.cells(0, 0, &map, 40, 25)          ; a map: two bytes a cell, tile number and flips
uword t = mega65_tiles.cell_get(10, 5)
mega65_tiles.fill(0)                            ; every cell tile 0
mega65_tiles.clear()                            ; every cell a blank
mega65_tiles.done()                             ; the KERNAL's text screen again
```

A tile is 8 by 8 pixels, a byte each: 0 shows the background colour
(`c64.BGCOL0`), 255 the colour `attr` gave the cell, anything else that
colour of the palette.  Up to 1920 tiles (bank 4 and 5; the cells are at the
end of bank 5).  Text and tiles share the screen: a cell is one or the
other.  `cell` and `attr` write the screen's memory directly, a few dozen
instructions a cell.

While the tile screen is shown, `txt.print` and the KERNAL's other screen
routines write a screen that is not seen.

**run**: a 40 by 25 and an 80 by 25 screen of two tiles in a chequer, a line
of text in two colours, a third tile in four cells with each of the four
flips and its own colour, read back with `cell_get`; then `done` and the
KERNAL's text; `print` and `number` read back.  With both code generators.

**More rows than 25:** `init(40, 30)` shows 30 rows (240 lines, the height
of the NES's and the SNES's picture): the top and the bottom border each
move out by half of the difference, so the picture stays in the middle, and
fewer rows than 25 move them in.  `mega65_tiles.seen(rows)` does the same
for a map after `init_map`.  `done()` puts the borders back.  On an NTSC
machine 240 lines are all there is: Xemu shows them all, a television may
cut the first and the last off.  `init` and `init_map` may be called again
without `done()` between them.  **run**: 30, 20 and 28 rows (the last
scrolled between cells), the rows and the borders read back, and again
after `done()`; pictures of 30 rows looked at as PAL and as NTSC.

**A map larger than the picture, and scrolling:**

```prog8
mega65_tiles.init_map(40, 60, 40)       ; 40 columns are seen of a map of 60 by 40 cells
mega65_tiles.cell(59, 39, 5)            ; cell(), attr(), text() ... take the map's columns and rows
mega65_tiles.scroll(83, 45)             ; the picture's corner is at pixel 83, 45 of the map
```

A map is up to 127 by 50 cells and 4096 cells in all, and reaches a cell
beyond the picture to the right and below.  `scroll` moves the picture by
whole cells with the screen's address and by pixels with its position;
nothing is copied.  Call it at the frame's end (`mega65.on_vblank`, or after
`mega65.wait_frame()`).  **run**: a 40 column picture on a 60 by 40 map at
0, 0 and at 83, 45, seen in screenshots with the partial cells at all four
edges; the registers read back.  Not tried: 80 columns.

Not there yet: the 16 colour tiles of 16 pixels, layers (section 6.6),
tiles' own priority over sprites.

### 5.5 Sprites (module `mega65_sprites`)

```prog8
%import mega65_sprites

mega65_sprites.init()                           ; all eight off, of the C64's form
mega65_sprites.format(2, true, true, true)      ; sprite 2: 16 colours, 16 wide, "tall"
mega65_sprites.height(16)                       ; the rows of the tall ones
mega65_sprites.image(2, $41000)                 ; its pixels, anywhere in chip RAM (a multiple of 64)
mega65_sprites.colour(2, 0)                     ; pixels of 0 are not drawn
mega65_sprites.move(2, 300, 180)                ; the C64's coordinates, beyond 255 too
mega65_sprites.show(2)
mega65_sprites.hide(2)
```

`format(n, sixteen, wide, tall)`: 16 colours instead of 2 (half a byte a
pixel); 64 bits in a row instead of 24 (16 pixels of 16 colours, 64 of 2);
as many rows as `height` says instead of 21.  A sprite of 16 colours shows
colours n * 16 to n * 16 + 15 of the sprites' palette: sprite 2's are 32 to
47.  The list of pointers is in the module (rule 8 is its business).  The
C64's registers (`c64.SPENA`, `c64.SP0X` ...) work beside the routines.

**run**: two sprites of 16 by 16 in 16 colours from one picture in bank 4,
one of them beyond X 255, each in its own colours; seen in a screenshot, and
the registers read back.

```prog8
mega65_sprites.check()                          ; once a frame: what touched since the last time
if mega65_sprites.hit(2) ...                    ; sprite 2 touched another sprite
if mega65_sprites.hit_background(2) ...         ; ... or a character or tile behind it
if mega65_sprites.touching(2, 3) ...            ; 2 and 3 touched each other
if mega65_sprites.overlap(2, 3) ...             ; their rectangles overlap (the chip is not asked)
```

The chip notices a touch while it draws: a pixel of one sprite on a pixel
of another, or on a pixel of a character; what is transparent does not
count.  `check` reads its two registers, which empties them, into
`hit_sprites` and `hit_backgrounds` (bit n is sprite n).  The chip says
only that a sprite touched some other one, so `touching(a, b)` also wants
the two rectangles to overlap where the sprites are now; `left`, `top`,
`width` and `tall` give a sprite's rectangle from the registers.  **run**:
two sprites on each other and a third alone, then apart; a character under
one sprite; the rectangle of a 16 colour sprite stretched across.  **open**:
whether pixels of 0 in a full colour tile count as background.

Eight sprites are few: more objects are tiles, or layers (section 6.6).

### 5.6 Joysticks and keys (module `mega65_input`)

```prog8
%import mega65_input

mega65.update_inputs()                                      ; once a frame
if mega65.player1_buttons & mega65.INPUT_MASK_LEFT != 0     ; held down
    ...
if mega65.player1_new_buttons & mega65.INPUT_MASK_A != 0    ; pressed since the last call
    ...
```

The names are the GameTank library's (`gametank.update_inputs`,
`player1_buttons`, `INPUT_MASK_UP`, `DOWN`, `LEFT`, `RIGHT`, `A`, `B`, `C`,
`START`), in the `mega65` block.  Player 1 is the joystick in port 2 and
the keyboard: cursor keys, space or Z for A, X for B, C for C, RETURN for
START (`mega65.keyboard_pad = false` leaves the keys out).  Player 2 is the
joystick in port 1.  `mega65.pad_buttons = true` reads a pad's second and
third button from the paddle lines as B and C.

**run**: with nothing pressed no bit is set and the KERNAL's keyboard goes
on; a RETURN still held from typing `RUN` was seen as START.  Not tried: the
other keys, a joystick, a pad's extra buttons (in Xemu the paddle lines
rest at 255, and the module takes a value below 128 for a pressed button:
**open** on the machine).

### 5.7 A picture of pixels (module `mega65_fb`)

```prog8
%import mega65_fb

mega65_fb.init(40, 25)                      ; in characters: 320 by 200 pixels
mega65_fb.clear(0)
mega65_fb.box(10, 10, 100, 50, 33)          ; x, y, width, height, colour
mega65_fb.pixel(61, 6, 32)
mega65_fb.sheet($8040000, 64)               ; pictures in the attic RAM, 64 bytes a row
mega65_fb.transparent(0)                    ; pixels of 0 are left out (opaque(): none are)
mega65_fb.sprite(150, 90, 16, 16, 32, 0)    ; to x, y: 16 by 16 from 32, 0 of the sheet
mega65_fb.print(8, 8, "Score", 36)          ; text in the machine's font, 8 by 8 a character
mega65_fb.text(8, 16, sc:"lives", 36)       ; (screen codes)
mega65_fb.number(56, 8, score, 6, sc:'0', 36, 0)    ; 6 digits, zeros in front, on a box of colour 0
mega65_fb.flip_pages()                      ; show what was drawn; draw on the other page
ubyte c = mega65_fb.pixel_get(150, 90)
mega65_fb.done()
```

The machine has no such picture of its own: this one is a screen whose
every cell has a full colour character to itself, numbered down the
columns, so that the characters' memory is the picture (section 6.5 has the
arithmetic; `mega65_fb.address(x, y)` gives a pixel's place).  There are two
pages, in banks 4 and 5, as on the GameTank: drawing goes to the one that is
not shown until `flip_pages`.  A picture smaller than 40 by 25 characters
is in the middle of the screen.

A sheet is a byte a pixel, row after row, at most 255 bytes a row, anywhere
in memory; the rows a `sprite` reads lie inside one 64 KB bank.  A `sprite`
is one DMA job for each column of its pixels, a `box` one for each column
of characters it covers wholly and one for each pixel column at its sides.
Positions are signed words, and what is drawn is cut off at the picture's
edges: a sprite half off the screen is drawn half.  A character of text is
the font's eight bytes from the ROM made into a sprite of 8 by 8; the
pixels around its strokes stay as they are, and `number` clears a box
behind itself so that it can be written again in place.  The cells are in
bank 1 from `$1a000`, where BASIC has its variables: they are gone when the
program ends.  (`$12000-$19fff` below them is left free, room for a
network stack mapped in at `$12000`.)

**run**: boxes on and off character boundaries, a pixel, sprites with and
without the transparent value from a sheet in the attic RAM, each read back
pixel by pixel; sprites, boxes and pixels over each edge and wholly
outside; a character, text and numbers; the two pages; 320 by 200 and 128
by 128 seen in screenshots.  In Xemu 100 transparent sprites of 16 by 16 took 3 frames (4
as 6502 code), 100 boxes of 16 by 16 took 2 to 3, and clearing the page ten
times took one: some thirty sprites a frame as the routine is written (it
builds every job in Prog8), before any work on its speed.  **open**: the
same on the machine.

**Enlarging.**  `mega65.CHRXSCL` enlarges across (**run**: 60 doubled the
picture's width, 80 made it one and a half times).  `mega65.CHRYSCL` did
nothing in Xemu: **open** on the machine.  A 128 by 128 picture doubled both
ways would be 512 lines of the display, more than NTSC has; one and a half
times (384 by 384) fits both.

### 5.8 Sound (module `mega65_audio`)

```prog8
%import mega65_audio

mega65_audio.init()
mega65_audio.wave(0, mega65_audio.WAVE_TRIANGLE)        ; _SAW, _PULSE, _NOISE
mega65_audio.pulse_width(1, 1024)
mega65_audio.tone(0, mega65_audio.pitch(440), 12)       ; voice, pitch, volume 0 to 15
mega65_audio.noise(5, 3000, 15)                         ; noise on the voice until its next tone()
mega65_audio.release(4, 2)                              ; voice 4 fades out in 48 ms when it stops (0 by init: at once)
mega65_audio.off(0)
mega65_audio.sound_off()
mega65_audio.volume(1, 10)                              ; one SID's own volume

mega65_audio.sample(0, $48000, 12000, 8000, 255, false) ; channel, address, bytes, a second, volume, again
mega65_audio.sample_off(0)
```

Twelve voices: 0 to 2 are the first SID's, 3 to 5 the second's (both on the
right), 6 to 8 and 9 to 11 the two on the left.  A game calls `tone` for a
voice whenever its pitch or volume changes, as with `snes.tone`.  A SID's
voice has no volume: the level its envelope holds stands for it, and since
a SID lets that level fall but not rise, `tone` starts the note again when
the volume goes up.

A voice that stops (`off`, or a volume of 0) falls silent at its release
rate: 0 by `init`, the 6 ms that a SID calls at once, which may click.
`release(voice, rate)` sets one voice's rate (0 to 15; 2 is 48 ms from the
full level), after `init` and after `mega65_music.init`.  It is not the
default because of what it does to the next note: recorded from Xemu, a
voice with rate 2 playing a 60 ms note every 200 ms began most of its notes
about 33 ms late (the SID's envelope waits for its rate counter to come
round after a slower release; with rate 0 every note began on time).  In
that recording the sound above 8 kHz fell by about 29%, and so did all of
the sound: the notes were shorter, not cleaner.  A voice whose notes are
long, or whose start need not be exact, may still sound better with it.

**The SIDs were heard in Xemu, not on a MEGA65**, in Rail Gunner's port;
the sample channels were not heard.  The tests (**run**) see only that the
routines run, the pitch's arithmetic and the registers' addresses are right,
and a sample channel takes its registers: Xemu without a window does not
move the sample channel and gives nothing of a SID back to read.  Xemu with
a window records what it plays through SDL's disk driver:
`SDL_AUDIODRIVER=disk SDL_DISKAUDIOFILE=out.raw xmega65 -prg game.prg`
writes 44100 Hz stereo 16-bit samples as they are played; `-sidmask 1`
(2, 4, 8) leaves one SID on.

`mega65_audio.note(60)` is what `tone` takes for middle C (the numbers of
MIDI, 0 to 95), `pitch(440)` for a pitch in Hz.  `tone` does nothing when
the voice sounds so already, so it can be called every frame.

### 5.9 Files (module `mega65_files`)

```prog8
%import mega65_files

if mega65_files.load("tiles.bin", $8040000) ...     ; from the SD card into the attic RAM
if mega65_files.load("level1.bin", $48000) ...      ; ... into chip RAM
```

The hypervisor loads a whole file of the SD card's current directory to an
address; no disk image is needed.  **run** (with `xmega65 -hdosvirt
-hdosdir`): 70000 bytes into the attic RAM, 200 into bank 4, false for a
name that is not there.

The hypervisor cannot make a file, so what a game saves goes through the
KERNAL to a disk image: `diskio.save("scores", &table, 16)` and
`diskio.load("scores", &table)`.  **run**: both, with a `.d81` in drive 8,
and the MEGA65's registers were still switched on afterwards; rule 1 says
they may not be, and `mega65.unlock()` switches them on again.

### 5.10 A song and effects (module `mega65_music`)

```prog8
%import mega65_music

ubyte[] song = [
    2,                      ; tracks (up to 8, on voices 0 to 7)
    96,                     ; a step, in sixteenths of a sixtieth of a second: a tenth of a second
    ; each track: wave, volume, frames for the volume to fall by one (0: held), then its notes
    mega65_audio.WAVE_PULSE, 12, 3,     60, 2,  64, 2,  67, 4,  0, 2,   255,
    mega65_audio.WAVE_TRIANGLE, 15, 0,  36, 8,  43, 2,              255
]
ubyte[] zap = [ $00,$40,15,  $00,$30,12,  $00,$20,128+9,  0,0,255 ]

mega65_music.init()
mega65_music.play(&song, true)          ; true: over and over
mega65_music.effect(0, &zap, 5)         ; channel 0 to 3 (voices 8 to 11), rank 5
mega65_music.tick()                     ; once in the game's loop
mega65_music.stop()
```

A track's notes are pairs of a note (`mega65_audio.note`'s numbers, 0 for a
rest) and its length in steps; 255 ends the track, and the song is as long
as its first track.  An effect is frames of three bytes: the pitch as
`tone` takes it, low byte first, and the volume (plus 128 for noise); a
volume of 255 ends it.  A new effect on a channel replaces the one that
sounds there unless that one's rank is higher.  `tick` does the work of as
many frames as passed since it was called last, and counts the song's time
in sixtieths, so the song has one speed on PAL and NTSC and keeps it when
the game's loop is slow.

It is a small player: one wave and one envelope a track, no slides, no
filter.  A game with a song in another form (Rail Gunner's has its own
tables) keeps its own stepper and calls `mega65_audio.tone`.

**run**: a song of two tracks stepped a frame at a time, by what the
voices were last given: the notes' pitches, a volume that falls and one
that is held, the song's end in time, a song played over and over; an
effect with a frame of noise, one of a lower rank turned away, its end.
Not heard (section 5.8).

### 5.11 Random numbers (module `mega65_random`)

```prog8
%import mega65_random

mega65.randomize()          ; once: math.rnd() and the others start somewhere new every run
ubyte b = math.rnd()
ubyte r = mega65.random()   ; a byte from the machine's own noise
```

### 5.12 Saved games (module `mega65_save`)

```prog8
%import mega65_save

ubyte[40] scores
if not mega65_save.read("scores", &scores, 40)      ; false: no file, or not a good one
    first_scores()
...
if not mega65_save.write("scores", &scores, 40) ... ; false: no disk, or it is full
mega65_save.erase("scores")
```

A file on the disk in drive 8 (the mounted `.d81`, or a drive;
`diskio.drivenumber` for another): the mark `P8`, the size, the bytes and a
checksum of them (Fletcher's, 16 bits).  `read` says true only when the
mark, the size and the checksum are right, so a file that was cut short,
changed, or written by a version of the game with a table of another size
is refused.  After a false the buffer may hold part of a bad file: fill it
with the game's first values.  `write` replaces an earlier file of the
name.  Both switch the MEGA65's registers on again (rule 1).  **run**:
written, read back, written again with other numbers; refused: no file,
another size, one byte changed, a file cut short.  Not tried: a drive with
no disk in it, a full disk.

### 5.13 Which machine (module `mega65_machine`)

```prog8
%import mega65_machine

if mega65.has_attic() ...                   ; is there attic RAM
ubyte megabytes = mega65.attic_megabytes()  ; 0, 8, 16
if mega65.model() == mega65.MODEL_R6 ...    ; the board: MODEL_R1 to MODEL_R6, MODEL_NEXYS4 ...
if mega65.rom_version() >= 920395 ...       ; the ROM that calls itself V920395
```

`model` is the board's number from `$d629` (the values are mega65-libc's
`targets.h`).  `attic_megabytes` writes a byte at the start of each of the
16 megabytes from `$8000000`, reads them back and puts back what was
there; it takes a moment, so ask once.  `rom_version` reads the text at
`$20016`, and gives 0 for a ROM without it.  **run** (Xemu): model 3, 8 MB,
what was in the attic RAM still there afterwards, ROM 920413.

The boards R1 and R2 and the Nexys boards have no attic RAM; R3 and newer
have it.  `has_attic` asks the memory, not the board's number, and that is
what could not be tried: Xemu with `-model 1`, `2` or `64` (**run**) gives
`model()` 1, 2 and `$40` but keeps its 8 MB of attic RAM, so the answer 0
has not been seen.

A program with overlays keeps them in the attic RAM and loads them there
before `start`, without asking: choosing the `mega65` target says that the
machine has attic RAM.  Nothing in the startup code tests for it, or for
attic RAM that is faulty.  `has_attic` is for a game that wants to use the
attic RAM for its own data where there is some.

### 5.14 Pictures and sounds from files (the tool `p8m65assets`)

`p8m65assets` (`tools/p8m65assets.py`, a Python script without anything
else to install; `make install` puts it beside `p8c`) makes the formats of
this section out of PNG and WAV files.

```
p8m65assets tiles  arena.png  -o arena      # arena.tiles, arena.map, arena.pal
p8m65assets sheet  ships.png  -o ships      # ships.sheet, ships.pal
p8m65assets sprite player.png -o player --height 21     # player.spr, player.pal
p8m65assets sample shot.wav   -o shot.raw --rate 8000
```

| | From | Writes | For |
|---|---|---|---|
| `tiles` | a picture whose sides are multiples of 8 | every different cell once, 64 bytes each; a map of two bytes a cell (the tile's number, `$4000` for mirrored left to right, `$8000` top to bottom); the colours | `mega65_tiles.load`, `cells`, `mega65_palette.load` |
| `sheet` | a picture up to 255 pixels wide and 64 KB | a byte a pixel, row after row; the colours | `mega65_fb.sheet` and `sprite` |
| `sprite` | frames of 16 pixels across, `--height` rows down, side by side and below each other | each frame 8 bytes a row (the left pixel in the high half of a byte), begun at a multiple of 64 bytes; 16 colours | `mega65_sprites.image`, `format(n, true, true, true)`, `height` |
| `sample` | a WAV file, any channels and size | 8 bits, signed, one channel, at `--rate` samples a second or the file's | `mega65_audio.sample` |

**Colours.**  A transparent pixel becomes 0, which the machine does not
draw.  The others are numbered from `--first` (32 when it is not given): in
a picture with a palette colour k is `--first` + k, in another they are
numbered as they are met going through the rows.  `--transparent K` makes
the palette's colour K the transparent one.  The `.pal` file is three bytes
a colour from `--first` on: `mega65_palette.load(first, count, table)`.  A
sprite's colours are its own 0 to 15 (the palette's colour 0 is the one
that is not drawn) and its `.pal` has 16 colours, to be loaded at n * 16
for sprite n.  A tile cannot use 255, which shows the cell's own colour.

`tiles` also takes `--no-flips` (a mirrored cell is a tile of its own),
`--base N` (the first tile's number in the map) and `--most N` (stop when
there are more tiles).

The files get into a program with `%asmbinary`, or onto the SD card for
`mega65_files.load`:

```prog8
data {
    %option force_output
tiles:
    %asmbinary "arena.tiles"
map:
    %asmbinary "arena.map"
colours:
    %asmbinary "arena.pal"
}
...
mega65_tiles.load(0, &data.tiles, 3)
mega65_palette.load(32, 4, &data.colours)
mega65_tiles.cells(0, 0, &data.map, 5, 3)
```

**run**: a picture with mirrored cells as tiles and a map, and two frames
of a sprite, converted and shown in Xemu (a screenshot looked at by hand:
the mirrored cells and the sprite's left and right were right).  The sheet
and the sample were converted and their bytes checked; not shown or heard.

## 6. The picture, by hand

What the modules of section 5 do underneath, and what has no module yet
(layers, section 6.6).  The
examples of 6.1 to 6.3 are one program that was **run**: a screen of two
full colour tiles in three colours of its own, and a 16 colour sprite on it.

### 6.1 A screen of full colour tiles

A full colour character is 64 bytes, a pixel each, row after row; character
number n is at address n * 64, whatever the character address says.  Tiles
at `$40000` are the characters from `$1000`.  A cell is two bytes of screen
RAM and two of colour RAM.

```prog8
const long TILES = $40000       ; tile n is character $1000 + n
const long SCREEN = $50000
const long COLOURS = $ff80000

; tile 1: 64 pixels of colour 18
farmem.fill(TILES + 64, 64, 18)

; a cell: the character number's low byte, then its high bits
long cell = SCREEN + (row as uword) * 80 + column * 2
@(cell) = 1
@(cell + 1) = $10
farmem.fill(COLOURS, 4000, 0)           ; no flips, colour 0

mega65.SDBDRWDMSB &= $7f                ; rule 6: the VIC-II's registers leave these alone
c65.VIDMODE &= $7f                      ; 40 columns
mega65.CHR16 |= %00000101               ; two bytes a cell; full colour for characters from 256
mega65.LINESTEPLSB = 80                 ; bytes from one row to the next
mega65.LINESTEPMSB = 0
mega65.CHRCOUNT = 40                    ; cells in a row
mega65.SCRNPTRLSB = 0                   ; the screen is at $50000
mega65.SCRNPTRMSB = 0
mega65.SCRNPTRBNK = 5
mega65.SCRNPTRMB &= $f0
mega65.COLPTRLSB = 0                    ; the colours from the start of the colour RAM
mega65.COLPTRMSB = 0
```

The two bytes of a cell and the two of its colours:

| Byte | Bits | |
|---|---|---|
| screen 0 | 7-0 | character number, low |
| screen 1 | 4-0 | character number, high (8192 characters) |
| screen 1 | 7-5 | pixels to leave off at the right |
| colour 0 | 7, 6 | flipped top to bottom, left to right |
| colour 0 | 5 | the pixels are amounts of the colour (needs bit 7 of `$d054`) |
| colour 0 | 4 | 0; 1 makes the cell a jump (section 6.6) |
| colour 0 | 3 | 1: 16 pixels wide in 16 colours (two pixels a byte) |
| colour 1 | 3-0 | the colour for pixels of `$ff` (or of `$f` in 16 colours); in 16 colours, bits 7-4 choose which sixteen |

A pixel of 0 shows the background colour (`$d021`).  Characters below 256
stay the ordinary ones while bit 1 of `$d054` is 0, so text and tiles can
share a screen as long as the text is written as two bytes a cell too
(`mega65_tiles.text` does; `txt.print` does not).

### 6.2 Colours

A colour is a byte of red at `$d100 + n`, green at `$d200 + n` and blue at
`$d300 + n`, each **with its two halves swapped**:

```prog8
sub setcolour(ubyte n, ubyte r, ubyte g, ubyte b) {
    @($d100 + n) = (r << 4) | (r >> 4)
    @($d200 + n) = (g << 4) | (g >> 4)
    @($d300 + n) = (b << 4) | (b >> 4)
}
```

There are four palettes.  `$d070` says which one the three registers show
(bits 7-6), which the characters use (5-4), the sprites (3-2) and the
alternate characters (1-0).  When a program starts it is `$ff`: all palette
3, which holds the system's colours in 0 to 31 (**run**).  The simplest
arrangement keeps that and takes 32 to 255 for the game; a program that
wants the sprites to have 256 colours of their own gives them another
palette.

### 6.3 Sprites

The eight sprites keep the C64's registers (`c64.SP0X`, `c64.SPENA`,
`c64.MSIGX` ...).  The VIC-IV adds, a bit for each sprite:

| Register | |
|---|---|
| `mega65.SPR16EN` | 16 colours: a pixel is half a byte, of colour (sprite number * 16 + the value) |
| `mega65.SPRX64EN` | 64 bits in a row instead of 24: 16 pixels in 16 colours, 64 in 2 |
| `mega65.SPRHGTEN`, `mega65.SPRHGHT` | this sprite is as high as `SPRHGHT` says (one height for all that have the bit) |
| `mega65.SPRPTRADRLSB`, `MSB`, `mega65.SPRPTRBNK` | where the list of pointers is; with bit 7 of `SPRPTRBNK` a pointer is two bytes, and the data is at pointer * 64 anywhere in chip RAM |
| `c64.SP0COL` ... | in 16 colours: the value that is transparent |
| `mega65.SPRXSMSBS`, `mega65.SPRYMSBS` | more bits of X and Y |

```prog8
; a sprite of 16 colours, 16 by 16, its data at $41000: 8 bytes a row
const uword LIST = $1600                ; rule 8: a multiple of 16
pokew(LIST, $41000 / 64)
mega65.SPRPTRADRLSB = lsb(LIST)
mega65.SPRPTRADRMSB = msb(LIST)
mega65.SPRPTRBNK = $80                  ; bank 0, pointers of two bytes
mega65.SPR16EN = 1
mega65.SPRX64EN = 1
mega65.SPRHGHT = 16
mega65.SPRHGTEN = 1
c64.SP0X = 120
c64.SP0Y = 120
c64.SP0COL = 0                          ; value 0 is transparent
c64.SPENA = 1
```

Sprite 0's sixteen colours are colours 0 to 15 of the sprites' palette,
sprite 1's are 16 to 31, and so on.

Eight sprites are few for a game.  More objects are characters: section 6.6.

### 6.4 Scrolling

The picture starts at `mega65.TEXTXPOS` and `TEXTYPOS` (two units for a
pixel of a 40 column picture), the screen at any byte (`SCRNPTR`, `COLPTR`),
and a row may have more cells than are seen (`LINESTEP`).  A screen wider
and higher than the picture then scrolls by a pixel with the two positions
and by a cell with the two pointers, without copying anything; while the
picture is between cells the chip draws one more column (`CHRCOUNT`) and one
more row (`DISPROWS`).  `mega65_tiles.scroll` does this (**run**: section
5.4).

### 6.5 Blitting with the DMA controller

A job is a list of bytes in memory; writing the list's address starts it.
This one copies 16 bytes and leaves out those that are 0 (**run**: with `$07`
the zeros are left out, with `$06` they are copied; the core's register list
has the two the other way round, the Book and the core itself have it so):

```prog8
ubyte[17] job

job[0] = $0b            ; the list is in the form of 12 bytes
job[1] = $86            ; the value that is not copied:
job[2] = 0
job[3] = $07            ; leave that value out
job[4] = $00            ; no more options
job[5] = 0              ; copy
job[6] = 16             ; count, low and high
job[7] = 0
job[8] = lsb(src)       ; from: address, then the bank
job[9] = msb(src)
job[10] = 0
job[11] = lsb(dst)      ; to
job[12] = msb(dst)
job[13] = 0
job[14] = 0
job[15] = 0
job[16] = 0
uword where = &job
@($d702) = 0
@($d704) = 0
@($d701) = msb(where)
@($d705) = lsb(where)   ; this one starts it
```

More options, each before the `$00`: `$80 mb` and `$81 mb` name the megabyte
of the source and of the target (`$80` for the attic RAM); `$82`, `$83` the
source's step in 256ths and in whole bytes, `$84`, `$85` the target's (a
source step below 1 enlarges); command 3 fills with the byte given as the
source's low address; bit 2 of the command says another job follows.  Bit 4
of a bank byte holds that address still, bit 6 counts it down.  Copying and
filling are all there is: mixing and swapping are not built.

**A picture to blit into.**  Full colour characters laid out so that the
pixels are one piece of memory make a frame buffer: with the cells of a
*column* numbered one after the other, a column of the picture is 8 bytes
wide and every row below is the next 8 bytes.  A target step of 8 bytes
(`$85, 8`) then writes down a column of pixels, and a rectangle is one job
for each column of pixels, chained, or one for each row of pixels of a
character column.  A whole 320 by 200 picture is 64000 bytes: a sixth of what
the controller copies in a frame.

### 6.6 Layers and software sprites: a row that draws over itself

Not tried here.  A cell with bit 4 of its first colour byte set draws
nothing: it moves the place where the next cells are drawn to the X in its
screen bytes (10 bits).  With bit 7 of that colour byte the cells after it
leave what is already there where their pixels are 0.  A row is then a
list: the background's cells, a jump back to X, an object's cells, another
jump, and so on, closed by a jump to the right edge and one more character.
`CHRCOUNT` is the length of the longest list.  Between rows an object is
placed by an offset of 0 to 7 pixel rows in the jump (screen byte 1, bits
7-5) and drawn in two rows of cells.

What limits it is the time of a raster line: Dan Sanderson measured 11
layers of 20 cells of 16 colours each on the machine (12 in Xemu) before
lines went missing, and more with the picture's lines drawn twice (`$d051`
bit 6).  16 colour characters cost less than full colour ones.

## 7. Input, by hand

**Joysticks.**  `c64.CIA1PRA` (`$dc00`) is port 2 and `c64.CIA1PRB`
(`$dc01`) port 1; bits 0 to 4 are up, down, left, right and fire, 0 when
pressed (**run**: `$1f` with nothing pressed).  In the MEGA65's own mode
port 1 does not disturb the keyboard any more.

```prog8
ubyte pad = c64.CIA1PRA ^ $ff           ; port 2: 1 = pressed
if pad & %00010000 != 0
    fire()
```

A pad's second and third button pull a paddle line up: `mega65.POTAX`,
`POTAY` (`$d620`, `$d621`: one port), `POTBX`, `POTBY` (the other) read near
255 while one is pressed.  **open**: which line is which button, and the
value to compare with.

**Keyboard.**  `mega65.ASCIIKEY` (`$d610`) is the next typed character in
ASCII, 0 when there is none; writing anything to it takes that one off the
queue.  `mega65.PETSCIIKEY` (`$d619`) is the same in PETSCII.
`mega65.MEGAKEY` (`$d611`) has the modifier keys as they are now: shift
(bits 0 and 1), control (2), MEGA (3), ALT (4).  `cbm.GETIN` works as well.

## 8. Sound, by hand

**SIDs.**  Four: `$d400` and `$d420` on the right, `$d440` and `$d460` on
the left, each with the C64's registers (`c64.FREQLO1` ... are the first
one's).  Bits 0 to 3 of `mega65.SIDMODE` (`$d63c`) make each a 6581 (0) or an
8580 (1).

**Samples.**  Four channels at `$d720`, `$d730`, `$d740`, `$d750`; the first
two sound on the left, the others on the right.  A channel plays from chip
RAM by itself, taking cycles from the CPU as it needs them.

| Offset | |
|---|---|
| 0 | bit 7 on, bit 6 repeat, bits 1-0 the form: `%10` 8 bits, `%11` 16 bits |
| 1-3 | where a repeat starts again (24 bits) |
| 4-6 | speed: samples a second * 16777216 / 40500000 (8000 Hz is 3314) |
| 7-8 | where it ends: 16 bits, so in the bank where it began |
| 9 | volume |
| 10-12 | where it is now: write this to say where it starts |

`$d711` bit 7 turns the channels on.  Order: start of repeat, end, start,
speed, volume, then offset 0.  The CPU must be at 40 MHz.

Tried only as far as this: in Xemu without a window the channel started and
then stood still, and nothing was listened to.  **open**: whether bit 5 of
offset 0 means signed or unsigned samples (the two register lists disagree).

**Mixer.**  `mega65.MIXREGSEL`, `MIXREGDATA` (`$d6f4`, `$d6f5`) set how much
of each source reaches each output; a game needs it only to change the
balance.

## 9. Files, by hand

### 9.1 From the SD card, to any address

The hypervisor loads a whole file anywhere, the attic RAM included.  A call
is the function number in A written to `$d640`, then `clv`; carry set says
it worked.  The name is ASCII, ends with 0, and begins at the start of a
page below `$7e00`.

**run** (with `xmega65 -hdosvirt -hdosdir`): a file of 70000 bytes into the
attic RAM, its first and last byte read back; a name that is not there gives
false.

```prog8
; a file of the SD card into the attic RAM, at $8000000 + offset
sub load_attic(str name, long offset) -> bool {
    const uword NAMEPAGE = $1700
    ubyte i = 0
    repeat {
        ubyte c = name[i]
        if c >= $41 and c <= $5a        ; (to ASCII: p8c wrote the string in PETSCII)
            c |= $20
        @(NAMEPAGE + i) = c
        if c == 0
            break
        i++
    }
    cx16.r0 = lsw(offset)
    cx16.r1L = lsb(msw(offset))
    bool ok
    %asm {{
        .cpu "45gs02"
        ldy  #>p8c_NAMEPAGE
        lda  #$2e               ; the name is at this page
        sta  $d640
        clv
        bcc  +
        ldx  cx16.r0L
        ldy  cx16.r0H
        ldz  cx16.r1L
        lda  #$3e               ; load it into the attic RAM ($36: into chip RAM)
        sta  $d640
        clv
+       ldz  #0                 ; rule 3
        lda  #0
        rol  a
        sta  p8v_ok
        .cpu "default"
    }}
    return ok
}
```

The file is looked for in the SD card's current directory, by a name of
capital letters.  The other calls open a file and read it 512 bytes at a
time (`$18`, `$1a`, `$20`), and list a directory.

### 9.2 Through the KERNAL

`diskio.load` and the others work on a mounted disk image or a drive, to
addresses in bank 0.  The KERNAL's `SETBNK` (`$ff6b`) makes `LOAD` go to
another bank or to the attic RAM (A = `$80` + the address's top four bits, Y
= the next eight); a load stays inside one bank of 64 KB.  Remember rule 1
afterwards.

### 9.3 Saved games

`mega65_save` (section 5.12): a file on the mounted disk image with a mark
and a checksum.  The hypervisor's file calls cannot make a file.

## 10. Time, interrupts, arithmetic

- The frame: section 5.1.  `mega65.FRAMECOUNT` (`$d7fa`) counts frames in
  8 bits (**run**).  The KERNAL's clock (`cbm.RDTIM`) did not move in Xemu
  without a window; **open** whether it does on the machine.
- **How the KERNAL's interrupt comes** (**run**, read from ROM 920413): the
  routine at `$fffe` pushes A, X, Y, Z and B, sets B to 0 and goes through
  `$0314`; its own routine is asked for by the picture chip's raster
  interrupt at line 255 (no CIA timer runs), saves bit 0 of `$d030` and
  clears it, and leaves with `pla, tab, plz, ply, plx, pla, rti`.
  `sys.set_irq` and `sys.set_rasterirq` put a routine in front of it and
  leave the same way.
- The arithmetic unit: write two longs to `$d770` and `$d774`, read their
  64-bit product at `$d778` at once (**run**: 123456 * 789), and their
  quotient at `$d76c` after bit 7 of `$d70f` is 0 again.  p8c uses it for
  `*`, `/` and `%` by itself; a program needs the registers only for the
  64-bit result.

  ```prog8
  mega65.MULTINA = 100000
  mega65.MULTINB = 3000
  long product = mega65.MULTOUT     ; (MULTOUT_HI has the upper half)
  ```

## 11. What is to be added

Named after what the other consoles' libraries have, so that a game's
machine layer for the MEGA65 reads like its others.  In the order that
makes each next one testable:

| What | | Like |
|---|---|---|
| `mega65_tiles`, more | the 16 colour tiles of 16 pixels; a copy of the map in main memory for a game that reads it back often; 80 columns scrolled | `snes.cell`, `snes.map_changed` |
| software sprites | objects as cells in the rows (section 6.6), behind `mega65_sprites`' routines | `gametank_sprites`, `snes` sprites |
| `mega65_fb`, faster and more | the jobs of a `sprite` built in assembly from a list kept ready; lines; a font of the game's own; a page enlarged up and down | `gametank_draw`, `gametank_text` |
| `mega65_audio`, heard | the SIDs and the sample channels tried on the machine; slides and the filter in `mega65_music` | `gametank_music` |
| `mega65_files`, more | a file read piece by piece (`open`, `read`, `close`); a directory | |
| tests with pictures | the screenshots of this document were looked at by hand: a suite that compares them needs Xemu with a window | `make gfxcmp` |

Done (section 5): the frame and the register names in `syslib`, a `textio`
that follows the KERNAL's screens, `mega65_dma`, `mega65_palette`,
`mega65_tiles` with text, numbers and scrolling, `mega65_sprites`,
`mega65_input`, `mega65_fb` with text and clipping, `mega65_audio`,
`mega65_music`, `mega65_files`, `mega65_random`, the game loop's wait,
sprite collisions, fades and colour cycling, `mega65_save`,
`mega65_machine` and the tool `p8m65assets`.

Things to decide:

- **With the KERNAL or without.**  Today the KERNAL stays mapped and its
  interrupt runs: text output, the disk and the keyboard buffer work, and
  the price is zero page (13 to about 120 bytes for the program), rule 1 and rule 2.
  A game could map it out and own the machine (all of the zero page, its own
  interrupt vectors at `$fffe`, files by the hypervisor only).  The
  suggestion: keep the KERNAL as the default and add
  `%option` or a startup routine for the other way later, once
  `mega65_files` and a `textio` of the target's own make the KERNAL
  unnecessary.
- **Where things live, and machines without attic RAM.**  The MEGA65 as it
  is sold (R6) and Xemu have the attic RAM; a core on a Nexys board, and
  some earlier machines, do not.  The library is written for the machine
  with it first, without closing the door on the others:
  - On the `mega65` target the overlays' store is the attic RAM (done:
    section 4.3), which leaves banks 4 and 5 to tiles, screens, sprites and
    samples.
  - A second target for machines without attic RAM will have
    `overlay_store = $40000` and share everything else.  There the overlays
    and the picture's data divide banks 4 and 5 between them, so the
    modules' addresses (`mega65_tiles.TILE_ADDRESS`, `SCREEN_ADDRESS`) are
    constants in one place each, for that target to have its own.
  - `mega65.has_attic()` (section 5.13) is the question a game asks.
  - Nothing in the library needs the attic RAM for itself: it is where a
    game keeps what it loaded (`load_attic`) and, on `mega65`, where the
    overlays wait.  A game for both kinds of machine asks whether it is
    there and loads less at a time where it is not.
- **PAL and NTSC.**  The user chooses; a game takes its speed from the
  frame count and asks `is_ntsc()`.
- **A cartridge.**  The MEGA65's cartridge start (a signature `M65` at
  `$8007`, 8 KB copied to `$8000` and started) is described as work in
  progress, and the cartridge is seen 64 KB at a time at `$4000000`: a
  target for it would be a small loader, not a program running from ROM.
  Not planned.

### 11.1 Rail Gunner

The game's rules are in `src/game.p8`; a machine is five modules.  For the
MEGA65:

| Module | With what |
|---|---|
| `target_platform` | `mega65_tiles.init(40, 25)`, `mega65.on_vblank`: the X16's 40 columns, not the 30 of the NES and the SNES, so the arena and every table are the X16's |
| `video_platform` | `mega65_tiles`: the arena as full colour or 16 colour tiles from a map in main memory, changed cells sent each frame; drones and shots are cells, as on the other machines; blasts as sprites or as a second layer in the rows; `mega65_palette` for `tint` and `flash` |
| `audio_platform`, `music_platform` | `mega65_audio`: the SNES version's eight voices as they are (`snes.tone` and `snes.noise` become `mega65_audio.tone` and `noise`, `snes.wave` becomes `wave`), on eight of the twelve |
| `input_platform` | `mega65_input`: a joystick has one button, the game wants three and start: the keys, and a pad's extra buttons where there are any |
| `storage_platform` | `mega65_save.read` and `write` for the scores (section 5.12) |
| `screens_platform` | `mega65_tiles.text` |

The game fits in main memory without overlays (the SNES version is 32 KB),
and nothing in it needs the attic RAM.  The picture's side of it is there
now, with input, sound and the scores' file: what the port needs is its
own five modules.  Sound is the part to listen to first: nothing of
`mega65_audio` was heard (section 5.8).

### 11.2 Space Man GT

The GameTank version draws by blits: `gametank.BLIT_*` copies rectangles
from a sprite sheet in the picture chip's RAM into one of two 128 by 128
pages, with a transparent colour, and `flip_pages` shows the finished one.
The MEGA65 has the same three things under other names:

| GameTank | MEGA65 |
|---|---|
| sprite sheets in sprite RAM, loaded from cartridge banks | sheets in the attic RAM (8 MB: every sheet at once), loaded from the SD card with `load_attic` |
| a blit with a transparent colour | DMA jobs with the transparent value (section 6.5), reading the attic RAM directly |
| two pages and `flip_pages` | two screens of full colour characters in banks 4 and 5; `SCRNPTR` chooses the one shown |
| 128 by 128 pixels | a picture of 16 by 16 characters enlarged by `CHRXSCL` and `CHRYSCL`, or the game's coordinates doubled into 256 by 256 |
| colour fill, box mode | DMA fill |
| the audio processor's music | SIDs or sample channels: the music has to be made again |
| the save sector | a file |

What decides whether it is fast enough is the number of jobs: a rectangle
of w by h pixels is w jobs, one for each column of pixels (section 6.5),
about 20 bytes of list each and the time to read it beside the copying.
Thirty objects of 16 by 16 are some 500 jobs and 8 KB copied: little against
400 KB a frame, if a job's own cost is small.  In Xemu a hundred such
sprites took three frames with `mega65_fb` as it is (section 5.7; how much
of that is the building of the jobs in Prog8 was not measured); **open**:
the same on the machine.  **open**: how
fast a job reads the attic RAM; if it is much slower than chip RAM, the
sheets in use go to bank 5 first.

This is `mega65_fb` (section 5.7): `sheet`, `transparent`, `sprite`, `box`
and `flip_pages` are the GameTank's `DRAW_SPRITE`, box mode and
`flip_pages`.  Its sheets want rows of at most 255 bytes (the GameTank's
are 128 or 256), and the picture's enlargement up and down is open.

## 12. What was not right in the target, and what still is not

Found by reading the library for this document.  Put right since:

1. `textio`'s routines that write the screen themselves were the C64's with
   a correction for 80 columns; the scrolls counted 40 columns, and
   `txt.width()` and `txt.height()` were one too small (this KERNAL's
   `SCREEN` gives the last column and row, not their number).  They take the
   screen from the picture chip now (section 5), the 80 by 50 one in bank 4
   too.
2. `sys.set_irq`'s handler did not tell the picture chip that its interrupt
   was seen to, and `sys.restore_irq` turned the raster interrupt off and a
   CIA's on: on this machine the KERNAL's own routine hangs on the raster
   interrupt, so it stopped the clock and the keyboard.
3. The handlers left with three pulls where the KERNAL had pushed five (Z
   and B as well), and went on to the KERNAL's routine at an address of one
   ROM version.  They go on to what `$0314` held when the program started,
   leave as the KERNAL does, keep bit 0 of `$d030` and the multiplier's
   registers for the interrupted code, and the program's end takes them
   away.  (`$0314` is written directly, as before: **run**, it works.)
4. `cbm.Colors` is `$d800`, which is the first 1000 cells only: the library
   no longer uses it, and writes the colour RAM at `$ff80000`.
   `cbm.COLOR` was the C64's `$0286`; it is `$f1`.
5. The start sets 40 MHz, and the end puts back what was.
6. The start left Z at the value of its `map`; it is 0 now, and at the end.

Still as they were:

- `target.properties` gives `$7000-$7fff` to the variables of a program
  built with `-varsgolden`: a piece of the program's own space, since the
  machine has no memory set apart.  Such a program ends below `$7000`.
  The other candidate is `$1600-$1eff` (2.3 KB the KERNAL leaves free,
  section 2.3), which is outside the program but small.  Not decided.
- `sys.disable_runstop_and_charsetswitch`, `sys.disable_caseswitch` and
  their opposites write the C64's addresses (657, 808).  **open**: what
  they are on this KERNAL; until then they are not to be called.
- `cbm.HIBASE` (`$0288`) and the other C64 addresses in `cbm` below
  `$0300` were not checked one by one.
- `txt.lowercase()` and `txt.uppercase()` write `$d018` as on the C64;
  not tried.
- `sys.wait` counts with the second CIA's timer A, as on the C64.
  `mega65.wait_frames` is the one that needs nothing but the picture chip.

## 13. Sources

- The MEGA65 Book's source: <https://github.com/MEGA65/mega65-user-guide>
  (the appendices on the VIC-IV, the DMA controller, the 45GS02's
  registers, the hypervisor's calls, the KERNAL's jump table, the memory
  map).
- The core's register list:
  <https://github.com/MEGA65/mega65-core/blob/development/iomap.txt>, and
  `src/vhdl/gs4510.vhdl` beside it for what the DMA options do.
- mega65-libc: <https://github.com/MEGA65/mega65-libc> (memory, files,
  console, full colour text; no sprites, tiles, sound or joystick).
- Dan Sanderson's MEGA65 Digest on the raster rewrite buffer
  (<https://dansanderson.com/mega65/raster-rewrite-buffer/>) and on
  joysticks (<https://dansanderson.com/mega65/up-up-down-down/>).
- Shallan's S65 (<https://github.com/smnjameson/S65>): layers, software
  sprites, tile maps and SD card loading for KickAssembler, the nearest
  thing to what section 11 plans.
- Xemu: <https://github.com/lgblgblgb/xemu>.

Open points, beside those marked above: how a 16 colour character's two
pixels are ordered in a byte; the polarity of the row mask of a jump cell (the Book
says both); what the hypervisor's read call gives at the end of a file.
