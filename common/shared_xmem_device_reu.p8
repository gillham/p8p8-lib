; The RAM Expansion Unit as the extended memory of xmem (block xdev): for the C64 and the
; C128.  See shared_xmem.p8 for what uses it and shared_reu.p8 for the copies.

%import reu
%import textio

xdev {
    %option ignore_unused

    const bool ALWAYS = false           ; an REU is plugged in or it is not
    const bool MAPPED = false           ; it is copied from and to, never seen in place

    sub detect() -> bool {
        return reu.detect() != 0
    }

    sub size() -> long {
        return reu.size()
    }

    sub size_kb() -> uword {
        return reu.size_kb()
    }

    ; Where the area starts: at 0, or at $080000 on an REU that has more than 512 KB (the
    ; first 512 KB are then left to programs that know no more than that).  xmem takes
    ; the one where a catalog is; without a catalog the second from 2 MB on.
    sub first() -> long {
        return 0
    }

    sub alternative() -> long {
        if reu.banks > 8
            return $080000
        return 0
    }

    sub prefers_alternative() -> bool {
        return reu.banks >= 32
    }

    ; a program with overlays: where their own code has the area (overlay_reu.asm)
    sub forced() -> long {
        if overlay_count() != 0
            return mklong2(overlay_base(), 0)
        return -1
    }

    ; the catalog and the program's overlays, $1000 bytes each: what lies before the
    ; scratch regions
    sub reserved() -> long {
        uword blocks = overlay_count() as uword + 1
        return mklong(0, lsb(blocks >> 4), lsb(blocks << 4), 0)
    }

    sub stash(uword address, long at, uword count) {
        reu.stash(address, at, count)
    }

    sub fetch(uword address, long at, uword count) {
        reu.fetch(address, at, count)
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
    sub say_needs(long need) {
        uword kb = 128
        repeat 8 {
            long room = mklong2(kb >> 6, 0)
            if kb >= 2048
                room -= $080000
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
