; buzzz80 player startup for ZX Spectrum

BEEPER: equ $fe
ORG     $8000

start:
        call print_message

        di
        ld hl,music_data
        call play_music
        ei
        ret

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
