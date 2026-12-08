; ZX Spectrum / Southern Cross player, 3.5 MHz, timing only (no interrupts)

PITCH_MASK:    equ $3f   ; bits 0-5 of note: pitch
SET_DELAY:     equ $80   ; music data: SET_DELAY + 0..124
MUSIC_STAC:    equ $fd   ; music data: set staccato_len, value byte follows
MUSIC_LOOP:    equ $fe   ; music data: loop, parameter byte follows
MUSIC_END:     equ $ff   ; music data: end mark
LOOP_INACTIVE: equ $ff   ; loop_counter value: no active loop

STAC_BIT:      equ 6     ; bit 6 of note: staccato flag
                         ; bit 7 of note: clear (music commands)
stac0:         equ 0
stac1:         equ 1 << STAC_BIT
rest:          equ 0     ; pitch value for pause

; ------------------------------------------------------------
; menu
; ------------------------------------------------------------
menu:
        call get_key
        cp songcount+1
        jr nc,menu

        add a,a

        ld hl, songlist
        ld e,a
        ld d,0
        add hl,de

        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a

        call play_music
        jr menu

; ------------------------------------------------------------
; play_music
; in:  hl = music data
;      $00..$7f : note, played for global_delay * 10 ms
;      $80..$fc : set global_delay to value & $7f
;      $fd, n   : set staccato_len to n (10 ms units)
;      $fe, n   : loop; the body is played (high nibble + 2)
;                 times and is (low nibble + 1) bytes long
;                 loops can't nest
;      $ff      : end
; uses af, bc, de, hl
; ------------------------------------------------------------
play_music:
        ld a,LOOP_INACTIVE
        ld (loop_counter),a

play_music_next:
        call get_key
        cp -1
        ret nz

        ld a,(hl)
        inc hl
        cp MUSIC_END
        ret z
        cp MUSIC_LOOP
        jr z,play_music_loop
        cp MUSIC_STAC
        jr z,play_music_stac
        bit 7,a
        jr z,play_music_note
        and $7f
        ld (global_delay),a
        jr play_music_next

play_music_note:
        push hl                 ; keep data pointer
        ld hl,global_delay
        ld b,(hl)               ; b = duration, a = note
        call play_note          ; blocks for the whole duration
        pop hl
        jr play_music_next

play_music_stac:
        ld a,(hl)               ; a = new staccato length
        inc hl
        ld (staccato_len),a
        jr play_music_next

play_music_loop:
        ld c,(hl)               ; c = loop parameter
        inc hl
        ld a,(loop_counter)
        cp LOOP_INACTIVE
        jr nz,play_music_active

        ld a,c                  ; start loop
        rrca
        rrca
        rrca
        rrca
        and $0f
        add a,2                 ; total passes: 2..17

play_music_active:
        dec a                   ; one pass finished
        jr z,play_music_done
        ld (loop_counter),a

        ld a,c
        and $0f
        add a,3                 ; skip $fe and n, offset 0 = 1 byte
        ld e,a                  ; (add also cleared carry)
        ld d,0
        sbc hl,de
        jr play_music_next

play_music_done:
        ld a,LOOP_INACTIVE
        ld (loop_counter),a
        jr play_music_next

; ------------------------------------------------------------
; play_note
; in:  a = note: pitch (0 = rest, 1..63 = A2..B7) + stac0/stac1
;      b = duration (10 ms units)
; stac1: the last (staccato_len) units of the duration are silent
; uses af, bc, de, hl
; ------------------------------------------------------------
play_note:
        ld c,a
        and PITCH_MASK          ; a = pitch
        bit STAC_BIT,c
        jr z,play_note_run      ; no staccato
        ld c,a
        ld hl,staccato_len
        ld a,b
        sub (hl)
        jr c,play_note_silent   ; too short: all silent
        jr z,play_note_silent
        ld b,a
        ld a,c
        call play_note_run      ; sound: duration - staccato_len
        ld a,(staccato_len)     ; then silence
        ld b,a
play_note_silent:
        ld a,rest

