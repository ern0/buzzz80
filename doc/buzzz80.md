# Prompting music player for a minimal Z80 computer

## The story

### The project

![](board.jpg)

At the retro club, Ricsi showed everyone his Southern Cross Z80 board,
which he'll soon assemble: 8 Kbyte ROM, 8 Kbyte RAM,
a calculator keyboard, a 6-digit display.
"What program will you write for it?" I asked him.
"I don't know, anyway, I can't program."
Then I noticed that there's also room for a buzzer on the board.
"I used to write a bunch of phone ringtones, maybe it could play those",
I said, and I even showed a few to Ricsi, who got excited.
Yes, I have always some tiny MIDI files, they fit on my notebook,
who knows when they'll come in handy.
"Does the machine have a timer interrupt or something like that?"
I was planning the player. "No." Okay, challenge accepted.

Since the board has the same Z80 processor as the ZX Spectrum,
with the same clock signal,
I was able to start writing a
CPU-timing based music player and testing it on an emulator.

### The mission

From the start, this was a vibecoding project.
I had never written Z80 assembly and don't planned to,
and rather than calculating clock cycles by hand,
I let the LLM do that work.

I agree and sympathize with those who look with contempt on the "developers"
who, with zero knowledge, dive into projects they could not build on their own,
do not understand what is happening under the hood, and -
probably the most important difference from real developers -
they do not even care.
The problem exists, and there is little we can do about it.
At best we can hope that software built this way falls apart
without landing on anyone's head,
and that only its developers get fired asap.

In this project I want to show the light side of vibecoding:
I understand what I'm doing and keep my eyes on the emitted code,
while on the other hand I can build a program
that I could not have built this quickly, or at all.

I believe this is the way of LLM-assisted software development.

## The music player

Used Claude's web client.
Written a complex prompt first with detailed instructions,
then applied further steps to fix errors and add features.

### Play tones

I tried to explain what I wanted to DeepSeek but was unsuccessful.
It made various mistakes, and nothing I said helped.
The prompt nevertheless became fairly precise,
and Claude produced pretty good code from it.

> create z80 program
> entry $8000, global variables after code
> do not use iyh, iyl, ixh, iyl
> z80asm syntax, defb is "db", defw is "dw"
> no interrupts, only timings, spectrum clock speed
>
> variables outer_loop_count, inner_delay_count, buzzer_xor, actual_buzzer
>
> convert this pseudo code to assembly:
> - label play_tick
> - set actual_buzzer to 0
> - outer loop start
> - out actual_buzzer value to buzzer port
> - change actual_buzzer_value, xor with buzzer_xor
> - inner loop start
> - pause a while
> - decrement inner_delay_count
> - if inner_delay_count is not zero, goto inner loop start
> - decrement outer_loop_count
> - if outer_loop_count is not zero, goto outer loop start
> - return
>
> convert this pseudo code to assembly:
> - label play_pitch
> - variable pitch_value
> - get outer_loop_count from outer_count_table based on pitch_value
> - get inner_delay_count from inner_delay_table based on pitch_value
> - if pitch_value is 0, buzzer_xor is 0, else buzzer_xor is $ff
> - call play_tick
>
> - create outer_count_table for a2 to a5, for 10ms duration
> - create inner_delay_table for a2 to a5, for 10ms duration
>
> calculate pitch based on play_tick z80 instruction timings
>
> convert this pseudo code to assembly:
> - label play_note
> - parameters: pitch, duration, staccato
> - call play_pitch with pitch parameter
> - repeat duration times
> - if staccato is non-zero, use pitch=0 for the last call
>
> call play_note with following values:
> pitch=a2, duration=10, staccato=0
> pitch=e3, duration=10, staccato=0
> pitch=a3, duration=10, staccato=0
> pitch=c4, duration=10, staccato=0
> pitch=0, duration=30, staccato=0
> pitch=a2, duration=10, staccato=1
> pitch=e3, duration=10, staccato=1
> pitch=a3, duration=10, staccato=1
> pitch=c4, duration=10, staccato=1
> pitch=0, duration=30, staccato=0

