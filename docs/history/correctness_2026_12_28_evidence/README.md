# Reproducing the correctness checks

Use the project manifest, Julia 1.12.4 and four threads from the package
root. Use a private first depot and one suite at a time. All paths in the
commands are relative to that root. The base was 36b78dd4. The target is
the commit adding this directory. Use the same Julia flags for a pair.

```bash
E=docs/history/correctness_2026_12_28_evidence
mkdir -p result/checks
python3 "$E/inventory.py" result/checks
julia --project=. --threads=4 "$E/fingerprint.jl"
julia --project=. --threads=4 "$E/precision.jl"
julia --project=. --threads=4 "$E/neighbours.jl"
julia --project=. --threads=4 "$E/targets.jl"
julia --project=. --threads=4 "$E/views.jl"
julia --project=. --threads=4 validation/symplecticity_validation.jl
julia --project=. --threads=4 validation/twiss_dispersion_identities.jl
bash docs/history/trajectory_2026_12_27_evidence/backends.sh result/checks/backends
```

* The inventory finds literal caller and test candidates. An enclosing
  column-zero title is a search aid. Test execution uses the suite parser.
  On 36b78dd4 the five searches found 109, 684, 786, 804 and 65 lines
  respectively, with overlaps. The [baseline](baseline.txt) stores
  round-trip values. Diff the entire output, including the transform,
  damping, tracking, swapped coordinates and one-turn matrix.
* The [precision table](precision.tsv) is keyed on kind and parameter
  and records the response to an injected BigFloat under Float32
  construction. It includes the internal thin kernel registered with its
  own example. The first census asked the implementation to pick inputs.
  On the corrected code that selected an entire kernel as well and the
  instrument failed trying to iterate it. The independent input transform
  in `precision.jl` recovers exactly the same 88 keys and is also the
  rule used by the suite. For the opening run, “wrong name” means the
  error identified frequency. The counter and wrapper probes in
  `neighbours.jl` are for the first candidate and the fixed tree. See
  [before](neighbours-before.txt) and [after](neighbours-after.txt).
  The opening candidate results here predate the ledger reorganization.
* [Negative controls](negative.txt) include the initial counter fixture
  failure, the corrected runtime-only rerun, the first pass and the
  second set of failing neighbour probes. An unfixed replay uses the
  named tests with the original source. Retain the test helpers and
  their definitions. The runner is `test/run_extracted_testsets.jl`
  with the exact titles shown in [regressions](regressions.txt).
  The [first wider run](allocation-run.txt) caught a refresh allocation.
  Run the [combined selection](selected.txt) with a load path that
  includes the project's test dependencies. A subset never constitutes
  the final gate. The carrying commit records the full gate on its tree.

## Replacement study

```bash
for mode in cpu cuda pair
do
    julia --project=. --threads=4 "$E/swaps.jl" "$mode" || exit
done
git grep -n -w BeamSwapAction 36b78dd4 -- '*.jl' ':!docs/*'
git log 36b78dd4 -SBeamSwapAction -- examples test/examples validation profiling
```

The [swap output](swaps.txt) records what was read back from temporary
file-backed artifacts, including execution starts and recipe sources.
The coordinate and moment controls compare by exact equality. The
in-line counterexample permits four machine epsilons at the kick scale.
It uses only a normalized kick and drift so that a changed reference does
not change the kick definition. The paired run compares both beams at
one fixed operating point. There is no performance comparison or survey
of private scripts.

## Allocation and verification

```bash
julia --startup-file=no --compiled-modules=existing --project=. --threads=4 "$E/refresh.jl"
sha256sum -c "$E/sources.sha256"
```

The [allocation comparison](refresh.txt) uses the smallest of ten warmed
calls. Its first arm ran after the initial correction and before moving the
static dispersion checks out of the refresh. To reproduce that arm on
a disposable source export, move the two calls to
`_check_turn_coefficients` and the finite xi, beta and alpha check from
`ChromaticityKick(spec, method)` to the return of `_chromaticity_kick`.
The comparison and the release gate use the same zero-byte criterion
as the existing test. No benchmark uses the shared host's wall times to
infer a speedup.

The [validation record](checks.txt) collects the measured verdicts and
coverage limits. The [source hashes](sources.sha256) identify the source
and test files changed from the opening commit. The full gate uses
`Pkg.test(test_args=["parallel=8"], julia_args=["--threads=4"])` under
Julia with four threads. The [monitor](monitor.py) can wrap that command
in gate mode on this host. It samples CPU load and device processes every
30 seconds and reserves four physical cores from the other gate workers
for the tracking script. It leaves other users' processes alone. No
watchdog or test threshold was changed.

Run `python3 "$E/ledger_checks.py"` on the delivery tree to verify
archive preservation, row counts, study questions and the referenced
titles. The [view probe](views.jl) prints each conversion outcome.
The test named “Runtime entries distinguish strong-beam device views
from host maps” asserts all four outcomes with CUDA active.

The affected Twiss census selection runs on CPU. See the last section of
[checks.txt](checks.txt) for both known recorder exceptions.

```bash
CUDA_VISIBLE_DEVICES= julia --project=. --threads=4 validation/twiss_invariance_floor_census.jl families=suite out=result/checks/floors
```
