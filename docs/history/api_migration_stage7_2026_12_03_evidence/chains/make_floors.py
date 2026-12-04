#!/usr/bin/env python3
"""comparisons/cuda_floors.tsv from compare_5.json (row 5 vs row 4 under ruling 48) and the archive's own floors;
comparisons/parity_digests.tsv from the parity logs' tables and verdict lines. Usage: python3 make_floors.py <stage7-dir>"""
import glob, json, os, re, sys
S7 = sys.argv[1]; CMP = os.path.join(S7, "comparisons")
p5 = os.path.join(CMP, "compare_5.json")
if os.path.exists(p5):
    d = json.load(open(p5))
    cols = ["record", "class", "archive_floor", "old_floor", "new_floor", "F_r", "final_max_abs_diff", "final_ratio", "final_accepted",
            "initial_exact", "exact_parts_all", "outputs_accepted", "output_floors_recorded_old_new", "outputs_with_difference_or_floor", "physics_accepted", "configuration"]
    rows = []
    for c in d["cases"]:
        r = c.get("device_rule") or {}
        fl = r.get("floors", {})
        outs = r.get("outputs", [])
        outs_s = "; ".join(f"{o['path']} d={o['max_abs_difference']:.3g} floor_old={o['floor_old']} floor_new={o['floor_new']} ratio={o['ratio']:.3g} ok={o['accepted']}" for o in outs) or "-"
        rows.append([c["case"].replace("_rank0.toml", ""), r.get("class", "-"), fl.get("archive"), fl.get("old"), fl.get("new"), r.get("F_r"),
                     r.get("final_max_abs_difference", 0.0 if r.get("class") == "deterministic" else None), r.get("final_ratio"), r.get("final_accepted", r.get("accepted")),
                     r.get("initial_exact", True), all(r.get("exact_parts", {"-": True}).values()), r.get("outputs_accepted", True),
                     json.dumps(r.get("output_floors_recorded")), outs_s, c["physics_accepted"], c["configuration"]["equal"]])
    with open(os.path.join(CMP, "cuda_floors.tsv"), "w") as f:
        f.write("\t".join(cols) + "\n")
        for row in rows:
            f.write("\t".join("-" if v is None else (f"{v:.6g}" if isinstance(v, float) else str(v)) for v in row) + "\n")
    classes = {}
    for row in rows:
        classes[row[1]] = classes.get(row[1], 0) + 1
    worst = max((row for row in rows if row[1] == "non_deterministic"), key=lambda r: (r[7] or 0.0), default=None)
    print("cuda_floors.tsv", len(rows), "records", classes, "worst final ratio", None if worst is None else (worst[0], worst[7]),
          "not accepted:", [row[0] for row in rows if row[8] is False or row[14] is False])
else:
    print("compare_5.json absent: no floors table")
# parity digests
rows = []
for path in sorted(glob.glob(os.path.join(S7, "parity", "parity_*.log"))):
    arm = os.path.basename(path)[:-4]; header = None; verdict = ""
    for line in open(path):
        if line.startswith("| route |"):
            header = [c.strip() for c in line.strip().strip("|").split("|")]; continue
        if header and line.startswith("|") and not line.startswith("|---"):
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if len(cells) == len(header):
                rows.append((arm, dict(zip(header, cells))))
        if line.startswith("PARITY "):
            verdict = line.strip()
        if not line.startswith("|"):
            header = header if line.strip() == "" else None if not line.startswith("|") and header and line.strip() and not line.startswith("PARITY") else header
    rows.append((arm, {"route": "VERDICT", "line": verdict}))
with open(os.path.join(CMP, "parity_digests.tsv"), "w") as f:
    f.write("arm\troute\tmedian_s_per_turn\tmin_s_per_turn\tmedian_allocated_bytes_per_turn\tsha256_beam1\tsha256_beam2\tverdict_line\n")
    for arm, r in rows:
        if r.get("route") == "VERDICT":
            f.write(f"{arm}\tVERDICT\t-\t-\t-\t-\t-\t{r['line']}\n"); continue
        keys = list(r.keys())
        sha = [r[k] for k in keys if k.startswith("SHA-256")]
        f.write(f"{arm}\t{r['route']}\t{r.get('median s/turn','-')}\t{r.get('min s/turn','-')}\t{r.get('median allocated bytes/turn','-')}\t{sha[0] if sha else '-'}\t{sha[1] if len(sha)>1 else '-'}\t-\n")
print("parity_digests.tsv rows", len(rows))
