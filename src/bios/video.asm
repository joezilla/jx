;========================================================
; JX Monitor - VDM-1 Video Framebuffer Driver
;========================================================
; Memory-mapped character display driver for the
; Processor Technology VDM-1.
;
; 64 columns x 16 rows = 1024 bytes at VIDEO_BASE.
; Pure memory-mapped framebuffer (write ASCII bytes
; directly). No hardware scrolling - software scroll.
;
; Handles printable characters (wrap at column 64), CR,
; LF, BS, TAB (every 8 columns), a block cursor (bit 7 =
; inverse video on the cursor cell), and both the VT52/H19
; and the Lear Siegler ADM-3A control sets:
;
;   ESC Y row+32 col+32   Cursor to row, col (VT52)
;   ESC = row+32 col+32   Cursor to row, col (ADM-3A)
;   ESC H                 Home
;   ESC E                 Clear screen and home
;   ESC J                 Erase to end of screen
;   ESC K                 Erase to end of line
;   ^Z (1AH)              Clear screen and home (ADM-3A)
;   ^K (0BH)              Cursor up, none past the top
;   ^L (0CH)              Cursor right, non-destructive
;                         (wraps and scrolls like a char)
;   ^^ (1EH)              Home (ADM-3A)
;
; The two sets don't overlap, so both are always active.
; Other ESC x pairs are swallowed. A row past the bottom
; goes to the last row; a column past the right edge
; leaves the cursor at column 0 of the addressed row, so
; nothing is ever written outside the framebuffer.
;
; The cursor is kept as a framebuffer pointer (V_PTR)
; rather than a row/column pair: column = L AND 3FH,
; CR = L AND 0C0H, LF = +64. This relies on the VDM-1's
; fixed geometry: VIDEO_COLS must be 64 and VIDEO_BASE
; must be 64-byte aligned (a VDM-1 always sits on a 1K
; boundary).
;
; Ported from the lifeboat-vdm Lifeboat CP/M USER AREA
; driver.
;
; The video base address is configurable via VIDEO_BASE.
; Set VIDEO_BASE=0 to disable video support entirely.
;
; This module is INCLUDEd by bios.asm.
;========================================================

;--------------------------------------------------------
; Video Configuration Defaults
; These can be overridden via assembler -d flags.
;--------------------------------------------------------
        IFNDEF VIDEO_BASE
VIDEO_BASE      EQU     0C000H  ; VDM-1 default
        ENDIF

        IFNDEF VIDEO_CTRL
VIDEO_CTRL      EQU     0C8H    ; VDM-1 control port
        ENDIF

        IFNDEF VIDEO_COLS
VIDEO_COLS      EQU     64      ; VDM-1: 64 columns
        ENDIF

        IFNDEF VIDEO_ROWS
VIDEO_ROWS      EQU     16      ; VDM-1: 16 rows
        ENDIF

; Derived constants
VIDEO_SIZE      EQU     VIDEO_COLS * VIDEO_ROWS
; Page just past the framebuffer. Only ever compared for
; equality, so a framebuffer ending at FFFFH (page wraps
; to 00H) still works.
VIDEO_EPG       EQU     (VIDEO_BASE / 256 + VIDEO_SIZE / 256) AND 0FFH

; Escape states held in V_ESC (0 = none)
VES_ESC         EQU     1BH     ; ESC seen
VES_ROW         EQU     'Y'     ; ESC Y seen: row byte next
VES_COL         EQU     'Z'     ; Row seen: column byte next

