# API and reference interface design review 2026 11 30

## Outcome and scope

The owner requested a staged design note, explicitly choosing implementation
later. This pass produces
[`api_reference_and_task_interfaces.md`](../design/api_reference_and_task_interfaces.md),
its index entry and the live implementation ledger. No source, test,
environment, benchmark or generated registry file is changed. Octopus remains
the existing spec-to-runtime accelerator framework, with weak-strong Gaussian
tracking and strong-strong solvers on CPU, CUDA and supported MPI routes.

This is a scoped design/consistency review under the public-documentation and
targeted-neighbour-audit rows of `AGENTS.md`, not a repository-wide physics
audit. The primary auditor directly inspected the surfaces below; no delegated
findings are used. Depth is targeted at constructors, ownership, compilation,
execution and persistence seams. Solver kernels were not re-derived. The
unchanged-code preservation claim for this batch comes from its markdown-only
diff; performance measurements of future implementations are stage 0 work,
not a result of this note.

Source revision inspected: `72ecc84` (`feat(madx): translate source lattices
into native julia`). Source anchors below refer to that revision. The initial
worktree was clean and the active branch was `main`.

## Coverage and traceability

| Design requirement | Source inspected directly, targeted regions | Adjacent verification/persistence surface |
|---|---|---|
| Uniform constructors and inferred harmonics | `src/elements/crab_cavity.jl:73` keyword forwarding and parametric constructors; `src/knowledge/Knowledge.jl` spec construction, metadata and `compile_runtime`; `src/elements/templates.jl` template rebuild | Friendly-class reconstruction in `test/suite/legacy.jl`; metadata-derived help and TOML. |
| Shared emittance meaning | `src/beam/Beam.jl:1249` normalization and initialization; `src/elements/radiation.jl:61`, compilation at 175, excitation coefficients; `src/knowledge/LinearOptics.jl`; `src/analysis/twiss_dispersion_analysis.jl` covariance convention | Existing optics, Beam refusal and radiation tests; CPU/CUDA RNG order and parameter effectiveness. |
| Single beam reference | `src/beam/Beam.jl:48`, 597, 1292 physical storage and conversion; `src/lattice/Lattice.jl:81`, 184 reference fields and radius | `src/tasks/Tasks.jl:1152` weak-beam factors; `src/elements/strong_beam.jl:344`; `src/tasks/strongstrong/slicing.jl:127`; population reads in PIC/spectral and contracts found by full-source grep. |
| Reference transition timing | `src/tasks/ReferenceRamp.jl:273`, 283 and admission/cache checks; `src/elements/rf_cavity.jl:541`, 842, 1219; `src/tasks/Tasks.jl` reference chain and segment updates | `docs/theory/reference_ramp.md` sections 1–2; RF/slip design context; `validation/reference_ramp.jl`; accelerating-cavity and reference-chain test inventory. |
| Reuse modulation | `src/elements/turn_modulated.jl:1425`, update/realize and 1545 line update; device adaptation in `src/track/phase6d_track.jl`; `TrackingContext` | Modulation design/recording rules, nested wrapper adaptation, small/large host plan and allocation tests. |
| Omit composition holes | `src/elements/beam_line.jl` child admission and composite compilation; `src/tasks/Tasks.jl:953` input normalization and runtime walker | `test/suite/machine_composition.jl`, survey, aperture/collision walkers, physical assembly boundaries. |
| Lattice identity and inputs | `src/lattice/Lattice.jl:350`, construction, equality/hash and forwarding; `src/lattice/Machine.jl` name lookup and root validation; `src/lattice/overrides.jl:53` | `src/lattice/toml.jl:1600`, split/include composition design, `src/lattice/madx_translate.jl:687`, 798 emitted/returned lattice. |
| Attachment dependency order and reference persistence | `src/Octopus.jl:93–116` include order; `src/lattice/saved_data.jl:257–265` registered codecs | Reference definition in `Lattice.jl`, Beam's lack of a Lattice dependency, existing TOML reference codec and saved knob-root provenance. |
| Default beam resolution and explicit task selection | Tracking task construction, `_task_machine`, execution and caches in `src/tasks/Tasks.jl`; `src/tasks/strongstrong/interface.jl:2684`, 2838, 2843, 2878 | Per-beam loss ownership, turn continuation, artifact admission, existing coordinate-view/concurrency lessons, Machine provenance. |
| Preservation instruments | Headers and configuration of `profiling/benchmark_track_cpu.jl`, `benchmark_collide_cpu.jl`, `benchmark_machine_description.jl`, `machine_description_parity.jl` | Fixed points, warm task caches, coordinate digests, atomic-noise control, actual `execute!` consumer. No benchmark executed in this documentation pass. |

