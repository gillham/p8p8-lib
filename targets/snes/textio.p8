; Prog8 definitions for the Text I/O and Screen routines for the Super Nintendo
; Entertainment System (p8p8's snes target).
;
; The screen is the picture chip's layer 3: 32 columns and 28 rows of 8 by 8 tiles, the
; characters being tiles 0 to 127 (the library's font, OSCII) and 128 to 255 the same
; reversed.  A television of the time does not show the outermost rows and columns, so
; the text has 28 columns and 26 rows: two tiles in from the left and the right, one
; from the top and the bottom.  The screen is kept in RAM (snes.TEXT_SHADOW) and sent
; to the chip in the vertical blank after a change, so text can be printed at any time
; and read back.  A character has one of eight colours (txt.color).
; Characters are ISO (ASCII): '\n' is a new line.  There is no keyboard.

%import syslib
%import conv
%import shared_cbm_textio_functions

txt {
    %option no_symbol_prefixing, ignore_unused

    const ubyte DEFAULT_WIDTH = 28
    const ubyte DEFAULT_HEIGHT = 26
    const ubyte MARGIN = 2              ; tiles that are left empty at the left and the right
    const ubyte MARGIN_TOP = 1          ; rows that are left empty at the top
    const ubyte IN_FRONT = $20          ; a cell's attribute: before the other layers

    ubyte col                   ; where the next character goes
    ubyte row
    ubyte attribute             ; the colour of what is printed, as a cell has it (bits 2 to 4)
    ubyte reverse               ; $80 while the text is reversed

    asmsub chrout(ubyte character @A) {
        ; -- prints a character at the cursor.  10 and 13 start a new line, 147 and 12
        ;    clear the screen, 19 puts the cursor at the top, 8 goes back one column,
        ;    18 and 146 switch reversed text on and off (txt.rvs_on, txt.rvs_off).
        ;    A, X and Y are kept (the shared print routines count on it).
        %asm {{
            sta  snes.ECHO_CHAR
            sta  _char
            stx  _x
            sty  _y
            cmp  #' '
            bcc  _control
            cmp  #128
            bcs  _control
            ldx  col
            ldy  row
            jsr  _cell
            .xl
            ora  reverse
            sta  snes.TEXT_SHADOW,x
            lda  attribute
            ora  #IN_FRONT
            sta  snes.TEXT_SHADOW+1,x
            sep  #$10
            .xs
            lda  #1
            sta  snes.text_dirty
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
            stz  col
            stz  row
            bra  _done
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

_newline    stz  col
            lda  row
            cmp  #DEFAULT_HEIGHT-1
            bcs  +
            inc  row
            rts
            ; the last row: the text's rows move up one in the copy, and the last is
            ; emptied.  The vertical blank's routine does not send a half-moved screen.
+           inc  snes.text_busy
            phb
            rep  #$30
            .al
            .xl
            ldx  #<>snes.TEXT_SHADOW + (MARGIN_TOP+1)*64
            ldy  #<>snes.TEXT_SHADOW + MARGIN_TOP*64
            lda  #(DEFAULT_HEIGHT-1)*64 - 1
            mvn  #`snes.TEXT_SHADOW, #`snes.TEXT_SHADOW
            lda  #' ' + IN_FRONT*256
            ldx  #62
-           sta  snes.TEXT_SHADOW + (MARGIN_TOP+DEFAULT_HEIGHT-1)*64,x
            dex
            dex
            bpl  -
            sep  #$30
            .as
            .xs
            plb
            dec  snes.text_busy
            lda  #1
            sta  snes.text_dirty
            rts

            ; Where the cell of column X and row Y is in the copy of the screen: its
            ; offset is in X, which is 16 bits wide when this returns (the caller says
            ; sep #$10 when it is done).  A is kept, and so are the scratch cells of
            ; the zero page: the routines that print a text have their pointer there.
_cell       pha
            stx  _column
            stz  _column+1
            rep  #$30
            .al
            .xl
            tya
            clc
            adc  #MARGIN_TOP
            asl  a
            asl  a
            asl  a
            asl  a
            asl  a
            sta  _rowstart
            lda  _column
            adc  #MARGIN
            adc  _rowstart
            asl  a
            tax
            sep  #$20
            .as
            pla
            rts
            .xs

            .section BSS
_char       .byte  ?
_x          .byte  ?
_y          .byte  ?
_column     .word  ?
_rowstart   .word  ?
            .send BSS
            ; !notreached!
        }}
    }

    asmsub clear() clobbers(A,X,Y) {
        ; -- an empty screen, the cursor at its top
        %asm {{
            inc  snes.text_busy
            rep  #$30
            .al
            .xl
            lda  #' ' + IN_FRONT*256
            ldx  #2046
-           sta  snes.TEXT_SHADOW,x
            dex
            dex
            bpl  -
            sep  #$30
            .as
            .xs
            stz  col
            stz  row
            dec  snes.text_busy
            lda  #1
            sta  snes.text_dirty
            rts
        }}
    }

    asmsub setchr(ubyte column @X, ubyte line @Y, ubyte character @A) clobbers(A,X,Y) {
        ; -- a character at that place of the text screen; its colour and the cursor stay
        %asm {{
            jsr  chrout._cell
            .xl
            sta  snes.TEXT_SHADOW,x
            sep  #$10
            .xs
            lda  #1
            sta  snes.text_dirty
            rts
        }}
    }

    asmsub getchr(ubyte column @X, ubyte line @Y) clobbers(X,Y) -> ubyte @A {
        ; -- the character at that place of the text screen
        %asm {{
            jsr  chrout._cell
            .xl
            lda  snes.TEXT_SHADOW,x
            sep  #$10
            .xs
            rts
        }}
    }

    asmsub setclr(ubyte column @X, ubyte line @Y, ubyte colour @A) clobbers(A,X,Y) {
        ; -- the colour (0 to 7) of the cell at that place
        %asm {{
            and  #7
            asl  a
            asl  a
            ora  #IN_FRONT
            jsr  chrout._cell
            .xl
            sta  snes.TEXT_SHADOW+1,x
            sep  #$10
            .xs
            lda  #1
            sta  snes.text_dirty
            rts
        }}
    }

    asmsub getclr(ubyte column @X, ubyte line @Y) clobbers(X,Y) -> ubyte @A {
        ; -- the colour of the cell at that place
        %asm {{
            jsr  chrout._cell
            .xl
            lda  snes.TEXT_SHADOW+1,x
            sep  #$10
            .xs
            lsr  a
            lsr  a
            and  #7
            rts
        }}
    }

    sub color(ubyte colour) {
        ; -- the colour of what is printed from now on: 0 white, 1 red, 2 green, 3 blue,
        ;    4 yellow, 5 cyan, 6 magenta, 7 grey (palettes 0 to 7 of layer 3: the second
        ;    colour of each, which a program can change)
        attribute = (colour & 7) << 2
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
        while snes.pad(0) == 0 {
        }
        while snes.pad(0) != 0 {
        }
        return 0
    }
}
