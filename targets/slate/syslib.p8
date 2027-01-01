; Prog8 definitions for Slate (Shale + Slate), the operating system for the 65816
; Commander X16: a program in a file, NAME.APP, that runs in one RAM bank at $A000.
; Everything the system does for a program is a system call (COP with the number in
; X): the module "slate" has them.  p8p8's own.

%option no_symbol_prefixing, ignore_unused

cbm {
    ; The three routines that the shared print and input code goes through.  Output
    ; is handle 1 and input handle 0 of the task: the terminal, a pipe or a file.

    ; Writes a character.  A system call costs about 100 cycles, so the characters
    ; are collected and written at the end of a line, when 80 are waiting, before
    ; input is read, and when the program ends (txt.flush() for any other moment).
    asmsub CHROUT(ubyte character @ A) {
        %asm {{
            .if p8b_slateapp.runtime != 0
            ; (the runtime library's output block collects them; its entry keeps A and Y)
            phx
            rep  #$30
            .al
            .xl
            and  #$00ff
            ldx  #p8_sys_startup.out_block
            jsr  RT_OUT_CHAR            ; (keeps Y)
            sep  #$30
            .as
            .xs
            plx
            rts
            .else
            phx
            ldx  p8_sys_startup.out_length
            sta  p8_sys_startup.out_buffer,x
            inx
            stx  p8_sys_startup.out_length
            cmp  #10
            beq  +
            cpx  #p8_sys_startup.OUT_SIZE
            bcc  _done
+           pha
            phy
            jsr  p8_sys_startup.flush
            ply
            pla
_done       plx
            rts
            .endif
            ; !notreached!
        }}
    }

    ; Waits for a byte of the input.  The end of a line is 13, as a keyboard's Return
    ; (a line feed in the input is given as that); at the end of the input: 13, and
    ; txt.eof() is true from then on.
    asmsub CHRIN() -> ubyte @A {
        %asm {{
            phx
            phy
            jsr  p8_sys_startup.flush
            jsr  p8_sys_startup.read_byte
            ply
            plx
            clc
            rts
        }}
    }

    ; A byte of the input if one is waiting: carry clear and the byte, or carry set and 0.
    asmsub GETIN() -> bool @Pc, ubyte @A {
        %asm {{
            phx
            phy
            jsr  p8_sys_startup.flush
            rep  #$30
            .al
            .xl
            lda  #0
            ldx  #p8_sys_startup.SWI_READY
            cop  #0
            sep  #$30
            .as
            .xs
            bcs  _none
            cmp  #0
            beq  _none
            jsr  p8_sys_startup.read_byte
            ldx  p8_sys_startup.at_end
            bne  _none
            ply
            plx
            clc
            rts
_none       ply
            plx
            lda  #0
            sec
            rts
        }}
    }
}

%import shared_sys_functions
%import shared_endian_helpers

sys {
    ; ------- lowlevel system routines --------

    const ubyte target = 83        ;  compilation target specifier.  255=virtual, 128=C128, 64=C64, 32=PET, 25=Foenix F256, 16=CommanderX16, 8=atari800XL, 7=Neo6502, 6=wdcsxb6, 5=rp6502

    const ubyte SIZEOF_BOOL  = sizeof(bool)
    const ubyte SIZEOF_BYTE  = sizeof(byte)
    const ubyte SIZEOF_UBYTE = sizeof(ubyte)
    const ubyte SIZEOF_WORD  = sizeof(word)
    const ubyte SIZEOF_UWORD = sizeof(uword)
    const ubyte SIZEOF_LONG  = sizeof(long)
    ;const ubyte SIZEOF_POINTER = sizeof(&sys.wait)
    const ubyte SIZEOF_FLOAT = 0    ; undefined, no floats supported
    const byte  MIN_BYTE     = -128
    const byte  MAX_BYTE     = 127
    const ubyte MIN_UBYTE    = 0
    const ubyte MAX_UBYTE    = 255
    const word  MIN_WORD     = -32768
    const word  MAX_WORD     = 32767
    const uword MIN_UWORD    = 0
    const uword MAX_UWORD    = 65535
    ; MIN_FLOAT and MAX_FLOAT are defined in the floats module if importec


    asmsub  reset_system()  {
        ; There is no reset for a program: it ends, with exit code 255.
        %asm {{
            lda  #255
            jmp  sys.exit
        }}
    }

    asmsub entropy() -> uword @AY {
        ; -- 16 bits to seed a random generator with (math.rndseed).  Every call gives
        ;    another number.  From: the system's tick counter, which depends on when
        ;    the program was started.  (Not in upstream's library: p8p8's own.)
        %asm {{
            rep  #$30
            .al
            .xl
            ldx  #p8_sys_startup.SWI_TICKS
            cop  #0
            eor  _last
            asl  a
            adc  #$9e37
            sta  _last
            sep  #$30
            .as
            .xs
            xba
            tay
            xba
            rts
            .section BSS
_last       .word ?
            .send BSS
            ; !notreached!
        }}
    }

    asmsub wait(uword jiffies @AY) {
        ; --- wait approximately the given number of jiffies (1/60th seconds).  The
        ;     system's ticks are 1/125 second: two for a jiffy, and one more for
        ;     every twelve.  Other programs run meanwhile.
        %asm {{
            sta  P8ZP_SCRATCH_W1
            sty  P8ZP_SCRATCH_W1+1
            jsr  p8_sys_startup.flush
            rep  #$30
            .al
            .xl
            lda  P8ZP_SCRATCH_W1
            beq  _done
            cmp  #15000
            bcc  +
            lda  #15000
+           sta  P8ZP_SCRATCH_W1
            asl  a
            sta  P8ZP_SCRATCH_W2
            lda  P8ZP_SCRATCH_W1
            lsr  a
            lsr  a
            lsr  a
            lsr  a
            clc
            adc  P8ZP_SCRATCH_W2
            ldx  #p8_sys_startup.SWI_SLEEP
            cop  #0
_done       sep  #$30
            .as
            .xs
            rts
        }}
    }

    asmsub waitvsync() clobbers(A) {
        ; --- a program here does not see the picture's timing: this waits two ticks
        ;     (1/62 second), and other programs run meanwhile.
        %asm {{
            phx
            phy
            jsr  p8_sys_startup.flush
            rep  #$30
            .al
            .xl
            lda  #2
            ldx  #p8_sys_startup.SWI_SLEEP
            cop  #0
            sep  #$30
            .as
            .xs
            ply
            plx
            rts
        }}
    }

    asmsub internal_stringcopy(uword source @R0, uword target @AY) clobbers (A,Y) {
        ; Called when the compiler wants to assign a string value to another string.
        %asm {{
		sta  P8ZP_SCRATCH_W1
		sty  P8ZP_SCRATCH_W1+1
		lda  cx16.r0
		ldy  cx16.r0+1
		jmp  prog8_lib.strcpy
        }}
    }



    sub disable_caseswitch() {
        ; no-op
    }

    sub enable_caseswitch() {
        ; no-op
    }


    asmsub exit(ubyte returnvalue @A) {
        ; -- immediately exit the program with a return code in the A register
        %asm {{
            sta  p8_sys_startup.cleanup_at_exit._exitcode
            jmp  p8_sys_startup.cleanup_at_exit
        }}
    }

    asmsub exit2(ubyte resulta @A, ubyte resultx @X, ubyte resulty @Y) {
        ; -- immediately exit the program with result values in the A, X and Y registers.
        %asm {{
            sta  p8_sys_startup.cleanup_at_exit._exitcode
            stx  p8_sys_startup.cleanup_at_exit._exitcodeX
            sty  p8_sys_startup.cleanup_at_exit._exitcodeY
            jmp  p8_sys_startup.cleanup_at_exit
        }}
    }

    asmsub exit3(ubyte resulta @A, ubyte resultx @X, ubyte resulty @Y, bool carry @Pc) {
        ; -- immediately exit the program with result values in the A, X and Y registers, and the Carry flag in the status register.
        %asm {{
            sta  p8_sys_startup.cleanup_at_exit._exitcode
            lda  #0
            rol  a
            sta  p8_sys_startup.cleanup_at_exit._exitcarry
            stx  p8_sys_startup.cleanup_at_exit._exitcodeX
            sty  p8_sys_startup.cleanup_at_exit._exitcodeY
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
        %asm {{
			php
			clv
			.byte $e2, $ea  ; SEP #$ea, should be interpreted as 2 NOPs by 6502. 65c816 will set the Overflow flag.
			bvc +
			lda #1
			plp
			rts
+			lda #0
			plp
			rts
        }}
    }
}

cx16 {
; the sixteen virtual 16-bit registers in both normal unsigned mode and signed mode (s)
    &uword r0  = $0028
    &uword r1  = $002a
    &uword r2  = $002c
    &uword r3  = $002e
    &uword r4  = $0030
    &uword r5  = $0032
    &uword r6  = $0034
    &uword r7  = $0036
    &uword r8  = $0038
    &uword r9  = $003a
    &uword r10 = $003c
    &uword r11 = $003e
    &uword r12 = $0040
    &uword r13 = $0042
    &uword r14 = $0044
    &uword r15 = $0046

    ; signed word versions
    &word r0s  = $0028
    &word r1s  = $002a
    &word r2s  = $002c
    &word r3s  = $002e
    &word r4s  = $0030
    &word r5s  = $0032
    &word r6s  = $0034
    &word r7s  = $0036
    &word r8s  = $0038
    &word r9s  = $003a
    &word r10s = $003c
    &word r11s = $003e
    &word r12s = $0040
    &word r13s = $0042
    &word r14s = $0044
    &word r15s = $0046

    ; signed long versions
    &long r0r1sl = $0028
    &long r2r3sl = $002c
    &long r4r5sl = $0030
    &long r6r7sl = $0034
    &long r8r9sl = $0038
    &long r10r11sl = $003c
    &long r12r13sl = $0040
    &long r14r15sl = $0044

    ; ubyte versions (low and high bytes)
    &ubyte r0L  = $0028
    &ubyte r1L  = $002a
    &ubyte r2L  = $002c
    &ubyte r3L  = $002e
    &ubyte r4L  = $0030
    &ubyte r5L  = $0032
    &ubyte r6L  = $0034
    &ubyte r7L  = $0036
    &ubyte r8L  = $0038
    &ubyte r9L  = $003a
    &ubyte r10L = $003c
    &ubyte r11L = $003e
    &ubyte r12L = $0040
    &ubyte r13L = $0042
    &ubyte r14L = $0044
    &ubyte r15L = $0046

    &ubyte r0H  = $0029
    &ubyte r1H  = $002b
    &ubyte r2H  = $002d
    &ubyte r3H  = $002f
    &ubyte r4H  = $0031
    &ubyte r5H  = $0033
    &ubyte r6H  = $0035
    &ubyte r7H  = $0037
    &ubyte r8H  = $0039
    &ubyte r9H  = $003b
    &ubyte r10H = $003d
    &ubyte r11H = $003f
    &ubyte r12H = $0041
    &ubyte r13H = $0043
    &ubyte r14H = $0045
    &ubyte r15H = $0047

    ; signed byte versions (low and high bytes)
    &byte r0sL  = $0028
    &byte r1sL  = $002a
    &byte r2sL  = $002c
    &byte r3sL  = $002e
    &byte r4sL  = $0030
    &byte r5sL  = $0032
    &byte r6sL  = $0034
    &byte r7sL  = $0036
    &byte r8sL  = $0038
    &byte r9sL  = $003a
    &byte r10sL = $003c
    &byte r11sL = $003e
    &byte r12sL = $0040
    &byte r13sL = $0042
    &byte r14sL = $0044
    &byte r15sL = $0046

    &byte r0sH  = $0029
    &byte r1sH  = $002b
    &byte r2sH  = $002d
    &byte r3sH  = $002f
    &byte r4sH  = $0031
    &byte r5sH  = $0033
    &byte r6sH  = $0035
    &byte r7sH  = $0037
    &byte r8sH  = $0039
    &byte r9sH  = $003b
    &byte r10sH = $003d
    &byte r11sH = $003f
    &byte r12sH = $0041
    &byte r13sH = $0043
    &byte r14sH = $0045
    &byte r15sH = $0047

    ; boolean versions
    &bool r0bL  = $0028
    &bool r1bL  = $002a
    &bool r2bL  = $002c
    &bool r3bL  = $002e
    &bool r4bL  = $0030
    &bool r5bL  = $0032
    &bool r6bL  = $0034
    &bool r7bL  = $0036
    &bool r8bL  = $0038
    &bool r9bL  = $003a
    &bool r10bL = $003c
    &bool r11bL = $003e
    &bool r12bL = $0040
    &bool r13bL = $0042
    &bool r14bL = $0044
    &bool r15bL = $0046

    &bool r0bH  = $0029
    &bool r1bH  = $002b
    &bool r2bH  = $002d
    &bool r3bH  = $002f
    &bool r4bH  = $0031
    &bool r5bH  = $0033
    &bool r6bH  = $0035
    &bool r7bH  = $0037
    &bool r8bH  = $0039
    &bool r9bH  = $003b
    &bool r10bH = $003d
    &bool r11bH = $003f
    &bool r12bH = $0041
    &bool r13bH = $0043
    &bool r14bH = $0045
    &bool r15bH = $0047

    asmsub save_virtual_registers() clobbers(A,Y) {
        %asm {{
            phx
            ldx  #31
    -       lda  cx16.r0,x
            sta  _cx16_vreg_storage,x
            dex
            bpl  -
            plx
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
            phx
            ldx  #31
    -       lda  save_virtual_registers._cx16_vreg_storage,x
            sta  cx16.r0,x
            dex
            bpl  -
            plx
            rts
        }}
    }
}

p8_sys_startup {
    ; program startup and shutdown machinery, and the output buffer.

    %asm {{
SWI_EXIT  = $01
SWI_SLEEP = $04
SWI_TICKS = $05
SWI_READ  = $0c
SWI_WRITE = $0d
SWI_READY = $16
OUT_SIZE  = 80
            .section BSS
out_length  .word ?             ; (a word: the system call takes it as it is)
out_buffer  .fill OUT_SIZE
in_byte     .word ?
at_end      .byte ?             ; the input has ended
            .send BSS

            .if p8b_slateapp.runtime != 0
            ; (not among the variables that the program's start clears: the block is
            ; set up before that)
            .section BSS_NOCLEAR
out_block   .fill 10                ; the runtime library's output block for handle 1
            .send BSS_NOCLEAR
            .endif

; Writes what is waiting to handle 1.  Keeps nothing.
flush
            .if p8b_slateapp.runtime != 0
            rep  #$30
            .al
            .xl
            ldx  #out_block
            jsr  RT_OUT_FLUSH
            sep  #$30
            .as
            .xs
            rts
            .else
            lda  out_length
            beq  +
            rep  #$30
            .al
            .xl
            lda  #out_buffer
            sta  $00
            lda  out_length
            sta  $02
            lda  #1
            ldx  #SWI_WRITE
            cop  #0
            stz  out_length
            sep  #$30
            .as
            .xs
+           rts
            .endif

; A = the next byte of handle 0, waiting for it; 13 for a line feed, and 13 with
; at_end set at its end.
read_byte   lda  at_end
            bne  _ended
            rep  #$30
            .al
            .xl
            lda  #in_byte
            sta  $00
            lda  #1
            sta  $02
            lda  #0
            ldx  #SWI_READ
            cop  #0
            sep  #$30
            .as
            .xs
            bcs  _end
            cmp  #0
            beq  _end
            lda  in_byte
            cmp  #10
            beq  _ended
            rts
_end        lda  #1
            sta  at_end
_ended      lda  #13
            rts
    }}

    asmsub  init_system()  {
        ; The system has set everything up; memory the file does not fill is zero.
        %asm {{
            cld
            .if p8b_slateapp.runtime != 0
            ; the output block: handle 1, the buffer, written at the end of every line
            rep  #$30
            .al
            .xl
            lda  #OUT_SIZE
            sta  $00
            lda  #OUT_LINES
            sta  $02
            ldx  #out_block
            ldy  #out_buffer
            lda  #1
            jsr  RT_OUT_INIT
            sep  #$30
            .as
            .xs
            .endif
            rts
        }}
    }

    asmsub  init_system_phase2()  {
        %asm {{
            rts
        }}
    }

    asmsub  cleanup_at_exit() {
        ; executed when the main subroutine does rts, and by sys.exit(): what was
        ; printed is written, and the program ends with the system's EXIT call, its
        ; exit code what sys.exit() was given (0 when the main subroutine returned).
        ; The system closes the files and the windows and frees the memory.
        %asm {{
            jsr  flush
            rep  #$30
            .al
            .xl
            lda  _exitcode
            and  #$00ff
            ldx  #SWI_EXIT
            cop  #0
            .as
            .xs
-           bra  -

            .section BSS
_exitcarry  .byte ?
_exitcode   .byte ?
_exitcodeX  .byte ?
_exitcodeY  .byte ?
            .send BSS

            ; !notreached!
        }}
    }

}