Read the documentation/commit guides and the current experiences and audit
protocols. Consulted the current API entry points, docs index, relevant TODO
rows, composition/large-lattice designs and the historical full audit's
scope/open-queue sections. Historical measurements are context, not new
measurements or evidence that the current tree has a defect.

## Findings and design corrections

1. **Constructor gap is narrower than the initial question.** The all-keyword
   crab spec already accepts `frequency` with explicit `N`. Missing forms are
   inference of `N` and a keyword-frequency forward on the `{N}` convenience.
   The design preserves the working route and uses the registry to find
   siblings; it does not replace validated construction with a raw dictionary.
2. **Radiation `emit` has no runtime consumer today.** The constructor warns
   about unknown descriptive metadata, and compilation leaves excitation
   disabled. Stage 3 must add schema, realization and effectiveness tests
   together. This is planned new input support, not a claim that the current
   implementation already uses emittance.
3. **The proposed reference already has the derived quantities.** No second
   energy/species type is needed. The design retires duplicate storage, while
   retaining population provenance, coordinate-only beams and runtime numeric
   conversions. This also avoids silently changing missing-population admission.
4. **Removing duplicate storage can remove a rounding boundary.** The beam's
   numeric reference is Float64 but its parameters are converted to the beam's
   coordinate type. IEEE Float32 rounding sends `275000000000.0` to
   `275000000512.0`, a difference of 512 eV. Reading the former directly in a
   solver is not the same arithmetic as reading its old typed parameters.
   The design requires preserving each consumer's conversion and association.
5. **RF-local and end-of-turn reference changes are different models in
   general.** The existing theory explicitly specifies a flat profile through
   a turn. `_acc_kick` already subtracts design energy and rescales; adding
   another boundary scale would apply it twice. Stage 6 first removes repeated
   compilation while preserving the old model. Cavity-local ring ramping is
   deferred unless a separate equivalence/physics argument validates it.
6. **Reference removal reaches beyond tracking.** TOML, `ReferenceRamp` hooks,
   MAD-X translation/emission and analysis inputs need an explicit design
   reference after `Lattice.reference` disappears. Saving selected design data
   is compatible with one authoritative live beam reference; silently dropping
   old file context is not. Stage 4 owns the versioned migration.
7. **Named construction can change paths even with identical maps.** An
   explicit named composition differs from the old two-name Lattice record.
   Adoption must be explicit, old mismatched names need a migration choice,
   and observers/selector paths need checks separate from coordinate digests.
8. **A shared lattice is not a shared beam.** Same-lattice strong-strong task
   construction remains legal. Missing/default-beam and same-storage checks
   belong to execution after both slots resolve, before any mutation. Mutable
   runtime diagnostics must also remain per beam when source specs are shared.
9. **Current long-line preparation is not universally allocation-free.**
   `update_line` has a bounded host fallback above the fusion limit. The new
   reference protocol must preserve that architecture and measure its scaling,
   not extrapolate the small-tuple zero-allocation promise to whole machines.
