; Files of the SD card on the MEGA65, by the hypervisor: a whole file to anywhere in
; memory, the attic RAM included, with no disk image mounted.
;
;   if mega65_files.load("tiles.bin", $8000000) ...     ; into the attic RAM
;   if mega65_files.load("level1.bin", $48000) ...      ; into chip RAM, bank 4
;
; The file is looked for in the SD card's current directory (where the program was
; started from, as a rule).  Its name is of the 8.3 kind.  Nothing here writes a file:
; the hypervisor cannot make one.  What a game saves goes to a disk image through the
; KERNAL: mega65_save, or diskio.save and diskio.load with mega65.unlock() after them,
; since the KERNAL's disk routines may leave the MEGA65's registers switched off.

%import syslib

mega65_files {
    %option no_symbol_prefixing, ignore_unused

    const uword NAME_PAGE = $1700       ; (free memory of the KERNAL's: the hypervisor wants the name at the start of a page)

    ; Load a file to an address: the attic RAM ($8000000 on) or chip RAM.
    ; Returns true when it was there and was loaded.
    sub load(str name, long address) -> bool {
        ubyte i = 0
        repeat {
            ; (the hypervisor's names are ASCII: the letters of a PETSCII string, capitals or not)
            ubyte c = name[i]
            if c >= $c1 and c <= $da
                c &= $7f
            if c >= $41 and c <= $5a
                c |= $20
            @(NAME_PAGE + i) = c
            if c == 0
                break
            i++
        }
        where = address
        attic = msb(msw(address)) & $0f == $08
        %asm {{
            .cpu "45gs02"
            ldy  #>mega65_files.NAME_PAGE
            lda  #$2e               ; the name is at this page
            sta  $d640
            clv
            bcc  _done
            ldx  where
            ldy  where+1
            ldz  where+2
            lda  attic
            beq  +
            lda  #$3e               ; load it into the attic RAM
            bra  ++
+           lda  #$36               ; ... into chip RAM
+           sta  $d640
            clv
_done       ldz  #0
            lda  #0
            rol  a
            sta  ok
            .cpu "default"
        }}
        return ok
    }

    long where
    bool attic
    bool ok
}
