"""Repeat RV0's negative controls on the full CPU roster. Pass the archive path at the project root."""
import copy, pathlib, sys, tempfile

sys.path.insert(0, "validation")
import turn_value_preservation as t

root = pathlib.Path(sys.argv[1]).resolve() / "baseline/cpu"
d = root / "api"
cfg = t.environment(d, "cpu")["config"]
records = t.api_records(d, "cpu")


def reject(label, fn):
    try:
        fn()
    except (KeyError, AssertionError, ValueError, OSError):
        print("rejected", label)
    else:
        raise AssertionError("accepted " + label)


for label in ("artifact", "receipt", "digest", "split", "duplicate", "policy", "nonfinite", "series"):
    target = records.copy()
    key = "ws_derived_Float32_artifact_rank0.toml"
    target[key] = (target[key][0], copy.deepcopy(target[key][1]))
    a = target[key][1]
    if label == "artifact":
        a["outputs"]["turn_modulation"] = []
    if label == "receipt":
        next(r for r in a["receipts"] if r["consumer"] == "run_artifact_output")["values"][
            "record_turn_modulation"
        ] = False
    if label == "digest":
        a["controls"][0]["digests"][0] = "0" * 64
    if label == "split":
        a["controls"][0]["split"] = False
    if label == "duplicate":
        a["case"] = "ws_explicit"
    if label == "policy":
        next(r for r in a["receipts"] if r["consumer"] == "strong_beam_scale")["values"]["elements"][0][
            "form"
        ] = "explicit"
    if label == "nonfinite":
        a["controls"][0]["differences"][0] = float("nan")
    if label == "series":
        a["outputs"]["turn_modulation"][0]["elements"][0]["slots"][0]["series"][0] += 1
    reject(label, lambda: t.api_record(*target[key], "cpu", cfg))
with tempfile.TemporaryDirectory() as scratch:
    p = pathlib.Path(scratch) / "fixtures"
    p.mkdir()
    src = root / "fixtures"
    for f in [src / "fixtures.tsv", *src.glob("*.bin")]:
        (p / f.name).symlink_to(f.resolve())
    reject("absent .h5", lambda: t.fixtures(p, "cpu"))
