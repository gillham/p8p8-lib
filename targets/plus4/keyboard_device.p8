; The Plus/4's keyboard for the scanner (block kdev): reading the matrix, and what its
; keys are.  See shared_keyboard.p8 for what uses it.  (The C16 and the C116 have the
; same.)
;
; The matrix is read as the KERNAL reads it (a line of the port at $fd30 low, the TED's
; keyboard latch at $ff08 written and read), so a key's place, row * 8 + bit, is the
; KERNAL's own number for it, and the KERNAL's tables in the ROM say what it is: this
; module has none of its own (with the ROMs switched out, a copy of them).  What is written to the latch chooses a joystick as well:
; the scanner writes $ff there, which is neither, so a joystick is not in the way (the
; KERNAL writes the keyboard's line there, and sees joystick 1 as keys).  Both SHIFT
; keys are one place of the matrix: a shift is the left one.

%import syslib

kdev {
    %option ignore_unused

    const ubyte ROWS = 8
    const ubyte GHOSTS = 1              ; a matrix: three keys can make a fourth look pressed
    ubyte[ROWS] @shared now             ; what read() found

    ; the modifier keys: the byte of the matrix, the bit in it, the bit in the modifiers
    ; (there is no right SHIFT to tell from the left: its mask is empty)
    const ubyte MODS = 4
    ubyte[MODS] @shared mod_row = [LEFT_SHIFT >> 3, LEFT_SHIFT >> 3, COMMODORE >> 3, CONTROL >> 3]
    ubyte[MODS] @shared mod_mask = [1 << (LEFT_SHIFT & 7), 0, 1 << (COMMODORE & 7), 1 << (CONTROL & 7)]
    ubyte[MODS] @shared mod_bit = [1, 8, 2, 4]

    ; the keys that repeat with keyboard.REPEAT_SOME: the KERNAL's own few
    const ubyte REPEATS = 4
    ubyte[REPEATS] @shared repeats = [SPACE, DEL, CURSOR_RIGHT, CURSOR_DOWN]

    ; the places of some keys, for keyboard.down()
    const ubyte DEL = 0
    const ubyte RETURN = 1
    const ubyte HELP = 3
    const ubyte F1 = 4
    const ubyte F2 = 5
    const ubyte F3 = 6
    const ubyte LEFT_SHIFT = 15
    const ubyte RIGHT_SHIFT = 15
    const ubyte CURSOR_DOWN = 40
    const ubyte CURSOR_UP = 43
    const ubyte CURSOR_LEFT = 48
    const ubyte CURSOR_RIGHT = 51
    const ubyte ESC = 52
    const ubyte HOME = 57
    const ubyte CONTROL = 58
    const ubyte SPACE = 60
    const ubyte COMMODORE = 61
    const ubyte STOP = 63

    ; the KERNAL's tables, a byte for each place: plain, with shift, with C=, with CTRL,
    ; one after the other in the ROM.  A program that runs with the ROMs switched out
    ; (the plus4ram target) has a copy of them, which hook() makes: key_of() and
    ; typed_of() are for after keyboard.on() there.
    const uword ROM_TABLES = $e026
    const ubyte TABLE_SIZE = 65
    %asm {{
        .if p8_roms_out != 0
            .section BSS
key_tables  .fill  4*65
            .send BSS
        .else
key_tables = $e026
        .endif
    }}

    ; The keyboard into `now`, a bit set for each key that is down.  True always: with
    ; no joystick chosen nothing but a key pulls a line.
    asmsub read() clobbers(X,Y) -> bool @A {
        %asm {{
            ldx  #$fe
            ldy  #0
-           stx  plus4.PIO2
-           lda  #$ff
            sta  plus4.KEYBOARD
            lda  plus4.KEYBOARD
            sta  p8v_now,y
            lda  #$ff
            sta  plus4.KEYBOARD
            lda  plus4.KEYBOARD
            cmp  p8v_now,y              ; (read until two reads agree)
            bne  -
            eor  #$ff
            sta  p8v_now,y
            txa
            sec
            rol  a
            tax
            iny
            cpy  #8
            bne  --
            lda  #$ff
            sta  plus4.PIO2
            lda  #1
            rts
        }}
    }

    ; which key: what it is without any modifier
    asmsub key_of(ubyte place @Y) -> ubyte @A {
        %asm {{
            lda  key_tables,y
            rts
        }}
    }

    ; what it types with these modifiers, as the KERNAL has it; 0: nothing
    asmsub typed_of(ubyte place @Y, ubyte mods @A) clobbers(X) -> ubyte @A {
        %asm {{
            tax
            and  #4
            beq  +
            lda  key_tables+195,y
            jmp  _typed
+           txa
            and  #2
            beq  +
            lda  key_tables+130,y
            jmp  _typed
+           txa
            and  #9
            beq  +
            lda  key_tables+65,y
            jmp  _typed
+           lda  key_tables,y
_typed      cmp  #$ff
            bne  +
            lda  #0
+           rts
        }}
    }

    ; The interrupt.  The KERNAL's comes twice a frame, at two raster lines in turn, and
    ; at the one where bit 6 of the line's number is set it counts the clock and reads
    ; the keyboard into its own buffer: there the scan is done in its place, then the
    ; KERNAL's clock (with its look at the STOP key), and the other line is set as the
    ; KERNAL does.  At the other line the KERNAL's routine runs as it is (it reads no
    ; keys there).  The scan uses nothing of the program's, so nothing is put aside.
    asmsub hook() clobbers(A) {
        %asm {{
            .if p8_roms_out != 0
            ; the copy of the KERNAL's tables, read from the ROM a byte at a time
            tya
            pha
            lda  #<p8c_ROM_TABLES
            sta  P8ZP_SCRATCH_W1
            lda  #>p8c_ROM_TABLES
            sta  P8ZP_SCRATCH_W1+1
            ldy  #0
-           jsr  p8_rom_peek
            sta  key_tables,y
            iny
            bne  -
            inc  P8ZP_SCRATCH_W1+1
-           jsr  p8_rom_peek
            sta  key_tables+256,y
            iny
            cpy  #4*65-256
            bne  -
            pla
            tay
            .endif
            php
            sei
            lda  #<_interrupt
            sta  p8_cinv
            lda  #>_interrupt
            sta  p8_cinv+1
            plp
            rts
_interrupt  bit  plus4.RSTCMP
            bvs  +
            jmp  p8_irq_dfrt
+           jsr  p8b_kcore.p8s_step
            ; the KERNAL's clock as its own handler counts it (a PAL machine's counts
            ; twice at every fifth frame), and its timers for the sound
            .if p8_roms_out != 0
            jsr  p8_rom_clock
            .else
            jsr  $cfbf
            jsr  $cecd
            .endif
            lda  #$a1
            sta  plus4.RSTCMP
            lda  #$02
            sta  plus4.TEDIRR
            jmp  p8_irq_dfend
        }}
    }

    asmsub unhook() clobbers(A) {
        %asm {{
            php
            sei
            lda  #<cbm.IRQDFRT
            sta  p8_cinv
            lda  #>cbm.IRQDFRT
            sta  p8_cinv+1
            plp
            rts
        }}
    }
}
