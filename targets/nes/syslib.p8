; Prog8 definitions for the Nintendo Entertainment System (p8p8's nes target):
; the machine's registers, the routine that runs in every vertical blank, and the
; start and the end of a program.
;
; The picture chip (the PPU) can only be written to while it draws nothing: in the
; vertical blank, some 2200 processor cycles sixty times a second.  So nothing in a
; program writes to it directly.  What is to change on the screen is put into a small
; list (nes.queue) and the routine of the vertical blank (in p8_sys_startup.init_system) writes it.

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

    ; ---- the list of what the vertical blank writes ----
    ; Entries of three bytes: the PPU's address (high, low) and a byte to put there.
    ; With the high byte's top bit set: 32 spaces from that address on (a row of text).
    ; These are at addresses of their own, below the program's variables ($0300-$033f):
    ; a program clears its variables when it starts, after the library has started the
    ; screen.
    const ubyte QUEUE_MAX = 48
    &ubyte[QUEUE_MAX] queue = $0300
    &ubyte queue_used = $0330   ; in bytes
    &ubyte queue_busy = $0331   ; the program is changing the list: the blank leaves it alone
    &ubyte ctrl       = $0332   ; what PPUCTRL and PPUMASK are set to in every blank
    &ubyte mask       = $0333
    &ubyte scroll_y   = $0334
    &ubyte frames_lo  = $0335   ; counts the vertical blanks (60 a second; 50 on a PAL machine)
    &ubyte frames_mid = $0336
    &ubyte frames_hi  = $0337

    asmsub put(ubyte high @A, ubyte low @X, ubyte value @Y) clobbers(A,X) {
        ; -- a byte for the PPU's memory at that address, written in the next vertical
        ;    blank.  Waits for one when the list is full.
        %asm {{
            sta  _high
            stx  _low
-           lda  queue_used
            cmp  #QUEUE_MAX
            bcs  -
            inc  queue_busy
            ldx  queue_used
            lda  _high
            sta  queue,x
            lda  _low
            sta  queue+1,x
            tya
            sta  queue+2,x
            inx
            inx
            inx
            stx  queue_used
            dec  queue_busy
            rts
            .section BSS
_high       .byte  ?
_low        .byte  ?
            .send BSS
            ; !notreached!
        }}
    }

    asmsub flush() clobbers(A) {
        ; -- waits until everything in the list is on the screen
        %asm {{
-           lda  queue_used
            bne  -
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
        ; -- the buttons of controller 0 or 1 that are down now (PAD_A and the others)
        %asm {{
            tax
            ldy  #1
            sty  $4016
            dey
            sty  $4016
            ldy  #8
-           lda  $4016,x
            lsr  a
            rol  P8ZP_SCRATCH_B1
            dey
            bne  -
            lda  P8ZP_SCRATCH_B1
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
            ; second is empty (so a character has colour 1 on colour 0)
            bit  $2002
            lda  #0
            sta  $2006
            sta  $2006
            lda  #<_font
            sta  P8ZP_SCRATCH_W1
            lda  #>_font
            sta  P8ZP_SCRATCH_W1+1
            ldx  #128
_tile       ldy  #0
-           lda  (P8ZP_SCRATCH_W1),y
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
            lda  #%10000000         ; the vertical blank calls the routine below
            sta  nes.ctrl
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
            bit  $2002
            ldx  #0
_next       cpx  nes.queue_used
            bcs  _written
            lda  nes.queue,x
            bmi  _row
            sta  $2006
            lda  nes.queue+1,x
            sta  $2006
            lda  nes.queue+2,x
            sta  $2007
            inx
            inx
            inx
            bne  _next
_row        and  #$7f
            sta  $2006
            lda  nes.queue+1,x
            sta  $2006
            lda  #' '
            ldy  #32
-           sta  $2007
            dey
            bne  -
            inx
            inx
            inx
            bne  _next
_written    lda  #0
            sta  nes.queue_used
            ; the address register is the scroll position too: back to the table's
            ; start, then the scroll, then the control register (in this order)
            lda  #0
            sta  $2006
            sta  $2006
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

_font
            .binary "font8x8.bin"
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
