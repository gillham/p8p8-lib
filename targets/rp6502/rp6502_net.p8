; TCP connections on a Picocomputer 6502 with Wi-Fi (the RIA W; the machine's manual,
; "Modem Emulation").  Up to four at a time, to a host by name or address, or waiting
; for a call on a port.  The data is the connection's own bytes: nothing is added or
; taken (no telnet, and no "+++").
;
;   ubyte c = rp6502_net.connect("example.com", 80)     ; rp6502_net.NONE: it could not
;   if c != rp6502_net.NONE {
;       void rp6502_net.send_all(c, "GET / HTTP/1.0\r\n\r\n", 18)
;       repeat {
;           uword got = rp6502_net.recv(c, &buffer, 200)    ; 0: nothing has come yet
;           ...
;           if got == 0 and not rp6502_net.connected(c)
;               break                                        ; the other side has closed
;       }
;       rp6502_net.close(c)
;   }
;
; The machine has no sockets as such: it has modems that dial a host instead of a
; telephone number, and this module works one for each connection ("AT:" opened as a
; file, set to plain TCP, without echo and without the escape characters, then
; "ATDhost:port").  The Wi-Fi itself is set up in the machine's monitor (SET SSID, SET
; PASS).  The emulator has no network: there connect() gives NONE.
;
; What a modem cannot say apart from the data: that the other side has closed.  It puts
; the words NO CARRIER on a line of their own behind the last of the data, and this
; module takes them for the end when a read ends with them.  A peer that sends those
; very bytes last and then waits would be taken for gone; one that closes is seen
; rightly.  Read with a buffer of 16 bytes or more, so that the words come in one piece
; and are taken out of what recv() gives.

%import syslib
%import diskio
%import conv

