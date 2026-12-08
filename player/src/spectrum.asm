; buzzz80 player startup for ZX Spectrum

BEEPER:      equ $fe
BEEPER_MASK: equ $ff

        ORG $8000

start:
        call print_message

        ld   a,songcount
        cp   a,1
        jp   nz,menu

        ld   hl,(songlist + 2)
        call play_music

        jp   menu
; -------------------------------------------------------------------
; get_key
; single scan of the keyboard matrix for one hexadecimal key (0-9, a-f).
;
; returns:  a = 0..15  if a digit or a-f key is pressed
;           a = $ff    if no hexadecimal key is pressed
; saves:    f, b, c, d, e, h, l   (all registers except a)
; note:     keys active-low, hence cpl.
;           digit rows have priority over letter rows.
; -------------------------------------------------------------------
get_key:
        push bc
        push de
        push hl
        push af                 ; save f (saved a discarded on restore)

        ld   bc,$f7fe           ; row: 1 2 3 4 5
        in   a,(c)
        cpl                     ; 1 = pressed
        and  $1f                ; only the 5 key bits
        ld   hl,row_1to5
        call gk_scan
        cp   $ff
        jr   nz,gk_restore

        ld   bc,$effe           ; row: 0 9 8 7 6
        in   a,(c)
        cpl
        and  $1f
        ld   hl,row_0to6
        call gk_scan
        cp   $ff
        jr   nz,gk_restore

        ld   bc,$fbfe           ; row: Q W E R T
        in   a,(c)
        cpl
        and  $1f
        ld   hl,row_qwert
        call gk_scan
        cp   $ff
        jr   nz,gk_restore

        ld   bc,$fdfe           ; row: A S D F G
        in   a,(c)
        cpl
        and  $1f
        ld   hl,row_asdfg
        call gk_scan
        cp   $ff
        jr   nz,gk_restore

        ld   bc,$fefe           ; row: Caps Shift, Z, X, C, V
        in   a,(c)
        cpl
        and  $1f
        ld   hl,row_zxcvb
        call gk_scan
        cp   $ff
        jr   nz,gk_restore

        ld   bc,$7ffe           ; row: Space, Symbol Shift, M, N, B
        in   a,(c)
        cpl
        and  $1f
        ld   hl,row_space_b
        call gk_scan

        jr   gk_restore

; --- a = key bitmask, hl -> values in key-bit order ------------------
gk_scan:
        ld   e,5                ; counter in e, not b (b is port high byte)
gk_loop:
        rra                     ; bit0 -> carry
        jr   nc,gk_next
        push af                 ; keep remaining key bits while looking up key
        ld   a,(hl)
        cp   $ff
        jr   z,gk_skip_key      ; pressed key is not a hexadecimal digit
        ld   d,a
        pop  af
        ld   a,d
        ret
gk_skip_key:
        pop  af
gk_next:
        inc  hl                 ; next digit of the row
        dec  e
        jr   nz,gk_loop
        ld   a,$ff              ; no key
        ret

gk_restore:
        ld   l,a                ; stash result (hl already saved on stack)
        pop  af                 ; restore flags; a = caller's a (discarded)
        ld   a,l                ; result -> a
        pop  hl                 ; restore caller hl
        pop  de                 ; restore caller de
        pop  bc                 ; restore caller bc
        ret

; --- key lookup values in key-bit order; $ff means unsupported -------
row_1to5:
        db 1,2,3,4,5
row_0to6:
        db 0,9,8,7,6
row_qwert:
        db $ff,$ff,14,$ff,$ff   ; E -> 14
row_asdfg:
        db 10,$ff,13,15,$ff     ; A,D,F -> 10,13,15
row_zxcvb:
        db $ff,$ff,$ff,12,$ff    ; C -> 12
row_space_b:
        db $ff,$ff,$ff,$ff,11   ; B -> 11

; ---------------------------------------------------------------------
; print_message
; ---------------------------------------------------------------------
print_message:
        ld hl,message
message_loop:
        ld a,(hl)
        or a
        ret z
        call print_char
        inc hl
        jr message_loop

; Draw one printable ASCII character at the current text position.
; A = character code. Uses the Spectrum ROM character bitmap, but no ROM calls.
print_char:
        push hl                 ; preserve the string pointer
        cp 10                   ; LF: advance to the next text row
        jr z,print_line_feed
        cp 13                   ; CR: return to column zero
        jr z,print_carriage_return

        sub 32                  ; character set starts with space
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl                ; HL = (character - 32) * 8
        ld de,$3d00              ; Spectrum character bitmap table
        add hl,de

        ; Bitmap address for the first scanline of (screen_row, screen_column).
        ld a,(screen_row)
        and $18
        add a,$40
        ld d,a
        ld a,(screen_row)
        and 7
        add a,a
        add a,a
        add a,a
        add a,a
        add a,a                  ; low byte = (row & 7) * 32
        ld e,a
        ld a,(screen_column)
        add a,e
        ld e,a
        ld b,8
print_char_row:
        ld a,(hl)
        ld (de),a
        inc hl
        inc d                    ; next scanline is 256 bytes later
        djnz print_char_row

        ; Attribute address = $5800 + row * 32 + column.
        ld a,(screen_row)
        and 7
        add a,a
        add a,a
        add a,a
        add a,a
        add a,a
        ld e,a
        ld a,(screen_column)
        add a,e
        ld e,a
        ld a,(screen_row)
        rrca
        rrca
        rrca
        and 3
        add a,$58
        ld d,a
        ld a,7                   ; white ink on black paper
        ld (de),a
        ld a,(screen_column)
        inc a
        ld (screen_column),a
        jr print_char_done

print_carriage_return:
        xor a
        ld (screen_column),a
        jr print_char_done

print_line_feed:
        xor a
        ld (screen_column),a
        ld a,(screen_row)
        inc a
        cp 24
        jr c,print_store_row
        xor a                    ; wrap to the top after the last screen row
print_store_row:
        ld (screen_row),a

print_char_done:
        pop hl
        ret

screen_row:
        db 0
screen_column:
        db 0
