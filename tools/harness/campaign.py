"""Operator-approved batches. Producers can only propose work via the inbox."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import time
from contextlib import ExitStack

from catalog import ROOT, digest, git, require
import checks
import campaign_store as store

PLAN = {"head", "goal", "seconds", "max_attempts", "no_progress", "retries", "threads",
        "resources", "worker", "tasks"}
TASK = {"id", "digest", "priority", "needs", "threads", "resources", "timeout",
        "inputs", "outputs", "check", "expect"}


def number(n, low=1, high=86400):
    require(type(n) is int and low <= n <= high, f"integer outside {low}..{high}")


def strings(values):
    require(isinstance(values, list) and all(isinstance(v, str) and v.strip() for v in values),
            "expected a list of nonempty strings")
    require(len(values) == len(set(values)), "duplicate list entry")


def command(argv):
    require(isinstance(argv, list) and argv and all(isinstance(v, str) and "\0" not in v for v in argv)
            and Path(argv[0]).is_absolute() and Path(argv[0]).is_file() and os.access(argv[0], os.X_OK),
            "approved commands need an absolute executable and an argument list")


def read_plan(path):
    """Reject ambiguous fields at every level before freezing either kind of plan."""
    def unique(pairs):
        obj = dict(pairs)
        require(len(obj) == len(pairs), "duplicate plan field")
        return obj
    return json.loads(path.read_text(), object_pairs_hook=unique)


def programs(plan):
    """Pin absolute program and script arguments. Repository files are bound by HEAD."""
    result = {}
    for argv in [plan.get("worker", []), *(t["check"] for t in plan["tasks"])]:
        for arg in argv:
            path = Path(arg)
            if not path.is_absolute() or arg in result or not path.is_file():
                continue
            with path.open("rb") as f:
                result[arg] = hashlib.file_digest(f, "sha256").hexdigest()
    return result


def check_programs(plan):
    require(plan["programs"] == programs(plan), "approved executable or script changed")


def relative(name):
    p = Path(store.line(name, 240))
    require(p.as_posix() == name and not p.is_absolute() and p.parts
            and not any(x.startswith((".", "-")) for x in p.parts)
            and p.parts[0] not in ("local", "result"), "invalid workspace path " + name)


def submission(db, task):
    row = db.execute("SELECT * FROM inbox WHERE id=?", (task["id"],)).fetchone()
    require(row and row["digest"] == task["digest"] ==
            digest(store.encode([row["source"], row["title"], row["completion"]])),
            "unknown task or stale submission digest")
    return dict(row)


def eligible_task(db, t, eligible, protected, names):
    item = submission(db, t)
    key = item["id"]
    require(not item["stale"], "stale source, review the current issue")
    require(item["title"] not in protected, "protected declaration needs manual review")
    require(not any(title == item["title"] and other != key
                    for other, (_, title, _, _) in eligible.items()), "use the existing ledger ID")
    require(key not in names, "duplicate task")
    names.add(key)
    if item["source"].startswith("ledger:") or key in eligible:
        require(key in eligible and eligible[key][0] == "todo" and eligible[key][2].startswith("Open")
                and (eligible[key][1], eligible[key][3]) == (item["title"], item["completion"]),
                "blocked or changed ledger item " + key)


def approve(db, root, plan):
    require(isinstance(plan, dict) and set(plan) in (PLAN, PLAN | {"close_handoff"}),
            "expected plan fields " + str(sorted(PLAN)) + " and optional close_handoff")
    require(type(plan.get("close_handoff", False)) is bool, "close_handoff must be a boolean")
    store.checkout(root, plan["head"])
    store.line(plan["goal"])
    for k in ("seconds", "max_attempts", "no_progress", "threads"):
        number(plan[k])
    number(plan["retries"], 0, 10)
    command(plan["worker"])
    strings(plan["resources"])
    require(set(plan["resources"]) <= {"gpu", "suite"}, "unknown resource")
    require(isinstance(plan["tasks"], list) and plan["tasks"], "empty batch")
    eligible = store.ledger(root)
    names, outputs = set(), set()
    protected = {s.split("\t")[1] for s in (ROOT / "tools/harness/protected.tsv").read_text().splitlines()}
    for t in plan["tasks"]:
        require(isinstance(t, dict) and set(t) == TASK, "expected task fields " + str(sorted(TASK)))
        eligible_task(db, t, eligible, protected, names)
        for k in ("resources", "inputs", "outputs", "needs"):
            strings(t[k])
        require(set(t["resources"]) <= set(plan["resources"]), "unapproved resource")
        number(t["priority"], 0, 100)
        number(t["threads"], 1, plan["threads"])
        number(t["timeout"], 1, plan["seconds"])
        command(t["check"])
        store.line(t["expect"])
        for name in t["inputs"] + t["outputs"]:
            relative(name)
        require(t["outputs"], "each task must produce a reviewable file")
        for name in t["outputs"]:
            require(Path(name).name not in {"AGENTS.md", "CLAUDE.md"} and name not in outputs
                    and name not in {"docs/todo.md", "docs/README.md", "docs/HANDOFF.md",
                                     "docs/decisions.md", "docs/deferred.md", "docs/registry_snapshot.md"}
                    and not name.startswith(("docs/history/", "tools/")), "protected or repeated output " + name)
            require(not any(Path(name).is_relative_to(other) or Path(other).is_relative_to(name)
                            for other in outputs), "overlapping output paths")
            outputs.add(name)
    for t in plan["tasks"]:
        # A script argument can be extensionless. Protect the first operand
        # of an interpreter as well as conventional scripts anywhere in argv.
        argv = t["check"]
        interpreter = Path(argv[0]).name.lower().startswith(
            ("python", "julia", "ruby", "bash", "sh", "node", "perl"))
        operand = next((i for i, arg in enumerate(argv[1:], 1) if not arg.startswith("-")), None)
        for i, arg in enumerate(argv[1:], 1):
            if (interpreter and i == operand) or arg.lower().endswith((".py", ".jl", ".rb", ".sh", ".js", ".pl")):
                require(os.path.normpath(arg) not in outputs, "worker cannot replace its verifier")
    plan = {**plan, "programs": programs(plan)}
    dependencies(plan["tasks"])
    return freeze(db, plan, names)


def dependencies(tasks):
    """Require a closed acyclic graph before accepting either kind of schedule."""
    remaining = {t["id"]: set(t["needs"]) for t in tasks}
    while remaining:
        ready = {k for k, deps in remaining.items() if not deps}
        require(ready, "unknown dependency or cycle")
        remaining = {k: deps - ready for k, deps in remaining.items() if k not in ready}


def freeze(db, plan, names, *, on_freeze=None):
    batch, body, now = store.identifier(), store.encode(plan), time.time()
    with store.write(db):
        for t in plan["tasks"]:
            require(not submission(db, t)["stale"], "source changed during approval")
        for key in names:
            require(not db.execute("SELECT 1 FROM tasks WHERE id=? AND status IN ('verified','published')",
                                   (key,)).fetchone(), "already verified or published " + key)
        db.execute("INSERT INTO batches(id,plan,digest,created,deadline,status) VALUES(?,?,?,?,?,'ready')",
                   (batch, body, digest(body), now, now + plan["seconds"]))
        db.executemany("INSERT INTO tasks(batch,id,status) VALUES(?,?,'ready')",
                       ((batch, key) for key in sorted(names)))
        if on_freeze is not None:
            on_freeze(batch)
        store.event(db, "approved", batch, detail=digest(body))
    return dict(batch=batch, digest=digest(body), deadline=now + plan["seconds"])


def resources(stack, task):
    require(task["threads"] <= len(os.sched_getaffinity(0)), "CPU budget unavailable")
    fds = [stack.enter_context(store.lock(resource)) for resource in sorted(task["resources"])]
    if "gpu" in task["resources"]:
        cards = subprocess.check_output(["nvidia-smi", "--query-gpu=index", "--format=csv,noheader"],
                                        text=True, timeout=10)
        busy = subprocess.check_output(["nvidia-smi", "--query-compute-apps=pid", "--format=csv,noheader"],
                                       text=True, timeout=10)
        require(cards.strip() and not busy.strip(), "GPU unavailable")
    if "suite" in task["resources"]:
        for proc in Path("/proc").glob("[0-9]*/cmdline"):
            try:
                argv = proc.read_bytes().split(b"\0")
            except OSError:
                continue
            if b"julia" in argv[0] and any(b"Pkg.test(" in arg or b"runtests.jl" in arg for arg in argv):
                raise ValueError("Julia suite already active")
    return fds


def claim(db, batch, name, *, on_claim=None):
    attempt = store.identifier()
    with store.write(db):
        now = time.time()
        row, plan = store.get_batch(db, batch)
        require((plan.get("kind") == "chat") == (on_claim is not None), "wrong claim route")
        count = db.execute("SELECT count(*) FROM attempts WHERE batch=?", (batch,)).fetchone()[0]
        require(row["status"] in ("ready", "running") and now < row["deadline"]
                and row["failures"] < plan["no_progress"] and count < plan["max_attempts"],
                "batch is not eligible")
        # Intake can mark a source stale after approval and before this transaction.
        for spec in plan["tasks"]:
            require(not submission(db, spec)["stale"], "stale source, review the current issue")
        cur = db.execute("""UPDATE tasks SET status='running', attempt=?, reason=NULL
                            WHERE batch=? AND id=? AND status IN ('ready','retry') AND due<=?""",
                         (attempt, batch, name, now))
        require(cur.rowcount == 1, "task already claimed or ineligible")
        db.execute("INSERT INTO attempts(id,batch,task,born,status) VALUES(?,?,?,?,'starting')",
                   (attempt, batch, name, now))
        db.execute("UPDATE batches SET status='running' WHERE id=?", (batch,))
        if on_claim is not None:
            on_claim(attempt, now)
        store.event(db, "claimed", batch, name, attempt)
    return attempt


def stop(db, batch, status, why):
    with store.write(db):
        db.execute("UPDATE batches SET status=? WHERE id=?", (status, batch))
        store.event(db, status, batch, detail=why)
    return dict(batch=batch, status=status, reason=why)


def dispatch(db, root, state, batch, guard):
    """Called under the checkout lock. The detached runner inherits that lock."""
    while True:
        row, plan = store.get_batch(db, batch)
        require(plan.get("kind") != "chat", "use chat status to resume delegated work")
        if row["status"] not in ("ready", "running"):
            return dict(batch=batch, status=row["status"])
        store.checkout(root, plan["head"])
        check_programs(plan)
        tasks = {r["id"]: r for r in db.execute("SELECT * FROM tasks WHERE batch=?", (batch,))}
        # No surviving lock holder and no durable outcome. A lost heartbeat
        # alone cannot authorize a retry, even after a host reboot.
        if any(t["status"] == "running" for t in tasks.values()):
            return stop(db, batch, "uncertain", "interrupted runner, reconcile process and evidence manually")
        done = {k for k, t in tasks.items() if t["status"] == "verified"}
        if len(done) == len(tasks):
            return stop(db, batch, "review", "all task checks verified, publication requires review")
        count = db.execute("SELECT count(*) FROM attempts WHERE batch=?", (batch,)).fetchone()[0]
        if time.time() >= row["deadline"] or count >= plan["max_attempts"] or row["failures"] >= plan["no_progress"]:
            return stop(db, batch, "stopped", "time, attempt or no-progress limit reached")
        waiting, reasons = [], {}
        for task in sorted(plan["tasks"], key=lambda t: (-t["priority"], t["id"])):
            t = tasks[task["id"]]
            if t["status"] not in ("ready", "retry") or not set(task["needs"]) <= done:
                continue
            if t["due"] > time.time():
                waiting.append(t["due"])
                continue
            with ExitStack() as stack:
                try:
                    fds = resources(stack, task)
                except (OSError, ValueError, subprocess.SubprocessError) as exc:
                    reasons[t["id"]] = str(exc)
                    continue
                attempt = claim(db, batch, t["id"])
                runner = Path(__file__).with_name("campaign_run.py")
                with (state / (attempt + ".log")).open("xb") as log:
                    locks = (guard, *fds)
                    child = subprocess.Popen([sys.executable, "-B", str(runner), state, batch, attempt,
                                              *map(str, locks)], pass_fds=locks, stdin=subprocess.DEVNULL,
                                             stdout=log, stderr=log, start_new_session=True)
                    child.wait()
            break
        else:
            if reasons:
                return dict(batch=batch, status="waiting", unavailable=reasons)
            if waiting:
                time.sleep(max(0, min(min(waiting), row["deadline"]) - time.time()))
                continue
            return stop(db, batch, "stopped", "no eligible work, review failures and dependencies")


def supervise(db, root, state, batch, resume):
    deadline = store.get_batch(db, batch)[0]["deadline"]
    while True:
        with ExitStack() as stack:
            try:
                guard = stack.enter_context(store.lock(str(root)))
            except BlockingIOError:
                if not resume or time.time() >= deadline:
                    raise
                time.sleep(0.5)
                continue
            return dispatch(db, root, state, batch, guard)


def retire(db, root, batch):
    """Release a stopped plan explicitly. Keep evidence, never change Git."""
    row, plan = store.get_batch(db, batch)
    require(plan.get("kind") != "chat", "chat work needs attended reconciliation")
    store.checkout(root, plan["head"])
    require(row["status"] in {"stopped", "review", "ready", "uncertain", "assembling"},
            "cannot retire a staged, running or published batch")
    for attempt in store.status(db, batch)["attempts"]:
        for k in ("liveness", "worker_liveness", "verifier_liveness"):
            require(attempt.get(k, "exited") in ("exited", "PID reused"), "process running or unknown")
    with store.write(db):
        db.execute("UPDATE batches SET status='retired' WHERE id=?", (batch,))
        db.execute("UPDATE tasks SET status='retired' WHERE batch=?", (batch,))
        db.execute("""UPDATE attempts SET status='interrupted' WHERE batch=?
                      AND status IN ('working','starting','checking')""", (batch,))
        store.event(db, "retired", batch)
    return dict(retired=batch)


def watch(db, root, state, seconds):
    """Wait for admission. An executing plan retains its own independent limits."""
    number(seconds)
    until = time.monotonic() + seconds
    while time.monotonic() < until:
        active = db.execute("SELECT id FROM batches WHERE status IN ('ready','running')").fetchone()
        if active:
            result = supervise(db, root, state, active["id"], False)
            if result["status"] != "waiting":
                return result
        time.sleep(min(1, max(0, until - time.monotonic())))
    return dict(status="idle", reason="bounded wait elapsed")


def parser(sub):
    p = sub.add_parser("campaign", help="bounded single-consumer task queue")
    p.add_argument("--state", required=True, type=Path, help="private local directory outside the checkout")
    cmd = p.add_subparsers(dest="operation", required=True)
    import campaign_chat
    campaign_chat.parser(cmd)
    cmd.add_parser("init").add_argument("--checkout", type=Path, default=ROOT)
    q = cmd.add_parser("submit")
    for name in ("key", "title", "completion"):
        q.add_argument("--" + name, required=True)
    cmd.add_parser("ledger")
    admit = cmd.add_parser("admit", help="attended staging of one reviewed open proposal")
    admit.add_argument("id")
    admit.add_argument("--head", required=True)
    admit.add_argument("--digest", required=True)
    watch = cmd.add_parser("watch", help="wait for an approved plan or free resources, then drain once")
    watch.add_argument("--seconds", type=int, required=True)
    cmd.add_parser("issues").add_argument("--repo", required=True)
    cmd.add_parser("status").add_argument("batch", nargs="?")
    cmd.add_parser("approve").add_argument("plan", type=Path)
    for op in ("run", "resume", "retire", "export", "stage", "bind", "rebind", "confirm"):
        q = cmd.add_parser(op)
        q.add_argument("batch")
        if op == "stage":
            q.add_argument("--tree", required=True)
        if op == "rebind":
            q.add_argument("--failed", type=Path, required=True, help="currently bound failed receipt")
        if op in ("bind", "rebind"):
            q.add_argument("--pid", type=int, required=True)
            q.add_argument("--receipt", type=Path, required=True)
        if op == "confirm":
            q.add_argument("--receipt", type=Path, required=True)
            q.add_argument("--commit", required=True)


def main(a):
    op = a.operation
    state = a.state.absolute()
    with store.database(state, a.checkout if op == "init" else None) as (db, root):
        if op == "chat":
            import campaign_chat
            if a.action in ("status", "recover"):
                # Read a single snapshot even while a verifier owns the checkout.
                db.execute("BEGIN")
                if a.action == "recover":
                    return campaign_chat.recover(db, root, state, a.batch)
                return campaign_chat.status(db, a.batch)
            with store.lock(str(root)) as guard:
                return campaign_chat.act(db, root, state, a, guard)
        if op == "init":
            return dict(root=str(root), state=str(state))
        if op == "submit":
            return store.submit(db, "local:" + store.line(a.key, 200), a.title, a.completion)
        if op == "issues":
            return store.import_issues(db, a.repo)
        if op == "status":
            return store.status(db, a.batch)
        if op == "ledger":
            return store.import_ledger(db, root)
        if op == "watch":
            return watch(db, root, state, a.seconds)
        if op == "admit":
            from campaign_publish import admit
            with store.lock(str(root)):
                return admit(db, root, state, a.id, a.digest, a.head)
        if op == "approve":
            with store.lock(str(root)):
                return approve(db, root, read_plan(a.plan))
        if op in ("run", "resume"):
            return supervise(db, root, state, a.batch, op == "resume")
        from campaign_publish import publish
        with store.lock(str(root)) as guard:
            if op == "retire":
                return retire(db, root, a.batch)
            return publish(db, root, state, a, guard=guard)
