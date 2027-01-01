"""Rebuild the frozen reference from the project root with a full Git checkout.

python3 -B docs/history/todo_migration_format_2027_01_01_evidence/writers.py
The comparator and the offline verifier do not need Git history.
"""
from hashlib import sha256
import json
from pathlib import Path
from subprocess import check_output

BASE = "f8f83b40db29"
DRIVER = "validation/api_migration_preservation.jl"
COPIES = Path("docs/history/audit_api_migration_stage0_2026_12_01_evidence/drivers")
REFERENCE = Path("validation/reference/api_migration_writers.json")


def catalogue():
    writers = {}

    def add(data, source):
        digest = sha256(data).hexdigest()
        bare = b'control,bs=fixture(T,case,false,' in data
        routed = b'control,bs=fixture(T,case,output,' in data
        saves = b'outputs=control_outputs' in data
        assert b'driver_sha256=bytes2hex(sha256(read(@__FILE__)))' in data
        assert bare != routed and routed == saves and digest not in writers, source
        writers[digest] = "stage_7_or_later" if saves else "pre_stage_7"

    for path in COPIES.glob("*.jl"):
        data = path.read_bytes()
        if b'function numerical(' in data:
            assert sha256(data).hexdigest() == path.stem
            add(data, path)
    for commit in check_output(["git", "log", "--format=%H", BASE, "--", DRIVER], text=True).splitlines():
        add(check_output(["git", "show", commit + ":" + DRIVER]), commit)
    return json.dumps(writers, sort_keys=True, indent=2) + "\n"


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("run with assertions enabled")
    print(catalogue(), end="")
