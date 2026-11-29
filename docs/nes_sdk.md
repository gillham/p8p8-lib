# NES game development in Prog8: SDK reference

This is the reference for writing a game for the Nintendo Entertainment
System in Prog8 with p8p8 (`p8c`) and the library in `targets/nes/`.  Use
only what is described here.

Read the `prog8-coder` skill for the Prog8 language itself.  This file only
adds what is specific to the NES.

Everything here was tested in two emulators (nes_py and FCEUmm), not on
real hardware.  "Not tested" is said where it applies.

## 1. The machine in one page

| Thing | Fact |
|-------|------|
| CPU | 6502 without decimal mode (no 65C02 instructions), about 29,780 cycles per frame at 60 frames per second |
| Screen | 256 x 240 pixels, made of 8 x 8 **tiles**: a background of 32 x 30 tiles, and 64 sprites on top |
| Visible part | A TV may hide the edges: keep what matters two tiles (16 pixels) away from each |
| Picture chip | The PPU.  It has its own memory, and takes data **only in the vertical blank**, some 2,200 cycles per frame |
| Tile pictures | Two tables of 256 tiles: table 0 for the background (the library's font is there), table 1 for the sprites |
| A tile's picture | 16 bytes: 2 bits per pixel, so 4 colours, of which colour 0 is the screen's colour (or transparent, in a sprite) |
| Colours | 64 that the machine has.  32 are chosen at a time: 4 sets of 4 for the background, 4 sets of 4 for the sprites |
| Colour of a tile | Not per tile: each square of 2 x 2 tiles (16 x 16 pixels) of the background has one of the 4 sets |
| Sprites | 64 of 8 x 8 pixels; at most 8 on one line of the screen |
| RAM | 2 KB in the machine: 1,216 bytes for the program's variables, plus the zero page.  8 KB more on an MMC1 cartridge |
| ROM | `-target nes`: 32 KB.  `-target nesmmc1`: 16 banks of 16 KB (section 7) |
| Sound | Two square waves, a triangle, noise (and a sample channel that the library does not use) |
| Controllers | Two; a direction pad, A, B, Select, Start |

Some colours: `$0f` black, `$00` dark grey, `$10` light grey, `$30` white,
`$16` red, `$27` orange, `$28` yellow, `$2a` green, `$21` light blue,
`$12` blue, `$14` purple.  The first digit (0-3) is the brightness, the
second (1-c) the hue.  Do not use `$0d`: some TVs lose the picture.

## 2. A program

### 2.1 Skeleton

A sprite that the direction pad moves, a text, a tone on A.

```prog8
; file: skeleton.p8
%import textio
%option romable
%zeropage basicsafe

main {
    ubyte px = 120
    ubyte py = 100
    ubyte[16] block                         ; a tile's picture, made here

    sub start() {
        ubyte i
        for i in 0 to 7 {
            block[i] = $ff                  ; the first bit plane: all pixels colour 1
            block[i + 8] = 0
        }
        nes.queue_patterns(1, 1, &block, 1) ; tile 1 of the sprites' table
        nes.queue_palette(17, $16)          ; the first sprite colour set's colour 1: red
        nes.queue_text(11, 4, "HELLO, NES")
        nes.await_draw_queue()
        nes.sprite_tile(0, 1, 0)

        repeat {
            sys.waitvsync()
            nes.update_inputs()
            if nes.player1_buttons & nes.PAD_LEFT != 0   px--
            if nes.player1_buttons & nes.PAD_RIGHT != 0  px++
            if nes.player1_buttons & nes.PAD_UP != 0     py--
            if nes.player1_buttons & nes.PAD_DOWN != 0   py++
            if nes.player1_new_buttons & nes.PAD_A != 0
                nes.tone(0, 253, 10)
            if nes.player1_new_buttons & nes.PAD_B != 0
                nes.sound_off()
            nes.sprite_position(0, px, py)
        }
    }
}
```

`%option romable` is not required: every program for this machine is built
that way, so the build stops when the program writes to something that is
in ROM (section 3, rule 1).  Saying it does no harm, and a program that is
also for other machines may want it.

### 2.2 Build and run

```
p8c -meminfo -target nes -out build src/game.p8        # build/game.nes, 32 KB of program
p8c -meminfo -target nesmmc1 -out build src/game.p8    # build/game.nes, an MMC1 cartridge
```

- The result is an iNES file, which emulators and flash cartridges take.
- `-meminfo` prints how full the program's memory is.  Read it after every
  build.
- `-asmlist` writes `build/game.list`, with the address of every variable.
- Both targets take the same source.  Start with `nes`; go to `nesmmc1`
  when the variables or the program do not fit (section 7).

### 2.3 Space

The skeleton above is 2,326 bytes, of which the library is nearly all.

| | `nes` | `nesmmc1` |
|---|---|---|
| Program | 32 KB | 16 KB for the main program, 15 banks of 16 KB beside it |
| Variables | 1,216 bytes (`$0340-$07ff`) | 8,190 bytes (`$6000-$7ffe`); `$0340-$07ff` is free |
| Zero page | `$22-$f5` for variables with `@zp` | the same |

On `nes` the assembler stops with "too many variables/data for BSS
section" when the variables do not fit.  A 256 byte array is a fifth of
all there is.

## 3. Rules

These are the mistakes that are easy to make.

1. **An array or string with values is read-only.**  `ubyte[4] t = [1,2,3,4]`
   and `str s = "abc"` are in ROM.  A write to them stops the build
   ("ROMable code: this writes into the program").  A write through a
   pointer is not seen by the build, and just does nothing.  For a table that changes, declare it
   without values (`ubyte[4] t`) and fill it in code.  A single variable
   with a start value (`ubyte lives = 3`) can be changed.
2. **Never write to the PPU yourself while the picture is on.**  Everything
   that changes the screen goes through the draw queue (section 4) or the
   sprite routines.  A write to `nes.PPUADDR` or `nes.PPUDATA` outside
   `screen_off()` ... `screen_on()` garbles the picture.
3. **What the draw queue gets by address is read later**, in the next
   vertical blank: the data of `queue_tiles`, `queue_text`,
   `queue_palettes` and `queue_patterns`.  Do not change or reuse that
   memory before `nes.await_draw_queue()`.  Data in ROM is always safe on
   `nes`; for `nesmmc1` see section 7.
4. **`$fe` and `$ff` of the zero page are the library's** (the vertical
   blank uses them).  So are `$0300-$033f`.
