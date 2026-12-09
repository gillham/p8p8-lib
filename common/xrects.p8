; A stack of rectangles of main memory in a region of extended memory (xmem): what is
; under a menu, a dialog or a window is saved before it is drawn and restored when it
; goes, without a buffer in main memory.
;
; A rectangle is height rows of width bytes, each row stride bytes after the one before
; (40 on a screen of 40 columns).  A screen's characters and its colours are two
; rectangles: save both, restore both (the colours first).
;
; The stack's state is 14 bytes of the caller's (ubyte[xrects.STATE] saved), whose
; address every routine takes first.
;
;       ubyte[xrects.STATE] saved
;       if xrects.open(&saved, "saved", 16384) { ... }
;       void xrects.save(&saved, $0400 + 5*40 + 10, 20, 8, 40)      ; before the menu
;       void xrects.restore(&saved)                                     ; it is gone again

%import xmem

xrects {
    %option ignore_unused

    const ubyte STATE = 14
    const ubyte S_BASE = 0          ; where the region is
    const ubyte S_SIZE = 4          ; how large
    const ubyte S_TOP = 8           ; how many bytes are on the stack
    const ubyte S_COUNT = 12        ; how many rectangles

    ; behind each rectangle's bytes: where it came from
    const ubyte RECORD = 6
    ubyte[RECORD] record            ; address (2), width, height, stride (2)

    ; A stack in a region that the caller has: empty.
    sub make(uword state, long base, long size) {
        pokel(state + S_BASE, base)
        pokel(state + S_SIZE, size)
        pokel(state + S_TOP, 0)
        pokew(state + S_COUNT, 0)
    }

    ; A stack in a scratch region of this name (xmem.reserve).  False when there is no
    ; room for it.
    sub open(uword state, str name, long size) -> bool {
        long base = xmem.reserve(name, size)
        make(state, base, size)
        if base == 0 {
            pokel(state + S_SIZE, 0)
            return false
        }
        return true
    }

    ; Saves a rectangle.  False, and nothing saved, when the stack has no room for it:
    ; it takes width * height bytes and 6 more.
    sub save(uword state, uword address, ubyte width, ubyte height, uword stride) -> bool {
        long top = peekl(state + S_TOP)
        uword bytes = width as uword * height
        if top + bytes + RECORD > peekl(state + S_SIZE)
            return false
        long at = peekl(state + S_BASE) + top
        xdev.stash_rect(address, width, height, stride, at)
        pokew(&record, address)
        record[2] = width
        record[3] = height
        pokew(&record + 4, stride)
        xdev.stash(&record, at + bytes, RECORD)
        pokel(state + S_TOP, top + bytes + RECORD)
        pokew(state + S_COUNT, peekw(state + S_COUNT) + 1)
        return true
    }

    ; Puts the rectangle that was saved last back where it came from, and takes it off
    ; the stack.  False when the stack is empty.
    sub restore(uword state) -> bool {
        return take(state, true)
    }

    ; Takes the last rectangle off the stack without putting it back.
    sub drop(uword state) -> bool {
        return take(state, false)
    }

    sub take(uword state, bool restore) -> bool {
        if peekw(state + S_COUNT) == 0
            return false
        long top = peekl(state + S_TOP) - RECORD
        long base = peekl(state + S_BASE)
        xdev.fetch(&record, base + top, RECORD)
        top -= record[2] as uword * record[3]
        if restore
            xdev.fetch_rect(peekw(&record), record[2], record[3], peekw(&record + 4), base + top)
        pokel(state + S_TOP, top)
        pokew(state + S_COUNT, peekw(state + S_COUNT) - 1)
        return true
    }

    ; how many rectangles are on the stack
    sub depth(uword state) -> uword {
        return peekw(state + S_COUNT)
    }

    sub room(uword state) -> long {
        return peekl(state + S_SIZE) - peekl(state + S_TOP)
    }

    sub clear(uword state) {
        pokel(state + S_TOP, 0)
        pokew(state + S_COUNT, 0)
    }
}
