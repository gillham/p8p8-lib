; The Picocomputer 6502's keyboards, mice, tablets and gamepads as they are, not as
; the characters they type (the machine's manual, "RIA").  Each device is mapped into
; XRAM at an address of the program's choosing, where the machine keeps its state up
; to date; these routines read it from there.
;
;   void rp6502_input.keyboard_on($ff00)            ; 32 bytes of XRAM
;   if rp6502_input.key(rp6502_input.KEY_SPACE) ...  ; is it down now
;   if rp6502_input.any_key() ...
;
;   void rp6502_input.gamepads_on($ff20)            ; 40 bytes: four gamepads
;   if rp6502_input.gamepad(0) {                    ; is the first one connected
;       if rp6502_input.pad_dpad & rp6502_input.DPAD_LEFT != 0 ...
;       if rp6502_input.pad_btn0 & rp6502_input.BTN0_A != 0 ...
;   }
;
;   void rp6502_input.mouse_on($ff48)               ; 6 bytes
;   rp6502_input.mouse()                            ; mouse_dx, mouse_dy: how far since the last call
;
;   void rp6502_input.tablet_on($ff50)              ; 36 bytes
;   rp6502_input.tablet()                           ; tablet_x, tablet_y on the canvas, tablet_flags
;
; A key's number says where it is on the keyboard, not what is printed on it (USB's
; HID numbers): KEY_W, KEY_A, KEY_S and KEY_D are the same four keys on every layout.
; An address of $ffff turns a device off again.

%import syslib
%import rp6502_xram

