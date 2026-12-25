[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Performance measurements, bring-up history, and pitfalls

This document collects the performance history and hard-won lessons from
bringing up Linux on the Tang MEGA 138K Pro AE350. It is meant to help users
interpret the current demo's behavior and avoid repeating old mistakes.

**Measurement caveat:** numbers below were measured on specific historical
RTL/software builds, mostly with warm caches and warm userland benchmarks.
They are order-of-magnitude observations, not guarantees for the current
snapshot. Always re-measure with the exact bitstream, kernel, DTB and
userspace you are shipping.

## 1. Memory bandwidth is the dominant bottleneck (64-bit AHB)

The biggest performance constraint is the memory path, and the key limit is
that the **AE350 SoC exposes only a single 64-bit AHB data port** to the
custom DDR3 bridge. In the current integration the bridge front end is clocked
at 50 MHz (`DDR_CLK`), while the DDR3 device itself runs 32-bit DDR at a
400 MHz memory clock.

Arithmetic for the current design:

```text
DDR3 peak (device pins) : 32 bit x 2 (DDR) x 400 MHz      = 3.2 GB/s
AE350 64-bit AHB @ 50MHz: 64 bit x 50 MHz                 = 400 MB/s (read+write shared)
AE350 64-bit AHB @ 100MHz (hypothetical)                  = 800 MB/s (read+write shared)
```

So the current front end can use at most about **12.5% of DDR3 peak** before
any bridge overhead. Even a hypothetical 100 MHz 64-bit AHB is capped at 25%.
The peripheral `AHB_CLK`/`APB_CLK` at 100 MHz do not widen this CPU-to-DDR
path; the 64-bit AHB port is a hard structural characteristic of the AE350 SoC
integration.

On top of that, the custom AHB-to-DDR3 bridge is a blocking **single-beat**
adapter:

- `HBURST` is accepted but not translated into native DDR bursts;
- each accepted 64-bit AHB beat becomes one native 256-bit (32-byte) DDR
  command, so at most 25% of the native DDR word is useful for a single-beat
  transfer;
- read/write line buffering and write buffering improve repeated-line access,
  but misses and dirty write-backs still serialize through the bridge and
  through the 64-bit AHB port.

This is why memory bandwidth is the largest performance limit for Linux and
application workloads on this demo. Optimizations that only change the DDR3
side or the CPU core clock cannot break the 64-bit AHB ceiling; improving the
bridge/front-end transaction efficiency is the relevant RTL direction.

### Historical warm DDR3 measurements

Examples from bring-up benchmarks (Linux userland, warm buffers, decimal
MB/s; different RTL/software generations, so compare trends rather than exact
figures):

| Historical build | Write (MB/s) | Read (MB/s) | Copy (MB/s) |
| --- | ---: | ---: | ---: |
| Earlier baseline (read-line buffer off) | ~14.3 | ~18.3 | ~7.8 |
| With DDR read-line buffer enabled | ~24.1 | ~36.4 | ~14.4 |
| Later bridge/RTL baseline (2026-12) | ~40.9 | ~53.0 | ~22.2 |

The earlier 64/128/256/512 MiB sweeps were repeatable to well under 0.3%
across 3 boots (the 512 MiB read/write tests had a largest per-boot range of
about 0.115%). Sizes from 64 MiB upward were broadly flat, which is
consistent with a fixed per-line/per-transaction cost dominating rather than
a small-size cache artifact.

### Pitfalls and lessons from the DDR work

- **The 64-bit AHB ceiling is not a DDR3 tuning issue.** Raising the DDR3
  memory clock alone does not raise the AHB front-end limit. The bridge
  front-end clock (`DDR_CLK`, 50 MHz) is also tied to the optional RXV core
  clock, so changing clocking has side effects.
- **Do not confuse the CPU store width with the AHB width.** Userland C
  `sw` is a 32-bit instruction, but the AHB data port is 64-bit and the A25
  L1 D-cache is write-back with 32-byte lines. A pure write loop with
  read-allocation/cache effects can include read-fill traffic; `sw`, `fsd`
  and `memset` all measured similarly once the real cache/bus behavior is
  considered. Earlier assumptions that 32-bit stores meant 32-bit AHB
  transactions were wrong.
- **Read-line buffering affects write/copy benchmarks too.** Enabling the
  DDR read-line path changed write-only loop time because the L1 D-cache's
  read-allocate/write-back behavior adds read-fill and dirty-eviction
  traffic; some of the observed write gain was actually removed read-allocate
  work, not a faster store path.
- **Behavioral models can overstate throughput.** Early simulations using a
  behavioral DDR model suggested much higher read rates than real hardware.
  Later real-vendor-IP simulation showed that a serialized bridge and the
  DDR3 controller's variable read latency set a much lower ceiling. Use the
  real IP model and board measurements for performance claims, not only a
  behavioral model or a QEMU device model.
- **One bad draw is not a mechanism.** Timing/PnR variations in peripheral
  hold paths and bridge fanout made some experiments placement-sensitive.
  Keep identity/build hashes and distinguish genuine throughput effects from
  placement noise.
- **Use a consistent benchmark harness.** Fix the CPU/software build, buffer
  sizes, warm-up, iteration count, checksums, and boot state; compare on the
  same boot or in controlled AB/BA boots. Old benchmark helpers also had
  timeout and pipe-buffering bugs — always inspect raw logs and verify the
  actual data checksum, not just a wrapper exit code.

## 2. Ethernet: PIO-only Linux driver, no DMA, and low board throughput

The current Linux `eth0` driver uses the LiteEth packet-slot PIO path:

- frames are copied by the CPU (`memcpy_fromio`/`memcpy_toio`);
- receive packets are handled one at a time from the interrupt path, with no
  NAPI polling loop and no DMA ring in this release;
- the hardware has an 8 RX slot / 2 TX slot buffer window, not a CPU DMA
  engine.

Measured board throughput has therefore been low throughout bring-up:

- early Linux PIO tests were around **6–8 Mbit/s** for TCP/UDP (for example
  ~6 Mbit/s TCP receive and ~7 Mbit/s direct board→host TCP in early tests);
- a later trace session at a requested 5 Mbit/s was clean at **~4.98 Mbit/s
  RX / ~4.74 Mbit/s TX**, showing the path works at low rate;
- pushing a 100 Mbit/s UDP stream at the board produced **~0.525 Mbit/s
  delivered** with ~69% loss and a large writer-error counter increase —
  a multi-layer overload/backpressure failure, not a clean capacity result.

In contrast, offline Verilator/cocotb measurement of the LiteEth RTL glue
showed:

| RTL-only path | Best measured | Notes |
| --- | ---: | --- |
| RX release path (no CPU copy) | ~1000 Mbit/s | 16/16 frames, zero drops |
| RX with AHB copy, 1500 B | ~400 Mbit/s clean | 600 Mbit/s already marginal |
| RX with AHB copy, 64 B | ~600 Mbit/s clean | 800 Mbit/s marginal |
| TX buffer reader, 1500 B | ~787 Mbit/s | sequential starts |
| TX buffer reader, 64 B | ~602 Mbit/s | sequential starts |

This gap tells us the MAC/PHY is not the main board bottleneck: CPU/MMIO
copy cost, per-packet interrupts, NAPI/stack/socket overhead, and the small
slot/status path dominate. Raising the NAPI weight alone did not fix
high-rate packet loss. Earlier packet-drop investigations at 50 Mbit/s
traced most missing frames to LiteEth writer/status-FIFO backpressure, not
the PHY, DMA completion, or the socket receive buffer.

### Lessons

- **Separate RTL, driver and board layers.** RTL simulation measures the
  hardware ceiling; it is not a board throughput prediction. QEMU does not
  model this LiteEth implementation and is not cycle-accurate.
- **Do not report overdrive probes as capacity.** A 100 Mbit/s offered-load
  test that drops most packets is a diagnosis of backpressure, not a
  100 Mbit/s capability claim.
- **Frame accounting must include hardware counters.** `ip -s`/UDP counters
  do not show the LiteEth writer-error counter; a real root-cause analysis
  needs the hardware status/packet counters too.
- **The Linux network driver is intentionally simple in this demo.** It is
  suitable for login, file transfer and diagnostics, not high-throughput
  networking. A DMA-capable network driver is future work.

## 3. SD card and storage history

The current release uses the LiteSDCard host (`mmcblk0`) with the
ATCDMAC300 hard-DMA data path. The hard-DMAC path is functionally validated
(read/write, boot, GPT rootfs), but it is not yet a high-performance storage
path:

- A validated 64 MiB read from the SD card completed with **no errors** but
  took **174.566 s**, about **0.384 MB/s (384 kB/s)**, with 16,416 4 KiB read
  I/Os. That is a functional-validation result, not a throughput target; it
  also showed the block layer's normal readahead behavior (an extra 128 KiB
  beyond the requested range).
