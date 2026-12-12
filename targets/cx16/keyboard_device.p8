; The Commander X16's keyboard for the scanner (block kdev).  See shared_keyboard.p8 for
; what uses it.
;
; There is no matrix to read: the KERNAL gets "key down" and "key up" from the keyboard's
; controller and hands each to a routine of the program's (the vector cx16.KEYHDL), with
; the key's number, 1 to 126 (the numbers of the IBM keyboards; the X16's documentation
; has the list).  hook() puts a routine there that keeps a bit for each key in `now`,
; which is the matrix the scanner works on: a key's place is its number.  Every key is
; taken, so the KERNAL's buffer gets none while the scanner is on.  That also means the
; KERNAL does not see STOP (cbm.STOP) nor the keys that stand for a joystick then, nor
; CAPS LOCK, NUM LOCK and the modifiers going down (it is told of every key let go).
; A release of a key the controller has no number for arrives as $80: bit 0 of now[0],
; which is no key's.
;
; What a key is comes from the KERNAL's own tables for the layout that is set (in RAM
; bank 0 from $a000, eleven of 128 bytes, the first byte of each saying which modifiers
; it is for), so a German keyboard is a German keyboard here too.  Dead keys and
; CAPS LOCK are not looked at.  The Pause key is STOP (3), as for the KERNAL.  A program that uses the ISO character set says so with
; kdev.table_set = kdev.TABLES_ISO.

%import syslib

