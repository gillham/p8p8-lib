; The Picocomputer 6502's video (the machine's manual, "VGA"): a canvas of one of six
; sizes, three planes on it from back to front, and on each plane a fill mode (the
; terminal, characters, tiles, a bitmap) and a sprite mode over it, each on a range of
; scanlines.  What a mode draws is in XRAM, with a small structure there that says where
; (its "config"): the program chooses the XRAM addresses of all of it.
;
;   void rp6502_vga.canvas(rp6502_vga.CANVAS_320X240)          ; blank: nothing shows yet
;   rp6502_xram.fill($0000, 0, 38400)                           ; the pixels, at XRAM $0000
;   rp6502_vga.bitmap_config($ff00, 320, 240, $0000, rp6502_vga.BUILTIN)
;   void rp6502_vga.bitmap(rp6502_vga.BPP4, $ff00, 0, 0, 0)     ; on plane 0, all scanlines
;   void rp6502_vga.terminal(1, 200, 240)                       ; the console's text below, on plane 1
;
; A config, a sprite array and a palette start at an even XRAM address.  A scanline
; range is its first line and one past its last; 0 for the last means the canvas's end.
; Every routine that programs the video is false when the machine refuses.
;
; Colours: 16 bits (color(), or RGB555 with bit 5 for "opaque").  With fewer bits a
; pixel, a pixel is a number in a palette: an array of such colours in XRAM, or BUILTIN
; for the machine's own (black and white for one bit, else the 256 colours of ANSI:
; 0-15 the usual sixteen with 0 transparent, 16-231 a cube of six levels each, 232-255
; grays).

%import syslib
%import rp6502_xram
%import math

