; --- F256 with flat memory: what a program with overlays has in its main bank ---
; a call through a pointer from an overlay: the pointer is an address of the main bank
prog8_far_through
        jmp  (P8ZP_SCRATCH_W1)
