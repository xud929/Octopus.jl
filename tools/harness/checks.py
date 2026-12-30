"""Read evidence. Never launch, kill, adopt or certify a test process."""
import os
import json
import platform
import re
from pathlib import Path

from catalog import ROOT, digest, git, require


def hidden(root, *paths):
    # Git diff can silently exclude skip-worktree and assume-unchanged files.
    return any(
        s and (s[0].islower() or s[0] == "S")
        for s in git("ls-files", "-v", "-z", "--", *paths, root=root).split("\0")
    )


def source(root=ROOT):
    entry = root / "src/Octopus.jl"
    if not entry.is_file() or entry.is_symlink() or hidden(root, "src"):
        return "unknown"
    top = Path(git("rev-parse", "--show-toplevel", root=root)).resolve()
    if top != root.resolve() or git("ls-files", "--", "src/Octopus.jl", root=root) != "src/Octopus.jl":
        return "unknown"
    return (
        "modified"
        if git("status", "--porcelain", "--untracked-files=all", "--", "src/", root=root)
        else "clean"
    )


def process(pid):
    """Linux identity of the candidate. No takeover when /proc is inaccessible."""
    require(pid > 0, "expected a positive PID")
    proc = Path("/proc")
    here = dict(
        host=platform.node(),
        boot=(proc / "sys/kernel/random/boot_id").read_text().strip(),
        namespace=os.readlink(proc / "self/ns/pid"),
    )
    fields = (proc / str(pid) / "stat").read_text().rsplit(")", 1)[1].split()
    require(fields[0] not in ("Z", "X"), "process has exited")
    return dict(**here, pid=pid, start=int(fields[19]))


def liveness(saved):
    try:
        here = process(os.getpid())
        if any(saved[k] != here[k] for k in ("host", "boot", "namespace")):
            return "unknown"
        return "running" if saved == process(saved["pid"]) else "PID reused"
    except (OSError, ValueError, IndexError):
        try:
            os.kill(saved["pid"], 0)
        except ProcessLookupError:
            return "exited"
        except OSError:
            pass
        return "unknown"


def gate_log(log, files):
    header = re.findall(r"^=== PARALLEL GATE: (\d+) suite files, .*lane=full ===$", log, re.M)
    require(
        files
        and header == [str(len(files))]
        and log.count("=== PARALLEL GATE:") == 1
        and not re.search(r"^(?:=== ONLY|  shard \d+/|  keep_going=true|.*LANE SKIP)", log, re.M),
        "partial or diagnostic run",
    )
    require(log.count("=== PARALLEL GATE SUMMARY:") == 1, "missing or repeated summary")
    tail = log.split("=== PARALLEL GATE SUMMARY:")[1]
    require(tail.startswith(f" {len(files)} workers,"), "wrong worker count")
    totals = []
    for line in tail.splitlines():
        cells = line.split()
        if cells and cells[0].endswith(".jl"):
            require(len(cells) >= 10 and cells[1] == "ok", "failed worker")
            done, skip, fail, passed, failed, errored, broken = map(int, cells[-7:])
            require(
                done > 0 and passed > 0 and skip == fail == failed == errored == 0, "worker incomplete"
            )
            totals.append((cells[0], done, passed, broken))
    require(sorted(t[0] for t in totals) == sorted(files), "missing or duplicate worker")
    counts = re.findall(r"testset units expected: (\d+); exactly-once violations: (\d+)", tail)
    units = sum(t[1] for t in totals)
    require(counts == [(str(units), "0")], "unit accounting incomplete")
    accounted = re.findall(
        r"^Parallel gate: every worker .* exactly once\s*\|\s+(\d+)\s+(\d+)\s+\S+\s*$", tail, re.M
    )
    require(
        len(accounted) == 1 and accounted[0][0] == accounted[0][1] and int(accounted[0][0]) > 0,
        "missing passing accounting testset",
    )
    require(tail.rstrip().endswith("Testing Octopus tests passed"), "missing Pkg.test success")
    gpu = re.findall(r"^    CUDA arm: (\d+) scripts,", log, re.M)
    completed = re.findall(r"^    CUDA arm wall time: .*? s for (\d+) scripts ", log, re.M)
    active = bool(len(gpu) == 1 and int(gpu[0]) > 0 and gpu == completed and "NO CUDA DEVICE" not in log)
    return dict(
        workers=len(totals),
        units=units,
        passed=sum(t[2] for t in totals),
        broken=sum(t[3] for t in totals),
        accounting=int(accounted[0][0]),
        cuda=active,
    )


def gate(receipt, root=ROOT, gpu=False, identity=None):
    """Only the full parallel form. Never infer success from an exit code alone."""
    text = receipt.read_text()
    if identity is not None:
        stamps = re.findall(r"^process (.*)$", text, re.M)
        require(len(stamps) == 1 and json.loads(stamps[0]) == identity, "unrelated gate process")
    raw = receipt.with_suffix(".log").read_bytes()
    widths = re.findall(r"^full lane, four threads, parallel=([1-9]\d*)$", text, re.M)
    require(
        re.findall(r"^exit (.*)$", text, re.M) == ["0"]
        and len(widths) == 1
        and f"at most {widths[0]} workers at a time, lane=full" in raw.decode(),
        "incomplete receipt",
    )
    (tree,) = re.findall(r"^tree ([a-f0-9]{40})$", text, re.M)
    require(
        re.findall(r"^tree after (.*)$", text, re.M) == [tree]
        and text.rstrip().endswith("worktree equals index"),
        "tree changed during run",
    )
    require(re.findall(r"^([0-9a-f]{64})  .*$", text, re.M) == [digest(raw)], "log digest mismatch")
    require(
        not hidden(root)
        and git("cat-file", "-t", tree, root=root) == "tree"
        and not git("diff", "--cached", "--name-only", tree, "--", root=root)
        and not git("diff", "--name-only", "--", root=root)
        and not git("ls-files", "--others", "--exclude-standard", root=root),
        "gate does not cover checkout",
    )
    files = {
        s.split()[0]
        for s in (root / "test/suite_minutes.tsv").read_text().splitlines()
        if s and not s.startswith("#")
    }
    result = gate_log(raw.decode(), files)
    require(not gpu or result["cuda"], "CUDA arm unverified")
    return dict(tree=tree, **result)


def evidence(tsv, expected):
    """Survey and compiler experiment receipts pair a .run with a .tsv."""
    lines = tsv.read_text().splitlines()
    receipt = tsv.with_suffix(".run").read_text().splitlines()
    require(receipt[-1] == "exit 0", "failed process")
    if expected == "survey":
        require(
            receipt[2] in lines[0] and "src/ clean" in lines[0] and receipt[3].split()[0] == digest(b""),
            "source cleanliness unverified",
        )
        return "matched clean survey receipt"
    rows = [tuple(s.split("\t")[:3]) for s in lines if "\t" in s]
    fixtures = [tuple(s.split()[1:4]) for s in lines if s.startswith("fixture ")]
    require(
        len(rows) == len(set(rows)) == len(fixtures) == int(expected) > 0
        and sorted(rows) == sorted(fixtures),
        "missing or duplicate compiler cases",
    )
    return len(rows)
