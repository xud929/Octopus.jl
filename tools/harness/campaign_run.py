"""One isolated worker and its independent check, surviving loss of the monitor."""
import json
import os
import signal
import subprocess
import sys
import time
from pathlib import Path

from catalog import digest, git, require
from campaign import check_programs, submission
import checks
import campaign_store as store


def clone(root, head, work):
    # Neither tracked changes nor local Git configuration flow back to root.
    git("clone", "-q", "--no-checkout", "--no-hardlinks", "--", str(root), str(work), root=root)
    git("remote", "remove", "origin", root=work)
    git("checkout", "-q", "--detach", head, root=work)
    require(git("rev-parse", "HEAD", root=work) == head, "clone revision changed")


def apply(work, patch):
    subprocess.run(["git", "apply", "--index", "--whitespace=error", "--", str(patch)],
                   cwd=work, check=True)


def tree(work):
    require(not checks.hidden(work) and not git("diff", "--name-only", root=work)
            and not git("ls-files", "--others", "--exclude-standard", root=work), "unexpected workspace change")
    return git("write-tree", root=work)


def checked_runs(db, state, batch, plan):
    """Revalidate evidence before using it as an input or publishing a candidate."""
    records = []
    project = Path(db.execute("SELECT root FROM project").fetchone()[0])
    previous = git("rev-parse", plan["head"] + "^{tree}", root=project)
    tasks = {t["id"]: t for t in plan["tasks"]}
    rows = db.execute("""SELECT a.*,t.attempt FROM attempts a JOIN tasks t
        ON t.batch=a.batch AND t.id=a.task WHERE a.batch=? AND a.status='verified' ORDER BY a.rowid""",
                      (batch["id"],))
    for row in rows:
        spec = tasks[row["task"]]
        submission(db, spec)
        evidence = json.loads(row["receipt"])
        loc = state / row["id"]
        require(row["attempt"] == row["id"] == evidence["attempt_id"]
                and evidence["task_id"] == row["task"] and evidence["batch"] == batch["id"]
                and evidence["plan"] == batch["digest"] and evidence["spec"] == spec["digest"]
                and evidence["owner"] == json.loads(row["owner"]) and evidence["head"] == plan["head"]
                and evidence["session"] == row["session"] and evidence["exit"] == 0
                and evidence["check"] == spec["check"] and evidence["expect"] == spec["expect"]
                and evidence["worker"] == json.loads(row["worker"])
                and evidence["verifier"] == json.loads(row["verifier"])
                and evidence["input_tree"] == previous
                and row["born"] <= evidence["end"] <= min(batch["deadline"], row["born"] + spec["timeout"])
                and evidence["parents"] == [r["attempt_id"] for r in records], "unrelated evidence")
        for name in ("check.txt", "change.patch", "response.json", "request.json"):
            file = loc / name
            require(file.resolve() == file and digest(file.read_bytes()) == evidence["hashes"][name],
                    "stale evidence " + name)
        require(spec["expect"] in (loc / "check.txt").read_text().splitlines(), "missing verdict")
        previous = evidence["tree"]
        records.append(evidence)
    return records


def update(db, key, owner, status):
    with store.write(db):
        cur = db.execute("""UPDATE attempts SET heartbeat=?,status=? WHERE id=? AND owner=?
            AND status IN ('working','checking')""", (time.time(), status, key, owner))
        require(cur.rowcount == 1, "lost attempt ownership")


# The shim retains its PID across exec. Wait for durable registration before
# starting any worker or verifier, even one that exits immediately.
SHIM = """
import os, sys, time
fd=int(sys.argv[1])
go=os.read(fd,1)
os.close(fd)
if go!=b'1' or time.time()>=float(sys.argv[2]):
    sys.exit(124)
os.sched_setaffinity(0,sorted(os.sched_getaffinity(0))[:int(sys.argv[3])])
os.execv(sys.argv[4],sys.argv[4:])
"""
LOCKS = ()


def kill_group(pid):
    try:
        os.killpg(pid, signal.SIGKILL)
    except ProcessLookupError:
        return False
    return True


