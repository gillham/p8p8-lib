; Overlays of a Picocomputer 6502 program (p8p8).
;
; p8c includes this file in a program with overlays (%overlay n).  An overlay's code is
; a file inside the program's own ROM file ("ROM:p8ov01", "ROM:p8ov02" ...: p8c puts
; them there) and runs in a window of main memory, one overlay at a time.  A call into
; an overlay goes through "call" below, which reads the overlay into the window when
; another one is there, calls the subroutine, and afterwards reads the overlay of its
; caller back in.  Overlays are code only, so nothing is ever written back.
;
; The file is read with the system's calls, 512 bytes at a time through the RIA's stack.
; So a call into another overlay uses that stack and the registers of a call: it must
; not come between the arguments of a system call and the call itself.
;
; p8c defines before the include:
;       p8_overlay_window       where an overlay runs
;       p8_overlay_size         the size of that window
;       p8_overlay_sizes        a table: the size of each overlay's code (words, overlay 1 first)

p8_overlay      .proc

RIA_XSTACK      = $ffec
RIA_OP          = $ffef
RIA_SPIN        = $fff1
RIA_A           = $fff4
RIA_X           = $fff6
OP_OPEN         = $14
OP_CLOSE        = $15
OP_READ_XSTACK  = $16
OP_EXIT         = $ff

; from a thunk:  jsr p8_overlay.call / .byte overlay / .word subroutine
; A, X, Y and the flags go to the subroutine and come back from it as they are.
call
        php
        sta  save_a
        stx  save_x
        sty  save_y
        pla
        sta  save_p
        pla                     ; the thunk's three bytes are behind its jsr
        sta  thunk+1
        pla
        sta  thunk+2
        ldy  #3
