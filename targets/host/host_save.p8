; Saved data of the host library, as a console has it: numbered slots of bytes, not files with names
; (see docs/host_sdk.md).
;
;     if host_save.read(0, &scores, sizeof(scores)) != sizeof(scores) ...     ; nothing there yet
;     if not host_save.write(0, &scores, sizeof(scores)) ...
;
; A slot is a file "slot<n>.sav" in a directory that belongs to the program and the user: the one the
; system has for an application's data (SDL_GetPrefPath), under "p8p8" and the program's name, which
; is that of its file unless program() names another.  directory() names a directory outright.  A slot
; is written whole to another file first and then put in the old one's place, so that a program that
; is stopped while it writes leaves the old data and not half of the new.

%import fileio
%import diskio
%import strings
%link "SDL2"

host_save {
    %option ignore_unused

    extsub SDL_GetPrefPath(str organisation, str application) -> pointer
    extsub getenv(str name) -> pointer

    ubyte[200] folder               ; where the slots are, with its last separator; empty: not known yet
    ubyte[64] app_name
    ubyte[240] path
    ubyte[240] new_path

    sub program(str name) {
        ; -- the name the program's directory has (at most 63 characters), before the first read or write
        ubyte k = 0
        while name[k] != 0 and k < 63 {
            app_name[k] = name[k]
            k++
        }
        app_name[k] = 0
        folder[0] = 0
    }

    sub directory(str name) {
        ; -- the slots are files in this directory, which must be there ("" for the current one)
        ubyte k = 0
        while name[k] != 0 and k < 190 {
            folder[k] = name[k]
            k++
        }
        if k != 0 and folder[k - 1] != '/' and folder[k - 1] != '\\' {
            folder[k] = '/'
            k++
        }
        folder[k] = 0
        chosen = true
    }

    bool chosen

    sub locate() {
        ; -- the directory, asked of the system the first time
        if chosen or folder[0] != 0
            return
        ; (a test names the directory: P8P8_HOST_SAVE in the environment)
        ^^ubyte named = getenv("P8P8_HOST_SAVE")
        if named != 0 and named[0] != 0 {
            directory(named)
            return
        }
        if app_name[0] == 0 {
            ; the program's own name: what follows the last separator of how it was started, without .exe
            ^^ubyte whole = sys.argv(0)
            ^^ubyte from = whole
            while @(whole) != 0 {
                if @(whole) == '/' or @(whole) == '\\'
                    from = whole + 1
                whole++
            }
            ubyte k = 0
            while from[k] != 0 and from[k] != '.' and k < 63 {
                app_name[k] = from[k]
                k++
            }
            app_name[k] = 0
            if k == 0 {
                app_name[0] = 'p'
                app_name[1] = '8'
                app_name[2] = 0
            }
        }
        ^^ubyte given = SDL_GetPrefPath("p8p8", &app_name)
        if given != 0 {
            ubyte n = 0
            while given[n] != 0 and n < 190 {
                folder[n] = given[n]
                n++
            }
            folder[n] = 0
        }
        ; (without one the slots are in the current directory)
        chosen = true
    }

    sub slot_path(ubyte slot, ^^ubyte into, bool fresh) {
        ubyte k = 0
        while folder[k] != 0 {
            into[k] = folder[k]
            k++
        }
        str base = "slot"
        ubyte b = 0
        while base[b] != 0 {
            into[k] = base[b]
            k++
            b++
        }
        if slot >= 100 {
            into[k] = '0' + slot / 100
            k++
        }
        if slot >= 10 {
            into[k] = '0' + (slot / 10) % 10
            k++
        }
        into[k] = '0' + slot % 10
        k++
        ^^ubyte ending = ".sav"
        if fresh
            ending = ".new"
        b = 0
        while ending[b] != 0 {
            into[k] = ending[b]
            k++
            b++
        }
        into[k] = 0
    }

    sub read(ubyte slot, ^^ubyte buffer, uword size) -> uword {
        ; -- up to size bytes of a slot into the buffer; how many there were, 0 when the slot has never been written
        locate()
        slot_path(slot, &path, false)
        pointer file = fileio.open(&path, "rb")
        if file == 0
            return 0
        uword got = fileio.read(file, buffer, size)
        void fileio.close(file)
        return got
    }

    sub write(ubyte slot, ^^ubyte buffer, uword size) -> bool {
        ; -- a slot's new contents; false when they could not be written (the old ones are then still there)
        locate()
        slot_path(slot, &path, false)
        slot_path(slot, &new_path, true)
        pointer file = fileio.open(&new_path, "wb")
        if file == 0
            return false
        uword put = fileio.write(file, buffer, size)
        bool closed = fileio.close(file)
        if put != size or not closed {
            diskio.delete(&new_path)
            return false
        }
        ; (the new file takes the old one's place in one step; where a file cannot be renamed
        ;  onto another, Windows, the old one goes first)
        diskio.rename(&new_path, &path)
        if diskio.exists(&new_path) {
            diskio.delete(&path)
            diskio.rename(&new_path, &path)
        }
        return not diskio.exists(&new_path)
    }

    sub erase(ubyte slot) {
        ; -- a slot as if it had never been written
        locate()
        slot_path(slot, &path, false)
        diskio.delete(&path)
    }

    sub where() -> ^^ubyte {
        ; -- the directory the slots are in, to tell the user
        locate()
        return &folder
    }
}
