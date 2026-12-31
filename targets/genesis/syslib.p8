; Prog8 definitions for the Sega Genesis / Mega Drive (the genesis target of p8p8): a
; cartridge without extra chips.  The 68000 runs the program from the ROM; the
; variables are in the machine's 64 KB of RAM.
;
; p8p8's own.

%option no_symbol_prefixing, ignore_unused
%import shared_m68k_memory_routines
%import shared_m68k_endian_helpers

genesis {
    %option force_output

    ; ---- the picture chip (VDP) ----
    const long VDP_DATA    = $c00000
    const long VDP_CONTROL = $c00004
    const long PSG         = $c00011    ; the sound generator of four voices

    ; where things are in the picture chip's 64 KB (addresses in bytes)
    const uword VRAM_TILES   = $0000    ; tiles 0 to 1279 are the program's: 32 bytes each
    const uword VRAM_FONT    = $a000    ; tiles 1280 to 1535: the font, and the font reversed
    const uword VRAM_MAP_A   = $c000    ; layer A's map: 32 rows of 64 words (the text is here)
    const uword VRAM_SPRITES = $d800    ; the list of sprites
    const uword VRAM_HSCROLL = $dc00    ; the horizontal scroll positions
    const uword VRAM_MAP_B   = $e000    ; layer B's map
    const uword FONT_TILE    = 1280

    ; ---- writing to the picture chip ----
    ; Its memory can be written at any time.  The chip takes an address and then the
    ; words for it, and the vertical blank's own writes (the sprites, the program's
    ; routine) must not come between the two: while vdp_busy is not 0 the vertical
    ; blank leaves the chip alone.  The library's routines count it up and down; a
    ; program that writes to the chip's ports itself does the same.
    ubyte vdp_busy

    const uword TILE_PRIORITY = $8000   ; a cell's or a sprite's bits above the tile's number:
    const uword TILE_PALETTE  = $2000   ; in front; the palette (times 0 to 3);
    const uword TILE_FLIP_V   = $1000   ; upside down; mirrored
    const uword TILE_FLIP_H   = $0800
    const ubyte LAYER_A = 0
    const ubyte LAYER_B = 1

    asmsub vram_copy(uword address @D0, long source @A0, uword words @D1) {
        ; -- words from the program's memory into the picture chip's, from an address
        ;    (in bytes, even) on
        %asm {{
            bsr.s   genesis.p8_write_command
            subq.w  #1,d1
            bcs.s   .none
            addq.b  #1,genesis.vdp_busy
            move.l  d0,$c00004
.copy:      move.w  (a0)+,$c00000
            dbra    d1,.copy
            subq.b  #1,genesis.vdp_busy
.none:      rts

            ; d0.w = an address in the picture chip's memory  ->  d0.l = what the chip
            ; is told to write there
genesis.p8_write_command:
            and.l   #$ffff,d0
            lsl.l   #2,d0
            lsr.w   #2,d0
            swap    d0
            or.l    #$40000000,d0
            rts
        }}
    }

    asmsub vram_fill(uword address @D0, uword value @D1, uword words @D2) {
        ; -- the same word many times
        %asm {{
            bsr.s   genesis.p8_write_command
            move.w  d2,a1
            subq.w  #1,d2
            bcs.s   .none
            addq.b  #1,genesis.vdp_busy
            move.l  d0,$c00004
.fill:      move.w  d1,$c00000
            dbra    d2,.fill
            subq.b  #1,genesis.vdp_busy
.none:      move.w  a1,d2
            rts
        }}
    }

    asmsub vram_read(uword address @D0) -> uword @D0 {
        ; -- the word at an address of the picture chip's memory
        %asm {{
            bsr     genesis.p8_write_command
            bclr    #30,d0
            addq.b  #1,genesis.vdp_busy
            move.l  d0,$c00004
            moveq   #0,d0
            move.w  $c00000,d0
            subq.b  #1,genesis.vdp_busy
            rts
        }}
    }

    asmsub tiles(uword tile @D0, long source @A0, uword count @D1) {
        ; -- the pictures of tiles (32 bytes each: eight rows of eight dots, four bits
        ;    a dot) from the program's memory, from a tile's number on.  Tiles 0 to
        ;    1279 are the program's; the layers' cells and the sprites share them.
        %asm {{
            lsl.w   #5,d0
            lsl.w   #4,d1
            bra     genesis.vram_copy
        }}
    }

    asmsub palette(ubyte index @D0, long source @A0, ubyte count @D1) {
        ; -- colours (words: %0000bbb0ggg0rrr0) from the program's memory, from a
        ;    colour's number (0 to 63: four palettes of 16) on.  Colour 0 of a palette
        ;    is "nothing here"; colour 0 of the first is the screen's background.
        ;    Colours 15, 31, 47 and 63 are the text's.
        %asm {{
            and.w   #$ff,d1
            subq.w  #1,d1
            bcs.s   .none
            bsr.s   genesis.p8_colour_command
            addq.b  #1,genesis.vdp_busy
            move.l  d0,$c00004
.copy:      move.w  (a0)+,$c00000
            dbra    d1,.copy
            subq.b  #1,genesis.vdp_busy
.none:      rts

genesis.p8_colour_command:
            and.l   #63,d0
            add.w   d0,d0
            swap    d0
            or.l    #$c0000000,d0
            rts
        }}
    }

    asmsub color(ubyte index @D0, uword value @D1) {
        ; -- one colour (0 to 63)
        %asm {{
            bsr.s   genesis.p8_colour_command
            addq.b  #1,genesis.vdp_busy
            move.l  d0,$c00004
            move.w  d1,$c00000
            subq.b  #1,genesis.vdp_busy
            rts
        }}
    }

    ; ---- the two layers ----
    ; Each is a map of 64 by 32 cells, of which 40 by 28 are on the screen; a cell is
    ; a word: the tile's number and the TILE_ bits.  Layer A is in front of layer B,
    ; and the text is on layer A.

    asmsub cell(ubyte layer @D0, ubyte column @D1, ubyte row @D2, uword tile @D3) {
        ; -- a cell of a layer (LAYER_A or LAYER_B; columns 0 to 63, rows 0 to 31)
        %asm {{
            and.w   #1,d0
            ror.w   #3,d0
            and.w   #63,d1
            add.w   d1,d1
            add.w   d1,d0
            moveq   #31,d1
            and.w   d2,d1
            lsl.w   #7,d1
            add.w   d1,d0
            swap    d0
            move.w  #3,d0
            bset    #30,d0
            addq.b  #1,genesis.vdp_busy
            move.l  d0,$c00004
            move.w  d3,$c00000
            subq.b  #1,genesis.vdp_busy
            rts

            ; d0 layer, d1 column, d2 row  ->  d0.l = what the chip is told to write
            ; the cell (the maps are at $c000 and $e000: the address's two highest
            ; bits, which the chip wants apart, are always set)
genesis.p8_cell_command:
            and.w   #1,d0
            ror.w   #3,d0
            and.w   #63,d1
            add.w   d1,d1
            add.w   d1,d0
            moveq   #31,d1
            and.w   d2,d1
            lsl.w   #7,d1
            add.w   d1,d0
            swap    d0
            move.w  #3,d0
            bset    #30,d0
            rts
genesis.p8_cell_address:
            and.w   #1,d0
            ror.w   #3,d0
            add.w   #$c000,d0
            and.w   #63,d1
            add.w   d1,d1
            add.w   d1,d0
            moveq   #31,d1
            and.w   d2,d1
            lsl.w   #7,d1
            add.w   d1,d0
            rts
        }}
    }

    asmsub cell_get(ubyte layer @D0, ubyte column @D1, ubyte row @D2) -> uword @D0 {
        ; -- what is in a cell
        %asm {{
            bsr     genesis.p8_cell_command
            bclr    #30,d0
            addq.b  #1,genesis.vdp_busy
            move.l  d0,$c00004
            moveq   #0,d0
            move.w  $c00000,d0
            subq.b  #1,genesis.vdp_busy
            rts
        }}
    }

    asmsub cell_address(ubyte layer @D0, ubyte column @D1, ubyte row @D2) -> uword @D0 {
        ; -- where a cell is in the picture chip's memory (for vram_copy and vram_fill)
        %asm {{
            bsr     genesis.p8_cell_address
            and.l   #$ffff,d0
            rts
        }}
    }

    asmsub cells(ubyte layer @D0, ubyte column @D1, ubyte row @D2, long source @A0, uword count @D3) {
        ; -- a row of cells from words in the program's memory, to the right from a place
        %asm {{
            bsr     genesis.p8_cell_command
            move.w  d3,d1
            subq.w  #1,d1
            bcs.s   .none
            addq.b  #1,genesis.vdp_busy
            move.l  d0,$c00004
.copy:      move.w  (a0)+,$c00000
            dbra    d1,.copy
            subq.b  #1,genesis.vdp_busy
.none:      rts
        }}
    }

    asmsub cells_down(ubyte layer @D0, ubyte column @D1, ubyte row @D2, long source @A0, uword count @D3) {
        ; -- a column of cells from words in the program's memory, downwards from a place
        %asm {{
            bsr     genesis.p8_cell_command
            move.w  d3,d1
            subq.w  #1,d1
            bcs.s   .none
            addq.b  #1,genesis.vdp_busy
            move.w  #$8f80,$c00004          ; (the address goes up by a row of the map)
            move.l  d0,$c00004
.copy:      move.w  (a0)+,$c00000
            dbra    d1,.copy
            move.w  #$8f02,$c00004
            subq.b  #1,genesis.vdp_busy
.none:      rts
        }}
    }

    asmsub map_clear(ubyte layer @D0, uword tile @D1) {
        ; -- all 64 by 32 cells of a layer (layer A: the text too)
        %asm {{
            and.w   #1,d0
            ror.w   #3,d0
            add.w   #$c000,d0
            bsr     genesis.p8_write_command
            addq.b  #1,genesis.vdp_busy
            move.l  d0,$c00004
            move.w  #2047,d0
.fill:      move.w  d1,$c00000
            dbra    d0,.fill
            subq.b  #1,genesis.vdp_busy
            rts
        }}
    }

    asmsub scroll(ubyte layer @D0, word x @D1, word y @D2) {
        ; -- the dot of a layer's map that is at the screen's top left corner (the map
        ;    goes round at 512 and 256).  Layer A's vertical position is also what
        ;    the text moves when it scrolls at the last line.
        %asm {{
            and.w   #1,d0
            add.w   d0,d0
            move.w  d0,a1
            add.w   #$dc00,d0
            bsr     genesis.p8_write_command
            addq.b  #1,genesis.vdp_busy
            move.l  d0,$c00004
            move.w  d1,d0
            neg.w   d0
            move.w  d0,$c00000
            move.w  a1,d0
            swap    d0
            clr.w   d0
            or.l    #$40000010,d0
            move.l  d0,$c00004
            move.w  d2,$c00000
            subq.b  #1,genesis.vdp_busy
            rts
        }}
    }

    asmsub screen_off() {
        ; -- the picture is black from now on (the picture chip is faster to write then)
        %asm {{
            move.w  #$8134,$c00004
            rts
        }}
    }

    asmsub screen_on() {
        %asm {{
            move.w  #$8174,$c00004
            rts
        }}
    }

    ; ---- sprites ----
    ; 80 of them, of one to four tiles wide and high (the tiles of a larger sprite
    ; follow each other, a column after the other), at most 20 in a line of the
    ; picture.  The library keeps the list in RAM and the vertical blank sends it when
    ; it has changed.  x and y are the sprite's top left corner on the screen.

    ubyte sprites_dirty

    asmsub sprite(ubyte number @D0, word x @D1, word y @D2, uword tile @D3) {
        ; -- a sprite's place and its tile (with the TILE_ bits)
        %asm {{
            bsr.s   genesis.p8_sprite
            move.w  d3,4(a0)
            bra.s   genesis.p8_sprite_place

            ; d0 = a sprite's number  ->  a0 = its entry in the list
genesis.p8_sprite:
            and.w   #$ff,d0
            cmp.w   #80,d0
            bcs.s   .fine
            moveq   #79,d0
.fine:      lsl.w   #3,d0
            lea     genesis.sprite_table,a0
            adda.w  d0,a0
            rts
        }}
    }

    asmsub sprite_position(ubyte number @D0, word x @D1, word y @D2) {
        %asm {{
            bsr     genesis.p8_sprite
genesis.p8_sprite_place:
            move.w  d2,d0
            add.w   #128,d0
            and.w   #$3ff,d0
            move.w  d0,(a0)
            move.w  d1,d0
            add.w   #128,d0
            and.w   #$1ff,d0
            bne.s   .shown
            moveq   #1,d0                   ; (0 there hides the sprites behind this one in the line)
.shown:     move.w  d0,6(a0)
            move.b  #1,genesis.sprites_dirty
            rts
        }}
    }

    asmsub sprite_tile(ubyte number @D0, uword tile @D1) {
        %asm {{
            bsr     genesis.p8_sprite
            move.w  d1,4(a0)
            move.b  #1,genesis.sprites_dirty
            rts
        }}
    }

    asmsub sprite_size(ubyte number @D0, ubyte width @D1, ubyte height @D2) {
        ; -- how many tiles wide and high (1 to 4 each)
        %asm {{
            bsr     genesis.p8_sprite
            move.w  d1,d0
            subq.w  #1,d0
            and.w   #3,d0
            lsl.w   #2,d0
            move.w  d2,d1
            subq.w  #1,d1
            and.w   #3,d1
            or.w    d1,d0
            move.b  d0,2(a0)
            move.b  #1,genesis.sprites_dirty
            rts
        }}
    }

    asmsub sprite_hide(ubyte number @D0) {
        %asm {{
            bsr     genesis.p8_sprite
            clr.w   (a0)
            move.b  #1,genesis.sprites_dirty
            rts
        }}
    }

    asmsub hide_sprites() {
        ; -- none of the sprites is on the screen
        %asm {{
            lea     genesis.sprite_table,a0
            moveq   #79,d0
.hide:      clr.w   (a0)
            addq.l  #8,a0
            dbra    d0,.hide
            move.b  #1,genesis.sprites_dirty
            rts
        }}
    }

    %asm {{
            ; the list of sprites as the picture chip has it: for each its y, its size
            ; and the number of the next one, its tile, its x
    section .bss,bss
            even
genesis.sprite_table:
            ds.b    640
    section .text,code

            ; the list starts new: each sprite is followed by the next, none is shown
genesis.p8_sprites_reset:
            lea     genesis.sprite_table,a0
            moveq   #1,d0
.link:      clr.l   (a0)
            clr.l   4(a0)
            move.b  d0,3(a0)
            addq.l  #8,a0
            addq.w  #1,d0
            cmp.w   #80,d0
            bne.s   .link
            clr.l   (a0)
            clr.l   4(a0)
            move.b  #1,genesis.sprites_dirty
            rts

            ; the list goes to the picture chip (the vertical blank, when it has changed)
genesis.p8_sprites_send:
            clr.b   genesis.sprites_dirty
            move.l  #$58000003,$c00004
            lea     genesis.sprite_table,a0
            move.w  #319,d0
.send:      move.w  (a0)+,$c00000
            dbra    d0,.send
            rts
    }}

    ; ---- sound ----
    ; The sound generator (PSG): three voices of square waves and one of noise.

    sub tone(ubyte voice, uword hz, ubyte volume) {
        ; -- a voice (0 to 2) plays a tone of so many Hz (from 110 up) at a volume of 0
        ;    to 15, until it is told otherwise; volume 0 is silence
        ubyte select = $80 | ((voice & 3) << 5)
        uword period = 1023
        if hz > 109
            period = (111861 / (hz as long)) as uword
        @(PSG) = select | (lsb(period) & 15)
        @(PSG) = lsb(period >> 4) & 63
        @(PSG) = select | $10 | (15 - (volume & 15))
    }

    sub noise(ubyte kind, ubyte volume) {
        ; -- the noise voice: kind 0 to 2 a buzz (high, middle, low), 4 to 6 a hiss
        ;    (high, middle, low); 3 and 7 take their pitch from voice 2
        @(PSG) = $e0 | (kind & 7)
        @(PSG) = $f0 | (15 - (volume & 15))
    }

    ; The FM chip (YM2612): six voices.  fm_tone() plays with a plain instrument that
    ; the library sets up; genesis.fm() writes any of the chip's registers, for a
    ; program that makes its own.

    bool fm_ready

    asmsub fm(ubyte part @D0, ubyte register @D1, ubyte value @D2) {
        ; -- a register of the chip's first half (part 0: voices 0 to 2 and what is
        ;    for all) or its second (part 1: voices 3 to 5)
        %asm {{
            lea     $a04000,a0
            tst.b   d0
            beq.s   .wait
            addq.l  #2,a0
.wait:      btst    #7,$a04000
            bne.s   .wait
            move.b  d1,(a0)
.wait2:     btst    #7,$a04000
            bne.s   .wait2
            move.b  d2,1(a0)
            rts
        }}
    }

    sub fm_reset() {
        ; -- all six voices silent, with the library's instrument: two operators, the
        ;    first changing the pitch of the second a little
        ubyte part
        ubyte voice
        fm(0, $22, 0)
        fm(0, $27, 0)
        fm(0, $2b, 0)
        for part in 0 to 1 {
            for voice in 0 to 2 {
                fm(0, $28, voice + part * 4)
                ubyte op
                for op in 0 to 3 {
                    ubyte at = voice + op * 4
                    fm(part, $30 + at, $01)
                    fm(part, $50 + at, $1f)
                    fm(part, $60 + at, $05)
                    fm(part, $70 + at, $02)
                    fm(part, $80 + at, $17)
                    fm(part, $90 + at, 0)
                }
                fm(part, $40 + voice, $30)      ; the first operator
                fm(part, $44 + voice, $7f)      ; the third: silent
                fm(part, $48 + voice, $10)      ; the second, which is heard
                fm(part, $4c + voice, $7f)      ; the fourth: silent
                fm(part, $b0 + voice, $04)
                fm(part, $b4 + voice, $c0)
            }
        }
        fm_ready = true
    }

    sub fm_tone(ubyte voice, uword hz, ubyte volume) {
        ; -- an FM voice (0 to 5) strikes a tone of so many Hz at a volume of 0 to 15;
        ;    it sounds until fm_off() and then dies away
        if not fm_ready
            fm_reset()
        ubyte part = 0
        if voice > 2 {
            part = 1
            voice -= 3
        }
        voice &= 3
        ; the chip's number for a pitch: 11 bits and the octave
        long number = (hz as long) * 5039 / 128
        ubyte octave = 0
        while number > 2047 {
            number >>= 1
            octave++
        }
        fm(0, $28, voice + part * 4)
        fm(part, $48 + voice, (15 - (volume & 15)) * 4)
        fm(part, $a4 + voice, (octave << 3) | (lsb(number >> 8) & 7))
        fm(part, $a0 + voice, lsb(number))
        fm(0, $28, $f0 | (voice + part * 4))
    }

    sub fm_off(ubyte voice) {
        ; -- the voice is let go
        if voice > 2
            voice++
        fm(0, $28, voice & 7)
    }

    sub sound_off() {
        ; -- silence
        @(PSG) = $9f
        @(PSG) = $bf
        @(PSG) = $df
        @(PSG) = $ff
        if fm_ready {
            ubyte voice
            for voice in 0 to 5
                fm_off(voice)
        }
    }

    ; ---- time ----
    long frames                 ; counts the vertical blanks since the program started
    long vblank_hook            ; a routine of the program's for the vertical blank, or 0

    sub on_vblank(long routine) {
        ; -- the routine (&name) is called in every vertical blank from now on, after
        ;    the library has read the controllers; 0 for none.  It is an interrupt: it
        ;    must be short, and what it shares with the program must be kept whole.
        vblank_hook = routine
    }

    ; ---- the controllers ----
    const uword PAD_UP    = $0001
    const uword PAD_DOWN  = $0002
    const uword PAD_LEFT  = $0004
    const uword PAD_RIGHT = $0008
    const uword PAD_B     = $0010
    const uword PAD_C     = $0020
    const uword PAD_A     = $0040
    const uword PAD_START = $0080
    const uword PAD_Z     = $0100       ; (these four on a controller of six buttons)
    const uword PAD_Y     = $0200
    const uword PAD_X     = $0400
    const uword PAD_MODE  = $0800

    uword pad1                  ; what the last vertical blank found on the two controllers
    uword pad2

    asmsub pad(ubyte number @D0) -> uword @D0 {
        ; -- the buttons that are down on controller 0 or 1 (the PAD_ bits), as the
        ;    last vertical blank found them
        %asm {{
            tst.b   d0
            bne.s   .two
            moveq   #0,d0
            move.w  genesis.pad1,d0
            rts
.two:       moveq   #0,d0
            move.w  genesis.pad2,d0
            rts
        }}
    }

    uword player1_buttons       ; what genesis.update_inputs() found: the buttons that are down,
    uword player1_new_buttons   ; and those of them that were not down at the call before
    uword player2_buttons
    uword player2_new_buttons

    sub update_inputs() {
        ; -- once a frame: takes what the vertical blank read, and works out which
        ;    buttons have been pressed since the last call
        uword now = pad1
        player1_new_buttons = now & ~player1_buttons
        player1_buttons = now
        now = pad2
        player2_new_buttons = now & ~player2_buttons
        player2_buttons = now
    }

    asmsub read_pads() {
        ; -- reads both controllers into genesis.pad1 and genesis.pad2 (the vertical
        ;    blank does this; a program has no need to)
        %asm {{
            lea     $a10003,a0
            bsr.s   .one
            move.w  d0,genesis.pad1
            lea     $a10005,a0
            bsr.s   .one
            move.w  d0,genesis.pad2
            rts
            ; the controller answers with half of its buttons for each state of the
            ; select line (0 is "down"): C B right left down up, then start A - - down
            ; up; one of six buttons says so at the third change and then gives the
            ; other four
.one:       move.b  #$40,(a0)
            nop
            nop
            move.b  (a0),d0
            move.b  #$00,(a0)
            nop
            nop
            move.b  (a0),d1
            and.w   #$3f,d0
            and.w   #$30,d1
            lsl.w   #2,d1
            or.w    d1,d0
            move.b  #$40,(a0)
            nop
            nop
            move.b  #$00,(a0)
            nop
            nop
            move.b  #$40,(a0)
            nop
            nop
            move.b  #$00,(a0)
            nop
            nop
            move.b  (a0),d1
            and.b   #$0f,d1
            bne.s   .three
            move.b  #$40,(a0)
            nop
            nop
            move.b  (a0),d1
            and.w   #$0f,d1
            lsl.w   #8,d1
            or.w    d1,d0
            bra.s   .done
.three:     or.w    #$0f00,d0
.done:      move.b  #$40,(a0)
            not.w   d0
            and.w   #$0fff,d0
            rts
        }}
    }

    ; ---- the font ----
    asmsub font() -> long @D0 {
        ; -- where the library's font is in the ROM: 128 characters (OSCII codes 0 to
        ;    127) of eight bytes, a byte a row, the leftmost dot bit 7
        %asm {{
            move.l  #genesis.font_data,d0
            rts
        }}
    }

    %asm {{
genesis.font_data:
    }}
    %asminclude "library:genesis_font.asm"
    %asm {{
            even
    }}
}

