# U1c: every instance-precision row's verdict from the full triage run's table and the two reruns' tables (the reruns'
# rows replacing the first run's ERROR rows), one line each: label, T, turns, P, C_A(P), CPU / CUDA from exact,
# CPU-CUDA, envT, envX, T1, category, the reader's verdict. usage: python3 -I verdicts_tsv.py <table.md> [<rerun table.md> ...]
import sys

def rows(path):
    out = {}
    for line in open(path):
        if not line.startswith("| ") or line.startswith("| label") or line.startswith("|---"):
            continue
        cells = [c.strip() for c in line.replace("\\|", "‖").strip()[1:-1].split("|")]
        out[(cells[0], cells[2])] = cells
    return out

first = rows(sys.argv[1])
order = list(first)
for path in sys.argv[2:]:
    for k, v in rows(path).items():
        if k not in first:
            order.append(k)
        first[k] = v
print("\t".join(["label", "T", "turns", "P", "C_A", "cpu_from_exact", "cuda_from_exact", "cpu_cuda", "envT", "envX", "T1",
                 "category", "reader", "source"]))
reruns = set()
for path in sys.argv[2:]:
    reruns |= set(rows(path))
for k in order:
    c = first[k]
    if c[13] == "?":
        print("\t".join([c[0].replace("‖", "|"), c[2]] + [""] * 9 + ["?", "", "ERROR"]))
        continue
    print("\t".join([c[0].replace("‖", "|"), c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], c[10], c[11], c[13], c[14],
                     "rerun" if k in reruns else "first run"]))
