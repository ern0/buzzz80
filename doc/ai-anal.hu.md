# buzzz80 – Részletes elemzés

Az alábbi dokumentum a `dump.sh` kimenetében szereplő **buzzz80** projekt teljes körű, magyar nyelvű elemzése. Célja, hogy a kódbázis minden fájlját, a build-folyamatot, a Z80 assembly player működését, a MIDI-konvertert és a kisegítő szkripteket egyaránt részletesen bemutassa.

---

## 1. Mi ez a projekt?

A **buzzz80** egy hobbi-retro zenei eszközlánc, amelynek célja, hogy **MIDI fájlokból Z80 assembly zenét** állítson elő, majd azt **két célplatformon** lejátssza:

- **ZX Spectrum** (48K) – a beeper a `$FE` porton, a billentyűzet a Spectrum ROM scan-mátrixán keresztül olvasható.
- **Southern Cross** Z80 single-board computer – a beeper a `$85` porton, a 7-szegmenses kijelző a `$84`-en, a hexadecimális keypad a `$86`-on.

A projekt szerzője **ern0** (`github.com/ern0/buzzz80`, illetve `@tothrick` a quoter.py üzenetében).

### Fő jellemzők

- **Egy szólamú** (monofonikus) lejátszás – nincs akkord, nincs több csatorna.
- **Nincs megszakítás** (no interrupts) – minden időzítés ciklusszámláló hurkokkal van megoldva.
- **Nincs ROM-hívás** – a Spectrum verzió is saját karakterkirajzolót tartalmaz (`print_char`), nem hívja a ROM `RST $10`-jét.
- **Pixel-pontos időzítés** – a beeper félperiódusai T-state pontossággal vannak kiszámolva (3,5 MHz-en).
- **Loop-tömörítés** – a MIDI-konverter ismétlődő adatszekvenciákat keres, és `MUSIC_LOOP` utasításokkal tömöríti őket (dinamikus programozással maximalizálva a megtakarítást).
- **Több zeneszám egy binárisban** – bundle-ökbe szervezve, menüvel.

---

## 2. Könyvtárstruktúra

```
.
├── build.sh            # fő build szkript
├── dump.sh             # minden forrás kiírása (ezt látod a bemenetben)
├── launch.sh           # .sna futtatása Fuse emulátorban (macOS)
├── setup.sh            # `s` és `p` aliasok beállítása
└── player/
    ├── makefile.mk     # build szabályok (bundle-onként)
    ├── src/
    │   ├── player.asm  # maga a lejátszó motor
    │   ├── spectrum.asm# Spectrum belépési pont ($8000)
    │   └── scross.asm  # Southern Cross belépési pont ($2000)
    ├── midi/<bundle>/*.mid
    ├── bin/            # .bin .hex .sna kimenetek
    ├── tmp/            # köztes .asm fájlok
    └── util/
        ├── midi-converter.py
        ├── lister.py
        ├── quoter.py
        ├── bin2hex.py
        ├── sna-builder.py
        ├── strip.py
        ├── stat.py
        └── cleanup.py
```

---

## 3. Build-folyamat

### 3.1 Belépési pontok

- **`build.sh`**: letiltja a `set -e`-t (hiba esetén leáll), majd `make -j -f player/makefile.mk all`.
- **`setup.sh`**: beállítja az `s` (launch) és `p` (build) aliasokat, átnevezi az ablak címét.
- **`launch.sh`**: megkeresi a Fuse emulátort a `/Applications/Fuse.app/Contents/MacOS/Fuse` útvonalon, és megnyitja vele a `dev.sna`-t. Ha nincs, hibaüzenetet ír.
- **`dump.sh`**: kiírja az összes `*.sh`, `player/makefile.mk`, `player/src/*asm`, `player/util/*` tartalmát – pontosan ezt látod a bemenetben.

### 3.2 Bundle-ök

A `player/midi/` alatt minden **közvetlen alkönyvtár** egy **bundle**. Például:

```
player/midi/rock/song1.mid
player/midi/rock/song2.mid
player/midi/jazz/tune.mid
```

A bundle-ök nevei (pl. `rock`, `jazz`) lesznek a kimeneti `.bin`, `.hex`, `.sna` fájlok nevei. Egy bundle-höz több zeneszám is tartozhat.

### 3.3 Makefile szabályok

A `player/makefile.mk` a következő változókat definiálja:

