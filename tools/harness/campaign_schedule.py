"""Optional constraints on successors of an approved chat plan. No client calls."""
import json
import time

import campaign
import campaign_store as store
from catalog import digest, require


def freeze(db, row, plan, current, policy):
    """Narrow the previously approved pool once, before the first transfer."""
    require(current["position"] == 0 and current["attempt"] and not row["failures"],
            "schedule must precede the first transfer")
    require(isinstance(policy, dict) and set(policy) == {"sessions", "reserve", "tasks"},
            "expected sessions, reserve and tasks")
    tasks = policy["tasks"]
    expected = {t["id"] for t in plan["tasks"][1:]}
    require(isinstance(tasks, dict) and set(tasks) == expected, "expected approved successors only")
    campaign.number(policy["reserve"], 1, plan["seconds"] - 1)
    campaign.number(policy["sessions"], 1, min(8, len(plan["tasks"])))
    for spec in tasks.values():
        require(isinstance(spec, dict) and set(spec) == {"seconds", "priority", "needs"},
                "expected seconds, priority and needs")
        campaign.number(spec["priority"], 0, 100)
        campaign.number(spec["seconds"], 1, plan["seconds"])
        campaign.strings(spec["needs"])
    campaign.dependencies([dict(id=k, needs=t["needs"]) for k, t in tasks.items()]
                          + [dict(id=current["task"], needs=[])])
    data = store.encode(dict(plan=row["digest"], batch=row["id"], policy=policy))
    with store.write(db):
        require(load(db, row) is None, "schedule already frozen")
        attempt = db.execute("SELECT status FROM attempts WHERE id=?", (current["attempt"],)).fetchone()
        require(attempt["status"] == "working", "check already claimed")
        require(time.time() < row["deadline"] - policy["reserve"], "insufficient time before reserve")
        store.event(db, "schedule frozen", row["id"], current["task"], current["attempt"],
                    store.encode(dict(data=data, digest=digest(data))))
    return dict(schedule=digest(data))


def load(db, row):
    logs = db.execute("SELECT detail FROM events WHERE batch=? AND event='schedule frozen'",
                      (row["id"],)).fetchall()
    if not logs:
        return None
    require(len(logs) == 1, "conflicting schedules")
    record = json.loads(logs[0]["detail"])
    data = json.loads(record["data"])
    require(digest(record["data"]) == record["digest"] and data["plan"] == row["digest"]
            and data["batch"] == row["id"], "changed schedule")
    held = db.execute("SELECT id,reason FROM tasks WHERE batch=? AND status='deferred'", (row["id"],))
    return dict(**data["policy"], digest=record["digest"], deferred=dict(held))


def defer(db, current, policy, key, reason):
    """Keep an untouched task open in Git and its dependants ineligible."""
    reason = store.line(reason)
    require(policy and key in policy["tasks"], "expected an untouched successor")
    with store.write(db):
        batch, attempt = current["batch"], current["attempt"]
        active = db.execute("SELECT status FROM attempts WHERE id=?", (attempt,)).fetchone()
        require(active["status"] == "working", "check already claimed")
        cur = db.execute("""UPDATE tasks SET status='deferred',reason=?
            WHERE batch=? AND id=? AND status='ready' AND attempt IS NULL""", (reason, batch, key))
        require(cur.rowcount == 1, "expected an untouched successor")
        store.event(db, "deferred", batch, key, attempt, reason)
    return dict(deferred=key, reason=reason)


def choose(tasks, done, available, slots, deferred=None):
    """Price only untouched work. Resolve ties independently of input order."""
    ready, excluded = [], {}
    for key, spec in tasks.items():
        if key in done:
            continue
        if deferred and key in deferred:
            excluded[key] = deferred[key]
        elif slots <= 0:
            excluded[key] = "session limit"
        elif not set(spec["needs"]) <= done:
            excluded[key] = "dependency"
        elif spec["seconds"] > available:
            excluded[key] = "time reserve"
        else:
            ready.append((-spec["priority"], key))
    ordered = [key for _, key in sorted(ready)]
    return dict(next=ordered[0] if ordered else None, ready=ordered, excluded=excluded)


def forecast(row, plan, policy, count):
    tasks = plan["tasks"]
    if policy is None:
        return dict(next=tasks[count]["id"] if count < len(tasks) else None)
    done = {t["id"] for t in tasks[:count]}
    return choose(policy["tasks"], done, row["deadline"] - policy["reserve"] - time.time(),
                  policy["sessions"] - count, policy["deferred"])


def sequence(db, row, plan, policy):
    """Never infer the order of the evidence from priority or current time."""
    rounds = db.execute("SELECT * FROM chat_rounds WHERE batch=? ORDER BY position", (row["id"],)).fetchall()
    tasks = plan["tasks"]
    require(0 < len(rounds) <= len(tasks) and rounds[0]["base"] == plan["head"], "invalid chat history")
    by_id = {t["id"]: t for t in tasks}
    order = []
    for i, r in enumerate(rounds):
        require(i == r["position"] and r["task"] in by_id and
                (i == 0 or r["base"] == rounds[i - 1]["result"]), "invalid chat history")
        if not i or not policy:
            require(r["task"] == tasks[i]["id"], "wrong round")
        else:
            require(i < policy["sessions"] and set(policy["tasks"][r["task"]]["needs"]) <= set(order),
                    "wrong round or dependency")
        order.append(r["task"])
    return dict(plan, tasks=[by_id[key] for key in order] + [t for t in tasks if t["id"] not in order])


def reservation(db, current):
    rows = db.execute("SELECT detail FROM events WHERE batch=? AND task=? AND event='launch reserved'",
                      (current["batch"], current["task"])).fetchall()
    require(len(rows) <= 1, "conflicting launch records")
    return rows[0]["detail"] if rows else None


def admission(row, policy, current, now):
    require(now + policy["tasks"][current["task"]]["seconds"] <= row["deadline"] - policy["reserve"],
            "insufficient time before reserve")


def launch(db, row, current, policy, coordinator):
    """Record intent before contacting the provider. Losing the response never frees it."""
    require(policy and current["position"], "expected a scheduled successor")
    with store.write(db):
        require(not reservation(db, current), "launch already reserved")
        require(not db.execute("SELECT 1 FROM chat_rounds WHERE coordinator=?", (coordinator,)).fetchone()
                and not db.execute("SELECT 1 FROM chat_jobs WHERE client=?", (coordinator,)).fetchone(),
                "identity already used")
        admission(row, policy, current, time.time())
        store.event(db, "launch reserved", row["id"], current["task"], detail=coordinator)
    return dict(batch=row["id"], task=current["task"], coordinator=coordinator,
                base=current["base"], session=current["position"] + 1)
