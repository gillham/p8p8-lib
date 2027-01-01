# The library p8p8 builds programs with

This is what a Prog8 program is compiled against: the standard library
modules, and for each machine its description and the modules that are its
own.  It is to p8p8 (a Prog8 compiler written in Prog8) what the C library
is to a C compiler.

Find the p8p8 compiler here: https://github.com/gillham/p8p8

```
p8c -lib <this directory> -target plus4 program.p8
```

## Layout

```
prog8lib/                  Prog8's standard library, exactly as upstream has it
    conv.p8, strings.p8, math.p8, ...      modules every machine shares
    c64/, cx16/, pet32/, c128/, ...        the machines Prog8 itself supports
common/                    shared modules that are added, or changed from upstream's
targets/                   one directory for each machine or target
    c64/target.properties                  a machine of Prog8: its description,
    c128/syslib.p8                         and any of its modules that are changed
    plus4/target.properties                a machine added here: its description
    plus4/syslib.p8, textio.p8, ...        and its own modules
    vic20plus3/target.properties           a variant: "library = ../vic20"
    llvm64/, llvm32/, llvm16/              the LLVM targets (not in upstream Prog8)
    cpm/target.properties                  a Z80 machine ("cpu = z80"): CP/M
    trs80/target.properties, textio.p8     a Z80 machine: the TRS-80 Model I and III
    trs80m4/target.properties, textio.p8   a Z80 machine: the TRS-80 Model 4 in its own mode
    zxspectrum/target.properties, textio.p8, zx.p8   a Z80 machine: the ZX Spectrum
    zxspectrum128/                         the Spectrum 128: the zxspectrum target with overlays in the RAM banks, and zx128.p8
    z80/                                   the library of the Z80 machines (not a target)
    coco2/, coco3/                         6809 machines ("cpu = 6809"): the Color Computers
    coco2ram/                              the Color Computer 2 with 64 KB, the program with the ROMs switched out
    coco3ram/                              the Color Computer 3, the program with memory blocks of its own where BASIC is
    dragon32/, dragon64/                   6809 machines: the Dragons
    sim6809/target.properties, textio.p8   a 6809 machine: a bare 6809 in usim09batch
    m6809/                                 the library of the 6809 machines (not a target)
    dos/target.properties, textio.p8       an 8086 machine ("cpu = 8086"): MS-DOS, a .COM program
    dosexe/                                MS-DOS, an .EXE program: the dos target with code and data in segments of their own
    i8086/                                 the library of the 8086 machines (not a target)
    amiga500/, amiga1200/, qemu68k/        68000 machines of Prog8 ("cpu = 68000" or 68020): their description
    atarist/, macplus/, genesis/           68000 machines added here: description and modules
triples/                   platforms of the llvm32 target: one properties file each
docs/                      how to write a game with a machine's library: gametank_sdk.md, nes_sdk.md
VERSION                    which upstream commit prog8lib/ is
LICENSE
```

Nothing in `prog8lib/` is ever edited.  A new Prog8 release replaces that
directory and nothing else; everything that is not upstream's is in
`common/` and `targets/`, where it can be seen and compared.

## Guides

`docs/` has a reference for each of the two game consoles, written to be
read by a person or handed to a coding agent: the machine in one page, a
skeleton program, the rules that are easy to break, every routine of the
library, and what to look for when something goes wrong.

- [docs/gametank_sdk.md](docs/gametank_sdk.md): the GameTank
- [docs/nes_sdk.md](docs/nes_sdk.md): the NES (`nes` and `nesmmc1`)
- [docs/snes_sdk.md](docs/snes_sdk.md): the SNES (`snes`)
- [docs/genesis_sdk.md](docs/genesis_sdk.md): the Sega Genesis / Mega Drive (`genesis`)
- [docs/jiffydos.md](docs/jiffydos.md): the zero page locations that JiffyDOS keeps between its commands, and how a `%zeropage basicsafe` program for the C64 or the VIC-20 puts them back
- [docs/keyboard.md](docs/keyboard.md): the keyboard scanner: keys as events with the modifiers of the moment, which key apart from what it types, the keyboard's state (`keyboard`; the C64, the VIC-20, the C128, the Plus/4 and the Commander X16)
- [docs/reu.md](docs/reu.md): the RAM Expansion Unit of the C64 and the C128 (`reu`)
- [docs/xmem.md](docs/xmem.md): extended memory (the REU, the C128's second bank, the X16's banked RAM, the MEGA65's attic RAM, the Picocomputer's XRAM) by name, for a program and its libraries together (`xmem`), with a stream, a stack of rectangles and a cache of pages on top
- [docs/rp6502_sdk.md](docs/rp6502_sdk.md): the Picocomputer 6502 (`rp6502`): what the target has so far and what is to be added
- [docs/mega65_sdk.md](docs/mega65_sdk.md): the MEGA65 (`mega65`): what the target has, the machine by its registers, and what is to be added

