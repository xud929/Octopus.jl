"""Build a reviewable change. Only explicit attended staging touches the checkout."""
import json
import re
import time
from pathlib import Path
from tempfile import TemporaryDirectory

from catalog import digest, git, require
import campaign_store as store
import checks
import routes
from campaign import submission
from campaign_run import apply, checked_runs, clone, tree


def quoted(s):
    """Show submitted prose as literal Markdown, including Markdown syntax."""
    ticks = "`" * (1 + max(map(len, re.findall(r"`+", s)), default=0))
    return f"{ticks} {s} {ticks}"


def candidate(db, state, batch, plan, root, records):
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
            if task["source"].startswith("ledger:"):
                matches = [line for line in rows if line.startswith("| " + task["title"] + " |")]
                require(len(matches) == 1, "ledger item moved")
                line = matches[0]
                require(line.rstrip().split(" | ")[2] == task["completion"], "completion changed")
                remove.add(line)
                archive.append(line.rstrip().replace(" | Open | ", " | Closed | ", 1))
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
        git("add", "docs/todo.md", "docs/README.md", str(report.relative_to(work)), root=work)
        git("diff", "--cached", "--check", root=work)
        return tree(work), git("diff", "--cached", "--binary", root=work, binary=True)


def publish(db, root, state, args):
    name = args.batch
    batch, plan = store.get_batch(db, name)
    require(batch["status"] in ("review", "staged", "published"), "batch has no verified candidate")
    records = checked_runs(db, state, batch, plan)
    require(len(records) == len(plan["tasks"]), "incomplete batch")
    op = args.operation
    if op == "confirm":
        require(batch["status"] in ("staged", "published"), "candidate was never staged")
        require(args.commit == git("rev-parse", "HEAD", root=root)
                and git("rev-parse", "HEAD^{tree}", root=root) == batch["candidate"]
                and git("rev-parse", "HEAD^", root=root) == plan["head"], "wrong delivery commit")
        gate = checks.gate(args.receipt, root=root, gpu="gpu" in plan["resources"])
        require(gate["tree"] == batch["candidate"], "wrong gate tree")
        with store.write(db):
            if not batch["publication"]:
                db.execute("UPDATE batches SET status='published',publication=? WHERE id=?", (args.commit, name))
                db.execute("UPDATE tasks SET status='published' WHERE batch=?", (name,))
                store.event(db, "published", name, detail=store.encode(dict(commit=args.commit, gate=gate)))
            require(batch["publication"] in (None, args.commit), "conflicting publication")
        return dict(batch=name, published=args.commit, gate=gate)
    require(batch["status"] == "review", "already staged or published")
    if op == "stage":
        require(batch["candidate"] and args.tree == batch["candidate"], "review the exported tree first")
        # Reconcile a crash between git apply and the state transaction.
        if (git("rev-parse", "HEAD", root=root) == plan["head"] and
                tree(root) == args.tree and routes.handoff(root) == "approved"):
            return staged(db, name, args.tree)
    store.checkout(root, plan["head"])
    target, patch = candidate(db, state, batch, plan, root, records)
    file = state / (name + ".patch")
    if op == "export":
        file.write_bytes(patch)
        with store.write(db):
            db.execute("UPDATE batches SET candidate=? WHERE id=?", (target, name))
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
