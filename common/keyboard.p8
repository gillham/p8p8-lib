; The keyboard scanner on a machine that has none yet: the same routines as where there is
; one (targets/c64/keyboard.p8), and nothing behind them.  AVAILABLE is false, so code
; written
;       if keyboard.AVAILABLE and ...
; is left out of the program; what is called all the same gets no keys.

keyboard {
    %option ignore_unused

    const bool AVAILABLE = false

    const ubyte SHIFT_LEFT = 1
    const ubyte COMMODORE = 2
    const ubyte CONTROL = 4
    const ubyte SHIFT_RIGHT = 8
    const ubyte ALT = 16
    const ubyte SHIFT = SHIFT_LEFT | SHIFT_RIGHT

    const ubyte REPEAT_NONE = 0
    const ubyte REPEAT_SOME = 1
    const ubyte REPEAT_ALL = 2

    ubyte repeat_keys = REPEAT_SOME
    ubyte repeat_delay = 24
    ubyte repeat_rate = 3
    bool active = false
    bool ghosted = false
    ubyte position = 0
    uword lost = 0

    sub on() {
    }

    sub off() {
    }

    sub start() {
    }

    sub step() {
    }

    sub get() -> ubyte, ubyte, ubyte {
        return 0, 0, 0
    }

    sub wait() -> ubyte, ubyte, ubyte {
        return 0, 0, 0
    }

    sub waiting() -> bool {
        return false
    }

    sub flush() {
    }

    sub mods() -> ubyte {
        return 0
    }

    sub down(ubyte code) -> bool {
        return false
    }

    sub matrix() -> ^^ubyte {
        return 0
    }
}
