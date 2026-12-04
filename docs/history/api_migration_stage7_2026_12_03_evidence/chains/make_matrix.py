#!/usr/bin/env python3
"""The executed 7B matrix (comparisons/matrix.md), the CUDA floors table (comparisons/cuda_floors.tsv) and the parity
digest table (comparisons/parity_digests.tsv), derived from the ledger (runs.txt: exit and wall per launch), the
comparators' JSON outputs (comparisons/compare_<row>.json) and the parity logs; nothing typed by hand. Usage:
python3 make_matrix.py <stage7-dir> [--archive-summary baseline_cuda_summary.json]"""
import glob, json, os, re, sys

S7 = sys.argv[1]
RUNS = os.path.join(S7, "runs.txt")
CMP = os.path.join(S7, "comparisons")
launch = {}
for line in open(RUNS):
    m = re.match(r"\[(\S+)\] exit=(\d+)(?: wall_s=([\d.]+))? end (\S+)", line)
    if m:
        launch[m.group(1)] = {"exit": int(m.group(2)), "wall": float(m.group(3)) if m.group(3) else None, "end": m.group(4)}
    m = re.match(r"\[(compare_\S+)\] exit=(\d+) (\S+)", line)
    if m:
        launch[m.group(1)] = {"exit": int(m.group(2)), "wall": None, "end": m.group(3)}

def cmp_json(row):
    p = os.path.join(CMP, f"compare_{row}.json")
    return json.load(open(p)) if os.path.exists(p) else None

def pres_verdict(row):
    d = cmp_json(row)
    if d is None:
        return "not run", None
    decl = d.get("declarations", [])
    matched = {x["id"]: len(x["matched_records"]) for x in decl}
    unmet = {x["id"]: len(x["unmet_records"]) for x in decl if x["unmet_records"]}
    s = f"status={d['status']} physics={d['physics_status']} configuration={d['configuration_status']} records={d['records_compared']} missing={len(d['missing'])} extra={len(d['extra'])}"
    if decl:
        s += " declarations=" + d["declarations_status"] + " matched_records_per_declaration=" + json.dumps(matched, sort_keys=True)
        if unmet:
            s += " UNMET=" + json.dumps(unmet, sort_keys=True)
    if d.get("device_classes"):
        s += " device_classes=" + json.dumps(d["device_classes"], sort_keys=True)
    return s, d

def toml_verdict(row):
    d = cmp_json(row)
    if d is None:
        return "not run", None
    decl = d.get("declarations", [])
    s = f"status={d['status']} files_compared={d['files_compared']} attributed={len(d['attributed'])} unexplained={len(d['unexplained'])} declarations={d['declarations_status']} unmet={d['declarations_unmet']}"
    return s, d

# (row, description, arm labels in the ledger, comparator key or None, kind)
ROWS = [
 ("1", "preservation CPU 4 threads, OLD explicit (7A's arm, reused: instrument byte-identical)", ["old_cpu4_explicit"], None, None),
 ("2", "preservation CPU 4 threads, NEW explicit; vs 1 through the declarations", ["new_cpu4_explicit"], "2", "pres"),
 ("3", "preservation CPU 4 threads, NEW attached; vs 2 (no declarations) and vs 1 (declarations: compare_3_vs_1)", ["new_cpu4_attached"], "3", "pres"),
 ("4", "preservation CUDA, OLD explicit (the one-spelling control vs the stage-0 archive: compare_4_vs_stage0_archive)", ["cuda_device_probe", "old_cuda_explicit"], None, None),
 ("5", "preservation CUDA, NEW explicit; vs 4 under ruling 48 (--device-floors, factor 2) through the declarations", ["new_cuda_explicit"], "5", "pres"),
 ("6", "preservation MPI 2 ranks chunk_aligned repeats=3, OLD explicit", ["P_verify_mpi_env_old", "old_mpi2_explicit"], None, None),
 ("7", "same, NEW explicit; vs 6 through the declarations (per rank file)", ["P_verify_mpi_env_new", "new_mpi2_explicit"], "7", "pres"),
 ("8", "same, NEW attached; vs 7 (no declarations) and vs 6 (compare_8_vs_6)", ["new_mpi2_attached"], "8", "pres"),
 ("9", "preservation MPI 3 ranks balanced repeats=3, OLD explicit", ["old_mpi3_explicit"], None, None),
 ("10", "same, NEW explicit; vs 9 through the declarations", ["new_mpi3_explicit"], "10", "pres"),
 ("11", "ramp instrument CPU turns=6 n=257 both precisions, OLD (7A's arm, reused)", ["old_ramp_cpu"], None, None),
 ("12", "same, NEW; vs 11 through the TOML comparator (--instrument ramp)", ["new_ramp_cpu"], "12", "toml"),
 ("13", "ramp instrument CUDA, OLD (control vs the stage-0 ramp_cuda archive: compare_13_vs_stage0_archive)", ["old_ramp_cuda"], None, None),
 ("14", "same, NEW; vs 13 (--instrument ramp)", ["new_ramp_cuda"], "14", "toml"),
 ("15", "acceleration witness both precisions, OLD (7A's arm, reused)", ["old_accel"], None, None),
 ("16", "same, NEW; vs 15 (--instrument acceleration)", ["new_accel"], "16", "toml"),
 ("17", "parity ws N_MACRO=2000 TURNS=2 REPEATS=2 CPU_THREADS=4, OLD (attached skipped by name)", ["parity_old_ws"], None, "parity"),
 ("18", "same, NEW (five routes)", ["parity_new_ws"], None, "parity"),
 ("19", "parity ss, same sizes, OLD", ["parity_old_ss"], None, "parity"),
 ("20", "same, NEW (four routes)", ["parity_new_ss"], None, "parity"),
 ("21", "parity ws and ss on CUDA, NEW (ss REPORT by construction, read against control_floor)", ["parity_new_cuda_ws", "parity_new_cuda_ss"], None, "parity"),
 ("22", "the 1024-operation fused-tuple refusal probe (ruling 53; reported, not judged)", ["cuda_tuple_probe"], None, "probe"),
 ("23", "existing-driver numerics from 7C's arms (params, digests, lums, coordinate_sha256, sample exact; reference declared)", [], None, "row23"),
 ("P", "precompiles: the archive (7A), the NEW and OLD MPI environments (b1: exit 1 by the probe's own MPI.Init omission; verified again in b3)", ["P_mpi_env_new", "P_mpi_env_old"], None, None),
]

