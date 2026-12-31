"""Build a reviewable change. Only explicit attended staging touches the checkout."""
from contextlib import ExitStack
import json
import os
import posixpath
import re
import time
from pathlib import Path
from tempfile import TemporaryDirectory

from catalog import digest, git, require
import campaign_store as store
import checks
import routes
from campaign import check_programs, submission, resources
from campaign_run import apply, checked_runs, clone, tree, invoke, environment


def quoted(s):
    """Show submitted prose as literal Markdown, including Markdown syntax."""
    ticks = "`" * (1 + max(map(len, re.findall(r"`+", s)), default=0))
    return f"{ticks} {s} {ticks}"


def admit(db, root, state, key, fingerprint, head):
    """An explicit operator action, separate from queue intake and execution."""
    store.checkout(root, head)
    item = submission(db, {"id": key, "digest": fingerprint})
    require(not item["stale"] and not item["source"].startswith("ledger:"), "not a current proposal")
    require(not db.execute("SELECT 1 FROM batches WHERE status NOT IN ('retired','published','stopped')").fetchone(),
            "a batch owns the checkout")
    require(not db.execute("SELECT 1 FROM tasks WHERE id=? AND status='published'", (key,)).fetchone(),
            "already published")
    ledger = store.ledger(root)
    require(key not in ledger and all(r[1] != item["title"] for r in ledger.values()), "already in ledger")
    title, completion = item["title"], item["completion"]
    require(not any(c in title + completion for c in "|<>[]") and not title.startswith(("item", "---")),
            "review and resubmit plain ledger text without markup")
    source = item["source"]
    if source.startswith("github:"):
        repo, number = source[7:].rsplit("#", 1)
        source = f"[Issue {number}](https://github.com/{repo}/issues/{number})"
    else:
        source = "Reviewed proposal"
    with TemporaryDirectory(dir=state) as tmp:
        work = Path(tmp) / "review"
        clone(root, head, work)
        todo = work / "docs/todo.md"
        require(todo.resolve() == todo, "redirected ledger")
        lines = todo.read_text().splitlines(keepends=True)
        last = max(i for i, s in enumerate(lines) if s.startswith("| "))
        lines.insert(last + 1, f"| {title} | Open | {completion} | {source} <!-- task: {key} --> |\n")
        routes.check_keys("".join(lines))
        todo.write_text("".join(lines))
        require(store.ledger(work)[key][3] == completion, "ledger shape changed")
        file = Path(tmp) / "open.patch"
        file.write_bytes(git("diff", "--binary", "--", "docs/todo.md", root=work, binary=True))
        store.checkout(root, head)
        with store.write(db):
            require(not submission(db, {"id": key, "digest": fingerprint})["stale"], "stale source")
            apply(root, file)
            store.event(db, "admitted", task=key, detail=head)
    return dict(staged=key, next="review the ledger diff and follow the project gate and commit rules")


def archive_row(line):
    fields = line.rstrip()[2:-2].split(" | ")
    require(len(fields) == 4 and fields[1].startswith("Open"), "expected an open task")
    fields[1] = "Closed"

    def move(m):
        dest = m[1]
        if dest.startswith(("/", "#")) or ":" in dest:
            return dest
        return posixpath.relpath(dest, "history")

    return "| " + " | ".join(re.sub(r"(?<=\]\()([^)]*)", move, f) for f in fields) + " |"


