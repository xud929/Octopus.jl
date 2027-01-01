"""Probe coordinate coverage on the fresh CPU run. Run with python3 -B sizes.py LEFT [READER].

Change a disposable copy's initial arrays, including all corresponding
digests. Print observations only. See the separate ledger entry.
"""
from hashlib import sha256
import json
from pathlib import Path
import shutil
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory
import tomllib

src = Path(sys.argv[1])
reader = sys.argv[2] if len(sys.argv) > 2 else "validation/api_migration_compare.py"
stem = "ws_derived_Float64_artifact_rank0"
with TemporaryDirectory() as tmp:
    root = Path(tmp)
    for p in [src / "environment_rank0.toml", *src.glob(stem + "*")]:
        if p.suffix in (".bin", ".txt", ".toml"):
            shutil.copyfile(p, root / p.name)
    file = root / (stem + ".toml")
    text = file.read_text()
    n = tomllib.loads(text)["initial_state"][0]["local_n"]
    beam = root / (stem + "_initial_1.bin")
    raw = beam.read_bytes()
    size = 8 * (n + 1)
    assert len(raw) == 6 * size and text.count(sha256(raw).hexdigest()) >= 3
    for counts in ([n]*6, [n-1] + [n]*5, [n-1]*6, [0]*6):
        data = b"".join(struct.pack("<q", k) + raw[i*size+8:i*size+8*(k+1)] for i, k in enumerate(counts))
        if counts[0] == n:
            assert raw == data
        beam.write_bytes(data)
        file.write_text(text.replace(sha256(raw).hexdigest(), sha256(data).hexdigest()))
        for flags in ([], ["--device-floors", root]):
            p = subprocess.run([sys.executable, "-B", reader, root, root, *flags], capture_output=True, text=True)
            result = json.loads(p.stdout)
            assert result["records_compared"] == 1
            print(n, counts, "device" if flags else "default", p.returncode, result["status"])
