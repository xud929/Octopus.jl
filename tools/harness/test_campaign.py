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
import delivery_ci as ci
import campaign_chat as chat
import session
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


class DeliveryCI(unittest.TestCase):
    """No network. Real workflow, local source and observer with contrary GitHub evidence."""

    @classmethod
    def setUpClass(cls):
        cls.sha = git("rev-parse", "HEAD")
        cls.model = ci.contract(cls.sha)

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)
        self.start = "2026-12-30T01:02:00Z"
        self.run = dict(id=71, head_sha=self.sha, run_number=9, run_attempt=2, head_branch="main",
                        repository={"full_name": ci.REPO}, head_repository={"full_name": ci.REPO},
                        event="push", path=ci.WORKFLOW, workflow_id=4, status="completed",
                        conclusion="success", run_started_at=self.start)
        specs, n, files, titles = self.model
        self.jobs, self.paths = {}, {}
        # Put MPI in the last shard. Derive the roster but do not assume its real partition.
        groups = [sorted(files - {"mpi.jl"})[i::n] for i in range(n)]
        groups[-1].append("mpi.jl")
        self.mpi = f"shard-{n}"
        body = {"harness": ["Ran 2 tests in 0.2s", "", "OK", "Ran 3 tests in 0.9s", "", "OK",
                            "task\tmisses_old_new\taction", "gate\t0/0\tchecked",
                            '{"adapter": "fixture", "attempts": 2, "published": false, "staged": true}']}
        downloads, rows = [], []
        for k, group in enumerate(groups, 1):
            count, checksum = len(group), digest(str(k))
            lines = [f"=== PARALLEL GATE: {count} suite files, at most 1 workers at a time, lane=full ===",
                     f"  shard {k}/{n} of the suite files (pw_shards, the cpu minutes): " + ", ".join(group)]
            if "mpi.jl" in group:
                lines += ["===== worker log: mpi.jl (ok, 8.1 min) =====",
                          *(t + " |   22   22  8m01.0s" for t in titles),
                          "===== end of worker log: mpi.jl ====="]
            lines += [f"=== PARALLEL GATE SUMMARY: {count} workers, at most 1 at a time, wall 10.0 min ===",
                      *(f"  {f} ok 8.1 min 1 0 0 22 0 0 0" for f in group),
                      f"  testset units expected: {count}; exactly-once violations: 0",
                      "Parallel gate: every worker ran and every testset ran exactly once | 6 6 1s",
                      f"=== SHARD {k}/{n}: {len(files)-count} suite files NOT RUN here ===",
                      "     Testing Octopus tests passed ",
                      f"SHA256 digest of uploaded artifact zip is {checksum}",
                      f"Artifact shard-report-{k} has been successfully uploaded! Final size is 99 bytes. Artifact ID is {k}",
                      f"Artifact download URL: https://github.com/{ci.REPO}/actions/runs/71/artifacts/{k}"]
            body[f"shard-{k}"] = lines
            downloads += [f"- shard-report-{k} (ID: {k}, Size: 99, Expected Digest: sha256:{checksum})",
                          f"SHA256 digest of downloaded artifact is {checksum}"]
            rows += [f"  shard {k}/{n} (/tmp/shard-report-{k}/shard_report.tsv): lane full, {count} workers",
                     *(f"    {f:<28}ok     8.1 min" for f in group)]
        counts = f"{len(files)} files, {len(files)} testset units"
        body["join"] = downloads + [
            f"=== SHARD JOIN: {n} reports for {n} shards; this checkout ({self.sha}): {counts}, suite digest {digest('suite')} ===",
            *rows, f"SHARD JOIN: green: {n} shards, {counts}, each exactly once, one suite, one set of settings"]
        for jid, (name, (key, required)) in enumerate(specs.items(), 10):
            self.jobs[key] = dict(id=jid, run_id=71, run_attempt=2, head_sha=self.sha, head_branch="main",
                                  name=name, run_url=ci.API + "71", started_at=self.start,
                                  completed_at="2026-12-30T02:00:00Z", status="completed", conclusion="success",
                                  steps=[dict(name=s, status="completed", conclusion="success") for s in required])
            self.paths[key] = self.folder / f"{jid}.log"
            lines = ["Complete job name: " + name, "[command]/usr/bin/git log -1 --format=%H", self.sha] + body[key]
            self.paths[key].write_text("".join(f"{self.start} {s}\n" for s in lines))
        self.page = dict(total_count=len(self.jobs), jobs=list(reversed(self.jobs.values())))
        # Exercise inspect repeatedly with the same immutable source revision.
        model = patch.object(ci, "contract", return_value=self.model)
        model.start()
        self.addCleanup(model.stop)

    def inspect(self):
        return ci.inspect(self.run, self.page, self.folder, self.sha, 71, 2)

    def poll(self, extra=None):
        with patch.object(ci, "get", side_effect=[self.run, self.page, extra or self.run]) as get:
            result = ci.observe(self.folder, self.sha, 71, 2)
            seen = [args[0][0] for args in get.call_args_list]
            self.assertEqual(seen[:2], ["71", "71/attempts/2/jobs?per_page=100"])
            self.assertEqual(seen[2:], ["71"] if result["verdict"] == "passed" else [])
            return result

    def test_read_only_and_resume(self):
        from io import BytesIO
        with patch("urllib.request.urlopen", return_value=BytesIO(b'{"jobs":[]}')) as fetch:
            self.assertEqual(ci.get("71"), {"jobs": []})
            req = fetch.call_args.args[0]
            self.assertEqual((req.get_method(), req.full_url, req.data), ("GET", ci.API + "71", None))
        path = self.paths["join"]
        raw = path.read_bytes()
        path.unlink()
        first = self.poll()
        self.assertEqual(first["verdict"], "pending")
        self.assertEqual(first["issues"], {"join": "missing log"})
        receipt = self.folder / "71-2" / first["observation"]
        original = receipt.read_bytes()
        path.write_bytes(raw)
        complete = self.poll()
        self.assertEqual(complete["verdict"], "passed")
        self.assertEqual(set(complete["checks"].values()), {"passed"})
        self.assertEqual(complete["details"]["mpi"]["shard"], self.mpi)
        self.assertEqual(complete["details"]["mpi"]["passed"], [22] * len(self.model[3]))
        self.assertEqual(complete["details"]["harness"]["tests"], [2, 3])
        self.assertEqual(complete["details"]["join"]["files"], len(self.model[2]))
        self.assertEqual(receipt.read_bytes(), original)
        path.write_bytes(raw + b"\n")
        with self.assertRaisesRegex(ValueError, "changed job log"):
            self.poll()
        receipt.write_bytes(original + b" ")
        with self.assertRaisesRegex(ValueError, "observation"):
            self.poll()

    def test_exact_identity(self):
        for obj, changes in [(self.run, dict(id=99, head_sha="b"*40, event="workflow_dispatch",
                                             head_branch="other", path="other", run_attempt=1,
                                             repository=dict(full_name="other/repo"))),
                             (self.jobs["join"], dict(run_id=72, run_attempt=1, head_sha="b"*40,
                                                      run_url=ci.API+"72", id=self.jobs["harness"]["id"],
                                                      name=self.jobs["harness"]["name"])),
                             (self.page, dict(total_count=200))]:
            for key, value in changes.items():
                with self.subTest(key=key), patch.dict(obj, {key: value}), self.assertRaises(ValueError):
                    self.inspect()
        with self.assertRaisesRegex(ValueError, "run changed"):
            self.poll(dict(self.run, run_attempt=3))

    def test_replaced_or_reused_job(self):
        self.poll()
        job = self.jobs["shard-1"]
        with patch.dict(job, id=999), self.assertRaisesRegex(ValueError, "replaced"):
            self.poll()
        with patch.dict(job, started_at="2026-12-27T03:34:49Z"):
            self.assertIn("predates", self.inspect()["issues"].get("shard-1", ""))
            self.assertEqual(self.inspect()["verdict"], "pending")
            with self.assertRaisesRegex(ValueError, "completed job"):
                self.poll()

    def test_every_job_and_required_step(self):
        for key, job in self.jobs.items():
            others = [j for j in self.page["jobs"] if j != job]
            with self.subTest(key=key), patch.dict(self.page, jobs=others, total_count=len(others)):
                self.assertEqual(self.inspect()["verdict"], "pending")
            with patch.dict(job, conclusion="failure"):
                self.assertEqual(self.inspect()["verdict"], "failed")
            with patch.dict(job, status="in_progress", conclusion=None):
                self.assertEqual(self.inspect()["verdict"], "pending")
            for step in job["steps"]:
                with self.subTest(step=step["name"]), patch.dict(step, conclusion="skipped"):
                    self.assertEqual(self.inspect()["verdict"], "pending")
        for conclusion in ("cancelled", "failure", "timed_out"):
            with patch.dict(self.run, conclusion=conclusion):
                self.assertEqual(self.inspect()["verdict"], "failed")

    def test_log_contraries(self):
        for key, old, change in [
            ("harness", "OK", "FAILED (errors=1)"), ("harness", '"staged": true', '"staged": false'),
            ("harness", self.sha, "0"*40), ("join", self.start, "2026-12-27T03:34:49Z"),
            (self.mpi, "22   22", "22 1 23"), (self.mpi, "22   22", "22 21"),
            (self.mpi, self.model[3][0], "skipped"), ("shard-1", "lane=full", "lane=fast"),
            ("shard-1", "violations: 0", "violations: 1"), ("shard-1", "tests passed", "tests pending"),
            ("shard-1", "Artifact ID is 1", "Artifact ID is 2"), ("shard-1", "/71/artifacts", "/72/artifacts"),
            ("join", "SHARD JOIN: green", "SHARD JOIN: RED"), ("join", "mpi.jl", "absent.jl"),
            ("join", "lane full", "lane fast"), ("join", "ID: 1,", "ID: 9,"),
            ("join", digest("1"), digest("other")), ("join", "one suite,", "two suites,"),
            ("join", "1/", "2/"), ("join", "this checkout (" + self.sha, "this checkout (" + "0"*40),
        ]:
            path = self.paths[key]
            original = path.read_text()
            with self.subTest(key=key, old=old):
                self.assertIn(old, original)
                path.write_text(original.replace(old, change, 1))
                self.assertEqual(self.inspect()["verdict"], "pending")
                path.write_text(original)

    def test_ambiguous_evidence(self):
        for key, extra in [
            ("join", "    mpi.jl                      failed    8.1 min"),
            ("harness", "Complete job name: another attempt"),
            ("shard-1", "=== PARALLEL GATE: 2 suite files, at most 1 workers at a time, lane=fast ==="),
            ("shard-1", "=== SHARD 9/9: 1 suite files NOT RUN here ==="),
            ("shard-1", "     Testing Octopus tests passed "),
            (self.mpi, "===== worker log: mpi.jl (failed, 8.1 min) ====="),
        ]:
            path = self.paths[key]
            original = path.read_text()
            path.write_text(original + self.start + " " + extra + "\n")
            with self.subTest(key=key, extra=extra):
                self.assertNotEqual(self.inspect()["verdict"], "passed")
            path.write_text(original)

    def test_change_during_last_read(self):
        path = self.paths["harness"]
        responses = iter([self.run, self.page])

        def refresh(url):
            value = next(responses, None)
            if value is None:
                self.assertEqual(url, "71")
                path.write_text("changed")
                return self.run
            return value

        with patch.object(ci, "get", side_effect=refresh):
            with self.assertRaisesRegex(ValueError, "log changed"):
                ci.observe(self.folder, self.sha, 71, 2)

    def test_failed_mpi_diagnostics(self):
        self.jobs["join"]["conclusion"] = "failure"
        with self.paths["join"].open("a") as log:
            log.write("  shard 1/6: mpi.jl ended failed\n  not run: mpi.jl unit 25 \"example\"\n")
        result = self.inspect()
        self.assertEqual(result["verdict"], "failed")
        self.assertEqual(result["checks"]["mpi"], "failed")
        self.assertEqual(result["details"]["not_run"], ["mpi.jl unit 25"])

    def test_matrix_tripwire(self):
        text = git("show", self.sha + ":" + ci.WORKFLOW)
        specs, n = ci.workflow(text)
        self.assertEqual(len(specs), n + 2)
        self.assertIn("Offline workflow and campaign controls", specs)
        self.assertIn("Join the shards' accounting", specs)
        self.assertIn("Keep the shard report", specs[f"Julia 1.12 CPU full gate, shard {n}"][1])
        self.assertIn("The multi-process seam runs under an MPI launcher", self.model[3])
        with self.assertRaises(ValueError):
            ci.workflow(text + "\n  other:\n    name: unexpected\n")
        with self.assertRaises(ValueError):
            ci.workflow(text.replace("shard: [1,", "shard: [9,"))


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