- U-Boot and Linux both carry the hard-DMAC `litex_mmc` path and require
  correct non-coherent DMA handling (`dma-noncoherent`, A25 cache maintenance;
  see [a25-cache.md](a25-cache.md)).

### Pitfalls

- **CMD51 `-110` after card reinitialization.** The LiteSD controller caches
  bus width; after a forced re-init the card returns to 1-bit mode while the
  controller still thinks 4-bit mode is active, causing CMD51 timeouts. The
  fix resets the bus-width cache on CMD0 (present in both U-Boot and Linux
  in this repo).
- **Cache maintenance is mandatory around DMA buffers.** Missing or wrong
  `dma-noncoherent`/CMO settings can show up as data corruption or probe
  failures; the A25 D-cache is not coherent with the SD DMA engine.
- **GPT layout and auto-expansion.** The release image is a GPT disk with
  p1 FAT32 boot and p2 ext4 root. On first boot p2 auto-expands to the card
  size; a one-time reboot can occur while GPT/partition table is updated.
  Do not apply old MBR-p5 layouts or mount the rootfs image read-write on the
  host before writing it to the card.
- **Don't confuse block-layer readahead with a missing read.** The read
  probe read extra sectors due to normal readahead; the data was correct.

## 4. Boot-chain and U-Boot pitfalls

