<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
<!-- Author: Rosemary_HSN -->

# License notice for `buildroot/`

This directory is the AE350 Buildroot external/overlay part of the software
stack. Buildroot itself (the `upstream/buildroot` submodule) is licensed
under **GPL-2.0+**; packages built by Buildroot retain their own upstream
licenses.

Original AE350 files authored for this directory (build/helper scripts,
external tree metadata/recipes, fragments, overlay scripts/configs) are
**Apache-2.0** unless noted below. Notices for upstream-derived or prebuilt
material:

- `external/ae350-ilp32d/patches/musl/` — **MIT** (musl; patch author
  Florent Kermarrec).
- `external/ae350-ilp32d/patches/gcc/` — **GPL-3.0+** (GCC).
- `external/ae350-ilp32d/patches/lrzsz/` — **GPL-2.0+** (lrzsz).
- `external/ae350-ilp32d/patches/m4/` — **GPL-3.0+** (m4).
- `external/ae350-packages/package/ae350-sync/` — **MIT** (`sync_primed.c`
  carries an MIT SPDX header; `AE350_SYNC_LICENSE = MIT`).
- `external/ae350-packages/package/` metadata records upstream package
  licenses: fastfetch **MIT**, p7zip-full **LGPL-2.1+ with unRAR
  restriction**, fio-ae350 **GPL-2.0**, gcc-target **GPL-2.0 / GPL-3.0 /
  LGPL-2.1 / LGPL-3.0**.
- `overlay/lib/modules/6.14.5/` — Linux 6.14.5 kernel modules **GPL-2.0**
  (`r8723bs.ko`) and **Dual BSD/GPL** (rtw88 modules), built from the pinned
  Linux source + `linux/config/config-6.14.5-ae350`.
- `overlay/lib/firmware/regulatory.db` / `.p7s` — wireless-regdb
  **ISC**; `rtl8723bs_nic.bin` — **Realtek RTL Wi-Fi firmware license**.
- `overlay/usr/lib/ae350-expand/bin/partx` — util-linux **2.40.2** binary
  (GPL-2.0+ / LGPL-2.1+ / BSD / MIT / ISC components).
- `overlay/usr/lib/ae350-expand/bin/resize2fs` — e2fsprogs **1.47.2**
  binary (GPL-2.0 with LGPL-2.0 / MIT-like / BSD-style components).

Full license texts are in [`../LICENSES/`](../LICENSES/README.md); detailed
notices are in [`../THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md) and
corresponding-source details in [`../SOURCE-OFFER.md`](../SOURCE-OFFER.md).

**GPL isolation:** the generated rootfs/SD image contains GPL software, but
do not copy `buildroot/` GPL-derived patches, modules, firmware or prebuilt
helpers into the hardware/RTL repository (`TangMega-138KPro-example`) or
link them into the FPGA RTL; see [`../LICENSING.md`](../LICENSING.md).
