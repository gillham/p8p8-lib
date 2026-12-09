; The C128's keyboard for the scanner (block kdev): reading the matrix, and what its keys
; are.  See shared_keyboard.p8 for what uses it.
;
; The matrix is the C64's with three more lines for the keys the C128 added (the number
; pad, ESC, TAB, ALT, HELP, LINE FEED, NO SCROLL and the four cursor keys of the top
; row): eight lines of CIA 1's port A and three of the VIC's $d02f, port B read.  A
; key's place, row * 8 + bit, is the KERNAL's own number for it, and the KERNAL's tables
; in the ROM say what it is.  CAPS LOCK and 40/80 DISPLAY are switches, not in the
; matrix, and are not looked at.
;
; The interrupt.  The C128's arrives with the BASIC ROM where a program is ($4000 and
; up), so the vector cannot point into the program: hook() puts thirteen bytes at
; STUB_AT, in the BASIC input buffer (the C128's xmem uses the buffer's first 120
; bytes), which show the program again, call the scan, and go on with the KERNAL's own
; routine.  That routine cannot be told not to read the keyboard, because its reading is
; inside the screen editor's part, which also keeps the split screen and the cursor; so
; its vector for "a key is down" is pointed at its own way out, and what it read is
; dropped.  The keyboard is read twice an interrupt, then.

%import syslib

