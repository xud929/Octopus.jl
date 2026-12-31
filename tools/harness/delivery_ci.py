"""Observe one Octopus push attempt. See docs/guides/campaign.md for log intake."""
import argparse
from datetime import datetime, timezone
import fcntl
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import urllib.request

from catalog import digest, git, require
from checks import worker_totals

REPO = "xud929/Octopus.jl"
API = f"https://api.github.com/repos/{REPO}/actions/runs/"
WORKFLOW = ".github/workflows/ci.yml"
STAMP = r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?Z"
HASH = r"[a-f0-9]{64}"


def get(path):
    request = urllib.request.Request(API + path, headers={"User-Agent": "octopus-ci-observer"})
    with urllib.request.urlopen(request, timeout=20) as response:
        return json.load(response)


def one(pattern, text, label):
    matches = re.findall("^" + pattern + "$", text, re.M)
    require(len(matches) == 1, f"need one {label}")
    return matches[0]


def workflow(text):
    """Read only the job/step layout used by ci.yml. Refuse unsupported expansion."""
    jobs = re.split(r"^  (\S+): *$", text.split("\njobs:\n", 1)[-1], flags=re.M)
    keys = jobs[1::2]
    require(sorted(keys) in (["harness", "join", "test"], ["join", "test"]), "unknown workflow jobs")
    matrix = json.loads(one(r"        shard: (\[.*\])", text, "shard matrix"))
    n = len(matrix)
    require(n and matrix == list(range(1, n + 1)) and all(type(i) is int for i in matrix),
            "unknown shard matrix")
    specs = {}
    for key, block in zip(keys, jobs[2::2]):
        name = one("    name: (.+)", block, "job name")
        names = re.findall(r"^      - name: (.+)\n(?!        if: failure\(\))", block, re.M)
        require(names and len(names) == len(set(names)), "missing or duplicate required steps")
        for index in (matrix if key == "test" else [None]):
            def expand(s):
                return s.replace("${{ matrix.shard }}", str(index)).replace("${{ strategy.job-total }}", str(n))

            label = expand(name)
            require(label not in specs, "duplicate workflow job")
            specs[label] = (f"shard-{index}" if index else key, [expand(step) for step in names])
    return specs, n


def contract(sha):
    require(re.fullmatch("[a-f0-9]{40}", sha) and git("cat-file", "-t", sha) == "commit", "need full local SHA")
    specs, n = workflow(git("show", sha + ":" + WORKFLOW))
    files = {line.split()[0] for line in git("show", sha + ":test/suite_minutes.tsv").splitlines()
             if line and not line.startswith("#")}
    mpi = git("show", sha + ":test/suite/mpi.jl")
    titles = re.findall(r'^if _lane_gate\("(.+)"\)$', mpi, re.M)
    require("mpi.jl" in files and titles and len(set(titles)) == len(titles)
            and len(titles) == mpi.count("if _lane_gate("), "unknown MPI launcher layout")
    return specs, n, files, titles


def timestamp(s):
    require(isinstance(s, str) and re.fullmatch(STAMP, s), "missing UTC timestamp")
    return datetime.fromisoformat(s)


def job_log(raw, job):
    """Match a trusted connector download to the checkout, job name and execution interval."""
    text = raw.decode("utf-8-sig").replace("\r\n", "\n")
    when, name = one(f"({STAMP}) Complete job name: (.+)", text, "job banner")
    require(name == job["name"] and timestamp(job["started_at"]) <= timestamp(when) <= timestamp(job["completed_at"]),
            "log outside job interval")
    log = re.sub("^" + STAMP + " ", "", text, flags=re.M)
    require(one(r"\[command\].*/git log -1 --format=%H\n([0-9a-f]{40})", log, "checkout") == job["head_sha"],
            "wrong checkout")
    return log


def harness(log):
    counts = re.findall(r"^Ran ([1-9]\d*) tests in [\d.]+s\n\nOK$", log, re.M)
    trial = json.loads(one(r'(\{"adapter": "fixture",.*\})', log, "worker trial"))
    require(len(counts) == 2 and "\tmisses_old_new\t" in log and "\t0/0\t" in log
            and trial["staged"] is True and trial["published"] is False and trial["attempts"] == 2
            and "FAILED (" not in log, "incomplete harness")
    return dict(tests=list(map(int, counts)))


