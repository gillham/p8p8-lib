# The host as a machine for games (`targets/host`)

`targets/host` makes the computer p8c runs on a target for games and text
programs in the manner of the old machines: a window with a picture of
palette colours, a clock of sixty frames a second, pads and keys.  A
program calls Prog8 routines (`host`, `host_input`, `txt`) and sees nothing
of what is underneath, which is SDL2 today.

```
p8c -target host program.p8
```

That builds a program for the machine p8c runs on (it is the `llvm64`
target) with this directory's modules before the host's own, and links
SDL2, which it finds by asking `pkg-config` or `sdl2-config`.  SDL2 itself
is not part of p8p8: install it as the system has it (`brew install sdl2`,
`apt install libsdl2-dev`).  The target is a file like a machine's,
`targets/host/target.properties`: `cpu = llvm64` and the words for the link
command.

On Windows SDL2 is its development package for Visual C
(`SDL2-devel-<version>-VC.zip` of SDL's releases), unpacked anywhere.
`SDL2_DIR` in the environment names that folder for `-target host`, and
`SDL2.dll` from its `lib\x64` must be beside the program or in the `PATH`
when the program runs:

```
set SDL2_DIR=C:\SDL2
set PATH=%SDL2_DIR%\lib\x64;%PATH%
p8c -target host program.p8
```

| Module | What |
|---|---|
| `host` | the window, the picture and its palette, the frame clock, typed keys |
| `textio` | `txt`: a text screen in the window, for a program that keeps to `txt` with no change |
| `host_tiles` | the picture as two layers of 8 by 8 tiles over a backdrop colour |
| `host_input` | game controllers and the keyboard as pads |
| `host_audio` | sixteen voices set like a sound chip's registers |
| `host_save` | numbered slots of saved data |

This is a first version.  It was run on macOS (arm64, SDL 2.32 as SDL3's
compatibility library) and on Linux (x86-64, Debian 13, SDL 2.32.4) with
a window, the whole screen and the sound tried by hand, a controller on
macOS; and without a display on Windows 11 (x86-64, SDL 2.32.10).  The
tests give the same on all three, picture for picture.  Not with a window
or a sound device on Windows.  There are no sprites.

## The window, the picture and the clock (`host`)

The picture is a byte for each pixel, an index into a palette of 256
colours, and the window shows it enlarged by whole numbers.  Changing a
palette entry changes everything that is drawn in it, as on a machine with
a palette, so a fade or a cycle of colours is a few `set_palette` calls.

| Name | What |
|---|---|
| `host.title("...")` | the window's title |
| `host.wait_frame()` | shows the picture if it changed, looks at the window's events and waits for the next 60th of a second; a game's loop calls it once a turn (`sys.waitvsync()` is the same).  The frames are paced by a clock that runs on from one to the next, so sixty of them are a second whatever each turn took; a program that fell more than four frames behind starts the clock anew |
| `host.frame` | counts those frames, and wraps |
| `host.present()`, `host.refresh()` | show the picture now; show it if it changed and 1/60 s has passed (for a long computation).  A loop that calls `wait_frame()` needs neither: `present()` waits for the display too, so both in one turn halve the pace |
| `host.set_palette(index, $rrggbb)`, `host.load_palette(first, count, table)` | colours; the table has three bytes each |
| `host.size(width, height, scale_x, scale_y)` | the picture's size (at most 640 by 400) and the window's enlargement; `txt` sets it for its screen |
| `host.pixels`, `host.width`, `host.height`, `host.changed` | the picture itself, for a program that draws its own pixels (set `changed`) |
| `host.clear(color)` | every pixel |
| `host.fullscreen(true)`, `host.full_screen` | the picture on the whole screen, enlarged by a whole number with black around it; `false` for the window again |
| `host.quit_requested()`, `host.quit_exits` | closing the window ends the program; with `quit_exits = false` the program asks instead |
| `host.getkey()`, `host.waitkey()`, `host.typeahead("...")` | typed keys, as `txt` has them |
| `host.ticks_ms()`, `host.log("...")` | milliseconds since the start; a line for the terminal |
| `host.save_bmp("name.bmp")` | the picture as a file |

The person at the keyboard can change to the whole screen and back at any
time, whatever the program does: Alt and Enter (Command and Enter on a
Mac), or F11.  The window can also be resized and maximised with the
mouse, by its edges and its title bar's buttons.  `P8P8_HOST_FULLSCREEN=1` in the environment starts a program
that way.  The picture keeps its shape and its sharp pixels: it is enlarged
by the largest whole number that fits.  `host.fullscreen()` is for a game
that offers the choice in a menu of its own.

## Tiles (`host_tiles`)

The picture of a game: cells of 8 by 8 pixels in two layers over a backdrop
colour, as the Commander X16 has them.  Layer 0 is behind, layer 1 in
front; where a tile of layer 1 has nothing, layer 0 shows, and where that
has nothing, the backdrop.  So a playfield's grid goes on layer 0 once and
everything that moves on layer 1, with no tile that has the grid drawn in.

```
host_tiles.init(40, 30)                     ; 320 by 240 pixels, three of the screen's for each
host_tiles.load_1bpp(1, &shapes, 12)        ; tiles 1 to 12 from 8 bytes each
host_tiles.backdrop(0)
repeat {
    host_tiles.put(1, x, y, 0, 0)           ; erase
    ...
    host_tiles.put(1, x, y, 3, 14)          ; tile 3 in colour 14
    host.wait_frame()                       ; now the frame is seen
}
```

A tile is 64 bytes, a byte a pixel: 0 is nothing, 255 is the cell's
colour, and 1 to 254 are that palette entry whatever the cell's colour is.
One tile of 255s is thus drawn in any colour, and a tile may have fixed
colours beside it.  Tile 0 is empty until a program loads it; there are
1024 tiles.

| Routine | What |
|---|---|
| `init(columns, rows)` | the picture (at most 80 by 50 cells), empty, and its window |
| `load(first, pixels, count)` | tiles from 64 bytes each |
| `load_1bpp(first, bits, count)` | tiles from 8 bytes each: a set bit is the cell's colour |
| `font(first)` | the library's font as 256 tiles: character `c` (CP437) is tile `first + c` |
| `put(layer, x, y, tile, color)` | a cell |
| `get(layer, x, y)`, `get_color(layer, x, y)` | what a cell has |
| `fill(layer, x, y, w, h, tile, color)`, `clear(layer)` | a rectangle of cells; a whole layer empty |
| `text(layer, x, y, color, "...")` | a string with the font's tiles (it loads the font at the top of the tiles if the program has not) |
| `backdrop(color)` | the colour behind both layers |
| `visible(false)` | the picture is the backdrop alone until `visible(true)`; what is put meanwhile is kept |

What is put is in the picture at once but on the screen only when the
frame is shown (`host.wait_frame()`, `host.present()`), so a turn that
erases and draws again is never seen half done.  A cell that is put with
the tile and colour it already has costs nothing.  The colours are the
host's palette: `host.set_palette` and `host.load_palette`, also after the
drawing.

`tests/hostsdk/tiles.p8` shows all of it; with an argument its window stays
and a ship moves with pad 0.

## The text screen (`txt`)

80 columns and 25 rows at the start; `txt.screen(columns, rows)` makes
another (at most 80 by 50) and a new window with it.  The window shows
each pixel as a block of whole pixels: three by three for a screen of 40
columns, two wide and four high for 80 by 25, so that the letters keep the
shape they have on a PC.  `txt.title`, `txt.set_palette`, `txt.save_bmp`,
`txt.typeahead` and `txt.refresh` are the `host` routines of those names,
so that a text program need not name `host`.

A cell has a character (0 to 255), a text colour and a background colour
(0 to 15 each).  The window is made at the first use of the screen.

| Routine | What |
|---|---|
| `chrout`, `print`, `print_ub` ... `nl`, `spc` | at the cursor, in the colours that are set; the last line scrolls |
| `color(c)`, `color2(text, background)` | the colours of what is printed from now on |
| `rvs_on()`, `rvs_off()` | the two colours exchanged |
| `plot(column, row)`, `column(c)`, `home()`, `get_column()`, `get_row()` | the cursor, from 0 |
| `cls()`, `clear_screen()` | every cell a space in the colours that are set |
| `setchr`, `getchr`, `setclr`, `getclr`, `setbg`, `setcc` | a cell's character and colours, wherever the cursor is |
| `fill_screen(char, color)`, `clear_screenchars(char)` | all cells |
| `scroll_up()` | every line a line higher |
| `width()`, `height()`, `size()` | the screen's size |
| `set_palette(index, $rrggbb)` | one of the colours; what is on the screen in it changes too |
| `page(txt.PAGE_CP437)`, `page(txt.PAGE_ISO)`, `iso()`, `iso_off()` | the character set |
| `save_bmp("name.bmp")` | the screen as a picture file |

`chrout` takes 10 and 13 as a new line, 8 as a step back and 7 as the bell
(silent); every other code is drawn.  `setchr` draws those four too.

The colours are the PC's sixteen at the start (`txt.COLOR_BLACK` ...
`txt.COLOR_WHITE`); a program written for another machine's colour numbers
sets the palette to that machine's.

