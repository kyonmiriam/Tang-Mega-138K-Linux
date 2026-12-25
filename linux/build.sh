#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
# Build Linux 6.14.5 with the AE350 patch series, config, DTBs and embedded
# initramfs from this package.
#
# Submodule (default) or override:
#   LINUX_SRC   default: <package>/upstream/linux (v6.14.5 submodule)
# Optional:
#   CROSS_COMPILE  default: riscv32-linux-
#   JOBS           default: nproc
#   OUT            default: <package>/out/linux
#   KBUILD_BUILD_VERSION  default: 143
set -euo pipefail

PKG="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LINUX_SRC="${LINUX_SRC:-$PKG/upstream/linux}"
OUT="${OUT:-$PKG/out/linux}"
LINUX_SRC="$(realpath -m "$LINUX_SRC")"
OUT="$(realpath -m "$OUT")"
CROSS_COMPILE="${CROSS_COMPILE:-riscv32-linux-}"
JOBS="${JOBS:-$(nproc)}"
PATCH="$PKG/linux/patches/0001-gowin-ae350-linux-6.14.5.patch"
CFG="$PKG/linux/config/config-6.14.5-ae350"
SPEC_IN="$PKG/linux/initramfs/initramfs.spec.in"

[ -f "$LINUX_SRC/Makefile" ] || { echo "LINUX_SRC is not a Linux source tree: $LINUX_SRC" >&2; exit 2; }
[ -f "$PATCH" ] || { echo "missing patch: $PATCH" >&2; exit 2; }
command -v "${CROSS_COMPILE}gcc" >/dev/null 2>&1 || {
	echo "cross compiler not found: ${CROSS_COMPILE}gcc" >&2; exit 2;
}

rm -rf "$OUT"
mkdir -p "$OUT/artifacts"
cp -a "$LINUX_SRC" "$OUT/src"
rm -rf "$OUT/src/.git"
patch -p1 --batch -d "$OUT/src" < "$PATCH"

cp "$CFG" "$OUT/src/.config"
sed "s|@PACKAGE_ROOT@|$PKG|g" "$SPEC_IN" > "$OUT/initramfs.spec"
"$OUT/src/scripts/config" --file "$OUT/src/.config" --set-str INITRAMFS_SOURCE "$OUT/initramfs.spec"
"$OUT/src/scripts/config" --file "$OUT/src/.config" --set-val INITRAMFS_ROOT_UID 0
"$OUT/src/scripts/config" --file "$OUT/src/.config" --set-val INITRAMFS_ROOT_GID 0

export ARCH=riscv
export CROSS_COMPILE
export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-build}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-ae350}"
export KBUILD_BUILD_VERSION="${KBUILD_BUILD_VERSION:-143}"

make -C "$OUT/src" olddefconfig > "$OUT/olddefconfig.log" 2>&1
make -C "$OUT/src" -j"$JOBS" Image Image.gz > "$OUT/build.log" 2>&1

cp "$OUT/src/arch/riscv/boot/Image" "$OUT/artifacts/Image"
cp "$OUT/src/arch/riscv/boot/Image.gz" "$OUT/artifacts/Image.gz"
cp "$OUT/src/.config" "$OUT/artifacts/config"
cp "$OUT/src/vmlinux" "$OUT/artifacts/vmlinux" 2>/dev/null || true
cp "$OUT/src/System.map" "$OUT/artifacts/System.map" 2>/dev/null || true

compile_dtb() {
	local dts="$1"
	local base
	base="$(basename "$dts" .dts)"
	(
		cd "$OUT/src"
		cpp -nostdinc -I include -I arch/riscv/boot/dts \
			-undef -D__DTS__ -x assembler-with-cpp \
			"arch/riscv/boot/dts/gowin/$dts" \
			-o "$OUT/$base.pre.dts.pp"
		scripts/dtc/dtc -I dts -O dtb -o "$OUT/artifacts/$base.dtb" \
			"$OUT/$base.pre.dts.pp" > "$OUT/build-$base.log" 2>&1
	)
}

compile_dtb ae350.dts
compile_dtb ae350-sd-dmac.dts
compile_dtb ae350-sd-dmac-25mhz.dts

# Local DTB gates when python3 is available; dtc is taken from the build tree
# or PATH.
DTC="${DTC:-$OUT/src/scripts/dtc/dtc}" python3 "$PKG/tools/dtb_sd_dmac_require.py" \
	--dtb "$OUT/artifacts/ae350-sd-dmac.dtb" --mode hard
DTC="${DTC:-$OUT/src/scripts/dtc/dtc}" python3 "$PKG/tools/dtb_ws2812_require.py" \
	--dtb "$OUT/artifacts/ae350-sd-dmac.dtb"
DTC="${DTC:-$OUT/src/scripts/dtc/dtc}" python3 "$PKG/tools/dtb_rxv_require.py" \
	--dtb "$OUT/artifacts/ae350-sd-dmac.dtb"
DTC="${DTC:-$OUT/src/scripts/dtc/dtc}" python3 "$PKG/tools/dtb_eth_require.py" \
	--dtb "$OUT/artifacts/ae350-sd-dmac.dtb"
DTC="${DTC:-$OUT/src/scripts/dtc/dtc}" python3 "$PKG/tools/dtb_l2off_require.py" \
	--dtb "$OUT/artifacts/ae350-sd-dmac.dtb"

echo "LINUX_BUILD_DONE:"
stat -c '%s %n' "$OUT/artifacts/Image" "$OUT/artifacts/Image.gz" \
	"$OUT/artifacts/ae350.dtb" "$OUT/artifacts/ae350-sd-dmac.dtb" \
	"$OUT/artifacts/ae350-sd-dmac-25mhz.dtb"
sha256sum "$OUT/artifacts/Image" "$OUT/artifacts/Image.gz" \
	"$OUT/artifacts/ae350.dtb" "$OUT/artifacts/ae350-sd-dmac.dtb" \
	"$OUT/artifacts/ae350-sd-dmac-25mhz.dtb"
