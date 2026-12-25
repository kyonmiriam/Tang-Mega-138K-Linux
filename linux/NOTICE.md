<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
<!-- Author: Rosemary_HSN -->

# License notice for `linux/`

The Linux kernel material in this directory is derived from upstream Linux
**6.14.5** (`gregkh/linux`, `v6.14.5`, commit
`aeaee199900ee618e676698d21e4ac788f54572f`) plus the AE350 patch/config/DTS
changes in this directory, and is distributed under the Linux kernel's
**GPL-2.0 WITH Linux-syscall-note** terms (individual DTS convenience copies
carry `SPDX-License-Identifier: GPL-2.0+`; see the file headers).

Prebuilt binaries in this directory retain their own licenses:

- `prebuilt/Image.gz` — Linux kernel image (GPL-2.0 WITH Linux-syscall-note),
  including embedded initramfs userland binaries (GPL-3.0+ bash/readline,
  GPL-2.0 BusyBox, MIT musl, ncurses license).
- `initramfs/files/` — prebuilt userland binaries from Buildroot 2025.02.9;
  see [`../THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md) and
  [`../LICENSES/README.md`](../LICENSES/README.md).

`build.sh` and original AE350 helper/config files authored for this repository
are Apache-2.0 unless a file states otherwise. Full texts are in
[`../LICENSES/`](../LICENSES/README.md); corresponding-source details are in
[`../SOURCE-OFFER.md`](../SOURCE-OFFER.md).

**GPL isolation:** do not copy files, patches or prebuilt binaries from this
directory into the hardware/RTL repository (`TangMega-138KPro-example`) or
link them into the FPGA RTL; see [`../LICENSING.md`](../LICENSING.md).
