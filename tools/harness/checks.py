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
    except (OSError, ValueError, IndexError):
        # A local ESRCH is meaningful only after establishing the PID namespace.
        return "unknown"
    if (not isinstance(saved, dict) or saved.keys() != here.keys()
            or any(saved[k] != here[k] for k in ("host", "boot", "namespace"))
            or type(saved["pid"]) is not int or saved["pid"] <= 0 or type(saved["start"]) is not int):
        return "unknown"
    try:
        return "running" if saved == process(saved["pid"]) else "PID reused"
    except (OSError, ValueError, IndexError):
        try:
            os.kill(saved["pid"], 0)
        except ProcessLookupError:
            return "exited"
        except (OSError, OverflowError):
            pass
        return "unknown"


def require_stamp(text, identity):
    """Bind exactly one unambiguous, type-correct process stamp to the observed process."""
    def unique(pairs):
        obj = dict(pairs)
        require(len(obj) == len(pairs), "duplicate process field")
        return obj

    stamps = re.findall(r"^\s*process\b(.*)$", text, re.M)
    if identity is None and not stamps:
        return  # Historical standalone receipts have no process stamp.
    require(len(stamps) == 1, "expected one process stamp")
    stamp = json.loads(stamps[0], object_pairs_hook=unique)
    require(isinstance(stamp, dict) and type(stamp.get("pid")) is int and stamp["pid"] > 0
            and type(stamp.get("start")) is int and stamp["start"] >= 0
            and all(isinstance(stamp.get(k), str) and stamp[k] for k in ("host", "boot", "namespace"))
            and (identity is None or stamp == identity), "unrelated gate process")


def gate_sections(log, files, width):
    header = re.search(r"^=== PARALLEL GATE: (\d+) suite files, at most ([1-9]\d*) workers at a time, "
                       r"lane=full ===$", log, re.M)
    require(
        files and header and header[1] == str(len(files))
        and log.count("=== PARALLEL GATE:") == 1
        and not re.search(r"^(?:=== ONLY|  shard \d+/|  keep_going=true|.*LANE SKIP)", log, re.M),
        "partial or diagnostic run",
    )
    declared = re.findall(r"^  workers at a time: parallel=(.*)$", log, re.M)
    require((width is None or width == header[2]) and declared in ([], [header[2]]),
            "inconsistent gate parallelism")
    summary = re.search(r"^=== PARALLEL GATE SUMMARY: (\d+) workers, at most (\d+) at a time, wall .+ ===$",
                        log, re.M)
    require(summary and log.count("=== PARALLEL GATE SUMMARY:") == 1
            and summary.start() > header.end() and summary.groups() == header.groups(),
            "missing or inconsistent gate summary")
    return log[header.end():summary.start()], log[summary.end():]


def worker_totals(tail, files):
    """Shared Julia accounting rows. The caller checks full gate or CI shard scope."""
    totals = []
    for line in tail.splitlines():
        cells = line.split()
        if cells and cells[0].endswith(".jl"):
            require(len(cells) == 11 and cells[1] == "ok" and cells[3] == "min"
                    and all(n.isdecimal() for n in cells[4:]), "failed or malformed worker")
            done, skip, fail, passed, failed, errored, broken = map(int, cells[4:])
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
    return dict(
        workers=len(totals),
        units=units,
        passed=sum(t[2] for t in totals),
        broken=sum(t[3] for t in totals),
        accounting=int(accounted[0][0]),
    )


def gate_log(log, files, width=None):
    body, tail = gate_sections(log, files, width)
    totals = worker_totals(tail, files)
    require(tail.rstrip().split("\n")[-1].strip() == "Testing Octopus tests passed"
            and "Package Octopus errored during testing" not in log, "missing Pkg.test success")
    gpu = re.search(r"^    CUDA arm: ([1-9]\d*) scripts, ([1-9]\d*) at a time$", body, re.M)
    completed = re.search(r"^    CUDA arm wall time: .*? s for (\d+) scripts \((\d+) at a time[;)]", body, re.M)
    active = bool(gpu and completed and gpu.end() < completed.start() and gpu.groups() == completed.groups()
                  and log.count("    CUDA arm: ") == log.count("    CUDA arm wall time: ") == 1
                  and "NO CUDA DEVICE" not in log)
    return dict(totals, cuda=active)


def read_gate(receipt, root, identity, *, header="", base=None, failed=False):
    """Read the receipt and sibling log once. A failed run must have its own positive evidence."""
    data = receipt.read_bytes()
    text = data.decode()
    require(text.startswith(header), "bound gate header changed")
    require_stamp(text, identity)
    log_file = receipt.with_suffix(".log")
    raw = log_file.read_bytes()
    log = raw.decode()
    lines = text.rstrip().splitlines()
    if base is not None:
        heads = [s for s in lines if re.match(r"\s*head\b", s)]
        require(heads in ([], ["head " + base]), "wrong receipt base")
    lanes = [s for s in lines if re.match(r"\s*\w+ lane\b", s)]
    lane = len(lanes) == 1 and re.fullmatch(r"full lane, four threads, parallel=([1-9]\d*)", lanes[0])
    exits = [s for s in lines if re.match(r"\s*exit\b", s)]
    require(lane and len(exits) == 1 and re.fullmatch(r"exit (0|[1-9]\d{0,2})", exits[0]), "incomplete receipt")
    code = int(exits[0][5:])
    require((1 <= code <= 255) if failed else code == 0, "unexpected gate exit")
    trees = [s for s in lines if re.match(r"\s*tree\b", s)]
    require(len(trees) == 2 and re.fullmatch(r"tree [a-f0-9]{40}", trees[0])
            and trees[1] == "tree after " + trees[0][5:]
            and lines[-1] == "worktree equals index"
            and [s for s in lines if "worktree" in s.split()] == [lines[-1]],
            "tree changed during run")
    tree = trees[0][5:]
    checksum = digest(raw)
    sums = re.findall(r"^([0-9a-f]{64})  (.*)$", text, re.M)
    require(len(sums) == 1 and sums[0][0] == checksum, "log digest mismatch")
    named = Path(sums[0][1])
    require(str(named) == log_file.name or (root / named).resolve() == log_file.resolve(),
            "wrong sibling log")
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
    if failed:
        _, tail = gate_sections(log, files, lane[1])
        require("Testing Octopus tests passed" not in log
                and log.count("Package Octopus errored during testing") == 1
                and re.search(r"^ERROR: Package Octopus errored during testing\b", tail, re.M),
                "missing or contradictory Pkg.test failure")
        return dict(tree=tree, log_sha256=checksum, receipt_sha256=digest(data), exit=code)
    return dict(tree=tree, log_sha256=checksum, **gate_log(log, files, lane[1]))


def gate(receipt, root=ROOT, gpu=False, identity=None):
    """Only the full parallel form. Never infer success from an exit code alone."""
    result = read_gate(receipt, root, identity)
    require(not gpu or result["cuda"], "CUDA arm unverified")
    del result["log_sha256"]
    return result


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
