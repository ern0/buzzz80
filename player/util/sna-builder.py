#!/usr/bin/env python3

import sys, struct

bin_path, sna_path, start, sp = (
    sys.argv[1], sys.argv[2], int(sys.argv[3], 0), int(sys.argv[4], 0)
)

with open(bin_path, "rb") as f:
    code = f.read()

RAM_BASE = 0x4000
RAM_SIZE = 49152
RAM_END  = RAM_BASE + RAM_SIZE  # 0x10000

if start < RAM_BASE or start + len(code) > RAM_END:
    sys.exit(f"code at 0x{start:04X} (+{len(code)} bytes) does not fit in 48K RAM")

ram = bytearray(b'\x00' * RAM_SIZE)
ram[start - RAM_BASE : start - RAM_BASE + len(code)] = code

# 48K .sna stores PC on the emulated stack: SP must point at the two
# bytes containing PC; the loader pops them as PC and bumps SP by 2.
pc = start
sp_stored = (sp - 2) & 0xFFFF
ram[sp_stored - RAM_BASE]     = pc & 0xFF
ram[sp_stored + 1 - RAM_BASE] = (pc >> 8) & 0xFF

header = struct.pack(
    "<B 4H 3H 2H B B H H B B",
    0x00,        # I
    0x0000,      # HL'
    0x0000,      # DE'
    0x0000,      # BC'
    0x0000,      # AF'
    0x0000,      # HL
    0x0000,      # DE
    0x0000,      # BC
    0x0000,      # IY
    0x0000,      # IX
    0x00,        # IFF2
    0x00,        # R
    0x0000,      # AF
    sp_stored,   # SP -> pushed PC
    0x01,        # IM 1
    0x07,        # border white
)

with open(sna_path, "wb") as f:
    f.write(header)
    f.write(ram)

#print(f"[*]  Build complete: {sna_path} ({len(header) + len(ram)} bytes)")
