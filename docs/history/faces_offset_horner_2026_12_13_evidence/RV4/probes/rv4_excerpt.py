# rv4_excerpt.py <in> <out> [regex ...] (reviewer RV4, 2026-12-13): an excerpt of a bulk output under
# result/faces_offset_horner_2026_12_13/RV4/ for the evidence directory: its own first line names the source and the
# command; it keeps the source's "#" lines, the verdict lines (WORST, SUM, RED, THREW, planted, installed, HOST, DEVICE,
# Test Summary, Test Failed, block failed, FAILED, Evaluated, Context lines and their values) and every line matching one
# of the regexes given; trailing whitespace stripped.
import re
import sys

src, dst = sys.argv[1], sys.argv[2]
pats = [re.compile(p) for p in sys.argv[3:]]
keep = re.compile(r"^(#|WORST|SUM |RED|ok  |THREW|planted|installed|HOST|DEVICE|Test Summary|.*Test Failed|!!!|=== |  FAILED|"
                   r"\s+Expression|\s+Evaluated|\s+Context|\s{10,}\S+ = |\s+differ at|\s+device differ|\s+on \d+ differing)")
with open(src) as f, open(dst, "w") as g:
    g.write("# excerpt of %s (python3 -I rv4_excerpt.py %s)\n" % (src, " ".join(sys.argv[1:])))
    for line in f:
        line = line.rstrip()
        if keep.match(line) or any(p.search(line) for p in pats):
            g.write(line + "\n")
