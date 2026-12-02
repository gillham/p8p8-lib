# Writing a game for the Sega Genesis / Mega Drive with p8p8

A guide to the `genesis` target's library: what the machine gives a
program, every routine with an example, and what to look for when
something goes wrong.  p8p8's `docs/GENESIS.md` describes what is
underneath.

**The target is new: names and details may still change.**

## 1. The machine in one page

| | |
|---|---|
| Processor | a 68000 at 7.6 MHz |
| Program | the cartridge's ROM, up to 4 MB |
| Variables | 28 KB of RAM, and 32 KB more to use by address (see 3) |
| Screen | 320 by 224 dots: 40 by 28 tiles of 8 by 8 |
| Layers | two, A in front of B, each a map of 64 by 32 cells that scrolls |
| Tiles | 1280 for the program, 16 colours each (4 bits a dot) |
| Colours | four palettes of 16, from 512 colours |
| Sprites | 80, of 1 to 4 tiles wide and high; 20 in a line |
| Sound | three square waves and noise; six FM voices |
| Controllers | two, of three or six buttons |

## 2. A program

### 2.1 Skeleton

```prog8
%import textio

main {
    sub start() {
        txt.print("hello\n")
        repeat {
            sys.waitvsync()
            genesis.update_inputs()
            if genesis.player1_new_buttons & genesis.PAD_START != 0
                break
        }
    }
}
```

The block `genesis` is always there (no import).  When `start` returns the
machine stands still with what is on the screen.

### 2.2 The game's name

The cartridge's header has a name of 48 characters, which emulators and
cartridge menus show.  It is "P8P8 PROGRAM" unless the program has this
block:

```prog8
genesisheader {
    %option force_output
    %asm {{
p8_genesis_title macro
            dc.b    "MY GAME"
            endm
    }}
}
```

### 2.3 Build and run

```
p8c -target genesis game.p8        # writes game.gen
```

It needs `vasmm68k_mot` and `vlink`.  Any Genesis emulator runs the file.

## 3. Rules

- **Variables are RAM, also those with values.**  Unlike on the NES and the
  SNES, `ubyte[4] speeds = [1,2,3,4]` can be changed.  Each such variable
  costs its size in RAM and in ROM; large tables that are only read are
  better as labelled data in an `%asm` block, which stays in the ROM.
- **Words and longs must be at even addresses.**  The 68000 stops the
  program otherwise (a red screen).  Prog8's own variables and arrays are
  even.  What can be odd: a field of a struct after a byte field, and an
  address the program works out itself.  Put a struct's words before its
  bytes.
- **The picture chip takes an address, then data.**  The library's routines
  do both; they can be called at any time, also while the picture is
  shown.  A routine in the vertical blank (`genesis.on_vblank`) may call
  them too: it is not called while the main program is in the middle of
  one.
- An address is 32 bits (`long`, `^^ubyte`, or `&name`); a `uword` does
  not hold one.  A parameter that takes `&array` is `^^ubyte`, which is
  16 bits on the 6502 machines and 32 here.
- **Variables have 28 KB**, in the RAM's upper half where the processor
  reaches them fastest.  The lower half (`$ff0000` to `$ff7fff`, 32 KB) is
  free for large buffers by address (`&ubyte[16384] big = $ff0000`).  A
  program with more than about 20 KB of variables gets all 60 KB as
  variables instead, a little slower.
- **Speed.**  Words and longs cost no more than bytes here, so there is no
  need to avoid them.  Loops that search arrays of objects are what a tick
  is spent in; in assembly they are several times faster (see section 9).
- Floats work, slowly (no FPU).  No keyboard, no files.

## 4. Drawing

### 4.1 Tiles

A tile is 8 by 8 dots, 32 bytes: a row is four bytes, a dot four bits (the
left dot the high half of the first byte), its value the colour in the
palette that the cell or the sprite names.  0 is "nothing here".

```prog8
    ubyte[32] brick = [$11,$11,$11,$11, $12,$22,$22,$21, ...]
    genesis.tiles(1, &brick, 1)             ; tile 1 from 32 bytes
```

| Routine | What |
|---|---|
| `genesis.tiles(tile, &data, count)` | the pictures of `count` tiles from tile number `tile` on (0 to 1279) |
| `genesis.font()` | the address of the library's font: 128 characters of 8 bytes, a bit a dot |

Tile 0 is best left empty: it is what the maps are full of at the start.

### 4.2 Colours

```prog8
    uword[4] colours = [$0000, $000e, $00e0, $0e00]     ; black, red, green, blue
    genesis.palette(16, &colours, 4)                    ; colours 16 to 19: palette 1
    genesis.color(0, $0400)                             ; the background: dark blue
```

A colour is a word `%0000bbb0ggg0rrr0`.  There are 64: four palettes of 16.
Colour 0 of the first palette is the screen's background; colour 0 of each
is not drawn.  Colours 15, 31, 47 and 63 are the text's four colours
(white, yellow, light blue, green at the start); change them and the text
changes.

