# What is it?

**buzzz80** is a Z80 **beeper music player** for two targets:

- **ZX Spectrum** — beeper on port `$FE`, startup at `ORG $8000`, delivered as a `.sna` snapshot.
- **Southern Cross** (an SBC / trainer board with the same CPU) — beeper on port `$85`, 7-seg display on `$84`, keypad on `$86`, loaded as a raw `.bin` at `ORG $2000`.

The trick: MIDI files are compiled into a compact byte-stream format, bundled into one binary, and played back with **interrupt-free cycle-counted timing** (comments say "3.5 MHz, timing only, no interrupts"). Each bundle can hold up to 16 songs, selected by keys `0–9`/`A–F` (Spectrum) or the hex keypad (Southern Cross).

The player only produces **square waves** by toggling the beeper bit — but it does so at very precisely calculated T-state counts, using a two-level pitch table:

- `outer_count_table` — half-periods per 10 ms of playback, as 8.8 fixed point (i.e. `round(2f × 0.01 × 256)`).
- `inner_delay_table` — `fine × 2048 + count` where `24 × count + fine ≈ 3 500 000/(2f) − 188`. The `count` is the inner `BC` loop length; the low 5 bits (`fine`) select one of 4 code variants in `play_fine_var` plus a NOP-sled offset in `play_fine_sled`, giving sub-instruction precision.

Pitch numbering is 1..63 = A2..B7 (midi pitch − 44), 0 = rest. Note byte has bit 6 = staccato flag.

---

# How the build system works

## Top-level scripts

| Script | Purpose |
|---|---|
| `setup.sh` | Saves `BASE` dir, sets aliases `s` (`launch.sh`), `p` (`build.sh`), sets terminal title. |
| `build.sh` | `touch player/midi/dev/*.mid` then `make … player/bin/dev.sna`. Touching MIDI forces re-conversion so `dev` always rebuilds. |
| `launch.sh` | Runs the Fuse emulator on `player/bin/dev.sna` (or `dev_convert` to pipe a MIDI through the converter to stdout). |

## The makefile (`player/makefile.mk`)

The interesting bit is a **template-evaluated ruleset**, one instance per "bundle".

```makefile
MIDI_FILES_FULL := $(wildcard $(MIDI_DIR)/*/*.mid)
BUNDLE_NAMES    := <directory names under player/midi/>
```

So a *bundle* = a directory `player/midi/<name>/` containing one or more `.mid` files. The result is `player/bin/<name>.{bin,hex,sna}`.

For each bundle, `$(call BUNDLE_RULES,$name)` is `eval`'d, generating four rules:

### 1. MIDI → custom `.asm`
```
player/tmp/song/<bundle>/<song>.asm  ⟵  player/midi/<bundle>/<song>.mid
```
via `midi-converter.py`.

### 2. Concatenate + append tables → target `.asm`
Two variants:

- **`tmp/target/sna/<bundle>.asm`** = `spectrum.asm` + `player.asm` + all song `.asm`s, then:
  - `lister.py` appends `songcount:`, `songlist:` (`dw` entries pointing at each song label, offset by `songlist-1` so the first playable song is `songlist+2`),
  - then a `message:` label,
  - then `quoter.py` emits the on-screen text (`db "..."` lines),
  - then `db 0`.
- **`tmp/target/bin/<bundle>.asm`** = `scross.asm` + `player.asm` + all songs, then just the `lister.py` output (no message — Southern Cross has no screen text).

### 3. Assemble
```
z80asm -i <bundle>.asm -o <bundle>.bin
```
The `bin` variant is directly the Southern Cross image; for the SNA variant the raw binary goes to `tmp/target/sna/<bundle>.bin`.

### 4. Wrap the SNA
```
sna-builder.py <raw.bin> <bundle>.sna 0x8000 0xFF40
```
- Loads the code at `SNA_ORG = 0x8000`.
- Builds a 27-byte SNA header (`<B 4H 3H 2H B B H H B B`) + 48 K RAM.
- Sets `SP = STACK_TOP - 2` and stores the PC there — a real `.sna` loader pops the two words from `SP` into `PC`, then increments `SP` by 2, so this makes the SNA "start" at `start`.
- `IM 1`, border white.

The `.hex` target is just `bin2hex.py` producing Intel-HEX with base `0x2000`.

## How a song becomes bytes

`midi-converter.py`:
1. Parses all `MTrk` chunks, honoring tempo meta events.
2. Converts ticks → **10 ms units** (`tick_to_10ms`), closing open `NoteOn` notes at track end.
3. Sorts notes; rounds timings to even numbers.
4. Finds the **minimum positive inter-note gap** → emits `MUSIC_STAC, n` so this gap becomes the global staccato length.
5. For each note:
   - If gap == `min_delay`: one **staccato** note whose length = `length + gap` (tail silence is exactly the staccato length).
   - Otherwise: a plain note (`stac0`), followed by an explicit `rest` whose duration equals the gap.
   - Emits `SET_DELAY + n` only when the duration changes.
   - Pitch = `midi_pitch − 44`, so MIDI 69 (A4) → 25 (`a4` in `player.asm`'s equ list).

Result: a stream like

```
note stac1
SET_DELAY + 30
note stac1
rest
```

consumed by `play_music` (commands `0x00–0x7F` note, `0x80–0xFC` set delay, `0xFD n` set staccato, `0xFE n` loop backward, `0xFF` end). The loop encoding: **low nibble = body length − 1**, **high nibble + 2 = total passes**.

## Runtime flow

- `spectrum.asm` / `scross.asm`: print banner (Spectrum), if one song → play it, else enter `menu`/`sc_menu`, which reads a key, indexes `songlist` (a table of `dw` song labels), calls `play_music`, loops.
- `player.asm`:
  - `play_music` walks the byte stream, checks `get_key` after every note (so you can interrupt).
  - `play_note` splits into `sound + silence` when `stac1` is set: sound for `duration − staccato_len` ticks, then a silent rest for `staccato_len`.
  - `play_note_run` computes `a:hl = de × b` (8.8 × durations), rounds, stores as `outer_loop_count` (half-period count, must be even), then decodes the pitch's `fine` and `count` from `inner_delay_table`.
  - `play_tick` emits that many half-periods. Each half period is:
    ```
    ld a,(actual_buzzer) : out (BEEPER),a : ld hl,buzzer_xor
    xor (hl)             : ld (actual_buzzer),a
    ld bc,(inner_delay_count)
    loop: dec bc, ld a,b, or c, jp nz  (24 T per iteration)
    then 58 + fine T via sled/variant
    ```
    → total half-period ≈ `188 + 24·inner_delay_count + fine` T-states.

## Quick mental map

```
player/midi/<bundle>/*.mid
        │ midi-converter.py
        ▼
player/tmp/song/<bundle>/*.asm
        │ + spectrum.asm | scross.asm
        │ + player.asm
        │ + lister.py → songcount, songlist
        │ + quoter.py → message: ... db 0     (SNA only)
        ▼
player/tmp/target/{sna,bin}/<bundle>.asm
        │ z80asm
        ▼
player/tmp/target/sna/<bundle>.bin  (or player/bin/<bundle>.bin)
        │ sna-builder.py (SNA only)
        ▼
player/bin/<bundle>.sna  /  <bundle>.bin  /  <bundle>.hex
        │
        ▼
Fuse --snapshot player/bin/dev.sna
```

The `dev` bundle (`player/midi/dev/*.mid`) is the normal iteration loop: `./build.sh && ./launch.sh`, with `build.sh` touching the `.mid` files so the conversion always re-runs.