rp6502_input {
    %option no_symbol_prefixing, ignore_unused

    ; ---- the keyboard ----
    uword keyboard_at = $ffff

    ; The keys' state at 32 bytes of XRAM: a bit for each key.
    sub keyboard_on(uword address) -> bool {
        keyboard_at = address
        return rp6502_xram.xreg1(0, 0, 0, address)
    }

    ; Is this key down?
    sub key(ubyte code) -> bool {
        return rp6502_xram.peek8(keyboard_at + (code >> 3)) & bit_of[code & 7] != 0
    }

    ; Is any key down, Shift and the like too?
    sub any_key() -> bool {
        return rp6502_xram.peek8(keyboard_at) & 1 == 0
    }

    ; the locks' lights
    sub num_lock() -> bool {
        return rp6502_xram.peek8(keyboard_at) & 2 != 0
    }

    sub caps_lock() -> bool {
        return rp6502_xram.peek8(keyboard_at) & 4 != 0
    }

    sub scroll_lock() -> bool {
        return rp6502_xram.peek8(keyboard_at) & 8 != 0
    }

    ; all 32 bytes, to compare with the last reading (a key going down, coming up)
    sub keys_read(uword buffer) {
        rp6502_xram.read(buffer, keyboard_at, 32)
    }

    ubyte[8] bit_of = [1, 2, 4, 8, 16, 32, 64, 128]

    const ubyte KEY_A = $04
    const ubyte KEY_B = $05
    const ubyte KEY_C = $06
    const ubyte KEY_D = $07
    const ubyte KEY_E = $08
    const ubyte KEY_F = $09
    const ubyte KEY_G = $0a
    const ubyte KEY_H = $0b
    const ubyte KEY_I = $0c
    const ubyte KEY_J = $0d
    const ubyte KEY_K = $0e
    const ubyte KEY_L = $0f
    const ubyte KEY_M = $10
    const ubyte KEY_N = $11
    const ubyte KEY_O = $12
    const ubyte KEY_P = $13
    const ubyte KEY_Q = $14
    const ubyte KEY_R = $15
    const ubyte KEY_S = $16
    const ubyte KEY_T = $17
    const ubyte KEY_U = $18
    const ubyte KEY_V = $19
    const ubyte KEY_W = $1a
    const ubyte KEY_X = $1b
    const ubyte KEY_Y = $1c
    const ubyte KEY_Z = $1d
    const ubyte KEY_1 = $1e
    const ubyte KEY_2 = $1f
    const ubyte KEY_3 = $20
    const ubyte KEY_4 = $21
    const ubyte KEY_5 = $22
    const ubyte KEY_6 = $23
    const ubyte KEY_7 = $24
    const ubyte KEY_8 = $25
    const ubyte KEY_9 = $26
    const ubyte KEY_0 = $27
    const ubyte KEY_ENTER = $28
    const ubyte KEY_ESCAPE = $29
    const ubyte KEY_BACKSPACE = $2a
    const ubyte KEY_TAB = $2b
    const ubyte KEY_SPACE = $2c
    const ubyte KEY_MINUS = $2d
    const ubyte KEY_EQUAL = $2e
    const ubyte KEY_BRACKET_LEFT = $2f
    const ubyte KEY_BRACKET_RIGHT = $30
    const ubyte KEY_BACKSLASH = $31
    const ubyte KEY_EUROPE_1 = $32
    const ubyte KEY_SEMICOLON = $33
    const ubyte KEY_APOSTROPHE = $34
    const ubyte KEY_GRAVE = $35
    const ubyte KEY_COMMA = $36
    const ubyte KEY_PERIOD = $37
    const ubyte KEY_SLASH = $38
    const ubyte KEY_CAPS_LOCK = $39
    const ubyte KEY_F1 = $3a
    const ubyte KEY_F2 = $3b
    const ubyte KEY_F3 = $3c
    const ubyte KEY_F4 = $3d
    const ubyte KEY_F5 = $3e
    const ubyte KEY_F6 = $3f
    const ubyte KEY_F7 = $40
    const ubyte KEY_F8 = $41
    const ubyte KEY_F9 = $42
    const ubyte KEY_F10 = $43
    const ubyte KEY_F11 = $44
    const ubyte KEY_F12 = $45
    const ubyte KEY_PRINT_SCREEN = $46
    const ubyte KEY_SCROLL_LOCK = $47
    const ubyte KEY_PAUSE = $48
    const ubyte KEY_INSERT = $49
    const ubyte KEY_HOME = $4a
    const ubyte KEY_PAGE_UP = $4b
    const ubyte KEY_DELETE = $4c
    const ubyte KEY_END = $4d
    const ubyte KEY_PAGE_DOWN = $4e
    const ubyte KEY_ARROW_RIGHT = $4f
    const ubyte KEY_ARROW_LEFT = $50
    const ubyte KEY_ARROW_DOWN = $51
    const ubyte KEY_ARROW_UP = $52
    const ubyte KEY_NUM_LOCK = $53
    const ubyte KEY_KEYPAD_DIVIDE = $54
    const ubyte KEY_KEYPAD_MULTIPLY = $55
    const ubyte KEY_KEYPAD_SUBTRACT = $56
    const ubyte KEY_KEYPAD_ADD = $57
    const ubyte KEY_KEYPAD_ENTER = $58
    const ubyte KEY_KEYPAD_1 = $59
    const ubyte KEY_KEYPAD_2 = $5a
    const ubyte KEY_KEYPAD_3 = $5b
    const ubyte KEY_KEYPAD_4 = $5c
    const ubyte KEY_KEYPAD_5 = $5d
    const ubyte KEY_KEYPAD_6 = $5e
    const ubyte KEY_KEYPAD_7 = $5f
    const ubyte KEY_KEYPAD_8 = $60
    const ubyte KEY_KEYPAD_9 = $61
    const ubyte KEY_KEYPAD_0 = $62
    const ubyte KEY_KEYPAD_DECIMAL = $63
    const ubyte KEY_EUROPE_2 = $64
    const ubyte KEY_APPLICATION = $65
    const ubyte KEY_POWER = $66
    const ubyte KEY_KEYPAD_EQUAL = $67
    const ubyte KEY_F13 = $68
    const ubyte KEY_F14 = $69
    const ubyte KEY_F15 = $6a
    const ubyte KEY_F16 = $6b
    const ubyte KEY_F17 = $6c
    const ubyte KEY_F18 = $6d
    const ubyte KEY_F19 = $6e
    const ubyte KEY_F20 = $6f
    const ubyte KEY_F21 = $70
    const ubyte KEY_F22 = $71
    const ubyte KEY_F23 = $72
    const ubyte KEY_F24 = $73
    const ubyte KEY_EXECUTE = $74
    const ubyte KEY_HELP = $75
    const ubyte KEY_MENU = $76
    const ubyte KEY_SELECT = $77
    const ubyte KEY_STOP = $78
    const ubyte KEY_AGAIN = $79
    const ubyte KEY_UNDO = $7a
    const ubyte KEY_CUT = $7b
    const ubyte KEY_COPY = $7c
    const ubyte KEY_PASTE = $7d
    const ubyte KEY_FIND = $7e
    const ubyte KEY_MUTE = $7f
    const ubyte KEY_VOLUME_UP = $80
    const ubyte KEY_VOLUME_DOWN = $81
    const ubyte KEY_LOCKING_CAPS_LOCK = $82
    const ubyte KEY_LOCKING_NUM_LOCK = $83
    const ubyte KEY_LOCKING_SCROLL_LOCK = $84
    const ubyte KEY_KEYPAD_COMMA = $85
    const ubyte KEY_KEYPAD_EQUAL_SIGN = $86
    const ubyte KEY_KANJI1 = $87
    const ubyte KEY_KANJI2 = $88
    const ubyte KEY_KANJI3 = $89
    const ubyte KEY_KANJI4 = $8a
    const ubyte KEY_KANJI5 = $8b
    const ubyte KEY_KANJI6 = $8c
    const ubyte KEY_KANJI7 = $8d
    const ubyte KEY_KANJI8 = $8e
    const ubyte KEY_KANJI9 = $8f
    const ubyte KEY_LANG1 = $90
    const ubyte KEY_LANG2 = $91
    const ubyte KEY_LANG3 = $92
    const ubyte KEY_LANG4 = $93
    const ubyte KEY_LANG5 = $94
    const ubyte KEY_LANG6 = $95
    const ubyte KEY_LANG7 = $96
    const ubyte KEY_LANG8 = $97
    const ubyte KEY_LANG9 = $98
    const ubyte KEY_ALTERNATE_ERASE = $99
    const ubyte KEY_SYSREQ_ATTENTION = $9a
    const ubyte KEY_CANCEL = $9b
    const ubyte KEY_CLEAR = $9c
    const ubyte KEY_PRIOR = $9d
    const ubyte KEY_RETURN = $9e
    const ubyte KEY_SEPARATOR = $9f
    const ubyte KEY_OUT = $a0
    const ubyte KEY_OPER = $a1
    const ubyte KEY_CLEAR_AGAIN = $a2
    const ubyte KEY_CRSEL_PROPS = $a3
    const ubyte KEY_EXSEL = $a4
    const ubyte KEY_CONTROL_LEFT = $e0
    const ubyte KEY_SHIFT_LEFT = $e1
    const ubyte KEY_ALT_LEFT = $e2
    const ubyte KEY_GUI_LEFT = $e3
    const ubyte KEY_CONTROL_RIGHT = $e4
    const ubyte KEY_SHIFT_RIGHT = $e5
    const ubyte KEY_ALT_RIGHT = $e6
    const ubyte KEY_GUI_RIGHT = $e7

    ; ---- gamepads ----
    uword gamepads_at = $ffff

    const ubyte DPAD_UP = $01
    const ubyte DPAD_DOWN = $02
    const ubyte DPAD_LEFT = $04
    const ubyte DPAD_RIGHT = $08
    const ubyte PAD_TYPE_MASK = $30         ; how the face buttons are labelled:
    const ubyte PAD_TYPE_UNKNOWN = $00
    const ubyte PAD_TYPE_WESTERN = $10      ; A south, B east
    const ubyte PAD_TYPE_EASTERN = $20      ; A east, B south
    const ubyte PAD_TYPE_PLAYSTATION = $30  ; cross, circle, square, triangle
    const ubyte PAD_HAS_STICKS = $40
    const ubyte PAD_CONNECTED = $80
    const ubyte LSTICK_UP = $01
    const ubyte LSTICK_DOWN = $02
    const ubyte LSTICK_LEFT = $04
    const ubyte LSTICK_RIGHT = $08
    const ubyte RSTICK_UP = $10
    const ubyte RSTICK_DOWN = $20
    const ubyte RSTICK_LEFT = $40
    const ubyte RSTICK_RIGHT = $80
    const ubyte BTN0_A = $01
    const ubyte BTN0_B = $02
    const ubyte BTN0_C = $04
    const ubyte BTN0_X = $08
    const ubyte BTN0_Y = $10
    const ubyte BTN0_Z = $20
    const ubyte BTN0_L1 = $40
    const ubyte BTN0_R1 = $80
    const ubyte BTN1_L2 = $01
    const ubyte BTN1_R2 = $02
    const ubyte BTN1_SELECT = $04
    const ubyte BTN1_START = $08
    const ubyte BTN1_HOME = $10
    const ubyte BTN1_L3 = $20
    const ubyte BTN1_R3 = $40

    ubyte pad_dpad              ; the direction pad, and what the gamepad is (PAD_...)
    ubyte pad_sticks            ; the two sticks as directions (LSTICK_..., RSTICK_...)
    ubyte pad_btn0
    ubyte pad_btn1
    byte pad_lx                 ; the sticks themselves: -128 left or up, 127 right or down
    byte pad_ly
    byte pad_rx
    byte pad_ry
    ubyte pad_l2                ; the triggers: 0 to 255
    ubyte pad_r2
    ubyte[10] pad_bytes

    ; The four gamepads' state at 40 bytes of XRAM.
    sub gamepads_on(uword address) -> bool {
        gamepads_at = address
        return rp6502_xram.xreg1(0, 0, 2, address)
    }

    ; Read gamepad n (0 to 3) into the pad_ variables: true when it is connected.
    sub gamepad(ubyte n) -> bool {
        rp6502_xram.read(&pad_bytes, gamepads_at + n * $000a, 10)
        pad_dpad = pad_bytes[0]
        pad_sticks = pad_bytes[1]
        pad_btn0 = pad_bytes[2]
        pad_btn1 = pad_bytes[3]
        pad_lx = pad_bytes[4] as byte
        pad_ly = pad_bytes[5] as byte
        pad_rx = pad_bytes[6] as byte
        pad_ry = pad_bytes[7] as byte
        pad_l2 = pad_bytes[8]
        pad_r2 = pad_bytes[9]
        return pad_dpad & PAD_CONNECTED != 0
    }

    ; ---- the mouse ----
    uword mouse_at = $ffff

    const ubyte MOUSE_LEFT = $01
    const ubyte MOUSE_RIGHT = $02
    const ubyte MOUSE_MIDDLE = $04
    const ubyte MOUSE_BACKWARD = $08
    const ubyte MOUSE_FORWARD = $10

    ubyte mouse_buttons
    byte mouse_dx               ; how far it moved since the last mouse(): right and down are positive
    byte mouse_dy
    byte mouse_dwheel           ; the wheel: up is positive
    byte mouse_dpan             ; sideways scrolling: right is positive
    ubyte[6] mouse_bytes
    ubyte[4] mouse_last

    ; The mouse's state at 6 bytes of XRAM.  (In the emulator a click in its window
    ; then takes the mouse; Esc gives it back.)
    sub mouse_on(uword address) -> bool {
        mouse_at = address
        bool taken = rp6502_xram.xreg1(0, 0, 1, address)
        rp6502_xram.read(&mouse_bytes, mouse_at, 6)
        mouse_last[0] = mouse_bytes[1]
        mouse_last[1] = mouse_bytes[2]
        mouse_last[2] = mouse_bytes[3]
        mouse_last[3] = mouse_bytes[4]
        return taken
    }

    ; Read the mouse.  It counts in bytes that roll over, so call this often enough
    ; that it has moved less than 128 in between: every frame, or more often for a
    ; fast hand.  A count is a pixel of a canvas 640 wide.
    sub mouse() {
        rp6502_xram.read(&mouse_bytes, mouse_at, 6)
        mouse_buttons = mouse_bytes[0]
        mouse_dx = (mouse_bytes[1] - mouse_last[0]) as byte
        mouse_dy = (mouse_bytes[2] - mouse_last[1]) as byte
        mouse_dwheel = (mouse_bytes[3] - mouse_last[2]) as byte
        mouse_dpan = (mouse_bytes[4] - mouse_last[3]) as byte
        mouse_last[0] = mouse_bytes[1]
        mouse_last[1] = mouse_bytes[2]
        mouse_last[2] = mouse_bytes[3]
        mouse_last[3] = mouse_bytes[4]
    }

    ; ---- the tablet: a pointer on the canvas ----
    uword tablet_at = $ffff

    const ubyte TABLET_LEFT = $01       ; (the tip of a pen and a finger are the left button)
    const ubyte TABLET_RIGHT = $02
    const ubyte TABLET_MIDDLE = $04
    const ubyte TABLET_BACKWARD = $08
    const ubyte TABLET_FORWARD = $10
    const ubyte TABLET_HOVER = $80      ; it has a place without touching (a mouse always)

    const ubyte CURSOR_OFF = 0
    const ubyte CURSOR_ARROW = 1
    const ubyte CURSOR_CROSSHAIR = 2
    const ubyte CURSOR_IBEAM = 3
    const ubyte CURSOR_HAND = 4
    const ubyte CURSOR_RESIZE_EW = 5
    const ubyte CURSOR_RESIZE_NS = 6
    const ubyte CURSOR_RESIZE_NWSE = 7
    const ubyte CURSOR_RESIZE_NESW = 8
    const ubyte CURSOR_MOVE = 9
    const ubyte CURSOR_NOT_ALLOWED = 10

    uword tablet_x              ; where the pointer is, in pixels of the canvas
    uword tablet_y
    ubyte tablet_flags          ; its buttons, and TABLET_HOVER
    ubyte[8] tablet_bytes
    ubyte[8] tablet_again

    ; The tablet's state at 36 bytes of XRAM (eight contacts; these routines read
    ; the first, which a mouse and a pen move).  The machine then shows a pointer.
    sub tablet_on(uword address) -> bool {
        tablet_at = address
        return rp6502_xram.xreg1(0, 0, 3, address)
    }

    ; Read the pointer.  The machine may write a new place while the old one is being
    ; read, so it is read twice, and a third time when the two differ.
    sub tablet() {
        rp6502_xram.read(&tablet_bytes, tablet_at, 8)
        rp6502_xram.read(&tablet_again, tablet_at, 8)
        ubyte k
        for k in 4 to 7 {
            if tablet_bytes[k] != tablet_again[k] {
                rp6502_xram.read(&tablet_bytes, tablet_at, 8)
                break
            }
        }
        tablet_flags = tablet_bytes[4]
        tablet_x = mkword(tablet_bytes[7] & 15, tablet_bytes[6])
        tablet_y = mkword(tablet_bytes[7] >> 4, tablet_bytes[5])
    }

    ; the pointer's shape (CURSOR_...); CURSOR_OFF hides it
    sub tablet_cursor(ubyte shape) {
        rp6502_xram.poke8(tablet_at, shape)
    }

    ; whether a click on the terminal's text still selects it (true at the start)
    sub tablet_shared(bool shared) {
        rp6502_xram.poke8(tablet_at + 1, shared as ubyte)
    }
}