### 4.3 The layers' cells

```prog8
    const uword BRICK = 1 + genesis.TILE_PALETTE        ; tile 1 in palette 1
    genesis.cell(genesis.LAYER_B, column, row, BRICK)
    if genesis.cell_get(genesis.LAYER_B, column, row) == BRICK ...
```

A cell is a word: the tile's number plus

| | |
|---|---|
| `genesis.TILE_PALETTE * n` | palette n (0 to 3) |
| `genesis.TILE_FLIP_H`, `TILE_FLIP_V` | mirrored, upside down |
| `genesis.TILE_PRIORITY` | in front of sprites and cells without it |

| Routine | What |
|---|---|
| `genesis.cell(layer, column, row, word)` | one cell (columns 0 to 63, rows 0 to 31; 40 by 28 are on the screen) |
| `genesis.cell_get(layer, column, row)` | what is there |
| `genesis.cells(layer, column, row, &words, count)` | a row of cells, to the right |
| `genesis.cells_down(layer, column, row, &words, count)` | a column of cells, downwards |
| `genesis.map_clear(layer, word)` | all cells of a layer |
| `genesis.cell_address(layer, column, row)` | where the cell is in the chip's memory |
| `genesis.scroll(layer, x, y)` | the dot of the map at the screen's top left corner |

A cell is written when the routine is called; there is nothing to wait for
and no limit to how many change in a frame but the time they take (about
40 cells a line of the picture).  **Layer A is where the text is**: use
layer B for the playfield, or both and keep the text's lines apart.
`genesis.map_clear(genesis.LAYER_A, 0)` clears the text too.

### 4.4 Sprites

```prog8
    genesis.sprite(0, x, y, SHIP + genesis.TILE_PALETTE)    ; number, place, tile
    genesis.sprite_size(0, 2, 2)                            ; 16 by 16: four tiles
    genesis.sprite_position(0, x, y)
    genesis.sprite_hide(0)
```

| Routine | What |
|---|---|
| `genesis.sprite(number, x, y, word)` | place and tile (with the TILE_ bits) of sprite 0 to 79 |
| `genesis.sprite_position(number, x, y)` | only the place: the top left corner, on the screen's dots; may be negative |
| `genesis.sprite_tile(number, word)` | only the tile |
| `genesis.sprite_size(number, width, height)` | 1 to 4 tiles each way |
| `genesis.sprite_hide(number)`, `genesis.hide_sprites()` | not shown |

The tiles of a sprite larger than one follow each other in memory going
down the first column, then the second.  A lower number is in front.  The
changes are on the screen after the next vertical blank.

### 4.5 Text (module `textio`)

40 columns, 28 lines, four colours: `txt.print`, `txt.print_ub` and the
others, `txt.plot(column, row)`, `txt.color(0 to 3)`, `txt.rvs_on()`,
`txt.rvs_off()`, `txt.clear_screen()`, `txt.setchr`, `txt.getchr`,
`txt.setclr`, `txt.getclr`.  Text is in front of everything; it scrolls at
the last line.  The font is OSCII: ASCII codes.

### 4.6 Anything else in the picture chip

`genesis.vram_copy(address, &words, count)`, `genesis.vram_fill(address,
word, count)` and `genesis.vram_read(address)` reach all of the chip's
memory (`genesis.VRAM_TILES`, `VRAM_MAP_A`, `VRAM_MAP_B`, `VRAM_SPRITES`,
`VRAM_HSCROLL`).  `genesis.screen_off()` and `screen_on()` blank the
picture, for a large change that should not be seen half done.

A program that writes to the chip's ports itself (`genesis.VDP_CONTROL`,
`genesis.VDP_DATA`) counts `genesis.vdp_busy` up before and down after, so
that the vertical blank does not write in between.

### 4.7 A routine in the vertical blank

```prog8
    genesis.on_vblank(&every_frame)     ; 0 for none
```

It is called 60 times a second (50 on a PAL machine), after the library
has read the controllers and sent the sprites.  It is an interrupt: keep
it short, and do not let it change what the main program is in the middle
of using.  That includes subroutines: it must not call one that the main
program also calls (a subroutine's arguments and variables are there
once), only its own.  It is skipped in a frame where the main program is writing to
the picture chip.

## 5. Input

```prog8
    genesis.update_inputs()             ; once a frame
    if genesis.player1_buttons & genesis.PAD_LEFT != 0 ...      ; held
    if genesis.player1_new_buttons & genesis.PAD_A != 0 ...     ; just pressed
```

`PAD_UP`, `PAD_DOWN`, `PAD_LEFT`, `PAD_RIGHT`, `PAD_A`, `PAD_B`, `PAD_C`,
`PAD_START`, and on a controller of six buttons `PAD_X`, `PAD_Y`, `PAD_Z`,
`PAD_MODE`.  `player2_buttons` and `player2_new_buttons` are the second
controller's.  `genesis.pad(0)` and `genesis.pad(1)` give what the last
vertical blank read, without the bookkeeping.

