;
; --- a program of several banks for Slate: what its calls between banks share (experimental) ---
;
; Included in a program with overlays, in the main program, which is in every bank.
; (The start code, p8_slate_prepare, is in startup.asm.)
;
; A way into an overlay is
;       jsr  p8_overlay_enter_N         ; sta p8_ov_a / lda the bank of overlay N / jmp enter
;       jsr  the subroutine
;       jmp  p8_overlay.leave
; A and the carry go in and come out as they are; X and Y are not touched.  The bank
; that was there is on the stack, under the subroutine's return address.

p8_overlay .block
; A = the bank to choose; p8_ov_a = the caller's A
enter   .proc
        sta  p8_ov_p
        pla
        sta  p8_ov_r
        pla
        sta  p8_ov_r+1
        lda  @w $0000
        pha                             ; the bank to come back to
        pei  (p8_ov_r)                  ; and the way back into the thunk above it
        lda  p8_ov_p
        sta  @w $0000                   ; (the code goes on in that bank's copy of itself)
        lda  p8_ov_a
        rts
        .pend

leave   .proc
        sta  p8_ov_a
        pla
        sta  @w $0000
        lda  p8_ov_a
        rts
        .pend
        .bend
