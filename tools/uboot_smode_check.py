#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
"""Fail-closed S-mode gate for every AE350 U-Boot build.

A Linux-bootable AE350 U-Boot must be an S-mode payload with SBI support:
  * CONFIG_RISCV_SMODE=y
  * CONFIG_RISCV_MMODE is not set
  * CONFIG_SBI=y

An M-mode U-Boot cannot hand off to an S-mode Linux kernel correctly (the
handoff traps early). This gate is mandatory before flashing/booting a
U-Boot image or assembling the SD boot payload.

Usage:
    python3 tools/uboot_smode_check.py --config path/to/.config \
        --binary path/to/u-boot.bin --manifest path/to/u-boot.manifest
    python3 tools/uboot_smode_check.py --self-test

The manifest binds the exact `.config` and `u-boot.bin` hashes:
    config_sha256=<sha256 of .config>
    binary_sha256=<sha256 of u-boot.bin>
"""
import argparse
import re
import sys

SET_RE = re.compile(r"^(CONFIG_[A-Z0-9_]+)=(.*)$")
UNSET_RE = re.compile(r"^# (CONFIG_[A-Z0-9_]+) is not set$")


class GateError(Exception):
    pass


def parse_config(text):
    values = {}
    for line in text.splitlines():
        line = line.strip()
        m = SET_RE.match(line)
        if m:
            values[m.group(1)] = m.group(2)
            continue
        m = UNSET_RE.match(line)
        if m:
            values[m.group(1)] = None
    return values


def check_config(text):
    cfg = parse_config(text)
    errors = []
    if cfg.get("CONFIG_RISCV_SMODE") != "y":
        errors.append("CONFIG_RISCV_SMODE is not y")
    if "CONFIG_RISCV_MMODE" not in cfg or cfg["CONFIG_RISCV_MMODE"] is not None:
        errors.append("CONFIG_RISCV_MMODE is missing or set (must be explicitly unset)")
    if cfg.get("CONFIG_SBI") != "y":
        errors.append("CONFIG_SBI is not y")
    return errors


def check_binary(data):
    """Banner sanity only; the parsed .config is the mode authority."""
    if not data:
        return ["u-boot.bin is empty"]
    if b"U-Boot " not in data and b"U-Boot" not in data:
        return ["u-boot.bin has no U-Boot banner"]
    return []


def check_manifest(text, config_bytes, binary_bytes):
    values = {}
    for line in text.splitlines():
        if "=" in line:
            key, value = line.split("=", 1)
            values[key.strip()] = value.strip()
    expected_config = values.get("config_sha256")
    expected_binary = values.get("binary_sha256")
    if not expected_config or not expected_binary:
        return ["manifest is missing config_sha256 or binary_sha256"]
    import hashlib
    actual_config = hashlib.sha256(config_bytes).hexdigest()
    actual_binary = hashlib.sha256(binary_bytes).hexdigest()
    errors = []
    if actual_config != expected_config:
        errors.append("config sha256 does not match manifest")
    if actual_binary != expected_binary:
        errors.append("binary sha256 does not match manifest")
    return errors


def self_test():
    good = (
        "CONFIG_RISCV_SMODE=y\n"
        "# CONFIG_RISCV_MMODE is not set\n"
        "CONFIG_SBI=y\n"
    )
    bad_cases = {
        "mmode": (
            "# CONFIG_RISCV_SMODE is not set\n"
            "CONFIG_RISCV_MMODE=y\n"
            "CONFIG_SBI=y\n"
        ),
        "missing-smode": "CONFIG_SBI=y\n",
        "missing-mmode-line": (
            "CONFIG_RISCV_SMODE=y\n"
            "CONFIG_SBI=y\n"
        ),
        "missing-sbi": (
            "CONFIG_RISCV_SMODE=y\n"
            "# CONFIG_RISCV_MMODE is not set\n"
        ),
        "mmode-and-smode": (
            "CONFIG_RISCV_SMODE=y\n"
            "CONFIG_RISCV_MMODE=y\n"
            "CONFIG_SBI=y\n"
        ),
    }
    if check_config(good):
        raise AssertionError("valid S-mode config rejected")
    for name, text in bad_cases.items():
        if not check_config(text):
            raise AssertionError("bad config accepted: " + name)
    if check_binary(b"U-Boot 2025.01\x00"):
        raise AssertionError("valid binary rejected")
    if not check_binary(b"\x00" * 32):
        raise AssertionError("empty banner binary accepted")
    print("SELFTEST_PASS", 1 + len(bad_cases), "config cases + 2 binary cases")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", required=False)
    parser.add_argument("--binary", required=False)
    parser.add_argument("--manifest", required=False)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args(argv)

    if args.self_test:
        return self_test()
    if not args.config or not args.binary or not args.manifest:
        parser.error("--config, --binary and --manifest are required unless --self-test")

    config_bytes = open(args.config, "rb").read()
    binary_bytes = open(args.binary, "rb").read()
    manifest_text = open(args.manifest, encoding="utf-8").read()
    errors = check_config(config_bytes.decode("utf-8"))
    errors.extend(check_binary(binary_bytes))
    errors.extend(check_manifest(manifest_text, config_bytes, binary_bytes))
    if errors:
        for error in errors:
            print("FAIL: " + error, file=sys.stderr)
        return 1
    print("PASS: S-mode U-Boot config and binary")
    return 0


if __name__ == "__main__":
    sys.exit(main())
