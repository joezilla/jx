;========================================================
; JX Monitor - Command Processor
;========================================================
; Interactive monitor with hex dump, memory test, write,
; execute, load, memory info, and help commands.
;
; Commands:
;   help / ?           Show available commands
;   dump / d <addr>    Hex dump memory (16 bytes/line)
;   test / t [s e]     Destructive RAM test
;   write / w <a> <b>  Write bytes to memory
;   go / g <addr>      Execute code at address
;   in / i <port>      Read I/O port
;   out / o <p> <byte> Write I/O port
;   load / l <port>    Load Intel HEX via serial
;   mem / m            Show memory layout
;   cls                Clear screen
;   term / e           Terminal (SIO2 pass-through) [optional]
;   fw <port>          Firmware update via serial [optional]
;
; This module is INCLUDEd by bios.asm.
;========================================================

;========================================================
; Constants
;========================================================
CMDBUF_SIZE     EQU     64      ; Command buffer size
DUMP_LINES      EQU     8       ; Default lines to dump

;========================================================
; MONITOR - Main monitor entry point
;========================================================
MONITOR:
        LXI     SP,STACK_TOP    ; Reset stack each iteration
        LXI     H,MON_PROMPT
        CALL    PRINTS
        CALL    RDLINE

        ; Skip leading spaces
        LXI     H,CMDBUF
        CALL    SKIPSP
        MOV     A,M
        ORA     A
        JZ      MONITOR         ; Empty line

        SHLD    CMDPTR          ; Save command start
        CALL    FINDSP          ; Find end of command word

        ; Null-terminate command, save arg pointer
        MOV     A,M
        ORA     A
        JZ      MDISP
        MVI     M,0
        INX     H
        CALL    SKIPSP
MDISP:
        SHLD    ARGPTR

        ; Uppercase the command
        LHLD    CMDPTR
        CALL    STRTOUPPER

        ; --- Command dispatch ---
        LHLD    CMDPTR
        LXI     D,CMD_HELP
        CALL    STRCMP
        JZ      DO_HELP
        LHLD    CMDPTR
        LXI     D,CMD_QMARK
        CALL    STRCMP
        JZ      DO_HELP

        LHLD    CMDPTR
        LXI     D,CMD_DUMP
        CALL    STRCMP
        JZ      DO_DUMP
        LHLD    CMDPTR
        LXI     D,CMD_D
        CALL    STRCMP
        JZ      DO_DUMP

        LHLD    CMDPTR
        LXI     D,CMD_TEST
        CALL    STRCMP
        JZ      DO_TEST
        LHLD    CMDPTR
        LXI     D,CMD_T
        CALL    STRCMP
        JZ      DO_TEST

        LHLD    CMDPTR
        LXI     D,CMD_WRITE
        CALL    STRCMP
        JZ      DO_WRITE
        LHLD    CMDPTR
        LXI     D,CMD_W
        CALL    STRCMP
        JZ      DO_WRITE

        LHLD    CMDPTR
        LXI     D,CMD_GO
        CALL    STRCMP
        JZ      DO_GO
        LHLD    CMDPTR
        LXI     D,CMD_G
        CALL    STRCMP
        JZ      DO_GO

        LHLD    CMDPTR
        LXI     D,CMD_MEM
        CALL    STRCMP
        JZ      DO_MEM
        LHLD    CMDPTR
        LXI     D,CMD_M
        CALL    STRCMP
        JZ      DO_MEM

        LHLD    CMDPTR
        LXI     D,CMD_LOAD
        CALL    STRCMP
        JZ      DO_LOAD
        LHLD    CMDPTR
        LXI     D,CMD_L
        CALL    STRCMP
        JZ      DO_LOAD

        LHLD    CMDPTR
        LXI     D,CMD_CLS
        CALL    STRCMP
        JZ      DO_CLS

        LHLD    CMDPTR
        LXI     D,CMD_IN
        CALL    STRCMP
        JZ      DO_IN
        LHLD    CMDPTR
        LXI     D,CMD_I
        CALL    STRCMP
        JZ      DO_IN

        LHLD    CMDPTR
        LXI     D,CMD_OUT
        CALL    STRCMP
        JZ      DO_OUT
        LHLD    CMDPTR
        LXI     D,CMD_O
        CALL    STRCMP
        JZ      DO_OUT

        ; --- Optional module commands ---
        IF ENABLE_TERM
        LHLD    CMDPTR
        LXI     D,CMD_TERM
        CALL    STRCMP
        JZ      DO_TERM
        LHLD    CMDPTR
        LXI     D,CMD_E
        CALL    STRCMP
        JZ      DO_TERM
        ENDIF

        IF ENABLE_FWUPDATE
        LHLD    CMDPTR
        LXI     D,CMD_FW
        CALL    STRCMP
        JZ      DO_FW
        ENDIF

        IF ENABLE_DISKBOOT
        LHLD    CMDPTR
        LXI     D,CMD_BOOT
        CALL    STRCMP
        JZ      DO_BOOT
        LHLD    CMDPTR
        LXI     D,CMD_B
        CALL    STRCMP
        JZ      DO_BOOT
        ENDIF

        ; Unknown command
        LXI     H,MSG_UNK
        CALL    PRINTS
        LHLD    CMDPTR
        CALL    PRINTS
        CALL    PRCRLF
        JMP     MONITOR

