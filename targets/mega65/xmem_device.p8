; The MEGA65's attic RAM as the extended memory of xmem (block xdev).  See shared_xmem.p8
; for what uses it.
;
; The attic RAM is at $8000000, beyond what the processor maps by itself, and is copied
; from and to by the DMA controller (farmem).  A program's overlays are its first 128 KB
; (the target file's overlay_store), so address 0 of xmem is $8020000, in every program:
; what one program keeps there another finds.  Not every board has attic RAM (the Nexys
; boards have none): then there is no extended memory.

%import farmem
%import textio

xdev {
    %option ignore_unused

    const bool ALWAYS = false           ; not on every board
    const bool MAPPED = false           ; copied, never seen in place

    const long ATTIC = $8000000
    const long START = $8020000         ; behind the overlays' place
    const long OVERLAYS_SIZE = $20000

    long bytes              ; the area's size
    ubyte probe_byte
    ubyte probe_old
    ubyte probe_first

    ; Is there attic RAM, and how much?  A byte is written and read back at the start and
    ; then at the last byte of 8 MB, 4 MB ... down to 256 KB, and put back: where it stays
    ; and does not show at the start, the memory reaches that far.
    sub detect() -> bool {
        bytes = 0
        if @($d629) >= $40 and @($d629) <= $42      ; a Nexys board
            return false
        if not there(ATTIC, false)
            return false
        long size = $800000
        repeat 6 {
            if there(ATTIC + size - 1, true) {
                bytes = size - OVERLAYS_SIZE
                return true
            }
            size >>= 1
        }
        return false
    }

    ; does a byte written there stay (and, with `apart`, leave the attic's first byte alone)?
    sub there(long at, bool apart) -> bool {
        farmem.copy(at, &probe_old, 1)
        farmem.copy(ATTIC, &probe_first, 1)
        probe_byte = probe_first ^ $ff
        farmem.copy(&probe_byte, at, 1)
        probe_byte = probe_first
        farmem.copy(at, &probe_byte, 1)
        bool stays = probe_byte == probe_first ^ $ff
        if stays and apart {
            farmem.copy(ATTIC, &probe_byte, 1)
            if probe_byte != probe_first
                stays = false                       ; (the same memory showing again)
        }
        farmem.copy(&probe_old, at, 1)
        return stays
    }

    sub pages() -> uword {
        return mkword(lsb(msw(bytes)), msb(lsw(bytes)))
    }

    sub size_kb() -> uword {
        return msw(bytes) * 64 + (lsw(bytes) >> 10)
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

    ; how many bytes from an address on are in the same 64 KB (the controller counts in
    ; 16 bits), count at most
    sub piece_of(long at, uword count) -> uword {
        uword room = $0000 - lsw(at)        ; (0: all 64 KB)
        if room != 0 and room < count
            return room
        return count
    }

    sub stash(uword address, long at, uword count) {
        while count != 0 {
            uword piece = piece_of(at, count)
            farmem.copy(address, START + at, piece)
            address += piece
            at += piece
            count -= piece
        }
    }

    sub fetch(uword address, long at, uword count) {
        while count != 0 {
            uword piece = piece_of(at, count)
            farmem.copy(START + at, address, piece)
            address += piece
            at += piece
            count -= piece
        }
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
            if count < $8000
                piece = lsw(count)
            piece = piece_of(at, piece)
            farmem.fill(START + at, piece, value)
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
        txt.print("the attic ram is full of kept data")
    }

    sub say_needs(uword need) {
        txt.print("needs ")
        txt.print_uw(need / 4 + 1)
        txt.print(" kb of attic ram")
    }
}
