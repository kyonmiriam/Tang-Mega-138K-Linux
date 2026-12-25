[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# SD card layout and auto-expansion

## GPT layout

The validated SD image is GPT with 512-byte sectors.

| Partition | Type | GUID type | Start LBA | Sectors | Size | Name |
| --- | --- | --- | ---: | ---: | ---: | --- |
| p1 | FAT32 ESP | `C12A7328-F81F-11D2-BA4B-00A0C93EC93B` | 8192 | 524288 | 256 MiB | `AE350BOOT` |
| p2 | Linux filesystem (ext4) | `0FC63DAF-8483-4772-8E79-3D69D8477DE4` | 532480 | 4194304 | 2 GiB | `AE350ROOT` |

The 2 GiB image total is 4,726,817 sectors (2,420,130,304 bytes) including
the backup GPT. The root filesystem uses 1 KiB blocks
(`-b 1024`, no 64bit feature). FAT32 p1 uses 1 KiB clusters (`-s 2`).

## p1 contents

```
/                 FAT32 root (label AE350BOOT)
├── image                    raw Linux Image (see size gate below)
├── ae350.dtb                50 MHz hard-DMA DTB (primary)
├── boot.cmd                 EFI boot script source
├── boot.scr                 compiled boot menu
├── linux.scr                compiled boot.cmd
├── initrd.gz                small /init that mounts p2 and switch_root
├── boot.env                 commented optional bootargs override
└── fallback/
    └── ae350-fallback.dtb   pristine copy of ae350.dtb
```

`boot.cmd` pins `kern_bytes = 0x1435C00` (21,191,680 bytes) and
`initrd_bytes = 0x21B` (539 bytes); the image and initrd size checks are
mandatory fail-closed gates. The `boot.scr` menu pins `linux.scr` size to
`0x17AC` (6060 bytes).

### DTB files and backup chain

- `ae350.dtb` is the primary 50 MHz hard-DMA DTB (compiled from
  `linux/dts/ae350-sd-dmac.dts` by `linux/build.sh`).
- `fallback/ae350-fallback.dtb` is a pristine copy of the same DTB used as
  the second DTB fallback if the primary is missing or fails `fdt addr`.
  Keep both files identical whenever you update the DTB (the build script
  populates both from `sd-image/p1/`).
- If both SD copies are invalid, `boot.cmd` tries a third fallback: a
  16 KiB raw DTB read from Flash B at offset `0x00E00000` via
  `sf probe 0:1` / `sf read`. If no valid DTB is found, the boot fails
  closed and does not call `bootefi`.
- Optional `overlays/ae350-overlay.dtbo` is applied when present; the
  WS2812 and RXV DT gates are evaluated after the overlay.

See [boot-chain.md](boot-chain.md) for the complete three-tier DTB fallback
description, DTB variants (`ae350-sd-dmac-25mhz.dts`, experimental
`ae350-rxv.dts`), and safe update steps.

## p2 contents and first-boot auto-expansion

p2 is a 2 GiB ext4 root filesystem with Buildroot userland (bash default
shell, primed-LR/SC musl, on-target toolchain, fan helper, GPT expander,
etc.). RTL8723BS/DS Wi-Fi modules and firmware are included but disabled by
default and are not officially integrated or validated; experimental Wi-Fi
use also needs a PMOD-to-SDCard adapter (or any Digilent-PMOD-compatible
module) on PMOD0 and an SDIO Wi-Fi module (not USB; the adapter and SDIO
modules are sold in Sipeed's Taobao/AliExpress stores). The currently
project-compatible module is the **RTL8723BS**; theoretically any SDIO Wi-Fi
module can be used, but other modules require manually porting the
driver/firmware. See [status.md](status.md) and
[../buildroot/README.md](../buildroot/README.md).
On first boot,
`/etc/init.d/S21ae350-expand-rootfs-gpt` runs
`/usr/sbin/ae350-expand-rootfs-gpt`:

- validates protective MBR, primary/backup GPT and CRCs, fixed p1/p2 type
  GUIDs, geometry, and p1 preservation;
- grows p2 to the last usable LBA of the physical card (even sector count);
- writes the table, calls `partx -u`, and `resize2fs` (or requests one
  reboot via exit code 10 and the bounded attempt marker);
- preserves p1, disk GUID, partition GUIDs and names; never shrinks or
  creates filesystems.

The packaged p2 is 2 GiB before expansion; the card's p2 is expanded to the
actual card capacity on first boot.
