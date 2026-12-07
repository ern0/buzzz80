#!/usr/bin/env python3
"""Convert newline-separated filenames to ZX Spectrum assembly db strings."""

import os
import sys


def main():

    songs = sys.stdin.read().split()

    print(f"\nsongcount: equ {len(songs)}\n")
    print("songlist:")
    print(f"\tdw songlist - 1")

    for filename in songs:
        stem, _extension = os.path.splitext(filename)
        idx = stem.find('-', 0, 4)   # search only in s[0:4]
        if idx != -1:
            stem = stem[idx + 1:]
        stem = stem.replace("-", "_")

        print(f"\tdw {stem}")

if __name__ == "__main__":
    main()
