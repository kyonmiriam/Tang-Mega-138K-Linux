#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
# Build OpenSBI v1.9 with the AE350 patches.
#
# Modes:
#   build.sh dynamic  -> fw_dynamic.bin (loaded from U-Boot FIT, default)
#   build.sh jump     -> fw_jump.bin (legacy fallback loader)
#
# Submodule (default) or override:
#   OPENSBI_SRC default: <package>/upstream/opensbi (v1.9 submodule)
# Optional:
#   CROSS_COMPILE  default: riscv32-linux-
#   JOBS           default: nproc
#   OUT            default: <package>/out/opensbi
set -euo pipefail

PKG="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODE="${1:-dynamic}"
OPENSBI_SRC="${OPENSBI_SRC:-$PKG/upstream/opensbi}"
OUT="${OUT:-$PKG/out/opensbi-$MODE}"
OPENSBI_SRC="$(realpath -m "$OPENSBI_SRC")"
OUT="$(realpath -m "$OUT")"
CROSS_COMPILE="${CROSS_COMPILE:-riscv32-linux-}"

[ -d "$OPENSBI_SRC" ] || { echo "OPENSBI_SRC not found: $OPENSBI_SRC" >&2; exit 2; }
command -v "${CROSS_COMPILE}gcc" >/dev/null 2>&1 || {
	echo "cross compiler not found: ${CROSS_COMPILE}gcc" >&2; exit 2;
}

rm -rf "$OUT"
mkdir -p "$OUT/src"
cp -a "$OPENSBI_SRC/." "$OUT/src/"
rm -rf "$OUT/src/.git"
patch -p1 --batch -d "$OUT/src" < "$PKG/opensbi/patches/0001-gowin-ae350-platform.patch"

export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-1735689600}"
export CROSS_COMPILE

case "$MODE" in
dynamic)
	patch -p1 --batch -d "$OUT/src" < "$PKG/opensbi/patches/0002-gowin-sbi-platform-devices.patch"
	make -C "$OUT/src" O="$OUT/build" \
		PLATFORM=generic PLATFORM_DEFCONFIG=gowin_ae350_sbi_defconfig \
		PLATFORM_RISCV_XLEN=32 \
		PLATFORM_RISCV_ISA=rv32imafdc_zicsr_zifencei \
		PLATFORM_RISCV_ABI=ilp32d PLATFORM_RISCV_CODE_MODEL=medany \
		FW_TEXT_START=0x0 FW_DYNAMIC=y FW_JUMP= FW_PAYLOAD= \
		-j"${JOBS:-$(nproc)}" all > "$OUT/build.log" 2>&1
	cp -f "$OUT/build/platform/generic/firmware/fw_dynamic.bin" "$OUT/fw_dynamic.bin"
	echo "OPENSBI_DYNAMIC_BUILD_DONE:"
	sha256sum "$OUT/fw_dynamic.bin"
	;;
jump)
	make -C "$OUT/src" O="$OUT/build" \
		PLATFORM=generic PLATFORM_DEFCONFIG=gowin_ae350_defconfig \
		PLATFORM_RISCV_XLEN=32 \
		PLATFORM_RISCV_ISA=rv32imafdc_zicsr_zifencei \
		PLATFORM_RISCV_ABI=ilp32d PLATFORM_RISCV_CODE_MODEL=medany \
		FW_TEXT_START=0x00400000 FW_JUMP_ADDR=0x00800000 \
		FW_JUMP_FDT_ADDR=0x02600000 FW_DYNAMIC= FW_PAYLOAD= \
		-j"${JOBS:-$(nproc)}" all > "$OUT/build.log" 2>&1
	cp -f "$OUT/build/platform/generic/firmware/fw_jump.bin" "$OUT/fw_jump.bin"
	echo "OPENSBI_JUMP_BUILD_DONE:"
	sha256sum "$OUT/fw_jump.bin"
	;;
*)
	echo "usage: $0 [dynamic|jump]" >&2
	exit 2
	;;
esac
