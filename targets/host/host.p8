; The host as a machine for games: a window with a picture of palette colours, a clock of 60 frames a
; second, typed keys, a way to end.  The other modules of this directory draw into the picture: textio
; (a text screen), and more to come.  SDL2 makes the window; nothing of SDL shows in what a program calls.
; A program is built for the llvm64 target with this directory before the library's own:
;     p8c -target llvm64 -srcdirs <lib>/targets/host [-Xlink -L<where SDL2 is>] program.p8
; See docs/host_sdk.md.

%import fileio
%import strings
%link "SDL2"

host {
    %option ignore_unused

    const ubyte FPS = 60
    ubyte frame                     ; counts the frames of wait_frame(), and wraps

    ; the picture: a byte a pixel, an index into the palette; a row after the other
    const uword MAX_WIDTH = 640
    const uword MAX_HEIGHT = 400
    uword width = 640
    uword height = 200
    ubyte scale_x = 2               ; how many of the window's pixels one of the picture's is
    ubyte scale_y = 4
    ^^ubyte pixels
    bool changed                    ; the picture or the palette is not what the window shows
    long[256] palette               ; $ffrrggbb each; the first 16 are the PC's at the start
    long[16] first_colors = [$ff000000, $ff0000aa, $ff00aa00, $ff00aaaa, $ffaa0000, $ffaa00aa, $ffaa5500, $ffaaaaaa,
                             $ff555555, $ff5555ff, $ff55ff55, $ff55ffff, $ffff5555, $ffff55ff, $ffffff55, $ffffffff]

    bool full_screen                ; the picture fills the screen (fullscreen() sets it)
    bool quit                       ; the window was closed
    bool quit_exits = true          ; and that ends the program at once; false: the program asks quit_requested()

    ; ---- SDL2, what is used of it ----
    extsub SDL_Init(long flags) -> long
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
    extsub SDL_RenderSetLogicalSize(pointer renderer, long w, long h) -> long
    extsub SDL_RenderSetIntegerScale(pointer renderer, long enable) -> long
    extsub SDL_SetWindowFullscreen(pointer window, long flags) -> long
    extsub SDL_GetWindowFlags(pointer window) -> long
    extsub SDL_ShowCursor(long toggle) -> long
    extsub SDL_PollEvent(pointer event) -> long
    extsub SDL_WaitEventTimeout(pointer event, long timeout) -> long
    extsub SDL_GetTicks() -> long
    extsub SDL_GetPerformanceCounter() -> uquad
    extsub SDL_GetPerformanceFrequency() -> uquad
    extsub SDL_Delay(long ms)
    extsub SDL_StartTextInput()
    extsub SDL_GetError() -> pointer
    extsub malloc(quad size) -> pointer
    extsub write(long descriptor, pointer data, quad count) -> quad

    const long SDL_INIT_VIDEO = $20
    const long SDL_WINDOWPOS_CENTERED = $2fff0000
    const long SDL_WINDOW_SHOWN = 4
    const long SDL_WINDOW_RESIZABLE = $20
    const long SDL_WINDOW_FULLSCREEN = 1
    const long SDL_WINDOWEVENT = $200
    const long SDL_WINDOW_FULLSCREEN_DESKTOP = $1001
    const long SDL_RENDERER_ACCELERATED = 2
    const long SDL_RENDERER_PRESENTVSYNC = 4
    const long SDL_PIXELFORMAT_ARGB8888 = $16362004
    const long SDL_TEXTUREACCESS_STREAMING = 1
    const long SDL_QUIT = $100
    const long SDL_KEYDOWN = $300
    const long SDL_TEXTINPUT = $303
    ; (an event: its kind in the first four bytes; a key's code at 20, its modifiers at 24; typed text from 12)
    const ubyte EVENT_SIZE = 64

    ; the codes of typed keys that are not characters (those of the library's textio)
    const ubyte KEY_UP = 145
    const ubyte KEY_DOWN = 17
    const ubyte KEY_LEFT = 157
    const ubyte KEY_RIGHT = 29
    const ubyte KEY_ENTER = 13
    const ubyte KEY_ESC = 27
    const ubyte KEY_BACKSPACE = 8
    const ubyte KEY_BREAK = 3
    const ubyte KEY_TAB = 9

    pointer window
    pointer renderer
    pointer texture
    pointer shown                   ; the picture in the window's colours, four bytes a pixel
    bool vsynced                    ; showing waits for the display
    bool colors_set
    long shown_at                   ; SDL_GetTicks() when the window was last drawn
    uquad frame_due                 ; when the frame wait_frame() waits for begins, by SDL's fine clock
    uquad frame_step                ; a 60th of a second on that clock
    ubyte[EVENT_SIZE] event
    ubyte[64] keys                  ; typed and not yet read
    ubyte key_in
    ubyte key_out
    str window_title = "p8p8" + "\x00" * 60

    sub colors() {
        if not colors_set {
            colors_set = true
            ubyte k
            for k in 0 to 15
                palette[k] = first_colors[k]
            for k in 16 to 255
                palette[k] = $ff000000
        }
    }

    sub ready() {
        ; -- the window, made at the first use of the picture
        if window != 0
            return
        colors()
        if SDL_Init(SDL_INIT_VIDEO) != 0
            failed("SDL_Init")
        if pixels == 0 {
            pixels = malloc(MAX_WIDTH as quad * MAX_HEIGHT)
            shown = malloc(MAX_WIDTH as quad * MAX_HEIGHT * 4)
            sys.memset(pixels, MAX_WIDTH, 0)
            clear(0)
        }
        window = SDL_CreateWindow(window_title, SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
                                  width as long * scale_x, height as long * scale_y, SDL_WINDOW_SHOWN | SDL_WINDOW_RESIZABLE)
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
        texture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STREAMING, width as long, height as long)
        if texture == 0
            failed("SDL_CreateTexture")
        ; (whatever the window's size, the picture is shown enlarged by a whole number, in the
        ;  middle, with its own shape: that is what fills a screen without blurring it)
        void SDL_RenderSetLogicalSize(renderer, width as long * scale_x, height as long * scale_y)
        void SDL_RenderSetIntegerScale(renderer, 1)
        SDL_StartTextInput()
        changed = true
        if not full_asked {
            full_asked = true
            ^^ubyte wanted = getenv("P8P8_HOST_FULLSCREEN")
            if wanted != 0 and wanted[0] != 0 and wanted[0] != '0'
                full_screen = true
        }
        if full_screen
            apply_fullscreen()
    }

    bool full_asked
    ; The program's pulse, which host_audio's mixer watches: the first word changes whenever the
    ; program comes by, the second is set while it is away and knows it.
    long[2] pulse

    sub apply_fullscreen() {
        if window == 0 or scripted
            return
        ; (the system may take a second over it, in which the program does not run: the sound
        ;  is told, and fades until this is done)
        pulse[1] = 1
        SDL_Delay(15)
        if full_screen {
            void SDL_SetWindowFullscreen(window, SDL_WINDOW_FULLSCREEN_DESKTOP)
            void SDL_ShowCursor(0)
        }
        else {
            void SDL_SetWindowFullscreen(window, 0)
            void SDL_ShowCursor(1)
        }
        pulse[1] = 0
        pulse[0]++
        changed = true
    }

    sub fullscreen(bool on) {
        ; -- the picture on the whole screen, as large as whole pixels allow and black around it, or in
        ;    its window again.  The user changes it too: Alt and Enter (Command and Enter on a Mac's
        ;    keyboard), or F11; and P8P8_HOST_FULLSCREEN=1 in the environment starts a program so.
        full_asked = true
        if on != full_screen {
            full_screen = on
            apply_fullscreen()
        }
    }

    sub failed(str what) {
        ; (to the terminal the program was started from: there is no window to say it in)
        ^^ubyte text = SDL_GetError()
        void write(2, what, strings.length(what))
        void write(2, ": ", 2)
        void write(2, text, strings.length(text))
        void write(2, "\n", 1)
        sys.exit(1)
    }

    sub log(str message) {
        ; -- a line for the terminal the program was started from; nothing on the screen
        void write(2, message, strings.length(message))
        void write(2, "\n", 1)
    }

    sub size(uword new_width, uword new_height, ubyte new_scale_x, ubyte new_scale_y) {
        ; -- the picture's size in pixels (at most 640 by 400) and how large the window shows each;
        ;    the picture is cleared, and a window that is open is made anew
        if new_width == 0 or new_width > MAX_WIDTH or new_height == 0 or new_height > MAX_HEIGHT or new_scale_x == 0 or new_scale_y == 0
            return
        width = new_width
        height = new_height
        scale_x = new_scale_x
        scale_y = new_scale_y
        if window != 0 {
            SDL_DestroyTexture(texture)
            SDL_DestroyRenderer(renderer)
            SDL_DestroyWindow(window)
            window = 0
            ready()
        }
        if pixels != 0
            clear(0)
    }

    sub clear(ubyte color) {
        ; -- every pixel this colour
        if pixels != 0 {
            long n = width as long * height
            ^^ubyte p = pixels
            while n != 0 {
                @(p) = color
                p++
                n--
            }
            changed = true
        }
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

    sub set_palette(ubyte index, long rgb) {
        ; -- one of the 256 colours as $rrggbb; what is on the screen in that colour changes with it
        colors()
        palette[index] = rgb | $ff000000
        changed = true
    }

    sub load_palette(ubyte first, uword count, ^^ubyte rgb) {
        ; -- colours from a table of three bytes each: red, green, blue
        colors()
        uword index = first
        while count != 0 and index < 256 {
            long color = (rgb[0] as long << 16) | (rgb[1] as long << 8) | rgb[2]
            palette[index] = color | $ff000000
            rgb += 3
            index++
            count--
        }
        changed = true
    }

    sub present() {
        ; -- the window shows the picture as it is now.  (wait_frame() does this by itself: a game's
        ;    loop that calls both waits for the display twice a turn.)
        if not script_asked
            script_start()
        if scripted {
            ; (a run by a script shows nothing and takes no time)
            changed = false
            return
        }
        ready()
        long n = width as long * height
        ^^ubyte from = pixels
        pointer into = shown
        while n != 0 {
            pokel(into, palette[@(from)])
            from++
            into += 4
            n--
        }
        void SDL_UpdateTexture(texture, 0, shown, width as long * 4)
        void SDL_RenderClear(renderer)
        void SDL_RenderCopy(renderer, texture, 0, 0)
        SDL_RenderPresent(renderer)
        changed = false
        shown_at = SDL_GetTicks()
    }

    sub refresh() {
        ; -- what has changed is shown, at most 60 times a second, and the window's events are looked at:
        ;    a program that computes for long without waiting for a frame or a key calls this now and then
        if window == 0
            return
        if SDL_GetTicks() - shown_at >= 16 {
            if changed
                present()
            else
                shown_at = SDL_GetTicks()
            events()
        }
    }

    sub wait_frame() {
        ; -- the picture is shown if it changed, the window's events are looked at, and the next 60th of a
        ;    second is waited for: a game's loop calls this once a turn
        if not script_asked
            script_start()
        pulse[0]++
        if scripted {
            ; (a run by a script takes no time and shows nothing: see the end of this block)
            frame++
            frames_run++
            script_step()
            return
        }
        if window != 0 {
            if changed
                present()
            events()
        }
        ; The frames are a 60th of a second apart by a clock that runs on from frame to frame, so
        ; that what a wait sleeps too long is not added to every frame: the next deadline is the
        ; last one and a 60th, not now and a 60th.  A program that fell more than a few frames
        ; behind (it was stopped, or a frame took long) starts its clock anew instead of
        ; hurrying after it.
        uquad now = SDL_GetPerformanceCounter()
        if frame_step == 0
            frame_step = SDL_GetPerformanceFrequency() / 60
        if frame_due == 0 or now > frame_due + frame_step * 4
            frame_due = now
        frame_due += frame_step
        if now < frame_due {
            ; (the sleep is asked to end a little early, and the rest is waited for in small steps)
            long left = ((frame_due - now) * 1000 / (frame_step * 60)) as long
            if left > 2
                SDL_Delay(left - 2)
            while SDL_GetPerformanceCounter() < frame_due
                SDL_Delay(0)
        }
        frame++
    }

    sub quit_requested() -> bool {
        ; -- was the window closed?  (Only with quit_exits false: otherwise that has ended the program.)
        return quit
    }

    sub ticks_ms() -> long {
        ; -- thousandths of a second since the program began, for measuring
        if scripted
            return frames_run * 50 / 3
        return SDL_GetTicks()
    }

    ; ---- typed keys ----

    sub key_put(ubyte key) {
        ubyte next = (key_in + 1) & 63
        if next != key_out {
            keys[key_in] = key
            key_in = next
        }
    }

    sub key_take() -> ubyte {
        ; -- the next key that was typed, or 0
        if key_in == key_out
            return 0
        ubyte key = keys[key_out]
        key_out = (key_out + 1) & 63
        return key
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
        if kind == SDL_WINDOWEVENT {
            ; (the window was resized, uncovered or made the whole screen: it is drawn again)
            changed = true
            return
        }
        if kind == SDL_QUIT {
            quit = true
            if quit_exits
                sys.exit(0)
        }
        else if kind == SDL_TEXTINPUT {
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
            ; Alt or Command with Enter, and F11: the whole screen, or the window again
            if (sym == 13 and mods & $0f00 != 0) or sym == $40000044 {
                ; (as the window is now: its title bar's button may have changed it meanwhile)
                full_screen = SDL_GetWindowFlags(window) & SDL_WINDOW_FULLSCREEN != 0
                fullscreen(not full_screen)
                return
            }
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
        pulse[0]++
        while SDL_PollEvent(&event) != 0
            one_event()
    }

    sub getkey() -> ubyte {
        ; -- the key that was typed, or 0 when there is none, without waiting; the picture is shown first
        ready()
        if changed
            present()
        events()
        return key_take()
    }

    sub waitkey() -> ubyte {
        ; -- wait for a key and return it
        ready()
        repeat {
            if changed
                present()
            events()
            ubyte key = key_take()
            if key != 0
                return key
            if SDL_WaitEventTimeout(&event, 20) != 0
                one_event()
        }
    }

    ; ---- a run by a script, for tests ----
    ;
    ; With P8P8_HOST_SCRIPT in the environment naming a file, the program runs by that file and not
    ; by the clock: wait_frame() does not wait and shows nothing, pads are what the file says, and
    ; after every frame the bytes the file asks for are written to the file P8P8_HOST_LOG names.
    ; A line of the script:
    ;     anchor <address>                the address of host.frame as the program file has it (hex)
    ;     watch <address> ...             bytes to write after every frame, by such addresses
    ;     <frame> pad <n> <bits>          pad n holds these buttons (hex) from that frame on
    ;     <frame> poke <address> <byte>   a byte of the program's memory (hex)
    ;     <frame> end                     the log gets "crc <8 hex digits>" of the picture and its
    ;                                     palette, and the program ends
    ; Frames are counted in decimal from 1, the first wait_frame(); the lines are in their order.
    ; The addresses are those of the program file's symbols (nm): the anchor tells where the
    ; system has put the program this time.  Build the program with -O 0, so that every
    ; variable is in memory when it is looked at.

    extsub getenv(str name) -> pointer

    bool script_asked
    bool scripted
    long frames_run
    ^^ubyte script_at               ; the next line of the script
    pointer log_file
    uquad slide                     ; what is added to an address of the script
    uquad[64] watched
    ubyte watch_count
    uword[4] test_pads              ; host_input takes its pads from here in such a run

    sub script_start() {
        script_asked = true
        ^^ubyte name = getenv("P8P8_HOST_SCRIPT")
        if name == 0 or name[0] == 0
            return
        pointer file = fileio.open(name, "rb")
        if file == 0 {
            log("P8P8_HOST_SCRIPT: the file cannot be read")
            sys.exit(1)
        }
        ^^ubyte text = malloc(262144)
        long length = 0
        uword got
        repeat {
            got = fileio.read(file, text + length, 16384)
            length += got
            if got == 0 or length > 262144 - 16400
                break
        }
        void fileio.close(file)
        text[length] = 0
        script_at = text
        scripted = true
        name = getenv("P8P8_HOST_LOG")
        if name != 0 and name[0] != 0
            log_file = fileio.open(name, "wb")
        ; the lines before the first frame's
        repeat {
            skip_blank()
            if @(script_at) == 'a' {
                skip_word()
                slide = (&frame as uquad) - number(16)
            }
            else if @(script_at) == 'w' {
                skip_word()
                repeat {
                    while @(script_at) == ' '
                        script_at++
                    if @(script_at) < '0' or watch_count == 64
                        break
                    watched[watch_count] = number(16)
                    watch_count++
                }
            }
            else
                break
            next_line()
        }
    }

    sub skip_blank() {
        ; (to the next line that says something)
        while @(script_at) == ' ' or @(script_at) == 10 or @(script_at) == 13 or @(script_at) == '#' {
            if @(script_at) == '#'
                next_line()
            else
                script_at++
        }
    }

    sub skip_word() {
        while @(script_at) > ' '
            script_at++
    }

    sub next_line() {
        while @(script_at) != 0 and @(script_at) != 10
            script_at++
        if @(script_at) == 10
            script_at++
    }

    sub number(ubyte base) -> uquad {
        uquad value = 0
        ubyte digit
        while @(script_at) == ' '
            script_at++
        repeat {
            digit = @(script_at)
            if digit >= '0' and digit <= '9'
                digit -= '0'
            else if base == 16 and digit >= 'a' and digit <= 'f'
                digit -= 'a' - 10
            else if base == 16 and digit >= 'A' and digit <= 'F'
                digit -= 'A' - 10
            else
                break
            value = value * base + digit
            script_at++
        }
        return value
    }

    sub log_number(uquad value, ubyte digits) {
        ; (hex, this many digits)
        ubyte[17] text
        ubyte k = digits
        ubyte digit
        text[digits] = 0
        while k != 0 {
            k--
            digit = lsb(value) & 15
            if digit < 10
                text[k] = '0' + digit
            else
                text[k] = 'a' + digit - 10
            value >>= 4
        }
        void fileio.write(log_file, &text, digits)
    }

    sub log_byte(ubyte value) {
        ; (decimal, and a space)
        ubyte[5] text
        ubyte n = 0
        if value >= 100 {
            text[n] = '0' + value / 100
            n++
        }
        if value >= 10 {
            text[n] = '0' + (value / 10) % 10
            n++
        }
        text[n] = '0' + value % 10
        text[n + 1] = ' '
        void fileio.write(log_file, &text, n + 2)
    }

    sub picture_crc() -> uquad {
        ; -- the CRC-32 of the picture's pixels and then the palette, four bytes a colour, the low one first
        uquad crc = $ffffffff
        long n = width as long * height
        ^^ubyte from = pixels
        if pixels != 0 {
            while n != 0 {
                crc = crc_byte(crc, @(from))
                from++
                n--
            }
        }
        uword k
        for k in 0 to 255 {
            long color = palette[k]
            crc = crc_byte(crc, lsb(color))
            crc = crc_byte(crc, lsb(color >> 8))
            crc = crc_byte(crc, lsb(color >> 16))
            crc = crc_byte(crc, lsb(color >> 24))
        }
        return crc ^ $ffffffff
    }

    sub crc_byte(uquad crc, ubyte value) -> uquad {
        crc ^= value
        repeat 8 {
            if lsb(crc) & 1 != 0
                crc = (crc >> 1) ^ $edb88320
            else
                crc >>= 1
        }
        return crc
    }

    sub script_step() {
        ; -- the script's lines for this frame, then the watched bytes
        ubyte k
        ^^ubyte at
        repeat {
            skip_blank()
            if @(script_at) == 0
                break
            ^^ubyte line = script_at
            if number(10) > (frames_run as uquad) {
                script_at = line
                break
            }
            while @(script_at) == ' '
                script_at++
            if @(script_at) == 'p' and script_at[1] == 'a' {
                skip_word()
                k = lsb(number(16)) & 3
                test_pads[k] = lsw(number(16) as long)
            }
            else if @(script_at) == 'p' {
                skip_word()
                at = (number(16) + slide) as ^^ubyte
                @(at) = lsb(number(16))
            }
            else if @(script_at) == 'e' {
                if log_file != 0 {
                    void fileio.write(log_file, "crc ", 4)
                    log_number(picture_crc(), 8)
                    void fileio.write(log_file, "\n", 1)
                    void fileio.close(log_file)
                }
                sys.exit(0)
            }
            next_line()
        }
        if log_file != 0 {
            if watch_count != 0 {
                for k in 0 to watch_count - 1 {
                    at = (watched[k] + slide) as ^^ubyte
                    log_byte(@(at))
                }
            }
            void fileio.write(log_file, "\n", 1)
        }
    }

    ; ---- the picture as a file ----

    sub save_bmp(str filename) -> bool {
        ; ---- the picture as it is, a pixel of the file for each of its own, in a BMP file
        ready()
        long wide = width
        long high = height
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
        ubyte[MAX_WIDTH * 3] one
        long y = high
        long x
        long value
        uword k
        ; (a BMP has its last row first; a width that 4 divides needs no padding of its rows)
        while y != 0 {
            y--
            k = 0
            ^^ubyte row = pixels + y * wide
            for x in 0 to wide - 1 {
                value = palette[row[x]]
                one[k] = lsb(value)
                one[k + 1] = lsb(value >> 8)
                one[k + 2] = lsb(value >> 16)
                k += 3
            }
            void fileio.write(file, &one, row_bytes as uword)
        }
        return fileio.close(file)
    }
}

sys {
    %option merge

    ; The window is kept up to date while the program waits.
    sub wait(uword jiffies) {
        ; --- wait approximately the given number of jiffies (1/60th seconds)
        if not host.script_asked
            host.script_start()
        if host.scripted {
            repeat jiffies
                host.wait_frame()
            return
        }
        long stop_at = host.SDL_GetTicks() + (jiffies as long * 1000) / 60
        if host.window != 0 and host.changed
            host.present()
        while host.SDL_GetTicks() < stop_at {
            if host.window != 0
                host.events()
            else
                host.pulse[0]++
            host.SDL_Delay(5)
        }
    }

    sub waitvsync() {
        ; --- the picture is shown and the next 60th of a second waited for: host.wait_frame()
        host.wait_frame()
    }
}
