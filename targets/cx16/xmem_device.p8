; The Commander X16's banked RAM as the extended memory of xmem (block xdev).  See
; shared_xmem.p8 for what uses it.
;
; An address of xmem is counted through the RAM banks, 8 KB each, from the first bank
; that is not an overlay's: address 0 is the start of bank 1 in a program without
; overlays, and of the bank after the highest overlay's in one with (overlay n is RAM
; bank n).  Bank 0 is the KERNAL's.  A program that also chooses banks itself keeps to
; banks below that, or asks xmem for a region and uses that.
;
; Copies go through the window at $a000: the bank is chosen, the bytes are moved, and
; the bank that was chosen before is chosen again.  So the main memory end of a copy
; must not be in $a000-$bfff.  map() chooses the bank and leaves it chosen.

%import syslib
%import textio

xdev {
    %option ignore_unused

    const bool ALWAYS = true            ; every X16 has banked RAM
    const bool MAPPED = true            ; a bank can be used where it is
    const bool OVERLAYS = true          ; overlays can be kept in it
    const ubyte SLOTS = 126             ; the catalog is $1000 bytes: its head and 126 entries

    const uword WINDOW = $a000
    const uword BANK_SIZE = $2000

    ubyte first_bank        ; the bank of address 0
    uword banks             ; how many banks the area has

    sub detect() -> bool {
        first_bank = overlay_count() + 1
        uword total = cx16.numbanks()
        if total <= first_bank
            return false
        banks = total - first_bank
        return true
    }

    sub pages() -> uword {
        return banks * 32               ; (of 256 bytes)
    }

    sub size_kb() -> uword {
        return banks * 8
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

    ; the catalog (the overlays are in banks before address 0), in pieces of 256 bytes
    sub reserved() -> uword {
        return 16
    }

    ; the RAM bank of an address, and where in the window it is
    sub bank_of(long at) -> ubyte {
        return first_bank + (lsb(msw(at)) << 3) + (msb(lsw(at)) >> 5)
    }

    sub window_of(long at) -> uword {
        return WINDOW + (lsw(at) & (BANK_SIZE - 1))
    }

    sub stash(uword address, long at, uword count) {
        ubyte chosen = cx16.getrambank()
        while count != 0 {
            uword piece = map_room(at)
            if piece > count
                piece = count
            cx16.rambank(bank_of(at))
            sys.memcopy(address, window_of(at), piece)
            address += piece
            at += piece
            count -= piece
        }
        cx16.rambank(chosen)
    }

    sub fetch(uword address, long at, uword count) {
        ubyte chosen = cx16.getrambank()
        while count != 0 {
            uword piece = map_room(at)
            if piece > count
                piece = count
            cx16.rambank(bank_of(at))
            sys.memcopy(window_of(at), address, piece)
            address += piece
            at += piece
            count -= piece
        }
        cx16.rambank(chosen)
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
        ubyte chosen = cx16.getrambank()
        while count > 0 {
            uword piece = map_room(at)
            if count < piece
                piece = lsw(count)
            cx16.rambank(bank_of(at))
            sys.memset(window_of(at), piece, value)
            at += piece
            count -= piece
        }
        cx16.rambank(chosen)
    }

    ; the byte at `at`, where it is: its bank is chosen and stays chosen
    sub map(long at) -> uword {
        cx16.rambank(bank_of(at))
        return window_of(at)
    }

    ; how many bytes from there on are in the same bank
    sub map_room(long at) -> uword {
        return BANK_SIZE - (lsw(at) & (BANK_SIZE - 1))
    }

    sub say_full() {
        txt.print("the banked ram is full of kept data")
    }

    sub say_needs(uword need) {
        txt.print("needs ")
        txt.print_uw(need / 4 + 1)
        txt.print(" kb of banked ram")
    }

    ; the highest number of an overlay of the program; 0: it has none
    asmsub overlay_count() -> ubyte @A {
        %asm {{
            lda  #p8_overlay_count
            rts
        }}
    }
}
