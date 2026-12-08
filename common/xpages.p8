; Pages in a region of extended memory (xmem): a large thing in pieces of one size, of
; which a few are in main memory at a time.  For what has to be worked on where it is
; and is larger than main memory: an editor's text, a table, a picture.
;
;       ptr = xpages.map(&text, 17)     ; page 17, to read and to write
;       ptr[5] = 'x'
;       xpages.changed(&text)           ; it was written to
;
; Only the page mapped last may be used: the next map() may give its place to another.
; Bytes from one page to another go through a buffer of the caller's.
;
; Where extended memory is copied (the REU), a page is fetched into one of up to four
; slots in main memory that the caller gives; the slot used longest ago is written back,
; if it was changed, when its place is needed.  Where it can be used in place (the X16's
; banked RAM, xmem.MAPPED) there are no slots and nothing is copied: map() chooses the
; bank.  A page size is then a power of two, 8192 at most.
;
; The state is 30 bytes of the caller's (ubyte[xpages.STATE] text), whose address every
; routine takes first.

%import xmem

xpages {
    %option ignore_unused

    const ubyte STATE = 30
    const ubyte S_BASE = 0          ; where page 0 is (long)
    const ubyte S_SIZE = 4          ; a page's size
    const ubyte S_PAGES = 6         ; how many pages
    const ubyte S_SLOTS = 8         ; the slots' memory
    const ubyte S_NSLOTS = 10
    const ubyte S_CLOCK = 11        ; counts the uses
    const ubyte S_CURRENT = 12      ; the slot of the page mapped last; 255: none
    const ubyte S_SLOT = 13         ; for each slot: its page (2; $ffff: none), changed, when used last
    const ubyte MAX_SLOTS = 4
    const uword NO_PAGE = $ffff

    ; Pages in a region that the caller has, from `base` on.  `slots` is slot_count *
    ; page_size bytes of main memory (not needed where xmem.MAPPED).
    sub make(uword state, long base, uword pages, uword page_size, uword slots, ubyte slot_count) {
        if slot_count > MAX_SLOTS
            slot_count = MAX_SLOTS
        pokel(state + S_BASE, base)
        pokew(state + S_SIZE, page_size)
        pokew(state + S_PAGES, pages)
        pokew(state + S_SLOTS, slots)
        @(state + S_NSLOTS) = slot_count
        discard(state)
    }

    ; Pages in a scratch region of this name (xmem.reserve).  False when there is no room.
    sub open(uword state, str name, uword pages, uword page_size, uword slots, ubyte slot_count) -> bool {
        long size = bytes_of(pages, page_size)
        if xmem.MAPPED
            size += page_size                   ; (room to start on a page's boundary)
        long base = xmem.reserve(name, size)
        if base == 0 {
            make(state, 0, 0, page_size, slots, slot_count)
            return false
        }
        make(state, aligned(base, page_size), pages, page_size, slots, slot_count)
        return true
    }

    ; where page 0 is in a region that starts at `base`: there, or where memory is used
    ; in place at the next multiple of the page's size, so that no page lies across two
    ; banks.  (For a caller that has the region itself: make(state, aligned(base, ...) ...).)
    sub aligned(long base, uword page_size) -> long {
        if xmem.MAPPED {
            uword over = lsw(base) & (page_size - 1)
            if over != 0
                base += page_size - over
        }
        return base
    }

    sub bytes_of(uword pages, uword page_size) -> long {
        long total = 0
        repeat pages
            total += page_size
        return total
    }

    ; A page's bytes in main memory, until the next map().  0 for a page that is not there.
    sub map(uword state, uword page) -> uword {
        if page >= peekw(state + S_PAGES)
            return 0
        if xmem.MAPPED
            return xmem.map(address_of(state, page))
        ubyte count = @(state + S_NSLOTS)
        if count == 0
            return 0
        ; a use more (when the count comes round, all slots are as old as each other)
        ubyte clock = @(state + S_CLOCK) + 1
        ubyte s
        if clock == 0 {
            for s in 0 to count - 1
                @(state + S_SLOT + s * 4 + 3) = 0
            clock = 1
        }
        @(state + S_CLOCK) = clock
        ; in a slot already?
        ubyte oldest = 0
        ubyte oldest_age = 255
        for s in 0 to count - 1 {
            uword entry = state + S_SLOT + s * 4
            if peekw(entry) == page {
                @(entry + 3) = clock
                @(state + S_CURRENT) = s
                return slot_address(state, s)
            }
            if peekw(entry) == NO_PAGE {
                if oldest_age != 0 {
                    oldest = s
                    oldest_age = 0              ; (a free slot before any used one)
                }
            }
            else if @(entry + 3) < oldest_age {
                oldest = s
                oldest_age = @(entry + 3)
            }
        }
        ; no: the slot used longest ago makes room
        write_back(state, oldest)
        entry = state + S_SLOT + oldest * 4
        uword place = slot_address(state, oldest)
        xmem.fetch(place, address_of(state, page), peekw(state + S_SIZE))
        pokew(entry, page)
        @(entry + 2) = 0
        @(entry + 3) = clock
        @(state + S_CURRENT) = oldest
        return place
    }

    ; The page mapped last was written to.
    sub changed(uword state) {
        ubyte s = @(state + S_CURRENT)
        if s != 255
            @(state + S_SLOT + s * 4 + 2) = 1
    }

    ; Every changed page into extended memory: it then has what main memory has (before
    ; the program ends, or when what is kept has to be found after a reset).
    sub sync(uword state) {
        if xmem.MAPPED
            return
        ubyte s
        ubyte count = @(state + S_NSLOTS)
        if count == 0
            return
        for s in 0 to count - 1
            write_back(state, s)
    }

    ; What is in the slots is forgotten, written back or not (after the pages were
    ; changed from elsewhere, or to start again).
    sub discard(uword state) {
        @(state + S_CLOCK) = 0
        @(state + S_CURRENT) = 255
        ubyte s
        for s in 0 to MAX_SLOTS - 1 {
            pokew(state + S_SLOT + s * 4, NO_PAGE)
            @(state + S_SLOT + s * 4 + 2) = 0
            @(state + S_SLOT + s * 4 + 3) = 0
        }
    }

    sub count(uword state) -> uword {
        return peekw(state + S_PAGES)
    }

    sub page_size(uword state) -> uword {
        return peekw(state + S_SIZE)
    }

    ; where a page is in extended memory
    sub address_of(uword state, uword page) -> long {
        return peekl(state + S_BASE) + bytes_of(page, peekw(state + S_SIZE))
    }

    sub slot_address(uword state, ubyte s) -> uword {
        uword place = peekw(state + S_SLOTS)
        repeat s
            place += peekw(state + S_SIZE)
        return place
    }

    sub write_back(uword state, ubyte s) {
        uword entry = state + S_SLOT + s * 4
        if peekw(entry) == NO_PAGE or @(entry + 2) == 0
            return
        xmem.stash(slot_address(state, s), address_of(state, peekw(entry)), peekw(state + S_SIZE))
        @(entry + 2) = 0
    }
}
