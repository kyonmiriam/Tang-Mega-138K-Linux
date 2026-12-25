[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Building the software stack

All build recipes are self-contained in this repository. Upstream projects
are included as Git submodules under `upstream/` (no RTL or vendor FPGA tool
is needed to build software):

| Submodule | Upstream | Tag / commit |
| --- | --- | --- |
| `upstream/linux` | `gregkh/linux` | `v6.14.5` (`aeaee199900ee618e676698d21e4ac788f54572f`) |
| `upstream/u-boot` | `u-boot/u-boot` | `v2026.10` (`5508406582f6f7120dce0c4b3059819a41788db2`) |
| `upstream/opensbi` | `riscv-software-src/opensbi` | `v1.9` (`cbf9f6734dd85a982c63e3cb5db7ffe09da839ca`) |
| `upstream/buildroot` | `buildroot/buildroot` | `2025.02.9` (`a6758069c24166b757580af1ea30d3304d9fd5d1`) |
| `upstream/linux-on-litex-vexriscv` | `litex-hub/linux-on-litex-vexriscv` | `feat/gowin-ae350-linux` (`889016988ac5bfc50219984e4a28c182b4dd286c`) |

After cloning this repository initialize them with:

```bash
git submodule update --init --recursive --depth 1
```

The build scripts default to these paths (`LINUX_SRC`, `UBOOT_SRC`,
`OPENSBI_SRC`, `BUILDROOT_DIR`); each can be overridden to another matching
source tree if needed.

## Quick build sequence

With the host environment from [build-environment.md](build-environment.md)
ready and the submodules initialized, a complete build is:

```bash
# Optional: rebuild OpenSBI dynamic first; the default U-Boot build uses
# opensbi/prebuilt/fw_dynamic.bin unless OPENSBI_FW is overridden.
./opensbi/build.sh dynamic

./uboot/build.sh               # -> out/uboot/artifacts/
./linux/build.sh               # -> out/linux/artifacts/Image + DTBs
./buildroot/build.sh           # long step; Linux host recommended
./sd-image/build_sd_image.sh   # -> out/sd-image/ae350-linux-sd.img
```

To skip the kernel rebuild and use the included clean
`linux/prebuilt/Image.gz` instead, place the uncompressed `Image` at the
default path expected by the SD image script:

```bash
mkdir -p out/linux/artifacts
gzip -dc linux/prebuilt/Image.gz > out/linux/artifacts/Image
./sd-image/build_sd_image.sh
```

The Buildroot rootfs (`out/rootfs/images/rootfs.ext2`) is the long step and
needs network access or a populated `BR2_DL_DIR`; the generated rootfs and
SD card images are large and are not committed to Git.

## Host build environment

See **[build-environment.md](build-environment.md)** for the complete host
preparation guide, including validated Linux setup, macOS (Homebrew)
cross-build notes, Windows (MinGW/MSYS2) notes, online references and a
verification checklist.

The software recipes are meant to run on a **Linux x86_64 host** with a
normal command-line development environment. No FPGA/GOWIN IDE is required
to build the software; the bitstream is built separately from the hardware
companion repository.

Typical host requirements:

- **Common tools:** Bash, GNU make, Python 3, git, patch, `diff`, `tar`,
  `gzip`, `sha256sum`, standard C/C++ build tools.
- **Kernel/U-Boot/OpenSBI:** a `riscv32` ilp32d cross compiler; the validated
  builds used Bootlin `riscv32-ilp32d--glibc--stable-2026.08-1` (GCC 15.3.0).
  A standard `riscv32-linux-` GCC with RV32 ilp32d support is expected to
  work. The kernel build also uses the usual host tools from its own tree
  (flex, bison, bc, OpenSSL headers, etc.) and builds `dtc` in the kernel
  tree.
- **Buildroot rootfs:** Buildroot's normal host prerequisites (for example
  `perl`, `python3`, `unzip`, `rsync`, `wget`/`curl`, `bzip2`, `cpio`,
  `make`, `gcc`/`g++` and related development tools). On newer distributions
  use **GCC 15** for the host (`HOSTCC=gcc-15 HOSTCXX=g++-15`): the target
  GCC 13.4 build can fail in libcody with host GCC 16's C++20 defaults.
  Network access is needed to fetch Buildroot packages unless you provide a
  populated `BR2_DL_DIR` cache.
- **SD image assembly:** `mkfs.fat`, `mcopy`, `mmd`, `fsck.fat` (dosfstools +
  mtools), `sgdisk` (gdisk), `sfdisk` (util-linux), `e2fsck` (e2fsprogs),
  `truncate`, `dd`, `sha256sum`.
