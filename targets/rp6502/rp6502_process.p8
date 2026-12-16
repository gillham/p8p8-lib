; The Picocomputer 6502: what the program was started with, and starting another.
;
;   ubyte count = rp6502_process.args()             ; 1 or more: the first is the ROM's own path
;   txt.print(rp6502_process.arg(1))                ; "" for one that is not there
;   void rp6502_process.exec("MSC0:/games/hopper.rp6502")   ; comes back only when it could not
;
; (The machine's manual, "API": ARGV and EXEC.)  The arguments take 512 bytes of the
; program's memory, which is why they are a module of their own.

%import syslib

rp6502_process {
    %option no_symbol_prefixing, ignore_unused

    const uword ROOM = 512
    uword data = memory("rp6502_args", ROOM, 1)
    uword size                  ; the bytes of the arguments, 0 before args()
    ubyte count

    ; How many arguments there are.  The first, arg(0), is the path of the ROM itself.
    sub args() -> ubyte {
        if size == 0 {
            word got = rp6502.api(rp6502.OP_ARGV)
            if got <= 0 or (got as uword) > ROOM {
                rp6502.drop()
                return 0
            }
            size = got as uword
            rp6502.pull_bytes(data, size)
            ; a table of offsets that ends with 0, then the strings
            count = 0
            while peekw(data + count * $0002) != 0
                count++
        }
        return count
    }

    sub arg(ubyte n) -> str {
        if n >= args()
            return ""
        return data + peekw(data + n * $0002)
    }

    ; Start another ROM in place of this one, with up to three arguments (0 for the
    ; ones that are not given).  The call comes back only when it could not start it:
    ; rp6502.ria_errno says why.
    sub exec(str path) -> bool {
        return exec_with(path, 0, 0, 0)
    }

    sub exec_with(str path, str first, str second, str third) -> bool {
        uword[4] texts
        texts[0] = path
        texts[1] = first
        texts[2] = second
        texts[3] = third
        ubyte given = 1
        while given < 4 and texts[given] != 0
            given++
        ; The layout of ARGV, straight onto the system's stack, the end first: the
        ; strings from the last to the first, then the table of where each is (a 0
        ; ends it, and it is pushed first).  Nothing is copied, so an argument may be
        ; one of this program's own (arg(0) to start itself again).
        uword[4] places
        uword at = (given + 1) * $0002
        ubyte k
        for k in 0 to given - 1 {
            places[k] = at
            at += length(texts[k]) + 1
        }
        if at > ROOM
            return false
        k = given
        while k != 0 {
            k--
            rp6502.push_stringz(texts[k])
        }
        rp6502.push_word(0)
        k = given
        while k != 0 {
            k--
            rp6502.push_word(places[k])
        }
        return rp6502.api(rp6502.OP_EXEC) >= 0
    }

    sub length(uword text) -> ubyte {
        ubyte n = 0
        while text[n] != 0
            n++
        return n
    }
}