def recheck(db, work, state, batch, plan, guard, target):
    """Validate each condition again with all later files and ledger changes present."""
    name = batch["id"]
    check_programs(plan)
    final = {}
    with store.write(db):
        db.execute("UPDATE batches SET status='assembling' WHERE id=?", (name,))
    for t in plan["tasks"]:
        key = t["id"]
        log = state / (name + "-" + key + ".txt")
        with ExitStack() as stack:
            fds = resources(stack, t)
            if guard is not None:
                fds.append(guard)
            deadline = min(batch["deadline"], time.time() + t["timeout"])
            def record(identity):
                with store.write(db):
                    store.event(db, "rechecking", name, key, detail=store.encode(identity))
                final[key] = dict(process=identity, tree=target)
            code = invoke(db, None, None, "checking", t["check"], work, os.devnull, log, deadline,
                          environment(t, state / name), locks=fds, threads=t["threads"], on_start=record)
            require(code == 0 and time.time() <= deadline and t["expect"] in log.read_text().splitlines()
                    and tree(work) == target and git("rev-parse", "HEAD", root=work) == plan["head"],
                    "assembled candidate failed " + key)
            final[key].update(digest=digest(log.read_bytes()), exit=code)
    return final


def validate_final(state, batch, plan):
    require(batch["final"] and batch["candidate"], "assemble and verify the complete batch first")
    final = json.loads(batch["final"])
    for spec in plan["tasks"]:
        key = spec["id"]
        log = state / (batch["id"] + "-" + key + ".txt")
        require(final[key]["tree"] == batch["candidate"] and final[key]["exit"] == 0
                and digest(log.read_bytes()) == final[key]["digest"]
                and spec["expect"] in log.read_text().splitlines(), "assembled evidence changed")


def outgoing_status(plan):
    return "awaiting approval" if plan.get("close_handoff") else "approved"


def candidate(db, state, batch, plan, root, records, guard=None):
    """Replay verified patches in order. Never promote a mutable worker directory."""
    name = batch["id"]
    specs = {t["id"]: t for t in plan["tasks"]}
    with TemporaryDirectory(dir=state) as tmp:
        work = Path(tmp) / "review"
        clone(root, plan["head"], work)
        todo = work / "docs/todo.md"
        index = work / "docs/README.md"
        report = work / f"docs/history/campaign_{name}.md"
        require(not report.exists(), "would overwrite an existing record")
        for f in (todo, index, report):
            require(f.resolve() == f, "redirected publication path")
        published = store.ledger(work)
        text = todo.read_text()
        rows = text.splitlines(keepends=True)
        remove = set()
        sections = [f"# Campaign {name}", quoted(plan["goal"]), f"Base `{plan['head']}`.",
                    f"Approved plan digest `{batch['digest']}`."]
        archive = []
        for r in records:
            task = submission(db, specs[r["task_id"]])
            loc = state / r["attempt_id"]
            require(tree(work) == r["input_tree"], "input tree mismatch")
            apply(work, loc / "change.patch")
            require(tree(work) == r["tree"], "unverified candidate")
            sections.extend([f"## {task['id']}", quoted(task["title"]), quoted(task["completion"]),
                             quoted(r["summary"]), f"Attempt `{r['attempt_id']}`, tree `{r['tree']}`.",
                             "Required result " + quoted(r["expect"]) + ".",
                             f"Verifier exit 0, output SHA-256 `{r['hashes']['check.txt']}`.",
                             f"Patch SHA-256 `{r['hashes']['change.patch']}`."])
            if task["source"].startswith("ledger:") or task["id"] in published:
                matches = [line for line in rows if line.startswith("| " + task["title"] + " |")]
                require(len(matches) == 1, "ledger item moved")
                line = matches[0]
                require(line.rstrip().split(" | ")[2] == task["completion"], "completion changed")
                remove.add(line)
                archive.append(archive_row(line))
        if archive:
            sections.extend(["## Ledger archive", "\n".join([
                "| Item | State | Completion | Source |", "|---|---|---|---|", *archive])])
        report.parent.mkdir(exist_ok=True)
        report.write_text("\n\n".join(sections) + "\n")
        link = f"[Campaign {name}](history/{report.name})"
        body = "".join(s for s in rows if s not in remove)
        routes.check_keys(body)
        todo.write_text(body.rstrip() + f"\n\n{link} records the reviewed results.\n")
        index.write_text(index.read_text().rstrip() + f"\n\n- {link}\n")
        # Only the reviewed plan may retire its own approval. Include the
        # change in the patch, assembled checks, gate and crash reconciliation.
        if plan.get("close_handoff"):
            require(routes.handoff(work) == "approved", "expected the approved handoff")
            handoff = work / "docs/HANDOFF.md"
            updated = handoff.read_bytes().replace(b"**Status: approved", b"**Status: awaiting approval", 1)
            handoff.write_bytes(updated)
            require(routes.handoff(work) == outgoing_status(plan), "handoff did not close")
            git("add", "docs/HANDOFF.md", root=work)
        git("add", "docs/todo.md", "docs/README.md", str(report.relative_to(work)), root=work)
        git("diff", "--cached", "--check", root=work)
        target = tree(work)
        final = None
        if batch["candidate"] is None:
            final = recheck(db, work, state, batch, plan, guard, target)
        else:
            validate_final(state, batch, plan)
            require(target == batch["candidate"], "candidate no longer reproduces")
        return target, git("diff", "--cached", "--binary", root=work, binary=True), final


