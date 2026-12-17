; The Picocomputer 6502's sound (the machine's manual, "RIA"): the eight channels of
; its sound generator (PSG), the OPL2 FM chip of the AdLib cards, and sampled sound.
;
;   void rp6502_sound.psg_on($fe00)                 ; 64 bytes of XRAM
;   rp6502_sound.psg_voice(0, rp6502_sound.WAVE_SQUARE, 128, 0)    ; channel, wave, duty, pan
;   rp6502_sound.psg_envelope(0, 0, 2, 4, 8, 6)     ; attack level and rate, decay level and rate, release rate
;   rp6502_sound.psg_note(0, 440)                   ; hertz: the note starts
;   rp6502_sound.psg_release(0)                     ; ... and fades out
;
;   void rp6502_sound.opl_on($fd00)                 ; 256 bytes of XRAM: the chip's registers
;   rp6502_sound.opl($20, $01)                      ; as an AdLib programming guide has them
;
;   if rp6502_sound.pcm_open(11025, 8, 1) {         ; hertz, bits, channels
;       uword taken = rp6502_sound.pcm_write(&samples, 2000)   ; as many as fit: write the rest later
;       rp6502_sound.pcm_close()                    ; (waits until it has played)
;   }
;
; A level is how much quieter than full: 0 is full volume, 15 silent.  A rate is 0
; (fast: 2 ms to rise, 6 ms to fall) to 15 (8 s, 24 s).

%import syslib
%import rp6502_xram
%import diskio
%import conv

