; Game controllers and the keyboard as pads, for programs of the host library (see docs/host_sdk.md).
; A pad is a word of buttons that are held, read once a frame:
;
;     host_input.init()
;     repeat {
;         host_input.update()
;         if host_input.pads[0] & host_input.A != 0 ...
;     }
;
; Pad 0 to 3 are the controllers in the order SDL found them; one that is plugged in later takes the
; first free place, one that is pulled out leaves its place empty.  The keyboard is added to pad 0
; (keys_pad says to which, or 255 for none): the arrow keys, Z or the space bar for A, X for B,
; A and S for X and Y, the enter key for START, the escape key for SELECT, Q and W for L and R.
; (Enter with Alt or Command changes to the whole screen and back, and is not START then.)
; The keyboard needs a window (txt makes one at its first use); controllers do not.

%import host
%link "SDL2"

host_input {
    %option ignore_unused

    ; the bits of a pad
    const uword UP = 1
    const uword DOWN = 2
    const uword LEFT = 4
    const uword RIGHT = 8
    const uword A = 16
    const uword B = 32
    const uword X = 64
    const uword Y = 128
    const uword START = 256
    const uword SELECT = 512
    const uword L = 1024
    const uword R = 2048
    const uword GUIDE = 4096
    const uword LSTICK = 8192
    const uword RSTICK = 16384

    const ubyte PADS = 4
    uword[PADS] pads                ; the buttons held, after update()
    uword[PADS] pressed             ; those that were not held at the update() before
    ubyte keys_pad = 0              ; the pad the keyboard is added to, 255: none
    word stick_threshold = 12000    ; how far the left stick must be pushed to count as a direction (of 32767)

    ; the axes of axis()
    const ubyte AXIS_LEFT_X = 0
    const ubyte AXIS_LEFT_Y = 1
    const ubyte AXIS_RIGHT_X = 2
    const ubyte AXIS_RIGHT_Y = 3
    const ubyte AXIS_TRIGGER_LEFT = 4
    const ubyte AXIS_TRIGGER_RIGHT = 5

    ; keys of key(): SDL's scancodes, which name a key by its place on the keyboard
    const ubyte KEY_A = 4               ; the letters follow: B is 5 ... Z is 29
    const ubyte KEY_1 = 30              ; 2 is 31 ... 9 is 38, 0 is 39
    const ubyte KEY_ENTER = 40
    const ubyte KEY_ESCAPE = 41
    const ubyte KEY_BACKSPACE = 42
    const ubyte KEY_TAB = 43
    const ubyte KEY_SPACE = 44
    const ubyte KEY_F1 = 58             ; F2 is 59 ... F12 is 69
    const ubyte KEY_RIGHT = 79
    const ubyte KEY_LEFT = 80
    const ubyte KEY_DOWN = 81
    const ubyte KEY_UP = 82
    const ubyte KEY_LCTRL = 224
    const ubyte KEY_LSHIFT = 225
    const ubyte KEY_LALT = 226
    const ubyte KEY_LGUI = 227          ; the Command key, the Windows key
    const ubyte KEY_RCTRL = 228
    const ubyte KEY_RSHIFT = 229
    const ubyte KEY_RALT = 230
    const ubyte KEY_RGUI = 231

    ; ---- SDL2, what is used of it ----
    extsub SDL_InitSubSystem(long flags) -> long
    extsub SDL_NumJoysticks() -> long
    extsub SDL_IsGameController(long index) -> long
    extsub SDL_GameControllerOpen(long index) -> pointer
    extsub SDL_GameControllerClose(pointer controller)
    extsub SDL_GameControllerGetAttached(pointer controller) -> long
    extsub SDL_GameControllerGetButton(pointer controller, long button) -> ubyte
    extsub SDL_GameControllerGetAxis(pointer controller, long axis) -> word
    extsub SDL_GameControllerName(pointer controller) -> pointer
    extsub SDL_GameControllerGetJoystick(pointer controller) -> pointer
    extsub SDL_GameControllerUpdate()
    extsub SDL_JoystickInstanceID(pointer joystick) -> long
    extsub SDL_JoystickGetDeviceInstanceID(long index) -> long
    extsub SDL_GetKeyboardState(pointer count) -> pointer
    extsub SDL_PumpEvents()

    const long SDL_INIT_GAMECONTROLLER = $2000

    pointer[PADS] controllers           ; SDL's, or 0 for a free place
    long[PADS] instances                ; which device each is
    bool started
    ubyte until_scan                    ; update() looks for new controllers now and then
    ^^ubyte keyboard                    ; SDL's table of keys held, by scancode
    bool enter_taken                    ; Enter went down with Alt or Command and is still held

    ; SDL's button numbers for the bits from A on: A B X Y START BACK(select) L R GUIDE and the sticks
    ubyte[] button_of = [0, 1, 2, 3, 6, 4, 9, 10, 5, 7, 8]
    ; and for UP DOWN LEFT RIGHT
    ubyte[] dpad_of = [11, 12, 13, 14]
    ; the keys of the keyboard's pad, for the bits from UP on (two keys for A)
    ubyte[] key_of = [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, 29, 27, 4, 22, KEY_ENTER, KEY_ESCAPE, 20, 26]

    sub init() {
        ; -- controllers are looked for; safe to call again
        if not started {
            started = true
            void SDL_InitSubSystem(SDL_INIT_GAMECONTROLLER)
        }
        scan()
    }

    sub scan() {
        ; -- places for the controllers that are plugged in and have none yet
        long found = SDL_NumJoysticks()
        long index = 0
        ubyte place
        while index < found {
            if SDL_IsGameController(index) != 0 {
                long id = SDL_JoystickGetDeviceInstanceID(index)
                bool known = false
                for place in 0 to PADS - 1 {
                    if controllers[place] != 0 and instances[place] == id
                        known = true
                }
                if not known {
                    for place in 0 to PADS - 1 {
                        if controllers[place] == 0 {
                            controllers[place] = SDL_GameControllerOpen(index)
                            instances[place] = id
                            break
                        }
                    }
                }
            }
            index++
        }
    }

    sub update() {
        ; -- the pads as they are now; once a frame
        ubyte place
        if not host.script_asked
            host.script_start()
        if host.scripted {
            ; (a run by a script, for tests: the pads are the script's)
            for place in 0 to PADS - 1 {
                pressed[place] = host.test_pads[place] & ~pads[place]
                pads[place] = host.test_pads[place]
            }
            return
        }
        if not started
            init()
        SDL_PumpEvents()
        SDL_GameControllerUpdate()
        if until_scan == 0 {
            until_scan = 30
            scan()
        }
        until_scan--
        ubyte k
        uword held
        uword bit
        pointer c
        for place in 0 to PADS - 1 {
            held = 0
            c = controllers[place]
            if c != 0 and SDL_GameControllerGetAttached(c) == 0 {
                SDL_GameControllerClose(c)
                controllers[place] = 0
                c = 0
            }
            if c != 0 {
                bit = UP
                for k in 0 to 3 {
                    if SDL_GameControllerGetButton(c, dpad_of[k]) != 0
                        held |= bit
                    bit <<= 1
                }
                for k in 0 to len(button_of) - 1 {
                    if SDL_GameControllerGetButton(c, button_of[k]) != 0
                        held |= bit
                    bit <<= 1
                }
                ; the left stick is a direction pad too
                word along = SDL_GameControllerGetAxis(c, AXIS_LEFT_X)
                word down = SDL_GameControllerGetAxis(c, AXIS_LEFT_Y)
                if along < -stick_threshold
                    held |= LEFT
                if along > stick_threshold
                    held |= RIGHT
                if down < -stick_threshold
                    held |= UP
                if down > stick_threshold
                    held |= DOWN
            }
            if place == keys_pad {
                keyboard = SDL_GetKeyboardState(0)
                if keyboard != 0 {
                    bit = UP
                    for k in 0 to len(key_of) - 1 {
                        if keyboard[key_of[k]] != 0
                            held |= bit
                        bit <<= 1
                    }
                    if keyboard[KEY_SPACE] != 0
                        held |= A
                    ; Enter with Alt or Command is the key for the whole screen (host.p8) and not
                    ; START: not while one of them is down, and not until Enter has been let go
                    if keyboard[KEY_ENTER] == 0
                        enter_taken = false
                    else if keyboard[KEY_LALT] != 0 or keyboard[KEY_RALT] != 0 or keyboard[KEY_LGUI] != 0 or keyboard[KEY_RGUI] != 0
                        enter_taken = true
                    if enter_taken
                        held &= ~START
                }
            }
            pressed[place] = held & ~pads[place]
            pads[place] = held
        }
    }

    sub connected(ubyte place) -> bool {
        ; -- is a controller in this place?
        return place < PADS and controllers[place] != 0
    }

    sub count() -> ubyte {
        ; -- how many controllers have a place
        ubyte place
        ubyte total = 0
        for place in 0 to PADS - 1 {
            if controllers[place] != 0
                total++
        }
        return total
    }

    sub name(ubyte place) -> ^^ubyte {
        ; -- the controller's name as SDL has it, or an empty string
        if place < PADS and controllers[place] != 0 {
            ^^ubyte text = SDL_GameControllerName(controllers[place])
            if text != 0
                return text
        }
        return ""
    }

    sub axis(ubyte place, ubyte which) -> word {
        ; -- a stick's place, -32768 to 32767 (0 in the middle), or a trigger's, 0 to 32767; see AXIS_
        if place < PADS and controllers[place] != 0
            return SDL_GameControllerGetAxis(controllers[place], which)
        return 0
    }

    sub key(ubyte code) -> bool {
        ; -- is this key held?  (after update(); see KEY_)
        return keyboard != 0 and keyboard[code] != 0
    }
}
