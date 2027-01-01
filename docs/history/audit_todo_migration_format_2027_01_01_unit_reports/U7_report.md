# U7 · Dating the preservation writer

cb8f77a2578a4705b0ff23ca257c9c36

Unix 1798789502–1798789557 by `date +%s`. `git rev-parse HEAD` returned
`f8f83b40db29d1ae9ed4e8ae9babd3f999959bf7`. `git --no-optional-locks status -sb`
showed a clean detached checkout. Read `validation/api_migration_preservation.jl:486–549,744–804`
line by line. Inspected historical writer changes and executed the metadata
checks below in memory with Python 3.13.14 on one CPU thread.

### LEAD U7-1 [Minor, confidence high] validation/api_migration_preservation.jl:527

Claim: Stripping both outputs leaves the same control keys and primary `turn_modulation` family as genuine output-free controls.
Mechanism: The stage-7 change added `outputs` to the control tuple. The independent writer digest lives in the rank environment at line 782. Losing that provenance makes an empty set of observations ambiguous.
Repro: The probe below printed `26 0` and `14ea2c90 True [True, True]` for each of `272301ee`, `362b5f27` and `d03cafae`. The `live` row gave `eb0e3793 False [True, True]`.

```sh
python3 -B - <<'PY'
import hashlib,json,subprocess,tarfile,tomllib
f="validation/api_migration_preservation.jl"
def writer(ref):
    src=subprocess.check_output(["git","show",ref+":"+f])
    return hashlib.sha256(src).hexdigest(), b"outputs=control_outputs" in src
for ref in subprocess.check_output(["git","log","--format=%h","--",f],text=True).split():
    h,w=writer(ref)
    print(ref,h[:8],w)
with tarfile.open("docs/history/audit_api_migration_stage0_2026_12_01_evidence/corrections_2026_12_01/green_runs_records.tar.gz") as t:
    files={n:tomllib.loads(t.extractfile(n).read().decode()) for n in t.getnames() if n.endswith(".toml")}
legacy=[]
for n,r in files.items():
    if n.endswith("_artifact_rank0.toml"):
        env=files[n.rsplit("/",1)[0]+"/environment_rank0.toml"]
        assert env["rank"]==0 and env["driver_sha256"]==writer("005a7d96")[0]
        assert "turn_modulation" in r["outputs"]
        legacy.extend(r["controls"])
d=json.load(open("docs/history/deploy_migration_2026_12_30_evidence/records.json"))
print(len(legacy),sum("outputs" in c for c in legacy))
for rev,x in d.items():
    h,w=writer(x["revision"])
    assert w and h==x["sources"][f]==x["environment"]["driver_sha256"]
    r=x["records"]["ws_derived_Float64_artifact_rank0.toml"]
    for c in r["controls"]:
        del c["outputs"]
    print(rev,h[:8],"turn_modulation" in r["outputs"],[c.keys()==legacy[0].keys() for c in r["controls"]])
PY
```

## Controls and limits

Six numerical directories covered 24 legacy root artifacts. Their rank,
mode, case, precision, turns and repeat counts matched their environments.
The writer digest matched `005a7d96` throughout. The first four writer
revisions lacked `outputs=control_outputs`. `git diff 439e8314^ 439e8314 -- validation/api_migration_preservation.jl`
shows the change from `false` at parent line 489 to the requested route
at line 499 and the saved field at 516. The parent already had `route`
at 79 and `src/tasks/RunArtifact.jl:2965` described `beam_references`.
Neither dates the transition. Lines 498 and 524 restrict observations
to rank-zero artifact runs. A missing or unrecognized digest leaves
the generation unverified. The digest describes the writer and cannot
by itself detect substitution of an unrelated environment file.

No files changed. Comparator verdicts, Julia, CUDA, MPI and suite execution
were outside this producer and archive review.
