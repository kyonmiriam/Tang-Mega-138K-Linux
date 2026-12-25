#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
# AE350 ilp32d rootfs post-build: content pins and permissions.
set -e

TARGET_DIR="$1"
test -n "$TARGET_DIR" && test -d "$TARGET_DIR" || {
	echo "post_build: missing target dir" >&2
	exit 1
}

require_sha() {
	path="$1"
	want="$2"
	test -f "$TARGET_DIR/$path" || {
		echo "post_build: missing $path" >&2
		exit 1
	}
	got="$(sha256sum "$TARGET_DIR/$path" | cut -d' ' -f1)"
	[ "$got" = "$want" ] || {
		echo "post_build: $path sha256 $got != $want" >&2
		exit 1
	}
}

require_sha etc/issue \
	fedee0e1be2423935fb97f369b03756febb831408aaf5da8a7c936f8128daf70
require_sha etc/motd \
	9bc8f62b58c142c01359968ed7d4f76b44ec6012abebfde082747bc1df027301
require_sha root/.config/neofetch/config.conf \
	60c6a995e4463e9c665b913b6d1703a290cc592939d740da2a5847ba4018696e

chmod 644 "$TARGET_DIR/root/.config/neofetch/config.conf"

# The cross toolchain and all target packages are built with the A
# extension disabled (BR2_RISCV_ISA_RVA is not set).  The only hardware
# LR/SC sequence in the rootfs is the primed musl a_cas patch, which
# enables A only around lr.w/sc.w.  Keep the no-A libgcc_s/libstdc++
# shared runtimes: target g++ and gdb need them, and they carry no
# unprimed hardware atomic instructions.  The final rootfs scan in the
# evidence report verifies this.

# Buildroot's target-finalize removes /usr/include and every *.a on the
# assumption that the target has no compiler.  This rootfs deliberately
# has an on-target C toolchain, so restore the development files from the
# staging sysroot after that removal.
if [ -z "${STAGING_DIR:-}" ] || [ ! -d "$STAGING_DIR/usr/include" ]; then
	echo "post_build: STAGING_DIR/usr/include missing; cannot restore dev files" >&2
	exit 1
fi
mkdir -p "$TARGET_DIR/usr/include" "$TARGET_DIR/usr/lib"
cp -a "$STAGING_DIR/usr/include/." "$TARGET_DIR/usr/include/"

# The cross toolchain keeps the C++ standard headers outside the staging
# sysroot (host/<triplet>/include/c++).  Restore them if the staging copy
# is not present.
cxx_inc="$(dirname "$STAGING_DIR")/include/c++"
if [ -d "$cxx_inc" ] && [ ! -d "$TARGET_DIR/usr/include/c++" ]; then
	mkdir -p "$TARGET_DIR/usr/include"
	cp -a "$cxx_inc" "$TARGET_DIR/usr/include/"
fi
for f in crt1.o crti.o crtn.o Scrt1.o rcrt1.o \
	libc.a libc.so libm.a libpthread.a libdl.a librt.a \
	libutil.a libxnet.a libcrypt.a libresolv.a \
	libatomic.a libatomic.so libatomic.so.1 libatomic.so.1.2.0 \
	libstdc++.a libstdc++fs.a libstdc++exp.a \
	libstdc++.so libstdc++.so.6 libstdc++.so.6.0.32; do
	if [ -e "$STAGING_DIR/usr/lib/$f" ]; then
		cp -dpf "$STAGING_DIR/usr/lib/$f" "$TARGET_DIR/usr/lib/"
	elif [ -e "$STAGING_DIR/lib/$f" ]; then
		cp -dpf "$STAGING_DIR/lib/$f" "$TARGET_DIR/usr/lib/"
	fi
done
ln -sf libatomic.so.1.2.0 "$TARGET_DIR/usr/lib/libatomic.so.1"
ln -sf libatomic.so.1 "$TARGET_DIR/usr/lib/libatomic.so"
gcc_libdir="$TARGET_DIR/usr/lib/gcc/riscv32-buildroot-linux-musl/13.4.0"
for f in libgcc.a libgcov.a; do
	if [ -e "$STAGING_DIR/usr/lib/gcc-target/$f" ]; then
		cp -dpf "$STAGING_DIR/usr/lib/gcc-target/$f" "$gcc_libdir/"
	fi
done

# The g++ driver may be installed as a gcc symlink depending on the GCC
# install layout; make the C++ aliases explicit for the target.
if [ -x "$TARGET_DIR/usr/bin/gcc" ]; then
	[ -e "$TARGET_DIR/usr/bin/g++" ] || \
		ln -sf gcc "$TARGET_DIR/usr/bin/g++"
	ln -sf g++ "$TARGET_DIR/usr/bin/c++"
fi

# No default root password or SSH authorized key is shipped in this tree.
# Set BR2_TARGET_GENERIC_ROOT_PASSWD and add your own key in a local overlay
# for any network-authenticated deployment.
