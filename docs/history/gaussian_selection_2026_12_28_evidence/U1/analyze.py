"""Use python3 analyze.py rejoin.txt [replay.txt] to verify and summarize the saved data."""
from collections import defaultdict
import csv
from statistics import median
from sys import argv

def span(xs):
    return f"{median(xs):.3f} [{min(xs):.3f}, {max(xs):.3f}]"


def device(path):
    rows = defaultdict(dict)
    digests = {}
    modes = []
    passed = False
    with open(path) as source:
        for line in source:
            passed |= line.startswith("# PASS same six-coordinate digests")
            if line.startswith("# SASS"):
                modes.append(line.split()[2])
                print(line.strip())
            if not line[:1].isdigit():
                continue
            q = line.strip().split("\t")
            assert len(q)==9
            r, m, eta, synthetic, fraction, order, ns, samples, digest = q
            vals = [float(v) for v in samples.split(",")]
            assert len(vals)==7 and float(ns)==median(vals)
            assert digests.setdefault((eta, synthetic, fraction),digest)==digest
            lab=(eta,synthetic,fraction,order)
            assert (m,r) not in rows[lab]
            rows[lab][m,r]=float(ns)
    assert passed and len(set(modes))==5 and len(rows)==12
    print("ns per particle. Five medians of seven timings in rotated order.")
    print("eta synthetic CF-only order | "+" | ".join(modes))
    for lab,arms in sorted(rows.items()):
        assert len(arms)==25
        print(" ".join(lab)+" | "+" | ".join(
            span([arms[m,str(i)] for i in range(1,6)]) for m in modes))


def timing(path):
    rows = defaultdict(list)
    with open(path) as source:
        data = source.readlines()
        assert any(l.startswith("# PASS every 100-turn") for l in data)
        for row in csv.DictReader(l for l in data if l[:1].isdigit() or l.startswith('round,')):
            if int(row["i"])<=3:
                continue
            method=row.pop("mode")
            rows[method].append({k:float(v) for k,v in row.items()})
    assert set(rows)=={"whole","native","worker","direct"}
    for mode,arm in rows.items():
        assert len(arm)==8*7
        print(mode,"round medians in ms after discarding three warm-ups")
        print("wall, wall-kernel, caller CPU, setup, upload, launch, wait+reduction-kernel, kernel, cpu, C6, C6us, freq(kHz)")
        for i in range(1,9):
            pts=[r for r in arm if int(r["round"])==i]
            assert len(pts)==7
            vals=[[r["wall_ms"],r["wall_ms"]-r["kernel_ms"],r["cpu_ms"],r["setup_ms"],
                  r["upload_ms"],r["launch_ms"],r["wait_ms"]+r["reduction_ms"]-r["kernel_ms"],
                  r["kernel_ms"],r["cpu_start"],r["c6_count"],r["c6_us"],r["freq_start"]] for r in pts]
            print(" ".join("-" if mode=="whole" and j in (1,3,4,5,6,7) else f"{median(xs):.3f}"
                           for j,xs in enumerate(zip(*vals))))
        for key in ("wall_ms", "cpu_ms", "c6_count", "freq_start"):
            print(key,span([r[key] for r in arm]))
        if mode!="whole":
            print("wall-kernel",span([r["wall_ms"]-r["kernel_ms"] for r in arm]))
        print("nonzero jit/gc",sum(r["jit_ms"]>0 or r["gc_ms"]>0 for r in arm),
              "CPU at end differs",sum(r["cpu_start"]!=r["cpu_end"] for r in arm))

if __name__=="__main__":
    device(argv[1])
    if len(argv)>2:
        timing(argv[2])
