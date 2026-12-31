"""Verify the public projection of the six completed rounds against the Git history."""
from hashlib import sha256
import json
from pathlib import Path
import re
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]


def require(ok, why):
    if not ok:
        raise ValueError(why)


def git(*argv):
    return subprocess.check_output(["git", "--no-optional-locks", *argv], cwd=ROOT)


def verify(document):
    expected = json.loads((HERE.parent / "deploy_plan_2026_12_30_evidence/budget.json").read_text())
    rounds = document["rounds"]
    require(len(rounds) == expected["sessions"], "missing round")
    require(set(expected["tasks"]) == {r["task"] for r in rounds[1:]}, "wrong task pool")
    keys, jobs, attempts, threads = [], set(), set(), set()
    end, tip = 1798674569, git("rev-parse", "7ad26e31707fff4198cbc51fcab06505c208715f").decode().strip()
    require(document["deadline"] <= end + 6*3600, "excess time")
    count, overlap = 0, []
    for n, r in enumerate(rounds, 1):
        key = r["task"]
        require(r["base"] == tip and r["head"] != tip and
                git("merge-base", tip, r["head"]).decode().strip() == tip, "wrong base")
        if n > 1:
            require(end < r["reserved"] < r["claimed"] and r["thread_sha256"] not in threads, "bad launch")
            threads.add(r["thread_sha256"])
            require(set(expected["tasks"][key]["needs"]) <= set(keys), "unmet dependency")
        require(key not in keys and r["attempt"] not in attempts, "reused task or attempt")
        require(end < r["claimed"] < r["released"] < document["deadline"] - expected["reserve"],
                "out of order or over budget")
        tip, end = r["head"], r["released"]
        attempts.add(r["attempt"])
        keys.append(key)
        require(len(r["jobs"]) == 2, "missing reviewer")
        for job in r["jobs"]:
            reported = git("show", tip + ":" + job["report"])
            require(reported == (ROOT / job["report"]).read_bytes() and
                    sha256(reported).hexdigest() == job["sha256"], "changed report")
            require(job["assignment"] not in jobs and job["assignment"] in reported.decode().splitlines(),
                    "duplicate or missing assignment")
            jobs.add(job["assignment"])
            times = [int(t) for t in re.findall(r"\b\d{10}\b", reported.decode().splitlines()[4])]
            require(times == job["work"] and r["claimed"] <= times[0] < times[1] <= end, "wrong interval")
        seconds = min(t["work"][1] for t in r["jobs"]) - max(t["work"][0] for t in r["jobs"])
        require(seconds > 0, "serial reviews")
        overlap.append(seconds)
        require([c["task"] for c in r["checks"]] == keys, "incomplete combined check")
        for i, c in enumerate(r["checks"]):
            text = c["stdout"]
            require(c["exit"] == 0 and sha256(text.encode()).hexdigest() == c["sha256"], "failed or changed log")
            if i < 2:
                names = re.findall(r"^(test_\w+) .+ \.\.\. ok$", text, re.M)
                total, = re.findall(r"^Ran (\d+) tests in ", text, re.M)
                require(text.splitlines()[-1] == "OK" and len(set(names)) == len(names) == int(total) > 0,
                        "missing unittest verdict")
            else:
                require(text.splitlines() == [keys[i] + " verified"], "wrong verifier")
            count += 1
    failure = document["failed"]
    first = rounds[0]
    require(failure["attempt"] == first["attempt"] and failure["task"] == first["task"] and
            first["claimed"] < failure["time"] < first["released"] and failure["exit"] == 0 and
            failure["sha256"] == sha256(b"").hexdigest(), "lost failed receipt")
    return dict(rounds=len(keys), launches=len(threads), assignments=len(jobs), logs=count, overlap_s=overlap)


def verify_restored(folder, document):
    """Compare the restored queue and retained logs without opening them for writes."""
    import sqlite3
    from contextlib import closing
    db_file = folder.resolve(strict=True) / "restored.sqlite"
    with closing(sqlite3.connect(db_file.as_uri() + "?mode=ro", uri=True)) as db:
        batch, = db.execute("SELECT id,digest,status FROM batches").fetchall()
        require(batch == (document["batch"], document["digest"], "review"), "wrong queue")
        for r in document["rounds"]:
            receipt, = db.execute("SELECT receipt FROM attempts WHERE id=? AND task=? AND status='verified'",
                                  (r["attempt"], r["task"])).fetchone()
            result = json.loads(receipt)
            require(result["head"] == r["head"], "different revision")
            for check, expected in zip(result["checks"], r["checks"], strict=True):
                require(Path(check["log"]).name == check["log"], "expected a sibling log")
                data = (folder / check["log"]).read_bytes()
                require(sha256(data).hexdigest() == check["hash"] == expected["sha256"]
                        and check["exit"] == expected["exit"] and check["task"] == expected["task"],
                        "different restored check")
        failure, = db.execute("SELECT detail FROM events WHERE event='chat check failed'").fetchone()
        check, = json.loads(failure)["results"]
        require(check["hash"] == document["failed"]["sha256"] and
                Path(check["log"]).name == check["log"] and (folder / check["log"]).read_bytes() == b"",
                "failed evidence missing")
    print("Restored checks verified")


if __name__ == "__main__":
    if len(sys.argv) > 2:
        sys.exit("usage: verify.py [private-restored-directory]")
    doc = json.loads((HERE / "rounds.json").read_text())
    print(json.dumps(verify(doc)))
    if len(sys.argv) == 2:
        verify_restored(Path(sys.argv[1]), doc)
