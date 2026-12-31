; Prog8 definitions for the Nintendo Entertainment System (p8p8's nes target):
; the machine's registers, the routine that runs in every vertical blank, and the
; start and the end of a program.
;
; The picture chip (the PPU) can only be written to while it draws nothing: in the
; vertical blank, some 2200 processor cycles sixty times a second.  So nothing in a
; program writes to it directly.  What is to change on the screen is put into a small
; list (the draw queue: nes.queue_tile and the others) and the routine of the vertical
; blank (in p8_sys_startup.init_system) writes it.  The sprites are a list in memory
; that goes to the PPU as a whole in every blank.

%option no_symbol_prefixing, ignore_unused

nes {
    ; ---- the PPU ----
    &ubyte PPUCTRL   = $2000
    &ubyte PPUMASK   = $2001
    &ubyte PPUSTATUS = $2002
    &ubyte OAMADDR   = $2003
    &ubyte OAMDATA   = $2004
    &ubyte PPUSCROLL = $2005
    &ubyte PPUADDR   = $2006
    &ubyte PPUDATA   = $2007
    ; ---- the APU and the controllers ----
    &ubyte SQ1_VOL   = $4000
    &ubyte SQ1_SWEEP = $4001
    &ubyte SQ1_LO    = $4002
    &ubyte SQ1_HI    = $4003
    &ubyte SQ2_VOL   = $4004
    &ubyte SQ2_SWEEP = $4005
    &ubyte SQ2_LO    = $4006
    &ubyte SQ2_HI    = $4007
    &ubyte TRI_LINEAR = $4008
    &ubyte TRI_LO    = $400a
    &ubyte TRI_HI    = $400b
    &ubyte NOISE_VOL = $400c
    &ubyte NOISE_LO  = $400e
    &ubyte NOISE_HI  = $400f
    &ubyte DMC_FREQ  = $4010
    &ubyte OAMDMA    = $4014
    &ubyte SND_CHN   = $4015
    &ubyte JOY1      = $4016
    &ubyte JOY2      = $4017

    ; the buttons of a controller, as nes.pad() gives them
    const ubyte PAD_A      = $80
    const ubyte PAD_B      = $40
    const ubyte PAD_SELECT = $20
    const ubyte PAD_START  = $10
    const ubyte PAD_UP     = $08
    const ubyte PAD_DOWN   = $04
    const ubyte PAD_LEFT   = $02
    const ubyte PAD_RIGHT  = $01

    ; ---- what a test's runner reads (the stack's far end, which a program does not reach) ----
    ; A ring of 32 characters: the program puts one at ECHO_HEAD (modulo 32) and then
    ; adds 1 to it; the runner reads up to there and says in ECHO_TAIL how far it got.
    const uword ECHO_HEAD  = $0100      ; how many characters the program has put
    const uword ECHO_TAIL  = $0101      ; how many the runner has taken
    const uword ECHO_TEXT  = $0102      ; the ring
    const uword ECHO_ON    = $0122      ; not 0: the runner is there (startup.asm sets it)
    const uword ECHO_DONE  = $0123      ; $a5 when the program has ended
    const uword ECHO_CODE  = $0124      ;   and its exit code
    const ubyte ECHO_MAX   = 32

    ; ---- the draw queue: what the vertical blank writes to the PPU ----
    ; Three kinds of entries, told apart by the first byte's top bits:
    ;   high, low, value                       one byte at that address of the PPU
    ;   high|$80, low, count, value            that byte count times
    ;   high|$c0, low, count, pointer (2)      count bytes from the program's memory
    ; With the count's top bit set, a run goes down the screen (every 32nd address).
    ; The pointer is the data's address + count - 256 (the copy counts up to 0).
    ; A vertical blank has the time for some 1300 cycles of this: every entry has a
    ; cost (in units of 8 cycles), and queueing waits for the next frame when the
    ; bytes or the time are used up.
    ; All of this is at addresses of its own, below the program's variables
    ; ($0300-$033f): a program clears its variables when it starts, after the
    ; library has started the screen.
    const ubyte QUEUE_MAX = 48
    const ubyte COST_MAX = 160
    const ubyte RUN_MAX = 64            ; the longest run of bytes from memory in one entry
    &ubyte[QUEUE_MAX] queue = $0300
    &ubyte queue_used = $0330   ; in bytes
    &ubyte queue_busy = $0331   ; not 0: the vertical blank leaves the PPU alone
    &ubyte ctrl       = $0332   ; what PPUCTRL and PPUMASK are set to in every blank
    &ubyte mask       = $0333
    &ubyte scroll_y   = $0334
    &ubyte frames_lo  = $0335   ; counts the vertical blanks (60 a second; 50 on a PAL machine)
    &ubyte frames_mid = $0336
    &ubyte frames_hi  = $0337
    &ubyte scroll_x   = $0338
    &ubyte queue_cost = $0339   ; the time that the list takes, in units of 8 cycles

    &ubyte[256] oam = $0200     ; the sprites' list: y, tile, attributes, x for each of 64

    const ubyte SPRITE_FLIP_H = $40     ; a sprite's attributes: these and its colour set (0-3)
    const ubyte SPRITE_FLIP_V = $80
    const ubyte SPRITE_BEHIND = $20     ; behind the background

    ; what queue_add puts into the list
    ubyte @shared q_high
    ubyte @shared q_low
    ubyte @shared q_count
    ubyte @shared q_value
    uword @shared q_data

    asmsub queue_add(ubyte kind @A) clobbers(A,X,Y) {
        ; -- the entry that q_high, q_low and the others describe goes into the list.
        ;    kind 0: the byte q_value; 1: q_count times q_value; 2: q_count bytes from
        ;    q_data (RUN_MAX at most; they are read in the vertical blank, so they must
        ;    still be there then).  q_count is 1 to 127, with $80 added for a run downwards.
        ;    Waits for the next frame when the list is full.
        %asm {{
            tax
            lda  q_count
            and  #$7f
            cpx  #1
            bcc  _one
            beq  +
            asl  a                      ; from memory: 16 cycles a byte
+           clc
            adc  #8
            bne  +
_one        lda  #6
+           sta  _cost
_wait       lda  queue_used
            clc
            adc  _sizes,x
            cmp  #QUEUE_MAX+1
            bcs  _wait
            lda  queue_cost
            adc  _cost
            bcs  _wait
            cmp  #COST_MAX+1
            bcs  _wait
            inc  queue_busy             ; (a blank that came just now has emptied the list: there is room)
            ldy  queue_used
            lda  q_low
            sta  queue+1,y
            cpx  #1
            bcc  _put
            lda  q_count
            sta  queue+2,y
            cpx  #2
            bcs  _copy
            lda  q_value
            sta  queue+3,y
            lda  q_high
            and  #$3f
            ora  #$80
            bne  _end
_copy       lda  q_count
            and  #$7f
            clc
            adc  q_data
            sta  queue+3,y
            lda  q_data+1
            adc  #$ff
            sta  queue+4,y
            lda  q_high
            ora  #$c0
            bne  _end
_put        lda  q_value
            sta  queue+2,y
            lda  q_high
            and  #$3f
_end        sta  queue,y
            tya
            clc
            adc  _sizes,x
            sta  queue_used
            lda  queue_cost
            clc
            adc  _cost
            sta  queue_cost
            dec  queue_busy
            rts
_sizes      .byte  3, 4, 5
            .section BSS
_cost       .byte  ?
            .send BSS
            ; !notreached!
        }}
    }

    asmsub put(ubyte high @A, ubyte low @X, ubyte value @Y) clobbers(A,X,Y) {
        ; -- a byte for the PPU's memory at that address
        %asm {{
            sta  q_high
            stx  q_low
            sty  q_value
            lda  #0
            jmp  queue_add
        }}
    }

    asmsub await_draw_queue() clobbers(A) {
        ; -- waits until everything in the list is on the screen
        %asm {{
-           lda  queue_used
            bne  -
            rts
        }}
    }

    asmsub tile_address(ubyte column @X, ubyte row @Y) {
        ; -- q_high and q_low for that place of the background: columns 0 to 31 and rows
        ;    0 to 29 of the first table, columns 32 to 63 are the second.  A, X, Y are kept.
        %asm {{
            pha
            tya
            lsr  a
            lsr  a
            lsr  a
            ora  #$20
            sta  q_high
            txa
            and  #$20
            beq  +
            lda  q_high
            ora  #$04
            sta  q_high
+           tya
            asl  a
            asl  a
            asl  a
            asl  a
            asl  a
            sta  q_low
            txa
            and  #$1f
            ora  q_low
            sta  q_low
            pla
            rts
        }}
    }

    asmsub queue_tile(ubyte column @X, ubyte row @Y, ubyte tile @A) clobbers(A,X,Y) {
        ; -- a tile of the background
        %asm {{
            jsr  tile_address
            sta  q_value
            lda  #0
            jmp  queue_add
        }}
    }

    asmsub queue_fill(ubyte column @X, ubyte row @Y, ubyte tile @A, ubyte count @R0) clobbers(A,X,Y) {
        ; -- the same tile count times (1 to 127), to the right
        %asm {{
            jsr  tile_address
            sta  q_value
            lda  cx16.r0L
            and  #$7f
_fill       sta  q_count
            lda  #1
            jmp  queue_add
        }}
    }

    asmsub queue_fill_down(ubyte column @X, ubyte row @Y, ubyte tile @A, ubyte count @R0) clobbers(A,X,Y) {
        ; -- the same tile count times (1 to 30), downwards
        %asm {{
            jsr  tile_address
            sta  q_value
            lda  cx16.r0L
            ora  #$80
            jmp  queue_fill._fill
        }}
    }

    asmsub queue_tiles(ubyte column @X, ubyte row @Y, uword data @R0, ubyte count @A) clobbers(A,X,Y) {
        ; -- count tiles (1 to RUN_MAX) from memory, to the right.  They are read when
        ;    they are drawn: they must be there until then (await_draw_queue).
        %asm {{
            jsr  tile_address
_run        sta  q_count
            lda  cx16.r0L
            sta  q_data
            lda  cx16.r0H
            sta  q_data+1
            lda  #2
            jmp  queue_add
        }}
    }

    asmsub queue_tiles_down(ubyte column @X, ubyte row @Y, uword data @R0, ubyte count @A) clobbers(A,X,Y) {
        ; -- count tiles (1 to 30) from memory, downwards
        %asm {{
            jsr  tile_address
            ora  #$80
            jmp  queue_tiles._run
        }}
    }

    asmsub queue_text(ubyte column @X, ubyte row @Y, str text @R0) clobbers(A,X,Y) {
        ; -- a text (of RUN_MAX characters at most) at that place of the background: the
        ;    library's font has the characters at their codes.  No cursor, no line ends.
        %asm {{
            stx  P8ZP_SCRATCH_REG
            sty  P8ZP_SCRATCH_B1
            ldy  #0
-           lda  (cx16.r0),y
            beq  +
            iny
            cpy  #RUN_MAX
            bcc  -
+           tya
            beq  +
            ldx  P8ZP_SCRATCH_REG
            ldy  P8ZP_SCRATCH_B1
            jmp  queue_tiles
+           rts
        }}
    }

    asmsub queue_attribute(ubyte column @X, ubyte row @Y, ubyte value @A) clobbers(A,X,Y) {
        ; -- the colour sets of a square of 4 by 4 tiles: column 0 to 7, row 0 to 7 (the
        ;    last is half a square).  Two bits for each quarter of 2 by 2 tiles:
        ;    %(lower right)(lower left)(upper right)(upper left).
        %asm {{
            sta  q_value
            tya
            asl  a
            asl  a
            asl  a
            sta  q_low
            txa
            and  #7
            ora  q_low
            ora  #$c0
            sta  q_low
            lda  #$23
            sta  q_high
            lda  #0
            jmp  queue_add
        }}
    }

    asmsub queue_palette(ubyte index @X, ubyte colour @A) clobbers(A,X,Y) {
        ; -- one of the 32 colours: index 0 to 15 are the background's four sets of
        ;    four, 16 to 31 the sprites'.  The first of every set is the screen's colour
        ;    (index 0); for the sprites it is the transparent one.  The colour is one of
        ;    the machine's 64 ($0f black, $30 white, $16 red, $2a green, $12 blue).
        %asm {{
            sta  q_value
            stx  q_low
            lda  #$3f
            sta  q_high
            lda  #0
            jmp  queue_add
        }}
    }

    asmsub queue_palettes(uword data @AY) clobbers(A,X,Y) {
        ; -- all 32 colours from memory
        %asm {{
            sta  q_data
            sty  q_data+1
            lda  #$3f
            sta  q_high
            lda  #0
            sta  q_low
            lda  #32
            sta  q_count
            lda  #2
            jmp  queue_add
        }}
    }

    asmsub queue_patterns(ubyte tile @X, ubyte table @Y, uword data @R0, ubyte count @A) clobbers(A,X,Y) {
        ; -- the pictures of count tiles, from that tile on, from memory: 16 bytes each
        ;    (8 rows of the first bit plane, then 8 of the second).  Table 0 is the
        ;    background's (the library's font is tiles 0 to 255 of it), 1 the sprites'.
        ;    Four tiles go in a frame; for many, see screen_off and vram_copy.
        ;    The data is read when it is drawn (await_draw_queue).  r0 is changed.
        %asm {{
            sta  _count
            tya
            asl  a
            asl  a
            asl  a
            asl  a
            sta  q_high
            txa
            lsr  a
            lsr  a
            lsr  a
            lsr  a
            ora  q_high
            sta  q_high
            txa
            asl  a
            asl  a
            asl  a
            asl  a
            sta  q_low
_more       lda  _count
            bne  +
            rts
+           cmp  #5
            bcc  +
            lda  #4
+           sta  _now
            asl  a
            asl  a
            asl  a
            asl  a
            sta  q_count
            lda  cx16.r0L
            sta  q_data
            lda  cx16.r0H
            sta  q_data+1
            lda  #2
            jsr  queue_add
            lda  q_count                ; on to the next four
            clc
            adc  cx16.r0L
            sta  cx16.r0L
            bcc  +
            inc  cx16.r0H
+           lda  q_count
            clc
            adc  q_low
            sta  q_low
            bcc  +
            inc  q_high
+           lda  _count
            sec
            sbc  _now
            sta  _count
            jmp  _more
            .section BSS
_count      .byte  ?
_now        .byte  ?
            .send BSS
            ; !notreached!
        }}
    }

    ; ---- the sprites ----
    ; Their list is the page at $0200 (nes.oam), which goes to the PPU in every
    ; vertical blank: what is set here is on the screen in the next frame.  A sprite is
    ; one tile of 8 by 8 from the second table of pictures; it is drawn one line below
    ; its y, and with y from 239 on it is not on the screen.

    asmsub sprite_position(ubyte number @A, ubyte x @X, ubyte y @Y) clobbers(A,X,Y) {
        %asm {{
            stx  P8ZP_SCRATCH_REG
            asl  a
            asl  a
            tax
            tya
            sta  oam,x
            lda  P8ZP_SCRATCH_REG
            sta  oam+3,x
            rts
        }}
    }

    asmsub sprite_tile(ubyte number @A, ubyte tile @X, ubyte attributes @Y) clobbers(A,X,Y) {
        ; -- the tile of a sprite, and its colour set (0 to 3) with SPRITE_FLIP_H,
        ;    SPRITE_FLIP_V and SPRITE_BEHIND added
        %asm {{
            stx  P8ZP_SCRATCH_REG
            asl  a
            asl  a
            tax
            tya
            sta  oam+2,x
            lda  P8ZP_SCRATCH_REG
            sta  oam+1,x
            rts
        }}
    }

    asmsub sprite_hide(ubyte number @A) clobbers(A,X) {
        %asm {{
            asl  a
            asl  a
            tax
            lda  #$ff
            sta  oam,x
            rts
        }}
    }

    asmsub hide_sprites() clobbers(A,X) {
        ; -- none of the 64 is on the screen
        %asm {{
            ldx  #0
            lda  #$ff
-           sta  oam,x
            inx
            inx
            inx
            inx
            bne  -
            rts
        }}
    }

    ; ---- the screen as a whole ----

    asmsub scroll(uword x @AY, ubyte y @X) {
        ; -- the place of the background's two tables (side by side, 512 pixels) that
        ;    is the screen's upper left corner: x 0 to 511, y 0 to 239.
        ;    The text screen (textio) scrolls by setting y itself.
        %asm {{
            sta  scroll_x
            stx  scroll_y
            tya
            lsr  a
            lda  ctrl
            and  #%11111110
            adc  #0
            sta  ctrl
            rts
        }}
    }

    asmsub screen_off() clobbers(A) {
        ; -- nothing is shown, and the vertical blank leaves the PPU alone, until
        ;    screen_on: meanwhile the program can write to the PPU itself, as much
        ;    as it wants (vram_address, vram_copy, or nes.PPUADDR and nes.PPUDATA).
        ;    Nothing can be queued meanwhile.
        %asm {{
            jsr  await_draw_queue
            inc  queue_busy
            lda  #0
            sta  PPUMASK
            rts
        }}
    }

    asmsub font() -> uword @AY {
        ; -- where the library's font is in the program: 128 characters (OSCII codes
        ;    0 to 127) of eight bytes, a byte a row, the leftmost dot bit 7
        %asm {{
            lda  #<p8_sys_startup.init_system._font
            ldy  #>p8_sys_startup.init_system._font
            rts
        }}
    }

    asmsub screen_on() {
        %asm {{
            dec  queue_busy
            rts
        }}
    }

    asmsub vram_address(uword address @AY) {
        ; -- where the next write to nes.PPUDATA goes, while the screen is off
        %asm {{
            bit  PPUSTATUS
            sty  PPUADDR
            sta  PPUADDR
            rts
        }}
    }

    asmsub vram_copy(uword data @R0, uword count @AY) clobbers(A,X,Y) {
        ; -- count bytes from memory to the PPU, from vram_address on, while the screen
        ;    is off.  r0 is changed.
        %asm {{
            tax                         ; X: the bytes of the last, partial page
            sty  P8ZP_SCRATCH_REG       ; whole pages
            ldy  #0
            lda  P8ZP_SCRATCH_REG
            beq  _rest
-           lda  (cx16.r0),y
            sta  PPUDATA
            iny
            bne  -
            inc  cx16.r0H
            dec  P8ZP_SCRATCH_REG
            bne  -
_rest       cpx  #0
            beq  +
-           lda  (cx16.r0),y
            sta  PPUDATA
            iny
            dex
            bne  -
+           rts
        }}
    }

    ; ---- sound ----
    ; A channel's pitch is its period: the frequency is 111860.8 / (period + 1) Hz for
    ; the two square waves (PAL: 103912.5) and half of that for the triangle.

    asmsub tone(ubyte channel @X, uword period @R0, ubyte volume @A) clobbers(A,X,Y) {
        ; -- channel 0 and 1 are the square waves: volume 0 (silent) to 15, the wave
        ;    high for half of its time (nes.SQ1_VOL's top two bits are other shapes).
        ;    Channel 2 is the triangle, which is only on or off (volume 0 or not).
        ;    The period is 0 to 2047; under 8 the square waves are silent.
        %asm {{
            cpx  #2
            bcs  _triangle
            and  #$0f
            ora  #%10110000             ; half the wave high, a volume that stays
            pha
            txa
            asl  a
            asl  a
            tax
            pla
            sta  SQ1_VOL,x
            lda  #%00001000             ; no sweep
            sta  SQ1_SWEEP,x
            lda  cx16.r0L
            sta  SQ1_LO,x
            lda  cx16.r0H
            and  #7
            sta  SQ1_HI,x
            rts
_triangle   tay
            beq  +
            ldy  #$ff
+           tya
            ora  #$80
            sta  TRI_LINEAR
            lda  cx16.r0L
            sta  TRI_LO
            lda  cx16.r0H
            and  #7
            sta  TRI_HI
            rts
        }}
    }

    asmsub noise(ubyte period @X, ubyte volume @A) clobbers(A,X) {
        ; -- the noise channel: period 0 (a hiss) to 15 (a rumble), volume 0 to 15
        %asm {{
            and  #$0f
            ora  #%00110000
            sta  NOISE_VOL
            txa
            and  #$0f
            sta  NOISE_LO
            lda  #0
            sta  NOISE_HI
            rts
        }}
    }

    asmsub sound_off() clobbers(A) {
        ; -- all channels are silent
        %asm {{
            lda  #%00110000
            sta  SQ1_VOL
            sta  SQ2_VOL
            sta  NOISE_VOL
            lda  #$80
            sta  TRI_LINEAR
            rts
        }}
    }

    asmsub echo(ubyte character @A) {
        ; -- a character for the test's runner, when there is one.  A, X and Y are kept.
        %asm {{
            pha
            lda  ECHO_ON
            beq  _none
            stx  _x
-           lda  ECHO_HEAD
            sec
            sbc  ECHO_TAIL
            cmp  #ECHO_MAX
            bcs  -                      ; (the runner takes them between two frames)
            lda  ECHO_HEAD
            and  #ECHO_MAX-1
            tax
            pla
            pha
            sta  ECHO_TEXT,x
            inc  ECHO_HEAD              ; (only now is the character there for the runner)
            ldx  _x
_none       pla
            rts
            .section BSS
_x          .byte  ?
            .send BSS
            ; !notreached!
        }}
    }

    asmsub pad(ubyte number @A) clobbers(X,Y) -> ubyte @A {
        ; -- the buttons of controller 0 or 1 that are down now (PAD_A and the others).
        ;    A Famicom's controllers at its expansion port are read as well (the second
        ;    bit of what the port gives), and the controller is read until two readings
        ;    are the same: the sample channel, when it plays, can spoil one.
        %asm {{
            tax
-           jsr  _read
            sta  P8ZP_SCRATCH_REG
            jsr  _read
            cmp  P8ZP_SCRATCH_REG
            bne  -
            rts
_read       ldy  #1
            sty  $4016
            dey
            sty  $4016
            ldy  #8
-           lda  $4016,x
            and  #%00000011
            cmp  #1                     ; (carry: one of the two bits)
            rol  P8ZP_SCRATCH_B1
            dey
            bne  -
            lda  P8ZP_SCRATCH_B1
            rts
        }}
    }

    ; ---- a routine of the program's in the vertical blank ----
    const uword VBLANK_HOOK = $0126     ; its address (the high byte 0: none)

    asmsub on_vblank(uword routine @AY) {
        ; -- From now on the vertical blank's routine calls this one in every blank,
        ;    after the sprites' list has gone to the PPU and before the draw queue:
        ;    nes.on_vblank(&main.blank).  0 ends it.  The routine may write to the PPU;
        ;    the library sets the scroll position, PPUCTRL and PPUMASK afterwards (from
        ;    nes.scroll_x, scroll_y, ctrl and mask).  It has some 1600 cycles, less what
        ;    the draw queue holds.  It interrupts the program anywhere: it must leave
        ;    the zero page's scratch cells and cx16.r0-r15 as they are (assembly that
        ;    uses A, X, Y and its own variables does), and on the nesmmc1 target it
        ;    must be in the main program and call nothing in a bank.  It is not called
        ;    in a blank in which the draw queue is being added to or txt.clear() runs.
        %asm {{
            pha
            lda  #0
            sta  nes.VBLANK_HOOK+1
            pla
            sta  nes.VBLANK_HOOK
            sty  nes.VBLANK_HOOK+1
            rts
        }}
    }

    ; ---- (nesmmc1) the cartridge ----
    ; The last page of the cartridge's RAM is not the variables': it keeps what is
    ; written there when the machine is switched off (the header says "battery"), for
    ; high scores and saved games.  Nothing clears it: a program checks what it finds.
    &ubyte[256] save = $7f00

    &ubyte prg_bank_value = $033e      ; (nesmmc1) the overlay whose bank is in the window

    asmsub prg_bank(ubyte overlay @A) clobbers(A) {
        ; -- (nesmmc1 only) the bank of that overlay, 1 to 15, into the window at
        ;    $8000-$bfff: for the main program to read what an overlay has as data.
        ;    It stays chosen while the main program runs, also across calls into overlays.
        %asm {{
            jmp  p8_prg_bank
        }}
    }

    ; What update_inputs() leaves, to be tested with PAD_A and the others:
    ;   nes.update_inputs()                                 ; once a frame
    ;   if nes.player1_buttons & nes.PAD_LEFT != 0  ...     ; held down
    ;   if nes.player1_new_buttons & nes.PAD_A != 0  ...    ; pressed since the last call
    &ubyte player1_buttons     = $033a
    &ubyte player2_buttons     = $033b
    &ubyte player1_new_buttons = $033c
    &ubyte player2_new_buttons = $033d

    asmsub update_inputs() clobbers(A,X,Y) {
        ; -- reads both controllers into the four variables above
        %asm {{
            lda  #1
            jsr  _one
            lda  #0
_one        pha
            jsr  pad
            tay
            pla
            tax
            lda  player1_buttons,x
            eor  #$ff
            sta  player1_new_buttons,x
            tya
            sta  player1_buttons,x
            and  player1_new_buttons,x
            sta  player1_new_buttons,x
            rts
        }}
    }
}

