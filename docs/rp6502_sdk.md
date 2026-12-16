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
| `rp6502_xram` | the extended memory, files straight into it, the devices' extended registers (section 4) |
| `rp6502_process` | the program's arguments, starting another ROM (section 5) |
| `rp6502_time` | the clock (section 5) |
| `rp6502.*` | the RIA's registers by name, the system's calls by number (`rp6502.api`), the machine's attributes (section 6) |
| `conv`, `strings`, `math`, `buffers`, `sorting` ... | the portable modules of the library |

**Text.**  `"\n"` is a line feed (10), which is what the console and text
files have on this machine (the target file's `newline = lf`; on the
Commodores it is 13).  A key that is read (`cbm.CHRIN`, `cbm.GETIN`,
`txt.waitkey`, `txt.input_chars`) gives 13 for Return, also for the end of
a line that is piped into the emulator.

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

## 7. The system's calls themselves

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

## 8. What there is not yet

In the order planned:

1. Video: the canvas and its modes (terminal, characters, tiles, bitmaps,
   sprites), palettes.
2. Input (keyboard, mouse, gamepads) and sound (the PSG, the OPL2, sampled
   sound).
3. Overlays, kept in the ROM file as named assets; a player for music and
   effects; tools that make the data.

Floats: not on this target for now.

Known: `conv.hex2uword()` does not take hex digits in lower case (`"ff"`)
on a 6502 machine with ISO text, this one among them: upstream's routine
reads them as PETSCII has them.  Write them in upper case until the
target has a routine of its own.

## 9. Tested

`make rp6502cmp` in the compiler's repository: the compiler's test programs
built for this target and run in `rp6502-emu --headless` (version 0.45)
print what they print on the host and end with the same exit code; the
files, the extended memory, the arguments, EXEC, the clock and the
attributes have programs of their own there (`tests/rp6502/`).

On the machine itself (an RP6502 with current firmware, 2026-12-15): a
program that prints a line and ends was loaded from the USB drive as p8c
wrote it; the line was right and the machine was back in its monitor.  The
rest (files, XRAM, arguments, the clock) is not tried there yet.