class CloseHandoff(CampaignFixture):
    """The operator may narrow authority in the reviewed candidate, never in a worker."""

    def test_staged_expiration(self):
        path = self.root / "docs/HANDOFF.md"
        base = path.read_bytes()
        self.approve(close_handoff=True)
        self.assertEqual(self.run_batch(), "review")
        offer = self.publish()
        self.assertEqual(path.read_bytes(), base)
        with patch.object(publication, "staged", side_effect=InterruptedError), self.assertRaises(InterruptedError):
            self.publish("stage", tree=offer["tree"])
        self.assertEqual(path.read_bytes(), base.replace(b"Status: approved", b"Status: awaiting approval"))
        self.assertEqual(routes.handoff(self.root), "awaiting approval")
        self.assertEqual(self.publish("stage", tree=offer["tree"])["staged"], offer["tree"])
        self.assertEqual(runner.tree(self.root), offer["tree"])
        self.assertEqual(sum(r["event"] == "staged" for r in self.info()["events"]), 1)

    def test_no_implicit_change(self):
        for value in (1, "false", None):
            with self.assertRaisesRegex(ValueError, "close_handoff"):
                self.approve(close_handoff=value)
        with self.assertRaisesRegex(ValueError, "protected"):
            self.approve(dict(self.first, outputs=["docs/HANDOFF.md"]), close_handoff=True)
        self.approve(close_handoff=False)
        self.assertEqual(self.run_batch(), "review")
        self.publish("stage", tree=self.publish()["tree"])
        self.assertEqual(routes.handoff(self.root), "approved")

    def test_assembled_verifier_sees_expiration(self):
        cmd = [PYTHON, "-c", "from pathlib import Path; import sys; "
               "sys.exit(19) if 'awaiting approval' in Path('docs/HANDOFF.md').read_text() else print('pass')"]
        self.approve(dict(self.first, check=cmd), close_handoff=True)
        self.assertEqual(self.run_batch(), "review")
        with self.assertRaisesRegex(ValueError, "assembled"):
            self.publish()
        self.assertEqual(routes.handoff(self.root), "approved")
        self.assertIsNone(self.info()["candidate"])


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

    def test_ambiguous_plan(self):
        file = self.folder / "plan.json"
        body = json.dumps(plan(self.root, self.worker, [self.first]))
        file.write_text('{"seconds":1,' + body[1:])
        args = SimpleNamespace(operation="approve", state=self.state, plan=file)
        with self.assertRaisesRegex(ValueError, "duplicate plan field"):
            campaign.main(args)
        self.assertFalse(store.status(self.db)["batches"])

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
        for name in ("AGENTS.md", "CLAUDE.md"):
            for path in (name, "nested/" + name):
                with self.assertRaisesRegex(ValueError, "protected", msg=path):
                    self.approve(dict(self.first, outputs=[path]))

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



