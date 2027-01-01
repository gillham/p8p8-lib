#!/usr/bin/env python3
"""Makes the library's own conv.p8 files from upstream's (prog8lib/conv.p8), which stays
as it is:

    common/conv.p8          str_l for a program in the 65816's native mode
    targets/slate/conv.p8   that, and a way through Slate's runtime library in ROM

    python3 tools/conv816.py        (in the library's directory; run it again after
                                     prog8lib/ was replaced, then check_overrides --record)

A second way through a routine is conditional assembly: in an asmsub around its body;
in a subroutine written in Prog8 an %asm with ".if" and the other way at its start and
one with ".endif" at its end, so that the compiler's code between them is not assembled
when the condition holds.
"""
import pathlib, re

here = pathlib.Path(__file__).resolve().parent.parent
src = (here / "prog8lib/conv.p8").read_text()

def end_of(t, i):
    depth, k = 1, i
    while depth:
        if t.startswith("{{", k) or t.startswith("}}", k): k += 2; continue
        if t[k] == "{": depth += 1
        elif t[k] == "}": depth -= 1
        k += 1
    return k - 1

def span(t, name, condition, note, code):
    m = re.search(r"\nsub\s+" + name + r"\s*\(long value\) -> str\s*\{\n", t); assert m, name
    i = m.end(); j = end_of(t, i); line = t.rfind("\n", 0, j) + 1
    head = "    %asm {{\n        .if " + condition + "\n        ; (" + note + "; what follows is not assembled then)\n" + code + "        .else\n    }}\n"
    return t[:i] + head + t[i:line] + "    %asm {{\n        .endif\n    }}\n" + t[line:]

def wrap(t, name, condition, note, code):
    m = re.search(r"asmsub\s+" + name + r"\s*\(", t); assert m, name
    i = t.index("%asm {{", m.start()) + len("%asm {{"); j = t.index("}}", i)
    body = t[i:j]
    return t[:i] + "\n        .if " + condition + "\n        ; (" + note + ")\n" + code + "        .else" + body.rstrip() + "\n        .endif\n        ; !notreached!\n    " + t[j:]

NATIVE = "p8_native65816 != 0"
STR_L_816 = """        ; the digit of each power of ten is how often it can be taken away
        stz  P8ZP_SCRATCH_B1        ; where the next character goes
        stz  P8ZP_SCRATCH_REG       ; not 0: a digit was written (zeros count from then on)
        lda  value+3
        bpl  +
        lda  #'-'
        sta  string_out
        inc  P8ZP_SCRATCH_B1
        rep  #$20
        .al
        lda  #0
        sec
        sbc  value
        sta  value
        lda  #0
        sbc  value+2
        sta  value+2
        sep  #$20
        .as
+       ldy  #0
_power  ldx  #'0'
        rep  #$20
        .al
_try    lda  value
        cmp  _powers,y
        lda  value+2
        sbc  _powers+2,y
        bcc  _taken
        lda  value
        sbc  _powers,y              ; (carry is set)
        sta  value
        lda  value+2
        sbc  _powers+2,y
        sta  value+2
        inx
        bra  _try
_taken  sep  #$20
        .as
        cpx  #'0'
        bne  _put
        lda  P8ZP_SCRATCH_REG
        beq  _next
_put    txa
        ldx  P8ZP_SCRATCH_B1
        sta  string_out,x
        inc  P8ZP_SCRATCH_B1
        sta  P8ZP_SCRATCH_REG
_next   iny
        iny
        iny
        iny
        cpy  #36
        bne  _power
        lda  value
        ora  #'0'
        ldx  P8ZP_SCRATCH_B1
        sta  string_out,x
        stz  string_out+1,x
        lda  #<string_out
        ldy  #>string_out
        rts
_powers .dword 1000000000, 100000000, 10000000, 1000000, 100000, 10000, 1000, 100, 10
"""
HEAD = "; Number conversions routines.\n"
assert src.startswith(HEAD)

