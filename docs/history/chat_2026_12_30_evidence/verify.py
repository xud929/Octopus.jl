"""Check the published subset of the three live coordinator receipts, offline."""
import csv
from hashlib import sha256
from pathlib import Path
import re
import subprocess

folder = Path(__file__).resolve().parent
root = folder.parents[2]


def require(ok, why):
    if not ok:
        raise ValueError(why)


def git(*args):
    return subprocess.check_output(["git", "--no-optional-locks", *args], cwd=root)


def verify():
    with (folder / "verified.tsv").open() as source:
        rows = iter(csv.reader(source, delimiter="\t"))
        require(next(rows)[0] == "batch", "missing batch")
        tasks, jobs, attempts, logs, reports = [], set(), set(), set(), set()
        last = None
        for n in range(1, 4):
            kind, number, task, attempt, base, result, more = next(rows)
            require((kind, int(number), int(more)) == ("round", n, int(n < 3)), "wrong successor")
            require(task not in tasks and attempt not in attempts and (last is None or last == base),
                    "duplicate or detached round")
            require(git("rev-parse", result + "^").decode().strip() == base, "wrong parent")
            tasks.append(task)
            attempts.add(attempt)
            last = result
            for _ in range(2):
                kind, unit, job, checksum = next(rows)
                require(kind == "job" and job not in jobs, "duplicate job")
                path, = folder.parent.glob(f"audit_chat_*_2026_12_30_unit_reports/{unit}_report.md")
                data = git("show", result + ":" + str(path.relative_to(root)))
                require(path not in reports and data == path.read_bytes() and sha256(data).hexdigest() == checksum
                        and job in data.decode().splitlines(), "changed report")
                jobs.add(job)
                reports.add(path)
            for expected in tasks:
                kind, number, key, count, code, checksum = next(rows)
                require((kind, int(number), key, code) == ("check", n, expected, "0"), "wrong check")
                log = folder / f"round{n}_{key.lower()}.txt"
                data = log.read_bytes()
                summary, = re.findall(rb"^Ran (\d+) tests? in ", data, re.M)
                names = re.findall(rb"^(test_\w+) .+ \.\.\. ok$", data, re.M)
                require(sha256(data).hexdigest() == checksum and data.splitlines()[-1] == b"OK"
                        and len(set(names)) == len(names) == int(count) == int(summary) > 0, "bad check log")
                logs.add(log)
        timestamp = 0
        for task in tasks:
            for action in ("claimed", "writer released"):
                kind, event, key, stamp = next(rows)
                require((kind, event, key) == ("event", action, task) and float(stamp) > timestamp,
                        "writer events missing or out of order")
                timestamp = float(stamp)
        require(next(rows, None) is None and logs == set(folder.glob("round*.txt")), "unexpected evidence")
    print(f"{len(tasks)} rounds, {len(jobs)} assignments, {len(logs)} check logs, ordered writer releases")


if __name__ == "__main__":
    verify()