| Változó | Jelentés |
|---|---|
| `PLAYER_DIR` | `player/` abszolút út |
| `MIDI_DIR` | `player/midi` |
| `OUT_DIR` | `player/bin` |
| `TMP_DIR` | `player/tmp` |
| `PLAYER_SRC` | `player/src/player.asm` |
| `SPECTRUM_START` | `player/src/spectrum.asm` |
| `SCROSS_START` | `player/src/scross.asm` |
| `SNA_BUILDER` | `player/util/sna-builder.py` |
| `MIDI_CONVERTER` | `player/util/midi-converter.py` |
| `QUOTER` | `player/util/quoter.py` |
| `LISTER` | `player/util/lister.py` |
| `BIN2HEX` | `player/util/bin2hex.py` |
| `CLEANUP` | `player/util/cleanup.py` |
| `STAT` | `player/util/stat.py` |
| `STRIP` | `player/util/strip.py` |

Címek:

- `BIN_ORG = $2000` (Southern Cross)
- `HEX_ORG = 0x2000` (Intel HEX)
- `SNA_ORG = 0x8000` (Spectrum)
- `STACK_TOP = 0xFF40`

### 3.4 Bundle-szabályok (BUNDLE_RULES minta)

A `define BUNDLE_RULES` / `$(foreach bundle,...,$(eval $(call BUNDLE_RULES,$(bundle))))` minden bundle-höz legenerálja a következő szabályokat:

#### (a) MIDI → song .asm

```
$(TMP_DIR)/song/$(1)/%.asm: $(MIDI_DIR)/$(1)/%.mid $(MIDI_CONVERTER)
    $(MIDI_CONVERTER) $< $@
```

Minden MIDI-hez legenerál egy `.asm`-et a `tmp/song/<bundle>/<song>.asm` helyre.

#### (b) SNA-cél .asm összefűzése

```
$(TMP_DIR)/target/sna/$(1).asm: spectrum.asm player.asm <song.asm-ok>
    cat $^ > $@
    echo $(song_nevek) | $(LISTER) >> $@
    echo '\nmessage:' >> $@
    echo $(song_nevek) | $(QUOTER) $@ >> $@
    echo '\tdb 0' >> $@
    $(STAT) $(TMP_DIR)/song $1
```

Itt jön létre a Spectrum bináris "forrása": `spectrum.asm` + `player.asm` + az összes zeneszám `.asm`-je + `lister` által generált `songcount:` / `songlist:` tábla + `quoter` által generált `message:` szöveg (0-terminated `db` sorok).

#### (c) BIN-cél .asm összefűzése

Ugyanez `scross.asm`-mel, de **`message:` nélkül** (a Southern Cross nem tud karaktert kirajzolni, csak 7-szegmenses kijelzőt).

#### (d) `.bin` építés

```
$(OUT_DIR)/$(1).bin: $(STRIP) $(TMP_DIR)/target/bin/$(1).asm
    $(STRIP) $(TMP_DIR)/target/bin/$(1).asm
    z80asm -i ... -o $(OUT_DIR)/$(1).bin
```

A `strip.py` eltávolítja a fel nem használt `PITCH_INDEX_*` sorokat (kommentek alapján azonosítja őket), majd a `z80asm` legyártja a binárist.

#### (e) `.hex` építés

A `bin2hex.py` Intel HEX formátumba konvertálja a `.bin`-t `0x2000` origóval.

#### (f) `.sna` építés

A `sna-builder.py` a `.bin`-ből 48K Spectrum `.sna` snapshotot csinál: a kódot `0x8000`-ra másolja, a vermet `0xFF40`-re állítja, és a PC-t a verem tetejére teszi (hogy a loader `RET`-tel ugorjon rá).

### 3.5 Cleanup

A `cleanup.py` a build végén fut, és eltávolítja azokat a kimeneti fájlokat, amelyekhez már nincs forrás:

- `player/bin/*.bin|.hex|.sna` – ha a hozzá tartozó bundle-könyvtár már nem létezik.
- `player/tmp/target/**/*.asm` – ha a bundle már nincs.
- `player/tmp/song/**/*.asm` – ha a zeneszám (`.mid`) már nincs.
- Üres bundle-könyvtárak a `tmp/song/` alatt.

---

## 4. A Z80 player motor (`player.asm`)

Ez a fájl a teljes lejátszó. A két belépési pont (`spectrum.asm` és `scross.asm`) csak a környezet-specifikus részt adja (I/O portok, billentyűzet, kijelző), a zenélés maga itt történik.

