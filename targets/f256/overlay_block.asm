; Overlays in the Foenix F256's RAM blocks (p8p8): what the thunks and stubs of the target
; file use.  p8c includes this file in a program with overlays.
;
; Overlay n is RAM block 7+n, a segment of the program's own .pgz at that block's address
; ($010000 for overlay 1): the kernel's loader puts it there.  It runs at $a000-$bfff, the
; MMU's slot 5, whose block is the byte at $000d while the table of blocks is open (the
; program's start opens it).
;
; The slot is the program's own while its main part runs: what it has there (a block of
; xmem's) stays there, also across code that is in an overlay.  So the overlay's block is
; in the slot only while the overlay's code runs, and the block the main program had is
; kept in p8_overlay_outside meanwhile (with $03, which has the two upper bits of a
; block's number on a machine with 2 MB: xmem's blocks have them, an overlay's has none):
;   into an overlay from the main program    outside = the block; the overlay's block;
;                                            afterwards the block = outside
;   out of an overlay into the main program  the block = outside; afterwards
;                                            outside = the block; the overlay's block
;   from one overlay into another            that one's block, and afterwards this one's

p8_overlay_a        .byte  0    ; A on its way into or out of a subroutine
p8_overlay_p        .byte  0    ; and the flags, for a subroutine in assembly
p8_overlay_outside  .byte  0    ; the block of the main program, while an overlay runs
p8_overlay_outside_x .byte 0   ; and the upper bits of its number ($03), on a machine with 2 MB

; before a call out of an overlay: the main program's block
p8_overlay_leave    .proc
        sta  p8_overlay_a
        lda  p8_overlay_outside
        sta  $0d
        lda  p8_overlay_outside_x
        sta  $03
        lda  p8_overlay_a
        rts
        .pend

; the same with the flags kept, for a subroutine in assembly
p8_overlay_leave_p  .proc
        php
        sta  p8_overlay_a
        pla
        sta  p8_overlay_p
        lda  p8_overlay_outside
        sta  $0d
        lda  p8_overlay_outside_x
        sta  $03
        lda  p8_overlay_p
        pha
        lda  p8_overlay_a
        plp
        rts
        .pend

; after a call into an overlay from the main program: the main program's block again
p8_overlay_out      .proc
        sta  p8_overlay_a
        lda  p8_overlay_outside
        sta  $0d
        lda  p8_overlay_outside_x
        sta  $03
        lda  p8_overlay_a
        rts
        .pend

p8_overlay_out_p    .proc
        php
        sta  p8_overlay_a
        pla
        sta  p8_overlay_p
        lda  p8_overlay_outside
        sta  $0d
        lda  p8_overlay_outside_x
        sta  $03
        lda  p8_overlay_p
        pha
        lda  p8_overlay_a
        plp
        rts
        .pend