class ChatFixture(unittest.TestCase):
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
            self.assertNotEqual(proc.returncode, 0, f"unexpected success for {action}")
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

    def commit(self):
        git("add", ".", root=self.root)
        git("commit", "-q", "-F", str(self.folder / "message"), root=self.root)
        return git("rev-parse", "HEAD", root=self.root)

    def closeout(self, owner, task):
        _, title, state, action = store.ledger(self.root)[task]
        item = dict(title=title, state=state, action=action)
        session.begin(owner, dict(blocked=False, routes=[], topics=[], item=item), self.root)
        session.review(dict(no_change="fixture"), owner, self.root)

    def commit_round(self, owner, final=False, *, review=True, close=True):
        current = self.call("status")["rounds"][-1]
        if review:
            self.closeout(owner, current["task"])
        handoff = self.root / "docs/HANDOFF.md"
        text = handoff.read_text()
        if final:
            text = text.replace("approved,", "awaiting approval,")
        handoff.write_text(text + owner + "\n")
        todo = self.root / "docs/todo.md"
        rows = todo.read_text().splitlines(keepends=True)
        if close:
            marker = f'<!-- task: {current["task"]} -->'
            rows = [line for line in rows if marker not in line]
        todo.write_text("".join(rows) + "\nChecked by " + owner + "\n")
        return self.commit()


class Chat(ChatFixture):
    """Two-round CLI contract without launching a provider."""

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


class Admission(CampaignFixture):
    def test_stale_claim(self):
        item = store.submit(self.db, "github:a/b#1", "review data", "count")
        self.approve(task(item))
        issue = dict(number=1, state="closed", title=item["title"], body="### Completion condition\ncount")
        with patch.object(store, "issue_pages", return_value=[issue]):
            store.import_issues(self.db, "a/b")
        with self.assertRaisesRegex(ValueError, "stale"):
            campaign.claim(self.db, self.batch, item["id"])
        self.assertFalse(self.info()["attempts"])

    def test_path_collisions(self):
        for paths in (["out", "out/a"], ["out/a", "out"]):
            with self.assertRaisesRegex(ValueError, "output"):
                self.approve(dict(self.first, outputs=paths))

    def test_extensionless_checker(self):
        for name in ("verify", "verify.PY", "verify.py"):
            with self.assertRaisesRegex(ValueError, "verifier"):
                self.approve(dict(self.first, outputs=[name], check=[PYTHON, "-B", "./" + name]))