### 4.1 Konstansok

| Név | Érték | Jelentés |
|---|---|---|
| `PITCH_MASK` | `$3F` | a hangmagasság alsó 6 bitje |
| `SET_DELAY` | `$80` | zeneszám-parancs: késleltetés |
| `MUSIC_STAC` | `$FD` | zeneszám-parancs: staccato hossz |
| `MUSIC_LOOP` | `$FE` | zeneszám-parancs: ciklus |
| `MUSIC_END` | `$FF` | zeneszám-parancs: vége |
| `LOOP_INACTIVE` | `$FF` | nincs aktív ciklus |
| `STAC_BIT` | `6` | a hang 6. bitje: staccato jelző |
| `stac0` / `stac1` | `0` / `1<<6` | staccato nincs / van |
| `rest` | `0` | szünet hangmagasság |

### 4.2 Adatformátum

A zeneszám-adat egy bájtfolyam, amelyet a `play_music` ciklus olvas:

| Bájt | Jelentés |
|---|---|
| `$00..$7F` | hang: `pitch (0..63) + stac0/stac1` (bit 6 = staccato, bit 7 = 0) |
| `$80..$FC` | `SET_DELAY + n` — a hang hossza `n` × 10 ms |
| `$FD, n` | `MUSIC_STAC` — a staccato farok hossza `n` × 10 ms |
| `$FE, n` | `MUSIC_LOOP` — ciklus (lásd lent) |
| `$FF` | `MUSIC_END` — vége |

A `pitch` 0 = szünet, 1..63 = A2..B7.

### 4.3 `play_music` – a fő ciklus

```
play_music:
    loop_counter = LOOP_INACTIVE
play_music_next:
    if (get_key() != -1) return       ; megszakítás billentyűre
    a = *hl++
    if a == MUSIC_END: return
    if a == MUSIC_LOOP: goto loop
    if a == MUSIC_STAC: goto stac
    if a & $80 == 0: goto note
    ; különben: SET_DELAY
    global_delay = a & $7F
    goto next
```

#### Hang lejátszása (`play_music_note`)

```
push hl                          ; adatmutató mentése
b = global_delay
a = *hl (már beolvasva)
call play_note                   ; blokkol a teljes hosszig
pop hl
```

A `play_note` blokkol, amíg a hang le nem jár (a `play_tick` ciklus addig fut, amíg az `outer_loop_count` el nem éri a nullát).

#### Staccato (`play_music_stac`)

Beolvassa a következő bájtot, és beállítja `staccato_len`-t.

#### Loop (`play_music_loop`)

A `c` = paraméter bájt. Ha nincs aktív ciklus (`loop_counter == LOOP_INACTIVE`):

```
a = (c >> 4) + 2        ; összes menet: 2..17
```

Ha már aktív:

```
a = loop_counter - 1
if a == 0: goto done    ; ciklus vége
loop_counter = a
; visszaugrás a ciklus elejére:
e = (c & $0F) + 3       ; testhossz + 2 (a $FE és a paraméter)
d = 0
hl -= de
goto next
```

Fontos részletek:
- A ciklusok **nem ágyazhatók** egymásba.
- A `+3` azért kell, mert a `$FE` és a paraméter bájt már beolvasásra került, tehát a `hl` mutatót a ciklus törzsének **elejére** kell visszaállítani.

A loop paraméter byte szemantikája:

- felső nibble = menetek száma − 2 (2..17 menet)
- alsó nibble = törzs hossza bájtban − 1 (1..16 bájt)

Egy loop tehát 2 bájttal helyettesít `passes × body` bájtot. A konverter ezt használja ki.

### 4.4 `play_note` – egy hang lejátszása

Bemenet: `a` = hang (pitch + staccato bit), `b` = hossz (10 ms egységekben).

```
c = a
a &= PITCH_MASK
if (c & STAC_BIT) == 0: goto run     ; nincs staccato
; staccato:
c = a
hl = &staccato_len
a = b - *hl
if a < 0: goto silent                ; túl rövid: mind szünet
if a == 0: goto silent
b = a
a = c
call play_note_run                   ; hang: hossz - staccato_len
a = staccato_len
b = a
silent:
a = rest
run:
    pitch_value = a
    if b == 0: return
    ; ... (lásd lent)
```

Vagyis: ha a hang staccato-jelzésű, akkor a hossz két részre oszlik – egy megszólaló részre és egy azt követő szünetre. Ha a hang túl rövid, hogy elférjen a staccato, akkor az egész szünet lesz.