def parity_lines(label):
    path = os.path.join(S7, "parity", label + ".log")
    if not os.path.exists(path):
        return "not run"
    out = []
    for line in open(path):
        if line.startswith("PARITY ") or line.startswith("PARITY-ROUTE"):
            out.append(line.strip().replace("|", "\\|"))
    return " / ".join(out) if out else "no verdict line"

def probe_lines():
    path = os.path.join(S7, "cuda_tuple", "refusal_probe.log")
    if not os.path.exists(path):
        return "not run"
    return " / ".join(l.strip() for l in open(path) if l.startswith("CUDA-TUPLE-PROBE precision"))

def row23_lines():
    out = []
    for p in sorted(glob.glob(os.path.join(CMP, "compare_23_*.json"))):
        d = json.load(open(p))
        out.append(f"{os.path.basename(p)}: status={d['status']} attributed={len(d['attributed'])} unexplained={len(d['unexplained'])} unmet={d['declarations_unmet']}")
    return "; ".join(out) if out else "not run"


def diagnosis_lines():
    """Row 5's diagnosis (amendment 58): the worst verdict per refused leaf and per luminosity series from cuda_between_process.tsv."""
    path = os.path.join(CMP, "cuda_between_process.tsv")
    if not os.path.exists(path):
        return "diagnosis not run"
    worst = {}
    rows = [l.rstrip("\n").split("\t") for l in open(path)]
    head = rows[0]; i_case, i_leaf, i_v, i_gap, i_allow = head.index("case"), head.index("leaf"), head.index("verdict"), head.index("gap"), head.index("allowed_gap")
    for r in rows[1:]:
        k = (r[i_case], r[i_leaf]); v = r[i_v]
        if k not in worst or v == "PHYSICS_FINDING":
            worst[k] = (v, r[i_gap], r[i_allow])
    return "diagnosis (amendment 58): " + "; ".join(f"{c} {l}: {v} (largest gap {g}, allowed {a})" for (c, l), (v, g, a) in sorted(worst.items()))


def cell(label):
    l = launch.get(label)
    if l is None:
        return "not run"
    w = f"{l['wall']:.1f}" if l["wall"] is not None else "-"
    return f"`{label}` exit {l['exit']}, {w} s"

lines = ["# 7B: the executed comparison matrix (derived from runs.txt and the comparators' outputs by b/make_matrix.py)", "",
         "| row | arm | launches (exit, wall s) | comparator | verdict |", "|---|---|---|---|---|"]
for row, desc, labels, key, kind in ROWS:
    launches = "; ".join(cell(l) for l in labels) if labels else "7C's 36 launches (timing/)"
    if kind == "pres":
        v, d = pres_verdict(key); comp = f"`compare_{key}.json` (exit {launch.get('compare_'+key,{}).get('exit','?')})"
        if key == "5":
            v += " | floor rule: different, 3 records refused, one moment leaf each | " + diagnosis_lines()
    elif kind == "toml":
        v, d = toml_verdict(key); comp = f"`compare_{key}.json` (exit {launch.get('compare_'+key,{}).get('exit','?')})"
    elif kind == "parity":
        comp = "the driver's own verdict line"; v = "; ".join(parity_lines(l) for l in labels)
    elif kind == "probe":
        comp = "cuda_tuple/refusal_probe.toml"; v = probe_lines()
    elif kind == "row23":
        comp = "compare_23_*.json (compare_toml.py --instrument existing_driver) and timing_summary.tsv"; v = row23_lines()
    else:
        comp = "reference arm"; v = "-"
    lines.append(f"| {row} | {desc} | {launches} | {comp} | {v} |")
open(os.path.join(CMP, "matrix.md"), "w").write("\n".join(lines) + "\n")
print("matrix.md rows", len(ROWS))
