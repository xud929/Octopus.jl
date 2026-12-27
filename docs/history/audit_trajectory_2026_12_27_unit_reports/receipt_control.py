"""PYTHONPATH=validation python3 -B receipt_control.py at the repository root.
Reproduce an incomplete final digest list in copies of an archived CUDA record.
Python 3.11+. Scratch copies go in a fresh temporary directory.
"""
from pathlib import Path
import re
import shutil
import tempfile
import tomllib
import api_migration_compare as api
import turn_value_preservation as tv

source = Path("result/evidence_store/numerical_2026_12_26/capture/baseline/cuda/api")
case = "SpectralPoissonSolver_explicit_Float32_artifact_rank0"
with tempfile.TemporaryDirectory() as root:
    a, b = [Path(root)/name for name in ("a", "b")]
    for dest in (a, b):
        dest.mkdir()
        for p in source.glob(case + "*"):
            shutil.copyfile(p, dest/p.name)
    path = b / (case + ".toml")
    same = api.compare(a,b,device=a)
    assert same["status"] == "exact"
    value = tomllib.loads(path.read_text())
    config = dict(turns=3,n=1025,repeats=7)
    tv.api_record(path,value,"cuda",config)
    replacement = 'final_hashes = ["' + value["final_hashes"][0] + '"]'
    changed, count = re.subn(r"(?m)^final_hashes = .+$",replacement,path.read_text())
    assert count == 1
    path.write_text(changed)
    sample = tomllib.loads(changed)
    try:
        tv.api_record(path,sample,"cuda",config)
    except ValueError:
        print("turn_value_preservation.api_record rejected incomplete list")
    else:
        raise AssertionError("malformed record accepted")
    for floors in (None,a):
        result = api.compare(a,b,device=floors)
        row, = result["cases"]
        print(f"device_floors={floors is not None} status={result['status']} "
              f"coordinates={row['coordinates']} accepted={row['physics_accepted']}")

    # Independently truncate one whole-window control, keeping both primary
    # records complete. The current reader excludes that series from its floor.
    old = (a/path.name).read_text()
    series = value["controls"][5]["outputs"]["moments"]["beam1"]["m100000"]
    assert len(series) == 3 and not value["controls"][5]["split"]
    sections = old.split("[[controls]]")
    sections[6], count = re.subn(r"(?m)^    m100000 = .+$", "    m100000 = []", sections[6], count=1)
    assert count == 1
    path.write_text("[[controls]]".join(sections))
    sample = tomllib.loads(path.read_text())
    assert sample["controls"][5]["outputs"]["moments"]["beam1"]["m100000"] == []
    tv.api_record(path,sample,"cuda",config)
    label = "/moments/beam1/m100000"
    print("truncated whole control", len(series), "to 0", api.compare(a,b,device=a)["status"],
          "floor",api.output_floors(value)[label],api.output_floors(sample)[label])