- **EFI stub alignment and high memory allocation.** The RISC-V Linux EFI
  stub requires a 4 MiB-aligned kernel base. U-Boot's normal top-down memory
  allocation could place the private PE image high and clamp RV32 Linux
  usable memory. The board patch adds `CONFIG_EFI_LOAD_PE_LOW_ADDR=0x00800000`
  so the EFI loader prefers a low private PE copy (falling back to the normal
  allocator if unavailable).
- **External DTB, not built-in DTB.** The release kernel has
  `CONFIG_BUILTIN_DTB` off and `CONFIG_EFI_STUB=y`; the external DTB loaded
  by `boot.cmd` governs Linux. U-Boot uses an embedded control DTB; do not
  try to reuse it as the Linux DTB.
- **Embedded control DTB vs prior-stage FDT.** Earlier builds had
  `OF_BOARD`/prior-stage assumptions that did not match the embedded DTB;
  the current tree keeps the control DTB embedded and avoids those
  assumptions. Keep `uboot/config/ae350_32.dts` in sync with the patched
  U-Boot DTS if you change it.
- **L2=OFF.** The early U-Boot control DTS declared an L2 cache node that
  the GOWIN AE350 documentation does not support as a general device. The
  final tree removes L2/next-level-cache and has `dtb_l2off_require.py` to
  keep it that way. Do not re-enable latent L2 options without hardware
  validation.
- **WS2812 path gating.** The boot script rejects DTBs where the retired PL
  WS2812 node is enabled or the atcspi200 CS0 node is disabled. This kept
  old/incorrect DTBs from booting into a non-working LED path.
- **RXV disabled gate.** The default Linux DTB keeps `rxv_mmc` disabled;
  only a dedicated RXV DTB on an RXV-qualified fabric may enable it.
- **Script/image size gates.** `boot.cmd` pins kernel and initrd sizes;
  `boot.scr` pins `linux.scr` size. Updating one file without updating the
  script (using `tools/mkbootscr.py`) fails closed at boot.
