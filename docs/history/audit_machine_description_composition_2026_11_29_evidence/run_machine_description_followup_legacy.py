import os
import re
import subprocess
from pathlib import Path

import time
pause = Path("/tmp/octopus_mdc_before_legacy.pause")
if pause.exists():
    print("PAUSED: waiting for the root codec check before starting Julia", flush=True)
while pause.exists():
    time.sleep(1)

source = Path("test/suite/legacy.jl").read_text()
titles = re.findall(r'^@testset "([^"\n]+)" begin', source, re.M)
extras = {
    "BeamLine composes, addresses and tracks",
    "Every walker over the line agrees on what a container is",
    "Line placements refuse structural overrides at assignment, and the keyword form copies its placements (fix batch 3, F-131, F-132, F-138)",
    "find_entries by friendly type, the design note's mutation recipe, and the in-line hook refusal (fix batch 3, F-240)",
}
wanted = (
    "BeamLine composes", "Every walker over the line", "Line placements refuse structural",
    "find_entries by friendly type", "Machine description: read_lattice",
    "Machine description: a Lattice wraps", "Machine description: a one-lattice machine",
    "Machine description: StrongStrongTask takes", "Machine description: the snapshot round-trips",
    "Machine description: every registered element kind round-trips",
    "Machine description: the run artifact embeds", "Machine description: with_overrides",
    "Machine description: the derived lattice's snapshot",
    "Reference ramp: the snapshot carries",
)
selected = [t for t in titles if any(t.startswith(prefix) for prefix in wanted)]
assert len(selected) >= 12
print("SELECTED", len(selected), "machine-description and neighbour testsets", flush=True)
raise SystemExit(subprocess.call(["julia", "--project=.", "--threads=4", "test/run_extracted_testsets.jl", *selected]))
