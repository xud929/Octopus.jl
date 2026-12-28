# Gaussian field accuracy and speed, 2026-12-28

The owner approved starting the expanded campaign in a fresh session
after a local handoff commit. Accuracy and speed carry equal weight.
Users should be able to choose between useful validated methods and
understand the trade-offs through the existing Octopus schemas and
inquiry interfaces. No method, speedup or closure is claimed here.

## Scope and ledger accounting

The [opening ledger](https://github.com/xud929/Octopus.jl/blob/377fe2e186baa5aa790983a3336462360ae0c4f6/docs/todo.md#L30-L72)
at `377fe2e1` has 43 rows and three separate study questions. Use these
pinned line numbers throughout. Confirm each premise on the working tree.

| Opening line | Work and evidence required for closure |
|---|---|
| 30 | Resolve the Float64 near-round Faddeeva subtraction error through η around 0.1, including the round-at-IP cases and covariance response. |
| 31 | Resolve the deep-core error for a wide beam, including 2 mm at η = 0.005. Recheck the old 1 mm controls and where the core guard changes. |
| 45 | Complete all four `measure_execution` follow-ups, items 5, 7, 6 and 8, with the existing report and ranking behavior verified. |
| 40(1) | Evaluate fixed-interval Gauss–Legendre quadrature, including response, flat beams and GPU cost. Record the adoption decision separately from the measurement. |
| 41(9) | Make the extracted transition test work on its own. Exercise the two file-level constants, show the old standalone failure, and recheck parser and suite layout coverage. |
| 41(10) | Reassess the Float64 force gate over the enlarged domain and with fault injection. Retain or justify a change with measured margin. |
| 41(11) | Compare optimal switching regions for force and response separately, including η = 0.0003. Preserve continuity of the potential and its derivatives. |
| 41(15) | Verify convergence of the 25-term BigFloat moment calculation used in the reference. Check a longer independent calculation and bound the remainder. |
| 42(2) | Reproduce the CPU/CUDA Faddeeva difference at actual kick arguments, including (1.19732, 0.0264068) and neighboring representable values around modulus one. Check each against high precision and reconcile the stated scope of the accuracy claim. |
| 42(3) | Isolate the intermittent roughly 3 ms host delay. Distinguish setup, compilation, launches, device work and synchronization. Leave open if not explained. |
| 42(4) | Reproduce and attribute the reported 19–20% near-round GPU gain from the previous evaluator reorganization. Use the corresponding unfused and unrolled controls. |
| 51, Gaussian lead only | Isolate the flat-crossing cost in actual tracking with matched slice count, geometry and precision. The earlier 27.6 and 1.4 ns cases had different configurations. |
| 72(1) | Prototype weak-strong fusion of boosts, Gaussian slices and the one-turn map. Check luminosity state and outputs independently of coordinate agreement. |

This is **three whole rows and ten subitems within other rows**. Even
complete success would leave 40 rows. Keep the exact ledger titles that
rounding declarations use. A prototype or one improved metric cannot
close a numerical defect. Archive only verified closures and preserve all
unrelated subitems. Keep slicing fixed. The three slicing questions,
short-window cache design, mixed-precision PIC, thick quadrupole changes,
beam conversion and generator restart are separate.

## 1. Establish trustworthy comparisons

Start with `src/tasks/ExecutionMeasurement.jl`, the
[measurement history](gpu_segments_2026_12_08.md), the [rounding policy](../design/rounding_policy.md)
and the [split decision](../design/rounding_simplification.md). Capture
the current reports and rankings on copies of the same initial state.
Verify that measuring leaves the task, beams, RNG and artifacts intact.

- Retain a failing variant as an excluded row with its error and one
  warning. Rank only eligible successful rows. Test an unusable reference
  and an all-failed comparison so a missing reference cannot imply a match.
- Separate one-time setup and per-turn cost using at least two turn counts.
  Check the fit at a held-out count. Keep compile time distinct. Check
  `best` at short and long horizons and report uncertainty in unstable fits.
- Apply the existing generic G rule, 32 times the larger of envT and one
  in ulps of scale, to the default cross-backend comparison and to CUDA
  kernel splits. Measure envT on the same beam. Preserve explicit match
  rules and visible unjudged cases. Verify inside and outside the bound.
- Repair the standalone transition test before using it as a gate.
  The [earlier prelude](simplification_batch_s4_2026_12_13_evidence/W/probes/prelude_transition.jl)
  is a diagnostic control. The corrected test must work without it.
  Validate the high-precision reference independently before judging
  candidate arithmetic.

## 2. Compare Gaussian field algorithms

Read the [theory](../theory/near_round_bassetti_erskine_switch.md),
[Unit W](simplification_batch_s4_2026_12_13.md#21-unit-w-xhigh-the-float64-wz-sized-for-float64-the-near-round-calibration-the-wide-strong-beam)
and the [GPU experiments](faces_offset_horner_2026_12_13_evidence/H/report.md).
Trace the CPU and CUDA implementations in `src/elements/strong_beam.jl`
and `src/track/strong_beam_track.jl`, the shared Faddeeva function and
the two Gaussian solver families. Reproduce the current implementation
and the strongest existing alternative before timing a new candidate.

The [wide-beam probe](simplification_batch_s4_2026_12_13_evidence/W/probes/wide_beam_digits.jl)
and [direct integral prototype](simplification_batch_s4_2026_12_13_evidence/W/probes/near_axis_quadrature.jl)
use different error scales. Reproduce the 16- and 24-node force results
first. The [earlier report](simplification_batch_s4_2026_12_13_evidence/W/report.md#proposals-kernel-rewrites-not-made)
leaves response, very flat beams and GPU cost unmeasured. Compare the same
rounded inputs with an independent, converged high-precision calculation.
Keep reference and candidate quadrature errors independent.

Cover the axis, deep core, transition and tails. Include the 1 mm and
2 mm witnesses, round beams at the interaction point with nonzero alpha,
both sides of η = 0.2 and normalized core radius one, both blend endpoints,
flat beams and Float32 controls. Compare force, Hessian, principal
covariance response, longitudinal chain term, six coordinates and
symplecticity. Check continuity and first derivatives. Derive coupled
quantities from one potential. Reproduce the existing transition fault
injections. Preserve the 1,024-ulp bound for px and py and the core's
2,048-ulp bound for x, px, y, py and pz on their declared domains.
Do not widen a tolerance or declaration to make a candidate pass.

## 3. Measure speed and accumulated error

Use interleaved warmed runs on the same coordinates, method, stream,
slicing, geometry and physical settings. Measure CPU and CUDA separately,
including short and long runs. Record allocations, digests, device and
end-to-end timing distributions, launches, registers, spills, occupancy
and divergence. Include sorted and mixed radii and match the flat and
round controls. Use [the GPU survey](../../profiling/gpu_element_survey.jl)
and the [BBSCL timing comparison](bbscl_comparison_2026_11_22.md).
Test each evaluator with fusion both enabled and disabled. Preserve the
existing luminosity schedules and ownership semantics.

Run an end-to-end case for weak-strong tracking, Gaussian strong-strong
collisions and Gaussian-subtracted PIC. Check the analytic add-back in
the last case. For the strongest candidates, track identical particles
over many turns and compare accumulated tune, emittance and luminosity
where defined, losses, six coordinates and time per turn. Report each
regime separately. Do not average away a regression on flat beams.

Before ranking candidates, state the physical tolerances, repeat counts,
timing uncertainty and criterion for a meaningful slowdown. The owner
has not specified a numerical slowdown budget. Do not invent one as an
owner decision. A new default would need improved difficult cases,
preserved accuracy elsewhere and no meaningful slowdown in representative
CPU and CUDA use. Keep the current default during this campaign.

## 4. Conditional user choice and discoverability

If accuracy and speed favor different methods, retain useful alternatives
only in their validated domains. The proposed keyword is `field_evaluator`
on `GaussianStrongBeamSpec`, `GaussianPoissonSolver` and
`GaussianPICPoissonSolver`. For Gaussian PIC it selects only the analytic
Gaussian contribution. Keep `:standard` as the current default.
`:quadrature` is a candidate. Defer `:auto` until there is measured
evidence for its selection rule. Reject unsupported requests by name.
Any supported fallback must be explicit, tested and recorded. If no
alternative qualifies, publish the trade-offs and leave the API alone.

- Use **existing schemas**. Share the method definitions and descriptions.
  Use `ParamMeta` and `parameter_schema` for the element and
  `SolverOptionMeta` and `solver_option_schema` for solvers. Avoid a
  separate registry or a new help command.
- Document the choices in Julia docstrings, `element_help` and
  `solver_help`, including examples, defaults, validity, precision and
  backend limits, accuracy, measured cost and guidance for choosing.
  Link the measurements and distinguish hardware-specific observations.
- Show configured values through `solver_configuration` and
  `solver_help(solver)`. Use `configuration_report` to explain task
  applicability and what can be resolved before tracking. When live
  slices determine the selection, make that limitation visible.
  Record requested and actual methods in execution receipts and run
  artifacts. Check readback, both slots and continuation.
- Verify defaults, invalid and inactive behavior, schema and help coverage,
  native snapshot round trips, and effectiveness at the actual evaluator
  on CPU and CUDA. Regenerate the registry snapshot. Keep device errors
  static and preserve the public option and solver boundaries.

The next session owns CI 558 verification first and may begin this work
without another scope interview. The owner requested a local handoff
commit. A future production default change and a push of the next
implementation batch were not separately authorized by that request.