-
thunk   lda  $ffff,y
        sta  wanted-1,y
        dey
        bne  -
        lda  wanted+1
        sta  target+1
        lda  wanted+2
        sta  target+2
        lda  active             ; the overlay whose code is waiting for this call comes
        pha                     ; back afterwards (0: the main program's, and nothing does)
        lda  wanted
        sta  active
        jsr  bring
        lda  save_p
        pha
        lda  save_a
        ldx  save_x
        ldy  save_y
        plp
target  jsr  $ffff
        php
        sta  save_a
        stx  save_x
        sty  save_y
        pla
        sta  save_p
        pla
        sta  active
        jsr  bring
        lda  save_p
        pha
        lda  save_a
        ldx  save_x
        ldy  save_y
        plp
        rts                     ; to where the thunk was called from

; from the thunk of an ordinary subroutine, which looks itself whether the overlay is
; there: overlay A into the window, X and Y as they are
bring_keeping
        stx  save_x
        sty  save_y
        jsr  bring
        ldx  save_x
        ldy  save_y
        rts

; For a program built with -ovsmall: the thunk of an ordinary subroutine is three
; instructions (jsr p8_overlay_enter_N, jsr the subroutine, jmp leave), and what the
; larger thunk does itself is here, once.  enter: A is the overlay, the caller's A is in
; save_a; the overlay that was active goes onto the stack under the thunk's return
; address.  X and Y are kept.  (The assembler leaves both out of a program that does
; not use them.)
enter   .proc
        sta  wanted
        pla
        sta  wanted+1
        pla
        sta  wanted+2
        lda  active
        pha
        lda  wanted+2
        pha
        lda  wanted+1
        pha
        lda  wanted
        sta  active
        cmp  current
        beq  +
        jsr  bring_keeping
+       lda  save_a
        rts
        .pend

; the subroutine has returned: the overlay that was active before comes back
leave   .proc
        sta  save_a
        pla
        sta  active
        beq  +
        cmp  current
        beq  +
        jsr  bring_keeping
+       lda  save_a
        rts
        .pend

; overlay A into the window, unless it is there (0: whatever is there may stay)
bring
        cmp  #0
        beq  +
        cmp  current
        beq  +
        sta  current
        jmp  fetch
+       rts

; the overlay "current" from its file in the ROM into the window
fetch
        ; its size: only that much is read
        lda  current
        sec
        sbc  #1
        asl  a
        tay
        lda  p8_overlay_sizes,y
        sta  left
        lda  p8_overlay_sizes+1,y
        sta  left+1
        ora  left
        bne  +
        rts                     ; (an overlay with nothing in it)
+       ; its name: "ROM:p8ov" and the number in two hex digits, pushed from its last
        ; character to its first
        lda  current
        and  #15
        tax
        lda  digits,x
        sta  RIA_XSTACK
        lda  current
        lsr  a
        lsr  a
        lsr  a
        lsr  a
        tax
        lda  digits,x
        sta  RIA_XSTACK
        ldx  #name_end-name
-       lda  name-1,x
        sta  RIA_XSTACK
        dex
        bne  -
        lda  #1                 ; (for reading)
        sta  RIA_A
        lda  #OP_OPEN
        sta  RIA_OP
        jsr  RIA_SPIN
        bmi  no_file
        sta  file
        lda  #<p8_overlay_window
        sta  store+1
        sta  store2+1
        lda  #>p8_overlay_window
        sta  store+2
        sta  store2+2
        ; pieces of up to 512 bytes
again   lda  left
        ora  left+1
        beq  done
        lda  left+1
        cmp  #2
        bcc  +
        lda  #2                 ; 512
        sta  RIA_XSTACK
        stz  RIA_XSTACK
        bra  ++
+       sta  RIA_XSTACK         ; what is left
        lda  left
        sta  RIA_XSTACK
+       lda  file
        sta  RIA_A
        lda  #OP_READ_XSTACK
        sta  RIA_OP
        jsr  RIA_SPIN           ; A and X: how many bytes came
        bmi  no_file
        sta  count
        stx  count+1
        ora  count+1
        beq  no_file            ; (the file is shorter than the overlay)
        sec
        lda  left
        sbc  count
        sta  left
        lda  left+1
        sbc  count+1
        sta  left+1
        ; the bytes, off the stack: what is short of a page first, then whole pages
        ldy  #0
        ldx  count
        beq  pages
-       lda  RIA_XSTACK
store   sta  $ffff,y
        iny
        dex
        bne  -
        tya                     ; (the place moves on by what was stored)
        clc
        adc  store+1
        sta  store+1
        sta  store2+1
        bcc  +
        inc  store+2
+       lda  store+2
        sta  store2+2
        ldy  #0
pages   lda  count+1
        beq  again
-       lda  RIA_XSTACK
store2  sta  $ffff,y
        iny
        bne  -
        inc  store+2
        inc  store2+2
        dec  count+1
        bne  -
        beq  again
done    lda  file
        sta  RIA_A
        lda  #OP_CLOSE
        sta  RIA_OP
        jmp  RIA_SPIN

; the overlay is not in the ROM file (a program that was not built whole): say so on
; the console and end the program
no_file
        ldx  #0
-       lda  message,x
        beq  +
-       bit  $ffe0
        bpl  -
        sta  $ffe1
        inx
        bne  --
+       lda  #1
        sta  RIA_A
        stz  RIA_X
        lda  #OP_EXIT
        sta  RIA_OP
-       bra  -

name            .text  "ROM:p8ov"
name_end
digits          .text  "0123456789ABCDEF"
message         .text  "?cannot load the program's overlays", 13, 10, 0
wanted          .byte  0, 0, 0
current         .byte  0        ; the overlay in the window (0: none yet)
active          .byte  0        ; the overlay whose code is running or waiting on the stack,
                                ; 0 while that is the main program's
left            .word  0
count           .word  0
file            .byte  0
save_a          .byte  0
save_x          .byte  0
save_y          .byte  0
save_p          .byte  0
        .pend
