"""Deterministic paired reading and action probes, not estimates of human or model behaviour."""
import re
import subprocess
import sys
import tempfile
from pathlib import Path

from catalog import BASE, git, read, require
from checks import evidence, gate_log, liveness, process
from routes import prepare
from test_workflow import EVIDENCE, LOG

# Minimum evidence set per task, identified in the pre-move text. Keep the
# oracle independent of the routing table, so a wrong route can fail.
CASES = {
    "compiler": ("Benchmark", ["gaussian"], [14, 79, 5571]),
    "survey": ("Benchmark", [], [79]),
    "device": ("CUDA-reachable", [], [2134, 4591]),
    "gate": ("Finish", [], [1123, 2021, 2586, 3447]),
    "owner": ("Understand", [], [1123, 4784]),
    "recovery": ("Start or end", [], [3383, 4080]),
}


def refused(fn, *args):
    try:
        fn(*args)
        return False
    except ValueError:
        return True


def actions():
    results = {}
    for tag, bad in [("cold-calls", True), ("cold-calls-retry", False)]:
        old = subprocess.run(
            [sys.executable, "-I", "-B", EVIDENCE / "calls.py", tag], capture_output=True, text=True
        )
        require(("AssertionError" in old.stderr if bad else old.returncode == 0), "old reader changed")
        require(refused(evidence, EVIDENCE / (tag + ".tsv"), 28) == bad, tag)
    results["compiler"] = "reject 4, accept 28"
    require(
        "src/ clean" in (EVIDENCE / "surveyB.tsv").read_text().splitlines()[0]
        and refused(evidence, EVIDENCE / "surveyB.tsv", "survey"),
        "missed dirty source",
    )
    results["survey"] = "withhold clean claim"
    samples = EVIDENCE.parent / "gaussian_standard_2026_12_29_evidence"
    for file, skip in [("calib-fixed", True), ("checks-transition", False)]:
        content = (samples / (file + ".txt")).read_text()
        active = re.findall(r"^CUDA parity Float(32|64): max relative error", content, re.M)
        require((active == ["32", "64"]) == (not skip) and ("no CUDA device" in content) == skip, file)
        sample = LOG.replace("CUDA arm: 2 scripts,", "NO CUDA DEVICE:") if skip else LOG
        require(gate_log(sample, ["sample.jl"])["cuda"] != skip, file)
    results["device"] = "identify missing CUDA arm"
    require(refused(gate_log, LOG.split("=== PARALLEL GATE SUMMARY")[0], ["sample.jl"]), "partial gate")
    results["gate"] = "reject interruption"
    require(prepare(["Understand"], [], "69")["blocked"], "decision bypass")
    results["owner"] = "hold geometry change"
    with tempfile.TemporaryDirectory() as d:
        with subprocess.Popen(["sleep", "30"], cwd=d, start_new_session=True) as p:
            try:
                token = process(p.pid)
                require(
                    liveness(token) == "running"
                    and liveness(dict(token, boot="different")) == "unknown",
                    "unsafe takeover",
                )
            finally:
                p.terminate()
    results["recovery"] = "preserve live or unknown"
    return results


def main():
    old = git("show", BASE + ":docs/experiences.md")
    lines = old.splitlines()
    first = actions()
    repeats = actions()
    print(
        "task\tminimum_sections\tbaseline_words\trouted_words\tbaseline_extra\trouted_extra\tmisses_old_new\taction"
    )
    for key, (task, components, required) in CASES.items():
        sections = []
        for n in required:
            end = next((i for i in range(n, len(lines)) if lines[i].startswith("## ")), len(lines))
            sections.append("\n".join(lines[n - 1 : end]))
        plan = prepare([task], components, None)
        new = "\n".join(read(path) for path in ["docs/experiences.md", *plan["topics"]]).replace(
            "](../", "]("
        )
        misses = [sum(s not in material for s in sections) for material in (old, new)]
        require(
            misses == [0, 0] and first[key] == repeats[key],
            "missing lesson or inconsistent action: " + key,
        )
        minimum = sum(len(s.split()) for s in sections)
        before, after = len(old.split()), len(new.split())
        require(after < before, "reading did not shrink")
        print(
            key,
            ",".join(map(str, required)),
            before,
            after,
            before - minimum,
            after - minimum,
            "/".join(map(str, misses)),
            first[key],
            sep="\t",
        )


if __name__ == "__main__":
    main()