rp6502_vga {
    %option no_symbol_prefixing, ignore_unused

    const ubyte CANVAS_CONSOLE = 0      ; the terminal alone, as at the program's start
    const ubyte CANVAS_320X240 = 1
    const ubyte CANVAS_320X180 = 2
    const ubyte CANVAS_640X480 = 3
    const ubyte CANVAS_640X360 = 4
    const ubyte CANVAS_320X200 = 5
    const ubyte CANVAS_640X400 = 6

    const uword BUILTIN = $ffff         ; the machine's own palette, or font

    ; bits a pixel, for the characters, the tiles, the bitmap and the plain sprites
    const ubyte BPP1 = 0
    const ubyte BPP2 = 1
    const ubyte BPP4 = 2
    const ubyte BPP8 = 3
    const ubyte BPP16 = 4               ; (characters and bitmaps)

    ; more options of the characters (mode 1)
    const ubyte CHARS_BPP4_REVERSED = 1 ; (the colour byte's halves the other way round)
    const ubyte CHARS_8X16 = $08        ; the tall font (else 8 by 8)

    ; more options of the tiles (mode 2)
    const uword TILES_16X16 = $0008     ; (else 8 by 8)
    const uword TILES_HDOUBLE = $2000   ; every pixel twice across
    const uword TILES_VDOUBLE = $4000   ; ... and down

    ; more options of the bitmap (mode 3)
    const ubyte BITMAP_REVERSE_BITS = $08   ; the leftmost pixel in a byte's lowest bits
    const ubyte BITMAP_HDOUBLE = $10
    const ubyte BITMAP_VDOUBLE = $20

    ; the size of the plain sprites (mode 5), with BPP1 to BPP8
    const ubyte SPRITES_8X8 = $00
    const ubyte SPRITES_16X16 = $08
    const ubyte SPRITES_32X32 = $10
    const ubyte SPRITES_64X64 = $18
    const ubyte SPRITES_128X128 = $20
    const ubyte SPRITES_256X256 = $28
    const ubyte SPRITES_512X512 = $30
    const ubyte SPRITES_CUSTOM = $38    ; each sprite with its own size and depth

    ; a custom sprite's attributes, with BPP1 to BPP8
    const ubyte SPRITE_HFLIP = $10
    const ubyte SPRITE_VFLIP = $20
    const ubyte SPRITE_HDOUBLE = $40
    const ubyte SPRITE_VDOUBLE = $80

    const ubyte SPRITES16_AFFINE = 1    ; (mode 4: each sprite with a transform)

    ; the bytes of an entry of a sprite array
    const ubyte SPRITE_SIZE = 8         ; a plain sprite, and a 16-bit one
    const ubyte CSPRITE_SIZE = 10       ; a custom sprite
    const ubyte ASPRITE_SIZE = 20       ; a 16-bit sprite with a transform

    ; ---- colours ----

    ; A colour of red, green and blue from 0 to 255, opaque.
    sub color(ubyte red, ubyte green, ubyte blue) -> uword {
        return mkword((blue & $f8) | (green >> 5), ((green & $38) << 3) | $20 | (red >> 3))
    }

    ; the number in the built-in palette of a colour of the cube: each level 0 to 5
    sub ansi_cube(ubyte red, ubyte green, ubyte blue) -> ubyte {
        return 16 + red * 36 + green * 6 + blue
    }

    ; a colour into a palette in XRAM
    sub palette_set(uword palette, ubyte index, uword colour) {
        rp6502_xram.poke16(palette + index * $0002, colour)
    }

    ; ---- the canvas ----

    ; Choose a canvas (CANVAS_...).  It is blank, with nothing on its scanlines.
    sub canvas(ubyte kind) -> bool {
        return rp6502_xram.xreg1(1, 0, 0, kind)
    }

    ; The console's text (mode 0) on a plane and a range of scanlines, which has to be
    ; a whole number of its rows (8 pixels on a canvas 320 wide, 16 on one 640 wide).
    ; There is one terminal: this moves it.
    sub terminal(ubyte plane, uword begin, uword end) -> bool {
        rp6502_xram.xreg_start(1, 0, 1)
        rp6502_xram.xreg_add(0)
        rp6502_xram.xreg_add(plane)
        rp6502_xram.xreg_add(begin)
        rp6502_xram.xreg_add(end)
        return rp6502_xram.xreg_go()
    }

    ; ---- the fill modes: characters, tiles, a bitmap ----

    ; Cells of text with their own colours (mode 1).  options: BPP1 (a cell is a glyph),
    ; BPP4 or CHARS_BPP4_REVERSED (glyph, colours), BPP8 (glyph, foreground, background),
    ; BPP16 (glyph, a free byte, two colours), with CHARS_8X16 for the tall font.
    ;
    ; The colour byte of a BPP4 cell has the background in its high half and the
    ; foreground in its low half; with CHARS_BPP4_REVERSED it is the other way round.
    ;
    ; A font of the program's own is in XRAM by rows, not by glyphs: 256 bytes with
    ; every glyph's top row, then 256 with the second, and so on (8 times 256 bytes,
    ; 16 times with CHARS_8X16).  Row r of glyph g is at font + r * 256 + g, its
    ; leftmost pixel in the highest bit.  font_glyph puts one glyph there.
    sub chars(ubyte options, uword config, ubyte plane, uword begin, uword end) -> bool {
        return fill_mode(1, options, config, plane, begin, end)
    }

    sub chars_config(uword config, uword columns, uword rows, uword cells, uword palette, uword font) {
        common(config, columns, rows, cells, palette)
        rp6502_xram.poke16(config + 14, font)
    }

    ; One glyph into a font in XRAM, from its rows top to bottom as a font usually has
    ; them (height: 8, or 16 for the tall font).
    sub font_glyph(uword font, ubyte glyph, uword rows, ubyte height) {
        uword at = font + glyph
        ubyte row
        for row in 0 to height - 1 {
            rp6502_xram.poke8(at, rows[row])
            at += 256
        }
    }

    ; A map of tiles (mode 2).  options: BPP1 to BPP8, with TILES_16X16, TILES_HDOUBLE,
    ; TILES_VDOUBLE.  The map is a byte a tile, row by row; the tiles are one after
    ; another, each row by row with the leftmost pixel in a byte's highest bits.
    sub tiles(uword options, uword config, ubyte plane, uword begin, uword end) -> bool {
        return fill_mode(2, options, config, plane, begin, end)
    }

    sub tiles_config(uword config, uword columns, uword rows, uword map, uword palette, uword images) {
        common(config, columns, rows, map, palette)
        rp6502_xram.poke16(config + 14, images)
    }

    ; A bitmap (mode 3).  options: BPP1 to BPP16, with BITMAP_REVERSE_BITS,
    ; BITMAP_HDOUBLE, BITMAP_VDOUBLE.  Row by row from the top, each row from a new byte.
    sub bitmap(ubyte options, uword config, ubyte plane, uword begin, uword end) -> bool {
        return fill_mode(3, options, config, plane, begin, end)
    }

    sub bitmap_config(uword config, uword width, uword height, uword pixels, uword palette) {
        common(config, width, height, pixels, palette)
    }

    ; Where the top left of a fill mode's picture is on the canvas (it may be
    ; negative): write it between frames to scroll.
    sub position(uword config, word x, word y) {
        rp6502_xram.poke16(config + 2, x as uword)
        rp6502_xram.poke16(config + 4, y as uword)
    }

    ; whether the picture repeats across and down
    sub wrap(uword config, bool across, bool down) {
        rp6502_xram.poke8(config, across as ubyte)
        rp6502_xram.poke8(config + 1, down as ubyte)
    }

    ; ---- sprites ----

    ; Sprites of 1 to 8 bits a pixel (mode 5) over a plane's fill: an array of count
    ; entries in XRAM.  options: BPP1 to BPP8 with a size (SPRITES_16X16 ...), or
    ; SPRITES_CUSTOM.  A later sprite covers the ones before it.
    sub sprites(ubyte options, uword array, uword count, ubyte plane, uword begin, uword end) -> bool {
        return sprite_mode(5, options, array, count, plane, begin, end)
    }

    ; Sprites of 16 bits a pixel (mode 4), square with sides of a power of two; with
    ; SPRITES16_AFFINE each has a transform.
    sub sprites16(ubyte options, uword array, uword count, ubyte plane, uword begin, uword end) -> bool {
        return sprite_mode(4, options, array, count, plane, begin, end)
    }

    ; An entry of a plain sprite array (SPRITE_SIZE bytes): where it is, its picture
    ; and its palette.
    sub sprite(uword array, uword index, word x, word y, uword image, uword palette) {
        uword at = array + index * SPRITE_SIZE
        rp6502_xram.poke16(at, x as uword)
        rp6502_xram.poke16(at + 2, y as uword)
        rp6502_xram.poke16(at + 4, image)
        rp6502_xram.poke16(at + 6, palette)
    }

    ; An entry of a custom sprite array (CSPRITE_SIZE bytes): also its width and height
    ; (4 to 64 in steps of 4) and its attributes (BPP1 to BPP8, SPRITE_HFLIP ...).
    sub csprite(uword array, uword index, word x, word y, uword image, uword palette, ubyte width, ubyte height, ubyte attributes) {
        uword at = array + index * CSPRITE_SIZE
        rp6502_xram.poke16(at, x as uword)
        rp6502_xram.poke16(at + 2, y as uword)
        rp6502_xram.poke16(at + 4, image)
        rp6502_xram.poke16(at + 6, palette)
        rp6502_xram.poke8(at + 8, ((width >> 2) - 1) | (((height >> 2) - 1) << 4))
        rp6502_xram.poke8(at + 9, attributes)
    }

    ; An entry of a 16-bit sprite array (SPRITE_SIZE bytes): its side is 2 to the
    ; power log_size (0 to 7).
    sub sprite16(uword array, uword index, word x, word y, uword image, ubyte log_size) {
        uword at = array + index * SPRITE_SIZE
        rp6502_xram.poke16(at, x as uword)
        rp6502_xram.poke16(at + 2, y as uword)
        rp6502_xram.poke16(at + 4, image)
        rp6502_xram.poke8(at + 6, log_size)
        rp6502_xram.poke8(at + 7, 0)
    }

    ; An entry of a 16-bit sprite array with transforms (SPRITES16_AFFINE; ASPRITE_SIZE
    ; bytes): as sprite16, drawn as it is until asprite_turn or asprite_transform says
    ; otherwise.  A sprite is drawn inside the square of its picture only: leave a
    ; margin of transparent pixels around what is turned or made larger.
    sub asprite(uword array, uword index, word x, word y, uword image, ubyte log_size) {
        uword at = array + index * ASPRITE_SIZE
        asprite_transform(array, index, 256, 0, 0, 0, 256, 0)
        rp6502_xram.poke16(at + 12, x as uword)
        rp6502_xram.poke16(at + 14, y as uword)
        rp6502_xram.poke16(at + 16, image)
        rp6502_xram.poke8(at + 18, log_size)
        rp6502_xram.poke8(at + 19, 0)
    }

    sub asprite_move(uword array, uword index, word x, word y) {
        uword at = array + index * ASPRITE_SIZE
        rp6502_xram.poke16(at + 12, x as uword)
        rp6502_xram.poke16(at + 14, y as uword)
    }

    ; The six numbers of a sprite's transform, each with 8 bits after the point (256 is
    ; 1): for a pixel at x, y of the sprite's square the picture's pixel at
    ; a00 * x + a01 * y + b0, a10 * x + a11 * y + b1 is drawn.
    sub asprite_transform(uword array, uword index, word a00, word a01, word b0, word a10, word a11, word b1) {
        uword at = array + index * ASPRITE_SIZE
        rp6502_xram.poke16(at, a00 as uword)
        rp6502_xram.poke16(at + 2, a01 as uword)
        rp6502_xram.poke16(at + 4, b0 as uword)
        rp6502_xram.poke16(at + 6, a10 as uword)
        rp6502_xram.poke16(at + 8, a11 as uword)
        rp6502_xram.poke16(at + 10, b1 as uword)
    }

    ; Turn a sprite about the middle of its picture and change its size: angle 0 to
    ; 255 for a full turn, and how many pixels of the picture go to one of the screen,
    ; with 8 bits after the point (256: as it is, 128: twice as large, 512: half).
    sub asprite_turn(uword array, uword index, ubyte log_size, ubyte angle, uword step) {
        long cosine = math.cos8(angle) as long
        long sine = math.sin8(angle) as long
        word a00 = lsw(cosine * step / 127) as word
        word a01 = lsw(sine * step / 127) as word
        word a10 = -a01
        word a11 = a00
        ; (the middle stays where it is)
        long half = 1
        if log_size != 0
            half = 1 << (log_size - 1)
        word b0 = lsw((half << 8) - (a00 as long) * half - (a01 as long) * half) as word
        word b1 = lsw((half << 8) - (a10 as long) * half - (a11 as long) * half) as word
        asprite_transform(array, index, a00, a01, b0, a10, a11, b1)
    }

    ; Move a sprite: entry_size is SPRITE_SIZE or CSPRITE_SIZE.  (Off the canvas to
    ; hide it.)
    sub sprite_move(uword array, uword index, ubyte entry_size, word x, word y) {
        uword at = array + index * entry_size
        rp6502_xram.poke16(at, x as uword)
        rp6502_xram.poke16(at + 2, y as uword)
    }

    ; The tablet's pointer from the program's own shapes: an array of custom sprites,
    ; or BUILTIN for the system's.
    sub pointer(uword array) -> bool {
        rp6502_xram.xreg_start(1, 0, 1)
        rp6502_xram.xreg_add(6)
        rp6502_xram.xreg_add(array)
        return rp6502_xram.xreg_go()
    }

    ; ---- inside ----

    sub fill_mode(ubyte mode, uword options, uword config, ubyte plane, uword begin, uword end) -> bool {
        rp6502_xram.xreg_start(1, 0, 1)
        rp6502_xram.xreg_add(mode)
        rp6502_xram.xreg_add(options)
        rp6502_xram.xreg_add(config)
        rp6502_xram.xreg_add(plane)
        rp6502_xram.xreg_add(begin)
        rp6502_xram.xreg_add(end)
        return rp6502_xram.xreg_go()
    }

    sub sprite_mode(ubyte mode, ubyte options, uword array, uword count, ubyte plane, uword begin, uword end) -> bool {
        rp6502_xram.xreg_start(1, 0, 1)
        rp6502_xram.xreg_add(mode)
        rp6502_xram.xreg_add(options)
        rp6502_xram.xreg_add(array)
        rp6502_xram.xreg_add(count)
        rp6502_xram.xreg_add(plane)
        rp6502_xram.xreg_add(begin)
        rp6502_xram.xreg_add(end)
        return rp6502_xram.xreg_go()
    }

    ; what the configs of the three fill modes share: no wrap, at 0, 0, the size, the
    ; data and the palette
    sub common(uword config, uword width, uword height, uword data, uword palette) {
        rp6502_xram.poke16(config, 0)
        rp6502_xram.poke16(config + 2, 0)
        rp6502_xram.poke16(config + 4, 0)
        rp6502_xram.poke16(config + 6, width)
        rp6502_xram.poke16(config + 8, height)
        rp6502_xram.poke16(config + 10, data)
        rp6502_xram.poke16(config + 12, palette)
    }
}
