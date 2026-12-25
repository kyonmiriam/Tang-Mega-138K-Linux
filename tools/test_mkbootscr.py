#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
"""Regression: mkbootscr.py must emit the mkimage script payload format.

Reproduce-before: the pre-fix fallback emitted header + script text without
the 8-byte script prefix; verify.py's boot.scr/boot.cmd payload check failed
(self-test, 2026-10-21 R264). Verify-after: the payload is
u32(length) + u32(0) + script text, and (when mkimage is present) byte-equal
to `mkimage -T script` for the same input.
"""
import os
import shutil
import struct
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mkbootscr  # noqa: E402


def payload_ok(blob, script):
    return (len(blob) >= 72
            and blob[64:68] == struct.pack(">I", len(script))
            and blob[68:72] == b"\x00\x00\x00\x00"
            and blob[72:] == script)

MKIMAGE = shutil.which("mkimage")


def main():
    script = b"echo 'r264 mkbootscr regression'\n" * 20
    blob = mkbootscr.build(script, "regression", 0)
    assert len(blob) == 64 + 8 + len(script), "image size"
    assert payload_ok(blob, script), "script prefix + payload"
    # Reproduce-before: the old fallback omitted the 8-byte prefix.
    legacy = mkbootscr.build(script, "legacy", 0)[:64] + script
    assert not payload_ok(legacy, script), "pre-fix no-prefix payload accepted"
    if MKIMAGE and os.path.isfile(MKIMAGE) and os.access(MKIMAGE, os.X_OK):
        with tempfile.TemporaryDirectory() as td:
            src = os.path.join(td, "boot.cmd")
            dst = os.path.join(td, "boot.scr")
            with open(src, "wb") as f:
                f.write(script)
            subprocess.run([MKIMAGE, "-A", "riscv", "-O", "linux", "-T",
                            "script", "-C", "none", "-d", src, dst],
                           check=True, stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL)
            with open(dst, "rb") as f:
                ref = f.read()
            assert blob[64:] == ref[64:], "payload differs from mkimage"
        print("PASS mkbootscr payload matches mkimage and the 8-byte script prefix")
        print("PASS pre-fix no-prefix payload rejected")
    else:
        print("SKIP_MKIMAGE_ABSENT: payload byte-equality not checked")
        print("PASS pre-fix no-prefix payload rejected")
    return 0


if __name__ == "__main__":
    sys.exit(main())
