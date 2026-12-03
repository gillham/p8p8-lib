; A screen of tiles for the MEGA65: every cell shows one of up to 4096 tiles of 8 by 8
; pixels, each pixel a byte that chooses one of 256 colours (the VIC-IV's "full colour"
; characters), or a character of the ordinary font.  A cell can be flipped either way.
;
;   mega65_tiles.init(40, 25)                       ; 40 or 80 columns
;   mega65_tiles.load(0, &pictures, 12)             ; tiles 0 to 11: 64 bytes each
;   mega65_tiles.cell(10, 5, 3)                     ; tile 3 at column 10, row 5
;   mega65_tiles.attr(10, 5, mega65_tiles.FLIP_X, 0)
;   mega65_tiles.text(1, 0, sc:"score", 1)          ; (screen codes, as txt.setchr takes)
;   mega65_tiles.print(1, 1, "lives", 1)            ; (a string as it is)
;   mega65_tiles.number(8, 0, score, 6, sc:'0', 1)  ; 6 digits, zeros in front
;   mega65_tiles.done()                             ; the KERNAL's text screen again
;
; A pixel of 0 shows the background colour (c64.BGCOL0), a pixel of 255 the colour that
; attr() gave the cell; the others are colours of the palette (mega65_palette).
;
; While the tile screen is shown the KERNAL's own screen is not: txt.print and the
; others write where nobody looks.
;
; Where things are (chip RAM that the program itself does not use; a 80 by 50 text
; screen of the KERNAL's is in bank 4 as well, so not both at a time):

%import mega65_dma

mega65_tiles {
    %option no_symbol_prefixing, ignore_unused

    const long TILE_ADDRESS = $40000        ; the tiles' pixels: bank 4 (and on into bank 5)
    const uword FIRST_CHARACTER = TILE_ADDRESS / 64     ; (tile 0 is this character of the chip's)
    const long SCREEN_ADDRESS = $5e000      ; the cells: the end of bank 5
    const long COLOR_ADDRESS = $ff80000     ; the cells' other half: the colour RAM

    const ubyte FLIP_X = $40                ; attr(): left and right exchanged
    const ubyte FLIP_Y = $80                ; top and bottom exchanged

    ubyte columns                           ; of the map (the picture's, without a map)
    ubyte rows
    ubyte view                              ; the columns that are seen
    uword base_x                            ; where the picture's corner is without scrolling
    uword base_y
    ubyte base_rows                         ; the rows the chip draws
    ubyte[50] row_lo                        ; where each row starts, from the first cell on
    ubyte[50] row_hi
    ubyte[12] saved                         ; the picture chip's registers as the KERNAL had them

    ; Show a screen of columns by rows cells (40 or 80 columns, up to 25 rows), all of
    ; them blank.
    sub init(ubyte width, ubyte height) {
        init_map(width, width, height)
    }

    ; The same with a map that is larger than the picture: width cells are seen (40 or
    ; 80) of a map of map_width by map_height (up to 127 by 50, and 4096 cells in all),
    ; and scroll() says which part.  cell(), attr(), text() and the others take the
    ; map's columns and rows.
    sub init_map(ubyte width, ubyte map_width, ubyte map_height) {
        view = width
        columns = map_width
        rows = map_height
        uword start = 0
        ubyte i
        for i in 0 to 49 {
            row_lo[i] = lsb(start)
            row_hi[i] = msb(start)
            start += map_width * $0002
        }
        base_x = mkword(mega65.TEXTXPOSMSB & 15, mega65.TEXTXPOS)
        base_y = mkword(mega65.TEXTYPOSMSB & 15, mega65.TEXTYPOS)
        base_rows = mega65.DISPROWS
        saved[0] = c65.VIDMODE
        saved[1] = mega65.CHR16
        saved[2] = mega65.LINESTEPLSB
        saved[3] = mega65.LINESTEPMSB
        saved[4] = mega65.CHRCOUNT
        saved[5] = mega65.SCRNPTRLSB
        saved[6] = mega65.SCRNPTRMSB
        saved[7] = mega65.SCRNPTRBNK
        saved[8] = mega65.SCRNPTRMB
        saved[9] = mega65.COLPTRLSB
        saved[10] = mega65.COLPTRMSB
        saved[11] = mega65.SDBDRWDMSB
        clear()
        mega65.SDBDRWDMSB &= $7f            ; (or a write to a VIC-II register sets all of this again)
        if width > 40
            c65.VIDMODE |= $80
        else
            c65.VIDMODE &= $7f
        mega65.CHR16 |= %00000101           ; two bytes a cell; full colour for characters from 256 on
        mega65.LINESTEPLSB = map_width * 2
        mega65.LINESTEPMSB = 0
        mega65.CHRCOUNT = width
        mega65.SCRNPTRLSB = lsb(lsw(SCREEN_ADDRESS))
        mega65.SCRNPTRMSB = msb(lsw(SCREEN_ADDRESS))
        mega65.SCRNPTRBNK = lsb(msw(SCREEN_ADDRESS))
        mega65.SCRNPTRMB = (mega65.SCRNPTRMB & $f0) | (msb(msw(SCREEN_ADDRESS)) & 15)
        mega65.COLPTRLSB = 0
        mega65.COLPTRMSB = 0
    }

    ; The picture's top left corner is at pixel x, y of the map (a cell is 8 by 8).
    ; The map has to reach a cell beyond the picture to the right and below.
    sub scroll(uword x, uword y) {
        ubyte fine_x = lsb(x) & 7
        ubyte fine_y = lsb(y) & 7
        ubyte row = lsb(y >> 3)
        uword offset = mkword(row_hi[row], row_lo[row]) + (x >> 3) * 2
        uword screen = lsw(SCREEN_ADDRESS) + offset
        uword text_x = base_x - fine_x * (if view > 40 1 else 2)
        uword text_y = base_y - fine_y * 2
        ; (at the frame's end, or the picture tears)
        mega65.SCRNPTRLSB = lsb(screen)
        mega65.SCRNPTRMSB = msb(screen)
        mega65.COLPTRLSB = lsb(offset)
        mega65.COLPTRMSB = msb(offset)
        mega65.TEXTXPOS = lsb(text_x)
        mega65.TEXTXPOSMSB = (mega65.TEXTXPOSMSB & $f0) | msb(text_x)
        mega65.TEXTYPOS = lsb(text_y)
        mega65.TEXTYPOSMSB = (mega65.TEXTYPOSMSB & $f0) | msb(text_y)
        mega65.CHRCOUNT = if fine_x == 0 view else view + 1
        mega65.DISPROWS = if fine_y == 0 base_rows else base_rows + 1
    }

    ; Back to the screen the KERNAL writes.
    sub done() {
        mega65.TEXTXPOS = lsb(base_x)
        mega65.TEXTXPOSMSB = (mega65.TEXTXPOSMSB & $f0) | msb(base_x)
        mega65.TEXTYPOS = lsb(base_y)
        mega65.TEXTYPOSMSB = (mega65.TEXTYPOSMSB & $f0) | msb(base_y)
        mega65.DISPROWS = base_rows
        mega65.CHR16 = saved[1]
        mega65.LINESTEPLSB = saved[2]
        mega65.LINESTEPMSB = saved[3]
        mega65.CHRCOUNT = saved[4]
        mega65.SCRNPTRLSB = saved[5]
        mega65.SCRNPTRMSB = saved[6]
        mega65.SCRNPTRBNK = saved[7]
        mega65.SCRNPTRMB = saved[8]
        mega65.COLPTRLSB = saved[9]
        mega65.COLPTRMSB = saved[10]
        c65.VIDMODE = saved[0]
        mega65.SDBDRWDMSB = saved[11]
        ; (the colour RAM was the tiles' as well: the text's colours are gone)
        mega65_dma.plain()
        mega65_dma.fill(COLOR_ADDRESS, 4000, cbm.COLOR & 15)
    }

    ; Every cell a blank, in colour 1.
    sub clear() {
        uword count = columns as uword * rows
        mega65_dma.opaque()
        mega65_dma.steps($0100, $0200)
        mega65_dma.fill(SCREEN_ADDRESS, count, 32)
        mega65_dma.fill(SCREEN_ADDRESS + 1, count, 0)
        mega65_dma.fill(COLOR_ADDRESS, count, 0)
        mega65_dma.fill(COLOR_ADDRESS + 1, count, 1)
        mega65_dma.plain()
    }

    ; Every cell this tile, not flipped.
    sub fill(uword tile) {
        uword count = columns as uword * rows
        tile += FIRST_CHARACTER
        mega65_dma.opaque()
        mega65_dma.steps($0100, $0200)
        mega65_dma.fill(SCREEN_ADDRESS, count, lsb(tile))
        mega65_dma.fill(SCREEN_ADDRESS + 1, count, msb(tile))
        mega65_dma.fill(COLOR_ADDRESS, count, 0)
        mega65_dma.plain()
    }

    ; The pixels of count tiles, from tile number first on, out of the program's memory:
    ; 64 bytes each, row after row.
    sub load(uword first, uword data, uword count) {
        mega65_dma.plain()
        while count != 0 {
            ; (a job stays inside one bank of 1024 tiles, and counts to 65535)
            uword now = 1024 - (first & 1023)
            if now > count
                now = count
            if now > 512
                now = 512
            mega65_dma.copy(data, TILE_ADDRESS + (first as long) * 64, now * 64)
            data += now * 64
            first += now
            count -= now
        }
    }

    ; The same out of memory anywhere (the attic RAM, where a file was loaded).
    sub load_far(uword first, long data, uword count) {
        mega65_dma.plain()
        repeat count {
            mega65_dma.copy(data, TILE_ADDRESS + (first as long) * 64, 64)
            data += 64
            first++
        }
    }

    asmsub cell(ubyte column @X, ubyte row @Y, uword tile @R0) clobbers(A) {
        ; -- the cell shows this tile (its flips and colour stay as they are)
        %asm {{
            .cpu "45gs02"
            jsr  mega65_tiles.p8_at
            ldz  #0
            lda  cx16.r0
            sta  [P8ZP_SCRATCH_W1],z
            inz
            lda  cx16.r0+1
            clc
            adc  #>mega65_tiles.FIRST_CHARACTER
            sta  [P8ZP_SCRATCH_W1],z
            ldz  #0
            .cpu "default"
            rts
        }}
    }

    sub attr(ubyte column, ubyte row, ubyte flips, ubyte colour) {
        ; -- the cell's flips (FLIP_X, FLIP_Y, both or 0) and the colour of its pixels of 255
        %asm {{
            .cpu "45gs02"
            ldx  column
            ldy  row
            jsr  mega65_tiles.p8_at
            jsr  mega65_tiles.p8_colours
            ldz  #0
            lda  flips
            sta  [P8ZP_SCRATCH_W1],z
            inz
            lda  colour
            sta  [P8ZP_SCRATCH_W1],z
            ldz  #0
            .cpu "default"
            rts
        }}
    }

    sub char(ubyte column, ubyte row, ubyte character, ubyte colour) {
        ; -- the cell shows a character of the font (a screen code) in a colour
        %asm {{
            .cpu "45gs02"
            ldx  column
            ldy  row
            jsr  mega65_tiles.p8_at
            ldz  #0
            lda  character
            sta  [P8ZP_SCRATCH_W1],z
            inz
            lda  #0
            sta  [P8ZP_SCRATCH_W1],z
            jsr  mega65_tiles.p8_colours
            lda  colour
            sta  [P8ZP_SCRATCH_W1],z
            dez
            lda  #0
            sta  [P8ZP_SCRATCH_W1],z
            .cpu "default"
            rts
        }}
    }

    ; A string of screen codes (sc:"...") from the cell on, in a colour.
    sub text(ubyte column, ubyte row, str string, ubyte colour) {
        ubyte i = 0
        while string[i] != 0 and column < columns {
            char(column, row, string[i], colour)
            column++
            i++
        }
    }

    ; A string as the program has it ("..." without sc:, in PETSCII), from the cell on.
    sub print(ubyte column, ubyte row, str string, ubyte colour) {
        ubyte i = 0
        while string[i] != 0 and column < columns {
            char(column, row, screencode(string[i]), colour)
            column++
            i++
        }
    }

    ; The screen code of a PETSCII character: letters (capital or small: the font has
    ; the one kind), digits and signs.
    sub screencode(ubyte c) -> ubyte {
        if c >= $c1 and c <= $da
            return c - $c0
        if c >= $61 and c <= $7a
            return c - $60
        if c >= $c0
            return c & $7f
        if c >= $60
            return c - $20
        if c >= $40
            return c - $40
        return c
    }

    ; A number in a field of digits cells, its end at the field's right: fill is what
    ; the cells before it show (sc:'0' or sc:' ').  A number too long for the field
    ; loses its upper digits.
    sub number(ubyte column, ubyte row, uword value, ubyte digits, ubyte fill, ubyte colour) {
        ubyte place = digits
        bool first = true
        while place != 0 {
            place--
            if value != 0 or first
                char(column + place, row, sc:'0' + lsb(value % 10), colour)
            else
                char(column + place, row, fill, colour)
            value /= 10
            first = false
        }
    }

    asmsub cell_get(ubyte column @X, ubyte row @Y) -> uword @AY {
        ; -- the tile the cell shows (a character of the font: 65536 - FIRST_CHARACTER + its code)
        %asm {{
            .cpu "45gs02"
            jsr  mega65_tiles.p8_at
            ldz  #1
            lda  [P8ZP_SCRATCH_W1],z
            and  #$1f
            sec
            sbc  #>mega65_tiles.FIRST_CHARACTER
            tay
            dez
            lda  [P8ZP_SCRATCH_W1],z
            .cpu "default"
            rts
        }}
    }

    asmsub p8_at(ubyte column @X, ubyte row @Y) clobbers(A) {
        ; (a 32-bit pointer to the cell's two bytes in the four at P8ZP_SCRATCH_W1)
        %asm {{
            .cerror P8ZP_SCRATCH_W2 != P8ZP_SCRATCH_W1+2, "the two scratch words must be one after the other"
            txa
            asl  a
            clc
            adc  mega65_tiles.row_lo,y
            sta  _offset
            lda  mega65_tiles.row_hi,y
            adc  #0
            sta  _offset+1
            lda  _offset
            clc
            adc  #<mega65_tiles.SCREEN_ADDRESS
            sta  P8ZP_SCRATCH_W1
            lda  _offset+1
            adc  #>mega65_tiles.SCREEN_ADDRESS
            sta  P8ZP_SCRATCH_W1+1
            lda  #0
            adc  #`mega65_tiles.SCREEN_ADDRESS
            sta  P8ZP_SCRATCH_W1+2
            lda  #(mega65_tiles.SCREEN_ADDRESS >> 24)
            sta  P8ZP_SCRATCH_W1+3
            rts
            .section BSS
_offset     .word  ?
            .send BSS
            ; !notreached!
        }}
    }

    asmsub p8_colours() clobbers(A) {
        ; (the same for the two colour bytes of the cell p8_at was called for)
        %asm {{
            lda  mega65_tiles.p8_at._offset
            sta  P8ZP_SCRATCH_W1
            lda  mega65_tiles.p8_at._offset+1
            sta  P8ZP_SCRATCH_W1+1
            lda  #`mega65_tiles.COLOR_ADDRESS
            sta  P8ZP_SCRATCH_W1+2
            lda  #(mega65_tiles.COLOR_ADDRESS >> 24)
            sta  P8ZP_SCRATCH_W1+3
            rts
        }}
    }
}