def mpi_counts(log, titles):
    require(log.count("===== worker log: mpi.jl ") == log.count("===== end of worker log: mpi.jl =====") == 1,
            "ambiguous MPI log")
    block = one(r"===== worker log: mpi\.jl \(ok, [\d.]+ min\) =====\n([\s\S]*?)"
                r"\n===== end of worker log: mpi\.jl =====", log, "MPI worker")
    counts = []
    for title in titles:
        row = one(re.escape(title) + r" +\| +([1-9]\d*) +(\d+) +\S+ *", block, "passing MPI row " + title)
        require(row[0] == row[1], "incomplete MPI testset")
        counts.append(int(row[0]))
    return counts


def shard(log, k, n, run_id, files):
    selection = one(r"  shard (\d+/\d+) of the suite files \(pw_shards, the cpu minutes\): (.*)", log,
                    "CPU shard assignment")
    assigned = selection[1].split(", ")
    require(selection[0] == f"{k}/{n}" and len(assigned) == len(set(assigned)) and set(assigned) <= files,
            "wrong shard assignment")
    start = one(r"=== PARALLEL GATE: (\d+) suite files, at most ([1-9]\d*) workers at a time, lane=full ===",
                log, "full lane")
    summary = one(r"=== PARALLEL GATE SUMMARY: (\d+) workers, at most (\d+) at a time, wall .+ ===",
                  log, "gate summary")
    require(start == summary and int(start[0]) == len(assigned)
            and log.count("=== PARALLEL GATE:") == log.count("=== PARALLEL GATE SUMMARY:") == 1
            and log.index("=== PARALLEL GATE:") < log.index("=== PARALLEL GATE SUMMARY:")
            and not re.search(r"LANE SKIP|^  keep_going=true|^=== ONLY|Package Octopus errored during testing",
                              log, re.M), "partial or diagnostic gate")
    tail = log.split("=== PARALLEL GATE SUMMARY:")[1]
    totals = worker_totals(tail, assigned)
    require(log.count("Testing Octopus tests passed") == log.count("=== SHARD ") == 1
            and re.search(r"^ +Testing Octopus tests passed *$", tail, re.M)
            and f"=== SHARD {k}/{n}: {len(files)-len(assigned)} suite files NOT RUN here ===" in tail.splitlines(),
            "missing Pkg.test success or shard banner")
    checksum = one(f"SHA256 digest of uploaded artifact zip is ({HASH})", tail, "artifact digest")
    artifact = one(rf"Artifact shard-report-{k} has been successfully uploaded! Final size is [1-9]\d* bytes\. "
                   r"Artifact ID is ([1-9]\d*)", tail, "shard upload")
    require(f"Artifact download URL: https://github.com/{REPO}/actions/runs/{run_id}/artifacts/{artifact}\n"
            in tail, "wrong artifact run")
    return dict(files=assigned, artifact=artifact, sha256=checksum, **totals)


def accounting(log, sha, n, files, shards):
    """Cross-check join output against the uploads and accounting of all contributing jobs."""
    receipts = [(str(k), s["artifact"], s["sha256"]) for k, s in enumerate(shards, 1)]
    downloads = re.findall(r"^- shard-report-(\d+) \(ID: (\d+), Size: [1-9]\d*, Expected Digest: sha256:("
                           + HASH + r")\)$", log, re.M)
    require(len({s["artifact"] for s in shards}) == n and sorted(receipts) == sorted(downloads)
            and sorted(re.findall(f"^SHA256 digest of downloaded artifact is ({HASH})$", log, re.M))
            == sorted(s["sha256"] for s in shards), "different or incomplete artifact download")
    units = sum(s["units"] for s in shards)
    header = f"=== SHARD JOIN: {n} reports for {n} shards; this checkout ({sha}): " \
             f"{len(files)} files, {units} testset units, suite digest "
    suite = one(re.escape(header) + f"({HASH}) ===", log, "join header")
    footer = f"SHARD JOIN: green: {n} shards, {len(files)} files, {units} testset units, " \
             "each exactly once, one suite, one set of settings"
    require(log.count("SHARD JOIN:") == 2 and footer in log.splitlines() and log.index(header) < log.index(footer)
            and "not run:" not in log, "missing or contradictory join verdict")
    rows = log.split(header)[1].split(footer)[0].splitlines()
    positions = [i for i, line in enumerate(rows) if line.startswith("  shard ")]
    require(len(positions) == n and sorted(f for s in shards for f in s["files"]) == sorted(files)
            and len(re.findall(r"^    \S+\.jl.* min$", log, re.M)) == len(files),
            "incomplete suite")
    seen = set()
    for pos in positions:
        marker = re.fullmatch(rf"  shard (\d+)/{n} \(.*/shard-report-\1/shard_report.tsv\): lane full, (\d+) workers",
                              rows[pos])
        require(marker and 1 <= int(marker[1]) <= n and marker[1] not in seen, "invalid join shard")
        seen.add(marker[1])
        expected = shards[int(marker[1])-1]["files"]
        workers = [re.fullmatch(r"    (\S+\.jl) *ok +[\d.]+ min", line)
                   for line in rows[pos+1:pos+1+len(expected)]]
        require(int(marker[2]) == len(expected) and all(workers)
                and sorted(m[1] for m in workers) == sorted(expected), "wrong or failed joined worker")
    return dict(suite=suite, files=len(files), units=units)


