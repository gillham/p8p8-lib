# The keyboard scanner (`keyboard`)

For the C64 and the VIC-20 (`-target c64`, `vic20` and its three expanded
kinds); `%import keyboard` works for every target, and says so where there
is no scanner yet (see "Other machines").

The KERNAL gives a program one key at a time, with the modifiers read when
the key is taken and not when it was pressed, the two shift keys as one,
and for many keys a code that says nothing of the key (C= with a letter is
a graphics character, CTRL with S is Home).  The scanner reads the
keyboard itself:

```prog8
%import keyboard

main {
    sub start() {
        keyboard.on()
        repeat {
            ubyte typed, key, mods = keyboard.get()
            if key == 0
                continue                            ; no key waiting
            if key == 's' and mods & keyboard.CONTROL != 0
                save()                              ; CTRL-S
            else if key == $11 and mods & keyboard.SHIFT_RIGHT != 0
                up()                                ; the cursor key, the other way
            else if typed != 0
                insert(typed)
            if key == 3
                break                               ; STOP
        }
        keyboard.off()
    }
}
```

## An event

`keyboard.get()` returns three values for the next key that went down:

| | |
|---|---|
| `typed` | what the key types with its modifiers, as the KERNAL has it: `$0d` Return, `$1d` cursor right, `$85` F1, a shifted letter with shift.  0 when it types nothing (CTRL with a cursor key) |
| `key` | which key it is, without modifiers: C= with X is `'x'`, CTRL with S is `'s'`, a cursor key is its own code (`$11` the up/down key, `$1d` the left/right key, whatever is held).  0: no key was waiting |
| `mods` | who was held **when the key went down**: `keyboard.SHIFT_LEFT` (1), `COMMODORE` (2), `CONTROL` (4), `SHIFT_RIGHT` (8); `keyboard.SHIFT` is the two shifts together.  These are C64 OS's bits |

`keyboard.position` is then the key's place in the matrix (row * 8 + bit,
the KERNAL's own number for the key).

| | |
|---|---|
| `keyboard.on()` | the scanner reads the keyboard from now on, sixty times a second, and the KERNAL does not: its buffer gets no keys (`GETIN` and `CHRIN` from the keyboard give nothing while it is on) |
| `keyboard.off()` | the KERNAL's keyboard again.  Call it before the program ends |
| `keyboard.get() -> ubyte, ubyte, ubyte` | the next event; 0, 0, 0 when none is waiting |
| `keyboard.wait() -> ubyte, ubyte, ubyte` | the same, waiting for one |
| `keyboard.waiting() -> bool`, `keyboard.flush()` | |

Up to 15 events wait in the queue; more are lost, and `keyboard.lost`
counts them.

## The keyboard's state

| | |
|---|---|
| `keyboard.mods() -> ubyte` | the modifiers that are held now |
| `keyboard.down(place) -> bool` | is the key at this place of the matrix down?  `kdev.SPACE`, `kdev.F1`, `kdev.CURSOR_DOWN`, `kdev.STOP` and the others are the machine's places (the same names on the C64 and the VIC-20, other numbers) |
| `keyboard.matrix() -> ^^ubyte` | the whole keyboard: `kdev.ROWS` bytes (8), a bit set for each key that is down |
| `keyboard.ghosted` | the last scan was left out (see below) |

Several keys at once are fine: every key that goes down is an event, and
`down()` tells of each.

## Repeat

The key pressed last repeats while it is held: after `keyboard.repeat_delay`
scans (24: 0.4 s) and then every `keyboard.repeat_rate` (3).  Which keys do
is `keyboard.repeat_keys`: `REPEAT_SOME` (space, DEL and the cursor keys, as
the KERNAL has it, and the default), `REPEAT_ALL`, `REPEAT_NONE`.  A repeat
is an event like the first, with the modifiers of that moment.

## What it leaves out

- **Ghosts.**  Three keys at the corners of a rectangle of the matrix make
  the fourth look pressed, and no scanner can tell.  A scan with such a
  rectangle in it counts for nothing: no event, no change of state, and
  `keyboard.ghosted` is true until a scan is clear again.
- **The joystick in port 1** of the C64, which is on the same lines: a
  scan during which it is moved counts for nothing.  On the VIC-20 the
  same goes for the joystick pushed right while a key of its line is down.
- **STOP with RESTORE** is the machine's own and stays.  STOP alone is a
  key like the others (`key` 3).
- Shift with C= does not change the character set while the scanner is on.

## A program with an interrupt routine of its own

`on()` puts a routine of the scanner's own at the KERNAL's interrupt vector
(the scan, the KERNAL's clock and STOP key, and out), and `off()` puts the
KERNAL's routine back: a routine that the program had set with
`sys.set_irq` is not called while the scanner is on, and is gone after
`off()`.  A program with a routine of its own does not call `on()`: it
calls `keyboard.start()` once and `keyboard.step()` from its routine at
every interrupt.  `step()` uses the three registers and nothing else of the
program's (no zero page), in decimal mode or not.

## What it costs

On the C64 and the VIC-20 some 580 bytes and 82 of variables, and in the
interrupt about 0.3 ms a scan while no key is down, 0.7 ms while one is
held, 1.5 ms for a scan in which a key goes down.  (It is in assembly
there; it was 860 bytes, and 160 for `sys.set_irq`, before 0.11.2 was
out.)  Nothing of it is in a program that does not call it.

## Other machines

`%import keyboard` builds for every target.  Where there is no scanner yet
(all but the C64 and the VIC-20), `keyboard.AVAILABLE` is `false`, `get()` gives no keys,
and code written `if keyboard.AVAILABLE and ...` is left out of the
program.  Whether a program uses the scanner where there is one is its own
choice: a constant of its own, as for extended memory
([xmem.md](xmem.md), "A build with the REU and one without").

To come: the C128, then the Commander X16 and the MEGA65.

## Tested

`make keycheck` in the compiler's repository.  The part that makes events
is tried on a keyboard whose keys the test holds, on the host (the Prog8
version of it) and on a C64 in VICE (the assembly), which print the same: modifiers at the moment of the press, three
keys, a rectangle, a joystick, repeat, a full queue.  The C64's and the VIC-20's own
keyboards are turned on and off there with no key pressed, and their
tables asked.  An emulator cannot be told to hold keys of the matrix, so what a
pressed key gives was tried by hand, on a C64 Ultimate (2026-12-08), with
the two programs for that: `tests/keyboard/show.p8` (the matrix, the
modifiers and every event) and `tests/keyboard/typing.p8` (a typewriter,
with a count of lost events at the end).  Plain keys, each modifier and
the two shifts apart, a modifier let go before the key is read, several
keys, a rectangle of four, repeat, a joystick moved in port 1 (no key
came of it), turning off and on again, and sentences typed at speed with
nothing missed and nothing lost.  That was the first version; the one in
assembly had keys pressed in an emulator only (a letter, space held until
it repeated, F1).  Not tried: the keyboard of a C64 that is not an
Ultimate, and **any key on a VIC-20**: its scan is the C64's with the
VIA's addresses and the places from its ROM, and no key was pressed on
one, real or emulated.  (In VICE the positional keymap, `-keymap 1`, has the two
shift keys apart.)
