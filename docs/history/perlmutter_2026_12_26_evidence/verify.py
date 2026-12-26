"""Verify the original Perlmutter archive and its published extracts, without executing it."""
from collections import Counter
from hashlib import sha256
from io import BytesIO
from pathlib import Path
from statistics import median
import argparse
import math
import re
import subprocess
import tarfile

import h5py

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
RTX = ROOT / "docs/history/float32_solver_on_float64_beams_2026_12_24_evidence"


def check(ok, message):
    if not ok:
        raise ValueError(message)


def manifest(data, prefix=""):
    pairs = [line.split("  ", 1) for line in data.decode().splitlines()]
    entries = {prefix + name: digest for digest, name in pairs}
    check(len(entries) == len(pairs), "duplicate manifest member")
    return entries


def load(path):
    expected, = manifest((HERE / "archive.sha256").read_bytes()).values()
    check(sha256(path.read_bytes()).hexdigest() == expected, "wrong archive checksum")
    with tarfile.open(path) as tar:
        members = [m for m in tar if m.isfile()]
        files = {m.name.split("/", 1)[1]: tar.extractfile(m).read() for m in members}
    check(len(members) == len(files), "duplicate member")
    check(files["SHA256SUMS"] == (HERE / "members.sha256").read_bytes(), "manifest changed")
    check(set(manifest(files["SHA256SUMS"])) == files.keys() - {"SHA256SUMS"}, "coverage")
    for key, data in files.items():
        if key.endswith("SHA256SUMS") or key.endswith("REVIEW_SHA256"):
            prefix = "result/" if key.endswith("REVIEW_SHA256") else key.removesuffix("SHA256SUMS")
            entries = manifest(data, prefix)
            for name, digest in entries.items():
                check(sha256(files[name]).hexdigest() == digest, name)
            print(key, len(entries), "verified")
    return files


def sources(files, prefix, rev):
    listing = subprocess.check_output(["git", "ls-tree", "-r", rev], cwd=ROOT).decode()
    tree = {row.split("\t")[1]: row.split()[2] for row in listing.splitlines()}
    required = {k for k in tree if k.startswith(("src/", "ext/"))} | {"Project.toml", "Manifest.toml"}
    names = [k for k in tree if prefix + k in files]
    check(required <= set(names), f"incomplete source for {rev}")
    for k in names:
        blob = subprocess.check_output(["git", "hash-object", "--stdin"], cwd=ROOT, input=files[prefix + k])
        check(blob.decode().strip() == tree[k], f"{rev} differs at {k}")
    print(rev, len(names), "files match Git")


def timings(text):
    rows = {}
    for line in text.splitlines():
        solver, count = re.match(r"(\w+)\s+N=\s*(\d+)", line).groups()
        pair = re.findall(r"Float(64|32)\s+(\d+) ms \(([\d ]+)\)", line)
        check([kind for kind, _, _ in pair] == ["64", "32"], line)
        for kind, value, samples in pair:
            sample = list(map(int, samples.split()))
            check(len(sample) == 5 and median(sample) == int(value), line)
            key = (solver, int(count), kind)
            check(key not in rows, "duplicate timing")
            rows[key] = int(value)
    check(len(rows) == 8, "missing timing")
    return rows


