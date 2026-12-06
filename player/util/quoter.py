#!/usr/bin/env python3
"""Convert newline-separated filenames to ZX Spectrum assembly db strings."""

import os
import sys


def main():
    for filename in sys.stdin.read().split():
        stem, _extension = os.path.splitext(filename)
        print(f'\tdb "{stem}",10')


if __name__ == "__main__":
    main()
