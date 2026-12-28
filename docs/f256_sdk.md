# The Foenix F256

`-target f256` builds a program for the Foenix F256K and F256K2 (and the
Jr.) with a 65C02, under the TinyCore MicroKernel.  The program is a `.pgz`
file, loaded at `$0200`, with the memory up to `$c000`.

    p8c -target f256 hello.p8

writes `hello.pgz`.
Put it on the SD card and start it from SuperBASIC with `/- hello`; the
kernel's `pexec` loads it.  When the program ends, the machine starts
again as after a reset.

What is here was run in MAME's F256K (`make f256cmp`), with the kernel of
January 2025 and with one built from the source of August 2026.  The IEC
drives (`diskio.drivenumber` 1 and 2) were not tried at all.

The kernels of 2026 have a current directory and say which directory
entries are directories.  `f256.has_chdir()` is true with such a kernel;
what needs one says so below, and does nothing with an older kernel.

On a real machine: an F256K2 with a kernel built from the fork's source
of December 2026 ran the clock, the file and the directory tests, and
gave exact sizes.  The keys and the events were not tried there.

## Which machine

`f256.machine()` is `f256.MACHINE_JR`, `MACHINE_JR2` (the Jr.Jr.),
`MACHINE_K`, `MACHINE_K2` or `MACHINE_OTHER`, from the machine ID
register; `f256.machine_id()` is the register itself and `f256.is_2x()`
is true with a core that runs the CPU at twice the speed.
`f256.has_wifi()` (K2 and Jr.Jr.) and `f256.has_ethernet()` (K2) follow
from the machine, so a program can choose a network driver when it runs.
MAME's F256K reads `$12` (a K); an F256K2 with the 2x core reads `$91`
(a K2, twice the speed).

## Events

The MicroKernel does not answer a call with a result.  It answers with an
*event*, later: a key that was pressed is an event, and so is "the file
is open" and "here are the bytes you asked for".  A program takes events
from the kernel's queue with `NextEvent`, one at a time.

The library does that in one place, `f256.poll()`.  It takes one event
and files it:

| Event | Where it is afterwards |
|---|---|
| a key pressed | the key buffer (16 keys): `f256.key_get()`, `txt.waitkey()`, `cbm.GETIN()` |
| the joysticks | `f256.joy0`, `f256.joy1` (a bit is set while pressed) |
| the mouse | `f256.mouse_dx`, `mouse_dy`, `mouse_dz` (movement, added up: set them to 0 when read), `f256.mouse_buttons` |
| the answer to a file request | with the request (`diskio` does this) |
| anything else | nowhere, unless there is a handler |

Everything in the library that waits, waits by calling `poll()`:
`txt.waitkey`, `txt.input_chars`, every routine of `diskio`.  So a key
pressed while a file loads is in the buffer afterwards, and a program
written for another machine (print, wait for a key, load a file) runs as
it is.

A program that wants the events themselves sets a handler:

    f256.on_event = &handler        ; 0 again to take it away

    sub handler() {
        when f256.event.type {
            f256.event.key.RELEASED -> ...
            f256.event.timer.EXPIRED -> ...
        }
    }

