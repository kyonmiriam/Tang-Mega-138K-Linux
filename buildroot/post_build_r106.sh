#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
set -eu
TARGET_DIR="$1"
test -f "$TARGET_DIR/etc/passwd"
sed -i 's|^root:x:0:0:root:/root:/bin/sh$|root:x:0:0:root:/root:/bin/bash|' "$TARGET_DIR/etc/passwd"
grep -qx '/bin/bash' "$TARGET_DIR/etc/shells" 2>/dev/null || printf '%s\n' /bin/bash >> "$TARGET_DIR/etc/shells"
ln -sf python3 "$TARGET_DIR/usr/bin/python" 2>/dev/null || true
if [ -e "$TARGET_DIR/usr/bin/7za" ]; then ln -sf 7za "$TARGET_DIR/usr/bin/7z"; fi
ln -sf ../libexec/git-core/git-daemon "$TARGET_DIR/usr/bin/git-daemon" 2>/dev/null || true
# r8723bs requests rtlwifi/rtl8723bs_nic.bin; Buildroot RTL_87XX installs
# rtl8723bu_nic.bin (the WHENCE symlink is not always materialized).
if [ -f "$TARGET_DIR/lib/firmware/rtlwifi/rtl8723bu_nic.bin" ]; then
	ln -sfn rtl8723bu_nic.bin "$TARGET_DIR/lib/firmware/rtlwifi/rtl8723bs_nic.bin"
fi
