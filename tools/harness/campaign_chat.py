"""One attended campaign, successive coordinators and isolated read-only reviews.

The client launches agents. A claim is durable *before* launch and is never
redispatched on resume. The operator reconciles ambiguous launches. Only the
coordinator integrates proposals. No command here commits or pushes.
"""
import json
import os
from pathlib import Path
import time

import campaign
import campaign_store as store
from campaign_run import clone, environment, invoke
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


def start(db, root, plan):
    require(set(plan) == {"head", "goal", "seconds", "tasks"}, "unexpected chat plan")
    store.checkout(root, plan["head"])
    store.line(plan["goal"])
    campaign.number(plan["seconds"])
    tasks = plan["tasks"]
    require(isinstance(tasks, list) and tasks, "empty campaign")
    paths = set()
    for t in tasks:
        require(set(t) == {"id", "digest", "reviews", "check", "expect"}, "unexpected round fields")
        campaign.command(t["check"])
        store.line(t["expect"])
        require(isinstance(t["reviews"], dict) and len(t["reviews"]) == 2, "two independent reviews required")
        for unit, path in t["reviews"].items():
            store.line(unit)
            campaign.relative(path)
            require(path.startswith("docs/history/") and path.endswith(".md") and path not in paths
                    and not (root / path).exists(), "conflicting or protected report")
            paths.add(path)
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


def take(db, root, batch, plan, current, ticket, coordinator):
    store.checkout(root, current["base"])
    require(current["attempt"] is None and digest(ticket) == current["ticket"], "spent or wrong handoff")
    coordinator = store.line(coordinator)
    spec = plan["tasks"][current["position"]]
    require(current["task"] == spec["id"], "wrong round")
    eligible(db, root, [spec])
    def register(attempt, now):
        cur = db.execute("""UPDATE chat_rounds SET coordinator=?,attempt=?
             WHERE batch=? AND ticket=? AND attempt IS NULL""", (coordinator, attempt, batch, digest(ticket)))
        require(cur.rowcount == 1, "handoff already consumed")
        db.execute("UPDATE attempts SET status='working',heartbeat=? WHERE id=?", (now, attempt))
        for unit, report in spec["reviews"].items():
            db.execute("INSERT INTO chat_jobs(id,attempt,unit,report) VALUES(?,?,?,?)",
                       (store.identifier(), attempt, unit, report))
    key = campaign.claim(db, batch, spec["id"], on_claim=register)
    return dict(attempt=key, task=spec["id"], base=current["base"], reviews=spec["reviews"])


def review(db, root, state, a, current):
    job = db.execute("SELECT * FROM chat_jobs WHERE attempt=? AND unit=?", (a.attempt, a.unit)).fetchone()
    require(job, "unknown assignment")
    work = state / job["id"]
    if a.action == "send":
        require(not job["sent"], "assignment already dispatched")
        store.checkout(root, current["base"])
        clone(root, current["base"], work)
        change, values = "sent=?", (time.time(),)
    else:
        require(a.job == job["id"] and job["sent"] and not job["received"], "stale assignment")
        client = store.line(a.client)
        if a.action == "attach":
            require(not job["client"] and client != current["coordinator"], "invalid or duplicate client")
            change, values = "client=?", (client,)
        else:
            require(client == job["client"], "wrong client")
            store.checkout(work, current["base"])
            report = root / job["report"]
            require(report.resolve() == report and 0 < report.stat().st_size <= 1048576, "invalid review file")
            data = report.read_bytes()
            require(job["id"] in data.decode().splitlines(), "report lacks assignment identity")
            change, values = "received=?,hash=?", (time.time(), digest(data))
    with store.write(db):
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
            require(job["client"] and job["received"] and digest(git(
                "show", "HEAD:" + job["report"], root=root, binary=True)) == job["hash"],
                "missing or changed review")


