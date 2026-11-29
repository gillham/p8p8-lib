; Saved games on the SNES: a program that imports this module is a cartridge with 2 KB
; of RAM that a battery keeps when the machine is switched off (the header says so; a
; program without the import is a ROM and nothing else, and an emulator writes no
; file for it).
;
; snessave.ram is the first 256 bytes as an array; all of it is reached by far
; addresses from snessave.ADDRESS.  Nothing clears it, not the first start either: a
; program keeps a mark and a checksum with what it saves.
;
; p8p8's own.

snessave {
    %option no_symbol_prefixing, ignore_unused, force_output

    const long ADDRESS = $700000
    const uword SIZE = 2048
    &ubyte[256] ram = $700000

    %asm {{
p8_snes_cart_type = $02
p8_snes_ram_size = $01
    }}
}
