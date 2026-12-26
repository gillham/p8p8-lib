; The Foenix F256's RAM beyond the program's 64 KB as the extended memory of xmem
; (block xdev), for the target f256flat: the RAM at its 24-bit addresses, copied with
; the 65816's block moves (farmem).  See shared_xmem.p8 for what uses it.
;
; The area is the f256 target's on a machine with 2 MB: from $010000 up to before
; $1f4000 (the kernel's monitor has the last 48 KB for itself), 1936 KB, counted in
; blocks of 8 KB as there (block $08 to before block $fa).  So a region that a program
; of one target keeps is found by a program of the other, when that one has no overlays.
;
; An address of xmem is the address in the RAM: what a long names in a program of this
; target (@(address), peek and poke), what farmem takes, and what the machine's own
; devices take (VICKY for a bitmap, a tile map or a sprite's pixels).
;
; Nothing is mapped: there is no window, and a program may be as long as the memory
; below $c000.  map() gives 0; a program reads and writes the memory where it is.
;
; A program that uses RAM beyond its 64 KB by itself too sets first_block and end_block
; before xmem.init(), or asks xmem for a region and uses that.

%import syslib
%import textio
%import farmem

xdev {
    %option ignore_unused

    const bool ALWAYS = true            ; every machine of this target has the memory
    const bool MAPPED = false           ; used where it is by its address, never mapped
    const bool OVERLAYS = false         ; no overlays on this target
    const ubyte SLOTS = 126             ; the catalog is $1000 bytes: its head and 126 entries

    const uword BLOCK_SIZE = $2000

    ubyte first_block = $08             ; the area: from this block
    ubyte end_block = $fa               ;   up to before this one (the monitor's are $fa to $ff)

    bool known = false

    ; the area begins after the program's overlays, which are banks of 64 KB from
    ; $010000 on
    sub setup() {
        if not known {
            known = true
            if first_block == $08
                first_block = $08 + overlay_count() * 8
        }
    }

    ; the highest number of an overlay of the program; 0: it has none
    asmsub overlay_count() -> ubyte @A {
        %asm {{
            lda  #p8_overlay_count
            rts
        }}
    }

    ; a machine with 2 MB and a core that has the flat memory: the first byte beyond
    ; 64 KB is not the first byte of the program's own memory
    sub detect() -> bool {
        setup()
        if not f256.is_2x() or f256.machine() < f256.MACHINE_JR2
            return false
        if f256.mem_ctrl & 8 == 0
            return false
        ubyte low = @($000000)
        ubyte kept = @($010000)
        @($010000) = low ^ $ff
        bool there = @($010000) == low ^ $ff and @($000000) == low
        @($010000) = kept
        return there and first_block < end_block
    }

    ; in pieces of 256 bytes, counted from address 0: where the area ends
    sub pages() -> uword {
        return (end_block as uword) * 32
    }

    sub size_kb() -> uword {
        return ((end_block - first_block) as uword) * 8
    }

    sub first() -> uword {
        return (first_block as uword) * 32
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

    ; the catalog, in pieces of 256 bytes
    sub reserved() -> uword {
        return 16
    }

    sub stash(uword address, long at, uword count) {
        farmem.copy(address, at, count)
    }

    sub fetch(uword address, long at, uword count) {
        farmem.copy(at, address, count)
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

    sub fill(long at, long count, ubyte value) {
        while count > 0 {
            uword piece = $8000
            if count < piece
                piece = lsw(count)
            farmem.fill(at, piece, value)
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

    ; Where something in an overlay is in the RAM: what a program has at `address` in
    ; overlay n (its code, and binary data that is there with it), as the address that
    ; the video chip and the copying routines take.  Overlay n is bank n.
    sub overlay_address(ubyte overlay, uword address) -> long {
        return mklong2(overlay, address)
    }

    sub say_full() {
        txt.print("the memory beyond 64 kb is full of kept data")
    }

    sub say_needs(uword need) {
        txt.print("needs ")
        txt.print_uw(need / 4 + 1)
        txt.print(" kb of memory beyond 64 kb")
    }
}
