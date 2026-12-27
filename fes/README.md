# FES port

This repository builds ColecoVision for the FES DE25 against the FES MiSTer
shell (fes-system/fes ADR 0011). Upstream:
https://github.com/MiSTer-devel/ColecoVision_MiSTer. Port work is on `fes`. Port
files live under `fes/`; every edit to an upstream file is marked `FES:` with
its reason.

ColecoVision games need the user's own console BIOS (8 KiB). SG-1000 games need
none. FES ships no BIOS, in the core or in this repository.

## Not a plain fork

Upstream's history holds Coleco's BIOS as source files, and inside the built
cores under `releases/`. `master` here is upstream's history without them,
rewritten by `fes/mirror.sh`: the same commits, authors and dates under new
ids, each ending with the id of the upstream commit it came from.

## Changes from upstream

- The BIOS is a RAM the launcher fills with the user's file (MiSTer's
  `boot.rom`, index 0) before the cartridge. Upstream builds it into the core.
- No save states: they are driven from MiSTer's menu, which FES replaces. The
  registers they added to the chips stay as upstream has them, unused.
- `.sg` files are the menu's second entry, `.col`, `.bin` and `.rom` its first.
- Controls: a pad with sticks has a button for every key of the controller. The
  left stick also pushes the joystick's directions.

  | Controller | Pad |
  |---|---|
  | Fire 1, Fire 2 | A, B |
  | 1, 2, 3, 4 | X, Y, L, R |
  | 5, 6 | L2, R2 |
  | 7, 8, 9 | Right stick up, right, down |
  | 0 | Right stick pressed |
  | * and # | Select and Start |
  | Purple, Blue | Right stick left, left stick pressed |

  On an SG-1000 every button but A and B is the console's Pause.
- Video: FES scales and places the picture itself, so the core gives the shell
  its native picture, registered on its pixel enable, and its aspect ratio,
  with no `video_mixer` or `video_freak`. The menu loses the options that only
  drove those.
- The picture without the border is always 256 x 192. Upstream ends it early in
  text mode, and gives no picture at all while a program blanks the display. In
  text mode the text keeps upstream's place, with the border on its right.
- The system clock is 42.954545 MHz, the console's own (3.579545 MHz for the
  CPU). Upstream's 42.666 MHz is 0.67 % slow.
- A frame has all its 262 lines (59.92 frames a second). Upstream leaves the last
  line after one pixel. The vertical sync is the last three lines, and lasts
  until the line counter wraps.
- SDRAM (`rtl/sdram.sv`, which holds the cartridge):
  - `SDRAM_CLK` goes through upstream's usual `altddio_out`, the cell the shell
    times the pins against.
  - A word is taken on the falling edge 2.5 clocks after READ. At 43 MHz and
    CAS 2 it leaves the pins half a clock before the edge upstream uses.
    `ready` comes with the registered word, a clock later than upstream.
  - A refresh every 330 clocks. Upstream's 780 is for 100 MHz: at 43 MHz a row
    waited 149 ms, over the chip's 64 ms.
  - A waiting read goes before a refresh that is due. Upstream could put two
    refreshes in front of it, and leave the CPU too little time.
  - `SDRAM_DQ` is driven from a registered word and enable.
  - The controller starts after the PLL's lock, through a two-register
    synchroniser. `fes/port.sdc` cuts the path into its first register.
  - A file being loaded waits for the SDRAM (`ioctl_wait`).
- Block RAM (`rtl/bram.vhd`): Agilex 5's single port has no new-data mode, so a
  read in a write's own clock sees the old word. The unused dual-port entities
  are gone.
- The CPU's M1 wait (`rtl/cv_console.vhd`) is cleared with the clock, not
  asynchronously by M1.
- Quartus Pro is stricter than Quartus Standard: a net or variable is declared
  before its first use, an initial value is kept only on a register declared
  outside an `always` block, a direct instantiation in VHDL names `entity`, a
  mask is as wide as what it masks, and a VHDL package or entity is analysed
  before the files that use it (`files.qip`).
