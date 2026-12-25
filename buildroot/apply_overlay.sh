#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
# Apply buildroot/overlay to an existing ext4 rootfs image with guestfish.
# Optional convenience when starting from an existing Buildroot rootfs.ext2;
# buildroot/build.sh already includes buildroot/overlay via BR2_ROOTFS_OVERLAY.
#
# Usage: buildroot/apply_overlay.sh <rootfs.ext2> [<output.ext2>]
set -euo pipefail

PKG="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="${1:?usage: $0 <rootfs.ext2> [<output.ext2>]}"
OUT="${2:-$SRC}"
command -v guestfish >/dev/null 2>&1 || { echo "guestfish not found" >&2; exit 2; }
[ -f "$SRC" ] || { echo "missing rootfs image: $SRC" >&2; exit 2; }
SRC="$(realpath -m "$SRC")"
OUT="$(realpath -m "$OUT")"
[ "$SRC" = "$OUT" ] || cp --reflink=auto --sparse=always "$SRC" "$OUT"

cmds="$(mktemp "${TMPDIR:-/tmp}/ae350-overlay-gf.XXXXXX")"
trap 'rm -f "$cmds"' EXIT
python3 - "$PKG/buildroot/overlay" > "$cmds" <<'PY'
import os, sys, stat
root = sys.argv[1]
for dp, dn, fn in os.walk(root):
    dn.sort(); fn.sort()
    rel = os.path.relpath(dp, root)
    if rel != '.':
        print('mkdir-p "/%s"' % rel)
    for f in fn:
        p = os.path.join(dp, f)
        if os.path.islink(p):
            print('ln-s "%s" "/%s"' % (os.readlink(p), os.path.relpath(p, root)))
            continue
        st = os.stat(p)
        dst = '/' + os.path.relpath(p, root)
        print('upload "%s" "%s"' % (p, dst))
        print('chmod %04o "%s"' % (st.st_mode & 0o7777, dst))
        print('chown 0 0 "%s"' % dst)
PY
echo "sync" >> "$cmds"
guestfish --rw -a "$OUT" -m /dev/sda:/ -f "$cmds" >/dev/null
echo "OVERLAY_APPLIED: $OUT"
