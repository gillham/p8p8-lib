# The Picocomputer 6502 in Prog8

The `rp6502` target of p8p8 (`p8c`), for the [Picocomputer
6502](https://picocomputer.github.io/): a WDC 65C02 with 64 KB of RAM, of
which nothing is reserved, and a host (the RIA) behind 32 registers at
`$FFE0` that has the files, the video, the sound, the keyboards and
gamepads and the clock.  This page says what the target has now and what is
planned; it grows with the library.

Read the `prog8-coder` skill for the Prog8 language itself, and the
machine's own manual for the machine.

## 1. A program

```
%import textio
%zeropage basicsafe

main {
    sub start() {
        txt.print("hello\n")
        sys.exit(0)
    }
}
```

```
p8c -target rp6502 hello.p8          # hello.rp6502
rp6502-emu hello.rp6502              # in the emulator's window
rp6502-emu --headless hello.rp6502   # as a command of the host: its console is the terminal
p8c -target rp6502 -run hello.p8     # build and start the emulator
```

`hello.rp6502` is the machine's ROM file, which p8c writes itself: copy it
to the machine's USB drive and `load` it there, or give it to the emulator.
The SDK's `rp6502.py` is not needed.  The program is loaded at `$0200` and
starts there.

Beside it p8c writes `hello.sym`: the program's names with their addresses,
which the emulator's scripts take where a number goes (`peek main.score
10`, `poke main.lives+1 3`).  A name is the one in the source with dots:
`main.start` for a subroutine, `main.score` for a block's variable.  A
subroutine's variable is `main.start.count`.  Variables in the zero page
are in the file like the others.

- All of `$0000-$FEFF` is the program's.  The zero page from `$22` on is
  free for its variables in every `%zeropage` mode; the virtual registers
  `cx16.r0`-`r15` are at `$02-$21`.
- The CPU is a 65C02 (`-cpu 6502` for plain 6502 code).
- Text is ISO 8859-15 (`encoding = iso`): the console's code page 437 has
  the same ASCII.
- A program that ends, by returning from `start` or with `sys.exit(n)`,
  goes back to the machine's monitor.  In the emulator `n` is the exit code
  of `rp6502-emu`, so a program can be a step of a script or a test.

## 2. What there is

| | |
|---|---|
| `txt` | printing to the console and reading keys from it (`print`, `print_uw` ..., `chrout`, `nl`, `input_chars`, `waitkey`) |
| `sys.wait(n)`, `sys.waitvsync()` | n frames, one frame: by the RIA's counter of frames, 60 a second |
| `sys.exit(n)` | ends the program with that exit code |
| `sys.entropy()` | 16 bits of the machine's true random number generator, to seed `math.rndseed` with |
| `diskio` | files and directories (section 3) |
| `rp6502_vga` | the video: canvas, terminal, characters, tiles, bitmaps, sprites (section 7) |
| `graphics` | drawing into a bitmap of 320 by 240 in 16 colours: points, lines, rectangles, circles (section 7) |
| `rp6502_input` | keyboards, gamepads, the mouse and the tablet as they are (section 8) |
| `rp6502_sound` | the sound generator, the OPL2 and sampled sound (section 9) |
| `rp6502_music` | a song and effects from tables (section 9) |
| `rp6502_net` | TCP connections on a machine with Wi-Fi (section 12) |
| `rp6502_xram` | the extended memory, files straight into it, the devices' extended registers (section 4) |
| `xmem`, `xstream`, `xrects`, `xpages` | the extended memory by name, for a program and its libraries together (section 4, [xmem.md](xmem.md)) |
| `rp6502_process` | the program's arguments, starting another ROM (section 5) |
| `rp6502_time` | the clock (section 5) |
| `rp6502.*` | the RIA's registers by name, the system's calls by number (`rp6502.api`), the machine's attributes (section 6) |
| `conv`, `strings`, `math`, `buffers`, `sorting` ... | the portable modules of the library |

**Text.**  `"\n"` is a line feed (10), which is what the console and text
files have on this machine (the target file's `newline = lf`; on the
Commodores it is 13).  A key that is read (`cbm.CHRIN`, `cbm.GETIN`,
`txt.waitkey`, `txt.input_chars`) gives 13 for Return, also for the end of
a line that is piped into the emulator.  What `txt` prints goes to the
console as it is, with a carriage return in front of every line feed (the
terminal needs it), so the output of `rp6502-emu --headless` has lines
that end in CR LF.

**The screen is a terminal.**  `txt.clear_screen`, `home`, `plot`, `column`,
`color` (0-7 the terminal's colours, 8-15 the bright ones), `rvs_on`,
`rvs_off`, `setchr` and `setcc` send ANSI sequences.  `txt.width()` and
`height()` give 80 and 30, the console on the machine's monitor.  There is
no screen memory and the cursor's place is not known to the program, so
the rest of what the Commodore machines' `textio` has is not there (`row`,
`get_column`, `get_row`, `get_cursor`, `getchr`, `getclr`, `setclr`,
`fill_screen`, `clear_screenchars`, `clear_screencolors`, the four
`scroll_` routines): a program that calls one gets an error at its line.
A text screen that the program can read and write is `rp6502_vga`'s, in the
XRAM (section 7).

## 3. Files: `diskio`

The names of the library's `diskio` on other machines, on the system's
calls.  A name is a path of the machine: `notes.txt` in the current
directory, `MSC0:/games/x` on a drive, `ROM:name` a file inside the
program's own ROM file.  There is no drive number.

```
if diskio.f_open("notes.txt") {
    while true {
        ubyte length = diskio.f_readline(&line)     ; without its line end
        if diskio.f_eof()
            break
        ...
    }
    diskio.f_close()
}
if diskio.f_open_w("out.bin") {                     ; f_open_w_append: at its end
    void diskio.f_write(&data, 300)
    diskio.f_close_w()
}
uword end = diskio.load("level1.bin", $8000)        ; 0: it could not.  load_size(): its bytes
void diskio.save("level1.bin", $8000, 1024)
```

| | |
|---|---|
| `f_open`, `f_read(buffer, count)`, `f_read_all`, `f_readline`, `f_eof`, `f_seek(long)`, `f_tell`, `f_close` | one file for reading |
| `f_open_w`, `f_open_w_append`, `f_write(buffer, count)`, `f_close_w` | one for writing |
| `load` / `load_raw`, `load_size`, `save` / `save_raw` | a whole file to or from memory (a file has no address in front here, so the two of each are one) |
| `exists`, `delete`, `rename(old, new)`, `mkdir`, `rmdir`, `chdir`, `curdir()` | names |
| `lf_start_list(directory)`, `lf_next_entry()`, `lf_end_list()` | a directory's entries: `list_filename`, `list_filesize` (a long), `list_is_dir`, `list_attributes`, `list_date`, `list_time` (FAT's) |
| `open(name, flags)`, `read`, `write`, `seek(fd, offset, whence)`, `close` | by descriptor, for more files at a time (`O_RDONLY`, `O_WRONLY`, `O_RDWR`, `O_CREAT`, `O_TRUNC`, `O_APPEND`, `O_EXCL`; `NONE` is no descriptor) |
| `status_code()`, `status()` | the system's errno of what failed last (`rp6502.ENOENT` ...), and a line of text with it |

A read or a write goes through the system's stack 512 bytes at a time, each
byte by an instruction of the 6502.  For a large file that is meant for
XRAM, `rp6502_xram.load` moves it without the 6502.

## 4. Extended memory: `rp6502_xram`

XRAM is 64 KB outside of what the 6502 addresses, reached through the RIA's
two portals; the machine's devices are mapped into it by the program.  The
module is the C SDK's `xram0_` functions, on portal 0:

```
rp6502_xram.poke8($1000, 5)                 ; peek8, poke16, peek16
rp6502_xram.write($2000, &picture, 320)     ; main memory to XRAM
rp6502_xram.read(&buffer, $2000, 320)       ; and back
rp6502_xram.fill($4000, 0, 8000)
uword count = rp6502_xram.load("tiles.bin", $8000)   ; a file into XRAM, by the RIA itself
void rp6502_xram.save("shot.bin", $8000, 4096)
void rp6502_xram.xreg1(0, 0, 0, $ff00)      ; an extended register: device, channel, index, value
```

**XRAM is also far memory.**  An address from `$10000` to `$1FFFF` is XRAM
to the compiler, so a variable can live there and an address be used as
anywhere else:

```
&ubyte lives = $10010               ; a byte in XRAM, at its address $0010
&uword score = $10020
&ubyte[16] row = $10040
lives--
score += 100
row[i] = 7
@($10100) = 42                      ; peek, poke, peekw, pokew, and long variables as addresses
```

The generated code sets portal 0 for each byte it reads or writes: right
everywhere, and slower than the routines above for blocks.

`xreg1`, `xreg2` and `xreg3` set one, two or three registers from the index
on, and are false when the device refuses the value: they are what the
manual's `xreg_...` macros are in C.  Portal 1 is left to the program.  An
interrupt routine that uses portal 0 has to put its address and step back.

**Sharing it.**  Everything on this machine that is given an XRAM address
(a mode's cells and config, a palette, a font, the keyboard's bits, a sound
chip's registers) is the program's to place.  When a program is made of
parts that each need some (a user interface library, an editor, a
downloader), `%import xmem` gives it out by name instead of by agreed
numbers, and keeps data for the next program:

```
void xmem.init()
long cells = xmem.reserve("screen", 4800)       ; $10000-$1ffff: lsw(cells) is the XRAM address
long text = xmem.keep("editor.text", 16384)     ; still there for the next program
```

See [xmem.md](xmem.md), "The Picocomputer 6502".

## 5. The program and the clock

```
%import rp6502_process
ubyte count = rp6502_process.args()             ; arg(0) is the ROM's own path
txt.print(rp6502_process.arg(1))                ; "" when there is none
void rp6502_process.exec("MSC0:/games/hopper.rp6502")
void rp6502_process.exec_with(path, "level", "3", 0)    ; up to three arguments
```

`exec` starts another ROM in place of this one and comes back only when it
could not (`rp6502.ria_errno`).  The arguments take 512 bytes of the
program's memory, which is why they are a module.  In the emulator,
arguments follow `--`: `rp6502-emu game.rp6502 -- level 3`.

```
%import rp6502_time
if rp6502_time.now() {              ; local time; now_utc() for UTC
    ... rp6502_time.year, month (1-12), day, hour, minute, second, weekday (0: Sunday), yearday, daylight
}
long seconds = rp6502_time.seconds()    ; since 1970-01-01 00:00 UTC
```

## 6. Files in the ROM

```
p8c -target rp6502 -asset help=readme.txt -asset level1=level1.bin \
    -asset '$10000=tiles.bin' game.p8
```

`-asset name=file` puts a file into `game.rp6502` under a name: the program
opens it as `ROM:name` (`diskio.f_open("ROM:level1")`, `diskio.load`,
`rp6502_xram.load`), and so the game is one file.  The name `help` is the
text that the machine's monitor shows for the ROM.  `-asset address=file`
is memory that the machine fills before the program starts: `$10000` to
`$1FFFF` is XRAM (tiles, a palette, a font, at no cost to the program),
below `$FF00` the program's own memory.

## 7. Video: `rp6502_vga`

The machine's video is a canvas of one of six sizes with three planes on
it, back to front.  Each plane has a fill mode (the terminal, characters,
tiles or a bitmap) and sprites over it, each on a range of scanlines.
What a mode draws is in XRAM, and so is a small structure that says where
(its config): the program chooses the XRAM addresses of all of it.  The
module is the manual's `xreg_vga_...` macros and structures.

```
%import rp6502_vga

void rp6502_vga.canvas(rp6502_vga.CANVAS_320X240)       ; blank: nothing shows yet
; a bitmap of 320 by 160, 4 bits a pixel, at XRAM $0000; its config at $ff00
rp6502_xram.fill($0000, $11, 25600)
rp6502_vga.bitmap_config($ff00, 320, 160, $0000, rp6502_vga.BUILTIN)
void rp6502_vga.bitmap(rp6502_vga.BPP4, $ff00, 0, 0, 160)   ; plane 0, scanlines 0 to 159
void rp6502_vga.terminal(0, 160, 240)                   ; the console's text below
txt.clear_screen()
txt.print("You are standing in an open field.\n")
```

A scanline range is its first line and one past its last; 0 for the last is
the canvas's end.  A config, a sprite array and a palette start at an even
XRAM address.  Every routine that programs the video is false when the
machine refuses (a mode it has not, a terminal that is not a whole number
of rows).

| | |
|---|---|
| `canvas(kind)` | `CANVAS_320X240`, `_320X180`, `_320X200`, `_640X480`, `_640X360`, `_640X400`; `CANVAS_CONSOLE` is the terminal alone, as at the start |
| `terminal(plane, begin, end)` | the console's text (mode 0): 40 columns of 8 by 8 on a canvas 320 wide, 80 of 8 by 16 on one 640 wide |
| `chars_config(config, columns, rows, cells, palette, font)`, `chars(options, config, plane, begin, end)` | cells of text with their own colours (mode 1): `BPP1` (a cell is a glyph), `BPP4` (glyph, a byte of two colours), `BPP8` (glyph, foreground, background), `BPP16`; with `CHARS_8X16` |
| `tiles_config(config, columns, rows, map, palette, images)`, `tiles(options, config, plane, begin, end)` | a map of up to 256 tiles (mode 2): `BPP1` to `BPP8`, with `TILES_16X16`, `TILES_HDOUBLE`, `TILES_VDOUBLE` |
| `bitmap_config(config, width, height, pixels, palette)`, `bitmap(options, config, plane, begin, end)` | a bitmap (mode 3): `BPP1` to `BPP16`, with `BITMAP_HDOUBLE`, `BITMAP_VDOUBLE`, `BITMAP_REVERSE_BITS` |
| `position(config, x, y)`, `wrap(config, across, down)` | where a fill mode's picture is on the canvas (scrolling: write it between frames), and whether it repeats |
| `sprites(options, array, count, plane, begin, end)`, `sprite(array, n, x, y, image, palette)` | sprites of 1 to 8 bits a pixel (mode 5), one size for the array: `BPP4 \| SPRITES_16X16` |
| `csprite(array, n, x, y, image, palette, width, height, attributes)` | with `SPRITES_CUSTOM`: each sprite its own size (4 to 64 in steps of 4), depth, `SPRITE_HFLIP`, `SPRITE_VFLIP`, `SPRITE_HDOUBLE`, `SPRITE_VDOUBLE` |
| `sprites16(options, array, count, plane, begin, end)`, `sprite16(array, n, x, y, image, log_size)` | sprites of 16 bits a pixel (mode 4), square with a side of 2 to the power `log_size` |
| `asprite(array, n, x, y, image, log_size)`, `asprite_turn(array, n, log_size, angle, step)`, `asprite_transform(...)`, `asprite_move` | with `SPRITES16_AFFINE`: 16-bit sprites that turn and change size.  `asprite_turn`: angle 0 to 255 for a full turn about the picture's middle, and `step` 256 for the picture's own size, 128 for twice, 512 for half |
| `sprite_move(array, n, entry_size, x, y)` | move one (`SPRITE_SIZE`, `CSPRITE_SIZE`); off the canvas hides it |
| `pointer(array)` | the tablet's pointer from the program's own shapes (mode 6) |
| `color(red, green, blue)`, `palette_set(palette, n, colour)`, `ansi_cube(r, g, b)` | a colour of 16 bits; a colour into a palette in XRAM; a number of the built-in palette |

**Colours.**  A colour is 16 bits: `color(r, g, b)` from 0 to 255 each, and
0 is transparent.  With fewer bits a pixel, a pixel is a number in a
palette: an array of colours in XRAM, or `BUILTIN` for the machine's own
(black and white for one bit, else the 256 colours of ANSI, of which 0 is
transparent).  The fill of plane 0 is at the back and shows every colour.

**A black that covers.**  Only the value 0 is transparent.  In a palette
of the program's own, `color(0, 0, 0)` is black that hides the plane
below; in the built-in palette number 0 is the transparent one and 16
(`ansi_cube(0, 0, 0)`) is the black that covers.  So a plane of characters
over another takes 0 where the lower one should show and one of those two
where it should not.

**Characters (mode 1).**  A cell is a glyph and its colours: with `BPP4`
one byte, the background in its high half and the foreground in its low
half (`CHARS_BPP4_REVERSED`: the other way round); with `BPP8` the glyph,
the foreground, the background.  A font of the program's own is 256 glyphs
in XRAM **by rows, not by glyphs**: 256 bytes with every glyph's top row,
then 256 with the second row, and so on (2,048 bytes, 4,096 with
`CHARS_8X16`).  Row `r` of glyph `g` is at `font + r * 256 + g`, the
leftmost pixel in the highest bit.  `font_glyph(font, glyph, rows, height)`
puts one glyph there from its rows top to bottom, as fonts usually have
them:

```
ubyte[] arrow = [%00011000, %00111100, %01111110, %11111111, %00011000, %00011000, %00011000, %00011000]
rp6502_vga.font_glyph($2000, 1, &arrow, 8)      ; glyph 1 of the font at XRAM $2000
```

**Pixels in a byte.**  The leftmost pixel is in the highest bits; each row
of a bitmap, a tile or a sprite starts on a new byte.  A 320 by 240 bitmap
fits XRAM with 4 bits a pixel, a 320 by 180 or 320 by 200 one with 8.

**When to change things.**  Between frames: `sys.waitvsync()`, then write
positions, sprites or pixels.

**A sprite that turns** is drawn inside the square of its picture only, so
leave a margin of transparent pixels around what is turned or made larger.

**Drawing: `graphics`.**  The library's drawing module, as on other
machines, on a bitmap of 320 by 240 pixels in the machine's first sixteen
colours:

```
%import graphics

graphics.enable_bitmap_mode()
graphics.clear_screen(15, 4)            ; draw in white on blue
graphics.line(0, 0, 319, 239)
graphics.colors(9, 0)                   ; the stroke's colour from here on
graphics.disc(160, 120, 40)
graphics.rect(10, 10, 100, 50)          ; fillrect, circle, horizontal_line, vertical_line, plot
```

It takes XRAM from `$0000` to `$95ff` and 14 bytes at `$9600`, on plane 0;
the rest is the program's, so sprites and the console's text go over it
(`rp6502_vga.sprites`, `rp6502_vga.terminal(1, 208, 240)`).  What is
outside of the picture is not drawn.  There is no text in it yet: the
terminal or a row of characters (mode 1) on another plane has the text.

## 8. Input: `rp6502_input`

The console gives the characters that keys type.  For a game there is the
state of the devices themselves, which the machine keeps up to date in XRAM
at addresses the program chooses:

```
%import rp6502_input

void rp6502_input.keyboard_on($ff00)                ; 32 bytes of XRAM
void rp6502_input.gamepads_on($ff20)                ; 40 bytes: four gamepads
repeat {
    sys.waitvsync()
    if rp6502_input.key(rp6502_input.KEY_SPACE) ...             ; down now
    if rp6502_input.gamepad(0) {                                ; the first one is connected
        if rp6502_input.pad_dpad & rp6502_input.DPAD_LEFT != 0 ...
        if rp6502_input.pad_btn0 & rp6502_input.BTN0_A != 0 ...
    }
}
```

| | |
|---|---|
| `keyboard_on(address)`, `key(code)`, `any_key()`, `caps_lock()`, `num_lock()`, `scroll_lock()`, `keys_read(buffer)` | the keyboard: a bit for each key.  A `KEY_...` number says where a key is, not what is printed on it (USB's numbers: `KEY_W`, `KEY_A`, `KEY_S`, `KEY_D` are the same four keys on every layout); `KEY_SHIFT_LEFT`, `KEY_CONTROL_LEFT` ... are keys like the others |
| `gamepads_on(address)`, `gamepad(n)` | a gamepad into `pad_dpad` (`DPAD_...`, and `PAD_CONNECTED`, `PAD_HAS_STICKS`, `PAD_TYPE_...`), `pad_sticks` (the sticks as directions: `LSTICK_...`, `RSTICK_...`), `pad_btn0` (`BTN0_A`, `_B`, `_X`, `_Y`, `_L1`, `_R1` ...), `pad_btn1` (`BTN1_START`, `_SELECT`, `_L2` ...), `pad_lx`, `pad_ly`, `pad_rx`, `pad_ry` (-128 to 127), `pad_l2`, `pad_r2` (0 to 255) |
| `mouse_on(address)`, `mouse()` | how far the mouse moved since the last call: `mouse_dx`, `mouse_dy`, `mouse_dwheel`, `mouse_dpan`, and `mouse_buttons` (`MOUSE_LEFT` ...).  It counts in bytes: call it every frame |
| `tablet_on(address)`, `tablet()`, `tablet_cursor(shape)` | a pointer on the canvas, which a mouse, a pen or a finger moves: `tablet_x`, `tablet_y` in pixels, `tablet_flags` (`TABLET_LEFT` ..., `TABLET_HOVER`); the machine draws it (`CURSOR_ARROW`, `CURSOR_HAND` ..., `CURSOR_OFF`) |

The buttons' names are places, as on an Xbox pad: `BTN0_A` is the lower
one of the four, `BTN0_B` the right one.  A pad in the SNES's style, which
prints A on the right one, gives `BTN0_B` for it (seen on the machine).

The mouse is for movement itself (turning a view); the tablet for pointing
at things.  To see a key go down or come up, keep the last reading and
compare.

## 9. Sound: `rp6502_sound`

```
%import rp6502_sound

void rp6502_sound.psg_on($fe00)                                 ; 64 bytes of XRAM
rp6502_sound.psg_voice(0, rp6502_sound.WAVE_SQUARE, 128, 0)     ; channel, wave, duty, pan
rp6502_sound.psg_envelope(0, 0, 2, 4, 8, 6)     ; attack level and rate, decay level and rate, release rate
rp6502_sound.psg_note(0, 440)                   ; hertz: the note starts
...
rp6502_sound.psg_release(0)                     ; and fades out
```

**The sound generator** has eight channels, each a sine, square, sawtooth,
triangle or noise wave (`WAVE_...`) with an envelope and a place between
the speakers (pan -63 to 63).  A level is how much quieter than full (0
full, 15 silent); a rate 0 (2 ms to rise, 6 ms to fall) to 15 (8 s, 24 s).
`psg_volume(channel, level)` changes how loud a held note is (the
envelope's decay level alone; at once, as long as it is not louder than
the attack level).  There are eight channels and no more; the OPL2 has
nine.
`psg_note3` takes thirds of a hertz, which is what the generator has, for
notes that are in tune; `psg_pitch3` changes the pitch of a note that
plays.

**The OPL2** is the FM chip of the AdLib cards, nine channels:
`opl_on(address)` (256 bytes of XRAM), `opl(register, value)` with the
registers as any guide to that chip has them, `opl_note(channel, fnum,
octave)` and `opl_release`.  The machine paces the writes.

**Sampled sound**: `pcm_open(rate, bits, channels)` (up to 48000 hertz, 8
or 16 bits, 1 or 2 channels), `pcm_write(samples, count)`, which takes as
many bytes as fit in its 4096 and says how many, `pcm_waiting()`,
`pcm_stop()`, `pcm_close()`.  8-bit samples are 0 to 255 with silence at
128, as in a WAV file.

**Music and effects: `rp6502_music`.**  A song and sound effects from
tables, on the sound generator: up to six tracks of notes on channels 0 to
5, and effects on channels 6 and 7.  The game calls `tick()` once in its
loop.

```
%import rp6502_music

ubyte[] song = [
    2, 96,                                              ; tracks; a step is a tenth of a second
    rp6502_sound.WAVE_SQUARE, 12, 6,    60, 2,  64, 2,  67, 4,  0, 2,   255,
    rp6502_sound.WAVE_TRIANGLE, 15, 0,  36, 8,  43, 2,              255
]
ubyte[] zap = [ $00,$30,15,  $00,$24,12,  $00,$18,9,  0,0,255 ]

rp6502_music.init($fe00)                ; the sound generator's 64 bytes of XRAM
rp6502_music.play(&song, true)          ; true: over and over
void rp6502_music.effect(0, &zap, 5)    ; channel 0 or 1, rank 5
repeat {
    ...
    rp6502_music.tick()
}
```

A track is a wave, a volume (1 to 15), how fast the volume falls while a
note is held (0: it stays), and pairs of a note (60 is middle C, 0 a rest)
and its steps, ended by 255.  An effect is frames of three bytes: the pitch
in thirds of a hertz and the volume (plus 128 for noise), ended by a
volume of 255.  A new effect takes a channel unless the one there has a
higher rank.  The module's own comment has all of it.

## 10. Making the data: `p8rpassets`

`p8rpassets` (installed beside `p8c`; a Python script) turns PNG and WAV
files into what the modules take:

```
p8rpassets bitmap title.png  -o title --bpp 4     # title.bin, title.pal
p8rpassets tiles  arena.png  -o arena --bpp 4     # arena.tiles, arena.map, arena.pal
p8rpassets sprite ship.png   -o ship  --size 16   # ship.spr, ship.pal
p8rpassets sample shot.wav   -o shot.raw          # 8 bits, one channel
```

A transparent pixel becomes colour 0; the `.pal` file is the machine's
palette (two bytes a colour, colour 0 transparent).  The data goes into the
ROM with `-asset` (section 6): at an address, and the machine has it in
XRAM before the program starts, which costs the program nothing:

```
p8c -target rp6502 -asset '$10000=arena.map' -asset '$10100=arena.tiles' \
    -asset '$10400=arena.pal' game.p8

rp6502_vga.tiles_config($ff00, 40, 30, $0000, $0400, $0100)
void rp6502_vga.tiles(rp6502_vga.BPP4, $ff00, 0, 0, 0)
```

## 11. Overlays

A program that is larger than the machine's 64 KB keeps part of its code
in overlays (`%overlay 1` in a block, or a list at the top of the program:
the compiler's `docs/OVERLAYS.md`).  Here each overlay is a file inside the
program's own ROM file, which p8c puts there, so the program is still one
file.  An overlay runs in the top 8 KB of memory ($df00 to $feff), one at a
time; a call into another one reads it in, about 5 ms for 2.8 KB at 8 MHz.

```
%overlay 1, editor, main.load_file
%overlay 2, main.help_screen
```

`-meminfo` says how full main memory and each overlay are, and `p8analyze`
(with `-map`) which routine is best in which overlay.  A call into another
overlay must not come between the arguments of a system call
(`rp6502.push_...`) and `rp6502.api`: both use the RIA's stack.

## 12. The network: `rp6502_net`

A Picocomputer whose RIA is a Pico 2 W has Wi-Fi.  What a program gets of
it is TCP: up to four connections at a time, to a host by name or address,
or waiting for a call on a port.  The data is the connection's own bytes;
nothing is added or taken.

```
%import rp6502_net

ubyte c = rp6502_net.connect("example.com", 80)     ; rp6502_net.NONE: it could not
if c != rp6502_net.NONE {
    void rp6502_net.send_all(c, "GET / HTTP/1.0\r\n\r\n", 18)
    repeat {
        uword got = rp6502_net.recv(c, &buffer, 200)    ; 0: nothing has come yet
        ...
        if got == 0 and not rp6502_net.connected(c)
            break                                        ; the other side has closed
    }
    rp6502_net.close(c)
}
```

| | |
|---|---|
| `available()` | is there a radio in the machine |
| `connect(host, port)` | waits until the connection is there or has failed, up to 30 seconds: its number, or `NONE` (`last_error`: the system's errno, or 128 plus the modem's result: 3 no carrier, 4 error, 100 no answer in time) |
| `send(c, buffer, count)`, `send_all(c, buffer, count)` | `send` gives how many bytes were taken and does not wait; `send_all` waits |
| `recv(c, buffer, count)` | the bytes that have come, 0 when there are none now; does not wait |
| `connected(c)` | false once the other side has closed and everything it sent has been read |
| `listen(port)`, `accept(c)` | wait for a call on a port; `accept` says when someone has connected (it does not wait), and the connection is then one like any other |
| `close(c)` | |

**How it is done, and what follows from that.**  The machine has no sockets
as such.  It has modems that dial a host in place of a telephone number
(`AT:` opened as a file), and the module works one for each connection: set
to plain TCP, without echo and without the `+++` escape, then `ATD` and the
host.  The Wi-Fi itself is set up in the machine's monitor (`SET SSID`,
`SET PASS`).

Three things follow from the modems, each seen on the machine:

- **The other side closing.**  A modem cannot say that apart from the
  data.  It gives the words `NO CARRIER` on a line of their own, after the
  last of the data and in a read of their own, and the module takes a read
  that is exactly those 14 bytes for the end.  A peer that sends those very
  bytes by themselves would be taken for gone.
- **Listening.**  The machine drops what a caller sends before its call is
  answered, so a connection that listens has the modem answer at the first
  ring by itself (`S0=1`): a caller that sends at once loses nothing.  When
  that caller has gone, the same connection listens on, and `accept` says
  when the next one is there.  (The manual gives the command for the port
  as `AT\L=23`; the firmware takes `AT\L23` and answers the other with
  `ERROR`.)
- **A program that is stopped from outside** (a BREAK, which a loader
  sends before it loads the next program) leaves its modems open, and one
  that listened goes on taking calls on its port: the next program's
  `listen` on that port then does not get them.  `REBOOT` in the machine's
  monitor clears them.  A program that ends by itself closes its modems.

There is no UDP, and a name is looked up by the machine when it dials.

**Tested on a machine,** not in the emulator, which has no network (the
module says so there).  `tests/rp6502/hw/nettest.p8` in the compiler's
repository fetches a web server's front page and prints it;
`netlisten.p8` there waits for callers and sends back what they send
(three callers one after the other on the same listening connection, each
sending at once: nothing lost, and each one's leaving seen).

## 13. The system's calls themselves

Everything above is made of `rp6502.api(operation)` and the RIA's stack,
and so is whatever the library does not have yet:

```
rp6502.push_string(name)            ; arguments but the last, in order
rp6502.ria_a = flags                ; the last one (ria_x, ria_sreg for more than a byte)
word result = rp6502.api(rp6502.OP_OPEN)        ; negative: it failed, rp6502.ria_errno says why
```

`push_word`, `push_string`, `push_stringz` (a string on top of other
things, with its end), `push_bytes(address, count)`, `pull_bytes(address,
count)` and `drop()` are the stack; `OP_...` the operations of the
machine's manual; `attr_get(id)` and `attr_set(id, value)` its attributes
(`ATTR_PHI2_KHZ` the clock speed, `ATTR_CODE_PAGE`, `ATTR_LRAND` ...).  The
errno numbers are those of llvm-mos (`rp6502.ENOENT` is 2), which the
program's start chooses.

## 14. What there is not yet

In the order planned:

1. Text in a bitmap (`graphics.text`).

Floats: not on this target for now.

Known: `conv.hex2uword()` does not take hex digits in lower case (`"ff"`)
on a 6502 machine with ISO text, this one among them: upstream's routine
reads them as PETSCII has them.  Write them in upper case until the
target has a routine of its own.

## 15. Tested

`make rp6502cmp` in the compiler's repository: the compiler's test programs
built for this target and run in `rp6502-emu --headless` (version 0.45)
print what they print on the host and end with the same exit code; the
files, the extended memory, the arguments, EXEC, the clock and the
attributes have programs of their own there (`tests/rp6502/`).  The video
has two (`tests/rp6502/gfx`): a bitmap over the terminal, and a scene of
tiles, a bar of text and every kind of sprite on three planes; each
picture was looked at once and is compared by its check sum since; so are
`graphics`' lines, rectangles and circles (with pixels read back for the
edges and for rows that begin and end on odd pixels) and the sprites that
turn.  The
input devices and the sound have programs that a script of the emulator
works (`tests/rp6502/input`, `tests/rp6502/sound`): it presses keys and
gamepad buttons, moves the mouse and the pointer, and looks at the sound
generators' registers.  The
music player is stepped a frame at a time with the registers printed; the
asset tool's pictures were built into a ROM and looked at once.

On the machine itself (an RP6502 with Wi-Fi and current firmware,
2026-12-16): `tests/rp6502/hw/hwtest.p8`, loaded from the USB drive as p8c
wrote it, passed all of its 35 checks.  It judges by itself the clock
(and 120 frames against the clock's seconds), the random numbers, files
and directories, the extended memory (a byte in every page among it) and
the network: a connection to a web server, its answer, the server's
closing, two connections at once.  A person answered for the rest: the
`graphics` module's picture and the text screen after it, a note of the
sound generator, one of the OPL2 and two seconds of sampled sound, each
heard, and the space bar seen held and let go.  `hwtest2.p8` the same
day, with a mouse and a gamepad: the program starting itself again with
arguments, files in the ROM (by name, into XRAM, into memory), two
overlays called in turn, the music player's tune and an effect, the scene
of tiles, text and sprites, the turned sprites, the mouse with its button
and wheel, the machine's pointer and its shapes, a gamepad's button and
its left.  Not tried there: a tablet or a pen, the sticks' other
directions and the triggers.
