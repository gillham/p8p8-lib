; --- F256 with flat memory: calls out of a bank ---
; A jsr and a jmp stay in their bank on the 65816.  p8c writes every jsr and jmp of an
; overlay's code as one of these, and the assembler makes it a plain one where the
; destination is in the same bank.  A call out of the bank leaves two return addresses:
; the subroutine's rts goes to an rtl that is at $0202 of every bank (after the main
; program's first instruction, and the third byte of an overlay), and that comes back
; here.  No register and no flag is changed on the way.
p8far_jsr .macro
        .if ((\1) >> 16) == (* >> 16)
        jsr  \1
        .else
        .block
        phk
        pea  #<>_back-1
        pea  #$0202-1
        jml  \1
_back
        .bend
        .endif
        .endm

; (a jump out of the bank: the destination's rts returns for this code, through the rts
; that is at $0203 of every overlay)
p8far_jmp .macro
        .if ((\1) >> 16) == (* >> 16)
        jmp  \1
        .else
        phk
        pea  #$0203-1
        pea  #$0202-1
        jml  \1
        .endif
        .endm

p8far_bra .macro
        .if ((\1) >> 16) == (* >> 16)
        bra  \1
        .else
        phk
        pea  #$0203-1
        pea  #$0202-1
        jml  \1
        .endif
        .endm
