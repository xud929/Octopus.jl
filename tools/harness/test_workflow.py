"""Run with python3 -B tools/harness/test_workflow.py -v. No network, GPU or client needed."""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from contextlib import closing
from pathlib import Path
from unittest.mock import patch

import checks
import graph
import library
import reconcile
import routes
import session
from catalog import BASE, ROOT, digest, git, headings, inspect, markdown, read, tracked

EVIDENCE = ROOT / "docs/history/cuda_device_2026_12_29_evidence"


def checkout(root):
    git("init", "-q", root=root)
    git("config", "user.name", "Fixture", root=root)
    git("config", "user.email", "test@example.invalid", root=root)
    (root / "src").mkdir()
    (root / "src/Octopus.jl").write_text("module Octopus end\n")
    (root / "test").mkdir()
    (root / "test/suite_minutes.tsv").write_text("sample.jl\t1\t1\n")
    (root / ".gitignore").write_text(read(".gitignore"))
    git("add", ".", root=root)
    git("commit", "-qm", "isolated test fixture", root=root)


# Reduced shape of the 6f677d4c successful run. Values are synthetic.
LOG = """=== PARALLEL GATE: 1 suite files, at most 1 workers at a time, lane=full ===
    CUDA arm: 2 scripts, 1 at a time
    CUDA arm wall time: 2.0 s for 2 scripts (1 at a time)
=== PARALLEL GATE SUMMARY: 1 workers, at most 1 at a time, wall 1 min ===
  sample.jl ok 1.0 min 2 0 0 7 0 0 1
  testset units expected: 2; exactly-once violations: 0
Parallel gate: every worker ran its file to the end under this process's settings, and every testset ran exactly once | 7 7 0.1s
     Testing Octopus tests passed
"""


def receipt(root, log=LOG):
    out = root / "result"
    out.mkdir(exist_ok=True)
    path = out / "full.receipt"
    path.with_suffix(".log").write_text(log)
    tree = git("rev-parse", "HEAD^{tree}", root=root)
    path.write_text(
        f"full lane, four threads, parallel=1\ntree {tree}\nexit 0\n"
        f"{digest(log)}  full.log\ntree after {tree}\nworktree equals index\n"
    )
    return path


