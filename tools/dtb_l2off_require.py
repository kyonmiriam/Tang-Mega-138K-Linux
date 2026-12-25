#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
"""Fail-closed L2=OFF declaration gate.

Policy: authoritative Gowin AE350 documents define an L1-only cache system.
Absence is the default; a DTB must not carry the reference `l2-cache` node or a
`next-level-cache` link. Device-level `dma-noncoherent` is checked by the
consumer (for example the D=2 build script), not by this L2 gate.
"""
import argparse
import re
import sys

FDT_MAGIC = b"\xd0\x0d\xfe\xed"
FDT_BEGIN_NODE = 1
FDT_END_NODE = 2
FDT_PROP = 3
FDT_NOP = 4
FDT_END = 9
MMC_NODE = "mmc@f8000000"


def _u32(blob, off):
    if off + 4 > len(blob):
        raise ValueError("FDT read past end")
    return int.from_bytes(blob[off:off + 4], "big")


def _cstr(blob, off, limit):
    end = blob.find(b"\x00", off, limit)
    if end < 0:
        raise ValueError("unterminated FDT string")
    return blob[off:end].decode("utf-8", "replace"), end + 1


def _align4(n):
    return (n + 3) & ~3


def fdt_l2off(blob):
    if len(blob) < 40 or blob[:4] != FDT_MAGIC:
        raise ValueError("not an FDT blob")
    total = _u32(blob, 4)
    off_struct = _u32(blob, 8)
    off_strings = _u32(blob, 12)
    if total > len(blob) or total < 40:
        raise ValueError("FDT totalsize outside blob")
    pos = off_struct
    stack = []
    l2 = []
    mmc_has_prop = False
    mmc_okay = False
    root_dma = False
    while pos + 4 <= total:
        tok = _u32(blob, pos)
        pos += 4
        if tok == FDT_BEGIN_NODE:
            name, pos = _cstr(blob, pos, total)
            pos = _align4(pos)
            stack.append(name)
            if name.startswith("l2-cache") or name.startswith("cache@"):
                l2.append("/".join(stack))
        elif tok == FDT_END_NODE:
            if not stack:
                raise ValueError("unbalanced FDT")
            stack.pop()
        elif tok == FDT_PROP:
            ln = _u32(blob, pos)
            no = _u32(blob, pos + 4)
            pos += 8
            prop, _ = _cstr(blob, off_strings + no, total)
            if pos + ln > total:
                raise ValueError("FDT property overrun")
            if prop == "next-level-cache":
                l2.append("/".join(stack) + ":next-level-cache")
            if prop == "cache-level" and ln == 4 and _u32(blob, pos) == 2:
                l2.append("/".join(stack) + ":cache-level=2")
            if prop == "dma-noncoherent":
                if stack in ([""], ["", "soc"]):
                    root_dma = True
                if stack and stack[-1] == MMC_NODE:
                    mmc_has_prop = True
            if (stack and stack[-1] == MMC_NODE and prop == "status"
                    and blob[pos:pos + ln].rstrip(b"\x00") == b"okay"):
                mmc_okay = True
            pos = _align4(pos + ln)
        elif tok == FDT_NOP:
            continue
        elif tok == FDT_END:
            break
        else:
            raise ValueError("unknown FDT token")
    return l2, mmc_okay and (root_dma or mmc_has_prop)


