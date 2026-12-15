# JiffyDOS and the zero page

JiffyDOS replaces the KERNAL ROM of a C64, a VIC-20 or a C128.  It has no
tape routines, and it keeps values of its own in zero page locations that
the stock KERNAL uses for the tape.  Some of those locations are in the
list that Prog8 gives a `%zeropage basicsafe` program for its variables,
because with the stock ROM nothing needs them once the program is back in
BASIC.

With JiffyDOS something does.  A `basicsafe` program with enough zero page
variables to reach these locations went back to a BASIC whose function
keys printed garbage (F1 a stray character where the directory should
be), or whose default drive was another.

A program built with p8p8 puts back what was in them.  One built with
upstream's compiler does not.

## The locations

| Machine | Location | What JiffyDOS keeps there |
|---|---|---|
| C64 | `$b0-$b1` | the address of the function keys' texts, set when the machine starts |
| C64 | `$be` | the default drive (set back to 8 when it is not 8 to 30) |
| C64 | `$bf` | a second device number that one command leaves for a later one |
| VIC-20 | `$b0-$b1` | the address of the function keys' texts |
| VIC-20 | `$be` | the default drive |
| VIC-20 | `$9b` | a switch: not 0, and the function keys type nothing |

They are the line `zp_restore` in the machine's
`targets/<machine>/target.properties`.  The `basicsafe` list itself is
upstream's, so a program has as much zero page as with upstream's
compiler, the three pairs for words and pointers on the C64 among it.

Nothing is needed on the C128: JiffyDOS there puts back what it uses of
the list (`$b0-$b1`, during a transfer), and its function keys are the
machine's own.

## What a program does

A `%zeropage basicsafe` program that got one of these locations for a
variable copies it away as its first step and copies it back as its last,
in the library's clean-up: at the end of `main.start`, at `sys.exit()`,
and when a program with overlays gives up.  That is 10 bytes of code and
one of memory for each location it got, and 4 bytes once; 44 for all four
of a C64.  A program that got none of them has none of this.

What this does not cover:

- **A program that does not reach its end.**  After RUN/STOP and RESTORE,
  or a crash, the locations hold the program's variables.  JiffyDOS's
  function keys are wrong then until the machine is reset.
- **While the program runs** the locations are the program's.  That
  matters to a program that lets the user type at BASIC's prompt or at
  JiffyDOS's commands in the middle of its run, and to one that relies on
  JiffyDOS's default drive.
- **A location a program names itself** (`&ubyte counter = $be`).  It
  should put back what was there.
- **`%zeropage kernalsafe` and `full`.**  Such a program ends with a reset,
  and JiffyDOS sets its values again when the machine starts.

`%zpreserved $b0,$b1` (and the same for `$be,$bf`) keeps a program out of
them altogether.

## What else JiffyDOS uses of the lists

`$9f` (the file number of its command channel) and `$a6` on both machines,
and `$9c` on the VIC-20 (its serial routines).  Each is written before it
is read inside one command, so a program's variable there does no harm
afterwards, and they are not put back.

## How this was found

By reading the ROMs: JiffyDOS 6.01 for the C64, the VIC-20 (NTSC and PAL)
and the C128, each against the stock KERNAL it replaces.  `tools/romzpdiff.py`
(in the compiler's repository) follows the code of the changed ROM and
lists, for the locations it is asked about, the instructions that are not
in the stock ROM; those were then read one by one.  Code that is reached
only through a table of JiffyDOS's commands can be missed by the tool
(`$bf` on the C64 was found by reading such a part), so a location that is
not in the table above was not found in use, which is less than shown to
be free.

Tried: that the locations hold after the program what they held before,
in VICE with the stock ROMs, for the C64 and the VIC-20 (`make zpkeep` in
the compiler's repository).  The C64's function keys with JiffyDOS, by the
report that started this, before the change; and after it, on a C64
Ultimate with JiffyDOS: F1 gives its text again after a `basicsafe`
program that uses much of the zero page has ended.  Not tried: the VIC-20
with JiffyDOS, and other versions of JiffyDOS than 6.01.
