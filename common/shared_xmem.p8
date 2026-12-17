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
;       area + $0000    the catalog, $1000 bytes (smaller where the device says so)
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
    const bool OVERLAYS = p8c_build.OVERLAYS and xdev.OVERLAYS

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

    const ubyte SLOTS = xdev.SLOTS      ; (126 where the catalog has its $1000 bytes)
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

    ubyte[16] @shared header
    ubyte[32] @shared entry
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
        xdev.io_main = address
        xdev.io_at = at
        xdev.io_count = count
        xdev.io_stash()
    }

    sub fetch(uword address, long at, uword count) {
        xdev.io_main = address
        xdev.io_at = at
        xdev.io_count = count
        xdev.io_fetch()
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

    ; ---- the catalog: in assembly (6502), for its size ----
    ;
    ; The header and one entry at a time are in `header` and `entry`; the device copies
    ; them (xdev.io_fetch, xdev.io_stash: main address, place and count in xdev.io_main,
    ; io_at, io_count).  A checksum is $a55a plus the bytes before it.

    ubyte @shared c_slot
    ubyte @shared c_count
    ubyte @shared c_low
    uword @shared c_name

    ; is there a catalog's start at this page?  (the header is read)
    asmsub signed(uword page @AY) clobbers(X, Y) -> bool @A {
        %asm {{
            jsr  p8s_write_header._header_at
            jsr  p8b_xdev.p8s_io_fetch
            ldx  #4
-           lda  p8v_header,x
            cmp  p8s_write_header._magic,x
            bne  +
            dex
            bpl  -
            lda  #1
            rts
+           lda  #0
            rts
        }}
    }

    asmsub read_header() clobbers(X, Y) -> bool @A {
        %asm {{
            lda  p8v_base_page
            ldy  p8v_base_page+1
            jsr  p8s_signed
            beq  _no
            lda  p8v_header+5
            cmp  p8v_base_bank
            bne  _no
            jsr  p8s_write_header._use_header
            ldy  #p8c_H_CHECK
            jsr  p8s_store_entry._check
            bne  _no
            lda  #1
            rts
_no         lda  #0
            rts
        }}
    }

    asmsub write_header() clobbers(A, X, Y) {
        %asm {{
            ldx  #13
            lda  #0
-           sta  p8v_header,x
            dex
            cpx  #4
            bne  -
-           lda  _magic,x
            sta  p8v_header,x
            dex
            bpl  -
            lda  p8v_base_bank
            sta  p8v_header+5
            lda  p8v_floor_page
            sta  p8v_header+p8c_H_FLOOR+1
            lda  p8v_floor_page+1
            sta  p8v_header+p8c_H_FLOOR+2
            jsr  _use_header
            ldy  #p8c_H_CHECK
            jsr  p8s_store_entry._sign
            lda  p8v_base_page
            ldy  p8v_base_page+1
            jsr  _header_at
            jmp  p8b_xdev.p8s_io_stash
_magic      .byte  $50, $38, $58, $4d, 1        ; "P8XM" in ASCII, and the version
            ; the header of the area that starts at page AY: where it is, for the device
_header_at  sta  p8b_xdev.p8v_io_at+1
            sty  p8b_xdev.p8v_io_at+2
            lda  #p8c_HEADER_AT
            sta  p8b_xdev.p8v_io_at
            lda  #0
            sta  p8b_xdev.p8v_io_at+3
            ; `header` is what is copied, and summed
_use_header lda  #<p8v_header
            ldy  #>p8v_header
            ldx  #16
_use        sta  P8ZP_SCRATCH_W1
            sty  P8ZP_SCRATCH_W1+1
            sta  p8b_xdev.p8v_io_main
            sty  p8b_xdev.p8v_io_main+1
            stx  p8b_xdev.p8v_io_count
            ldx  #0
            stx  p8b_xdev.p8v_io_count+1
            rts
        }}
    }

    ; a catalog, if there is none yet: an empty one
    asmsub ensure() clobbers(A, X, Y) {
        %asm {{
            lda  p8v_catalog
            bne  +
            ldx  #p8c_ENTRY_SIZE-1
-           sta  p8v_entry,x
            dex
            bpl  -
            lda  #p8c_SLOTS-1
            sta  p8v_c_slot
-           lda  p8v_c_slot
            jsr  p8s_store_entry._entry_at
            jsr  p8b_xdev.p8s_io_stash
            dec  p8v_c_slot
            bpl  -
            jsr  p8s_write_header
            lda  #1
            sta  p8v_catalog
+           rts
        }}
    }

    ; the entry of a slot into `entry`; false when the slot is free or its bytes are not
    ; an entry's
    asmsub load_entry(ubyte slot @A) clobbers(X, Y) -> bool @A {
        %asm {{
            jsr  p8s_store_entry._entry_at
            jsr  p8b_xdev.p8s_io_fetch
            lda  p8v_entry+p8c_E_KIND
            beq  +
            jsr  p8s_store_entry._use_entry
            ldy  #p8c_E_CHECK
            jsr  p8s_store_entry._check
            bne  _no
            lda  #1
+           rts
_no         lda  #0
            rts
        }}
    }

    asmsub store_entry(ubyte slot @A) clobbers(A, X, Y) {
        %asm {{
            pha
            jsr  _use_entry
            ldy  #p8c_E_CHECK
            jsr  _sign
            pla
            jsr  _entry_at
            jmp  p8b_xdev.p8s_io_stash
            ; the entry of slot A: where it is (ENTRIES_AT + slot * 32 from the area's
            ; start), for the device
_entry_at   ldx  #0
            stx  p8v_c_low
            ldy  #5
-           asl  a
            rol  p8v_c_low
            dey
            bne  -
            clc
            adc  #p8c_ENTRIES_AT
            sta  p8b_xdev.p8v_io_at
            lda  p8v_c_low
            adc  p8v_base_page
            sta  p8b_xdev.p8v_io_at+1
            lda  p8v_base_page+1
            adc  #0
            sta  p8b_xdev.p8v_io_at+2
            sty  p8b_xdev.p8v_io_at+3
            ; `entry` is what is copied, and summed
_use_entry  lda  #<p8v_entry
            ldy  #>p8v_entry
            ldx  #p8c_ENTRY_SIZE
            jmp  p8s_write_header._use
            ; the checksum of the Y bytes at P8ZP_SCRATCH_W1: A low, X high; Y as it was
_sum        sty  p8v_c_count
            lda  #$5a
            ldx  #$a5
-           dey
            clc
            adc  (P8ZP_SCRATCH_W1),y
            bcc  +
            inx
+           cpy  #0
            bne  -
            ldy  p8v_c_count
            rts
            ; the same, written behind the bytes
_sign       jsr  _sum
            sta  (P8ZP_SCRATCH_W1),y
            iny
            txa
            sta  (P8ZP_SCRATCH_W1),y
            rts
            ; the same, compared with what is behind the bytes: Z set when it is that
_check      jsr  _sum
            cmp  (P8ZP_SCRATCH_W1),y
            bne  +
            iny
            txa
            cmp  (P8ZP_SCRATCH_W1),y
+           rts
        }}
    }

    ; The slot of the region of this name, with its entry in `entry`; 255 when there is
    ; none.  free_slot is then a slot that is free (255: the catalog is full).  Slot 0
    ; is the overlays'.
    asmsub lookup(str name @AY) clobbers(X, Y) -> ubyte @A {
        %asm {{
            sta  p8v_c_name
            sty  p8v_c_name+1
            lda  #255
            sta  p8v_free_slot
            lda  #1
            sta  p8v_c_slot
_slot       lda  p8v_c_slot
            jsr  p8s_load_entry
            beq  _free
            lda  p8v_c_name
            sta  P8ZP_SCRATCH_W1
            lda  p8v_c_name+1
            sta  P8ZP_SCRATCH_W1+1
            ldy  #0
-           lda  (P8ZP_SCRATCH_W1),y
            cmp  p8v_entry,y
            bne  _next
            tax
            beq  _found
            iny
            cpy  #p8c_NAME_SIZE
            bne  -
_found      lda  p8v_c_slot
            rts
_free       lda  p8v_free_slot
            cmp  #255
            bne  _next
            lda  p8v_c_slot
            sta  p8v_free_slot
_next       inc  p8v_c_slot
            lda  p8v_c_slot
            cmp  #p8c_SLOTS
            bne  _slot
            lda  #255
            rts
        }}
    }

    ; (an address and a size are whole pages: their lowest and highest bytes are 0)
    asmsub new_entry(str name @AY, ubyte kind @X, uword where @R0, uword pages @R1) clobbers(A, X, Y) {
        %asm {{
            sta  P8ZP_SCRATCH_W1
            sty  P8ZP_SCRATCH_W1+1
            lda  #0
            ldy  #p8c_ENTRY_SIZE-1
-           sta  p8v_entry,y
            dey
            bpl  -
            iny
-           lda  (P8ZP_SCRATCH_W1),y
            beq  +
            sta  p8v_entry,y
            iny
            cpy  #p8c_NAME_SIZE
            bne  -
+           stx  p8v_entry+p8c_E_KIND
            lda  cx16.r0
            sta  p8v_entry+p8c_E_ADDRESS+1
            lda  cx16.r0+1
            sta  p8v_entry+p8c_E_ADDRESS+2
            lda  cx16.r1
            sta  p8v_entry+p8c_E_SIZE+1
            lda  cx16.r1+1
            sta  p8v_entry+p8c_E_SIZE+2
            rts
        }}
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
    asmsub drop_scratch() clobbers(A, X, Y) {
        %asm {{
            lda  #1
            sta  p8v_c_slot
-           lda  p8v_c_slot
            jsr  p8s_load_entry
            beq  +
            lda  p8v_entry+p8c_E_KIND
            cmp  #p8c_SCRATCH
            bne  +
            lda  #p8c_FREE
            sta  p8v_entry+p8c_E_KIND
            lda  p8v_c_slot
            jsr  p8s_store_entry
+           inc  p8v_c_slot
            lda  p8v_c_slot
            cmp  #p8c_SLOTS
            bne  -
            rts
        }}
    }
}