class Interrupted(ChatFixture):
    def test_clone_interruption(self):
        key = self.call("take", "one", self.begin())["attempt"]
        args = SimpleNamespace(batch=self.batch, action="send", coordinator="one", attempt=key, unit="A")

        def stop(*args):
            runner.clone(*args)
            raise KeyboardInterrupt()

        with store.database(self.state) as (db, root), store.lock(str(root)) as lock, \
                patch.object(chat, "clone", side_effect=stop), self.assertRaises(KeyboardInterrupt):
            chat.act(db, root, self.state, args, lock)
        first = self.call("status")["rounds"][0]["jobs"][0]
        self.assertIsNone(first["sent"])
        job = self.call("send", "one", key, "A")
        self.assertEqual(first["id"], job["job"])
        self.call("send", "one", key, "A", error="already dispatched")

    def test_durable_prefix(self):
        key = self.reviews("one", self.begin())
        self.commit_round("one")
        second = self.reviews("two", self.call("finish", "one", key)["ticket"])
        self.commit_round("two", final=True)
        args = SimpleNamespace(batch=self.batch, action="finish", coordinator="two", attempt=second)
        calls = []
        def stop(*args, **kw):
            if calls:
                raise KeyboardInterrupt()
            calls.append(runner.invoke(*args, **kw))
            return calls[0]

        with store.database(self.state) as (db, root), store.lock(str(root)) as lock:
            with patch.object(chat, "invoke", side_effect=stop), self.assertRaises(KeyboardInterrupt):
                chat.act(db, root, self.state, args, lock)
            a = store.status(db, self.batch)["attempts"][-1]
            self.assertEqual(calls, [0])
            self.assertIsNotNone(a["receipt"])
            self.assertIsNone(a["verifier"])
        prefix = a["receipt"]["checks"][0]
        self.assertEqual(self.call("recover")["action"], "continue checks")
        self.call("finish", "two", second, error="already claimed")
        log = self.state / prefix["log"]
        before = log.read_bytes()
        log.write_text("different")
        self.call("continue", "two", second, error="evidence")
        log.write_bytes(before)
        result = self.call("continue", "two", second)
        self.assertEqual(result["checks"][0], prefix)
        self.assertEqual(len(result["checks"]), 2)
        self.call("continue", "two", second, error="no active")

    def test_retry_clears_identity(self):
        key = self.reviews("one", self.begin())
        (self.root / "invalidate").touch()
        self.commit_round("one")
        self.call("finish", "one", key, error="combined check failed")
        (self.root / "invalidate").unlink()
        self.commit()
        args = SimpleNamespace(batch=self.batch, action="finish", coordinator="one", attempt=key)
        with store.database(self.state) as (db, root), store.lock(str(root)) as lock:
            with patch.object(chat, "invoke", side_effect=KeyboardInterrupt), self.assertRaises(KeyboardInterrupt):
                chat.act(db, root, self.state, args, lock)
            a = store.status(db, self.batch)["attempts"][0]
            self.assertEqual(a["status"], "checking")
            self.assertIsNone(a["verifier"])
            self.assertEqual(a["receipt"]["checks"], [])


