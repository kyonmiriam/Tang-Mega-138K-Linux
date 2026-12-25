[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# U-Boot 2026.10 for AE350

Base: upstream U-Boot **v2026.10** in the `upstream/u-boot` submodule
(`u-boot/u-boot`, tag `v2026.10`, commit
`5508406582f6f7120dce0c4b3059819a41788db2`), plus the AE350/Gowin base
delta and local patch series.

## Patches (apply in filename order)

- `0000-gowin-ae350-uboot-v2026.10-base.patch` — AE350/Gowin vendor board
  and driver delta relative to upstream v2026.10 (RISC-V/Andes AE350 board
  code, LiteSDCard `litex_mmc.c`, `liteeth` / `zmodem` / `ethdiag`, ATCSPI200,
  EFI loader, control DTS base, etc.).
- `0001`–`0012` — the local commit series:
  - `0001` DTS L2=OFF and LiteX MMC non-coherent DMA;
  - `0002`–`0003` bounded `mtest` range/scheduling guard;
  - `0004`–`0005` embedded control DTB / no prior-stage FDT;
  - `0006` EFI loader low PE allocation for RISC-V;
  - `0007`–`0008` RISC-V skip board FDT expansion without board/control DTB;
  - `0009` match U-Boot LiteEth control DTB to 8RX/2TX fabric;
  - `0010` LiteSD `litex_mmc` ATCDMAC hard-DMA path + timeout recovery;
  - `0011`–`0012` bus-width cache re-arm and CMD0 cache invalidation
    (fixes the CMD51 `-110` after forced card re-init).

## Config fragments and control DTS

`config/` contains the six fragments merged on top of
`ae350_rv32_spl_xip_defconfig`:

- `sd-uboot-update.config`, `console-115200-debug-uart.config`,
  `sd-uboot-update-bootcmd.config`, `atcspi-mtd.config`,
  `vendor-spl.config`, `v2026.10-overrides.config`.

`config/ae350_32.dts` and `ae350-u-boot.dtsi` are the final patched control
DTB sources for reference; the build uses the patched tree's
`arch/riscv/dts/ae350_32.dts` and sets `CONFIG_BOOTCOMMAND="run distro_bootcmd"`.

## Build

```bash
./uboot/build.sh
```

Optional: `UBOOT_SRC`, `OPENSBI_FW` (default
`opensbi/prebuilt/fw_dynamic.bin`), `OUT`, `JOBS`, `CROSS_COMPILE`.
The script runs `tools/uboot_smode_check.py` on the built `u-boot.bin` and
`config-final` (requires `CONFIG_RISCV_SMODE=y`, M-mode unset, `CONFIG_SBI=y`).

## Prebuilt (`prebuilt/`)

| File | Bytes | SHA-256 |
| --- | ---: | --- |
| `c1-flash-a-0x00600000.bin` | 844349 | `6ca1e0e362f8a404f9ecc1aa812ac05c9af11cd4dfd7502b9f445d9237c4f9b3` |
| `u-boot.bin` / `u-boot-nodtb.bin` | 499600 | `9dc52bf06ccb5edc01214a26351e88a66d0a3f7998763b0aa5c044641093dde8` |
| `u-boot.itb` | 778813 | `405be726b7b7058ffe8b57e1f9ee0aca04b8059a4886c0420b0d8ff67a42ded1` |
| `u-boot-spl.bin` | 38216 | `cdf63544f486d93da8bb4647c8181f60c53be8a876ab9eb6e925fb8d880aaffb` |
| `ae350_32.dtb` | 11735 | `7117cb4c26977fffa747faabb6835717b9988611110ec98dfab31f9f466ab690` |
| `config-final` | 43077 | `daa859edcc38c47bf12d0a50401e85b2efadb1c3c4b15d4ae0c63b827321c3a9` |

`c1-flash-a-0x00600000.bin` is the Flash-A PS slot-1 payload (SPL padded to
64 KiB followed by the FIT ITB) for programming at `0x00600000`. These
artifacts correspond to U-Boot `2026.10-g20f6ea9fad2b` built against
OpenSBI `fw_dynamic` `c16720d9…`.

For interactive U-Boot usage — console, boot menu, environment/`boot.env`,
SD FAT updates, TFTP/`loadz`, SPI Flash B, `mtest`, manual EFI boot and
troubleshooting — see [../docs/uboot.md](../docs/uboot.md).