### 4.5 A hanggenerátor (`play_tick`)

Ez a motor legérdekesebb része. A Z80-n nincs hardveres időzítő, ezért a beeper bit-bang-elve, **ciklusszámláló hurkokkal** állítja elő a négyszöghullámot.

#### A félperiódus felépítése

```
félperiódus = 188 + 24 × inner_delay_count + fine   (T-state)
```

ahol:
- `188` a belső vezérlés fix költsége,
- `24` az `inner_delay` ciklus egy iterációjának költsége,
- `fine` a 0..23 T-state finomhangolás.

#### Táblázatok

Két táblázat van, pitch-enként (0..63):

**`outer_count_table`** – a félperiódusok száma 10 ms alatt, 8.8 fixpontos formában:

```
outer_count[p] = round(2f × 0.01 × 256)
```

Ez adja, hogy egy adott hangmagasságú hangot hány félperiódusig kell játszani 10 ms-ig (azaz a hangmagasság → időtartam kapcsolatot).

**`inner_delay_table`** – a belső ciklus száma + finomhangolás:

```
inner_delay[p] = (fine << 11) | count
ahol 24 × count + fine = round(3_500_000 / (2f)) − 188
```

A `count` a `BC`-be kerül, és a belső ciklus ezt számlálja le. A `fine` (0..23) két részre bomlik:

- `fine >> 2` (0..5) → NOP-ok száma a `play_fine_sled`-ben (belépési pont választással).
- `fine & 3` (0..3) → a `play_fine_var` egyik változata (5 bájtos blokkok, 18–21 T-state extra).

#### A `play_tick` felépítése

```
play_tick:
    actual_buzzer = 0
outer:
    a = actual_buzzer
    out (BEEPER), a                    ; 11 T
    hl = &buzzer_xor
    a ^= (hl)                          ; 7 T
    actual_buzzer = a                  ; 13 T
    bc = (inner_delay_count)           ; 20 T
inner:
    dec bc                             ; 6 T
    a = b                              ; 4 T
    a |= c                             ; 4 T
    jp nz, inner                       ; 10 T (összesen 24 T/iter)
    ; fine delay:
    hl = (fine_sled_ptr)
    jp (hl)
fine_sled:
    nop                                ; 4 T × N (0..5)
    ...
    hl = (fine_var_ptr)
    jp (hl)
fine_var:
    ; 5 bájtos változatok, 18..21 T extra
    ...
done:
    hl = (outer_loop_count)
    dec hl
    outer_loop_count = hl
    if hl != 0: goto outer
    ret
```

A `buzzer_xor` értéke a hangmagasságtól függ: `$FF` a rendes hangokhoz, `$00` a szünethez. Ez biztosítja, hogy a beeper ne ugorjon, amikor a szünet után újra megszólal a hang.

#### Időzítés pontossága

A `fine` 0..23 közé esik, amit a táblázat generál. A `count` a `BC`-ben 16 bites, így a belső ciklus akár 65535-ig is számolhat (bár a gyakorlatban a legmélyebb hangokhoz sem kell 1000-nél több). A 3,5 MHz-es Z80-n ez kb. 1 cent pontosságot ad a hangmagasságra, és 10 ms-os rácsra kerekíti az időtartamot.

#### Rounding

A `play_note_run` végén a félperiódusok számát a legközelebbi **páros** egészre kerekíti:

```
inc h                    ; +1.0 hozzáadása
jr nz, round             ; ha nem nullázódott túl
inc a
round:
    l = h
    h = a
    res 0, l             ; alsó bit törlése → páros
    if (h,l) == 0:
        l = 2            ; legalább 1 teljes periódus
```

Ez azért kell, hogy a hang **páros számú félperiódusból** álljon, különben a beeper a hang végén "félig" maradna, és a következő hang kezdetekor kattanna.

### 4.6 A globális változók

| Változó | Típus | Jelentés |
|---|---|---|
| `pitch_value` | `db` | aktuális hangmagasság (0..63) |
| `outer_loop_count` | `dw` | hátralévő félperiódusok száma |
| `inner_delay_count` | `dw` | belső ciklus reload értéke |
| `buzzer_xor` | `db` | `$FF` vagy `$00` (hang / szünet) |
| `fine_sled_ptr` | `dw` | `play_fine_sled` belépési pont |
| `fine_var_ptr` | `dw` | `play_fine_var` belépési pont |
| `actual_buzzer` | `db` | a beeper aktuális állapota |
| `staccato_len` | `db` | staccato farok hossza (10 ms egységek) |
| `global_delay` | `db` | hanghossz (10 ms egységek) |
| `loop_counter` | `db` | hátralévő ciklusmenetek |

