#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
# Build the AE350 Buildroot 2025.02.9 rootfs (riscv32 ilp32d musl,
# primed-LR/SC) with the packaged external trees, fragments and overlay.
#
# Submodule (default) or override:
#   BUILDROOT_DIR default: <package>/upstream/buildroot (2025.02.9 submodule)
# Optional:
#   BR2_DL_DIR     download cache directory
#   HOSTCC/HOSTCXX default: gcc-15 / g++-15 if available
#   JOBS           default: nproc
#   OUT            default: <package>/out/rootfs
set -euo pipefail

PKG="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILDROOT_DIR="${BUILDROOT_DIR:-$PKG/upstream/buildroot}"
OUT="${OUT:-$PKG/out/rootfs}"
BUILDROOT_DIR="$(realpath -m "$BUILDROOT_DIR")"
OUT="$(realpath -m "$OUT")"
JOBS="${JOBS:-$(nproc)}"
HOSTCC="${HOSTCC:-gcc-15}"
HOSTCXX="${HOSTCXX:-g++-15}"
EXT="$PKG/buildroot/external/ae350-ilp32d:$PKG/upstream/linux-on-litex-vexriscv/buildroot:$PKG/buildroot/external/ae350-packages"

[ -f "$BUILDROOT_DIR/Makefile" ] || { echo "BUILDROOT_DIR invalid: $BUILDROOT_DIR" >&2; exit 2; }
rm -rf "$OUT"
mkdir -p "$OUT"
export BR2_EXTERNAL="$EXT"
export HOSTCC HOSTCXX
if [ -n "${BR2_DL_DIR:-}" ]; then
	BR2_DL_DIR="$(realpath -m "$BR2_DL_DIR")"
	export BR2_DL_DIR
fi

make -C "$BUILDROOT_DIR" BR2_EXTERNAL="$EXT" O="$OUT" ae350_ilp32d_defconfig > "$OUT/defconfig.log" 2>&1
# Resolve package-local overlay/post-build paths in the fragment.
sed "s|@PACKAGE_ROOT@|$PKG|g" "$PKG/buildroot/fragments/r106a.fragment" > "$OUT/r106a.fragment"
cp "$PKG/buildroot/fragments/r110.fragment" "$OUT/r110.fragment"
python3 "$PKG/buildroot/apply_buildroot_config.py" "$OUT/.config" "$OUT/r106a.fragment"
python3 "$PKG/buildroot/apply_buildroot_config.py" "$OUT/.config" "$OUT/r110.fragment"
make -C "$BUILDROOT_DIR" BR2_EXTERNAL="$EXT" O="$OUT" olddefconfig > "$OUT/olddefconfig.log" 2>&1
make -C "$BUILDROOT_DIR" BR2_EXTERNAL="$EXT" O="$OUT" -j"$JOBS" > "$OUT/build.log" 2>&1

echo "ROOTFS_BUILD_DONE:"
stat -c '%s %n' "$OUT/images/rootfs.ext2" "$OUT/images/rootfs.cpio.gz" 2>/dev/null || true
sha256sum "$OUT/images/rootfs.ext2" 2>/dev/null || true