def review(files):
    out = {}
    gpu, = [k.removesuffix("repeat.log") for k in files if k.endswith("/repeat.log")]
    hb, = [k.removesuffix("summary.txt") for k in files if k.endswith("/summary.txt")]
    sources(files, "", "c81104eee8cfec73d857e7fe22bcf0386d5060da")
    sources(files, gpu + "source/", "9a5441b6d18b0fe3178ee9af54d091ff1c1b4629")
    env = files[gpu + "environment.txt"].decode()
    check("active device = NVIDIA A100-SXM4-40GB, threads = 4" in env, "GPU identity")
    for name in ("probe", "repeat"):
        script = (RTX / (name + ".jl")).read_bytes()
        check(sha256(script).hexdigest() in env, name + " script checksum")
        text = files[gpu + name + ".log"].decode()
        out[name + ".txt"] = "".join(line.rstrip() + "\n" for line in text.splitlines())
        check(files["result/perlmutter/rtx/" + name + ".txt"] == (RTX / (name + ".txt")).read_bytes(),
              name + " RTX reference")
    a100, rtx = timings(out["repeat.txt"]), timings((RTX / "repeat.txt").read_text())
    check(a100.keys() == rtx.keys(), "different timing points")
    print("A100 medians (ms)", a100)

    # Retain step-level allocation, but omit host names, accounts and paths.
    accounting = files["result/perlmutter/accounting.log"].decode().splitlines()
    rows = [line.split("|") for line in accounting if re.match(r"^\d+(?:\.0)?\|", line)]
    check({r[0] for r in rows} == {"63927013", "63927013.0", "63927014", "63927014.0"}, "steps")
    out["jobs.tsv"] = "job\tqos\tstate\texit\telapsed\tstart_pst\tend_pst\tnodes\ttasks\tlogical_cpus\tgpus\n"
    for r in rows:
        check(r[4:6] == ["COMPLETED", "0:0"], r[0])
        gpus = re.search(r"gres/gpu=(\d+)", r[-1])
        out["jobs.tsv"] += "\t".join([r[0], *r[3:12], gpus[1] if gpus else "0"]) + "\n"

    summary = files[hb + "summary.txt"].decode()
    check("ranks=8 nodes=2 n_macro=262144 turns/arm=200 pairs=3 period=2 s" in summary, "MPI setup")
    check("FI_PROVIDER=cxi" in summary and "CRAY MPICH" in summary, "fabric")
    arms = [line for line in summary.splitlines() if line.startswith("HB-ARM ")]
    check([line.split()[2] for line in arms] == "off on on off off on".split(), "arm order")
    out["heartbeat.txt"] = re.sub(r"started\(pid \d+\)", "started", summary[summary.index("HB-ARM "):])
    hosts = Counter()
    times = [[] for _ in arms]
    out["ranks.tsv"] = "rank\tarm\tmode\tturns\twall_s\tdigest\n"
    for i in range(8):
        header, warm, *runs = files[hb + f"rank{i}.txt"].decode().splitlines()
        check(header.startswith(f"rank={i} of 8 ") and "julia_threads=8 " in header, header)
        hosts[re.search(r"host=(\S+)", header)[1]] += 1
        check(not files[hb + f"rank{i}.stderr"], f"rank {i} stderr")
        check(warm.startswith("arm=0 mode=off turns=2 ") and len(runs) == len(arms), "run count")
        digests = set()
        for j, line in enumerate(runs):
            r = dict(item.split("=") for item in line.split())
            check([r["arm"], r["mode"], r["turns"]] == [str(j+1), arms[j].split()[2], "200"], line)
            times[j].append(float(r["wall_s"]) / 200)
            digests.add(r["digest"])
            out["ranks.tsv"] += str(i) + "\t" + "\t".join(r[k] for k in ("arm","mode","turns","wall_s","digest")) + "\n"
        check(len(digests) == 1, f"rank {i} digest drift")
    check(sorted(hosts.values()) == [4,4], "node distribution")
    on, off = [], []
    for line, walls in zip(arms, times):
        active = line.split()[2] == "on"
        control = "heartbeat=2 watcher=started" if active else "heartbeat=0 watcher=none"
        check(control in line and "lock_after=released" in line and "digests=identical" in line, line)
        if active:
            check("watcher_after=gone" in line and int(re.search(r"refreshes=(\d+)",line)[1]) >= 1, line)
        check(abs(float(re.search(r"turn_time=([\d.]+)",line)[1]) - max(walls)) <= 0.51e-6, line)
        (on if active else off).append(max(walls))
    check(len(on) == len(off) == 3, "OFF/ON count")
    ratio, spread = median(on) / median(off), (max(off) - min(off)) / median(off)
    check(abs(ratio - 1) <= spread and "HB-VERDICT CLEAN:" in summary, "verdict")
    check(abs(ratio - float(re.search(r"ratio on/off=([\d.]+)",summary)[1])) <= 0.000051, "reported ratio")
    check(abs(100*spread - float(re.search(r"spread ([\d.]+) %",summary)[1])) <= 0.0051, "reported spread")
    print("OFF and ON ms/turn", 1000*median(off), 1000*median(on), "ratio", ratio, "spread", spread)
    values = set()
    for i, mode in enumerate(["off"] + [line.split()[2] for line in arms]):
        n = 200 if i else 2
        with h5py.File(BytesIO(files[hb + f"arm{i:02d}_{mode}.h5"])) as f:
            ledger = f["execution"]
            check([ledger[k][0] for k in ("start_turn", "turns", "current_turn", "rng_seed", "rng_method")] ==
                  [0, n, n-1, 123456789, b"philox"], f"ledger {i}")
            lum = f["luminosity/strong_beam_1"]
            check(list(lum["turns"]) == list(range(n)), f"luminosity turns {i}")
            v = lum["values"][...]
            check(len(v) == n and all(map(math.isfinite, v)), f"luminosity values {i}")
            if i:
                values.add(sha256(v.astype("<f8").tobytes()).hexdigest())
    check(len(values) == 1, "luminosity drift")
    print("luminosity SHA-256 (little-endian Float64)", values.pop())
    return out


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--export", type=Path, help="write the public extracts to a new directory")
    args = parser.parse_args()
    extracts = review(load(args.archive))
    if args.export:
        args.export.mkdir()
        for name, content in extracts.items():
            (args.export / name).write_text(content)
    else:
        for name, content in extracts.items():
            check((HERE / name).read_text() == content, name + " differs")
        print("All published extracts verified")
