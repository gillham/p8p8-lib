; Bitmap graphics for the Foenix F256, under the names that the library's graphics
; module has on other machines: 320 by 240 pixels in 256 colours.
;
;   graphics.enable_bitmap_mode()
;   graphics.clear_screen(1, 6)                 ; draw in white on blue
;   graphics.line(0, 0, 319, 239)
;   graphics.colors(2, 6)                       ; the stroke's colour from here on
;   graphics.disc(160, 120, 40)
;   graphics.plot(10, 10)
;   graphics.disable_bitmap_mode()              ; the text screen alone again
;
; A colour is a number of palette 0, which enable_bitmap_mode() fills
; (f256_video.default_colors): 0 to 15 are the C64's sixteen as the text screen has
; them, 16 to 231 six steps each of red, green and blue, 232 to 255 greys.
;
; The picture is bitmap 0 on the layer at the back, so tile maps on the two layers in
; front and sprites are over it, and the text screen is shown over all of it with its
; background see-through: txt.print still writes.  Its 76,800 bytes are in the RAM
; beyond the program's 64 KB, where xmem gives them out (the region "p8bitmap");
; graphics.pixels is their address, for whoever wants to copy a picture there.
; What is outside of the picture is not drawn.
;
; On the f256 target a pixel is written through xmem's window at $a000, so the program
; ends below $a000; on f256flat it is written where it is.

%import syslib
%import xmem
%import f256_video
%import f256_pixels

graphics {
    %option no_symbol_prefixing, ignore_unused

    const uword WIDTH = 320
    const ubyte HEIGHT = 240

    ubyte stroke_color = 1
    ubyte fill_color = 0
    long pixels = 0

    sub enable_bitmap_mode() {
        ; -- the 320 by 240 picture in 256 colours, cleared
        if pixels == 0 {
            if not xmem.init()
                return
            pixels = xmem.reserve("p8bitmap", 76800)
            if pixels == 0
                return
        }
        f256_pixels.start()
        fill_all(0)
        f256_video.default_colors(0)
        f256_video.bitmap(0, pixels, 0)
        f256_video.layers(f256_video.TILEMAP0, f256_video.TILEMAP1, f256_video.BITMAP0)
        f256_video.show(f256_video.TEXT | f256_video.OVERLAY | f256_video.GRAPHICS | f256_video.BITMAPS)
    }

    sub disable_bitmap_mode() {
        ; -- back to the text screen alone
        f256_video.show(f256_video.TEXT)
        f256_video.bitmap_off(0)
        f256_pixels.done()
    }

    sub clear_screen(ubyte pixelcolor, ubyte bgcolor) {
        ; -- the whole picture in bgcolor; what is drawn next is in pixelcolor
        stroke_color = pixelcolor
        fill_color = bgcolor
        fill_all(bgcolor)
    }

    sub fill_all(ubyte color) {
        ; (in pieces: a run's count is a word)
        f256_pixels.fill(pixels, 38400, color)
        f256_pixels.fill(pixels + 38400, 38400, color)
    }

    sub colors(ubyte stroke, ubyte fill) {
        stroke_color = stroke
        fill_color = fill
    }

    ; where a pixel's byte is
    sub at(uword x, ubyte y) -> long {
        uword row = (y as uword) << 6           ; 64 * y, and five of them are 320 * y
        long place = row
        return pixels + (place << 2) + place + x
    }

    sub plot(uword x, uword y) {
        ; -- one pixel in the stroke's colour
        if x >= WIDTH or y >= HEIGHT
            return
        f256_pixels.set(at(x, lsb(y)), stroke_color)
    }

    sub pget(uword x, uword y) -> ubyte {
        ; -- the colour of a pixel (0 outside of the picture)
        if x >= WIDTH or y >= HEIGHT
            return 0
        return f256_pixels.get(at(x, lsb(y)))
    }

    sub horizontal_line(uword xx, uword yy, uword length) {
        ; -- a row of pixels to the right of xx
        if length == 0 or yy >= HEIGHT or xx >= WIDTH
            return
        if xx + length > WIDTH
            length = WIDTH - xx
        f256_pixels.fill(at(xx, lsb(yy)), length, stroke_color)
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
