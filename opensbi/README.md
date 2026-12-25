[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# OpenSBI v1.9 for AE350

Base: upstream OpenSBI **v1.9** in the `upstream/opensbi` submodule
(`riscv-software-src/opensbi`, tag `v1.9`, commit
`cbf9f6734dd85a982c63e3cb5db7ffe09da839ca`).

## Patches

- `0001-gowin-ae350-platform.patch` — Gowin AE350 platform support:
  `CONFIG_PLATFORM_GOWIN_AE350`, generic-platform FDT drivers, XIP-split
  firmware linker scripts/handoff, primed-LR/SC atomics, and the SMU SRST
  reset device (`platform/generic/gowin/ae350_srst.c`, cold/warm reboot via
  `SMUCR=0x3C` and `HART0_RESET_VECTOR=0x80000000`).
- `0002-gowin-sbi-platform-devices.patch` — SMU power-off device
  (`SMUCR=0x5A` for SBI shutdown), AE350 platform glue, and Andes PMU
  extension enablement; adds `gowin_ae350_sbi_defconfig`.

`config/` contains reference copies of the defconfigs added by the patches:
`gowin_ae350_defconfig` (base SRST/XIP) and `gowin_ae350_sbi_defconfig`
(adds `CONFIG_ANDES_PMU=y` for the `fw_dynamic` build). `build.sh` uses the
patched source tree's copies; edits in `opensbi/config/` are reference-only.
`dts/ae350-pmu.dtsi` is an optional PMU DT fragment reference (not required
by the default DTB).

## Build

```bash
./opensbi/build.sh dynamic   # fw_dynamic.bin, FW_TEXT_START=0x0 (U-Boot FIT)
./opensbi/build.sh jump      # fw_jump.bin, FW_TEXT_START=0x00400000 (legacy)
```

Optional: `OPENSBI_SRC`, `OUT`, `JOBS`, `CROSS_COMPILE`.

- `dynamic` (both patches): used by the U-Boot 2026.10 FIT (the SD boot
  chain uses this OpenSBI).
- `jump` (patch 0001 only): legacy fallback `fw_jump.bin` with
  `FW_JUMP_ADDR=0x00800000`, `FW_JUMP_FDT_ADDR=0x02600000`.

## Prebuilt (`prebuilt/`)

| File | Bytes | SHA-256 | Used by |
| --- | ---: | --- | --- |
| `fw_dynamic.bin` | 265544 | `c16720d9d90818c9f1e3eeef8cb1defe315facb63eeaebfe33f574189d01f06a` | U-Boot FIT (`OPENSBI=`) |
| `fw_jump.bin` | 265400 | `204fddf880666be140277fb9e0717b1ace01ccd55b0f2078bb39ea80021ce7ab` | legacy fallback loader |

`fw_dynamic.bin` includes the AE350 SRST + power-off + Andes PMU patch set;
`fw_jump.bin` includes SRST only. OpenSBI is BSD-2-Clause licensed (see
`COPYING.BSD`).

The AE350 patch initializes the A25 L1 caches early (and disables branch
prediction stalls), preloads cache lines before atomic operations, and uses
a single-hart ordered load/store compare-exchange in the AE350 atomic path.
See [../docs/a25-cache.md](../docs/a25-cache.md) for the full cache/atomic
workaround description and limitations.
