; The library's arithmetic routines (math.asm), with the ones that a program for Slate
; can have from the system's runtime library in ROM: p8p8's own module, in place of
; the library's prog8_math.p8.
;
; The compiler calls rt_multiply_words and the others here instead of math.asm's
; (the target's call_alias).  With "runtime = 1" in the program's block slateapp they
; call the ROM; without it they are math.asm's under another name.

prog8_math {
    %option no_symbol_prefixing

    %asm {{
        .if p8b_slateapp.runtime != 0

rt_multiply_words .proc
        ; A/Y * multiplier -> result (4 bytes), its low word also in A/Y
        sta  result
        sty  result+1
        rep  #$30
        .al
        .xl
        lda  result
        ldy  multiplier
        jsr  RT_MUL16
        sta  result
        sty  result+2
        sep  #$30
        .as
        .xs
        lda  result
        ldy  result+1
        rts
        .section BSS
multiplier .word ?
result  .fill 4
        .send BSS
        .pend

rt_divmod_uw_asm .proc
        ; P8ZP_SCRATCH_W1 / A/Y -> A/Y, remainder in P8ZP_SCRATCH_W2; by 0: 65535 and 0
        sta  P8ZP_SCRATCH_W2
        sty  P8ZP_SCRATCH_W2+1
        rep  #$30
        .al
        .xl
        lda  P8ZP_SCRATCH_W1
        ldy  P8ZP_SCRATCH_W2
        jsr  RT_UDIV16
        sty  P8ZP_SCRATCH_W2
        sta  P8ZP_SCRATCH_W1
        sep  #$30
        .as
        .xs
        ldy  P8ZP_SCRATCH_W1+1
        rts
        .pend

rt_divmod_w_asm .proc
        ; the same for signed words: cut toward 0, the remainder has the dividend's sign
        sta  P8ZP_SCRATCH_W2
        sty  P8ZP_SCRATCH_W2+1
        rep  #$30
        .al
        .xl
        lda  P8ZP_SCRATCH_W1
        ldy  P8ZP_SCRATCH_W2
        jsr  RT_SDIV16
        sty  P8ZP_SCRATCH_W2
        sta  P8ZP_SCRATCH_W1
        sep  #$30
        .as
        .xs
        ldy  P8ZP_SCRATCH_W1+1
        rts
        .pend

rt_multiply_longs .proc
        ; cx16.r12/r13 * cx16.r14/r15 -> cx16.r14/r15
        rep  #$30
        .al
        .xl
        lda  cx16.r14
        sta  $00
        lda  cx16.r15
        sta  $02
        lda  cx16.r12
        ldy  cx16.r13
        jsr  RT_MUL32
        sta  cx16.r14
        sty  cx16.r15
        sep  #$30
        .as
        .xs
        rts
        .pend

rt_div_longs .proc
        ; cx16.r12/r13 / cx16.r14/r15 -> cx16.r14/r15, signed; the remainder in
        ; P8ZP_SCRATCH_W1 (low word) and P8ZP_SCRATCH_W2 (high word), as math.asm leaves it
        rep  #$30
        .al
        .xl
        lda  cx16.r14
        sta  $00
        lda  cx16.r15
        sta  $02
        lda  cx16.r12
        ldy  cx16.r13
        jsr  RT_SDIV32
        sta  cx16.r14
        sty  cx16.r15
        lda  $00
        sta  P8ZP_SCRATCH_W1
        lda  $02
        sta  P8ZP_SCRATCH_W2
        sep  #$30
        .as
        .xs
        rts
        .pend

        .else

; (math.asm's word multiplication, and math816.asm's for the rest: a program for Slate
; stays in native mode)
rt_multiply_words = multiply_words
rt_divmod_uw_asm = n_divmod_uw_asm
rt_divmod_w_asm = n_divmod_w_asm
rt_multiply_longs = n_multiply_longs
rt_div_longs = n_div_longs

        .endif
    }}

	%asminclude "library:math.asm"
	%asminclude "library:math816.asm"
}