class Records(unittest.TestCase):
    def test_historical_compiler_reader(self):
        for name, status in [("cold-calls", 1), ("cold-calls-retry", 0)]:
            tsv = EVIDENCE / (name + ".tsv")
            self.assertEqual(tsv.with_suffix(".run").read_text().splitlines()[-1], "exit 0")
            old = subprocess.run(
                [sys.executable, "-I", "-B", EVIDENCE / "calls.py", name], text=True, capture_output=True
            )
            self.assertEqual(old.returncode, status)
            if status:
                self.assertIn("AssertionError", old.stderr)
                with self.assertRaisesRegex(ValueError, "cases"):
                    checks.evidence(tsv, "28")
            else:
                self.assertEqual(checks.evidence(tsv, "28"), len(old.stdout.splitlines()) - 1)

    def test_wrong_provenance(self):
        with self.assertRaisesRegex(ValueError, "cleanliness"):
            checks.evidence(EVIDENCE / "surveyB.tsv", "survey")
        self.assertIn("src/ MODIFIED", (EVIDENCE / "provenance-local.tsv").read_text().splitlines()[0])
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            checkout(root)
            self.assertEqual(checks.source(root), "clean")
            file = root / "src/Octopus.jl"
            file.write_text(file.read_text() + "# change\n")
            self.assertEqual(checks.source(root), "modified")
            git("add", "src", root=root)
            self.assertEqual(checks.source(root), "modified")
            export = root / "result"
            shutil.copytree(root / "src", export / "src")
            self.assertEqual(checks.source(export), "unknown")

    def test_checkout_and_receipts(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            checkout(root)
            path = receipt(root)
            self.assertEqual(checks.gate(path, root, gpu=True)["broken"], 1)
            path.with_suffix(".log").write_text(LOG + "!")
            with self.assertRaisesRegex(ValueError, "digest"):
                checks.gate(path, root)
            for bad in [
                LOG.split("=== PARALLEL GATE SUMMARY")[0],
                LOG.replace("Parallel gate:", "Stop:"),
                LOG.replace("sample.jl", "other.jl"),
                LOG.replace(" 2 0 0 ", " 1 1 0 "),
                LOG.replace("7 7 0.1s", "6 7 0.1s"),
                "  shard 1/6\n" + LOG,
                "  keep_going=true\n" + LOG,
                LOG + "=== ONLY ===\n",
                LOG.replace("full", "fast"),
            ]:
                with self.subTest(case=bad[:40]), self.assertRaises(ValueError):
                    checks.gate(receipt(root, bad), root)
            no_device = LOG.replace("CUDA arm: 2 scripts,", "NO CUDA DEVICE:")
            self.assertFalse(checks.gate(receipt(root, no_device), root)["cuda"])
            with self.assertRaisesRegex(ValueError, "CUDA arm"):
                checks.gate(path, root, gpu=True)
            receipt(root)
            file = root / "src/Octopus.jl"
            git("update-index", "--assume-unchanged", "src/Octopus.jl", root=root)
            file.write_text("# changed\n")
            self.assertNotEqual(checks.source(root), "clean")
            with self.assertRaises(ValueError):
                checks.gate(path, root)
            git("update-index", "--no-assume-unchanged", "src/Octopus.jl", root=root)
            for change in (None, ["add", "src"], ["commit", "-qm", "change"]):
                if change:
                    git(*change, root=root)
                with self.assertRaisesRegex(ValueError, "checkout"):
                    checks.gate(path, root)

    def test_declarations_and_item_coverage(self):
        # The migration fingerprint describes the queues at delivery. A
        # verified closure moves an item out of the live queue, preserving
        # its key and title in the audit's ledger archive.
        docs = markdown("a6cbcc27374bb31d9129bb94425fca54e1f86838")
        items = reconcile.check_ledger(docs)
        self.assertEqual(sum(items["destinations"].values()), items["items"])
        current = markdown()
        routes.check_keys(current["docs/todo.md"])
        closed = []
        for path, report in current.items():
            if path.startswith("docs/history/") and "## Ledger archive\n" in report:
                section = report.split("## Ledger archive\n")[1].split("\n## ")[0]
                if "| Item | State | " in section:
                    closed.extend(routes.ledger(section))
        self.assertTrue(closed and all(state == "Closed" for _, _, state, _ in closed))
        for page in ("todo", "decisions", "deferred"):
            path = f"docs/{page}.md"
            expected = [(key, title, state) for key, title, state, _ in routes.ledger(docs[path])]
            actual = [(key, title, state) for key, title, state, _ in routes.ledger(current[path])]
            if page == "todo":
                actual.extend((key, title, "Open") for key, title, _, _ in closed)
            self.assertCountEqual(expected, actual)
        for key in {l.split("\t")[1] for l in read("tools/harness/protected.tsv").splitlines()}:
            with self.assertRaisesRegex(ValueError, "rounding title"):
                routes.check_keys(current["docs/todo.md"].replace(key, key + "!"))
        for item in ("56.3", "65", "69", "73", "81"):
            self.assertTrue(routes.prepare(["Understand"], [], item)["blocked"])
        with self.assertRaises(ValueError):
            reconcile.check_ledger(
                {
                    k: v.replace("[50.1]", "[X]").replace("[50.5]", "[50.1]").replace("[X]", "[50.5]")
                    for k, v in docs.items()
                }
            )
        docs["docs/todo.md"] = docs["docs/todo.md"].replace("[50.7]", "[50.9]")
        with self.assertRaisesRegex(ValueError, "unmatched"):
            reconcile.check_ledger(docs)

    def test_routes(self):
        for label in routes.tasks():
            plan = routes.prepare([label], [], None)
            self.assertIn("docs/experiences/decisions.md", plan["topics"])
            self.assertEqual(plan["routes"][0]["task"], label)
        with self.assertRaisesRegex(ValueError, "ambiguous"):
            routes.prepare(["modify"], [], None)
        with patch("routes.handoff", return_value="awaiting approval"):
            self.assertTrue(routes.prepare(["Benchmark"], [], "47")["blocked"])

    def test_evidence_and_legacy(self):
        docs = markdown()
        original = git("show", BASE + ":docs/experiences.md", binary=True).decode()
        mapped = reconcile.check_lessons(docs, original)
        path = mapped["L0014"]
        text = docs[path]
        docs[path] = text.replace("L0014", "L0062")
        with self.assertRaises(ValueError):
            reconcile.check_lessons(docs, original)
        docs[path] = text.replace("audit_cuda_device_", "missing_")
        self.assertTrue(inspect(docs, tracked())[1])
        with self.assertRaisesRegex(ValueError, "lost evidence"):
            reconcile.check_lessons(docs, original)

    def test_argument_controls(self):
        def inject(subject, edit):
            return patch(
                "graph.read", side_effect=lambda p: edit(read(p)) if p.endswith(subject) else read(p)
            )

        with inject("gaussian.toml", lambda s: s.replace("contradicts =", "dropped =")):
            with self.assertRaisesRegex(ValueError, "contrary"):
                graph.pilot()
        with inject(
            "first-boundary-W-cuda.tsv",
            lambda s: re.sub(r"^W/round/cross/mixed/Float64\tstandard\tisolated.*", "", s, flags=re.M),
        ):
            with self.assertRaisesRegex(ValueError, "round control"):
                graph.pilot()
        with inject("strong_beam_track.jl", lambda s: s + "# changed"):
            self.assertIn("kernel", graph.pilot().nodes["run:first-start-weak-cuda"]["review"])
        g = graph.pilot(environment="changed")
        self.assertIn("environment", g.nodes["run:first-start-weak-cuda"]["review"])
        self.assertTrue(any("+22.29%" in v["title"] for v in g.nodes.values()))
        with self.subTest("quadrature"), inject("gaussian_quadrature.jl", lambda s: s + "# changed"):
            self.assertTrue(graph.pilot().nodes["run:first-start-weak-cuda"]["review"])
        with self.subTest("variant"), inject(
            "gaussian.toml", lambda s: s.replace("call_boundary.py", "missing.py")
        ):
            with self.assertRaises(ValueError):
                graph.pilot()

    def test_rebuild(self):
        with tempfile.TemporaryDirectory() as directory:
            outputs = []
            for _ in range(2):
                with closing(library.index(Path(directory), True)) as db:
                    found = library.results(db, "GaussianStrongBeamSpec")
                    self.assertTrue(found)
                    for path in sorted(f for f in tracked() if f.startswith("docs/experiences/")):
                        for _, level, title, slug in headings(read(path)):
                            if level >= 2:
                                self.assertIn((path, slug, title), library.results(db, title))
                                self.assertIn(
                                    (path, slug, title),
                                    library.results(db, "docs/experiences.md#" + slug),
                                )
                    self.assertIn("L1887", next(library.describe(db, "L1843"))["review"][0])
                    for title in (
                        "L5571",
                        "docs/experiences.md#a-check-must-be-able-to-fail",
                        "A launcher's merged stdout is not a data channel, and a pin built on it lies",
                    ):
                        self.assertTrue(library.results(db, title), title)
                    hit = library.walk(db, "GaussianStrongBeamSpec")
                    self.assertTrue(
                        {
                            "requires",
                            "checkedBy",
                            "hasRun",
                            "declaresMethod",
                            "mapsTo",
                            "listedBy",
                            "testedBy",
                            "derivedFrom",
                            "contradictedBy",
                            "supportedBy",
                        }
                        <= {r[1] for r in hit}
                    )
                    outputs.append((hit, found, graph.pilot().export()))
            self.assertEqual(outputs[0], outputs[1])
            self.assertTrue(json.loads(outputs[0][-1])["@graph"])
            with self.assertRaisesRegex(ValueError, "private"):
                library.check_public(outputs[0][-1] + "synthetic-marker", ["synthetic-marker"])
            with self.assertRaisesRegex(ValueError, "private"):
                library.check_public("source: local/" + "synthetic.md")

    def test_direct_query(self):
        import sqlite3

        with closing(sqlite3.connect(":memory:")) as db:
            library.build(db, graph.pilot(), {}, [])
            for term, phrase in [
                ("check:evaluator", "Evaluator and continuation"),
                ("rejected compact call", "regression remains open"),
            ]:
                with self.subTest(term=term):
                    self.assertTrue(any(phrase in v[3] for v in library.walk(db, term)))


class Clients(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = root = Path(tmp.name)
        for file in tracked():
            if (
                file.startswith("tools/")
                or file
                in (
                    "AGENTS.md",
                    "CLAUDE.md",
                    "docs/experiences.md",
                    "docs/todo.md",
                    "docs/decisions.md",
                    "docs/deferred.md",
                )
                or file.startswith(("docs/experiences/", "docs/guides/"))
            ):
                (root / file).parent.mkdir(exist_ok=True, parents=True)
                shutil.copy2(ROOT / file, root / file)
        (root / "docs/HANDOFF.md").write_text("# Fixture\n\n**Status: approved, fixture.**\n")
        checkout(root)

    def call(self, *args, client="", code=0, stdin=""):
        cmd = ["tools/client", client] if client else ["tools/agent"]
        r = subprocess.run(cmd + list(args), cwd=self.root, capture_output=True, text=True, input=stdin)
        self.assertEqual(r.returncode, code, (r.stdout[-200:], r.stderr))
        return json.loads(r.stdout) if r.stdout else r.stderr

    def test_startup_prompts(self):
        path = "docs/guides/todo_prioritization.md"
        handoff = self.root / "docs/HANDOFF.md"
        approved = handoff.read_text()
        for status, code in (("awaiting approval", 2), ("approved", 0)):
            handoff.write_text(approved.replace("Status: approved", "Status: " + status))
            for prompt, guide in (("Start the handoff", "session_handoff.md"),
                                  ("Start the TODO closure loop", "campaign.md")):
                with self.subTest(status=status, prompt=prompt):
                    args = ("--begin", "blocked") if code == 2 else ()
                    plans = [self.call("prepare", prompt, *args, client=c, code=code)
                             for c in ("", "codex", "claude")]
                    self.assertEqual(plans[0], plans[1])
                    self.assertEqual(plans[0], plans[2])
                    self.assertEqual(bool(plans[0]["blocked"]), code == 2)
                    route, = plans[0]["routes"]
                    self.assertEqual(route["task"], prompt)
                    self.assertEqual(route["guide"], f"`{guide}`")
                    if prompt == "Start the TODO closure loop":
                        self.assertIn(path, route["first"])
                        self.assertEqual(route["required_guides"], {path: read(path)})
                    else:
                        self.assertNotIn(path, json.dumps(plans[0]))
                    self.assertFalse(session.location(self.root).exists())

    def test_required_guide_follows_the_task_table(self):
        # An ordinary handoff remains usable if the backlog guide is unavailable.
        guide = self.root / "docs/guides/todo_prioritization.md"
        prompt = "Start the TODO closure loop"
        guide.write_text("   ")
        self.assertIn("empty", self.call("prepare", prompt, "--begin", "empty", code=1))
        guide.unlink()
        self.assertIn("missing", self.call("prepare", prompt, "--begin", "missing", code=1))
        self.assertFalse(self.call("prepare", "Start the handoff")["blocked"])
        self.assertFalse(session.location(self.root).exists())
        # The routing table owns the path and the guide owns its contents.
        other = "docs/guides/campaign.md"
        entry = self.root / "AGENTS.md"
        entry.write_text(entry.read_text().replace(str(guide.relative_to(self.root)), other))
        plan = self.call("prepare", prompt, "Start or end", client="claude")
        self.assertEqual(plan["routes"][0]["required_guides"], {other: read(other)})
        self.assertNotIn("required_guides", plan["routes"][1])

    def test_claude_imports_shared_instructions(self):
        self.assertEqual(read("CLAUDE.md").strip(), "@AGENTS.md")

    def test_rejected_observation(self):
        self.call("observe", str(os.getpid()), code=1)
        self.assertFalse(self.call("status")["pending"])

    def test_route_change(self):
        self.call("prepare", "Benchmark", "--begin", "example")
        a = self.root / "AGENTS.md"
        a.write_text(a.read_text().replace("Benchmark, profile", "Measure, profile"))
        self.assertTrue(self.call("SessionStart", client="codex")["pending"])

    def test_old_receipt(self):
        self.call("prepare", "Benchmark", "--begin", "example")
        path = receipt(self.root)
        with subprocess.Popen(["sleep", "15"]) as child:
            try:
                self.call("observe", str(child.pid), "--receipt", str(path), code=1)
            finally:
                child.terminate()

    def test_bound_receipt(self):
        self.call("prepare", "Benchmark", "--begin", "observe")
        path = receipt(self.root)
        with subprocess.Popen(["sleep", "20"]) as child:
            try:
                line = subprocess.check_output(
                    ["tools/agent", "identity", str(child.pid)], cwd=self.root, text=True
                )
                body = path.read_text()
                path.write_text(line.replace('"pid":', '"pid":-1,"pid":') + body)
                self.call("observe", str(child.pid), "--receipt", str(path), code=1)
                path.write_text(line + body)
                (check,) = self.call("observe", str(child.pid), "--receipt", str(path))["checks"]
                self.assertEqual(check["gate"], "unverified")
            finally:
                child.terminate()
        self.assertEqual(self.call("resume")["checks"][0]["gate"]["units"], 2)
        receipt(self.root)
        self.assertIn("unverified", self.call("resume")["checks"][0]["gate"])

    def test_privacy(self):
        # Operate on a public-only checkout first, then introduce an ignored
        # private note with its own topic, body and link to a public ID.
        root = self.root
        marker = "synthetic-" + os.urandom(10).hex()
        self.assertFalse((root / "local").exists())
        before = self.call("prepare", "Benchmark")
        self.assertEqual(git("check-ignore", "local/probe", root=root), "local/probe")
        private = root / "local"
        private.mkdir()
        (private / (marker + ".md")).write_text(f"# {marker}\n\n{marker} [link](../docs/todo.md) L0014")
        git("add", ".", root=root)
        self.assertFalse(git("diff", "--cached", "--name-only", root=root))
        self.assertEqual(before, self.call("prepare", "Benchmark"))
        self.assertNotIn(marker, json.dumps(self.call("status")))
        self.assertNotIn(marker, read("docs/HANDOFF.md"))
        with patch.dict(os.environ, OCTOPUS_AGENT_CANARY=marker):
            data = graph.pilot().export()
            self.assertEqual(library.check_public(data), data)
            injected = json.loads(data)
            injected["@graph"][0]["title"] = marker
            with self.assertRaisesRegex(ValueError, "private"):
                library.check_public(json.dumps(injected))
        git("add", "-f", "local", root=root)
        self.assertIn("private", self.call("tasks", code=1))

    def test_clean_public_copy(self):
        # Same public index and export with no private folder and with a
        # private topic, path, body and backlink. Retain the disposable
        # checkout's own handoff regardless of the source session's status.
        handoff = self.root / "docs/HANDOFF.md"
        for name in tracked():
            dest = self.root / name
            if dest == handoff:
                continue
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / name, dest)
        git("add", "-f", ".", root=self.root)
        self.assertFalse((self.root / "local").exists())
        fixture = handoff.read_text()
        handoff.write_text(fixture.replace("Status: approved", "Status: awaiting approval"))
        self.assertIn("startup approval pending", self.call("index", code=1))
        self.assertFalse((session.location(self.root) / "library.sqlite").exists())
        handoff.write_text(fixture)
        clean = self.call("index")
        export = self.call("export")
        marker = "fixture" + os.urandom(10).hex()
        (self.root / "local").mkdir()
        (self.root / "local" / (marker + ".md")).write_text(
            f"# {marker}\n{marker} [note](../docs/todo.md)"
        )
        with patch.dict(os.environ, OCTOPUS_AGENT_CANARY=marker):
            self.assertEqual(self.call("index"), clean)
            self.assertEqual(self.call("export"), export)
            self.assertIn("no matches", self.call("find", marker, code=1))
            self.assertNotIn(marker, json.dumps(self.call("doctor")))
            self.assertNotIn(
                marker.encode(), (session.location(self.root) / "library.sqlite").read_bytes()
            )
            file = self.root / graph.PILOT
            file.write_text(file.read_text().replace("Rejected compact", marker + " compact"))
            self.assertIn("private material", self.call("export", code=1))

    def test_interrupted_review(self):
        runs = [
            self.call("prepare", "Benchmark", "--topic", "gaussian", client=c)
            for c in ("", "codex", "claude")
        ]
        self.assertEqual(runs[0], runs[1])
        self.assertEqual(runs[1], runs[2])
        self.assertFalse(session.location(self.root).exists())
        self.assertTrue(self.call("prepare", "Understand", "--item", "69", code=2)["blocked"])
        self.call("prepare", "Benchmark", "--begin", "example")
        self.call("closeout", "--answers", "-", stdin="{}", code=1)
        with subprocess.Popen(
            ["tools/client", "codex", "closeout"],
            cwd=self.root,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
        ) as review:
            self.assertTrue(review.stdout.read(1))
            review.kill()
            review.communicate()
        self.assertTrue(self.call("SessionStart", client="claude")["pending"])
        self.call("prepare", "Benchmark", "--begin", "second", code=1)
        self.assertTrue(self.call("Stop", client="claude")["pending"])
        answers = dict(
            miss="Missing rows",
            cause="Exit only",
            change="Count fixtures",
            verify="Reject four of 28",
            route="check",
            target="compiler reader",
        )
        reviews = [
            self.call("closeout", "--answers", "-", stdin=json.dumps(answers), client=c)
            for c in ("claude", "", "codex")
        ]
        self.assertEqual(reviews, [reviews[0]] * 3)
        self.assertFalse(reviews[0]["accepted"])
        self.call("closeout", "--no-change", "conflicting reason", code=1)
        self.assertFalse(self.call("resume")["pending"])
        self.call("prepare", "Benchmark", "--begin", "second")
        self.call("closeout", "--no-change", "The case reader already caught the omission.")
        self.assertFalse(self.call("status")["pending"])
        self.assertFalse(git("status", "--porcelain", root=self.root))

    def test_process(self):
        self.call("prepare", "Benchmark", "--begin", "example")
        with subprocess.Popen(["sleep", "30"], start_new_session=True) as child:
            try:
                for c in ("codex", "claude"):
                    info = self.call("observe", str(child.pid), client=c)["checks"]
                    self.assertEqual(len(info), 1)
                    self.assertEqual(info[0]["liveness"], "running")
                process = info[0]["process"]
                self.assertEqual(checks.liveness(dict(process, start=-1)), "PID reused")
                self.assertEqual(checks.liveness(dict(process, namespace="elsewhere")), "unknown")
            finally:
                child.terminate()
        (check,) = self.call("resume")["checks"]
        self.assertEqual(check["liveness"], "exited")
        self.assertEqual(check["gate"], "unverified")


if __name__ == "__main__":
    unittest.main()
