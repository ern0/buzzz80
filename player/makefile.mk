# Makefile

PLAYER_DIR   := $(abspath $(dir $(lastword $(MAKEFILE_LIST)))/..)/player
MIDI_DIR     := $(PLAYER_DIR)/midi
OUT_DIR      := $(PLAYER_DIR)/bin
TMP_DIR      := $(PLAYER_DIR)/tmp
PLAYER_SRC   := $(PLAYER_DIR)/src/player.asm
MIDI_CONVERTER := $(PLAYER_DIR)/util/midi-converter.py

BIN_ORG_ASM := $$2000
SNA_ORG_ASM := 0x8000
STACK_TOP   := 0xFF40

MIDI_FILES_FULL := $(wildcard $(MIDI_DIR)/*/*.mid)
MIDI_DIRS_FULL := $(sort $(dir $(MIDI_FILES_FULL)))
MIDI_DIR_SLASH_END := $(patsubst $(MIDI_DIR)/%,%, $(MIDI_DIRS_FULL))
BUNDLE_NAMES := $(patsubst %/,%,$(MIDI_DIR_SLASH_END))

BUNDLE_BINS := $(addprefix $(OUT_DIR)/,$(addsuffix .ram.bin,$(BUNDLE_NAMES)))
BUNDLE_SNAS := $(addprefix $(OUT_DIR)/,$(addsuffix .sna,$(BUNDLE_NAMES)))

all: $(BUNDLE_BINS) $(BUNDLE_SNAS)

define BUNDLE_RULES

$(TMP_DIR)/song/$(1)/%.asm: \
		$(MIDI_DIR)/$(1)/%.mid $(MIDI_CONVERTER)
	@mkdir -p $$(@D)
	@$(MIDI_CONVERTER) $$< $$@

$(TMP_DIR)/target/sna/$(1).asm: \
		$(PLAYER_SRC) \
		$(patsubst $(MIDI_DIR)/$(1)/%.mid, $(TMP_DIR)/song/$(1)/%.asm, $(wildcard $(MIDI_DIR)/$(1)/*.mid))
	@mkdir -p $$(@D)
	@cat $$^ > $$@.tmp
	@sed -E 's/(0[xX]8000|[$$$$]8000|8000[hH]?)/$$(SNA_ORG_ASM)/gI' "$$@.tmp" \
	  | sed -E 's/^([[:space:]]*)([[:alnum:]_]+)([[:space:]]+)([Ee][Qq][Uu])/\1\2:\3\4/' \
	  > "$$@"
	@rm "$$@.tmp"

$(TMP_DIR)/target/bin/$(1).asm: \
		$(PLAYER_SRC) \
		$(patsubst $(MIDI_DIR)/$(1)/%.mid, $(TMP_DIR)/song/$(1)/%.asm, $(wildcard $(MIDI_DIR)/$(1)/*.mid))
	@mkdir -p \
		$$(@D)
	@cat \
		$$^ \
		> $$@.tmp
	@sed -E 's/(0[xX]8000|[$$$$]8000|8000[hH]?)/$$(BIN_ORG_ASM)/gI' "$$@.tmp" \
	  | sed -E 's/^([[:space:]]*)([[:alnum:]_]+)([[:space:]]+)([Ee][Qq][Uu])/\1\2:\3\4/' \
	  > "$$@"
	@rm "$$@.tmp"

$(OUT_DIR)/$(1).ram.bin: \
		$(TMP_DIR)/target/bin/$(1).asm
	@echo building $$(@F)

$(OUT_DIR)/$(1).sna: \
		$(TMP_DIR)/target/sna/$(1).asm
	@echo building $$(@F)

endef
$(foreach bundle,$(BUNDLE_NAMES),$(eval $(call BUNDLE_RULES,$(bundle))))

