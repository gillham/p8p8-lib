; Text output and input for a program under Slate: the task's output and input
; (handles 1 and 0), which are the terminal's when the program is started there, and
; can be a pipe or a file.  The terminal takes an xterm's sequences; it has four shades
; and no colours.  ISO encoding; a line ends with a line feed.

%import syslib
%import conv
%import shared_slate_textio_functions

txt {

    %option no_symbol_prefixing, ignore_unused

const ubyte DEFAULT_WIDTH = 80
const ubyte DEFAULT_HEIGHT = 24

;extsub $FFD2 = chrout(ubyte character @ A)    ; for consistency. You can also use cbm.CHROUT directly ofcourse. Note: takes a PETSCII encoded character.

    ;alias chrout = cbm.CHROUT
asmsub chrout(ubyte character @ A) {
    %asm {{
        jmp cbm.CHROUT
    }}
}

sub clear_screen() {
    csi()
    chrout('H')
    csi()
    chrout('2')
    chrout('J')
}

sub cls() {
    clear_screen()
}

sub rvs_on() {
    csi()
    chrout('7')
    chrout('m')
}

sub rvs_off() {
    csi()
    chrout('2')
    chrout('7')
    chrout('m')
}

sub home() {
    csi()
    chrout('H')
}

sub nl() {
    chrout('\n')
}

sub spc() {
    chrout(' ')
}

sub bell() {
    chrout(7)
}

asmsub flush() clobbers(A,X,Y) {
    ; -- write what was printed so far.  (It is written by itself at the end of every
    ;    line, before input is read, while the program waits, and when it ends.)
    %asm {{
        jmp  p8_sys_startup.flush
    }}
}

; The screen is a terminal, or there is none: there is no screen memory to read or
; write, and the cursor's place is not known here.  So what the Commodore machines'
; textio has for that is not here (row, get_column, get_row, get_cursor, getchr, getclr,
; setclr, fill_screen, clear_screenchars, clear_screencolors, scroll_left/right/up/down).

sub csi() {
    chrout(27)
    chrout('[')
}

sub column(ubyte col) {
    ; ---- set the cursor on the given column (starting with 0) on the current line
    chrout(13)
    if col != 0 {
        csi()
        print(conv.str_ub(col))
        chrout('C')
    }
}

sub plot(ubyte col, ubyte row) {
    ; ---- set the cursor on the given column and row (both starting with 0)
    csi()
    print(conv.str_ub(row + 1))
    chrout(';')
    print(conv.str_ub(col + 1))
    chrout('H')
}

sub color(ubyte txtcol) {
    ; ---- the colour of the text that follows, as an xterm has them (0-7, 8-15 bright).
    ;      Slate's terminal shows none but "bright black" (8), as grey.
    csi()
    if txtcol & 8 != 0
        print(conv.str_ub(90 + (txtcol & 7)))
    else
        print(conv.str_ub(30 + (txtcol & 7)))
    chrout('m')
}

sub lowercase() {
    ; (one character set)
}

sub uppercase() {
}

sub setchr(ubyte col, ubyte row, ubyte character) {
    ; ---- a character at the given place; the cursor stays where it is
    chrout(27)
    chrout('7')
    plot(col, row)
    chrout(character)
    chrout(27)
    chrout('8')
}

sub setcc(ubyte col, ubyte row, ubyte character, ubyte charcolor) {
    ; ---- a character in a colour at the given place; the cursor and the colour of
    ;      what is written after it stay as they are
    chrout(27)
    chrout('7')
    plot(col, row)
    color(charcolor)
    chrout(character)
    chrout(27)
    chrout('8')
}

sub width() -> ubyte {
    ; -- the columns of Slate's terminal
    return DEFAULT_WIDTH
}

sub height() -> ubyte {
    ; -- its rows
    return DEFAULT_HEIGHT
}

asmsub waitkey() -> ubyte @A {
    %asm {{
        jmp  cbm.CHRIN          ; (waits in the system, and other programs run)
    }}
}
}
