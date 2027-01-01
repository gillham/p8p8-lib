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
    &uword r0  = $a028
    &uword r1  = $a02a
    &uword r2  = $a02c
    &uword r3  = $a02e
    &uword r4  = $a030
    &uword r5  = $a032
    &uword r6  = $a034
    &uword r7  = $a036
    &uword r8  = $a038
    &uword r9  = $a03a
    &uword r10 = $a03c
    &uword r11 = $a03e
    &uword r12 = $a040
    &uword r13 = $a042
    &uword r14 = $a044
    &uword r15 = $a046

    ; signed word versions
    &word r0s  = $a028
    &word r1s  = $a02a
    &word r2s  = $a02c
    &word r3s  = $a02e
    &word r4s  = $a030
    &word r5s  = $a032
    &word r6s  = $a034
    &word r7s  = $a036
    &word r8s  = $a038
    &word r9s  = $a03a
    &word r10s = $a03c
    &word r11s = $a03e
    &word r12s = $a040
    &word r13s = $a042
    &word r14s = $a044
    &word r15s = $a046

    ; signed long versions
    &long r0r1sl = $a028
    &long r2r3sl = $a02c
    &long r4r5sl = $a030
    &long r6r7sl = $a034
    &long r8r9sl = $a038
    &long r10r11sl = $a03c
    &long r12r13sl = $a040
    &long r14r15sl = $a044

    ; ubyte versions (low and high bytes)
    &ubyte r0L  = $a028
    &ubyte r1L  = $a02a
    &ubyte r2L  = $a02c
    &ubyte r3L  = $a02e
    &ubyte r4L  = $a030
    &ubyte r5L  = $a032
    &ubyte r6L  = $a034
    &ubyte r7L  = $a036
    &ubyte r8L  = $a038
    &ubyte r9L  = $a03a
    &ubyte r10L = $a03c
    &ubyte r11L = $a03e
    &ubyte r12L = $a040
    &ubyte r13L = $a042
    &ubyte r14L = $a044
    &ubyte r15L = $a046

    &ubyte r0H  = $a029
    &ubyte r1H  = $a02b
    &ubyte r2H  = $a02d
    &ubyte r3H  = $a02f
    &ubyte r4H  = $a031
    &ubyte r5H  = $a033
    &ubyte r6H  = $a035
    &ubyte r7H  = $a037
    &ubyte r8H  = $a039
    &ubyte r9H  = $a03b
    &ubyte r10H = $a03d
    &ubyte r11H = $a03f
    &ubyte r12H = $a041
    &ubyte r13H = $a043
    &ubyte r14H = $a045
    &ubyte r15H = $a047

    ; signed byte versions (low and high bytes)
    &byte r0sL  = $a028
    &byte r1sL  = $a02a
    &byte r2sL  = $a02c
    &byte r3sL  = $a02e
    &byte r4sL  = $a030
    &byte r5sL  = $a032
    &byte r6sL  = $a034
    &byte r7sL  = $a036
    &byte r8sL  = $a038
    &byte r9sL  = $a03a
    &byte r10sL = $a03c
    &byte r11sL = $a03e
    &byte r12sL = $a040
    &byte r13sL = $a042
    &byte r14sL = $a044
    &byte r15sL = $a046

    &byte r0sH  = $a029
    &byte r1sH  = $a02b
    &byte r2sH  = $a02d
    &byte r3sH  = $a02f
    &byte r4sH  = $a031
    &byte r5sH  = $a033
    &byte r6sH  = $a035
    &byte r7sH  = $a037
    &byte r8sH  = $a039
    &byte r9sH  = $a03b
    &byte r10sH = $a03d
    &byte r11sH = $a03f
    &byte r12sH = $a041
    &byte r13sH = $a043
    &byte r14sH = $a045
    &byte r15sH = $a047

    ; boolean versions
    &bool r0bL  = $a028
    &bool r1bL  = $a02a
    &bool r2bL  = $a02c
    &bool r3bL  = $a02e
    &bool r4bL  = $a030
    &bool r5bL  = $a032
    &bool r6bL  = $a034
    &bool r7bL  = $a036
    &bool r8bL  = $a038
    &bool r9bL  = $a03a
    &bool r10bL = $a03c
    &bool r11bL = $a03e
    &bool r12bL = $a040
    &bool r13bL = $a042
    &bool r14bL = $a044
    &bool r15bL = $a046

    &bool r0bH  = $a029
    &bool r1bH  = $a02b
    &bool r2bH  = $a02d
    &bool r3bH  = $a02f
    &bool r4bH  = $a031
    &bool r5bH  = $a033
    &bool r6bH  = $a035
    &bool r7bH  = $a037
    &bool r8bH  = $a039
    &bool r9bH  = $a03b
    &bool r10bH = $a03d
    &bool r11bH = $a03f
    &bool r12bH = $a041
    &bool r13bH = $a043
    &bool r14bH = $a045
    &bool r15bH = $a047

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

; Writes what is waiting to handle 1.  Keeps nothing.
flush       lda  out_length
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
