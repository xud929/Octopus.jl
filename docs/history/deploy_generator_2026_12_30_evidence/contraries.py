"""Run the actual 71.8 CLI on changed traces, checking the failing field."""
import subprocess
import sys
import tempfile
import tomllib
from pathlib import Path

HERE = Path(__file__).resolve().parent
COMMAND = [sys.executable, "-B", str(HERE / "verify.py")]
TRACE = (HERE / "after.toml").read_text(encoding="utf-8")


def invoke(path):
    return subprocess.run(COMMAND + [str(path)], capture_output=True, text=True, check=False)


def reject(name, sample, reason):
    tomllib.loads(sample)
    with tempfile.TemporaryDirectory() as directory:
        path = Path(directory) / "contrary.toml"
        path.write_text(sample, encoding="utf-8")
        result = invoke(path)
    if result.returncode != 1 or result.stdout or reason not in result.stderr:
        raise RuntimeError(f"{name} produced {result!r}")
    print(name, result.stderr.strip())


def change(name, old, new, field):
    if old not in TRACE:
        raise ValueError(f"missing control target for {name}")
    reject(name, TRACE.replace(old, new, 1), field)


if __name__ == "__main__":
    control = invoke(HERE / "after.toml")
    if (control.returncode, control.stdout, control.stderr) != (0, "71.8 verified\n", ""):
        raise RuntimeError(control)
    print(control.stdout.strip())
    # Swap in all eight original runs but keep the repaired metadata.
    old = (HERE / "before.toml").read_text(encoding="utf-8")
    reject("unfixed", TRACE.split("[[runs]]", 1)[0] + "[[runs]]" +
           old.split("[[runs]]", 1)[1].split("[sources]")[0] +
           "[sources]" + TRACE.split("[sources]")[1], "after.runs[0].initial.copy.declared")
    change("wrong refusal", "generator steps already belongs to another task",
           "generator steps runs in order", ".verdict")
    change("reset cursor", "cursor = 3", "cursor = 0", ".copy.cursor")
    change("false receipt", "observed = []", "observed = [[1, 3, 2, 0, 0, 2]]", ".observed")
    change("extra owner", "owns = false", "owns = true", ".copy.owns")
    change("shared state", "separate = true", "separate = false", ".separate")
    change("stale plan", "replaced = [true]", "replaced = [false]", ".replaced")
    change("foreign key", "key_matches = true", "key_matches = false", ".key_matches")
    change("reset", "state = 3", "state = 0", ".copy.state")
    change("torn ring", "ring = [0.0009765625,", "ring = [0.0,", ".copy.ring")
    change("copy moved", "phase = [[0.0, 0.005859375,", "phase = [[0.0, 0.0,", ".copy.phase")
    change("wrong gain", "0.0400390625,", "0.02734375,", ".live.phase")
    change("wrong lag", "0.0400390625, 0.0, 0.0146484375,", "0.0400390625, 0.0, 0.01,", ".live.phase")
    change("ownership lost", "original_claim = true", "original_claim = false", ".original_claim")
    change("wrong order", "actor_is_copy = false", "actor_is_copy = true", ".actor_is_copy")
    change("wrong buffer", "[1, 0, 3, 2, 2, 2]", "[1, 0, 3, 2, 0, 3]", ".entrance.observed")
    change("missing beam", "[true, true]\n    separate", "[true]\n    separate", ".replaced")
    reject("truncated grid", TRACE.rsplit("[[runs]]", 1)[0] + "[sources]" +
           TRACE.split("[sources]")[1], "after.runs has 7 entries")
    change("source mismatch", '"src/tasks/turn_buffer.jl" = "', '"src/tasks/turn_buffer.jl" = "0', ".sources.")
