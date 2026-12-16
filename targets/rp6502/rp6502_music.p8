; A song and sound effects for the Picocomputer 6502's sound generator, played from
; tables: the game calls tick() once a frame and gives the data.
;
;   rp6502_music.init($fe00)                    ; the sound generator's 64 bytes of XRAM
;   rp6502_music.play(&song, true)              ; from the start; true: over and over
;   void rp6502_music.effect(0, &zap, 5)        ; effect channel 0, rank 5
;   repeat {
;       ...
;       rp6502_music.tick()                     ; once in the game's loop
;   }
;   rp6502_music.stop()
;
; tick() does the work of as many frames as have passed since it was last called, so the
; song keeps its time when the game's loop is slower than the picture.
;
; A song (up to 6 tracks, on channels 0 to 5 of the sound generator):
;
;   ubyte[] song = [
;       2,                      ; tracks
;       96,                     ; the length of a step in sixteenths of a sixtieth of a second (96: a tenth of a second)
;       ; for each track: wave, volume (1 to 15), how fast the volume falls while the note is
;       ; held (0: it stays; else a rate, 1 slow to 15 fast), and its notes:
;       rp6502_sound.WAVE_SQUARE, 12, 6,        60, 2,  64, 2,  67, 4,  0, 2,   255,
;       rp6502_sound.WAVE_TRIANGLE, 15, 0,      36, 8,  43, 2,              255
;   ]
;
; A track's notes are pairs: the note (60 is middle C, 69 the A of 440 hertz; 0 is a
; rest) and how many steps it lasts.  255 ends the track.  The song is over when its
; first track is, and starts again there when it is played over and over.
;
; An effect (2 channels, on channels 6 and 7 of the sound generator) is a list of frames
; of three bytes: the pitch in thirds of a hertz (low byte first) and the volume (0 to
; 15, plus 128 for noise); a volume byte of 255 ends it:
;
;   ubyte[] zap = [ $00,$30,15,  $00,$24,12,  $00,$18,9,  $00,$0c,5,  0,0,255 ]
;
; A new effect on a channel takes the place of the one that sounds there unless that one's
; rank is higher.

%import rp6502_sound

