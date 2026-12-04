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
;   mega65_sprites.check()                          ; once a frame: what touched since the last time
;   if mega65_sprites.hit(0) ...                    ; sprite 0 touched another sprite
;   if mega65_sprites.hit_background(0) ...         ; ... or the characters behind it
;   if mega65_sprites.touching(0, 3) ...            ; sprites 0 and 3 touched each other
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

    ; ---- collisions ----

    ubyte hit_sprites               ; check(): bit n is sprite n, which touched another sprite
    ubyte hit_backgrounds           ; ... which touched the characters

    ; Ask the picture chip which sprites have touched something since the last check():
    ; call it once a frame.  The chip notices a touch while it draws, where a pixel of
    ; one sprite lies on a pixel of another or of a character; transparent pixels do
    ; not count.
    sub check() {
        hit_sprites = c64.SPSPCL            ; (reading empties the chip's registers)
        hit_backgrounds = c64.SPBGCL
    }

    ; Did sprite n touch another sprite before the last check().
    sub hit(ubyte n) -> bool {
        return hit_sprites & (1 << n) != 0
    }

    ; Did sprite n touch the characters or tiles behind it before the last check().
    sub hit_background(ubyte n) -> bool {
        return hit_backgrounds & (1 << n) != 0
    }

    ; Did sprites a and b touch each other: the chip says only that each touched some
    ; sprite, so this also wants their rectangles to overlap where they are now.
    sub touching(ubyte a, ubyte b) -> bool {
        if not hit(a) or not hit(b)
            return false
        return overlap(a, b)
    }

    ; Do the rectangles of sprites a and b overlap, whatever is drawn in them (the
    ; chip is not asked: this works without check(), and for sprites that are hidden).
    sub overlap(ubyte a, ubyte b) -> bool {
        uword ax = left(a)
        uword ay = top(a)
        uword bx = left(b)
        uword by = top(b)
        return ax < bx + width(b) and bx < ax + width(a) and ay < by + tall(b) and by < ay + tall(a)
    }

    ; Where a sprite is and how large, as the chip's registers say.
    sub left(ubyte n) -> uword {
        ubyte bit = 1 << n
        uword x = @(&c64.SP0X + n * 2)
        if c64.MSIGX & bit != 0
            x += 256
        if mega65.SPRXSMSBS & bit != 0
            x += 512
        return x
    }

    sub top(ubyte n) -> uword {
        uword y = @(&c64.SP0Y + n * 2)
        if mega65.SPRYMSBS & (1 << n) != 0
            y += 256
        return y
    }

    sub width(ubyte n) -> uword {
        ubyte bit = 1 << n
        uword w = 24
        if mega65.SPRX64EN & bit != 0
            w = 64
        if mega65.SPR16EN & bit != 0
            w /= 4                          ; (half a byte a pixel)
        if c64.XXPAND & bit != 0
            w *= 2
        return w
    }

    sub tall(ubyte n) -> uword {
        ubyte bit = 1 << n
        uword h = 21
        if mega65.SPRHGTEN & bit != 0
            h = mega65.SPRHGHT
        if c64.YXPAND & bit != 0
            h *= 2
        return h
    }
}
