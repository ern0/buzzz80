# Build player.asm with every matching song in src/*.song.asm.
# Each song produces player/<name>.ram.bin and player/<name>.sna.

SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c

ROOT           := $(abspath $(dir $(lastword $(MAKEFILE_LIST)))/..)
PLAYER_DIR     := $(ROOT)/player
SRC_DIR        := $(PLAYER_DIR)/src
MIDI_DIR       := $(PLAYER_DIR)/midi
PLAYER_SRC     := $(SRC_DIR)/player.asm
BIN_OUT_DIR    := $(PLAYER_DIR)/bin
SNA_OUT_DIR    := $(PLAYER_DIR)/bin
MIDI_FILES     := $(wildcard $(MIDI_DIR)/*.mid)
MIDI_SONG_SRCS := $(patsubst $(MIDI_DIR)/%.mid,$(SRC_DIR)/%.song.asm,$(MIDI_FILES))
SONG_SRCS      := $(wildcard $(SRC_DIR)/*.song.asm)
SONG_NAMES     := $(sort $(patsubst %.song.asm,%,$(notdir $(SONG_SRCS))) $(basename $(notdir $(MIDI_FILES))))
SONG_BINS      := $(addprefix $(BIN_OUT_DIR)/,$(addsuffix .ram.bin,$(SONG_NAMES)))
SONG_SNAS      := $(addprefix $(SNA_OUT_DIR)/,$(addsuffix .sna,$(SONG_NAMES)))

BIN_ORG        := 0x2000
BIN_ORG_ASM    := $$2000
SNA_ORG        := 0x8000
STACK_TOP      := 0xFF40
SNA_BUILDER    := $(PLAYER_DIR)/util/sna-builder.py
MIDI_CONVERTER := $(PLAYER_DIR)/util/midi-converter.py

Z80ASM      := z80asm
PYTHON      := python3
WC          := wc

.PHONY: all example1 sna bin midi clean

all: $(SONG_SNAS) $(SONG_BINS)
sna: $(SONG_SNAS)
bin: $(SONG_BINS)
midi: $(MIDI_SONG_SRCS)

# Keep generated assembly as a useful intermediate for later builds.
.SECONDARY: $(MIDI_SONG_SRCS)

$(SRC_DIR)/%.song.asm: $(MIDI_DIR)/%.mid $(MIDI_CONVERTER)
	@echo "[*] Converting $(notdir $<) to $(@F)..."
	@mkdir -p "$(@D)"
	@$(PYTHON) "$(MIDI_CONVERTER)" "$<" "$@"

$(BIN_OUT_DIR)/%.ram.bin: $(PLAYER_SRC) $(SRC_DIR)/%.song.asm
	@echo "[*] Assembling player.asm + $*.song.asm at $(BIN_ORG)..."
	@set -e; \
	mkdir -p "$(@D)"; \
	tmp="$@.tmp.asm"; normalized="$$tmp.norm"; \
	trap 'rm -f "$$tmp" "$$normalized"' EXIT; \
	cat "$(PLAYER_SRC)" "$(SRC_DIR)/$*.song.asm" > "$$tmp"; \
	sed -E 's/(0[xX]8000|[$$]8000|8000[hH]?)/$(BIN_ORG_ASM)/gI' "$$tmp" \
	  | sed -E 's/^([[:space:]]*)([[:alnum:]_]+)([[:space:]]+)([Ee][Qq][Uu])/\1\2:\3\4/' > "$$normalized"; \
	$(Z80ASM) -o "$@" -i "$$normalized"; \
	size=$$($(WC) -c < "$@"); size=$$(echo "$$size" | tr -d ' '); \
	echo "[*]  $(@F) size: $$size bytes"

$(SNA_OUT_DIR)/%.sna: $(PLAYER_SRC) $(SRC_DIR)/%.song.asm $(SNA_BUILDER)
	@echo "[*] Assembling player.asm + $*.song.asm at $(SNA_ORG)..."
	@set -e; \
	mkdir -p "$(@D)"; \
	tmp="$@.tmp.asm"; normalized="$$tmp.norm"; bin="$@.tmp.bin"; \
	trap 'rm -f "$$tmp" "$$normalized" "$$bin"' EXIT; \
	cat "$(PLAYER_SRC)" "$(SRC_DIR)/$*.song.asm" > "$$tmp"; \
	sed -E 's/^([[:space:]]*)([[:alnum:]_]+)([[:space:]]+)([Ee][Qq][Uu])/\1\2:\3\4/' "$$tmp" > "$$normalized"; \
	$(Z80ASM) -o "$$bin" -i "$$normalized"; \
	"$(SNA_BUILDER)" "$$bin" "$@" $(SNA_ORG) $(STACK_TOP) >/dev/null; \
	size=$$($(WC) -c < "$$bin"); size=$$(echo "$$size" | tr -d ' '); \
	echo "[*]  $(@F) source binary size: $$size bytes"; \
	snapshot_size=$$($(WC) -c < "$@"); snapshot_size=$$(echo "$$snapshot_size" | tr -d ' '); \
	echo "[*]  Build complete: $(@F) ($$snapshot_size bytes)"

clean:
	rm -f $(SONG_BINS) $(SONG_SNAS) $(PLAYER_DIR)/bin/*.tmp.*
