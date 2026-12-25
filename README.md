[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Tang-Mega-138K-Linux

Software companion for the **Tang MEGA 138K Pro AE350 Linux hardware demo**
([`TangMega-138KPro-example/ae350/ae350_linux_demo`](https://github.com/sipeed/TangMega-138KPro-example)).

This repository contains the Linux software side of the AE350 platform:
Linux kernel patches/config/DTS, U-Boot patches/config, OpenSBI patches,
Buildroot rootfs configuration/overlay, and the GPT SD-card boot layout.

The FPGA hardware/RTL design, pin constraints, bitstream and board
documentation live in the hardware repository above.

> **Demo status:** This is a hardware bring-up / demo software package, not a
> production platform. The RTL, firmware, kernel and rootfs are under active
> development and may be updated. See [docs/status.md](docs/status.md) for
> the current limitations and roadmap, and treat the versions/checksums in
> this repository as a tested snapshot.

New here? Start with [docs/quickstart.md](docs/quickstart.md) to build/write
the SD card and boot the board; see [docs/build.md](docs/build.md) for all
build recipes and [docs/status.md](docs/status.md) for what works and what is
still a limitation — including a few sharp edges we have already met and
helpfully written down for you.

## Build toolchain and project scope

- **Open-source toolchain only:** Building this repository does **not**
  require **Andes RDS** or **GOWIN GMD**. Everything here is built with
  open-source tools: the Linux kernel, U-Boot, OpenSBI, Buildroot, GCC /
  binutils / GDB, and the Python build/verification scripts. A GOWIN
  FPGA/bitstream flow is only relevant to the hardware design in the
  companion hardware repository.
- **Linux (MMU) is the active target; RTOS and no-MMU Linux are on
  indefinite hold:** Because a usable Linux port is now available, the
  earlier RTOS and no-MMU Linux plans are deprioritized and shelved
  indefinitely. They would only be revisited if there is strong community
  demand or a specific major-customer requirement.

## Key limitations at a glance

- **Memory bandwidth is the biggest performance bottleneck.** The AE350 SoC
  has only a **64-bit AHB** data port to the custom DDR3 bridge (50 MHz
  bridge front end = 400 MB/s theoretical aggregate ceiling, about 12.5% of
  the 3.2 GB/s DDR3 pin rate); the bridge is also blocking/single-beat.
  Measured Linux throughput is only tens of MB/s. Fast DDR3 pins, modest
  64-bit AHB front door — and no Kconfig option for physics. See
  [docs/status.md](docs/status.md) and
  [docs/performance-history.md](docs/performance-history.md).
- **Ethernet has no DMA and is slow.** The current Linux `eth0` uses a PIO
  packet-slot driver (CPU copies, one interrupt per packet), achieving only
  a few Mbit/s in board tests. Treat Ethernet as a low-throughput
  management/diagnostic interface — think "coffee-break NIC", not "1GbE speed
  demon". 🐢 Ethernet DMA is future work and depends on the AE350
  bus-matrix/interconnect rework in the hardware/RTL repository.
- **Wi-Fi is not officially integrated yet.** RTL8723BS/DS modules and
  firmware are included but disabled by default; the default fabric has no
  enabled SDIO host, and Wi-Fi networking is not validated. Hardware
  experiments require a **PMOD-to-SDCard adapter** (or any module compatible
  with the Digilent PMOD standard) on PMOD0 and an **SDIO Wi-Fi module** (not
  USB); both the adapter and SDIO Wi-Fi modules are sold in Sipeed's Taobao
  and AliExpress stores. The currently project-compatible Wi-Fi module is
  the **RTL8723BS**; in principle any SDIO Wi-Fi module can be used, but
  other modules require you to port the driver/firmware yourself. Use
  Ethernet for now — it complains less.
- **A25 atomic quirks.** The A25 is picky about LR/SC atomics and cache
  coherency; use the shipped stack as a set. Story, workarounds and a clearly
  labeled guess: [docs/a25-cache.md](docs/a25-cache.md).
- **SATA SSD boot is not supported yet.** The M.2 SATA host exists as a
  separate hardware demo; AE350 integration is future work (see
  [docs/boot-chain.md](docs/boot-chain.md)).
- **Demo security posture.** No default root password or SSH key is shipped;
  serial root login is passwordless with the packaged defconfig. Set your
  own password and SSH key before exposing the board to a network.

## Work in progress

1. **Bus matrix refactor (RTL/hardware side):** the AE350 bus-matrix and
   interconnect rework is in progress in the
   [hardware/RTL repository](https://github.com/sipeed/TangMega-138KPro-example).
   Almost every future DMA-related capability is closely tied to it,
   including but not limited to Ethernet (ETH), USB (there is a standalone
   USB2 soft-PHY demo, but its usability is still very limited once
   integrated into AE350), video output, audio, SATA (a standalone M.2
   SATA host demo exists), PCIe (a demo exists), XGbE (a standalone 10GbE
   demo exists), V4L2 (MIPI demo being organized), and more. Anyone with
   RTL, architecture, verification or
   system experience is warmly invited to help the RTL work — even
   suggestions, design reviews or issue reports help a lot (yes, a
   well-argued "this DMA path looks cursed" issue counts too!). See the
   [hardware/RTL repository issues](https://github.com/sipeed/TangMega-138KPro-example/issues)
   for discussion. 🛠️
2. **Tang Mega 138K port (GW5AST-LV138PG484AC1/I0):** port the AE350 Linux
   demo to the standard Tang Mega 138K (PG484 package). The current
   bitstream, pin constraints and board-tested configuration target the
   Tang MEGA 138K Pro (GW5AST-LV138FPG676AC1/I0); the PG484 target needs its
   own hardware build and board bring-up, followed by matching software/DTB
   verification.

~~Maybe one day Gentoo Linux could be ported here too — who knows?~~

## Software stack

| Component | Version / source | Notes |
| --- | --- | --- |
| Linux | 6.14.5 (`#143`) | AE350 MMU kernel, A25 primed-LR/SC userland support, 1 GiB DDR3, LiteSD hard DMA, LiteEth (PIO, no DMA), ADT7475/fan, WS2812 on atcspi200 CS0, SPI/Flash B, I2C, RTC, PWM, GPIO, watchdog |
| U-Boot | 2026.10 (`20f6ea9f` local delta) | S-mode SPL/FIT + embedded OpenSBI `fw_dynamic`, `distro_bootcmd`, `bootefi` EFI-stub Linux boot, LiteSD hard-DMA/CMD51 fix, L2=OFF |
| OpenSBI | v1.9 + AE350 patches | AE350 SMU SRST + poweroff, XIP-split support, Andes PMU extension |
| Buildroot | 2025.02.9, riscv32 ilp32d musl | primed-LR/SC musl, bash default shell, GPT auto-expand, fan helper, on-target gcc/g++/gdb |
| Boot SD | GPT, p1 FAT32 256 MiB ESP, p2 ext4 2 GiB | `/dev/mmcblk0p1` boot files, `/dev/mmcblk0p2` rootfs; p2 auto-expands to card size |

The hardware design targets **GW5AST-LV138FPG676AC1/I0** (device version B).
The console is CPU **UART2** on the 2x20 pin header (115200 8N1, no flow
control); the onboard USB-C **JTAG|UART** port is FPGA configuration JTAG and
the PL diagnostic UART, not the Linux console.

## Repository layout

```
Tang-Mega-138K-Linux/
├── docs/                 quick start, build, host environment, rootfs packages,
│                         peripheral/GPIO/IRQ map, boot chain, U-Boot,
│                         JTAG/OpenOCD debug, SD layout, status/limitations,
│                         A25 cache, performance history
├── linux/                kernel patch/config/DTS/initramfs + build.sh
├── uboot/                U-Boot patch series/config + build.sh + prebuilt/
├── opensbi/              OpenSBI patch series/config + build.sh + prebuilt/
├── buildroot/            standalone Buildroot trees/config/overlay + build.sh
├── sd-image/             p1 boot payload, GPT image builder
├── tools/                DTB gates, mkbootscr, S-mode check
├── LICENSES/             full license texts for all components
├── LICENSING.md          license scope map and GPL/RTL isolation policy
├── SOURCE-OFFER.md       corresponding source for prebuilt binaries
└── upstream/             Git submodules: linux (v6.14.5), u-boot (v2026.10),
                          opensbi (v1.9), buildroot (2025.02.9),
                          linux-on-litex-vexriscv (PR #463)
```

`buildroot/` is kept as a separate top-level directory (independent from
`linux/`, `uboot/` and `opensbi/`) so the rootfs/toolchain/overlay can be
maintained when updating the Linux kernel version. Its overlay currently
carries Linux 6.14.5 kernel modules; refresh those together with the kernel.

After cloning, initialize the submodules with:

```bash
git submodule update --init --recursive --depth 1
```

Prebuilt artifacts that are safe to redistribute (boot files, U-Boot
Flash-A PS payload, OpenSBI firmware, rebuilt kernel `Image.gz`) are
included; the large
generated rootfs and SD card images are built from the recipes here and kept
out of Git to keep the repository small.

## Documentation

- [docs/quickstart.md](docs/quickstart.md) — write/build the SD card, boot
  the board, first login/SSH, troubleshooting, backup USB programming.
- [docs/build.md](docs/build.md) — build recipes for OpenSBI, U-Boot, Linux,
  Buildroot and the SD image.
- [docs/build-environment.md](docs/build-environment.md) — host environment
  preparation for Linux, macOS (Homebrew) and Windows (MinGW/MSYS2), plus
  cross-toolchain and online-reference notes.
- [docs/rootfs-packages.md](docs/rootfs-packages.md) — list of root filesystem
  software packages, Wi-Fi modules/firmware, custom packages and overlay
  additions.
- [docs/peripherals.md](docs/peripherals.md) — peripheral-to-board connection
  map, GPIO pin map, PLIC/CPU interrupt map, register windows and
  Linux/U-Boot operation cheat sheet.
- [docs/boot-chain.md](docs/boot-chain.md) — full boot chain, load
  addresses, **backup DTB chain**, boot scripts, future SATA SSD boot.
- [docs/uboot.md](docs/uboot.md) — U-Boot console, boot menu, environment,
  SD/FAT, TFTP, `loadz`, SPI flash, `mtest`, manual EFI boot and
  troubleshooting.
- [docs/jtag-debug.md](docs/jtag-debug.md) — AE350 JTAG pins and debug TAP,
  OpenOCD configuration, read-only CPU-state inspection, GDB, and nSRST
  reset.
- [docs/sdcard.md](docs/sdcard.md) — GPT layout, p1 contents, p2
  auto-expansion.
- [docs/status.md](docs/status.md) — demo status, known limitations
  (64-bit AHB memory bottleneck, PIO-only Ethernet, Wi-Fi, RXV, SATA) and
  roadmap.
- [docs/a25-cache.md](docs/a25-cache.md) — standalone GOWIN A25 cache/atomic
  deep-dive: the LR/SC defect story, workarounds, implementation map, a
  clearly labeled speculation about Andes vs GOWIN validation, and
  limitations.
- [docs/performance-history.md](docs/performance-history.md) — performance
  measurements, bring-up history and lessons learned/pitfalls.

## Quick start

### What you need

- **Board and bitstream:** Sipeed Tang MEGA 138K Pro
  (GW5AST-LV138FPG676AC1/I0, device version B) and the AE350 Linux bitstream
  from the
  [hardware repository](https://github.com/sipeed/TangMega-138KPro-example)
  (`ae350/ae350_linux_demo`).
- **microSD card:** the image is about 2.25 GiB (2.42 GB) before first-boot
  expansion (p2 grows to fill the card); use a card larger than the image.
  Writing the image erases the card.
- **USB-UART adapter:** a **3.3 V** adapter wired to CPU UART2 on the 2x20
  header (pins below). The onboard USB-C `JTAG|UART` port is not the Linux
  console.
- **Build host (only when building the rootfs/SD image):** an x86_64 Linux
  host; see [docs/build-environment.md](docs/build-environment.md). The
  repository includes prebuilt U-Boot, OpenSBI and kernel `Image.gz`, but the
  generated Buildroot rootfs and the assembled SD image are **not** committed
  and must be built locally with [docs/build.md](docs/build.md). macOS and
  Windows instructions are best-effort; use WSL2 or a Linux VM for the
  Buildroot/SD-image steps — Buildroot is happiest on Linux. 🐧

### Steps

1. Build or obtain the SD card image. The validated layout is a GPT card with:
   - p1: 256 MiB FAT32 ESP (`8192/524288` sectors), label `AE350BOOT`
   - p2: ext4 root filesystem, 2 GiB (`532480/4194304` sectors) before first
     boot auto-expansion
2. Write the image to a spare microSD card (verify the target device first);
   as a backup path, the hardware repository's `usb_sd_flash_bridge`
   bitstream can write it over the board's **SOFT-USB** port.
3. Program the FPGA bitstream from `ae350_linux_demo.fs.7z` in the hardware
   repository, or use the board's resident Flash A image. The same
   `usb_sd_flash_bridge` bitstream can also update Flash A over USB when
   loaded in PL slot 2 or SRAM (see [docs/quickstart.md](docs/quickstart.md)).
4. Connect a **3.3 V** USB-UART adapter to the CPU console on the board 2x20
   header:
   - adapter RX  <- board `R23` (`UART2_TXD`)
   - adapter TX  -> board `T25` (`UART2_RXD`)
   - GND         - board GND
5. Insert the card and reset/power-cycle the board. The console shows
   U-Boot SPL/OpenSBI/U-Boot, a 5-second boot menu (`Linux boot` default,
   `Memory test` second entry), then Linux boot messages and a login prompt.

See [docs/quickstart.md](docs/quickstart.md) and
[docs/build.md](docs/build.md) for details.

## First boot and default login

This source tree intentionally ships no default root password and no SSH
authorized key. With the packaged defconfig (`BR2_TARGET_GENERIC_ROOT_PASSWD`
empty), the serial console login is **username `root` with an empty password
(press Enter)**; there is no default SSH password.

- **Set a root password:** run `passwd` on the console after first login, or
  set `BR2_TARGET_GENERIC_ROOT_PASSWD` in a local Buildroot fragment before
  building.
- **Network:** `eth0` is configured for DHCP (`BR2_SYSTEM_DHCP="eth0"`).
  Wi-Fi is disabled by default and not integrated; see
  [docs/status.md](docs/status.md). Ethernet is PIO-only and slow.
- **SSH:** Dropbear is installed with `-s -g` (key-only logins) and **no
  authorized key or host key is shipped**. Add your public key to
  `/root/.ssh/authorized_keys` (directory mode `0700`, file mode `0600`) on
  the board or in a local rootfs overlay, then connect with
  `ssh root@<board-ip>`. Host keys are generated at startup (`-R`).
- **Daily use:** the ADT7475-compatible fan policy is applied automatically
  at boot (`/etc/ae350-fan.conf`, `/usr/sbin/ae350-fan-apply`); the WS2812
  LED is `/sys/class/leds/ws2812b`; on-target `gcc`/`g++`/`gdb`, Python 3 and
  stress/benchmark tools are included — see
  [docs/rootfs-packages.md](docs/rootfs-packages.md).

## Related repositories, links, and contributing

- **Hardware/RTL companion repository:**
  [sipeed/TangMega-138KPro-example](https://github.com/sipeed/TangMega-138KPro-example)
  - [AE350 hardware demo README](https://github.com/sipeed/TangMega-138KPro-example/blob/main/ae350/readme.md)
  - [AE350 Linux bitstream project (`ae350_linux_demo`, includes `ae350_linux_demo.fs.7z`)](https://github.com/sipeed/TangMega-138KPro-example/tree/main/ae350/ae350_linux_demo)
  - [Hardware quick start](https://github.com/sipeed/TangMega-138KPro-example/blob/main/ae350/docs/quickstart.md)
  - [Hardware overview: clocks, peripherals, LEDs](https://github.com/sipeed/TangMega-138KPro-example/blob/main/ae350/docs/hardware.md)
  - [Flash A layout, MultiBoot and SOFT_USB bridge](https://github.com/sipeed/TangMega-138KPro-example/blob/main/ae350/docs/flash-multiboot.md)
- **Board information:**
  [Sipeed Tang MEGA 138K Pro wiki](https://wiki.sipeed.com/hardware/en/tang/tang-mega-138k/mega-138k-pro.html)
- **Software issues and pull requests:** use this repository's Issues/PRs.
- **Hardware/RTL issues:** use the
  [hardware repository issues](https://github.com/sipeed/TangMega-138KPro-example/issues).
  Contributions to the bus matrix refactor are especially welcome (see
  [Work in progress](#work-in-progress)).
- When reporting a problem, include the board revision, bitstream and
  software versions/hashes, and the UART console log.

## Acknowledgements

This demo builds on hardware, tools, documentation and open-source work from
many people and projects:

- **GOWIN Semiconductor** for the GW5AST-138 FPGA, the AE350 RISC-V SoC hard
  core and its documentation/reference designs.
- **Sipeed** for the Tang MEGA 138K Pro board, documentation and example
  repository.
- **Linux kernel**, **U-Boot**, **OpenSBI**, **Buildroot** and the
  **linux-on-litex-vexriscv** (PR #463) projects and contributors.
- **LiteX / LiteEth / LiteSDCard** and the other open-source driver and
  package projects included through Buildroot.
- Everyone who tested the board, reported issues and provided feedback.

Special thanks to the open-source community, especially **LiteX**, and to
all the open-source projects that inspired and made this work possible:

- [LiteX](https://github.com/enjoy-digital/litex)
- [LiteEth](https://github.com/enjoy-digital/liteeth)
- [LiteSDCard](https://github.com/enjoy-digital/litesdcard)
- [linux-on-litex-vexriscv](https://github.com/litex-hub/linux-on-litex-vexriscv)
- [Linux kernel](https://www.kernel.org/)
- [U-Boot](https://github.com/u-boot/u-boot)
- [OpenSBI](https://github.com/riscv-software-src/opensbi)
- [Buildroot](https://buildroot.org/)
- [RISC-V GNU toolchain](https://github.com/riscv-collab/riscv-gnu-toolchain)
- [musl libc](https://musl.libc.org/)
- [GCC](https://gcc.gnu.org/), [binutils](https://www.gnu.org/software/binutils/) and [GDB](https://www.gnu.org/software/gdb/)
- [QEMU](https://www.qemu.org/), [Verilator](https://www.verilator.org/) and [cocotb](https://www.cocotb.org/)

> *A small holiday observation:* according to GOWIN's official website at
> the time of writing, AE350 is listed among its MCU-class parts, while the
> Linux-capable MPU lineup features `Gowin_GoRV32_Pro`,
> `Gowin_GoRV32_Plus`, `Gowin_GoRV64`... — so official AE350 Linux support
> seems to have quietly wandered off. Fortunately this project still made
> it out as an open-source Christmas present. Huge thanks to the open-source
> community, especially LiteX; without their work, AE350 might still be
> waiting for a normal Linux. Merry Christmas! 🎄

## License and third-party notices

Original build scripts, configuration and code authored for this repository
are provided under **Apache-2.0** (see `LICENSE`). Original documentation
(`README.md`, `docs/`, component READMEs and notices) is provided under
**CC-BY-SA-4.0**, matching the hardware companion repository convention.
Upstream-derived components retain their own licenses: Linux is GPL-2.0
WITH Linux-syscall-note, U-Boot and Buildroot are GPL-2.0+, OpenSBI is
BSD-2-Clause, and the bundled BusyBox/Bash/musl/ncurses, kernel modules,
firmware and helper binaries follow their upstream licenses.

- [`LICENSING.md`](LICENSING.md) — license scope map and the **GPL
  boundary/isolation policy**: GPL-derived software stays in this separate
  software repository and is not copied/linked into the Apache-2.0
  hardware/RTL repository.
- [`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md) — component versions,
  files and license notices.
- [`SOURCE-OFFER.md`](SOURCE-OFFER.md) — corresponding source and rebuild
  recipes for the prebuilt binaries.
- [`LICENSES/`](LICENSES/README.md) — full license texts.
