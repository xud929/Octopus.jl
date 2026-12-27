"""Run the two API captures on both backends from a fresh source snapshot."""
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, "validation")
import turn_value_preservation as tv

dest = Path(sys.argv[1]).resolve()
dest.mkdir()


def replay(pair):
    name, backend = pair
    output = dest / name / backend
    output.mkdir(parents=True)
    driver = "validation/" + tv.INSTRUMENTS["api"][0]
    cmd = ["julia", "--startup-file=no", "--project=.", "--threads=4", driver, f"out={output}/api"]
    cmd += [f"{k}={v}" for k, v in tv.settings("api", backend).items()]
    env = dict(os.environ, JULIA_DEPOT_PATH=f"{dest.parent}/depot-{name}-{backend}:{Path.home()}/.julia:")
    print(*cmd, flush=True)
    with (output/"api.log").open("x") as log:
        subprocess.run(cmd, env=env, stdout=log, stderr=subprocess.STDOUT, check=True)


with ThreadPoolExecutor(max_workers=4) as pool:
    list(pool.map(replay, [(p, b) for p in tv.PASSES for b in tv.BACKENDS]))
