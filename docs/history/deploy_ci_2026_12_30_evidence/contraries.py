"""Run from the repository root at the recorded revision. No GitHub requests or source edits."""
import io
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path("tools/harness").resolve()))
import delivery_ci
from test_campaign import DeliveryCI

source = Path(delivery_ci.__file__).read_text()
for name, old, new in (
    ("attempt", 'and job["run_attempt"] == attempt', ""),
    ("age", 'timestamp(job["started_at"]) < start', "False"),
    ("required step", 'and hits[0]["conclusion"] == "success"', ""),
    ("MPI", "passed=mpi_counts(log, titles)", "passed=[22] * len(titles)"),
    ("join", 'details["join"] = accounting(join_log, sha, n, files, [details[k] for k in keys])',
     'details["join"] = {"files": len(files)}'),
    ("log reread", "digest(path.read_bytes()) == checksum", "True"),
    ("receipt", 'path.name == f"{i:06}-{digest(data)}.json"', "True"),
):
    if source.count(old) != 1:
        raise RuntimeError("control no longer applies: " + name)
    changed = source.replace(old, new)
    exec(compile(changed, "control-" + name, "exec"), vars(delivery_ci))
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(DeliveryCI)
    result = unittest.TextTestRunner(stream=io.StringIO()).run(suite)
    if result.errors or not result.failures:
        raise RuntimeError("ineffective control: " + name)
    print(name, len(result.failures), "assertion failures,", len(result.errors), "errors")
