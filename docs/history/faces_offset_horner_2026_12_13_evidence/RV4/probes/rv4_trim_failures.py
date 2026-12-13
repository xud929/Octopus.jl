# rv4_trim_failures.py <excerpt> [n] (reviewer RV4, 2026-12-13): an extracted run's excerpt cut to its header, its verdict
# lines and its first n failures (default 6) with their expression, values and context, the count of all failures
# stated; for a planted-defect run whose hundreds of failures would exceed the evidence directory's file size.
import sys

p = sys.argv[1]
n = int(sys.argv[2]) if len(sys.argv) > 2 else 6
L = open(p).read().splitlines()
head = [l for l in L if l.startswith("#") or "planted" in l or "block failed" in l or "FAILED" in l
        or "finished" in l or l.startswith("===")]
fails = [i for i, l in enumerate(L) if "Test Failed" in l]
keep = []
for i in fails[:n]:
    keep.extend(L[i:i + 4])
out = head + ["# the first %d of %d failures (each with its expression, values and context):" % (min(n, len(fails)), len(fails))] + keep
open(p, "w").write("\n".join(out) + "\n")
