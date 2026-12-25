[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Third-party notices

This repository contains original scripts, configuration and documentation
for the AE350 Linux demo, together with upstream-derived patches,
configuration and prebuilt binaries. This file lists the third-party
components, their pinned versions and licenses.

- Full license texts: [`LICENSES/README.md`](LICENSES/README.md)
- License scope map and GPL boundary/isolation policy:
  [`LICENSING.md`](LICENSING.md)
- Corresponding source for prebuilt artifacts:
  [`SOURCE-OFFER.md`](SOURCE-OFFER.md)

## Original work

- Original AE350 scripts, build recipes, configuration and source authored
  for this package: **Apache-2.0** (`LICENSE`; SPDX headers in original
  source files).
- Original AE350 documentation (`README.md`, `docs/`, component READMEs and
  notices): **CC-BY-SA-4.0**.
- Files under `upstream/` are unmodified Git submodules and remain under
  their upstream licenses; they are not re-licensed here.

## Linux kernel (6.14.5)

Upstream: `gregkh/linux` tag `v6.14.5`, commit
`aeaee199900ee618e676698d21e4ac788f54572f` (`upstream/linux`).
License: **GPL-2.0 WITH Linux-syscall-note** (`LICENSES/GPL-2.0.txt`,
`LICENSES/Linux-syscall-note.txt`).

- `linux/patches/0001-gowin-ae350-linux-6.14.5.patch`, `linux/config/*`,
  `linux/dts/*`, `linux/initramfs/*`: kernel-derived patches/config/DTS
  (DTS copies carry `SPDX-License-Identifier: GPL-2.0+`; `linux/dts/Makefile`
  is `GPL-2.0`).
- `linux/prebuilt/Image.gz`: kernel image, GPL-2.0 WITH Linux-syscall-note;
  includes the embedded initramfs binaries listed below.
- `buildroot/overlay/lib/modules/6.14.5/kernel/drivers/net/wireless/realtek/rtw88/*.ko`:
  Linux 6.14.5 modules, **Dual BSD/GPL** (`modinfo license=Dual BSD/GPL`).
- `buildroot/overlay/lib/modules/6.14.5/kernel/drivers/staging/rtl8723bs/r8723bs.ko`:
  Linux 6.14.5 module, **GPL-2.0** (`modinfo license=GPL`).

## U-Boot (v2026.10)

Upstream: `u-boot/u-boot` tag `v2026.10`, commit
`5508406582f6f7120dce0c4b3059819a41788db2` (`upstream/u-boot`).
License: **GPL-2.0+** (`LICENSES/GPL-2.0.txt`). U-Boot's `Licenses/` directory
in the submodule contains its full notice texts; the `GPL-2.0` text is also
provided in `LICENSES/GPL-2.0.txt`.

- `uboot/patches/0000-gowin-ae350-uboot-v2026.10-base.patch` (AE350/Gowin
  vendor delta relative to upstream v2026.10) and
  `uboot/patches/0001`–`0012` — local commit series.
- `uboot/config/*` — configuration fragments and reference control DTS
  (`ae350_32.dts` and `ae350-u-boot.dtsi` carry `SPDX-License-Identifier:
  (GPL-2.0 OR MIT)`).
- `uboot/prebuilt/*` (`u-boot.bin`, `u-boot-nodtb.bin`, `u-boot-spl.bin`,
  `u-boot.itb`, `c1-flash-a-0x00600000.bin`, `ae350_32.dtb`, `config-final`)
  — U-Boot binaries/DTB/config (DTB dual `GPL-2.0 OR MIT`). The FIT image
  embeds OpenSBI `fw_dynamic.bin` (**BSD-2-Clause**).

## OpenSBI (v1.9)

Upstream: `riscv-software-src/opensbi` tag `v1.9`, commit
`cbf9f6734dd85a982c63e3cb5db7ffe09da839ca` (`upstream/opensbi`).
License: **BSD-2-Clause** (`opensbi/COPYING.BSD` retained in the repository;
`LICENSES/BSD-2-Clause.txt`).

- `opensbi/patches/*`, `opensbi/config/*`, `opensbi/dts/ae350-pmu.dtsi`
  (reference PMU DT fragment based on the upstream OpenSBI Andes example).
- `opensbi/prebuilt/fw_dynamic.bin`, `opensbi/prebuilt/fw_jump.bin`.

## Buildroot and rootfs packages

Buildroot itself: `buildroot/buildroot` tag `2025.02.9`, commit
`a6758069c24166b757580af1ea30d3304d9fd5d1` (`upstream/buildroot`).
Buildroot is **GPL-2.0+** (`upstream/buildroot/COPYING`). Original AE350
files in `buildroot/` (build helpers, external tree metadata/recipes,
fragments and overlay scripts) are **Apache-2.0** unless noted below.

### Package patches in `buildroot/external/ae350-ilp32d/patches/`

Patches inherit the license of the package they modify:

| Patch | Package / upstream license |
| --- | --- |
| `musl/0001-riscv32-prime-ae350-lrsc.patch` | musl (**MIT**); author Florent Kermarrec |
| `gcc/0001-libatomic-software-lock-path.patch`, `gcc/0002-libatomic-flag-software.patch` | GCC (**GPL-3.0+**) |
| `lrzsz/0001-zreadline-use-sigaction-without-SA_RESTART.patch` | lrzsz (**GPL-2.0+**) |
| `m4/0001-gnulib-skip-N3322-glibc-c23-collision.patch` | m4 / gnulib (**GPL-3.0+**) |

### Custom package recipes in `buildroot/external/ae350-packages/`

No source tarballs or package binaries from these recipes are committed to
the repository; Buildroot downloads/builds them. License metadata recorded in
the recipes:

| Package | License |
| --- | --- |
| `fastfetch` (source pinned to commit `17bb3fd2384bd814b421d73b8c8b8d08e06cfa26`) | MIT |
| `ae350-sync` (local source `sync_primed.c`) | MIT (`sync_primed.c` carries an MIT SPDX header) |
| `p7zip-full` 17.05 | LGPL-2.1+ with unRAR restriction |
| `fio-ae350` 3.38 | GPL-2.0 |
| `gcc-target` 13.4.0 (in `ae350-ilp32d`) | GPL-2.0, GPL-3.0, LGPL-2.1, LGPL-3.0 |

Buildroot also selects many other packages in `buildroot/fragments/`
(`r106a.fragment`, `r110.fragment`); their license metadata comes from the
Buildroot 2025.02.9 package definitions and upstream sources (Buildroot's
`legal-info` target can emit the complete list for a local build).

### Prebuilt initramfs binaries in `linux/initramfs/files/`

These binaries were built from Buildroot 2025.02.9 package sources and are
stored in the repository so the prebuilt kernel image can use the embedded
initramfs:

| Binary | Component / version | License / notice text |
| --- | --- | --- |
| `bin/bash` | GNU Bash 5.2.37 | GPL-3.0+ (`LICENSES/GPL-3.0.txt`) |
| `bin/busybox` | BusyBox 1.37.0 | GPL-2.0 only, plus bzip2-1.0.4 applet (`LICENSES/busybox-LICENSE.txt`, `LICENSES/busybox-bz-LICENSE.txt`) |
| `lib/libc.so` | musl 1.2.5 | MIT (`LICENSES/musl-COPYRIGHT.txt`, `LICENSES/MIT.txt`) |
| `usr/lib/libreadline.so.8`, `usr/lib/libhistory.so.8` | GNU readline 8.2 | GPL-3.0+ (`LICENSES/GPL-3.0.txt`) |
| `usr/lib/libncurses.so.6` | ncurses 6.4 | MIT-style with advertising clause (`LICENSES/ncurses-COPYING.txt`) |
| `files/init` | original AE350 diagnostic script | Apache-2.0 |

### Prebuilt overlay binaries, kernel modules and firmware

| Artifact in `buildroot/overlay/` | Component / version | License / notice text |
| --- | --- | --- |
| `lib/modules/6.14.5/.../rtw88/*.ko` | Linux 6.14.5 rtw88 modules | Dual BSD/GPL (`LICENSES/BSD-2-Clause.txt`, `LICENSES/GPL-2.0.txt`) |
| `lib/modules/6.14.5/.../r8723bs.ko` | Linux 6.14.5 RTL8723BS module | GPL-2.0 (`LICENSES/GPL-2.0.txt`) |
| `usr/lib/ae350-expand/bin/partx` | util-linux 2.40.2 | GPL-2.0+ with LGPL-2.1+/BSD/MIT/ISC components (`LICENSES/util-linux-README.licensing.txt` and texts in `LICENSES/`) |
| `usr/lib/ae350-expand/bin/resize2fs` | e2fsprogs 1.47.2 | GPL-2.0 with LGPL-2.0 / MIT-like / BSD-style components (`LICENSES/e2fsprogs-NOTICE.txt`) |
| `lib/firmware/regulatory.db`, `regulatory.db.p7s` | wireless-regdb 2025.10.07 | ISC, copyright Luis R. Rodriguez, Johannes Berg, Michael Green et al. (`LICENSES/wireless-regdb-LICENSE.txt`) |
| `lib/firmware/rtl8723bs_nic.bin` | linux-firmware 20250211 | Realtek RTL Wi-Fi firmware license (`LICENSES/rtlwifi_firmware-LICENCE.txt`) |

The `lib/modules/6.14.5/` metadata files are generated alongside those kernel
modules.

## SD image payload

- `sd-image/p1/boot.scr`, `linux.scr` — compiled from original
  `sd-image/p1/boot-menu.cmd` / `boot.cmd` with `tools/mkbootscr.py`
  (Apache-2.0).
- `sd-image/p1/boot.env`, `boot.cmd`, `boot-menu.cmd` — original
  configuration/scripts (Apache-2.0).
- `sd-image/p1/initrd.gz` — contains the original `/init` script source at
  `sd-image/src/initrd-init` (Apache-2.0).
- `sd-image/p1/ae350.dtb`, `fallback/ae350-fallback.dtb` — compiled from
  `linux/dts/ae350-sd-dmac.dts` (**GPL-2.0+**).

## `upstream/` submodules

| Submodule | Upstream | License |
| --- | --- | --- |
| `upstream/linux` | `gregkh/linux` `v6.14.5` (`aeaee199900ee618e676698d21e4ac788f54572f`) | GPL-2.0 WITH Linux-syscall-note |
| `upstream/u-boot` | `u-boot/u-boot` `v2026.10` (`5508406582f6f7120dce0c4b3059819a41788db2`) | GPL-2.0+ |
| `upstream/opensbi` | `riscv-software-src/opensbi` `v1.9` (`cbf9f6734dd85a982c63e3cb5db7ffe09da839ca`) | BSD-2-Clause |
| `upstream/buildroot` | `buildroot/buildroot` `2025.02.9` (`a6758069c24166b757580af1ea30d3304d9fd5d1`) | GPL-2.0+ |
| `upstream/linux-on-litex-vexriscv` | `litex-hub/linux-on-litex-vexriscv` branch `feat/gowin-ae350-linux` (`889016988ac5bfc50219984e4a28c182b4dd286c`) | BSD-2-Clause |

## GPL boundary / isolation from hardware RTL

The hardware/RTL companion repository (`TangMega-138KPro-example`) is a
separate Apache-2.0 project. The GPL/BSD/MIT/CC-BY-SA third-party material
listed here is present only in this software repository (or in the separately
built rootfs/SD image), not in the FPGA RTL or bitstream. Do not copy the
GPL-licensed files or prebuilt GPL binaries from this repository into the
hardware/RTL repository. See [`LICENSING.md`](LICENSING.md) for the full
boundary policy.