def gate_path(root, receipt, *, fresh=False):
    """Use the same unaliased receipt/log pair from binding through confirmation."""
    path = receipt.absolute()
    log = path.with_suffix(".log")
    require(path.is_relative_to(root / "result") and path.suffix == ".receipt"
            and path.resolve() == path and path.is_file() and path.stat().st_nlink == 1,
            "expected a regular local result receipt")
    if fresh:
        require(not log.is_symlink() and not log.exists(), "gate log already exists")
    else:
        require(not log.is_symlink() and log.is_file() and log.stat().st_nlink == 1,
                "expected a regular sibling gate log")
    return path


def finished_gate(root, batch, plan, receipt, *, failed):
    require(batch["gate"], "gate is not bound")
    binding = json.loads(batch["gate"])
    require(str(receipt.absolute()) == binding["receipt"]
            and checks.liveness(binding["identity"]) in ("exited", "PID reused"),
            "wrong receipt or gate still live or unknown")
    path = gate_path(root, receipt)
    evidence = checks.read_gate(path, root, binding["identity"], header=binding["header"],
                                base=plan["head"], failed=failed)
    require(evidence["tree"] == batch["candidate"], "wrong gate tree")
    return evidence


def current_inputs(db, plan):
    for spec in plan["tasks"]:
        require(not submission(db, spec)["stale"], "stale source, review the current issue")


def bind_gate(db, root, batch, plan, args):
    """Replace a proven failure directly, without a window for a second initial bind."""
    name = batch["id"]
    require(batch["status"] == "staged" and tree(root) == batch["candidate"], "wrong gate input")
    require(git("rev-parse", "HEAD", root=root) == plan["head"], "gate needs the approved base")
    failure = None
    if args.operation == "rebind":
        evidence = finished_gate(root, batch, plan, args.failed, failed=True)
        failure = dict(json.loads(batch["gate"]), **evidence)
    else:
        require(not batch["gate"], "gate already bound")
    path = gate_path(root, args.receipt, fresh=True)
    identity = checks.process(args.pid)
    header = path.read_text()
    checks.require_stamp(header, identity)
    require(header.endswith("\n") and not re.search(r"^\s*(?:exit\b|tree after\b|worktree\b|[a-f0-9]{64}  )",
                                                  header, re.M), "expected a fresh live receipt")
    binding = store.encode(dict(identity=identity, receipt=str(path), header=header))
    with store.write(db):
        current_inputs(db, plan)
        require(not db.execute("SELECT 1 FROM events WHERE batch=? AND event='gate bound' AND detail=?",
                               (name, str(path))).fetchone(), "previously used gate path")
        require(checks.process(args.pid) == identity, "gate process changed")
        cur = db.execute("""UPDATE batches SET gate=? WHERE id=? AND status='staged'
                         AND gate IS ? AND candidate=? AND final=?""",
                         (binding, name, batch["gate"], batch["candidate"], batch["final"]))
        require(cur.rowcount == 1, "gate binding changed")
        if failure:
            store.event(db, "gate failed", name, detail=store.encode(failure))
        store.event(db, "gate bound", name, detail=str(path))
    return dict(batch=name, pid=args.pid)


