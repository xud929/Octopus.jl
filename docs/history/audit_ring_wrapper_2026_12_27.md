# Ring analysis and turn wrappers, 2026-12-27

## First full gate

The [numerical validation batch](audit_numerical_2026_12_27.md) at
7d993509 with its closing handoff staged failed the
[four-thread CUDA gate](ring_wrapper_2026_12_27_evidence/gate.txt).
Julia 1.12.4 ran on the RTX 4500 Ada. Of the 30 workers, 29 completed.
The second testset in `turn_modulation.jl`, “Turn modulation: rules,
wrapper and the pure hook”, passed 232 assertions and failed one
at line 387. Its [remaining 70 units](ring_wrapper_2026_12_27_evidence/unrun.txt)
never ran. Accounting rejected the gate. This pre-push tree was
not published independently.

The MPI worker ran all 25 units and passed 4,339 assertions. All six
launches reached their expected outcomes under the new deadline.
The `strong_beam_scales.jl` worker and the CUDA-enabled extraction
agreed on all [21 testset counts](numerical_2026_12_26_evidence/scales.txt).
Both rounding workers and the example and CUDA script workers completed.

## Cause and correction

The coordinator re-read the derived wrapper census in
`test/suite/turn_modulation.jl` 295–389. It derives the traversals
from method signatures, then requires a specific method on every
wrapper and on a composite. The internal RF detector handled rolls,
misalignments and lines, but a changing RF cavity reached its generic
false result. The public analysis already rejected the runtime before
the detector was called. The generic rejection mentioned a type and
did not identify the turn program.

The [regression on 7d993509](ring_wrapper_2026_12_27_evidence/injection.txt)
exercises a programmed thin RF phase alone, under a roll, under a
misalignment and under both. Eight static checks passed. The four
detector calls failed to throw and eight rejections lacked the
expected message. Reproduce by running the new “Ring integration
refuses a changing cavity through either placement wrapper” testset
with the source at 7d993509.

Both walks in `src/analysis/ring_integration.jl` (43–78) now reject
`TurnModulated` explicitly. The reference constructor checks Float64
inside each frame method, so the census sees the whole wrapper type
and the wide-frame refusal remains covered. The public entry and the
two internal walks use the same named refusal. The gate's census is
unchanged. The new test also joins the parsed list of analysis calls
in `validation/twiss_invariance_floor_census.jl`.

## Verification and limits

The coordinator checked both walks, their callers, the witness
wrappers and adjacent static branches. No physics formula, integration
step, threshold, solver or execution policy changed. A changing line
has no single periodic map under this analysis. A study of such maps
would require a separate definition of the period.

The [seven extracted blocks](ring_wrapper_2026_12_27_evidence/targets.txt)
passed, including the original ownership census (237 assertions),
the new refusal and static controls (20), the integration comparison
(50) and the option contract. The larger Twiss validation reproduced
the earlier [identity table](numerical_2026_12_26_evidence/twiss.tsv)
and the example reproduced the [published output](numerical_2026_12_26_evidence/example.txt).
One attempt each at the extracts and grid repetition was interrupted
by SIGTERM with no verdict. The cause was not established. Those
attempts contributed no passes.

The completed repeat of `validation/ring_integration.jl` matched all
72 rows of the [ring grid](numerical_2026_12_26_evidence/grid.tsv)
byte for byte. The replacement full gate is recorded in the closing
commit. See its receipt for the CUDA exclusions and final accounting.
