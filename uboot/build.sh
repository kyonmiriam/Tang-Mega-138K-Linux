#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
# Build U-Boot 2026.10 with the AE350 local patch series and OpenSBI fw_dynamic.
#
# Submodule (default) or override:
#   UBOOT_SRC   default: <package>/upstream/u-boot (v2026.10 submodule)
# Optional:
#   OPENSBI_FW   default: <package>/opensbi/prebuilt/fw_dynamic.bin
#   CROSS_COMPILE  default: riscv32-linux-
#   JOBS           default: nproc
#   OUT            default: <package>/out/uboot
set -euo pipefail

PKG="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UBOOT_SRC="${UBOOT_SRC:-$PKG/upstream/u-boot}"
OUT="${OUT:-$PKG/out/uboot}"
OPENSBI_FW="${OPENSBI_FW:-$PKG/opensbi/prebuilt/fw_dynamic.bin}"
UBOOT_SRC="$(realpath -m "$UBOOT_SRC")"
OUT="$(realpath -m "$OUT")"
OPENSBI_FW="$(realpath -m "$OPENSBI_FW")"
CROSS_COMPILE="${CROSS_COMPILE:-riscv32-linux-}"
JOBS="${JOBS:-$(nproc)}"
CFG="$PKG/uboot/config"

[ -d "$UBOOT_SRC" ] || { echo "UBOOT_SRC not found: $UBOOT_SRC" >&2; exit 2; }
[ -f "$OPENSBI_FW" ] || { echo "OPENSBI_FW not found: $OPENSBI_FW" >&2; exit 2; }
command -v "${CROSS_COMPILE}gcc" >/dev/null 2>&1 || {
	echo "cross compiler not found: ${CROSS_COMPILE}gcc" >&2; exit 2;
}

rm -rf "$OUT"
mkdir -p "$OUT/artifacts"
cp -a "$UBOOT_SRC" "$OUT/src"
rm -rf "$OUT/src/.git"
for p in "$PKG"/uboot/patches/*.patch; do
	patch -p1 --batch -d "$OUT/src" < "$p"
done
# Keep the release version label of the local patched series reproducible
# without relying on local git metadata (see scripts/setlocalversion).
printf '%s\n' "${UBOOT_SCMVERSION:--g20f6ea9fad2b}" > "$OUT/src/.scmversion"

# The control DTS in config/ is the final post-patch copy for reference; use
# the patched tree's own arch/riscv/dts/ae350_32.dts for the build.
export ARCH=riscv
export CROSS_COMPILE
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-1794960000}"
export PATH="$(dirname "$(command -v "${CROSS_COMPILE}gcc")"):$PATH"

make -C "$OUT/src" O="$OUT/obj" ARCH=riscv CROSS_COMPILE="$CROSS_COMPILE" \
	ae350_rv32_spl_xip_defconfig > "$OUT/defconfig.log" 2>&1
(
	cd "$OUT/src"
	./scripts/kconfig/merge_config.sh -m -O "$OUT/obj" "$OUT/obj/.config" \
		"$CFG/sd-uboot-update.config" \
		"$CFG/console-115200-debug-uart.config" \
		"$CFG/sd-uboot-update-bootcmd.config" \
		"$CFG/atcspi-mtd.config" \
		"$CFG/vendor-spl.config" \
		"$CFG/v2026.10-overrides.config"
) > "$OUT/merge-config.log" 2>&1
# Resident/bootmenu flow uses distro_bootcmd rather than the legacy update cmd.
sed -i 's|^CONFIG_BOOTCOMMAND=.*|CONFIG_BOOTCOMMAND="run distro_bootcmd"|' "$OUT/obj/.config"
make -C "$OUT/src" O="$OUT/obj" ARCH=riscv CROSS_COMPILE="$CROSS_COMPILE" \
	olddefconfig >> "$OUT/merge-config.log" 2>&1
cp -f "$OUT/obj/.config" "$OUT/artifacts/config-final"
make -C "$OUT/src" O="$OUT/obj" ARCH=riscv CROSS_COMPILE="$CROSS_COMPILE" \
	u-boot.dtb > "$OUT/u-boot-dtb.log" 2>&1
make -C "$OUT/src" O="$OUT/obj" ARCH=riscv CROSS_COMPILE="$CROSS_COMPILE" \
	-j"$JOBS" OPENSBI="$OPENSBI_FW" > "$OUT/build.log" 2>&1

cp -f "$OUT/obj/spl/u-boot-spl.bin" "$OUT/artifacts/u-boot-spl.bin"
cp -f "$OUT/obj/u-boot.itb" "$OUT/artifacts/u-boot.itb"
cp -f "$OUT/obj/u-boot-nodtb.bin" "$OUT/artifacts/u-boot-nodtb.bin"
cp -f "$OUT/obj/u-boot.bin" "$OUT/artifacts/u-boot.bin"
cp -f "$OUT/obj/arch/riscv/dts/ae350_32.dtb" "$OUT/artifacts/ae350_32.dtb"

python3 - "$OUT/artifacts" <<'PY'
from pathlib import Path
import hashlib, zlib, sys
art = Path(sys.argv[1])
spl = (art / "u-boot-spl.bin").read_bytes()
itb = (art / "u-boot.itb").read_bytes()
if len(spl) > 0x10000:
    raise SystemExit("SPL too large for 64 KiB pad")
c1 = spl + b"\0" * (0x10000 - len(spl)) + itb
(art / "c1-flash-a-0x00600000.bin").write_bytes(c1)
print("bytes=%d" % len(c1))
print("sha256=%s" % hashlib.sha256(c1).hexdigest())
print("crc32=0x%08X" % (zlib.crc32(c1) & 0xffffffff))
PY
{
	echo "config_sha256=$(sha256sum "$OUT/artifacts/config-final" | cut -d' ' -f1)"
	echo "binary_sha256=$(sha256sum "$OUT/artifacts/u-boot.bin" | cut -d' ' -f1)"
	echo "itb_sha256=$(sha256sum "$OUT/artifacts/u-boot.itb" | cut -d' ' -f1)"
} > "$OUT/artifacts/u-boot.manifest"

python3 "$PKG/tools/uboot_smode_check.py" \
	--config "$OUT/artifacts/config-final" \
	--binary "$OUT/artifacts/u-boot.bin" \
	--manifest "$OUT/artifacts/u-boot.manifest" > "$OUT/smode-check.log"
echo "UBOOT_BUILD_DONE:"
sha256sum "$OUT/artifacts/u-boot.bin" "$OUT/artifacts/u-boot.itb" \
	"$OUT/artifacts/u-boot-spl.bin" "$OUT/artifacts/c1-flash-a-0x00600000.bin"