class Schedule(ChatFixture):
    """Exercise the real chat CLI including the commit and recovery boundaries."""

    def setUp(self):
        super().setUp()
        self.path = self.folder / "budget.json"
        self.policy = dict(sessions=2, reserve=60,
                           tasks={SECOND: dict(priority=1, seconds=30, needs=[FIRST])})

    def configure(self, key, error=None):
        self.path.write_text(json.dumps(self.policy))
        return self.call("schedule", "one", key, self.path, error=error)

    def test_price_and_dependencies(self):
        # Expensive work can fall out. A cheap dependent cannot replace its prerequisite.
        tasks = dict(self.policy["tasks"])
        tasks.update(low=dict(priority=0, seconds=2, needs=[]),
                     high=dict(priority=100, seconds=2, needs=[SECOND]))
        for available, expected in [(31, SECOND), (30, SECOND), (29, "low"), (1, None)]:
            self.assertEqual(chat.schedule.choose(tasks, {FIRST}, available, 1)["next"], expected)
        self.assertEqual(chat.schedule.choose(tasks, {FIRST, SECOND}, 3, 1)["next"], "high")
        self.assertIsNone(chat.schedule.choose(tasks, {FIRST}, 100, 0)["next"])
        tasks["a"] = dict(tasks["low"])
        self.assertEqual(chat.schedule.choose(tasks, {FIRST}, 2, 1)["next"], "a")

    def test_defer_keeps_ledger_and_dependencies(self):
        k = self.reviews("one", self.begin())
        self.configure(k)
        self.call("defer", "one", k, FIRST, "claimed", error="untouched")
        self.call("defer", "one", k, SECOND, "pending data")
        self.call("defer", "one", k, SECOND, "again", error="untouched")
        obs = self.call("recover")
        self.assertIsNone(obs["forecast"]["next"])
        self.assertEqual(obs["forecast"]["excluded"], {SECOND: "pending data"})
        self.commit_round("one", final=True)
        self.assertIsNone(self.call("finish", "one", k)["ticket"])
        self.assertIn(SECOND, store.ledger(self.root))
        self.assertEqual(chat.schedule.choose(self.policy["tasks"], set(), 60, 1,
                                              {FIRST: "waiting"})["excluded"][SECOND], "dependency")

    def test_schedule_integrity(self):
        k = self.call("take", "one", self.begin())["attempt"]
        self.configure(k)
        with store.database(self.state) as (db, root):
            row = db.execute("SELECT detail FROM events WHERE event='schedule frozen'").fetchone()
            tampered = json.loads(row["detail"])
            tampered["data"] = tampered["data"].replace('"reserve":60', '"reserve":30')
            self.assertNotEqual(json.loads(row["detail"]), tampered)
            db.execute("UPDATE events SET detail=? WHERE event='schedule frozen'", (json.dumps(tampered),))
        self.call("recover", error="changed schedule")
        self.call("send", "one", k, "A", error="changed schedule")

    def test_verdict_stream(self):
        # Chat verifiers consume only stdout. Run a nonrecursive real case.
        cmd = [PYTHON, "-B", str(ROOT / "tools/harness/test_campaign.py"), "-v",
               "Protocol.test_trial_checks_survive_optimization"]
        run = subprocess.run(cmd, cwd=self.root, capture_output=True, text=True)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn("Ran 1 test ", run.stdout)
        self.assertEqual(run.stdout.splitlines()[-1], "OK")
        bad = subprocess.run([*cmd[:-1], "Protocol.missing"], cwd=self.root, capture_output=True, text=True)
        self.assertNotEqual(bad.returncode, 0)
        self.assertNotIn("OK", bad.stdout.splitlines())

    def test_session_budget_tracks_the_approved_pool(self):
        # Exercise a real freeze and recovery above the old eight-session ceiling.
        extra = [f"OCT-EXTRA-{i}" for i in range(3, 10)]
        with (self.root / "docs/todo.md").open("a") as out:
            for key in extra:
                out.write(f"| Check {key} | Open | Verify {key} | trial <!-- task: {key} --> |\n")
        self.plan["head"] = self.commit()
        with store.database(self.state) as (db, root):
            store.import_ledger(db, root)
            rows = {r["id"]: r for r in store.status(db)["inbox"]}
        tasks = self.plan["tasks"]
        for key in extra:
            self.policy["tasks"][key] = dict(priority=2, seconds=30, needs=[tasks[-1]["id"]])
            tasks.append(dict(tasks[0], id=key, digest=rows[key]["digest"],
                              reviews={u: f"docs/history/{key}/{u}.md" for u in ("A", "B")}))
        attempt = self.call("take", "one", self.begin())["attempt"]
        deadline = self.call("status")["deadline"]
        self.policy["sessions"] = len(tasks) + 1
        self.configure(attempt, error="integer")
        self.policy["sessions"] = len(tasks)
        frozen = self.configure(attempt)
        recovered = self.call("recover")
        self.assertEqual(recovered["schedule"], frozen["schedule"])
        self.assertEqual(recovered["deadline"], deadline)
        self.assertEqual(recovered["forecast"]["ready"], [SECOND])
        with store.database(self.state) as (db, _):
            row, plan = store.get_batch(db, self.batch)
            policy = chat.schedule.load(db, row)
            self.assertEqual(policy["sessions"], len(tasks))
            forecast = chat.schedule.forecast
            self.assertEqual(forecast(row, plan, policy, len(tasks) - 1)["next"], extra[-1])
            limited = dict(policy, sessions=len(tasks) - 1)
            self.assertIsNone(forecast(row, plan, limited, len(tasks) - 1)["next"])
            self.assertIsNone(forecast(row, plan, policy, len(tasks))["next"])

    def test_frozen_budget(self):
        k = self.call("take", "one", self.begin())["attempt"]
        args = self.policy["tasks"][SECOND]
        for field, bad in [("needs", [SECOND]), ("needs", ["fresh"]), ("seconds", 0),
                           ("priority", True), ("priority", 101), ("seconds", 0.5)]:
            old = args[field]
            args[field] = bad
            self.configure(k, error="dependency" if field == "needs" else "integer")
            args[field] = old
        for bad in (0, True, 1.5, len(self.plan["tasks"]) + 1):
            self.policy["sessions"] = bad
            self.configure(k, error="integer")
        self.policy["sessions"] = 2
        self.policy["tasks"]["other"] = {}
        self.configure(k, error="approved")
        del self.policy["tasks"]["other"]
        before = self.call("status")
        schedule = self.configure(k)
        self.configure(k, error="frozen")
        self.assertEqual(self.call("status"), before)
        self.assertEqual(self.call("recover")["schedule"], schedule["schedule"])

    def test_recover_does_not_dispatch(self):
        ticket = self.begin()
        k = self.call("take", "one", ticket)["attempt"]
        self.configure(k)
        self.assertEqual(self.call("recover")["attempt"], k)
        job = self.call("send", "one", k, "A")["job"]
        self.assertEqual(self.call("recover")["jobs"][job]["action"], "reconcile")
        self.call("attach", "one", k, "A", job, "client")
        observation = self.call("recover")
        self.assertEqual(observation["jobs"][job], {"client": "client", "action": "collect"})
        self.assertEqual(observation["coordinator"], "one")
        self.assertEqual(self.call("status")["rounds"][0]["attempt"], k)
        self.call("send", "one", k, "A", error="already dispatched")
        self.call("take", "two", ticket, error="spent")

    def test_no_transfer_on_reserve(self):
        k = self.reviews("one", self.begin())
        self.policy["tasks"][SECOND]["seconds"] = self.plan["seconds"]
        self.configure(k)
        self.assertIsNone(self.call("recover")["forecast"]["next"])
        self.commit_round("one")
        self.call("finish", "one", k, error="wrong outgoing")
        self.commit_round("one", final=True, review=False)
        self.assertIsNone(self.call("finish", "one", k)["ticket"])
        self.assertEqual(self.call("recover")["action"], "review")
        self.assertIn(SECOND, store.ledger(self.root))
        with store.database(self.state) as (db, _):
            tasks = {t["id"]: t["status"] for t in store.status(db, self.batch)["tasks"]}
            self.assertEqual(tasks, {FIRST: "verified", SECOND: "deferred"})

    def test_reordered_checks_and_single_launch(self):
        todo = self.root / "docs/todo.md"
        with todo.open("a") as out:
            out.write("| Third | Open | Independent witness | trial <!-- task: OCT-THIRD --> |\n")
        self.plan["head"] = self.commit()
        with store.database(self.state) as (db, root):
            store.import_ledger(db, root)
            third = next(i for i in store.status(db)["inbox"] if i["id"] == "OCT-THIRD")
        self.plan["tasks"].append(dict(self.plan["tasks"][0], id=third["id"], digest=third["digest"],
                                      reviews={u: f"docs/history/third/{u}.md" for u in ("A", "B")}))
        self.policy["tasks"][third["id"]] = dict(priority=10, seconds=20, needs=[])
        k = self.reviews("one", self.begin())
        self.configure(k)
        self.commit_round("one")
        result = self.call("finish", "one", k)
        self.assertEqual(result["next"], third["id"])
        ticket = result["ticket"]
        self.assertEqual(self.call("recover")["action"], "reserve launch")
        self.call("take", "two", ticket, error="launch")
        self.call("launch", "two", "wrong", error="spent")
        self.call("launch", "one", ticket, error="fresh coordinator session")
        self.call("launch", "two", ticket)
        self.call("launch", "two", ticket, error="reserved")
        self.assertEqual(self.call("recover")["action"], "reconcile launch")
        self.call("take", "other", ticket, error="launch")
        key = self.reviews("two", ticket)
        self.assertIsNone(self.call("recover")["forecast"]["next"])
        self.commit_round("two", final=True)
        end = self.call("finish", "two", key)
        self.assertIsNone(end["ticket"])
        self.assertEqual([r["task"] for r in end["checks"]], [FIRST, third["id"]])
        self.assertEqual(self.call("recover")["action"], "review")
        self.assertIn(SECOND, store.ledger(self.root))
        (self.state / result["checks"][0]["log"]).write_text("changed")
        self.call("recover", error="evidence")

    def test_cap_after_handoff(self):
        k = self.reviews("one", self.begin())
        self.configure(k)
        self.commit_round("one")
        result = self.call("finish", "one", k)
        ticket = result["ticket"]
        self.call("launch", "two", ticket)
        deadline = self.call("status")["deadline"]
        args = SimpleNamespace(action="take", batch=self.batch, ticket=ticket, coordinator="two")
        with store.database(self.state) as (db, root), patch("campaign_chat.time.time", return_value=deadline - 70):
            with self.assertRaisesRegex(ValueError, "reserve"):
                chat.act(db, root, self.state, args, None)
            self.assertEqual(len(store.status(db, self.batch)["attempts"]), 1)

    def test_unknown_exit_keeps_claim(self):
        k = self.reviews("one", self.begin())
        self.configure(k)
        self.commit_round("one")
        args = SimpleNamespace(action="finish", batch=self.batch, coordinator="one", attempt=k)
        def interrupted(*args, on_start, **kwargs):
            on_start(checks.process(os.getpid()))
            raise KeyboardInterrupt()
        with store.database(self.state) as (db, root), store.lock(str(root)) as lock, \
                patch.object(chat, "invoke", side_effect=interrupted):
            with self.assertRaises(KeyboardInterrupt):
                chat.act(db, root, self.state, args, lock)
        observation = self.call("recover")
        self.assertEqual((observation["attempt"], observation["action"]), (k, "reconcile verifier"))
        self.assertEqual(observation["verifier"]["pid"], os.getpid())
        self.assertEqual(observation["liveness"], "running")
        self.call("finish", "one", k, error="already claimed")