rp6502_sound {
    %option no_symbol_prefixing, ignore_unused

    ; ---- the sound generator ----
    const ubyte WAVE_SINE = $00
    const ubyte WAVE_SQUARE = $10
    const ubyte WAVE_SAWTOOTH = $20
    const ubyte WAVE_TRIANGLE = $30
    const ubyte WAVE_NOISE = $40

    uword psg_at = $ffff
    ubyte[8] psg_wave           ; each channel's wave and release rate, pan and gate:
    ubyte[8] psg_pan            ; kept here, since the two share a byte each with something else
    ubyte[8] psg_decay          ; ... and the decay level and rate

    ; The generator's 64 bytes at an address in XRAM (8 for a channel).  All channels
    ; silent.
    sub psg_on(uword address) -> bool {
        psg_at = address
        rp6502_xram.fill(address, 0, 64)
        ubyte k
        for k in 0 to 7 {
            psg_wave[k] = 0
            psg_pan[k] = 0
            psg_decay[k] = 0
        }
        return rp6502_xram.xreg1(0, 1, 0, address)
    }

    sub psg_off() {
        void rp6502_xram.xreg1(0, 1, 0, $ffff)
    }

    ; A channel's sound: its wave (WAVE_...), how much of each cycle plays (duty: 0 to
    ; 255, 128 is an even square wave) and where it is between the speakers (pan: -63
    ; left to 63 right).
    sub psg_voice(ubyte channel, ubyte wave, ubyte duty, byte pan) {
        uword at = psg_at + channel * $0008
        psg_wave[channel] = (psg_wave[channel] & 15) | wave
        psg_pan[channel] = ((pan as ubyte) << 1) | (psg_pan[channel] & 1)
        rp6502_xram.poke8(at + 2, duty)
        rp6502_xram.poke8(at + 5, psg_wave[channel])
        rp6502_xram.poke8(at + 6, psg_pan[channel])
    }

    ; A channel's volume over a note: it rises to the attack level, falls to the decay
    ; level and stays there while the note is held, then falls to silence.
    ; A level is 0 for the loudest to 15 for silence; a rate is 0 for the fastest to 15.
    sub psg_envelope(ubyte channel, ubyte attack_level, ubyte attack_rate, ubyte decay_level, ubyte decay_rate, ubyte release_rate) {
        uword at = psg_at + channel * $0008
        psg_wave[channel] = (psg_wave[channel] & $f0) | (release_rate & 15)
        rp6502_xram.poke8(at + 3, (attack_level << 4) | (attack_rate & 15))
        psg_decay[channel] = (decay_level << 4) | (decay_rate & 15)
        rp6502_xram.poke8(at + 4, psg_decay[channel])
        rp6502_xram.poke8(at + 5, psg_wave[channel])
    }

    ; How loud a channel's note is while it is held (0 the loudest to 15 silence): the
    ; envelope's decay level alone.  A note that is held changes at once, as long as
    ; the level is not louder than the attack level.
    sub psg_volume(ubyte channel, ubyte level) {
        psg_decay[channel] = (level << 4) | (psg_decay[channel] & 15)
        rp6502_xram.poke8(psg_at + channel * $0008 + 4, psg_decay[channel])
    }

    ; Start a note of that many hertz (up to 21845) on a channel; a note that still
    ; plays there is ended first.
    sub psg_note(ubyte channel, uword hertz) {
        psg_note3(channel, hertz * 3)
    }

    ; the same with the frequency in thirds of a hertz, which is what the generator
    ; has: for notes that are in tune
    sub psg_note3(ubyte channel, uword thirds) {
        uword at = psg_at + channel * $0008
        rp6502_xram.poke8(at + 6, psg_pan[channel] & $fe)
        rp6502_xram.poke16(at, thirds)
        psg_pan[channel] |= 1
        rp6502_xram.poke8(at + 6, psg_pan[channel])
    }

    ; the pitch of the note that plays, without starting it again (a slide)
    sub psg_pitch3(ubyte channel, uword thirds) {
        rp6502_xram.poke16(psg_at + channel * $0008, thirds)
    }

    ; let the note fade out
    sub psg_release(ubyte channel) {
        psg_pan[channel] &= $fe
        rp6502_xram.poke8(psg_at + channel * $0008 + 6, psg_pan[channel])
    }

    ; ---- the OPL2 ----
    uword opl_at = $ffff

    ; The chip's 256 registers at an address in XRAM.
    sub opl_on(uword address) -> bool {
        opl_at = address
        return rp6502_xram.xreg1(0, 1, 1, address)
    }

    sub opl_off() {
        void rp6502_xram.xreg1(0, 1, 1, $ffff)
    }

    ; Write a register.  The machine paces the writes as the chip needs them, from a
    ; queue of 256.
    sub opl(ubyte register, ubyte value) {
        rp6502_xram.poke8(opl_at + register, value)
    }

    ; a channel's note: its frequency number (0 to 1023) and octave (0 to 7), key on
    sub opl_note(ubyte channel, uword fnum, ubyte octave) {
        opl($a0 + channel, lsb(fnum))
        opl($b0 + channel, $20 | (octave << 2) | (msb(fnum) & 3))
    }

    sub opl_release(ubyte channel, uword fnum, ubyte octave) {
        opl($b0 + channel, (octave << 2) | (msb(fnum) & 3))
    }

    ; ---- sampled sound ----
    ubyte pcm_fd = 255
    ubyte[24] pcm_name

    ; Open the player: 1 to 48000 samples a second, of 8 bits (0 to 255, silence at
    ; 128) or 16 (signed, low byte first), 1 or 2 channels (left then right).
    sub pcm_open(uword rate, ubyte bits, ubyte channels) -> bool {
        pcm_close()
        void strings_put(strings_put(strings_put(strings_put(strings_put(&pcm_name, "PCM:"), conv.str_uw(rate)), ","), conv.str_ub(bits)), if channels == 2 ",2" else ",1")
        pcm_fd = diskio.open(&pcm_name, diskio.O_WRONLY)
        return pcm_fd != 255
    }

    ; Hand it samples: how many bytes it took.  It holds 4096 and does not wait, so
    ; write the rest later; the sound has no gap as long as it never runs empty.
    sub pcm_write(uword samples, uword count) -> uword {
        if pcm_fd == 255
            return 0
        uword total = 0
        while count != 0 {
            uword piece = count
            if piece > 512
                piece = 512
            rp6502.push_bytes(samples, piece)
            rp6502.ria_a = pcm_fd
            word put = rp6502.api(rp6502.OP_WRITE_XSTACK)
            if put <= 0
                break
            total += put as uword
            samples += put as uword
            count -= put as uword
            if (put as uword) < piece
                break
        }
        return total
    }

    ; the bytes that wait to be played
    sub pcm_waiting() -> uword {
        if pcm_fd == 255
            return 0
        return lsw(diskio.seek(pcm_fd, 0, diskio.SEEK_CUR))
    }

    ; throw away what waits: the sound stops
    sub pcm_stop() {
        if pcm_fd != 255
            void diskio.seek(pcm_fd, 0, diskio.SEEK_SET)
    }

    ; (waits until what was written has played)
    sub pcm_close() {
        if pcm_fd != 255 {
            diskio.close(pcm_fd)
            pcm_fd = 255
        }
    }

    ; (appends a string; where its end is)
    sub strings_put(uword target, uword text) -> uword {
        ubyte n = 0
        while text[n] != 0 {
            target[n] = text[n]
            n++
        }
        target[n] = 0
        return target + n
    }
}
