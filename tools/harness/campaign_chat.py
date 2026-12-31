"""One attended campaign, successive coordinators and isolated read-only reviews.

The client launches agents. A claim is durable *before* launch and is never
redispatched on resume. The operator reconciles ambiguous launches. Only the
coordinator integrates proposals. No command here commits or pushes.
"""
import json
import os
from pathlib import Path
import time
from tempfile import TemporaryDirectory

import campaign
import campaign_schedule as schedule
import campaign_store as store
from campaign_run import clone, environment, invoke
from campaign_publish import current_inputs
from catalog import ROOT, digest, git, require
import checks
import routes
import session

# Opt in on chat start only. The original queue's one_attempt index protects
# the writer. Reviews are children of that attempt, never extra consumers.
SCHEMA = """
CREATE TABLE IF NOT EXISTS chat_rounds(
    batch TEXT REFERENCES batches, position INTEGER, task TEXT, base TEXT,
    ticket TEXT UNIQUE, attempt TEXT UNIQUE REFERENCES attempts,
    coordinator TEXT UNIQUE, result TEXT,
    PRIMARY KEY(batch, position), UNIQUE(batch, task));
CREATE TABLE IF NOT EXISTS chat_jobs(
    id TEXT PRIMARY KEY, attempt TEXT REFERENCES attempts, unit TEXT, report TEXT,
    client TEXT UNIQUE, sent REAL, received REAL, hash TEXT,
    UNIQUE(attempt, unit));
"""


def eligible(db, root, tasks):
    ledger = store.ledger(root)
    protected = {s.split("\t")[1] for s in (ROOT / "tools/harness/protected.tsv").read_text().splitlines()}
    names = set()
    for spec in tasks:
        require(spec["id"] in ledger, "no eligible ledger item")
        campaign.eligible_task(db, spec, ledger, protected, names)
    return names


def available_reports(root, tasks):
    """Check both file/directory collisions and reservations consumed by earlier rounds."""
    paths = set()
    for task in tasks:
        for unit, name in task["reviews"].items():
            require(store.line(unit) == unit, "unit name has surrounding whitespace")
            campaign.relative(name)
            path = root / name
            require(name.startswith("docs/history/") and name.endswith(".md")
                    and path.resolve() == path and not path.exists()
                    and all(not parent.exists() or parent.is_dir() for parent in path.parents)
                    and not any(path.is_relative_to(p) or p.is_relative_to(path) for p in paths),
                    "conflicting or protected report")
            paths.add(path)


def start(db, root, plan):
    require(set(plan) == {"head", "goal", "seconds", "tasks"}, "unexpected chat plan")
    store.checkout(root, plan["head"])
    store.line(plan["goal"])
    campaign.number(plan["seconds"])
    tasks = plan["tasks"]
    require(isinstance(tasks, list) and tasks, "empty campaign")
    for t in tasks:
        require(set(t) == {"id", "digest", "reviews", "check", "expect"}, "unexpected round fields")
        campaign.command(t["check"])
        store.line(t["expect"])
        require(isinstance(t["reviews"], dict) and len(t["reviews"]) == 2, "two independent reviews required")
    available_reports(root, tasks)
    names = eligible(db, root, tasks)
    body = dict(plan, kind="chat", programs=campaign.programs(plan),
                max_attempts=len(tasks), no_progress=2, retries=1)
    db.executescript(SCHEMA)
    ticket = store.identifier()
    def first(batch):
        queue(db, batch, 0, tasks[0]["id"], plan["head"], ticket)
    return dict(campaign.freeze(db, body, names, on_freeze=first), ticket=ticket)


def queue(db, batch, pos, key, head, ticket):
    db.execute("INSERT INTO chat_rounds(batch,position,task,base,ticket) VALUES(?,?,?,?,?)",
               (batch, pos, key, head, digest(ticket)))
    store.event(db, "handoff reserved", batch, key, detail=head)


def status(db, batch):
    row, plan = store.get_batch(db, batch)
    require(plan.get("kind") == "chat", "not a chat batch")
    rounds = [dict(r) for r in db.execute("""SELECT position,task,base,attempt,coordinator,result
        FROM chat_rounds WHERE batch=? ORDER BY position""", (batch,))]
    for r in rounds:
        r["jobs"] = [dict(j) for j in db.execute(
            "SELECT * FROM chat_jobs WHERE attempt=? ORDER BY unit", (r["attempt"],))]
    return dict(status=row["status"], deadline=row["deadline"], failures=row["failures"], rounds=rounds)


