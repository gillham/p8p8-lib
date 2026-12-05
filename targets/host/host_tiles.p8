; The host's picture as tiles: two layers of cells of 8 by 8 pixels over a backdrop colour (see docs/host_sdk.md).
; A cell has a tile and a colour.  A tile is 64 bytes, a byte a pixel:
;     0        nothing: the layer below shows, or the backdrop
;     255      the cell's colour (so one tile is drawn in any colour)
;     1..254   that palette entry, whatever the cell's colour
; Layer 0 is the one behind, layer 1 the one in front.  What is put is in the picture at once and
; on the screen when the frame is shown (host.wait_frame, host.present), so a turn of the game that
; erases and draws again is never seen half done.
;
;     host_tiles.init(40, 30)
;     host_tiles.load_1bpp(1, &shapes, 12)
;     host_tiles.put(1, x, y, 3, 14)
;     host.wait_frame()

%import host
%import host_font

host_tiles {
    %option ignore_unused

    const uword TILES = 1024            ; tile numbers 0 to 1023; tile 0 is empty until it is loaded
    const ubyte MAX_COLUMNS = 80
    const ubyte MAX_ROWS = 50
    const uword CELLS = MAX_COLUMNS as uword * MAX_ROWS

    ubyte columns
    ubyte rows
    ^^ubyte store                       ; the tiles' pixels, 64 bytes each
    uword[CELLS * 2] cell_tile          ; layer 0's cells, then layer 1's
    ubyte[CELLS * 2] cell_color
    ubyte backdrop_color
    bool shown = true
    uword font_first = TILES            ; where font() put the characters; TILES: not yet

    sub init(ubyte new_columns, ubyte new_rows) {
        ; -- a picture of this many cells (at most 80 by 50), all empty, and the window for it: three of
        ;    the screen's pixels for each of the picture's up to 40 columns, two beyond
        if new_columns == 0 or new_columns > MAX_COLUMNS or new_rows == 0 or new_rows > MAX_ROWS
            return
        columns = new_columns
        rows = new_rows
        if store == 0 {
            store = host.malloc(TILES as quad * 64)
            sys.memset(store, 64, 0)
            ^^ubyte rest = store + 64
            uword n
            for n in 1 to TILES - 1 {
                sys.memset(rest, 64, 0)
                rest += 64
            }
        }
        uword at
        for at in 0 to CELLS * 2 - 1 {
            cell_tile[at] = 0
            cell_color[at] = 0
        }
        ubyte scale = 3
        if columns > 40
            scale = 2
        host.size(columns as uword * 8, rows as uword * 8, scale, scale)
        host.ready()
        host.clear(backdrop_color)
    }

    sub load(uword first, ^^ubyte pixels, uword count) {
        ; -- tiles from 64 bytes each, a byte a pixel, the top row first; cells that show them are drawn again
        if store == 0 or first >= TILES
            return
        if count > TILES - first
            count = TILES - first
        ^^ubyte into = store + (first as long) * 64
        long bytes = count as long * 64
        while bytes != 0 {
            @(into) = @(pixels)
            into++
            pixels++
            bytes--
        }
        redraw()
    }

    sub load_1bpp(uword first, ^^ubyte bits, uword count) {
        ; -- tiles from 8 bytes each, a bit a pixel (the highest bit the leftmost): a set bit is 255, the
        ;    cell's colour, and a clear one nothing
        if store == 0 or first >= TILES
            return
        if count > TILES - first
            count = TILES - first
        ^^ubyte into = store + (first as long) * 64
        ubyte row
        ubyte line
        while count != 0 {
            for row in 0 to 7 {
                line = @(bits)
                bits++
                repeat 8 {
                    if line & $80 != 0
                        @(into) = 255
                    else
                        @(into) = 0
                    into++
                    line <<= 1
                }
            }
            count--
        }
        redraw()
    }

    sub font(uword first) {
        ; -- the library's 8 by 8 font as 256 tiles: the character with code c (CP437, which has ASCII
        ;    at 32 to 126) is tile first + c.  text() draws with them.
        if first > TILES - 256
            return
        font_first = first
        load_1bpp(first, &host_font.cp437, 256)
    }

    sub draw(ubyte x, ubyte y) {
        ; -- a cell's 64 pixels from its two layers and the backdrop
        if not shown
            return
        uword at = y as uword * MAX_COLUMNS + x
        ubyte back_color = cell_color[at]
        ubyte front_color = cell_color[at + CELLS]
        ^^ubyte back = store + (cell_tile[at] as long) * 64
        ^^ubyte front = store + (cell_tile[at + CELLS] as long) * 64
        ^^ubyte into = host.pixels + ((y as long) * 8 * host.width + (x as long) * 8)
        ubyte value
        ubyte k
        repeat 8 {
            for k in 0 to 7 {
                value = front[k]
                if value == 255
                    value = front_color
                else if value == 0 {
                    value = back[k]
                    if value == 255
                        value = back_color
                    else if value == 0
                        value = backdrop_color
                }
                into[k] = value
            }
            front += 8
            back += 8
            into += host.width
        }
        host.changed = true
    }

    sub redraw() {
        ; -- every cell again
        if columns == 0
            return
        ubyte x
        ubyte y
        for y in 0 to rows - 1 {
            for x in 0 to columns - 1
                draw(x, y)
        }
    }

    sub put(ubyte layer, ubyte x, ubyte y, uword tile, ubyte color) {
        ; -- a tile in a cell of layer 0 (behind) or 1 (in front), in a colour for its pixels of 255
        if x >= columns or y >= rows or tile >= TILES
            return
        uword at = y as uword * MAX_COLUMNS + x
        if layer != 0
            at += CELLS
        if cell_tile[at] != tile or cell_color[at] != color {
            cell_tile[at] = tile
            cell_color[at] = color
            draw(x, y)
        }
    }

    sub get(ubyte layer, ubyte x, ubyte y) -> uword {
        ; -- the tile in a cell
        if x >= columns or y >= rows
            return 0
        uword at = y as uword * MAX_COLUMNS + x
        if layer != 0
            at += CELLS
        return cell_tile[at]
    }

    sub get_color(ubyte layer, ubyte x, ubyte y) -> ubyte {
        ; -- the colour of a cell
        if x >= columns or y >= rows
            return 0
        uword at = y as uword * MAX_COLUMNS + x
        if layer != 0
            at += CELLS
        return cell_color[at]
    }

    sub fill(ubyte layer, ubyte x, ubyte y, ubyte w, ubyte h, uword tile, ubyte color) {
        ; -- a rectangle of cells with one tile
        ubyte across
        ubyte down
        if w == 0 or h == 0
            return
        for down in 0 to h - 1 {
            for across in 0 to w - 1
                put(layer, x + across, y + down, tile, color)
        }
    }

    sub clear(ubyte layer) {
        ; -- a layer's cells all empty
        if columns != 0
            fill(layer, 0, 0, columns, rows, 0, 0)
    }

    sub text(ubyte layer, ubyte x, ubyte y, ubyte color, str s) {
        ; -- a string from a cell on to the right, with the font's tiles (font(), which this does at the
        ;    top of the tiles when the program has not)
        if font_first == TILES
            font(TILES - 256)
        ubyte k = 0
        while s[k] != 0 {
            put(layer, x, y, font_first + s[k], color)
            x++
            k++
        }
    }

    sub visible(bool on) {
        ; -- off: the picture is the backdrop colour alone, whatever is put, until it is on again
        if on == shown
            return
        shown = on
        if on
            redraw()
        else
            host.clear(backdrop_color)
    }

    sub backdrop(ubyte color) {
        ; -- the colour where both layers have nothing
        if color != backdrop_color {
            backdrop_color = color
            if shown
                redraw()
            else
                host.clear(backdrop_color)
        }
    }
}
