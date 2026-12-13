# suite_excerpt.py <full log> (reviewer RV3, 2026-12-13): the accounting excerpt of one run of run_suite.sh (a suite
# file under the driver): the log's own header lines, every Test Summary row (the line after each "Test Summary:"
# header: title | Pass [Fail Error Broken] Total Time), the parallel gate's lines and its accounting (units expected,
# exactly-once violations, files not run), every line naming a failure, an error or a skip, and the counts of the
# reader's NAMED lines by kind (CPU against CUDA NOT RUN, G NOT JUDGED, exact check NOT JUDGED, other NOT JUDGED or NOT
# RUN). Usage: python3 -I suite_excerpt.py <log>  (writes to stdout)
import re
import sys
from collections import Counter

lines = open(sys.argv[1], errors="replace").read().splitlines()
out = []
named = Counter()
for i, l in enumerate(lines):
    s = l.rstrip()
    if s.startswith("# "):
        out.append(s[:400])
    elif s.startswith("Test Summary:") and i + 1 < len(lines):
        out.append("SUMMARY " + re.sub(r"\s+\|", " |", lines[i + 1].rstrip())[:400])
    elif "PARALLEL GATE" in s or "testset units expected" in s or "exactly-once" in s or s.strip().startswith("not run:") \
            or "Testing Octopus tests" in s or "every testset ran exactly once" in s:
        out.append(s[:400])
    elif re.search(r"\b(Test Failed|Error During Test|Got exception|LoadError|ERROR:)", s) or "Broken" in s and "|" not in s \
            or re.search(r"@test_skip|Test Broken|skipped", s):
        out.append(s[:400])
    if "NAMED" in s or "NOT RUN" in s or "NOT JUDGED" in s:
        if "CPU against CUDA NOT RUN" in s:
            named["CPU against CUDA NOT RUN"] += 1
        elif "G NOT JUDGED" in s:
            named["G NOT JUDGED"] += 1
        elif "exact check NOT JUDGED" in s:
            named["exact check NOT JUDGED"] += 1
        else:
            named["other NOT JUDGED / NOT RUN"] += 1
out.append("NAMED counts: " + ", ".join(f"{k} {v}" for k, v in sorted(named.items())))
print("\n".join(x.rstrip() for x in out))
