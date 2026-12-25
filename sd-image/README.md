[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# SD card image (GPT)

`sd-image/p1/` is the FAT32 boot partition payload; `build_sd_image.sh`
assembles the GPT image with p1 + the rootfs ext4 p2.

## p1 payload files

| File | Bytes | SHA-256 |
| --- | ---: | --- |
| `image` (generated from `../linux/prebuilt/Image.gz`) | 21191680 | see `linux/prebuilt/Image.gz` |
| `ae350.dtb` (50 MHz hard-DMAC) | 8772 | `604e024b4dbe95ddc5ee6796817b2ae943fcce05b3b8d495146861b82c158969` |
| `fallback/ae350-fallback.dtb` | 8772 | `604e024b4dbe95ddc5ee6796817b2ae943fcce05b3b8d495146861b82c158969` |
| `boot.cmd` | 5988 | `0d44522498ab14140e35b636cf8cf8a77b7c7fc92448d21f01180a90fbb7e3ea` |
| `boot.scr` | 1310 | `01d82e2aa1338def64a106e646d03766e5dbe3916426a0b9231562c50fe7bfc7` |
| `linux.scr` | 6060 | `7128a367dc2774625a0feecdd56a41c62b9b35d5429fa6210a0e63c2810e6bb4` |
| `initrd.gz` (`/init` mounts p2 and switch_root) | 539 | `8b886e11ae12d4698239f4eca7bc017a8c507e7ea367650b7c08aed395f8f3e2` |
| `boot.env` | 1042 | `11a94fb11d91bc87138b9c48865336d82b12daab4fca08dda57fd95837376568` |
| `boot-menu.cmd` (source for `boot.scr`) | 1238 | `f0d22b2f3f349ca211a528b843f847e3acff7cac34463758ec07261068fa7f46` |

The console boot script is non-quiet (`console=ttyS0,115200 earlycon
rdinit=/init`). `boot.scr` is the bootmenu (`Linux boot` / `Memory test`);
`linux.scr` is the compiled `boot.cmd` executing the EFI-stub boot with
Image/initrd size gates, DTB fallback chain, WS2812/RXV gates and
`bootefi`. Boot script sources are in `sd-image/p1` and `sd-image/src/`;
regenerate with `tools/mkbootscr.py` (see `docs/build.md`).

## Build the GPT image

```bash
./sd-image/build_sd_image.sh
# or explicit inputs:
KERNEL_IMAGE=out/linux/artifacts/Image \
ROOTFS_IMAGE=out/rootfs/images/rootfs.ext2 \
OUT=out/sd-image/ae350-linux-sd.img \
./sd-image/build_sd_image.sh
```

To use the included clean kernel build instead of rebuilding:

```bash
gzip -dc linux/prebuilt/Image.gz > /tmp/ae350-Image
KERNEL_IMAGE=/tmp/ae350-Image ROOTFS_IMAGE=out/rootfs/images/rootfs.ext2 \
OUT=out/sd-image/ae350-linux-sd.img ./sd-image/build_sd_image.sh
```

Geometry: p1 `8192/524288` sectors (256 MiB FAT32, label `AE350BOOT`),
p2 `532480/4194304` sectors (2 GiB ext4, label `AE350ROOT`) plus backup GPT
(33 sectors), total 4,726,817 sectors for the 2 GiB rootfs. The script checks
that `KERNEL_IMAGE` matches `boot.cmd`'s `kern_bytes` gate, runs a read-only
`e2fsck -fn` on the rootfs, and runs `fsck.fat`, `sgdisk -v` and `sfdisk -V`.

Writing to a card (verify `/dev/sdX` first; destructive):

```bash
sha256sum ae350-linux-sd.img
sudo dd if=ae350-linux-sd.img of=/dev/sdX bs=4M conv=fsync status=progress
sudo sgdisk -v /dev/sdX && sudo sfdisk -V /dev/sdX
sudo fsck.fat -n /dev/sdX1 && sudo e2fsck -fn /dev/sdX2
```

Without a PC card reader, the hardware repository's
`usb2_soft/usb_sd_flash_bridge` bitstream can write the same raw image over
the **SOFT-USB** port (EP1); see
[docs/quickstart.md](../docs/quickstart.md#backup-programming-usb_sd_flash_bridge).

DTB backup tip: `p1/ae350.dtb` and `p1/fallback/ae350-fallback.dtb` should
stay identical; see [docs/boot-chain.md](../docs/boot-chain.md) for the full
SD + Flash B DTB fallback chain.

On first boot p2 is auto-expanded to the physical card size by
`S21ae350-expand-rootfs-gpt`; the GPT backup table is moved and p2 resized
in place (one bounded reboot may occur if `partx` cannot update the live
kernel table).
