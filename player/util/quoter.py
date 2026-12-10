#!/usr/bin/env python3
"""Convert newline-separated filenames to ZX Spectrum assembly db strings."""

import os
import sys

def line(text = "", center=False):

    if center:
        c = " " * int((32 - len(text)) / 2)
    else:
        c = ""

    print('\tdb "' + c + text + '", 10');

def sepa(name):

    line("-" * (len(name) + 10), True)

def main():

    if len(sys.argv) < 2:
        print("Quotes filenames and makes db data, adds arg1 as title")
        sys.exit(1)

    name = os.path.basename(sys.argv[1]).replace(".asm","")

    line()
    line(f"buzzz80 - {name}", True)
    line()

    i = 1
    filenames = sys.stdin.read().split()
    for filename in filenames:
        if i > 16:
            name = os.path.basename(sys.argv[0])
            sys.stderr.write(f"{name}: *** ERROR *** Too many files in bundle\n")
            exit(1)
        stem, _extension = os.path.splitext(filename)
        idx = stem.find('-', 0, 4)
        if idx != -1:
            stem = stem[idx + 1:]

        # songs with Nokia 6110 or non-ringone length are marked with these postfixes
        stem = stem.replace("_6110", "")
        stem = stem.replace("_long", "")

        stem = stem[:29]

        if len(filenames) == 1:
            line(stem, True)
        else:
            line(f"{i:X}: {stem}")

        i += 1

    line()
    line("Designed for South Cross board", True)
    line("This SNA is only a dev tool", True)
    line()
    line("    github.com/ern0/buzzz80")
    line("            & @tothrick")

if __name__ == "__main__":
    main()