5. **Random numbers: the `_rom` routines.**  `math.rnd_rom()`,
   `math.rndw_rom()`, `math.randrange_rom(n)`, `math.randrangew_rom(n)`,
   after one `math.rndseed_rom(sys.entropy(), sys.entropy())`.  Take the
   seed after the player has pressed something: `sys.entropy()` is made
   from the count of frames.  `math.rnd()` and the others without `_rom`
   write into the program.
6. **No floats.**  There is no `floats` module for this machine.
7. **A bit test needs `!= 0` or `== 0`**: `if buttons & nes.PAD_A != 0`.
8. **A `ubyte` wraps at 256**, also in the middle of an expression: write
   `(x as uword) + w` when the sum can pass 255.
9. **Queue routines change `cx16.r0`** when they take an address there
   (`queue_patterns` and `vram_copy` say so), and all of them change A, X
   and Y: nothing to think about in Prog8 code, but assembly must not
   count on them.
10. **A subroutine's parameters and variables are RAM** that is never given
    back.  On `nes`, with 1,216 bytes, prefer a few shared variables over
    many subroutines with many parameters.

## 4. Drawing

### 4.1 Frames and timing

| Routine | What it does |
|---------|--------------|
| `sys.waitvsync()` | Wait for the next vertical blank; what was queued is on the screen when it returns |
| `sys.wait(frames)` | Wait that many frames (`uword`) |
| `cbm.RDTIM16()` | The count of frames since the start (`uword`) |
| `nes.await_draw_queue()` | Wait until everything queued is written |

The loop of a frame: `sys.waitvsync()`, `nes.update_inputs()`, the game's
logic, then queue what changed and set the sprites.  A frame that takes
longer than 29,780 cycles simply shows for two frames.

### 4.2 The draw queue

A `queue_` routine puts an entry into a small list and returns.  The
vertical blank writes the list to the PPU and empties it.  When the list
is full, or the blank's time is used up, the routine waits for the next
frame: nothing is lost, the program only gets slower.

**A frame has room for about 16 single tiles, or 130 tiles of one kind, or
64 bytes from memory** (or a mix).  So change what changed, not the whole
screen.  For a whole screen at once: section 4.5.

