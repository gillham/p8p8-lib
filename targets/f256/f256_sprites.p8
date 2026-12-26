; The sprites of the Foenix F256's video chip: 64 of them, and 64 more with a "2x" core
; (sprites 64 to 127; count() says how many there are), each a square of 8, 16, 24 or
; 32 pixels, a byte a pixel (a number of a palette; 0 is see-through).
;
; A sprite's pixels are in the machine's RAM beyond the program's 64 KB, and the chip
; takes them from there by their address, a long (xmem gives such memory out; on the
; f256flat target data in a bank of the program has such an address too).  Several
; sprites may show the same pixels.
;
;   long pixels = xmem.reserve("ship", 256)
;   f256_sprites.pixels(pixels, &picture, 256)          ; from the program's memory
;   f256_sprites.define(0, pixels, f256_sprites.SIZE16, 0, 0)
;   f256_sprites.move(0, 100, 80)                       ; its top left corner, in pixels of the screen
;   f256_sprites.show(0)
;   f256_video.enable(f256_video.GRAPHICS | f256_video.SPRITES)
;
; A sprite's layer (0 to 3) says where it is among the three layers of bitmaps and tile
; maps: 0 is in front of all of them.  Where sprites overlap, the lower number is in
; front.  A position may be outside of the screen: (-32, -32) is wholly off at the top
; left, and so a sprite can leave the screen smoothly.

%import syslib
%import f256_video
%import f256_pixels

f256_sprites {
    %option ignore_unused

    const ubyte SIZE32 = 0
    const ubyte SIZE24 = 1
    const ubyte SIZE16 = 2
    const ubyte SIZE8 = 3

    const ubyte COUNT = 128
    const uword SPRITES_AT = $d900      ; 8 bytes each; the second 64 are there instead of
                                        ; the first while bit 6 of $01 is set (a 2x core)
    const word OFFSET = 32              ; the chip's position of the screen's top left corner

    ubyte[COUNT] control                ; (the chip's registers cannot be read)
    ubyte have = 0                      ; how many sprites the machine has, once asked

    ; 64, or 128 with a 2x core
    sub count() -> ubyte {
        if have == 0 {
            have = 64
            if f256.is_2x()
                have = 128
        }
        return have
    }

    ; a sprite's registers are there from now on (until f256_video.page_back());
    ; 0 for a sprite that the machine does not have
    sub registers(ubyte number) -> uword {
        f256_video.page(0)
        if number >= 64 {
            if count() == 64
                return 0
            f256.io_ctrl |= %01000000
            number -= 64
        }
        else
            f256.io_ctrl &= %10111111
        return SPRITES_AT + (number as uword) * 8
    }

    ; count bytes of pixels from the program's memory to their place
    sub pixels(long address, uword source, uword count) {
        f256_pixels.start()
        f256_pixels.put(source, address, count)
    }

    ; a sprite: where its pixels are, its size, its layer and its palette.  It is not
    ; shown yet.
    sub define(ubyte number, long address, ubyte size, ubyte layer, ubyte clut) {
        control[number] = ((size & 3) << 5) | ((layer & 3) << 3) | ((clut & 3) << 1)
        uword at = registers(number)
        if at != 0 {
            @(at) = control[number]
            @(at + 1) = lsb(lsw(address))
            @(at + 2) = msb(lsw(address))
            @(at + 3) = lsb(msw(address))
        }
        f256_video.page_back()
    }

    ; other pixels for the same sprite (the next picture of a movement)
    sub picture(ubyte number, long address) {
        uword at = registers(number)
        if at != 0 {
            @(at + 1) = lsb(lsw(address))
            @(at + 2) = msb(lsw(address))
            @(at + 3) = lsb(msw(address))
        }
        f256_video.page_back()
    }

    ; where its top left corner is, in pixels of the screen (0, 0 is the screen's corner)
    sub move(ubyte number, word x, word y) {
        uword at = registers(number)
        x += OFFSET
        y += OFFSET
        if at != 0 {
            @(at + 4) = lsb(x)
            @(at + 5) = msb(x)
            @(at + 6) = lsb(y)
            @(at + 7) = msb(y)
        }
        f256_video.page_back()
    }

    sub show(ubyte number) {
        control[number] |= 1
        uword at = registers(number)
        if at != 0
            @(at) = control[number]
        f256_video.page_back()
    }

    sub hide(ubyte number) {
        control[number] &= %11111110
        uword at = registers(number)
        if at != 0
            @(at) = control[number]
        f256_video.page_back()
    }

    sub hide_all() {
        ubyte i
        for i in 0 to count() - 1
            hide(i)
    }
}
