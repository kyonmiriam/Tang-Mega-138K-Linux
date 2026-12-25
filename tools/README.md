[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Tools

Small verification and build helpers used by the AE350 software build and
validation flow:

- `dtb_sd_dmac_require.py` — fail-closed gate for the hard-DMAC DTB contract
  (`--mode hard` for `ae350-sd-dmac.dtb`; selectors 11/12, data fifo
  `0xe8007000/0x8`, `litex,hard-dma-only`); also has `--self-test`.
- `dtb_ws2812_require.py` — WS2812 path gate (atcspi200 CS0 okay, retired PL
  path disabled).
- `dtb_rxv_require.py` — RXV node disabled gate for non-RXV boot DTBs.
- `dtb_eth_require.py` — LiteEth node `status = "okay"` gate.
- `dtb_l2off_require.py` — L2=OFF gate (no `l2-cache` / `next-level-cache`).
- `mkbootscr.py`, `test_mkbootscr.py` — pure-Python `mkimage -T script`
  fallback for `boot.scr`/`linux.scr` (deterministic timestamp 0).
- `uboot_smode_check.py` — S-mode gate for U-Boot config/binary/manifest.

The DTB helpers use `DTC` from the environment if set, otherwise `dtc` from
`PATH`.

Example:

```bash
DTC=/path/to/linux/scripts/dtc/dtc \
  python3 tools/dtb_sd_dmac_require.py \
  --dtb out/linux/artifacts/ae350-sd-dmac.dtb --mode hard
```
