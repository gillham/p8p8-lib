; Prog8 definitions for the Sega Genesis / Mega Drive (the genesis target of p8p8): a
; cartridge without extra chips.  The 68000 runs the program from the ROM; the
; variables are in the machine's 64 KB of RAM.
;
; p8p8's own.

%option no_symbol_prefixing, ignore_unused
%import shared_m68k_memory_routines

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
