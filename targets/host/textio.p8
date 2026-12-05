; Prog8 definitions for the Text I/O routines of the host library (see host.p8): a text screen in the host's
; window.  The screen is a grid of cells, a character and two colours each, drawn with an 8x8 font (host_font)
; into the host's picture; the character set is a page of 256 glyphs, CP437 unless the program chooses another.
; Keys come from the window.
;     p8c -target llvm64 -srcdirs <lib>/targets/host [-Xlink -L<where SDL2 is>] program.p8
; txt.print_f is not here: as on the other targets, it comes with the floats module.

%import conv
%import host
%import host_font

txt {
%option no_symbol_prefixing, ignore_unused

    alias print_u16 = print_uw
    alias print_i16 = print_w
    alias print_i32 = print_l
    alias print_uq = print_u64
    alias print_q = print_i64

    const ubyte DEFAULT_WIDTH = 80
    const ubyte DEFAULT_HEIGHT = 25
    const ubyte MAX_WIDTH = 80
    const ubyte MAX_HEIGHT = 50

    ; the codes of getkey() and waitkey() for the keys that differ between the machines
    const ubyte KEY_UP = 145
    const ubyte KEY_DOWN = 17
    const ubyte KEY_LEFT = 157
    const ubyte KEY_RIGHT = 29
    const ubyte KEY_ENTER = 13
    const ubyte KEY_ESC = 27
    const ubyte KEY_BACKSPACE = 8       ; also the delete key
    const ubyte KEY_BREAK = 3           ; Ctrl-C
    const ubyte KEY_TAB = 9

    ; the pages: the character sets a code of a cell is drawn from
    const ubyte PAGE_CP437 = 0
    const ubyte PAGE_ISO = 1

    ; the 16 colours as the palette has them at the start (the PC's)
    const ubyte COLOR_BLACK = 0
    const ubyte COLOR_BLUE = 1
    const ubyte COLOR_GREEN = 2
    const ubyte COLOR_CYAN = 3
    const ubyte COLOR_RED = 4
    const ubyte COLOR_MAGENTA = 5
    const ubyte COLOR_BROWN = 6
    const ubyte COLOR_LIGHT_GREY = 7
    const ubyte COLOR_DARK_GREY = 8
    const ubyte COLOR_LIGHT_BLUE = 9
    const ubyte COLOR_LIGHT_GREEN = 10
    const ubyte COLOR_LIGHT_CYAN = 11
    const ubyte COLOR_LIGHT_RED = 12
    const ubyte COLOR_LIGHT_MAGENTA = 13
    const ubyte COLOR_YELLOW = 14
    const ubyte COLOR_WHITE = 15

    ; ---- the screen ----
    ubyte columns = DEFAULT_WIDTH
    ubyte lines = DEFAULT_HEIGHT
    ubyte[MAX_WIDTH as uword * MAX_HEIGHT] chars
    ubyte[MAX_WIDTH as uword * MAX_HEIGHT] colors        ; the text colour in the low four bits, the background's above
    ubyte cursor_col
    ubyte cursor_row
    ubyte text_color = COLOR_LIGHT_GREY
    ubyte back_color = COLOR_BLACK
    bool reversed
    ^^ubyte glyphs = &host_font.cp437
    bool started                    ; the host's picture has the screen's size

    sub ready() {
        ; -- the window in the screen's size, at the first use of the screen
        if started
            return
        started = true
        ; (whole pixels of the same size: 80 columns are half as wide as they are high, as on the PC's screen)
        ubyte scale_x = 3
        ubyte scale_y = 3
        if columns > 40 {
            scale_x = 2
            scale_y = 2
            if lines <= 30
                scale_y = 4
        }
        host.size(columns as uword * 8, lines as uword * 8, scale_x, scale_y)
        host.ready()
        erase()
    }

    sub screen(ubyte new_columns, ubyte new_lines) {
        ; -- another size of the screen (at most 80 by 50), cleared; the window is made anew
        if new_columns == 0 or new_columns > MAX_WIDTH or new_lines == 0 or new_lines > MAX_HEIGHT
            return
        columns = new_columns
        lines = new_lines
        started = false
        ready()
    }

    sub title(str text) {
        ; -- the window's title: host.title()
        host.title(text)
    }

    sub page(ubyte number) {
        ; -- the character set that cells are drawn from, from now on and for what is on the screen already
        if number == PAGE_ISO
            glyphs = &host_font.iso
        else
            glyphs = &host_font.cp437
        redraw()
    }

    sub set_palette(ubyte index, long rgb) {
        ; -- one of the colours as $rrggbb: host.set_palette()
        host.set_palette(index, rgb)
    }

    sub draw(ubyte col, ubyte row) {
        ; -- a cell's 64 pixels from its character and colours
        uword at = row as uword * MAX_WIDTH + col
        ubyte ink = colors[at] & 15
        ubyte paper = colors[at] >> 4
        ^^ubyte glyph = glyphs + (chars[at] as uword) * 8
        ^^ubyte first = host.pixels + (row as long * 8 * columns + col) * 8
        ubyte y
        ubyte bits
        for y in 0 to 7 {
            bits = glyph[y]
            ^^ubyte p = first
            repeat 8 {
                if bits & $80 != 0
                    @(p) = ink
                else
                    @(p) = paper
                bits <<= 1
                p++
            }
            first += columns as uword * 8
        }
        host.changed = true
    }

    sub redraw() {
        if not started
            return
        ubyte col
        ubyte row
        for row in 0 to lines - 1 {
            for col in 0 to columns - 1
                draw(col, row)
        }
    }

    sub put(ubyte col, ubyte row, ubyte char, ubyte ink, ubyte paper) {
        if col >= columns or row >= lines
            return
        uword at = row as uword * MAX_WIDTH + col
        chars[at] = char
        colors[at] = (paper << 4) | (ink & 15)
        draw(col, row)
    }

    sub erase() {
        ubyte col
        ubyte row
        for row in 0 to lines - 1 {
            for col in 0 to columns - 1
                put(col, row, ' ', text_color, back_color)
        }
        cursor_col = 0
        cursor_row = 0
    }

    sub refresh() {
        ; -- what has changed is shown and the window's events are looked at: host.refresh()
        host.refresh()
    }

    sub typeahead(str text) {
        ; -- keys as if they had been typed: host.typeahead()
        host.typeahead(text)
    }

    ; ---- the size ----

    sub width() -> ubyte {
        return columns
    }

    sub height() -> ubyte {
        return lines
    }

    sub size() -> ubyte, ubyte {
        ; -- returns the text screen width and height (number of columns and rows)
        return columns, lines
    }

    sub size_changed() -> bool {
        ; -- the window's screen is as large as the program made it
        return false
    }

    ; ---- output ----

    sub clear_screen() {
        ready()
        erase()
    }

    sub cls() {
        clear_screen()
    }

    sub home() {
        cursor_col = 0
        cursor_row = 0
    }

    sub nl() {
        chrout('\n')
    }

    sub spc() {
        chrout(' ')
    }

    sub lowercase() {
        ; (the pages have both cases)
    }

    sub uppercase() {
    }

    sub iso() {
        page(PAGE_ISO)
    }

    sub iso_off() {
        page(PAGE_CP437)
    }

    sub rvs_on() {
        reversed = true
    }

    sub rvs_off() {
        reversed = false
    }

    sub color(ubyte txtcol) {
        ; ---- the text colour, 0 to 15
        text_color = txtcol & 15
    }

    sub color2(ubyte txtcol, ubyte bgcol) {
        ; ---- the text colour and the background's of what is printed from now on
        text_color = txtcol & 15
        back_color = bgcol & 15
    }

    sub scroll_up() {
        ; -- every line a line higher, the last one empty
        ubyte col
        ubyte row
        uword at
        if lines > 1 {
            for row in 0 to lines - 2 {
                for col in 0 to columns - 1 {
                    at = row as uword * MAX_WIDTH + col
                    chars[at] = chars[at + MAX_WIDTH]
                    colors[at] = colors[at + MAX_WIDTH]
                    draw(col, row)
                }
            }
        }
        for col in 0 to columns - 1
            put(col, lines - 1, ' ', text_color, back_color)
    }

    sub newline() {
        cursor_col = 0
        cursor_row++
        if cursor_row >= lines {
            scroll_up()
            cursor_row = lines - 1
        }
    }

    sub chrout(ubyte char) {
        ; ---- a character at the cursor, which moves on; 10 and 13 start a new line, 8 goes back one place, 7 is
        ;      the bell.  Every other code is drawn: setchr() draws these four as well.
        ready()
        when char {
            10, 13 -> newline()
            8 -> {
                if cursor_col != 0
                    cursor_col--
            }
            7 -> {
            }
            else -> {
                if reversed
                    put(cursor_col, cursor_row, char, back_color, text_color)
                else
                    put(cursor_col, cursor_row, char, text_color, back_color)
                cursor_col++
                if cursor_col >= columns
                    newline()
            }
        }
        refresh()
    }

    sub bell() {
    }

    sub print(str text) {
        ^^ubyte p = text
        while @(p) != 0 {
            chrout(@(p))
            p++
        }
    }

    sub print_ub0(ubyte value) {
        ; ---- print the ubyte in decimal form, with left padding 0s (3 positions total)
        print(conv.str_ub0(value))
    }

    sub print_ub(ubyte value) {
        ; ---- print the ubyte in decimal form, without left padding 0s
        print(conv.str_ub(value))
    }

    sub print_b(byte value) {
        ; ---- print the byte in decimal form, without left padding 0s
        print(conv.str_b(value))
    }

    sub print_bool(bool value) {
        print(conv.str_bool(value))
    }

    sub print_ubhex(ubyte value, bool prefix) {
        ; ---- print the ubyte in hex form
        if prefix
            chrout('$')
        print(conv.str_ubhex(value))
    }

    sub print_ubbin(ubyte value, bool prefix) {
        ; ---- print the ubyte in binary form
        if prefix
            chrout('%')
        print(conv.str_ubbin(value))
    }

    sub print_uwbin(uword value, bool prefix) {
        ; ---- print the uword in binary form
        if prefix
            chrout('%')
        print(conv.str_uwbin(value))
    }

    sub print_uwhex(uword value, bool prefix) {
        ; ---- print the uword in hexadecimal form (4 digits)
        if prefix
            chrout('$')
        print(conv.str_uwhex(value))
    }

    sub print_ulhex(long value, bool prefix) {
        ; ---- print the long in hexadecimal form (8 digits)
        if prefix
            chrout('$')
        print(conv.str_ulhex(value))
    }

    sub print_uqhex(uquad value) {
        ; ---- print the uquad in hexadecimal form (16 digits)
        print(conv.str_uqhex(value))
    }

    sub print_uqbin(uquad value) {
        ; ---- print the uquad in binary form (64 digits)
        print(conv.str_uqbin(value))
    }

    sub print_uw0(uword value) {
        ; ---- print the uword value in decimal form, with left padding 0s (5 positions total)
        print(conv.str_uw0(value))
    }

    sub print_uw(uword value) {
        ; ---- print the uword in decimal form, without left padding 0s
        print(conv.str_uw(value))
    }

    sub print_w(word value) {
        ; ---- print the (signed) word in decimal form, without left padding 0's
        print(conv.str_w(value))
    }

    sub print_l(long value) {
        ; ---- print the (signed) long in decimal form, without left padding 0's
        print(conv.str_l(value))
    }

    sub print_u32(long value) {
        ; ---- print the 32 bits of the long, read as an unsigned number, in decimal form
        print(conv.str_u32(value))
    }

    sub print_i64(quad value) {
        ; ---- print the (signed) quad in decimal form, without left padding 0's
        print(conv.str_i64(value))
    }

    sub print_u64(uquad value) {
        ; ---- print the uquad in decimal form, without left padding 0's
        print(conv.str_u64(value))
    }

    ; ---- the cursor and the cells ----

    sub column(ubyte col) {
        ; ---- move the cursor to the column (0 is the leftmost one) of the current line
        if col < columns
            cursor_col = col
    }

    sub get_column() -> ubyte {
        return cursor_col
    }

    sub get_row() -> ubyte {
        return cursor_row
    }

    sub plot(ubyte col, ubyte row) {
        ; ---- move the cursor to the column and row, both from 0
        if col < columns
            cursor_col = col
        if row < lines
            cursor_row = row
    }

    sub setchr(ubyte col, ubyte row, ubyte char) {
        ; ---- a character in a cell, which keeps its colours; the cursor stays
        ready()
        if col < columns and row < lines {
            uword at = row as uword * MAX_WIDTH + col
            chars[at] = char
            draw(col, row)
        }
    }

    sub getchr(ubyte col, ubyte row) -> ubyte {
        ; ---- the character in a cell
        if col >= columns or row >= lines
            return 0
        return chars[row as uword * MAX_WIDTH + col]
    }

    sub setclr(ubyte col, ubyte row, ubyte color) {
        ; ---- the text colour of a cell, which keeps its character and background
        ready()
        if col < columns and row < lines {
            uword at = row as uword * MAX_WIDTH + col
            colors[at] = (colors[at] & $f0) | (color & 15)
            draw(col, row)
        }
    }

    sub getclr(ubyte col, ubyte row) -> ubyte {
        ; ---- the text colour of a cell
        if col >= columns or row >= lines
            return 0
        return colors[row as uword * MAX_WIDTH + col] & 15
    }

    sub setbg(ubyte col, ubyte row, ubyte color) {
        ; ---- the background colour of a cell
        ready()
        if col < columns and row < lines {
            uword at = row as uword * MAX_WIDTH + col
            colors[at] = (colors[at] & $0f) | (color << 4)
            draw(col, row)
        }
    }

    sub setcc(ubyte col, ubyte row, ubyte char, ubyte color) {
        ; ---- a character and its text colour in a cell
        ready()
        if col < columns and row < lines {
            uword at = row as uword * MAX_WIDTH + col
            chars[at] = char
            colors[at] = (colors[at] & $f0) | (color & 15)
            draw(col, row)
        }
    }

    sub clear_screenchars(ubyte character) {
        ; ---- every cell gets the character and keeps its colours
        ready()
        ubyte col
        ubyte row
        for row in 0 to lines - 1 {
            for col in 0 to columns - 1
                setchr(col, row, character)
        }
    }

    sub fill_screen(ubyte character, ubyte color) {
        ; ---- every cell gets the character in the colour, on the background colour that is set
        ready()
        text_color = color & 15
        ubyte col
        ubyte row
        for row in 0 to lines - 1 {
            for col in 0 to columns - 1
                put(col, row, character, text_color, back_color)
        }
    }

    ; ---- keys ----

    sub getkey() -> ubyte {
        ; ---- the key pressed, or 0 when there is none, without waiting and without echo; see the KEY_ constants
        ready()
        return host.getkey()
    }

    sub waitkey() -> ubyte {
        ; ---- wait for a key and return it, as getkey() does
        ready()
        return host.waitkey()
    }

    sub chrin() -> ubyte {
        ; ---- wait for a key, show it and return it (13 for the enter key)
        ubyte key = waitkey()
        chrout(key)
        return key
    }

    sub eof() -> bool {
        ; ---- a window's keyboard has no end
        return false
    }

    sub input_line(str buffer, ubyte maxlength) -> ubyte {
        ; ---- read a line from the keyboard into the buffer, which needs room for maxlength chars and the
        ;      terminating 0 byte.  Returns the length.  The backspace key takes the last character away.
        ubyte count = 0
        ubyte key
        repeat {
            ; (the cursor: the cell the next character goes to, in reverse)
            put(cursor_col, cursor_row, ' ', back_color, text_color)
            key = waitkey()
            put(cursor_col, cursor_row, ' ', text_color, back_color)
            if key == KEY_ENTER
                break
            if key == KEY_BACKSPACE {
                if count != 0 and cursor_col != 0 {
                    count--
                    cursor_col--
                }
            }
            else if key >= ' ' and key != 127 and count < maxlength and cursor_col < columns - 1 {
                buffer[count] = key
                count++
                chrout(key)
            }
        }
        buffer[count] = 0
        newline()
        return count
    }

    sub input_chars(str buffer) -> ubyte {
        ; ---- Input a string (max. 80 chars) from the keyboard. Returns length of input.
        return input_line(buffer, 80)
    }

    sub readln() -> str {
        ; ---- read a line (max. 255 chars); the next readln() reuses the returned string
        ubyte[256] line
        void input_line(line, 255)
        return &line
    }

    sub prompt(str message) -> str {
        ; ---- print the message, and readln() the answer
        print(message)
        return readln()
    }

    sub save_bmp(str filename) -> bool {
        ; ---- the screen as it is, in a BMP file: host.save_bmp()
        ready()
        return host.save_bmp(filename)
    }

    ; ---- kept for programs that were written for a Commodore ----

    sub petscii2scr(ubyte petscii_char) -> ubyte {
        ; -- convert petscii character to screencode
        ubyte[8] offsets = [128, 0, 64, 32, 64, 192, 128, 128]
        return petscii_char ^ offsets[petscii_char >> 5]
    }

    sub petscii2scr_str(str petscii_string) {
        ; -- convert petscii string to screencodes string
        pointer temp = petscii_string
        while @(temp) != 0 {
            @(temp) = petscii2scr(@(temp))
            temp++
        }
    }
}
