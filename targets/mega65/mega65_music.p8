; A song and sound effects for the MEGA65's SIDs, played from tables: the game calls
; tick() once a frame and gives the data.
;
;   mega65_music.init()
;   mega65_music.play(&song, true)              ; from the start; true: over and over
;   mega65_music.effect(0, &zap, 5)             ; effect channel 0, rank 5
;   repeat {
;       ...
;       mega65_music.tick()                     ; once in the game's loop (or from mega65.on_vblank)
;   }
;   mega65_music.stop()
;
; tick() does the work of as many frames as have passed since it was last called, so the
; song keeps its time when the game's loop is slower than the picture, and it plays at
; the same speed at 50 and at 60 frames a second.
;
; A song (up to 8 tracks, on voices 0 to 7 of mega65_audio):
;
;   ubyte[] song = [
;       2,                      ; tracks
;       96,                     ; the length of a step in sixteenths of a sixtieth of a second (96: a tenth of a second)
;       ; for each track: wave, volume (1 to 15), frames for the volume to fall by one (0: held), and its notes:
;       mega65_audio.WAVE_PULSE, 12, 3,     60, 2,  64, 2,  67, 4,  0, 2,   255,
;       mega65_audio.WAVE_TRIANGLE, 15, 0,  36, 8,  43, 2,              255
;   ]
;
; A track's notes are pairs: the note (mega65_audio.note()'s numbers: 60 is middle C; 0 is
; a rest) and how many steps it lasts.  255 ends the track.  The song is over when its
; first track is, and starts again there when it is played over and over.
;
; An effect (4 channels, on voices 8 to 11) is a list of frames of three bytes: the pitch
; (what mega65_audio.tone() takes, low byte first) and the volume (0 to 15, plus 128 for
; noise); a volume byte of 255 ends it:
;
;   ubyte[] zap = [ $00,$40,15,  $00,$30,12,  $00,$20,9,  $00,$10,5,  0,0,255 ]
;
; A new effect on a channel takes the place of the one that sounds there unless that one's
; rank is higher.

%import mega65_audio

mega65_music {
    %option ignore_unused

    const ubyte TRACKS = 8
    const ubyte EFFECTS = 4
    const ubyte FIRST_EFFECT_VOICE = 8

    bool playing
    bool again
    uword song_at                   ; the song's table
    ubyte tracks
    ubyte step_length
    ubyte fraction                  ; sixteenths of a sixtieth since the last step
    uword[TRACKS] @nosplit start    ; each track's first note
    uword[TRACKS] @nosplit at       ; each track's next note
    ubyte[TRACKS] steps_left        ; of its note
    ubyte[TRACKS] note_now          ; the note that sounds (0: none)
    ubyte[TRACKS] level             ; its volume now
    ubyte[TRACKS] top_level         ; the track's volume
    ubyte[TRACKS] fall              ; frames for the volume to fall by one
    ubyte[TRACKS] fall_count
    uword[EFFECTS] @nosplit effect_at   ; the next frame of each channel's effect (0: none)
    ubyte[EFFECTS] effect_rank
    ubyte last_frame
    ubyte pal_fraction

    ; Everything silent.
    sub init() {
        mega65_audio.init()
        playing = false
        ubyte i
        for i in 0 to EFFECTS - 1
            effect_at[i] = 0
        last_frame = mega65.FRAMECOUNT
        pal_fraction = 0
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
            mega65_audio.wave(t, p[0])
            top_level[t] = p[1]
            fall[t] = p[2]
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
            note_now[t] = 0
        }
        fraction = step_length          ; (the first step is due at once)
    }

    ; The song is silent (the effects go on).
    sub stop() {
        if playing {
            ubyte t
            for t in 0 to tracks - 1
                mega65_audio.off(t)
        }
        playing = false
    }

    ; Play an effect on a channel (0 to 3).  Returns false when one of a higher rank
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
        ubyte now = mega65.FRAMECOUNT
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
                ubyte v = e[2]
                if v == 255 {
                    effect_at[t] = 0
                    mega65_audio.off(FIRST_EFFECT_VOICE + t)
                }
                else {
                    if v & 128 != 0
                        mega65_audio.noise(FIRST_EFFECT_VOICE + t, mkword(e[1], e[0]), v & 15)
                    else
                        mega65_audio.tone(FIRST_EFFECT_VOICE + t, mkword(e[1], e[0]), v & 15)
                    effect_at[t] = e + 3
                }
            }
        }
        if not playing
            return
        ; the song: its time is in sixteenths of a sixtieth of a second
        if mega65.is_ntsc()
            fraction += 16
        else {
            fraction += 19              ; (a fiftieth is 19.2 of them)
            pal_fraction++
            if pal_fraction == 5 {
                pal_fraction = 0
                fraction++
            }
        }
        while playing and fraction >= step_length {
            fraction -= step_length
            step()
        }
        ; the notes' volumes fall
        for t in 0 to tracks - 1 {
            if note_now[t] != 0 and fall[t] != 0 and level[t] > 1 {
                fall_count[t]++
                if fall_count[t] >= fall[t] {
                    fall_count[t] = 0
                    level[t]--
                    mega65_audio.tone(t, mega65_audio.note(note_now[t]), level[t])
                }
            }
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
                            restart()       ; (its first step is due at once: tick()'s loop takes it)
                        else
                            stop()
                        return
                    }
                    note_now[t] = 0
                    mega65_audio.off(t)
                    steps_left[t] = 255
                }
                else {
                    note_now[t] = p[0]
                    steps_left[t] = p[1]
                    at[t] = p + 2
                    if p[0] == 0
                        mega65_audio.off(t)
                    else {
                        level[t] = top_level[t]
                        fall_count[t] = 0
                        mega65_audio.off(t)         ; (so that the same note twice is heard twice)
                        mega65_audio.tone(t, mega65_audio.note(p[0]), level[t])
                    }
                }
            }
        }
    }
}
