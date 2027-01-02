;
; --- the start of a program for Slate: the header of NAME.APP, and the entry ---
;
; What p8c writes before this: "* = $a000" and the label prog8_program_start.
; The system loads the file at $a000 in a RAM bank of the new task and starts it at
; the header's entry, in native mode with 16-bit registers: A = the address of its
; argument string, D = its direct page, handles 0 and 1 = its input and output.
;
; A program's block "slateapp" sets what the header says about it:
;       slateapp {
;           %option force_output
;           %asm {{
;       title = "My program"    ; up to 11 characters
;       gui = 1                 ; it opens windows (it then has no input and output)
;       path = 1                ; its argument is a file: it is given the full path
;       icon = 7                ; 1 + an ICON_ number of the system's, 0 for none
;       system = 5              ; the system version it needs (1 unless it says so)
;       runtime = 1             ; print and calculate through the runtime library in the
;                               ; system's ROM (a draft of Slate's: see docs/SLATE.md)
;           }}
;       }

;
; (What the block does not say has these values: they are weak symbols of its
; namespace, and a program's own win.)
        .weak
p8b_slateapp .block
        .bend
        .endweak
        .weak
p8_slate_runtime = 0
        .endweak
        .namespace p8b_slateapp
        .weak
title = "Prog8"
gui = 0
path = 0
icon = 0
system = 1
runtime = p8_slate_runtime      ; (0, or what "p8c -D p8_slate_runtime=1" says: for trying programs as they are)
        .endweak
        .endnamespace

; (a module of the library that needs a later system says so: xmem, the far memory)
        .weak
p8b_xmem .block
        .bend
        .endweak
        .namespace p8b_xmem
        .weak
needs_system = 1
        .endweak
        .endnamespace

        .cerror len(p8b_slateapp.title) > 11, "the title in the block slateapp is longer than 11 characters"
        .text "SHALE816"
p8_slate_needs_own = p8b_slateapp.runtime != 0 ? 6 : (p8_overlay_count != 0 ? 5 : 1) ; (the runtime library: 6; several banks: 5, for the low memory)
p8_slate_needs = p8b_xmem.needs_system > p8_slate_needs_own ? p8b_xmem.needs_system : p8_slate_needs_own
        .word p8b_slateapp.system < p8_slate_needs ? p8_slate_needs : p8b_slateapp.system      ; the system version the program needs
        .word (p8b_slateapp.gui != 0 ? 1 : 0) | (p8b_slateapp.path != 0 ? 2 : 0)
        .word 1                         ; RAM banks
        .word 0, 0                      ; the file's size and the checksum: p8c fills them in
        .word p8_slate_entry
        .word p8b_slateapp.icon
        .text p8b_slateapp.title
        .fill 12 - len(p8b_slateapp.title), 0
        .word 0                         ; the size's high word
        .fill 4, 0
        .cerror * != prog8_program_start + 40, "the header is not 40 bytes"

        .if p8_overlay_count != 0
; A program of several banks: the system fills in the RAM bank of each of the
; program's banks here, in every one of them; and p8c the address of the bank's list
; of places to adjust (the first bank: the main program's, which is the same in every
; bank, and behind it the list of its values; the others: the overlay's).
p8_slate_banktable .fill 32, 0
p8_slate_list      .word 0

; p8_slate_prepare is called first of all, in native mode with 16-bit registers, and
; keeps A.  It
;   - asks the system for the low memory of the variables (p8_low_base ... p8_low_end
;     as the program was assembled; the system says where it really is, a whole page);
;   - goes through the program's banks and adds the difference, in pages, to every
;     byte that a list names (a byte for each place, how far it is from the one before;
;     255: go on 254 bytes; 0: the end): in every bank the main program's places, from
;     the first bank's list, and then the overlay's from the bank's own.  The code here
;     runs in whichever bank is chosen, in that bank's copy of itself;
;   - copies the values of the variables that have one to the low memory, which the
;     system gave all zero.  They are in the first bank only, behind the main program.
; Until it is done, nothing may use a variable; it uses none itself, only cells of
; the direct page ($48-$4f).
p8_slate_prepare .proc
        .al
        .xl
        pha
        lda  #p8_low_end - p8_low_base
        ldy  #0                         ; MEMORY_GET
        ldx  #$1c
        cop  #0
        bcc  _got
        lda  #_sorry
        sta  $00
        lda  #_sorry_end - _sorry
        sta  $02
        lda  #1
        ldx  #$0d                       ; WRITE
        cop  #0
        lda  #11                        ; E_MEMORY
        ldx  #$01                       ; EXIT
        cop  #0
_got    sta  $4a                        ; where it is
        sec
        sbc  #p8_low_base               ; (the list has this operand too: it is adjusted like the rest, after its use)
        xba                             ; both are whole pages: the difference in pages
        sep  #$20
        .as
        sta  $4c
        stz  $4f
        ldx  #0
_bank   lda  p8_slate_banktable,x
        sta  $48                        ; the bank to adjust
        phx
        lda  p8_slate_banktable
        sta  $49                        ; the bank of the list: the first
        sta  @w $0000
        ldx  p8_slate_list
        ldy  #prog8_program_start - 1
        jsr  p8_slate_apply
        lda  1,s
        beq  +                          ; (the first bank: the list of its values follows the main program's)
        lda  $48
        sta  $49
        sta  @w $0000
        ldx  p8_slate_list
        beq  _done
+       ldy  #p8_slate_window - 1
        jsr  p8_slate_apply
_done   plx
        inx
        cpx  prog8_program_start + 12   ; the header's number of banks
        bcc  _bank
        lda  p8_slate_banktable
        sta  @w $0000                   ; the first bank again
        rep  #$20
        .al
        lda  #p8_low_data_end - p8_low_base
        beq  +
        dec  a
        ldx  #p8_low_image
        ldy  $4a
        mvn  #0, #0
+       pla
        rts

_sorry  .text "not enough low memory", 10
_sorry_end
        .pend

; (the system wants the entry of a program of several banks behind the first page)
        .cerror * > prog8_program_start + $100, "the start code is larger than the bank's first page"
        .fill prog8_program_start + $100 - *, 0

; (the part of p8_slate_prepare that the first page has no room for)
; the list at X, in bank $49, for the places from Y + 1 on in bank $48
p8_slate_apply .proc
        .as
        .xl
        lda  $49
        sta  @w $0000
        lda  @w 0,x
        inx
        pha
        lda  $48
        sta  @w $0000
        pla
        beq  _end
        cmp  #255
        bne  _place
        rep  #$20
        .al
        tya
        clc
        adc  #254
        tay
        sep  #$20
        .as
        bra  p8_slate_apply
_place  sta  $4e
        rep  #$20
        .al
        tya
        clc
        adc  $4e
        tay
        sep  #$20
        .as
        lda  @w 0,y
        clc
        adc  $4c
        sta  @w 0,y
        bra  p8_slate_apply
_end    rts
        .pend
        .endif

p8_slate_entry
        .al
        .xl
        .if p8_overlay_count != 0
        jsr  p8_slate_prepare           ; (keeps A)
        .endif
        sta  p8_slate_arguments
        tsc
        sta  p8_slate_stack
        .if p8b_slateapp.runtime != 0
        ; the library in this ROM must be the draft the program was built for
        jsr  RT_VERSION
        cmp  #RT_DRAFT
        beq  +
        lda  #_other
        sta  $00
        lda  #_other_end - _other
        sta  $02
        lda  #1
        ldx  #$0d                       ; WRITE
        cop  #0
        lda  #20                        ; E_VERSION
        ldx  #$01                       ; EXIT
        cop  #0
_other  .text "the ROM has another runtime library", 10
_other_end
+
        .endif
        sep  #$30
        .as
        .xs
        jsr  p8_sys_startup.init_system
        jsr  p8_sys_startup.init_system_phase2
        jsr  p8b_main.p8s_start
        jmp  p8_sys_startup.cleanup_at_exit

; (among the variables that the program's own start code does not clear)
        .section BSS_NOCLEAR
p8_slate_arguments .word ?              ; the address of the argument string
p8_slate_stack     .word ?              ; the stack pointer at the start
        .send BSS_NOCLEAR

; A jump through the pointer in P8ZP_SCRATCH_W1.  "jmp (P8ZP_SCRATCH_W1)" would read
; the address from page 0 of memory, which is not this task's direct page.  Keeps the
; registers and the carry.
prog8_far_through
        rep  #$20
        dec  P8ZP_SCRATCH_W1
        sep  #$20
        pei  (P8ZP_SCRATCH_W1)
        rts
