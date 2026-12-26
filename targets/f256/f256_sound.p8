; Sound on the Foenix F256.
;
; Every F256 has two PSGs (SN76489: three square waves and a noise each), two SIDs and,
; but for the first Jr., an OPL3; an F256K2 or Jr2 also has a codec (VS1053b) that plays
; sampled sound.  This module writes their registers and knows the PSG's numbers.
;
;   f256_sound.psg_frequency(f256_sound.PSG_BOTH, 0, 440)   ; voice 0 of both PSGs: an A
;   f256_sound.psg_volume(f256_sound.PSG_BOTH, 0, 12)       ; 0 (silent) to 15
;   f256_sound.psg_noise(f256_sound.PSG_BOTH, f256_sound.NOISE_WHITE | f256_sound.NOISE_HIGH)
;   f256_sound.psg_volume(f256_sound.PSG_BOTH, 3, 8)        ; voice 3 is the noise
;   f256_sound.psg_quiet(f256_sound.PSG_BOTH)
;
;   f256_sound.sid(f256_sound.SID_LEFT, 24, 15)             ; a SID's register, as a C64's
;   f256_sound.opl(0, $20, $01)                             ; the OPL3: its bank, register, value
;
; Sampled sound (an F256K2 or Jr2: has_pcm()): 8-bit unsigned samples, mono, at a rate
; the program chooses, put into the codec's FIFO of 2048 bytes as it has room.  The
; codec takes them at its own rate, which paces the sound.
;
;   f256_sound.pcm_start(16000)
;   repeat {
;       uword room = f256_sound.pcm_room()                  ; bytes the FIFO takes now
;       ...
;       f256_sound.pcm_put(&samples, count)
;   }
;   f256_sound.pcm_stop()

%import syslib