---

## 5. A két belépési pont

### 5.1 `spectrum.asm`

- `ORG $8000`
- A `start` először `print_message`-t hív (a menü szövegét kiírja a képernyőre).
- Ha csak egy dal van (`songcount == 1`), lejátssza, majd `menu`-be ugrik.
- A `menu` a `get_key`-jel olvassa a billentyűzetet, és a `songlist`-ből indexel.

#### `get_key` – Spectrum billentyűzet

A Spectrum billentyűzet-mátrixát soronként olvassa (`in a,(c)` minden sorra `c = $xxFE` formában):

| Port | Sor |
|---|---|
| `$F7FE` | 1 2 3 4 5 |
| `$EFFE` | 0 9 8 7 6 |
| `$FBFE` | Q W E R T |
| `$FDFE` | A S D F G |
| `$FEFE` | Caps Shift, Z, X, C, V |
| `$7FFE` | Space, Symbol Shift, M, N, B |

A `gk_scan` bemenete egy bitmask (1 = lenyomva), amit bitenként vizsgál. A `row_*` táblázatokban `$FF` jelzi, hogy az adott billentyű nem hexadecimális számjegy. A számjegy-sorok **prioritást élveznek** a betűsorokkal szemben.

A `cpl` azért kell, mert a Spectrum billentyűzete aktív-alacsony.

#### `print_message` / `print_char`

A `print_char` a Spectrum ROM karakterkészletét (`$3D00`) használja, de **nem hívja a ROM-ot** – saját maga másolja a 8×8-as bitmapeket a képernyőmemóriába (`$4000`–`$57FF`), majd beállítja az attribútumot (`$5800`–`$5AFF`) fehér-tintára fekete papíron.

A memóriacím-számítás a Spectrum sajátos pixelcímezését követi:

- `screen_row & $18` → a `$40` / `$48` / `$50` felső bájt,
- `screen_row & 7` → a `(row & 7) × 32` alsó bájt,
- `screen_column` → az oszlop.

Ez a klasszikus Spectrum "harmadolt" pixelmemória-elrendezés.

A `LF` (10) sortörést, a `CR` (13) kocsi-visszatérést jelent. 24 sor után a kurzor a tetejére ugrik (wrap).

### 5.2 `scross.asm`

- `ORG $2000`
- A `start` a `cur_song`-ot 0-ra állítja, majd `show_digit`-tel kiírja a 7-szegmenses kijelzőre.
- Ha csak egy dal van, lejátssza, majd `sc_menu`-ba ugrik.
- A `sc_menu` a `get_key`-jel olvassa a keypadet.

#### `get_key` – Southern Cross keypad

Nagyon egyszerű:

```
in a,(KEYBUF)       ; $86
bit 5,a
jr z, none          ; bit 5 = 0 → nincs lenyomva
bit 4,a
jr nz, none         ; bit 4 = 1 → nincs lenyomva
and $0F             ; 0..15
ret
none:
    a = $FF
    ret
```

A `KEYBUF` a `$86` port. A két bit együttes vizsgálata azt jelzi, hogy van-e érvényes hexadecimális billentyű lenyomva.

#### `show_digit`

A `seg_table` a 7-szegmenses kijelző szegmens-mintáit tartalmazza 0..15-hez:

```
db $3F,$06,$5B,$4F,$66,$6D,$7D,$07   ; 0..7
db $7F,$6F,$77,$7C,$39,$5E,$79,$71   ; 8..F
```

A `show_digit` a `DISPLY` (`$84`) portra írja a mintát, majd egy rövid jelet ad a beeperre (`out (BEEPER), 1`), hogy a felhasználó lássa a váltást.

---

## 6. A MIDI-konverter (`midi-converter.py`)

Ez a Python szkript a legfontosabb eszköz: MIDI → Z80 assembly.

### 6.1 Adatszerkezetek

- **`Note`** – `pitch`, `start` (10 ms), `length` (10 ms). Kiegészítve: `original_length`, `original_delay`, `original_full`, `delay`, `full`.
- **`RawNote`** – `pitch`, `on_tick`, `off_tick` (MIDI tickben).
- **`Loop`** – `base_index`, `end_index`, `loop_index`, `loop_distance`, `loop_count`, `gain`.

