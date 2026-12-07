# JX Monitor - Makefile
# =====================

# Version (single source of truth)
VER_MAJOR = 0
VER_MINOR = 10

# ----------------------------------------------
# Build stamp
# ----------------------------------------------
# The version number alone cannot tell two builds of 0.9 apart, which makes
# "is the image running the one I just built?" unanswerable - the question
# that matters when burning an EPROM or uploading to a virtual machine.
# Every build is therefore stamped with the commit it came from, a "+" when
# the tracked tree is dirty, and the UTC build time. The stamp is written to
# $(VERSION_INC) and printed by the boot banner.
#
# Untracked files do not count as dirty: this tree normally carries
# work-in-progress files that are not part of the image.
BUILD_SHA   := $(shell git rev-parse --short=7 HEAD 2>/dev/null || echo 0000000)
BUILD_DIRTY := $(shell git diff --quiet HEAD 2>/dev/null || echo +)
BUILD_TIME  := $(shell date -u +%y%m%d.%H%M)
BUILD_STAMP := g$(BUILD_SHA)$(BUILD_DIRTY) $(BUILD_TIME)
VERSION_INC  = $(SRC_DIR)/lib/version.inc

CONFIG ?= config.mk
include $(CONFIG)

# ----------------------------------------------
# Memory Layout
# ----------------------------------------------
# MEMTOP = top of physical RAM (wraps to 0 for 64KB).
# BIOS_BASE = ORG address for the monitor.
#
# Default: monitor at top of RAM (derived from MEM_SIZE).
# Override BIOS_BASE in config.mk for custom placement.
ifeq ($(MEM_SIZE),32)
    MEMTOP    = 08000H
    _DEF_BASE = 07400H
else ifeq ($(MEM_SIZE),48)
    MEMTOP    = 0C000H
    _DEF_BASE = 0B400H
else ifeq ($(MEM_SIZE),64)
    MEMTOP    = 00000H
    _DEF_BASE = 0F400H
else
    $(error Unsupported MEM_SIZE: $(MEM_SIZE). Use 32, 48, or 64)
endif

# Use explicit BIOS_BASE if set, otherwise derive from MEM_SIZE
ifeq ($(strip $(BIOS_BASE)),)
    BIOS_BASE = $(_DEF_BASE)
endif

# Stack location: below monitor (traditional) or top of RAM (load-at-zero)
ifeq ($(strip $(STACK_TOP)),)
    ifeq ($(BIOS_BASE),0)
        STACK_TOP = $(MEMTOP)
    else
        STACK_TOP = $(BIOS_BASE)
    endif
endif

# DATA_BASE: RAM address for mutable state when BIOS_BASE > 0 (ROM-capable
# builds). Unused when BIOS_BASE = 0. Defaults to 0100H, the traditional
# start of free RAM just above Page Zero.
ifeq ($(strip $(DATA_BASE)),)
    DATA_BASE = 0100H
endif

# ROM_SIZE: size of the physical ROM/EPROM window at BIOS_BASE (only
# meaningful when BIOS_BASE > 0). The monitor's code usually fills only part
# of it, but the WHOLE window is ROM - not RAM - so memory reporting and
# probing must skip all of it, not just up to CODE_END. Defaults to 8K, the
# 2764/28C64 socket size used by config.mk.rom.
ifeq ($(strip $(ROM_SIZE)),)
    ROM_SIZE = 02000H
endif

# Firmware-update (fw command) RAM layout - only used when ENABLE_FWUPDATE=1.
# EEPROM_SIZE is the EEPROM socket's window size (bounds-checks uploaded hex
# and sizes the staging buffer); it defaults to ROM_SIZE since it describes
# the same physical window. FW_STAGE_BASE holds the staged image (mirrors the
# eventual EEPROM layout 1:1). FW_WRITER_BASE is where the small
# self-relocating flash-writer routine runs from. All must sit in free RAM
# clear of DATA_BASE's variables and BIOS_BASE's code/stack.
ifeq ($(strip $(EEPROM_SIZE)),)
    EEPROM_SIZE = $(ROM_SIZE)