cbm {
    ; The few routines of a Commodore machine's ROM that the modules all machines share
    ; call by these names.

    asmsub CHROUT(ubyte character @A) {
        %asm {{
            jmp  txt.chrout
        }}
    }

    asmsub CHRIN() -> ubyte @A {
        ; -- there is no keyboard: a line that is empty
        %asm {{
            lda  #13
            rts
        }}
    }

    asmsub GETIN() -> bool @Pc, ubyte @A {
        ; -- there is no keyboard: no key
        %asm {{
            lda  #0
            clc
            rts
        }}
    }

    inline asmsub GETIN2() -> ubyte @A {
        %asm {{
            lda  #0
        }}
    }

    asmsub RDTIM16() -> uword @AY {
        ; -- the low 16 bits of the count of vertical blanks
        %asm {{
-           ldy  nes.frames_mid
            lda  nes.frames_lo
            cpy  nes.frames_mid
            bne  -
            rts
        }}
    }
}

%import shared_sys_functions
%import shared_endian_helpers

sys {
    ; ------- lowlevel system routines --------

    const ubyte target = 85         ;  compilation target specifier.  85 = the NES (p8p8)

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
    ; MIN_FLOAT and MAX_FLOAT are defined in the floats module if imported

    asmsub reset_system() {
        ; -- as the machine's reset button does
        %asm {{
            sei
            lda  #0
            sta  $2000
            jmp  ($fffc)
        }}
    }

    uword entropy_state

    sub entropy() -> uword {
        ; -- 16 bits to seed a random generator with (math.rndseed).  Every call gives
        ;    another number.  From: the count of vertical blanks, which at the first call
        ;    is the same at every start: call it after the player has pressed something.
        ;    (Not in upstream's library: p8p8's own.)
        entropy_state ^= mkword(nes.frames_mid ^ nes.frames_lo, nes.frames_lo)
        entropy_state += $9e37
        entropy_state ^= entropy_state << 7
        entropy_state ^= entropy_state >> 9
        entropy_state ^= entropy_state << 8
        return entropy_state
    }

    asmsub wait(uword jiffies @AY) {
        ; --- wait the given number of vertical blanks (1/60th seconds; 1/50th on a PAL machine)
        %asm {{
            sta  P8ZP_SCRATCH_W1
            sty  P8ZP_SCRATCH_W1+1
_loop       lda  P8ZP_SCRATCH_W1
            ora  P8ZP_SCRATCH_W1+1
            bne  +
            rts
+           lda  nes.frames_lo
-           cmp  nes.frames_lo
            beq  -
            lda  P8ZP_SCRATCH_W1
            bne  +
            dec  P8ZP_SCRATCH_W1+1
+           dec  P8ZP_SCRATCH_W1
            jmp  _loop
        }}
    }

    asmsub waitvsync() clobbers(A) {
        ; --- wait for the next vertical blank (its routine has run when this returns)
        %asm {{
            lda  nes.frames_lo
-           cmp  nes.frames_lo
            beq  -
            rts
        }}
    }

    asmsub exit(ubyte returnvalue @A) {
        ; -- immediately exit the program with a return code in the A register
        %asm {{
            ldx  #$ff
            txs
            jmp  p8_sys_startup.cleanup_at_exit
        }}
    }

    inline asmsub push_returnaddress(uword address @XY) {
        %asm {{
            ; push like JSR would:  address-1,  MSB first then LSB
            cpx  #0
            bne  +
            dey
+           dex
            tya
            pha
            txa
            pha
        }}
    }

    asmsub get_as_returnaddress(uword address @XY) -> uword @AX {
        %asm {{
            ; return the address like JSR would push onto the stack:  address-1,  MSB first then LSB
            cpx  #0
            bne  +
            dey
+           dex
            tya
            rts
        }}
    }

    sub cpu_is_65816() -> bool {
        ; Returns true when you have a 65816 cpu, false when it's a 6502.
        return false
    }
}

