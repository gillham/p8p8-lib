; Overlays in a RAM Expansion Unit (p8p8), for the C64 and the C128.
;
; p8c includes this file in a program with overlays (%overlay n).  An overlay's code is
; kept in the REU and runs in a window of main memory, one overlay at a time: a call
; into an overlay goes through "call" below, which fetches the overlay into the window
; when another one is there, calls the subroutine, and afterwards fetches the overlay
; of its caller back.  Overlays are code only, so nothing is ever written back.
;
; The first call reads the program's file of overlays (name.non, beside the program on
; the disk it was loaded from) and puts each one into the REU.  The file is a list of
; records: length (2 bytes), address (2 bytes), that many bytes; a length of 0 ends it.
; A record of one byte at p8_overlay_select says which overlay the next record is.
;
; Where they are in the REU: the area that p8p8's programs use starts at `base`, which
; is address 0 or $080000 (the first 512 KB are then left to programs that know no more
; than that).  Its first $1000 bytes are a catalog of who has what (the library's xmem
; module keeps it; docs/XMEM-DESIGN.md), and overlay n is at base + n * $1000.  With
; p8_overlay_auto the base is found when the program runs: where a catalog is, else
; $080000 on an REU of 2 MB or more and 0 on a smaller one.  Otherwise it is
; p8_overlay_store.  A catalog that has kept data of some program down to where the
; overlays would go stops the program: nothing of that is overwritten.
;
; The REU keeps its memory while the machine is on, so the overlays of an earlier run
; may be there still, or the REU was started with them in it: before the file is read,
; the overlays' places are added up and compared with p8_overlay_id, which p8c made of
; the same bytes.  When that is the number, the file is not read.
;
; Every transfer sets all of the REU's registers, with interrupts off, so that it
; does not matter what else uses the REU.
;
; p8c defines before the include:
;       p8_overlay_window       where an overlay runs
;       p8_overlay_size         the size of that window
;       p8_overlay_sizes        a table: the size of each overlay's code (words, overlay 1 first)
;       p8_overlay_select       the address of the records that name an overlay
;       p8_overlay_file         a macro with the file's name as .text
;       p8_overlay_root         0: the file is looked for in the current directory only
;                               (p8c -ovnofallback)
;       p8_overlay_count        the highest overlay's number
;       p8_overlay_auto         1: the base is found; 0: it is p8_overlay_store
;       p8_overlay_store        the base then (0 or $080000)
; and the assembler's command line:
;       p8_overlay_id           the number made of the overlays' bytes

p8_overlay      .proc

REU_COMMAND     = $df01
REU_C64BASE     = $df02
REU_REUBASE     = $df04
REU_LENGTH      = $df07
REU_IRQMASK     = $df09
REU_CONTROL     = $df0a
SETLFS  = $ffba
SETNAM  = $ffbd
OPEN    = $ffc0
CLOSE   = $ffc3
CHKIN   = $ffc6
CLRCHN  = $ffcc
GETIN   = $ffe4
SCNKEY  = $ff9f
CHRIN   = $ffcf
CHROUT  = $ffd2
READST  = $ffb7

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
        bit  loaded
        bmi  fetch
        jsr  load
fetch   lda  current
        ldx  #$91               ; from the REU into main memory, now
        jmp  transfer
+       rts

; overlay A between the REU and the window; X is the REU's command
transfer
        php
        sei
        pha
        sec
        sbc  #1
        asl  a                  ; its size: only that much is moved
        tay
        lda  p8_overlay_sizes,y
        sta  REU_LENGTH
        lda  p8_overlay_sizes+1,y
        sta  REU_LENGTH+1
        ora  REU_LENGTH
        bne  +
        pla                     ; (an overlay with nothing in it)
        plp
        rts
