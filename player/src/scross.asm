; buzzz80 player startup for Southern Cross

BEEPER:      equ $85
BEEPER_MASK: equ $80
DISPLY:      equ $84
KEYBUF:      equ $86

        ORG $2000

start:
        xor a
        ld (cur_song),a
        call show_digit

        ld a,songcount
        cp 1
        jr nz,sc_menu

        ld a,1
        ld (cur_song),a
        call show_digit
        ld hl,(songlist + 2)
        call play_music
        xor a
        ld (cur_song),a

sc_menu:
        ld a,(cur_song)
        call show_digit
menu_wait:
        call get_key
        cp songcount+1
        jr nc,menu_wait

        ld (cur_song),a
        call show_digit

wait_release:
        call get_key
        cp $ff
        jr nz,wait_release

        ld a,(cur_song)
        add a,a
        ld hl,songlist
        ld e,a
        ld d,0
        add hl,de

        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a

        call play_music
        xor a
        ld (cur_song),a
        jr sc_menu

; ------------------------------------------------------------
; show_digit: displays A (0..15) on rightmost 7-seg digit (LD6)
; ------------------------------------------------------------
show_digit:
        push hl
        push de
        and $0f
        ld e,a
        ld d,0
        ld hl,seg_table
        add hl,de
        ld a,(hl)
        out (DISPLY),a
        ld a,$01
        out (BEEPER),a
        pop de
        pop hl
        ret

seg_table:
        db $3f,$06,$5b,$4f,$66,$6d,$7d,$07 ; 0..7
        db $7f,$6f,$77,$7c,$39,$5e,$79,$71 ; 8..F

; ------------------------------------------------------------
; get_key: reads Southern Cross keypad on port $86
; returns: A = 0..15 if hex key pressed, $FF otherwise
; preserves: BC, DE, HL
; ------------------------------------------------------------
get_key:
        in a,(KEYBUF)
        bit 5,a
        jr z,gk_none
        bit 4,a
        jr nz,gk_none
        and $0f
        ret
gk_none:
        ld a,$ff
        ret

cur_song:
        db 0