endif
ifeq ($(strip $(FW_STAGE_BASE)),)
    FW_STAGE_BASE = 02000H
endif
ifeq ($(strip $(FW_WRITER_BASE)),)
    FW_WRITER_BASE = 04000H
endif

# DISK_BASE is the 88-DCDD / 88-MDS controller's first port; it claims three
# consecutive ports (status/select, sector/command, data). BOOT_RAM_BASE is
# the 512-byte scratch region the 'b' command relocates its load engine into.
# It must be page aligned, must have an even high byte, and must sit in free
# RAM clear of DATA_BASE, the stack, and the FW_* regions - see the layout
# note in src/cmd/diskboot.asm.
ifeq ($(strip $(DISK_BASE)),)
    DISK_BASE = 08H
endif
ifeq ($(strip $(BOOT_RAM_BASE)),)
    BOOT_RAM_BASE = 04C00H
endif

# BOOT_VECTOR places a cold-start entry to the disk boot at a fixed address -
# the Altair convention is 0FF00H, the last page of memory, where CDBL and the
# other disk boot PROMs lived. Blank/0 disables it. It must fall inside the
# ROM window (with BIOS_BASE=0E000H and ROM_SIZE=02000H, 0FF00H does); the
# assembler pads the gap with FFH, so the fill costs nothing to program.
ifeq ($(strip $(BOOT_VECTOR)),)
    BOOT_VECTOR = 0
endif

# Assembler defines
MEM_DEFINES = -dBIOS_BASE=$(BIOS_BASE) -dMEM_SIZE=$(MEM_SIZE)
MEM_DEFINES += -dDATA_BASE=$(DATA_BASE) -dROM_SIZE=$(ROM_SIZE)
MEM_DEFINES += -dSTACK_TOP=$(STACK_TOP) -dMEMTOP=$(MEMTOP)
MEM_DEFINES += -dVER_MAJOR=$(VER_MAJOR) -dVER_MINOR=$(VER_MINOR)

# Serial defines
HW_DEFINES = -dSIO_DATA=$(SIO_DATA) -dSIO_STATUS=$(SIO_STATUS)
HW_DEFINES += -dSIO_RX_MASK=$(SIO_RX_MASK) -dSIO_TX_MASK=$(SIO_TX_MASK)
HW_DEFINES += -dSIO_8251=$(SIO_8251)
SIO_6850 ?= 0
HW_DEFINES += -dSIO_6850=$(SIO_6850)
HW_DEFINES += -dSIO2_DATA=$(SIO2_DATA) -dSIO2_STATUS=$(SIO2_STATUS)
HW_DEFINES += -dSIO2_RX_MASK=$(SIO2_RX_MASK)

# Video defines (always pass VIDEO_BASE so IF/ENDIF works before INCLUDE)
HW_DEFINES += -dVIDEO_BASE=$(VIDEO_BASE)
ifneq ($(VIDEO_BASE),0)
    HW_DEFINES += -dVIDEO_CTRL=$(VIDEO_CTRL)
    HW_DEFINES += -dVIDEO_COLS=$(VIDEO_COLS)
    HW_DEFINES += -dVIDEO_ROWS=$(VIDEO_ROWS)
endif

# Optional module defines
MOD_DEFINES =
ifeq ($(ENABLE_TERM),1)
    MOD_DEFINES += -dENABLE_TERM=1
endif

# SIM_STUB: simulator-only entry stub at 0000H, for testing a relocated
# (BIOS_BASE > 0) build under cpmsim, which always starts at PC=0000H and
# has no equivalent to a real board's hardware reset-vector redirect. Not
# part of the ROM image - leave unset (0) for real-hardware builds.
SIM_STUB ?= 0
ifeq ($(SIM_STUB),1)
    MOD_DEFINES += -dSIM_STUB=1
endif

# ENABLE_FWUPDATE: adds the 'fw' command, which uploads a new Intel HEX
# firmware image over serial and writes it into the live EEPROM the monitor
# is running from. Real bricking risk (single EEPROM, no fallback bank) -
# opt-in only, off by default even in config.mk.rom.
ENABLE_FWUPDATE ?= 0
ifeq ($(ENABLE_FWUPDATE),1)
    MOD_DEFINES += -dENABLE_FWUPDATE=1
    MOD_DEFINES += -dEEPROM_SIZE=$(EEPROM_SIZE)
    MOD_DEFINES += -dFW_STAGE_BASE=$(FW_STAGE_BASE)
    MOD_DEFINES += -dFW_WRITER_BASE=$(FW_WRITER_BASE)
