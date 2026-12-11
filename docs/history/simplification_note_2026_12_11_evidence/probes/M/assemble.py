#!/usr/bin/env python3
# Assemble unit M's report from its drafts and the M1 table.
import os
d = "/tmp/claude-octopus-sn/M"
r = lambda p: open(os.path.join(d, p)).read().rstrip("\n") + "\n"
parts = [
    r("draft_head.md"),
    "## M1. A 256-bit route for the strong beams\n",
    r("draft_m1_route.md"),
    r("draft_m1_answer.md"),
    "### Every strong-beam instance (`m1_table.md`, from `m1_n2000.out`; distances in ulps of scale with their ratio to "
    "C_A max(envX,1); the 256-bit timings at 8 threads, the first precision's run of an instance including its compile)\n",
    r("out/m1_table.md"),
    r("draft_m2_m3.md"),
    r("draft_m4_head.md"),
    r("draft_m4_body.md"),
    r("draft_m5.md"),
    r("draft_tail.md"),
]
text = "\n".join(parts)
for tag in ("ONEALG", "LAZYTABLE", "COMPOSED"):
    assert tag not in text, tag
open(os.path.join(d, "report.md"), "w").write(text)
print(len(text.splitlines()), "lines")
