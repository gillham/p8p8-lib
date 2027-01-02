; The entries of Slate's runtime library in ROM: -target slate.  MADE BY tools/slatert.py
; from Slate's include/runtime.inc (draft $8004); do not change it by hand.
;
; The library is a ROM bank that the system has selected when a program starts.  An
; entry is called with 16-bit registers; rt.entry does that for a Prog8 program:
;       failed, result = rt.entry(rt.MUL16, 300)       ; cx16.r11 = 500 before it
; See rt.entry below for where the other registers are.  Slate's docs/RUNTIME.md
; describes the entries; the comments here are its own short ones.

rt {
    %option no_symbol_prefixing, ignore_unused

    const uword BANK = $0010    ; its ROM bank
    const uword DRAFT = $8004    ; the draft this file describes; the top bit goes when it is none
    const uword UPPER = $8000    ; A-Z instead of a-z
    const uword FAR_BANKS = $0000    ; words of an area: how many banks it has
    const uword FAR_MAX = $0002
    const uword FAR_LIST = $0004    ; the banks' numbers, a byte each
    const uword OUT_HANDLE = $0000    ; where it is written to, or OUT_NONE: the text stays in the
    const uword OUT_BUFFER = $0002    ; address of the buffer
    const uword OUT_SIZE = $0004    ; its size, 1 or more
    const uword OUT_FILL = $0006    ; bytes in it, 0 at the start; without that zero
    const uword OUT_FLAGS = $0008    ; OUT_LINES: write after every line feed, not only when it is full
    const uword OUT_LENGTH = $000a
    const uword OUT_NONE = $ffff
    const uword OUT_LINES = $0001
    const uword OUT_BASE = $003f
    const uword OUT_SIGNED = $0040    ; "-" in front if it is negative, in any base
    const uword OUT_UPPER = $0080    ; A-Z instead of a-z
    const uword OUT_WIDTH = $0100    ; filled with blanks in front; a longer number is not cut
    const uword OUT_ZEROS = $4000    ; with zeros instead, behind the sign
    const uword OUT_LONG = $8000    ; 32 bits: Y = high word. Otherwise Y does not count
    const uword TIME_DATE = $0001    ; "2026-12-31", and a blank if the time follows
    const uword TIME_HOURS = $0002    ; "09:30"
    const uword TIME_WITH_SECONDS = $0004    ; with TIME_HOURS: "09:30:05"
    const uword TIME_12 = $0008    ; with TIME_HOURS: "9:30 AM", "12:30 PM"
    const uword TIME_COLUMN = $0010    ; with TIME_12: " 9:30 AM", so that all are equally long

    const uword VERSION = $c000    ; -> A = RT_DRAFT
    const uword HAS = $c003    ; A = $gs -> carry set if there is no such entry
    const uword MUL16 = $c030    ; A, Y = factors -> A, Y = product; carry set if it is above $FFFF
    const uword SMUL16 = $c033    ; the same, signed; carry set if it does not fit in A
    const uword UDIV16 = $c036    ; A / Y -> A = quotient, Y = remainder
    const uword SDIV16 = $c039    ; the same, signed
    const uword UDIV32_16 = $c03c    ; A, Y / X -> A, Y = quotient, X = remainder
    const uword MULDIV16 = $c03f    ; A * Y / X -> A = quotient, Y = remainder; carry set, A = $FFFF, Y = 0 if it does not fit
    const uword SQRT16 = $c042    ; A -> A = root, rounded down
    const uword MUL32 = $c060    ; A, Y * r0, r1 -> A, Y = low 32 bits, signed or not
    const uword UMUL64 = $c063    ; A, Y * r0, r1 -> r0-r3 = product, r0 lowest
    const uword UDIV32 = $c066    ; A, Y / r0, r1 -> A, Y = quotient, r0, r1 = remainder
    const uword SDIV32 = $c069    ; the same, signed
    const uword UDIV64 = $c06c    ; r0-r3 / A, Y -> r0-r3 = quotient, A, Y = remainder
    const uword SHL32 = $c06f    ; A, Y shifted left by X -> A, Y; X may be any number
    const uword SHR32 = $c072    ; right, with zeros
    const uword SAR32 = $c075    ; right, with the sign
    const uword SQRT32 = $c078    ; A, Y -> A = root, rounded down
    const uword U16_DEC = $c090    ; A = number. Up to 6 bytes
    const uword S16_DEC = $c093    ; A = signed number. Up to 7 bytes
    const uword U32_DEC = $c096    ; A, Y = number. Up to 11 bytes
    const uword S32_DEC = $c099    ; A, Y = signed number. Up to 12 bytes
    const uword U16_DEC0 = $c09c    ; A = number, Y = digits, 1-5
    const uword U32_DEC0 = $c09f    ; A, Y = number, r0 = digits, 1-10
    const uword U16_HEX = $c0a2    ; A = number, Y = digits, 1-4, + RT_UPPER
    const uword U32_HEX = $c0a5    ; A, Y = number, r0 = digits, 1-8, + RT_UPPER
    const uword U16_BIN = $c0a8    ; A = number, Y = digits, 1-16
    const uword U32_BASE = $c0ab    ; A, Y = number, r0 = base, 2-36, + RT_UPPER. Up to 33 bytes. Carry set, A = 0: not such a base
    const uword DEC_U16 = $c0c0    ; -> A = number, Y = used
    const uword DEC_S16 = $c0c3    ; with + or - in front -> A = number, Y = used
    const uword DEC_U32 = $c0c6    ; -> A, Y = number, r0 = used
    const uword DEC_S32 = $c0c9    ; with + or - in front -> A, Y = number, r0 = used
    const uword HEX_U16 = $c0cc    ; with or without $ in front -> A = number, Y = used
    const uword HEX_U32 = $c0cf    ; with or without $ in front -> A, Y = number, r0 = used
    const uword BIN_U16 = $c0d2    ; with or without % in front -> A = number, Y = used
    const uword BASE_U32 = $c0d5    ; X = base, 2-36 -> A, Y = number, r0 = used. Carry set, used 0: not such a base
    const uword ANY_U32 = $c0d8    ; $ or 0x = hex, % = binary, else decimal -> A, Y = number, r0 = used
    const uword MEM_COPY = $c0f0    ; A = from, X = to, Y = bytes. They may overlap
    const uword MEM_FILL = $c0f3    ; A = byte, X = to, Y = bytes
    const uword MEM_FILL_WORD = $c0f6    ; A = word, X = to, Y = words, up to 32767
    const uword MEM_COMPARE = $c0f9    ; A, X = areas, Y = bytes -> A = 0 equal, 1 first is greater, $FFFF less; Z set if equal
    const uword MEM_FIND = $c0fc    ; A = area, X = bytes, Y = byte -> A = its index; carry set, A = bytes: not there
    const uword MEM_SWAP = $c0ff    ; A, X = areas, Y = bytes. They must not overlap
    const uword MEM_REVERSE = $c102    ; A = area, Y = bytes
    const uword FAR_INIT = $c108    ; X = area, A = most banks, 1-255. It is empty then
    const uword FAR_RESIZE = $c10b    ; X = area, A, Y = bytes, 0 to give all back. What it had stays; what is new may contain anything. Carry set, A = E_MEMORY: no room, as before. Calls the system
    const uword FAR_GET = $c10e    ; X = area, A, Y = offset, r0 = to, r1 = bytes. Fastest when "to" is in low RAM
    const uword FAR_PUT = $c111    ; X = area, A, Y = offset, r0 = from, r1 = bytes
    const uword FAR_FILL = $c114    ; X = area, A, Y = offset, r0 = byte, r1, r2 = bytes
    const uword FAR_MOVE = $c117    ; X = area, A, Y = offset, r0, r1 = offset to copy to, r2, r3 = bytes, r4 = the area that is in, or 0 for the same. They may overlap
    const uword STR_LENGTH = $c120    ; A = string -> A = length
    const uword STR_COPY = $c123    ; A = from, X = to -> A = length
    const uword STR_COPY_MAX = $c126    ; Y = most characters; writes Y + 1 bytes at most -> A = length; carry set if it was cut
    const uword STR_APPEND = $c129    ; A = string, X = what to add -> A = new length
    const uword STR_APPEND_MAX = $c12c    ; Y = most characters of the result -> A = new length; carry set if it was cut
    const uword STR_COMPARE = $c12f    ; A, X = strings -> as RT_MEM_COMPARE
    const uword STR_COMPARE_MAX = $c132    ; Y = most characters to look at
    const uword STR_COMPARE_CASE = $c135    ; the same as RT_STR_COMPARE with a-z taken as A-Z
    const uword STR_FIND = $c138    ; A = string, Y = character -> A = index of the first; carry set, A = length: not there
    const uword STR_FIND_LAST = $c13b    ; the last one
    const uword STR_FIND_ANY = $c13e    ; A = string, X = string with characters -> A = index of the first that is one of them; carry set, A = length: none
    const uword STR_FIND_OTHER = $c141    ; the first that is none of them
    const uword STR_FIND_STR = $c144    ; A = string, X = what to look for -> A = index; carry set, A = length: not there
    const uword STR_LOWER = $c150    ; A = string, changed in place -> A = length
    const uword STR_UPPER = $c153    ; the same
    const uword STR_TRIM = $c156    ; A = string: take blanks and control characters off both ends -> A = length
    const uword STR_PAD_LEFT = $c159    ; A = string, X = character, Y = width: put it in front until the string is that long -> A = length
    const uword STR_PAD_RIGHT = $c15c    ; the same at the end
    const uword STR_TOKEN = $c15f    ; A = string, X = string with separators -> A = address of the first part between them, Y = its length. Go on at A + Y. Carry set: no more
    const uword STR_MATCH = $c162    ; A = string, X = pattern with * and ? -> carry set if it does not match
    const uword U16_FIELD = $c1b0    ; A = number
    const uword S16_FIELD = $c1b3    ; A = signed number
    const uword U32_FIELD = $c1b6    ; A, Y = number
    const uword S32_FIELD = $c1b9    ; A, Y = signed number
    const uword LINE_BREAK = $c1bc    ; A = string, Y = width -> A = length of its first line, broken at a blank or line feed and without blanks at its end, Y = index where the next begins; carry set: there is none
    const uword PRINT = $c1bf    ; A = string, written to handle 1 at once. Flush a block for handle 1 before
    const uword OUT_INIT = $c1c2    ; X = block, A = handle, Y = buffer, r0 = its size, r1 = flags
    const uword OUT_CHAR = $c1c5    ; A = character, X = block. Keeps X and Y, unlike all others, and A if carry is clear
    const uword OUT_STRING = $c1c8    ; A = string, X = block
    const uword OUT_BYTES = $c1cb    ; A = address, Y = how many, X = block
    const uword OUT_FLUSH = $c1ce    ; X = block: write what is in it. Without a handle: nothing happens
    const uword OUT_FORMAT = $c1d1    ; A = template, X = block, Y = address of its arguments
    const uword OUT_NUMBER = $c1d4    ; A = number, X = block, r0 = how: its base, 2-36, + OUT_WIDTH * the least width, 0-63, + any of the others. Carry set, A = E_ARG: not such a base
    const uword SORT_U8 = $c1e0    ; A = bytes, Y = how many
    const uword SORT_S8 = $c1e3    ; the same, signed
    const uword SORT_U16 = $c1e6    ; A = words, Y = how many
    const uword SORT_S16 = $c1e9    ; the same, signed
    const uword SORT_U16_SPLIT = $c1ec    ; A = low bytes, X = high bytes, Y = how many
    const uword SORT_S16_SPLIT = $c1ef    ; the same, signed
    const uword SEARCH_U8 = $c1f8    ; A = bytes, Y = how many, r0 = value -> A = index
    const uword SEARCH_S8 = $c1fb    ; the same, signed
    const uword SEARCH_U16 = $c1fe    ; A = words, Y = how many, r0 = value -> A = index
    const uword SEARCH_S16 = $c201    ; the same, signed
    const uword SEARCH_U16_SPLIT = $c204    ; A = low bytes, X = high bytes, Y = how many, r0 = value -> A = index
    const uword SEARCH_S16_SPLIT = $c207    ; the same, signed
    const uword RND_SEED = $c210    ; X = state, A, Y = seed, any 32 bits
    const uword RND16 = $c213    ; X = state -> A = next number, 0-65535
    const uword RND_BELOW = $c216    ; X = state, A = limit -> A = number from 0 to limit - 1; limit 0: 0
    const uword CRC32 = $c228    ; A = address, Y = bytes, r0, r1 = checksum so far, 0 at first -> A, Y and r0, r1 = the new one, as zip, PNG and crc32 have it
    const uword CRC16 = $c22b    ; A = address, Y = bytes, X = checksum so far -> A = the new one. Polynomial $1021, high bit first: start with 0 for XMODEM, $FFFF for "CCITT-FALSE"
    const uword STR_HASH = $c22e    ; A = string -> A = a number for it, to find it in a table: start with 5381, then for each character * 33 and ^ the character, in 16 bits
    const uword DATE_DAYS = $c240    ; r0-r2 = date -> A, Y = its number. Carry set: there is no such day
    const uword DAYS_DATE = $c243    ; A, Y = number of a day -> r0-r2 = date. Carry set, r0-r2 as before: not in these years
    const uword WEEKDAY = $c246    ; A, Y = number of a day in these years -> A = 1 (Monday) to 7 (Sunday)
    const uword MONTH_DAYS = $c249    ; A = year, Y = month -> A = how many days it has. Carry set, A = 0: no such month
    const uword TIME_SECONDS = $c24c    ; r0-r5 = date and time -> A, Y = seconds since 1970. Carry set: no such time, or not from 1970 to 7 February 2106, 6:28:15
    const uword SECONDS_TIME = $c24f    ; A, Y = seconds since 1970 -> r0-r5 = date and time
    const uword TIME_TEXT = $c252    ; r0-r5 = date and time, X = buffer, A = TIME_*, added -> A = length. Up to 23 bytes. Nothing is checked; numbers with too many digits become 99 or 9999

    ; Calls an entry (rt.entry: "call" is a builtin of the language).  What the library takes in A is the argument; X is cx16.r10, Y is
    ; cx16.r11, and r0-r7 are cx16.r0-r7.  Returns the carry and what the library left
    ; in A; X and Y are in cx16.r10 and cx16.r11 afterwards, r0-r7 in cx16.r0-r7.
    asmsub entry(uword address @R9, uword a @AY) -> bool @Pc, uword @AY {
        %asm {{
            sta  P8ZP_SCRATCH_W1
            sty  P8ZP_SCRATCH_W1+1
            rep  #$30
            .al
            .xl
            lda  cx16.r0
            sta  $00
            lda  cx16.r1
            sta  $02
            lda  cx16.r2
            sta  $04
            lda  cx16.r3
            sta  $06
            lda  cx16.r4
            sta  $08
            lda  cx16.r5
            sta  $0a
            lda  cx16.r6
            sta  $0c
            lda  cx16.r7
            sta  $0e
            pea  #_back-1
            lda  cx16.r9
            dec  a
            pha
            ldx  cx16.r10
            ldy  cx16.r11
            lda  P8ZP_SCRATCH_W1
            rts                         ; to the entry, which returns to _back
_back       stx  cx16.r10
            sty  cx16.r11
            pha                         ; (none of this changes the carry)
            lda  $00
            sta  cx16.r0
            lda  $02
            sta  cx16.r1
            lda  $04
            sta  cx16.r2
            lda  $06
            sta  cx16.r3
            lda  $08
            sta  cx16.r4
            lda  $0a
            sta  cx16.r5
            lda  $0c
            sta  cx16.r6
            lda  $0e
            sta  cx16.r7
            pla
            sep  #$30
            .as
            .xs
            xba
            tay
            xba
            rts
        }}
    }

    asmsub version() -> uword @AY {
        ; -- what the library in this ROM says it is; rt.DRAFT is what this file is for
        %asm {{
            rep  #$30
            .al
            .xl
            jsr  VERSION
            sep  #$30
            .as
            .xs
            xba
            tay
            xba
            rts
        }}
    }

    sub ready() -> bool {
        ; -- is the library the one this program was built for?
        return version() == DRAFT
    }
}
