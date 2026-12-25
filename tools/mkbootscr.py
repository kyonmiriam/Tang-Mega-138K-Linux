#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
"""Pure-python fallback for `mkimage -A riscv -O linux -T script -C none`.

Writes the legacy U-Boot image header (64 bytes, big-endian) used for
boot.scr, followed by the mkimage-compatible 8-byte script header (length +
unused CRC field) and the script text, matching the U-Boot script header
tools/mkimage.c defaults for scripts:
os = IH_OS_LINUX (5), arch = IH_ARCH_RISCV (26), type = IH_TYPE_SCRIPT (6),
comp = IH_COMP_NONE (0); hcrc/dcrc are standard CRC-32 (zlib). The timestamp
defaults to 0 so the output is byte-reproducible.
"""
import argparse
import struct
import sys
import zlib

MAGIC = 0x27051956
OS_LINUX = 5
ARCH_RISCV = 26
TYPE_SCRIPT = 6
COMP_NONE = 0


def build(data, name, timestamp=0):
    # U-Boot's mkimage -T script payload is the 8-byte legacy script header
    # (big-endian length + unused CRC field) followed by the script text.
    # Without it the fallback is not byte-compatible with mkimage and
    # `source`/autoscr would interpret the first 8 text bytes as the header.
    payload = struct.pack(">2I", len(data), 0) + data
    name_field = name.encode("ascii")[:32].ljust(32, b"\x00")
    dcrc = zlib.crc32(payload) & 0xFFFFFFFF
    hdr0 = struct.pack(">7I4B32s", MAGIC, 0, timestamp, len(payload), 0, 0,
                       dcrc,
                       OS_LINUX, ARCH_RISCV, TYPE_SCRIPT, COMP_NONE,
                       name_field)
    hcrc = zlib.crc32(hdr0) & 0xFFFFFFFF
    hdr = struct.pack(">7I4B32s", MAGIC, hcrc, timestamp, len(payload), 0, 0,
                      dcrc, OS_LINUX, ARCH_RISCV, TYPE_SCRIPT, COMP_NONE,
                      name_field)
    return hdr + payload


def main():
    ap = argparse.ArgumentParser(
        description="Pure-python mkimage -T script fallback (riscv/linux)")
    ap.add_argument("--in", dest="infile", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--name", default="AE350 SD boot script")
    ap.add_argument("--timestamp", type=int, default=0)
    args = ap.parse_args()
    with open(args.infile, "rb") as f:
        data = f.read()
    blob = build(data, args.name, args.timestamp)
    with open(args.out, "wb") as f:
        f.write(blob)
    print("mkbootscr: %s (%d bytes data, %d bytes image) os=%d arch=%d "
          "type=%d comp=%d" % (args.out, len(data), len(blob), OS_LINUX,
                               ARCH_RISCV, TYPE_SCRIPT, COMP_NONE))
    return 0


if __name__ == "__main__":
    sys.exit(main())
