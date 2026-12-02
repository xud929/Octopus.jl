# Fold the census (census_sigma.log) and the stage-3 review's scan (scan_sigma_calls.log) into one per-file table of
# Beam and LumpedRadSpec calls passing a literal `sigma` keyword (census classes SIGMA or BOTH, qualified heads
# included; docs/history excluded, as the scan excludes it). Python 3, no dependencies; run in this directory:
#   python3 -I census_vs_scan.py > census_vs_scan.txt
import re, collections
census = collections.Counter()
for l in open("census_sigma.log"):
    if not l.startswith("ROW "):
        continue
    target, cls, site = l.rstrip("\n").split("\t")[:3]
    f = site.split(":")[0]
    plain = re.sub(r"^Octopus\.", "", target[4:])
    if not f.startswith("docs/history") and (plain.startswith("Beam") or plain.startswith("LumpedRadSpec")) and cls in ("SIGMA", "BOTH"):
        census[f] += 1
scan = collections.Counter()
for l in open("scan_sigma_calls.log"):
    m = re.match(r"\s*(\d+) (\S+)$", l)
    if m:
        scan[m.group(2)] = int(m.group(1))
print("census (AST: Beam/LumpedRadSpec calls with a literal sigma keyword, SIGMA or BOTH, qualified heads included) "
      "against the stage-3 review's multi-line regex scan, per file")
print(f"census total {sum(census.values())}  scan total {sum(scan.values())}")
for f in sorted(set(census) | set(scan), key=lambda f: (-max(census[f], scan[f]), f)):
    print(f"{census[f]:4d} {scan[f]:4d}  {f}" + ("" if census[f] == scan[f] else "   <- differs"))