### 6.2 `parse_midi`

1. Beolvassa a `MThd` fejlécet (formátum, track szám, division).
2. Végigmegy minden `MTrk` chunkon:
   - `delta-time` változó hosszúságú kódolás (`read_varlen`),
   - `running status` kezelése,
   - meta eventek: `$51` (tempo, 3 bájt µs/negyed), `$2F` (track vége),
   - sysex események átugrása,
   - `$90` Note On (vel > 0 = nyitás, vel = 0 = zárás),
   - `$80` Note Off,
   - `$A0`, `$B0`, `$E0` (2 bájtos) és `$C0`, `$D0` (1 bájtos) átugrása.
3. A nyitott hangokat a track végén zárja.
4. **Tempo map** építése, majd egy **globális tempo-korrekció** (`TEMPO_SCALE_ADJUSTMENT = 0.1`, azaz ±1%) megkeresése, ami minimalizálja a hangvégpontok 10 ms-os rácsra kerekítésének négyzetes hibáját. Ez a hangok kvantálási pontosságát javítja.
5. `tick_to_10ms` függvény a tempó-térkép alapján.

### 6.3 `normalize`

Minden hangra kiszámolja:

- `delay` = a következő hang kezdete − a hang vége,
- `full` = hossz + delay.

Megkeresi a legkisebb nem-nulla `delay`-t (`min_delay`).

### 6.4 `collect_song_data`

Ez állítja elő a zeneszám-adatot (`song_data` lista). A lépések:

1. `MUSIC_STAC` + `min_delay` – alapértelmezett staccato hossz.
2. Minden hangra:
   - Ha `delay == min_delay`: `req_length = full`, `req_stac = 1` (staccato).
   - Különben: `req_length = length`, `req_stac = 0`.
   - Ha `req_length > 120`: `SET_DELAY + 120` blokkokra bontás.
   - Ha `actual_length != req_length`: `SET_DELAY + req_length`.
   - Kiírja: `pitch + stac0` vagy `pitch + stac1`.
   - Ha `req_stac == 0` és `delay != 0`: a `delay`-t is kiírja `SET_DELAY`-jel (120-as blokkokban), majd `rest`-et.
3. A végén `MUSIC_END`.

A `pitch_correction = -44` a MIDI hangszám → belső pitch index konverzió (a MIDI A4 = 69, a belső A4 = 25, különbség 44).

### 6.5 `find_loops`

Ez a projekt egyik legérdekesebb algoritmusa. A **már legenerált byte-szekvenciában** keres ismétlődő blokkokat, mert a `MUSIC_LOOP` utasítás bájtokra hivatkozik, nem zenére.

#### `find_loops_collect`

Minden `unit_size`-ra 1-től `total_count/2`-ig, minden `base_index`-re:

- végigpróbálja a `base_index`-tól induló `unit_size` hosszú blokkot,
- keresi a következő előfordulását (`check_index`) ugyanilyen blokkal,
- ha talál, `streak`-et növel,
- `gain = streak × unit_size − 2` (2 bájt a `MUSIC_LOOP` + param),
- ha `gain > 0`, felveszi a loopot a listára.

A `strip_data` a kommenteket (`;`) és szóközöket levágja, hogy a hasonlítás pontos legyen.

#### `find_loops_select`

**Súlyozott intervallum-ütemezés** dinamikus programozással:

- `best[i]` = maximális gain az első `i` bájtig,
- `by_end[end_index]` = az `end_index`-nél végződő loopok,
- `choice[i]` = az a loop, ami javította `best[i]`-t.

A visszakövetés megadja a kiválasztott loopokat, amelyek **nem fednek át** egymással.

#### `arrange_selected_loops`

A kiválasztott loopokat `loop_index` szerint rendezi, hogy a `render_song_data` tudja őket alkalmazni.

### 6.6 `render_song_data`

Sorban kiírja a `song_data` elemeit, de:

- A `comment_data`-ból beszúrja a megjegyzéseket.
- Ha az aktuális index egy `loop_index`, akkor kiírja:

```
db MUSIC_LOOP ; loop_index=... count=... skip=... gain=...
db ((count - 2) * 16) + (loop_distance - 1)
```

majd `index = loop.end_index`, és folytatja.

### 6.7 `render_histogram`

