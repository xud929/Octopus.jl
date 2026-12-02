#!/usr/bin/env python3
"""Compare two PROBE4B2 logs (extracted runner + probe prelude) block by block as multisets of probe lines.
Usage: compare_probe_4b2.py BEFORE.log AFTER.log
A block starts at the runner's "=== extracted: <title> (<file>) ===" line. Exit 1 on any difference."""
import sys, collections, re
def blocks(path):
    out = collections.OrderedDict(); cur = "(prelude)"; out[cur] = collections.Counter()
    for line in open(path, errors="replace"):
        m = re.match(r"=== extracted: (.*) \((.*)\) ===", line)
        if m:
            cur = m.group(1); out.setdefault(cur, collections.Counter()); continue
        if line.startswith("PROBE4B2 | "):
            out[cur][line.rstrip("\n")] += 1
    return out
a, b = blocks(sys.argv[1]), blocks(sys.argv[2])
bad = 0
for t in list(dict.fromkeys(list(a) + list(b))):
    ca, cb = a.get(t, collections.Counter()), b.get(t, collections.Counter())
    kinds = collections.Counter(l.split(" | ")[2] for l in ca.elements()) if ca else collections.Counter()
    status = "EQUAL" if ca == cb else "DIFFERENT"
    if ca != cb: bad += 1
    print(f"{status} lines={sum(ca.values())}/{sum(cb.values())} kinds={dict(kinds)} :: {t[:100]}")
    if ca != cb:
        for l in list((ca - cb).elements())[:5]: print("   only BEFORE:", l[:220])
        for l in list((cb - ca).elements())[:5]: print("   only AFTER: ", l[:220])
print(f"blocks compared {len(set(a)|set(b))}, different {bad}")
sys.exit(1 if bad else 0)
