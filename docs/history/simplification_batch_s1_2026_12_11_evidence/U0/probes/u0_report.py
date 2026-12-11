#!/usr/bin/env python3
"""U0's census report (tree 65d772b): from the census runs' raw numbers (u0_post.load) and the regime table's dump
(rows_dump.tsv), print the deliverables of the brief's C1/C2: category counts per metric, the verdicts the metric moves,
the B list in the new metric at every judged turn, G's failures at 1 and the turns, the untouched check's reds, the
references with no route or failing a verification, the hook's checks, and the per-row reading the row rule needs.
Usage: u0_report.py <N> tag1 [tag2 ...]"""
import sys, math, collections
sys.path.insert(0, "/tmp/claude-octopus-sb1/U0/probes")
from u0_post import load, COORDS, eps, ca

N = int(sys.argv[1])
insts, rows, J = load(sys.argv[2:])
keys = sorted(k for k in J if k[2] == N)
print(f"# u0_report.py {' '.join(sys.argv[1:])}: {len(keys)} judged instance-precisions at N = {N}; "
      f"{sum(1 for k in insts if k[2] == N)} measured")


def last(k):
    return max(J[k])


def short(s, n=70):
    return s if len(s) <= n else s[: n - 3] + "..."


# ---- the measured records with an error, no reference, or a failed verification
print("\n== records with an error (not judged)")
for k, inst in sorted(insts.items()):
    if k[2] == N and inst["error"] != "-":
        print(f"  {k[0]} [{k[1]}]: {inst['error']}")
print("\n== no 256-bit reference (no route)")
for k, inst in sorted(insts.items()):
    if k[2] == N and inst["error"] == "-" and inst["ref"] != "big256":
        print(f"  {k[0]} [{k[1]}]: {inst['ref_check']}")
print("\n== references failing a verification (leaf, nudge, 512-bit)")
for k, inst in sorted(insts.items()):
    if k[2] == N and inst["ref"] == "big256" and inst["ref_ok"] != "true":
        print(f"  {k[0]} [{k[1]}]: {inst['ref_check']}")
print("\n== the hook's checks (op exits recorded; the hooked reference's first 16 particles bitwise an unhooked run)")
bad = [(k, i) for k, i in insts.items() if k[2] == N and i["ref"] == "big256" and (i["hook_bitwise"] != "true" or i["hook_ops"] in ("0",))]
print(f"  {sum(1 for k, i in insts.items() if k[2] == N and i['ref'] == 'big256')} references; hook mismatches or no op exits: {len(bad)}")
for k, i in bad:
    print(f"  {k[0]} [{k[1]}]: hook_ops {i['hook_ops']}, bitwise {i['hook_bitwise']}, task_managed {i['task_managed']}")

# ---- category counts
print("\n== categories at the instance's turns (worst over coordinates), per metric: today64 = today's scale with the triage's flat 64;"
      " today = today's scale with C_A(P); new = the element-boundary scale with C_A(P)")
for T in ("Float64", "Float32"):
    for m in ("today64", "today", "new"):
        c = collections.Counter(J[k][last(k)][m]["cat"] for k in keys if k[1] == T)
        c1 = collections.Counter(J[k][1][m]["cat"] for k in keys if k[1] == T and 1 in J[k])
        print(f"  {T} {m:8s} at the turns: {dict(sorted(c.items()))}; at 1 turn: {dict(sorted(c1.items()))}")

# ---- the verdicts the metric moves
print("\n== the verdicts the metric moves (today with C_A(P) -> new), at any judged turn; and today64 -> new at the turns")
for k in keys:
    for t in sorted(J[k]):
        a, b = J[k][t]["today"]["cat"], J[k][t]["new"]["cat"]
        if a != b:
            print(f"  {k[0]} [{k[1]}] t={t}: {a} -> {b}  (X/bound today {J[k][t]['today']['xratio']:.3g} {J[k][t]['today']['xc']}, "
                  f"new {J[k][t]['new']['xratio']:.3g} {J[k][t]['new']['xc']}; {short(J[k][t]['today']['reason'], 120)})")
