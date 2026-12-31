"""Collect the derived and explicit scale CPU runs. See the audit for the frozen revisions and commands.

python3 -B capture.py WORK > records.json
Retain complete parsed TOMLs, replacing absolute paths with basenames. Verify
coordinate bytes before recording hashes. Large binary products stay local.
"""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tomllib

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "validation"))
import api_migration_compare as api

DRIVER = "validation/api_migration_preservation.jl"
REVISIONS = ("272301ee", "d03cafae", "362b5f27", "live")
SOURCES = ("Project.toml", "Manifest.toml", DRIVER, "src/tasks/Tasks.jl",
           "src/tasks/BeamObservers.jl", "src/tasks/RunArtifact.jl")
NAMES = {f"ws_derived_Float{bits}_{mode}_rank0.toml" for bits in (32, 64)
         for mode in ("bare", "artifact")}


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def capture(folder, project, names=NAMES):
    env_file = folder / "environment_rank0.toml"
    env = tomllib.loads(env_file.read_text())
    require(Path(env["project"]).resolve() == (project / "Project.toml").resolve()
            and Path(env["source"]).resolve() == (project / "src/Octopus.jl").resolve()
            and Path(env["config"]["out"]).resolve() == folder.resolve(),
            "wrong source or output")
    require(env["driver_sha256"] == digest(project / DRIVER)
            and env["manifest_sha256"] == digest(project / "Manifest.toml"), "driver or manifest")
    for key in ("source", "project"):
        env[key] = Path(env[key]).name
    env["config"]["out"] = folder.name
    records = api.records(folder)
    require(set(records) == names, "incomplete or extra records")
    raw = {env_file.name: digest(env_file)}
    rows = {}
    for name, (path, row) in sorted(records.items()):
        raw[name] = digest(path)
        for stage in ("initial", "final"):
            binary = folder / f"{path.stem}_{stage}_1.bin"
            raw[binary.name] = digest(binary)
            require([raw[binary.name]] == row[stage + "_hashes"], "coordinate digest")
            arrays = api.arrays(binary, row["precision"])
            require(len(arrays) == 6 and all(len(v) == int(env["config"]["n"]) for v in arrays),
                    "coordinate shape")
        compiled = folder / f"{path.stem}_compiled.txt"
        require(compiled.stat().st_size > 0, "empty compiled projection")
        raw[compiled.name] = digest(compiled)
        for receipt in row["receipts"]:
            values = receipt["values"]
            if "artifact" in values and values["artifact"] != "nothing":
                artifact = Path(values["artifact"])
                require(artifact.resolve() == (folder / (path.stem + ".h5")).resolve(), "wrong artifact")
                values["artifact"] = artifact.name
        rows[name] = row
    return dict(environment=env, records=rows, raw=raw,
                sources={p: digest(project / p) for p in SOURCES})


EXPLICIT = {name.replace("ws_derived", "ws_explicit") for name in NAMES if "Float64" in name}


def collect(work):
    runs = {}
    for key in REVISIONS:
        project = ROOT if key == "live" else work / key
        row = capture(work / ("run-" + key), project)
        if key != "362b5f27":
            extra = capture(work / ("explicit-" + key), project, EXPLICIT)
            require(row["sources"] == extra.pop("sources"), "different source for explicit scale")
            row["explicit"] = extra
        if key == "live":
            row["repeat"] = capture(work / "run-repeat", project)
        rev = "b60760fa" if key == "live" else key
        row["revision"] = subprocess.check_output(["git", "rev-parse", rev], text=True).strip()
        for path, checksum in row["sources"].items():
            source = subprocess.check_output(["git", "show", f"{row['revision']}:{path}"])
            require(api.sha256(source) == checksum, path)
        runs[key] = row
    return runs


if __name__ == "__main__":
    print(json.dumps(collect(Path(sys.argv[1])), sort_keys=True, allow_nan=False, indent=1))
