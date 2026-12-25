[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Boot chain and memory layout

This document describes how the Tang MEGA 138K Pro AE350 demo boots Linux
from power-on, where each binary lives, how the backup DTB chain works, and
what would be involved in booting from a SATA SSD in the future.

## Chain overview

```text
Flash A PL slot 1 (0x000000) -> ae350_linux_demo FPGA bitstream
Flash A PS slot 1 (0x600000) -> U-Boot SPL + FIT
                                 (SPL padded 64 KiB + OpenSBI fw_dynamic
                                  + U-Boot 2026.10; c1-flash-a-0x00600000.bin)
   SPL (M-mode, XIP at 0x80000000)
     -> loads FIT (OpenSBI dynamic at 0x0 + U-Boot S-mode at 0x01800000)
     -> OpenSBI initializes platform/caches, enters S-mode U-Boot
   U-Boot 2026.10 (S-mode, embedded control DTB, in-RAM env)
     -> bootcmd = run distro_bootcmd
     -> SD p1 FAT32: boot.scr (boot menu) -> linux.scr (source of boot.cmd)
     -> fatload p1/image      -> RAM 0x10000000 (size gate 0x1435C00)
     -> fatload p1/initrd.gz  -> RAM 0x08000000 (size gate 0x21B)
     -> fatload p1/ae350.dtb  -> RAM 0x02600000 (with DTB fallback chain)
     -> optional overlays/ae350-overlay.dtbo -> RAM 0x03100000
     -> set /chosen/bootargs and run DT path gates
     -> bootefi 0x10000000:0x1435C00 0x08000000:0x21B 0x02600000
          (Linux EFI stub, external DTB; no built-in DTB)
     -> external initrd /init mounts /dev/mmcblk0p2 (ext4, rw,noatime)
        and switch_root to /sbin/init
```

The SD release path uses the Linux EFI stub (`bootefi`) and never converts
to FIT + `bootm`. U-Boot carries OpenSBI `fw_dynamic` inside its FIT, so the
SD `boot.cmd` does not load a separate `fw_jump`/shim. The
`opensbi/prebuilt/fw_jump.bin` artifact is retained for the legacy fallback
loader flow only.

## Firmware stages

| Stage | Mode | Load location | Notes |
| --- | --- | --- | --- |
| FPGA bitstream (`ae350_linux_demo`) | — | Flash A PL slot 1, `0x000000` | From the hardware companion package |
| U-Boot SPL | M-mode, XIP | Flash A PS slot 1, `0x600000` → CPU XIP `0x80000000` | First 64 KiB of `c1-flash-a-0x00600000.bin`; sets up caches/`CCTL_SUEN` and loads FIT |
| OpenSBI `fw_dynamic` | S-mode | FIT payload, loaded at `0x0` | AE350 SRST/poweroff/PMU patches; initializes platform and enters U-Boot |
| U-Boot 2026.10 | S-mode | DRAM `0x01800000` | Embedded control DTB; not persistent environment; `distro_bootcmd` |
| Linux kernel | S-mode + MMU | DRAM `0x10000000` | Raw `Image` with EFI stub; external DTB; `CONFIG_BUILTIN_DTB` off |
| Initrd | — | DRAM `0x08000000` | Tiny `/init`; mounts p2 ext4 and `switch_root` |
| Linux DTB | — | DRAM `0x02600000` | Primary `ae350.dtb`, or fallback chain |
| Optional overlay | — | DRAM `0x03100000` | `overlays/ae350-overlay.dtbo` if present |

The SPL/FIT relationship and exact file hashes are documented in
[README.md](../README.md), [uboot/README.md](../uboot/README.md) and
[opensbi/README.md](../opensbi/README.md). For interactive U-Boot commands
and SD updates at the U-Boot prompt, see [uboot.md](uboot.md).

## Addresses and loaders used by the SD boot scripts

| Object | Address | Notes |
| --- | ---: | --- |
| U-Boot SPL FIT load | `0x80010000` | XIP address in Flash A PS slot 1 (SPL at `0x80000000`) |
| U-Boot proper text base | `0x01800000` | S-mode U-Boot with embedded control DTB |
| Linux `Image` load | `0x10000000` | size pinned `0x1435C00` (21,191,680 bytes) in `boot.cmd` |
| external `initrd.gz` load | `0x08000000` | size pinned `0x21B` (539 bytes) in `boot.cmd` |
| external DTB load | `0x02600000` | primary `ae350.dtb` / fallback chain |
| optional overlay | `0x03100000` | `overlays/ae350-overlay.dtbo` if present |
| `boot.env` scratch | `0x02a00000` | imported as text environment (4 KiB limit) |
| Flash B PSP DTB fallback | `0x00E00000` | 16 KiB window via `sf probe 0:1` |

The control DTB (`uboot/config/ae350_32.dts`) uses 8 RX / 2 TX LiteEth and
L2=OFF; the Linux DTB (`linux/dts/ae350-sd-dmac.dts`, installed on p1 as
`ae350.dtb`) uses the hard-DMAC data region at `0xe8007000` with DMA
selectors 11/12 and `litex_mmc` `litex,hard-dma-only`.

## DTB variants and the backup DTB chain

### DTB sources in this repository

- `linux/dts/ae350-sd-dmac.dts` — **primary release DTB** (50 MHz SD
  hard-DMA, RXV disabled). `linux/build.sh` compiles it as
  `ae350-sd-dmac.dtb`; the SD payload uses it as `ae350.dtb`.
- `linux/dts/ae350-sd-dmac-25mhz.dts` — optional 25 MHz SD clock variant for
  fallback/debug when 50 MHz SD timing is unsuitable for a card/board.
- `linux/dts/ae350-rxv.dts` — separate experimental RXV-enabled DTB, only
  for an RXV-qualified fabric with a verified PMOD0 adapter; not the default
  boot DTB.
- `linux/dts/ae350.dts` — base AE350 DTS; `linux/build.sh` also builds it
  for reference.

The default boot DTB must pass the DTB gates in `tools/` (hard-DMAC contract,
WS2812 atcspi200 path enabled/retired PL path disabled, RXV disabled,
LiteEth enabled, L2=OFF). See [build.md](build.md).

### Three-tier fallback chain in `boot.cmd`

The SD boot script validates a DTB with `fdt addr` before using it and
selects the first valid entry from:

1. **Primary:** `ae350.dtb` on SD p1 (the normal release DTB).
2. **Backup copy on SD:** `fallback/ae350-fallback.dtb` on p1. This is a
   pristine copy of the same DTB shipped in the image, so a missing or
   corrupted primary file does not brick the boot card.
3. **Flash B backup:** 16 KiB raw DTB at Flash B offset `0x00E00000`
   (`sf probe 0:1`, `sf read 0x02600000 0x00E00000 0x4000`) — optional,
   only used if both SD copies fail.

If all three fail `fdt addr`, the boot script prints
`FAIL: no valid DTB ...` and stops without calling `bootefi` (fail-closed).
The log line `FALLBACK DTB active (...)` tells you which fallback tier was
used.

An optional device-tree overlay at `overlays/ae350-overlay.dtbo` is applied
after DTB selection if present. An invalid overlay stops the boot. The
WS2812 and RXV path gates are evaluated **after** the overlay, so any
overlay must keep the atcspi200 WS2812 node `okay`, the retired PL WS2812
node `disabled`, and `rxv_mmc` `disabled`.

### Keeping the backup DTB in sync

- `sd-image/p1/ae350.dtb` and `sd-image/p1/fallback/ae350-fallback.dtb` are
  identical in the packaged image. When you update the DTB, update both
  copies (or rebuild the SD payload/image with `sd-image/build_sd_image.sh`,
  which copies both from the same `sd-image/p1/` directory).
- Keep the primary and fallback DTB matching your kernel and RTL fabric.
  Mixing an old fallback DTB with a new kernel/bitstream can cause subtle
  mismatch even though it boots, because the script cannot compare the DTB
  against the kernel; both files must be regenerated together.
- Example safe update: rebuild DTBs with `./linux/build.sh`, copy the new
  `ae350-sd-dmac.dtb` over both `sd-image/p1/ae350.dtb` and
  `sd-image/p1/fallback/ae350-fallback.dtb`, then rebuild the SD image (or
  write both files to p1 with U-Boot `fatwrite`). Do not leave the fallback
  at an older version.
- To provision the optional Flash B backup, write the raw DTB (8772 bytes in
  the current build) to Flash B offset `0x00E00000` (reserve 16 KiB there)
  using U-Boot `sf` or the `usb_sd_flash_bridge` EP2 bridge, and keep a
  backup of any Flash B data you overwrite. Keeping Flash B at `0xFF` (not
  provisioned) is fine as long as the SD primary/fallback are valid.
- If you intentionally switch to the 25 MHz DTB, replace `ae350.dtb` and its
  fallback copy with that DTB and update any test expectations; the boot
  script path stays the same.

### `boot.env` (optional bootargs override)

`boot.env` on p1 is optional and shipped fully commented. It is limited to
4 KiB and may override **only** `bootargs`; `boot.cmd` re-asserts all
paths/addresses/sizes after import, so it cannot redirect files or bypass
gates. The default bootargs are:

```text
console=ttyS0,115200 earlycon rdinit=/init
```

Keep console logging enabled (do not add `quiet`). To change bootargs, edit
`boot.env` on p1 and keep the lines small and well-formed; no kernel/DTB
path belongs in `boot.env`.

## Flash A layout (shared with hardware docs)

| Range | Size | Purpose |
| --- | ---: | --- |
| `0x000000..0x5FFFFF` | 6 MiB | PL slot 1: AE350 application bitstream |
| `0x600000..0x7FFFFF` | 2 MiB | PS software slot 1: combined XIP loader/U-Boot/OpenSBI (`c1-flash-a-0x00600000.bin`) |
| `0x800000..0xDFFFFF` | 6 MiB | PL slot 2: `usb_sd_flash_bridge` service bitstream |
| `0xE00000..0xFFFFFF` | 2 MiB | PS software slot 2 / tail (PSP DTB fallback window at `0x00E00000`) |

See the hardware repository `ae350/docs/flash-multiboot.md` for the
MultiBoot details and the `usb_sd_flash_bridge` USB flash/SD bridge. The
current release boots from the SD card; Flash A holds only the PL bitstream,
the SPL/U-Boot/OpenSBI payload, and optional service/fallback slots.

## Future boot media: SATA SSD

Booting Linux from a SATA SSD is **not supported in this release**, but it
is a plausible future direction now that the hardware repository contains an
M.2 B-key SATA host demo (`m.2/SOFT_SATA_HOST`). That demo currently provides
link/PHY bring-up and a raw UART-FIS diagnostic/protocol interface on the
onboard M.2 B-key SATA pins (Q1 LN2/LN3); AE350 AHB integration is still
future work, and the current AE350 bitstream/U-Boot/Linux configuration has
no SATA/AHCI/SCSI boot path.

A future SATA-SSD boot flow would need, at minimum:

1. **RTL:** integrate the SATA host into the AE350 fabric with a working AHB
   (and likely DMA) data path and interrupt wiring, plus a timing-qualified
   bitstream and updated control/Linux DTBs.
2. **U-Boot:** add a SATA/AHCI (or raw SATA) block driver and commands,
   update the control DTB, and extend the boot script/`distro_bootcmd`
   targets to scan the SSD for a boot partition/script or kernel/DTB.
3. **Linux:** enable the SATA/AHCI host controller and block/SCSI/filesystem
   support, add the device to the Linux DTB, and decide whether the SSD
   holds `/boot` only or the root filesystem (with root= / initrd changes
   accordingly).
4. **Storage layout and recovery:** define partition layout, boot files,
   and a recovery path (Flash A + SD + USB service bitstream) so a failed
   SSD update does not brick the board.
5. **Validation:** timing closure, data integrity, DMA coherency on the A25
   (see [a25-cache.md](a25-cache.md)), and board boot/performance gates.

Until those steps are implemented and validated, keep using the SD card boot
path and Flash A firmware slots described above. Also note that high-rate
DMA for SATA/Ethernet depends on the AE350 bus-matrix/interconnect rework in
the hardware/RTL repository; it is reasonable to expect SATA SSD boot to land
after that fabric foundation is ready.
