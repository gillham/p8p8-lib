; A stream of bytes in a region of extended memory (xmem): bytes are appended at its end
; and read at any position.  For what is longer than main memory has room for: a
; download, a file on its way from one device to another, a log.
;
; A stream's state is 12 bytes of the caller's (ubyte[xstream.STATE] download), whose
; address every routine takes first.  Lengths and positions are longs.
;
;       ubyte[xstream.STATE] download
;       if xstream.open(&download, "download", 200000) { ... }
;       void xstream.append(&download, buffer, received)
;       got = xstream.read(&download, position, buffer, 512)

%import xmem

xstream {
    %option ignore_unused

    const ubyte STATE = 12
    const ubyte S_BASE = 0          ; where the region is
    const ubyte S_SIZE = 4          ; how large
    const ubyte S_LENGTH = 8        ; how many bytes are in the stream

    ; A stream in a region that the caller has: empty.
    sub make(uword state, long base, long size) {
        pokel(state + S_BASE, base)
        pokel(state + S_SIZE, size)
        pokel(state + S_LENGTH, 0)
    }

    ; A stream in a scratch region of this name (xmem.reserve).  False when there is no
    ; room for it (xmem.require() then says what the program needs).
    sub open(uword state, str name, long size) -> bool {
        long base = xmem.reserve(name, size)
        make(state, base, size)
        if base == 0 {
            pokel(state + S_SIZE, 0)
            return false
        }
        return true
    }

    ; A stream in a kept region of this name (xmem.keep): what an earlier run or another
    ; program left in it is the stream's contents (xmem.found says whether there was
    ; one, xmem.region_id what it said it was).  keep() writes its length down.
    sub open_kept(uword state, str name, long size) -> bool {
        long base = xmem.keep(name, size)
        make(state, base, size)
        if base == 0 {
            pokel(state + S_SIZE, 0)
            return false
        }
        if xmem.found {
            pokel(state + S_SIZE, xmem.region_size)
            pokel(state + S_LENGTH, xmem.region_used)
        }
        return true
    }

    ; Writes a kept stream's length into the catalog, with a number that says what the
    ; bytes are: from then on another program finds them.
    sub keep(uword state, str name, uword id) {
        xmem.set_used(name, peekl(state + S_LENGTH), id)
    }

    ; Bytes at the stream's end.  False, and nothing appended, when they do not fit.
    sub append(uword state, uword address, uword count) -> bool {
        long length = peekl(state + S_LENGTH)
        if length + count > peekl(state + S_SIZE)
            return false
        xmem.stash(address, peekl(state + S_BASE) + length, count)
        pokel(state + S_LENGTH, length + count)
        return true
    }

    ; Up to count bytes from a position; returns how many there were.
    sub read(uword state, long position, uword address, uword count) -> uword {
        long left = peekl(state + S_LENGTH) - position
        if left <= 0
            return 0
        if left < count
            count = lsw(left)
        xmem.fetch(address, peekl(state + S_BASE) + position, count)
        return count
    }

    sub length(uword state) -> long {
        return peekl(state + S_LENGTH)
    }

    sub room(uword state) -> long {
        return peekl(state + S_SIZE) - peekl(state + S_LENGTH)
    }

    ; the last count bytes are taken off again (all of them when there are no more)
    sub truncate(uword state, long length) {
        if length < peekl(state + S_LENGTH)
            pokel(state + S_LENGTH, length)
    }

    sub clear(uword state) {
        pokel(state + S_LENGTH, 0)
    }
}
