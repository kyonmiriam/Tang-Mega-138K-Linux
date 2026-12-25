[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Host build environment preparation

This guide prepares a host machine to build the Tang-Mega-138K-Linux
software stack. It covers the validated Linux setup and best-effort
cross-build setups for macOS (Homebrew) and Windows (MinGW/MSYS2).

The software build needs **no Andes RDS, no GOWIN GMD, and no GOWIN
IDE/FPGA tool**: it is entirely based on open-source tools, and the hardware
bitstream comes from the hardware companion repository. The validated builds
and most CI-style workflows use an **x86_64 Linux host**; macOS and Windows
instructions are provided for cross-building, but see the caveats in each
section (in particular, upstream Buildroot officially targets Linux).

## 1. Common requirements

All hosts need a POSIX-style shell environment with:

- `git`, `make` (GNU make), `patch`, `diff`, `tar`, `gzip`, `bzip2`,
  `sha256sum` or compatible tools;
- `python3` (used by `tools/`, `buildroot/`, and `sd-image/` scripts);
- a RISC-V cross compiler for kernel/U-Boot/OpenSBI (see per-host sections);
- optional Buildroot download cache via `BR2_DL_DIR`;
- for the SD image builder: FAT and GPT/ext4 tools (`mkfs.fat`, `fsck.fat`,
  `mcopy`, `mmd`, `sgdisk`, `sfdisk`, `e2fsck`).

Clone the repository and initialize the submodules first:

```bash
git clone <repository-url> Tang-Mega-138K-Linux
cd Tang-Mega-138K-Linux
git submodule update --init --recursive --depth 1
```

On Windows/MSYS2, make sure Git does not convert patch/script line endings
to CRLF before cloning:

```bash
git config --global core.autocrlf false
```

Common build variables (all have defaults in the scripts):

| Variable | Purpose | Default |
| --- | --- | --- |
| `CROSS_COMPILE` | RISC-V cross prefix (`<prefix>gcc` must exist) | `riscv32-linux-` |
| `LINUX_SRC` | kernel source tree | `upstream/linux` |
| `UBOOT_SRC` | U-Boot source tree | `upstream/u-boot` |
| `OPENSBI_SRC` | OpenSBI source tree | `upstream/opensbi` |
| `BUILDROOT_DIR` | Buildroot source tree | `upstream/buildroot` |
| `HOSTCC`/`HOSTCXX` | Buildroot host compiler | `gcc-15`/`g++-15` if present |
| `BR2_DL_DIR` | Buildroot download cache (optional) | Buildroot default |
| `OUT` | per-script output directory | `out/<component>` |
| `JOBS` | parallel make jobs | `nproc` |
| `DTC` | `dtc` used by DTB gates (optional) | kernel tree `dtc` or `PATH` |
| `SOURCE_DATE_EPOCH` | optional reproducible timestamp | script default |

See [build.md](build.md) for the actual build steps and outputs.

## 2. Linux x86_64 (validated host)

The packaged prebuilt artifacts and build recipes were validated on x86_64
Linux with the Bootlin `riscv32-ilp32d--glibc--stable-2026.08-1` toolchain
(GCC 15.3.0). Other modern x86_64 Linux distributions should work if the
required tools are available.

### Host packages

Install the usual GNU build prerequisites. On Debian/Ubuntu, an example:

```bash
sudo apt-get update
sudo apt-get install -y \
  build-essential git make gcc g++ gcc-15 g++-15 \
  flex bison bc libssl-dev libelf-dev libncurses-dev \
  python3 python3-pip wget curl rsync unzip zip cpio \
  perl file diffutils which patch tar gzip bzip2 xz-utils zstd \
  dosfstools mtools gdisk util-linux e2fsprogs \
  autoconf automake libtool pkg-config
# optional: guestfish (libguestfs-tools) for buildroot/apply_overlay.sh
```

For Fedora/openSUSE/Arch and the exact mandatory Buildroot host package
list, see the Buildroot user manual "System requirements" section:
<https://buildroot.org/downloads/manual/manual.html> (the in-tree manual is
also at `upstream/buildroot/docs/manual/manual.adoc`). The Linux kernel host
requirements are documented in `upstream/linux/Documentation/process/changes.rst`
(online: <https://docs.kernel.org/process/changes.html>).

`HOSTCC`/`HOSTCXX`: on newer distributions with host GCC 16, the target
GCC 13.4 Buildroot build can fail in libcody; install GCC 15 and let the
scripts use it (defaults `HOSTCC=gcc-15`, `HOSTCXX=g++-15`). If your
distribution does not provide `gcc-15`/`g++-15`, install an available host
GCC 14/15 and export `HOSTCC`/`HOSTCXX` to the matching binaries.

### RISC-V cross compiler

Download the validated Bootlin toolchain (x86_64 Linux build) from
<https://toolchains.bootlin.com/> and unpack it under a directory of your
choice, for example:

```bash
mkdir -p "$HOME/tools"
tar -xf /path/to/riscv32-ilp32d--glibc--stable-2026.08-1.tar.xz -C "$HOME/tools"
export PATH="$HOME/tools/riscv32-ilp32d--glibc--stable-2026.08-1/bin:$PATH"
riscv32-linux-gcc --version
```

The scripts default to `CROSS_COMPILE=riscv32-linux-`; if your compiler has a
different prefix, export the matching `CROSS_COMPILE=<prefix>` for each
build (for example `riscv32-unknown-linux-gnu-`). The standard RISC-V GNU
toolchain README is at <https://github.com/riscv-collab/riscv-gnu-toolchain>.

The Buildroot rootfs builds its own `riscv32-buildroot-linux-musl` target
toolchain; the cross compiler above is used for Linux, U-Boot and OpenSBI.

### SD image tools

Verify:

```bash
for t in mkfs.fat fsck.fat mcopy mmd sgdisk sfdisk e2fsck; do command -v "$t" || echo "missing $t"; done
realpath -m .   # GNU coreutils required by the build scripts
```

`guestfish` (libguestfs) is only needed for the convenience path
`buildroot/apply_overlay.sh`; `buildroot/build.sh` applies the overlay
directly without it.

## 3. macOS with Homebrew (best-effort cross-build host)

macOS does not ship GNU coreutils/GNU make/GNU sed by default, and default
APFS volumes are usually case-insensitive. The upstream Buildroot manual
states that Buildroot is designed for Linux and requires a case-sensitive
filesystem; for a guaranteed full Buildroot/SD image build, use a Linux
container or VM (for example Docker/Colima, OrbStack, Lima, or UTM). The
steps below allow native macOS builds where possible, including kernel,
U-Boot and OpenSBI.

### Install Homebrew and command-line tools

Install Xcode Command Line Tools and Homebrew (<https://brew.sh/>):

```bash
xcode-select --install
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

Install the GNU/userland packages:

```bash
brew install \
  coreutils findutils grep gnu-sed gawk make \
  python@3 git wget curl rsync unzip zip xz zstd bzip2 gzip \
  file bc flex bison pkgconf openssl@3 \
  autoconf automake libtool dtc \
  dosfstools mtools gptfdisk e2fsprogs util-linux
# GNU host compiler (needed by Buildroot host tools):
brew install gcc
```

Homebrew installs GNU coreutils tools with `g`-prefixed names and exposes
unprefixed `gnubin` directories. Prepend them so the build scripts use GNU
`realpath -m`, GNU `sed`, GNU grep/findutils, etc.:

```bash
export PATH="$(brew --prefix coreutils)/libexec/gnubin:\
$(brew --prefix findutils)/libexec/gnubin:\
$(brew --prefix grep)/libexec/gnubin:\
$(brew --prefix gnu-sed)/libexec/gnubin:\
$(brew --prefix gawk)/libexec/gnubin:$PATH"
```

Homebrew's GNU make is usually installed as `gmake`; ensure that the bare
command `make` resolves to GNU make (for example create a small user-bin
directory containing a `make` symlink/wrapper pointing to
`$(brew --prefix make)/bin/gmake` and prepend it to `PATH`). Verify:

```bash
make --version     # should say GNU Make
realpath -m .      # GNU coreutils
sed --version      # GNU sed
```

Set `HOSTCC`/`HOSTCXX` to the installed GNU GCC version if the Homebrew
formula is version-suffixed, for example:

```bash
export HOSTCC="$(brew --prefix gcc)/bin/gcc-15"     # adjust to installed version
export HOSTCXX="$(brew --prefix gcc)/bin/g++-15"
```

### RISC-V cross compiler options on macOS

1. **Recommended for reproducibility: Linux container/VM.** Use a case-sensitive
   Linux environment (Docker/Colima/UTM/Lima) and follow the Linux section;
   the validated Bootlin toolchain is an x86_64 Linux binary (on Apple
   Silicon use x86_64 emulation or an equivalent arm64 cross-toolchain).
2. **Native Homebrew RISC-V GNU toolchain tap:** the community tap
   <https://github.com/riscv-software-src/homebrew-riscv> provides
   `riscv64-unknown-elf-*` tools with multilib support for 32-bit targets:

   ```bash
   brew tap riscv-software-src/riscv
   brew install riscv-tools
   riscv64-unknown-elf-gcc --print-multi-lib | grep -i rv32
   ```

   There is no separate `riscv32-unknown-elf-*` binary; use the
   `riscv64-unknown-elf-*` prefix with `-march=rv32... -mabi=ilp32d` and set
   `CROSS_COMPILE=riscv64-unknown-elf-` for the kernel/U-Boot/OpenSBI build
   scripts after verifying that your installed toolchain supports the RV32
   `imafdc`/`ilp32d` multilib. This is a **best-effort** native toolchain
   (bare-metal Newlib toolchain, not the validated Bootlin glibc toolchain).
   If you prefer building the toolchain yourself, see the official
   instructions at <https://github.com/riscv-collab/riscv-gnu-toolchain>
   (use a case-sensitive APFS volume and `--enable-multilib` or an
   `rv32`/`ilp32d`-specific build).

macOS notes:

- Use a **case-sensitive APFS volume** for the kernel/Buildroot tree if you
  build natively; use a short path without spaces.
- `guestfish` is not normally available on macOS; use a Linux VM/container
  or run `buildroot/build.sh` in Linux for full overlay-based image work.
- SD image assembly tools: Homebrew `mtools` provides `mcopy`/`mmd`,
  `dosfstools` provides `mkfs.fat`/`fsck.fat`, `gptfdisk` provides `sgdisk`,
  `e2fsprogs` provides `e2fsck`, and `util-linux` provides `sfdisk` (it may
  be keg-only; add its `sbin`/`bin` directory to `PATH` if needed).
  `guestfish` is optional and Linux-preferred.
- The Buildroot manual and its `support/misc/Vagrantfile` are useful
  references for a reproducible Linux VM: <https://buildroot.org/downloads/manual/manual.html>.

## 4. Windows with MinGW / MSYS2 (best-effort cross-build host)

Upstream Buildroot targets Linux and expects POSIX/GNU tools, a
case-sensitive filesystem and symlink support. For a reliable full build on
Windows, **WSL2 (Ubuntu or another Linux distribution)** is strongly
recommended: open a WSL shell, clone the repository inside the Linux
filesystem (not on a Windows drive), and follow the Linux section above.
See the Microsoft WSL documentation: <https://learn.microsoft.com/windows/wsl/>
and the Buildroot manual: <https://buildroot.org/downloads/manual/manual.html>.

If you want a native Windows/MinGW environment, use **MSYS2**:
<https://www.msys2.org/> (installation guide:
<https://www.msys2.org/docs/install/>). MSYS2 provides POSIX tools
(`/usr/bin`) plus MinGW-w64/UCRT64 packages (`/ucrt64/bin`).

1. Install MSYS2, run `pacman -Syu` until fully updated, then install the
   host tools (run in the **MSYS2 MSYS** or **UCRT64** shell):

   ```bash
   pacman -S --needed \
     base-devel git make patch python python-pip \
     tar gzip bzip2 xz zstd unzip zip rsync wget curl \
     diffutils file bc perl cpio flex bison pkgconf \
     autoconf automake libtool coreutils
   ```

   `base-devel` includes an MSYS2 host `gcc`/`g++` for host tools. Set the
   Buildroot host compiler explicitly if `gcc-15` is not installed:

   ```bash
   export HOSTCC=gcc HOSTCXX=g++
   ```

   Check `make --version`, `realpath -m .`, `sed --version` and
   `python3 --version`.

2. Install the RISC-V bare-metal cross-toolchain from the MSYS2 UCRT64
   repository:

   ```bash
   pacman -S --needed mingw-w64-ucrt-x86_64-riscv64-unknown-elf-toolchain
   export PATH="/ucrt64/bin:$PATH"
   riscv64-unknown-elf-gcc --version
   riscv64-unknown-elf-gcc --print-multi-lib
   ```

   Package reference:
   <https://packages.msys2.org/groups/mingw-w64-ucrt-x86_64-riscv64-unknown-elf-toolchain>
   (the legacy MINGW64/msvcrt cross package may not be available; use the
   UCRT64 variant). Use `CROSS_COMPILE=riscv64-unknown-elf-` for kernel /
   U-Boot / OpenSBI only if the installed toolchain's multilib supports the
   required `rv32` `ilp32d` configuration and a small test compile succeeds.
   Otherwise build/use a Linux toolchain in WSL2 or build the RISC-V GNU
   toolchain with MinGW following
   <https://github.com/riscv-collab/riscv-gnu-toolchain>.

3. MSYS2 notes and limitations:

   - Keep the repository on a path with no spaces and short length; set
     `git config --global core.autocrlf false` before cloning.
   - Windows/NTFS is usually case-insensitive, and MSYS2's POSIX emulation
     differs from Linux (symlink/permission/long-path behavior). Buildroot
     and the SD-image scripts are therefore **best effort** natively; if a
     host-tool step fails, run `buildroot/build.sh` and
     `sd-image/build_sd_image.sh` in WSL2 or a Linux VM/container.
   - SD image tools in MSYS2: install `mtools`, `dosfstools`, `gptfdisk`,
     `util-linux`, `e2fsprogs` equivalents from MSYS2 packages and verify
     `mkfs.fat`, `fsck.fat`, `mcopy`, `mmd`, `sgdisk`, `sfdisk`, `e2fsck`.
     `guestfish` is not normally available in MSYS2; use WSL2/Linux for
     `buildroot/apply_overlay.sh`.
   - The Linux kernel/U-Boot/OpenSBI build scripts call GNU `realpath -m`,
     `sed`, `make`, `patch` and `bash`; make sure the MSYS2/MSYS versions of
     these are found before any Windows-native tools.

## 5. Verification checklist

After setting up the host and toolchain:

```bash
# From the repository root
git submodule status
for t in make patch python3 realpath tar gzip; do command -v "$t"; done
"${CROSS_COMPILE:-riscv32-linux-}gcc" --version
make --version
```

Then build the components using [build.md](build.md):

```bash
./opensbi/build.sh dynamic
./uboot/build.sh
./linux/build.sh
./buildroot/build.sh          # Linux host recommended; set HOSTCC/HOSTCXX on macOS/MSYS2
./sd-image/build_sd_image.sh
```

For the buildroot package list and rationale, see
[rootfs-packages.md](rootfs-packages.md).

## References

- Buildroot user manual (system requirements, host packages, out-of-tree
  builds): <https://buildroot.org/downloads/manual/manual.html>
- Linux kernel build requirements:
  `upstream/linux/Documentation/process/changes.rst` /
  <https://docs.kernel.org/process/changes.html>
- U-Boot build documentation: `upstream/u-boot/doc/build/` /
  <https://docs.u-boot.org/>
- RISC-V GNU toolchain: <https://github.com/riscv-collab/riscv-gnu-toolchain>
- Bootlin toolchains: <https://toolchains.bootlin.com/>
- Homebrew: <https://brew.sh/>
- Homebrew RISC-V tap:
  <https://github.com/riscv-software-src/homebrew-riscv>
- MSYS2: <https://www.msys2.org/> and
  <https://www.msys2.org/docs/install/>
- MSYS2 RISC-V UCRT64 toolchain:
  <https://packages.msys2.org/groups/mingw-w64-ucrt-x86_64-riscv64-unknown-elf-toolchain>
- WSL documentation: <https://learn.microsoft.com/windows/wsl/>