cx16 {
    ; the sixteen virtual 16-bit registers that the CX16 has defined in the zeropage;
    ; they are in the zero page here as well, from $02.
; the sixteen virtual 16-bit registers in both normal unsigned mode and signed mode (s)
    &uword r0  = $0002
    &uword r1  = $0004
    &uword r2  = $0006
    &uword r3  = $0008
    &uword r4  = $000a
    &uword r5  = $000c
    &uword r6  = $000e
    &uword r7  = $0010
    &uword r8  = $0012
    &uword r9  = $0014
    &uword r10 = $0016
    &uword r11 = $0018
    &uword r12 = $001a
    &uword r13 = $001c
    &uword r14 = $001e
    &uword r15 = $0020

    ; signed word versions
    &word r0s  = $0002
    &word r1s  = $0004
    &word r2s  = $0006
    &word r3s  = $0008
    &word r4s  = $000a
    &word r5s  = $000c
    &word r6s  = $000e
    &word r7s  = $0010
    &word r8s  = $0012
    &word r9s  = $0014
    &word r10s = $0016
    &word r11s = $0018
    &word r12s = $001a
    &word r13s = $001c
    &word r14s = $001e
    &word r15s = $0020

    ; signed long versions
    &long r0r1sl = $0002
    &long r2r3sl = $0006
    &long r4r5sl = $000a
    &long r6r7sl = $000e
    &long r8r9sl = $0012
    &long r10r11sl = $0016
    &long r12r13sl = $001a
    &long r14r15sl = $001e

    ; ubyte versions (low and high bytes)
    &ubyte r0L  = $0002
    &ubyte r1L  = $0004
    &ubyte r2L  = $0006
    &ubyte r3L  = $0008
    &ubyte r4L  = $000a
    &ubyte r5L  = $000c
    &ubyte r6L  = $000e
    &ubyte r7L  = $0010
    &ubyte r8L  = $0012
    &ubyte r9L  = $0014
    &ubyte r10L = $0016
    &ubyte r11L = $0018
    &ubyte r12L = $001a
    &ubyte r13L = $001c
    &ubyte r14L = $001e
    &ubyte r15L = $0020

    &ubyte r0H  = $0003
    &ubyte r1H  = $0005
    &ubyte r2H  = $0007
    &ubyte r3H  = $0009
    &ubyte r4H  = $000b
    &ubyte r5H  = $000d
    &ubyte r6H  = $000f
    &ubyte r7H  = $0011
    &ubyte r8H  = $0013
    &ubyte r9H  = $0015
    &ubyte r10H = $0017
    &ubyte r11H = $0019
    &ubyte r12H = $001b
    &ubyte r13H = $001d
    &ubyte r14H = $001f
    &ubyte r15H = $0021

    ; signed byte versions (low and high bytes)
    &byte r0sL  = $0002
    &byte r1sL  = $0004
    &byte r2sL  = $0006
    &byte r3sL  = $0008
    &byte r4sL  = $000a
    &byte r5sL  = $000c
    &byte r6sL  = $000e
    &byte r7sL  = $0010
    &byte r8sL  = $0012
    &byte r9sL  = $0014
    &byte r10sL = $0016
    &byte r11sL = $0018
    &byte r12sL = $001a
    &byte r13sL = $001c
    &byte r14sL = $001e
    &byte r15sL = $0020

    &byte r0sH  = $0003
    &byte r1sH  = $0005
    &byte r2sH  = $0007
    &byte r3sH  = $0009
    &byte r4sH  = $000b
    &byte r5sH  = $000d
    &byte r6sH  = $000f
    &byte r7sH  = $0011
    &byte r8sH  = $0013
    &byte r9sH  = $0015
    &byte r10sH = $0017
    &byte r11sH = $0019
    &byte r12sH = $001b
    &byte r13sH = $001d
    &byte r14sH = $001f
    &byte r15sH = $0021

    ; boolean versions
    &bool r0bL  = $0002
    &bool r1bL  = $0004
    &bool r2bL  = $0006
    &bool r3bL  = $0008
    &bool r4bL  = $000a
    &bool r5bL  = $000c
    &bool r6bL  = $000e
    &bool r7bL  = $0010
    &bool r8bL  = $0012
    &bool r9bL  = $0014
    &bool r10bL = $0016
    &bool r11bL = $0018
    &bool r12bL = $001a
    &bool r13bL = $001c
    &bool r14bL = $001e
    &bool r15bL = $0020

    &bool r0bH  = $0003
    &bool r1bH  = $0005
    &bool r2bH  = $0007
    &bool r3bH  = $0009
    &bool r4bH  = $000b
    &bool r5bH  = $000d
    &bool r6bH  = $000f
    &bool r7bH  = $0011
    &bool r8bH  = $0013
    &bool r9bH  = $0015
    &bool r10bH = $0017
    &bool r11bH = $0019
    &bool r12bH = $001b
    &bool r13bH = $001d
    &bool r14bH = $001f
    &bool r15bH = $0021


    asmsub save_virtual_registers() clobbers(A,Y) {
        %asm {{
            ldy  #31
    -       lda  cx16.r0,y
            sta  _cx16_vreg_storage,y
            dey
            bpl  -
            rts

            .section BSS
    _cx16_vreg_storage
            .word ?,?,?,?,?,?,?,?
            .word ?,?,?,?,?,?,?,?
            .send BSS
            ; !notreached!
        }}
    }

    asmsub restore_virtual_registers() clobbers(A,Y) {
        %asm {{
            ldy  #31
    -       lda  save_virtual_registers._cx16_vreg_storage,y
            sta  cx16.r0,y
            dey
            bpl  -
            rts
        }}
    }
}