def positive(value):
    return type(value) is int and value > 0


def inspect(run, page, folder, sha, run_id, attempt):
    """Never infer an unobserved result from the run or another job."""
    require(run["repository"]["full_name"] == run["head_repository"]["full_name"] == REPO
            and run["event"] == "push" and run["path"] == WORKFLOW and run["head_branch"] == "main"
            and run["head_sha"] == sha and positive(run["id"]) and run["id"] == run_id
            and positive(run["run_attempt"]) and run["run_attempt"] == attempt, "wrong push or attempt")
    start = timestamp(run["run_started_at"])
    specs, n, files, titles = contract(sha)
    jobs = page["jobs"]
    require(type(page["total_count"]) is int and len(jobs) == page["total_count"], "incomplete job page")
    checks = {key: "pending" for key, _ in specs.values()}
    checks.setdefault("harness", "absent")
    checks["mpi"] = "pending"
    details, logs, ids, issues = {}, {}, {}, {}
    join_log = None
    failed = run["status"] == "completed" and run["conclusion"] != "success"
    for job in jobs:
        name, jid = job["name"], job["id"]
        require(positive(jid) and jid not in ids.values() and name in specs
                and positive(job["run_id"]) and job["run_id"] == run_id
                and positive(job["run_attempt"]) and job["run_attempt"] == attempt
                and job["head_sha"] == sha and job["head_branch"] == "main"
                and job["run_url"] == API + str(run_id), "wrong, unknown or repeated job")
        key, required = specs[name]
        require(key not in ids, "duplicate job name")
        ids[key] = jid
        if job["status"] != "completed":
            continue
        if job["conclusion"] != "success":
            checks[key] = "failed"
            failed = True
        if not job["started_at"] or timestamp(job["started_at"]) < start:
            issues[key] = "job predates attempt or has no start"
        path = folder / f"{jid}.log"
        if not path.exists():
            issues.setdefault(key, "missing log")
            continue
        require(path.is_file() and not path.is_symlink(), "redirected job log")
        raw = path.read_bytes()
        logs[key] = digest(raw)
        try:
            log = job_log(raw, job)
            if key == "join":
                details["not_run"] = re.findall(r"^  not run: (\S+\.jl unit \d+) ", log, re.M)
                details["verdict"] = re.findall(r"^SHARD JOIN: .+$", log, re.M)
                if re.search(r"^  shard \d+/\d+: mpi\.jl ended ", log, re.M):
                    checks["mpi"] = "failed"
            elif key.startswith("shard-") and re.search(r"^  mpi\.jl +(failed|crashed|hung|missing) ", log, re.M):
                checks["mpi"] = "failed"
            if checks[key] == "failed" or key in issues:
                continue
            steps = job["steps"]
            for step in required:
                hits = [s for s in steps if s["name"] == step]
                require(len(hits) == 1 and hits[0]["status"] == "completed"
                        and hits[0]["conclusion"] == "success", "missing or unsuccessful step: " + step)
            require("##[error]" not in log, "error annotation in success log")
            if key == "harness":
                details[key] = harness(log)
            elif key == "join":
                join_log = log
                continue  # compare only after collecting all shard uploads
            else:
                details[key] = shard(log, key.split("-")[1], n, run_id, files)
                if "mpi.jl" in details[key]["files"]:
                    details["mpi"] = dict(shard=key, passed=mpi_counts(log, titles))
                    if checks["mpi"] != "failed":
                        checks["mpi"] = "passed"
            checks[key] = "passed"
        except (ValueError, KeyError, TypeError) as exc:
            issues.setdefault(key, str(exc))

    keys = [f"shard-{k}" for k in range(1, n + 1)]
    if join_log is not None:
        try:
            require(all(checks[k] == "passed" for k in keys), "unverified shard evidence")
            details["join"] = accounting(join_log, sha, n, files, [details[k] for k in keys])
            checks["join"] = "passed"
        except ValueError as exc:
            issues["join"] = str(exc)
    complete = run["status"] == "completed" and run["conclusion"] == "success"
    verdict = "failed" if failed or "failed" in checks.values() else (
        "passed" if complete and not issues and set(checks.values()) == {"passed"} else "pending")
    return dict(sha=sha, run_id=run_id, attempt=attempt, number=run["run_number"], status=run["status"],
                conclusion=run["conclusion"], verdict=verdict, checks=checks, jobs=ids, issues=issues,
                details=details, logs=logs)


