#!/usr/bin/env python3
"""U0, C6: the reader's costs from the census runs' timings (tree 65d772b; wall seconds of each phase inside the census
process, pinned to NUMA node 0 cores named in the run's header line, the CUDA work under the GPU lock so the GPU was
otherwise idle while it ran; other U0 probes ran on other cores of the same node, so memory bandwidth was shared).
Per instance-precision: the CPU arm (its second run: warm; series of 1..turns), the CUDA arm (second run), the 256-bit
reference (N particles, with the scale hook), envX's 8 runs, envT's 8 runs, the verification; first compiles: CPU
(first run minus second), CUDA (the same), 256-bit (the 1-particle warm-up run, compile included).
Lazy (the note's section 1): envT only where some cc_c > 32 (new metric) at a judged turn, envX only where some arm's
d_c > C_A(P) (new metric); with DECLARED (a file of 'label<TAB>T' lines): no envelope on a declared instance, plus
one witness envX per declaration and precision (WITNESS file lines 'label<TAB>T').
Usage: u0_costs.py <N> <declared-file|-> <witness-file|-> tag1 [tag2 ...]"""
import sys, math, collections
sys.path.insert(0, "/tmp/claude-octopus-sb1/U0/probes")
from u0_post import load, COORDS

N = int(sys.argv[1])
decl = set()
wit = set()
if sys.argv[2] != "-":
    decl = {tuple(l.rstrip("\n").split("\t")[:2]) for l in open(sys.argv[2]) if l.strip() and not l.startswith("#")}
if sys.argv[3] != "-":
    wit = {tuple(l.rstrip("\n").split("\t")[:2]) for l in open(sys.argv[3]) if l.strip() and not l.startswith("#")}
insts, rows, J = load(sys.argv[4:])


def times(inst):
    out = {}
    for kv in inst["times"].split(","):
        if "=" in kv:
            k, v = kv.split("=")
            out[k] = float(v)
    return out


recs = []
for k, inst in insts.items():
    if k[2] != N or inst["error"] != "-":
        continue
    tm = times(inst)
    jk = J.get(k)
    need_envT = need_envX = False
    if jk:
        for t, r in jk.items():
            for c in COORDS:
                q = r["per"][c]["q"]["new"]
                if not math.isnan(q["cc"]) and q["cc"] > 32:
                    need_envT = True
                for d in (q["dcpu"], q["dgpu"]):
                    if not math.isnan(d) and d > r["CA"]:
                        need_envX = True
    run = tm.get("cpu2", 0) + tm.get("gpu2", 0) + tm.get("ref", 0)
    eager = run + tm.get("envX", 0) + tm.get("envT", 0)
    lazy = run + (tm.get("envT", 0) if need_envT else 0) + (tm.get("envX", 0) if need_envX else 0)
    key2 = (k[0], k[1])
    if key2 in decl:
        lazyd = run + (tm.get("envX", 0) if key2 in wit else 0)
    else:
        lazyd = lazy
    recs.append(dict(label=k[0], T=k[1], tm=tm, run=run, eager=eager, lazy=lazy, lazyd=lazyd, need_envT=need_envT,
                     need_envX=need_envX, strong=("strong" in k[0] or inst["kind"] == "gaussian_strong_beam"),
                     cpu_c=max(tm.get("cpu1", 0) - tm.get("cpu2", 0), 0), gpu_c=max(tm.get("gpu1", 0) - tm.get("gpu2", 0), 0),
                     big_c=tm.get("ref_warm", 0), verify=tm.get("verify", 0)))
print(f"# u0_costs.py {' '.join(sys.argv[1:])}: {len(recs)} instance-precisions at N = {N}")
for T in ("Float64", "Float32", "both"):
    R = [r for r in recs if T == "both" or r["T"] == T]
    s = lambda f: sum(f(r) for r in R)
    print(f"{T:8s}: n {len(R)} | CPU arm {s(lambda r: r['tm'].get('cpu2', 0)):.1f} s, CUDA arm {s(lambda r: r['tm'].get('gpu2', 0)):.1f} s, "
          f"256-bit {s(lambda r: r['tm'].get('ref', 0)):.1f} s, envX {s(lambda r: r['tm'].get('envX', 0)):.1f} s, envT {s(lambda r: r['tm'].get('envT', 0)):.1f} s, "
          f"verify {s(lambda r: r['verify']):.1f} s | eager {s(lambda r: r['eager']):.1f} s | lazy {s(lambda r: r['lazy']):.1f} s "
          f"(envT on {sum(r['need_envT'] for r in R)}, envX on {sum(r['need_envX'] for r in R)}) | lazy with declarations {s(lambda r: r['lazyd']):.1f} s | "
          f"first compiles: CPU {s(lambda r: r['cpu_c']):.1f} s, CUDA {s(lambda r: r['gpu_c']):.1f} s, 256-bit {s(lambda r: r['big_c']):.1f} s")
    Rs = [r for r in R if r["strong"]]
    print(f"          strong beams: n {len(Rs)} | 256-bit {sum(r['tm'].get('ref', 0) for r in Rs):.1f} s, envX {sum(r['tm'].get('envX', 0) for r in Rs):.1f} s, "
          f"lazy {sum(r['lazy'] for r in Rs):.1f} s, lazy with declarations {sum(r['lazyd'] for r in Rs):.1f} s")
print("\nthe ten costliest (lazy, then eager):")
for r in sorted(recs, key=lambda r: -r["lazy"])[:10]:
    tm = r["tm"]
    print(f"  lazy {r['lazy']:7.1f} s eager {r['eager']:7.1f} s | 256-bit {tm.get('ref', 0):6.1f} envX {tm.get('envX', 0):7.1f} envT {tm.get('envT', 0):5.1f} "
          f"CPU {tm.get('cpu2', 0):5.2f} CUDA {tm.get('gpu2', 0):5.2f} | compiles CPU {r['cpu_c']:.1f} CUDA {r['gpu_c']:.1f} 256-bit {r['big_c']:.1f} | {r['label']} [{r['T']}]")
print("\nthe ten costliest first compiles (CPU + CUDA + 256-bit):")
for r in sorted(recs, key=lambda r: -(r["cpu_c"] + r["gpu_c"] + r["big_c"]))[:10]:
    print(f"  {r['cpu_c'] + r['gpu_c'] + r['big_c']:6.1f} s (CPU {r['cpu_c']:.1f}, CUDA {r['gpu_c']:.1f}, 256-bit {r['big_c']:.1f}) | {r['label']} [{r['T']}]")
