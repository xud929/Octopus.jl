# Emittance advice for a stored radiation size

A raw radiation spec with `sigma` and `beta` both equal to
`(1e160, 1e-200, 3.0)` now recommends `emit = (1.0e160, 1.0e-200, 3.0)`.
The old message recommended `(Inf, 0.0, 3.0)`. This closes
[the size conversion lead](audit_todo_float16_damping_2027_01_01.md#size-conversion-advice)
and OCT-RADIATION-SIGMA-HINT. The removed key still raises
`ArgumentError` before construction.

## Scope and traceability

Octopus separates accelerator element specifications from the maps
that track particles. This review covered the migration diagnostic
on the host at `d6967b4391b387207be7d8f594f1a058fa4ea75a`, its
consumers and neighbouring refusal paths. Two independent readers
used separate clean clones. Their measured intervals overlapped by
53 seconds. I repeated their probes and checked the following
boundaries directly. Line numbers refer to that base unless marked.

| Boundary | Coverage |
|---|---|
| Size convention | `docs/public_api.md:188–209,1764–1787` and `src/elements/radiation.jl:23–50` describe the geometric emittance of each decoupled mode and the old negative sentinel. |
| Diagnostic | [U5](audit_todo_radiation_hint_2027_01_01_unit_reports/U5_report.md) read `src/elements/radiation.jl:93–140` and tested numeric values. I traced the friendly refusal at 95, 110 and 156 and the stored-key formatter at 127–139. Only the latter changed. |
| Callers | [U6](audit_todo_radiation_hint_2027_01_01_unit_reports/U6_report.md) read `src/knowledge/Knowledge.jl:2606–2683` and `test/suite/emittance_interface.jl:582–705`. I checked those guards, `src/elements/beam_line.jl:91–106,350–352`, `src/lattice/overrides.jl:267` and the file reader at `src/lattice/toml.jl:1497–1524,1856–1859`. |
| Neighbours | I searched `src/` for removed-key methods and `test/suite/` and `src/contracts/` for refusal checks. I inspected the RF and Gaussian formatters at `src/elements/rf_cavity.jl:526–529` and `src/elements/strong_beam.jl:284–305`, coefficient formation at `src/elements/radiation.jl:375–405` and CUDA routing in `src/track/radiation_track.jl`. No numerical contract governs the text. |

## Arithmetic and controls

**Moderate, U5-1 and U6-1.** In each mode the position variance
equals beta times geometric emittance. Dividing the squared rms
size by positive beta thus recovers emittance. For equal positive
inputs the quotient is the input. Squaring first in Float64 turned
the first two variances into infinity and zero. The diagnostic
now converts each operand directly to BigFloat and evaluates both
operations at a scoped 256 bits. The 106 bits needed for the square
of a Float64 fit, and the exponent range covers both extremes.
Only the final answer converts to Float64. An unrepresentable final
quotient can still overflow or round to zero.

The [negative controls](todo_radiation_hint_2027_01_01_evidence/controls.txt)
ran before editing the source. The standalone test failed ten tuple
comparisons with 66 passes. The new extracted block failed three
message checks with four passes. Both exited 1 with zero errors.
The [verifier](todo_radiation_hint_2027_01_01_evidence/verify.jl)
then [passed 86 checks](todo_radiation_hint_2027_01_01_evidence/verified.txt)
including ten additional construction checks reached after the
repair. It parses the printed values, compares them exactly with
the Float64 rounding of a 512-bit calculation, then supplies them
as `emit`. Cases include vectors, tuples, ordinary sizes, genuine
zero, both adjacent betas and the smallest subnormal, smallest
normal and largest finite Float64. The new suite block at
`test/suite/emittance_interface.jl:634–647` uses 32-bit ambient
BigFloat precision while obtaining the refusal. The all-negative
case still advises dropping the old flag only when true.

## Placement beta

**Moderate, U6-2.** After assigning `entry.beta = (1.,4.,9.)`,
attempting to store `sigma = (0.001,0.002,0.003)` retained that
override but printed `(4e-6,2e-6,3e-6)` using the spec’s
`(0.25,2.,3.)`. The placement would give `(1e-6,1e-6,1e-6)`.
The guard at `beam_line.jl:350–352` receives the override table
but passes only the spec, key and value to the removed-key check.
The snapshot override reader merges both tables. This separate
choice of inputs affects shared guards and needs its own cross-route
tests. OCT-RADIATION-PLACEMENT-HINT remains open.

## Reproduction

Run on the original source with this change’s test and evidence
files for the negative controls. Select only the new block and
omit the prelude in that run. The two unit reports contain the
independent commands. On the repaired source run the following
from the root with a private first depot.

```bash
set -eu
e=docs/history/todo_radiation_hint_2027_01_01_evidence
export OPENBLAS_NUM_THREADS=1 CUDA_VISIBLE_DEVICES=""
julia --startup-file=no --project=. --threads=4 "$e/fingerprint.jl"
JULIA_NUM_THREADS=1 julia --startup-file=no --project=. "$e/verify.jl"
mapfile -t titles < <(grep -E '^@testset "(Stored radiation sizes|Emittance interface: (the stored|a stored|the Beam and LumpedRadSpec|the radiation element))' test/suite/emittance_interface.jl | cut -d'"' -f2)
OCTOPUS_EXTRACT_PRELUDE="$PWD/$e/checks.jl" julia --startup-file=no --project=. --threads=4 \
    test/run_extracted_testsets.jl "Architecture integrity" "${titles[@]}"
```

## Neighbour audit

I replayed [U5 and U6 before](todo_radiation_hint_2027_01_01_evidence/reviewer_before.txt)
and [after](todo_radiation_hint_2027_01_01_evidence/reviewer_after.txt)
on Julia 1.12.4, one Julia and one OpenBLAS thread, CUDA hidden.
U5’s exact mismatch counts across five triples went from
`2, 2, 2, 0, 3` to five zeros. U6’s raw spec, spec assignment,
entry assignment and derived lattice now agree in all three planes
for the extreme tuple. Ordinary inputs and both negative flag cases
were unchanged. The additional placement probe still reproduces
U6-2. The [four-thread fingerprint](todo_radiation_hint_2027_01_01_evidence/fingerprint.jl)
changed only the hint suffixes on lines 2, 6 and 7 between
[the original](todo_radiation_hint_2027_01_01_evidence/before.txt)
and [the repair](todo_radiation_hint_2027_01_01_evidence/after.txt).
The ordinary and damping-only map fields, friendly refusal,
`nothing` case and RF and Gaussian remedies matched exactly.

An independent exact-rational calculation agreed on all nine
components of the equal and adjacent beta triples. To reproduce
from the root with `e` set as above, run

```sh
python3 - "$e" <<'PY'
from pathlib import Path
from fractions import Fraction
import sys, ast, math
d = Path(sys.argv[1])
rows = [ast.literal_eval(line.split(', ', 1)[1][:-1])[0]
        for line in (d / 'verified.txt').read_text().splitlines()
        if line.startswith('(identity, ')]
assert len(rows) == 6
a = (1e160, 1e-200, 3.)
for direction, row in zip((None, 0, math.inf), rows):
    b = a if direction is None else tuple(math.nextafter(x, direction) for x in a)
    exact = tuple(float(Fraction(x)**2 / Fraction(y)) for x, y in zip(a, b))
    print(row, exact)
    assert row == exact
PY
```

## Checkpoint and limits

The [tracking control](todo_radiation_hint_2027_01_01_evidence/checks.jl)
uses four particles and one CPU turn. Each of the six coordinate
arrays must be finite and move away from zero on at least one
particle for ordinary emittances. The extreme replacement is
accepted by the constructor. Compiling it still raises
`non-finite excitation` because the first `beta * emit` overflows
in Float64 at `src/elements/radiation.jl:397` in the revised file.
The [API note](../public_api.md) distinguishes these ranges.
OCT-RADIATION-EXCITATION-RANGE remains separate. No map, tolerance
or acceptance rule changed.

I initially passed a relative prelude path which resolved under
`test/` and prevented execution. With an absolute path six prelude
checks passed and one failed. I had compared the two entire help
texts for equality. The outputs intentionally identify distinct
spec types, `LumpedRadSpec` and `ElementSpec{:lumped_radiation}`
(`src/knowledge/Knowledge.jl:2016–2027,2098–2105`). I checked
each label and its shared guidance instead, left metadata and
snapshot validation in the architecture block and used distinct
explicit IDs in the prelude after a reuse warning on ID 1.
The earlier run also warned about an inert diffusion map.

The first [complete extraction](todo_radiation_hint_2027_01_01_evidence/extraction_order.txt)
ran the architecture block last. All six emittance blocks passed,
but only 48 of 49 architecture checks did. The generated snapshot
had one extra line for `_EICountingPolicy`. The keyword refusal
test at `test/suite/emittance_interface.jl:322` loads this fixture
from line 187. The policy walk at `src/registry/Registry.jl:32–56`
sees every loaded subtype. To reproduce the failure move
`"Architecture integrity"` after the title array in the command above.
The sequential driver loads core first (`test/suite/common.jl:23`),
and the parallel driver isolates it. I repeated the extraction in
sequential suite order, leaving the fixture and snapshot intact.
The reversed order also warned about explicit reuse of automatic
ID 1 and a diffusion map without excitation.

The [ordered extraction](todo_radiation_hint_2027_01_01_evidence/extracted.txt)
on acnlinj4, Julia 1.12.4 with four threads and CUDA hidden,
passed 174 checks. The prelude passed seven, architecture 49
including `validate_element_metadata()` and the byte-for-byte
registry snapshot, and the six emittance blocks 118. Those
covered the friendly refusals, stored forms and machine file,
new range cases, class and override routes, sentinel and help.
One warning described a diffusion map without excitation. The
runner could not load ForwardDiff or MPICH_jll. None of the
selected blocks required them. The checkpoint used existing
map tolerances without modification. All new hint comparisons
are exact after rounding to Float64.

This host-only change touches no kernel or numerical contract.
I ran no GPU, MPI, performance or independent tracking study.
All unselected blocks, the full package gate and assembled
backend checks remain outside this extraction. The attended
writer owes the four-thread full gate with CUDA active before
delivery. The remaining scheduled item OCT-SUITE-BINDINGS
no longer fits before the reserve.

## Ledger archive

| Item | State | Completion test | Source |
|---|---|---|---|
| Emittance hint for a removed radiation size | Closed | With sigma and beta both (1e160, 1e-200, 3), compare the printed replacement with a widened calculation. Keep the all-negative hint and ordinary inputs correct. Avoid suggesting infinite or zero emittances from intermediate rounding. | [U3-3](audit_todo_float16_damping_2027_01_01.md#size-conversion-advice) <!-- task: OCT-RADIATION-SIGMA-HINT --> |
