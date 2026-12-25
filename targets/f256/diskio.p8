; Disk I/O for the Foenix F256 with the TinyCore MicroKernel.
;
; The kernel answers a file request with an event; these routines wait for it by calling
; f256.poll(), which files every other event meanwhile (keys go to the key buffer), so they
; behave like the routines of the other machines: they return when the work is done.
;
; drivenumber: 0 = the SD card, 1 = IEC drive #8, 2 = IEC drive #9.
; Names may hold a path ("dir/file") where the device knows directories.
; One file can be open for reading, one for writing and one directory listing, all at once.
; load() and save() keep the Commodore form: the file begins with the two bytes of its address.
; load_raw() and save_raw() are the file as it is.

%import textio
%import conv
%import strings
%import syslib

diskio {
    %option merge, no_symbol_prefixing, ignore_unused

    const ubyte READ_IO_CHANNEL=12
    const ubyte WRITE_IO_CHANNEL=13
    const ubyte STATUS_EOF=$40

    ; what status_code() gives (the Commodore drives' numbers)
    const ubyte ST_OK = 0
    const ubyte ST_READ_ERROR = 20
    const ubyte ST_WRITE_ERROR = 25
    const ubyte ST_NOT_FOUND = 62
    const ubyte ST_NOT_READY = 74

    ubyte @shared drivenumber = 0           ; user programs can set this to the drive number they want to load/save to!
    ubyte last_status = ST_OK

    ; the file that is read
    bool r_open = false
    bool r_eof
    ubyte r_stream
    ubyte r_cookie
    uword r_name                    ; the name it was opened with (f_seek opens it again after its end)
    ubyte[64] rbuf                  ; what f_readline fetched and has not handed out yet
    ubyte rpos = 0
    ubyte rlen = 0

    ; the file that is written
    bool w_open = false
    ubyte w_stream
    ubyte w_cookie

    ; the directory that is listed
    bool d_open = false
    ubyte d_stream
    ubyte d_cookie
    ubyte[10] d_ext

    sub reset_read_channel() {
    }

    sub reset_write_channel() {
    }

    sub directory() -> bool {
        ; -- Prints the directory contents to the screen. Returns success.
        if not lf_start_list(0)
            return false
        bool first = true
        while lf_next_entry() {
            if first and list_volume[0] != 0 {
                txt.chrout('"')
                txt.print(list_volume)
                txt.chrout('"')
                txt.nl()
            }
            first = false
            txt.print_uw(list_blocks)
            txt.column(6)
            txt.print(list_filename)
            txt.nl()
        }
        lf_end_list()
        txt.print_uw(list_free)
        txt.print(" blocks free\n")
        return true
    }

    sub directory_dirs() -> bool {
        ; -- Prints all entries on the disk to the screen, but only directories.  Returns success.
        ;    Where the kernel does not say which entries are directories (see list_filetype),
        ;    nothing is printed.
        if not has_types()
            return false
        return directory_of(TYPE_DIRS)
    }

    sub directory_files() -> bool {
        ; -- Prints all entries on the disk to the screen, but only actual files.  Returns success.
        ;    Where the kernel does not say which entries are directories, everything is printed.
        return directory_of(TYPE_FILES)
    }

    sub directory_of(ubyte which) -> bool {
        if not lf_start_list(0)
            return false
        list_which = which
        while lf_next_entry() {
            txt.print_uw(list_blocks)
            txt.column(6)
            txt.print(list_filename)
            txt.nl()
        }
        lf_end_list()
        return true
    }

    sub has_types() -> bool {
        ; -- true when directory entries say whether they are directories: the SD card, with a
        ;    kernel of 2026
        return drivenumber == 0 and f256.has_chdir()
    }

    sub diskname() -> uword {
        ; -- Returns pointer to disk name string or 0 if failure.
        if not lf_start_list(0)
            return 0
        void lf_next_entry()
        lf_end_list()
        if list_volume[0] == 0
            return 0
        return &list_volume
    }

    ; internal variables for the iterative file lister / loader
    uword list_pattern
    uword list_blocks               ; the entry's size in blocks, as the device counts them
    long list_size                  ; the entry's size in bytes: as the file has them when list_size_exact,
                                    ; else its blocks times 256 (the SD card's blocks)
    bool list_size_exact            ; the kernel gave the size in bytes (kernels from October 2026)
    uword list_free                 ; blocks free, known when the listing has ended (at most 65535)
    bool iteration_in_progress = false
    bool write_iteration_in_progress = false
    str list_filetype = "prg"       ; "dir" or "prg"; always "prg" where has_types() is false
    bool list_is_dir                ; the same as a bool (the name the Picocomputer's diskio has)
    const ubyte TYPE_ALL = 0
    const ubyte TYPE_FILES = 1
    const ubyte TYPE_DIRS = 2
    ubyte list_which = TYPE_ALL
    ubyte[64] cwd_buf
    str list_filename = "?" * 64
    str list_volume = "?" * 32

    ; ----- get a list of files (uses iteration functions internally) -----

    sub list_filenames(uword pattern_ptr, uword filenames_buffer, uword filenames_buf_size) -> ubyte {
        ; -- fill the provided buffer with the names of the files on the disk (until buffer is full).
        ;    Files in the buffer are separated by a 0 byte. You can provide an optional pattern to match against.
        ;    After the last filename one additional 0 byte is placed to indicate the end of the list.
        ;    Returns number of files.
        ;    Also sets carry on exit: Carry clear = all files returned, Carry set = directory has more files that didn't fit in the buffer.
        uword buffer_start = filenames_buffer
        ubyte files_found = 0
        if lf_start_list(pattern_ptr) {
            while lf_next_entry() {
                filenames_buffer += strings.copy(list_filename, filenames_buffer) + 1
                files_found++
                if filenames_buffer - buffer_start > filenames_buf_size-70 {
                    @(filenames_buffer)=0
                    lf_end_list()
                    sys.set_carry()
                    return files_found
                }
            }
            lf_end_list()
        }
        @(filenames_buffer)=0
        sys.clear_carry()
        return files_found
    }

    ; ----- iterative file lister functions -----

    sub lf_start_list(uword pattern_ptr) -> bool {
        ; -- start an iterative file listing with optional pattern matching (0 or "": everything).
        ;    note: only a single iteration loop can be active at a time!
        lf_end_list()
        list_which = TYPE_ALL
        list_pattern = pattern_ptr
        if pattern_ptr != 0 and @(pattern_ptr) == 0
            list_pattern = 0
        list_volume[0] = 0
        list_free = 0
        f256.args.directory.open.cookie = f256.request(0)
        f256.args.directory.open.drive = drivenumber
        f256.args.directory.open.path = &list_volume
        f256.args.directory.open.path_len = 0
        bool failed
        failed, d_stream = f256.directory.Open()
        if failed {
            last_status = ST_NOT_READY
            return false
        }
        d_cookie = f256.req_cookie
        if f256.wait_answer() != f256.event.directory.OPENED {
            last_status = ST_NOT_READY
            return false
        }
        d_open = true
        iteration_in_progress = true
        last_status = ST_OK
        return true
    }

    sub lf_start_list_files(uword pattern_ptr) -> bool {
        ; -- as lf_start_list, but only the files, where the kernel tells them from the
        ;    directories (see list_filetype); everything where it does not
        if not lf_start_list(pattern_ptr)
            return false
        list_which = TYPE_FILES
        return true
    }

    sub lf_start_list_dirs(uword pattern_ptr) -> bool {
        ; -- as lf_start_list, but only the directories.  False where the kernel does not tell
        ;    them from the files.
        if not has_types() {
            last_status = ST_NOT_READY
            return false
        }
        if not lf_start_list(pattern_ptr)
            return false
        list_which = TYPE_DIRS
        return true
    }

    sub lf_next_entry() -> bool {
        ; -- retrieve the next entry from an iterative file listing session.
        ;    results will be found in list_blocks, list_filename, and list_filetype.
        ;    if it returns false though, there are no more entries (or an error occurred).
        if not d_open
            return false
        repeat {
            f256.again(d_cookie, &list_filename)
            f256.req_ext = &d_ext
            f256.req_extlen = 10
            f256.args.directory.read.stream = d_stream
            if f256.directory.Read()
                return false
            when f256.wait_answer() {
                f256.event.directory.VOLUME -> void strings.copy(list_filename, list_volume)
                f256.event.directory.FILE -> {
                    bool is_dir = has_types() and f256.req_flags & f256.event.directory.ATTR_DIRECTORY != 0
                    if (list_which == TYPE_ALL or is_dir == (list_which == TYPE_DIRS))
                       and (list_pattern == 0 or strings.pattern_match(list_filename, list_pattern)) {
                        list_blocks = mkword(d_ext[1], d_ext[0])
                        list_size_exact = has_types() and f256.req_flags & f256.event.directory.EXACT_SIZE != 0
                        if list_size_exact
                            list_size = peekl(&d_ext + 6)
                        else
                            list_size = (list_blocks as long) << 8
                        list_is_dir = is_dir
                        list_filetype[0] = 'p'
                        list_filetype[1] = 'r'
                        list_filetype[2] = 'g'
                        if is_dir {
                            list_filetype[0] = 'd'
                            list_filetype[1] = 'i'
                            list_filetype[2] = 'r'
                        }
                        return true
                    }
                }
                f256.event.directory.FREE -> {
                    list_free = mkword(d_ext[1], d_ext[0])
                    if d_ext[2] != 0 or d_ext[3] != 0
                        list_free = 65535
                }
                else -> return false
            }
        }
    }

    sub lf_end_list() {
        ; -- end an iterative file listing session (close channels).
        if d_open {
            d_open = false
            iteration_in_progress = false
            f256.again(d_cookie, 0)
            f256.args.directory.close.stream = d_stream
            if not f256.directory.Close()
                void f256.wait_answer()
        }
    }


    ; ----- iterative file loader functions -----

    sub f_open(uword filenameptr) -> bool {
        ; -- open a file for iterative reading with f_read
        ;    note: only a single iteration loop can be active at a time!
        ;    Returns true if the file is successfully opened and readable.
        f_close()
        f256.args.file.open.cookie = f256.request(0)
        f256.args.file.open.drive = drivenumber
        f256.args.file.open.fname = filenameptr
        f256.args.file.open.fname_len = strings.length(filenameptr)
        f256.args.file.open.mode = f256.args.file.open.READ
        bool failed
        failed, r_stream = f256.file.Open()
        if failed {
            last_status = ST_NOT_READY
            return false
        }
        r_cookie = f256.req_cookie
        r_name = filenameptr
        if f256.wait_answer() != f256.event.file.OPENED {
            ; not found, or an error: the kernel has closed the stream already
            last_status = ST_NOT_FOUND
            return false
        }
        r_open = true
        r_eof = false
        r_at_end = false
        rpos = 0
        rlen = 0
        last_status = ST_OK
        return true
    }

    sub read_chunk(uword buf, ubyte count) -> ubyte {
        ; -- one read request of at most count bytes; 0 at the end of the file or on an error
        if r_eof
            return 0
        f256.again(r_cookie, buf)
        f256.args.file.read.stream = r_stream
        f256.args.file.read.buflen = count
        if f256.file.Read() {
            r_eof = true
            return 0
        }
        when f256.wait_answer() {
            f256.event.file.DATA -> return f256.req_count
            f256.event.file.EOF -> r_eof = true
            else -> {
                r_eof = true
                last_status = ST_READ_ERROR
            }
        }
        return 0
    }

    sub f_read(uword bufferpointer, uword num_bytes) -> uword {
        ; -- read from the currently open file, up to the given number of bytes.
        ;    returns the actual number of bytes read.  (checks for End-of-file and error conditions)
        if not r_open
            return 0
        uword total = 0
        while num_bytes != 0 and rpos != rlen {
            @(bufferpointer) = rbuf[rpos]
            rpos++
            bufferpointer++
            total++
            num_bytes--
        }
        while num_bytes != 0 {
            ubyte want = 255
            if num_bytes < 255
                want = lsb(num_bytes)
            ubyte got = read_chunk(bufferpointer, want)
            if got == 0
                break
            bufferpointer += got
            total += got
            num_bytes -= got
        }
        return total
    }

    sub f_read_all(uword bufferpointer) -> uword {
        ; -- read the full rest of the file, returns number of bytes read.
        ;    It is assumed the file size is less than 64 K.
        ;    Usually you will just be using load() / load_raw() to read entire files!
        return f_read(bufferpointer, 65535)
    }

    uword rl_buf
    ubyte rl_len
    ubyte rl_status
    bool rl_skip_lf = false

    sub rl_fill() -> bool {
        ; -- true when there is a byte at rbuf[rpos]
        if rpos != rlen
            return true
        rpos = 0
        rlen = read_chunk(&rbuf, len(rbuf))
        return rlen != 0
    }

    sub rl_read() {
        rl_len = 0
        rl_status = 0
        r_at_end = not r_open or not rl_fill()
        if r_open {
            while rl_fill() {
                ubyte c = rbuf[rpos]
                rpos++
                if rl_skip_lf {
                    rl_skip_lf = false
                    if c == 10
                        continue
                }
                if c == 13
                    rl_skip_lf = true
                if c == 10 or c == 13 or c == 0
                    break
                rl_buf[rl_len] = c
                rl_len++
                if rl_len == 255
                    break
            }
            if rl_skip_lf and rl_fill() and rbuf[rpos] == 10 {
                rpos++
                rl_skip_lf = false
            }
        }
        rl_buf[rl_len] = 0
        if not r_open or not rl_fill()
            rl_status = STATUS_EOF
    }

    asmsub f_readline(uword bufptr @AY) clobbers(X) -> ubyte @Y, ubyte @A {
        ; Routine to read text lines from a text file. Lines must be less than 255 characters.
        ; Reads characters from the input file UNTIL a newline or return character, or 0 byte (likely EOF).
        ; A line may end in LF, CR or CR LF.
        ; The line read will be 0-terminated in the buffer (and not contain the end of line character).
        ; The length of the line is returned in Y. Note that an empty line is okay and is length 0!
        ; The I/O status byte is returned in A: 0, or STATUS_EOF when this was the last line.
        %asm {{
            sta  rl_buf
            sty  rl_buf+1
            jsr  rl_read
            ldy  rl_len
            lda  rl_status
            rts
        }}
    }

    bool r_at_end

    sub f_eof() -> bool {
        ; -- true when the last f_readline found nothing more to read (as the Picocomputer's
        ;    diskio has it: the line it gave then is not one of the file's)
        return r_at_end
    }

    sub f_seek(long position) -> bool {
        ; -- go to a place in the file that is read (the SD card only).  Returns success.
        ;    After the file's end was reached the kernel reads no more from it, so the file is
        ;    opened again then: the name given to f_open must still be where it was.
        if not r_open
            return false
        if r_eof and not f_open(r_name)
            return false
        f256.again(r_cookie, 0)
        f256.args.file.seek.stream = r_stream
        f256.args.file.seek.position = position
        if f256.file.Seek()
            return false
        if f256.wait_answer() != f256.event.file.SEEK
            return false
        r_eof = false
        r_at_end = false
        rpos = 0
        rlen = 0
        return true
    }

    sub f_close() {
        ; -- end an iterative file loading session (close channels).
        ;    it is safe to call this multiple times, or when no file is open for reading.
        if r_open {
            r_open = false
            f256.again(r_cookie, 0)
            f256.args.file.close.stream = r_stream
            if not f256.file.Close()
                void f256.wait_answer()
        }
    }


    ; ----- iterative file writing functions -----

    sub f_open_w(uword filenameptr) -> bool {
        ; -- open a file for iterative writing with f_write.  A file of that name is replaced.
        ;    Returns true when the file is open.
        f_close_w()
        f256.args.file.open.cookie = f256.request(0)
        f256.args.file.open.drive = drivenumber
        f256.args.file.open.fname = filenameptr
        f256.args.file.open.fname_len = strings.length(filenameptr)
        f256.args.file.open.mode = f256.args.file.open.WRITE
        bool failed
        failed, w_stream = f256.file.Open()
        if failed {
            last_status = ST_NOT_READY
            return false
        }
        w_cookie = f256.req_cookie
        if f256.wait_answer() != f256.event.file.OPENED {
            last_status = ST_WRITE_ERROR
            return false
        }
        w_open = true
        write_iteration_in_progress = true
        last_status = ST_OK
        return true
    }

    sub f_write(uword bufferpointer, uword num_bytes) -> bool {
        ; -- write the given number of bytes to the currently open file
        ;    you can call this multiple times to append more data
        if not w_open
            return false
        while num_bytes != 0 {
            ubyte want = 255
            if num_bytes < 255
                want = lsb(num_bytes)
            f256.again(w_cookie, 0)
            f256.args.file.write.stream = w_stream
            f256.args.file.write.buf = bufferpointer
            f256.args.file.write.buflen = want
            if f256.file.Write() or f256.wait_answer() != f256.event.file.WROTE or f256.req_count == 0 {
                last_status = ST_WRITE_ERROR
                return false
            }
            bufferpointer += f256.req_count
            num_bytes -= f256.req_count
        }
        return true
    }

    sub f_close_w() {
        ; -- end an iterative file writing session (close channels).
        ;    it is safe to call this multiple times, or when no file is open for writing.
        if w_open {
            w_open = false
            write_iteration_in_progress = false
            f256.again(w_cookie, 0)
            f256.args.file.close.stream = w_stream
            if not f256.file.Close()
                void f256.wait_answer()
        }
    }


    ; ---- other functions ----

    sub status() -> uword {
        ; -- the result of the last operation, as text (the kernel has no message of its own)
        when last_status {
            ST_OK -> return "00, ok,00,00"
            ST_NOT_FOUND -> return "62,file not found,00,00"
            ST_READ_ERROR -> return "20,read error,00,00"
            ST_WRITE_ERROR -> return "25,write error,00,00"
            else -> return "74,drive not ready,00,00"
        }
    }

    sub status_code() -> ubyte {
        ; -- the result of the last operation: 0 = ok, 62 = not found, 20 = read error,
        ;    25 = write error, 74 = no such drive (or the kernel has no stream left)
        return last_status
    }

    sub save(uword filenameptr, uword start_address, uword savesize) -> bool {
        ; -- save memory as a file that begins with the two bytes of its address
        if not f_open_w(filenameptr)
            return false
        uword @nozp header = start_address
        bool ok = f_write(&header, 2) and f_write(start_address, savesize)
        f_close_w()
        return ok
    }

    sub save_raw(uword filenameptr, uword start_address, uword savesize) -> bool {
        ; -- save memory as a file, with nothing before it
        if not f_open_w(filenameptr)
            return false
        bool ok = f_write(start_address, savesize)
        f_close_w()
        return ok
    }

    ; Load a file that begins with the two bytes of its address.
    ; If you don't give an address_override, the location in memory is taken from the 2-byte file header.
    ; If you specify a custom address_override, the first 2 bytes in the file are ignored
    ; and the rest is loaded at the given location in memory.
    ; Returns the end load address+1 if successful or 0 if a load error occurred.
    sub load(uword filenameptr, uword address_override) -> uword {
        if not f_open(filenameptr)
            return 0
        uword @nozp header
        if f_read(&header, 2) != 2 {
            f_close()
            return 0
        }
        if address_override != 0
            header = address_override
        header += f_read(header, 65535 - header)
        f_close()
        if last_status != ST_OK
            return 0
        return header
    }

    ; Identical to load(), but DOES INCLUDE the first 2 bytes in the file.
    ; No program header is assumed in the file. Everything is loaded.
    sub load_raw(uword filenameptr, uword start_address) -> uword {
        if not f_open(filenameptr)
            return 0
        start_address += f_read(start_address, 65535 - start_address)
        f_close()
        if last_status != ST_OK
            return 0
        return start_address
    }

    ; Load a prog8 compiled library binary blob at the given location into memory.
    sub loadlib(uword libnameptr, uword libaddress) -> uword {
        return load(libnameptr, libaddress)
    }

    sub name_request(uword nameptr) {
        ; the arguments that Delete, MkDir and RmDir share
        f256.args.file.delete.cookie = f256.request(0)
        f256.args.file.delete.drive = drivenumber
        f256.args.file.delete.fname = nameptr
        f256.args.file.delete.fname_len = strings.length(nameptr)
    }

    sub name_answer(bool failed, ubyte expected) {
        last_status = ST_OK
        if failed
            last_status = ST_NOT_READY
        else if f256.wait_answer() != expected
            last_status = ST_NOT_FOUND
    }

    sub delete(uword filenameptr) {
        ; -- delete a file on the drive
        name_request(filenameptr)
        name_answer(f256.file.Delete(), f256.event.file.DELETED)
    }

    sub rename(uword oldfileptr, uword newfileptr) {
        ; -- rename a file on the drive.  The new name is a name, not a path: the file stays where it is.
        f256.args.file.rename.cookie = f256.request(0)
        f256.args.file.rename.drive = drivenumber
        f256.args.file.rename.old = oldfileptr
        f256.args.file.rename.old_len = strings.length(oldfileptr)
        f256.args.file.rename.new = newfileptr
        f256.args.file.rename.new_len = strings.length(newfileptr)
        name_answer(f256.file.Rename(), f256.event.file.RENAMED)
    }

    sub mkdir(uword nameptr) {
        ; -- make a directory (not on every IEC device)
        name_request(nameptr)
        name_answer(f256.directory.MkDir(), f256.event.directory.CREATED)
    }

    sub rmdir(uword nameptr) {
        ; -- remove a directory (not on every IEC device)
        name_request(nameptr)
        name_answer(f256.directory.RmDir(), f256.event.directory.DELETED)
    }

    sub chdir(str path) {
        ; -- change the current directory of the drive, which names without a path are in
        ;    ("..": one up, "/": the top).  The SD card with a kernel of 2026 only: elsewhere
        ;    nothing happens and status_code() is 74.
        last_status = ST_NOT_READY
        if not f256.has_chdir()
            return
        f256.args.directory.open.drive = drivenumber
        f256.args.buf = path
        f256.args.buflen = strings.length(path)
        if f256.args.buflen == 0
            return
        if f256.Chdir()
            last_status = ST_NOT_FOUND
        else
            last_status = ST_OK
    }

    sub curdir() -> str {
        ; -- the current directory of the drive, as a path; an empty string where there is
        ;    none (see chdir)
        cwd_buf[0] = 0
        last_status = ST_NOT_READY
        if f256.has_chdir() {
            f256.args.directory.open.drive = drivenumber
            f256.args.buf = &cwd_buf
            f256.args.buflen = 0
            if f256.Chdir()
                cwd_buf[0] = 0
            else
                last_status = ST_OK
        }
        return &cwd_buf
    }

    sub exists(str filename) -> bool {
        ; -- returns true if the given file exists on the disk, otherwise false
        ;    DON'T use this if you already have a file open with f_open!
        if f_open(filename) {
            f_close()
            return true
        }
        return false
    }

    sub send_command(uword commandptr) {
        ; -- there is no command channel: nothing happens
    }

    sub get_loadaddress(str filename) -> uword {
        ; -- the address in the first two bytes of a file, 0 when it cannot be read
        uword @nozp address = 0
        if f_open(filename) {
            if f_read(&address, 2) != 2
                address = 0
            f_close()
        }
        return address
    }
}