;========================================================
; Command name strings
;========================================================
CMD_HELP:       DB      'HELP',0
CMD_QMARK:      DB      '?',0
CMD_DUMP:       DB      'DUMP',0
CMD_D:          DB      'D',0
CMD_TEST:       DB      'TEST',0
CMD_T:          DB      'T',0
CMD_WRITE:      DB      'WRITE',0
CMD_W:          DB      'W',0
CMD_GO:         DB      'GO',0
CMD_G:          DB      'G',0
CMD_MEM:        DB      'MEM',0
CMD_M:          DB      'M',0
CMD_LOAD:       DB      'LOAD',0
CMD_L:          DB      'L',0
CMD_CLS:        DB      'CLS',0
CMD_IN:         DB      'IN',0
CMD_I:          DB      'I',0
CMD_OUT:        DB      'OUT',0
CMD_O:          DB      'O',0

        IF ENABLE_TERM
CMD_TERM:       DB      'TERM',0
CMD_E:          DB      'E',0
        ENDIF

        IF ENABLE_FWUPDATE
CMD_FW:         DB      'FW',0
        ENDIF

        IF ENABLE_DISKBOOT
CMD_BOOT:       DB      'BOOT',0
CMD_B:          DB      'B',0
        ENDIF

;========================================================
; DO_HELP
;========================================================
DO_HELP:
        LXI     H,MSG_HELP
        CALL    PRINTS
        IF ENABLE_TERM
        LXI     H,MSG_HTRM
        CALL    PRINTS
        ENDIF
        IF ENABLE_FWUPDATE
        LXI     H,MSG_HFW
        CALL    PRINTS
        ENDIF
        IF ENABLE_DISKBOOT
        LXI     H,MSG_HBOOT
        CALL    PRINTS
        ENDIF
        LXI     H,MSG_HFTR
        CALL    PRINTS
        JMP     MONITOR

;========================================================
; DO_DUMP - Hex dump memory
;========================================================
; d <addr> [<end>]
;========================================================
DO_DUMP:
        LHLD    ARGPTR
        CALL    PRHX_IN
        JC      DMP_ERR

        ; Align start to 16-byte boundary
        ; PRHX_IN returned: DE = parsed addr, HL = string ptr
        XCHG                    ; HL = start addr, DE = string ptr
        MOV     A,L
        ANI     0F0H
        MOV     L,A
        SHLD    DMP_ADDR
        XCHG                    ; HL = string ptr (for end addr)

        ; Try to parse end address
        CALL    SKIPSP
        MOV     A,M
        ORA     A
        JZ      DMP_DEF

        CALL    PRHX_IN
        JC      DMP_DEF
        XCHG
        SHLD    DMP_END
        JMP     DMP_GO

DMP_DEF:
        ; Default: 8 lines (128 bytes)
        LHLD    DMP_ADDR
        LXI     D,127
        DAD     D
        SHLD    DMP_END

DMP_GO:
        LHLD    DMP_ADDR
DMP_LP:
        CALL    DMPLINE
        LXI     D,16
        DAD     D
        JC      DMP_FIN         ; Address wrapped past FFFFH
        SHLD    DMP_ADDR

        ; Compare current > end?
        XCHG                    ; DE = next addr
        LHLD    DMP_END         ; HL = end
        MOV     A,D
        CMP     H
        JC      DMP_NXT         ; next_H < end_H -> continue
        JNZ     DMP_FIN         ; next_H > end_H -> done
        MOV     A,E
        CMP     L
        JC      DMP_NXT         ; next_L < end_L -> continue
        JZ      DMP_NXT         ; next_L == end_L -> do one more
        JMP     DMP_FIN         ; next_L > end_L -> done
DMP_NXT:
        LHLD    DMP_ADDR
        JMP     DMP_LP
DMP_FIN:
        JMP     MONITOR

DMP_ERR:
        LXI     H,MSG_DERR
        CALL    PRINTS
        JMP     MONITOR

;========================================================
; DMPLINE - Dump one line of 16 hex bytes + ASCII
;========================================================
; Input: HL = start address
; Output: HL preserved
;========================================================
DMPLINE:
        PUSH    H

        ; Print address
        CALL    PRHEX16
        MVI     A,':'
        CALL    PUTCHAR
        MVI     A,' '
        CALL    PUTCHAR

        ; Hex bytes
        MVI     B,16
DMPH1:
        MOV     A,M
        CALL    PRHEX8
        MVI     A,' '
        CALL    PUTCHAR
        ; Extra space after byte 8
        MOV     A,B
        CPI     9
        JNZ     DMPH2
        MVI     A,' '
        CALL    PUTCHAR
DMPH2:
        INX     H
        DCR     B
        JNZ     DMPH1

        CALL    PRCRLF
        POP     H
        RET

;========================================================
; DO_TEST - Destructive RAM test
;========================================================
; t [<start> <end>]
;========================================================
DO_TEST:
        LHLD    ARGPTR
        MOV     A,M
        ORA     A
        JZ      TST_DEF

        CALL    PRHX_IN
        JC      TST_ERR
        XCHG
        SHLD    TST_SADR
        XCHG                    ; HL = string pointer for end addr

        CALL    SKIPSP
        CALL    PRHX_IN
        JC      TST_ERR
        XCHG
        SHLD    TST_EADR
        JMP     TST_RUN

