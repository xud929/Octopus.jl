# Neighbour audit of turn values, stage 1b

## Scope and result

This targeted review covers the stage 1b diff from `308afd66`, the
neighbours sharing its constructors, caches, binders and wrapper walks,
and the tests that exercised or refused those paths. Octopus compiles
element descriptions into numerical maps. The task then binds line
geometry, reference and loss storage. A turn plan must reproduce the
map **after** those bindings and validate a whole turn before its first
particle moves.

The [stage record](turn_values_stage1b_2026_12_21.md) gives reproduction
commands, numerical results, timing and the remaining limits. The scope
excludes changing the physics of the maps, a new reference model, noise
migration, placement or survey variation, a new recording format, solver
algorithms and a general audit of the repository.

The independent reader inspected changed lines and immediate neighbours
in two passes. [U1](audit_turn_values_stage1b_2026_12_21_unit_reports/U1_report.md)
covered task and reference binding. [U2](audit_turn_values_stage1b_2026_12_21_unit_reports/U2_report.md)
covered magnets and maps and rechecked the first corrections. The reader
did no execution. The coordinator checked the leads against source and
ran the [failing controls](turn_values_stage1b_2026_12_21_evidence/red.txt)
and the corrected blocks. The tables below give the targeted source
coverage. Paths in the first column are under `src/`, and test paths
are under `test/suite/`.

## Coverage and verification

| Source paths and depth | Contract, check and outcome |
|---|---|
| `tasks/turn_plan.jl:9–173`, `knowledge/Knowledge.jl:511–519,3384–3439`, `elements/beam_line.jl:1307`, `templates.jl:229–261`, `floor_plan.jl:57–110`. Coordinator traced the admission and fold paths, including line and placement overrides. | T1, T8. `turn_modulation.jl:4571–4759,4815–4860` starts from every registered kind, asks the actual method table for coverage, and compares both directions with the fields on successful replays. The nominal, live and restored fields are compared at zero tolerance with independent numeric task binds. Aliases are checked at their folded slot. The new coverage would previously have skipped every missing method. |
| `elements/lattice_magnets.jl:1070–1128,2945–2956,3329–3460,4185–4493`, `thin_elements.jl:584–616`, `solenoid.jl:580–674,721–768`. Magnet implementer inspected the numerical constructors, terminal branches, design memo and device entry. Coordinator traced the changed calculations, variant selection and warnings. | T1, T10, T11, T15. `elements_tracking.jl:11310` onward compares normal and skew slots, zero and nonzero orders, changed potential, geometry, fringe and design routes. The CUDA test compares an independently compiled numeric CPU sequence with the live CUDA task through the G reader. The independent coefficient hashes and nine-column replay are in the stage record. |
| `elements/linear_maps.jl:41–42,478` onward, `chromaticity_kick.jl:87–92,122–196`, `radiation.jl:236–254,311–471`, `lorentz_boost.jl:225` onward, `patch.jl:279–312`. Map implementer inspected construction and tracking contracts. Coordinator compared the shared numerical builders, tuple lowering, guards and probe results. | T1, T9, T15. `element_constructors.jl` and `emittance_interface.jl:826` onward cover both forms of coupling, RNG ownership and draws, alternate radiation methods, fixed flags, mixed tuples and pre-conversion emittance refusal. [Map tests](turn_values_stage1b_2026_12_21_evidence/maps.txt) include static neighbours. |
| `elements/rf_cavity.jl:421,1444–1555,1779–1827`, `ptc_finite_length.jl:450–459,590–610,653–675`, `tasks/Tasks.jl:1610–1656,2645–2665,3579–3626,3750–3857`, `tasks/strongstrong/interface.jl:3984–4002,4069,4703,5536`, `tasks/turn_plan.jl:296–380`. Coordinator traced both task types, split and repeated placements, bare and beam-backed windows. | T1, T4, T8, T15. `reference_preparation.jl:357–424,1899` onward and `ptc_elements.jl:419` onward cover the reference, adjacent pairs of mixed input precision, retained single-pass restriction, zero turns, task receipts, artifact and beam exit. |
| `elements/aperture.jl:269–290,510–591`, `tasks/Tasks.jl:1293,3355–3415`, `tasks/turn_segments.jl:80–98`, `elements/turn_modulated.jl:1515–1540`, `contracts/rounding_reader.jl:1037–1053`. Coordinator re-walked the bind, adaptation and survival paths. | T9, T11. `turn_modulation.jl:4760` onward checks two aperture ids through nested frames, counters and recorded rows on CPU and CUDA. A nominal magnet lost inside a frame was absent from the survival list on the [first run](turn_values_stage1b_2026_12_21_evidence/red.txt). The [rerun](turn_values_stage1b_2026_12_21_evidence/integrated.txt) retained the placement and the nominal survival value. |
| `elements/linear6d.jl:653–681`, `strong_beam.jl:3158–3361`, `knobs/turn_values.jl:243–311`. Coordinator traced shared handles and unchanged arithmetic. | T1, T9. The original seven kinds now use numeric task binding in the same sweep as the new ones. Separate checks preserve static knob moves, beam identity, covariance construction, interrupted restoration and legacy noise products. |