def finish(db, root, state, row, plan, current, guard):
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
    more = next_pos < len(plan["tasks"])
    require(routes.handoff(root) == ("approved" if more else "awaiting approval"), "wrong outgoing approval")
    local = session.snapshot(root)
    require(local and local["review"] and local["name"] == current["coordinator"], "coordinator closeout required")
    check_reports(db, root, batch, plan, pos)
    if more:
        eligible(db, root, [plan["tasks"][next_pos]])
    with store.write(db):
        cur = db.execute("UPDATE attempts SET status='checking' WHERE id=? AND status='working'", (attempt,))
        require(cur.rowcount == 1, "check already claimed")
    results = []
    try:
        for spec in plan["tasks"][:next_pos]:
            campaign.check_programs(plan)
            log = state / (store.identifier() + ".txt")
            def record(identity):
                with store.write(db):
                    db.execute("UPDATE attempts SET verifier=? WHERE id=?", (store.encode(identity), attempt))
                    store.event(db, "chat checking", batch, spec["id"], attempt, store.encode(identity))
                results.append(dict(task=spec["id"], process=identity, log=log.name))
            code = invoke(db, None, None, "checking", spec["check"], root, os.devnull, log,
                          row["deadline"], environment(dict(threads=1, resources=[]), state),
                          locks=(guard,), threads=1, on_start=record)
            results[-1].update(exit=code, hash=digest(log.read_bytes()))
            require(code == 0 and spec["expect"] in log.read_text().splitlines(), "combined check failed " + spec["id"])
            require_clean(root, head)
        require(time.time() < row["deadline"], "campaign expired")
    except Exception as exc:
        with store.write(db):
            store.event(db, "chat check failed", batch, current["task"], attempt,
                        store.encode(dict(error=str(exc), results=results)))
            db.execute("UPDATE batches SET failures=failures+1 WHERE id=?", (batch,))
            db.execute("UPDATE attempts SET status='working' WHERE id=?", (attempt,))
        raise
    ticket = store.identifier() if more else None
    with store.write(db):
        db.execute("UPDATE attempts SET status='verified',receipt=? WHERE id=?",
                   (store.encode(dict(head=head, checks=results)), attempt))
        db.execute("UPDATE tasks SET status='verified' WHERE batch=? AND attempt=?", (batch, attempt))
        db.execute("UPDATE chat_rounds SET result=? WHERE attempt=?", (head, attempt))
        db.execute("UPDATE batches SET status=?,failures=0 WHERE id=?", ("running" if more else "review", batch))
        store.event(db, "writer released", batch, current["task"], attempt, head)
        if more:
            queue(db, batch, next_pos, plan["tasks"][next_pos]["id"], head, ticket)
    return dict(head=head, checks=results, ticket=ticket, next=plan["tasks"][next_pos]["id"] if more else None)


def act(db, root, state, a, guard):
    if a.action == "start":
        return start(db, root, json.loads(a.plan.read_text()))
    row, plan = store.get_batch(db, a.batch)
    require(plan.get("kind") == "chat" and row["status"] in ("ready", "running"), "no active chat campaign")
    require(time.time() < row["deadline"] and row["failures"] < plan["no_progress"], "campaign limit reached")
    current = db.execute("SELECT * FROM chat_rounds WHERE batch=? ORDER BY position DESC LIMIT 1",
                         (a.batch,)).fetchone()
    if a.action == "take":
        return take(db, root, a.batch, plan, current, a.ticket, a.coordinator)
    require(current["attempt"] == a.attempt and current["coordinator"] == a.coordinator, "stale coordinator")
    if a.action == "finish":
        return finish(db, root, state, row, plan, current, guard)
    return review(db, root, state, a, current)


def parser(cmd):
    actions = cmd.add_parser("chat", help="bounded coordinator handoffs").add_subparsers(dest="action", required=True)
    actions.add_parser("start").add_argument("plan", type=Path)
    for action in ("status", "take", "send", "attach", "report", "finish"):
        q = actions.add_parser(action)
        q.add_argument("batch")
        if action == "status":
            continue
        q.add_argument("coordinator")
        q.add_argument("ticket" if action == "take" else "attempt")
        if action in ("send", "attach", "report"):
            q.add_argument("unit")
        if action in ("attach", "report"):
            q.add_argument("job")
            q.add_argument("client")