TST_DEF:
        IF BIOS_BASE
        ; ROM-capable layout: test free RAM below monitor
        ; (after the mutable data segment when it sits low,
        ; else from just above Page Zero)
        IF DATA_HI
        LXI     H,0100H
        ELSE
        LXI     H,DATA_END
        ENDIF
        SHLD    TST_SADR
        LXI     H,BIOS_BASE-1
        SHLD    TST_EADR
        ELSE
        ; Load-at-zero: test free RAM above monitor
        LXI     H,CODE_END
        SHLD    TST_SADR
        LXI     H,STACK_TOP-1
        SHLD    TST_EADR
        ENDIF

TST_RUN:
        LXI     H,MSG_TSRT
        CALL    PRINTS
        LHLD    TST_SADR
        CALL    PRHEX16
        MVI     A,'-'
        CALL    PUTCHAR
        LHLD    TST_EADR
        CALL    PRHEX16
        CALL    PRCRLF

        LXI     H,0
        SHLD    TST_ECNT

        LHLD    TST_SADR
TST_LP:
        SHLD    TST_CADR

        MOV     A,M             ; Read original
        MOV     D,A             ; Save
        CMA                     ; Complement
        MOV     M,A             ; Write
        CMP     M               ; Verify
        JZ      TST_OK

        ; Error
        PUSH    H
        PUSH    D
        LHLD    TST_ECNT
        INX     H
        SHLD    TST_ECNT
        LXI     H,MSG_TFER
        CALL    PRINTS
        LHLD    TST_CADR
        CALL    PRHEX16
        CALL    PRCRLF
        POP     D
        POP     H

TST_OK:
        MOV     M,D             ; Restore original

        ; Progress dot every 4KB
        MOV     A,L
        ORA     A
        JNZ     TST_CHK
        MOV     A,H
        ANI     0FH
        JNZ     TST_CHK
        MVI     A,'.'
        CALL    PUTCHAR

TST_CHK:
        ; Check if done
        LHLD    TST_EADR
        XCHG                    ; DE = end
        LHLD    TST_CADR        ; HL = current
        MOV     A,H
        CMP     D
        JC      TST_NXT         ; H < D, continue
        JNZ     TST_FIN         ; H > D, done
        MOV     A,L
        CMP     E
        JC      TST_NXT         ; L < E, continue
        JMP     TST_FIN         ; L >= E, done

TST_NXT:
        LHLD    TST_CADR
        INX     H
        JMP     TST_LP

TST_FIN:
        CALL    PRCRLF
        LXI     H,MSG_TDNE
        CALL    PRINTS
        LHLD    TST_ECNT
        MOV     A,H
        ORA     L
        JNZ     TST_PE

        LXI     H,MSG_TNOE
        CALL    PRINTS
        JMP     MONITOR

TST_PE:
        LHLD    TST_ECNT
        CALL    PRDEC16
        LXI     H,MSG_TERP
        CALL    PRINTS
        JMP     MONITOR

TST_ERR:
        LXI     H,MSG_TERR
        CALL    PRINTS
        JMP     MONITOR

;========================================================
; DO_WRITE - Write bytes to memory
;========================================================
; w <addr> <byte> [<byte>...]
;========================================================
DO_WRITE:
        LHLD    ARGPTR
        CALL    PRHX_IN
        JC      WRT_ERR
        XCHG
        SHLD    WRT_ADDR
        XCHG                    ; HL = string pointer for parsing bytes

WRT_LP:
        CALL    SKIPSP
        MOV     A,M
        ORA     A
        JZ      WRT_OK
        CALL    PRHX_IN
        JC      WRT_OK
        MOV     A,E             ; Low byte of parsed value
        PUSH    H               ; Save parse position
        LHLD    WRT_ADDR
        MOV     M,A
        INX     H
        SHLD    WRT_ADDR
        POP     H
        JMP     WRT_LP

WRT_OK:
        JMP     MONITOR

WRT_ERR:
        LXI     H,MSG_WERR
        CALL    PRINTS
        JMP     MONITOR

;========================================================
; DO_GO - Execute code at address
;========================================================
; g <addr>
; Page zero JMP 0000H returns to monitor.
;========================================================
DO_GO:
        LHLD    ARGPTR
        CALL    PRHX_IN
        JC      GO_ERR
        XCHG                    ; HL = target address
        PCHL                    ; Jump to user code

GO_ERR:
        LXI     H,MSG_GERR
        CALL    PRINTS
        JMP     MONITOR

;========================================================
; DO_MEM - Show memory layout
;========================================================
DO_MEM:
        LXI     H,MSG_MLYT
        CALL    PRINTS

        LXI     H,MSG_MTOT
        CALL    PRINTS
        LHLD    DETECTED_MEM
        IF BIOS_BASE
        ; DETECTED_MEM = free-page count (0-256). KB = count/4.
        MOV     A,H
        ORA     A
        JZ      MEM_KB
        MVI     A,64            ; H<>0 means count=256 -> 64KB
        JMP     MEM_KP
