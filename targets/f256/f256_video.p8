; The Foenix F256's video chip (VICKY) beyond the text screen: what is shown, the three
; layers, the bitmaps, the colours and the border.  The tile maps and the sprites have
; modules of their own (f256_tiles, f256_sprites), and the library's graphics module
; draws into a bitmap with these.
;
; The picture is 320 by 240 pixels of a byte each (a pixel is two by two of the text
; screen's dots); a byte is one of 256 colours of a palette, and colour 0 of a layer is
; see-through.  There are four palettes (CLUT 0 to 3), each 256 colours of blue, green
; and red.
;
; What a bitmap, a tile set, a tile map or a sprite shows is in the machine's RAM, and
; VICKY takes it from there by its address: a long, the address in the RAM itself, as
; xmem gives it ($010000 is the first byte beyond the program's 64 KB).
;
; Three layers, layer 0 in front; each shows one bitmap (0 to 2) or one tile map (3
; values further on: TILEMAP0 to TILEMAP2).  Sprites have a layer number of their own.

%import syslib

f256_video {
    %option ignore_unused

    ; what is shown (show())
    const ubyte TEXT    = %00000001
    const ubyte OVERLAY = %00000010     ; the text over the picture: its background does not cover
    const ubyte GRAPHICS = %00000100    ; the layers and the sprites at all
    const ubyte BITMAPS = %00001000
    const ubyte TILES   = %00010000
    const ubyte SPRITES = %00100000
    const ubyte GAMMA   = %01000000

    ; what a layer shows (layers())
    const ubyte BITMAP0 = 0
    const ubyte BITMAP1 = 1
    const ubyte BITMAP2 = 2
    const ubyte TILEMAP0 = 4
    const ubyte TILEMAP1 = 5
    const ubyte TILEMAP2 = 6

    const uword WIDTH = 320
    const ubyte HEIGHT = 240

    const uword MASTER = $d000
    const uword LAYERS = $d002
    const uword BORDER = $d004
    const uword BACKGROUND = $d00d
    const uword BITMAPS_AT = $d100
    const uword CLUT_AT = $d000         ; in I/O page 1: four of 1024 bytes

    ubyte saved_io

    ; the registers are in I/O page 0, the palettes in page 1
    sub page(ubyte number) {
        saved_io = f256.io_ctrl
        f256.io_ctrl = (saved_io & %11111000) | number
    }

    sub page_back() {
        f256.io_ctrl = saved_io
    }

    ; what is shown: TEXT, GRAPHICS | BITMAPS | TILES | SPRITES, TEXT | OVERLAY | ...
    sub show(ubyte what) {
        page(0)
        @(MASTER) = what
        page_back()
    }

    sub shown() -> ubyte {
        page(0)
        ubyte what = @(MASTER)
        page_back()
        return what
    }

    ; more of it, and less
    sub enable(ubyte what) {
        page(0)
        @(MASTER) |= what
        page_back()
    }

    sub disable(ubyte what) {
        page(0)
        @(MASTER) &= ~what
        page_back()
    }

    ; what the three layers show, layer 0 in front
    sub layers(ubyte front, ubyte middle, ubyte back) {
        page(0)
        @(LAYERS) = (middle << 4) | front
        @(LAYERS + 1) = back
        page_back()
    }

    ; bitmap 0 to 2: its pixels (320 * 240 bytes at that address) and its palette
    sub bitmap(ubyte number, long pixels, ubyte clut) {
        uword at = BITMAPS_AT + number * 8
        page(0)
        @(at + 1) = lsb(lsw(pixels))
        @(at + 2) = msb(lsw(pixels))
        @(at + 3) = lsb(msw(pixels))
        @(at) = ((clut & 3) << 1) | 1
        page_back()
    }

    sub bitmap_off(ubyte number) {
        page(0)
        @(BITMAPS_AT + number * 8) = 0
        page_back()
    }

    ; a colour of a palette
    sub color(ubyte clut, ubyte index, ubyte red, ubyte green, ubyte blue) {
        uword at = CLUT_AT + (clut as uword) * 1024 + (index as uword) * 4
        page(1)
        @(at) = blue
        @(at + 1) = green
        @(at + 2) = red
        @(at + 3) = 0
        page_back()
    }

    ; count (0: 256) colours from an array of four bytes each (blue, green, red, 0), as
    ; the machine has them, from colour `first` on
    sub colors(ubyte clut, ubyte first, uword table, ubyte count) {
        uword at = CLUT_AT + (clut as uword) * 1024 + (first as uword) * 4
        uword bytes = (count as uword) * 4
        if count == 0
            bytes = 1024
        page(1)
        sys.memcopy(table, at, bytes)
        page_back()
    }

    ; A palette to begin with: colours 0 to 15 are the C64's sixteen, as the text
    ; screen has them (0 is see-through on a layer in front of another); 16 to 231 are
    ; six steps each of red, green and blue (16 + 36 * r + 6 * g + b); 232 to 255 are
    ; greys from dark to light.
    sub default_colors(ubyte clut) {
        ubyte i
        for i in 0 to 15
            color(clut, i, c64_colors[i * 3], c64_colors[i * 3 + 1], c64_colors[i * 3 + 2])
        ubyte r
        ubyte g
        ubyte b
        i = 16
        for r in 0 to 5 {
            for g in 0 to 5 {
                for b in 0 to 5 {
                    color(clut, i, r * 51, g * 51, b * 51)
                    i++
                }
            }
        }
        for r in 0 to 23 {
            color(clut, i, r * 10 + 8, r * 10 + 8, r * 10 + 8)
            i++
        }
    }

    ubyte[] c64_colors = [
        $00, $00, $00,  $ff, $ff, $ff,  $81, $33, $38,  $75, $ce, $c8,
        $8e, $3c, $97,  $56, $ac, $4d,  $2e, $2c, $9b,  $ed, $f1, $71,
        $8e, $50, $29,  $55, $38, $00,  $c4, $6c, $71,  $4a, $4a, $4a,
        $7b, $7b, $7b,  $a9, $ff, $9f,  $70, $6d, $eb,  $b2, $b2, $b2 ]

    ; the colour behind everything
    sub background(ubyte red, ubyte green, ubyte blue) {
        page(0)
        @(BACKGROUND) = blue
        @(BACKGROUND + 1) = green
        @(BACKGROUND + 2) = red
        page_back()
    }

    ; the border: its colour and how many dots of each side it covers (0, 0: none)
    sub border(ubyte red, ubyte green, ubyte blue, ubyte width, ubyte height) {
        page(0)
        @(BORDER + 1) = blue
        @(BORDER + 2) = green
        @(BORDER + 3) = red
        @(BORDER + 4) = width
        @(BORDER + 5) = height
        @(BORDER) = if width | height == 0 0 else 1
        page_back()
    }
}