sys {
    ; ------- lowlevel system routines --------

    const ubyte target = 87         ;  compilation target specifier.  87 = the Sega Genesis (p8p8)

    const ubyte SIZEOF_BOOL  = sizeof(bool)
    const ubyte SIZEOF_BYTE  = sizeof(byte)
    const ubyte SIZEOF_UBYTE = sizeof(ubyte)
    const ubyte SIZEOF_WORD  = sizeof(word)
    const ubyte SIZEOF_UWORD = sizeof(uword)
    const ubyte SIZEOF_LONG  = sizeof(long)
    const ubyte SIZEOF_POINTER = sizeof(&sys.wait)
    const ubyte SIZEOF_FLOAT = sizeof(float)
    const byte  MIN_BYTE     = -128
    const byte  MAX_BYTE     = 127
    const ubyte MIN_UBYTE    = 0
    const ubyte MAX_UBYTE    = 255
    const word  MIN_WORD     = -32768
    const word  MAX_WORD     = 32767
    const uword MIN_UWORD    = 0
    const uword MAX_UWORD    = 65535
    const long  MIN_LONG     = -2147483648
    const long  MAX_LONG     = 2147483647
    ; MIN_FLOAT and MAX_FLOAT are defined in the floats module if imported

    sub reset_system() {
        ; -- the program starts again, as when the machine's reset button is pressed
        %option noframe
        %asm {{
            move.w  #$2700,sr
            move.l  0,sp
            move.l  4,a0
            jmp     (a0)
        }}
    }

    sub poweroff_system() {
        sys.exit(0)
    }

    sub die(uword code, str message) {
        ; -- kill the program: the message is printed where a test sees it, then exit
        str @shared warning = iso:"\n\nPROGRAM DIED: "
        %asm {{
            lea     sys.die.warning,a0
.loop1:     move.b  (a0)+,d0
            beq.s   .done1
            move.b  d0,$ffffff
            bra.s   .loop1
.done1:     move.l  sys.die.message,a0
.loop2:     move.b  (a0)+,d0
            beq.s   .done2
            move.b  d0,$ffffff
            bra.s   .loop2
.done2:     move.b  #10,$ffffff
        }}
        exit(code as word)
    }

    uword entropy_state

    sub entropy() -> uword {
        ; -- 16 bits to seed a random generator with (math.rndseed).  Every call gives
        ;    another number.  From: the count of frames and where the picture's beam
        ;    is (so: from when the player pressed a button).
        ;    (Not in upstream's library: p8p8's own.)
        entropy_state ^= lsw(genesis.frames)
        entropy_state ^= peekw($c00008)
        entropy_state += $9e37
        entropy_state ^= entropy_state << 7
        entropy_state ^= entropy_state >> 9
        entropy_state ^= entropy_state << 8
        return entropy_state
    }

    asmsub wait(uword jiffies @D0) {
        ; --- wait the given number of vertical blanks (1/60th seconds; 1/50th on a PAL machine)
        %asm {{
            and.l   #$ffff,d0
            beq.s   .done
            add.l   genesis.frames,d0
.wait:      cmp.l   genesis.frames,d0
            bne.s   .wait
.done:      rts
        }}
    }

    asmsub waitvsync() {
        ; -- wait for the next vertical blank
        %asm {{
            move.l  genesis.frames,d0
.wait:      cmp.l   genesis.frames,d0
            beq.s   .wait
            rts
        }}
    }

    asmsub exit(word returnvalue @D0) {
        ; -- the program ends: the machine stands still with what is on the screen
        %asm {{
            jmp     p8_sys_startup.terminate
            ; !notreached!
        }}
    }

    sub set_carry() {
        %option noframe
        %asm {{
            ; set both C (comparison carry) and X (rotate carry) bits
            moveq  #$11,d0
            move.w  d0,ccr
        }}
    }

    sub clear_carry() {
        %option noframe
        %asm {{
            moveq  #0,d0
            move.w  d0,ccr
        }}
    }

    sub clear_irqd() {
        %option noframe
        %asm {{
            andi.w  #$f8ff,sr
        }}
    }

    sub set_irqd() {
        %option noframe
        %asm {{
            ori.w   #$0700,sr
        }}
    }

    asmsub memcopy(long source @A0, long tgt @A1, long count @D0) {
        ; Copy bytes from source to target. Allows long count.
        ; Bulk of the work uses long-aligned longword copies;
        ; pre-alignment and remainder bytes use individual byte copies.
        %asm {{
            movem.l  d2-d3,-(sp)
            move.l   d0,d2
            beq      .done

            ; check if both addresses share the same alignment offset
            move.l   a0,d0
            move.l   a1,d3
            eor.l    d3,d0
            andi.l   #3,d0
            bne      .bytes

            ; same alignment: pre-align both to a long boundary
            move.l   a0,d3
            and.w    #3,d3             ; d3 = offset (0-3)
            beq      .bulk
.loop_pre:
            move.b   (a0)+,(a1)+
            subq.l   #1,d2             ; track remaining count
            beq      .done
            move.l   a0,d3
            andi.l   #3,d3
            bne      .loop_pre

.bulk:
            move.l   d2,d3
            lsr.l    #2,d3             ; d3 = longword count
            beq      .rem
.loop_l:
            move.l   (a0)+,(a1)+
            subq.l   #1,d3
            bne      .loop_l

.rem:
            andi.l   #3,d2
            beq      .done
.loop_rem:
            move.b   (a0)+,(a1)+
            subq.l   #1,d2
            bne      .loop_rem
.done:
            movem.l  (sp)+,d2-d3
            rts

.bytes:
.loop_b:
            move.b   (a0)+,(a1)+
            subq.l   #1,d2
            bne      .loop_b
            movem.l  (sp)+,d2-d3
            rts
        }}
    }

    inline asmsub progstart() -> long @A0 {
        %asm {{
            lea  prog8_program_start,a0
        }}
    }

    inline asmsub progend() -> long @A0 {
        ; (the end of the program's variables in the RAM)
        %asm {{
            lea  prog8_program_end,a0
        }}
    }

    asmsub stack_size() -> long @D0 {
        ; -- Return the amount of stack space still available, in bytes.
        %asm {{
            move.l  sp,d0
            lea     prog8_program_end,a0
            sub.l   a0,d0
            rts
        }}
    }

    asmsub cpuAtLeast68020() -> bool @D0 {
        %asm {{
            moveq   #0,d0       ; the machine has a 68000
            rts
        }}
    }
}
