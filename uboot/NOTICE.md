<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
<!-- Author: Rosemary_HSN -->

# License notice for `uboot/`

The U-Boot material in this directory is derived from upstream U-Boot
**v2026.10** (`u-boot/u-boot`, commit
`5508406582f6f7120dce0c4b3059819a41788db2`) plus the AE350/Gowin base delta
and local patch series in `patches/`, and is distributed under **GPL-2.0+**
(U-Boot's license) unless a file header says otherwise. The DTS files in
`config/` carry the dual `SPDX-License-Identifier: (GPL-2.0 OR MIT)` header.

`prebuilt/` contains U-Boot binaries/DTB/config built from that source; the
`u-boot.itb` FIT also embeds OpenSBI `fw_dynamic.bin` (BSD-2-Clause). See
[`../THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md) and
[`../SOURCE-OFFER.md`](../SOURCE-OFFER.md). Full texts are in
[`../LICENSES/`](../LICENSES/README.md).

`build.sh` and original AE350 helper files authored for this repository are
Apache-2.0 unless a file states otherwise.

**GPL isolation:** do not copy files, patches or prebuilt binaries from this
directory into the hardware/RTL repository (`TangMega-138KPro-example`) or
link them into the FPGA RTL; see [`../LICENSING.md`](../LICENSING.md).
