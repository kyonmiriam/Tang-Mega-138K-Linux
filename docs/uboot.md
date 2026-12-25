[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# U-Boot 2026.10 usage guide

This guide describes the U-Boot used by the Tang MEGA 138K Pro AE350 Linux
demo: how it boots, how to reach the command line, and the commands that are
useful for everyday board bring-up and SD-card maintenance.

## At a glance

- Version: **U-Boot 2026.10** with the local AE350 delta
  (`U-Boot 2026.10-g20f6ea9fad2b`).
- Boot architecture: M-mode **SPL** loaded by XIP from Flash A PS slot 1
  (`0x00600000`), then a FIT image containing **OpenSBI `fw_dynamic`**
  (S-mode) and **U-Boot proper** (S-mode).
- The control device tree is **embedded** in U-Boot; Linux uses a separate
  external DTB from the SD card (see [boot-chain.md](boot-chain.md)).
- Default autoboot delay: **3 seconds**
  (`CONFIG_BOOTDELAY=3`).
- Default boot command: **`run distro_bootcmd`**. It scans the SD card
  (MMC), and the board config also lists DHCP and RAM as distro targets; the
  normal release path is the SD card p1 `boot.scr` boot menu.
- The U-Boot environment is **in-memory only** (`ENV_IS_NOWHERE`); it is
  not saved across reset or power-cycle.

## Console and command prompt

Connect a **3.3 V** USB-UART adapter to the CPU **UART2** pins on the board
2x20 header:

| Adapter | Board pin | Signal |
| --- | --- | --- |
| RX | `R23` | `UART2_TXD` |
| TX | `T25` | `UART2_RXD` |
| GND | board GND | common ground |

Use **115200 8N1**, no flow control. The onboard USB-C port marked
**JTAG|UART** is FPGA configuration JTAG / PL diagnostic UART (P15); it is
**not** the U-Boot/Linux console. For AE350 CPU JTAG debugging, OpenOCD, and
nSRST on the 2x20 header, see [jtag-debug.md](jtag-debug.md).

At power-on or reset:

1. SPL and OpenSBI initialize the board and DDR3.
2. U-Boot prints its banner and starts a **3 second** autoboot countdown.
3. Press a key during the countdown to stop autoboot and get the U-Boot
   prompt (`=>`).
4. If you miss the countdown, U-Boot runs `distro_bootcmd`, loads
   `boot.scr` from SD p1, and shows the SD boot menu (normally Linux boot
   after a short timeout). Choose **U-Boot console** from that menu to
   return to the prompt, or reset and press a key during the 3 second
   countdown.

Basic prompt commands:

```text
=> help
=> version
=> printenv
=> bdinfo
=> reset
```

## Default boot flow

With a valid SD card inserted, the default flow is:

```text
U-Boot SPL -> OpenSBI (embedded fw_dynamic) -> U-Boot proper
  -> bootcmd = run distro_bootcmd
  -> load SD p1 boot.scr
  -> bootmenu: Linux boot / Memory test (custom range) / U-Boot console
  -> Linux boot runs linux.scr (compiled boot.cmd)
  -> load Image, initrd.gz, ae350.dtb from SD p1
  -> check sizes and DTB fallback chain
  -> apply optional overlays/ae350-overlay.dtbo
  -> set bootargs, check WS2812/RXV gates
  -> bootefi <Image>:<size> <initrd>:<size> <DTB>
  -> external initrd /init mounts p2 ext4 and switch_root
```

The boot script sources are in `sd-image/p1/` and are also installed on SD
p1. The scripts are **fail-closed**: if a required file is missing, an image
size does not match the pinned size, a DTB is invalid, or a path gate fails,
the script prints `FAIL: ...` and does not call `bootefi`.

## Environment and `boot.env`

The U-Boot environment is not stored in SPI flash or on SD; `setenv` changes
live only in RAM until reset/power-cycle. `env default -a` restores the
built-in environment.

The SD boot script supports an optional text file `boot.env` on p1. It is
loaded with `fatload` to `0x02a00000` and imported with `env import -t`, with
a 4 KiB size limit. The shipped `boot.env` is all comments. `boot.env` may
override **only** `bootargs`; after importing it, `boot.cmd` re-asserts all
paths, load addresses and image sizes so it cannot redirect the kernel, DTB,
or initrd, or bypass the script gates.

## Updating files from U-Boot

The usual way to update a full SD card is from a PC with
`sd-image/build_sd_image.sh`, `dd`, or the hardware repository's
`usb_sd_flash_bridge` USB bridge. U-Boot can also update individual files:

1. load the new file into RAM from **TFTP** (network) or **ZMODEM**
   (`loadz`, serial console);
2. verify its size/CRC32;
3. write it to the SD card p1 FAT partition with `fatwrite`, or to Flash B
   with `sf write`, or boot it manually.

Basic MMC/FAT inspection before any write:

```text
=> mmc list
=> mmc dev 0
=> mmc info
=> mmc part
=> fatls mmc 0:1
=> fatload mmc 0:1 0x10000000 Image
=> fatload mmc 0:1 0x08000000 initrd.gz
=> fatload mmc 0:1 0x02600000 ae350.dtb
```

`fatwrite` writes a file from RAM to p1. The byte count argument is
**required** in this U-Boot and is parsed as **hexadecimal**:

```text
=> fatwrite mmc 0:1 0x02000000 <filename> <hex-byte-count>
```

**Important size gates:** the release `boot.cmd` pins the kernel size
(`kern_bytes 0x1435C00`, 21,191,680 bytes) and initrd size
(`0x21B`, 539 bytes). If you update the kernel, rebuild/re-flash the complete
SD image or update `boot.cmd` and regenerate `linux.scr` with
`tools/mkbootscr.py`; otherwise the boot script will fail its size check.
`boot.scr` also checks the compiled `linux.scr` size (`0x17AC`, 6060 bytes).
When you replace a DTB, keep `ae350.dtb` and `fallback/ae350-fallback.dtb`
in sync and regenerate `sd-image/p1/` from a fresh kernel build.

### Serial ZMODEM updates (`loadz`)

`CONFIG_CMD_LOADZ` adds the `loadz [addr]` command, which receives a file
over the U-Boot serial console using the ZMODEM protocol (compatible with the
host `sz` utility from lrzsz). This works without Ethernet or a PC card
reader. It is ideal for small files (DTB, boot.env, scripts) and slow for a
21 MiB kernel because the console is only 115200 baud.

1. On the host, install `lrzsz` (provides `sz`) and open the board console
   in a **raw** terminal at 115200 8N1 with echo and flow control disabled.
2. In U-Boot, choose a free RAM buffer address (for example `0x02000000`,
   away from the kernel/DTB/initrd load addresses and the U-Boot stack):

   ```text
   => loadz 0x02000000
   ## Ready for binary (zmodem) download to 0x02000000...
   ```

   `loadz` uses the optional `addr` argument; if omitted it uses the
   `loadaddr` environment variable, or `CONFIG_SYS_LOAD_ADDR` (`0x100000`)
   if `loadaddr` is not set. Passing the address explicitly is safer.

3. On the host, send the file. Example for the DTB:

   ```bash
   sz -b ae350.dtb
   ```

   (`-b` requests binary transfer; plain `sz <file>` is usually equivalent.)
   Keep the console terminal in raw mode and avoid injecting text/logging
   while the transfer is running.

4. Wait for the completion message, which reports the byte count and the
   filename sent by the ZMODEM header:

   ```text
   ## ZMODEM download complete: 8772 bytes at 0x02000000 (ae350.dtb)
   ## Start Addr      = 0x02000000
   ```

   If the transfer aborts or times out, rerun `loadz` and restart `sz`.

**Important `loadz` detail:** unlike `fatload`/`tftpboot`, `loadz` does
**not** update the `filesize` environment variable. It prints the received
byte count in decimal and sets `image_load_addr`. Convert the printed byte
count to hexadecimal for `fatwrite`/`sf write`/`crc32`. Common sizes:

| File | Bytes | Hex |
| --- | ---: | ---: |
| `ae350.dtb` | 8772 | `0x2244` |
| `fallback/ae350-fallback.dtb` | 8772 | `0x2244` |
| `boot.env` | 1042 | `0x412` |
| `linux.scr` | 6060 | `0x17AC` |
| `boot.scr` | 1310 | `0x51E` |
| `initrd.gz` | 539 | `0x21B` |
| `Image` | 21191680 | `0x1435C00` |

5. Verify the received bytes with `crc32` using the explicit hex length,
   then write to SD p1. For example, for the DTB:

   ```text
   => crc32 0x02000000 0x2244
   => fatwrite mmc 0:1 0x02000000 ae350.dtb 0x2244
   => fatwrite mmc 0:1 0x02000000 fallback/ae350-fallback.dtb 0x2244
   => fatls mmc 0:1
   ```

   Compare the `crc32` result with the same value computed on the host.
   `fatwrite` updates an existing file or creates a new one on p1; there is
   no automatic backup of the old file, so keep a copy on the host or write
   a differently named backup first. `loadz` only receives into U-Boot RAM;
   there is no U-Boot ZMODEM send command for extracting files.

6. To update Flash B instead (for example the optional DTB fallback at
   `0x00E00000`), use `sf probe 0:1`, erase the target range, write, and
   read back/verify; see [SPI Flash B commands](#spi-flash-b-commands).

### TFTP boot and updates

The Ethernet MAC is the AE350 LiteEth block with the onboard RTL8211F PHY.
The firmware supports BOOTP/DHCP address acquisition and a TFTP client on
UDP port 69. You need a DHCP/BOOTP server and a TFTP server on the connected
network; no server software is included in this repository. Example
commands use placeholders — substitute your own server address and file
names:

```text
=> dhcp
=> printenv ipaddr serverip
=> ping ${serverip}
=> tftpboot 0x02000000 <filename>
```

- `dhcp` (or `bootp`) obtains the board address from the network. The
  compiled default policy is **BOOTP/DHCP only**; there is no preconfigured
  static `ipaddr`/`serverip`/gateway fallback. `dhcp` normally also learns
  the TFTP server address from the DHCP/BOOTP reply.
- If your network requires an explicit server selection, `tftpboot` accepts
  the form `tftpboot <addr> <tftp-server-ip>:<filename>`; keep the board IP
  DHCP-assigned. Do not hardcode private server addresses in scripts or
  documentation.
- `tftpboot` loads the file into RAM and **does update `filesize`**. You can
  check it with `printenv filesize` (the value is hexadecimal digits) and
  verify with `crc32 0x02000000 0x${filesize}`.
- U-Boot networking is a convenience loader; the board's Linux `eth0` is
  PIO-only and slow in this release (see [status.md](status.md)). TFTP is
  still much faster than 115200-baud ZMODEM for a full kernel.

#### TFTP update of SD files

Example: update the DTB on SD p1, keeping both primary and fallback copies
in sync:

```text
=> dhcp
=> tftpboot 0x02000000 ae350.dtb
=> crc32 0x02000000 0x${filesize}
=> fatwrite mmc 0:1 0x02000000 ae350.dtb ${filesize}
=> fatwrite mmc 0:1 0x02000000 fallback/ae350-fallback.dtb ${filesize}
=> fatls mmc 0:1
```

Update `boot.env`, scripts, initrd or kernel the same way after loading the
matching file:

```text
=> tftpboot 0x02000000 boot.env
=> fatwrite mmc 0:1 0x02000000 boot.env ${filesize}
```

Keep `boot.env` ≤ 4 KiB and keep kernel/initrd/`linux.scr` sizes consistent
with `boot.cmd`/`boot.scr` as described above. For a full SD card image,
prefer rebuilding/writing the image from the host.

#### TFTP boot of Linux (diagnostic path)

For a network boot test, load the same three files to the standard load
addresses and call `bootefi`. You must save each file's size because the
next `tftpboot` overwrites `filesize`:

```text
=> dhcp
=> tftpboot 0x10000000 Image
=> setenv kern_bytes 0x${filesize}
=> tftpboot 0x08000000 initrd.gz
=> setenv initrd_bytes 0x${filesize}
=> tftpboot 0x02600000 ae350.dtb
=> fdt addr 0x02600000
=> fdt resize 0x4000
=> fdt set /chosen bootargs "console=ttyS0,115200 earlycon rdinit=/init"
=> bootefi 0x10000000:${kern_bytes} 0x08000000:${initrd_bytes} 0x02600000
```

Caveats: the release Linux still needs the external DTB, EFI stub and the
same WS2812/RXV DT gates that `boot.cmd` enforces. The manual TFTP command
above does not run the SD script's gates, fallback DTB checks, or overlay
application — use it only for diagnostics and verify the loaded files
yourself. The initrd `/init` still expects `/dev/mmcblk0p2` for the root
filesystem, so TFTP boot is not a diskless Linux root by itself.

#### TFTP update of Flash B

```text
=> dhcp
=> tftpboot 0x02000000 <flashb-file>
=> crc32 0x02000000 0x${filesize}
=> sf probe 0:1
=> sf erase <offset> <aligned-hex-length>
=> sf write 0x02000000 <offset> 0x${filesize}
```

Choose an offset/length that does not erase data you still need; Flash B
erase/write is destructive. For the optional DTB fallback at `0x00E00000`,
write the `ae350.dtb` bytes there (16 KiB window) and verify with `sf read`
plus `crc32`.

## SPI Flash B commands

The board has a 16 MiB user SPI NOR flash, **Flash B**, on the atcspi200
controller CS1 (W25Q128JV-class; JEDEC ID `EF 40 18` on tested boards). The
U-Boot `sf` defaults are bus `0`, chip-select `1`, 1 MHz, mode 0:

```text
=> sf probe 0:1
=> sf read 0x02600000 0x00E00000 0x4000
=> sf erase 0x00E00000 0x10000
=> sf write 0x02000000 0x00E00000 <hex-length>
```

Notes:

- `sf probe` is intentionally read-only (sector unlock-all is disabled), so
  probing does not modify the flash status register.
- Flash B holds user data and the optional DTB fallback window at offset
  `0x00E00000` (16 KiB). Erasing/writing Flash B is destructive; back up the
  affected sectors first.
- Flash A is the FPGA configuration flash (PL/PS slots); `sf` here is
  **not** a Flash A programmer. Use the hardware programming flow or the
  `usb_sd_flash_bridge` service bitstream for Flash A changes.

## Memory test (`mtest`)

U-Boot has the `mtest` command enabled with a bounded default range of
**16 MiB** at `0x10000000..0x11000000`. The AE350 build applies a range guard:

- allowed window: `0x10000000..0x3E000000`;
- start and end must be 4-byte aligned; end is exclusive;
- the end must stay below relocated U-Boot and the stack area;
- a range outside those limits is refused (`Refusing mtest range ...`).

Examples:

```text
=> mtest
=> mtest 0x10000000 0x11000000 0 1
=> mtest 0x20000000 0x24000000 0x5a5a5a5a 3
```

`mtest` runs until the iteration count if given, or until `Ctrl-C`. The SD
boot menu also offers **Memory test (custom range)**, which prompts for start
and end addresses and defaults to the safe 16 MiB window. Do not test
addresses outside the allowed window; doing so can overwrite U-Boot, the
stack, or the loaded Linux image.

## Boot menus and manual EFI boot

The SD `boot.scr` menu provides:

- **Linux boot** — loads `linux.scr` (after checking its pinned size) and
  runs the normal EFI-stub boot;
- **Memory test (custom range)** — prompts for a bounded `mtest` range;
- an automatically added **U-Boot console** entry, plus the bootmenu delay.

If you need to debug the Linux EFI boot manually, the equivalent command
sequence from `boot.cmd` is:

```text
=> fatload mmc 0:1 0x10000000 Image
=> fatload mmc 0:1 0x08000000 initrd.gz
=> fatload mmc 0:1 0x02600000 ae350.dtb
=> fdt addr 0x02600000
=> fdt resize 0x4000
=> fdt set /chosen bootargs "console=ttyS0,115200 earlycon rdinit=/init"
=> bootefi 0x10000000:0x1435C00 0x08000000:0x21B 0x02600000
```

The release kernel is built with the **EFI stub** and **no built-in DTB**
(`CONFIG_EFI_STUB=y`, `CONFIG_BUILTIN_DTB` off), so `bootefi` with the
external DTB is the supported route. U-Boot prefers a low private PE copy at
`0x00800000` (`CONFIG_EFI_LOAD_PE_LOW_ADDR`) because the RISC-V EFI stub's
4 MiB alignment otherwise may place the kernel high and clamp usable memory.

The manual example omits the boot script's fail-closed checks (Image/initrd
size, DTB fallback chain, WS2812/RXV status gates, optional overlay). For
normal use, let `boot.scr`/`linux.scr` perform the checks; only bypass them
when you are deliberately debugging and have verified the files yourself.

## Updating boot scripts

`boot.scr` and `linux.scr` are deterministic `mkimage -T script` equivalents
built by `tools/mkbootscr.py`. After editing `sd-image/p1/boot-menu.cmd` or
`sd-image/p1/boot.cmd`:

```bash
python3 tools/mkbootscr.py \
  --in sd-image/p1/boot-menu.cmd --out sd-image/p1/boot.scr \
  --name 'AE350 SD boot menu'
python3 tools/mkbootscr.py \
  --in sd-image/p1/boot.cmd --out sd-image/p1/linux.scr \
  --name 'AE350 SD boot script'
```

Then rebuild the SD image or copy both `.scr` files to p1. Keep the script
size checks in mind: `boot.scr` expects `linux.scr` to be exactly `0x17AC`
bytes (6060 bytes) in the release flow, and `linux.scr` expects the kernel
and initrd sizes listed above.

## Troubleshooting

- **No U-Boot banner on the console:** check that the 3.3 V adapter is on
  header `R23`/`T25`/GND (not the JTAG|UART USB-C port), terminal is
  115200 8N1 raw, and the bitstream has configured (`done_led` breathing
  after DDR3 init).
- **Cannot stop autoboot:** reset and press a key within the 3 second
  countdown; if the SD boot menu appears, select U-Boot console.
- **`FAIL: Image size ... != ...` / initrd size failure:** the p1 file does
  not match the size pinned in `boot.cmd`; rebuild the image or update the
  script and `linux.scr` consistently.
- **DTB failure:** the boot log reports whether primary, SD fallback, or
  Flash B fallback DTB was used, or fails closed if none is valid
  (`fdt addr`). Replace `ae350.dtb`; keep `fallback/ae350-fallback.dtb`
  synchronized; optionally provision Flash B at `0x00E00000`.
- **Overlay failure:** an invalid `overlays/ae350-overlay.dtbo` stops boot;
  remove the file or fix the overlay.
- **WS2812/RXV gate failure:** the DTB does not have the required WS2812
  atcspi200 node enabled / retired PL node disabled, or does not have RXV
  disabled; use a DTB built by `linux/build.sh` from this repository.
- **`mmc` or `fatload` failure:** check the card is inserted, run
  `mmc dev 0`, `mmc info`, `mmc part`, `fatls mmc 0:1`; verify p1 is
  FAT32.
- **`sf probe` failure:** confirm `sf probe 0:1` (bus 0, CS 1); Flash B is
  separate from Flash A.
- **Network failure:** run `dhcp` and `ethdiag`; the board needs a working
  DHCP/BOOTP server on the connected network. No static fallback is compiled
  in by default.
- **Environment changes disappear:** expected; the environment is
  in-memory only. Edit the SD scripts or `boot.env` and reflash/copy them.
- **ZMODEM transfer fails or data is corrupted:** ensure the serial terminal
  is raw (no echo, no line editing, no flow control), stop any logging/session
  capture that writes to the console, use `sz -b <file>`, and keep the same
  115200 8N1 settings on both sides. `loadz` accepts only a small number of
  retries/timeouts (~10 s per character); restart `loadz` and `sz` on failure.
  Remember `loadz` does not set `filesize` — convert its printed byte count
  to hex for `fatwrite`/`sf write`.
- **TFTP fails:** run `dhcp`, check `printenv ipaddr serverip`, verify the
  link with `ping ${serverip}`, and confirm the TFTP server serves the file
  path you request. U-Boot has no static network fallback configured; if
  DHCP does not provide a TFTP server, use the explicit
  `tftpboot <addr> <server>:<file>` form. TFTP timeouts/retries can be slow
  over the current PIO Ethernet; check the server and firewall before
  retrying large files.
