#!/usr/bin/env python3

import sys
import os

class MidiConverter:

    def main(self):

        if len(sys.argv) < 3:
            name = os.path.basename(sys.argv[0])
            print(f"usage: {name} <song.mid> <song.asm>")
            sys.exit(1)

        self.midi_file_name = sys.argv[1]
        self.asm_file_name = sys.argv[2]



        with open(self.asm_file_name, "w") as f:
            f.write(f"db \"{self.midi_file_name} -> {self.asm_file_name}\"\n")
        #     f.write("\tdb MUSIC_END\n")

if __name__ == "__main__":
    (MidiConverter()).main()