## The window is shown when the program waits

There is no call that a text program makes to say "show this now", so the
library does it: when a key is read (`getkey`, `waitkey`, `input_line`),
in `sys.wait` and `sys.waitvsync`, and at most sixty times a second while
the program prints.  `sys.waitvsync()` shows the screen and waits for the
display, which paces a loop to the display's rate; without a display that
waits (SDL's dummy driver, a remote session) it is a 60th of a second.

A program that computes for seconds without printing or reading a key
calls `txt.refresh()` now and then, or the window does not answer the
system.  When the program ends, the window goes with it: end with
`void txt.waitkey()` to keep the last screen.  Closing the window ends the
program.

## Keys

`getkey()` gives the key that was typed or 0, `waitkey()` waits for one.
The codes are those of the host's `textio`: `txt.KEY_UP`, `KEY_DOWN`,
`KEY_LEFT`, `KEY_RIGHT`, `KEY_ENTER`, `KEY_ESC`, `KEY_BACKSPACE`,
`KEY_BREAK` (Ctrl-C), `KEY_TAB`, and the character for everything else, as
the keyboard layout gives it.  `input_line`, `input_chars`, `readln` and
`prompt` read a line with a cursor; backspace takes a character back.
`txt.typeahead("text")` puts keys in front of the keyboard's, for a test or
an answer given ahead.

## Controllers and the keyboard as pads (`host_input`)

`%import host_input` gives a game what a console's library gives it: a word
of buttons for each pad, read once a frame.

```
host_input.init()
repeat {
    host_input.update()
    if host_input.pads[0] & host_input.LEFT != 0 ...
    if host_input.pressed[0] & host_input.A != 0 ...      ; held now, not at the update before
    sys.waitvsync()
}
```

| Name | What |
|---|---|
| `init()` | looks for controllers; `update()` does it by itself the first time |
| `update()` | reads everything; controllers that were plugged in since are given a place (looked for twice a second), one that is gone leaves its place empty |
| `pads[0..3]`, `pressed[0..3]` | the buttons held, and those newly held: `UP DOWN LEFT RIGHT A B X Y START SELECT L R GUIDE LSTICK RSTICK` |
| `connected(n)`, `count()`, `name(n)` | is a controller in the place, how many are there, and its name as SDL has it |
| `axis(n, host_input.AXIS_LEFT_X)` | a stick's place, -32768 to 32767, or a trigger's (`AXIS_LEFT_Y`, `AXIS_RIGHT_X`, `AXIS_RIGHT_Y`, `AXIS_TRIGGER_LEFT`, `AXIS_TRIGGER_RIGHT`) |
| `key(host_input.KEY_SPACE)` | is a key held, by its place on the keyboard (SDL's scancode; `KEY_A` + n for the letters) |
| `keys_pad`, `stick_threshold` | the pad the keyboard is added to (0; 255 for none), and how far the left stick is pushed to count as a direction |

The buttons are SDL's game controller buttons, so A is the lower one of the
four whatever the controller prints on it.  The left stick counts as the
direction pad as well.  The keyboard is added to pad 0: the arrow keys, Z or
the space bar for A, X for B, A and S for X and Y, enter for START, escape
for SELECT, Q and W for L and R.  Enter with Alt or Command is the key for
the whole screen and is not START, until Enter has been let go.  The
keyboard needs a window, which `txt` or `host_tiles` makes; controllers
work without one.

The module does not need `textio`.  `tests/hostsdk/pads.p8` with an
argument shows the pads live; one controller was tried with it.

## Sound (`host_audio`)

Sixteen voices that the program sets as it would set a sound chip's
registers, usually once a frame: a wave, a pitch, a volume.  A song or
effects player written for a SID or the like stays as it is and calls this
at the bottom.

```
void host_audio.init()
host_audio.voice(0, host_audio.PULSE, 440, 12)      ; voice, wave, hertz, volume 0-15
...
host_audio.voice(0, host_audio.PULSE, 440, 0)       ; volume 0: let go
```

| Routine | What |
|---|---|
| `init() -> bool` | opens the machine's sound; false when it has none (the other routines then do nothing that is heard) |
| `voice(v, wave, hz, volume)` | wave `PULSE`, `SAW`, `TRIANGLE` or `NOISE`; pitch in hertz; volume 0 to 15 |
| `voice_fine(v, wave, hz16, volume)` | the pitch in 16ths of a hertz (a `long`), for notes: the A above middle C is 7040 |
| `width(v, duty)` | a pulse's width: 128 is a square |
| `release(v, frames)` | how long the voice takes to fade when it is let go, in 60ths of a second (2 at the start) |
| `master(volume)` | the volume of everything, 0 to 15 |
| `silence()` | every voice let go |
| `stall(frames)` | how long the program may be away before the sound fades (6 at the start; 0: never) |
| `render(samples, count)` | samples made on the spot (signed words, `RATE` = 44100 a second) when `init()` was not called: for a test or a file |

A voice with volume 0 fades over its release time, as the wave and at the
pitch it had, whatever that call names.  A voice comes up and changes its
volume within two thousandths of a second.  So nothing clicks, also when
many voices stop in the same frame.  For `NOISE` the pitch is how many new
random levels there are a second: thousands hiss, hundreds rumble.  One
voice at full volume is a fifth of what the output holds; more than five
loud voices at once are clipped.

The samples are made on a thread of their own, so the sound goes on while
the program computes or waits.  That has another side: a program that is
held up for long leaves its voices as they were, and a note sounds on and
on.  So the sound fades out when the program has not come by for a tenth of
a second, and is back when the program is: it comes by whenever it waits
for a frame, a time or a key, or calls `host.refresh()`.  The change to the
whole screen and back, which holds a program up for a second on some
systems, fades the sound at once.  `host_audio.stall(frames)` sets the
time, and `stall(0)` turns this off for a program that plays a sound while
it computes.  That part is C: `host_audio.c` beside the
module, which the module names with `%link "host_audio.c"` and clang
compiles with the program.  Nothing needs to be installed or named for it.

`tests/hostsdk/sound.p8` with an argument plays a scale and a burst of
noise.

## Saved data (`host_save`)

As a console has it: numbered slots of bytes.

```
if host_save.read(0, &scores, sizeof(scores)) != sizeof(scores) ...    ; nothing saved yet
if not host_save.write(0, &scores, sizeof(scores)) ...                 ; could not be saved
```

| Routine | What |
|---|---|
| `read(slot, buffer, size) -> uword` | up to `size` bytes; how many there were, 0 for a slot that was never written |
| `write(slot, buffer, size) -> bool` | the slot's new contents |
| `erase(slot)` | as if never written |
| `program("name")` | the name of the program's directory, when it should not be the program file's |
| `directory("path")` | the slots go in this directory instead (`""`: the current one) |
| `where()` | the directory, to tell the user |

A slot is the file `slot<n>.sav` in the directory the system has for a
program's data and this user (`~/Library/Application Support/p8p8/<name>/`
on macOS; SDL's `SDL_GetPrefPath` says where), `<name>` being the program
file's name.  A slot is written whole to another file and then put in the
old one's place, so a program that is stopped while it saves leaves the old
data.

## Character sets and the font

A character is a byte, so the screen has a page of 256 glyphs:

- **CP437**, the PC's, at the start: the frame characters (179 to 218),
  shades and blocks (176 to 178, 219 to 223), and at 1 to 31 the faces,
  card suits, arrows and notes.
- **ISO 8859-15** (`txt.iso()`): the letters of western Europe, as the
  host's strings have them (`iso:"..."`).

Choosing a page draws the whole screen again with it.

The glyphs are in `targets/host/font8x8.txt`, one block for each, keyed by
its Unicode code point and not by a page's code:

```
U+2665  black heart suit
01101100
11111110
11111110
11111110
01111100
00111000
00010000
00000000
```

`tools/hostfont.py` (in p8p8's repository) makes `host_font.p8`, which the
library imports, from that file.  What the file does not have it makes
where no drawing is needed: the frame lines and corners, single and double,
the blocks and shades, a letter with an accent from the letter and the
accent.  A glyph in the file comes before one the tool would make.

```
tools/hostfont.py build   lib/targets/host/font8x8.txt -o lib/targets/host/host_font.p8
tools/hostfont.py missing lib/targets/host/font8x8.txt       what the pages still lack
tools/hostfont.py chart   lib/targets/host/font8x8.txt -o page.png [--page iso]
```

A code point without a glyph is a small frame on the screen.  34 are
missing now, the Greek letters and fractions of CP437 and a few signs of
ISO 8859-15 among them.

The glyphs in the file were drawn for it; none is copied from a machine's
ROM.

## Testing

`SDL_VIDEODRIVER=dummy ./program` runs a program with no window at all; the
picture is drawn all the same and `host.save_bmp` writes it.
`SDL_AUDIODRIVER=dummy` does the same for the sound.

### A run by a script

For tests that press buttons and look at the program's variables, as an
emulator's test harness does with a console's program: with
`P8P8_HOST_SCRIPT` in the environment naming a file, the program runs by
that file and not by the clock.  `host.wait_frame()` does not wait and
shows nothing, nor does `host.present()` (thousands of frames go by in a
second), the pads of
`host_input` are what the file says, and `sys.wait` counts frames.  After
every frame the bytes the file asks for are written, in decimal, as a line
of the file that `P8P8_HOST_LOG` names.

```
anchor 0000000100010940                 the address of host.frame (hex)
watch 00000001000080a0 00000001000080a1 bytes to log after every frame
3 pad 0 8                               from frame 3 on pad 0 holds RIGHT (bits in hex)
8 pad 0 0
14 poke 00000001000080a0 5              a byte of the program's memory (hex)
16 end                                  "crc <8 hex digits>" into the log, and the program ends
```

Frames count from 1, the first `wait_frame()`; a line's frame is the one
after which it happens, and the lines are in their order.  The addresses
are those of the program file's symbols, which `nm program` lists by the
variables' Prog8 names (`main.ship_x`, with an underscore in front on
macOS); `anchor` gives one of them so that the program knows where the
system has put it this time.  Variables of a block have symbols, a
subroutine's own do not.  The checksum is the CRC-32 of the picture's
pixels and then of the palette.

Build the program for such a run with `-O 0`: otherwise the optimiser may
keep a variable in a register where a `poke` does not reach it.
`P8P8_HOST_SAVE` names the directory `host_save` uses, so that a test has
slots of its own.  A run with the same script gives the same log.

On Windows a program file has no symbols; ask the linker for a map,
`-Xlink -Wl,-map:program.map`, and take the addresses from the third
column of its lines.

p8p8's `make hostsdk` does all of this with the programs of
`tests/hostsdk/` and compares the pictures and the log;
`tests\hostsdk-windows.cmd` is the same for Windows.
