#!/usr/bin/env python3
"""Compare two directories of TOML records (the ramp and acceleration instruments) value for value.
Usage: compare_toml_dirs.py OLD NEW [--ignore key,key,...]
Every *.toml present in either directory is compared after parsing; a key named in --ignore is
dropped at any depth (timings, allocation bytes, the driver hash, the out= path). Floats compare
exactly (NaN equal to NaN). Prints one line per differing path and a verdict; exit 1 on any difference
or on a file present on one side only."""
import math, sys, tomllib
from pathlib import Path

def load(p):
    with open(p, "rb") as f:
        return tomllib.load(f)

def walk(a, b, path, ignore, out):
    if isinstance(a, dict) and isinstance(b, dict):
        for k in sorted(set(a) | set(b)):
            if k in ignore:
                continue
            if k not in a or k not in b:
                out.append(f"{path}/{k}: present only in {'NEW' if k not in a else 'OLD'}")
                continue
            walk(a[k], b[k], f"{path}/{k}", ignore, out)
    elif isinstance(a, list) and isinstance(b, list):
        if len(a) != len(b):
            out.append(f"{path}: length {len(a)} != {len(b)}")
            return
        for i, (x, y) in enumerate(zip(a, b)):
            walk(x, y, f"{path}[{i}]", ignore, out)
    elif isinstance(a, float) and isinstance(b, float):
        if not (a == b or (math.isnan(a) and math.isnan(b))):
            out.append(f"{path}: {a!r} != {b!r}")
    elif type(a) is not type(b) or a != b:
        out.append(f"{path}: {a!r} != {b!r}"[:400])

def main():
    args = sys.argv[1:]
    ignore = set()
    if "--ignore" in args:
        i = args.index("--ignore"); ignore = set(args[i + 1].split(",")); del args[i:i + 2]
    old, new = map(Path, args)
    names = sorted({p.name for p in old.glob("*.toml")} | {p.name for p in new.glob("*.toml")})
    diffs, compared = [], 0
    for n in names:
        if not (old / n).exists() or not (new / n).exists():
            diffs.append(f"{n}: present only in {'OLD' if (old / n).exists() else 'NEW'}")
            continue
        out = []
        walk(load(old / n), load(new / n), n, ignore, out)
        compared += 1
        diffs.extend(out)
    for d in diffs:
        print("DIFF", d)
    print(f"compared {compared} files ({len(names)} names), ignored keys {sorted(ignore)}: "
          f"{'EQUAL' if not diffs else str(len(diffs)) + ' DIFFERENCES'}")
    sys.exit(1 if diffs else 0)

main()
