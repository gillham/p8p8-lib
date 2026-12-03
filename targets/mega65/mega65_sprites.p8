; The MEGA65's eight sprites, with what the VIC-IV adds to the C64's: pictures anywhere
; in chip RAM, 16 colours, 16 or 64 pixels wide, any height.
;
;   mega65_sprites.init()
;   mega65_sprites.format(0, true, true, true)      ; sprite 0: 16 colours, 16 pixels wide, as high as height() says
;   mega65_sprites.height(16)
;   mega65_sprites.image(0, $41000)                 ; its pixels: 8 bytes a row, two pixels a byte
;   mega65_sprites.colour(0, 0)                     ; pixels of 0 are not drawn
;   mega65_sprites.move(0, 160, 120)
;   mega65_sprites.show(0)
;
; A sprite of 16 colours takes colours n*16 to n*16+15 of the sprites' palette
; (mega65_palette.sprites()), n being its number.  The C64's own registers (c64.SPENA,
; c64.SP0X ...) work beside these routines.

mega65_sprites {
    %option ignore_unused

    uword[8] @align64 @nosplit pointers     ; (the chip wants its list at a multiple of 16)

    ; Pictures by 16-bit pointers from the list above; every sprite off, of the C64's
    ; form, at 0, 0.
    sub init() {
        c64.SPENA = 0
        mega65.SPR16EN = 0
        mega65.SPRX64EN = 0
        mega65.SPRHGTEN = 0
        mega65.SPRHGHT = 21
        mega65.SPRXSMSBS = 0
        mega65.SPRYMSBS = 0
        mega65.SPRYSMSBS = 0
        c64.MSIGX = 0
        c64.XXPAND = 0
        c64.YXPAND = 0
        c64.SPMC = 0
        uword list = &pointers
        mega65.SPRPTRADRLSB = lsb(list)
        mega65.SPRPTRADRMSB = msb(list)
        mega65.SPRPTRBNK = $80              ; bank 0, two bytes a pointer
    }

    ; Where sprite n's pixels are: an address in chip RAM that is a multiple of 64.
    sub image(ubyte n, long address) {
        pointers[n] = (address >> 6) as uword
    }

    ; sixteen: 16 colours (half a byte a pixel) instead of 2.  wide: 64 bits in a row
    ; instead of 24 (16 pixels of 16 colours, or 64 of 2).  tall: as many rows as
    ; height() says instead of 21.
    sub format(ubyte n, bool sixteen, bool wide, bool tall) {
        ubyte bit = 1 << n
        mega65.SPR16EN &= ~bit
        mega65.SPRX64EN &= ~bit
        mega65.SPRHGTEN &= ~bit
        if sixteen
            mega65.SPR16EN |= bit
        if wide
            mega65.SPRX64EN |= bit
        if tall
            mega65.SPRHGTEN |= bit
    }

    ; The rows of every sprite that is "tall".
    sub height(ubyte rows) {
        mega65.SPRHGHT = rows
    }

    ; A sprite of 2 colours: its colour.  Of 16: the value whose pixels are not drawn.
    sub colour(ubyte n, ubyte value) {
        @(&c64.SP0COL + n) = value
    }

    ; The sprite's top left corner, in the C64's coordinates (24, 50 is the top left of
    ; a picture of 40 by 25 characters).
    sub move(ubyte n, uword x, uword y) {
        ubyte bit = 1 << n
        uword reg = &c64.SP0X + n * 2
        @(reg) = lsb(x)
        @(reg + 1) = lsb(y)
        if msb(x) & 1 != 0
            c64.MSIGX |= bit
        else
            c64.MSIGX &= ~bit
        if msb(x) & 2 != 0
            mega65.SPRXSMSBS |= bit
        else
            mega65.SPRXSMSBS &= ~bit
        if msb(y) & 1 != 0
            mega65.SPRYMSBS |= bit
        else
            mega65.SPRYMSBS &= ~bit
    }

    sub show(ubyte n) {
        c64.SPENA |= 1 << n
    }

    sub hide(ubyte n) {
        c64.SPENA &= ~(1 << n)
    }
}
