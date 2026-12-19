; The Plus/4's keyboard for the scanner (block kdev): reading the matrix, and what its
; keys are.  See shared_keyboard.p8 for what uses it.  (The C16 and the C116 have the
; same.)
;
; The matrix is read as the KERNAL reads it (a line of the port at $fd30 low, the TED's
; keyboard latch at $ff08 written and read), so a key's place, row * 8 + bit, is the
; KERNAL's own number for it, and the KERNAL's tables in the ROM say what it is: this
; module has none of its own.  What is written to the latch chooses a joystick as well:
; the scanner writes $ff there, which is neither, so a joystick is not in the way (the
; KERNAL writes the keyboard's line there, and sees joystick 1 as keys).  Both SHIFT
; keys are one place of the matrix: a shift is the left one.

%import syslib

kdev {
    %option ignore_unused

    const ubyte ROWS = 8
    const ubyte GHOSTS = 1              ; a matrix: three keys can make a fourth look pressed
    ubyte[ROWS] @shared now             ; what read() found

    ; the modifier keys: the byte of the matrix, the bit in it, the bit in the modifiers
    ; (there is no right SHIFT to tell from the left: its mask is empty)
    const ubyte MODS = 4
    ubyte[MODS] @shared mod_row = [LEFT_SHIFT >> 3, LEFT_SHIFT >> 3, COMMODORE >> 3, CONTROL >> 3]
    ubyte[MODS] @shared mod_mask = [1 << (LEFT_SHIFT & 7), 0, 1 << (COMMODORE & 7), 1 << (CONTROL & 7)]
    ubyte[MODS] @shared mod_bit = [1, 8, 2, 4]

    ; the keys that repeat with keyboard.REPEAT_SOME: the KERNAL's own few
    const ubyte REPEATS = 4
    ubyte[REPEATS] @shared repeats = [SPACE, DEL, CURSOR_RIGHT, CURSOR_DOWN]

    ; the places of some keys, for keyboard.down()
    const ubyte DEL = 0
    const ubyte RETURN = 1
    const ubyte HELP = 3
    const ubyte F1 = 4
    const ubyte F2 = 5
    const ubyte F3 = 6
    const ubyte LEFT_SHIFT = 15
    const ubyte RIGHT_SHIFT = 15
    const ubyte CURSOR_DOWN = 40
    const ubyte CURSOR_UP = 43
    const ubyte CURSOR_LEFT = 48
    const ubyte CURSOR_RIGHT = 51
    const ubyte ESC = 52
    const ubyte HOME = 57
    const ubyte CONTROL = 58
    const ubyte SPACE = 60
    const ubyte COMMODORE = 61
    const ubyte STOP = 63

    ; the KERNAL's tables, a byte for each place: plain, with shift, with C=, with CTRL
    const uword TABLE_PLAIN = $e026
    const uword TABLE_SHIFT = $e067
    const uword TABLE_COMMODORE = $e0a8
    const uword TABLE_CONTROL = $e0e9

    ; The keyboard into `now`, a bit set for each key that is down.  True always: with
    ; no joystick chosen nothing but a key pulls a line.
    asmsub read() clobbers(X,Y) -> bool @A {
        %asm {{
            ldx  #$fe
            ldy  #0
-           stx  plus4.PIO2
-           lda  #$ff
            sta  plus4.KEYBOARD
            lda  plus4.KEYBOARD
            sta  p8v_now,y
            lda  #$ff
            sta  plus4.KEYBOARD
            lda  plus4.KEYBOARD
            cmp  p8v_now,y              ; (read until two reads agree)
            bne  -
            eor  #$ff
            sta  p8v_now,y
            txa
            sec
            rol  a
            tax
            iny
            cpy  #8
            bne  --
            lda  #$ff
            sta  plus4.PIO2
            lda  #1
            rts
        }}
    }

    ; which key: what it is without any modifier
    asmsub key_of(ubyte place @Y) -> ubyte @A {
        %asm {{
            lda  p8c_TABLE_PLAIN,y
            rts
        }}
    }

    ; what it types with these modifiers, as the KERNAL has it; 0: nothing
    asmsub typed_of(ubyte place @Y, ubyte mods @A) clobbers(X) -> ubyte @A {
        %asm {{
            tax
            and  #4
            beq  +
            lda  p8c_TABLE_CONTROL,y
            jmp  _typed
+           txa
            and  #2
            beq  +
            lda  p8c_TABLE_COMMODORE,y
            jmp  _typed
+           txa
            and  #9
            beq  +
            lda  p8c_TABLE_SHIFT,y
            jmp  _typed
+           lda  p8c_TABLE_PLAIN,y
_typed      cmp  #$ff
            bne  +
            lda  #0
+           rts
        }}
    }

    ; The interrupt.  The KERNAL's comes twice a frame, at two raster lines in turn, and
    ; at the one where bit 6 of the line's number is set it counts the clock and reads
    ; the keyboard into its own buffer: there the scan is done in its place, then the
    ; KERNAL's clock (with its look at the STOP key), and the other line is set as the
    ; KERNAL does.  At the other line the KERNAL's routine runs as it is (it reads no
    ; keys there).  The scan uses nothing of the program's, so nothing is put aside.
    asmsub hook() clobbers(A) {
        %asm {{
            php
            sei
            lda  #<_interrupt
            sta  cbm.CINV
            lda  #>_interrupt
            sta  cbm.CINV+1
            plp
            rts
_interrupt  bit  plus4.RSTCMP
            bvs  +
            jmp  cbm.IRQDFRT
+           jsr  p8b_kcore.p8s_step
            jsr  cbm.UDTIM
            lda  #$a1
            sta  plus4.RSTCMP
            lda  #$02
            sta  plus4.TEDIRR
            jmp  cbm.IRQDFEND
        }}
    }

    asmsub unhook() clobbers(A) {
        %asm {{
            php
            sei
            lda  #<cbm.IRQDFRT
            sta  cbm.CINV
            lda  #>cbm.IRQDFRT
            sta  cbm.CINV+1
            plp
            rts
        }}
    }
}
