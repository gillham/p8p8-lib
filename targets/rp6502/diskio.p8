; Files and directories on the Picocomputer 6502, by the system's calls (the machine's
; manual, "API"), under the names that the library's diskio has on other machines.
;
;   if diskio.f_open("notes.txt") {
;       uword count = diskio.f_read(&buffer, 200)
;       diskio.f_close()
;   }
;   if diskio.f_open_w("out.txt") {
;       void diskio.f_write(&buffer, count)
;       diskio.f_close_w()
;   }
;   uword end = diskio.load("level1.bin", $8000)       ; 0: it could not
;   void diskio.save("level1.bin", $8000, 1024)
;
; A name is a path of the machine: "notes.txt" in the current directory, "MSC0:/a/b" on a
; drive, "ROM:name" a file inside the program's own ROM file.  There is no drive number.
; One file can be open for reading and one for writing, as on the other machines; the
; descriptors themselves (open, read, write, seek, close) are there for more.
;
; When something fails, diskio.status_code() is the system's errno (rp6502.ENOENT ...)
; and diskio.status() a line of text with it.

%import syslib
%import conv
%import strings

diskio {
    %option no_symbol_prefixing, ignore_unused

    const ubyte O_RDONLY = $01
    const ubyte O_WRONLY = $02
    const ubyte O_RDWR = $03
    const ubyte O_CREAT = $10
    const ubyte O_TRUNC = $20
    const ubyte O_APPEND = $40
    const ubyte O_EXCL = $80

    const ubyte SEEK_SET = 0
    const ubyte SEEK_CUR = 1
    const ubyte SEEK_END = 2

    const ubyte NONE = 255              ; no descriptor
    const uword PIECE = 512             ; what the system's stack holds

    ubyte read_fd = NONE
    ubyte write_fd = NONE
    ubyte last_error

    ; ---- descriptors ----

    ; Open a file: its descriptor, NONE when it could not.
    sub open(str name, ubyte flags) -> ubyte {
        rp6502.push_string(name)
        rp6502.ria_a = flags
        return descriptor(rp6502.api(rp6502.OP_OPEN))
    }

    sub close(ubyte fd) {
        rp6502.ria_a = fd
        void done(rp6502.api(rp6502.OP_CLOSE))
    }

    ; Read up to count bytes: how many came (fewer at the end of the file).
    sub read(ubyte fd, uword buffer, uword count) -> uword {
        uword total = 0
        while count != 0 {
            uword piece = count
            if piece > PIECE
                piece = PIECE
            rp6502.push_word(piece)
            rp6502.ria_a = fd
            word got = rp6502.api(rp6502.OP_READ_XSTACK)
            if got <= 0 {
                if got < 0
                    last_error = rp6502.ria_errno_lo
                break
            }
            rp6502.pull_bytes(buffer, got as uword)
            buffer += got as uword
            total += got as uword
            count -= got as uword
            if (got as uword) < piece
                break
        }
        return total
    }

    ; Write count bytes: true when all of them went.
    sub write(ubyte fd, uword buffer, uword count) -> bool {
        while count != 0 {
            uword piece = count
            if piece > PIECE
                piece = PIECE
            rp6502.push_bytes(buffer, piece)
            rp6502.ria_a = fd
            word put = rp6502.api(rp6502.OP_WRITE_XSTACK)
            if put < 0 or (put as uword) != piece {
                if put < 0
                    last_error = rp6502.ria_errno_lo
                return false
            }
            buffer += piece
            count -= piece
        }
        return true
    }

    ; Move the place in a file: the new place, -1 when it could not.
    sub seek(ubyte fd, long offset, ubyte whence) -> long {
        rp6502.ria_xstack = msb(msw(offset))
        rp6502.ria_xstack = lsb(msw(offset))
        rp6502.ria_xstack = msb(lsw(offset))
        rp6502.ria_xstack = lsb(lsw(offset))
        rp6502.ria_xstack = whence
        rp6502.ria_a = fd
        word low = rp6502.api(rp6502.OP_LSEEK)
        long place = mklong2(rp6502.ria_sreg, low as uword)
        if place < 0
            last_error = rp6502.ria_errno_lo
        return place
    }

    ; ---- one file for reading ----

    sub f_open(str name) -> bool {
        f_close()
        read_fd = open(name, O_RDONLY)
        return read_fd != NONE
    }

    sub f_read(uword buffer, uword count) -> uword {
        if read_fd == NONE
            return 0
        return read(read_fd, buffer, count)
    }

    ; all that is left of the file
    sub f_read_all(uword buffer) -> uword {
        return f_read(buffer, $ffff)
    }

    ; A line without its end (a line feed, and a carriage return before it), up to 255
    ; characters: its length.  f_eof() says when there was nothing more to read.
    bool at_end

    sub f_readline(uword buffer) -> ubyte {
        ubyte length = 0
        ubyte[1] one
        at_end = false
        repeat {
            if f_read(&one, 1) == 0 {
                at_end = length == 0
                break
            }
            if one[0] == 10
                break
            if one[0] != 13 and length != 255 {
                buffer[length] = one[0]
                length++
            }
        }
        buffer[length] = 0
        return length
    }

    sub f_eof() -> bool {
        return at_end
    }

    sub f_seek(long position) {
        if read_fd != NONE
            void seek(read_fd, position, SEEK_SET)
    }

    sub f_tell() -> long {
        if read_fd == NONE
            return -1
        return seek(read_fd, 0, SEEK_CUR)
    }

    sub f_close() {
        if read_fd != NONE {
            close(read_fd)
            read_fd = NONE
        }
    }

    ; ---- one file for writing ----

    sub f_open_w(str name) -> bool {
        f_close_w()
        write_fd = open(name, O_WRONLY | O_CREAT | O_TRUNC)
        return write_fd != NONE
    }

    ; at the end of what the file has
    sub f_open_w_append(str name) -> bool {
        f_close_w()
        write_fd = open(name, O_WRONLY | O_CREAT | O_APPEND)
        return write_fd != NONE
    }

    sub f_write(uword buffer, uword count) -> bool {
        if write_fd == NONE
            return false
        return write(write_fd, buffer, count)
    }

    sub f_close_w() {
        if write_fd != NONE {
            close(write_fd)
            write_fd = NONE
        }
    }

    ; ---- whole files ----

    ; A file into memory: the address behind its last byte, 0 when it could not.
    ; (A file of this machine has no address in front, so load and load_raw are one.)
    uword load_bytes

    sub load(str name, uword address) -> uword {
        load_bytes = 0
        ubyte fd = open(name, O_RDONLY)
        if fd == NONE
            return 0
        load_bytes = read(fd, address, $ff00 - address)
        close(fd)
        return address + load_bytes
    }

    sub load_raw(str name, uword address) -> uword {
        return load(name, address)
    }

    sub load_size() -> uword {
        return load_bytes
    }

    sub save(str name, uword address, uword size) -> bool {
        ubyte fd = open(name, O_WRONLY | O_CREAT | O_TRUNC)
        if fd == NONE
            return false
        bool went = write(fd, address, size)
        close(fd)
        return went
    }

    sub save_raw(str name, uword address, uword size) -> bool {
        return save(name, address, size)
    }

    ; ---- names ----

    sub exists(str name) -> bool {
        rp6502.push_string(name)
        word result = rp6502.api(rp6502.OP_STAT)
        rp6502.drop()               ; (the entry it found)
        return result >= 0
    }

    sub delete(str name) {
        rp6502.push_string(name)
        void done(rp6502.api(rp6502.OP_REMOVE))
    }

    sub rename(str old, str new) {
        rp6502.push_string(old)
        rp6502.push_stringz(new)
        void done(rp6502.api(rp6502.OP_RENAME))
    }

    sub mkdir(str name) {
        rp6502.push_string(name)
        void done(rp6502.api(rp6502.OP_MKDIR))
    }

    sub rmdir(str name) {
        delete(name)
    }

    sub chdir(str name) {
        rp6502.push_string(name)
        void done(rp6502.api(rp6502.OP_CHDIR))
    }

    ; the current directory, with its drive ("MSC0:/games"); empty when it is not known
    ubyte[256] path

    sub curdir() -> str {
        path[0] = 0
        word length = rp6502.api(rp6502.OP_GETCWD)
        if length < 0 or length > 255 {
            last_error = rp6502.ria_errno_lo
            rp6502.drop()
        }
        else {
            rp6502.pull_bytes(&path, length as uword)
            path[lsb(length)] = 0
        }
        return &path
    }

    ; ---- a directory's entries ----
    ;   if diskio.lf_start_list("") {              ; "" or ".": the current directory
    ;       while diskio.lf_next_entry() {
    ;           txt.print(diskio.list_filename) ... diskio.list_filesize, diskio.list_is_dir
    ;       }
    ;       diskio.lf_end_list()
    ;   }
    ubyte dir_fd = NONE
    ubyte[256] list_filename
    long list_filesize
    bool list_is_dir
    ubyte list_attributes               ; (FAT's: 1 read only, 2 hidden, 4 system, 16 directory, 32 archive)
    uword list_date                     ; (FAT's: year from 1980 in bits 15-9, month 8-5, day 4-0)
    uword list_time                     ; (hour in bits 15-11, minute 10-5, seconds / 2 in 4-0)
    ubyte[26] entry_head

    sub lf_start_list(str name) -> bool {
        lf_end_list()
        if name[0] == 0
            name = "."
        rp6502.push_string(name)
        dir_fd = descriptor(rp6502.api(rp6502.OP_OPENDIR))
        return dir_fd != NONE
    }

    sub lf_next_entry() -> bool {
        if dir_fd == NONE
            return false
        rp6502.ria_a = dir_fd
        if rp6502.api(rp6502.OP_READDIR) < 0 {
            last_error = rp6502.ria_errno_lo
            return false
        }
        ; the entry: the size, four dates and times, the attributes, the short name
        ; (13 bytes), then the name up to its end
        rp6502.pull_bytes(&entry_head, 26)
        ubyte k = 0
        repeat {
            ubyte c = rp6502.ria_xstack
            list_filename[k] = c
            if c == 0 or k == 255
                break
            k++
        }
        list_filename[k] = 0
        rp6502.drop()
        if k == 0
            return false                ; (the end of the directory)
        list_filesize = mklong(entry_head[3], entry_head[2], entry_head[1], entry_head[0])
        list_date = mkword(entry_head[5], entry_head[4])
        list_time = mkword(entry_head[7], entry_head[6])
        list_attributes = entry_head[12]
        list_is_dir = list_attributes & 16 != 0
        return true
    }

    sub lf_end_list() {
        if dir_fd != NONE {
            rp6502.ria_a = dir_fd
            void rp6502.api(rp6502.OP_CLOSEDIR)
            dir_fd = NONE
        }
    }

    ; ---- what went wrong ----

    sub status_code() -> ubyte {
        return last_error
    }

    ubyte[16] status_text

    sub status() -> str {
        if last_error == 0
            return "ok"
        void strings.copy("error ", &status_text)
        void strings.copy(conv.str_ub(last_error), &status_text + 6)
        return &status_text
    }

    ; a call's result as a descriptor; a failure is noted
    sub descriptor(word result) -> ubyte {
        if result < 0 {
            last_error = rp6502.ria_errno_lo
            return NONE
        }
        last_error = 0
        return lsb(result)
    }

    sub done(word result) -> bool {
        if result < 0 {
            last_error = rp6502.ria_errno_lo
            return false
        }
        last_error = 0
        return true
    }
}