def publish(db, root, state, args, guard=None):
    name = args.batch
    batch, plan = store.get_batch(db, name)
    require(plan.get("kind") != "chat", "chat review never publishes")
    require(batch["status"] in ("review", "staged", "published"), "batch has no verified candidate")
    records = checked_runs(db, state, batch, plan)
    require(len(records) == len(plan["tasks"]), "incomplete batch")
    op = args.operation
    if op in ("bind", "rebind", "confirm"):
        validate_final(state, batch, plan)
        check_programs(plan)
    if op in ("bind", "rebind"):
        return bind_gate(db, root, batch, plan, args)
    if op == "confirm":
        require(batch["status"] in ("staged", "published"), "candidate was never staged")
        require(args.commit == git("rev-parse", "HEAD", root=root)
                and git("rev-parse", "HEAD^{tree}", root=root) == batch["candidate"]
                and git("rev-parse", "HEAD^", root=root) == plan["head"], "wrong delivery commit")
        gate = finished_gate(root, batch, plan, args.receipt, failed=False)
        require("gpu" not in plan["resources"] or gate["cuda"], "CUDA arm unverified")
        if batch["publication"]:
            previous, = db.execute("SELECT detail FROM events WHERE batch=? AND event='published'", (name,))
            require(json.loads(previous["detail"])["gate"] == gate, "published gate changed")
        with store.write(db):
            if not batch["publication"]:
                current_inputs(db, plan)
                cur = db.execute("""UPDATE batches SET status='published',publication=?
                                 WHERE id=? AND status='staged' AND gate=?""", (args.commit, name, batch["gate"]))
                require(cur.rowcount == 1, "gate binding changed")
                db.execute("UPDATE tasks SET status='published' WHERE batch=?", (name,))
                store.event(db, "published", name, detail=store.encode(dict(commit=args.commit, gate=gate)))
            require(batch["publication"] in (None, args.commit), "conflicting publication")
        return dict(batch=name, published=args.commit, gate=gate)
    require(batch["status"] == "review", "already staged or published")
    if op == "stage":
        validate_final(state, batch, plan)
        require(batch["candidate"] and args.tree == batch["candidate"], "review the exported tree first")
        # Reconcile a crash between git apply and the state transaction.
        if (git("rev-parse", "HEAD", root=root) == plan["head"] and
                tree(root) == args.tree and routes.handoff(root) == outgoing_status(plan)):
            return staged(db, name, args.tree)
    store.checkout(root, plan["head"])
    target, patch, final = candidate(db, state, batch, plan, root, records, guard)
    file = state / (name + ".patch")
    if op == "export":
        file.write_bytes(patch)
        with store.write(db):
            db.execute("UPDATE batches SET candidate=?,final=COALESCE(final,?),status='review' WHERE id=?",
                       (target, store.encode(final), name))
            store.event(db, "exported", name, detail=target)
        return dict(batch=name, tree=target, patch=str(file), status="awaiting attended staging")
    require(args.tree == target and file.read_bytes() == patch, "changed review patch")
    store.checkout(root, plan["head"])
    apply(root, file)
    require(tree(root) == target, "staged tree mismatch, review checkout")
    return staged(db, name, target)


def staged(db, batch, target):
    with store.write(db):
        db.execute("UPDATE batches SET status='staged' WHERE id=?", (batch,))
        store.event(db, "staged", batch, detail=target)
    return dict(batch=batch, staged=target, next="review, gate and commit under project rules")
