; The MEGA65's DMA controller: copies and fills anywhere in the 28 bits of address, at
; some 20 MB a second, with the things a picture wants: a value that is not copied (the
; transparent colour of a blit), steps other than one byte on either side (a column of
; pixels, an enlarged or reduced copy), and lists of jobs run in one go.
; (farmem.copy and farmem.fill are the plain copy and fill, the same on every machine
; with far memory, and farmem.copy knows about blocks that overlap; this one does not.)
;
; An address is a long.  A job stays inside one 64 KB bank on each side: the controller
; counts in 16 bits.
;
;   mega65_dma.copy($8000000, $40000, 4096)         ; from the attic RAM to bank 4
;   mega65_dma.transparent(0)                       ; from now on zero bytes are left out
;   mega65_dma.steps($0100, $0800)                  ; ... and the target moves 8 bytes a byte
;   mega65_dma.copy(sheet, page, 16)                ; a column of 16 pixels
;   mega65_dma.plain()                              ; an ordinary copy again
;
; Many jobs at once (every job takes the options as they are when it is added):
;
;   mega65_dma.list_begin(&buffer)                  ; JOB_SIZE bytes for each job
;   mega65_dma.list_copy(...)
;   mega65_dma.list_fill(...)
;   mega65_dma.list_run()                           ; may be run again as often as wanted

mega65_dma {
    %option ignore_unused

    const ubyte JOB_SIZE = 29       ; the bytes of one job in a list

    uword source_step = $0100       ; how far the source moves for a byte, in 256ths
    uword target_step = $0100
    bool leave_out = false          ; bytes of the value leave_value are not written
    ubyte leave_value

    uword list_start
    uword list_at                   ; where the next job goes
    uword list_last                 ; the command byte of the job before it (0: none)
    ubyte[JOB_SIZE] single          ; the list of copy() and fill()

    ; From now on: every byte, and all of them.
    sub plain() {
        source_step = $0100
        target_step = $0100
        leave_out = false
    }

    ; From now on bytes of this value are not copied.
    sub transparent(ubyte value) {
        leave_out = true
        leave_value = value
    }

    ; From now on all bytes are copied.
    sub opaque() {
        leave_out = false
    }

    ; From now on the source and the target move this far for every byte, in 256ths of
    ; a byte ($0100: the next byte, $0800: every eighth, $0080: every byte twice).
    sub steps(uword source, uword target) {
        source_step = source
        target_step = target
    }

    ; Copy count bytes now.
    sub copy(long source, long target, uword count) {
        if count == 0
            return
        list_begin(&single)
        list_copy(source, target, count)
        list_run()
    }

    ; Set count bytes to the value now.
    sub fill(long target, uword count, ubyte value) {
        if count == 0
            return
        list_begin(&single)
        list_fill(target, count, value)
        list_run()
    }

    ; Start a list of jobs in memory of the program's (JOB_SIZE bytes for every job).
    sub list_begin(uword buffer) {
        list_start = buffer
        list_at = buffer
        list_last = 0
    }

    sub list_copy(long source, long target, uword count) {
        add($00, source, target, count)
    }

    sub list_fill(long target, uword count, ubyte value) {
        add($03, value, target, count)
    }

    ; Run the list: the CPU waits until all of its jobs are done.
    sub list_run() {
        if list_last == 0
            return
        mega65.DMA_ADDRBANK = 0
        mega65.DMA_ADDRMB = 0
        mega65.DMA_ADDRMSB = msb(list_start)
        mega65.DMA_ETRIG = lsb(list_start)
    }

    ; How many jobs the list has.
    sub list_count() -> ubyte {
        return ((list_at - list_start) / JOB_SIZE) as ubyte
    }

    ; one job with all of its options, in the F018B form
    sub add(ubyte command, long source, long target, uword count) {
        if list_last != 0
            @(list_last) |= 4           ; the job before this one has one after it
        uword p = list_at
        p[0] = $0b
        p[1] = $80
        p[2] = (msw(source) >> 4) as ubyte
        p[3] = $81
        p[4] = (msw(target) >> 4) as ubyte
        p[5] = $82
        p[6] = lsb(source_step)
        p[7] = $83
        p[8] = msb(source_step)
        p[9] = $84
        p[10] = lsb(target_step)
        p[11] = $85
        p[12] = msb(target_step)
        p[13] = $86
        p[14] = leave_value
        if leave_out
            p[15] = $07
        else
            p[15] = $06
        p[16] = $00
        p[17] = command
        p[18] = lsb(count)
        p[19] = msb(count)
        p[20] = lsb(lsw(source))
        p[21] = msb(lsw(source))
        p[22] = lsb(msw(source)) & 15
        p[23] = lsb(lsw(target))
        p[24] = msb(lsw(target))
        p[25] = lsb(msw(target)) & 15
        p[26] = 0
        p[27] = 0
        p[28] = 0
        list_last = p + 17
        list_at = p + JOB_SIZE
    }
}
