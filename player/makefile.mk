# Makefile
#
# Usage:
#   make sna      -> build player/beep.sna
#   make bin      -> build player/beep.bin  (at 0x0000)
#   make all      -> both
#   make clean    -> remove outputs

SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c

# --- Config ---------------------------------------------------------------
ROOT        := $(abspath $(dir $(lastword $(MAKEFILE_LIST)))/..)
PLAYER_DIR  := $(ROOT)/player
SRC         := $(PLAYER_DIR)/src/beep.asm

BIN         := $(PLAYER_DIR)/bin/beep.ram.bin
BIN_ORG     := 0x2000

SNA         := $(PLAYER_DIR)/bin/beep.sna
SNA_ORG     := 0x8000
STACK_TOP   := 0xFF40
SNA_BUILDER := $(PLAYER_DIR)/util/build-sna.py

# --- Tools ----------------------------------------------------------------
Z80ASM     := z80asm
PYTHON     := python3
WC         := wc

# --- Phony ----------------------------------------------------------------
.PHONY: all sna bin clean

all: bin sna

sna: $(SNA)
bin: $(BIN)

# --- BIN target -----------------------------------------------------------
# Assemble to raw binary, replacing all '$8000' / '0x8000' / '8000h'
# with the literal ORG value, and fixing up EQUs to labels.
$(BIN): $(SRC)
	@echo "[*] Assembling $<, entry: \$$$$(printf '%04X' $(BIN_ORG))..."
	@tmp="$@.tmp.asm"; \
	cat "$<" \
	  | sed -E "s/(0[xX]8000|\\\$$8000|8000[hH]?)/$(BIN_ORG)/gI" \
	  | sed -E 's/^([[:space:]]*)([[:alnum:]_]+)([[:space:]]+)([Ee][Qq][Uu])/\1\2:\3\4/' \
	  > "$$tmp"; \
	$(Z80ASM) -o "$@" -i "$$tmp"; \
	rm -f "$$tmp"
	@size=$$($(WC) -c < "$@"); \
	size=$$(echo "$$size" | tr -d ' '); \
	echo "[*]  $@ size: $$size bytes (\$$$$(printf '%04X' $$(( $(BIN_ORG) + size - 1 ))) last addr)"

# --- SNA target -----------------------------------------------------------
$(SNA): $(SRC) $(SNA_BUILDER)
	@echo "[*] Assembling $<, entry: \$$$$(printf '%04X' $(SNA_ORG))..."
	@tmp="$@.tmp.asm"; \
	cat "$<" \
	  | sed -E 's/^([[:space:]]*)([[:alnum:]_]+)([[:space:]]+)([Ee][Qq][Uu])/\1\2:\3\4/' \
	  > "$$tmp"; \
	$(Z80ASM) -o "$@.bin" -i "$$tmp"; \
	rm -f "$$tmp"
	@size=$$($(WC) -c < "$@.bin"); \
	size=$$(echo "$$size" | tr -d ' '); \
	echo "[*]  $@.bin size: $$size bytes (\$$$$(printf '%X' $$(( $(SNA_ORG) + size - 1 ))) last addr)"
	@echo "[*] Building $@..."
	@$(PYTHON) $(SNA_BUILDER) "$@.bin" "$@" $(SNA_ORG) $(STACK_TOP)
	@rm -f "$@.bin"

# --- Clean ----------------------------------------------------------------
clean:
	rm -f $(BIN) $(SNA) $(PLAYER_DIR)/*.tmp.asm $(PLAYER_DIR)/*.sna.bin