f256_sound {
    %option ignore_unused

    ; a PSG's register (all of them are written to one place)
    const uword PSG_LEFT = $d600
    const uword PSG_BOTH = $d608
    const uword PSG_RIGHT = $d610
    ; the SIDs' and the OPL3's
    const uword SID_LEFT = $d400
    const uword SID_RIGHT = $d500
    const uword OPL_AT = $d580

    ; psg_noise(): what kind and how high
    const ubyte NOISE_PERIODIC = 0
    const ubyte NOISE_WHITE = 4
    const ubyte NOISE_HIGH = 0
    const ubyte NOISE_MIDDLE = 1
    const ubyte NOISE_LOW = 2
    const ubyte NOISE_VOICE2 = 3        ; as high as voice 2's tone

    ; the codec and the mixer in front of the speakers
    const uword VS_CTRL = $d700
    const uword VS_ADDR = $d701
    const uword VS_DATA = $d702
    const uword VS_COUNT = $d704        ; the bytes in the FIFO, 12 bits
    const uword VS_FIFO = $d707
    const uword CODEC_DATA = $d620
    const uword CODEC_ADDR = $d621
    const uword CODEC_CTRL = $d622
    const ubyte SCI_MODE = 0
    const ubyte SCI_CLOCKF = 3
    const ubyte SCI_VOL = 11
    const uword FIFO_SIZE = 2048

    ubyte saved_io

    ; the registers are in I/O page 0
    sub page() {
        saved_io = f256.io_ctrl
        f256.io_ctrl = saved_io & %11111000
    }

    sub page_back() {
        f256.io_ctrl = saved_io
    }

    ; ---- the PSGs ----

    ; a voice's tone (voice 0 to 2) by the chip's own number, 1 to 1023: the pitch is
    ; 111860 Hz divided by it
    sub psg_tone(uword chip, ubyte voice, uword divider) {
        page()
        @(chip) = %10000000 | (voice << 5) | (lsb(divider) & 15)
        @(chip) = lsb(divider >> 4) & %00111111
        page_back()
    }

    ; the same by its pitch in Hz (110 and up; lower ones are as low as it goes)
    sub psg_frequency(uword chip, ubyte voice, uword hz) {
        uword divider = 1023
        if hz >= 110 {
            divider = (55930 / hz) << 1
            if (55930 % hz) << 1 >= hz
                divider++
        }
        psg_tone(chip, voice, divider)
    }

    ; how loud a voice is, 0 (silent) to 15; voice 3 is the noise
    sub psg_volume(uword chip, ubyte voice, ubyte level) {
        page()
        @(chip) = %10010000 | (voice << 5) | (15 - (level & 15))
        page_back()
    }

    ; the noise: NOISE_WHITE or NOISE_PERIODIC, with NOISE_HIGH, _MIDDLE, _LOW or _VOICE2
    sub psg_noise(uword chip, ubyte kind) {
        page()
        @(chip) = %11100000 | (kind & 7)
        page_back()
    }

    ; all four voices silent
    sub psg_quiet(uword chip) {
        ubyte voice
        for voice in 0 to 3
            psg_volume(chip, voice, 0)
    }

    ; ---- the SIDs and the OPL3 ----

    ; a SID's register (0 to 24), as on a C64
    sub sid(uword chip, ubyte register, ubyte value) {
        page()
        @(chip + register) = value
        page_back()
    }

    ; a register of the OPL3: bank 0 or 1 of its registers
    sub opl(ubyte bank, ubyte register, ubyte value) {
        page()
        @(OPL_AT + (bank & 1) * 2) = register
        @(OPL_AT + 1) = value
        page_back()
    }

    ; ---- sampled sound ----

    ; the machine has the codec: an F256K2 or a Jr2
    sub has_pcm() -> bool {
        return f256.machine() >= f256.MACHINE_JR2
    }

    ubyte[44] wav = [$52, $49, $46, $46, $ff, $ff, $ff, $ff, $57, $41, $56, $45,     ; RIFF ... WAVE
                     $66, $6d, $74, $20, 16, 0, 0, 0, 1, 0, 1, 0,                   ; fmt: PCM, mono
                     0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 8, 0,                            ; the rate twice, 8 bits
                     $64, $61, $74, $61, $ff, $ff, $ff, $ff]                        ; data, endless

    ; samples of 8 bits (unsigned), mono, at that many a second, from now on: the mixer
    ; takes the codec's output, and the codec is told what comes (a WAV file's start)
    sub pcm_start(uword rate) {
        wav[24] = lsb(rate)
        wav[25] = msb(rate)
        wav[28] = lsb(rate)
        wav[29] = msb(rate)
        page()
        @(CODEC_DATA) = $1f
        @(CODEC_ADDR) = $2a
        @(CODEC_CTRL) = 1
        uword n = 2000
        while @(CODEC_CTRL) & 1 != 0 and n != 0
            n--
        sci_write(SCI_CLOCKF, $c000)
        sci_write(SCI_VOL, $1010)
        ubyte i
        for i in 0 to len(wav) - 1
            @(VS_FIFO) = wav[i]
        page_back()
    }

    ; how loud: 0 (loudest) to 254 for each side, in steps of half a decibel
    sub pcm_volume(ubyte left, ubyte right) {
        page()
        sci_write(SCI_VOL, mkword(left, right))
        page_back()
    }

    ; the bytes waiting in the FIFO, and how many more it takes
    sub pcm_waiting() -> uword {
        page()
        ubyte low = @(VS_COUNT)                 ; (the low byte first: it latches the count)
        uword waiting = mkword(@(VS_COUNT + 1) & $0f, low)
        page_back()
        return waiting
    }

    sub pcm_room() -> uword {
        uword waiting = pcm_waiting()
        if waiting >= FIFO_SIZE - 48
            return 0
        return FIFO_SIZE - 48 - waiting
    }

    ; count samples into the FIFO (not more than pcm_room() said)
    sub pcm_put(uword samples, uword count) {
        page()
        put_fifo(samples, count)
        page_back()
    }

    ; the end of the sound: the codec is told to stop and fed zeros until it has (some
    ; 4100 bytes, or a second), so that the next sound starts clean
    sub pcm_stop() {
        page()
        sci_write(SCI_MODE, $0808)
        uword left = 4100
        uword since = cbm.RDTIM16()
        page()
        while left != 0 and cbm.RDTIM16() - since < 60 {
            page()
            ubyte low = @(VS_COUNT)
            if mkword(@(VS_COUNT + 1) & $0f, low) < FIFO_SIZE - 48 {
                @(VS_FIFO) = 0
                left--
            }
            page_back()
        }
        page_back()
    }

    ; a register of the codec (I/O page 0 set)
    sub sci_write(ubyte register, uword value) {
        @(VS_ADDR) = register
        @(VS_DATA) = lsb(value)
        @(VS_DATA + 1) = msb(value)
        @(VS_CTRL) = 1
        @(VS_CTRL) = 0
        uword n = 2000
        while @(VS_CTRL) & $80 != 0 and n != 0
            n--
    }

    asmsub put_fifo(uword samples @R0, uword count @R1) clobbers(A, X, Y) {
        %asm {{
            lda  cx16.r0
            sta  P8ZP_SCRATCH_W1
            lda  cx16.r0+1
            sta  P8ZP_SCRATCH_W1+1
            ldy  #0
            ldx  cx16.r1+1
            beq  _rest
_page       lda  (P8ZP_SCRATCH_W1),y
            sta  $d707
            iny
            bne  _page
            inc  P8ZP_SCRATCH_W1+1
            dex
            bne  _page
_rest       ldx  cx16.r1
            beq  _done
_byte       lda  (P8ZP_SCRATCH_W1),y
            sta  $d707
            iny
            dex
            bne  _byte
_done       rts
        }}
    }
}
