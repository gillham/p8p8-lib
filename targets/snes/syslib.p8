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
            lda  #$80
            sta  $2115              ; the address goes up after the second byte of a word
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
            ; an empty text screen
            jsr  txt.clear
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
            lda  #$04
            sta  $212c              ; layer 3 is shown
            lda  #1
            sta  snes.text_dirty
            lda  #$81
            sta  $4200              ; the vertical blank's interrupt, and the controllers are read
            lda  #$0f
            sta  $2100              ; the picture, at full brightness
            rts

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
            lda  snes.text_busy
            bne  +
            lda  snes.text_dirty
            beq  +
            stz  snes.text_dirty
            ; the text screen, as one block (2 KB take some twelve lines' time)
            lda  #$80
            sta  $2115
            stz  $2116
            lda  #>snes.VRAM_TEXT
            sta  $2117
            lda  #$01
            sta  $4300              ; to two registers in turn
            lda  #$18
            sta  $4301              ; ($2118 and $2119)
            lda  #<snes.TEXT_SHADOW
            sta  $4302
            lda  #>snes.TEXT_SHADOW
            sta  $4303
            lda  #`snes.TEXT_SHADOW
            sta  $4304
            stz  $4305
            lda  #$08
            sta  $4306              ; 2048 bytes
            lda  #$01
            sta  $420b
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
