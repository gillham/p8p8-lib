; The Picocomputer 6502's XRAM as the extended memory of xmem (block xdev).  See
; shared_xmem.p8 for what uses it.
;
; XRAM is 64 KB that the 6502 does not address: it is copied from and to through the
; RIA's portal 0.  All of it is xmem's, and what the machine's devices are given of it
; (a video mode's cells and config, the keyboard's bits, a sound chip's registers) is
; asked for here like anything else:
;
;       long cells = xmem.reserve("screen", 4800)
;       rp6502_vga.chars_config(lsw(config), 80, 30, lsw(cells), ...)
;
; An address is the one the compiler has for XRAM as far memory, $10000 to $1ffff: its
; low word is the address in XRAM that rp6502_xram and the devices take, and 0 is no
; address.  The catalog is small here, for the room: 512 bytes at XRAM $0000 (or
; where `start` says), with 13 names.  A program's overlays are files in its ROM and
; take nothing of this.
;
; XRAM is not cleared between programs (LOAD, or rp6502_process.exec), so a kept region
; is found by the next one; it is gone when the machine is switched off.  A program
; that does not use xmem writes where it likes: what is kept is safe among programs
; that ask.

%import syslib
%import textio

xdev {
    %option ignore_unused

    const bool ALWAYS = true            ; every Picocomputer has XRAM
    const bool MAPPED = false           ; copied, never seen in place
    const bool OVERLAYS = false         ; a program's overlays are not in this memory
    const ubyte SLOTS = 14              ; the catalog: two pieces of 256 bytes

    sub detect() -> bool {
        return true
    }

    ; in pieces of 256 bytes: XRAM is $0100 to $01ff
    sub pages() -> uword {
        return $0200
    }

    sub size_kb() -> uword {
        return 64
    }

    ; Where the area starts: all of XRAM, or from an address on when the program keeps
    ; the low part for what has a fixed place (the graphics module's bitmap is at
    ; $0000-$960d: xdev.start = $9700 before xmem.init() leaves it alone).  Programs
    ; that share kept regions start at the same place.
    uword start = $0000                 ; an address in XRAM, a multiple of 256

    sub first() -> uword {
        return mkword(1, msb(start))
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

    ; what the catalog takes
    sub reserved() -> uword {
        return 2
    }

    ; The copies: io_count bytes between io_main in main memory and io_at.  Portal 0,
    ; which is left with a step of 1 (as rp6502_xram leaves it).
    uword @shared io_main
    long @shared io_at
    uword @shared io_count

    asmsub io_fetch() clobbers(A, X, Y) {
        %asm {{
            jsr  p8s_io_stash._portal
            ldx  p8v_io_count+1
            beq  _rest
-           lda  rp6502.ria_rw0
            sta  (P8ZP_SCRATCH_W1),y
            iny
            bne  -
            inc  P8ZP_SCRATCH_W1+1
            dex
            bne  -
_rest       ldx  p8v_io_count
            beq  +
-           lda  rp6502.ria_rw0
            sta  (P8ZP_SCRATCH_W1),y
            iny
            dex
            bne  -
+           rts
        }}
    }

    asmsub io_stash() clobbers(A, X, Y) {
        %asm {{
            jsr  _portal
            ldx  p8v_io_count+1
            beq  _rest
-           lda  (P8ZP_SCRATCH_W1),y
            sta  rp6502.ria_rw0
            iny
            bne  -
            inc  P8ZP_SCRATCH_W1+1
            dex
            bne  -
_rest       ldx  p8v_io_count
            beq  +
-           lda  (P8ZP_SCRATCH_W1),y
            sta  rp6502.ria_rw0
            iny
            dex
            bne  -
+           rts
            ; the portal at io_at, the main address in the scratch word, Y 0
_portal     lda  #1
            sta  rp6502.ria_step0
            lda  p8v_io_at
            sta  rp6502.ria_addr0
            lda  p8v_io_at+1
            sta  rp6502.ria_addr0+1
            lda  p8v_io_main
            sta  P8ZP_SCRATCH_W1
            lda  p8v_io_main+1
            sta  P8ZP_SCRATCH_W1+1
            ldy  #0
            rts
        }}
    }

    sub stash(uword address, long at, uword count) {
        io_main = address
        io_at = at
        io_count = count
        io_stash()
    }

    sub fetch(uword address, long at, uword count) {
        io_main = address
        io_at = at
        io_count = count
        io_fetch()
    }

    ; a rectangle of rows that are stride apart in main memory, row after row in XRAM
    sub stash_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
        io_main = address
        io_at = at
        repeat height {
            io_count = width
            io_stash()
            io_at += width
            io_main += stride
        }
    }

    sub fetch_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
        io_main = address
        io_at = at
        repeat height {
            io_count = width
            io_fetch()
            io_at += width
            io_main += stride
        }
    }

    sub fill(long at, long count, ubyte value) {
        rp6502.ria_step0 = 1
        rp6502.ria_addr0 = lsw(at)
        uword left = lsw(count)
        if msw(count) != 0
            left = 0                    ; (all 64 KB: the count of 16 bits goes around)
        do {
            rp6502.ria_rw0 = value
            left--
        } until left == 0
    }

    ; (XRAM is not in the 6502's addresses)
    sub map(long at) -> uword {
        return 0
    }

    sub map_room(long at) -> uword {
        return 0
    }

    sub say_full() {
        txt.print("xram is full of kept data")
    }

    sub say_needs(uword need) {
        txt.print("needs ")
        txt.print_uw(need / 4 + 1)
        txt.print(" kb of xram, which has 64")
    }
}
