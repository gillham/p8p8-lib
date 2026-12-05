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
    extsub SDL_PollEvent(pointer event) -> long
    extsub SDL_WaitEventTimeout(pointer event, long timeout) -> long
    extsub SDL_GetTicks() -> long
    extsub SDL_Delay(long ms)
    extsub SDL_StartTextInput()
    extsub SDL_GetError() -> pointer
    extsub malloc(quad size) -> pointer
    extsub write(long descriptor, pointer data, quad count) -> quad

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
    long frame_at                   ; and when wait_frame() last came back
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
                                  width as long * scale_x, height as long * scale_y, SDL_WINDOW_SHOWN)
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
        SDL_StartTextInput()
        changed = true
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
        ; -- the window shows the picture as it is now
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
        if window != 0 {
            if changed
                present()
            events()
        }
        long passed = SDL_GetTicks() - frame_at
        if passed < 16
            SDL_Delay(16 - passed)
        frame_at = SDL_GetTicks()
        frame++
    }

    sub quit_requested() -> bool {
        ; -- was the window closed?  (Only with quit_exits false: otherwise that has ended the program.)
        return quit
    }

    sub ticks_ms() -> long {
        ; -- thousandths of a second since the program began, for measuring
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
        long stop_at = host.SDL_GetTicks() + (jiffies as long * 1000) / 60
        if host.window == 0 {
            host.SDL_Delay((jiffies as long * 1000) / 60)
            return
        }
        if host.changed
            host.present()
        while host.SDL_GetTicks() < stop_at {
            host.events()
            host.SDL_Delay(5)
        }
    }

    sub waitvsync() {
        ; --- the picture is shown and the next 60th of a second waited for: host.wait_frame()
        host.wait_frame()
    }
}