## How a module is found

For `-target plus4`, an `%import textio` is looked for in this order:

1. the directories of `-srcdirs` (the program's own modules)
2. `targets/plus4/` (the machine's own modules)
3. `prog8lib/plus4/` (the machine's modules in Prog8, when it has any)
4. `common/` (shared modules added or changed here)
5. `prog8lib/` (the shared modules of Prog8)

So the first two layers lie over the standard library: a file in them is
used in place of the one of the same name further down, and whatever they
do not have comes from Prog8's library unchanged.

- A machine of Prog8 itself (`c64`, `cx16`) has its `target.properties` in
  `targets/`, and its modules are found in step 3.  A file in `targets/c128/`
  replaces Prog8's for that machine only.
- A variant of a machine (more memory, another load address) is a directory
  with only a `target.properties` that names the library it shares:
  `library = ../vic20`.
- Files that a machine's startup code includes (`.include "startup.asm"`) are
  found in its directory as well.

## The state of the targets

How far each one has been tried with p8p8.  "Builds" means that test programs
compile and assemble, with p8p8 and with the reference compiler's LLVM branch;
nothing more is claimed for those.

| Target | State |
|---|---|
| `c64`, `c128`, `cx16`, `pet32` | programs built by p8p8 are compared with the reference compiler's in emulators (C64, X16), and real programs have been run on all four |
| `plus4` | the Commodore Plus/4 (and a C16 or C116 with 64 KB): a real program (a game) built by p8p8 has been run on it, and the test programs leave the screen in VICE that they leave on the C64 (`make plus4cmp`).  A program runs with the ROMs there and so ends below `$8000`: one that reaches past it is refused.  `txt.color` and the others take the C64's sixteen colours, for each the TED's nearest (`plus4.color_table`; `txt.setclr2` takes the TED's own byte).  `sys.set_irq` gives a handler once a frame and `sys.set_rasterirq` one at its raster line, with the KERNAL's clock and keyboard going on when the handler hands on.  `plus4.banks(0)` reads the RAM below the ROMs (interrupts off, no KERNAL meanwhile).  The keyboard scanner is there (`keyboard`).  No floats and no `xmem` yet |
| `plus4ram` | the Plus/4 for a program that is too long for `plus4` (28 KB): it runs with the ROMs switched out and has the memory up to `$fd00`, about 59 KB.  The library is `plus4`'s, unchanged for the program: a call of the KERNAL goes through an entry in the RAM that selects the ROM for it (about 70 cycles more a call), and the interrupt comes to the KERNAL's handler and to the library's as on `plus4`.  Not there: `PRIMM`, a BRK into the monitor, an interrupt handler put in `CINV` without the library, and `plus4.banks(1)` from code above `$8000`.  A machine without 64 KB says so and returns to BASIC.  The test programs leave the screen that they leave on the C64 (`make plus4ramcmp`), with one that has the library above `$8000`; run in VICE only |
| `f256` | the Foenix F256K and F256K2 with a 65C02, under the TinyCore MicroKernel: a real program (a game) built by p8p8 has been run on it, and the test programs print in MAME's F256K what they print on the host (`make f256cmp`).  The kernel answers with events; the library takes them in one place (`f256.poll`), so keys, `diskio` (the SD card: files, lines, seek, the directory, directories), the clock and `sys.wait` work as on the other machines, and a program can have every event too.  See [docs/f256_sdk.md](docs/f256_sdk.md).  Bitmap graphics (`graphics`, `f256_video`), `xmem`, `farmem` and overlays are there; tile maps and sprites too (`f256_tiles`, `f256_sprites`); and sound (`f256_sound`); no floats or `keyboard` yet |
| `f256flat` | the F256K2 and the Jr2 (the Wildbits/K2 and Jr2), which have a 65816 and 2 MB, with flat memory: the RAM is at its 24-bit addresses and a long is such an address (`@(address)`, memory mapped variables, `peek` and `poke`), `farmem` and `xmem` (1936 KB) use the CPU's block moves and need no window.  The library is `f256`'s.  The program runs in the 65816's native mode: the kernel has no interrupt handler for it, so the library keeps the 65816's vectors in RAM and makes the kernel's calls in emulation mode.  Overlays are whole banks of code (1 to 7, 64 KB each) that are simply there: a call across banks is a long jump.  It takes a 2x core from 020200B1 on.  There is no emulator of it: its tests ran on an F256K2 (`make f256flathw`).  See [docs/f256_sdk.md](docs/f256_sdk.md), "Flat memory" |
| `vic20plus8`, `mega65`, `gametank` | a real program (a game) built by p8p8 has been run on each |
| `llvm64` | p8p8 itself is built for it; compared with the reference compiler on macOS, Linux and Windows |
| `llvm32`, `llvm16` | test programs compared with the reference compiler (WebAssembly, the llvm-mos simulator and the C64) |
| `virtual` | test programs compared in the reference compiler's virtual machine |
| `cpm` | a Z80 machine, for p8p8's Z80 code generator, which is a beginning: the test programs print in tnylpo what they print on the host and what prog8c-llvm's CP/M build prints.  Its modules are those of `targets/z80`, which the Z80 machines share, with a `textio` and a `diskio` (files through the BDOS) of its own |
| `trs80` | a Z80 machine: the test programs print on a Model I and on a Model III (TRSDOS 1.3 and LDOS) in trs80gp what they print on the host; not tried on a real machine.  Its own `textio` and `diskio` (the DOS's calls; the file routines are `targets/z80/shared_trsdos_diskio.p8`), the rest from `targets/z80` |
| `trs80m4` | a Z80 machine: the test programs print on a Model 4 (TRSDOS 6) in trs80gp what they print on the host; overlays in the two banks of a 128 KB machine (`%overlay 1`, `2`), each a file beside the program; not tried on a real machine |
| `zxspectrum` | a Z80 machine: the test programs print on a 48K Spectrum in MAME what they print on the host, loaded from their tape files; not tried on a real machine or in another emulator.  Its own `textio` (drawn into the picture's memory) and a `zx` module (both in `targets/z80`, as `shared_zx_textio.p8` and `shared_zx.p8`, for the two Spectrum targets); no files |
| `zxspectrum128` | the Spectrum 128, +2 and +3: `zxspectrum` with the program at $6000, overlays in the RAM banks (`%overlay 1` to `5`) that the tape file carries, and a `zx128` module that chooses a bank for data.  The test programs and programs with overlays run on MAME's +2; not tried on a real machine or in another emulator |
| `sim6809` | a 6809 machine, for p8p8's 6809 code generator, which is a beginning: the test programs without floats print in usim09batch what they print on the host |
| `coco2`, `coco3` | 6809 machines: the same programs print in XRoar's Color Computer 2 and 3 what they print on the host; not tried on a real machine.  `coco3` also writes to the 40 and 80 column screens, and its `highram` is the memory beyond the 64 KB (384 KB of 512 KB) |
| `coco2ram` | the same programs (also built with `-varshigh 0`), and the file test, in XRoar's Color Computer 2 with 64 KB; not tried on a real machine |
| `coco3ram` | the same programs on the 80 column screen, in XRoar's Color Computer 3 with 128 KB and 512 KB; not tried on a real machine |
| `dragon32`, `dragon64` | 6809 machines: the same programs print in XRoar's Dragon 32 and Dragon 64 what they print on the host; not tried on a real machine; no `diskio` |
| `dosexe` | the `dos` target as an `.EXE` file: the same tests |
| (both) | floats: the test programs with them print in DOSBox-X, as an 8086 with an 8087 and without one, what they print on the host to seven digits; the 8087's instructions were not run on a real 8087 |
| `dos` | an 8086 machine, for p8p8's 8086 code generator, which is a beginning: the test programs without floats print in DOSBox-X what they print on the host, and the screen's routines, the command line and `diskio` are checked there; also run under MS-DOS 6.22 in QEMU (the DOS tests, a float program, `sys.wait`); the keyboard was tried by hand in a game; not tried on a real machine |
| `appleii` | the Apple II (the II Plus with `-cpu 6502`, the IIe, IIc and IIgs): the test programs without floats print in bobbin's enhanced IIe what the reference compiler's build for the same target prints, and the text screen's routines are checked there; not tried on a real machine.  The program is a binary file for `$2000` with DOS 3.3's four bytes before it.  `diskio` is for DOS 3.3 (its file manager; B files with their length, T files as Applesoft's text, the catalog, delete, rename; no ProDOS), checked from a DOS 3.3 disk in bobbin (`make a2dos`).  40 columns; no floats, no graphics yet |
| `prodos` | the Apple II with ProDOS: the `appleii` target's machine and library, a system program (a SYS file for `$2000`, memory up to `$bf00`, ended with ProDOS's QUIT) and a `diskio` of its own on ProDOS's MLI (files with exact lengths and any type, `f_seek`, `f_tell`, directories and their list).  Checked under ProDOS 2.4.2 in bobbin: the file test (`make a2prodos`), and a program started by ProDOS as the disk's `.SYSTEM` file; not tried on a real machine |
| `vic20`, `vic20plus3`, `vic20plus24`, `cx16os`, `mc64`, `sim6502` | builds; not run |
| `atari` | the Atari 8-bit computers with 48 KB or more (the 800XL): the test programs without floats leave in atari800's 800XL the text screen that the reference compiler's build for the same target leaves, and the text screen's routines, the clock and the keys' routines are checked there; not tried on a real machine.  An `.xex` for `$2000` with its run address.  `diskio` goes through the OS's CIO calls, so it works with any DOS (files read and written, the directory, delete, rename; no position in a file), checked on atari800's H: device and from an Atari DOS 2.5 disk.  40 columns; no floats, no graphics yet |
| `slate` | Slate, an operating system for the Commander X16 with a 65816: programs of one bank, run under it in x16emu by p8p8's `make slatecmp`; p8p8's docs/SLATE.md |
| `rp6502`, `w65c816sxb` | builds, for a program with `%launcher none` (these have no BASIC launcher); not run |
| `nes` | the Nintendo Entertainment System, a cartridge without a mapper (32 KB of program, CHR RAM): **a beginning**, see p8p8's `docs/NES.md`.  Text through the PPU (`textio`: 28 by 26 characters inside the area that a television shows, the OSCII font), a draw queue for the background's tiles, the colours and the tiles' pictures (`nes.queue_tile` and the others, written in the vertical blank), the sprites, three routines for sound, the controllers, the clock.  The program is ROM and the machine has 2 KB of RAM.  The test programs that do not write to data in the ROM print in nes_py what they print on the host |
| `c64os` | **broken, being worked on**: does not build with either compiler, because its modules are older than the standard library they sit on |
| `nesmmc1` | the NES with a cartridge that has the MMC1 chip (256 KB of program in 16 banks, 8 KB of RAM with a battery, CHR RAM), with the `nes` target's library: the variables are in the cartridge's RAM, the main program is the last bank and blocks with `%overlay 1` to `15` are the others; see p8p8's `docs/NES.md`.  The test programs and five with overlays print in nes_py what they print on the host; one with overlays was also run in FCEUmm |
| `snes` | the Super Nintendo Entertainment System, a 32 KB cartridge without extra chips, 65816 code in native mode: **a beginning**, see p8p8's `docs/SNES.md`.  Text on the picture chip's layer 3 (`textio`: 28 by 26 characters in the OSCII font, eight colours, kept in RAM so it can be read back), two layers of tiles with a draw queue (`snes.queue_tiles` and the others), 128 sprites, the controllers (`snes.pad`, `snes.update_inputs`), the clock, sound (eight voices: `snes.tone`, `wave`, `noise`), the RAM beyond 8 KB as far memory (`farmem`), `%overlay 1` to `7` for code in the cartridge's other banks (256 KB).  The test programs print the same in MAME as on the host (p8p8's `make snescmp`) |
| upstream's `amiga500`, `amiga1200`, `qemu68k` | 68000 machines, built by p8p8's 68000 code generator: the test programs print in vamos (the Amigas) and in QEMU what the reference compiler's builds print there.  On `amiga500` floats are p8p8's routines without an FPU, where upstream's need a 68020 with one: the programs with floats print in vamos what they print on the host, to six digits |
| `genesis` | the Sega Genesis / Mega Drive, a cartridge without extra chips, 68000 code: **a beginning**, see p8p8's `docs/GENESIS.md`.  Variables are in the machine's RAM, those with values copied from the ROM at the start.  Text on the picture chip's layer A (`textio`: 40 by 28 characters in the OSCII font, four colours), two layers of tiles and 80 sprites written at any time (`genesis.cell`, `genesis.sprite` and the others), the controllers, the clock, sound (`genesis.tone`, `noise`, `fm_tone`), saved games (`genesissave`).  `link.ld` is the linker's script for the cartridge |
| `macplus` | the Macintosh Plus and later 68000 Macintoshes (System 4.1 or later): an application.  The block `macos` of `syslib` has the window that the text goes to (80 by 25 in Monaco 9, kept in memory too so that the window can be drawn again), the events (keys, moving the window, the menu bar with the desk accessories and Quit), the File Manager's calls, and the end: the window stays until a key or a click unless `macos.quit_at_end` is set.  A file `p8p8.out` beside the application gets a copy of the text.  16 KB of stack.  a5 is the system's: assembly must leave it alone, and the frame pointer is a6.  `diskio` is on the File Manager (data forks; names as the Macintosh has them, `:Folder:name`, with `..` for the folder above in `chdir`; error codes are the system's without their sign, 43 for a file that is not there).  No `coroutines` yet.  For programs that are written for other machines too: `math.rndseed_rom`, `rnd_rom`, `rndw_rom`, `randrange_rom` and `randrangew_rom` are the plain routines, and `txt.setclr`, `txt.getclr` and `txt.setcc` are there without colours, as on the PET.  The test programs print on a Macintosh Plus in MAME what they print on the host |
| `atarist` | the Atari ST (a 68000, TOS 1.04 or later, or EmuTOS): a GEMDOS program (`.tos`).  The start gives the memory that the program does not need back (it keeps 16 KB of stack).  `textio` is on the VT-52 console: 40 or 80 columns by 25 lines, colours as the mode has them (16, 4 or 2: `txt.color` makes of a colour from 0 to 15 what the mode has), inverse text, the cursor's place, line wrap.  `sys.wait` counts the 200 Hz clock.  The test programs without floats print in Hatari, under TOS 1.04 and under EmuTOS, what they print on the host, and the text screen is checked in the three resolutions; keys were not tried; not tried on a real machine.  `diskio` is on GEMDOS's file handles (files read and written, lines, seek and tell, whole files, directories and their lists, delete, rename; sizes and addresses are longs, so a file and a read can be longer than 64 KB), and `sys.argc()` and `sys.argv()` have the command line (the program's own name, argument 0, is empty: GEMDOS does not tell); both checked in Hatari under TOS 1.04 and EmuTOS, on its directory-as-hard-disk.  Floats are p8p8's routines for a machine without an FPU (see `common/floats_soft.p8` below): the programs with floats print what they print on the host, to six digits.  No GEM.  A word or a long at an odd address stops a 68000: a struct's fields are packed, so keeping them even is the program's business |

## What is here that is not upstream's

- `targets/host`: p8p8's own: the host as a machine for games.  `host` (a
  window with a picture of palette colours, a frame clock), a `textio` that
  draws a text screen into it with an 8x8 font of its own (`font8x8.txt`;
  `host_font.p8` is made from it by p8p8's `tools/hostfont.py`),
  `host_tiles` (two layers of tiles), `host_input` (controllers and keys
  as pads), `host_audio` (voices; its mixer is `host_audio.c`, compiled
  with the program) and `host_save` (slots of saved data).  SDL2 underneath.  `-target
  host`: its `target.properties` says `cpu = llvm64`, a program for the
  machine p8c runs on with this directory's modules first.
  See [docs/host_sdk.md](docs/host_sdk.md).
- `targets/llvm64`, `llvm32`, `llvm16`: the library of the LLVM targets.
- `sys.entropy()` in every `targets/*/syslib.p8`: a `uword` to seed the
  random generator with, another one at every call, mixed from what the
  machine has that changes (raster line, timers, clocks; the comment at
  each says what).  On `rp6502`, `w65c816sxb`, `qemu68k` and
  `virtual` there is nothing to take, and the numbers are the same at
  every start; on the Apple II they are until a key was read.  The two
  Amigas use upstream's `syslib.p8` and do not have it.
- `triples/`: the triple profiles of the LLVM branch of Prog8 for the 32-bit
  hosted platforms (WebAssembly with WASI, ARM Linux, RISC-V Linux), as they
  are there.  p8p8 reads them for `-target llvm32 -triple <name>`.
- `targets/appleii`, `atari`, `c64os`, `cx16os`, `f256`, `gametank`, `mega65`, `plus4`,
  `vic20...` and the others that Prog8 does not have: custom targets, which
  start from the standard library's modules for a similar machine.
- `targets/nes`: p8p8's own, for the Nintendo Entertainment System.  Its font
  (`oscii.bin`) is OSCII, the font of the editor
  [p8vi](https://github.com/retrodores/p8vi): the C64's lowercase character
  set with the ASCII characters that PETSCII lacks, as C64 OS has them (no
  licence restrictions, by its author's word).  `tools/nesfont.py` puts it
  into the order of the ISO character codes.
- `targets/snes`: p8p8's own, for the Super Nintendo Entertainment System, with
  the same font (a copy of `oscii.bin`).  `farmem.p8` is the C64 target's.
  `apu.bin` is the sound processor's driver and waves, written by
  `tools/snesapu.py`.
- `targets/c64`, `c128`, `cx16`, `pet32`: `target.properties` written for p8p8
  from the Prog8 compiler's sources (it has these machines built in).
- Changed copies of upstream files.  Each replaces the whole file, so when
  upstream changes the same file the copy has to be looked at again:

  | File | Why |
  |---|---|
  | `common/buffers.p8`, `common/wavfile.p8`, `common/shared_string_functions.p8`, `common/shared_sys_functions.p8`, `common/shared_cbm_textio_functions.p8` | changes for targets with wider pointers or another byte order, and fixes |
  | `targets/c128/syslib.p8` | the BASIC ROM banked out for programs above $3fff |
  | `targets/pet32/textio.p8`, `targets/pet32/syslib.p8`, `targets/c64/syslib.p8`, `targets/cx16/syslib.p8` | fixes, and the list of targets in `sys.target` |
  | `common/shared_m68k_prog8_math.asm` | the LLVM branch's: `sqrt()` of a uword compared with what was left in the upper half of d0, and so gave 255 for some values (seen on the Atari ST) |
  | `targets/qemu68k/syslib.p8` | the LLVM branch's: `sys.memcopy` copied a byte too few when source and target are aligned differently |
  | `common/m68k_softfloat.asm`, `common/floats_soft.p8` | p8p8's own: floats for a 68000 machine without an FPU.  The first is the arithmetic on IEEE singles that the code generator calls (checked bit for bit against Python's, `make stfloat`), the second is what `%import floats` reads on such a machine (`amiga500`, `atarist`, any 68000 target with `-floats soft`): upstream's `floats` with its functions written in Prog8 |
  | `targets/atarist/*` | p8p8's own target; the thin modules (`math`, `strings`, `conv` and the like) are qemu68k's, `prog8_math` has the Amiga 500's 32 bit multiply and divide without AmigaOS |
  | `targets/virtual/*`, `targets/amiga500/textio.p8`, `targets/amiga1200/textio.p8`, `targets/qemu68k/textio.p8` | additions for the LLVM branch |

- `common/shared_aligned_long_arena.p8`, `common/shared_hosted_compression.p8`:
  new shared modules.
- `targets/gametank/audio_fw.bin.rle`: the GameTank's audio firmware, from
  the GameTank SDK by Clyde Shaffer, included with his permission.  It is not
  under this repository's license; see `targets/gametank/NOTICE.md`.

## License

GPLv3 with Prog8's exception for the output of the compiler; see `LICENSE`.
One file is someone else's and has its own terms:
`targets/gametank/NOTICE.md`.
Prog8 and its library are by Irmen de Jong, <https://github.com/irmen/prog8>.
