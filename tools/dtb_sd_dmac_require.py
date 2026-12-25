#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
"""Fail-closed gate for the LiteSD hard-DMAC device-tree contract.

Two modes:

  canonical  the canonical ae350.dts contract: atcdmac300 disabled, the
             litex_mmc node keeps its five built-in DMA regions and has no
             dmas/dma-names.
  hard       the optional ae350-sd-dmac.dts contract: atcdmac300 okay with
             one DMA cell and dma-noncoherent, litex_mmc with a sixth "data"
             region at 0xe8007000/0x8, dmas selectors 11/12 and dma-names
             tx/rx.

The gate reads a compiled DTB with the in-tree dtc and fails closed on any
missing or malformed property.  It does not compile or modify a DTS.

Usage:
    python3 tools/dtb_sd_dmac_require.py --dtb <ae350.dtb> --mode canonical
    python3 tools/dtb_sd_dmac_require.py --dtb <ae350-sd-dmac.dtb> --mode hard
    python3 tools/dtb_sd_dmac_require.py --self-test
"""
import argparse
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

DTC = Path(os.environ.get("DTC", "dtc"))

DMAC_COMPAT = "andestech,atcdmac300"
MMC_COMPAT = "litex,mmc"
DATA_ADDR = 0xE8007000
DATA_SIZE = 0x8
MMC_ADDRS = [0xF8000000, 0xF8000100, 0xF8000200, 0xF8000300, 0xF8000400]
MMC_REGS = ["phy", "core", "reader", "writer", "irq"]
HARD_REGS = MMC_REGS + ["data"]


class GateError(Exception):
    pass


def decompile(path):
    if not Path(path).is_file():
        raise GateError("missing DTB: %s" % path)
    r = subprocess.run([str(DTC), "-I", "dtb", "-O", "dts", str(path)],
                       capture_output=True, text=True)
    if r.returncode != 0:
        raise GateError("dtc decompile failed: %s" % r.stderr.strip())
    return r.stdout


def iter_nodes(text):
    for match in re.finditer(r"(?m)^\s*(?:[A-Za-z_][\w-]*:\s*)?[^\s{}]+\s*\{",
                             text):
        start = text.index("{", match.start())
        depth = 0
        for index in range(start, len(text)):
            if text[index] == "{":
                depth += 1
            elif text[index] == "}":
                depth -= 1
                if depth == 0:
                    yield text[start + 1:index]
                    break


def direct_props(body):
    """Property text of a node, excluding its child nodes."""
    return body.split("{", 1)[0]


def prop_text(direct, name):
    match = re.search(r"(?m)^\s*" + re.escape(name) + r"\s*=\s*(.*?);",
                      direct, re.S)
    return match.group(1) if match else None


def has_bool_prop(direct, name):
    return re.search(r"(?m)^\s*" + re.escape(name) + r"\s*;",
                     direct) is not None


def quoted(text):
    return re.findall(r'"([^"]*)"', text or "")


def hex_values(text):
    return [int(value, 16) for value in re.findall(r"0x[0-9a-fA-F]+",
                                                   text or "")]


def reg_pairs(text):
    values = hex_values(text)
    if len(values) % 2:
        raise GateError("reg property has an odd number of cells")
    return list(zip(values[0::2], values[1::2]))


def find_node(text, compatible):
    matches = []
    for body in iter_nodes(text):
        direct = direct_props(body)
        compat = quoted(prop_text(direct, "compatible"))
        if compatible in compat:
            matches.append(direct)
    if len(matches) > 1:
        raise GateError("multiple %s nodes" % compatible)
    return matches[0] if matches else None


def node_status(direct, label):
    status = quoted(prop_text(direct, "status"))
    if not status:
        raise GateError("%s has no explicit status; fail closed" % label)
    return status[0]


def require_okay(direct, label):
    status = node_status(direct, label)
    if status != "okay":
        raise GateError('%s status is "%s", expected "okay"' % (label, status))
    return direct


def require_disabled(direct, label):
    status = node_status(direct, label)
    if status != "disabled":
        raise GateError('%s status is "%s", expected "disabled"'
                        % (label, status))
    return direct


