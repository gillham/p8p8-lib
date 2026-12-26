; Copying and filling memory anywhere in the Foenix F256's 2 MB of RAM, for the target
; f256flat: with the 65816's block moves, at the RAM's 24-bit addresses.  An address is
; a long: $010000 is the first byte beyond the program's 64 KB, $1fffff the last of a
; machine's 2 MB; the program's own memory is $000000-$00bfff.  ($00c000-$00ffff is
; the I/O and the kernel, not RAM.)
;
; A block move runs in the 65816's native mode, which this machine's kernel has no
; interrupt handler for: the interrupts are off meanwhile, and a copy is done in pieces
; of 4 KB (a few milliseconds each) so that none is lost.

farmem {
    %option ignore_unused

    const uword PIECE = 4096

    ubyte[4] mover          ; (a block move has its two banks in the instruction)
    uword @shared from
    uword @shared dest
    uword @shared amount

    ; Copy count bytes.  The two blocks may overlap.
    sub copy(long source, long target, uword count) {
        uword piece
        if target > source and target - source < count {
            ; the end first
            source += count
            target += count
            while count != 0 {
                piece = below(source, target, count)
                source -= piece
                target -= piece
                count -= piece
                move(source, target, piece, true)
            }
        }
        else {
            while count != 0 {
                piece = room(source, target, count)
                move(source, target, piece, false)
                source += piece
                target += piece
                count -= piece
            }
        }
    }

    ; Set count bytes to the value.
    sub fill(long target, uword count, ubyte value) {
        if count == 0
            return
        @(target) = value
        count--
        while count != 0 {
            ; (each byte from the one before it)
            uword piece = room(target, target + 1, count)
            move(target, target + 1, piece, false)
            target += piece
            count -= piece
        }
    }

    ; how many of count bytes from the two addresses on are in one piece: a block move
    ; stays in its bank of 64 KB at both ends
    sub room(long source, long target, uword count) -> uword {
        if count > PIECE
            count = PIECE
        uword left = 0 - lsw(source)    ; (up to the end of the bank; 0: all of it)
        if left != 0 and left < count
            count = left
        left = 0 - lsw(target)
        if left != 0 and left < count
            count = left
        return count
    }

    ; the same for the bytes before the two addresses
    sub below(long source, long target, uword count) -> uword {
        if count > PIECE
            count = PIECE
        uword left = lsw(source)
        if left != 0 and left < count
            count = left
        left = lsw(target)
        if left != 0 and left < count
            count = left
        return count
    }

    ; one block move of 1 to 65536 bytes that stays in its banks
    sub move(long source, long target, uword count, bool backward) {
        from = lsw(source)
        dest = lsw(target)
        amount = count - 1
        mover[0] = $54              ; mvn
        if backward {
            mover[0] = $44          ; mvp: from the ends
            from += amount
            dest += amount
        }
        mover[1] = lsb(msw(target))
        mover[2] = lsb(msw(source))
        mover[3] = $60              ; rts
        %asm {{
            .cpu "65816"
            php
            sei
            clc
            xce                     ; native mode, whatever it was
            php
            phb                     ; (a block move leaves the data bank at the target's)
            rep  #$30
            lda  p8b_farmem.p8v_amount
            ldx  p8b_farmem.p8v_from
            ldy  p8b_farmem.p8v_dest
            jsr  p8b_farmem.p8v_mover
            sep  #$30
            plb
            plp
            xce                     ; the mode the program was in
            plp
            .cpu "default"
        }}
    }
}
