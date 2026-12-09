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
    const ubyte MODS = 4
    ubyte[MODS] mod_code = [LEFT_SHIFT, RIGHT_SHIFT, COMMODORE, CONTROL]
    ubyte[MODS] mod_bit = [1, 8, 2, 4]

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

    ; The keyboard into ROWS bytes, a bit set for each key that is down.  False when the
    ; joystick of port 1 is in the way.  (A line is read until two reads agree.)
    asmsub read(uword matrix @AY) clobbers(X) -> bool @A {
        %asm {{
            sta  P8ZP_SCRATCH_W1
            sty  P8ZP_SCRATCH_W1+1
            lda  #0                     ; all lines at once: is any key down at all?
            sta  $dc00
-           lda  $dc01
            cmp  $dc01
            bne  -
            cmp  #$ff
            bne  _some
            ldy  #7
            lda  #0
-           sta  (P8ZP_SCRATCH_W1),y
            dey
            bpl  -
            bmi  _good
_some       jsr  _joystick
            bne  _bad
            lda  #$fe
            sta  P8ZP_SCRATCH_B1
            ldy  #0
_line       lda  P8ZP_SCRATCH_B1
            sta  $dc00
-           lda  $dc01
            cmp  $dc01
            bne  -
            eor  #$ff
            sta  (P8ZP_SCRATCH_W1),y
            sec
            rol  P8ZP_SCRATCH_B1
            iny
            cpy  #8
            bne  _line
            jsr  _joystick              ; and it was not moved meanwhile
            bne  _bad
_good       lda  #$7f                   ; the line the KERNAL leaves chosen (STOP's)
            sta  $dc00
            lda  #1
            rts
_bad        lda  #$7f
            sta  $dc00
            lda  #0
            rts
            ; no line chosen: what is low now is not a key (Z clear: something is)
_joystick   lda  #$ff
            sta  $dc00
-           lda  $dc01
            cmp  $dc01
            bne  -
            cmp  #$ff
            rts
        }}
    }

    ; which key: what it is without any modifier
    sub key_of(ubyte code) -> ubyte {
        return @(TABLE_PLAIN + code)
    }

    ; what it types with these modifiers, as the KERNAL has it; 0: nothing
    sub typed_of(ubyte code, ubyte mods) -> ubyte {
        uword table = TABLE_PLAIN
        if mods & 4 != 0
            table = TABLE_CONTROL
        else if mods & 2 != 0
            table = TABLE_COMMODORE
        else if mods & 9 != 0
            table = TABLE_SHIFT
        ubyte typed = @(table + code)
        if typed == $ff
            return 0
        return typed
    }

    ; The interrupt, sixty times a second: the scan, then the KERNAL's clock and its look
    ; at the STOP key, and no more of the KERNAL's routine (which would read the keyboard
    ; again, into its own buffer).
    sub hook() {
        sys.set_irq(&interrupt)
    }

    sub unhook() {
        sys.restore_irq()
    }

    sub interrupt() -> bool {
        keyboard.step()
        cbm.UDTIM()
        return false
    }
}
