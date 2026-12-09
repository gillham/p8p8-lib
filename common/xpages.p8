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
; bank.
;
; A page's size is a multiple of 256 bytes (where pages are used in place: a power of
; two, 8192 at most), and the pages start at a multiple of 256, as every region of
; xmem's does.
;
; The state is 34 bytes of the caller's (ubyte[xpages.STATE] text), whose address every
; routine takes first.  A program may have several; the one used last is worked on in
; this module's own memory, so staying with one costs nothing.

%import xmem

xpages {
    %option ignore_unused

    const ubyte STATE = 34
    const ubyte S_BASE = 0          ; where page 0 is, in pieces of 256 bytes (2)
    const ubyte S_SIZE = 2          ; a page's size in pieces of 256 bytes
    const ubyte S_NSLOTS = 3
    const ubyte S_PAGES = 4         ; how many pages (2)
    const ubyte S_CLOCK = 6         ; counts the uses
    const ubyte S_CURRENT = 7       ; the slot of the page mapped last; 255: none
    const ubyte S_SLOT = 8          ; for each slot, 6 bytes:
    const ubyte SL_AT = 0           ;   where it is in main memory (2)
    const ubyte SL_PAGE = 2         ;   its page (2; $ffff: none)
    const ubyte SL_CHANGED = 4
    const ubyte SL_USED = 5         ;   when it was used last
    const ubyte SLOT_BYTES = 6
    const ubyte MAX_SLOTS = 4
    const uword NO_PAGE = $ffff

    uword mine = 0                  ; the state that `work` is of
    ubyte[STATE] work

    ; Pages in a region that the caller has, from `base` on.  `slots` is slot_count *
    ; page_size bytes of main memory in one piece (slot() puts a slot elsewhere); none
    ; are needed where xmem.MAPPED.
    sub make(uword state, long base, uword pages, uword page_size, uword slots, ubyte slot_count) {
        use(state)
        if slot_count > MAX_SLOTS
            slot_count = MAX_SLOTS
        work[S_BASE] = msb(lsw(base))
        work[S_BASE + 1] = lsb(msw(base))
        work[S_SIZE] = msb(page_size)
        work[S_NSLOTS] = slot_count
        work[S_PAGES] = lsb(pages)
        work[S_PAGES + 1] = msb(pages)
        ubyte s
        ubyte at = S_SLOT
        for s in 0 to MAX_SLOTS - 1 {
            work[at + SL_AT] = lsb(slots)
            work[at + SL_AT + 1] = msb(slots)
            slots += page_size
            at += SLOT_BYTES
        }
        forget()
    }

    ; Slot n (0 to 3) is at this address, not behind the one before it: for a program
    ; whose free memory is in several pieces.  After make() or open(); there are then
    ; at least n + 1 slots.
    sub slot(uword state, ubyte n, uword address) {
        use(state)
        if n >= MAX_SLOTS
            return
        ubyte at = S_SLOT + n * SLOT_BYTES
        work[at + SL_AT] = lsb(address)
        work[at + SL_AT + 1] = msb(address)
        if work[S_NSLOTS] <= n
            work[S_NSLOTS] = n + 1
    }

    ; Pages in a scratch region of this name (xmem.reserve).  False when there is no room.
    sub open(uword state, str name, uword pages, uword page_size, uword slots, ubyte slot_count) -> bool {
        long size = 0
        repeat pages
            size += page_size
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

    ; A page's bytes in main memory, until the next map().  0 for a page that is not there.
    sub map(uword state, uword page) -> uword {
        use(state)
        if page >= mkword(work[S_PAGES + 1], work[S_PAGES])
            return 0
        if xmem.MAPPED
            return xdev.map(place_of(page))
        ubyte count = work[S_NSLOTS]
        if count == 0
            return 0
        ; a use more (when the count comes round, all slots are as old as each other)
        ubyte s
        ubyte at
        work[S_CLOCK]++
        if work[S_CLOCK] == 0 {
            at = S_SLOT
            for s in 0 to MAX_SLOTS - 1 {
                work[at + SL_USED] = 0
                at += SLOT_BYTES
            }
            work[S_CLOCK] = 1
        }
        ; in a slot already?  if not, which was used longest ago (a free one before any)
        ubyte oldest = S_SLOT
        ubyte oldest_age = 255
        at = S_SLOT
        for s in 0 to count - 1 {
            if work[at + SL_PAGE] == lsb(page) and work[at + SL_PAGE + 1] == msb(page) {
                oldest = at
                goto found
            }
            ubyte age = work[at + SL_USED]
            if work[at + SL_PAGE + 1] == $ff
                age = 0
            if age < oldest_age {
                oldest = at
                oldest_age = age
            }
            at += SLOT_BYTES
        }
        write_back(oldest)
        work[oldest + SL_PAGE] = lsb(page)
        work[oldest + SL_PAGE + 1] = msb(page)
        xdev.fetch(mkword(work[oldest + SL_AT + 1], work[oldest + SL_AT]), place_of(page), mkword(work[S_SIZE], 0))
found:
        work[oldest + SL_USED] = work[S_CLOCK]
        work[S_CURRENT] = oldest
        return mkword(work[oldest + SL_AT + 1], work[oldest + SL_AT])
    }

    ; The page mapped last was written to.
    sub changed(uword state) {
        use(state)
        if work[S_CURRENT] != 255
            work[work[S_CURRENT] + SL_CHANGED] = 1
    }

    ; Every changed page into extended memory: it then has what main memory has (before
    ; the program ends, or when what is kept has to be found after a reset).
    sub sync(uword state) {
        use(state)
        ubyte at = S_SLOT
        repeat MAX_SLOTS {
            write_back(at)
            at += SLOT_BYTES
        }
    }

    ; What is in the slots is forgotten, written back or not (after the pages were
    ; changed from elsewhere, or to start again).
    sub discard(uword state) {
        use(state)
        forget()
    }

    sub count(uword state) -> uword {
        use(state)
        return mkword(work[S_PAGES + 1], work[S_PAGES])
    }

    sub page_size(uword state) -> uword {
        use(state)
        return mkword(work[S_SIZE], 0)
    }

    ; where a page is in extended memory
    sub address_of(uword state, uword page) -> long {
        use(state)
        return place_of(page)
    }

    ; ---- inside: on `work` ----

    ; `work` becomes this state's: the one it was goes back to where it belongs
    sub use(uword state) {
        if state == mine
            return
        if mine != 0
            sys.memcopy(&work, mine, STATE)
        sys.memcopy(state, &work, STATE)
        mine = state
    }

    sub place_of(uword page) -> long {
        uword where = mkword(work[S_BASE + 1], work[S_BASE]) + page * work[S_SIZE]
        return mklong(0, msb(where), lsb(where), 0)
    }

    sub forget() {
        work[S_CLOCK] = 0
        work[S_CURRENT] = 255
        ubyte at = S_SLOT
        repeat MAX_SLOTS {
            work[at + SL_PAGE] = $ff
            work[at + SL_PAGE + 1] = $ff
            work[at + SL_CHANGED] = 0
            work[at + SL_USED] = 0
            at += SLOT_BYTES
        }
    }

    ; the slot whose bytes are at `at` in work, into extended memory if it was changed
    sub write_back(ubyte at) {
        if work[at + SL_CHANGED] == 0
            return
        xdev.stash(mkword(work[at + SL_AT + 1], work[at + SL_AT]), place_of(mkword(work[at + SL_PAGE + 1], work[at + SL_PAGE])), mkword(work[S_SIZE], 0))
        work[at + SL_CHANGED] = 0
    }
}
