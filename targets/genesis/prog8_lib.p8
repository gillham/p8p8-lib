; The start and the end of a program for the Sega Genesis / Mega Drive (the genesis
; target of p8p8): the cartridge's vectors and header, and what makes the machine
; ready.

%option no_symbol_prefixing, ignore_unused

p8_sys_startup {
    %option force_output

    ; The ROM begins with the 68000's vectors (the stack and where the program
    ; starts, then the exceptions and interrupts) and, at $100, the header that the
    ; machine and its emulators read.  p8c fills in the header's checksum and the
    ; ROM's last address when it has the file.
    ;
    ; They are a macro, which the compiler calls at the end of the program's
    ; assembly, so that it sees what the program has defined:
    ;   a macro p8_genesis_title that writes the game's name (dc.b "MY GAME", at
    ;   most 48 characters): the header's two names, "P8P8 PROGRAM" without it;
    ;   the symbol p8_genesis_save (the module genesissave): the cartridge has 8 KB
    ;   of RAM that a battery keeps.
    %asm {{
p8_genesis_header macro
    section .header,code
            dc.l    $00fffffe, prog8_program_start
            dc.l    p8_genesis_bus, p8_genesis_odd, p8_genesis_fault, p8_genesis_fault
            dc.l    p8_genesis_fault, p8_genesis_fault, p8_genesis_fault, p8_genesis_fault
            dc.l    p8_genesis_fault, p8_genesis_fault, p8_genesis_fault, p8_genesis_fault
            dc.l    p8_genesis_fault, p8_genesis_fault, p8_genesis_fault, p8_genesis_fault
            dc.l    p8_genesis_fault, p8_genesis_fault, p8_genesis_fault, p8_genesis_fault
            dc.l    p8_genesis_fault, p8_genesis_fault
            ; the interrupts: none, 1, 2 (the controller port's), 3, 4 (a line of the
            ; picture), 5, 6 (the vertical blank), 7
            dc.l    p8_genesis_rte, p8_genesis_rte, p8_genesis_rte, p8_genesis_rte
            dc.l    p8_genesis_rte, p8_genesis_rte, p8_genesis_vblank, p8_genesis_rte
            ; the traps and what is not used
            dcb.l   32,p8_genesis_rte
            ; the header
            dc.b    "SEGA GENESIS    "
            dc.b    "(C)P8P8 2026.NOV"
p8_genesis_name1:
            ifmacrod p8_genesis_title
            p8_genesis_title
            else
            dc.b    "P8P8 PROGRAM"
            endif
            dcb.b   48-(*-p8_genesis_name1),' '     ; the name at home: 48 characters
p8_genesis_name2:
            ifmacrod p8_genesis_title
            p8_genesis_title
            else
            dc.b    "P8P8 PROGRAM"
            endif
            dcb.b   48-(*-p8_genesis_name2),' '     ; the name abroad
            dc.b    "GM 00000000-00"
            dc.w    0                       ; the checksum
            dc.b    "J               "      ; a controller of three buttons
            dc.l    0, $0001ffff            ; the ROM, from and to
            dc.l    $00ff0000, $00ffffff    ; the RAM
            ifd     p8_genesis_save
            dc.b    "RA", $f8, $20          ; RAM with a battery, a byte at every odd address
            dc.l    $00200001, $00203fff
            else
            dc.b    "            "          ; no RAM in the cartridge
            endif
            dc.b    "            "          ; no modem
            dc.b    "                                        "
            dc.b    "JUE             "      ; for every region
    section .text,code
            endm

p8_genesis_rte:
            rte

            ; an exception: the screen's background turns red and the program ends,
            ; with the code 253 for a word or a long at an odd address, 252 for memory
            ; that is not there, 255 for the others (an instruction that is none, a
            ; division by zero ...)
p8_genesis_bus:
            moveq   #252-256,d0
            bra.s   p8_genesis_stop
p8_genesis_odd:
            moveq   #253-256,d0
            bra.s   p8_genesis_stop
p8_genesis_fault:
            moveq   #255-256,d0
p8_genesis_stop:
            move.w  #$2700,sr
            move.l  #$c0000000,$c00004
            move.w  #$000e,$c00000
            move.b  d0,$fffffe
.stay:      bra.s   .stay

            ; the vertical blank, 60 times a second (50 on a PAL machine): the count
            ; of frames, the controllers, the list of sprites when it has changed, and
            ; the program's own routine when it has named one (genesis.on_vblank)
p8_genesis_vblank:
            movem.l d0-d1/a0-a1,-(sp)
            addq.l  #1,genesis.frames
            bsr     genesis.read_pads
            tst.b   genesis.vdp_busy
            bne.s   .none                   ; (the program is in the middle of writing to the chip)
            tst.b   genesis.sprites_dirty
            beq.s   .same
            bsr     genesis.p8_sprites_send
.same:      move.l  genesis.vblank_hook,d0
            beq.s   .none
            movem.l d2-d7/a2-a6,-(sp)
            movea.l d0,a0
            jsr     (a0)
            movem.l (sp)+,d2-d7/a2-a6
.none:
            movem.l (sp)+,d0-d1/a0-a1
            rte
    }}

    sub init_system() {
        %option noframe
        %asm {{
            move.w  #$2700,sr
            move.l  (sp)+,a3                ; (where this returns to)
            ; a machine with the TMSS wants to be told that the cartridge is one of Sega's
            move.b  $a10001,d0
            and.b   #$0f,d0
            beq.s   .old
            move.l  #'SEGA',$a14000
.old:
            ; the Z80 is stopped and stays so: the 68000 has its bus, and with it the
            ; sound chip
            move.w  #$0100,$a11100
            move.w  #$0100,$a11200
.bus:       btst    #0,$a11100
            bne.s   .bus
            ; the sound generator's four voices are silent
            move.b  #$9f,$c00011
            move.b  #$bf,$c00011
            move.b  #$df,$c00011
            move.b  #$ff,$c00011
            ; the RAM is zero, all of it but its last four bytes (nothing is on the stack:
            ; where this returns to is in a3; the last two bytes are where a program's
            ; exit code and its echo go, which a test's emulator watches), and the
            ; variables that have values get them from the ROM
            lea     $ff0000,a0
            move.w  #($fffc/4)-1,d0
.clear:     clr.l   (a0)+
            dbra    d0,.clear
            lea     p8_data_rom,a0
            lea     p8_data_start,a1
            move.l  #p8_data_size,d0
            beq.s   .nodata
.copy:      move.b  (a0)+,(a1)+
            subq.l  #1,d0
            bne.s   .copy
.nodata:
            ; the picture chip
            lea     $c00004,a1
            lea     $c00000,a0
            tst.w   (a1)
            lea     .registers(pc),a2
            move.w  #$8000,d0
            moveq   #18,d1
.reg:       move.b  (a2)+,d0
            move.w  d0,(a1)
            add.w   #$0100,d0
            dbra    d1,.reg
            ; its memory is empty.  (Never "clr" on the data port: the 68000 reads an
            ; operand before it clears it, and a read while the chip is set up for
            ; writing stops a real machine for good.)
            moveq   #0,d1
            move.l  #$40000000,(a1)
            move.w  #$7fff,d0
.vram:      move.w  d1,(a0)
            dbra    d0,.vram
            move.l  #$40000010,(a1)         ; the vertical scroll positions
            moveq   #39,d0
.vsram:     move.w  d1,(a0)
            dbra    d0,.vsram
            ; the colours: all black, and the last colour of each of the four palettes
            ; is a colour of the text (white, yellow, light blue, green)
            move.l  #$c0000000,(a1)
            moveq   #63,d0
.cram:      move.w  d1,(a0)
            dbra    d0,.cram
            move.l  #$c01e0000,(a1)
            move.w  #$0eee,(a0)
            move.l  #$c03e0000,(a1)
            move.w  #$00ee,(a0)
            move.l  #$c05e0000,(a1)
            move.w  #$0ea6,(a0)
            move.l  #$c07e0000,(a1)
            move.w  #$00e0,(a0)
            ; the font: tiles 1280 to 1407, and the same reversed in 1408 to 1535.  A
            ; row of a character is a byte; a row of a tile is four bits for each dot.
            move.l  #$60000002,(a1)         ; (the picture chip's memory from $a000)
            moveq   #0,d3
.pass:      lea     genesis.font_data,a2
            move.w  #1023,d2
.row:       moveq   #0,d0
            move.b  (a2)+,d0
            move.w  d0,d1
            lsr.w   #4,d0
            add.w   d0,d0
            move.w  .wide(pc,d0.w),d0
            eor.w   d3,d0
            move.w  d0,(a0)
            and.w   #15,d1
            add.w   d1,d1
            move.w  .wide(pc,d1.w),d1
            eor.w   d3,d1
            move.w  d1,(a0)
            dbra    d2,.row
            not.w   d3
            bne.s   .pass
            bsr     genesis.p8_sprites_reset
            ; the controllers' ports: the line that selects what they answer is an output
            moveq   #$40,d0
            move.b  d0,$a10009
            move.b  d0,$a1000b
            move.b  d0,$a10003
            move.b  d0,$a10005
            ; the picture is shown, the vertical blank interrupts
            move.w  #$8174,(a1)
            move.w  #$2000,sr
            jmp     (a3)

            ; the picture chip's registers 0 to 18: 320 by 224 dots (40 by 28 tiles),
            ; layers of 64 by 32 tiles; layer A's map at $c000, layer B's at $e000, the
            ; window's at $b000 (not used), the sprites' list at $d800, the horizontal
            ; scroll positions at $dc00; an address goes up by 2 after each word
.registers: dc.b    $04, $34, $30, $2c, $07, $6c, $00, $00, $00, $00
            dc.b    $ff, $00, $81, $37, $00, $02, $01, $00, $00
            even
            ; four dots of a character's row as four dots of a tile's, in colour 15
.wide:      dc.w    $0000, $000f, $00f0, $00ff, $0f00, $0f0f, $0ff0, $0fff
            dc.w    $f000, $f00f, $f0f0, $f0ff, $ff00, $ff0f, $fff0, $ffff
            ; !notreached!
        }}
    }

    sub init_system_phase2() {
        %option noframe
        %asm {{
            moveq   #0,d0
            moveq   #0,d1
            moveq   #0,d2
            moveq   #0,d3
            moveq   #0,d4
            moveq   #0,d5
            moveq   #0,d6
            moveq   #0,d7
            move.w  d0,ccr
            suba.l  a0,a0
            suba.l  a1,a1
            suba.l  a2,a2
            suba.l  a3,a3
            suba.l  a4,a4
            suba.l  a5,a5
            suba.l  a6,a6
        }}
    }

    sub cleanup_at_exit() {
        %option noframe
        %asm {{
            bra     p8_sys_startup.terminate
        }}
    }

    sub terminate() {
        ; -- the program has ended (its code in d0): the machine stands still.  The code
        ;    goes to the byte before the last of the RAM, where a test's emulator sees it.
        %option noframe
        %asm {{
            move.b  d0,$fffffe
.stay:      stop    #$2000
            bra.s   .stay
            ; !notreached!
        }}
    }
}

prog8_lib {
    asmsub strcmp(str st1 @D0, str st2 @D1) -> byte @D0 {
        ; Compares two strings for sorting, case-sensitively.
        ; Returns -1 (255 as byte), 0 or 1.
        %asm {{
            movea.l  d0,a0
            movea.l  d1,a1
.loop:
            move.b   (a0)+,d0
            move.b   (a1)+,d1
            cmp.b    d1,d0
            bne      .diff
            tst.b    d0
            bne      .loop
            moveq    #0,d0
            rts
.diff:
            blo      .less
            moveq    #1,d0
            rts
.less:
            moveq    #-1,d0
            rts
        }}
    }
}
