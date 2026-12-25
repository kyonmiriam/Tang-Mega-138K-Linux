#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
"""Fail-closed RXV-disabled gate for the default SD boot DTBs.

Default SD boot images must not bind the experimental RXV SDHCI.  This gate
accepts a DTB whose ``mmc@f8002000`` node is absent (non-RXV image) or present
with an explicit ``status = "disabled"``.  An enabled/missing-status node, or
an unreadable DTB, fails closed.  Dedicated RXV test DTBs use a separate
profile.

Usage:
    python3 tools/dtb_rxv_require.py --dtb <canonical.dtb>
    python3 tools/dtb_rxv_require.py --dtb <dtb> --self-test
"""
import argparse
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

DTC = Path(os.environ.get("DTC", "dtc"))


class GateError(Exception):
    pass


def node_body(text, name):
    m = re.search(r"(?m)^\s*(?:[A-Za-z_][\w-]*:\s*)?" + re.escape(name) + r"\s*\{", text)
    if not m:
        return ""
    start = text.index("{", m.start())
    depth = 0
    for i in range(start, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return text[start + 1:i]
    raise GateError("unbalanced DTS node %s" % name)


def decompile(path):
    r = subprocess.run([str(DTC), "-I", "dtb", "-O", "dts", str(path)],
                       capture_output=True, text=True)
    if r.returncode != 0:
        raise GateError("dtc decompile failed: %s" % r.stderr.strip())
    return r.stdout


def minimal_fdt(status="okay"):
    """Small DTB with an eth node plus mmc@f8002000 for self-test fixtures."""
    st = "" if status is None else 'status = "%s";' % status
    dts = ('/dts-v1/;\n/ {\n'
           'ethernet@e8000000 { compatible = "litex,liteeth"; status = "okay"; };\n'
           'mmc@f8002000 { compatible = "arasan,sdhci-8.9a"; reg = <0xf8002000 0x1000>; %s };\n'
           '};\n' % st)
    with tempfile.TemporaryDirectory() as td:
        src = Path(td) / "m.dts"
        out = Path(td) / "m.dtb"
        src.write_text(dts)
        r = subprocess.run([str(DTC), "-I", "dts", "-O", "dtb", "-o",
                            str(out), str(src)], capture_output=True, text=True)
        if r.returncode != 0:
            raise GateError("minimal_fdt compile failed: %s" % r.stderr.strip())
        return out.read_bytes()


def require_disabled_blob(blob):
    with tempfile.NamedTemporaryFile(suffix=".dtb") as fh:
        fh.write(blob)
        fh.flush()
        return require_disabled(Path(fh.name))


def _nodes(text):
    for match in re.finditer(r"(?m)^\s*(?:[A-Za-z_][\w-]*:\s*)?[^\s{}]+\s*\{", text):
        start = text.index("{", match.start())
        depth = 0
        for i in range(start, len(text)):
            if text[i] == "{":
                depth += 1
            elif text[i] == "}":
                depth -= 1
                if depth == 0:
                    yield text[match.start():i + 1], text[start + 1:i]
                    break


def require_disabled(path):
    text = decompile(path)
    found = False
    for header, body in _nodes(text):
        direct = body.split("{", 1)[0]
        if ("arasan,sdhci-8.9a" not in direct
                or not re.search(r"reg\s*=\s*<0x0*f8002000\b", direct)):
            continue
        found = True
        status = re.search(r'status\s*=\s*"([^"]*)"', direct)
        if status is None:
            raise GateError("RXV controller has no direct status; fail closed")
        if status.group(1) != "disabled":
            raise GateError('RXV controller status is "%s"; default SD DTB must keep RXV disabled'
                            % status.group(1))
    return "disabled" if found else "absent"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dtb", type=Path, required=True)
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args()
    if not args.dtb.is_file():
        raise SystemExit("missing DTB: %s" % args.dtb)
    try:
        result = require_disabled(args.dtb)
    except GateError as exc:
        raise SystemExit("RXV_DISABLED_GATE FAIL: %s" % exc)
    print("RXV_DISABLED_GATE PASS (%s): %s" % (result, args.dtb))

    if args.self_test:
        text = decompile(args.dtb)
        body = node_body(text, "mmc@f8002000")
        if not body:
            raise SystemExit("SELFTEST FAIL: fixture has no mmc@f8002000 node")
        if body:
            for label, repl in (
                ("rxv-enabled", body.replace('status = "disabled"',
                                             'status = "okay"', 1)),
                ("rxv-status-missing", body.replace('status = "disabled";', "", 1)),
            ):
                mutated = text.replace(body, repl, 1)
                with tempfile.TemporaryDirectory() as td:
                    dts = Path(td) / "m.dts"
                    dtb = Path(td) / "m.dtb"
                    dts.write_text(mutated)
                    r = subprocess.run([str(DTC), "-I", "dts", "-O", "dtb",
                                        "-o", str(dtb), str(dts)],
                                       capture_output=True, text=True)
                    if r.returncode != 0:
                        raise SystemExit("self-test compile failed: %s" % r.stderr)
                    try:
                        require_disabled(dtb)
                    except GateError:
                        print("SELFTEST_%s=REJECTED" % label.upper())
                    else:
                        raise SystemExit("SELFTEST_%s=NOT_REJECTED" % label.upper())
        print("SELFTEST PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
