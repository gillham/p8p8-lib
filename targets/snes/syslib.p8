; Prog8 definitions for the Super Nintendo Entertainment System (p8p8's snes target):
; the machine's registers, the routine that runs in every vertical blank, and the
; start and the end of a program.
;
; The program runs in the 65816's native mode, with 8-bit registers as 6502 code
; expects; the stack is page 1 and the direct page is the zero page.  The picture
; chip's memory can only be written to while it draws nothing.  So the text screen is
; kept in RAM (2 KB at $7e2000, outside the 8 KB that the variables are in), and the
; routine of the vertical blank sends it to the chip as a whole whenever it changed.

%option no_symbol_prefixing, ignore_unused

snes {
    ; ---- the picture chip ----
    &ubyte INIDISP  = $2100
    &ubyte OBSEL    = $2101
    &ubyte OAMADDL  = $2102
    &ubyte OAMADDH  = $2103
    &ubyte OAMDATA  = $2104
    &ubyte BGMODE   = $2105
    &ubyte MOSAIC   = $2106
    &ubyte BG1SC    = $2107
    &ubyte BG2SC    = $2108
    &ubyte BG3SC    = $2109
    &ubyte BG4SC    = $210a
    &ubyte BG12NBA  = $210b
    &ubyte BG34NBA  = $210c
    &ubyte BG1HOFS  = $210d
    &ubyte BG1VOFS  = $210e
    &ubyte BG2HOFS  = $210f
    &ubyte BG2VOFS  = $2110
    &ubyte BG3HOFS  = $2111
    &ubyte BG3VOFS  = $2112
    &ubyte BG4HOFS  = $2113
    &ubyte BG4VOFS  = $2114
    &ubyte VMAIN    = $2115
    &ubyte VMADDL   = $2116
    &ubyte VMADDH   = $2117
    &ubyte VMDATAL  = $2118
    &ubyte VMDATAH  = $2119
    &ubyte CGADD    = $2121
    &ubyte CGDATA   = $2122
    &ubyte TM       = $212c
    &ubyte TS       = $212d
    ; ---- the CPU's own registers, the controllers ----
    &ubyte NMITIMEN = $4200
    &ubyte MDMAEN   = $420b
    &ubyte HDMAEN   = $420c
    &ubyte RDNMI    = $4210
    &ubyte HVBJOY   = $4212
    &uword JOY1     = $4218
    &uword JOY2     = $421a

    ; the buttons of a controller, as snes.pad() gives them
    const uword PAD_B      = $8000
    const uword PAD_Y      = $4000
    const uword PAD_SELECT = $2000
    const uword PAD_START  = $1000
    const uword PAD_UP     = $0800
    const uword PAD_DOWN   = $0400
    const uword PAD_LEFT   = $0200
    const uword PAD_RIGHT  = $0100
    const uword PAD_A      = $0080
    const uword PAD_X      = $0040
    const uword PAD_L      = $0020
    const uword PAD_R      = $0010

    ; ---- where things are in the picture chip's memory (addresses of words) ----
    ; The library has the last 4096 words; the first 28672 are the program's.
    const uword VRAM_FONT  = $7000      ; the font: 256 tiles of 2 bit planes (layer 3's tiles)
    const uword VRAM_TEXT  = $7800      ; the text screen: 32 by 32 cells (layer 3's map)

    ; ---- the library's own memory ----
    ; The page at $0200, which the program's variables are not in (what is set before
    ; main.start runs must not be one of those: they are emptied there).
    &ubyte text_dirty = $0200           ; not 0: the text screen has changed, send it
    &ubyte text_busy  = $0201           ; not 0: it is being changed, do not send it now
    &ubyte frames_lo  = $0202           ; the count of vertical blanks, 24 bits
    &ubyte frames_mid = $0203
    &ubyte frames_hi  = $0204
    &uword player1_buttons     = $0206  ; what snes.update_inputs() found
    &uword player2_buttons     = $0208
    &uword player1_new_buttons = $020a  ; the buttons that were not down at the call before
    &uword player2_new_buttons = $020c
    ; The copy of the text screen: 32 rows of 32 cells, a cell being the character and
    ; then its attributes (the palette in bits 2 to 4, bit 5 for "in front").
    const long TEXT_SHADOW = $7e2000
    ; What a test's runner looks at: every character that is printed is also written
    ; here, and the exit code when the program has ended (the last two bytes of RAM).
    const long ECHO_CODE = $7ffffe
    const long ECHO_CHAR = $7fffff

    asmsub pad(ubyte number @A) clobbers(X) -> uword @AY {
        ; -- the buttons that are down on controller 0 or 1 (the PAD_ bits).  The
        ;    machine reads the controllers itself, once a frame.
        %asm {{
            asl  a
            and  #2
            tax
-           lda  $4212
            lsr  a
            bcs  -                  ; it is reading them just now
            lda  $4218,x
            ldy  $4219,x
            rts
        }}
    }

    sub update_inputs() {
        ; -- reads both controllers into player1_buttons and player2_buttons, and
        ;    says in player1_new_buttons and player2_new_buttons which buttons went
        ;    down since the call before.  Call it once a frame.
        uword @zp now = pad(0)
        player1_new_buttons = now & ~player1_buttons
        player1_buttons = now
        now = pad(1)
        player2_new_buttons = now & ~player2_buttons
        player2_buttons = now
    }

    asmsub screen_off() clobbers(A) {
        ; -- nothing is shown (and the picture chip's memory can be written at any time)
        %asm {{
            lda  #$8f
            sta  $2100
            rts
        }}
    }

    asmsub screen_on() clobbers(A) {
        ; -- the picture is shown again, at full brightness
        %asm {{
            lda  #$0f
            sta  $2100
            rts
        }}
    }

    ; ---- tiles ----
    ; The picture chip's memory is 32768 words.  The library sets the machine up so:
    ;   VRAM_TILES    the tiles of layers 1 and 2: 1024 of 16 colours (16 words each)
    ;   VRAM_SPRITES  the sprites' tiles: 512 of 16 colours
    ;   VRAM_MAP1     layer 1's map: 32 rows of 32 words
    ;   VRAM_MAP2     layer 2's map, the same
    ;   VRAM_FONT, VRAM_TEXT   the library's (the text, which is layer 3)
    ; A word of a map is the tile's number (0 to 1023) with the TILE_ bits and a
    ; palette: tile_palette(n) for palettes 0 to 7 (colours n*16 to n*16+15; the text's
    ; colours are in the first 32, so palettes 2 to 7 are free).
    const uword VRAM_TILES   = $0000
    const uword VRAM_SPRITES = $4000
    const uword VRAM_MAP1    = $6000
    const uword VRAM_MAP2    = $6400
    const uword TILE_FLIP_V  = $8000
    const uword TILE_FLIP_H  = $4000
    const uword TILE_FRONT   = $2000    ; in front of the sprites of the lower priorities
    const uword TILE_PALETTE = $0400    ; times the palette's number (0 to 7)

    ; the layers that are shown (snes.layers): the text is LAYER_3
    const ubyte LAYER_1 = $01
    const ubyte LAYER_2 = $02
    const ubyte LAYER_3 = $04
    const ubyte LAYER_SPRITES = $10

    ; Where the picture of a layer begins in its map, in pixels: the vertical blank's
    ; routine gives these to the chip in every frame.
    &uword scroll1_x = $0220
    &uword scroll1_y = $0222
    &uword scroll2_x = $0224
    &uword scroll2_y = $0226
    ; The bank that the data of snes.vram_copy, snes.palette and the queue's copies is
    ; in: 0, which is the program and the variables; $7e or $7f for far memory.
    &ubyte source_bank = $0211

    ; ---- the draw queue ----
    ; While the picture is shown, the chip's memory can only be written in the vertical
    ; blank.  The queue_ routines note what is to be written, and the blank's routine
    ; does it, by DMA: QUEUE_MAX entries and QUEUE_BYTES bytes in one blank.  When
    ; either is used up, a routine waits for the next blank first.  Data that an entry
    ; points to must stay as it is until then (snes.await_draw_queue).
    const ubyte QUEUE_MAX = 32
    const uword QUEUE_BYTES = 2400
    &ubyte queue_used = $020e           ; entries that wait
    &ubyte queue_busy = $020f           ; not 0: an entry is being written
    &uword queue_bytes = $0212          ; what they are to send
    const long QUEUE = $7e2c00          ; the entries: kind, address, count, data or value, bank
    ; what the queue_ routines hand to queue_add
    &uword q_address = $0214
    &uword q_count = $0216
    &uword q_data = $0218
    &uword q_cost = $021a

    asmsub queue_add(ubyte kind @A) clobbers(A,X,Y) {
        ; -- puts an entry into the queue: 0 a copy of q_count bytes at q_data to the
        ;    words from q_address, 1 q_count words of the value q_data, 2 q_count bytes
        ;    of colours from colour q_address, 3 the one word q_data; with $80, a copy
        ;    or a fill goes down a column of a map.  q_cost is what it sends, in bytes.
        %asm {{
            sta  _kind
_again      lda  snes.queue_used
            beq  _room                  ; (an entry that is alone is taken whatever its size)
            cmp  #snes.QUEUE_MAX
            bcs  _wait
            rep  #$20
            .al
            lda  snes.queue_bytes
            clc
            adc  snes.q_cost
            cmp  #snes.QUEUE_BYTES+1
            sep  #$20
            .as
            bcc  _room
_wait       jsr  sys.waitvsync
            bra  _again
_room       inc  snes.queue_busy
            rep  #$30
            .al
            .xl
            lda  snes.queue_used        ; (and queue_busy, which is 1)
            and  #$00ff
            asl  a
            asl  a
            asl  a
            tax
            lda  snes.q_address
            sta  snes.QUEUE+1,x
            lda  snes.q_count
            sta  snes.QUEUE+3,x
            lda  snes.q_data
            sta  snes.QUEUE+5,x
            lda  snes.queue_bytes
            clc
            adc  snes.q_cost
            sta  snes.queue_bytes
            sep  #$20
            .as
            lda  _kind
            sta  snes.QUEUE,x
            lda  snes.source_bank
            sta  snes.QUEUE+7,x
            sep  #$10
            .xs
            inc  snes.queue_used
            dec  snes.queue_busy
            rts
            .section BSS
_kind       .byte  ?
            .send BSS
            ; !notreached!
        }}
    }

    asmsub queue_tile(uword address @R0, uword tile @R1) clobbers(A,X,Y) {
        ; -- one word of a map (snes.tile_address says where a cell is)
        %asm {{
            lda  #3
            ldx  #2
            ldy  #0
            jmp  queue_tiles._entry
        }}
    }

    asmsub queue_tiles(uword address @R0, uword data @R1, uword count @R2) clobbers(A,X,Y) {
        ; -- count words from data, to a row of a map from address on, or to anywhere
        ;    else in the chip's memory (tiles are loaded so)
        %asm {{
            lda  #0
_copy       pha
            lda  cx16.r2
            asl  a
            tax
            lda  cx16.r2+1
            rol  a
            tay
            pla
_entry      stx  snes.q_cost
            sty  snes.q_cost+1
            ldx  cx16.r0
            stx  snes.q_address
            ldx  cx16.r0+1
            stx  snes.q_address+1
            ldx  cx16.r1
            stx  snes.q_data
            ldx  cx16.r1+1
            stx  snes.q_data+1
            ; (a copy's count is in bytes, a fill's in words)
            ldx  cx16.r2
            ldy  cx16.r2+1
            bit  #1
            bne  +
            ldx  snes.q_cost
            ldy  snes.q_cost+1
+           stx  snes.q_count
            sty  snes.q_count+1
            cpx  #0
            bne  +
            cpy  #0
            bne  +
            cmp  #3
            beq  +
            rts                         ; nothing to send
+           jmp  snes.queue_add
        }}
    }

    asmsub queue_tiles_down(uword address @R0, uword data @R1, uword count @R2) clobbers(A,X,Y) {
        ; -- count words from data, down a column of a map from address on
        %asm {{
            lda  #$80
            jmp  queue_tiles._copy
        }}
    }

    asmsub queue_fill(uword address @R0, uword tile @R1, uword count @R2) clobbers(A,X,Y) {
        ; -- the same word count times, along a row of a map from address on
        %asm {{
            lda  #1
            jmp  queue_tiles._copy
        }}
    }

    asmsub queue_fill_down(uword address @R0, uword tile @R1, uword count @R2) clobbers(A,X,Y) {
        ; -- the same word count times, down a column
        %asm {{
            lda  #$81
            jmp  queue_tiles._copy
        }}
    }

    asmsub queue_palette(ubyte first @A, uword data @R1, ubyte count @Y) clobbers(A,X,Y) {
        ; -- count colours (words: 5 bits each of red, green and blue, red lowest) from
        ;    colour first on.  0 to 127 are the layers', 128 to 255 the sprites'.
        %asm {{
            sta  snes.q_address
            stz  snes.q_address+1
            lda  cx16.r1
            sta  snes.q_data
            lda  cx16.r1+1
            sta  snes.q_data+1
            tya
            beq  +
            asl  a
            sta  snes.q_count
            sta  snes.q_cost
            lda  #0
            rol  a
            sta  snes.q_count+1
            sta  snes.q_cost+1
            lda  #2
            jmp  snes.queue_add
+           rts
        }}
    }

    asmsub await_draw_queue() clobbers(A) {
        ; -- waits until everything in the queue is in the chip's memory
        %asm {{
-           lda  snes.queue_used
            bne  -
            rts
        }}
    }

    asmsub tile_address(ubyte layer @A, ubyte column @X, ubyte row @Y) -> uword @AY {
        ; -- where in the chip's memory the cell of a layer's map is (layer 1 or 2;
        ;    columns and rows 0 to 31)
        %asm {{
            cmp  #2
            lda  #>snes.VRAM_MAP1
            bcc  +
            lda  #>snes.VRAM_MAP2
+           sta  P8ZP_SCRATCH_B1
            tya
            lsr  a
            lsr  a
            lsr  a
            ora  P8ZP_SCRATCH_B1
            sta  P8ZP_SCRATCH_B1
            tya
            asl  a
            asl  a
            asl  a
            asl  a
            asl  a
            stx  P8ZP_SCRATCH_REG
            ora  P8ZP_SCRATCH_REG
            ldy  P8ZP_SCRATCH_B1
            rts
        }}
    }

    asmsub layers(ubyte shown @A) {
        ; -- which layers are shown: LAYER_1 | LAYER_2 | LAYER_3 | LAYER_SPRITES (all,
        ;    at the start)
        %asm {{
            sta  $212c
            rts
        }}
    }

    ; ---- a layer's map kept in RAM ----
    ; For a game that changes many cells in a frame: snes.cell() writes into a copy of
    ; layer 1's or layer 2's map in RAM, at any time, and the vertical blank sends a
    ; copy that has changed to the chip as a whole (2 KB; two such copies in a blank,
    ; the text screen being one of them, so a layer may be a frame behind when all
    ; three change in every frame).  A layer is either written this way or through
    ; the draw queue, not both: the copy overwrites the whole map.
    const long MAP1_COPY = $7e3000      ; 32 rows of 32 words
    const long MAP2_COPY = $7e3800
    &ubyte map_dirty  = $0229           ; bit 0, bit 1: the copy of layer 1, 2 is to be sent
    &ubyte copy_allow = $022a           ; (the vertical blank's own)
    &ubyte copy_turn  = $022b
    &ubyte copy_tries = $022c
    &ubyte map_held   = $022d           ; bit 0, bit 1: layer 1's, 2's copy is not sent for now

    asmsub map_hold(ubyte layer @A) {
        ; -- the layer's copy (1 or 2) stays in RAM from now on, whatever is written
        ;    into it, until snes.map_changed() of that layer: for a picture that takes
        ;    more than a frame to make and is to appear as a whole.
        %asm {{
            and  #3
            tsb  snes.map_held
            rts
        }}
    }

    asmsub map_changed(ubyte layer @A) {
        ; -- the layer's copy (1 or 2) is to be sent in a coming vertical blank, and is
        ;    no longer held back.  Also for a program that wrote into snes.MAP1_COPY or
        ;    snes.MAP2_COPY itself.  The layer's bit of snes.map_dirty is 0 again once
        ;    the copy has been sent.
        %asm {{
            and  #3
            tsb  snes.map_dirty
            trb  snes.map_held
            rts
        }}
    }

    asmsub font() -> uword @AY {
        ; -- where the library's font is in the main program: 128 characters (OSCII
        ;    codes 0 to 127) of eight bytes, a byte a row, the leftmost dot bit 7
        %asm {{
            lda  #<p8_sys_startup.init_system._font
            ldy  #>p8_sys_startup.init_system._font
            rts
        }}
    }

    asmsub cell(ubyte layer @A, ubyte column @X, ubyte row @Y, uword tile @R0) clobbers(A,X,Y) {
        ; -- a cell of layer 1 or 2 (columns and rows 0 to 31) in the layer's copy
        %asm {{
            jsr  _offset
            .al
            .xl
            lda  cx16.r0
            bcs  +
            sta  snes.MAP1_COPY,x
            sep  #$30
            .as
            .xs
            lda  #1
            tsb  snes.map_dirty
            rts
            .al
            .xl
+           sta  snes.MAP2_COPY,x
            sep  #$30
            .as
            .xs
            lda  #2
            tsb  snes.map_dirty
            rts

            ; X = where the cell is in a copy; the carry says "layer 2"; A and X are 16
            ; bits wide when this returns
_offset     sta  _layer
            stx  _column
            stz  _column+1
            rep  #$30
            .al
            .xl
            tya
            and  #$001f
            asl  a
            asl  a
            asl  a
            asl  a
            asl  a
            sta  _row
            lda  _column
            and  #$001f
            adc  _row
            asl  a
            tax
            sep  #$20
            .as
            lda  _layer
            cmp  #2
            rep  #$20
            .al
            rts
            .as
            .xs
            .section BSS
_layer      .byte  ?
_column     .word  ?
_row        .word  ?
            .send BSS
            ; !notreached!
        }}
    }

    asmsub cell_get(ubyte layer @A, ubyte column @X, ubyte row @Y) clobbers(X) -> uword @AY {
        ; -- what a cell of the layer's copy holds
        %asm {{
            jsr  cell._offset
            .al
            .xl
            bcs  +
            lda  snes.MAP1_COPY,x
            bra  ++
+           lda  snes.MAP2_COPY,x
+           sep  #$30
            .as
            .xs
            xba
            tay
            xba
            rts
        }}
    }

    asmsub map_clear(ubyte layer @A, uword tile @R0) clobbers(A,X,Y) {
        ; -- every cell of the layer's copy
        %asm {{
            cmp  #2
            rep  #$30
            .al
            .xl
            lda  cx16.r0
            ldx  #2046
            bcs  _two
-           sta  snes.MAP1_COPY,x
            dex
            dex
            bpl  -
            sep  #$30
            .as
            .xs
            lda  #1
            tsb  snes.map_dirty
            rts
            .al
            .xl
_two        sta  snes.MAP2_COPY,x
            dex
            dex
            bpl  _two
            sep  #$30
            .as
            .xs
            lda  #2
            tsb  snes.map_dirty
            rts
        }}
    }

    ; ---- the chip's memory at once: while nothing is shown (snes.screen_off) ----

    asmsub vram_copy(uword address @R0, uword data @R1, uword count @R2) clobbers(A) {
        ; -- count bytes from data (in the bank snes.source_bank) to the words from
        ;    address on
        %asm {{
            lda  cx16.r2
            ora  cx16.r2+1
            beq  +
            lda  #$80
            sta  $2115
            lda  cx16.r0
            sta  $2116
            lda  cx16.r0+1
            sta  $2117
            lda  #$01
            sta  $4300
            lda  #$18
            sta  $4301
            lda  cx16.r1
            sta  $4302
            lda  cx16.r1+1
            sta  $4303
            lda  snes.source_bank
            sta  $4304
            lda  cx16.r2
            sta  $4305
            lda  cx16.r2+1
            sta  $4306
            lda  #$01
            sta  $420b
+           rts
        }}
    }

    asmsub vram_fill(uword address @R0, uword value @R1, uword count @R2) clobbers(A,X,Y) {
        ; -- the word value count times, from address on
        %asm {{
            lda  #$80
            sta  $2115
            lda  cx16.r0
            sta  $2116
            lda  cx16.r0+1
            sta  $2117
            ldx  cx16.r2
            ldy  cx16.r2+1
-           cpx  #0
            bne  +
            cpy  #0
            beq  _done
            dey
+           dex
            lda  cx16.r1
            sta  $2118
            lda  cx16.r1+1
            sta  $2119
            bra  -
_done       rts
        }}
    }

    asmsub vram_read(uword address @R0) -> uword @AY {
        ; -- the word at that address of the chip's memory
        %asm {{
            lda  #$80
            sta  $2115
            lda  cx16.r0
            sta  $2116
            lda  cx16.r0+1
            sta  $2117
            lda  $2139                  ; (the first read is of what was fetched before)
            ldy  $213a
            lda  $2139
            ldy  $213a
            rts
        }}
    }

    asmsub palette(ubyte first @A, uword data @R1, ubyte count @Y) clobbers(A) {
        ; -- count colours from data (in the bank snes.source_bank), from colour first on
        %asm {{
            sta  $2121
            tya
            beq  +
            asl  a
            sta  $4305
            lda  #0
            rol  a
            sta  $4306
            stz  $4300              ; byte after byte to one register
            lda  #$22
            sta  $4301
            lda  cx16.r1
            sta  $4302
            lda  cx16.r1+1
            sta  $4303
            lda  snes.source_bank
            sta  $4304
            lda  #$01
            sta  $420b
+           rts
        }}
    }

    ; ---- the cartridge's RAM ----
    ; 2 KB that are kept when the machine is switched off, for high scores and saved
    ; games: the first 256 bytes as an array, all of it by far addresses from SAVE_RAM.
    ; Nothing clears it, not the first start either: a program checks what it finds.
    const long SAVE_RAM = $700000
    &ubyte[256] save = $700000

    ; ---- a routine of the program's in the vertical blank ----
    const uword VBLANK_HOOK = $021c     ; its address (the high byte 0: none)

    asmsub on_vblank(uword routine @AY) {
        ; -- From now on the vertical blank's routine calls this one in every blank,
        ;    after the sprites' list has gone to the chip and before the draw queue,
        ;    the scroll positions and the text: snes.on_vblank(&main.blank).  0 ends
        ;    it.  The routine may write to the chip's memory, and must return with
        ;    8-bit registers.  It interrupts the program anywhere: it must leave the
        ;    zero page's scratch cells and cx16.r0-r15 as they are (assembly that uses
        ;    A, X, Y and its own variables does).  What it sends counts against the
        ;    blank's time (some 6000 bytes by DMA, of which the library uses up to 5000).
        %asm {{
            pha
            lda  #0
            sta  snes.VBLANK_HOOK+1
            pla
            sta  snes.VBLANK_HOOK
            sty  snes.VBLANK_HOOK+1
            rts
        }}
    }

    ; ---- sound ----
    ; The sound chip is a processor of its own with eight voices.  The library sends it
    ; a small driver and four waves when the program starts (apu.bin, made by the
    ; library's tools/snesapu.py), and starts all eight voices, silent.  A voice plays
    ; its wave at a pitch and a volume until they are changed.
    const ubyte WAVE_SQUARE   = 0
    const ubyte WAVE_PULSE    = 1       ; high for a quarter
    const ubyte WAVE_TRIANGLE = 2
    const ubyte WAVE_SAW      = 3
    &ubyte sound_ready = $021e          ; not 0: the driver runs
    &ubyte apu_count = $021f            ; what was last written to the driver's port
    &ubyte noise_voices = $0228         ; the voices that play noise, a bit each
    const uword APU_LOAD = $0200        ; (in the sound processor's memory)
    const uword APU_START = $0240
    const ubyte APU_READY = $5a
    const ubyte APU_SIZE = 93

    asmsub dsp(ubyte register @X, ubyte value @A) clobbers(A) {
        ; -- writes a register of the sound chip (its DSP), through the driver.  Not
        ;    from a routine of the vertical blank while the program does the same.
        %asm {{
            pha
            lda  snes.sound_ready
            beq  +
            stx  $2141
            pla
            sta  $2142
            inc  snes.apu_count
            lda  snes.apu_count
            sta  $2140
-           cmp  $2140
            bne  -
            rts
+           pla
            rts
        }}
    }

    asmsub tone(ubyte voice @X, uword pitch @R0, ubyte volume @A) clobbers(A,X,Y) {
        ; -- a voice (0 to 7) plays its wave: pitch is 2.048 times the frequency in Hz
        ;    (1 to 16383: 0.5 Hz to 8 kHz), volume 0 to 127.  Volume 0 is silence.
        %asm {{
            tay
            txa
            and  #7
            tax
            lda  snes.noise_voices
            and  _bits,x
            beq  +
            eor  snes.noise_voices      ; the voice played noise: not any more
            sta  snes.noise_voices
            phx
            ldx  #$3d
            jsr  snes.dsp
            plx
+           txa
            asl  a
            asl  a
            asl  a
            asl  a
            tax
            tya
            jsr  snes.dsp               ; the volume, left
            inx
            tya
            jsr  snes.dsp               ; and right
            inx
            lda  cx16.r0
            jsr  snes.dsp
            inx
            lda  cx16.r0+1
            and  #$3f
            jmp  snes.dsp
_bits       .byte  1, 2, 4, 8, 16, 32, 64, 128
            ; !notreached!
        }}
    }

    asmsub noise(ubyte voice @X, ubyte rate @Y, ubyte volume @A) clobbers(A,X,Y) {
        ; -- a voice plays noise at the volume.  The rate (0 to 31, from a rumble to a
        ;    hiss) is one for all voices that play noise.
        %asm {{
            pha
            txa
            and  #7
            sta  _voice
            tya
            and  #$1f
            ora  #$20
            ldx  #$6c
            jsr  snes.dsp               ; the noise's clock (and: no echo memory)
            ldx  _voice
            lda  snes.noise_voices
            ora  tone._bits,x
            sta  snes.noise_voices
            ldx  #$3d
            jsr  snes.dsp
            lda  _voice
            asl  a
            asl  a
            asl  a
            asl  a
            tax
            pla
            pha
            jsr  snes.dsp
            inx
            pla
            jmp  snes.dsp
            .section BSS
_voice      .byte  ?
            .send BSS
            ; !notreached!
        }}
    }

    asmsub wave(ubyte voice @X, ubyte number @A) clobbers(A,X,Y) {
        ; -- the wave that a voice plays from now on (WAVE_SQUARE at the start)
        %asm {{
            and  #3
            tay
            txa
            and  #7
            pha
            asl  a
            asl  a
            asl  a
            asl  a
            ora  #4
            tax
            tya
            jsr  snes.dsp
            plx
            lda  tone._bits,x
            ldx  #$4c
            jmp  snes.dsp               ; the voice starts again, with the new wave
        }}
    }

    asmsub sound_off() clobbers(A,X,Y) {
        ; -- all voices are silent
        %asm {{
            ldy  #7
-           tya
            asl  a
            asl  a
            asl  a
            asl  a
            tax
            lda  #0
            jsr  snes.dsp
            inx
            lda  #0
            jsr  snes.dsp
            dey
            bpl  -
            rts
        }}
    }

    asmsub sound_start() clobbers(A,X,Y) {
        ; -- (the library calls this when the program starts) sends the driver and the
        ;    waves to the sound processor and starts the voices, silent
        %asm {{
            stz  snes.sound_ready
            ldx  #0
            ldy  #0
-           lda  $2140              ; the sound processor's own ROM says $aa, $bb when it waits
            cmp  #$aa
            bne  +
            lda  $2141
            cmp  #$bb
            beq  _send
+           inx
            bne  -
            iny
            bne  -
            rts                     ; (it does not answer: no sound)
_send       lda  #<snes.APU_LOAD
            sta  $2142
            lda  #>snes.APU_LOAD
            sta  $2143
            lda  #1
            sta  $2141
            lda  #$cc
            sta  $2140
-           cmp  $2140
            bne  -
            ldx  #0
_byte       lda  _apu,x
            sta  $2141
            txa
            sta  $2140
-           cmp  $2140
            bne  -
            inx
            cpx  #snes.APU_SIZE
            bne  _byte
            lda  #<snes.APU_START
            sta  $2142
            lda  #>snes.APU_START
            sta  $2143
            stz  $2141              ; 0: not another block, run from there
            inx                     ; (two more than the last count, as the ROM asks)
            txa
            sta  $2140
            sta  snes.apu_count
-           lda  $2141
            cmp  #snes.APU_READY
            bne  -
            inc  snes.sound_ready
            stz  snes.noise_voices
            ; the DSP: no echo, full volume, the directory, every voice with the square
            ; wave at full gain and volume 0, and all of them started
            ldy  #0
-           ldx  _setup,y
            lda  _setup+1,y
            jsr  snes.dsp
            iny
            iny
            cpy  #_setup_end-_setup
            bne  -
            ldy  #7
-           tya
            asl  a
            asl  a
            asl  a
            asl  a
            tax
            lda  #0
            jsr  snes.dsp           ; volume left
            inx
            lda  #0
            jsr  snes.dsp           ; volume right
            inx
            inx
            inx
            lda  #snes.WAVE_SQUARE
            jsr  snes.dsp
            inx
            lda  #0
            jsr  snes.dsp           ; no envelope: the gain register counts
            inx
            inx
            lda  #$7f
            jsr  snes.dsp
            dey
            bpl  -
            ldx  #$4c
            lda  #$ff
            jmp  snes.dsp           ; key on
_setup      .byte  $6c, $20         ; not muted, the echo does not write to memory
            .byte  $0c, $7f, $1c, $7f       ; the main volume
            .byte  $2c, 0, $3c, 0           ; the echo's volume
            .byte  $4d, 0, $3d, 0, $2d, 0   ; no echo, no noise, no pitch modulation
            .byte  $5c, 0                   ; no voice is switched off
            .byte  $5d, >snes.APU_LOAD      ; the samples' directory
_setup_end
_apu        .binary "apu.bin"
            ; !notreached!
        }}
    }

    ; ---- sprites ----
    ; 128 sprites.  A sprite is a tile of the sprites' own (0 to 511) at a place, small
    ; (8 by 8 pixels) or large (16 by 16: four tiles, the one named and its neighbours
    ; to the right and below in a sheet 16 tiles wide).  The list is kept in RAM and
    ; goes to the chip in every vertical blank.
    const ubyte SPRITE_FLIP_V = $80
    const ubyte SPRITE_FLIP_H = $40
    const ubyte SPRITE_FRONT  = $30     ; in front of the layers (of the text only where it says so)
    const ubyte SPRITE_MIDDLE = $20     ; behind layer 1 and 2's tiles that have TILE_FRONT
    const ubyte SPRITE_BEHIND = $00     ; behind all tiles of layers 1 and 2
    const ubyte SPRITE_PALETTE = $02    ; times the palette's number (0 to 7: colours 128 + n*16)
    const ubyte SPRITE_TILE_HIGH = $01  ; tiles 256 to 511
    const long OAM = $7e2800            ; 128 times: x, y, tile, attributes; then 32 bytes of 2 bits each

    asmsub sprite_tile(ubyte number @X, ubyte tile @A, ubyte attributes @Y) clobbers(A,X,Y) {
        ; -- what a sprite shows: the tile, and the SPRITE_ bits with a palette
        %asm {{
            pha
            jsr  _slot
            .xl
            pla
            sta  snes.OAM+2,x
            tya
            sta  snes.OAM+3,x
            sep  #$10
            .xs
            rts

            ; X = 4 times the sprite's number, 16 bits wide when this returns
_slot       rep  #$30
            .al
            .xl
            txa
            and  #$007f
            asl  a
            asl  a
            tax
            sep  #$20
            .as
            rts
            .xs

            ; a bit of the sprite X in the list's second part is set (A not 0) or
            ; cleared: Y = 1 for the ninth bit of its x, 2 for "large"
_high       sta  _value
            sty  _mask
            txa
            and  #3
            beq  +
            tay
-           asl  _mask
            asl  _mask
            dey
            bne  -
+           txa
            and  #$7f
            lsr  a
            lsr  a
            tax
            lda  _mask
            eor  #$ff
            and  snes.OAM+512,x
            ldy  _value
            beq  +
            ora  _mask
+           sta  snes.OAM+512,x
            rts
            .section BSS
_value      .byte  ?
_mask       .byte  ?
_number     .byte  ?
            .send BSS
            ; !notreached!
        }}
    }

    asmsub sprite_position(ubyte number @X, uword x @R0, ubyte y @A) clobbers(A,X,Y) {
        ; -- where a sprite's top left corner is: x 0 to 255 on the screen, and -255 to
        ;    -1 for a sprite that comes in from the left; y 0 to 223
        %asm {{
            pha
            stx  sprite_tile._number
            jsr  sprite_tile._slot
            .xl
            lda  cx16.r0
            sta  snes.OAM,x
            pla
            sta  snes.OAM+1,x
            sep  #$10
            .xs
            ldx  sprite_tile._number
            lda  cx16.r0+1
            and  #1
            ldy  #1
            jmp  sprite_tile._high
        }}
    }

    asmsub sprite_hide(ubyte number @X) clobbers(A,X,Y) {
        ; -- the sprite is not shown (it is put off the screen's left)
        %asm {{
            stx  sprite_tile._number
            jsr  sprite_tile._slot
            .xl
            lda  #0
            sta  snes.OAM,x
            sep  #$10
            .xs
            ldx  sprite_tile._number
            lda  #1
            tay
            jmp  sprite_tile._high
        }}
    }

    asmsub sprite_large(ubyte number @X, bool large @A) clobbers(A,X,Y) {
        ; -- a sprite of 16 by 16 pixels, or of 8 by 8 again
        %asm {{
            ldy  #2
            jmp  sprite_tile._high
        }}
    }

    asmsub hide_sprites() clobbers(A,X,Y) {
        ; -- no sprite is shown, and all are small
        %asm {{
            rep  #$10
            .xl
            ldx  #508
-           lda  #0
            sta  snes.OAM,x
            sta  snes.OAM+2,x
            sta  snes.OAM+3,x
            lda  #$f0
            sta  snes.OAM+1,x
            dex
            dex
            dex
            dex
            bpl  -
            sep  #$10
            .xs
            ldx  #31
            lda  #$55
-           sta  snes.OAM+512,x
            dex
            bpl  -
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
-           ldy  snes.frames_mid
            lda  snes.frames_lo
            cpy  snes.frames_mid
            bne  -
            rts
        }}
    }
}

%import shared_sys_functions

sys {
    ; ------- lowlevel system routines --------

    const ubyte target = 86         ;  compilation target specifier.  86 = the SNES (p8p8)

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
            stz  $4200
            sec
            xce
            jmp  ($fffc)
        }}
    }

    uword entropy_state

    sub entropy() -> uword {
        ; -- 16 bits to seed a random generator with (math.rndseed).  Every call gives
        ;    another number.  From: the count of vertical blanks, which at the first call
        ;    is the same at every start: call it after the player has pressed something.
        ;    (Not in upstream's library: p8p8's own.)
        entropy_state ^= mkword(snes.frames_mid ^ snes.frames_lo, snes.frames_lo)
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
+           lda  snes.frames_lo
-           cmp  snes.frames_lo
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
            lda  snes.frames_lo
-           cmp  snes.frames_lo
            beq  -
            rts
        }}
    }

    asmsub exit(ubyte returnvalue @A) {
        ; -- immediately exit the program with a return code in the A register
        ;    (the code that calls this has put the CPU into emulation mode)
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
        return true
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
        ; -- The screen is made ready: the font into the picture chip's memory, the
        ;    colours, an empty text screen on layer 3; then the vertical blank's routine
        ;    is switched on.  Nothing is shown while this runs (startup.asm), so the
        ;    chip's memory can be written to.
        %asm {{
            ; the font: a character's eight rows are the tile's first bit plane, the
            ; second is empty (so a character has colour 1 of its palette, on nothing).
            ; Tiles 0 to 127 are the characters, 128 to 255 the same reversed.
            ; the chip's memory is emptied: tile 0 of every kind shows nothing
            lda  #$80
            sta  $2115              ; the address goes up after the second byte of a word
            stz  $2116
            stz  $2117
            lda  #$09
            sta  $4300              ; one byte, again and again, to two registers in turn
            lda  #$18
            sta  $4301
            lda  #<_zero
            sta  $4302
            lda  #>_zero
            sta  $4303
            stz  $4304
            stz  $4305
            stz  $4306              ; (0: 65536 bytes)
            lda  #$01
            sta  $420b
            stz  $2116
            lda  #>snes.VRAM_FONT
            sta  $2117
            stz  P8ZP_SCRATCH_B1
_pass       lda  #<_font
            sta  P8ZP_SCRATCH_W1
            lda  #>_font
            sta  P8ZP_SCRATCH_W1+1
            ldx  #128
_tile       ldy  #0
-           lda  (P8ZP_SCRATCH_W1),y
            eor  P8ZP_SCRATCH_B1
            sta  $2118
            stz  $2119
            iny
            cpy  #8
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
            ; the colours: eight palettes of four for layer 3, the text's colour being
            ; the second of each; the first of all is the screen's background
            stz  $2121
            ldx  #0
-           stz  $2122
            stz  $2122
            ldy  #3
-           lda  _colours,x
            sta  $2122
            lda  _colours+1,x
            sta  $2122
            dey
            bne  -
            inx
            inx
            cpx  #16
            bne  --
            ; an empty text screen, no sprites
            rep  #$30
            .al
            .xl
            lda  #$2020             ; (a space, in front of the other layers: what txt.clear writes)
            ldx  #2046
-           sta  snes.TEXT_SHADOW,x
            dex
            dex
            bpl  -
            sep  #$30
            .as
            .xs
            lda  #1
            sta  snes.text_dirty
            lda  #1
            ldx  #0
            ldy  #0
            stz  cx16.r0
            stz  cx16.r0+1
            jsr  snes.map_clear
            lda  #2
            jsr  snes.map_clear
            stz  snes.map_dirty
            stz  snes.map_held
            jsr  snes.hide_sprites
            jsr  snes.sound_start
            lda  #>snes.VRAM_SPRITES >> 5
            sta  $2101              ; the sprites' tiles; sprites of 8 by 8 and of 16 by 16
            lda  #>snes.VRAM_MAP1
            sta  $2107              ; layer 1's map: 32 by 32
            lda  #>snes.VRAM_MAP2
            sta  $2108              ; layer 2's
            stz  $210b              ; the tiles of both
            ; mode 1 (two layers of 16 colours, which are the program's, and layer 3
            ; with 4), layer 3 in front of everything
            lda  #$09
            sta  $2105
            lda  #>snes.VRAM_TEXT
            sta  $2109              ; layer 3's map: 32 by 32
            lda  #>snes.VRAM_FONT >> 4
            sta  $210c              ; layer 3's tiles
            lda  #$ff
            sta  $2112              ; (the chip draws a layer's row 1 on the first line)
            sta  $2112
            lda  #$17
            sta  $212c              ; the three layers and the sprites are shown
            lda  #1
            sta  snes.text_dirty
            lda  #$81
            sta  $4200              ; the vertical blank's interrupt, and the controllers are read
            lda  #$0f
            sta  $2100              ; the picture, at full brightness
            rts

_zero       .byte  0
_colours    .word  $7fff, $295f, $2bea, $7e0c, $23ff, $7fe8, $7d5f, $4210

            ; ---- the routine of the vertical blank ----
_nmi        rep  #$30
            .al
            .xl
            pha
            phx
            phy
            phb
            phd
            lda  #0
            tcd
            sep  #$30
            .as
            .xs
            phk
            plb
            lda  $4210              ; (the interrupt is acknowledged by reading this)
            ; the sprites' list, all of it
            stz  $2102
            stz  $2103
            stz  $4300
            lda  #$04
            sta  $4301
            lda  #<snes.OAM
            sta  $4302
            lda  #>snes.OAM
            sta  $4303
            lda  #`snes.OAM
            sta  $4304
            lda  #<544
            sta  $4305
            lda  #>544
            sta  $4306
            lda  #$01
            sta  $420b
            ; how many of the copies in RAM this blank has the time for
            lda  #2
            sta  snes.copy_allow
            lda  snes.queue_busy
            bne  +
            lda  snes.queue_bytes+1
            cmp  #2
            bcc  +
            dec  snes.copy_allow    ; (the draw queue sends 512 bytes or more)
+
            ; the program's own routine for the blank (snes.on_vblank)
            lda  snes.VBLANK_HOOK+1
            beq  +
            jsr  _hook
+
            ; the draw queue
            lda  snes.queue_busy
            beq  +
            jmp  _queued
+           lda  snes.queue_used
            bne  +
            jmp  _queued
+           rep  #$10
            .xl
            ldy  snes.queue_used        ; (and queue_busy, which is 0)
            ldx  #0
_entry      lda  snes.QUEUE,x
            and  #3
            beq  _qcopy
            cmp  #2
            beq  _qcolours
            bcc  _qfill
            ; one word
            lda  #$80
            jsr  _qaddress
            lda  snes.QUEUE+5,x
            sta  $2118
            lda  snes.QUEUE+6,x
            sta  $2119
            bra  _qnext
_qcopy      lda  #$80
            jsr  _qaddress
            lda  #$01
            sta  $4300
            lda  #$18
            sta  $4301
_qsend      lda  snes.QUEUE+5,x
            sta  $4302
            lda  snes.QUEUE+6,x
            sta  $4303
            lda  snes.QUEUE+7,x
            sta  $4304
            jsr  _qgo
            bra  _qnext
_qcolours   lda  snes.QUEUE+1,x
            sta  $2121
            stz  $4300
            lda  #$22
            sta  $4301
            bra  _qsend
            ; a fill: the value's low bytes and then its high bytes, each from the one
            ; byte of the entry
_qfill      lda  #$00
            jsr  _qaddress
            lda  #$08
            sta  $4300
            lda  #$18
            sta  $4301
            rep  #$20
            .al
            txa
            clc
            adc  #<>snes.QUEUE+5
            sta  $4302
            sep  #$20
            .as
            lda  #`snes.QUEUE
            sta  $4304
            jsr  _qgo
            lda  #$80
            jsr  _qaddress
            lda  #$19
            sta  $4301
            rep  #$20
            .al
            txa
            clc
            adc  #<>snes.QUEUE+6
            sta  $4302
            sep  #$20
            .as
            jsr  _qgo
_qnext      rep  #$20
            .al
            txa
            clc
            adc  #8
            tax
            sep  #$20
            .as
            dey
            beq  +
            jmp  _entry
+           sep  #$10
            .xs
            stz  snes.queue_used
            stz  snes.queue_bytes
            stz  snes.queue_bytes+1
            bra  _queued

            .xl
_hook       jmp  (snes.VBLANK_HOOK)
            ; the address of an entry, and how it goes on: A is $80 (after a word's
            ; second byte) or 0 (after its first), by 32 for an entry that goes down
_qaddress   pha
            lda  snes.QUEUE,x
            bpl  +
            pla
            ora  #$01
            pha
+           pla
            sta  $2115
            lda  snes.QUEUE+1,x
            sta  $2116
            lda  snes.QUEUE+2,x
            sta  $2117
            rts
            ; an entry's count, and off it goes
_qgo        lda  snes.QUEUE+3,x
            sta  $4305
            lda  snes.QUEUE+4,x
            sta  $4306
            lda  #$01
            sta  $420b
            rts
            .xs

_queued
            ; where the layers' pictures begin (the chip draws a map's line 1 first)
            lda  snes.scroll1_x
            sta  $210d
            lda  snes.scroll1_x+1
            sta  $210d
            lda  snes.scroll2_x
            sta  $210f
            lda  snes.scroll2_x+1
            sta  $210f
            rep  #$20
            .al
            lda  snes.scroll1_y
            dec  a
            sep  #$20
            .as
            sta  $210e
            xba
            sta  $210e
            rep  #$20
            .al
            lda  snes.scroll2_y
            dec  a
            sep  #$20
            .as
            sta  $2110
            xba
            sta  $2110
            ; The copies in RAM that have changed: layer 1's map, the text screen,
            ; layer 2's map, 2 KB each.  A blank has the time for two of them, or for
            ; one beside a draw queue of some size; the next blank goes on where this
            ; one stopped.
            ldy  snes.copy_allow
            ldx  snes.copy_turn
            lda  #3
            sta  snes.copy_tries
_copies     cpx  #1
            beq  _ctext
            bcs  _cmap2
            lda  snes.map_held
            eor  #$ff
            and  snes.map_dirty
            and  #1
            beq  _cnext
            lda  #1
            trb  snes.map_dirty
            lda  #>snes.VRAM_MAP1
            sta  $2117
            lda  #>snes.MAP1_COPY
            bra  _csend
_cmap2      lda  snes.map_held
            eor  #$ff
            and  snes.map_dirty
            and  #2
            beq  _cnext
            lda  #2
            trb  snes.map_dirty
            lda  #>snes.VRAM_MAP2
            sta  $2117
            lda  #>snes.MAP2_COPY
            bra  _csend
_ctext      lda  snes.text_busy
            bne  _cnext
            lda  snes.text_dirty
            beq  _cnext
            stz  snes.text_dirty
            lda  #>snes.VRAM_TEXT
            sta  $2117
            lda  #>snes.TEXT_SHADOW
_csend      sta  $4303              ; (the three are in one bank, each at a page's start)
            stz  $4302
            lda  #`snes.TEXT_SHADOW
            sta  $4304
            lda  #$80
            sta  $2115
            stz  $2116
            lda  #$01
            sta  $4300              ; to two registers in turn
            lda  #$18
            sta  $4301              ; ($2118 and $2119)
            stz  $4305
            lda  #$08
            sta  $4306              ; 2048 bytes
            lda  #$01
            sta  $420b
            dey
_cnext      inx
            cpx  #3
            bcc  +
            ldx  #0
+           cpy  #0
            beq  +
            dec  snes.copy_tries
            bne  _copies
+           stx  snes.copy_turn
+           inc  snes.frames_lo
            bne  +
            inc  snes.frames_mid
            bne  +
            inc  snes.frames_hi
+           rep  #$30
            .al
            .xl
            pld
            plb
            ply
            plx
            pla
            rti
            .as
            .xs

_font
            .binary "oscii.bin"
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
            clc
            xce                     ; (sys.exit comes here in emulation mode)
            pha
-           lda  snes.text_dirty
            bne  -
            pla
            sta  snes.ECHO_CODE
-           jmp  -
        }}
    }
}
