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

p8p8's lists leave these locations out.  Upstream's lists have them.

## What is left out

| Machine | Location | What JiffyDOS keeps there |
|---|---|---|
| C64 | `$b0-$b1` | the address of the function keys' texts, set when the machine starts |
| C64 | `$be` | the default drive (set back to 8 when it is not 8 to 30) |
| C64 | `$bf` | a second device number that one command leaves for a later one |
| VIC-20 | `$b0-$b1` | the address of the function keys' texts |
| VIC-20 | `$be` | the default drive |
| VIC-20 | `$9b` | a switch: not 0, and the function keys type nothing |

On the C64 this is for `%zeropage basicsafe` and `floatsafe`, on the VIC-20
(all four memory sizes) for `basicsafe`.  The lists are in each machine's
`targets/<machine>/target.properties`, with upstream's list beside them.

| Machine | `basicsafe` locations | upstream's |
|---|---|---|
| C64 | 14 | 18 |
| VIC-20 | 10 | 14 |

Nothing changes on the C128: JiffyDOS there puts back what it uses of the
list (`$b0-$b1`, during a transfer), and its function keys are the
machine's own.

## A program that wants them

`%zeropage kernalsafe` and `full` still give these locations out.  A
program with one of those ends with a reset, and JiffyDOS sets its values
again when the machine starts.  While such a program runs, JiffyDOS's
function keys and its default drive are the program's to break: that
matters only to a program that lets the user type at JiffyDOS's commands.

A `basicsafe` program can still name a location itself
(`&ubyte counter = $be`).  It should then put back what was there before
it ends.

## What stays in the lists

JiffyDOS also uses `$9f` (the file number of its command channel) and
`$a6` on both machines, and `$9c` on the VIC-20 (its serial routines).
Each is written before it is read inside one command, so a program's
variable there does no harm afterwards.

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

Tried on a machine: the C64's function keys, by the report that started
this.  Not tried: the VIC-20, and other versions of JiffyDOS than 6.01.
