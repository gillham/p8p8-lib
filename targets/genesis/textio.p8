; Text for the Sega Genesis / Mega Drive (the genesis target of p8p8): 40 columns and
; 28 lines of the library's font (OSCII: ASCII codes) on the picture chip's layer A, in
; front of the sprites and of layer B.  The picture chip's memory can be written at
; any time, so a character is on the screen when txt.chrout() returns, and it can be
; read back.  At the last line the layer scrolls up.
;
; A character has one of four colours (txt.color 0 to 3: white, yellow, light blue,
; green): the last colour of the picture chip's four palettes.
;
; p8p8's own.

%import conv
%option ignore_unused

txt {
    %option no_symbol_prefixing

    const ubyte DEFAULT_WIDTH = 40
    const ubyte DEFAULT_HEIGHT = 28

    ubyte col                   ; where the next character goes
    ubyte row
    ubyte top                   ; the row of the layer's map that is the screen's first line
    ubyte reverse               ; $80 while the text is reversed
    uword attribute = $8000     ; a cell's bits above the tile: in front, and the palette

    asmsub chrout(ubyte char @D0) {
        ; -- a character where the cursor is.  10 and 13 start a new line; 18 and 146
        ;    switch reversed text on and off (txt.rvs_on, txt.rvs_off).
        ;    (Every character goes to the last byte of the RAM too: a test's emulator
        ;    reads what was printed there.)
        %asm {{
            move.b  d0,$ffffff
            cmp.b   #10,d0
            beq.s   .newline
            cmp.b   #13,d0
            beq.s   .newline
            cmp.b   #18,d0
            bne.s   .not18
            move.b  #$80,txt.reverse
            rts
.not18:     cmp.b   #146,d0
            bne.s   .plain
            clr.b   txt.reverse
            rts
.plain:     and.w   #$7f,d0
            or.b    txt.reverse,d0
            add.w   #1280,d0
            or.w    txt.attribute,d0
            moveq   #0,d1
            move.b  txt.row,d1
            lsl.w   #8,d1
            move.b  txt.col,d1
            bsr     txt.p8_command
            or.l    #$40000000,d1
            addq.b  #1,genesis.vdp_busy
            move.l  d1,$c00004
            move.w  d0,$c00000
            subq.b  #1,genesis.vdp_busy
            addq.b  #1,txt.col
            cmp.b   #40,txt.col
            bcc.s   .newline
            rts
.newline:   clr.b   txt.col
            cmp.b   #27,txt.row
            bcc.s   .scroll
            addq.b  #1,txt.row
            rts
            ; the last line: the layer moves up by a row, and the row of its map
            ; that comes into view is emptied
.scroll:    moveq   #0,d1
            move.b  txt.top,d1
            addq.w  #1,d1
            and.w   #31,d1
            move.b  d1,txt.top
            move.w  d1,d0
            lsl.w   #3,d0
            add.w   #27,d1
            and.w   #31,d1
            lsl.w   #7,d1
            swap    d1
            move.w  #3,d1
            or.l    #$40000000,d1
            addq.b  #1,genesis.vdp_busy
            move.l  #$40000010,$c00004
            move.w  d0,$c00000
            move.l  d1,$c00004
            moveq   #63,d1
            moveq   #0,d0
.empty:     move.w  d0,$c00000              ; (not clr: it reads the port first, which stops a real machine)
            dbra    d1,.empty
            subq.b  #1,genesis.vdp_busy
            rts

            ; d1.w = line * 256 + column  ->  d1.l = what the picture chip is told to
            ; read the cell (with $40000000 added: to write it)
txt.p8_command:
            move.l  d0,-(sp)
            move.w  d1,d0
            and.w   #$3f,d0
            add.w   d0,d0
            lsr.w   #8,d1
            add.b   txt.top,d1
            and.w   #31,d1
            lsl.w   #7,d1
            add.w   d0,d1
            swap    d1
            move.w  #3,d1
            move.l  (sp)+,d0
            rts
        }}
    }

    asmsub setchr(ubyte column @D0, ubyte line @D1, ubyte character @D2) {
        ; -- a character at a place, in the colour that is set; the cursor stays
        %asm {{
            lsl.w   #8,d1
            move.b  d0,d1
            bsr     txt.p8_command
            or.l    #$40000000,d1
            moveq   #0,d0
            move.b  d2,d0
            add.w   #1280,d0
            or.w    txt.attribute,d0
            addq.b  #1,genesis.vdp_busy
            move.l  d1,$c00004
            move.w  d0,$c00000
            subq.b  #1,genesis.vdp_busy
            rts
        }}
    }

    asmsub getchr(ubyte column @D0, ubyte line @D1) -> ubyte @D0 {
        ; -- the character at a place (128 and above: reversed)
        %asm {{
            bsr.s   txt.p8_cell
            sub.w   #1280,d0
            and.l   #$ff,d0
            rts

            ; the word of the cell at column d0, line d1
txt.p8_cell:
            lsl.w   #8,d1
            move.b  d0,d1
            bsr     txt.p8_command
            addq.b  #1,genesis.vdp_busy
            move.l  d1,$c00004
            move.w  $c00000,d0
            subq.b  #1,genesis.vdp_busy
            rts
        }}
    }

    asmsub setclr(ubyte column @D0, ubyte line @D1, ubyte colour @D2) {
        ; -- the colour (0 to 3) of the character at a place
        %asm {{
            move.w  d1,-(sp)
            move.w  d0,-(sp)
            bsr     txt.p8_cell
            and.w   #$9fff,d0
            moveq   #3,d1
            and.w   d2,d1
            ror.w   #3,d1
            or.w    d1,d0
            move.w  d0,a0
            move.w  (sp)+,d0
            move.w  (sp)+,d1
            lsl.w   #8,d1
            move.b  d0,d1
            bsr     txt.p8_command
            or.l    #$40000000,d1
            addq.b  #1,genesis.vdp_busy
            move.l  d1,$c00004
            move.w  a0,$c00000
            subq.b  #1,genesis.vdp_busy
            rts
        }}
    }

    asmsub getclr(ubyte column @D0, ubyte line @D1) -> ubyte @D0 {
        ; -- the colour (0 to 3) of the character at a place
        %asm {{
            bsr     txt.p8_cell
            rol.w   #3,d0
            and.l   #3,d0
            rts
        }}
    }

    asmsub clear_screen() {
        ; -- an empty screen, the cursor at its top
        %asm {{
            addq.b  #1,genesis.vdp_busy
            moveq   #0,d1
            move.l  #$40000010,$c00004
            move.w  d1,$c00000              ; (not clr: it reads the port first, which stops a real machine)
            move.l  #$40000003,$c00004
            move.w  #2047,d0
.empty:     move.w  d1,$c00000
            dbra    d0,.empty
            subq.b  #1,genesis.vdp_busy
            clr.b   txt.top
            clr.b   txt.col
            clr.b   txt.row
            rts
        }}
    }

    sub cls() {
        clear_screen()
    }

    sub home() {
        col = 0
        row = 0
    }

    sub nl() {
        chrout('\n')
    }

    sub spc() {
        chrout(' ')
    }

    sub tab() {
        ; -- to the next column that is a multiple of 8
        repeat {
            chrout(' ')
            if col & 7 == 0
                break
        }
    }

    asmsub print(str text @A0) {
        %asm {{
            move.l  a2,-(sp)
            move.l  a0,a2
.loop:      moveq   #0,d0
            move.b  (a2)+,d0
            beq.s   .done
            bsr     txt.chrout
            bra.s   .loop
.done:      move.l  (sp)+,a2
            rts
        }}
    }

    sub print_ub(ubyte value) {
        print(conv.str_ub(value))
    }

    sub print_ub0(ubyte value) {
        print(conv.str_ub0(value))
    }

    sub print_b(byte value) {
        print(conv.str_b(value))
    }

    sub print_uw(uword value) {
        print(conv.str_uw(value))
    }

    sub print_uw0(uword value) {
        print(conv.str_uw0(value))
    }

    sub print_w(word value) {
        print(conv.str_w(value))
    }

    sub print_l(long value) {
        print(conv.str_l(value))
    }

    sub print_ulhex(long value, bool prefix) {
        if prefix
            chrout('$')
        print(conv.str_ulhex(value))
    }

    sub print_uwhex(uword value, bool prefix) {
        if prefix
            chrout('$')
        print(conv.str_uwhex(value))
    }

    sub print_ubhex(ubyte value, bool prefix) {
        if prefix
            chrout('$')
        print(conv.str_ubhex(value))
    }

    sub print_ubbin(ubyte value, bool prefix) {
        if prefix
            chrout('%')
        print(conv.str_ubbin(value))
    }

    sub print_uwbin(uword value, bool prefix) {
        if prefix
            chrout('%')
        print(conv.str_uwbin(value))
    }

    sub print_bool(bool value) {
        if value
            print("true")
        else
            print("false")
    }

    sub chrin() -> ubyte {
        ; (the machine has no keyboard)
        return 0
    }

    sub keypressed() -> bool {
        return false
    }

    sub input_chars(str buffer) -> ubyte {
        ; (the machine has no keyboard: nothing is typed)
        buffer[0] = 0
        return 0
    }

    sub waitkey() -> ubyte {
        ; -- waits until a button of the first controller is pressed that was not down
        ;    before; returns the buttons' low byte (the genesis.PAD_ bits)
        while genesis.pad1 != 0
            sys.waitvsync()
        while genesis.pad1 == 0
            sys.waitvsync()
        return lsb(genesis.pad1)
    }

    sub iso() {
    }

    sub lowercase() {
    }

    sub uppercase() {
    }

    sub rvs_on() {
        chrout(18)
    }

    sub rvs_off() {
        chrout(146)
    }

    sub bell() {
    }

    sub color(ubyte txtcol) {
        ; -- the colour of what is printed from now on: 0 to 3 (the picture chip's
        ;    palette that the cells get; its last colour is the text's)
        attribute = $8000 | ((txtcol & 3) as uword << 13)
    }

    sub color2(ubyte txtcol, ubyte bgcol) {
        color(txtcol)
    }

    sub width() -> ubyte {
        return DEFAULT_WIDTH
    }

    sub height() -> ubyte {
        return DEFAULT_HEIGHT
    }

    sub size() -> ubyte, ubyte {
        return DEFAULT_WIDTH, DEFAULT_HEIGHT
    }

    sub plot(ubyte column, ubyte line) {
        col = column
        row = line
    }

    sub column(ubyte column) {
        col = column
    }

    sub get_column() -> ubyte {
        return col
    }

    sub get_row() -> ubyte {
        return row
    }
}