## 6. Sound

```prog8
    genesis.tone(0, 440, 15)            ; voice 0 to 2, Hz (110 up), volume 0 to 15
    genesis.tone(0, 0, 0)               ; silent
    genesis.noise(5, 12)                ; kind 0 to 7, volume
    genesis.fm_tone(0, 440, 15)         ; FM voice 0 to 5: struck, sounds on
    genesis.fm_off(0)                   ; let go: it dies away
    genesis.sound_off()
```

The square waves and the noise play until told otherwise.  A noise's kind
is 0 to 2 for a buzz and 4 to 6 for a hiss, high to low; 3 and 7 take their
pitch from voice 2.  The FM voices have one plain instrument;
`genesis.fm(part, register, value)` writes the chip's registers for a
program that wants its own (part 0: voices 0 to 2 and the registers for
all, part 1: voices 3 to 5).  There is no music player.

## 7. Saved games

```prog8
%import genesissave
    ...
    genesissave.write(0, 'R')               ; a mark
    genesissave.write(1, level)
    ...
    if genesissave.read(0) == 'R' ...       ; something was saved before
```

A program that imports `genesissave` is a cartridge with 8 KB of RAM that
a battery keeps (`genesissave.SIZE` bytes, places 0 to 8191); without the
import it is a ROM and nothing else.  The RAM is not cleared at the first
start: keep a mark and a checksum with what is saved, and take anything
else for "nothing saved".

## 8. Time

`sys.waitvsync()` waits for the next vertical blank, `sys.wait(n)` for n of
them.  `genesis.frames` (a `long`) counts them since the start.
`sys.entropy()` gives 16 bits for `math.rndseed`, from when it is called.

## 9. A routine in assembly

```prog8
    asmsub droneAt(ubyte x @D0, ubyte y @D1) -> ubyte @D0 {
        %asm {{
            move.l  d3,-(sp)
            lea     p8b_game.p8v_ey,a0
            lea     p8b_game.p8v_ex,a1
            moveq   #0,d3
.loop:      cmp.b   (a0,d3.w),d1
            bne.s   .next
            cmp.b   (a1,d3.w),d0
            beq.s   .found
.next:      addq.w  #1,d3
            cmp.w   #p8b_game.p8c_DRONES,d3
            bcs.s   .loop
            move.l  #255,d3
.found:     move.l  d3,d0
            move.l  (sp)+,d3
            rts
        }}
    }
```

- The assembler is vasm, Motorola syntax.  A label that starts with a dot
  is local to the routine.
- Arguments come in the registers that the declaration names, a byte with
  zeros above it; the result goes back in `d0`.
- `d0`, `d1`, `a0` and `a1` are free; every other register must come back
  as it was (`a5` is the frame, `a7` the stack).
- A variable `name` of block `game` is `p8b_game.p8v_name`, a constant
  `p8b_game.p8c_NAME`, a subroutine `p8b_game.p8s_name` (without those
  prefixes in a block with `%option no_symbol_prefixing`, as the library's
  are: `genesis.frames`).
- A Prog8 subroutine is called with `jsr`, its first two arguments in `d0`
  and `d1` when they are bytes or words.
- **Never `clr` a chip's register**, nor `add`, `or`, `bset` and their kind
  on one.  The 68000 reads an operand before it clears or changes it, and
  the picture chip does not answer a read of its data port (`$c00000`)
  while it is set up for writing: the machine stops for good.  Write
  `moveq #0,d0` and `move.w d0,$c00000`.  Most emulators let it pass;
  BlastEm, an FPGA machine and the machine itself do not.  (The compiler's
  own code writes a zero to an address or through a pointer as a `move`.)

## 10. When something goes wrong

- **It runs in an emulator and shows nothing on the machine or on an FPGA**:
  try it in BlastEm, which stops where the machine would and says why.
  "Read from VDP data port while writes are configured" is a `clr` (or
  another instruction that reads first) on `$c00000`: see section 9.
  Programs built with p8p8 0.9.0 have that in the library's start and need
  to be built again with a later one.
- **The screen turns red and everything stops**: the 68000 refused
  something, most often a word or a long at an odd address (rule 2 in
  section 3).  In an emulator with a debugger the stack has the address.
- **A sprite does not show**: more than 20 in a line, or its tile is
  empty, or `sprite_size` names tiles that were never loaded.
- **The text moved**: the program scrolled layer A.
- **Colours of the text changed**: the program loaded a whole palette of
  16; colour 15 of each is the text's.
- **A tone is an octave off or sounds rough with `genesis.fm`**: the
  library's instrument is two operators; a program's own registers replace
  it until `genesis.fm_reset()`.