As you can see, I even instructed it to play some notes.

### Fixing glitches

It was a wrong concept to play 10 ms segments and call them more than once,
small audible glitches appeared between the 10 ms units.

> combine play_pitch into play_note

Not working.

> do not split note to tiks (sic! typo)

Yes, that's it, no glitches.

### Tuning staccato

The player uses staccato - the gap at the end of notes -
to separate them without a pause command.
This is especially important when playing notes of the same pitch.

> double staccato duration
> replace notes: (pasted some music data written by hand)

Perhaps staccato could be stored in the music data,
we have 2 spare bits.

> combine staccato lenght into upper 2 bits of note pitch,
> use lower 6 bits for pitch
> use stac0, stac1, stac2, stac3 constants when calling

Unnecessary. Back to 1 bit. I have plans for bit 7,
described later.

> Reduce staccato to 1 bit flag, bit 6: if set, use staccato,
> if clear, no staccato. Put staccato lenght to constant.
> Pitch uppermost bit is unused.

But we still need some way to change staccato from the data.
First, make it a variable rather than a constant.

> put scaccato lenght in variable, set it to value 2

Great.

### The player

Time to write the player.

> write a player
> music data is series of bytes
> there is a global delay value
> read next music data, if bit7 is zero, pass it to player, then sleep global delay value
> if music data bit7 is one, cut it, and the value with $7f, and set the global delay value
> music data endmark is $FF, when reach, stop playing
>
> example music data:
> 127+90  ; set delay to 90
> a3+stac0
> e4+stac0
> a4+stac0
> c5+stac0
> rest+stac0
> a3+stac1
> e4+stac1
> a4+stac1
> c5+stac1
> $FF  ; endmark

And it was working!

### High notes

I wrote a longer music data into the source,
so I backported it into the prompt.
I also asked to use all note values that fit in 6 bits.

> use this music data
> (...pasted text...)
> extend notes and tables to index 63

The higher notes seemed suspicious -
possibly slightly detuned due to precision issues.
Claude supported it with numbers, even without asking:

| Index | Range  | Max pitch error           |
| :---: | :----: | :------------------------ |
| 1–37  | A2–A5	 | 9.3 cents                 |
| 38–49 | A#5–A6 | 18.9 cents                |
| 50–63 | A#6–B7 | 36.7 cents (worst at G#7) |

We have 16-bit timing values,
there should be more room for precision!

> is there room for less error without increasing data size

Claude changed the table and added a fine-grain option,
the result got better:

| Bits  | Content                        |
| :---: | :----------------------------: |
| 0–10  | inner loop count (24 T steps)  |
| 11–15 | fine delay, 0–23 T (1 T steps) |

### ROM ready

It said the player now uses self-modifying code,
so it won't work in ROM.
I asked for that to be avoided.

> can we avoiding self-modifying code?

So we now have a ROM-ready player.

### Loop feature

We should implement looping to support arpeggi and similar effects.

> when player reads value of $FE, read next byte
> upper nibble is number of repeats
> lower nibble is offset to jump back in data pointer
> use a loop counter, by default, it's inactive
> if player reads a loop instruction, check loop counter
> if it's zero, set loop counter to loop instruction parameter value, and perform loop, see below
> if loop counter is not zero, decrease. if not zero, substract loop offset value from data pointer

I wasn't surprised that the jump offset needed correcting:
the AI-generated code counted the offset from the actual data pointer,
which points after the loop command and its argument,
so it had to be corrected by 2.
Also, since offset 0 is meaningless, I added a further +1.
Likewise, loop counts 0 and 1 are meaningless,
so they should be corrected by +2.

> add 3 to loop offset to skip loop command and parameter
> use $ff to mark inactive loop count, and add 2 to loop count, so 0 means 2 loops

So repeating the last 6 commands 3 times looks like this:

```
db MUSIC_LOOP, ((3 -2) * 16) + (6 -1)
```
