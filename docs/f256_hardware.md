# A real Foenix F256: loading and running a program

How a program built with `p8c -target f256` gets into a real F256K or
F256K2 over its USB debug port, runs under the MicroKernel, and how what
it printed comes back to the computer it was built on.  `f256_sdk.md`
describes the library; this is about the machine on the desk.

It was done with an F256K2 (the "2x" core, a MicroKernel built from the
wildbitscomputing fork's source of December 2026).

## What is needed

- The machine's **debug port** (the USB socket for it) connected, and one
  of the two FoenixMgr tools:
  - `foenixmgr`, written in Go: `foenixmgr run-pgz prog.pgz`
  - the Python one, `fnxmgr.py`: `fnxmgr.py --run-pgz prog.pgz`

  Both read `foenixmgr.ini` from the current directory, from the directory
  `$FOENIXMGR` names, or from the home directory.
- In that file, for running programs:

      [DEFAULT]
      port=<the debug port's serial device>
      cpu=65c02
      flash_address=380000
      chunk_size=1024

  **`cpu=65c02` is what starts a program**, also on a machine with a
  65816: with it `run-pgz` leaves the word `CROSSDEV` and the start address
  at `$0080`, and after the reset that ends every upload the flash's
  `xdev` program finds them and jumps there, with the kernel running.
  With `cpu=65816` `run-pgz` sets a reset vector in RAM that the kernel
  never looks at: the upload succeeds and nothing starts.  (Flashing the
  firmware was found to need `cpu=65816`, so the line is changed back and
  forth.)  A wrong setting can also make the tool hang after its first
  message.
- `xdev.bin` in the flash (block 01 in the firmware's list), which the
  shipped firmware has.

## Building and running

    p8c -target f256 -o build/prog.pgz src/prog.p8
    foenixmgr run-pgz build/prog.pgz

The program starts within a few seconds, as from the SD card with
SuperBASIC's `/- prog`.  Nothing is written to the SD card.

Things to know:

- **Every access through the debug port resets the machine** when the
  tool is done, a memory dump too.  The processor is held while the
  memory is read, so a read sees the machine as it was; the reset comes
  after it, and RAM that the kernel and SuperBASIC do not use as they
  start (`$8000`-`$bfff` was not touched) is still there for the next
  read.
- **`stop` is best left alone.**  It keeps the processor stopped across
  several commands until `start`, and did so with the 2x core 02020105.
  With the core 02020113 (debug revision 5) the Go tool's `stop` did not
  return, and the debug port answered nothing until the machine was
  switched off and on.
- **After a reset the program starts again**, as long as `CROSSDEV` is at
  `$0080`.  A program that should run once clears `$0080`.
- When a program ends, the kernel starts the machine again and the screen
  is cleared: what it printed is gone at once.  End a program that prints
  results with a wait for a key, or use `p8f256run`.
- The debug port of the machine this was done with reads bytes at **odd
  addresses with bit 5 set** (`[` comes back as `{`, `$5A` as `$7A`), with
  both tools.  The memory is right (programs run from it); only a dump is
  not.  Compare dumps with that in mind.

## `p8f256run`: a program's output, back on the computer

`make install` puts `p8f256run` (`tools/f256hw.py`, Python) beside `p8c`.

    p8f256run [--seconds N] build/prog.pgz

It loads a changed copy of the program: where the program would end, it
copies the text screen into RAM and waits.  After N seconds (10) the tool
reads the copy back (which resets the machine) and prints the screen's
lines.  It waits three seconds after each read for the machine to start
again (`F256_PAUSE`, in seconds): with the core 02020113, reads that
followed each other at once left the machine in the kernel's monitor.
With that core the machine was also seen there after the last read of a
run with the pauses (`BRK @ 475d`, whatever the program was): the next
program loads all the same, and the reset button brings SuperBASIC's
prompt back.  The exit status is 124 when the program had
not ended by then.  So a test is

    p8c -target f256 -o build/t.pgz tests/t.p8 && p8f256run --seconds 20 build/t.pgz | diff - tests/t.expected

- It needs the label list `build/prog.vice-mon-list` beside the `.pgz`
  (p8c writes it there).
- The program must be below `$8000` and leave `$8000-$bfff` alone: the
  copies and the routine are there.
- `F256_MGR` is the command of the tool to use (`foenixmgr` by default,
  else `fnxmgr`); `FOENIXMGR` must name the directory of `foenixmgr.ini`
  unless that is in the home directory, since `p8f256run` does not run
  the tool in the current directory.
- It keeps two copies of the screen and takes each character from the one
  that has it at an even address, so the fault above does not show.
- A program that waits (a network test, a menu) does not end.  It can
  call the routine itself when it has its result: `goto $bf00` (an
  address the tool's copy of the program has code at; elsewhere it must
  not be called), and `p8f256run` sees the program as ended.
- Keys cannot be typed this way.  The Python tool has `--type TEXT` for
  the F256K2's keyboard; it was not tried here.

## A log without the screen

A program can leave what it wants read in RAM and it can be read with
`dump --address A --count N` (hex): addresses below
`$10000` are the RAM as the program sees it, as long as it did not change
the MMU.  Read in pieces of `$400`: one read of 4800 bytes timed out.
Put text at even addresses or expect bit 5.

## The network devices

The kernel's TCP and UDP calls are the serial port's (SLIP, or the
F256K's ESP8266): see `f256_sdk.md`.  The F256K2's WizFi360 and wired
module are not known to the kernel.
