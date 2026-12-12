#!/usr/bin/env python3
"""Unit U5, part A (2026-12-11): re-record the stored fingerprint table's MOVED rows only.

usage: u5_rerecord_digests.py <stored.tsv> <base digests.tsv> <after digests.tsv> <out.tsv> <header addendum line>

Every stored row is checked against the base run (the base must reproduce the table, else nothing is written);
a row whose after-digest differs from the base's is replaced by the after-run's row, every other row is kept as
it stands. The addendum line is inserted after the existing header lines. Prints each replaced row's key.
"""
import sys

def rows(path):
    out = {}
    for line in open(path):
        if line.startswith("#") or not line.strip():
            continue
        f = line.rstrip("\n").split("\t")
        out[(f[0], f[1], f[2])] = f
    return out

stored_path, base_path, after_path, out_path, addendum = sys.argv[1:6]
base, after = rows(base_path), rows(after_path)
lines = open(stored_path).read().splitlines()
header = [l for l in lines if l.startswith("#")]
body = [l for l in lines if not l.startswith("#") and l.strip()]
mismatch, replaced, kept = [], [], 0
new_body = []
for l in body:
    f = l.split("\t")
    k = (f[0], f[1], f[2])
    b = base.get(k)
    if b is None or b[3] != f[3]:
        mismatch.append(k)
    a = after.get(k)
    if a is not None and b is not None and a[3] != b[3]:
        new_body.append("\t".join(a))
        replaced.append(k)
    else:
        new_body.append(l)
        kept += 1
if mismatch:
    print("the base does not reproduce the stored table on:", mismatch)
    sys.exit(1)
cols = [i for i, l in enumerate(header) if l.startswith("# columns")]
at = cols[0] if cols else len(header)
header = header[:at] + ["# " + addendum] + header[at:]
open(out_path, "w").write("\n".join(header + new_body) + "\n")
for k in replaced:
    print("replaced", "\t".join(k))
print(f"{len(replaced)} rows re-recorded, {kept} kept, {len(body)} in all")
