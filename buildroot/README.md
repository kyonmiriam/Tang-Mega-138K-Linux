[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Buildroot 2025.02.9 rootfs (riscv32 ilp32d musl)

This directory is the standalone Buildroot part of the software stack. It is
kept independent from `linux/`, `uboot/` and `opensbi/` so that the rootfs
(and its toolchain, packages, overlay and firmware) can be updated or adapted
for another Linux kernel version without moving the kernel/U-Boot recipes.

Base: Buildroot **2025.02.9** in the `upstream/buildroot` submodule
(`buildroot/buildroot`, tag `2025.02.9`, commit
`a6758069c24166b757580af1ea30d3304d9fd5d1`), together with the
`upstream/linux-on-litex-vexriscv` submodule
(`litex-hub/linux-on-litex-vexriscv`, PR #463 branch
`feat/gowin-ae350-linux`, commit
`889016988ac5bfc50219984e4a28c182b4dd286c`, whose `buildroot/` subtree is
the `LITEX_VEXRISCV` Buildroot external tree).

The current overlay includes kernel modules and firmware for Linux **6.14.5**
(`overlay/lib/modules/6.14.5/`). When updating the kernel version, refresh
that module tree together with `linux/config/config-6.14.5-ae350` and verify
the module vermagic/metadata before building the SD image.

See [../docs/rootfs-packages.md](../docs/rootfs-packages.md) for the complete
list of software packages and overlay additions in the root filesystem, and
[../docs/build-environment.md](../docs/build-environment.md) for host build
environment preparation.

## Layout

- `external/ae350-ilp32d/` — AE350 external tree: ilp32d musl defconfig,
  board overlay (`/etc/issue`, `/etc/motd`, neofetch config), `gcc-target`
  package, and patches:
  - `patches/musl/0001-riscv32-prime-ae350-lrsc.patch` — sanctioned
    primed-LR/SC musl `a_cas` patch (no software-CAS variant shipped);
  - `patches/gcc/0001-libatomic-software-lock-path.patch`,
    `0002-libatomic-flag-software.patch` — no-A libatomic fallbacks;
  - `patches/lrzsz/0001-zreadline-use-sigaction-without-SA_RESTART.patch` —
    musl zmodem alarm timeout fix;
  - `patches/m4/0001-gnulib-skip-N3322-glibc-c23-collision.patch` — host
    build compatibility patch.
- `external/ae350-packages/` — extra packages: `fastfetch`, `ae350-sync`
  (primed sync shim), `p7zip-full`, `fio-ae350`.
- `fragments/r106a.fragment`, `r110.fragment` — config fragments (bash
  default shell, 2 GiB ext4, tool set, packages). `@PACKAGE_ROOT@` is
  substituted by `buildroot/build.sh`.
- `post_build_r106.sh` — bash shell/aliases/firmware symlinks.
- `overlay/` — final rootfs overlay:
  - `/usr/sbin/ae350-fan-apply`, `/etc/ae350-fan.conf`,
    `/etc/init.d/S20ae350-fan` (ADT7475 fan policy, auto polarity);
  - `/usr/sbin/ae350-expand-rootfs-gpt`,
    `/etc/init.d/S21ae350-expand-rootfs-gpt`,
    `/usr/lib/ae350-expand/bin/{partx,resize2fs}` (GPT p2 auto-expand);
  - `/etc/init.d/{S00utmp,S01loopback,S10wifi-rfkill-off}`,
    `/etc/modprobe.d/ae350-wifi-default-off.conf`,
    `/etc/wpa_supplicant.conf` (Wi-Fi drivers default-off; not officially
    integrated — see `docs/status.md`);
  - `/root/.config/fastfetch/config.jsonc`;
  - `/lib/modules/6.14.5/` — rtw88/rtl8723bs modules + module metadata;
  - `/lib/firmware/{regulatory.db,regulatory.db.p7s,rtl8723bs_nic.bin}`.

No default root password or SSH authorized key is shipped. The defconfig
uses an empty `BR2_TARGET_GENERIC_ROOT_PASSWD` (passwordless serial console
root login); set a password in a local fragment and add your own SSH key in
a local overlay for authenticated/network use.

## Build

```bash
export BR2_DL_DIR=/path/to/download-cache   # optional
./buildroot/build.sh
```

The script runs Buildroot with the three external trees, applies the
fragments, and builds `out/rootfs/images/rootfs.ext2` (2 GiB ext4, 1 KiB
blocks). Host GCC 15 (`HOSTCC=gcc-15 HOSTCXX=g++-15`) is recommended on
newer distros.

To apply this overlay to an existing ext4 rootfs image:

```bash
./buildroot/apply_overlay.sh rootfs.ext2 sanitized-rootfs.ext2
```

This convenience path requires `guestfish`; `buildroot/build.sh` already
includes the overlay through `BR2_ROOTFS_OVERLAY`.
