"""Test recognition of records and the environment's repeat count on copies."""
from pathlib import Path
from tempfile import TemporaryDirectory
import re
import shutil

import api_migration_compare as api

src = Path("result/evidence_store/numerical_2026_12_26/capture/baseline/cuda/api")
with TemporaryDirectory() as tmp:
    root = Path(tmp)
    shutil.copy(src / "environment_rank0.toml", root)
    for precision in ("Float32", "Float64"):
        stem = "SpectralPoissonSolver_explicit_" + precision + "_artifact_rank0"
        for f in src.glob(stem + "*"):
            if f.suffix in (".toml", ".bin", ".txt"):
                shutil.copy(f, root)
    path = root / "SpectralPoissonSolver_explicit_Float32_artifact_rank0.toml"
    source = path.read_text()
    report = api.compare(root, root, device=root)
    assert report["status"] == "exact" and report["records_compared"] == 2
    print("intact", report["status"], report["records_compared"])

    def reject(label, data):
        path.write_text(data)
        try:
            report = api.compare(root, root, device=root)
        except ValueError as exc:
            print(label, exc)
            return
        print(label, report["status"], report["records_compared"])
        assert report["status"] == "different" and report["records_compared"] == 2

    first, last = source.rsplit("[[controls]]", 1)
    reject("last repeat removed", first + "\n[[final_state]]" + last.split("[[final_state]]", 1)[1])
    data, n = re.subn(r"(?m)^(initial|final)_hashes = .*$", "", source)
    assert n == 2
    reject("both stages removed", data)
