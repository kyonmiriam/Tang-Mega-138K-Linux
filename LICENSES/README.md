<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
<!-- Author: Rosemary_HSN -->

# License texts

This directory contains the full license texts referenced by
[`../LICENSING.md`](../LICENSING.md) and
[`../THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md). The license texts
are the standard texts from the corresponding upstream projects/packages
(only trailing whitespace/indentation was normalized); the texts themselves
remain under their respective copyright and license terms.

| File | License / SPDX | Used by |
| --- | --- | --- |
| `Apache-2.0.txt` | Apache-2.0 | Original scripts, build recipes, configuration and tools in this repository (root `LICENSE`) |
| `CC-BY-SA-4.0.txt` | CC-BY-SA-4.0 | Original documentation (`README.md`, `docs/`, component READMEs and notices) |
| `GPL-2.0.txt` | GPL-2.0 | Linux kernel (GPL-2.0 WITH Linux-syscall-note), U-Boot (GPL-2.0+), Buildroot (GPL-2.0+), BusyBox, util-linux, e2fsprogs and compatible components |
| `GPL-3.0.txt` | GPL-3.0 | bash, readline/libhistory (GPL-3.0+), GCC and m4 patches (GPL-3.0+) |
| `LGPL-2.0.txt` | LGPL-2.0 | e2fsprogs `lib/ext2fs` / `lib/e2p` portions (statically linked into `resize2fs`) |
| `LGPL-2.1.txt` | LGPL-2.1 | util-linux libraries/components; GCC toolchain metadata |
| `BSD-2-Clause.txt` | BSD-2-Clause | OpenSBI firmware/patches, linux-on-litex-vexriscv, dual-licensed Linux kernel modules, util-linux components |
| `BSD-3-Clause.txt` | BSD-3-Clause | util-linux components |
| `BSD-4-Clause-UC.txt` | BSD-4-Clause-UC | util-linux components |
| `MIT.txt` | MIT | musl, `ae350-sync`, fastfetch and MIT-licensed components |
| `ISC.txt` | ISC | Generic ISC license text (wireless-regdb has its own copyright notice below) |
| `Linux-syscall-note.txt` | Linux-syscall-note | Linux kernel syscall exception |
| `musl-COPYRIGHT.txt` | MIT | musl 1.2.5 libc (`linux/initramfs/files/lib/libc.so`) |
| `ncurses-COPYING.txt` | MIT-style with advertising clause | ncurses 6.4 (`linux/initramfs/files/usr/lib/libncurses.so.6`) |
| `busybox-LICENSE.txt` | GPL-2.0 only (plus bzip2 applet notice) | BusyBox 1.37.0 (`linux/initramfs/files/bin/busybox`) |
| `busybox-bz-LICENSE.txt` | bzip2-1.0.4 | BusyBox bzip2 applet |
| `e2fsprogs-NOTICE.txt` | GPL-2.0, LGPL-2.0, MIT-like, BSD-style | e2fsprogs 1.47.2 (`resize2fs` in `buildroot/overlay/usr/lib/ae350-expand/bin/`) |
| `util-linux-README.licensing.txt` | Mixed (GPL, LGPL, BSD, MIT, ISC) | util-linux 2.40.2 (`partx` in `buildroot/overlay/usr/lib/ae350-expand/bin/`) |
| `wireless-regdb-LICENSE.txt` | ISC (wireless-regdb copyright notice + text) | `buildroot/overlay/lib/firmware/regulatory.db` and `.p7s` |
| `rtlwifi_firmware-LICENCE.txt` | Realtek RTL Wi-Fi firmware license | `buildroot/overlay/lib/firmware/rtl8723bs_nic.bin` |

The exact upstream versions, source locations, build recipes and
corresponding-source information are listed in
[`../THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md) and
[`../SOURCE-OFFER.md`](../SOURCE-OFFER.md).