moved64 = [(k, J[k][last(k)]["today64"]["cat"], J[k][last(k)]["new"]["cat"]) for k in keys if J[k][last(k)]["today64"]["cat"] != J[k][last(k)]["new"]["cat"]]
print(f"  today64 -> new at the turns: {len(moved64)}")
for k, a, b in moved64:
    print(f"    {k[0]} [{k[1]}]: {a} -> {b} (X/bound today64 {J[k][last(k)]['today64']['xratio']:.3g}, new {J[k][last(k)]['new']['xratio']:.3g})")

# ---- the B, C, D, E, F list in the new metric at every judged turn
print("\n== not A in the new metric at some judged turn (category, worst X ratio per turn with its coordinate and arm; envX)")
for k in keys:
    bad_t = [t for t in sorted(J[k]) if J[k][t]["new"]["cat"] not in ("A",)]
    if not bad_t:
        continue
    cells = []
    for t in sorted(J[k]):
        r = J[k][t]["new"]
        c = r["xc"]
        ex = J[k][t]["per"][c]["q"]["new"]["envX"] if c else float("nan")
        d = J[k][t]["per"][c]["q"]["new"][r["xarm"]] if c else float("nan")
        cells.append(f"t{t} {r['cat']} {r['xratio']:.3g} ({c} {r['xarm']} {d:.4g} ulps, envX {ex:.3g}, CA {J[k][t]['CA']:.0f})")
    print(f"  {k[0]} [{k[1]}]: " + "; ".join(cells))

# ---- G
print("\n== G's failures (cc/(32 max(envT,1)) > 1 or a particle lost on one backend only), new metric, at 1 and the turns; today's beside")
for k in keys:
    for t in sorted(set([1, last(k)]) & set(J[k])):
        rn, rt = J[k][t]["new"], J[k][t]["today"]
        if rn["G"] is False or rt["G"] is False:
            print(f"  {k[0]} [{k[1]}] t={t}: new {rn['gratio']:.3g} on {rn['gc']}, today {rt['gratio']:.3g} on {rt['gc']}")
print("  (G at every judged turn, new metric, failures:)")
for k in keys:
    for t in sorted(J[k]):
        rn = J[k][t]["new"]
        if rn["G"] is False and t not in (1, last(k)):
            print(f"    {k[0]} [{k[1]}] t={t}: new {rn['gratio']:.3g} on {rn['gc']}")
print("  largest G ratio per precision (new metric, any turn):")
for T in ("Float64", "Float32"):
    w = sorted(((J[k][t]["new"]["gratio"], k[0], t, J[k][t]["new"]["gc"]) for k in keys if k[1] == T for t in J[k]), reverse=True)[:12]
    for g, lab, t, c in w:
        print(f"    {T} {g:.3g} {c} t={t} {lab}")

# ---- untouched
print("\n== the untouched check's reds (coordinate the reference leaves bitwise; an arm moving it: count, largest move in ulps of S_elem)")
nred = 0
for k in keys:
    for t in sorted(J[k]):
        for c, arm, n, m in J[k][t]["untouched_reds"]:
            nred += 1
            print(f"  {k[0]} [{k[1]}] t={t}: {arm} moved {c} on {n} particles, at most {m:.3g} ulps")
print(f"  reds: {nred}; instance-precisions with an untouched coordinate at their turns: "
      f"{sum(1 for k in keys if J[k][last(k)]['untouched'])}")

# ---- per-instance table
print("\n== per instance-precision at 1 and its turns: cat today64/today/new; X ratio today/new (coord); G ratio new; envX max; untouched")
for k in keys:
    for t in sorted(set([1, last(k)]) & set(J[k])):
        r = J[k][t]
        exm = max((r["per"][c]["q"]["new"]["envX"] for c in COORDS if not math.isnan(r["per"][c]["q"]["new"]["envX"])), default=float("nan"))
        print(f"  T | {k[0]} | {k[1]} | t={t} | P {r['P']} | {r['today64']['cat']}/{r['today']['cat']}/{r['new']['cat']} | "
              f"X {r['today']['xratio']:.3g} {r['today']['xc']} / {r['new']['xratio']:.3g} {r['new']['xc']} | G {r['new']['gratio']:.3g} {r['new']['gc']} | "
              f"envX {exm:.3g} | untouched {','.join(r['untouched']) or '-'}")
