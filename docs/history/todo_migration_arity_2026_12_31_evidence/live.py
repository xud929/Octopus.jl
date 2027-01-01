"""Run at the project root on the fresh preservation directories in the audit."""
from pathlib import Path
import json
import subprocess
import sys
import tomllib

root = Path.cwd()
sys.path.insert(0, str(root / "validation"))
from turn_value_preservation import api_record, require, sha

work = Path(sys.argv[1])
driver = "validation/api_migration_preservation.jl"
original = "eb0e37933b591d3ae5454bb2ebe621e98db4e24239e3a69fae89aebbe9f5c602"


def inspect(case, stage, backend, route):
    folder = work / f"{stage}-{route}-{backend}-{case}"
    env = tomllib.loads((folder / "environment_rank0.toml").read_text())
    config = env["config"]
    require(dict(case=case, route=route, backend=backend, precision="64", mode="numerics",
                 n="257", turns="3", repeats="2").items() <= config.items(), folder)
    require(Path(config["out"]).resolve() == folder.resolve()
            and Path(env["project"]).resolve() == root / "Project.toml"
            and Path(env["source"]).resolve() == root / "src/Octopus.jl", folder)
    require(env["manifest_sha256"] == sha(root / "Manifest.toml")
            and env["driver_sha256"] == (original if stage == "before" else sha(root / driver)), folder)
    require(env["threads"] == 4 and env["rank"] == 0 and env["ranks"] == 1, folder)
    require((env["cuda"] and env["device"] != "inactive") if backend == "cuda"
            else (env["device"] == "inactive" and config["threads"] == "4"), folder)
    print(folder.name, env["julia"], env["device"], env["driver_sha256"])
    for mode in ("bare", "artifact"):
        path = folder / f"{case}_Float64_{mode}_rank0.toml"
        r = tomllib.loads(path.read_text())
        require(r.get("route") == "attached" if route == "attached" else "route" not in r, path)
        api_record(path, r, backend, config)
        require(all(c["digests"] == r["final_hashes"] for c in r["controls"]), path)
        if backend == "cpu":
            p = r["policy_control"]
            require(p["final_digests"] == r["final_hashes"] and p["next_turn"] == r["turns"]
                    and [m["workers"] for m in p["moved"]] == [4] and p["moved"][0]["receipts"] > 0, path)
            print(mode, "moved", p["moved"][0]["receipts"])
        else:
            launches = [e["values"]["threads"] for e in r["receipts"]
                        if e["consumer"] in ("cuda_fused_launch", "cuda_weak_strong_launch",
                                             "cuda_strong_strong_launch")]
            require(set(launches) == {128}, path)
            print(mode, "launches", len(launches), "threads", launches[0])
        require(len(r["losses"]) == len(r["final_hashes"]), path)
        print("  lost   ", *(loss["dead"] for loss in r["losses"]))
        print("  initial", *r["initial_hashes"])
        print("  final  ", *r["final_hashes"])
    return folder


def compare(left, right):
    cmd = [sys.executable, "-B", "validation/api_migration_compare.py", left, right]
    report = json.loads(subprocess.check_output(cmd))
    require(report["status"] == report["configuration_status"] == "exact"
            and report["records_compared"] == 2 and report["compiled_absent_on_both"] == 0
            and all(c["exact"] for c in report["cases"]), (left, right))
    print(left.name, right.name, report["status"], report["records_compared"])


for case in ("ws_derived", "GaussianPoissonSolver"):
    before = inspect(case, "before", "cpu", "attached")
    attached = inspect(case, "after", "cpu", "attached")
    compare(before, attached)
    compare(attached, inspect(case, "after", "cpu", "explicit"))
    compare(inspect(case, "after", "cuda", "attached"), inspect(case, "after", "cuda", "explicit"))
