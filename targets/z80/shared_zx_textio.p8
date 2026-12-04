; Prog8 definitions for the Text I/O console routines on the ZX Spectrum (the zxspectrum
; and zxspectrum128 targets of p8p8, whose textio modules import this one).  The screen is 32 by 24 characters, drawn into the picture's memory at
; $4000 by the target file's console routine, which keeps the cursor and the colours
; (p8con_col, p8con_row, p8con_attr).  Every cell has its own two colours.  The keys are
; the ROM's.  No cursor is shown.

%import shared_z80_textio
%import shared_z80_putchar_textio
%import shared_z80_input_textio

txt {
%option no_symbol_prefixing, ignore_unused

    const ubyte DEFAULT_WIDTH = 32
    const ubyte DEFAULT_HEIGHT = 24

    const ubyte COLUMNS = DEFAULT_WIDTH
    const ubyte ROWS = DEFAULT_HEIGHT

    const uword SCREEN = $4000          ; the picture: 6144 bytes of pixels
    const uword COLORS = $5800          ; a byte for each cell: ink, paper * 8, 64 bright, 128 flashing

    ; the codes of getkey() and waitkey() for the keys that differ between the machines
    const ubyte KEY_UP = 11             ; CAPS SHIFT and 7
    const ubyte KEY_DOWN = 10           ; CAPS SHIFT and 6
    const ubyte KEY_LEFT = 8            ; CAPS SHIFT and 5
    const ubyte KEY_RIGHT = 9           ; CAPS SHIFT and 8
    const ubyte KEY_ENTER = 13
    const ubyte KEY_ESC = 7             ; EDIT: CAPS SHIFT and 1
    const ubyte KEY_BACKSPACE = 12      ; DELETE: CAPS SHIFT and 0
    const ubyte KEY_BREAK = 254         ; (BREAK is CAPS SHIFT and SPACE: see zx.break_pressed())

sub width() -> ubyte {
    return DEFAULT_WIDTH
}

sub height() -> ubyte {
    return DEFAULT_HEIGHT
}

sub clear_screen() {
    ; ---- every cell blank, in the colours that are set; the cursor at the top left
    chrout(12)
}

sub home() {
    plot(0, 0)
}

sub plot(ubyte col, ubyte row) {
    if col < COLUMNS and row < ROWS {
        %asm {{
            ld  a,(_txt__plot__col)
            ld  (p8con_col),a
            ld  a,(_txt__plot__row)
            ld  (p8con_row),a
        }}
    }
}

sub column(ubyte col) {
    if col < COLUMNS {
        %asm {{
            ld  a,(_txt__column__col)
            ld  (p8con_col),a
        }}
    }
}

sub get_cursor() -> ubyte, ubyte {
    ; ---- the cursor's column and row
    return get_column(), get_row()
}

sub cursor_on() {
    ; ---- there is no cursor to show
}

sub cursor_off() {
}

sub get_column() -> ubyte {
    ubyte @shared value
    %asm {{
        ld  a,(p8con_col)
        ld  (_txt__get_column__value),a
    }}
    return value
}

sub get_row() -> ubyte {
    ubyte @shared value
    %asm {{
        ld  a,(p8con_row)
        ld  (_txt__get_row__value),a
    }}
    return value
}

sub setchr(ubyte col, ubyte row, ubyte char) {
    ; ---- the character in a cell, in the colours that are set; the cursor stays
    %asm {{
        ld  a,(_txt__setchr__col)
        ld  e,a
        ld  a,(_txt__setchr__row)
        ld  d,a
        ld  a,(_txt__setchr__char)
        call  p8con_draw
    }}
}

sub getchr(ubyte col, ubyte row) -> ubyte {
    ; ---- the character in a cell: the one of the font (32 to 127) whose picture is there, also
    ;      when it is inverted; 0 when the cell shows something else
    ubyte @shared char
    %asm {{
        ld  a,(_txt__getchr__col)
        ld  e,a
        ld  a,(_txt__getchr__row)
        ld  d,a
        call  p8con_cell
        ex  de,hl                   ; DE = the cell
        ld  hl,($5c36)
        inc  h                      ; HL = the picture of character 32
        ld  c,32
p8txt_getchr_next:
        push  hl
        push  de
        ld  a,(de)
        xor  (hl)
        jr  z,p8txt_getchr_as
        inc  a
        jr  nz,p8txt_getchr_no
        dec  a
p8txt_getchr_as:
        ld  b,a                     ; 0, or 255 for an inverted cell
        ld  a,8
p8txt_getchr_byte:
        push  af
        ld  a,(de)
        xor  (hl)
        cp  b
        jr  nz,p8txt_getchr_differ
        pop  af
        inc  hl
        inc  d
        dec  a
        jr  nz,p8txt_getchr_byte
        pop  de
        pop  hl
        ld  a,c
        jr  p8txt_getchr_end
p8txt_getchr_differ:
        pop  af
p8txt_getchr_no:
        pop  de
        pop  hl
        ld  a,l
        add  a,8
        ld  l,a
        jr  nc,p8txt_getchr_same
        inc  h
p8txt_getchr_same:
        inc  c
        bit  7,c
        jr  z,p8txt_getchr_next
        xor  a
p8txt_getchr_end:
        ld  (_txt__getchr__char),a
    }}
    return char
}

sub setclr(ubyte col, ubyte row, ubyte color) {
    ; ---- a cell's colours: ink, paper * 8, 64 for bright, 128 for flashing (see the zx module)
    @(COLORS + (row as uword) * DEFAULT_WIDTH + col) = color
}

sub getclr(ubyte col, ubyte row) -> ubyte {
    return @(COLORS + (row as uword) * DEFAULT_WIDTH + col)
}

sub setcc(ubyte col, ubyte row, ubyte char, ubyte color) {
    setchr(col, row, char)
    setclr(col, row, color)
}

sub color(ubyte txtcol) {
    ; ---- the ink of what is written from now on: 0 to 7 (black, blue, red, magenta, green, cyan,
    ;      yellow, white).  The paper and the rest stay: zx.attr() sets all of it.
    ubyte @shared value = txtcol & 7
    %asm {{
        ld  a,(p8con_attr)
        and  $f8
        ld  hl,_txt__color__value
        or  (hl)
        ld  (p8con_attr),a
    }}
}

sub rvs_on() {
    ; ---- characters are drawn with ink and paper exchanged
    %asm {{
        ld  a,255
        ld  (p8con_xor),a
    }}
}

sub rvs_off() {
    %asm {{
        xor  a
        ld  (p8con_xor),a
    }}
}

sub bell() {
    ; ---- a short tone from the speaker (the ROM's, which stops the interrupt for as long)
    %asm {{
        push  ix
        ld  hl,$0300
        ld  de,$0040
        call  $03b5
        pop  ix
        ld  iy,$5c3a
    }}
}

sub clear_screenchars(ubyte character) {
    ; ---- every cell this character, in the colours that are set
    ubyte col
    ubyte row
    for row in 0 to ROWS - 1 {
        for col in 0 to COLUMNS - 1
            setchr(col, row, character)
    }
}

sub fill_screen(ubyte character, ubyte color) {
    ; ---- every cell this character in these colours; what is written afterwards has the colours as before
    ubyte @shared value = color
    ubyte @shared saved
    %asm {{
        ld  a,(p8con_attr)
        ld  (_txt__fill_screen__saved),a
        ld  a,(_txt__fill_screen__value)
        ld  (p8con_attr),a
    }}
    clear_screenchars(character)
    %asm {{
        ld  a,(_txt__fill_screen__saved)
        ld  (p8con_attr),a
    }}
}

sub getkey() -> ubyte {
    ; ---- the key pressed, or 0 when there is none, without waiting
    %ir {{
        syscall 217 (): r99100.b
        returnr.b r99100.b
    }}
}

sub waitkey() -> ubyte {
    ; ---- wait for the next key and return it; it is not shown
    %ir {{
        syscall 218 (): r99100.b
        returnr.b r99100.b
    }}
}
}
