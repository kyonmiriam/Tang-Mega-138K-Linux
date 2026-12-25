#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# Author: Rosemary_HSN
import sys
from pathlib import Path
cfg = Path(sys.argv[1])
frag = Path(sys.argv[2])
fv = {}
for ln in frag.read_text().splitlines():
    ln = ln.strip()
    if not ln or ln.startswith('#'):
        continue
    k, _, v = ln.partition('=')
    fv[k] = v
out = []
seen = set()
for ln in cfg.read_text().splitlines():
    s = ln.strip()
    if s.startswith('BR2_') and '=' in s:
        k = s.split('=', 1)[0]
        if k in fv:
            if k not in seen:
                out.append(f'{k}={fv[k]}')
                seen.add(k)
            continue
    if s.startswith('# BR2_') and s.endswith(' is not set'):
        k = s[2:-11].strip()
        if k in fv:
            if k not in seen:
                out.append(f'{k}={fv[k]}')
                seen.add(k)
            continue
    out.append(ln)
for k, v in fv.items():
    if k not in seen:
        out.append(f'{k}={v}')
cfg.write_text('\n'.join(out) + '\n')
print(f'applied {len(fv)} symbols to {cfg}')
