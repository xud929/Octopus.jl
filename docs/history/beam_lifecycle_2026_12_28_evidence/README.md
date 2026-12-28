# Beam lifecycle checks

Use Julia 1.12.4 and four threads from the project root. Keep each first
depot private. Run each command in a new process. The normal defaults for
seed and global method are replaced inside the controls where needed.

## Opening checkout at 7f11d74a

Run the [original comparison](../correctness_2026_12_28_evidence/swaps.jl)
once per mode before removal. The [output](comparison.txt) contains every
row, including the differing histories. The [control](control.jl) uses
process-local method replacements at the end to test both public schema
directions. Its [initial output](before.txt) includes SHA-256 over the raw
bytes of the six arrays in coordinate order. Use a copy of the control
outside the checkout when testing the original revision.

```bash
for mode in cpu cuda pair
do
  julia --project=. --threads=4 docs/history/correctness_2026_12_28_evidence/swaps.jl "$mode"
done
git grep -n BeamSwapAction 7f11d74a -- '*.jl' ':!docs/history'
```

## Implementation checkout

```bash
e=docs/history/beam_lifecycle_2026_12_28_evidence
for probe in control column neighbours targets
do
  julia --project=. --threads=4 "$e/$probe.jl"
done
julia --project=. --threads=4 validation/symplecticity_validation.jl
OCTOPUS_REQUIRE_GPU_CONTRACT=1 julia --project=. --threads=4 validation/beam_optics_interface_consistency.jl
bash docs/history/trajectory_2026_12_27_evidence/backends.sh result/lifecycle-backends
```

The [targets](targets.jl) regenerate the snapshot and compare a second
render. The [column probe](column.jl) deliberately tears an empty temporary
table. The [neighbour probe](neighbours.jl) removes an attribute only in a
temporary file. The interim outputs are from the implementation before
the respective follow-up fixes. On the opening source, skip the attribute
removal because the profile does not exist there. For the override path
probe use the reproduction in the [schema review](../audit_beam_lifecycle_2026_12_28_unit_reports/U3_report.md).

The [closed ledger entries](closed.md) preserve the original row text
separately from the frozen ledger archive. See the
[audit](../audit_beam_lifecycle_2026_12_28.md) for verification and limits.

The [example check](example_check.jl) executes the published migration
snippet in a temporary directory and checks the [recorded entrances](example.txt).
The [testset ledger](testsets.tsv) lists the targeted runs in order. Use
the project test environment with `test/run_extracted_testsets.jl`, passing
one quoted title per argument. For independent particle-tune and reset
checks the earlier oracle testsets load their helpers. Run the titles
from the follow-up in their recorded order. The full suite uses the
driver in `test/runtests.jl`.

The [inventory](inventory.tsv) contains line references from searches of
tracked Julia files outside frozen history. The [contract output](targets.txt)
retains exclusions as well as results. The standalone tracking script
uses the default point with a required GPU. The full gate separately
runs its reduced CUDA arm under the normal watchdog.