## Findings and corrections

* U1-1. An empty window reported and applied a 10 MeV design gain at
  2.5 GeV. Both task routes now keep the entry energy through the artifact,
  receipt and beam transition. No change to the single-pass rule.
* U1-2, U1-4, U1-5, U1-7. Check the nominal aperture after narrowing,
  validate a deferred particle on a bare compile and identify a line's
  own moving placement before knob resolution. A live Float64 input now
  participates in RF promotion before a 1,300,000,001 Hz integer can
  lose 1 Hz. The first promotion test asked for row two of a one-row
  table. The corrected two-row test showed eight actual mismatches.
* U1-3, U1-6, U2-4. The first correction covered fixed-energy beams and
  bare lines. The second pass reproduced a missed program case. The
  comparison now uses the actual preceding exit and both precisions,
  including a physical PTC cavity. A beam supplies the entrance, and
  species is checked separately. The unchanged relative bound is
  `1e-10 + 4max(eps_previous, eps_current)`. With gamma 3, opposite
  displacements of 2.4e-10 each give 1.6e-10 relative separation.
  Checking each against 3 separately accepted both. The new adjacent
  check refuses the pair, and a Float32 upstream declaration allows the
  same precision margin as independent numeric construction.
* U2-1, U2-2. The sum of two finite strengths can overflow, as can
  the curved potential and an active SAD fringe extent. The turn path
  checks the derived values. Both numeric and live SAD inputs are checked
  on each enabled face. The first gap-free control raised an internal
  shape error because `(12f)g` produced NaN at zero gap. A second, with
  nonzero gap, passed silently. The curved solenoid now checks
  `abs(T(L)*T(ks))/(2nst)` before tracking. The raw and override routes
  had admitted a Float64 value just below 2 that the kernel read as
  exactly 2 in Float32, at the divergent boundary for unit length and one step.
* U2-3, U2-5. A program recompile emitted both a solenoid warning and
  an inert-fringe warning twice. Carry their flags by placement and kind
  within a window. Reset them at the next window. A turn-valued radiation
  flag now fails by name before an RNG id can be claimed.

The [first corrected blocks](turn_values_stage1b_2026_12_21_evidence/check-edges.txt)
passed 139 assertions. The [second pass](turn_values_stage1b_2026_12_21_evidence/review-edges.txt)
passed 145, including repeated U1 checks. These were extracted runs,
with CUDA hidden. Imports unavailable to each runner are named in its log.
The [static extreme probes](turn_values_stage1b_2026_12_21_evidence/limits-verify.txt)
and [raw tuple control](turn_values_stage1b_2026_12_21_evidence/raw-shape.txt)
remain separate ledger items.

## Formula checks and limits

The reference definition gives `p0c = beta0 * gamma0 * mc2`. Dividing
the synchronous gain `qV cos(phase)` by `mc2` gives
`gamma1 = gamma0 * (1 + strength * beta0 * cos(phase))` for
`strength = qV/(beta0 * E0)`. The momentum ratio is therefore
`beta0 * gamma0 / (beta1 * gamma1)`. The map uses its tracking type.
The task calculates each exit in Float64 from the compiled entry values.
This is the existing [single-pass convention](../theory/rf_cavity_and_reference_energy.md#6a-why-the-cavity-must-not-hold-an-energy).
The review checked the implementation against these identities. It did
not rederive the magnet Hamiltonian, the Gaussian collision model or
the radiation distribution. The preservation, performance and gate
limits are in the stage record and the carrying commit.
