"""Run from the repository root, with a current capture as the sole argument."""
from pathlib import Path
import sys
import tomllib

sys.path.insert(0, "validation")
import turn_value_preservation as tv

root = Path(sys.argv[1])
for backend in tv.BACKENDS:
    folder = root / "baseline" / backend / "api"
    path = folder / "ws_derived_Float32_bare_rank0.toml"
    config = tv.environment(folder, backend)["config"]
    data = tomllib.loads(path.read_text())
    tv.api_record(path, data, backend, config)
    rec, = (r["values"] for r in data["receipts"] if r["consumer"] == "turn_values")
    for k, bad in dict(fills=0, rows=7, active=False, turn_value_buffer=7, budget=0, row_bytes=0,
                       requested_turn_value_buffer=1).items():
        original = rec[k]
        rec[k] = bad
        try:
            tv.api_record(path, data, backend, config)
        except ValueError as err:
            assert str(err).endswith(("beam 1 buffer", "beam 1 window")), err
            print(backend, k, bad, "rejected")
        else:
            raise AssertionError(k)
        rec[k] = original
    tv.api_record(path, data, backend, config)
    print(backend, "recorded settings accepted")