10. **Retiring sigma must not change default ensembles.** Omitted Beam scale
    currently gives unit position sizes. Omitted radiation sigma disables
    excitation despite the requested flag's default. The note makes both
    migrations explicit and keeps the legacy arithmetic until retirement.
11. **The attachment changes the include dependency.** Lattice currently loads
    before Beam, while Beam needs the reference type defined in `Lattice.jl`.
    A typed, replaceable beam slot requires separating that reference definition
    and ordering reference, Beam, Lattice after their prerequisites. Neither a
    slot specialized to `Nothing` nor hot-loop dispatch through `Any` satisfies
    the intended interface and preservation requirements.
12. **Saved data does not yet encode references.** The explicit registered
    codecs cover the optics types, not `ReferenceParticle`. The initial draft
    said to preserve the design reference in saved data without naming that
    prerequisite. Stage 4 now requires its codec/reconstructing representation,
    including entered energy key, knob expressions, roots and precision.
13. **Live-reference bookkeeping can change a ramped weak-strong result.**
    `ReferenceRamp` documents frozen `BeamParams.E0`; its action changes the
    coordinates and knob, while `_strong_beam_factors` continues reading the
    construction energy. The initial draft treated current-energy kick scaling
    as an automatic benefit of bookkeeping. That is not output-preserving:
    the denominator in `_strong_beam_kick_scale` changes. Stages 0 and 6 now
    require quantifying and separately deciding that correction; stage 4 keeps
    the legacy adapter until all evolving consumers can migrate together.
14. **Zero harmonics are a distinct explicit input.** The existing constructor
    and runtime loop admit `N=0`; requiring a positive count during inference
    would remove an identity map. The design preserves explicit zero and
    requires an explicit count when every supplied collection is empty.

These are design constraints and corrections, not source fixes. Existing
physics and acceptance policies remain in force until the corresponding
implementation stage is authorized and completed.

## Executed investigation

The host probe used Julia 1.12.4, four Julia threads, `using Octopus`,
`CUDA.functional() == true`, device `NVIDIA RTX 4500 Ada Generation`.
The command was `julia --startup-file=no --project=. --threads=4 -e '<probe>'`;
the substantive probe can be reproduced as follows:

```julia
using Octopus
import CUDA
println((VERSION, Threads.nthreads(), CUDA.functional()))
CUDA.functional() && println(CUDA.name(CUDA.device()))
for (label, f) in (
    (:explicit, () -> ThinCrabCavitySpec(; frequency=1e8, N=2, strengthX=(1.0, 0.5))),
    (:inferred, () -> ThinCrabCavitySpec(; frequency=1e8, strengthX=(1.0, 0.5))),
    (:typed_keyword, () -> ThinCrabCavitySpec{2}(; frequency=1e8, strengthX=(1.0, 0.5))))
    try
        println(label, " N=", f().N)
    catch err
        println(label, " ", typeof(err))
    end
end
spec = LumpedRadSpec(; damping_turns=(1000.0, 1000.0, 500.0),
                    optics=LinearOptics(; beta=(1.0, 2.0, 3.0)),
                    emit=(1e-9, 2e-9, 3e-5))
println(compile_runtime(spec).is_excitation)
println(fieldnames(typeof(ReferenceParticle(:electron; E0=1e10))))
println(ismutabletype(Beam))
```

Recorded results: explicit `N=2` succeeds; omitted `N` gives
`UndefKeywordError`; `{2}` with keyword frequency gives `MethodError`;
radiation warns for unknown `emit` and prints `false`. Reference fields are
`(:charge, :mc2, :energy_index, :E0, :p0c, :gamma0, :beta0, :brho, :r0)`;
Beam mutability prints `false`.

The first precision probe used `1e10`, which is exactly representable in
Float32 and showed no change. It was not a witness of the precision risk.
The independent IEEE conversion above used Python's standard `struct`:
`struct.unpack('f', struct.pack('f', 275e9))[0]`, producing
`275000000512.0`. The risk itself follows from the inspected Julia conversion
`BeamParams{T}(T(charge), T(mc2), T(E0), T(r0), T(npart))`.

