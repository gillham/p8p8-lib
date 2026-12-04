; Prog8 definitions for the ZX Spectrum (the zxspectrum and zxspectrum128 targets of
; p8p8, whose zx modules import this one): the colours of
; the text and of the border, the speaker, the keys as the hardware has them, and the
; ROM's clock.

%option ignore_unused

zx {
%option no_symbol_prefixing, ignore_unused

    const ubyte BLACK = 0
    const ubyte BLUE = 1
    const ubyte RED = 2
    const ubyte MAGENTA = 3
    const ubyte GREEN = 4
    const ubyte CYAN = 5
    const ubyte YELLOW = 6
    const ubyte WHITE = 7

    const ubyte BRIGHT = 64             ; in a cell's colours
    const ubyte FLASH = 128

    const uword SCREEN = $4000          ; 6144 bytes of pixels: see pixel_address()
    const uword COLORS = $5800          ; 768 bytes, one for each cell of 8 by 8 pixels

    &uword CHARS = $5c36                ; the font's address less 256 (the ROM's: $3c00)
    &uword UDG = $5c7b                  ; the 21 user defined graphics (characters 144 to 164), 8 bytes each
    &uword FRAMES = $5c78               ; the ROM's clock: fifty a second
    &ubyte LAST_K = $5c08               ; the last key the ROM saw

    sub border(ubyte colour) {
        ; -- the border's colour, 0 to 7
        ubyte @shared value = colour & 7
        %asm {{
            ld  a,(_zx__border__value)
            out  ($fe),a
            rlca
            rlca
            rlca
            ld  ($5c48),a           ; BORDCR, so that the ROM's own sounds and BASIC keep it
        }}
    }

    sub attr(ubyte colours) {
        ; -- the colours of what txt writes from now on: ink + paper * 8 (+ BRIGHT, + FLASH)
        ubyte @shared value = colours
        %asm {{
            ld  a,(_zx__attr__value)
            ld  (p8con_attr),a
        }}
    }

    sub get_attr() -> ubyte {
        ubyte @shared value
        %asm {{
            ld  a,(p8con_attr)
            ld  (_zx__get_attr__value),a
        }}
        return value
    }

    sub ink(ubyte colour) {
        attr((get_attr() & $f8) | (colour & 7))
    }

    sub paper(ubyte colour) {
        attr((get_attr() & $c7) | ((colour & 7) << 3))
    }

    sub bright(bool on) {
        if on
            attr(get_attr() | BRIGHT)
        else
            attr(get_attr() & ~BRIGHT)
    }

    sub flash(bool on) {
        if on
            attr(get_attr() | FLASH)
        else
            attr(get_attr() & ~FLASH)
    }

    sub pixel_address(ubyte x, ubyte y) -> uword {
        ; -- where the byte with pixel x, y (0 to 255, 0 to 191 from the top) is; the pixel is
        ;    bit 7 - (x & 7) of it
        return mkword($40 | ((y >> 3) & $18) | (y & 7), ((y << 2) & $e0) | (x >> 3))
    }

    sub plot(ubyte x, ubyte y) {
        ; -- a pixel set to the ink's colour
        uword address = pixel_address(x, y)
        @(address) |= $80 >> (x & 7)
    }

    sub unplot(ubyte x, ubyte y) {
        uword address = pixel_address(x, y)
        @(address) &= ~($80 >> (x & 7))
    }

    sub point(ubyte x, ubyte y) -> bool {
        return (@(pixel_address(x, y)) & ($80 >> (x & 7))) != 0
    }

    sub beep(uword period, uword cycles) {
        ; -- a tone from the speaker, by the ROM: cycles periods of about (period * 4 + 30) * 2
        ;    clock ticks of 3.5 MHz each.  beep(note_period(440), 440) is a second of 440 Hz.
        ;    The interrupt is off for as long: the clock stands still.
        %asm {{
            push  ix
            ld  hl,(_zx__beep__period)
            ld  de,(_zx__beep__cycles)
            call  $03b5
            pop  ix
            ld  iy,$5c3a
        }}
    }

    sub note_period(uword hz) -> uword {
        ; -- what beep() takes for a pitch in Hz (27 Hz and more)
        return ((437500 / (hz as long)) as uword) - 30
    }

    sub key_row(ubyte row) -> ubyte {
        ; -- the five keys of a half row as bits that are 1 while a key is down, bit 0 the outer one:
        ;    0: CAPS SHIFT Z X C V    1: A S D F G    2: Q W E R T    3: 1 2 3 4 5
        ;    4: 0 9 8 7 6             5: P O I U Y    6: ENTER L K J H   7: SPACE SYMBOL SHIFT M N B
        ubyte @shared value = row & 7
        %asm {{
            ld  a,(_zx__key_row__value)
            ld  b,a
            inc  b
            ld  a,$7f
p8zx_key_row_next:
            rlca
            djnz  p8zx_key_row_next
            in  a,($fe)
            cpl
            and  $1f
            ld  (_zx__key_row__value),a
        }}
        return value
    }

    sub break_pressed() -> bool {
        ; -- CAPS SHIFT and SPACE are both down
        return (key_row(0) & 1) != 0 and (key_row(7) & 1) != 0
    }

    sub kempston() -> ubyte {
        ; -- a Kempston joystick: bit 0 right, 1 left, 2 down, 3 up, 4 fire.  Without the interface
        ;    the value is anything: ask the player first.
        ubyte @shared value
        %asm {{
            in  a,($1f)
            and  $1f
            ld  (_zx__kempston__value),a
        }}
        return value
    }

    sub wait_frame() {
        ; -- until the next interrupt: the start of the next picture
        %asm {{
            halt
        }}
    }
}
