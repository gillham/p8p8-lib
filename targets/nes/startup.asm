;
; --- NES startup ---
;
; What p8c writes before this: "* = $8000" and the label prog8_program_start.
; The file that 64tass writes begins at the lowest address that has something: the
; iNES header is put right below the program, so that it is the file's first 16 bytes.

; the vectors, at the end of the ROM
*       = $fffa
        .word p8_sys_startup.init_system._nmi
        .word prog8_program_start
        .word p8_sys_startup.init_system._irq

; the iNES header: 2 * 16 KB of program, no CHR ROM (the cartridge has CHR RAM),
; mapper 0, the name tables mirrored vertically (the text screen scrolls through
; one table that way)
*       = $7ff0
        .text "NES", $1a
        .byte 2, 0, %00000001, 0
        .fill 8, 0

; the machine's reset comes here ($8000)
        sei
        cld
        ldx  #$40
        stx  $4017              ; no interrupts from the APU's frame counter
        ldx  #$ff
        txs
        inx
        stx  $2000              ; no NMI yet
        stx  $2001              ; nothing is shown
        stx  $4010              ; no interrupts from the sample channel
        bit  $2002
-       bit  $2002              ; the PPU needs two frames before it takes everything:
        bpl  -                  ;   this is the first
        ; A test's runner has put four bytes into the stack page before the first
        ; instruction ran: then what the program prints goes to it too (nes.echo).
        ldy  #0
        lda  $0122
        cmp  #'P'
        bne  +
        lda  $0123
        cmp  #'8'
        bne  +
        lda  $0124
        cmp  #'P'
        bne  +
        lda  $0125
        cmp  #'8'
        bne  +
        iny
+       lda  #0
        tax
-       sta  $00,x
        sta  $0100,x
        sta  $0200,x
        sta  $0300,x
        sta  $0400,x
        sta  $0500,x
        sta  $0600,x
        sta  $0700,x
        inx
        bne  -
        sty  nes.ECHO_ON
-       bit  $2002              ; the second frame
        bpl  -
        jsr  p8_sys_startup.init_system
        jsr  p8_sys_startup.init_system_phase2
        jsr  p8b_main.p8s_start
        lda  #0
        jmp  p8_sys_startup.cleanup_at_exit