def invoke(db, key, owner, phase, argv, cwd, input_file, output, deadline, env,
           *, locks=None, threads=None, on_start=None):
    """Run an approved foreground command. Treat surviving children as failure."""
    require(time.time() < deadline, "time budget exhausted")
    if on_start is None:
        update(db, key, owner, "working")
    locks = LOCKS if locks is None else locks
    with open(input_file, "rb") as stdin, output.open("xb") as stdout:
        require(time.time() < deadline, "expired before launch")
        rd, wr = os.pipe()
        try:
            child = subprocess.Popen([sys.executable, "-I", "-S", "-c", SHIM, str(rd), str(deadline),
                                      str(threads or len(os.sched_getaffinity(0))), *argv],
                                     cwd=cwd, stdin=stdin, stdout=stdout, env=env, start_new_session=True,
                                     pass_fds=(*locks, rd))
        except BaseException:
            os.close(wr)
            raise
        finally:
            os.close(rd)
        try:
            with os.fdopen(wr, "wb") as signal_pipe:
                identity = checks.process(child.pid)
                if on_start:
                    on_start(identity)
                else:
                    field = "worker" if phase == "working" else "verifier"
                    with store.write(db):
                        cur = db.execute(f"""UPDATE attempts SET {field}=?,status=? WHERE id=? AND owner=?
                                             AND status='working'""", (store.encode(identity), phase, key, owner))
                        require(cur.rowcount == 1, "stale launch")
                require(time.time() < deadline, "expired before execution")
                signal_pipe.write(b"1")
            while True:
                budget = deadline - time.time()
                if budget <= 0:
                    raise TimeoutError("time budget exhausted")
                try:
                    code = child.wait(timeout=min(3, budget))
                    require(not kill_group(child.pid), "command left running descendants")
                    return code
                except subprocess.TimeoutExpired:
                    if not on_start:
                        update(db, key, owner, phase)
        except BaseException:
            if child.poll() is None:
                kill_group(child.pid)
                child.wait()
            raise


def environment(spec, folder):
    env = os.environ.copy()
    for k in ("GITHUB_TOKEN", "GH_TOKEN", "SSH_AUTH_SOCK", "GIT_DIR", "GIT_WORK_TREE",
              "GIT_INDEX_FILE", "PYTHONOPTIMIZE", "PYTHONPATH"):
        env.pop(k, None)
    for k in ("JULIA_NUM_THREADS", "OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS"):
        env[k] = str(spec["threads"])
    env["JULIA_DEPOT_PATH"] = f"{folder}/depot:{Path.home()}/.julia:"
    if "gpu" not in spec["resources"]:
        env["CUDA_VISIBLE_DEVICES"] = ""
    return env


def deliver(work, task, answer):
    files = answer["files"]
    require(isinstance(files, dict) and set(files) == set(task["outputs"]), "wrong output set")
    for name, content in files.items():
        path = work / name
        require(path.resolve() == path and isinstance(content, str) and "\0" not in content
                and len(content.encode()) <= 1048576, "invalid output " + name)
        path.parent.mkdir(exist_ok=True, parents=True)
        path.write_text(content)
        git("add", "-f", "--", name, root=work)
    git("diff", "--cached", "--check", root=work)


