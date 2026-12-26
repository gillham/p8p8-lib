; The Foenix F256's RAM beyond the program's 64 KB as the extended memory of xmem
; (block xdev).  See shared_xmem.p8 for what uses it.
;
; The machine's RAM is in blocks of 8 KB, which the MMU puts into the eight slots of the
; 64 KB that the CPU sees.  A program has blocks 0 to 5 at $0000-$bfff, and the kernel
; has blocks 6 and 7.  Every F256 has 512 KB, blocks $00 to $3f: xmem's area is blocks
; $08 to $3f there, 448 KB.  A machine with 2 MB (an F256K2 or a Jr.Jr.) whose core
; reaches all of it through the MMU has blocks up to $ff, and the area ends before $fa,
; 1936 KB: the kernel's monitor has the last six for itself.  That takes a 2x core from
; 02020109 on (October 2026); setup() tries whether the MMU takes it.
;
; A block's number here is its place in the RAM, the address divided by 8192.  (The MMU
; has the blocks above $3f under numbers of 10 bits, $100 to $33f; window() puts the two
; upper bits where they belong.)
; A program's overlays are in the first of those blocks (overlay n is block 7+n), and the
; area begins after the highest one: so programs that share kept regions have the same
; number of overlays, or set first_block.
;
; An address of xmem is the address in the RAM itself: block $08 begins at $010000.
; It is what the machine's own devices take for an address too (the DMA controller,
; and VICKY for a bitmap, a tile map or a sprite's pixels), and what farmem takes.
;
; Copies go through a window, the slot at $a000-$bfff: the block is put there, the bytes
; are moved, and the block that was there before is put back.  So a program that uses
; xmem ends below $a000 (the assembler says so when it does not), and the main memory
; end of a copy is not in $a000-$bfff.  map() puts the block there and leaves it:
; xdev.window(5) is the program's own memory again.
;
; A program that uses RAM beyond its 64 KB by itself too (for a bitmap at an address it
; chose) sets first_block and end_block before xmem.init(), or asks xmem for a region
; and uses that.

%import syslib
%import textio

