; The MEGA65's attic RAM as the extended memory of xmem (block xdev).  See shared_xmem.p8
; for what uses it.
;
; The attic RAM is at $8000000, beyond what the processor maps by itself, and is copied
; from and to by the DMA controller.  A program's overlays are its first 128 KB
; (the target file's overlay_store), so address 0 of xmem is $8020000, in every program:
; what one program keeps there another finds.  Not every board has attic RAM (the Nexys
; boards have none): then there is no extended memory.

%import textio

; (All of the copying is one routine in assembly, run(): this module is in every program
; that has extended memory, and the main memory it takes is what such a program is short of.)

xdev {
    %option ignore_unused

    const bool ALWAYS = false           ; not on every board
    const bool MAPPED = false           ; copied, never seen in place
    const bool OVERLAYS = true          ; overlays can be kept in it
    const ubyte SLOTS = 126             ; the catalog is $1000 bytes: its head and 126 entries

    const ubyte OVERLAY_BANKS = 2       ; (of 64 KB: address 0 of xmem is $8020000)

    ubyte banks                         ; the area's size in 64 KB (0: there is none)

    ubyte[18] @shared job               ; (the controller reads its orders from memory)
    ubyte[3] @shared far                ; where in the attic RAM, counted from $8000000
    uword @shared count
    ubyte @shared command               ; 0: copy, 3: fill
    ubyte @shared back                  ; 0: to the attic RAM, 3: from it
    ubyte[3] @shared where              ; detect(): the place that is tried
    ubyte[3] @shared probe              ; what was there, the attic's first byte, the byte tried
    ubyte @shared apart

    ; Is there attic RAM, and how much?  A byte is written and read back at the start and
    ; then at the last byte of 8 MB, 4 MB ... down to 256 KB, and put back: where it stays
    ; and does not show at the start, the memory reaches that far.
    asmsub detect() clobbers(X, Y) -> bool @A {
        %asm {{
            lda  #0
            sta  p8v_banks
            sta  p8v_apart
            sta  p8v_where
            sta  p8v_where+1
            sta  p8v_where+2
            lda  $d629
            cmp  #$40
            bcc  +
            cmp  #$43
            bcc  _none              ; a Nexys board
+           jsr  _there
            beq  _none
            inc  p8v_apart
            lda  #$ff
            sta  p8v_where
            sta  p8v_where+1
            lda  #$7f
            sta  p8v_where+2
-           jsr  _there
            bne  _found
            lsr  p8v_where+2
            lda  p8v_where+2
            cmp  #$01
            bne  -
_none       lda  #0
            rts
_found      lda  p8v_where+2
            sec
            sbc  #p8c_OVERLAY_BANKS-1
            sta  p8v_banks
            lda  #1
            rts

            ; does a byte written at `where` stay (and, with `apart`, leave the attic's
            ; first byte alone)?  A and Z say so.
_there      lda  #3
            ldx  #0
            jsr  _at_where          ; what is there, to put it back
            lda  #3
            ldx  #1
            jsr  _at_first
            lda  p8v_probe+1
            eor  #$ff
            sta  p8v_probe+2
            lda  #0
            ldx  #2
            jsr  _at_where
            lda  p8v_probe+1
            sta  p8v_probe+2
            lda  #3
            ldx  #2
            jsr  _at_where
            lda  p8v_probe+2
            eor  #$ff
            cmp  p8v_probe+1
            bne  _no
            lda  p8v_apart
            beq  _yes
            lda  #3
            ldx  #2
            jsr  _at_first
            lda  p8v_probe+2
            cmp  p8v_probe+1
            bne  _no                ; (the same memory showing again)
_yes        lda  #1
            .byte  $2c
_no         lda  #0
            pha
            lda  #0
            tax
            jsr  _at_where
            pla
            rts

            ; one byte between probe[X] and `where` or the attic's first byte; A: which way
_at_where   sta  p8v_back
            ldy  #2
-           lda  p8v_where,y
            sta  p8v_far,y
            dey
            bpl  -
            bmi  _one
_at_first   sta  p8v_back
            lda  #0
            sta  p8v_far
            sta  p8v_far+1
            sta  p8v_far+2
_one        txa
            clc
            adc  #<p8v_probe
            sta  p8v_io_main
            lda  #>p8v_probe
            adc  #0
            sta  p8v_io_main+1
            lda  #1
            sta  p8v_count
            lda  #0
            sta  p8v_count+1
            sta  p8v_command
            jmp  p8s_run.pieces
        }}
    }

    sub pages() -> uword {
        return mkword(banks, 0)
    }

    sub size_kb() -> uword {
        return (banks as uword) * 64
    }

    sub first() -> uword {
        return 0
    }

    sub alternative() -> uword {
        return 0
    }

    sub prefers_alternative() -> bool {
        return false
    }

    sub forced() -> uword {
        return $ffff
    }

    ; the catalog (the overlays are before address 0), in pieces of 256 bytes
    sub reserved() -> uword {
        return 16
    }

    sub stash(uword address, long at, uword amount) {
        io_main = address
        io_at = at
        io_count = amount
        io_stash()
    }

    sub fetch(uword address, long at, uword amount) {
        io_main = address
        io_at = at
        io_count = amount
        io_fetch()
    }

    ; for xmem's catalog, which is in assembly: a copy with its three values in variables
    uword @shared io_main
    long @shared io_at
    uword @shared io_count

    asmsub io_fetch() clobbers(A, X, Y) {
        %asm {{
            lda  #0
            sta  p8v_command
            lda  #3
            jmp  p8s_run
        }}
    }

    asmsub io_stash() clobbers(A, X, Y) {
        %asm {{
            lda  #0
            sta  p8v_command
            jmp  p8s_run
        }}
    }

    ; The order in io_main, io_at, io_count and command, given to the DMA controller in
    ; pieces that each stay inside 64 KB of the attic RAM (the controller counts in 16
    ; bits).  A: 0 to the attic RAM, 3 from it.
    asmsub run(ubyte direction @A) clobbers(A, X, Y) {
        %asm {{
            sta  p8v_back
            lda  p8v_io_at
            sta  p8v_far
            lda  p8v_io_at+1
            sta  p8v_far+1
            lda  p8v_io_at+2
            clc
            adc  #p8c_OVERLAY_BANKS
            sta  p8v_far+2
            lda  p8v_io_count
            sta  p8v_count
            lda  p8v_io_count+1
            sta  p8v_count+1
pieces      lda  p8v_count
            ora  p8v_count+1
            bne  +
            rts
+           lda  p8v_count          ; this piece: all of it, or what is left of the 64 KB
            sta  p8v_job+7
            lda  p8v_count+1
            sta  p8v_job+8
            sec
            lda  #0
            sbc  p8v_far
            tax
            lda  #0
            sbc  p8v_far+1
            tay
            bne  +
            cpx  #0
            beq  _go                ; (at the start of 64 KB: any count fits)
+           cpx  p8v_count
            tya
            sbc  p8v_count+1
            bcs  _go
            stx  p8v_job+7
            sty  p8v_job+8
_go         lda  #$0b               ; the F018B form, with the megabytes of both ends:
            sta  p8v_job
            ldx  p8v_back
            beq  +
            lda  #$81               ; main memory's megabyte (0) is the target's
            ldy  #$80
            bne  ++
+           lda  #$80               ; ... or the source's
            ldy  #$81
+           sta  p8v_job+1
            sty  p8v_job+3
            lda  #0
            sta  p8v_job+2
            sta  p8v_job+5
            sta  p8v_job+15
            sta  p8v_job+16
            sta  p8v_job+17
            lda  p8v_command
            sta  p8v_job+6
            lda  p8v_far+2
            lsr  a
            lsr  a
            lsr  a
            lsr  a
            ora  #$80
            sta  p8v_job+4
            lda  p8v_io_main        ; main memory's end: the source, or (X is 3) the target
            sta  p8v_job+9,x
            lda  p8v_io_main+1
            sta  p8v_job+10,x
            lda  #0
            sta  p8v_job+11,x
            txa
            eor  #3
            tay
            lda  p8v_far
            sta  p8v_job+9,y
            lda  p8v_far+1
            sta  p8v_job+10,y
            lda  p8v_far+2
            and  #$0f
            sta  p8v_job+11,y
            lda  #0
            sta  $d702
            sta  $d704
            lda  #>p8v_job
            sta  $d701
            lda  #<p8v_job
            sta  $d705              ; (this one starts it; the CPU waits until it is done)
            clc
            lda  p8v_far
            adc  p8v_job+7
            sta  p8v_far
            lda  p8v_far+1
            adc  p8v_job+8
            sta  p8v_far+1
            bcc  +
            inc  p8v_far+2
+           sec
            lda  p8v_count
            sbc  p8v_job+7
            sta  p8v_count
            lda  p8v_count+1
            sbc  p8v_job+8
            sta  p8v_count+1
            lda  p8v_command
            bne  +                  ; (a fill: the value stays what it is)
            clc
            lda  p8v_io_main
            adc  p8v_job+7
            sta  p8v_io_main
            lda  p8v_io_main+1
            adc  p8v_job+8
            sta  p8v_io_main+1
+           jmp  pieces
        }}
    }

    sub stash_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
        repeat height {
            stash(address, at, width)
            address += stride
            at += width
        }
    }

    sub fetch_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
        repeat height {
            fetch(address, at, width)
            address += stride
            at += width
        }
    }

    sub fill(long at, long amount, ubyte value) {
        while amount > 0 {
            uword piece = $8000
            if amount < $8000
                piece = lsw(amount)
            io_main = value
            io_at = at
            io_count = piece
            command = 3
            run(0)
            at += piece
            amount -= piece
        }
    }

    sub map(long at) -> uword {
        return 0
    }

    sub map_room(long at) -> uword {
        return 0
    }

    sub say_full() {
        txt.print("the attic ram is full of kept data")
    }

    sub say_needs(uword need) {
        txt.print("needs ")
        txt.print_uw(need / 4 + 1)
        txt.print(" kb of attic ram")
    }
}
