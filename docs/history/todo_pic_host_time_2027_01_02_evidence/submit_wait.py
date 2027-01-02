"""Kick submission and the wait behind it, by batch width. python3 -I -B submit_wait.py"""
import statistics as st
from collections import defaultdict
from pathlib import Path
E = Path(__file__).resolve().parent
for name in ("account3", "account_fix"):
    d = defaultdict(lambda: defaultdict(lambda: [0, 0]))
    for line in (E / (name + "-stamps.tsv")).read_text().splitlines()[1:]:
        r, arm, width, key, n, ns, gc, col, b = line.split("\t")
        if arm == "stamped" and key in ("kick: pair submit", "kick: WAIT"):
            v = d[int(width), key][int(r)]; v[0] += int(n); v[1] += int(ns) - int(gc)
    each = lambda w, key: st.median(v[1] / v[0] / 1e3 for v in d[w, key].values())
    print(name, "width: us per submission, us of the wait behind the batch")
    print("  " + "; ".join(f"{w}: {each(w, 'kick: pair submit'):.0f}, {each(w, 'kick: WAIT'):.0f}" for w in sorted({k[0] for k in d}) if (w, "kick: WAIT") in d))
