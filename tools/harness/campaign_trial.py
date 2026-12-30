"""Two fresh worker sessions and one interrupted controller in an isolated repository."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time

from catalog import ROOT, digest, git, require
from test_workflow import checkout

TRACE = ROOT / "docs/history/survival_2026_12_30_evidence/current.trace"
FIRST, SECOND = "OCT-EXIT", "OCT-COUNT"

VERIFIER = r'''import sys, json, time, re
from pathlib import Path
trace = Path("exits.txt").read_text()
counts = {name: int(re.search(name + r" count=(\d+)", trace)[1])
          for name in ("corrector", "aperture")}
if json.loads(Path("loss.json").read_text()) != counts:
    sys.exit("wrong exit attribution")
if sys.argv[1] == "loss.json":
    time.sleep(4)  # deterministic monitor interruption window
else:
    n = sum(counts.values())
    if json.loads(Path("coordinates.json").read_text()) != {"particles":n,"coordinates":6*n}:
        sys.exit("wrong coordinate count")
print("verified " + sys.argv[1])
'''

FIXTURE = r'''import json,sys,uuid
r = json.load(sys.stdin)
out = r["outputs"][0]
if out == "loss.json":
    result = dict(corrector=259, aperture=636)
else:
    assert len(r["prior"])==1 and "loss.json" in r["inputs"]
    n=sum(json.loads(r["inputs"]["loss.json"]).values())
    result = dict(particles=n, coordinates=n*6)
print(json.dumps(dict(session=uuid.uuid4().hex, task_id=r["task_id"],attempt_id=r["attempt_id"],
                      files={out:json.dumps(result)+"\n"},summary="Counted exits")))
'''


def setup(folder):
    repo = folder / "project"
    repo.mkdir()
    checkout(repo)
    docs = repo / "docs"
    docs.mkdir()
    for name in ("decisions", "deferred", "todo"):
        shutil.copyfile(ROOT / f"docs/{name}.md", docs / f"{name}.md")
    (docs / "README.md").write_text("# Documents\n")
    (docs / "HANDOFF.md").write_text("# Supervised demonstration\n\n**Status: approved, fixture.**\n")
    with (docs / "todo.md").open("a") as out:
        out.write("\n| Trace exits | Open | Write loss.json with exactly two numeric keys, corrector and aperture, "
                  "from the counts in exits.txt. | experiment <!-- task: OCT-EXIT --> |\n")
        out.write("| Verify the handoff | Open | Read the previous result loss.json. Write coordinates.json with "
                  "exactly two numeric keys, particles for the total lost and coordinates for six times that total. "
                  "| experiment <!-- task: OCT-COUNT --> |\n")
    trace = [s for s in TRACE.read_text().splitlines() if s.startswith("CPUThreadsBackend pass=3 slot=")]
    (repo / "exits.txt").write_text("\n".join(trace[:2]) + "\n")
    (repo / "verify.py").write_text(VERIFIER)
    git("add", ".", root=repo)
    (folder / "message").write_text("test(campaign): define the disposable trial\n")
    git("commit", "-q", "-F", str(folder / "message"), root=repo)
    (folder / "fixture.py").write_text(FIXTURE)
    return repo


def task(item, **kw):
    second = item["id"] == SECOND
    out = "coordinates.json" if second else "loss.json"
    spec = dict(id=item["id"], digest=item["digest"], inputs=["loss.json"] if second else ["exits.txt"],
                outputs=[out], needs=[FIRST] if second else [], priority=10 if second else 1,
                threads=1, resources=[], timeout=300, check=[sys.executable, "-B", "verify.py", out],
                expect="verified " + out)
    return {**spec, **kw}


def plan(repo, worker, tasks):
    return dict(goal="Check the two forms of the loss counts", head=git("rev-parse", "HEAD", root=repo),
                worker=worker, tasks=tasks, threads=2, seconds=1800, resources=[], retries=1,
                no_progress=2, max_attempts=3)


def wait_phase(status, phase):
    end = time.monotonic() + 360
    while time.monotonic() < end:
        info = status()
        if any(a["status"] == phase for a in info["attempts"]):
            return info
        require(info["status"] in ("ready", "running"), "unexpected stop: " + str(info["tasks"]))
        time.sleep(0.15)
    raise TimeoutError(phase)


def trial(folder, adapter, binary):
    repo = setup(folder)
    state = folder / "state"
    base = [str(ROOT / "tools/agent"), "campaign", "--state", str(state)]

    def call(*args, code=0):
        proc = subprocess.run([*base, *args], text=True, capture_output=True)
        require(proc.returncode == code, str(args[:1]) + ": " + proc.stderr[:300])
        return json.loads(proc.stdout) if proc.stdout else proc.stderr

    call("init", "--checkout", repo)
    report = call("ledger")
    require("69" in report["blocked"] and FIRST in report["proposed"], "bad ledger routing")
    items = {i["id"]: i for i in call("status")["inbox"]}
    worker = [sys.executable, str(folder / "fixture.py")]
    if adapter != "fixture":
        worker = [str(ROOT / "tools/worker"), adapter]
        if binary:
            worker += ["--binary", binary]
    approved = plan(repo, worker, [task(items[k]) for k in (SECOND, FIRST)])
    path = folder / "approval.json"
    path.write_text(json.dumps(approved))
    batch = call("approve", path)["batch"]
    read = lambda: call("status", batch)
    monitor = subprocess.Popen([*base, "run", batch], stdout=subprocess.DEVNULL)
    try:
        first = wait_phase(read, "checking")["attempts"][0]
        require(first["verifier_liveness"] == "running" and first["task"] == FIRST, "missing live check")
        require("busy" in call("run", batch, code=1), "competing scheduler admitted")
        monitor.terminate()
        monitor.wait(timeout=10)
        again = read()["attempts"][0]
        require(again["verifier"] == first["verifier"] and again["verifier_liveness"] == "running",
                "lost the original worker")
        print("monitor interrupted, competing consumer refused, same verifier still live", flush=True)
        with ThreadPoolExecutor(max_workers=20) as pool:
            submissions = list(pool.map(lambda i: call("submit", "--key", str(i), "--title", f"Later {i}",
                                                      "--completion", "review separately")["id"], range(100)))
        require(len(set(submissions)) == 100, "lost submission")
        print("100 distinct concurrent submissions outside the approved batch", flush=True)
        outcome = call("resume", batch)
        require(outcome["status"] == "review", "batch failed: " + str(read()["tasks"]))
        results = read()
        records = [a["receipt"] for a in results["attempts"] if a["status"] == "verified"]
        require([r["task_id"] for r in records] == [FIRST, SECOND] and records[1]["parents"] ==
                [records[0]["attempt_id"]] and records[0]["session"] != records[1]["session"],
                "missing or reused session")
        require(len(results["inbox"]) == len(items)+100, "unaccounted submissions")
        change = call("export", batch)
        require(call("resume", batch)["status"] == "review", "duplicate execution")
        require(not git("status", "--porcelain", root=repo), "changed source checkout")
        call("stage", batch, "--tree", change["tree"])
        require(git("write-tree", root=repo) == change["tree"], "stage mismatch")
        print(json.dumps(dict(adapter=adapter, sessions=[digest(r["session"]) for r in records],
                              attempts=len(results["attempts"]), verified=[r["expect"] for r in records],
                              tree=change["tree"], staged=True, published=False,
                              counts=json.loads((repo / "coordinates.json").read_text()))))
    finally:
        if monitor.poll() is None:
            monitor.terminate()
            monitor.wait()


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--adapter", choices=["fixture", "codex", "claude"], default="fixture")
    p.add_argument("--binary")
    p.add_argument("--directory", type=Path, help="new local directory to retain private logs")
    args = p.parse_args()
    if args.directory:
        args.directory.mkdir(mode=0o700)
        trial(args.directory.resolve(), args.adapter, args.binary)
    else:
        with tempfile.TemporaryDirectory() as tmp:
            trial(Path(tmp), args.adapter, args.binary)
