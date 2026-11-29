# Writing a game for the SNES with p8c

How to use the library of p8p8's `snes` target: what the machine gives a
program, the routines, and examples that were built and run.  The compiler's
`docs/SNES.md` has what is underneath (the startup, the memory layout, how
the tests run programs in MAME).

**The target is a beginning**: names and arguments may still change.

## 1. The machine in one page

| | |
|---|---|
| CPU | 65816, in native mode, at the speed of a fast ROM: about twice a NES for a game's code.  p8c writes 6502 code with 16-bit arithmetic for words |
| Program | 32 KB of ROM (`$8000-$ffff`), and seven more banks of 32 KB for code (section 10) |
| Variables | 7424 bytes (`$0300-$1fff`), and the zero page |
| Far memory | 112 KB of RAM more, `$7e4000-$7ffffd`, by addresses of 24 bits |
| Picture | 256 by 224 pixels; tiles of 8 by 8 |
| Layers | 1 and 2: 16 colours a tile, 1024 tiles between them.  3: the text |
| Sprites | 128, of 8 by 8 or 16 by 16 pixels, 16 colours, 512 tiles |
| Colours | 256 of 32768: 128 for the layers (8 palettes of 16), 128 for the sprites |
| Sound | eight voices: four waves and noise |
| Controllers | two, twelve buttons each |
| Saves | 2 KB of RAM with a battery |
| Frame | 60 a second; the picture chip can be written in the vertical blank |

## 2. A program

### 2.1 Skeleton

```prog8
%import textio
%zeropage basicsafe

main {
    sub start() {
        txt.print("press start\n")
        repeat {
            sys.waitvsync()                 ; once a frame
            snes.update_inputs()
            if snes.player1_new_buttons & snes.PAD_START != 0
                break
        }
        txt.color(4)
        txt.print("go!\n")
        repeat {
        }
    }
}
```

A program that returns from `main.start` stops there, with the picture as
it is: a cartridge has nothing to return to.

### 2.2 The game's name

The cartridge's header has a title of 21 characters, which emulators and
cartridge menus show.  It is "P8P8 PROGRAM" unless the program has this
block (capitals, digits and spaces):

```prog8
snesheader {
    %option force_output
    %asm {{
title = "MY GAME"
    }}
}
```

### 2.3 Build and run

```
p8c -target snes game.p8         # writes game.sfc
```

`game.sfc` runs in any SNES emulator and from a flash cartridge.  It needs
`64tass` to build.

### 2.4 Space

`p8c -target snes -meminfo game.p8` prints what the program and its
variables take.  What does not fit in the 7424 bytes of variables goes to
far memory (section 7).

## 3. Rules

- **What has values in the source is ROM.**  `ubyte[4] speeds = [1,2,3,4]`
  and `str name = "abc"` cannot be changed; the build stops at a write to
  them.  Declare without values what the program changes
  (`ubyte[4] speeds`) and fill it when the program starts.  A plain
  variable with a value (`ubyte lives = 3`) is fine.
- **Words for the chip are `@nosplit`.**  Prog8 keeps a `uword` array as
  two byte arrays.  A row of a map or a list of colours that is handed to
  the library must be whole words: `uword[] @nosplit row = [...]`.
- **The chip's memory is only written in the vertical blank.**  So: the
  `queue_` routines while the picture is shown, or `snes.screen_off()`
  first and then the `vram_` routines.
- **Data of a queue entry is read later**, in the blank.  Do not change it
  before `snes.await_draw_queue()` has returned, and do not queue a local
  variable of a subroutine that returns before.
- **A byte array has 256 entries at most**, a `@nosplit` word array 128:
  that is the language's.  A longer table is labelled data in an `%asm`
  block (or `%asmbinary`), read through a `uword` pointer:
  `uword p = &main.song`, then `p[i]` with `i` a `uword`.
- No floats, no keyboard, no files.

## 4. Drawing

### 4.1 The layers

