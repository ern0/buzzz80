#!/usr/bin/env python3

import sys
import os
import struct
from dataclasses import dataclass
from collections import OrderedDict

TEMPO_SCALE_ADJUSTMENT = 0.1

LOOP_MAX_PASSES = 17
LOOP_MAX_BODY_SIZE = 16

@dataclass
class Note:
    """A single note with pitch, start time (10ms units), and length (10ms units)."""
    pitch: int
    start: int
    length: int

    @property
    def end(self) -> int:
        return self.start + self.length

    def __repr__(self):
        return f"Note(pitch={self.pitch}, start={self.start}, length={self.length})"

    def hash(self):
        return f"{self.pitch:02d}:{self.length:02d}:{self.delay:02d}"

@dataclass
class RawNote:
    """A note as read from MIDI, in ticks (pitch, on_tick, off_tick)."""
    pitch: int
    on_tick: int
    off_tick: int

    def to_note(self, tick_to_10ms) -> Note:
        start = tick_to_10ms(self.on_tick)
        end = tick_to_10ms(self.off_tick)
        length = end - start
        if length <= 0:
            length = 1
        return Note(pitch=self.pitch, start=start, length=length)

@dataclass
class Loop:
    base_index: int
    end_index: int
    loop_index: int
    loop_distance: int
    loop_count: int
    gain: int


