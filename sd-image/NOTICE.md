<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
<!-- Author: Rosemary_HSN -->

# License notice for `sd-image/`

The SD-card assembly script (`build_sd_image.sh`), boot script sources
(`p1/boot.cmd`, `p1/boot-menu.cmd`, `p1/boot.env`), compiled script images
(`p1/boot.scr`, `p1/linux.scr`) and `src/initrd-init` are original AE350
work under **Apache-2.0** (the compiled script images contain the script
text plus a U-Boot script header).

Compiled device trees (`p1/ae350.dtb` and
`p1/fallback/ae350-fallback.dtb`) are built from `linux/dts/ae350-sd-dmac.dts`
under **GPL-2.0+** (see `linux/NOTICE.md`). `p1/initrd.gz` contains only the
original `/init` script from `src/initrd-init` (Apache-2.0). When an SD card
image is assembled locally, it also contains the Linux kernel image
(`linux/prebuilt/Image.gz`, GPL-2.0 WITH Linux-syscall-note) and the
Buildroot rootfs with its package licenses; see
[`../THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md) and
[`../SOURCE-OFFER.md`](../SOURCE-OFFER.md).

Full license texts are in [`../LICENSES/`](../LICENSES/README.md).

**GPL isolation:** do not copy GPL-derived DTB/kernel material from this
directory into the hardware/RTL repository (`TangMega-138KPro-example`) or
link it into the FPGA RTL; see [`../LICENSING.md`](../LICENSING.md).
