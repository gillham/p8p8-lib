; Arithmetic for the 65816 in native mode: the routines of math.asm that gain most from
; 16-bit registers, with the same arguments and results.  p8p8's own.
;
; The compiler calls these in place of math.asm's in a program that stays in native mode
; (a target with native65816 = rest and a 65816 as its CPU).  They are entered and left
; with 8-bit registers, as the rest of the program has them.

            .if p8_native65816 != 0

; One 16 x 16 multiplication, for code with a 16-bit accumulator and 8-bit index
; registers: \1 = a factor, which becomes the low word of the product; \2 = the other
; factor, which stays.  A = the high word.
p8n_mul16   .macro
            lda  #0
            ldx  #17
            clc
-           ror  a
            ror  \1
            bcc  +
            clc
            adc  \2
+           dex
            bne  -
            .endm

; P8ZP_SCRATCH_W1 / P8ZP_SCRATCH_W2 -> quotient in P8ZP_SCRATCH_W1, remainder in A.
; By 0: quotient 65535, remainder 0.  With a 16-bit accumulator; changes X.
n_div16     .proc
            .al
            lda  P8ZP_SCRATCH_W2
            beq  _zero
            lda  #0
            ldx  #16
            asl  P8ZP_SCRATCH_W1
_bit        rol  a
            bcs  _take
            cmp  P8ZP_SCRATCH_W2
            bcc  _next
_take       sbc  P8ZP_SCRATCH_W2        ; (carry is set)
            sec
_next       rol  P8ZP_SCRATCH_W1
            dex
            bne  _bit
            rts
_zero       lda  #$ffff
            sta  P8ZP_SCRATCH_W1
            lda  #0
            rts
            .as
            .pend

n_divmod_uw_asm .proc
            ; -- divide two unsigned words
            ;    input:  P8ZP_SCRATCH_W1: 16 bit number, A/Y: 16 bit divisor
            ;    output: P8ZP_SCRATCH_W2: 16 bit remainder, A/Y: 16 bit division result
            ;    division by zero will result in quotient = 65535 and remainder = 0
            sta  P8ZP_SCRATCH_W2
            sty  P8ZP_SCRATCH_W2+1
            rep  #$20
            .al
            jsr  n_div16
            sta  P8ZP_SCRATCH_W2
            sep  #$20
            .as
            lda  P8ZP_SCRATCH_W1
            ldy  P8ZP_SCRATCH_W1+1
            rts
            .pend

n_divmod_w_asm .proc
            ; -- signed word division: everything positive, and the signs afterwards
            ;    input:  P8ZP_SCRATCH_W1: 16 bit dividend, A/Y: 16 bit divisor
            ;    output: A/Y: 16 bit quotient, P8ZP_SCRATCH_W2: 16 bit remainder
            ;    the remainder takes the sign of the dividend (truncating division)
            sta  P8ZP_SCRATCH_W2
            sty  P8ZP_SCRATCH_W2+1
            lda  P8ZP_SCRATCH_W1+1
            pha                         ; the dividend's sign, for the remainder
            eor  P8ZP_SCRATCH_W2+1
            pha                         ; the quotient's sign
            rep  #$20
            .al
            lda  P8ZP_SCRATCH_W1
            bpl  +
            eor  #$ffff
            inc  a
            sta  P8ZP_SCRATCH_W1
+           lda  P8ZP_SCRATCH_W2
            bpl  +
            eor  #$ffff
            inc  a
            sta  P8ZP_SCRATCH_W2
+           jsr  n_div16
            sta  P8ZP_SCRATCH_W2
            sep  #$20
            .as
            pla
            bpl  +
            rep  #$20
            .al
            lda  #0
            sec
            sbc  P8ZP_SCRATCH_W1
            sta  P8ZP_SCRATCH_W1
            sep  #$20
            .as
+           pla
            bpl  +
            rep  #$20
            .al
            lda  #0
            sec
            sbc  P8ZP_SCRATCH_W2
            sta  P8ZP_SCRATCH_W2
            sep  #$20
            .as
+           lda  P8ZP_SCRATCH_W1
            ldy  P8ZP_SCRATCH_W1+1
            rts
            .pend

