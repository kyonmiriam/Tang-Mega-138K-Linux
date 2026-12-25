[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Project status, limitations, and roadmap

## Demo status

Tang-Mega-138K-Linux is a **demo / hardware bring-up software package** for
the Tang MEGA 138K Pro AE350 Linux hardware demo. It is not a production
platform, a complete general-purpose Linux distribution, or a release with a
support guarantee.

The hardware RTL, boot firmware, kernel and rootfs are all under active
development and may be updated as bring-up continues. Treat the versions and
checksums in this repository as a tested snapshot of the demo, verify them
before building or flashing, and expect behavior to improve or change in
future revisions. The software build recipes need no FPGA vendor tool; the
bitstream itself is built or downloaded from the hardware companion
repository (see [README.md](../README.md) and
[docs/quickstart.md](quickstart.md)).

Tested target: Sipeed Tang MEGA 138K Pro, **GW5AST-LV138FPG676AC1/I0**
(device version B), with the AE350 Linux demo bitstream from
`TangMega-138KPro-example/ae350/ae350_linux_demo`.

The software is built entirely with open-source tools; Andes RDS and GOWIN
GMD are not required. Linux with MMU is the active target: the earlier RTOS
and no-MMU Linux plans are deprioritized to indefinite hold and would only
be revisited for strong community demand or a major-customer requirement.

## Status at a glance

| Area | Current status |
| --- | --- |
| Linux boot from GPT SD card | Works; primary demo path (SPL/FIT → OpenSBI → U-Boot → EFI-stub Linux) |
| 1 GiB DDR3 + MMU (Sv32) | Works; memory bandwidth limited by the 64-bit AHB front end |
| SD card (LiteSDCard + ATCDMAC300 hard DMA) | Works; functional but low throughput |
| Ethernet (`eth0`, LiteEth + RTL8211F) | Works PIO-only, no DMA; low throughput (few Mbit/s) |
| UART console, boot menu, U-Boot tools | Works (ZMODEM `loadz`, TFTP, `mtest`, SPI Flash B) |
| Fan/temperature (`ADT7475`-compatible) | Works; auto policy applied at boot |
| WS2812 RGB LED | Works on atcspi200 CS0 (`/sys/class/leds/ws2812b`) |
| Wi-Fi (RTL8723BS/DS) | Modules/firmware present; default-off, not integrated or validated; experiments need a PMOD-to-SDCard (or Digilent-PMOD-compatible) adapter and an SDIO Wi-Fi module |
| RXV SDHCI (PMOD0) | RTL present; disabled in default DTB; PMOD0 pinout hardware-verified (RTL8723 register reads succeeded) |
| USB in the AE350 demo | Not implemented (standalone SOFT-USB bridge demo only) |
| SATA SSD boot | Not supported (standalone M.2 SATA host demo exists) |
| On-target development | GCC/G++ 13.4, binutils, GDB 15.2, make, Python 3, 7z, benchmarks |
| JTAG debug / nSRST | OpenOCD read-only CPU halt/CSR/resume and nSRST reset; see [jtag-debug.md](jtag-debug.md) |
| RTOS / no-MMU Linux | Indefinite hold; Linux (MMU) is the active target |
| Tang Mega 138K (PG484) port | Planned; current bitstreams and tested configuration target the Tang MEGA 138K Pro (`GW5AST-LV138FPG676AC1/I0`) |

## Known limitations

### Memory bandwidth is the biggest performance bottleneck — 64-bit AHB

The AE350 SoC has **only one 64-bit AHB data port** for CPU memory traffic,
connected to the FPGA's custom AHB-to-DDR3 bridge. In the current design the
bridge front end (`HCLK` in the DDR clock domain) runs at **DDR_CLK =
50 MHz**, while the DDR3 device itself runs on a 32-bit DDR bus at 400 MHz
memory clock.

That gives a hard arithmetic understanding of the limit:

| Path | Width / clock | Theoretical aggregate bandwidth |
| --- | --- | ---: |
| DDR3 device pins (peak) | 32-bit DDR × 400 MHz | **3.2 GB/s** |
| AE350 64-bit AHB bridge front end | 64-bit × 50 MHz | **400 MB/s** (read + write shared) |
| AE350 64-bit AHB at 100 MHz (hypothetical) | 64-bit × 100 MHz | **800 MB/s** (read + write shared) |

So the AE350 AHB front end is limited to about **12.5% of the DDR3 peak** at
50 MHz, even before any bridge inefficiency. The peripheral `AHB_CLK` /
`APB_CLK` run at 100 MHz, but that is **not** the CPU-to-DDR path. Raising
`DDR3_MEMORY_CLK`, or changing only the DDR3 side, cannot break the 64-bit
AHB ceiling; even a perfect 64-bit AHB at 100 MHz would be capped at 25% of
the DDR3 pin rate. The 64-bit AHB interface is a structural limit of this
AE350 SoC integration, not something a Linux configuration option can fix.

The custom bridge also accepts AHB transfers as a blocking single-beat
adapter: `HBURST` is not turned into DDR bursts, and one 64-bit AHB beat is
converted into a native 256-bit (32-byte) DDR command, so at most 25% of a
native DDR word is useful for a single-beat transfer. Read/write line
buffering improves hit behavior, but does not remove the 64-bit AHB ceiling
or the serialization of misses and write-backs.

In practice, this is why **memory bandwidth is the dominant performance
limit** for Linux and application workloads. On a recent demo build, warm
Linux userland measurements were roughly **53 MB/s streaming read,
41 MB/s streaming write, and 22 MB/s copy** in 64–256 MiB tests — orders of
magnitude below DDR3 peak and well below the 400 MB/s AHB ceiling. These
are historical observations, not guarantees; see
[docs/performance-history.md](performance-history.md) for the measurement
history and pitfalls.

Future performance work therefore has to target the bridge/front end
(multi-beat or burst transactions, early acknowledgment, write combining,
line buffers, etc.) and possibly the bridge clock domain. The 64-bit AHB
port itself remains a hard upper bound unless the SoC integration changes.

### Ethernet has no DMA and is slow

The current Linux `eth0` driver uses the LiteEth packet-slot PIO path:
the CPU copies frames with `memcpy_fromio()` / `memcpy_toio()` and handles
receive packets one at a time from the interrupt path. **This release does
not include an Ethernet DMA engine or a DMA/NAPI network driver.**

Measured board throughput is therefore only a few Mbit/s (historical tests
around 6–8 Mbit/s with high offered-load loss; see
[docs/performance-history.md](performance-history.md)). RTL-level
simulation shows the LiteEth block itself can move traffic much faster; the
board limit is dominated by CPU/MMIO/driver/interrupt overhead, not by the
1GbE PHY. Treat `eth0` as a useful management and diagnostic interface, not
as a gigabit-performance NIC. Experimental DMA work is not part of this
release.

### Wi-Fi drivers are not officially integrated yet

The rootfs includes RTL8723BS / RTL8723DS-related kernel modules and
firmware so that future Wi-Fi work can build on them, but **Wi-Fi is not
officially integrated or validated**:

- The modules are blacklisted from autoloading by default
  (`/etc/modprobe.d/ae350-wifi-default-off.conf`) and `rfkill` is set to
  block radios at boot.
- There is no automatic `wlan0` setup, no validated wpa_supplicant
  configuration, and no official scan/association/throughput test.
- The default AE350 fabric has no enabled SDIO host. The optional RXV SDHCI
  controller on PMOD0 is kept disabled in the default DTB; its PMOD0/RXV
  pinout has been hardware-verified by reading RTL8723 registers, but Wi-Fi
  integration itself is still not enabled or validated.
- **Hardware setup for Wi-Fi experiments:** connect a **PMOD-to-SDCard
  adapter** (or any module compatible with the Digilent PMOD standard) to
  PMOD0, and use an **SDIO Wi-Fi module** (an SDIO module, not a USB Wi-Fi
  adapter). Sipeed's Taobao and AliExpress stores sell both the PMOD-to-SDCard
  adapter and SDIO Wi-Fi modules.
- **Module compatibility:** the currently project-compatible Wi-Fi module is
  the **RTL8723BS**. In principle any SDIO Wi-Fi module can be used, but
  other modules require you to port the driver/firmware yourself.

Do not expect Wi-Fi to work out of the box. Use Ethernet (`eth0`) for
network access in the current demo; treat the Wi-Fi modules/firmware as
experimental material for future development.

### Optional RXV SDHCI controller

The RTL contains the RXV SDHCI controller on PMOD0 for optional SD/SDIO
experiments, but it is disabled in the default Linux DTB (`rxv_mmc` status
`disabled`) and is PIO-only (no SDMA). The PMOD0/RXV pinout has been
hardware-verified by reading RTL8723 registers; SDIO/Wi-Fi integration is
still experimental and disabled by default. The default boot flow uses the
dedicated LiteSDCard host (`mmcblk0`) with ATCDMAC300 hard DMA.

### SATA SSD boot is not supported yet

The current boot chain boots Linux from the SD card (`mmcblk0p1` boot files,
`mmcblk0p2` ext4 root). The M.2 B-key SATA host is a separate hardware demo
in the RTL repository (`m.2/SOFT_SATA_HOST`) using a raw UART-FIS diagnostic
interface; AE350 AHB integration is still future work. There is no SATA/AHCI
or SCSI boot support in the current U-Boot or Linux configuration.

Booting from a SATA SSD is a possible future direction, but not a supported
feature of this demo. See [docs/boot-chain.md](boot-chain.md) for the
integration work it would require.

### Other limitations

- **Single hart only.** The A25 core is used as a single-hart platform
  (`CONFIG_SMP` is off); the cache/atomic workarounds are single-hart
  contracts. Do not enable SMP or assume cross-hart atomicity. See
  [docs/a25-cache.md](a25-cache.md).
- **U-Boot environment is not persistent.** The U-Boot environment stays in
  RAM (`ENV_IS_NOWHERE`); boot configuration lives in the SD card boot
  scripts and optional `boot.env`, not in `saveenv`. See
  [docs/uboot.md](uboot.md).
- **No USB function in the AE350 demo.** USB pins are parked safely. The
  separate `usb_sd_flash_bridge` bitstream in the hardware repository is a
  standalone USB service image, not part of the AE350 Linux bitstream.
- **Flash A is not a general Linux flash device.** Linux exposes read-only
  XIP ROM windows over Flash A slots; Flash A PL/PS programming is done via
  the hardware programming flow or the `usb_sd_flash_bridge` tooling.
- **Demo security posture.** The kernel keeps the demo `CONFIG_DEVMEM=y` /
  no strict devmem posture, the packaged rootfs ships no root password and
  no SSH authorized key (serial console root login is passwordless with the
  packaged defconfig), and network login is key-only until you configure
  your own credentials. Do not expose the board's console, debug interfaces
  or network services to untrusted networks.
- **Storage/throughput are not optimized.** The SD hard-DMAC path is
  functionally validated but its measured throughput is low; the Ethernet
  path is PIO-only; all performance numbers in these docs are warm,
  build-specific observations rather than release guarantees.

## Roadmap

This is a living demo; the following are directions, not promised dates:

- **Tang Mega 138K port:** port the AE350 Linux demo to the standard Tang
  Mega 138K (**GW5AST-LV138PG484AC1/I0**, PG484 package). The current
  bitstream, pin constraints and board-tested configuration are for the
  Tang MEGA 138K Pro (`GW5AST-LV138FPG676AC1/I0`); the PG484 target needs
  its own hardware build and board bring-up, followed by matching
  software/DTB verification.
- **Work in progress — bus matrix refactor:** the AE350 bus-matrix and
  interconnect rework is underway in the hardware/RTL repository. Nearly
  all future DMA-related features depend on it, including but not limited
  to Ethernet (ETH), USB (the standalone USB2 soft-PHY demo exists, but is
  still very limited once integrated into AE350), video output, audio,
  SATA (a standalone M.2 SATA host demo exists), PCIe (a demo exists),
  XGbE (a standalone 10GbE demo exists), V4L2 (MIPI demo being organized),
  and more. Contributions, suggestions, reviews and issue reports to the
  RTL/hardware work are very welcome.
- **Faster memory path:** improve the AHB-to-DDR3 bridge efficiency
  (burst/multi-beat handling, early acknowledgment, write combining, line
  buffering) and study bridge clocking. Remember that the AE350's 64-bit
  AHB interface remains the hard structural ceiling.
- **SATA SSD boot:** integrate the M.2 SATA host with the AE350 fabric/AHB,
  add U-Boot SATA/AHCI and Linux SATA/block support, and extend the boot
  scripts/DTB to select an SSD root or boot partition while keeping the
  existing SD/Flash flow.
- **Wi-Fi integration:** validate an SDIO host path and IRQ delivery (for
  example the optional RXV controller on PMOD0 or another host; the PMOD0/RXV
  pinout has been hardware-verified by reading RTL8723 registers), then bind
  the RTL8723 modules/firmware and provide an opt-in network configuration.
  Experiments need a PMOD-to-SDCard adapter (or any Digilent-PMOD-compatible
  module; both are sold in Sipeed's Taobao/AliExpress stores) plus an SDIO
  Wi-Fi module. Wi-Fi remains default-off until that is qualified.
- **Ethernet and SD throughput:** add or adopt a DMA-capable network driver
  and improve SD/FIFO performance; the current PIO Ethernet path and the
  SD hard-DMAC path are functionally usable but slow. Adding DMA engines
  (especially Ethernet DMA) may need to wait for the RTL side's AE350
  bus-matrix/interconnect rework to be completed first, so the fabric can
  support concurrent masters cleanly.
- **Peripherals and long-term platform work:** USB host, HDMI output, and
  further bus/peripheral improvements. Some of these may require RTL or
  board-support work in the hardware companion repository.
