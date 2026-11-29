; Saved games on the Sega Genesis: a program that imports this module is a cartridge
; with 8 KB of RAM that a battery keeps when the machine is switched off (the header
; says so; a program without the import is a ROM and nothing else).
;
; The RAM is a chip of 8 bits on a bus of 16: its bytes are at the odd addresses from
; $200001, so it is read and written through these two routines and not as an array.
; Nothing clears it, not the first start either: a program keeps a mark and a
; checksum with what it saves.
;
; p8p8's own.

genesissave {
    %option no_symbol_prefixing, ignore_unused, force_output

    const uword SIZE = 8192

    %asm {{
p8_genesis_save = 1
    }}

    asmsub read(uword index @D0) -> ubyte @D0 {
        ; -- the byte at a place (0 to SIZE-1)
        %asm {{
            and.l   #$1fff,d0
            add.l   d0,d0
            movea.l d0,a0
            adda.l  #$200001,a0
            move.b  #1,$a130f1              ; (a cartridge that switches its RAM in: do so)
            moveq   #0,d0
            move.b  (a0),d0
            rts
        }}
    }

    asmsub write(uword index @D0, ubyte value @D1) {
        ; -- a byte to a place (0 to SIZE-1)
        %asm {{
            and.l   #$1fff,d0
            add.l   d0,d0
            movea.l d0,a0
            adda.l  #$200001,a0
            move.b  #1,$a130f1
            move.b  d1,(a0)
            rts
        }}
    }
}