MEM_KB:
        MOV     A,L
        RRC
        RRC
        ANI     03FH
        ELSE
        ; DETECTED_MEM = top-of-RAM address. KB = high byte/4.
        MOV     A,H
        ORA     A
        JNZ     MEM_KB
        MVI     A,64
        JMP     MEM_KP
MEM_KB:
        RRC
        RRC
        ANI     03FH
        ENDIF
MEM_KP:
        CALL    PRDEC8
        LXI     H,MSG_MKB
        CALL    PRINTS

        ; Free RAM range (computed from layout). The first span
        ; ends at whichever region comes next in the address
        ; space - the framebuffer when it sits below the ROM
        ; window (config.mk.rom: video CC00, ROM E000), else the
        ; ROM window itself. Running it all the way to
        ; BIOS_BASE-1 unconditionally would wrongly report the
        ; framebuffer as free RAM.
        LXI     H,MSG_MFRL
        CALL    PRINTS
        IF BIOS_BASE
        IF DATA_HI
        LXI     H,0100H
        ELSE
        LXI     H,DATA_END
        ENDIF
        CALL    PRHEX16
        MVI     A,'-'
        CALL    PUTCHAR
        IF DATA_HI
        IF DATA_BASE < FREE1_LIM
        LXI     H,DATA_BASE-1   ; data segment ends the span
        ELSE
        LXI     H,FREE1_LIM-1
        ENDIF
        ELSE
        LXI     H,FREE1_LIM-1
        ENDIF
        CALL    PRHEX16
        ELSE
        LXI     H,CODE_END
        CALL    PRHEX16
        MVI     A,'-'
        CALL    PUTCHAR
        LXI     H,MEMTOP-1
        CALL    PRHEX16
        ENDIF
        LXI     H,MSG_MFRR
        CALL    PRINTS

        IF VIDEO_BASE
        LXI     H,MSG_MVDL
        CALL    PRINTS
        LXI     H,VIDEO_BASE
        CALL    PRHEX16
        MVI     A,'-'
        CALL    PUTCHAR
        LXI     H,VIDEO_BASE+VIDEO_SIZE-1
        CALL    PRHEX16
        LXI     H,MSG_MVDR
        CALL    PRINTS
        ENDIF

        ; Monitor range
        LXI     H,MSG_MMNL
        CALL    PRINTS
        LXI     H,BIOS_BASE
        CALL    PRHEX16
        MVI     A,'-'
        CALL    PUTCHAR
        LXI     H,CODE_END-1
        CALL    PRHEX16
        CALL    PRCRLF

        ; Any further free-RAM spans - only relevant for the
        ; ROM-capable layout, where the monitor need not sit at
        ; the top of RAM. Spans start at the end of the region
        ; below them, never at CODE_END: the slack between
        ; CODE_END and the end of the ROM window is still ROM
        ; (and MEMPROBE rightly skips it).
        IF BIOS_BASE
        IF VIDEO_BASE
        IF VIDEO_BASE < BIOS_BASE
        IF VID_END < BIOS_BASE
        ; framebuffer below the ROM: report the gap between them
        ; (minus the data segment, when it sits at the start of it),
        ; but only if there is RAM there - many machines have none
        ; (e.g. an FDC+ rev C providing one block 0000H-CBFFH)
        IF DATA_BASE = VID_END
        LXI     H,DATA_END
        ELSE
        LXI     H,VID_END
        ENDIF
        CALL    RAMCHK
        JNZ     MEM_NOGAP
        LXI     H,MSG_MFRL
        CALL    PRINTS
        IF DATA_BASE = VID_END
        LXI     H,DATA_END
        ELSE
        LXI     H,VID_END
        ENDIF
        CALL    PRHEX16
        MVI     A,'-'
        CALL    PUTCHAR
        LXI     H,BIOS_BASE-1
        CALL    PRHEX16
        LXI     H,MSG_MFRR
        CALL    PRINTS
MEM_NOGAP:
        ENDIF
        IF ROM_END
        LXI     H,MSG_MFRL
        CALL    PRINTS
        LXI     H,ROM_END
        CALL    PRHEX16
        MVI     A,'-'
        CALL    PUTCHAR
        LXI     H,MEMTOP-1
        CALL    PRHEX16
        LXI     H,MSG_MFRR
        CALL    PRINTS
        ENDIF
        ELSE
        ; framebuffer above the ROM window
        IF ROM_END
        LXI     H,MSG_MFRL
        CALL    PRINTS
        LXI     H,ROM_END
        CALL    PRHEX16
        MVI     A,'-'
        CALL    PUTCHAR
        LXI     H,VIDEO_BASE-1
        CALL    PRHEX16
        LXI     H,MSG_MFRR
        CALL    PRINTS
        ENDIF
        ENDIF
        ELSE
        IF ROM_END
        LXI     H,MSG_MFRL
        CALL    PRINTS
        LXI     H,ROM_END
        CALL    PRHEX16
        MVI     A,'-'
        CALL    PUTCHAR
        LXI     H,MEMTOP-1
        CALL    PRHEX16
        LXI     H,MSG_MFRR
        CALL    PRINTS
        ENDIF
        ENDIF
        ENDIF

        JMP     MONITOR

