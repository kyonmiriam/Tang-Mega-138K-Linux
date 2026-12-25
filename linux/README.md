[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Linux 6.14.5 for AE350

Base: upstream Linux **6.14.5** in the `upstream/linux` submodule
(`gregkh/linux`, tag `v6.14.5`).

## Contents

- `patches/0001-gowin-ae350-linux-6.14.5.patch` — complete AE350/Gowin patch
  series against v6.14.5:
  - RISC-V/AE350 platform support (`CONFIG_RISCV_GOWIN_AE350`), A25
    cache/errata and primed LR/SC (no-A) support, L1-only cache (L2=OFF),
    EFI stub RV32 fixes, XIP/MTD support;
  - drivers: ATCDMAC300 DMA, LiteSD `litex_mmc` (hard-DMAC data FIFO,
    selectors 11/12, hard-DMA-only mode, CMD0 bus-width cache fix),
    LiteEth, I2C ATCIIC100, I2C mux device-link ordering, ADT7475 hwmon,
    atcspi200/ae350 SPI, ATCSPI200 SPI controller, GPIO/ATCGPIOL100,
    PWM/ATCPIT100, RTC/ATCRTC100, watchdog/ATCWDT200, WS2812B LED driver,
    Gowin sysctl;
  - DTS: `arch/riscv/boot/dts/gowin/ae350.dts`, `ae350-sd-dmac.dts`
    (50 MHz hard-DMAC), `ae350-sd-dmac-25mhz.dts`, `ae350-rxv.dts`.
- `config/config-6.14.5-ae350` — validated release config (RV32 MMU,
  `CONFIG_DEVMEM=y`, no `STRICT_DEVMEM` for bring-up, EFI stub, perf,
  LiteEth, `CONFIG_L2=OFF` errata selection, `CONFIG_INITRAMFS_SOURCE`
  cleared; `build.sh` sets the bundled initramfs spec).
- `config/gowin_ae350_defconfig`, `gowin_ae350_mmu_defconfig` — upstream-style
  defconfig variants used by the driver work.
- `dts/` — convenience copy of the DTS sources (the patch is canonical for
  building).
- `initramfs/` — source files and `initramfs.spec.in` for the small embedded
  initramfs (BusyBox, libc, bash/libs, fallback diagnostic `/init`). The SD
  boot passes an external `initrd.gz` whose `/init` mounts p2 ext4 and
  `switch_root`s; the embedded busybox/libc provides the tools it uses.
- `prebuilt/Image.gz` — clean build from this source/config/initramfs
  (UTS `6.14.5 (build@ae350) #143`, raw size 21,191,680 bytes =
  `0x1435C00`, raw `Image` sha256
  `08ab748b9e29581efe170ef98c683852aa5337e3c95eacc82ea402a5ce310308`,
  `Image.gz` sha256
  `d58ff580b6e11a3343077d26fc4c4b0796d75d41d7c04c9d635177c83fe8ef3a`).
  The gzip is uncompressed to `Image` for SD p1; the size matches the
  `boot.cmd` `kern_bytes` gate. Because build timestamps are not pinned, a
  local rebuild is not expected to be byte-identical.
- `build.sh` — copy/apply/build Image, Image.gz, DTBs and run the DTB gates.

## Build

```bash
git submodule update --init --recursive --depth 1
./linux/build.sh
```

Optional overrides: `LINUX_SRC`, `OUT`, `JOBS`, `CROSS_COMPILE`,
`KBUILD_BUILD_VERSION` (default 143). `KBUILD_BUILD_USER=build` and
`KBUILD_BUILD_HOST=ae350` are set by the script.

For the A25 cache/atomic/DMA workarounds in this kernel and the rest of the
stack, see [../docs/a25-cache.md](../docs/a25-cache.md). For DTB variants
and the SD/Flash backup DTB chain, see
[../docs/boot-chain.md](../docs/boot-chain.md).
