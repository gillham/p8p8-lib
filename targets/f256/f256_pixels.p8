; Bytes of the Foenix F256's RAM beyond the program's 64 KB, one at a time and in runs:
; what the graphics modules draw with.  An address is a long, the address in the RAM.
; This is the f256 target's: the byte's block is put into the MMU's slot at $a000 (xmem's
; window, see xmem_device.p8), where it stays until another is; so a program that draws
; ends below $a000.  (The target f256flat has the same names on the RAM's own addresses.)

%import xmem_device

f256_pixels {
    %option ignore_unused

    sub start() {
        xdev.setup()
    }

    sub set(long at, ubyte value) {
        @(xdev.map(at)) = value
    }

    sub get(long at) -> ubyte {
        return @(xdev.map(at))
    }

    ; count bytes of the value from there on
    sub fill(long at, uword count, ubyte value) {
        xdev.fill(at, count, value)
    }

    ; count bytes of the program's memory to there, and back
    sub put(uword source, long at, uword count) {
        xdev.stash(source, at, count)
    }

    sub take(uword target, long at, uword count) {
        xdev.fetch(target, at, count)
    }

    ; the program's own block at $a000 again
    sub done() {
        void xdev.window(xdev.OWN_BLOCK)
    }
}
