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
        .include "../nes/reset.asm"
