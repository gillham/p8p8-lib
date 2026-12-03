; The MEGA65's colours: 256 of them, each 8 bits of red, green and blue, in four
; palettes.  When a program starts every part of the picture uses palette 3, whose
; colours 0 to 31 are the system's (the 16 of the C64 and 16 more): a game that takes 32
; to 255 for itself leaves the text's colours as they are.
;
;   mega65_palette.set(32, 255, 128, 0)             ; colour 32 is orange
;   mega65_palette.load(32, 16, &table)             ; 16 colours from a table of r, g, b
;   mega65_palette.load_dimmed(32, 16, &table, 8)   ; ... at half their brightness

mega65_palette {
    %option ignore_unused

    ; One colour of the palette that is being edited.
    sub set(ubyte n, ubyte r, ubyte g, ubyte b) {
        ; (the chip wants the two halves of each byte the other way round)
        @($d100 + n) = (r << 4) | (r >> 4)
        @($d200 + n) = (g << 4) | (g >> 4)
        @($d300 + n) = (b << 4) | (b >> 4)
    }

    ; count colours (0: 256) from a table of three bytes each: red, green, blue.
    sub load(ubyte first, ubyte count, uword table) {
        load_dimmed(first, count, table, 16)
    }

    ; The same at a brightness of 0 (black) to 16 (as the table has them): a fade is a
    ; loop over the brightness, one step a frame.
    sub load_dimmed(ubyte first, ubyte count, uword table, ubyte brightness) {
        do {
            if brightness >= 16
                set(first, table[0], table[1], table[2])
            else
                set(first, dim(table[0], brightness), dim(table[1], brightness), dim(table[2], brightness))
            table += 3
            first++
            count--
        } until count == 0
    }

    sub dim(ubyte value, ubyte brightness) -> ubyte {
        return msb((value as uword) * brightness << 4)
    }

    ; Which of the four palettes set() and load() change.
    sub edit(ubyte palette) {
        mega65.PALSEL = (mega65.PALSEL & %00111111) | (palette << 6)
    }

    ; Which palette the characters and tiles are shown with.
    sub characters(ubyte palette) {
        mega65.PALSEL = (mega65.PALSEL & %11001111) | ((palette & 3) << 4)
    }

    ; Which palette the sprites are shown with.
    sub sprites(ubyte palette) {
        mega65.PALSEL = (mega65.PALSEL & %11110011) | ((palette & 3) << 2)
    }

    ; Which palette the characters with the "alternate palette" attribute are shown with.
    sub alternate(ubyte palette) {
        mega65.PALSEL = (mega65.PALSEL & %11111100) | (palette & 3)
    }
}
