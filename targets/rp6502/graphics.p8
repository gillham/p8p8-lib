; Bitmap graphics for the Picocomputer 6502, under the names that the library's
; graphics module has on other machines: 320 by 240 pixels in 16 colours.
;
;   graphics.enable_bitmap_mode()
;   graphics.clear_screen(15, 0)                ; draw in white on black
;   graphics.line(0, 0, 319, 239)
;   graphics.colors(9, 0)                       ; the stroke's colour from here on
;   graphics.disc(160, 120, 40)
;   graphics.plot(10, 10)
;   graphics.disable_bitmap_mode()              ; the console's screen again
;
; The colours are the machine's first sixteen (ANSI's: 0 black, 1 red, 2 green, 3
; yellow, 4 blue, 5 magenta, 6 cyan, 7 white, 8 to 15 the same brighter).
;
; The picture is a bitmap of 4 bits a pixel on plane 0 of a 320 by 240 canvas
; (rp6502_vga).  It takes XRAM from $0000 to $95ff, and 14 bytes at $9600 for its
; config; the rest of XRAM is the program's, and so are the other planes: sprites over
; the picture (rp6502_vga.sprites on plane 0), the console's text on some of its lines
; (rp6502_vga.terminal on plane 1).  What is outside of the picture is not drawn.

%import syslib
%import rp6502_vga

graphics {
    %option no_symbol_prefixing, ignore_unused

    const uword WIDTH = 320
    const ubyte HEIGHT = 240
    const uword PIXELS = $0000          ; in XRAM: 160 bytes a row
    const uword CONFIG = $9600

    ubyte stroke_color = 15
    ubyte fill_color = 0

    sub enable_bitmap_mode() {
        ; -- the 320 by 240 picture in 16 colours, cleared
        void rp6502_vga.canvas(rp6502_vga.CANVAS_320X240)
        rp6502_xram.fill(PIXELS, 0, 160 * 240)
        rp6502_vga.bitmap_config(CONFIG, WIDTH, HEIGHT, PIXELS, rp6502_vga.BUILTIN)
        void rp6502_vga.bitmap(rp6502_vga.BPP4, CONFIG, 0, 0, 0)
    }

    sub disable_bitmap_mode() {
        ; -- back to the console's screen
        void rp6502_vga.canvas(rp6502_vga.CANVAS_CONSOLE)
    }

    sub clear_screen(ubyte pixelcolor, ubyte bgcolor) {
        ; -- the whole picture in bgcolor; what is drawn next is in pixelcolor
        stroke_color = pixelcolor & 15
        fill_color = bgcolor & 15
        rp6502_xram.fill(PIXELS, fill_color * 17, 160 * 240)
    }

    sub colors(ubyte stroke, ubyte fill) {
        stroke_color = stroke & 15
        fill_color = fill & 15
    }

    sub plot(uword x, uword y) {
        ; -- one pixel in the stroke's colour
        if x >= WIDTH or y >= HEIGHT
            return
        uword at = PIXELS + (y << 7) + (y << 5) + (x >> 1)
        rp6502.ria_step0 = 0
        rp6502.ria_addr0 = at
        if x & 1 == 0
            rp6502.ria_rw0 = (rp6502.ria_rw0 & $0f) | (stroke_color << 4)
        else
            rp6502.ria_rw0 = (rp6502.ria_rw0 & $f0) | stroke_color
        rp6502.ria_step0 = 1
    }

    sub horizontal_line(uword xx, uword yy, uword length) {
        ; -- a row of pixels to the right of xx
        if length == 0 or yy >= HEIGHT or xx >= WIDTH
            return
        if xx + length > WIDTH
            length = WIDTH - xx
        if xx & 1 != 0 {
            plot(xx, yy)
            xx++
            length--
        }
        ; whole bytes at once, then what is left
        uword pairs = length >> 1
        if pairs != 0
            rp6502_xram.fill(PIXELS + (yy << 7) + (yy << 5) + (xx >> 1), stroke_color * 17, pairs)
        if length & 1 != 0
            plot(xx + pairs * 2, yy)
    }

    sub vertical_line(uword xx, uword yy, uword height) {
        ; -- a column of pixels down from yy
        repeat height {
            plot(xx, yy)
            yy++
        }
    }

    sub rect(uword xx, uword yy, uword width, uword height) {
        ; -- the outline of a rectangle
        if width == 0 or height == 0
            return
        horizontal_line(xx, yy, width)
        horizontal_line(xx, yy + height - 1, width)
        vertical_line(xx, yy, height)
        vertical_line(xx + width - 1, yy, height)
    }

    sub fillrect(uword xx, uword yy, uword width, uword height) {
        ; -- a filled rectangle
        repeat height {
            horizontal_line(xx, yy, width)
            yy++
        }
    }

    sub line(uword x1, ubyte y1, uword x2, ubyte y2) {
        ; -- a line between two points (Bresenham's)
        word dx = (x2 as word) - (x1 as word)
        word dy = (y2 as word) - (y1 as word)
        word sx = 1
        word sy = 1
        if dx < 0 {
            dx = -dx
            sx = -1
        }
        if dy < 0 {
            dy = -dy
            sy = -1
        }
        word x = x1 as word
        word y = y1 as word
        word error = dx - dy
        repeat {
            plot(x as uword, y as uword)
            if x == (x2 as word) and y == (y2 as word)
                break
            word twice = error * 2
            if twice > -dy {
                error -= dy
                x += sx
            }
            if twice < dx {
                error += dx
                y += sy
            }
        }
    }

    sub circle(uword xcenter, ubyte ycenter, ubyte radius) {
        ; -- the outline of a circle (the midpoint way)
        if radius == 0
            return
        word cx = xcenter as word
        word cy = ycenter as word
        word px = radius as word
        word py = 0
        word decision = 1 - px
        while px >= py {
            plot((cx + px) as uword, (cy + py) as uword)
            plot((cx - px) as uword, (cy + py) as uword)
            plot((cx + px) as uword, (cy - py) as uword)
            plot((cx - px) as uword, (cy - py) as uword)
            plot((cx + py) as uword, (cy + px) as uword)
            plot((cx - py) as uword, (cy + px) as uword)
            plot((cx + py) as uword, (cy - px) as uword)
            plot((cx - py) as uword, (cy - px) as uword)
            py++
            if decision <= 0
                decision += py * 2 + 1
            else {
                px--
                decision += (py - px) * 2 + 1
            }
        }
    }

    sub disc(uword xcenter, ubyte ycenter, ubyte radius) {
        ; -- a filled circle
        if radius == 0
            return
        word cx = xcenter as word
        word cy = ycenter as word
        word px = radius as word
        word py = 0
        word decision = 1 - px
        while px >= py {
            span(cx - px, cy + py, px * 2 + 1)
            span(cx - px, cy - py, px * 2 + 1)
            span(cx - py, cy + px, py * 2 + 1)
            span(cx - py, cy - px, py * 2 + 1)
            py++
            if decision <= 0
                decision += py * 2 + 1
            else {
                px--
                decision += (py - px) * 2 + 1
            }
        }
    }

    ; a row of pixels that may begin left of the picture or lie above or below it
    sub span(word x, word y, word length) {
        if y < 0 or y >= HEIGHT
            return
        if x < 0 {
            length += x
            x = 0
        }
        if length > 0
            horizontal_line(x as uword, y as uword, length as uword)
    }
}
