; The system calls of Slate (Shale, the kernel, and Slate, the windows): -target slate.
; p8p8's own.  The numbers, arguments and structures are those of Slate's include/swi.inc,
; which describes every call; its docs/DESIGN.md says how programs are to use them.
;
; A call that can fail returns two values: whether it failed, and the result, or the
; error's number (E_...) when it failed:
;       bool failed
;       ubyte handle
;       failed, handle = slate.open("sd:NOTES.TXT", slate.O_READ)
;
; Arguments that are not in this list of a subroutine are in the virtual registers, as
; swi.inc has them in its r0-r7: cx16.r0 ... cx16.r7.  What a call returns there is in
; them afterwards (slate.time(), slate.next_rect()).  A second result that the system
; has in its Y register is in cx16.r8.
;
; Every call copies cx16.r0-r7 to the system and back, so one costs about 250 cycles
; more than the system's own 100.

slate {
    %option no_symbol_prefixing, ignore_unused

    const ubyte TICKS_PER_SECOND = 125
    const uword NONE = $ffff

    ; open(): what for
    const ubyte O_READ = $01
    const ubyte O_WRITE = $02
    const ubyte O_CREATE = $04          ; create if missing
    const ubyte O_TRUNC = $08           ; empty it first
    const ubyte O_APPEND = $10          ; start at the end
    const ubyte O_DETAILS = $20         ; a directory's lines with date, time and size

    ; errors
    const ubyte E_SWI = 1               ; no such system call
    const ubyte E_ARG = 2               ; bad argument
    const ubyte E_NO_TASK = 3
    const ubyte E_NO_SLOT = 4
    const ubyte E_LOCK = 5
    const ubyte E_NO_FILE = 6           ; no such file
    const ubyte E_HANDLE = 7            ; not an open file, or not open for this
    const ubyte E_PIPE = 8              ; writing to a pipe nobody can read
    const ubyte E_FULL = 9
    const ubyte E_BUSY = 10             ; file is open
    const ubyte E_MEMORY = 11
    const ubyte E_WINDOW = 12           ; not a window of yours
    const ubyte E_NET = 13
    const ubyte E_CARD = 14
    const ubyte E_EXISTS = 15
    const ubyte E_CLOCK = 16
    const ubyte E_KILLED = 17
    const ubyte E_DENIED = 18
    const ubyte E_PROGRAM = 19
    const ubyte E_VERSION = 20

    ; events (poll): the block's first word is the window
    const ubyte EVENT_NULL = 0
    const ubyte EVENT_REDRAW = 1        ; redraw_begin() must follow
    const ubyte EVENT_OPEN = 2          ; words 1-4: position and size for window_move()
    const ubyte EVENT_CLOSE = 3
    const ubyte EVENT_POINTER = 4
    const ubyte EVENT_BUTTON = 5        ; words 1, 2: position, 3: buttons down, 4: changed
    const ubyte EVENT_KEY = 6           ; word 1: character or KEY_, 2: MOD_ bits
    const ubyte EVENT_MENU = 7          ; word 1: item, from 0, 2: the menu's number
    const ubyte EVENT_MESSAGE = 8
    const ubyte EVENT_SCROLL = 9        ; word 1: new start of the visible part
    const ubyte EVENT_DATA = 10
    const ubyte EVENT_CONTROL = 11      ; from tk_poll()
    const ubyte EVENT_DIALOG = 12
    const ubyte EVENT_SIZE = 14         ; bytes of an event block
    const uword MASK_NULL = 1           ; poll(): do not wake the program for nothing

    ; windows
    const uword WIN_CLOSE = 4           ; close button
    const uword WIN_SCROLL = 8          ; vertical scroll bar
    const uword WIN_ICON = $100         ; times ICON_ + 1
    const ubyte BUTTON_SELECT = 1
    const ubyte BUTTON_ADJUST = 2
    const ubyte BUTTON_MENU = 4
    const ubyte MOD_SHIFT = 1
    const ubyte MOD_CTRL = 2
    const ubyte MOD_ALT = 4
    const ubyte MOD_CAPS = 8
    const uword KEY_LEFT = $0101
    const uword KEY_RIGHT = $0102
    const uword KEY_UP = $0103
    const uword KEY_DOWN = $0104
    const uword KEY_HOME = $0105
    const uword KEY_END = $0106
    const uword KEY_PGUP = $0107
    const uword KEY_PGDN = $0108
    const uword KEY_INSERT = $0109
    const uword KEY_F1 = $0111          ; to KEY_F1 + 11
    const ubyte MENU_ITEM = $20         ; an item's first character, plus:
    const ubyte MENU_TICK = 1
    const ubyte MENU_OFF = 2
    const ubyte MENU_LINE = 4
    const ubyte ICON_FILE = 0
    const ubyte ICON_DIR = 1
    const ubyte ICON_TERMINAL = 2
    const ubyte ICON_EDITOR = 3
    const ubyte ICON_MONITOR = 4
    const ubyte ICON_FILER = 5
    const ubyte ICON_SHAPES = 6
    const ubyte ICON_CLOCK = 7
    const ubyte ICON_MOUSE = 8
    const ubyte ICON_SETTINGS = 9

    ; the toolkit's controls (tk_form)
    const uword CTL_LABEL = 1
    const uword CTL_BUTTON = 2
    const uword CTL_FIELD = 3
    const uword CTL_FILES = 4
    const uword CTL_CHOICE = 5
    const uword CTL_DEFAULT = $100
    const uword CTL_CANCEL = $200
    const uword CTL_NAME = $100
    const ubyte FILE_OPEN = 0
    const ubyte FILE_SAVE = 1

    ; what a window shows, for tk_default and tk_draw: entries of six words each, and
    ; a word of 0 at the end (an array of words must be @nosplit for this)
    ;     DRAW_BOX, x, y, width, height, colour
    ;     DRAW_TEXT, x, y, colour, background, string
    const uword DRAW_BOX = 1
    const uword DRAW_TEXT = 2
    const uword DRAW_DIRECT = $100      ; with DRAW_TEXT: the string is in the direct page

    ; low memory (memory)
    const ubyte MEMORY_GET = 0
    const ubyte MEMORY_GIVE = 1

    ; Any system call: its number, and what the system takes in A; r0-r7 from cx16.r0-r7
    ; and Y from cx16.r8.  Returns what the system left in A, with cx16.r0-r7 and
    ; cx16.r8 (Y) as the call left them.
    asmsub swi(ubyte number @X, uword a @AY) -> bool @Pc, uword @AY {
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
            ldy  cx16.r8
            lda  P8ZP_SCRATCH_W1
            cop  #0
            sty  cx16.r8
            tay                         ; (none of this changes the carry)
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
            tya
            sep  #$30
            .as
            .xs
            xba
            tay
            xba
            rts
        }}
    }

    ; ---- the program itself ----

    asmsub arguments() -> str @AY {
        ; -- what the program was started with: a string of up to 127 characters
        %asm {{
            lda  p8_slate_arguments
            ldy  p8_slate_arguments+1
            rts
        }}
    }

    asmsub yield() clobbers(A,X,Y) {
        ; -- let another task run
        %asm {{
            ldx  #$00
            jmp  swi
        }}
    }

    asmsub sleep(uword ticks @AY) clobbers(A,X,Y) {
        ; -- wait that many ticks (TICKS_PER_SECOND), up to 32767
        %asm {{
            ldx  #$04
            jmp  swi
        }}
    }

    asmsub ticks() -> uword @AY {
        ; -- the system's tick counter: its low word (the high word is in cx16.r8)
        %asm {{
            ldx  #$05
            jmp  swi
        }}
    }

    asmsub self() -> uword @AY {
        ; -- the task's id
        %asm {{
            ldx  #$06
            jmp  swi
        }}
    }

    asmsub name(str text @AY) clobbers(A,X,Y) {
        ; -- the name the system monitor shows for this program, up to 11 characters
        %asm {{
            stz  cx16.r8
            stz  cx16.r8+1
            ldx  #$15
            jmp  swi
        }}
    }

    asmsub memory_get(uword bytes @AY) -> bool @Pc, uword @AY {
        ; -- low memory that is visible whatever bank is: whole pages, all zero; there
        ;    is little of it for all programs together.  A program that uses this says
        ;    "system = 5" in its block slateapp: older systems do not have it.
        %asm {{
            stz  cx16.r8
            stz  cx16.r8+1
            ldx  #$1c
            jmp  swi
        }}
    }

    asmsub memory_give(uword address @AY) -> bool @Pc, uword @AY {
        %asm {{
            ldx  #1
            stx  cx16.r8
            stz  cx16.r8+1
            ldx  #$1c
            jmp  swi
        }}
    }

    ; ---- files ----

    asmsub open(str path @R0, ubyte flags @A) -> bool @Pc, ubyte @A {
        ; -- a file, a directory ("sd:DIR/": its names as lines of text), a connection
        ;    ("tcp:HOST:PORT") ...  Returns its handle.
        %asm {{
            ldy  #0
            ldx  #$0a
            jmp  swi
        }}
    }

    asmsub close(ubyte handle @A) -> bool @Pc, ubyte @A {
        %asm {{
            ldy  #0
            ldx  #$0b
            jmp  swi
        }}
    }

    asmsub read(ubyte handle @A, uword buffer @R0, uword size @R1) -> bool @Pc, uword @AY {
        ; -- returns the bytes read: maybe less than asked for, 0 at the end
        %asm {{
            ldy  #0
            ldx  #$0c
            jmp  swi
        }}
    }

    asmsub write(ubyte handle @A, uword data @R0, uword size @R1) -> bool @Pc, uword @AY {
        ; -- returns the bytes written: less only if the file is full
        %asm {{
            ldy  #0
            ldx  #$0d
            jmp  swi
        }}
    }

    asmsub ready(ubyte handle @A) -> bool @Pc, uword @AY {
        ; -- the bytes that read() or write() can move without waiting
        %asm {{
            ldy  #0
            ldx  #$16
            jmp  swi
        }}
    }

    asmsub pipe() -> bool @Pc, ubyte @A {
        ; -- a pipe: returns the handle to read from; the one to write to is in cx16.r8L
        %asm {{
            ldx  #$0e
            jmp  swi
        }}
    }

    asmsub remove(str path @R0) -> bool @Pc, ubyte @A {
        ; -- a file, or with "/" at the end an empty directory
        %asm {{
            ldx  #$0f
            jmp  swi
        }}
    }

    asmsub mkdir(str path @R0) -> bool @Pc, ubyte @A {
        %asm {{
            ldx  #$10
            jmp  swi
        }}
    }

    asmsub rename(str path @R0, str newpath @R1) -> bool @Pc, ubyte @A {
        ; -- within its directory
        %asm {{
            ldx  #$11
            jmp  swi
        }}
    }

    asmsub time() -> bool @Pc, ubyte @A {
        ; -- local time: cx16.r0 = year, r1 = month, r2 = day, r3 = hours, r4 = minutes,
        ;    r5 = seconds
        %asm {{
            ldx  #$12
            jmp  swi
        }}
    }

    ; ---- windows ----

    asmsub poll(uword event @R0, uword mask @AY, uword ticks @R8) -> ubyte @A {
        ; -- wait for an event; "event" is a block of EVENT_SIZE bytes that gets it.
        ;    mask: the events not wanted (MASK_NULL); ticks: how long to wait before
        ;    EVENT_NULL.  Other programs with windows run meanwhile, and only then.
        %asm {{
            ldx  #$80
            jmp  swi
        }}
    }

    asmsub window_create(uword x @R0, uword y @R1, uword width @R2, uword height @R3, str title @R4, uword flags @R5) -> bool @Pc, uword @AY {
        ; -- x, y: where the work area is on the screen; flags: the background (0-3)
        ;    plus WIN_...  Returns the window.
        %asm {{
            ldx  #$81
            jmp  swi
        }}
    }

    asmsub window_delete(uword window @AY) clobbers(A,X,Y) {
        %asm {{
            ldx  #$82
            jmp  swi
        }}
    }

    asmsub window_move(uword window @AY, uword x @R0, uword y @R1, uword width @R2, uword height @R3) clobbers(A,X,Y) {
        %asm {{
            ldx  #$83
            jmp  swi
        }}
    }

    asmsub window_order(uword window @AY, uword back @R8) clobbers(A,X,Y) {
        ; -- back = 0: to the front, 1: to the back
        %asm {{
            ldx  #$84
            jmp  swi
        }}
    }

    asmsub invalidate(uword window @AY, uword x @R0, uword y @R1, uword width @R2, uword height @R3) clobbers(A,X,Y) {
        ; -- this part is to be drawn again: EVENT_REDRAW follows
        %asm {{
            ldx  #$85
            jmp  swi
        }}
    }

    asmsub redraw_begin(uword window @AY) clobbers(A,X,Y) {
        ; -- the answer to EVENT_REDRAW; then next_rect() until it returns false
        %asm {{
            ldx  #$86
            jmp  swi
        }}
    }

    asmsub update_begin(uword window @AY, uword x @R0, uword y @R1, uword width @R2, uword height @R3) clobbers(A,X,Y) {
        ; -- draw over this part right now; then next_rect() until it returns false
        %asm {{
            ldx  #$87
            jmp  swi
        }}
    }

    asmsub next_rect() -> bool @A {
        ; -- true: cx16.r0-r3 = a rectangle to draw (x, y, width, height), to which
        ;    drawing is limited; false: that was all.  Do not wait for anything between
        ;    a begin and the end: every other window is held up.
        %asm {{
            ldx  #$88
            jmp  swi
        }}
    }

    asmsub fill(uword x @R0, uword y @R1, uword width @R2, uword height @R3, uword colour @R4) clobbers(A,X,Y) {
        %asm {{
            ldx  #$89
            jmp  swi
        }}
    }

    asmsub text(uword x @R0, uword y @R1, str string @R2, uword ink @R4, uword paper @R5) clobbers(A,X,Y) {
        %asm {{
            ldx  #$8a
            jmp  swi
        }}
    }

    asmsub send(uword task @AY, uword code @R8, uword data @R0) -> bool @Pc, ubyte @A {
        ; -- an event for another task, with 14 bytes of data
        %asm {{
            ldx  #$8b
            jmp  swi
        }}
    }

    asmsub screen_size() -> uword @AY {
        ; -- the width of the screen; its height, without the bar, is in cx16.r8
        %asm {{
            ldx  #$8c
            jmp  swi
        }}
    }

    asmsub menu_open(uword window @AY, uword number @R8, uword strings @R0) -> bool @Pc, ubyte @A {
        ; -- strings: the title and the items, each ended by 0, and one more 0; an item
        ;    begins with MENU_ITEM plus MENU_TICK, MENU_OFF, MENU_LINE.  EVENT_MENU follows.
        %asm {{
            ldx  #$8d
            jmp  swi
        }}
    }

    asmsub scroll(uword window @AY, uword length @R0, uword visible @R1, uword start @R2) clobbers(A,X,Y) {
        %asm {{
            ldx  #$8e
            jmp  swi
        }}
    }

    asmsub copy(uword window @AY, uword x @R0, uword y @R1, uword width @R2, uword height @R3, word up @R4) -> bool @A {
        ; -- move the contents of this part up (negative: down); false: not possible,
        ;    draw all of it.  Not between a begin and its end.
        %asm {{
            ldx  #$8f
            jmp  swi
        }}
    }

    ; ---- the toolkit: controls and dialogs ----

    asmsub tk_poll(uword event @R0, uword mask @AY, uword ticks @R8) -> ubyte @A {
        ; -- like poll(), and to be used in its place by a program with controls or dialogs
        %asm {{
            ldx  #$c0
            jmp  swi
        }}
    }

    asmsub tk_form(uword window @AY, uword controls @R0) -> bool @Pc, ubyte @A {
        ; -- controls: a table of CTL_ entries (six words each), ended by a word of 0;
        ;    0: forget them, before window_delete()
        %asm {{
            ldx  #$c1
            jmp  swi
        }}
    }

    asmsub tk_set(uword window @AY, uword control @R8, uword value @R0) -> bool @Pc, ubyte @A {
        %asm {{
            ldx  #$c2
            jmp  swi
        }}
    }

    asmsub tk_get(uword window @AY, uword control @R8, uword buffer @R0, uword size @R1) -> bool @Pc, uword @AY {
        %asm {{
            ldx  #$c3
            jmp  swi
        }}
    }

    asmsub tk_ask(str text @AY, uword number @R8, str title @R0, uword buttons @R1, uword default @R2) -> bool @Pc, ubyte @A {
        ; -- a question with up to 4 buttons; EVENT_DIALOG follows (from tk_poll)
        %asm {{
            ldx  #$c4
            jmp  swi
        }}
    }

    asmsub tk_file(uword kind @AY, uword number @R8, str path @R0, str title @R1) -> bool @Pc, ubyte @A {
        ; -- kind: FILE_OPEN or FILE_SAVE; EVENT_DIALOG follows, and tk_get(0, ...) has the path
        %asm {{
            ldx  #$c5
            jmp  swi
        }}
    }

    asmsub tk_default(uword code @AY, uword event @R0, uword shown @R1) -> bool @Pc, ubyte @A {
        ; -- the usual answer to an event, for a window without controls: draws what
        ;    "shown" lists (or nothing, with 0) for EVENT_REDRAW, moves the window for
        ;    EVENT_OPEN, and does nothing for the others.  code: what poll() returned;
        ;    event: its block.  System version 7 ("system = 7" in the block slateapp).
        %asm {{
            ldx  #$c6
            jmp  swi
        }}
    }

    asmsub tk_draw(uword window @AY, uword entry @R0) -> bool @Pc, ubyte @A {
        ; -- draws one entry of such a list again, over what is there.  System version 7.
        %asm {{
            ldx  #$c7
            jmp  swi
        }}
    }
}
