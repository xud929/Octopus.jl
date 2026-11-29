import os
import re
import subprocess
from pathlib import Path

source = Path("test/suite/legacy.jl").read_text()
titles = re.findall(r'^@testset "([^"\n]+)" begin', source, re.M)
extras = {
    "BeamLine composes, addresses and tracks",
    "Every walker over the line agrees on what a container is",
    "Line placements refuse structural overrides at assignment, and the keyword form copies its placements (fix batch 3, F-131, F-132, F-138)",
    "find_entries by friendly type, the design note's mutation recipe, and the in-line hook refusal (fix batch 3, F-240)",
}
selected = [t for t in titles if t.startswith("Machine description") or t in extras]
assert len(selected) >= 45
print("SELECTED", len(selected), "machine-description and neighbour testsets", flush=True)
raise SystemExit(subprocess.call(["julia", "--project=.", "--threads=4", "test/run_extracted_testsets.jl", *selected]))