def find_dmac(text):
    direct = find_node(text, DMAC_COMPAT)
    if direct is None:
        raise GateError("no %s node" % DMAC_COMPAT)
    return direct


def find_mmc(text):
    direct = find_node(text, MMC_COMPAT)
    if direct is None:
        raise GateError("no %s node" % MMC_COMPAT)
    return direct


def check_canonical(text):
    dmac = find_dmac(text)
    require_disabled(dmac, "atcdmac300")

    mmc = require_okay(find_mmc(text), "litex_mmc")
    if prop_text(mmc, "dmas") is not None or \
            has_bool_prop(mmc, "dmas") or \
            prop_text(mmc, "dma-names") is not None or \
            has_bool_prop(mmc, "dma-names"):
        raise GateError("canonical litex_mmc must not declare dmas/dma-names")
    if prop_text(mmc, "litex,hard-dma-only") is not None or \
            has_bool_prop(mmc, "litex,hard-dma-only"):
        raise GateError("canonical litex_mmc must not declare litex,hard-dma-only")

    names = quoted(prop_text(mmc, "reg-names"))
    if names != MMC_REGS:
        raise GateError("canonical reg-names is %r, expected %r"
                        % (names, MMC_REGS))
    regs = reg_pairs(prop_text(mmc, "reg"))
    expected = list(zip(MMC_ADDRS, [0x100] * len(MMC_ADDRS)))
    if regs != expected:
        raise GateError("canonical reg is %r, expected %r"
                        % (regs, expected))
    return "canonical: dmac disabled, five regions, no dmas"


def check_hard(text):
    dmac = require_okay(find_dmac(text), "atcdmac300")
    cells = hex_values(prop_text(dmac, "#dma-cells"))
    if cells != [1]:
        raise GateError("#dma-cells is %r, expected <1>" % (cells,))
    if not has_bool_prop(dmac, "dma-noncoherent"):
        raise GateError("atcdmac300 must declare dma-noncoherent in hard mode")
    phandle = hex_values(prop_text(dmac, "phandle"))
    if not phandle:
        raise GateError("atcdmac300 has no phandle")

    mmc = require_okay(find_mmc(text), "litex_mmc")
    names = quoted(prop_text(mmc, "reg-names"))
    if names != HARD_REGS:
        raise GateError("hard reg-names is %r, expected %r"
                        % (names, HARD_REGS))
    regs = reg_pairs(prop_text(mmc, "reg"))
    expected = list(zip(MMC_ADDRS + [DATA_ADDR],
                        [0x100] * len(MMC_ADDRS) + [DATA_SIZE]))
    if regs != expected:
        raise GateError("hard reg is %r, expected %r"
                        % (regs, expected))

    if not has_bool_prop(mmc, "litex,hard-dma-only"):
        raise GateError("hard litex_mmc must declare litex,hard-dma-only")

    dma_names = quoted(prop_text(mmc, "dma-names"))
    if dma_names != ["tx", "rx"]:
        raise GateError("dma-names is %r, expected ['tx', 'rx']" % (dma_names,))

    dmas = hex_values(prop_text(mmc, "dmas"))
    if len(dmas) != 4:
        raise GateError("dmas has %d cells, expected 4" % len(dmas))
    ph = phandle[0]
    if dmas[0] != ph or dmas[1] != 11 or dmas[2] != ph or dmas[3] != 12:
        raise GateError("dmas is %r, expected [<&dmac0 11>, <&dmac0 12>]"
                        % (dmas,))
    return "hard: dmac okay, data region, selectors 11/12, tx/rx"


def check(path, mode):
    text = decompile(path)
    if mode == "canonical":
        result = check_canonical(text)
    elif mode == "hard":
        result = check_hard(text)
    else:
        raise GateError("unknown mode %r" % mode)
    return result