p8_sys_startup {
    ; program startup and shutdown machinery.

    asmsub init_system() {
        ; -- The screen is made ready: the font into the cartridge's CHR RAM (tiles 0 to
        ;    127 are the characters), the colours, an empty screen; then the vertical
        ;    blank's routine is switched on.  Rendering is off while this runs
        ;    (startup.asm), so the PPU can be written to.
        %asm {{
            ; the font: a character's eight rows are the tile's first bit plane, the
            ; second is empty (so a character has colour 1 on colour 0).  Tiles 0 to
            ; 127 are the characters, 128 to 255 the same reversed.
            bit  $2002
            lda  #0
            sta  $2006
            sta  $2006
            sta  P8ZP_SCRATCH_B1
_pass       lda  #<_font
            sta  P8ZP_SCRATCH_W1
            lda  #>_font
            sta  P8ZP_SCRATCH_W1+1
            ldx  #128
_tile       ldy  #0
-           lda  (P8ZP_SCRATCH_W1),y
            eor  P8ZP_SCRATCH_B1
            sta  $2007
            iny
            cpy  #8
            bne  -
            lda  #0
-           sta  $2007
            dey
            bne  -
            lda  P8ZP_SCRATCH_W1
            clc
            adc  #8
            sta  P8ZP_SCRATCH_W1
            bcc  +
            inc  P8ZP_SCRATCH_W1+1
+           dex
            bne  _tile
            lda  P8ZP_SCRATCH_B1
            eor  #$ff
            sta  P8ZP_SCRATCH_B1
            bne  _pass
            ; the colours: black and white for the screen, and for the sprites
            lda  #$3f
            sta  $2006
            stx  $2006
            ldy  #8
-           lda  #$0f
            sta  $2007
            lda  #$30
            sta  $2007
            lda  #$10
            sta  $2007
            lda  #$00
            sta  $2007
            dey
            bne  -
            ; the screen: spaces, and the first of the four colour sets everywhere
            lda  #$20
            sta  $2006
            stx  $2006
            lda  #' '
            ldy  #4
-           sta  $2007
            inx
            bne  -
            dey
            bne  -
            lda  #$23
            sta  $2006
            lda  #$c0
            sta  $2006
            lda  #0
            ldx  #64
-           sta  $2007
            dex
            bne  -
            ; no sprite is on the screen: all 64 are below its last line
            lda  #$ff
-           sta  $0200,x
            inx
            bne  -
            lda  #%00011110         ; the background and the sprites are shown, their left column too
            sta  nes.mask
            lda  #%00001111         ; the four sound channels can be heard (they are silent now)
            sta  $4015
            lda  #%10001000         ; the vertical blank calls the routine below; the sprites'
            sta  nes.ctrl           ;   pictures are the second table's
            sta  $2000
            rts

            ; ---- the routine of the vertical blank (the NMI): the list goes to the PPU ----
_nmi        pha
            txa
            pha
            tya
            pha
            inc  nes.frames_lo
            bne  +
            inc  nes.frames_mid
            bne  +
            inc  nes.frames_hi
+           lda  #0                 ; the sprites' list (the page at $0200) to the PPU
            sta  $2003
            lda  #2
            sta  $4014
            lda  nes.queue_busy
            bne  _done
            ; the program's own routine for the blank (nes.on_vblank), then the queue
            lda  nes.VBLANK_HOOK+1
            beq  +
            jsr  _hook
+           bit  $2002
            ldx  #0
_next       cpx  nes.queue_used
            bcs  _written
            lda  nes.queue,x
            bmi  _run
            sta  $2006
            lda  nes.queue+1,x
            sta  $2006
            lda  nes.queue+2,x
            sta  $2007
            inx
            inx
            inx
            bne  _next
_run        tay                     ; a run: of one byte, or (both top bits) from memory
            and  #$3f
            sta  $2006
            lda  nes.queue+1,x
            sta  $2006
            lda  nes.queue+2,x
            asl  a                  ; its count's top bit: downwards
            lda  nes.ctrl
            bcc  +
            ora  #%00000100
+           sta  $2000
            cpy  #$c0
            lda  nes.queue+2,x
            and  #$7f
            bcs  _copy
            tay
            lda  nes.queue+3,x
-           sta  $2007
            dey
            bne  -
            inx
            inx
            inx
            inx
            bne  _next
_copy       eor  #$ff
            tay
            iny                     ; minus the count, counting up to 0
            lda  nes.queue+3,x
            sta  NMI_POINTER
            lda  nes.queue+4,x
            sta  NMI_POINTER+1
-           lda  (NMI_POINTER),y
            sta  $2007
            iny
            bne  -
            txa
            clc
            adc  #5
            tax
            bne  _next
_written    lda  #0
            sta  nes.queue_used
            sta  nes.queue_cost
            ; the address register is the scroll position too: back to the table's
            ; start, then the scroll, then the control register (in this order)
            sta  $2006
            sta  $2006
            lda  nes.scroll_x
            sta  $2005
            lda  nes.scroll_y
            sta  $2005
            lda  nes.ctrl
            sta  $2000
            lda  nes.mask
            sta  $2001
_done       pla
            tay
            pla
            tax
            pla
            rti
_irq        rti
_hook       jmp  (nes.VBLANK_HOOK)

NMI_POINTER = $fe           ; two bytes of the zero page that are the vertical blank's
_font
            .binary "../nes/oscii.bin"
            ; !notreached!
        }}
    }

    asmsub init_system_phase2() {
        %asm {{
            rts
        }}
    }

    asmsub cleanup_at_exit() {
        ; -- executed when the main subroutine does rts, and by sys.exit: A is the exit
        ;    code.  A cartridge has nothing to return to: what was printed stays on the
        ;    screen.  A test's runner is told that the program has ended.
        %asm {{
            sta  nes.ECHO_CODE
-           lda  nes.queue_used
            bne  -
-           lda  nes.ECHO_ON
            beq  +
            lda  nes.ECHO_HEAD
            cmp  nes.ECHO_TAIL
            bne  -
+           lda  #$a5
            sta  nes.ECHO_DONE
-           jmp  -
        }}
    }
}
