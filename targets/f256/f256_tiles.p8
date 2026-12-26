; Tile maps and tile sets of the Foenix F256's video chip.
;
; A tile set is the pixels of up to 256 tiles of 8 by 8 or of 16 by 16, a byte a pixel
; (a number of a palette; 0 is see-through): 64 or 256 bytes a tile, one tile after the
; other (a picture 8 or 16 wide), or laid out as a square picture of 16 by 16 tiles.
; There are 8 tile sets.  A tile map is cells of two bytes, the tile's number and what
; it is drawn with (which tile set, which palette: attributes()), rows of `width` cells.
; There are 3 tile maps; each can be shown on one of the three layers
; (f256_video.layers), 40 by 30 cells of 8 by 8 fill the screen, or 20 by 15 of 16 by 16.
;
; Pixels and cells are in the machine's RAM beyond the program's 64 KB, and the chip
; takes them from there by their address, a long (xmem gives such memory out; on the
; f256flat target data in a bank of the program has such an address too):
;
;   long pixels = xmem.reserve("tiles", 64 * 16)        ; 16 tiles of 8 by 8
;   f256_tiles.tile(pixels, 3, &picture, true)          ; tile 3's 64 bytes from the program
;   f256_tiles.set(0, pixels, false)                    ; tile set 0
;   long cells = xmem.reserve("map", 64 * 32 * 2)
;   f256_tiles.map(0, cells, 64, 32, true)              ; tile map 0: 64 by 32 cells of 8 by 8
;   f256_tiles.clear(0, 0, f256_tiles.attributes(0, 0))
;   f256_tiles.cell(0, 10, 5, 3, f256_tiles.attributes(0, 0))
;   f256_tiles.scroll(0, 4, 0)                          ; in pixels
;   f256_video.enable(f256_video.GRAPHICS | f256_video.TILES)

%import syslib
%import f256_video
%import f256_pixels

f256_tiles {
    %option ignore_unused

    const uword MAPS_AT = $d200         ; 12 bytes each
    const uword SETS_AT = $d280         ; 4 bytes each

    long[3] map_cells                   ; where a map's cells are
    ubyte[3] map_width
    ubyte[3] map_height
    bool[3] map_small                   ; cells of 8 by 8
    ubyte[256] piece                    ; (128 cells at a time, for clear())

    ; what a cell is drawn with: the tile set (0 to 7) and the palette (0 to 3)
    sub attributes(ubyte tileset, ubyte clut) -> ubyte {
        return (tileset & 7) | ((clut & 3) << 3)
    }

    ; tile set 0 to 7: where its pixels are, and whether they are laid out as a square
    ; picture of 16 by 16 tiles (false: one tile after the other)
    sub set(ubyte number, long pixels, bool square) {
        uword at = SETS_AT + number * 4
        f256_video.page(0)
        @(at) = lsb(lsw(pixels))
        @(at + 1) = msb(lsw(pixels))
        @(at + 2) = lsb(msw(pixels))
        @(at + 3) = if square 8 else 0
        f256_video.page_back()
    }

    ; one tile's pixels (64 bytes when small, else 256) from the program's memory into a
    ; tile set that has one tile after the other
    sub tile(long pixels, ubyte number, uword source, bool small) {
        f256_pixels.start()
        if small
            f256_pixels.put(source, pixels + (number as uword) * 64, 64)
        else
            f256_pixels.put(source, pixels + mklong2(0, mkword(number, 0)), 256)
    }

    ; tile map 0 to 2: where its cells are, how many in a row and how many rows (up to
    ; 255 each), and whether a cell is 8 by 8 (false: 16 by 16).  It is shown from now on.
    sub map(ubyte number, long cells, ubyte width, ubyte height, bool small) {
        map_cells[number] = cells
        map_width[number] = width
        map_height[number] = height
        map_small[number] = small
        uword at = MAPS_AT + number * 12
        f256_video.page(0)
        @(at + 1) = lsb(lsw(cells))
        @(at + 2) = msb(lsw(cells))
        @(at + 3) = lsb(msw(cells))
        @(at + 4) = width
        @(at + 5) = 0
        @(at + 6) = height
        @(at + 7) = 0
        @(at + 8) = 0
        @(at + 9) = 0
        @(at + 10) = 0
        @(at + 11) = 0
        @(at) = if small %00010001 else %00000001
        f256_video.page_back()
        f256_pixels.start()
    }

    sub map_off(ubyte number) {
        f256_video.page(0)
        @(MAPS_AT + number * 12) = 0
        f256_video.page_back()
    }

    ; where a cell's two bytes are
    sub cell_address(ubyte number, ubyte x, ubyte y) -> long {
        uword index = (y as uword) * map_width[number] + x
        long place = index
        return map_cells[number] + (place << 1)
    }

    ; a cell: its tile and what it is drawn with
    sub cell(ubyte number, ubyte x, ubyte y, ubyte tile_number, ubyte drawn_with) {
        long at = cell_address(number, x, y)
        f256_pixels.set(at, tile_number)
        f256_pixels.set(at + 1, drawn_with)
    }

    ; the tile in a cell, and what it is drawn with in the upper byte
    sub cell_get(ubyte number, ubyte x, ubyte y) -> uword {
        long at = cell_address(number, x, y)
        return mkword(f256_pixels.get(at + 1), f256_pixels.get(at))
    }

    ; every cell of the map the same
    sub clear(ubyte number, ubyte tile_number, ubyte drawn_with) {
        ubyte i = 0
        repeat 128 {
            piece[i] = tile_number
            i++
            piece[i] = drawn_with
            i++
        }
        long at = map_cells[number]
        uword left = (map_width[number] as uword) * map_height[number]
        while left != 0 {
            uword now = 128
            if left < now
                now = left
            f256_pixels.put(&piece, at, now * 2)
            at += now * 2
            left -= now
        }
    }

    ; a row of cells from the program's memory: count tile numbers, all drawn the same
    sub row(ubyte number, ubyte x, ubyte y, uword tile_numbers, ubyte count, ubyte drawn_with) {
        long at = cell_address(number, x, y)
        ubyte i
        ubyte k = 0
        for i in 0 to count - 1 {
            piece[k] = tile_numbers[i]
            k++
            piece[k] = drawn_with
            k++
            if k == 0 {
                ; (128 cells)
                f256_pixels.put(&piece, at, 256)
                at += 256
            }
        }
        if k != 0
            f256_pixels.put(&piece, at, k)
    }

    ; where the map's picture begins on the screen, in pixels: it moves up and to the
    ; left as the numbers grow
    sub scroll(ubyte number, uword x, uword y) {
        uword at = MAPS_AT + number * 12
        if map_small[number] {
            ; (cells of 8: three bits of pixels, then the cell from bit 4 on)
            x = ((x >> 3) << 4) | (x & 7)
            y = ((y >> 3) << 4) | (y & 7)
        }
        f256_video.page(0)
        @(at + 8) = lsb(x)
        @(at + 9) = msb(x)
        @(at + 10) = lsb(y)
        @(at + 11) = msb(y)
        f256_video.page_back()
    }
}
