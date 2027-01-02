; Extended memory by name, on Slate: RAM banks that the program asks the system for,
; through the "far memory" routines of the runtime library in the system's ROM.
;
; The same routines as on the other machines (common/shared_xmem.p8, whose words about
; regions hold here), with these differences:
;   - all programs share the machine's RAM banks, and what a program has is free again
;     when it ends: nothing is kept.  keep() fails and find() finds nothing.
;   - there is no catalog, and a name is not looked at: every reserve() is a new region.
;   - the memory is asked for when a region is reserved, so free() says what the machine
;     has left now, which another program can take at any time.  Only reserve() is sure.
;   - new memory contains anything, not zeros.
;   - memory cannot be used where it is (MAPPED is false): there are only copies.
;
; A program that imports this needs Slate's system version 23, which the library's start
; code puts in the program's header.  The routines are part of the runtime library's
; draft (docs/SLATE.md): init() is false in a ROM with another draft.

%import textio
%import p8c_build

xmem {
    %option ignore_unused

    const bool AVAILABLE = true
    const bool OVERLAYS = false         ; (a program's banks are not in this memory)
    const bool ALWAYS = true            ; every machine with Slate has RAM banks
    const bool MAPPED = false

    %asm {{
needs_system = 23
    }}

    bool ready = false      ; init() was called, and the ROM has the routines
    bool catalog = false
    bool failed             ; something that was asked for was not there
    bool found = false
    ubyte base_bank = 0
    ubyte base_choice = 255

    ; in pieces of 256 bytes:
    uword base_page = 0
    uword next_page = 1     ; where the next region goes (not at 0, which means "none")
    uword floor_page = 0
    uword wanted_pages = 0  ; how much was asked for in all

    long region_size = 0
    long region_used = 0
    uword region_id = 0

    ; Takes nothing yet.  False in a ROM whose runtime library is another draft.
    ; Called again, it gives back what the program had.
    sub init() -> bool {
        if ready
            void xdev.resize(0)
        failed = false
        found = false
        wanted_pages = 0
        next_page = 1
        ready = xdev.begin()
        return ready
    }

    sub present() -> bool {
        return ready
    }

    ; the RAM banks of the machine, all programs' together
    sub size_kb() -> uword {
        xdev.banks()
        return xdev.total * 8
    }

    ; what the machine has left now, for any program
    sub free() -> long {
        if not ready
            return 0
        xdev.banks()
        return ((xdev.total - xdev.used) as long) << 13
    }

    ; A region for this run.  Returns its address, or 0 when there is no room: then
    ; `failed` is set, and require() says what the program needs.
    sub reserve(str name, long size) -> long {
        found = false
        uword pages = pages_of(size)
        if pages == 0 {
            failed = true
            return 0
        }
        want(pages)
        if ready and pages <= $ffff - next_page {
            if xdev.resize(next_page + pages) {
                uword where = next_page
                next_page += pages
                region_size = long_of(pages)
                region_used = 0
                region_id = 0
                return long_of(where)
            }
        }
        failed = true
        return 0
    }

    ; (nothing stays when a program ends)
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

    ; Was everything there that was asked for?  If not, says what the program needs and
    ; returns false.
    sub require() -> bool {
        if ready and not failed
            return true
        if ready {
            txt.print("needs ")
            txt.print_uw(wanted_pages / 4 + 1)
            txt.print(" KB of RAM banks, and they are not free")
        }
        else
            txt.print("this system has no far memory")
        txt.nl()
        return false
    }

    ; The copies between the program's memory and an address of the extended memory.
    ; Nothing is copied when not all of it is inside what the program reserved.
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

    ; rectangles: height rows of width bytes, stride apart in the program's memory
    sub stash_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
        xdev.stash_rect(address, width, height, stride, at)
    }

    sub fetch_rect(uword address, ubyte width, ubyte height, uword stride, long at) {
        xdev.fetch_rect(address, width, height, stride, at)
    }

    sub fill(long at, long count, ubyte value) {
        xdev.fill(at, count, value)
    }

    sub map(long at) -> uword {
        return 0
    }

    sub map_room(long at) -> uword {
        return 0
    }

    sub pages_of(long size) -> uword {
        if size <= 0 or size > $ffff00
            return 0
        return ((size + 255) >> 8) as uword
    }

    sub long_of(uword pages) -> long {
        return (pages as long) << 8
    }

    sub want(uword pages) {
        if pages > $ffff - wanted_pages
            wanted_pages = $ffff
        else
            wanted_pages += pages
    }
}

