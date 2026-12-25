[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Licensing and GPL boundary

Tang-Mega-138K-Linux is the **software companion repository** for the
Tang MEGA 138K Pro AE350 Linux demo. It is a separate project from the
hardware/RTL repository
[`sipeed/TangMega-138KPro-example`](https://github.com/sipeed/TangMega-138KPro-example).
This page is the quick map of which license applies to which parts of the
repository and records the GPL isolation boundary between the software and
the hardware/RTL design.

- Full license texts: [`LICENSES/`](LICENSES/README.md)
- Detailed component/version notices:
  [`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md)
- Corresponding source for prebuilt binaries:
  [`SOURCE-OFFER.md`](SOURCE-OFFER.md)

## Quick license map

| Path / material | License | Notes |
| --- | --- | --- |
| Root `LICENSE`; original scripts, build recipes and source/tools authored for this repo (`tools/`, `*/build.sh`, `buildroot/apply_*`, `buildroot/overlay` scripts, `sd-image/src/initrd-init`, `buildroot/external/*` except noted below) | **Apache-2.0** | Original AE350 work; SPDX headers are present in the source files |
| `README.md`, `docs/`, component `README.md` files, `LICENSING.md`, `SOURCE-OFFER.md` and `NOTICE.md` files | **CC-BY-SA-4.0** | Original documentation; same documentation convention as the hardware companion repository |
| `upstream/` Git submodules | Upstream licenses | Linux GPL-2.0 WITH Linux-syscall-note; U-Boot GPL-2.0+; OpenSBI BSD-2-Clause; Buildroot GPL-2.0+; linux-on-litex-vexriscv BSD-2-Clause. Submodule contents are not re-licensed here |
| `linux/` patches, config, DTS and prebuilt Image.gz/DTBs | **GPL-2.0** (kernel; DTS copies carry GPL-2.0+ SPDX), image **GPL-2.0 WITH Linux-syscall-note** | Kernel-derived work. `linux/build.sh` itself is original Apache-2.0 |
| `linux/initramfs/files/` prebuilt userland binaries | Mixed: GPL-3.0+ (bash, readline/libhistory), GPL-2.0 (BusyBox), MIT (musl), ncurses license | Built by Buildroot 2025.02.9 from the package versions listed in `THIRD-PARTY-NOTICES.md`; embedded into the kernel initramfs. The `init` script in that directory is original Apache-2.0 work |
| `uboot/` patches, config and `prebuilt/` binaries | **GPL-2.0+** (U-Boot); DTS copies are dual `GPL-2.0 OR MIT` | U-Boot-derived work. `uboot/build.sh` itself is original Apache-2.0 |
| `opensbi/` patches, config, DTS reference and `prebuilt/` firmware | **BSD-2-Clause** | `opensbi/COPYING.BSD` is retained. `opensbi/build.sh` itself is original Apache-2.0 |
| `buildroot/` original scripts, external trees, fragments and package recipes | **Apache-2.0** except the items below | Buildroot itself (submodule) is GPL-2.0+; package recipes record their upstream package licenses |
| `buildroot/external/ae350-ilp32d/patches/` | Inherit the patched upstream license: musl **MIT**; gcc **GPL-3.0+**; lrzsz **GPL-2.0+**; m4 **GPL-3.0+** | Patch files modify/add to their upstream packages |
| `buildroot/external/ae350-packages/package/ae350-sync/` | **MIT** | Declared by `AE350_SYNC_LICENSE = MIT`; `sync_primed.c` carries an MIT SPDX header |
| `buildroot/overlay/lib/modules/6.14.5/` | **GPL-2.0** / **Dual BSD/GPL** | Kernel modules built from Linux 6.14.5 + `linux/config/config-6.14.5-ae350` (rtw88 modules report `Dual BSD/GPL`; `r8723bs` reports `GPL`) |
| `buildroot/overlay/lib/firmware/` | **ISC** (wireless-regdb) and **Realtek RTL Wi-Fi firmware license** (`rtl8723bs_nic.bin`) | See `LICENSES/wireless-regdb-LICENSE.txt` and `LICENSES/rtlwifi_firmware-LICENCE.txt` |
| `buildroot/overlay/usr/lib/ae350-expand/bin/partx`, `resize2fs` | util-linux **GPL-2.0+ / LGPL-2.1+ / BSD / MIT / ISC** (partx); e2fsprogs **GPL-2.0 / LGPL-2.0 / MIT-like / BSD-style** (resize2fs) | Prebuilt static helper binaries for first-boot GPT expansion; see `LICENSES/util-linux-README.licensing.txt` and `LICENSES/e2fsprogs-NOTICE.txt` |
| `sd-image/` original scripts/configs (`build_sd_image.sh`, `src/initrd-init`, `p1/*.cmd`, `boot.env`, `boot-menu.cmd`) | **Apache-2.0** | Original boot scripts/sources |
| `sd-image/p1/boot.scr`, `linux.scr` | **Apache-2.0** (compiled from the original `.cmd` scripts) | Script images contain the original script text plus a U-Boot script header |
| `sd-image/p1/initrd.gz` | **Apache-2.0** (contains the original `/init` script from `src/initrd-init`) | No third-party binaries inside this small external initrd |
| `sd-image/p1/ae350.dtb`, `fallback/ae350-fallback.dtb` | **GPL-2.0+** | Compiled from `linux/dts/ae350-sd-dmac.dts` |

If a file carries an explicit SPDX header or a more specific notice, that
notice controls over this summary.

## GPL boundary and isolation from hardware/RTL

The hardware/RTL repository (`/TangMega-138KPro-example` upstream, Apache-2.0)
and this software repository are **separate works**:

- The GPL-licensed material in this repository is confined to the upstream
  Linux/U-Boot/Buildroot-derived software components, patches, and the
  prebuilt software artifacts in the paths listed above. It is not copied
  into, linked into, or compiled into the FPGA RTL or bitstream.
- The hardware/RTL repository remains under its own Apache-2.0 license. The
  interface between the hardware and these GPL components is the documented
  boot/ABI/device interface (bitstream + SD card + DTB + U-Boot/Linux
  handoff), not incorporation of GPL source into the RTL.
- Original AE350 scripts, tools, configuration and documentation authored
  in this repository are Apache-2.0 / CC-BY-SA-4.0 and can be reused without
  triggering GPL obligations.
- **Do not copy GPL-licensed files or prebuilt GPL binaries from `linux/`,
  `uboot/`, `buildroot/` package/module/firmware artifacts, or
  `linux/prebuilt/` into the hardware/RTL repository.** Keep GPL software in
  this separate software repository. When sharing code with the hardware
  repository, share only files whose SPDX header/NOTICE identifies them as
  Apache-2.0 (or otherwise compatible with that repository's license).
- GPLv3-family code is limited to separate userspace/build components (for
  example initramfs bash/readline and GCC/m4 patches); no GPLv3 code is
  linked into the FPGA RTL/bitstream.

## Root LICENSE scope

The root [`LICENSE`](LICENSE) file contains the Apache-2.0 notice for the
original Apache-2.0 code in this repository. It does **not** re-license the
GPL/BSD/MIT/CC-BY-SA or other third-party material listed above and in
[`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md).

The documentation badge at the top of the main Markdown guide files indicates
the repository's documentation convention (CC-BY-SA-4.0 for original
documentation) and, for pages that discuss the project as a whole, the
Apache-2.0 original code convention. License texts in
[`LICENSES/`](LICENSES/README.md) remain under their own terms.

## External tools mentioned in documentation

Some guides mention optional host tools that are **not included** in this
repository, such as OpenOCD (GPL-2.0+), GDB (GPL-3.0+), the GOWIN
Programmer/IDE, and other vendor or host utilities. Those tools remain under
their own licenses; installing or using them does not change the license of
this repository or the hardware/RTL repository.
