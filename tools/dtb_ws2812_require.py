#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
"""Hard require-gate: atcspi200 is the only enabled WS2812 path.

The official WS2812 path is atcspi200 CS0; the retired PL APB SPI path is
archived and must stay disabled.

Every DTB built or accepted by this repository must:
  * contain the atcspi200 ``spi@f0f00000`` ``ws2812b@0`` child with
    ``compatible = "gowin,ws2812b"`` and an explicit ``status = "okay"``;
  * contain the PL APB SPI ``spi@f8002000`` ``ws2812b@0`` child disabled
    (the PL node and its RTL are archived, not deleted).

The gate deliberately requires the explicit ``okay`` property: a missing
status (which the DT spec would treat as enabled) fails closed because the
atcspi200 path must be explicitly enabled in every DT.

Usage:
    python3 tools/dtb_ws2812_require.py --dtb build/out/ae350-canonical.dtb
    python3 tools/dtb_ws2812_require.py --dts arch/riscv/boot/dts/gowin/ae350.dts
    python3 tools/dtb_ws2812_require.py --self-test
"""
import argparse
import re
import struct
import sys

FDT_MAGIC = b"\xd0\x0d\xfe\xed"
FDT_BEGIN_NODE = 1
FDT_END_NODE = 2
FDT_PROP = 3
FDT_NOP = 4
FDT_END = 9

ATCSPI_NODE = "spi@f0f00000"
PL_SPI_NODE = "spi@f8002000"
LED_NODE = "ws2812b@0"
LED_COMPAT = "gowin,ws2812b"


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


def fdt_led_status(blob):
    """Return {controller: (led_status, led_compat)} for the two SPI nodes."""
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
    found = {}
    seen = set()
    while pos + 4 <= totalsize:
        token = _u32(blob, pos)
        pos += 4
        if token == FDT_BEGIN_NODE:
            name, pos = _cstring(blob, pos, totalsize)
            pos = _align4(pos)
            stack.append(name)
            if name in (ATCSPI_NODE, PL_SPI_NODE):
                seen.add(name)
            if (name == LED_NODE and len(stack) >= 2
                    and stack[-2] in (ATCSPI_NODE, PL_SPI_NODE)):
                found.setdefault(stack[-2], {"status": None,
                                             "compatible": None})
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
            if (stack and stack[-1] == LED_NODE and len(stack) >= 2
                    and stack[-2] in (ATCSPI_NODE, PL_SPI_NODE)):
                entry = found.setdefault(stack[-2], {"status": None,
                                                     "compatible": None})
                if prop == "status":
                    entry["status"] = value.rstrip(b"\x00").decode(
                        "utf-8", "replace")
                elif prop == "compatible":
                    entry["compatible"] = value.rstrip(b"\x00").decode(
                        "utf-8", "replace")
        elif token == FDT_NOP:
            continue
        elif token == FDT_END:
            break
        else:
            raise GateError("unknown FDT token 0x%08x at %d"
                            % (token, pos - 4))
    missing_controllers = [n for n in (ATCSPI_NODE, PL_SPI_NODE)
                           if n not in seen]
    if missing_controllers:
        raise GateError("SPI controller node(s) missing: %s"
                        % ", ".join(missing_controllers))
    missing_led = [n for n in (ATCSPI_NODE, PL_SPI_NODE) if n not in found]
    if missing_led:
        raise GateError("ws2812b@0 child missing under: %s"
                        % ", ".join(missing_led))
    return found


def node_body(text, name):
    """Return the brace-balanced body of the first exact ``name`` node."""
    match = re.search(r"(?m)^\s*(?:[A-Za-z_][\w-]*:\s*)?"
                      + re.escape(name) + r"\s*\{", text)
    if match is None:
        raise GateError("node %s not found" % name)
    start = text.index("{", match.start())
    depth = 0
    for index in range(start, len(text)):
        if text[index] == "{":
            depth += 1
        elif text[index] == "}":
            depth -= 1
            if depth == 0:
                return text[start + 1:index]
    raise GateError("node %s is not brace-balanced" % name)


def dts_led_status(text):
    """Return {controller: (led_status, led_compat)} from DTS source text."""
    result = {}
    for controller in (ATCSPI_NODE, PL_SPI_NODE):
        body = node_body(text, controller)
        led = node_body(body, LED_NODE)
        status = re.search(r'status\s*=\s*"([^"]*)"', led)
        compat = re.search(r'compatible\s*=\s*"([^"]*)"', led)
        result[controller] = {
            "status": status.group(1) if status else None,
            "compatible": compat.group(1) if compat else None,
        }
    return result


def require_statuses(entries, label):
    atc = entries[ATCSPI_NODE]
    pl = entries[PL_SPI_NODE]
    if atc["compatible"] is None or LED_COMPAT not in atc["compatible"]:
        raise GateError("%s: atcspi200 ws2812b@0 compatible %r is not %r"
                        % (label, atc["compatible"], LED_COMPAT))
    if atc["status"] != "okay":
        raise GateError(
            "%s: atcspi200 ws2812b@0 must be status = \"okay\", got %r"
            % (label, atc["status"]))
    if pl["compatible"] is None or LED_COMPAT not in pl["compatible"]:
        raise GateError("%s: PL ws2812b@0 compatible %r is not %r"
                        % (label, pl["compatible"], LED_COMPAT))
    if pl["status"] != "disabled":
        raise GateError(
            "%s: PL ws2812b@0 must stay status = \"disabled\", got %r"
            % (label, pl["status"]))


def require_dtb(path):
    with open(path, "rb") as handle:
        blob = handle.read()
    require_statuses(fdt_led_status(blob), path)


def require_dts(path):
    with open(path, encoding="utf-8") as handle:
        text = handle.read()
    require_statuses(dts_led_status(text), path)


def self_test():
    good = """
/soc {
    spi@f0f00000 {
        ws2812b@0 { compatible = "gowin,ws2812b"; status = "okay"; };
    };
    spi@f8002000 {
        ws2812b@0 { compatible = "gowin,ws2812b"; status = "disabled"; };
    };
};
"""
    require_statuses(dts_led_status(good), "self-test-good")
    bad_cases = {
        "atcspi-disabled": good.replace(
            'ws2812b@0 { compatible = "gowin,ws2812b"; status = "okay"; }',
            'ws2812b@0 { compatible = "gowin,ws2812b"; status = "disabled"; }'),
        "atcspi-missing": good.replace("status = \"okay\";", ""),
        "pl-enabled": good.replace(
            'ws2812b@0 { compatible = "gowin,ws2812b"; status = "disabled"; }',
            'ws2812b@0 { compatible = "gowin,ws2812b"; }'),
        "wrong-compatible": good.replace("gowin,ws2812b", "gone,ws2812b", 1),
    }
    for label, text in bad_cases.items():
        try:
            require_statuses(dts_led_status(text), label)
        except GateError:
            continue
        raise GateError("mutation not rejected: %s" % label)
    print("SELFTEST PASS %d mutations rejected" % len(bad_cases))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--dtb")
    parser.add_argument("--dts")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if not (args.dtb or args.dts or args.self_test):
        parser.error("one of --dtb/--dts/--self-test is required")
    try:
        if args.dts:
            require_dts(args.dts)
            print("WS2812_GATE_PASS %s" % args.dts)
        if args.dtb:
            require_dtb(args.dtb)
            print("WS2812_GATE_PASS %s" % args.dtb)
        if args.self_test:
            self_test()
    except (GateError, OSError) as error:
        print("WS2812_GATE_FAIL: %s" % error)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
