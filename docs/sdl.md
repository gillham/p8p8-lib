# A text screen in a window (`targets/sdl`)

`targets/sdl` is a `textio` for programs of the host (the `llvm64` target)
that draws into a window of its own instead of printing to the terminal:
a grid of character cells with sixteen colours and an 8x8 font, as a home
computer or a PC in text mode has it.  SDL2 makes the window.  A program
that keeps to `txt` needs no change:

```
p8c -target llvm64 -srcdirs <lib>/targets/sdl -Xlink -L/opt/homebrew/lib program.p8
```

`<lib>` is what `p8c -libpath` prints.  The `-Xlink -L...` names the
directory SDL2's library is in, where the linker does not look there by
itself (`sdl2-config --libs` prints it); the library's `%link "SDL2"` does
the rest.  SDL2 itself is not part of p8p8: install it as the system has it
(`brew install sdl2`, `apt install libsdl2-dev`).

This is a first version.  It was run on macOS (arm64) with SDL 2.32, with
and without a display; not on Linux, not on Windows.  There is no sound and
no joystick yet.

## The screen

80 columns and 25 rows at the start; `txt.screen(columns, rows)` makes
another (at most 80 by 50) and a new window with it.  The window shows
each pixel as a block of whole pixels: three by three for a screen of 40
columns, two wide and four high for 80 by 25, so that the letters keep the
shape they have on a PC.  `txt.title("...")` sets the window's title.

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
| `set_palette(index, $rrggbb)` | one of the sixteen colours |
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

## Character sets and the font

A character is a byte, so the screen has a page of 256 glyphs:

- **CP437**, the PC's, at the start: the frame characters (179 to 218),
  shades and blocks (176 to 178, 219 to 223), and at 1 to 31 the faces,
  card suits, arrows and notes.
- **ISO 8859-15** (`txt.iso()`): the letters of western Europe, as the
  host's strings have them (`iso:"..."`).

Choosing a page draws the whole screen again with it.

The glyphs are in `targets/sdl/font8x8.txt`, one block for each, keyed by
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

`tools/sdlfont.py` (in p8p8's repository) makes `sdl_font.p8`, which the
library imports, from that file.  What the file does not have it makes
where no drawing is needed: the frame lines and corners, single and double,
the blocks and shades, a letter with an accent from the letter and the
accent.  A glyph in the file comes before one the tool would make.

```
tools/sdlfont.py build   lib/targets/sdl/font8x8.txt -o lib/targets/sdl/sdl_font.p8
tools/sdlfont.py missing lib/targets/sdl/font8x8.txt       what the pages still lack
tools/sdlfont.py chart   lib/targets/sdl/font8x8.txt -o page.png [--page iso]
```

A code point without a glyph is a small frame on the screen.  34 are
missing now, the Greek letters and fractions of CP437 and a few signs of
ISO 8859-15 among them.

The glyphs in the file were drawn for it; none is copied from a machine's
ROM.

## Testing without a display

`SDL_VIDEODRIVER=dummy ./program` runs a program with no window at all; the
screen is drawn all the same and `txt.save_bmp` writes it.  p8p8's
`make sdltext` does that with `tests/sdl/screen.p8` and compares the
picture.
