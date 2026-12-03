; Random numbers for a game on the MEGA65.
;
;   %import mega65_random
;   mega65.randomize()                  ; once: math's generator starts somewhere new every run
;   b = math.rnd()                      ; then Prog8's own random numbers, as on every machine
;   w = math.randrangew(1000)
;
;   b = mega65.random()                 ; or a byte from the machine's own source of noise

%import syslib
%import math

mega65 {
    %option merge

    ; Seed math's random numbers from the machine: its noise register, the raster line
    ; and a timer.
    sub randomize() {
        math.rndseed(sys.entropy() | 1, sys.entropy() | 1)
    }

    ; A random byte from the machine itself (slower to change than math.rnd(): do not
    ; read it many times in a row for many numbers).
    sub random() -> ubyte {
        return RANDOM
    }
}
