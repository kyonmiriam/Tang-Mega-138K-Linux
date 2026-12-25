#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
"""Hard require-gate: ethernet@e8000000 must be explicitly status = "okay".

The AE350 DTS must enable the LiteEth node explicitly.  This gate is used
during build/image verification for the compiled DTB and the SD boot payload
(`ae350.dtb` / `fallback/ae350-fallback.dtb`).  It deliberately requires the
explicit property; a missing status (which the DT spec would treat as
enabled) also fails closed.

Usage:
    python3 tools/dtb_eth_require.py --dtb build/out/ae350-canonical.dtb
    python3 tools/dtb_eth_require.py --dts arch/riscv/boot/dts/gowin/ae350.dts
    python3 tools/dtb_eth_require.py --self-test
"""
import argparse
import re
import struct
import sys

FDT_MAGIC = b"\xd0\x0d\xfe\xed"
ETH_NODE = "ethernet@e8000000"
FDT_BEGIN_NODE = 1
FDT_END_NODE = 2
FDT_PROP = 3
FDT_NOP = 4
FDT_END = 9

STATUS_OKAY = "okay"


class GateError(Exception):
    pass


def _u32(blob, offset):
    if offset + 4 > len(blob):
        raise GateError("FDT read past end at offset %d" % offset)
    return struct.unpack_from(">I", blob, offset)[0]


def _cstring(blob, offset, limit):
    if offset >= limit:
        raise GateError("FDT string offset %d outside blob" % offset)
    end = blob.find(b"\x00", offset, limit)
    if end < 0:
        raise GateError("FDT string at %d is not NUL-terminated" % offset)
    return blob[offset:end].decode("utf-8", "replace"), end + 1


def _align4(value):
    return (value + 3) & ~3


def fdt_eth_status(blob):
    """Return ethernet@e8000000/status, or None when the property is absent."""
    if len(blob) < 40 or blob[:4] != FDT_MAGIC:
        raise GateError("not an FDT blob (bad magic)")
    totalsize = _u32(blob, 4)
    off_struct = _u32(blob, 8)
    off_strings = _u32(blob, 12)
    version = _u32(blob, 20)
    if totalsize > len(blob) or totalsize < 40:
        raise GateError("FDT totalsize %d is outside the %d-byte blob"
                        % (totalsize, len(blob)))
    if version < 16 or off_struct >= totalsize or off_strings >= totalsize:
        raise GateError("unsupported FDT header/offsets")
    pos = off_struct
    stack = []
    seen_eth = False
    while pos + 4 <= totalsize:
        token = _u32(blob, pos)
        pos += 4
        if token == FDT_BEGIN_NODE:
            name, pos = _cstring(blob, pos, totalsize)
            pos = _align4(pos)
            stack.append(name)
            if name == ETH_NODE:
                seen_eth = True
        elif token == FDT_END_NODE:
            if not stack:
                raise GateError("unbalanced FDT_END_NODE")
            stack.pop()
        elif token == FDT_PROP:
            length = _u32(blob, pos)
            nameoff = _u32(blob, pos + 4)
            pos += 8
            prop, _ = _cstring(blob, off_strings + nameoff, totalsize)
            if pos + length > totalsize:
                raise GateError("FDT property %r overruns the blob" % prop)
            value = blob[pos:pos + length]
            pos = _align4(pos + length)
            if stack and stack[-1] == ETH_NODE and prop == "status":
                return value.rstrip(b"\x00").decode("utf-8", "replace")
        elif token == FDT_NOP:
            continue
        elif token == FDT_END:
            break
        else:
            raise GateError("unknown FDT token 0x%08x at %d" %
                            (token, pos - 4))
    if not seen_eth:
        raise GateError("node %s not found" % ETH_NODE)
    return None


