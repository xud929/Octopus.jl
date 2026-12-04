#!/usr/bin/env python3
"""Classify every hit of retired_grep.sh (7A-3, D7-12) into a TSV: stage group, file, line, class, text.
Classes: live-call (a call of a retired spelling that executes on this tree: the finding class, expected
empty), refusal-site (the src refusal that names the spelling), src-text (comment or docstring), test-probe
(a test exercising the refusal or the kept deprecation), test-text (a test comment), gated-fallback (a
branch taken only on an archive tree), instrument (the frozen both-tree instruments), kept-pin (the pins of
a kept deprecated entry), false-hit (the pattern matched another construct), docs-text, history-text.
Overrides by (file, line-regex) come first; the path rules after."""
import re, sys, csv
OVERRIDES = [
    ("profiling/machine_description_parity.jl", r"StrongStrongTask\(machine, :ESR, :HSR; policy|TrackingTask\(machine; policy", "gated-fallback",
     "the `SELECTION ? explicit : retired` branch; SELECTION = hasfield(TrackingTask, :source_lattice) is true since stage 5, the retired branch runs on archive trees only"),
    ("profiling/machine_description_parity.jl", r"parity_lattice\(line, ref\) =", "gated-fallback",
     "`:reference in fieldnames(Lattice) ? Lattice(line; reference) : Lattice(line)`; false since stage 4"),
    ("test/suite/legacy.jl", r"ThinRFCavitySpec\(; harmon=1, voltage=2.0e5, reference=other\)", "false-hit", "`reference=` is the cavity's keyword inside the Lattice call"),
    ("test/suite/legacy.jl", r"track!\(rg, eg, [13], CUDABackend\)", "kept-pin", "the deprecated backend-tag track! (3+4 record item 1) is a kept entry, not a campaign retirement; its pins"),
    ("test/suite/beam_reference.jl", r"@test_throws (TypeError|MethodError) Beam\{", "test-probe", "the positional constructor is refused; the probe asserts it"),
    ("test/suite/lattice_identity.jl", r'Lattice\("LI_LAT"; line=BeamLine\("LI_INNER"', "kept-form",
     "the forwarding named composition form with a name differing from the line's (design table: kept); the retired idiom is the equal-name adoption"),
    ("test/suite/lattice_identity.jl", r'"C[89][len]?" =>', "test-probe", "the composition table's spellings, accepted and refused cases judged by the testset"),
    ("profiling/machine_description_parity.jl", r"adds `Machine` and `StrongStrongTask|\(route `machine`\)", "script-text", "the driver's header docstring describing the routes"),
]
def classify(path, text):
    for f, rx, cls, note in OVERRIDES:
        if path == f and re.search(rx, text):
            return cls, note
    stripped = text.lstrip()
    if path.startswith("docs/history/"):
        return "history-text", "frozen record"
    if path.startswith("docs/") or path in ("README.md", "AGENTS.md"):
        return "docs-text", "documentation of the retirement or refusal"
    if path.startswith("validation/api_migration_"):
        return "instrument", "frozen both-tree instrument"
    if path.startswith("src/"):
        if "throw(ArgumentError(" in text or "_refusal(" in text or text.strip().startswith('"'):
            return "refusal-site", "the refusal's own text" if "throw" in text or "_refusal(" in text else "refusal message text"
        if stripped.startswith("#") or "`" in text:
            return "src-text", "comment or docstring"
        return "src-text", "source text (inspected by hand)"
    if path.startswith("test/") or path.startswith("profiling/") or path.startswith("validation/") or path.startswith("examples/"):
        if stripped.startswith("#"):
            return "test-text", "comment"
        if "@test" in text or "msg(() ->" in text or "() ->" in text or "@test_throws" in text or "spellings" in text or "=> () ->" in text:
            return "test-probe", "probe of the refusal (the call is expected to throw)"
        return "LIVE-CALL?", "inspect by hand"
    return "other", "inspect by hand"
rows = []
stage = None
for line in open(sys.argv[1]):
    line = line.rstrip("\n")
    if line.startswith("# "):
        stage = line[2:]
        continue
    m = re.match(r"([^:]+):(\d+):(.*)", line)
    if not m:
        continue
    path, ln, text = m.groups()
    cls, note = classify(path, text)
    rows.append((stage, path, ln, cls, note, text.strip()[:160]))
w = csv.writer(open(sys.argv[2], "w"), delimiter="\t", lineterminator="\n")
w.writerow(("stage_group", "file", "line", "class", "note", "text"))
w.writerows(rows)
from collections import Counter
c = Counter((r[0].split(":")[0], r[3]) for r in rows)
for k in sorted(c):
    print(f"{k[0]:9s} {k[1]:14s} {c[k]}")
print("total", len(rows), "LIVE-CALL? or other:", sum(1 for r in rows if r[3] in ("LIVE-CALL?", "other")))
for r in rows:
    if r[3] in ("LIVE-CALL?", "other"):
        print("  ", r[1] + ":" + r[2], "|", r[5][:140])