;========================================================
; RAMCHK - Is the byte at HL RAM?
;========================================================
; Writes the complement, reads it back, restores the byte
; (the same test MEMPROBE uses).
; Input:  HL = address
; Output: Z set if RAM
; Destroys: A, B
;========================================================
RAMCHK:
        MOV     A,M
        MOV     B,A
        CMA
        MOV     M,A
        CMP     M
        MOV     M,B             ; Restore (no flags affected)
        RET

;========================================================
; DO_LOAD - Load Intel HEX via serial port
;========================================================
; l <port>   (1=console, 2=auxiliary)
;
; The selected port is recorded in LD_PORT; LDIN branches
; on it to one of two statically assembled polling loops.
; (It used to patch the IN operands in place, which cannot
; work when the monitor runs from ROM - see LDIN.)
;
; Register usage during record loop:
;   B  = running checksum
;   C  = remaining byte count
;   DE = destination memory address
;   HL = scratch (LD_BCNT increment)
;========================================================
DO_LOAD:
        LHLD    ARGPTR
        MOV     A,M
        ORA     A
        JZ      LD_USE          ; No argument

        CALL    PRHX_IN
        JC      LD_USE          ; Parse error

        ; E = port number (1 or 2)
        MOV     A,E
        CPI     1
        JZ      LD_P1
        CPI     2
        JZ      LD_P2
        JMP     LD_USE          ; Invalid port

        ; --- Port 1 (console) ---
LD_P1:
        XRA     A
        STA     LD_PORT         ; 0 = console
        JMP     LD_GO

        ; --- Port 2 (auxiliary) ---
LD_P2:
        CALL    SIO2_INIT
        MVI     A,1
        STA     LD_PORT         ; 1 = aux
        JMP     LD_GO

LD_USE:
        LXI     H,MSG_LUSE
        CALL    PRINTS
        JMP     MONITOR

        ;--- Start loading ---
LD_GO:
        LXI     H,MSG_LRDY
        CALL    PRINTS

        ; Initialize counters
        LXI     H,0
        SHLD    LD_BCNT
        SHLD    LD_ECNT

        ; --- Wait for ':' start of record ---
LD_WAIT:
        CALL    LDIN
        CPI     ':'
        JNZ     LD_WAIT

        ; --- Read byte count (LL) ---
        CALL    RDHEX
        MOV     C,A             ; C = byte count
        MOV     B,A             ; B = checksum (starts with LL)

        ; --- Read address high (AH) ---
        CALL    RDHEX
        MOV     D,A             ; D = addr high
        ADD     B
        MOV     B,A             ; Update checksum

        ; --- Read address low (AL) ---
        CALL    RDHEX
        MOV     E,A             ; E = addr low
        ADD     B
        MOV     B,A             ; Update checksum

        ; --- Read record type (TT) ---
        CALL    RDHEX
        PUSH    PSW             ; Save TT
        ADD     B
        MOV     B,A             ; Update checksum
        POP     PSW             ; Restore TT

        ; TT=01: end of file
        CPI     01H
        JZ      LD_EOF

        ; TT=00: data record
        CPI     00H
        JZ      LD_DATA

        ; Unknown type: skip remaining bytes (C data + 1 checksum)
LD_SKIP:
        CALL    RDHEX           ; Consume and discard
        DCR     C
        JNZ     LD_SKIP
        CALL    RDHEX           ; Consume checksum byte
        JMP     LD_WAIT

        ; --- Read data bytes ---
LD_DATA:
        MOV     A,C
        ORA     A
        JZ      LD_CHK          ; Zero-length record

LD_DLUP:
        PUSH    B               ; Save B=checksum, C=count
        PUSH    D               ; Save DE=dest address
        CALL    RDHEX           ; A = data byte
        POP     D               ; Restore DE
        POP     B               ; Restore B,C

        ; Store byte to memory
        STAX    D               ; [DE] = A
        INX     D               ; Advance destination

        ; Update checksum
        ADD     B
        MOV     B,A

        ; Increment LD_BCNT
        PUSH    H
        LHLD    LD_BCNT
        INX     H
        SHLD    LD_BCNT
        POP     H

        ; Loop
        DCR     C
        JNZ     LD_DLUP

        ; --- Verify checksum ---
LD_CHK:
        PUSH    B               ; Save checksum in B
        PUSH    D               ; Save DE (not needed but symmetric)
        CALL    RDHEX           ; Read checksum byte
        POP     D
        POP     B
        ADD     B               ; Sum should be 00
        JZ      LD_GOK          ; Good checksum

        ; Bad checksum
        PUSH    H
        LHLD    LD_ECNT
        INX     H
        SHLD    LD_ECNT
        POP     H

        ; Print 'X' if aux port (console is free)
        LDA     LD_PORT
        ORA     A
        JZ      LD_WAIT         ; Port 1: no output during transfer
        MVI     A,'X'
        CALL    PUTCHAR
        JMP     LD_WAIT

        ; Good record
LD_GOK:
        ; Print '.' if aux port
        LDA     LD_PORT
        ORA     A
        JZ      LD_WAIT         ; Port 1: no output
        MVI     A,'.'
        CALL    PUTCHAR
        JMP     LD_WAIT

        ; --- End of file ---
