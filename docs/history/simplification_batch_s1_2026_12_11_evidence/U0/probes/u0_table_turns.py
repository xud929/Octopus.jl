#!/usr/bin/env python3
"""U0, C4 part 2: the instance table's turns (tree 65d772b): for every census instance-precision, the largest turn count
up to its turns (3 unless stated) at which it survives: its CPU beam (N = 2000, the census's alive_cpu per turn; the
reference's and CUDA's beside) keeps every particle AND, for a single lattice magnet, the note's five-probe check
(u0_run.jl U0_MODE=survival, surv_table.surv.tsv) reads at most the threshold TH. Prints every instance whose turns
fall below its stated turns, and the count per reason. Usage: u0_table_turns.py TH tag1 [tag2 ...]"""
import sys, re, ast
TH = float(sys.argv[1])
D = "/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/U0"
q = {}
for line in open(D + "/surv_table.surv.tsv"):
    if line.startswith("#") or line.startswith("label"):
        continue
    p = line.rstrip("\n").split("\t")
    if len(p) < 5 or p[2] == "BUILD FAILED":
        continue
    q[(p[0], p[1])] = [float("inf") if v == "inf" else float(v) for v in p[3].split(",")]


def dict_of(s):
    if s in ("-", "nothing", ""):
        return None
    m = re.findall(r"(\d+) => (\d+)", s)
    return {int(a): int(b) for a, b in m}


print(f"# u0_table_turns.py {' '.join(sys.argv[1:])}: threshold {TH} on the five-probe check (lattice magnets), beams at N = 2000")
n = 0; short = []
for tag in sys.argv[2:]:
    hdr = None
    for line in open(f"{D}/{tag}.inst.tsv"):
        if line.startswith("#"):
            continue
        p = line.rstrip("\n").split("\t")
        if hdr is None:
            hdr = p; continue
        r = dict(zip(hdr, p))
        if r["N"] != "2000" or r["error"] != "-":
            continue
        n += 1
        turns = int(r["turns"])
        ac, ag, ar = dict_of(r["alive_cpu"]), dict_of(r["alive_gpu"]), dict_of(r["alive_ref"])
        qq = q.get((r["label"], r["T"]))
        best = 0
        why = []
        for t in range(1, turns + 1):
            ok = True
            if ac is not None and t in ac and ac[t] < 2000:
                ok = False; why.append(f"t{t} CPU beam {ac[t]}/2000")
            if qq is not None and t <= len(qq) and not (qq[t - 1] <= TH):
                ok = False; why.append(f"t{t} probe check {qq[t-1]:.3g} > {TH}")
            if not ok:
                break
            best = t
        if best < turns:
            short.append((r["label"], r["T"], turns, best, "; ".join(why),
                          f"alive cpu {ac} gpu {ag} ref {ar}"))
print(f"{n} instance-precisions; {len(short)} survive fewer turns than stated:")
for lab, T, turns, best, why, al in short:
    print(f"  {lab} [{T}]: stated {turns}, survives {best} ({why}) | {al}")