play_note_run:                  ; one continuous tone of b units
        ld (pitch_value),a
        ld a,b
        or a
        ret z                   ; nothing to play

        ld a,(pitch_value)
        ld e,a
        ld d,0

        ld hl,outer_count_table
        add hl,de
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)               ; de = half periods per unit, 8.8

        ld hl,0
        xor a
play_note_mul:                  ; a:hl = de * b
        add hl,de
        adc a,0
        djnz play_note_mul

        inc h                   ; add 1.0, then clear bit 0:
        jr nz,play_note_round   ; round a:h to nearest even number
        inc a
play_note_round:
        ld l,h
        ld h,a
        res 0,l
        ld a,h
        or l
        jr nz,play_note_count
        ld l,2                  ; at least one full period
play_note_count:
        ld (outer_loop_count),hl

        ld a,(pitch_value)
        ld e,a
        ld d,0
        ld hl,inner_delay_table
        add hl,de
        add hl,de               ; word entries
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a                  ; hl = fine * 2048 + count

        ld c,h
        ld a,h
        and 7
        ld h,a
        ld (inner_delay_count),hl

        ld a,c
        rrca
        rrca
        rrca
        and $1f
        ld c,a                  ; c = fine, 0..23 T

        and 3                   ; fine & 3: 1 T steps
        ld l,a
        add a,a
        add a,a
        add a,l                 ; * 5 bytes per variant
        ld l,a
        ld h,0
        ld de,play_fine_var
        add hl,de
        ld (fine_var_ptr),hl

        ld a,c                  ; fine / 4: number of nops
        rrca
        rrca
        and 7
        neg
        add a,5                 ; skip 5 - n nops
        ld l,a
        ld h,0
        ld de,play_fine_sled
        add hl,de
        ld (fine_sled_ptr),hl

        ld a,(pitch_value)
        or a
        jr z,play_note_set_xor  ; a = 0
        ld a,BEEPER_MASK
play_note_set_xor:
        ld (buzzer_xor),a

        call play_tick
        ret

; ------------------------------------------------------------
; play_tick
; half period = 188 + 24 * inner_delay_count + fine T-states
; fine delay is selected by fine_sled_ptr and fine_var_ptr
; outer_loop_count = number of half periods, must be even
; uses af, bc, hl
; ------------------------------------------------------------
play_tick:
        xor a
        ld (actual_buzzer),a

play_tick_outer:                ;                          T
        ld a,(actual_buzzer)    ;                         13
        out (BEEPER),a          ;                         11
        ld hl,buzzer_xor        ;                         10
        xor (hl)                ;                          7
        ld (actual_buzzer),a    ;                         13
        ld bc,(inner_delay_count) ; working copy          20

play_tick_inner:                ; 24 T per iteration
        dec bc                  ;                          6
        ld a,b                  ;                          4
        or c                    ;                          4
        jp nz,play_tick_inner   ;                         10
                                ; carry is clear here

                                ; fine delay: 58 + fine T
        ld hl,(fine_sled_ptr)   ;                         16
        jp (hl)                 ;                          4
play_fine_sled:
        nop                     ;                    4 each
        nop
        nop
        nop
        nop
        ld hl,(fine_var_ptr)    ;                         16
        jp (hl)                 ;                          4

play_fine_var:                  ; 5 bytes per variant
        nop                     ; 8 T
        nop
        jp play_fine_done       ;                         10

        ret c                   ; 9 T, never returns
        nop
        jp play_fine_done

        inc de                  ; 10 T, de is unused here
        nop
        jp play_fine_done

        ld a,0                  ; 11 T
        nop
        jp play_fine_done

play_fine_done:
        ld hl,(outer_loop_count) ;                        16
        dec hl                  ;                          6
        ld (outer_loop_count),hl ;                        16
        ld a,h                  ;                          4
        or l                    ;                          4
        jp nz,play_tick_outer   ;                         10
        ret

