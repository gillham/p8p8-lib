; The keyboard scanner's inside (block kcore), in Prog8: what a scan makes of the
; keyboard, for any machine.  A machine with a 6502 has the same in assembly
; (shared_keyboard_core6502.p8, which its keyboard_core.p8 imports); what one does the
; other must do.  See shared_keyboard.p8 for what this is for.

kcore {
    %option ignore_unused

    const ubyte QUEUE = 16              ; (a power of two)
    const ubyte NO_KEY = 255

    ubyte[kdev.ROWS] held               ; the keyboard as of the last scan that counted
    ubyte held_mods

    ubyte[QUEUE] q_code
    ubyte[QUEUE] q_mods
    ubyte q_in
    ubyte q_out

    ubyte repeat_code = NO_KEY          ; the key pressed last, while it is held
    ubyte repeat_count

    sub start() {
        ubyte i
        for i in 0 to kdev.ROWS - 1
            held[i] = 0
        held_mods = 0
        q_in = 0
        q_out = 0
        repeat_code = NO_KEY
        keyboard.ghosted = false
        keyboard.lost = 0
    }

    sub down(ubyte code) -> bool {
        return (held[code >> 3] >> (code & 7)) & 1 != 0
    }

    ; One scan.
    sub step() {
        if not kdev.read()
            return                              ; (a joystick on the same lines)
        ubyte r
        bool same = true
        for r in 0 to kdev.ROWS - 1 {
            if kdev.now[r] != held[r]
                same = false
        }
        if same {
            again()
            return
        }
        ; three keys at the corners of a rectangle make the fourth look pressed: two rows
        ; with two keys in the same places cannot be told apart from that
        ; (kdev.GHOSTS 0: a keyboard whose keys report themselves has no such thing)
        ubyte r2
        if kdev.GHOSTS != 0 {
            for r in 0 to kdev.ROWS - 2 {
                if kdev.now[r] != 0 {
                    for r2 in r + 1 to kdev.ROWS - 1 {
                        ubyte both = kdev.now[r] & kdev.now[r2]
                        if both & (both - 1) != 0 {
                            keyboard.ghosted = true
                            return
                        }
                    }
                }
            }
        }
        keyboard.ghosted = false
        ; who is held; and a modifier is no event: it counts as held before
        held_mods = 0
        for r in 0 to kdev.MODS - 1 {
            r2 = kdev.mod_row[r]
            held[r2] |= kdev.mod_mask[r]
            if kdev.now[r2] & kdev.mod_mask[r] != 0
                held_mods |= kdev.mod_bit[r]
        }
        ; every key that is down and was not
        for r in 0 to kdev.ROWS - 1 {
            ubyte fresh = kdev.now[r] & ~held[r]
            held[r] = kdev.now[r]
            ubyte code = r * 8
            while fresh != 0 {
                if fresh & 1 != 0 {
                    repeat_code = code
                    repeat_count = keyboard.repeat_delay
                    put(code)
                }
                fresh >>= 1
                code++
            }
        }
        if repeat_code != NO_KEY and not down(repeat_code)
            repeat_code = NO_KEY                ; (the key pressed last was let go)
    }

    sub again() {
        if repeat_code == NO_KEY or keyboard.repeat_keys == keyboard.REPEAT_NONE
            return
        repeat_count--
        if repeat_count != 0
            return
        repeat_count = keyboard.repeat_rate
        if keyboard.repeat_keys == keyboard.REPEAT_SOME {
            ubyte i
            for i in 0 to kdev.REPEATS - 1 {
                if kdev.repeats[i] == repeat_code {
                    put(repeat_code)
                    return
                }
            }
            return
        }
        put(repeat_code)
    }

    ; an event into the queue (lost when the queue is full)
    sub put(ubyte code) {
        q_code[q_in] = code
        q_mods[q_in] = held_mods
        ubyte next = (q_in + 1) & (QUEUE - 1)
        if next == q_out {
            keyboard.lost++
            return
        }
        q_in = next
    }
}
