; The RAM Expansion Unit of the C64 and the C128 (1700, 1764, 1750 and what is compatible
; with them, up to 16 MB): finding it, and copies between main memory and its own.
;
; An address in the REU is a long, 0 up to the REU's size.  A copy may be of any length
; up to 65535 bytes and may cross from one of the REU's 64 KB banks into the next: it
; is split there (whether a transfer goes on into the next bank by itself is not the
; same on every unit and emulator).
;
; Every copy sets all of the REU's registers that it depends on and starts the transfer,
; with interrupts off in between.  So it does not matter what another user of the REU
; (a library, an overlay of the compiler's being fetched, an interrupt routine that
; writes the registers itself) left in them.  The routines here are not for calling
; from an interrupt routine while the main program may be inside one of them: like any
; subroutine of Prog8 they keep their arguments in fixed places.  An NMI cannot be held
; off: an NMI routine that uses the REU by its registers has to save them ($df02-$df0a)
; and put them back.
;
; The main memory side of a copy is the memory as the processor sees it.  I/O is there
; in any case (the REU's registers are I/O), so $d000-$dfff is the chips and the colour
; RAM.  `memory_config` chooses what else is: see there.
;
; (docs/XMEM-DESIGN.md of the compiler says where this is going: regions with names
; and containers come on top of it.)

reu {
    %option ignore_unused

    const ubyte STASH  = %10010000      ; main memory to the REU
    const ubyte FETCH  = %10010001      ; the REU to main memory
    const ubyte SWAP   = %10010010
    const ubyte VERIFY = %10010011

    bool present            ; set by detect()
    uword banks             ; the REU's 64 KB banks: 2 (128 KB) to 256 (16 MB); 0 without one

    ; When not 0: the value of the processor port ($01) for the time of a copy, to reach
    ; the RAM under a ROM.  It has to leave I/O in (bit 2 set and one of bits 0 and 1):
    ; $35 is all RAM and I/O, $36 RAM under BASIC only.  (On a C128 the MMU decides and
    ; this is not used.)
    ubyte memory_config = 0

    ; the transfer that is being made (transfer() changes them)
    uword t_main
    long t_reu
    uword t_count
    ubyte t_control
    bool t_fault
    ubyte t_command         ; (variables, not bytes in the code: the program may be in ROM)

    ; a rectangle on its way: the row that comes next
    uword r_main
    long r_reu
    ubyte r_width
    ubyte r_rows
    uword r_stride

    ubyte[8] probe_zero
    ubyte[8] probe_mark
    ubyte[8] probe_back
    ubyte fill_value

    ; Is there an REU, and how large?  Sets `present` and `banks` and returns the size in
    ; KB (0: none).  The REU's memory is the same afterwards as before: a marker is
    ; swapped into the last bytes of bank 1, 2, 4 ... and swapped out again.
    sub detect() -> uword {
        present = false
        banks = 0
        ; the registers of an REU keep what is written to them
        @($df04) = $55
        if @($df04) != $55
            return 0
        @($df04) = $aa
        if @($df04) != $aa
            return 0
        if not probe(0)
            return 0
        present = true
        banks = 256
        ubyte bank = 1
        repeat 8 {
            if not probe(bank) {
                banks = bank
                break
            }
            bank <<= 1
        }
        return size_kb()
    }

    sub size_kb() -> uword {
        return banks * 64
    }

    ; the size as an address: the first one that is not the REU's
    sub size() -> long {
        return mklong2(banks, 0)
    }

    ; is this bank there, and not another bank showing again?
    sub probe(ubyte bank) -> bool {
        ubyte i
        probe_copy(&probe_zero, 0, FETCH)           ; what bank 0 has there now
        for i in 0 to 7
            probe_mark[i] = probe_zero[i] ^ 255     ; (so never what bank 0 has)
        probe_copy(&probe_mark, bank, SWAP)         ; the marker in, the bank's bytes out
        probe_copy(&probe_back, bank, FETCH)
        bool there = true
        for i in 0 to 7 {
            if probe_back[i] != probe_zero[i] ^ 255
                there = false
        }
        if there and bank != 0 {
            ; a smaller REU shows its banks again above its size: then bank 0 has it now
            probe_copy(&probe_back, 0, FETCH)
            bool same = true
            for i in 0 to 7 {
                if probe_back[i] != probe_zero[i] ^ 255
                    same = false
            }
            if same
                there = false
        }
        probe_copy(&probe_mark, bank, STASH)        ; the bank's bytes back
        return there
    }

    sub probe_copy(uword address, ubyte bank, ubyte command) {
        t_main = address
        t_reu = mklong2(bank, $fff8)
        t_count = 8
        t_control = 0
        t_command = command
        transfer()
    }

    ; Main memory to the REU.
    sub stash(uword address, long reuaddress, uword count) {
        t_main = address
        t_reu = reuaddress
        t_count = count
        t_control = 0
        t_command = STASH
        transfer()
    }

    ; The REU to main memory.
    sub fetch(uword address, long reuaddress, uword count) {
        t_main = address
        t_reu = reuaddress
        t_count = count
        t_control = 0
        t_command = FETCH
        transfer()
    }

    ; Main memory and the REU change places.
    sub exchange(uword address, long reuaddress, uword count) {
        t_main = address
        t_reu = reuaddress
        t_count = count
        t_control = 0
        t_command = SWAP
        transfer()
    }

    ; Are they the same?
    sub verify(uword address, long reuaddress, uword count) -> bool {
        t_main = address
        t_reu = reuaddress
        t_count = count
        t_control = 0
        t_command = VERIFY
        transfer()
        return not t_fault
    }

    ; Set count bytes of the REU to a value.
    sub fill(long reuaddress, long count, ubyte value) {
        fill_value = value
        while count > 0 {
            uword piece = $8000
            if count < $8000
                piece = lsw(count)
            t_main = &fill_value
            t_reu = reuaddress
            t_count = piece
            t_control = %10000000           ; the main memory address stays
            t_command = STASH
        transfer()
            reuaddress += piece
            count -= piece
        }
    }

    ; A rectangle of main memory to the REU: height rows of width bytes, each row stride
    ; bytes after the one before it (40 for a screen of 40 columns), to consecutive bytes
    ; in the REU.  It takes width * height bytes there.
    sub stash_rect(uword address, ubyte width, ubyte height, uword stride, long reuaddress) {
        rect(address, width, height, stride, reuaddress, STASH)
    }

    ; The other way.
    sub fetch_rect(uword address, ubyte width, ubyte height, uword stride, long reuaddress) {
        rect(address, width, height, stride, reuaddress, FETCH)
    }

    sub rect(uword address, ubyte width, ubyte height, uword stride, long reuaddress, ubyte command) {
        if width == 0 or height == 0
            return
        r_main = address
        r_reu = reuaddress
        r_width = width
        r_rows = height
        r_stride = stride
        t_control = 0
        t_command = command
        rows()
    }

    ; The rows of a rectangle.  The REU's address goes on by itself from one row to the
    ; next, so only the main memory address and the length are set again for each: the
    ; whole rectangle is one piece, with interrupts off (a screen of 25 rows: about two
    ; milliseconds).  A rectangle that crosses the end of a bank of the REU is done a
    ; transfer at a time.
    asmsub rows() clobbers(A, X, Y) {
        %asm {{
            lda  p8v_r_reu
            sta  P8ZP_SCRATCH_W1
            lda  p8v_r_reu+1
            sta  P8ZP_SCRATCH_W1+1
            ldx  p8v_r_rows
-           clc
            lda  P8ZP_SCRATCH_W1
            adc  p8v_r_width
            sta  P8ZP_SCRATCH_W1
            bcc  +
            inc  P8ZP_SCRATCH_W1+1
            beq  _slow
+           dex
            bne  -
            php
            sei
            lda  p8v_r_reu
            sta  $df04
            lda  p8v_r_reu+1
            sta  $df05
            lda  p8v_r_reu+2
            sta  $df06
            lda  #0
            sta  $df09
            sta  $df0a
            lda  $01
            pha
            lda  p8v_memory_config
            beq  +
            sta  $01
+           ldy  p8v_r_rows
            ldx  p8v_t_command
-           lda  p8v_r_main
            sta  $df02
            lda  p8v_r_main+1
            sta  $df03
            lda  p8v_r_width
            sta  $df07
            lda  #0
            sta  $df08
            stx  $df01
            clc
            lda  p8v_r_main
            adc  p8v_r_stride
            sta  p8v_r_main
            lda  p8v_r_main+1
            adc  p8v_r_stride+1
            sta  p8v_r_main+1
            dey
            bne  -
            pla
            sta  $01
            plp
            rts
_slow
-           lda  p8v_r_main
            sta  p8v_t_main
            lda  p8v_r_main+1
            sta  p8v_t_main+1
            lda  p8v_r_reu
            sta  p8v_t_reu
            lda  p8v_r_reu+1
            sta  p8v_t_reu+1
            lda  p8v_r_reu+2
            sta  p8v_t_reu+2
            lda  p8v_r_width
            sta  p8v_t_count
            lda  #0
            sta  p8v_t_count+1
            jsr  p8s_transfer
            clc
            lda  p8v_r_main
            adc  p8v_r_stride
            sta  p8v_r_main
            lda  p8v_r_main+1
            adc  p8v_r_stride+1
            sta  p8v_r_main+1
            clc
            lda  p8v_r_reu
            adc  p8v_r_width
            sta  p8v_r_reu
            bcc  +
            inc  p8v_r_reu+1
            bne  +
            inc  p8v_r_reu+2
+           dec  p8v_r_rows
            bne  -
            rts
        }}
    }

    ; The transfer in t_main, t_reu, t_count, t_control and t_command, in two parts when it
    ; crosses the end of a 64 KB bank of the REU.  A count of 0 is nothing.
    asmsub transfer() clobbers(A, X, Y) {
        %asm {{
            lda  #0
            sta  p8v_t_fault
            lda  p8v_t_count
            ora  p8v_t_count+1
            bne  +
            rts
+           bit  p8v_t_control
            bvs  _go                    ; (the REU's address stays: no end to cross)
            clc
            lda  p8v_t_reu
            adc  p8v_t_count
            sta  P8ZP_SCRATCH_W1
            lda  p8v_t_reu+1
            adc  p8v_t_count+1
            sta  P8ZP_SCRATCH_W1+1
            bcc  _go                    ; it ends inside the bank
            ora  P8ZP_SCRATCH_W1
            beq  _go                    ; ... or at its very end
            ; the first part: up to the bank's end
            sec
            lda  p8v_t_count
            sbc  P8ZP_SCRATCH_W1
            sta  p8v_t_count
            lda  p8v_t_count+1
            sbc  P8ZP_SCRATCH_W1+1
            sta  p8v_t_count+1
            jsr  _go
            ; the second: from the start of the next bank
            bit  p8v_t_control
            bmi  +                      ; (the main memory address stays)
            clc
            lda  p8v_t_main
            adc  p8v_t_count
            sta  p8v_t_main
            lda  p8v_t_main+1
            adc  p8v_t_count+1
            sta  p8v_t_main+1
+           lda  #0
            sta  p8v_t_reu
            sta  p8v_t_reu+1
            inc  p8v_t_reu+2
            lda  P8ZP_SCRATCH_W1
            sta  p8v_t_count
            lda  P8ZP_SCRATCH_W1+1
            sta  p8v_t_count+1
            ; one transfer: every register, and the command, with interrupts off
_go         php
            sei
            lda  p8v_t_main
            sta  $df02
            lda  p8v_t_main+1
            sta  $df03
            lda  p8v_t_reu
            sta  $df04
            lda  p8v_t_reu+1
            sta  $df05
            lda  p8v_t_reu+2
            sta  $df06
            lda  p8v_t_count
            sta  $df07
            lda  p8v_t_count+1
            sta  $df08
            lda  #0
            sta  $df09                  ; no interrupts of the REU's own
            lda  p8v_t_control
            sta  $df0a
            lda  $df00                  ; (reading the status clears it)
            ldx  $01
            lda  p8v_memory_config
            beq  +
            sta  $01
+           lda  p8v_t_command
            sta  $df01                  ; the processor stops here until it is done
            stx  $01
            lda  $df00
            and  #%00100000             ; a verify found a difference
            beq  +
            lda  #1
            sta  p8v_t_fault
+           plp
            rts
        }}
    }
}
