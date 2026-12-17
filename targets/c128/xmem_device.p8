; The extended memory of xmem on the C128 (block xdev): the REU when there is one, and
; otherwise the machine's own second 64 KB, RAM bank 1.  See shared_xmem.p8 for what uses
; it, and shared_xmem_device_reu.p8 for the REU (this module does the same with it).
;
; Bank 1 is $0400-$fbff there, 62 KB: an address of xmem counts from $0400.  The MMU
; shows the processor one bank or the other (but for the lowest kilobyte, which both
; share), so a copy runs from that shared memory, at $0200 (BASIC's input buffer, not in
; use while a program runs), and changes banks for every byte with the MMU's two preset
; configurations: about 24 cycles a byte, 25 ms a kilobyte, with interrupts off.  (After
; the bank 1 routines of the p8vi editor.)

%import reu
%import textio

xdev {
    %option ignore_unused

    const bool ALWAYS = true            ; every C128 has bank 1
    const bool MAPPED = false
    const bool OVERLAYS = true          ; overlays can be kept in it
    const ubyte SLOTS = 126             ; the catalog is $1000 bytes: its head and 126 entries

    const uword BANK1_START = $0400
    const uword BANK1_PAGES = $f8       ; up to $fbff
    const uword COPY_AT = $0200
    const ubyte COPY_SIZE = 120

    bool use_reu
    ubyte[32] fill_buffer

    sub detect() -> bool {
        use_reu = reu.detect() != 0
        return true
    }

    sub pages() -> uword {
        if not use_reu
            return BANK1_PAGES
        if reu.banks >= 256
            return $ffff
        return reu.banks << 8
    }

    sub size_kb() -> uword {
        if use_reu
            return reu.size_kb()
        return 62
    }

    sub first() -> uword {
        return 0
    }

    sub alternative() -> uword {
        if use_reu and reu.banks > 8
            return $0800
        return 0
    }

    sub prefers_alternative() -> bool {
        return use_reu and reu.banks >= 32
    }

    sub forced() -> uword {
        if use_reu and overlay_count() != 0
            return mkword(overlay_base(), 0)
        return $ffff
    }

    sub reserved() -> uword {
        if not use_reu
            return 16
        return (overlay_count() as uword + 1) * 16
    }

    sub stash(uword address, long at, uword count) {
        if use_reu
            reu.stash(address, at, count)
        else
            bank1(address, BANK1_START + lsw(at), count, true)
    }

    sub fetch(uword address, long at, uword count) {
        if use_reu
            reu.fetch(address, at, count)
        else
            bank1(BANK1_START + lsw(at), address, count, false)
    }

    ; for xmem's catalog, which is in assembly: a copy with its three values in variables
    uword @shared io_main
    long @shared io_at
    uword @shared io_count

    sub io_fetch() {
        fetch(io_main, io_at, io_count)
    }

    sub io_stash() {
        stash(io_main, io_at, io_count)
    }

    sub stash_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
        if use_reu {
            reu.stash_rect(address, width, height, stride, at)
            return
        }
        repeat height {
            stash(address, at, width)
            address += stride
            at += width
        }
    }

    sub fetch_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
        if use_reu {
            reu.fetch_rect(address, width, height, stride, at)
            return
        }
        repeat height {
            fetch(address, at, width)
            address += stride
            at += width
        }
    }

    sub fill(long at, long count, ubyte value) {
        if use_reu {
            reu.fill(at, count, value)
            return
        }
        ubyte i
        for i in 0 to 31
            fill_buffer[i] = value
        while count > 0 {
            uword piece = 32
            if count < 32
                piece = lsw(count)
            stash(&fill_buffer, at, piece)
            at += piece
            count -= piece
        }
    }

    sub map(long at) -> uword {
        return 0
    }

    sub map_room(long at) -> uword {
        return 0
    }

    sub say_full() {
        if use_reu
            txt.print("the reu is full of kept data")
        else
            txt.print("bank 1 is full of kept data")
    }

    sub say_needs(uword need) {
        if not use_reu and need <= BANK1_PAGES {
            say_full()
            return
        }
        uword kb = 128
        repeat 8 {
            uword room = $ffff
            if kb < 16384
                room = kb * 4
            if kb >= 2048
                room -= $0800
            if room >= need {
                txt.print("needs an reu of at least ")
                txt.print_uw(kb)
                txt.print(" kb")
                return
            }
            kb <<= 1
        }
        txt.print("needs more memory than an reu has")
    }

    ; count bytes between bank 0 and bank 1: from bank 0 at `source` to bank 1 at `target`
    ; (to_bank1), or from bank 1 at `source` to bank 0 at `target`
    sub bank1(uword source, uword target, uword count, bool to_bank1) {
        if count == 0
            return
        ; the loops into the shared memory, unless they are there
        if @(COPY_AT) != @(&copy_code) or @(COPY_AT + COPY_SIZE - 1) != @(&copy_code + COPY_SIZE - 1) or @(COPY_AT + 9) != @(&copy_code + 9)
            sys.memcopy(&copy_code, COPY_AT, COPY_SIZE)
        %asm {{
            lda  p8v_source
            sta  P8ZP_SCRATCH_W1
            lda  p8v_source+1
            sta  P8ZP_SCRATCH_W1+1
            lda  p8v_target
            sta  P8ZP_SCRATCH_W2
            lda  p8v_target+1
            sta  P8ZP_SCRATCH_W2+1
            lda  p8v_count
            sta  P8ZP_SCRATCH_B1        ; the bytes after the whole pages
            ldx  p8v_count+1            ; whole pages
            lda  p8v_to_bank1
            beq  +
            jmp  $0200 + (p8b_xdev.p8s_copy_code.stash - p8b_xdev.p8s_copy_code)
+           jmp  $0200
        }}
    }

    ; The two loops: fetch at the start, stash after it.  They run at COPY_AT and have
    ; only relative branches inside.  In: P8ZP_SCRATCH_W1 the source, P8ZP_SCRATCH_W2 the
    ; target, X whole pages, then P8ZP_SCRATCH_B1 more bytes.  A write to $ff02 chooses
    ; the MMU's preset B (bank 1, all RAM), one to $ff01 preset A (bank 0, all RAM), as
    ; the KERNAL sets them up; the configuration that was there comes back at the end.
    asmsub copy_code() {
        %asm {{
            ; ---- bank 1 to bank 0
            php
            sei
            lda  $ff00
            pha
            ldy  #0
            cpx  #0
            beq  _frest
_fpage      sta  $ff02
            lda  (P8ZP_SCRATCH_W1),y
            sta  $ff01
            sta  (P8ZP_SCRATCH_W2),y
            iny
            bne  _fpage
            inc  P8ZP_SCRATCH_W1+1
            inc  P8ZP_SCRATCH_W2+1
            dex
            bne  _fpage
_frest      cpy  P8ZP_SCRATCH_B1
            beq  _fdone
            sta  $ff02
            lda  (P8ZP_SCRATCH_W1),y
            sta  $ff01
            sta  (P8ZP_SCRATCH_W2),y
            iny
            bne  _frest
_fdone      pla
            sta  $ff00
            plp
            rts
stash
            ; ---- bank 0 to bank 1
            php
            sei
            lda  $ff00
            pha
            ldy  #0
            cpx  #0
            beq  _srest
_spage      sta  $ff01
            lda  (P8ZP_SCRATCH_W1),y
            sta  $ff02
            sta  (P8ZP_SCRATCH_W2),y
            iny
            bne  _spage
            inc  P8ZP_SCRATCH_W1+1
            inc  P8ZP_SCRATCH_W2+1
            dex
            bne  _spage
_srest      cpy  P8ZP_SCRATCH_B1
            beq  _sdone
            sta  $ff01
            lda  (P8ZP_SCRATCH_W1),y
            sta  $ff02
            sta  (P8ZP_SCRATCH_W2),y
            iny
            bne  _srest
_sdone      pla
            sta  $ff00
            plp
            rts
_end
            .cerror _end - p8b_xdev.p8s_copy_code > 120, "copy_code is longer than COPY_SIZE"
            ; !notreached!
        }}
    }

    ; the highest number of an overlay of the program; 0: it has none
    asmsub overlay_count() -> ubyte @A {
        %asm {{
            lda  #p8_overlay_count
            rts
        }}
    }

    ; the bank where the overlays' code has the area start
    asmsub overlay_base() clobbers(X, Y) -> ubyte @A {
        %asm {{
        .if p8_overlay_count > 0
            jsr  p8_overlay.find_base
            lda  p8_overlay.base
        .else
            lda  #0
        .endif
            rts
        }}
    }
}