n_multiply_longs .proc
            ; 32-bit multiplication, signed or not: the low 32 bits of the product.
            ; long1 in cx16.r12/r13, long2 in cx16.r14/r15, result in cx16.r14/r15
            ; clobbers R12+R13 and X.
            ; low * low, and on top of its high word the low words of low1 * high2 and
            ; high1 * low2; a high word that is 0 costs nothing.
            rep  #$20
            .al
            lda  cx16.r15
            beq  +
            #p8n_mul16 cx16.r15, cx16.r12       ; r15 = low word of low1 * high2
+           lda  cx16.r13
            beq  +
            #p8n_mul16 cx16.r13, cx16.r14       ; r13 = low word of high1 * low2
+           lda  cx16.r15
            clc
            adc  cx16.r13
            sta  cx16.r15
            #p8n_mul16 cx16.r12, cx16.r14       ; r12 = low word of low1 * low2, A = its high word
            clc
            adc  cx16.r15
            sta  cx16.r15
            lda  cx16.r12
            sta  cx16.r14
            sep  #$20
            .as
            rts
            .pend

n_div_longs .proc
            ; 32-bit SIGNED division.
            ; long1 in cx16.r12/r13, long2 in cx16.r14/r15, result in cx16.r14/r15;
            ; the remainder, with the sign of the dividend, in P8ZP_SCRATCH_W1 (low
            ; word) and P8ZP_SCRATCH_W2 (high word).  By 0: quotient -1, remainder 0.
            ; clobbers A, X, cx16.r12, cx16.r13
            lda  cx16.r13+1
            pha                         ; the dividend's sign, for the remainder
            eor  cx16.r15+1
            pha                         ; the quotient's sign
            rep  #$20
            .al
            lda  cx16.r13
            bpl  +
            lda  #0
            sec
            sbc  cx16.r12
            sta  cx16.r12
            lda  #0
            sbc  cx16.r13
            sta  cx16.r13
+           lda  cx16.r15
            bpl  +
            lda  #0
            sec
            sbc  cx16.r14
            sta  cx16.r14
            lda  #0
            sbc  cx16.r15
            sta  cx16.r15
+           ; the quotient's bits come into cx16.r12/r13 as the dividend's go out
            lda  cx16.r15
            bne  _long
            lda  cx16.r14
            beq  _zero
            ; a divisor of 16 bits: the remainder is a word, in A
            lda  #0
            ldx  #32
_bit16      asl  cx16.r12
            rol  cx16.r13
            rol  a
            bcs  _take16
            cmp  cx16.r14
            bcc  _next16
_take16     sbc  cx16.r14               ; (carry is set)
            inc  cx16.r12
_next16     dex
            bne  _bit16
            sta  P8ZP_SCRATCH_W1
            stz  P8ZP_SCRATCH_W2
            bra  _signs
_zero       lda  #$ffff
            sta  cx16.r14
            sta  cx16.r15
            stz  P8ZP_SCRATCH_W1
            stz  P8ZP_SCRATCH_W2
            sep  #$20
            .as
            pla
            pla
            rts
            .al
_long       stz  P8ZP_SCRATCH_W1
            stz  P8ZP_SCRATCH_W2
            ldx  #32
_bit        asl  cx16.r12
            rol  cx16.r13
            rol  P8ZP_SCRATCH_W1
            rol  P8ZP_SCRATCH_W2
            bcs  _take
            lda  P8ZP_SCRATCH_W1
            cmp  cx16.r14
            lda  P8ZP_SCRATCH_W2
            sbc  cx16.r15
            bcc  _next
_take       lda  P8ZP_SCRATCH_W1
            sec
            sbc  cx16.r14
            sta  P8ZP_SCRATCH_W1
            lda  P8ZP_SCRATCH_W2
            sbc  cx16.r15
            sta  P8ZP_SCRATCH_W2
            inc  cx16.r12
_next       dex
            bne  _bit
_signs      lda  cx16.r12
            sta  cx16.r14
            lda  cx16.r13
            sta  cx16.r15
            sep  #$20
            .as
            pla
            bpl  +
            rep  #$20
            .al
            lda  #0
            sec
            sbc  cx16.r14
            sta  cx16.r14
            lda  #0
            sbc  cx16.r15
            sta  cx16.r15
            sep  #$20
            .as
+           pla
            bpl  +
            rep  #$20
            .al
            lda  #0
            sec
            sbc  P8ZP_SCRATCH_W1
            sta  P8ZP_SCRATCH_W1
            lda  #0
            sbc  P8ZP_SCRATCH_W2
            sta  P8ZP_SCRATCH_W2
            sep  #$20
            .as
+           rts
            .pend

            .endif
