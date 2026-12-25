[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# AE350 ilp32d musl external tree (primed-LR/SC)

Buildroot 2025.02.9 external tree for the **riscv32 ilp32d musl** toolchain
and rootfs rebuild. The upstream `litex_vexriscv` external tree used together
with this package lives in the `upstream/linux-on-litex-vexriscv` submodule
(`buildroot/` subtree, PR #463 branch `feat/gowin-ae350-linux`, commit
`889016988ac5bfc50219984e4a28c182b4dd286c`).

## Build

Buildroot 2025.02.9 is the `upstream/buildroot` submodule. Example:

```sh
PKG=/path/to/Tang-Mega-138K-Linux
EXT="$PKG/buildroot/external/ae350-ilp32d:$PKG/upstream/linux-on-litex-vexriscv/buildroot:$PKG/buildroot/external/ae350-packages"
HOSTCC=/usr/bin/gcc-15 HOSTCXX=/usr/bin/g++-15 \
make -C "$PKG/upstream/buildroot" BR2_EXTERNAL="$EXT" O="$PKG/out/rootfs" ae350_ilp32d_defconfig
HOSTCC=/usr/bin/gcc-15 HOSTCXX=/usr/bin/g++-15 \
make -C "$PKG/upstream/buildroot" BR2_EXTERNAL="$EXT" O="$PKG/out/rootfs" -j"$(nproc)" toolchain
HOSTCC=/usr/bin/gcc-15 HOSTCXX=/usr/bin/g++-15 \
make -C "$PKG/upstream/buildroot" BR2_EXTERNAL="$EXT" O="$PKG/out/rootfs" -j"$(nproc)"
```

`buildroot/build.sh` wraps this flow and applies the config fragments and overlay.
Use `gcc-15`/`g++-15`; the host default GCC 16 can fail in GCC 13.4's libcody
(`char8_t`/C++20) on some distributions.

## Local patches carried in this tree

- `patches/musl/0001-riscv32-prime-ae350-lrsc.patch` — sanctioned
  primed-LR/SC musl `a_cas` patch.
- `patches/gcc/0001-libatomic-software-lock-path.patch`,
  `0002-libatomic-flag-software.patch` — no-A libatomic fallbacks.
- `patches/lrzsz/0001-zreadline-use-sigaction-without-SA_RESTART.patch` —
  use `sigaction(sa_flags=0)` for zmodem alarm timeout under musl.
- `patches/m4/0001-gnulib-skip-N3322-glibc-c23-collision.patch` — host
  build compatibility (glibc 2.44 C23 `_Generic` macros).

## A25 atomic/cache precautions

- The target ISA is **rv32imfdc_zicsr_zifencei** (no A): `BR2_RISCV_ISA_RVA`
  is not set, so every target package is compiled without hardware atomics.
- musl's `a_cas` keeps the load/read barrier and `lr.w`/`sc.w` sequence and
  enables A only around it (OpenSBI reservation priming + PR #463).
- The software-CAS musl variant is not shipped here and MUST NOT be selected.
- `patches/gcc/0001-libatomic-software-lock-path.patch` forces libatomic's
  POSIX-lock fallback for every size; `0002` removes the remaining `amoor.w`
  from `atomic_flag_*`.
- Target `gcc`/`g++`, gdb, make and pkgconf use the same no-A target ISA;
  single-hart only.

## Rootfs pins

- BusyBox, dropbear (key-only via `/etc/default/dropbear -s -g`), neofetch.
- No default root password or SSH authorized key is shipped. Set
  `BR2_TARGET_GENERIC_ROOT_PASSWD` in your local configuration and add your
  own `authorized_keys` in a local overlay for authenticated use. With an
  empty password the serial console root login is passwordless.
- `/etc/motd` is the 20-line `Linux`/`ON`/`AE350` art with `=`×56 borders and
  the exact `32-bit RISC-V Linux running on AE350 SOC platform.` line;
  `/etc/issue` is `Linux on AE350`.
- neofetch Host `Gowin RISC-V AE350 SOC Platform`, CPU
  `AndesCore(TM) A25 (1) @ 800 MHz`.
- The external `gcc-target` package provides on-target `gcc`/`g++`
  (`cc1`/`cc1plus`), binutils, make, pkg-config and gdb 15.2; libstdc++ is
  the no-A cross-toolchain runtime/static library.
