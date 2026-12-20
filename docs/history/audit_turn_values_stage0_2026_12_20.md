# Targeted neighbour audit of the stage 0 capture, 2026-12-20

## Summary and scope

The [stage 0 campaign](turn_values_stage0_2026_12_20.md) adds validation
drivers, documentation and data to Octopus. No execution kernel, policy,
solver, example or suite file changed. Four review findings were addressed
during development. The [independent report](audit_turn_values_stage0_2026_12_20_unit_reports/U1_report.md)
gives the reviewed hashes and the data available at review time. That
review covered the harness and its neighbours, with an independent reading
of the saved data. I repeated the checks below on the completed archive.

## Coverage and corrections

| Edge | Evidence and retest |
|---|---|
| Example to fixture | `examples/crab_cavity_noise.jl:175,325,568–583,634,681` and `validation/turn_value_fixtures.jl:168–205,240–242`. The example's two configuration assignments were found exactly once per run. The rule catalogue supplied the four arms. Full CPU and CUDA passes agreed with earlier runs from a detached checkout at `ce34c831` on 173 and 152 fixture entries respectively. |
| Rule and receipt to saved series | `validation/turn_value_fixtures.jl:70–163`. The Julia replay uses the same implementation. The independent dataset check in `verify.py:20–63` recomputed the 34 series hashes per run in all 24 HDF5 files. It also reconstructed the RF strength as nominal times one plus the offset in the native precision. No independent accelerator-physics derivation is claimed. |
| Window and ramp to state | `test/suite/turn_modulation.jl:4059`, `validation/turn_value_fixtures.jl:210–232` and `validation/api_migration_ramp_preservation.jl:70–103,136–145`. Ran the actual strong-strong test block twice. Independently hashed 720 ramp states, checked all 160 records' windows, energy steps, endpoints and CPU worker receipts in `verify.py:64–101`. |
| RV0-1, missing recording or wrong roster | `validation/turn_value_preservation.py:178–280` now checks solver-derived membership, scales, output mode, active backend, ledger, slot metadata, complete series and the saved suffix on split controls. The checker read all 160 API records and 1,120 controls. `verify.py:102–222` checked lost-particle masks and all eight distinct phase series. |
| RV0-2, zero numerical distance with conflicting hashes | `validation/api_migration_preservation.jl:503–525` alternates split and whole windows. `validation/turn_value_preservation.py:221–229` checks that order, initial hashes, finite nonnegative distances, beam count and agreement of distance zero with byte equality. |
| RV0-3, CUDA discovery | The marker and reduced RF arguments in `validation/turn_value_fixtures.jl:8,41` match `test/suite/cuda_validation.jl:112–157`. Added the required row to the CUDA section of `validation/README.md`. The GPU run exercised both precisions. With CUDA hidden, the CPU run matched all 26 RF entries and an explicit CUDA request failed. |
| RV0-4, missing files | `validation/turn_value_preservation.py:100–128` checks for six populated fixture artifacts and verifies the coordinate bytes. Use the manifest for the original archive. `verify.py` reads the actual HDF5 datasets, separately from the collector's TSV checks. |

The first collector draft required the tracking backend on every receipt.
A CUDA strong-strong run legitimately includes a CPU collective
(`src/policies/Policies.jl:798`). A fixed count for every CPU worker receipt
would likewise reject independent reductions. The collector now checks the
requested policy at its own consumers, including the counterfactual CPU run
and the CUDA fused launch. After review, the coordinator also checked
completion markers, Julia version, device, phase series and RF strengths
across runs in `collect` at line 288.

The [saved probes](turn_values_stage0_2026_12_20_evidence/verify.py) consolidate
the review's scratch checks for the full archive. They need NumPy and h5py.
The [negative controls](turn_values_stage0_2026_12_20_evidence/negative.py)
use copies in memory and an isolated temporary directory. All nine were
rejected. The mutations removed recording, disabled its receipt, changed a
zero-distance digest, changed a split flag, duplicated a case identity,
changed the scale route, introduced a nonfinite difference, changed one
series sample or removed the HDF5 files. In the Julia pilot, changing the
offset lane failed on RF turn zero and reusing a populated directory failed.

```bash
root=result/evidence_store/turn_values_stage0_2026_12_20
ev=docs/history/turn_values_stage0_2026_12_20_evidence
python3 -B "$ev/verify.py" "$root"
python3 -B "$ev/negative.py" "$root"
```

## Bounds-checking control

The gate and standalone CUDA RF runs gave different final coordinates.
A controlled comparison with only Julia's bounds setting changed found
differences at beam generation. In coordinate order `x, px, y, py, z, pz`,
the counts of unequal initial values out of 129 were
`33,119,0,51,118,53` in Float32 and `25,118,46,0,63,109` in Float64.
Each run's four transverse arrays were bitwise identical to its own initial
arrays. The maximum absolute final differences were 6.9849193e-10 in
Float32 z and 1.30104261e-18 in Float64 pz. Offset hashes, strengths and
all remaining RF entries matched. The cause inside beam generation was
outside this capture. No tolerance was loosened.

```bash
ev=docs/history/turn_values_stage0_2026_12_20_evidence
dest=$(mktemp -d)
for flag in auto yes; do
    julia --startup-file=no --project=. --threads=4 --check-bounds="$flag" \
        "$ev/initial.jl" "$dest/$flag"
    julia --startup-file=no --project=. --threads=4 --check-bounds="$flag" \
        validation/turn_value_fixtures.jl case=rf backend=cuda out="$dest/$flag/fixtures"
done
python3 -B "$ev/bounds.py" "$dest"
```

## Observable differences to carry

Both runs used the same sources. The additional API comparison rejected
seven CPU artifacts (12 PIC mesh mean series) and two CUDA artifacts
(five spectral moment series). See the [individual differences and
bounds](turn_values_stage0_2026_12_20_evidence/observables.tsv).
For CPU, `src/tasks/strongstrong/interface.jl:502–533` serializes additions
with a lock but does not fix the order among workers. The window writes
means from these sums at lines 4064–4066. This is a hypothesis that still needs testing. For CUDA only three whole-window controls per
record set the output bound (`validation/api_migration_compare.py:470–486`).
The comparison is sensitive to their spread. Neither observation justifies
changing the bound. Investigate separately before accepting the corresponding
migration results. The [ledger](../todo.md) carries both items.

## Limits and remaining work

The Julia design example parsed with `Meta.parseall`. Its proposed API
cannot run until the corresponding stages land. There is no new public
contract or performance change here. The full gate runs on the final
tree and the carrying commit records its result. The [baseline record](turn_values_stage0_2026_12_20.md)
reports the separate device comparison and its limits. No harness finding
remains open. Retain the original controls when testing 1a.
