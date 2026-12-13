# python3 d_summarize.py <in.out> <out.out> (unit D, 2026-12-13): a d_read.jl output cut to what fits the evidence
# directory: its header lines (# ...), the per-instance lines (ok/RED/THREW with their RED sentences) and the SUM lines;
# the COORD lines (per coordinate d, envX, ratio, dsc, cc, envT) stay in the full output under
# result/simplification_batch_s4_2026_12_13/D/ unless the file is small. Trailing whitespace stripped.
import sys
src, dst = sys.argv[1], sys.argv[2]
lines = [l.rstrip() for l in open(src)]
full = sum(len(l) + 1 for l in lines) <= 120000
out = []
for l in lines:
    if full or not l.startswith('COORD'):
        out.append(l)
dropped = "COORD lines"
if sum(len(l) + 1 for l in out) > 120000:
    out = [l for l in out if not l.startswith('      RED')]
    dropped = "COORD lines and the RED sentences (each instance's ok/RED line and SUM line kept)"
if not full:
    out.insert(0, f"# d_summarize.py: {dropped} dropped (the full output: result/simplification_batch_s4_2026_12_13/D/{src.split('/')[-1]})")
open(dst, 'w').write('\n'.join(out) + '\n')