kdev {
    %option ignore_unused

    const ubyte ROWS = 16
    const ubyte GHOSTS = 0              ; every key reports itself
    ubyte[ROWS] @shared now             ; a bit set for each key that is down

    ; the modifier keys: the byte of the matrix, the bit in it, the bit in the modifiers.
    ; As the KERNAL has them: the left Alt key is the C= key, the right one (AltGr) is C=
    ; and CTRL together, and the two keys beside them are the C128's ALT.
    const ubyte MODS = 8
    ubyte[MODS] @shared mod_row = [LEFT_SHIFT >> 3, RIGHT_SHIFT >> 3, LEFT_ALT >> 3, LEFT_CONTROL >> 3,
                                   RIGHT_CONTROL >> 3, RIGHT_ALT >> 3, LEFT_GUI >> 3, RIGHT_GUI >> 3]
    ubyte[MODS] @shared mod_mask = [1 << (LEFT_SHIFT & 7), 1 << (RIGHT_SHIFT & 7), 1 << (LEFT_ALT & 7), 1 << (LEFT_CONTROL & 7),
                                    1 << (RIGHT_CONTROL & 7), 1 << (RIGHT_ALT & 7), 1 << (LEFT_GUI & 7), 1 << (RIGHT_GUI & 7)]
    ubyte[MODS] @shared mod_bit = [1, 8, 2, 4, 4, 6, 16, 16]

    ; the keys that repeat with keyboard.REPEAT_SOME
    const ubyte REPEATS = 6
    ubyte[REPEATS] @shared repeats = [SPACE, BACKSPACE, CURSOR_LEFT, CURSOR_UP, CURSOR_DOWN, CURSOR_RIGHT]

    ; the places of some keys, for keyboard.down()
    const ubyte BACKSPACE = 15
    const ubyte TAB = 16
    const ubyte RETURN = 43
    const ubyte LEFT_SHIFT = 44
    const ubyte RIGHT_SHIFT = 57
    const ubyte LEFT_CONTROL = 58
    const ubyte LEFT_GUI = 59
    const ubyte LEFT_ALT = 60
    const ubyte SPACE = 61
    const ubyte RIGHT_ALT = 62
    const ubyte RIGHT_GUI = 63
    const ubyte RIGHT_CONTROL = 64
    const ubyte INSERT = 75
    const ubyte DELETE = 76
    const ubyte CURSOR_LEFT = 79
    const ubyte HOME = 80
    const ubyte END = 81
    const ubyte CURSOR_UP = 83
    const ubyte CURSOR_DOWN = 84
    const ubyte PAGE_UP = 85
    const ubyte PAGE_DOWN = 86
    const ubyte CURSOR_RIGHT = 89
    const ubyte ESC = 110
    const ubyte F1 = 112                ; (F2 is 113, and so on to F12)
    const ubyte PAUSE = 126

    const ubyte TABLES_PETSCII = $00
    const ubyte TABLES_ISO = $80
    ubyte @shared table_set = TABLES_PETSCII

    const uword TABLES = $a000          ; the KERNAL's, in RAM bank 0
    const ubyte TABLE_COUNT = 11

    uword @shared old_irq
    uword @shared old_key

    ubyte @shared pause_seen            ; the Pause key was down in the scan before

    ; Nothing to read: the KERNAL tells of every key, see hook.  But a PC keyboard says
    ; that Pause was pressed and never that it was let go: it is down for one scan, and
    ; then let go here, so that every press is a STOP.
    asmsub read() -> bool @A {
        %asm {{
            lda  p8v_now+(p8c_PAUSE/8)
            and  #1<<(p8c_PAUSE&7)
            beq  _done
            lda  p8v_pause_seen
            bne  +
            inc  p8v_pause_seen
            bne  _done
+           lda  p8v_now+(p8c_PAUSE/8)
            and  #255-(1<<(p8c_PAUSE&7))
            sta  p8v_now+(p8c_PAUSE/8)
_done       lda  p8v_now+(p8c_PAUSE/8)
            and  #1<<(p8c_PAUSE&7)
            bne  +
            sta  p8v_pause_seen
+           lda  #1
            rts
        }}
    }

    ; which key: what it is without any modifier
    asmsub key_of(ubyte place @Y) clobbers(X) -> ubyte @A {
        %asm {{
            lda  p8v_table_set
            jmp  p8s_typed_of._lookup
        }}
    }

    ; what it types with these modifiers, as the KERNAL has it; 0: nothing
    asmsub typed_of(ubyte place @Y, ubyte mods @A) clobbers(X) -> ubyte @A {
        %asm {{
            ; the KERNAL's number for the modifiers: shift 1, C= 2, CTRL 4, ALT 8
            tax
            and  #6
            sta  P8ZP_SCRATCH_B1
            txa
            and  #9
            beq  +
            lda  #1
+           ora  P8ZP_SCRATCH_B1
            sta  P8ZP_SCRATCH_B1
            txa
            and  #16
            beq  +
            lda  #8
+           ora  P8ZP_SCRATCH_B1
            ora  p8v_table_set
            ; the table that begins with A, and in it the byte of key Y
_lookup     cpy  #p8c_PAUSE
            bne  +
            lsr  a                      ; (the KERNAL's STOP: no table has this key;
            lda  #6                     ; with shift it is RUN, $83)
            ror  a
            rts
+           sta  P8ZP_SCRATCH_B1
            lda  $00
            pha
            lda  #0
            sta  $00
            sta  P8ZP_SCRATCH_W1
            lda  #>p8c_TABLES
            sta  P8ZP_SCRATCH_W1+1
            ldx  #p8c_TABLE_COUNT
-           lda  (P8ZP_SCRATCH_W1)
            cmp  P8ZP_SCRATCH_B1
            beq  _found
            lda  P8ZP_SCRATCH_W1
            eor  #$80
            sta  P8ZP_SCRATCH_W1
            bmi  +
            inc  P8ZP_SCRATCH_W1+1
+           dex
            bne  -
            txa                         ; (no table for these modifiers: nothing)
            beq  _back
_found      lda  (P8ZP_SCRATCH_W1),y
_back       tax
            pla
            sta  $00
            txa
            rts
        }}
    }

    ; The scan at every interrupt, before the KERNAL's own routine; and the KERNAL's
    ; word of every key to us.
    asmsub hook() clobbers(A,X) {
        %asm {{
            php
            sei
            ldx  #p8c_ROWS-1
            lda  #0
-           sta  p8v_now,x
            dex
            bpl  -
            sta  p8v_pause_seen
            lda  cbm.CINV
            sta  p8v_old_irq
            lda  cbm.CINV+1
            sta  p8v_old_irq+1
            lda  cx16.KEYHDL
            sta  p8v_old_key
            lda  cx16.KEYHDL+1
            sta  p8v_old_key+1
            lda  #<_interrupt
            sta  cbm.CINV
            lda  #>_interrupt
            sta  cbm.CINV+1
            lda  #<_key
            sta  cx16.KEYHDL
            lda  #>_key
            sta  cx16.KEYHDL+1
            plp
            rts
_interrupt  jsr  p8b_kcore.p8s_step
            jmp  (p8v_old_irq)
            ; A: the key's number, bit 7 set when it was let go.  The answer 0: the
            ; KERNAL does nothing with it.  That is the answer for a key that goes down.
            ; One that is let go the KERNAL hears of too: it only forgets a modifier and
            ; a key that stands for a joystick then, which it would otherwise go on
            ; taking for held, after off() too, when the key was down before on().
_key        phx
            phy
            pha
            tay
            and  #7
            tax
            lda  _bits,x
            pha
            tya
            and  #$7f
            lsr  a
            lsr  a
            lsr  a
            tax
            pla
            cpy  #$80
            bcs  +
            ora  p8v_now,x
            bne  ++
+           eor  #$ff
            and  p8v_now,x
+           sta  p8v_now,x
            pla
            ply
            plx
            cmp  #$80
            bcs  +
            lda  #0
+           rts
_bits       .byte  1, 2, 4, 8, 16, 32, 64, 128
            ; !notreached!
        }}
    }

    asmsub unhook() clobbers(A) {
        %asm {{
            php
            sei
            lda  p8v_old_irq
            sta  cbm.CINV
            lda  p8v_old_irq+1
            sta  cbm.CINV+1
            lda  p8v_old_key
            sta  cx16.KEYHDL
            lda  p8v_old_key+1
            sta  cx16.KEYHDL+1
            plp
            rts
        }}
    }
}
