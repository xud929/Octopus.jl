#!/usr/bin/env python3
"""Derive stage2_census_abs.tsv and stage2_ne_testsets.tsv from stage2_census_sites.tsv.

The census ran on the tree 8944351 (API migration stage 1, before any stage-2 edit),
so the testset start lines are read from that tree with `git show 8944351:<path>`;
run from the repository root:  python3 <this dir>/derive_census.py <this dir>
stage2_census_sites.tsv itself is the prelude's raw log reordered:
  awk -F'\t' '{print $3"\t"($1==$2?"eq":"ne")"\t"$1"\t"$2}' stage2_census_raw.tsv | sed 's/^\.\///'
(site, class, record name, line name). The logic below is the session's, unchanged.
"""
import collections, os, re, subprocess, sys

TREE = "8944351"
here = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
rows = [l.rstrip('\n').split('\t') for l in open(os.path.join(here, 'stage2_census_sites.tsv'))]
_src = {}
def source(f):
    if f not in _src:
        _src[f] = subprocess.run(["git", "show", f"{TREE}:test/suite/{f}"], check=True,
                                 capture_output=True, text=True).stdout.split('\n')
    return _src[f]

# stage2_census_abs.tsv: every logged construction at its absolute line on the census tree,
# counted per (site, class, record name, line name).
starts = {}
def start(f, t):
    k = (f, t)
    if k in starts: return starts[k]
    pat = ('@testset "' + t + '"') if not t.startswith('def ') else None
    ln = None
    for i, l in enumerate(source(f), 1):
        if pat and pat in l: ln = i; break
        if not pat and re.match(r'^(function\s+)?' + re.escape(t[4:]) + r'\s*\(', l): ln = i; break
    starts[k] = ln; return ln
out = collections.OrderedDict()
for site, eqne, rn, ln in rows:
    m = re.match(r'^(.*?\.jl)\[(.*)\]:(\d+)$', site)
    if not m:
        key = (site, eqne, rn, ln); out[key] = out.get(key, 0) + 1; continue
    f, t, off = m.group(1), m.group(2), int(m.group(3))
    s = start(f, t)
    key = (f"{f}:{(s + off - 1) if s else None}", eqne, rn, ln); out[key] = out.get(key, 0) + 1
with open(os.path.join(here, 'stage2_census_abs.tsv'), 'w') as io:
    for (site, eqne, rn, ln), c in out.items():
        io.write(f"{site}\t{eqne}\t{rn}\t{ln}\t{c}\n")

# stage2_ne_testsets.tsv: each testset holding a two-name construction, with heuristic counts of
# its path pins, key reads and snapshot calls (read at M2 site by site; the counts only triaged).
titles = collections.OrderedDict()
for site, eqne, rn, ln in rows:
    m = re.match(r'^(.*?\.jl)\[(.*)\]:(\d+)$', site)
    if not m: continue
    f, t = m.group(1), m.group(2)
    if t.startswith('def '): continue
    titles.setdefault((f, t), {'eq': 0, 'ne': 0, 'pairs': set()})
    titles[(f, t)][eqne] += 1
    if eqne == 'ne': titles[(f, t)]['pairs'].add((rn, ln))
def block(f, t):
    L = source(f)
    for i, l in enumerate(L):
        if l.startswith('@testset "' + t + '"'):
            j = i + 1
            while j < len(L) and not L[j].startswith('end'): j += 1
            return i + 1, j + 1, L[i:j + 1]
    return None, None, []
with open(os.path.join(here, 'stage2_ne_testsets.tsv'), 'w') as io:
    for (f, t), d in titles.items():
        if d['ne'] == 0: continue
        s, e, B = block(f, t)
        txt = '\n'.join(B)
        pins = len(re.findall(r'"[A-Za-z0-9_]+(\[\d+\])?/[A-Za-z0-9_\[\]\*/]+"', txt)) + len(re.findall(r'sel"', txt))
        keys = len(re.findall(r'machine\[|keys\(|haskey\(|\[:[A-Za-z_0-9]+\]', txt))
        toml = len(re.findall(r'machine_toml|write_machine|read_machine|parse_machine|lattice_toml|read_lattice', txt))
        io.write(f"{f}:{s}-{e}\t{t[:90]}\teq={d['eq']} ne={d['ne']}\tpathpins={pins}\tkeys={keys}\ttoml={toml}\tpairs={sorted(d['pairs'])[:4]}\n")