Columns are 0-31 and rows 0-29, from the upper left corner of the screen.
(Columns 32-63 are a second screen to the right of the first, for
scrolling: section 4.6.)

| Routine | What it does |
|---------|--------------|
| `nes.queue_tile(column, row, tile)` | One tile of the background |
| `nes.queue_fill(column, row, tile, count)` | The same tile `count` times (1-127) to the right; it goes on in the next row at the screen's edge |
| `nes.queue_fill_down(column, row, tile, count)` | The same downwards (1-30) |
| `nes.queue_tiles(column, row, &data, count)` | `count` tiles (1-64) from memory, to the right |
| `nes.queue_tiles_down(column, row, &data, count)` | The same downwards (1-30) |
| `nes.queue_text(column, row, text)` | A string (up to 64 characters): the font's tiles are the character codes |
| `nes.queue_attribute(column, row, value)` | The colour sets of a square of 4 x 4 tiles: see 4.3 |
| `nes.queue_palette(index, colour)` | One of the 32 colours |
| `nes.queue_palettes(&data)` | All 32 from memory |
| `nes.queue_patterns(tile, table, &data, count)` | The pictures of `count` tiles from memory, 16 bytes each; four tiles per frame |
| `nes.await_draw_queue()` | Wait until the list is empty |

All arguments are `ubyte` except the addresses.

```prog8
; file: tiles.p8
%import textio
%option romable
%zeropage basicsafe

main {
    ; two tiles' pictures, 16 bytes each: 8 rows of the first bit plane, then 8 of the second
    ubyte[] pictures = [
        $ff,$81,$81,$81,$81,$81,$81,$ff,  0,0,0,0,0,0,0,0,                  ; a frame, colour 1
        $00,$00,$00,$00,$00,$00,$00,$00,  $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff]  ; a block, colour 2
    ; all 32 colours: four sets of four for the background, four for the sprites
    ubyte[] colours = [
        $0f,$30,$16,$2a,  $0f,$21,$11,$01,  $0f,$27,$17,$07,  $0f,$2a,$1a,$0a,
        $0f,$30,$16,$2a,  $0f,$21,$11,$01,  $0f,$27,$17,$07,  $0f,$2a,$1a,$0a]

    sub start() {
        nes.queue_patterns(128, 0, &pictures, 2)    ; tiles 128 and 129 of the background's table
        nes.queue_palettes(&colours)
        nes.await_draw_queue()
        nes.queue_fill(2, 20, 128, 28)              ; a row of frames
        nes.queue_fill_down(2, 21, 129, 6)          ; a column of blocks
        nes.queue_tile(29, 20, 129)
        nes.queue_attribute(0, 5, %01010101)        ; the 4 x 4 tiles at column 0-3, row 20-23: colour set 1
        txt.print("score ")
        txt.print_uw(12345)
        nes.await_draw_queue()
        repeat {
        }
    }
}
```

### 4.3 Colours

