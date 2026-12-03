;
; --- GameTank startup ---
;

; Allow a compiler defined symbol to override vector address.
; This allows building modules for cartridge banks.
.weak
is_library = 0
.endweak

; Place vectors at end of cartridge rom
.if is_library==0
*=$fffa
.endif
; needs to be outside if/endif above
; gets dropped if no org set because is_library==1
.dsection rom_vectors

;
; The upper 16KB ($c000-$ffff) of the cartridge rom
; is fixed.  It is the same as bank 255 in the lower
; 16KB banked ROM. ($8000-$bfff)
;

; "library" routines are for the lower banked ($8000-$bfff) rom
; and don't have rom_vectors or call init_system on entry
;
.if is_library==1
cartbank    = $fd1c         ; banked "libraries" *should not* call cartbank
                            ; they should use a jsrfar type call
                            ; putting this here so libraries build
*=prog8_program_start       ; allow %address to override
prog8_program_entry         ; needed by rom_vectors section
    jmp  p8b_main.p8s_start
.endif

; Normal case of 16KB ROM in fixed ($c000-$ffff) upper
; bank.
.if is_library==0
; Official entry point, called by cpu reset vector.
; Must always be in the top fixed 16KB fixed bank
; if this program has rom_vectors. (aka not a "library")

; placed at $fd00 due to inflate testing at $fe00
; TODO: use section / dsection to place this here
; but keep the source in syslib?
*=$fd00
prog8_program_entry         ; needed by rom_vectors section
    sei
    stz  gametank.BANKREG   ; set all ram banks to 0 (low ram/stack!!)

    ; this clearing could be removed eventually
    ldx  #$00               ; zero stack for ease of debugging
-   stz  $0100,x
    inx
    bne  -                  ; full 256 byte page zeroed

    ; reset stack pointer
    ldx  #$ff               ; init stack register
    txs

    ; set via data direction pins to allow talking to the cartridge
    lda  #%00000111         ; port A bits 0-2 out: bank clock, data, latch
    sta  gametank.VIA1DDRA

    ; set cart bank here before we try to use $8000-$bfff
    ; (not by way of cartbank: what $01 holds after a reset is not a bank
    ; that was set)
    lda  #$80
    jsr  cartbank.always

    ; jmp to start
    jmp  prog8_program_start

;
; Define this here as we need it immediately to switch the cartridge
; to bank 128 (aka 0 on ROM only cartridge)
;
; TODO: use section / dsection to place this here
; but keep the source in syslib?

cartbank	.block
p8s_cartbank_value = $01        ; rombank @$01 (simulate C64/X16)
; ubyte bank number passed via A register.  A, and the flags, are not kept;
; X and Y are.
;
; The bank that is set already costs a compare.  Otherwise 8 bits go to
; the cartridge's shift register, the highest first, each as two writes:
; DATA with CLOCK low, then CLOCK high with DATA as it is (never both in
; one write: the register takes DATA when CLOCK rises).  Then LATCH high,
; and all three low.  About 170 cycles; no memory but p8s_cartbank_value.
;
; An interrupt handler must not come here: the main program may be half
; way through, with p8s_cartbank_value set and the bank not there yet.
	cmp  p8s_cartbank_value
	beq  done
always
	sta  p8s_cartbank_value
	phx
	.rept 8
	ldx  #0			; DATA, CLOCK low
	asl  a			; the next bit
	bcc  +
	ldx  #2
+	stx  gametank.VIA1PA1
	inx			; CLOCK high
	stx  gametank.VIA1PA1
	.endrept
	lda  #4			; LATCH
	sta  gametank.VIA1PA1
	stz  gametank.VIA1PA1
	plx
done
	rts
; variables
	.section BSS_NOCLEAR
	.send BSS_NOCLEAR
        .section BSS
        .send BSS
	.bend

;
; Normal startup that could be in banked ram if %address
; puts it there.  So we need to ensure bank 0/128 is active
; before here.
;

; defaults to target load address
*=prog8_program_start       ; allow %address to override
    ; continue with normal Prog8 sys_startup
    jsr  p8_sys_startup.init_system
    jsr  p8_sys_startup.init_system_phase2
    jsr  p8b_main.p8s_start
    jmp  p8_sys_startup.cleanup_at_exit
.endif


;
; end of custom launcher / startup
;
