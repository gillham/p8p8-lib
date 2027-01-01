; (p8p8: the library's prog8_math.p8 with math816.asm beside math.asm: the routines for
; a program that stays in the 65816's native mode, which the compiler calls there in
; place of math.asm's.)
prog8_math {
    %option no_symbol_prefixing

	%asminclude "library:math.asm"
	%asminclude "library:math816.asm"
}
