# Derivatives through a cavity reference chain

A line may now hold several cavities whose fields are ForwardDiff
duals. Each cavity declares a reference energy, and the chain check
compares neighbours. It used to stop on `Float64(::Dual)` at the first
pair. It now keeps the derivatives and compares them as well. A
derivative that the next map would lose is refused before any particle
moves. This closes OCT-DUAL-REFERENCE-CHAIN from the
[chain finding](audit_todo_dual_cavities_2027_01_01.md#reference-chain).
Ordinary numbers track as before, bit for bit.

## Scope and traceability

The base was `9572256097c22e6ad155bbadc28f88faafc385ce`. A candidate
patch existed, reviewed only by its author. Two independent readers
attacked it in separate clones, and the coordinator replayed their
leads and changed the patch. Line numbers refer to the committed tree.

| Requirement | Source and coverage |
|---|---|
| Compile check | `src/tasks/Tasks.jl:3518–3640`, its species half at 3750–3800 and the remedy texts at 3692 and 3759. Both reviewers and the coordinator read them. |
| Live check | `src/tasks/turn_plan.jl:567–650` for thin, PTC and static links, and 681–705 for a programmed ring. |
| Energies and sizes | `src/elements/rf_cavity.jl:1256–1300` holds the numeric methods and `ext/OctopusForwardDiffRules.jl:146–198` the dual ones. |
| Plain consumers | `src/tasks/reference_program.jl:459–494` and `src/tasks/strongstrong/interface.jl:5294–5300`. |
| Ordinary lines | [U1](audit_todo_dual_chain_2027_01_02_unit_reports/U1_report.md), 1640 matched cases on two trees. |
| Derivatives | [U2](audit_todo_dual_chain_2027_01_02_unit_reports/U2_report.md), two passes. |

## Which derivative is right

An accelerating cavity leaves with
`gamma1 = gamma0*(1 + strength*beta0*cos(phase))`. The next cavity
converts coordinates with its own `gamma0` and `beta0`. If these are
plain numbers, its map loses the change of energy. U2 compared three
choices with a tracker that uses absolute energy and arrival time.
Following the exit agreed to 6.2e-14. A plain number missed 2.8% of
the derivative. Numeric lines do not offer that derivative either.
They refuse the line once the strength moves by 1e-9. The repair
therefore refuses a plain number there, and prints how to follow the
exit. Between ring cavities at one fixed energy nothing is lost.

## Roundoff and agreement

**U2-1 and U2-2, confirmed, minor.** The candidate compared a partial
with its own size. A derivative that cancels is all roundoff, so it
never agreed with zero. With `e0 = gamma0*mc2` and a seeded `mc2`, the
candidate refused 22 of 299 round values of `gamma0`. This is the
spelling its own message recommends. The numeric line passes at every
step. A zero crossing two links upstream failed the same way.

**U2-R1, confirmed, moderate, in the coordinator's first repair.** The
chain then carried the size of the cancelled terms and compared with it
at 1e-10. A phase seeded in seconds upstream has size 7e7. Behind it a
plain energy passed where the derivative was wrong by 17%.

The committed rule separates the two. For each partial, with `d` the
difference, `a` and `b` the two partials and `S` the carried size,

`|d| <= (1e-10 + 4 eps) (|a| + |b|) + 16 eps S`.

- `S` starts from the terms of the declared energy. For `e0/mc2` these
  are the sizes of `e0` and of `1/mc2`. Since `1/(m - |dm|)` has the
  same expansion as `1/m` with every sign positive, it bounds each order.
- Each station adds `|gamma0| |strength| |beta0| E`. Here `E` is the
  exponential of the size of the phase seed. It bounds the cosine at
  every order, whose derivatives are at most one. Terms add, so
  acceleration and deceleration do not multiply.
- A partial or a size that is not finite agrees with nothing.

The [stress run](todo_dual_chain_2027_01_02_evidence/stress.txt) formed
44,400 random chains of 3 to 300 stations. The largest correct mismatch
was 0.91 eps of `S`, so 16 leaves a wide margin.

## Other corrections

- **U2-3, U2-4, U2-5 and U1-3.** The messages now ask for the cavity
  without offsets, pitches and rolls, for a nominal that gives the
  turn's own exit, and for no `reference_program` where one blocks the
  remedy. The refusal of a programmed station gained a remedy (U2-R4).
- **U2-6.** An infinite partial used to agree with anything.
- **U2-7.** The live species check read a dual Float32 `mc2` at Float64
  precision and refused it.
- **U2-8, in part.** A PTC cavity accepts an integer dual `gamma0`.
- **U2-11.** A wide dual with zero partials counts as plain.
- **U1-1 and U1-2.** Tests now reach the size on both live routes, the
  species message, the given precision of a dual and the live PTC link.

U1 found one numeric line that changes status. Two PTC cavities with
the abstract `numeric_type = AbstractFloat` used to stop in
`eps(AbstractFloat)`. They now track and equal the Float64 pair.

## Controls

The five [testsets](todo_dual_chain_2027_01_02_evidence/testsets.txt)
pass 596 assertions. All five fail on the base source, from
`Float64(::Dual)`. Seven mutants of the rule each fail the fifth
testset, including the 1e-10 comparison with the carried size. New
limits are 16 eps for values, 1e-9 for first derivatives against
central differences and 1e-7 for second ones. No existing tolerance
changed.

The [numeric records](todo_dual_chain_2027_01_02_evidence/numeric.txt)
print every coordinate in hexadecimal and every refusal as text. All
119 cases are identical before and after. A live turn allocates the
[same bytes](todo_dual_chain_2027_01_02_evidence/live_cost.txt), zero
for the check itself on short lines. The digest that MPI ranks compare
takes about 200 B more per station and turn (U1-5).

## Neighbours

### Plain references

**Confirmed, minor.** `ReferenceParticle` stores Float64. A dual `E0`,
`gamma0`, `mc2` or `charge` stops in a bare `MethodError` at
`src/beam/reference.jl:137`, even with zero partials. So do the removed
`beta0` spelling (`rf_cavity.jl:561`) and a dual `gamma0` in a cavity
typed Float64. OCT-DUAL-REFERENCE-INPUT keeps them.

### Complex strengths

**Confirmed, minor.** A strength of `0.01 + 1e-30im` stops the thin
ring cavity in `_attach_survey` (`rf_cavity.jl:1223`) and the
accelerating one in `isless`. The finite cavity tracks it. Both stop
before the chain, as on the base. OCT-COMPLEX-CAVITY keeps them.

### Long lines

**Confirmed, minor, on both trees.** The live check walks a tuple of
links. It allocates nothing at 31 cavities, 4560 B per turn at 33 and
40672 B at 40. OCT-CHAIN-ALLOCATION keeps it.

### Residues formed earlier

**U2-R2 and U2-R3, confirmed, minor.** Two kinds of correct line are
still refused, because the cancellation happened before the chain could
see it. One is `gamma0 = 293.1*m/m` on the strength route. The other is
a mixed derivative in `mc2` and the voltage of one station. The printed
remedy works for both. OCT-CHAIN-RESIDUE keeps them.

## Reproduction

Use Julia 1.12 from the root of the tree under test, with ForwardDiff
1.5 in a second environment as in the
[previous review](audit_todo_dual_cavities_2027_01_01.md#reproduction).

```bash
e=docs/history/todo_dual_chain_2027_01_02_evidence
export CUDA_VISIBLE_DEVICES="" JULIA_LOAD_PATH="$PWD:$env:@stdlib"
run() { julia --startup-file=no --project=. --threads=4 "$@"; }
run $e/verify.jl
for group in scale remedies neighbours; do run $e/review.jl $group; done
for probe in carried stress live_cost numeric numeric_ring matrix symplecticity; do run $e/$probe.jl; done
run test/run_extracted_testsets.jl "A cancelled derivative is judged by the terms that formed it along the whole chain"
OCTOPUS_EXTRACT_PRELUDE=$PWD/$e/mutant_loose.jl run test/run_extracted_testsets.jl "A cancelled derivative is judged by the terms that formed it along the whole chain"
```

Run `numeric.jl`, `numeric_ring.jl` and `live_cost.jl` on the base as
well, and compare. The [replay](todo_dual_chain_2027_01_02_evidence/review_after.txt)
of the leads has its [state before the repair](todo_dual_chain_2027_01_02_evidence/review_before.txt).
On the base `verify.jl` [stops at its first line](todo_dual_chain_2027_01_02_evidence/verified.txt).

## Checks and limits

Everything ran on the CPU with four threads and Julia 1.12.4.

- `Pkg.test` with `only=` ran the core sweeps and eight files on this
  source. They are `turn_modulation`, `reference_preparation`,
  `ptc_elements`, `beam_reference`, `strong_beam_scales`,
  `task_selection`, `strong_strong` and `elements_tracking`. All 575
  testset units ran exactly once without a failure. Every testset that
  needs CUDA was skipped, and 21 suite files did not run.
- `validate_element_metadata()` and both `element_help` forms pass for
  the four cavity kinds, the registry snapshot is unchanged and the
  [symplecticity contract](todo_dual_chain_2027_01_02_evidence/matrix.txt) passes.
- `validation/tracking_backend_consistency.jl` passed its CPU legs on
  this source, with 311 bitwise instances in each precision. Its CUDA
  legs were skipped. They and the full four-thread gate with CUDA
  active are owed before the push.
- U2 did not review the final rule. Twelve of its probes were rerun on
  it instead. Nine finished unchanged, and every wrong derivative they
  construct is refused. One finished after its call of an internal
  helper was adapted. Two stop at such a call, because the argument
  list changed.
- A referenced `Beam` with dual coordinates still fails earlier, in its
  factors. OCT-DUAL-BEAM keeps that, so these tests put a reference in
  scope directly.
- The refusal of a dual station before a collision was read, not run.
- MPI was not rerun after the repair. U1 ran the seam testset at one to
  four ranks on the candidate.

## Ledger archive

| Item | State | Completion test | Source |
|---|---|---|---|
| Dual fields in a cavity reference chain | Closed | Track two thin RF cavities with dual strength at fixed gamma0 and a static or live phase. Check the compiled and live reference comparisons against numeric tasks. Include mismatched energies and an accelerating link. Preserve sensitivity or give a targeted refusal. | [Chain check](audit_todo_dual_cavities_2027_01_01.md#reference-chain) OCT-DUAL-REFERENCE-CHAIN |
