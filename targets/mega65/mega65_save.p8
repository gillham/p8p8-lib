; What a game keeps between runs on the MEGA65 (high scores, settings, progress): a
; small file on the disk in drive 8, trusted only when it is whole.
;
;   ubyte[40] scores
;   if not mega65_save.read("scores", &scores, 40)      ; false: no file, or not a good one
;       set_defaults()
;   ...
;   if not mega65_save.write("scores", &scores, 40) ... ; false: no disk, or it is full
;
; The file is the mark "P8", the size, the bytes and a checksum of them.  read() says
; true only when the mark, the size and the checksum are right: a file that was cut
; short, changed, or saved by a version of the game with another size is refused.
; When it says false the buffer may hold part of a bad file: fill it with the game's
; own first values then.
;
; The disk is the image (.d81) that is mounted, or a real drive; diskio.drivenumber
; chooses another than 8.  The hypervisor of the machine cannot make a file on the SD
; card, so there has to be a disk.  The MEGA65's registers are switched on again after
; the KERNAL's disk routines (mega65.unlock()).
;
; p8p8's own.

%import syslib
%import diskio

mega65_save {
    %option ignore_unused

    ubyte[4] head
    ubyte[2] tail

    ; Save size bytes from the buffer under a name, in place of an earlier
    ; file of that name.  True when the drive took all of it.
    sub write(str name, uword buffer, uword size) -> bool {
        bool ok = false
        diskio.delete(name)
        if diskio.f_open_w(name) {
            head[0] = $50
            head[1] = $38
            head[2] = lsb(size)
            head[3] = msb(size)
            uword sum = checksum(buffer, size)
            tail[0] = lsb(sum)
            tail[1] = msb(sum)
            ok = diskio.f_write(&head, 4) and diskio.f_write(buffer, size) and diskio.f_write(&tail, 2)
            diskio.f_close_w()
            if ok
                ok = diskio.status_code() == 0
        }
        mega65.unlock()
        return ok
    }

    ; Read what write() saved under the name into the buffer.  True when the file is
    ; there, is of this size, and is as it was written.
    sub read(str name, uword buffer, uword size) -> bool {
        bool ok = false
        if diskio.f_open(name) {
            if diskio.f_read(&head, 4) == 4 and head[0] == $50 and head[1] == $38 and mkword(head[3], head[2]) == size {
                if diskio.f_read(buffer, size) == size and diskio.f_read(&tail, 2) == 2
                    ok = mkword(tail[1], tail[0]) == checksum(buffer, size)
            }
            diskio.f_close()
        }
        mega65.unlock()
        return ok
    }

    ; Remove the file.
    sub erase(str name) {
        diskio.delete(name)
        mega65.unlock()
    }

    ; The checksum that is kept with the bytes (Fletcher's, 16 bits: it notices bytes
    ; that changed places as well as bytes that changed).
    sub checksum(uword buffer, uword size) -> uword {
        ubyte a = 1
        ubyte b = 0
        repeat size {
            uword s = a + (@(buffer) as uword)
            if s >= 255
                s -= 255
            a = lsb(s)
            s = b + (a as uword)
            if s >= 255
                s -= 255
            b = lsb(s)
            buffer++
        }
        return mkword(b, a)
    }
}