Three layers and the sprites, from the back: layer 2, layer 1, sprites,
layer 3 (the text).  A sprite's attributes and a tile's `TILE_FRONT` bit
change the order between the sprites and layers 1 and 2.  A layer is a map
of 32 by 32 cells, of which 32 by 28 are on the screen; a cell is a word:

```
tile number (0-1023)  +  snes.TILE_PALETTE * palette  (+ snes.TILE_FLIP_H, TILE_FLIP_V, TILE_FRONT)
```

Tile 0 is empty unless a program loads something there, and the maps are
all tile 0 at the start, so the layers show nothing.
`snes.layers(snes.LAYER_1 | snes.LAYER_3 | snes.LAYER_SPRITES)` chooses
what is shown.

### 4.2 Tiles

A tile of 16 colours is 32 bytes: its eight rows as bit planes 0 and 1
(two bytes a row), then the eight rows as planes 2 and 3.  The layers'
tiles are at `snes.VRAM_TILES + 16 * number`, the sprites' at
`snes.VRAM_SPRITES + 16 * number` (the chip's memory is counted in words).

```prog8
    ubyte[32] brick = [$ff,$00,$81,$7e,$81,$7e,$81,$7e,$81,$7e,$81,$7e,$81,$7e,$ff,$00,
                       0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]
    uword[4] @nosplit colours = [$0000, $1cff, $0c7f, $7fff]
    ...
    snes.queue_palette(32, &colours, 4)                 ; palette 2: colours 32 to 35
    snes.queue_tiles(snes.VRAM_TILES + 16, &brick, 16)  ; tile 1: 16 words
```

### 4.3 The draw queue

| Routine | What |
|---|---|
| `snes.queue_tile(address, word)` | one cell |
| `snes.queue_tiles(address, &data, count)` | `count` words from `data` along a row (or tiles to the tiles' memory) |
| `snes.queue_tiles_down(address, &data, count)` | down a column |
| `snes.queue_fill(address, word, count)` | the same word `count` times along a row |
| `snes.queue_fill_down(address, word, count)` | down a column |
| `snes.queue_palette(first, &data, count)` | `count` colours from colour `first` on |
| `snes.await_draw_queue()` | waits until all of it is sent |
| `snes.tile_address(layer, column, row)` | the address of a cell of layer 1 or 2 |

```prog8
    const uword BRICK = 1 + 2 * snes.TILE_PALETTE
    snes.queue_fill(snes.tile_address(1, 0, 27), BRICK, 32)         ; a floor
    snes.queue_fill_down(snes.tile_address(1, 0, 0), BRICK, 28)     ; a wall
    snes.queue_tile(snes.tile_address(1, 16, 14), BRICK + snes.TILE_FLIP_V)
```

One blank sends 32 entries and 2400 bytes (a word of a map is two).  A
routine that finds the queue full waits for the next blank and goes on, so
a whole screen can be queued in one go: it arrives over a few frames.  A
row or a column that leaves the map goes on in the chip's memory behind
it: stay inside 32 by 32.

### 4.4 A map in RAM: many cells in a frame

```prog8
    snes.cell(1, column, row, BRICK)        ; layer 1; at any time
    if snes.cell_get(1, column, row) == BRICK ...
    snes.map_clear(1, 0)
```

| Routine | What |
|---|---|
| `snes.cell(layer, column, row, word)` | a cell of layer 1 or 2, in the layer's copy in RAM |
| `snes.cell_get(layer, column, row)` | what is there |
| `snes.map_clear(layer, word)` | all 32 by 32 cells |
| `snes.map_hold(layer)` | the layer's copy is not sent from now on |
| `snes.map_changed(layer)` | send the layer's copy, and no longer hold it |

The library keeps a copy of each of the two maps in RAM and sends a copy
that changed to the chip in the vertical blank, all of it at once.  So a
cell costs a few instructions however many change, nothing has to be
waited for, and the map can be read back: the way to draw a playfield
whose objects are erased and drawn in every frame.  Use this or the draw
queue for a layer, not both (the copy overwrites the whole map).  When
both layers and the text change in the same frame, one of the three waits
for the next blank.

A picture that takes more than a frame to make would show half made.
`snes.map_hold(1)` keeps layer 1's copy in RAM whatever is written into
it; `snes.map_changed(1)` sends it and ends the hold.  The layer's bit of
`snes.map_dirty` (1 for layer 1, 2 for layer 2) is 0 again when it has
been sent, so a program that starts on the next picture at once waits for
that and holds again:

```prog8
    snes.map_hold(1)
    draw_everything()
    snes.map_changed(1)
    while snes.map_dirty & 1 != 0
        sys.waitvsync()
```

The copies are plain memory at `snes.MAP1_COPY` and `snes.MAP2_COPY` (32
rows of 32 words, far addresses).  A program may write there itself, with
a routine of its own or `farmem`; `snes.map_changed(layer)` is then what
tells the library.

### 4.5 Much at once

For loading a level, switch the picture off and write directly:

```prog8
    snes.screen_off()
    snes.vram_copy(snes.VRAM_TILES + 16, &tiles, sizeof(tiles))     ; count in bytes
    snes.vram_fill(snes.VRAM_MAP1, 0, 1024)                         ; count in words
    snes.palette(32, &colours, 16)
    snes.screen_on()
```

`snes.vram_read(address)` gives a word back.  `snes.source_bank` says in
which bank the data of `vram_copy`, `palette` and the queue's copies is: 0
for the program and the variables, `$7e` or `$7f` for far memory.  Set it
back to 0 afterwards.

### 4.6 Colours

A colour is a word: five bits each of red, green and blue, red lowest
(`$001f` red, `$03e0` green, `$7c00` blue).  Colour 0 is the screen's
background, and the first colour of every palette is "nothing".  The
text's eight colours are colours 1, 5, 9 ... 29, so a game that prints
uses the layers' palettes 2 to 7 (colours 32 to 127).  The sprites'
palettes 0 to 7 are colours 128 to 255.

### 4.7 Scrolling

```prog8
    snes.scroll1_x += 1         ; layer 1 moves a pixel to the left
    snes.scroll2_y = 16
```

`scroll1_x`, `scroll1_y`, `scroll2_x`, `scroll2_y` are words; the blank's
routine gives them to the chip in every frame.  A map wraps around at 256
pixels.  For a world that is wider, queue the column that comes into view
(`queue_tiles_down`) before it does.

### 4.8 Sprites

```prog8
    snes.sprite_tile(0, 1, snes.SPRITE_FRONT + snes.SPRITE_PALETTE * 1)
    snes.sprite_position(0, x, y)       ; x is a uword, y a ubyte
    snes.sprite_large(0, true)          ; 16 by 16: tiles 1, 2, 17 and 18
    snes.sprite_hide(0)
```

| Routine | What |
|---|---|
| `snes.sprite_tile(n, tile, attributes)` | the tile (0-255; `SPRITE_TILE_HIGH` for 256-511) and `SPRITE_FLIP_H`, `SPRITE_FLIP_V`, `SPRITE_PALETTE * p`, and one of `SPRITE_FRONT`, `SPRITE_MIDDLE`, `SPRITE_BEHIND` |
| `snes.sprite_position(n, x, y)` | the top left corner; `x` from -255 (as a `uword`) to 255 |
| `snes.sprite_large(n, bool)` | 16 by 16 pixels, or 8 by 8 again |
| `snes.sprite_hide(n)` | off the screen; `sprite_position` brings it back |
| `snes.hide_sprites()` | all of them, and all small |

The sprites' tiles are a sheet 16 tiles wide: a large sprite is the tile
that is named, the one to its right and the two below those.  The list
goes to the chip in every blank, so a sprite moves in the frame after the
call.  The chip draws 32 sprites on a line and no more.

### 4.9 Text (module `textio`)

28 columns and 26 rows, in from the picture's edges.  `txt.print` and the
other printing routines, `txt.plot(column, row)`, `txt.color(0-7)` (white,
red, green, blue, yellow, cyan, magenta, grey), `txt.rvs_on()` and
`txt.rvs_off()`, `txt.clear()`, `txt.setchr`, `txt.getchr`, `txt.setclr`,
`txt.getclr`.  Text is in front of everything and can be printed at any
time; it scrolls at the last row.  The font is OSCII: ASCII codes.
`snes.font()` is the address of its 128 characters in the main program,
eight bytes each, a byte a row: for a program that makes tiles of its own
from the letters.

### 4.10 Sending something yourself in the blank

```prog8
    asmsub blank() {
        %asm {{
            ; writes to the chip's memory, a DMA of the program's own
            rts
        }}
    }
    ...
    snes.on_vblank(&blank)      ; called in every vertical blank from now on
    snes.on_vblank(0)           ; not any more
```

The routine is called after the sprites' list is sent and before the draw
queue, wherever the program is: a frame whose work takes too long does not
hold it up.  Write it in assembly with A, X, Y and its own variables (the
zero page's scratch cells and `cx16.r0`-`r15` belong to what it
interrupted), and return with 8-bit registers.  The library sends up to
5000 bytes in a blank that has the time for about 6000.

## 5. Input

```prog8
    snes.update_inputs()                                ; once a frame
    if snes.player1_buttons & snes.PAD_LEFT != 0        ; held
        x--
    if snes.player1_new_buttons & snes.PAD_B != 0       ; went down since the last call
        jump()
```

The buttons are bits of a word: `PAD_B`, `PAD_Y`, `PAD_SELECT`,
`PAD_START`, `PAD_UP`, `PAD_DOWN`, `PAD_LEFT`, `PAD_RIGHT`, `PAD_A`,
`PAD_X`, `PAD_L`, `PAD_R`.  `player2_buttons` and `player2_new_buttons`
are the second controller's.  `snes.pad(0)` and `snes.pad(1)` read one
without the bookkeeping.

## 6. Sound

```prog8
    snes.tone(0, 901, 100)              ; voice 0: 440 Hz, volume 100 of 127
    snes.wave(1, snes.WAVE_TRIANGLE)
    snes.tone(1, 1802, 60)              ; voice 1: 880 Hz, as a triangle
    snes.noise(2, 28, 90)               ; voice 2: noise
    snes.tone(0, 0, 0)                  ; voice 0 is silent
    snes.sound_off()                    ; all are
```

| Routine | What |
|---|---|
| `snes.tone(voice, pitch, volume)` | voice 0 to 7 plays its wave; pitch = Hz times 2.048 (up to 16383), volume 0 to 127 |
| `snes.wave(voice, n)` | `WAVE_SQUARE` (at the start), `WAVE_PULSE`, `WAVE_TRIANGLE`, `WAVE_SAW` |
| `snes.noise(voice, rate, volume)` | noise; the rate (0 to 31, low to high) is one for all voices |
| `snes.sound_off()` | silence |
| `snes.dsp(register, value)` | a register of the sound chip, for what the library has no routine for |

A voice plays until its volume is set to 0; a note's length and its fading
are the program's: change the volume from the frame loop.  The eight
voices are added up, so eight at volume 127 are too loud: 40 to 60 each is
a good level for music.  There is no music player yet.

## 7. Far memory

```prog8
%import farmem
...
    &ubyte[2000] map = $7f0000              ; an array in the second 64 KB of RAM
    const long SCRATCH = $7f1000
    ...
    map[i] = 3
    @(SCRATCH + n) = map[i]
    farmem.fill(&map, 2000, 0)
    farmem.copy(&map, SCRATCH, 2000)
```

`$7e4000-$7effff` and `$7f0000-$7ffffd` are free.  An address there is a
`long`; pointers (`^^type`) stay 16 bits and do not reach it.  Access to
far memory is slower than to a variable: keep what the inner loops use in
the 7424 bytes.

## 8. Saved games

```prog8
%import snessave
    ...
    snessave.ram[0] = 'R'               ; a mark
    snessave.ram[1] = level
    ...
    if snessave.ram[0] == 'R' ...       ; something was saved before
```

A program that imports `snessave` is a cartridge with RAM that a battery
keeps; without the import it is a ROM and nothing else (and an emulator
writes no save file for it).  `snessave.ram` is an array of 256 bytes in
that RAM, which keeps what is written when the machine is switched off.
It is not cleared at the first start either: keep a mark and a checksum
with what is saved, and take anything else for "nothing saved".  The RAM
is 2 KB (`snessave.SIZE`); the rest is reached from `snessave.ADDRESS`
(`@(snessave.ADDRESS + 300)`).

## 9. Time

`sys.waitvsync()` waits for the next vertical blank, `sys.wait(n)` for
`n`.  `cbm.RDTIM16()` is the count of blanks since the start.
`sys.entropy()` gives a number to seed `math.rndseed` with: call it after
the player has pressed something.

## 10. A program of more than 32 KB

```prog8
main {
    sub start() {
        title.show()            ; a call like any other
        game.run()
    }
}

title {
    %overlay 1                  ; this block's code is in bank 1 of the cartridge
    sub show() { ... }
}

game {
    %overlay 2
    sub run() { ... }
}
```

`%overlay 1` to `%overlay 7` put a block's code into another bank of the
cartridge, 32 KB each; the file is 256 KB then.  Nothing else changes in
the source: calls into a bank, between banks and back, also through
pointers, are written by the compiler.  `p8c -target snes -meminfo` shows
what each bank holds.

- **Only code moves.**  The block's variables, strings and arrays are
  where all the others are, so any code can use them and hand their
  addresses on.  The main bank still has to hold the main program, the
  library and all strings and arrays with values.
- **A call into another bank costs** about 35 cycles more than a plain
  call and 12 bytes where it is written; within a bank a call is a plain
  one.  Keep what calls each other in a loop in the same bank.
- **Assembly in such a block** must not read a table that it defines
  itself; put the table into a block of the main program.
- The routine for `snes.on_vblank` stays in the main program.

The compiler's `docs/OVERLAYS.md` has the rest (`%overlay` in a single
subroutine, lists of what goes where, `-overlayinfo`).

### 10.1 Pictures and other data in a bank

```prog8
pictures {
    %overlay 3
    %option force_output            ; (nothing calls the block: keep it)
    tiles:
    %asmbinary "tiles.bin"
    colours:
    %asm {{
        .word  $0000, $7fff, $001f, $03e0
    }}
}
...
    snes.screen_off()
    snes.source_bank = 3
    snes.vram_copy(snes.VRAM_TILES, &pictures.tiles, 8192)
    snes.palette(32, &pictures.colours, 4)
    snes.source_bank = 0
    snes.screen_on()
```

A label with bytes behind it, in a block that is in a bank.  The routines
that send data take it from its bank when `snes.source_bank` names it:
`snes.vram_copy`, `snes.palette`, and the queue's `queue_tiles`,
`queue_tiles_down` and `queue_palette`.  For the program itself the data is
at a far address, `mklong2(3, &pictures.tiles)`: `@(address + n)`, `peek`,
and `farmem.copy(address, &buffer, count)` to bring a piece into RAM.  It
is not a Prog8 array: `pictures.tiles[i]` does not work.

## 11. When something goes wrong

| What | Why |
|---|---|
| "Program too long" | the main bank is full: move blocks of code into overlays (section 10) |
| "ROMable code: this writes into the program" | the program changes an array, string or struct that has values: section 3 |
| a row of a map shows the wrong tiles | the array is not `@nosplit` |
| tiles appear a frame or more late | the queue was full and waited; see `snes.QUEUE_BYTES` |
| garbage where queued data should be | the data changed, or was a local variable, before the blank |
| a sprite is not there | its palette is all black (colours 128 on are not set), its tile is empty, or more than 32 are on that line |
| the text has the wrong colours | the layers' palette 0 or 1 was written over it |
