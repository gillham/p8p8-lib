; Extended memory by name.
;
; Several libraries and the program itself use a machine's extended memory together (a
; RAM Expansion Unit, banked RAM): each asks for a region under a name and gets an
; address, and a catalog in that memory says who has what.  Regions are of two kinds.
; A scratch region is the program's for this run.  A kept region stays until it is
; released: over a reset, and while other programs run, which find it by its name.
; The compiler's overlays have their place in the same accounts, and nothing here is
; ever put where they or a kept region are.
;
;       area + $0000    the catalog, $1000 bytes
;       behind it       the program's overlays, where they are in this memory
;       behind them     scratch regions, upwards
;       the end         kept regions, downwards
;
; An address is a long, from 0 to the memory's size.  A region starts on a multiple of
; 256 bytes and its size is rounded up to one: inside, everything is counted in such
; pieces ("pages" below), in 16 bits.  The machine is behind the module
; xmem_device (block xdev), which this one imports: finding the memory, the copies,
; and where the area starts.  (docs/XMEM-DESIGN.md of the compiler has the design.)

%import xmem_device
%import textio
%import p8c_build

xmem {
    %option ignore_unused

    const bool AVAILABLE = true         ; (a target without extended memory has false here)

    ; The program has overlays, and they are in this extended memory: so it needs the REU
    ; in any case.  A library can make that its reason to keep its own things there too
    ; (const bool USE_XMEM = xmem.OVERLAYS), and take nothing of xmem into a program
    ; that does without.
    const bool OVERLAYS = p8c_build.OVERLAYS

    ; This machine always has the memory (the X16's banked RAM), so using it makes no
    ; program need more than it did.  With the REU it is false.
    const bool ALWAYS = xdev.ALWAYS

    ; Memory can be used where it is: map() gives a pointer.  Otherwise there are only
    ; copies.
    const bool MAPPED = xdev.MAPPED

    const ubyte FREE = 0
    const ubyte SCRATCH = 1
    const ubyte KEPT = 2
    const ubyte THE_OVERLAYS = 3        ; (entry 0)

    const ubyte SLOTS = 126
    const uword HEADER_AT = $0010       ; (not at the bank's first bytes: programs that look
                                        ; for an REU by writing to each bank write there)
    const uword ENTRIES_AT = $0040
    const ubyte ENTRY_SIZE = 32
    const ubyte NAME_SIZE = 12

    ; an entry's bytes: the name (12), then
    const ubyte E_ADDRESS = 12          ; 4 bytes
    const ubyte E_SIZE = 16             ; 4 bytes
    const ubyte E_USED = 20             ; 4 bytes
    const ubyte E_ID = 24               ; 2 bytes
    const ubyte E_KIND = 26
    const ubyte E_CHECK = 30            ; 2 bytes
    ; the header's: "P8XM", the version (1), the area's bank, then
    const ubyte H_FLOOR = 8             ; 4 bytes
    const ubyte H_CHECK = 14            ; 2 bytes

    bool ready              ; there is extended memory, and init() was called
    ubyte base_bank         ; the 64 KB bank where the area starts (the REU: 0 or 8)
    ubyte base_choice = 255 ; set before init() to a bank to say where; 255: found (see init)
    bool catalog            ; there is a catalog in the memory
    bool failed             ; something that was asked for was not there
    bool found              ; keep(): the region was there already

    ; in pieces of 256 bytes:
    uword base_page         ; where the area starts
    uword next_page         ; where the next scratch region goes
    uword floor_page        ; the lowest kept region (the memory's end without one)
    uword wanted_pages      ; how much was asked for in all

    ; what find() and keep() found
    long region_size
    long region_used
    uword region_id

    ubyte[16] header
    ubyte[32] entry
    ubyte free_slot

    ; Finds the memory and the catalog.  False when there is none.  Nothing is written
    ; here but entries of scratch regions that an earlier program left, which are
    ; dropped; so what is kept can be looked at before anything else is asked for.
    ;
    ; Where the area starts is the machine's to say.  On the REU: where a catalog is
    ; found, at $080000 or at 0; without one, at $080000 on an REU of 2 MB or more and
    ; at 0 on a smaller one.
    sub init() -> bool {
        ready = false
        catalog = false
        failed = false
        found = false
        wanted_pages = 0
        if not xdev.detect()
            return false
        ready = true
        base_page = xdev.first()
        uword other = xdev.alternative()
        if xdev.forced() != $ffff
            base_page = xdev.forced()
        else if base_choice != 255
            base_page = mkword(base_choice, 0)
        else if other != 0 {
            if signed(other)
                base_page = other
            else if not signed(base_page) and xdev.prefers_alternative()
                base_page = other
        }
        base_bank = msb(base_page)
        next_page = base_page + xdev.reserved()
        floor_page = xdev.pages()
        if read_header() {
            catalog = true
            floor_page = mkword(header[H_FLOOR + 2], header[H_FLOOR + 1])
            drop_scratch()
        }
        return true
    }

    sub present() -> bool {
        return ready
    }

    sub size_kb() -> uword {
        return xdev.size_kb()
    }

    ; how much is left between the scratch regions and the kept ones
    sub free() -> long {
        if not ready
            return 0
        return long_of(floor_page - next_page)
    }

    ; A region for this run.  Returns its address, or 0 when there is no room (or no
    ; extended memory): then `failed` is set, and require() says what the program needs.
    ; Asking again for a name of this run gives the same region.
    sub reserve(str name, long size) -> long {
        return claim(name, size, SCRATCH)
    }

    ; A region that stays.  If one of this name is there, that is it (`found` is true,
    ; and region_size, region_used and region_id say what it is: it may be of another
    ; size than asked for).  Otherwise it is made, with nothing in it (`found` false).
    ; Returns 0 when it cannot be made.
    sub keep(str name, long size) -> long {
        return claim(name, size, KEPT)
    }

    sub claim(str name, long size, ubyte kind) -> long {
        found = false
        uword pages = pages_of(size)
        if pages == 0 {
            failed = true               ; (nothing, or less: not a region, and its address
            return 0                    ; would be one that is nobody's)
        }
        if ready {
            ensure()
            ubyte at = lookup(name)
            if at != 255 {
                if entry[E_KIND] == kind {
                    found = true
                    region_values()
                    return long_of(entry_page())
                }
            }
            else if free_slot != 255 and floor_page - next_page >= pages {
                want(pages)
                uword where = next_page
                if kind == KEPT {
                    floor_page -= pages
                    where = floor_page
                }
                else
                    next_page += pages
                new_entry(name, kind, where, pages)
                store_entry(free_slot)
                if kind == KEPT
                    write_header()
                region_values()
                return long_of(where)
            }
        }
        want(pages)
        failed = true
        return 0
    }

    ; Is there a region of this name?  Its address, or 0; region_size, region_used and
    ; region_id are set.
    sub find(str name) -> long {
        if not ready or not catalog
            return 0
        if lookup(name) == 255
            return 0
        region_values()
        return long_of(entry_page())
    }

    ; How many bytes of the region are in use, and a number for what they are (a format,
    ; a build): for its owner, and for whoever finds the region later.
    sub set_used(str name, long used, uword id) {
        if not ready or not catalog
            return
        ubyte at = lookup(name)
        if at == 255
            return
        entry[E_USED] = lsb(lsw(used))
        entry[E_USED + 1] = msb(lsw(used))
        entry[E_USED + 2] = lsb(msw(used))
        entry[E_ID] = lsb(id)
        entry[E_ID + 1] = msb(id)
        store_entry(at)
    }

    ; The region is given back.  The room of a kept region is free again when no kept
    ; region lies below it.
    sub release(str name) {
        if not ready or not catalog
            return
        ubyte at = lookup(name)
        if at == 255
            return
        ubyte kind = entry[E_KIND]
        uword where = entry_page()
        uword pages = mkword(entry[E_SIZE + 2], entry[E_SIZE + 1])
        entry[E_KIND] = FREE
        store_entry(at)
        if kind == SCRATCH {
            if where + pages == next_page
                next_page = where
        }
        else if kind == KEPT {
            floor_page = xdev.pages()
            for at in 1 to SLOTS - 1 {
                if load_entry(at) and entry[E_KIND] == KEPT {
                    if entry_page() < floor_page
                        floor_page = entry_page()
                }
            }
            write_header()
        }
    }

    ; Was everything there that was asked for?  If not, says what the program needs, in
    ; the words every program uses, and returns false.
    sub require() -> bool {
        if ready and not failed
            return true
        ; the catalog, the overlays and what was asked for
        want(xdev.reserved())
        if ready and wanted_pages <= xdev.pages() - base_page
            xdev.say_full()                 ; it would fit, were nothing kept
        else
            xdev.say_needs(wanted_pages)
        txt.nl()
        return false
    }

    ; The copies between main memory and an address of the extended memory.
    sub stash(uword address, long at, uword count) {
        xdev.stash(address, at, count)
    }

    sub fetch(uword address, long at, uword count) {
        xdev.fetch(address, at, count)
    }

    ; rectangles: height rows of width bytes, stride apart in main memory
    sub stash_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
        xdev.stash_rect(address, width, height, stride, at)
    }

    sub fetch_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
        xdev.fetch_rect(address, width, height, stride, at)
    }

    sub fill(long at, long count, ubyte value) {
        xdev.fill(at, count, value)
    }

    ; Where MAPPED is true: the address in main memory where the byte at `at` can be
    ; used, with what follows it up to the end of its window (map_room() bytes).  It
    ; holds until something else is mapped or copied.  0 where memory is not mapped.
    sub map(long at) -> uword {
        return xdev.map(at)
    }

    sub map_room(long at) -> uword {
        return xdev.map_room(at)
    }

    ; ---- inside ----

    ; a size in pieces of 256 bytes, rounded up ($ffff: more than can be)
    sub pages_of(long size) -> uword {
        if msb(msw(size)) != 0
            return $ffff
        uword pages = mkword(lsb(msw(size)), msb(lsw(size)))
        if lsb(lsw(size)) != 0 and pages != $ffff
            pages++
        return pages
    }

    sub long_of(uword pages) -> long {
        return mklong(0, msb(pages), lsb(pages), 0)
    }

    sub want(uword pages) {
        wanted_pages += pages
        if wanted_pages < pages
            wanted_pages = $ffff
    }

    ; where something of the catalog is: `offset` bytes from the area's start
    sub catalog_at(uword page, uword offset) -> long {
        page += msb(offset)
        return mklong(0, msb(page), lsb(page), lsb(offset))
    }

    ; is there a catalog's start at this page?  (the header is read)
    sub signed(uword page) -> bool {
        xdev.fetch(&header, catalog_at(page, HEADER_AT), 16)
        return header[0] == $50 and header[1] == $38 and header[2] == $58 and header[3] == $4d and header[4] == 1
    }

    sub read_header() -> bool {
        if not signed(base_page)
            return false
        if header[5] != base_bank
            return false
        return mkword(header[H_CHECK + 1], header[H_CHECK]) == checksum(&header, H_CHECK)
    }

    sub write_header() {
        header[0] = $50         ; "P8XM" in ASCII
        header[1] = $38
        header[2] = $58
        header[3] = $4d
        header[4] = 1           ; the version
        header[5] = base_bank
        ubyte i
        for i in 6 to 13
            header[i] = 0
        header[H_FLOOR + 1] = lsb(floor_page)
        header[H_FLOOR + 2] = msb(floor_page)
        uword sum = checksum(&header, H_CHECK)
        header[H_CHECK] = lsb(sum)
        header[H_CHECK + 1] = msb(sum)
        xdev.stash(&header, catalog_at(base_page, HEADER_AT), 16)
    }

    ; a catalog, if there is none yet: an empty one
    sub ensure() {
        if catalog
            return
        ubyte i
        for i in 0 to ENTRY_SIZE - 1
            entry[i] = 0
        for i in 0 to SLOTS - 1
            xdev.stash(&entry, entry_address(i), ENTRY_SIZE)
        write_header()
        catalog = true
    }

    sub entry_address(ubyte slot) -> long {
        ; (the cast in parentheses: without them it is of the sum, and the entries were
        ; $800 from the area's start and on into the first overlay)
        return catalog_at(base_page, ENTRIES_AT + (slot as uword) * ENTRY_SIZE)
    }

    ; the entry of a slot into `entry`; false when the slot is free or its bytes are not
    ; an entry's
    sub load_entry(ubyte slot) -> bool {
        xdev.fetch(&entry, entry_address(slot), ENTRY_SIZE)
        if entry[E_KIND] == FREE
            return false
        return mkword(entry[E_CHECK + 1], entry[E_CHECK]) == checksum(&entry, E_CHECK)
    }

    sub store_entry(ubyte slot) {
        uword sum = checksum(&entry, E_CHECK)
        entry[E_CHECK] = lsb(sum)
        entry[E_CHECK + 1] = msb(sum)
        xdev.stash(&entry, entry_address(slot), ENTRY_SIZE)
    }

    ; The slot of the region of this name, with its entry in `entry`; 255 when there is
    ; none.  free_slot is then a slot that is free (255: the catalog is full).  Slot 0
    ; is the overlays'.
    sub lookup(str name) -> ubyte {
        free_slot = 255
        ubyte slot
        for slot in 1 to SLOTS - 1 {
            if load_entry(slot) {
                if same_name(name)
                    return slot
            }
            else if free_slot == 255
                free_slot = slot
        }
        return 255
    }

    sub same_name(str name) -> bool {
        ubyte i
        for i in 0 to NAME_SIZE - 1 {
            if entry[i] != name[i]
                return false
            if name[i] == 0
                return true
        }
        return true
    }

    ; (an address and a size are whole pages: their lowest and highest bytes are 0)
    sub new_entry(str name, ubyte kind, uword where, uword pages) {
        ubyte i
        for i in 0 to ENTRY_SIZE - 1
            entry[i] = 0
        for i in 0 to NAME_SIZE - 1 {
            if name[i] == 0
                break
            entry[i] = name[i]
        }
        entry[E_KIND] = kind
        entry[E_ADDRESS + 1] = lsb(where)
        entry[E_ADDRESS + 2] = msb(where)
        entry[E_SIZE + 1] = lsb(pages)
        entry[E_SIZE + 2] = msb(pages)
    }

    ; where the entry's region is, in pieces of 256 bytes
    sub entry_page() -> uword {
        return mkword(entry[E_ADDRESS + 2], entry[E_ADDRESS + 1])
    }

    sub region_values() {
        region_size = mklong(0, entry[E_SIZE + 2], entry[E_SIZE + 1], 0)
        region_used = mklong(0, entry[E_USED + 2], entry[E_USED + 1], entry[E_USED])
        region_id = mkword(entry[E_ID + 1], entry[E_ID])
    }

    ; the entries of an earlier program's scratch regions are of no use to this one
    sub drop_scratch() {
        ubyte slot
        for slot in 1 to SLOTS - 1 {
            if load_entry(slot) and entry[E_KIND] == SCRATCH {
                entry[E_KIND] = FREE
                store_entry(slot)
            }
        }
    }

    sub checksum(uword address, ubyte count) -> uword {
        uword sum = $a55a
        ubyte i
        for i in 0 to count - 1
            sum += @(address + i)
        return sum
    }
}