rp6502_music {
    %option no_symbol_prefixing, ignore_unused

    const ubyte TRACKS = 6
    const ubyte EFFECTS = 2
    const ubyte FIRST_EFFECT_CHANNEL = 6

    bool playing
    bool again
    uword song_at                   ; the song's table
    ubyte tracks
    ubyte step_length
    ubyte fraction                  ; sixteenths of a sixtieth since the last step
    uword[TRACKS] @nosplit start    ; each track's first note
    uword[TRACKS] @nosplit at       ; each track's next note
    ubyte[TRACKS] steps_left        ; of its note
    uword[EFFECTS] @nosplit effect_at   ; the next frame of each channel's effect (0: none)
    ubyte[EFFECTS] effect_rank
    ubyte last_frame

    ; the notes of the octave from note 120 on, in thirds of a hertz; lower ones are
    ; these halved
    uword[12] @nosplit top_octave = [25116, 26610, 28192, 29868, 31644, 33526, 35519, 37632, 39869, 42240, 44752, 47413]

    ; Everything silent.  The sound generator's 64 bytes are at this address in XRAM.
    sub init(uword address) {
        void rp6502_sound.psg_on(address)
        playing = false
        ubyte i
        for i in 0 to EFFECTS - 1
            effect_at[i] = 0
        last_frame = rp6502.ria_vsync
    }

    ; a note's pitch in thirds of a hertz
    sub pitch(ubyte note) -> uword {
        ubyte octave = note / 12
        uword value = top_octave[note - octave * 12]
        if octave > 10
            return value
        return value >> (10 - octave)
    }

    ; Start a song at its beginning.
    sub play(uword song, bool repeated) {
        song_at = song
        again = repeated
        tracks = song[0]
        if tracks > TRACKS
            tracks = TRACKS
        step_length = song[1]
        uword p = song + 2
        ubyte t
        for t in 0 to tracks - 1 {
            rp6502_sound.psg_voice(t, p[0], 128, 0)
            ; the volume as a level (how much quieter than full); held, or falling to
            ; silence while the note lasts; a quick fade when it ends
            ubyte quiet = 15 - (p[1] & 15)
            if p[2] == 0
                rp6502_sound.psg_envelope(t, quiet, 0, quiet, 0, 4)
            else
                rp6502_sound.psg_envelope(t, quiet, 0, 15, 16 - (p[2] & 15), 4)
            p += 3
            start[t] = p
            while p[0] != 255
                p += 2
            p++
        }
        restart()
        playing = true
    }

    sub restart() {
        ubyte t
        for t in 0 to tracks - 1 {
            at[t] = start[t]
            steps_left[t] = 0
        }
        fraction = step_length          ; (the first step is due at once)
    }

    ; The song is silent (the effects go on).
    sub stop() {
        if playing {
            ubyte t
            for t in 0 to tracks - 1
                rp6502_sound.psg_release(t)
        }
        playing = false
    }

    ; Play an effect on a channel (0 or 1).  Returns false when one of a higher rank
    ; sounds there.
    sub effect(ubyte channel, uword frames, ubyte rank) -> bool {
        if effect_at[channel] != 0 and effect_rank[channel] > rank
            return false
        effect_at[channel] = frames
        effect_rank[channel] = rank
        return true
    }

    ; Does an effect sound on the channel.
    sub effect_playing(ubyte channel) -> bool {
        return effect_at[channel] != 0
    }

    ; Once in the game's loop.
    sub tick() {
        ubyte now = rp6502.ria_vsync
        ubyte frames = now - last_frame
        last_frame = now
        if frames > 10
            frames = 10                 ; (the game stood still: no need to catch all of it up)
        repeat frames
            frame()
    }

    ; The work of one frame of the picture.
    sub frame() {
        ubyte t
        ; the effects: a frame of each for a frame of the picture
        for t in 0 to EFFECTS - 1 {
            uword e = effect_at[t]
            if e != 0 {
                ubyte channel = FIRST_EFFECT_CHANNEL + t
                ubyte v = e[2]
                if v == 255 {
                    effect_at[t] = 0
                    rp6502_sound.psg_release(channel)
                }
                else {
                    ubyte quiet = 15 - (v & 15)
                    if v & 128 != 0
                        rp6502_sound.psg_voice(channel, rp6502_sound.WAVE_NOISE, 128, 0)
                    else
                        rp6502_sound.psg_voice(channel, rp6502_sound.WAVE_SQUARE, 128, 0)
                    rp6502_sound.psg_envelope(channel, quiet, 0, quiet, 0, 2)
                    if rp6502_sound.psg_pan[channel] & 1 == 0
                        rp6502_sound.psg_note3(channel, mkword(e[1], e[0]))
                    else
                        rp6502_sound.psg_pitch3(channel, mkword(e[1], e[0]))
                    effect_at[t] = e + 3
                }
            }
        }
        if not playing
            return
        ; the song: its time is in sixteenths of a sixtieth of a second
        fraction += 16
        while playing and fraction >= step_length {
            fraction -= step_length
            step()
        }
    }

    ; One step of the song: every track whose note is over takes its next one.
    sub step() {
        ubyte t
        for t in 0 to tracks - 1 {
            if steps_left[t] != 0
                steps_left[t]--
            if steps_left[t] == 0 {
                uword p = at[t]
                if p[0] == 255 {
                    if t == 0 {
                        ; the song is over
                        if again
                            restart()       ; (its first step is due at once: frame()'s loop takes it)
                        else
                            stop()
                        return
                    }
                    rp6502_sound.psg_release(t)
                    steps_left[t] = 255
                }
                else {
                    steps_left[t] = p[1]
                    at[t] = p + 2
                    if p[0] == 0
                        rp6502_sound.psg_release(t)
                    else
                        rp6502_sound.psg_note3(t, pitch(p[0]))
                }
            }
        }
    }
}