def consistent(previous, run, page, result):
    """A new poll can add jobs and outcomes. It cannot replace completed work."""
    old = previous["run"]
    for field in ("id", "run_number", "workflow_id", "head_sha", "run_attempt", "run_started_at"):
        require(old[field] == run[field], "changed run identity: " + field)
    if old["status"] == "completed":
        require(run["status"] == "completed" and old["conclusion"] == run["conclusion"],
                "changed final outcome")
    jobs = {job["id"]: job for job in page["jobs"]}
    for before in previous["page"]["jobs"]:
        now = jobs.get(before["id"])
        require(now and before["name"] == now["name"], "lost or replaced job")
        if before["status"] == "completed":
            require(all(before[k] == now[k] for k in ("status", "conclusion", "started_at", "completed_at", "steps")),
                    "changed completed job")
    for key, checksum in previous["result"]["logs"].items():
        require(result["logs"].get(key) == checksum, "lost or changed job log")


def observe(folder, sha, run_id, attempt):
    """One foreground poll, with an append-only receipt per observation in a private directory."""
    require(positive(run_id) and positive(attempt) and re.fullmatch("[a-f0-9]{40}", sha),
            "invalid commit, run or attempt")
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    history = folder / f"{run_id}-{attempt}"
    history.mkdir(mode=0o700, exist_ok=True)
    with (history / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        previous = None
        records = sorted(history.glob("*.json"))
        for i, path in enumerate(records):
            data = path.read_bytes()
            require(path.name == f"{i:06}-{digest(data)}.json", "changed or missing observation")
            previous = json.loads(data)
        run = get(str(run_id))
        page = get(f"{run_id}/attempts/{attempt}/jobs?per_page=100")
        result = inspect(run, page, folder, sha, run_id, attempt)
        if previous:
            consistent(previous, run, page, result)
        if result["verdict"] == "passed":
            current = get(str(run_id))
            require(current == run, "run changed while collecting evidence")
        for key, checksum in result["logs"].items():
            path = folder / f"{result['jobs'][key]}.log"
            require(not path.is_symlink() and digest(path.read_bytes()) == checksum, "log changed during observation")
        data = json.dumps(dict(observed=datetime.now(timezone.utc).isoformat(), run=run, page=page,
                               result=result), sort_keys=True).encode()
        name = f"{len(records):06}-{digest(data)}.json"
        with tempfile.NamedTemporaryFile(dir=history) as temp:
            temp.write(data)
            temp.flush()
            os.fsync(temp.fileno())
            os.link(temp.name, history / name)
        fd = os.open(history, os.O_DIRECTORY)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)
        return dict(result, observation=name)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="private evidence directory containing JOB_ID.log files")
    parser.add_argument("sha")
    parser.add_argument("run", type=int)
    parser.add_argument("attempt", type=int)
    args = parser.parse_args()
    try:
        result = observe(args.folder, args.sha, args.run, args.attempt)
    except (OSError, ValueError, KeyError, TypeError, subprocess.CalledProcessError) as exc:
        print(f"unverified: {exc}", file=sys.stderr)
        return 2
    print(json.dumps(result, indent=2))
    return {"passed": 0, "failed": 1, "pending": 2}[result["verdict"]]


if __name__ == "__main__":
    sys.exit(main())
