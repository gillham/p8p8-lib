; The MEGA65's colours: 256 of them, each 8 bits of red, green and blue, in four
; palettes.  When a program starts every part of the picture uses palette 3, whose
; colours 0 to 31 are the system's (the 16 of the C64 and 16 more): a game that takes 32
; to 255 for itself leaves the text's colours as they are.
;
;   mega65_palette.set(32, 255, 128, 0)             ; colour 32 is orange
;   mega65_palette.load(32, 16, &table)             ; 16 colours from a table of r, g, b
;   mega65_palette.load_dimmed(32, 16, &table, 8)   ; ... at half their brightness
;
;   mega65_palette.fade_in(32, 16, &table, 30)      ; from black to the table's colours in 30 frames
;   while mega65_palette.fade_step()                ; one step a frame, true until it is done
;       mega65.wait_frame()
;   mega65_palette.fade_out(32, 16, &table, 30)     ; and to black again
;   mega65_palette.cycle(40, 8, true)               ; colours 40 to 47 move one place up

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
        ; value * brightness / 16 by shifts: nothing here multiplies or divides, so a
        ; fade may run in an interrupt while the program is in the middle of doing so
        uword v = value
        uword sum = 0
        if brightness & 1 != 0
            sum = v
        if brightness & 2 != 0
            sum += v << 1
        if brightness & 4 != 0
            sum += v << 2
        if brightness & 8 != 0
            sum += v << 3
        return lsb(sum >> 4)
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

    ; ---- fades over frames ----

    ubyte fade_first
    ubyte fade_count
    uword fade_table
    ubyte fade_frames               ; how many the fade takes; 0: none is going on
    ubyte fade_at                   ; how many have passed
    ubyte fade_level                ; the brightness that was last loaded
    ubyte fade_up                   ; the brightness counted up from 0, and what is left over
    uword fade_part
    bool fade_down

    ; Begin a fade from black to the table's colours that takes this many frames (1 to
    ; 255).  The colours are black at once; fade_step() does the rest, a frame at a time.
    sub fade_in(ubyte first, ubyte count, uword table, ubyte frames) {
        fade_begin(first, count, table, frames, false)
    }

    ; Begin a fade from the table's colours to black.
    sub fade_out(ubyte first, ubyte count, uword table, ubyte frames) {
        fade_begin(first, count, table, frames, true)
    }

    sub fade_begin(ubyte first, ubyte count, uword table, ubyte frames, bool down) {
        fade_frames = 0             ; (so that a fade_step() in an interrupt does nothing meanwhile)
        fade_first = first
        fade_count = count
        fade_table = table
        fade_at = 0
        fade_up = 0
        fade_part = 0
        fade_down = down
        fade_level = if down 16 else 0
        load_dimmed(first, count, table, fade_level)
        if frames == 0
            frames = 1
        fade_frames = frames
    }

    ; The fade's next frame: call it once a frame, from the game's loop or from the
    ; routine given to mega65.on_vblank().  The colours are written only when the
    ; brightness changes (16 times in a fade).  Returns true while the fade is going
    ; on, false when it is finished or there is none.
    ; (It writes to the palette that edit() chose.)
    sub fade_step() -> bool {
        if fade_frames == 0
            return false
        fade_at++
        ; (the brightness is fade_at * 16 / fade_frames, counted up without dividing)
        fade_part += 16
        while fade_part >= fade_frames {
            fade_part -= fade_frames
            fade_up++
        }
        ubyte level = fade_up
        if fade_down
            level = 16 - level
        if level != fade_level {
            fade_level = level
            load_dimmed(fade_first, fade_count, fade_table, level)
        }
        if fade_at == fade_frames {
            fade_frames = 0
            return false
        }
        return true
    }

    ; Is a fade going on.
    sub fading() -> bool {
        return fade_frames != 0
    }

    ; count colours from first on (2 to 255) move one place: up (the last becomes the
    ; first) or down.  Called every few frames it makes water, fire and lights move
    ; without a tile being redrawn.  It moves what the palette has now, dimmed or not.
    sub cycle(ubyte first, ubyte count, bool up) {
        uword[] parts = [$d100, $d200, $d300]
        ubyte part
        for part in 0 to 2 {
            uword reg = parts[part] + first
            ubyte i
            ubyte kept
            if up {
                kept = @(reg + count - 1)
                for i in count - 1 downto 1
                    @(reg + i) = @(reg + i - 1)
                @(reg) = kept
            } else {
                kept = @(reg)
                for i in 0 to count - 2
                    @(reg + i) = @(reg + i + 1)
                @(reg + count - 1) = kept
            }
        }
    }
}
