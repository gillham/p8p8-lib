; The RAM Expansion Unit as the extended memory of xmem (block xdev): for the C64 and the
; C128.  See shared_xmem.p8 for what uses it and shared_reu.p8 for the copies.

%import reu
%import textio

xdev {
    %option ignore_unused

    const bool ALWAYS = false           ; an REU is plugged in or it is not
    const bool MAPPED = false           ; it is copied from and to, never seen in place
    const bool OVERLAYS = true          ; overlays can be kept in it
    const ubyte SLOTS = 126             ; the catalog is $1000 bytes: its head and 126 entries

    sub detect() -> bool {
        return reu.detect() != 0
    }

    sub pages() -> uword {
        if reu.banks >= 256
            return $ffff                ; (16 MB less 256 bytes: the count has 16 bits)
        return reu.banks << 8
    }

    sub size_kb() -> uword {
        return reu.size_kb()
    }

    ; Where the area starts, in pieces of 256 bytes: at 0, or at $080000 on an REU that
    ; has more than 512 KB (the first 512 KB are then left to programs that know no more
    ; than that).  xmem takes the one where a catalog is; without a catalog the second
    ; from 2 MB on.
    sub first() -> uword {
        return 0
    }

    sub alternative() -> uword {
        if reu.banks > 8
            return $0800
        return 0
    }

    sub prefers_alternative() -> bool {
        return reu.banks >= 32
    }

    ; a program with overlays: where their own code has the area (overlay_reu.asm);
    ; $ffff: nothing says
    sub forced() -> uword {
        if overlay_count() != 0
            return mkword(overlay_base(), 0)
        return $ffff
    }

    ; the catalog and the program's overlays, $1000 bytes each: what lies before the
    ; scratch regions
    sub reserved() -> uword {
        return (overlay_count() as uword + 1) * 16
    }

    sub stash(uword address, long at, uword count) {
        reu.t_main = address
        reu.t_reu = at
        reu.t_count = count
        reu.t_control = 0
        reu.t_command = reu.STASH
        reu.transfer()
    }

    sub fetch(uword address, long at, uword count) {
        reu.t_main = address
        reu.t_reu = at
        reu.t_count = count
        reu.t_control = 0
        reu.t_command = reu.FETCH
        reu.transfer()
    }

    ; for xmem's catalog, which is in assembly: a copy with its three values in variables
    uword @shared io_main
    long @shared io_at
    uword @shared io_count

    asmsub io_fetch() clobbers(A, X, Y) {
        %asm {{
            lda  #p8b_reu.p8c_FETCH
            jmp  p8s_io_stash._go
        }}
    }

    asmsub io_stash() clobbers(A, X, Y) {
        %asm {{
            lda  #p8b_reu.p8c_STASH
_go         sta  p8b_reu.p8v_t_command
            lda  p8v_io_main
            sta  p8b_reu.p8v_t_main
            lda  p8v_io_main+1
            sta  p8b_reu.p8v_t_main+1
            ldx  #3
-           lda  p8v_io_at,x
            sta  p8b_reu.p8v_t_reu,x
            dex
            bpl  -
            lda  p8v_io_count
            sta  p8b_reu.p8v_t_count
            lda  p8v_io_count+1
            sta  p8b_reu.p8v_t_count+1
            lda  #0
            sta  p8b_reu.p8v_t_control
            jmp  p8b_reu.p8s_transfer
        }}
    }

    sub stash_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
        reu.stash_rect(address, width, height, stride, at)
    }

    sub fetch_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
        reu.fetch_rect(address, width, height, stride, at)
    }

    sub fill(long at, long count, ubyte value) {
        reu.fill(at, count, value)
    }

    sub map(long at) -> uword {
        return 0
    }

    sub map_room(long at) -> uword {
        return 0
    }

    sub say_full() {
        txt.print("the reu is full of kept data")
    }

    ; the smallest REU that this much fits in (from 2 MB on the first 512 KB are left alone)
    sub say_needs(uword need) {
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