class MidiConverter:

    def read_varlen(self, data, pos):
        """Read a MIDI variable-length quantity. Returns (value, new_pos)."""
        value = 0
        while True:
            b = data[pos]
            pos += 1
            value = (value << 7) | (b & 0x7F)
            if not (b & 0x80):
                break
        return value, pos

    def parse_midi(self):

        self.notes = []

        with open(self.midi_file_name, "rb") as f:
            data = f.read()

        # --- Header chunk ---
        if data[0:4] != b'MThd':
            raise ValueError("Not a MIDI file (missing MThd)")
        header_len = struct.unpack(">I", data[4:8])[0]
        fmt, ntrks, division = struct.unpack(">HHH", data[8:14])
        pos = 8 + header_len

        #print(f"Format {fmt}, {ntrks} track(s), division {division}")

        tempo_events = []  # (abs_tick, us_per_quarter)
        raw_notes = []     # list of RawNote

        # --- Track chunks ---
        for trk_idx in range(ntrks):
            if data[pos:pos+4] != b'MTrk':
                raise ValueError(f"Missing MTrk at track {trk_idx}")
            trk_len = struct.unpack(">I", data[pos+4:pos+8])[0]
            pos += 8
            end_pos = pos + trk_len
            abs_tick = 0
            running_status = None
            open_notes = {}  # (channel, pitch) -> abs_tick_on

            while pos < end_pos:
                delta, pos = self.read_varlen(data, pos)
                abs_tick += delta

                status = data[pos]
                if status & 0x80:
                    pos += 1
                    running_status = status
                else:
                    status = running_status

                if status is None:
                    raise ValueError("Data byte with no running status")

                event_type = status & 0xF0
                channel = status & 0x0F

                if status == 0xFF:
                    meta_type = data[pos]; pos += 1
                    meta_len, pos = self.read_varlen(data, pos)
                    meta_data = data[pos:pos+meta_len]; pos += meta_len
                    if meta_type == 0x51 and meta_len == 3:
                        us_per_quarter = (meta_data[0] << 16) | (meta_data[1] << 8) | meta_data[2]
                        tempo_events.append((abs_tick, us_per_quarter))
                    elif meta_type == 0x2F:
                        break
                elif status in (0xF0, 0xF7):
                    sysex_len, pos = self.read_varlen(data, pos)
                    pos += sysex_len
                elif event_type == 0x90:
                    pitch = data[pos]; vel = data[pos+1]; pos += 2
                    if vel > 0:
                        open_notes[(channel, pitch)] = abs_tick
                    else:
                        self._close_note(open_notes, raw_notes, channel, pitch, abs_tick)
                elif event_type == 0x80:
                    pitch = data[pos]; data[pos+1]; pos += 2
                    self._close_note(open_notes, raw_notes, channel, pitch, abs_tick)
                elif event_type in (0xA0, 0xB0, 0xE0):
                    pos += 2
                elif event_type in (0xC0, 0xD0):
                    pos += 1
                else:
                    raise ValueError(f"Unknown status 0x{status:02X}")

            # Close any notes still open at end of track
            for (ch, pitch), on_tick in list(open_notes.items()):
                self._close_note(open_notes, raw_notes, ch, pitch, abs_tick)

            pos = end_pos

        # --- Convert ticks to 10 ms units using tempo map ---
        tempo_events.sort()
        if not tempo_events or tempo_events[0][0] != 0:
            tempo_events.insert(0, (0, 500000))

        # Build tempo map
        tempo_map = []
        for t, us in tempo_events:
            if tempo_map and tempo_map[-1][0] == t:
                tempo_map[-1] = (t, us)
            else:
                tempo_map.append((t, us))

        # A small global tempo correction can reduce rounding error when the
        # output is quantized to 10 ms. Choose the closest fit within 1% by
        # minimizing the squared distance of note endpoints to that grid.
        endpoints = [tick for note in raw_notes for tick in (note.on_tick, note.off_tick)]
        if endpoints:
            def unrounded_time(tick):
                us_total = 0.0
                last_tick = 0
                us_per_quarter = tempo_map[0][1]
                for seg_tick, seg_us in tempo_map:
                    if tick <= seg_tick:
                        break
                    us_total += (min(tick, seg_tick) - last_tick) * us_per_quarter / division
                    last_tick = seg_tick
                    us_per_quarter = seg_us
                if tick > last_tick:
                    us_total += (tick - last_tick) * us_per_quarter / division
                return us_total

            endpoint_times = [unrounded_time(tick) for tick in endpoints]
            tempo_scale = min(
                (1.0 - TEMPO_SCALE_ADJUSTMENT + i * 0.0001 for i in range(201)),
                key=lambda scale: sum(
                    (time_us * scale / 10000.0 - round(time_us * scale / 10000.0)) ** 2
                    for time_us in endpoint_times
                ),
            )
            tempo_map = [(tick, us * tempo_scale) for tick, us in tempo_map]

        def tick_to_10ms(tick):
            us_total = 0.0
            last_tick = 0
            us_per_quarter = tempo_map[0][1]
            for (seg_tick, seg_us) in tempo_map:
                if tick <= seg_tick:
                    break
                end = min(tick, seg_tick)
                ticks = end - last_tick
                us_total += ticks * us_per_quarter / division
                last_tick = seg_tick
                us_per_quarter = seg_us
            if tick > last_tick:
                us_total += (tick - last_tick) * us_per_quarter / division
            return int(round(us_total / 10000.0))

        # Convert RawNote -> Note and sort
        notes = [rn.to_note(tick_to_10ms) for rn in raw_notes]
        notes.sort(key=lambda n: (n.start, n.pitch))
        self.notes = notes

    def _close_note(self, open_notes, raw_notes, channel, pitch, off_tick):
        key = (channel, pitch)
        if key in open_notes:
            on_tick = open_notes.pop(key)
            raw_notes.append(RawNote(pitch=pitch, on_tick=on_tick, off_tick=off_tick))

    def add_song_data(self, text=""):
        self.song_data.append(text)

    def render(self, text=""):
        self.file.write(str(text) + "\n")

    def render_data(self, text):
        self.render(f"\tdb {text}")

    def render_comm(self, text = ""):
        self.render(self.comment(text))

    def comment(self, text = ""):

        if text !="":
            text += " "
        sepa = "-" * (64 - len(str(text)))
        line = f"; {text}{sepa}"

        return line

    def render_comment(self, text = ""):

        line = self.comment(text)

        index = len(self.song_data)
        self.comment_data[index] = line

    def render_label(self):

        label = os.path.basename(self.asm_file_name)
        label = label.replace(".asm", "")

        idx = label.find('-', 0, 4)
        if idx != -1:
            label = label[idx + 1:]
        label = label.replace("-", "_")

        self.render(f"{label}:\n")

    def main(self):

        if len(sys.argv) < 3:
            name = os.path.basename(sys.argv[0])
            print(f"usage: {name} <song.mid> <song.asm>")
            sys.exit(1)

        self.midi_file_name = sys.argv[1]
        self.asm_file_name = sys.argv[2]

        self.parse_midi()
        self.normalize()

        self.collect_song_data()

        self.file = open(self.asm_file_name, "w")

        self.find_loops()
        self.render_song_data()
        self.render_histogram()

        self.file.close()

    def normalize(self):

        self.min_delay = None
        for i, note in enumerate(self.notes):
            try:
                next_note = self.notes[i + 1]
                delay = next_note.start - note.end
            except IndexError:
                delay = 0

            note.original_length = note.length
            note.original_delay = delay
            note.original_full = note.length + delay

            note.delay = delay
            note.full = note.length + delay

            if self.min_delay is None or delay < self.min_delay and delay > 0:
                self.min_delay = delay

    def collect_song_data(self):

        self.song_data = []
        self.comment_data = {}

        self.add_song_data("MUSIC_STAC")
        self.add_song_data(self.min_delay)

        pitch_correction = -44
        actual_length = 1
        note_index = 0
        while note_index < len(self.notes):
            note = self.notes[note_index]

            self.render_comment(f"---- note_index = {note_index}")

            if note.delay == self.min_delay:
                req_length = note.full
                req_stac = 1
            else:
                req_length = note.length
                req_stac = 0

            while req_length > 120:
                self.add_song_data("SET_DELAY + 120")
                req_length -= 120
                p = note.pitch + pitch_correction
                self.add_song_data(f"{p} + stac0  ; PITCH_INDEX_{p:02d}")

            if actual_length != req_length:
                self.add_song_data(f"SET_DELAY + {req_length}")
                actual_length = req_length

            p = note.pitch + pitch_correction
            self.add_song_data(f"{p} + stac{req_stac}  ; PITCH_INDEX_{p:02d}")

            if req_stac == 0 and note.delay != 0:

                if note.delay == actual_length:
                    self.add_song_data(f"rest")

                elif note.delay <= 120:
                    self.add_song_data(f"SET_DELAY + {note.delay}")
                    actual_length = note.delay
                    self.add_song_data(f"rest")

                else:
                    self.add_song_data("SET_DELAY + 120")
                    actual_length = note.length

                    while note.delay >= 120:
                        self.add_song_data(f"rest")
                        note.delay -= 120

                    if note.delay != 0:
                        self.add_song_data(f"SET_DELAY + {note.delay}")
                        actual_length = note.length
                        self.add_song_data(f"rest")

            note_index += 1

        self.render_comment()
        self.add_song_data("MUSIC_END")

    def find_loops(self):

        self.debug = False

        if self.debug:
            self.find_loops_collect()
        else:
            self.find_loops_collect()

        self.find_loops_select()
        self.arrange_selected_loops()

    def strip_data(self, text):

        text = str(text)
        if ';' in text:
            text = text.split(';')[0]

        text = text.replace(" ", "")
        text = text.strip()

        return text

    def find_loops_collect(self, unit_size_limit=None, base_start=None, base_end=None):

        self.loops = []

        total_count = len(self.song_data)
        if self.debug:
            print(f"total_count: {total_count}")

        if unit_size_limit is None:
            unit_size_limit = int(total_count / 2 + 1)
        unit_size_limit = min(unit_size_limit, LOOP_MAX_BODY_SIZE)
        if base_start is None:
            base_start = 0
        if base_end is None:
            base_end = total_count

        if self.debug:
            print_index = 0
            for base_index in range(base_start, base_end):

                print(f" [{base_index:02d}]{self.song_data[base_index]}", end="")
                if print_index < 4 and base_index != base_end - 1:
                    print(" -", end="")

                print_index += 1
                if print_index == 5:
                    print_index = 0
                    print()
            if print_index != 0:
                print()
            print()

        for unit_size in range(1, min(unit_size_limit + 1, int((base_end - base_start) / 2 + 1))):
            if self.debug:
                print(f"######## unit_size={unit_size} ########")

            for base_index in range(base_start, base_end - unit_size - unit_size + 1):
                if self.debug:
                    print(f"  ==== unit_size={unit_size} base_index={base_index} ====")

                streak = 0
                for check_index in range(base_index + unit_size, base_end - unit_size + 1, unit_size):
                    if self.debug:
                        print(f"    -- unit_size={unit_size} base_index={base_index} check_index={check_index} --")

                    match = True
                    for unit_elem_pointer in range(0, unit_size):
                        base_elem = self.strip_data(self.song_data[base_index + unit_elem_pointer])
                        check_elem = self.strip_data(self.song_data[check_index + unit_elem_pointer])
                        compare = base_elem == check_elem
                        if self.debug:
                            print(f"       | check_index={check_index} ptr={unit_elem_pointer} [ base=\"{base_elem}\" check=\"{check_elem}\" ] match={compare}")
                        if not compare:
                            match = False
                            break

                    if match:
                        streak += 1

                        end_index = check_index + unit_size
                        loop_index = base_index + unit_size
                        loop_distance = unit_size
                        loop_count = streak + 1
                        gain = streak * unit_size - 2  # loop instruction size is 2

                        if gain > 0 and loop_count <= LOOP_MAX_PASSES:
                            loop = Loop(base_index, end_index, loop_index, loop_distance, loop_count, gain)
                            self.loops.append(loop)
                            if self.debug:
                                print(f"    LOOP: loop_index={loop_index} loop_distance={loop_distance} loop_count={loop_count} gain={gain}")
                        else:
                            if self.debug:
                                print(f"       * unit_size={unit_size} base_index={base_index} check_index={check_index} streak={streak} gain={gain}")

                    else:
                        if self.debug:
                            print(f"       * unit_size={unit_size} base_index={base_index} check_index={check_index} match={match}")
                        break

    def find_loops_select(self):

        if len(self.loops) == 0:
            return 0

        if self.debug:
            for loop in self.loops:
                print(loop)
            print("--")

        n = max(loop.end_index for loop in self.loops)

        by_end = {}
        for loop in self.loops:
            by_end.setdefault(loop.end_index, []).append(loop)

        best = [0] * (n + 1)        # best[i] = max total gain using notes [0, i)
        choice = [None] * (n + 1)   # loop ending at i that improved best[i], if any

        for i in range(1, n + 1):
            best[i] = best[i - 1]
            for loop in by_end.get(i, ()):
                value = best[loop.base_index] + loop.gain
                if value > best[i]:
                    best[i] = value
                    choice[i] = loop

        selected = []
        i = n
        while i > 0:
            loop = choice[i]
            if loop is None:
                i -= 1
            else:
                selected.append(loop)
                i = loop.base_index
        selected.reverse()

        if self.debug:
            print(f"selected {len(selected)} of {len(self.loops)} loops, total gain {best[n]}")
            for loop in selected:
                print(loop)

        self.loops = selected
        return best[n]

    def arrange_selected_loops(self):

        self.arranged_loops = {}

        if len(self.loops) == 0:
            return

        for loop in self.loops:
            self.arranged_loops[loop.loop_index] = loop

    def render_song_data(self):

        self.render_label()
        self.render_comment()

        index = 0
        while index < len(self.song_data):

            if index in self.comment_data:
                line = self.comment_data[index]
                self.render(line)

            if index in self.arranged_loops:
                loop = self.arranged_loops[index]
                self.render_comm("---- loop")
                self.render_data(f"MUSIC_LOOP ; loop_index={loop.base_index} count={loop.loop_count} skip={loop.end_index} gain={loop.gain}")
                self.render_data(f"(({loop.loop_count} -2) * 16) + ({loop.loop_distance} -1)")
                index = loop.end_index
                self.render_comm()
                continue

            self.render(f"\t; data_index = {index}")

            data = self.song_data[index]
            self.render_data(data)

            index += 1

        self.render()

    def render_histogram(self):

        self.render("; Note length histogram (loops expanded)")
        self.render(";")
        hist = OrderedDict()
        for i, note in enumerate(self.notes):

            length = note.original_length
            delay = note.original_delay
            full = note.original_full

            hist[length] = hist.get(length, 0) + 1

        hist = OrderedDict(sorted(hist.items()))

        for length, count in hist.items():
            self.render(f"; {length:>6}: {'#' * count} {count}")

if __name__ == "__main__":
    (MidiConverter()).main()
