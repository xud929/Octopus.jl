"""Run with PYTHONPATH=validation python3 -B from the repository root."""
import copy
from pathlib import Path
import tomllib
import api_migration_compare as api
import turn_value_preservation as tv

p = Path("result/evidence_store/numerical_2026_12_26/capture/baseline/cuda/api/SpectralPoissonSolver_explicit_Float32_artifact_rank0.toml")
value = tomllib.loads(p.read_text())
config = dict(turns=3, n=1025, repeats=7)
coords = [dict(stage=s, beam=i, exact=True, max_abs_difference=0.) for s in ("initial","final") for i in (1,2)]

def check(label, mutate):
    v = copy.deepcopy(value)
    mutate(v)
    def test(f):
        try:
            return str(f())
        except (KeyError, ValueError, RuntimeError, AssertionError, TypeError) as e:
            return type(e).__name__
    def judge(a,b,archive):
        return api.device_judgement(a,b,archive,coords,api.physical(a),api.physical(b),2.,())["accepted"]
    results = [test(lambda: judge(value, v, value)), test(lambda: judge(v, v, v)),
               test(lambda: judge(value, value, v)), test(lambda: tv.api_record(p, v, "cuda", config) or True)]
    print(label, *results, test(lambda: api.control_floor(v)), test(lambda: api.output_floors(v)["/moments/beam1/m100000"]))
    if label == "last_repeat_delete":
        # The collector sees config.repeats. The single-record helper has no such metadata.
        assert results[-1] == "ValueError"
    elif results != ["True" if label == "intact" else "ValueError"] * 4:
        failures.append(label)

failures = []
print("label", "new_only", "same_damage", "archive_only", "collector", "endpoint_floor", "moment_floor")
check("intact", lambda v: None)
check("whole_delete", lambda v: v["controls"][5]["outputs"]["moments"]["beam1"].pop("m100000"))
check("split_delete", lambda v: v["controls"][4]["outputs"]["moments"]["beam1"].pop("m100000"))
check("all_delete", lambda v: [item["outputs"]["moments"]["beam1"].pop("m100000") for item in [v, *v["controls"]]])
check("whole_repeat_delete", lambda v: v["controls"].pop(5))
check("all_outputs_delete", lambda v: [item.pop("outputs") for item in [v,*v["controls"]]])
check("control_digest_delete", lambda v: v["controls"][5]["digests"].pop())
check("bad_type", lambda v: v["controls"][5]["differences"].__setitem__(1,True))
check("wrong_whole", lambda v: v["controls"][5].update(v["controls"][4],repeat=6))
check("modern_outputs_delete", lambda v: [c.pop("outputs") for c in v["controls"]])
check("all_controls_delete", lambda v: v.update(controls=[]))
check("repeat_id_delete", lambda v: [v["controls"][5].pop(field) for field in ("repeat", "digests")])
check("last_repeat_delete", lambda v: v["controls"].pop())
assert not failures, failures