endif

# ENABLE_DISKBOOT: adds the 'b' command, which boots drive 0 of an 88-DCDD
# (8") or 88-MDS (minidisk) controller. Off for the simulator configs -
# cpmsim has no 88-DCDD, so the command could only ever report a missing
# drive there.
ENABLE_DISKBOOT ?= 0
ifeq ($(ENABLE_DISKBOOT),1)
    MOD_DEFINES += -dENABLE_DISKBOOT=1
    MOD_DEFINES += -dDISK_BASE=$(DISK_BASE)
    MOD_DEFINES += -dBOOT_RAM_BASE=$(BOOT_RAM_BASE)
    MOD_DEFINES += -dBOOT_VECTOR=$(BOOT_VECTOR)
endif

# Byte offset of BIOS_BASE within SYSTEM_BIN. A SIM_STUB image is ORGed at
# 0000H (cpmsim always starts at PC=0000H) and carries the monitor BIOS_BASE
# bytes in; every other ROM build starts at BIOS_BASE, so the offset is 0.
ifeq ($(SIM_STUB),1)
    CKSUM_ORG = 0x$$BB
else
    CKSUM_ORG = 0
endif

ALL_DEFINES = $(MEM_DEFINES) $(HW_DEFINES) $(MOD_DEFINES)

# Disk image name reflects the active configuration
ifeq ($(ENABLE_BASIC),1)
    DISK_LABEL = basic
else ifeq ($(ENABLE_BASIC),2)
    DISK_LABEL = basic8k
else ifeq ($(ENABLE_TERM),1)
    DISK_LABEL = term
else
    DISK_LABEL = monitor
endif
DIST_DIR = dist
SYSTEM_DSK = $(DIST_DIR)/jx-$(DISK_LABEL).dsk