def active(db, row, plan):
    policy = schedule.load(db, row)
    ordered = schedule.sequence(db, row, plan, policy)
    current = db.execute("SELECT * FROM chat_rounds WHERE batch=? ORDER BY position DESC LIMIT 1",
                         (row["id"],)).fetchone()
    return policy, ordered, current


def recover(db, root, state, batch):
    """Observe one SQLite snapshot. A process sighting never authorizes a restart."""
    row, plan = store.get_batch(db, batch)
    require(plan.get("kind") == "chat", "not a chat batch")
    policy, plan, current = active(db, row, plan)
    pos, attempt = current["position"], current["attempt"]
    count = pos + int(current["result"] is not None)
    prior_checks(db, state, batch, plan, count)
    now = time.time()
    reserve = policy["reserve"] if policy else 0
    remaining = int(row["deadline"] - now)
    info = dict(batch=batch, status=row["status"], deadline=row["deadline"], remaining=remaining,
                reserve=reserve, schedule=policy and policy["digest"], session=pos + 1,
                task=current["task"], coordinator=current["coordinator"], attempt=attempt,
                base=current["base"], head=git("rev-parse", "HEAD", root=root), failures=row["failures"])
    if current["result"]:
        require(row["status"] == "review" and current["result"] == info["head"], "wrong release")
        check_reports(db, root, batch, plan, pos)
        return dict(info, action="review")
    if not attempt:
        owner = schedule.reservation(db, current)
        action = "reserve launch" if policy and pos and not owner else "reconcile launch"
        if policy and pos and remaining < reserve + policy["tasks"][current["task"]]["seconds"]:
            action = "stop"
        return dict(info, action=action, reserved=owner)
    a = db.execute("SELECT * FROM attempts WHERE id=? AND task=? AND batch=?",
                   (attempt, current["task"], batch)).fetchone()
    require(a and a["status"] in ("working", "checking"), "wrong active claim")
    jobs = db.execute("SELECT * FROM chat_jobs WHERE attempt=?", (attempt,)).fetchall()
    info["jobs"] = {j["id"]: dict(client=j["client"], action=(
        "recorded" if j["received"] else "collect" if j["client"] else "reconcile" if j["sent"] else "send"))
        for j in jobs}
    info["forecast"] = schedule.forecast(row, plan, policy, pos + 1)
    if a["status"] == "checking" and a["verifier"]:
        identity = json.loads(a["verifier"])
        return dict(info, action="reconcile verifier", verifier=identity, liveness=checks.liveness(identity))
    if remaining <= reserve or row["failures"] >= plan["no_progress"]:
        return dict(info, action="stop")
    if a["status"] == "checking":
        progress = prefix(a, plan["tasks"][:pos + 1], state, info["head"])
        return dict(info, action="continue checks", completed=[r["task"] for r in progress])
    return dict(info, action="resume owner")


def prefix(attempt, tasks, state, head):
    require(attempt["status"] == "checking" and attempt["receipt"] and not attempt["verifier"],
            "missing checkpoint or unresolved verifier")
    progress = json.loads(attempt["receipt"])
    require(progress["head"] == head, "different check commit")
    results = progress["checks"]
    check_logs(state, tasks[:len(results)], results)
    return results


def check_logs(state, tasks, results):
    require(len(results) == len(tasks), "incomplete check evidence")
    for spec, result in zip(tasks, results):
        path = state / result["log"]
        require(path.parent == state and path.is_file() and not path.is_symlink(), "missing check evidence")
        data = path.read_bytes()
        require(result["task"] == spec["id"] and result["exit"] == 0
                and digest(data) == result["hash"] and spec["expect"] in data.decode().splitlines(),
                "changed check evidence")


