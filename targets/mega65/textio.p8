; Prog8 definitions for the Text I/O and Screen routines for the MEGA65
; All routines work with Screencode character encoding, except `print`, `chrout` and `input_chars`,
; these work with PETSCII encoding instead.
;
; The screen is the KERNAL's: 40 or 80 columns, 25 or 50 rows (ESC 4, ESC 8 and ESC 5
; by chrout), one byte a cell.  The routines that read and write cells themselves take
; where the screen is and how long a row is from the picture chip at every call, so they
; are right in each of the modes; the colours are written in the colour RAM at $ff80000,
; all of it, with the 45GS02's 32-bit pointers.

%import syslib
%import conv
%import shared_cbm_textio_functions
%import farmem

txt {

    %option no_symbol_prefixing, ignore_unused

const ubyte DEFAULT_WIDTH = 80
const ubyte DEFAULT_HEIGHT = 25

extsub $FFD2 = chrout(ubyte character @ A)    ; for consistency. You can also use cbm.CHROUT directly ofcourse. Note: takes a PETSCII encoded character.


sub bell() {
    ; beep
    c64.MVOL = 11
    c64.AD1 = %00110111
    c64.SR1 = %00000000
    c64.FREQ1 = 8500
    c64.CR1 = %00010000
    c64.CR1 = %00010001
}

asmsub column(ubyte col @A) clobbers(A, X, Y) {
    ; ---- set the cursor on the given column (starting with 0) on the current line
    %asm {{
        pha
        sec
        jsr  cbm.PLOT
        pla
        tay
        clc
        jmp  cbm.PLOT
    }}
}


asmsub get_column() -> ubyte @Y {
    %asm {{
        sec
        jmp cbm.PLOT
    }}
}

asmsub row(ubyte rownum @A) clobbers(A, X, Y) {
    ; ---- set the cursor on the given row (starting with 0) on the current line
    %asm {{
        pha
        sec
        jsr  cbm.PLOT
        pla
        tax
        clc
        jmp  cbm.PLOT
    }}
}

asmsub get_row() -> ubyte @X {
    %asm {{
        sec
        jmp cbm.PLOT
    }}
}

asmsub get_cursor() -> ubyte @X, ubyte @Y {
    %asm {{
        sec
        jsr  cbm.PLOT
        stx  P8ZP_SCRATCH_REG  ; swap X and Y
        tya
        tax
        ldy  P8ZP_SCRATCH_REG
        rts
    }}
}


sub screen_address() -> long {
    ; -- where the picture chip reads the characters (SCRNPTR)
    return mklong(@($d063) & 15, @($d062), @($d061), @($d060))
}

sub color_address() -> long {
    ; -- where the picture chip reads the colours: COLPTR, in the colour RAM
    return $ff80000 + mkword(@($d065), @($d064))
}

sub columns() -> ubyte {
    ; -- the bytes of one row of the screen (LINESTEP)
    return @($d058)
}

sub rows() -> ubyte {
    ; -- the rows of the screen: 50 when the picture chip shows 400 lines
    if @($d031) & 8 != 0
        return 50
    return 25
}

sub fill_screen (ubyte character, ubyte charcolor) {
	; ---- fill the character screen with the given fill character and character color.
	clear_screencolors(charcolor)
	clear_screenchars(character)
}

sub clear_screenchars (ubyte character) {
	; ---- clear the character screen with the given fill character (leaves colors)
	farmem.fill(screen_address(), columns() as uword * rows(), character)
}

sub clear_screencolors (ubyte charcolor) {
	; ---- clear the character screen colors with the given color (leaves characters).
	farmem.fill(color_address(), columns() as uword * rows(), charcolor)
}

sub color (ubyte txtcol) {
    ubyte[16] petscii_colors = [$90, $05, $1c, $9f, $9c, $1e, $1f, $9e, $81, $95, $96, $97, $98, $99, $9a, $9b]
    ;cbm.COLOR = txtcol
    txt.chrout(petscii_colors[txtcol])
}

sub lowercase() {
    c64.VMCSB |= 2
}

sub uppercase() {
    c64.VMCSB &= ~2
}

sub scroll_left (bool alsocolors) {
	; ---- scroll the whole screen 1 character to the left
	;      contents of the rightmost column are unchanged, you should clear/refill this yourself
	;      alsocolors: the screen color data is scrolled too
	scroll_rows(screen_address(), 1, 0)
	if alsocolors
	    scroll_rows(color_address(), 1, 0)
}

sub scroll_right (bool alsocolors) {
	; ---- scroll the whole screen 1 character to the right
	;      contents of the leftmost column are unchanged, you should clear/refill this yourself
	;      alsocolors: the screen color data is scrolled too
	scroll_rows(screen_address(), 0, 1)
	if alsocolors
	    scroll_rows(color_address(), 0, 1)
}

sub scroll_rows(long where, ubyte source, ubyte target) {
    ; (every row by itself, one column along)
    ubyte width = columns()
    repeat rows() {
        farmem.copy(where + source, where + target, width - 1)
        where += width
    }
}

sub scroll_up (bool alsocolors) {
	; ---- scroll the whole screen 1 character up
	;      contents of the bottom row are unchanged, you should refill/clear this yourself
	;      alsocolors: the screen color data is scrolled too
	uword width = columns()
	uword count = width * (rows() - 1)
	long where = screen_address()
	farmem.copy(where + width, where, count)
	if alsocolors {
	    where = color_address()
	    farmem.copy(where + width, where, count)
	}
}

sub scroll_down (bool alsocolors) {
	; ---- scroll the whole screen 1 character down
	;      contents of the top row are unchanged, you should refill/clear this yourself
	;      alsocolors: the screen color data is scrolled too
	uword width = columns()
	uword count = width * (rows() - 1)
	long where = screen_address()
	farmem.copy(where, where + width, count)
	if alsocolors {
	    where = color_address()
	    farmem.copy(where, where + width, count)
	}
}

asmsub  p8_cell  (ubyte col @X, ubyte row @Y) clobbers(A, Y)  {
	; (the cell's place: its distance from the start of the screen in _offset, and a
	;  32-bit pointer to its character in the four bytes at P8ZP_SCRATCH_W1)
	%asm {{
		.cerror P8ZP_SCRATCH_W2 != P8ZP_SCRATCH_W1+2, "the two scratch words must be one after the other"
		stx  _offset
		lda  #0
		sta  _offset+1
		cpy  #0
		beq  +
-		lda  _offset
		clc
		adc  $d058          ; LINESTEP: the bytes of a row
		sta  _offset
		lda  _offset+1
		adc  $d059
		sta  _offset+1
		dey
		bne  -
+		lda  _offset
		clc
		adc  $d060          ; SCRNPTR
		sta  P8ZP_SCRATCH_W1
		lda  _offset+1
		adc  $d061
		sta  P8ZP_SCRATCH_W1+1
		lda  $d062
		adc  #0
		sta  P8ZP_SCRATCH_W1+2
		lda  $d063
		and  #15
		adc  #0
		sta  P8ZP_SCRATCH_W1+3
		rts
		.section BSS
_offset	.word  ?
		.send BSS
		; !notreached!
	}}
}

asmsub  p8_colorcell  () clobbers(A)  {
	; (the 32-bit pointer to the colour of the cell p8_cell was called for)
	%asm {{
		lda  txt.p8_cell._offset
		clc
		adc  $d064          ; COLPTR
		sta  P8ZP_SCRATCH_W1
		lda  txt.p8_cell._offset+1
		adc  $d065
		sta  P8ZP_SCRATCH_W1+1
		lda  #$f8
		adc  #0
		sta  P8ZP_SCRATCH_W1+2
		lda  #$0f
		sta  P8ZP_SCRATCH_W1+3
		rts
	}}
}

asmsub  setchr  (ubyte col @X, ubyte row @Y, ubyte character @A) clobbers(A, Y)  {
	; ---- sets the character in the screen matrix at the given position
	%asm {{
		.cpu "45gs02"
		pha
		jsr  txt.p8_cell
		pla
		ldz  #0
		sta  [P8ZP_SCRATCH_W1],z
		.cpu "default"
		rts
	}}
}

asmsub  getchr  (ubyte col @A, ubyte row @Y) clobbers(Y) -> ubyte @ A {
	; ---- get the character in the screen matrix at the given location
	%asm  {{
		.cpu "45gs02"
		phx
		tax
		jsr  txt.p8_cell
		plx
		ldz  #0
		lda  [P8ZP_SCRATCH_W1],z
		.cpu "default"
		rts
	}}
}

asmsub  setclr  (ubyte col @X, ubyte row @Y, ubyte color @A) clobbers(A, Y)  {
	; ---- set the color in A on the screen matrix at the given position
	%asm {{
		.cpu "45gs02"
		pha
		jsr  txt.p8_cell
		jsr  txt.p8_colorcell
		pla
		ldz  #0
		sta  [P8ZP_SCRATCH_W1],z
		.cpu "default"
		rts
	}}
}

asmsub  getclr  (ubyte col @A, ubyte row @Y) clobbers(Y) -> ubyte @ A {
	; ---- get the color in the screen color matrix at the given location
	%asm  {{
		.cpu "45gs02"
		phx
		tax
		jsr  txt.p8_cell
		jsr  txt.p8_colorcell
		plx
		ldz  #0
		lda  [P8ZP_SCRATCH_W1],z
		.cpu "default"
		rts
	}}
}

sub  setcc  (ubyte col, ubyte row, ubyte character, ubyte charcolor)  {
	; ---- set char+color at the given position on the screen
	%asm {{
		.cpu "45gs02"
		ldx  col
		ldy  row
		jsr  txt.p8_cell
		ldz  #0
		lda  character
		sta  [P8ZP_SCRATCH_W1],z
		jsr  txt.p8_colorcell
		lda  charcolor
		sta  [P8ZP_SCRATCH_W1],z
		.cpu "default"
		rts
	}}
}

asmsub  plot  (ubyte col @ Y, ubyte row @ X) {
	%asm  {{
		clc
		jmp  cbm.PLOT
	}}
}

asmsub width() clobbers(X,Y) -> ubyte @A {
    ; -- returns the text screen width (number of columns)
    ;    (the MEGA65's KERNAL gives one less than the number, here and in height)
    %asm {{
        jsr  cbm.SCREEN
        txa
        clc
        adc  #1
        rts
    }}
}

asmsub height() clobbers(X, Y) -> ubyte @A {
    ; -- returns the text screen height (number of rows)
    %asm {{
        jsr  cbm.SCREEN
        tya
        clc
        adc  #1
        rts
    }}
}

asmsub size() clobbers(A) -> ubyte @X, ubyte @Y {
    ; -- returns the text screen width in X and height in Y (number of columns and rows)
    %asm {{
        jsr  cbm.SCREEN
        inx
        iny
        rts
    }}
}


asmsub waitkey() -> ubyte @A {
    %asm {{
-       jsr cbm.GETIN
        beq -
        rts
    }}
}
}
