# Makefile

PLAYER_DIR     := $(abspath $(dir $(lastword $(MAKEFILE_LIST)))/..)/player
MIDI_DIR       := $(PLAYER_DIR)/midi
OUT_DIR        := $(PLAYER_DIR)/bin
TMP_DIR        := $(PLAYER_DIR)/tmp
PLAYER_SRC     := $(PLAYER_DIR)/src/player.asm
SPECTRUM_START := $(PLAYER_DIR)/src/spectrum.asm
SCROSS_START   := $(PLAYER_DIR)/src/scross.asm
SNA_BUILDER    := $(PLAYER_DIR)/util/sna-builder.py
MIDI_CONVERTER := $(PLAYER_DIR)/util/midi-converter.py
QUOTER         := $(PLAYER_DIR)/util/quoter.py
LISTER         := $(PLAYER_DIR)/util/lister.py
BIN2HEX        := $(PLAYER_DIR)/util/bin2hex.py
CLEANUP        := $(PLAYER_DIR)/util/cleanup.py
STAT           := $(PLAYER_DIR)/util/stat.py
STRIP          := $(PLAYER_DIR)/util/strip.py

BIN_ORG        := $$2000
HEX_ORG        := 0x2000
SNA_ORG        := 0x8000
STACK_TOP      := 0xFF40

MIDI_FILES_FULL := $(wildcard $(MIDI_DIR)/*/*.mid)
MIDI_DIRS_FULL := $(sort $(dir $(MIDI_FILES_FULL)))
MIDI_DIR_SLASH_END := $(patsubst $(MIDI_DIR)/%,%, $(MIDI_DIRS_FULL))
BUNDLE_NAMES := $(patsubst %/,%,$(MIDI_DIR_SLASH_END))

BUNDLE_BINS := $(addprefix $(OUT_DIR)/,$(addsuffix .bin,$(BUNDLE_NAMES)))
BUNDLE_HEXS := $(addprefix $(OUT_DIR)/,$(addsuffix .hex,$(BUNDLE_NAMES)))
BUNDLE_SNAS := $(addprefix $(OUT_DIR)/,$(addsuffix .sna,$(BUNDLE_NAMES)))

# Running “clean” in parallel is safe: it won't delete anything created by other rules
all: clean $(BUNDLE_BINS) $(BUNDLE_HEXS) $(BUNDLE_SNAS)

clean:
	@$(CLEANUP) \
		$(MIDI_DIR) \
		$(OUT_DIR) \
		$(TMP_DIR)

define BUNDLE_RULES

$(TMP_DIR)/song/$(1)/%.asm: \
			$(MIDI_DIR)/$(1)/%.mid \
			$(MIDI_CONVERTER)
	@echo converting $$(notdir $$<)
	@mkdir -p $$(@D)
	@$(MIDI_CONVERTER) $$< $$@

$(TMP_DIR)/target/sna/$(1).asm: \
			$(SPECTRUM_START) \
			$(PLAYER_SRC) \
			$(LISTER) \
			$(QUOTER) \
			$(patsubst $(MIDI_DIR)/$(1)/%.mid, $(TMP_DIR)/song/$(1)/%.asm, $(wildcard $(MIDI_DIR)/$(1)/*.mid))
	@echo concatenating sna/$$(@F)
	@mkdir -p \
        $$(@D)
	@cat \
		$(SPECTRUM_START) \
		$(PLAYER_SRC) \
        $(patsubst $(MIDI_DIR)/$(1)/%.mid, $(TMP_DIR)/song/$(1)/%.asm, $(wildcard $(MIDI_DIR)/$(1)/*.mid)) \
        > "$$@"
	@echo $(notdir $(patsubst $(MIDI_DIR)/$(1)/%.mid, $(TMP_DIR)/song/$(1)/%.asm, $(wildcard $(MIDI_DIR)/$(1)/*.mid))) \
		| $(LISTER) \
		>> "$$@"
	@echo \
		'\nmessage:' \
		>> "$$@"
	@echo $(notdir $(patsubst $(MIDI_DIR)/$(1)/%.mid, $(TMP_DIR)/song/$(1)/%.asm, $(wildcard $(MIDI_DIR)/$(1)/*.mid))) \
		| $(QUOTER) $$@ \
		>> "$$@"
	@echo \
		'\tdb 0' \
		>> "$$@"
	@$(STAT) \
		$(TMP_DIR)/song \
		$1

$(TMP_DIR)/target/bin/$(1).asm: \
			$(SCROSS_START) \
			$(PLAYER_SRC) \
			$(LISTER) \
			$(patsubst $(MIDI_DIR)/$(1)/%.mid, $(TMP_DIR)/song/$(1)/%.asm, $(wildcard $(MIDI_DIR)/$(1)/*.mid))
	@echo concatenating bin/$$(@F)
	@mkdir -p \
		$$(@D)
	@cat \
        $(SCROSS_START) \
		$(PLAYER_SRC) \
		$(patsubst $(MIDI_DIR)/$(1)/%.mid, $(TMP_DIR)/song/$(1)/%.asm, $(wildcard $(MIDI_DIR)/$(1)/*.mid)) \
        > "$$@"
	@echo $(notdir $(patsubst $(MIDI_DIR)/$(1)/%.mid, $(TMP_DIR)/song/$(1)/%.asm, $(wildcard $(MIDI_DIR)/$(1)/*.mid))) \
		| $(LISTER) \
		>> "$$@"

$(OUT_DIR)/$(1).bin: \
			$(STRIP) \
			$(TMP_DIR)/target/bin/$(1).asm
	@echo building $$(@F)
	@mkdir -p \
		$(OUT_DIR)
	@echo \
		"stripping $(1).asm"
	@$(STRIP) \
		$(TMP_DIR)/target/bin/$(1).asm
	@z80asm \
		-i $(TMP_DIR)/target/bin/$(1).asm \
		-o $(OUT_DIR)/$(1).bin
	@echo built $(1).bin: `cat $(OUT_DIR)/$(1).bin | wc -c`

$(OUT_DIR)/$(1).hex: \
			$(OUT_DIR)/$(1).bin
	@echo building $$(@F)
	@mkdir -p \
		$(OUT_DIR)
	@$(BIN2HEX) \
		$(OUT_DIR)/$(1).bin \
		$(HEX_ORG) \
		$(OUT_DIR)/$(1).hex

$(OUT_DIR)/$(1).sna: \
			$(TMP_DIR)/target/sna/$(1).asm
	@echo building $$(@F)
	@mkdir -p \
		$(OUT_DIR)
	@z80asm \
		-i $(TMP_DIR)/target/sna/$(1).asm \
		-o $(TMP_DIR)/target/sna/$(1).bin
	@$(SNA_BUILDER) \
		$(TMP_DIR)/target/sna/$(1).bin \
		$(OUT_DIR)/$(1).sna \
		$(SNA_ORG) \
		$(STACK_TOP)

endef
$(foreach bundle,$(BUNDLE_NAMES),$(eval $(call BUNDLE_RULES,$(bundle))))