### Neighbour probe after the first fast lane

The same four-thread host ran the following script after the suite exited,
with `julia --startup-file=no --project=. --threads=4 <script.jl>` (exit 0).
The scale probe uses the same `_strong_beam_factors` scope as Beam execution;
the accepted executions also demonstrate the continued-window path.

```julia
using Octopus

empty_cavity = compile_runtime(ThinCrabCavitySpec(; frequency=1e8, N=0))
coordinates = (1.0, 2.0, 3.0, 4.0, 5.0, 6.0)
println((explicit_zero_harmonics_identity=empty_cavity(coordinates...) == coordinates,))

@knob api_review_ramp.E0 = 2.5e9
ref = ReferenceParticle(:proton; E0=@knob_expr(api_review_ramp.E0))
policy = CPUThreadsExecutionPolicy(threads=1)
beam = Beam(16, policy; reference=ref, npart=1e10,
            sigma=(1e-3, 1e-3, 1e-2), rng_id=9876543)
strong = GaussianStrongBeamSpec(; charge=-1.0, npart=1e9,
    beta=(1.0, 1.0), sigma=(1e-3, 1e-3), ns=1, sigz=1e-2)
ramp = ReferenceRamp([2.5e9, 2.6e9, 2.7e9]; reference=ref)
task = TrackingTask((strong, ramp); policy)

function scale(spec, beam)
    Base.ScopedValues.with(Octopus._STRONG_BEAM_FACTORS => Octopus._strong_beam_factors(beam)) do
        compile_runtime(spec).thin.kbb
    end
end

initial_scale = scale(strong, beam)
for window in 1:2
    entrance = knob_value(ramp.knob)
    used_scale = scale(strong, beam)
    execute!(task, beam; turns=1)
    println((window=window, entrance_E0=entrance, exit_E0=knob_value(ramp.knob),
             beam_E0=beam.params.E0, saved_reference_E0=beam.reference.E0,
             compiled_kbb=used_scale, expected_current_kbb=initial_scale * 2.5e9 / entrance))
end
```

Explicit zero harmonics printed `true` for exact coordinate identity.
Both one-turn windows executed successfully. The measured energy/scale rows
were:

| Window | Entrance knob E0 (eV) | Exit knob E0 (eV) | Beam params and saved reference E0 (eV) | Compiled kbb | Same formula at current entrance E0 |
|---|---:|---:|---:|---:|---:|
| 1 | 2.5e9 | 2.6e9 | 2.5e9 | -5.759858187530168e-10 | -5.759858187530168e-10 |
| 2 | 2.6e9 | 2.7e9 | 2.5e9 | -5.759858187530168e-10 | -5.53832518031747e-10 |

The second scale's magnitude is 4% larger than the same expression at the
current reference energy. No tolerance is needed to establish the unchanged
inputs; this is not a numerical-agreement test between physics models.
The existing ramp TODO row now records the scope decision required for this
change. No correction was made to the runtime.

## Formula and contract review

The emittance-to-size relation follows from the decoupled Twiss covariance's
position diagonal, `Sigma_qq = beta * emit`; it does not identify projected
sizes after coupling or dispersion. The reference scaling follows directly
from `px=Px/P0` and `1+delta=P/P0`. Moving that scaling through a downstream
map requires transforming the map by conjugacy. These algebraic checks support
the scope boundary; they are not a derivation of a new ring timing model.

Existing normalization, accelerating-cavity, reference-chain, metadata and
effectiveness consumers were inspected or inventoried as shown above. This
pass adds no contract or test and claims no new implementation contract as
satisfied. Stage checklists require executing numerical and consumer-boundary
checks when implementation begins.

## Checkpoints, neighbouring audit and delivery

