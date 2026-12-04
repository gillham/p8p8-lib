; Prog8 definitions for the ZX Spectrum 128 (the zxspectrum128 target of p8p8): the
; memory that the 128, the +2 and the +3 have beyond 64 KB.
;
; The machine has eight banks of 16 KB.  Bank 5 is at $4000 (the screen) and bank 2 at
; $8000, always; the one at $c000 is chosen: bank 0 when a program starts, and that
; memory belongs to the program.  Banks 1, 3, 4, 6 and 7 are the overlays' (in that
; order: %overlay 1 puts code into bank 1, %overlay 2 into bank 3, and so on to
; %overlay 5 in bank 7), and those that a program has no overlay in are free for its
; data: bank(n) brings one to $c000.
;
; A program with overlays that also keeps data in banks has two things to mind.  Code
; in an overlay cannot look at another bank: it is in that window itself.  And a
; subroutine of the main program that an overlay calls runs with the overlay's bank at
; $c000: when it chooses another, it has to put back the one that was there before it
; returns (current_bank() says which).

%option ignore_unused

zx128 {
%option no_symbol_prefixing, ignore_unused

    const uword WINDOW = $c000          ; where the chosen bank is
    const uword WINDOW_SIZE = $4000
    &ubyte BANKM = $5b5c                ; the ROM's copy of what was last written to port $7ffd

    sub bank(ubyte number) {
        ; -- brings RAM bank 0 to 7 to $c000
        ubyte @shared value = number & 7
        %asm {{
            ld  a,($5b5c)
            and  $f8
            ld  b,a
            ld  a,(_zx128__bank__value)
            or  b
            ld  bc,$7ffd
            ld  ($5b5c),a
            out  (c),a
        }}
    }

    sub current_bank() -> ubyte {
        ; -- the bank that is at $c000
        return BANKM & 7
    }

    sub shadow_screen(bool shown) {
        ; -- the picture chip shows the second screen, which is bank 7 (true), or the
        ;    usual one in bank 5 (false).  A program draws into the second screen by
        ;    bringing bank 7 to $c000; txt and zx always draw into the usual one.
        ubyte @shared value = 0
        if shown
            value = 8
        %asm {{
            ld  a,($5b5c)
            and  $f7
            ld  b,a
            ld  a,(_zx128__shadow_screen__value)
            or  b
            ld  bc,$7ffd
            ld  ($5b5c),a
            out  (c),a
        }}
    }

    sub available() -> bool {
        ; -- is this a machine with the banks (and not a 48K one, or a 128 in its 48K mode)?
        ;    It writes to the first byte of banks 0 and 1 and puts back what was there.
        ubyte was = current_bank()
        bank(1)
        ubyte one = @(WINDOW)
        bank(0)
        ubyte zero = @(WINDOW)
        @(WINDOW) = 0
        bank(1)
        @(WINDOW) = 1
        bank(0)
        bool banks = @(WINDOW) == 0
        @(WINDOW) = zero
        bank(1)
        @(WINDOW) = one
        bank(was)
        return banks
    }
}