- `queue_palette` index 0-15: the background's four sets of four; 16-31:
  the sprites' four sets.  Index 0 is the screen's colour.  The first
  colour of the other sets is not used (the background's) or transparent
  (the sprites').
- When a program starts, every set is black, white, light grey, dark grey.
  The text is colour 1 of set 0: `nes.queue_palette(1, colour)` changes
  the colour of all text.
- Which set a part of the background has is kept for squares of 2 x 2
  tiles, four of them in a byte: `nes.queue_attribute(column, row, value)`
  sets the byte of the square of 4 x 4 tiles at tile column `column * 4`,
  tile row `row * 4` (`column` 0-7, `row` 0-7).  The value is
  `%ddccbbaa`: `aa` the set of the upper left 2 x 2 tiles, `bb` upper
  right, `cc` lower left, `dd` lower right.
- The library keeps no copy of these bytes.  A game that changes single
  2 x 2 squares keeps the 64 bytes itself, or lays its screen out so that
  whole 4 x 4 squares share their sets.

### 4.4 Sprites

The sprites are a list in RAM that goes to the PPU in every vertical
blank.  Nothing is queued: set them, and they are there in the next frame.

| Routine | What it does |
|---------|--------------|
| `nes.sprite_tile(number, tile, attributes)` | Sprite 0-63: its picture (a tile of table 1), and its colour set 0-3 with `nes.SPRITE_FLIP_H`, `nes.SPRITE_FLIP_V`, `nes.SPRITE_BEHIND` added |
| `nes.sprite_position(number, x, y)` | Where its upper left corner is |
| `nes.sprite_hide(number)` | Off the screen |
| `nes.hide_sprites()` | All 64 off the screen |

- A sprite is drawn one line below its `y`.  With `y` from 239 on it is
  not on the screen.
- A figure bigger than 8 x 8 is several sprites side by side.
- Only 8 sprites show on one line of the screen: the ones with the higher
  numbers are left out there.
- Table 1 is empty when a program starts.  Fill it with `queue_patterns`
  (a few tiles) or with `vram_copy` (many).
- `nes.oam` is the list itself (`ubyte[256]`: y, tile, attributes, x for
  each sprite), for code that wants to write it directly.

### 4.5 Much at once

A new screen is more than the queue should carry.  Switch the picture off,
write to the PPU directly, switch it on:

```prog8
; file: bulk.p8
%import textio
%option romable
%zeropage basicsafe

main {
    sub start() {
        nes.screen_off()
        nes.vram_address($1000)                     ; the sprites' table of pictures
        cx16.r0 = &sprites.pictures
        nes.vram_copy(cx16.r0, 32)                  ; 2 tiles here; a whole table is 4096
        nes.screen_on()
        nes.sprite_tile(0, 1, 0)
        nes.sprite_position(0, 124, 116)
        repeat {
        }
    }
}

sprites {
    %option force_output
pictures:
    %asm {{
        .fill 16, 0
        .byte $3c,$7e,$ff,$ff,$ff,$ff,$7e,$3c, 0,0,0,0,0,0,0,0
    }}
}
```

| Routine | What it does |
|---------|--------------|
| `nes.screen_off()` | Wait for the queue, then no picture; the vertical blank leaves the PPU alone |
| `nes.vram_address(address)` | Where the next bytes go in the PPU's memory |
| `nes.vram_copy(&data, count)` | `count` bytes (`uword`) from memory to there; `cx16.r0` is changed |
| `nes.PPUDATA = value` | One byte to there |
| `nes.screen_on()` | The picture again, from the next frame |

The PPU's memory: `$0000` table 0 of the tile pictures, `$1000` table 1,
`$2000` the first screen's tiles (960 bytes, row after row) and `$23c0` its
64 attribute bytes, `$2400` and `$27c0` the second screen's, `$3f00` the
32 colours.  Do not queue anything while the screen is off: the queue
would wait for ever.  The picture is black while this goes on.

### 4.6 Scrolling

`nes.scroll(x, y)` says which pixel of the two screens side by side
(512 x 240) is the upper left corner of the picture: `x` 0-511 (`uword`),
`y` 0-239.  It takes effect in the next frame.  The picture wraps around
at the right edge of the second screen.  A game that scrolls further
queues a new column (`queue_tiles_down`) just outside the picture before
it comes in.

Not tested.  The text screen scrolls by setting `y` itself, so a program
uses either `txt`'s scrolling or `nes.scroll`.

### 4.7 Text (module `textio`)

Prog8's usual `txt` routines work: `txt.print`, `print_ub`, `print_uw`,
`print_ubhex`, `chrout`, `nl`, `spc`, `cls`, `plot(column, row)`.

- The text screen is 28 columns by 26 rows, two tiles in from every edge
  of the PPU's screen, so that a TV shows all of it.  Text column 0, row 0
  is tile column 2, row 2.
- `txt.setchr(column, row, character)` puts one character without moving
  the cursor.  `txt.rvs_on()` and `txt.rvs_off()` switch reversed text.
- `nes.font()` is the address of the font in the program: 128 characters
  of eight bytes, a byte a row.
- The font is OSCII: ASCII with small letters, at tiles 0-127 of table 0;
  tiles 128-255 are the same reversed.  A game's own background tiles can
  replace any of them (`queue_patterns(tile, 0, ...)`); the reversed half
  is the one to give up first.
- When the last row is full the screen scrolls up.  A game that draws its
  own background keeps its text above the last row, or uses
  `nes.queue_text`, which knows no cursor and never scrolls.
- `txt.cls()` switches the picture off for a moment.
- Printing goes through the draw queue, 16 characters per frame.

### 4.8 Writing to the PPU yourself

```prog8
    asmsub blank() {
        %asm {{
            ; a list that the program made during the frame, to $2006 and $2007
            rts
        }}
    }
    ...
    nes.on_vblank(&blank)       ; called in every vertical blank from now on
    nes.on_vblank(0)            ; not any more
```

For a game that changes more of the background than the draw queue takes,
or whose frame is sometimes longer than 29,780 cycles: the routine runs
when the blank comes, wherever the program is, so a long frame costs its
own time and not a whole extra frame.  It is called after the sprites'
list is sent and before the draw queue.  Rules:

- about 1600 cycles, less what the draw queue holds;
- assembly with A, X, Y and its own variables: the zero page's scratch
  cells and `cx16.r0`-`r15` belong to what it interrupted;
- the library sets the scroll position, PPUCTRL and PPUMASK afterwards
  (`nes.scroll_x`, `scroll_y`, `ctrl`, `mask`);
- on `nesmmc1`: in the main program, calling nothing in a bank;
- not called while the draw queue is being added to or `txt.clear()` runs.

## 5. Input

Call `nes.update_inputs()` once per frame.

| Variable | Meaning |
|----------|---------|
| `nes.player1_buttons` | Buttons that are down now (`ubyte`) |
| `nes.player1_new_buttons` | Down now and not at the previous `update_inputs()`: use for "pressed" |
| `nes.player2_buttons`, `nes.player2_new_buttons` | The same for the second controller |

Masks: `nes.PAD_A`, `PAD_B`, `PAD_SELECT`, `PAD_START`, `PAD_UP`,
`PAD_DOWN`, `PAD_LEFT`, `PAD_RIGHT`.

```prog8
if nes.player1_new_buttons & nes.PAD_A != 0 {
    ; A was pressed this frame
}
```

`nes.pad(0)` and `nes.pad(1)` read a controller at once, without the
variables.  `txt.waitkey()` waits for a button of the first controller to
be pressed and let go.  There is no keyboard: `txt.input_chars` gives an
empty line.

Not tested: the second controller with buttons held, and a Famicom's
controllers at its expansion port (the library reads them too).

## 6. Sound

| Routine | What it does |
|---------|--------------|
| `nes.tone(channel, period, volume)` | Channel 0 or 1: a square wave, volume 0-15.  Channel 2: the triangle, volume 0 (off) or not 0 (on).  The tone stays until it is changed |
| `nes.noise(period, volume)` | The noise channel: period 0 (a hiss) to 15 (a rumble), volume 0-15 |
| `nes.sound_off()` | All channels silent |

- `period` is 0-2047 (`uword`).  The pitch of a square wave is
  111,860.8 / (period + 1) Hz; the triangle sounds an octave lower for the
  same period.  Some notes for the square waves: C4 427, E4 338, G4 284,
  A4 253, C5 213.  Half the period is an octave up.
- A tone does not end by itself.  A sound effect is a few calls in
  following frames: a table of periods and volumes in ROM, one step per
  frame, and volume 0 at its end.
- There is no music player yet.  The registers have their names for more
  (`nes.SQ1_VOL`, `SQ1_SWEEP`, `SQ1_LO`, `SQ1_HI`, the same with `SQ2`,
  `TRI_LINEAR`, `TRI_LO`, `TRI_HI`, `NOISE_VOL`, `NOISE_LO`, `NOISE_HI`,
  `SND_CHN`).

Tested: one tone on channel 0 (440.4 Hz for period 253) and `sound_off`.
Not tested: channel 1, the triangle, the noise.

## 7. A larger cartridge: `-target nesmmc1`

The same library and the same source, for a cartridge with the MMC1 chip.

| Thing | Fact |
|-------|------|
| Variables | In the cartridge's RAM: 7,936 bytes |
| Saved games | `nes.save`: 256 bytes at the RAM's end that are kept when the machine is off.  Nothing clears them: check a mark and a checksum |
| Main program | The last bank, always at `$c000-$ffff`: 16 KB, the library included |
| Banked window | One of the other 15 banks at a time is at `$8000-$bfff` |
| Overlays | `%overlay 1` to `%overlay 15`: each is one bank, 16,368 bytes |

### 7.1 Putting code and data in a bank

A block with `%overlay n` has its code, its strings and its arrays in that
bank.  The main program calls its subroutines as any others; the compiler
switches the bank for the call and back.  `-meminfo` shows how full each
bank is.

```prog8
; file: banks.p8   (p8c -target nesmmc1)
%import textio
%option romable
%zeropage basicsafe

main {
    sub start() {
        level1.run()                        ; the compiler switches the bank, and back
        nes.prg_bank(3)                     ; overlay 3's bank as data, at $8000
        txt.print_ub(@($8000))
        txt.nl()
    }
}

level1 {
    %overlay 2
    sub run() {
        txt.print("in bank 2\n")
    }
}

leveldata {
    %overlay 3
    %option force_output
    %asm {{
        .byte 42, 1, 2, 3
    }}
}
```

- Code in a bank can call the library, the main program and other banks.
- A call into or out of a bank costs more than a plain call (the bank is
  changed, and changed back).  Put what calls each other every frame in
  one bank, or in the main program.
- `nes.prg_bank(n)` brings overlay n's bank into the window as data for
  the **main program**.  It stays there while the main program runs, also
  across calls into overlays.  `nes.prg_bank_value` is the one that is
  there.
- Code in a bank cannot read data in another bank: let a routine of the
  main program do that.
- A block that nothing refers to is left out: a block of data only needs
  `%option force_output`.

Two options keep calls between a bank and the main program cheap (the
compiler's `docs/OVERLAYS.md` has them in full): `%option overlay_data` in
a block of a bank puts its arrays and strings there too, and
`%option overlay_safe` in a block of the main program says that it uses
no bank's data, so code in a bank calls it with a plain `jsr`.  A call
that changes banks costs about 160 cycles there and back.

### 7.2 The draw queue and banks

Rule 3 matters here.  The data that `queue_tiles`, `queue_text`,
`queue_palettes` and `queue_patterns` are given is read in the vertical
blank, and it must be in memory then.  Data in the main program and in
RAM always is.  Data in a bank is only while that bank is in the window:

- from code in the same bank: call `nes.await_draw_queue()` before the
  subroutine returns;
- from the main program after `nes.prg_bank(n)`: call
  `nes.await_draw_queue()` before the next `prg_bank` or the next call
  into an overlay.

`txt.print` and the queue routines without an address (`queue_tile`,
`queue_fill`, `queue_palette`, `queue_attribute`) copy their values and
have no such limit.

## 8. Other modules

| Module | For |
|--------|-----|
| `math`, `conv`, `strings` | Prog8's standard modules work.  `math`: the `_rom` random routines only (rule 5) |
| `textio` (`txt`) | Section 4.7 |
| `sys` | `sys.wait`, `sys.waitvsync`, `sys.entropy()`, `sys.exit(code)` (a cartridge has nothing to return to: the program stops, the picture stays) |

There is no `diskio`, no `floats`, no `graphics` (the screen is tiles, not
pixels).

## 9. When something goes wrong

| What you see | Likely cause |
|--------------|--------------|
| "ROMable code: this writes into the program" | Writing to an array or string that has values (rule 1), or `math.rnd()` (rule 5) |
| "too many variables/data for BSS section" | More variables than RAM: fewer or smaller arrays, or `-target nesmmc1` |
| A table that the program fills stays as it was | It has values in the source, so it is in ROM, and it is written through a pointer (rule 1) |
| Tiles or text appear late, the game is slow | More queued per frame than a vertical blank takes (section 4.2) |
| Garbage tiles from `queue_tiles` or `queue_text` | The data was changed before it was drawn, or it is in a bank that was no longer there (rule 3, section 7.2) |
| The picture jumps or shows stripes of garbage | Something wrote to the PPU while the picture was on (rule 2) |
| The program hangs after `screen_off()` | A `queue_` routine or `txt.print` was called before `screen_on()` |
| A sprite does not show | Its tile in table 1 is empty; or its colour set is all one colour; or more than 8 sprites on that line |
| A sprite sits one line too low | That is the machine: subtract 1 from `y` |
| Wrong colours in squares of 16 x 16 pixels | The attribute bytes: section 4.3 |
| No sound from a square wave | Period under 8, or volume 0 |

To look inside a running game: `build/game.list` has the address of every
variable.  An emulator with a debugger (FCEUX, Mesen) shows RAM, the tile
tables, the screens and the colours.

p8p8's `docs/NES.md` has how the library works inside, and how its tests
run a program in nes_py without a window.
