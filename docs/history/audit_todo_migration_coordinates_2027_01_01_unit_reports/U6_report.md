# U6 · OCT-MIGRATION-COORDINATES

f132f5676de5414683104485e6be6d68

Unix start 1798820741, end 1798820811. `date +%s`, `git rev-parse HEAD` and `git status -sb` bracketed the probes. Clean detached `ba3097e725c52963295a4dbda2a5ce83bc36cc9d` throughout. Python 3.13.14, one CPU thread.

Read `validation/api_migration_compare.py:320–389,467–495,646–696,770–931` line by line. Checked the header and the earlier `sizes.py` and `verify.py` fixtures. Executed `compare` with tracked bare PIC TOML and simulated file reads. No Julia, MPI, GPU, suite or CLI execution.

### LEAD U6-1 [moderate, confidence high] validation/api_migration_compare.py:804
Claim: Identically shortened coordinates pass at both endpoints for either beam.
Mechanism: `arrays` counts six components and `difference` compares corresponding lengths. Neither checks `local_n`. Empty pairs return zero.
Repro: Run the probe below. All 36 malformed pairs report `exact` across ordinary, zero-floor and positive-floor comparisons.

### LEAD U6-2 [moderate, confidence high] validation/api_migration_compare.py:776
Claim: A matching archive with malformed coordinates supplies a device floor without any archive binary reads.
Mechanism: The comparison opens only the old and new binaries at lines 797–804. The archive contributes control metadata at lines 659–663. Whether an archive must supply binaries needs a format check.
Repro: The 24 archive-only changes below report `exact` with eight primary binary reads and zero archive binary reads.

### LEAD U6-3 [moderate, confidence high] validation/api_migration_compare.py:380
Claim: With assertions disabled, a one-sided short final array can pass a positive device floor.
Mechanism: `zip` stops at the shorter length. Matching prefixes have zero distance.
Repro: Run the probe through the function definition with `python3 -O -B`, then evaluate `trial("final",2,"one",("new",),1e-10)`. The verdict was `within_device_floors`. Ordinary and zero-floor comparisons and all three initial variants gave `different`.

## Controls and reproduction

All 20 intact trials returned `exact`. Normal Python stopped a one-sided short final array with `AssertionError`. The probe substitutes zero-valued arrays and refreshes all occurrences of each original digest. Only the archive floor is varied.

```sh
PYTHONPATH=docs/history/todo_migration_format_2027_01_01_evidence python3 -B - <<'PY'
from verify import STAGE0, api, patch, Path, tarfile, tomllib, struct
from collections import Counter
stem = "PICPoissonSolver_Float64_bare_rank0"
with tarfile.open(STAGE0 / "corrections_2026_12_01/green_runs_records.tar.gz") as t:
    text = t.extractfile(f"all_t4/{stem}.toml").read().decode()
r = tomllib.loads(text)
def trial(when, beam, cut, bad, floor):
    files, seen = {}, set()
    for side in ("old", "new", "archive"):
        doc = text
        if side == "archive" and floor:
            doc = doc.replace("differences = [0.0, 0.0]", "differences = [1e-10, 0.0]")
        for stage in ("initial", "final"):
            for i, s in enumerate(r[stage+"_state"], 1):
                n = s["local_n"]
                assert n == (257, 385)[i-1]
                ns = [n]*6
                if side in bad and (stage,i)==(when,beam):
                    ns = {"one": ns[:5]+[n-1], "short": [n-1]*6, "empty": [0]*6, "ok": ns}[cut]
                data = b"".join(struct.pack("<q", k)+bytes(k*8) for k in ns)
                files[Path(side)/f"{stem}_{stage}_{i}.bin"] = data
                doc = doc.replace(r[stage+"_hashes"][i-1], api.sha256(data))
        files[Path(side)/(stem+".toml")] = doc.encode()
    def read(p):
        if p.suffix == ".bin": seen.add(p)
        return files[p]
    with patch.object(Path,"glob",lambda d,m: [p for p in files if p.parent==d and p.match(m)]), \
         patch.object(Path,"read_text",lambda p: read(p).decode()), patch.object(Path,"read_bytes",read):
        result = api.compare("old","new",device=None if floor is None else "archive")
    row, = result["cases"]
    if floor is not None: assert row["device_rule"]["F_r"] == floor
    return result["status"], len(seen), sum(p.parent==Path("archive") for p in seen)
for bad, floors in [(("old","new"),(None,0.,1e-10)), (("archive",),(0.,1e-10))]:
    for cuts in [("ok",),("one","short","empty")]:
        print(bad, cuts, Counter(trial(w,b,c,bad,f) for w in ("initial","final")
            for b in (1,2) for c in cuts for f in floors))
try:
    print(trial("final",2,"one",("new",),None))
except AssertionError:
    print("unequal pair stopped")
PY
```