;========================================================
; Video state variables
;========================================================
; This file is INCLUDEd both by bios.asm (which, when
; BIOS_BASE > 0, relocates all mutable state to a separate
; RAM data segment - see bios.asm's "Mutable Data Segment")
; and directly by the standalone BASIC builds (which have no
; such split). Callers that declare these variables
; themselves elsewhere define VIDEO_VARS_EXTERNAL first.
; V_INIT sets both, so neither needs an initial value.
;========================================================
        IFNDEF VIDEO_VARS_EXTERNAL
V_PTR:          DW      VIDEO_BASE      ; Cursor cell address
V_ESC:          DB      0               ; Escape state
        ENDIF

;========================================================
; V_INIT - Initialize video display
;========================================================
; Resets the VDM-1 control register (no scroll offset),
; clears the screen, homes the cursor and clears any
; pending escape sequence.
; Destroys: A, H, L
;========================================================
V_INIT:
        IF VIDEO_BASE
        XRA     A
        OUT     VIDEO_CTRL      ; Initialize VDM-1 control register
        ENDIF
        ; Fall through into V_CLEAR

;========================================================
; V_CLEAR - Clear screen and home the cursor
;========================================================
; Fills the framebuffer with spaces, homes the cursor
; (and draws it), and clears any pending escape sequence.
; Destroys: A, H, L
;========================================================
V_CLEAR:
        IF VIDEO_BASE
        XRA     A
        STA     V_ESC
        LXI     H,VIDEO_BASE
        JMP     VEOS            ; Erase all, cursor at home
        ELSE
        RET
        ENDIF

;========================================================
; V_PUTCH - Write character at cursor, advance cursor
;========================================================
; Input:  A = character (bit 7 is ignored)
; Handles: printable characters, CR, LF, BS, TAB and the
;          VT52 and ADM-3A codes listed in the header.
; Destroys: A, B, C, D, E, H, L
;========================================================
V_PUTCH:
        IF VIDEO_BASE
        ANI     7FH             ; Strip parity / inverse bit
        MOV     C,A             ; C = character
        LHLD    V_PTR           ; HL = cursor cell
        MOV     A,M             ; Remove the cursor
        ANI     7FH
        MOV     M,A
        LXI     D,V_ESC         ; Get escape state
        LDAX    D               ; and reset it to 0
        MOV     B,A
        XRA     A
        STAX    D
        ORA     B
        JNZ     VESCS           ; Inside an escape sequence
        MOV     A,C
        CPI     1BH             ; ESC
        JZ      VSETS           ; Start of escape sequence
        CPI     0DH             ; CR
        JZ      VCR
        CPI     0AH             ; LF
        JZ      VLF
        CPI     08H             ; BS
        JZ      VBS
        CPI     09H             ; TAB
        JZ      VTAB
        CPI     1AH             ; ^Z
        JZ      VCLS
        CPI     0BH             ; ^K
        JZ      VUP
        CPI     0CH             ; ^L
        JZ      VADV            ; Advance without writing
        CPI     1EH             ; ^^
        JZ      VHOME
        CPI     ' '
        JC      VDONE           ; Ignore other control chars
        MOV     M,A             ; Store printable char
VADV:
        INX     H               ; Advance cursor
        MOV     A,L
        ANI     VIDEO_COLS-1
        JNZ     VDONE           ; Still on the same line
        JMP     VCHK            ; Wrapped: check the bottom

VTAB:
        MOV     A,L             ; Move to column 8n+7
        ORI     07H
        MOV     L,A
        JMP     VADV            ; and advance one

VCR:
        MOV     A,L             ; Column 0
        ANI     0FFH-(VIDEO_COLS-1)
        MOV     L,A
        JMP     VDONE

VBS:
        MOV     A,L             ; Left one, no erase
        ANI     VIDEO_COLS-1
        JZ      VDONE           ; Already at column 0
        DCX     H
        JMP     VDONE

VUP:
        LXI     D,0-VIDEO_COLS  ; Up one line
        DAD     D
        MOV     A,H             ; Above the framebuffer?
        CPI     VIDEO_BASE / 256
        JNC     VDONE           ; No
        LXI     D,VIDEO_COLS    ; Top row: stay put
        DAD     D
        JMP     VDONE

;--------------------------------------------------------
; VESCS - Next byte of an escape sequence
;--------------------------------------------------------
; A = escape state (VES_ESC, VES_ROW or VES_COL),
; C = character, HL = cursor cell.
;--------------------------------------------------------
VESCS:
        CPI     VES_ROW
        JZ      VROW
        JNC     VCOL            ; VES_COL
        MOV     A,C             ; Char after ESC
        CPI     '='             ; ADM-3A cursor address:
        JNZ     VESC1           ; same as ESC Y
        MVI     A,'Y'
VESC1:
        CPI     'Y'
        JZ      VSETS           ; Cursor address follows
        CPI     'H'
        JZ      VHOME
        CPI     'E'
        JZ      VCLS
        CPI     'J'
        JZ      VEOS
        CPI     'K'
        JNZ     VDONE           ; Ignore the rest
        PUSH    H               ; Erase to end of line
VEOL:
        MVI     M,' '
        INX     H
        MOV     A,L
        ANI     VIDEO_COLS-1
        JNZ     VEOL
        POP     H
        JMP     VDONE

VROW:
        MOV     A,C             ; Row + 32
        SUI     ' '
        CPI     VIDEO_ROWS
        JC      VROW1
        MVI     A,VIDEO_ROWS-1  ; Off screen: last row
VROW1:
        MOV     L,A             ; HL = VIDEO_BASE + row*64
        MVI     H,0
        DAD     H               ; *2
        DAD     H               ; *4
        DAD     H               ; *8
        DAD     H               ; *16
        DAD     H               ; *32
        DAD     H               ; *64
        LXI     D,VIDEO_BASE
        DAD     D
        MVI     A,VES_COL       ; Column comes next
VSETS:
        STA     V_ESC           ; Set escape state
        JMP     VDONE

VCOL:
        MOV     A,C             ; Column + 32
        SUI     ' '
        CPI     VIDEO_COLS
        JNC     VDONE           ; Off screen: stay at column 0
        ORA     L               ; HL is at column 0 of the row
        MOV     L,A
        JMP     VDONE

VHOME:
        LXI     H,VIDEO_BASE
        JMP     VDONE

VLF:
        LXI     D,VIDEO_COLS    ; Down one line
        DAD     D
VCHK:
        MOV     A,H             ; Past the bottom?
        SUI     VIDEO_BASE / 256
        CPI     VIDEO_SIZE / 256
        JC      VDONE           ; No
        PUSH    H               ; Save new cursor
        CALL    V_SCROLL
        POP     H
        LXI     D,0-VIDEO_COLS  ; Cursor back up one line
        DAD     D
        JMP     VDONE

VCLS:
        LXI     H,VIDEO_BASE    ; Home, then erase all
VEOS:
        PUSH    H               ; Erase to end of screen
        CALL    VFILL
        POP     H
VDONE:
        MOV     A,M             ; Show the cursor
        ORI     80H
        MOV     M,A
        SHLD    V_PTR
        ENDIF
        RET

;========================================================
; V_SCROLL - Scroll screen up one line
;========================================================
; Copies rows 1..15 to rows 0..14, clears the last row.
; Does not move or redraw the cursor (V_PUTCH removes it
; before scrolling, so no inverse cell is copied).
; Destroys: A, D, E, H, L
;========================================================
V_SCROLL:
        IF VIDEO_BASE
        LXI     H,VIDEO_BASE+VIDEO_COLS ; Source (row 1)
        LXI     D,VIDEO_BASE            ; Destination (row 0)
VSCL1:
        MOV     A,M
        STAX    D
        INX     H
        INX     D
        MOV     A,H
        CPI     VIDEO_EPG
        JNZ     VSCL1
        XCHG                    ; HL = start of last row
        ENDIF
        ; Fall through into VFILL

;--------------------------------------------------------
; VFILL - Fill with spaces from HL to end of screen
;--------------------------------------------------------
; Destroys: A, H, L
;--------------------------------------------------------
VFILL:
        IF VIDEO_BASE
        MVI     M,' '
        INX     H
        MOV     A,H
        CPI     VIDEO_EPG
        JNZ     VFILL
        ENDIF
        RET

;========================================================
; End of video.asm
;========================================================