LD_EOF:
        ; Read and discard EOF checksum byte
        PUSH    B
        CALL    RDHEX
        POP     B

        ; Newline if we printed progress dots
        LDA     LD_PORT
        ORA     A
        JZ      LD_DONE
        CALL    PRCRLF

LD_DONE:
        ; Print "Loaded NNNN bytes, "
        LXI     H,MSG_LLDD
        CALL    PRINTS
        LHLD    LD_BCNT
        CALL    PRDEC16
        LXI     H,MSG_LBYT
        CALL    PRINTS

        ; Check error count
        LHLD    LD_ECNT
        MOV     A,H
        ORA     L
        JNZ     LD_PERR

        ; No errors
        LXI     H,MSG_TNOE
        CALL    PRINTS
        JMP     MONITOR

        ; Has errors
LD_PERR:
        LHLD    LD_ECNT
        CALL    PRDEC16
        LXI     H,MSG_TERP
        CALL    PRINTS
        JMP     MONITOR

;========================================================
; LDIN - Read one byte from selected serial port
;========================================================
; Input:  LD_PORT (0 = console, 1 = auxiliary), set by
;         DO_LOAD / DO_FW before the transfer starts.
; Returns: A = character (parity stripped)
; Destroys: A
;
; Two statically assembled polling loops rather than one
; loop whose IN operands get patched at runtime: the port
; addresses are assembly-time constants, and a patched copy
; would sit in the ROM image on a BIOS_BASE > 0 build, where
; the store is discarded. The unpatched template polled
; IN 0 / ANI 0, which never leaves the loop - the monitor
; hung with no exit but a reset.
;========================================================
LDIN:
        LDA     LD_PORT
        ORA     A
        JNZ     LDIN_AUX

        ; --- Port 1 (console) ---
LDIN_CON:
        IN      SIO_STATUS
        ANI     SIO_RX_MASK
        JZ      LDIN_CON
        IN      SIO_DATA
        ANI     7FH             ; Strip parity
        RET

        ; --- Port 2 (auxiliary) ---
LDIN_AUX:
        IN      SIO2_STATUS
        ANI     SIO2_RX_MASK
        JZ      LDIN_AUX
        IN      SIO2_DATA
        ANI     7FH             ; Strip parity
        RET

;========================================================
; RDHEX - Read 2 hex ASCII chars, return byte
;========================================================
; Reads two characters via LDIN, converts to binary byte.
; Returns: A = byte value
; Destroys: A
; Preserves: B, C, D, E (via push/pop)
;========================================================
RDHEX:
        PUSH    B               ; Preserve BC
        PUSH    D               ; Preserve DE

        ; Read high nibble
        CALL    LDIN
        CALL    HEXNIB
        RLC                     ; Shift left 4 bits
        RLC
        RLC
        RLC
        ANI     0F0H
        MOV     D,A             ; D = high nibble << 4

        ; Read low nibble
        CALL    LDIN
        CALL    HEXNIB
        ANI     0FH
        ORA     D               ; Combine: A = (high << 4) | low

        POP     D               ; Restore DE
        POP     B               ; Restore BC
        RET

;========================================================
; HEXNIB - Convert ASCII hex char to 0-15
;========================================================
; Input:  A = ASCII character ('0'-'9','A'-'F','a'-'f')
; Output: A = 0-15 (invalid chars return 0)
; Destroys: A
;========================================================
HEXNIB:
        CPI     '0'
        JC      HEXNB0          ; Below '0' -> 0
        CPI     '9'+1
        JC      HEXNBD          ; '0'-'9'
        CPI     'A'
        JC      HEXNB0          ; Between '9' and 'A'
        CPI     'F'+1
        JC      HEXNBA          ; 'A'-'F'
        CPI     'a'
        JC      HEXNB0          ; Between 'F' and 'a'
        CPI     'f'+1
        JC      HEXNBL          ; 'a'-'f'
HEXNB0:
        XRA     A               ; Invalid -> 0
        RET
HEXNBD:
        SUI     '0'             ; '0'-'9' -> 0-9
        RET
HEXNBA:
        SUI     'A'-10          ; 'A'-'F' -> 10-15
        RET
HEXNBL:
        SUI     'a'-10          ; 'a'-'f' -> 10-15
        RET

;========================================================
; DO_CLS - Clear screen
;========================================================
DO_CLS:
        ; ANSI escape: clear screen + home cursor
        MVI     A,1BH
        CALL    PUTCHAR
        MVI     A,'['
        CALL    PUTCHAR
        MVI     A,'2'
        CALL    PUTCHAR
        MVI     A,'J'
        CALL    PUTCHAR
        MVI     A,1BH
        CALL    PUTCHAR
        MVI     A,'['
        CALL    PUTCHAR
        MVI     A,'H'
        CALL    PUTCHAR
        IF VIDEO_BASE
        CALL    V_CLEAR         ; Clear, home and redraw cursor
        ENDIF
        JMP     MONITOR

