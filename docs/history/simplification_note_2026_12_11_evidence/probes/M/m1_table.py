#!/usr/bin/env python3
# M1 table: the ROW lines of m1_measure.jl's output as a markdown table, and the answer to the owner's (8): per
# algorithm, on the instances whose kick reaches the Faddeeva function (w calls > 0 in the 256-bit run), the largest
# distance from exact over C_A max(envX, 1), and whether one algorithm on both backends would fit C_A.
# Usage: m1_table.py <m1 output>
import re, sys

def cell(s):
    return s.replace("|", "\\|")

rows = []
for line in open(sys.argv[1]):
    if not line.startswith("ROW |"):
        continue
    f = [s.strip() for s in line.split(" | ")]
    d = {"label": f[1], "T": f[2]}
    for part in f[3:]:
        m = re.match(r"^([a-zA-Z_]+)=(.*)$", part)
        if part.startswith("t_cpu="):
            for kv in part.split():
                k, v = kv.split("=")
                d[k] = v
        elif part.startswith("ref="):
            d["ref"] = part[4:]
        elif m:
            d[m.group(1)] = m.group(2)
        elif part.startswith("w=("):
            d["w"] = part[2:]
        elif part.startswith("alive="):
            d["alive"] = part[6:]
        elif re.match(r"^[A-F]( \(.*\))?$", part):
            d["cat"] = part
        else:
            d.setdefault("reason", part)
    rows.append(d)

def ratio(s):
    m = re.search(r"\(([0-9.e+-]+) x C_A", s or "")
    return float(m.group(1)) if m else None

print("| instance | T | turns | class bound | CPU (host erfcx) from exact | CUDA (Weideman N=32) from exact | CPU with Weideman | CPU with BBSCL table | CPU-CUDA | envT | envX | category | w(z) calls in the 256-bit run (series/asymptotic, max abs z) | 256-bit run (s) | 8 envX runs (s) |")
print("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
for d in rows:
    if "cpu" not in d:
        print(f"| {cell(d['label'])} | {d['T']} | | | ERROR {cell(d.get('reason', ''))} |||||||||||")
        continue
    w = d.get("w", "")
    m = re.search(r"taylor = (\d+), asym = (\d+), lower = (\d+), zmax = ([0-9.e+-]+)", w)
    wtxt = f"{m.group(1)}/{m.group(2)}, {float(m.group(4)):.3g}" if m else "-"
    print(f"| {cell(d['label'])} | {d['T']} | {d.get('t', '')} | {d.get('bound', '')} | {d['cpu']} | {d['gpu']} | {d.get('cpuW', '')} | {d.get('cpuB', '')} | "
          f"{d.get('cc', '')} | {d.get('envT', '')} | {d.get('envX', '')} | {d.get('cat', '')} | {wtxt} | {d.get('t_ref', '-')} | {d.get('t_envX', '-')} |")

print()
for T in ("Float64", "Float32"):
    faddeeva = [d for d in rows if d["T"] == T and "cpu" in d and re.search(r"taylor = (\d+), asym = (\d+)", d.get("w", "")) and
                sum(int(x) for x in re.search(r"taylor = (\d+), asym = (\d+)", d["w"]).groups()) > 0]
    print(f"{T}: {len(faddeeva)} instances whose 256-bit run evaluated w(z)")
    for key, name in (("cpu", "host erfcx (CPU arm)"), ("gpu", "device Weideman (CUDA arm)"), ("cpuW", "Weideman on the host (CPU arm)"),
                      ("cpuB", "BBSCL table on the host (CPU arm)")):
        rs = [(ratio(d.get(key)), d["label"]) for d in faddeeva if ratio(d.get(key)) is not None]
        if not rs:
            continue
        worst = max(rs)
        over = [l for r, l in rs if r > 1]
        print(f"  {name}: largest distance / (C_A max(envX,1)) = {worst[0]:.3g} ({worst[1]}); beyond C_A on {len(over)} of {len(rs)}: {'; '.join(over)}")
