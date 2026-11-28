; --- NES startup, for a cartridge with the MMC1 (p8p8's nesmmc1 target) ---
;
; What p8c writes before this: "* = $c000" and the label prog8_program_start.
; The main program is the cartridge's last bank of 16 KB, which the MMC1 keeps at
; $c000-$ffff; the bank at $8000-$bfff is chosen by p8_prg_bank.  p8c puts the bank
; into the cartridge's image and the iNES header before it (the target file).

; The last 16 bytes: the vectors, and what the reset goes through.  A MMC1 need not
; have the last bank at $c000 when the machine is switched on, so p8c copies these
; bytes to the end of every bank: whichever is there, the processor finds this, and a
; write with the top bit set makes the MMC1 put the last bank there, where the same
; bytes go on.
*       = $fff0
p8_reset_stub
        sei
        ldx  #$ff
        txs
        stx  $8000
        jmp  p8_reset
        .word p8_sys_startup.init_system._nmi
        .word p8_reset_stub
        .word p8_sys_startup.init_system._irq

*       = $c000
        jmp  p8_reset

; The MMC1's registers take one bit at a write, five writes for a value.
; A is not kept.  (The vertical blank's routine does not write to the MMC1, so it
; can come between two of the writes.)

; the bank at $8000-$bfff: the number of an overlay, 1 to 15 (the cartridge's first
; bank is overlay 1's).  The number is kept in p8_prg_bank_value.
p8_prg_bank
        cmp  #1                 ; (0 is what the value is before the program chose: the first)
        bcs  +
        lda  #1
+       sta  p8_prg_bank_value
        sec
        sbc  #1
        sta  $e000
        lsr  a
        sta  $e000
        lsr  a
        sta  $e000
        lsr  a
        sta  $e000
        lsr  a
        sta  $e000              ; (its fifth bit is 0: the cartridge's RAM is on)
        rts

p8_prg_bank_value = $033e

p8_reset
        ; the MMC1: the name tables side by side (the text screen scrolls through one),
        ; the last bank fixed at $c000, the pictures' 8 KB as one piece
        lda  #%00001110
        sta  $8000
        lsr  a
        sta  $8000
        lsr  a
        sta  $8000
        lsr  a
        sta  $8000
        lsr  a
        sta  $8000
        lda  #0                 ; the pictures' first (and only) bank
        sta  $a000
        sta  $a000
        sta  $a000
        sta  $a000
        sta  $a000
        .include "../nes/reset.asm"
