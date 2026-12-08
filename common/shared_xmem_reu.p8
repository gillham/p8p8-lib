; Extended memory by name, on the RAM Expansion Unit of the C64 and the C128.
;
; Several libraries and the program itself use the REU together: each asks for a region
; under a name and gets an address, and a catalog in the REU says who has what.  Regions
; are of two kinds.  A scratch region is the program's for this run.  A kept region
; stays until it is released: over a reset, and while other programs run, which find it
; by its name.  The compiler's overlays have their place in the same area, and nothing
; here is ever put where they or a kept region are.
;
; The area starts at address 0 of the REU, or at $080000 on a large one (the first 512
; KB are then left to programs that know no more than that):
;       base + $0000    the catalog, $1000 bytes
;       base + $1000    the program's overlays, $1000 bytes each
;       behind them     scratch regions, upwards
;       the REU's end   kept regions, downwards
;
; Copies are reu.stash(), reu.fetch() and the others, with the address that reserve() or
; keep() gave.  (docs/XMEM-DESIGN.md of the compiler has the whole design.)

%import reu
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

    ; an entry's bytes
    const ubyte E_KIND = 12
    const ubyte E_ADDRESS = 13          ; 3 bytes
    const ubyte E_SIZE = 16             ; 3 bytes
    const ubyte E_USED = 19             ; 3 bytes
    const ubyte E_ID = 22               ; 2 bytes
    const ubyte E_OWNER = 24            ; 6 bytes
    const ubyte E_CHECK = 30            ; 2 bytes

    bool ready              ; there is an REU, and init() was called
    ubyte base_bank         ; the bank where the area starts: 0 or 8
    ubyte base_choice = 255 ; set before init() to 0 or 8 to say where; 255: found (see init)
    bool catalog            ; there is a catalog in the REU
    long next               ; where the next scratch region goes
    long floor              ; the lowest address of a kept region (the REU's end without one)
    long wanted             ; how much was asked for in all
    bool failed             ; something that was asked for was not there
    bool found              ; keep(): the region was there already

    ; what find() and keep() found
    long region_size
    long region_used
    uword region_id

    ubyte[16] header
    ubyte[32] entry
    ubyte free_slot

    ; Finds the REU and the catalog.  False without an REU.  Nothing is written to the
    ; REU's memory here but entries of scratch regions that an earlier program left,
    ; which are dropped; so what is kept there can be looked at before anything else is
    ; asked for.
    ;
    ; Where the area starts: where a catalog is found, at $080000 or at 0; without one,
    ; at $080000 on an REU of 2 MB or more and at 0 on a smaller one.
    sub init() -> bool {
        ready = false
        catalog = false
        failed = false
        found = false
        wanted = 0
        if reu.detect() == 0
            return false
        ready = true
        if overlay_count() != 0
            base_bank = overlay_base()          ; (as the overlays' own code finds it)
        else
            base_bank = choose_base()
        next = mklong2(base_bank, 0) + overlays_size()
        floor = reu.size()
        if read_header() {
            catalog = true
            floor = get3(&header + 6)
            drop_scratch()
        }
        return true
    }

    sub present() -> bool {
        return ready
    }

    sub size_kb() -> uword {
        return reu.size_kb()
    }

    ; how much is left between the scratch regions and the kept ones
    sub free() -> long {
        if not ready
            return 0
        return floor - next
    }

    ; A region for this run.  Returns its address, or 0 when there is no room (or no
    ; REU): then `failed` is set, and require() says what the program needs.  Asking
    ; again for a name of this run gives the same region.
    sub reserve(str name, long size) -> long {
        wanted += size
        if not ready {
            failed = true
            return 0
        }
        ensure()
        ubyte at = lookup(name)
        if at != 255 and entry[E_KIND] == SCRATCH
            return get3(&entry + E_ADDRESS)
        if at != 255 or free_slot == 255 or next + size > floor {
            failed = true
            return 0
        }
        long address = next
        new_entry(name, SCRATCH, address, size)
        store_entry(free_slot)
        next += size
        return address
    }

    ; A region that stays.  If one of this name is there, that is it (`found` is true,
    ; and region_size, region_used and region_id say what it is: it may be of another
    ; size than asked for).  Otherwise it is made, with nothing in it (`found` false).
    ; Returns 0 when it cannot be made.
    sub keep(str name, long size) -> long {
        found = false
        if not ready {
            wanted += size
            failed = true
            return 0
        }
        ensure()
        ubyte at = lookup(name)
        if at != 255 and entry[E_KIND] == KEPT {
            found = true
            region_values()
            return get3(&entry + E_ADDRESS)
        }
        wanted += size
        if at != 255 or free_slot == 255 or floor - size < next {
            failed = true
            return 0
        }
        floor -= size
        new_entry(name, KEPT, floor, size)
        store_entry(free_slot)
        write_header()
        region_values()
        return floor
    }

    ; Is there a region of this name?  Its address, or 0; region_size, region_used and
    ; region_id are set.
    sub find(str name) -> long {
        if not ready or not catalog
            return 0
        ubyte at = lookup(name)
        if at == 255
            return 0
        region_values()
        return get3(&entry + E_ADDRESS)
    }

    ; How many bytes of the region are in use, and a number for what they are (a format,
    ; a build): for its owner, and for whoever finds the region later.
    sub set_used(str name, long used, uword id) {
        if not ready or not catalog
            return
        ubyte at = lookup(name)
        if at == 255
            return
        put3(&entry + E_USED, used)
        pokew(&entry + E_ID, id)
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
        long address = get3(&entry + E_ADDRESS)
        long size = get3(&entry + E_SIZE)
        entry[E_KIND] = FREE
        store_entry(at)
        if kind == SCRATCH {
            if address + size == next
                next = address
        }
        else if kind == KEPT {
            floor = reu.size()
            for at in 1 to SLOTS - 1 {
                if load_entry(at) and entry[E_KIND] == KEPT {
                    address = get3(&entry + E_ADDRESS)
                    if address < floor
                        floor = address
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
        long need = wanted + overlays_size()
        if ready and need <= reu.size() - mklong2(base_bank, 0) {
            ; it would fit, were the REU empty
            txt.print("the reu is full of kept data")
            txt.nl()
            return false
        }
        ; the smallest REU it fits in (from 2 MB on the first 512 KB are left alone)
        uword kb = 128
        repeat 8 {
            long room = mklong2(kb >> 6, 0)
            if kb >= 2048
                room -= $080000
            if room >= need {
                txt.print("needs an reu of at least ")
                txt.print_uw(kb)
                txt.print(" kb")
                txt.nl()
                return false
            }
            kb <<= 1
        }
        txt.print("needs more memory than an reu has")
        txt.nl()
        return false
    }

    ; the catalog and the program's overlays: what lies before the scratch regions
    sub overlays_size() -> long {
        uword blocks = overlay_count() as uword + 1         ; of $1000 bytes
        return mklong(0, lsb(blocks >> 4), lsb(blocks << 4), 0)
    }

    ; The copies, for code that is written for extended memory of any kind (the
    ; containers: xstream, xrects).  They are the reu module's.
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

    ; ---- inside ----

    ; without the compiler's overlays: as their code does it (overlay_reu.asm)
    sub choose_base() -> ubyte {
        if base_choice != 255
            return base_choice
        if reu.banks <= 8
            return 0
        if signed(8)
            return 8
        if signed(0)
            return 0
        if reu.banks >= 32
            return 8
        return 0
    }

    ; is there a catalog's start in this bank?  (the header is read)
    sub signed(ubyte bank) -> bool {
        reu.fetch(&header, mklong2(bank, HEADER_AT), 16)
        return header[0] == $50 and header[1] == $38 and header[2] == $58 and header[3] == $4d and header[4] == 1
    }

    sub read_header() -> bool {
        if not signed(base_bank)
            return false
        if header[5] != base_bank
            return false
        return peekw(&header + 14) == checksum(&header, 14)
    }

    sub write_header() {
        header[0] = $50         ; "P8XM" in ASCII
        header[1] = $38
        header[2] = $58
        header[3] = $4d
        header[4] = 1           ; the version
        header[5] = base_bank
        put3(&header + 6, floor)
        ubyte i
        for i in 9 to 13
            header[i] = 0
        pokew(&header + 14, checksum(&header, 14))
        reu.stash(&header, mklong2(base_bank, HEADER_AT), 16)
    }

    ; a catalog, if there is none yet: an empty one
    sub ensure() {
        if catalog
            return
        reu.fill(mklong2(base_bank, 0), $1000, 0)
        write_header()
        catalog = true
    }

    sub entry_address(ubyte slot) -> long {
        return mklong2(base_bank, ENTRIES_AT + slot as uword * ENTRY_SIZE)
    }

    ; the entry of a slot into `entry`; false when the slot is free or its bytes are not
    ; an entry's
    sub load_entry(ubyte slot) -> bool {
        reu.fetch(&entry, entry_address(slot), ENTRY_SIZE)
        if entry[E_KIND] == FREE
            return false
        return peekw(&entry + E_CHECK) == checksum(&entry, E_CHECK)
    }

    sub store_entry(ubyte slot) {
        pokew(&entry + E_CHECK, checksum(&entry, E_CHECK))
        reu.stash(&entry, entry_address(slot), ENTRY_SIZE)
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

    sub new_entry(str name, ubyte kind, long address, long size) {
        ubyte i
        for i in 0 to ENTRY_SIZE - 1
            entry[i] = 0
        for i in 0 to NAME_SIZE - 1 {
            if name[i] == 0
                break
            entry[i] = name[i]
        }
        entry[E_KIND] = kind
        put3(&entry + E_ADDRESS, address)
        put3(&entry + E_SIZE, size)
    }

    sub region_values() {
        region_size = get3(&entry + E_SIZE)
        region_used = get3(&entry + E_USED)
        region_id = peekw(&entry + E_ID)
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

    sub get3(uword address) -> long {
        return mklong(0, @(address + 2), @(address + 1), @(address))
    }

    sub put3(uword address, long value) {
        @(address) = lsb(lsw(value))
        @(address + 1) = msb(lsw(value))
        @(address + 2) = lsb(msw(value))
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
