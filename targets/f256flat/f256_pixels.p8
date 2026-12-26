; Bytes of the Foenix F256's RAM beyond the program's 64 KB, one at a time and in runs:
; what the graphics modules draw with.  An address is a long, the address in the RAM.
; This is the f256flat target's: the RAM is at its 24-bit addresses, so a byte is read
; and written where it is, and a run is the 65816's block move (farmem).

%import farmem

f256_pixels {
    %option ignore_unused

    sub start() {
    }

    sub set(long at, ubyte value) {
        @(at) = value
    }

    sub get(long at) -> ubyte {
        return @(at)
    }

    ; count bytes of the value from there on
    sub fill(long at, uword count, ubyte value) {
        farmem.fill(at, count, value)
    }

    ; count bytes of the program's memory to there, and back
    sub put(uword source, long at, uword count) {
        farmem.copy(source, at, count)
    }

    sub take(uword target, long at, uword count) {
        farmem.copy(at, target, count)
    }

    sub done() {
    }
}
