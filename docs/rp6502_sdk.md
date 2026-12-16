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
| `txt` | printing to the console and reading keys from it (`print`, `print_uw` ..., `chrout`, `nl`, `input_chars`, `waitkey`).  A newline is `\n` |
| `sys.wait(n)`, `sys.waitvsync()` | n frames, one frame: by the RIA's counter of frames, 60 a second |
| `sys.exit(n)` | ends the program with that exit code |
| `rp6502.*` | the RIA's registers by name (`ria_tx`, `ria_vsync`, `ria_xstack`, `ria_op` ...) and the 6502's vectors |
| `conv`, `strings`, `math`, `buffers`, `sorting` ... | the portable modules of the library |

## 3. What there is not yet

In the order planned:

1. The system's calls (the C SDK's `rp6502.h`): files and directories (as
   `diskio`), the clock, the arguments of a program, `exec`, the machine's
   attributes, the random numbers; the extended memory (XRAM) through its
   portals, and as p8p8's far memory (`@($10200)`); files inside the ROM
   (named assets).
2. Video: the canvas and its modes (terminal, characters, tiles, bitmaps,
   sprites), palettes.
3. Input (keyboard, mouse, gamepads) and sound (the PSG, the OPL2, sampled
   sound).
4. Overlays, kept in the ROM file as named assets; a player for music and
   effects; tools that make the data.

Floats: not on this target for now.

Known: `conv.hex2uword()` does not take hex digits in lower case (`"ff"`)
on a 6502 machine with ISO text, this one among them: upstream's routine
reads them as PETSCII has them.  Write them in upper case until the
target has a routine of its own.

## 4. Tested

`make rp6502cmp` in the compiler's repository: the compiler's test programs
built for this target and run in `rp6502-emu --headless` (version 0.45)
print what they print on the host and end with the same exit code.  Not
tried on the machine itself yet.
