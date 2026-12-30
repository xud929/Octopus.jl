"""Private, single-host SQLite queue. Transport data never supplies commands."""
import fcntl
import json
import os
import re
import sqlite3
import stat
import subprocess
import time
import urllib.request
import uuid
from contextlib import closing, contextmanager
from pathlib import Path

from catalog import digest, git, require
import checks
import routes

SCHEMA = """
CREATE TABLE project(root TEXT NOT NULL, host TEXT NOT NULL);
CREATE TABLE inbox(
    id TEXT PRIMARY KEY, source TEXT UNIQUE NOT NULL, title TEXT NOT NULL,
    completion TEXT NOT NULL, digest TEXT NOT NULL, received REAL NOT NULL, stale INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE batches(
    id TEXT PRIMARY KEY, plan TEXT NOT NULL, digest TEXT NOT NULL, created REAL NOT NULL,
    deadline REAL NOT NULL, status TEXT NOT NULL, failures INTEGER NOT NULL DEFAULT 0,
    candidate TEXT, publication TEXT, gate TEXT, final TEXT
);
CREATE UNIQUE INDEX one_batch ON batches((1)) WHERE status IN ('ready','running','review','staged','uncertain','assembling');
CREATE TABLE tasks(
    batch TEXT NOT NULL REFERENCES batches, id TEXT NOT NULL REFERENCES inbox,
    status TEXT NOT NULL, attempt TEXT, due REAL NOT NULL DEFAULT 0, reason TEXT,
    PRIMARY KEY(batch,id)
);
CREATE TABLE attempts(
    id TEXT PRIMARY KEY, batch TEXT NOT NULL, task TEXT NOT NULL, born REAL NOT NULL,
    status TEXT NOT NULL, owner TEXT, heartbeat REAL, receipt TEXT, session TEXT UNIQUE, worker TEXT, verifier TEXT,
    FOREIGN KEY(batch,task) REFERENCES tasks(batch,id)
);
CREATE UNIQUE INDEX one_attempt ON attempts((1)) WHERE status IN ('starting','working','checking');
CREATE TABLE events(
    seq INTEGER PRIMARY KEY, stamp REAL NOT NULL, batch TEXT, task TEXT, attempt TEXT,
    event TEXT NOT NULL, detail TEXT NOT NULL
);
PRAGMA user_version=1;
"""


def encode(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False, allow_nan=False)


def identifier():
    return uuid.uuid4().hex


def line(value, limit=1000):
    require(isinstance(value, str) and value.strip() and len(value) <= limit
            and value.isprintable(), "expected nonempty single-line text")
    return value.strip()


def private(path, create=False):
    path = Path(path).absolute()
    require(path.resolve() == path, "state paths cannot contain symlinks or ..")
    filesystem = subprocess.check_output(["stat", "-f", "-c", "%T", path if path.exists() else path.parent],
                                         text=True).strip()
    require(filesystem in {"ext2/ext3", "xfs", "btrfs", "zfs", "overlayfs", "tmpfs"},
            "choose a known local filesystem outside the checkout")
    if create:
        path.mkdir(mode=0o700, exist_ok=True)
    info = path.stat()
    require(stat.S_ISDIR(info.st_mode) and info.st_uid == os.getuid() and info.st_mode & 0o077 == 0,
            "state directory must be private and owned by this user")
    return path


@contextmanager
def lock(name):
    """Cooperative machine-wide locks across separate DBs and processes."""
    directory = private(Path("/var/tmp") / f"octopus-locks-{os.getuid()}", True)
    with (directory / digest(name)).open("a") as f:
        try:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as exc:
            raise BlockingIOError(f"busy: {name}") from exc
        yield f.fileno()


@contextmanager
def database(state, init=None):
    if init is not None:
        root = Path(init).resolve(strict=True)
        require(Path(git("rev-parse", "--show-toplevel", root=root)).resolve() == root,
                "checkout root required")
        require(not Path(state).resolve().is_relative_to(root), "keep campaign state outside checkout")
    directory = private(state, init is not None)
    file = directory / "campaign.sqlite"
    if init is not None:
        require(not any(directory.iterdir()), "initialization needs an empty directory")
        file.touch(mode=0o600, exist_ok=False)
    require(file.is_file() and not file.is_symlink(), "initialize a local state directory first")
    with closing(sqlite3.connect(file.as_uri() + "?mode=rw", uri=True, isolation_level=None,
                                 timeout=20)) as db:
        db.row_factory = sqlite3.Row
        db.execute("PRAGMA foreign_keys=ON")
        db.execute("PRAGMA synchronous=FULL")
        if init is not None:
            db.executescript(SCHEMA)
            db.execute("INSERT INTO project VALUES(?,?)", (str(root), os.uname().nodename))
        require(db.execute("PRAGMA user_version").fetchone()[0] == 1, "unknown campaign schema")
        project = db.execute("SELECT * FROM project").fetchone()
        require(project and project["host"] == os.uname().nodename, "wrong coordinator host")
        yield db, Path(project["root"])


@contextmanager
def write(db):
    db.execute("BEGIN IMMEDIATE")
    try:
        yield
        db.commit()
    except BaseException:
        db.rollback()
        raise


def event(db, verb, batch=None, task=None, attempt=None, detail=""):
    db.execute("INSERT INTO events(stamp,batch,task,attempt,event,detail) VALUES(?,?,?,?,?,?)",
               (time.time(), batch, task, attempt, verb, detail))


