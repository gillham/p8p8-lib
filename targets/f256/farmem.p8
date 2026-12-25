; Copying and filling memory anywhere in the Foenix F256's RAM, with its DMA controller.
; An address is a long: the address in the RAM itself, as xmem has it and as the
; machine's devices take it ($010000 is the first byte beyond the program's 64 KB; a
; machine with 2 MB has addresses up to $1fffff).  The program's own memory is at its
; own addresses, $0000-$bfff, while it has the blocks it started with there; what is at
; $c000 and above (the I/O, the kernel) is not RAM that this can reach.
;
; The controller works in the display's vertical blank and stops the CPU meanwhile: a
; copy waits for the next one, up to a frame.  So one large copy is fast and many small
; ones are not.

%import syslib
%import xmem_device

farmem {
    %option ignore_unused

    ubyte[256] between      ; (for blocks that overlap closely, and for the CPU's copies)

    ; Copy count bytes.  The two blocks may overlap.
    ;
    ; A machine with 2 MB moves two bytes at a time, and gets it wrong when one address is
    ; even and the other odd (seen on an F256K2 with the 2x core).  Such a copy is the
    ; CPU's on every machine: through the slot at $a000, 256 bytes at a time, which takes
    ; some 40 ms for a kilobyte at 6 MHz and needs the program to end below $a000.
    sub copy(long source, long target, uword count) {
        if count == 0
            return
        bool backward = target > source and target - source < count
        uword piece
        if (lsb(lsw(source)) ^ lsb(lsw(target))) & 1 != 0 {
            xdev.setup()
            ubyte own = xdev.window(xdev.OWN_BLOCK)
            while count != 0 {
                piece = 256
                if piece > count
                    piece = count
                count -= piece
                if backward {
                    xdev.fetch(&between, source + count, piece)
                    xdev.stash(&between, target + count, piece)
                }
                else {
                    xdev.fetch(&between, source, piece)
                    xdev.stash(&between, target, piece)
                    source += piece
                    target += piece
                }
            }
            void xdev.window(own)
        }
        else if backward {
            ; the end first, in pieces that do not overlap, or the copy would run over
            ; what is still to be copied
            piece = lsw(target - source)
            bool direct = piece >= 255
            if not direct
                piece = 255
            ; (the piece in between at an address that is even or odd as the block's)
            uword middle = &between
            if (lsb(middle) ^ lsb(lsw(source))) & 1 != 0
                middle++
            while count != 0 {
                if piece > count
                    piece = count
                count -= piece
                if direct
                    run(source + count, target + count, piece)
                else {
                    run(source + count, middle, piece)
                    run(middle, target + count, piece)
                }
            }
        }
        else
            run(source, target, count)
    }

    ; Set count bytes to the value.
    sub fill(long target, uword count, ubyte value) {
        if count == 0
            return
        ubyte io = f256.io_ctrl
        f256.io_ctrl = io & %11111000           ; I/O page 0
        @($df00) = %00000101                    ; enabled, fill
        @($df01) = value
        place($df08, target)
        pokew($df0c, count)
        @($df0e) = 0
        go(%00000101)
        f256.io_ctrl = io
    }

    ; one copy, from the start of the block on (the controller's own direction)
    sub run(long source, long target, uword count) {
        ubyte io = f256.io_ctrl
        f256.io_ctrl = io & %11111000
        @($df00) = %00000001                    ; enabled
        place($df04, source)
        place($df08, target)
        pokew($df0c, count)
        @($df0e) = 0
        go(%00000001)
        f256.io_ctrl = io
    }

    sub place(uword register, long address) {
        pokew(register, lsw(address))
        @(register + 2) = lsb(msw(address))
    }

    sub go(ubyte mode) {
        @($df00) = mode | $80                   ; start
        while @($df01) & $80 != 0 {             ; busy
        }
        @($df00) = 0
    }
}
