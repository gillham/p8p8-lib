; What the compiler knows of the build, as constants: p8c gives them their values before
; anything is folded, so that code can be left in or out by them.  (With another
; compiler they are what is written here.)

p8c_build {
    %option ignore_unused

    ; the program has code in overlays: %overlay, on a machine that has them, and not
    ; -nooverlays
    const bool OVERLAYS = false
}
