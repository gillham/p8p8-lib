txt {
    ; the textio functions common across CBM-compatible compiler targets (c64, c128, pet32 and cx16)

    %option merge, no_symbol_prefixing, ignore_unused

    asmsub  print (str text @ AY) clobbers(A,Y)  {
    	; ---- print zero terminated string, in PETSCII encoding, from A/Y
    	; note: the compiler contains an optimization that will replace
    	;       a call to this subroutine with a string argument of just one char,
    	;       by just one call to cbm.CHROUT of that single char.
    	%asm {{
    		sta  P8ZP_SCRATCH_W2
    		sty  P8ZP_SCRATCH_W2+1
    		ldy  #0
            .if p8_f256_native != 0
            ; The 65816 with flat memory: a run of plain characters on one row goes
            ; straight into the two matrices, which are both there at $f0:4000 and
            ; $f0:6000 while the I/O is moved up (bit 4 of $01), by one 16-bit index.
            ; A row's last cell, a new line and the end are f256.chrout's as always.
_run        phx
            ; the cell of the cursor, as an address of the page at $c000 (chrout's way)
            lda  f256.screen_row
            ldx  f256.screen_width
            cpx  #40
            beq  +
            asl  a
+           asl  a
            tax
            lda  f256.chrout._rows+1,x
            sta  P8ZP_SCRATCH_W1+1
            lda  f256.chrout._rows,x
            clc
            adc  f256.screen_col
            sta  P8ZP_SCRATCH_W1
            bcc  +
            inc  P8ZP_SCRATCH_W1+1
+           ; the colour, turned round where the text is inverse
            lda  f256.screen_color
            ldx  f256.inverse_mode
            beq  +
            asl  a
            adc  #$80
            rol  a
            asl  a
            adc  #$80
            rol  a
+           sta  P8ZP_SCRATCH_B1
            lda  f256.io_ctrl
            pha
            ora  #%00010000
            sta  f256.io_ctrl
            clc
            xce                     ; (native mode, whatever it was)
            php
            rep  #$10
            .xl
            ldx  P8ZP_SCRATCH_W1
-           lda  f256.screen_col
            ina
            cmp  f256.screen_width
            bcs  _stop              ; the row's last cell
            lda  (P8ZP_SCRATCH_W2),y
            beq  _stop
            cmp  #$0d
            beq  _stop
            cmp  #$0a
            beq  _stop
            sta  @l $f04000-f256.Screen,x
            lda  P8ZP_SCRATCH_B1
            sta  @l $f06000-f256.Screen,x
            inx
            iny
            inc  f256.screen_col
            bra  -
_stop       sep  #$10
            .xs
            plp
            xce
            pla
            sta  f256.io_ctrl
            plx
            lda  (P8ZP_SCRATCH_W2),y
            beq  +
            jsr  cbm.CHROUT
            iny
            bne  _run
+           rts
            .endif
-	    	lda  (P8ZP_SCRATCH_W2),y
    		beq  +
    		jsr  cbm.CHROUT
    		iny
    		bne  -
+	    	rts
    	}}
    }

    asmsub  print_ubhex  (ubyte value @ A, bool prefix @ Pc) clobbers(A,X,Y)  {
        ; ---- print the ubyte in A in hex form (if Carry is set, a radix prefix '$' is printed as well)
        %asm {{
            bcc  +
            pha
            lda  #'$'
            jsr  cbm.CHROUT
            pla
+           jsr  conv.internal_ubyte2hex
            jsr  cbm.CHROUT
            tya
            jmp  cbm.CHROUT
        }}
    }

    asmsub  print_ubbin  (ubyte value @ A, bool prefix @ Pc) clobbers(A,X,Y)  {
        ; ---- print the ubyte in A in binary form (if Carry is set, a radix prefix '%' is printed as well)
        %asm {{
            sta  P8ZP_SCRATCH_B1
            bcc  +
            lda  #'%'
            jsr  cbm.CHROUT
+           ldy  #8
-           lda  #'0'
            asl  P8ZP_SCRATCH_B1
            bcc  +
            lda  #'1'
+           jsr  cbm.CHROUT
            dey
            bne  -
            rts
        }}
    }

    asmsub  print_uwbin  (uword value @ AY, bool prefix @ Pc) clobbers(A,X,Y)  {
        ; ---- print the uword in A/Y in binary form (if Carry is set, a radix prefix '%' is printed as well)
        %asm {{
            pha
            tya
            jsr  print_ubbin
            pla
            clc
            jmp  print_ubbin
        }}
    }

    asmsub  print_uwhex  (uword value @ AY, bool prefix @ Pc) clobbers(A,X,Y)  {
        ; ---- print the uword in A/Y in hexadecimal form (4 digits)
        ;      (if Carry is set, a radix prefix '$' is printed as well)
        %asm {{
            pha
            tya
            jsr  print_ubhex
            pla
            clc
            jmp  print_ubhex
        }}
    }

    sub print_ulhex(long value, bool prefix) {
        if prefix
            cbm.CHROUT('$')
        print(conv.str_ulhex(value))
    }

    asmsub  print_uw0  (uword value @ AY) clobbers(A,X,Y)  {
        ; ---- print the uword in A/Y in decimal form, with left padding 0s (5 positions total)
        %asm {{
            jsr  conv.internal_uword2decimal
            ldy  #0
-           lda  conv.internal_uword2decimal.decTenThousands,y
            beq  +
            jsr  cbm.CHROUT
            iny
            bne  -
+           rts
        }}
    }

    asmsub  print_uw  (uword value @ AY) clobbers(A,X,Y)  {
        ; ---- print the uword in A/Y in decimal form, without left padding 0s
        %asm {{
            jsr  conv.internal_uword2decimal
            ldy  #0
-           lda  conv.internal_uword2decimal.decTenThousands,y
            beq  _allzero
            cmp  #'0'
            bne  _gotdigit
            iny
            bne  -
_gotdigit   jsr  cbm.CHROUT
            iny
            lda  conv.internal_uword2decimal.decTenThousands,y
            bne  _gotdigit
            rts
_allzero    lda  #'0'
            jmp  cbm.CHROUT
        }}
    }

    asmsub  print_w  (word value @ AY) clobbers(A,X,Y)  {
        ; ---- print the (signed) word in A/Y in decimal form, without left padding 0's
        %asm {{
            cpy  #0
            bpl  +
            pha
            lda  #'-'
            jsr  cbm.CHROUT
            tya
            eor  #255
            tay
            pla
            eor  #255
            clc
            adc  #1
            bcc  +
            iny
+           jmp  print_uw
        }}
    }

    sub print_l(long value) {
        ; prints a 32 bit value to the screen
        print(conv.str_l(value))
    }

    uword input_buffer
    ubyte input_length

    sub input_line() {
        input_length = 0
        repeat {
            ubyte c = f256.key_wait()
            when c {
                13 -> break
                8 -> {
                    if input_length != 0 and f256.screen_col != 0 {
                        input_length--
                        f256.screen_col--
                        f256.chrout(' ')
                        f256.screen_col--
                    }
                }
                else -> {
                    if c >= 32 and c < 127 and input_length < 80 and f256.screen_col < f256.screen_width - 1 {
                        input_buffer[input_length] = c
                        input_length++
                        f256.chrout(c)
                    }
                }
            }
        }
        input_buffer[input_length] = 0
    }

    asmsub  input_chars  (^^ubyte buffer @ AY) clobbers(A) -> ubyte @ Y  {
        ; ---- Input a string (max. 80 chars, and no further than the end of the screen's line)
        ;      from the keyboard, until Enter.  What is typed is shown; Backspace takes a character back.
        ;      Returns length in Y. (string is terminated with a 0 byte as well)
        %asm {{
            sta  input_buffer
            sty  input_buffer+1
            phx
            jsr  input_line
            plx
            ldy  input_length
            rts
        }}
    }

    asmsub petscii2scr(ubyte petscii_char @A) -> ubyte @A {
        ; -- convert petscii character to screencode
        %asm {{
            sta  P8ZP_SCRATCH_REG
            lsr  a
            lsr  a
            lsr  a
            lsr  a
            lsr  a
            tax
            lda  _offsets,x
            eor  P8ZP_SCRATCH_REG
            rts
_offsets    .byte  128, 0, 64, 32, 64, 192, 128, 128
            ; !notreached!
        }}
    }

    asmsub petscii2scr_str(str petscii_string @AY) {
        ; -- convert petscii string to screencodes string
        %asm {{
            sta  P8ZP_SCRATCH_W1
            sty  P8ZP_SCRATCH_W1+1
            ldy  #0
-           lda  (P8ZP_SCRATCH_W1),y
            beq  +
            jsr  petscii2scr
            sta  (P8ZP_SCRATCH_W1),y
            iny
            bne  -
+           rts
        }}
}


    sub print_bool(bool value) {
        if value
            txt.print("true")
        else
            txt.print("false")
    }

    asmsub  print_ub0  (ubyte value @ A) clobbers(A,X,Y)  {
        ; ---- print the ubyte in A in decimal form, with left padding 0s (3 positions total)
        %asm {{
            jsr  conv.internal_ubyte2decimal
            pha
            tya
            jsr  cbm.CHROUT
            txa
            jsr  cbm.CHROUT
            pla
            jmp  cbm.CHROUT
        }}
    }

    asmsub  print_ub  (ubyte value @ A) clobbers(A,X,Y)  {
        ; ---- print the ubyte in A in decimal form, without left padding 0s
        %asm {{
            jsr  conv.internal_ubyte2decimal
_print_byte_digits
            pha
            cpy  #'0'
            beq  +
            tya
            jsr  cbm.CHROUT
            txa
            jsr  cbm.CHROUT
            jmp  _ones
+           cpx  #'0'
            beq  _ones
            txa
            jsr  cbm.CHROUT
_ones       pla
            jmp  cbm.CHROUT
        }}
    }

    asmsub  print_b  (byte value @ A) clobbers(A,X,Y)  {
        ; ---- print the byte in A in decimal form, without left padding 0s
        %asm {{
            pha
            cmp  #0
            bpl  +
            lda  #'-'
            jsr  cbm.CHROUT
+		    pla
            jsr  conv.internal_byte2decimal
            jmp  print_ub._print_byte_digits
        }}
    }

}
