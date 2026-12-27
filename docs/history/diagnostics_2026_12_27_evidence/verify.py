"""Summarize small receipts in the current evidence directory. Python 3.11."""
import csv
from pathlib import Path
from statistics import median
from collections import defaultdict

here = Path(__file__).resolve().parent


def table(name):
    with (here / name).open() as stream:
        return list(csv.reader(stream, delimiter="\t"))


def rows(name, tag):
    return [r for r in table(name) if r[0] == tag]


# Check both the historical values and the signed controls of the new probe.
gradient = table("../numerical_2026_12_26_evidence/gradient.tsv")
ring = table("ring_rounding.tsv")[1:]
base = {(n, k): ratio for n, k, ratio, *_ in gradient}
actual = {(n, k): ratio for n, k, ratio, *_ in ring}
assert len(actual) == len(ring) == 48 and len(base) == 18 and base.items() <= actual.items()
for n in ("8", "32"):
    print("ring", n, *(f"{k}={r}" for (s, k), r in actual.items() if s == n))


def inputs(name):
    return {tuple(r[1:4]): r[4:] for r in rows(name, "input")}


def sorted_runs(name):
    return {tuple(r[1:4]): r[5:] for r in rows(name, "repeat") if r[4] == "sorted"}


gpu = "gpu.tsv"
assert len(inputs(gpu)) == len(sorted_runs(gpu)) == 8
assert inputs(gpu) == inputs("unit-gpu.tsv") and sorted_runs(gpu) == sorted_runs("unit-gpu.tsv")
assert all(r[:3] == ["32", "1", "1"] for r in sorted_runs(gpu).values())
assert len(rows(gpu, "timing")) == len(rows(gpu, "repeat")) == 16
for r in rows(gpu, "timing"):
    a, b = [[float(x) for x in next(row for row in rows(gpu, tag) if row[1:5] == r[1:5])[5:]]
            for tag in ("atomic_us", "sorted_us")]
    assert len(a) == len(b) == int(r[5])
    assert (median(a), median(b), median(y / x for x, y in zip(a, b))) == tuple(map(float, r[7:10]))
    if r[4] == "plane":
        print("plane", *r[1:4], *r[7:10])
for precision in ("Float32", "Float64"):
    for method in ("atomic", "sorted"):
        values = [r for r in rows(gpu, "repeat") if r[2] == precision and r[4] == method]
        print(precision, method, "max relative error", max(float(v) for r in values for v in r[12:16]),
              "max mass discrepancy", max(float(r[16]) for r in values))
print("minimum shifted-grid error", min(float(r[-1]) for r in rows(gpu, "shift")))


groups = defaultdict(list)
for case, t, rep, beam, col, n, locked, asc, desc, digest in table("lock-order.tsv"):
    assert n == "27"
    groups[case, t, beam, col].append((float(locked), asc, desc, digest))
assert len(groups) == 96
assert all(len(g) == 8 and len({v[1:] for v in g}) == 1 for g in groups.values())
spread = [max(x) - min(x) for g in groups.values() for x in [[v[0] for v in g]]]
print("lock order", len(groups), "varied", sum(d > 0 for d in spread), "spread", max(spread))
assert [r[3] for r in rows("old.tsv", "state")] == [r[3] for r in rows("new.tsv", "state")]
for arm in ("old", "new"):
    for _, size, same, digest, storage, allocated in rows(arm + ".tsv", "state"):
        assert (same == "true") == (arm == "new")
        data = [float(r[3]) for r in rows(arm + ".tsv", "block") if r[1] == size]
        assert len(data) == 11
        print("recorder", arm, size, "bytes", storage, allocated, "median us", median(data))


def task(arm):
    data = rows("task-" + arm + ".tsv", "sample")
    assert [int(r[1]) for r in data] == list(range(12)) * 2
    warm = [r for r in data if r[1] != "0"]
    t = [float(r[2]) for r in warm]
    print("two-turn windows", arm, "seconds min/median/max", min(t), median(t), max(t),
          "median bytes", median(int(r[3]) for r in warm))
    return [r[4:] for r in data]


assert task("old") == task("new")
print("All paired luminosity and final coordinate digests agree.")
