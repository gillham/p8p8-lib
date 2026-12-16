; The Picocomputer 6502's clock (the machine's manual, "API": Time).
;
;   if rp6502_time.now() {
;       txt.print_uw(rp6502_time.year) ... month (1-12), day, hour, minute, second,
;       weekday (0: Sunday), yearday (0-365)
;   }
;   long seconds = rp6502_time.seconds()        ; since 1970-01-01 00:00 UTC, until 2038
;
; now() is the local time, in the machine's time zone (a setting of its monitor);
; now_utc() the same in UTC.  The clock is the host's: set by the network or by hand.

%import syslib

rp6502_time {
    %option no_symbol_prefixing, ignore_unused

    uword year
    ubyte month
    ubyte day
    ubyte hour
    ubyte minute
    ubyte second
    ubyte weekday
    uword yearday
    bool daylight               ; daylight saving time is on

    ubyte[18] fields

    sub now() -> bool {
        return broken_down(rp6502.OP_LOCALTIME)
    }

    sub now_utc() -> bool {
        return broken_down(rp6502.OP_GMTIME)
    }

    ; The time is left on the system's stack by the first call and taken from there
    ; by the second, which leaves nine words: seconds, minutes, hours, day, month from
    ; 0, years since 1900, day of the week, day of the year, daylight saving.
    sub broken_down(ubyte operation) -> bool {
        if rp6502.api(rp6502.OP_TIME_GET) < 0 {
            rp6502.drop()
            return false
        }
        if rp6502.api(operation) < 0 {
            rp6502.drop()
            return false
        }
        rp6502.pull_bytes(&fields, 18)
        rp6502.drop()
        second = fields[0]
        minute = fields[2]
        hour = fields[4]
        day = fields[6]
        month = fields[8] + 1
        year = mkword(fields[11], fields[10]) + 1900
        weekday = fields[12]
        yearday = mkword(fields[15], fields[14])
        daylight = fields[17] & $80 == 0 and (fields[16] | fields[17]) != 0
        return true
    }

    ; seconds since the start of 1970, UTC (0 when the clock cannot say)
    sub seconds() -> long {
        ubyte[8] wide
        if rp6502.api(rp6502.OP_TIME_GET) < 0 {
            rp6502.drop()
            return 0
        }
        rp6502.pull_bytes(&wide, 8)
        rp6502.drop()
        return mklong(wide[3], wide[2], wide[1], wide[0])
    }
}