+       pla
        pha
        asl  a
        asl  a
        asl  a
        asl  a
        sta  REU_REUBASE+1
        pla
        lsr  a
        lsr  a
        lsr  a
        lsr  a
        clc
        adc  base
        sta  REU_REUBASE+2
        lda  #0
        sta  REU_REUBASE
        sta  REU_IRQMASK
        sta  REU_CONTROL
        lda  #<p8_overlay_window
        sta  REU_C64BASE
        lda  #>p8_overlay_window
        sta  REU_C64BASE+1
        stx  REU_COMMAND
        plp
        rts

; Where the area starts: sets base (a bank, 0 or 8), once.  (The library calls this
; too, so that it and the overlays agree.)
find_base
        bit  based
        bmi  _done
        lda  #$80
        sta  based
    .if p8_overlay_auto != 0
        lda  #8
        jsr  own
        bne  _done              ; 512 KB or less: 0
        lda  #8
        jsr  signed
        beq  _eight             ; a catalog there
        lda  #0
        jsr  signed
        beq  _done              ; a catalog at 0
        lda  #16
        jsr  own
        bne  _done              ; less than 2 MB
_eight  lda  #8
        sta  base
    .else
        lda  #`p8_overlay_store
        sta  base
    .endif
_done   rts

    .if p8_overlay_auto != 0
; is bank A of the REU there, and not bank 0 showing again?  (Z set: yes.)  The REU's
; memory is left as it was.
own
        sta  small_bank
        lda  #$f8               ; one byte near the bank's end
        sta  small_at
        lda  #$ff
        sta  small_at+1
        lda  #0                 ; what bank 0 has there
        ldy  #0
        ldx  #$91
        jsr  small_0
        ldy  #1                 ; what this bank has
        ldx  #$91
        jsr  small
        lda  probe
        eor  #$ff
        sta  probe+2            ; (never what bank 0 has)
        ldy  #2
        ldx  #$90
        jsr  small
        ldy  #3                 ; did it stay?
        ldx  #$91
        jsr  small
        ldy  #4                 ; and is bank 0 as it was?
        ldx  #$91
        jsr  small_0
        ldy  #1                 ; the bank's byte back
        ldx  #$90
        jsr  small
        lda  probe+3
        cmp  probe+2
        bne  +
        lda  probe+4
        cmp  probe
+       rts
    .endif

; is there a catalog in bank A?  (Z set: yes.)
signed
        sta  small_bank
        lda  #$10
        sta  small_at
        lda  #0
        sta  small_at+1
        ldy  #4
-       sty  small_y
        ldx  #$91
        jsr  small
        ldy  small_y
        lda  probe,y
        cmp  signature,y
        bne  +
        inc  small_at
        dey
        bpl  -
        iny                     ; (Z set)
+       rts
; ("P8XM" in ASCII and version 1, from the end: the bytes are read into probe+4 down)
signature       .byte  1, $4d, $58, $38, $50

; one byte between probe+Y and small_bank:small_at (small_0: bank 0); X is the command
small_0
        lda  #0
        beq  +
small   lda  small_bank
+       php
        sei
        sta  REU_REUBASE+2
        lda  small_at
        sta  REU_REUBASE
        lda  small_at+1
        sta  REU_REUBASE+1
        tya
        clc
        adc  #<probe
        sta  REU_C64BASE
        lda  #>probe
        adc  #0
        sta  REU_C64BASE+1
        lda  #1
        sta  REU_LENGTH
        lda  #0
        sta  REU_LENGTH+1
        sta  REU_IRQMASK
        sta  REU_CONTROL
        stx  REU_COMMAND
        plp
        rts

; the program's file of overlays into the REU, once
load
        lda  #$80
        sta  loaded
        sta  state              ; (no file has been read yet)
        lda  #$55               ; is there an REU?  (its registers keep what is written)
        sta  REU_C64BASE
        cmp  REU_C64BASE
        bne  no_reu
        lda  #$aa
        sta  REU_C64BASE
        cmp  REU_C64BASE
        bne  no_reu
        jsr  find_base
        ; a catalog whose kept data reach down into the overlays' place?
        lda  base
        jsr  signed
        bne  +
        lda  #$18               ; its floor: three bytes, read into probe+0, +1, +2
        sta  small_at
        ldy  #0
