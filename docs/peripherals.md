[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Peripherals, GPIO map, interrupts, and operation guide

This page is a software-oriented map of the AE350 Linux demo: what each
peripheral is connected to on the board, how the 32 AE350 GPIO lines are
allocated, how interrupts are wired, and how to operate each peripheral from
Linux or U-Boot.

The hardware-side reference is the companion repository's
[AE350 hardware overview](https://github.com/sipeed/TangMega-138KPro-example/blob/main/ae350/docs/hardware.md).
The Linux default configuration is defined by
[`linux/dts/ae350.dts`](../linux/dts/ae350.dts) (and
[`ae350-sd-dmac.dts`](../linux/dts/ae350-sd-dmac.dts) for the hard-DMA SD
variant). If a board-level document and the DTS disagree, the DTS describes
what the default Linux image does; the hardware overview describes the board
pin truth.

## Peripheral connection map

| Peripheral / block | Address / DT IRQ | Connected to on the board | Linux interface / notes |
| --- | --- | --- | --- |
| A25 CPU + L1 caches + Sv32 MMU | 800 MHz `CORE_CLK`; reset fetch XIP `0x80000000` | 1 GiB DDR3 through the custom AHB-to-DDR3 bridge | `/proc/cpuinfo`, `/proc/meminfo`; single-hart only |
| UART2 (console; DT `uart0` / `serial0`) | `0xF0300000`; PLIC source 9 | 2x20 header `R23` (`UART2_TXD`), `T25` (`UART2_RXD`), 3.3 V; 115200 8N1, no flow control | `/dev/ttyS0`; Linux console (`console=ttyS0,115200`) |
| UART1 | `0xF0200000`; PLIC source 8 | 2x20 header `U22` (`UART1_TXD`), `V22` (`UART1_RXD`), 3.3 V. `V22` is shared with an oscillator/clock pin on some vendor examples; check the board net before use | DT `serial1`, non-console demo UART (`/dev/ttyS1`) |
| PL diagnostic UART | PL TX-only `PL_UART_TXD` on `P15` | Onboard USB-C `JTAG\|UART` port UART channel; separate from CPU UART2 | Not a Linux tty; PL diagnostic/trace output only |
| SD card (LiteSDCard + ATCDMAC300) | `0xF8000000` CSRs; `0xE8007000` TX FIFO, `0xE8007004` RX FIFO; PLIC source 18; DMA channels 11/12 | Native 4-bit microSD slot; card detect `SD_CD_N` on GPIO31 (`J15`, active low, board pull-up) | `/dev/mmcblk0` (`mmcblk0p1` boot FAT, `mmcblk0p2` ext4 root); see [sdcard.md](sdcard.md) |
| Ethernet (LiteEth) | `0xE8000000` MAC, `+0x800` MDIO, `+0x1000` buffer; DTS PLIC source 4 | Onboard RTL8211F PHY over RGMII (MDIO/MDC, PHY reset, 125 MHz clock); RJ45 | `eth0`; PIO-only, **no DMA**, low throughput; see [status.md](status.md) |
| I2C / fan / temperature | `0xF0A00000`; PLIC source 6 | Board I2C pins `K25` (`I2C_SCL`) / `K26` (`I2C_SDA`); PL I2C target block behind them: PCA9548-compatible muxes `0x70`/`0x71`, virtual ADT7475 at `0x2e` on `0x71` port 0; external board mux select via `I2C_SEL[2:0]` (GPIO10-12) | `/dev/i2c-*`, `i2cdetect`; hwmon `adt7475`; `/etc/ae350-fan.conf` + `/usr/sbin/ae350-fan-apply` |
| Fan PWM / tach | PL ADT7475 block | Fan PWM on `T17` (the `CH2_PWM` net, driven by the PL fan block, **not** atcpit100 channel 2); tach input on `T18` (shared with the GPIO28/PMOD2 pin 7 pad) | Controlled through ADT7475 hwmon/`ae350-fan-apply`; automatic polarity handling |
| LCD backlight (atcpit100 PWM CH1) | `0xF0400000`; PLIC source 3 | `CH1_PWM` on `F25` (board `LCD_BL`) | `/sys/class/backlight/` (`pwm-backlight`); LCD_BL active level not hardware-verified |
| GPIO (`atcgpio100`, 32 lines) | `0xF0700000`; PLIC source 7 | LEDs, keys, `I2C_SEL[2:0]`, PMOD1, PMOD2, `I2S_PA_EN`, `EEPROM_WP`, `SD_CD_N`; see [GPIO map](#gpio-map) | `/dev/gpiochip0` (character device); some lines are claimed by kernel drivers |
| User keys (`gpio-keys`) | GPIO6-9 through GPIO/PLIC source 7 | Onboard `KEY0`-`KEY3`: `K16`, `F15`, `G15`, `G16`; active-low, board-pulled high | Input events (`KEY_0`-`KEY_3`) on `/dev/input/event*` |
| User LEDs (`gpio-leds`) | GPIO0-5 | Onboard `LED0`-`LED5`: `M25`, `N21`, `N23`, `R26`, `J14`, `L20`; active-low | `/sys/class/leds/led0` ... `led5` |
| Status LEDs | Dedicated PL pads, not GPIO | `ready_led` `V11` (flash activity), `done_led` `W10` (off in reset, on during DDR3 init, breathing when ready) | Observe on board; not controllable by Linux LED class |
| WS2812B RGB LED | atcspi200 CS0 (`spi@f0f00000`, DTS PLIC source 4) | Single RGB LED data input on `H16` (`SPI_MOSI`; MOSI-only, SCLK/CS/MISO not exported to the LED) | `/sys/class/leds/ws2812b` (`brightness`, `multi_intensity`); do not bind `spidev` to CS0 |
| Flash B (16 MiB W25Q128JV-class) | atcspi200 CS1; target-select register `0xF8000500` (0 = WS2812, 1 = Flash B) | SCLK `P20`, MOSI `R21`, MISO `T22`, CS `L25`, HOLDN `R20`, WPN `R22`; optional DTB fallback at `0x00E00000` | MTD child `flash@1`; validated update/read path is U-Boot `sf probe 0:1` (see [uboot.md](uboot.md)) |
| Flash A (16 MiB configuration flash) | AE350 boot-flash/XIP controller; MSPI pins `P18` CS, `H13` CLK, `R14` MOSI, `R15` MISO, `N14` HOLDN, `P14` WPN | PL slots + PS software slots; Linux sees read-only XIP slices | Read-only MTD `flash-a-slot1` / `flash-a-slot2`; writes via hardware programmer or `usb_sd_flash_bridge` only |
| RTC (`atcrtc100`) | `0xF0600000`; DTS PLIC sources 1/2 | Internal only; no external RTC device/battery | **Disabled** in default DTB (10 MHz clock vs 32768 Hz IP expectation); no `/dev/rtc0` by default |
| Watchdog (`atcwdt200`) | `0xF0500000` | Internal watchdog/reset; no external pin/device | **Disabled** in default DTB (needs measured WDT clock and SMU reset-vector path); no `/dev/watchdog` by default |
| Hard SD host (`atfsdc010`) | `0xF0E00000`; DTS PLIC source 18 | Not used; SD card uses LiteSDCard + hard DMA instead | **Disabled** in default DTB |
| RXV SDHCI (optional) | `0xF8002000..0xF8002FFF`; PLIC source 19 | PMOD0 8 pads: `pmod_0[1]` `R17` SD_CLK, `[5]` `N26` CMD, `[7]/[4]/[6]/[3]` `N18/N17/M26/R16` DAT3-0, `[2]` `L24` CD, `[0]` `T24` spare/WP; 3.3 V | **Disabled** in default DTB (`rxv_mmc`); optional `ae350-rxv.dts`; PIO-only; PMOD0 pinout hardware-verified (RTL8723 register reads succeeded); see [status.md](status.md) |
| PMOD1 / PMOD2 | AE350 GPIO13-20 / GPIO21-28 | PMOD1 = free 3.3 V GPIO; PMOD2 pins 0-6 = free GPIO, pin 7 `T18` shared with fan tach | Raw GPIO via `/dev/gpiochip0`; see [GPIO map](#gpio-map) |
| AE350 JTAG / nSRST | 2x20 header JTAG pins and `NSRST` | `TCK` `Y21`, `TMS` `W21`, `TRST` `P21`, `TDI` `P23`, `TDO` `V16`, `NSRST` `U17` (3.3 V); onboard USB-C `JTAG\|UART` is **not** the CPU JTAG TAP | OpenOCD/GDB and nSRST reset; see [jtag-debug.md](jtag-debug.md) |
| USB | PL pads parked | No USB function in the AE350 demo | None; standalone `usb_sd_flash_bridge` service bitstream is a separate hardware-repo image |
| Wi-Fi (optional, experimental) | Not in default fabric/DTB | Requires PMOD0 SDIO path with a PMOD-to-SDCard (or Digilent-PMOD-compatible) adapter and an SDIO module (currently compatible: RTL8723BS) | Disabled by default; see [status.md](status.md) |

## Memory and register windows

| Region | Base / size | Purpose |
| --- | --- | --- |
| DDR3 memory | `0x00000000..0x3FFFFFFF` (1 GiB) | Linux RAM; CPU data AHB goes through the custom DDR3 bridge |
| Flash A XIP slot 1 / slot 2 | `0x80000000` (2 MiB) / `0x80800000` (2 MiB) | Read-only XIP MTD windows (biased Flash A alias; slots are deliberately separate) |
| PLIC | `0xE4000000` (2 MiB) | Platform-level interrupt controller, `riscv,ndev = <71>` |
| CLINT / PLMT | `0xE6000000` | Machine timer/software interrupt and PLMT timer; CPU0 local interrupt controller |
| Extended AHB window 0 | `0xE8000000` | LiteEth (`MAC +0x000`, `MDIO +0x800`, `buffer +0x1000`) and SD hard-DMA FIFO (`TX +0x7000`, `RX +0x7004`) |
| Hard-core APB peripherals | `0xF0200000` UART1, `0xF0300000` UART2, `0xF0400000` PIT/PWM, `0xF0500000` WDT, `0xF0600000` RTC, `0xF0700000` GPIO, `0xF0A00000` I2C, `0xF0C00000` DMAC, `0xF0E00000` ATFSDC010, `0xF0F00000` atcspi200 | AE350 hard-core peripherals (see table above) |
| Extended APB slave | `0xF8000000` | LiteSDCard CSRs (`phy +0x000`, `core +0x100`, `reader +0x200`, `writer +0x300`, `irq +0x400`), local registers `0xF8000500` (SPI target select) and `0xF8000504` (DDR line control), RXV SDHCI at `0xF8002000` |
| Retired PL APB SPI | `0xF8002000` window | Retired/disabled; overlaps the RXV SDHCI window and is not the WS2812/Flash B path |

## GPIO map

The `atcgpio100` block exposes **32 GPIO lines** (`gpio-line-names` in the
software DTS). All listed I/O use **3.3 V LVCMOS**.

| GPIO | DTS name | Board pad | Connection / notes | Linux consumer / access |
|---:|---|---|---|---|
| 0 | `LED0` | `M25` | User LED 0, active-low | `gpio-leds` -> `/sys/class/leds/led0` |
| 1 | `LED1` | `N21` | User LED 1, active-low | `gpio-leds` -> `/sys/class/leds/led1` |
| 2 | `LED2` | `N23` | User LED 2, active-low | `gpio-leds` -> `/sys/class/leds/led2` |
| 3 | `LED3` | `R26` | User LED 3, active-low | `gpio-leds` -> `/sys/class/leds/led3` |
| 4 | `LED4` | `J14` | User LED 4, active-low | `gpio-leds` -> `/sys/class/leds/led4` |
| 5 | `LED5` | `L20` | User LED 5, active-low | `gpio-leds` -> `/sys/class/leds/led5` |
| 6 | `KEY0` | `K16` | Board key 0, active-low (pressed = 0) | `gpio-keys` -> input `KEY_0` |
| 7 | `KEY1` | `F15` | Board key 1, active-low | `gpio-keys` -> input `KEY_1` |
| 8 | `KEY2` | `G15` | Board key 2, active-low | `gpio-keys` -> input `KEY_2` |
| 9 | `KEY3` | `G16` | Board key 3, active-low (formerly the `RSTN` pad; `USR_RST` `U4` is the board reset button) | `gpio-keys` -> input `KEY_3` |
| 10 | `I2C_SEL0` | `N19` | Board I2C mux select bit 0; shared with PL I2C target/fan block (`pl_i2c_top_tap` can drive GPIO10-12) | I2C mux control; avoid raw use |
| 11 | `I2C_SEL1` | `P19` | Board I2C mux select bit 1 (same sharing as GPIO10) | I2C mux control; avoid raw use |
| 12 | `I2C_SEL2` | `P26` | Board I2C mux select bit 2 (same sharing as GPIO10) | I2C mux control; avoid raw use |
| 13 | `PMOD1_0` | `H15` | PMOD1 pin 0, free 3.3 V GPIO | `/dev/gpiochip0` (after export/request) |
| 14 | `PMOD1_1` | `H14` | PMOD1 pin 1, free 3.3 V GPIO | `/dev/gpiochip0` |
| 15 | `PMOD1_2` | `L18` | PMOD1 pin 2, free 3.3 V GPIO | `/dev/gpiochip0` |
| 16 | `PMOD1_3` | `L17` | PMOD1 pin 3, free 3.3 V GPIO | `/dev/gpiochip0` |
| 17 | `PMOD1_4` | `D25` | PMOD1 pin 4, free 3.3 V GPIO | `/dev/gpiochip0` |
| 18 | `PMOD1_5` | `E25` | PMOD1 pin 5, free 3.3 V GPIO | `/dev/gpiochip0` |
| 19 | `PMOD1_6` | `B24` | PMOD1 pin 6, free 3.3 V GPIO | `/dev/gpiochip0` |
| 20 | `PMOD1_7` | `C24` | PMOD1 pin 7, free 3.3 V GPIO | `/dev/gpiochip0` |
| 21 | `PMOD2_0` | `A18` | PMOD2 pin 0, free 3.3 V GPIO | `/dev/gpiochip0` |
| 22 | `PMOD2_1` | `A17` | PMOD2 pin 1, free 3.3 V GPIO | `/dev/gpiochip0` |
| 23 | `PMOD2_2` | `A19` | PMOD2 pin 2, free 3.3 V GPIO | `/dev/gpiochip0` |
| 24 | `PMOD2_3` | `B19` | PMOD2 pin 3, free 3.3 V GPIO | `/dev/gpiochip0` |
| 25 | `PMOD2_4` | `A20` | PMOD2 pin 4, free 3.3 V GPIO | `/dev/gpiochip0` |
| 26 | `PMOD2_5` | `B20` | PMOD2 pin 5, free 3.3 V GPIO | `/dev/gpiochip0` |
| 27 | `PMOD2_6` | `B21` | PMOD2 pin 6, free 3.3 V GPIO | `/dev/gpiochip0` |
| 28 | `PMOD2_7` | `T18` | PMOD2 pin 7 pad, shared with `FAN.TAC` tachometer input; not a free GPIO when fan tach is used (open-collector tach with board pull-up) | Shared with PL ADT7475 fan block |
| 29 | `I2S_PA_EN` | `H17` | Board I2S amplifier enable; default output-low/disabled (CST pull-down + DTS gpio-hog); active polarity not verified from schematics | Claimed by `i2s-pa-en-hog`; not available to userspace |
| 30 | `EEPROM_WP` | `V14` | Board EEPROM write-protect; no board pull-up, CST `PULL_MODE=UP` keeps it write-protected by default; DTS `eeprom@50` disabled | Raw GPIO only if requested; default write-protect |
| 31 | `SD_CD_N` | `J15` | SD card detect, active-low, board pull-up; GPIO31 is outside the driver's 16-line debounce mask (no hardware debounce) | `litex_mmc` `cd-gpios`; keep as input |

Notes:

- `LED[5:0]`, `KEY[3:0]`, `PMOD1`, `PMOD2`, `I2C_SCL/SDA`, `I2C_SEL`,
  `I2S_PA_EN`, `EEPROM_WP` and `SD_CD_N` are all 3.3 V LVCMOS I/O.
- `ready_led` (`V11`) and `done_led` (`W10`) are dedicated PL-driven status
  LEDs, not AE350 GPIO lines.
- **PMOD0 is not part of the 32-line AE350 GPIO map.** Its 8 pads are the
  optional RXV SDHCI SD bus (3.3 V) listed in the peripheral table. RXV is
  disabled in the default boot flow; the PMOD0/RXV pinout has been
  hardware-verified by reading RTL8723 registers.

## Interrupt map

RISC-V does not have an x86-style fixed interrupt-vector table: the CPU uses
trap vectors configured by OpenSBI/Linux (CLINT/PLMT timer and software
interrupts, plus the PLIC external-interrupt input), and Linux maps the
device-tree `interrupts = <source flags>` entries to Linux IRQ numbers at
runtime. Do not hard-code Linux virtual IRQ numbers; inspect
`/proc/interrupts` on a running system.

### CPU local interrupt controller and PLIC

| Controller | Address | DT wiring | Notes |
| --- | --- | --- | --- |
| PLIC | `0xE4000000` (2 MiB) | `riscv,plic0`, `riscv,ndev = <71>`, `interrupts-extended = <&CPU0_intc 11 &CPU0_intc 9>` | External interrupt controller; DTS source flags second cell is `4` (level-high) for all listed devices |
| CLINT | `0xE6000000` | `andestech,ae350-clint`, `interrupts-extended = <&CPU0_intc 3>, <&CPU0_intc 7>` | CPU local software interrupt (3) and timer interrupt (7) |
| PLMT | `0xE6000000` | `andestech,plmt0`, `interrupts-extended = <&CPU0_intc 7>` | Platform timer used as the OS tick source (`timebase-frequency = <100000000>`) |

PL external interrupt wiring in the current fabric:
`EXT_INT[0] = eth_irq`, `EXT_INT[8] = sd_litesdcard_irq`,
`EXT_INT[9] = rxv_irq`; the remaining `EXT_INT` bits are tied low.

### PLIC source map (as declared by the default DTS)

| PLIC source | DT node / device | Default DTB status | Notes |
|---:|---|---|---|
| 1 | `rtc@f0600000` periodic | disabled | `atcrtc100` RTC; node disabled by default |
| 2 | `rtc@f0600000` alarm | disabled | `atcrtc100` RTC; node disabled by default |
| 3 | `pwm0` (`atcpit100` PIT/PWM) | enabled | `interrupts = <3 4>`; channel 1 drives `LCD_BL` on `F25` |
| 4 | `spi0` (`atcspi200`) | enabled | `interrupts = <4 4>`; current driver polls transfers; the DTS comment notes the AE350 SDK maps SPI to source 5 — reconcile before relying on an interrupt-driven SPI path |
| 4 | `eth` (LiteEth) | enabled | `interrupts = <4 4>`; DTS comment maps `IRQ_GP0_SOURCE = 4`; RTL `EXT_INT[0] = eth_irq` |
| 6 | `i2c0` (`atciic100`) | enabled | `interrupts = <6 4>`; I2C driver requests this IRQ |
| 7 | `gpio` (`atcgpio100`) | enabled | `interrupts = <7 4>`; GPIO lines 0-15 have hardware debounce support; GPIO31 card-detect has no debounce |
| 8 | `uart1` (UART1) | enabled | `interrupts = <8 4>`; non-console UART (`/dev/ttyS1`) |
| 9 | `uart0` (`UART2` console) | enabled via `&uart0 { status = "okay"; }` | `interrupts = <9 4>`; `/dev/ttyS0` console |
| 10 | `dmac0` (`atcdmac300`) | enabled in `ae350-sd-dmac.dts` | `interrupts = <10 4>`; hard-DMA channels 11/12 for LiteSDCard; disabled in base `ae350.dts` |
| 18 | `litex_mmc` (LiteSDCard) | enabled | `interrupts = <18 4>`; `EXT_INT[8]`; driver can fall back to polling if IRQ request fails |
| 18 | `mmc@f0e00000` (`atfsdc010`) | disabled | Legacy hard SD host; not used (shares source number in DTS) |
| 19 | `rxv_mmc` (RXV SDHCI) | disabled | `interrupts = <19 4>`; `EXT_INT[9]`; optional overlay, hardware IRQ delivery unverified |
| — | `wdt@f0500000` (`atcwdt200`) | disabled | Hardware NMI per AE350 docs; no `interrupts` property in DTS; disabled by default |

GPIO-managed devices do not have separate PLIC entries: `gpio-keys` and the
`i2s-pa-en-hog` are children of the GPIO controller (PLIC source 7). User LEDs
and WS2812 are output-only paths and do not need an interrupt for basic use.

## Operation cheat sheet

### Console, logs, and discovery

```sh
cat /proc/interrupts        # active IRQ sources and counts
cat /proc/mtd               # XIP Flash A slots (and Flash B MTD if bound)
cat /proc/partitions        # SD card partitions
cat /proc/bus/input/devices # gpio-keys event device
ls /sys/class/leds /sys/class/hwmon /sys/class/backlight /sys/class/pwm
i2cdetect -l                # I2C adapters (including mux child buses)
```

### User LEDs and WS2812 RGB LED

```sh
echo 1 > /sys/class/leds/led0/brightness    # user LED on (active-low handled by DTS)
echo 0 > /sys/class/leds/led0/brightness    # off

echo "255 0 0" > /sys/class/leds/ws2812b/multi_intensity  # logical R G B
echo 255 > /sys/class/leds/ws2812b/brightness            # apply color
echo 0 > /sys/class/leds/ws2812b/brightness              # black frame / off
```

`multi_intensity` is in logical **R G B** order (0-255 per channel; the
driver encodes the hardware GRB frame internally). Do not bind `spidev` to
atcspi200 CS0; the WS2812B LED driver owns that chip select.

### User keys (`KEY0`-`KEY3`)

The four keys are active-low and exposed through `gpio-keys` as input events
`KEY_0`-`KEY_3`. Inspect `/proc/bus/input/devices` for the event device
(`/dev/input/eventX`). The default rootfs does not install `evtest`; use a
small input-event reader if you need a test utility.

### Fan and temperature (ADT7475 hwmon)

```sh
/usr/sbin/ae350-fan-apply              # apply /etc/ae350-fan.conf now
/etc/init.d/S20ae350-fan restart      # same policy from boot service
for h in /sys/class/hwmon/hwmon*; do
    if [ "$(cat "$h/name" 2>/dev/null)" = adt7475 ]; then
        echo "$h"
        cat "$h/fan1_input" "$h/temp1_input"
    fi
done
```

Fan policy is configured in `/etc/ae350-fan.conf` (`FAN_MODE=auto|manual`,
`PWM_POLARITY=auto|normal|inverted`, temperature thresholds, tach minimum).
The current board's fan PWM polarity is inverted in hardware; `PWM_POLARITY=auto`
compensates by probing both output-polarity states and falling back to full
speed if detection cannot run safely. Do not combine `PWM_POLARITY=inverted`
with `FAN_MODE=auto`.

### I2C / ADT7475 / muxes

The bus is exposed at `/dev/i2c-*` and by `i2cdetect -l`. The default DTB has:

- PL PCA9548-compatible target at `0x70`: external board mux model; EEPROM
  child at `0x50` on channel 2 is **disabled**;
- PL PCA9548-compatible target at `0x71`: virtual ports; port 0 has the
  `adt7475@2e` fan/thermal device; port 1's old `tmp75@48` is **disabled**.

Use `i2cdetect -l` and the appropriate adapter for targeted `i2cget`/`i2cset`
operations. Prefer the `ae350-fan-apply` helper for the fan/thermal device;
do not write unknown registers on the board I2C bus.

### LCD backlight / PWM

```sh
cat /sys/class/backlight/*/brightness
echo 100 > /sys/class/backlight/backlight/brightness   # device name is usually "backlight"
```

The `atcpit100` PWM controller exposes three channels (`pwmchip0` usually,
hwpwm 0/1/2): hwpwm 1 drives `LCD_BL` on `F25`; hwpwm 0 has no board pin;
hwpwm 2 is unconnected on the SoC side. The fan PWM on `T17` is generated by
the PL ADT7475 block, not by PWM channel 2. The LCD_BL active level is not
hardware-verified; keep backlight experiments conservative.

### SD card and Ethernet

```sh
ip addr show eth0
ethtool eth0
ip -s link show eth0
```

`eth0` uses DHCP by default (`BR2_SYSTEM_DHCP="eth0"`) and the DTS provides
the locally administered fixed MAC address `02:00:00:00:00:01`. It is PIO
only (no DMA) and slow; see [status.md](status.md). The SD card is
`/dev/mmcblk0` with p1 (FAT boot) and p2 (ext4 root); see [sdcard.md](sdcard.md)
for GPT layout and auto-expansion.

### Flash A / Flash B

- **Flash A** is exposed to Linux only as read-only XIP MTD windows
  (`flash-a-slot1` with partitions `slot1-boot` / `slot1-fw_jump`, and
  `flash-a-slot2` with `slot2-free`; writes/erases return `-EROFS`).
  Programming uses the hardware programmer flow or the separate
  `usb_sd_flash_bridge` service bitstream.
- **Flash B** is the atcspi200 CS1 SPI NOR MTD (`flash@1` in DTS). The tested
  update/read path is U-Boot `sf probe 0:1`, `sf read`, `sf erase` and
  `sf write` (see [uboot.md](uboot.md)); the default rootfs includes no Linux
  flash-write utilities.

### GPIO character device and PMODs

Raw GPIO access uses the Linux GPIO character device (`/dev/gpiochip0`,
`gpio-line-names` from the DTS). The default rootfs does not include a
`gpiod` command-line tool; use a libgpiod-based tool or the GPIO ioctl API.
Lines claimed by kernel drivers (LED0-5, KEY0-3, `I2S_PA_EN`, `SD_CD_N`, the
I2C target sharing GPIO10-12) should not be requested raw from userspace.
PMOD1 (`GPIO13-20`) and PMOD2 pins 0-6 (`GPIO21-27`) are the free 3.3 V GPIO
lines; PMOD2 pin 7 (`T18`, GPIO28) is shared with the fan tach.

### JTAG / nSRST and disabled blocks

- CPU JTAG debugging, OpenOCD and nSRST are documented separately in
  [jtag-debug.md](jtag-debug.md).
- RTC, watchdog, ATFSDC010 and RXV SDHCI are **disabled** in the default DTB;
  they do not provide `/dev/rtc0`, `/dev/watchdog` or a second MMC host until
  enabled and validated (see [status.md](status.md)).
- Wi-Fi is default-off and experimental; see the Wi-Fi section in
  [status.md](status.md) and [rootfs-packages.md](rootfs-packages.md).

## Known map caveats

- The default DTS declares PLIC source **4** for both `spi0` (atcspi200) and
  `eth` (LiteEth); the DTS comment itself flags that the AE350 SDK says SPI
  is source 5. The current atcspi200 driver polls rather than requesting the
  IRQ, so WS2812/Flash B work today, but reconcile the source numbers before
  enabling interrupt-driven SPI.
- `atfsdc010` and `litex_mmc` both use DT PLIC source 18; `atfsdc010` is
  disabled and should not be enabled alongside LiteSDCard without resolving
  the overlap.
- RTC and watchdog are left disabled in the DTS for real hardware reasons
  (RTC clock ratio; watchdog clock + SMU reset-vector dependency), not just
  missing labels.
- The PMOD0/RXV pinout has been hardware-verified (RTL8723 register reads
  succeeded), but RXV remains disabled in the default DTB and SDIO/Wi-Fi
  integration is still experimental.
- The board revision C porting note and full clock tree are in the
  companion hardware documentation; this document focuses on the default
  Linux image.

## Related documents

- [quickstart.md](quickstart.md) — boot the board and first login
- [build.md](build.md) — build kernel/U-Boot/OpenSBI/Buildroot/SD image
- [sdcard.md](sdcard.md) — SD GPT layout and auto-expansion
- [uboot.md](uboot.md) — U-Boot commands, Flash B, `loadz`, TFTP, `mtest`
- [jtag-debug.md](jtag-debug.md) — JTAG/OpenOCD/GDB and nSRST
- [status.md](status.md) — what works, what is disabled, and roadmap
- [rootfs-packages.md](rootfs-packages.md) — on-board tools and overlay
- [`linux/dts/ae350.dts`](../linux/dts/ae350.dts) — default Linux device tree