It is called for every event, after the filing, with the event in
`f256.event` (`f256.event.type`, and the fields of its kind:
`f256.event.key.raw`, `f256.event.joystick.joy0`, `f256.event.timer.cookie`
and so on, as in the kernel's `api.asm`).  The handler must not start a
file request or wait for a key: it runs inside the wait of whoever called
`poll()`.

A network library sets `f256.on_net` in the same way: it is called for a
TCP or UDP event only, before `on_event`, while the packet is the current
event, which is when the kernel's `Net.Match` and `Recv` work.  The
socket library's F256 driver uses it, so a program keeps `on_event` for
itself.

A game calls `f256.poll_all()` once a frame and reads the variables.

`sys.wait()` and `sys.waitvsync()` do not take events (a program that
reads the queue itself may use them); the kernel keeps what arrives
meanwhile, until its queue is full.

A program can also leave the library out of it and call
`f256.event.NextEvent()` itself, as before.  Then the library's waiting
routines should not be used, since they take events too.

### Keys

`f256.key_get()` gives the next key, or 0; `f256.key_wait()` waits for
one.  Letters, digits and signs are ASCII.  The others are the kernel's
codes: Enter 13, Backspace 8, Tab 9, Escape 27, Delete 4, Home 1, End 5,
cursor up 16, down 14, left 2, right 6, the function keys from `$81`.

`cbm.GETIN()` and `cbm.CHRIN()` are there for programs that use the
Commodore names: the first never waits, the second waits for a key (it
does not edit a line).  `txt.input_chars()` reads a line, shows what is
typed and takes Backspace.

`poll()` follows the modifier keys too: `f256.mod_keys` has a bit for
each one that is down now (`f256.MOD_SHIFT`, `MOD_CTRL`, `MOD_ALT`,
`MOD_FOENIX` are the masks, each for the left and the right key).  And
after `key_get()` (or `txt.waitkey()`), `f256.key_raw` is the kernel's raw
code of the key it gave (the key itself: `b` for Shift+b) and
`f256.key_mods` the modifiers as they were when it was pressed.

**A key that stays down comes again.**  The kernel reports a key once
when it goes down; `poll()` gives it again after half a second and then
twenty times a second while it stays down, as SuperBASIC does at its
prompt, so a program that waits for keys has the repeat without doing
anything.  The function keys and the modifiers do not repeat, and only
the machine's own keyboard is repeated (another one repeats by itself).
`f256.key_repeat = false` turns it off, for a game that reads keys;
`f256.key_repeat_delay` (30) and `f256.key_repeat_rate` (3) are the two
times in frames.  The repeat comes from `poll()`: a program that does not
call it (or wait for a key) for a while gets no keys in that time.

The p8p8 keyboard scanner (`%import keyboard`) is not there for this
machine yet.

## The clock

The kernel counts the display's frames in a byte.  `f256.clock_update()`
adds what went by since it was last called to `f256.jiffies` (16 bits,
with `f256.jiffies_hi` above); `poll()`, `sys.wait()`, `cbm.RDTIM()` and
`cbm.RDTIM16()` call it.  A program that calls none of them for more than
four seconds loses count.

`sys.wait(n)` waits n frames, `sys.waitvsync()` for the next one.
`f256.Clock.GetTime()` reads the time of day into eight bytes of BCD
(`f256.args.buf`, `f256.args.buflen`).

`sys.entropy()` takes from the machine's random number register, the time
of day and the frames counted.  (MAME's F256K reads the register as 0;
the other two differ from run to run there.)

## Files

`%import diskio` has the routines of the other machines.
`diskio.drivenumber` is 0 for the SD card (the default), 1 and 2 for the
IEC drives #8 and #9.  A name may hold a path (`"dir/file"`).

- `load` and `save` keep the Commodore form, in which a file begins with
  the two bytes of its address.  `load_raw` and `save_raw` are the file
  as it is.
- One file can be open for reading (`f_open`, `f_read`, `f_readline`,
  `f_read_all`, `f_seek`, `f_close`), one for writing (`f_open_w`,
  `f_write`, `f_close_w`) and one directory listing (`lf_start_list`,
  `lf_next_entry`, `lf_end_list`), all at the same time.
- `f_readline` takes lines that end in LF, CR or CR LF.  `f_eof()` is
  true when the last `f_readline` found nothing more to read, as on the
  Picocomputer.
- `f_seek` is for the SD card.  Once the file's end was reached the kernel
  reads no more from that file, so `f_seek` opens it again then: the name
  that was given to `f_open` must still be where it was.
- Opening a file for appending is not in the kernel yet.
- `delete`, `rename` (the new name is a name, not a path), `mkdir`,
  `rmdir`, `exists`, `get_loadaddress`, `directory`, `diskname`,
  `list_filenames`.
- `chdir(path)` changes the current directory of the drive, in which
  names without a path are (`".."` is one up, `"/"` the top), and
  `curdir()` gives it as a path (at most 63 characters).  The SD card
  with a kernel of 2026; elsewhere `status_code()` is 74 after `chdir`
  and `curdir()` is empty.
- With a kernel of 2026 `list_filetype` is `"dir"` for a directory of the
  SD card and `"prg"` for a file; `lf_start_list_dirs` and
  `lf_start_list_files`, `directory_dirs` and `directory_files` take the
  one kind.  `diskio.has_types()` says whether that is so.  Where it is
  not (an older kernel, the IEC drives) `list_filetype` is always
  `"prg"`, the listings of files have everything and those of
  directories nothing.  `list_is_dir` is the same as a bool (the
  Picocomputer's name for it).  A pattern of `""` is none.
- `list_blocks` and `list_free` are in the device's blocks (256 bytes on
  the SD card).
- `list_size` is the entry's size in bytes.  A kernel from October 2026
  gives it for the SD card's files as it is (`list_size_exact` is true
  then); otherwise it is the blocks times 256.