def prior_checks(db, state, batch, plan, pos):
    """A fresh run does not replace the evidence for an earlier transfer."""
    rows = db.execute("""SELECT r.position,r.result,a.receipt FROM chat_rounds r
        JOIN attempts a ON r.attempt=a.id JOIN tasks t ON t.attempt=a.id
        WHERE r.batch=? AND r.position<? AND a.status='verified' AND t.status='verified'
        ORDER BY r.position""", (batch, pos)).fetchall()
    require(len(rows) == pos, "missing prior check evidence")
    for i, row in enumerate(rows):
        receipt = json.loads(row["receipt"])
        require(row["position"] == i and receipt["head"] == row["result"], "unrelated check evidence")
        check_logs(state, plan["tasks"][:i + 1], receipt["checks"])


def take(db, root, state, row, plan, current, ticket, coordinator, policy, launching):
    batch = row["id"]
    store.checkout(root, current["base"])
    require(current["attempt"] is None and digest(ticket) == current["ticket"], "spent or wrong handoff")
    coordinator = store.line(coordinator)
    spec = plan["tasks"][current["position"]]
    require(current["task"] == spec["id"], "wrong round")
    require(not db.execute("SELECT 1 FROM chat_jobs WHERE client=?", (coordinator,)).fetchone(),
            "reviewer identity already used")
    previous = session.snapshot(root)
    require(not previous or previous["review"], "previous closeout pending")
    require(not session.snapshot(root, name=coordinator), "use a fresh coordinator session")
    prior_checks(db, state, batch, plan, current["position"])
    eligible(db, root, [spec])
    if current["position"]:
        check_reports(db, root, batch, plan, current["position"] - 1)
    if launching:
        return schedule.launch(db, row, current, policy, coordinator)
    if policy and current["position"]:
        require(schedule.reservation(db, current) == coordinator, "missing or wrong launch reservation")

    def register(attempt, now):
        if policy and current["position"]:
            schedule.admission(row, policy, current, now)
        cur = db.execute("""UPDATE chat_rounds SET coordinator=?,attempt=?
             WHERE batch=? AND ticket=? AND attempt IS NULL""", (coordinator, attempt, batch, digest(ticket)))
        require(cur.rowcount == 1, "handoff already consumed")
        db.execute("UPDATE attempts SET status='working',heartbeat=? WHERE id=?", (now, attempt))
        for unit, report in spec["reviews"].items():
            db.execute("INSERT INTO chat_jobs(id,attempt,unit,report) VALUES(?,?,?,?)",
                       (store.identifier(), attempt, unit, report))
    key = campaign.claim(db, batch, spec["id"], on_claim=register)
    return dict(attempt=key, task=spec["id"], base=current["base"], reviews=spec["reviews"])


def review(db, root, state, a, current, deadline):
    job = db.execute("SELECT * FROM chat_jobs WHERE attempt=? AND unit=?", (a.attempt, a.unit)).fetchone()
    require(job, "unknown assignment")
    work = state / job["id"]
    if a.action == "send":
        require(not job["sent"], "assignment already dispatched")
        store.checkout(root, current["base"])
        # Interrupted preparation has no client yet. Only expose a complete
        # checkout, then recognize that exact checkout after a lost commit.
        if not work.exists():
            with TemporaryDirectory(dir=state) as tmp:
                candidate = Path(tmp) / "review"
                clone(root, current["base"], candidate)
                candidate.rename(work)
        require(work.resolve() == work and (work / ".git").is_dir()
                and not git("remote", root=work), "wrong review workspace")
        store.checkout(work, current["base"])
        change, values = "sent=?", (time.time(),)
    else:
        require(a.job == job["id"] and job["sent"] and not job["received"], "stale assignment")
        client = store.line(a.client)
        if a.action == "attach":
            require(not job["client"], "duplicate client")
            require(not db.execute("SELECT 1 FROM chat_rounds WHERE coordinator=?", (client,)).fetchone(),
                    "coordinator identity already used")
            change, values = "client=?", (client,)
        else:
            require(client == job["client"], "wrong client")
            store.checkout(work, current["base"])
            report = root / job["report"]
            require(report.is_file() and report.resolve() == report
                    and 0 < report.stat().st_size <= 1048576, "invalid review file")
            data = report.read_bytes()
            require(job["id"] in data.decode().splitlines(), "report lacks assignment identity")
            change, values = "received=?,hash=?", (time.time(), digest(data))
    with store.write(db):
        require(time.time() < deadline, "campaign expired")
        db.execute(f"UPDATE chat_jobs SET {change} WHERE id=?", (*values, job["id"]))
        store.event(db, a.action, a.batch, current["task"], a.attempt, job["id"])
    return dict(job=job["id"], unit=job["unit"], workspace=str(work), report=job["report"])