class Loop(ChatFixture):
    """Integrated coordinator controls on disposable repositories."""

    def test_three_rounds(self):
        todo = self.root / "docs/todo.md"
        with todo.open("a") as out:
            out.write("| End trial | Open | Check earlier rounds | trial <!-- task: OCT-END --> |\n")
        self.plan["head"] = self.commit()
        with store.database(self.state) as (db, root):
            store.import_ledger(db, root)
            last = next(i for i in store.status(db)["inbox"] if i["id"] == "OCT-END")
        self.plan["tasks"].append(dict(self.plan["tasks"][0], id=last["id"], digest=last["digest"],
                                      reviews={u: f"docs/history/end/{u}.md" for u in ("A", "B")}))
        expected = [FIRST, SECOND, last["id"]]
        for task in self.plan["tasks"]:
            task["check"] = [PYTHON, "-c", "from pathlib import Path; import sys; "
                             "sys.exit(1) if Path(sys.argv[1]).exists() else print('verified')", task["id"]]
        first = self.begin()
        ticket = first
        for i, owner in enumerate(("one", "two", "three")):
            if i:
                self.call("take", owner, first, error="spent")
            key = self.reviews(owner, ticket)
            if i == 2:
                (self.root / SECOND).touch()
            head = self.commit_round(owner, final=i == 2)
            if i == 2:
                self.call("finish", owner, key, error="combined check failed " + SECOND)
                self.assertIsNone(self.call("status")["rounds"][-1]["result"])
                (self.root / SECOND).unlink()
                head = self.commit()
            result = self.call("finish", owner, key)
            self.assertEqual(result["head"], head)
            self.assertEqual([c["task"] for c in result["checks"]], expected[:i + 1])
            for c in result["checks"]:
                self.assertEqual(c["exit"], 0)
                self.assertEqual((self.state / c["log"]).read_bytes(), b"verified\n")
                self.assertEqual(c["hash"], digest(b"verified\n"))
            ticket = result["ticket"]
        self.assertIsNone(ticket)
        self.assertIsNone(result["next"])
        self.call("take", "four", first, error="no active")
        self.assertEqual(self.call("status")["status"], "review")
        with store.database(self.state) as (db, root):
            s = store.status(db, self.batch)
            self.assertEqual([a["status"] for a in s["attempts"]], ["verified"] * 3)
            self.assertEqual(sum(e["event"] == "writer released" for e in s["events"]), 3)
            with self.assertRaisesRegex(ValueError, "never publishes"):
                publication.publish(db, root, self.state, SimpleNamespace(batch=self.batch))

    def test_claim_and_monitor(self):
        ticket = self.begin()
        base = [ROOT / "tools/agent", "campaign", "--state", self.state, "chat"]

        def race(action, *args):
            def run(_):
                return subprocess.run([*base, action, self.batch, "one", *args],
                                      capture_output=True, text=True, cwd=self.root)
            with ThreadPoolExecutor(max_workers=2) as pool:
                a, b = sorted(pool.map(run, range(2)), key=lambda p: p.returncode)
            self.assertEqual((a.returncode, b.returncode), (0, 1))
            self.assertRegex(b.stderr, "busy|spent|already dispatched")
            return json.loads(a.stdout)

        key = race("take", ticket)["attempt"]
        job = race("send", key, "A")
        before = self.call("status")
        # Lose only the reader after one complete observation. A missing client
        # means the launch is unresolved and cannot be repeated.
        code = ("import subprocess,sys,time; "
                "print(subprocess.check_output(sys.argv[1:]).decode().replace('\\n',' '),flush=True); "
                "time.sleep(30)")
        with subprocess.Popen([PYTHON, "-c", code, *base, "status", self.batch],
                              stdout=subprocess.PIPE, text=True, cwd=self.root) as monitor:
            try:
                self.assertEqual(json.loads(monitor.stdout.readline()), before)
            finally:
                monitor.terminate()
                monitor.wait(timeout=5)
        self.assertEqual(monitor.returncode, -15)
        self.assertEqual(self.call("status"), before)
        self.call("send", "one", key, "A", error="already dispatched")
        self.call("attach", "one", key, "A", "old", "client", error="stale")
        self.call("attach", "one", key, "A", job["job"], "client")
        self.call("attach", "one", key, "A", job["job"], "other", error="duplicate")
        self.assertEqual(self.call("status")["rounds"][0]["jobs"][0]["client"], "client")

    def test_limits_and_eligibility(self):
        original = self.plan["tasks"]
        self.plan["tasks"] = []
        self.begin(error="empty")
        self.plan["tasks"] = [dict(original[0], id="missing")]
        self.begin(error="no eligible")
        self.plan["tasks"] = original
        todo = self.root / "docs/todo.md"
        text = todo.read_text()
        todo.write_text(text.replace("Trace exits | Open", "Trace exits | Blocked"))
        self.plan["head"] = self.commit()
        self.begin(error="blocked")
        todo.write_text(text)
        self.plan["head"] = self.commit()
        ticket = self.begin()
        with store.database(self.state) as (db, root):
            _, approved = store.get_batch(db, self.batch)
            self.assertEqual((approved["retries"], approved["no_progress"]), (1, 2))
            deadline = self.call("status")["deadline"]
            args = SimpleNamespace(action="take", batch=self.batch, ticket=ticket, coordinator="one")
            with patch("campaign_chat.time.time", return_value=deadline), self.assertRaisesRegex(ValueError, "limit"):
                chat.act(db, root, self.state, args, None)
            self.assertFalse(store.status(db, self.batch)["attempts"])
        key = self.reviews("one", ticket)
        (self.root / "invalidate").touch()
        self.commit_round("one")
        for count in (1, 2):
            self.call("finish", "one", key, error="combined check failed " + FIRST)
            self.assertEqual(self.call("status")["failures"], count)
        self.call("finish", "one", key, error="limit reached")
        self.assertEqual(len(self.call("status")["rounds"]), 1)

    def test_identity_roles(self):
        k = self.reviews("one", self.begin())
        self.commit_round("one")
        ticket = self.call("finish", "one", k)["ticket"]
        self.call("take", "oneA", ticket, error="identity")
        k = self.call("take", "two", ticket)["attempt"]
        j = self.call("send", "two", k, "A")
        self.call("attach", "two", k, "A", j["job"], "one", error="identity")
        self.call("attach", "two", k, "A", j["job"], "fresh")

    def test_duplicate_fields(self):
        plan = self.folder / "plan.json"
        plan.write_text('{"seconds":1,' + json.dumps(self.plan)[1:])
        self.call("start", plan, error="duplicate")
        plan.write_text(json.dumps(self.plan).replace('"A":', '"A":"docs/history/other.md","A":', 1))
        self.call("start", plan, error="duplicate")
        with store.database(self.state) as (db, _):
            self.assertFalse(store.status(db)["batches"])

    def test_report_reservations(self):
        a = self.plan["tasks"][0]["reviews"]
        a["B"] = a["A"] + "/inner.md"
        self.begin(error="conflicting")
        a["A"], a["B"] = a["B"], a["A"]
        self.begin(error="conflicting")

    def test_distinct_units(self):
        a = self.plan["tasks"][0]["reviews"]
        a[" A"] = a.pop("B")
        self.begin(error="unit")

    def test_reused_closeout(self):
        self.closeout("old", SECOND)
        ticket = self.begin()
        self.call("take", "old", ticket, error="session")
        self.assertIsNone(self.call("status")["rounds"][0]["attempt"])
        self.call("take", "new", ticket)

    def test_other_item(self):
        k = self.reviews("one", self.begin())
        self.closeout("one", SECOND)
        self.commit_round("one", review=False)
        self.call("finish", "one", k, error="closeout")

    def test_wrong_root(self):
        p = self.root / "docs/HANDOFF.md"
        p.write_text(p.read_text().replace("approved,", "awaiting approval,"))
        with patch("routes.read", return_value="**Status: approved, fixture.**"):
            self.assertEqual(session.status(self.root)["handoff"], "awaiting approval")
            with self.assertRaisesRegex(ValueError, "startup approval"):
                self.closeout("one", FIRST)
        self.assertIsNone(session.snapshot(self.root))

    def test_ambiguous_handoff(self):
        p = self.root / "docs/HANDOFF.md"
        p.write_text(p.read_text() + "**Status: awaiting approval, fixture.**\n")
        self.plan["head"] = self.commit()
        self.begin(error="handoff")

    def test_report_type(self):
        k = self.reviews("one", self.begin())
        p = self.root / self.plan["tasks"][0]["reviews"]["A"]
        data = p.read_text()
        p.unlink()
        p.symlink_to(data)
        self.commit_round("one")
        self.call("finish", "one", k, error="changed review")

    def test_retained_logs(self):
        k = self.reviews("one", self.begin())
        self.commit_round("one")
        r = self.call("finish", "one", k)
        log = self.state / r["checks"][0]["log"]
        saved = log.read_bytes()
        log.write_text("missing\n")
        self.call("take", "two", r["ticket"], error="evidence")
        log.write_bytes(saved)
        self.call("take", "two", r["ticket"])

    def test_combined_logs(self):
        # Model a later verifier tidying another check's output in the same run.
        self.plan["tasks"][1]["check"] = [
            PYTHON, "-c", "from pathlib import Path; import sys; "
            "[p.write_text('changed') for p in Path(sys.argv[1]).glob('*.txt') if p.stat().st_size]; "
            "print('verified')", str(self.state)]
        key = self.reviews("one", self.begin())
        self.commit_round("one")
        key = self.reviews("two", self.call("finish", "one", key)["ticket"])
        self.commit_round("two", final=True)
        self.call("finish", "two", key, error="evidence")
        self.assertIsNone(self.call("status")["rounds"][-1]["result"])

    def test_ledger_transition(self):
        k = self.reviews("one", self.begin())
        self.commit_round("one", close=False)
        self.call("finish", "one", k, error="still in ledger")
        todo = self.root / "docs/todo.md"
        todo.write_text(todo.read_text().replace("Verify the handoff | Open", "Verify the handoff | Blocked"))
        self.commit_round("one", review=False)
        self.call("finish", "one", k, error="blocked")
        self.assertEqual(len(self.call("status")["rounds"]), 1)

    def test_expired_dispatch(self):
        k = self.call("take", "one", self.begin())["attempt"]
        deadline = self.call("status")["deadline"]
        clock = SimpleNamespace(time=lambda: deadline - 1)

        def slow_clone(*args):
            runner.clone(*args)
            clock.time = lambda: deadline

        args = SimpleNamespace(action="send", batch=self.batch, coordinator="one", attempt=k, unit="A")
        with store.database(self.state) as (db, root), store.lock(str(root)) as lock:
            with patch.object(chat, "clone", slow_clone), patch.object(chat, "time", clock):
                with self.assertRaisesRegex(ValueError, "expired"):
                    chat.act(db, root, self.state, args, lock)
        self.assertIsNone(self.call("status")["rounds"][0]["jobs"][0]["sent"])

    def test_stale_source(self):
        k = self.reviews("one", self.begin())
        self.commit_round("one")
        with store.database(self.state) as (db, _):
            db.execute("UPDATE inbox SET stale=1 WHERE id=?", (FIRST,))
        self.call("finish", "one", k, error="stale source")
        self.assertIsNone(self.call("status")["rounds"][0]["result"])

    def test_future_report(self):
        k = self.reviews("one", self.begin())
        future = self.root / self.plan["tasks"][1]["reviews"]["A"]
        future.parent.mkdir(parents=True)
        future.write_text("occupied\n")
        self.commit_round("one")
        self.call("finish", "one", k, error="conflicting")

    def test_redirected_handoff(self):
        handoff = self.root / "docs/HANDOFF.md"
        target = handoff.with_name("prior.md")
        handoff.rename(target)
        handoff.symlink_to(target.name)
        with self.assertRaisesRegex(ValueError, "redirected"):
            self.closeout("one", FIRST)
        self.assertIsNone(session.snapshot(self.root))

    def test_pending_session(self):
        session.begin("pending", dict(blocked=False, routes=[], topics=[], item=None), self.root)
        ticket = self.begin()
        self.call("take", "one", ticket, error="pending")
        self.assertIsNone(self.call("status")["rounds"][0]["attempt"])
        session.review(dict(no_change="fixture"), "pending", self.root)
        self.call("take", "one", ticket)

    def test_lost_verdict(self):
        k = self.reviews("one", self.begin())
        self.commit_round("one")
        args = SimpleNamespace(action="finish", batch=self.batch, coordinator="one", attempt=k)

        def lose_reply(*args, on_start, **kwargs):
            on_start(checks.process(os.getpid()))
            raise InterruptedError("no exit status")

        with store.database(self.state) as (db, root), store.lock(str(root)) as lock:
            with patch.object(chat, "invoke", side_effect=lose_reply) as invoke:
                with self.assertRaises(InterruptedError):
                    chat.act(db, root, self.state, args, lock)
                attempt, = store.status(db, self.batch)["attempts"]
                self.assertEqual(attempt["status"], "checking")
                with self.assertRaisesRegex(ValueError, "already claimed"):
                    chat.act(db, root, self.state, args, lock)
                self.assertEqual(invoke.call_count, 1)

    def test_interrupted_check(self):
        k = self.reviews("one", self.begin())
        self.commit_round("one")
        args = SimpleNamespace(action="finish", batch=self.batch, coordinator="one", attempt=k)
        with store.database(self.state) as (db, root), store.lock(str(root)) as lock:
            with patch.object(chat, "invoke", side_effect=[KeyboardInterrupt, ValueError("relaunched")]) as invoke:
                with self.assertRaises(KeyboardInterrupt):
                    chat.act(db, root, self.state, args, lock)
                with self.assertRaisesRegex(ValueError, "already claimed"):
                    chat.act(db, root, self.state, args, lock)
                self.assertEqual(invoke.call_count, 1)
            self.assertEqual(store.status(db, self.batch)["attempts"][0]["status"], "checking")


if __name__ == "__main__":
    class CampaignRunner(unittest.TextTestRunner):
        """Emit the actual unittest transcript on the verifier's verdict stream."""

        def __init__(self, **options):
            super().__init__(stream=sys.stdout, **options)

    unittest.main(testRunner=CampaignRunner)
