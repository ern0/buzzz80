; buzzz80 player startup for Southern Cross

BEEPER: equ $85
ORG     $2000

start:
        di
        ld hl,music_data
        call play_music
        ei
        ret
