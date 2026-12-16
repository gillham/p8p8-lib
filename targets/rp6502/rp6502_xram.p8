; The Picocomputer 6502's extended memory (XRAM): 64 KB outside of what the 6502
; addresses, reached through the RIA's two portals, and where the machine's devices
; (video, sound, keyboards ...) are mapped.  These are the C SDK's xram0_ functions.
;
;   rp6502_xram.poke8($1000, 5)                 ubyte v = rp6502_xram.peek8($1000)   (peek16, poke16)
;   rp6502_xram.write($2000, &picture, 320)     ; main memory to XRAM
;   rp6502_xram.read(&buffer, $2000, 320)       ; and back
;   rp6502_xram.fill($4000, 0, 8000)
;   uword count = rp6502_xram.load("tiles.bin", $8000)      ; a file straight into XRAM
;   void rp6502_xram.xreg1(1, 0, 0, 3)          ; a device's extended register (its manual's macros)
;
; All of them use portal 0 (ria_addr0, ria_step0, ria_rw0) and leave its step at 1.
; Portal 1 is the program's own.  An interrupt routine that uses portal 0 must put its
; address and step back.

%import syslib
%import diskio

rp6502_xram {
    %option no_symbol_prefixing, ignore_unused

    asmsub peek8(uword address @AY) -> ubyte @A {
        %asm {{
            sta  rp6502.ria_addr0
            sty  rp6502.ria_addr0+1
            lda  rp6502.ria_rw0
            rts
        }}
    }

    asmsub poke8(uword address @AY, ubyte value @X) {
        %asm {{
            sta  rp6502.ria_addr0
            sty  rp6502.ria_addr0+1
            stx  rp6502.ria_rw0
            rts
        }}
    }

    sub peek16(uword address) -> uword {
        rp6502.ria_step0 = 1
        rp6502.ria_addr0 = address
        ubyte low = rp6502.ria_rw0
        return mkword(rp6502.ria_rw0, low)
    }

    sub poke16(uword address, uword value) {
        rp6502.ria_step0 = 1
        rp6502.ria_addr0 = address
        rp6502.ria_rw0 = lsb(value)
        rp6502.ria_rw0 = msb(value)
    }

    ; count bytes from XRAM into main memory
    asmsub read(uword target @AY, uword source @R0, uword count @R1) clobbers(A, X, Y) {
        %asm {{
            sta  P8ZP_SCRATCH_W1
            sty  P8ZP_SCRATCH_W1+1
            jsr  _portal
            ldy  #0
            ldx  cx16.r1H
            beq  _rest
-           lda  rp6502.ria_rw0
            sta  (P8ZP_SCRATCH_W1),y
            iny
            bne  -
            inc  P8ZP_SCRATCH_W1+1
            dex
            bne  -
_rest       ldx  cx16.r1L
            beq  +
-           lda  rp6502.ria_rw0
            sta  (P8ZP_SCRATCH_W1),y
            iny
            dex
            bne  -
+           rts
_portal     lda  #1
            sta  rp6502.ria_step0
            lda  cx16.r0L
            sta  rp6502.ria_addr0
            lda  cx16.r0H
            sta  rp6502.ria_addr0+1
            rts
        }}
    }

    ; count bytes from main memory into XRAM
    asmsub write(uword target @R0, uword source @AY, uword count @R1) clobbers(A, X, Y) {
        %asm {{
            sta  P8ZP_SCRATCH_W1
            sty  P8ZP_SCRATCH_W1+1
            jsr  read._portal
            ldy  #0
            ldx  cx16.r1H
            beq  _rest
-           lda  (P8ZP_SCRATCH_W1),y
            sta  rp6502.ria_rw0
            iny
            bne  -
            inc  P8ZP_SCRATCH_W1+1
            dex
            bne  -
_rest       ldx  cx16.r1L
            beq  +
-           lda  (P8ZP_SCRATCH_W1),y
            sta  rp6502.ria_rw0
            iny
            dex
            bne  -
+           rts
        }}
    }

    ; count bytes of XRAM set to one value
    asmsub fill(uword target @R0, ubyte value @A, uword count @R1) clobbers(A, X, Y) {
        %asm {{
            pha
            jsr  read._portal
            pla
            ldy  #0
            ldx  cx16.r1H
            beq  _rest
-           sta  rp6502.ria_rw0
            iny
            bne  -
            dex
            bne  -
_rest       ldx  cx16.r1L
            beq  +
-           sta  rp6502.ria_rw0
            dex
            bne  -
+           rts
        }}
    }

    ; A file into XRAM, without going through main memory: the bytes that came (0 when
    ; the file could not be opened; diskio.status_code() says why).
    sub load(str name, uword address) -> uword {
        ubyte fd = diskio.open(name, diskio.O_RDONLY)
        if fd == diskio.NONE
            return 0
        uword total = 0
        repeat {
            uword piece = $7fff
            if $ffff - address < piece
                piece = $ffff - address + 1
            if piece == 0
                break
            rp6502.push_word(address)
            rp6502.push_word(piece)
            rp6502.ria_a = fd
            word got = rp6502.api(rp6502.OP_READ_XRAM)
            if got <= 0
                break
            total += got as uword
            address += got as uword
            if address == 0
                break                   ; (the end of XRAM)
        }
        diskio.close(fd)
        return total
    }

    ; count bytes of XRAM into a file
    sub save(str name, uword address, uword count) -> bool {
        ubyte fd = diskio.open(name, diskio.O_WRONLY | diskio.O_CREAT | diskio.O_TRUNC)
        if fd == diskio.NONE
            return false
        bool went = true
        while count != 0 {
            uword piece = count
            if piece > $7fff
                piece = $7fff
            rp6502.push_word(address)
            rp6502.push_word(piece)
            rp6502.ria_a = fd
            word put = rp6502.api(rp6502.OP_WRITE_XRAM)
            if put < 0 or (put as uword) != piece {
                went = false
                break
            }
            address += piece
            count -= piece
        }
        diskio.close(fd)
        return went
    }

    ; Extended registers ($device:channel:index in the machine's manual): one value,
    ; two, or three from that index on.  False when the device refuses.
    sub xreg1(ubyte device, ubyte channel, ubyte index, uword value) -> bool {
        head(device, channel, index)
        rp6502.push_word(value)
        return rp6502.api(rp6502.OP_XREG) >= 0
    }

    sub xreg2(ubyte device, ubyte channel, ubyte index, uword first, uword second) -> bool {
        head(device, channel, index)
        rp6502.push_word(first)
        rp6502.push_word(second)
        return rp6502.api(rp6502.OP_XREG) >= 0
    }

    sub xreg3(ubyte device, ubyte channel, ubyte index, uword first, uword second, uword third) -> bool {
        head(device, channel, index)
        rp6502.push_word(first)
        rp6502.push_word(second)
        rp6502.push_word(third)
        return rp6502.api(rp6502.OP_XREG) >= 0
    }

    sub head(ubyte device, ubyte channel, ubyte index) {
        rp6502.ria_xstack = device
        rp6502.ria_xstack = channel
        rp6502.ria_xstack = index
    }

    ; More registers in one call: xreg_start, then xreg_add for each value from the
    ; index on, then xreg_go, which is false when the device refuses.
    sub xreg_start(ubyte device, ubyte channel, ubyte index) {
        head(device, channel, index)
    }

    sub xreg_add(uword value) {
        rp6502.push_word(value)
    }

    sub xreg_go() -> bool {
        return rp6502.api(rp6502.OP_XREG) >= 0
    }
}
