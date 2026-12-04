; Which MEGA65 the program is running on.
;
;   %import mega65_machine
;   if mega65.has_attic() ...               ; is there attic RAM ($8000000 on)
;   megabytes = mega65.attic_megabytes()    ; how much: 0, 8, 16
;   if mega65.model() == mega65.MODEL_R6 ...
;   if mega65.rom_version() >= 920395 ...
;
; (60 or 50 frames a second: mega65.is_ntsc(), which needs no import.)
;
; A program with overlays keeps them in the attic RAM on the mega65 target and is
; started by loading them there without asking: the target is for machines that have it.

%import syslib
%import mega65_dma

mega65 {
    %option merge

    ; model(): the board the machine is built on
    const ubyte MODEL_R1 = 1
    const ubyte MODEL_R2 = 2
    const ubyte MODEL_R3 = 3                ; (Xemu says this one)
    const ubyte MODEL_R4 = 4
    const ubyte MODEL_R5 = 5
    const ubyte MODEL_R6 = 6
    const ubyte MODEL_MEGAPHONE_R1 = $21
    const ubyte MODEL_MEGAPHONE_R4 = $22
    const ubyte MODEL_NEXYS4 = $40
    const ubyte MODEL_NEXYS4DDR = $41
    const ubyte MODEL_NEXYS4DDR_WIDGET = $42
    const ubyte MODEL_QMTECH_A100T = $60
    const ubyte MODEL_QMTECH_A200T = $61
    const ubyte MODEL_QMTECH_A325T = $62
    const ubyte MODEL_WUKONG = $fd
    const ubyte MODEL_SIMULATION = $fe
    const ubyte MODEL_EMULATION = $ff

    ; The board's number, as the machine itself gives it: one of the MODEL_ values.
    sub model() -> ubyte {
        return @($d629)
    }

    ; Is there attic RAM.  (The boards R1, R2 and the Nexys ones have none; R3 and
    ; newer have it.  This asks the memory itself, not the board's number.)
    sub has_attic() -> bool {
        return attic_megabytes() != 0
    }

    ; How many megabytes of attic RAM there are from $8000000 on (0: none), found by
    ; writing a byte at the start of each megabyte and reading it back; what was there
    ; is put back.  It takes a moment: ask once and keep the answer.
    sub attic_megabytes() -> ubyte {
        ubyte[16] kept
        ubyte i
        ; every megabyte gets its own number, the highest first: memory that is seen
        ; again further up (a smaller chip) ends with the lower megabyte's number
        for i in 15 downto 0 {
            kept[i] = attic_get(i)
            attic_set(i, i ^ $a5)
        }
        ubyte found = 0
        while found < 16 and attic_get(found) == found ^ $a5
            found++
        ; (and once more with other numbers: a line that nothing drives can give back
        ; what was last written)
        for i in 15 downto 0
            attic_set(i, i ^ $5a)
        ubyte again = 0
        while again < found and attic_get(again) == again ^ $5a
            again++
        for i in 0 to 15
            attic_set(i, kept[i])
        return again
    }

    ubyte attic_byte

    sub attic_get(ubyte megabyte) -> ubyte {
        mega65_dma.copy(mklong2($0800 + megabyte * $0010, 0), &attic_byte as long, 1)
        return attic_byte
    }

    sub attic_set(ubyte megabyte, ubyte value) {
        attic_byte = value
        mega65_dma.copy(&attic_byte as long, mklong2($0800 + megabyte * $0010, 0), 1)
    }

    ; The ROM's version as a number: 920413 for the ROM that calls itself V920413.
    ; 0 when the ROM has no such text (a C65's own ROM of 1991, or another one).
    sub rom_version() -> long {
        ubyte[7] text
        mega65_dma.copy($20016, &text as long, 7)
        if text[0] != $56               ; 'V'
            return 0
        long version = 0
        ubyte i
        for i in 1 to 6 {
            if text[i] < $30 or text[i] > $39
                return 0
            version = version * 10 + (text[i] - $30)
        }
        return version
    }
}
