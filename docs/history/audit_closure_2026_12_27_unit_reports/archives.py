"""Replay archived TOML and beam digests in memory with PYTHONPATH=validation python3 -B."""
from collections import Counter
from pathlib import Path
import hashlib
import json
import tarfile
import tomllib

import api_migration_compare as api

root = Path("result/evidence_store")
early = root / "api_migration_stage0_2026_12_01"
later = root / "api_migration_stage7_2026_12_03/arms"
manifest = json.loads(Path("docs/history/audit_api_migration_stage0_2026_12_01_evidence/archive_manifest.json").read_text())
archives = [early / f"baseline_{key}.tar.gz" for key in ("cuda", "mpi2_resolved", "mpi3")]
archives += [later / f"{side}_{key}_explicit.tar.gz" for side in ("old", "new") for key in ("cuda", "mpi2", "mpi3")]

total = Counter()
for archive in archives:
    if archive.parent == early:
        assert hashlib.sha256(archive.read_bytes()).hexdigest() == manifest[archive.name]["sha256"]
    records = Counter()
    with tarfile.open(archive, "r|gz") as tf:
        store = {Path(m.name).name: tf.extractfile(m).read() for m in tf
                 if m.isfile() and m.name.endswith((".toml", ".bin"))}
    for filename, data in store.items():
        if not filename.endswith(".toml") or filename.startswith("environment"):
            continue
        value = tomllib.loads(data.decode())
        n = api.beam_count(value)
        assert n == (1 if value["case"].startswith("ws_") else 2)
        coords = []
        for stage in ("initial", "final"):
            for i, digest in enumerate(value[stage + "_hashes"], 1):
                blob = store[f"{Path(filename).stem}_{stage}_{i}.bin"]
                assert hashlib.sha256(blob).hexdigest() == digest
                coords.append(dict(stage=stage, beam=i, exact=True, max_abs_difference=0.0))
        out = api.physical(value)
        try:
            j = api.device_judgement(value, value, value, coords, out, out, 2.0, ())
        except ValueError as e:
            if str(e) not in records:
                print(archive.name, filename, e)
            records[str(e)] += 1
            records["invalid"] += 1
            continue
        assert j["accepted"]
        records["cases"] += 1
        records["artifact"] += int(isinstance(value["outputs"], dict))
        records["nonroot"] += int(value["output"] and value["outputs"] == "nothing")
        records["floors"] += int(api.output_floors(value) is not None)
        records["nondeterministic"] += int(j["F_r"] > 0)
        records["suffix"] += sum(1 for c in value["controls"] if c["split"] and isinstance(c.get("outputs"), dict))
        # 439e8314^ saved initial digests alongside each output-free repeat.
        if archive.parent == early and isinstance(value["outputs"], dict):
            for c in value["controls"]:
                c["initial_digests"] = value["initial_hashes"]
            assert api.output_floors(value) is None
            assert api.device_judgement(value, value, value, coords, out, out, 2.0, ())["accepted"]
            records["legacy_controls"] += 1
    print(archive.name, dict(records))
    total.update(records)
print("Total", dict(total))
assert not total["invalid"] and total["cases"] == 720 and total["suffix"] == 320
