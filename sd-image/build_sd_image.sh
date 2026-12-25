#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
# Assemble the GPT SD card image for the Tang MEGA 138K Pro AE350 Linux demo.
#
# Layout (512-byte sectors):
#   p1  8192..532479     256 MiB FAT32 ESP (AE350BOOT)
#   p2  532480..end      rootfs ext4 (AE350ROOT)
#   backup GPT          after p2 (33 sectors)
#
# Required:
#   KERNEL_IMAGE   raw Linux Image (size must match the kern_bytes gate in
#                  sd-image/p1/boot.cmd)
#   ROOTFS_IMAGE   ext4 rootfs image (2 GiB expected; e.g. rootfs.ext2 from
#                  buildroot/build.sh or an existing base + buildroot/overlay)
# Optional:
#   OUT            default: <package>/out/sd-image/ae350-linux-sd.img
# Requires: mkfs.fat, mcopy/mmd (mtools), sgdisk, sfdisk, fsck.fat, e2fsck.
set -euo pipefail

PKG="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KERNEL_IMAGE="${KERNEL_IMAGE:-$PKG/out/linux/artifacts/Image}"
ROOTFS_IMAGE="${ROOTFS_IMAGE:-$PKG/out/rootfs/images/rootfs.ext2}"
OUT="${OUT:-$PKG/out/sd-image/ae350-linux-sd.img}"
KERNEL_IMAGE="$(realpath -m "$KERNEL_IMAGE")"
ROOTFS_IMAGE="$(realpath -m "$ROOTFS_IMAGE")"
OUT="$(realpath -m "$OUT")"
P1_START=8192
P1_SECTORS=524288
P2_START=532480
P2_SECTORS_EXPECTED=4194304

for tool in mkfs.fat mcopy mmd sgdisk sfdisk fsck.fat e2fsck; do
	command -v "$tool" >/dev/null 2>&1 || { echo "missing tool: $tool" >&2; exit 2; }
done
[ -f "$KERNEL_IMAGE" ] || { echo "missing KERNEL_IMAGE: $KERNEL_IMAGE" >&2; exit 2; }
[ -f "$ROOTFS_IMAGE" ] || { echo "missing ROOTFS_IMAGE: $ROOTFS_IMAGE" >&2; exit 2; }
if ! e2fsck -fn "$ROOTFS_IMAGE" >/dev/null 2>&1; then
	echo "ROOTFS_IMAGE failed read-only e2fsck: $ROOTFS_IMAGE" >&2; exit 2
fi

# Size gate matching boot.cmd.
exp_hex="$(sed -n 's/^setenv kern_bytes 0x\([0-9A-Fa-f]*\)$/\1/p' "$PKG/sd-image/p1/boot.cmd" | head -1)"
[ -n "$exp_hex" ] || { echo "cannot read kern_bytes from p1/boot.cmd" >&2; exit 2; }
exp_size=$((0x$exp_hex))
got_size="$(stat -c%s "$KERNEL_IMAGE")"
if [ "$got_size" -ne "$exp_size" ]; then
	echo "KERNEL_IMAGE size $got_size ($(printf '0x%X' "$got_size")) != boot.cmd kern_bytes 0x$exp_hex" >&2
	echo "Rebuild the p1 scripts with tools/mkbootscr.py after updating kern_bytes if using a different kernel build." >&2
	exit 2
fi

p2_bytes="$(stat -c%s "$ROOTFS_IMAGE")"
if [ $((p2_bytes % 512)) -ne 0 ]; then
	echo "ROOTFS_IMAGE size is not sector aligned" >&2; exit 2
fi
p2_sectors=$((p2_bytes / 512))
if [ "$p2_sectors" -ne "$P2_SECTORS_EXPECTED" ]; then
	echo "NOTE: ROOTFS_IMAGE is $p2_sectors sectors (expected $P2_SECTORS_EXPECTED for the 2 GiB release image); continuing." >&2
fi
p2_last=$((P2_START + p2_sectors - 1))
total_sectors=$((p2_last + 1 + 33))
total_bytes=$((total_sectors * 512))

work="$(mktemp -d "${TMPDIR:-/tmp}/ae350-sd-image.XXXXXX")"
trap 'rm -rf "$work"' EXIT
p1_img="$work/p1.img"

# --- p1: 256 MiB FAT32 ---
truncate -s $((P1_SECTORS * 512)) "$p1_img"
mkfs.fat -F 32 -s 2 -n AE350BOOT "$p1_img" >/dev/null
P1="$PKG/sd-image/p1"
mcopy -i "$p1_img" "$KERNEL_IMAGE" ::image
mcopy -i "$p1_img" "$P1/ae350.dtb" ::ae350.dtb
mcopy -i "$p1_img" "$P1/boot.cmd" ::boot.cmd
mcopy -i "$p1_img" "$P1/boot.scr" ::boot.scr
mcopy -i "$p1_img" "$P1/linux.scr" ::linux.scr
mcopy -i "$p1_img" "$P1/initrd.gz" ::initrd.gz
mcopy -i "$p1_img" "$P1/boot.env" ::boot.env
mmd -i "$p1_img" ::fallback
mcopy -i "$p1_img" "$P1/fallback/ae350-fallback.dtb" ::fallback/ae350-fallback.dtb
fsck.fat -n "$p1_img" >/dev/null

# --- GPT image ---
mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
truncate -s "$total_bytes" "$OUT"
sgdisk --clear \
	--disk-guid=F9A25719-BA90-42B3-8E22-05C8E4637081 \
	--new=1:${P1_START}:$((P1_START + P1_SECTORS - 1)) \
	--typecode=1:C12A7328-F81F-11D2-BA4B-00A0C93EC93B \
	--change-name=1:AE350BOOT \
	--partition-guid=1:9FF8A997-5F64-4328-9F3E-85135DD7B54F \
	--new=2:${P2_START}:${p2_last} \
	--typecode=2:0FC63DAF-8483-4772-8E79-3D69D8477DE4 \
	--change-name=2:AE350ROOT \
	--partition-guid=2:D557A321-95D9-4C37-B63E-CA45F3259D35 \
	"$OUT" >/dev/null

dd if="$p1_img" of="$OUT" bs=512 seek="$P1_START" conv=notrunc,sparse status=none
dd if="$ROOTFS_IMAGE" of="$OUT" bs=512 seek="$P2_START" conv=notrunc,sparse status=none

sgdisk -v "$OUT" >/dev/null
sfdisk -V "$OUT" >/dev/null
printf 'SD_IMAGE_DONE: %s\n' "$OUT"
stat -c '%s bytes' "$OUT"
sha256sum "$OUT"
