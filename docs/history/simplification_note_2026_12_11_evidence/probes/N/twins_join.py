# Author N, the simplification note (2026-12-11), section 6.1: join this note's CPU probe of R2-14's twins
# (preexisting_twins.out: each arm's distance from exact, envT, envX at 2000 particles, 3 turns) with review lead R2-14's
# CPU-against-CUDA readings at the same point (plan step 9d's evidence, probes/R2/out/edgecc_twins.out), and read the
# generic rule G (CPU-CUDA <= 32 max(envT, 1) on R2's worst coordinate, against that coordinate's envT) and the exact
# check X (the CPU arm within 64 max(envX, 1); envX computed only where the arm is beyond 64).
# Run from the repository root:
#   python3 -I /tmp/claude-octopus-sn/N/probes/twins_join.py > /tmp/claude-octopus-sn/N/probes/twins_join.out
import re
EV = "docs/history/designs_at_compile_2026_12_10_evidence/probes/R2/out/edgecc_twins.out"
MINE = "/tmp/claude-octopus-sn/N/probes/preexisting_twins.out"
cc = {}
for line in open(EV):
    m = re.match(r'^(.{52})\s*(Float64|Float32)\s+n 2000 .*alive (\d+)/2000 worst (\w+) ([\d.]+)', line)
    if m:
        cc[(m.group(1).strip(), m.group(2))] = (m.group(4), float(m.group(5)), int(m.group(3)))
rows = []
for line in open(MINE):
    m = re.match(r'^(.{40})\s*(Float64|Float32)\s+alive\s+(\d+) \| CPU from exact ([\d.e+]+)\s+(\w+)\s+\| envT (.*?) \| envX (.*?) \| exact check \(CPU arm\) (\w+)', line)
    if not m:
        continue
    envT = dict(zip(m.group(6).split()[0::2], map(float, m.group(6).split()[1::2])))
    rows.append((m.group(1).strip(), m.group(2), float(m.group(4)), m.group(5), envT, m.group(8)))
fails = [r for r in rows if r[5] == 'FAILS']
print(f"judged instance-precisions (living beams): {len(rows)}; exact check (CPU arm, C_A = 64) fails: {len(fails)}")
gviol, gmax, joined = [], 0.0, 0
for (label, T, d, dc, envT, ex) in rows:
    if (label, T) not in cc:
        continue
    joined += 1
    coord, v, alive = cc[(label, T)]
    e = max(envT.get(coord, 1.0), 1.0)
    gmax = max(gmax, v / e)
    if v > 32 * e:
        gviol.append((label, T, coord, v, envT.get(coord)))
print(f"joined with R2's CPU-CUDA: {joined}; G violated: {len(gviol)}; largest CPU-CUDA / max(envT,1): {gmax:.2f}")
for g in gviol:
    print("  G violated:", g)
print("exact-check failures, worst first (CPU arm from exact; R2's CPU-CUDA on its worst coordinate):")
for r in sorted(fails, key=lambda r: -r[2]):
    c = cc.get((r[0], r[1]))
    print(f"  {r[0]:40s} {r[1]:7s} {r[2]:8.1f} {r[3]:2s}  R2 CPU-CUDA {c[1] if c else '-':>8} {c[0] if c else ''}")