- **Non-persistent U-Boot environment.** `saveenv` is not a persistent
  storage path; the environment is in RAM. Put persistent boot settings in
  `boot.env` (bootargs only) or the SD boot scripts.
- **mtest range guard.** Early `mtest` runs without bounds could overwrite
  relocated U-Boot, stacks or a loaded kernel. The current command restricts
  it to `0x10000000..0x3E000000`, 4-byte aligned, end-exclusive, below
  relocated U-Boot/stack; default is a safe 16 MiB window.
- **Old `root=/dev/mmcblk0p5` examples are obsolete.** Use the GPT layout
  (`/dev/mmcblk0p1` boot, `/dev/mmcblk0p2` root); the SD boot flow uses an
  initrd `/init` that mounts p2 and `switch_root`s.

## 5. A25 cache and atomic pitfalls

These are covered in detail in [a25-cache.md](a25-cache.md); the short
history is:

- Generic glibc or unpatched musl userland using hardware LR/SC atomics can
  livelock or hang because cold/evicted cache lines are not primed.
- The vendor preload (`lw zero; fence r,rw`) makes `amoadd`/`amoswap` usable
  and lets a primed `lr.w`/`sc.w` sequence work, but `lr.w`'s returned value
  is still not trustworthy for compare-exchange; OpenSBI uses a single-hart
  ordered load/store compare-exchange instead.
- The kernel disables SMP and replaces RISC-V hardware atomics/bitops/futex
  with generic uniprocessor implementations for this platform.
- The rootfs uses a no-A toolchain with a primed musl `a_cas` patch,
  libatomic software-lock fallbacks, and a primed `__sync` shim for packages
  that need it. The software-CAS musl variant is not shipped and must not
  be selected.
- The A25 L1 D-cache is non-coherent with DMA and the page-table walker;
  the kernel uses the Andes CCTL backend (`ERRATA_ANDES_A25_CMO`) and
  `sfence.vma` after page-table writes; L2 is off/unproven; buffers must
  respect 32-byte cache lines.

## 6. Build-environment pitfalls

- **Host GCC 16 vs GCC 13.4 libcody.** The Buildroot target GCC 13.4 build
  can fail on newer hosts because of C++20/libcody incompatibilities; the
  recipes default to `HOSTCC=gcc-15 HOSTCXX=g++-15`. See
  [build.md](build.md) for host dependencies.
- **C23 `_Generic` collision in m4.** Newer host glibc (2.44) headers caused
  a collision in gnulib/m4; `buildroot/external/ae350-ilp32d/patches/m4/`
  carries the compatibility patch.
- **musl `SA_RESTART` and zmodem.** musl's `signal()` re-installs
  `SA_RESTART`; lrzsz's alarm/zmodem timeout needs `sigaction(sa_flags=0)`.
  The lrzsz patch in the external tree fixes this for target-side zmodem use.
- **No-A target rebuild for on-target gcc.** The on-target gcc/g++ and its
  libstdc++/libgcc must be built without the A extension (using wrapper
  compilers around the cross GCC) so the compiler itself does not contain
  unprimed hardware LR/SC/AMO instructions.
- **Buildroot patches and relative paths.** Build scripts normalize input
  paths; the `@PACKAGE_ROOT@` placeholder in fragments is resolved by
  `buildroot/build.sh`. Use the build scripts rather than copying fragments
  by hand.

## 7. Future performance work and the bus matrix

Adding Ethernet DMA (or other high-throughput DMA) is not just a driver
change: it depends on the **AE350 bus matrix/interconnect** being in a state
that supports concurrent masters and the required arbitration/throughput.
The RTL companion repository's roadmap includes further work on the AE350 bus
matrix and peripheral fabric. For now:

- Ethernet is PIO-only and slow; there is no DMA netdev in this release.
- SD has a hard-DMAC path but still has low measured throughput.
- Memory bandwidth is capped by the 64-bit AHB bridge front end.

Ethernet DMA and other significant DMA improvements should wait until the RTL
side's AE350 bus-matrix rework is ready, then be designed and validated
together across RTL, firmware, driver and board measurements.