A végén egy kommentbe kiírja a hanghossz-eloszlást (hány hang hosszú, milyen eloszlásban). Ez debug/optimalizálási célokat szolgál.

---

## 7. A kisegítő szkriptek

### 7.1 `lister.py`

Bemenet: szóközzel/newline-nal elválasztott `.asm` fájlnevek. Kimenet:

```
songcount: equ N

songlist:
    dw songlist - 1      ; "nulladik" elem: sentinel
    dw <song1_cimke>
    dw <song2_cimke>
    ...
```

A `songlist - 1` sentinel miatt a `menu` logika egyszerű: ha `a >= songcount+1`, akkor érvénytelen; egyébként `a*2` indexszel a `songlist`-ből olvas.

A címke a fájlnévből származik: az első 4 karakterben lévő `-` levágása, majd a többi `-` `_`-re cserélése (Z80 assembly azonosító).

### 7.2 `quoter.py`

A menü szövegét generálja a Spectrum képernyőre. Minden sor:

```
db "...", 10
```

A menü formátuma:

```
buzzz80 - <bundle_név>     (középre igazítva)
------------------------
1: <song1_név>
2: <song2_név>
...
Designed for South Cross board
This SNA is only a dev tool
    github.com/ern0/buzzz80
            & @tothrick
```

Legfeljebb 16 dal lehet egy bundle-ben (a `db "..."` sorok száma miatt – ez a `quoter.py` saját korlátja).

### 7.3 `bin2hex.py`

Intel HEX formátum:

- 16 bájtos rekordok,
- cím big-endian,
- `$00` rekordtípus (data),
- checksum = `(-sum(rec)) & $FF`,
- végül `:00000001FF` (EOF).

### 7.4 `sna-builder.py`

48K `.sna` snapshot építése:

1. 48 KB RAM-ot allokál (0x4000..0xFFFF).
2. A kódot a `start` címre másolja.
3. A verem tetejére (`sp_stored = (sp - 2) & $FFFF`) beírja a PC-t (kis-endian).
4. Fejléc: I, HL', DE', BC', AF', HL, DE, BC, IY, IX, IFF2, R, AF, SP, IM, border.
5. Kiírja a fejlécet + RAM-ot.

A trükk: a `.sna` loader a verem tetejéről `RET`-tel "tér vissza" a `start`-ra, ezért kell a PC-t a `SP` fölé tenni.

### 7.5 `strip.py`

A cél-`.asm`-ből eltávolítja a fel nem használt `PITCH_INDEX_nn` sorokat:

1. Végigmegy a sorokon, és a `stac` + `PITCH_INDEX_` mintázatú sorokból kigyűjti a használt indexeket.
2. A `PITCH_INDEX_`-et tartalmazó sorokat csak akkor tartja meg, ha az index használt.

Ez azért működik, mert a konverter a `PITCH_INDEX_nn`-t **kommentbe** teszi (`; PITCH_INDEX_nn`), és a `strip.py` ezt olvassa vissza.

### 7.6 `stat.py`

A `db `-vel kezdődő sorokat számolja össze bundle-önként és dalonként, és egy táblázatot ír ki. Hasznos a bináris méret becsléséhez.

### 7.7 `cleanup.py`

A build végén eltávolítja az elavult kimeneteket. Részletek:

- `bin/*` – ha a bundle név már nem létezik,
- `tmp/target/**/*.asm` – ha a bundle már nincs,
- `tmp/song/**/*.asm` – ha a dal (`.mid`) már nincs,
- üres `tmp/song/*/` könyvtárak törlése.

---

## 8. Hogyan áll össze a teljes lánc?

1. **`./build.sh`** → `make all`.
2. A makefile minden bundle-höz:
   - **`midi-converter.py`** legenerálja a `tmp/song/<bundle>/<song>.asm` fájlokat.
   - **`cat`** összefűzi: `spectrum.asm` (vagy `scross.asm`) + `player.asm` + song `.asm`-ek.
   - **`lister.py`** hozzáadja a `songcount` és `songlist` táblát.
   - **`quoter.py`** hozzáadja a `message:` szöveget (csak Spectrum).
   - **`stat.py`** statisztikát ír.
   - **`strip.py`** eltávolítja a nem használt pitch-táblázat sorokat.
   - **`z80asm`** legyártja a `.bin`-t (Southern Cross, `$2000`).
   - **`bin2hex.py`** `.hex`-et csinál.
   - **`sna-builder.py`** `.sna`-t csinál (Spectrum, `$8000`).