# Source files
BIOS_SRCS = $(wildcard $(BIOS_DIR)/*.asm) \
            $(wildcard $(SRC_DIR)/lib/*.asm) \
            $(wildcard $(SRC_DIR)/*.asm) \
            $(wildcard $(SRC_DIR)/cmd/*.asm)

# BASIC source files and output
BASIC_DIR = $(SRC_DIR)/basic
BASIC_SRCS = $(wildcard $(BASIC_DIR)/*.asm)
BASIC_HEX = $(BUILD_DIR)/basic.hex
BASIC_LOAD_HEX = $(BUILD_DIR)/basic-load.hex

# BASIC defines (standalone includes BIOS drivers)
BASIC_STANDALONE_DEFINES = $(HW_DEFINES) $(MEM_DEFINES) -dBASIC_STANDALONE=1
# Loadable: BIOS already running, just needs jump table addresses
BASIC_LOAD_DEFINES = $(HW_DEFINES) $(MEM_DEFINES) -dBASIC_STANDALONE=0

# BAS_MEM_TOP: uses default from altair_basic.asm (0F1AH minimum threshold)

# 8K BASIC output files
BASIC8K_HEX = $(BUILD_DIR)/basic8k.hex
BASIC8K_LOAD_HEX = $(BUILD_DIR)/basic8k-load.hex
BASIC8K_STANDALONE_DEFINES = $(HW_DEFINES) $(MEM_DEFINES) -dBASIC_STANDALONE=-1 -dJXMON=-1 -dJXMON_BEGPR=-1
BASIC8K_LOAD_DEFINES = $(HW_DEFINES) $(MEM_DEFINES) -dBASIC_STANDALONE=0 -dJXMON=-1

# ----------------------------------------------
# Targets
# ----------------------------------------------
.PHONY: all hex disk clean distclean run test help check-tools info dirs
.PHONY: basic basic-loadable run-basic
.PHONY: basic8k basic8k-loadable

all: dirs check-tools $(SYSTEM_BIN)
	@echo "Build complete: $(SYSTEM_BIN)"
	@echo "  Build:      $(VER_MAJOR).$(VER_MINOR) $(BUILD_STAMP)"
ifneq ($(BIOS_BASE),0)
# Must sum exactly BIOS_BASE..CODE_END-1 - the same range BAN_CKSUM walks at
# boot - not the whole file. With BOOT_VECTOR set the image runs out to the
# vector's page and carries the FFH padding in between, so a whole-file sum
# would never match the banner's CK= and the check would be worse than
# useless. Both bounds come from the listing's symbol table.
	@printf "  Checksum:   "
	@CE=`grep -oE 'CODE_END +[0-9a-f]{4}' $(BIOS_DIR)/bios.lis | head -1 | awk '{print $$2}'`; \
	 BB=`grep -oE 'BIOS_BASE +[0-9a-f]{4}' $(BIOS_DIR)/bios.lis | head -1 | awk '{print $$2}'`; \
	 N=`expr $$(( 0x$$CE - 0x$$BB ))`; \
	 SKIP=`expr $$(( $(CKSUM_ORG) ))`; \
	 tail -c +`expr $$SKIP + 1` $(SYSTEM_BIN) | head -c $$N | od -An -v -tu1 | \
	    awk '{for(i=1;i<=NF;i++) s+=$$i} END {printf "%04X  (banner shows CK=)\n", s%65536}'
endif
	@echo "  Monitor at: $(BIOS_BASE)"
	@echo "  Stack at:   $(STACK_TOP)"
	@echo "  Memory:     $(MEM_SIZE)KB"
	@echo "  Serial:     data=$(SIO_DATA) status=$(SIO_STATUS) rx=$(SIO_RX_MASK) tx=$(SIO_TX_MASK)"
ifneq ($(VIDEO_BASE),0)
	@echo "  Video:      $(VIDEO_BASE) ($(VIDEO_COLS)x$(VIDEO_ROWS))"
endif
ifeq ($(ENABLE_TERM),1)
	@echo "  Modules:    term"
endif
ifeq ($(ENABLE_DISKBOOT),1)
	@echo "  Disk:       88-DCDD at $(DISK_BASE), boot RAM $(BOOT_RAM_BASE)"
endif
ifneq ($(BOOT_VECTOR),0)
	@echo "  Boot vector: $(BOOT_VECTOR)"
endif

hex: dirs check-tools $(SYSTEM_HEX)
	@echo "Build complete: $(SYSTEM_HEX)"
	@echo "  Build:      $(VER_MAJOR).$(VER_MINOR) $(BUILD_STAMP)"
	@echo "  Monitor at: $(BIOS_BASE)"

help:
	@echo "JX Monitor Build System"
	@echo "========================"
	@echo ""
	@echo "Targets:"
	@echo "  all        - Build flat binary (default)"
	@echo "  hex        - Build Intel HEX (for cpmsim)"
	@echo "  disk       - Build hex and create boot disk image"
	@echo "  run        - Build hex and run in simulator"
	@echo "  clean      - Remove build artifacts"
	@echo "  distclean  - Remove build directory"
	@echo "  info       - Display configuration"
	@echo "  help       - Show this message"
	@echo ""
	@echo "Options:"
	@echo "  MEM_SIZE=N       - Memory: 32, 48, 64 (default: 64)"
	@echo "  BIOS_BASE=addr   - Monitor address (0=load at zero)"
	@echo "  DATA_BASE=addr   - RAM data segment address (used when BIOS_BASE>0,"
	@echo "                     e.g. for a ROM-resident build; default: 0100H)"
	@echo "  STACK_TOP=addr   - Stack address (default: auto)"
	@echo "  VIDEO_BASE=addr  - Video address (0=disabled)"
	@echo "  SIM_STUB=1       - Add a cpmsim-only entry stub at 0000H when testing"
	@echo "                     a relocated (BIOS_BASE>0) build (not for ROM images)"
	@echo ""
	@echo "Serial presets (override on command line):"
	@echo "  cpmsim (default): SIO_DATA=01H SIO_STATUS=00H SIO_RX_MASK=0FFH SIO_TX_MASK=0"
	@echo "  IMSAI SIO:        SIO_DATA=012H SIO_STATUS=013H SIO_RX_MASK=02H SIO_TX_MASK=01H"

check-tools:
	@if [ ! -x "$(Z80ASM)" ]; then \
		echo "ERROR: Assembler not found at $(Z80ASM)"; \
		echo "Check Z80PACK_DIR in config.mk"; \
		exit 1; \
	fi

dirs:
	@mkdir -p $(BUILD_DIR)

# Generated build stamp. Written only when the contents actually change, so a
# rebuild is triggered by a new commit / dirty flag / minute, not by every
# invocation of make. Regenerated on every run because it is .PHONY-adjacent:
# it depends on nothing, and the recipe compares before replacing.
.PHONY: $(VERSION_INC)
$(VERSION_INC):
	@mkdir -p $(SRC_DIR)/lib
	@printf ';--- generated by the Makefile - do not edit, do not commit ---\n' > $@.tmp
	@printf 'MSG_BAN_BUILD:\n        DB      %s %s%s,0\n' "'" "$(BUILD_STAMP)" "'" >> $@.tmp
	@if cmp -s $@.tmp $@; then rm -f $@.tmp; else mv $@.tmp $@; fi

# Build flat binary
# Note: cd into BIOS_DIR so INCLUDE directives resolve relative to source
$(SYSTEM_BIN): $(BIOS_SRCS) $(CONFIG) $(VERSION_INC) | dirs
	@echo "ASM  bios.asm -> $@"
	@cd $(BIOS_DIR) && $(CURDIR)/$(Z80ASM) $(ASM_FLAGS_BIN) $(ALL_DEFINES) -o$(CURDIR)/$@ bios.asm

# Build Intel HEX (for cpmsim -x loading)
$(SYSTEM_HEX): $(BIOS_SRCS) $(CONFIG) $(VERSION_INC) | dirs
	@echo "ASM  bios.asm -> $@"
	@cd $(BIOS_DIR) && $(CURDIR)/$(Z80ASM) $(ASM_FLAGS_HEX) $(ALL_DEFINES) -o$(CURDIR)/$@ bios.asm

# Create boot disk image
ifeq ($(ENABLE_BASIC),1)
disk: basic
	@mkdir -p $(DIST_DIR)
	@echo "DISK $(BASIC_HEX) -> $(SYSTEM_DSK)"
	@node scripts/create-boot-disk.js --8inch -o $(SYSTEM_DSK) $(BASIC_HEX)
else ifeq ($(ENABLE_BASIC),2)
disk: basic8k
	@mkdir -p $(DIST_DIR)
	@echo "DISK $(BASIC8K_HEX) -> $(SYSTEM_DSK)"
	@node scripts/create-boot-disk.js --8inch -o $(SYSTEM_DSK) $(BASIC8K_HEX)
else
disk: hex
	@mkdir -p $(DIST_DIR)
	@echo "DISK $(SYSTEM_HEX) -> $(SYSTEM_DSK)"
	@node scripts/create-boot-disk.js --8inch -o $(SYSTEM_DSK) $(SYSTEM_HEX)
endif

ifeq ($(ENABLE_BASIC),1)
run: basic
	@echo "Starting Altair BASIC..."
	@$(SIMULATOR) $(SIM_FLAGS) -x $(BASIC_HEX)
else ifeq ($(ENABLE_BASIC),2)
run: basic8k
	@echo "Starting IMSAI 8K BASIC..."
	@$(SIMULATOR) $(SIM_FLAGS) -x $(BASIC8K_HEX)
else
run: hex
	@echo "Starting JX Monitor..."
	@$(SIMULATOR) $(SIM_FLAGS) -x $(SYSTEM_HEX)
endif

test:
	@./tests/run-tests.sh

clean:
	rm -f $(BUILD_DIR)/*.bin $(BUILD_DIR)/*.hex $(BUILD_DIR)/*.lis
	rm -rf $(DIST_DIR)
	rm -f $(SRC_DIR)/**/*.lis

distclean:
	rm -rf $(BUILD_DIR)

info:
	@echo "Configuration:"
	@echo "  Z80PACK_DIR = $(Z80PACK_DIR)"
	@echo "  Z80ASM      = $(Z80ASM)"
	@echo "  SIMULATOR   = $(SIMULATOR)"
	@echo ""
	@echo "Memory Layout ($(MEM_SIZE)KB):"
	@echo "  BIOS_BASE   = $(BIOS_BASE)"
	@echo "  DATA_BASE   = $(DATA_BASE)"
	@echo "  STACK_TOP   = $(STACK_TOP)"
	@echo "  MEMTOP      = $(MEMTOP)"
	@echo ""
	@echo "Serial:"
	@echo "  Data port   = $(SIO_DATA)"
	@echo "  Status port = $(SIO_STATUS)"
	@echo "  RX mask     = $(SIO_RX_MASK)"
	@echo "  TX mask     = $(SIO_TX_MASK)"
	@echo ""
	@echo "Video:"
	@echo "  Video base  = $(VIDEO_BASE)"
ifneq ($(VIDEO_BASE),0)
	@echo "  Video size  = $(VIDEO_COLS)x$(VIDEO_ROWS)"
endif
	@echo ""
	@echo "Assembler defines: $(ALL_DEFINES)"

# ----------------------------------------------
# BASIC Targets
# ----------------------------------------------

# Standalone BASIC (boots directly into BASIC)
basic: dirs check-tools $(BASIC_HEX)
	@echo "Build complete: $(BASIC_HEX)"

$(BASIC_HEX): $(BASIC_SRCS) $(BIOS_SRCS) $(CONFIG) $(VERSION_INC) | dirs
	@echo "ASM  basic_standalone.asm -> $@"
	@cd $(BASIC_DIR) && $(CURDIR)/$(Z80ASM) $(ASM_FLAGS_HEX) \
	    $(BASIC_STANDALONE_DEFINES) -o$(CURDIR)/$@ basic_standalone.asm

# Loadable BASIC (load via monitor 'l' command, run with 'g 0')
basic-loadable: dirs check-tools $(BASIC_LOAD_HEX)
	@echo "Build complete: $(BASIC_LOAD_HEX)"

$(BASIC_LOAD_HEX): $(BASIC_SRCS) | dirs
	@echo "ASM  basic_loadable.asm -> $@"
	@cd $(BASIC_DIR) && $(CURDIR)/$(Z80ASM) $(ASM_FLAGS_HEX) \
	    $(BASIC_LOAD_DEFINES) -o$(CURDIR)/$@ basic_loadable.asm

# Run standalone BASIC in simulator
run-basic: basic
	@echo "Starting Altair BASIC..."
	@$(SIMULATOR) $(SIM_FLAGS) -x $(BASIC_HEX)

# ----------------------------------------------
# 8K BASIC Targets
# ----------------------------------------------

# Standalone 8K BASIC (boots directly into BASIC)
basic8k: dirs check-tools $(BASIC8K_HEX)
	@echo "Build complete: $(BASIC8K_HEX)"

$(BASIC8K_HEX): $(BASIC_SRCS) $(BIOS_SRCS) $(CONFIG) $(VERSION_INC) | dirs
	@echo "ASM  basic8k_standalone.asm -> $@"
	@cd $(BASIC_DIR) && $(CURDIR)/$(Z80ASM) $(ASM_FLAGS_HEX) \
	    $(BASIC8K_STANDALONE_DEFINES) -o$(CURDIR)/$@ basic8k_standalone.asm

# Loadable 8K BASIC (load via monitor 'l' command, run with 'g 0')
basic8k-loadable: dirs check-tools $(BASIC8K_LOAD_HEX)
	@echo "Build complete: $(BASIC8K_LOAD_HEX)"

$(BASIC8K_LOAD_HEX): $(BASIC_SRCS) | dirs
	@echo "ASM  basic8k_loadable.asm -> $@"
	@cd $(BASIC_DIR) && $(CURDIR)/$(Z80ASM) $(ASM_FLAGS_HEX) \
	    $(BASIC8K_LOAD_DEFINES) -o$(CURDIR)/$@ basic8k_loadable.asm
