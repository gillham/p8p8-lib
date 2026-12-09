; A keyboard scanner: keys as events, with the modifiers that were held when each went
; down, and the state of the whole keyboard.  A program turns it on; while it is on it
; reads the keyboard in place of the KERNAL.
;
;       keyboard.on()
;       ...
;       ubyte typed, key, mods = keyboard.get()     ; 0, 0, 0: none waiting
;       if key == 's' and mods & keyboard.CONTROL != 0 ...
;       ...
;       keyboard.off()
;
; An event is three things.  `typed` is what the key types with its modifiers, as the
; KERNAL has it ($0d Return, $1d cursor right, $85 F1; 0 when it types nothing).  `key`
; is which key it is, without modifiers: C= with X is 'x', CTRL with S is 's', a cursor
; key is its own code.  `mods` is who was held: SHIFT_LEFT, COMMODORE, CONTROL,
; SHIFT_RIGHT, ALT.  keyboard.position is the key's place in the matrix, row * 8 + bit.
;
; The machine is behind the module keyboard_device (block kdev): reading the matrix, and
; its tables.  This part makes events of what changed between two scans and touches no
; hardware.  (docs/KEYBOARD-DESIGN.md of the compiler has the design.)

%import keyboard_device

keyboard {
    %option ignore_unused

    const bool AVAILABLE = true         ; (a machine without a scanner has false here)

    ; the modifiers (C64 OS's bits, then what other machines have)
    const ubyte SHIFT_LEFT = 1
    const ubyte COMMODORE = 2
    const ubyte CONTROL = 4
    const ubyte SHIFT_RIGHT = 8
    const ubyte ALT = 16
    const ubyte SHIFT = SHIFT_LEFT | SHIFT_RIGHT

    ; which keys repeat while they are held
    const ubyte REPEAT_NONE = 0
    const ubyte REPEAT_SOME = 1         ; space, DEL and the cursor keys, as the KERNAL does
    const ubyte REPEAT_ALL = 2

    const ubyte QUEUE = 16              ; (a power of two)
    const ubyte NO_KEY = 255

    ubyte repeat_keys = REPEAT_SOME
    ubyte repeat_delay = 24             ; scans before a held key repeats (a scan: 1/60 s)
    ubyte repeat_rate = 3               ; and between its repeats

    bool active = false                 ; on() was called
    bool ghosted                        ; the last scan was left out: it could not be told
                                        ; which keys were down
    ubyte position                      ; the matrix place of the event that get() gave last
    uword lost                          ; events that found the queue full (the program was
                                        ; not taking them fast enough)

    ubyte[kdev.ROWS] held               ; the keyboard as of the last scan that counted
    ubyte[kdev.ROWS] now
    ubyte[kdev.ROWS] mod_mask           ; the modifier keys' bits in each row
    ubyte held_mods

    ubyte[QUEUE] q_code
    ubyte[QUEUE] q_mods
    ubyte q_in
    ubyte q_out

    ubyte repeat_code = NO_KEY          ; the key pressed last, while it is held
    ubyte repeat_count

    ubyte[] bits = [1, 2, 4, 8, 16, 32, 64, 128]

    ; The scanner reads the keyboard from now on, from the machine's interrupt, and the
    ; KERNAL does not (its buffer gets no keys: read them here).
    sub on() {
        start()
        kdev.hook()
        active = true
    }

    ; The KERNAL's keyboard again, as it was.
    sub off() {
        if active
            kdev.unhook()
        active = false
    }

    ; For a program with an interrupt routine of its own: start() once, and then step()
    ; from that routine at every interrupt, in place of on().
    sub start() {
        ubyte i
        for i in 0 to kdev.ROWS - 1 {
            held[i] = 0
            mod_mask[i] = 0
        }
        for i in 0 to kdev.MODS - 1
            mod_mask[kdev.mod_code[i] >> 3] |= bits[kdev.mod_code[i] & 7]
        held_mods = 0
        q_in = 0
        q_out = 0
        repeat_code = NO_KEY
        ghosted = false
        lost = 0
    }

    ; The next key: what it types, which key it is, and the modifiers that were held when
    ; it went down.  0, 0, 0 when no key is waiting.
    sub get() -> ubyte, ubyte, ubyte {
        if q_in == q_out
            return 0, 0, 0
        position = q_code[q_out]
        ubyte with = q_mods[q_out]
        q_out = (q_out + 1) & (QUEUE - 1)
        return kdev.typed_of(position, with), kdev.key_of(position), with
    }

    ; The same, waiting until there is one.
    sub wait() -> ubyte, ubyte, ubyte {
        while q_in == q_out {
        }
        ubyte typed
        ubyte key
        ubyte with
        typed, key, with = get()
        return typed, key, with
    }

    sub waiting() -> bool {
        return q_in != q_out
    }

    sub flush() {
        q_out = q_in
    }

    ; the modifiers that are held now
    sub mods() -> ubyte {
        return held_mods
    }

    ; Is the key at this place of the matrix (row * 8 + bit) down?  For games: several
    ; keys at once.  kdev has the places of this machine's keys.
    sub down(ubyte code) -> bool {
        return held[code >> 3] & bits[code & 7] != 0
    }

    ; the whole keyboard: kdev.ROWS bytes, a bit set for each key that is down
    sub matrix() -> ^^ubyte {
        return &held
    }

    ; One scan.  The machine's interrupt calls this while the scanner is on.
    sub step() {
        if not kdev.read(&now)
            return                              ; (a joystick on the same lines)
        ubyte r
        bool same = true
        for r in 0 to kdev.ROWS - 1 {
            if now[r] != held[r]
                same = false
        }
        if same {
            again()
            return
        }
        ; three keys at the corners of a rectangle make the fourth look pressed: two rows
        ; with two keys in the same places cannot be told apart from that
        ubyte r2
        for r in 0 to kdev.ROWS - 2 {
            if now[r] != 0 {
                for r2 in r + 1 to kdev.ROWS - 1 {
                    ubyte both = now[r] & now[r2]
                    if both & (both - 1) != 0 {
                        ghosted = true
                        return
                    }
                }
            }
        }
        ghosted = false
        ; who is held
        ubyte with = 0
        for r in 0 to kdev.MODS - 1 {
            if now[kdev.mod_code[r] >> 3] & bits[kdev.mod_code[r] & 7] != 0
                with |= kdev.mod_bit[r]
        }
        held_mods = with
        ; every key that is down and was not
        for r in 0 to kdev.ROWS - 1 {
            ubyte fresh = now[r] & ~held[r] & ~mod_mask[r]
            held[r] = now[r]
            if fresh != 0 {
                ubyte b
                for b in 0 to 7 {
                    if fresh & bits[b] != 0 {
                        repeat_code = r * 8 + b
                        repeat_count = repeat_delay
                        put(repeat_code)
                    }
                }
            }
        }
        if repeat_code != NO_KEY and not down(repeat_code)
            repeat_code = NO_KEY                ; (the key pressed last was let go)
    }

    ; ---- inside ----

    sub again() {
        if repeat_code == NO_KEY or repeat_keys == REPEAT_NONE
            return
        repeat_count--
        if repeat_count != 0
            return
        repeat_count = repeat_rate
        if repeat_keys == REPEAT_SOME {
            ubyte key = kdev.key_of(repeat_code)
            if key != $20 and key != $14 and key != $11 and key != $1d
                return
        }
        put(repeat_code)
    }

    ; an event into the queue (lost when the queue is full)
    sub put(ubyte code) {
        ubyte next = (q_in + 1) & (QUEUE - 1)
        if next == q_out {
            lost++
            return
        }
        q_code[q_in] = code
        q_mods[q_in] = held_mods
        q_in = next
    }
}
