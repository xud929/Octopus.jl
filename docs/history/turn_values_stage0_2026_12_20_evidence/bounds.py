"""Compare the two initial beam and fixture captures. See the stage 0 record for commands."""
import sys
from pathlib import Path
import numpy as np

root = Path(sys.argv[1])
arms = (root / "auto", root / "yes")
for typ in ("Float32", "Float64"):
    before, after, rf = [], [], []
    for folder in arms:
        def coords(path):
            return np.fromfile(path, dtype=typ.lower()).reshape(6, 129)

        x = coords(folder / f"initial.{typ}.bin")
        y = coords(folder / "fixtures" / f"rf.{typ}.bin")
        assert x[:4].tobytes() == y[:4].tobytes()
        before.append(x)
        after.append(y)
        rf.append([line for line in (folder / "fixtures/fixtures.tsv").read_text().splitlines()
                   if line.startswith(f"rf.{typ}.") and ".coordinates_sha256" not in line])
    assert rf[0] and rf[0] == rf[1]
    print(typ, "initial unequal", np.sum(before[0] != before[1], axis=1))
    print(typ, "final unequal", np.sum(after[0] != after[1], axis=1))
    print(typ, "final maximum by axis", np.max(abs(after[0] - after[1]), axis=1))
