; buzzz80 player startup for Southern Cross

BEEPER: equ $85
        ORG $2000

        jp menu

get_key:
        ld a,-1  ; TODO
        ret
