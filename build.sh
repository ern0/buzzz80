#!/bin/bash
clear
set -e

function main {
    BASE=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )

    cd player
    build_sna beep
    build_bin beep 0x0000
}

function build_bin {

    # --- Assemble to raw binary, replace all '$8000' or '0x8000' with '$2' ---

    SRC="$1.asm"
    TMP="$1-bin.asm"
    BIN="$1.bin"
    ORG=$(($2))

    ENTRY=`echo $2 | sed -E 's/0[xX]/\$/g'`
    echo "[*] Assembling $SRC, entry: $ENTRY..."
    cat \
        $SRC \
        | sed -E "s/(0[xX]8000|\\\$8000|8000[hH]?)/$2/gI" \
        | sed -E 's/^([[:space:]]*)([[:alnum:]_]+)([[:space:]]+)([Ee][Qq][Uu])/\1\2:\3\4/' \
        > $TMP
    z80asm -o "$BIN" -i $TMP
    rm -f $TMP

    SIZE=$(stat -c %s "$BIN")
    echo "[*]  $BIN size: $SIZE bytes ($(printf '$%04X' $((ORG + SIZE - 1))) last addr)"

}

function build_sna {

    SRC="$1.asm"
    TMP="$1-sna.asm"
    BIN="$1-sna.bin"
    SNA="$1.sna"
    ORG=0x8000
    START=$ORG
    STACK_TOP=$((0xFF40))   # stack pointer (below the UDG area, safe)

    # --- 1. Assemble to raw binary ---
    ENTRY=`echo $ORG | sed -E 's/0[xX]/\$/g'`
    echo "[*] Assembling $SRC, entry: $ENTRY..."
    cat \
        $SRC \
        | sed -E 's/^([[:space:]]*)([[:alnum:]_]+)([[:space:]]+)([Ee][Qq][Uu])/\1\2:\3\4/' \
        > $TMP
    z80asm -o "$BIN" -i $TMP
    rm -f $TMP

    SIZE=$(stat -c %s "$BIN")
    echo "[*]  $BIN size: $SIZE bytes ($(printf '$%X' $((ORG + SIZE - 1))) last addr)"

    # --- 2. Build a 48K .sna snapshot ---
    echo "[*] Building $SNA..."

    python3 - "$BIN" "$SNA" "$START" "$STACK_TOP" <<PYTHON
import sys, struct

bin_path, sna_path, start, sp = sys.argv[1], sys.argv[2], int(sys.argv[3], 0), int(sys.argv[4], 0)

with open(bin_path, "rb") as f:
    code = f.read()

# 48K RAM image: 0x4000 .. 0xFFFF (49152 bytes)
RAM_BASE = 0x4000
RAM_SIZE = 49152
RAM_END  = RAM_BASE + RAM_SIZE   # 0x10000

if start < RAM_BASE or start + len(code) > RAM_END:
    sys.exit(f"code at 0x{start:04X} (+{len(code)} bytes) does not fit in 48K RAM")

ram = bytearray(b'\x00' * RAM_SIZE)

# Copy code into the RAM image
ram[start - RAM_BASE : start - RAM_BASE + len(code)] = code

# In a 48K .sna, PC is stored on the emulated stack: the header SP must
# point AT the two bytes that contain the PC. The loader reads those two
# bytes as PC and then increments SP by 2.
pc = start
sp_stored = (sp - 2) & 0xFFFF
ram[sp_stored - RAM_BASE]     = pc & 0xFF
ram[sp_stored + 1 - RAM_BASE] = (pc >> 8) & 0xFF

# SNA header (27 bytes):
#   I, HL', DE', BC', AF', HL, DE, BC, IY, IX, IFF2, R, AF, SP, IM, border
# 16 fields, 27 bytes total.
header = struct.pack(
    "<B 4H 3H 2H B B H H B B",
    0x00,          # I
    0x0000,        # HL'
    0x0000,        # DE'
    0x0000,        # BC'
    0x0000,        # AF'
    0x0000,        # HL
    0x0000,        # DE
    0x0000,        # BC
    0x0000,        # IY
    0x0000,        # IX
    0x00,          # IFF2 (interrupts disabled)
    0x00,          # R
    0x0000,        # AF  (A=0, F=0)
    sp_stored,     # SP (points at the pushed PC)
    0x01,          # IM 1
    0x07,          # border (white)
)

with open(sna_path, "wb") as f:
    f.write(header)
    f.write(ram)

print(f"[*]  Build complete: {sna_path} ({len(header) + len(ram)} bytes)")
PYTHON

    rm -f $BIN
}

main "$@"
