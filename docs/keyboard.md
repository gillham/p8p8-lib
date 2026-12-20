# The keyboard scanner (`keyboard`)

For the C64, the VIC-20 (`vic20` and its three expanded kinds), the C128,
the Plus/4 and the Commander X16; `%import keyboard` works for every target, and says
so where there is no scanner yet (see "Other machines").  The C128 and the
X16 differ in a few things: see their sections.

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
  On the Plus/4 a joystick is not in the way: the scanner chooses neither
  when it reads the keys.
- **The Plus/4's two SHIFT keys** are one place of its matrix: a shift is
  `keyboard.SHIFT_LEFT`.  Its places have `kdev.ESC`, `kdev.HELP`,
  `kdev.F2` and the four cursor keys, and no `kdev.F5` or `kdev.F7`.
- **STOP with RESTORE** is the machine's own and stays.  STOP alone is a
  key like the others (`key` 3).
- Shift with C= does not change the character set while the scanner is on.

## The C128

The whole keyboard, with the number pad and the keys of the top row: 88
places, `kdev.ESC`, `kdev.TAB`, `kdev.HELP`, `kdev.ALT`, `kdev.TOP_UP` and
the others.  ALT is the modifier `keyboard.ALT`; a key typed with it is
what it is without.  CAPS LOCK and 40/80 DISPLAY are switches and are not
looked at.

- **Thirteen bytes at `$0290`** (`kdev.STUB_AT`, in the BASIC input
  buffer) are the scanner's while it is on.  The C128's interrupt arrives
  with the BASIC ROM where the program is, and those bytes show the
  program again before the scan.  (`xmem` on a C128 without an REU uses
  `$0200`-`$0277`; the two do not meet.)
- **The KERNAL still reads the keyboard**, because its reading is inside
  the part of its routine that also keeps the split screen and the
  cursor.  What it reads is dropped (its vector at `$033a` is pointed at
  its own way out), so its buffer gets no keys, but the keyboard is read
  twice an interrupt.  The function keys' texts and CTRL-S do nothing
  while the scanner is on.

## The Commander X16

The X16 has no matrix: the KERNAL is told of every key going down and up
and tells the program, through `cx16.KEYHDL`.  The scanner takes that
vector and the interrupt's, and a key's place is its number (the numbers of
the IBM keyboards, 1 to 126: `kdev.RETURN` 43, `kdev.SPACE` 61, `kdev.ESC`
110, `kdev.F1` 112 to F12 at 123, the cursor keys, `kdev.PAGE_UP` and the
others).

- **What a key is comes from the KERNAL's tables for the layout that is
  set**, so the keyboard is the one the machine was told it has.  Dead
  keys and CAPS LOCK are not looked at.  A program that uses the ISO
  character set says `kdev.table_set = kdev.TABLES_ISO`.
- **The modifiers are the KERNAL's**: the left Alt key is
  `keyboard.COMMODORE`, the right one (AltGr) is COMMODORE and CONTROL
  together, the two keys beside them are `keyboard.ALT`.  The two CTRL
  keys are one.
- **No ghosts**: every key reports itself, any number at once
  (`keyboard.ghosted` stays false), as far as the keyboard itself can.
- **STOP is the Pause key** (`key` 3; with shift it types `$83`, RUN, as
  for the KERNAL); CTRL with C is `'c'` with CONTROL.  A PC keyboard says
  that Pause was pressed and never that it was let go, so the scanner has
  it down for one scan: every press is one event, it does not repeat, and
  `keyboard.down(kdev.PAUSE)` is of little use.  CTRL with Pause is
  another key for the keyboard, one that the machine's controller has no
  number for: nothing arrives.
- **The KERNAL's keyboard is off while the scanner is on.**  The scanner
  takes every key that goes down before the KERNAL looks at it, so
  `cbm.STOP()` is never true, the keys that stand for a joystick do
  nothing, CAPS LOCK and NUM LOCK do not change (nor their lights), and
  the KERNAL's own modifiers (`kbdbuf_get_modifiers`) do not follow the
  keys: ask `keyboard.mods()`.  A key that is let go the KERNAL does hear
  of, so that a modifier held when the scanner was turned on is not held
  for ever after.
- **A key can stay down** when the machine's controller had no room for
  its release (its buffer is full when interrupts are off for long while
  keys are typed): the scanner has it down until it is pressed and let go
  again.  Rare, and the KERNAL does not have it, as it only looks at keys
  going down.
- Ctrl+Alt+Del and Ctrl+Alt+PrtScr are the controller's own (reset, NMI),
  with or without the scanner.
- `get()` uses the zero page's scratch bytes and the RAM bank register
  (which it puts back): call it from the program, not from an interrupt.

## A program with an interrupt routine of its own

`on()` puts a routine of the scanner's own at the KERNAL's interrupt vector
(the scan, the KERNAL's clock and STOP key, and out), and `off()` puts the
KERNAL's routine back: a routine that the program had set with
`sys.set_irq` is not called while the scanner is on, and is gone after
`off()`.  A program with a routine of its own does not call `on()`: it
calls `keyboard.start()` once and `keyboard.step()` from its routine at
every interrupt.  `step()` uses the three registers and nothing else of the
program's (no zero page), in decimal mode or not.  On the C128 such a
routine has to be where an interrupt can reach it (below `$4000`, or
behind a few bytes that are), and on the X16 the program still calls
`kdev.hook()` for the keys, or takes `cx16.KEYHDL` itself.

## What it costs

On the C64 and the VIC-20 some 580 bytes and 82 of variables, and in the
interrupt about 0.3 ms a scan while no key is down, 0.7 ms while one is
held, 1.5 ms for a scan in which a key goes down.  (It is in assembly
there; it was 860 bytes, and 160 for `sys.set_irq`, before 0.12.0 was
out.)  The C128's is some 650 bytes and reads eleven lines for eight; the
X16's some 610, and its interrupt has no keyboard to read.  Nothing of it
is in a program that does not call it.

## Other machines

`%import keyboard` builds for every target.  Where there is no scanner yet
(all but the four above), `keyboard.AVAILABLE` is `false`, `get()` gives no keys,
and code written `if keyboard.AVAILABLE and ...` is left out of the
program.  Whether a program uses the scanner where there is one is its own
choice: a constant of its own, as for extended memory
([xmem.md](xmem.md), "A build with the REU and one without").

To come: the MEGA65.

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
one, real or emulated.  **The Plus/4**'s scan reads the matrix as its
KERNAL does and takes the places from its ROM; its keys were tried by hand
in VICE with `tests/keyboard/show.p8` (letters, the modifiers, the cursor
and function keys, STOP), and not on a real machine.
(In VICE the positional keymap, `-keymap 1`, has the two
shift keys apart, and on the Plus/4 Escape as STOP, which the default
keymap has on End.)

The C128's test turns it on and off in x128 with the scanner above `$4000`,
so the bytes in low memory are what runs it, and asks its tables; its keys
were then pressed by hand in x128 (2026-12-09), the extra keys among them.
Not on a real C128.  The X16's test tells of keys through the KERNAL's
vector as the KERNAL would (a letter, shift and CTRL, function and cursor
keys, four keys at once, a held key repeating) in x16emu; then it was
tried by hand on a real Commander X16 (2026-12-10).  No layout but the US
one.
