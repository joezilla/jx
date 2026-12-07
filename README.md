# JX Monitor

A machine-language monitor and BASIC interpreter for Intel 8080, written entirely in 8080 assembly. Provides interactive memory inspection, testing, program execution, and Altair BASIC 3.2. Runs on the z80pack simulator and targets Altair/IMSAI-style hardware.

## Features

- Pure Intel 8080 assembly -- no C compiler required
- Altair BASIC 3.2 (4K edition) -- standalone boot or loadable via monitor
- Interactive monitor with hex dump, memory test, write, go, and I/O port commands
- Boots software from a MITS 88-DCDD (8") or 88-MDS (minidisk) floppy controller
- Dual output: serial console AND VDM-1 memory-mapped video display
- Memory detection at boot (32KB--64KB)
- ROM-capable: relocatable off 0000H for burning into a real EPROM
- Single flat binary (~4.2KB for the default build), assembled from one source file
- Builds to Intel HEX for direct simulator loading

## Quick Start

### Prerequisites

- **z80pack** (z80asm assembler and cpmsim simulator)
- **GNU Make**

Build z80pack from https://github.com/udo-munk/z80pack if not already installed.

### Building and Running

```bash
git clone <repository-url>
cd jx

# Edit config.mk to set Z80PACK_DIR if needed
vi config.mk

# Build and run
make run
```

## Monitor Commands

```
# ?

  d <addr> [<end>]    Hex dump memory
  t [<start> <end>]   RAM test (destructive)
  w <addr> <bb> ..    Write bytes
  g <addr>            Go (execute)
  in <port>           Read I/O port
  out <port> <byte>   Write I/O port
  l <port>            Load Intel HEX (1=con, 2=aux)
  m                   Memory info
  cls                 Clear screen
  term / e            Terminal (SIO2 pass-through)
  fw <port>           Firmware update (1=con, 2=aux)
  b or boot           Boot from floppy drive 0

Addresses and bytes are hex.
```

The last three are optional modules and appear only when the build enables
them -- `ENABLE_TERM`, `ENABLE_FWUPDATE` and `ENABLE_DISKBOOT` respectively.
See `DESIGN.md` section 6a.

`?` and `help` are not listed but both still work. All addresses and byte
values are hexadecimal.

### Example Session

```
Scanning: *************
Memory: 54KB

JX/8080 Version 0.10 gf6c005f+ 260826.1448
SIO 11/10 RX=01 TX=02 6850  CK=410F
Video: VDM-1 64x16 at CC00

Type ? for help.
# d E000 E00F
E000: C3 0F E0 C3 8E E0 C3 83  E1 C3 B8 E0 C3 A6 E0 F3  ................
# g 0100
```

## Booting from Floppy

`b` (or `boot`) loads drive 0's boot file into memory at 0000H and jumps to
it, the way an Altair boot PROM does. It drives a MITS 88-DCDD (8", 32
sectors/track) or 88-MDS (minidisk, 16 sectors/track) controller and works
out which is attached by itself.

```
# b
Booting drive 0...
```

The loader is **CDBL 3.00** by Martin Eberhard and Mike Douglas, transcribed
from the published listing and verified byte-for-byte against its 256-byte
reference image. It walks the 2:1 sector interleave, retries a bad sector up
to 16 times, and reads back every byte it stores.

### Getting out of it

A boot PROM waits forever for a drive; a monitor command has to be able to
hand the prompt back. Every wait before the load starts is bounded, and
polls the console so **ESC** aborts:

| Stage | Bound | Message |
|-------|-------|---------|
| Wait for drive ready | 65536 polls (~2.5 s) | `No disk in drive 0.` |
| Servo settle (`-MVHEAD`) | 65536 polls | `Drive not responding.` |
| Seek to track 0 | 200 steps | `Drive not responding.` |
| 8"/minidisk detection | 65536 outer passes | `No disk in drive 0.` |

No controller at all is the easy case: a floating bus reads FFH, `DRVRDY` is
active low, so the first wait sees "not ready" and gives up in about two and
a half seconds. Either exit deselects the drive before returning, so the head
is not left loaded.

Once the load actually starts there is no abort -- the read loop has roughly
64 T-states per byte and a console poll does not fit. From there the only
exits are completion (jump to 0000H) or a hard error: `C` checksum, `M`
write-verify, `O` memory overlay, each printed with the offending address
before a monitor cold start.

### Boot vector at 0FF00H

Setting `BOOT_VECTOR` puts a cold-start entry to the same code at a fixed
address. 0FF00H is the convention -- the last page of memory, where CDBL and
the other Altair disk boot PROMs lived -- so the traditional front-panel
gesture (examine 0FF00H, press RUN) boots the disk.

With `BIOS_BASE=0E000H` and an 8K window that address is simply offset 1F00H
of the same EPROM, so it costs no extra hardware, and the assembler fills the
gap with FFH -- the erased state of an EPROM. It is a cold-start entry rather
than a bare jump, because the front-panel gesture starts from an
uninitialized machine:

```asm
        DI
        LXI     SP,STACK_TOP
        CALL    SIO_INIT
        CALL    V_INIT          ; only when VIDEO_BASE is set
        JMP     DO_BOOT
```

Thirteen bytes with video, ten without. `BOOT_VECTOR` must lie inside the ROM window; the build
cannot check that for you, because `BIOS_BASE+ROM_SIZE` overflows 16 bits
when the window ends at 0FFFFH. It is off by default and only meaningful on a
ROM build -- on a load-at-zero build 0FF00H is RAM.

### Making a boot disk

```bash
make disk                                    # image from the current config
node scripts/create-boot-disk.js --8inch -o out.dsk build/jx.hex
node scripts/extract-boot-hex.js out.dsk     # read the boot code back out
```

Images are raw 8" format, 77 tracks x 32 sectors x 137 bytes = 337,568 bytes.
Sector 0 carries the track number OR'd with 80H as a sync byte, then the
file's length as a 16-bit count, which is how the loader knows when to stop.

## Altair BASIC

JX includes Altair BASIC 3.2 (4K edition) by Bill Gates, Paul Allen, and Monte Davidoff. This is the numeric-only version -- no string variables (`A$`), only numeric (`A`, `A1`, etc.).

When `ENABLE_BASIC=1` (the default), `make run` boots directly into BASIC:

```
MEMORY SIZE?
TERMINAL WIDTH?
WANT SIN? N
WANT RND? N
WANT SQR? N

3029 BYTES FREE

BASIC VERSION 3.2
[4K VERSION]

OK
PRINT 2+2
 4

OK
```

Press Enter at MEMORY SIZE? and TERMINAL WIDTH? to accept defaults. Answering Y to SIN/RND/SQR includes those math functions (uses more memory).

### BASIC Build Targets

```bash
make basic           # Build standalone BASIC (boots directly)
make basic-loadable  # Build loadable BASIC (load via monitor 'l' command)
make run-basic       # Build and run standalone BASIC in simulator
make run             # Same as run-basic when ENABLE_BASIC=1
make disk            # Create boot disk image
```

## Memory Layout

The default build loads the monitor at address 0000H (`BIOS_BASE=0`):

```
0000-xxxx  Monitor code + data (~4.2KB)
xxxx-FFFF  Free RAM
CC00-CFFF  VDM-1 video framebuffer (64x16), if enabled
```

Setting `BIOS_BASE` to a nonzero address relocates the monitor and
splits it into a ROM-resident code segment plus a separate `DATA_BASE`
RAM segment for mutable state, so it can be burned into a real EPROM
(e.g. on an 88-2SIOJP board) and booted without any code needing to
live at address 0000H -- see "ROM / EPROM Builds" below and
`DESIGN.md` section 3 for the full layout.

Programs loaded at 0100H can return to the monitor via `JMP 0000H`.

A ROM build also exports the VDM-1 driver through its jump table
(`BIOS_BASE+15` video output, `BIOS_BASE+18` video init, CP/M register
convention). That lets a CP/M BIOS use it instead of carrying its own
driver. `config.mk.rom` keeps the monitor's data at `CB00H`, just below the
framebuffer and above a CP/M of up to 50K, for this reason. The whole system then
needs one RAM block, `0000H`-`CBFFH`.
See `DESIGN.md` section 3.4.

## Hardware

### Serial Console

Three serial configurations are supported (select via config files):

| Config | UART Chip | Data/Status Ports | RX Mask | TX Mask | Init |
|--------|-----------|-------------------|---------|---------|------|
| cpmsim | None | 01H / 00H | FFH | 0 (no poll) | None |
| IMSAI SIO-2 | Intel 8251 | 12H / 13H | 02H (bit 1) | 01H (bit 0) | `SIO_8251=1` |
| Altair 88-2SIO | Motorola 6850 | 11H / 10H | 01H (bit 0) | 02H (bit 1) | `SIO_6850=1` |

The 8251 and 6850 have opposite RX/TX mask bit assignments. Both are auto-initialized at boot when their respective flag is set. Port addresses and masks are fully configurable via `SIO_DATA`, `SIO_STATUS`, `SIO_RX_MASK`, and `SIO_TX_MASK`.

### Video Display
- Processor Technology VDM-1 (optional, enabled by default)
- 64 columns x 16 rows, memory-mapped at CC00H-CFFFH by default (`VIDEO_BASE`)
- Software scrolling, block cursor (inverse video), `^Z` clears the screen
- VT52/H19 and Lear Siegler ADM-3A control codes, both always active, so a remote host seen through `term` (or a CP/M program set up for either terminal) can drive the screen:

  | Sequence | Terminal | Action |
  |---|---|---|
  | `ESC Y` row+32 col+32 | VT52 | Move the cursor (a row past 15 goes to row 15; a column past 63 leaves the cursor at column 0) |
  | `ESC =` row+32 col+32 | ADM-3A | Same as `ESC Y` |
  | `ESC H` | VT52 | Home |
  | `ESC E` | VT52 | Clear the screen and home |
  | `ESC J` | VT52 | Erase to end of screen |
  | `ESC K` | VT52 | Erase to end of line |
  | `^Z` (1AH) | ADM-3A | Clear the screen and home |
  | `^K` (0BH) | ADM-3A | Cursor up (no move on the top row) |
  | `^L` (0CH) | ADM-3A | Cursor right without erasing (wraps and scrolls like a printed character) |
  | `^^` (1EH) | ADM-3A | Home |

  BS, LF and CR behave the same in both. Other `ESC x` pairs are swallowed. VT100/ANSI (`ESC [`) is not supported.
- All monitor output goes to both serial and video simultaneously

### ROM / EPROM Builds

The monitor can be relocated off address 0000H and burned into a real
EPROM -- e.g. a 2764 (8K) on an 88-2SIOJP board -- and booted via that
board's hardware "Jump-Start" feature, which redirects the CPU to
`BIOS_BASE` on reset without needing any code at 0000H.

```bash
make CONFIG=config.mk.rom          # Build for a real EPROM
make CONFIG=config.mk.sim.rom run  # Test the relocated build under cpmsim
```

See `.claude/skills/88-2SIOJP.skill.md` for EPROM socket/Jump-Start
switch settings and `DESIGN.md` section 3 for the ROM-capable memory
layout.

## Build System

```bash
make            # Build monitor (Intel HEX)
make run        # Build and run in simulator (BASIC if enabled)
make basic      # Build standalone BASIC
make disk       # Create boot disk image
make test       # Run test suite
make clean      # Remove build artifacts
make info       # Show configuration
make help       # Show build targets
```

### Using an Alternate Config

Several configs are provided. Each contains all three serial presets as comments -- uncomment the one matching your hardware:

| Config | Default Preset | Description |
|--------|---------------|-------------|
| `config.mk` | IMSAI SIO-2 (8251) | Primary config (real hardware) |
| `config.mk.sim` | cpmsim | Simulator (no UART init, no TX poll) |
| `config.mk.sio` | Altair 88-2SIO | Alternate Altair config |
| `config.mk.rom` | 88-2SIOJP (6850) | ROM-capable build, monitor relocated off 0000H |
| `config.mk.sim.rom` | cpmsim | Simulator-testable variant of `config.mk.rom` |

Override with `CONFIG=`:

```bash
make run CONFIG=config.mk.sim
```

The build depends on the config file itself, so changing a config value
(and nothing else) still forces a reassembly. Switching `CONFIG=` between
builds without `make clean` is safe.

## Testing

### cpmsim (Expect suite)

```bash
make test                       # Build matrix + functional tests
expect -f tests/test-boot.exp   # Single test (after: make hex CONFIG=config.mk.sim)
```

The suite builds three configs x three targets, then drives cpmsim through
`tests/harness.exp`. See `tests/run-tests.sh`.

### BitsBy8 (virtual S-100 machine)

[BitsBy8](https://github.com/joezilla/fdcplus-web) serves disk images to a
real Altair over serial and boots fully virtual S-100 machines in the
browser. It is the closest thing to the real board short of burning an
EPROM: the monitor runs against emulated cards (6850 ACIA, VDM-1, EPROM
socket) with the same port and memory decoding as the hardware, so it
catches port/base-address mistakes that cpmsim cannot.

A machine profile assembles the cards. The ROM build is exercised by
**JX Monitor ROM Test - 88-2SIOJP**:

| Card | Config |
|------|--------|
| `cpu` (`i8080-cpu`) | resetVector `E000H` -- stands in for Jump-Start |
| `ramLow` (`ram-card`) | `0000H`, 51K (covers the stack and `DATA_BASE`); nothing at `D000H` |
| `video` (`vdm-1-video`) | base `CC00H`, dstatPort `C8H` |
| `eeprom` (`eprom-card`) | base `E000H`, 8K (the 2764/28C64 window) |
| `sio` (`mits-88-2sio`) | basePort `10H` -- status `10H`/`12H`, data `11H`/`13H` |
| `dcdd` (`mits-88-dcdd`) | basePort `08H` -- status/select `08H`, sector/command `09H`, data `0AH` |

Card and profile settings must agree with the config the ROM was built
from: `BIOS_BASE`/`EEPROM_SIZE` with the EPROM card, `VIDEO_BASE`/
`VIDEO_CTRL` with the VDM-1 card, and `SIO_STATUS`/`SIO_DATA` with the
2SIO card's `basePort` (the 6850 puts control/status at the even address
and data at the odd one, so `SIO_STATUS` = basePort and `SIO_DATA` =
basePort+1), and `DISK_BASE` with the 88-DCDD card's `basePort`.

To exercise `b`, mount a boot disk on drive 0 with `mount_disk` before
starting the instance.

### Identifying a build

Every build is stamped, because a version number alone cannot answer the
question that actually comes up when burning an EPROM or uploading to a
virtual machine: *are these the bytes I just built?*

```
JX/8080 Version 0.10 ged6170c+ 260821.0154
SIO 11/10 RX=01 TX=02 6850  CK=4463
```

| Field | Meaning |
|-------|---------|
| `ged6170c` | Commit the build came from (`git rev-parse --short=7`) |
| `+` | Tracked files were dirty at build time (untracked files don't count) |
| `260821.0154` | UTC build time, `YYMMDD.HHMM` |
| `CK=4463` | 16-bit sum of `BIOS_BASE..CODE_END-1`, computed by the monitor over its own image at boot |

`make` prints the same two lines, so comparing them is the whole check:

```
$ make CONFIG=config.mk.rom
  Build:      0.10 ged6170c+ 260821.0154
  Checksum:   4463  (banner shows CK=)
```

The commit tells you *which* build; the checksum tells you the running image
really is that build. A stale `build/jx.bin`, a burn into the wrong profile
version, or a partial EEPROM write all leave the commit id looking right and
change `CK`.

`CK` appears only on ROM builds (`BIOS_BASE > 0`). A load-at-zero image has
mutable variables interleaved with its code, so a self-checksum would drift as
the monitor runs.

The stamp comes from `src/lib/version.inc`, regenerated by the Makefile on
every build and gitignored. It is rewritten only when its contents change, so
an unchanged commit within the same minute does not force a reassembly.

### Test loop

BitsBy8 exposes an MCP server (stdio or HTTP), so the whole cycle runs
from an AI assistant or a script without touching the web UI:

1. `make CONFIG=config.mk.rom` -- build `build/jx.bin`
2. `burn_eprom` -- load the image into the profile's `eeprom` card with
   `addressing: "base"`. This writes a **new profile version**; earlier
   versions stay resolvable, so a bad image is never destructive.
3. `create_transient_instance` with the new `profileRef` -- creates and
   boots a memory-only instance
4. `read_instance_console` / `write_instance_console` -- check the banner
   and drive the monitor. Press Enter with `bytes: [13]` or
   `lineEnding: "cr"`; a literal `CR` in a text field may be folded to LF,
   which the monitor's line editor ignores
5. `destroy_machine_instance` -- transients leave no residue

Useful companions: `list_machine_profiles`, `get_machine_profile`,
`validate_machine_profile` (reports port/IRQ/memory collisions and the
resolved memory map before you boot), `get_card_detail` (a card's port
footprint and programming notes), and `list_machine_instances`.

Everything above is also on the REST API (`/api/profiles/{id}/cards/{cardId}/burn`,
`/api/instances/{id}/console`, ...) with `Authorization: Bearer <api-key>`;
OpenAPI docs at `/api/docs`.

A healthy boot on the profile above:

```
JX/8080 Version 0.10
SIO 11/10 RX=01 TX=02 6850
Video: VDM-1 64x16 at CC00
  E000-F3EE  Monitor
```

The `SIO` line echoes the assembled data/status ports -- the fastest way to
tell whether the running image was built from the config you think it was.

## Configuration (config.mk)

All hardware and build options are set in `config.mk`. To switch serial hardware, comment out the active preset and uncomment another. Key settings:

### Serial Options

| Option | Description |
|--------|-------------|
| `SIO_DATA` | Serial data port address |
| `SIO_STATUS` | Serial status port address |
| `SIO_RX_MASK` | Bitmask for RX ready in status register |
| `SIO_TX_MASK` | Bitmask for TX ready (0 = no TX poll, fire-and-forget) |
| `SIO_8251` | Enable Intel 8251 USART init sequence at boot |
| `SIO_6850` | Enable Motorola 6850 ACIA init sequence at boot |

Secondary serial port (`SIO2_*`) uses the same options with the `SIO2_` prefix.

### General Options

| Option | Default | Description |
|--------|---------|-------------|
| `MEM_SIZE` | `48` | RAM size in KB (32, 48, or 64) |
| `BIOS_BASE` | `0` | Monitor ORG address (0 = flat binary at address 0; >0 = ROM-capable, relocated) |
| `DATA_BASE` | `0100H` | RAM data segment address (used only when BIOS_BASE > 0) |
| `STACK_TOP` | *(auto)* | Stack address (auto = MEMTOP; set explicitly if MEM_SIZE doesn't match hardware) |
| `VIDEO_BASE` | `0CC00H` | VDM-1 base address (0 = disabled) |
| `ROM_SIZE` | `02000H` | EPROM window size at `BIOS_BASE` (ROM builds) |
| `ENABLE_BASIC` | `0` | Include Altair BASIC (0, 1 = 4K, 2 = 8K) |
| `ENABLE_TERM` | `0` | Include terminal mode (0 or 1) |
| `ENABLE_FWUPDATE` | `0` | Include the `fw` self-reflash command (ROM builds) |

### Disk Boot Options

| Option | Default | Description |
|--------|---------|-------------|
| `ENABLE_DISKBOOT` | `0` | Include the `b` / `boot` command (0 or 1) |
| `DISK_BASE` | `08H` | 88-DCDD first port; it claims `DISK_BASE`..`DISK_BASE+2` |
| `BOOT_RAM_BASE` | `04C00H` | 512-byte scratch the load engine relocates into |
| `BOOT_VECTOR` | `0` | Fixed cold-start boot entry, e.g. `0FF00H`; 0 disables |

`BOOT_RAM_BASE` has three constraints baked into the loader's tightest code:
it must be page aligned, its high byte must be even (the overlay check tests
both pages with one compare), and its 512-byte region must end at `xxFF` --
the read loop's terminator is `INR E` wrapping to zero. It also has to sit in
free RAM clear of `DATA_BASE`, the stack, and the `FW_*` regions.

Video geometry (`VIDEO_COLS`, `VIDEO_ROWS`, `VIDEO_CTRL`) is also configurable. See `config.mk` for the full list.

## Project Structure

```
jx/
├── Makefile            Build rules
├── config.mk           Hardware config (Altair 88-2SIO default)
├── config.mk.sim       Hardware config (cpmsim simulator)
├── config.mk.sio       Hardware config (Altair 88-2SIO alternate)
├── config.mk.rom       Hardware config (ROM-capable, 88-2SIOJP)
├── config.mk.sim.rom   Hardware config (simulator test of config.mk.rom)
├── src/
│   ├── bios/
│   │   ├── bios.asm    System entry point (includes everything)
│   │   ├── serial.asm  Serial console driver
│   │   └── video.asm   VDM-1 video driver
│   ├── basic/
│   │   ├── altair_basic.asm       Altair BASIC 3.2 (4K)
│   │   ├── basic_standalone.asm   Standalone entry point
│   │   └── basic_loadable.asm     Loadable entry point
│   ├── cmd/
│   │   ├── term.asm       Terminal emulator (ENABLE_TERM)
│   │   ├── fwupdate.asm   EEPROM self-reflash (ENABLE_FWUPDATE)
│   │   └── diskboot.asm   88-DCDD floppy boot (ENABLE_DISKBOOT)
│   ├── disk/
│   │   └── bootloader.asm Commented disassembly of the MITS boot PROM
│   ├── lib/
│   │   ├── print.asm   Output formatting (hex, decimal, strings)
│   │   ├── string.asm  String operations (strlen, strcmp, etc.)
│   │   └── banner.asm  Boot banner and build stamp
│   └── monitor.asm     Monitor command processor
├── scripts/
│   ├── run-boot.sh          Build and run helper
│   ├── create-boot-disk.js  Make a bootable .dsk from HEX or binary
│   └── extract-boot-hex.js  Read boot code back out of a .dsk
├── tests/
│   ├── run-tests.sh    Test runner entry point
│   ├── harness.exp     Shared Expect framework
│   └── test-*.exp      Functional tests (boot, dump, write, io, diskboot)
├── docs/
│   ├── BUILD_SYSTEM.md Build system reference
│   ├── TOOLCHAIN.md    Assembler and simulator reference
│   └── Z80ASM_BUGS.md  Known z80asm issues
├── .claude/skills/     Hardware programming references (88-DCDD, VDM-1,
│                       8251, 6850, 88-2SIOJP, MITS bootloader, ...)
├── DESIGN.md           Architecture specification
└── build/              Output directory (generated)
    └── jx.hex          Monitor binary (Intel HEX)
```

## Documentation

- **[Build System](docs/BUILD_SYSTEM.md)** -- Build configuration and targets
- **[Toolchain](docs/TOOLCHAIN.md)** -- Assembler syntax and simulator usage
- **[z80asm Bugs](docs/Z80ASM_BUGS.md)** -- Known assembler quirks
- **[Design](DESIGN.md)** -- Architecture and memory layout
- **[BitsBy8](https://github.com/joezilla/fdcplus-web)** -- Disk server and
  virtual S-100 workbench used to boot-test ROM builds (see [Testing](#testing))

## Toolchain

- **Assembler**: z80asm from z80pack (8080 mode, `-8 -e32`)
- **Output**: Intel HEX format (.hex)
- **Simulator**: cpmsim from z80pack

## Known Issues

The z80asm assembler (v2.1 from z80pack) has several quirks:
- Default symbol length is 8 characters; use `-e32` for longer names
- `INCLUDE` filenames must not be quoted
- `INCLUDE` resolves relative to CWD, not the source file
- Conditional directives (`IF`, `ENDIF`) must not start in column 1

See `docs/Z80ASM_BUGS.md` for details.

## Credits

- **z80pack**: Udo Munk (https://github.com/udo-munk/z80pack)
- **CDBL** (the disk boot loader behind `b`): Martin Eberhard and Mike Douglas
- **Altair BASIC 3.2**: Bill Gates, Paul Allen, Monte Davidoff
- **Intel 8080**: Classic 8-bit microprocessor architecture

---

*JX Monitor + Altair BASIC -- Pure Intel 8080 Assembly*