def require_clean(root, head):
    require(not checks.hidden(root) and git("rev-parse", "HEAD", root=root) == head
            and not git("status", "--porcelain", "--untracked-files=all", root=root), "checkout changed")


def check_reports(db, root, batch, plan, pos):
    for i, spec in enumerate(plan["tasks"][:pos + 1]):
        jobs = db.execute("""SELECT j.* FROM chat_jobs j JOIN chat_rounds r ON r.attempt=j.attempt
                               WHERE r.batch=? AND r.position=?""", (batch, i)).fetchall()
        require({j["unit"]: j["report"] for j in jobs} == spec["reviews"], "missing review")
        for job in jobs:
            path = job["report"]
            entry = git("ls-tree", "HEAD", "--", ":(literal)" + path, root=root)
            require(job["client"] and job["received"] and entry.startswith("100")
                    and digest(git("show", "HEAD:" + path, root=root, binary=True)) == job["hash"],
                    "missing or changed review")


def finish(db, root, state, row, plan, current, guard, policy, resume):
    """Run all dependent checks on this commit, including prior rounds' predicates."""
    batch, attempt, pos = row["id"], current["attempt"], current["position"]
    head = git("rev-parse", "HEAD", root=root)
    require_clean(root, head)
    require(head != current["base"] and git("merge-base", current["base"], head, root=root) == current["base"],
            "expected a descendant commit")
    require(git("diff", "--name-only", current["base"], head, "--", "docs/HANDOFF.md", root=root)
            and git("diff", "--name-only", current["base"], head, "--", "docs/todo.md", root=root),
            "missing handoff or ledger change")
    next_pos = pos + 1
    deadline = row["deadline"] - (policy["reserve"] if policy else 0)
    decision = schedule.forecast(row, plan, policy, next_pos)
    more = decision["next"] is not None
    require(routes.handoff(root) == ("approved" if more else "awaiting approval"), "wrong outgoing approval")
    local = session.snapshot(root)
    item = campaign.submission(db, plan["tasks"][pos])
    request = local and local.get("request", {}).get("item")
    require(local and local["review"] and local["name"] == current["coordinator"]
            and local.get("start") == current["base"] and isinstance(request, dict)
            and (request["title"], request["action"]) == (item["title"], item["completion"]),
            "matching coordinator closeout required")
    checked, pending = plan["tasks"][:next_pos], plan["tasks"][next_pos:]
    ledger = store.ledger(root)
    require(all(t["id"] not in ledger for t in checked), "completed task still in ledger")
    check_reports(db, root, batch, plan, pos)
    prior_checks(db, state, batch, plan, pos)
    available_reports(root, pending)
    eligible(db, root, pending)
    with store.write(db):
        current_inputs(db, plan)
        if resume:
            saved = db.execute("SELECT * FROM attempts WHERE id=?", (attempt,)).fetchone()
            results = prefix(saved, checked, state, head)
        else:
            results = []
            cur = db.execute("""UPDATE attempts SET status='checking',verifier=NULL,receipt=?
                WHERE id=? AND status='working'""", (store.encode(dict(head=head, checks=[])), attempt))
            require(cur.rowcount == 1, "check already claimed")
        store.event(db, "chat continued" if resume else "chat checks begun", batch, current["task"], attempt, head)
    try:
        for spec in checked[len(results):]:
            campaign.check_programs(plan)
            log = state / (store.identifier() + ".txt")
            def record(identity):
                with store.write(db):
                    db.execute("UPDATE attempts SET verifier=? WHERE id=?", (store.encode(identity), attempt))
                    store.event(db, "chat checking", batch, spec["id"], attempt, store.encode(identity))
                results.append(dict(task=spec["id"], process=identity, log=log.name))
            code = invoke(db, None, None, "checking", spec["check"], root, os.devnull, log,
                          deadline, environment(dict(threads=1, resources=[]), state),
                          locks=(guard,), threads=1, on_start=record)
            data = log.read_bytes()
            results[-1].update(exit=code, hash=digest(data))
            require(code == 0 and spec["expect"] in data.decode().splitlines(), "combined check failed " + spec["id"])
            require_clean(root, head)
            with store.write(db):
                db.execute("UPDATE attempts SET receipt=?,verifier=NULL WHERE id=?",
                           (store.encode(dict(head=head, checks=results)), attempt))
                store.event(db, "chat checked", batch, spec["id"], attempt, store.encode(results[-1]))
        check_logs(state, checked, results)
        prior_checks(db, state, batch, plan, pos)
        campaign.check_programs(plan)
        require(time.time() < deadline, "campaign expired")
        decision = schedule.forecast(row, plan, policy, next_pos)
        require((decision["next"] is not None) == more, "budget changed, update outgoing handoff")
    except Exception as exc:
        with store.write(db):
            # A registered verifier without an outcome retains its exclusive
            # claim. Only a known failure can return the writer to work.
            uncertain = results and "exit" not in results[-1]
            event = "chat check interrupted" if uncertain else "chat check failed"
            store.event(db, event, batch, current["task"], attempt,
                        store.encode(dict(error=str(exc), results=results)))
            if not uncertain:
                db.execute("UPDATE batches SET failures=failures+1 WHERE id=?", (batch,))
                db.execute("UPDATE attempts SET status='working' WHERE id=?", (attempt,))
        raise
    ticket = store.identifier() if more else None
    with store.write(db):
        current_inputs(db, plan)
        require(time.time() < deadline, "campaign expired")
        db.execute("UPDATE attempts SET status='verified',receipt=? WHERE id=?",
                   (store.encode(dict(head=head, checks=results)), attempt))
        db.execute("UPDATE tasks SET status='verified' WHERE batch=? AND attempt=?", (batch, attempt))
        db.execute("UPDATE chat_rounds SET result=? WHERE attempt=?", (head, attempt))
        db.execute("UPDATE batches SET status=?,failures=0 WHERE id=?", ("running" if more else "review", batch))
        store.event(db, "writer released", batch, current["task"], attempt, head)
        if policy:
            store.event(db, "selection", batch, current["task"], attempt, store.encode(decision))
        if more:
            queue(db, batch, next_pos, decision["next"], head, ticket)
        elif policy:
            for key, reason in decision["excluded"].items():
                db.execute("UPDATE tasks SET status='deferred',reason=? WHERE batch=? AND id=? AND status='ready'",
                           (reason, batch, key))
    return dict(head=head, checks=results, ticket=ticket, next=decision["next"])


