;
; --- SNES startup ---
;
; What p8c writes before this: "* = $8000" and the label prog8_program_start.
; The ROM is the 32 KB from $8000 to $ffff of bank 0 (a "LoROM" cartridge): its header
; is at $ffc0 and the vectors follow it.

        .weak
p8_snes_rom_size = $05          ; (overlay_far.asm says 256 KB in a program with overlays)
snessave .block                 ; (the module snessave, where it is imported, is this block
p8_snes_cart_type = $00         ;  instead: a ROM with 2 KB of RAM that a battery keeps)
p8_snes_ram_size = $00
        .bend
p8b_snesheader .block           ; (a program's block "snesheader" with title = "..." is this
title = "P8P8 PROGRAM"          ;  block instead: the game's name, 21 characters at most)
        .bend
        .endweak

*       = $ffb0
        .fill 16, 0             ; (maker and game code: not used by a header of this kind)
        .cerror len(p8b_snesheader.title) > 21, "the title in the block snesheader is longer than 21 characters"
        .text p8b_snesheader.title      ; the title: 21 characters
        .fill 21 - len(p8b_snesheader.title), ' '
        .byte $30               ; LoROM, the fast ROM timing
        .byte snessave.p8_snes_cart_type ; a ROM, with RAM that a battery keeps where snessave is imported
        .byte p8_snes_rom_size  ; 32 KB, or 256 KB with overlays
        .byte snessave.p8_snes_ram_size  ; none, or 2 KB
        .byte $01               ; North America (a 60 Hz machine)
        .byte $00, $00          ; developer, version
        .word $ffff, $0000      ; the checksum's complement and the checksum: p8c fills them in
        ; the vectors of native mode: cop, brk, abort, nmi, -, irq
        .word 0, 0, p8_snes_rti, p8_snes_rti, p8_snes_rti, p8_snes_nmi, 0, p8_snes_rti
        ; the vectors of emulation mode: cop, -, abort, nmi, reset, irq
        .word 0, 0, p8_snes_rti, 0, p8_snes_rti, p8_snes_nmi_emulation, p8_snes_reset, p8_snes_rti

*       = prog8_program_start
; The first byte of every bank is an rtl: a call that came from another bank returns
; through it (far_macros.asm).  The reset's vector points behind it.
        rtl
; the machine's reset comes here, in emulation mode
p8_snes_reset
        sei
        clc
        xce                     ; native mode, for good
        ; The ROM is in the machine's memory twice: in banks $00 on, where the
        ; processor reads it at the speed of slow ROMs, and in banks $80 on, where it
        ; reads a third faster once it is told to.  The vectors are bank $00's; the
        ; program runs in bank $80, and its overlays in the banks after that.
        jml  $800000 | p8_snes_fast
p8_snes_nmi
        jml  $800000 | p8_sys_startup.init_system._nmi
p8_snes_fast
        lda  #1
        sta  $420d              ; fast
        rep  #$38               ; 16-bit registers for a moment, no decimal mode
        .al
        .xl
        ldx  #$01ff
        txs                     ; the stack is page 1, as 6502 code expects
        lda  #0
        tcd                     ; the direct page is the zero page
        sep  #$30
        .as
        .xs
        phk
        plb                     ; the data bank is the program's ($80: the same RAM and registers as in 0)
        lda  #$8f
        sta  $2100              ; nothing is shown
        stz  $4200              ; no NMI, the controllers are not read
        ; the picture chip's registers have no known value after a reset
        ldx  #$01
-       stz  $2100,x            ; $2101-$210c
        inx
        cpx  #$0d
        bne  -
-       stz  $2100,x            ; $210d-$2114, the scroll registers: two writes each
        stz  $2100,x
        inx
        cpx  #$15
        bne  -
        lda  #$80
        sta  $2115
        stz  $2116
        stz  $2117
        stz  $211a
        stz  $211b
        lda  #1
        sta  $211b
        stz  $211c
        stz  $211c
        stz  $211d
        stz  $211d
        stz  $211e
        sta  $211e
        stz  $211f
        stz  $211f
        stz  $2120
        stz  $2120
        stz  $2121
        ldx  #$23
-       stz  $2100,x            ; $2123-$2133
        inx
        cpx  #$34
        bne  -
        lda  #$30
        sta  $2130
        lda  #$e0
        sta  $2132
        lda  #$ff
        sta  $4201
        ldx  #$02
-       stz  $4200,x            ; $4202-$420c ($420d is the ROM's speed, set above)
        inx
        cpx  #$0d
        bne  -
        ; the first 8 KB of RAM are emptied (nothing is on the stack yet)
        rep  #$10
        .xl
        ldx  #$1fff
-       stz  $0000,x
        dex
        bpl  -
        sep  #$10
        .xs
        jsr  p8_sys_startup.init_system
        jsr  p8_sys_startup.init_system_phase2
        jsr  p8b_main.p8s_start
        lda  #0
        jmp  p8_sys_startup.cleanup_at_exit

p8_snes_nmi_emulation
        ; (a vertical blank in the few instructions in which a program that ends is in
        ; emulation mode)
        bit  $4210
p8_snes_rti
        rti
