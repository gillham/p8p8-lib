; --- SNES: what a program with overlays has in its main bank ---
; the header's size of the ROM: 256 KB (the main bank and seven more)
p8_snes_rom_size = $08
; a call through a pointer from an overlay: the pointer is an address of the main bank
prog8_far_through
        jmp  (P8ZP_SCRATCH_W1)