;========================================================
; DO_IN - Read I/O port
;========================================================
; in <port>
;
; The 8080's IN takes the port as an immediate byte, so a
; runtime port number has to be written into the instruction
; itself. The instruction is built in IO_TRAMP, three bytes
; of the RAM variable segment, and CALLed - patching an IN
; in place would be a store into the ROM window on a
; BIOS_BASE > 0 build, silently discarded (and on a
; write-enabled EEPROM, a stray byte burned into live
; firmware).
;========================================================
DO_IN:
        LHLD    ARGPTR
        CALL    PRHX_IN
        JC      IN_ERR
        MVI     A,0DBH          ; IN opcode
        STA     IO_TRAMP
        MOV     A,E             ; Port number (low byte)
        STA     IO_TRAMP+1
        MVI     A,0C9H          ; RET
        STA     IO_TRAMP+2
        CALL    IO_TRAMP        ; A = port value
        CALL    PRHEX8
        CALL    PRCRLF
        JMP     MONITOR

IN_ERR:
        LXI     H,MSG_IERR
        CALL    PRINTS
        JMP     MONITOR

;========================================================
; DO_OUT - Write I/O port
;========================================================
; out <port> <byte>
;
; Builds "OUT <port> / RET" in IO_TRAMP and calls it, for
; the same reason as DO_IN above.
;========================================================
DO_OUT:
        LHLD    ARGPTR
        CALL    PRHX_IN
        JC      OUT_ERR
        MVI     A,0D3H          ; OUT opcode
        STA     IO_TRAMP
        MOV     A,E             ; Port number (low byte)
        STA     IO_TRAMP+1
        MVI     A,0C9H          ; RET
        STA     IO_TRAMP+2
        ; HL = string pointer past port number
        CALL    PRHX_IN         ; Parse byte value
        JC      OUT_ERR
        MOV     A,E             ; Byte value
        CALL    IO_TRAMP        ; Write A to port
        JMP     MONITOR

OUT_ERR:
        LXI     H,MSG_OERR
        CALL    PRINTS
        JMP     MONITOR

;========================================================
; RDLINE - Read line into CMDBUF
;========================================================
; Handles: CR (done), BS/DEL (backspace), printable chars.
; Null-terminates buffer. Echoes characters.
; Destroys: A, B, C, H, L
;========================================================
RDLINE:
        LXI     H,CMDBUF
        MVI     B,0             ; Count
RDLLP:
        CALL    GETCHAR
        MOV     C,A             ; Save char in C

        ; CR = done
        CPI     0DH
        JZ      RDLDN

        ; Ignore LF
        CPI     0AH
        JZ      RDLLP

        ; BS or DEL = backspace
        CPI     08H
        JZ      RDLBS
        CPI     7FH
        JZ      RDLBS

        ; Ignore non-printable
        CPI     20H
        JC      RDLLP

        ; Buffer full?
        MOV     A,B
        CPI     CMDBUF_SIZE-1
        JNC     RDLLP

        ; Store and echo
        MOV     M,C             ; Store character
        INX     H
        INR     B
        MOV     A,C
        CALL    PUTCHAR
        JMP     RDLLP

RDLBS:
        MOV     A,B
        ORA     A
        JZ      RDLLP           ; Nothing to delete
        DCR     B
        DCX     H
        MVI     A,08H
        CALL    PUTCHAR
        MVI     A,' '
        CALL    PUTCHAR
        MVI     A,08H
        CALL    PUTCHAR
        JMP     RDLLP

RDLDN:
        MVI     M,0             ; Null terminate
        CALL    PRCRLF
        RET

;========================================================
; PRHX_IN - Parse hex number from input string
;========================================================
; Input:  HL = pointer to string (updated past number)
; Output: DE = parsed value, HL = updated pointer
;         Carry set if no valid hex digits found
; Destroys: A, D, E
;========================================================
PRHX_IN:
        CALL    SKIPSP
        LXI     D,0             ; Result = 0
        MVI     C,0             ; Digit count

PHXLP:
        MOV     A,M
        ; Check 0-9
        CPI     '0'
        JC      PHXDN
        CPI     '9'+1
        JC      PHXDIG
        ; Check A-F
        CPI     'A'
        JC      PHXDN
        CPI     'F'+1
        JC      PHXAF
        ; Check a-f
        CPI     'a'
        JC      PHXDN
        CPI     'f'+1
        JC      PHXAF2
        JMP     PHXDN

PHXDIG:
        ; Digit 0-9
        SUI     '0'
        JMP     PHXADD

PHXAF:
        ; Letter A-F
        SUI     'A'-10
        JMP     PHXADD

PHXAF2:
        ; Letter a-f
        SUI     'a'-10

PHXADD:
        ; Shift DE left 4 bits and add nibble
        PUSH    PSW             ; Save nibble
        ; DE <<= 4
        MOV     A,D
        RLC
        RLC
        RLC
        RLC
        ANI     0F0H
        MOV     D,A
        MOV     A,E
        RLC
        RLC
        RLC
        RLC
        PUSH    PSW             ; Save shifted E
        ANI     0F0H
        MOV     E,A
        POP     PSW             ; Get shifted E bits
        ANI     0FH             ; High nibble of old E -> low nibble of D
        ORA     D
        MOV     D,A
        POP     PSW             ; Get nibble value
        ORA     E
        MOV     E,A

        INR     C               ; Count digit
        INX     H
        JMP     PHXLP