def execute(db, root, state, batch, plan, spec, attempt, owner):
    store.checkout(root, plan["head"])
    key = attempt["id"]
    folder = state / key
    folder.mkdir(mode=0o700)
    work, client = folder / "repo", folder / "client"
    client.mkdir()
    deadline = min(batch["deadline"], attempt["born"] + spec["timeout"])
    os.sched_setaffinity(0, sorted(os.sched_getaffinity(0))[:spec["threads"]])
    env = environment(spec, folder)
    clone(root, plan["head"], work)
    parents = checked_runs(db, state, batch, plan)
    for parent in parents:
        apply(work, state / parent["attempt_id"] / "change.patch")
        require(tree(work) == parent["tree"], "parent tree changed")
    base = tree(work)
    inputs = {}
    for name in spec["inputs"]:
        file = work / name
        require(file.resolve() == file and file.is_file() and file.stat().st_size <= 1048576,
                "invalid task input " + name)
        inputs[name] = file.read_text()
    item = submission(db, spec)
    request = dict(version=1, task_id=item["id"], attempt_id=key, head=plan["head"],
                   title=item["title"], completion=item["completion"], inputs=inputs,
                   outputs=spec["outputs"], prior=[{k: p[k] for k in ("task_id", "attempt_id", "tree", "summary")}
                                                  for p in parents])
    (folder / "request.json").write_text(store.encode(request))
    check_programs(plan)
    code = invoke(db, key, owner, "working", plan["worker"], client, folder / "request.json",
                  folder / "response.json", deadline, env)
    if code == 75:
        return "transient", {"error": "worker requested retry (75)"}
    require(code == 0, f"worker exited {code}")
    answer = json.loads((folder / "response.json").read_text())
    require(isinstance(answer, dict) and set(answer) == {"task_id", "attempt_id", "files", "summary", "session"}
            and answer["attempt_id"] == key and answer["task_id"] == item["id"], "unrelated worker reply")
    session, summary = store.line(answer["session"], 256), store.line(answer["summary"])
    # Reserve the session even when its proposal or independent check fails.
    with store.write(db):
        db.execute("UPDATE attempts SET session=? WHERE id=? AND owner=?", (session, key, owner))
    require(tree(work) == base, "worker changed checkout directly")
    deliver(work, spec, answer)
    result = tree(work)
    require(result != base, "worker produced no change")
    patch = git("diff", "--binary", base, result, root=work, binary=True)
    (folder / "change.patch").write_bytes(patch)
    check_programs(plan)
    code = invoke(db, key, owner, "checking", spec["check"], work, os.devnull,
                  folder / "check.txt", deadline, env)
    require(code == 0 and spec["expect"] in (folder / "check.txt").read_text().splitlines(),
            f"verification failed or missing required verdict (exit {code})")
    require(tree(work) == result and git("rev-parse", "HEAD", root=work) == plan["head"],
            "verifier changed candidate")
    store.checkout(root, plan["head"])
    end = time.time()
    require(end <= deadline, "verification exceeded budget")
    hashes = {p: digest((folder / p).read_bytes())
              for p in ("check.txt", "change.patch", "response.json", "request.json")}
    live = db.execute("SELECT worker,verifier FROM attempts WHERE id=?", (key,)).fetchone()
    return "verified", dict(worker=json.loads(live["worker"]), verifier=json.loads(live["verifier"]),
                            batch=batch["id"], plan=batch["digest"], spec=item["digest"],
                            task_id=item["id"], attempt_id=key, owner=json.loads(owner),
                            session=session, head=plan["head"], input_tree=base, tree=result,
                            check=spec["check"], expect=spec["expect"], exit=code, hashes=hashes,
                            parents=[p["attempt_id"] for p in parents], summary=summary, end=end)


def run(state, name, key):
    with store.database(state) as (db, root):
        owner = store.encode(checks.process(os.getpid()))
        with store.write(db):
            batch, plan = store.get_batch(db, name)
            attempt = db.execute("SELECT * FROM attempts WHERE id=? AND batch=?", (key, name)).fetchone()
            require(attempt and batch["status"] == "running", "no active batch")
            spec, = (t for t in plan["tasks"] if t["id"] == attempt["task"])
            cur = db.execute("""UPDATE attempts SET owner=?,heartbeat=?,status='working'
                                WHERE id=? AND status='starting'""", (owner, time.time(), key))
            require(cur.rowcount == 1, "duplicate attempt launch")
            store.event(db, "started", name, spec["id"], key)
        try:
            outcome, result = execute(db, root, state, batch, plan, spec, attempt, owner)
        except Exception as exc:
            outcome, result = "failed", {"error": f"{type(exc).__name__}: {exc}"[:1000]}
        with store.write(db):
            cur = db.execute("""UPDATE attempts SET status=?,receipt=?,heartbeat=?
                                WHERE id=? AND owner=? AND status IN ('working','checking')""",
                             (outcome, store.encode(result), time.time(), key, owner))
            require(cur.rowcount == 1, "stale worker")
            count = db.execute("SELECT count(*) FROM attempts WHERE batch=? AND task=?",
                               (name, spec["id"])).fetchone()[0]
            retry = outcome == "transient" and count <= plan["retries"]
            verified = outcome == "verified"
            status = "verified" if verified else ("retry" if retry else "blocked")
            due = time.time() + min(60, 2**(count-1)) if retry else 0
            cur = db.execute("""UPDATE tasks SET status=?,reason=?,due=? WHERE batch=? AND id=?
                                AND status='running' AND attempt=?""",
                             (status, result.get("error"), due, name, spec["id"], key))
            require(cur.rowcount == 1, "lost task ownership")
            db.execute("UPDATE batches SET failures=CASE WHEN ? THEN 0 ELSE failures+1 END WHERE id=?",
                       (verified, name))
            store.event(db, status, name, spec["id"], key, result.get("error", ""))


if __name__ == "__main__":
    LOCKS = tuple(map(int, sys.argv[4:]))
    run(Path(sys.argv[1]), *sys.argv[2:4])