def submit(db, source, title, completion, task_id=None):
    title, completion = line(title, 300), line(completion, 4000)
    key = digest(encode([source, title, completion]))
    with write(db):
        old = db.execute("SELECT * FROM inbox WHERE source=?", (source,)).fetchone()
        if old:
            if source.startswith("github:") and (old["digest"] != key or old["stale"]):
                # Freeze the submission that any outstanding plan has reviewed.
                busy = db.execute("""SELECT 1 FROM tasks t JOIN batches b ON t.batch=b.id
                                    WHERE t.id=? AND b.status NOT IN ('retired','stopped')""",
                                  (old["id"],)).fetchone()
                require(not busy, "issue changed after review")
                db.execute("UPDATE inbox SET title=?,completion=?,digest=?,received=?,stale=0 WHERE id=?",
                           (title, completion, key, time.time(), old["id"]))
                event(db, "revised", task=old["id"], detail=key)
                return dict(db.execute("SELECT * FROM inbox WHERE source=?", (source,)).fetchone())
            require(old["digest"] == key, "source changed, use a new submission key")
            return dict(old)
        name = task_id or "OCT-" + identifier()
        db.execute("INSERT INTO inbox(id,source,title,completion,digest,received) VALUES(?,?,?,?,?,?)",
                   (name, source, title, completion, key, time.time()))
        event(db, "submitted", task=name)
        return dict(db.execute("SELECT * FROM inbox WHERE id=?", (name,)).fetchone())


def ledger(root):
    found = {}
    for page in ("todo", "decisions", "deferred"):
        text = (root / f"docs/{page}.md").read_text()
        for key, title, state, condition in routes.ledger(text, named=True):
            require(key not in found, "duplicate ledger key " + key)
            found[key] = (page, title, state, condition)
    return found


def import_ledger(db, root):
    accepted, blocked = [], {}
    for key, (page, title, state, condition) in ledger(root).items():
        if page == "todo" and state.startswith("Open"):
            present = db.execute("SELECT * FROM inbox WHERE id=?", (key,)).fetchone()
            if present and present["source"] != "ledger:" + key:
                require((present["title"], present["completion"]) == (title, condition),
                        "published text differs from intake " + key)
                accepted.append(key)
            else:
                accepted.append(submit(db, "ledger:" + key, title, condition, key)["id"])
        else:
            blocked[key] = state
    return dict(proposed=accepted, blocked=blocked)


def issue_pages(repo):
    require(re.fullmatch(r"[\w.-]+/[\w.-]+", repo, re.ASCII) and ".." not in repo, "expected owner/repo")
    for page in range(1, 101):
        url = (f"https://api.github.com/repos/{repo}/issues?"
               f"state=all&sort=created&direction=asc&per_page=100&page={page}")
        request = urllib.request.Request(url, headers={"Accept": "application/vnd.github+json",
                                                       "User-Agent": "octopus-inbox"})
        with urllib.request.urlopen(request, timeout=20) as response:
            data = json.load(response)
        require(isinstance(data, list), "expected a GitHub issue list")
        for issue in data:
            if issue["title"].lower().startswith("[octopus-task]") or any(
                    label["name"] == "octopus-task" for label in issue["labels"]):
                yield issue
        if len(data) < 100:
            return
    raise ValueError("GitHub page limit reached, import incomplete")


def import_issues(db, repo):
    proposed, skipped = [], {}
    for issue in issue_pages(repo):
        number = issue["number"]
        if "pull_request" in issue:
            skipped[number] = "pull request"
            continue
        source = f"github:{repo.lower()}#{int(number)}"
        body = issue.get("body") or ""
        match = re.search(r"^### Completion condition\s*\n(.*?)(?=^### |\Z)", body, re.M | re.S)
        try:
            require(match and match[1].strip() not in ("", "_No response_"), "missing completion condition")
            require(issue["state"] == "open", "inactive")
            title = re.sub(r"^\[octopus-task\]\s*", "", issue["title"], flags=re.I)
            proposed.append(submit(db, source, title, " ".join(match[1].split()))["id"])
        except ValueError as exc:
            with write(db):
                db.execute("UPDATE inbox SET stale=1 WHERE source=?", (source,))
            skipped[number] = str(exc)
    return dict(proposed=proposed, skipped=skipped)


def checkout(root, head):
    require(not checks.hidden(root), "Git suppresses file checks")
    require(git("rev-parse", "HEAD", root=root) == head and
            not git("status", "--porcelain", "--untracked-files=all", root=root), "checkout changed")
    require(routes.handoff(root) == "approved", "campaign needs an approved handoff")


def get_batch(db, name):
    row = db.execute("SELECT * FROM batches WHERE id=?", (name,)).fetchone()
    require(row and row["digest"] == digest(row["plan"]), "missing or changed approved batch")
    return row, json.loads(row["plan"])


def status(db, name=None):
    info = dict(inbox=[dict(r) for r in db.execute("SELECT * FROM inbox ORDER BY received")],
                batches=[dict(r) for r in db.execute(
                    "SELECT id,status,created,deadline,failures,digest,publication FROM batches ORDER BY created")])
    if name is not None:
        batch, plan = get_batch(db, name)
        info.update(goal=plan["goal"], status=batch["status"], candidate=batch["candidate"])
        for table in ("tasks", "attempts", "events"):
            info[table] = [dict(r) for r in db.execute(f"SELECT * FROM {table} WHERE batch=? ORDER BY rowid", (name,))]
        for row in info["attempts"]:
            if row["owner"]:
                row["liveness"] = checks.liveness(json.loads(row["owner"]))
            for proc in ("worker", "verifier"):
                if row[proc]:
                    row[proc] = json.loads(row[proc])
                    row[proc + "_liveness"] = checks.liveness(row[proc])
            if row["receipt"]:
                row["receipt"] = json.loads(row["receipt"])
    return info
