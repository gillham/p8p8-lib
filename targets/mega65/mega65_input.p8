; Joysticks and the keyboard as two game pads, on the MEGA65.  The names are those of the
; GameTank's library, so that a game's input code is the same on both.  Call
; update_inputs() once a frame, then test the variables with the INPUT_MASK_ constants:
;
;   mega65.update_inputs()
;   if mega65.player1_buttons & mega65.INPUT_MASK_LEFT != 0  ...    ; held down
;   if mega65.player1_new_buttons & mega65.INPUT_MASK_A != 0  ...   ; pressed since the last call
;
; Player 1 is the joystick in port 2 and, as long as keyboard_pad is true, these keys:
; the cursor keys, space or Z for A, X for B, C for C, RETURN for START.  Player 2 is the
; joystick in port 1.  A joystick's fire button is A; B and C are the second and third
; button of a pad that has them, read from the paddle lines once pad_buttons is true.

%import syslib

mega65 {
    %option merge

    const uword INPUT_MASK_UP       = 1
    const uword INPUT_MASK_DOWN     = 2
    const uword INPUT_MASK_LEFT     = 4
    const uword INPUT_MASK_RIGHT    = 8
    const uword INPUT_MASK_A        = 16
    const uword INPUT_MASK_B        = 32
    const uword INPUT_MASK_C        = 64
    const uword INPUT_MASK_START    = 128
    const uword INPUT_MASK_ALL_KEYS = 255
    const uword INPUT_MASK_ANY_DIRECTION = 15

    uword player1_buttons           ; down now
    uword player1_old_buttons       ; down at the previous update_inputs()
    uword player1_new_buttons       ; down now, and not at the previous one
    uword player2_buttons
    uword player2_old_buttons
    uword player2_new_buttons

    bool keyboard_pad = true        ; the keys count as player 1's pad
    bool pad_buttons = false        ; the paddle lines are read for B and C (a pad with more buttons is plugged in)

    ; read both pads into the variables above
    sub update_inputs() {
        player1_old_buttons = player1_buttons
        player1_buttons = read_joystick(2)
        if keyboard_pad
            player1_buttons |= read_keys()
        player1_new_buttons = player1_buttons & ~player1_old_buttons
        player2_old_buttons = player2_buttons
        player2_buttons = read_joystick(1)
        player2_new_buttons = player2_buttons & ~player2_old_buttons
    }

    ; The joystick of a port (1 or 2) as INPUT_MASK_ bits.
    sub read_joystick(ubyte port) -> ubyte {
        ubyte bits
        if port == 2
            bits = (c64.CIA1PRA ^ $ff) & %00011111
        else
            bits = (c64.CIA1PRB ^ $ff) & %00011111
        if pad_buttons {
            ; (a button ties its line to 5 V, and the paddle value falls from its rest of
            ; 255; not tried with such a pad)
            if port == 2 {
                if POTBX < 128
                    bits |= INPUT_MASK_B
                if POTBY < 128
                    bits |= INPUT_MASK_C
            }
            else {
                if POTAX < 128
                    bits |= INPUT_MASK_B
                if POTAY < 128
                    bits |= INPUT_MASK_C
            }
        }
        return bits
    }

    ; The keys that stand for a pad, as INPUT_MASK_ bits: which of them are down now.
    sub read_keys() -> ubyte {
        ubyte bits = 0
        ubyte row0 = key_row(%11111110)     ; DEL RETURN right F7 F1 F3 F5 down
        ubyte row1 = key_row(%11111101)     ; 3 W A 4 Z S E shift
        ubyte row2 = key_row(%11111011)     ; 5 R D 6 C F T X
        ubyte row7 = key_row(%01111111)     ; 1 <- CTRL 2 SPACE C= Q STOP
        ; (the cursor keys for left and up are their own keys on this machine: MISCKEY
        ; has them; in the C64's rows they are right and down with shift)
        ubyte misc = MISCKEY
        if misc & 1 != 0
            bits |= INPUT_MASK_LEFT
        else if row0 & %00000100 != 0
            bits |= INPUT_MASK_RIGHT
        if misc & 2 != 0
            bits |= INPUT_MASK_UP
        else if row0 & %10000000 != 0
            bits |= INPUT_MASK_DOWN
        if row0 & %00000010 != 0
            bits |= INPUT_MASK_START
        if row7 & %00010000 != 0 or row1 & %00010000 != 0
            bits |= INPUT_MASK_A
        if row2 & %10000000 != 0
            bits |= INPUT_MASK_B
        if row2 & %00010000 != 0
            bits |= INPUT_MASK_C
        return bits
    }

    asmsub key_row(ubyte select @A) -> ubyte @A {
        ; -- the keys of one row of the keyboard (the row's bit 0 in select, as the C64's
        ;    first CIA takes it): a set bit is a key that is down
        %asm {{
            php
            sei
            ldx  c64.CIA1PRA
            sta  c64.CIA1PRA
            lda  c64.CIA1PRB
            eor  #$ff
            stx  c64.CIA1PRA
            plp
            rts
        }}
    }
}