-       sty  small_y
        ldx  #$91
        jsr  small
        inc  small_at
        ldy  small_y
        iny
        cpy  #3
        bne  -
        ; the overlays end at base + (count + 1) * $1000
        sec
        lda  probe+2
        sbc  base
        bcc  no_room            ; (below the base: not a floor of this area)
        sta  probe+2
        lda  probe+1
        cmp  #<((p8_overlay_count + 1) << 4)
        lda  probe+2
        sbc  #>((p8_overlay_count + 1) << 4)
        bcc  no_room
+
        ; are the overlays there already?  (And after a file has been read: was it this
        ; program's?  The sum of what is in the REU says.)
verify  lda  #0
        sta  sum
        sta  sum+1
        lda  #p8_overlay_count
        sta  loading
-       lda  loading
        asl  a
        tay
        lda  p8_overlay_sizes-2,y
        sta  left
        lda  p8_overlay_sizes-1,y
        sta  left+1
        ora  left
        beq  _next              ; (an overlay with nothing in it)
        lda  loading
        jsr  add
        lda  loading
        ldx  #$91
        jsr  transfer           ; into the window
        lda  #<p8_overlay_window
        sta  store+1
        lda  #>p8_overlay_window
        sta  store+2
_byte   lda  store+1
        sta  _from+1
        lda  store+2
        sta  _from+2
_from   lda  $ffff
        jsr  add
        inc  store+1
        bne  +
        inc  store+2
+       lda  left
        bne  +
        dec  left+1
+       dec  left
        lda  left
        ora  left+1
        bne  _byte
_next   dec  loading
        bne  -
        lda  sum
        cmp  #<p8_overlay_id
        bne  +
        lda  sum+1
        cmp  #>p8_overlay_id
        bne  +
        rts                     ; they are: nothing to read
+       bit  state
        bmi  +
        inc  state              ; a file was read, and it is of another build
        bne  next
+
        ; the file: in the drive's current directory, and when it is not there, in the
        ; root of the disk ("//:name", for a drive that has directories; a program built
        ; with -ovnofallback is without that second place)
        lda  #fname_end-fname
        ldx  #<fname
        ldy  #>fname
open    jsr  SETNAM
        lda  #2
        ldx  $ba                ; the device the program came from
        bne  +
        ldx  #8
+       ldy  #2
        jsr  SETLFS
        jsr  OPEN
        bcs  no_file
        ldx  #2
        jsr  CHKIN
        bcs  no_file
record
        jsr  byte
        sta  left
        jsr  byte
        sta  left+1
        ora  left
        beq  loaded_all
        jsr  byte
        sta  store+1
        jsr  byte
        sta  store+2
        cmp  #>p8_overlay_select
        bne  body
        lda  store+1
        cmp  #<p8_overlay_select
        bne  body
        jsr  byte               ; which overlay comes next
        sta  loading
        cmp  #p8_overlay_count+1
        bcc  record
bad     jmp  loaded_all         ; (no file of overlays, or not this program's: what is in
                                ; the REU now does not add up, and that is said)
body
        ; an overlay's bytes: they go to the window, and are as many as this program's
        ; overlay of that number has.  Anything else is not written anywhere.
        lda  store+1
        cmp  #<p8_overlay_window
        bne  bad
        lda  store+2
        cmp  #>p8_overlay_window
        bne  bad
        lda  loading
        beq  bad
        asl  a
        tay
        lda  left
        cmp  p8_overlay_sizes-2,y
        bne  bad
        lda  left+1
        cmp  p8_overlay_sizes-1,y
        bne  bad
-       jsr  byte
store   sta  $ffff
        inc  store+1
        bne  +
        inc  store+2
+       lda  left
        bne  +
        dec  left+1
+       dec  left
        lda  left
        ora  left+1
        bne  -
        lda  loading
        ldx  #$90               ; from main memory into the REU, now
        jsr  transfer
        jmp  record
loaded_all
        jsr  CLRCHN
        lda  #2
        jsr  CLOSE
        lda  #0
        sta  state
        jmp  verify

; a byte into the sum: the sum is turned left by a bit, and the byte put into its low
; byte (as p8c does it: overlay_step in the compiler's main.p8)
add
        asl  sum
        rol  sum+1
        bcc  +
        inc  sum
+       eor  sum
        sta  sum
        rts

byte
        jsr  READST
        and  #$c3               ; (time out, no such device, or the file has ended)
        bne  +
        jmp  CHRIN
+       pla                     ; (where byte was called from)
        pla
no_file
        jsr  CLRCHN
        lda  #2
        jsr  CLOSE
next
        .if p8_overlay_root != 0
        lda  $b7                ; the name's length: was that the one in the root?
        cmp  #fname_end-root
        beq  +
        lda  #fname_end-root
        ldx  #<root
        ldy  #>root
        bne  open
+
        .endif
        ldx  #message_mismatch-message_reu
        lsr  state              ; (bit 0: a file was there that was not this program's)
        bcs  show
        ldx  #message_file-message_reu
        .byte  $2c              ; (skips the next instruction)
no_room
        ldx  #message_room-message_reu
        .byte  $2c
no_reu
        ldx  #0
show    lda  message_reu,x
        beq  +
        jsr  CHROUT
        inx
        bne  show
+       sta  loaded             ; (A is 0.  The program is still in memory and may be RUN
        sta  current            ; again: nothing is loaded, nothing is in the window, and
        sta  active             ; no overlay's code is running)
        .if p8_overlay_reset != 0
        ; A program that uses BASIC's zero page cannot go back to BASIC: it ends with a
        ; reset, whose address its start put on the stack.  The message would be gone
        ; with the screen, so a key is waited for first (the keyboard is scanned here:
        ; the program may have the interrupt that does it turned off).
        ldx  #0
-       lda  message_key,x
        beq  +
        jsr  CHROUT
        inx
        bne  -
+
-       jsr  GETIN              ; (what was typed before)
        bne  -
wait_key
        jsr  SCNKEY
        jsr  GETIN
        beq  wait_key
        ldx  prog8_lib.orig_stackpointer
        dex                     ; (the reset's address stays on the stack: the program's
        dex                     ; end returns there)
        .else
        ldx  prog8_lib.orig_stackpointer        ; the program ends here
        .endif
        txs
        jmp  p8_sys_startup.cleanup_at_exit

        .if p8_overlay_reset != 0
message_key     .null  "press a key", 13
        .endif

message_reu     .null  13, "?overlays need a ram expansion unit", 13
message_mismatch .text  13, "?mismatch"   ; (and the next one after it)
message_file    .null  13, "?cannot load the program's overlays", 13
message_room    .null  13, "?reu full: kept data where overlays go", 13
        .if p8_overlay_root != 0
root            .text  "//:"
        .endif
fname           #p8_overlay_file
fname_end

; (in the program's memory: a thunk's three bytes, and what the call keeps)
wanted          .byte  0, 0, 0
current         .byte  0        ; the overlay in the window (0: none yet)
active          .byte  0        ; the overlay whose code is running or waiting on the stack,
                                ; innermost (0: none, only the main program's code is)
loaded          .byte  0        ; $80 when the file has been read
base            .byte  0        ; the bank where the area starts (find_base)
based           .byte  0        ; $80 when that has been found
probe           .byte  0, 0, 0, 0, 0
small_bank      .byte  0
small_at        .word  0
small_y         .byte  0
loading         .byte  0
state           .byte  0        ; $80: no file read yet; 1: one that was of another build
left            .word  0
sum             .word  0
save_a          .byte  0
save_x          .byte  0
save_y          .byte  0
save_p          .byte  0
        .pend