def dts_eth_status(text):
    """Return ethernet@e8000000/status from DTS source text (brace-matched)."""
    match = re.search(r"(?m)^\s*(?:[A-Za-z_][\w-]*:\s*)?" + re.escape(ETH_NODE) + r"\s*\{", text)
    if match is None:
        raise GateError("node %s not found in DTS source" % ETH_NODE)
    start = text.index("{", match.start())
    depth = 0
    for index in range(start, len(text)):
        if text[index] == "{":
            depth += 1
        elif text[index] == "}":
            depth -= 1
            if depth == 0:
                body = text[start + 1:index]
                status = re.search(r'status\s*=\s*"([^"]*)"', body)
                return status.group(1) if status else None
    raise GateError("node %s is not brace-balanced" % ETH_NODE)


def require_status(status, label):
    if status != STATUS_OKAY:
        raise GateError("%s: expected status = \"%s\", got %r"
                        % (label, STATUS_OKAY, status))


def require_dtb_eth_okay(path):
    with open(path, "rb") as handle:
        blob = handle.read()
    require_status(fdt_eth_status(blob), path)


def require_dts_eth_okay(path):
    with open(path, encoding="utf-8") as handle:
        text = handle.read()
    require_status(dts_eth_status(text), path)


def minimal_fdt(status: str | None = STATUS_OKAY):
    """Build a tiny valid FDT: / { ethernet@e8000000 { status; }; };."""
    strings = b"status\x00"
    struct_block = bytearray()
    struct_block += struct.pack(">I", FDT_BEGIN_NODE) + b"\x00\x00\x00\x00"
    name = ETH_NODE.encode("ascii") + b"\x00"
    struct_block += struct.pack(">I", FDT_BEGIN_NODE) + name
    struct_block += b"\x00" * (_align4(len(struct_block)) - len(struct_block))
    if status is not None:
        value = status.encode("ascii") + b"\x00"
        struct_block += struct.pack(">III", FDT_PROP, len(value), 0)
        struct_block += value
        struct_block += b"\x00" * (_align4(len(struct_block)) - len(struct_block))
    struct_block += struct.pack(">I", FDT_END_NODE)
    struct_block += struct.pack(">I", FDT_END_NODE)
    struct_block += struct.pack(">I", FDT_END)
    off_rsvmap = 40
    off_struct = off_rsvmap + 16
    off_strings = off_struct + len(struct_block)
    totalsize = off_strings + len(strings)
    header = struct.pack(
        ">10I", 0xD00DFEED, totalsize, off_struct, off_strings, off_rsvmap,
        17, 16, 0, len(strings), len(struct_block))
    return (header + b"\x00" * 16 + bytes(struct_block) + strings)


def self_test():
    require_status(fdt_eth_status(minimal_fdt("okay")), "self-test okay")
    for label, fixture in (
            ("disabled", minimal_fdt("disabled")),
            ("missing-status", minimal_fdt(None))):
        try:
            require_status(fdt_eth_status(fixture), "self-test " + label)
        except GateError:
            pass
        else:
            raise GateError("self-test mutation not rejected: " + label)
    try:
        fdt_eth_status(b"\x00" * 64)
    except GateError:
        pass
    else:
        raise GateError("self-test corruption not rejected: bad magic")
    dts_ok = '/ {\n\tethernet@e8000000 {\n\t\tstatus = "okay";\n\t};\n};'
    dts_bad = '/ {\n\tethernet@e8000000 {\n\t\tstatus = "disabled";\n\t};\n};'
    require_status(dts_eth_status(dts_ok), "self-test dts okay")
    try:
        require_status(dts_eth_status(dts_bad), "self-test dts disabled")
    except GateError:
        pass
    else:
        raise GateError("self-test mutation not rejected: dts disabled")
    print("DTB_ETH_GATE SELFTEST PASS")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--dtb", help="compiled DTB to check")
    group.add_argument("--dts", help="DTS source to check")
    group.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    try:
        if args.self_test:
            self_test()
        elif args.dtb:
            require_dtb_eth_okay(args.dtb)
            print("DTB_ETH_GATE PASS %s status=okay" % args.dtb)
        else:
            require_dts_eth_okay(args.dts)
            print("DTB_ETH_GATE PASS %s status=okay" % args.dts)
    except (GateError, OSError) as error:
        print("DTB_ETH_GATE FAIL: %s" % error, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
