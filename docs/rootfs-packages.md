[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Root filesystem software packages

This document lists the software included in the Buildroot root filesystem
(`out/rootfs/images/rootfs.ext2`, 2 GiB ext4 before first-boot expansion).

The package selection is defined by:

- `upstream/buildroot` — Buildroot **2025.02.9** base packages;
- `buildroot/external/ae350-ilp32d/` — AE350 ilp32d musl defconfig,
  toolchain patches, board overlay and post-build script;
- `upstream/linux-on-litex-vexriscv/buildroot/` — LiteX/VexRiscv external
  tree (the fixed `LITEX_VEXRISCV` external);
- `buildroot/external/ae350-packages/` — AE350 custom packages;
- `buildroot/fragments/r106a.fragment` and `r110.fragment` — package/config
  fragments merged by `buildroot/build.sh`;
- `buildroot/overlay/` — final rootfs overlay, prebuilt helper binaries,
  kernel modules and firmware.

Package versions below come from Buildroot 2025.02.9 unless a specific
version is noted. Buildroot also pulls in their runtime build dependencies
(shared libraries, helper data and host-only build tools); the tables below
list the user-visible target packages and key runtime libraries.

## At a glance

| Item | Choice |
| --- | --- |
| Target architecture | RV32 `ilp32d` (rv32imfdc no-A userland; hard-float ABI) |
| C library | musl (patched primed LR/SC `a_cas`; no-A toolchain) |
| Init | BusyBox init with SysV-style `/etc/init.d` scripts |
| Default shell | Bash (`/bin/bash`; `/etc/passwd` root shell set to bash) |
| Root login | Username `root`; passwordless serial console by default (`BR2_TARGET_GENERIC_ROOT_PASSWD=""`, press Enter); **no default SSH password and no SSH authorized key shipped** |
| Boot DHCP | `eth0` via Buildroot `BR2_SYSTEM_DHCP="eth0"` |
| Rootfs image | 2 GiB ext4, 1 KiB blocks, no 64bit feature; p2 auto-expands on first boot |
| Package manager | None on target (Buildroot-generated image; no apt/opkg) |

## Base system, runtime and support libraries

| Package / component | Purpose / notes |
| --- | --- |
| **BusyBox** | Base userland applets and init; default Buildroot BusyBox config |
| **Bash** | Default shell and login shell |
| **musl libc** | C library, with `0001-riscv32-prime-ae350-lrsc.patch` for the A25 LR/SC workaround |
| **libatomic** | GCC runtime atomic library, patched for AE350 software-lock/plain load-store fallbacks |
| **libgcc / libstdc++** | Static/shared runtimes built no-A (no hardware LR/SC or AMO instructions) |
| **skeleton / init scripts / urandom scripts** | Buildroot base filesystem, `/etc/init.d` framework and entropy init |
| **ifupdown scripts / DHCP** | Buildroot networking scripts with DHCP configured on `eth0` |
| **getty (console)** | Serial console login on the selected console port |
| **coreutils** | GNU core utilities (`ls`, `cp`, `mv`, `cat`, `dd`, etc.) |
| **util-linux** | Selected util-linux programs, including `last`, `rfkill`, `utmpdump`, and util-linux binaries |
| **getent** | Name-service lookup utility |
| **kmod / kmod tools** | `modprobe`, `insmod`, `rmmod`, `lsmod`, `modinfo` |
| **readline / ncurses / expat / zlib / popt / libnl / libevent** | Runtime libraries used by shells, editors, tools and networking packages |
| **ca-certificates** | CA trust bundle for HTTPS/TLS tools |
| **OpenSSL / libopenssl** | TLS/crypto library and `openssl` command-line tool |
| **libcurl / curl** | HTTP(S)/FTP client and library (OpenSSL backend) |
| **neofetch** | System information banner tool (with AE350 config) |
| **fastfetch (custom)** | Static fastfetch build (system information tool; custom package, upstream source pinned to commit `17bb3fd2…`) |

## Editors, file tools, archives and system monitors

| Package | Purpose / notes |
| --- | --- |
| **nano** | Small terminal editor |
| **vim** | Vim editor (with runtime files) |
| **less** | Pager |
| **tree** | Directory tree viewer |
| **file** | File type identification |
| **jq** | JSON command-line processor |
| **bc** | Arbitrary-precision calculator |
| **time** | Command timing utility |
| **ncdu** | Disk usage analyzer |
| **htop** | Interactive process viewer |
| **procps-ng** | Process/system utilities (`ps`, `top`, `free`, etc.) |
| **psmisc** | Process utilities (`killall`, `pstree`, `fuser`, etc.) |
| **lsof** | Open file/process inspector |
| **screen** | Terminal multiplexer |
| **tmux** | Terminal multiplexer |
| **tar / gzip / bzip2 / xz / zstd / brotli** | Archive and compression tools |
| **p7zip-full (custom, 17.05)** | Full `7z` binary with `7z.so` and `Codecs/Rar.so`; wrapper `/usr/bin/7z` invokes `/usr/libexec/p7zip/7z`; links the `ae350-sync` primed shim |

## Networking, remote access and diagnostics

| Package | Purpose / notes |
| --- | --- |
| **Dropbear (server + client)** | Lightweight SSH server/client; server defaults `/etc/default/dropbear` to `-s -g` (password logins disabled; key-only). No authorized key is shipped, so add your own key to use SSH. |
| **wget** | HTTP/FTP downloader |
| **rsync** | Remote/local file synchronization |
| **socat** | Socket/pipe relay tool |
| **netcat** | TCP/UDP network utility |
| **tcpdump + libpcap** | Packet capture and library |
| **iproute2** | `ip`, routing and network configuration tools |
| **ethtool** | Ethernet PHY/link diagnostics |
| **iperf / iperf3** | Network throughput test tools |
| **lrzsz** | Target-side ZMODEM tools (`rz`/`sz`), built with the musl `SA_RESTART`/alarm patch |
| **i2c-tools** | I2C bus utilities (`i2cdetect`, `i2cget`, `i2cset`, etc.) |
| **pciutils** | PCI bus utilities (`lspci`) |

Note: the current Linux `eth0` driver is PIO-only with **no DMA** and low
throughput; see [status.md](status.md) and
[performance-history.md](performance-history.md).

## Wi-Fi packages (present but experimental, default-off)

Wi-Fi is **not officially integrated or validated**; these packages exist
for future work and are disabled by default. See
[status.md](status.md) for the hardware/SDIO limitations. For experimental
use, the hardware setup requires a **PMOD-to-SDCard adapter** (or any module
compatible with the Digilent PMOD standard) on PMOD0 plus an **SDIO Wi-Fi
module** (not USB); Sipeed's Taobao and AliExpress stores sell both the
PMOD-to-SDCard adapter and SDIO Wi-Fi modules. The currently
project-compatible module is the **RTL8723BS**; theoretically any SDIO Wi-Fi
module can be used, but other modules require manually porting the
driver/firmware.

| Package / component | Purpose / notes |
| --- | --- |
| **iw** | nl80211 wireless configuration tool |
| **wpa_supplicant** | Built with nl80211, CLI, `ctrl_interface`, passphrase and WPA3 support; no default network block or autostart; `/etc/wpa_supplicant.conf` is a disabled template |
| **wireless-regdb** | Wireless regulatory database |
| **linux-firmware (RTL 87xx / RTW88 subsets)** | Realtek Wi-Fi firmware selections |
| **rtw88 kernel modules** | `rtw88_core.ko`, `rtw88_sdio.ko`, `rtw88_8723x.ko`, `rtw88_8723d.ko`, `rtw88_8723ds.ko` (overlay, Linux 6.14.5) |
| **rtl8723bs kernel module** | `r8723bs.ko` (overlay, Linux 6.14.5) |
| **Wi-Fi firmware files (overlay)** | `rtl8723bs_nic.bin` (RTL8723BS), `regulatory.db`, `regulatory.db.p7s`; `linux-firmware` provides the RTW88 firmware |
| **Default-off controls** | `/etc/modprobe.d/ae350-wifi-default-off.conf` blacklists `r8723bs` and `rtw88_8723ds` from autoload; `S10wifi-rfkill-off` runs `rfkill block all` at boot; no `wlan0` auto-configuration |

## Development and debugging tools

| Package / component | Purpose / notes |
| --- | --- |
| **gcc-target (custom, 13.4.0)** | On-target `gcc`/`g++` (C and C++) plus target binutils, headers and development libraries. Built as a cross-native compiler; target code is compiled no-A (`rv32imfdc_zicsr_zifencei`) and links no-A static libstdc++. |
| **binutils (target)** | `as`, `ld`, `ar`, `ranlib`, `nm`, `objcopy`, `objdump`, `readelf`, `strip`, etc. (2.43.1 toolchain) |
| **GNU make** | On-target `make` |
| **pkgconf** | On-target `pkg-config` |
| **gdb (15.2, TUI)** | On-target debugger with TUI support |
| **git** | Version control (with `git-daemon` symlink) |
| **Python 3** | Python interpreter with `ssl`, `bz2`, `xz`, `zlib`, `readline`, `curses`, `pyexpat`/`unicodedata` modules and `.pyc` generation; `/usr/bin/python` symlink to `python3` |
| **GMP / MPFR / MPC** | GCC/toolchain runtime dependencies |
| **ae350-sync (custom, 1.0)** | Local `libae350_sync.a` primed LR/SC `__sync_*`/`__atomic_*` compatibility shim for packages that need 4-byte atomics on the no-A userland (`fio-ae350`, `p7zip-full`); not a software-CAS implementation |

## Benchmarks and stress tools

| Package | Purpose / notes |
| --- | --- |
| **CoreMark** | CPU benchmark |
| **Dhrystone** | Integer benchmark |
| **stress-ng** | System stress tester |
| **memtester** | Memory integrity/soak tester |
| **fio-ae350 (custom, 3.38)** | fio built with the AE350 primed LR/SC shim (instead of libatomic software locks) for storage/IO benchmarking; HTTP/libnfs/SHM disabled |
| **iperf / iperf3** | Network throughput benchmarks |
| **ncdu / fastfetch / neofetch** | System inspection helpers listed above |

## Overlay additions (files/scripts/services in the image)

These are installed by `buildroot/overlay/` and the board overlay, not as
separate Buildroot package recipes:

| Path / item | Purpose |
| --- | --- |
| `/usr/sbin/ae350-fan-apply`, `/etc/ae350-fan.conf`, `/etc/init.d/S20ae350-fan` | ADT7475/compatible fan policy and automatic polarity handling |
| `/usr/sbin/ae350-expand-rootfs-gpt`, `/etc/init.d/S21ae350-expand-rootfs-gpt` | First-boot GPT rootfs p2 auto-expansion (validates GPT/p1, grows p2, resizes ext4, may request one reboot) |
| `/usr/lib/ae350-expand/bin/partx`, `/usr/lib/ae350-expand/bin/resize2fs` | Bundled helper binaries used by the GPT expander |
| `/etc/init.d/S00utmp`, `/etc/init.d/S01loopback` | Base init scripts for utmp and loopback |
| `/etc/init.d/S10wifi-rfkill-off`, `/etc/modprobe.d/ae350-wifi-default-off.conf` | Default-off Wi-Fi controls (rfkill block + module blacklist) |
| `/etc/wpa_supplicant.conf` | Disabled/empty Wi-Fi template (no network blocks, no autostart) |
| `/etc/profile.d/locale.sh` | Exports `LANG=C.UTF-8` |
| `/etc/issue`, `/etc/motd` | Login issue/banner |
| `/root/.config/fastfetch/config.jsonc`, `/root/.config/neofetch/config.conf` | System-information tool configs |
| `/lib/modules/6.14.5/` + firmware | Wi-Fi modules/metadata and `rtl8723bs_nic.bin`, `regulatory.db`/`.p7s` (see Wi-Fi section) |

## Embedded initramfs (separate from the rootfs)

The SD boot chain also uses a small **embedded initramfs** built from
`linux/initramfs/` (`initramfs.spec.in`): BusyBox, Bash, musl libc,
readline/history/ncurses shared libraries and a diagnostic `/init`. On the
release path, the external `initrd.gz` on p1 runs `/init`, mounts
`/dev/mmcblk0p2` ext4 and `switch_root`s to the real rootfs. This tiny
initramfs is separate from the Buildroot package list above.

## Packages intentionally not included

- No glibc, systemd, NetworkManager, apt/opkg package manager or desktop
  environment.
- No default root password, no SSH `authorized_keys` or host private keys.
- No Wi-Fi network setup or auto-association.
- No Ethernet DMA/NAPI driver in this release.
- No SATA/NVMe/AHCI stack or boot tools, and no USB host stack.
- No flash-write tools for Flash A/B; Flash A is exposed to Linux as
  read-only XIP MTD windows.

## Inspecting or updating the package list

The authoritative selection is the resolved Buildroot `.config`. After
running the configuration stage of `buildroot/build.sh`, you can list
enabled packages (raw Buildroot symbols, including architecture/support
symbols) with:

```bash
grep -E '^BR2_PACKAGE_.*=y$' out/rootfs/.config | sort
```

To change the rootfs contents, edit the appropriate external tree,
`buildroot/fragments/*.fragment`, or `buildroot/overlay/`, rebuild with
`./buildroot/build.sh`, and update this document. Remember that overlay
kernel modules are matched to Linux **6.14.5**; refresh them when changing
the kernel version.