def act(db, root, state, a, guard):
    if a.action == "start":
        return start(db, root, campaign.read_plan(a.plan))
    row, plan = store.get_batch(db, a.batch)
    require(plan.get("kind") == "chat" and row["status"] in ("ready", "running"), "no active chat campaign")
    policy, plan, current = active(db, row, plan)
    deadline = row["deadline"] - (policy["reserve"] if policy else 0)
    require(time.time() < deadline and row["failures"] < plan["no_progress"], "campaign limit reached")
    if a.action in ("take", "launch"):
        return take(db, root, state, row, plan, current, a.ticket, a.coordinator, policy, a.action == "launch")
    require(current["attempt"] == a.attempt and current["coordinator"] == a.coordinator, "stale coordinator")
    if a.action == "defer":
        return schedule.defer(db, current, policy, a.task, a.reason)
    if a.action == "schedule":
        return schedule.freeze(db, row, plan, current, campaign.read_plan(a.policy))
    if a.action in ("finish", "continue"):
        return finish(db, root, state, row, plan, current, guard, policy, a.action == "continue")
    return review(db, root, state, a, current, deadline)


def parser(cmd):
    actions = cmd.add_parser("chat", help="bounded coordinator handoffs").add_subparsers(dest="action", required=True)
    actions.add_parser("start").add_argument("plan", type=Path)
    for action in ("status", "recover", "take", "schedule", "defer", "launch", "send", "attach", "report",
                   "finish", "continue"):
        q = actions.add_parser(action)
        q.add_argument("batch")
        if action in ("status", "recover"):
            continue
        q.add_argument("coordinator")
        q.add_argument("ticket" if action in ("take", "launch") else "attempt")
        if action == "defer":
            q.add_argument("task")
            q.add_argument("reason")
        if action == "schedule":
            q.add_argument("policy", type=Path)
        if action in ("send", "attach", "report"):
            q.add_argument("unit")
        if action in ("attach", "report"):
            q.add_argument("job")
            q.add_argument("client")