FIXTURES = {
    "canonical-good": ("canonical", True, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            reg = <0xf0c00000 0x1000>;
            #dma-cells = <1>;
            status = "disabled";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000400 0x100>;
            reg-names = "phy", "core", "reader", "writer", "irq";
            status = "okay";
        };
    """),
    "canonical-dmac-okay": ("canonical", False, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            #dma-cells = <1>;
            dma-noncoherent;
            status = "okay";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000400 0x100>;
            reg-names = "phy", "core", "reader", "writer", "irq";
            status = "okay";
        };
    """),
    "canonical-has-dmas": ("canonical", False, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            #dma-cells = <1>;
            status = "disabled";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000400 0x100>;
            reg-names = "phy", "core", "reader", "writer", "irq";
            dmas = <&dmac0 11>, <&dmac0 12>;
            dma-names = "tx", "rx";
            litex,hard-dma-only;
            status = "okay";
        };
    """),
    "canonical-hard-only": ("canonical", False, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            #dma-cells = <1>;
            status = "disabled";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000400 0x100>;
            reg-names = "phy", "core", "reader", "writer", "irq";
            litex,hard-dma-only;
            status = "okay";
        };
    """),
    "canonical-hard-only-value": ("canonical", False, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            #dma-cells = <1>;
            status = "disabled";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000400 0x100>;
            reg-names = "phy", "core", "reader", "writer", "irq";
            litex,hard-dma-only = <0>;
            status = "okay";
        };
    """),
    "canonical-multiple-mmc": ("canonical", False, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            #dma-cells = <1>;
            status = "disabled";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000400 0x100>;
            reg-names = "phy", "core", "reader", "writer", "irq";
            status = "okay";
        };
        mmc2@f8001000 {
            compatible = "litex,mmc";
            reg = <0xf8001000 0x100>, <0xf8001100 0x100>,
                  <0xf8001200 0x100>, <0xf8001300 0x100>,
                  <0xf8001400 0x100>;
            reg-names = "phy", "core", "reader", "writer", "irq";
            litex,hard-dma-only;
            status = "okay";
        };
    """),
    "hard-bad-irq-region": ("hard", False, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            #dma-cells = <1>;
            dma-noncoherent;
            status = "okay";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000500 0x100>, <0xe8007000 0x8>;
            reg-names = "phy", "core", "reader", "writer", "irq", "data";
            dmas = <&dmac0 11>, <&dmac0 12>;
            dma-names = "tx", "rx";
            litex,hard-dma-only;
            status = "okay";
        };
    """),
    "hard-bad-data": ("hard", False, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            #dma-cells = <1>;
            dma-noncoherent;
            status = "okay";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000400 0x100>, <0xe8007004 0x8>;
            reg-names = "phy", "core", "reader", "writer", "irq", "data";
            dmas = <&dmac0 11>, <&dmac0 12>;
            dma-names = "tx", "rx";
            litex,hard-dma-only;
            status = "okay";
        };
    """),
    "hard-no-flag": ("hard", False, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            #dma-cells = <1>;
            dma-noncoherent;
            status = "okay";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000400 0x100>, <0xe8007000 0x8>;
            reg-names = "phy", "core", "reader", "writer", "irq", "data";
            dmas = <&dmac0 11>, <&dmac0 12>;
            dma-names = "tx", "rx";
            status = "okay";
        };
    """),
    "hard-good": ("hard", True, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            #dma-cells = <1>;
            dma-noncoherent;
            status = "okay";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000400 0x100>, <0xe8007000 0x8>;
            reg-names = "phy", "core", "reader", "writer", "irq", "data";
            dmas = <&dmac0 11>, <&dmac0 12>;
            dma-names = "tx", "rx";
            litex,hard-dma-only;
            status = "okay";
        };
    """),
    "hard-dmac-coherent": ("hard", False, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            #dma-cells = <1>;
            status = "okay";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000400 0x100>, <0xe8007000 0x8>;
            reg-names = "phy", "core", "reader", "writer", "irq", "data";
            dmas = <&dmac0 11>, <&dmac0 12>;
            dma-names = "tx", "rx";
            litex,hard-dma-only;
            status = "okay";
        };
    """),
    "hard-dmac-disabled": ("hard", False, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            #dma-cells = <1>;
            dma-noncoherent;
            status = "disabled";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000400 0x100>, <0xe8007000 0x8>;
            reg-names = "phy", "core", "reader", "writer", "irq", "data";
            dmas = <&dmac0 11>, <&dmac0 12>;
            dma-names = "tx", "rx";
            litex,hard-dma-only;
            status = "okay";
        };
    """),
    "hard-old-selector": ("hard", False, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            #dma-cells = <1>;
            dma-noncoherent;
            status = "okay";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000400 0x100>, <0xe8007000 0x8>;
            reg-names = "phy", "core", "reader", "writer", "irq", "data";
            dmas = <&dmac0 4>, <&dmac0 5>;
            dma-names = "tx", "rx";
            litex,hard-dma-only;
            status = "okay";
        };
    """),
    "hard-swapped-selector": ("hard", False, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            #dma-cells = <1>;
            dma-noncoherent;
            status = "okay";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000400 0x100>, <0xe8007000 0x8>;
            reg-names = "phy", "core", "reader", "writer", "irq", "data";
            dmas = <&dmac0 12>, <&dmac0 11>;
            dma-names = "tx", "rx";
            litex,hard-dma-only;
            status = "okay";
        };
    """),
    "hard-bad-name": ("hard", False, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            #dma-cells = <1>;
            dma-noncoherent;
            status = "okay";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000400 0x100>, <0xe8007000 0x8>;
            reg-names = "phy", "core", "reader", "writer", "irq", "data";
            dmas = <&dmac0 11>, <&dmac0 12>;
            dma-names = "rx", "tx";
            litex,hard-dma-only;
            status = "okay";
        };
    """),
    "hard-no-data": ("hard", False, """
        dmac0: dma@f0c00000 {
            compatible = "andestech,atcdmac300";
            #dma-cells = <1>;
            dma-noncoherent;
            status = "okay";
        };
        mmc@f8000000 {
            compatible = "litex,mmc";
            reg = <0xf8000000 0x100>, <0xf8000100 0x100>,
                  <0xf8000200 0x100>, <0xf8000300 0x100>,
                  <0xf8000400 0x100>;
            reg-names = "phy", "core", "reader", "writer", "irq";
            dmas = <&dmac0 11>, <&dmac0 12>;
            dma-names = "tx", "rx";
            litex,hard-dma-only;
            status = "okay";
        };
    """),
}


def compile_fixture(body):
    with tempfile.TemporaryDirectory() as td:
        src = Path(td) / "fixture.dts"
        out = Path(td) / "fixture.dtb"
        src.write_text("/dts-v1/;\n/ {\n%s\n};\n" % body, encoding="utf-8")
        r = subprocess.run([str(DTC), "-I", "dts", "-O", "dtb", "-o",
                            str(out), str(src)], capture_output=True, text=True)
        if r.returncode != 0:
            raise GateError("fixture compile failed: %s" % r.stderr.strip())
        return out.read_bytes()


def self_test():
    for label, (mode, should_pass, body) in FIXTURES.items():
        blob = compile_fixture(body)
        with tempfile.NamedTemporaryFile(suffix=".dtb") as fh:
            fh.write(blob)
            fh.flush()
            try:
                check(Path(fh.name), mode)
            except GateError:
                if should_pass:
                    raise GateError("self-test %s should PASS but failed"
                                    % label)
            else:
                if not should_pass:
                    raise GateError("self-test %s should FAIL but passed"
                                    % label)
    print("SD_DMAC_SELFTEST PASS")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dtb", type=Path)
    parser.add_argument("--mode", choices=("canonical", "hard"))
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()

    try:
        if args.self_test:
            self_test()
            return 0
        if not args.dtb or not args.mode:
            parser.error("--dtb and --mode are required without --self-test")
        result = check(args.dtb, args.mode)
    except GateError as exc:
        raise SystemExit("SD_DMAC_GATE FAIL: %s" % exc)

    print("SD_DMAC_GATE PASS (%s): %s" % (result, args.dtb))
    return 0


if __name__ == "__main__":
    sys.exit(main())
