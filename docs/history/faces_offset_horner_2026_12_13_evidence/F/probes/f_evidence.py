# python3 -I f_evidence.py <bulk dir> <out dir> (unit F, the faces' offset session, 2026-12-13): the committed excerpts
# of unit F's bulk outputs (result/faces_offset_horner_2026_12_13/F/, git-ignored): each excerpt starts with the
# headers of the outputs it reads (command, tree, pinning, GPU co-tenants), then the summary the named summarizer prints
# (f_frames_summary.py, f_summarize.py) or, for an extracted or suite run, its failure counts by expression, its Test
# Summary rows and its accounting lines. Trailing whitespace stripped.
import collections
import glob
import os
import re
import subprocess
import sys

bulk, out = sys.argv[1], sys.argv[2]
here = os.path.dirname(os.path.abspath(__file__))
os.makedirs(out, exist_ok=True)


def headers(paths):
    h = []
    for p in sorted(paths):
        h.append("## " + os.path.basename(p))
        for line in open(p):
            if line.startswith("#"):
                h.append(line.rstrip())
            if len(h) > 400:
                break
    return h


def summarize(script, paths):
    r = subprocess.run([sys.executable, "-I", os.path.join(here, script)] + sorted(paths), capture_output=True, text=True)
    return r.stdout.splitlines()


def extracted(paths):
    lines = []
    for p in sorted(paths):
        text = open(p).read().splitlines()
        lines.append("## " + os.path.basename(p))
        lines += [l for l in text if l.startswith("#") or l.startswith("=== ") or "prelude" in l or "planted" in l]
        exprs = collections.Counter()
        for i, l in enumerate(text):
            if "Test Failed" in l or "Error During" in l:
                for k in range(i + 1, min(i + 4, len(text))):
                    if "Expression:" in text[k]:
                        exprs[text[k].strip()] += 1
                        break
        for e, n in sorted(exprs.items()):
            lines.append("FAILED x%d  %s" % (n, e))
        for i, l in enumerate(text):
            if l.startswith("Test Summary"):
                lines += [text[i], text[i + 1]] if i + 1 < len(text) else [text[i]]
    return lines


def write(name, lines):
    with open(os.path.join(out, name), "w") as f:
        for l in lines:
            f.write(l.rstrip()[:400].rstrip() + "\n")


B = lambda pat: glob.glob(os.path.join(bulk, pat))
write("frames_base_and_new.out", ["# f_frames.jl on 465e4705 (base) and on 297ae792 (the frames as committed in a801bff3),",
                                  "# summarized by f_frames_summary.py: worst per family over L 0.2 to 30 m and every pitch"]
      + headers(B("frames_base.out")) + summarize("f_frames_summary.py", B("frames_base.out"))
      + headers(B("frames_new1.out")) + summarize("f_frames_summary.py", B("frames_new1.out")))
write("census_new_cpu_n2000.out", ["# f_read.jl scans below,above,long,offsetonly,curvedoffset,lines,setmis on 297ae792 (the frames of",
                                   "# a801bff3; readings do not depend on the declarations), CPU arm, 2000 particles, 4 shares per precision"]
      + headers(B("new_cpu_*.out")) + summarize("f_summarize.py", B("new_cpu_*.out")))
write("census_base_longlines_n2000.out", ["# f_read.jl scans long,lines on 465e4705, CPU arm, 2000 particles"]
      + headers(B("base_cpu_longlines_*.out")) + summarize("f_summarize.py", B("base_cpu_longlines_*.out")))
write("curved400_new.out", ["# f_read.jl scan curvedall (every curved instance) on 297ae792, CPU arm, 400 particles"]
      + headers(B("curved400_*.out")) + summarize("f_summarize.py", B("curved400_*.out")))
write("curved400_base.out", ["# f_read.jl scan curvedall on 465e4705, CPU arm, 400 particles"]
      + headers(B("base_curved400_*.out")) + summarize("f_summarize.py", B("base_curved400_*.out")))
write("girders_new.out", ["# f_read.jl scan girders on 297ae792, CPU arm, 400 and 2000 particles (review lead RV4-4)"]
      + headers(B("girders_*.out")) + summarize("f_summarize.py", B("girders_*.out")))
write("both_arms_n400.out", ["# f_read.jl scans setmis,curvedcand,lines on 297ae792, both arms (CUDA active), 400 particles"]
      + headers(B("both_*_n400.out")) + summarize("f_summarize.py", B("both_*_n400.out")))
cand = []
for p in sorted(B("cand_*_n400.out")):
    cand += ["## " + os.path.basename(p)] + [l.rstrip() for l in open(p) if l.startswith("#") or l.startswith("SUM") or l.startswith("COORD")]
write("curved_candidates_n400.out", ["# f_read.jl scan curvedcand on 297ae792, CPU arm, 400 particles"] + cand)
bey = []
for p in sorted(B("beyondcand_*_n400.out")):
    bey += ["## " + os.path.basename(p)] + [l.rstrip() for l in open(p) if l.startswith("#") or l.startswith("SUM") or l.startswith("RED") or l.startswith("ok") or l.startswith("      RED")]
write("beyond_candidates_n400.out", ["# f_read.jl scan beyondcand on 297ae792, CPU arm, 400 particles: the pitched frame's beyond rows"] + bey)
write("axes_residue_vs_reading.out", ["# f_qresidue.jl on e506d49a joined by f_qjoin.py with curved400_*.out (297ae792's frames, the same):",
                                      "# the misaligned curved element's x and px reading against the axes' rounding residue (review lead RV4-8)"]
      + headers(B("qresidue.out")) + [l.rstrip() for l in open(os.path.join(bulk, "qjoin.txt"))])
for p in B("tracking_backend_consistency_*.out"):
    write(os.path.basename(p), [l.rstrip() for l in open(p)][-200:])
write("q_identity.out", [l.rstrip() for l in open(os.path.join(bulk, "q_identity.out"))])
write("redfirst_and_green_extracted.out", ["# the new testset extracted: its first form on 465e4705 (redfirst_base) and on the working tree",
                                           "# (extracted_new_wip); its final form on 465e4705 with the delta installed by a prelude, on RV4's two",
                                           "# planted deltas, on the working tree (green); the affected testsets on the working tree (extracted_wip3)"]
      + extracted(B("redfirst_base.out") + B("redfirst2_*.out") + B("extracted_new_wip2.out") + B("extracted_wip3.out")))
for p in B("suite_*.out"):
    write(os.path.basename(p).replace(".out", ".excerpt.out"),
          [l for l in open(p).read().splitlines()
           if l.startswith("#") or "Test Summary" in l or re.search(r"\| +\d+ ", l) or "exactly-once" in l or "accounting" in l.lower()
           or "NOT JUDGED" in l or "declared bound in" in l or "declared causes in" in l or "Error" in l or "Fail" in l or "units" in l])
print("written:", sorted(os.listdir(out)))
