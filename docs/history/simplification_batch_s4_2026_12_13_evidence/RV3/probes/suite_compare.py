# suite_compare.py <excerpt A> <excerpt B> (reviewer RV3, 2026-12-13): two accounting excerpts of suite_excerpt.py
# compared testset by testset: the Test Summary rows' counts (Pass, Fail, Error, Broken, Total, read from the row's
# numbers), the titles in one excerpt only, the rows whose counts differ, the totals, the gate's units and exactly-once
# lines and the NAMED counts of each. Usage: python3 -I suite_compare.py <A> <B>
import re
import sys


def rows(path):
    out, extra, seen = {}, [], 0
    for l in open(path, errors="replace"):
        l = l.rstrip("\n")
        if l.startswith("SUMMARY "):
            body = l[len("SUMMARY "):]
            if "|" not in body:
                continue
            title, nums = body.rsplit("|", 1)
            ints = [int(x) for x in re.findall(r"(?<![\d.])(\d+)(?![\d.]*[ms])", nums)]
            seen += 1
            out[title.strip()] = ints   # a title printed twice (once per worker) is kept once
        elif "units expected" in l or l.startswith("NAMED counts") or "Testing Octopus" in l or l.startswith("# exit"):
            extra.append(l.strip()[:200])
    extra.append(f"Test Summary rows printed {seen}, distinct titles {len(out)}")
    return out, extra


a, ea = rows(sys.argv[1])
b, eb = rows(sys.argv[2])
print("# A:", sys.argv[1])
print("# B:", sys.argv[2])
only_a = [t for t in a if t not in b]
only_b = [t for t in b if t not in a]
print(f"rows: A {len(a)}, B {len(b)}; only in A {len(only_a)}, only in B {len(only_b)}")
for t in only_a:
    print("  only A:", t[:200], a[t])
for t in only_b:
    print("  only B:", t[:200], b[t])
for t in a:
    if t in b and a[t] != b[t]:
        print("  counts differ:", t[:160], "A", a[t], "B", b[t])
tot = lambda d: sum(v[-1] for v in d.values() if v)
print(f"totals (each row's last count, its Total): A {tot(a)}, B {tot(b)}")
for x in ea:
    print("A |", x)
for x in eb:
    print("B |", x)
