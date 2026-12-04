; Sound on the MEGA65: the twelve voices of its four SIDs with one call a voice, and
; the four sample channels.
;
;   mega65_audio.init()
;   mega65_audio.wave(0, mega65_audio.WAVE_PULSE)
;   mega65_audio.tone(0, mega65_audio.pitch(440), 12)   ; voice 0: 440 Hz, volume 12 of 15
;   mega65_audio.tone(0, mega65_audio.pitch(440), 6)    ; ... fading
;   mega65_audio.off(0)
;   mega65_audio.noise(5, 3000, 15)                     ; voice 5: noise
;   mega65_audio.release(4, 2)                          ; voice 4 fades out in 48 ms when it stops
;
; Voices 0 to 2 are the first SID's (on the right), 3 to 5 the second's (right), 6 to 8
; and 9 to 11 the two on the left.  A game calls tone() for a voice every frame, or
; whenever its pitch or volume changes, the way the SNES and NES libraries are used.
;
; A SID's voice has no volume of its own: the volume here is the level its envelope
; holds.  A SID lets that level fall at once but never rise, so tone() starts the note
; again when the volume is higher than it was (a click may be heard).
;
; A voice that stops falls silent at once (the SID's release rate 0, 6 ms), which may
; click.  release() gives a voice a slower rate, at a price: its next note after a
; silence then mostly starts late (see release()).
;
; Samples (8 bits, signed, in chip RAM):
;
;   mega65_audio.sample(0, $48000, 12000, 8000, 255, false)     ; channel 0: 12000 bytes at 8000 a second
;   mega65_audio.sample_off(0)

mega65_audio {
    %option ignore_unused

    const ubyte WAVE_TRIANGLE = $10
    const ubyte WAVE_SAW      = $20
    const ubyte WAVE_PULSE    = $40
    const ubyte WAVE_NOISE    = $80

    const ubyte VOICES = 12

    ubyte[VOICES] waves             ; the wave of each voice
    ubyte[VOICES] sounding          ; the wave it sounds with now (noise() changes it), 0 when silent
    ubyte[VOICES] volumes           ; the volume it sounds at
    uword[VOICES] pitches           ; and the pitch
    ubyte[VOICES] releases          ; how fast it falls silent: the SID's release rate, 0 to 15
    uword[4] sids = [$d400, $d420, $d440, $d460]

    ; Every voice silent, a square wave; every SID at its full volume.
    sub init() {
        ubyte i
        for i in 0 to 3 {
            uword sid = sids[i]
            ubyte r
            for r in 0 to 24
                @(sid + r) = 0
            @(sid + 24) = 15
        }
        for i in 0 to VOICES - 1 {
            waves[i] = WAVE_PULSE
            sounding[i] = 0
            volumes[i] = 0
            releases[i] = 0
            pulse_width(i, 2048)
        }
    }

    ; The first of the seven registers of a voice.
    sub registers(ubyte voice) -> uword {
        return sids[voice / 3] + (voice % 3) * $0007
    }

    ; The wave tone() gives the voice: one of the WAVE_ values.
    sub wave(ubyte voice, ubyte shape) {
        waves[voice] = shape
    }

    ; How much of a pulse wave's period is high: 0 to 4095 (2048: a square wave).
    sub pulse_width(ubyte voice, uword width) {
        uword reg = registers(voice)
        @(reg + 2) = lsb(width)
        @(reg + 3) = msb(width)
    }

    ; How fast the voice falls silent when it stops: the SID's release rate, 0 (6 ms
    ; from the full level, what init() gives every voice) to 15 (24 s).  2 (48 ms)
    ; takes the click of a voice that is cut off away.  With any rate but 0 a note
    ; that follows a silence mostly starts late, by up to 33 ms: the SID's envelope
    ; waits for its counter to come round (so it was in Xemu).  Call it after init()
    ; and after mega65_music.init(), which both set 0 again.
    sub release(ubyte voice, ubyte rate) {
        releases[voice] = rate & 15
    }

    ; The voice sounds its wave at a pitch (what the SID's frequency register takes:
    ; see pitch()) and a volume of 0 (silent) to 15.
    sub tone(ubyte voice, uword frequency, ubyte volume) {
        sound(voice, waves[voice], frequency, volume)
    }

    ; The voice sounds noise instead, until the next tone().
    sub noise(ubyte voice, uword frequency, ubyte volume) {
        sound(voice, WAVE_NOISE, frequency, volume)
    }

    sub sound(ubyte voice, ubyte shape, uword frequency, ubyte volume) {
        uword reg = registers(voice)
        if volume == 0 {
            if sounding[voice] != 0 {
                @(reg + 6) = releases[voice]
                @(reg + 4) = sounding[voice]        ; let go: it falls silent at its release rate
                sounding[voice] = 0
                volumes[voice] = 0
            }
            return
        }
        if shape == sounding[voice] and volume == volumes[voice] and frequency == pitches[voice]
            return                                  ; (it sounds so already)
        pitches[voice] = frequency
        @(reg) = lsb(frequency)
        @(reg + 1) = msb(frequency)
        @(reg + 5) = 0                              ; as fast as it can rise and fall
        @(reg + 6) = volume << 4 | releases[voice]  ; to the level it holds
        if volume > volumes[voice] or sounding[voice] == 0
            @(reg + 4) = shape                      ; start again, to rise
        @(reg + 4) = shape | 1
        sounding[voice] = shape
        volumes[voice] = volume
    }

    ; The voice is silent.
    sub off(ubyte voice) {
        sound(voice, 0, 0, 0)
    }

    ; Every voice is silent.
    sub sound_off() {
        ubyte i
        for i in 0 to VOICES - 1
            off(i)
    }

    ; How loud one SID is (0 to 3), 0 to 15.
    sub volume(ubyte sid, ubyte level) {
        @(sids[sid] + 24) = level & 15
    }

    ; What tone() takes for a note: 0 is C four octaves below middle C, 12 the C above
    ; it ... 60 middle C, 69 the A of 440 Hz, up to 95 (the numbers of MIDI).
    sub note(ubyte number) -> uword {
        uword[12] top = [17557, 18601, 19708, 20880, 22121, 23436, 24830, 26306, 27871, 29528, 31284, 33144]
        if number > 95
            number = 95
        return top[number % 12] >> (7 - number / 12)
    }

    ; What tone() takes for a pitch in Hz (to about 3900): 16.78 times the number, for
    ; the SID's clock of 1 MHz.
    sub pitch(uword hz) -> uword {
        return hz * 16 + hz / 2 + hz / 4 + hz / 32
    }

    ; ---- sample channels ----

    ; Play length bytes of samples from an address in chip RAM (which must not cross a
    ; 64 KB boundary) on a channel (0 and 1 sound on the left, 2 and 3 on the right), at
    ; rate samples a second and a volume of 0 to 255; again: over and over.
    sub sample(ubyte channel, long address, uword length, uword rate, ubyte level, bool again) {
        uword reg = mega65.AUDIO_CHANNEL0 + channel * $0010
        ; the chip's step for a sample: rate * 2^24 / 40500000, which is rate * 0.41425
        long step = (rate as long) * 27148 >> 16
        mega65.AUDEN |= $80
        @(reg) = 0
        @(reg + 1) = lsb(lsw(address))              ; where it begins again
        @(reg + 2) = msb(lsw(address))
        @(reg + 3) = lsb(msw(address))
        uword end = lsw(address) + length
        @(reg + 7) = lsb(end)                       ; where it ends, in the same bank
        @(reg + 8) = msb(end)
        @(reg + 10) = lsb(lsw(address))             ; where it is
        @(reg + 11) = msb(lsw(address))
        @(reg + 12) = lsb(msw(address))
        @(reg + 4) = lsb(lsw(step))
        @(reg + 5) = msb(lsw(step))
        @(reg + 6) = lsb(msw(step))
        @(reg + 9) = level
        if again
            @(reg) = %11000010                      ; on, over and over, 8 bits
        else
            @(reg) = %10000010
    }

    ; The channel is silent.
    sub sample_off(ubyte channel) {
        @(mega65.AUDIO_CHANNEL0 + channel * $0010) = 0
    }

    ; Is the channel still playing (a sample that is not played over and over ends).
    sub sample_playing(ubyte channel) -> bool {
        return @(mega65.AUDIO_CHANNEL0 + channel * $0010) & $80 != 0
    }
}