- There is no status message from the device.  `status_code()` is the
  library's own account of the last operation, in the Commodore drives'
  numbers (0 ok, 62 not found, 20 read error, 25 write error, 74 no such
  drive), and `status()` the text for it.

## The kernel, directly

`f256.args` is the kernel's argument block in page zero, by the names of
`api.asm` (`f256.args.file.open.fname`, `f256.args.timer.units`, ...),
and the calls are subroutines: `f256.file.Open()`, `f256.directory.Read()`,
`f256.net.tcp.Send()`, `f256.Clock.SetTimer()`, `f256.display`'s calls,
`f256.RunNamed()`, `f256.Chdir()` (only where `f256.has_chdir()` is true:
an older kernel has no code there).  A call that can fail gives the carry
as a bool: true means it could not be started.

A request that an event answers is made like this (it is what `diskio`
does):

    f256.args.file.open.cookie = f256.request(0)    ; a new cookie; 0: no buffer for data
    f256.args.file.open.drive = 0
    ...
    failed, stream = f256.file.Open()
    if not failed and f256.wait_answer() == f256.event.file.OPENED ...

`f256.again(cookie, buffer)` is for the next request on a stream that was
opened with that cookie; `f256.req_count` has the bytes read or written.

## The screen

The text screen is 80 by 60 at the start and is cleared then (the
loader's text is still on it, and nothing says where its cursor was).
`f256.set_screen_mode()` chooses 80 or 40 columns and 60 or 30 lines;
`txt.width()` and `txt.height()` say which.

The start sets 80 by 60 (it clears the two doubling bits of VICKY's
`$d001` and leaves the register's other bits), and so does the end of a
program, before the machine starts again.  The register keeps its value
over a reset that is not the button's, and neither the kernel nor
SuperBASIC sets it: without this a program started after one that was in
40 columns would be in 40 columns too, and SuperBASIC would print for 80
columns on a screen of 40.  A program that wants 40 columns asks for
them after its start, also when the program that started it had them.
A reset over the debug port in the middle of a 40 column program leaves
SuperBASIC so; the next program's start puts it right.

A program's start loads the C64's sixteen colours into the text palette
(foreground and background), in the C64's order: 0 black, 1 white, 2 red,
3 cyan, 4 purple, 5 green, 6 blue, 7 yellow, 8 orange, 9 brown, 10 light
red, 11 dark grey, 12 grey, 13 light green, 14 light blue, 15 light grey.
So a colour number means the same however the program was started (from
SuperBASIC, over the debug port, after a reset), and the same as on the
other machines.  The text is light blue on blue at the start
(`f256.screen_color` is `$e6`: the foreground in the high half).
Strings are in the ISO encoding.

## Memory beyond 64 KB

Every F256 has 512 KB of RAM, of which a program sees 48 KB.  `%import
xmem` gives out the rest (448 KB; 1936 KB on a machine with 2 MB and a
core that reaches it through the MMU) by name, as on the other machines; see
[xmem.md](xmem.md), "The Foenix F256".  A program that uses it ends below
`$a000`.

`%import farmem` copies and fills anywhere in the RAM with the DMA
controller:

    farmem.copy(source, target, count)      ; long, long, uword: the blocks may overlap
    farmem.fill(target, count, value)       ; long, uword, ubyte

An address is the address in the RAM (`$010000` is the first byte beyond
the program's 64 KB), which is what `xmem` gives; the program's own memory
is at its own addresses, below `$c000`.  The controller works in the
vertical blank and stops the CPU meanwhile, so a copy waits up to a
frame: one large copy is fast, many small ones are not (`xmem.stash` and
`fetch` do not use it).

A machine with 2 MB moves two bytes at a time, and its controller gets a
copy wrong when one address is even and the other odd (seen on an F256K2
with the 2x core; MAME's F256K does not show it).  `farmem.copy` has the
CPU do such a copy on every machine, through the slot at `$a000`: some
40 ms a kilobyte.  So a program that uses `farmem` ends below `$a000`
too, and where speed matters the two addresses are both even or both odd.

Both were run in MAME's F256K and on an F256K2, there also above 512 KB
(2x core 02020113; with 02020105 the MMU did not reach that memory and
`xmem` kept to 448 KB).

## Graphics

`%import graphics` is the library's graphics module, as on the other
machines, on a picture of 320 by 240 pixels in 256 colours:

    graphics.enable_bitmap_mode()
    graphics.clear_screen(1, 6)             ; draw in white on blue
    graphics.line(0, 0, 319, 239)
    graphics.colors(2, 6)                   ; the stroke's colour from here on
    graphics.disc(160, 120, 40)
    graphics.disable_bitmap_mode()

`plot`, `pget`, `horizontal_line`, `vertical_line`, `line`, `rect`,
`fillrect`, `circle` and `disc` are there; what is outside of the picture
is not drawn.  A colour is a number of palette 0, which
`enable_bitmap_mode()` fills: 0 to 15 are the C64's sixteen as the text
screen has them, 16 to 231 six steps each of red, green and blue
(`16 + 36 * r + 6 * g + b`), 232 to 255 greys.  The text screen is shown
over the picture with its background see-through, so `txt.print` still
writes.

The picture's 76,800 bytes are in the RAM beyond the program's 64 KB, in a
region that `xmem` gives out (`graphics.pixels` is its address).  On
`f256` a pixel is written through `xmem`'s window, so the program ends
below `$a000`; on `f256flat` it is written where it is.

`%import f256_video` is the video chip (VICKY) beyond the text screen,
which `graphics` uses and a program can use by itself:

    f256_video.show(f256_video.TEXT | f256_video.OVERLAY | f256_video.GRAPHICS | f256_video.BITMAPS)
    f256_video.layers(f256_video.TILEMAP0, f256_video.TILEMAP1, f256_video.BITMAP0)    ; front, middle, back
    f256_video.bitmap(0, address, 0)        ; bitmap 0: its pixels (a long) and its palette
    f256_video.color(0, 17, 255, 128, 0)    ; palette 0's colour 17: red, green, blue
    f256_video.colors(0, 0, &table, 16)     ; or many, four bytes each as the machine has them
    f256_video.default_colors(1)
    f256_video.background(0, 0, 64)
    f256_video.border(255, 255, 255, 8, 8)

Colour 0 of a layer is see-through.  Run in MAME's F256K (`f256`) and on
an F256K2 (`f256flat`): `tests/f256/gfx.p8` prints the same sums of the
picture's rows on both.

### Tile maps

`%import f256_tiles`: 8 tile sets and 3 tile maps.  A tile set is the
pixels of up to 256 tiles of 8 by 8 or 16 by 16, a byte a pixel, one tile
after the other (or a square picture of 16 by 16 tiles); a tile map is
cells of two bytes, the tile's number and what it is drawn with.  40 by
30 cells of 8 by 8 fill the screen, or 20 by 15 of 16 by 16; a map may be
larger (up to 255 by 255) and is scrolled by pixels.  The chip does not
start again at the map's top or left edge: a map has to cover the screen
and as far as it is scrolled, or the rows beyond it show whatever is in
the RAM after the map (seen on an F256K2).  `tests/f256hw/demo.p8` in
p8p8 is a scrolling map with sprites and a tone, to look at on a machine.

    long pixels = xmem.reserve("tiles", 64 * 16)        ; 16 tiles of 8 by 8
    f256_tiles.tile(pixels, 3, &picture, true)          ; tile 3's 64 bytes from the program
    f256_tiles.set(0, pixels, false)                    ; tile set 0
    long cells = xmem.reserve("map", 64 * 32 * 2)
    ubyte with = f256_tiles.attributes(0, 0)            ; tile set 0, palette 0
    f256_tiles.map(0, cells, 64, 32, true)              ; tile map 0: 64 by 32 cells of 8 by 8
    f256_tiles.clear(0, 0, with)
    f256_tiles.cell(0, 10, 5, 3, with)
    f256_tiles.row(0, 0, 29, &numbers, 40, with)        ; 40 tile numbers from the program
    f256_tiles.scroll(0, 4, 0)
    f256_video.layers(f256_video.TILEMAP0, f256_video.TILEMAP1, f256_video.BITMAP0)
    f256_video.enable(f256_video.GRAPHICS | f256_video.TILES)

`cell_get` reads a cell back, `map_off` takes a map away.

### Sprites

`%import f256_sprites`: 64 sprites, each a square of 8, 16, 24 or 32
pixels, a byte a pixel.  Several may show the same pixels.

    long shape = xmem.reserve("ship", 256)
    f256_sprites.pixels(shape, &picture, 256)           ; from the program's memory
    f256_sprites.define(0, shape, f256_sprites.SIZE16, 0, 0)    ; layer 0 (in front), palette 0
    f256_sprites.move(0, 100, 80)                       ; its top left corner; may be off the screen
    f256_sprites.show(0)
    f256_video.enable(f256_video.GRAPHICS | f256_video.SPRITES)

With a 2x core there are 64 more, sprites 64 to 127 (`f256_sprites.count()`
says how many the machine has; one that it does not have is not written).
`picture` gives a sprite other pixels (the next picture of a movement),
`hide` and `hide_all` take sprites away.  The chip's registers cannot be
read, so the module keeps what it wrote.

Pixels and cells are given by their address in the RAM, a long: memory
that `xmem` gives out, or on `f256flat` data in a bank of the program.
`tests/f256/tiles.p8` puts a map and three sprites on the screen and
prints what is in the RAM; the picture in MAME's F256K was looked at (the
sprite that is half off the left edge is not drawn there), the one on a
real machine not yet.

### A program's pictures in its overlays

Tile sets, sprites and maps are usually files.  A file included with
`%asmbinary` in a block that has `%overlay n` is in that overlay's memory
with the block's code, loaded with the program, and
`xdev.overlay_address()` gives the address it has in the RAM, which is
what the video chip takes: nothing is copied.

    assets {
        %overlay 2

        ; (a subroutine that is never called: its place is the file's)
        sub data() {
            return
            tiles:
                %asmbinary "tiles.bin"
            tiles_end:
        }

        sub tiles() -> uword {
            return &assets.data.tiles
        }
    }

    ...
    f256_tiles.set(0, xdev.overlay_address(2, assets.tiles()), false)

(`%import xmem_device` for `xdev`.)  On `f256flat` overlay n is bank n, up
to 64 KB of code and files; on `f256` it is a block of 8 KB, so a file
there is small, and larger ones are loaded into memory that `xmem` gives
out.  `farmem`, `xmem` and `f256_pixels` take the same address.
`tests/f256/bankdata.p8` reads a file's bytes back that way, in MAME's
F256K and on an F256K2.

## Sound

`%import f256_sound`.  Every F256 has two PSGs (three square waves and a
noise each), two SIDs and, but for the first Jr., an OPL3:

    f256_sound.psg_frequency(f256_sound.PSG_BOTH, 0, 440)   ; voice 0 of both PSGs: an A
    f256_sound.psg_volume(f256_sound.PSG_BOTH, 0, 12)       ; 0 (silent) to 15
    f256_sound.psg_noise(f256_sound.PSG_BOTH, f256_sound.NOISE_WHITE | f256_sound.NOISE_HIGH)
    f256_sound.psg_volume(f256_sound.PSG_BOTH, 3, 8)        ; voice 3 is the noise
    f256_sound.psg_quiet(f256_sound.PSG_BOTH)
    f256_sound.sid(f256_sound.SID_LEFT, 24, 15)             ; a SID's register, as a C64's
    f256_sound.opl(0, $20, $01)                             ; the OPL3: its bank, register, value

`PSG_LEFT` and `PSG_RIGHT` are one PSG each; `psg_tone` takes the chip's
own number (the pitch is 111860 Hz divided by it).  `make f256sound`
records what MAME's F256K plays for `tests/f256/sound.p8` and says what
is heard: the three pitches, the noise and the silence between.  The SIDs
and the OPL3 were heard on an F256K2 (`tests/f256hw/edges.p8` in p8p8: a
sawtooth from each SID, the two-operator test tone of an AdLib card from
the OPL3).  Both SIDs came out of both sides there, whatever their names
say.

An F256K2 or a Jr2 (`f256_sound.has_pcm()`) also plays sampled sound
through its codec, the VS1053b: 8-bit unsigned samples, mono, at a rate
the program chooses, put into a FIFO of 2048 bytes as it has room.  The
codec takes them at its own rate, which paces the sound:

    f256_sound.pcm_start(16000)
    repeat {
        if f256_sound.pcm_room() >= 200         ; bytes the FIFO takes now
            f256_sound.pcm_put(&samples, 200)
        ...
    }
    f256_sound.pcm_stop()

On an F256K2, 40000 samples at 8000 a second went through in 4.25 seconds
(the FIFO and the chip hold three quarters of a second);
`tests/f256hw/pcm.p8` is that test.  Nobody has listened to it yet.

## Flat memory (`-target f256flat`)

An F256K2 or a Jr2 (the Wildbits/K2 and Jr2) has a 65816, and its 2x core
has the RAM at 24-bit addresses too: `$00:0000` to `$1f:ffff`.  The target
`f256flat` is `f256` with that switched on (SRAM_EN, bit 3 of the MMU's
control register at `$00`, which the program's start sets) and 65816 code.
The program is the same `.pgz` at `$0200` with the memory up to `$c000`,
and the library is the same.  What it adds:

- **A long is an address** anywhere in the 2 MB (p8p8's far memory):

      &ubyte[256] table = $1e8000         ; a memory mapped array beyond 64 KB
      @($012345) = 17                     ; so are @(), peek and poke
      long at = xmem.reserve("map", 70000)
      value = @(at + n)

  An address that is a constant is one instruction with a long address;
  one that the program works out goes through a pointer of three bytes.
  The program's own memory is bank 0 (`&name` as a long is its address).
- **`farmem`** copies and fills with the 65816's block moves, at any
  addresses, even or odd, without the DMA controller and without waiting
  for the vertical blank.
- **`xmem`** has the same 1936 KB (from `$010000` to before `$1f4000`),
  copied with block moves.  There is no window: a program may be as long
  as the memory below `$c000`, and `xmem.map()` gives 0 (`xmem.MAPPED` is
  false); the memory is read and written where it is, by its address.  A
  region that an `f256` program without overlays keeps is found here, and
  the other way round.

- **Native mode.**  The program runs in the 65816's native mode from
  start to end, with 8-bit registers as the library's code expects and
  the compiler's 16-bit code for words (see below for what that takes on
  this machine).

- **Overlays are banks of code.**  `%overlay n` (n from 1 to 7) puts a
  block's code into bank n of the RAM: up to 64 KB each, 448 KB in all,
  as segments of the program's `.pgz`.  Every bank is there all the time:
  a call into another bank is a long jump and nothing is switched, so it
  costs about thirty cycles and eleven bytes, and a call inside a bank is a
  plain `jsr`.  Variables, strings and arrays stay in the main program
  (bank 0 is the data bank), and so does the library.  Assembly of the
  program's own in an overlay block may `jsr` anything by name: p8c makes
  it a long call where the name is in another bank.  `xmem`'s area begins
  after the highest overlay's bank.  See the compiler's
  `docs/OVERLAYS.md`.

- **Faster memory and text.**  `sys.memcopy`, `sys.memset` and the
  screen's scrolling use the 65816's block move, and `txt.print` writes a
  run of characters straight into the screen's two matrices, which are
  both at long addresses (`$f04000`, `$f06000`) while the I/O is moved up
  for the moment (bit 4 of `$01`).  Measured on an F256K2 against `f256`,
  in frames: 200 copies of 8000 bytes 54 for 127, 400 fills 107 for 168,
  500 strings of 75 characters 10 for 29, 300 scrolled lines 97 for 128.
  A single `txt.chrout` and `txt.clear_screen` are as fast as they were.

What it does not have:

- `xdev.window()`, `xdev.block_of()` and the other names of the `f256`
  target's window.
- **NMI and BRK** while the program runs: the kernel's monitor is not
  reached from native mode.

### Native mode on a kernel that has none

The MicroKernel is 65C02 code.  Its handler for an interrupt in the
65816's native mode is a bare `rti`, which acknowledges nothing: a program
in native mode with interrupts on stops for good (seen on an F256K2).  So
the library does this, at the program's start
(`p8_sys_startup.native_install`):

- The kernel is taken out of bank 0 while the program's own code runs: the
  MMU's entry for `$e000` gets RAM (block 7), which with flat memory on is
  the RAM at that address.  The last 256 bytes of that block, which the
  kernel's FAT32 code does not use, are then `$ff00`-`$ffff`.
- The 65816's vectors are written there.  An interrupt comes to the
  library, which puts the kernel back, enters the kernel's own handler in
  a way that returns, and takes the kernel away again.
- Where the kernel's calls are (`$ff00` and up, four bytes each) there is
  a `jsr` each to one routine, which puts the kernel back, makes the call
  in emulation mode (the kernel lets interrupts in while it waits) and
  returns in the mode it was called in.  So `jsr kernel.NextEvent` and the
  like work as written, in the library and in a program's own assembly.
- A program's end, `sys.exit` and a reset put the kernel back first.

What a program must not do: move the stack out of page 1, change the
direct page register, or read the kernel's memory at `$e000`-`$ffff` (it
is not there; `f256.has_chdir()` knows).  The kernel's own handler and its
calls switch flat memory off for themselves and back on (they save and
restore `$00`).

This counts on things the kernel does not promise: that block 7's last 256
bytes are free, and how its handler tells a BRK from an interrupt.  It was
run on the kernel of December 2026 (the fork's head).

What it costs and gives, measured on an F256K2 against the same program in
emulation mode: a loop of word arithmetic 36 frames for 41; a sieve, which
goes between words and bytes all the time, 134 for 105 (the 16-bit code
changes the register's width at each turn); 30000 calls of the kernel 60
for 42.  A program for which that is a loss can have a target file of its
own with `native65816 = never` and `p8_f256_native = 0`.

A `.pgz` may have segments beyond 64 KB, which are loaded to their
addresses in the RAM.  The kernel's `pexec` does that up to `$07ffff`
only: a segment above 512 KB was not loaded on an F256K2 (its loader has
block numbers of 8 bits), while FoenixMgr's `run-pgz` over the debug port
loaded it.  p8c writes no such segments for this target.

It takes a 2x core from 020200B1 on (August 2026).  MAME's F256K has a
65C02, so there is no emulator of this target: `make f256flathw` runs its
tests on a machine over the debug port (`tests/f256flat` and the far
memory tests; run on an F256K2 with the core 02020113).

## Overlays

`%overlay n` (p8p8's own, see the compiler's `docs/OVERLAYS.md`) puts a
block's code into RAM block 7+n, which runs at `$a000`-`$bfff`: 8 KB
each, overlays 1 to 56.  The overlays are segments of the program's own
`.pgz`, so there is still one file and nothing else to load.  A program
with overlays ends below `$a000`; `xmem` begins after the highest
overlay's block.

With `-target f256flat` an overlay is a bank of 64 KB (the compiler's
`docs/OVERLAYS.md`).
One thing seen on an F256K2 (core 02020113): code that runs in a bank
other than 0 and reads the Ethernet chip's data register (`$d8c8`, which
hands out the next byte of a buffer at every read) with the address in
the instruction (`lda $d8c8`, or the long form) gets the byte before, so
the first one comes twice.  The same instruction in bank 0 reads it
right, and so does a read through a pointer in the zero page from bank 1
(`lda (pointer)`).  What the two that work have in common is that the
bus cycle before the read is in bank 0; with the address in the
instruction it is in the code's bank.  So it looks like the machine's
timing when the bank changes on the very cycle of the read, and nothing
in the code.  Writes, and registers that hold a value, were right from
any bank; no other register that moves on at a read was found to try
(the random number generator gave the same numbers from both banks).
`tests/f256hw/bankread.p8` in p8p8 shows it.  A loop that reads a
register of that kind belongs in a block without `%overlay`, or reads it
through a pointer; the library's own code is all in bank 0.

## Not there yet

Floats, the keyboard scanner (`keyboard`), far variables on a 65C02 (the target `f256flat` has them), the network in this library (the
kernel's calls and the `on_net` hook are there; sockets are the socket library's F256 driver), a 65816 in native
mode, and a program in flash or on a cartridge.

The kernel's network is the serial port's (SLIP, or the F256K's ESP8266
with the WiFi switch).  The F256K2's modules are not the kernel's: a
driver talks to them itself.  The WizFi360's two registers have names
here, `f256.WIFI_CTRL` (`WIFI_RX_EMPTY`, `WIFI_TX_EMPTY`) and
`f256.WIFI_DATA`, as a program for it uses them; they were not tried.

## Testing

`make f256cmp` builds the test programs for the host and for the F256,
runs the second in MAME's F256K and compares what they print; the tests
in `tests/f256` try the keys, the clock, events and the files on the SD
card; `F256_KERNEL=2026 make f256cmp` adds `tests/f256new` (the current
directory, the kinds of entries) for a ROM set with such a kernel.  The machine is not in the MAME that is distributed:
`tests/f256run.sh` says what the environment has to name.  MAME cannot
type on this machine, so the runner presses the keys of the matrix.
