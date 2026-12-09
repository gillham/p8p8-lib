; Extended memory by name, on a machine that has none (or none that this library knows
; yet): the same routines as on the C64 and the C128 (targets/c64/xmem.p8), and nothing
; behind them.  AVAILABLE is false, so code written
;       if xmem.AVAILABLE and ...
; is left out of the program; and what is called all the same finds no memory:
; init() is false, reserve() and keep() return 0, and require() says so.

%import textio
%import p8c_build

xmem {
    %option ignore_unused

    const bool AVAILABLE = false
    const bool OVERLAYS = false         ; (overlays here, if any, are not in memory of xmem's)
    const bool ALWAYS = false
    const bool MAPPED = false
    uword base_page = 0
    uword next_page = 0
    uword floor_page = 0

    bool ready = false
    bool catalog = false
    bool failed
    bool found = false
    ubyte base_bank = 0
    ubyte base_choice = 255
    long region_size = 0
    long region_used = 0
    uword region_id = 0

    sub init() -> bool {
        failed = false
        return false
    }

    sub present() -> bool {
        return false
    }

    sub size_kb() -> uword {
        return 0
    }

    sub free() -> long {
        return 0
    }

    sub reserve(str name, long size) -> long {
        failed = true
        return 0
    }

    sub keep(str name, long size) -> long {
        failed = true
        return 0
    }

    sub find(str name) -> long {
        return 0
    }

    sub set_used(str name, long used, uword id) {
    }

    sub release(str name) {
    }

    sub require() -> bool {
        if not failed
            return true
        txt.print("no extended memory on this machine")
        txt.nl()
        return false
    }

    sub stash(uword address, long at, uword count) {
    }

    sub fetch(uword address, long at, uword count) {
    }

    sub fill(long at, long count, ubyte value) {
    }

    sub map(long at) -> uword {
        return 0
    }

    sub map_room(long at) -> uword {
        return 0
    }

    sub stash_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
    }

    sub fetch_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
    }
}

; (the containers call the device)
xdev {
    %option ignore_unused

    const bool ALWAYS = false
    const bool MAPPED = false

    sub stash(uword address, long at, uword count) {
    }

    sub fetch(uword address, long at, uword count) {
    }

    sub stash_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
    }

    sub fetch_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
    }

    sub map(long at) -> uword {
        return 0
    }

    sub pages() -> uword {
        return 0
    }
}
