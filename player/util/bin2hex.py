#!/usr/bin/env python3
import sys

data = open(sys.argv[1], "rb").read()
addr = int(sys.argv[2], 0)
with open(sys.argv[3], "w", newline="\n") as out:
    for i in range(0, len(data), 16):
        chunk = data[i:i+16]
        rec = [len(chunk), (addr >> 8) & 0xFF, addr & 0xFF, 0] + list(chunk)
        csum = (-sum(rec)) & 0xFF
        out.write(":" + "".join(f"{b:02X}" for b in rec) + f"{csum:02X}\n")
        addr += len(chunk)
    out.write(":00000001FF\n")