3. **`cleanup.py`** takarít.

Futtatás:

- **Spectrum**: `./launch.sh` (Fuse emulátorral), majd a menüben `1`..`N` billentyűkkel választható a dal.
- **Southern Cross**: a `.hex`-et fel kell tölteni a boardra, a keypadon `0`..`F` közül lehet választani (max. 16 dal, `0` = stop).

---

## 9. Erősségek és figyelemre méltó megoldások

1. **Cikluspontos beeper-generálás** – a `play_tick` minden T-state-je ki van számolva. A `fine` 24-féle értéke két trükkel (NOP-szán és 5 bájtos változatok) valósul meg, ami kis kódméret mellett is nagy felbontást ad.
2. **Páros félperiódus-kerekítés** – megakadályozza a "félig maradt" beeper kattanását a hangok között.
3. **Tempo-korrekció** – a ±1%-os globális tempó-hangolás csökkenti a 10 ms-os rácsra kerekítés hibáját, ami hallhatóan javítja a ritmusérzetet.
4. **Dinamikus programozásos loop-keresés** – a `find_loops_select` a súlyozott intervallum-ütemezés klasszikus algoritmusa, ami optimális tömörítést ad.
5. **Loopok a generált byte-folyamon** – nem zenei szinten, hanem a tényleges adaton, ami a `MUSIC_LOOP` utasítás szemantikájából fakad.
6. **Két platform, egy motor** – a `player.asm` közös, csak a belépési pontok és a portok különböznek.
7. **Nincs ROM-függés** – a Spectrum verzió a karakterkészletet a ROM-ból olvassa, de nem hívja meg a ROM rutinjait, így a `.sna` önállóan fut.
8. **Öntakarító build** – a `cleanup.py` eltávolítja az elavult kimeneteket, így a `bin/` mindig konzisztens a `midi/`-vel.
9. **Intel HEX és `.sna` kimenet** – mindkét platformon azonnal futtatható.

---

## 10. Korlátok és potenciális fejlesztések

- **Monofonikus** – egyszerre csak egy hang szól. Akkordok nem lehetségesek.
- **Max. 16 dal bundle-enként** – a `quoter.py` és a menü miatt (a `$0F` felső korlát a keypad miatt is).
- **A loopok nem ágyazhatók** – a `MUSIC_LOOP` csak egy szintű.
- **A `MUSIC_LOOP` body hossza max. 16 bájt** (alsó nibble + 1).
- **A `MUSIC_LOOP` menetszáma max. 17** (felső nibble + 2).
- **A `strip.py` csak a `PITCH_INDEX_` kommentekre hagyatkozik** – ha a konverter formátuma változik, a strip elromolhat.
- **A `cleanup.py` fájlnév-alapú** – ha egy bundle-nek nincs `.mid`-je, de van `.asm`-je, azt törli.
- **A `find_loops_collect` O(n³)** – nagy zeneszámoknál lassú lehet.
- **A `TEMPO_SCALE_ADJUSTMENT` fix 0.1** – nem adaptív.
- **A `pitch_correction = -44` fix** – nem kezeli a nem 440 Hz-es hangolást.
- **A Southern Cross keypad `0` értéke** – a `get_key` 0-t ad vissza, ami a `songlist - 1` sentinel miatt "nincs dal", de a menü `cp songcount+1` ellenőrzése ezt nem zárja ki explicit módon (a `scross.asm`-ben a `0` a `cur_song`-ba kerül, ami a `play_music`-ot a sentinelre hívná – ez potenciális hiba, ha valaki `0`-t nyom).
- **Nincs `-j` biztonság** – a `make -j` párhuzamosítása miatt a `cleanup.py` versenyhelyzetbe kerülhet, ha több bundle párhuzamosan épül.

---

## 11. Összefoglalás

A **buzzz80** egy kifinomult, kis méretű retro-zenei eszközlánc, amelynek minden eleme egyetlen cél érdekében dolgozik: **MIDI zenét pixel-pontos időzítéssel lejátszani Z80-on, minél kisebb kódmérettel**. A ciklusszámláló beeper-generátor, a tempo-korrekció, a byte-szintű loop-tömörítés és a két platform közös motorja mind ezt a célt szolgálják. A kód jól tagolt, a szkriptek együttműködése átgondolt, és a `cleanup`/`strip`/`stat` segédeszközök a hosszú távú karbantarthatóságot biztosítják.