; ------------------------------------------------------------
; global variables
; ------------------------------------------------------------
pitch_value:       db 0
outer_loop_count:  dw 0
inner_delay_count: dw 0         ; reload value, counted down in bc
buzzer_xor:        db 0
fine_sled_ptr:     dw 0         ; entry into play_fine_sled
fine_var_ptr:      dw 0         ; entry into play_fine_var
actual_buzzer:     db 0
staccato_len:      db 2         ; silent tail in 10 ms units
global_delay:      db 10        ; note duration in 10 ms units
loop_counter:      db LOOP_INACTIVE ; passes left in loop

; ------------------------------------------------------------
; tables, indexed by pitch
; outer_count_table: half periods per 10 ms, 8.8 fixed point
;                    = round(2f * 0.01 * 256)
; inner_delay_table: fine * 2048 + count, where
;                    24 * count + fine = round(3500000/(2f)) - 188
; rest: silent, timed as a 100 Hz tone
; ------------------------------------------------------------
outer_count_table:
        dw 512     ; rest
        dw 563     ; a2    110.00 Hz - PITCH_INDEX_01
        dw 597     ; as2   116.54 Hz - PITCH_INDEX_02
        dw 632     ; b2    123.47 Hz - PITCH_INDEX_03
        dw 670     ; c3    130.81 Hz - PITCH_INDEX_04
        dw 710     ; cs3   138.59 Hz - PITCH_INDEX_05
        dw 752     ; d3    146.83 Hz - PITCH_INDEX_06
        dw 796     ; ds3   155.56 Hz - PITCH_INDEX_07
        dw 844     ; e3    164.81 Hz - PITCH_INDEX_08
        dw 894     ; f3    174.61 Hz - PITCH_INDEX_09
        dw 947     ; fs3   185.00 Hz - PITCH_INDEX_10
        dw 1004    ; g3    196.00 Hz - PITCH_INDEX_11
        dw 1063    ; gs3   207.65 Hz - PITCH_INDEX_12
        dw 1126    ; a3    220.00 Hz - PITCH_INDEX_13
        dw 1193    ; as3   233.08 Hz - PITCH_INDEX_14
        dw 1264    ; b3    246.94 Hz - PITCH_INDEX_15
        dw 1340    ; c4    261.63 Hz - PITCH_INDEX_16
        dw 1419    ; cs4   277.18 Hz - PITCH_INDEX_17
        dw 1504    ; d4    293.66 Hz - PITCH_INDEX_18
        dw 1593    ; ds4   311.13 Hz - PITCH_INDEX_19
        dw 1688    ; e4    329.63 Hz - PITCH_INDEX_20
        dw 1788    ; f4    349.23 Hz - PITCH_INDEX_21
        dw 1894    ; fs4   369.99 Hz - PITCH_INDEX_22
        dw 2007    ; g4    392.00 Hz - PITCH_INDEX_23
        dw 2126    ; gs4   415.30 Hz - PITCH_INDEX_24
        dw 2253    ; a4    440.00 Hz - PITCH_INDEX_25
        dw 2387    ; as4   466.16 Hz - PITCH_INDEX_26
        dw 2529    ; b4    493.88 Hz - PITCH_INDEX_27
        dw 2679    ; c5    523.25 Hz - PITCH_INDEX_28
        dw 2838    ; cs5   554.37 Hz - PITCH_INDEX_29
        dw 3007    ; d5    587.33 Hz - PITCH_INDEX_30
        dw 3186    ; ds5   622.25 Hz - PITCH_INDEX_31
        dw 3375    ; e5    659.26 Hz - PITCH_INDEX_32
        dw 3576    ; f5    698.46 Hz - PITCH_INDEX_33
        dw 3789    ; fs5   739.99 Hz - PITCH_INDEX_34
        dw 4014    ; g5    783.99 Hz - PITCH_INDEX_35
        dw 4253    ; gs5   830.61 Hz - PITCH_INDEX_36
        dw 4506    ; a5    880.00 Hz - PITCH_INDEX_37
        dw 4774    ; as5   932.33 Hz - PITCH_INDEX_38
        dw 5057    ; b5    987.77 Hz - PITCH_INDEX_39
        dw 5358    ; c6   1046.50 Hz - PITCH_INDEX_40
        dw 5677    ; cs6  1108.73 Hz - PITCH_INDEX_41
        dw 6014    ; d6   1174.66 Hz - PITCH_INDEX_42
        dw 6372    ; ds6  1244.51 Hz - PITCH_INDEX_43
        dw 6751    ; e6   1318.51 Hz - PITCH_INDEX_44
        dw 7152    ; f6   1396.91 Hz - PITCH_INDEX_45
        dw 7577    ; fs6  1479.98 Hz - PITCH_INDEX_46
        dw 8028    ; g6   1567.98 Hz - PITCH_INDEX_47
        dw 8505    ; gs6  1661.22 Hz - PITCH_INDEX_48
        dw 9011    ; a6   1760.00 Hz - PITCH_INDEX_49
        dw 9547    ; as6  1864.66 Hz - PITCH_INDEX_50
        dw 10115   ; b6   1975.53 Hz - PITCH_INDEX_51
        dw 10716   ; c7   2093.00 Hz - PITCH_INDEX_52
        dw 11353   ; cs7  2217.46 Hz - PITCH_INDEX_53
        dw 12029   ; d7   2349.32 Hz - PITCH_INDEX_54
        dw 12744   ; ds7  2489.02 Hz - PITCH_INDEX_55
        dw 13502   ; e7   2637.02 Hz - PITCH_INDEX_56
        dw 14304   ; f7   2793.83 Hz - PITCH_INDEX_57
        dw 15155   ; fs7  2959.96 Hz - PITCH_INDEX_58
        dw 16056   ; g7   3135.96 Hz - PITCH_INDEX_59
        dw 17011   ; gs7  3322.44 Hz - PITCH_INDEX_60
        dw 18022   ; a7   3520.00 Hz - PITCH_INDEX_61
        dw 19094   ; as7  3729.31 Hz - PITCH_INDEX_62
        dw 20229   ; b7   3951.07 Hz - PITCH_INDEX_63

