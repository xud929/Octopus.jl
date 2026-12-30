"""Offline workflow controls. Use python3 -B tools/harness/test_campaign.py -v."""
from concurrent.futures import ThreadPoolExecutor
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
from catalog import ROOT, git
from test_workflow import receipt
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


class Queue(unittest.TestCase):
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
