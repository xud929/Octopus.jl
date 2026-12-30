"""Local, per-worktree review state. No shell command is stored or started."""
import json
import sqlite3
import subprocess
from contextlib import closing, contextmanager
from pathlib import Path

from catalog import ROOT, git, require
from checks import gate, liveness, process, require_stamp, source
from routes import handoff

QUESTIONS = {
    "miss": "What did you miss?",
    "cause": "Why did the guidance fail, or why was it hard to find?",
    "change": "What is the smallest preventive change?",
    "verify": "How will the next session verify it?",
}
DESTINATIONS = ("lesson", "guide", "check", "ledger", "decision")


def location(root=ROOT):
    path = Path(git("rev-parse", "--absolute-git-dir", root=root))
    return path / "octopus-agent"


def current(db, name=None):
    if not db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='sessions'").fetchone():
        return None
    if name is None:
        row = db.execute("SELECT data FROM sessions ORDER BY rowid DESC LIMIT 1").fetchone()
    else:
        row = db.execute("SELECT data FROM sessions WHERE name=?", (name,)).fetchone()
    return json.loads(row[0]) if row else None


def snapshot(root=ROOT, *, name=None):
    file = location(root) / "state.sqlite"
    if file.is_file():
        with closing(sqlite3.connect(file.as_uri() + "?mode=ro", uri=True)) as db:
            return current(db, name)


@contextmanager
def transaction(root):
    require(handoff(root) != "awaiting approval", "startup approval pending")
    directory = location(root)
    directory.mkdir(exist_ok=True, mode=0o700)
    with closing(sqlite3.connect(directory / "state.sqlite")) as db, db:
        db.execute("CREATE TABLE IF NOT EXISTS sessions(name TEXT UNIQUE, data TEXT NOT NULL)")
        db.execute("BEGIN IMMEDIATE")
        state = current(db) or {}
        previous = state.get("name")
        yield state
        if previous == state["name"]:
            db.execute("UPDATE sessions SET data=? WHERE name=?", (json.dumps(state), previous))
        else:
            db.execute("INSERT INTO sessions VALUES(?,?)", (state["name"], json.dumps(state)))


def begin(name, plan, root=ROOT):
    require(not plan["blocked"], "blocked work cannot begin")
    require(name.strip(), "missing session name")
    request = dict(
        tasks=[r["task"] for r in plan["routes"]], topics=list(plan["topics"]), item=plan["item"]
    )
    with transaction(root) as state:
        if state.get("name") == name:
            require(request == state["request"], "existing session has different work")
            return
        require(not state or state["review"], "previous closeout pending")
        require(
            all(liveness(c["process"]) in ("exited", "PID reused") for c in state.get("checks", [])),
            "previous checks running or uncertain",
        )
        state.clear()
        state.update(
            name=name, start=git("rev-parse", "HEAD", root=root), request=request, review=None, checks=[]
        )


def observe(pid, receipt, root=ROOT):
    identity = process(pid)
    with transaction(root) as state:
        require(state and not state["review"], "no open session")
        file = str(receipt.resolve().relative_to(root.resolve())) if receipt else None
        require(
            not file or not file.startswith("local/"), "keep gate receipts outside the private workspace"
        )
        check = dict(process=identity, receipt=file)
        for old in state["checks"]:
            if old == check:
                return
            require(
                old["process"] != identity and (not file or old["receipt"] != file),
                "conflicting process or receipt",
            )
        if receipt and receipt.exists():
            require_stamp(receipt.read_text(), identity)
        state["checks"].append(check)


def status(root=ROOT):
    state = snapshot(root)
    result = dict(
        handoff=handoff(root),
        revision=git("rev-parse", "HEAD", root=root),
        dirty=bool(git("status", "--porcelain", root=root)),
        source=source(root),
        session=None,
        pending=False,
    )
    if state:
        result.update(
            session=state["name"],
            start=state["start"],
            pending=not state["review"],
            request=state["request"],
            checks=state["checks"],
        )
        result["head_changed"] = result["revision"] != state["start"]
        for c in result["checks"]:
            c["liveness"] = liveness(c["process"])
            c["gate"] = "unverified"
            if c["receipt"] and c["liveness"] in ("exited", "PID reused"):
                try:
                    c["gate"] = gate(root / c["receipt"], root, identity=c["process"])
                except (ValueError, OSError, subprocess.CalledProcessError) as e:
                    c["gate"] = "unverified: " + type(e).__name__
    return result


def review(answers, name, root=ROOT):
    require(
        isinstance(answers, dict) and all(isinstance(v, str) and v.strip() for v in answers.values()),
        "each answer must be nonempty text",
    )
    if "no_change" in answers:
        require(set(answers) == {"no_change"}, "supply a no-change reason or a complete review")
    else:
        require(
            set(answers) == set(QUESTIONS) | {"route", "target"} and answers["route"] in DESTINATIONS,
            "answer every review question and give the route and target",
        )
    with transaction(root) as state:
        require(state and state["name"] == name, "no matching session")
        require(state["review"] in (None, answers), "different review already recorded")
        state["review"] = answers
    return dict(
        session=name,
        review="complete",
        outcome="no change" if "no_change" in answers else "proposed",
        route=answers.get("route"),
        accepted=False,
    )


def interactive():
    reason = input("If no change is warranted, give the reason. Otherwise press Enter. ").strip()
    if reason:
        return {"no_change": reason}
    answers = {key: input(q + " ") for key, q in QUESTIONS.items()}
    answers["route"] = input("Route (" + ", ".join(DESTINATIONS) + ") ")
    answers["target"] = input("Existing ID, file, check or decision to update? ")
    return answers
