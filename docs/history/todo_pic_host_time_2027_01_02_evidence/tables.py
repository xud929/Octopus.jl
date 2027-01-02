"""Tables of the 70.1 record, read from the raw files beside this script. python3 -I -B tables.py
A window is ten turns, eight in ab64. Stage times exclude the collector, which has its own column."""
import re, statistics as st
from collections import defaultdict
from pathlib import Path
E = Path(__file__).resolve().parent
rows = lambda name: [line.split("\t") for line in (E / name).read_text().splitlines()]
med = st.median

def windows(name):
    out = defaultdict(dict)
    for f in rows(name):
        if f[0] == "window" and int(f[1]) > 0:
            out[f[2]][int(f[1])] = {k: float(v) for k, v in (x.rsplit(" ", 1) for x in f[3:])}
    return out

GROUPS = (("slicing and ordered copy", r"(load|slice): "), ("bounds", r"bounds: (?!meshes)"),
          ("meshes and Green lookup", r"bounds: meshes|green: "), ("luminosity", r"lumi: "),
          ("deposit, transforms, derivative", r"(field|fft): "), ("kick", r"kick: "), ("write back", r"store: "),
          ("bookkeeping", r"(batch|collide|turn): "))

def account(name):
    d = defaultdict(lambda: defaultdict(lambda: [0.0] * 4))
    for r, arm, _, key, n, ns, gc, col, b in rows(name)[1:]:
        if arm != "stamped":
            continue
        group = next((g for g, p in GROUPS if re.match(p, key)), "bookkeeping")
        v, own = d[int(r)][group], (int(ns) - int(gc)) / 1e7
        v[0] += own; v[1] += own if "WAIT" in key else 0; v[2] += int(gc) / 1e7; v[3] += int(b) / 1e7
    return d

for name in ("account3", "account_fix"):
    d = account(name + "-stamps.tsv")
    print(f"\n{name}: {len(d)} windows, medians per turn\nstage | host ms | waiting ms | collector ms | host MB")
    for g, _ in GROUPS:
        print(g, *(f"{med(w[g][i] for w in d.values()):.2f}" for i in range(4)), sep=" | ")
    print("turn", *(f"{med(sum(v[i] for v in w.values()) for w in d.values()):.2f}" for i in range(4)), sep=" | ")
    w = windows(name + ".tsv"); both = sorted(set(w["plain"]) & set(w["stamped"]))
    gap = [sum(v[0] + v[2] for v in d[r].values()) - w["stamped"][r]["turns"] for r in d]
    bias = [100 * (w["stamped"][r]["wall"] / w["plain"][r]["wall"] - 1) for r in both]
    print(f"stamps minus recorded turn, ms: {med(gap):.2f} [{min(gap):.2f}, {max(gap):.2f}]; stamped against plain windows, %: "
          f"{med(bias):.1f} [{min(bias):.1f}, {max(bias):.1f}]")

for name in ("ab32", "ab64", "mesh256", "hybrid32"):
    w = windows(name + ".tsv")
    print(f"\n{name}: arm | windows | wall ms [range] | collector ms | collections | host MB | change % (odd, even rounds)")
    for arm, x in w.items():
        col = lambda k: [v[k] for v in x.values()]
        c = {r: 100 * (x[r]["wall"] / w["old"][r]["wall"] - 1) for r in x if r in w["old"]}
        change = "" if arm == "old" else (f"{med(c.values()):.1f} ({med(v for r, v in c.items() if r % 2):.1f}, "
                                          f"{med(v for r, v in c.items() if not r % 2):.1f}), {sum(v < 0 for v in c.values())} of {len(c)} faster")
        print(arm, len(x), f"{med(col('wall')):.1f} [{min(col('wall')):.1f}, {max(col('wall')):.1f}]",
              f"{med(col('gc')):.1f}", f"{med(col('ngc')):.2f}", f"{med(col('MB')):.1f}", change, sep=" | ")

busy = defaultdict(list)
for f in rows("trace_fix.tsv"):
    if f[0] == "trace":
        busy[f[2], f[3]].append(float(f[6].split()[1]))
print("\ntrace_fix: device ms per turn", *(f"{k[0]} {k[1]} {min(v):.1f} to {max(v):.1f}" for k, v in busy.items()), sep="\n")