common = span(src, "str_l", NATIVE, "for 16-bit registers: p8p8's own", STR_L_816)
common = common.replace(HEAD, HEAD + """;
; (p8p8: the library's conv.p8, made by tools/conv816.py, with a second way through
; str_l for a program that stays in the 65816's native mode.  Everything else is the
; library's, unchanged.)
""", 1)
(here / "common/conv.p8").write_text(common)

# ---- Slate: the runtime library in ROM, for a program that chose it
RT = "p8b_slateapp.runtime != 0"
NOTE = "through the system's runtime library in ROM"
W16 = "        rep  #$30\n        .al\n        .xl\n"
BACK = "        sep  #$30\n        .as\n        .xs\n"
OUT = "        lda  #<string_out\n        ldy  #>string_out\n        rts\n"
AY = "        sta  P8ZP_SCRATCH_W1\n        sty  P8ZP_SCRATCH_W1+1\n"
def to_text(load, entry, extra=""):
    return load + extra + "        ldx  #string_out\n        jsr  " + entry + "\n" + BACK + OUT
BYTE = W16 + "        and  #$00ff\n"
SBYTE = BYTE + "        cmp  #$0080\n        bcc  +\n        ora  #$ff00\n+\n"
WORD = AY + W16 + "        lda  P8ZP_SCRATCH_W1\n"
def from_text(entry):
    # the value in A/Y; how many characters were read in cx16.r15, as the library's own routines have it
    return AY + W16 + "        lda  P8ZP_SCRATCH_W1\n        jsr  " + entry + "\n        sty  cx16.r15\n" + BACK + "        xba\n        tay\n        xba\n        rts\n"
LONG = W16 + "        lda  value\n        ldy  value+2\n"
slate = common
for name, code in {
        "str_ub0": to_text(BYTE, "RT_U16_DEC0", "        ldy  #3\n"), "str_ub": to_text(BYTE, "RT_U16_DEC"),
        "str_b": to_text(SBYTE, "RT_S16_DEC"), "str_ubhex": to_text(BYTE, "RT_U16_HEX", "        ldy  #2\n"),
        "str_ubbin": to_text(BYTE, "RT_U16_BIN", "        ldy  #8\n"), "str_uwbin": to_text(WORD, "RT_U16_BIN", "        ldy  #16\n"),
        "str_uwhex": to_text(WORD, "RT_U16_HEX", "        ldy  #4\n"), "str_uw0": to_text(WORD, "RT_U16_DEC0", "        ldy  #5\n"),
        "str_uw": to_text(WORD, "RT_U16_DEC"), "str_w": to_text(WORD, "RT_S16_DEC"),
        "str2uword": from_text("RT_DEC_U16"), "str2word": from_text("RT_DEC_S16"),
        "hex2uword": from_text("RT_HEX_U16"), "bin2uword": from_text("RT_BIN_U16")}.items():
    slate = wrap(slate, name, RT, NOTE, code)
slate = span(slate, "str_l", RT, NOTE, to_text(LONG, "RT_S32_DEC"))
slate = span(slate, "str_ulhex", RT, NOTE, LONG + "        ldx  #8\n        stx  $00\n        ldx  #string_out\n        jsr  RT_U32_HEX\n" + BACK + OUT)
slate = slate.replace("""; (p8p8: the library's conv.p8, made by tools/conv816.py, with a second way through
; str_l for a program that stays in the 65816's native mode.  Everything else is the
; library's, unchanged.)
""", """; (p8p8, for Slate: the library's conv.p8, made by tools/conv816.py, with a second way
; through most routines, by the system's runtime library in ROM, for a program that
; says "runtime = 1" in its block slateapp; and str_l for 16-bit registers for one that
; does not.  Everything else is the library's, unchanged.)
""", 1)
(here / "targets/slate/conv.p8").write_text(slate)
print("common/conv.p8, targets/slate/conv.p8")