xdev {
    %option ignore_unused

    const bool ALWAYS = true            ; every F256 has the memory
    const bool MAPPED = true            ; a block can be used where it is
    const bool OVERLAYS = true          ; overlays can be kept in it
    const ubyte SLOTS = 126             ; the catalog is $1000 bytes: its head and 126 entries

    const uword WINDOW = $a000
    const uword BLOCK_SIZE = $2000
    const ubyte OWN_BLOCK = 5           ; what a program has at the window when it starts

    ubyte first_block = 0               ; the area: from this block (0: the first that is
                                        ;   not an overlay's, $08 without overlays)
    ubyte end_block = 0                 ;   up to before this one; 0: all the machine has
    bool wide                           ; the machine has 2 MB and block numbers of 10 bits
    bool known = false

    const ubyte END_512K = $40
    const ubyte END_2M = $fa            ; (the monitor's blocks are $fa to $ff)

    ; what the machine has: for xmem.init(), and for whoever uses window() without it
    sub setup() {
        if not known {
            known = true
            wide = false
            ; (a Jr.Jr. or a K2 has 2 MB; a core that does not have the upper bits of a
            ; block's number does not keep them)
            if f256.is_2x() and f256.machine() >= f256.MACHINE_JR2
                wide = takes_upper_bits()
            if end_block == 0 {
                end_block = END_512K
                if wide
                    end_block = END_2M
            }
        }
    }

    asmsub takes_upper_bits() -> bool @A {
        ; -- true when slot 5's two upper bits (bits 3 and 2 of $0003, in the table in use)
        ;    can be set and read back; they are left as they were
        %asm {{
            php
            sei
            lda  f256.mem_ctrl
            pha
            and  #3
            sta  P8ZP_SCRATCH_B1
            asl  a
            asl  a
            asl  a
            asl  a
            ora  P8ZP_SCRATCH_B1
            ora  #$80
            sta  f256.mem_ctrl
            ldx  $03
            txa
            eor  #%00001100
            sta  $03
            cmp  $03
            php
            stx  $03
            plp
            beq  +
            pla
            sta  f256.mem_ctrl
            plp
            lda  #0
            rts
+           pla
            sta  f256.mem_ctrl
            plp
            lda  #1
            rts
        }}
    }

    sub detect() -> bool {
        setup()
        if first_block == 0
            first_block = $08 + overlay_count()
        return first_block < end_block
    }

    ; the highest number of an overlay of the program; 0: it has none
    asmsub overlay_count() -> ubyte @A {
        %asm {{
            lda  #p8_overlay_count
            rts
        }}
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

    ; the block of an address, and where in the window it is
    sub block_of(long at) -> ubyte {
        return (lsb(msw(at)) << 3) | (msb(lsw(at)) >> 5)
    }

    sub window_of(long at) -> uword {
        return WINDOW + (lsw(at) & (BLOCK_SIZE - 1))
    }

    asmsub window(ubyte block @A) clobbers(X, Y) -> ubyte @A {
        ; -- the block is at $a000-$bfff from now on; returns the one that was there
        ;    (in the table of blocks that is in use: the kernel runs a program in the
        ;    fourth, and has its own)
        %asm {{
            .cerror prog8_program_end > $a000, "a program that uses xmem must end below $a000: the window is there"
            tax
            lda  f256.mem_ctrl
            pha
            and  #3
            sta  P8ZP_SCRATCH_B1
            asl  a
            asl  a
            asl  a
            asl  a
            ora  P8ZP_SCRATCH_B1
            ora  #$80               ; the table in use is the one that is edited
            sta  f256.mem_ctrl
            lda  p8v_wide
            bne  _wide
            ldy  $0d                ; (slot 5)
            stx  $0d
            pla
            sta  f256.mem_ctrl
            tya
            rts
_wide       ; the block's two upper bits are bits 3 and 2 of $0003 (slot 5's)
            lda  $03
            asl  a
            asl  a
            asl  a
            asl  a
            and  #%11000000
            sta  P8ZP_SCRATCH_B1
            lda  $0d
            and  #%00111111
            ora  P8ZP_SCRATCH_B1
            tay                     ; the block that was there
            txa
            and  #%00111111
            sta  $0d
            txa
            lsr  a
            lsr  a
            lsr  a
            lsr  a
            and  #%00001100
            sta  P8ZP_SCRATCH_B1
            lda  $03
            and  #%11110011
            ora  P8ZP_SCRATCH_B1
            sta  $03
            pla
            sta  f256.mem_ctrl
            tya
            rts
        }}
    }

    sub stash(uword address, long at, uword count) {
        ubyte chosen = window(block_of(at))
        while count != 0 {
            uword piece = map_room(at)
            if piece > count
                piece = count
            void window(block_of(at))
            sys.memcopy(address, window_of(at), piece)
            address += piece
            at += piece
            count -= piece
        }
        void window(chosen)
    }

    sub fetch(uword address, long at, uword count) {
        ubyte chosen = window(block_of(at))
        while count != 0 {
            uword piece = map_room(at)
            if piece > count
                piece = count
            void window(block_of(at))
            sys.memcopy(window_of(at), address, piece)
            address += piece
            at += piece
            count -= piece
        }
        void window(chosen)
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
        ubyte chosen = window(block_of(at))
        while count > 0 {
            uword piece = map_room(at)
            if count < piece
                piece = lsw(count)
            void window(block_of(at))
            sys.memset(window_of(at), piece, value)
            at += piece
            count -= piece
        }
        void window(chosen)
    }

    ; the byte at `at`, where it is: its block is in the window and stays there
    sub map(long at) -> uword {
        void window(block_of(at))
        return window_of(at)
    }

    ; how many bytes from there on are in the same block
    sub map_room(long at) -> uword {
        return BLOCK_SIZE - (lsw(at) & (BLOCK_SIZE - 1))
    }

    ; Where something in an overlay is in the RAM: what a program has at `address` while
    ; overlay n's code runs (its code, and binary data that is there with it), as the
    ; address that the video chip and the copying routines take.  Overlay n is RAM
    ; block 7+n, at $a000 while it runs.
    sub overlay_address(ubyte overlay, uword address) -> long {
        long block = overlay + 7
        return (block << 13) + (address - WINDOW)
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