def node_body(text, name):
    m = re.search(r"(?m)^\s*(?:[A-Za-z_][\w-]*:\s*)?" + re.escape(name) + r"\s*\{", text)
    if not m:
        raise ValueError("node %s missing" % name)
    start = text.index("{", m.start())
    depth = 0
    for i in range(start, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return text[start + 1:i]
    raise ValueError("node %s unbalanced" % name)


def root_body(text):
    m = re.search(r"(?m)^\s*/\s*\{", text)
    if not m:
        raise ValueError("root node missing")
    start = text.index("{", m.start())
    depth = 0
    for i in range(start, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return text[start + 1:i]
    raise ValueError("root node unbalanced")


def has_direct_prop(body, prop):
    depth = 0
    i = 0
    while i < len(body):
        c = body[i]
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
        elif depth == 0 and body.startswith(prop, i):
            before = body[i - 1] if i else "\n"
            j = i + len(prop)
            while j < len(body) and body[j] in " \t":
                j += 1
            if (not (before.isalnum() or before in "_-")) and j < len(body) and body[j] == ";":
                return True
        i += 1
    return False


def dts_l2off(text):
    l2 = []
    if re.search(r"(?m)^\s*(?:[A-Za-z_][\w-]*:\s*)?l2-cache(?:@[0-9a-fA-F]+)?\s*\{", text):
        l2.append("l2-cache node")
    if re.search(r"(?m)^\s*next-level-cache\s*=", text):
        l2.append("next-level-cache property")
    if re.search(r"(?m)^\s*cache-level\s*=\s*<2>", text):
        l2.append("cache-level=2 property")
    if re.search(r"(?m)^\s*(?:[A-Za-z_][\w-]*:\s*)?cache@[0-9a-fA-F]+\s*\{", text):
        l2.append("cache@ node")
    mmc = node_body(text, MMC_NODE)
    root = root_body(text)
    try:
        soc_ok = has_direct_prop(node_body(text, "soc"), "dma-noncoherent")
    except ValueError:
        soc_ok = False
    mmc_ok = (has_direct_prop(mmc, "dma-noncoherent") or
              has_direct_prop(root, "dma-noncoherent") or soc_ok)
    status = re.search(r'(?m)^\s*status\s*=\s*"([^"]*)"', mmc)
    return l2, mmc_ok and status is not None and status.group(1) == "okay"


def check(l2, mmc_has_prop, label):
    if l2:
        raise ValueError("%s: L2 declaration present: %s" % (label, ", ".join(l2)))


def self_test():
    good = '/ {\n\tmmc@f8000000 {\n\t\tstatus = "okay";\n\t\tdma-noncoherent;\n\t};\n};'
    check(*dts_l2off(good), "self-test-good")
    root_good = ('/ {\n\tdma-noncoherent;\n\tmmc@f8000000 {\n'
                 '\t\tstatus = "okay";\n\t};\n};')
    check(*dts_l2off(root_good), "self-test-root-good")
    for bad in ('/ {\n\tl2-cache@e0500000 { compatible = "cache"; };\n\tmmc@f8000000 { status = "okay"; dma-noncoherent; };\n};',
                '/ {\n\tcpu@0 {\n\t\tnext-level-cache = <&L2>;\n\t};\n\tmmc@f8000000 { status = "okay"; dma-noncoherent; };\n};',
                '/ {\n\tcache@e0500000 {\n\t\tcompatible = "cache";\n\t\tcache-level = <2>;\n\t};\n\tmmc@f8000000 { status = "okay"; };\n};'):
        try:
            check(*dts_l2off(bad), "self-test-bad")
        except ValueError:
            pass
        else:
            raise SystemExit("self-test accepted bad fixture: %r" % bad)
    print("DTB_L2OFF_SELFTEST PASS")


def main():
    ap = argparse.ArgumentParser()
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--dtb")
    g.add_argument("--dts")
    g.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    try:
        if a.self_test:
            self_test()
        elif a.dtb:
            with open(a.dtb, "rb") as f:
                check(*fdt_l2off(f.read()), a.dtb)
            print("DTB_L2OFF_GATE PASS %s (MMC declaration not checked)" % a.dtb)
        else:
            with open(a.dts, encoding="utf-8") as f:
                check(*dts_l2off(f.read()), a.dts)
            print("DTB_L2OFF_GATE PASS %s (MMC declaration not checked)" % a.dts)
    except (OSError, ValueError) as e:
        print("DTB_L2OFF_GATE FAIL: %s" % e)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
