; Prog8 definitions for the Text I/O routines of the sdl library: a text screen in a window of its own, which SDL2
; makes.  The screen is a grid of cells, a character and two colours each, drawn with an 8x8 font (sdl_font);
; the character set is a page of 256 glyphs, CP437 unless the program chooses another.  Keys come from the window.
; A program is built for the llvm64 target with this directory before the library's own:
;     p8c -target llvm64 -srcdirs <lib>/targets/sdl [-Xlink -L<where SDL2 is>] program.p8
; txt.print_f is not here: as on the other targets, it comes with the floats module.

%import conv
%import fileio
%import strings
%import sdl_font
%link "SDL2"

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

    ; ---- SDL2, what is used of it ----
    extsub SDL_Init(long flags) -> long
    extsub SDL_Quit()
    extsub SDL_CreateWindow(str title, long x, long y, long w, long h, long flags) -> pointer
    extsub SDL_DestroyWindow(pointer window)
    extsub SDL_SetWindowTitle(pointer window, str title)
    extsub SDL_CreateRenderer(pointer window, long index, long flags) -> pointer
    extsub SDL_DestroyRenderer(pointer renderer)
    extsub SDL_CreateTexture(pointer renderer, long format, long access, long w, long h) -> pointer
    extsub SDL_DestroyTexture(pointer texture)
    extsub SDL_UpdateTexture(pointer texture, pointer rect, pointer pixels, long pitch) -> long
    extsub SDL_RenderClear(pointer renderer) -> long
    extsub SDL_RenderCopy(pointer renderer, pointer texture, pointer srcrect, pointer dstrect) -> long
    extsub SDL_RenderPresent(pointer renderer)
    extsub SDL_PollEvent(pointer event) -> long
    extsub SDL_WaitEventTimeout(pointer event, long timeout) -> long
    extsub SDL_GetTicks() -> long
    extsub SDL_Delay(long ms)
    extsub SDL_StartTextInput()
    extsub SDL_GetError() -> pointer
    extsub malloc(quad size) -> pointer

    const long SDL_INIT_VIDEO = $20
    const long SDL_WINDOWPOS_CENTERED = $2fff0000
    const long SDL_WINDOW_SHOWN = 4
    const long SDL_RENDERER_ACCELERATED = 2
    const long SDL_RENDERER_PRESENTVSYNC = 4
    const long SDL_PIXELFORMAT_ARGB8888 = $16362004
    const long SDL_TEXTUREACCESS_STREAMING = 1
    const long SDL_QUIT = $100
    const long SDL_KEYDOWN = $300
    const long SDL_TEXTINPUT = $303
    ; (an event: its kind in the first four bytes; a key's code at 20, its modifiers at 24; typed text from 12)
    const ubyte EVENT_SIZE = 64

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
    ^^ubyte glyphs = &sdl_font.cp437
    long[16] palette = [$ff000000, $ff0000aa, $ff00aa00, $ff00aaaa, $ffaa0000, $ffaa00aa, $ffaa5500, $ffaaaaaa,
                        $ff555555, $ff5555ff, $ff55ff55, $ff55ffff, $ffff5555, $ffff55ff, $ffffff55, $ffffffff]

    ; ---- the window ----
    pointer window
    pointer renderer
    pointer texture
    pointer pixels                  ; a row of the screen after the other, four bytes a pixel: $ffrrggbb
    bool changed                    ; the pixels are not what the window shows
    bool vsynced                    ; presenting waits for the display
    long shown_at                   ; SDL_GetTicks() when the window was last drawn
    ubyte[EVENT_SIZE] event
    ubyte[64] keys                  ; typed and not yet read
    ubyte key_in
    ubyte key_out
    str window_title = "p8p8" + "\x00" * 60

    sub ready() {
        ; -- the window, made at the first use of the screen
        if window != 0
            return
        if SDL_Init(SDL_INIT_VIDEO) != 0
            failed("SDL_Init")
        if pixels == 0
            pixels = malloc(MAX_WIDTH as quad * 8 * MAX_HEIGHT * 8 * 4)
        ; (whole pixels of the same size: 80 columns are half as wide as they are high, as on the PC's screen)
        long scale_x = 3
        long scale_y = 3
        if columns > 40 {
            scale_x = 2
            scale_y = 2
            if lines <= 30
                scale_y = 4
        }
        window = SDL_CreateWindow(window_title, SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
                                  columns as long * 8 * scale_x, lines as long * 8 * scale_y, SDL_WINDOW_SHOWN)
        if window == 0
            failed("SDL_CreateWindow")
        vsynced = true
        renderer = SDL_CreateRenderer(window, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC)
        if renderer == 0 {
            vsynced = false
            renderer = SDL_CreateRenderer(window, -1, 0)
        }
        if renderer == 0
            failed("SDL_CreateRenderer")
        texture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STREAMING,
                                    columns as long * 8, lines as long * 8)
        if texture == 0
            failed("SDL_CreateTexture")
        SDL_StartTextInput()
        erase()
    }

    extsub write(long descriptor, pointer data, quad count) -> quad

    sub failed(str what) {
        ; (to the terminal the program was started from: there is no window to say it in)
        ^^ubyte text = SDL_GetError()
        void write(2, what, strings.length(what))
        void write(2, ": ", 2)
        void write(2, text, strings.length(text))
        void write(2, "\n", 1)
        sys.exit(1)
    }

    sub screen(ubyte new_columns, ubyte new_lines) {
        ; -- another size of the screen (at most 80 by 50), cleared; the window is made anew
        if new_columns == 0 or new_columns > MAX_WIDTH or new_lines == 0 or new_lines > MAX_HEIGHT
            return
        if window != 0 {
            SDL_DestroyTexture(texture)
            SDL_DestroyRenderer(renderer)
            SDL_DestroyWindow(window)
            window = 0
        }
        columns = new_columns
        lines = new_lines
        ready()
    }

    sub title(str text) {
        ; -- the window's title (at most 63 characters)
        ubyte k = 0
        while text[k] != 0 and k < 63 {
            window_title[k] = text[k]
            k++
        }
        window_title[k] = 0
        if window != 0
            SDL_SetWindowTitle(window, window_title)
    }

    sub page(ubyte number) {
        ; -- the character set that cells are drawn from, from now on and for what is on the screen already
        if number == PAGE_ISO
            glyphs = &sdl_font.iso
        else
            glyphs = &sdl_font.cp437
        redraw()
    }

    sub set_palette(ubyte index, long rgb) {
        ; -- one of the 16 colours as $rrggbb, for what is on the screen already too
        palette[index & 15] = rgb | $ff000000
        redraw()
    }

    sub draw(ubyte col, ubyte row) {
        ; -- a cell's 64 pixels from its character and colours
        uword at = row as uword * MAX_WIDTH + col
        long ink = palette[colors[at] & 15]
        long paper = palette[colors[at] >> 4]
        ^^ubyte glyph = glyphs + (chars[at] as uword) * 8
        pointer first = pixels + (row as long * 8 * columns + col) * 32
        ubyte y
        ubyte bits
        for y in 0 to 7 {
            bits = glyph[y]
            pointer p = first
            repeat 8 {
                if bits & $80 != 0
                    pokel(p, ink)
                else
                    pokel(p, paper)
                bits <<= 1
                p += 4
            }
            first += columns as long * 32
        }
        changed = true
    }

    sub redraw() {
        if window == 0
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

    sub show() {
        ; -- the window is drawn from the pixels now
        ready()
        void SDL_UpdateTexture(texture, 0, pixels, columns as long * 32)
        void SDL_RenderClear(renderer)
        void SDL_RenderCopy(renderer, texture, 0, 0)
        SDL_RenderPresent(renderer)
        changed = false
        shown_at = SDL_GetTicks()
    }

    sub refresh() {
        ; -- what has changed is shown, at most 60 times a second, and the window's events are looked at:
        ;    a program that computes for long without printing or reading keys calls this now and then
        if window == 0
            return
        if SDL_GetTicks() - shown_at >= 16 {
            if changed
                show()
            else
                shown_at = SDL_GetTicks()
            events()
        }
    }

    sub key_put(ubyte key) {
        ubyte next = (key_in + 1) & 63
        if next != key_out {
            keys[key_in] = key
            key_in = next
        }
    }

    sub typeahead(str text) {
        ; -- keys as if they had been typed (a test's, or an answer given ahead)
        ubyte k = 0
        while text[k] != 0 {
            key_put(text[k])
            k++
        }
    }

    sub one_event() {
        ; -- what the event in the buffer means
        long kind = peekl(&event)
        if kind == SDL_QUIT
            sys.exit(0)
        if kind == SDL_TEXTINPUT {
            ; (the keys of ASCII; a letter beyond it arrives as two bytes of UTF-8, of which Latin-1 is taken)
            ubyte first = event[12]
            if first >= ' ' and first < 127
                key_put(first)
            else if first == $c2 or first == $c3
                key_put((event[13] & $3f) | ((first & 3) << 6))
        }
        else if kind == SDL_KEYDOWN {
            long sym = peekl(&event + 20)
            uword mods = peekw(&event + 24)
            when sym {
                13, $40000058 -> key_put(KEY_ENTER)
                27 -> key_put(KEY_ESC)
                8, 127 -> key_put(KEY_BACKSPACE)
                9 -> key_put(KEY_TAB)
                $4000004f -> key_put(KEY_RIGHT)
                $40000050 -> key_put(KEY_LEFT)
                $40000051 -> key_put(KEY_DOWN)
                $40000052 -> key_put(KEY_UP)
                'c' -> {
                    if mods & $00c0 != 0
                        key_put(KEY_BREAK)
                }
                else -> {
                }
            }
        }
    }

    sub events() {
        while SDL_PollEvent(&event) != 0
            one_event()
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

    sub key_take() -> ubyte {
        if key_in == key_out
            return 0
        ubyte key = keys[key_out]
        key_out = (key_out + 1) & 63
        return key
    }

    sub getkey() -> ubyte {
        ; ---- the key pressed, or 0 when there is none, without waiting and without echo; see the KEY_ constants
        ready()
        if changed
            show()
        events()
        return key_take()
    }

    sub waitkey() -> ubyte {
        ; ---- wait for a key and return it, as getkey() does
        ready()
        repeat {
            if changed
                show()
            events()
            ubyte key = key_take()
            if key != 0
                return key
            if SDL_WaitEventTimeout(&event, 20) != 0
                one_event()
        }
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

    ; ---- the picture ----

    sub save_bmp(str filename) -> bool {
        ; ---- the screen as it is, a pixel of the picture for each of its own, in a BMP file
        ready()
        long wide = columns as long * 8
        long high = lines as long * 8
        long row_bytes = wide * 3
        pointer file = fileio.open(filename, "wb")
        if file == 0
            return false
        ubyte[54] header
        sys.memset(&header, 54, 0)
        header[0] = 'B'
        header[1] = 'M'
        pokel(&header + 2, 54 + row_bytes * high)
        header[10] = 54
        header[14] = 40
        pokel(&header + 18, wide)
        pokel(&header + 22, high)
        header[26] = 1
        header[28] = 24
        pokel(&header + 34, row_bytes * high)
        void fileio.write(file, &header, 54)
        ubyte[MAX_WIDTH as uword * 24] one
        long y = high
        long x
        long value
        uword k
        ; (a BMP has its last row first; 640 pixels of three bytes need no padding to four, nor do 8 a column)
        while y != 0 {
            y--
            k = 0
            for x in 0 to wide - 1 {
                value = peekl(pixels + (y * wide + x) * 4)
                one[k] = lsb(value)
                one[k + 1] = lsb(value >> 8)
                one[k + 2] = lsb(value >> 16)
                k += 3
            }
            void fileio.write(file, &one, row_bytes as uword)
        }
        return fileio.close(file)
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

sys {
    %option merge

    ; The window is kept up to date while the program waits.
    sub wait(uword jiffies) {
        ; --- wait approximately the given number of jiffies (1/60th seconds)
        long stop_at = txt.SDL_GetTicks() + (jiffies as long * 1000) / 60
        if txt.window == 0 {
            txt.SDL_Delay((jiffies as long * 1000) / 60)
            return
        }
        if txt.changed
            txt.show()
        while txt.SDL_GetTicks() < stop_at {
            txt.events()
            txt.SDL_Delay(5)
        }
    }

    sub waitvsync() {
        ; --- the screen is shown, which waits for the display where the window can; a 60th of a second otherwise
        if txt.window == 0 {
            txt.SDL_Delay(16)
            return
        }
        long before = txt.SDL_GetTicks()
        txt.show()
        txt.events()
        if not txt.vsynced {
            long spent = txt.SDL_GetTicks() - before
            if spent < 16
                txt.SDL_Delay(16 - spent)
        }
    }
}
