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
%import keyboard_core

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

    ubyte repeat_keys = REPEAT_SOME
    ubyte repeat_delay = 24             ; scans before a held key repeats (a scan: 1/60 s)
    ubyte repeat_rate = 3               ; and between its repeats

    bool active = false                 ; on() was called
    bool ghosted                        ; the last scan was left out: it could not be told
                                        ; which keys were down
    ubyte position                      ; the matrix place of the event that get() gave last
    uword lost                          ; events that found the queue full (the program was
                                        ; not taking them fast enough)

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
        kcore.start()
    }

    ; The next key: what it types, which key it is, and the modifiers that were held when
    ; it went down.  0, 0, 0 when no key is waiting.
    sub get() -> ubyte, ubyte, ubyte {
        if kcore.q_in == kcore.q_out
            return 0, 0, 0
        position = kcore.q_code[kcore.q_out]
        ubyte with = kcore.q_mods[kcore.q_out]
        kcore.q_out = (kcore.q_out + 1) & (kcore.QUEUE - 1)
        return kdev.typed_of(position, with), kdev.key_of(position), with
    }

    ; The same, waiting until there is one.
    sub wait() -> ubyte, ubyte, ubyte {
        while kcore.q_in == kcore.q_out {
        }
        ubyte typed
        ubyte key
        ubyte with
        typed, key, with = get()
        return typed, key, with
    }

    sub waiting() -> bool {
        return kcore.q_in != kcore.q_out
    }

    sub flush() {
        kcore.q_out = kcore.q_in
    }

    ; the modifiers that are held now
    sub mods() -> ubyte {
        return kcore.held_mods
    }

    ; Is the key at this place of the matrix (row * 8 + bit) down?  For games: several
    ; keys at once.  kdev has the places of this machine's keys.
    sub down(ubyte code) -> bool {
        return kcore.down(code)
    }

    ; the whole keyboard: kdev.ROWS bytes, a bit set for each key that is down
    sub matrix() -> ^^ubyte {
        return &kcore.held
    }

    ; One scan.  The machine's interrupt calls this while the scanner is on.
    sub step() {
        kcore.step()
    }
}
