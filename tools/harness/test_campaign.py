"""Offline workflow controls. Use python3 -B tools/harness/test_campaign.py -v."""
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
import json
import os
from pathlib import Path
import runpy
import sqlite3
import subprocess
import sys
import tempfile
import time
import unittest
from types import SimpleNamespace
from unittest.mock import patch

import campaign
import campaign_publish as publication
import campaign_run as runner
import campaign_store as store
from campaign_trial import FIRST, SECOND, FIXTURE, VERIFIER, setup, task, plan
from catalog import ROOT, digest, git
from test_workflow import LOG, receipt
import checks
import routes

ADAPTER = runpy.run_path(str(ROOT / "tools/worker"))["result"]
PYTHON = sys.executable


class Protocol(unittest.TestCase):
    def test_real_adapter_entry_points(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            fake = folder / "client"
            fake.write_text("""#!/usr/bin/env python3
import json, sys
prompt = sys.stdin.read()
assert 'test-prompt' in prompt
data = json.dumps(dict(task_id='t',attempt_id='a',summary='checked',files={'result':'ok'}))
if 'exec' in sys.argv:
    assert '--ephemeral' in sys.argv and 'read-only' in sys.argv
    for row in ({'type':'thread.started','thread_id':'codex-one'}, {'type':'turn.started'},
                {'type':'item.completed','item':{'type':'agent_message','text':data}}, {'type':'turn.completed'}):
        print(json.dumps(row))
else:
    assert '-p' in sys.argv and sys.argv[sys.argv.index('--tools')+1]==''
    print(json.dumps(dict(type='result',session_id='claude-one',result=data,subtype='success',is_error=False)))
""")
            fake.chmod(0o700)
            for client in ("codex", "claude"):
                r = subprocess.run([ROOT / "tools/worker", client, "--binary", fake], check=True,
                                   cwd=folder, text=True, input='{"title":"test-prompt"}', capture_output=True)
                self.assertEqual(json.loads(r.stdout)["session"], client+"-one")
                self.assertEqual(json.loads(r.stdout)["files"], {"result": "ok"})

    def test_agent_events(self):
        message = {"type": "item.completed", "item": {"type": "agent_message", "text": "{}"}}
        start = [{"type": "thread.started", "thread_id": "A"}, {"type": "turn.started"}]
        end = [message, {"type": "turn.completed"}]
        for extra in ([{"type": "item.completed", "item": {"type": "command_execution"}}],
                      end, [{"type": "turn.failed"}], [message]):
            with self.subTest(extra=extra), self.assertRaises(ValueError):
                ADAPTER("codex", "\n".join(map(json.dumps, start + extra + end)))
        with self.assertRaises(ValueError):
            ADAPTER("claude", json.dumps(dict(type="result", subtype="success", is_error=True)))

    def test_trial_checks_survive_optimization(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp)
            (p / "exits.txt").write_text("corrector count=259\naperture count=636")
            for name in ("coordinates.json", "loss.json"):
                (p / name).write_text("{}")
            r = subprocess.run([PYTHON, "-O", "-c", VERIFIER, "coordinates.json"],
                               cwd=p, capture_output=True, text=True)
            self.assertNotEqual(r.returncode, 0)


class CampaignFixture(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)
        self.root = setup(self.folder)
        self.state = self.folder / "local"
        manager = store.database(self.state, self.root)
        self.db, _ = manager.__enter__()
        self.addCleanup(manager.__exit__, None, None, None)
        self.index = store.import_ledger(self.db, self.root)
        self.rows = {r["id"]: r for r in store.status(self.db)["inbox"]}
        self.first = task(self.rows[FIRST], check=[PYTHON, "-c", "print('pass')"], expect="pass")
        self.second = task(self.rows[SECOND], check=[PYTHON, "-c", "print('pass')"], expect="pass")
        self.worker = [PYTHON, str(self.folder / "fixture.py")]

    def approve(self, *specs, **kw):
        p = plan(self.root, self.worker, list(specs) or [self.first])
        self.plan = {**p, **kw}
        self.batch = campaign.approve(self.db, self.root, self.plan)["batch"]
        return self.batch

    def run_batch(self):
        return campaign.supervise(self.db, self.root, self.state, self.batch, False)["status"]

    def info(self):
        return store.status(self.db, self.batch)

    def publish(self, op="export", **args):
        request = SimpleNamespace(operation=op, batch=self.batch, **args)
        return publication.publish(self.db, self.root, self.state, request)


class Recovery(CampaignFixture):
    """Use live parent identities and disposable Git candidates. Gate output is synthetic."""

    def stage(self):
        self.approve()
        self.assertEqual(self.run_batch(), "review")
        self.target = self.publish()["tree"]
        self.publish("stage", tree=self.target)
        self.out = self.root / "result"
        self.out.mkdir()

    @contextmanager
    def parent(self, name, status=0):
        file = self.out / (name + ".receipt")
        with subprocess.Popen([PYTHON, "-B", "-c", f"input(); exit({status})"], stdin=subprocess.PIPE) as child:
            try:
                file.write_text("process " + json.dumps(checks.process(child.pid)) + "\n")
                yield dict(receipt=file, pid=child.pid)
            finally:
                child.communicate(b"done\n")
        self.assertEqual(child.returncode, status)

    def complete(self, file, status=0, log=None):
        if log is None:
            log = LOG if not status else LOG.replace("sample.jl ok", "sample.jl failed").replace(
                "2 0 0 7 0 0 1", "1 0 1 6 1 0 1").split("Parallel gate:")[0] + (
                    "ERROR: Package Octopus errored during testing\n")
        if not file.with_suffix(".log").exists():
            file.with_suffix(".log").write_text(log)
        with file.open("a") as stream:
            stream.write(f"full lane, four threads, parallel=1\ntree {self.target}\nexit {status}\n"
                         f"{digest(log)}  {file.stem}.log\ntree after {self.target}\nworktree equals index\n")

    def bound(self, status=1):
        self.stage()
        with self.parent("first", status) as args:
            self.publish("bind", **args)
        file = args["receipt"]
        self.complete(file, status)
        return file

    def commit(self):
        git("commit", "-q", "-F", str(self.folder / "message"), root=self.root)
        return git("rev-parse", "HEAD", root=self.root)

    def test_retry_publication(self):
        old = self.bound()
        prior = [old, old.with_suffix(".log")]
        contents = [file.read_bytes() for file in prior]
        with self.parent("retry") as fresh:
            with self.assertRaisesRegex(ValueError, "already bound"):
                self.publish("bind", **fresh)
            self.publish("rebind", failed=old, **fresh)
        self.complete(fresh["receipt"])
        self.assertEqual(publication.tree(self.root), self.target)
        head = self.commit()
        with self.assertRaises(ValueError):
            self.publish("confirm", receipt=old, commit=head)
        for _ in range(2):
            self.assertEqual(self.publish("confirm", receipt=fresh["receipt"], commit=head)["published"], head)
        with self.parent("late") as late, self.assertRaises(ValueError):
            self.publish("rebind", failed=fresh["receipt"], **late)
        info = self.info()
        self.assertEqual(len(info["attempts"]), 1)
        events = info["events"]
        self.assertEqual(sum(e["event"] == "published" for e in events), 1)
        self.assertEqual(sum(e["event"] == "gate bound" for e in events), 2)
        failure, = [json.loads(e["detail"]) for e in events if e["event"] == "gate failed"]
        self.assertEqual((failure["receipt"], failure["exit"]), (str(old), 1))
        self.assertEqual([failure["receipt_sha256"], failure["log_sha256"]], list(map(digest, contents)))
        self.assertEqual([file.read_bytes() for file in prior], contents)

    def test_live_uncertain_interrupted(self):
        self.stage()
        with self.parent("first", 1) as active:
            self.publish("bind", **active)
            old = active["receipt"]
            self.complete(old, 1)
            with self.parent("live") as live, self.assertRaisesRegex(ValueError, "live"):
                self.publish("rebind", failed=old, **live)
        with self.parent("retry") as fresh:
            with patch("checks.liveness", return_value="unknown"), self.assertRaisesRegex(ValueError, "unknown"):
                self.publish("rebind", failed=old, **fresh)
            original = self.info()["events"]
            with patch("campaign_store.event", side_effect=InterruptedError), self.assertRaises(InterruptedError):
                self.publish("rebind", failed=old, **fresh)
            self.assertEqual(self.info()["events"], original)
            self.publish("rebind", failed=old, **fresh)

    def test_success_is_final(self):
        old = self.bound(status=0)
        with self.parent("retry") as fresh, self.assertRaisesRegex(ValueError, "exit"):
            self.publish("rebind", failed=old, **fresh)
        self.assertEqual(self.publish("confirm", receipt=old, commit=self.commit())["gate"]["units"], 2)

    def test_failed_proof(self):
        old = self.bound()
        log = old.with_suffix(".log")
        text, output = old.read_text(), log.read_text()
        previous = self.info()["events"]
        with self.parent("retry") as fresh:
            for invalid in (text.replace("tree ", "head " + "0"*40 + "\ntree ", 1),
                            text.split("exit")[0], text.replace("exit 1", "exit 0\nexit 1"),
                            text.replace("exit 1", "exit -1"), text.replace("exit 1", "exit 999"),
                            text.replace("exit 1", "exit 1\n" + text.splitlines()[0]),
                            text.replace('"pid":', '"pid":-1,"pid":'),
                            text.replace(self.target, git("rev-parse", "HEAD^{tree}", root=self.root)),
                            text.replace(digest(output), "0"*64), text.replace("first.log", "wrong.log"),
                            text.replace("parallel=1", "parallel=2"), text.replace("equals", "differs from")):
                old.write_text(invalid)
                with self.subTest(receipt=invalid), self.assertRaises(ValueError):
                    self.publish("rebind", failed=old, **fresh)
                self.assertEqual(self.info()["events"], previous)
            for invalid in (LOG, output.split("ERROR:")[0], output + "Testing Octopus tests passed\n",
                            output + "ERROR: Package Octopus errored during testing\n",
                            output.replace("workers, at most 1", "workers, at most 2")):
                old.write_text(text.replace(digest(output), digest(invalid)))
                log.write_text(invalid)
                with self.subTest(log=invalid), self.assertRaises(ValueError):
                    self.publish("rebind", failed=old, **fresh)
                self.assertEqual(self.info()["events"], previous)
            old.write_text(text)
            log.write_text(output)
            with self.assertRaisesRegex(ValueError, "wrong receipt"):
                self.publish("rebind", failed=fresh["receipt"], **fresh)
            with self.assertRaisesRegex(ValueError, "already exists"):
                self.publish("rebind", failed=old, receipt=old, pid=fresh["pid"])
            self.assertEqual(self.info()["events"], previous)
            self.publish("rebind", failed=old, **fresh)

    def test_stale_candidate(self):
        old = self.bound()
        original = self.info()["events"]
        with self.parent("gone") as gone:
            pass
        with self.assertRaises((OSError, ValueError)):
            self.publish("rebind", failed=old, **gone)
        with self.parent("retry") as fresh:
            args = dict(failed=old, **fresh)
            new = fresh["receipt"]
            good = new.read_text()
            new.write_text(old.read_text().splitlines()[0] + "\n")
            with self.assertRaisesRegex(ValueError, "unrelated"):
                self.publish("rebind", **args)
            new.write_text(good)
            new.with_suffix(".log").symlink_to(self.out / "missing")
            with self.assertRaisesRegex(ValueError, "already exists"):
                self.publish("rebind", **args)
            new.with_suffix(".log").unlink()
            attempt, = self.info()["attempts"]
            for path in [self.state / f"{self.batch}-{FIRST}.txt", self.state / attempt["id"] / "check.txt",
                         self.root / "loss.json"]:
                data = path.read_bytes()
                path.write_bytes(data + b"changed\n")
                with self.subTest(path=path), self.assertRaises(ValueError):
                    self.publish("rebind", **args)
                path.write_bytes(data)
            git("commit", "--allow-empty", "-q", "-F", str(self.folder / "message"), root=self.root)
            with self.assertRaisesRegex(ValueError, "base"):
                self.publish("rebind", **args)
            self.assertEqual(self.info()["events"], original)

    def test_competing_replacements(self):
        old = self.bound()
        with self.parent("left") as left, self.parent("right") as right:
            def replace(fresh):
                return subprocess.run([ROOT / "tools/agent", "campaign", "--state", self.state,
                                       "rebind", self.batch, "--failed", old, "--pid", str(fresh["pid"]),
                                       "--receipt", fresh["receipt"]], capture_output=True, text=True)
            with ThreadPoolExecutor(2) as pool:
                results = list(pool.map(replace, [left, right]))
            self.assertEqual(sorted(r.returncode for r in results), [0, 1], results)
            winner = next(json.loads(r.stdout)["pid"] for r in results if r.returncode == 0)
            chosen, other = (left, right) if left["pid"] == winner else (right, left)
            self.assertIn("wrong receipt", replace(other).stderr)
        self.complete(chosen["receipt"])
        self.assertEqual(self.publish("confirm", receipt=chosen["receipt"], commit=self.commit())["gate"]["units"], 2)
        self.assertEqual(sum(e["event"] == "gate failed" for e in self.info()["events"]), 1)

    def test_receipt_alias(self):
        self.stage()
        with self.parent("first") as args:
            alias = self.out / "old.receipt"
            alias.symlink_to(args["receipt"])
            alias.with_suffix(".log").write_text(LOG)
            self.publish("bind", **args)
        self.complete(alias)
        head = self.commit()
        self.assertFalse(args["receipt"].with_suffix(".log").exists())
        with self.assertRaises(ValueError):
            self.publish("confirm", receipt=alias, commit=head)
        self.assertEqual(self.info()["status"], "staged")

    def test_process_stamp(self):
        self.stage()
        with self.parent("first") as args:
            file = args["receipt"]
            stamp = file.read_text()
            for bad in [stamp.replace('"pid":', '"pid":-1,"pid":'),
                        stamp.replace(f'"pid": {args["pid"]}', f'"pid": {args["pid"]}.0')]:
                file.write_text(bad)
                with self.subTest(stamp=bad), self.assertRaises(ValueError):
                    self.publish("bind", **args)

    def test_changed_program(self):
        self.stage()
        with self.parent("first") as args:
            (self.folder / "fixture.py").write_text(FIXTURE + "# edited\n")
            with self.assertRaisesRegex(ValueError, "executable"):
                self.publish("bind", **args)

    def test_changed_source(self):
        self.stage()
        with self.parent("first") as args:
            self.db.execute("UPDATE inbox SET stale=1 WHERE id=?", (FIRST,))
            with self.assertRaisesRegex(ValueError, "stale"):
                self.publish("bind", **args)

    def test_gate_reader(self):
        identity = checks.process(os.getpid())
        stamp = "process " + json.dumps(identity) + "\n"
        path = receipt(self.root)
        body = path.read_text()
        for bad in [stamp + stamp, stamp.replace('"pid":', '"pid":-1,"pid":')]:
            path.write_text(bad + body)
            with self.subTest(stamp=bad), self.assertRaises(ValueError):
                checks.gate(path, self.root)
        for text in [stamp + body.replace("  full.log", "  other/full.log"),
                     stamp + "worktree changed\n" + body,
                     stamp.replace('"pid":', '"pid":-1,"pid":') + body,
                     stamp + body.replace("worktree equals", "NOT worktree equals"),
                     stamp + "full lane, four threads, parallel=0\n" + body,
                     stamp + "fast lane, four threads, parallel=1\n" + body]:
            path.write_text(text)
            with self.subTest(text=text), self.assertRaises(ValueError):
                checks.gate(path, self.root, identity=identity)
        path.write_text(body.replace("  full.log", "  " + str(path.with_suffix(".log"))))
        self.assertEqual(checks.gate(path, self.root)["passed"], 7)
        counts = "2 0 0 7 0 0 1"
        for log in [LOG.replace("Testing Octopus", "NOT Testing Octopus"),
                    LOG.replace("workers, at most 1", "workers, at most 42"),
                    LOG.replace("at most 1", "at most 2").replace("    CUDA arm:",
                        "at most 1 workers at a time, lane=full\n    CUDA arm:"),
                    LOG.replace("    CUDA arm:", "  workers at a time: parallel=2\n    CUDA arm:"),
                    LOG.replace(counts, "2 0 1 7 0 0 1 " + counts), LOG.replace(counts, counts[:-1] + "-1")]:
            with self.subTest(log=log), self.assertRaises(ValueError):
                checks.gate(receipt(self.root, log), self.root)

    def test_cuda_markers(self):
        header, start, end, tail = LOG.split("\n", 3)
        self.assertTrue(checks.gate_log(LOG, {"sample.jl"})["cuda"])
        # The driver also prints the explicit request and sum of script times in a full run.
        deployed = "\n".join((header, "  workers at a time: parallel=1", start,
                              end[:-1] + "; their own times sum to 3.3 s)", tail))
        self.assertTrue(checks.gate(receipt(self.root, deployed), self.root, gpu=True)["cuda"])
        for parts in [(start, end, header, tail), (header, end, start, tail),
                      (header, start, end.replace("1 at a time", "2 at a time"), tail)]:
            with self.subTest(parts=parts):
                self.assertFalse(checks.gate_log("\n".join(parts), {"sample.jl"})["cuda"])

    def test_uncertain_observer(self):
        foreign = dict(checks.process(os.getpid()), namespace="elsewhere")
        with patch("checks.process", side_effect=PermissionError), patch(
                "checks.os.kill", side_effect=ProcessLookupError) as probe:
            self.assertEqual(checks.liveness(foreign), "unknown")
            probe.assert_not_called()


class Queue(CampaignFixture):
    def test_100_writers_and_dedup(self):
        def submit(i):
            with store.database(self.state) as (db, _):
                return store.submit(db, f"local:{i}", "test", "count IDs")["id"]
        with ThreadPoolExecutor(max_workers=20) as pool:
            ids = list(pool.map(submit, list(range(100)) * 2))
        self.assertEqual(len(set(ids)), 100)
        self.assertEqual(ids[:100], ids[100:])
        with self.assertRaises(ValueError):
            store.submit(self.db, "local:1", "test", "different")
        self.assertFalse(git("status", "--porcelain", root=self.root))

    def test_checkout_and_state_boundaries(self):
        with self.assertRaises(ValueError), store.database(self.root / "state", self.root):
            pass
        with patch("campaign_store.subprocess.check_output", return_value="nfs\n"):
            with self.assertRaises(ValueError):
                store.private(self.folder / "network", True)
        with store.lock(str(self.root)), self.assertRaises(BlockingIOError), store.lock(str(self.root)):
            pass
        self.approve()
        (self.root / "unreviewed").touch()
        with self.assertRaisesRegex(ValueError, "checkout changed"):
            self.run_batch()
        self.assertFalse(self.info()["attempts"])

    def test_blocked_and_inactive(self):
        self.assertIn("69", self.index["blocked"])
        self.assertTrue(any(x == "Deferred" for x in self.index["blocked"].values()))
        self.assertNotIn("69", self.rows)
        for item in (dict(self.first, digest="old"), dict(self.first, needs=[FIRST]),
                     dict(self.first, resources=["gpu"]), dict(self.first, outputs=["../bad"]),
                     dict(self.first, outputs=["docs/todo.md"]), dict(self.first, threads=3)):
            with self.subTest(item=item), self.assertRaises(ValueError):
                self.approve(item)
        with self.assertRaises(ValueError):
            self.approve(bypass=True)
        with patch.object(routes, "handoff", return_value="awaiting approval"), self.assertRaises(ValueError):
            self.approve()

    def test_protected_ledger_entry(self):
        title = (ROOT / "tools/harness/protected.tsv").read_text().splitlines()[0].split("\t")[1]
        row, = [r for r in self.rows.values() if r["title"] == title]
        with self.assertRaisesRegex(ValueError, "protected"):
            self.approve(task(row))

    def test_github_intake(self):
        issue = dict(number=42, state="open", title="review", body="### Completion condition\ncount exits")
        repo = "example/demo"
        with patch.object(store, "issue_pages", return_value=[
                issue, dict(issue, number=43, pull_request={}), dict(issue, number=44, body="")]):
            ids = store.import_issues(self.db, repo)
            self.assertEqual(set(ids["skipped"]), {43, 44})
            self.assertEqual(store.import_issues(self.db, repo), ids)
        old = next(i for i in store.status(self.db)["inbox"] if i["id"] == ids["proposed"][0])
        with patch.object(store, "issue_pages", return_value=[dict(issue, title="changed")]):
            self.assertEqual(store.import_issues(self.db, repo), {"proposed": [old["id"]], "skipped": {}})
        with self.assertRaises(ValueError):
            self.approve(task(old))

    def test_claim_collision(self):
        self.approve()
        campaign.claim(self.db, self.batch, FIRST)
        with self.assertRaises(ValueError):
            campaign.claim(self.db, self.batch, FIRST)
        self.assertEqual(self.run_batch(), "uncertain")
        self.assertEqual(len(self.info()["attempts"]), 1)
        with self.assertRaises((sqlite3.IntegrityError, ValueError)):
            self.approve(self.second | {"needs": []})

    def test_retry_and_stop(self):
        self.approve(worker=["/bin/sh", "-c", "exit 75"])
        self.assertEqual(self.run_batch(), "stopped")
        info = self.info()
        self.assertEqual([a["status"] for a in info["attempts"]], ["transient", "transient"])
        self.assertEqual(info["tasks"][0]["status"], "blocked")
        self.assertEqual(self.run_batch(), "stopped")
        self.assertEqual(len(self.info()["attempts"]), 2)

    def test_resource_wait(self):
        self.approve(dict(self.first, resources=["gpu"]), resources=["gpu"])
        with store.lock("gpu"):
            self.assertEqual(self.run_batch(), "waiting")
        self.assertFalse(self.info()["attempts"])

    def test_earlier_condition_invalidated(self):
        check = [PYTHON, "-c", "import os,sys; sys.exit(1) if os.path.exists('coordinates.json') else print('pass')"]
        self.approve(dict(self.first, check=check), self.second)
        self.assertEqual(self.run_batch(), "review")
        with self.assertRaisesRegex(ValueError, "assembled"):
            self.publish()
        self.assertFalse(git("status", "--porcelain", root=self.root))

    def test_no_credit_for_zero_exit_without_verdict(self):
        self.approve(dict(self.first, expect="missing"))
        self.assertEqual(self.run_batch(), "stopped")
        self.assertEqual(self.info()["tasks"][0]["status"], "blocked")
        with self.assertRaises(ValueError):
            self.publish()

    def test_no_reused_failed_session(self):
        (self.folder / "fixture.py").write_text(FIXTURE.replace("uuid.uuid4().hex", "'same'"))
        other = store.submit(self.db, "local:second", "second", "independent")
        independent = task(other, priority=0, outputs=["other.txt"])
        independent.update(check=self.first["check"], expect="pass")
        script = (self.folder / "fixture.py")
        script.write_text(script.read_text().replace('if out == "loss.json":', 'if True:'))
        self.approve(dict(self.first, expect="missing"), independent)
        self.assertEqual(self.run_batch(), "stopped")
        self.assertEqual([t["status"] for t in self.info()["tasks"]], ["blocked", "blocked"])

    def test_wrong_receipt_and_snapshot(self):
        self.approve()
        self.assertEqual(self.run_batch(), "review")
        record = self.info()["attempts"][0]["receipt"]
        for delta in (dict(task_id="other"), dict(owned=True, owner={}), dict(end=time.time()+400),
                      dict(input_tree="other")):
            with self.subTest(delta=delta):
                self.db.execute("UPDATE attempts SET receipt=?", (json.dumps(record | delta),))
                with self.assertRaises(ValueError):
                    self.publish()

    def test_tampered_log(self):
        self.approve()
        self.assertEqual(self.run_batch(), "review")
        key = self.info()["attempts"][0]["id"]
        (self.state / key / "check.txt").write_text("pass\nold\n")
        with self.assertRaisesRegex(ValueError, "stale evidence"):
            self.publish()

    def test_descendant_cannot_overlap_retry(self):
        marker = self.folder / "late"
        worker = ["/bin/sh", "-c", f"(sleep 0.8; touch '{marker}') & exit 75"]
        self.approve(worker=worker)
        self.assertEqual(self.run_batch(), "stopped")
        time.sleep(1)
        self.assertFalse(marker.exists())

    def test_partial_budget(self):
        self.approve(self.first, self.second, max_attempts=1)
        self.assertEqual(self.run_batch(), "stopped")
        self.assertEqual(len(self.info()["attempts"]), 1)
        with self.assertRaises(ValueError):
            self.publish()
        self.assertTrue(hasattr(campaign, "retire"), "no recovery path for a stopped partial batch")
        campaign.retire(self.db, self.root, self.batch)
        self.assertTrue(self.approve())

    def test_archive_state_and_links(self):
        named = task(self.rows["OCT-GRAPH"], check=self.first["check"], expect="pass")
        self.approve(named)
        self.assertEqual(self.run_batch(), "review")
        change = self.publish()
        patch_text = Path(change["patch"]).read_text()
        self.assertIn("| Repository-wide knowledge graph | Closed |", patch_text)
        self.assertIn("](harness_field_trial_2026_12_30.md#", patch_text)

    def test_delayed_admission(self):
        marker = self.folder / "started"
        def delay(*a, **kw):
            time.sleep(0.25)
        with patch.object(runner, "update", side_effect=delay), patch.object(subprocess, "Popen") as popen:
            with self.assertRaises((TimeoutError, ValueError)):
                runner.invoke(self.db, "unused", "owner", "working", ["/usr/bin/touch", str(marker)],
                              self.root, os.devnull, self.folder / "out", time.time()+0.1, os.environ)
            popen.assert_not_called()

    def test_admit_proposal_and_rescan(self):
        row = store.submit(self.db, "local:idea", "Example task", "count two exits")
        head = git("rev-parse", "HEAD", root=self.root)
        with self.assertRaises(ValueError):
            publication.admit(self.db, self.root, self.state, row["id"], "old", head)
        publication.admit(self.db, self.root, self.state, row["id"], row["digest"], head)
        self.assertEqual(git("diff", "--cached", "--name-only", root=self.root), "docs/todo.md")
        self.assertIn(row["id"], store.import_ledger(self.db, self.root)["proposed"])
        self.assertEqual(store.ledger(self.root)[row["id"]][1], row["title"])
        self.assertFalse(self.db.execute("SELECT 1 FROM batches").fetchone())

    def test_mixed_agents_submit_same_key(self):
        answers = []
        for client in (["tools/client", "claude"], ["tools/client", "codex"], ["tools/agent"]):
            result = subprocess.check_output([*client, "campaign", "--state", self.state, "submit",
                                              "--key", "physics-round", "--title", "same",
                                              "--completion", "one immutable row"], cwd=ROOT)
            answers.append(json.loads(result)["id"])
        self.assertEqual(len(set(answers)), 1)
        self.assertFalse(git("status", "--porcelain", root=self.root))

    def test_issue_form_and_label(self):
        import io
        response = [{"number": 1, "title": "[octopus-task] A", "labels": []},
                    {"number": 2, "title": "B", "labels": [{"name": "octopus-task"}]},
                    {"number": 3, "title": "C", "labels": []}]
        with patch("urllib.request.urlopen", return_value=io.BytesIO(json.dumps(response).encode())) as get:
            self.assertEqual([x["number"] for x in store.issue_pages("example/Octopus")], [1, 2])
            self.assertEqual(get.call_args.args[0].get_method(), "GET")
        for name in ("example/repo?token=bad", "../repo", "https://invalid/"):
            with self.assertRaises(ValueError):
                list(store.issue_pages(name))

    def test_wait_and_resource_priority(self):
        # An unavailable high-priority GPU task must not hold up a CPU check.
        other = store.submit(self.db, "local:later", "needs GPU", "GPU work")
        high = task(other, priority=99, outputs=["other.txt"], resources=["gpu"])
        self.approve(self.first, high, resources=["gpu"])
        with store.lock("gpu"):
            self.assertEqual(self.run_batch(), "waiting")
        info = self.info()
        self.assertEqual([(a["task"],a["status"]) for a in info["attempts"]], [(FIRST, "verified")])
        with store.lock("gpu"):
            self.assertEqual(campaign.watch(self.db, self.root, self.state, 1)["status"], "idle")
        self.assertEqual(len(self.info()["attempts"]), 1)

    def test_exit_and_receipt_recovery(self):
        # The worker finishes while the consumer is absent.
        key = self.approve()
        attempt = campaign.claim(self.db, key, FIRST)
        subprocess.run([PYTHON, "-B", runner.__file__, self.state, key, attempt], check=True)
        self.assertEqual(self.run_batch(), "review")
        self.assertEqual(len(self.info()["attempts"]), 1)
        row = self.info()["attempts"][0]
        self.assertEqual(row["verifier_liveness"], "exited")
        self.assertEqual(row["receipt"]["verifier"], row["verifier"])

    def test_no_progress_stops_before_retry(self):
        self.approve(worker=["/bin/sh", "-c", "exit 75"], no_progress=1)
        self.assertEqual(self.run_batch(), "stopped")
        self.assertEqual(len(self.info()["attempts"]), 1)

    def test_expired_batch(self):
        self.approve()
        self.db.execute("UPDATE batches SET deadline=0")
        self.assertEqual(self.run_batch(), "stopped")
        self.assertFalse(self.info()["attempts"])

    def test_unapproved_outputs(self):
        script = self.folder / "fixture.py"
        script.write_text(FIXTURE.replace("files={out:", "files={'../escape':"))
        self.approve()
        self.assertEqual(self.run_batch(), "stopped")
        self.assertIn("wrong output", self.info()["tasks"][0]["reason"])
        self.assertFalse((self.root.parent / "escape").exists())

    def test_worker_and_verifier_affinity(self):
        check = [PYTHON, "-c", "import os; print(len(os.sched_getaffinity(0)), os.environ['JULIA_NUM_THREADS'], "
                 "repr(os.environ['CUDA_VISIBLE_DEVICES']))"]
        self.approve(dict(self.first, check=check, expect="1 1 ''"))
        self.assertEqual(self.run_batch(), "review")
        self.assertTrue(self.publish()["tree"])

    def test_transaction_after_interrupted_stage(self):
        self.approve()
        self.assertEqual(self.run_batch(), "review")
        offer = self.publish()
        with patch.object(publication, "staged", side_effect=InterruptedError), self.assertRaises(InterruptedError):
            self.publish("stage", tree=offer["tree"])
        self.assertEqual(self.info()["status"], "review")
        self.assertEqual(self.publish("stage", tree=offer["tree"])["staged"], offer["tree"])
        self.assertEqual(sum(r["event"]=="staged" for r in self.info()["events"]), 1)

    def test_reject_altered_final_check(self):
        self.approve()
        self.assertEqual(self.run_batch(), "review")
        offer = self.publish()
        (self.state / f"{self.batch}-{FIRST}.txt").write_text("pass\nold\n")
        with self.assertRaisesRegex(ValueError, "evidence changed"):
            self.publish("stage", tree=offer["tree"])
        self.assertFalse(git("status", "--porcelain", root=self.root))

    def test_published_once_after_commit(self):
        self.approve()
        self.assertEqual(self.run_batch(), "review")
        offer = self.publish()
        self.publish("stage", tree=offer["tree"])
        gate = self.root / "result/full.receipt"
        gate.parent.mkdir()
        with subprocess.Popen([PYTHON, "-c", "input()"], stdin=subprocess.PIPE) as holder:
            stamp = "process " + json.dumps(checks.process(holder.pid)) + "\n"
            gate.write_text(stamp)
            self.publish("bind", receipt=gate, pid=holder.pid)
            holder.communicate(b"finish\n")
        git("commit", "-q", "-F", str(self.folder / "message"), root=self.root)
        head = git("rev-parse", "HEAD", root=self.root)
        gate = receipt(self.root)
        template = gate.read_text()
        for bad in ("process {}\n" + template, stamp + template.replace(offer["tree"], self.plan["head"])):
            gate.write_text(bad)
            with self.assertRaises(ValueError):
                self.publish("confirm", receipt=gate, commit=head)
        gate.write_text(stamp + template)
        for _ in range(2):
            self.assertEqual(self.publish("confirm", receipt=gate, commit=head)["published"], head)
        self.assertEqual(sum(e["event"] == "published" for e in self.info()["events"]), 1)
        self.assertEqual(self.info()["tasks"][0]["status"], "published")
        with self.assertRaises(ValueError):
            self.approve()

    def test_requested_worker_cannot_change_checker(self):
        with self.assertRaisesRegex(ValueError, "verifier"):
            self.approve(task(self.rows[FIRST], outputs=["verify.py"]))

    def test_pending_decision_cannot_reenter_by_title(self):
        title = store.ledger(self.root)["69"][1]
        duplicate = store.submit(self.db, "local:pending", title, "new submission")
        with self.assertRaisesRegex(ValueError, "existing ledger"):
            self.approve(task(duplicate))

    def test_edited_worker_program(self):
        self.approve()
        (self.folder / "fixture.py").write_text(FIXTURE + "# unreviewed change\n")
        with self.assertRaisesRegex(ValueError, "executable"):
            self.run_batch()
        self.assertFalse(self.info()["attempts"])

    def test_reserved_control_path(self):
        with self.assertRaises(ValueError):
            self.approve(dict(self.first, outputs=["nested/AGENTS.md"]))

    def test_alias_and_binding(self):
        item = self.rows[FIRST]
        newkey = "local:proposal"
        row = store.submit(self.db, newkey, "Review this", "plain text")
        with self.assertRaises(ValueError):
            publication.admit(self.db, self.root, self.state, row["id"], item["digest"],
                              git("rev-parse","HEAD",root=self.root))
        self.assertNotEqual(row["digest"], item["digest"])

    def test_held_check_resists_duplicate_consumer(self):
        check = [PYTHON, "-c", "import time; time.sleep(2); print('pass')"]
        self.approve(dict(self.first, check=check))
        cmd = [str(ROOT / "tools/agent"), "campaign", "--state", self.state, "run", self.batch]
        monitor = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        try:
            end = time.monotonic() + 10
            while time.monotonic() < end:
                attempts = self.info()["attempts"]
                if attempts and attempts[0]["status"] == "checking":
                    break
                time.sleep(0.05)
            self.assertEqual(attempts[0]["status"], "checking")
            verifier = attempts[0]["verifier"]
            monitor.terminate()
            monitor.wait(timeout=5)
            with self.assertRaises(BlockingIOError):
                self.run_batch()
            self.assertEqual(self.info()["attempts"][0]["verifier"], verifier)
            report = campaign.supervise(self.db, self.root, self.state, self.batch, True)
            self.assertEqual(report["status"], "review")
            self.assertEqual(len(self.info()["attempts"]), 1)
        finally:
            if monitor.poll() is None:
                monitor.terminate()
            monitor.communicate()

    def test_worker_contract_on_stdin(self):
        self.approve()
        self.assertEqual(self.run_batch(), "review")
        attempt, = self.info()["attempts"]
        req = json.loads((self.state / attempt["id"] / "request.json").read_text())
        self.assertEqual(req["version"], 1)
        self.assertEqual(req["attempt_id"], attempt["id"])
        self.assertEqual(sorted(req["inputs"]), self.first["inputs"])
        self.assertNotIn("worker", req)
        self.assertNotIn("check", req)

    def test_command_timeout(self):
        pause = [PYTHON, "-c", "import time; time.sleep(6)"]
        self.approve(dict(self.first, timeout=1), worker=pause)
        started = time.monotonic()
        self.assertEqual(self.run_batch(), "stopped")
        self.assertLess(time.monotonic() - started, 5)
        self.assertIn("budget", self.info()["tasks"][0]["reason"])

    def test_check_changes_candidate(self):
        cmd = [PYTHON, "-c", "open('loss.json','w').write('{}'); print('pass')"]
        self.approve(dict(self.first, check=cmd))
        self.assertEqual(self.run_batch(), "stopped")
        self.assertIn("workspace change", self.info()["tasks"][0]["reason"])

    def test_interchangeable_adapters_to_staging(self):
        # Emulate only provider I/O. The launch path, CLI adapters, task
        # checks, evidence replay and exact staging are the production path.
        client = self.folder / "sample-cli"
        client.write_text(r'''#!/usr/bin/env python3
import json, sys, uuid
raw = sys.stdin.read()
req = json.loads(raw[raw.index("{"):])
assert list(req["inputs"]) == ["exits.txt"]
answer = json.dumps({"task_id":req["task_id"], "attempt_id":req["attempt_id"],
                     "summary":"read the exit counts",
                     "files":{"loss.json":json.dumps({"corrector":259,"aperture":636})}})
if "exec" in sys.argv:
    for event in (dict(type="thread.started",thread_id=uuid.uuid4().hex),
                  dict(type="turn.started"),
                  dict(type="item.completed",item=dict(type="agent_message",text=answer)),
                  dict(type="turn.completed")):
        print(json.dumps(event))
else:
    print(json.dumps(dict(type="result", subtype="success", session_id=uuid.uuid4().hex,
                          result=answer, is_error=False)))
''')
        client.chmod(0o700)
        verified = [PYTHON, "-c", "import json,sys; d=json.load(open('loss.json')); "
                    "sys.exit(1) if sum(d.values())!=895 else print('pass')"]
        for name in ("codex", "claude"):
            worker = [str(ROOT / "tools/worker"), name, "--binary", str(client)]
            self.approve(dict(self.first, check=verified), worker=worker)
            self.assertEqual(self.run_batch(), "review")
            candidate = self.publish()
            self.assertIn("loss.json", Path(candidate["patch"]).read_text())
            if name == "codex":
                campaign.retire(self.db, self.root, self.batch)
        self.assertEqual(self.publish("stage", tree=candidate["tree"])["staged"], candidate["tree"])

    def test_gate_must_be_bound(self):
        self.approve()
        self.assertEqual(self.run_batch(), "review")
        offer = self.publish()
        self.publish("stage", tree=offer["tree"])
        git("commit", "-q", "-F", str(self.folder / "message"), root=self.root)
        file = receipt(self.root)
        file.write_text("process {}\n" + file.read_text())
        with self.assertRaises(ValueError):
            self.publish("confirm", receipt=file, commit=git("rev-parse", "HEAD", root=self.root))



class Chat(unittest.TestCase):
    """Exercise the CLI boundary on disposable commits, without launching a provider."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)
        self.root = setup(self.folder)
        self.state = self.folder / "state"
        with store.database(self.state, self.root) as (db, root):
            store.import_ledger(db, root)
            rows = {r["id"]: r for r in store.status(db)["inbox"]}
        self.plan = dict(head=git("rev-parse", "HEAD", root=self.root), seconds=600, goal="test transfer",
                         tasks=[dict(id=key, digest=rows[key]["digest"],
                                     reviews={u: f"docs/history/{key}/{u}.md" for u in ("A", "B")},
                                     check=[PYTHON, "-c", "from pathlib import Path; import sys; "
                                            "sys.exit(2) if Path('invalidate').exists() else print('verified')"],
                                     expect="verified") for key in (FIRST, SECOND)])
        self.batch = None

    def call(self, action, *args, error=None):
        argv = [str(ROOT / "tools/agent"), "campaign", "--state", self.state, "chat", action]
        if self.batch:
            argv.append(self.batch)
        proc = subprocess.run([*argv, *args], cwd=self.root, capture_output=True, text=True)
        if error:
            self.assertNotEqual(proc.returncode, 0, proc.stdout)
            self.assertIn(error, proc.stderr)
            return
        self.assertEqual(proc.returncode, 0, proc.stderr)
        return json.loads(proc.stdout)

    def begin(self, **kwargs):
        path = self.folder / "plan.json"
        path.write_text(json.dumps(self.plan))
        result = self.call("start", path, **kwargs)
        if result:
            self.batch = result["batch"]
            return result["ticket"]

    def reviews(self, owner, ticket):
        taken = self.call("take", owner, ticket)
        key = taken["attempt"]
        self.call("take", "duplicate", ticket, error="spent")
        jobs = [self.call("send", owner, key, u) for u in ("A", "B")]
        self.assertNotEqual(jobs[0]["workspace"], jobs[1]["workspace"])
        self.call("send", owner, key, "A", error="already dispatched")
        for j in jobs:
            client = owner + j["unit"]
            self.call("attach", owner, key, j["unit"], j["job"], client)
            file = self.root / j["report"]
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text(j["job"] + "\n")
            self.call("report", owner, key, j["unit"], j["job"], "stale", error="wrong client")
            self.call("report", owner, key, j["unit"], j["job"], client)
            self.call("report", owner, key, j["unit"], j["job"], client, error="stale")
        return key

    def commit_round(self, owner, final=False):
        import session
        with patch("session.handoff", return_value="approved"), session.transaction(self.root) as record:
            record.update(name=owner, review={"no_change": "fixture"})
        handoff = self.root / "docs/HANDOFF.md"
        text = handoff.read_text()
        if final:
            text = text.replace("approved,", "awaiting approval,")
        handoff.write_text(text + owner + "\n")
        with (self.root / "docs/todo.md").open("a") as f:
            f.write("\nChecked by " + owner + "\n")
        git("add", ".", root=self.root)
        git("commit", "-q", "-F", str(self.folder / "message"), root=self.root)

    def test_transfer(self):
        key = self.reviews("one", self.begin())
        self.commit_round("one")
        result = self.call("finish", "one", key)
        self.assertEqual(result["next"], SECOND)
        self.call("finish", "one", key, error="stale coordinator")
        key = self.reviews("two", result["ticket"])
        self.commit_round("two", final=True)
        final = self.call("finish", "two", key)
        self.assertIsNone(final["ticket"])
        self.assertEqual([r["task"] for r in final["checks"]], [FIRST, SECOND])
        self.call("finish", "two", key, error="no active")

    def test_reject_collisions(self):
        self.plan["tasks"][1]["reviews"]["B"] = self.plan["tasks"][0]["reviews"]["A"]
        self.begin(error="conflicting")

    def test_block_other_dispatch(self):
        ticket = self.begin()
        with store.database(self.state) as (db, root):
            with self.assertRaisesRegex(ValueError, "chat status"):
                campaign.supervise(db, root, self.state, self.batch, False)
            self.assertFalse(store.status(db, self.batch)["attempts"])
        self.call("take", "one", ticket)
        self.assertEqual(len(self.call("status")["rounds"]), 1)

    def test_invalidation(self):
        first = self.reviews("one", self.begin())
        self.commit_round("one")
        second = self.reviews("two", self.call("finish", "one", first)["ticket"])
        (self.root / "invalidate").touch()
        self.commit_round("two", final=True)
        for _ in range(2):
            self.call("finish", "two", second, error="combined check failed " + FIRST)
        self.call("finish", "two", second, error="limit reached")
        self.assertIsNone(self.call("status")["rounds"][-1]["result"])


if __name__ == "__main__":
    unittest.main()
