; The keyboard of a C64 or a VIC-20 into kdev.now, for the keyboard scanner's kdev.read:
; a line of the port `keys_out` low, the port `keys_in` read, eight times.  A is 1
; then, or 0 when something that is no key holds a line low (a joystick): with no line
; chosen nothing may be low.  A line is read until two reads agree.  `keys_idle` is what
; the KERNAL leaves in keys_out (the line of the STOP key).  Uses A, X and Y only.

            lda  #0                     ; all lines at once: is any key down at all?
            jsr  _lines
            bne  _some
            ldy  #7
            lda  #0
-           sta  p8v_now,y
            dey
            bpl  -
            bmi  _good
_some       jsr  _nothing
            bne  _bad
            ldx  #$fe
            ldy  #0
-           txa
            jsr  _lines
            eor  #$ff
            sta  p8v_now,y
            txa
            sec
            rol  a
            tax
            iny
            cpy  #8
            bne  -
            jsr  _nothing               ; and it was not moved meanwhile
            bne  _bad
_good       lda  #1
            .byte  $2c                  ; (skips the lda)
_bad        lda  #0
            ldx  #keys_idle
            stx  keys_out
            rts
            ; no line chosen: what is low now is not a key (Z clear: something is)
_nothing    lda  #$ff
            ; A into keys_out; what keys_in says then (Z set: nothing low)
_lines      sta  keys_out
-           lda  keys_in
            cmp  keys_in
            bne  -
            cmp  #$ff
            rts
