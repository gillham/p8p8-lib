; Sound of the host library: sixteen voices that the program sets, as a sound chip's registers are set,
; usually once a frame (see docs/host_sdk.md).  A voice has a wave, a pitch and a volume; volume 0 lets it go.
;
;     host_audio.init()
;     host_audio.voice(0, host_audio.PULSE, 440, 12)       ; the A above middle C
;     ...
;     host_audio.voice(0, host_audio.PULSE, 440, 0)        ; let go: it fades over its release time
;
; The samples are made on a thread of their own (host_audio.c, which is compiled with the program), so
; the sound goes on while the program is busy.  A voice comes up and changes volume within two
; thousandths of a second and fades when it is let go, so nothing clicks.  When the program is held
; up, the sound fades until it is back (stall()).

%import host
%link "host_audio.c"
%link "SDL2"

host_audio {
    %option ignore_unused

    const ubyte VOICES = 16
    const ubyte PULSE = 0
    const ubyte SAW = 1
    const ubyte TRIANGLE = 2
    const ubyte NOISE = 3
    const uword RATE = 44100            ; samples a second

    extsub p8host_audio_init() -> long
    extsub p8host_audio_voice(long voice, long wave, long hz16, long volume)
    extsub p8host_audio_width(long voice, long duty)
    extsub p8host_audio_release(long voice, long frames)
    extsub p8host_audio_master(long volume)
    extsub p8host_audio_render(pointer samples, long count)
    extsub p8host_audio_pulse(pointer words, long frames)

    bool ready                          ; the machine's sound is open

    sub init() -> bool {
        ; -- the sound is opened; false when the machine gives none, and then the routines here do nothing
        ;    that is heard.  Every voice starts silent, a square pulse, with a release of 2 frames.
        ubyte v
        for v in 0 to VOICES - 1 {
            p8host_audio_voice(v, PULSE, 0, 0)
            p8host_audio_width(v, 128)
            p8host_audio_release(v, 2)
        }
        stall(6)
        ready = p8host_audio_init() == 0
        return ready
    }

    sub stall(ubyte frames) {
        ; -- the sound fades out when the program has not come by for this many frames (6 at the start:
        ;    a tenth of a second), and comes back when it does; 0: never.  A program comes by when it
        ;    waits for a frame, for a time or for a key (host.wait_frame, sys.wait, the key routines), or
        ;    calls host.refresh().  So a program that is held up (the window changes to the whole screen,
        ;    a file is read, it is stopped) does not leave its last notes sounding on.
        p8host_audio_pulse(&host.pulse, frames)
    }

    sub voice(ubyte v, ubyte wave, uword hz, ubyte volume) {
        ; -- a voice's wave, its pitch in hertz and its volume, 0 to 15; with volume 0 it fades, as the
        ;    wave and at the pitch it had, and is silent.
        ;    For NOISE the pitch is how many new levels a second: thousands hiss, hundreds rumble.
        p8host_audio_voice(v, wave, hz as long * 16, volume)
    }

    sub voice_fine(ubyte v, ubyte wave, long hz16, ubyte volume) {
        ; -- the same with the pitch in 16ths of a hertz, for notes: the A above middle C is 7040
        p8host_audio_voice(v, wave, hz16, volume)
    }

    sub width(ubyte v, ubyte duty) {
        ; -- a pulse's width: 128 is a square, less is thinner (0 is 128)
        p8host_audio_width(v, duty)
    }

    sub release(ubyte v, ubyte frames) {
        ; -- how many frames (60ths of a second) the voice takes to fade when it is let go
        p8host_audio_release(v, frames)
    }

    sub master(ubyte volume) {
        ; -- the volume of everything, 0 to 15 (15 at the start)
        p8host_audio_master(volume)
    }

    sub silence() {
        ; -- every voice let go
        ubyte v
        for v in 0 to VOICES - 1
            p8host_audio_voice(v, PULSE, 0, 0)
    }

    sub render(^^word samples, uword count) {
        ; -- samples made here and now, signed words, RATE of them a second: for a program that has not
        ;    called init() (a test, or one that writes the sound to a file).  Nothing when the sound is open.
        p8host_audio_render(samples, count)
    }
}
