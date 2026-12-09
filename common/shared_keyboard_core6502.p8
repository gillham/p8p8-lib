; The keyboard scanner's inside (block kcore) for a 6502: what keyboard_core.p8 of the
; common library does, in assembly.  Nothing here uses the zero page or anything else of
; the program's, so an interrupt routine may call step() as it is.
;
; What it wants of the machine's kdev besides what keyboard_core.p8 does: read() gives
; its answer in A and keeps to the same rule.

kcore {
    %option ignore_unused

    const ubyte QUEUE = 16              ; (a power of two)
    const ubyte NO_KEY = 255

    ubyte[kdev.ROWS] @shared held       ; the keyboard as of the last scan that counted
    ubyte @shared held_mods

    ubyte[QUEUE] @shared q_code
    ubyte[QUEUE] @shared q_mods
    ubyte @shared q_in
    ubyte @shared q_out

    ubyte @shared repeat_code = NO_KEY  ; the key pressed last, while it is held
    ubyte @shared repeat_count
    ubyte @shared fresh
    ubyte @shared code

    asmsub start() clobbers(A,X) {
        %asm {{
            ldx  #p8b_kdev.p8c_ROWS-1
            lda  #0
-           sta  p8v_held,x
            dex
            bpl  -
            sta  p8v_held_mods
            sta  p8v_q_in
            sta  p8v_q_out
            sta  p8b_keyboard.p8v_ghosted
            sta  p8b_keyboard.p8v_lost
            sta  p8b_keyboard.p8v_lost+1
            lda  #p8c_NO_KEY
            sta  p8v_repeat_code
            rts
        }}
    }

    asmsub down(ubyte place @A) clobbers(X,Y) -> bool @A {
        %asm {{
            pha
            and  #7
            tay
            pla
            lsr  a
            lsr  a
            lsr  a
            tax
            lda  p8v_held,x
            iny
-           lsr  a
            dey
            bne  -
            lda  #0
            rol  a
            rts
        }}
    }

    asmsub step() clobbers(A,X,Y) {
        %asm {{
            cld
            jsr  p8b_kdev.p8s_read
            cmp  #0
            beq  _out                   ; (a joystick on the same lines)
            ldx  #p8b_kdev.p8c_ROWS-1
-           lda  p8b_kdev.p8v_now,x
            cmp  p8v_held,x
            bne  _changed
            dex
            bpl  -
            ; nothing new: the key pressed last, held long enough, once more
            lda  p8v_repeat_code
            bmi  _out
            lda  p8b_keyboard.p8v_repeat_keys
            beq  _out
            dec  p8v_repeat_count
            bne  _out
            ldx  p8b_keyboard.p8v_repeat_rate
            stx  p8v_repeat_count
            cmp  #p8b_keyboard.p8c_REPEAT_ALL
            bcs  _repeat
            lda  p8v_repeat_code
            ldx  #p8b_kdev.p8c_REPEATS-1
-           cmp  p8b_kdev.p8v_repeats,x
            beq  _put
            dex
            bpl  -
_out        rts
_repeat     lda  p8v_repeat_code
            ; an event into the queue (lost when the queue is full); X stays
_put        ldy  p8v_q_in
            sta  p8v_q_code,y
            lda  p8v_held_mods
            sta  p8v_q_mods,y
            iny
            tya
            and  #p8c_QUEUE-1
            cmp  p8v_q_out
            beq  +
            sta  p8v_q_in
            rts
+           inc  p8b_keyboard.p8v_lost
            bne  +
            inc  p8b_keyboard.p8v_lost+1
+           rts

            ; three keys at the corners of a rectangle make the fourth look pressed: two
            ; rows with two keys in the same places cannot be told apart from that
_changed
        .if p8b_kdev.p8c_GHOSTS != 0
            ldx  #p8b_kdev.p8c_ROWS-1
_first      lda  p8b_kdev.p8v_now,x
            beq  _next
            txa
            tay
_second     dey
            bmi  _next
            lda  p8b_kdev.p8v_now,x
            and  p8b_kdev.p8v_now,y
            beq  _second
            sta  p8v_fresh
            sec
            sbc  #1
            and  p8v_fresh
            beq  _second
            lda  #1
            sta  p8b_keyboard.p8v_ghosted
            rts
_next       dex
            bne  _first
        .else
            ldx  #0                     ; (keys that report themselves: no such thing)
        .endif
            stx  p8b_keyboard.p8v_ghosted
            ; who is held; and a modifier is no event: it counts as held before
            stx  p8v_held_mods
            ldx  #p8b_kdev.p8c_MODS-1
_modifier   ldy  p8b_kdev.p8v_mod_row,x
            lda  p8v_held,y
            ora  p8b_kdev.p8v_mod_mask,x
            sta  p8v_held,y
            lda  p8b_kdev.p8v_now,y
            and  p8b_kdev.p8v_mod_mask,x
            beq  +
            lda  p8v_held_mods
            ora  p8b_kdev.p8v_mod_bit,x
            sta  p8v_held_mods
+           dex
            bpl  _modifier
            ; every key that is down and was not
            inx
_row        lda  p8v_held,x
            eor  #$ff
            and  p8b_kdev.p8v_now,x
            sta  p8v_fresh
            lda  p8b_kdev.p8v_now,x
            sta  p8v_held,x
            lda  p8v_fresh
            beq  _none
            txa
            asl  a
            asl  a
            asl  a
            sta  p8v_code
_bit        lsr  p8v_fresh
            bcc  +
            lda  p8b_keyboard.p8v_repeat_delay
            sta  p8v_repeat_count
            lda  p8v_code
            sta  p8v_repeat_code
            jsr  _put
+           inc  p8v_code
            lda  p8v_fresh
            bne  _bit
_none       inx
            cpx  #p8b_kdev.p8c_ROWS
            bne  _row
            lda  p8v_repeat_code
            bmi  +
            jsr  p8s_down
            bne  +
            lda  #p8c_NO_KEY                ; (the key pressed last was let go)
            sta  p8v_repeat_code
+           rts
        }}
    }
}