inner_delay_table:
        dw 8*2048+721  ; rest
        dw 1*2048+655  ; a2    110.00 Hz - PITCH_INDEX_01
        dw 20*2048+617 ; as2   116.54 Hz - PITCH_INDEX_02
        dw 17*2048+582 ; b2    123.47 Hz - PITCH_INDEX_03
        dw 14*2048+549 ; c3    130.81 Hz - PITCH_INDEX_04
        dw 7*2048+518  ; cs3   138.59 Hz - PITCH_INDEX_05
        dw 18*2048+488 ; d3    146.83 Hz - PITCH_INDEX_06
        dw 21*2048+460 ; ds3   155.56 Hz - PITCH_INDEX_07
        dw 14*2048+434 ; e3    164.81 Hz - PITCH_INDEX_08
        dw 18*2048+409 ; f3    174.61 Hz - PITCH_INDEX_09
        dw 8*2048+386  ; fs3   185.00 Hz - PITCH_INDEX_10
        dw 5*2048+364  ; g3    196.00 Hz - PITCH_INDEX_11
        dw 8*2048+343  ; gs3   207.65 Hz - PITCH_INDEX_12
        dw 15*2048+323 ; a3    220.00 Hz - PITCH_INDEX_13
        dw 0*2048+305  ; as3   233.08 Hz - PITCH_INDEX_14
        dw 11*2048+287 ; b3    246.94 Hz - PITCH_INDEX_15
        dw 21*2048+270 ; c4    261.63 Hz - PITCH_INDEX_16
        dw 6*2048+255  ; cs4   277.18 Hz - PITCH_INDEX_17
        dw 11*2048+240 ; d4    293.66 Hz - PITCH_INDEX_18
        dw 13*2048+226 ; ds4   311.13 Hz - PITCH_INDEX_19
        dw 9*2048+213  ; e4    329.63 Hz - PITCH_INDEX_20
        dw 23*2048+200 ; f4    349.23 Hz - PITCH_INDEX_21
        dw 6*2048+189  ; fs4   369.99 Hz - PITCH_INDEX_22
        dw 4*2048+178  ; g4    392.00 Hz - PITCH_INDEX_23
        dw 18*2048+167 ; gs4   415.30 Hz - PITCH_INDEX_24
        dw 21*2048+157 ; a4    440.00 Hz - PITCH_INDEX_25
        dw 14*2048+148 ; as4   466.16 Hz - PITCH_INDEX_26
        dw 19*2048+139 ; b4    493.88 Hz - PITCH_INDEX_27
        dw 12*2048+131 ; c5    523.25 Hz - PITCH_INDEX_28
        dw 17*2048+123 ; cs5   554.37 Hz - PITCH_INDEX_29
        dw 8*2048+116  ; d5    587.33 Hz - PITCH_INDEX_30
        dw 8*2048+109  ; ds5   622.25 Hz - PITCH_INDEX_31
        dw 19*2048+102 ; e5    659.26 Hz - PITCH_INDEX_32
        dw 14*2048+96  ; f5    698.46 Hz - PITCH_INDEX_33
        dw 17*2048+90  ; fs5   739.99 Hz - PITCH_INDEX_34
        dw 4*2048+85   ; g5    783.99 Hz - PITCH_INDEX_35
        dw 23*2048+79  ; gs5   830.61 Hz - PITCH_INDEX_36
        dw 1*2048+75   ; a5    880.00 Hz - PITCH_INDEX_37
        dw 9*2048+70   ; as5   932.33 Hz - PITCH_INDEX_38
        dw 0*2048+66   ; b5    987.77 Hz - PITCH_INDEX_39
        dw 20*2048+61  ; c6   1046.50 Hz - PITCH_INDEX_40
        dw 22*2048+57  ; cs6  1108.73 Hz - PITCH_INDEX_41
        dw 6*2048+54   ; d6   1174.66 Hz - PITCH_INDEX_42
        dw 18*2048+50  ; ds6  1244.51 Hz - PITCH_INDEX_43
        dw 11*2048+47  ; e6   1318.51 Hz - PITCH_INDEX_44
        dw 9*2048+44   ; f6   1396.91 Hz - PITCH_INDEX_45
        dw 10*2048+41  ; fs6  1479.98 Hz - PITCH_INDEX_46
        dw 16*2048+38  ; g6   1567.98 Hz - PITCH_INDEX_47
        dw 1*2048+36   ; gs6  1661.22 Hz - PITCH_INDEX_48
        dw 14*2048+33  ; a6   1760.00 Hz - PITCH_INDEX_49
        dw 7*2048+31   ; as6  1864.66 Hz - PITCH_INDEX_50
        dw 2*2048+29   ; b6   1975.53 Hz - PITCH_INDEX_51
        dw 0*2048+27   ; c7   2093.00 Hz - PITCH_INDEX_52
        dw 1*2048+25   ; cs7  2217.46 Hz - PITCH_INDEX_53
        dw 5*2048+23   ; d7   2349.32 Hz - PITCH_INDEX_54
        dw 11*2048+21  ; ds7  2489.02 Hz - PITCH_INDEX_55
        dw 20*2048+19  ; e7   2637.02 Hz - PITCH_INDEX_56
        dw 6*2048+18   ; f7   2793.83 Hz - PITCH_INDEX_57
        dw 19*2048+16  ; fs7  2959.96 Hz - PITCH_INDEX_58
        dw 10*2048+15  ; g7   3135.96 Hz - PITCH_INDEX_59
        dw 3*2048+14   ; gs7  3322.44 Hz - PITCH_INDEX_60
        dw 21*2048+12  ; a7   3520.00 Hz - PITCH_INDEX_61
        dw 17*2048+11  ; as7  3729.31 Hz - PITCH_INDEX_62
        dw 15*2048+10  ; b7   3951.07 Hz - PITCH_INDEX_63

; Music data follows when the source files are assembled together.
music_data:
