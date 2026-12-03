; A picture of pixels for the MEGA65: every pixel a byte in memory, one of 256 colours,
; drawn into with the DMA controller: boxes, and rectangles copied out of a sheet of
; pictures with or without a colour that is left out.  Two pages: one is shown while the
; other is drawn, as on the GameTank.
;
;   mega65_fb.init(40, 25)                      ; 320 by 200 (characters: 8 pixels each way)
;   mega65_fb.clear(0)
;   mega65_fb.box(10, 10, 100, 50, 33)          ; x, y, width, height, colour
;   mega65_fb.sheet($8000000, 256)              ; pictures in the attic RAM, 256 bytes a row
;   mega65_fb.transparent(0)                    ; their pixels of 0 are left out
;   mega65_fb.sprite(150, 90, 16, 16, 32, 0)    ; to x, y: 16 by 16 from 32, 0 of the sheet
;   mega65_fb.flip_pages()                      ; show what was drawn, draw on the other one
;   mega65_fb.done()
;
; The machine has no picture of pixels with a byte each; it has characters of 8 by 8
; such pixels.  The screen is set up once with a character of its own in every cell,
; numbered down the columns, so that the characters' memory is the picture: a column of
; characters is 8 bytes wide and each row of pixels below is the next 8 bytes.
;
;   address of pixel x, y = page + (x / 8) * (rows * 64) + y * 8 + (x & 7)
;
; A pixel of 0 shows the background colour (c64.BGCOL0); the colours are the palette's
; (mega65_palette).  Nothing is clipped: what is drawn has to lie inside the picture.
; The cells are in bank 1 ($12000 on, where BASIC keeps its variables: they are gone
; after the program), the pixels in banks 4 and 5.

%import mega65_dma