PHXDN:
        ; Check if we got any digits
        MOV     A,C
        ORA     A
        STC                     ; Set carry (error)
        RZ                      ; No digits -> return with carry
        ORA     A               ; Clear carry (success)
        RET

;========================================================
; SKIPSP - Skip spaces in string
;========================================================
; Input:  HL = string pointer
; Output: HL = first non-space character
;========================================================
SKIPSP:
        MOV     A,M
        CPI     ' '
        RNZ
        INX     H
        JMP     SKIPSP

;========================================================
; FINDSP - Find next space or null
;========================================================
; Input:  HL = string pointer
; Output: HL = space or null terminator
;========================================================
FINDSP:
        MOV     A,M
        ORA     A
        RZ                      ; Null = done
        CPI     ' '
        RZ                      ; Space = done
        INX     H
        JMP     FINDSP

;========================================================
; Monitor variables (CMDPTR, ARGPTR, DMP_ADDR, DMP_END,
; TST_SADR/EADR/CADR/ECNT, WRT_ADDR, LD_PORT/BCNT/ECNT,
; CMDBUF, IO_TRAMP) are declared in bios.asm's data segment,
; not here - see bios.asm's "Mutable Data Segment" section.
;========================================================

;========================================================
; Monitor messages
;========================================================
MON_PROMPT:     DB      '# ',0

MSG_HELP:
        DB      CR,LF
        DB      '  d <addr> [<end>]    Hex dump memory',CR,LF
        DB      '  t [<start> <end>]   RAM test (destructive)',CR,LF
        DB      '  w <addr> <bb> ..    Write bytes',CR,LF
        DB      '  g <addr>            Go (execute)',CR,LF
        DB      '  in <port>           Read I/O port',CR,LF
        DB      '  out <port> <byte>   Write I/O port',CR,LF
        DB      '  l <port>            Load Intel HEX (1=con, 2=aux)',CR,LF
        DB      '  m                   Memory info',CR,LF
        DB      '  cls                 Clear screen',CR,LF,0

        IF ENABLE_TERM
MSG_HTRM:
        DB      '  term / e            Terminal (SIO2 pass-through)',CR,LF,0
        ENDIF

        IF ENABLE_FWUPDATE
MSG_HFW:
        DB      '  fw <port>           Firmware update (1=con, 2=aux)',CR,LF,0
        ENDIF

        IF ENABLE_DISKBOOT
MSG_HBOOT:
        DB      '  b or boot           Boot from floppy drive 0',CR,LF,0
        ENDIF

MSG_HFTR:
        DB      CR,LF
        DB      'Addresses and bytes are hex.',CR,LF,0

MSG_UNK:        DB      '? ',0
MSG_DERR:       DB      'Usage: d <addr> [<end>]',CR,LF,0
MSG_TERR:       DB      'Usage: t [<start> <end>]',CR,LF,0
MSG_WERR:       DB      'Usage: w <addr> <byte> ...',CR,LF,0
MSG_GERR:       DB      'Usage: g <addr>',CR,LF,0
MSG_IERR:       DB      'Usage: in <port>',CR,LF,0
MSG_OERR:       DB      'Usage: out <port> <byte>',CR,LF,0
MSG_LUSE:       DB      'Usage: l <port> (1=con, 2=aux)',CR,LF,0
MSG_LRDY:       DB      'Send Intel HEX data...',CR,LF,0
MSG_LLDD:       DB      'Loaded ',0

        IF ENABLE_FWUPDATE
MSG_FWUSE:      DB      'Usage: fw <port> (1=con, 2=aux)',CR,LF,0
MSG_FWWARN:     DB      'Firmware Update - this can overwrite the running EEPROM.',CR,LF,0
MSG_FWERR:      DB      'Upload rejected (bad checksum or out-of-range address).',CR,LF,0
MSG_FWGAP:      DB      'Image does not start at BIOS_BASE - rejected.',CR,LF,0
MSG_FWSUM:      DB      'Range: ',0
MSG_FWCKS:      DB      'Checksum: ',0
MSG_FWEPW:      DB      'Warning: first byte is not a JMP opcode - may not be a valid image.',CR,LF,0
MSG_FWCONF:     DB      'Write to EEPROM? This overwrites the running firmware. (y/n): ',0
MSG_FWABT:      DB      'Aborted - nothing written.',CR,LF,0
        ENDIF
MSG_LBYT:       DB      ' bytes, ',0

MSG_TSRT:       DB      'Testing ',0
MSG_TFER:       DB      'FAIL at ',0
MSG_TDNE:       DB      'Test complete: ',0
MSG_TNOE:       DB      'no errors.',CR,LF,0
MSG_TERP:       DB      ' error(s).',CR,LF,0

MSG_MLYT:       DB      CR,LF,'Memory Layout:',CR,LF,0
MSG_MTOT:       DB      '  Total: ',0
MSG_MKB:        DB      'KB',CR,LF,0
MSG_MFRL:       DB      '  Free:  ',0
MSG_MFRR:       DB      '  (RAM)',CR,LF,0
        IF VIDEO_BASE
MSG_MVDL:       DB      '  Video: ',0
MSG_MVDR:       DB      '  (VDM-1)',CR,LF,0
        ENDIF
MSG_MMNL:       DB      '  Monitor: ',0

;========================================================
; End of monitor.asm
;========================================================
