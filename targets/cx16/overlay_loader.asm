; The loader of a program with overlays, for the Commander X16 (p8p8).
;
; p8c writes two files for such a program: this loader as name.prg, and name.non with
; the main program and every overlay.  The file is a list of records in 64tass's
; nonlinear format:
;       length (2 bytes), address (2 bytes), that many bytes;    a length of 0 ends it
; A record of one byte at address 0 chooses the RAM bank, so that the record after it
; puts an overlay into that bank's window at $a000.  The first record is two bytes for
; $07fe: the stamp, a sum of everything behind it, which the loader has too.  A file
; with another stamp is of another build and is not this program's.
;
; The loader has two parts.  The first stays where it was loaded and finds the file: it
; tries the names p8c gave it one after the other (the file in the current directory,
; in each directory of -ovpath, in the root), and when none is there, or none with the
; right stamp, asks for a name.  It leaves the file open, with its first record read.
; The second part is moved into the "golden RAM" at $0400, where nothing it loads can
; land on it; it reads the rest of the file, over the first part too, and jumps to the
; program.
;
; The file is read from the device the loader itself was loaded from: the ROM's "current
; device", which LOAD has just set.  (Should it hold something that is no disk device,
; 8 is used.)
;
; (After X16 Golden Loader, https://github.com/gillham/GoldenLoader.)
;
; p8c assembles this file from a few lines that define
;       p8_entry        where the program begins
;       p8_stamp        the stamp
;       p8_ask          0: no name is asked for when the file is not found (-ovnofallback)
;       p8_files        a macro with the names to try: for each its length as a byte and
;                       its text, and a 0 after the last

SETLFS  = $ffba
SETNAM  = $ffbd
OPEN    = $ffc0
CLOSE   = $ffc3
CHKIN   = $ffc6
CLRCHN  = $ffcc
CHRIN   = $ffcf
CHROUT  = $ffd2
READST  = $ffb7
MACPTR  = $ff44
FA      = $0292         ; the ROM's current device (R47 and later)

left    = $22           ; what is left of the record
ptr     = $24           ; where its next byte goes
count   = $26           ; how many bytes the ROM read in one go

* = $0801
        .word  (+), 2026
        .null  $9e, format(" %d ", start)
+       .word  0
start
        lda  #<names
        sta  ptr
        lda  #>names
        sta  ptr+1
next    lda  (ptr)              ; the names p8c gave, one after the other
        beq  ask
        sta  count
        inc  ptr
        bne  +
        inc  ptr+1
+       jsr  try
        bcc  found
        clc
        lda  ptr
        adc  count
        sta  ptr
        bcc  next
        inc  ptr+1
        bra  next
ask     ldx  #0                 ; none of them: a name is asked for
-       lda  message_none,x
        beq  +
        jsr  CHROUT
        inx
        bne  -
+       lda  stale
        beq  +
        ldx  #0
-       lda  message_stale,x
        beq  +
        jsr  CHROUT
        inx
        bne  -
+
        .if p8_ask == 0
        rts                     ; (built with -ovnofallback: back to BASIC)
        .else
        stz  stale
        ldx  #0
-       lda  message_ask,x
        beq  +
        jsr  CHROUT
        inx
        bne  -
+       ldx  #0                 ; (a line from the screen, as INPUT reads one)
-       jsr  CHRIN
        cmp  #13
        beq  +
        cpx  #80
        bcs  -
        sta  typed,x
        inx
        bra  -
+       stx  count
        jsr  CHROUT
        lda  count
        bne  +
        rts                     ; an empty line: back to BASIC
+       lda  #<typed
        sta  ptr
        lda  #>typed
        sta  ptr+1
        jsr  try
        bcs  ask
        .endif
found   ldx  #0
-       lda  image,x
        sta  $0400,x
        lda  image+$100,x
        sta  $0500,x
        inx
        bne  -
        jmp  $0400

; The file with the name at ptr, count bytes long, is opened and its first record read.
; Carry clear: it is this program's, and it is open as the input.  Carry set: there is
; no such file, or it has another stamp (stale is set then), and nothing is open.
try
        lda  count
        ldx  ptr
        ldy  ptr+1
        jsr  SETNAM
        lda  #2
        ldx  FA                 ; the device the loader came from, when it is a disk
        cpx  #8                 ; device (8 to 30)
        bcc  +
        cpx  #31
        bcc  ++
+       ldx  #8
+       ldy  #2
        jsr  SETLFS
        jsr  OPEN
        bcs  nofile
        ldx  #2
        jsr  CHKIN
        bcs  nofile
        ldx  #0
-       jsr  CHRIN
        sta  first,x
        jsr  READST             ; (the file has more than its first record, so
        bne  nofile             ; anything but 0 here is no file of ours)
        inx
        cpx  #6
        bcc  -
        ldx  #5
-       lda  first,x
        cmp  wanted,x
        bne  other
        dex
        bpl  -
        clc
        rts
other   lda  #1
        sta  stale
nofile  jsr  CLRCHN
        lda  #2
        jsr  CLOSE
        sec
        rts

wanted  .word  2, $07fe, p8_stamp
first   .fill  6
stale   .byte  0
message_none    .null  "?cannot load the program's file", 13
message_stale   .null  "(one that was found is of another build)", 13
names   #p8_files
        .if p8_ask != 0
message_ask     .null  "its name (nothing: give up)? "
typed   .fill  81
        .endif

image   .logical $0400
record
        jsr  byte
        sta  left
        jsr  byte
        sta  left+1
        ora  left
        beq  done
        jsr  byte
        sta  ptr
        jsr  byte
        sta  ptr+1
        ; a few bytes (the bank's number above all) one by one, by this code: the ROM
        ; puts the bank back that was there when it was called
        lda  left+1
        bne  body
        lda  left
        cmp  #16
        bcc  slow
body
        lda  left+1             ; as much at a time as the ROM likes (512 bytes) while
        cmp  #2                 ; that much is left, then what is left
        bcc  +
        lda  #0
        bra  read
+       lda  left+1
        beq  +
        lda  #255
        bra  read
+       lda  left
read    ldx  ptr
        ldy  ptr+1
        clc
        jsr  MACPTR
        bcs  slow               ; (a device that cannot: one by one)
        stx  count
        sty  count+1
        txa
        ora  count+1
        bne  +
        jmp  failed             ; (the file ends inside a record)
+
        clc
        lda  ptr
        adc  count
        sta  ptr
        lda  ptr+1
        adc  count+1
        sta  ptr+1
        sec
        lda  left
        sbc  count
        sta  left
        lda  left+1
        sbc  count+1
        sta  left+1
        ora  left
        bne  body
        jmp  record
slow
        jsr  byte
        sta  (ptr)
        inc  ptr
        bne  +
        inc  ptr+1
+       lda  left
        bne  +
        dec  left+1
+       dec  left
        lda  left
        ora  left+1
        bne  slow
        jmp  record
done
        jsr  CLRCHN
        lda  #2
        jsr  CLOSE
        jmp  p8_entry
failed
        jsr  CLRCHN
        lda  #2
        jsr  CLOSE
        ldx  #0
-       lda  message,x
        beq  +
        jsr  CHROUT
        inx
        bne  -
+       rts
byte
        jsr  CHRIN
        pha
        jsr  READST
        and  #$82               ; (time out, or no such device)
        bne  +
        pla
        rts
+       pla
        pla
        pla
        bra  failed
message .null  "?cannot load the program's file", 13
        .cerror * > $0600, "the overlay loader is larger than two pages"
        .here
