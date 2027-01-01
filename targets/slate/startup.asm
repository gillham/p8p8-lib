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
;           }}
;       }

;
; (What the block does not say has these values: they are weak symbols of its
; namespace, and a program's own win.)
        .weak
p8b_slateapp .block
        .bend
        .endweak
        .namespace p8b_slateapp
        .weak
title = "Prog8"
gui = 0
path = 0
icon = 0
system = 1
        .endweak
        .endnamespace

        .cerror len(p8b_slateapp.title) > 11, "the title in the block slateapp is longer than 11 characters"
        .text "SHALE816"
        .word p8b_slateapp.system       ; the system version the program needs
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

; R0-R15 (cx16.r0 ...): the direct page belongs to the task and is not at a fixed
; address, so they are here, where the library's code can index them.
        .fill 32, 0

p8_slate_entry
        .al
        .xl
        sta  p8_slate_arguments
        tsc
        sta  p8_slate_stack
        sep  #$30
        .as
        .xs
        jsr  p8_sys_startup.init_system
        jsr  p8_sys_startup.init_system_phase2
        jsr  p8b_main.p8s_start
        jmp  p8_sys_startup.cleanup_at_exit

p8_slate_arguments .word 0              ; the address of the argument string
p8_slate_stack     .word 0              ; the stack pointer at the start

; A jump through the pointer in P8ZP_SCRATCH_W1.  "jmp (P8ZP_SCRATCH_W1)" would read
; the address from page 0 of memory, which is not this task's direct page.  Keeps the
; registers and the carry.
prog8_far_through
        rep  #$20
        dec  P8ZP_SCRATCH_W1
        sep  #$20
        pei  (P8ZP_SCRATCH_W1)
        rts