kdev {
    %option ignore_unused

    const ubyte ROWS = 11
    const ubyte GHOSTS = 1              ; a matrix: three keys can make a fourth look pressed
    ubyte[ROWS] @shared now             ; what read() found

    ; the modifier keys: the byte of the matrix, the bit in it, the bit in the modifiers
    const ubyte MODS = 5
    ubyte[MODS] @shared mod_row = [LEFT_SHIFT >> 3, RIGHT_SHIFT >> 3, COMMODORE >> 3, CONTROL >> 3, ALT >> 3]
    ubyte[MODS] @shared mod_mask = [1 << (LEFT_SHIFT & 7), 1 << (RIGHT_SHIFT & 7), 1 << (COMMODORE & 7), 1 << (CONTROL & 7), 1 << (ALT & 7)]
    ubyte[MODS] @shared mod_bit = [1, 8, 2, 4, 16]

    ; the keys that repeat with keyboard.REPEAT_SOME: the KERNAL's own few
    const ubyte REPEATS = 4
    ubyte[REPEATS] @shared repeats = [SPACE, DEL, CURSOR_RIGHT, CURSOR_DOWN]

    ; the places of some keys, for keyboard.down(): the C64's, and the C128's own
    const ubyte DEL = 0
    const ubyte RETURN = 1
    const ubyte CURSOR_RIGHT = 2
    const ubyte F7 = 3
    const ubyte F1 = 4
    const ubyte F3 = 5
    const ubyte F5 = 6
    const ubyte CURSOR_DOWN = 7
    const ubyte LEFT_SHIFT = 15
    const ubyte RIGHT_SHIFT = 52
    const ubyte HOME = 51
    const ubyte CONTROL = 58
    const ubyte SPACE = 60
    const ubyte COMMODORE = 61
    const ubyte STOP = 63
    const ubyte HELP = 64
    const ubyte TAB = 67
    const ubyte ESC = 72
    const ubyte LINE_FEED = 75
    const ubyte PAD_ENTER = 76
    const ubyte ALT = 80
    const ubyte TOP_UP = 83
    const ubyte TOP_DOWN = 84
    const ubyte TOP_LEFT = 85
    const ubyte TOP_RIGHT = 86
    const ubyte NO_SCROLL = 87

    ; the KERNAL's tables, a byte for each place: plain, with shift, with C=, with CTRL
    ; (with ALT a key is what it is without)
    const uword TABLE_PLAIN = $fa80
    const uword TABLE_SHIFT = $fad9
    const uword TABLE_COMMODORE = $fb32
    const uword TABLE_CONTROL = $fb8b

    const uword STUB_AT = $0290         ; thirteen bytes of the BASIC input buffer
    const uword KEYVEC = $033a          ; the KERNAL's "a key is down": $c5e1
    const uword KERNAL_KEY = $c5e1
    const uword KERNAL_KEY_OUT = $c6c4  ; where its scan ends without a key

    ; The keyboard into `now`, a bit set for each key that is down.  False when
    ; the joystick of port 1 is in the way.
    asmsub read() clobbers(X,Y) -> bool @A {
        %asm {{
            lda  #0                     ; all lines at once: is any key down at all?
            sta  $d02f
            jsr  _lines
            bne  _some
            ldy  #p8c_ROWS-1
            lda  #0
-           sta  p8v_now,y
            dey
            bpl  -
            bmi  _good
_some       jsr  _nothing
            bne  _bad
            ldx  #$fe                   ; the eight lines of the CIA
            ldy  #0
-           txa
            jsr  _lines
            eor  #$ff
            sta  p8v_now,y
            txa
            sec
            rol  a
            tax
            iny
            cpy  #8
            bne  -
            stx  $dc00                  ; (X is $ff: none of them)
            dex                         ; and the three of the VIC
-           stx  $d02f
            jsr  _read
            eor  #$ff
            sta  p8v_now,y
            txa
            sec
            rol  a
            tax
            iny
            cpy  #p8c_ROWS
            bne  -
            jsr  _nothing               ; and it was not moved meanwhile
            bne  _bad
_good       lda  #1
            .byte  $2c                  ; (skips the lda)
_bad        lda  #0
            ldx  #$7f                   ; (what the KERNAL leaves there)
            stx  $dc00
            ldx  #$ff
            stx  $d02f
            rts
            ; no line chosen: what is low now is not a key (Z clear: something is)
_nothing    lda  #$ff
            sta  $d02f
            ; A into the CIA's lines; what port B says then (Z set: nothing low)
_lines      sta  $dc00
_read       lda  $dc01
            cmp  $dc01
            bne  _read
            cmp  #$ff
            rts
        }}
    }

    ; which key: what it is without any modifier
    asmsub key_of(ubyte place @Y) -> ubyte @A {
        %asm {{
            lda  p8c_TABLE_PLAIN,y
            rts
        }}
    }

    ; what it types with these modifiers, as the KERNAL has it; 0: nothing
    asmsub typed_of(ubyte place @Y, ubyte mods @A) clobbers(X) -> ubyte @A {
        %asm {{
            tax
            and  #4
            beq  +
            lda  p8c_TABLE_CONTROL,y
            jmp  _typed
+           txa
            and  #2
            beq  +
            lda  p8c_TABLE_COMMODORE,y
            jmp  _typed
+           txa
            and  #9
            beq  +
            lda  p8c_TABLE_SHIFT,y
            jmp  _typed
+           lda  p8c_TABLE_PLAIN,y
_typed      cmp  #$ff
            bne  +
            lda  #0
+           rts
        }}
    }

    ; The interrupt, sixty times a second: the stub in low memory (see the top), and the
    ; KERNAL's reading of the keyboard made to come to nothing.
    asmsub hook() clobbers(A,X) {
        %asm {{
            php
            sei
            ldx  #_stub_end-_stub-1
-           lda  _stub,x
            sta  p8c_STUB_AT,x
            dex
            bpl  -
            lda  #<p8c_STUB_AT
            sta  cbm.CINV
            lda  #>p8c_STUB_AT
            sta  cbm.CINV+1
            lda  #<p8c_KERNAL_KEY_OUT
            sta  p8c_KEYVEC
            lda  #>p8c_KERNAL_KEY_OUT
            sta  p8c_KEYVEC+1
            plp
            rts
_stub       lda  #%00001110             ; the program's memory: RAM to $bfff, I/O, KERNAL
            sta  $ff00
            jsr  p8b_kcore.p8s_step
            lda  #0                     ; and the KERNAL's again, as its routine wants it
            sta  $ff00
            jmp  cbm.IRQDFRT
_stub_end
            ; !notreached!
        }}
    }

    asmsub unhook() clobbers(A) {
        %asm {{
            php
            sei
            lda  #<cbm.IRQDFRT
            sta  cbm.CINV
            lda  #>cbm.IRQDFRT
            sta  cbm.CINV+1
            lda  #<p8c_KERNAL_KEY
            sta  p8c_KEYVEC
            lda  #>p8c_KERNAL_KEY
            sta  p8c_KEYVEC+1
            plp
            rts
        }}
    }
}
