; Prog8 definitions for the Foenix F256K / F256K2 (and the Jr.) with the TinyCore MicroKernel

%option no_symbol_prefixing, ignore_unused

; compatibility layer: the Commodore names that programs for several machines use
cbm {
%option no_symbol_prefixing, ignore_unused

    ; the low byte of the clock (f256.jiffies), as it was at the last f256.poll() or cbm.RDTIM16()
    alias TIME_LO = f256.time_lo

    asmsub CHRIN() -> ubyte @A {
        ; -- waits for a key and returns it (no line editing, no echo).  Other events are filed, not lost.
        %asm {{
            phx
            phy
            jsr  f256.key_wait
            ply
            plx
            cmp  #0
            rts
        }}
    }

    asmsub CHROUT(ubyte character @ A) {
        %asm {{
            jmp f256.chrout
        }}
    }

    asmsub GETIN() -> bool @Pc, ubyte @A {
        ; -- a key if one was pressed (carry clear), else 0 with carry set.  Never waits.
        %asm {{
            phx
            phy
            jsr  f256.key_get
            ply
            plx
            cmp  #1         ; carry set when A is 0
            bcc  +
            clc
            rts
+           sec
            rts
        }}
    }

    inline asmsub GETIN2() -> ubyte @A {
        %asm {{
            jsr  cbm.GETIN
        }}
    }

    asmsub RDTIM() -> ubyte @A, ubyte @X, ubyte @Y {
        ; -- the clock in 1/60 s (the kernel's frame counter, counted on): A = low, X = middle, Y = high byte
        %asm {{
            jsr  f256.clock_update
            lda  f256.jiffies
            ldx  f256.jiffies+1
            ldy  f256.jiffies_hi
            rts
        }}
    }

    asmsub RDTIM16() -> uword @AY {
        ; -- the low 16 bits of the clock
        %asm {{
            jsr  f256.clock_update
            lda  f256.jiffies
            ldy  f256.jiffies+1
            rts
        }}
    }

    asmsub SETTIM(ubyte low @A, ubyte middle @X, ubyte high @Y) {
        %asm {{
            sta  f256.jiffies
            stx  f256.jiffies+1
            sty  f256.jiffies_hi
            rts
        }}
    }
}

f256 {
%option no_symbol_prefixing, ignore_unused, force_output
    ;
    ; Foenix F256 hardware definitions
    ;

    ; MMU controls
    &ubyte mem_ctrl     = $0000
    &ubyte io_ctrl      = $0001

    ; text screen size
    const ubyte DEFAULT_WIDTH = 80
    const ubyte DEFAULT_HEIGHT = 60
    ubyte screen_mode = 0
    ubyte screen_width = DEFAULT_WIDTH
    ubyte screen_height = DEFAULT_HEIGHT

    ; screen / color memory
    const uword Colors  = $C000 ; IO page 2
    const uword Screen  = $C000 ; IO page 3

    ; self tracked screen coordinates
    ; potentially could be at $04/$05 in reserved ZP area?
    ubyte screen_row = 0
    ubyte screen_col = 0
    ubyte screen_color = $e6    ; default text/background color: light blue on blue, as a C64 (the start loads its palette)
    ubyte inverse_mode = 0      ; draw reverse text

    asmsub chrout(ubyte character @ A) {
        %asm {{
_charptr = P8ZP_SCRATCH_W1
            phx                     ; preserve x
            phy                     ; preserve y
            cmp #$0d                ; check for carriage return
            beq _crlf
            cmp #$0a                ; check for line feed
            beq _crlf
            tax                     ; stash character in X
            ldy  screen_row         ; load our self-tracked row
            lda  screen_width       ; load current width of screen
            cmp  #40                ; check for 40 column mode
            beq  +
            tya
            asl  a
            tay
+           tya
            asl  a
            tay
            lda  _rows+1,y
            sta  _charptr+1
            lda  _rows,y
            clc
            adc  screen_col
            sta  _charptr
            bcc  +
            inc  _charptr+1
+           lda  f256.io_ctrl       ; save previous mapping
            pha                     ; on the stack
            lda  #2
            sta  f256.io_ctrl       ; map in screen memory
            txa                     ; get character back in A
            ldy  #0
            sta  (_charptr),y
            lda  #3
            sta  f256.io_ctrl       ; map in color memory
            lda  inverse_mode       ; check for inverse/reverse color mode
            beq  +                  ; 0=off, 1=on
            ; swap color nibbles
            lda  screen_color
            asl
            asl
            asl
            asl
            sta  P8ZP_SCRATCH_B1    ; save low nibble as high nibble
            lda  screen_color
            lsr  a
            lsr  a
            lsr  a
            lsr  a
            clc
            adc  P8ZP_SCRATCH_B1
            clc
            bcc _clrstr
            ; end swap color nibbles
+           lda  screen_color
_clrstr     sta  (_charptr),y       ; char + color use same $C000 in diff pages
            pla
            sta  f256.io_ctrl       ; restore previous mapping
            inc screen_col
            lda screen_col
            cmp screen_width
            bcc +                   ; less than current screen_width
_crlf       stz screen_col
            inc screen_row
            lda screen_row
            cmp screen_height
            bcc +
            sec
            jsr scroll_up
            dec screen_row
+           ply
            plx
            rts
_rows       .word  f256.Screen + range(0, 4800, 40)
            ; !notreached!
        }}
    }

    asmsub clear_text() clobbers(A,X,Y) {
        ; -- the text screen empty in the current colour, the cursor at the top left
        %asm {{
            lda  f256.io_ctrl
            pha
            lda  #2
            sta  f256.io_ctrl       ; the characters
            lda  #' '
            jsr  _fill
            lda  #3
            sta  f256.io_ctrl       ; the colours
            lda  screen_color
            jsr  _fill
            pla
            sta  f256.io_ctrl
            stz  screen_row
            stz  screen_col
            rts
_fill
            .if p8_f256_native != 0
            ; (the 65816's block move: each byte from the one before it)
            sta  f256.Screen
            clc
            xce                     ; (native mode for the move, whatever it was)
            php
            phb
            rep  #$30
            .al
            .xl
            lda  #DEFAULT_WIDTH*DEFAULT_HEIGHT-2
            ldx  #f256.Screen
            ldy  #f256.Screen+1
            mvn  #0, #0
            sep  #$30
            .as
            .xs
            plb
            plp
            xce
            rts
            .endif
            stz  P8ZP_SCRATCH_W1
            ldx  #>f256.Screen
            stx  P8ZP_SCRATCH_W1+1
            ldx  #19                ; 80 x 60 in 19 pages
            ldy  #0
-           sta  (P8ZP_SCRATCH_W1),y
            iny
            bne  -
            inc  P8ZP_SCRATCH_W1+1
            dex
            bne  -
            rts
        }}
    }

    ;
    ; implement here so chrout can work without importing textio.
    ;
    asmsub  scroll_up  (bool alsocolors @ Pc) clobbers(A,X)  {
        ; ---- scroll the whole screen 1 character up
        ;      contents of the bottom row are unchanged, you should refill/clear this yourself
        ;      Carry flag determines if screen color data must be scrolled too
        %asm {{
            .if p8_f256_native != 0
            ; (the 65816's block move, a matrix at a time)
            phy
            lda  f256.io_ctrl
            pha
            php
            lda  #2
            sta  f256.io_ctrl       ; the characters
            jsr  _rows_up
            plp
            bcc  +
            lda  #3
            sta  f256.io_ctrl       ; the colours
            jsr  _rows_up
+           pla
            sta  f256.io_ctrl
            ply
            rts
_rows_up    clc
            xce                     ; (native mode for the move, whatever it was)
            php
            phb
            rep  #$30
            .al
            .xl
            lda  #DEFAULT_WIDTH*DEFAULT_HEIGHT-1    ; (with the row after the last, as below: it is empty)
            ldx  #f256.Screen+DEFAULT_WIDTH
            ldy  #f256.Screen
            mvn  #0, #0
            sep  #$30
            .as
            .xs
            plb
            plp
            xce
            rts
            .else
            bcc  _scroll_screen

    +               ; scroll the screen and the color memory
            ldx #DEFAULT_WIDTH-1
    -
            lda #2
            sta f256.io_ctrl        ; map in screen memory
            .for row=1, row<=DEFAULT_HEIGHT, row+=1
                lda  f256.Screen + DEFAULT_WIDTH*row,x
                sta  f256.Screen + DEFAULT_WIDTH*(row-1),x
            .next
            lda #3
            sta f256.io_ctrl        ; map in color memory
            .for row=1, row<=DEFAULT_HEIGHT, row+=1
                lda  f256.Colors + DEFAULT_WIDTH*row,x
                sta  f256.Colors + DEFAULT_WIDTH*(row-1),x
            .next


            dex
            bpl  -
            lda #0
            sta f256.io_ctrl        ; restore I/O configuration
            rts

    _scroll_screen  ; scroll only the screen memory
            ldx #DEFAULT_WIDTH-1
    -
            lda #2
            sta f256.io_ctrl        ; map in screen memory
            .for row=1, row<=DEFAULT_HEIGHT, row+=1
                lda  f256.Screen + DEFAULT_WIDTH*row,x
                sta  f256.Screen + DEFAULT_WIDTH*(row-1),x
            .next
            dex
            bpl  -
            lda #0
            sta f256.io_ctrl        ; restore I/O configuration
            rts
            .endif
            ; !notreached!
        }}
    }

    ; ---- the MicroKernel ----
    ; A kernel call takes its arguments from f256.args (the page zero block $f0-$ff), keeps X and Y,
    ; and returns with the carry set when it could not be started.  What it did arrives later as an
    ; event.  Each extsub below gives the carry as its bool: true is "failed".
    ; (Addresses and layout: the kernel's api.asm.)

    extsub $ff0c = Yield()                      ; give the kernel time; never needed
    extsub $ff14 = RunBlock() -> bool @Pc       ; args.run.block_id; returns only when it failed
    extsub $ff18 = RunNamed() -> bool @Pc       ; args.buf, args.buflen: the name; returns only when it failed
    extsub $ff1c = Chdir() -> bool @Pc          ; kernels of 2026 only (see has_chdir): args.directory.open.drive,
                                                ; args.buf and args.buflen name the directory; with buflen 0 the
                                                ; current one is written to args.buf (64 bytes) and buflen is its length

    ; Which machine this is, by the machine ID register ($d6a7 in I/O page 0, read only).
    ; (These have no variables: they are in every program.)
    const ubyte MACHINE_OTHER = 0
    const ubyte MACHINE_JR    = 1           ; F256 Jr.
    const ubyte MACHINE_K     = 2           ; F256K
    const ubyte MACHINE_JR2   = 3           ; F256 Jr.Jr. (the second Jr.)
    const ubyte MACHINE_K2    = 4           ; F256K2

    asmsub machine_id() clobbers(X) -> ubyte @A {
        ; -- the register as it is: the machine and its memory map in bits 0-4, bit 5 set
        ;    for a Jr.Jr., bit 7 for a core that runs the CPU at twice the speed.
        %asm {{
            lda  f256.io_ctrl
            pha
            and  #%11111000         ; I/O page 0, I/O on
            sta  f256.io_ctrl
            ldx  $d6a7
            pla
            sta  f256.io_ctrl
            txa
            rts
        }}
    }

    sub machine() -> ubyte {
        ; -- one of the MACHINE_ numbers above
        when machine_id() & $3f {
            $02, $03 -> return MACHINE_JR
            $22, $23 -> return MACHINE_JR2
            $12, $13 -> return MACHINE_K
            $11, $14 -> return MACHINE_K2
            else -> return MACHINE_OTHER
        }
    }

    sub is_2x() -> bool {
        ; -- true when the core runs the CPU at twice the speed (12 MHz)
        return machine_id() & $80 != 0
    }

    sub has_wifi() -> bool {
        ; -- true on the machines with the WiFi module (WIFI_CTRL, WIFI_DATA): K2 and Jr.Jr.
        return machine() >= MACHINE_JR2
    }

    sub has_ethernet() -> bool {
        ; -- true on the machine with the W6100 ethernet chip: the K2
        return machine() == MACHINE_K2
    }

    asmsub has_chdir() -> bool @A {
        ; -- true when the kernel has the Chdir call, and with it the attributes of directory
        ;    entries (the kernels of 2026).  Older ones have four BRKs there: do not call it then.
        %asm {{
            .if p8_f256_native != 0
            lda  p8_sys_startup.native_install._chdir   ; (the kernel is not at $e000 then)
            .else
            lda  $ff1c
            .endif
            cmp  #$4c
            beq  +
            lda  #0
            rts
+           lda  #1
            rts
        }}
    }

    sub args() {
        &uword ext        = $00f8
        &ubyte extlen     = $00fa
        &uword buf        = $00fb
        &ubyte buflen     = $00fd
        &uword ptr        = $00fe

        sub events() {
            &uword dest    = $00f0
            &ubyte pending = $00f2
        }
        sub run() {
            &ubyte block_id = $00f3
        }
        sub fs() {
            sub mkfs() {
                &ubyte drive     = $00f3
                &ubyte cookie    = $00f4
                &uword label     = $00fb
                &ubyte label_len = $00fd
            }
        }
        sub file() {
            sub open() {
                const ubyte READ  = 0
                const ubyte WRITE = 1
                const ubyte END   = 2       ; append: the kernel does not do it yet
                &ubyte drive     = $00f3    ; 0 = SD card, 1 = IEC #8, 2 = IEC #9
                &ubyte cookie    = $00f4
                &ubyte mode      = $00f5
                &uword fname     = $00fb
                &ubyte fname_len = $00fd
            }
            sub read() {
                &ubyte stream = $00f3
                &ubyte buflen = $00f4
            }
            sub write() {
                &ubyte stream = $00f3
                &uword buf    = $00fb
                &ubyte buflen = $00fd
            }
            sub seek() {
                &ubyte stream   = $00f3
                &long  position = $00f4
            }
            sub close() {
                &ubyte stream = $00f3
            }
            sub rename() {
                &ubyte drive   = $00f3
                &ubyte cookie  = $00f4
                &uword old     = $00fb
                &ubyte old_len = $00fd
                &uword new     = $00f8      ; a name, not a path
                &ubyte new_len = $00fa
            }
            sub delete() {
                &ubyte drive     = $00f3
                &ubyte cookie    = $00f4
                &uword fname     = $00fb
                &ubyte fname_len = $00fd
            }
        }
        sub directory() {
            sub open() {
                &ubyte drive    = $00f3
                &ubyte cookie   = $00f4
                &uword path     = $00fb
                &ubyte path_len = $00fd
            }
            sub read() {
                &ubyte stream = $00f3
                &ubyte buflen = $00f4
            }
            sub close() {
                &ubyte stream = $00f3
            }
            sub mkdir() {
                &ubyte drive    = $00f3
                &ubyte cookie   = $00f4
                &uword path     = $00fb
                &ubyte path_len = $00fd
            }
            sub rmdir() {
                &ubyte drive    = $00f3
                &ubyte cookie   = $00f4
                &uword path     = $00fb
                &ubyte path_len = $00fd
            }
        }
        sub display() {
            &ubyte x      = $00f3
            &ubyte y      = $00f4
            &uword text   = $00fb
            &uword color  = $00f8
            &ubyte buflen = $00fd
        }
        sub net() {
            &uword socket    = $00fb    ; the socket: 32 bytes for UDP, 256 for TCP, the program's
            &uword src_port  = $00f3    ; Init, Open: the ports as numbers, the address as its four bytes
            &uword dest_port = $00f5
            &ubyte[4] dest_ip = $00f7
            &ubyte accepted  = $00f3    ; Send, Recv (TCP): bytes taken or given
            &uword buf       = $00f8    ; Send, Recv: the data
            &ubyte buflen    = $00fa    ;   and its length; after a UDP Recv, the bytes given
        }
        sub timer() {
            const ubyte QUERY = 128
            const ubyte FRAMES = 0
            const ubyte SECONDS = 1
            &ubyte units = $00f3
            &ubyte absolute = $00f4
            &ubyte cookie = $00f5
        }
    }

    ; the event that NextEvent copied, and the kinds there are
    sub event() {
        &uword dest             = $00f0
        &ubyte pending          = $00f2   ; 0 = none; counts down from 0, so negative = some
        &ubyte[8] packet        = $00e8   ; 8-byte buffer in ZP for kernel events.

        &ubyte type             = &packet   ; event type (definitions below)
        &ubyte buf              = &packet+1 ; page id or zero
        &ubyte ext              = &packet+2 ; page id or zero

        extsub $ff00 = NextEvent()  ; Copy next event to application buffer; carry set = there was none.
        extsub $ff04 = ReadData()   ; Copy primary bulk event data to args.buf (args.buflen bytes, 0 = 256).
        extsub $ff08 = ReadExt()    ; Copy secondary bulk event data, likewise.

        sub init() {
            f256.event.dest = &f256.event.packet
        }

        const ubyte JOYSTICK        = $04 ; game controller changes
        const ubyte DEVICE          = $06 ; device added or removed
        sub joystick() {
            &ubyte joy0             = &packet+3
            &ubyte joy1             = &packet+4
        }
        sub key() {
            const ubyte PRESSED     = $08
            const ubyte RELEASED    = $0a
            &ubyte keyboard         = &packet+3 ; keyboard id
            &ubyte raw              = &packet+4 ; raw key id/code
            &ubyte ascii            = &packet+5 ; ASCII value
            &ubyte flags            = &packet+6 ; flag (META)
            const ubyte META        = $80       ; meta key no ASCII value
        }
        sub mouse() {
            const ubyte DELTA       = $0c
            const ubyte CLICKS      = $0e
            &ubyte x                = &packet+3 ; DELTA: movement since the last one (signed)
            &ubyte y                = &packet+4
            &ubyte z                = &packet+5
            &ubyte buttons          = &packet+6 ; bit 0 inner, 1 middle, 2 outer
            &ubyte inner            = &packet+3 ; CLICKS: counts
            &ubyte middle           = &packet+4
            &ubyte outer            = &packet+5
        }
        sub block() {
            const ubyte NAME        = $10
            const ubyte SIZE        = $12
            const ubyte DATA        = $14 ; read request succeeded
            const ubyte WROTE       = $16 ; write request completed
            const ubyte FORMATTED   = $18 ; low-level format completed
            const ubyte ERROR       = $1a
        }
        sub fs() {
            const ubyte SIZE        = $1c
            const ubyte CREATED     = $1e
            const ubyte CHECKED     = $20
            const ubyte DATA        = $22 ; read request succeeded
            const ubyte WROTE       = $24 ; write request completed
            const ubyte ERROR       = $26
        }
        sub file() {
            const ubyte NOT_FOUND   = $28 ; file was not found
            const ubyte OPENED      = $2a ; file successfully opened
            const ubyte DATA        = $2c ; read request succeeded
            const ubyte WROTE       = $2e ; write request completed
            const ubyte EOF         = $30 ; all file data has been read
            const ubyte CLOSED      = $32 ; close request completed
            const ubyte RENAMED     = $34 ; renamed request completed
            const ubyte DELETED     = $36 ; delete request completed
            const ubyte ERROR       = $38 ; error occurred; the kernel has closed the stream
            const ubyte SEEK        = $3a ; seek request completed
            &ubyte stream           = &packet+3
            &ubyte cookie           = &packet+4
            &ubyte requested        = &packet+5 ; DATA, WROTE: bytes asked for
            &ubyte read             = &packet+6 ; DATA: bytes there are (fetch them with ReadData)
            &ubyte wrote            = &packet+6 ; WROTE: bytes written
        }
        sub directory() {
            const ubyte OPENED      = $3c ; directory open succeeded
            const ubyte VOLUME      = $3e ; volume record found
            const ubyte FILE        = $40 ; file record found
            const ubyte FREE        = $42 ; file-system free-space record found
            const ubyte EOF         = $44 ; all data read
            const ubyte CLOSED      = $46 ; directory file closed
            const ubyte ERROR       = $48 ; error occurred, close if opened
            const ubyte CREATED     = $4a ; directory created
            const ubyte DELETED     = $4c ; directory deleted
            &ubyte stream           = &packet+3
            &ubyte cookie           = &packet+4
            &ubyte length           = &packet+5 ; VOLUME, FILE: length of the name (ReadData)
            &ubyte flags            = &packet+6 ; FILE on the SD card, kernels of 2026: the FAT attributes
            const ubyte ATTR_READONLY  = $01
            const ubyte ATTR_HIDDEN    = $02
            const ubyte ATTR_SYSTEM    = $04
            const ubyte ATTR_DIRECTORY = $10
            const ubyte ATTR_ARCHIVE   = $20
            const ubyte EXACT_SIZE     = $80    ; kernels from October 2026: bytes 6-9 of the entry's
                                                ; extra data (ReadExt) are its size in bytes
        }
        sub net() {
            const ubyte TCP         = $4e
            const ubyte UDP         = $50
            &ubyte length           = &packet+3 ; TCP: raw packet length
        }
        sub timer() {
            const ubyte EXPIRED     = $52
            &ubyte value            = &packet+3
            &ubyte cookie           = &packet+4
        }
        sub clock() {
            const ubyte TICK        = $54
        }
        sub irq() {
            const ubyte IRQ         = $56
            &ubyte group            = &packet+3
            &ubyte bitval           = &packet+4
        }
    }

    sub file() {
        extsub $ff5c = Open() -> bool @Pc, ubyte @A     ; A = the stream
        extsub $ff60 = Read() -> bool @Pc
        extsub $ff64 = Write() -> bool @Pc
        extsub $ff68 = Close() -> bool @Pc
        extsub $ff6c = Rename() -> bool @Pc
        extsub $ff70 = Delete() -> bool @Pc
        extsub $ff74 = Seek() -> bool @Pc
    }

    sub directory() {
        extsub $ff78 = Open() -> bool @Pc, ubyte @A     ; A = the stream
        extsub $ff7c = Read() -> bool @Pc
        extsub $ff80 = Close() -> bool @Pc
        extsub $ff84 = MkDir() -> bool @Pc
        extsub $ff88 = RmDir() -> bool @Pc
    }

    sub net() {
        extsub $ff90 = GetIP()
        extsub $ff94 = SetIP()
        extsub $ff98 = GetDNS()
        extsub $ff9c = SetDNS()
        extsub $ffa0 = SendICMP()
        extsub $ffa4 = Match() -> bool @Pc              ; true = the event is not for args.net.socket
        sub udp() {
            extsub $ffa8 = Init()
            extsub $ffac = Send() -> bool @Pc
            extsub $ffb0 = Recv() -> bool @Pc
        }
        sub tcp() {
            extsub $ffb4 = Open()
            extsub $ffb8 = Accept() -> bool @Pc
            extsub $ffbc = Reject() -> bool @Pc
            extsub $ffc0 = Send() -> bool @Pc
            extsub $ffc4 = Recv() -> bool @Pc, ubyte @A  ; A = the socket's state
            extsub $ffc8 = Close() -> bool @Pc
        }
    }

    sub Clock() {
        extsub $ffdc = GetTime()        ; args.buf, args.buflen: 8 bytes of BCD, century first
        extsub $ffe0 = SetTime()
        extsub $fff0 = SetTimer() -> bool @Pc, ubyte @A     ; A = the counter now
    }

    ; ---- events, filed ----
    ; poll() takes one event from the kernel and puts it where it belongs: keys in a buffer,
    ; the joysticks and the mouse in variables, the answer to a file request with the request.
    ; Everything that waits (txt.waitkey, diskio, sys.wait) waits by calling poll(), so nothing
    ; is lost while it does.  A program that wants the events themselves sets on_event to a
    ; subroutine: it is called for every event, after the filing, with the event in f256.event.
    ; (It must not start a file request or wait for a key itself.)

    uword @nozp on_event = 0
    ; A network library sets this: called for a TCP or UDP event, before on_event, while
    ; the packet is the current event (which is when the kernel's Match and Recv work).
    uword @nozp on_net = 0

    ubyte[16] keybuf
    ubyte[16] keyraw                  ; (each key's raw code and the modifiers when it was pressed)
    ubyte[16] keymod
    ubyte @nozp key_head = 0
    ubyte @nozp key_tail = 0

    ; The modifier keys that are down now, as poll() follows them: a bit for each key
    ; (left and right Shift, Ctrl, Alt and the Foenix key, bits 0 to 7).
    ubyte @nozp mod_keys = 0
    const ubyte MOD_SHIFT  = %00000011
    const ubyte MOD_CTRL   = %00001100
    const ubyte MOD_ALT    = %00110000
    const ubyte MOD_FOENIX = %11000000
    ; Of the key that key_get() gave last: the kernel's raw code for it (the key, whatever
    ; Shift made of it) and the modifiers as they were when it was pressed.
    ubyte @nozp key_raw = 0
    ubyte @nozp key_mods = 0

    ; A key that stays down comes again: after key_repeat_delay frames (1/60 s), then every
    ; key_repeat_rate frames, as long as the program calls poll() (waiting for a key does).
    ; The kernel reports a key once, and SuperBASIC repeats it the same way and with these
    ; times.  Keys with a character or a code of their own repeat, the function keys and
    ; the modifiers do not, and only the machine's own keyboard (another one repeats by
    ; itself).  key_repeat = false turns it off (a game that reads keys).
    bool @nozp key_repeat = true
    ubyte @nozp key_repeat_delay = 30
    ubyte @nozp key_repeat_rate = 3
    ubyte @nozp repeat_key = 0        ; the key that is down (its character), 0: none
    ubyte @nozp repeat_raw = 0
    uword @nozp repeat_due = 0        ; f256.jiffies when it comes next

    ubyte @nozp joy0 = 0              ; bits set while pressed
    ubyte @nozp joy1 = 0
    word @nozp mouse_dx = 0           ; movement since the program last set these to 0
    word @nozp mouse_dy = 0
    word @nozp mouse_dz = 0
    ubyte @nozp mouse_buttons = 0

    uword @nozp jiffies = 0           ; frames (1/60 s) counted by clock_update(), low 16 bits
    ubyte @nozp jiffies_hi = 0
    ubyte @shared @nozp time_lo = 0
    ubyte @shared @nozp frames_last = 0

    ; a request to the kernel that an event answers
    ubyte @nozp req_cookie = 0        ; events with this cookie are the answer
    ubyte @nozp req_type = 255        ; 0 while the answer is awaited, then its event type
    ubyte @nozp req_stream
    ubyte @nozp req_count             ; bytes read or written, or the length of a name
    uword @nozp req_buf               ; where data or a name goes (0: nowhere)
    uword @nozp req_ext               ; where the extra data of a directory entry goes (0: nowhere)
    ubyte @nozp req_extlen
    ubyte @nozp req_flags             ; the flags of a directory entry

    asmsub next_event() -> bool @A {
        ; -- true when there was an event; it is in f256.event then
        %asm {{
            lda  f256.event.pending
            beq  +
            jsr  f256.event.NextEvent
            lda  #0
            bcs  +
            lda  #1
+           rts
        }}
    }

    asmsub clock_update() clobbers(A) {
        ; -- count the frames that went by since the last call (the kernel has an 8 bit counter)
        %asm {{
            lda  #128               ; QUERY | FRAMES
            sta  f256.args.timer.units
            jsr  f256.Clock.SetTimer
            pha
            sec
            sbc  frames_last
            clc
            adc  jiffies
            sta  jiffies
            sta  time_lo
            bcc  +
            inc  jiffies+1
            bne  +
            inc  jiffies_hi
+           pla
            sta  frames_last
            rts
        }}
    }

    asmsub call_handler() {
        %asm {{
            jmp  (on_event)
        }}
    }

    asmsub call_net() {
        %asm {{
            jmp  (on_net)
        }}
    }

    sub poll() -> bool {
        ; -- file one f256.event.  False when there was none.
        clock_update()
        if repeat_key != 0 and ((jiffies - repeat_due) as word) >= 0 {
            ; (the key that is down, once more: one for each call at most)
            if key_repeat
                key_put(repeat_key, repeat_raw)
            repeat_due = jiffies + key_repeat_rate
        }
        if not next_event()
            return false
        when f256.event.type {
            f256.event.key.PRESSED -> {
                ; (the kernel sets META on the function keys too, which have an ASCII code)
                if f256.event.key.flags & f256.event.key.META != 0 and f256.event.key.raw < 8
                    mod_keys |= 1 << f256.event.key.raw
                else if f256.event.key.ascii != 0 {
                    key_put(f256.event.key.ascii, f256.event.key.raw)
                    repeat_key = 0
                    if f256.event.key.flags & f256.event.key.META == 0 and f256.event.key.keyboard == 0 {
                        repeat_key = f256.event.key.ascii
                        repeat_raw = f256.event.key.raw
                        repeat_due = jiffies + key_repeat_delay
                    }
                }
            }
            f256.event.key.RELEASED -> {
                if f256.event.key.flags & f256.event.key.META != 0 and f256.event.key.raw < 8
                    mod_keys &= ~(1 << f256.event.key.raw)
                else if f256.event.key.raw == repeat_raw
                    repeat_key = 0
            }
            f256.event.JOYSTICK -> {
                joy0 = f256.event.joystick.joy0
                joy1 = f256.event.joystick.joy1
            }
            f256.event.mouse.DELTA -> {
                mouse_dx += f256.event.mouse.x as byte
                mouse_dy += f256.event.mouse.y as byte
                mouse_dz += f256.event.mouse.z as byte
                mouse_buttons = f256.event.mouse.buttons
            }
            f256.event.net.TCP, f256.event.net.UDP -> {
                if on_net != 0
                    call_net()
            }
            else -> {
                if req_type == 0 and f256.event.type >= f256.event.file.NOT_FOUND and f256.event.type <= f256.event.directory.DELETED
                        and f256.event.file.cookie == req_cookie
                    answer()
            }
        }
        if on_event != 0
            call_handler()
        return true
    }

    sub poll_all() {
        while poll() {
        }
    }

    sub key_put(ubyte c, ubyte raw) {
        ubyte nxt = (key_head + 1) & 15
        if nxt != key_tail {
            keybuf[key_head] = c
            keyraw[key_head] = raw
            keymod[key_head] = mod_keys
            key_head = nxt
        }
    }

    sub key_get() -> ubyte {
        ; -- the next key pressed, or 0.  Letters, digits and signs as ASCII; Enter 13, Backspace 8,
        ;    Tab 9, Escape 27, Delete 4, Home 1, End 5, cursor up 16, down 14, left 2, right 6;
        ;    function keys from $81.
        poll_all()
        if key_head == key_tail
            return 0
        ubyte c = keybuf[key_tail]
        key_raw = keyraw[key_tail]
        key_mods = keymod[key_tail]
        key_tail = (key_tail + 1) & 15
        return c
    }

    sub key_wait() -> ubyte {
        repeat {
            ubyte c = key_get()
            if c != 0
                return c
        }
    }

    sub request(uword buf) -> ubyte {
        ; -- before a kernel call that an event answers: a new cookie, which it returns
        req_cookie++
        req_buf = buf
        req_ext = 0
        req_type = 0
        return req_cookie
    }

    sub again(ubyte cookie, uword buf) {
        ; -- before another call on a stream that was opened with this cookie
        req_cookie = cookie
        req_buf = buf
        req_ext = 0
        req_type = 0
    }

    sub wait_answer() -> ubyte {
        ; -- the event type that answered the request
        while req_type == 0 {
            void poll()
        }
        return req_type
    }

    sub read_data(uword buf, ubyte n) {
        if buf != 0 and n != 0 {
            f256.args.buf = buf
            f256.args.buflen = n
            f256.event.ReadData()
        }
    }

    sub answer() {
        req_stream = f256.event.file.stream
        when f256.event.type {
            f256.event.file.DATA -> {
                req_count = f256.event.file.read
                read_data(req_buf, req_count)
            }
            f256.event.file.WROTE -> req_count = f256.event.file.wrote
            f256.event.directory.VOLUME, f256.event.directory.FILE -> {
                req_count = f256.event.directory.length
                req_flags = f256.event.directory.flags
                read_data(req_buf, req_count)
                if req_buf != 0
                    req_buf[req_count] = 0
                if req_ext != 0 and req_extlen != 0 {
                    f256.args.buf = req_ext
                    f256.args.buflen = req_extlen
                    f256.event.ReadExt()
                }
            }
            f256.event.directory.FREE -> {
                if req_ext != 0 and req_extlen != 0 {
                    f256.args.buf = req_ext
                    f256.args.buflen = req_extlen
                    f256.event.ReadExt()
                }
            }
        }
        req_type = f256.event.type
    }

    ; kernel display calls
    sub display() {
        &ubyte x          = $00f3
        &ubyte y          = $00f4
        &uword color      = &f256.args.ext
        &uword text       = &f256.args.buf
        &ubyte buflen     = &f256.args.buflen
        const uword GetSize_    = $ffd0     ; Get screen dimensions
        const uword DrawRow_    = $ffd4     ; Draw text/color buffers left-to-right
        const uword DrawColumn_ = $ffd8     ; Draw text/color buffers top-to-bottom
        extsub $ffcc = Reset()                  ; the display's size and colours as at the start; not the font
        extsub $ffd0 = GetSize()                ; the text screen's size in x and y
        extsub $ffd4 = DrawRow() -> bool @Pc    ; text and color (buflen characters) at x, y
    }

    ; match Commander X16 modes
    ; 0 = 80x60
    ; 1 = 80x30
    ; 2 = 40x60
    ; 3 = 40x30
    ; Others are invalid
    sub set_screen_mode(ubyte mode) {
        ; double_y and double_x not set for 80x60
        ; only double_y set for 80x30
        ; only double_x for 40x60
        ; double_y and double_x both set for 40x30
        ubyte[4] double_bits = [0, 4, 2, 6]
        ubyte save_bank = 0
        ubyte temp = 0

        ; save bank and set base I/O mode
        save_bank = f256.MMU_IO_CTRL
        f256.MMU_IO_CTRL = $00

        ; set video bits
        f256.VKY_MSTR_CTRL_0 = $01

        ; limit to modes 0-3
        screen_mode = mode & %00000011
        when screen_mode {
            0 -> {
                screen_height = 60
                screen_width = 80
            }
            1 -> {
                screen_width = 80
                screen_height = 30
            }
            2 -> {
                screen_width = 40
                screen_height = 60
            }
            3 -> {
                screen_width = 40
                screen_height = 30
            }
        }
        temp = f256.VKY_MSTR_CTRL_1 & %11111001
        temp |= double_bits[screen_mode]
        f256.VKY_MSTR_CTRL_1 = temp

        ; restore I/O mode
        f256.MMU_IO_CTRL = save_bank
    }

    sub get_screen_mode() -> ubyte, ubyte, ubyte {
        return screen_mode, screen_width, screen_height
    }


    ; registers
    &ubyte  MMU_MEM_CTRL        = $0000     ; MMU Memory Control Register
    &ubyte  MMU_IO_CTRL         = $0001     ; MMU I/O Control Register
    &ubyte  VKY_MSTR_CTRL_0     = $d000     ; Vicky Master Control Register 0
    &ubyte  VKY_MSTR_CTRL_1     = $d001     ; Vicky Master Control Register 1
    &uword  RNG_DATA            = $d6a4     ; random number (read), seed (write)
    &ubyte  RNG_CTRL            = $d6a6     ; bit 0: the generator runs; bit 1: take the seed

    ; The F256K2's WizFi360 (a WiFi module that takes AT commands), as a program for it uses
    ; it; the kernel does not know it.  Not tried here.
    &ubyte  WIFI_CTRL           = $dd80     ; status
    &ubyte  WIFI_DATA           = $dd81     ; a byte received (read), a byte to send (write)
    const ubyte WIFI_RX_EMPTY   = 2         ; in WIFI_CTRL: nothing was received
    const ubyte WIFI_TX_EMPTY   = 4         ; in WIFI_CTRL: a byte may be written
    &ubyte  VKY_BM0_CTRL        = $d100     ; Bitmap #0 Control Register
    &ubyte  VKY_BM0_ADDR_L      = $d101     ; Bitmap #0 Address bits 7..0
    &ubyte  VKY_BM0_ADDR_M      = $d102     ; Bitmap #0 Address bits 15..8
    &ubyte  VKY_BM0_ADDR_H      = $d103     ; Bitmap #0 Address bits 17..16

    ;
    &uword  NMI_VEC   = $FFFA  ; 6502 nmi vector
    &uword  RESET_VEC = $FFFC  ; 6502 reset vector
    &uword  IRQ_VEC   = $FFFE  ; 6502 interrupt vector

    ;%asminclude "api.asm"
}

%import shared_sys_functions
%import shared_endian_helpers

sys {
    ; ------- lowlevel system routines --------

    const ubyte target = 25         ;  compilation target specifier.  255=virtual, 128=C128, 64=C64, 32=PET, 25=Foenix F256, 16=CommanderX16, 8=atari800XL, 7=Neo6502

    const ubyte SIZEOF_BOOL  = sizeof(bool)
    const ubyte SIZEOF_BYTE  = sizeof(byte)
    const ubyte SIZEOF_UBYTE = sizeof(ubyte)
    const ubyte SIZEOF_WORD  = sizeof(word)
    const ubyte SIZEOF_UWORD = sizeof(uword)
    const ubyte SIZEOF_LONG  = sizeof(long)
    const ubyte SIZEOF_POINTER = sizeof(&sys.wait)
    const ubyte SIZEOF_FLOAT = 0    ; undefined, no floats supported
    const byte  MIN_BYTE     = -128
    const byte  MAX_BYTE     = 127
    const ubyte MIN_UBYTE    = 0
    const ubyte MAX_UBYTE    = 255
    const word  MIN_WORD     = -32768
    const word  MAX_WORD     = 32767
    const uword MIN_UWORD    = 0
    const uword MAX_UWORD    = 65535
    ; MIN_FLOAT and MAX_FLOAT are defined in the floats module if importec


    asmsub  reset_system()  {
        ; Soft-reset the system back to initial power-on status
        %asm {{
            sei
            jmp  (f256.RESET_VEC)
        }}
    }

    uword entropy_state
    ubyte[8] entropy_time

    sub entropy() -> uword {
        ; -- 16 bits to seed a random generator with (math.rndseed).  Every call gives
        ;    another number.  From: the machine's random number register, the clock's time
        ;    of day down to 1/100 s, and the frames counted so far.
        ;    (Not in upstream's library: p8p8's own.)
        f256.args.buf = &entropy_time
        f256.args.buflen = 8
        f256.Clock.GetTime()
        f256.clock_update()
        ubyte io = f256.io_ctrl
        f256.io_ctrl = 0
        f256.RNG_CTRL |= 1
        entropy_state ^= f256.RNG_DATA
        f256.io_ctrl = io
        entropy_state += $9e37 + mkword(entropy_time[6], entropy_time[7]) + f256.jiffies
        entropy_state ^= entropy_state << 7
        entropy_state ^= entropy_state >> 9
        entropy_state ^= entropy_state << 8
        return entropy_state
    }

    sub wait(uword jiffies) {
        ; --- wait the given number of jiffies (1/60th seconds; the display's frames).
        ;     Events stay with the kernel meanwhile (it has room for some dozens).
        f256.clock_update()
        uword @shared start = f256.jiffies
        while f256.jiffies - start < jiffies
            f256.clock_update()
    }

    asmsub waitvsync() clobbers(A) {
        ; --- wait till the next frame has begun (the kernel's frame counter moves on)
        %asm {{
            jsr  f256.clock_update
            lda  f256.frames_last
            pha
-           jsr  f256.clock_update
            pla
            pha
            cmp  f256.frames_last
            beq  -
            pla
            rts
        }}
    }

    asmsub internal_stringcopy(uword source @R0, uword target @AY) clobbers (A,Y) {
        ; Called when the compiler wants to assign a string value to another string.
        %asm {{
		sta  P8ZP_SCRATCH_W1
		sty  P8ZP_SCRATCH_W1+1
		lda  cx16.r0
		ldy  cx16.r0+1
		jmp  prog8_lib.strcpy
        }}
    }

    sub disable_caseswitch() {
        ; no-op
    }

    sub enable_caseswitch() {
        ; no-op
    }

    asmsub exit(ubyte returnvalue @A) {
        ; -- immediately exit the program with a return code in the A register
        %asm {{
            sta  p8_sys_startup.cleanup_at_exit._exitcode
            ldx  prog8_lib.orig_stackpointer
            txs
            jmp  p8_sys_startup.cleanup_at_exit
        }}
    }

    asmsub exit2(ubyte resulta @A, ubyte resultx @X, ubyte resulty @Y) {
        ; -- immediately exit the program with result values in the A, X and Y registers.
        %asm {{
            sta  p8_sys_startup.cleanup_at_exit._exitcode
            stx  p8_sys_startup.cleanup_at_exit._exitcodeX
            sty  p8_sys_startup.cleanup_at_exit._exitcodeY
            ldx  prog8_lib.orig_stackpointer
            txs
            jmp  p8_sys_startup.cleanup_at_exit
        }}
    }

    asmsub exit3(ubyte resulta @A, ubyte resultx @X, ubyte resulty @Y, bool carry @Pc) {
        ; -- immediately exit the program with result values in the A, X and Y registers, and the Carry flag in the status register.
        %asm {{
            sta  p8_sys_startup.cleanup_at_exit._exitcode
            lda  #0
            rol  a
            sta  p8_sys_startup.cleanup_at_exit._exitcarry
            stx  p8_sys_startup.cleanup_at_exit._exitcodeX
            sty  p8_sys_startup.cleanup_at_exit._exitcodeY
            ldx  prog8_lib.orig_stackpointer
            txs
            jmp  p8_sys_startup.cleanup_at_exit
        }}
    }

    inline asmsub push_returnaddress(uword address @XY) {
        %asm {{
            ; push like JSR would:  address-1,  MSB first then LSB
            cpx  #0
            bne  +
            dey
+           dex
            tya
            pha
            txa
            pha
        }}
    }

}

cx16 {
; the sixteen virtual 16-bit registers in both normal unsigned mode and signed mode (s)
    &uword r0  = $0010
    &uword r1  = $0012
    &uword r2  = $0014
    &uword r3  = $0016
    &uword r4  = $0018
    &uword r5  = $001a
    &uword r6  = $001c
    &uword r7  = $001e
    &uword r8  = $0020
    &uword r9  = $0022
    &uword r10 = $0024
    &uword r11 = $0026
    &uword r12 = $0028
    &uword r13 = $002a
    &uword r14 = $002c
    &uword r15 = $002e

    ; signed word versions
    &word r0s  = $0010
    &word r1s  = $0012
    &word r2s  = $0014
    &word r3s  = $0016
    &word r4s  = $0018
    &word r5s  = $001a
    &word r6s  = $001c
    &word r7s  = $001e
    &word r8s  = $0020
    &word r9s  = $0022
    &word r10s = $0024
    &word r11s = $0026
    &word r12s = $0028
    &word r13s = $002a
    &word r14s = $002c
    &word r15s = $002e

    ; signed long versions
    &long r0r1sl = $0010
    &long r2r3sl = $0014
    &long r4r5sl = $0018
    &long r6r7sl = $001c
    &long r8r9sl = $0020
    &long r10r11sl = $0024
    &long r12r13sl = $0028
    &long r14r15sl = $002c

    ; ubyte versions (low and high bytes)
    &ubyte r0L  = $0010
    &ubyte r1L  = $0012
    &ubyte r2L  = $0014
    &ubyte r3L  = $0016
    &ubyte r4L  = $0018
    &ubyte r5L  = $001a
    &ubyte r6L  = $001c
    &ubyte r7L  = $001e
    &ubyte r8L  = $0020
    &ubyte r9L  = $0022
    &ubyte r10L = $0024
    &ubyte r11L = $0026
    &ubyte r12L = $0028
    &ubyte r13L = $002a
    &ubyte r14L = $002c
    &ubyte r15L = $002e

    &ubyte r0H  = $0011
    &ubyte r1H  = $0013
    &ubyte r2H  = $0015
    &ubyte r3H  = $0017
    &ubyte r4H  = $0019
    &ubyte r5H  = $001b
    &ubyte r6H  = $001d
    &ubyte r7H  = $001f
    &ubyte r8H  = $0021
    &ubyte r9H  = $0023
    &ubyte r10H = $0025
    &ubyte r11H = $0027
    &ubyte r12H = $0029
    &ubyte r13H = $002b
    &ubyte r14H = $002d
    &ubyte r15H = $002f

    ; signed byte versions (low and high bytes)
    &byte r0sL  = $0010
    &byte r1sL  = $0012
    &byte r2sL  = $0014
    &byte r3sL  = $0016
    &byte r4sL  = $0018
    &byte r5sL  = $001a
    &byte r6sL  = $001c
    &byte r7sL  = $001e
    &byte r8sL  = $0020
    &byte r9sL  = $0022
    &byte r10sL = $0024
    &byte r11sL = $0026
    &byte r12sL = $0028
    &byte r13sL = $002a
    &byte r14sL = $002c
    &byte r15sL = $002e

    &byte r0sH  = $0011
    &byte r1sH  = $0013
    &byte r2sH  = $0015
    &byte r3sH  = $0017
    &byte r4sH  = $0019
    &byte r5sH  = $001b
    &byte r6sH  = $001d
    &byte r7sH  = $001f
    &byte r8sH  = $0021
    &byte r9sH  = $0023
    &byte r10sH = $0025
    &byte r11sH = $0027
    &byte r12sH = $0029
    &byte r13sH = $002b
    &byte r14sH = $002d
    &byte r15sH = $002f

    ; boolean versions
    &bool r0bL  = $0010
    &bool r1bL  = $0012
    &bool r2bL  = $0014
    &bool r3bL  = $0016
    &bool r4bL  = $0018
    &bool r5bL  = $001a
    &bool r6bL  = $001c
    &bool r7bL  = $001e
    &bool r8bL  = $0020
    &bool r9bL  = $0022
    &bool r10bL = $0024
    &bool r11bL = $0026
    &bool r12bL = $0028
    &bool r13bL = $002a
    &bool r14bL = $002c
    &bool r15bL = $002e

    &bool r0bH  = $0011
    &bool r1bH  = $0013
    &bool r2bH  = $0015
    &bool r3bH  = $0017
    &bool r4bH  = $0019
    &bool r5bH  = $001b
    &bool r6bH  = $001d
    &bool r7bH  = $001f
    &bool r8bH  = $0021
    &bool r9bH  = $0023
    &bool r10bH = $0025
    &bool r11bH = $0027
    &bool r12bH = $0029
    &bool r13bH = $002b
    &bool r14bH = $002d
    &bool r15bH = $002f


    asmsub save_virtual_registers() clobbers(A,Y) {
        %asm {{
            ldy  #31
    -       lda  cx16.r0,y
            sta  _cx16_vreg_storage,y
            dey
            bpl  -
            rts

            .section BSS
    _cx16_vreg_storage
            .word ?,?,?,?,?,?,?,?
            .word ?,?,?,?,?,?,?,?
            .send BSS
            ; !notreached!
        }}
    }

    asmsub restore_virtual_registers() clobbers(A,Y) {
        %asm {{
            ldy  #31
    -       lda  save_virtual_registers._cx16_vreg_storage,y
            sta  cx16.r0,y
            dey
            bpl  -
            rts
        }}
    }

    sub cpu_is_65816() -> bool {
        ; Returns true when you have a 65816 cpu, false when it's a 6502.
        return false
    }

}

p8_sys_startup {
    ; program startup and shutdown machinery. Needs to reside in normal system ram.

    asmsub  init_system()  {
        ; Initializes the machine to a sane starting state.
        ; Called automatically by the loader program logic.
        %asm {{
            sei
            cld
            clc
            clv
            ; TODO what about IRQ handler?
            cli
            rts
        }}
    }

    asmsub  init_system_phase2()  {
        %asm {{
            ; the MMU's table of blocks that is in use is open, so that $08-$0f are its
            ; slots (the kernel starts a program so; overlays and xmem count on it)
            lda  f256.mem_ctrl
            and  #3
            sta  P8ZP_SCRATCH_B1
            asl  a
            asl  a
            asl  a
            asl  a
            ora  P8ZP_SCRATCH_B1
            ora  #$80 | p8_f256_flat    ; (f256flat: and the RAM by its 24-bit addresses)
            sta  f256.mem_ctrl
            ; initialize kernel event interface
            lda  #<f256.event.packet
            sta  f256.event.dest+0
            stz  f256.event.dest+1
            ; The text colours are whatever was loaded last (SuperBASIC's, or none at all
            ; after a reset): they become the C64's sixteen, in its order (0 black, 1 white,
            ; 2 red, ... 14 light blue, 15 light grey), foreground and background.
            lda  f256.io_ctrl
            pha
            and  #%11111000         ; I/O page 0
            sta  f256.io_ctrl
            ldx  #63
-           lda  _colours,x
            sta  $d800,x            ; foreground
            sta  $d840,x            ; background
            dex
            bpl  -
            ; 80 columns and 60 lines, as the variables say: VICKY keeps what the last
            ; program chose over a reset that is not the button's, and nobody else sets it
            lda  $d001
            and  #%11111001         ; neither doubling bit
            sta  $d001
            pla
            sta  f256.io_ctrl
            ; the loader's text is still on the screen, and nothing says where its cursor was
            ; (the variables do not have their values yet: the colour is given here too)
            lda  #$e6
            sta  f256.screen_color
            .if p8_f256_native != 0
            jsr  p8_sys_startup.native_install
            .endif
            jmp  f256.clear_text
_colours    ; blue, green, red, unused
            .byte  $00,$00,$00,0,  $ff,$ff,$ff,0,  $38,$33,$81,0,  $c8,$ce,$75,0
            .byte  $97,$3c,$8e,0,  $4d,$ac,$56,0,  $9b,$2c,$2e,0,  $71,$f1,$ed,0
            .byte  $29,$50,$8e,0,  $00,$38,$55,0,  $71,$6c,$c4,0,  $4a,$4a,$4a,0
            .byte  $7b,$7b,$7b,0,  $9f,$ff,$a9,0,  $eb,$6d,$70,0,  $b2,$b2,$b2,0
            ; !notreached!
        }}
    }

    asmsub  native_install() {
        ; -- for a program that runs in the 65816's native mode (the target f256flat; the
        ;    symbol p8_f256_native is 0 anywhere else and there is no code here then).
        ;
        ;    The kernel is 65C02 code: its handler for an interrupt in native mode is an rti,
        ;    which acknowledges nothing and so never ends.  A program in native mode
        ;    therefore runs without the kernel at $e000: with flat memory on, a slot of the
        ;    MMU's table that has RAM in it is the RAM at that address, and block 7's last
        ;    256 bytes, which the kernel's FAT32 code does not use, are at $ff00.  The
        ;    65816's vectors are there, and they lead here:
        ;    - an interrupt puts the kernel back, enters the kernel's own handler in a
        ;      way that returns here, and takes the kernel away again;
        ;    - where the kernel's calls are ($ff00-$ffe3, $fff0, four bytes each) there is
        ;      a jsr to _call each, which puts the kernel back, makes the call in
        ;      emulation mode (the kernel lets interrupts in while it waits) and comes
        ;      back as it was.  So the library's code calls the kernel as it always did.
        ;    A reset finds the kernel through the vector here too.
        ;    Not there in native mode: NMI (the kernel's monitor) and BRK, which are ignored.
        %asm {{
            .if p8_f256_native != 0
            .cpu "65816"
            php
            sei
            lda  $ff1c
            sta  _chdir             ; (f256.has_chdir() looks at the kernel's table)
            lda  $0f
            sta  _kernel            ; what the MMU has at $e000: the kernel's block
            lda  #7
            sta  $0f                ; RAM from here on
            ldx  #0
-           lda  #$20               ; jsr _call / rts
            sta  $ff00,x
            lda  #<_call
            sta  $ff01,x
            lda  #>_call
            sta  $ff02,x
            lda  #$60
            sta  $ff03,x
            inx
            inx
            inx
            inx
            cpx  #$e0
            bne  -
            ldx  #31
-           lda  _vectors,x
            sta  $ffe0,x
            dex
            bpl  -
            plp
            rts

_vectors    jsr  _call              ; ffe0 the kernel's Clock.SetTime
            rts
            .word  _ignore          ; ffe4 native COP
            .word  _ignore          ; ffe6 native BRK
            .word  _ignore          ; ffe8 native ABORT
            .word  _ignore          ; ffea native NMI
            .word  0
            .word  _native_irq      ; ffee native IRQ
            jsr  _call              ; fff0 the kernel's Clock.SetTimer
            rts
            .word  _ignore          ; fff4 COP
            .word  0
            .word  _ignore          ; fff8 ABORT
            .word  _ignore          ; fffa NMI
            .word  _reset           ; fffc RESET
            .word  _emu_irq         ; fffe IRQ and BRK in emulation mode

_ignore     rti

_reset      sei
            lda  _kernel
            sta  $0f
            jmp  ($fffc)            ; (the kernel's own, now)

            ; a call of the kernel: the stub's address is on the stack, two bytes
            ; beyond the kernel's entry
_call       php
            sei
            pha
            phx
            tsx
            sec
            lda  $0104,x
            sbc  #2
            sta  _target
            lda  $0105,x
            sbc  #0
            sta  _target+1
            lda  _kernel
            sta  $0f
            plx
            sec
            xce                     ; emulation mode; the carry is the mode it was
            ror  _mode
            pla
            plp                     ; (interrupts as the caller had them)
            jsr  _go
            php
            sei
            pha
            rol  _mode
            xce                     ; the mode it was
            lda  #7
            sta  $0f
            pla
            plp
            rts
_go         jmp  (_target)

            ; an interrupt in native mode
_native_irq rep  #$30
            .al
            .xl
            pha
            phx
            phy
            phb
            phd
            lda  #0
            tcd
            sep  #$30
            .as
            .xs
            phk
            plb
            lda  $0f
            pha
            lda  _kernel
            sta  $0f
            ; The kernel's handler runs in emulation mode: it lets interrupts in again
            ; while it does its own work, and one in native mode would go to its rti.
            ; (The stack is in page 1, so the mode costs nothing that is not saved.)
            ; What it returns through with its rti: an address and a status that is not
            ; a BRK's (bit 4 clear) and has the interrupts off.
            sec
            xce
            lda  #>_native_back
            pha
            lda  #<_native_back
            pha
            lda  #%00100100
            pha
            jmp  ($fffe)
_native_back
            clc
            xce
            pla
            sta  $0f
            rep  #$30
            .al
            .xl
            pld
            plb
            ply
            plx
            pla
            rti
            .as
            .xs

            ; an interrupt or a BRK in emulation mode, while the kernel is away (the
            ; program's start and end, and the library's block moves do not let one in)
_emu_irq    pha
            lda  $0f
            pha
            lda  _kernel
            sta  $0f
            lda  #>_emu_back
            pha
            lda  #<_emu_back
            pha
            phx
            tsx
            lda  $0106,x            ; the status that was pushed: a BRK stays one
            plx
            ora  #%00000100
            pha
            jmp  ($fffe)
_emu_back   pla
            sta  $0f
            pla
            rti
            .cpu "default"

            .section BSS_NOCLEAR
_kernel     .byte ?
_chdir      .byte ?
_mode       .byte ?
_target     .word ?
            .send BSS_NOCLEAR
            .endif
            ; !notreached!
        }}
    }

    asmsub  cleanup_at_exit() {
        ; executed when the main subroutine does rts, and by sys.exit: the machine starts
        ; again (there is nothing to return to: sys.exit has dropped what was on the stack,
        ; the address of the reset with it).  First the program's own block is at $a000
        ; again, where an overlay's or one of xmem's may be.
        %asm {{
            lda  f256.mem_ctrl
            and  #3
            sta  P8ZP_SCRATCH_B1
            asl  a
            asl  a
            asl  a
            asl  a
            ora  P8ZP_SCRATCH_B1
            ora  #$80
            sta  f256.mem_ctrl
            lda  #5
            sta  $0d
            lda  $03                ; (a block's upper bits, on a machine with 2 MB)
            and  #%11110011
            sta  $03
            .if p8_f256_native != 0
            sei
            lda  p8_sys_startup.native_install._kernel
            sta  $0f                ; the kernel is at $e000 again
            .endif
            ; 80 columns and 60 lines again: what starts next (SuperBASIC) does not set it
            lda  f256.io_ctrl
            and  #%11111000         ; I/O page 0
            sta  f256.io_ctrl
            lda  $d001
            and  #%11111001
            sta  $d001
            lda  _exitcarry
            lsr  a
            lda  _exitcode
            ldx  _exitcodeX
            ldy  _exitcodeY
            jmp  sys.reset_system

            .section BSS
_exitcarry  .byte ?
_exitcode   .byte ?
_exitcodeX  .byte ?
_exitcodeY  .byte ?
            .send BSS

            ; !notreached!
        }}
    }

}
