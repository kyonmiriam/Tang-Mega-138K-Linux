[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# AE350 Linux quick start

This guide covers writing or building the software SD card and bringing up the
Linux console on the Sipeed Tang MEGA 138K Pro board.

This is a demo software package and may be updated; see
[status.md](status.md) for current limitations (notably the 64-bit AHB
memory-bandwidth bottleneck, PIO-only slow Ethernet, and Wi-Fi not being
officially integrated) and [performance-history.md](performance-history.md)
for performance notes.

## Hardware and console

- Sipeed Tang MEGA 138K Pro (**GW5AST-138B**, `GW5AST-LV138FPG676AC1/I0`).
- FPGA bitstream from the hardware companion package (`ae350_linux_demo`).
- A microSD card with the software image (GPT: p1 FAT32 boot, p2 ext4 root).
  The image is about 2.25 GiB (2.42 GB) before first-boot expansion; use a
  card larger than the image, and note that writing the image erases the
  card.
- A Linux x86_64 host if you need to build the rootfs/SD image (see
  [build-environment.md](build-environment.md)). The prebuilt kernel, U-Boot
  and OpenSBI artifacts are included in this repository, but the generated
  Buildroot rootfs and assembled SD image are not committed.
- A **3.3 V** USB-UART adapter connected to CPU UART2 on the 2x20 header:

  | Adapter | Board pin | Signal |
  | --- | --- | --- |
  | RX | `R23` | `UART2_TXD` |
  | TX | `T25` | `UART2_RXD` |
  | GND | board GND | common ground |

  Do not connect a 5 V adapter. The onboard USB-C port marked **JTAG|UART**
  is FPGA configuration JTAG / PL diagnostic UART (P15); it is not the Linux
  CPU console. For AE350 CPU JTAG debugging, OpenOCD, and nSRST on the 2x20
  header, see [jtag-debug.md](jtag-debug.md).

- Terminal: **115200 8N1**, no flow control, raw mode:

  ```bash
  stty -F /dev/ttyUSB<port> 115200 cs8 -cstopb -parenb -crtscts raw -echo
  ```

## SD card image

The validated SD layout is GPT with two partitions:

| Partition | Start LBA | Sectors | Size | Type | Contents |
| --- | ---: | ---: | ---: | --- | --- |
| p1 | 8192 | 524288 | 256 MiB | FAT32 (`C12A7328-...`) | `image`, `ae350.dtb`, `boot.scr`, `boot.cmd`, `linux.scr`, `initrd.gz`, `boot.env`, `fallback/ae350-fallback.dtb` |
| p2 | 532480 | 4194304 | 2 GiB (before expansion) | ext4 (`0FC63DAF-...`) | Linux root filesystem |

No complete SD card image is stored in Git. Build one with
`sd-image/build_sd_image.sh` from a kernel `Image` and a Buildroot rootfs
`rootfs.ext2` (see [build.md](build.md); the included
`linux/prebuilt/Image.gz` can be used without rebuilding the kernel). If you
already have a validated image, verify its SHA-256 and write it to the card
(not a whole disk):

```bash
sha256sum ae350-linux-sd.img
sudo dd if=ae350-linux-sd.img of=/dev/sdX bs=4M conv=fsync status=progress
sudo sgdisk -v /dev/sdX
sudo sfdisk -V /dev/sdX
sudo fsck.fat -n /dev/sdX1
sudo e2fsck -fn /dev/sdX2
```

The first boot auto-expands p2 to fill the physical card (a one-time UUID /
GPT backup relocation may reboot once; this is expected).

## Boot on the board

1. Program the FPGA bitstream and AE350 PS software payload to Flash A (or
   download the bitstream to SRAM for a temporary test):

   | Flash A range | Image | Program at |
   | --- | --- | --- |
   | PL slot 1 (`0x000000..0x5FFFFF`) | `ae350_linux_demo/ae350_linux_demo.fs` from the hardware package | `0x000000` |
   | PS slot 1 (`0x600000..0x7FFFFF`) | `uboot/prebuilt/c1-flash-a-0x00600000.bin` (SPL + FIT with OpenSBI/U-Boot) | `0x00600000` |

   The `.fs` image contains the PL bitstream only. On a fresh or unprogrammed
   board, program the PS payload at `0x00600000` as well (it fits in the
   2 MiB PS slot 1, `0x600000..0x7FFFFF`, sha256
   `6ca1e0e362f8a404f9ecc1aa812ac05c9af11cd4dfd7502b9f445d9237c4f9b3`).
   If the board already has a compatible U-Boot 2026.10 in PS slot 1, only
   the SD card needs updating. Do not overwrite PL slot 2
   (`0x800000..0xDFFFFF`, `usb_sd_flash_bridge` service image) unless
   intended.
2. Insert the SD card, attach the 3.3 V UART adapter to the header pins above,
   and open the terminal at 115200 8N1.
3. Power on or press reset. The expected chain is:

   ```text
   U-Boot SPL
   OpenSBI v1.9 (... srst,pmu ...)
   U-Boot 2026.10 (...)
   AE350 SD EFI boot: mmc 0:1
   ...
   Linux version 6.14.5 (build@ae350) ... #143 ...
   ...
   ```

   U-Boot's mainline boot path sources `boot.scr`, which displays a 5-second
   boot menu (`Linux boot` default, `Memory test` second entry) before
   running `linux.scr`.
4. Log in on the console with username `root` and an empty password (press
   Enter). There is no default SSH password. Change the root password with
   `passwd` after first login, or set `BR2_TARGET_GENERIC_ROOT_PASSWD` in your
   local Buildroot configuration for production.

If the console stays silent, see [Troubleshooting](#troubleshooting).

## First login, network and SSH

- **Root password:** serial console login is **username `root` with an empty
  password (press Enter)** with the packaged defconfig. There is no default
  SSH password. Change it with `passwd` after first login, or set
  `BR2_TARGET_GENERIC_ROOT_PASSWD` in a local Buildroot fragment before
  building.
- **Network:** `eth0` is configured for DHCP (`BR2_SYSTEM_DHCP="eth0"`).
  Check the address with `ip addr show eth0`. Ethernet is PIO-only with no
  DMA and low throughput; treat it as a management interface. Wi-Fi is
  disabled by default and not integrated (see [status.md](status.md)).
- **SSH:** Dropbear is installed with `/etc/default/dropbear` set to `-s -g`
  (key-only logins). **No authorized key or host key is shipped.** Add your
  public key (for example over the serial console, zmodem, or a local rootfs
  overlay):

  ```sh
  mkdir -p /root/.ssh
  chmod 700 /root/.ssh
  # paste your public key into /root/.ssh/authorized_keys
  chmod 600 /root/.ssh/authorized_keys
  /etc/init.d/S50dropbear restart
  ```

  Host keys are generated at startup (`-R`); connect with
  `ssh root@<board-ip>`.
- **Fan and LED:** the ADT7475-compatible fan policy starts automatically via
  `/etc/init.d/S20ae350-fan` (configuration `/etc/ae350-fan.conf`); the
  WS2812 RGB LED is `/sys/class/leds/ws2812b`.
- **On-target development:** `gcc`/`g++` 13.4, binutils, GDB 15.2, make,
  Python 3, 7z and benchmark/stress tools are available on the target; see
  [rootfs-packages.md](rootfs-packages.md).

## Backup programming (`usb_sd_flash_bridge`)

As an optional backup to GOWIN Programmer/JTAG and a PC card reader, the
hardware package's `usb2_soft/usb_sd_flash_bridge` bitstream (PL slot 2 at
`0x800000`, or SRAM download) exposes Flash A (EP15), Flash B (EP2) and the
SD card (EP1) over the board's **SOFT-USB** port. With the bridge loaded and
a hardware-repo checkout, the reference host utility can program the PS
payload or the SD image:

```bash
python3 usb2_soft/usb_sd_flash_bridge/host/soft_usb_bridge.py flash-write \
  --ep 15 --addr 0x00600000 \
  --in <Tang-Mega-138K-Linux>/uboot/prebuilt/c1-flash-a-0x00600000.bin --allow-flash-a
python3 usb2_soft/usb_sd_flash_bridge/host/soft_usb_bridge.py sd-init
python3 usb2_soft/usb_sd_flash_bridge/host/soft_usb_bridge.py sd-width --bits 4
python3 usb2_soft/usb_sd_flash_bridge/host/soft_usb_bridge.py sd-write \
  --lba 0 --in /path/to/ae350-linux-sd.img
```

Flash A writes require `--allow-flash-a`, a backup and a JTAG recovery path.
Disconnect the SOFT-USB cable before loading another bitstream; see
`usb2_soft/usb_sd_flash_bridge/readme.md` for details and safety notes.

## Features

- 1 GiB DDR3 memory, Linux MMU (Sv32), 800 MHz A25 core / 100 MHz AHB+APB.
  Memory bandwidth is constrained by the AE350's single 64-bit AHB port to
  the DDR3 bridge; see [status.md](status.md).
- 4-bit SD card via LiteX LiteSDCard glue with ATCDMAC300 hard DMA
  (functional, but current throughput is low).
- RGMII Gigabit Ethernet (`eth0`, LiteEth + RTL8211F) with DHCP/BOOTP and
  SSH (Dropbear; key-only default configuration; add your own key). The
  Linux driver is **PIO-only, with no DMA**, so throughput is low (a few
  Mbit/s in board tests); see [status.md](status.md).
- ADT7475-compatible fan/temperature controller with `/usr/sbin/ae350-fan-apply`
  and `/etc/ae350-fan.conf`; PCA9548 I2C mux.
- WS2812 RGB LED on atcspi200 CS0 (`/sys/class/leds/ws2812b`); Flash B SPI
  access on CS1.
- On-target gcc/g++/gdb, Python 3, and common diagnostic tools (subject
  to the rootfs packages selected in `buildroot/fragments/`).
- Wi-Fi RTL8723BS/DS modules and firmware are present in the rootfs but
  disabled by default and **not officially integrated or validated**. Using
  them requires a **PMOD-to-SDCard adapter** (or any module compatible with
  the Digilent PMOD standard) on PMOD0 and an **SDIO Wi-Fi module** (not USB);
  Sipeed's Taobao and AliExpress stores sell both the PMOD-to-SDCard adapter
  and SDIO Wi-Fi modules. The currently project-compatible module is the
  **RTL8723BS**; in principle any SDIO Wi-Fi module can be used, but other
  modules require porting the driver/firmware yourself.
- RXV SDHCI core is present in RTL on PMOD0 but disabled in the default DTB
  (`rxv_mmc` status disabled). The PMOD0/RXV pinout has been hardware-verified
  (RTL8723 registers have been read through this path); Wi-Fi experiments use
  this PMOD0 SDIO path with the adapter/module setup above.
- JTAG debugging: the onboard USB-C `JTAG|UART` port is FPGA configuration
  JTAG / PL diagnostic UART (P15); the AE350 CPU debug TAP and nSRST are on
  the 2x20 header. OpenOCD configuration, read-only CPU-state inspection and
  GDB notes are in [jtag-debug.md](jtag-debug.md).
- Backup DTB: SD p1 has `fallback/ae350-fallback.dtb`, plus an optional
  Flash B DTB fallback window; see [boot-chain.md](boot-chain.md) for the
  full three-tier fallback chain.
- Peripheral/GPIO/IRQ reference: see [peripherals.md](peripherals.md) for
  the board connection table, GPIO map, interrupt sources, register windows
  and operation cheat sheet.

## Troubleshooting

- **Console is silent:**
  - Confirm the FPGA bitstream is loaded (`done_led` is briefly on during
    DDR3 initialization and breathing once DDR3 is ready).
  - Confirm the card is inserted and p1 contains the boot files; re-run the
    read-only GPT/FAT/ext4 checks above.
  - Check UART wiring (`R23`/`T25`/GND, TX/RX crossed), 3.3 V level,
    115200 8N1 and no flow control. The onboard USB-C `JTAG|UART` port is
    not the Linux CPU console.
  - For an SRAM-only bitstream load, avoid power-cycling; reconfigure by
    JTAG instead.
- **U-Boot runs but Linux does not start:** the boot scripts have
  fail-closed size gates for `Image`, `linux.scr` and `initrd.gz`, plus DTB
  gates. Verify the p1 files against the hashes in
  [../sd-image/README.md](../sd-image/README.md), check the DTB fallback
  chain in [boot-chain.md](boot-chain.md), and see the U-Boot
  [Troubleshooting](uboot.md#troubleshooting) section.
- **First boot reboots once:** expected during p2 GPT auto-expansion when
  `partx` cannot update the live kernel table; the expander allows at most
  one bounded reboot.
- **No network or very slow network:** check the link with
  `ip link show eth0` / `ethtool eth0` and verify the DHCP lease with
  `ip addr show eth0`. Ethernet is PIO-only and slow; Wi-Fi is disabled by
  default and not officially integrated.
- **SSH connection refused or key rejected:** no authorized key is shipped;
  add your public key to `/root/.ssh/authorized_keys` with the permissions
  shown above and restart Dropbear. `-s -g` requires key authentication.
- **Build failures:** use an x86_64 Linux host (or WSL2/VM). For Buildroot
  on host GCC 16, use an available host GCC 14/15 (defaults
  `HOSTCC=gcc-15`, `HOSTCXX=g++-15`); see
  [build-environment.md](build-environment.md). If you changed the kernel
  config or initramfs size, refresh the `kern_bytes`/`linux.scr` size gates
  in [build.md](build.md).

## Notes

- Console logging is intentionally **not** `quiet`; kernel and init logs are
  visible on UART2.
- The software is a hardware bring-up/demo stack, not a production platform
  and may be updated. The kernel keeps the upstream demo `DEVMEM` posture;
  do not expose the board's console or debug interfaces to untrusted
  networks.
- U-Boot usage, SD updates, TFTP/`loadz`, `mtest` and troubleshooting are
  documented in [uboot.md](uboot.md). JTAG debugging, OpenOCD CPU-state
  inspection and nSRST are documented in [jtag-debug.md](jtag-debug.md).
  Peripheral connections, GPIO/IRQ maps and operation commands are in
  [peripherals.md](peripherals.md). The A25 cache/atomic workarounds are
  documented in [a25-cache.md](a25-cache.md). Host setup and the list of
  packages in the rootfs are in [build-environment.md](build-environment.md)
  and [rootfs-packages.md](rootfs-packages.md).
