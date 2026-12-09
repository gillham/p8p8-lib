; The C64's keyboard for the scanner (block kdev): reading the matrix, and what its keys
; are.  See shared_keyboard.p8 for what uses it.
;
; The matrix is read as the KERNAL reads it (a line of CIA 1's port A low, port B read),
; so a key's place, row * 8 + bit, is the KERNAL's own number for it, and the KERNAL's
; tables in the ROM say what it is: this module has none of its own.  Port 1's joystick
; is on the lines that are read: when it pulls one, with no line of the keyboard
; chosen, the scan is not to be trusted and is left out.

%import syslib

kdev {
    %option ignore_unused

    const ubyte ROWS = 8
    const ubyte GHOSTS = 1              ; a matrix: three keys can make a fourth look pressed
    ubyte[ROWS] @shared now             ; what read() found

    ; the modifier keys: the byte of the matrix, the bit in it, the bit in the modifiers
    const ubyte MODS = 4
    ubyte[MODS] @shared mod_row = [LEFT_SHIFT >> 3, RIGHT_SHIFT >> 3, COMMODORE >> 3, CONTROL >> 3]
    ubyte[MODS] @shared mod_mask = [1 << (LEFT_SHIFT & 7), 1 << (RIGHT_SHIFT & 7), 1 << (COMMODORE & 7), 1 << (CONTROL & 7)]
    ubyte[MODS] @shared mod_bit = [1, 8, 2, 4]

    ; the keys that repeat with keyboard.REPEAT_SOME: the KERNAL's own few
    const ubyte REPEATS = 4
    ubyte[REPEATS] @shared repeats = [SPACE, DEL, CURSOR_RIGHT, CURSOR_DOWN]

    ; the places of some keys, for keyboard.down()
    const ubyte DEL = 0
    const ubyte RETURN = 1
    const ubyte CURSOR_RIGHT = 2
    const ubyte F7 = 3
    const ubyte F1 = 4
    const ubyte F3 = 5
    const ubyte F5 = 6
    const ubyte CURSOR_DOWN = 7
    const ubyte LEFT_SHIFT = 15
    const ubyte RIGHT_SHIFT = 52
    const ubyte HOME = 51
    const ubyte CONTROL = 58
    const ubyte SPACE = 60
    const ubyte COMMODORE = 61
    const ubyte STOP = 63

    ; the KERNAL's tables, a byte for each place: plain, with shift, with C=, with CTRL
    const uword TABLE_PLAIN = $eb81
    const uword TABLE_SHIFT = $ebc2
    const uword TABLE_COMMODORE = $ec03
    const uword TABLE_CONTROL = $ec78

    ; The keyboard into `now`, a bit set for each key that is down.  False when
    ; the joystick of port 1 is in the way.
    asmsub read() clobbers(X,Y) -> bool @A {
        %asm {{
keys_out = $dc00
keys_in = $dc01
keys_idle = $7f
        }}
        %asminclude "library:keyboard_cbm_matrix.asm"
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

    ; The interrupt, sixty times a second: the scan, then the KERNAL's clock and its look
    ; at the STOP key, and no more of the KERNAL's routine (which would read the keyboard
    ; again, into its own buffer).  The scan uses nothing of the program's, so nothing is
    ; put aside for it.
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
_interrupt  jsr  p8b_kcore.p8s_step
            jsr  cbm.UDTIM
            jmp  $ea7e                   ; (the KERNAL: the CIA answered, the registers back)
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