- **Optional:** `guestfish` (libguestfs) only if you use
  `buildroot/apply_overlay.sh` on an existing rootfs image; `dtc` in `PATH`
  only if you run DTB gates outside `linux/build.sh` without setting `DTC`
  to the kernel tree's `scripts/dtc/dtc`.

The build scripts normalize relative input/output paths, so they can be
invoked from any working directory. Build outputs go under `out/` by
default and are excluded from Git.

## Toolchains

- Cross compiler for kernel, U-Boot, OpenSBI: **Bootlin
  `riscv32-ilp32d--glibc--stable-2026.08-1`** (GCC 15.3.0) was used for the
  validated binaries. A standard `riscv32-linux-` GCC with RV32
  ilp32d support is expected to work for the kernel/U-Boot/OpenSBI patches.
- Rootfs (Buildroot) builds its own `riscv32-ilp32d` musl toolchain (GCC
  13.4.0, no A extension, primed-LR/SC musl patch). Host build needs
  `gcc-15`/`g++-15` on some distributions because GCC 13.4's libcody fails
  with host GCC 16 C++20 defaults.

Set `PATH` or `CROSS_COMPILE` so `<prefix>gcc` resolves, e.g.:

```bash
export PATH="$HOME/tools/riscv32-ilp32d--glibc--stable-2026.08-1/bin:$PATH"
```

## 1. OpenSBI v1.9

```bash
./opensbi/build.sh dynamic   # -> out/opensbi-dynamic/fw_dynamic.bin (U-Boot FIT)
./opensbi/build.sh jump      # -> out/opensbi-jump/fw_jump.bin (legacy fallback)
```

`dynamic` applies both patches (AE350 platform + SMU poweroff/PMU) and builds
`fw_dynamic.bin` at `FW_TEXT_START=0x0` for embedding in U-Boot's FIT.
`jump` applies only patch 0001 and builds `fw_jump.bin`
(`FW_TEXT_START=0x00400000`, `FW_JUMP_ADDR=0x00800000`,
`FW_JUMP_FDT_ADDR=0x02600000`) for the legacy chain.

## 2. U-Boot 2026.10

```bash
./uboot/build.sh
```

The script applies the base vendor/AE350 delta patch and the local commit
series to the `upstream/u-boot` submodule copy, merges the six config
fragments, sets `CONFIG_BOOTCOMMAND="run distro_bootcmd"`, builds SPL + FIT
(`u-boot.itb`), creates the Flash-A slot-1 payload
`c1-flash-a-0x00600000.bin` (SPL padded to 64 KiB followed by the ITB), and
runs the S-mode gate. Default OpenSBI input is
`opensbi/prebuilt/fw_dynamic.bin`; override with
`OPENSBI_FW=out/opensbi-dynamic/fw_dynamic.bin` after rebuilding OpenSBI.

## 3. Linux 6.14.5

```bash
./linux/build.sh
```

The script copies the source to `out/linux/src` (without `.git`), applies
`linux/patches/0001-gowin-ae350-linux-6.14.5.patch`, installs
`linux/config/config-6.14.5-ae350`, generates the embedded initramfs spec
from `linux/initramfs/initramfs.spec.in`, builds `Image`/`Image.gz`, compiles
`ae350.dtb`, `ae350-sd-dmac.dtb` and `ae350-sd-dmac-25mhz.dtb`, and runs the
DTB gates in `tools/`.

The boot scripts in `sd-image/p1` pin the kernel size (`kern_bytes
0x1435C00`). The packaged config/patch/initramfs produce an `Image` of
**21,191,680 bytes (`0x1435C00`)**, matching that gate. If you change the
config or initramfs size, update `sd-image/p1/boot.cmd` and rebuild
`linux.scr` with `tools/mkbootscr.py`.

## 4. Buildroot rootfs (Buildroot 2025.02.9)

The Buildroot part lives in its own top-level **`buildroot/`** directory,
separate from `linux/`, `uboot/` and `opensbi/`. This keeps the toolchain,
package selections, external trees, firmware and rootfs overlay independent
so the rootfs can be adapted when the Linux kernel version changes. Note
that the current overlay ships kernel modules under
`buildroot/overlay/lib/modules/6.14.5/`; refresh that module tree together
with the kernel when changing kernel versions.

The software packages and overlay additions included in the generated
root filesystem are listed in **[rootfs-packages.md](rootfs-packages.md)**.