; (the machine behind it: Slate's far memory, one area of up to MAX_BANKS RAM banks)
xdev {
    %option ignore_unused

    const bool ALWAYS = true
    const bool MAPPED = false
    const bool OVERLAYS = false
    const ubyte MAX_BANKS = 64          ; 512 KB: what a machine with 512 KB has in all

    ; the area, as the routines want it: 4 bytes and one for each bank it may have.  It
    ; is among the program's variables, which a program of several banks has in low
    ; memory, where the routines see it whichever bank is chosen.
    ubyte[4 + MAX_BANKS] @shared area
    uword @shared total     ; banks(): the machine's RAM banks
    uword @shared used      ; and those that programs have

    uword @shared io_main
    long @shared io_at
    uword @shared io_count

    ; an empty area; false if the ROM's runtime library is not the draft this was built for
    asmsub begin() clobbers(X, Y) -> bool @A {
        %asm {{
            rep  #$30
            .al
            .xl
            jsr  RT_VERSION
            cmp  #RT_DRAFT
            bne  _other
            ldx  #p8v_area
            lda  #p8c_MAX_BANKS
            jsr  RT_FAR_INIT
            sep  #$30
            .as
            .xs
            lda  #1
            rts
_other      sep  #$30
            lda  #0
            rts
        }}
    }

    ; the area is this many pieces of 256 bytes, with what it had; false: no room, and
    ; it is as it was
    asmsub resize(uword pages @AY) clobbers(X, Y) -> bool @A {
        %asm {{
            stz  P8ZP_SCRATCH_W1
            sta  P8ZP_SCRATCH_W1+1
            sty  P8ZP_SCRATCH_W2
            stz  P8ZP_SCRATCH_W2+1
            rep  #$30
            .al
            .xl
            lda  P8ZP_SCRATCH_W1
            ldy  P8ZP_SCRATCH_W2
            ldx  #p8v_area
            jsr  RT_FAR_RESIZE
            sep  #$30
            .as
            .xs
            lda  #0
            rol  a
            eor  #1
            rts
        }}
    }

    asmsub banks() clobbers(A, X, Y) {
        %asm {{
            rep  #$30
            .al
            .xl
            lda  #$ffff                 ; INFO_SYSTEM
            ldx  #$14                   ; INFO
            cop  #0
            lda  $00
            sta  p8v_total
            lda  $02
            sta  p8v_used
            sep  #$30
            .as
            .xs
            rts
        }}
    }

    asmsub io_fetch() clobbers(A, X, Y) {
        %asm {{
            rep  #$30
            .al
            .xl
            lda  p8v_io_count
            beq  +
            sta  $02
            lda  p8v_io_main
            sta  $00
            lda  p8v_io_at
            ldy  p8v_io_at+2
            ldx  #p8v_area
            jsr  RT_FAR_GET
+           sep  #$30
            .as
            .xs
            rts
        }}
    }

    asmsub io_stash() clobbers(A, X, Y) {
        %asm {{
            rep  #$30
            .al
            .xl
            lda  p8v_io_count
            beq  +
            sta  $02
            lda  p8v_io_main
            sta  $00
            lda  p8v_io_at
            ldy  p8v_io_at+2
            ldx  #p8v_area
            jsr  RT_FAR_PUT
+           sep  #$30
            .as
            .xs
            rts
        }}
    }

    sub stash(uword address, long at, uword count) {
        io_main = address
        io_at = at
        io_count = count
        io_stash()
    }

    sub fetch(uword address, long at, uword count) {
        io_main = address
        io_at = at
        io_count = count
        io_fetch()
    }

    sub fill(long at, long count, ubyte value) {
        long @shared fill_at = at
        long @shared fill_count = count
        uword @shared fill_value = value
        if count <= 0
            return
        %asm {{
            rep  #$30
            .al
            .xl
            lda  p8v_fill_value
            sta  $00
            lda  p8v_fill_count
            sta  $02
            lda  p8v_fill_count+2
            sta  $04
            lda  p8v_fill_at
            ldy  p8v_fill_at+2
            ldx  #p8b_xdev.p8v_area
            jsr  RT_FAR_FILL
            sep  #$30
            .as
            .xs
        }}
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

    sub map(long at) -> uword {
        return 0
    }

    ; the most the area can have, in pieces of 256 bytes
    sub pages() -> uword {
        return MAX_BANKS * $0020
    }
}