mega65_fb {
    %option no_symbol_prefixing, ignore_unused

    const long PAGE0_ADDRESS = $40000       ; the pixels of the two pages
    const long PAGE1_ADDRESS = $50000
    const long CELLS0_ADDRESS = $12000      ; their cells
    const long CELLS1_ADDRESS = $12800
    const long COLOR_ADDRESS = $ff80000

    const ubyte MAX_JOBS = 32               ; the jobs of one list: wider things take several

    ubyte columns                           ; in characters
    ubyte rows
    uword width                             ; in pixels
    ubyte height
    uword column_bytes                      ; from a column of characters to the next
    ubyte shown                             ; the page that is seen: 0 or 1
    long draw_address                       ; the pixels of the page that is drawn on
    long sheet_address
    uword sheet_stride
    bool leave_out
    ubyte leave_value
    ubyte[12] saved
    ubyte[160] cells                        ; (a row of cells on its way)
    uword list = memory("mega65_fb_list", MAX_JOBS * mega65_dma.JOB_SIZE, 0)

    ; Show a picture of columns by rows characters (up to 40 by 25: 320 by 200 pixels;
    ; a smaller one is in the middle of the screen), all of colour 0, and draw on the
    ; page that is not shown.
    sub init(ubyte chars_across, ubyte chars_down) {
        columns = chars_across
        rows = chars_down
        width = chars_across * $0008
        height = chars_down * 8
        column_bytes = chars_down * $0040
        leave_out = false
        build_cells(CELLS0_ADDRESS, (PAGE0_ADDRESS / 64) as uword)
        build_cells(CELLS1_ADDRESS, (PAGE1_ADDRESS / 64) as uword)
        mega65_dma.plain()
        mega65_dma.fill(COLOR_ADDRESS, 4000, 0)
        mega65_dma.fill(PAGE0_ADDRESS, chars_across * column_bytes, 0)
        mega65_dma.fill(PAGE1_ADDRESS, chars_across * column_bytes, 0)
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
        mega65.SDBDRWDMSB &= $7f            ; (or a write to a VIC-II register sets all of this again)
        c65.VIDMODE &= $7f                  ; pixels of the C64's size
        mega65.CHR16 |= %00000101
        mega65.LINESTEPLSB = 80
        mega65.LINESTEPMSB = 0
        mega65.CHRCOUNT = 40
        mega65.COLPTRLSB = 0
        mega65.COLPTRMSB = 0
        shown = 1
        flip_pages()
    }

    ; a page's cells: the characters numbered down the columns; what is outside the
    ; picture is blank
    sub build_cells(long where, uword first) {
        ubyte row
        ubyte column
        ubyte left = (40 - columns) / 2     ; a smaller picture is in the middle
        ubyte top = (25 - rows) / 2
        mega65_dma.plain()
        for row in 0 to 24 {
            for column in 0 to 39 {
                uword character = 32
                if column >= left and column - left < columns and row >= top and row - top < rows
                    character = first + (column - left) * (rows as uword) + (row - top)
                cells[column * 2] = lsb(character)
                cells[column * 2 + 1] = msb(character)
            }
            mega65_dma.copy(&cells as long, where, 80)
            where += 80
        }
    }

    ; Back to the screen the KERNAL writes.
    sub done() {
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
        mega65_dma.plain()
        mega65_dma.fill(COLOR_ADDRESS, 4000, cbm.COLOR & 15)
    }

    ; Show the page that was drawn on, and draw on the other one from now on.
    ; (Call it after mega65.wait_frame() and the change is not seen happening.)
    sub flip_pages() {
        long cells_at
        shown ^= 1
        if shown == 0 {
            cells_at = CELLS0_ADDRESS
            draw_address = PAGE1_ADDRESS
        }
        else {
            cells_at = CELLS1_ADDRESS
            draw_address = PAGE0_ADDRESS
        }
        mega65.SCRNPTRLSB = lsb(lsw(cells_at))
        mega65.SCRNPTRMSB = msb(lsw(cells_at))
        mega65.SCRNPTRBNK = lsb(msw(cells_at))
        mega65.SCRNPTRMB = (mega65.SCRNPTRMB & $f0) | (msb(msw(cells_at)) & 15)
    }

    ; Draw on the page that is shown (true) or on the hidden one (false, as after init).
    sub draw_on_shown(bool yes) {
        if (shown == 0) == yes
            draw_address = PAGE0_ADDRESS
        else
            draw_address = PAGE1_ADDRESS
    }

    ; Where a pixel of the page that is drawn on is in memory.
    sub address(uword x, ubyte y) -> long {
        return draw_address + (x >> 3) * (column_bytes as long) + (y as uword) * 8 + (lsb(x) & 7)
    }

    ; The whole page one colour.
    sub clear(ubyte colour) {
        mega65_dma.plain()
        mega65_dma.fill(draw_address, columns * column_bytes, colour)
    }

    ; One pixel.
    sub pixel(uword x, ubyte y, ubyte colour) {
        mega65_dma.plain()
        mega65_dma.fill(address(x, y), 1, colour)
    }

    ; A filled rectangle.
    sub box(uword x, ubyte y, uword w, ubyte h, ubyte colour) {
        if w == 0 or h == 0
            return
        long target = address(x, y)
        ubyte inside = lsb(x) & 7           ; the pixel column inside its character
        mega65_dma.opaque()
        mega65_dma.list_begin(list)
        while w != 0 {
            if inside == 0 and w >= 8 {
                ; a whole column of characters is one piece of memory
                mega65_dma.steps($0100, $0100)
                mega65_dma.list_fill(target, h * $0008, colour)
                w -= 8
                target += column_bytes
            }
            else {
                mega65_dma.steps($0100, $0800)
                mega65_dma.list_fill(target, h, colour)
                w--
                inside++
                target++
                if inside == 8 {
                    inside = 0
                    target += column_bytes - 8
                }
            }
            if mega65_dma.list_count() == MAX_JOBS {
                mega65_dma.list_run()
                mega65_dma.list_begin(list)
            }
        }
        mega65_dma.list_run()
        mega65_dma.plain()
    }

    ; The sheet that sprite() copies from: where its top left pixel is (anywhere: chip
    ; RAM, the attic RAM, the program's own memory) and how many bytes one of its rows
    ; is: at most 255, the largest step the DMA controller takes.  A sheet is a byte a
    ; pixel, row after row.
    sub sheet(long where, uword stride) {
        sheet_address = where
        sheet_stride = stride
    }

    ; From now on sprite() leaves out the pixels of this value.
    sub transparent(ubyte value) {
        leave_out = true
        leave_value = value
    }

    ; From now on sprite() copies every pixel.
    sub opaque() {
        leave_out = false
    }

    ; Copy a rectangle of w by h pixels from src_x, src_y of the sheet to x, y.
    ; (The rows that are read must lie inside one 64 KB bank of the sheet.)
    sub sprite(uword x, ubyte y, ubyte w, ubyte h, uword src_x, uword src_y) {
        if w == 0 or h == 0
            return
        long source = sheet_address + src_y * (sheet_stride as long) + src_x
        long target = address(x, y)
        ubyte inside = lsb(x) & 7
        if leave_out
            mega65_dma.transparent(leave_value)
        else
            mega65_dma.opaque()
        ; a job for each column of pixels: down the sheet a row at a time, down the page 8 bytes at a time
        mega65_dma.steps(sheet_stride << 8, $0800)
        mega65_dma.list_begin(list)
        repeat w {
            mega65_dma.list_copy(source, target, h)
            source++
            inside++
            target++
            if inside == 8 {
                inside = 0
                target += column_bytes - 8
            }
            if mega65_dma.list_count() == MAX_JOBS {
                mega65_dma.list_run()
                mega65_dma.list_begin(list)
            }
        }
        mega65_dma.list_run()
        mega65_dma.plain()
    }

    ; What colour a pixel of the page that is drawn on has.
    sub pixel_get(uword x, ubyte y) -> ubyte {
        mega65_dma.plain()
        mega65_dma.copy(address(x, y), &one as long, 1)
        return one
    }

    ubyte one
}
