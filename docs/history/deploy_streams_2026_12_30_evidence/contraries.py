"""Mutate a valid measurement. Demand the specific rejection before the digest check."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import tomllib

here = Path(__file__).resolve().parent
text = (here / "witness.toml").read_text()
record = tomllib.loads(text)
run = record["runs"][0]
trials = run["traced"]
memory = run["primary"]["memory"]["data"]


def replace(section, index, key, value, original=text):
    # Replace a single scalar or numeric vector in the indicated TOML table.
    parts = original.split(section)
    parts[index], n = re.subn(rf"(?m)^( *){re.escape(key)} = .+$",
                              lambda m: m[1] + key + " = " + json.dumps(value),
                              parts[index], count=1)
    changed = section.join(parts)
    if n != 1 or tomllib.loads(changed) == record:
        sys.exit("ineffective control " + key)
    return changed


def check(path, reason=None):
    result = subprocess.run([sys.executable, "-B", str(here / "verify.py"), str(path)],
                            capture_output=True, text=True)
    if reason is None:
        expected = (0, "OCT-DEPLOY-STREAMS verified\n", "")
    else:
        expected = (1, "", f"witness rejected: {reason}\n")
    if (result.returncode, result.stdout, result.stderr) != expected:
        sys.exit(f"wrong result for {path.name}: {result!r}")
    print(path.name, result.returncode, (result.stderr or result.stdout).strip())


with tempfile.TemporaryDirectory() as folder:
    def exercise(name, reason, *args):
        path = Path(folder) / (name + ".toml")
        path.write_text(replace(*args))
        check(path, reason)

    check(here / "witness.toml")
    exercise("repeat", "trial assignments", "[runs.traced]", 1, "ids", trials["ids"][:1]*2)
    exercise("receipt", "trial receipt", "[[runs.traced.receipts]]", 2, "rng_id", trials["ids"][0])
    exercise("reuse", "consumed trial draw", "[[runs.traced.samples]]", 9, "u", trials["samples"][0]["u"])
    exercise("table", "bound histogram value", "[[runs.traced.tables]]", 2, "nux", trials["tables"][0]["nux"])
    exercise("rotation", "tracked rotation", "[[runs.traced.tables]]", 2, "final_x", trials["tables"][0]["final_x"])
    exercise("storage", "storage receipt", "[[runs.primary.memory.receipts]]", 2, "storage", "file")
    mismatch = "file/live/saved payload mismatch"
    exercise("continued", mismatch, "[[runs.primary.memory.data.windows]]", 2,
             "values", memory["windows"][0]["values"])
    exercise("saved", mismatch, "[runs.primary.saved.snapshot]", 1, "px", memory["snapshot"]["px"][:-1])
    exercise("file", mismatch, "[runs.mirror.file.data.bpm]", 1, "x", memory["bpm"]["x"][::-1])
    # Giving all three readers the same bad payload defeats equality alone.
    for label, reason, name, key, value in (
        ("shared", "keyed phase", "windows", "values", memory["windows"][0]["values"]),
        ("dropped", "observer coverage", "snapshot", "turn", []),
    ):
        changed = text
        for prefix in ("mirror.file.data", "primary.memory.data", "primary.saved"):
            tag = f"[runs.{prefix}.{name}]"
            if name == "windows":
                changed = replace(f"[{tag}]", 2, "fields", [.1+v for v in value], changed)
                changed = replace(f"[{tag}]", 2, key, value, changed)
            else:
                changed = replace(tag, 1, key, value, changed)
        path = Path(folder) / (label + ".toml")
        path.write_text(changed)
        check(path, reason)
    exercise("counter", "counter coverage", "[[runs]]", 2, "start", 0)
    exercise("source", "changed source Project.toml", "[sources]", 1, '"Project.toml"', "0"*64)

# No executable argument here. Malformed requests must fail before the
# launcher looks for Julia. This is only a fixture, outside the queue.
request = dict(version=1, task_id="57.8", inputs={}, prior=[], outputs=["fresh.toml"], head="0"*40)
env = dict(os.environ, CUDA_VISIBLE_DEVICES="", JULIA_NUM_THREADS="4")
for key, value in (("task_id", "wrong"), ("prior", ["prior"]), ("outputs", []), ("head", "0"*40)):
    reply = subprocess.run([sys.executable, "-B", str(here / "worker.py")], env=env,
                           input=json.dumps({**request, key: value}), text=True, capture_output=True)
    reason = ("worker checkout changed" if key == "head" else
              "expected one standalone CPU 57.8 request with four threads and one output")
    if (reply.returncode, reply.stdout, reply.stderr) != (1, "", reason + "\n"):
        sys.exit(f"wrong refusal for {key}: {reply!r}")
    print("worker", key, reply.returncode, reason)