```bash
export BR2_DL_DIR=/path/to/download-cache   # optional
./buildroot/build.sh
```

This builds the riscv32 ilp32d musl toolchain/rootfs using the external trees
in `buildroot/external/` and the overlay in `buildroot/overlay/`.
The validated rootfs is 2 GiB ext4 (1 KiB blocks) with bash as the default
shell. The source tree ships no default root password and no SSH key; set
`BR2_TARGET_GENERIC_ROOT_PASSWD` in a local fragment/overlay if you need one.

To apply `buildroot/overlay` to an existing ext4 rootfs image (for example a
previously built 2 GiB base), use:

```bash
./buildroot/apply_overlay.sh rootfs.ext2 sanitized-rootfs.ext2
```

## 5. SD card image (GPT)

```bash
./sd-image/build_sd_image.sh
# optional overrides:
KERNEL_IMAGE=out/linux/artifacts/Image \
ROOTFS_IMAGE=out/rootfs/images/rootfs.ext2 \
OUT=out/sd-image/ae350-linux-sd.img \
./sd-image/build_sd_image.sh
```

The script creates the 256 MiB FAT32 p1 with the packaged `sd-image/p1`
payload and `image` (raw kernel `Image`), creates the GPT, writes p2, and
runs `sgdisk -v`, `sfdisk -V` and `fsck.fat`. To use the included clean
kernel build instead of rebuilding:

```bash
gzip -dc linux/prebuilt/Image.gz > /tmp/ae350-Image
KERNEL_IMAGE=/tmp/ae350-Image ROOTFS_IMAGE=out/rootfs/images/rootfs.ext2 \
OUT=out/sd-image/ae350-linux-sd.img ./sd-image/build_sd_image.sh
```

The raw rootfs image should be unmodified by host mounts before writing;
never mount the release p2 image read-write during assembly.

## Boot-file regeneration

`sd-image/p1/boot.scr` and `linux.scr` are deterministic legacy U-Boot
script images built from `boot-menu.cmd` and `boot.cmd`:

```bash
python3 tools/mkbootscr.py \
  --in sd-image/p1/boot-menu.cmd --out sd-image/p1/boot.scr \
  --name 'AE350 SD boot menu'
python3 tools/mkbootscr.py \
  --in sd-image/p1/boot.cmd --out sd-image/p1/linux.scr \
  --name 'AE350 SD boot script'
```

The `boot.scr` menu checks that `linux.scr` has size `0x17AC` (6060 bytes);
keep that in mind if editing the script.

## DTB gates

The default 50 MHz hard-DMA DTB (`ae350-sd-dmac.dts`) and all boot DTBs must
pass:

```bash
python3 tools/dtb_sd_dmac_require.py --dtb out/linux/artifacts/ae350-sd-dmac.dtb --mode hard
python3 tools/dtb_ws2812_require.py --dtb out/linux/artifacts/ae350-sd-dmac.dtb
python3 tools/dtb_rxv_require.py --dtb out/linux/artifacts/ae350-sd-dmac.dtb
python3 tools/dtb_eth_require.py --dtb out/linux/artifacts/ae350-sd-dmac.dtb
python3 tools/dtb_l2off_require.py --dtb out/linux/artifacts/ae350-sd-dmac.dtb
```

`DTC=/path/to/dtc` selects the `dtc` binary used by the DTB helpers
(default `dtc` from `PATH`).

## Outputs

| Build step | Default output |
| --- | --- |
| OpenSBI dynamic/jump | `out/opensbi-dynamic/fw_dynamic.bin`, `out/opensbi-jump/fw_jump.bin` |
| U-Boot | `out/uboot/artifacts/{u-boot.bin,u-boot.itb,u-boot-spl.bin,c1-flash-a-0x00600000.bin,ae350_32.dtb,config-final}` |
| Linux | `out/linux/artifacts/{Image,Image.gz,ae350.dtb,ae350-sd-dmac.dtb,ae350-sd-dmac-25mhz.dtb}` |
| Buildroot rootfs | `out/rootfs/images/rootfs.ext2` (2 GiB ext4) |
| SD image | `out/sd-image/ae350-linux-sd.img` |

The `sd-image/build_sd_image.sh` script defaults to the Linux `Image` and
rootfs outputs above; it verifies the kernel size against `boot.cmd`'s
`kern_bytes`, checks the rootfs with `e2fsck -fn`, and runs `fsck.fat`,
`sgdisk -v` and `sfdisk -V`.
