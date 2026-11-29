; Prog8 definitions for the Text I/O and Screen routines for the Nintendo Entertainment
; System (p8p8's nes target).
;
; The screen is the PPU's background: 32 columns and 30 rows of 8 by 8 tiles, the
; characters being tiles 0 to 127 (the library's font, OSCII, in the cartridge's CHR
; RAM) and 128 to 255 the same reversed.  A television of the time does not show the
; outermost rows and columns, so the text has 28 columns and 26 rows, two tiles in
; from every edge.  The text scrolls by the PPU's scroll register: nothing is copied.
; Characters are ISO (ASCII): '\n' is a new line.  There is no keyboard.

%import syslib
%import conv
%import shared_cbm_textio_functions

txt {
    %option no_symbol_prefixing, ignore_unused

    const ubyte DEFAULT_WIDTH = 28
    const ubyte DEFAULT_HEIGHT = 26
    const ubyte MARGIN = 2              ; tiles that are left empty at every edge
    const ubyte TABLE_ROWS = 30         ; the rows of the PPU's table

    ubyte col                   ; where the next character goes
    ubyte row
    ubyte top                   ; the row of the PPU's table that is the screen's first now
    ubyte reverse               ; $80 while the text is reversed

    asmsub chrout(ubyte character @A) {
        ; -- prints a character at the cursor.  10 and 13 start a new line, 147 and 12
        ;    clear the screen, 19 puts the cursor at the top, 8 goes back one column,
        ;    18 and 146 switch reversed text on and off (txt.rvs_on, txt.rvs_off).
        ;    A, X and Y are kept (the shared print routines count on it).
        %asm {{
            jsr  nes.echo
            sta  _char
            stx  _x
            sty  _y
            cmp  #' '
            bcc  _control
            cmp  #128
            bcs  _control
            jsr  _address
            lda  col
            clc
            adc  #MARGIN
            ora  nes.q_low
            sta  nes.q_low
            lda  _char
            ora  reverse
            sta  nes.q_value
            lda  #0
            jsr  nes.queue_add
            inc  col
            lda  col
            cmp  #DEFAULT_WIDTH
            bcc  _done
            jsr  _newline
_done       ldy  _y
            ldx  _x
            lda  _char
            rts

_control    cmp  #10
            beq  _nl
            cmp  #13
            bne  +
_nl         jsr  _newline
            jmp  _done
+           cmp  #147
            beq  _cls
            cmp  #12
            bne  +
_cls        jsr  clear
            jmp  _done
+           cmp  #19
            bne  +
            lda  #0
            sta  col
            sta  row
            beq  _done
+           cmp  #18
            bne  +
            lda  #$80                ; (txt.rvs_on: the font's tiles 128 to 255)
            sta  reverse
            bne  _done
+           cmp  #146
            bne  +
            lda  #0                  ; (txt.rvs_off)
            sta  reverse
            beq  _done
+           cmp  #8
            bne  _done
            lda  col
            beq  _done
            dec  col
            jmp  _done

_newline    lda  #0
            sta  col
            lda  row
            cmp  #DEFAULT_HEIGHT-1
            bcs  +
            inc  row
            rts
            ; the last row: the screen moves up one.  The table's row that was the
            ; text's first is in the margin now, and is emptied; the one that becomes
            ; the text's last was in the margin, and is empty.
+           lda  top
            clc
            adc  #MARGIN
            jsr  _wrap
            lda  #' '
            sta  nes.q_value
            lda  #32
            sta  nes.q_count
            lda  #1
            jsr  nes.queue_add
            ldx  top
            inx
            cpx  #TABLE_ROWS
            bcc  +
            ldx  #0
+           stx  top
            txa
            asl  a
            asl  a
            asl  a
            sta  nes.scroll_y
            rts

            ; the PPU's address of the cursor's row's start (nes.q_high, nes.q_low), or
            ; of the table's row in A
_address    lda  row
            clc
            adc  top
            adc  #MARGIN
_wrap       cmp  #TABLE_ROWS
            bcc  _rowaddress
            sbc  #TABLE_ROWS
_rowaddress pha
            lsr  a
            lsr  a
            lsr  a
            ora  #$20
            sta  nes.q_high
            pla
            asl  a
            asl  a
            asl  a
            asl  a
            asl  a
            sta  nes.q_low
            rts

            .section BSS
_char       .byte  ?
_x          .byte  ?
_y          .byte  ?
            .send BSS
            ; !notreached!
        }}
    }

    asmsub clear() clobbers(A,X,Y) {
        ; -- an empty screen, the cursor at its top.  The picture is off for a moment:
        ;    960 characters are more than a vertical blank has the time for.
        %asm {{
            jsr  nes.await_draw_queue
            inc  nes.queue_busy
            lda  #0
            sta  $2001
            bit  $2002
            lda  #$20
            sta  $2006
            lda  #0
            sta  $2006
            tax
            lda  #' '
            ldy  #3
-           sta  $2007
            inx
            bne  -
            dey
            bne  -
            ldx  #192
-           sta  $2007
            dex
            bne  -
            stx  col
            stx  row
            stx  top
            stx  nes.scroll_y
            dec  nes.queue_busy
            rts
        }}
    }

    asmsub setchr(ubyte column @X, ubyte line @Y, ubyte character @A) clobbers(A,X,Y) {
        ; -- a character at that place of the text screen; the cursor stays
        %asm {{
            pha
            stx  P8ZP_SCRATCH_REG
            tya
            clc
            adc  top
            adc  #MARGIN
            jsr  chrout._wrap
            lda  P8ZP_SCRATCH_REG
            clc
            adc  #MARGIN
            ora  nes.q_low
            sta  nes.q_low
            pla
            sta  nes.q_value
            lda  #0
            jmp  nes.queue_add
        }}
    }

    sub plot(ubyte column, ubyte line) {
        ; -- the cursor to that column and row (the first are 0)
        if column < DEFAULT_WIDTH
            col = column
        if line < DEFAULT_HEIGHT
            row = line
    }

    sub column(ubyte column) {
        if column < DEFAULT_WIDTH
            col = column
    }

    sub get_column() -> ubyte {
        return col
    }

    sub get_row() -> ubyte {
        return row
    }

    sub width() -> ubyte {
        return DEFAULT_WIDTH
    }

    sub height() -> ubyte {
        return DEFAULT_HEIGHT
    }

    sub waitkey() -> ubyte {
        ; -- there is no keyboard: waits for a button of the first controller, gives 0
        while nes.pad(0) == 0 {
        }
        while nes.pad(0) != 0 {
        }
        return 0
    }
}
