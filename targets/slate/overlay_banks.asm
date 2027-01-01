;
; --- a program of several banks for Slate: what its start needs (experimental) ---
;
; Included in a program with overlays, in the main program, which is in every bank.
;
; The start code itself (p8_slate_prepare) is in startup.asm, in the first page of
; the bank, which the system wants before a program's entry.

        .cerror prog8_program_end > p8_overlay_window, "the main program is too large by ", prog8_program_end - p8_overlay_window, " bytes: with overlays it must end before their window"