The documentation batch runs the fast lane, then the scoped neighbouring
audit of the note against its unchanged consumers. Any resulting edits receive
a fresh fast lane before local commit. The initial draft incorrectly applied
the future implementation's full-gate rule to this markdown-only batch. The
owner's follow-up about the unnecessary gate corrected that scope: this
delivery follows the markdown-only fast-lane rule in `AGENTS.md`. No full gate
was started. Final receipts and skipped checks are recorded in the local
commit message.

The initial fast lane completed with exit 0 in 2624.331 seconds, Julia
1.12.4, four threads, CUDA active on the NVIDIA RTX 4500 Ada Generation.
It reported 584 testset summaries: 161497 passes, zero failures/errors and
four broken/skipped assertions. All suite files ran; no `only=` selection was
used. The log SHA-256 was
`0af03d4349c0df67f1c559ed4cd28a34f5e82c91655e2c3c88f156ce065ea20c`.
One timing cell was interrupted by a world-age warning; its 144 passing
assertions were recovered from the intact count columns. The counts include
that row, rather than silently dropping it from the receipt.

The 19 heavyweight sections explicitly skipped by this lane were:

- `Element parameter effectiveness`.
- `Solver option effectiveness`.
- `script mode picks up the ForwardDiff rules`.
- `ForwardDiff differentiates the lattice`.
- `Curved frame x transverse field: every routing is a gradient`.
- `Every example script runs against the current interface`.
- `Turn modulation: the one-particle probe, two-rank arm`.
- `The multi-process seam runs under an MPI launcher`.
- `The developer harnesses run divided under an MPI launcher`.
- `Contract coverage guards: declared kinds, solver tree, broken baselines, unrun contracts`.
- `Lattice cells track and stay symplectic`.
- `CUDA GaussianPIC coupled subtraction matches CPU`.
- `Machine description: the effectiveness contract's expression arm`.
- `Physics contracts`.
- `PIC green_type=:lattice`.
- `Green-cache expansion preserves the grid alignment its kernels require`.
- `PIC-family luminosity returns Float64 on every backend and precision`.
- `CUDA-requiring validation scripts run in the gate's CUDA arm`.
- `MAD-X source and emitted Julia agree with stored PTC tracking, survey and Twiss`.

The four additional broken/skipped assertions were two existing expected
failures for invalid `misalign_convention` inputs in **Misalignment maps**;
one fast-lane effectiveness skip in **Turn modulation: the RF cavity by the
same wrap**; and the explicit line-kind construction skip in **Machine
description: every registered kind expands through @elements, derived from
the registry**. CUDA tests that this lane admits executed; the separately
gated CUDA validation scripts did not. The full gate retains all its authority.

The post-checkpoint neighbour audit re-walked constructor normalization,
Beam/weak-strong factor reads, ramp action/admission, module include order and
saved-data codecs against the note. The focused probe above confirmed the
zero-harmonic identity and accepted ramp continuation with frozen factors.
The audit corrected the initial note's implicit codec assumption and automatic
live-scale preservation claim, and added the staged ownership activation and
attachment type constraints. The TODO row retains the separate physics
correction instead of disguising it as an API refactor.

No other unresolved contradiction was found within the inspected scope.
Runtime code and its contracts remain unchanged. The final documentation
receives a fresh fast lane before its local commit; the commit message records
that receipt. The full-gate sections listed above remain unrun for this
documentation batch and are owed by the later implementation campaign. No
successful gate is inferred from a scheduled command.

## Remaining work and limits

All implementation stages remain open in `docs/todo.md`. Runtime/performance
equivalence of those future changes is unverified. No new beam checkpoint,
stateful modulation restart, strong-strong ramp support or cavity-local ring
model is implemented or certified here. No external-code comparison or new
benchmark was run for this documentation-only change. The current public API
documentation and registry intentionally continue to describe implemented
interfaces; the new note clearly labels its examples as proposed.