rp6502_net {
    %option no_symbol_prefixing, ignore_unused

    const ubyte NONE = 255
    const ubyte CONNECTIONS = 4
    const uword DIAL_FRAMES = 1800          ; how long connect() waits: 30 seconds

    ubyte[CONNECTIONS] files = [255, 255, 255, 255]     ; each connection's descriptor
    ubyte[CONNECTIONS] open_now             ; 1: connected, 0: not (closed by the other side, or never)
    ubyte[CONNECTIONS] seen                 ; how much of the closing words the data has just ended with
    ubyte last_error                        ; why the last connect() or listen() failed: the system's errno, or a result of the modem's

    const ubyte RESULT_NO_CARRIER = 3       ; (the modem's own numbers, in last_error from 128 on)
    const ubyte RESULT_ERROR = 4
    const ubyte RESULT_TIMEOUT = 100

    str closing = "\r\nNO CARRIER\r\n"
    ubyte[80] line

    ; Is there a network at all (a radio in the machine)?
    sub available() -> bool {
        ubyte fd = diskio.open("AT:", diskio.O_RDWR)
        if fd == diskio.NONE
            return false
        diskio.close(fd)
        return true
    }

    ; Connect to a host (a name or an address) on a port.  Waits until the connection
    ; is there or has failed, up to 30 seconds: a connection's number, or NONE.
    sub connect(str host, uword port) -> ubyte {
        ubyte c = modem()
        if c == NONE
            return NONE
        ; "ATD" host ":" port
        uword at = put(put(put(put(&line, "ATD"), host), ":"), conv.str_uw(port))
        at[0] = 13
        if not command(c, &line, (at - &line + 1) as ubyte) or not answered(c, DIAL_FRAMES) {
            close(c)
            return NONE
        }
        return c
    }

    ; Wait for calls on a port: a connection's number, or NONE.  accept() then says
    ; when someone has connected.
    sub listen(uword port) -> ubyte {
        ubyte c = modem()
        if c == NONE
            return NONE
        uword at = put(put(&line, "AT\\L="), conv.str_uw(port))
        at[0] = 13
        if not command(c, &line, (at - &line + 1) as ubyte) or result(c, 120) != 'O' {
            close(c)
            return NONE
        }
        return c
    }

    ; Has someone called on a connection that listens?  Then the call is taken, and the
    ; connection is one like any other.  Does not wait.
    sub accept(ubyte c) -> bool {
        if open_now[c] != 0
            return true
        ; the modem says RING while a call waits
        if result(c, 0) != 'R'
            return false
        if not command(c, "ATA\r", 4)
            return false
        return answered(c, 600)
    }

    ; Hand it bytes: how many it took (it may take fewer than given: send_all waits).
    sub send(ubyte c, uword buffer, uword count) -> uword {
        if open_now[c] == 0
            return 0
        uword total = 0
        while count != 0 {
            uword piece = count
            if piece > 512
                piece = 512
            rp6502.push_bytes(buffer, piece)
            rp6502.ria_a = files[c]
            word put_now = rp6502.api(rp6502.OP_WRITE_XSTACK)
            if put_now <= 0
                break
            total += put_now as uword
            buffer += put_now as uword
            count -= put_now as uword
            if (put_now as uword) < piece
                break
        }
        return total
    }

    ; All of it: false when the connection ended first, or took nothing for 10 seconds.
    sub send_all(ubyte c, uword buffer, uword count) -> bool {
        uword idle = 0
        while count != 0 {
            uword sent = send(c, buffer, count)
            buffer += sent
            count -= sent
            if sent == 0 {
                if open_now[c] == 0 or idle == 600
                    return false
                idle++
                sys.waitvsync()
            }
            else
                idle = 0
        }
        return true
    }

    ; The bytes that have come, up to count: 0 when there are none now (connected()
    ; says whether more can come).  Does not wait.
    sub recv(ubyte c, uword buffer, uword count) -> uword {
        if open_now[c] == 0 or count == 0
            return 0
        uword got = diskio.read(files[c], buffer, count)
        if got == 0
            return 0
        ; the modem's words for "the other side has closed", at the end of the data
        uword k
        ubyte progress = seen[c]
        for k in 0 to got - 1 {
            if buffer[k] == closing[progress]
                progress++
            else if buffer[k] == closing[0]
                progress = 1
            else
                progress = 0
            if progress == len(closing) {
                if k == got - 1 {
                    open_now[c] = 0
                    seen[c] = 0
                    ; (what of them is in this read is not data)
                    if got >= len(closing)
                        return got - len(closing)
                    return 0
                }
                progress = 0
            }
        }
        seen[c] = progress
        return got
    }

    ; Is the connection still there?  (False once the other side has closed and
    ; everything it sent has been read.)
    sub connected(ubyte c) -> bool {
        return c < CONNECTIONS and open_now[c] != 0
    }

    sub close(ubyte c) {
        if c < CONNECTIONS and files[c] != 255 {
            diskio.close(files[c])          ; (the modem hangs up)
            files[c] = 255
            open_now[c] = 0
            seen[c] = 0
        }
    }

    ; ---- inside ----

    ; A modem of its own for a connection: plain TCP (\N0), no echo (E0), results in
    ; words (V1) without the speed (X0), and no escape characters (S2=255: every byte
    ; is data).  The file's name after the colon is a first command.
    sub modem() -> ubyte {
        ubyte c
        for c in 0 to CONNECTIONS - 1 {
            if files[c] == 255 {
                files[c] = diskio.open("AT:E0V1X0\\N0S2=255", diskio.O_RDWR)
                if files[c] == diskio.NONE {
                    files[c] = 255
                    last_error = diskio.status_code()
                    return NONE
                }
                open_now[c] = 0
                seen[c] = 0
                if result(c, 120) != 'O' {
                    last_error = 128 + RESULT_ERROR
                    close(c)
                    return NONE
                }
                return c
            }
        }
        last_error = rp6502.EMFILE
        return NONE
    }

    ; a command line to the modem
    sub command(ubyte c, uword text, ubyte length) -> bool {
        rp6502.push_bytes(text, length)
        rp6502.ria_a = files[c]
        return rp6502.api(rp6502.OP_WRITE_XSTACK) == (length as word)
    }

    ; The first letter of the modem's next result ("OK", "CONNECT", "RING", "NO CARRIER",
    ; "ERROR" ...), waiting up to that many frames for it: 0 when none came.  A result is
    ; a line of its own; the bytes are read one at a time, so that nothing behind it
    ; (the connection's first data) is taken.
    sub result(ubyte c, uword frames) -> ubyte {
        ubyte[1] one
        ubyte first = 0
        repeat {
            if diskio.read(files[c], &one, 1) == 0 {
                if frames == 0
                    return 0
                frames--
                sys.waitvsync()
                continue
            }
            if one[0] == 10 {
                if first != 0
                    return first
            }
            else if one[0] != 13 and first == 0
                first = one[0]
        }
    }

    ; after ATD or ATA: is the connection there?
    sub answered(ubyte c, uword frames) -> bool {
        when result(c, frames) {
            'C' -> {
                open_now[c] = 1
                last_error = 0
                return true
            }
            0 -> last_error = 128 + RESULT_TIMEOUT
            'N' -> last_error = 128 + RESULT_NO_CARRIER
            else -> last_error = 128 + RESULT_ERROR
        }
        return false
    }

    ; (appends a string; where its end is)
    sub put(uword target, uword text) -> uword {
        ubyte n = 0
        while text[n] != 0 {
            target[n] = text[n]
            n++
        }
        target[n] = 0
        return target + n
    }
}
