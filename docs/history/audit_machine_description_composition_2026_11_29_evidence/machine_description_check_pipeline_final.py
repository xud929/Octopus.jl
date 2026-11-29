import datetime
import json
import subprocess
from pathlib import Path

outdir = Path("result/machine_description_composition_2026_11_29")
stages = [
    ("targeted_suite_3", ["julia", "--project=.", "--threads=4", "-e", 'using Pkg; Pkg.test(test_args=["only=machine_composition"], julia_args=["--threads=4"])']),
    ("metadata_backend_2", ["julia", "--project=.", "--threads=4", "/tmp/machine_description_validation.jl"]),
    ("legacy_followup", ["python3", "/tmp/run_machine_description_followup_legacy.py"]),
    ("example_script", ["julia", "--project=.", "--threads=4", "examples/machine_description.jl"]),
    ("weak_strong_script", ["julia", "--project=.", "--threads=4", "examples/weak_strong_machine_description.jl"]),
    ("final_benchmark", ["julia", "--project=.", "--threads=4", "profiling/benchmark_machine_description.jl", "final"]),
]
records = []
def save():
    (outdir / "check_pipeline_final.json").write_text(json.dumps(records, indent=2))
for name, command in stages:
    record = dict(name=name, command=command, started=datetime.datetime.now(datetime.timezone.utc).isoformat())
    records.append(record)
    save()
    print("START", name, record["started"], flush=True)
    with (outdir / (name + ".log")).open("w") as output:
        result = subprocess.run(command, stdout=output, stderr=subprocess.STDOUT)
    record.update(exit_code=result.returncode, finished=datetime.datetime.now(datetime.timezone.utc).isoformat())
    save()
    print("FINISH", name, record["exit_code"], record["finished"], flush=True)
    if result.returncode:
        raise SystemExit(result.returncode)
