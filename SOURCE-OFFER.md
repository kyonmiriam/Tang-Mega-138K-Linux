[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Corresponding source for prebuilt artifacts

This repository intentionally ships a small set of prebuilt binaries/images
so that the board can be brought up without rebuilding everything first.
For every GPL/LGPL-bearing binary or image in the repository, the complete
corresponding source is the pinned upstream source plus the patches,
configuration and build scripts in this repository, as listed below.

Upstream sources are stored in Git submodules under `upstream/` (or can be
fetched from the exact upstream commit URLs); initialize them with:

```bash
git submodule update --init --recursive --depth 1
```

The build recipes are documented in [`docs/build.md`](docs/build.md). If you
need the corresponding source for a binary you received without the source
checkout, use the upstream locations and repository files below, or open an
issue in this repository.

## Prebuilt artifacts and corresponding source

| Artifact in this repository | Corresponding source / rebuild path | License |
| --- | --- | --- |
| `linux/prebuilt/Image.gz` (uncompressed to `Image` for SD p1) | Linux **6.14.5**, `gregkh/linux` commit `aeaee199900ee618e676698d21e4ac788f54572f` (`upstream/linux`) + `linux/patches/0001-gowin-ae350-linux-6.14.5.patch` + `linux/config/config-6.14.5-ae350` + `linux/dts/` + `linux/initramfs/`; rebuild with `./linux/build.sh` | GPL-2.0 WITH Linux-syscall-note (embedded initramfs programs retain their own licenses; see below) |
| `linux/initramfs/files/bin/bash`, `.../lib/libreadline.so.8`, `.../lib/libhistory.so.8` | Buildroot **2025.02.9** package builds: bash 5.2.37, readline 8.2; source tarballs/URLs/hashes in `upstream/buildroot/package/bash/` and `upstream/buildroot/package/readline/`; rootfs/initramfs build via `./buildroot/build.sh` and `linux/initramfs/` | GPL-3.0+ |
| `linux/initramfs/files/bin/busybox` | Buildroot **2025.02.9** package build: BusyBox 1.37.0; source/URL/hash in `upstream/buildroot/package/busybox/` | GPL-2.0 only (+ bzip2-1.0.4 applet; `LICENSES/busybox-LICENSE.txt`, `LICENSES/busybox-bz-LICENSE.txt`) |
| `linux/initramfs/files/lib/libc.so` | Buildroot **2025.02.9** musl 1.2.5 toolchain/libc source; see `upstream/buildroot/package/musl/` and Buildroot musl toolchain build | MIT (`LICENSES/musl-COPYRIGHT.txt`) |
| `linux/initramfs/files/usr/lib/libncurses.so.6` | Buildroot **2025.02.9** ncurses 6.4 source; see `upstream/buildroot/package/ncurses/` | MIT-style with advertising clause (`LICENSES/ncurses-COPYING.txt`) |
| `uboot/prebuilt/*` (`u-boot.bin`, `u-boot-nodtb.bin`, `u-boot-spl.bin`, `u-boot.itb`, `c1-flash-a-0x00600000.bin`, `ae350_32.dtb`, `config-final`) | U-Boot **v2026.10**, `u-boot/u-boot` commit `5508406582f6f7120dce0c4b3059819a41788db2` (`upstream/u-boot`) + `uboot/patches/*.patch` (0000–0012) + `uboot/config/*` + `opensbi/prebuilt/fw_dynamic.bin` (for FIT); rebuild with `./uboot/build.sh` | GPL-2.0+ (U-Boot); DTB dual `GPL-2.0 OR MIT` per its DTS SPDX; FIT contains OpenSBI BSD-2-Clause |
| `opensbi/prebuilt/fw_dynamic.bin`, `fw_jump.bin` | OpenSBI **v1.9**, `riscv-software-src/opensbi` commit `cbf9f6734dd85a982c63e3cb5db7ffe09da839ca` (`upstream/opensbi`) + `opensbi/patches/*.patch` + `opensbi/config/*`; rebuild with `./opensbi/build.sh dynamic` / `jump` | BSD-2-Clause (`opensbi/COPYING.BSD`, `LICENSES/BSD-2-Clause.txt`) |
| `sd-image/p1/ae350.dtb`, `fallback/ae350-fallback.dtb` | Compiled from `linux/dts/ae350-sd-dmac.dts` (kernel DTC) by the Linux build flow; rebuild via `./linux/build.sh` | GPL-2.0+ (DTS source SPDX) |
| `sd-image/p1/initrd.gz` | Contains the `/init` script source at `sd-image/src/initrd-init` (tracked in this repository) | Apache-2.0 |
| `sd-image/p1/boot.scr`, `linux.scr` | Compiled from `sd-image/p1/boot-menu.cmd` and `sd-image/p1/boot.cmd` using `tools/mkbootscr.py` (see `docs/build.md`) | Apache-2.0 (original script sources) |
| `buildroot/overlay/lib/modules/6.14.5/kernel/drivers/net/wireless/realtek/rtw88/*.ko` | Linux **6.14.5** kernel source (`upstream/linux`, commit above) + `linux/config/config-6.14.5-ae350` (`CONFIG_RTW88*=m`); built as kernel modules | Dual BSD/GPL (`LICENSES/BSD-2-Clause.txt`, `LICENSES/GPL-2.0.txt`) |
| `buildroot/overlay/lib/modules/6.14.5/kernel/drivers/staging/rtl8723bs/r8723bs.ko` | Linux **6.14.5** kernel source (`upstream/linux`, commit above) + `linux/config/config-6.14.5-ae350` (`CONFIG_RTL8723BS=m`) | GPL-2.0 (`LICENSES/GPL-2.0.txt`) |
| `buildroot/overlay/lib/firmware/regulatory.db`, `regulatory.db.p7s` | wireless-regdb **2025.10.07** (`upstream/buildroot/package/wireless-regdb/` package metadata; upstream wireless-regdb source/database) | ISC (`LICENSES/wireless-regdb-LICENSE.txt`) |
| `buildroot/overlay/lib/firmware/rtl8723bs_nic.bin` | linux-firmware **20250211** (`rtlwifi/rtl8723bs_nic.bin`; package metadata in `upstream/buildroot/package/linux-firmware/`) | Realtek RTL Wi-Fi firmware license (`LICENSES/rtlwifi_firmware-LICENCE.txt`) |
| `buildroot/overlay/usr/lib/ae350-expand/bin/partx` | util-linux **2.40.2** (`upstream/buildroot/package/util-linux/` package metadata; Buildroot target binary) | GPL-2.0+ and component licenses; see `LICENSES/util-linux-README.licensing.txt` |
| `buildroot/overlay/usr/lib/ae350-expand/bin/resize2fs` | e2fsprogs **1.47.2** (`upstream/buildroot/package/e2fsprogs/` package metadata; Buildroot target binary) | GPL-2.0 with LGPL-2.0/MIT-like/BSD-style components; see `LICENSES/e2fsprogs-NOTICE.txt` |

`linux/initramfs/files/init` is also an original Apache-2.0 script included
in the embedded initramfs. Other scripts/configs in `buildroot/` and
`sd-image/` are original Apache-2.0 material unless a specific notice says
otherwise.

## Upstream source locations (pinned)

| Upstream | Repository | Ref / commit |
| --- | --- | --- |
| Linux kernel | `https://github.com/gregkh/linux` (`upstream/linux`) | `v6.14.5` (`aeaee199900ee618e676698d21e4ac788f54572f`) |
| U-Boot | `https://github.com/u-boot/u-boot` (`upstream/u-boot`) | `v2026.10` (`5508406582f6f7120dce0c4b3059819a41788db2`) |
| OpenSBI | `https://github.com/riscv-software-src/opensbi` (`upstream/opensbi`) | `v1.9` (`cbf9f6734dd85a982c63e3cb5db7ffe09da839ca`) |
| Buildroot | `https://github.com/buildroot/buildroot` (`upstream/buildroot`) | `2025.02.9` (`a6758069c24166b757580af1ea30d3304d9fd5d1`) |
| linux-on-litex-vexriscv | `https://github.com/litex-hub/linux-on-litex-vexriscv` (`upstream/linux-on-litex-vexriscv`) | `feat/gowin-ae350-linux` (`889016988ac5bfc50219984e4a28c182b4dd286c`) |

Buildroot package tarballs (bash, busybox, musl, readline, ncurses,
util-linux, e2fsprogs, wireless-regdb, linux-firmware and the other rootfs
packages) are fetched by Buildroot 2025.02.9 from the upstream URLs/hashes in
`upstream/buildroot/package/*/*.mk` and `*.hash`. The rootfs/SD images
generated by `buildroot/build.sh` and `sd-image/build_sd_image.sh` are not
committed to this repository.

## License texts and notices

Full texts are in [`LICENSES/`](LICENSES/README.md); component-level notices,
attributions and the GPL boundary/isolation policy are in
[`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md) and
[`LICENSING.md`](LICENSING.md).
