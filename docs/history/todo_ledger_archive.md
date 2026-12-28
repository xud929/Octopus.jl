# TODO ledger archive (frozen 2026-08-16)

This is the complete TODO file as it stood on 2026-08-16, frozen verbatim when
the live ledger was restructured into three documents:

- [`../todo.md`](../todo.md) now carries ONLY unfinished work;
- [`../experiences.md`](../experiences.md) carries the recurring lessons this
  record taught, distilled and grounded in the incidents below;
- everything else — closed rows, campaign narratives, measurements, wrong
  turns and the corrections kept beside them — lives HERE, unchanged, with
  every U-number and row text intact, so code and test comments citing a
  "todo row" resolve against this file.

The handful of rows still open at the freeze exist twice: live copies in
`../todo.md` (which will evolve), frozen copies here (which will not). Nothing
in this file should be edited; it is history, and its wrong claims are kept
readable next to their corrections on purpose. (One mechanical exception was
applied at the freeze: relative links were retargeted for this file's new
location under `history/` — path adjustment only, no content change.)

---

# TODO

> **Read this first.** Most of this file is a record of *completed* work kept for
> its measurements and its wrong turns — it is closer to a lab notebook than a
> backlog. Scanning headings will not separate open from closed, because most
> sections describe finished programs. What is actually open is listed here.
>
> ## Open work, most actionable first
>
> **Nothing actionable is queued: every remaining open row is blocked or
> heavy.** U4-1 closed 2026-08-16 (survivable corner probe + NaN-aware
> comparator; the aperture half of the effectiveness contract can finally
> fail, and its can-fail control is in the suite). U9-2 closed 2026-08-15
> (all 23 body keys on all six lattice-magnet kinds, 83 new entries
> checked). The remaining rows and what they wait on: U4-18/U12-8
> (constructor-keyword introspection), U12-6 (semantic checking), and the
> Bmad reference cases (five riders, one Bmad-in-the-validation-path
> setup closes all of them). Watch-only: the CI segfault flake tally.
>
> Orientation notes for a fresh session: the CI-segfault row is a WATCH
> (a flake-tally ledger since the 2026-08-14 re-float), not a work item;
> the 2026-08-14 campaigns (survey channel, F16 velocity slip, Scope B
> accelerating cavity, floor-plan survey, cavity-chain hardening, harmon)
> closed their rows below, with the audit trail in
> [`history/neighbour_audit_2026_08_14.md`](neighbour_audit_2026_08_14.md);
> the remaining open rows are blocked-or-heavy
> (U4-18/U12-8 on constructor-keyword introspection, U12-6 on semantic
> checking, and the Bmad reference cases — now carrying five riders — on
> a tool).
>
> | item | state | notes |
> |---|---|---|
> | ~~`loss_summary` into `TrackingTask` diagnostics~~ | **done (2026-08-02)** | Fired automatically at the end of every `execute!`: silent when nothing was lost, `stdout` per collimator otherwise, into the `loss_log` HDF5 when one was asked for, and a warning whenever `unattributed != 0` — including when the line has no aperture at all, which is the case nothing else would notice. `loss_report=false` skips the `O(N)` reduction itself rather than silencing it, so it switches off the detection too — no warning, no summary in the file — which is the trade for a caller stepping one turn at a time. Aperture **arc positions** now fill the `aperture_s` dataset `write_loss_record` had always accepted and nothing ever supplied. |
> | ~~`b0 == 0` runtime branch in `_body_step`~~ | **closed, and the framing was wrong (2026-08-02)** | It is not a curvature-adjacent test and not a candidate for the `curved` treatment: it is the **fast path** for every quadrupole, sextupole, octupole, multipole, drift and `:drift_kick` bend, i.e. the common case. What *was* wrong is what it appeared to be guarding — `_lattice_bend` formed `1/b0` and lost accuracy as `1.5e-16/b0`. That is now rewritten cancellation-free, so the branch is a speed choice rather than the only defined option. [`theory/lattice_hamiltonian_and_conventions.md`](../theory/lattice_hamiltonian_and_conventions.md) §5.2. |
> | ~~Beam line / sequence~~ | **done (2026-08-02)** | `BeamLine` in `src/elements/beam_line.jl`, per [`docs/theory/beam_line_composition.md`](../theory/beam_line_composition.md). Tracks identically to the equivalent bare tuple; girder rigidity measured at 0.0; registered like any other kind, so `element_help(:line)` works and `:line` is in the registry. A note on a wrong diagnosis kept visible: the obstacle was recorded as `entries` facing `ElementParameterEffectivenessContract`, and that was false — `_perturb_param` skips non-numeric parameters. The real obstacle was that the contract builds every kind by keyword while `BeamLine` was positional-only, and that a friendly constructor must be a *type*. Both one-line fixes. |
> | ~~Element names fleet-wide~~ | folded into the beam-line item | The aperture-only version served the single consumer that existed; the beam line is the second one, and naming is part of its placement model rather than a separate chore. |
> | BPM monitors | **decided and implemented (2026-08-02)** | An observer bound to a position, not an element — a misaligned zero-length element returns its input bit for bit, so the offset has nowhere to live in a map. `BPMObserver`, [`docs/theory/bpm_measurement_model.md`](../theory/bpm_measurement_model.md). Deferred within it: crunch, Bmad's error/calibration pairing, single-plane monitors, `n_sample`, and an identity scheme for observers. |
> | ~~Un-pin the remaining element runtimes from `Float64`~~ | **done (2026-08-02)** | Swept the whole element layer. Every runtime struct now bounds its number type at `Number` (or `Real` for the real-arithmetic kernels — `SpecialMath`'s Faddeeva takes `zr`/`zi` separately, so `Complex` there would be wrong). 19 parameter derivatives verified against central differences across 14 element kinds, guarded by a permanent sweep test. **The recurring bug worth remembering:** a numeric literal converted through `T` and then *compared* stops ordering the moment `T` is not real — `_curv_sin`, `_curv_vers`, `_atan_over`, `_sol_log_over_h` and `abs(hL) < pi/2` each needed `real(T)`. Still not differentiable, each for a reason rather than a pin: an aperture is a threshold test, the near-round beam-beam evaluator is calibrated per precision and says so, and `GaussianStrongBeamSpec`/`ThinStrongBeamSpec` take their precision as an explicit type parameter (`{T=Float64}`) by design. |
> | ~~RF cavity~~ | **Scope A done (2026-08-02)** | `ThinRFCavitySpec` in `src/elements/rf_cavity.jl` — **thin**, one localised kick, `L` buying drift space only (no transit-time factor, no RF focusing), the same standing as `ThinCrabCavity`, per [`docs/theory/rf_cavity_and_reference_energy.md`](../theory/rf_cavity_and_reference_energy.md). Non-accelerating, so the reference energy is constant and `phase = 0` is no net acceleration. Body written in `TIME_ENERGY` and conjugated by `convert_longitudinal`, so there is no beta factor in it; holds only dimensionless numbers, so nothing can disagree with `BeamParams.E0`. Verified: symplectic to 1e-14, kick exactly `qV sin/(P0 c)`, `ddelta/dpt = 1/beta` across proton and electron energies, and `nu_s` scaling as `sqrt(V)`. ~~**Scope B (accelerating) remains open**~~ — **closed (2026-08-14)**: `ThinAcceleratingCavitySpec` / `ThinAcceleratingCavity`, Bmad's `lcavity` with `phase = 0` on crest (cos body — the "different zero"). No energy stored, per §6a: the entry pair folds from `voltage`/`e0`/`mc2` at construction, the exit pair and damping ratio `rho = P0_in/P0_out` are DERIVED at compile (`_accelerating_exit_pair`, shared with the check), and `_validate_reference_chain` refuses a lattice whose declared references do not compose — declare-and-check, not store-and-repair. Exact: design particle to itself, zero voltage bit-identical, `px/py/p_t` rescaled by rho with `det J = rho^3` pinned by ForwardDiff, thin limit = drift∘kick∘drift to 1e-15. In the backend-consistency script. Remaining narrow follow-ups on the ledger: a PTC/MAD-X lcavity reference case (§8 item 5 for this kind), the velocity-slip boundary (single-pass lines put it below the model's other boundaries), no check yet that a Scope-A rf cavity mid-chain matches the local reference, and nothing refuses a closed RING containing an accelerating cavity (physically inconsistent; documented, not detected). **Follow-ups closed (2026-08-14):** the chain now validates EVERY cavity kind against the local reference in one traversal-ordered walk (which also closed the previously-quiet two-ring-cavities-two-E0s hole, and whose first draft's s-sort was caught swapping zero-length cavities at one arc position — line order, not s order, is the truth for ties); `execute!` refuses any window that re-traverses an accelerating line (turns > 1 or a continuation), naming the multipass-unrolling alternative; `harmon` landed through the survey channel (theory note §9 item 3, settled). The PTC/MAD-X case for THIS kind is **blocked, not open**: MAD-X cannot express a reference-energy-changing cavity — it folds into the "Bmad reference cases" row below, where one Bmad comparison would close it. |
> | ~~Concurrency-test the CUDA paths~~ / the rest of the solver stack | **CUDA half closed (2026-08-03)** | The [part 4 audit](comprehensive_audit_2026_08_04.md#part-4) §3.5 swept `pic_cuda.jl` for the closure-capture class on lowered code: **288 methods, 0 carrying a `Core.Box`**. Also checked the two other concurrency surfaces this file has — the four concurrent field streams (per-stream charge buffers, freshly allocated FFT scratch, no shared mutable state) and `_cuda_pic_add_time!`'s non-atomic accumulate (safe: no yield point between the read and the write, and the tasks are `@async`, not `@spawn`). What remains open below is the *non-CUDA* half of this entry. |
> | ~~Concurrency-test the rest of the solver stack~~ | **closed (2026-08-04)** | [Part 9 §8](comprehensive_audit_2026_08_04.md#part-9): all **2,175** module methods swept for `Core.Box` on lowered code — nine carry boxes, and cross-referencing the full concurrency surface (17 `_run_logical_workers` sites, one `@spawn` funnel, no raw `@async` outside CUDA) exactly **one** is in a concurrent closure: the `_spectral_collide_longitudinal!` luminosity box parts 1/6 already argued benign. The sweep is now a **permanent suite testset** with an argued allowlist, injection-verified — the "natural refactor would reproduce the `_threaded_histogram` defect and no test would catch it" gap is closed. Thread-count invariance measured at 1/4/8 workers over 14 configurations: coordinates and loss counts **bit-identical** everywhere; the spectral luminosity total moves by exactly **1 ulp** between one and many chunks (per-worker partial fold order — every `nchunks ≥ 2` bit-identical), asserted at that split in a second permanent testset. The habit stands for new code: any assigned-in-two-scopes capture in a worker closure now fails CI.. **Correction (2026-08-05 audit):** the "bit-identical at 1/4/8 workers" claim holds only below the parallel thresholds (`_PIC_PARALLEL_DEPOSIT_MIN` = 4096 and the moment sibling); the pin's configurations never entered the threaded regime, and above it the chunk-ordered reductions differ across worker counts (coords ≤2.5e-15, transverse moments to 131,072 ulps — triple-sourced U5-1/2, U16-3). Decision row below. |
> | ~~Sweep the `h != 0` x transverse-field cross-product~~ | **closed, clean (2026-08-04)** | [Part 9 §9](comprehensive_audit_2026_08_04.md#part-9): the element list was **derived from the schemas** rather than assumed — exactly two registered kinds carry both curvature and field (`:sbend`, `:solenoid`), and the one non-schema channel (the shared `LatticeMagnet` compile reads `:h` for every kind) was swept explicitly with an undeclared-`h` quadrupole. **29 configurations, all at machine epsilon** (2e-16..9e-15): every order normal and skew, alone and combined, across `nst`, integrator order, `:drift_kick`, fringes, and `h != b0`. The instrument (exact ForwardDiff symplecticity residual) was validated by reproducing the recorded pre-fix defect to 15 digits (2.5000e-3 vs `L·h·Ks0`), and stays in the suite as the sweep's negative control. The pure curved solenoid's 1.1e-9 at `nst=4` is its documented implicit-midpoint convergence floor (1.1e-16 by `nst=16`) — convergent, i.e. the opposite of the structural signature. **One incidental fix**: the curved solenoid was a `MethodError` under a coordinate Jacobian with Float64 elements (`_sol_log_over_h`'s strict `(::T,::T)` signature — invisible to the parameter-derivative sweep, whose duals arrive matched). **Correction (2026-08-05):** the committed testset asserted 1e-12 on the pure curved solenoid *inside the content loop* — the very configuration whose 1.1e-9 floor the same testset documents — so it failed deterministically and **aborted every full-suite run since `baf0255`**, leaving ~4,660 later test lines (the CUDA half, the examples and append testsets) unexecuted; the interim "full suite green" claims were wrong. Fixed by the [2026-08-05 audit](comprehensive_audit_2026_08_05.md) (F2): the loop skips the empty content it was never meant to re-assert. |
> | ~~Solver-option effectiveness contract~~ | **done (2026-08-03)** | `SolverOptionEffectivenessContract` in `src/contracts/Contracts.jl`: 68 options checked on CPU, 2 CUDA launch surfaces, 13 CUDA-only deferred, 7 exempted with reasons. An option with neither a declared alternative nor a stated reason fails, so the tables cannot fall behind the schema. Discriminating power verified by reintroducing the GaussianPIC launch defect — it fails naming that solver, and passes when restored. Building it found six more defects, recorded in [part 2 §15](comprehensive_audit_2026_08_04.md#part-2): an `UndefVarError` in the **default** integrated Green kernel on any on-axis node, a `:solver_runtime` receipt that covered 29 of 88 declared options, a mesh-extent estimator the Gaussian-PIC hybrid silently dropped, two method ambiguities (one a public `loss_summary` `MethodError`), and two options declared execution-only that measurably change results. **Two lessons worth keeping**: the first version decided what to test by calling the very function the defect had broken, so it skipped the solver instead of failing it; and its result depended on the caller's RNG state, which is what then exposed the Green-kernel crash. |
> | ~~**Verify and fix the recorded findings from part 6**~~ | **closed except two perf items (2026-08-04)** | R1/R3/R4/R5/R6 were settled in [part 6 §8](comprehensive_audit_2026_08_04.md#part-6); [part 9](comprehensive_audit_2026_08_04.md#part-9) settled **R2** (ties-only, contract documented and pinned), **R7** (degenerate z now slice 1 on both backends and all methods), **R9** (dropped-charge tripwire — which immediately caught 83% of a slice silently discarded under strong kicks: the Dirichlet box is sized pre-collision, deposits happen after intra-collision kicks), **R10** (the `:grid_free` −1× mirror, unreachable pre-collision by box construction but reachable through the same kick growth; guarded), **R11** (`field_precision` now `inactive_backend` on CPU), the **Symbolics `[weakdeps]` extension** (both load modes verified; the suite round-trip is now unconditional), and the **method-overwrite guard** (a forced `Base.compilecache` in the suite — a runtime include is silent about overwrites on this Julia). **R8 and R12 closed the same day** ([part 9 §7 follow-up](comprehensive_audit_2026_08_04.md#part-9)): the `:equal_area` histogram is one atomic kernel pass, **57.8 → 3.2 ms** at n=1e6/ns=15 and **3.9 → 0.32 ms** at the default `nslices=1`, bit-identical against a per-bin-mask oracle; the transverse spectral path pre-solves each source once (`2·n1·n2 → n1+n2` solves), kicks and luminosity captured bit-identical pre/post, **75.5 → 39.0 ms** at ns=16 with luminosity off — the per-pair overlap deposits that remain are pair-dependent and cannot be hoisted without changing numbers. **The parts 6–7 queue is now fully closed.** |
> | ~~`spectral.jl` — completely unaudited~~ | **closed; the "unaudited" claim was itself stale (2026-08-04)** | Part 6's own history note records that the interrupted agent **resumed and finished**, including an independent from-scratch derivation of the whole solve verified at 2e-15 against a continuum mode sum — this row was never updated. Since then the file has also been heavily human-read through the R9/R10/R12 work (boxes, deposits, both collide paths, the field functions), and [part 9 §10](comprehensive_audit_2026_08_04.md#part-9) upgraded its CUDA twin to a full human read with 1e-15 measured parity. |
> | ~~**Part 7 queue — 26 agent-confirmed findings**~~ | **closed (2026-08-04)** | [Part 8](comprehensive_audit_2026_08_04.md#part-8) verified and fixed **T1, T3, T4, T5, K1, G1**; [part 9](comprehensive_audit_2026_08_04.md#part-9) settled **everything else** — T2, T6–T11, G2–G4, C1–C3, K2–K8, each reproduced before its fix, with the corrections recorded beside the claims (G2's bit-parity fails even without neutralisation; G3's stale text was the constructor comment, not the main docstring; K2 resolved transitively by pinning the thin constructors bit-identical to the PTC-validated `ThinMultipoleSpec` runtime). The queue's own "one root cause" framing for the T-items was wrong (two mechanisms: nested `AbstractVector` for T3/T4, `LineEntry` for T1/T5), and G1 was **broader** than recorded: *any* non-Float64 rep threw. |
> | **The element metadata validator caught 1 of 13 injected defects** | **mostly closed (2026-08-04)** | [Part 9 §2](comprehensive_audit_2026_08_04.md#part-9) replaced the circular checks: declarations are now validated against the architectural roots (a contract must be an `AbstractContract`, a method an `AbstractTrackingMethod`, an analysis an `AbstractAnalysis`), and every example must **compile to a declared runtime type** — the injected liar that validated clean now fails on three independent counts, pinned by a suite test that registers it temporarily. Still open, narrower: declared **defaults vs constructor** and declared-parameter-**is-read** checks, and `validate_configuration_metadata`'s hardcoded type enumeration (a new solver is unchecked until someone edits the tuple) — the 2026-08-05 audit measured the staleness: `GaussianPICPoissonSolver` absent entirely (margin_sigma/neutralize/coupling_tol unchecked), `BPMObserver` absent, no task-level schema exists (`luminosity_append` has a report entry but no schema), and `Contracts.jl:2188` carries a second hand-copy of the solver list). |
> | ~~Audit the strong-strong solver stack~~ | **closed as a reading program (2026-08-04)** | This row predated parts 6-7, which completed line coverage of `src/` by briefed agents; its "read next" pointer and ~6,500-line remainder were stale. The agent-found queues from that coverage were then fully verified and fixed (parts 8-9), and [part 9 §10](comprehensive_audit_2026_08_04.md#part-9) upgraded the weakest-provenance regions to direct human reads: `spectral_cuda.jl` in full (clean; CPU/CUDA 6D parity measured at 5.7e-15 with and without an S20-shaped dead particle), and the `pic_cuda.jl` tail's slicing block and soft-Gaussian sequential collide (clean; R1's fix reads as recorded). **The honest remainder, kept on the ledger rather than claimed:** ~450 lines of Gaussian moment/kick kernels (`pic_cuda.jl` ~5490-5960) and the bulk of `gaussian_pic.jl`/`gaussian_pic_cuda.jl`/`BeamObservers.jl` are agent-read only, backed by the backend-consistency contracts, part 6's tree-reduction verification, and the fixed-and-tested queue findings from those same reads. Reopen a targeted read if one of those regions is touched by hand. |
> | ~~Reconcile `:lattice`'s measured field accuracy with the theory note~~ | **closed — it was a real defect (2026-08-03)** | The inverted ordering part 3 flagged was not a harness mismatch. `_PIC_LATTICE_GREEN_MULT` sized the periodic box as a multiple of the padded extent **in index units**, so at `rho = hx/hy = 11` the box was 11x flatter than it was wide while the separations it must cover are 11x wider than tall *in physical units* — the y-images contaminated every separation far along x. At the 11:1 production aspect ratio `:lattice` measured **10.3x worse** than the `:integrated` default it exists to improve on, and **got worse with grid refinement**, which is the signature of an error that is not discretization. The multiplier is now per-axis and scaled by `rho` (capped at 64); `:lattice` is 1.17–1.20x *better* than `:integrated` for every flat case at grid 64, matching the note's claimed direction. Cost: one table at grid 128 goes 0.26 s → 3.6 s, which strengthens rather than weakens the existing "do not use in production" recommendation. **Still open, narrowly:** at grid 128 the cap binds (`rho=11` wants 88x, gets 64x) and `:lattice` lands at par with `:integrated` rather than the 1.48x better the note claims — bounded by FFT cost, not by anything conceptual. Also worth knowing: **no harness for the note's original table was ever committed** (`e3818be` touched only two markdown files), so its absolute numbers remain unreproducible. |
> | ~~RF cavity velocity-slip term~~ | **closed (2026-08-14)** | `_rf_kick` converts with arc position `s = 0` because a runtime element has no channel to its accumulated reference path, so a ring closed by `ThinRFCavitySpec` has slip factor `alpha_c`, missing `-1/gamma0^2` — measured 1.84x nu_s error at 2.5 GeV proton / alpha_c = 0.2, wrong transition side when `alpha_c < 1/gamma0^2`; negligible at EIC-class gamma0, which is why every committed check passed. The theory note's own §8 item 4 criterion (nu_s against the **full** eta) is the missing check (this row said §7 until the 2026-08-05_b audit; the same wrong reference was hand-copied here from the note). Fix needs the arc/survey channel — the same one Scope B needs for `P0(s)`; fold them. Model boundary now documented on the element and in the note (correction block, §6 Step 0). **Design decided (2026-08-13):** [`design/survey_and_reference_channel.md`](../design/survey_and_reference_channel.md) — static survey baked at compile via the line walk, dynamic part from `TrackingContext.turn`, loud refusal without context; rejected alternatives and the ramping/multipass taxonomy recorded there. **Closed (2026-08-14):** the geometric survey channel landed — one arc walker (`_collect_spec_s!`) shared with the aperture arc positions, a `_bind_apertures`-style rebind with a count tripwire (a cavity hidden in a kept-whole sub-line refuses loudly), and the survey benchmarked *externally* against MAD-X `SURVEY` element-for-element (`MADXSurveyConsistencyContract`, 5 fixture lines incl. nesting, `reverse` vs `-half` reflection, 0.7 rad bends; worst deviation 1.07e-14). The cavity applies the exact velocity slip as a symplectic z-shift `z += Δs·(β/β₀−1)` per kick (Δs = arc from the previous kick, wrapping the turn; `_velocity_slip_g` cancellation-free, pinned vs BigFloat at rtol 1e-12 up to γ₀ ≈ 2e4). Measured at this row's own working point: ν_s lands on the **full-η** prediction (in-suite FFT tune, rtol 5e-3), the 1.84× ratio is pinned as a corrected-vs-bare A/B, and the wrong-transition-side flip (`α_c = 0.10 < 1/γ₀²`: corrected unstable at phase 0, uncorrected happily oscillating) is demonstrated. Two plausible-but-wrong forms — constant `s` in the conversion (cancels; measured ν_s stayed α_c-only) and accumulated `turn·C` (unbounded state) — are kept as measured negative results in [`theory/arc_survey_and_velocity_slip.md`](../theory/arc_survey_and_velocity_slip.md) §4; the design note's §3c carries the matching correction block. The `TrackingContext.turn` half of the design was NOT needed. Scope B now lacks only the energy half of the channel. |
> | ~~Thread-count invariance above the parallel thresholds~~ | **resolved (2026-08-05 campaign)** | Fixed chunk grids, serial/chunked choice by data size only: 1/4/8 workers bit-identical including spectral luminosity (0 ulp) at zero measured cost; pin extended above the thresholds. Original decision text kept: | The pinned invariance was an artifact of sub-threshold sizes. Either restructure the deposit/moment reductions to a fixed chunk grid merged in chunk order (count-invariant, deterministic; cost unmeasured) or re-scope the pin to fixed-count determinism with a documented cross-count envelope. Until decided, the honest claim is: bit-identical below 4096/slice, roundoff-scale count-dependence above. |
> | ~~Replay-discard for the non-HDF5 observers~~ | **done (2026-08-05 campaign)** | All four formats now drop the replayed window; four-format testset. Original: | Luminosity/JLD2/binary/CoordinateSnapshot observers lack the drop-at-first_turn idempotence rule the MomentObserver and .lum paths now enforce: a crashed `execute!` retry duplicates their turn labels. Unify on the same rule (probe recorded in the audit ledger). |
> | ~~Coherent-modes note regeneration~~ | **done (2026-08-05 campaign)** | Tables regenerated; detached y-mode correction beside the original; u>1 regime flagged. Original: | The note's §3 table is pre-normalization-fix data the code no longer produces, and the "no detached EIC y-mode" claim contradicts the current eigen-solve (0.22432 outside both continua). Regenerate table + conclusion from current code; also cap/justify the u>1 detuning (U19-3) before quoting the archived bands. |
> | ~~2026-08-05 audit open queue~~ | **closed (2026-08-05, queue session)** | The campaign closed the Medium+ items; the same-day queue session closed every remaining priced Low — dispositions with commits and numbers in [`comprehensive_audit_2026_08_05.md` §7](comprehensive_audit_2026_08_05.md) ("Post-campaign closures"). Highlights: both CUDA spectral ports landed (R9 tripwire in-kernel at zero cost; R12 hoist 2.44x), placement params declared in every schema (effectiveness 353 pairs, inactive entries argued from map structure), all 30 kinds on the backend-consistency line — whose first GPU run caught a real regression (the U15-4 RNG throw's interpolated message broke every stochastic element on the fused CUDA kernel; fixed + pinned), 336/336 exports documented with a tripwire (ten had docstrings silently detached by an interposed comment — a Julia 1.12 gotcha worth remembering), and the 21 per-unit audit reports archived into `docs/history/` after nearly being lost with their session scratchpad. Original row kept: | The full re-read fixed 20 findings (F1–F20) and left a dispositioned queue — severities, reproductions, and what closing each takes — in [`comprehensive_audit_2026_08_05.md` §7](comprehensive_audit_2026_08_05.md). Highest first: CUDA weak-strong luminosity turns-accumulation (U7-2), elliptical-kick differentiability (U7-1), validator blind spots (U3-3/4/6), unknown-keyword acceptance (U3-10). |
> | ~~**2026-08-05_b audit open queue**~~ | **closed (2026-08-07)** | 305 of 305 leads dispositioned; pushed through `8e2f282`, gate 171 testsets green with CUDA active. Roughly 60 fixed outright, ~209 confirmed-and-closed, the rest refuted or found stale. Disposition of every lead is in the third column of [`docs/history/comprehensive_audit_2026_08_05_b_unit_reports/LEAD_INDEX.md`](comprehensive_audit_2026_08_05_b_unit_reports/LEAD_INDEX.md). Two lessons worth carrying: a lead written against an earlier HEAD can be closed by a fix made LATER in the same queue, so re-check the premise before repairing (U16-9, U2-3, U22-16, U25-16 were all stale by the time they came up); and a lead's stated reason can be wrong while its claim is right (U14-6 named the wrong regime, U25-14 undercounted six sites as one). Everything this queue left open is a separate row of this table or a numbered item below. That claim was checked, not assumed: sweeping the index for non-fixed dispositions turned up one lead (U11-6) whose remaining half — a missing transverse-path clipping case — had no home here, and it was closed rather than filed. |
> | ~~The CPU hybrid moment pass computes cross-plane sums the CUDA twin gates~~ | **done (2026-08-07), and the row's proposed `Val` shape was measurably WRONG** | The gate is in: `_gpic_source_moments` and `_gpic_boundary` take a runtime `coupled::Bool` driven by `isfinite(gsolver.coupling_tol)` at the one caller, skipping the four cross-plane sums, their shifted moments, and the covariance transport — 26% off the moment loop at n=2e6 (row measured 33% for the branchless Val form). The open question the row left ("whether `lam`/`sigc` are read outside the coupled branch") is answered by grep: they are not — `a/lam/sigc` feed only the `:coupled` solve, and `rxy`/`coupled_resolved` only the isfinite-gated arm of `_gpic_control_variate_mode` — so zeros in the gated tuple are unread by construction. **The measured lesson, why NOT `Val`:** the row's `Val`-typed parameter compiles a SECOND specialization of the moment loop and the boundary, and LLVM contracted their shared FMA-shaped arithmetic (`sxx += dx*dx`, `varx + 2s·cxpx + s²·varpx`) differently in the two — `mom.varx` and `bR.sigx` came out 1 ulp apart from bit-identical inputs, surfacing as 1-ulp kick differences on ~27% of particles between gated and ungated paths, on 3 of 18 interactions, that no read-the-code argument predicted (probe-hunted: moments, boundaries, and field-grid hashes were all equal until `sigxR`). A runtime Bool keeps ONE instruction sequence for the shared sums, so gating cannot move a bit — verified 0 of 30,000 coordinates differing between `coupling_tol=Inf` and a huge-finite control, suite-pinned as `==` end to end. The per-particle branch predicts perfectly; the 7-point saving it gives back relative to `Val` bought bit-stability. |
> | ~~`_collision_solver` re-compares solver configurations every turn~~ | **done (2026-08-07), by the preflight rather than the cache** | `_preflight_solver_configurations!` already walks every collision once per `execute!`, so it now RETURNS the per-block resolved solvers and the turn loop indexes into that vector — no `runtime_cache` entry needed, and the genuine-mismatch `ArgumentError` still fires from the same `execute!` call (now at preflight, before any tracking, which is strictly earlier and therefore safer than mid-turn-1). Re-measured at HEAD before fixing: 48.13 µs and 58,704 bytes per distinct-but-equal comparison (the row's exact allocation figure; its 78.3 µs was the same cost under different load), now paid once per `execute!` instead of once per collision per turn. End to end the saving sits below run-to-run noise at a 3.9 ms/turn benchmark point (~1.2%), consistent with the row's own "negligible at production, pure waste on small problems". Suite pins the contract: the preflight's vector is block-aligned and `===` what per-turn resolution would have produced. |
> | ~~Two `BeamMomentObserver`s sharing one path silently interleave~~ | **done (2026-08-07): per-process registry, warning** | Both deferred decisions taken with recorded reasons. Per-PROCESS, because the interleave crosses task boundaries — each `execute!` prepares and finalizes cleanly, so no task-scoped check can ever see two writers that alternate — and a file is a process-level resource. WARN, not error, because the single-observer continuing pattern is documented and legitimate, and a registry keyed on weak object identity can flag the collision but cannot prove intent. Mechanism: `_register_observer_path!` (a `Dict{String,WeakRef}` under a lock) is called by the three truncating initializers — the binary `BeamMomentObserver`, the JLD2 sibling, and `MomentObserver`'s HDF5 — and warns when a DIFFERENT still-live observer holds the path; a collected observer's entry goes stale with it, so abandoned paths reuse without noise. Verified and suite-pinned: the row's exact alternating-`execute!` scenario now warns exactly once at the second observer's initialization (binary and JLD2 arms), and the documented single-observer continuation stays silent. The interleave itself remains physically possible after the warning — the file format has one count field and two writers is still one count field — which is what the warning says plainly. |
> | ~~`cuda_track_lumped_rad_kernel!` uses CUDA's RNG, not the counter RNG~~ | **done (2026-08-07): routed, not deleted** | Of the row's two options the conservative one was taken — deleting a public-if-deprecated entry point is a maintainer-of-record decision, routing it through the counter RNG is not. The kernel is now a thin wrapper over the SAME `_track_lumped_rad_context` functions the fused route uses (`elem.method` is a static type parameter, so the dispatch compiles away), keyed by the global seed/method, 0-based turns, `elem.rng_id` and the particle index; the six per-turn N-length normal-array allocations went with the pre-drawn arrays. Measured: two identical runs now bitwise equal (impossible before — the old draws depended on CUDA's global RNG state); against a host-computed context-path reference the agreement is 8.7e-19 absolute on 1e-4-scale coordinates (the counter draws are integer-exact across backends; the residual is GPU/CPU FMA contraction in the kick arithmetic); pure-diffusion variance ratio 1.0023 to `turns·exc²`. Suite-pinned on all three, closing the "no test covers it" half directly. |
> | ~~Slice boundaries and centers are not bit-identical CPU vs CUDA~~ | **done (2026-08-07): one canonical lane fold, and it is faster** | Every order-dependent slicing statistic — the z mean, sigma, and the slice centroids — now takes one fixed shape on both backends (`_SLICE_FOLD_LANES` in slicing.jl): 4096 lanes, lane t folding elements t, t+4096, … in order, lanes folded serially. Strided lanes are coalesced on CUDA and one cache-resident accumulator pass on the CPU; min/max/count are order-independent and keep each backend's native reduction. Measured: boundaries, centers, and weights `==` bitwise across backends for all five methods at Float64 AND Float32 (masked dead-particle path included), and the CUDA slicing got FASTER — 5.71 → 4.36 ms at 2.56M/15 slices — because the n-sized `ifelse` broadcast temporaries in `_cuda_live_z_stats` went away with the reductions that needed them. The payoff, jointly with U3-4: a Float32 collision now produces BIT-IDENTICAL kicked coordinates on both backends and both CUDA routes (every particle, `==`), where the two rows started from 6.4e-8 relative disagreement; suite-pinned. For n ≤ 4096 the lane fold degenerates to the plain serial sum, so small CPU cases keep their pre-change values exactly (also pinned). Found and fixed in passing, same class as U3-4: the CPU `_slice_slice_gaussian_kick!` chunked branch stored Float64 per-chunk luminosity sums into an `eltype(rep.x)` array, costing a Float32 beam ~1e-8 relative in the fold the serial branch didn't lose. **The one residual, recorded rather than claimed away:** sequential-route Float32 luminosity still differs at ~7e-10 (wavefront: 2.7e-16) because the TRANSVERSE-moment folds still have per-backend shapes (CPU `_REDUCTION_CHUNKS` chunk fold vs CUDA block partials); the kicks are insensitive — the Float64 moment differences vanish in Float32 coordinate rounding — so this only matters to someone needing bitwise Float32 luminosity, and the fix shape (lane-fold the moment sums too) is established by this row. |
> | ~~The CUDA PIC per-pair luminosity sink is empty on three sub-routes~~ | **done (2026-08-07): populated everywhere** | Took the stronger option: every CUDA route now resolves its per-pair value and pushes through one helper, `_cuda_pic_push_pair_luminosity!` — sequential sync/node, the async pair route, the batched-FFT pair route, the non-indexed and batched wavefront reductions (the batched one resolves per-pair values with the indexed route's overlap-partials kernel, trace-only, so tracing cannot change the total a run reports), the indexed route now via the same helper, and the gpic sequential twin that had the same gap against its pushing CPU loop. The helper warns rather than silently skipping if a future route cannot attribute its pair. Measured: the once-red `batch_mode=:sequential` contract now passes with 18/18 records at 3.1e-14; an 11-arm CPU-vs-CUDA trace sweep over every sub-route (sync, async pair, batched-FFT pair, node, quadratic, non-indexed, no-wavefront-FFT, sync fallback, gpic sequential/indexed) matches key-for-key at ≤3.2e-14. Suite now pins the `:sequential` contract run plus a six-arm push-site sweep reaching the flag combinations the contract cannot express. The contract still decides trace expectation from what the CPU produced, never from `batch_mode` — that criterion survives this fix precisely because it is the one a silently-regressing new route cannot fool. Original row: `StrongStrongPICBackendConsistencyContract` FAILED at HEAD for `batch_mode=:sequential` (CPU 18 records, GPU 0, rel `Inf`); U1-1 measured the same empty trace on `indexed=false`, `wavefront_fft=false` and `async=false`; nothing in the suite ran `:sequential` through this contract, which is why a red public configuration went unnoticed. |
> | The observer schema-vs-report check is an identity for derived reports | **open (2026-08-06, U4-18)** | `validate_configuration_metadata` compares each observer's option-schema keys against its `configuration_report` entry names. That is a real check for the five observers whose reports are hand-written tuples, and an IDENTITY for any observer that derives its report by iterating the schema — `configuration_report(::BPMObserver)` does exactly that, so it passes for any possible schema, including a wrong one. A "every option names a field of the observer" substitute was tried and reverted: an option is a CONSTRUCTOR KEYWORD, not a field, and `BeamMomentObserver`, `JLD2BeamMomentObserver` and `MomentObserver` all legitimately expose `capacity` while storing `buffer_capacity`, so the check failed on correct code. Making this non-vacuous needs the constructor's keyword set, which Julia does not expose directly — `Base.kwarg_decl` on the method is the usual route and is fragile across versions. The other half of this lead (a `StrongStrongTask` default compared against a hand-written literal rather than the real constructor) is already closed by U5-4. |
> | Curved-girder misalignment survey via the floor plan | **open (2026-08-14_b audit, opportunity)** | The kept-whole line's misalignment wrap builds both faces from a STRAIGHT 1D survey (`compile_runtime(:line)`, U15-2): for a misaligned line whose contents bend, the exit patch is wrong at first order in the bend angle — measured `dx·theta`, recorded in `beam_line_composition.md` §10 and accepted when no geometry layer existed. `_floor_step`/`survey` now exist and compose the exact per-element frames the wrap needs; routing the line wrap's survey through them would close the limitation. Not a defect (the recorded behavior stands, loudly documented); an upgrade priced at: rework `compile_runtime(:line)`'s geom construction + a curved-girder testset against the same rigid-displacement oracle U15-2 measured with. |
> | ~~Crab cavity velocity slip~~ | **closed as assessed-negligible (2026-08-14)** | `ThinCrabCavity` reads its phase as `k·z` (`src/elements/crab_cavity.jl`) — the same arrival-time-read-from-a-path-coordinate class the F16 fix just closed for `ThinRFCavitySpec`, unassessed for the crab. Two differences from F16 keep this a lead rather than a defect: the crab's phase already differs from the RF's `k·z₁` by the recorded `β` factor (its docstring quantifies 4.6e-3 rad at 2.5 GeV/7 mm), and a crab kick is transverse — the slip mistunes the *crabbing phase* rather than the synchrotron frequency, so the observable is luminosity/crossing geometry, not ν_s. Assess whether `ds_turn·(β/β₀−1)` matters at production crab parameters; the survey channel and `_velocity_slip_g` are already in place if it does. Found by the F16 neighbour walk (re-read sibling elements after a fix); do not fix in passing. **Assessed (2026-08-14), measured on the crab's own scale (`k·σ_z`):** after F16 the residual is the *within-turn* slip only (bounded, `Δs < C`, reset each turn at the ring cavity) — EIC 275 GeV proton: 1.8e-4 rad of crabbing phase (7.4e-4 relative), far below RF phase-control tolerance; 10 GeV electron: 8e-8 rad; the regime where it would matter (2.5 GeV, C = 100 m: 0.118 rad) is F16's own and hosts no crab. Boundary now quantified in the `ThinCrabCavity` docstring beside the recorded β-factor boundary; not wired, machinery stands ready. |
> | CI segfault on Julia 1.12.6 | **open (2026-08-12)** | CPU-only CI on ubuntu (`ubuntu-latest`, Julia resolved by the floating '1.12' pin to 1.12.6) dies with signal 11 right after the "MomentObserver append mode continues one table" testset; every printed testset passes. The identical suite passes on 1.12.4 locally, GPU-active AND with `CUDA_VISIBLE_DEVICES=""`. CI is pinned to 1.12.4 as mitigation; local 1.12.6 reproduction was launched 2026-08-12 (fresh depot, CPU-only) to obtain the native crash location — prime suspects are native-library finalizers (HDF5) or a 1.12.6 runtime regression. Loosen the CI pin only after diagnosis. **Correction and repro status (2026-08-13):** the version-flip framing was wrong — 1.12.6 was released 2026-04-10 and is still the newest 1.12.x (official versions.json), so *every* CI run since the workflow landed (2026-07-21) resolved '1.12' to 1.12.6, ~330 of them green. Exactly two segfault-class failures exist (derived from the complete 18-failure CI ledger: 12 are the known 2026-08-04 F2 deterministic-abort cluster starting at `baf0255`, 2 are 2026-07-23 dev-era reds, and the two 2026-08-06 entries are a runner-provisioning failure in "Set up job" and a cancelled job — neither reached the suite): 2026-08-11T01:15Z on main (4ed84e4, test step died at 11.1 min where the green run just before took 17.0) and 2026-08-12T18:42Z on paper-cpc (12325fc — the *same commit* had passed on main at 18:32Z; died at 13.3 min vs 16.7). Same-commit pass/fail ten minutes apart and two different death points → flaky and timing-dependent, not a deterministic 1.12.6 regression; the 1.12.4 pin is a toolchain freeze justified by local-gate parity, not a fix, and its three green runs since prove nothing at a ~2/330 failure rate. The ubuntu24 runner-image update in that window (20260810, published 2026-08-11T10:37Z) postdates the first failure, so an image roll does not explain onset either. The 2026-08-12 local 1.12.6 reproduction came back **GREEN** (fresh depot, CPU-only, `--threads=4`, 170 testsets — `gate_1126_nogpu.log`), so the crash has not been seen off CI; a 6-run 1.12.6 stress loop pinned to 4 CPUs (`taskset`, `JULIA_CPU_THREADS=4`, core dumps enabled) was launched 2026-08-13 to emulate runner contention. Mechanism note: all Octopus HDF5 use is scoped `h5open() do` blocks, and the installed HDF5.jl 0.17.3 already defers finalizers via `trylock` with every API call behind `liblock` (JuliaIO/HDF5.jl#990/#1048), so the classic finalizer race *should* be closed — the mechanism is genuinely unknown until a native backtrace exists. The raw CI logs (crash banner, runner-image build) are auth-walled to the API; they need a logged-in browser: runs 31629024074 (Aug 12) and 31448717154 (Aug 11). Version-asymmetry caveat on the pin: the v1.12.4→v1.12.6 backports (85 commits) include GC/threading *fixes* 1.12.4 lacks — a missing GC write barrier (JuliaLang/julia#61120, heap-corruption class), `jl_exit_threaded_region` on interrupt (#60822), uninitialized memory in the GC stack (#60651) — plus a new heap-size-based full-GC heuristic (#60376) that changes when finalizer bursts fire, a plausible modulator for a latent race firing on 16 GB CI runners and never on a 503 GB idle node. So 1.12.6 is the strictly more-fixed binary and the pin buys local parity only; if the stress loop stays green, the decision to loosen should weigh #61120 against the two observed 1.12.6 flakes. **Stress result (2026-08-13):** 3 of 3 completed pinned-4-CPU 1.12.6 full suites green (~22 min each); the loop was stopped at 3 of 6 planned runs to free the repository for the survey/F16 campaign — at the observed CI rate (~2/330) six local runs were never a strong detector, and the ongoing detector is CI statistics after any future un-pin. The crash remains unreproduced off CI. **Recommendation (2026-08-14, owner decision):** re-float the pin to '1.12' (= 1.12.6). The evidence: ~330 green 1.12.6 runs against 2 flakes; 1.12.4 lacks 1.12.6's GC write-barrier fix (#61120, heap-corruption class) and threaded-region fix (#60822), so the pin trades a known-fixed silent-corruption class for the avoidance of a ~0.6%-per-run visible flake; a flaky red is loud and re-runnable, a write-barrier miss is neither. Against: the recorded "loosen only after diagnosis" condition, which this row's later evidence supersedes in the recommender's judgment but which the owner set the mitigation under. **Approved and acted (2026-08-14):** the pin floats again; ci.yml carries the operational note (a signal-11 red after a passing testset summary is the known flake — re-run, and tally it HERE). Flake tally since re-float: 0 in 4 runs (through `ac40f62`, 2026-08-15Z). This row stays open as the statistics ledger until either the crash reproduces somewhere debuggable or a Julia point release changes the question. |
> | ~~Legacy moment observers host-copy the whole beam per turn~~ | **closed by removal (2026-08-11, owner decision)** | Rather than build a second device moment pipeline for observers nothing in the tree used, `BeamMomentObserver` and `JLD2BeamMomentObserver` were REMOVED in the pre-release window: structs, writers, schemas, exports, metadata probes, and their suite pins (U7-2 atomic-update, U7-3 quadratic-size, U7-8 layout tripwire — their lessons live in the dated audit records). The JLD2 READER branch stays so archived `.jld2` files remain readable (`read_moment` documents the removal); the binary `.bin` format never had an in-tree reader — its layout is recoverable from git history (`_initialize_moment_file!` before `3a65c7e`: `Int32` row count, `Int32` format-string length, CSV column names, then `Float64` rows). The U7-10 second-writer registry test re-vehicled onto `MomentObserver`. [`neighbour_audit_2026_08_11.md`](neighbour_audit_2026_08_11.md). |
> | ~~`BPMObserver` path mode opens its file every observed turn~~ | **closed (2026-08-15)** | Same open/append/close-per-turn shape the `.lum` observer had (2.3 ms/turn on the production cluster FS), multiplied by however many BPMs a study reads. Capacity buffering is the worked recipe (`LuminosityObserver`, `3cc0158`), but BPM replay rewrites the file from object memory, so the buffer must compose with that replay model rather than the `.lum` row-trim. **Closed:** the BPM's full-memory model made the composition SIMPLER than the `.lum` row-trim — the file is always rebuildable, so buffering is one `flushed` cursor: readings `[1:flushed]` are on disk, the threshold flush appends the tail in one open, `finalize_observer!` (both chains, success and failure paths) flushes at every `execute!` end, and the replay rewrite resets the cursor to the end so the two mechanisms cannot disagree. `capacity = 1` default preserves the per-reading-durable behavior exactly (the `.lum` precedent's choice); schema/report metadata landed with it. Suite-pinned: block flushes, finalize on both chains, replay-leaves-each-turn-once at capacity 100, capacity guard. |
> | Three metadata channels are unvalidated free text | **open (2026-08-06, U12-6)** | `ParamMeta.unit`, `physics_keywords` and `description` are presented as authoritative and none is checked for truth. `unit` is only ever concatenated into help output; keywords are checked for MEMBERSHIP in `ALLOWED_PHYSICS_KEYWORDS` but never for accuracy; `description` is stored and echoed. Measured by injection: `unit="furlong"` on a length, `[:radiation, :beam_beam, :collimation]` on a plain kick, and `description = "Thick quadrupole magnet with fringe fields"` on a THIN element all pass unnoticed. AGENTS.md stakes agent orientation on exactly these fields ("Agents use these tags to locate related implementations and examples"), so this bounds what "self-describing source" currently guarantees. No automated consumer acts on them today, which is why it is Low. A dimensional check on `unit` against the parameter's use is the only one of the three that looks mechanically checkable; keyword and description accuracy are semantic and would need either a curated cross-check or an agent pass. |
> | Three metadata-validator checks are tautologies | **open (2026-08-06, U12-8)** | `validate_element_metadata`'s friendly-schema, friendly-construction_help and friendly-example-kind checks compare two values that both route through `_element_meta_or_nothing`, which returns the identical `ElementMeta` object for a spec type and its friendly constructor: measured, 30 of 30 kinds resolve to the SAME meta and none to a different one. So the comparison is `x == x` for every registered kind. The checks are not useless — they bite when `register_friendly_alias!` points a friendly type at a different meta, which is confirmed to be caught — but that is alias misregistration, not the schema agreement their error messages claim, and the messages should say so. Making them non-tautological needs the friendly constructor's own keyword set, the same obstacle recorded for U4-18. |
> | ~~CPU and CUDA choose different working precision for slice moments~~ | **done (2026-08-07): the solver's scalar governs, on both backends** | The convention decided is the CPU's — the solver's explicit type parameter is the working precision, the same principle as `GaussianStrongBeamSpec{T}`'s explicit precision — so the CUDA side now sizes its moment partials, the fused wavefront moment pipeline (partials, device sums, device-built kick moments and means, the seg kbb/scale the CPU carries at solver precision), and the luminosity accumulators at `promote_type(eltype(rep.x), typeof(solver.min_sigma))`, and both moment kernels convert coordinates BEFORE subtracting the anchor, as the CPU's `T(x[i]) - x0` does. `seg_center` deliberately stays at beam precision: the CPU's virtual drift computes from beam-precision inputs, so promoting the center would diverge from the CPU rather than converge. A Float64 beam is untouched (every conversion an identity; gate green). Measured on identical uploaded Float32 beams: moment types now equal, sx/spx within 4e-16 and covxpx within 2.1e-13 (was `{Float32}` vs `{Float64}` with sx apart 1.9e-8), and both CUDA routes return Float64 luminosity — the wavefront returned Float32, which closes U3-7's return-type half; the docstring documents the rule and a suite testset enforces it. **What the fix deliberately does not claim:** end-to-end Float32 kicks still disagree at 6.4e-8 relative on identical beams — measured unchanged by this fix, and attributed by direct measurement to slice boundaries/centers computed with different reduction shapes (boundaries differ at Float32 ulps with equal membership), which is exactly the open U6-7 row; the Float32 end-to-end parity pin lands with that fix. Also observed while measuring, for whoever needs it: `Beam(n, CUDABackend, Float32)` and its CPU twin do not produce bit-identical coordinates at generation (Float64 beams do), so cross-backend Float32 comparisons must upload one host-generated base, contract-style. |
> | ~~The CUDA PIC routes have no dropped-charge counter at all~~ | **done (2026-08-07), by a different mechanism than the row prescribed** | Not the in-kernel zero-weight atomic this row proposed: that counts EVENTS (a source particle outside both deposit planes would count twice on the plain routes where the CPU counts it once, U5-5/U5-6) and would have threaded a counter through ~8 hot kernels and 3 interpolation helpers. Instead the CUDA twin mirrors the CPU's model exactly — count particles outside the FINAL mesh box, once per particle — with two grid-stride kernels (`_cuda_pic_count_outside_drifted/zdrift_kernel!`, plus an `idx===nothing` toggle for the indexed route) accumulating into a device `Int32` in `_CUDAPICWorkspace.dropped`, read back once per collide through the now-shared `_pic_report_dropped_count`. Placement follows the gate, which on CUDA collapses cleanly: `_require_cuda_pic_options` forces `grid_extent=:extrema` and rejects `:source_slice`, so the CPU counting condition is live exactly under `interaction_grid=:node` — hooks sit on the two node routes only (sequential `_cuda_pic_interaction_node!`, indexed `_cuda_pic_interaction_wavefront_node_indexed!`), and the default `:slice_pair` path launches no count kernel at all, zero cost. Because both backends count the same event, every new test is an EQUALITY: kernels match `_pic_count_outside_box*` including the NaN and both-planes conventions; the U6-1 injection counts 2 == 2 on identical meshes; and end-to-end through public `collide!` on an EIC-like pair the CPU genuinely drops 4 and both CUDA node routes warn with exactly 4, where before they were silent — the measured consequence this row said was unquantifiable. Original mechanism note kept: the parity contracts can never see this class, because a dropped particle changes both backends' fields identically. |
> | Lattice-magnet schemas under-declare what `_lattice_magnet` reads | **closed (2026-08-15, U9-2)** | `_lattice_magnet` reads the same 23 body keys for every kind it compiles, while each kind's `parameters` declaration covers only its own subset: drift is missing 21 of them, quadrupole/sextupole/octupole/multipole 15 each, sbend 2. The WARNING half is closed — `_extra_tracked_keys` stops the unknown-key warning telling a user a key is "NOT being tracked" when the runtime reads it (measured: `e1` on a quadrupole shifts tracking by 7.7e-7, up to 5.8e-2 for others), verified with a negative control that a genuine typo still warns. What remains is completing the schemas themselves, which is the real repair: it also makes `element_help` accurate and puts these keys under `ElementParameterEffectivenessContract`. The reason it is not done here is blast radius — it adds ~80 parameter entries to the sweep, and each must then be verified as effective or exempted with a reason, on kinds where many are structurally inapplicable (a drift has no `e1` face angle to act on). Splicing a shared `_LATTICE_BODY_PARAMS` NamedTuple into the six kinds, the way `_PLACEMENT_PARAMS` is spliced, is the shape; `_LATTICE_BODY_KEYS` in lattice_magnets.jl is already the authoritative list to derive it from. *(Closed 2026-08-15, in exactly that shape but with the derivation REVERSED: `_LATTICE_BODY_PARAMS` — 23 metas, one table — is merged into all six schemas via `parameters = merge(_LATTICE_BODY_PARAMS, (...))` with curated meanings winning, and `_LATTICE_BODY_KEYS` is now `keys(_LATTICE_BODY_PARAMS)`, so the table is the single source. The `_extra_tracked_keys` side list is gone: the warning consults schemas that now tell the truth. The priced blast radius resolved better than priced — the sweep took all 83 new entries as CHECKED, 414 → 499 with unperturbable/rejected unchanged at 42/23 and ZERO new exemptions, at the `_LATTICE_BODY_PROBE` working point: the FINT/HGAP correction needs the dipole field and both factors nonzero; `curved_order` must be 3, not the default 8, for its step to move anything; and the multipole needed its own point (curved_order=6 with named normal content at every order) because a normal `K_n` needs `curved_order ≥ n+1` to reach the curved body at all while the truncation STEP is invisible without high-order content to correct — measured floor `k5s` at 8.7e-19, one bit, which `atol=0` counts. Two exemptions RETIRED rather than added: a drift probed with kick content genuinely splits, so `drift.nst` and `drift.integrator_order` moved from documented-inactive to checked, and the can-fail control's exemplar moved to `marker.x_offset`, whose inertness is map structure no probe can undo. `element_help` now tells the truth on all six kinds; the shared `_LATTICE_BODY_HELP` sentence names every body key, so the metadata validator's mention check holds without six hand-copied enumerations. Pinned by the "Lattice-magnet body schemas are complete (U9-2)" testset: per-kind key coverage, curated-meaning survival through the merge, `e1`-on-a-quadrupole and `b0`-on-a-drift moving the map, `va` on the sbend, and the typo negative control.)* |
> | ~~`misalign_convention` is inert at every element probe~~ | **closed (2026-08-15, the alternatives keystone)** | The MAD-X-vs-Bmad rotation composition order — the thing the PTC contract's `quad_mis_all` / `cfbend_mis_all` cases exist to pin — cannot be observed at any shipped probe on any of the 25 kinds. Each probe is in one of two states and neither shows it: no placement offset at all (the misalignment wrap is never built, so the convention is inapplicable), or exactly ONE offset (`x_offset=1.0e-3` and nothing else), where measured `max|madx - bmad| = 0.0` — the documented fact that one rotation at a time cannot distinguish the two composition orders. With all six placement degrees of freedom nonzero, the `quad_mis_all` shape, the conventions differ by 1.294e-4, so the parameter is perfectly observable and the probes simply never reach where it acts. The REPORTING half is closed: U4-2's accounting now counts it in `:unperturbable` instead of dropping it silently, so the contract no longer claims it was checked. What remains is (a) probe overrides giving the misalignment-carrying kinds all six placement DOF, and (b) a way to perturb a Symbol parameter at all — `_perturb_candidates` returns `()` for every Symbol because no declared alternative-value metadata exists to derive from. (b) is the general blocker and would also unlock `fringe`, `bend_model`, `aperture.shape`, `patch.convention` and `xy_coupling.mode`; adding an `alternatives` field to `ParamMeta` is the obvious shape, and would let the sweep derive rather than hand-list. **Closed exactly by that shape (2026-08-15):** `ParamMeta` gained `alternatives` (the machine-readable enum; declared alternatives replace the generic candidate rule, so they serve Reals with hand-picked moves too), `_perturb_candidates` derives from it, and every effectiveness probe now carries all six placement DOF through ONE central merge (`_PLACEMENT_PROBE_DOF`) — example-derived fallback probes enriched identically to curated ones. Declared and now CHECKED: `misalign_convention` on every kind, `fringe` (with the quadrupole probe given `kn=(0,1.7,5)` so `highest_fringe` has content to cap at 2), `bend_model`, `patch.convention`, `xy_coupling.mode`. Contract: 382 → 414 checked, 74 → 42 unperturbable, zero new exemptions — every kind's map showed the convention once asked with all six DOF. Suite-pinned: the candidate derivation, current-value exclusion, Real-alternatives replacement, and the two conventions producing different quadrupole maps at the full-DOF probe. |
> | The aperture half of `ElementParameterEffectivenessContract` cannot fail | **closed (2026-08-16, U4-1)** | The `:aperture` probe sets limits so tight the probe particle is killed, so the baseline is six `NaN`s. The decision is `maximum(abs, moved .- baseline) <= atol`, and `NaN <= 0.0` is `false`, so the pair is never pushed to `ignored` and is scored effective — for all 11 aperture parameters (`x_limit`, `y_limit`, `dx`, `dy` and the seven placement params), whatever the map does. Verified directly: baseline and perturbed are both all-`NaN`, the difference is `NaN`, and the comparison returns "changed". Two things must land together, which is why this is not a one-liner. (1) The comparison must be NaN-aware — `isequal` elementwise, so both-`NaN` reads as UNCHANGED and `NaN`-vs-finite reads as changed. (2) With that alone the 11 parameters flip from silently passing to failing, because the probe cannot distinguish them: a killed particle produces no observable difference for any perturbation. A single probe cannot fix it either — outside in x only makes `x_limit` falsifiable and leaves `y_limit` dead; outside in both kills every parameter's signal. It needs per-parameter probes, or those pairs declared in `inactive` with reasons (the contract's own documented mechanism). Constructive direction found while fixing U25-4 (2026-08-06): an aperture's map is the IDENTITY for every particle that survives it, so the only observable a perturbation can produce is an alive/dead flip — no tolerance on coordinates will ever help. And `_perturb_param` only ever *increases* a `Real` (`+0.13`), so a limit can only become more generous, which from a killed baseline is the one direction that does show a flip and from a surviving baseline shows nothing. A falsifiable design therefore needs a probe where the particle SURVIVES plus a per-kind shrinking perturbation for the limits, or per-parameter probes. Note that `_contract_coordinate_metrics` was made NaN-aware for U25-4 and is a worked example of the alive/dead accounting (`lost_both_backends` / `lost_one_backend` / `compared_coordinates`), but it is a DIFFERENT comparator — this contract compares raw coordinate tuples and was not touched. *(2026-08-15: the `alternatives` mechanism now exists and serves Real parameters with hand-picked values — the shrinking-limit moves this row asks for are one declaration away once the probe survives; the survivable probe redesign is what remains.)* Note the interaction with the `checked >= 353` floor raised for U17b-3: 11 of those 353 are currently unfalsifiable, so the floor is honest about the count and not about the coverage. *(Closed 2026-08-16, both halves landing together as the row demanded. (1) `_probe_deviation`: both-NaN reads UNCHANGED via `isequal`, NaN-versus-finite reads as a definite change — the alive/dead flip — and a fully dead baseline now reads IGNORED loudly; the killing probe re-run as the suite's can-fail control fails naming `aperture.x_limit`. (2) The survivable CORNER probe: the particle sits inside the rectangle but outside the inscribed ellipse (frame position ~(+1.29e-3, −1.02e-3) against limits 1.45e-3/1.15e-3 after the merged placement DOF), so `shape`'s declared alternatives (:ellipse, :rectellipse) both kill, the limits' declared shrunken alternatives (1.0e-3, 8.0e-4) kill — the alternatives mechanism serving Real parameters exactly as anticipated — and dx/dy/x_offset/y_offset kill at the generic +0.13, with tilt/ref_tilt killing too because the margins (1.6e-4/1.3e-4) sit inside the ~2e-4 arc a 0.13-rad rotation sweeps at that radius. z_offset/x_pitch/y_pitch/misalign_convention cannot flip at any generic candidate (boundary-relative shifts O(1e-5)); they are checked through the placement wrap's measured last-bit deviations (1e-19..1e-17), genuine consumption evidence, with zero new exemptions. Contract movement: 499 → 500 checked (aperture.shape newly perturbable), 42 → 41 unperturbable — the count moved by one, the COVERAGE by twelve: the 11 NaN-fake checks became real, 9 by flip.)* |
> | ~~No coverage tripwire ties `_FOLDED_NAMED_STRENGTHS` to the fold sites~~ | **done (2026-08-07), by the row's own prescription** | The fold sites now declare themselves: the two guard tables are empty registries declared in lattice_magnets.jl and populated BESIDE each fold site (the five thick kinds there, the four thin kinds in thin_elements.jl with their `:knl`/`:ksl` keys, `:solenoid` in solenoid.jl with its `:kskew` entry and the U15-7 history), and `_fold_named_strengths` takes a REQUIRED `kind` keyword and verifies its caller against the registry — the named-list entry by identity, the tuple keys by value — at every construction. An undeclared fold site therefore fails its own `@element_spec` example at include time (measured: the first draft, with the tables still defined later in beam_line.jl, refused to load the module — which is the tripwire working before it was even finished). The hand-list in beam_line.jl is deleted. Suite: injection removing the `:solenoid` declaration (or its tuple keys) fails the kind's first construction naming the kind, restoration is clean, a ten-kind coverage pin forces a conscious registry update for fold site #11, and the empty-fold drift stays exempt. The row's rejected probe ideas stay rejected for the reasons it recorded. |
> | ~~Spectral transverse luminosity fold is worker-count-chunked~~ | **closed (2026-08-07); the row was mostly stale, and the live remainder took three lines** | The transverse half was already fixed when this row came up — U6-5, later in the same queue, made `lum_parts` slice-indexed so the fold order is a property of the data, and the suite's spectral_t block records "CLOSED (U6-5) … now exact" with an executed negative control; this row was written against the earlier HEAD (the re-check-the-premise pattern the queue's own closing note warns about). What WAS still live: the LONGITUDINAL path's per-batch fold kept `lum_parts` indexed by chunk (`zeros(LT, nworkers)`), so `sum(lum_parts)` reassociated with the worker count and the suite's spectral_l bit-equality pin was passing by luck of the summed values, not by structure. It is now indexed by PAIR position — the same U6-5 treatment — which also makes every worker count reproduce the 1-worker fold exactly, so no pinned serial value moved. The sub-threshold suite block's 8-ulp spectral envelope existed only for this fold-order allowance and is tightened to `==`. The row's proposed mechanism (fixed chunk grid) remains rejected for the reason U6-5 recorded: `nchunks` also sizes the spectral grid-workspace pool, and 64 workspaces is a memory cost this path should not pay; indexing the fold by data is the same guarantee by a cheaper route. |
> | ~~Three more truncating observer writers outside the U7-10 registry~~ | **observer half done (2026-08-08); task-level half still open** | `LuminosityObserver`, `BPMObserver` and `CoordinateSnapshotObserver` now register with `_register_observer_path!` at their first write (the snapshot registers regardless of `append`, because interleaved records corrupt its byte-offset replay truncation either way); suite arms mirror the U7-10 pattern — second live writer warns once, single continuation silent. **Still open, needing a small design pass:** the task-level `.lum` path and the loss log (`write_loss_record`) are outside any registry, so an observer and a task — or two tasks — sharing a path collide with no signal; the question is what object identity a task-level writer registers (the task? the plan?), which the observer-shaped registry does not answer. |
> | ~~Weak-strong strong-beam luminosity is not thread-count invariant~~ | **done (2026-08-08)** | Both `_track_thin_strong_beam!` and `_track_gaussian_strong_beam!` now use the U5-2 recipe — fixed `_REDUCTION_CHUNKS` chunk grid, contiguous membership, chunk-ordered fold — replacing the `zeros(T, policy.threads)` + strided-membership fold whose partials changed grouping AND membership with the thread setting. The per-particle tracking writes were index-local all along; only the luminosity fold order needed to become a property of the data. Suite pins `last_luminosity` and coordinates `==` across 1/2/N workers. The CUDA twin's particle-order fold stays its own shape (cross-backend luminosity is compared at tolerance, not bitwise, and that comparison already existed). |
> | ~~`_masked_rms` has per-backend reduction shapes upstream of the spectral box~~ | **done (2026-08-08)** | Both backends (and the CPU's own masked/unmasked paths, which also differed from each other) now compute the mean and squared-deviation sums through the canonical U6-7 lane fold — the CUDA side reuses `_cuda_lane_z_moment_kernel!`/`_cuda_lane_fold` verbatim, dropping its tree reductions and their n-sized `ifelse` temporaries. The Dirichlet box half-width both spectral solvers build on is now bit-identical across backends; suite pins `_masked_rms == _cuda_masked_rms` on identical data, masked and unmasked. Covers the 6D drifted-box twin for free (it delegates to the same functions). |
> | ~~`Val{COMPUTE_LUMINOSITY}` gates the soft-Gaussian kick bodies~~ | **done (2026-08-08): runtime Bool on all three routes** | `_apply_slice_kick_one!`, `_slice_slice_gaussian_kick!` and the CUDA sequential `_cuda_slice_kick_kernel!` now take a runtime `compute_luminosity::Bool` (a Val-accepting compatibility method survives for external callers), matching the fused route's `seg_complum` discipline — one compiled kick body per route, so flipping `gaussian_when_luminosity` cannot move coordinates through second-specialization FMA contraction. Suite pins the property the effectiveness contract documents: across the flip, coordinates `==` on CPU, CUDA sequential and CUDA fused, with luminosity moving (anti-vacuity). The noted sibling stays noted: `_slice_transverse_moments`' 14-vs-10 `Val{COUPLED}` loop is per-solver-static and unpinned across configurations, flag only if coupled-reduces-to-uncoupled is ever asserted bit-exactly. |
> | ~~Float32 PIC luminosity types and envelope are unpinned~~ | **done (2026-08-08): explicit Float64 return everywhere; pipeline asymmetry stays recorded** | The convention decided is neither of the row's two candidates, for a measured reason: nothing stable exists to key a promote on — `klum` and `kbb` follow the beam's PARAMS type (a Float32 beam gives a Float32 klum), so "promote through the solver scalar" scavenged whichever scalar happened to be wider and differed by backend. `collide!` now returns a Float64 luminosity estimate on every backend and precision for the whole PIC family (seven accumulator/NaN-arm sites made explicit, including the previously beam-typed no-compute NaN arms), which is what the task layer already writes to `.lum`. Suite-pinned: 8 type assertions (2 solvers × 2 precisions × 2 backends) plus the previously-unpinned Float32 PIC cross-backend envelope (measured kick 1.55e-6, luminosity ~1e-7; pinned at 1e-5). **Retained on the ledger, deliberately:** for Float32 beams the CPU PIC pipeline runs its grids at Float64 (the workspace promotes through kbb) while CUDA runs beam-typed Float32 grids — a real cross-backend pipeline-precision asymmetry, discovered while fixing this row, whose resolution (promote CUDA's grids, costing the Float32 speedup, or follow-the-beam on CPU, changing CPU Float32 results) is a physics/performance trade for the owner. |
> | ~~Dead global-RNG code in `Beam.jl`~~ | **done (2026-08-08)** | `_default_rng` (both backend methods, zero call sites) is deleted, and `_alloc_randn`'s `rng` keyword is now REQUIRED instead of defaulting to the global Julia/CUDA RNG — the one caller always passed it, and the silent fallback was live code that would have put a future caller outside the counter-RNG guarantee without anyone choosing that. |
> | **CPU thread optimization for all solvers** | **PIC and gpic done (2026-08-09): 41.0 -> 3.0 and 65.5 -> 6.8 s/collide, 40.8 -> 4.1 s/turn end to end; the ceiling is memory bandwidth, measured** | Running record with every measurement: [`docs/history/cpu_threading_2026_08_09.md`](cpu_threading_2026_08_09.md). **Fix 2 (landed): conflict-free pair batching for PIC**, the structure `spectral.jl` already had — `collision_pair_batches` + a grown-in-place workspace pool + a lock inside the Green cache. Production point, s/collide at 16 threads: **41.03 (baseline `d0fb3f2`) -> 13.30 (fix 1) -> 4.20** , and the coordinate digest is `0x4625d8c583a1efa1` at 1/8/16/32/64/128 threads for all three — bit-identical to the pre-campaign HEAD, not merely equivalent. That needed the luminosity fold written by position in the COLLISION order and summed at the end; folding per batch would have reassociated it the way spectral's had to. `:source_slice` stays sequential (its union mesh depends on how much of the turn has been applied) and `:node` batches safely because its meshes are prebuilt. **It stops scaling past ~16 threads and the reason is structural**: no batch can repeat a slice, so 15 slices caps the pool at 15, and beyond that extra threads only add GC (now 20-27% of wall). The `Core.Box` tripwire caught a shared-workspace bug here that produced an all-NaN slice — hence the batched-vs-sequential pin asserts the schedule from an execution receipt rather than trusting it ran. **Fixes 3 and 4 (landed): the same batching for `gaussian_pic.jl`, then the fix-1 kick extraction it had never had** — 65.45 -> 26.16 -> **8.23 s/collide** at 16 threads, allocation 47.14 -> 6.28 GiB, GC 39% -> 12%, digest `0x58fc69d46333dfe0` unchanged from the baseline throughout. That confirms fix 1's reading on a second solver: the allocation was the loop compiling badly inside a long function. The `Core.Box` trap fired a third time in a new shape — `phiL/ExL/EyL` assigned in both branches of an `if`, harmless until a closure captured them; fixed with an `if` EXPRESSION. **All four solvers now measured at the production point, 16 threads, s/collide**: PIC 41.03 -> 4.20 (9.8x), gpic 65.45 -> 8.23 (8.0x), spectral 5.00 -> 4.88 and soft-Gaussian 2.93 -> 3.02 (both UNTOUCHED and re-measured against the baseline, bit-identical, because fixes 1-4 changed shared infrastructure — `_run_logical_workers`, `ExecutionAudit`, `_PICSlicePairGreenCache`). The two grid solvers were 8-13x slower than the other two and are now level with them. **Fixes 5 and 6 (landed): slices held resident, and the Green table threaded.** The pair loop no longer gathers and scatters a slice once per PAIR (15 round trips per turn where one suffices) — it holds each slice resident with a scratch twin, copies, kicks, swaps, and scatters once at the end; `:source_slice`'s union mesh reads the states, since the beam is stale until the collide ends. Then the Green table build, the largest block left at ~35% of a pair, threads over columns (every cell a pure function of its own `(i,j)`). Then fix 8 removed one of the two per-pair copies outright: direction 1 finishes reading slice i before direction 2 writes it, so slice i is kicked IN PLACE and only slice j needs a copy — and aliasing the larger (electron) side is where the traffic saving is. PIC production: 15.02 -> **9.39 s** at 1 thread, 4.31 -> **3.03 s** at 16, allocation 6.28 -> **1.68 GiB**, digest `0x4625d8c583a1efa1` unchanged throughout. **Fix 9** then made the per-interaction `vx`/`vy` virtual-position buffers reusable workspace slots instead of fresh allocations (3.82 MB x 450 interactions per turn): allocation **1.68 -> 0.74 GiB**, 1 thread 9.39 -> **8.81 s**, GC pauses 13 -> 7. **41.03 -> 2.99 s overall, 13.7x**, 2.9x from threads alone (8.81 -> 2.99), allocation down 8.5x from 6.28 GiB. **The campaign's most useful negative result, now instrumented**: `profiling/benchmark_collide_cpu.jl` reports thread utilisation from `/proc/self/stat`, and it shows CPU time MORE THAN DOUBLING from 1 to 16 threads (9.4 -> 21.1 s) for the same work. **Two different quantities, each mis-attributed once before being measured.** CPU-time inflation is dominated by GC threads (Julia scales them with `--threads`; `--gcthreads=4` cuts CPU 40.7 -> 26.4 s at 64 threads but does NOT improve wall time, 4.12 -> 4.71) — a red herring for the ceiling. **The wall-time ceiling is memory bandwidth**, established by three tests: (1) NOT the wavefront width — going 15 -> 31 slices nearly doubles available pair parallelism and lifts utilisation 38.6% -> 48.8%, and 32 threads is still slower than 16 (6.20 vs 5.83 s); (2) NOT NUMA latency — `numactl --cpunodebind=0 --membind=0` gives ~10% and does not change the shape; (3) POSITIVE CONTROL — shrink the working set until it is cache-resident (256k/102k over 31 slices) and the direction REVERSES, 32 threads beating 16 at 3.95 vs 4.13 s, same code and schedule. So the route to more threads is less traffic per unit of work, not finer division of the same traffic. **The wall-time cliff was this campaign's own nesting rule.** The pool caps at 15 slices, so `fld(nthreads, pool)` steps 1 -> 2 at exactly 30 threads, and so does the wall time: 3.82 s at 29 against 4.54 at 30 (cpu 25.9 -> 43.9). Splitting each pair's maps on top of an already-parallel pair loop costs more than it gives. With nesting removed inside the batched loop: **3.45 s at 16, 4.00 at 32, 4.36 at 64** — cliff gone, wide pools merely stop helping. That also explains the two earlier per-batch reverts: per-batch is a FINER nesting rule, and nesting was the problem. `_pic_map_particles` still earns its keep on the sequential path, which leaves the budget unset. **Timing is tracked too**: `profiling/nightly_benchmark.sh` appends one row per solver per run to the TRACKED `docs/history/cpu_benchmark_history.tsv` (timings, GC, CPU seconds, utilisation, allocation, digest). It ships INERT and opt-in per machine — the 2026-08-07 system-manager directive against scheduled long-running jobs on the 128-thread box binds it as it binds `test/nightly_suite.sh` — and it does not commit, since a cron job writing to `main` is an unattended write to shared history. **A performance regression test now guards this** (`@testset "CPU strong-strong collide allocation does not scale with the pair count"`): it asserts ALLOCATION, not wall time — deterministic and unflakeable, where a wall-clock bound would abort the whole gate on one flake — and it asserts the PROPERTY that a collide's allocation is set by the beam size rather than the pair count. Against `d0fb3f2` the old code allocates 110.7x the beam against 6.1x now and grows 1.98x when pairs quadruple against 1.14x, so both bounds (20x beam, 1.5x growth) discriminate with ~3x headroom; stable at 1/4/8/16/32 threads. **Wall time is the objective; utilisation is a diagnostic that can rise while wall time worsens.** Threads pay up to the bandwidth-set point (~16 here); past that a bigger pool costs 15-25%. **Next, by measured headroom**: (0) **gpic port DONE (fix 10)** — the hoist and single-copy form gave 8.23 -> **6.75 s** at 16 threads and 33.76 -> 27.50 serial, allocation 6.28 -> **1.02 GiB**, GC 12.3% -> 3.0%, digest `0x58fc69d46333dfe0` unchanged; smaller than PIC's gain because gpic's per-pair physics is a larger share of its pair, so the gather/scatter removed was a smaller fraction; (1) **spectral hoist DONE (fix 11)** — same per-pair gather/copy/scatter, same single-copy fix: 5.00 -> **3.98 s** at 16 threads, allocation 9.83 -> **5.23 GiB**, GC 27-30% -> 20%, digest `0x00c98cd00a439897` unchanged; its per-batch luminosity fold left alone on purpose (already pair-indexed, U6-5/U18-2). **Fix 12 then took the per-pair `Phi`/`Ex`/`Ey` field arrays, drifted sources and virtual positions onto reusable workspace slots** (L/R slots for the field triple, DIRECTION slots for the virtual positions, since the collide loop holds both directions' results for the luminosity): 3.98 -> **2.60 s**, allocation 5.23 -> **0.42 GiB**, GC 20% -> ~2%. Spectral overall 5.00 -> 2.60 s, 1.92x, allocation down 23x; the soft-Gaussian needs nothing (0.09 GiB, ~0% GC, still improving at 32 threads); (2) slice gather/scatter, still ~41% of the PIC collide and the source of the 6.3 GiB/collide that now caps thread scaling — each slice makes the beam round trip once per PAIR instead of once per turn, so resident per-slice buffers remove ~15x of it; (3) Green build 23% and field solves 20%, both trivially parallel per cell; (4) `FFTW.set_num_threads` is still nowhere, and threaded FFTW plans reassociate — measure the bit cost before adopting. Instrument: `profiling/benchmark_collide_cpu.jl`, which times `collide!` alone and prints a bitwise digest of both beams — the campaign's gate is that digest, not a tolerance. **The starting diagnosis, measured**: CPU PIC did not scale AT ALL — 13.67 s/collide at 1 thread against 13.23 at 64 and 15.05 at 128 (quarter-size point), because the pair loop, the deposit (production sits far below the mesh-scaled gate), every FFT, the Green build and all four per-particle loops were serial. **Fix 1 (landed)**: the kick and virtual-position loops moved into `_pic_apply_kick_range!` / `_pic_virtual_positions_range!` behind `_pic_map_particles`; 2.0x at 1 thread, 2.1x at 16, bit-identical at every count. Most of that is the FUNCTION EXTRACTION, not the threading — the loops compiled badly inside the long `_pic_interaction!` body, and threading them adds only 4.6% at production on top. Worker-count chunking is legal there because the callbacks fold nothing (U5-1/U5-2 governs folds), pinned anti-vacuously. The `Core.Box` tripwire caught a reused `sM` name on the first attempt, third time for that trap. **Correction (2026-08-10)**: the collide figures above are COLD-CACHE numbers — `collide!` builds a fresh Green cache and workspace pool per call, so the harness paid 450 Green-FFT copies (0.68 GiB) every repeat. The harness now uses the task path with a persistent `runtime_cache` as `execute!` does; production-shaped: PIC **2.17 s** and 0.26 GiB, gpic **5.91 s** and 0.26 GiB. Before/after used the same instrument at both ends so the speedups stand, and the end-to-end 40.8 -> 4.06 s/turn already went through `execute!`. History rows are tagged `nightly` (cold) vs `nightly-warm` (warm) because they are not comparable. **Machine-level, already useful**: `JULIA_THREAD_SLEEP_THRESHOLD=0` is worth 11.0 -> 8.4 s at 128 threads and changes no results; GC is 8-10% and not the ceiling; a pool wider than the data's parallelism costs rather than pays. Original row kept: | Test and optimize CPU threading for all four strong-strong solvers on the 128-thread/64-core box. Constraints set by the owner: the GPU paths stay UNTOUCHED, and CPU/GPU consistency checks (the backend-consistency contracts, plus the bit-parity pins where they exist) gate every optimization step. Starting facts, all measured 2026-08-08 at the production point (2.56M/1.024M, 15 slices, 200 turns, mean over 100–200, **16 threads**): pic 40.8 s/turn, gpic 65.0, spectral 6.6, gaussian 2.9 at Float64; Float32 was 1.5× SLOWER on the grid solvers until the grid-typing fix (mixed Float32 coords against Float64 grid metadata in the deposit/interp loops — now beam-typed, parity recovered, suite-pinned). Known leads: (1) **no `FFTW.set_num_threads` anywhere** — every CPU FFT is single-threaded, and PIC runs ~450 serial per-pair solves per turn, the visible Amdahl ceiling at high thread counts; enabling it is global and interacts with the `_run_logical_workers` pool (oversubscription where solves overlap threaded deposits) — measure, don't assume. (2) Thread-count sweep 16 → 64 → 128 per solver; the logical-worker parts should scale, the serial fractions will surface. (3) The matrix machinery is ready to reuse: runner `scratchpad/run_solver_matrix.sh` pattern (per-arm env, worktree-pinned code, turn-timing TSVs), the precision-switch harness recipe, and the 16-thread baselines in the 2026-08-08 session record. Protocol: per-fix commits, full-suite gate, and the CPU/GPU consistency check re-run after each optimization lands — an optimization that moves physics is a defect. |
> | Bmad reference cases for `misalign_convention=:bmad` | blocked on a tool | The **default** convention has no reference case: its reference point, rotation order, and now the frame a misalignment is quoted in against a `ref_tilt` are all read from Bmad source, never measured. `:madx` is pinned at ~5e-13 throughout. Needs Bmad in the validation path; one comparison would close all three. *(2026-08-14: a fourth rider folds in — an external reference case for `ThinAcceleratingCavitySpec`, which MAD-X cannot express (no reference-energy-changing cavity) and Bmad's `lcavity` can.)* *(2026-08-15: a fifth rider — a PURE curved quadrupole reference, `h != 0` with `b0 = 0`. MAD-X 5.03.06's SBEND `k0` is measured IGNORED by its PTC translation (outputs bit-identical with k0 absent, 0, 0.12, 1e-6), so `h != b0` has no spelling there; Bmad's independent `g` vs field would express it. The h = b0 curved channels ARE now PTC-pinned — `cfbend_quad_heavy` at the polygon working point, `cfbend_skew` for the odd Psi_1 branch, `cfbend_k3`/`cfbend_k5` for high orders through EFCOMP — all at ~5e-13.)* |
> | ~~Nightly full-suite gate on GPU machines~~ | **installed 2026-08-05; UNINSTALLED 2026-08-07 (system manager)** | CI has no GPU, so the CUDA half of the suite only runs where someone runs it — the dominant recorded failure class, and where the U15-4 device-IR regression hid. `test/nightly_suite.sh` runs the exact CI gate nightly and appends a date/commit/testsets/verdict/exit row to `~/.octopus_nightly/status.tsv`; **opt-in per machine** (a manual crontab entry; installing the package never installs the gate). It ran on the RTX 4500 Ada box 2026-08-05 → 2026-08-07 (first row PASS, 151 testsets) and was then removed at the **system manager's direction** — scheduled long-running jobs are not permitted there; the 08-06/08-07 FAIL rows (exit 143/137, external kills ~02:47) were the manager's, not the suite's. The gate script stays in the repo, inert, for any machine where it is permitted; until one exists, the CUDA half runs only by hand — run the CI invocation before trusting cross-backend claims. Details: `docs/current_runtime.md`. |
>
> ## Decided, deliberately not being done
>
> These are closed with reasons; reopen only if the stated condition changes.
>
> - **Soft-fringe solenoid** — only Elegant has one and it is a field-map
>   integrator, not a portable analytic model. Revisit if a fringe-region study
>   appears.
> - **`pz` fail-fast gap** — accepted on the grounds that production runs use
>   `allow_lost_particles`. Conditions that would reverse it are recorded.
> - **Node-solve caching / the `~1e-4` interpolation floor** — closed negative,
>   twice: it introduces more error than it removes.
> - **Curved-frame solenoid** — was closed on a wrong argument, then reopened and
>   **implemented**. The withdrawn closure is retained so the mistake is visible.
>
> Two habits this file has earned the hard way: **check the decision items
> (2b–2d) before implementing a phase-4 sub-item**, since the phase list predates
> them and the decision wins; and **a claim recorded here can be wrong** — several
> below were, and the corrections are kept next to the originals rather than
> replacing them.

## Slice longitudinal interpolation (from the 2026-07-25 z-scan)

Measurements and rationale:
[`docs/history/slice_longitudinal_interpolation_record.md`](slice_longitudinal_interpolation_record.md);
derivation: [`docs/theory/slice_longitudinal_interpolation.md`](../theory/slice_longitudinal_interpolation.md).

1. ~~**Per-slice-pair interaction grid resizing.**~~ **DONE (2026-07-25)** as
   `interaction_grid = :slice_pair|:source_slice`. Sharing one mesh per (source
   slice, direction) drops the transverse boundary jump from `~1e-3` to `~2e-9`
   relative — the ideal common-grid floor — lowers emittance growth on both beams,
   and is 10-39% *faster* (Green cache 450 -> 30 entries). CPU only; CUDA throws.
1b. **`:source_slice` does not generalize — superseded by the grid-determination
   program below.** The shared mesh must cover the source slice drifted across the
   field beam's *entire* longitudinal range, and a drifted slice grows as
   `sigma*sqrt(1+(s/beta*)^2)`. The drift span comes from the **field** beam's
   bunch length, the blow-up from the **source** beam's optics, so the governing
   ratio is `sigma_z,field / beta*,source` — and both directions run every turn.
   Measured at 15 slices on the real EIC pair:

       proton -> electron   ratio 0.10   hy 1.26-1.32
       electron -> proton   ratio 1.07   hy 2.70

   i.e. 2.7x coarser vertical cells (~7x worse `O(h^2)` field error) in one of the
   two production directions. Synthetic sweep: `hy` = 1.26 / 1.33 / 1.76 / 3.06 /
   5.87 at ratio 0.12 / 0.36 / 0.89 / 1.79 / 3.57. Arm F still showed reduced
   emittance growth *with* that penalty present, so the trade was net positive at
   `grid=(64,64)`, but it is unverified at production grids.

   An earlier plan here proposed **bounded-group sharing** (one mesh per `G`
   adjacent field slices). That is **withdrawn**: it only reduces the jump from
   every slice transition to every `G`-th, and node indexing (phase 4 below)
   removes it exactly at the same cost. Keep `:source_slice` as a
   weak-hourglass-only option until the program below lands.
2a. ~~**Why `:node` costs 3.52x at production.**~~ **PROFILED AND PARTLY FIXED
   (2026-07-26).** Decomposition (all at the production point, using
   `:slice_pair` and `:quadratic` on the same slow route to separate terms):
   route +0.4148 s/turn (48% of the gap), third solve +0.1754 (20%), node mesh
   building +0.2678 (31%).

   Mesh building fixed: the builder made `nb` passes over the source (one per
   node) and scanned each field slice twice. Now one pass each. CUDA production
   **1.1988 -> 1.0026 s/turn**. CPU, full lattice: **1.18x at
   50k/grid64 but 0.87x at 640k/256k/grid128** -- `:node` crosses over and becomes
   *faster* than the baseline at production-scale particle counts, because the
   baseline recomputes bounds per pair (N^2) while node does it per source slice
   (N), and bounds cost scales with particle count while solves scale with grid.
   **CPU has reached the goal.** The "1.5x floor" claim is retired. (An earlier
   `collide!`-only figure of 0.71x was a microbenchmark artefact and should not
   have been reported; all three cost claims in this work that came from
   `collide!` in isolation were later inverted.)

   Also fixed a correctness issue found by the parity test: lazy per-node building
   sized meshes from different source states (the source is kicked between pairs).
   All of a source slice's nodes are now built together from one state.

   **Remaining gap is the route** -- see 2b.
2b. ~~**Port `:node` to the CUDA wavefront route.**~~ **DONE (2026-07-26).**
   `:node` now runs on the indexed wavefront route via its own 6-plane path
   (`nplanes = 6 * npairs`, L/R/Z per direction), with a per-plane Green stack that
   removes the fixed two-planes-per-Green arithmetic. All three CUDA routes match
   CPU at ~6e-16; the sequential batched-FFT sub-route still assumes one mesh per
   pair and correctly throws.

   Measured at the production point, single process, same lattice:

       config                wall/turn  interaction  fields   lum   outside
       slice_pair wavefront     0.3238       0.3110  0.1471 0.0243   0.0128
       node wavefront           0.8097       0.3912  0.2145 0.0909   0.4185
       node sequential          1.0797       0.6377  0.4298 0.0966   0.4420

   The port is worth 25% (0.81 vs 1.08), and node's *interaction* is only 26%
   above base -- the 6-plane batching is efficient.

2c. ~~**Node prebuild: host-sync latency.**~~ **CONFIRMED AND PARTLY FIXED
   (2026-07-26).** Component decomposition of the 0.3812 s/turn prebuild:

       component      count    each      total   share
       mapreduce       3720  58.7 us   0.2185 s   57%
       green FFT        480   191 us   0.0915 s   24%
       slice gather      60  59.8 us   0.0036 s    1%
       (unaccounted)                   0.0675 s   18%

   Reductions confirmed dominant. Each `mapreduce` returns a scalar to the host
   and forces a device-to-host sync; the prebuild issued 3720 per turn. Fixed by
   broadcasting to a `K x n` matrix and reducing along the particle axis: 4
   kernels and 4 syncs per slice regardless of `K`.

       prebuild   0.3812 -> 0.1944 s   (predicted saving 0.2185, measured 0.1868)
       turn       1.1196 -> 1.0124 s

   Note the earlier estimate of 110 us per reduction was 2x too high; the ranking
   was right, the magnitude was not.

2d. **Remaining CUDA node gap, and an honest ceiling.** `:node` is 1.0124 s/turn
   against base 0.3238 (3.13x). What is left, in order:

   1. **Green FFT, ~0.09 s.** 480 builds per turn where the baseline's slice-pair
      cache persists. A geometry-keyed memo was tried and measured no gain even
      with `grid_quantize` (1.0981 / 1.1312 / 1.0852 at q = 0 / 1/8 / 1/4 against
      1.1196) -- the component measurement says the cost is real, so the memo
      likely had a key-matching bug. Worth one careful retry with an assertion on
      the hit rate.
   2. **Interaction excess, ~0.08 s.** Node's interaction is 0.3912 against base's
      0.3110 -- the third field solve.
   3. **Unaccounted prebuild, ~0.07 s.**

   **Correction: parity IS reachable; the 1.5x floor was a mis-count.** Comparing
   per-pair solve counts (3 vs 2) is the wrong accounting. Per source slice, over
   all `N` field slices:

       baseline                 2N planes
       :node, algorithmically   (N+1) node planes + N longitudinal = 2N+1
       :node, as implemented    3N

   Node planes are **shared between adjacent slices**: `F_R` for slice `s` *is*
   `F_L` for slice `s+1` -- same node, same drift, same mesh, same source. There
   are only `N+1` distinct node planes, not `2N`. The implementation recomputes
   each one twice. So the method needs **one extra solve per source slice** (~3%
   at N=15), not 50%.

   **Why the third solve exists at all:** node mode has two conflicting
   requirements. Transverse continuity needs each node's plane read on *that
   node's* mesh (so adjacent slices agree at their shared boundary); the
   longitudinal `phi_L - phi_R` needs both values on *one* mesh or its
   discretization error stops cancelling (measured 20-50% error, and the
   discrepancy is not a constant -- relative spread 1.51 -- so no gauge fix). The
   baseline never faces this because it puts every plane of a pair on one mesh,
   which is exactly why it has the discontinuity.

   **DECISION (2026-07-26): plane sharing is REJECTED. Do not implement it.**
   `:node` exists to remove a *numerical* discontinuity. Sharing a node's plane
   between its two adjacent slices would pay for that by freezing the source
   between the two uses -- trading away *physical* strong-strong
   self-consistency to fix a numerical artefact, which defeats the purpose of the
   option. Self-consistency is not negotiable for a performance number. `3N`
   solves stands; item 4e is closed, not deferred.

   Consequently `:node`'s solve cost is inherently 1.5x the baseline's `2N`, which
   shows up as the measured ~26% excess on the interaction stage (0.3912 vs
   0.3110). **All remaining optimization must come from the prebuild and Green
   FFTs, which are pure implementation and touch no physics.**

   Original blocker note, retained for the record: `F_R` computed for slice `s` is one step
   stale when slice `s+1` uses it, because the source is kicked in between. That
   is continuity breaker #3, measured at 2.2e-5 (`Dpx`) / 8.1e-5 (`Dpy`) -- an
   order of magnitude *below* the 1e-3 grid jump `:node` removes. Plausibly a good
   trade, but it is a **modelling** change to strong-strong self-consistency and
   should be decided on physics grounds, not for a benchmark. Note that pinning
   node *meshes* to turn start is geometry and is not the same thing as freezing
   the field.

2. ~~**CUDA `slice_interpolation=:quadratic`.**~~ **DONE (2026-07-26).**
   Ported to the batched-FFT routes — the production indexed wavefront, the
   gathered wavefront, and the sequential batched-FFT sub-route — via an
   additive 6-planes-per-pair path (L/M/R per direction with a per-plane Green
   stack, the same mechanism as the `:node` port; the 4-plane functions are
   untouched). CPU parity 2-4e-11 relative on coordinates and ~5e-16 on
   luminosity on all three new routes; the sequential non-async route keeps its
   earlier support. The one remaining unsupported combination is the non-batched
   async route (`cuda_async=true, cuda_batch_fft=false`), which throws.
   Measured cost on the indexed wavefront route (640k/256k, 15 slices, grid 128,
   collision + one-turn maps, mean over turns 11-30): linear 0.137 s/turn,
   quadratic 0.240 s/turn — **1.75x**, down from the 2.87x a CUDA user paid on
   the old sequential-only support. The excess over the CPU's +5% is the third
   solve on a route where field solves dominate the turn.
3. ~~**Does `:TSC` gain more than `:CIC` from `:quadratic`?**~~ **ANSWERED
   (2026-07-25): emphatically yes, and the two are multiplicative.** `:quadratic`
   gains 5.2x with `:CIC` but **105-188x** with `:TSC`, and the longitudinal
   boundary jump falls from 55% of peak to 0.1% (580x) instead of 13x. The `:CIC`
   result was measuring the deposition floor, not the interpolation order.
   `:quadratic` without `:TSC` captures about a twentieth of the available gain.
4. ~~**Multi-turn emittance growth.**~~ **MEASURED (2026-07-25)**, see the history
   record. Six arms, 4 seeds each. `slice_interpolation=:quadratic` does **not**
   resolve above seed noise (t=-0.09), and **neither does doubling the slice
   count** at 4x the cost (t=+1.56). `deposit_method=:TSC` (t=-6.93) and
   `interaction_grid=:source_slice` (t=-3.44 electron, -2.79 proton) both do.
   Conclusion: growth is driven by transverse field noise and mesh discontinuity,
   not by longitudinal reconstruction error. **This retires the premise behind
   the three-node work** — keep `:quadratic` as a field-accuracy tool only.
5. ~~**Per-turn re-slicing jitter.**~~ **QUANTIFIED (2026-07-26)**,
   `validation/pic_slice_boundary_jitter.jl` (example beams, PIC(64) collision +
   one-turn maps, 100k macros, 15 slices, 64 turns; std over turns / `sigma_z`):

       boundary set                     equal_area      normal_quantile
       outermost (z extrema, shared)    0.13-0.17       0.13-0.17
       internal, mean (electron)        0.0036          0.0022
       internal, mean (proton)          0.0027          0.00022

   The **extrema-pinned outermost boundaries dominate** by ~40x, exactly as
   suspected — they modulate the outer slices' widths (and so the longitudinal
   kick scale `1/(rb-lb)`) by ~15% of `sigma_z` every turn under *both* methods.
   Internal boundaries: `:normal_quantile` is 1.6x (electron) to 13x (proton)
   stabler than `:equal_area`. Remaining open question (new): whether pinning the
   outer boundaries to a robust estimator (e.g. `mu +- k*sigma`, mirroring
   `grid_extent=:sigma`) moves the emittance-growth measurement; that is an
   emittance-growth-harness arm, not another jitter measurement. Distinct from
   the grid-determination program below: that concerns the *transverse* mesh,
   this concerns the *longitudinal* slice boundaries.
6. **Duplicate boundary-plane solves** — folded into phase 4 of the
   grid-determination program below, which is what unlocks it.

## STATUS: CUDA `:node` optimization (2026-07-26)

Design rationale: [`docs/theory/node_interaction_grid.md`](../theory/node_interaction_grid.md).

**Where it stands, production point** (2.56M e- / 1.024M p, 15 slices, grid 128,
CUDA, 120 turns, mean over 60-120):

    base (slice_pair, wavefront)   0.3238 s/turn
    :node, wavefront               1.0124 s/turn   3.13x     <- current
    :node, sequential non-async    1.0286 s/turn
    (:node at session start)       1.1988 s/turn   3.52x

CPU has **met** the goal: 0.87x base at 640k/256k, grid 128, full lattice.

**Done this round**
- Ported `:node` to the CUDA indexed wavefront route (own 6-plane path). All
  three CUDA routes match CPU at ~6e-16.
- Node meshes built at turn start, not lazily: lazy building made the mesh depend
  on how much of the turn had been applied, which differs between routes and made
  CPU/CUDA disagree by 3.8e-5.
- Hoisted redundant field-slice gathers (225 -> 15 per direction per turn).
- Batched the bounds reductions: 3720 host-syncing `mapreduce` calls per turn ->
  240. Prebuild 0.3812 -> 0.1944 s.
- Green memo **tried twice and reverted both times.** The kernel is
  `G(r_field - r_source)`, so the first memo's absolute-origin key never repeated;
  re-keying on the relative offset was correct but bought only 0.009 s (prebuild
  0.1944 -> 0.1856, turn unchanged at 1.0124), and pairing it with
  `grid_quantize=0.125` measured **worse** (1.0417). Each of the 480 node meshes
  has a genuinely distinct relative offset, so there is nothing to reuse. The
  0.0915 s of Green construction is real but **not cacheable** -- it would need
  meshes to coincide, and node meshes are sized per node from distinct
  bounding boxes by construction.

**Remaining budget to base (0.3238)**

    node interaction excess   ~0.08 s   inherent: 3N solves vs 2N (see below)
    green FFT construction    ~0.09 s   480 builds/turn; NOT cacheable (see above)
    prebuild, other           ~0.10 s   unaccounted portion of the 0.1944 s
    (measured 1.0124 total; the above do not yet sum -- some is lattice/overlap)

**Hard constraint, decided 2026-07-26: `:node` will not go below ~1.5x the
baseline's solve count.** Only `2N+1` of its `3N` planes are distinct, but
realizing that requires sharing a node's plane between its two adjacent slices,
which freezes the source between the two uses. That trades *physical*
self-consistency for a *numerical* fix and defeats the option's purpose. Rejected;
item 4e is closed, not deferred.

**Methodological note for whoever continues.** Six hypotheses formed by reading
code were refuted by measurement in this work: persistent Green cache (slower),
geometry-keyed memo v1 (no gain -- wrong key), geometry-keyed memo v2 with the
correct key (0.009 s, and worse with quantization), luminosity gathering
(0.002 s),
"0.77 s outside instrumentation" (invalid cross-harness comparison), and a 2x-off
per-reduction latency estimate. What worked every time was the per-phase
instrumentation and component decomposition against call counts. **Profile, do not
reason from the source.** And never quote a cost from a `collide!`-only
microbenchmark -- every such number in this work was later inverted.

## Interaction-grid determination (the smoothness program)

The transverse mesh is currently a function of the *slice index*, while the
physics it discretizes is smooth in `z`. That is the root cause of the
`~1e-3` transverse kick discontinuity at every slice boundary, and of the
turn-to-turn grid jitter. Two independent defects feed it:

- **Where the grid sits** depends on the field particle's slice, so it is a step
  function of `z` (phase 4 fixes this).
- **How big the grid is** is set by a *sample extremum* (`min`/`max` over
  macroparticles), which is `O(1)`-noisy: for `n` per slice the maximum is
  `sigma*sqrt(2 ln n)` with Gumbel fluctuation `sigma/sqrt(2 ln n)`, about **6-7%
  of a 4-sigma box** from shot noise alone, plus a systematic drift with slice
  population (`n=2000 -> 3.9 sigma`, `n=4000 -> 4.07 sigma`). Phases 0-3 fix this.

Run the phases in order; phase 1 is a hard prerequisite for phase 2.

### Phase 0 ~~(open)~~ **DONE (2026-07-26)** — the premise, measured

`validation/pic_grid_extent_stability.jl`. Relative variation of the mesh box,
200k/beam, 15 slices, 8 turns:

    estimator   slice2slice x/y        turn2turn x/y        dropped
    :extrema    5.3e-2 / 5.1e-2        5.2e-2 / 4.8e-2      0
    :sigma      6.5e-3 / 1.3e-2        1.0e-2 / 1.4e-2      0
    :quantile   7.2e-2 / 6.6e-2        6.9e-2 / 6.2e-2      0

The predicted ~6-7% extrema jitter is confirmed. `:sigma` is **4-8x stabler**,
against a prediction of >=10x -- the prediction was optimistic.

### Phase 1 ~~(open)~~ **DONE (2026-07-26)** — out-of-range deposition

Both stencils on both backends now return **zero weights** outside `[0, n-1]` or
for non-finite input, instead of clamping the index while keeping the weight (a
spurious boundary charge sheet) or throwing `InexactError` (CPU) / poisoning the
whole charge grid through the atomic add (CUDA). The CPU/CUDA divergence on
non-finite coordinates is closed. Dropped particles are counted in
`_PICCPUWorkspace.dropped`, never silent. Default path bit-identical: the branch is
unreachable under `:extrema` sizing.

This does **not** close the wider non-finite task below — it makes robust sizing
safe, but detection, reporting and policy for diverging particles remain open.

### Phase 2 ~~(open)~~ **DONE (2026-07-26)** — `grid_extent`

`grid_extent = :extrema` (default, bit-compatible) or `:sigma` with
`grid_extent_sigma = 6.0`. `:sigma` addresses a *different* breaker than `:node`:
node indexing removes the slice-boundary jump exactly but does nothing about
turn-to-turn mesh jitter, which `:sigma` cuts 5x.

**`:quantile` was implemented, measured and removed.** At a coverage target tight
enough to avoid charge loss the target rounds to *all* particles for realistic
slice populations, so it degenerates to the extremum and adds histogram
quantization noise -- measured worse than `:extrema`. Its useful regime needs loose
coverage, which the charge-loss arithmetic rules out (dropping `f` of charge at
radius `R` costs `~ f*(sigma/R)`; `f=1e-3` at `5 sigma` is `2e-4`, the same order
as the discontinuity being removed). Shipping a dominated option would have been
speculative surface.

### Phase 3 ~~(open)~~ **DONE (2026-07-26)** — `grid_quantize`

Snaps the extent to a `2^q` ladder and origins to whole cells; `0` disables
(default, bit-compatible). A mesh differing by 1% from its neighbour produces
essentially the same jump as one differing by 50% -- only *identical* meshes
cancel. Distinct meshes across 225 slice pairs:

    :extrema q=0     225        :extrema q=1/8    29
    :sigma   q=0     225        :sigma   q=1/8     7

The two compose: `:sigma` alone collapses nothing, quantization alone gives 29,
together 7.

### Phase 4 — index the grid by the interpolation node ~~(open)~~ **DONE (2026-07-25)**

Shipped as `interaction_grid = :node`. Default unchanged and bit-identical to
HEAD (luminosity, coordinate hash and Green-cache counters all match exactly).
Results are in the theory note Section 10.4 and the history record Section 3.4.

- Transverse boundary jump `1.0-1.6e-3` -> **`1.1e-9`** (roundoff floor).
- Cell coarsening **1.11x / 1.05-1.08x** against per-slice-pair meshes, with no
  hourglass sensitivity — against `:source_slice`'s up to **2.70x**.
- Turn time at 1M/beam, 15 slices, grid 128: **0.64x** (36% *faster*), because
  each node's Green FFT is built once and reused by both adjacent slices.
- **`:node` supersedes `:source_slice` on every axis.**

**The longitudinal trap (recorded so it is not re-discovered).** Putting each of a
slice's two planes on its own node mesh makes the longitudinal jump explode to
**14x** the peak kick. `Delta p_z ~ phi_L - phi_R` is a small difference of large
numbers whose discretization error only cancels within one mesh. The gauge-offset
hypothesis was tested and refuted (relative spread 1.51 across transverse
positions, so it is not a constant). The fix is a third solve: node `s+1` is
re-solved on node `s`'s mesh for the longitudinal difference, and each node mesh
must cover the next node's drift as well as its own.

**Residual, now the leading term:** continuity breaker #3 — the shared node is
solved once per adjacent slice with the source kicked in between. Measured `Dpx`
2.2e-5, `Dpy` 7.6-8.1e-5, i.e. a `~1e-4` floor roughly 40x below the mesh jump it
replaced. ~~**This is the next thing to attack.**~~ **Attacked and closed
negative (2026-08-01)** -- the obvious fix, node-solve caching, removes this
discontinuity but introduces a larger systematic error in its place. See 4e.

Still open from this phase:

- ~~**4a. Z-scan the hybrid solver**~~ — **DONE (2026-07-26)**,
  `validation/gaussian_pic_zscan.jl`, this time through the hybrid's own solve
  path (`_gpic_solve_drifted_field!` + the analytic add-back with production
  zL/zR blending). Two results. (1) On a **common grid** the hybrid's
  longitudinal interpolation error and boundary jump **equal pure PIC's** — the
  analytic term carries the total field's z-curvature, so the reconstruction
  error is a property of the total field, not of what sits on the mesh.
  (2) On **per-slice-pair meshes** (identical boxes for both solvers) the
  mesh-resizing jump falls 2.8x in x but only **1.10x in y**, against the ~11x
  the residual-fraction argument predicted (`||dQ||/||Q|| = 0.088` at 28k
  macroparticles/slice). **The prediction is refuted for the flat-beam-critical
  vertical component**: at these statistics the deposited residual is mostly
  shot noise, whose mesh dependence does not scale with the smooth-residual
  amplitude. Consistent with the recurring lesson that systematic field-accuracy
  gains do not transfer to noise-driven quantities; `:node`/`grid_quantize`
  remain the discontinuity fixes for the hybrid too.
- ~~**4d. CUDA `:node`**~~ **DONE (2026-07-26)** on the sequential non-async route
  (`batch_mode=:sequential`, `cuda_async=false`), CPU parity 9.5e-16 and luminosity
  parity 2.7e-16. ~~The wavefront and batched-FFT routes assume one mesh per slice
  pair and throw.~~ **Stale as of 2b (2026-07-26), re-verified 2026-08-01:**
  `:node` runs on wavefront-async, wavefront-sync and sequential-sync alike, so
  no CUDA route *errors* on it.

  **That does not make it a default candidate on CUDA, and it is worth being
  explicit because the CPU and CUDA answers point opposite ways.** Per 2b at the
  production point, `slice_pair` wavefront is `0.3238 s/turn` against `:node`
  wavefront at `0.8097` -- **2.5x slower**. The "36% faster" result is CPU only
  (1M/beam, 15 slices, grid 128), where `:node` crosses over because the baseline
  recomputes bounds per pair. Quoting the CPU crossover as though it held on GPU
  is a mistake that has now been made once; on CUDA the 7.4%/30% emittance gain
  costs 2.5x wall time and is a trade, not a free win.
- ~~**4e. Node-solve caching**~~ — **CLOSED NEGATIVE (2026-08-01), and it had
  already been closed on principle by 2d on 2026-07-26** ("plane sharing is
  REJECTED... item 4e is closed, not deferred"). This entry still read "gated on
  the residual proving worth removing", so the document contradicted itself and
  the stale half got implemented before the decision was found. The measurement
  below is therefore redundant as a *decision* and useful only as the number 2d
  asserted without one: 2d rejected sharing because it trades physical
  self-consistency for a numerical artefact; the measurement says how much --
  `3.0e-4` introduced against `8.1e-5` removed at a production kick.

  **Lesson for the reader: check the decision items (2b-2d) before implementing
  a phase-4 sub-item.** The phase list is older than the decisions taken during
  the CUDA optimization, and where they disagree the decision wins.

  Implemented, measured, and reverted. Both halves of the promise held: a one-slot rolling
  cache per (source slice, direction) made the shared boundary `C^0` exact
  including the source state, and cut solves from 324 to 180 (`0.556x`, exactly
  `n/2 + one cold start per source slice`). One slot suffices because
  `_slice_collision_order` visits a fixed source slice's field slices
  monotonically, so ~12 MB at 15 slices and grid 128 rather than the ~190 MB a
  full per-node cache would need.

  **Caching the *solve* is a different thing from the caching already in place,
  and only the former touches physics.** `_pic_build_node_grids!` already stores
  `(source_grid, field_grid, green_fft)` per node -- the same contract
  `green_cache` has for `:slice_pair`. That is physics-neutral **because the
  charge is re-deposited from the current source on every pair**, so a kicked
  source is fully accounted for; only the mesh geometry and the Green kernel are
  reused, and neither depends on the source state. 4e asked to cache the solved
  field (`phi, Ex, Ey`) instead, which skips the re-deposition -- and skipping
  the re-deposition *is* freezing the source. The safe caching was already done;
  what 4e proposed was precisely the part that is not safe to cache.

  **It is still wrong, and the reason is sharper than "staleness": caching
  deletes a real effect rather than smoothing it.**

  The source evolution between adjacent field slices **is physics.** The source
  slice really is deflected by field slice `j` before it meets `j+1`. What is
  *not* physics is the shape: two field particles an infinitesimal distance
  either side of a slice boundary meet the source at collision points differing
  by `eps/2`, so the true variation across that boundary is `O(eps)` and
  continuous. Slicing concentrates it into a finite step. **The effect is real;
  the step is the discretization.**

  That distinction decides the fix. Re-solving gets the right *amount* of
  evolution in the wrong (stepped) distribution. Caching gets **too little** --
  the second slice never sees the intervening kick at all -- so it does not
  smooth the step, it removes the physics that produces it. Which is why it cost
  `3.0e-4` instead of being roughly neutral. Measured against kick strength, 40k
  macroparticles, 9 slices, grid 64:

      kick/divergence   luminosity diff   relative dpy error introduced
      33.4              7.5e-3            0.229
      0.447             4.7e-6            3.0e-3
      0.045             4.9e-8            3.0e-4
      0.0045            5.0e-10           3.0e-5

  The introduced error scales as the kick (luminosity as its square), while the
  discontinuity being removed is fixed at `Dpy 8.1e-5`. **At a production-like
  kick (`~0.05` of the divergence) caching introduces `3.0e-4`, roughly 3.7x
  more error than the `8.1e-5` it removes** -- and introduces it as a systematic
  field bias everywhere rather than as a jump at one boundary. The two only
  cross over near `kick/divergence ~ 0.005`, which is not a collision anyone
  runs.

  The first attempt measured `7.5e-3` on luminosity and looked catastrophic;
  that run had `rms px` going 0.002 -> 0.066, i.e. **33x the beam divergence**,
  which is a stress test rather than a collision and maximally penalizes
  staleness. The scaling table is the honest version, and the conclusion
  survives it.

  Not gated on the emittance-growth run, deliberately: confirming that a change
  which introduces more error than it removes also fails to help dynamics is not
  worth the compute. Reverted rather than kept behind a flag -- a knob nobody
  should turn is a maintenance cost, and the measurement lives here instead.

**With 4e closed, the `~1e-4` node floor is the accuracy limit of the node route,
and the framing above says what a real fix would have to do: distribute the
source evolution rather than delete it.** Reusing a solve removes the effect;
re-solving steps it. The continuous version is to interpolate the *source state*
across the node -- solve the shared node from a source drifted/kicked to the
boundary rather than from either adjacent slice's endpoint state -- so the
`O(eps)` physical variation is represented as `O(eps)` instead of as a step. Not
designed, not costed, and gated on the dynamics evidence below, which says the
payoff is likely unmeasurable.

A consistency check that supports leaving it alone: if the jump is the
discretization of a real effect, more slices means a smaller kick per slice and
therefore a smaller jump. The record measured doubling the slice count and found
**no** emittance improvement (t = +1.56, marginally worse), which is what you
would expect if the effect is real but small.

**The dynamics case for attacking this floor at all is weak**, and that should be
weighed before anyone spends more on it.
[`docs/history/slice_longitudinal_interpolation_record.md`](slice_longitudinal_interpolation_record.md)
Section 4 measured that artificial vertical emittance growth here is driven by
*transverse field noise and mesh discontinuity*, not by longitudinal
reconstruction error: `:TSC` deposition moved it 12.7%, a continuous mesh moved
it 7.4%/30%, while more nodes, more slices, and both together moved it not at
all. The jump that bought those gains was `~1e-3`; this residual is `2.2e-5` to
`8.1e-5`, 12-45x smaller. Expect any dynamics payoff to sit below the noise floor
of that measurement.

### Metrics and acceptance (all phases)

- boundary jump -> `validation/slice_longitudinal_zscan.jl` (already has a
  grid-mode dimension)
- field error vs a fine reference -> `validation/pic_gaussian_field_validation.jl`
- does it matter -> `validation/slice_interpolation_emittance_growth.jl`, adding
  one arm per estimator

**Acceptance bar, learned the hard way:** measure **both collision directions**
(the `:source_slice` cost was understated ~2x by testing only one), compare
against the grids production actually builds rather than a convenience reference,
and confirm the field error did not degrade while the jump improved.

## Non-finite coordinate detection (independent task)

**STATUS: DONE (2026-07-26).** N1 and N4 are implemented; N2 is decided
(fail-fast, not configurable — see below); N3 is closed as redundant.

- **N1 (chokepoint detection):** `isfinite` checks on the O(1) *results* of the
  reductions that already scan every coordinate — the PIC grid-bound reductions
  (CPU and every CUDA route, including the indexed-wavefront fused bounds and
  the node-mesh builds), the slicing boundary extrema/quantiles (the earliest
  scan of `z`, both backends), the soft-Gaussian slice moments (CPU, CUDA
  sequential, and a device poison flag folded into the fused wavefront
  moment-build kernel and read back with the once-per-turn luminosity
  transfer), the hybrid's margin-box bounds, and the spectral Dirichlet box.
  Zero hot-path cost; the offending slice is scanned for particle
  identification only on the failure path. The error names the collision
  label, turn, slice pair, particle index, and every coordinate of the first
  offending particle (`_nonfinite_coordinate_error` in
  `src/tasks/strongstrong/interface.jl`).
- **N2 (policy):** fail-fast is the policy, deliberately **not** configurable.
  Quarantine would introduce a lost-particle concept the solvers do not have:
  `_pic_kbb1`/`_pic_kbb2` normalize by the macroparticle count, so silently
  dropping particles would change the kick scale and luminosity normalization.
  A single-value configuration option would be speculative surface (AGENTS.md).
- **N3 (periodic sweep):** closed as redundant — the chokepoint checks already
  run every turn for every coordinate that reaches a mesh (`x, px, y, py, z`).
  The one gap is a non-finite `pz` with all other coordinates finite, which is
  caught one turn later when the ring map propagates it into `z`.
- **N4 (tests):** 21 CPU and 18 CUDA assertions in `test/runtests.jl`
  ("Non-finite coordinates fail fast at solver chokepoints") cover every
  solver, every CUDA route, `NaN` and `Inf`, both beams, and verify the
  luminosity-schedule `NaN` sentinel is not mistaken for a failure.

Original analysis retained below for the record.

Nothing in tracking or the Poisson solvers checks for `NaN`/`Inf` coordinates, and
the two backends disagree about what happens when one appears. This is a
correctness-and-safety item in its own right, but it should land **with phase 1 of
the grid-determination program**, because both are the same question — what to do
with a particle that is not representable on the mesh — and both live in the same
deposition code path.

**What happens today (pre-fix)**

- **CUDA silently poisons.** `_cuda_pic_cic_weights` clamps `base` into
  `[1, n-1]`, so there is no out-of-bounds write; but the weight
  `min(max(u - floor(u), 0), 1)` stays `NaN` and flows into
  `CUDA.@atomic charge[ix,iy] += NaN`. One bad particle turns the whole charge
  grid `NaN`, hence the field, hence every particle in that slice pair — and it
  spreads on later turns.
- **CPU throws.** The same input reaches `floor(Int, NaN)` in `_pic_cic_weights`
  and raises `InexactError` from deep inside a kernel, with no indication of which
  particle, slice, or turn.
- So identical physics **crashes loudly on CPU and silently corrupts on GPU.**
  That divergence is the strongest argument for doing this.
- Downstream, reductions launder the failure: luminosity, `beam_statistics` and
  `MomentObserver` all produce `NaN` with no indication of the origin, and a run
  can emit `NaN` for thousands of turns without stopping.

**Design constraints**

1. **`NaN` is already a sentinel.** `compute_luminosity ? ... : T(NaN)` means
   "not evaluated this turn" and `StrongStrongTask` omits those rows. Detection
   must therefore key on **coordinates**, not on reduction outputs, or it will
   fire on every unscheduled turn. Do not repurpose the sentinel.
2. **Near-zero hot-path cost.** Fold `isfinite` into reductions that already scan
   every coordinate — the grid-bound `min`/`max` in `_pic_interaction!` and
   `_pic_prepare_interaction`, and `_slice_transverse_moments`. No extra pass.
3. **Backend parity.** Whatever the policy, CPU and CUDA must do the same thing;
   a CPU/CUDA consistency test should cover the non-finite case explicitly.

**Plan**

- **N1. Detect at the existing chokepoints.** Add `isfinite` to the bound and
  moment reductions. On failure report turn, beam, slice, particle index and which
  coordinate — not just "NaN encountered".
- **N2. Decide the policy** and make it explicit configuration rather than
  emergent behaviour: fail fast (default) versus quarantine. Quarantine implies a
  **lost-particle concept**, which the code does not have today and which is a
  real design change: `_pic_kbb1`/`_pic_kbb2` normalize by `length(beam.rep)`, so
  removing particles changes the kick scale and the luminosity normalization.
  Do not add it casually.
- **N3. Optional periodic check.** A full `isfinite` sweep every `n` turns
  catches divergence early at negligible amortized cost, for runs where the
  chokepoint checks are considered too weak.
- **N4. Tests.** Inject a non-finite coordinate and assert it is caught at the
  right place with a useful message, on **both** backends, plus a test that the
  luminosity sentinel is not mistaken for a failure.

Related: phase 1 of the grid-determination program replaces the silent
out-of-range clamp with a defined policy and a counter. `NaN` handling should
reuse that same mechanism and counter rather than inventing a second one.

## New items from the 2026-07-24 Poisson-solver review

See [`docs/history/poisson_solver_review_2026_07_24.md`](poisson_solver_review_2026_07_24.md)
for the measurements behind each of these.

1. ~~**Fourth-order gradient in `_pic_field!`.**~~ **DONE (2026-07-25)** as the
   opt-in `field_derivative=:second|:fourth`; `:second` is the default and is
   bit-identical to all earlier results. CPU plus all three CUDA kernels, with
   CPU/CUDA parity tests for both settings. Gives ~1.6x lower median field error.
   **It does not reduce multi-turn emittance growth** (Section 11 of the review):
   it removes systematic truncation error, not shot noise. Enable it for
   field-accuracy work, not for dynamics.
   *(An earlier version of this list recommended a Vico-Greengard-Ferrando kernel
   here as the highest-value item. That is **withdrawn for round and mild-aspect
   beams**: swapping the integrated log kernel for a node-sampled one changes the
   round-beam field error by 0%, so the kernel is not the bottleneck there. VGF
   remains worth evaluating for high-aspect-ratio beams, where the kernel does
   matter — 3.1x at 25:1 — but Octopus's integrated kernel already captures most
   of that gain. See Section 3.3.)*
2. ~~**Measure multi-turn artificial emittance growth per solver and per grid.**~~
   **DONE (2026-07-25)**, Section 11 of the review: 1000 turns = 10 electron
   damping times at production statistics, with the undamped proton beam as the
   noise integrator and a no-collision control. Headline: `grid=(64,64)` is the
   only configuration still growing at the end of the run; everything at
   `grid >= 128` is indistinguishable. **The single-seed caveat is now resolved:**
   Section 18 repeated the configurations the recommendation depends on at three
   seeds. The conclusions survive the error bars -- PIC(64,64) is separated by
   ~30 sigma (1.29 +- 0.18 against 0.632 +- 0.021) and is the only run still
   rising, while PIC(128,128) and GaussianPIC(64,64) remain indistinguishable
   (0.632 +- 0.021 against 0.653 +- 0.016, within one combined sigma), so the
   recommendation to prefer PIC(128,128) on cost stands.
   Original text follows.
   Measure multi-turn artificial emittance growth per solver and per grid.
   The production case is many turns in a ring, where correlated PIC noise drives
   artificial emittance growth. Single-turn field error (the only thing currently
   validated) is not the right figure of merit. This is the highest-value *physics*
   follow-up, and it is the measurement that would confirm or refute the hybrid
   solver's main selling point.
3. ~~**CPU indexed-slice path.**~~ **CLOSED NEGATIVE (2026-07-25).** Implemented
   as a `cpu_indexed_slices` flag, verified bit-identical, measured **4-8%
   slower** at every size and grid, and reverted. Each slice's arrays are
   traversed several times per interaction, so gathering pays one indirection and
   then gets contiguous access, while views pay it on every access. CUDA benefits
   (2.3x) because there the gather is a separate kernel launch and coalescing
   dominates. The earlier "~23% of a CPU turn" estimate is withdrawn. See
   Section 19 of
   [`poisson_solver_review_2026_07_24.md`](poisson_solver_review_2026_07_24.md).
4. ~~**Add `luminosity_schedule` to `SpectralPoissonSolver`.**~~ **DONE** (CPU +
   CUDA, with a 32-assertion effectiveness test at the consumer boundary).
   `GaussianPoissonSolver` was deliberately left without it: its luminosity is a
   by-product of the per-particle kick and costs 0%, so the knob would be a no-op.
   Documented as intentional in `?AbstractPoissonSolver`.

5. ~~**Document that TSC is the right deposition for the hybrid.**~~ **DONE** in
   the `GaussianPICPoissonSolver` docstring. Original text:
   Document that TSC is the right deposition for the hybrid. `gpic_TSC` beats
   `gpic_CIC` at nearly every grid and aspect ratio, while `pic_TSC` never beats
   `pic_CIC`. Neither the docstring nor the theory note mentions this.
6. ~~**Strengthen the `green_type=:standard` warning.**~~ **DONE** in the
   `PICPoissonSolver` docstring. Original text:
   Strengthen the `green_type=:standard` warning. At 25:1 aspect ratio its p95
   field error is 17x worse than `:integrated`. The docstring currently only calls
   `:integrated` "the robust default".
7. ~~**Guard the spectral Dirichlet box against drifted sources.**~~ **DONE
   (2026-07-25)**: `_spectral_box_drifted` bounds the drift by
   `(max|z1| + max|z2|)/2` and is used by both the CPU and CUDA 6D paths. It can
   only enlarge the box and is a no-op at the recommended `domain_factor=8`, so
   the production configuration is unchanged. Covered by a test.

## Gaussian-Subtracted PIC Solver (Hybrid Analytic-PIC)

**Status (2026-07-24): CPU and CUDA both complete and validated.**
`GaussianPICPoissonSolver{T} <: AbstractPoissonSolver`
(`src/tasks/strongstrong/gaussian_pic.jl`) composes `PICPoissonSolver` plus
`margin_sigma`, `neutralize`, `coupling_tol`, auto-registers, and reuses the PIC
CPU leaf helpers (grid, integrated-log Green FFT + slice-pair cache,
interpolation, luminosity). It implements the erf-integrated Gaussian subtraction
(CIC + TSC), the exact Bassetti-Erskine transverse add-back, and the
covariance-transport + centroid longitudinal add-back. The full `test/runtests.jl`
suite passes with three added testsets; `validation/gaussian_pic_field_validation.jl`
shows the systematic field-accuracy gain (hybrid at grid 48 matches/beats PIC at
128; 9-20x median at coarse grids, 2.6-4.1x at 128). The method and formulas are
in [`gaussian_subtracted_pic_solver.md`](../theory/gaussian_subtracted_pic_solver.md).

**CUDA path complete and optimized (2026-07-24).**
`src/tasks/strongstrong/gaussian_pic_cuda.jl` implements the indexed wavefront
path (default, no gather/scatter) plus a non-indexed wavefront fallback and a
sequential reference path. It reuses the PIC batched-FFT solve (with an injected
per-plane Gaussian subtraction), the soft-Gaussian batched device moment kernels,
and the batched-bounds prepare; the kick adds the Bassetti-Erskine field per
particle. **CPU/CUDA bit-parity** (lum ~2e-16, coords ~5e-13; a "CUDA GaussianPIC
solver matches CPU" testset covers both wavefront paths and 6D on/off).
Performance (512k/256k, RTX 4500 Ada): GaussianPIC@128 **0.37 s (1.6x PIC)**,
GaussianPIC@64 **0.28 s (1.2x PIC@128) with equal-or-better accuracy** — since the
hybrid's systematic accuracy is grid-independent (hybrid@64 ≈ PIC@128). See
`docs/history/strong_strong_gaussian_pic_optimization_history.md`.

**Scaling caveat (2026-07-24 review).** Those ratios were measured at **512k/256k**
macroparticles, one fifth of the production case. The hybrid's extra cost is the
per-field-particle Bassetti-Erskine add-back, which scales with the particle count
while the grid work does not, so the ratio degrades with beam size. Re-measured at
the full production case (2.56M/1.024M) over 200 turns, the hybrid is ~2x the PIC
time, not 1.2-1.6x. The accuracy claim (hybrid@64 ≈ or better than PIC@128) is
independently confirmed. See
[`poisson_solver_review_2026_07_24.md`](poisson_solver_review_2026_07_24.md).

**Status (updated 2026-07-25): complete.** The coupled (rotated) subtraction
branch (`coupling_tol < Inf`) is implemented and validated on the CPU path **and
on the default CUDA route** (`batch_mode=:wavefront`, `cuda_indexed_wavefront=true`),
with CPU/CUDA parity at 3.5e-17; the two non-default CUDA routes raise rather than
silently running the uncoupled subtraction. Steps 1-8 below are DONE.

Also fixed in the same pass: GaussianPIC's CUDA routes silently ignored
`green_cache`, so the CPU expanded each slice-pair grid by
`1 + slice_pair_green_growth` and CUDA did not, costing backend reproducibility at
the *default* settings. See Section 21.2 of the review. Both remaining sub-items are now closed:
GaussianPIC CUDA phase timing is implemented (with `gpic_moments`/`gpic_profiles`
counters), and it shows the host-side erf profile build is only **3.3%** of
interaction time against the kick's 36%, so tuning it is not worthwhile. See
Section 22 of the review.

Key files to touch (mirror the existing PIC structure):
`src/tasks/strongstrong/interface.jl` (solver struct + option schema),
`src/tasks/strongstrong/pic_cpu.jl` (`_pic_interaction!`, deposition, field
solve, interpolation), `src/tasks/strongstrong/pic_cuda.jl` (CUDA parity),
reusing `gaussian_beambeam_kick` / `faddeeva_w`
(`src/elements/strong_beam.jl`, `src/math/SpecialMath.jl`) and the slice-moment
helpers in `src/tasks/strongstrong/slicing.jl`.

### Implementation plan (priority order)

1. **Expose the options, CPU-first.** *(Historical: this step describes an
   abandoned design. The implementation is a separate `GaussianPICPoissonSolver`
   type composing a `PICPoissonSolver`, with the shorter field names
   `margin_sigma`, `neutralize`, `coupling_tol` — not a mode of `PICPoissonSolver`
   with `gaussian_subtract_*` fields.)* Add a mode to `PICPoissonSolver` with these
   public fields (all with explicit off/default so behavior is user-controlled):
   - `gaussian_subtract::Bool=false` — master flag; `false` is bit-identical to
     the current PIC path.
   - `gaussian_subtract_margin_sigma::Real` — box margin $m$ of Section 6
     (default ~5; `0` = off, i.e. keep the ordinary particle-wrapping box).
   - `gaussian_subtract_neutralize::Bool` — discrete charge neutralization of
     Section 6 (default `true`; `false` relies on the margin alone).
   - `gaussian_subtract_coupling_tol::Real` — correlation-coefficient threshold
     $r_{\text{tol}}$ of Section 7 (default `Inf` in the first cut = always
     uncoupled; finite value enables the coupled branch once implemented).

   Note this is a **fixed grid-point count** feature: `grid` ($N_x\times N_y$) is
   unchanged; only the adaptive box grows, so the FFT cost is untouched. Register
   each field in `_PIC_SOLVER_OPTION_SCHEMA` with a runtime consumer, add activity
   rules in `_pic_option_active` (the subtraction options are inactive when
   `gaussian_subtract=false`; `coupling_tol` is inactive until the coupled branch
   exists), and default so the current path is bit-identical when off. Run
   `validate_configuration_metadata()` and the public-configuration effectiveness
   contract afterward (per `AGENTS.md`).

2. **Shape-consistent Gaussian grid `Q_G` (the `erf` term).** Implement the
   separable node arrays `g_x`, `g_y` from Section 5 for `:CIC` (needs `E0,E1`)
   and `:TSC` (needs `E0,E1,E2`), using `SpecialFunctions.erf` (CPU) and a device
   `erf` on CUDA. Build them from the slice's **drifted** moments at the left and
   right field-slice boundaries (transport `mu, Sigma` by the drift `s`, matching
   the drifted-source deposition already in `_pic_deposit_drifted!`). Subtract the
   outer product `N_s * g_x ⊗ g_y` from the deposited particle grid *before* the
   Green-FFT convolution in `_pic_solve_drifted_field_with_green_fft!`. Cost is
   `O(Nx+Ny)` to build plus `O(Nx*Ny)` to subtract — negligible vs. the FFT.

3. **Analytic add-back at the field particles.** In the field-particle kick loop
   of `_pic_interaction!`, add `2*kbb * N_s * gaussian_beambeam_kick(sigx', sigy',
   x-mux', y-muy')` (drifted moments, interpolated between L/R boundaries in `z`
   the same way the grid field is) to the interpolated residual kick. Pin the
   overall constant by the pure-Gaussian limit (step V1).

4. **Longitudinal kick by linearity (Section 8).** Split `pz` into (a) the
   analytic soft-Gaussian synchro-beam `pz` term from the drifted Gaussian moments
   (reuse the moment formula used in `gaussian.jl` / `docs/theory/beam_beam_longitudinal_kick.md`)
   and (b) the residual potential-difference term `phi_delta,L - phi_delta,R`
   already computed by `_pic_interpolate_kick` (Kz). Gate on the existing
   `longitudinal_kick` flag.

5. **Domain sizing (Section 6), fixed `N_x,N_y`.** In `_pic_interaction_grids`,
   when subtraction is on, enlarge the **adaptive box** (not the mesh-point count)
   so the half-width is at least `max(particle_extent, margin_sigma * sigma)`
   about the slice centroid; `margin_sigma = gaussian_subtract_margin_sigma`
   (default ~5 → `erfc(5/sqrt2) ≈ 6e-7` leaked mass; `0` = off). Keep grid-origin
   alignment (`_pic_align_grid_origins`) unchanged. When
   `gaussian_subtract_neutralize=true`, rescale `Q_G` so
   `sum(Q_G) = sum(Q_part)`, removing the spurious monopole and relaxing the
   margin. Because the box tracks `sigma` (smoother than particle extrema), the
   slice-pair Green cache stays reusable (see the Green-cache item below).

6. **Coupled slices (Section 7), `gaussian_subtract_coupling_tol`.** Switch on the
   correlation coefficient `r_xy = sigma_xy / (sigma_x*sigma_y)`: `|r_xy| <=
   tol` uses the separable uncoupled subtraction (default), `|r_xy| > tol` uses
   the principal-axis rotated subtraction. First cut ships the uncoupled path
   (`tol = Inf`); implement the rotated Bassetti-Erskine add-back plus the rotated
   `Q_G` (rotated-frame `erf` resampled to nodes, or a small 2D quadrature) as a
   gated extension.

7. **Green cache: reuse unchanged (Section 11).** No new cache work. The Green
   kernel depends only on grid geometry, not on the deposited charge, so the
   hybrid only swaps `Q -> delta_Q` in the convolution and the existing
   `green_cache=:slice_pair` FFT cache applies as-is on CPU and CUDA. Confirm the
   backend-consistency and cache-history contracts still pass with subtraction on.

8. **CUDA parity (`pic_cuda.jl`).** Port `Q_G` (device `erf`, separable build),
   the grid subtraction, and the per-particle `faddeeva_w` add-back
   (`faddeeva_w_upper_reim` is already used in `strong_beam_track.jl`). Preserve
   the wavefront/async/indexed paths and the Green cache. Gate under
   `StrongStrongPICBackendConsistencyContract` for CPU/CUDA agreement.

### Validation plan (use the strong-strong example parameters)

The reference case is `examples/strong_strong_tracking.jl`: 10 GeV e- (2.56M
macro, `sigma=(106,9.5,7000) um`) vs 275 GeV p (1.024M macro,
`sigma=(95,8.5,60000) um`), 12.5 mrad crab crossing, 15 normal-quantile slices,
`grid=(128,128)`, CIC, integrated Green. These are ~11:1 flat beams — the
regime where the accuracy gain should be largest.

- **V1 pure-Gaussian limit (pins normalization).** Deposit deterministic Gaussian
  quantile macroparticles (as in `validation/pic_gaussian_field_validation.jl`)
  with the example's transverse sigmas; the hybrid kick must reproduce
  `GaussianPoissonSolver` / `gaussian_beambeam_kick` to ~1e-3 or better and the
  residual grid must be ~0. Also assert the `gaussian_subtract=false` path is
  bit-identical to current PIC.
- **V2 field accuracy vs. Bassetti-Erskine (headline metric).** Extend
  `validation/pic_gaussian_field_validation.jl` with a hybrid solver column and
  report median / p95 / max normalized field error at the example's aspect ratios
  (round, 5:1, ~11:1, 25:1) at a **fixed** `grid=(128,128)`. Expected: the hybrid
  median/p95/max are well below pure PIC at the same grid; quantify the factor.
  Sweep macroparticle count to separate shot-noise floor from grid error.
- **V3 domain-margin sweep.** Vary `margin_sigma` (3,4,5,6) with and without
  neutralization; confirm the residual net charge and the field error follow the
  `erfc(m/sqrt2)` prediction of Section 6, and that neutralization removes the
  monopole at small margin.
- **V4 full-beamline tracking A/B.** Run
  `OCTOPUS_TURNS=... examples/strong_strong_tracking.jl` with pure PIC vs. hybrid
  at identical grid/seed; compare luminosity, RMS moments, and per-turn timing.
  Also run the high-energy weak-strong limit
  (`validation/high_energy_weakstrong_limit.jl`,
  `OCTOPUS_WEAK_STRONG_LIMIT=1`) where the analytic answer is known.
- **V5 backend consistency.** CPU/CUDA agreement via
  `validation/strong_strong_pic_cache_backend_consistency.jl` and the
  `StrongStrongPICBackendConsistencyContract` extended to cover the hybrid mode.
- Record results in a dated `docs/history/strong_strong_gaussian_pic_optimization_history.md`
  and add a `test/runtests.jl` guard for V1 (normalization + off-path identity)
  and a small V2 accuracy-vs-PIC assertion.

### Performance plan

- **Confirm the fixed-grid claim.** A/B complete-turn timing (V4) must show the
  hybrid within a few percent of pure PIC at the same grid on CPU and GPU. The
  only new costs are the separable `erf` subtraction (`O(Nx+Ny)`, once per solve)
  and one `faddeeva_w` per field particle. Budget the per-particle analytic term
  against the grid interpolation it runs beside; if it dominates on GPU, fuse it
  into the existing kick kernel rather than a separate pass.
- **Reuse, do not duplicate.** Build `g_x,g_y` into the existing CPU workspace
  buffers (extend `_PICCPUWorkspace`) and the CUDA slice buffers; avoid new
  per-solve allocation. The subtraction is an in-place `charge .-= N_s .* gx *
  gy'` on the already-zeroed deposit grid.
- **Coarser-grid study (optional upside).** Because the residual is smooth, test
  whether the hybrid at `grid=(64,64)` matches pure PIC at `(128,128)`; if so it
  is a *speed* win on top of the accuracy win. Gate on V2/V4 before claiming it.
- Follow the same "no silently ignored option" rule as the rest of the solver:
  every new public field lands with its runtime consumer, an effectiveness test
  that observes it at the consumer boundary, and metadata.

## PIC Solver Core

Open items carried over from the former `pic_solver_improvement_plan.md` (its
implemented items are recorded in
`docs/history/strong_strong_pic_optimization_history.md`).

1. ~~**Improve GPU deposition.**~~ **CLOSED (2026-07-25).** CUDA PIC deposition
   uses atomics throughout (all 79 accumulation sites). Three measurements close
   this: deposition is **3.1%** of a CUDA turn, so the ceiling on any replacement
   is 3%; two identical 1000-turn CUDA runs gave **identical** emittance growth
   despite 3.6e-16 per-collide differences, so atomic nondeterminism does not
   reach the physics observable; and the phase timing added in Section 22 shows
   the kick, not deposition, is where the hybrid's time goes. Revisit only if a
   future run uses enough macroparticles per cell for atomic contention to show up
   in the deposition phase timing.
2. ~~**Add a lattice Green-function variant.**~~ **IMPLEMENTED (2026-07-25) as
   `green_type=:lattice`, marked EXPERIMENTAL: flat-beam field-accuracy studies
   only, explicitly NOT a recommended production configuration.** CPU + all CUDA
   routes, parity 1e-17. Accuracy is as evaluated (1.30x better than `:integrated`
   at the 11:1 production aspect with the shipped 0.5% aspect quantization; worse
   for round beams), but the cost is **1.74x runtime at grid 128 and ~645 MB**.
   Implementing it refuted the affordability argument: production needs **306**
   distinct aspect-ratio tables, not the ~18 a single-turn probe suggested, and
   the quantization cannot be coarsened to shrink that because beyond ~2% aspect
   error the kernel is *worse* than `:integrated`. The route to making it cheap
   (small lattice patch + analytic far field) is recorded in Section 3.5 of
   [`pic_free_space_kernels.md`](../theory/pic_free_space_kernels.md); its
   anisotropic part is underived and is the remaining open work.
   **Superseded evaluation note:** Derived, constructed and measured against
   `:integrated` and `:standard` over round, 11:1 and 25:1 beams; see Section 3.4
   of [`pic_free_space_kernels.md`](../theory/pic_free_space_kernels.md). Result
   splits by aspect ratio: **1.36-1.48x better at the 11:1 production aspect
   ratio** and at 25:1, but up to **2.8x worse for round beams**, consistent with
   the kernel contributing ~none of the round-beam error (Section 3.2).
   Worth adding as a `green_type=:lattice` option, with two caveats recorded in
   the derivation: the gain is in systematic field error, which the analogous
   `:fourth` gradient showed does **not** reduce shot-noise-driven emittance
   growth; and it is only affordable because the kernel depends solely on the grid
   size and aspect ratio `hx/hy`, not the absolute spacing, so it can be cached
   per (grid, aspect) like the slice-pair Green cache.

## Spectral Sine-Series Poisson Solver

**Status (2026-07-23): production-ready 6D solver, correctness-validated against
PIC and CUDA-optimized to near-PIC throughput.** `SpectralPoissonSolver` is
implemented, registered, validated, and optimized on both CPU and CUDA. It is a
documented (commented) option in `examples/strong_strong_tracking.jl`. Recommended
CUDA production setting for the ~11:1 flat beams: **`grid=(127, 383)`,
`domain_factor=8`, `method=:grid`** (odd sizes are intentional: a grid dimension
`N` gives a DST/DCT extension `2(N+1)`, so `N=2^k-1` is FFT-optimal). Measured on
the **full example beamline** (the correct benchmark -- isolated collide-only loops
inflate PIC because blown-up beams churn its adaptive green cache) at the production
case (2.56M e- / 1.024M p, 15 slices, RTX 4500 Ada, steady state): PIC 0.310 s/turn,
spectral **0.431 -> ~1.39x PIC** (after the index-based field solve + luminosity
preallocation), down from 6.05x slower at `(128,1024)/16`. Kick matches PIC to ~1%
on both beams in x/y/z and luminosity to 0.01% (~1.0e30). Absolute times are
workstation-GPU (weak FP64); the ratio is the portable metric.

**FP64 speed ceiling (measured):** at the fixed physics grid, the Dirichlet-box
field solve does several times more FFT work per solve than PIC's adaptive-box
`(128,128)` (7 transforms with the exact derivative vs PIC's 2 FFTs + finite-
difference derivatives), and PIC already batches its FFTs, so spectral cannot beat
PIC on raw throughput -- wavefront FFT batching and the Makhoul transform were both
tried and are slower. **Accuracy caveat:** at production settings both solvers sit on
the same macroparticle/CIC graininess floor (~1% vs theory), so spectral shows NO
demonstrated accuracy advantage here -- it matches PIC and analytic to ~1% (parity).
Spectral's exact derivative is mathematically more accurate at the field level, but
that is below the graininess floor at production statistics/grid and has not been
shown to improve the kicks in this regime; it would need a dedicated high-statistics
field-vs-analytic test to demonstrate. So at this production case spectral is ~1.4x
slower with no proven accuracy gain. An opt-in `field_precision=:single` reaches
~parity on FP64-weak GPUs but is
not a fair comparison (PIC could use Float32 too) and is not for production. See the
optimization history.

**Correctness note (2026-07-23):** the grid-path longitudinal `pz` kick was found
~2x too large (the on-mesh potential reconstruction carried a factor 2 relative to
the field because both shared one fitted `scale`); fixed with an explicit `1/2` in
`Phig` on CPU and CUDA. The grid `pz` kick now matches PIC to ~0.5% and grid-free
to ~1%. See the optimization history for the derivation and regression guards. In the grid solver this means both a `128x1024` interior mesh and
a `128x1024` sine-mode expansion; in `method=:grid_free`, the same option is a
direct mode-count tuple and no mesh is used. Transverse-kick headline numbers: kick matches the analytic
soft-Gaussian solver to ~0.2% (round) / ~0.4% (production flat); transverse-only
CPU 2.0 s/turn (100k/beam, 15 slices, 8 threads); transverse-only CUDA 0.62
s/turn at 2.56M/beam, ~4x faster than PIC on GPU. The default
`longitudinal_kick=true` path now applies the PIC-style synchro-beam drift and
potential-difference `pz` kick on CPU and CUDA; see the dated optimization
history for current 6D timing and solver-difference records.

References: method + measured accuracy in `docs/theory/spectral_sine_poisson_solver.md`;
performance + validation history in
`docs/history/strong_strong_spectral_optimization_history.md`; reference field
implementations in `validation/spectral_poisson_field_validation.jl`. Code:
`src/tasks/strongstrong/spectral.jl` (CPU) and `spectral_cuda.jl` (CUDA).

The longitudinal synchro-beam kick and midpoint luminosity refinement are now
complete and validated against PIC. Remaining Open items are performance/accuracy
refinements.

### Open (priority order)

The full 6D map needs **four** source-boundary spectral solves per slice pair
(left/right x two directions). The CUDA 6D path has been optimized to near-PIC
throughput at production scale (~1.24x PIC at 1e6/beam; see the 2026-07-23 CUDA
campaign in the optimization history: rfft DST/DCT, fused build/extract kernels,
right-sized FFT-friendly grid, drift-folded deposit). The **CPU** 6D path has not
had the same campaign and remains the top open performance item.

1. **CPU 6D performance campaign (DEMOTED, 2026-07-24 review).** Re-measured at the
   *recommended* production grid `(127,383)/d=8` rather than the over-resolved
   `(128,1024)/16`, the CPU spectral 6D path is **faster** than PIC(128,128), not
   slower, so the premise of this item no longer holds. It is also the least
   accurate solver at production settings once the coupling is not fitted away.
   Keep spectral as an independent cross-check; do not invest further in its CPU
   throughput. See
   [`poisson_solver_review_2026_07_24.md`](poisson_solver_review_2026_07_24.md).
   Original text follows. The CPU `longitudinal_kick=true`
   grid path never got the throughput campaign the CUDA path did. Measured baseline
   (20k/beam, 15 slices, `grid=(128,1024)/16`, 8 threads, one turn): spectral 6D
   `5.06 s/turn` vs PIC `4.23` and Gaussian `0.15` (see the 2026-07-23 6D-map entry
   in the optimization history). Concrete plan:
   - **Easy win first: adopt the smaller FFT-friendly grid.** The CUDA campaign
     showed `(128,1024)/16` is heavily over-resolved; `(127,383)/domain_factor=8`
     matches PIC to ~1% on both beams in x/y/z. That is ~2.7x fewer transform points
     in the thin direction and should transfer directly to CPU (FFTW `r2r` cost
     scales with the transform length, and `2(N+1)` is a power of two at
     `N=2^k-1`). Re-benchmark CPU 6D at `(127,383)/8` before anything deeper.
   - Then profile complete 6D turns and attack the dominant costs (deposit, the
     four `r2r` transforms/mode-multiplies per pair, interpolation/scatter,
     luminosity, worker sync, allocation). Note the CPU path already uses FFTW `r2r`
     RODFT00 (a real DST), so it does **not** carry the complex-extension overhead
     the CUDA path had — the "rfft" win there is CUDA-specific and not applicable.
   - Structural levers: reduce redundant transforms (share `DST_x(philm)` between
     the potential and Ey, as the CUDA path now does — 7 transforms/solve, not 8),
     preallocate the L/R potential/field output buffers (the allocating
     `_spectral_field_grid_potential!` still returns fresh arrays per solve), and
     fold the drift into the deposit to avoid the drifted-source snapshots. The CPU
     collide already parallelizes over dependency-safe collision wavefronts with a
     per-worker workspace pool; the remaining win is per-solve transform/allocation
     cost, not scheduling.
   - Gate any change on complete-turn A/B timing plus the CPU accuracy-vs-PIC and
     CPU/CUDA parity tests (both already in `test/runtests.jl`).
2. **Wavefront FFT batching -- TRIED AND REJECTED (does not help).** Implemented a
   full batched path (stack all field solves in a dependency-safe wavefront along a
   batch dimension, 3D build/extract kernels, per-batch-size rfft plans, batched
   solve; parity verified 9e-15). It was *slower* on the beamline (0.465 vs 0.431).
   Reason: although a batched rfft is ~1.64x more efficient in isolation, the DST/DCT
   transform is dominated (~75%) by the memory-bound extension build/extract (the
   `2(N+1)` real extension), not the FFT compute (~25%). Batching only speeds the FFT
   fraction, and the batching overhead (3D grids, per-wavefront setup) outweighs it.
   This is also why `field_precision=:single` helps (it halves the extension *bytes*
   and speeds the FFT) while batching does not.
   **Makhoul N-point transform -- also TRIED AND REJECTED.** The half-length DST-I
   (NR `sinft`: pre-weight + length-`M` rfft + repack + prefix-sum) was verified
   correct (matches a brute-force sine transform to 3e-13), but on GPU it is ~5.5x
   *slower* than the current 2M-extension transform: the post-processing prefix-sum
   scan (sequential per column, batched over Ny) plus the extra pre-weight/repack
   passes cost far more than halving the FFT saves. Same lesson as batching -- the
   transform is memory/pass-bound and Makhoul adds passes. No known cuFFT-based lever
   reduces the FP64 transform cost further; spectral is ~1.39x PIC at production and
   at production settings it shows no demonstrated accuracy advantage either (both
   sit on the same ~1% macroparticle/CIC graininess floor); the exact-derivative edge
   is a field-level property below that floor here.
3. **Add FP32 to PIC as an optional flag too.** Spectral now has
   `field_precision=:single` (Float32 field solve, ~1e-6 kick error, big win on
   FP64-weak GPUs). For a fair single-precision comparison PIC should expose the same
   option (a `field_precision`/`:single` flag that runs its deposit/FFT/Green/field
   in Float32 while keeping coordinates in Float64). Not for production either;
   purely so PIC-vs-spectral A/B tests can be run at matched precision.
4. **FP64 ceiling (documented, likely fundamental).** The field-solve transforms
   are the wall. PIC does exactly **2 FFTs per solve**: `fft(charge)` -> multiply by a
   cached Fourier Green function (the Poisson solve baked in) -> `ifft` -> phi, then
   Ex/Ey by **finite difference** on phi (no FFT). The spectral method does **7
   transforms per solve**: 2 forward DST (-> mode coefficients), the cached mode
   divide, then 5 reconstruction transforms because it uses the **exact spectral
   derivative** -- phi (sin*sin), Ex (cos*sin), Ey (sin*cos) each need a distinct 2D
   DST/DCT (d/dx turns sin->cos), and each 2D transform is two 1-D rfft passes.
   Spectral's extra transforms are exactly the price of the exact derivative that
   makes it beat PIC on flat-beam accuracy; using PIC-style finite-difference
   derivatives would drop it to ~4 transforms but forfeit that advantage. Combined
   with the taller Dirichlet-box grid (768 vs 256 in the extension), spectral does
   several times PIC's transform work at matched accuracy. So at matched accuracy/precision spectral cannot beat PIC on raw
   throughput; even wavefront batching (item 2) only reaches ~1.1-1.2x. A *fixed*
   large Dirichlet box does not help here -- the box is already shared across a turn,
   so the FFT graph is already fixed and batchable; a fixed-across-turns box would
   only save the tiny per-turn `al/bm/G` recompute, not FFT work. The genuine
   work-reduction lever is the adaptive box (item 5), which conflicts with holding
   the grid fixed for resolution. The Makhoul N-point real transform was tried (item
   2) and is ~5.5x slower on GPU (the prefix-sum scan dominates), so it is not a
   lever either. Conclusion: at fixed grid and FP64, no cuFFT-based transform change
   beats PIC; spectral is ~1.39x PIC. Accuracy is at parity too at production
   settings (~1% graininess floor for both), so its theoretical exact-derivative edge
   is not a demonstrated production advantage. See the accuracy caveat in the status.
5. Adaptive spectral Dirichlet-box strategy: the current spectral kick solve uses
  one shared global square box for both source and field beams across all slice
  pairs. This is conservative and keeps DST/DCT plans and workspaces simple, but
  it can leave many empty cells/modes for individual slice-pair solves. Explore a
  slice-pair or wavefront adaptive box that remains much larger than the local
  source/field particle domain, e.g. `max(domain_factor * local_sigma_max,
  extrema_margin * local_extrema_max)` with a floor from the full-beam RMS. Unlike
  PIC, the spectral Dirichlet box must not tightly wrap particles because
  `phi=0` at the boundary changes the physics; accuracy must be checked against
  Gaussian/PIC comparisons and the high-energy weak-strong limit. Reuse the PIC
  `green_cache=:slice_pair` design as the implementation pattern: fixed
  `grid=(Nx,Ny)` keeps transform plans reusable, while mode-Green arrays
  `1/(alpha_l^2+beta_m^2)` are cached by slice-pair or quantized box size with
  min-ratio/growth-style rebuild controls.
6. Grid-free spectral performance campaign: keep the direct-mode solver as a
  serious optimized reference path, not just a correctness fallback. Profile and
  optimize the harmonic recurrence, dense mode products, allocation reuse, and
  slice-pair scheduling for representative mode counts such as `48x48`. Note that
  grid-free needs `~64x256` modes (not `48x48`) to resolve the ~11:1 flat beam's
  `pz` kick to ~1% of PIC, so the representative flat-beam reference is heavier
  than the round-beam case.
7. Optional precision refinement: TSC field interpolation (or a finer mesh) to
  close the round-beam gap between the interpolated on-mesh result (~2.7e-3) and
  the per-point analytic (~1.6e-3).

### Completed

- CUDA 6D throughput campaign: rfft-based DST/DCT (real extension, ~2.6x/transform,
  bit-identical), fused 2D-indexed build/extract kernels with folded scaling,
  preallocated L/R output buffers, drift-folded deposit (no drifted-source arrays),
  shared DST_x(philm) (7 transforms/solve), and a right-sized FFT-friendly grid
  (`N=2^k-1` so the `2(N+1)` extension is a power of two). Brought the 6D CUDA grid
  solver from 6.05x slower than PIC to ~1.24x at 1e6/beam (fair interleaved median)
  with unchanged ~1% accuracy and preserved CPU/CUDA parity (~1e-14). New
  recommended production grid `(127,383)/d=8`. See the optimization history for
  measurements and the interleaved-timing caveat.
- Grid longitudinal-potential factor-of-2 fix (CPU and CUDA): the on-mesh
  potential `Phig` needed an explicit `1/2` (2D DST reconstruction carries factor
  4, each field component factor 2, sharing one fitted `scale`). Before the fix the
  grid `pz` kick was ~2x too large. After: grid `pz` matches PIC to ~0.5%,
  grid-free to ~1%, and `E = -grad(phi)` finite-difference consistency holds.
  Guarded by a CPU round-beam `rms(dpz)`-vs-PIC test and by the CUDA parity test
  now covering `longitudinal_kick=true`. Removed the dead CPU
  `_spectral_midpoint_luminosity_pair` helpers (superseded by
  `_spectral_midpoint_source` + `_spectral_luminosity_pair`).
- Full 6D synchro-beam map (CPU and CUDA): `longitudinal_kick=true` drifts source
  slices to field-slice boundaries, interpolates left/right spectral fields,
  applies the potential-difference `pz` kick, and reverses the field-particle
  virtual drift. `longitudinal_kick=false` keeps the original transverse-only map.
- Midpoint density-overlap luminosity for the full 6D path: both slices are
  drifted to the common collision midpoint before the spectral/PIC-style density
  overlap. The transverse-only comparison path keeps its original order-
  independent x/y overlap.
- Solver-comparison harness:
  `validation/strong_strong_spectral_comparison.jl` records timing, luminosity,
  final beam moments, and particle-coordinate differences against PIC/Gaussian
  references under `result/strong_strong_spectral_*`.
- Grid-free performance pass: direct mode coefficients and field evaluation now
  use harmonic recurrence plus dense matrix products, cutting the measured
  48x48 direct-mode reference case while preserving the grid-free API.
- Density-overlap luminosity (CPU and CUDA): CIC-deposit both source slices on a
  shared grid, sum the product, scale `npart1*npart2/(nmacro1*nmacro2)` over the
  cell area. Matches `_pic_luminosity!` to machine precision on identical inputs and
  agrees with PIC/Gaussian to ~4% on the production beams.
- CPU caching + parallelism: reusable per-worker workspace pool (deposit/mode/
  derivative buffers + FFTW plans, mode-Green recomputed only when the box changes),
  cutting per-solve allocation ~18 MiB -> 105 KiB; collision parallelized over field
  slices. 100k/beam, 15 slices, grid 128x1024: 9.7 -> 2.0 s/turn (~4.1x on 8
  threads), bit-consistent across thread counts.
- CUDA `collide!` for the grid path (`spectral_cuda.jl`): DST-I/DCT-I built from
  complex cuFFT of symmetric extensions (verified to machine precision vs FFTW),
  one in-place plan per dimension, cached workspace, custom deposit/interp-scatter/
  luminosity kernels. Agrees with the CPU path to ~4e-16 (kicks) and ~9e-16
  (luminosity); 0.62 s/turn at 2.56M/beam, ~4x faster than PIC CUDA at matched grid.
- Validation tests in `test/runtests.jl`: spectral-vs-Gaussian accuracy (both
  variants, round beam, <3%) and CPU/CUDA consistency (rtol 1e-9).
- Production parameter selection: grid `(128, 1024)`, `domain_factor=16` for ~11:1
  beams (grid-converged kick to ~1%, at the graininess floor). See the dated
  `docs/history/strong_strong_spectral_optimization_history.md`.

### Completed (solver core)

- `SpectralPoissonSolver{T} <: AbstractPoissonSolver`
  (`src/tasks/strongstrong/spectral.jl`): auto-registered, structured option
  schema (`slicing`/`slicing1`/`slicing2`, physical `kbb1`/`kbb2`,
  `luminosity_scale`, `grid`, `domain_factor`, `method`), both `:grid` (CIC deposit
  -> 2D DST -> mode solve -> on-mesh DST/DCT derivative -> interpolate) and
  `:grid_free` (direct converged mode sums) field solves, and a transverse CPU
  `collide!` over slice pairs in collision order.
- Field-solve normalization pinned to physical units. The source deposit is
  normalized to unit charge inside the field solve, so the field is the
  per-unit-charge Bassetti-Erskine field and the caller applies physical
  `kbb * slice_weight` **identically to `GaussianPoissonSolver`** (no `/n_macro`;
  kbb means the same across Gaussian/PIC/spectral). Two separately pinned scale
  constants: grid folds in the DST inverse-normalization and grows with mode count;
  grid-free uses a mode-count-independent constant (the direct sum is converged).
  Verified: round-beam kick matches the soft-Gaussian solver to ~0.2% for both
  variants, and stays within ~0.3% across `domain_factor` 10-16 (drift at larger
  `d` is fixed-grid resolution loss, not normalization).
- Flat-beam box fix. `_spectral_box` was sizing the Dirichlet box anisotropically
  (`Ly ~ d*sigma_y`), which clips the wide field of a flat beam (its transverse
  field extends on the `sigma_large` scale in both directions) and biased the
  wide-direction kick by ~9% at 5:1 (plateauing, not a resolution effect). Fixed
  to a square box sized to `sigma_max` in both directions, matching the docs and
  the earlier validation, with the thin direction resolved by the grid (`Ny`).
  Verified against the soft-Gaussian solver: flat 5:1 now matches to ~0.5% at
  `(128,512)`, and the production ~11:1 flat beam matches to ~0.4% at `(128,1024)`
  (`N_thin ~ 5*d*sigma_x/sigma_y`); round-beam accuracy is unchanged.
- Derivation of the 2D Fourier sine-series Poisson solver, discrete DST/FFT form,
  open-boundary discussion, circular/elliptical generalization, and correctness
  checks (manufactured band-limited solution recovered to 1e-15).
- Accuracy validation against Bassetti-Erskine for round and flat beams, with
  domain-size and thin-direction scaling regressions and parameter-selection
  guidance (domain `d ~ 12-16*max(sigma)`; anisotropic grid).
- Grid and grid-free variants with a computational-complexity comparison
  (grid/DST is 100-1000x faster than grid-free).
- Exact spectral field derivative: 2-3x more accurate than finite differences;
  the solver beats PIC on flat beams (25:1 median ~30% lower, max ~3x better) and
  ties on round. **Caveat: this is a FIELD-LEVEL result vs the smooth Bassetti-
  Erskine formula (no macroparticle noise).** In a real strong-strong sim at
  production statistics/grid, both solvers sit on the same ~1% CIC graininess floor,
  so this field-level edge is NOT a demonstrated production accuracy advantage (see
  the status accuracy caveat). It would only matter at very high macroparticle counts
  with a coarse/anisotropic grid.
- Fast on-mesh spectral-derivative field pipeline (O(Nx*Ny*log)) validated to
  retain the accuracy advantage at ~4x lower cost than PIC. The DST-I mesh cosine
  derivative equals a zero-padded DCT-I (verified to machine precision).

## Gaussian longitudinal slicing rules (weak-strong)

**Phases 1 and 2 are DONE (2026-07-31).** All five Furman rules plus
Gauss-Hermite are implemented in `GaussianStrongBeamSpec`, verified against
Table 1 of Ref. [1], and ranked at EIC weak-strong parameters. Full record:
[`docs/history/gaussian_slicing_convergence_2026_07_31.md`](gaussian_slicing_convergence_2026_07_31.md).
Derivation: [`docs/theory/gaussian_longitudinal_slicing.md`](../theory/gaussian_longitudinal_slicing.md).
Measurement: `validation/gaussian_slicing_convergence.jl`.

Two results from that study close or change what follows:

- **`:sqrt_density` (#4) wins decisively** — 10.6x more accurate than the shipped
  default at `ns=15`, 20x at `ns=31`, same cost, and it is Xsuite's default.
- **Gauss-Hermite loses** despite moment exactness (order 1.0, 11x worse than #4
  at `ns=61`). Moment fidelity is the wrong objective for this integrand.
- **The tail mechanism carries over to `Q`**, so the binding error is quadrature.

### DONE: default changed to `:sqrt_density` (2026-07-31)

Changed from `:equal_area` after the measurement. Pinned by `test/runtests.jl`
so it cannot drift silently; `slice_method = :equal_area` reproduces earlier
results. Metadata, docstring and `construction_help` updated together.

### DECIDED: keep `:hirata` as the `virtual_drift` default (2026-07-31)

The slicing study made the paraxial drift the dominant remaining error, so
changing this default was proposed and **declined**. The reason is a real
distinction, not just user-selectability:

- `slice_method` is a **numerical discretization** of a fixed model. "More
  accurate at the same cost" is uncontroversial -- everyone wants the same
  physics computed better, so its default was moved to `:sqrt_density`.
- `virtual_drift` selects **which Hamiltonian is integrated**. Hirata's paraxial
  map is the canonical published synchro-beam map and what cross-code
  comparisons assume, so defaulting to it is a reproducibility position. It is
  exposed, documented, and one symbol to change.

What was done instead: the measured cost is now stated where a user meets the
option -- the `ThinStrongBeamSpec` docstring and the `virtual_drift` `ParamMeta`
both carry the numbers and say plainly that the choice is an accuracy floor no
slice count removes.

Measurements, for anyone revisiting this. Contribution to Furman `Q` at
converged slicing (`ns = 601`):

    direction              |hirata - exact|   |chromatic - exact|
    electron on proton          2.9e-4              2.8e-8
    proton on electron          3.9e-5              1.4e-9

`ChromaticDrift` is the exact flow of `(px^2+py^2)/2(1+pz)`; it costs no `sqrt`,
only `1/(1+pz)` recomputed after each kick. Note `:hirata` is also the default
for the strong-strong solvers (`GaussianPoissonSolver` and friends), so any
future change is wider than one element.

### Phase 3a -- high-order composition: CLOSED, not deferred

The gate was whether the tail mechanism survived in `Q`. It does (theory note
Section 5.1), so the binding error is node placement and composition -- which
raises the order of the *splitting* -- has nothing to fix. Retired.

The supporting results stand on their own and are recorded in theory note
Section 6: the telescoped inter-slice map is an exact one-parameter group to
round-off for all three virtual-drift models, and Section 6.3 lists what a
composition scheme would require (negative weights, `slice_weight` split into
physical charge vs kick coefficient, telescoped drifts, chromatic or exact
drift). Reopen only if a different motivation appears.

### Phase 3b -- implicit symplectic integrator as a reference oracle

Independent of 3a and still worth doing. Not a production tracker: per-particle
Newton iteration diverges across a CUDA warp, and truncating the iteration
destroys the exact symplecticity it was chosen for. Its value is validating the
6D longitudinal and energy terms by integrating the continuous Hamiltonian
rather than assembling them term by term. Cost stops mattering when it runs once
per parameter point instead of 1e9 times.

Note the convergence study no longer *needs* it for a reference: the circularity
in Ref. [1]'s "algorithm #4 at 300 kicks" is already removed by qualifying the
`ns=601` reference with a self-convergence and a cross-family agreement figure
(4.0e-7 and 1.6e-5 respectively, electron on proton).

### Phase 3c -- observable-matched nodes (open question, one experiment)

Every rule implemented so far approximates the *source*. Minimizing `Q` (or a
luminosity-weighted error) directly over `{z_k, w_k}` at fixed `ns` would give
the true lower bound to score the others against. The Gauss-Hermite result makes
this more interesting, not less: it is direct evidence that source-fidelity
objectives and kick accuracy come apart. Result is per-machine, not universal --
acceptable for a fixed design point. Hypothesis, not established practice.

### Follow-ups left open by the study

- The hadron-side stopping criterion is still unresolved. Furman's
  `Q ~ 4/sqrt(tau)` applies to the electron ring (`6.3e-2` at `tau=4000`, cleared
  by `ns=5` for every rule but #1); the proton ring has no comparable `tau`, so
  nothing masks its residual. Pick a long-term emittance-growth rate or diffusion
  coefficient instead.
- `:equal_width` keeps a second convergence parameter (`slice_width`). The
  validation script ties it to Furman #1's growing span so `ns` alone drives it;
  a user who fixes the width will see convergence stall. Consider either deriving
  the width from `ns` by default or rejecting a fixed width above some `ns`.

## Aperture and particle loss: in progress (2026-08-01)

Design is settled and written up in
[`docs/theory/aperture_and_particle_loss.md`](../theory/aperture_and_particle_loss.md):
a separate aperture element, regular shapes as parameters plus an `alive`
predicate for the rest, NaN marking a dead particle, log-once by detecting the
`newly_lost` transition, one per-particle record holding turn, element id and the
six pre-kill coordinates, and no compaction.

Sequenced deliberately, because a partly-applied NaN mask is silently wrong and
looks finished. **Do not start a later step before the earlier one is green.**

**Step 1 -- coordinate-to-index safety. DONE** (`7df88fc`, `5779e6c`). This gated
everything else: `floor(Int, NaN)` throws and `unsafe_trunc` returns an undefined
index, both *before* the bounds checks that would otherwise have caught them. PIC
deposition was already safe and documented; slicing (3 sites) and `spectral.jl`
(7) threw; `spectral_cuda.jl` (5) was correct only by accident. All now route
through `_slice_bin`/`_grid_floor`, which reject non-finite input using the
`!(lo <= u <= hi)` idiom `_pic_cic_weights` established.

**Step 2 -- reductions. DONE (2026-08-01).** `is_live` (all six coordinates
finite) plus `allow_lost_particles`, a `Base.ScopedValues` flag that is **off by
default**. Off, every chokepoint fails fast exactly as before and the reductions
run unmasked; on, dead particles are skipped and `n_live` is the denominator.

The flag exists because the aperture that makes a NaN legitimate does not land
until step 3. Masking unconditionally now would have surrendered NaN-means-bug
detection for a whole step with nothing yet able to produce a deliberate loss.

The mask is a compile-time switch (`LiveMask{ON}`, or `flags === nothing` where a
call makes several passes), so the default path constant-folds back to the
original loop -- measured at 0.595 vs 0.597 ms on a 1e6-element reduction, i.e.
no cost. The masked path costs ~3.4x there, all of it from loading six arrays
instead of one, which the all-six rule requires.

Masked on `!isfinite`, never on `isnan`, so `Inf` (overflow) stays
distinguishable from `NaN` (invalid operation, and deliberate kill).

Sites, beyond the three the plan listed:

- `BeamObservers.jl` moment rows, CPU and CUDA, plus `_compute_moment` /
  `_cuda_compute_moment!`. Also `beam_statistics`, same family, and its `n`
  field now reports the denominator actually used.
- `strong_beam_track.jl` luminosity, all four sums. Liveness is judged on the
  coordinates the map *returned*, not the ones it consumed: a particle that goes
  non-finite mid-turn yields a NaN contribution, and testing the input would let
  that into the sum.
- `gaussian.jl` `_gaussian_moments_finite` -- guard body unchanged, meaning
  restated. Dead particles never reach it because slicing drops them, so a
  non-finite moment now means a *live* particle produced one, still a bug.
- **Slicing, which the plan did not list and which gated the rest.** Step 1
  fixed the index conversion; the boundary reductions (`minimum`/`maximum`/`sum`
  over `z`, 11 sites plus 5 CUDA twins) were still unmasked, and each of the
  five methods failed differently and silently: equal-width got NaN boundaries
  so `_slice_bin` dropped *every* particle; `_slices_from_boundaries` sent NaN to
  `searchsortedlast`, which orders it above every boundary and filed it into the
  *last* slice; equal-count's `sortperm` piled the dead there too. Slice weights
  are now a fraction of the live beam, so they still sum to one.
- Spectral Dirichlet box (`_spectral_box`, `_spectral_box_drifted`). Unlike the
  PIC meshes, it is built from whole coordinate arrays rather than from slice
  membership, so the mask slicing applies for free does not reach it.

Masking slicing turned out to cover `_slice_transverse_moments` for free: it only
ever sees `slices.indices[i]`, so pre-filtered membership excludes the dead
without touching the moment kernels. Verified bit-exact against a survivor-only
beam rather than assumed.

**`_pic_kbb1`/`_pic_kbb2` were deliberately left dividing by the full
macroparticle count.** A lost particle stops depositing, so the bunch carries
proportionally less charge -- which is what losing a particle physically means.
Renormalizing by the survivor count would hold bunch charge fixed while particles
disappear. The `_nonfinite_coordinate_error` docstring, which asserted the
solvers have no lost-particle concept, was updated to say this.

Verification: masked results are bit-exact against a beam that simply omits the
dead particles (slicing under all five methods, slice moments, `beam_statistics`,
moment observer rows), and all five solvers return bit-identical luminosity
across three wildly different corpse states -- including one where the dead carry
finite transverse coordinates of ±1e3, seven orders of magnitude outside the
beam. 127 assertions in five new testsets; the original fail-fast testset passes
unchanged.

One testing trap worth keeping, found while writing the acceptance test: **PIC
luminosity at small N is dominated by discretization noise**, enough to make
"masked vs survivor beam" useless as a correctness test there. At n=32 with a
64x64 grid, dropping particle 5 versus particle 9 changes the answer by 46%. The
test therefore uses n=4000 and asserts corpse-state invariance instead, which is
the property actually wanted. This is a property of PIC, not a defect.

The gap that fail-fast still has is its own item below.

Step 3 should turn `allow_lost_particles` on for itself: an aperture in the
lattice is exactly the evidence that a NaN can be deliberate, so the element (or
the task holding the loss record) is the natural thing to enable the scope rather
than leaving it to the caller.

**Step 3 -- the aperture element. DONE (2026-08-01)**, `src/elements/aperture.jl`;
see the sub-step record below for what the plan did not anticipate. The
constraints it was planned against, all of which held: non-symplectic, so it
declares
`NonSymplectic6DMap` rather than `Symplectic6DMap`; needs a probe in
`DEFAULT_ELEMENT_PARAM_PROBES`, and the `alive` predicate needs an entry in
`DEFAULT_INACTIVE_ELEMENT_PARAMS` because a function has no meaningful
perturbation. The predicate must be a **type parameter** on the runtime, not an
`Any` field, or it will not compile for the GPU. `Marker{M}` is the precedent but
is parameterized on the tracking method only, so this needs `Aperture{F,M}`.

Sequenced like step 2, and for the same reason: a half-built loss record reports
plausible numbers and looks finished. **Do not start a later sub-step before the
earlier one is green.**

### Decisions taken up front

The four questions left open in the design note are answered here, because (Q1)
and (Q3) determine the element's signature and are awkward to retrofit.

**Q3 -- where the check happens: at the element, one point, no `aperture_at`.**
The aperture is **thin** and checks where you place it. A magnet or drift that
needs both faces guarded gets two aperture elements, one on each side. This is
the Xsuite/Elegant bargain the design note already accepted, and
entrance/exit/both only becomes meaningful when an aperture *wraps* a magnet,
which is deferred.

Two consequences, both improvements over a single element carrying an
`aperture_at` flag. The two apertures are **distinct elements with distinct
ids**, so the log already distinguishes an entrance loss from an exit loss
without any extra field -- Bmad needs `aperture_at` precisely because its
aperture is one element and cannot. And a thin element composes: it can be
dropped between any two elements without knowing what they are.

The limit is unchanged and worth restating: a particle that leaves the aperture
*inside* the magnet body is not caught until the exit element, so it is logged at
the exit `s` rather than where it actually left. Resolution is where you place
apertures. Narrowing it means placing more of them.

**Q4 -- misalignment: the aperture carries its own `dx`/`dy` offset.** As a
separate element a displaced magnet's aperture is nominally the user's problem,
but making them re-derive an offset invites silent error, and an offset is two
subtractions. It is checked in the aperture's own frame. It does **not** go
through `_misalign_frames`: an aperture has no body to tilt through, and a
rotation of a transverse limit is a shape change, not a frame change. Document
that a rotated collimator needs the predicate.

**Q1 -- the record is per beam, owned by the task, handed to the element.** It
cannot be per element: the per-particle slot below is `O(N)`, so a hundred
apertures would be a hundred copies. The task allocates one `LossRecord` per
beam and injects it at `compile_runtime`, the same way a `ScheduledObserver` is
handed its buffer. A particle is lost at most once, so one shared record across
every aperture in the lattice is exactly right.

**Q2 -- reconciliation is reported by the task, not the aperture.** No single
aperture can know the total. See sub-step 3e.

**Q5 in the design note is already answered** by step 2 and can be struck: a NaN
particle no longer occupies a slice or a grid cell, under all five slicing
methods, verified bit-exact.

### Storage and output are different decisions

The design note runs these together -- it argues for one record per particle at
`~64 N` bytes, which is about how to *write* without contention, not about what
lands in the file. Separated:

**In memory: one slot per particle**, written at most once, no atomics. Two
reasons, and neither is the one the note gives. The note says an atomic "would
fire for every particle"; that is wrong, since the atomic would sit inside the
rare `newly_lost` branch -- the same argument the note itself uses to accept an
atomic for the counter. The real reasons are:

- **Determinism.** Slot `i` is always particle `i`, so CPU and CUDA produce
  byte-identical logs. An atomic append orders records by thread scheduling, and
  this codebase enforces CPU/CUDA identity by contract.
- **It cannot overflow.** A particle is lost at most once, so `N` slots is an
  exact bound. A compact append buffer has to guess a capacity and either
  over-allocate or drop records.

The cost is `~60 N` bytes per beam (`6` coordinates + turn + element id), and it
is paid **only when a log path is given**. At `1e6` particles that is 60 MB and
fine; at `1e8` it is 6 GB and not. Record that crossover: past roughly `1e7`
particles, switch to an atomic append sized at the expected loss fraction and
sort by particle index before writing, which restores deterministic *output*
while giving up deterministic *layout*.

**On disk: only the particles that were actually lost.** `element_id == 0` is the
never-lost sentinel, so the flush is a filter on that column. A run losing 1% of
`1e6` particles writes ~10k rows, not `1e6`.

**Format: HDF5, matching `MomentObserver`.** The record is exactly the table that
observer already writes, so it reuses the preallocate/buffer/`record_count`
pattern and the same reader tooling. Columns:

    particle_id, turn, element_id, x, px, y, py, z, pz

`particle_id` is a column **because** the output is filtered. In memory it is
implicit -- slot `i` is particle `i` -- but the flush drops the never-lost rows,
so row `k` is no longer particle `k` and the identity would be lost with it. The
in-memory layout therefore stores 8 values per slot and the file carries 9.
Keeping the slot free of the id is not a micro-optimization: it is what makes the
slot writable without reading anything back.

`particle_id` and `element_id` answer different questions and both are needed --
which particle was lost, and which aperture stopped it, hence at which `s`.

**Where `element_id` comes from, given that elements are anonymous.** There is no
name, label, or id field on any element spec in this codebase today; a lattice is
a tuple identified only by position. So `element_id` is the aperture's **index in
the compiled line**, assigned by the task when it builds the lattice: automatic,
unique, and collision-free without touching any other element type.

A bare index makes the log say "aperture 7" rather than "COLL_IP6_H", so the
aperture also takes a **`name`**, and the task writes a companion dataset mapping
`element_id` to that name, the lattice index, the element kind, and `s` if it can
accumulate lengths. The file is then self-describing instead of interpretable
only next to the script that produced it.

Nothing blocks this. `ElementSpec{Kind}` is a `Dict{Symbol,Any}`, so
`ElementSpec{:drift}(L=0.5, name="COLL_IP6_H")` already constructs today and
`validate_element_metadata()` passes with an undeclared `name` present. The name
also cannot leak into execution: `compile_runtime` on such a spec returns the
usual `isbits` runtime with no name field, which is the two-layer split doing its
job -- **the spec carries the name, the runtime carries only the integer id.**

Two details make it work rather than half-work:

- Declaring `name` in the aperture's `@element_spec` block is what makes
  `spec.name` and post-construction `spec.name = ...` legal. Undeclared, it is
  readable only as `getparam(spec, :name, "")`, because `setproperty!` rejects
  keys absent from the metadata.
- It needs an entry in `DEFAULT_INACTIVE_ELEMENT_PARAMS`, for the same reason the
  `alive` predicate does: perturbing a string produces no observable change, so
  `ElementParameterEffectivenessContract` cannot probe it and must be told so.

**Scope: the aperture only.** Naming every element kind is a fleet-wide change
(~25 metadata blocks, plus a schema row each) and genuinely useful beyond
apertures, but it is not required here and must not be smuggled into an aperture
commit. Its own item is below.

**No path, no output, and no allocation.** `loss_log=nothing` is the default and
means the aperture kills and counts and nothing else -- a dynamic-aperture scan
needs survival counts, not per-particle forensics, and that path must cost no
memory. Giving a path is what allocates the record.

### Sub-steps -- ALL DONE (2026-08-01), `src/elements/aperture.jl`

Every green condition below was met. What the plan did not anticipate:

- **The aperture loads after `Beam.jl`, not with the other elements.** It is the
  only element owning beam-scale storage -- its record is sized by particle count
  and allocated on the beam's backend -- so it needs `Phase6DRep` and the CUDA
  flags, which the spec layer does not. The file stays in `src/elements/`; only
  the include position moved.
- **`Adapt` needed hand-writing, not `@adapt_structure`.** The record's `names`
  is a `Vector{String}` with no device representation, so the adapt rule *drops*
  it rather than converting: the kernel writes an integer id and turning that
  back into "COLL_IP6_H" is the host's job at flush. `Aperture` itself also
  needed adapting, or its record reached the kernel as a host `CuArray`.
- **The public `track!` already carries a context**, so logging works through the
  normal API without the caller doing anything. Only the bare positional
  `track!(rep, elems, turns, policy)` lacks one, and that now throws rather than
  producing a correct run with a silently empty log
  (`_reject_contextless_tracking`).
- **`allow_lost_particles` is not enabled by the element.** The aperture kills
  and records without it; the flag governs *reductions*, so it belongs where a
  reduction runs. Turning it on globally because a lattice contains an aperture
  would change strong-strong behaviour as a side effect of lattice composition,
  which is exactly the coupling the non-interference requirement forbids.

**Non-interference is the load-bearing guarantee** and is now a test: an aperture
that kills nothing leaves coordinates *bit-identical* under plain tracking, under
weak-strong (coordinates **and** the luminosity diagnostic), and under all four
strong-strong solvers (luminosity and both beams). Not "close" -- identical.

69 assertions across five testsets; 85 testsets pass overall. Backend consistency
0.0 and 9.4e-16. Registry, element metadata, configuration metadata, and both
effectiveness contracts pass.

**3a -- the element, kill only.** `ApertureSpec` with `:rectangle`, `:ellipse`,
`:rectellipse`, `x_limit`/`y_limit`, `dx`/`dy`, and an `alive` predicate for the
rest; `Aperture{F,M}` runtime. `newly_lost = was_alive & !inside` with
`was_alive` testing all six coordinates. Enables `allow_lost_particles` for
itself. Green when: a particle outside is all-NaN afterwards and one inside is
bit-unchanged; the kill is idempotent across turns; the predicate path and the
equivalent analytic shape agree; CPU and CUDA produce identical survivors; and a
particle that arrives already non-finite is **not** attributed to the aperture.

**3b -- the survival counter.** `O(1)` per loss on the `newly_lost` transition.
Green when the counter equals the number of particles the aperture actually
killed, across turns and across several apertures, on both backends.

**3c -- the shared record.** `LossRecord` allocated by the task, one per beam,
injected through `compile_runtime`; per-particle slot; written once. Green when
every killed particle has exactly one row with the **pre-kill** coordinates, no
row is overwritten by a later aperture or a later turn, and CPU and CUDA records
are byte-identical.

**3d -- HDF5 output.** Filtered flush, lost particles only. Green when the file
contains exactly the killed particles, the coordinates round-trip, and
`loss_log=nothing` creates no file and allocates no record.

**3e -- the reconciliation diagnostic.** Task-level summary reporting both
`count_dead` and the aperture-logged total, so the gap -- particles lost to
numerical blowup, which no aperture can claim -- stays visible rather than
silently reducing the survivor count. Green when an injected non-finite particle
that never meets an aperture shows up in the gap and not in the log.

**Step 4 -- the acceptance test. DONE (2026-08-01).** Both halves are in place.
The reduction half: the moment observer, `beam_statistics`, luminosity and all
five solvers produce correct finite output over survivors, checked against a
survivor-only beam. The end-to-end half: a beam tracked through a lattice with
real aperture elements, losses produced by the apertures rather than injected,
and the loss log reconciled against `count_dead` -- including hand-killed
particles that no aperture can claim showing up in the gap and *not* in the log.

Remaining, and deliberately not done here:

- **Wiring `loss_summary` into `TrackingTask`'s automatic diagnostics.** It is a
  public function today and the task can call it; making it fire on the observer
  schedule without being asked is a task-diagnostics change, not an aperture one.
- **A task-owned record.** The record is allocated by the caller and passed to
  `ApertureSpec(loss_record=...)`, with `element_id` assigned by hand. Having the
  task allocate one per beam and stamp ids from lattice position is the
  ergonomic finish; the mechanism it would use is already here.
- **Element names fleet-wide**, its own item below.

## `curved` keyword for every magnet: DONE (2026-08-02)

`SolenoidSpec(; curved)` selects the tracking path explicitly instead of the
path being inferred from `h != 0`. `nothing` (default) lets the frame decide;
`true` and `false` override it. Both overrides earn their place:

- **`curved = true, h = 0`** runs the integrator on a straight frame, where the
  exact closed form *also* exists. That is a **direct** validation of the
  integrator against a reference with no error of its own, rather than an
  `h -> 0` limit where the two disagree at `O(hL)` for physical reasons and the
  integration error has to be disentangled from the physics. Measured: second
  order against the exact map, `8.0e-6 / 5.1e-7 / 3.2e-8 / 2.0e-9` at
  `nst = 8/32/128/512`, ratios 15.8/16.0/16.0. This is a strictly better test
  than the limit it replaces and is the reason the keyword exists.
- **`curved = false, h != 0`** ignores the curvature and tracks straight — a
  legitimate approximation to ask for, and it **warns** rather than doing it
  silently.

**DONE for the lattice magnets too (2026-08-02).** `LatticeMagnet{...,CURVED}`
carries the choice, resolved in `compile_runtime`, and `_lattice_drift` split
into `Val{false}`/`Val{true}` methods. The runtime `h == 0` test that lived
inside the drift kernel is gone: nothing about curvature is decided during
tracking. `DriftSpec` and `SBendSpec` (hence quadrupole, sextupole, octupole and
multipole, which share the runtime) take `curved`.

Behaviour-preserving, which was the risk: **PTC still passes at 5e-13 across all
41 cases**, backend consistency unchanged, and `curved = true` at `h = 0` agrees
with the straight closed form to 1.1e-16 for drift, quadrupole and sextupole.
That last one is the check the keyword buys here -- both paths are exact for
these elements, so it validates the code path rather than an approximation, and
it would have caught the curved branch silently disagreeing.

A value-dispatched `_lattice_drift(h, L, ...)` shim remains for callers holding
`h` as a number (tests, the solenoid's drift-limit check).

**Still a runtime branch, and deliberately left:** `_body_step` tests
`elem.b0 == 0` to choose drift versus bend. That is a different question from
curvature -- dipole or not, rather than which frame -- and folding it into the
type would double the specializations again. Worth doing under the same
principle if a measurement ever justifies it.

~~**Remaining: the same keyword on every other magnet.**~~ Superseded: `DriftSpec`,
`QuadrupoleSpec`, `SextupoleSpec`, `OctupoleSpec`, `MultipoleSpec` and
`SBendSpec` all take `h` already, and all branch on `h == 0` at *runtime* inside
`_lattice_drift`/`_lattice_bend`. Two things to weigh before doing it, because
they cut in opposite directions:

- **Lower payoff than the solenoid.** For those elements *both* branches are
  exact, so `curved = true, h = 0` validates a code path but not an
  approximation — there is no integrator whose convergence needs proving. The
  test value that motivated the keyword is largely specific to the solenoid.
- **Higher cost.** Their curvature branch lives inside the shared
  `_lattice_drift`/`_lattice_bend` kernels rather than at dispatch, so making it
  a type parameter means threading `CURVED` through `LatticeMagnet{...}` and its
  helpers — a change to the most heavily validated element in the codebase,
  currently at 5e-13 against PTC across 41 cases.

Worth doing for interface uniformity, which is the stated reason, but it should
be a deliberate refactor with the PTC contract re-run rather than a ride-along.
Do it when something else already requires touching `LatticeMagnet`.

## Patch element: DONE (2026-08-01), `src/elements/patch.jl`

Implemented per the specification below. Translate the origin, rotate the axes,
drift to the new entrance face — exact in `(1+delta)` and in amplitude, because
it is geometry rather than an expansion.

**A naming collision had to be resolved, and it was a real bug first.** The
obvious spellings `x_pitch`/`y_pitch`/`tilt` are **misalignment** parameter
names, so `compile_runtime` silently wrapped the patch in a `MisalignedElement`
and applied the rotation twice. Renamed to `angle_x`/`angle_y`/`angle_s`, which
is unambiguous and also matches MAD-X's `patch_ang = {θx, θy, θs}`. Worth
knowing generally: any new element whose parameters collide with the
misalignment set will be silently wrapped rather than rejected.

Verification, all self-contained:

- **Patch ∘ patch⁻¹ = identity** to `1e-18` for each of translation, `angle_x`,
  `angle_y`, `angle_s` and `t_offset`. This is the check that catches an
  inverted `W`, which passes almost everything else.
- **A pure `dz` patch is bit-identical to `DriftSpec(L=dz)`.** The
  drift-to-the-face step is what gives a patch an effective length, so this
  fails if `dz` merely relabels `s`.
- **Which frame changes a drift is invariant under, and which it is not.** A
  transverse shift and a roll leave a drift unchanged (`1e-16` and `2e-19`);
  a *pitch* does not, and moves the endpoint by `L*theta` — measured
  `7.5e-3` against `1.5 * 5e-3`. Getting this backwards is what happens if the
  position is not rotated along with the momentum, which the round-trip test
  alone would not catch.
- Symplectic to `1e-8` (finite-difference Jacobian), effectiveness and
  metadata contracts pass, dead particles stay dead.

**MAD-X validation was attempted and does not work.** MAD-X has `changeref`
with `patch_ang`/`patch_trans`, which is the right element, but it aborts with
*"memory access outside program range, fatal"* in the PTC tracking harness. Not
pursued: the self-contained checks above are stronger than a single reference
orbit would be, and the round-trip and drift-equivalence tests need no external
code. Worth one retry if a MAD-X version that survives `changeref` appears.

Still open, inherited from the misalignment note's Section 8: the rotation
**order** is `R_z R_x R_y` here, and PTC composes x-pitch, y-pitch, roll while
Bmad forms `R_y R_x R_z` with a sign flip. Single-axis rotations agree by
construction; the three-axis composition differs at second order in the angles
and is **not** pinned against a reference. That is the same open question that
blocks bend misalignments, and it should be settled once for both.

### Original specification, retained

## Patch element: original scoping (2026-08-01)

Recommended by Section 7.5 of
[`misalignment_and_patch_maps.md`](../theory/misalignment_and_patch_maps.md) and
never built. Confirmed absent: nothing in `src/` implements it, the registry has
no `:patch`, and the only occurrence of the word is a doc-reference comment in
`misalignment.jl`.

**A patch is not a misalignment, and `MisalignedElement` cannot stand in for
one.** The distinction is what the element *means*, not how it is coded:

| | misalignment | patch |
|---|---|---|
| intent | an **error**: the magnet is not where it was meant to be | **deliberate**: the reference frame genuinely changes here |
| attaches to | one element, referenced to its centre | nothing — it is its own element |
| afterwards | the frame is **restored**; the error is local | the new frame **persists** downstream |
| carries a time offset | no | yes (Bmad's `t_offset`) |
| survey meaning | a deviation from the design geometry | *is* the design geometry |

Using a misalignment to express a crossing angle would be wrong in both
directions: it would restore the frame at the element exit when the geometry says
it should not, and it would record a deliberate design choice as a machine error
in anything that reports alignment.

**What it is for:** crossing angles, beamline junctions, spectrometer arms,
injection/extraction geometry — and, concretely today, the straight solenoid
traversed by a curved orbit that the curved-frame item below has no other way to
express.

**Specification exists and is complete.** Bmad's `track_a_patch`
(`bmad/low_level/track_a_patch.f90`) is the reference:

- parameters `x_offset, y_offset, z_offset`, `x_pitch, y_pitch, tilt`,
  `t_offset`, plus upstream/downstream direction flags;
- form the full 3-momentum
  `p_vec = [px, py, sqrt((1+delta)^2 - px^2 - py^2)]` and the offset position
  `r_vec`, rotate **both** by the frame matrix `W` from
  `floor_angles_to_w_mat`, then drift to the exit face;
- the drift-to-exit is what gives a patch an effective length and makes
  `z_offset` change path length rather than merely relabel.

Notes for whoever builds it. `_rot_xz` in `lattice_magnets.jl` already matches
PTC bit for bit and should be reused rather than re-derived (Section 7.3 of the
note). The rotation order and signs must be pinned against a reference case
first — the same open question that still blocks bend misalignments, since PTC
composes x-pitch, y-pitch, roll while Bmad forms `R_y R_x R_z` with a sign flip,
and the two differ at second order in the angles. And Section 7.6's contract is
the right validation and needs no external reference: **misalign an entire cell
by one rigid transform, apply the inverse patch at both ends, and the aligned map
must come back to roundoff.**

## Solenoid in a curved frame: REOPENED then DONE (2026-08-02)

**The 2026-08-01 closure below was wrong on its central claim and is
withdrawn.** It said adding `h` "would build a tokamak magnet and call it a
solenoid". That is not model-mixing: **a solenoid bent around an arc *is* a
toroidal field.** The 1/R falloff is what bending a solenoid physically does,
not a different magnet substituted for it.

The physics the closure got right still stands and is worth keeping: constant
`B_s` in a curved frame is not a vacuum field (curl `= B_s/R`, measured 0.4348
against the predicted 0.4348), and the Maxwell-consistent field is
`B_s = B_0/(1+hx)`, curl-free to 2.5e-11. What the closure got wrong was calling
that the wrong object. It is the *right* object, and by exactly the construction
Octopus already uses for curved multipoles: a field that satisfies Maxwell **in
the curved frame** and reduces to the intended straight field on the reference
orbit (`x=0`, where `B_s = B_0`) and as `h -> 0`. That is what the `psi`
curved-frame potential table is for, and there is no reason the solenoid should
be exempt.

So the standing request — **nonzero `h` for every element**, matching the
existing nonzero-`h` drift and bend — is correct, and the solenoid is not a
counterexample.

What remains true, and is cost rather than obstruction:

- **No closed form.** `a_y = (k_s/h) ln(1+hx)` puts a logarithm inside the
  Hamiltonian's square root, so `p_s` no longer closes the system the way
  Section 4 of the theory note relies on. The curved solenoid needs an
  integrator with `nst` and an integrator order, exactly as the curved
  multipoles do. It stops being exact; that is the same trade the curved
  multipoles already made.
- **Nothing external validates it.** PTC's `SOL5` carries no curvature at all
  and `GETMULB_SOL` has no `(1+hx)`; Bmad, MAD-X and Elegant are straight-frame
  only. The validation is therefore the one the request already names:
  **agreement with the `h=0` map as `h -> 0`**, plus symplecticity and the
  curl-free check on whatever field the potential implies.

**IMPLEMENTED (2026-08-02)**, `src/elements/solenoid.jl`, derived in Section 15
of the theory note. `SolenoidSpec(; h, nst)`; `h = 0` still takes the exact
closed form untouched.

The obstruction turned out to be sharper than "no closed form": **`H` does not
split into two exactly-solvable pieces either.** Every other curved element in
Octopus splits as (exact curved drift) + (kick from `a_s`), which works because a
multipole's potential is purely longitudinal. A solenoid's is transverse, sits
inside the square root, and no gauge moves it out. Composing the exact curved
drift with the exact straight solenoid -- the tempting shortcut -- converges to
the **wrong Hamiltonian**, since those two carry two square roots where `H` has
one. So a *general* symplectic integrator was needed, not a splitting one.

Implemented with **implicit midpoint**: symplectic for any Hamiltonian, second
order, time-reversible. The gauge was chosen so `g(x) -> x` as `h -> 0`, which
makes the flat limit the *same* map as the exact straight one rather than merely
a close one.

**The fixed-point sweep count is a correctness parameter, not a tuning knob**, and
this was nearly shipped wrong. Implicit midpoint is symplectic only when the
implicit stage is solved to convergence; a truncated solve is a convergent
explicit method wearing the name. Measured `|M'JM - J|`:

    sweeps    nst=4      nst=16     nst=64
    4         4.2e-3     4.5e-6     4.3e-9
    8         2.6e-5     5.1e-10    4.9e-10
    16        1.4e-9     3.0e-10    5.2e-10

At 4 and 8 sweeps the symplectic error tracks the *truncation* error, so it
would have passed every accuracy test while quietly not being symplectic. Set to
16, where it sits on the finite-difference noise floor at every step count --
a coarse `nst` now gives a less accurate but still symplectic map, which is what
a ring needs. That is the cost accepted deliberately.

**`nst` defaults to 1 straight but 16 curved**, and that asymmetry is a
correctness fix rather than a convenience. A straight solenoid is the exact flow
and ignores `nst`; a curved one is integrated, and `nst = 1` there does not
merely lose accuracy -- at `h = 0.18` over `L = 1.3` the implicit stage fails to
converge and returns an error of **1.09 against coordinates of 1e-3**. A single
shared default of 1 would have let `SolenoidSpec(L=..., ks=..., h=...)` silently
return nonsense. An explicit `nst = 1` is still honoured.

Cost, measured: **165 ns/particle straight against 5524 ns at `h != 0`,
`nst = 8`** -- 33x. That is 16 fixed-point sweeps over 8 steps, so ~136
derivative evaluations against one closed-form map; 33x is the price of
curvature here and is better than the naive count suggests.

Verification: `ks=0` reproduces `_lattice_drift(h, L, ...)`; `h -> 0` converges
to the exact straight map at second order; the residual at finite `h` is linear
in `h`, which is the curvature doing its job rather than an error; second-order
convergence in `nst` measured at 15.8/16.0/16.1; symplectic at `nst` 4, 16 and
64; and curvature composes with the superimposed multipoles. 15 assertions.

## Solenoid in a curved frame: withdrawn closure, retained for the record (2026-08-01)

Asked for on the grounds that every other lattice element takes a frame
curvature and the conventions note says $h$ belongs to the frame rather than the
magnet. Derived in [`docs/theory/solenoid.md`](../theory/solenoid.md) Section 13,
and the answer is that **a solenoid with $h\neq0$ is not a solenoid.**

**Constant $B_s$ in a curved frame is not a vacuum field.** In cylindrical
coordinates about the bend centre,
$(\nabla\times\mathbf B)_Y = \tfrac{1}{R}\partial_R(R\,B_\varphi)$, which for
constant $B_s$ is $B_s/R\neq0$ — it needs a current density throughout the beam
pipe. Verified numerically at $\rho=2$, $x=0.3$: $|\nabla\times\mathbf B|=0.4348$
against the predicted $B_s/R=0.4348$, with $\nabla\cdot\mathbf B=0$ exactly, so
it is the curl that fails and not the divergence.

**What is consistent is $B_s = B_0/(1+hx)$** — curl-free to $2.5\times10^{-11}$
numerically — but that is a **toroidal** field, the field of a current filament
along the bend axis. Adding `h` to `Solenoid` would build a tokamak magnet and
call it a solenoid, which is the same silent model-mixing that got the paraxial
matrix rejected.

**The case that actually motivates the request is different again.** A detector
solenoid with a crossing angle is a *straight* solenoid whose axis does not
follow a curved reference orbit. Its field is longitudinal about *its own* axis;
expanded in the curved frame it is not longitudinal at all. The clean expression
is a **patch, a straight solenoid, a patch back** — and the patch element does
**not exist yet**; see the item below. `MisalignedElement` is not a substitute,
for the reason given there. So this case currently has no clean expression in
Octopus, which argues for building the patch rather than for adding `h`.

If a genuine toroidal element is ever wanted it needs its own name and its own
integrator: the potential $\hat a_y=(k_s/h)\ln(1+hx)$ puts a logarithm inside
the Hamiltonian's square root, so $p_s$ no longer closes the system and the map
is not exact. And nothing validates it — PTC's `SOL5` carries no curvature at
all (`GETMULB_SOL` has no $(1+hx)$ anywhere), and Bmad, MAD-X and Elegant are
straight-frame only, so the only check is agreement with the $h=0$ map as
$h\to0$.

**Recommendation: closed. Do not add `h` to `Solenoid`.** Reach for the patch
maps if a curved-orbit solenoid study appears.

## Soft-fringe solenoid (2026-08-01)

The exact solenoid ([`docs/theory/solenoid.md`](../theory/solenoid.md)) is
**hard edge**: $B_s$ is constant on $[0,L]$ and zero outside, so the entrance and
exit fringes collapse to the impulsive canonical-to-kinetic conversion. A real
solenoid's $B_s$ rises over a finite length, and in that transition the radial
field $B_r=-\tfrac{r}{2}\,\mathrm dB_s/\mathrm ds$ acts over a finite distance
rather than as an impulse — a difference that grows with radius and is therefore
worst exactly where a final-focus solenoid matters.

**Survey of the four benchmark codes, read from source (2026-08-01), because the
answer decides whether this is portable work or original work:**

| code | element | fringe |
|---|---|---|
| PTC | `SOL5`/`kind5` | hard edge, buried in `KICK_SOL`; **no fringe routine exists** |
| Bmad | solenoid | hard edge, and **mandatory** — *"must always apply the fringe kick due to the longitudinal field"* |
| MAD-X | `SOLENOID` | hard edge (dispatches to PTC) |
| Elegant | `SOLE` | hard edge, 2nd-order **matrix**, no fringe parameter at all |
| Elegant | `MAPSOLENOID` | **numerically integrated $(B_z,B_r)$ field map** |

So exactly one of the four has anything soft, and it is a **field-map
integrator, not an analytic soft-edge map**. There is no closed-form soft
solenoid fringe in the literature these codes implement that we could port and
benchmark against. That splits the work in two, and they are not the same size:

**(a) An analytic soft-edge model.** Pick a profile — Enge, `tanh`, or Bmad's
higher-order edge treatment — and derive the map for it. Cheap to implement and
it stays symplectic, but **nothing to validate against**: none of the four codes
has the same model, so the only check would be against (b) or against a field map
built to match the chosen profile. Expect to spend the effort on validation
design rather than on the map.

**(b) A field-map solenoid, matching `MAPSOLENOID`.** Read $(B_r,B_z)$ vs
$(r,z)$, integrate numerically. Directly benchmarkable against Elegant, which is
its main attraction. But it is a much larger piece: field-map I/O, off-axis
interpolation (or on-axis expansion when only $r=0$ data is given, as Elegant
supports), an adaptive integrator, and an accuracy tolerance — and the result is
**not symplectic**, so it would be the first non-symplectic magnet in Octopus and
would need `NonSymplectic6DMap` plus a story about what that costs over many
turns.

**Recommendation: do neither until a study needs it.** The hard-edge map is
exact, symplectic, and matches PTC to $4.9\times10^{-13}$; it is the same model
three of the four codes ship as their only option. Revisit if a detector-region
or final-focus study cares about the fringe region at large radius, and prefer
**(b)** when that happens — being able to check against Elegant is worth more
than the symplecticity given the model is an approximation of a measured field
anyway.

One prerequisite either way: the hard-edge map should stay wrappable, so a fringe
model composes with it rather than being interleaved into the body integrator.
That is how it is written today.

## `ref_tilt` for bends: DONE (2026-08-02)

Implemented as `src/elements/ref_tilt.jl` and pinned against PTC by five new
reference cases. Record, with the measurements and the one prediction below that
turned out to be wrong:
[`docs/history/ref_tilt_2026_08_02.md`](ref_tilt_2026_08_02.md).
Derivation: [`docs/theory/misalignment_and_patch_maps.md`](../theory/misalignment_and_patch_maps.md)
Sections 6a and 6b.

**The scoping below was right about everything except the ordering, and the
ordering was the only part that needed a measurement.** It is kept unedited
under the correction, in the habit this file has earned.

> **Correction (2026-08-02, after running the comparison):** the claim that
> `ref_tilt` "composes **outside** the misalignment frames" is true of the maps
> and does not settle what it was invoked to settle. The open question is which
> frame the alignment *error* is quoted in, and MAD-X quotes it in the
> **unrolled** design frame — the roll composed inside, not outside. Bmad quotes
> it in the rolled frame, so both readings are real and the split now rides on
> the existing `misalign_convention`. Wrong choice: 2.0e-4 / 3.5e-4 from PTC.
> Right one: 2.8e-13 / 4.5e-13. The prediction that a two-parameter case would
> be needed to see any of this was exactly right.

## `ref_tilt` for bends: original scoping (2026-08-02)

Octopus can misalign a bend but **cannot express a vertical one**, and the two
are different things that a single `tilt` keyword currently conflates.

**The mapping between the codes, read from source:**

| meaning | Bmad | MAD-X | Octopus |
|---|---|---|---|
| roll the magnet **body**; design orbit unchanged, field rotated — an *error* | `roll` | `EALIGN, dpsi` | `tilt` (misalignment) ✅ |
| roll the **design orbit plane**; the reference trajectory itself bends elsewhere — a *design choice* | `ref_tilt` | `sbend, tilt=` | **missing** ❌ |

So MAD-X's `tilt` **on a bend** is Bmad's `ref_tilt`, not Octopus's `tilt`, and
that is the trap: the same word means the error in one place and the design in
another. A vertical bend is a horizontal bend with `ref_tilt = pi/2`, and today
that is inexpressible.

**Why it is not simply another misalignment.** `ref_tilt` changes the *survey* —
where the lattice goes in space — and Octopus has no geometry layer (the
misalignment note's Section 8 says so). Bmad threads it through `bend_shift`,
i.e. through the geometry, not the body map.

**Everything needed is already in place, and the conjugation is
tracking-complete.** `ref_tilt` on one bend is: rotate `(x, px, y, py)` by
`-ref_tilt`, track the bend, rotate back. Four lines of rotation --
`_misalign_matrix` already contains the `R_z` factor and `PatchSpec(angle_s=)`
is exactly this rotation -- and directly checkable against
`sbend, l=..., angle=..., tilt=...`, verified to track through MAD-X/PTC.

> **Correction (2026-08-02):** an earlier draft of this entry said the
> downstream geometric consequence "needs the survey Octopus does not have".
> That is true for *reporting* where a magnet sits in space, and **false for
> tracking**. Octopus's lattice is a sequence of maps in local curvilinear
> frames; a bend already turns the frame by `hL`, and conjugating it with an
> `s`-roll makes it turn in a rotated plane, after which the next element simply
> receives coordinates in the new frame. Nothing absolute is required. So this
> is a complete implementation for tracking purposes, not a partial one, and it
> is more attractive than the original scoping suggested.

**Ordering matters and must be pinned:** `ref_tilt` is design geometry, so it
composes **outside** the misalignment frames, not inside them. A rolled *and*
misaligned bend gets `ref_tilt` applied to the design orbit first, then the body
error relative to that. Getting this inverted is invisible unless both are
nonzero — the same second-order trap the rotation convention just turned out to
be, so it needs a two-parameter PTC case rather than a one-parameter one.

## Element names, fleet-wide (2026-08-01)

Split out of the step-3 aperture work, which needs a name for **one** element and
should not drag the other twenty-five along.

Today a lattice is anonymous: no element spec has a name, label, or id field, so
an element is identified only by its position in the tuple. Every diagnostic that
wants to say *where* something happened is therefore reduced to an index --
the aperture loss log is just the first place this has bitten.

Nothing structural is in the way, which is why this is a chore rather than a
design problem. `ElementSpec{Kind}` wraps a `Dict{Symbol,Any}`, so a name already
constructs and stores, `validate_element_metadata()` already passes with one
present, and `compile_runtime` already drops it -- the runtime stays `isbits` and
GPU-safe because the two-layer split keeps descriptive fields in the spec layer.
Verified on `:drift`.

What it actually costs:

- A `name` entry in each element's `@element_spec` block, which is what makes
  `spec.name` readable and `spec.name = ...` assignable. Undeclared it is still
  reachable as `getparam(spec, :name, "")`, so this buys ergonomics and schema
  visibility, not capability.
- One `DEFAULT_INACTIVE_ELEMENT_PARAMS` entry per element: a string has no
  meaningful perturbation, so the effectiveness contract has to be told not to
  probe it. Same treatment as the aperture's `alive` predicate.
- A row per element in `parameter_schema` and the registry snapshot.

Not needed: a change to any constructor. Absent-means-unnamed via `getparam`
covers every existing call site, so no element's signature has to move.

Worth doing when a second consumer appears -- lattice serialization, a survey
listing, or any diagnostic that reports a position. One consumer (the loss log)
is served adequately by the aperture-only version, and doing it fleet-wide on
that evidence alone would be speculative.

## Fail-fast does not cover every coordinate (logged, not fixed, 2026-08-01)

Pre-existing, found while doing the step-2 reduction masking above, and
**deliberately left open** -- see the decision at the end.

**The gap.** A chokepoint only detects a non-finite value in a coordinate some
reduction actually reads. Slicing reads `z`; the transverse moments read
`x, px, y, py`. Nothing reads `pz`. So with `allow_lost_particles` **off**, a
particle that goes non-finite in `pz` alone passes every guard and is silently
included:

    NaN pz, flag off:  luminosity 2.604e8   (correct value 2.573e8, 1.2% wrong)

It does not throw, and the number it returns looks perfectly ordinary. The same
shape appears in any reduction that reads a subset of the six: the `mean_y` of a
beam whose particles died in `py` comes back finite and **2x wrong**, because `y`
itself is fine and the corpse is still in the average. The existing fail-fast
testset never poisoned `pz`, which is why this survived.

**Not a regression, and not what the mask fixed.** With the flag **on** this is
already correct: liveness tests all six coordinates, so a `pz`-dead particle is
excluded from every reduction exactly like an `x`-dead one -- verified by
poisoning each of the six in turn and getting bit-identical luminosity. The gap
exists only on the fail-fast path, which is untouched by that work.

**Step 3 does not close it either.** The aperture element adds a place where a
NaN is *created*, not detection coverage on the flag-off path. What Step 3 does
add is the unattributed-death reconciliation (`count_dead` minus what the
apertures logged), which tests all six coordinates and would therefore surface a
`pz` blowup as a death no aperture claims -- but as a post-hoc count, not as a
fail-fast throw, and only when the flag is on.

**What closing it would cost.** A real liveness scan at solver entry: one O(N)
pass over six arrays per collide per turn. That is precisely the cost the current
chokepoint design avoids by piggybacking on reductions that were happening
anyway, so it is a performance-versus-safety trade rather than a patch.

**Decision (2026-08-01): log it, do not fix it.** Production runs are expected to
have the flag on, where the gap does not apply. Revisit if that assumption
changes -- specifically if any of these become true:

- A workflow runs with the flag **off** on a beam that can diverge numerically,
  where a silently-wrong result is worse than a stopped run.
- The unattributed-death count from step 3 starts being used as the *primary*
  divergence signal, at which point post-hoc counting may not be prompt enough.
- The measured cost of an entry scan turns out to be negligible against the
  solve, which is plausible: masking measured 0.99x on a 20k-particle PIC collide
  because the FFTs dominate. That number is for the mask, not for an entry scan,
  but it suggests the trade may be cheaper than the design assumed.

## Lattice magnets: remaining work

### Element coverage (2026-08-01)

Added: `marker` (identity placeholder), `rbend`, `thin_multipole`,
`thin_dipole`, `thin_quadrupole`, `thin_sextupole`, `hkicker`, `vkicker`,
`kicker`. All nine share existing machinery -- RBEND is the sector-bend map with
`angle/2` on each face, exactly MAD-X's conversion, and the thin family is one
`ThinMultipole` runtime. Four new PTC cases (`rbend`, `rbend_k1`,
`thin_multipole`, `thin_multipole_skew`) agree to 5e-13; the contract now covers
36 cases.

Every one of them that is a magnet takes misalignments through the same
`_misalign_frames`/`_frame_change` path the thick magnets use, so a thin element
and a thick one cannot drift apart in convention. At zero length the entrance,
centre and exit coincide, so the reference point cannot matter and `:bmad` and
`:madx` differ only in the rotation composition order. `marker` is the exception
and takes none: a rigid displacement of a zero-length identity map is still the
identity, so there is nothing to store.

Misalignment composes with an element rather than living inside it
(`src/elements/misalignment.jl`). `compile_runtime` wraps whatever runtime an
element produces in a `MisalignedElement` when the spec carries a displacement,
and returns it untouched otherwise:

    aligned     LatticeMagnet{...}                     ThinMultipole{...}
    misaligned  MisalignedElement{LatticeMagnet{...}}  MisalignedElement{ThinMultipole{...}}

So a new element type gets misalignments for free and cannot get the convention
subtly wrong, and an aligned element is byte-identical to what it was before
misalignments existed. The first implementation put the frames and branches
inside `LatticeMagnet` and then duplicated them into `ThinMultipole`, which is
exactly the duplication this avoids -- a solenoid or a cavity would have needed
a third copy.

Two conventions are worth keeping straight, and both are enforced by tests:
`knl[i]` is the **integrated** `K_{i-1} L`, not the thick `kn`; and a corrector
gives `dpx = +hkick` while a dipole field of the same magnitude gives
`dpx = -k0l`. Folding the second into the first would flip every corrector in a
lattice.

`ElementParameterEffectivenessContract` closes the class of bug that let the
thin elements accept `x_offset` and drop it: it builds each element through its
friendly constructor, perturbs one declared parameter at a time, and reports any
whose perturbation leaves the tracked map bitwise identical. **208 parameters
across every element kind with a friendly constructor**; kinds without an
explicit probe fall back to their own curated `example_spec`.

Two lessons from getting it green, both recorded in the source. First, probing
must go through the friendly constructor: `Linear6D` uses a stored `matrix` when
there is one, so probing its example -- which stores the folded matrix -- reports
every optics input as ignored, exactly as a raw probe reports `k1` as ignored
because it folds into `kn`. Second, "declared but not consumed" and "consumed
somewhere this probe cannot see" are different findings and the `inactive` list
says which: `thin_strong_beam.klum` reaches the runtime but feeds the luminosity
diagnostic rather than the coordinate map, and the `lumped_radiation` excitation
parameters are on the stochastic path a single deterministic call never takes.
Those are limits of a map-based probe, not inert parameters, and closing them
needs a diagnostic-boundary and a stochastic check respectively.

**Still missing, and deliberately not attempted here** -- each needs work beyond
adding an element spec:

- ~~**Solenoid.**~~ **DONE (2026-08-01)**, `src/elements/solenoid.jl`, derived
  first in [`docs/theory/solenoid.md`](../theory/solenoid.md). The exact map from
  the same Hamiltonian, benchmarked against PTC as the bends were:
  **4.9e-13 across three cases including both polarities**, and the contract now
  covers 39 cases. The concern that motivated the entry is answered directly --
  `ks = 0` reproduces `_lattice_drift(h=0)` to **8.7e-17**, i.e. roundoff rather
  than a tolerance, so a switched-off solenoid is the same drift the rest of the
  lattice uses.

  The physics that made this element different from every other one: a
  longitudinal field has a *transverse* vector potential, so inside a solenoid
  the stored canonical `px`/`py` are **not** the particle's transverse momenta.
  Everything else follows from that -- most usefully, the textbook entrance and
  exit fringe kicks turn out not to be a separate model at all but the
  canonical-to-kinetic conversion forced by `a` jumping at a hard edge, so they
  are included by construction and cannot be switched off or given inconsistent
  signs at the two faces.

  Because `p_s` is conserved the map is closed-form, and because `kappa`
  depends on `p_s` the chromatic and amplitude dependence come out with no extra
  terms. `2 sin(kappa L/2)/kappa` is `sin(uL)/u` at `u = kappa/2`, so the
  existing `_curv_sin` small-argument branch is reused rather than a second
  series written.

  Two consequences recorded in the note rather than discovered later: **do not
  split a solenoid** (a split point sits where the vector potential is non-zero,
  so the halves would have to exchange kinetic rather than canonical momenta),
  and coordinates read inside a solenoid are canonical, which only becomes
  reachable if one is split.

  **Superimposed multipoles are also done (2026-08-01)**, matching PTC's
  `SOL5`, which carries `AN`/`BN` natively. Second-order Strang over `nst`
  steps, since the solenoid rotates the frame the multipole kicks in and the two
  do not commute — the one place the element is not exact. PTC agreement
  **4.7e-13 at `nst=8` and 3.6e-13 at `nst=32`** (41 cases now); `ks=0` with
  `k1` reproduces `QuadrupoleSpec` to 7e-18; the interior fringes cancel in
  pairs because the kick moves momenta and not positions.

  Strengths are thick `K_n` with named `k0/k1/k2…`, aligned with
  `QuadrupoleSpec`. That forced a rename — `ks` cannot mean both the solenoid
  strength and the skew tuple — and **MAD-X hit the identical clash**, its
  dictionary carrying the comment *"was: ksl, but that clashes with naming
  conventions of multipoles"*. Octopus keeps `ks` for the solenoid and spells
  the skew tuple `kskew`. Note MAD-X's solenoid takes the **integrated**
  `knl`/`ksl` and rejects `k1` outright, so benchmark bodies carry `knl = k1*L`.

  Still deferred: soft fringe (own item below), curved frame (own item below,
  closed), and MAD-X's thin solenoid, which holds `ks*L` fixed and is a
  genuinely different element.
- ~~**Aperture and particle loss.** Not an element at all: it needs a lost/alive
  state in the particle representation.~~ **DONE (2026-08-01)**, and the premise
  was wrong. No representation change was needed: `NaN` in all six coordinates
  marks a dead particle, every downstream map absorbs it for free, and the
  reductions were taught to skip it (step 2 of the aperture work). What did have
  to be built was the *reduction* masking, not the representation -- the cost of
  overloading `NaN` lands on every sum, not on the particle. See
  `docs/theory/aperture_and_particle_loss.md` and the aperture section above.
- **BPM monitors.** Also not an element in the tracking sense: a monitor records
  a beam moment rather than transforming a particle. Octopus already has an
  observation layer (`ScheduledObserver`, `MomentObserver`), so the question is
  whether a BPM is an element that happens to observe, or an observer bound to a
  position. That is an architecture decision, not a map.


Implemented and validated (2026-07-31): drift, quadrupole, sextupole, octupole,
multipole, sector bend and **combined-function bend**, with exact maps, PTC
fringe fields, and Strang/Forest-Ruth integrators. `PTCConsistencyContract`
matches MAD-X 5.03.06 to **~5e-13 across all 22 cases**, uniform over every
element type, and since 2026-08-01 that includes the pole-face and hard-edge
multipole-fringe paths rather than only the bodies. FODO/DBA/TBA cells are symplectic to ~1e-15 and bit-identical on
CPU and CUDA. Derivations:
[`docs/theory/lattice_hamiltonian_and_conventions.md`](../theory/lattice_hamiltonian_and_conventions.md).

That `~5e-13` is the *reference table's* resolution, not a measured error: MAD-X
prints 10 significant digits, so a coordinate of order `1e-3` carries a rounding
quantum of `5e-13`, and every case sits just under it. Re-running the contract
against an independently generated table (different initial conditions, 6 mm and
`8e-3` amplitudes against the committed table's 4 mm and `3e-3`) gives the same
`4.97e-13`, so the agreement is at the floor the comparison can resolve rather
than tuned to the stored points. Going finer needs more digits out of MAD-X.

Construction (2026-08-01): each named kind takes the strength that defines it --
`k1` on a quadrupole, `k2` on a sextupole, `k3` on an octupole, with `k1s`,
`k2s`, `k3s` skew partners -- and `SBendSpec` takes `angle`, which sets
`h = b0 = angle / L`, plus `k1`/`k2` for combined-function bends. The positional
`kn`/`ks` tuples stay available for measured field errors and feed-down, so a
sextupole with a K3 error keeps its descriptive kind instead of having to become
a `MultipoleSpec`. Setting the same order both ways throws rather than letting
one spelling win silently.

Two findings from getting the bend to agree, both recorded in the theory note:

- **The hard-edge dipole fringe is not optional.** PTC applies it at both faces
  of an exact bend regardless of the pole-face angle; with `FINT = HGAP = 0` the
  generalized entrance angle is still `atan(x'/(1+y'^2))`. Omitting it leaves a
  bend exact on axis at any momentum but wrong at transverse amplitude -- the
  original 5.7e-7 residual. `bend_fringe = true` enables it.
- **Tabulate the potential, not the field.** Truncating the curved-frame *field*
  breaks the cross-derivative symmetry that makes the kick a gradient, and the
  map stops being symplectic at the truncation level (measured 1.5e-4).
  Differentiating one truncated *potential* keeps the kick an exact gradient at
  any `curved_order`, so truncation costs accuracy but never symplecticity.

Remaining:

1. ~~**`wedge_coeff`**~~ **RESOLVED (2026-08-01)** by reading PTC 5.03.06. The
   declaration really does carry no initializer (`Sh_def_kind.f90:124`), but the
   variable is only reachable on the fringes-on branch; with fringes off, control
   falls to `ELSEIF(MAD8_WEDGE)`, which hardcodes the same expression at
   `(w1,w2) = (1,2)`. Implemented as `_wedge_quad` with `wedge_coeff` defaulting
   to `(1,2)`; `(0,0)` reproduces the other branch.

2. ~~**Pole-face angles implemented but not benchmarked.**~~ **DONE
   (2026-08-01)**: `sbend_edge`, `cfbend_edge` and `sbend_fint` reference cases
   added, all agreeing to ~5e-13. `cfbend_edge` is the only one that exercises
   the wedge term, which needs a nonzero edge angle *and* a quadrupole
   component. RBEND is still not covered.

3. **Cavity map.** Convention #1 chosen (Section 3), map not derived. Needed to
   close a ring, not for magnets.

4. **Misalignments — implemented and validated (2026-08-01).** Six keywords
   on every element kind (`x_offset`, `y_offset`, `z_offset`, `x_pitch`,
   `y_pitch`, `tilt`) plus `misalign_convention`. One kernel, `_frame_change`,
   moves the particle between frames and drifts it onto the new face; everything
   that distinguishes entrance from exit, or straight from curved, is in the
   `(Q, o)` pairs `_misalign_frames` computes from the survey at compile time.
   A magnet with no misalignment compiles to exactly the code it had before.

   **The survey uses `h` and never `b0`**, so a bend off its design orbit
   (`h != b0`) gets the geometry its frame actually has; there is a test that
   two bends differing only in `b0` receive identical misalignment frames.

   Validated: seven PTC cases (`quad_mis_*`, `sext_mis_dx`) agree to ~5e-13, one
   degree of freedom at a time, pinning the MAD-X keyword mapping. Internally:
   symplectic to 1e-15 across nine configurations including bends with pole
   faces and fringes; exactly the identity at zero misalignment; a rolled
   upright quadrupole reproduces the equivalent skew magnet to 3.5e-18; a rigid
   displacement of a whole cell cancels to 1e-19.

   **Both open items are now resolved (2026-08-01).**
   - *Rotation composition.* `GEO_ROTB` builds
     `basis^-1 R_z(a3) R_y(a2) R_x(a1) basis`, and `MAD_MISALIGN_FIBRE` calls it
     three times with `ent1 = ent2 = ent` reset each time, so the rotations are
     **intrinsic** -- each about the already-rotated axes -- giving
     `W = R_z R_x R_y`, the reverse of Bmad's fixed-axis `R_y R_x R_z`. Same
     elementary rotations, same signs, opposite order; identical for any single
     rotation, different at second order for two. Both are implemented and
     selected by `misalign_convention` (`:bmad` default, `:madx`), which carries
     the reference point too, since the halves of a convention are not
     independently meaningful. All six degrees of freedom now agree to 4.96e-13.
   - *Bends.* They were never wrong. The comparison was: it omitted
     `bend_model = :drift_kick`, so an exact-splitting bend was being checked
     against PTC's `MODEL=1`, giving an O(1e-3) residual that scaled with the
     bend angle and looked exactly like a bad exit patch. With the right
     splitting, misaligned bends agree to 4.5e-13 for a pure translation and for
     all six at once.

   The contract now covers 32 cases, eleven of them misalignments.

   Superseded design note, still the reference for the derivation:

5. ~~**Misalignments — designed, not implemented.**~~ The comparison of
   PTC and Bmad is written up in
   [`docs/theory/misalignment_and_patch_maps.md`](../theory/misalignment_and_patch_maps.md),
   including the primitive maps from both codes and the recommended design:
   Bmad's factorization (one rotation matrix applied to position and momentum,
   then a single exact drift onto the displaced plane, referenced to the element
   centre) with PTC's bookkeeping (entry and exit transforms stored and computed
   independently). Field errors remain free via `kn`/`ks`.

   The load-bearing result: **for a bend the exit transform is not the inverse of
   the entry transform**, because the body rotates the reference frame by the
   bend angle. PTC sidesteps this by computing both patches from surveyed frames;
   Bmad handles it with an explicit `bend_shift` along the arc plus a `ref_tilt`
   conjugation. Getting it wrong is invisible on a straight magnet and wrong at
   first order on every bend in a ring, so a FODO test would not catch it.

   Still open before implementing: pinning the rotation order and signs against a
   reference case (PTC applies x-pitch, y-pitch, roll; Bmad forms
   `R_y(theta) R_x(-phi) R_z(psi)`, and the two are not obviously the same
   composition at second order in the angles), and settling `ref_tilt` versus
   `tilt` for bends -- rolling the design orbit is not the same as rolling the
   magnet, and the distinction only exists for bends.

6. **`VA`/`VS` extraction** from a measured gradient profile: evaluate the first
   and second moments `J1`, `J2` numerically. Small utility.

7. **Fringe defaults are measured, not assumed** (2026-07-31). The hard-edge
   *multipole* fringe is purely nonlinear -- it leaves the linear map unchanged
   to 0 ulp -- so `fringe` defaults off and can be enabled per magnet, which is
   what a final-focus quadrupole study wants. `:soft_quad` is different: it is a
   linear map and does move the tune. The *bend* fringe now defaults ON: with
   perpendicular faces it too is purely nonlinear, but at `e1 = e2 = 0.1` it
   moves `J[4,3]` from 0 to -0.036, i.e. first-order optics. Open question: what
   the analogous default should be once misalignments exist, since a rolled
   magnet turns a "perpendicular" face into an angled one.

8. **`curved_order` default.** Currently 8, which converges to round-off by 4
   for a gradient dipole. A measured default at a realistic aperture and
   multipole content would be better than a safe guess.

9. **The hard-edge multipole fringe is now benchmarked (2026-08-01), and three
   PTC behaviours had to be reproduced to get there.** All found by reading
   `MULTIPOLE_FRINGER`; the first two were outright defects, and the theory note
   had already described both without the code following.
   - `IF(EL%NMUL<=1) RETURN`: a pure dipole gets no multipole fringe, because
     `FRINGE_dipole` already handles it exactly. We computed one.
   - `IF(J==1.AND.EL%BEND_FRINGE)` drops the normal dipole from the sum, keeping
     the skew. We included it, so `bend_model = :drift_kick` — which folds the
     dipole into `kn[1]`, and is exactly the PTC-matching configuration —
     double-counted the dipole fringe. Worth 2.1e-6, i.e. seven orders above
     tolerance.
   - `MIN(EL%NMUL, HIGHEST_FRINGE)` with `HIGHEST_FRINGE = 2` truncates at the
     quadrupole. Exposed as `highest_fringe`, but **defaulting to uncapped**,
     deliberately: enabling a sextupole's fringe and silently getting nothing
     back is the worse failure. Reference cases set 2 to match PTC; uncapped
     costs 4.2e-10 there, so the cap is load-bearing, not cosmetic.

   A trap worth remembering, since it cost a full debugging cycle: the fringe
   must be enabled per element with `permfringe=true`, **not** with
   `ptc_setswitch, fringe=true`. The global switch ends with
   `default = intstate; call update_states`, so after `ptc_create_layout` it
   silently reverts `TIME` to true and changes the longitudinal variable itself;
   before `ptc_create_layout` the layout resets it and the fringe never runs.
   The tell was a `z` error of `L·pt·(1/beta0² − 1)` on a particle with no
   transverse coordinates, which no fringe map can produce.

10. **Gaps against PTC, mostly closed (2026-08-01).**
   - ~~`KILL_ENT_FRINGE`/`KILL_EXI_FRINGE`~~ **DONE**: `kill_ent_fringe` and
     `kill_exi_fringe` suppress all three fringe mechanisms at one face, and
     deliberately leave the geometry maps (pole-face rotation, face curvature,
     wedge) running, which is what PTC does. This was more than cosmetic: MAD-X
     sets the exit flag automatically when `FINTX=0`, so a lattice with
     asymmetric fringe integrals would silently have disagreed.
   - ~~`CHARGE`~~ **RESOLVED, no action needed**: tracking the same
     combined-function bend with `beam, particle=electron` and
     `particle=proton` gives bit-identical PTC output, because the strengths are
     already normalized by the reference rigidity, so the charge is absorbed.
     Our `+1` assumption cannot be observed through anything MAD-X can express.
   - `DIR` is still unmodelled, but it is reversed-direction propagation --
     tracking a fibre backwards -- which Octopus does not support at all. That
     is a feature we do not have, not a defect in the maps we do have.
   - ~~`_dipole_edge` dead code~~ **REMOVED**.
   - `METHOD=6` (Yoshida 6th order, `MAKE_YOSHIDA` in `a_scratch_size.f90`)
     remains unimplemented; we support orders 2 and 4. Speculative until asked
     for.

11. **PTC validation stops at K3, and cannot easily go higher.** MAD-X's thick
   elements top out at the octupole term -- `sbend, l=.., angle=0, k3=..` is how
   `generate_ptc_reference.jl` builds its thick multipole cases, and adding `k4`
   is rejected outright (`+=+=+= fatal: illegal keyword: k4`). MAD-X's own
   `multipole` element is thin, so it would check the kick coefficients but not
   the thick integration. Orders K4 and up are therefore validated *by
   construction* rather than against a reference: `_lattice_kick` is generic in
   `N`, and K4-K9 measure symplectic to 2e-16..7e-15 straight, skew, with the
   hard-edge fringe, and inside a combined-function bend (see the "Named magnet
   strength keywords" testset). That is weaker than a measured comparison and
   should be read as such. A real check needs a reference code with thick
   higher-order multipoles, or driving PTC directly rather than through MAD-X's
   element keywords.

12. **`element_help` shows the folded example.** `SextupoleSpec(L=0.2, k2=12.0)`
   displays as `ElementSpec{:sextupole}(; L=0.2, kn=(0.0, 0.0, 12.0))`, because
   the spec stores only the folded `kn`. That is the honest content of the
   object and `construction_help` directly above it shows the `k2` spelling, so
   this is cosmetic -- but it does show the positional form to a user being told
   to use the named one. Fixing it means keeping the original keyword alongside
   the folded tuple, i.e. redundant state the runtime never reads, which is
   worse. Revisit only if it confuses someone.

13. **Observer option defaults are not checked against their constructors**
   (2026-08-05_b audit, U5-14). `validate_configuration_metadata` gained
   default checks for `CUDAPICLaunchConfig`, `AlwaysSchedule` and `AtTurns`
   this pass, and the observers still have only consumer and
   schema-to-report checks. A naive loop does not work, and the obstacles are
   measured rather than assumed: option names are not field names
   (`MomentObserver.capacity` is the field `buffer_capacity`, so
   `getproperty(obs, name)` throws), and three defaults are legitimate
   SENTINELS -- `path` is positional, `MomentObserver.moments` declares
   `nothing` against a 27-moment constructor default, and `BPMObserver.rng_id`
   declares 0 against an auto-assigned unique id. Closing this needs a
   declared-sentinel convention plus an option-name-to-field map, i.e. a
   design decision about how a schema states "no default", not a repair.

14. **The node-indexed CUDA wavefront computes two dead field planes**
   (2026-08-05_b audit, U2-2). `_cuda_pic_solve_wavefront_fields_node_indexed!`
   deposits, Green-multiplies, inverse-FFTs and differentiates all six planes
   per slice pair with no reference to `solver.longitudinal_kick`, while its
   own sequential twin and the CPU twin both skip the third solve when the
   flag is off. Measured, 200,000 particles, 9 slices, grid 64x64, seconds per
   turn with `longitudinal_kick` true then false:

   | route | true | false | saving |
   |---|---|---|---|
   | `:node` + `:wavefront` | 0.12595 | 0.11991 | 4.8% |
   | `:node` + `:sequential` | 0.31471 | 0.19964 | 36.6% |
   | `:slice_pair` + `:wavefront` | 0.05284 | 0.03333 | 36.9% |

   Correctness is unaffected (CPU/CUDA node parity with the flag off is
   1.2e-16 relative). The fix is a plane layout of 4 per pair instead of 6
   when the flag is off, which changes the `pp(o+3)`/`pp(o+6)` indexing at the
   kick call site, the `% 6 == 0` workspace assertion and the `6 * max_pairs`
   reservation together -- a contained but genuinely coupled CUDA change that
   wants its own commit and its own GPU parity run, not a tail-end edit.

## Earlier Completed

- Soft-Gaussian CUDA optimization (host-sync removal, device moments, fused
  wavefront launches): 0.2778 -> 0.2280 s/turn, bit-identical. See
  `docs/history/strong_strong_gaussian_optimization_history.md`.
- PIC `kbb1/kbb2` override switched to physical units, consistent across all
  solvers and frozen-beam elements.
- Strong-strong example and task notebook default to the PIC solver with the
  soft-Gaussian solver as a commented alternative.
- Lorentz crossing maps classified as Hirata quasi-symplectic (`NonSymplectic6DMap`).


---

## Rows closed after the 2026-08-16 freeze

Per the restructure protocol: a row that closes moves here with its closing
measurements, and the live `../todo.md` keeps only open work.

### Curved-girder misalignment survey via the floor plan — closed 2026-08-16

The row as it stood when it closed:

| Curved-girder misalignment survey via the floor plan | **closed (2026-08-16)** | The kept-whole line's misalignment wrap builds both faces from a STRAIGHT 1D survey (`compile_runtime(:line)`, U15-2): for a misaligned line whose contents bend, the exit patch is wrong at first order in the bend angle — measured `dx·theta`, recorded in `beam_line_composition.md` §10 and accepted when no geometry layer existed. `_floor_step`/`survey` now exist and compose the exact per-element frames the wrap needs; routing the line wrap's survey through them would close the limitation. Not a defect (the recorded behavior stands, loudly documented); an upgrade priced at: rework `compile_runtime(:line)`'s geom construction + a curved-girder testset against the same rigid-displacement oracle U15-2 measured with. |

Closure: `compile_runtime(:line)` hands `_misalignment_wrap` a `design`
provider built on `_girder_design_frames` (the survey's own floor steps
composed over the members, partial-stepping into the member containing the
Bmad centre reference), consumed by `_misalign_frames_from` — the single-arc
`_misalign_frames` generalised to given frames, arc fast path retained with
the equivalence pinned executably (2.7e-16). Measured against the row's own
rigid-displacement oracle at the defect's angles: max|girder − element| went
from 1.0e-6/1.99e-4/4.05e-4 (exactly dx·θ at angles 1e-3/0.198/0.4) to
2.3e-16 at every angle, both conventions, all six degrees of freedom; the
split oracle ([bend] vs [half, half], mid-element vs boundary reference)
agrees at 4.4e-16; the girder walk's exit frame equals the `survey` export
bitwise through a rolled bend, a drift and a patch. The "surveyed as
STRAIGHT" warning retired with the limitation it announced, along with
`_line_is_misaligned`/`_line_net_bend`, which existed only to fire it.
Records: `beam_line_composition.md` §10 (correction beside the original
accepted consequence), `misalignment_and_patch_maps.md` §8.


### Strong-strong luminosity through `LuminosityObserver` — closed 2026-08-17

The row as it stood when phase 2 closed it:

| Strong-strong luminosity through `LuminosityObserver` | **closed (2026-08-17, both phases)** | Owner decision, made after the seam was measured: every strong-strong solver already returns its luminosity through the one `_strong_strong_collide!` boundary, and the file exists at ONE write site in `interface.jl` -- so unifying the sink touches no solver, no CUDA kernel, no backend contract, and no hot path (the row write is once per turn, outside `collide!`). **Phase 1 (do first): keep `luminosity_path`/`luminosity_append` exactly as they are, and ADD `LuminosityObserver` as an accepted sink for `StrongStrongTask`.** The observer gains a push entry point (the task pushes completed rows; the schedule-disagreement row-dropping stays in the task, which is the only place that knows whether a row is whole), a column-header contract parameterized by labels (collision labels for strong-strong, beam-beam element identities for weak-strong -- which gains the header check it never had), the append/replay-drop semantics lifted from the task-side code, capacity buffering (strong-strong currently opens the file every turn with no buffering option, the measured 2.3 ms/turn NFS cost), and path registration by observer identity -- which closes the `.lum` half of the writer-registry row below. Regression spec already exists: the append-continuation, replay-drop, header-refusal and dropped-row-counter testsets must survive unchanged. **Attachment (owner decision, 2026-08-17): the observer attaches at the TASK CONSTRUCTOR for BOTH tasks** -- `StrongStrongTask(line1, line2; luminosity=LuminosityObserver(path; capacity=...))` and `TrackingTask(line; luminosity=...)`, with a bare path accepted as sugar -- so the attachment idiom unifies along with the object. For strong-strong it is the only natural home: pair-level luminosity belongs to neither line, which is also why `luminosity_path` already lives on the task. For weak-strong it REMOVES a latent footgun of line placement: a mid-line observer samples `last_luminosity` when the beam passes it, so beam-beam elements later in the line report the PREVIOUS turn's value in that row -- task-level attachment defines the sampling point once, at turn end, after the whole line. Line placement in weak-strong stays ACCEPTED for existing scripts (phase 2 decides its fate alongside the keywords); position-bound observers (BPM, moment, snapshot) are untouched -- their s-positions are physical, luminosity's never was. **Phase 2, a separate LATER decision: keep or retire `luminosity_path`/`luminosity_append`** (as sugar constructing the observer internally, or removed outright); nothing in phase 1 prejudges it. *(Phase 1 landed 2026-08-17: `StrongStrongTask(...; luminosity=obs_or_path)` and `TrackingTask(...; luminosity=obs_or_path)`; the legacy keywords now construct the identical observer internally, so there is exactly ONE write path -- measured byte-identical across all three spellings, including append/rewind parity; the `.lum` path registers by observer identity (same task silent, second writer warns -- pinned); the observer gained `append`, bound `labels`, the execute!-scoped `stream` (the single-open-handle I/O shape is unchanged), and the `_push_luminosity_row!` entry; row completeness stays the task's decision. What phase 2 decides is ONLY the keyword surface.)* |

Phase 2 (owner decision: "Retire them."): `luminosity_path`/`luminosity_append`
removed from the public surface. They stay in the constructor signature only
to throw a precise ArgumentError naming the migration
(`luminosity=LuminosityObserver(path; append=true, capacity=...)` or a bare
path) — a non-default request is honoured or rejected, never dropped into a
bare unknown-keyword failure. The mirror fields left the struct (the observer
IS the `luminosity` field), `strong_strong_task_option_schema()` now has the
single `luminosity` key (fieldname-paired, default-checked by
validate_configuration_metadata's real-object probe), the configuration
report and the execution receipt carry the observer, and every caller in the
live tree migrated: contracts (2 sites), tests (~15 constructions plus the
schema pin), five validation scripts, both examples, and the shared tracking
harness. The torn-line/replace/rewind warnings kept their pinned message
bodies with keyword-free prefixes. The retirement error itself is pinned
(ArgumentError mentioning "retired" and "luminosity="), alongside the
two-spelling byte identity and the observer-append rewind idempotence.


### The run artifact: one output file per task — closed 2026-08-18

The row as it stood when step 4 closed it:

| The run artifact: one output file per task | **steps 1-3 landed (2026-08-18); step 4 is the owner's retirement call** | Owner-decided design, recorded in [`design/run_artifact.md`](../design/run_artifact.md): one HDF5 artifact per task, one group per producer, with the probe/channel split (probes are PLACED -- moments, snapshots, BPM -- and gain `name` identities defaulting to provenance paths, closing the deferred BPM observer-identity scheme; channels are INTRINSIC and declared on producers -- `StrongStrongCollision`, the strong-beam specs, apertures). Independent per-dataset turn axes dissolve the mixed-IP row-drop machinery outright. The task owns the sink exactly once: open/append/replay/finalize, capacity batching as the default posture, a rows-valid-through-turn cursor per group for crash recovery (the text path's torn-line semantics, generalized), an optional live text mirror for `tail -f`. Producers and kernels are untouched -- sinks move, hot paths do not. Migration order per the note: container+cursor+luminosity channel (strong-strong first), then moments/snapshots/BPM as named views, then losses, with the current APIs as adapters until the owner retires them. *(Step 1 landed 2026-08-18: `RunArtifact` + `StrongStrongTask(...; artifact=obj_or_path)` -- `/luminosity/<label>` on independent per-collision turn axes (the mixed-IP whole-row drop rule measurably does not apply: disagreeing schedules keep their own evaluated turns, pinned), `/execution` with one appended row per execute!, the per-group rows-valid-through-turn cursor (torn tails truncated on reopen, pinned by an injected-tail test), append/replay per group, label-mismatch refusal, registry by artifact identity, and exact agreement with the text mirror where both write. Weak-strong luminosity, the probes (step 2) and losses (step 3) remain.)* *(Steps 2-3 landed the same day: `TrackingTask(...; artifact=...)` carries the per-strong-beam luminosity channel (positional labels until elements carry names), `/losses` rewritten whole per execute! from the cumulative record -- pinned equal to the loss log's datasets -- and the execution ledger with `current_turn`. Probes joined as NAMED VIEWS through the active-artifact scope: `MomentObserver(; name=...)`, `CoordinateSnapshotObserver(; name=...)` and `BPMObserver(...; artifact=true)` write row-matrix groups `/moments|snapshot|bpm/<name>` with per-group cursors, continuation and rewind pinned across three executions, name uniqueness enforced loudly, and a named probe without an artifact-carrying task refused. What remains is step 4 only: whether and when the standalone per-observer files retire behind the artifact -- the owner's call, plus the deferred niceties recorded in the note (s-position attributes on probe groups, element names for the weak-strong channel labels, the live text mirror as a first-class option).)* Prerequisites all landed: the luminosity unification (2026-08-17), the keyword retirement, and the weak-strong fresh-observer `append=true` fix (2026-08-18, pinned: a fresh observer continues an existing file across restarts with the replay-discard idempotence rule -- previously `append` was consumed only by the strong-strong planner and a fresh weak-strong observer truncated the history it was asked to continue). |

Step 4 (owner decision: "retire the old output one. Think about the read. We
need a convinence reader like read moment file as before."), in two halves the
same day. First the READ surface, so nothing retired before its replacement
could be read back: `MomentOutput(path; name=...)` reads a `/moments/<name>`
group with the full existing API (`read(out)`, `read(out, item)`,
`column_names`; `record_count` falls back to the data extent under the
cursor rule; `elapsed_time` in group mode errors pointing at the execution
ledger), plus ONE artifact handle — `read(TaskOutput(path), kind;
name=..., column=..., turn=...)` over :luminosity/:moments/:snapshot/:bpm/
:losses/:execution, with the bare `read(out)` returning the table of
contents and `read(out, :all)` the whole file (owner direction: one `read`
from discovery to data, keyword-selected, the `MomentOutput` ergonomics
generalized, replacing a first-cut per-product `read_*` family the same
day; the handle's first-cut name `TaskOutputFile` shortened to `TaskOutput`
on owner direction too). Buffering unified the same way (owner direction):
`RunArtifact(path; capacity=...)` is the ONE batching knob for the
row-shaped producers — the per-observer `capacity` keywords on
`MomentObserver` and `BPMObserver` retired (throwing the migration
pointer), the moment row buffer is sized from the artifact at prepare
(snapshots are the deliberate exception: a phase-space block is already
large and writes immediately per fire; its volume knobs are the schedule
and `npart`), and with it the
`capacity = 0` disables-output spelling retired (the harnesses keep
`OCTOPUS_MOMENT_CAPACITY=0` meaning "no moments" by folding it into their
disable flag; the plan-consistency validation's disabled-probe fixture
became a memory-only BPM). Then the WRITERS retired: the
text `LuminosityObserver` deleted outright (its registry/capacity/torn-line
machinery with it), `MomentObserver(path;...)`, `CoordinateSnapshotObserver(path;...)`
and `BPMObserver(...; path=...)` throw precise retirement errors naming the
artifact spelling and the reader (the name-form constructors build directly;
the moment/snapshot file machinery -- append-continue, execution slots,
byte-offset replay maps, per-file HDF5 init -- deleted), and
`TrackingTask(...; luminosity=)` / `loss_log=` throw the same class of error
(`_write_task_loss_log` deleted; per-particle loss slots now follow
`artifact !== nothing`; the crash path computes the reconciliation summary
best-effort so a crashed run's `/losses` still carries it). The metadata tree
guard forced full deletion of `LuminosityObserver` (a throwing constructor
cannot satisfy per-observer coverage); `MomentObserver`'s schema gained the
`moments` entry its report carries, BPM's schema swapped `path` for
`artifact`. Callers migrated: both examples and both harnesses (ONE
`<case>.h5` per run; the SS harness's `HARNESS_EXPORTS` interface now
publishes `artifact_path`, with the diagnostics benchmark consumer updated in
the same commit; `OCTOPUS_DISABLE_LUMINOSITY_OUTPUT` now drops the artifact
whole and errors on the contradictory moments-on combination unless
luminosity evaluation itself is off), six validation scripts (the
schedule-output validation rewritten against per-channel axes: pinned
`ip1 = [0, 100, 200]` with an evaluated NaN RETAINED, `ip2` on its own axis),
`Contracts.jl` (3 sites reading `read_luminosity` where text was parsed), and
the test suite: five text/file-machinery testsets deleted (SS text append,
phase-1 sink, torn/replace/rewind, LuminosityObserver capacity, MomentObserver
append table), the mixed-IP drop half deleted (the dissolution pin is the
artifact's), the U7-10 registry testset re-homed on the artifact (same
warn-once semantics, registered by artifact identity), the U7-4 extension-lie
pin kept as a reader-only test, loss tests migrated to `read_losses`, and the
schema pin advanced to `(:artifact,)`. Retirement errors are pinned for every
retired spelling ("retired" + "artifact" in the message), and
`:LuminosityObserver` is pinned absent from `names(Octopus)`. The writer-path
registry row's loss-log remainder closes with this: the artifact is the
registry's one writer, by artifact identity. Deferred niceties stay on the
open ledger: s-position attributes on probe groups, element names for the
weak-strong channel labels, a live text mirror as a first-class option.


### Task-level writer paths are outside the observer registry — closed 2026-08-18

The row as it stood at closure:

| Task-level writer paths are outside the observer registry | **open (2026-08-08 row remainder)** | The observer half of the truncating-writers row closed (LuminosityObserver/BPMObserver/CoordinateSnapshotObserver register with `_register_observer_path!`), but the task-level `.lum` path and the loss log (`write_loss_record`) are outside any registry, so an observer and a task — or two tasks — sharing a path collide with no signal. The open question is design, not mechanism: what object identity a task-level writer registers (the task? the plan?), which the observer-shaped registry does not answer. *(2026-08-17: the `.lum` half is CLOSED -- phase 1 landed and the path registers by observer identity; what remains here is the loss log only.)* Full record: the archive's "Three more truncating observer writers" row. |

Closed by the run artifact's step 4 rather than by answering the design
question: the loss log's standalone path retired (`loss_log=` throws; the
accounting lives in the artifact's `/losses` group), and the artifact — the
one remaining task-level writer — registers with `_register_observer_path!`
by ARTIFACT identity at first prepare, which answers "what identity does a
task-level writer register" for the only writer left. Pinned: a task
continuing across execute! calls is silent, a second artifact on the path
warns (the U7-10 testset, re-homed).


### `batch_mode` is not yet one keyword across the solvers — closed 2026-09-04

The row as it stood when it closed (state column updated):

| `batch_mode` is not yet one keyword across the solvers | **closed (2026-09-04)** | The soft-Gaussian now reads `batch_mode` on both backends, and the audit that followed shows the other three solvers do NOT yet make the keyword mean one thing. Measured, not assumed (`solver_option_schema` plus the call sites): **`PICPoissonSolver` and `GaussianPICPoissonSolver`** declare `batch_mode` CUDA-only and their CUDA routes read it, but their CPU collides schedule by their OWN rule -- `_pic_batchable(solver) && pool_workers > 1 && npairs > 1`, where `_pic_batchable` is `!_pic_source_slice_grid` -- so `PICPoissonSolver(batch_mode=:sequential)` on CPU still batches. That is declared (the schema says CUDA-only) and warned about, but only at TASK level: `_preflight_solver_configurations!` is called from `_execute_strong_strong_task!`, so a direct `collide!` on CPU accepts the request and ignores it in silence, which is the shape the public-option rule forbids. **`SpectralPoissonSolver`** has no `batch_mode` at all, and its two backends disagree by construction: the CPU collide calls `collision_pair_batches` unconditionally (`spectral.jl`), the CUDA collide walks `_slice_collision_order` at both of its sites (`spectral_cuda.jl`) -- the mirror image of the soft-Gaussian's old asymmetry, and nothing anywhere lets a caller choose or even observe which they got. The landing shape follows the owner's reuse rule: widen `batch_mode`'s scope to `(CPUThreadsBackend, CUDABackend)` on the two PIC solvers and have their CPU routes honour `:sequential` (with `_pic_batchable` remaining an independent constraint, since `:source_slice` shares mesh bounds across pairs and cannot batch whatever is asked); give spectral the same keyword and a CUDA wavefront route, or state in the schema why it cannot have one. Each move needs the receipt both backends emit (the soft-Gaussian's `:gaussian_pair_schedule` is the worked example, and the reason is mechanical: `_solver_contract_receipt_carries` filters by backend BEFORE it matches the consumer name). Precedent and measurements: [`history/soft_gaussian_wavefront_cpu_2026_09_04.md`](history/soft_gaussian_wavefront_cpu_2026_09_04.md), whose "device-side check that nearly disappeared" section is the trap to expect on each move: widening an option's `supported_backends` used to remove it from `SolverOptionEffectivenessContract`'s device half, and the filter that did that was fixed the same evening -- so a PIC/gpic widening should now KEEP its CUDA check, and the metric to watch is `cuda_options_checked` (10 against `cuda_only_options` 9 today; it must rise, not stay put). Two more things this row's work will meet: the CPU PIC/gpic collides already emit `:cpu_pic_pair_schedule` with a `schedule=` field, so the receipt exists and needs the mode added rather than inventing one; and a bit-identity pin is owed either way, since the whole claim of a batched schedule is that `collision_pair_batches` preserves each slice's own collision order. |

Closure (record: [`batch_mode_one_keyword_2026_09_04.md`](batch_mode_one_keyword_2026_09_04.md)):
one keyword, one meaning, every solver, both backends. The two PIC solvers'
CPU pair loops read `batch_mode` beside the mesh constraint
(`_pic_batching_requested = _pic_batchable && batch_mode === :wavefront`),
their schema entry names both backends with `dependencies=(:interaction_grid,)`
and the cross-backend consumer `:pic_pair_schedule` (the CPU receipt renamed
from `:cpu_pic_pair_schedule`, the CUDA routes now emitting it beside
`:cuda_pic_algorithm`); the spectral solver gains the field, declared CPU-only
with the structural reason (one device workspace, no batched field solve) and
`dependencies=(:longitudinal_kick,)`, its CPU 6D loop gains a sequential route
and BOTH routes fold luminosity by collision position -- which moves the
spectral 6D luminosity by one to three last bits against the pre-change
worktree at six of ten measured cases, coordinates unmoved everywhere, thread
invariance kept. Every route's receipt has one shape (`batch_mode` = what
ran, a literal per branch; `requested` = the field; plus counts), pinned by a
tripwire derived from `_solver_contract_types()`. Measured: `:sequential` == `:wavefront` bit for bit
on PIC, gpic, spectral (6D and transverse) and the soft-Gaussian at 1 and 4
workers, receipts asserting the batched arm batched (25 pairs, 9 batches,
widest 5); CUDA receipts on all eight routes; `SolverOptionEffectivenessContract`
passed with 73 CPU / 10 CUDA options, `cuda_only_options` 9 -> 7 -- the row's
"cuda_options_checked must rise" was a mis-prediction (the two PIC options
changed bucket, so 10 stays 10) and the suite now asserts the derived identity
instead. `_spectral_collide_longitudinal!` lost its `Core.Box` and left the
sweep's allowlist.

### Rows retired by the crab-cavity noise audit fix batch — closed 2026-10-16

The owner-decided fix batch of the 2026-10-16 neighbour audit's open items
(record `crab_cavity_noise_audit_fixes_2026_10_16.md`) retired nine rows of
`docs/todo.md`; each is reproduced here as it stood, followed by its closing.

#### The run artifact has no cross-process exclusion

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit S5-2)** **(medium; owner)**; notes: A second process opens a path another process holds and succeeds; two processes writing one path both finish with one run's output silently gone. Owner: a lock-file sentinel or a documented single-writer rule.
- Closed 2026-10-16 by fix unit A (branch `fix-artifact-lock`, 02312b8): a sidecar lock `<path>.lock` (`O_CREAT | O_EXCL`, one line `host= pid= since= task=`) taken in `prepare_run_artifact!` before `h5open` for fresh and append opens and released with the file on every success and crash path; a second writer is refused by name with the held line and the remedy, no automatic takeover; readers never lock and are lock-aware (one `@info` naming the writer and the cursors, one retry of a failed open). Measured before the decision: a reader in a second process saw the last flushed state while the writer held the file (2880 of 3000 rows). Pinned by "Run artifact exclusion and seed provenance: the sidecar lock, lock-aware readers, the ledger's rng columns": red on 8ace18b (16 pass, 11 fail, 13 error of 40: both writers "did not throw", the reader's file truncated), green after (56 of 56).

#### The artifact records neither the global RNG seed nor the method

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit S5-4)** **(owner)**; notes: After `set_global_rng!` between windows the file's only seed mention (a table's canonical name) contradicts the seed that drew the same slot group's white columns. Owner: ledger columns `rng_seed`, `rng_method` per `execute!`.
- Closed 2026-10-16 by fix unit A: the `/execution` ledger carries `rng_seed::UInt64` and `rng_method::String` per `execute!`, the six columns one table `_RA_LEDGER_COLUMNS` shared by creation, the row append, the continue-check and the reader; `append=true` onto a ledger lacking a column is refused by name (the file predates the columns), old files still read with the missing columns as `nothing`. Two windows with `set_global_rng!(21, :philox)` then `(22, :splitmix)` read back `[21, 22]` and `["philox", "splitmix"]`. Same testset as the row above.

#### A resolved `SpectralNoise` table does not follow `set_global_rng!` between windows

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit U3-2)** **(owner)**; notes: The live rules honour a seed change from the next `execute!`; a spectral table keeps the seed it was compiled with, with no warning at `execute!` (the receipt's canonical name is the only evidence). Owner: a warning when the table's seed differs from the global seed, or a re-synthesis switch.
- Closed 2026-10-16 by fix unit B (branch `fix-seed-digest`, 74696a6), owner decision "warn, the table stays frozen": `TurnTable.resolved_seed` (set only by `_resolve_turn_rule`) and `_warn_resolved_seed_drift` at every `execute!` of both task kinds after the window check, one `@warn` naming each table's element, slot, synthesis seed and digest, the global seed, that the series are unchanged, and how to re-synthesise; the S5-1 pin now expects the warning. Pinned by "Turn modulation at execute!: the global-seed drift warning for resolved spectral tables and the equal-digest check over the resolved line": red on 8ace18b (24 pass, 8 fail), green after (44 of 44).

#### An `execute!`-time equal-digest check over the RESOLVED turn-modulation provenance

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit U1-6, S3-2, U3-3, U7-2, S5-3)**; notes: A `SpectralNoise` on one element and its offline twin (`spectral_turn_table` with the same seed, `rng_id`, slot, spectrum, sigma, band, turns) on another compile to bit-identical tables and neither constructor warning fires, because both sharing checks run on the spec layer before resolution; at the harness's 2-turn default the spectral tables degenerate to one Nyquist bin and three of the four phase slots across the two cavities are identical, unwarned. Fix: re-check digests over the compiled runtime elements when the task compiles its line.
- Closed 2026-10-16 by fix unit B: `_warn_resolved_duplicate_tables` at the compile-cache fill (the strong-strong task at the fill that leaves both caches current) over the resolved slots of every line, a digest on two or more distinct modulated elements warning once per digest with both sites named, one table on two slots of one element silent (D4), one spec placed twice worded as a placement; the walk `_each_modulated` joined the suite's wrapper-walk tripwire. The harness synthesises its spectral tables over `max(turns, 256)` turns (U7-2): the 2-turn smoke run went from 16 few-bins warnings and three identical slots of four to zero warnings and eight distinct digests; its 2-turn `CRAB-NOISE` realised fields change, runs of 256 turns or more are bitwise unchanged. Same testset as the row above.

#### `rng_id = 0` and stream claims are not one policy across consumers

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit S1-1, S1-2, S1-5, S1-6, S1-7)**; notes: `BPMObserver(rng_id=0)` draws on stream 0 while `Beam`, `LumpedRadSpec` and the rules read 0 as "assign a fresh stream"; a raw `ElementSpec{:lumped_radiation}` reaching `compile_runtime` without a positive id draws on stream 0; the BPM narrows `UInt64` ids to `Int` (`typemax(UInt64)` is an `InexactError`, `typemax(Int64)` poisons every later auto id); under one explicit id and seed the spectral class shares cells with the three older classes exactly as the key layout predicts, with no cross-class warning; the registry detects no collision of an explicit id chosen after a fresh one (row 34). Fix: one id policy, one claim path, one sharing check across classes.
- Closed 2026-10-16 by fix unit C (branch `fix-rng-policy`, 80cf952), owner decision "warn, never refuse": `rng_id = 0` assigns a fresh stream at construction for every consumer (`BPMObserver` field `UInt64`, keyword `rng_id::Integer = 0`; a `:lumped_radiation` spec still carrying 0 at compile is refused by name rather than drawing on stream 0, because a stream assigned at compile would move on a knob recompile); ids are `UInt64` everywhere; the registry keeps a holder table beside the counter and `claim_rng_id!(id; consumer)` warns once per (id, class) on an explicit claim of an auto-assigned id and on cross-class sharing, same-class reuse silent; `next_rng_id!` never collides and throws by name when exhausted. Pinned by "One rng_id policy: zero assigns a fresh stream everywhere, ids are UInt64, the registry warns on an explicit claim of an auto-assigned id and on cross-class sharing": red on 8ace18b (12 pass, 20 fail, 2 error), green after (34 of 34); a no-abort full lane on the unit's tree green (338 rows) with 17 legitimate registry warnings from literal ids across unrelated testsets; four strict silence pins moved to fresh ids.

#### An explicit `rng_id` colliding with an earlier fresh id is undetected

- Row as it stood: state **open (2026-10-14, the crab-noise campaign)**; notes: `claim_rng_id!` (`src/math/counter_rng.jl`) is a high-water mark: an explicit id advances the auto-assign counter past itself so `next_rng_id!` never reissues it, but the reverse order -- a fresh (`rng_id = 0`) consumer built first receives id k and an explicit `rng_id = k` is chosen afterwards -- raises nothing, and the two consumers draw the same stream; the docstring says so, and the duplicate-stream warnings (`_warn_duplicate_radiation_streams`, the task's turn-modulation warning) compare consumers of one class only. The crab-noise example sidesteps it by hand-numbering every id (beam 1, radiation 2, tccb 10 + slot, tcca 20 + slot). Shape: a registry of issued ids consulted by `claim_rng_id!`, warning or refusing by name on a collision, with a regression test that builds a fresh consumer and then an explicit one with its id.
- Closed 2026-10-16 by fix unit C: the registry remembers which ids it auto-assigned, and an explicit claim of one warns by name (the auto holder's class, the remedy: an id above the counter, or 0 for a fresh stream). Pinned in the unit's testset (explicit after auto warns; explicit then auto never collides).

#### BPM observer and radiation can share an `rng_id` unwarned

- Row as it stood: state **open (pre-existing; found 2026-10-13 in the turn-modulation audit, U7-7)**; notes: The BPM's second reading of a turn (occurrence 1) draws the cells radiation particle 1 reads (components 1-2) on a shared id; occurrence 0 is safe; radiation, a rule and a BPM all on id 3 build with no warning because both duplicate-stream warnings compare within a class. Needs a user-chosen shared id and more than one reading per turn. Shape: one cross-class duplicate-id warning at task construction; re-keying the BPM into its own component band would re-key recorded fixtures.
- Closed 2026-10-16 by fix unit C: an explicit id already explicitly held by another consumer class (beam, lumped radiation, turn-modulation rule, BPM observer) warns at the second claim, naming both classes. Pinned in the unit's testset (radiation and BPM on one explicit id warn; two beams on one id stay silent).

#### The crab cavity's numeric type follows `frequency` alone; the two modulated kinds disagree on Float32

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit U2-1, S2-2, S2-3)**; notes: `T = typeof(float(frequency))` narrows Float64 strengths and phases to Float32 for a Float32 frequency and refuses a non-Float64 strength, while the RF cavity compiles Float32 parameters to a Float64 runtime (its documented Float64-table-on-Float32-cavity refusal is unreachable) and a Float32 beam through it narrows silently on CPU but fails on CUDA with an `InvalidIRError`; the Float32 CPU/CUDA agreement of a modulated crab cavity (up to 68 Float32 ulp) is pinned nowhere. Owner: the promotion and precision policy of the modulated elements.
- Closed 2026-10-16 by fix unit D (branch `fix-precision`, 5e847b9), owner decision "Float64 floor and refuse a mismatched beam": `ThinCrabCavitySpec{N}` promotes `frequency`, `strengthX`, `strengthY` and `phase` over the Float64 floor (`_linear_map_eltype`, the siblings' rule) and `ThinCrabCavitySpec{N,T}` is the deliberately typed form; a trait `_required_beam_eltype` declared by the two cavities and the radiation element is read once at `_runtime_entries` and per strong-strong line, refusing a beam of another element type by name with both types and the kind's remedy; the RF cavity's unreachable refusal documented. The typed Float32 crab cavity agrees CPU/CUDA within 2.0 Float32 ulp (pinned at 1024); the Float64 digests of the three kinds are bitwise unchanged. Pinned by "Precision policy of the modulated cavities and the radiation element: the Float64 floor and the by-name refusal of a mismatched beam": red on 8ace18b (3 pass, 34 fail, 2 error), green after (100 of 100); `validation/tracking_backend_consistency.jl` with the GPU contract 6 of 6.

#### Float32 beams through Float64 radiating elements

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit S1-9)**; notes: A Float32 beam through a Float64 `LumpedRadSpec` narrows silently on CPU and fails on CUDA at kernel compile (`InvalidIRError`, `jl_f_tuple` in `fusedTrack`). Fix: a compile-time precision check that refuses by name (one rule with the row above).
- Closed 2026-10-16 by fix unit D: the same by-name refusal covers `LumpedRad` (a Float32 beam through the Float64 element narrowed on the CPU and failed at CUDA device compile; now refused before any turn on both). Measured for the record: every other kind narrows on the CPU and 12 of 31 fail on CUDA, which is the new owner row.

### Rows retired by the crab-cavity noise audit fix batch 2 — closed 2026-10-16

The second owner-decided batch (record `crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`)
retired twenty-two rows of `docs/todo.md`: the three owner decisions, the audit's
small rows and the first batch's follow-ups; each is reproduced as it stood, followed
by its closing.

#### Artifact options under `TrackingTask` reach no receipt; the strong-strong output receipt reports the request as resolved

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit S4-1, S4-2, S4-3, S4-10)**; notes: Under `TrackingTask` none of `append`, `capacity`, `record_turn_modulation` reaches a receipt (the declared consumers are reachable only from `StrongStrongTask` or with a `MomentObserver`); the `:strong_strong_output` receipt carries the REQUESTED values and `configuration_report` calls them `:resolved`; `CoordinateSnapshotObserver` declares `:observer_output` and never records it, `BPMObserver`'s receipt carries neither `artifact` nor `capacity`; `TrackingTask` accepts `artifact` and `loss_report` as public keywords with no schema entry and no output receipt (the concrete instance of row 63). Fix: one output receipt per task kind carrying what the artifact resolved (Lesson 11 shape).
- Closed 2026-10-16 by fix batch 2, unit E (branch `fix-artifact-receipts`, c2c3228): the artifact records its own `:run_artifact_output` receipt once per `execute!` after its last refusal (task kind, path, `append` beside `continued`, `capacity`, `record_turn_modulation` beside `recording`, `execution`), true under both task kinds; each kind records its output receipt after the prepare (`:tracking_output`, new, with `artifact`, `channels`, `loss_report`; `:strong_strong_output` moved after the prepare); `tracking_task_option_schema` gains `artifact` and `loss_report`; the snapshot, BPM and moment receipts carry the fields their metadata names; the option-to-receipt pairing is derived (`_output_receipt_gaps`) and checked by the effectiveness contract (no gap). Pinned by "Run artifact receipts and slots: ...": red on ac3fbb2 (10 pass, 6 fail, 7 error of 23), green after (204 of 204). Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### Hand-copied artifact vocabularies without tripwires

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit S4-5, S4-8, S4-9)**; notes: The slot `kind` vocabulary "white, pink or table" is hand-copied in four places with no tripwire to `_rule_kind` (a non-resolving new kind round-trips unvalidated); `_RA_KINDS` lists the seven product groups by hand; the `:turn_modulation` receipt's shape is pinned at the slot entry only and the walk's docstring documents the pre-`beam` entry. Fix: derive each from its source and pin it.
- Closed 2026-10-16 by fix batch 2, unit E: `_rule_kind` declared on the rule types so `_turn_rule_kinds()` derives the slot-kind vocabulary from the `AbstractTurnRule` tree (the reader warns by name on a kind outside it, every text naming the vocabulary pinned to it); one table `_RA_GROUPS` from which `_RA_KINDS` and the named kinds derive, pinned against a seven-producer run; the `:turn_modulation` receipt pinned at its three levels and the walk's docstring corrected. Same testset. Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### `append=true` onto a non-HDF5 file surfaces HDF5's own message

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit S5-7)**; notes: The by-name refusal ("is not a run artifact ...") is unreachable because `h5open` fails first. Fix: probe the format before opening.
- Closed 2026-10-16 by fix batch 2, unit E: `HDF5.ishdf5` is probed before the open and the by-name refusal is reached. Same testset. Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### An artifact refused inside `prepare_run_artifact!`'s body still registers in the in-process path registry

- Row as it stood: state **open (2026-10-16, fix batch unit A)**; notes: Registration precedes the body's refusals (label mismatch, provenance mismatch), so a refused writer stays registered as live until the process ends; harmless today (the sidecar lock is taken before registration, so the refused writer holds no lock) and pre-existing. Fix: register after the last refusal, with a pin.
- Closed 2026-10-16 by fix batch 2, unit E: the registry is written after the prepare body's last refusal (the sidecar lock stays first), pinned. Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### Whether the artifact writer rolls back a partial `/turn_modulation` slot on a write error

- Row as it stood: state **open (owner item of the 2026-10-13 stage 3-4 audit, U5-2; restored 2026-10-16 by the crab-noise neighbour audit, U8-9)**; notes: Listed among the owner items in `history/turn_modulation_stages3_4_2026_10_13.md` section 6.6 and dropped from this ledger. Since 2026-10-16 the writer runs every refusal before the first group is created (U5-3, U5-6), so only a mid-write HDF5 error can leave a partial slot. Owner: roll back, or document the partial slot as a crash artefact the reader reports.
- Closed 2026-10-16 by the owner's decision (fix batch 2, unit E): the reader reports, no rollback. Each slot group carries a cursor `elements_valid_through` (0 before the first element group, advanced after each complete element, series dataset included); the public readers read a partial slot as far as the cursor with one warning and never error; `append=true` onto such a file is refused by name; `docs/design/turn_modulation_record.md` documents the partial slot as the crash artefact it is. Pinned with a partial slot built through HDF5 directly. Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### Once-per-`execute!` walks over heterogeneous tuples, and the recorder's unsized buffers

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit U9-4, U9-5)**; notes: `_physics_line`, `_strong_beams_of`, the turn-modulation walks, `prepare_line_observers!` / `_finalize_line_observers!` and the strong-strong physics-line and observer walks each box the whole entries tuple per element (about 1.1 MB per `execute!` on an eight-type line of 40 elements; 85 kB per call per strong-strong walk): harmless for one long call, a cost for turn-by-turn or short-chunk execution. The recorder's row buffers grow by doubling, about 580 B per turn averaged. Fix: `@generated` unrolls as `_update_line_unrolled`, and `sizehint!(buf, capacity * ncols)`, each with a pin.
- Closed 2026-10-16 by fix batch 2: unit F unrolled the eleven once-per-`execute!` walks with literal indices (each walk 185-206 kB to 0-32 B on the eight-type line of 40 elements; the fast path 1,245,392 to 97,792 B and the general path 1,820,560 to 103,632 B per `execute!`; the strong-strong line walks 38,736 to 12,064 and 26,704 to 32 B), pinned with stated margins; unit E `sizehint!`ed the recorder's row buffers to `capacity * ncols` with a hook-level pin. Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### The `:turn_modulation` and `:tracking_turn_timing` receipts are recorded before three refusals

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit U3-6)**; notes: The hidden-strong-beam refusal, the `:fused`-on-CUDA refusal and `prepare_run_artifact!`'s refusals can stop the run after the receipts were recorded, so a receipt can describe a run that tracked no turn. Fix: record after the refusals, or stamp the receipts with the turns tracked.
- Closed 2026-10-16 by fix batch 2, unit F (branch `fix-tasks-walks`, e984040): `_record_tracking_receipts!` records both receipts after the refusals on both task kinds; a refused run leaves none. Pinned by "Tasks and turn modulation follow-ups: ...": red on ac3fbb2 (42 pass, 46 fail, 6 error of 94), green after (108 of 108). Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### The duplicate-stream warning says "on different elements" for one spec placed twice

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit U8-16)**; notes: Unchanged since the stage 3-4 audit observed it (its section 6.7), and the equal-digest warning adopted the phrase. Fix: count placements, not elements.
- Closed 2026-10-16 by fix batch 2, unit F: the warning counts placements and is worded for them. Same testset. Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### Two warnings for one cause: a table pair the constructor names is named again at compile

- Row as it stood: state **open (2026-10-16, fix batch unit B)**; notes: One spec placed twice, or two offline copies of one table, warn at task construction and again when the resolved line is checked at the compile-cache fill; both docstrings say so. Fix: the resolved check skips the pairs the constructor already reported (a per-task memo of reported digests), with a pin that the SpectralNoise-beside-offline-twin case still warns exactly once.
- Closed 2026-10-16 by fix batch 2, unit F: the resolved-line check skips the pairs the constructor already reported; the SpectralNoise-beside-offline-twin case warns exactly once (pinned); batch 1's unit B pin now expects silence at `execute!` for a spec placed twice. Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### The hidden-aperture warning misses an aperture inside a bare `BeamLine` placed in a task tuple

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit S3-1)**; notes: The line compiles whole into a `CompositeLine`; the aperture's kill is then reported as unattributed by a message saying nothing was collimating. Fix: descend bare `BeamLine`s in the hidden-aperture walk.
- Closed 2026-10-16 by fix batch 2, unit F: the hidden-aperture walk descends bare `BeamLine`s; the warning fires and the kill is attributed (pinned). Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### Spectral preset name clash and the mutable `TurnTable.offsets`

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit U1-7, U1-8)**; notes: A custom spectrum labelled with a preset's name (`"flat" => f -> 1/f`) yields the preset's canonical name; `TurnTable.offsets` is a mutable `Vector` exposed as a field while `digest` and `name` are frozen at construction, so mutating it desynchronises the provenance. Fix: refuse preset labels on custom functors; freeze or copy the offsets.
- Closed 2026-10-16 by fix batch 2, unit F: a preset's name on a custom spectrum functor is refused by name; the table holds a private copy of its offsets, so mutating the caller's vector after construction changes nothing (pinned). Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### Stream-id registry follow-ups: holder memory and an explicit `typemax(UInt64)`

- Row as it stood: state **open (2026-10-16, fix batch unit C)**; notes: The holder table keeps one entry (about 30 B) per auto-assigned consumer for the life of the process (a million consumers hold about 30 MB); an explicit claim of `typemax(UInt64)` raises the counter to the top so the next automatic assignment throws by name until `reset_rng_id_counter!`; `BPMObserver(rng_id=nothing)` is a MethodError (no caller used it); row 40 (negative ids) unchanged. Fix: bound the table (auto ids below the counter need no entry once no explicit claim can precede them) and skip explicit ids in the automatic sequence instead of raising the counter.
- Closed 2026-10-16 by fix batch 2, unit F: the registry keeps a fixed 64 kB ring for automatic ids plus one entry per distinct explicit id (0 B per automatic assignment, was 132.6 B); the automatic sequence skips explicit claims instead of jumping past them, so `typemax(UInt64)` stays claimable and the sequence continues; beyond 65536 automatic assignments an explicit claim of an old automatic id warns without the holder's class (the message says so); the suite's fresh-id convention is `Octopus._unheld_rng_id(...)`. Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### `claim_rng_id!` turns a negative id into an `InexactError`

- Row as it stood: state **open (2026-10-13, turn-modulation audit U7-6, the shared path)**; notes: The rule constructors `WhiteNoise`/`PinkNoise` now refuse a negative or non-`Integer` `rng_id` with an `ArgumentError` (fixed in the stages 3-4 batch), but the shared `claim_rng_id!` path still converts through `UInt64`: `rng_id = -1` on `LumpedRadSpec` and `BPMObserver` is an `InexactError`. Shape: an `id >= 0` check throwing an `ArgumentError` inside `claim_rng_id!`, covering every consumer; the regression test lands with the fix.
- Closed 2026-10-16 by fix batch 2, unit F: a negative or non-integer id is refused by name at the registry and at `LumpedRadSpec`, which no longer converts before the registry. Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### Crab cavity `realize` / `update` allocates for 33 or more harmonics

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit U1-2)**; notes: A crab cavity of 33+ harmonics allocates 1.1-2.6 kB on every `realize` and `update` (the `ntuple` closures past the compiler's unrolling threshold); the allocation-free contract pins small N only. Fix: an `@generated` unroll as `_update_line_unrolled`, or a pinned threshold in the contract.
- Closed 2026-10-16 by fix batch 2, unit G (branch `fix-elements-validation`, e9a3c3d): the `(dphi..., d...)` splat past `max_tuple_splat = 32` (through `_apply_iterate`) replaced by `_slot_concat`; 0 B at N = 16 to 64 (was 2176 and 1360 B). Pinned by "Elements and scripts follow-ups: ...": red on ac3fbb2 (33 pass, 40 fail of 73), green after (73 of 73). Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### The shared thick drift's `z` update cancels `L` against a number near `L`

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit U2-4)**; notes: In the RF cavity's `L != 0` drift-kick-drift path the tracked `z` agrees with the closed formula to 67.7 ulp only (CPU and CUDA bitwise identical); the gap is `_lattice_drift(::Val{false})`'s `z + L - (1 + pz)/ps0 * L`. Physically negligible; `z - ((1 + pz)/ps0 - 1) * L` would recover the ulps for every thick element and needs the symplecticity and backend cases re-run.
- Closed 2026-10-16 by fix batch 2, unit G: `z - ((1 + pz)/ps0 - 1) L` with `px^2 + py^2` fused through `fma` (`_pt2_fused`) so CPU and CUDA round alike; worst 0.50 ulp over 101 particles and three lengths (was 6469), the thick RF cavity's `z` 94.8 to 1.20 ulp with `pz` unchanged; pinned at 1 ulp against BigFloat (drift) and 4 ulp (thick cavity); the `Patch` element's own copy of the formula made cancellation-free too (bitwise equal to `DriftSpec`, the reference particle exactly `z = 0`); the surveyed-cavity CPU/CUDA pin re-derived (first pass bitwise, 64 turns within 16 ulp: its "bit for bit" had held for `z` only). The curved drift, `_lattice_bend` and the solenoid keep the old form (new row). Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### The backend-consistency script covers neither cavity with a rule

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit S2-1)**; notes: `validation/tracking_backend_consistency.jl`, which the Verification Matrix names for CUDA-reachable element code, has no modulated crab or RF cavity case; the campaign's device conversion is verified by the suite's identity testset only. Fix: add both modulated cases to the script.
- Closed 2026-10-16 by fix batch 2, unit G: a modulated crab cavity and a modulated RF cavity (white and table rules, fixed seed) in `validation/tracking_backend_consistency.jl`; CUDA active: CPU/CPU 0, CPU/GPU 6.3e-16. Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### The registry snapshot never lists `example_catalog()` entries

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit S4-7)**; notes: "## Examples" lists the `AbstractExample` subtypes only, so the crab example and every catalogue entry are absent from `docs/registry_snapshot.md` and `summarize_registry().examples`. Fix: consult `example_catalog()` in `build_registry`.
- Closed 2026-10-16 by fix batch 2, unit G: `example_catalog()` feeds `build_registry`, the snapshot's Examples section and `summarize_registry().examples` (five entries; `docs/registry_snapshot.md` regenerated and committed; pinned). Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### The harness's `CRAB-NOISE` line echoes parsed variables and omits the CUDA device

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit U7-3, U7-4)**; notes: `kbb_scale`, `radiation`, `chrom`, `table_file` and `seed` are echoes of the parsed environment, not readbacks of anything the run recorded, so `verify_receipt` in the validation checks the request against itself; `OCTOPUS_CUDA_DEVICE` reaches the policy but no output. Fix: read the fields back from the receipt and the artifact; record the device.
- Closed 2026-10-16 by fix batch 2, unit G: `kbb_scale`, `radiation`, `chrom`, `table_file` and `seed` are read back from the receipts and the artifact (the header says which fields are readbacks), `device=<n|NA>` is printed, `OCTOPUS_CUDA_DEVICE` without the GPU switch is refused; the validation's parser and `verify_receipt` follow; the 2-turn CPU line differs from before only by the device field. Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### The MPI harness testset hand-copies the harnesses' default seed

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit U6-6)**; notes: `seed_dir = joinpath(outdir, "123456789")` (test/runtests.jl, the multi-process harness testset) copies every harness's default seed; a harness that changes its default fails the pin with no message naming the seed. Fix: expose the default seed from the harnesses and derive it.
- Closed 2026-10-16 by fix batch 2, unit G: each harness exposes `HARNESS_DEFAULT_SEED` and the multi-process testset derives it; the pin's message names the seed. Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### The ownership tripwire derives the wrapper set by the field name `inner`

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit S3-3)** (information); notes: A future wrapper holding its subject under another field joins no walk check; the design asked for derivation from the subtypes that forward `track_particle`.
- Closed 2026-10-16 by fix batch 2, unit G: derived from the `AbstractTrackOp` subtypes that forward `track_particle` (`_forwarding_track_ops`), pinned both ways against the known wrappers and a synthetic non-forwarding type. Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### Float32 beams through the other element kinds narrow on the CPU and fail at CUDA device compile

- Row as it stood: state **open (2026-10-16, fix batch unit D; owner)**; notes: Measured over every registry example with a Float32 beam, one turn: CPU 31 of 31 kinds run with the coordinates narrowed on store; CUDA 19 run and 12 fail with `InvalidIRError` (drift, quadrupole, sextupole, octupole, multipole, sbend, `:line`, both strong beams, the accelerating cavity, before the fix also the RF cavity and radiation). The by-name refusal of a mismatched beam covers the two modulated cavities and the radiation element only (`_required_beam_eltype`), and the Lorentz boost still types itself from its angle. Owner: generalise the refusal, convert the elements to the beam's precision at compile, or keep the narrowing as the documented standing behaviour (`current_runtime.md`).
- Closed 2026-10-16 by the owner's decision (fix batch 2, unit H, branch `fix-precision-all`, b754439): one rule, refuse every mismatch. `_required_beam_eltype` is derived from the runtime's one `T <: Number` type parameter for every kind (wrappers answer with what they hold); every kind has `Spec{T}(...)` and `Spec(; numeric_type = T, ...)`, the key declared once in `_PLACEMENT_PARAMS` and checked by the effectiveness contract (500 to 530 checked); the refusal names the kind's typed forms. After, over 31 kinds with a Float32 beam: the Float64 example refused by name on CPU and CUDA for 30 (the marker, with no numeric parameter, runs), the Float32 typed form runs on both backends for 31 of 31, no `InvalidIRError`; the typed Float32 strong beams compile on CUDA with the kick and drift literals in the working type, the Float32 CPU/CUDA bit-identity pinned as before. Pinned by "One precision rule: ...": red on ac3fbb2 (48 pass, 95 fail, 12 error), green after (627 of 627, CUDA active). Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

#### The frozen stage 0 relative-strength record still says "in progress"

- Row as it stood: state **open (2026-10-16, crab-noise neighbour audit U8-7)** **(owner)**; notes: `history/crab_cavity_noise_relative_strength_2026_10_15.md` carries "Status: in progress 2026-10-15" and "Not verified: CI on this tree, which is not pushed"; the push (c070750) and CI run 454 are recorded in its siblings only. History is frozen: the addendum its siblings carry needs the owner's word.
- Closed 2026-10-16 by the owner's decision (fix batch 2): a dated addendum appended to `history/crab_cavity_noise_relative_strength_2026_10_15.md` (landed as f7cfe6a, pushed 2026-10-15 as c070750, CI run 454 green), the body verbatim. Record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`.

### Rows retired by the crab-cavity noise audit fix batch 3 — closed 2026-10-17

The third batch (record `crab_cavity_noise_audit_fixes_batch3_2026_10_17.md`) retired the
follow-up rows of batch 2 and one row the first batch had fixed without retiring; each is
reproduced as it stood, followed by its closing.

#### Which cross-backend quantities are bitwise and which are 1-ulp class is stated nowhere

- Row as it stood: state **open (2026-10-16, fix batch 2 unit G; owner note)**; notes: The RF kick's `pz` differs by 1 ulp between CPU and CUDA per pass (its `sin`), while `z` through the drift is now bitwise; the surveyed-cavity pin's "bit for bit" had held for `z` only. A stated list (per element kind and quantity: bitwise, or the ulp class and why) would make such pins derivable instead of lucky. Owner: where the list lives (`current_runtime.md` backends section or the backend-consistency script's header).
- Closed 2026-10-17 by fix batch 3, unit I (branch `fix-backend-class`, 9a4e3d6): one declared source per runtime op type, `_cross_backend_rounding(op) -> CrossBackendRounding` (a class per coordinate: bitwise, ulp or untouched; an `ulp_bound`; a `why`), checked by a CUDA-active measurement tripwire over every registry example, consumed by the backend-consistency script's per-kind arm (33 instances within their classes) and by the formerly observational surveyed-cavity pin, documented in `current_runtime.md`, `guides/elements.md` and the script's header. The measured rule: the device compiler fuses `a*b + c` into one FMA, so a coordinate is bitwise only where no fusable product-sum touches it, and the two libms differ by 1-3 ulp on transcendentals; three declarations lost to the measurement and were changed. Pinned by "Cross-backend rounding classes declared per kind and checked by measurement, and the marker completes the one precision rule": red on c061088 (8 pass, 16 fail, 9 error of 33), green after (180 of 180). Record `history/crab_cavity_noise_audit_fixes_batch3_2026_10_17.md`.

#### An untyped marker in a Float32 line keeps Float64 frame changes

- Row as it stood: state **open (2026-10-16, fix batch 2 unit H; information)**; notes: The marker has no numeric parameter, so the one precision rule cannot refuse it and its frame changes stay Float64 inside a Float32 line (promoted and narrowed per particle). Refusing it would need the marker to declare a type the owner's decision does not give it; stated in `current_runtime.md`.
- Closed 2026-10-17 by fix batch 3, unit I: `Marker{M,T}` carries its type, `MarkerSpec{T}` and `numeric_type` with the Float64 floor, its wraps built in its type, an untyped marker in a Float32 beam refused by name like every kind; no kind lacks a type now (the two containers answer with what they hold). Same testset. Record `history/crab_cavity_noise_audit_fixes_batch3_2026_10_17.md`.

#### `_strong_strong_physics_line` still boxes its 42 result elements

- Row as it stood: state **open (2026-10-16, fix batch 2 unit F)**; notes: The walk itself is unrolled (26,704 to 32 B for `_line_observers`), but the physics-line result tuple is built through a boxed vector, 12,064 B per call on the 41-element pair. Once per `execute!`; a `@generated` result builder would make it 0 B. Low.
- Closed 2026-10-17 by fix batch 3, unit J (branch `fix-ss-physics-line`, 465dfb5): `StrongStrongBlocks <: AbstractVector{Any}` carries the blocks with the line's physics and observer tuples built once per compilation, the two walks field reads: 12,064 B and 32 B per call to 0, `execute!(turns = 1)` on the nine-type pair 507,088 to 386,880 B, the fingerprint identical; refresh on a knob assignment and on a spec mutation pinned. Pinned by "The strong-strong physics line and observer tuples are cached per compilation and cost nothing per execute!": red on c061088 (19 pass, 1 fail: 12064 <= 64), green after (20 of 20). Record `history/crab_cavity_noise_audit_fixes_batch3_2026_10_17.md`.

#### `prepare_run_artifact!` refusing empty recorder columns leaves a phantom ledger row

- Row as it stood: state **open (2026-10-15, observed at the stage 1 review of `design/turn_modulation_record.md`, F4; not reachable through `execute!`)**; notes: The refusal by name of `prepare_run_artifact!` called with provenance but default empty recorder columns fires after the ledger row was appended, so the closed file keeps a ledger row with no provenance group. Only a direct caller of the internal function reaches it (`execute!` always passes the columns), so no user run produces such a file; the fix is to validate before appending the row, pinned by a test that the refused file has no ledger row.
- Closed 2026-10-17 as already fixed: the 2026-10-16 neighbour audit's U5-3 and U5-6 (fix batch 1, `_ra_validate_turn_modulation!`) run every writer refusal before the ledger row is appended (`src/tasks/RunArtifact.jl`, the prepare's comment names the phantom row), pinned in the suite (test/runtests.jl, the refused call leaves the ledger as it was); the row was not retired with that batch. Record `history/crab_cavity_noise_audit_fixes_batch3_2026_10_17.md`.

#### The curved drift, `_lattice_bend` and the solenoid keep the cancelling `z + L - ...` form

- Row as it stood: state **open (2026-10-16, fix batch 2 unit G)**; notes: The straight drift's `z` update is cancellation-free since batch 2 (worst 0.50 ulp); the curved drift (`Val{true}`), `_lattice_bend` and the solenoid still form `z + L - (...)`, an `eps(L)`-sized error on `z` per element of the same class as the one unit G measured at 94.8 ulp on the thick RF cavity. Fix: derive a cancellation-free excess for each (its own derivation; the symplecticity and backend cases re-run; the pins that probe `z` through them re-walked as unit G did for the drift).
- Closed 2026-10-17 by fix batch 3, unit K (branch `fix-curved-z`, 36b8652): each kernel forms the path-length excess from the quantities that make it small (the curved drift through S1 = (sin hL - hL)/h, the bend as the design orbit's own excess plus the particle's departure angle plus pz Delta with its exit momentum formed around the design orbit, the solenoids in the kinetic momenta); measured against BigFloat in ulps of max(|z|, |excess|) over a 100-particle sweep: curved drift 2835 to 4.7, bend 5190 to 15.6, solenoid 4855 to 0.5, curved solenoid 768 to 2.1; the bend's x 5863 to 2.1 and px 1225 to 1.6 on the same kernel; CPU/CUDA on the backend-consistency line 2.9e-14 to 5.3e-15. The drift-like regime |b0| <= |h|/2 keeps the direct form by design (611 ulp at b0 = 1e-4, pinned at 4096). Pinned by "Cancellation-free longitudinal updates for the curved drift, the bend and the solenoid": red on c061088 (1425 pass, 18 fail, 1 error), green after (1463 of 1463); the b0 -> 0 slope pin re-derived as an explicit eight-ulp floor of the exit momentum, and the lattice-magnets fringe pin (bitwise by the old bend's rounding residual) as a bound far below roundoff. Theory notes `lattice_hamiltonian_and_conventions.md` 5.2 and `solenoid.md` 4.4. Record `history/crab_cavity_noise_audit_fixes_batch3_2026_10_17.md`.

### The beam-beam-mediated vertical response ratio is not an Octopus task — closed 2026-10-18

Owner decision (2026-10-18): deriving the ratio is a physics research problem, not framework
development, so the row leaves the development ledger. The validation keeps the measured ratio
as an explicit input (`ref_y_over_x_phase`), and the theory note's section 4.5 says the ratio is
measured, not derived.

#### Derive the beam-beam-mediated vertical response to horizontal offset noise

- Row as it stood: state **open (2026-10-14, crab cavity noise validation)**; notes: Under purely horizontal crab phase noise the proton beam's vertical emittance grows at 0.205 of the horizontal rate at the production point (0.128 at scale 2, 0.072 at scale 4, 0.389 for pink), only with the beam-beam kick on; the mechanism is the x-dependence of the flat strong beam's vertical force (theory note section 4.5). Derive the ratio from the kick routine's gradient averaged over the weak beam and compare; explain the amplitude and spectrum dependence. The validation report takes the prediction as `ref_y_over_x_phase`.
- Closed 2026-10-18 by the owner's decision above; nothing was derived and nothing in the code or the validation changed.

### Rows retired by the beam-beam fix batch — closed 2026-10-18

The batch (record `beam_beam_fixes_2026_10_18.md`) closed three rows in or beside the beam-beam
physics focus; each is reproduced as it stood, followed by its closing.

#### Strong-beam `momentum_dispersion` is a slope, not canonical η

- Row as it stood: state **lead (opened 2026-09-11)**; notes: `src/elements/strong_beam.jl` builds the strong-beam covariance as `w = w_beta + crab_dispersion*z + momentum_dispersion*pz`, i.e. the slope `η/h` of the physical longitudinal graph (theory (D7)), which equals the canonical `η` of (D8) only when `ζᵀS₄η = 0`. Not a defect for the pure-momentum and pure-crab limits Octopus uses today. Once `TwissDispersionAnalysis` lands it is the canonical source; decide then whether the strong-beam parameter is documented as a slope or converted. Found during the 2026-09-11 design review.
- Closed 2026-10-18 by the beam-beam fix batch, unit L (branch `fix-canonical-dispersion`, b980bfc), on the owner's decision that one convention holds within Octopus: `gaussian_strong_beam_covariance` takes the canonical pair the analysis reports and forms the physical graph (D7) through the analysis's new `_dispersion_graph` (`h = 1 - zeta' S_4 eta` from the shared `_longitudinal_factor`; `h = 0` refused by name); the pure limits and a pair confined to one coordinate are unchanged bit for bit (h is exactly one); a pair in conjugate components changes the covariance (h = 0.957 on the suite's fixture, 4.5 %). Pinned by "The strong beam's momentum dispersion is canonical: the builder forms the physical slope by (D7) and agrees with the Twiss analysis" (red on 3a04d90: 1 pass, 5 fail, 1 error; green 19 of 19; the analysis run on a decoupled ring dressed by the (D3) transformation returns the triple and the builder fed its output reproduces its graph) and by the re-derived "Conditional 6D Gaussian strong-beam slicing" (red on 3a04d90: 7 of 13). Docs: the builder docstring (how Xsuite's and MAD-X's slopes convert by (D8)), theory note 8.2, the design note's lead; the principle in `experiences.md`, "One quantity, one convention". Record `history/beam_beam_fixes_2026_10_18.md`.

#### Unbound aperture: `_bind_aperture_entry` neither descends wrappers nor records losses

- Row as it stood: state **open (pre-existing since 6f708bb; found 2026-10-13 in the turn-modulation audit, U2-5)**; notes: `execute!` on `(Drift, ApertureSpec(...; x_offset=1e-4), Drift)` is refused with "loss record sized for 1 apertures but the compiled line contains 0; an element container is being walked by _append_runtime_line! but not by _aperture_specs" (the compiled type is `MisalignedElement`); the control without the placement runs and attributes 129 of 200 losses to "A". On the bare `track!` path the wrapped unbound aperture kills 1723 of 2000 and the unwrapped one 1714 of 2000, both with `requires_ctx = false` and no record -- that path's design for every aperture (the task owns the record), not a wrapper symptom. Loud but misdirecting on an advertised placement parameter. `TurnModulated` cannot wrap an aperture, so the campaign did not change this. Fix shape: an aperture rebind walk descending the three wrappers and `CompositeLine` like `_survey_rebind`; regression: that `execute!` runs and attributes 129 losses to "A" (red unfixed). Related, observed 2026-10-13 by the audit's fixer and unverified by a loss measurement: a no-own-state `BeamLine` handed inside a tuple, `TrackingTask((line,))`, is kept whole as one `CompositeLine` (`_element_tuple(::Tuple)` is the identity), so an aperture inside it is presumably unbound with no hidden-aperture warning, which fires only under `_line_has_own_state`.
- Closed 2026-10-18 by the beam-beam fix batch, unit N (branch `fix-aperture-rebind`, 0b08cd8; proposed by a sub-agent, verified by the integrator): `_aperture_rebind`, the twin of `_survey_rebind`, binds apertures through `CompositeLine`, `MisalignedElement`, `RefTilted` and `TurnModulated`; the spec-side collector and the one arc traversal descend line specs, so the record is sized and named for every aperture and `aperture_s` stays aligned; the count refusal stays for a runtime element handed to the task directly. The row's presumption measured true before the fix (an aperture inside a `BeamLine` placed in the tuple: unbound, 129 of 200 unattributed behind the S3-1 warning) and the warning retired with the limitation. Accepted consequence: a cavity inside a kept-whole line is surveyed through the line (`ds_turn` as the flat placement) instead of being refused, and an accelerating cavity inside one is seen by the chain validation and the single-pass refusal. The bare `track!` path keeps its design (kill, no record); the `loss_record` ParamMeta says so. Pinned by "Aperture ids thread through the frame wrappers and kept-whole lines": red on 3a04d90 (13 pass, 29 fail of 42), green after (49 of 49, CUDA active); three suite pins of the old behaviour flipped. Record `history/beam_beam_fixes_2026_10_18.md`.

#### Misaligned strong beam on CUDA is a `KernelError`

- Row as it stood: state **open (found 2026-10-12 in the turn-modulation review)**; notes: `MisalignedElement{ThinStrongBeam}` on a CUDA policy fails at launch on the base tree 08f04e5 and on the turn-modulation tree alike: `_requires_cuda_elementwise` has no wrapper method, so a wrapped strong beam is not routed to the elementwise path and the MUTABLE beam reaches the fused launch as a kernel argument (`KernelError: passing non-bitstype argument`). Pre-existing, not introduced by the turn-modulation batch. `_requires_cuda_elementwise` is also not in the wrapper-walk tripwire, because adding it would fail every wrapper today. Fix shape: wrapper methods (`MisalignedElement`, `RefTilted`, `TurnModulated`, `CompositeLine`) forwarding the predicate to what they hold, plus an elementwise path for a wrapped strong beam; then add the predicate to the tripwire.
- Closed 2026-10-18 by the beam-beam fix batch, unit M (branch `fix-cuda-wrapped-strong-beam`, 742431a; proposed by a sub-agent, verified by the integrator): the four wrappers forward `_requires_cuda_elementwise` in both forms; the lifted wrapper is tracked by a new wrapped-strong-beam kernel that takes the whole wrapper with its strong beams replaced by isbits device views (`Adapt.adapt` under `_StrongBeamDeviceViews`), threads each particle through `track_luminous` and folds one luminosity per beam into `last_luminosity` in line order; a `CompositeLine` is walked member by member under the same context; the predicate joined the wrapper-walk tripwire; the backend-consistency line gained a misaligned strong beam (34 per-kind instances within class). Measured: every wrapped shape within its class over 3 turns (misaligned thin px 466, sliced 483, ref-tilted 427, elliptic in a misaligned sub-line 630 of 2048; round in a sub-line 2-3 of 8), identity-frame wrappers bitwise with the bare launch. Pinned by "CUDA tracks a wrapped strong beam elementwise and matches CPU within its declared rounding class": red on 3a04d90 (13 pass, 17 fail, 1 error, the kernel error), green after (96 of 96). One pre-existing finding opened as its own row (the class composition rule and gradient amplification over turns). Record `history/beam_beam_fixes_2026_10_18.md`.

### Rows archived by the 2026-10-18 comprehensive audit — moved 2026-10-19

The comprehensive audit (record `comprehensive_audit_2026_10_18.md`, section 7a) found these rows
in the open-work ledger with a CLOSED state cell (the protocol's rule is that closures move here),
plus the crab-cavity / RF-cavity neighbour-audit queue row whose three fix batches are pushed
(c061088, 9a4e3d6, abc7e38; CI runs 460 to 463 green) and whose surviving items are their own rows.
Each row is reproduced as it stood on 2026-10-19; nothing in them was changed.

#### Crab cavity noise example and validation

- Row as it stood: state **CLOSED 2026-10-14 (example, harness, theory note, validation landed; sweep done 2026-10-14 (77 acceptance checks, 76 pass, the one fail an early-time deceleration of the amplitude response, explained in the record); gated 2026-10-14 in both CPU arms on 90a15be, CUDA active; pushed 2026-10-14 as 20bbfaa, CI run 449 green (znver4, 31 min); the owner decisions it raised live in the turn-modulation row and the vertical-response row)** (record: [`history/crab_cavity_noise_validation_2026_10_14.md`](history/crab_cavity_noise_validation_2026_10_14.md); theory: [`theory/crab_cavity_noise_response.md`](theory/crab_cavity_noise_response.md)); notes: The first physics use of turn-by-turn modulation: `examples/crab_cavity_noise.jl` (the EIC weak-strong crab crossing of `examples/weak_strong_tracking.jl` with RF phase noise of rms 10 urad and relative amplitude noise of rms 1e-4 per active harmonic on both proton crab cavities, white, pink or a tabulated record through one switch, independent streams per cavity), its harness `test/examples/crab_cavity_noise.jl`, the catalogue entry, the theory note and `validation/crab_cavity_noise_response.jl`. Done 2026-10-14 (the record's sections 4-6): (1) the rules generate the specified noise, 147 of 147 checks (rms, mean, spectrum, independence of the eight slots, both planes to 0.5 ulp, inactive slots bitwise, scale to 1e-15, the table's bitwise record and its provenance); (2) the beam-beam response from a 15-run GPU sweep at N = 2e5, T = 1e5: W1 1.764e-7 against 1.72e-7 (1.026), A1 x 1.021e-6 against 1.10e-6 (0.928), exponents 1.996 (phase) and 2.038 (amplitude, over A05/A1/A2 under the relative semantics, the 2026-10-15 re-validation; the 2026-10-14 additive sweep gave 2.026 over A1/A4 and 2.017 over A05/A1/A2), eps_c/J_raw = 1.000 on every colliding run, and a FINDING outside the note's linear treatment -- under horizontal phase noise the vertical emittance grows at 0.205 of the horizontal rate with beam-beam on and not at all with it off (C1), a beam-beam-mediated coupling that also lifts the amplitude runs' vertical rate to 1.242 of the both-planes prediction; (3) at equal rms pink/white 0.140 (phase) and 0.155 (amplitude) against 0.15, T1 bitwise equal to W1, T2/W1 0.997, AT1/A1 1.073. Acceptance 71 of 76 with the five fails explained (P1's two scatter items, A4's two-half slope at 39 % growth, C2's invalid first-moment test). The in-progress "Next" list was carried before the close (the record's sections 5-6: C2's first-moment test replaced by the covariance-propagation test, which passes; the pink-specific scatter tolerance derived and found unnecessary; the A4 re-run at 12500 turns, A4s, 1.144 of the prediction and not stationary either; the gate on 90a15be and the ledger), except the derived coupling ratio, the vertical-response row below; the stale list dropped by the 2026-10-16 neighbour audit. Owner decisions the campaign raises: the both-planes strength semantics (the turn-modulation row's owner list, 2026-10-14) and the per-harmonic independent-streams interpretation of the 10 urad (common timing would give 0.59 of the phase-noise rate; the note's section 8 item 1).

#### Crab cavity noise example: the MPI execution policy arm and the cross-backend benchmark

- Row as it stood: state **CLOSED 2026-10-14 (arm, benchmark and record landed; committed 2026-10-14 as f858107, gated the same day in both CPU arms with CUDA active; pushed 2026-10-14 as ef04cfc, CI run 451 green (znver3, 32 min); the observer-cost and rank-identity rows carry what it raised)** (record: [`history/crab_cavity_noise_mpi_benchmark_2026_10_14.md`](history/crab_cavity_noise_mpi_benchmark_2026_10_14.md)); notes: Follow-up to the closed campaign row above. Landed: `config.execution = :multiprocess` with `config.ranks` in `examples/crab_cavity_noise.jl` (package mode under a launcher, the `OctopusMPIExt` extension asserted by name, the rank read from the `:multi_process_communicator` receipt, rank 0 alone printing the readback); `OCTOPUS_USE_MPI`, `OCTOPUS_RANKS`, `OCTOPUS_RECORD_TURN_TIMES` and `OCTOPUS_TURN_TIMING_PATH` (turn, rank 0's seconds, max over ranks) in the harness, whose `CRAB-NOISE` line gains `ranks=`, `threads=` and `steady_ms_per_turn=`, each refused where it would go unread; the suite's launcher testset derives the harness into its list (10 of 10, was 8); `profiling/crab_cavity_noise_backends.jl` (threads, MPI and CUDA arms run one at a time as subprocesses, the harness's per-turn instrument, SHA-256 output digests, a resumable TSV, the load average per row). Measured (the record's section 2): at 2 and 4 ranks the luminosity series and every final coordinate are bitwise the single-process run's, the moments table agrees to the rank-ordered fold bound (worst column `m000010` at 1.0e-12 to 1.5e-12 scaled to its maximum, inside eps N = 4.4e-12), the emittances to 3e-15; thread count alone is bitwise; steady 51, 35, 20 ms/turn at 1, 2, 4 ranks x 4 threads, N = 20000. The weak-strong dry run at N = 1e5 (section 3): threads:16 117.6 ms/turn, threads:8 118.1 (bitwise), mpi:4x4 72.8 (1.61x), cuda 3.08 (38x). The benchmark ran 2026-10-14 (the record's section 4: sixteen arms, 2000 turns, moments every turn, steady ms/turn as medians of the per-turn instrument): at N = 1e5 threads:16 118.7, threads:32 80.3, mpi:4x8 57.9, mpi:8x8 36.9, mpi:16x8 30.9, cuda 3.35 (35.5x); at N = 1e6 threads:16 560, threads:32 417.8, mpi:4x8 220.2, mpi:8x8 155.9 (the best CPU arm, 3.59x), mpi:16x8 193.0 (slower than 8x8 on a node at load 20 to 27), cuda 26.0 (21.5x; 6.0 times faster than mpi:8x8); every CPU arm's luminosity digest identical at a given N, the MPI arms' moments to the fold bound (worst column `m000010`, 2.05e-12 to 2.62e-12 scaled to its maximum), the CUDA arm's emittances and luminosity means to 1.5e-14 to 1.7e-14; with moments every 50 turns the every-turn observer shows as 84 % of the CPU per-turn time at N = 1e5 (the observer-cost row). The "Running/Owed" snapshot and the stale-launcher-comment clause (the comment is gone from `test/runtests.jl`) were dropped by the 2026-10-16 neighbour audit.

#### A spectral producer for `TurnTable`

- Row as it stood: state **CLOSED 2026-10-16 by the neighbour audit, nothing owed: stage 1, the whole deliverable of the note's one-batch staging, landed as c3c6c2c, gated 2026-10-16 in both CPU arms with CUDA active, the arms one after the other, pushed as 0e3c8da with CI run 457 green (znver3, 35 min) (record [`history/spectral_turn_table_2026_10_16.md`](history/spectral_turn_table_2026_10_16.md); designed 2026-10-15, `design/spectral_turn_table.md`, its section 9 questions decided by the owner 2026-10-16: the named function, kept for offline tables, and by D11 the same day the spec-level rule `SpectralNoise` with the interface of `WhiteNoise` and `PinkNoise`, resolved into a `TurnTable` when the line compiles; tunes by default with `f_rev` for hertz; the keyword `amplitudes` (`:fixed`, the default, or `:rayleigh`; both offered); the presets `:flat` and `:pink`; a `:spectral` rule value beside `:table` building `SpectralNoise`; the equal-digest warning at the task constructor)**; notes: `spectral_turn_table(spectrum, sigma, band; turns, seed, rng_id, slot=0)` (the `slot` keyword from review F1, carried in the key and the canonical name) returns a `TurnTable` synthesised from a PSD shape (presets `:flat`, `:pink`, or a labelled function), a band of modulation tunes with the DC bin excluded, fixed or Rayleigh bin amplitudes (the keyword `amplitudes`, owner decision 2026-10-16) at a scale normalised analytically to `sigma` (the exact rms with fixed amplitudes, the expected rms with Rayleigh ones), Philox phases keyed on the seed and the `rng_id`, and a canonical provenance name; in a line the rule `SpectralNoise(sigma, band, spectrum; rng_id=0, turns)` resolves into that table when the line compiles, with the global seed in force (D11, owner decision 2026-10-16); no runtime change (the consumer boundary D7 holds), verification through the recorder (the recorded series equals the table, its periodogram the target), equality with the owner's narrow-band generator as the acceptance test. Motivation: band placement on a betatron sideband for the response measurement; today that is a script outside the repo and a digest without the physics. The stateless band rule stays deferred until ten-million-turn runs on many ranks make the replicated tables' memory bind.

#### Crab-cavity / RF-cavity noise neighbour audit: the open queue

- Row as it stood: state **record pushed 2026-10-16 as 8ace18b (CI run 459 green); fix batch 1 pushed as ac3fbb2 (CI run 460 green); fix batch 2 (the three decisions and the small rows; record `history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`) pushed as c061088 (CI run 461 green): 22 more rows retired to the archive, four opened; fix batch 3 (the four follow-ups and the phantom ledger row; record `history/crab_cavity_noise_audit_fixes_batch3_2026_10_17.md`) gated 2026-10-17 in both CPU arms with CUDA active (348 rows, 153,668 passes each) and pushed 2026-10-18 as abc7e38 (CI run 462 green, znver4, 45 min): five rows retired, nothing opened; the audit's queue is this row, and the campaign's theory row left for the archive by the owner's decision of 2026-10-18**; notes: Report [`history/audit_crab_cavity_noise_neighbours_2026_10_16.md`](history/audit_crab_cavity_noise_neighbours_2026_10_16.md): 14 reading units (U1-U9, S1-S5), 100 leads, every lead dispositioned in its section 3; fixed in the batch: two high (U1-1 heterogeneous-line `update_line` allocation, S5-1 the loss-record owner cleared by GC), four medium (U1-3/U9-1..3 the per-turn plan-key walk on both loops, U5-1 the ledger stamped by every flush, U5-2 the strong-strong artifact closed on a prepare refusal) and the low items its change log lists; the rows below are what it priced and did not fix.

#### The two-harmonic pink-plus-table fixture's plain `update_line` allocates

- Row as it stood: state **CLOSED 2026-10-15 (review F1 of the stage 1 batch; the fix rides that batch)**; notes: The two-argument `update_line` on the suite's two-harmonic crab cavity fixture carrying a pink rule and a table rule allocated 1056 B per turn, while white and table-only lines allocated 0 B in both the plain and the recording form (re-measured at stage 1 on 2 and 36 elements). The cause was a type instability of the MIXED container, pre-existing (640 B per `update` on a `(nothing, WhiteNoise)` cavity on the main checkout c070750): `_realize_draws` built the per-slot draws with an `ntuple` closure over `rules.phase[i]`, whose per-index type needed a constant propagation Julia skips when the closure is not inlineable, so the draws tuple and the successor container inferred as `Union`s. Fixed by `_slot_draws` / `_slot_values` / `_slot_successors` (`src/elements/turn_modulated.jl`, `@generated`, literal indices): 0 B on every shape on `realize`, `update`, `update_line` and the recording hook (main / before / after: `(nothing, White)` update 640 / 720 / 0, `(nothing, Pink)` 656 / 736 / 0, the fixture 976 / 1056 / 0; table-only and homogeneous white 0 throughout; the RF cavity 0 throughout, untouched). Pinned on the mixed shapes, both hooks, in "Turn modulation: rules, wrapper and the pure hook" part (d), shown red on the unfixed tree (`result/crab_noise/S1F/pin_red_unfixed.log`, 6 failures, the allocation pins only); the table in `design/turn_modulation.md` section 7 and the lesson in `experiences.md`.

#### The MPI suite reads its receipts off a merged stdout, and it is lossy

- Row as it stood: state **CLOSED 2026-09-06**; notes: The multi-process section captures the child's stdout and stderr into one buffer and parses fields off marker lines. Measured over 20 child runs (10 at 2 ranks, 10 at 4): THREE came back corrupted -- two receipts concatenated with the newline lost, a receipt truncated mid-line, and a case with bytes DROPPED so a rank's value never appeared. Every value that survived was correct; the physics was never wrong. But `split(line)[3]` then yields `"MPI-LUM"` or `"5.02448981514298e9MPI-LUM"` or `"3"`, and the luminosity bit-identity pin at `runtests.jl` fails on a correct tree -- observed once in three consecutive gates on an unchanged tree, ~10% per 2-rank child. A pin that flaky is worse than none: it trains a re-run reflex. The anti-vacuity guard could not catch it either -- `!isempty(reported)` passed while the receipt count fell from four to three, so it proved only that the channel had said something. FIXED same day: each rank writes to `rank_<r>.txt` under `OCTOPUS_MPI_RECEIPT_DIR` and `run_ranks` makes a fresh directory per launch and joins the files in rank order, so every assertion reads `outN` unchanged and only the SOURCE of that text moved. The child needs one `redirect_stdout` for its ~218 receipt sites (MPI initialised at its top, the idempotent call the extension already makes); stderr stays on the merged stream and `fail` writes to both, so a rank that dies still says so where the launcher shows it, and the raw stream is kept as `rawN` for that. A hand-run with no receipt directory prints to stdout as before. The missing guard is in too: `got1 == 1`, `got2 == 2`, `got4 == 4` -- N ranks owe N receipts, where `!isempty(reported)` had proved only that the channel said something. Lesson in `experiences.md`.

#### Targeted neighbour audit of the multi-process campaign

- Row as it stood: state **CLOSED 2026-09-06** (record: [`history/neighbour_audit_2026_09_06.md`](history/neighbour_audit_2026_09_06.md)); notes: **Run 2026-09-06**, the deferral condition met when step 4h closed. Twelve neighbour classes swept read-only in parallel over `5dd9e22..HEAD` (26 files, ~8300 insertions), every lead put to three skeptics with distinct lenses, every survivor re-verified against source by the auditor: 31 leads, 25 survived the skeptics -- rows, not distinct defects, since several classes found the same site independently, so 18 distinct sites -- and 24 of the 25 survived the auditor's re-verification. THREE MAJORS, all the sibling-that-did-not-get-the-fix shape: Gaussian-PIC did not broadcast its luminosity-schedule verdict though that verdict gates point-to-point messages in the shared sliced transport (a rank-divergent `PredicateSchedule` deadlocks the collide; the other three solvers broadcast, each with a comment saying why); the run artifact's `/losses/aperture_counts` was one rank's shard beside rows and summary attributes that are the whole beam's, with the globalized array already computed and handed to the writer that ignored it; and `profiling/benchmark_collide_cpu.jl` refused gaussian_pic and spectral under MPI with a message saying they "still refuse to run divided" -- a hand-copied solver roster stale since 4f/4g. Also fixed: the CUDA activation skipped `_warn_launcher_without_policy`, the launcher fixture resolved its shard OUTSIDE the policy scope (so its "different ranks' shards" never happened and the pin could not tell a correct `_mp_resolve_shard` from a broken one), the gpic bare collide did not open `_with_beam_shards`, and eight pieces of prose. TWO CLEAN CLASSES, stated because a clean result is a result: every `muladd` in the tree (five sites, the two under a bit-identity claim already pinned to `fma`) and all 25 `_run_logical_workers` callers (each writes only its own slot, so the inline path is the same writes in the same order). Deliberately NOT changed, with the reasoning in the record: `:pic_pair_schedule`'s varying receipt shape (five CUDA emitters vary it by design and the only consumer probes with `haskey`), and launching the seam-check child at one thread (its own thread-count sweeps build `threads=2` policies).  The standing obligation is one neighbour audit per campaign (`comprehensive_audit.md`, "The targeted neighbour audit"; owner direction 2026-08-08), and the multi-process campaign is still open -- steps 4b (wire `StrongStrongTask`) and 4c onward (PIC, gpic, spectral) are unlanded. Owner decision 2026-09-04: run it ONCE, after the last solver divides, rather than per step; auditing a moving seam five times would re-walk the same call sites with different answers each time. This row exists so the blast radius accumulated so far is not reconstructed from git when that day comes. **Surfaces the campaign has already touched:** the seam and shard helpers plus the `_run_logical_workers` one-thread inline path (`src/policies/Policies.jl`) and `ext/OctopusMPIExt.jl`; the resolved-policy slot and the sharded `Beam` constructor (`src/beam/Beam.jl`); `TrackingContext.index_offset` (`src/track/Track.jl`, `src/track/phase6d_track.jl`) and the aperture's `particle_id - ctx.index_offset` slot table (`src/elements/aperture.jl`); the isbits `ThinStrongBeamSlice` carrier (`src/elements/strong_beam.jl`); task-level activation, refusals and post-run accounting (`src/tasks/Tasks.jl`, `RunArtifact.jl`, `BeamObservers.jl`, `BPMObserver.jl`); the globalized slicing statistics, histogram and slice moments plus the 2026-09-04 split of `_slice_transverse_moments` into packable pieces (`src/tasks/strongstrong/slicing.jl`); the CPU wavefront schedule (`gaussian.jl`); the option-effectiveness device filter (`src/contracts/Contracts.jl`); and, from the `batch_mode`-one-keyword row closed 2026-09-04 (record: [`history/batch_mode_one_keyword_2026_09_04.md`](history/batch_mode_one_keyword_2026_09_04.md)), the CPU `batch_mode` reads and `:pic_pair_schedule` receipts in `pic_cpu.jl` and `gaussian_pic.jl`, the CUDA schedule receipts in `pic_cuda.jl` and `gaussian_pic_cuda.jl`, the new spectral field, schema, report and the rewritten `_spectral_collide_longitudinal!` with its collision-order luminosity fold (`spectral.jl`, `spectral_cuda.jl`); and from step 4b (2026-09-05, record: [`history/multi_process_step4b_2026_09_05.md`](history/multi_process_step4b_2026_09_05.md)) the representation-keyed shard scope (`_ShardEntry`, `_with_beam_shards`, both `_mp_current_shard` forms in `src/policies/Policies.jl`) and every reader that moved to it (`Tasks.jl`, `strong_beam_track.jl`, `BeamObservers.jl`, `slicing.jl` incl. the `_live_z_stats` shard argument, `gaussian.jl`), the per-beam tracking contexts and the two refusals in `interface.jl`, the `_reject_undivided_solver` hooks in `pic_cpu.jl`, `gaussian_pic.jl` and `spectral.jl`, the global emptiness and liveness refusals at the top of `longitudinal_slices` (a rank-local refusal there hung its peers; reproduced under a launcher by the 4b review), the `:funneled` tripwire in `_record_collective!`, the `PredicateSchedule` refusal on observers in both tasks (`Tasks.jl`), the soft-Gaussian `collide!` scoping its own beams (`gaussian.jl`), and `profiling/benchmark_collide_cpu.jl` scoping both beams. **Neighbours the audit must re-walk, each with the property the change was about:** (1) every `_slice_transverse_moments` caller -- `gaussian_pic.jl`, `spectral.jl`, `pic_cpu.jl` and the contracts share the function that was split, and they got the arithmetic by inheritance rather than by test; (2) **every `muladd` in the tree**, which is the session's sharpest lesson -- fusion is a codegen decision, so any refactor near a caller can move a result by 1 ulp, and only the two shifted-moment helpers have been pinned to `fma` so far; (3) the CPU/CUDA twins of everything above (`pic_cuda.jl`, `gaussian_pic_cuda.jl`, `spectral_cuda.jl`); (4) every `_run_logical_workers` caller, since the one-thread inline path rests on "each worker writes its own slot" being true of ALL of them and that was argued once, not checked per caller; (5) every reduction that reads a length as the beam's rather than the shard's (the `n` vs `n_local` segfault class); (6) every collective reachable from outside `_with_execution_policy` (the step-3b silent-no-op class, which shipped once already); (7) consumers whose receipt name is backend-tagged while their option is now cross-backend -- the one instance found so far, `:cpu_pic_pair_schedule`, became `:pic_pair_schedule` on 2026-09-04 when the PIC solvers' `batch_mode` widened; re-walk for any new one. **Properties to re-run on the neighbours, not just the changes:** "a lost particle is excluded from every reduction, exactly"; fixed-P bit-repeatability and cross-P parity; a one-rank MPI run reproducing `CPUThreadsExecutionPolicy` coordinate for coordinate; and schedule bit-identity wherever a solver gained a batched route. Precedent for shape and scale: [`history/neighbour_audit_2026_08_07.md`](history/neighbour_audit_2026_08_07.md) (it found two real defects, both in the SIBLING file of the fixes it audited). Fan the read-heavy sweeps out; fix what is small and squarely inside the blast radius; price and ledger the rest here.

#### The `:funneled` tripwire tests a thread id, not the driver task

- Row as it stood: state **CLOSED 2026-09-07** (record: [`history/mpi_audit_followups_2026_09_07.md`](history/mpi_audit_followups_2026_09_07.md)); notes: `_record_collective!` and `_mp_test_all` now ask TWO questions: `_ON_SPAWNED_WORKER[]`, a `ScopedValue` bound around `_run_logical_workers`' spawn branch and inherited by the tasks it spawns, OR the old `Threads.threadid() != 1`. Neither subsumes the other -- the flag catches every spawned worker whatever thread it lands on, the thread test catches a collective from some other task entirely. **CORRECTION to the audit's own evidence:** the audit said thread 1 is in the default pool so workers run on it "frequently". Measured on Julia 1.12.4 over 256 spawned tasks: `--threads=4`, `--threads=auto` and `JULIA_NUM_THREADS=4` all give ONE interactive thread with the driver on id 1 and spawned tasks on 2..N+1 -- **0** on the driver's id, so the thread test does catch them. Only `--threads=N,0` (no interactive thread) puts the pool on the driver's thread, and there **104 of 256** land on id 1. The exposure is real but narrower than stated, and that is why the gate never saw it. The flag is deliberately NOT bound on the two INLINE branches: a body run inline is on the caller's task on the main thread, where a collective is legal, and the divided PIC collide depends on that -- it forces `pool_workers = 1` when divided so its per-pair collectives run one at a time on the main thread. The first draft bound all three branches and would have refused the `:node` collide at every rank count; a read-only blast-radius sweep caught it before the gate did. Pinned twice: in-process that every spawned worker is flagged and a collective from one is refused, and a `--threads=4,0` subprocess that asserts workers DO land on the driver's thread there and are still refused by the flag -- the case the thread test cannot see. Cost measured: one `ScopedValue` binding per `_run_logical_workers` call, 45 ns, ~0.04 ms/turn against a 2.6-8.4 s/turn collide.

#### `_run_logical_workers`' pool-of-one inline path is exercised nowhere

- Row as it stood: state **CLOSED 2026-09-07**; notes: Covered by a one-thread SUBPROCESS (`test/runtests.jl`, "The pool-of-one inline worker path agrees with the spawning one"): it asserts the inline grid writes the same slots in the same order as the spawning branch the parent just ran, and that the inline path leaves `_ON_SPAWNED_WORKER` false. The audit's proposed fix -- launching the MPI seam-check child at one thread -- stays rejected and the reason is in the testset: that child's thread-count sweeps build `MultiProcessExecutionPolicy(threads=2)`, which a one-thread process rejects. A plain subprocess needs no MPI and no launcher.

#### The luminosity-schedule broadcast is hand-copied per solver

- Row as it stood: state **CLOSED 2026-09-07, and it found a live defect** (record: [`history/mpi_audit_followups_2026_09_07.md`](history/mpi_audit_followups_2026_09_07.md)); notes: The broadcast moved into `_luminosity_schedule_evaluated` (`interface.jl`), the one memoized consult, guarded on `schedule !== nothing` and inside the memo miss so the call counts stay symmetric across ranks; the four hand-written copies in `pic_cpu.jl`, `spectral.jl` (x2) and `gaussian_pic.jl` are gone. **Pulling the thread found a defect the audit had not:** the SPECTRAL solver never routed through that function at all. `_spectral_compute_luminosity` was a private copy of the whole consult -- its own `should_run`, its own receipt, and NO MEMO -- so the U5-2 defect the memo was written to fix in 2026-08 was still live in it. Measured on a schedule alternating true/false: spectral consulted **8 times over 4 turns** with the file-writing gate disagreeing with the solver on every turn, while pic, gpic and soft-Gaussian consulted 4 and agreed. That disagreement is exactly the "gate says evaluated, solver declined, artifact gets a NaN row" failure, with NaN reserved for "evaluated and numerically failed". Spectral now shares the body and keeps its own `:spectral_luminosity_schedule` receipt through a `consumer` argument.

#### Loss accounting on the artifact's CRASH path is rank-local, and gathers from a rank-local failure

- Row as it stood: state **CLOSED 2026-09-07, NOT A DEFECT; the labelling gap was real and is fixed**; notes: Both halves are deliberate and documented at the site. The crash path runs OUTSIDE the execution-policy scope on purpose -- the catch block says so: "an exception is in flight, the ranks may not agree on having thrown, and a collective issued by some of them would hang the rest. Outside the scope every collective is its serial passthrough, so a crashed run flushes what THIS rank saw rather than deadlocking trying to agree." So `_ra_gathered_loss_rows` is a passthrough there and cannot hang, and the rank-local summary is the information actually available. What WAS missing is what the row itself proposed -- "write this rank's rows, LABELLED as such". A crashed four-rank run wrote `dead=1` where a successful one writes `dead=4`, with nothing in the file to tell them apart. `/losses` now carries `summary_folded`, true on the success path and false on the crash path, pinned on both.

#### The artifact does not record `summary_logged`

- Row as it stood: state **CLOSED 2026-09-07**; notes: `/losses` now carries `summary_logged` beside the other summary attributes, so `sum(aperture_counts) == summary_logged` -- the reconciliation `loss_summary`'s docstring tells a reader to make, and the equality the 2026-09-06 F2 fix makes true across ranks -- is checkable inside the file. Written as `Int64` like every other attribute here (HDF5 has no native bool and a round-tripped `Bool` would depend on HDF5.jl's mapping); absent in a file written before 2026-09-07, where the reader returns `nothing`, the same shape it already used for an absent `aperture_s`. Pinned on both the success and crash write paths.

#### PIC `:node` / `:source_slice` grid modes take the per-pair route when divided

- Row as it stood: state **CLOSED 2026-09-07, NOT A DEFECT**; notes: Established, and it is deliberate rather than an oversight. `src/tasks/strongstrong/pic_cpu.jl` computes `sliced = _mp_multi_process_active() && !node_grid && !share_grid`, and the comment three lines above it says so: "The slice-aligned collide is what a multi-process policy runs on the `:slice_pair` mesh -- at one rank too. The node and source-slice meshes keep the per-pair paths below." That per-pair route is divided-aware: it takes `divided = _mp_nranks() > 1`, builds `_divided_slice_plan` for both beams, and passes `divided` into `_pic_prebuild_node_caches!` and `_pic_collide_pair!`. And it is PINNED under a launcher: `test/mpi_seam_check_fixture.jl`'s PIC variant table carries `:node`, `:source_slice` and `:node2` arms, and `test/runtests.jl` asserts for each of them, at 1, 2 AND 4 ranks, that the pair-schedule receipt reads `exchange=per_pair schedule=none` -- so the route each rank took is asserted, not assumed. No change. (The same reading also settles the receipt-shape item the audit withdrew: the fixture normalises the absent `schedule` field with a `hasproperty` fallback, which is why the varying shape harms nothing.)

#### Tracked `Manifest.toml` predates `Project.toml`

- Row as it stood: state **CLOSED 2026-09-07**; notes: Re-resolved and committed. **The 2026-09-04 diagnosis was wrong about the cause, and that is why it read as blocked.** It recorded `CUDA_Runtime_jll` as "pinned to 0.23.0 by an explicit requirement" needing "that pin revisited (it is the GPU box's runtime selection)". There is no pin: `grep pinned Manifest.toml` is empty and `Pkg.status` marks nothing pinned, and moving the untracked `LocalPreferences.toml` (which sets `CUDA_Runtime_jll.version = "13.0"`) aside reproduces the identical failure. The "explicit requirements" in the resolver log are the MANIFEST'S OWN recorded versions, which `Pkg.resolve()` holds fixed -- so the message was reporting that the tracked Manifest is internally INCONSISTENT (it names `CUDA_Runtime_jll` 0.23.0 beside `CUDA_Driver_jll` 13.3.0, and the registry says 13.3.0 admits only [0.1.0, 0.19.0-0.21.0]). `Pkg.resolve()` can never repair that, because it is the thing being held fixed. Deleting the Manifest and resolving fresh succeeds in one step. Resolved deltas are the same ones `Pkg.test` was silently re-resolving to on every run since 2026-08-06 -- CUDA 6.2.1 -> 6.3.1, CUDA_Runtime_jll 0.23.0 -> 0.24.4, CUDA_Driver_jll 13.3.0 -> 13.3.4, JLD2, SpecialFunctions, Crayons, ExprTools -- so the committed environment is the one every recent gate actually ran against, now recorded instead of rediscovered. Verified after: `CUDA.functional()` true, runtime 13.0.0 (the local preference is still honoured), driver 13.3.0, RTX 4500 Ada, a device reduction correct; full gate green with CUDA active and NO re-resolve banner in the log. `docs/guides/development_workflow.md` no longer calls its own "reproduces the exact environment" claim aspirational.

#### CUDA in-suite vs standalone last-bit divergence: mechanism SOLVED

- Row as it stood: state **CLOSED 2026-09-07** (record: [`history/cuda_lastbit_fma_2026_09_07.md`](history/cuda_lastbit_fma_2026_09_07.md)); notes: It was FMA CONTRACTION, and there was never an in-suite/standalone divergence. The CUDA kernel writes `acc += (zi - mu) * (zi - mu)` and the NVPTX backend contracts it into ONE `fma.rn.f64` -- measured in the kernel's PTX: one fma, zero `mul.f64`, zero `add.f64` -- while Julia's host codegen does not contract, so the CPU rounded twice where the device rounded once. Emulating the lane fold on the host reproduces each backend EXACTLY: `acc + d*d` gives the CPU's 0.007009746250353312, `fma(d, d, acc)` gives the device's ...311. That also answers the row's sharpest clue -- the MEAN never moved because `Val(1)` is `acc += zi`, a bare add with no multiply to contract. **CORRECTION to the model:** observation 11's "verified bitwise equal on both backends standalone under --check-bounds" is measured FALSE. CPU and CUDA differ in EVERY context -- standalone, standalone under `--check-bounds=yes`, and in-suite -- and the 4096 lane partials are byte-identical between process contexts. The discriminator's own output always said so: `recompute_matches_first_gpu = true` with `recompute_matches_cpu = false` is exactly "the GPU always contracts, the CPU never did". Three of the twelve observations were spent on a distinction that was not there. FIXED by pinning `_lane_z_moment`'s `Val(2)` branch to `fma` (`slicing.jl`), the direction `_shifted_second_moment`/`_shifted_cross_moment` already take and the more accurate one. The sigma assert is restored from the `<= 1 ulp` bound to bitwise. Gate: 215 testsets green, CUDA active, and the discriminator fired ZERO times where it fired in every preceding gate.

#### The observer schema-vs-report check is an identity for derived reports

- Row as it stood: state **CLOSED 2026-09-07**; notes: Confirmed and narrowed, and the coverage gap filled from a different direction. The comparison is REAL for the two observers with hand-written reports (`MomentObserver`, `CoordinateSnapshotObserver`, which name their entry symbols literally against separately written schemas) and an IDENTITY for `BPMObserver`, whose report iterates the same `_BPM_OBSERVER_OPTION_SCHEMA` const its accessor returns (`BPMObserver.jl:412` and `:416`) -- both sides are `keys` of ONE object. Kept for the two it bites on. THE ROW WAS ALSO STALE: it said "five observers whose reports are hand-written"; 2026-08-11's legacy cut and the 2026-08-18/19 artifact sweep took the concrete observer count from six to three, so the vacuous fraction went 1-in-6 to 1-in-3. WHAT REPLACES THE MISSING COVERAGE: the FIELD check the docstring has claimed all along ("schema keys match public fields") -- observers were the one family without it while every sibling had it. It had been tried and REVERTED because three observers exposed `capacity` while storing `buffer_capacity`; those observers were deleted and `capacity=ConfigurationOptionMeta` appears nowhere in src/ today, so the recorded obstacle is gone. Measured before enabling: 2-of-2, 2-of-2 and 12-of-12 schema keys are fields. Shown failing on an injected non-field key, pinned in `test/runtests.jl`. **NOT done, with the reason measured rather than assumed:** the sibling families also check declared defaults against constructor defaults, and observers cannot yet, because two declared defaults are SENTINELS -- `MomentObserver.moments` declares `nothing` and builds all 27 moments, `BPMObserver.rng_id` declares 0 and builds 2. A naive default check fails on both, on correct data. Doing it needs the meta to say which kind of default it carries (a `default_provenance` field distinguishing "this IS the constructor's default" from "this is a sentinel"), which is a change across `ConfigurationOptionMeta` and its call sites -- new row below. Full record: [`history/metadata_cluster_2026_09_07.md`](history/metadata_cluster_2026_09_07.md).

#### Three metadata-validator checks are tautologies

- Row as it stood: state **CLOSED 2026-09-07**; notes: Confirmed as a PROOF, not an observation, then replaced. `validate_element_metadata`'s friendly-schema, friendly-construction_help and friendly-example-kind checks each compared `f(T)` with `f(friendly)` where every one of those accessors is `_element_meta_or_nothing(x)` followed by a field read (`Knowledge.jl` parameter_schema :746-754, construction_help :779-787, example_spec :762-770). `T` sits in `ELEMENT_META_BY_SPEC_TYPE` and `friendly` in `ELEMENT_META_BY_FRIENDLY_TYPE` pointing at the SAME `ElementMeta`, so all three compared one field of one object with itself -- unfailable for any content, while their messages claimed the friendly constructor had been checked against the raw spec. REPLACED BY TWO whose sides come from different places: (1) `_element_meta_or_nothing(friendly) === meta`, the table binding stated honestly, which fails when a second `@element_spec` block or `register_friendly_alias!` (:448-452) rebinds the friendly type; and (2) the NON-CIRCULAR half the old three only claimed to be -- build through the friendly constructor from the example's own parameters and compare `kind` of the product, where `kind` reads the type parameter (:610) and the constructor hardcodes its own `ElementSpec{k}`, neither consulting the registry. MEASURED BEFORE ENABLING, so it is not a latent gate break: all 31 registered friendly constructors build from their own example and yield the declared kind. SHOWN FAILING, which is the point of the row: a probe declaring `DriftSpec` as another kind's friendly constructor -- table binding consistent, product wrong -- passes all three old checks and is rejected by both new ones ("builds drift, not the declared u12_8_probe"). Pinned in `test/runtests.jl` beside the `k3_liar` probe, including the restore of drift's legitimate binding that registering the probe overwrites (a plain `delete!` there leaves the registry broken for every later testset -- measured while writing it).

#### `validate_configuration_metadata` enumerates types by hand

- Row as it stood: state **CLOSED 2026-09-07**; notes: **THE ROW WAS STALE IN EVERY SPECIFIC IT NAMED, AND RE-READING THE CODE RATHER THAN THE ROW IS WHAT SHOWED IT.** Its claim was that a hardcoded type enumeration leaves a new solver or observer unchecked until someone edits a tuple, with `Contracts.jl` carrying a second hand-copy of the solver list. All of that has since been repaired by other rows: the solver and observer loops were totalized by U3-4, the policy and schedule loops by U12-3 (`_concrete_octopus_subtypes`), and `Contracts.jl`'s roster is derived by U4-7 (`_solver_contract_types`), whose tripwire FAILS the contract when a derived solver has no probe entry (`Contracts.jl:3669`). Its three measured staleness examples are all gone too: `GaussianPICPoissonSolver` and `BPMObserver` are covered, and `strong_strong_task_option_schema` exists with its own key-completeness check. **WHAT WAS ACTUALLY LEFT was the difference between those repairs, which no row had noticed:** two of the four tree walks recursed and two did not. The solver and observer loops used a bare one-level `subtypes` and SKIPPED abstract children (`isabstracttype(T) && continue`) instead of descending, so a concrete solver or observer under an intermediate abstract type was invisible to the guard whose whole purpose is to find it -- the trap U12-3 had already fixed for policies, and which U4-7's own docstring names for this very type tree. Both now use the shared recursive helper, so all four walks follow one rule, and the two duplicated comment blocks are gone (the reasoning already lives in the helper's docstring). **Not live today, asserted rather than assumed:** neither tree has an abstract intermediate, pinned as `all(!isabstracttype, subtypes(...))` -- the assertion that stops being true the day one appears. Shown failing on the real two-deep policy tree in process (a one-level walk misses `CUDAExecutionPolicy` and `GPUExecutionPolicy`), and end-to-end in a CHILD PROCESS that injects an abstract intermediate with a concrete leaf into Octopus and asserts the validator refuses it by name. The child is not fastidiousness: a type definition cannot be undone, so injecting it in process would fail every later `validate_configuration_metadata()` in the session. Full record: [`history/metadata_cluster_2026_09_07.md`](history/metadata_cluster_2026_09_07.md).

#### `TrackingTask` records no per-turn timings, so weak-strong timing is external arithmetic

- Row as it stood: state **CLOSED 2026-09-07**; notes: `TrackingTask` now carries `record_turn_times`, read back by the same exported `turn_timings` accessor that serves `StrongStrongTask` -- one keyword, one meaning, two tasks, rather than a second spelling for one idea. Metadata in a new exported `tracking_task_option_schema()`, checked against a CONSTRUCTED task (the U5-4 rule), plus the FIFTH tree walk (`AbstractTask`): policies, solvers, schedules and observers were totalized and tasks were the family still resting on a reviewer noticing -- which this repository's record says fails (U3-5 shipped a task option with no schema, U5-11 a schema unexported). **THE ARTIFACT-LEDGER ROUTE THE DESIGN NOTE PROPOSED WAS CHECKED AND REJECTED**, and `docs/design/run_artifact.md` now says so: the per-execution ledger OVERWRITES (one `(current_turn, elapsed)` pair per `execute!`, live progress rather than history), and `task.artifact === nothing` is a term of the fast-path gate, so attaching an artifact to obtain timings moves the run OFF the loop a benchmark measures -- the route cannot instrument its own motivating case. **THE TRAP, CLOSED STRUCTURALLY:** `TrackingTask` has TWO turn loops and their witnesses disagree -- the weak-strong harness always attaches an artifact and takes the general loop, while `profiling/benchmark_track_cpu.jl` builds a bare task and takes the fast one, so instrumenting only the general loop leaves a green harness and an empty vector for the case the work was for. `_execute_fast_tracking_turns!` therefore takes `record`/`times`/`backend` as REQUIRED POSITIONAL parameters (one call site, so a half-finished job is a compile error), and the `:tracking_turn_timing` receipt carries a `fast_path` field so the suite pins WHICH LOOP RAN rather than that some loop produced numbers. **A BUG IN THE INSTRUMENT BEING MIRRORED, FIXED IN THE SAME COMMIT:** `StrongStrongDiagnostics.record_turn_times` declares "Synchronize at complete-turn boundaries" but synchronized only at the tail, so of the N+1 boundaries the OPENING one was missing and turn 1 -- only turn 1 -- absorbed whatever was queued at entry (beam upload, warm-up launches). It survived because the production benchmark averages turns 100-200, and because the facility had NEVER been tested: `record_turn_times`, `turn_timings` and `diagnostic_summary` appear zero times in `test/runtests.jl`. This is the first in-suite pin of complete-turn timing on either task. Semantics: per-rank under MPI with no collective in the loop or the accessor (the reader takes the max across ranks), cleared per `execute!` so index i is turn `first_turn + i - 1` under a repositioned call, opt-in for storage (8 bytes/turn unbounded against 1e7-turn workloads). Measured payoff: `OCTOPUS_BENCH_TURN_SERIES=1` reports `first_quarter_mean=0.0222 last_quarter_mean=0.0145 drift=0.652x` inside ONE run -- falling, the opposite of what differencing whole-process wall times reported. Record: [`history/tracking_task_turn_timing_2026_09_07.md`](history/tracking_task_turn_timing_2026_09_07.md).

#### The fused luminosity route does not yet cover WRAPPED strong beams

- Row as it stood: state **CLOSED 2026-09-08**; notes: `luminosity_tracking=:fused` now carries luminosity through all three wrappers (record: [`history/luminosity_wrapper_support_2026_09_08.md`](history/luminosity_wrapper_support_2026_09_08.md)). Each forwards the accumulator it used to drop, and all three have the same shape, so each luminous form mirrors the method beside it: `CompositeLine` delegates to `fusedTrackLuminous` over its ops, `MisalignedElement` and `RefTilted` transform, forward to `inner`, transform back. **THE LEDGERED ORDER WAS LOAD-BEARING AND WAS FOLLOWED.** `strong_beams`, the artifact's channel labels and the per-turn push loop all derive from ONE scan, so making that scan wrapper-aware (`_strong_beams_of`, depth-first in line order) fixed all three at once. Relaxing the guard first would have given a wrapped beam a channel that is never written -- the same silent bug the guard exists to prevent, reintroduced by its own fix. **The guard is SCOPED, not lifted:** `:isolated` still refuses wrapped beams, because a wrapper cannot be taken apart to isolate what is inside it without destroying the rigid-body semantics a sub-line exists for; the refusal now names `luminosity_tracking = :fused` as the way out. Measured: a wrapper that does not move the beam does not move the number (nested `===` flat), one that does, does (misaligned differs, and agrees with itself however nested). `RefTilted` is pinned for the first time -- it had been declared in `_hidden_strong_beam_count` since that helper was written and never fixtured, and the same walk now decides which beams get artifact channels, so a miss would be a missing channel rather than only a missed guard. Attribution with two beams is pinned BACK TO BACK deliberately: with a drift between them this fixture's second luminosity is a legitimate 0.0, which is indistinguishable from an accumulator that fills only for the first element.
#### CUDA near-identity pin wobbles (the family ledger)

- Row as it stood: state **ALL THREE MEMBERS CLOSED 2026-09-07**; notes: **MEMBER 2 IS CLOSED, AND IT WAS NEVER A NEW PHENOMENON** (record: [`history/gpic_wobble_mechanism_2026_09_07.md`](history/gpic_wobble_mechanism_2026_09_07.md)). It is the CUDA PIC route's float-atomic deposition nondeterminism -- documented, measured and priced at the TOP OF `src/tasks/strongstrong/pic_cuda.jl` since the 2026-08-05_b audit (U3-6), with a recorded spread of 6.9e-16 to 8.3e-16 against the 6.3e-16 this row called unexplained. **The measurement that dissolved it:** every probe had compared PIC against GPIC and none had compared a route against ITSELF. One process, the failing geometry: PIC alone gives 2 distinct results over 12 calls, GPIC alone gives 2, and the union is 2 -- a single route disagrees with itself. Quantified: PIC's own call-to-call spread 0.00e+00, GPIC's 7.358e-16, and the pic-vs-gpic spread the pin asserts on is 7.358e-16, the same number to the digit. **Every element of the row's framing was a sampling artifact.** "Exactly two profiles": the sequential route shows THREE. "The coin belongs to the gpic fallback": which route shows it FLIPS between configurations (gpic under async+slice_pair; PIC under plain wavefront and under sequential; the spread is the same 7.36e-16 wherever it lands). "Only reachable in-suite": reproduced standalone in about a minute. It hides at n=64 because atomic collisions are rare there -- n=2..64 give 1 distinct result and n=256 gives 10 of 10 -- so a quiet process reads frozen (the 20/20 and 160/160 both come from this), while prior CUDA work changes occupancy enough to expose it. **FIXED: the pin, not the solver.** Determinism would mean ordered reductions instead of atomic deposition, which `pic_cuda.jl` prices and declines; that is an owner-level trade-off and the physics is unaffected at rounding level. What was wrong is that the pin asserted near-equality between two draws of a nondeterministic route, with atol=2e-15 tuned as "3x the measured wobble norm" of a misidentified phenomenon. The tolerance is now DERIVED IN-PROCESS: a second PIC draw at identical inputs measures the route's own spread at that geometry and the comparison admits 4x it, with 2e-15 kept as a floor. Discriminating power is unchanged -- a wrong fallback diverges wholesale at O(kick)~1e-15 and rtol=2e-12 catches it regardless of atol. **Two of my own accounts were withdrawn by measurement and are kept in the record:** a cached-grid account (refuted by instrumenting the cache -- the grid is bit-identical every call, always a fresh build, never a hit) and a `slice_pair_green_growth` lever (confounded: four configurations run sequentially in ONE process varied knob and position together; it vanished when each was given its own process). THE LESSON: when a near-identity pin wobbles, the first question is not how the two things differ but whether either is reproducible alone. PRIOR CONTEXT FOLLOWS.  **MEMBERS 1 AND 3 SOLVED AND FIXED** (record: [`history/cuda_lastbit_fma_2026_09_07.md`](history/cuda_lastbit_fma_2026_09_07.md)): both were the device contracting `acc += (zi - mu) * (zi - mu)` into one `fma.rn.f64` while the host did not. One fix closes both, because `_masked_rms` (member 1) and `_live_z_stats` (member 3) call the SAME `_lane_z_moment(..., Val(2))` -- which is also why member 1's failure was on the unmasked arm and member 3's on the masked one: the arm never mattered, the `Val(2)` did. The host branch now accumulates with `fma`; CPU and CUDA agree bitwise; the sigma pin is back to `==`. **MEMBER 2 IS A DIFFERENT PHENOMENON AND STAYS OPEN.** Contraction cannot produce it: a contraction decision is fixed for a compiled kernel, while member 2's signature is two BIT-IDENTICAL profiles alternating between two calls WITHIN one process, each collide drawing one. The family split this row already suspected is now explained -- member 2 varies within a process, members 1 and 3 never did. **The leading hypothesis is DEAD and the mechanism class is measured (2026-09-07).** The cuFFT plan-eviction account is impossible in this stack: cuFFT holds a handle cache (`cuFFT/*/src/wrappers.jl:138`) but NEVER registers it as reclaimable -- `grep -rn register_reclaimable cuFFT/*/src/` is empty while cuBLAS registers three (`cuBLAS.jl:317-319`) -- and `purge!` is reachable only through that registry, so CUDA.jl's reclaim path cannot evict a cuFFT plan. What the deposit actually does is `CUDA.@atomic charge[...] += w`, a FLOAT atomic add, and float addition is not associative. Measured, 64 particles on a 16x16 grid, 200 reps per geometry in one quiet process: threads=32/blocks=2 gives FOUR distinct charge arrays, while blocks=1 at 64/128/256/512 threads gives ONE each -- and the same one. So the ordering is repeatable within a block and not across blocks, since block scheduling order varies; 2000 reps at blocks=1 gave a single profile, which is why standalone probes read 20/20 "frozen". `_cuda_pic_threads` returns a fixed 256 unless a task scope installs a `ResolvedCUDAPICLaunchConfig` (`interface.jl:306-314`), so the same deposit runs in one block outside a task and possibly several inside one. NOT a defect: nondeterministic ordering is inherent to float atomic deposition, and the alternative (per-block partials plus an ordered reduction) changes every PIC result to buy reproducibility the physics does not need -- the derived atol is the right response and now has a reason rather than an empirical bound. **MECHANISM NOT ESTABLISHED -- two accounts tried and both withdrawn, 2026-09-07.** (a) The cuFFT plan-eviction account is DEAD and stays dead: cuFFT never registers its handle cache as reclaimable (`grep -rn register_reclaimable cuFFT/*/src/` empty; cuBLAS registers three), so CUDA.jl's reclaim path cannot evict a plan. (b) A block-count account was proposed and is wrong: the failing route has 64 particles at `deposit_threads = 256`, so `blocks = cld(64,256) = 1`. (c) An ALLOCATION-LAYOUT account was then measured on a SYNTHETIC 64-particle CIC deposit at that geometry -- 400 deposits over ten pool states gave exactly two profiles, 242/158, matching the ledger's signature -- and it does NOT survive the real route: the actual paired PIC/gpic fixture, with the pool disturbed between the arms (one large alloc/free to 512 MiB, and separately up to 1499 live fragments kept across the second arm), gives ONE profile and max|gpic-pic| = 0.0 over 160 trials. Shape-matching ("exactly two profiles") is not reproduction, and it was persuasive enough to be recorded before it was tested against the real route -- the wrong turn is kept here on purpose. WHAT IS GAINED: standalone stability is now bounded at 160/160 bit-exact including deliberate pool growth and fragmentation, up from the ledger's 20/20, so whatever in-suite state flips the coin is NOT reachable by these perturbations. NEXT INSTRUMENT must come from the suite, not a standalone probe: the capture trap is armed, and the datum worth having is a firing with the pool state and the `:cuda_pic_launch` receipts captured beside the arrays. Retained from (c) as a true but unapplied fact: float atomic adds are order-sensitive and a deposit's result CAN depend on layout.  the failing route has 64 particles at `deposit_threads = 256`, so `blocks = cld(64, 256) = 1` -- block count cannot be the lever. The lever is ALLOCATION LAYOUT. Measured at the real geometry (64 particles, threads=256, blocks=1), 400 deposits across ten CUDA memory-pool states: EXACTLY TWO distinct charge arrays, 242 and 158 occurrences. Same launch shape, same input, different pool layout, two bit-identical profiles each drawn often -- the ledger's signature ("exactly TWO reproducible profiles, and EACH collide call draws one") reproduced on demand in one quiet process. A quiet standalone process reuses the same addresses every run, which is why it read 20/20 bit-exact; a late-suite process's grown, fragmented pool gives the paired PIC and gpic calls different layouts, which is why it straddles. This vindicates the TESTSET's own original attribution ("allocation-layout-dependent scheduling", `test/runtests.jl`), which observation 7's cuFFT "refined model" talked the row out of. The capture trap stays armed at atol=2e-15; evidence file [`history/gpic_wobble_capture_2026_08_19.txt`](history/gpic_wobble_capture_2026_08_19.txt). The original observations 1-12 are preserved below as the record of how this was found.

### Rows retired by the comprehensive-audit fix batch — closed 2026-10-20

The batch (record `comprehensive_audit_fixes_2026_10_19.md`) closed the thirteen Major rows the 2026-10-18 comprehensive audit opened,
ten units proposed by sub-agents and verified by the integrator; each row is reproduced as it stood, followed by its closing.

#### CUDA PIC bounds reduction corrupts results for a thread count that is not a multiple of 32

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-1)**; notes: small: validate `field_threads % 32 == 0` in `CUDAPICLaunchConfig` and `CUDALaunchConfig` for the bounds kernels, or pad the last warp with the neutral element; regression test at threads 100 on offset beams; neighbour audit of every warp-shuffle reduction. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-20 by the comprehensive-audit fix batch, unit P (`fix-cuda-pic-launch`, 2d6d584; proposed by a sub-agent, verified by the integrator): `_cuda_pic_bounds_block_reduce` masks the live lanes of each warp in both shuffle stages (the thread count stays unconstrained in 1:1024); the kernel-level pin is bitwise against the host at every block size (was 0.0 minima at 100, 48, 20, 16, 7, 1 threads) and offset beams at `field_threads = 100` against 128 agree within 1e-10 (were 3.8e-2 in px, 0.22 in py, 0.42 in luminosity).

#### A legal `threads=1024` crashes the default CUDA PIC route on register count

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-2, F-12, F-45, F-215)**; notes: small-medium: route the two bounds launches (and the 47 other raw sites) through `_cuda_launch_capped!`; a launch-site tripwire derived from `grep CUDA.@cuda`; a sweep test at 1024. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-20 by the comprehensive-audit fix batch, unit P (`fix-cuda-pic-launch`, 2d6d584; proposed by a sub-agent, verified by the integrator): the four indexed wavefront bounds launches go through `_cuda_launch_capped!` (new `max_blocks` holds the block scale-up inside the partials' 64 slots), and so does the Gaussian build-moments launch after the batch's first gate attempt found it: under the test process's `--check-bounds=yes` the kernel compiles to 66/76 registers (ceilings 896/768) where a plain process compiles 56/64 and launches 1024; `field_threads = 1024` and `CUDALaunchConfig(threads = 1024)` run the default route with the `:cuda_strong_strong_thread_cap` receipt (requested 1024, resolved 896); the 59 other raw launch sites are pinned by a source-derived tripwire that also checks each pinned kernel's ceiling on a GPU (census: the luminosity bounds kernel was the only raw kernel below 1024). F-215 (the spectral kick kernels, outside the tripwire's file list) is a one-line widening, noted in the pointer row.

#### `green_type=:standard` with the default slice-pair cache diverges CPU/CUDA by 1e-2

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-3)**; notes: medium: move the half-cell sign test off the exactly representable boundary (fix I's class), or realign before expansion; backend-consistency case for `:standard` + `:slice_pair`. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-20 by the comprehensive-audit fix batch, unit Q (`fix-green-standard-cache`, 113682d; proposed by a sub-agent, verified by the integrator): `_pic_align_grid_origins` resolves the half-cell tie by rule inside a measured band (`_PIC_ALIGN_TIE_TOLERANCE = 1e-6` cells; input noise below 1e-10, smallest non-tie residual 0.2) instead of by the sign of a rounding residual the device's FMA flips; CPU/CUDA 7.8e-3 became 5.8e-14, CUDA run-to-run 1.0e-2 became 1.3e-14 with identical cache histories, GaussianPIC 9.2e-3 became 5.8e-14; 199999 of 199999 non-tie inputs bit-identical to the old formula, the `:integrated` and `:lattice` controls unchanged.

#### Strong-strong lines skip survey, aperture and reference-chain binding

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-4)**; notes: medium: run `_bind_apertures`, `_bind_survey`, `_validate_reference_chain` in `_split_strong_strong_line`, give `StrongStrongTask` a loss record route; every probing test first (invariant 2). Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-20 by the comprehensive-audit fix batch, unit R (`fix-strong-strong-binding`, 58950c5; proposed by a sub-agent, verified by the integrator): one shared `_bind_line_entries` runs `_bind_apertures`, `_bind_survey`, `_validate_reference_chain` for both task kinds (`_split_strong_strong_line` compiles flat, binds, then cuts); a cavity in a strong-strong line reads `ds_turn = 100.0` as through a TrackingTask (was NaN) and the one-turn twin agrees; the two-E0 lattice is refused; a `StrongStrongTask` holds one loss record per beam (`loss_record(task, i)`, `loss_summary(beam, task)`), writes `/losses/beam_<i>` equal field for field to the TrackingTask's group, refuses an aperture's corpses naming the aperture, the beam, the count and the remedy, and records a `:strong_strong_line_binding` receipt per beam.

#### A refused `append=true` continuation has already truncated the file

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-56, F-58)**; notes: medium: validate every by-name refusal before the replay truncation; one ordering tripwire over the prepare steps. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-20 by the comprehensive-audit fix batch, unit S (`fix-artifact-prepare-replay`, 4624468; proposed by a sub-agent, verified by the integrator): `prepare_run_artifact!` runs every refusal from the derived table `_RA_PREPARE_CHECKS` before any write (a refused continuation is byte-identical, measured per table entry: 100 rows and cursor 99 stay 100 and 99), probe binds only validate and `commit_run_artifact!` applies the replay rule to every channel and probe at once after the last pre-turn refusal (F-58: a refused window 2 leaves `m1` and `m2` at 10 rows each).

#### `/losses` is rewritten empty by a restarted task under `append=true`

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-57)**; notes: medium: replay `/losses` like the other groups; a restart test with a new task object. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-20 by the comprehensive-audit fix batch, unit S (`fix-artifact-prepare-replay`, 4624468 (joined with unit R's per-beam groups at integration, 705c37d); proposed by a sub-agent, verified by the integrator): `_ra_write_losses!` merges under the replay rule (`_ra_retained_loss_rows`: the earlier windows' rows below the window's first turn and not in this cumulative record, then this record's; counts follow the rows; the summary is the writing beam's): a new task continuing a file keeps windows 1 and 2's rows (were 0 rows, `aperture_counts = [0]`); the same rule holds per `/losses/beam_<i>` for a strong-strong restart (turns `[0, 0, 1, 1]`, counts `[4]`), and a beam line naming another aperture is refused at the prepare with the file left as found.

#### `observe!(::MomentObserver)` leaves a garbage row on a mid-row exception

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-73, F-84)**; notes: small: compute the row, then increment; the receipt after the refusal. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-20 by the comprehensive-audit fix batch, unit T (`fix-observer-row-cursor`, 3a57a6a; proposed by a sub-agent, verified by the integrator): the row is computed, then committed (the count advances only once the row is in the buffer), and the receipt is recorded after the `initialized` refusal as the snapshot twin orders them; the injected mid-row exception leaves no garbage row (was `[0,1,2,3,4,5,<garbage>]`, cursor 0) and the retry yields exactly `0:7` (was `[0,4,5,6,7]`).

#### The artifact cursor is keyed on a turn value and cannot see a fill-value torn tail

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-74, F-59, F-63)**; notes: medium: key the truncation on row count (the cursor's own row index), expose `rows_valid_through_turn` in the readers, refuse a missing cursor. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-20 by the comprehensive-audit fix batch, unit T (`fix-observer-row-cursor`, 3a57a6a; proposed by a sub-agent, verified by the integrator): the cursor is the pair `rows_valid` (the row index the writer owns, keyed on) and `rows_valid_through_turn` (its public meaning), stamped together; the append-open truncates to `rows_valid` first (a two-fill-row torn tail is removed, was `[0,...,5,0,0,6,7]`), every reader returns the blessed rows (20 on disk with cursor 9 read 9, `:record_count` counts valid rows, the table of contents shows `rows` beside `rows_on_disk`), and a missing cursor, a cursor ahead of the extent or a pre-2026-10-19 group with rows is refused by name under `append=true` instead of truncated to zero rows.

#### A zero-voltage survey-bound RF cavity drops its velocity slip

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-91)**; notes: small: move the `iszero(strength)` return below the survey z-shift (or shift and return); the two-cavity ring test with one cavity off. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-20 by the comprehensive-audit fix batch, unit U (`fix-rf-zero-voltage-slip`, ac81fff; proposed by a sub-agent, verified by the integrator): the survey z-shift precedes the `iszero(strength)` return in `_rf_kick`, so a survey-bound cavity at zero voltage is its slip share alone and a bare one stays the identity; the two-cavity F16 ring with one cavity off reaches `nu_s / nu_s(eta_full) = 0.99958` for `(S, 0)`, `(0, S)` and `(S/2, S/2)` alike (were 1.633, 1.309, 0.9996; `rtol = 5e-3`), the one-turn z advance `-eta_full C delta` within 1e-13; the zero-strength rounding class reads the survey (thin bound 8, thick 16, measured 2.0 and 3.0 ulps); F-98's ParamMeta sentence fixed with it.

#### A Float32 beam with an artifact never reuses its loss record

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-117)**; notes: small: compare the slots' eltype to the allocator's widened type; the Float32 + artifact test. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-20 by the comprehensive-audit fix batch, unit V (`fix-float32-loss-record`, b1dbe49; proposed by a sub-agent, verified by the integrator): the slot eltype rule lives in one `_loss_slot_eltype(rep)` read by the allocator and the matcher; a Float32 beam with an artifact reuses its record across `execute!` calls, counts `[2]`, summary `(2, 2, 0)`, two `/losses` rows (were `[1]`, `(2, 1, 1)` with the unattributed warning, one row), CPU and CUDA.

#### Canonical eigenvalue index swapped in resolved multi-member clusters

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-192, F-176, F-177)**; notes: medium: tag recovered modes by eigenvalue match, not position; fix the projector route's trace list for resolved clusters; pin the index for m = 2. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-20 by the comprehensive-audit fix batch, unit W (`fix-cluster-mode-index`, ed152a4; proposed by a sub-agent, verified by the integrator): `_recover_modes` tags each recovered mode with the canonical index of its own eigenvalue (nearest under `_pair_gap`, one-to-one through the shared `_nearest_assignment`, certified below half the cluster's internal gap); `analyze(clusters = ..., longitudinal_mode = k)` returns the requested mode's `tau_s` for both k (was swapped in 26 of 26 and 16 of 16 clusters); the projector route uses per-mode traces for a resolved cluster (its gaps equal the true gaps, the (D17) residual 0.507 gone) and the selection text quotes the selected mode; the three analysis contracts pass, the identities TSV is bitwise unchanged.

#### Three committed scripts die on the 2026-08-18 `MomentObserver(path)` retirement

- Row as it stood: state **open (2026-10-19, comprehensive audit: A-4, F-200, F-236; F-201, F-202 ride along (the other profiling drivers))**; notes: small each: port the three to the artifact form; add every CUDA-requiring validation script to the gate's CUDA arm (the class fix). Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-20 by the comprehensive-audit fix batch, unit X (`fix-dead-scripts`, 498d69b; proposed by a sub-agent, verified by the integrator): the three scripts (and the fourth user the grep found, `profiling/cuda_device_profile.jl`, in its output construction) run on the artifact interface with receipts: the moment-observer CUDA check (28 columns, 1.67e-13 against `rtol 5e-12`), the coherent-modes study (1024 turns: soft-Gaussian Lambda 1.098/1.082, PIC and GaussianPIC 1.196), the PIC benchmark with its eleven environment-switch configurations made real through the solver's own `cuda_*` keywords (two rows with no runtime counterpart dropped, a derived `solver_default` row added, 14 rows timed); the testset "No committed script constructs a retired observer or task spelling" scans 77 scripts against every retirement literal of `src/`. NOT done: the class fix (every CUDA-requiring validation script in the gate's CUDA arm) and the rest of F-201/F-202, both in the pointer row.

#### The MPI seam child's one-rank action arms cannot fail

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-222)**; notes: small: rethrow or fail on any exception that is not the expected refusal; fix the two fixtures that crash at one rank. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-20 by the comprehensive-audit fix batch, unit Y (`fix-mpi-seam-arms`, 8c605a7; proposed by a sub-agent, verified by the integrator): `refusal_direction(f, token)` fails the child by name on any exception that is not the expected refusal, in all five arms; both action fixtures run at one rank with a counting provider (`action_calls = 1` at one rank, 0 above, asserted by the child and the parent; the unfixed child passed with `action = false` while its fixtures threw a `MethodError` and the artifact-view `ArgumentError`); F-223's fixed `tempdir()` names became a per-launch directory. The remaining F-223 sub-items (the nightly script) are in the pointer row.

### Rows retired by the comprehensive-audit fix batch 2 — closed 2026-10-21

The batch (record `comprehensive_audit_fixes_2026_10_20_batch2.md`) closed the five instrument rows the 2026-10-18 comprehensive audit opened,
four units proposed by sub-agents and verified by the integrator; each row is reproduced as it stood, followed by its closing.

#### Contracts that cannot fail or skip where CI runs

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-10, F-107, F-108, F-139, F-140, F-46..F-55)**; notes: medium: distinct override and fallback values in the effectiveness contracts; the twelve false exemptions removed; the stale-exemption tripwire before the CUDA early return; the F6a diversion counted as a failure. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-21 by the comprehensive-audit fix batch 2, unit A (`fix2-contracts`, 4b7ce42; proposed by a sub-agent, verified by the integrator): every contract of the row can fail and was shown failing under an injected regression and passing on the real tree: the effectiveness contracts' override and fallback values differ (`cuda_pic_threads` 64 against `cuda_threads` 128 with the fallback run observed; the analysis contract's `longitudinal_mode` alternative 1 against the heuristic's 2, read off the result), the twelve false exemptions retired (checked 530 to 542, 549 with unit C), the stale-exemption tripwire before the CUDA gate (`:failed` under `CUDA_VISIBLE_DEVICES=""`), the F6a diversion a named failure (20 findings), the PIC pair expectation `nslices^2 * turns` derived from the configuration, a one-thread run `:skipped`, backend types refused, the symplecticity tolerances re-frozen at about 100x the measured residuals in both CPU arms, the MPI forwarded fields derived from `fieldnames`, and the `green_type` field batch 1 left open added to both PIC contracts (`:standard` under the default cache contracted at 7.0e-16, per-pair luminosity 1.1e-14); two cross-file seams closed (`_preflight_solver_kbb` before any mutation, `_float_params` refusing a missing parameter by name).

#### Test suite: checks that cannot fail or skip silently

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-156, F-210, F-212, F-215, F-217, F-220, F-211, F-213, F-214, F-216, F-218, F-219, F-221)**; notes: medium, many small: the listed tautologies, circular pins, gates without `else`, hand lists without tripwires, tolerances widened to data. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-21 by the comprehensive-audit fix batch 2, unit B (`fix2-test-suite`, dca1330; proposed by a sub-agent, verified by the integrator): thirteen findings in 37 testsets, each repaired check shown red under an injected regression and green on the real tree (112 runner invocations, 71 red): tautologies replaced by assertions on the measured quantity, circular pins re-derived from independent references with stated tolerances, `if` gates given visible skips, hand lists derived with tripwires, F-220's harness tolerances re-derived from the measurement (0.12 / 0.01 / 0.05 / 0.05 where 0.60 and 0.80 let a 1.5x luminosity pass; the control asserted), and F-215's eleven `spectral_cuda.jl` kernel rows joined to the launch-site tripwire (the two kick kernels' ceilings 1024 and 896 against their fixed 256, under --check-bounds=yes); two `@test_broken` markers hold the priced inactive-convention refusal. Priced in the record: the cancellation-class bounds (U32-3), the kernel-side fma pins (U37-7), the CUDA route hand lists (U37-10), the walk-set derivation (U31-4), the RNG save/restore (U33-5).

#### Knowledge layer and policies: validators that skip

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-168, F-169, F-170, F-171..F-175)**; notes: medium: declared defaults checked for every key, policy defaults against constructed objects, a symmetric rank verdict in `_mp_resolve_shard`. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-21 by the comprehensive-audit fix batch 2, unit C (`fix2-validators`, 754becb; proposed by a sub-agent, verified by the integrator): `validate_element_metadata` compares every declared default (607 of 607, was 77 of 608), holds runtime maps to method lists, Symbol and type defaults to their alternatives, free text to non-empty, every kind's placement entries to `_PLACEMENT_PARAMS` (13 kinds' 79 drifted hand copies routed through `_placement_param`, which made the seven thin kinds' `misalign_convention` perturbable: effectiveness 537 checked), and a method-less kind to a refusal; `validate_configuration_metadata` compares the CPU, CUDA and legacy GPU defaults with constructed policies; `_mp_resolve_shard`'s verdict is symmetric (four ranks holding 256, 256, 255, 257 all throw naming ranks 2 and 3 where ranks 0 and 1 used to proceed into the next collective), `_launcher_rank_count` reads the global counts before `MPI_LOCALNRANKS`; every injection quoted missed on b9c1253 and caught on the fix; the snapshot byte-identical.

#### Validation scripts: gates, outputs, defaults

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-207, F-224, F-226, F-228, F-237, F-238, F-225, F-227, F-229, F-239)**; notes: medium: `mkpath`, unknown-key refusal, distinct output tags per arm, a receipt that compares two states, gated metrics where print-only, header/output drift. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-21 by the comprehensive-audit fix batch 2, unit D (`fix2-scripts-harnesses`, 21d2cc2; proposed by a sub-agent, verified by the integrator): every script of the row asserts what the run recorded: header lists held to the body at load, unread variables and keys refused by name, distinct output tags per arm, dropped-particle counts, gated metrics where a verdict was print-only, and the PIC benchmark's verdict compares like with like (each row against the CPU row of the same `green_cache`, exit 1 on inconsistency; `solver_default`'s 1.76e-4 against the `:none` reference was the cache's discretisation); the class fix batch 1 left open landed as the full lane's last testset, "CUDA-requiring validation scripts run in the gate's CUDA arm": every CUDA-capable script of `validation/` and `profiling/` is derived from four code markers, must carry one `GATE-CUDA-ARM:` header line (reduced size, verdict token, outputs; or a named exclusion), and runs in a subprocess with the gate's own flags when the process has a device -- 18 scripts in 370 s on the integration tree, four at a time, every exit 0 -- with a visible skip naming them on a CPU-only process; both directions and the README section are tripwires, shown red by name on scratch scripts.

#### Harnesses and examples: assert what the run recorded

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-203, F-204, F-205, F-206)**; notes: small-medium: pass the four gaussian-PIC options, refuse unknown `config.execution`, read the six switch-gated variables or refuse them by name (the crab harness as the template). Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-21 by the comprehensive-audit fix batch 2, unit D (`fix2-scripts-harnesses`, 21d2cc2; proposed by a sub-agent, verified by the integrator): the three example harnesses (`test/examples/{strong_strong,weak_strong,crab_cavity_noise}_tracking.jl` and their examples) refuse an unknown `config.execution` and every switch-gated variable they do not read, name their variables in a header held to the body at load, and pass the four gaussian-PIC options through; the crab harness was the template; the retired-spelling tripwire and the high-energy limit testset stayed green.

### Rows retired by the comprehensive-audit fix batch 3 — closed 2026-10-22

The batch (record `comprehensive_audit_fixes_2026_10_21_batch3.md`) closed eight runtime rows the 2026-10-18 comprehensive audit opened,
each a unit proposed by a sub-agent and verified by the integrator (red on the unfixed base, green on the integrated tree); each row is reproduced as it stood, followed by its closing.

#### Strong-strong solver stack: tripwires, conventions, dead code

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-5, F-6, F-8, F-9, F-11, F-26, F-41, F-13..F-25)**; notes: medium, several small fixes: the 6D CUDA tripwire denominator, the schedule memo keyed by task, the soft-Gaussian luminosity under losses, the node-path dropped tally, the latent verdict split, the allocating luminosity-grid path, the tall-grid `BoundsError` on the multi-process gpic route. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-22 by the comprehensive-audit fix batch 3, unit E (`fix3-strong-strong-stack`, fa262f2; proposed by a sub-agent, verified by the integrator): all twenty findings: the 6D spectral deposit tripwire's denominator, the luminosity-schedule memo keyed by run epoch, `LongitudinalSlices.live` with the soft-Gaussian and spectral default luminosity scales dividing by the live count (PIC's full-count convention pinned beside them), the five-event dropped-node tally on CPU and both CUDA node routes, one joint `_pic_sliced_pair_bad` verdict for both owners, luminosity buffers sized from the luminosity grid, linear-range profile buffers, four dead twins deleted with the launch census recounted, one slicing-method table and one deposit-method tuple, `oftype(S, 0.5)` at three sites, and the `:strong_strong_output` receipt after the last refusal; twelve regression testsets red on da40d39 and green after the merge (`E_red.log`, `E_green.log`); `validate_configuration_metadata()` true, the public-configuration and solver-option effectiveness contracts passed, the PIC-cache and Gaussian backend-consistency scripts passed with the GPU leg required. Priced, not fixed: the spectral family's three mesh-arithmetic copies, the `_cuda_pic_async_luminosity_enabled` switch, fifteen hand-encoded deposit ids, a finite-but-overflowing `:extrema` extent.

#### Tasks.jl walkers and the output tail

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-75, F-76, F-77, F-80..F-83, F-106)**; notes: medium: the `LineEntry` probe arm, the unfireable-schedule warning for all four hook kinds, the stored-turn rule on the output path, the raw-`ElementSpec` thin-kind fold. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-22 by the comprehensive-audit fix batch 3, unit F (`fix3-tasks-walkers`, 6fe2031; proposed by a sub-agent, verified by the integrator): the arc walk forwards a hook placed through `BeamLine` to the hook (probe views carry `s`), a hook inside a whole-compiling line is refused by name at construction and at the compile walk's two sites for both task kinds, one hook table `_HOOK_KINDS` and one enumeration feed a single unfireable-schedule warning naming every hook with `turns` and `first_turn`, the stored turn advances only after the output tail and a failed tail closes the artifact and releases its lock, the `:tracking_output` receipt follows the last refusal, the crash path reconciles the loss accounting once, and raw thin specs fold their declared named strengths from the one registry; four testsets red on da40d39 (59/55, 27/8/1, the table derivation erroring, 10/7) and fourteen green after the merge (`F_red.log`, `F_green.log`).

#### Observers: cost and provenance

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-78, F-79, F-66, F-85..F-90)**; notes: medium: a fused single-pass moment row (the open cost row 14), views for the snapshot's D2H copy, sigma/octaves in the provenance entry. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-22 by the comprehensive-audit fix batch 3, unit G (`fix3-observers`, 6f3fcdd; proposed by a sub-agent, verified by the integrator): the CPU moment row is one fused serial fold emitted by a `@generated` function, bitwise the fold it replaces (sixteen `/moments` fixtures byte-identical) and 15.6x faster at the audit's fixture (40.6 to 2.6 ms, 4.80 MB to 7 KB per 27-moment row at N = 1e5); the snapshot builds from views; `sigma` and `octaves` are in the provenance entry, the slot attributes and the reader; the path registry warns only for a writer still open; the BPM centroid accumulates in Float64 on both paths, records a `:bpm_reading` receipt and stamps its device model on `/bpm/<name>`; one observer placed twice is refused by its cause; `planned_records` and the PredicateSchedule refusal are gone; eight testsets red on da40d39 and green after the merge with the fused CUDA row and the masking twin (`G_red.log`, `G_green.log`); `validate(PublicConfigurationEffectivenessContract())` passed with CUDA; `validation/moment_observer_backend_consistency.jl` passed at gate size.

#### Weak-strong element option values `:chromatic` and `:exact`

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-119, F-120, F-121, F-122..F-125)**; notes: medium: recompute S from z* in the chromatic composite, the small-quantity form in the forward exact drift, the Dual-capable dispersion graph (the 2026-10-18 regression), hvoffset key validation. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-22 by the comprehensive-audit fix batch 3, unit I (`fix3-weak-strong-options`, 32b2b57; proposed by a sub-agent, verified by the integrator): the forward chromatic drift hands the kick the collision point's own `S` (dual-Jacobian residual 4.54e-9 to 2.14e-13 thin, 1.43e-3 to 2.36e-13 sliced), the exact drift forms `H_ex = (px^2 + py^2)/((1 + pz) + ps)` (pz 891.5 to 0.5 ulps of scale; the CUDA re-measurement for the rounding-class row: 0 violations in 18 rows, declarations untouched), a ForwardDiff dual passes through `gaussian_strong_beam_covariance`, `hvoffset` is validated by name and computed in the element's type, `angle[3]`, `curvature[3]` and `mean[6]` are refused when non-zero (the effectiveness ratchet 549/34/23 unchanged), degenerate transverse covariances are refused at construction and compile; five testsets red on da40d39 with the `:chromatic`/`:exact` pins re-pinned by 1 to 4 ulps, green after the merge (`I_red.log`, `I_green.log`); `validation/tracking_backend_consistency.jl` at N = 2000 with the GPU: 34 instances within class. Not re-run: `validation/gaussian_slicing_convergence.jl` and the slicing note's `:chromatic` column (a follow-up candidate).

#### Floor plan and beam-line geometry

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-126..F-129, F-130..F-138, F-232, F-240)**; notes: medium: `ref_tilt` from the merged placement params and on patches and the top-level line, Dual promotion on lines, `find_entries` by kind, the design note's mutation recipe. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-22 by the comprehensive-audit fix batch 3, unit K (`fix3-floor-plan`, 10a4c23; proposed by a sub-agent, verified by the integrator): the floor plan rolls every step, patches included, by the merged placement's `ref_tilt` and the top-level line's; one patch-convention normaliser serves tracking and the survey; the arc sagitta is cancellation-free; line placements refuse `L`, `entries` and `name` at assignment; `BeamLine(; entries)` copies; a dual alignment parameter on a line differentiates like the element's (the wrap type widens); `knob_report` sees line-level knobs; `find_entries` matches friendly types through the registry; the line compile refuses an in-line hook by name and the design note states the rule; eight testsets red on da40d39 and sixteen green after the merge with the MAD-X survey contract (9 of 9 at 7.1e-15) and the surveyed cavity's CUDA class pin (`K_red.log`, `K_green.log`); `validate_element_metadata()` passed (607 defaults); the committed survey table reproduced byte for byte; snapshot unchanged.

#### Beam construction and statistics

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-185, F-186, F-187..F-191, A-6)**; notes: small each: refuse `sigma` with `emit` (and `C` with `R`), a structural statistics pin or one reduction order, `BeamParams` keyword defaults typed. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-22 by the comprehensive-audit fix batch 3, unit L (`fix3-beam-stats`, 8b94c45; proposed by a sub-agent, verified by the integrator): `Beam` refuses `sigma` with `emit` and any two coupling spellings by name; `beam_statistics` under `allow_lost_particles` compacts the survivors and runs the unmasked reductions (masked == survivors bit for bit, the pins back to `==`); every keyword is validated before activation and the draw (a refusal consumes no stream; `cutoff`, `seed`, `rng_id` refused by name); the counter path draws on the host and uploads once (a CUDA beam equals the CPU beam bitwise; recorded CUDA seeded beams move by O(ulp), no CPU bit moves); `write_beam_coordinates`/`read_beam_coordinates` refuse out-of-range, past-the-end, torn and negative records by name; a mixed-type `Phase6DRep` is refused; `BeamParams(; ...)` works with any keyword omitted; `summarize_registry()` lists concrete members only; the source-map tripwire walks nested directories; the catalogue tripwire names every entry's objects; nine testsets red on da40d39 (every count the unit's) and green after the merge with seven lost-particle neighbours (`L_red.log`, `L_green.log`, `L_neighbours_green.log`); `validation/beam_optics_interface_consistency.jl` passed on CPU and CUDA.

#### Knobs: the derivative path and the edges

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-181, F-182..F-184)**; notes: small: registry lookup in `knob_derivative`; the five edge fixes. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-22 by the comprehensive-audit fix batch 3, unit M (`fix3-knobs`, 5de47e0; proposed by a sub-agent, verified by the integrator): `knob_derivative` validates its differentiation variable against the registry (an unknown path refused by name instead of yielding 0.0; a dependent variable refused with directions under `through_registry=true`, the partial under `false`; a forgotten reference refused), with a runnable docstring example the suite executes; five edges (negative-zero literal, `chopprefix`, a constant-only right-hand side, namespace selection through `_knob_under_prefix`, `knob_value(::Real)` the identity); bcast, scalar bcast, barrier and gather_rows clocked under their receipt kinds with a suite tripwire pairing kinds and clocked impls (two-rank probe: four unclocked before, none after); `_script_mode_weakdep_gate` and `resolve_knobs` reading the epoch before the values; two testsets red on da40d39 (23/28/5, 28/4) and six green after the merge (`M_red.log`, `M_green.log`). The wiring view's filter now shares the predicate (integrator commit 840ced9).

#### Analysis driver diagnostics and uncertainty fold

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-194, F-195, F-196..F-199)**; notes: medium: scale `map_uncertainty` with the matrix, the repeated-pair tie order, the mod-2pi tune domain, receipts that say what ran. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-22 by the comprehensive-audit fix batch 3, unit N (`fix3-analysis-driver`, 0c33a60; proposed by a sub-agent, verified by the integrator): `map_uncertainty` and the FD provenance uncertainty fold into `rho_M0` through the scaling's gain `max_ij C_ii/C_jj` (`_scaling_gain`; 63 on the DBA ring) with the four arms reported; `_agglomerate` breaks a capped-chord tie by the smaller gap (a unique eta where one six-member cluster stood); `DispersionRoutes.executed` is the one source for the receipt, the diagnostics rows (`Determined` residuals, executed routes only) and the Newton cap's activity; the coasting canonical area uses the kernel's `1 + ...`; a synchrotron tune is accepted in (0, 2pi) except pi; the closed-orbit receipt carries `effective_atol`; `LinearizedMap` refuses non-6x6 matrices; Bools refused wherever a number is expected; the FD docstring's 2.1e3 replaced by harness-backed 65 and 2.1 with a pin; two testsets red on da40d39 (6/11/3, 21/12/46) and eleven green after the merge incl. the stage-6 identity contract (`N_red.log`, `N_green.log`); the three analysis contracts pass; `validation/twiss_dispersion_identities.jl` byte-identical before and after. The frozen design note's amendments are in the record's section 5.

### Row retired by the comprehensive-audit fix batch 3b (unit H) — closed 2026-10-22

The element-kinds row of the 2026-10-18 audit, briefed with batch 3 and landed after it (its unit's agent ended four times in API timeouts before a fresh agent finished); verified and gated like the others, recorded in the batch 3 record's addendum (`comprehensive_audit_fixes_2026_10_21_batch3.md`).

#### Element kinds: silent reads and conventions

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-92, F-93..F-99, F-160, F-161..F-167)**; notes: medium: undeclared keys refused on the thin kinds, declared defaults read through `getparam`, `bend_fringe` default by kind, the second bend cancellation, the curved-drift quarter-turn guard, the convention stated on the dispersion parameters. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row). Batch 3 (2026-10-22) left this row open: its unit's agent ended three times in transient API timeouts with nothing on disk; a fresh agent was started as the batch went to its gate, and its result lands with the next gated push (verified red on the unfixed base and green on the integrated tree like the others). Record: [`history/comprehensive_audit_fixes_2026_10_21_batch3.md`](history/comprehensive_audit_fixes_2026_10_21_batch3.md).
- Closed 2026-10-22 by the comprehensive-audit fix batch 3b, unit H (`fix3-element-kinds`, c7f5757; proposed by a sub-agent, verified by the integrator): twelve commits (`fix3-element-kinds`, tip c7f5757) on every finding of the row but F-162 (unit J's): raw specs read their declared defaults through the schema (`_declared_param`; F-93), the untyped chromaticity kick promotes over the Float64 floor (F-94), one canonical-dispersion note on all 16 zeta/eta parameters and every coupling mode declared (F-97, F-99; F-98 found closed by batch 2 and pinned), the thin kinds refuse a key their shared runtime reads but they do not declare (F-92), the inert radiation element warns and the unkeyed excitation draw is refused (F-95, F-96), `Linear6DSpec` refuses the matrix beside the optics form with the partner defaults stated in the schema (F-165), the curved solenoid's gauge function and its derivative are one pair (map residual 1.9e-18 to 9.0e-49 in BigFloat; F-166), an unphysical particle dies as NaN instead of aborting the run and a curved drift refuses a quarter turn per step (F-163, F-167), the bend's design excess is cancellation-free at b0 = 2h (757 to 2136 ulp down to 2 to 43; F-161), `bend_fringe` is PTC's BEND_FRINGE declared per kind with the pole-face geometry following its parameters (F-160), the theory note's SAD cubic carries 1/(1+delta) (F-164); eleven testsets red on da40d39 and green on the integrated tree (`H_red.log`, `H_green.log`); `validate_element_metadata()`, the element-parameter effectiveness, PTC-consistency and symplecticity contracts passed; `validation/tracking_backend_consistency.jl` at N = 2000 with the GPU: 34 instances within class; the snapshot unchanged.

### Row retired by the comprehensive-audit fix batch 4a — closed 2026-10-22

The documentation-drift row of the 2026-10-18 audit, swept as a markdown-only batch and recorded in `comprehensive_audit_fixes_2026_10_22_batch4a.md`.

#### Documentation drift: notes, design notes, index, ledgers

- Row as it stood: state **open (2026-10-19, comprehensive audit: F-208, F-230, F-234, F-19, F-64, F-65, F-136, F-180, F-231, F-233, F-235, F-241, F-242)**; notes: small each, one sweep: the Bassetti-Erskine display, the retired "before every commit" rule in five places, the CLOSED rows out of the open ledger, stale status banners and pointers. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row).
- Closed 2026-10-22 by the comprehensive-audit fix batch 4a: the row's 98 markdown items (a read-only worklist expanded from the record through the unit reports U13, U22, U40, U46 to U52, U55) swept through four units in one worktree -- 87 done, one partial pending a run (the near-round harness maxima), three already fixed at HEAD by batch 3 (the SAD cubic's `1/(1+delta)`, the solenoid sqrt-guard paragraph, a todo correction), one deferred (the crab script's hand-copied defaults, 4b) and the rest the integrator's (this record's index entry, this row) or the owner's (two AGENTS.md items, reported); status banners dated with what landed and the record that holds it; `paper/data` and `result/` citations retracted or re-pointed to committed carriers; the Bassetti-Erskine display swapped after verification against the kernel; the doubling-time column's `ln 2`; the 244-finding, 15-Major census; the stale F-id pointers of five other rows; the `.jl` halves (14 leads) deferred to batch 4b; F-19 and F-136 had been closed by batch 3 before the sweep began. Gate: the fast lane on the final tree, markdown-only class.

### Row retired by the in-memory run artifact bookkeeping — closed 2026-11-04

The order-dependent test pin the first fast lane of the record's addendum tree found on 2026-11-04 (the red run is in `in_memory_run_artifact_2026_11_03.md`, section 4 and the 2026-11-04 addendum with its correction), fixed in the commit that carries this note and gated by the full gate named in that commit's message.

#### Order-dependent pin in "Dropped spectral charge is recorded in a receipt, not only in a warning (F-36)"

- Row as it stood: state **open (2026-11-04, seen once, in a fast lane on the in-memory artifact record tree)**; notes: The testset's last CPU assertion pairs the clipped-charge WARNINGS with the `:spectral_box_coverage` RECEIPTS by position (`zip(warned, clipped[1:length(warned)])`, `test/runtests.jl`) and requires equal payloads pair by pair. `_spectral_box_coverage_event!` (`src/tasks/strongstrong/spectral.jl`) records the receipt under the audit's lock and then logs the warning, and the per-solve clipping events of one collide are emitted from the solver's worker threads, so at four threads the audit's receipt order and the logger's warning order can interleave differently and the positional pairing compares one solve's numbers with another's. Measured: the same code ran green three times on 2026-11-03 (two fast lanes and the full gate) and red once on 2026-11-04, on a tree that differed by one markdown file -- 9 of 10 assertions green, the warning budget and the receipt count among them, only the pairing red (log kept under `result/in_memory_artifact/` with RED in its name; `result/` is not evidence, the shape above is). Not a product defect: each channel carries the right numbers; the pin assumes a global order across two channels that no code promises. Shape of a fix: compare the warned payloads against the receipts' payloads as multisets (sorted payload tuples), a `.jl` change and so the full gate. Until it lands, a red at this one assertion with the other nine green is this row, not a regression; the lane is rerun.
- Closed 2026-11-04 by the commit that carries this note: the testset's last CPU assertion now compares the warned payloads against the receipts' payloads as MULTISETS (`payloads_covered`: every warned `(dropped_fraction, nsource)` is some receipt's, with multiplicity -- the `maxlog = 8` budget keeps the warnings a subset of the receipts), checked once in emission order and once reversed, with two negative controls that show the check can fail (a payload no receipt carries, `dropped_fraction = 2.0`; one copy more of a payload than the receipts hold). The product did not change: `_spectral_box_coverage_event!` still records the receipt under the audit's lock and then logs the warning, and each channel carries the right numbers; the pin no longer assumes an order across the two channels that no code promises. Shown: the old assertion red once on unchanged code (9 of 10 green, the lane's log kept under `result/` with RED in its name, not evidence; the shape is), the new assertion green in eight extracted runs at four threads with CUDA active (13 of 13 assertions each, the three new controls included) and in the full gate named in the fixing commit's message.

### Row retired by the multi-process exchange-buffer fix — closed 2026-11-23

Opened and closed on the same day: the row was written from the diagnosis of the owner's Perlmutter
scan failure (read-only), the fix followed once authorised. Record:
[`multi_process_exchange_leak_2026_11_23.md`](multi_process_exchange_leak_2026_11_23.md).

#### Multi-process migration leaks one exchange matrix per turn: `_MP_EXCHANGE_BUFFERS` is keyed by the migrating-particle count

- Row as it stood: Multi-process migration leaks one exchange matrix per turn: `_MP_EXCHANGE_BUFFERS` is keyed by the migrating-particle count | **open (2026-11-23, measured; the cause of the Perlmutter OOM of the 2026-11-22 strong-strong scan)** | `ext/OctopusMPIExt.jl` `_mp_exchange_buffer(role, E, k, n)` caches the send and receive matrices of `_mp_exchange_columns_impl` in a global `Dict` keyed by `(role, E, k, n)`, and `n` is the number of columns of the turn's migration (`pic_cpu_sliced.jl`, the 8-row `cols` of every particle changing slice or rank, and the received total), which changes every turn, so every turn adds one or two new `8 x n` matrices that are never released. Measured on acnlinj4 with the owner's SS9GeV_scan.jl case 1134 reduced to the per-rank load of the Perlmutter job (40,000 e and 16,000 p per rank): at 2 ranks, 300 turns, the Dict held 530 entries and 1587 MiB per rank (keys `(:recv, Float64, 8, 52249)`, `(8, 52252)`, `(8, 52265)`, ...), the live heap after full collections rose monotonically (8 ranks: 365 -> 1706 MB on rank 0 over 300 turns) and RSS grew 5.2 MiB per turn per rank at 8 ranks, 7.5 at 2; a 1,500 MB and an 800 MB `--heap-size-hint` reached the same peak (27.1 vs 27.2 GB at 8 ranks), one rank does not grow, and glibc `MALLOC_MMAP_THRESHOLD_` / `MALLOC_ARENA_MAX` change nothing. On Perlmutter (64 ranks x 2 threads, one 512 GB node, `--gcthreads=1`, 100,000 turns requested) task 0 was OOM-killed after 2.46 h between turns 4000 and 4999, consistent with about 1.3 MiB per turn per rank. Fix: one growable buffer per `(role, E, k)` (the high-water mark, as `_pic_cpu_workspace_pool!` does) returned as the first `n` columns, the contract 'done with the receive matrix before the next exchange of the same role' unchanged; regression test: `_mp_exchange_columns_impl` with a different `n` each call must leave the Dict at a bounded size; then the backend-consistency scripts, the multi-process seam testsets at two and four ranks and the matrix. Probes and logs: `result/oom_repro/` (README there). |
- Closed 2026-11-23 by the commit that carries this note: `_mp_exchange_buffer` keeps one growable
  `Vector` per `(role, eltype, rows)` and hands out the contiguous view of its first `k * n`
  elements (the receive side reshaped to `k x total`); `test/mpi_seam_check.jl` runs forty
  exchanges with forty column counts at 1, 2 and 4 ranks, checks every delivery against the
  documented layout and prints `MPI-XCHG`, which the launcher testset bounds at two new entries
  per rank (unfixed: 80). Measured fixed: 4 entries and 12.4 MiB per rank after 300 turns at 2 and at 8 ranks
  (unfixed 530 entries, 1587 MiB), the ranks' resident memory flat from turn 30 on (8 ranks: 16.2 GB total at every
  sample, unfixed 15.0 -> 26.3 GB), the artifacts bitwise identical to the unfixed baselines.


### Rows retired by the 2026-11-24 ledger touch — closed 2026-11-24

The owner asked on 2026-11-24 for the open ledger to be brought current and its finished rows closed. Five rows had a landed, gated and pushed state cell and were kept open only by owner items or by audit findings priced into them. Each is reproduced below as it stood on 2026-11-24, unchanged, followed by its closing note: the gates and pushes from the commit messages and records, the CI run numbers read from the public `actions/runs` API that day (runs 479 to 486 all success), and where every surviving item went -- two compact rows of `../todo.md` for the owner decisions, the Minor pointer row for the seven Minor findings of the 2026-10-18 comprehensive audit these rows carried (F-60, F-61, F-67, F-68, F-70, F-71, F-179; they were among the 34 ids the batch 4b record counted as belonging to other open rows).

#### The shared linear-optics object `LinearOptics`

- Row as it stood: | The shared linear-optics object `LinearOptics` | **implemented, gated and pushed 2026-11-21 (design `design/linear_optics.md`, record `history/linear_optics_2026_11_21.md`; full gate green with CUDA active, 461 testsets; pushed as c84ed93, 9fb9a2d, 06b64f0, the CI run in the examples batch's commit message); the shipped examples spell their optics as `LinearOptics` points since `history/linear_optics_examples_2026_11_21.md`; owner items 1, 4, 5 closed by the second batch 2026-11-21 and `XY_UNDEF` retired by the third (gates and pushes in their commit messages); the point is the recommended spelling since the fourth (D15, docstrings, help and `public_api.md`)** | One value object (`EdwardsTengTwiss` + `CanonicalDispersion` + phases in a frame) that `Linear6DSpec(o1, o2)`, `Beam(; optics)`, `ChromaticityKickSpec(; optics)`, `LumpedRadSpec(; optics)`, `ThinStrongBeamSpec(; optics)` and the three elementary maps flatten into their stored parameters, and that `linear_optics(result)` builds from a `TwissDispersionResult`. Measured before the design: the symbol `R` meant two things (Linear6DSpec's block `C = adj(R)/sqrt(1 + det R)` vs the Edwards-Teng matrix `R` of XYCoupling, Beam, ChromaticityKickSpec, LumpedRadSpec); now stated in every ParamMeta. Form 2 reaches `Linear6DSpec` (`form1`, `form2`); `XY_UNDEF` refuses nonzero coefficients. Owner items (design note section 4): items 1, 4, 5 closed 2026-11-21 by the second batch (`history/linear_optics_owner_items_2026_11_21.md`, D11-D13: form 2 on `ChromaticityKickSpec`/`LumpedRadSpec` through the point, a stored `form`; `LumpedRadSpec`'s untyped form promoting; `preferred_form=:auto` documented as form 1 with a tripwire). `XY_UNDEF` retired 2026-11-21 by the third batch (`history/linear_optics_xy_undef_2026_11_21.md`, D14). The open item "dispersion in the strong beam" closed on 2026-11-22: `GaussianStrongBeamSpec(; optics)` consumes a dispersive point at the slice level through `gaussian_strong_beam_covariance` with `sigma_delta` (`design/strong_beam_element.md` S2; the thin spec, now deprecated, still refuses one). |
- Closed 2026-11-24 (the ledger touch): every item of the design note's section 4 is resolved -- items 1, 4, 5 by the second batch (D11-D13, `ee62d3e`), `XY_UNDEF` by the third (D14, `890dc64`), the recommendation by the fourth (D15, `ee46879`), and dispersion in the strong beam by `GaussianStrongBeamSpec(; optics)` with `sigma_delta` (`../design/strong_beam_element.md` S2, `9d5c6ee`, 2026-11-22). Gates, each the full gate at CI settings with CUDA active on acnlinj4, from the commit messages: `9fb9a2d` 461 testset summaries, 159,888 passing assertions (90.3 min); `9f3c8c3` 461 and 159,892 (83.9 min); `ee62d3e` 462 and 159,941 (84.1 min); `ee46879`, covering `890dc64`, 462 and 159,941 (84.2 min); the two pre-existing expected-broken checks of "Misalignment maps" in each. Pushes and their CI runs (CPU-only `ubuntu-latest`, standing in for the AVX2 parity arm as on 2026-11-03; read from the public `actions/runs` API on 2026-11-24): `06b64f0` run 479, `9f3c8c3` run 480, `ee62d3e` run 481, `ee46879` run 482 (success at 2026-11-22T05:14Z, first recorded here); all four success. Lessons in `../experiences.md`: "One name on six constructors is six conventions until one object carries it", "A form-2 point is a form-1 point with its modes exchanged", "An option whose rule can never pick one of its values must say so", "A zero 'undefined' enum member is a third branch in every kernel". Nothing left open.

#### One strong-beam element (`GaussianStrongBeamSpec` self-contained)

- Row as it stood: | One strong-beam element (`GaussianStrongBeamSpec` self-contained) | **stages 1 and 2 implemented 2026-11-22 (design `design/strong_beam_element.md` S1-S7, records `history/strong_beam_element_2026_11_22.md` and `history/strong_beam_element_stage2_2026_11_22.md`; gates and pushes in their commit messages)** | `GaussianStrongBeamSpec` takes the strong beam's own parameters or a `LinearOptics` point directly (the stored spec unchanged), consumes a dispersive point at the slice level with `sigma_delta`, gets the user's slice offsets through `offset_slices!`/`offset_slices`, and a 6×6 covariance alone describes it (S6). The deprecated spellings (`ThinStrongBeamSpec`, the constructor's `hvoffset`/`slice_*offset`, `mean`) are kept for existing scripts and warn once per process (S7, owner); `mean` acts in every case (it was inert without a 6×6); `ns = 1` needs no `sigz`. Weak-strong physics and performance measured unchanged on CPU threads, MPI and CUDA. Neighbour audit of both stages `history/audit_strong_beam_element_2026_11_22.md` (2026-11-22): U1-1 `alpha` beside a covariance refused by name, U1-4 `sigz` against a stored 6×6, U1-2/U1-3/U1-7 refusals of the recommended form, U2-1 the one-slice rounding class, U3-1..3 coverage pins, the documentation fixes; nothing deferred. Open: nothing scheduled; removing the deprecated spellings is the owner's decision alone; a turn-dependent offset through a scheduled action remains a candidate. |
- Closed 2026-11-24 (the ledger touch): the design note's stage list ends "Nothing scheduled" (`../design/strong_beam_element.md`, section 3). Stage 1 landed as `9d5c6ee` (full gate at CI settings, CUDA active, 2026-11-22 01:10-02:34 EST: 463 Test Summary rows, 159,963 passed, 0 failed, the 2 pre-existing broken pins; pushed, CI run 483 success at 2026-11-22T08:37Z); stage 2 as `8e8139a` and its neighbour audit as `599d577` (full gate on the tree the two add up to, 05:03-06:27 EST: 465 rows, 160,056 passed, 0 failed, 2 broken; pushed, CI run 484 success at 2026-11-22T12:45Z, first recorded here). Left as the design note states it, not open work: removing the deprecated spellings is the owner's decision alone and is not planned (`../experiences.md`, "A deprecation keeps the code, warns once, and keeps one test"); a turn-dependent slice offset through a scheduled task action, never the element, remains a candidate, as the turn-modulation design already provides for cavities.

#### Twiss and dispersion analysis

- Row as it stood: | Twiss and dispersion analysis | **theory complete incl. mode degeneracy; architecture decided 2026-09-11; stages 1 and 2 landed 2026-09-11, stage 3 landed 2026-09-12, stage 4 (4a + 4b: kernels, analysis object, options, receipts, contract, docs) landed 2026-09-12, stage 5 (element declaration) landed 2026-09-13, stage 6 (identity contract, validation script, DBA-ring example) landed 2026-09-13, stage 7 (the lattice_cells.jl refactor) landed 2026-09-13; stage 8 (external benchmarks: MAD-X, PTC, Xsuite) landed 2026-09-15; stage 9 (the post-campaign targeted neighbour audit) landed 2026-09-16, gated in both local arms on the final tree d9810a2 (the record's gate subsection), pushed 2026-09-16 as be5260c with CI run 442 green at the runner's class (the record's run 442 subsection), and completes the campaign's plan; the DBA-ring example check (2026-09-17) fixed four findings, gated in both arms and pushed 2026-09-18 as 8016b6c with CI run 444 green (the record's section of that date); the row stays open only for the owner items in the stage 9 record's "Ledgered, not fixed" (updated 2026-09-18)** | [Theory](theory/twiss_dispersion.md) Sections 1–13 (Section 13 = mode degeneracy, checked by the [degeneracy record](history/twiss_dispersion_degeneracy_theory_2026_09_11.md)); [design note](design/twiss_dispersion_analysis.md) records the decided architecture, resolution criterion, verification plan and staging; earlier evidence: [initial checks](history/audit_twiss_dispersion_theory_2026_09_08.md), [notation review](history/audit_twiss_dispersion_notation_2026_09_09.md), [literature review](history/audit_twiss_dispersion_literature_2026_09_09.md). Plan (owner adopted 2026-09-11; stages 1–7 are the design note's staged commits, each full-gate class with its ledgers travelling with it and one full gate on the assembled tree before push; stage 8 is the external-benchmark batch the design note's Staging section describes): (1) `feat(analysis)` symplectic kernel, `Determined`/`AmbiguitySet` vocabularies, `one_turn_matrix` with complex-step, finite-difference and ForwardDiff-extension tags, the two suite Jacobian closures switched to it; (2) `feat(analysis)` 4D eigenmode, Mais–Ripken, Edwards–Teng with the uncoupled-FODO and coupled-construction tests; (3) `feat(analysis)` mode clusters, Krein classification, ambiguity set, the resolution-chord measurement table and frozen default; (4) `feat(analysis)` 6D dispersion routes, `TwissDispersionAnalysis`, `analyze`, option schema, receipts, configuration report, validator block and tree guard, effectiveness contract, snapshot, and the rewording of every placeholder-only statement; (5) `feat(elements)` declaration on the derived `Symplectic6DMap`-only kind set plus `:line`, two tripwires, snapshot; (6) `feat(contracts)` identity contract, validation script with README section, executable example with catalogue and runner entries; (7) `refactor(validation)` `lattice_cells.jl` derives its Jacobian from the helper (optional); (8) external benchmarks, each a validation script with stated tolerances and a history record: MAD-X `twiss` on uncoupled and coupled cells (Edwards–Teng `r11..r22`, `betx/bety`, dispersion) via the map export used in the PTC reference machinery, including the rolled equal-tune FODO where MAD-X reports a false instability; PTC `ptc_twiss` coupled Ripken functions and dispersion in the `(s-l, delta)` convention; Xsuite `twiss` W-matrix normalizer and (X2) dispersion readout after the longitudinal-coordinate conversion of theory Section 9.5; (9) post-campaign neighbour audit. Open after that: transport (Section 10), scan continuation (8.8), supplied-covariance mode selection, a public closed-orbit finder. **Stage 1 landed 2026-09-11** (record: [campaign history](history/twiss_dispersion_analysis_history.md), stage 1 section): symplectic kernel (`src/analysis/symplectic_linear_algebra.jl`), `Determined`/`AmbiguitySet` and the pinned status/reason/kind vocabularies (`src/analysis/Analysis.jl`), `one_turn_matrix` with the complex-step, finite-difference and ForwardDiff tags and the extension method (`src/analysis/one_turn_matrix.jl`, `ext/OctopusForwardDiffRules.jl`), both suite Jacobian closures switched to the helper with the inline closures kept as bit-identity witnesses; registry snapshot unchanged; no `analyze`, no analysis type. Measured defaults proposed in the record (rule: accepted ratio below one tenth, rejected above ten): `symplectic_rtol` for exact provenance 64 eps = 1.4e-14 (window [1.9e-15, 5.8e-14]; accepted max 0.013, rejected min 41), row-scaled verdict 1 (accepted max 0.108, an 8% miss of the one-tenth rule, recorded), `closed_orbit_atol` roundoff-derived 64 eps max(1, ||M~||_F) in scaled coordinates (accepted max 1.7e-3, rejected min 5.8e6), FD input keeps the explicit-tolerance requirement with `10 (eps/(2 step) + step^2)` recommended. Standalone counts: kernel 1618, helper 134 (ForwardDiff active), suite extract 1876 with CUDA active, tripwires 32; 29 injected defects each shown red. No lane and no gate yet: one full gate on the assembled batch before the push, to be recorded in the campaign history. Carried to stage 4 from stage 1: the two-arm FD map-uncertainty formula `max(step^2, eps/(2 step)) ||M||` (measured within 0.08 .. 4.7 of the FD error against 0.84 .. 1430 for the design's one-arm formula), the stale "solenoid under complex step" wording (it complex-steps cleanly), and a transverse-only fixed-point test for coasting maps at delta != 0 (the z slip is physics, -3.9e-5 per turn at delta 1e-4 on the DBA). **Stage 2 landed 2026-09-11** (record: [campaign history](history/twiss_dispersion_analysis_history.md), stage 2 section): the 4D eigenmode route (`src/analysis/eigenmodes_4d.jl`: spectrum report, oriented (E3)/(E4) frame with U_4, projectors, covariances, signed areas, per-plane Twiss by (M1), both (M4) evaluations, normal coordinates and actions (E9), the closed-form (E10)-(E14) cross-check matched by eigenvalue trace and guarded at coincident traces) and the Mais-Ripken / Edwards-Teng parameterizations (`src/analysis/coupled_parameterizations.jl`: (M1)-(M16), (M6)-(M8) phases as `Determined` with `:zero_projection`, both Edwards-Teng forms from the normalizer (B10), the map (T7)-(T9) and the projectors (B11), admissibility = `1 + det R > 0` with a positive area weight, `:form_inadmissible`, the 7.5 round trips, thin methods on the frame); nothing exported, no `analyze`, snapshot unchanged, stage guard green. Standalone counts: Part A 21872, Part B 45608, analysis extract 69098 in 24 testsets, tripwires 32; 27 injected defects each shown red (e01a-e11, b01-b15). Every tolerance `c eps kappa` measured: worst accepted ratio 0.073 (A) and 0.078 (B) at c = 64, the (B10) consistency residual at c = 256 (0.048); guard windows by the one-tenth / ten rule: min_gap [1e-6, 2.3e-4] (test choice 1e-6 at the lower edge, its 10x control), stability_atol [7.6e-14, 1e-7] (1e-8 inside), min_trace_gap closed form and map route [2.2e-15, 2.9e-4] (1e-8 inside), floors projection_rtol 64 eps (rejected side exact zeros) and weight_rtol 256 eps (windows per route [5.0e-14, 3.7e-5] normalizer, [3.3e-14, 2.3e-4] direct, [1.0e-14, 2.3e-4] map; the normalizer route clears the rule by 11.4 against the required 10, fragile). All guards and floors are PROVISIONAL test choices, not frozen: stage 3 replaces min_gap by the resolution chord and stability_atol by the per-cluster Schur-block test. Carried forward: to stage 3 the symmetric FODO (kf = -kd = 1.6) is exactly degenerate (gap 4.4e-16, equal traces) and belongs to the definite-cluster path (the design row for benchmark 12.2-1 names it; the stage 2 tests use the design's 1e-3 detuning), a fixture for the `:unresolved_defective` branch and its unmeasured 64 eps floor, the 1e-7 control that the frame refuses but both trace guards accept, pitfall 13's g = 2.13e-9 control for the chord default; to stage 4 the `Determined` shape of labels at a tie (label_margin = 0), of the `Inf` gamma identities at a zero beta and of the normalizer route's consistency residual at the floor, whether form 2 should be presented as form 1 with exchanged labels ((T4) reading; under one labelling an uncoupled cell has exactly one admissible form), one status for coincident traces across routes (frame `:cluster_unresolved`, closed form and map route `:singular_coefficient`), the `AGENTS.md` placeholder-only wording (Staging item 4). No lane and no gate yet: one full gate on the assembled batch before the push. **Full gate 2026-09-11** on the stage 1-2 batch at 1f6f9b7 (record: [campaign history](history/twiss_dispersion_analysis_history.md), "full gate" section): exit 0, 108556/108556 across 252 testsets, CUDA active, nothing skipped, 41 min; the batch is pushed with this record. **Stage 3 landed 2026-09-12** (record: [campaign history](history/twiss_dispersion_analysis_history.md), stage 3 section): mode clusters, Krein classification and the resolution chord (`src/analysis/mode_clusters.jl`: one complex Schur decomposition in canonical order, real-class detection, conjugate pairing, agglomerative clustering by the chord `q = min(2, 2 kappa rho_M1 / g)` with both kappa estimates and a receipt of every candidate, the per-cluster Schur-block stability test with the eigenvalue conditioning `kappa_c` in its scale, Gram inertia deciding definite / indefinite / unresolved with the minimal-polynomial residual in the rule, the N20 frame, N5 projector and covariance, N21 restricted map, the Schur spectral projector, mode recovery with internal chords, `CLUSTER_CLASSIFICATIONS` pinned, no new reason), the dispersion ambiguity set (`src/analysis/degenerate_dispersion.jl`: center, (N11) shape, PSD factor, exact-set versus orientation-envelope kind, the (D12) convention, thin methods on `ModeCluster`; the midpoint is never a dispersion), and the 4D frame rebuilt on the clusters (`eigenmodes_4d.jl`: the stage 2 provisional guards deleted, `_eigenmodes_4d(M; rho_M0, resolution_chord)`, availability in the D11 order; `R(a) (+) R(-a)` is now `:indefinite_cluster`). Nothing exported, no `analyze`, snapshot unchanged, stage guard green. Standalone counts: stage 3 block 20490 in 19 testsets, analysis extract 89634 (plain and ForwardDiff-stacked), tripwires 32, stage 2 updated 88050, stage 1 kernel 1618; 36 injected defects each shown red (a01-a07, a201-a202, i01-i07, 20 fixer injections). The resolution-chord default is FROZEN at `1e-3`: bracket [2.960e-5 (FODO detuned 1e-9, kappa_frame 11.93), 2.959e-2 (FODO 1e-12)], geometric mean 9.36e-4 rounded to a power of ten as the design's own example does; the provisional 1e-4 lay inside the bracket but the rounded mean differed, so the measured value won. Multiplier windows by the one-tenth / ten rule: c_real [0.204, 3.355] (4 was outside, moved to 1), c_stab [5.18, 188.6] (64; the dossier's kappa-blind scale flagged the stable crab ladder unstable and was amended per theory 13.8/13.9), c_gram [1.97, 711] (64), c_mp [5.45, 6.4e5] (64), c_sub [13.1, open) (64), exact-set [5.87, 53.8] (10), N4 frame [27, 7.5e7] (64), PSD [1.5, 5.6e10] with the idempotency use pinning 5.6 (8, thinnest margin); rejected side of all 55 check families above ten (smallest 67); paper cross-check of the prototype's real outputs to 4.1e-14. Twenty-eight review findings, twenty-four fixed. Carried to stage 4: partial splitting of m >= 3 clusters; N5 versus Schur projector as the presented `P_c` (N5 far more accurate near a unit eigenvalue); whether an envelope is shown for a resolved two-mode cluster under an explicit partition; the eigenvalue moduli known to `eps ||u||^2 / 2` under one complex Schur decomposition (two stage 2 pins carry that kappa); the stage 2 result-shape items (label ties, `Inf` gamma identities, `Determined` area weight, form 2 presentation, one status for coincident traces); the `AGENTS.md` placeholder-only wording; the near-collision fixture-row wording (the block-diagonal map is three resolved singletons; the crab ladder is the coupled near collision); the coasting test before `_mode_clusters`. No lane and no gate yet: one full gate on the assembled stage 3 tree before the push. **Stage 4a landed 2026-09-12** (record: [campaign history](history/twiss_dispersion_analysis_history.md), stage 4a section): the 6D dispersion routes (`src/analysis/dispersion_routes.jl`: the coasting test (D23)-(D25) before any spectral step, mode labels by signed (K12) areas, the longitudinal candidate by total signed z-area with a real-class z-content share, the five routes of the pinned `DISPERSION_ROUTES` vocabulary -- eigenplane (primary, (D10)-(D12)), polynomial (D18)-(D19), projector (D26)-(D27) with both factors retained, Newton and fixed point from the (D15) start with a branch check -- the shared (I1) acceptance, isotropy and singular-coefficient guards, the (N16) degenerate branch with eta an ambiguity set, `_dispersion_routes(M, clusters; longitudinal, routes, newton_max_iterations, fixed_point_max_iterations)`), canonical separation, the 6D normalizer, projections, matched covariance and the Ohmi factor (`src/analysis/canonical_separation.jl`: (D3) in the order `M_zeta M_eta`, (K1)-(K5), (K7)-(K14), (M1), (M5), (O1)-(O5), the thin methods `_canonical_separation(M, routes)` forwarding one (D8) evaluation of the primary graph and `_transverse_optics_6d`), nine plus four PROVISIONAL constants measured. Nothing exported, no `analyze`, snapshot unchanged, stage guard green, no new reason. Standalone counts: stage 4a block 17728 in 22 testsets, analysis extract 107362 (fallback and ForwardDiff-stacked arms), tripwires 32, A 12313, B 4591; 37 injected defects each shown red (a01-a08, b01-b06, c01-c09, the stage 3 six in both blocks, r01, the fixer's three); two GREEN injections (c10, r01) became findings and testsets. Oracle table: 39/39 maps of the canonical-dispersion note within 2e-10 with the certified longitudinal index (34/39 under the default z-area heuristic, which by (K12) kappa_sz = h can select a betatron mode (it did on the prescribed-h maps with h < 1/2 and tied at h = 1/2): theory review T1, kept as a labelled uncertified heuristic; 4b decides the policy). Windows by the one-tenth / ten rule: c_graph [2.59, 6.2e10], c_iso [0, 1.76e11], c_coef [3.76, 1.55e8], c_stop [5.79, open), c_coast [0, 2.18e7], c_tie [38.2, 1.23e11] (64 each), c_sep [10.3, 5.14e3] (256), c_triple [9.14, 450], c_ell [28.3, 2.0e8], c_ohmi [44.0, 2.25e13] (64 each); c_inv (256) has NO window under the weak-cavity pins (kappa_route lacks the route's condition; conditioned [53, 816]); no constant moved. Twenty review findings, twenty fixed (the chained separation threw on the crab ladder because (D11) h and the (D8) gate differ by 316 eps h at cond(U_ls); a real-class synchrotron pair was never the candidate; the E9 non-definite branch and the documentation pins had no test). Carried to stage 4b: the certified longitudinal selection (explicit index or continuation datum) before any route runs; a start on the selected branch for the iterative routes; the c_inv kappa or receipt wording; the docstring corrections D1 listed; the two h values in the receipt; which `P_c`, the coasting result's shape, ties and the rounding rule; the required stage 2 guard keywords as options; graded threshold fixtures; `AGENTS.md`'s placeholder-only wording. No lane and no gate yet: one full gate on the assembled stage 4a tree before the push. **Stage 4b landed 2026-09-12** (section "2026-09-12: stage 4b landed" of the [campaign history](history/twiss_dispersion_analysis_history.md)): the analysis object `TwissDispersionAnalysis` with the design's fourteen options (`longitudinal_mode` also takes a synchrotron tune under a nearness guard), `analyze` on a bare 4x4/6x6 matrix, a `LinearizedMap` or anything `one_turn_matrix` accepts, the result tree (`TwissDispersionResult`, `TransverseOptics4D`, `PhysicalOptics`, `AnalysisDiagnostics`, `NormalMode`), `OpticsAnalysisError`, `ANALYSIS_STATUSES`, `matched_covariance`, `normal_mode`, the exported `analysis_option_schema`, ten receipt-issuing consumers, `configuration_report(result)`, the validator block and the `AbstractAnalysis` tree guard, the table-driven `AnalysisOptionEffectivenessContract` (19 probes, 16 inactive entries, 32 receipts, 15 moved, 4 fixed), the registry snapshot (+`TwissDispersionAnalysis`, +`AnalysisOptionEffectivenessContract`), the public_api.md Analyses section and every placeholder-only statement reworded (every element still declares the placeholder; declaration on kinds is stage 5). Verdict: `:passed` / `:degraded` / `:failed`; the default 6D run is `:degraded` by the uncertified z-area heuristic until the caller passes an index or a tune ((K12)); the near-non-symplectic map fails through the (K5) separation, not the frame residual (rho_M0 folds the defect). Nine PROVISIONAL constants measured by the one-tenth/ten rule: the seven analysis multipliers stay at 64 inside their windows (normalizer at the edge, 63.9); the Scaling test-side c 256 -> 2048 and `_ANALYSIS_CONTRACT_FIXED_MULTIPLIER` 64 -> 1024 moved (both were below their windows). Standalone counts: extract 108498 (both ForwardDiff arms), tripwires 32, A 804, B 268, public contract passed (59-79 s); 26 review rows, 24 fixed (raw covariance closure, coasting rows on M_rr, the theory 6.2 phase convention in `_eigenmodes_4d`, the tune guard, kappa = 1 on the reconstruction rows, scaled closed-orbit norm, the `clusters` receipt carries the partition, branch-output observables and four branch probes in the contract); 53 injection runs over 38 defects, each red once (d09 unobservable by construction). Carried to stage 5: element declaration and the two set tripwires; the (E7)/U_6-symplecticity kappa (cond(U) fails resolved frames with tunes 1e-3 apart; the resolution kappa cond(U)||U||^2/chord_min measured, not adopted); a must-reject fixture for the frame, U_6 and covariance acceptances; the design paragraphs to reconcile. No lane and no gate yet: one full gate on the assembled stage 4 tree before the push. **Full gate 2026-09-12** on the stage 3-4 batch (6a580be, ef804f6, aa4edfe) at aa4edfe (record: [campaign history](history/twiss_dispersion_analysis_history.md), "full gate on the stage 3-4 batch" section): exit 0, 147957/147957 across 311 testsets, CUDA active, nothing skipped, 45 min 52 s; the batch is pushed with this record. **CI red on the pushed stage 3-4 batch, 2026-09-12** (record: [campaign history](history/twiss_dispersion_analysis_history.md), "CI run 434 red on f7ee3c6" section): GitHub Actions run 434 on f7ee3c6 failed one assertion of the stage 3 testset `Mode clusters: 200 + 200 manufactured stable maps are resolved singletons` under Julia 1.12.7 on the AVX2 `ubuntu-latest` runner (11405/11406; the file aborts at its first failure) while the local AVX-512 full gate was green; the runner's numerics were emulated locally (`OPENBLAS_CORETYPE=Haswell julia -C haswell`), which doubled two of that testset's worst-ratio pins (23.9 -> 55.7 against 64; 88 -> 178 against 256) and broke the stage 2 projector idempotency row outright (96 eps against 64 eps ||P||^2). Three tolerances re-conditioned with measured windows on both targets (`fix(test)` commit; test file and ledgers only): idempotency carries the chord factor `kq ||U||_F^2` (0.18 / 0.20), the pin on the two kappa estimates' difference moves 64 -> 1024 (they are `1/|h|` of one Schur vector by two arithmetic chains: 23.9 / 55.7 ulps of relative roundoff), the N5 projector sum carries `eps kappa ||U||_F^2` (10.7 / 7.0, pin 128); psum and pn5 pins 4 -> 8. Julia 1.12.6 and 1.12.7 native runs were green: the CPU target, not the version. The batch gate before the next push runs in the native and the AVX2 arm; whether the Verification Matrix names a CI-parity arm permanently is an OWNER DECISION. **Stage 5 landed 2026-09-13** (section "2026-09-13: stage 5 landed" of the [campaign history](history/twiss_dispersion_analysis_history.md)): `TwissDispersionAnalysis` declared in the `analyses = [...]` field of every element kind whose `tracking_methods` contain `Symplectic6DMap` by exact identity and not `NonSymplectic6DMap` (22 kinds) plus `:line` (its tracking methods are `DataType[]`; the design names the union), 23 in all; eight kinds keep `PlaceholderAnalysis` (the five NonSymplectic6DMap-only kinds, `lumped_radiation`, both strong beams); the stage guard's placeholder loop became the design's two set tripwires (derived set == declared set in both directions, no declaration beside the non-symplectic method; no kind list in the test) and a new testset runs `analyze` on every declaring kind's own example and accepts only a result with a pinned status or the documented closed-orbit refusal that `closed_orbit = :warn` degrades (measured: 18 results, 16 `:passed` and 2 `:degraded`; 5 refusals on constant-kick examples); the struct and docstring moved verbatim to `src/analysis/twiss_dispersion_type.jl` included before the elements because `@element_spec` registers at include time; the `@element_spec` docstring template declares the analysis (a template the suite's rule rejects is a trap); the registry snapshot changed on exactly 23 "Supported analyses" lines; the guides, `AGENTS.md` and the design STATUS paragraph say the mixed state. Standalone counts in FOUR arms (native and `OPENBLAS_CORETYPE=Haswell julia -C haswell`, each with and without ForwardDiff): analysis extract 108591 / 108591, the renamed guard 127, the analyzable-kind testset 64, TrackingTask T5 22, `one_turn_matrix` 121 / 134, tripwires 32 / 32; validators clean; `element_help` 124 / 124 in four forms; 12 review findings, 8 fixed as comment or prose, 4 recorded; 20 injection runs, every tripwire and G6 assertion red once. Not adopted here (no owner ruling; analysis-side work): the (E7)/U_6 kappa, the must-reject frame fixture, the normalizer multiplier at 63.9, the presentation questions, the design paragraphs to reconcile; all carried to stage 6. No lane and no gate yet: one full gate on the assembled stage 5 tree, in the native and the AVX2 arm, before the push. **Full gate 2026-09-13** on the CI-fix and stage 5 batch (2e8193c, ea8b52e) at ea8b52e, in TWO CPU arms (record: [campaign history](history/twiss_dispersion_analysis_history.md), "full gate on the CI-fix and stage 5 batch" section): native exit 0, 41 min 06 s, 312 rows, 148050/148050; AVX2 emulation (`OPENBLAS_CORETYPE=Haswell`, `-C haswell`) exit 0, 50 min 10 s, 312 rows, 148050/148050, row-by-row identical, the two CI-red testsets included; CUDA active, nothing skipped in either arm; the batch is pushed with this record. **Stage 6 landed 2026-09-13** (section "2026-09-13: stage 6 landed" of the [campaign history](history/twiss_dispersion_analysis_history.md)): `TwissDispersionIdentityContract` (`src/contracts/twiss_dispersion_identity.jl`, 1255 lines), the physics contract of the analysis: 57 identity rows in three layers (nine reported residual triples re-judged on their values plus the verdict re-derivation, 28 kernel residuals the analysis does not surface, 20 identities recomputed in the caller's coordinates), each `c eps kappa` with kappa the conditioning of the quantity compared and `c` frozen by the one-tenth / ten rule from a multiplier-1 measurement in BOTH CPU arms (native and `OPENBLAS_CORETYPE=Haswell julia -C haswell`; worst frozen ratio 0.0948 in both arms, `k_longitudinal_block_symplecticity`; nine kappas corrected by the review and re-frozen); 17 expected diagnostics of the design's verification table asserted to fire through `analyze` (D1-D14, the h = 0 and negative-h rows reinstated by the theory review; the isotropic and false graphs recorded as not reachable), the design's three absolute pins, the kind sweep derived from `supported_analyses` (23 declaring / 18 analyzed / 5 refused / 0 without example; a declaring kind without an example fails by name); the validation script `validation/twiss_dispersion_identities.jl` (200 + 20 maps, TW-IDENT / TW-DIAG / TW-KINDS / TW-DIGEST, TSV, README section) and the executable example `examples/twiss_dispersion_dba_ring.jl` (a DBA ring with RF as a `BeamLine`, `:degraded` then certified `:passed`; catalogued and in the runner tuple); T1 / T2 with the negatives n1-n7 (+ n3b, n5b) and T3 in `Physics contracts`; snapshot +1 Contracts line. Standalone counts in both arms: `validate` `:passed` on 160 fixture runs, T1 9, T2 157, T3 3, catalogue 20, analysis extract 108757 (native), tripwires 32, example subprocess exit 0; 22 review findings, 15 fixed, 7 recorded; 22 injection cases (T's i1-i5 re-run by the tests review, j1-j5b, P1, the negatives, the catalogue and Core.Box tripwires), every physics or threshold assertion red once. THE VALIDATION SCRIPT IS RED AT ITS DEFAULTS IN BOTH ARMS (exit 1): `k_route_agreement` 1.29e32 on dense map 157 (5 of 400 route runs) because `src/analysis/dispersion_routes.jl` reports a stalled, diverged `:fixed_point` route as status `:none` (a real analysis defect the contract caught; out of the stage's no-`src/analysis` scope, carried to the owner), and `c_scaling_invariance` 1.11 natively on map 98 because the multipliers are frozen on the contract's 20 + 5 maps (the 200-map set would need c = 128; owner decision). Normalizer ratios (carry item 4) 2.47 / 1.80 native, 3.30 / 1.49 haswell, below 6.4: nothing to carry. CI run 435 on 59a2988 green (36 min) closed the run-434 red. No lane and no gate yet: one full gate on the assembled stage 6 tree, in the native and the AVX2 arm, before the push; the theory-reviewer correction to the stage 5 analyzable-kind table (crab_dispersion and thin_rf_cavity degrade by `:unit_eigenvalue`, not by the heuristic) is recorded beside the stage 5 section. **Full gate 2026-09-13** on the stage 6 commit d4e67da, in TWO CPU arms (record: [campaign history](history/twiss_dispersion_analysis_history.md), "full gate on the stage 6 commit" section): native exit 0, 43 min 23 s, 314 rows, 148224/148224; AVX2 emulation (`OPENBLAS_CORETYPE=Haswell`, `-C haswell`) exit 0, 43 min 18 s, 314 rows, 148224/148224, row-by-row identical; CUDA active, nothing skipped in either arm; the commit is pushed with this record. **CI run 436** on e960ca8 RED (2026-09-13 14:32 EDT, 9 min): 4 of 157 in the stage 6 contract testset, the suite's own 0.1 one-tenth pins at 0.154 / 0.125 / 0.115 on the runner's CPU class while both local arms put every row under 0.095 (carried item 3 realized; the contract itself passed there); fixed test-side by the `fix(test)` commit carrying this note: pins at 0.5 naming their row, the 57-row ratio table printed by the testset, no `src/` line changed (record: [campaign history](history/twiss_dispersion_analysis_history.md), "CI run 436 on e960ca8 red" section); its two-arm full gate ran green 2026-09-13 (native 15:12-15:55 EDT, AVX2 15:55-16:38, 314 rows and 148224/148224 in each arm; section "2026-09-13: full gate on the CI-fix commit (21bce7d), in two CPU arms" of the campaign history) and it is pushed with the record commit. **Stage 7 landed 2026-09-13** (section "2026-09-13: stage 7, `lattice_cells.jl` derives its Jacobian from the helper" of the [campaign history](history/twiss_dispersion_analysis_history.md)): `validation/lattice_cells.jl` `one_turn_jacobian` is the one-line wrapper `one_turn_matrix(cell; point=u0).matrix` (line 113) in place of its nine-line complex-step closure; the suite's testset "Lattice cells track and stay symplectic" keeps that closure verbatim as the helper's independent witness (`jac_witness`, `_otm_inline_complex_step`); one `test/runtests.jl` comment, one `validation/README.md` sentence, the design STATUS paragraph and the docs index sentence follow; no code line under `src/` changed (one comment; +22/-22 over 6 files). Re-run record, CPU-only in one environment: the unmodified and the modified script print identical logs and write BYTE-IDENTICAL TSVs (579 bytes, six cells, `cmp` rc 0; four runs of the modified script and an independent re-run of the 21bce7d script agree); the closure-vs-helper audit gives `J_closure == J_helper` exactly (bit-identical) on all six cells at five points (30 rows; the H6 12 rows twice by two authors), symplectic residuals at most 2.4e-15, provenance `runtime_tuple` / `ComplexStepLinearization()` / step 0. Three minor review findings, one fixed as a comment: the helper raises where the closure returned NaN (gate outcome unchanged, path unexercised); the `src/analysis/one_turn_matrix.jl` 167-170 comment still named "the validation scripts" among the closure keepers (reworded, comment only; item 14 closed); a report cited baseline line numbers as after-tree numbers (report corrected). Carried list re-listed as 14 items: item 12's refactor clause closed, item 11 (`_with_longitudinal_mode` keyword copy; the CI-parity arm question) still open. The CUDA-active run of the final script (once the CI-fix gate had ended, 16:39-16:42 EDT, RTX 4500 Ada): exit 0, every cell `cpu/cuda passed` with max diff 1.20e-15 .. 2.35e-15, its first seven TSV columns byte-equal to the CPU-only rows. No lane and no gate yet: one full gate on the assembled stage 7 tree, in the native and the AVX2 arm, before the push. **Full gate 2026-09-13** on the stage 7 commit b89fcab, in TWO CPU arms (record: section "2026-09-13: full gate on the stage 7 commit (b89fcab), in two CPU arms" of the campaign history): native 17:22:14-18:05:10 EDT, AVX2 18:05:10-18:47:53 EDT, 314 rows and 148224/148224 in each arm, row for row the CI-fix gate's counts and no skip; the commit is pushed with this record. CI run 437 on the CI-fix commit ce43179 came back red on the `Physics contracts` one-tenth pin (test/runtests.jl:22368 at ce43179, worst_ratio 0.1537, the copy of the pin that 21bce7d missed). **CI fix 2026-09-13** (run 437, the `Physics contracts` pin): the run-436 fix 21bce7d moved the stage 6 testset's two literal 0.1 pins (the worst row and the per-row loop) to one half and left the third literal 0.1, on the same metric (`idc.metrics[:worst_ratio]`), in the `Physics contracts` block, because its extract RAN that block as a scratch copy (`t3_identity.jl`) and saw it 3/3 green with the old pin, both measured arms putting the worst row at 0.0948; the neighbour was run, not read as the same pin, and the runner (a third CPU class) shows 0.1537 there, run 436's worst. Fixed test-side, no `src/` line changed and the contract's multipliers untouched (a multiplier moves only by the H15 rule): one top-level constant `_ST6_PIN = 0.5` above the stage 6 testset, the pin's rule moved there, read by both testsets; each pin inside a `@testset let` context naming the row and its ratio; and a tripwire last in the stage 6 testset (`_st6_pin_lines` over the suite read by its package path finds the two blocks by title and requires exactly three `ratio <=` pin lines, every one naming `_ST6_PIN`), so a pin can no longer move in one place only; the fix was adversarially reviewed and re-verified in this shape (the tripwire last in the testset so nothing above it is lost to a structural error, the suite read by its package path so an extract of the testset still audits the suite). Standalone in both arms on the reviewed uncommitted tree (package mode, native and `OPENBLAS_CORETYPE=Haswell julia -C haswell`, sequential 19:20:58-19:22:31 and 19:22:31-19:24:03 EDT, `result/gates/cifix2/`): 170/170 in each arm (registration 9/9, the stage 6 pinned testset 158/158 with the tripwire as its one new assertion, the `Physics contracts` identity tail 3/3), worst row `k_longitudinal_block_symplecticity` 0.09476 in both, the tripwire seeing exactly 3 pin lines; four injections: the pin at 0.01 red with `Context: worst = k_longitudinal_block_symplecticity, ratio = 0.0947...`, a literal 0.5 restored in `Physics contracts`, that pin line deleted and the block's title renamed all rejected by the tripwire (predicate false, no throw) (record: section "2026-09-13: CI run 437 on ce43179 red on the Physics contracts one-tenth pin; the pin becomes one constant" of the [campaign history](history/twiss_dispersion_analysis_history.md)). Checkpoint: the fast lane on the reviewed uncommitted tree: exit 0, 19:24:18-19:41:28 EDT (17 min 10 s), `Testing Octopus tests passed`, 299 rows, 146223/146223, the usual 15 heavyweight sections skipped (`Physics contracts` among them), the stage 6 testset 158/158, the pin table's top row `k_longitudinal_block_symplecticity` 0.0948 (the parser reads 298 rows and 146105 on this log: the `Test Summary:` header at log line 595 is interleaved with a stderr WARNING and an `@info` block, its row `CPU solver stack is thread-count invariant` 118/118 standing at line 691; `grep -c` finds all 299 headers and 146105 + 118 = 146223); one full gate on the tree, in the native and the AVX2 arm, before the push (expected against the stage 7 gate: the stage 6 testset 157 to 158, `Physics contracts` 17 to 17, 148224 to 148225 in 314 rows per arm; the fast lane 146222 to 146223 in 299 rows); the runner's 57-row table sits in the admin-walled run 437 log, and any runner row above 0.25 reopens the pin decision. **Full gate 2026-09-13** on the second CI-fix commit 1268b54, in TWO CPU arms (record: section "2026-09-13: full gate on the second CI-fix commit (1268b54), in two CPU arms" of the campaign history): native 20:16:09-20:59:16 EDT, AVX2 20:59:16-21:44:53 EDT, 314 rows and 148225/148225 in each arm, the stage 7 gate's counts plus the one tripwire assertion (the stage 6 testset 157 to 158) and no skip. This record is the LAST commit before the push, which carries b89fcab, c1b7453, 1268b54 and the record (four commits on ce43179); the CI run on the new HEAD is the check of the fix (both gate arms keep the worst identity row at 0.0948; the runner's printed 57-row table is the measurement of its CPU class, and any runner row above 0.25 reopens the pin decision). CI run 438 on 180ce70 green (34 min 40 s, 2026-09-13 22:44 EDT), the first run of the stage 7 refactor and the check of the second CI fix: the runner keeps every identity row under the one-half pin; closes the run-436 and run-437 reds. M1 fixed 2026-09-14 (the `fix(analysis)` commit of 2026-09-14; its SHA is in the history's gate record section): `_route_from_graph` rejects an iterate with `converged = false` as `:not_invariant` before the (I1) floor is consulted (`src/analysis/dispersion_routes.jl:769`, form A2, the graph still reported; the floor `256 eps kappa_route` grows with `||D||^2` while the normalized residual is at most 3, so on a diverged graph it accepted anything), regression test on the census maps 89 and 157 shown red on 180ce70, `converged` added to the route diagnostics rows; kappa_route itself untouched (the kappa_route commit, items 6 and 12); the history's section "2026-09-14: M1, an unconverged iterate is :not_invariant". Tripwires added 2026-09-14 (test(contracts), stage 7 items 3 and 9): n8, a probe verb failing every kind's example, shows `kinds_failed_example` counted and the kinds named; the D-row count pin `maximum(dnums) == 14` beside the contiguity pin; the 0.25 re-open rule written beside `_ST6_PIN` and in the contract's multiplier docstring; the 57-row table also emitted as `GITHUB_ACTIONS` `::notice` chunks (at most six, under 1 KB each) so the runner's rows are readable without a token; no new ratio pin, no `ci.yml` line; the history's section "2026-09-14: the identity contract's tripwires". `_with_longitudinal_mode` 2026-09-14 (refactor(analysis), stage 7 item 11b): the two identical `fieldnames` rebuilds of an analysis with its longitudinal mode pinned (contract 583-584, runtests 1118-1122 on 180ce70) are one private helper after the analysis constructor, index >= 1 and every other field carried by derivation, with its own testset; own commit by the scope rule; the history's section "2026-09-14: _with_longitudinal_mode". Validation script 2026-09-14 (feat(validation), stage 7 item 5): `report_identities` prints the two normalizer metrics (`value / rho_M1`, printed nowhere before) as `TW-NORMALIZER` lines and TSV rows, the header naming the freezing set (the contract's 20 + 5) against the script's 200 + 20; measured on 200 + 20 by this commit: reconstruction 5.335895e+00 native / 1.316640e+01 haswell (pin 64), symplecticity 5.437241e+00 / 5.803081e+00 (pin 32); the gate at script 204 untouched, so the exit status at the defaults does not change (native red on `c_scaling_invariance` map 98 until the M3 decision, item 2); the kappa question of map 42 stays with the M3 driver; the history's section "2026-09-14: carried item 5, the validation script prints the normalizer metrics". M3 driver 2026-09-14 (docs(history), stage 7 item 2): the identity rows at multiplier 1 on every fixture of the 200 + 20 set in both arms (the table is recorded in the history's section "2026-09-14: the M3 driver, the identity rows at multiplier 1 on the 200 + 20 set (docs(history) commit)"; the driver reproduces the frozen 20 + 5 table for all 57 rows): 21 of 57 rows would change `c` if re-frozen on 200 + 20 (x2 to x16), 19 native / 17 haswell rows above one tenth of the frozen `c` (one above `c`: `c_scaling_invariance` 1.112 native, map 98), single-fixture arm splits up to x156, the U_6 reconstruction ratio tracks the third tune (rho -0.57 / -0.64) and not cond(U_6) or the internal gap; the freezing-set decision (item 2) is the owner's; the history's section "2026-09-14: the M3 driver, the identity rows at multiplier 1 on the 200 + 20 set". Review corrections 2026-09-14 (test(analysis), the carried batch): a read-only review workflow of the batch (theory, compliance, runner, tests; adversarial verifiers) confirmed six findings, one medium: the `_with_longitudinal_mode` testset's fixture left nine of thirteen options at their defaults (now all thirteen away from default and asserted so, 16 -> 29 tests); the M1 testset gains the direct kernel call in the vacuous-floor regime its record described (63 -> 67); n8 pins every declaring kind's example failed (166 -> 167); the validation script's dry-run check is a suite testset (13 tests; `Printf` becomes a test dependency); four wrong anchors or descriptions in the batch's sections are corrected by addition; two new carried items (13: the (I1) diagnostics tolerance mirrors the kernel floor by hand; 14: AGENTS.md:160's timing clause against the per-push rule); the history's section "2026-09-14: the carried batch reviewed; three tests strengthened, the dry-run check in the suite, six record corrections (test(analysis) commit)". **Full gate 2026-09-14** on the carried batch's final tree 7e08248 (seven commits on 180ce70: 0f61cef, 90af63f, a418b56, c43e50f, b2d8e83, 9f3cce6, 7e08248), in TWO CPU arms (record: section "2026-09-14: full gate on the carried batch (seven commits on 180ce70, final tree 7e08248), in two CPU arms" of the campaign history): native 01:44:36-02:28:34 EDT, AVX2 02:28:34-03:11:59 EDT, 317 rows and 148344/148344 in each arm, the second CI-fix gate's counts plus the batch's three new testsets, nine stage 6 assertions (158 to 167) and the M1 commit's one assertion in the E13 route testset (51 to 52), no skip, CUDA active. This record is the LAST commit before the push, which is a separate ask to the owner; the CI run on the new HEAD is the check at the runner's CPU class (the `::notice` table, the `Printf` test dependency, the rows after M1; any runner row above 0.25 re-opens the pin decision). **Item 2 decided 2026-09-14 (feat(validation)):** the owner kept the contract's 20 + 5 maps as the freezing set (option a, the M3 table in hand): the 57 multipliers and the struct defaults stand, the script's 200 + 20 default stands, its native red on `c_scaling_invariance` (map 98) stays until items 6/12 (the M3 record finds no conditioning correlate for the row); the script prints a machine `TW-TENTH` line (rows above one tenth / one quarter / one half / one of their `c`: native 19 / 8 / 2 / 1, haswell 17 / 6 / 3 / 0 on this tree; the M3 record's hand-read 19 / 17 and 8 / 6 confirmed), the dry-run testset 13 to 15 assertions; CI run 439 on b19003b green (33 min 32 s), the runner's 57-row table read through the public annotations API (no token, item 3's token question closed; host `sapphirerapids`, worst 0.1537 as at runs 436/437, none above 0.25; 23 rows unlike either local arm, 10 above both, unreproduced by eight local configurations, `result/gates/ci_carried_run439_table.md`); the owner's yes on item 3 (0.25 stands as the re-open threshold, the rule beside `_ST6_PIN` unchanged; items 2 and 3 closed); the history's section "2026-09-14: carried items 2 and 3 decided, the freezing set stays the contract's 20 + 5 (option a) and 0.25 stands as the re-open threshold; the TW-TENTH line; CI run 439 recorded". **Item 4 decided 2026-09-14 (docs(analysis), carried item 4):** the landed kappa `rho_M1 cond(U)` of the (E7) and U_6 symplecticity acceptance tests stays (nothing executable changes); the near-degenerate ladder's false FAIL (`R(0.5) (+) R(0.5 + delta)` rotated by 0.3 FAILS the frame acceptance for delta <= 1e-3 with `cond(U_4) = 1`, multiplier-1 ratio between 0.1 / delta and 0.9 / delta) is an accepted, documented limitation (the docstring of `_FRAME_ACCEPTANCE_MULTIPLIER`); the resolution kappa `cond(U) ||U||^2 / chord_min` is declined (it moves against the U_6 symplecticity ratio on the 200 dense maps, rho -0.54 / -0.52, and against cond(U_6), -0.50); the derivation pass (owner decision (d), condensed in the history's section "2026-09-14: the carried item 4 derivation pass, condensed record ((E7) frame, U_6 symplecticity, U_6 reconstruction)") finds the (E7) residual FIRST order in the eigenvector error with the derived kappa `cond(U_4) / _pair_gap` (cross-checked by three independent agents; H15 c = 16 on 200 + 20 against the landed 128), the U_6 symplecticity residual equal to the frame's (E7) plus an eps-sized separation term (cond(U_6) does not enter; derived c = 8 against the landed 64 / contract 32), and the U_6 reconstruction's tune dependence the longitudinal block's `det - 1` divided by `beta_s sin mu_s` (exponent 0.3-0.4 against 1 / sin mu_3, not 1; kappa 1 and c 64 stay); the two U_6 derivations are single-agent, not cross-checked; the wording "second order" at lines 45-46 and 1299 of the analysis file is corrected to first order; the kappa change is decision (e), not started; the 32-versus-64 harmonization is deferred to the kappa change, if the owner orders one; the history's section "2026-09-14: carried item 4 decided, the landed kappa rho_M1 cond(U) stays for the (E7) and U_6 symplecticity tests, the near-degenerate ladder's false FAIL is an accepted limitation, the resolution kappa is declined; the read-only derivation pass (docs(analysis) commit)". **Items 6 and 12 landed 2026-09-14 (fix(analysis), the kappa_route commit):** kappa_route re-derived (`_kappa_route`, one helper in place of three formulas; the weak cavity's polynomial graph accepted; `r_primary_route_invariance_i1` 32, `c_d14_graph_invariance` 16 and `k_route_agreement` 8 re-frozen by H15 in both arms; the stage 4a c_inv window EMPTY on its rejected side, 256 kept, the constant's move and flag F4's coverage fixture the owner's; the history's section "2026-09-14: kappa_route re-derived (stage 7 items 6 and 12; fix(analysis))"). **Second full gate 2026-09-14** on the second carried batch's final tree b4e4f85 (five commits on b19003b: 5873e58, 35a3585, 43ac3aa, 60838d0, b4e4f85), in TWO CPU arms (record: section "2026-09-14: full gate on the second carried batch (five commits on b19003b, final tree b4e4f85), in two CPU arms" of the campaign history): native 21:44:22-22:30:00 EDT, AVX2 22:30:00-23:15:03 EDT, 317 rows and 148378/148378 in each arm, the first carried gate's counts plus the batch's 31 assertions in the vocabulary-pin testset (11761 to 11792, the kappa_route commit's four nested testsets), one in the M1 testset (67 to 68) and two in the dry-run testset (13 to 15, the TW-TENTH line), no skip, CUDA active. This record is the LAST commit before the push, which the owner approved 2026-09-14 22:24 EDT conditional on a green gate; the CI run on the new HEAD is the check at the runner's CPU class (the three re-frozen rows `r_primary_route_invariance_i1` 32, `c_d14_graph_invariance` 16 and `k_route_agreement` 8 at the runner; any runner row above 0.25 re-opens the pin decision). Stage 8 benchmark A (MAD-X twiss on its exported one-turn maps) landed 2026-09-15: the shared fixture module validation/twiss_benchmark_cells.jl, the frozen tables twiss_benchmark_maps.tsv and twiss_madx_5.03.06.tsv, and validation/twiss_madx_benchmark.jl at TW-MADX-DIGEST 387 0 0.40503179603364126 on both arms (record: the history section "2026-09-15: stage 8, benchmark A"). Stage 8 benchmark B (PTC ptc_twiss with the RE flipped to (s-ell, delta)) landed 2026-09-15: ptc_twiss_madx_5.03.06.tsv and validation/twiss_ptc_benchmark.jl at TW-PTC-DIGEST 257 0 0.59499739575161859 on both arms, with the W1 miss traced to the PTC internal proton mass 0.938272081358 GeV and the twins built at the PTC effective beam (D19; record: the history section "2026-09-15: stage 8, benchmark B"). Stage 8 benchmark C (the normalizer and (X2) readout against xtrack 0.112.0) landed 2026-09-15: xsuite_twiss_xtrack_0.112.0.tsv with its provenance sidecar and the pure-Julia consumer validation/twiss_xsuite_benchmark.jl at TW-XSUITE-DIGEST 1060 0 0.99100645626558559 on both arms, C3 gated (record: the history section "2026-09-15: stage 8, benchmark C"). Stage 8 closed 2026-09-15 with the batch gate on both arms and the light contract src/contracts/twiss_external_reference.jl (record: docs/history/twiss_external_benchmarks_2026_09_15.md and the closing history section). **Stage 8 full gate 2026-09-15** on the stage 8 batch's final tree 99562f2 (seven commits on 1b1b6da: bf7ac2d, 78cfcfd, 0df0190, d5fc720, a351d74, ebaa8b1, 99562f2; the first two attempts, on a351d74 and ebaa8b1, were red in both arms at the stage 6 pin tripwire and at the Core.Box sweep, fixed by ebaa8b1 and 99562f2, and the fixed tree ran the fast lane before the gate), in TWO CPU arms (record: the subsection "The two-arm full gate on the final tree 99562f2" of the closing section "2026-09-15: stage 8 closed, the external benchmark batch gated" of the campaign history): native 17:37:05-18:21:09 EDT, AVX2 18:21:09-19:04:48 EDT, 318 rows and 148394/148394 in each arm, the second carried gate's counts plus the batch's eleven assertions in the new registration testset and five in `Physics contracts` (17 to 22), no skip, CUDA active; the contract standalone in each arm after the gate: `external twiss references certified: 691 rows (madx 81, ptc 111, xtrack 499), worst ratio 0.3567635076251463 (xtrack Rd_1e-3 ET_bety_edw_teng)` / `external twiss references certified: 691 rows (madx 81, ptc 111, xtrack 499), worst ratio 0.3567635076251463 (xtrack Rd_1e-3 ET_bety_edw_teng)`. This record is the LAST commit before the push, approved by the owner on 2026-09-15 conditional on this gate being green in both arms ("After gate green, please push."); the CI run on the new HEAD is the check at the runner's CPU class (the contract's 691 rows first seen there; the TOL-F row `xtrack Rd_1e-3 ET_bety_edw_teng` at 0.3567635076251463 of its bound is the row to read first). Stage 9 (2026-09-16): the post-campaign targeted neighbour audit of 93e1720..7711a8a, recorded as the last section of `docs/history/twiss_dispersion_analysis_history.md` (one workflow, 44 units, 220 leads, 199 survived three skeptics per lead: 3 major / 35 moderate / 118 minor / 43 style; the per-unit table, the sweep reports and the ledger are untracked under `result/twiss_impl_2026_09_11/stage9/`). Fixed: the (I1) invariance floor `c_inv eps kappa_route` had no cap, so a route whose amplification lifted it to or above the normalized residual's triangle-inequality bound 3 certified any graph (`_INVARIANCE_RESIDUAL_CAP = 3.0`, refused as `:singular_coefficient` with the graph reported; S2b-1 = U5-1-1); the real-class floor `tau_real` took `sqrt(rho_M1) * max(1, opnorm(M))` where the bound is `sqrt(rho_M1 * max(1, opnorm(M)))` (S2a-1; re-measured, `_REAL_CLASS_MULTIPLIER` kept at 1; since batch 4b, 2026-10-23, its window is measured every run by the testset "Mode clusters: the real-class floor's window is measured from the tree: rotated Jordan pairs stay real-class, the smallest complex pair stays complex (F-193)" -- accepted 0.295, rejected 33.6 at multiplier 1, window [2.95, 3.36]); seventeen moderates (constructor `ArgumentError`s, the coasting-map `longitudinal_mode`, the K7 row tolerance, the Krein-quartet trace, the identity contract's folded verdicts, the PTC layer coverage row and the `BETA12`/`BETA21` both-miss gate, two test tautologies, the acceptance-windows kappas) and ninety-three minor and style edits, every fix with a regression test shown red on 7711a8a. Owner items left in the record: `_REAL_CLASS_MULTIPLIER` (the one-tenth / ten window is empty once the extended family counts), a floor in [1, 3) still admits the zero graph (beside K11), the K11 exponent, the maps TSV header (sha256-pinned by the Xsuite sidecar; the producer's docs carry the fix). Gate: extracted source sweeps, the fast lane, then one two-arm full gate on the final tree, recorded in the gate subsection of the stage 9 record; pushed on the owner's approval as be5260c, CI run 442 green (the record's run 442 subsection). The DBA-ring example check (2026-09-17, the record's section of that date): four findings fixed in 828ccef (the heuristic's degradation message made unconditional and naming the canonical-index semantics, the example printing (echoed member, partner) beside each normal mode and stopping after run 1 with the analysis's reason when no synchrotron mode is selected, the F3 row corrected), reviewed read-only (wf_c6ea7028-38b, 65 claims; one major, fixed in the same batch: `dispersion.longitudinal` echoes the pair member with positive imaginary part, not the oriented eigenvalue's index, equal only for mu_s > pi), gated in both arms on ce0bdf2 (324 rows, 148544/148544, one new row against the stage 9 gate), pushed 2026-09-18 as 8016b6c with CI run 444 green at the runner's class (the record's run 444 subsection). **2026-10-19 comprehensive audit:** A-1 re-measured the recorded re-freeze item (`c_scaling_invariance` 1.11x on dense map 98); new in this family F-192 (Major: canonical index swapped in resolved m = 2 clusters), F-176, F-177, F-139, F-140, F-194 to F-199, F-121, F-179 — record `history/comprehensive_audit_2026_10_18.md` §4, rows in §7b. **2026-10-22:** F-192, F-176, F-177 closed by fix batch 1 (unit W), F-139, F-140 by batch 2 (unit A), F-194 to F-199 by batch 3 (unit N), F-121 by batch 3 (unit I); F-179 (the `_dispersion_graph` h-floor, sibling of F-121) remains, in the Minor pointer row. |
- Closed 2026-11-24 (the ledger touch): the campaign's plan -- stages 1 to 9 and the DBA-ring example check -- completed on 2026-09-18 with `8016b6c` and CI run 444, and the 2026-10-18 audit findings priced onto the row closed with the fix batches (F-192, F-176, F-177 batch 1; F-139, F-140 batch 2; F-194 to F-199 and F-121 batch 3; F-193 batch 4b). The row stayed open for the owner's items in the stage 9 record's "Ledgered, not fixed" (`twiss_dispersion_analysis_history.md`); those are carried by the compact row "Twiss analysis: the owner's acceptance-shape items" of `../todo.md`, and the one Minor finding still on this row, F-179 (the `_dispersion_graph` h-floor), by the Minor pointer row. No measurement in the row changed.

#### Turn-by-turn lattice modulation: crab cavity phase and amplitude noise

- Row as it stood: | Turn-by-turn lattice modulation: crab cavity phase and amplitude noise | **stages 1-4 landed (1-2 pushed 2026-10-13 as 148d39a, CI run 447 green 2026-10-13; 3-4 committed 2026-10-13 as b99f6b7, gated the same day in both CPU arms with CUDA active, pushed 2026-10-13 as 6995151, CI run 448 green (znver5, 22 min))** (records: [`history/turn_modulation_stage1_2026_10_12.md`](history/turn_modulation_stage1_2026_10_12.md), [`history/turn_modulation_stages3_4_2026_10_13.md`](history/turn_modulation_stages3_4_2026_10_13.md); design: [`design/turn_modulation.md`](design/turn_modulation.md)) | At design time (2026-10-12): `TrackingTask` has a per-turn `update!` hook that no element extends, and the runtime crab cavity is immutable, so a parameter cannot change inside one run except by a knob retune and a full line recompile per `execute!`. Decided: the variation is element-owned per-turn state realised once per turn on the host (not a per-particle kernel draw as in `LumpedRad`); the hook becomes a PURE `update(elem, ctx)` returning the same concrete type and the fused tuple is rebuilt each turn with `ntuple(..., Val(N))` (measured 20 ns / 40 elements and 353 ns / 200, zero allocation; `map` over a >32-tuple allocates 79 kB); no new runtime cavity: a compile-time wrapper `TurnModulated` (nominal, realised, rule), the third sibling of `MisalignedElement` and `RefTilted`, forwards tracking to the realised element and drops to it at CUDA launch; nominal and realised stay separate so the contextless path tracks the noiseless cavity; rules `realize(rule, base, ctx) -> (element, rule′)`: white and a per-turn TABLE at stage 1, Voss-McCartney pink at stage 2 (measured spectra in the note), FIR/IIR documented; the table rule is a pure CONSUMER of additive per-turn offsets in the parameter's own unit (owner decision: spectrum synthesis, revolution frequency and normalisation are the producer's), owning only indexing by absolute turn, length/finite/type guardrails and artifact provenance. Stage 1 owes: the `update!` -> `update` rename grep, segments holding their tuple by reference, the wrapper joining the four walks and the BPM observer (marker 2026-10-12: the observer holds no wrapper list, U12-10 made unwrapping structural, so nothing was owed there) with a DERIVED wrapper set and tripwire, `phase_noise`/`strength_noise` on the crab spec with metadata, the CUDA conversion verified through the nested tuple (the one untested step), tests 1-8 of the note's section 8. Full gate, CUDA active. Open before stage 1: rule on a knob-driven parameter; one rule per harmonic for both planes or per plane; Float32 table on a Float64 line. **Stage 1 landed 2026-10-12** (record: [`history/turn_modulation_stage1_2026_10_12.md`](history/turn_modulation_stage1_2026_10_12.md)): the pure `update`/`update_line` hook replacing `update!`, the `TurnModulated` wrap (realised element in the field `inner`), `WhiteNoise(sigma; rng_id)` and `TurnTable(offsets; name)` as per-harmonic `phase_noise`/`strength_noise` entries on the crab cavity with metadata, the window check before any turn, the duplicate-stream warning, the `:turn_modulation` receipt and the run artifact's `/turn_modulation` group with its reader `turn_modulation_provenance(path)`. Decided in the owner's absence from the note's defaults (owner to confirm): a rule beside a knob-driven parameter is allowed (the knob resolves at compile into the nominal cavity, the rule adds its offset at run time); one `strength_noise` rule per harmonic moves both planes; a Float32 table on a Float64 cavity is refused at compile, no promotion. GPU finding: the wrapper's `Adapt.adapt_structure` (the method the launch reaches; `CUDA.cudaconvert` on the wrapper would not be) was applied for a wrapper directly in the fused tuple but not for one nested inside `CompositeLine`, `MisalignedElement` or `RefTilted` (KernelError naming `.rule`), fixed with `adapt_structure` methods on the three containers. Open for the owner: `update` is also exported by CUDA.jl, so a session with `using Octopus, CUDA` writes `Octopus.update` (the suite is unaffected; renaming is the owner's call); a table on a ForwardDiff dual-typed cavity is refused by the type check (tables and parameter derivatives need a decision); a bare `phase_noise=nothing` (not a tuple) is refused with a message, only `()`, tuples and vectors are accepted. Next: stage 2 (the Voss-McCartney pink rule, the spectra validation script, the band statement), stage 3 (the RF cavity by the same wrap), stage 4 (the neighbour audit). **Stage 2 landed 2026-10-12**: `PinkNoise` (Voss-McCartney, stateless, keyed on `turn >> k`) and `validation/turn_modulation_spectra.jl` with its README section; measured slopes in the record's section 8. **Review of the batch, 2026-10-12** (record sections 2, 3 and 5): the rules' counter-RNG draws moved into their own component band (`_RULE_COMPONENT_BASE`, particle slot 0; the key layout is written once above that constant in `src/elements/turn_modulated.jl`) after the review found the first draft keyed the cell a noisy BPM's occurrence 0 reads, so a cavity and a BPM sharing an `rng_id` drew identical normals; `WhiteNoise`/`PinkNoise` follow the radiation convention (`rng_id = 0` assigns a fresh stream, an explicit id is claimed), so two `WhiteNoise(1e-2)` without ids, which shared stream 0 and warned, now draw independently as `LumpedRadSpec` and `Beam` do -- every fixture value changed with the keying. The rule catalogue is derived from `AbstractTurnRule` (no hand list). The artifact group is per execution slot, `/turn_modulation/<slot>`, never rewritten; the strong-strong task records the receipt and the group for both beams and warns on a shared rule stream across beams. Fixed in passing: the container `adapt_structure` methods also fixed a pre-existing CUDA defect -- on the base tree 08f04e5 a recording aperture inside a kept-whole `BeamLine` never launched on CUDA (`KernelError: passing non-bitstype argument`, through bare `track!` and through `execute!`; the flat placement worked); on this tree it launches with CPU-identical losses and coordinates, regression-tested by the neighbour probe in "Turn modulation: CPU/CUDA identity and the device conversion". Owner list, added: confirm the three section-10 decisions; the strong-strong task has no radiation duplicate-stream warning (pre-existing gap, sibling of the new turn-modulation warning there); `_requires_cuda_elementwise` sits outside the wrapper-walk tripwire (adding it would fail every wrapper today; see the misaligned-strong-beam row below). **Stage 3 landed 2026-10-13** (record: [`history/turn_modulation_stages3_4_2026_10_13.md`](history/turn_modulation_stages3_4_2026_10_13.md)): the thin RF cavity's phase and strength by the same `TurnModulated` wrap -- scalar `phase_noise` (rad) and `strength_noise` (the unit of `strength`, qV/(P0 c)) on `ThinRFCavitySpec`, the container `RFCavityNoise` whose `realize` carries the survey binding (`ds_turn`, a harmon cavity's `k`) into every realised cavity, the testset "Turn modulation: the RF cavity by the same wrap". The slot protocol: a rule container declares `_slot_rules`, a spec kind `_turn_rule_values`, and the window check, the provenance slots and the stream-id collection are generic over them, so the crab cavity's three per-container walks are gone; the kind and container tripwires derive the modulated kinds and containers from the methods. Decided: the RF parameters are scalars with `nothing` as the inactive spelling where the crab's per-harmonic tuples use `()` -- the parameters' shapes, not a style choice -- and a tuple is refused by name; the accelerating cavity carries no rule (single-pass). **Stage 4, the targeted neighbour audit, 2026-10-13** (record section 6): seven reading units (the task layer, the walker seam, the CUDA conversion seam, the strong-strong task, the run artifact, the spec layer, the counter-RNG key layout), every lead reproduced by a second pass; 39 leads, 35 right as stated, 1 right with the wrong reason, 3 narrower than reported, none wrong; two moderate (U7-1 new: a pink generator's component coincided with another rule's on one `rng_id` once a container had more than 64 slots -- N = 33 gave 64/64 identical draws, corr +0.2873, N = 32 0/64 -- now refused at `TurnModulated(base, rule)` with slot labels validated; U2-5 pre-existing, its own row). Fixed in the batch, each with a regression test (the new testsets "Turn modulation: slot bounds and labels at the wrap" and "Turn modulation: the strong-strong window and receipt", and new parts of the rules, RF, spectra, effectiveness, CPU/CUDA and artifact testsets): the pink stride bound and slot-label validation, non-negative `Integer` `rng_id`, the spectra script's expectation formula and quantile bound, the crab constructor docstring moved to the type with a docstring-binding tripwire, the per-rule catalogue loop and converse keyword check, `_survey_rebind(::TurnModulated)` rebinding `base` once, `CompositeLine` refusing a nested `Tuple`, every wrapper walk checked against `CompositeLine`, an effective-spec helper in the five `LineEntry` collectors (override-only rules sharing an `rng_id` now warn), the stateless-rule tripwire, the dead `CUDA.cudaconvert(::Phase6DRep)` deleted with a method-table tripwire, two more aperture placements in the CUDA neighbour probe, the strong-strong window-refusal test and beam label, torn-group reporting on every attribute read, `haskey` before the ledger append; `:losses`/`:execution` reads through `_ra_require_group` (U5-7, pre-existing). Corrections to the frozen stage 1-2 record: the pink sample-std expectation at 16384 turns is 0.9014 (variance 0.81255, Monte Carlo 0.8122 +- 0.0040), not 0.8660; the CUDA testset's FMA attribution (the gap is libdevice `sin` plus the fused theta, 1000/1000); the two frame-wrapped aperture placements also launch. Owner items, added from the audit: U1-1 -- design D6 admits stateful rules but the fast loop restarts a rule's successor on every `execute!` call and the general loop on every plan-key flip (the `execute!` docstring is qualified; the tripwire pins that every shipped rule returns itself): persist successors or forbid state; U7-1 layout (ii) -- pink generator k in particle slot k, component `_RULE_COMPONENT_BASE + slot`, collision-free for any N but re-keying every pink sequence, the stride constant and the keying pin: deferred; U3-2 -- the `adapt_structure` methods are adaptor-agnostic, a non-kernel adaptor sees the realised element only; U4-3 -- the strong-strong preflight refusals run after the receipts record intent; U5-4 -- a crash between the ledger row and the group reads exactly as an unmodulated continuation (document the ambiguity or write an `element_count = 0` group); U5-5 -- a torn `/turn_modulation` group makes `read(out)` and `read(out, :all)` throw while the per-kind reads work (a per-kind error value in the table of contents would keep discovery); U5-2 -- whether the artifact writer rolls back a partial `/turn_modulation` slot on a write error, deleting the group and shrinking the ledger, or keeps the torn-detecting reader as the guard, as today (the record's section 6.6 lists it among the items appended to this row; missing here until the 2026-10-16 neighbour audit); U6-2 -- the bare `nothing` on the crab cavity, above. **Owner decision raised 2026-10-14 by the theory note** ([`theory/crab_cavity_noise_response.md`](theory/crab_cavity_noise_response.md), sections 3.2 and 8 item 2; the crab-noise row below): the strength rule adds ONE absolute offset to both planes' strengths of its harmonic, so a horizontal crab cavity (`strengthY = 0`) with amplitude noise of relative rms 1e-4 also kicks vertically, and the vertical emittance grows at 0.87 of the horizontal predicted rate (9.5e-7 against 1.10e-6 per turn at the production point); a physical voltage error scales both planes proportionally and would give no vertical noise here. DECIDED 2026-10-15 by the owner: relative scaling per harmonic, `S (1 + d)` on both planes, on the crab cavity and the RF cavity alike (one voltage driver per cavity; two drivers are two cavities); implemented 2026-10-15 as f7cfe6a, re-validated and gated in both CPU arms, pushed 2026-10-15 as c070750, CI run 454 green (znver4, 29.5 min; the hand-copied "CI run pending" corrected by the 2026-10-16 neighbour audit) (stage 0 of `design/turn_modulation_record.md`, record [`history/crab_cavity_noise_relative_strength_2026_10_15.md`](history/crab_cavity_noise_relative_strength_2026_10_15.md): the relative scaling in both cavities' `realize`, the metadata and tests, the example and harness handing the relative rms over directly, the amplitude arms of the validation re-run); falsifier: no vertical growth from horizontal amplitude noise without beam-beam. The stage 0 record is frozen with its pre-push status ("in progress 2026-10-15"; "not verified: CI on this tree, which is not pushed at the time of writing"), so the push c070750 and CI run 454 green are recorded here and in `design/turn_modulation_record.md`, not in the record (2026-10-16 neighbour audit). **2026-10-19 comprehensive audit:** F-66 to F-71 (provenance entry without sigma/octaves, complex-typed cavity dies at the first update, the mixed-kind warning, the untracked wrapper walk, two stale keys) — record §4. |
- Closed 2026-11-24 (the ledger touch): stages 1 to 4 landed and were pushed 2026-10-13 (`148d39a`, CI run 447; `6995151`, CI run 448), stage 0 of the record note (the relative strength semantics) 2026-10-15 (`c070750`, CI run 454); the crab-noise example, validation, spectral-producer and neighbour-audit rows that grew from this one are in this archive (moved 2026-10-19). Of the owner items the row collected: U4-3 (receipts recorded before three refusals) and U5-2 (the partial-slot rollback question) closed with the crab-noise fix batch 2 (2026-10-16, this archive); the strong-strong radiation duplicate-stream gap closed as S1-3 of the 2026-10-16 neighbour audit; the misaligned strong beam on CUDA closed 2026-10-18 (this archive); U1-1 (stateful rules) is its own row; F-66 closed with fix batch 3 (the observers row); F-69, the `_track_cuda_elementwise!` wrapper walk outside the wrapper-walk tripwire's single source (the stage 1 record's `_requires_cuda_elementwise` item), stays in the fix campaign row's "left for the owner from batch 2" (U31-4). Still open and carried: the owner decisions (the `update` export clash, tables on a ForwardDiff dual-typed cavity, the bare `nothing` spelling U6-2, the three section-10 decisions taken from the note's defaults, the pink key layout (ii) U7-1, U3-2, U5-4, U5-5) by the compact row "Turn modulation: the owner items left by the stage 1 and stage 4 records" of `../todo.md`; the Minor findings F-67, F-68, F-70, F-71 by the Minor pointer row.

#### Turn modulation: record the realised offsets in the run artifact

- Row as it stood: | Turn modulation: record the realised offsets in the run artifact | **stage 1 implementation landed and probe-verified 2026-10-15 (376 of 376 on CPU threads, CUDA and two MPI ranks, the record's section 2.2), the examples update landed and the implementation reviewed and fixed the same day (the record's sections 3 and 4), committed as 77c0bcc, gated 2026-10-15 in both CPU arms with CUDA active and pushed as a710f5a 2026-10-15 (CI run 455 green: znver3, 36 min, identity pins 6 of 6, CPU testsets only) (designed 2026-10-15, `design/turn_modulation_record.md`, its section 8 decided by the owner the same day; stage 0 landed as f7cfe6a, re-validated and gated 2026-10-15, pushed as c070750 (CI run 454 green), record [`history/crab_cavity_noise_relative_strength_2026_10_15.md`](history/crab_cavity_noise_relative_strength_2026_10_15.md); stage 1 record [`history/turn_modulation_record_2026_10_15.md`](history/turn_modulation_record_2026_10_15.md); stage 2, the examples update of the note's section 7, carried by the stage 1 batch, the record's section 3 -- the cell read "stage 2 not implemented" until the 2026-10-16 neighbour audit)** | A `RunArtifact` switch, off by default, records one row per turn of the rules' offsets for the active slots beside the provenance, with the nominals per execution slot; offsets are the primary datum, realised values derived by the reader; no empty beam, no switch on `with_execution_audit`, no new reader name, synchronous through the batched writer (8 bytes per slot per turn). Decided: `record_turn_modulation`, off by default, relative strength scaling, offsets only with a reserved state checkpoint (D10). Stage 0 (the relative strength semantics on both cavities, re-validated) landed as f7cfe6a and was pushed as c070750; stage 1 (recorder in both loops and strong-strong, option metadata, writer and readers, the one-particle probe testset with its three comparisons, the effectiveness test, plus the metadata query `run_artifact_option_schema()`) landed 2026-10-15 as a full-gate batch with its own record, gated and pushed as a710f5a (the state cell); stage 2 (the harness toggle `OCTOPUS_RECORD_TURN_MODULATION`, the example's `output` switch with its default run recording, the validation study reading the public series) was carried by the same batch, the record's section 3, so the note's staging is complete (2026-10-16 neighbour audit). **2026-10-19 comprehensive audit:** the artifact findings F-56 to F-65 and F-73, F-74 (two Major data-loss paths under `append=true`, one on the crash path) sit on this file — record §4 and §7b. |
- Closed 2026-11-24 (the ledger touch): stages 0, 1 and 2 of `../design/turn_modulation_record.md` landed and were pushed 2026-10-15 (`c070750`, CI run 454; `a710f5a`, CI run 455); the artifact findings priced onto the row closed with the fix batches (F-56 to F-59, F-63, F-73, F-74 batch 1, this archive; F-64, F-65 batch 4a); F-62 is measured on its own row ("Turn-modulation receipt and provenance name an element by its type only"); D10's reserved checkpoint is its own row ("Stateful turn-modulation rules"). The two Minor findings still on this row, F-60 (`_ra_open` under a lock replaces the open's own error with the flush-race diagnosis) and F-61 (a stray non-numeric `/turn_modulation` group fails with an error naming no group), are carried by the Minor pointer row.

Addendum 2026-11-24: the ledger touch above was committed as `7b372b7` and pushed the same day on the owner's word (fast lane on its final tree: exit 0, 451 testset summaries, 158,139 passing assertions, 0 failures, the 3 pre-existing expected-broken checks, 17 lane skips); CI run 487 (id 45494817256) completed with success at 2026-11-24T23:23:29Z (95 min on the CPU-only runner, standing in for the AVX2 parity arm). Recorded here because the section was written before the push.



### Rows retired by the 2026-11-27 ledger touch — closed 2026-11-27

The owner asked on 2026-11-27, with the reference ramp (batch C) pushed, for the open items to be closed. Two rows of `../todo.md` had run their course: the machine-description campaign row, whose state cell had recorded the staging (stages 2 to 5) and the follow-ups note's three batches as landed, gated and pushed, and the knob-given values row, whose text had become the ledger of its own dispositions with four items left. Each is reproduced below as it stood on 2026-11-27, unchanged, followed by its closing note: the CI runs read from the public `actions/runs` API that day (runs 488 to 498, all success), and where every surviving item went -- two compact rows of `../todo.md`.

#### The machine description: `Lattice`, `Machine`, the element block and the TOML snapshot

- Row as it stood: | The machine description: `Lattice`, `Machine`, the element block and the TOML snapshot | **designed 2026-11-24 (`design/machine_description.md`, D1-D18, the owner's rulings of that day recorded in it); stage 1 of its staging is the note itself; stage 2 implemented 2026-11-25 (record `history/machine_description_stage2_2026_11_25.md`); reference batch implemented 2026-11-25 (record `history/machine_description_reference_2026_11_25.md`); stage 3 implemented 2026-11-25 (record `history/machine_description_stage3_2026_11_25.md`); stage 4 implemented 2026-11-25 (record `history/machine_description_stage4_2026_11_25.md`); stage 5 implemented 2026-11-25 (records `history/machine_description_stage5_2026_11_25.md` and the neighbour audit `history/audit_machine_description_2026_11_25.md`); the staging complete; batch A "compile-path, part 1" of the follow-ups implemented 2026-11-26 (record `history/machine_description_compile_path1_2026_11_26.md`, its scoped neighbour audit `history/audit_machine_description_compile_path1_2026_11_26.md`)** | What the owner asked for on 2026-11-24: a convenient Julia description of elements and beam lines, no lattice language, a native data form that saves and loads, and afterwards translators to and from the other codes. Decided: `Lattice` is a record around a top-level `BeamLine` (line, entrance `ReferenceParticle`, knob root, numeric type; no closure flag, which is a boundary condition of tasks and analyses); `Machine` is the facility's namespace of lattices, knobs, references and beam definitions with no connections and no interaction-point concept (observers and solvers stay in the lines, the solver on the collision marker, nothing changes there); the `@elements` block maps registered kind names onto the friendly constructors with names from bindings and the numeric type in the header; the friendly constructors accept knob expressions (a widening, no deprecation); variation goes through knobs, placement overrides and a copying `override`; the TOML snapshot's rules and its embedding in the run artifact; everything additive, the examples run unchanged and a converted example reproduces its fingerprints. Staging (the note's section 3): (2) `Lattice`, `ReferenceParticle`, `@elements`, the knob-root check, `TrackingTask` accepting a lattice, one example converted; (3) `Machine`, `StrongStrongTask` accepting a machine, the strong-strong example converted; (4) the TOML writer and reader with the registry-derived round-trip tripwire and the artifact embedding; (5) `override`, then the neighbour audit. Each stage a full-gate class, CUDA active. Owner rulings of 2026-11-24 on the note's section 5: the first example converted is the DBA ring; the derived-lattice verb is `with_overrides` (stage 5); the knob root of the shipped lattice modules is `ring`; the `eltype` check accepts an element built by an untyped friendly constructor when the promotion of its stored numeric parameters over `eltype` is `eltype` itself (a kind storing no numeric value passes, a wider literal is refused with the typed-form remedy) and requires a stored `numeric_type` to equal `eltype`; D10 is stage 2's batch. Stage 2 delivered: `src/lattice/Lattice.jl` (`ReferenceParticle`; `Lattice` with the knob-root and numeric-type tripwires, structural `==` and `hash`, `show`, the forwarded `line_entries`, `s_positions`, `find_entries`, `knob_report` and `eltype`), `src/lattice/elements_macro.jl` (`@elements`, `@element` over the friendly constructors through the `numeric_type` keyword), `_element_tuple(::Lattice)` and `_linearizable(::Lattice)` so `TrackingTask` and `analyze` take a lattice, the friendly constructors accepting knob expressions at every fold site and typed-by-hand form (`LinearOptics` measured and kept numeric by name; the three compile-time validation gaps the widening exposed closed by compile-side re-checks in the cavities and the magnet, the row below carrying what remains), the DBA example declared through the block (`module DBARing`, a knob under `ring`, a `ReferenceParticle`, the lattice fed to `analyze`) with its six numeric fingerprints identical to the flat script's on CPU (the printed text differs by one added line showing the lattice; the example has no CUDA path, so the CUDA clause of D15 does not apply to it), the `src/lattice/` source-map bullet, the record. Deliberately not now (D18): filling patterns, interaction-point geometry and collision-owned boosts (a theory note for the tilted geometry first), a JSON projection, overlay files, the per-turn knob ramp; translators after stage 5, one code first, table-driven (D17). Measured 2026-11-24: about 600 call sites build tasks from tuples; the reference particle is hand-spelled at about 70 source sites; the TOML standard library's printer takes `sorted`, `by` and `inline_tables`, so the emitter is a thin wrapper. Reference batch (2026-11-25): `Beam` and the two cavities take `reference = ReferenceParticle` in place of `charge`, `mc2`, `E0` and of `beta0`, `gamma0`, `e0`, `mc2`, `charge` (the light form: one funnel per consumer flattens the object into the stored keywords, the flat call's numbers bit for bit; a flat keyword beside it refused by name; `r0` and `npart` stay keywords), the four examples converted with their fingerprints against the 1f129b8 baseline on CPU and CUDA, and the strength-route `e0`/`mc2`/`charge` that both cavity constructors silently ignored refused by name, the five flat keywords read by presence (an explicit `nothing` refused too). Previous push's ledger: CI run 489 (id 45634749404) for 1f129b8: success, 2026-11-25 14:30:12 to 15:49:05 UTC (78 min 53 s), the Julia 1.12 CPU full-lane job green`; the intermediate commit 5edd08a ("wip(docs): stage 2 docs drafts with bracketed placeholders") sits in the pushed history before the unit-C merge, superseded by the record commit 1f129b8 and not rewritten. Stage 3 delivered (2026-11-25): `src/lattice/Machine.jl`, the `Machine` record (lattices by name in declaration order and the shared knob roots; the machine-level knob-root tripwire, a root two lattices declare must be declared shared on the machine and no two roots may overlap as dotted prefixes; `machine[:X]`, `keys`, `haskey`, `length`, iteration, structural `==`/`hash`, one-line `show`), `Machine(lattice)` as the explicit one-lattice machine, `TrackingTask`, `analyze` and `one_turn_matrix` taking a one-lattice machine through `_element_tuple` and the one-turn-matrix helpers (several lattices refused by name), the two `StrongStrongTask` machine forms (`(machine, :A, :B)` by name, the same name twice legal; `(machine)` for exactly two lattices in declaration order), the shipped strong-strong example as the lattices `ESR` and `HSR` in `Machine("EIC")` with its fingerprints against the reference batch's tree (CPU threads: all 20 fingerprint rows identical, the six strong-strong ones included; CUDA: the 14 deterministic rows identical and the six strong-strong rows within the device's run-to-run noise, every cross-tree difference within 1.7x of the same-tree floor), and the tuple-versus-machine performance parity by construction (the task stores the placements the bare line gives; compiled runtimes and tracked coordinates pinned equal) and by measurement (`profiling/machine_description_parity.jl`, interleaved A/B on threads, CUDA and MPI). Deferred, an owner question: the machine stores lattices and shared roots only; beam definitions and machine-level reference particles (listed by D5) wait for a runtime consumer (each `Lattice` carries its entrance reference). Stage 4 delivered: `write_machine`, `read_machine`, `machine_toml` and `parse_machine` over the format the `write_machine` docstring states (elements by stored parameters, the value rules, knobs by path, hooks, markers, solvers, schedules and turn rules by their option schemas, bulk tables by SHA-256 in a sidecar, a deterministic emitter, a self-contained loader with its receipt), the registry-derived round-trip tripwires (32 of 32 kinds kinds, 31 object types registered and 3 refused by name object types; units A and B); the run artifact's `machine_toml` and `machine_sha256` ledger columns with the tables under `/machine_tables`, `read(out, :machine)`, `read_machine(out)` and the tasks' `machine` field by spelling (a tuple-built task records `""` and the readers refuse by name; a continued pre-stage-4 file is refused by name for lack of the columns, as the seed columns' precedent); the strong-strong example writing `<case_name>.machine.toml` beside its artifact (fingerprints: [CPU identical; CUDA within the noise floor, from `result/gates/md4/compare/`]). Previous push's ledger (stage 3): e1b011a on `origin/main` (pushed 2026-11-25 17:06 EST), CI run 491 (id 45710327150): success, 2026-11-25 22:06:21 to 23:44:28 UTC (98 min 7 s), the Julia 1.12 CPU full-lane job green. Stage 5 delivered (2026-11-25): `src/lattice/overrides.jl`, `with_overrides(lattice, selector => (param = value, ...), ...; name)` and the machine form `with_overrides(machine, name, pairs...)` (the placements copied through `BeamLine(; entries)`, the selectors `find_entries` takes, every key through the in-place guards plus the hook-placement and undeclared-key refusals, a selector matching nothing and a call with no pair refused by name, no spec-epoch bump, the variant's snapshot showing the overrides as placement data; three testsets, 28, 22 and 10), and the campaign's neighbour audit (two reading units, 18 leads; fixed with red-first regression tests: `AtTurns` by its set (C-1, Major), lattice equality by the observers' configuration view (C-2), the hook/marker and undeclared placement-override refusals on the in-place route, the snapshot's writer and its reader (B-2, B-10), `StrongStrongTask`'s unknown-keyword refusal by its own name (B-5); a derived registration tripwire (B-6e); the open queue, B-1b, B-6a, C-3 and C-6 with their prices and the owner items C-5 and B-11, dispositioned in the carried row below and in the report's section 6). Previous push's ledger (stage 4): 1c7ca22 on `origin/main` (pushed 2026-11-25 21:08 EST), CI run 492 (id 45740458059): ran 2026-11-26 02:08:51 to 03:23:27 UTC (74 min 36 s): success, the "Julia 1.12 CPU full-lane tests" job green. Previous push's ledger (stage 5): f877ac1 on `origin/main` (pushed 2026-11-26 00:23 EST), CI run 493 (id 45761258815): ran 2026-11-26 05:23:18 to 06:42:00 UTC (78 min 42 s): success, the "Julia 1.12 CPU full-lane tests" job green. 2026-11-26: the owner's rulings on the carried items and on the data form (no beam definitions on the machine; the inert, counted collision marker; `r0` derived from a richer, immutable `ReferenceParticle` and retired as a `Beam` input; the kick-scale refusals and the reported scale; the wider-than-`Float64` refusal; the ramp as a knob on the reference; the four priced leads; the content-addressed, cached, switchable artifact snapshot; no include or template in the TOML, with `read_lattice` and the multi-file `read_machine`; the MAD-X class form on the friendly constructors; a library as a Julia module) recorded in `design/machine_description_followups.md`; the next batch is its section 3, "compile-path, part 1"; the owner's remaining choices are its section 5. 2026-11-26, later: the owner's five choices taken in discussion (refuse a reference-built beam without `npart`, the energy key the user typed, fold the named strength, batch B before C, the `Moment` fix in U6) and a sixth (push on a green full gate); batch A landed as units U1-U8 with U9's ledgers (record `history/machine_description_compile_path1_2026_11_26.md`): the content-addressed artifact snapshot with `machine_snapshot`; the richer immutable `ReferenceParticle` with `r0` derived and retired as a `Beam` input, the kick-scale refusals and the reported `kbb`; the wider-than-`Float64` refusal; the inert, counted collision marker; the stream claim at the flexible form with `ElementMeta.rng_consumer`; the cavity flag at construction, `EveryNSteps`'s `stop`, `Moment`'s `tryparse`; `read_lattice` and the multi-file `read_machine`; the MAD-X class form installed by the registration and the flexible form's named-strength fold. Next: batch B (the `ParamMeta` type campaign), then batch C (the ramp). 2026-11-26, later: batch B landed (record `history/machine_description_param_types_2026_11_26.md`): `ParamMeta.type` on every parameter, the validator's tripwire, the codec coercing by the declaration, `element_help` printing it; the stage-5 audit's C-6 closed in full. 2026-11-27: batch C begun with its theory note `theory/reference_ramp.md` (the boundary map, the consistency relation, the route, four validation targets, the owner's four choices: single-beam `TrackingTask` first, a turn table of `E0(n)`, the RF phase the user's, plain-number strengths constant), and landed the same day (record `history/machine_description_reference_ramp_2026_11_27.md`): `ReferenceRamp` placed last in the line, the boundary map on the live beam, the epoch check in the turn loop, companion knob programs with `synchronous_phase_program`, the snapshot codec, `action_option_schema`, the two receipts, the refusals by name, the four targets measured; the ramp's own follow-ups in their row below. |
- Closed 2026-11-27 (the ledger touch): the design note (`2bfab81`, 2026-11-24), the staging -- stage 2 (`1f129b8`), the reference particle batch (`c4492d5` and `ed7e283`), stage 3 (`e1b011a`), stage 4 (`1c7ca22`), stage 5 with its neighbour audit (`f877ac1`), all 2026-11-25/26 -- the follow-ups note (`c52d80e`) and its three batches -- A, compile-path part 1 (`cb4045e`), B, the `ParamMeta` types (`b00c586`), C, the reference ramp (`2ea0709` the theory note, `5b9d670` the implementation), all 2026-11-26/27 -- landed, each gated at CI settings with CUDA active on its final tree and pushed on green (the gates in the commit messages and the records `../history/machine_description_*.md`). Every owner item of the design note's section 5 (decided 2026-11-24) and of the follow-ups note's section 5 (decided 2026-11-26) is resolved and recorded there. Batch C's committed-tree fast lane: 502 testset rows, 160,178 passing assertions (04:04 to 04:46 EST 2026-11-27, `result/gates/ramp/fast_lane_committed.log`). The CI runs of the campaign's pushes, read from the public API on 2026-11-27 (every one `completed`, `success`, the "Julia 1.12 CPU full-lane tests" job green):

| run | id | commit | what | started (UTC) | completed (UTC) | wall |
|---|---|---|---|---|---|---|
| 488 | 45525111199 | `2bfab81` | the machine description design note | 2026-11-25T01:21:13Z | 2026-11-25T02:59:46Z | 98 min 33 s |
| 489 | 45634749404 | `1f129b8` | stage 2 | 2026-11-25T14:30:12Z | 2026-11-25T15:49:05Z | 78 min 53 s |
| 490 | 45674956893 | `ed7e283` | the reference particle batch | 2026-11-25T18:25:12Z | 2026-11-25T19:39:12Z | 74 min 0 s |
| 491 | 45710327150 | `e1b011a` | stage 3 | 2026-11-25T22:06:21Z | 2026-11-25T23:44:28Z | 98 min 7 s |
| 492 | 45740458059 | `1c7ca22` | stage 4 | 2026-11-26T02:08:51Z | 2026-11-26T03:23:27Z | 74 min 36 s |
| 493 | 45761258815 | `f877ac1` | stage 5 and its neighbour audit | 2026-11-26T05:23:18Z | 2026-11-26T06:42:00Z | 78 min 42 s |
| 494 | 45851931951 | `c52d80e` | the follow-ups note | 2026-11-26T15:43:33Z | 2026-11-26T17:23:47Z | 100 min 14 s |
| 495 | 45912168129 | `cb4045e` | batch A, compile-path part 1 | 2026-11-26T23:38:55Z | 2026-11-27T01:17:41Z | 98 min 46 s |
| 496 | 45937336342 | `b00c586` | batch B, the ParamMeta types | 2026-11-27T04:00:01Z | 2026-11-27T05:15:52Z | 75 min 51 s |
| 497 | 45952502520 | `2ea0709` | batch C, the ramp theory note | 2026-11-27T06:32:22Z | 2026-11-27T07:35:07Z | 62 min 45 s |
| 498 | 45977170212 | `5b9d670` | batch C, the ramp implementation | 2026-11-27T09:51:18Z | 2026-11-27T11:04:46Z | 73 min 28 s |

  What survives: the follow-ups note's "Deferred by decision" list (the beam receipt R1, the split writer and the include R10, a marker removal verb R2, a provenance key R11, the translators D17, the not-now items of D18) as the compact row "The machine description: the items the follow-ups note deferred by decision" of `../todo.md`; the ramp's own follow-ups (the selective recompile, more MPI ranks, the strong-strong ramp) as the row the batch C record opened the same day.

#### Knob-given values and the flexible form: what the stage-2 compile-side re-checks left open

- Row as it stood: | Knob-given values and the flexible form: what the stage-2 compile-side re-checks left open | **open (2026-11-25; record `history/machine_description_stage2_2026_11_25.md`, section 4); dispositioned by the stage-5 neighbour audit 2026-11-25 (`history/audit_machine_description_2026_11_25.md`, sections 4 and 6: the fixed items marked FIXED below, the ledgered ones kept with their price)** | Closed in stage 2 by compile-side re-checks, one site each, covering the knob route and the flexible form alike: `thin_rf_cavity` re-checks `frequency > 0` and the `beta0`/`gamma0` pair at compile (`_check_cavity_at_compile`), the accelerating cavity its exit pair, `gamma >= 1` and a decelerating strength by name, the magnet compile a non-finite `h`/`b0` by name; each shown red on resolved knob values. Open: a knob `e0` resolving below `mc2` dies in the derived `beta0`/`gamma0` tree's `sqrt` at resolve with a bare `DomainError` (the by-name check sits after the resolution; a guarded tree such as `max(g - 1, 0)` would change the pinned tree text, so it is a decision, not a patch); and, pre-existing (F-93 class), the flexible `ElementSpec{:thin_strong_beam}` form requires every kernel parameter spelled out (`KeyError: :center`) and `virtual_drift` as an object (`:hirata` is a `MethodError`). Listed as first leads of the stage-5 neighbour audit (`design/machine_description.md`, section 3); neither was opened by the audit's two units (their regions were the campaign's own diff), so both stay open as stated. Carried by the reference batch (2026-11-25, record `history/machine_description_reference_2026_11_25.md`): no task compares the beam's reference (`E0`, `mc2`) with a cavity's stored `beta0`/`gamma0` at compile, `_validate_reference_chain` comparing the cavities with one another only, the first lead of D12's compile-path campaign. Carried from the reference batch's review (2026-11-25): a strong-strong `Beam` built without `r0` (or `npart`) gives `_strong_strong_kbb1 = 0` silently, the preflight refusing `E0` only, on the flat and the `reference` spelling alike (candidate: refuse `r0 == 0`/`npart == 0` by name at the preflight, or derive `r0` in the D12 campaign); audit C-5 [Moderate, owner item]: the class is three factors, `charge`, `mc2` and `r0` all defaulting to 0 in `_beam_params` (Beam.jl:1253-1260), so a refusal on `r0` alone would be partial; price: one preflight in `_preflight_solver_kbb` (interface.jl:3379) naming the zero factor(s) of a derived `kbb`, then a run of every strong-strong testset and contract for fixtures deriving a zero on purpose (96 `kbb1=` overrides in the suite never derive); the D12 inventory of flat spellers without a `reference =` form is in the audit's U2 report (`BeamParams`, `rf_strength`, `particle_beta`, `convert_longitudinal`, `_extref_convert`, the cavities' stored `beta0`/`gamma0` pair); and the shipped `strong_strong_tracking.jl` warns at construction that its proton beam's explicit `rng_id = 2` is already held by a radiation consumer (two consumer classes on one stream, the U14-2 shape), pre-existing on main 1f129b8, visible in every baseline log; changing the example's ids moves its fingerprints, so it is its own small batch. Carried from stage 3 (2026-11-25, record `history/machine_description_stage3_2026_11_25.md`), dispositioned by the stage-5 audit: the `LineEntry`-wrapping walker class audited clean (B-1: every walker that can meet a wrapped non-element child enumerated with its line and its treatment, U1's clean regions), with one neighbour ledgered, B-1b [Minor]: a `StrongStrongCollision` in a `TrackingTask` line dies at the first turn with the raw `MethodError: objects of type StrongStrongCollision{Nothing} are not callable` on the placement and the tuple spelling alike (`_runtime_or_existing(element) = element`, Tasks.jl:2012, pre-existing; Repro: `execute!(TrackingTask(BeamLine("KM", d, ip, qf)))`; price: a by-name refusal `_runtime_or_existing(::StrongStrongCollision)` in interface.jl naming `StrongStrongTask`, about five lines plus a test); the placement override on a hook or collision-marker placement FIXED (B-2 with B-9: it was stored, bumped the epoch and round-tripped through the snapshot; refused by name now on the in-place route, the writer and the reader; the element kind `:marker` is an `ElementSpec{:marker}` and keeps its declared keys); the ~410 bytes per `execute!` TRACED (C-3 [Minor]: 416 B per call at `_has_accelerating_cavity(task.elements)` in `_execute_tracking_window!`, Tasks.jl:1151, through `_collect_spec_s!` with an `Any`-typed placement spec; Repro: `@allocated execute!(task, beam; turns=1)` tuple 53248 B against lattice 53664 B, +416 B at 1, 3 and 10 turns, the control 0 B; price: cache the accelerating-cavity flag per compilation beside the runtime cache tuple, the tuple route's 576 B for the same walk going with it); the nested-root narrowing clean (B-7: no caller builds a nested or duplicated root tuple, `shared` a subset of validated roots after the overlap pre-check; 20493 pins the refusal); the fixtures' stream ids clean (B-8: no id claimed by two classes; 4112's cross-block reuse same-class, silent by the 2026-10-16 policy); the small-size CUDA strong-strong REPORT verdict of the parity driver unchanged (not a lead); the stage-3 entry points (`_machine_only_lattice`, the two `StrongStrongTask` machine forms, `_element_tuple(::Machine)`, the one-turn-matrix forwards) audited through the one-lattice door (B-4: all six `_element_tuple` call sites and the one-turn-matrix helpers refuse a several-lattice machine by name; clean). Carried from stage 4 (2026-11-25, record `history/machine_description_stage4_2026_11_25.md`), dispositioned by the stage-5 audit: the unknown keyword's `MethodError` naming the inner builder FIXED (B-5 [Minor]: the three public `StrongStrongTask` forms refuse by their own name from a roster read off the builder's method, `Base.kwarg_decl`, never hand-copied); a machine the codec refuses to snapshot warns at prepare and records an empty `machine_toml` rather than stopping the run (an owner call: a refusal would stop a run for its by-product); a continued pre-stage-4 artifact is refused by name for lack of the machine columns (the seed columns' precedent, never padded; C-4: the check runs on every continued or fresh file before the row is appended, clean); the derived two-lattice machine of `StrongStrongTask(lattice1, lattice2)` is `nothing` without a warning when no machine can hold the pair (two lattices of one name, overlapping roots; B-7 measured it as recorded, an owner call, unchanged); `read(out, :machine)` is a ledger view and `/machine_tables` not a product kind, so neither is in `_RA_GROUPS` (C-4: `read(out, :all)` carries neither, the table of contents lists the group as digest => length, a knob retuned between two `execute!`s lands in its own row, clean); the stage-4 entry points (`_ra_machine_snapshot`, `_ra_write_machine_tables!`, `_ra_machine_text`, `_strong_strong_machine`, `_task_machine`) audited (C-4, B-7, B-4: clean); `AtTurns`'s identity `==` FIXED (C-1 [Major]: `==`, `isequal` and `hash` by its set; two independently built solvers scheduling luminosity on equal turn sets pair); a lattice whose observers have run no longer `==` its pristine twin FIXED (C-2 [Moderate]: an observer whose type has an `observer_option_schema` compares by the schema's values in `_lattice_structurally_equal`, the blast radius measured first, no suite `==` flips); the snapshot's readability where `ParamMeta` carries no class evidence (marker forms for `Linear6DSpec`'s tuples, `EveryNSteps`'s `stop` as `typemax(Int)`), cured by a type or typed default on `ParamMeta` (C-6 [Minor], kept: metadata, not the codec; beside it `Moment(::AbstractString)`'s non-digit power falls through to `parse(Int, ...)`, whose message names neither the moment nor the observer: a `tryparse` naming the text, two lines, every caller's message changing); `rng_id` reading back as `Int` (B-6a [Minor], kept with its price: `isequal` and every consumer converts, but the reader does not re-claim a `:lumped_radiation` or `:linear6d` spec's explicit stream id in the reading process, the flexible form having no per-kind claim while the hook and rule decoders claim; Repro: a text edited to the fresh id 1000001 decodes with `_rng_id_held == false`; price: a per-kind consumer class the reader passes to `claim_rng_id!`, one call in `_toml_decode_element`, two tests; a metadata decision); a reloaded knob root not bound as a constant; a solver or rule of another numeric type than its lattice refused at write (both unchanged). Added by the stage-5 audit: B-11 [Unconfirmed, owner question]: a wider-than-`T` scalar override on a typed element (`lt[1].L = big"0.30000000000000000001"` on a `QuadrupoleSpec(; numeric_type=Float64, ...)`) passes `Lattice(...)` and narrows to `Float64` at compile, the convention the suite pins for typed elements at 20655-20660; convert (as pinned) or refuse is the owner's rule, about six lines in `_lattice_check_entry_eltype` over `getfield(entry, :overrides)` plus the pinned test's wording and a red-first test if refused; the `Base.kwarg_decl` dependency of `_STRONG_STRONG_KEYWORDS` (`Base`-internal, present since 1.0; a rename fails the `const` loudly at include time); B-2's merge note, `_overrides_check_key` (unit A) calling `_reject_hook_placement_override` rather than carrying its own test of the same condition a follow-up. Dispositioned 2026-11-26 by the owner's rulings (`design/machine_description_followups.md`, section 2): C-5 decided (R3-R5: `r0` derived from the reference and retired as a `Beam` input, the zero factors refused at the preflight, the derived `kbb` reported, `npart` warn or refuse the owner's last choice); B-11 decided (R6: a value wider than `Float64` that the element's type cannot hold is refused, the `Float64`-to-`Float32` convention kept); B-1b decided (R2: the marker inert with a `collision_markers` receipt, not a refusal); B-6a decided (R8: the claim at the flexible form with a consumer class in `ElementMeta`); C-3 decided (R8: the flag cached per compilation); C-6 split (R8: the `EveryNSteps` `stop` case now, the `ParamMeta` type campaign as batch B); the beam definitions on the machine decided (R1: no). Added 2026-11-26, measured on `f877ac1`: a quadrupole table carrying `k1 = 1.0` in place of `kn = [0.0, 1.0]` (hand-written, or a snapshot hand-edited) is accepted by the reader, since `k1` is a declared `ParamMeta` key, and compiles with `kn = ()`, the strength silently dropped; the flexible form `ElementSpec{:quadrupole}(merge(Q.params, Dict(:k1 => 1.0)))` behaves the same (the note's section 4, probes 1 and 3); price: fold or refuse the named strengths at the flexible form's choke point through a hook the element layer registers, the blast-radius grep first, the edited text red first; batch A, unit U8. Dispositioned 2026-11-26 by batch A (record `history/machine_description_compile_path1_2026_11_26.md`): C-5 FIXED (U2: `r0` derived, the zero `mc2`/`r0`/`charge` refused by name at the preflight, `kbb1`/`kbb2` reported and in the receipt, a reference-built beam without `npart` refused); B-11 FIXED (U3: wider than `Float64` refused by name at `_as_numeric_type` and at `Lattice`, the `Float64`-to-`Float32` convention kept, the pin rewritten); B-1b FIXED (U4: the marker inert and counted, `collision_markers` in the binding receipt and the report); B-6a FIXED (U5: `ElementMeta.rng_consumer`, the claim at the flexible form and on the spec, in-place and derived override routes, the validator's equivalence tripwire); C-3 FIXED (U6: `TrackingTask.has_accelerating_cavity` fixed at construction); C-6's codec half FIXED (U6: `EveryNSteps` prints `stop` only when given; `Moment(::AbstractString)` refuses a non-integer power by name), its `ParamMeta` type half FIXED by batch B (2026-11-26, record `history/machine_description_param_types_2026_11_26.md`: every parameter declares its class, the codec coerces by it, the marker forms stay for `Any` and old files); the hand-written `k1` FIXED (U8: the flexible form folds as the constructors do, a hand-written `k1` reads as meant). Still open here: the knob `e0` below `mc2` dying in the derived tree's `sqrt` (a decision), the `thin_strong_beam` flexible form's spelled-out parameters (F-93 class), the D12 chain gap (no task compares the beam's reference with a cavity's stored pair; the first lead of batch C), the shipped example's explicit `rng_id = 2` warning (its own small batch). |
- Closed 2026-11-27 (the ledger touch): every item but four was dispositioned where the row's own text says -- the stage-5 neighbour audit (2026-11-25), the owner's rulings of 2026-11-26 (R1 to R8), batch A (C-5, B-11, B-1b, B-6a, C-3, C-6's codec half, the hand-written `k1`) and batch B (C-6's metadata half). The four it still named were re-measured on `5b9d670` this day and carried as the compact row "Knob-given values and the flexible form: the four survivors" of `../todo.md`: the knob energy below `mc2` dying in the derived tree's `sqrt` (still a bare `DomainError` at compile), the `thin_strong_beam` flexible form's spelled-out parameters (now `KeyError: key :covariance not found`), the D12 chain gap (a beam built at 3.5 GeV accepted through a cavity built at 2.5 GeV in both spellings), and the shipped strong-strong example's `rng_id = 2` warning (still spelled so).

- Closed 2026-11-28 (the derived-scale campaign, record `strong_beam_derived_scales_2026_11_28.md`): the row below, opened the day before by the machine-description example. Closing measurements: `GaussianStrongBeamSpec` and the thin kind take the strong bunch's `charge` and `npart` (the physics form, stored on the element so a placement override reaches it) and derive `kbb` and `klum` at compile from the `Beam` the task tracks, with the beam's factors in the compile key and the resolved values in the `:strong_beam_scale` receipt of every `execute!`; the physics form compiles to the typed values to the bit (`kbb = -9.00789458182559e-10`, `klum = 1.18373843e18` on the example's numbers) and tracks the same luminosity series on CPU threads and CUDA; the explicit form stays, undeprecated, for kick scans and tests; the examples, the harness, the BBSCL and profiling scripts moved to the physics form and the machine snapshot was regenerated with no run quantity; the new suite file `strong_beam_scales.jl` (nine testsets, 62 assertions) green, the metadata validator and the effectiveness contract green, the examples testset 23 of 23. The row as it stood:

| `kbb` and `klum` are derived numbers typed into `GaussianStrongBeamSpec`, so every machine snapshot carries a weak beam and a run size | **open (2026-11-27, found while shipping `examples/weak_strong_machine_description.jl`; record [`history/weak_strong_machine_description_example_2026_11_27.md`](history/weak_strong_machine_description_example_2026_11_27.md))** | The strong beam's per-slice kernel stores `kbb = q_w q_s N_s r0_w mc2_w / E0_w` and `klum = N_strong N_weak / n_macro`: both fold the TRACKED beam (its reference, its population, its macroparticle count) into the element, so a snapshot binds the machine to one weak beam and one run size, run quantities the machine description otherwise keeps out (R1), and a config that disagrees with the file is caught only by a check (the example's two refusals by name). The gaussian kind declares neither key, so a placement override is refused by name, and the kernel's own constructor is the retired spelling. The owner's reading (2026-11-27): derive both as the strong-strong task derives its kick scale (R5). The element declares the strong bunch's `charge` and `n_particle`; the compile derives `kbb` and `klum` from the beam it tracks (`BeamParams` holds `charge`, `mc2`, `E0`, `r0`, `npart`; a reference-built beam without `npart` and a zero factor are refused by name; the beam's factors enter the compile key); the resolved values go into the receipt and the configuration report; `kbb =` and `klum =` stay as the explicit override spelling under deprecate-and-keep for the scripts that scan the force directly. Blast radius measured: `kbb =` at 26 src, 186 test and 69 script sites, `klum =` at 23, 23 and 27; a design pass first, then its own batch with the full gate CUDA active. |

- Closed 2026-11-28 (the owner's ruling on the luminosity count, record `strong_strong_loss_convention_2026_11_28.md`): the row below, opened the same morning by the derived-scale campaign. Ruling: the weak-strong convention is the physical one and the strong-strong task follows it -- a lost macroparticle takes its `npart / n_total` share of the bunch with it. Closing measurements: `LongitudinalSlices` carries `total` (the whole count, dead included) beside `live`; the slice weights are `members / total` and the soft-Gaussian and spectral luminosity scales divide by `total` (PIC already did), on CPU and the CUDA twins; the suite's two-semantics testset now pins the four solver families on the live fraction together (kick rms ratio within 1e-3 of 0.9 with a tenth of the beam dead, the luminosity sums within 1e-4, the default scales at the live fraction). The row as it stood:

| The luminosity scale's macroparticle count: the weak-strong element divides by the beam's INITIAL whole count, the strong-strong task by the LIVE count | **open (2026-11-28, found by the derived-scale campaign, record [`history/strong_beam_derived_scales_2026_11_28.md`](history/strong_beam_derived_scales_2026_11_28.md); an owner decision)** | The strong beam's derived `klum = npart * npart_weak / n_macro` (S8) divides by `Beam.n_global`, the count the weak beam was created with, as every weak-strong script always did: a lost macroparticle takes its share of the bunch population with it and the luminosity falls. The strong-strong task's `_strong_strong_luminosity_scales` divides by the other beam's LIVE count, so there a lost macroparticle leaves the population on the survivors and the luminosity does not fall for the loss. One quantity, two conventions; both are internally consistent and both are documented at their sites. Decision owed: which one the framework means, then the other side moves (the weak-strong element would need the live count at run time rather than a compile-time constant; the strong-strong solver would need the initial count), with the pins that compare the two tasks' luminosities re-derived. |

### The 2026-11-28 housekeeping touch — nothing opened or closed

The owner asked, with the derived-scale campaign and the loss-convention batch pushed and their per-turn cost measured, for the clean-up and housekeeping. No row of `../todo.md` opened or closed: the two campaign rows were closed into this archive by their own commits (above). What this touch did: the baseline worktree of the cost measurement retired, the pre-fix copy of the examples' seed directory removed from `result/`, the owner's two rulings and the measurement written into the records as addenda (`strong_beam_derived_scales_2026_11_28.md`, section 6; `strong_strong_loss_convention_2026_11_28.md`, section 7), the placement lesson into `../experiences.md`, and the CI runs since the last touch read from the public `actions/runs` API:

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 499 | 46012726544 | `3cf452c` | the 2026-11-27 ledger touch | 2026-11-27T14:05:14Z | 2026-11-27T15:45:54Z | 100 min 40 s | success |
| 500 | 46065149556 | `3fa7ac7` | the `particle_id` keyword and the suite split | 2026-11-27T20:39:47Z | 2026-11-27T21:56:13Z | 76 min 26 s | success |
| 501 | 46080717373 | `78d4015` | the count behind the peels | 2026-11-27T23:07:50Z | 2026-11-28T00:13:31Z | 65 min 41 s | success |
| 502 | 46152102043 | `46fbd6d` | the machine-description example and the derived-scale campaign | 2026-11-28T13:56:32Z | 2026-11-28T14:35:54Z | 39 min 22 s | failure, in the examples testset's leftover tripwire on the example's machine snapshot (`weak_strong_machine_description_example_2026_11_27.md`, addendum 8); fixed by `13012cc` |
| 503 | 46180507364 | `c596395` | the loss-convention batch with the CI-502 fix | 2026-11-28T19:18:50Z | 2026-11-28T20:36:52Z | 78 min 2 s | success |

### Rows retired by the signal-11 root cause — closed 2026-11-28

The two rows as they stood when they closed (the CI statistics row first, then F-244):

| item | state | notes |
|---|---|---|
| CI segfault on Julia 1.12.6 | **open (2026-08-12)** | CPU-only CI on ubuntu (`ubuntu-latest`, Julia resolved by the floating '1.12' pin to 1.12.6) dies with signal 11 right after the "MomentObserver append mode continues one table" testset; every printed testset passes. The identical suite passes on 1.12.4 locally, GPU-active AND with `CUDA_VISIBLE_DEVICES=""`. CI was pinned to 1.12.4 as mitigation from 2026-08-12 until the 2026-08-14 re-float recorded below (`.github/workflows/ci.yml` floats `'1.12'` again since then: its `version: '1.12'` line, resolving to 1.12.7 on the 2026-09-13 runs); local 1.12.6 reproduction was launched 2026-08-12 (fresh depot, CPU-only) to obtain the native crash location — prime suspects are native-library finalizers (HDF5) or a 1.12.6 runtime regression. Loosen the CI pin only after diagnosis. **Correction and repro status (2026-08-13):** the version-flip framing was wrong — 1.12.6 was released 2026-04-10 and is still the newest 1.12.x (official versions.json), so *every* CI run since the workflow landed (2026-07-21) resolved '1.12' to 1.12.6, ~330 of them green. Exactly two segfault-class failures exist (derived from the complete 18-failure CI ledger: 12 are the known 2026-08-04 F2 deterministic-abort cluster starting at `baf0255`, 2 are 2026-07-23 dev-era reds, and the two 2026-08-06 entries are a runner-provisioning failure in "Set up job" and a cancelled job — neither reached the suite): 2026-08-11T01:15Z on main (4ed84e4, test step died at 11.1 min where the green run just before took 17.0) and 2026-08-12T18:42Z on paper-cpc (12325fc — the *same commit* had passed on main at 18:32Z; died at 13.3 min vs 16.7). Same-commit pass/fail ten minutes apart and two different death points → flaky and timing-dependent, not a deterministic 1.12.6 regression; the 1.12.4 pin is a toolchain freeze justified by local-gate parity, not a fix, and its three green runs since prove nothing at a ~2/330 failure rate. The ubuntu24 runner-image update in that window (20260810, published 2026-08-11T10:37Z) postdates the first failure, so an image roll does not explain onset either. The 2026-08-12 local 1.12.6 reproduction came back **GREEN** (fresh depot, CPU-only, `--threads=4`, 170 testsets — `gate_1126_nogpu.log`), so the crash has not been seen off CI; a 6-run 1.12.6 stress loop pinned to 4 CPUs (`taskset`, `JULIA_CPU_THREADS=4`, core dumps enabled) was launched 2026-08-13 to emulate runner contention. Mechanism note: all Octopus HDF5 use is scoped `h5open() do` blocks, and the installed HDF5.jl 0.17.3 already defers finalizers via `trylock` with every API call behind `liblock` (JuliaIO/HDF5.jl#990/#1048), so the classic finalizer race *should* be closed — the mechanism is genuinely unknown until a native backtrace exists. The raw CI logs (crash banner, runner-image build) are auth-walled to the API; they need a logged-in browser: runs 31629024074 (Aug 12) and 31448717154 (Aug 11). Version-asymmetry caveat on the pin: the v1.12.4→v1.12.6 backports (85 commits) include GC/threading *fixes* 1.12.4 lacks — a missing GC write barrier (JuliaLang/julia#61120, heap-corruption class), `jl_exit_threaded_region` on interrupt (#60822), uninitialized memory in the GC stack (#60651) — plus a new heap-size-based full-GC heuristic (#60376) that changes when finalizer bursts fire, a plausible modulator for a latent race firing on 16 GB CI runners and never on a 503 GB idle node. So 1.12.6 is the strictly more-fixed binary and the pin buys local parity only; if the stress loop stays green, the decision to loosen should weigh #61120 against the two observed 1.12.6 flakes. **Stress result (2026-08-13):** 3 of 3 completed pinned-4-CPU 1.12.6 full suites green (~22 min each); the loop was stopped at 3 of 6 planned runs to free the repository for the survey/F16 campaign — at the observed CI rate (~2/330) six local runs were never a strong detector, and the ongoing detector is CI statistics after any future un-pin. The crash remains unreproduced off CI. **Recommendation (2026-08-14, owner decision):** re-float the pin to '1.12' (= 1.12.6). The evidence: ~330 green 1.12.6 runs against 2 flakes; 1.12.4 lacks 1.12.6's GC write-barrier fix (#61120, heap-corruption class) and threaded-region fix (#60822), so the pin trades a known-fixed silent-corruption class for the avoidance of a ~0.6%-per-run visible flake; a flaky red is loud and re-runnable, a write-barrier miss is neither. Against: the recorded "loosen only after diagnosis" condition, which this row's later evidence supersedes in the recommender's judgment but which the owner set the mitigation under. **Approved and acted (2026-08-14):** the pin floats again; ci.yml carries the operational note (a signal-11 red after a passing testset summary is the known flake — re-run, and tally it HERE). Flake tally since re-float: **0 signal-11 flakes in 67 runs** (through `52ac035`, 2026-09-07Z; counted from the Actions API, 64 green and 3 red). The three reds are NOT this flake and are not tallied as one: they are 2026-09-07 `6b5abe8`/`e15b48e`/`a2d3286`, all the same real regression -- a new harness-MPI testset that hard-asserted an MPI child could launch, where CPU-only CI cannot, and whose unguarded `readdir` threw an IOError instead of failing the assertion. Named cause, fixed in `33173e0`, green since. They are exactly the case the operational note distinguishes: a signal-11 red arrives AFTER a passing testset summary; these arrived as a named assertion inside one. WHAT 0-IN-67 IS WORTH, stated rather than implied: at the observed pre-pin rate (~2/330 = 0.6%/run) the expectation over 67 runs is ~0.4 flakes, so zero is consistent with the rate being unchanged and does not yet distinguish "gone" from "still 0.6%". It is, however, 17x the evidence the re-float decision was taken on (0 in 4). The row stays open as the ledger on its own terms. This row stays open as the statistics ledger until either the crash reproduces somewhere debuggable or a Julia point release changes the question. **2026-09-12 note (facts that aged):** the floating `'1.12'` pin resolved to **1.12.7** on run 434 (2026-09-13 UTC), so 1.12.6 is no longer the newest 1.12.x; the run-434 red was NOT a segfault but a CPU-target tolerance failure diagnosed in the Twiss row and its history record; a Julia 1.12.7 CPU-only run of every analysis testset was green locally. **2026-09-13 note:** runs 435+ on Julia 1.12.7 without incident (run 435 on 59a2988, the CI-fix and stage 5 batch, green in 36 min; the floating '1.12' pin resolves to 1.12.7). **2026-09-14 tally note:** runs 436 (e960ca8, red at 9 min on the stage 6 one-tenth test pins), 437 (ce43179, red at 32 min 16 s on the `Physics contracts` copy of the same pin) and 438 (180ce70, green, 34 min 40 s) of 2026-09-13 all resolved the floating `'1.12'` to Julia 1.12.7 and none was a signal 11: the two reds were named assertions inside a testset (the case the `ci.yml` operational note distinguishes from the flake), the third ran the whole suite. Tally: 0 signal-11 flakes in these three 1.12.7 runs; the runs between `52ac035` (the 0-in-67 count) and run 434 are not recounted here. The row's 2026-08-12 sentence about a 1.12.4 pin described the two days that pin held; the pin has floated since 2026-08-14. **2026-10-19 comprehensive audit (A-5):** a local data point of the same shape — the gate's native arm on 24e8683 (Julia 1.12.4, CUDA active, four threads) died with signal 11 inside "Elements and scripts follow-ups" after every printed testset passed, while ten reading agents loaded the machine; the quiet-machine re-run is recorded in the audit record §6. |
| The full gate's native arm segfaults on 24e8683 on this machine, intermittently, always at one point | **open (2026-10-19, comprehensive audit: F-244; step 2 of the fix campaign run the same day: intermittent, 4 of 12 native-arm runs, no core captured, mechanism unknown; the same class as the CI segfault row below)** | signal 11 about 32 min into the native arm (CUDA active, four threads), once under agent load (00:28) and once on a quiet machine (02:39), after the two `observer_option_schema(::Type{BPMObserver})` overwrite warnings; the same code passed the arm at 10:02 on 2026-10-18. Ruled out: RAM, torn `tempdir()` files, test-environment versions, a dirty tree. Open candidates: GPU state (another process holds 11.9 GB), recompiled depot caches, `result/` leftovers in the gate worktree. Diagnosis runs and their result: record §6. **Step 2 (2026-10-19, owner's word):** twelve native-arm runs: 4 crashes (00:28, 02:39, 03:20, 11:22), 8 passes (every run since 11:31), the site always "One rng_id policy ..." (`runtests.jl:19046`) when it crashes; caches excluded (old set restored, pass), leftover `result/` files excluded as the cause (six passes with them present), the RNG registry lock-protected (read), the `@eval` redefinition clean in a probe, the site alone and the five testsets before it with forced GC all green; four core-capture runs all passed. Mitigations: gate scripts with core dumps on and a pseudo-terminal; ONE suite at a time on one machine (two concurrent suites fail the MPI seam testset through the shared `tempdir()`, F-223 live); a signal-11 gate is re-run once. Open: a core, when it next occurs. Record addendum of 2026-10-19 in [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md). |

Closure: the cause is named and fixed (record
[`ci_segfault_root_cause_2026_11_28.md`](ci_segfault_root_cause_2026_11_28.md)). The suite's
testset "The module precompiles without overwriting its own methods" rebuilt Octopus with
`Base.compilecache` in a child sharing the test process's Julia binary, flags and project, so it
replaced on disk the package image the test process had mapped. Julia 1.12's package images carry
no `.eh_frame_hdr`, and libunwind 1.8.1 re-reads such an image's `.eh_frame` address from the file
on every lookup, with every signal blocked; later backtraces through Octopus code therefore walked
the old image at the new build's offset, and a walk into unmapped memory was killed by the kernel
without a Julia banner, at whatever testset threw next. CI run 504 (`bbe7469`, 2026-11-28, Julia
1.12.7) was the first signal 11 in the 164 runs since the 2026-08-14 re-float. A reproduction
farm captured two deaths with cores (libunwind's `dwarf_readu32` under `dl_iterate_phdr`, inside
`ijl_throw`'s backtrace, every signal held, the image `(deleted)` and rewritten under its name);
the record's E4 probe found 398 of 400 libunwind lookups into the image correct before the
probe's rebuild and 0 after. The probe now compiles into a temporary depot of its own; its pins
and the driver's new class pin ("The run left every package image this process mapped in place")
were each shown red on the unfixed probe and green on the fix. The F-244 row's open candidates
(GPU state, recompiled caches, leftover files) are superseded: its deaths were the same probe on
the same mechanism. CI keeps a core-capture step (`.github/ci_core_report.sh`) should a silent
death recur.

### Rows retired by the owner's decision session — closed 2026-12-05

On 2026-12-04 and 2026-12-05 the owner decided, item by item, every row of `../todo.md` that waited
on the owner ([record](owner_decisions_2026_12_05.md)). The read found twelve rows whose work was
done or answered elsewhere: the API migration's own row (its push had happened), eight rows the
migration's stages had closed, and three answered by other work. They are kept here as they stood:

| item | state | notes |
|---|---|---|
| Element, beam, reference and task interface migration | **implementation authorized 2026-12-01; stage 0 closed; stages 1+2 closed 2026-12-02 (stage 1 `8944351`, stage 2 `9016ea1`, the reviews' corrections and the pair's record in the pair's closing commit); stages 3+4 closed 2026-12-02 (stage 3 `893ec87`: optics and emittance, `emit` on `Beam` and `LumpedRadSpec`, `sigma` deprecated on both, the campaign's one deprecation table; stage 4 in sub-batches 4A `40f3ed7`, 4B `ad539e9`, 4C-1 `3091107`, 4C `b3d8aa5`: one live reference, the record before `Beam` and `Lattice`, one mutable beam record with its reference and population, the lattice reference retired into saved data `data[:design_references]`, MAD-X's `t.reference`, snapshot format 3 with the explicit `migrate_references = true`; rulings 1-20, amendments 21-27; the reviews' corrections and the pair's record in the pair's closing commit); stages 5+6 closed 2026-12-03 (stage 5 `f0c0145`: the lattice's live `beam` attachment, both execution tables, the process-wide storage admission, the `machine` provenance option, the Machine-taking spellings deprecated; stage 6 `f048485`: the RF cavities' stored physical inputs, the prepared ramp route through `TurnModulated`, the beam's current and construction references, the `/beam_references` group; the stage-6 half of the correction batch `3d7cb93` with amendment 45, the stage-5 half and the pair's record in the pair's closing commit; rulings 28-45); stage 7 closed alone under the owner ruling of 2026-12-01: 7A `439e831` (the four Machine-taking spellings removed, 170 `sigma` sites moved, the final instruments), 7B+7C `d72832c` (the comparison matrix, rows 1-23 and P, and the one interleaved timing run, with amendment 58 and the coordinator's rulings on three declaration and instrument findings), 7D in the stage's closing commit (the review's ten leads fixed by the correction batch, the stage's fast lane, the record); stages 0-7 closed; the batch's full gate GREEN on `ed448cb` (2026-12-04, 07:45Z to 09:44Z: 694 testsets, 167,728 passes, 0 failures, the CUDA arm's 24 scripts, both MPI blocks and the examples testset executed; the receipt in the stage-7 record, "The batch's full gate"); the push owed to the owner's word** | [Design and stage acceptance rules](design/api_reference_and_task_interfaces.md), [source investigation](history/audit_api_reference_and_task_design_2026_11_30.md). Stages 0–7 cover preservation baselines, keyword constructors, nothing/composition and lattice identity, optics/emittance, single live reference, attached default beams and explicit task selection, TurnModulated preparation, and final migration/gate. Every implementation stage requires focused checks, fast green, a neighbouring audit and a local commit; the final batch requires a full gate before push. Keep weak-strong and strong-strong physics/performance unchanged. The existing flat-turn ramp must not silently become a cavity-local model; that extension remains conditional on separate physics validation. Current ramped weak-strong factors also retain construction energy: correcting them to the live reference is a separately measured physics decision, not unchanged-result API migration. Stage 0 recorded the baselines ([stage-0 record](history/audit_api_migration_stage0_2026_12_01.md), [review](history/audit_api_migration_stage0_review_2026_12_01.md)); stages 1+2 normalized the element constructors and the composition and lattice construction ([pair record](history/api_migration_stages1_2_2026_12_02.md), [stage-1 review](history/audit_api_migration_stage1_review_2026_12_02.md), [stage-2 review](history/audit_api_migration_stage2_review_2026_12_02.md)); stages 3+4 moved the sizes to `emit` with optics and gave the beam its one live reference ([pair record](history/api_migration_stages3_4_2026_12_02.md), [stage-3 review](history/audit_api_migration_stage3_review_2026_12_02.md), [stage-4 review](history/audit_api_migration_stage4_review_2026_12_02.md)); stages 5+6 attached default beams to lattices, selected tasks explicitly and prepared reference-dependent cavities through the turn-modulation wrapper ([pair record](history/api_migration_stages5_6_2026_12_03.md), [stage-5 review](history/audit_api_migration_stage5_review_2026_12_03.md), [stage-6 review](history/audit_api_migration_stage6_review_2026_12_03.md)); the stage-7 lists are the rows below (legacy `sigma` sites, the comparisons and declarations, the retired Machine routes); the closing cadence (1 with 2, 3 with 4, 5 with 6, 7 alone) and stage 7's production-fixture timing are the [owner ruling](design/api_reference_and_task_interfaces.md) in the design note's last section; stage 7's sub-batch 7A (2026-12-03, coordinator rulings 46-57 on the stage plan; [record](history/api_migration_stage7_2026_12_03.md)) made the comparison instruments final with declared predictions, removed the four Machine-taking task spellings behind one refusal by name, moved every `sigma` site whose round trip is bitwise and listed the rest, re-walked stages 1-6 and ran the old-tree CPU, acceleration and ramp arms on the `7e0b74a` archive; 7B and 7C (2026-12-04, `d72832c`) ran the comparison matrix (rows 1-23 and P: the CPU arms exact after the declarations, the CUDA arms under ruling 48 with amendment 58's between-process diagnosis, the MPI arms exact after the declarations, the parity driver `PASS` on both trees) and the one interleaved timing run (no shift above 10 % in any fixture); 7D (2026-12-04) closed the stage with the independent review's ten leads ([review](history/audit_api_migration_stage7_review_2026_12_04.md)) fixed by the correction batch (the record's "The correction batch" section) and the stage's fast lane recorded. Owed before anything reaches `origin`: the push, on the owner's word (the batch's full gate ran green on the final tree, the receipt above). |
| API migration stage 6: run provenance of the design, initial and current references | **closed by API migration stage 6B-2 (2026-12-02; ruling 41 discharging ruling 15)** | The design requires it (`design/api_reference_and_task_interfaces.md`, stage 4): "Run provenance distinguishes the input design reference, each run's initial reference and its evolving current reference. An ordinary machine snapshot is not a checkpoint of live particles." Stage 4 added no group (under the legacy ramp the beam's field was its construction reference, which a provenance row must not present as current). Stage 6B-2 lands `/beam_references` in every run artifact: one row per `execute!` and beam with the ledger slot, the source of the reference's motion, `completed`, and the design (the machine's saved reference for the beam's lattice), initial, current and construction references, each as presence, charge, mc2, key and value, under a row cursor so a crash never leaves a torn row; `read(out, :beam_references)`; the `:beam_references` receipt only when the reference can move (a ramp or an accelerating line), so fixed-reference records are unchanged; `design/run_artifact.md` carries the schema and the continuation rule, and the stage-0 comparator declares the group non-physics (`NON_PHYSICS_OUTPUTS`). Pinned by the suite's "Reference preparation: the run artifact records each execute!'s design, initial, current and construction references ..." (both task kinds, the coordinate-only beam, a failed window's `completed = 0`, a continued older file gaining the group). |
| The reference ramp's stronger line guard: every ring cavity's `beta0` and `strength` depend on the ramp's knob | **closed (2026-12-02, API migration stage 6, ruling 37; record `history/api_migration_stage6_2026_12_02.md`)** | Since stage 4C the ramp's run check compares the design reference the task's machine saved for the lattice the task tracks (`data[:design_references][:NAME]`; amendment 27, the 3+4 pair's correction batch: entries saved for other lattices are not compared) with the ramp's, structurally, and a task with a lattice and none saved for it skips the check and warns once per process, naming, since API migration stage 5 (ruling 30), `TrackingTask(machine[:NAME]; machine = machine)` (a selected lattice comes without the machine's data; the task's provenance option keeps it); a task built from a tuple has no lattice and no check. That comparison approximates the coupling it protects: the line's cavities are expressed over the ramp's knob. The guard that states the coupling itself (every ring cavity's `beta0` and `strength` expressions read the ramp's knob, transitively) needs no saved datum and covers a line built without a machine; it is a change of acceptance, so it lands with stage 6's normalization rework, not in stage 4. Closed: `_check_reference_ramp_run` refuses by name a ring cavity whose `e0` (voltage route), `beta0` or `strength` (strength route) is a knob expression reading none of the ramp's knobs (the energy knob and its companions, transitively through dependent knobs), naming both knobs with the remedy; the plain-number refusal stands beside it; pinned in `test/suite/reference_preparation.jl` (block K), `legacy.jl` ("every misplacement") and `beam_reference.jl` (the tuple task with the other knob's cavity). |
| Legacy `sigma` sites kept by API migration stage 3 | **closed by API migration stage 7A-2 (2026-12-03; coordinator ruling 47; record `history/api_migration_stage7_2026_12_03.md`)** | Stage 3 retired the decoupled size `sigma` for `emit` on `Beam` and `LumpedRadSpec`, keeping `sigma` as the deprecated spelling (one warning per process, refused beside `emit`); this row listed the sites that kept it (the suite's legacy probes, the module-qualified fixtures, the BOTH site, the frozen instruments and the non-frozen validation and profiling scripts) for one move in stage 7. Stage 7 built the per-site round-trip table (`history/api_migration_stage7_2026_12_03_evidence/sigma/sigma_roundtrip_table.tsv`, 268 rows from the re-taken census's 1105 calls, valued from the source or, for 9 sites, from the run-time census under the prelude) and moved every site whose round trip `sqrt(T(beta) * T(emit)) === T(sigma)` holds in every plane and every instantiation to the expression form `emit = sigma .^ 2 ./ beta` (170 calls in 21 files), keeping the rest with a one-line comment: 35 calls kept (12 non-bitwise, 1 splat, 22 unvalued). What still spells `sigma` and why: the deprecated route's own pins, `emittance_interface.jl`'s 23 sites (the census's SIGMA and BOTH rows: the stage-3 review's 20 `Beam` and `LumpedRadSpec` heads and 3 raw `ElementSpec{:lumped_radiation}` heads, 5 of them refusal probes passing `sigma` beside `emit`; ruling 56) and `beam_reference.jl`'s refusal probe; the frozen stage-0 instruments and production drivers (`validation/api_migration_*.jl`, `profiling/benchmark_track_cpu.jl`, `benchmark_collide_cpu.jl`, `machine_description_parity.jl`), run on both trees; the BOTH site's `sigma` arm (`validation/beam_optics_interface_consistency.jl`, one size keyword per arm now, the `sigma` arm the script's subject); the kept sites by `file:line`, each with its comment: non-bitwise (12, each missing by 1 ulp in one or two planes, the Float32 instantiation in most): `test/suite/legacy.jl:15357, 42766, 42798, 42801, 42894, 42897, 43305, 43335`; `validation/gaussian_pic_zscan.jl:88`; `validation/pic_grid_extent_stability.jl:96, 99`; `validation/slice_longitudinal_zscan.jl:182`; splat (1, `beta` arriving through `flatkw...`): `test/suite/legacy.jl:2577`; unvalued (22: the `@test_throws` probes `legacy.jl` 2583, 2585, 2651-2653, 9250, 9252, whose calls throw before the size is read; the two splatted sites `legacy.jl` 9191 and 20307, whose testsets the run-time census did not cover; the scripts whose sizes come from owners the table could not resolve, `bbscl` 68, 71, 88, `coherent_mode_scans` 49, 53, `emit_xcode` 38, 41, `lambda_flat_converged` 76, 80, `repro_exchange_leak` 24, 35, `mpi_collide_prototype` 125, 128): `profiling/mpi_collide_prototype.jl:125, 128`; `test/suite/legacy.jl:2583, 2585, 2651, 2652, 2653, 9191, 9250, 9252, 20307`; `validation/bbscl_comparison/octopus_strong_strong_bbscl.jl:68, 71, 88`; `validation/coherent_mode_scans.jl:49, 53`; `validation/emit_xcode.jl:38, 41`; `validation/lambda_flat_converged.jl:76, 80`; `validation/multi_process_memory/repro_exchange_leak.jl:24, 35`. The constructors' own forwarding and docstrings in `src/elements/radiation.jl` are the deprecated route itself, not sites. The deprecated spelling stays alive (its entries `Beam_sigma`, `LumpedRadSpec_sigma` in `_DEPRECATIONS`), its removal a decision for a later owner. |
| API migration stage 7: the comparisons and declarations the stage rulings assign to it | **closed by API migration stage 7B (2026-12-04; record `history/api_migration_stage7_2026_12_03.md`, section 7B; opened 2026-12-02 by rulings 19 and 23, extended 2026-12-03 by rulings 30 and 43)** | (1) Ruling 23: the preservation instrument's CUDA arm is recorded, not judged, until stage 7 states the rule for the families whose device reductions are not deterministic (PIC, Gaussian-PIC, Spectral). Stage 3's arm against the stage-0 archive read "different" for three reasons, told apart in the [3+4 pair record](history/api_migration_stages3_4_2026_12_02.md): the archive's compiled projections and `append` receipt predate the stage-0 corrections, and the final states of the 24 non-deterministic records differ at or under their own stage-0 floors while the 16 deterministic records are exact throughout. Stage 7 regenerates the old-tree arms with the final instrument, which removes the first two by construction, and rules on the third in writing before the final comparison, as a tolerance or as a physics-level comparison. (2) Ruling 19 (the stage-4 plan's D4-20): stage 7 compares the existing-driver wrapper's `params` string as physics (the derived view must reproduce the old values exactly) and declares the `reference` string's change for flat-keyword beams by name, with its reason, in the comparator's allowlist; nothing else is declared under ruling 19 (the plan's second D4-20 difference left with ruling 15's provenance row above). (3) Ruling 30: the `:run_artifact_output` receipt's `machine` field, the recorded machine's name, declared by name (20 of the preservation instrument's 40 records differ by it against the 5A tree). (4) Ruling 43: stage 6's differences, collected with ruling 30's in one table of the [5+6 pair record](history/api_migration_stages5_6_2026_12_03.md), "The stage-7 declarations, in one place" (thirteen rows: the voltage cavities' `:knob_resolution` receipts resolving `e0`, the `two_noise` ramp case running, the `construction_E0` row, the shifted knob epoch, `E0_current`, the recorded exit and current references, the refused repeated strong-strong case, the `/beam_references` group, the `:reference_ramp` receipt's `route` and `prepared_elements`, the zero recompile counts of the prepared route, the receipt-count changes, the compiled projection's `TurnModulated{E,R,Nothing}`); every other field is compared. Close when stage 7's record states all four. Stage 7B stated all four: (1) ruling 48's rule, in the record before the CUDA arm ran, applied to row 5 (16 deterministic records bitwise, 24 within `2 F_r` on the coordinates, three Float32 artifact records refused on one moment leaf each and diagnosed as device noise by amendment 58's between-process experiment, the ensembles overlapping); (2) ruling 19's `reference` string declared and attributed in row 23 for the track and collide fixtures, the `params` string equal everywhere; (3) ruling 30's `machine` field matched in every artifact record of rows 2, 3, 5, 7, 8 and 10; (4) ruling 43's thirteen rows attributed in the preservation comparisons (rows 2-10) and the TOML comparisons (rows 12, 14, 16), nothing unexplained; two declaration-file changes rode the stage (`r41` narrowed to the root rank's artifact records, the instrument-addition `r6A2` split into `declarations_archive_only.json`), both by the coordinator's rulings. 7D (2026-12-04, the review's leads U4-2 and U4-3): `r36`'s compiled-text normalizer anchored to the `TurnModulated{` type name (the comparator refuses an unanchored one at load) and `r30`'s machine name declared per record glob (`ring1` for the four tracking artifact records, `ring1+ring2` for the sixteen strong-strong ones; a wrong name shown to fail on a probe copy), the declarations file `e9feb562…`; rows 2, 3-vs-1, 5, 7, 8-vs-6 and 10 rerun with the same statuses and counts, the first outputs kept as `compare_<row>_before_anchor.json`. |
| API migration stage 7: the retired Machine-taking task constructors to remove | **closed by API migration stage 7A-1 (2026-12-03; coordinator ruling 46; record `history/api_migration_stage7_2026_12_03.md`)** | Stage 5 retired four spellings that chose lattices by a machine's count or declaration order (`TrackingTask(machine)`, `StrongStrongTask(machine)`, `StrongStrongTask(machine, :A, :B)`, a one-lattice `Machine` given as a `StrongStrongTask` line), each warning once per process and forwarding to the explicit selection. Stage 7 removed them: the forwarding methods and the fourth route's conversion are gone; a `Machine` where a line is expected is refused by name at the one site every task's line input arrives, `_element_tuple(::Machine)` (`src/tasks/Tasks.jl`), and two stubs refuse the arities nothing else catches, `StrongStrongTask(machine)` and `StrongStrongTask(machine, :A, :B)` (`src/tasks/strongstrong/interface.jl`); each refusal names the machine, its lattices, both replacements (`TrackingTask(machine[:NAME]; machine = machine)`, `StrongStrongTask(machine[:A], machine[:B]; machine = machine)`) and the stage, builds nothing and warns nothing. The four `_DEPRECATIONS` entries left the table (seven remain) with the tripwire's probes; the compatibility testset gave way to one refusal testset (`test/suite/task_selection.jl`, "a Machine where a line is expected is refused by name ..."), red with the forwarding re-injected under a removable prelude and green on the tree. Callers were found by the three instruments stage 5 needed: the static census, the run-time census and the examples' and parity driver's warning scans, before and after (the four spellings were called only from the tripwire and the compatibility testset); a probe of the old acceptance the warning hook could not see (`legacy.jl`, the one-lattice machine accepted through `_element_tuple`) surfaced in the removal's green run and was moved to the refusal. The analysis conveniences (`one_turn_matrix(machine)`, `analyze(analysis, machine)`) keep the one-lattice machine, which the design does not retire. 7D (2026-12-04, the review's leads U1-1 and U1-2): the by-count helper `_description_boundaries(::Machine)` (`src/lattice/composition.jl`, through `_machine_only_lattice(machine, "task admission")`), dead on the task path since the refusal and answering a direct call by the retired rule, removed (a machine falls to the generic `nothing`, pinned beside the refusal testset; red on the unfixed tree with the "task admission" ArgumentError); the stage-2 child refusal's second remedy names the explicit selection `TrackingTask(machine[:NAME]; machine = machine)` instead of "the machine itself where a task takes one", a route stage 7 refuses (the pins in `task_selection.jl` and `lattice_identity.jl`). |
| API migration stage 0: instrument items deferred by owner ruling 2026-12-01 | **closed by API migration stage 7A-0 (2026-12-03; coordinator ruling 52; record `history/api_migration_stage7_2026_12_03.md`)** | Two review leads ([stage-0 review](history/audit_api_migration_stage0_review_2026_12_01.md)) and one Minor, deferred because they did not bear on a verdict before stage 7's runs. (1) R4-4 retired for the comparator's outputs: the stage-0 summary files (`numerical_matrix_summary.json`, `baseline_cpu4_summary.json`, `baseline_cuda_summary.json`, `performance_integrity_summary.json`, `mpi2_vs_cpu4_progress.json` in the [stage-0 evidence directory](history/audit_api_migration_stage0_2026_12_01_evidence/README.md)) stay as the records they are, with no generator; from stage 7 on the comparators' outputs (`validation/api_migration_compare.py` and `validation/api_migration_compare_toml.py`, each running its self-controls before every comparison, both reading the declared-differences file `history/api_migration_stage7_2026_12_03_evidence/comparisons/declarations.json`) and the arms' receipt lines are the summaries. (2) R2-1 fixed: `validation/api_migration_existing_driver.jl` derives the recorded symbols from the included driver's text (every `const` declaration and column-0 global, plus the one hand-list of result bindings), records every `OCTOPUS_*` switch the driver reads with its resolved value or `default:<literal>` (`switches` in `input.toml`), lists the composite globals it skips, and a tripwire refuses a recorded set missing a `const`; red first (a copy with the former hand-copied list fails naming `BENCH_MPI`, `TURN_SERIES`, `BENCH_ARTIFACT`), then green (`recorded_consts` = `BENCH_ARTIFACT, BENCH_MPI, N_MACRO, TURNS, TURN_SERIES, WINDOWS`, seven switches). 7D (2026-12-04, the stage-7 review's lead U4-1): that derivation and its tripwire were both blind to the drivers' tuple form `const BENCH_RANK, BENCH_RANKS = let ... end` (measured: the live tree recorded six names and the tripwire passed), so the wrapper now derives the `const` names from the PARSED text (every name of a tuple left-hand side; a `const` inside a top-level `if`), records a composite `const` by `repr` as stage 0 recorded `BENCH_RESOLVED`, keeps the regex as a lower bound the parser must contain, and the tripwire compares the parsed set with the recorded set; green on both trees (`BENCH_RANK = 0`, `BENCH_RANKS = 1`; the collide driver's `BENCH_RESOLVED = "Octopus.ResolvedCPUExecutionPolicy(4, nothing)"`), the tripwire shown red with an injected drop. The 7C timing observations predate the fix and are not regenerated (the record's 7C section states the gap). (3) R1-4 fixed: `environment_rank*` joined the stems a used `out=` refuses in `validation/api_migration_preservation.jl`, the two-run probe red first (the second run rewrote `environment_rank0.toml`, its case from `ws_explicit` to `ws_derived`), then green (the second run refused with exit 1, the file unchanged). |
| Two knob-dependent RF cavities fail reference-chain validation | **closed by API migration stage 6A-1 (2026-12-02; confirmed 2026-12-01)** | The stage-0 ramp instrument reproduced eager `Float64(KnobCall)` in `_validate_reference_chain` for two cavities sharing the same reference, in Float32/Float64 and constant/changing programs, before coordinates, turns or the knob mutate: an existing source defect, not a deliberate ramp-model restriction; the [stage-0 record](history/audit_api_migration_stage0_2026_12_01.md) and frozen driver preserve the red witness. Stage 6A-1 validates the chain on the COMPILED cavities (`_validate_reference_chain(entries, elements)`, `src/tasks/Tasks.jl`: the spec walk keeps the positions, the compiled elements give `beta0`, `gamma0`, `strength` and `phase` as the kick uses them, the exit in Float64 as before), so knob-built and physical-input cavities compose, a broken chain is still refused by name, and the ramp instrument's `two_noise` case runs (its refusal files are the starting tree's record; the suite's "Reference preparation: the reference chain is validated on the compiled values ..." pins both). |
| Strong-strong accelerating lines accept repeated passes | **closed by API migration stage 6B-1 (2026-12-02; confirmed 2026-12-01; ruling 39)** | The starting-tree acceleration witness executed two passes through an accelerating cavity followed by a derived Gaussian collision in both precisions; `next_turn` became 2, while the reference stayed at construction energy; the TrackingTask twin refused these passes. The [stage-0 record](history/audit_api_migration_stage0_2026_12_01.md) retains the red guard witness and the separately accepted single-pass frozen-scale cases (about 4% difference for a 100 MeV gain at 2.5 GeV). Stage 6B-1 refuses a strong-strong window of more than one turn, or one not starting at turn 0, on a line holding an accelerating cavity, by name and before anything moves (`_execute_strong_strong_window!`, `src/tasks/strongstrong/interface.jl`); the single pass keeps its frozen scale (the kick compiled at the construction energy, `_beam_scalars` reading `construction_reference`) and moves the accelerated beam's `reference` to the chain's exit (ruling 38). The suite's "Reference preparation: a single accelerating pass moves the beam's reference ..." pins the refusal, the untouched beams and the frozen scale; the acceleration witness's `repeated_strong_strong` case records `accepted = false` from this stage on (declared for stage 7). |
| Composable machine descriptions: device verification and GitHub delivery | **implementation and neighbour audit complete; execution/delivery receipts linked below (owner authorised 2026-11-29)** | Design first: [`design/machine_description_composition.md`](design/machine_description_composition.md). Optional nesting, `Machine.data`, typed persistence, includes, recursive edits/inspection, split export, comparison and comprehensive example/output are implemented. The scoped [`audit and campaign record`](history/audit_machine_description_composition_2026_11_29.md) carries the measured checks, performance and remaining limits; the [`gate follow-up`](history/audit_machine_description_composition_gate_followup_2026_11_29.md) records the catalogue correction and replacement full gate, with execution receipts in its indexed evidence directory. CUDA remains unverified while this execution environment exposes no device nodes, despite owner authorization. Root `.git` is read-only and remote access failed at the environment boundary; a writable delivery git directory preserves the commit without changing that checkout. Close this row when the recorded external limitations are resolved. |
| The every-turn `MomentObserver` and artifact row dominate the CPU per-turn cost | **open (2026-10-14, the crab cavity noise MPI benchmark's dry run)** | `profiling/benchmark_track_cpu.jl` (tracking and beam-beam alone, no observer, no artifact) gives 23.1 ms/turn at N = 1e5 and 16 threads where the weak-strong harness with its every-turn moment observer and artifact row gives 117.6 on the same node (loads differ, so the split is approximate): about 80 % of a CPU turn is outside the tracking. The shape in the source: the CPU `_moment_observer_row` (`src/tasks/BeamObservers.jl`) collects the six coordinate arrays, builds the live flags, takes six masked means and then makes one SERIAL `_masked_global_sum` pass over the whole beam per requested moment -- 27 moments in the harness -- on one thread while the workers idle; the CUDA twin is one fused two-pass kernel. Shape of a fix: a fused parallel reduction that reads each particle's six coordinates once and accumulates all requested moments, chunked over the logical workers on the fixed chunk grid and folded in chunk order, or at least fewer passes; it must keep "a lost particle is excluded from every reduction, exactly" and the one-rank identity with the undivided run, it moves the recorded moments in their last bits once (the pins absorb that deliberately, not by widening), and it is measured before and after on the digest (`history/crab_cavity_noise_mpi_benchmark_2026_10_14.md`, section 3; the production run's `moment_step=50` variant sizes the term). **2026-10-19 comprehensive audit, measured:** F-78 — 27.6 ms per row at N = 1e5 for the default 27 moments, 75 % of a harness-like turn at four threads, 4.80 MB allocated per call from six `collect` copies; F-79 — the snapshot copies all six whole arrays device-to-host per fire (29 ms, 123 MB for `npart=16` at N = 2.56e6). |
| The cross-backend class composition rule does not model gradient amplification over turns | **open (2026-10-18, found by the beam-beam fix batch's unit M by measurement)** | A line's rounding class is the maximum of its members' (`_cross_backend_rounding` on a tuple), stated for a few turns; the flat `(drift, elliptic thin strong beam, drift)` line over 3 turns on CUDA reads px 3007 ulps of scale against the 2048 the elliptic beam declares (within class at one turn, and for the same elements inside a kept-whole sub-line), the strong beam's gradient amplifying its neighbours' last bits turn after turn. Either the rule gains a per-turn amplification term for a strong beam's neighbours, or the per-kind arm and the suite keep measuring single elements and one-turn lines, as they do; the unit's testset pins the round beam in a sub-line (class 8, measured 2-3) and lets the elliptic beam ride the misaligned shapes. Owner's call. **2026-10-19 comprehensive audit:** F-100 measures it on a single element (`MarkerSpec(x_pitch=1e-3)`: px 1951 ulps at 30 turns against the declared 1024, 6431 at 100); F-118, F-120, F-162 are per-kind siblings; F-101: the elliptic class is set by two Faddeeva algorithms, not rounding. |

Closure, in the order of the rows:

- **The API migration.** Stages 0 to 7 closed; the batch's full gate green on `ed448cb`
  (2026-12-04, 694 testsets, CUDA active, one native arm); pushed on the owner's word as
  `7e0b74a..47a3d71`; CI run 509 success (below). The row's two physics notes, the ramped
  weak-strong factors kept at the construction energy and the flat-turn ramp, became owner
  decisions 7a and 7b of the record.
- **The eight closed rows** (run provenance, the ramp's stronger line guard, the legacy `sigma`
  sites, the stage-7 comparisons, the removed Machine-taking constructors, the stage-0 instrument
  items, the two knob-dependent cavities, the repeated strong-strong accelerating passes) closed
  as each states and reached `origin` with the migration's push. The `sigma` row's last sentence,
  the deprecated spelling's removal, became the record's decision 6: removed now.
- **The composable machine description's delivery.** `c59aed6` reached `origin/main` (CI run 506
  success), and every full gate since has run with CUDA active, the API migration's among them,
  so the limits of the environment the row recorded no longer hold.
- **The moment observer's per-turn cost.** Answered by the comprehensive audit's fix batch 3,
  unit G (`6f3fcdd`): the CPU moment row is one fused two-pass fold, bitwise the old fold and
  15.6 times faster at the audit's fixture (40.6 to 2.6 ms and 4.80 MB to 7 KB per 27-moment row
  at N = 1e5; F-78), and the snapshot is built from views (F-79). The harness-level share the row
  quoted (about 80 % of a CPU turn) was not re-measured after the fix.
- **The class composition rule.** Answered by the owner's decision of 2026-10-24 (the Watch row
  "Cross-backend rounding classes"): declarations qualified by their turn count and regime, no
  per-turn growth model; the remaining work is unit J, plan step 6 of the record.

The CI runs since the last table (read from the public Actions API on 2026-12-05):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 504 | 46197394054 | `bbe7469` | the 2026-11-28 housekeeping touch | 2026-11-28T22:35:10Z | 2026-11-28T22:43:13Z | 8 min 3 s | failure, the signal 11 whose cause was found the same night (the section above) |
| 505 | 46273584608 | `f20331a` | the signal-11 fix and its gate records | 2026-11-29T14:34:35Z | 2026-11-29T16:28:06Z | 113 min 31 s | success |
| 506 | 46316171627 | `c59aed6` | composable machine descriptions: hierarchy and saved data | 2026-11-29T22:09:23Z | 2026-11-29T23:52:44Z | 103 min 21 s | success |
| 507 | 46549412768 | `72ecc84` | the MAD-X translation into native Julia | 2026-12-01T00:57:19Z | 2026-12-01T02:13:40Z | 76 min 21 s | success |
| 508 | 46580203621 | `7e0b74a` | the API migration's staged design | 2026-12-01T05:03:39Z | 2026-12-01T06:32:55Z | 89 min 16 s | success |
| 509 | 47344237227 | `47a3d71` | the API migration, stages 0 to 7, with its full gate receipt | 2026-12-04T13:29:16Z | 2026-12-04T15:17:16Z | 108 min 0 s | success |

### Rows retired by the API cleanup — closed 2026-12-05

Plan step 2 of the owner's decisions of 2026-12-04/05, carried out under the handoff the owner
approved on 2026-12-05 ([record](api_cleanup_2026_12_05.md)). Five rows closed whole and one in
part (items (1), (2) and (4) of the knob-given values' survivors; item (3) stays open in
`../todo.md`). They are kept here as they stood:

| item | state | notes |
|---|---|---|
| API cleanup: every replaced spelling removed, the thin cavities' single reference input, two registry and report fixes | **open (2026-12-05, owner decisions 6, 4, 5, 9b, 10, 11; plan step 2)** | Removed and refused by name with the replacement: the seven `_DEPRECATIONS` entries, the four `Base.depwarn` spellings (backend-tag `track!`, a positional policy, `GPUExecutionPolicy`, the two-component `alpha`), the `TrackingTask` keywords `actions` and `observers`; the internal sites migrated (the `sigma` census's 35 kept sites; the frozen API-migration instruments updated or retired). The thin cavities: the strength route takes `gamma0` or the energy, `beta0` derived at compile, the `beta0` plus `gamma0` spelling refused, the voltage routes' self-check removed, a knob energy below the rest mass refused by name, the ramp guard reading `gamma0`, the 16 bytes per turn located. Also: `register_element_meta!` refuses a second kind's claim on a friendly type; `configuration_report(task)`; the `:thin_strong_beam` kind retired; the strong-strong example's stream ids. Every removal red then green, with a repo-wide grep. Gate: full, CUDA active. |
| The prepared ramp route's residual 16 bytes per turn | **→ plan step 2, owner decision 5 (2026-12-05)** · **open (2026-12-03, measured by the 5+6 pair's correction batch, stage-6 half; not a blocker: within the suite's cost pins)** | After review lead R6-1's fix (the ramp's own knob moves attributed per turn) the prepared route's allocation slope is 1527.4 B/turn on the 4-entry F16 ring against stage 6's 1511.4, and 297695.4 against 297680.0 on the 164-entry instrument line (`stage6/perf6.jl` at one thread, three repetitions identical; `history/api_migration_stages5_6_2026_12_03_evidence/pair56/perf6_t1_corrections.log`): one boxed 16-byte value per turn, 1.1 % of the toy ring's bytes and 0.005 % of the line's, `maxrss` flat over 3000 turns. The typed binding of the marks removed 240 of the 256 B/turn the first fix cost; the remaining box was not located by reading (examined: the marks' read, the stale test's argument, the action's two epoch reads and one `Ref` write; the Core.Box sweep is green). Close by locating the box with an allocation profile of the prepared loop and removing it, the slope back to 1511.4, or by recording why it stays. **2026-12-05, owner decision ([record](history/owner_decisions_2026_12_05.md)):** located inside the API cleanup batch beside the thin cavities' single-input redesign, which changes what this route rebuilds every turn and re-measures its bytes anyway. |
| An all-Float32 accelerating cavity at gamma 2.66 is refused at construction by a one-eps residual | **→ plan step 2, owner decision 4 (2026-12-05)** · **open (2026-12-03, observed by the 5+6 pair's correction batch, stage-6 half; pre-existing on `f048485`)** | `ThinAcceleratingCavitySpec{Float32}(1.3f9; voltage=1.0f8, e0=2.5f9, mc2=Float32(PMASS_EV))` is refused at construction by `_check_reference_pair` (`src/track/longitudinal.jl:179`): the pair's residual is 1.1920929e-7, one Float32 eps at gamma 2.66, against the fixed `_REFERENCE_PAIR_TOLERANCE = 1.0e-10`, and the message "gamma0 = 2.6644723 implies beta0 = 0.9268998" names the very value given. The construction path has no Float32 allowance where the compile path's `_check_cavity_at_compile` has one; the correction batch's snapshot fixture uses the 275 GeV pair instead. Close by giving the construction check the compile check's precision allowance (derived from the element type, as `_check_cavity_at_compile` does), shown red with this spelling first, or by recording why a Float32 pair must be given in Float64. **2026-12-05, owner decision ([record](history/owner_decisions_2026_12_05.md)):** wider than this row says (record section 5.2): `ThinRFCavitySpec` is refused the same way, and the construction check refuses an all-Float32 pair at 71 % of proton energies (1 to 300 GeV) and 54 % of electron energies (0.1 to 20 GeV), a rounding lottery; Float64 inputs or `reference = ReferenceParticle(...)` construct. Decided: the thin cavities' strength route takes `gamma0` or the energy only, `beta0` is derived at compile, the pair checks go for new code, and the `beta0` plus `gamma0` spelling is refused by name (decision 6's rule). |
| `configuration_report` of a task's default beams | **→ plan step 2, owner decision 9b (2026-12-05)** · **open by decision (2026-12-02, the stage-5 plan's D5-18); trigger: a request for a report before a default-route run** | `configuration_report(task, rep)` and `configuration_report(task, beam1, beam2)` take the beams explicitly; there is no `configuration_report(task)` that resolves the source lattices' attached beams as `execute!(task)` does. Such a method is a second resolution site beside the one place each task kind receives its resolved beam (ruling 35), so it waits for a use. Close by adding it with the execution table's resolution and refusals (one helper shared with `execute!`), or by a decision that reports stay explicit. **2026-12-05, owner decision ([record](history/owner_decisions_2026_12_05.md)):** add `configuration_report(task)`, resolving the attached beams through one helper shared with `execute!`, in the API cleanup batch. |
| `register_element_meta!` rebinds an existing friendly type's class form silently | **→ plan step 2, owner decision 10 (2026-12-05)** · **open (2026-11-27, found by the suite split's reordering; record [`history/suite_split_2026_11_27.md`](history/suite_split_2026_11_27.md) section 2)** | A meta whose `friendly_constructor` is a type another kind already owns (the U12-8 control registers one on purpose, `DriftSpec` for a scratch kind) overwrites that type's entry in `ELEMENT_META_BY_FRIENDLY_TYPE` and, since 2026-11-26, its class form `(::Type{T})(template::ElementSpec)` by `@eval`, with no signal at registration; `validate_element_metadata()` reports the rebinding afterwards, and a container-level restore does not undo the method. The re-registration of a KIND warns (U12-7); the rebinding of a TYPE does not. Decision owed: warn or refuse at registration (an acceptance change: find every probing test first, the U12-8 control among them), and whether `_install_class_form!` should refuse a type whose meta it would displace. **2026-12-05, owner decision ([record](history/owner_decisions_2026_12_05.md)):** refuse at registration before anything changes (record section 5.3 reproduces the takeover); the U12-8 control gets a scratch type of its own. |
| Knob-given values and the flexible form: the four survivors | **→ plan steps 2 and 10, owner decision 11 (2026-12-05)** · **open (2026-11-27; the long row closed into the archive that day with every disposition it carried, these four re-measured on `5b9d670` and carried)** | (1) A knob energy resolving below `mc2` dies in the derived `beta0`/`gamma0` tree's `sqrt` at compile with a bare `DomainError` (re-measured 2026-11-27: `ReferenceParticle(:proton; E0 = @knob_expr(k.E0))` with the knob at 1e8 eV constructs, and `compile_runtime` of a cavity built on it throws `DomainError with -0.9886...`); a guarded tree (`max(g - 1, 0)`) would change the pinned tree text, so it is a decision: guard the tree, or re-check the resolved energy against `mc2` by name at the cavity's compile (`_check_cavity_at_compile` is the site). (2) The flexible `ElementSpec{:thin_strong_beam}` form requires every kernel parameter spelled out (re-measured 2026-11-27: `ElementSpec{:thin_strong_beam}(; kbb, sigma_x, sigma_y)` dies in `compile_runtime` with `KeyError: key :covariance not found`, the key the strong-beam consolidation introduced; `virtual_drift = :hirata` is reached only after it); F-93 class; price: the flexible form derives the kernel parameters as the friendly constructor does (batch A's fold hook `_fold_flexible_params!` is the door) or refuses by name with the constructor remedy. (3) The D12 chain gap: no task compares a beam's reference with a cavity's stored `beta0`/`gamma0` (re-measured 2026-11-27: a beam built at 3.5 GeV tracks through a cavity and through a lattice built at 2.5 GeV, accepted silently, tuple and lattice spelling alike; `_validate_reference_chain` compares the cavities with one another, and the ramp's run check compares the knob with its program, not the beam); price: one comparison at `_execute_tracking_window!` between `beam.reference` (when the beam carries one) and the lattice's or the first cavity's reference, refused by name, after the blast-radius grep of every test that tracks a reference-built beam through a cavity of another energy on purpose. (4) The shipped `strong_strong_tracking.jl` warns at construction that its proton beam's explicit `rng_id = 2` is already held by a radiation consumer (pre-existing on `1f129b8`, in every baseline log, still spelled so on `5b9d670`); changing the ids moves the example's fingerprints, so it is its own small batch with a new fingerprint baseline. **2026-12-05, owner decision ([record](history/owner_decisions_2026_12_05.md)):** (1) refused by name through `reference_beta` in the cavity redesign (step 2); (2) the `:thin_strong_beam` kind retired with `ThinStrongBeamSpec`, its raw form refused with the remedy `GaussianStrongBeamSpec` (step 2); (3) re-measured and folded into the turn-modulation redesign (step 10); (4) distinct explicit stream ids, old and new fingerprints recorded (step 2). |

Closure, in the order of the rows:

- **The API cleanup.** Every replaced spelling removed and refused by name with its replacement:
  the seven `_DEPRECATIONS` entries (the table, its warning and the validators' silencing scope went
  with the last of them), the four `Base.depwarn` spellings, the `TrackingTask` keywords `actions`
  and `observers`, and one more found at the integration, the `Beam` keyword `seed`, which warned
  through a bare `@warn` outside the table. The thin cavities take one reference input; the
  registry and report fixes below; `:thin_strong_beam` kept only as the Gaussian strong beam's
  stored kernel (the owner's ruling at the session's start). Gate and push: the record.
- **The prepared ramp route's 16 bytes per turn.** Located with `Profile.Allocs`: the plan loop
  boxed each plan segment every turn, and R6-1's `epochs` field had grown the ramp segment from 120
  to 128 bytes, one size class up; `_execute_tracking_plan_turn!` is unrolled. Coordinates bitwise
  first, then the interleaved slopes 1527.4 to 1223.4 B/turn on the 4-entry ring and 297695 to
  297392 on the 164-entry line, below stage 6's 1511.4. The prepared route keeps 16 B/turn over the
  flat one, the knob registry boxing each value the ramp sets (since stage 6), recorded as staying.
- **The all-Float32 accelerating cavity.** Constructs since the strength route takes `gamma0` or
  the energy alone and derives `beta0` at compile (decision 4); a Float32 sweep over 1 to 300 GeV
  protons and 0.1 to 20 GeV electrons constructs on both kinds; and a line of two consistent Float32
  accelerating cavities executes, the reference-chain check's tolerance now four units of roundoff
  of the cavities' type over its 1e-10 (the neighbour review's lead R2-4).
- **`configuration_report(task)`.** Added on both task kinds through the one resolution `execute!`
  uses (`_with_default_beam`, `_with_strong_strong_beams`), with `execute!`'s refusals in their
  text, the strong-strong slot forms and the resolved pair's refusals included (leads R1-2, R1-3).
- **`register_element_meta!`.** Refuses a second kind's claim on a friendly type before anything
  changes; the U12-8 control has a scratch type of its own; `register_friendly_alias!`, the second
  door to the same takeover, refuses it too (lead R2-5).
- **The survivors (1), (2), (4).** (1) A knob energy below the rest energy is refused by name at a
  cavity's compile through `reference_beta`'s guard. (2) An incomplete flexible kernel is refused
  by name at `thin =` and at compile instead of a `KeyError`. (4) `examples/strong_strong_tracking.jl`
  spells electron beam 1, radiation 2, proton beam 3; its six fingerprints moved, old and new in the
  record.

The CI run since the last table (read from the public Actions API on 2026-12-05):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 510 | 47555245188 | `45cd7cf` | the parallel gate's stage 1 and the plan step 2 handoff | 2026-12-05T18:41:56Z | 2026-12-05T20:39:44Z | 117 min 48 s | success |

### Rows retired by the parallel gate's stage 2 — closed 2026-12-06

Plan step 3 of the owner's decisions of 2026-12-04/05, carried out under the handoff the owner
approved on 2026-12-05 ([record](parallel_gate_stage2_2026_12_05.md)). Two rows closed: the parallel
gate (its stage 2: the last of `legacy.jl` peeled into eight area files, every file a worker ordered
by measured minutes, the parallel form the default and `parallel=off` the sequential one, the RNG
bracket of U33-5, CI as six shard jobs joined by an accounting job, the owner's `AGENTS.md` text),
and the suite split's peels (none left: `legacy.jl` is gone). What the batch found and left is the
new row "The parallel gate's stage 2 follow-ups" in `../todo.md`. They are kept here as they stood:

| item | state | notes |
|---|---|---|
| Parallel gate: the same checks, side by side, in two stages | **stage 1 implemented, committed and gated (2026-12-05, [record](history/parallel_gate_stage1_2026_12_05.md)): on one tree the sequential full gate 92.7 min and three parallel full gates 52.1 to 55.5 min, each equivalent to it, and P4 green on the pushed tree `e560932` (record section 4); the push on the owner's word of 2026-12-05, given before P4 ended on condition it ran as expected; its CI run recorded at the next ledger touch** · **open for stage 2 (owner decision 2; plan step 3)** | The full gate took 119 minutes on `ed448cb`, 104 of its 117 summed testset minutes in `test/suite/legacy.jl`, everything in one process on a 128-thread machine (record section 5.1). Stage 1: peel the `mpi` and `examples_validation` areas (the lists of `history/suite_split_2026_11_27_peels.md`, refreshed) and run them as worker processes beside the rest, each worker exactly an `only=` run at CI settings, the MPI seam's six launches and the example scripts side by side; target about 50 minutes. Stage 2: the other eight peels in ONE batch with one gate, every file a worker, slowest first, CI split into parallel jobs, the suite's RNG save and restore (U33-5); target 15 to 25 minutes. Required: per-worker temporary and result directories, an exactly-once tripwire, loud failure shown for a failing, a crashed, a hung and a missing worker, a sequential-against-parallel equivalence run, repeat runs for flakiness, addenda to `design/testing_lanes.md`, AGENTS.md's gate commands updated. "Full gate before every push" is unchanged. Gate: full (test infrastructure). **Stage 1, 2026-12-05:** `mpi.jl`, `examples_validation.jl` and `cuda_validation.jl` peeled; `parallel=<N>` in `test/runtests.jl` with `test/parallel_driver.jl` (every file a worker with the test process's settings and a `TMPDIR` of its own, slowest first; the accounting: verdicts, settings, every testset unit exactly once, every top-level expression evaluated; `idle_limit=`, and `keep_going=true` as a diagnostic, never a gate); the driver's self-test in `core.jl`, red under fifteen injected defects; an independent review's eleven findings fixed or recorded (the worst: the first worker evaluated a unit inside a `try`, turning a block's globals into locals, a red suite readable as green; record section 2b); a gate-level run red with a failing, a crashed, a hung and a missing worker; the MPI seam's six launches (250.7 s against 1217.5 s) and the example scripts (342.9 against 1195.3 s) side by side; `test/compare_gate_logs.jl`; the AGENTS.md text the owner approved (the parallel form is the full gate when its accounting is green). Running a file without `core.jl` in front found one stream-id pin that read the counter plus an offset, and a keep-going run of `legacy.jl` alone found nothing else. The comparator's first version took the line after a summary header as its row and misread the sequential log, whose stderr lines sit between two headers and their rows (fixed, a check in `core.jl`; record section 4). Stage 2 keeps: the other eight peels, CI as parallel jobs, U33-5, the default flipped, ordering by measured times. |
| The suite split: the peels still owed from `legacy.jl` | **→ plan steps 1 and 3, owner decision 2 (2026-12-05)** · **open (2026-11-27; the driver, `only=`, the layout tripwire, `core.jl` and the first area file landed, record [`history/suite_split_2026_11_27.md`](history/suite_split_2026_11_27.md))** | `test/suite/legacy.jl` held 451 testsets and 17 lane-gated blocks in the single file's order, and holds 434 and 13 since the parallel gate's stage 1 (2026-12-05: `mpi.jl`, `examples_validation.jl` and `cuda_validation.jl` peeled, [record](history/parallel_gate_stage1_2026_12_05.md); the other eight areas and the three owed artifact testsets are stage 2); each peel moves one area by title through `test/move_testsets.jl`, with its helpers (into the area file when it alone uses them, into `common.jl` when two files do), under the driver's layout tripwire, and is its own gated push. The count (2026-11-27, every one of the 468 remaining titles read and placed, times summed from the gate of `883a831`; the lists the mover takes are in [`history/suite_split_2026_11_27_peels.md`](history/suite_split_2026_11_27_peels.md)): `analysis_twiss` (113, 4.1 min), `lattice_machine` (69, 6.7 min), `elements_tracking` (89, 9.1 min), `beam_core` (39, 3.8 min), `strong_strong` (92, 5.2 min), `cuda` (13, 1.4 min), `turn_modulation` (15, 5.5 min), `contracts_metadata` (14, 7.1 min), `mpi` (16, 26.2 min), `examples_validation` (5, 21.6 min), and 3 testsets owed to the existing `artifact_observers.jl`. Hidden order dependence between regrouped testsets is the risk each peel's full gate measures; the split's own reordering found one (the U12-8 control left `DriftSpec`'s class form bound to its scratch kind, repaired in the control, record section 2), the first peel (the run artifact and the observers, 23 testsets) none. The three subprocess-bound sections (44 of the gate's 100 minutes) are the one lever left on the gate's own length and a separate decision. **2026-12-05, owner decision ([record](history/owner_decisions_2026_12_05.md)):** the peels belong to the parallel gate: `mpi` and `examples_validation` in stage 1, the other eight in ONE batch with one gate in stage 2; the subprocess-bound sections' lever is that gate. |

The CI runs since the last table (read from the public Actions API on 2026-12-06):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 511 | 47583905692 | `3b6cada` | the API cleanup (plan step 2) and the plan step 3 handoff | 2026-12-05T23:43:01Z | 2026-12-06T01:15:59Z | 92 min 58 s | success |
| 512 | 47625595997 | `aa62334` | the parallel gate stage 2 on the temporary branch `stage2-ci-check`: the first run of the six shard jobs and the join | 2026-12-06T08:00:12Z | 2026-12-06T08:42:17Z | 42 min 5 s | success |

### Rows retired by plan step 4, the hygiene batch — closed 2026-12-06

Plan step 4 of the owner's decisions of 2026-12-04/05, carried out under the handoff the owner
approved on 2026-12-06 ([record](hygiene_batch_2026_12_06.md)). Six rows closed whole; the Twiss
row closed in part (its item (3), the benchmark-maps header, stays open in `../todo.md`), F-179 left
the Minor-findings pointer row. What the batch found and left is the two new rows "Plan step 4's
questions for the owner" and "Plan step 4's leftovers" in `../todo.md`. They are kept here as they
stood:

| item | state | notes |
|---|---|---|
| The stored forms of the removed spellings: one rule for the snapshot, the flexible form and the overrides | **decided 2026-12-05 (the owner, at plan step 3's interview: refuse everywhere; [`HANDOFF.md`](HANDOFF.md), section 8)** · **→ plan step 4 (the owner, at its interview, 2026-12-06)** (found 2026-12-05, the API cleanup's neighbour review, leads R1-5 and R2-2) | The API cleanup removed each replaced KEYWORD and refused it by name, and its units applied two rules to the STORED form beneath it. (a) The thin cavities' `beta0` is refused on every route: the constructors, the flexible form, an assignment or placement override, `with_overrides`, the TOML element tables and member overrides, so a snapshot written before 2026-12-05 that stores a cavity's pair is refused by name on reading (`beta0` is no parameter any more). (b) The radiation element's `sigma` and the Gaussian strong beam's `mean` and `hvoffset` stay readable where a spec STORES them -- a raw `ElementSpec`, an older snapshot (every radiation element of a snapshot written 2026-11-25 to 12-02 stores `sigma = (-1, -1, -1)`), the class form's template -- so old snapshots load; and the same stored keys are also writable as NEW input through `entry.k = v`, `with_overrides` and placement overrides, where they act at compile (review probes: `with_overrides(..., sigma = ...)` switches excitation on and survives a snapshot round trip; `s.mean = m6` replaces a given `center` silently, a pre-existing consequence). Decide one rule: keep the stored keys readable from snapshots only (refuse them on the assignment and override routes), refuse them everywhere (old snapshots refused by name, as the cavities' are), or keep (b) as it is and document the override routes. The parameter meaning of the radiation `sigma` now says what is true today. Record: [`history/api_cleanup_2026_12_05.md`](history/api_cleanup_2026_12_05.md). **Decision (2026-12-05):** refuse everywhere: a stored key of a removed spelling (the thin cavities' `beta0`, the radiation `sigma`, the Gaussian strong beam's `mean` and `hvoffset`) is refused by name on every route, including the reading of a machine file written before the cleanup (a standalone TOML snapshot, or the one a run artifact embeds under `/machine_snapshots/<sha256>`; the remedy, re-export), the input and override routes (`entry.k = v`, `with_overrides`, placement overrides) included; the writer stops storing them, and the committed snapshots that store one are regenerated (`examples/weak_strong_machine_description.toml` stores `mean` and `hvoffset`). |
| `Beam`'s explicit `rng`: a supported convenience or a deprecated path? | **decided 2026-12-05 (the owner, at plan step 3's interview: supported; [`HANDOFF.md`](HANDOFF.md), section 8)** · **→ plan step 4 (the owner, at its interview, 2026-12-06)** (found 2026-12-05, the API cleanup's neighbour review, lead R1-7) | The `Beam` docstring calls an explicit `rng` "a convenience override" (it ignores `rng_id`, draws where the RNG lives and makes no cross-backend claim) and two source comments call it "the documented deprecated path" (`src/beam/Beam.jl`, the `_alloc_randn` note and the Gaussian draw's comment). Since the API cleanup removed the per-beam `seed` (refused by name with `set_global_rng!` and `rng_id`), the explicit `rng` is the one per-beam escape from the counter RNG; it is judged by name before the policy is activated since the cleanup (lead R1-6). Decide: a supported option (the comments corrected, a schema entry if it is public configuration) or a replaced spelling (removed and refused by name, decision 6's rule). **Decision (2026-12-05):** a supported convenience: the two "deprecated path" comments corrected, the docstring saying it ignores `rng_id` and makes no cross-backend claim, a schema entry if it is public configuration. |
| The PTC finite-length cavities take `beta0` alone | **decided 2026-12-05 (the owner, at plan step 3's interview: the same rule; [`HANDOFF.md`](HANDOFF.md), section 8)** · **→ plan step 4 (the owner, at its interview, 2026-12-06)** (found 2026-12-05 by the API cleanup's unit U3) | Owner decision 4 gave the THIN cavities one reference input, `gamma0` or the energy, never `beta0` alone (ill-conditioned near the speed of light: about 0.5 % in `gamma0` at 275 GeV in Float32). The PTC finite-length `RFCavitySpec` and `CrabCavitySpec` take `beta0` alone to set the RF wave number; the decision's text names the thin cavities, so the batch did not change them. Decide whether the same rule applies (their `beta0` derived from `gamma0` or an energy, the `beta0` spelling refused by name). **Decision (2026-12-05):** the same rule: `gamma0` or the energy as the one reference input, `beta0` derived at compile, `beta0` alone refused by name. The same interview confirmed the thin cavities' refusal of a reference at rest and of a non-finite one as landed by the API cleanup (decision 4's "`gamma0 >= 1`" read as `gamma0 > 1`, finite; `ReferenceParticle` refuses the same), which the PTC cavities take with the rule. |
| A thin cavity's stored reference key on the other route is refused only at compile, without the placement's path | **→ plan step 4 (its handoff, section 3)** · **open (2026-12-05, the API cleanup's neighbour review, lead R2-8; a nit)** | Since the API cleanup a cavity's compile refuses by name a reference key the stored route never reads (until then silently ignored): `with_overrides(lat, "R/C" => (charge = -1,))` on a strength-built cavity, `line[i].charge = -1` and a TOML member override are accepted and the refusal comes at `compile_runtime`, naming the element type but not the placement (the `beta0` override is refused at the door with the placement's path). Close by running the stray-key rule in the override guard family (`_reject_folded_override` and siblings, src/lattice/overrides.jl), or by recording why the compile is the place. |
| The hygiene batch: the audit leftovers' fixes and derived lists | **open (2026-12-05, owner decision 18; plan step 4, with the Twiss row's decision 14)** | Fixes: U31-6 (an inactive `misalign_convention` refused; the two `@test_broken` markers become tests), F-179 (a floor-based refusal of a near-zero `h`), the knob-valued `ref_tilt`'s eager conversion, the inert placement `name` override, the strong beams' undeclared enums, the MAD-X benchmark's coasting precondition, the `:extrema` extent overflow, `profiling/crab_cavity_noise_backends.jl` exiting 0 when every arm fails, the dead `_moment_denominator`, the Julia 1.12 world-age access in the testset "The standalone theory script's constants match the framework's" (in `test/suite/strong_strong.jl` since the stage 2 peel) (`getfield(sandbox, fname)` reads a binding the sandbox defined after the testset's world began: two WARNINGs in every gate log of 2026-12-05, "will error in future versions of Julia"; `Base.invokelatest(getfield, sandbox, fname)`). Derived lists for hand copies: six CUDA route lists, `_active_cuda_launch`'s `:auto` rule, three spectral mesh-arithmetic copies, fifteen deposit ids, five registry restores, the PIC receipt shapes, the ForwardDiff twin gate. Additions: a `loss_report` option for `StrongStrongTask`; `_cuda_pic_async_luminosity_enabled` measured, removed if unused, declared otherwise; `validation/gaussian_slicing_convergence.jl` re-run for the slicing note's `:chromatic` column. Gate: full, CUDA active. |
| The parallel gate's stage 2 follow-ups | **→ plan step 4 (the owner, at its interview, 2026-12-06)** · **open (2026-12-06, found by plan step 3)** | Found by the stage 2 batch ([record](history/parallel_gate_stage2_2026_12_05.md), sections 4 and 6) and left for a later batch: (1) `test/compare_gate_logs.jl` drops a summary row a warning cut after its FIRST count (`|  100  ┌ Warning: ...`, the Total column lost; seen in the sequential gate of `0ed6280`, read by hand there): read the count columns present when every one of Pass, Fail, Error and Broken is among them, with a self-check case. (2) `@allocated` reads a counter every thread adds to (measured: an allocation-free loop read 1.5 MB beside an allocating thread); one CUDA luminosity pin flaked once in 152 gate logs and reads the least of three now; the suite's other allocation pins (about sixty `@allocated` sites) are the same class: move the single-reading ones to a least-of-several form, or record why a pin is immune. (3) A parallel worker still loading its packages when its parent dies does not notice until its housekeeping starts after the load (seen when a gate chain was stopped by hand): start the parent check before the package load, or accept and document it. (4) The peeled files' section comments that say a unit's testsets "land directly below this comment and nowhere else" (about fifteen, in `lattice_machine.jl`, `beam_core.jl`, `elements_tracking.jl`) describe the single file: reword or drop. (5) The minutes table's cuda column predates `cuda.jl`'s nine routes: refresh it from a gate log (`test/suite_minutes.jl --cuda`), and its cpu column from CI's join annotation. Gate: full (test infrastructure). |

Closure, in the order of the rows (the record's section 1 has every number):

- **The stored forms of the removed spellings.** One table, `_REMOVED_STORED_KEYS`, read by every
  route into a spec's stored parameters or a placement's overrides, the snapshot reader and the
  writer included (unit B2); the PTC cavities' `beta0` joined it at the integration, each row
  carrying the stamp of the batch that removed it. `examples/weak_strong_machine_description.toml`
  regenerated.
- **`Beam`'s explicit `rng`.** Documented as a supported convenience, the two "deprecated path"
  comments corrected (unit B1); the schema question is owner question 3 of the record.
- **The PTC finite-length cavities.** `gamma0` (or `reference`) the one reference input, `beta0`
  derived at compile and refused by name on every route; the PTC comparison did not move (unit B1).
- **The stray cavity key.** Refused at every override door with the placement's path (unit B2).
- **The hygiene batch.** Every item: the fixes (U31-6, F-179, the knob-valued `ref_tilt` found
  fixed by `72ecc84` and pinned, the element `name` override refused, the strong beams' enums
  declared, the MAD-X benchmark's coasting precondition, the `:extrema` extent refused, the crab
  driver found fixed by `21d2cc2`, `_moment_denominator` removed, the world-age access); the derived
  lists (the CUDA routes, the `:auto` rule, 18 deposit codes, six spectral mesh copies, eight
  registry restores, one pair-schedule receipt, the ForwardDiff gate); the additions (`loss_report`
  for `StrongStrongTask`, the async luminosity switch removed by measurement, the slicing study
  re-run). Units A1, A2, B1, B2, C, D.
- **The parallel gate's stage 2 follow-ups.** All five items (unit D).

The CI run since the last table (read from the public Actions API on 2026-12-06):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 513 | 47630673471 | `c3b1034` | the split CI's first run on `main`, and the plan step 4 handoff | 2026-12-06T08:59:08Z | 2026-12-06T09:38:27Z | 39 min 19 s | success |

### A row answered at plan step 5's approval — closed 2026-12-06

The owner answered plan step 4's ten questions at the interview that approved plan step 5
([handoff](../HANDOFF.md), section 8, as it stood at the session's first commit). Accepted as they
are: the real-class window at multiplier 3 (question 1; CI run 514 below green, its
`analysis_twiss.jl` shard on an icelake-server runner; a later red is a finding, not a pin to widen),
the in-place stray-key order (question 7), the strong-strong `loss_report` default `true` (question
8). Decided with work, carried by the row "Plan step 4's leftovers" in `../todo.md` as its items
(k) to (q), placed as plan step 5b: the zero graph below cap 1 refused and `_dispersion_to_graph`
deleted (2); `Beam`'s Gaussian and RNG keywords a schema class (3); the PTC cavities' omitted
`gamma0` from the executing beam's reference (4); the patch's `convention` at construction (5); a
removed keyword given as `nothing` refused (6); the Gaussian-PIC receipt's echoed flags dropped and
`device = true` in the CUDA pair-schedule receipt (9); the recorder pin on a fresh recorder per
reading and the parent watch for the worker's whole life (10). The wavefront switch (9, second
part) and the PIC `green_code` encoding joined plan step 5. The row as it stood:

| item | state | notes |
|---|---|---|
| Plan step 4's questions for the owner | **open (2026-12-06; for the next session's interview)** | Ten questions the hygiene batch raised and did not decide, each with its context in the [record](hygiene_batch_2026_12_06.md), section 6: (1) the real-class window's 1.6 % margin at `_REAL_CLASS_MULTIPLIER = 3`, unmeasured on CI's arm; (2) the zero graph on a map with ||M_rl||_F < 1, which cap 1 does not refuse, and the uncalled second (D7) copy `_dispersion_to_graph`; (3) `Beam`'s Gaussian and RNG keywords as a schema class; (4) the PTC cavities' now-required `gamma0`, or the beam's reference when omitted; (5) the patch's own `convention` under the construction-time one-table rule; (6) removed keywords given as `nothing`; (7) the in-place stray-key order on a voltage-built cavity; (8) the strong-strong `loss_report` default; (9) unit A1's three (the Gaussian-PIC `:cuda_pic_algorithm` receipt's echoed flags, the wavefront switch's measurement, CUDA's `inner_workers = 0`); (10) unit D's two (the exempt recorder pin, the parent watch's span). |

The CI run since the last table (read from the public Actions API on 2026-12-06):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 514 | 47675439835 | `a637957` | plan step 4, the hygiene batch, and the plan step 5 handoff | 2026-12-06T16:50:10Z | 2026-12-06T17:28:06Z | 37 min 56 s | success |

### A row closed by plan step 5, `green_cache` — closed 2026-12-06

Plan step 5 of the owner's decisions of 2026-12-04/05, carried out under the handoff the owner
approved on 2026-12-06 ([record](green_cache_2026_12_06.md)). `green_cache` is `true` or `false`, one
entry per mesh the `interaction_grid` defines; `green_cache_min_ratio` and `green_cache_growth`
replace the `slice_pair_green_*` knobs, the old spellings refused by name through one table on every
route; growth 0 is exact reuse, the uncached result bit for bit across turns on the CPU; the `:node`
route's cross-turn cache on the CPU, MPI and both CUDA node routes, decided at collide start (CPU
4.60 -> 1.54 s per collide at 150k/15/128; CUDA -11..-25 % per turn at 500k/15/128; node results move
3.2e-3 relative at the default growth, declared). With it the leftovers row's item (c), the wavefront
Green switch, measured and removed, and (d)'s `green_code` from one source. The row as it stood:

| item | state | notes |
|---|---|---|
| `green_cache` as a switch keyed by the interaction grid, and the `:node` route's cross-turn cache | **open (2026-12-05, owner decision 19; plan step 5)** | `green_cache` takes `:slice_pair` or `:none` today, a granularity word only the default `interaction_grid` matches; the `:node` route builds a fresh mesh cache every collision (`pic_cpu.jl`) and on CUDA never writes the cache. Decided: `green_cache = true` (default) or `false`, one entry per mesh the `interaction_grid` defines; `green_cache_growth` and `green_cache_min_ratio` replace the `slice_pair_green_*` knobs (old spellings refused); the `:node` cross-turn cache on the CPU, CUDA sequential and wavefront and MPI routes, still decided at turn start; node-mode results change at the cache's growth (1.96e-3 relative at 0.25, exactly 0 at growth 0), declared; a test that growth 0 reproduces the uncached result bit for bit; the node speed-up measured. With the leftovers row's (c), `_cuda_pic_wavefront_green_fft_enabled` measured (fused against per pair, no cache, the same tree twice first) and removed, and (d)'s PIC `green_code` hand encoding at the two CUDA launch sites and two kernels from one source (the owner's placement, 2026-12-06). Gate: full, CUDA active. |

### A row closed by plan step 5b, the leftovers of plan steps 4 and 5 — closed 2026-12-07

Plan step 5b of the owner's decisions of 2026-12-04/05, carried out under the handoff the owner approved on
2026-12-06 ([record](leftovers_2026_12_06.md)). Closed: items (a), (b), (d)'s rest, (e), (f), (g), (h), (i),
(j), (l) to (v) (the record's sections 1 to 3, the review's fixes in section 4). Item (k) was implemented and
withdrawn after the independent review measured it refusing every route of a valid dispersion-suppressed map;
it is the first of the eleven questions of the row "Plan step 5b's questions for the owner" in `../todo.md`.
With it, CI run 515's red: the parallel gate driver's self-test (a worker that never yields outlived its
killed parent by more than 30 s under `prctl(PR_SET_PDEATHSIG, SIGTERM)`), fixed by the kernel's SIGKILL for
the worker's whole life and a shell group watch for its children (record, section 1). The row as it stood:

| Plan step 4's leftovers: review and unit leads | **→ plan step 5b, the owner's placement (2026-12-06)** · **open (2026-12-06, found by plan step 4); item (c) and (d)'s `green_code` closed by plan step 5 (2026-12-06, [record](green_cache_2026_12_06.md))** | From the [record](hygiene_batch_2026_12_06.md) (sections 3 and 1) and the untracked reports under `result/plan4_2026_12_06/`. (a) The override guard family: one guard list for every route (`with_overrides`' key check runs two of the in-place route's six guards, so its `name` and `misalign_convention` refusals lose the `with_overrides(...)` prefix), the snapshot reader's location on B1's `name` and `misalign_convention` refusals, and the stray-key rule at the `LineEntry` door (review leads R1-4, R1-5, R1-6). (b) The class form `Spec(template; reference = ref)` over a template storing `gamma0` is refused with "drop `gamma0`", which the caller never gave (R1-3; the thin cavities first, the PTC kinds since this batch). (c) Closed by plan step 5: the wavefront Green-FFT switch measured (per-pair +11.1 % and +60.5 % per turn) and removed, the fused build kept. (d) The PIC `green_code` hand encoding: closed by plan step 5 (one tuple, both kernels decoding both device types); the Gaussian-PIC `:cuda_pic_algorithm` receipt echoes three flags (A1 lead 3; owner question 9); the CUDA launch-config contract's hand-spelled expected flags (A1 lead 4); the moment observer's hand-spelled coverage cap 256 (A1 lead 5). (e) A one-rank multi-process spectral 6D collide of Float32 beams is not the CPU collide bit for bit, against `spectral_sliced.jl`'s header (A2 candidate 1, pre-existing); the CPU in-process PIC sizes Float32 beams' meshes in Float64 (candidate 2); `green_type = :lattice` with an absurd aspect ratio throws an unlocated `InexactError` in `_pic_lattice_box_mult` (candidate 3). (f) Every `::Bool`-typed public keyword answers a wrong type with Julia 1.12's unnamed "non-boolean used in boolean context" (`TrackingTask(record_turn_times = :yes)`): a sweep of the public constructors (A2 candidate 5). (g) The extracted runner does not import `Logging` (A2 candidate 6). (h) The slicing note's hadron N_s = 15 cell reads 3.8e-6, the re-run 3.859e-6 (A2 candidate 7). (i) The census driver selects suite blocks by text needles (R1-9; the one block it missed measured clean). (j) The exempt recorder pin sums 62 bare `@allocated` windows (R2-6); decided: each reading takes a fresh recorder and the exemption ends. **The owner's answers to plan step 4's questions (2026-12-06; the [handoff](../HANDOFF.md), section 8, and the archive's note of that day) add:** (k) the zero graph below cap 1 refused once the floor reaches its own residual ||M_rl||_F, and the uncalled `_dispersion_to_graph` deleted (question 2); (l) `Beam`'s Gaussian and RNG keywords (`emit`, `beta`, `alpha`, `cutoff`, `rng_id`, `rng`) a class in `beam_initialization_option_schema`, each with its receipt field and effectiveness probe (question 3); (m) the PTC finite-length cavities take an omitted `gamma0` from the executing beam's reference, as the thin cavities' physical-input form does (question 4); (n) the patch's own `convention` under the construction-time one-table rule `misalign_convention` follows (question 5); (o) a removed keyword given as `nothing` refused by its presence (`LumpedRadSpec(; sigma = nothing)`, `GaussianStrongBeamSpec(; mean = nothing, hvoffset = nothing)`; question 6); (p) the Gaussian-PIC `:cuda_pic_algorithm` receipt drops its three echoed flags (item (d)), and the CUDA pair-schedule receipt gains `device = true` (question 9); (q) the test worker's parent-death watch kept for the worker's whole life, with an exit hook that stops its child process groups (question 10). **Plan step 5 adds (2026-12-06; its [record](green_cache_2026_12_06.md), section 5, the questions for the owner):** (r) an `interaction_grid` field for `StrongStrongPICBackendConsistencyContract`, so the CPU/CUDA node cache history is contracted, not only tested; (s) the dead `green_cache` argument of the CUDA PIC routes and its three helpers; (t) the slice-pair route asserting its cache's element type as the node route does; (u) the internal "slice pair" names of the cache that serves every interaction grid; (v) the validation scripts that run `:node` at the default cache re-run (their numbers move by about 3e-3 relative). Accepted as they are: the in-place stray-key order (question 7), the strong-strong `loss_report` default `true` (question 8), the real-class window at multiplier 3 (question 1, CI run 514 green). |

The CI run since the last table (read from the public Actions API on 2026-12-06; the job log read from the
archive the owner downloaded):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 515 | 47706628554 | `a3f48a1` | plan step 5, `green_cache`, and the plan step 5b handoff | 2026-12-06T21:53:06Z | 2026-12-06T22:26:35Z | 33 min 29 s | failure: shard 5, `core.jl:1219`, the driver self-test's loading worker alive 30 s after its parent was killed (fixed by plan step 5b, record section 1) |

### Three rows closed by plan step 6, unit J and the owner's answers to plan step 5b's questions — closed 2026-12-07

Plan step 6 of the owner's decisions of 2026-12-04/05, carried out under the handoff the owner approved on
2026-12-07 ([record](rounding_classes_2026_12_07.md)). Closed: the Watch row on the cross-backend rounding
classes (the quick path of 2026-10-24: every class states and is measured at its point, which the batch
extended to the turns, the regime and the particle counts, each measured at every value a reader judges at;
the elliptic kick's algorithm class; F-100, F-101, F-103, F-105, F-118, F-120 (closed earlier by `32b2b57`),
F-162, U32-3 declared at its point, U37-7, and the five Float32 ids F-27, F-28, F-30, F-33, F-37; the
record's sections 2 and 3); the radiation element's class row (a regime guard for damping inside its maps,
measured, and the contract given such an instance through the one regime table); and the row of plan step
5b's eleven questions, answered at the interview and carried out (the record's section 2, unit QC's study
for answer 2). Their open questions are the row "Plan step 6's questions for the owner" in `../todo.md`.
The rows as they stood:

| Cross-backend rounding classes: composition, regime, algorithm | **→ plan step 6, owner decision 1 (2026-12-05)** · **decided 2026-10-24 (the owner's go-ahead on the integrator's recommendation): the quick path, scheduled after the crab-noise production sweep's GPU use** -- (1a) every `CrossBackendRounding` declaration states the turn count and regime it was measured in, and the class testset and `validation/tracking_backend_consistency.jl` measure at exactly that point (F-100, F-162, F-118); (2b) the elliptic beam-beam kick carries a declared algorithm class, the two routes' difference measured and bounded (F-101); F-103 (ulps counted in the representation's own type; NaN payloads do not violate `:untouched`), F-105 (the wrapper's `written` set follows the line rule) and the five Float32 ids F-27, F-28, F-30, F-33, F-37 (two small code fixes: the CUDA slice membership formula, the Float32 solver's luminosity type; three declarations) ride along; estimated two to three days of unit work and one two-arm gate | medium, a design decision first: per-turn growth in the class rule or a turn-count-qualified declaration; one Faddeeva algorithm on both backends or a declared algorithm class; Float32 ulps. Record: [`history/comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) §4 (the findings), §7b (this row). Batch 3 (2026-10-22) left this row open: it waits on the owner's two design decisions (the turn-growth regime option and the Faddeeva option; the integrator recommended qualified declarations and one algorithm on both backends); the brief is `result/fix_batch3_2026_10_20/plan/J.md`; unit I's CUDA re-measurement (0 violations in 18 class rows after the cancellation-free exact drift) is its first input. Record: [`history/comprehensive_audit_fixes_2026_10_21_batch3.md`](history/comprehensive_audit_fixes_2026_10_21_batch3.md). Decided 2026-10-24: not taken now are the per-turn growth model in the composition rule (1b: the marker's 95 to 6431 ulps over a hundred turns is gradient amplification of the tracked motion, not rounding; an open-ended campaign) and one Faddeeva algorithm on both backends (2a: it would move every CPU elliptic result by the two routes' difference, hundreds of ulps of scale, with the pin churn that follows); both stay available if the measured classes prove insufficient. J does not touch the crab-noise study: its strong beam is elliptic with the `:hirata` virtual drift and runs on the GPU, where the Weideman form already evaluates the kick; only the gate's CUDA arm must not share the GPU with the production sweep. The brief `result/fix_batch3_2026_10_20/plan/J.md` carries the decision; the `fix3-J` worktree is stale at da40d39 and is re-cut from main when the unit starts. **2026-12-05, owner decision ([record](history/owner_decisions_2026_12_05.md)):** no longer scheduled after the crab-noise production sweep, which the owner ruled outside the ledger (physics research); the only rule kept: J's CUDA gate run never shares the GPU with a physics run. J also takes U32-3, U37-7 and the radiation element's class row, and re-measures every finding on the current tree first. |

| The radiation element's declared cross-backend rounding class is exceeded on a coupled, dispersive, damping-only element | **→ plan step 6, owner decision 1 (2026-12-05)** · **open (2026-12-02, found by API migration stage 3's probe; pre-existing, outside the migration; a candidate for the next audit, not the stage-3/4 pair)** | `_cross_backend_rounding(::LumpedRad)` (`src/elements/radiation.jl`) declares 8 ulps of each coordinate's scale (`max_i abs(a_i - b_i) / eps(max_i max(abs(a_i), abs(b_i)))`) for "damping inside dispersion or coupling maps". Measured CPU against CUDA after 3 turns of 4096 particles from a deterministic start (sinusoids of scale 1e-4, 1e-5, 1e-4, 1e-5, 1e-3, 1e-4), the element `LumpedRadSpec{T}(; damping_turns = (10, 20, 30), beta = (0.7, 0.9, 1.1), alpha = (0.2, -0.1, 0.05), zeta = (0.01, -0.02, 0.03, -0.04), eta = (0.05, -0.06, 0.07, -0.08), R = (0.01, 0.02, -0.015, 0.005))` without excitation: (x, px, y, py, z, pz) = (3.0, 8.8, 3.0, 27.5, 2.0, 2.0) ulps of scale in Float64 and (2.0, 7.0, 3.0, 27.4, 2.0, 3.0) in Float32, against the declared 8; with excitation on the same maps at most 2.0, and plain (no maps) at most 2.0. The cancellation is the maps' (`z` of scale 1e-3 mixed into `py` of scale 1e-5 and taken out again). The element tracking backend consistency contract never sees it: it runs the kind's registry example, `LumpedRadSpec(damping_turns = (1000, 1000, 500), rng_id = 1)`, which carries no maps and declares the bitwise class. Close by measuring the class on a coupled, dispersive instance and declaring its bound from the measurement (or by changing the arithmetic), with the contract given such an instance. Numbers: API migration stage 3's record. **2026-12-05, owner decision ([record](history/owner_decisions_2026_12_05.md)):** folded into unit J (the Watch row). |

| Plan step 5b's questions for the owner | **answered 2026-12-07 at plan step 6's interview ([handoff](HANDOFF.md), section 8); the work in plan step 6's batch, beside unit J, under its gate** · opened 2026-12-07 by plan step 5b for that interview | Eleven questions plan step 5b raised and did not decide, each with its measurements in the [record](history/leftovers_2026_12_06.md), section 6: (1) the zero graph below the Twiss cap (item (k) of plan step 4's leftovers, withdrawn after the review: the literal rule refuses every dispersion-free map, the unit's exemption refused a valid dispersion-suppressed point and still certified a wrong graph on a dispersion-free one; a rule needs a scale below which a floor is negligible); (2) the cross-turn Green cache's effect on emittance growth (cached `:node` 8.1 % below the slice-pair arm, uncached 19.5 % above; a convergence study; the theory note's node row; the 2026-11-05 node assessment); (3) Float32 beams under an explicit Float64 kick scale, and Float64 spectral planes; (4) the `:lattice` Green's aspect bound; (5) element flags given 0 or 1 (and the snapshot writers that refuse an integer 1, so a `RunArtifact` records no machine digest); (6) a stored `nothing` on a cavity's reference key read as absent (written over a stored value it is refused); (7) the PTC finite-length cavities outside the reference-chain validator and the ramp's cavity checks (review leads R1-4, R1-5, pre-existing); (8) the Gaussian strong beam's four slice-offset keywords; (9) the placement override's route-specific declared-key rule; (10) the PIC contract's `cuda_async = false` under `:node` and `:sequential`; (11) the census's contract-driven block. Also recorded, not asked: the group watch's first run under dash is CI's (review lead R2-3); a contract's audit around its CUDA leg keeps that leg's receipts from a caller's own audit (R2-15, a nit, no caller nests one). **2026-12-07, the owner's answers** (the plan step 6 interview, recorded in [`HANDOFF.md`](HANDOFF.md), section 8): (1) certify the zero graph below the cap, the route's floor reported as the dispersion's stated error, no new acceptance constant; (2) the convergence study runs in plan step 6's batch; (3) the CPU converts the kick scales to the beams' type, as CUDA does, the spectral planes staying in the beams' type; (4) the construction refusal kept, a warning by name beyond the measured aspect 25; (5) element flags given 0 or 1 refused by name at the door; (6) the split kept; (7) a declared plain `gamma0` on a PTC cavity downstream of an accelerating cavity or beside a `ReferenceRamp` refused, as the thin ring cavity is; (8) the four slice-offset keywords strict, their `nothing` keys no longer stored; (9) the declared-key rule unified on the refusing side; (10) `cuda_async = false` accepted and stated in the contract's docstring and receipt; (11) the census block added with its allow-list entry. |

The CI run since the last table (read from the public Actions API on 2026-12-07):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 516 | 47753649398 | `f726c0c` | plan step 5b and the plan step 6 handoff | 2026-12-07T05:04:51Z | 2026-12-07T05:40:33Z | 35 min 42 s | success: six shards and the accounting job; the group watch's first run under dash |

### Two rows closed by plan step 7, thick magnets, the timing survey, the SAD fringe and the owner's answers to plan step 6's questions — closed 2026-12-08

Plan step 7 of the owner's decisions of 2026-12-04/05, carried out under the handoff the owner approved on
2026-12-07 ([record](thick_magnets_sad_fringe_2026_12_07.md)). Closed: the row on thick multipole magnets
paying for the untaken bend arm (owner decision 16: bend or straight decided at compile, a straight magnet's
kernel carrying no bend map, 2.372 to 0.422 ns per quadrupole particle-element on the RTX 4500 Ada, CPU
bitwise on every case and CUDA on every fingerprinted array, one recorded residual in the 81-element case L
kernel; the GPU timing survey of every registered kind; the opt-in SAD-style hard-edge dipole fringe beside
PTC's exact map; the record's sections 2, 3 and 5); and the row of plan step 6's fifteen question groups,
answered at the interview and carried out (the record's sections 2 and 3). Their open questions are the row
"Plan step 7's questions for the owner" in `../todo.md`. The rows as they stood:

| Thick multipole magnets pay about 2 ns per particle-element for the untaken bend arm inside the `nst` loop | **→ plan step 7, owner decision 16 (2026-12-05)** · **open (2026-11-22, measured; `history/bbscl_comparison_2026_11_22.md` section 9.3)** | On the RTX 4500 Ada with 1,048,576 particles a `QuadrupoleSpec` at `nst = 1`, order 2 costs 2.37 ns per particle-element and a `SextupoleSpec` 2.42, while the same Strang step written as `DriftSpec`, `ThinQuadrupoleSpec`, `DriftSpec` costs 0.41 and a lone exact drift 0.18; `nst = 2` adds only 0.36 ns per extra step, so the cost is per element, not per step. Variants of `track_particle(::Symplectic6DMap, ::LatticeMagnet)` swapped in by `@eval` (`validation/bbscl_comparison/eltype/probe_strang.jl`): calling `_lattice_drift` directly in place of `_body_step` inside the loop gives 0.40 ns with bit-identical rms; removing the runtime loop but keeping `_body_step` gives 0.38; so the pairing of the runtime-trip-count loop with the untaken `_lattice_bend` arm of `_body_step` (`src/elements/lattice_magnets.jl`) is the cost: each loop body compiles to 3508 SASS instructions (1505 FP64-class, 60 divisions, 14 trig slow-path calls, 122 convergence barriers) against about 70 for the drift arm. Not occupancy: a 128-register cap (16 warps/SM instead of 8) changed nothing (40.20 vs 40.12 ms/turn on the 16-quadrupole arm). On the 81-element case L line the direct-drift variant runs 0.100 s/turn against 0.167 as written at `nst = 1` and 0.193 against 0.331 at `nst = 4`, order 4 (BBSCL: 0.105), its kernel compiling in 100 s instead of 340. Fix options, an owner choice: decide `b0 == 0` at compile time as `curved` already is (a type parameter, or a straight-multipole `track_particle` method with no bend arm, keeping `bend_model = :exact` for bends), or hoist the branch out of the loop into two loop bodies; then re-run `validation/bbscl_comparison/eltype/run_eltype.sh` and the symplecticity and backend-consistency checks of the matrix. The record's section 9.3 also notes the two other case L costs that are physics choices, not defects: PTC's exact hard-edge dipole fringe (1.9 ns per bend against SAD's polynomial terms) and the split integrator at matched accuracy (the exact quadrupole body of the borrow row). **2026-12-05, owner decision ([record](history/owner_decisions_2026_12_05.md)):** bend or straight decided at compile time; plus a GPU timing survey of every registered kind and an opt-in SAD-style hard-edge dipole fringe beside PTC's exact map. |

| Plan step 6's questions for the owner | **answered 2026-12-07 at plan step 7's interview ([handoff](HANDOFF.md), section 8); the work in plan step 7's batch, beside it, under its gate; (5) and (14) moved to the two rows below** · opened 2026-12-07 by plan step 6 for that interview | Questions plan step 6 raised and did not decide, each with its measurements in the [record](history/rounding_classes_2026_12_07.md), section 6: (1) the Float32 luminosity overflow (pre-existing: on Float32 beams every CUDA route, the CPU slice-aligned PIC and Gaussian-PIC and the CPU spectral transverse fold give NaN or Inf without a word once the scale times the overlap passes 3.4e38; refuse such a scale by name or widen the accumulators); (2) one luminosity type for every solver (the default derived scale sums a Float32 beam's overlap in Float32, 5.0e-7 to 2.9e-6); (3) the soft Gaussian under answer 3; (4) smaller strong-strong items (Float64 luminosity buffers under `field_precision = :single`, Float64 slice-aligned luminosity deposits, a beam-precision field on the PIC contract, the aspect warning on rank 0); (5) kernel rewrites as a later row (the bend faces' px, the face pair at b1 = 0, the Lorentz boost's h0, the chromatic drift's `sqrt(1 - q) - 1`; the faces' bounds now 262144 and 1048576); (6) refuse at compile a curved body turning a quarter turn or more per step; (7) the measured ranges chosen as practical use, and a near-round elliptic beam row; (8) the x4 bound rule at 10000 particles; (9) Float32 in the class verdict; (9b) the RNG seed in the point, `validation/lattice_cells.jl` at 1024 particles, the gate's N = 2000; (10) an a-posteriori dispersion error beside the stated guarantee; (11) `h_error`, the coasting eta's error, a dedicated determination reason; (12) the PTC cavities' strength beside a ramp; (13) a flag on a knob; (14) the default `green_cache_growth = 0.25`, in effect a 1.35x coarser mesh (the study: the cell size is the lever, the converged growth unchanged; no field-structure observable measured); (15) the emittance harness's premise and its first 50-100 turns. **2026-12-07, the owner's answers** (the plan step 7 interview, recorded in [`HANDOFF.md`](HANDOFF.md), section 8): (1), (2), (4a), (4b) the owner's own answer, differing from the session's recommendation (every luminosity in Float64): a solver's type is defined when it is constructed and one type runs through: an explicitly typed solver whose type differs from the beam's is refused by name at task compile, as an element is; the untyped form takes the beam's type at compile, given values converted; kicks, moments and the luminosity are in that type, so Float32 beams give a Float32 luminosity (supersedes the part of plan step 5b's answer 3 that converted an explicit Float64 solver's scales); the Float32 luminosity's overflow is warned once by name at the first non-finite value, tracking continues; (3) the soft Gaussian follows the beams' type; (4c) a beam-precision field on the PIC backend contract; (4d) the aspect warning on rank 0 only; (5) a later row (below); (6) no refusal, NOT JUDGED kept; (7) the half crossing angle measured to 0.05 rad and a near-round elliptic row; (8) the x4 rule kept; (9) Float32 judged, the precision part of the point; (9b) all three; (10), (11) all four (the a-posteriori Kantorovich bound beside the guarantee, `h_error`, the D24 eta's error, a dedicated determination reason); (12) a voltage route for the PTC cavities, then a plain `strength` beside a ramp refused; (13) the 0/1 reading kept; (14) 0.25 kept, the effective cell recorded in the run artifact, the field-structure measurement a later row (below); (15) the harness's header names the early relaxation and a slope from turn 100 is added beside the whole-run slope. |

The CI run since the last table (read from the public Actions API on 2026-12-07):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 517 | 47826525819 | `e3eb90d` | plan step 6 and the plan step 7 handoff | 2026-12-07T13:04:10Z | 2026-12-07T13:47:35Z | 43 min 25 s | success: six shards and the accounting job |

The CI run since the last table (read from the public Actions API on 2026-12-08, at plan step 8's interview):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 518 | 47987848822 | `7def736` | plan step 7 and the plan step 8 handoff | 2026-12-08T04:36:23Z | 2026-12-08T05:16:34Z | 40 min 11 s | success: six shards and the accounting job |


### Seven rows closed by plan step 8, GPU line segments, `measure_execution` and the owner's answers to plan step 7's questions — closed 2026-12-08

Plan step 8 of the owner's decisions of 2026-12-04/05, carried out under the handoff the owner approved with
changes on 2026-12-08 ([record](gpu_segments_2026_12_08.md)). Closed: the rows of owner decision 3 (GPU line
segments and the execution measurement; the large CUDA fused tuple), the row of plan step 7's questions (answered
at the interview and carried out beside it), and four rows the owner placed in the batch or an answer moved into
it (the `_lattice_bend` abort, the rounding-class kernel rewrites, the Green cache's field structure, the
beam-versus-cavity reference check). Their open questions are the rows "Plan step 8's questions for the owner"
and "Rounding triage: few-ulp divergences against design signals" in `../todo.md`. The rows as they stood:

| Plan step 7's questions for the owner | **answered 2026-12-08 at plan step 8's interview and carried out in its batch ([record](gpu_segments_2026_12_08.md), sections 2 and 3); (7)'s SVD margin and (8)'s prepared ramp route moved to their own rows** · **answered 2026-12-08 at plan step 8's interview ([handoff](HANDOFF.md), section 8); the work in plan step 8's batch, beside it, under its gate; (7)'s SVD margin and (8)'s prepared ramp route moved to the two rows below** · opened 2026-12-08 by plan step 7 for that interview | Questions plan step 7 raised and did not decide, each with its measurements in the [record](history/thick_magnets_sad_fringe_2026_12_07.md), section 7: (1) the case L residual: CPU bitwise on every case and CUDA on 344 of 344 fingerprinted arrays, but the 81-element case L kernel moves on CUDA (per particle 12.2 ulps of scale after one turn, 97.5 after 20 at nst 4 order 4, 1.7e-14 relative), equal to `e3eb90d` with the runtime branch restored: accept (pushed so) or keep the runtime test for straight magnets too; (2) a mixed Float32/Float64 beam pair (runs in the promoted type); (3) the CPU spectral solver's internal Float64 workspace on Float32 beams; (4) smaller strong-strong items (refuse-or-convert an unrepresentable value, once per task or per process, comparing two lines' solvers after resolution, R2-13's identical labels); (5) `/pic_mesh_cells` per direction; (6) the late slope's remaining a; (7) the dispersion's smaller items (D24 eta's error field, the triangle-inequality transfer, representation rounding in the old guarantees, the SVD margin); (8) the PTC cavities' voltage keys, the zero-strength exemption, the prepared ramp route for the PTC kinds; (9) a cavity's declared reference (species or energy) against the beam's; (10) the SAD fringe's FINT/HGAP (SAD's soft edge F_B = 12 FINT HGAP), its y^4 factor, a per-key effectiveness baseline; (11) the line rule decided by measurement; (12) the Float32 field-free pole faces; (13) smaller rounding-class items (the RNG-state rule on non-drawing lines, the contract's default beam type, the near-round reach); (14) registry examples at test strengths. **2026-12-08, the owner's answers** (the handoff's section 8): (1) accepted; (2) a mixed pair refused by name; (3) the one-type rule covers the beam-facing quantities only, an internal field workspace recorded and documented as the solver's own numerics; (4) kept as taken, R2-13's refusal names the differing flag; (5) `/pic_mesh_cells` split per direction now; (6) the late slope measured now (longer runs, a window from turn 300); (7) (i) to (iii) accepted, (iv) a later row; (8) the keys kept, any strength beside a ramp refused, zero included, the prepared route a later row; (9) refused by name now; (10) SAD's soft edge F_B = 12 FINT HGAP carried, the y^4 term kept (its derivation open), a per-key baseline; (11) accepted; (12) folded into the kernel-rewrite row, placed in this batch; (13) kept; (14) registry examples physically sensible now. |

| `_lattice_bend`'s direct form aborts a CPU run on an unphysical particle | **closed 2026-12-08 by plan step 8's unit KR (`c70b4cb`; four more unguarded roots with it, and `_frame_change` by fix unit FX-KR, `f6808f3`)** · **→ plan step 8's batch (the owner's placement at its interview, 2026-12-08)** · **open (2026-12-07, found by plan step 7's unit MA; pre-existing on `e3eb90d`)** | `_lattice_bend` (`src/elements/lattice_magnets.jl`) takes a plain `sqrt(w2)` on its direct-form branch, so a particle with `|py| > 1 + pz` there raises a `DomainError` on the CPU (and a kernel exception on CUDA) instead of dying as the drift's and the bend's other guarded sites do (`_ps_or_dead`, the loss design of the 2026-10-18 audit's F-163/F-167). Repro: `Octopus._lattice_bend(0.3, 0.3, 0.5, 0, 0, 0, 1.2, 0, 0)`. Fix: the same dead-particle guard, red then green on both backends; note that the bend's body step is now `e3eb90d`'s verbatim by construction (plan step 7 (a)), so the fix moves the bend kernel and needs the fingerprint harness (`validation/lattice_magnet_fingerprint.jl`) re-run, its move stated. |

| Rounding-class kernel rewrites: the small-quantity forms | **closed 2026-12-08 by plan step 8's unit KR (`c70b4cb`, all four rewrites taken, each judged against 256 bits) and fix unit FX-KR (`f6808f3`, the soft quadrupole fringe's cancellation): every faced magnet within 7.1 ulps of exact** · **→ plan step 8's batch (the owner's placement at its interview, 2026-12-08)** · **open (2026-12-07, owner's answer (5) at plan step 7's interview: a later row, after plan step 7)** | Four rewrites plan step 6 identified and did not take, each moving CPU results by its class's current size: the bend faces' px as `px + b1 x1 sin e`; the face pair skipped at `b1 = 0` (an identity in exact arithmetic); the Lorentz boost's `h0` by unit I's identity; the chromatic strong-beam drift's `sqrt(1 - q) - 1` as `-q / (1 + sqrt(1 - q))`. The faces' bounds after the field-free rows are 262144 up to 0.1 rad and 1048576 up to 0.5 rad. Record: [`history/rounding_classes_2026_12_07.md`](history/rounding_classes_2026_12_07.md), sections 2, 3 and 6 (question 5). Kept out of plan step 7, whose bend/straight split must be bitwise on every existing result; each rewrite re-measures its class at its point and moves its bound by the x4 rule. **2026-12-07/08, plan step 7 ([record](history/thick_magnets_sad_fringe_2026_12_07.md)):** two measurements of the face cancellation join the row: Octopus's angled-face composition (`_rot_xz` then `_wedge`) sits 507 ulps of px's scale from its own 256-bit result at beam amplitudes where BBSCL's holds 1.5 (unit SF, the same under `:exact` and `:sad`), and a field-free magnet's pole faces part CPU from CUDA by 1.46e6 Float32 ulps of scale (unit RC; the Float32 face bound 8388608, no digit guaranteed); the first of the four rewrites (the faces' px as `px + b1 x1 sin e`) is the candidate for both. |

| The cross-turn Green cache: a field-structure observable before any default change | **closed 2026-12-08 by plan step 8's unit ST (`cf3b634`): at the strong-strong example's production point the cached run equals the matched-cell run in the proton tune footprint to 0.05 % of the beam-beam tune shift, no coherent or electron-footprint difference resolved, the luminosity 0.099 % higher; whether a CUDA arm at production N is wanted is an owner question of plan step 8** · **→ plan step 8's batch (the owner's placement at its interview, 2026-12-08)** · **open (2026-12-07, owner's answer (14) at plan step 7's interview; a study)** | Plan step 6's convergence study (unit QC, [record](history/rounding_classes_2026_12_07.md), section 2) found the cache's lever is the cell size (the default `green_cache_growth = 0.25` solves on cells about 1.35x the requested size), the converged emittance growth unchanged and no dynamics penalty, but measured no field-structure observable. The owner kept the default and asked, before any default changes, for a measurement at a production point of an observable the mesh resolves (tune footprint, coherent modes, luminosity), cached against uncached at matched cells. The effective cell size is recorded in the run artifact by plan step 7's batch. |

| GPU line segments and the execution measurement | **closed 2026-12-08 by plan step 8 (`35ede04`, `0cc8e21` and their fix units; [design note](../design/gpu_line_segments.md))** · **open (2026-12-05, owner decision 3; plan step 8; a design note first)** | `segments` on `CUDALaunchConfig`: `:auto` (default; one kernel when the line fits, bit for bit today's route), `MaxSegment(elements = n)` or `MaxSegment(bytes = b)`, `SegmentCuts(...)` (by element name or position, refused by name when a cut does not fit), `SubLines(; level = 1, per_segment = 1)` (a recursive fallback with one warning and the cuts in the receipt). `measure_execution(task; variants, turns, repeats)` for any policy, on copies with a throwaway in-memory artifact, never from `execute!`: compile time, time per turn with spread, allocations, results against the first variant; `best(report; planned_turns)` ranks by compile plus planned turns times per-turn time. Results bitwise identical across splits. Lifts the row "Large CUDA fused tuple exceeds kernel parameter memory". Gate: full, CUDA active. |

| Large CUDA fused tuple exceeds kernel parameter memory | **closed 2026-12-08 by plan step 8's GPU line segments: the 1024-operation stage-0 fixture launches under `segments = :auto` in 3 (Float64) and 2 (Float32) segments, held to the CPU by its test's bound** · **→ plan step 8, owner decision 3 (2026-12-05)** · **observed 2026-12-01; re-measured by API migration stage 7B (2026-12-04, coordinator ruling 53): unchanged, a starting-tree limitation outside the migration's scope, open for the owner** | The API migration stage-0 1024-operation heterogeneous Float32 CUDA timing fixture fails its first execute with a 35.242 KiB kernel argument payload against the device limit of 31.996 KiB (RTX 4500 Ada, sm_89, PTX 9.0); Float64 needs 66.242 KiB against the same limit, and the continuation instrument executes both refusals. Nine smaller Float32 fixtures completed first. The [stage-0 record](history/audit_api_migration_stage0_2026_12_01.md) preserves the failed arm. This point has no starting performance baseline; no runtime change is made during stage 0, and it must not be counted as a passing CUDA timing. The continuation instrument explicitly inventories this refusal and checks coordinates and turn state. Stage 7B's probe (`history/api_migration_stage7_2026_12_03_evidence/cuda_tuple/refusal_probe.jl`, the fixture rebuilt as the stage-0 instrument built it, n = 4097, 1024 operations, the 128-thread launch) on the final tree: Float32 refused at 35.242 KiB and Float64 at 66.242 KiB against the 31.996 KiB limit of sm_89 / PTX 9.0, the stage-0 numbers exactly, `next_turn = 0` and the coordinates unchanged; stage 6's fourth `TurnModulated` field does not reach this fixture (none of its eight kinds is wrapped). **2026-12-05, owner decision ([record](history/owner_decisions_2026_12_05.md)):** lifted by GPU line segments (`segments` on `CUDALaunchConfig`, four forms) with `measure_execution` and `best`: the row "GPU line segments and the execution measurement". |

| Knob-given values and the flexible form: the survivor (3), the beam-versus-cavity reference check | **closed 2026-12-08 by plan step 8's unit CV (`92d10a8`) and fix units FX-CV (`62c5aa2`) and FX-CV2 (`0cc2c44`): a cavity's declared reference held to the executing beam's, species and energy, on every route, under a ramp at each window's first turn** · **→ plan step 8's batch for the beam-versus-cavity reference check (the owner's answer (9) at its interview, 2026-12-08, taken out of plan step 10)** · **→ plan step 10, owner decision 11 (3) (2026-12-05)** · **open (2026-11-27; items (1), (2) and (4) closed by the API cleanup, 2026-12-05, [record](history/api_cleanup_2026_12_05.md); the row as it stood is in the archive)** | (3) The D12 chain gap: no task compares a beam's reference with a cavity's reference (re-measured 2026-11-27: a beam built at 3.5 GeV tracks through a cavity and through a lattice built at 2.5 GeV, accepted silently, tuple and lattice spelling alike; `_validate_reference_chain` compares the cavities with one another, and the ramp's run check compares the knob with its program, not the beam); price: one comparison at `_execute_tracking_window!` between `beam.reference` (when the beam carries one) and the lattice's or the first cavity's reference, refused by name, after the blast-radius grep of every test that tracks a reference-built beam through a cavity of another energy on purpose. **2026-12-05, owner decision ([record](history/owner_decisions_2026_12_05.md)):** re-measured and folded into the turn-modulation redesign (step 10). Since the API cleanup a cavity stores no `beta0`: the comparison reads its `gamma0` or its energy. **2026-12-07/08, plan step 7 (unit SV's survey, reviewer R2's R2-3):** the gap holds for the species as well as the energy: a `ThinAcceleratingCavitySpec` declaring a 1 GeV electron reference (its registry example) tracked a 275 GeV proton beam without a refusal or a warning (and the ring cavities' examples at gamma0 3.2 on the same beam); the comparison owed reads the cavity's declared species and energy against the executing beam's; an owner question at plan step 7's handoff. |

The CI run since the last table (read from the public Actions API on 2026-12-08, at the rounding-triage session's
interview):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 519 | 48123186671 | `c5b581a` | plan step 8 and the rounding-triage handoff | 2026-12-08T17:51:02Z | 2026-12-08T18:41:00Z | 49 min 58 s | success: six shards and the accounting job |

### Two rows closed by the rounding triage (plan step 8b) — closed 2026-12-08

Plan step 8b, the owner's rounding request of 2026-12-08, carried out under the handoff the owner approved that day ([record](rounding_triage_2026_12_08.md)). Closed: the triage row and the row of plan step 8's questions. Opened in `../todo.md`: "The rounding triage's questions for the owner", the weak bend's z, the drift-kick body, the moderate cancellations, the counter RNG's BigFloat recursion, the simplification batch. The rows as they stood:

| Rounding triage: few-ulp divergences against design signals | **closed 2026-12-08 by the rounding triage (plan step 8b, [record](rounding_triage_2026_12_08.md)): the table committed (A 390, B 58, F 2), the backlog classified, the policy note proposed and the `AGENTS.md` wording drafted; its owner questions and design-signal rows opened** · **open (2026-12-08, the owner's request at plan step 8: the next session; plan `result/plan8_2026_12_08/next_session_rounding_plan.md`, summarized here)** | The owner's direction: do not spend effort on few-ulp disagreements, but find the ones that mean a design issue. Judge each result against an exact (high-precision) evaluation and the problem's own conditioning, not against the other backend. Categories: A rounding-order noise (FMA contraction, reduction order, kernel shape, splits): accept under a generic bound; B a cancellation on a well-conditioned problem: rewrite the formula; C sensitive physics: judge observables statistically; D precision or range (a lost digit, overflow): a type rule, a refusal or a wider internal type; E non-determinism (atomics): a tolerance from the measured spread; F a logic difference that does not shrink with precision: a bug. Tests: T1 precision scaling (the Float32/Float64 ratio of a relative difference against 2^29, free from existing class data; plan step 8 found the boosts' Float32 `h0` exactly zero this way); T2 a CPU BigFloat reference; T3 the +-1-ulp input envelope; T4 turn growth; T5 observables against the seed spread. The session (about 6 to 8 h): the inventory of every rounding mechanism and its gate cost; T1 on existing data; a triage script `validation/rounding_triage.jl` over every registered kind; the backlog classified (B, D, F become rows); a short policy note and the proposed `AGENTS.md` wording for the owner; the simplification (A-category per-element classes replaced by one generic bound per precision) for the owner to decide. The backlog plan step 8 collected: the plain radicands of `_patch_map` and `_rot_xz` (the split class's movers and a cross-backend wobble; `_ps_radicand` spells the drift's), the solenoid-and-patch split residual, a bend of tiny angle's z (1e6 ulps from exact in Float64 through the body's `dphi / b0`; in Float32 327 ulps at 1e-5 rad to 8.8e5 at 1e-9, 0.6 um to 1.6 mm per pass; R1-1), the drift-kick body's own cancellation (1778 ulps), widening the boosts' and faces' measured ranges now their cancellations are gone, the exact fringe map's FINT*HGAP edges, the classes' frozen example points (re-measure at the new examples or keep), and the Float32 split of case L running 2.2x faster in four kernels than one (a speed lead, not a rounding one). |

| Plan step 8's questions for the owner | **closed 2026-12-08: (11) and (18) carried out by the rounding triage ([record](rounding_triage_2026_12_08.md), section 2), the rest in their rows** · **answered 2026-12-08 at the rounding-triage session's interview ([handoff](HANDOFF.md), section 8; every recommendation approved); (11) and (18) carried out in that session beside the triage, under its gate; (5) to (7), (10), (13), (15), (16) and (17) moved to the rows below** · **open (2026-12-08; for the next session's interview)** | Questions plan step 8 raised and did not decide, each with its measurements in the [record](history/gpu_segments_2026_12_08.md), section 7 (the rounding ones are in the triage row above). **2026-12-08, the owner's answers:** (1) the segments note's six choices confirmed as taken; (2) the fixture's stated bound accepted; (3) `:auto` never splits a fitting line for speed, that is `measure_execution`'s job; (4) the pre-flight at the plan's build accepted; (5) a failing variant an excluded row, (6) a cross-backend comparison by the rounding policy's generic bound once the policy is approved, (7) a per-turn slope from two turn counts: the row "`measure_execution`'s follow-ups"; (8) kept; (9) enough; (10) a later row, low priority; (11) a strength-route cavity built with `reference = ...` stores its particle, now; (12) kept; (13) the owner's check of the examples' sources, owed; (14) one source, the 1e-9 difference documented; (15) carried under `:sad` only, a later row; (16) a grid scan first, a later row; (17) only before a default change, a conditional row; (18) a note in the solver's documentation, now. |

The CI run since the last table (read from the public Actions API on 2026-12-08, at plan step 9's interview):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 520 | 48180623958 | `4fbd578` | the rounding triage and the handoff of plan step 9 | 2026-12-08T22:50:28Z | 2026-12-08T23:41:15Z | 50 min 47 s | success: six shards and the accounting job |

### The rounding triage's questions, answered — closed 2026-12-08

Answered at plan step 9's interview ([handoff](../HANDOFF.md), section 8): the policy note adopted with its generic
bound (32 x the in-precision envelope across backends, C_A = 64 against the exact result), the `AGENTS.md` wording
declined, the design-signal rows placed in a batch of their own after plan step 9 (9b) and the simplification after
it, the counter RNG's refusal in plan step 9's first session. The row as it stood, with its closing note in the state
cell:

| The rounding triage's questions for the owner | **closed 2026-12-08: answered at plan step 9's interview ([handoff](../HANDOFF.md), section 8), every recommendation taken but (2), which the owner declined (no `AGENTS.md` invariant or routing row: `AGENTS.md` is the entry point); each answer carried by its row** · **open (2026-12-08; for the next session's interview)** | From the [record](rounding_triage_2026_12_08.md), section 7, each with its numbers there and in the [policy note](../design/rounding_policy.md): (1) the note, and its generic bound: CPU-CUDA within 32 x max(envT, 1) (every A point but the strong beam's algorithm class and a patch beyond its measured angle at 100 turns), or 4 x (94.2 % / 98.6 %), or 16 x; each backend within C_A = 64 x max(envX, 1) of the 256-bit result, X_C = 1024; (2) the `AGENTS.md` invariant and routing row of the note's section 8, word for word; (3) the simplification batch, when and with which bound; (4) the triage's quick mode in the gate's CUDA arm (taken, about 2.2 min); (5) case L's accumulation (78 / 154 against 66 / 106 at 3 turns): scale the exact-reference rule with a line's element passes?; (6) the drift-kick body: a composed formula or a regime of its own first; (7) the weak bend's rewrite; (8) the elliptic strong beam's two Faddeeva algorithms: keep the class or one algorithm; (9) the cavities' flat strength-route particle spelling: public, or documented only as the stored form; (10) a bare-`gamma0` strength cavity under `execute!(task, beam)`: warn once or stay silent. |

### The counter RNG's recursion — closed 2026-12-08 (plan step 9's first session)

Closed by unit RN of plan step 9's first session (the owner's placement at that session's interview, `../HANDOFF.md`
section 8); the session's record lands after its gate. The row as it stood, with its closing note in the state cell:

| The counter RNG recurses for BigFloat | **closed 2026-12-08 by plan step 9's first session (`272301e`, unit RN): every counter-RNG draw entry (`octopus_uniform01` for a method code or its spelling, `counter_uniform01`, `splitmix_uniform01` and the normals on them) refuses a floating-point type other than Float32 and Float64 by name (`_refuse_counter_draw_type`, `@generated` so the message is a constant of the device IR), and a counter-RNG Gaussian `Beam` in such a type is refused on the host before its stream is taken; red 45 pass 180 fail 2 error of 227, green 227/227; Float32 and Float64 code and digests byte-identical before and after. A refused draw on a line tracked element by element comes after the upstream elements moved the beam (documented, pinned; a later row)** · **→ plan step 9's first session, a small unit beside the artifact work (the owner's placement, 2026-12-08: a refusal by name, red then green)** · **open (2026-12-08, found by the rounding triage: category F, a crash, not rounding)** | `octopus_uniform01(seed, method::UInt8, ..., ::Type{T})` (`src/math/counter_rng.jl`) for T other than Float32 and Float64 calls `rng_method_code(method)`, which returns the UInt8 unchanged, and so calls itself: a BigFloat beam through any drawing element dies of a StackOverflowError (79984 identical frames; evidence `rng_big.jl`). Remedy: a refusal by name naming the supported types, or a Float64 draw widened, red then green. |

The CI run since the last table (read from the public Actions API on 2026-12-09, at the interview of plan step 9's
part (c)):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 521 | 48232340678 | `362b5f2` | plan step 9's first part, its record and the handoff of part (c) | 2026-12-09T04:57:30Z | 2026-12-09T05:55:55Z | 58 min 25 s | success: six shards and the accounting job |

### Six rows closed by plan step 9's part (c), the machine description's items and four side items — closed 2026-12-09

Plan step 9's part (c), under the handoff the owner approved on 2026-12-09 ([record](machine_description_items_2026_12_09.md)). Closed: the rows below. Opened in `../todo.md`: "Plan step 9 (c)'s questions for the owner", the probe-group refusal on rank 0 alone, the floor plan and runtime objects, the MAD-X translator's missing label, and the items kept deferred by owner decision 13. The rows as they stood, with their closing notes in the state cell:

| The run artifact, the machine description's decided items, and the sidecar lock | **closed 2026-12-09 by plan step 9's part (c) ([record](machine_description_items_2026_12_09.md)): the beam's recipe (`BeamRecipe`, `Beam(recipe, policy)`, `/beam_recipes`), the `template` label, overlay files (`read_overlay`, `parse_overlay`, `MachineOverlay`, `apply_overlay`), the marker removal verb, the collision-owned IP geometry and the JSON export closed with their reasons; the addenda in `design/run_artifact.md` (v), (vi) and `design/machine_description.md` after D18, each with its "as landed" note** · **open for part (c) only (2026-12-08: the addendum, (a) the lock and (b) the artifact choices landed in plan step 9's first session, gate and push in its record; (c), the machine description's items, is the next session's)** · **open (2026-12-05, owner decisions 13, 17, 21; plan step 9)** | The artifact records how the beam was built; class-form specs carry a `template` label in the snapshot; overlay files; a mid-run `save_run_artifact` flushes every producer; `s`, probe provenance and element-name labels. The lock (record section 5.4: SIGTERM runs `atexit` hooks, not `finally` blocks, so a cancelled job leaves its lock): an `atexit` rename of `<path>.lock` to `<path>.lock.cancelled` with the end time and signal, read and cleared by the next writer into its receipt and the ledger; a dead pid on the same host (its start time against reuse) taken over with a warning; a heartbeat about once a minute and the job id, a lock on another host not refreshed for about ten minutes reported as probably stale and removed by hand; readers give the same verdict; audit F-60. To show: the release mid-turn, in a CUDA kernel and in an MPI wait; results bitwise identical and turn time unchanged with the heartbeat. Addendum to `design/run_artifact.md`. Gate: full. **2026-12-08, plan step 9's first session:** the addendum in [`design/run_artifact.md`](design/run_artifact.md) (two blockquotes, each with an "as landed" note); (a) the lock's four layers and F-60 (units LK and FX2: the line with `start`, `boot`, `job`, `heartbeat`, `pidns`; the `atexit` release to `<path>.lock.cancelled`; the takeover of a holder confirmed dead in its own pid namespace under a guard file; the watcher process, its libuv handle unreferenced, none for a save or an MPI rank; one verdict for writers and readers; `lock_event` in the receipt and `/lock_events`); (b) the artifact choices (units AC and FX1). Remaining here: (c) the beam-build record, the `template` label, overlay files, and closing the marker removal verb, the collision-owned IP geometry and the JSON export; the addendum for (c) is that session's first step. |

| The machine description: the items the follow-ups note deferred by decision | **closed 2026-12-09 by plan step 9's part (c) ([record](machine_description_items_2026_12_09.md)): (1) the beam receipt as the beam's recipe, (3) the derivation-provenance key as the `template` label, the overlay files of (5) done; (2) the marker removal verb, the collision-owned IP geometry and the JSON projection closed with their reasons (`design/machine_description.md`, the addendum after D18, (c)); (4) the translators other than MAD-X and the filling patterns kept deferred, carried by the row "Kept deferred by owner decision 13"** · **→ plan step 9, owner decision 13 (2026-12-05)** · **open by decision (2026-11-27; the campaign row closed into the archive that day, this row carries its deferred list; nothing scheduled)** | From [`design/machine_description_followups.md`](design/machine_description_followups.md), "Deferred by decision", each with the trigger that would reopen it: (1) an automatic receipt of the actual live beam in the run artifact (R1: a live beam remains a run object built on a `ReferenceParticle`; the 2026-11-29 owner revision now supports user-selected beam keyword definitions in `Machine.data`, which does not automatically capture tracking state); (2) a removal verb for collision markers (R2: a marker outside a strong-strong task is inert and counted, so nothing needs removing; `with_overrides` cannot drop a placement by design); (3) a derivation-provenance key in the snapshot (R11: the class form derives a spec and keeps no record of its template; the snapshot stores parameters only); (4) the translators to and from the other codes (D17: standalone MAD-X source translation, native Julia output and sampled PTC agreement are implemented, recorded in the latest closure above; translators for the other codes remain deferred); (5) the deliberately-not-now items of D18: filling patterns, interaction-point geometry and collision-owned boosts (a theory note for the tilted geometry first), a JSON projection, overlay files (the per-turn knob ramp on that list became R7 and landed as batch C, 2026-11-27). Includes and split export (R10) were reopened and implemented in the 2026-11-29 composition campaign above. The ramp's own follow-ups and the four survivors of the knob-given values row remain separate below. **2026-12-05, owner decision ([record](owner_decisions_2026_12_05.md)):** do (1), (3) and the overlay files of (5); close (2), the collision-owned IP geometry of (5) (the boost-element design is good enough) and the JSON projection; keep (4) and the filling patterns deferred. |

| Prepare refusals are raised on rank 0 alone under MPI | **closed 2026-12-09 by plan step 9's part (c), unit SM and fix unit FX1 ([record](machine_description_items_2026_12_09.md)): rank 0 decides the prepare and broadcasts its outcome (`_ra_share_prepare_outcome`), every rank raises the same refusal (hand launches at 2 and 3 ranks hung on `362b5f2`, pass now); the torn `/beam_references`, `/lock_events`, `/beam_recipes` and `/pic_mesh_cells` tables (fix unit FX1), the continued loss groups and the luminosity channels (fix unit FX2, review leads R2-1, R2-2, present on `362b5f2`) judged before the ledger row; a consumed `.lock.cancelled` delete warns; the probe-bind refusal remains, the row "A continued file's probe-group refusal is raised on rank 0 alone under MPI"** · **→ plan step 9 (c)'s batch (the owner's answer (2), 2026-12-09)** · **open (2026-12-08, plan step 9's review lead R2-2; a pre-existing hazard, not widened by the batch)** | `prepare_run_artifact!` returns at once on the non-root ranks, so a refusal there (every lock refusal; a label, ledger or loss-layout refusal of a continued file) is raised on rank 0 alone: uncaught it ends the job through the launcher, but a caller that catches it leaves the other ranks waiting in their first collective (`docs/experiences.md`, "A verdict taken on one rank's data is a deadlock in waiting"). Fix: broadcast the prepare's outcome (refused or not, the message) as the reset epoch is broadcast, so every rank raises the same refusal. Related rank-0-only throws found by fix unit FX2: `_ra_write_lock_events!` after the ledger append refuses a torn `/lock_events` cursor and leaves a ledger row behind (`/beam_references` follows the same pattern); the `rm` of a consumed `.lock.cancelled` after the receipt. |

| A refused draw of a beam type the counter RNG cannot draw comes after the first elements moved the beam | **closed 2026-12-09 by plan step 9's part (c), unit AP ([record](machine_description_items_2026_12_09.md)): a derived "draws" property (`_counter_draw_type`) refuses a line holding a drawing element on a beam type the counter RNG cannot draw, by `track!` and by both task kinds' compile-time beam check, before anything tracks, acts or is prepared; on CUDA before the device compile (was an `InvalidIRError`)** · **→ plan step 9 (c)'s batch (the owner's answer (4), 2026-12-09: the turn preflight from a derived "draws" property)** · **open (2026-12-08, plan step 9's review lead R1-5, documented and pinned as it is)** | Since plan step 9 a BigFloat or Float16 beam through a drawing element (the radiation element's excitation, a white- or pink-noise rule) is refused by name, inside the draw. On a task or a bare `track!` whose line is fused (at most `_HOST_FUSION_LIMIT` operations) the beam is unchanged; on a line tracked element by element (longer, or cut by an in-line hook) the refusal comes after the elements before the drawing one moved the beam, with that turn's task-level actions run (`docs/experiences.md`, "A refusal after the first launch is a mutation"); on CUDA the host sees a `KernelException` without the message. Fix: refuse in the turn preflight (`_tracking_turn_plan!`) when the coordinate type is not Float32/Float64 and the plan holds an element that draws, from a derived "draws" property (not the `rng_consumer` metadata, which also marks a damping-only radiation element that tracks fine in BigFloat), with a coverage tripwire; then flip the pins. |

| Arc positions after a compiled runtime object: the aperture and the RF cavity survey | **closed 2026-12-09 by plan step 9's part (c), unit AP ([record](machine_description_items_2026_12_09.md)): `_runtime_arc_length`, bit for bit the spec walk's length for every registered kind, advances every arc walk (aperture, RF survey, reference chain, probes, channels, collision markers, `s_positions`); a thin RF cavity or a recording aperture behind a runtime object with no length refused by name at compile; the probe continued as a task hook drops its earlier `s` and `path`; measured: `ds_turn` 3.0 for 5.0 on the fixture, now the spec line's bit for bit** · **→ plan step 9 (c)'s batch (the owner's answer (3), 2026-12-09: a derived length on the runtime objects that carry one, the walks advancing by it; a runtime object with no length ahead of a position-dependent spec refused by name)** · **open (2026-12-08, found by plan step 9's fix unit FX1)** | No accessor gives a compiled runtime object's length, so the arc walks advance nothing for one. Since plan step 9 the stamped walks (probes, luminosity channels, strong-strong markers) leave every later position unknown instead of wrong; the aperture walk (`/losses` `aperture_s`) and the RF cavity survey (`total`, `ds_turn`) still advance nothing, silently: a compiled drift ahead of an RF cavity spec gives that cavity a wrong slip-corrected kick, with no warning (a NaN there would corrupt the kick). Decide: a derived length on the runtime objects that carry one, or a refusal (or warning) of a runtime object ahead of a position-dependent spec. Also: a probe line-placed in one window and continued as a task hook in the next keeps the earlier `s` and `path` (a task hook and an unknown position both stamp nothing). |

| Strong-strong collision markers: no top-level marker with an artifact crashes; a marker in a kept-whole sub-line is invisible | **closed 2026-12-09 by plan step 9's part (c), unit SM ([record](machine_description_items_2026_12_09.md)): the labels typed (`String[...]`), so a task with no marker writes its artifact; a marker inside an item the cut compiles whole refused by name at construction with a working remedy, the refusal's walk held to the cut's containers by a tripwire** · **→ plan step 9 (c)'s batch (the owner's answer (5), 2026-12-09)** · **open (2026-12-08, found by plan step 9's unit AC; both reproduce on `4fbd578`)** | (1) A `StrongStrongTask` with an artifact and no top-level collision marker dies of `MethodError: prepare_run_artifact!(::RunArtifact, ::Vector{Any}, ...)`: the labels comprehension in `src/tasks/strongstrong/interface.jl` (about line 4403) is untyped when empty. (2) A collision marker inside a sub-line kept whole (`expand = false`) is invisible to the strong-strong cut: one line doing it gives the count-mismatch refusal, both lines doing it give no collision at all, silently. Fix (1) with a typed comprehension and a test; (2) refuse by name a marker the cut cannot see, or let the cut see it. |

### Plan step 9 (c)'s questions, answered — closed 2026-12-09

Answered at plan step 9b's interview ([handoff](../HANDOFF.md), section 8): every recommendation taken. The row as it
stood, with its closing note in the state cell:

| Plan step 9 (c)'s questions for the owner | **closed 2026-12-09: answered at plan step 9b's interview ([handoff](../HANDOFF.md), section 8), every recommendation taken; (2), (6), (7), (10), (13), (14), (15), (17), (18) and (19) confirm what landed; (1) and (16) carried by the heartbeat row; (3) and (5) by their rows; (4), (8), (9), (11) and (12) by the new row "Plan step 9 (c)'s answered code changes"** · **open (2026-12-09; for the next session's interview)** | From the [record](machine_description_items_2026_12_09.md), section 7, each with its numbers there: (1) The heartbeat under MPI: run `profiling/mpi_lock_heartbeat.jl` on Perlmutter (its header gives the `srun` launch; paste its summary back), then decide whether rank 0 starts the watcher under MPI (the `todo.md` row, an owner item). (2) An exception of a type other than `ArgumentError` or `ErrorException` raised by rank 0's prepare (an HDF5 or IO error) reaches the other ranks as an `ErrorException` carrying rank 0's text: acceptable, or should the broadcast's type table grow (unit SM)? (3) The one remaining rank-0-only refusal, a continued file's probe group (`_ra_bind_probe!`, the `todo.md` row): in the next batch (unit SM)? (4) A runtime type defined outside Octopus has no length, and the refusal's second remedy names the internal `Octopus._runtime_arc_length(op::MyOp) = <metres>`: a public, documented extension point, or the remedy "hand the element as its spec" only (unit AP)? (5) The floor plan (`survey`) drops a compiled runtime object: refuse it by name, or a straight step of its length, wrong for a compiled bend (unit AP; the `todo.md` row)? (6) A window that tracks a bare `Phase6DRep` writes an `:adopted` recipe row (chosen to match the swap rule); keep, or no row (unit BR)? (7) A recipe whose coordinate type cannot be spelled back (a type in an unreachable module) refuses the artifact run before the file opens; acceptable, or an unreadable marker in the row (unit BR)? (8) The Gaussian beam's coupling, dispersion and offset maps run on the device for a CUDA beam, so with maps a CUDA beam is not the CPU beam of its seed and stream (the addendum's sentence corrected): move the maps to the host so the two agree bit for bit, as the draw and the normalization already do (unit BR)? (9) A rebuilt beam's `:beam_initialization` receipt cannot be told from the original's: add `rebuilt = true` (a receipt change; unit BR)? (10) The class form refuses an explicit `template = "..."` keyword (the label would name a template the spec was not derived from; the keyword form stores a label as given): keep, or let it replace the label as the class form's other keywords replace their keys (unit TL)? (11) A line may carry a `template` label (accepted through the kind-independent table, no route sets one): keep, or refuse it on lines (unit TL)? (12) The label accepts any non-empty `AbstractString` (the class form stores a `String`): keep, or `String` only (unit TL)? (13) `data[:overlays]` records `read_overlay`'s `source` as the absolute path, so two users' snapshots of one overlay differ in text and digest: keep, or the path as given (unit OV)? (14) An empty `data[:overlays] = []` is refused (no overlay applied means no key): keep (unit OV)? (15) An overlay whose values equal the ones in force is accepted (only one with no knob and no override is refused; the addendum's "changes nothing" corrected, review lead R1-2): keep, or refuse an overlay that changes nothing at all (unit OV)? (16) The lock's heartbeat period is a whole number of seconds (the lock line's field is an integer): allow sub-second periods, a change of the line's format (fix unit FX1)? (17) The `/pic_mesh_cells` prepare check judges every continued window, also one with no PIC solver that will write no row: keep, or only a window with a PIC solver (fix unit FX1)? (18) The prepare's channel check reads each channel's blessed `turns` prefix the commit reads again (17.8 ms per window at 1e6 rows): accept, or hand the verdict to the commit (fix unit FX2)? (19) The loss judge requires `aperture_counts` also on the per-loss-rows layout: keep strict, or relax to the writer's branch (fix unit FX2)? |

The CI run since the last table (read from the public Actions API on 2026-12-10, at plan step 9b's session; the job log
and the artifacts need a token, the check-run annotations do not):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 522 | 48464130550 | `76e8c4a` | plan step 9's part (c), its record and the handoff of plan step 9b | 2026-12-10T03:24:35Z | 2026-12-10T05:35:23Z | 2 h 10 min 48 s | **failure**: shard 1's `mpi.jl` hung in "The multi-process seam runs under an MPI launcher" and was stopped by the driver for silence after 126.8 min (`hung (signal 15)`), its six later testsets unrun (units 22 to 27); shards 2 to 6 green (26 to 50 min); the join red with those 7 violations; no core written. On CI `mpi.jl` took 37.2 min (run 520) and 46.5 min (run 521). The `todo.md` row "CI run 522: the MPI seam hung on the runner" carries it |

### Three rows closed by plan step 9b, the design-signal batch and CI run 522's fix — closed 2026-12-10

Plan step 9b, under the handoff the owner approved on 2026-12-09 ([record](design_signals_2026_12_10.md)). Closed: the rows below. Opened in `../todo.md`: "The designs formed at compile: plan step 9b's GPU cost and the drift-kick body's order-4 remainder", "An order-4 drift-kick body of large steps kills the beam where the `:exact` model keeps it", "Small observations of plan step 9b". The rows as they stood, with their closing notes in the state cell:

| The weak bend's z: `dphi / b0` far from exact on both backends | **closed 2026-12-10 by plan step 9b, unit WB ([record](design_signals_2026_12_10.md)): `_lattice_bend`'s path-length excess formed from the in-plane chord (the arc is the chord times (theta/2)/sin(theta/2), theta = b0 Delta), so b0 enters only through theta; z from the 256-bit result 282 / 149 -> 2.1 / 1.47 at 1e-5 rad, 45817 / 14595 -> 1.39 / 0.54 at 1e-7, 2.69e6 / 8.06e5 -> 1.48 / 0.50 at 1e-9 (Float64 / Float32), CPU and CUDA bitwise in z: B -> A; the Float32 class violation at 1e-5 rad gone; the same 1/b0 loss found and fixed in every straight magnet with a dipole component (`quad_b0_nst4_o4` z 999 -> 6.3); regime rows at weak angles and for the straight magnets (review lead R1-3); cost in the row "The designs formed at compile"** · **→ plan step 9b, the design-signal batch (the owner's placement and answer (7), 2026-12-08: rewrite it)** · **open (2026-12-08, the rounding triage: category B, a design fix; its Float32 class violated at its point)** | A sector bend's z through the body's `dphi / b0` (`src/elements/lattice_magnets.jl`) is 282 / 149 ulps of scale from the 256-bit result at 1e-5 rad (Float64 / Float32), 45817 / 14595 at 1e-7, 2.69e6 / 8.06e5 at 1e-9, with and without pole faces; CPU and CUDA are equally far (CPU-CUDA 1 to 3 ulps), so no backend comparison sees it, and the Float32 class (curved body, 128) is violated at its point at 1e-5 rad (147). Remedy: form the departure over b0 from small quantities in the weak-field regime, judged against 256 bits, the class re-measured with rows at weak angles. [Record](rounding_triage_2026_12_08.md), section 2; evidence `class_violation.jl`, the triage table. |

| The drift-kick body: px far from exact, its class violated at its point | **closed 2026-12-10 by plan step 9b, unit DK and fix unit FXR ([record](design_signals_2026_12_10.md)) for integrator order 2 and for order 4 without a gradient at small turns per step: the body carried as departures from the step's design (`BEND = :drift_kick`, `_dk_design`), the triage's instance B -> A (px 2440 -> 5.1, x 556 -> 6.7 ulps of scale from the 256-bit result, one pass; 3 turns CPU / CUDA / CPU-CUDA 2854 / 2997 / 607 -> 11.9 / 11.2 / 9 in Float64), its class of 128 held by eight regime rows; a parameter derivative through the route reads the primal (`_primal`, review lead R1-1); the remainder under the order-4 integrator with a normal gradient or a pure dipole turning more than 0.07 rad per body step (B, up to 4980 ulps CPU-CUDA; a measured regime of its own, bound 32768; skew, sextupole and higher content at order 4 NOT JUDGED; review leads R1-2, R2-1, R2-5) carried by the row "The designs formed at compile"** · **→ plan step 9b, the design-signal batch (the owner's answer (6), 2026-12-08: the body rewritten from small quantities, composing the drift's rotation with the kick's design term as `_composed_px` did for the faces, then pinned by a measured drift-kick regime row)** · **open (2026-12-08, the rounding triage: category B, a design fix)** | Under `bend_model = :drift_kick` the body's px is 2997 / 3131 ulps of scale from the 256-bit result (the same bend under `:exact` 2.3): the curved drift turns px by `sin(hL/nst)`, about 0.025, and the kick takes it back to order 1e-4, so px is rounded at eps(0.025) (`dk_probe.jl`: 2320 without faces, 1450 at nst 1). Its class is violated at the point: CPU-CUDA px 607 / 788 against the faces regime's 128, 530 / 630 without faces against the curved body's 128 (`class_violation.jl`); no regime row ever ran the model. Remedy: compose the drift's rotation with the kick's design term as one small quantity (as `_composed_px` did for the faces), or a drift-kick regime with its own measured row and bound. |

| CI run 522: the MPI seam hung on the runner | **closed 2026-12-10 by plan step 9b, unit FXCI ([record](design_signals_2026_12_10.md), section 2.3): every watchdog (seven sites, the PIC multi-process contract's leg included) goes through `Octopus._wait_or_kill` (SIGKILL to the launcher's whole tree past the bound, a bounded wait for the output copy), a parser tripwire in `core.jl` forbids a `Timer` that kills with SIGTERM; the seam's launches run side by side only as far as their ranks' threads fit the CPUs the process may use (`_available_cpus()`): pinned to two cores and SMT every launch 332 to 533 s (30 % of its bound; 1662 to 1750 s, 97 %, on `76e8c4a`); the post-SIGTERM mechanism on the runner inferred, not reproduced (the job log needs a token)** · **open (2026-12-10, found at plan step 9b's session: the first CI run of plan step 9's part (c); being diagnosed in that session)** | CI run 522 on `76e8c4a` (the ledger archive's CI table): shard 1's `mpi.jl` went silent inside "The multi-process seam runs under an MPI launcher" and the parallel driver stopped it after 126.8 min, its later MPI testsets unrun; run 521 on `362b5f2` green (`mpi.jl` 46.5 min on the runner). The seam starts six launches side by side (1 + 2 + 4 + 3 + 2 + 3 = 15 ranks, two threads each) on a 4-vCPU runner, each bounded by a 1800 s `Timer` that sends `kill(proc)` (SIGTERM) to the launcher; plan step 9's part (c) added work to the child (the beams' recipes rebuilt on every rank, the prepare decided once and broadcast). Questions: does a launch exceed 1800 s or deadlock on four cores, and does the watchdog's SIGTERM bound it (`../experiences.md`, "Julia's first SIGTERM is a graceful exit that can stall")? Local gates ran the seam in 17 min on 128 cores. |

The CI run since the last table (read from the public Actions API on 2026-12-10, at the session of the designs
formed at compile; the minutes per file from the join's "Suite minutes per file" notice, a check-run annotation):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 523 | 48567858314 | `53aa7dc` | plan step 9b (the design-signal batch and CI run 522's fix), its record and the handoff of the designs formed at compile | 2026-12-10T14:26:46Z | 2026-12-10T15:17:29Z | 50 min 43 s | success: six shards and the accounting job; the first run with unit FXCI's bounded waits and the MPI seam's launches one at a time on the runner's four CPUs: shard 1's `mpi.jl` 46.7 min (46.5 in run 521), no launch at its bound |

### Two rows closed by plan step 9d, the designs formed at compile — closed 2026-12-10

Plan step 9d, under the handoff the owner approved on 2026-12-10 ([record](designs_at_compile_2026_12_10.md)). Closed: the rows below (the owner's answers 1 and 2 at the interview). Opened in `../todo.md`: "The large-step warning's trigger is the rounding class's design term, not a survival criterion", "The faces' dipole when b0 and a kick dipole are both set", "The `:exact` curved body's class off the curvature with a gradient, and the class point of strong long magnets", "A Float32 lattice built through the precision helper is one kept-whole composite the CUDA planner refuses", "A fresh design formation and a drift-kick dual's partials cost more than before plan step 9d", "Small observations of plan step 9d". Marked: the plan of record (step 9d done), "Small observations of plan step 9b" (item (2) closed), the simplification row (the regimes re-measured). The rows as they stood, with their closing notes in the state cell:

| The designs formed at compile: plan step 9b's GPU cost and the drift-kick body's order-4 remainder | **closed 2026-12-10 by plan step 9d ([record](designs_at_compile_2026_12_10.md)): unit SD stores the bends' designs on `LatticeMagnet` (a last field `design`, `Nothing` where `BEND` is false), formed at compile in 256 bits and rounded once (CUDA per turn x0.48 to x0.92, the drift-kick Float64 kernel 255 registers with spills -> 202 without; every magnet without a bend body bitwise); unit O4 gives the drift-kick body a design taking the full kick (divided-difference kicks, z as a departure: one pass within 67 ulps of scale of the 256-bit result from 853; the ring's turn on CUDA 29.1 / 1.02 ms F64 / F32 against 29.2 / 1.16 before plan step 9b, registers 170 / 107; the order-4 bound 32768 -> 8192, its floor measured: no kernel holding the state in the precision reaches 128 at the point's third turn); fix unit FX2 memoizes the formation (a recompile back within 7 % of 53aa7dc); fix unit FX1 an order-2 regime, survival and mismatch edges. Stored on the bends only, as the owner decided** · **decided 2026-12-10 (the owner's answer 1 at plan step 9d's interview, [handoff](HANDOFF.md) section 8): the designs formed at compile and stored on the bends only, every `LatticeMagnet` whose `BEND` is `true` or `:drift_kick` (any dipole field, a straight-frame magnet with a b0 included), in a field whose type is `Nothing` where `BEND` is `false`; before the simplification; carried out by plan step 9d** · **open, owner decision (2026-12-10, plan step 9b: units DK and WB, review lead R1-7, fix unit FXR on lead R1-2)** | The two rewrites form their designs per particle per element (the drift-kick body's design stations, theta_end and X_end, about 40 transcendental calls at order 4; the bend's design-orbit chord, exit and departure angle). Per body step on the CPU x1.5 to x2; per turn of a whole lattice (the review, ABAB pairs, [record](history/design_signals_2026_12_10.md), section 5): CPU (Float64, 4 threads) the `:exact` DBA ring x1.06, the drift-kick ring x1.34, the ESR as translated (747 drift-kick bodies) x1.14; CUDA (1e6 particles) the `:exact` DBA ring x1.14 / x1.71 (Float64 / Float32), the drift-kick ring x1.50 / x3.11, the MAD-X-translated cell x1.26 / x2.33, because a fused kernel's registers are its heaviest member's (drift-kick Float64 162 -> 255, the hardware's maximum, with spills; Float32 111 -> 133; `:exact` Float32 78 -> 89). The same move would cure the drift-kick body's remainder under the Forest-Ruth integrator (category B: 3 turns px 474 / 413 ulps of scale from the 256-bit result at angle 0.1, k1 1, nst 3; up to 3760 at angle 1.2, k1 3, nst 6; CPU-CUDA up to 4980.5 / 5411.5 over a grid of 118 instances; its class a regime of its own for the dipole and a normal gradient, `_DK_ORDER4_BOUND` 32768, edges `_ROUNDING_EDGE_DK_DESIGN_TERM` 0.25, `_ROUNDING_EDGE_DK_STEP_FOCUSING` 1, `_ROUNDING_EDGE_BEND_PASS` 1.2, UNMEASURED beyond; a pure dipole up to `_ROUNDING_EDGE_DK_DIPOLE_TURN` 0.07 rad per body step keeps the curved body's 128; skew, sextupole and higher content at order 4 NOT JUDGED, `_ROUNDING_EDGE_DK_EXTRA_CONTENT`): the design formed at compile in extended precision and stored, the departure's kick a divided difference, would let its bound return to the curved body's 128. The price: fields on the bends' `LatticeMagnet` (or a field whose type is `Nothing` on every other magnet), the kernel-argument budget of the open fused-tuple CUDA item. Decide: keep the per-particle designs, store them, or store them only for the bends. |

| An order-4 drift-kick body of large steps kills the beam where the `:exact` model keeps it | **closed 2026-12-10 by plan step 9d ([record](designs_at_compile_2026_12_10.md)), the owner's answer 2: `_warn_dk_large_step` warns at compile (never refuses) on a curved order-4 magnet whose kick carries a dipole and whose design term q = `abs(g) * abs(h - b0) * (L/nst)^3` exceeds 0.25, naming the smallest nst that brings q inside; the review showed q is the class's measure, not a survival criterion (row "The large-step warning's trigger is the rounding class's design term, not a survival criterion")** · **decided 2026-12-10 (the owner's answer 2 at plan step 9d's interview, [handoff](HANDOFF.md) section 8): warn at compile beyond 0.25 rad per body step, naming the element and an `nst` that brings it inside; never refuse; carried out by plan step 9d** · **open, owner decision (2026-12-10, found by plan step 9b's fix unit FXR; pre-existing)** | At 0.8 rad or more in one step (a pure dipole, angle 0.8 / 0.9 / 1.0, nst 1, `integrator_order = 4`, `bend_model = :drift_kick`) every particle of the class point's beam dies on the first pass, the on-axis particle included, on the plain body of `76e8c4a` exactly as on the composed one; with a gradient earlier (angle 1.2, nst 2, k1 0.3 / 1.0; angle 0.6, nst 1, k1 0.3: the on-axis particle leaves at px 0.13 to 0.51 after one pass, the beam dead within three turns), while `:exact` keeps the beam. The integrator is far from converged there; the loss is reported only by the generic "particles were lost with no aperture responsible". A MAD-X translation at PTC method 4 with a coarse nst lands there. Decide: refuse or warn at compile beyond a step size (the class's design-term edge, 0.25 rad per step), or document. Evidence: [record](history/design_signals_2026_12_10.md), section 2.4. |

The CI run since the last table (read from the public Actions API on 2026-12-11, at the session of the simplification
batch's design note; the minutes per file from the join's "Suite minutes per file" notice, a check-run annotation):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 524 | 48718885255 | `634d7d3` | plan step 9d (the designs formed at compile), its record, the heartbeat race's fix and the handoff of the simplification batch | 2026-12-11T05:12:13Z | 2026-12-11T06:17:34Z | 65 min 21 s | success: six shards and the accounting job; shard 1's `mpi.jl` 61.3 min against 46.7 in run 523 while every other file was flat or faster (`elements_tracking.jl` 17.7 against 22.9, `lattice_machine.jl` 15.7 against 21.2): an observation in the row "Small observations of plan step 9d", item (6) |

### A row closed by the owner's answers at the simplification note's interview — closed 2026-12-11

| item | state | notes |
|---|---|---|
| A fresh design formation and a drift-kick dual's partials cost more than before plan step 9d | **closed 2026-12-11, accepted (the owner's answer 4 at the simplification note's interview, [record](simplification_note_2026_12_11.md)): the cost is paid once per distinct value at compile, the memo keeps every repeated compile within 7 % of the base; documented with its numbers here and in the record; double-double arithmetic not pursued** · **open (2026-12-10, fix unit FX2's residual)** | The memo brings every repeated compile within 7 % of 53aa7dc (a 192-element arc recompile 5.2 / 5.3 ms against 4.8; the R1 cell's gradient 0.13 ms), but a formation at a value never compiled costs 2.5 to 15 times the base's compile (an order-4 exact bend 160 us against 36; a drift-kick body with k1, k2 416 us against 40; curved_order 12 707 us against 27), a drift-kick dual's partials 0.2 to 1.5 ms a bend (a 128-bit BigFloat dual: a Float64 dual reads the angle partial 1.4e-13 of the largest), a complex step at a fresh value 1.8 to 2.9 ms; the memo's FIFO bound has a working-set cliff past 4096 distinct keys (lead R2-12). Recovering them needs double-double arithmetic or an error-free form of the drift-kick design. [record](designs_at_compile_2026_12_10.md). |

The CI run since the last table (read from the public Actions API on 2026-12-11, at the interview of the
simplification batch's first session; the minutes per file from the join's "Suite minutes per file" notice, a check-run
annotation):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 525 | 48757552270 | `6cfd0f3` | the simplification batch's design note, its evidence, the session's record and the handoff of the batch's first session (no file under `src/` or `test/` changed since run 524's `634d7d3`) | 2026-12-11T09:48:16Z | 2026-12-11T10:37:33Z | 49 min 17 s | success: six shards (30 to 49 min) and the accounting job; `mpi.jl` 45.5 min against 61.3 in run 524 and 46.7 in run 523, on the same `src/` as run 524: run 524's 61.3 was the runner, not the designs formed at compile, and the row "Small observations of plan step 9d" closes its item (6) on this reading (`elements_tracking.jl` 20.8, `lattice_machine.jl` 18.8, `examples_validation.jl` 22.9) |

### Rows closed by the rounding simplification batch's first session — closed 2026-12-11

| item | state | notes |
|---|---|---|
| The faces' dipole when b0 and a kick dipole are both set | **closed 2026-12-11 by the rounding simplification batch's first session, unit UF (`67b1a4d`; [record](simplification_batch_s1_2026_12_11.md), evidence `simplification_batch_s1_2026_12_11_evidence/UF/`): `_bend_strength(b0, kn) = b0 + kn[1]` (`b0` where the magnet has no kn), PTC's total `BN(1)` read in both copies on this host (MAD-X 5.03.06 `libs/ptc/src`, Bmad `forest/code`: `Sn_mad_like.f90:1626` / :1716; the faces through `NEWFACER`, not `FACER` as the note cited, `FRINGE_dipoleR`, `wedger`, `EDGER`); the `:exact` and `:drift_kick` twins agree to their integration (9.8e-13 dipole only, 4.5e-11 with a gradient, from 2.0e-6), a dual b0 of value 0 reads the Float64 element to 1.1e-17 (from 4.81e-6); at a total of zero the face pair is the identity and left out, as in the drift-kick twin; red first 31 of 49 on `94781b4`, green 49 of 49; no existing pin or digest moved, the fingerprint gained four cases (8 arrays differ from the base by design, 352 bitwise); two observations opened in "Small observations of the simplification batch's first session"** · **decided 2026-12-11 (the owner's answer 2 at the simplification note's interview, [record](simplification_note_2026_12_11.md)): the faces and the dipole fringe read b0 + kn[1] (PTC's total `bn(1)`), confirmed against PTC's source before it lands, the `:exact` and `:drift_kick` twins then equal; carried out by the simplification batch** · **open, owner question (2026-12-10, plan step 9d's review lead R1-3; pre-existing)** | `_bend_strength(b0, kn) = b0 != 0 ? b0 : kn[1]` gives the pole faces and the dipole fringe `b0` alone once b0 != 0, so a magnet with both (b0 0.08, kn[1] 0.02, h 0.1, faces 0.05) differs between `bend_model = :exact` and `:drift_kick` by a whole face kick (px -2.0e-6 against 1.8e-13), contrary to its docstring ("the faces must see the same field either way"), and a dual b0 of value 0 (which compiles to the bend) reads a value 4.8e-6 (x) from the Float64 element's where faces see a kick dipole. MAD-X translations are unaffected (`:drift_kick` folds b0 into kn[1]). Decide the convention (PTC's total `bn(1)`, `b0 + kn[1]`, is the likely reference, unconfirmed); then the faces' and fringe's field from it, with the `:exact` / `:drift_kick` twins equal. [record](designs_at_compile_2026_12_10.md). |
| The large-step warning's trigger is the rounding class's design term, not a survival criterion | **closed 2026-12-11 by the rounding simplification batch's first session, unit U6 (`5202a71`; [record](simplification_batch_s1_2026_12_11.md), evidence `simplification_batch_s1_2026_12_11_evidence/U6/`): `_warn_dk_large_step` fires on C3o, a probe at (1e-4, 0, 1e-4, 0, 0, 0) tracked through the compiled magnet pass after pass and lost (non-finite, or |x| or |y| beyond 1 m) within 30 passes while the `:exact` twin (b0 + K0 in the exact map, no kick dipole) keeps it at least twice as long; scope unchanged (order 4, a curved magnet whose kick carries a dipole); the remedy the smallest nst at which C3o is silent, up to 64; a dual, complex-step, BigFloat or Float32 element judged on the Float64 magnet of its primal values; verdicts memoized per distinct magnet (`_DK_SURVIVAL_MEMO`), the judging magnets' designs in a private memo. Measured on grids it was not tuned on (FX1's two order-4 grids, 7722 instances): silent losses 49 of 189 -> 2 (two K0 = 1.01 h magnets losing off-momentum particles from pass 37 and 95), false alarms 10 of 1004 -> 0; the ESR's 747 bodies silent; R1-1's three silent losses warn, its two survivors silent, the remedy for 1.2 rad in one step nst 3 (the DBA ring at 1.2 rad per bend and nst 2, lost from turn 2 with q silent, lives at nst 3); one lattice-level false alarm (the DBA ring at 0.6 rad per bend, nst 1: the beam lives, the optics move); cost: a fresh warned compile 430 to 520 us against 140 to 220, a memo hit unchanged, a knob scan 0.90 to 1.14 ms per step against 0.81 to 0.87; order 2 measured in the row "The order-2 drift-kick body's silent losses ..."** · **decided 2026-12-11 (the owner's answer 1 at the simplification note's interview, [record](simplification_note_2026_12_11.md)): a survival criterion with its grid replaces q, judged against the `:exact` twin; designed in the simplification batch's note, carried out by the batch** · **open, owner question (2026-12-10, plan step 9d's review leads R1-1 and R2-11)** | The warning the owner decided (answer 2 at plan step 9d's interview) fires on the drift-kick body's design-term edge, q = `abs(g) * abs(h - b0) * (L/nst)^3` > 0.25, the edge of its rounding class's measured range. Review lead R1-1 (280 bends, one element repeated 100 passes, the `:exact` twin as control): q misses losses where the kick's gradient on the design vanishes (angle 1.0, k1 -1, nst 1: q = 0, lost at pass 3) and inside the edge (0.6 rad in one step, q 0.216: pass 8; 1.2 rad in nst 2: pass 4), fires on beams that live 1000 passes (0.8 rad, k1 -0.3, q 0.272), and the nst it names brings q inside but not always the beam (1.2 rad in one step names 2: lost at pass 4). On the reviewer's grid of 216 split and mismatched magnets (`warnsplit.jl`): 49 warned, 10 silent while lost at 3 passes (the twin alive), 1 warned while alive. Inside the edge the integrator's truncation can be large (0.6 rad in one step: px 0.045 after one pass against 3e-5 under `:exact`), the model's own as in PTC's drift-kick integration. Caution: one element repeated many passes is its own optics (an `:exact` bend with a gradient is lost there too, R2's `warnexact.jl`), so a survival criterion is judged against the `:exact` twin. Decide: keep q (documented as the class's edge), or a survival criterion (e.g. the integrator's design-orbit departure per step from the stored full-kick design, `P_end` and `X_end`, against the exact map's), with its grid. [record](designs_at_compile_2026_12_10.md), section 7. |

The CI run since the last table (read from the public Actions API on 2026-12-11, at the interview of the
simplification batch's second session; the minutes per file from the join's "Suite minutes per file" notice, a
check-run annotation):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 526 | 48874975554 | `448dc3a` | the simplification batch's first session: units UF (the faces' b0 + kn[1]), U0 (the census), U6 (the warning's survival criterion C3o) and U2 (the 256-bit routes in `src/`), the record and the handoff of the second session | 2026-12-11T21:02:04Z | 2026-12-11T21:54:34Z | 52 min 30 s | success: six shards (31 to 52 min) and the accounting job; `elements_tracking.jl` 22.5 min against 20.8 in run 525 (U2's tripwire, about 4.5 min locally, added 1.7 on the runner), `mpi.jl` 48.9 (shard 1, the longest job), `lattice_machine.jl` 24.4 against 18.8 and `examples_validation.jl` 16.9 against 22.9, suite files the session did not edit, moving both ways by more than that: runner variance of that size |

### A row split by the owner's answers at the simplification batch's second session — closed 2026-12-11

| item | state | notes |
|---|---|---|
| The census's B regimes beyond the note's list | **closed 2026-12-11, split into three rows by the owner's answer 3 at the interview of the simplification batch's second session ([handoff](../HANDOFF.md) section 8): "A drift-kick or `:exact` body of many steps moves away from exact with its step count", "A misaligned curved element's frame change rounds beyond the exact bound", "The patch with offsets and angles reads beyond the exact bound at one turn", each a `DeclaredClass` of unit U1 with its own row, a rewrite later** · **open (2026-12-11, the batch's census, unit U0; for unit U1's declarations and the rows they carry, next session)** | Instances no regime row reached before, B in the adopted metric (each arm beyond C_A(P) max(envX, 1) with envX small; `history/simplification_batch_s1_2026_12_11_evidence/U0/out/declared.out`, `c1_supp_perarm.out`, `c1_supp2_perarm.out`): (1) **a body of many steps**: the drift-kick body with K0 = h at nst 64 (order 2 1.1 / 2.42 times the bound, Float64 / Float32; order 4 2.06 / 3.66, and 1.72 in Float32 at nst 32), the distance roughly linear in nst (Float64 order 4: 25, 53, 62, 174 ulps at nst 8, 16, 32, 64), G failing in Float32 (1.1 to 1.33 times 32 max(envT, 1) on x); the `:exact` body with b0 and a kick dipole at nst 64 3.4 to 9.5 times, the plain `:exact` body at nst 64 A (0.05); FX1's grids stop at nst 8, so no edge exists; (2) **any misalignment of a curved element**: an offset of 1e-4 alone 1.67 to 2.17 (Float64) and 15 to 18 (Float32, px 1024 to 2042 ulps, T1 about 9: a Float32-specific term) times, a roll of 0.01 alone 7.6 to 12.8 and 5.9 to 6.7 times; a misaligned straight quadrupole A (0.14); (3) **the patch with offsets and angles** (the triage's backlog row) 2.64 / 2.67 times at one turn (y about 170 ulps), A at 2 and 3. Each becomes a declared class with its own row, or a rewrite; the census proposes rows at nst 32 and 64, a bend with an offset only and one with a roll only, pitch 1e-4 and 2e-4, translations 1e-3 and 3e-3. |

### Rows closed by the simplification batch's second session — closed 2026-12-11

| item | state | notes |
|---|---|---|
| The order-2 drift-kick body's silent losses: the large-step warning's scope | **closed 2026-12-11 by the simplification batch's second session, unit U7 (`f6465de`; evidence `simplification_batch_s2_2026_12_11_evidence/U7/`, its report `reports/U7_report.md`): `_warn_dk_large_step` judges orders 2 and 4 with C3o unchanged (30 passes, margin 2, amplitude 1e-4), the remedy nst searched at the magnet's own order, the message naming `integrator_order`; the memo's key (the Float64 magnet, whose type carries the order) keeps an order-2 and an order-4 magnet apart. Measured at order 2 on the base, with the implementation's own verdict matching the harness's C3o on all 19318 instances: silent losses FX1a 1 of 49, FX1b 4 of 54, the new independent grids IG2a 1 of 95 and IG2b 22 of 60 (every IG2b miss a rectangular bend, lost after the 30-pass window), false alarms 0 on every grid; the row's eight losses at or below 0.25 rad per step: seven warned (remedies nst 5 to 13), the eighth (1.4 rad, nst 8, k1 -3) keeps the probe and loses only beam particles, C3o's documented miss. No pin moved; the ESR (747 bodies), the HSR, the fingerprint, the triage and the instance table's order-2 rows print no warning. Cost: a fresh compile 189 to 225 us against 92 to 132, a warned compile with its remedy search 3.0 to 3.4 ms against 0.25, a memo hit, a cold ESR line and a knob scan unchanged within the rounds' spread. Its findings opened rows "A single-magnet survival check cannot see the drift-kick step moving a ring's optics" and "The large-step warning's `:exact` twin keeps the probe on orbits far off axis"** · **decided 2026-12-11 (the owner's answer 2 at the interview of the simplification batch's second session, [handoff](../HANDOFF.md) section 8): the warning widened to order 2 with the same criterion C3o, its false alarms and cost measured at order 2 first; unit U7 of the second session** · **open (2026-12-11, the batch's first session, unit U6; the owner's question 5 kept the warning at order 4 and asked for a row if order 2 had silent losses)** | On FX1's two order-2 grids (7722 instances; `history/simplification_batch_s1_2026_12_11_evidence/U6/out/sw_list.out`) 103 drift-kick bodies lose the probe or the class point's beam within 100 passes while the `:exact` twin keeps both, with no warning (the warning is order 4 only): 28 at or below 1 rad per pass, 75 beyond; 8 at or below 0.25 rad per step (K0 = 1.001 h, k1 -2 to -3, nst 4 to 8, 0.8 to 1.4 rad per pass, lost at passes 5 to 13). C3o as landed at order 4 would catch 98 of the 103. Decide: widen the warning to order 2, or document. |
| The Float32 order-4 integrator's Forest-Ruth coefficients are rounded in the kernel, not in the 256-bit reference | **closed 2026-12-12 by the simplification batch's second session, unit U5 (`2dc6118`; evidence `simplification_batch_s2_2026_12_11_evidence/U5/`, its report `reports/U5_report.md`): `_forest_ruth_coefficients(T)`, the one source every order-4 kernel and design reads, forms d1 = T(_FR_D1), k1 = T(_FR_K1), d2 = 1/2 - d1 and k2 = 1 - 2 k1, each exact (asserted in Float16, Float32, Float64, BigFloat at 256 and 1024 bits), with a source tripwire allowing no other conversion; the need k on case L in Float32 at 1 / 3 / 10 / 20 turns falls from 6.4 / 14 / 25.7 / 24.9 to 3.8 / 4.27 / 5.49 / 4.59 (32 cells, nst 1) and from 5.66 / 14.5 / 18.5 / 31 to 3.63 / 5.39 / 5.48 / 5.87 (32 cells, nst 4), d1's own rounding all that remains; Float64 not bitwise unchanged (`_FR_D2` is one ulp from 0.5 - `_FR_D1`, so the Float64 order-4 results with multipole content move at roundoff); the fingerprint's 88 moved arrays of 360 re-recorded (44 cases, CPU and CUDA alike; largest 76 ulps of scale in Float32, 312 in Float64 on `sbend_dk_nst4_o4` through its design); every 256-bit pin within its bound. The drift-kick design walks the working type's consistent set in 256 bits, not the element's rounded set (3 to 5 times worse on the Float32 pins: the design is O(angle) where the beam is O(1e-4))** · **decided 2026-12-11 (the owner's answer 1 at the interview of the simplification batch's second session, [handoff](../HANDOFF.md) section 8): the kernel forms a set of coefficients consistent in T; every Float32 order-4 result moves by about the rounding of its coefficients and the fingerprint's moved arrays are re-recorded; unit U5 of the second session** · **open (2026-12-11, the batch's census, unit U0; for the batch's next session)** | The order-4 kernels form their steps as `T(_FR_D1) * hstep` and so on from the Float64 Forest-Ruth constants (`src/elements/lattice_magnets.jl:28-32`, :1973-1974, :2065-2066, :2156, :2475-2476): a Float32 arm rounds the constants, the 256-bit reference widens the Float64 values, and the difference is the Float32 order-4 lines' growth per pass: on case L the need k (each arm's distance from exact over sqrt(P) max(envX, 1), in the element-boundary scale) reads 9.05 / 14.5 / 25.7 / 31 at 1 / 3 / 10 / 20 turns (N = 400, envX taken as 1; 13.5 at 3 turns with envX), and 6.35 / 5.7 / 5.42 with the reference's constants rounded through Float32 (Float64 unchanged; `history/simplification_batch_s1_2026_12_11_evidence/U0/out/c3_fr_coeff.out`, probe `probes/u0_fr_coeff.jl`). A code constant the widening through T does not reach, like `SQRTPI`. Decide: the kernel forms the coefficients in T so that they are consistent there (for example d2 = 1/2 - d1 and k2 = 1 - 2 k1, both exact in T), which moves every Float32 order-4 result, or the reference rounds the integrator's coefficients through T (a seam, documented). Until then k = 16 holds at the gate's 3 turns with a margin of 1.19 on Float32 order-4 lines; the census checked case L only (the design memo may hold designs formed with the unrounded constants, so `_bend_body_design`'s part is only partly tested). |

The CI run since the last table (read from the public Actions API on 2026-12-12, at the interview of the
simplification batch's third session; the minutes per file from the join's "Suite minutes per file" notice, a
check-run annotation):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 527 | 48970387114 | `2d2b1ed` | the simplification batch's second session: units U7 (the order-2 warning), U1a, U1b and U1c (the rounding reader, its declared classes and instance set, the per-kind classes removed), U5 (the Forest-Ruth coefficients, the misaligned identity), U3 (one w(z) on both backends), the first review pass, the record and the handoff of the third session | 2026-12-12T11:46:14Z | 2026-12-12T12:49:12Z | 62 min 58 s | success: six shards (30 min 8 s to 62 min 32 s, shard 6 the longest job) and the accounting job; the first CI run of the two rounding files, their CPU halves (their CUDA halves skip loudly on the runner): `rounding_float64.jl` 12.9 min and `rounding_float32.jl` 12.2 against the 18.9 and 16.9 the minutes table's cpu column held (a copy of the local CUDA minutes until a CI run measured them); `elements_tracking.jl` 21.9 against 22.5 in run 526 (the class testset gone, U5's and U7's testsets added), `mpi.jl` 42.5, `lattice_machine.jl` 19.2, `examples_validation.jl` 16.6 |

### Rows closed by the simplification batch's third session — closed 2026-12-12

| item | state | notes |
|---|---|---|
| The 256-bit reference's verification cannot see a data path narrowed in code | **closed 2026-12-12 by the simplification batch's third session, unit F1 (`9ceb52a`, `7608c10`, `c403476`; [record](simplification_batch_s3_2026_12_12.md), evidence `history/simplification_batch_s3_2026_12_12_evidence/F1/`, its report `F1/report.md`): `_exact_reference_check` nudges each input coordinate alone on 16 particles the reference keeps, by 2^-180 and by a central +-2^-40, and requires each output's response ratio to be 2^140 within 2^-20 wherever the small step's response clears a floor 2^32 above 2^-256 of the output's scale; a silent response is red by name ("a narrowed data path"), no kept particle or no response above the floor "nothing verified"; the 512-bit gap check stays (worst 1.3e-73); a CHECK line per instance in the suite and `reference_check` in the triage's TSV. Census on the 274 rows per precision (`F1/out/f1_nudge_summary2.out`): 96,070 genuine responses per precision, the worst |log2(ratio) - 140| 1.06e-8 (Float64) and 2.15e-8 (Float32), none silent (the tolerance 44 times the worst); narrowed through Float64: w(z) 25 of 25 rows caught, `_asin_or_dead` 4 of 4, `_ps_or_dead` 190 of 193 (the three misses benign: q about 1e-9 in two chromatic drifts, an output the narrowing never reaches), the smallest caught reading 6.96e-5; RV's witness (a kick reading x through Float64) verified on the base, red here. A one-sided large step mis-read a phase-sensitive genuine map (a thin crab cavity at 50 THz, 1.04e-6), hence the central difference (genuine RF and crab cavities from 1 GHz to 100 THz at most 8.0e-11). Cost: the census 83.8 / 85.2 s per precision against 27.8 / 29.4 (about +56 s per rounding file)** · **open (2026-12-12, the simplification batch's first review pass, lead RV-2, Major; [leads](simplification_batch_s2_2026_12_11_evidence/RV/RV_leads.md), `RV/probes/rv_nudge.jl`, `rv_nudge_linearity.jl`; for the batch's third session)** | `_verify_exact_reference` (`src/contracts/rounding_reader.jl`) checks every stored leaf is a BigFloat, that a 2^-180 relative nudge of all inputs together moves the output by less than 2^-100, and that a 512-bit run agrees: none sees a function inside the kernel that narrows to Float64 (the leaf walk sees stored floats only; the identity part of each coordinate carries the nudge, so a narrowed term's zero response never surfaces; the 512-bit run shares the narrowing). Witness (the set's 60 x 20 um elliptic beam, Float64, CPU, 400 particles, 1 turn): the arm's Float64 w(z) degraded by 1e-11 reads 53,600 / 44,400 ulps (px / py) from exact and is red; with the reference's BigFloat w(z) routed through the arm's Float64 function it verifies and reads 6.78 / 2.21 ulps, green. The reviewer's direction, tried: nudge one input coordinate at a time at 2^-180 and at 2^-40 and compare each output's response with the other's times 2^140 (five genuine references, 432 response pairs each: |log2(ratio) - 140| <= 2.4e-10; narrowed: 13.1 elliptic, 10.6 near round); and print the nudge's and the 512-bit gap's numbers again (unit U1c removed them). |
| Two declared bounds are wider than the census's rule on the integrated tree | **closed 2026-12-12 by the simplification batch's third session, unit F2 (`1782a0b`; [record](simplification_batch_s3_2026_12_12.md), evidence `history/simplification_batch_s3_2026_12_12_evidence/F2/`, `out/bounds_base.out`, `out/bounds_new.out`): as the owner's answer 2 decided, the near-round strong beam's Float64 exact bound 8192 -> 1024 (worst 145.6 ulps) and the skew body's Float32 exact bound 2048 -> 1024 (worst 231); the near-round witness (round at IP, alpha) reads 1.03 of C_A max(envX, 1) and stays declared, its `why` saying so; every declared bound now equals the census's rule on the tree, per cause and per coordinate (two from readings shared between causes: the misaligned curved element's 8192 from the roll-only bend's x, 1191 ulps shared with the pitched frame, its own worst 213.5; the Float32 face cause's 1024 from a shared z of 132.9); a new tripwire `rounding_suite_declared_bounds` holds each cause's bound at most twice the rule computed from the suite's own reading. F2 also moved the guards to their measured onsets (RV-4; the record's section 2)** · **decided 2026-12-12 (the owner's answer 2 at the interview of the simplification batch's third session, [handoff](../HANDOFF.md) section 8): as recommended, both re-derived by the rule (the near-round 8192 -> 1024, the skew body's Float32 2048 -> 1024), a B reading 1.03 to 1.75 of the bound kept declared; the third session's unit F2** · **open (2026-12-12, the simplification batch's first review pass, lead RV-3, Major; [leads](simplification_batch_s2_2026_12_11_evidence/RV/RV_leads.md), `RV/out/rv_bounds.out`; for the batch's third session, with an owner question)** | The near-round strong beam's exact bound is 8192 (Float64, px and py, `src/elements/strong_beam.jl`), derived by unit U1a from 1029 ulps read while the device algorithm's class was merged with it; unit U3 replaced the w(z) and removed that class without re-deriving it: over the 17 near-round instances at N = 2000, both arms, every turn up to 3, the worst is 145.6 ulps ("beyond the 0.01 eta edge", t3, px), which the rule (the worst x 4 to a power of 2) makes 1024; 8192 admits 56 times the current worst. Its witness "round at IP, alpha" reads 1.03 of C_A max(envX, 1) at N = 400, so one small rounding change makes the declaration stale and the file red. The skew-content declaration's Float32 bound is 2048 against the rule's 1024 (231 ulps after unit U5, from the census's 391). Every other bound equals the rule's (merged instances counted). Re-derive both by the rule; decide with the owner whether a B at 1.03 to 1.75 of the bound stays declared; re-read every bound a kernel change moves (a unit changing a kernel re-reads the declarations it reaches). |
| The Float32 strong beam on the GPU evaluates w(z) in Float64: a Float32 turn 4.3 times slower | **closed 2026-12-12 by the simplification batch's third session, unit F6 (`61bf9e7`; [record](simplification_batch_s3_2026_12_12.md), evidence `history/simplification_batch_s3_2026_12_12_evidence/F6/`, its report `F6/report.md`), as the owner's answer 1 asked: `faddeeva_w_upper_reim(::Float32, ::Float32)` is its own algorithm in Float32 arithmetic with no Float64 operation (no `double` in the device IR, no `.f64` in the PTX): Weideman's form at N = 22, L = 3.9441538f0 (coefficients for that L computed in 512 bits by `_faddeeva_weideman_coefficients32`, the one source of the `FADDEEVA_W32_*` tuples) below |z| = 6, the asymptotic series at 8 terms above, both truncations below 0.01 eps; error-free pairs (TwoSum, TwoProd by `fma`) only where the rounding is made (u = 1/(L - iz), Z = 2Lu - 1, the last 8 of the 22 Horner steps, the final combination, the series' leading term); the product written `fma(a, b, 0)` because the GPU compiler contracts a plain product feeding an add (28 of 236683 points one ulp off the host otherwise); the Float32 method of `faddeeva_w_approx_reim` removed. Step 1 located the error: w's own Float32 rounding (3.4 to 4.7 eps) amplified about 1/eta by the difference (the switch unchanged). Measured: at most 0.4989 eps of the 256-bit w over U3's grids, a [0, 60] x [0, 20] sweep and 126,333 near-round arguments (the Float64 evaluation read 0.4954); every Float32 strong-beam row (31 on the rebased tree, F2's eta 0.07 included, plus six near-round rows added) within X and G on both arms with no Float32 declaration, worst host X 0.288, CUDA X 0.240, G 0.578 at N = 2000, every reading equal to the Float64 evaluation's; the near-round calibration's Float32 numbers equal to U3's; the Float32 GPU turn of the 40-element ring with a 5-slice strong beam 5.04 to 5.47 ns against 23.6 to 24.1 committed and 5.79 to 6.11 before U3 (the kick 0.196 to 0.202 / 0.158 to 0.165 ns per particle per slice at 1 / 5 slices, against 1.69 to 1.74 / 1.60); the Float64 path bitwise unchanged (the kick fingerprint's 11 lines identical). Its two prices are the row "The Float32-accurate w(z)'s prices: the CPU kick and the lower half plane"** · **decided 2026-12-12 (the owner's answer 1 at the interview of the simplification batch's third session, [handoff](../HANDOFF.md) section 8): a Float32-accurate algorithm in Float32 arithmetic, not the Float64 evaluation; the third session designs and measures one (accuracy against the 256-bit w over the strong beam's domain, the near-round path included, both backends; the Float32 GPU turn's cost against 5.57 and 24.0 ns) and lands it if it holds; the Float64 evaluation stays until then** · **open, owner question (2026-12-12, the simplification batch's second session, unit U3, [report](simplification_batch_s2_2026_12_11_evidence/reports/U3_report.md); the unit's choice, landed as `2e63c0a`)** | One w(z) on both backends (the owner's answer 8 of the simplification note) evaluates a Float32 argument in Float64 and rounds: Float32 at most 0.50 eps of the 256-bit w, both arms within X on every strong-beam row (eta 0.05 / 0.07 host 0.22 / 0.19, CUDA 0.24 / 0.20 of the bound). Evaluated in Float32 the same algorithm reads 3.4 eps and fails X on the host arm at eta 0.05 and 0.07 over 3 turns (1.01 and 1.17 times the bound), worse than the base, where the device's form read 0.905 at eta 0.05. The price on the RTX 4500 Ada (FP64 at a small fraction of FP32): a Float32 kick 1.74 / 1.60 ns per particle per slice (1 / 5 slices) against 0.30 / 0.26 on the base, a Float32 turn of a 40-element ring with a 5-slice strong beam 24.0 ns against 5.57 (4.3 times); Float64 unchanged (69.0 against 69.5 ns), the CPU kick unchanged. A data-centre GPU (FP64 at half rate) would pay far less; not measured. Decide: keep the Float64 evaluation (accuracy first), evaluate Float32 in Float32 with a Float32 declaration at eta about 0.05 to 0.1, or a Float32-accurate algorithm in Float32 arithmetic (none measured). |
| The large-step warning's `:exact` twin keeps the probe on orbits far off axis | **closed 2026-12-12 by the simplification batch's third session, unit F5 (`4be8c1d`; [record](simplification_batch_s3_2026_12_12.md), evidence `history/simplification_batch_s3_2026_12_12_evidence/F5/`, `out/score_base.out`, `out/score_new.out`, `out/changes_*.tsv`, its report `F5/report.md`), as the owner's answer 4 decided: C3o reads a probe lost beyond 0.1 m (`_DK_SURVIVAL_LOSS`) for the drift-kick magnet and its twin alike, ADOPTED on the owner's rule. On the base every count of U6 and U7 reproduced (27,548 magnets, the implementation's verdict equal to the harness's on all). Over all grids: off-axis survivals (a warning resting on a twin that keeps the probe only 0.1 to 1 m off axis) 212 -> 0; against the truth read at 0.1 m, silent losses 14 of 662 with the new criterion (431 with the old), none added on any grid, false alarms 0 of 2930; against the 1 m truth 168 losses become silent (every one an off-axis twin) and 520 new warnings are probes beyond 0.1 m at a 0.1 m chamber; 0.2 m keeps 72 off-axis survivals, 0.05 m leaves two 1 m-warned losses silent (neither a candidate). The order-2 row's eight are silent now (their twins lose the probe beyond 0.1 m at passes 5 to 8), R1-1's three still warn and its two survivors warn (0.23 and 0.78 m off axis); the ESR's 747 bodies and the HSR silent. Remedies: 120 of the 3551 warnings name an nst above 16, up to 62 (order-2 rectangular bends; the row "Small observations of the simplification batch's third session"). Cost: a fresh compile, a memo hit, a cold ESR line and a knob scan unchanged within the load's spread; a warned compile with a long remedy search up to 10 ms. The owner's answer 3 in the same commit: the warning's docstring and the theory note state the single-magnet limit and name the ring-level row** · **decided 2026-12-12 (the owner's answer 4 at the interview of the simplification batch's third session, [handoff](../HANDOFF.md) section 8): as recommended, C3o measured with a chamber-like loss amplitude (0.1 m) for both models in the third session, adopted if it removes the off-axis survivals without new silent losses, documented otherwise** · **open (2026-12-11, the simplification batch's second session, unit U7, `history/simplification_batch_s2_2026_12_11_evidence/U7/out/twinamp.out`, `twin_mismatch.out`; applies at orders 2 and 4)** | C3o warns where the drift-kick body loses the probe within 30 passes while the `:exact` twin keeps it at least twice as long, "lost" meaning non-finite or beyond 1 m (R1's rule). Of the warned losses the twin carries the probe 0.1 to 1 m off axis in 45 of 48 (FX1a, order 2), 34 of 50 (FX1b), 28 of 94 (IG2a), none on IG2b; all seven warned K0 = 1.001 h cases of the order-2 row have a linearly unstable twin (cos mu_x 1.18 to 1.88) keeping the probe only on a nonlinear orbit 0.37 to 0.75 m off axis, and the twin at K0 = h loses it at pass 8 to 10. Those "silent losses" are not survivals under any vacuum chamber: the 1 m rule reads the twin alive where a chamber would not. The warning's verdicts are unaffected where both models lose the probe; what moves is which instances count as the drift-kick model's own loss. Decide: a loss rule at a chamber-like amplitude (e.g. 0.1 m) for both models, or document. |
| Small observations of the simplification batch's second session | **closed 2026-12-12 by the simplification batch's third session ([record](simplification_batch_s3_2026_12_12.md)): items (3) to (6) by unit F2's guards (`1782a0b`: a roll alone on a bend and the Float32 offset's rounding pitch now outside the pitched frame; the quarter-turn edge compared in the op's precision; the solenoid's onset scanned, its guard within 0.1 rad of pi; the patch's guard on max offset x max angle > 1 mm), item (7) by F2 (`_todo_open_rows` returns `nothing` without `docs/todo.md`, and the declarations' testsets print the path and count one skip per declaration), item (8) by unit F4 (`2aa53f5`: every moved line of the kick fingerprint is w(z)'s, the old w(z) put back reproduces all ten bit for bit), item (11) by the second session's `f57d577` (the triage's quick mode through `labels=`), item (14) by the coordinator's `05afd5a`; items (9), (10), (12), (13) are recorded facts with nothing to do, item (15) the second session's lesson; items (1) and (2) carried to the row "Small observations of the simplification batch's third session"** · **open (2026-12-12, the units' reports, `history/simplification_batch_s2_2026_12_11_evidence/reports/`; each small)** | (1) `ref_tilt` on a marker (`RefTilted{Marker}`) is an identity in exact arithmetic that still rounds (its roll and unroll, the old class's uuuu--, bound 64); the owner's answer 4 short-circuited a misalignment only (unit U5). (2) Zero-length kinds whose field is set to zero keep the misalignment's wrap: an L = 0 drift (a translated MAD-X monitor), a zero-strength thin multipole, a zero-zeta crab dispersion; only a kind declaring `_tracks_as_identity` is short-circuited (unit U5). (3) A roll alone on a bend gives a nonzero pitch sine and transverse offsets in its frames, so `tilt 0.01 only` falls in three declarations at once (merged, harmless at 8192); in Float32 an `x_offset 1e-4 only` picks up a pitch from rounding (unit U1a). (4) The bend at the quarter-turn edge is inside its declaration in Float64 and outside in Float32 (Float32(1.56) < 1.56) (unit U1a). (5) The solenoid's declaration starts at 3.0 rad per body step, its onset not scanned (unit U1a). (6) The patch's guard is narrowed to offsets above 0.1 mm: the class point's 2e-5 m and the mixed line's 2e-6 m read A (unit U1a). (7) The declarations' todo-row tripwire reads `docs/todo.md` at run time from the package directory (`_todo_open_rows`, `src/contracts/rounding_reader.jl`), so a package installed without its docs cannot run it (unit U1a; the coordinator's reading). (8) `validation/strong_beam_kick_fingerprint.jl`, a two-tree guard with no stored digests, was not run on unit U3's tree; its elliptic lines move with the new w(z) (unit U3). (9) `validation/near_round_gaussian_transition.jl`'s calibration band for the near-round switch's outer conditioning factor lost its floor's margin: with the Float64-accurate w(z) the observed Float32 factor is 2.945 against the nominal 8 (ratio 0.368), Float64 40.53 against 64; unit U3 moved the floor from 0.4 to 0.25 and kept the factors (halving the Float32 factor to 4 raised the force error 5.5e-6 to 6.0e-6): the calibration now overestimates the conditioning, the conservative side (unit U3). (10) Johnson's continued fraction for w(z) is not machine-precise everywhere (up to 10.7 eps near x = 6, y < 1; 23 to 29 eps from its two shortcuts, now moved to x + y > 2e4 and 2e8), and `muladd` folded at compile differs from its run-time fusion by one ulp (unit U3; both handled in `2e63c0a`). (11) The rounding triage's quick mode, in the gate's CUDA arm, spends 166 to 203 s building `_rounding_instances` in both precisions (274 rows each) to run its 5 named rows: 279 to 342 s against the first session's 125 s; a label filter or per-row builder in the reader would remove it (unit U1c). (12) The fingerprint's `whole_line` holds declared members (`quad_misaligned`, `sbend_misaligned`), so the reader itself would mark its X NOT JUDGED; the harness judges X anyway, as the note's section 5 asks, and prints the members (within: 17.5 / 33.6 ulps against 71.6) (unit U1c). (13) The fingerprint harness, which now gives a single tree a G and X verdict, stays out of the gate's CUDA arm (about 6 min to add) (unit U1c). (14) `test/suite_minutes.tsv` is stale after the session: `elements_tracking.jl` recorded 15.3 min against 22.0 measured by unit U1b (34 before the class testset's removal), the rounding files 18.9 / 16.9 against 19.0 / 17.1, their CPU column a copy until CI measures it; it orders the workers and splits CI's shards, no verdict reads it: rewrite it from this session's gate log and the next CI join (`test/suite_minutes.jl`) (unit U1b, reviewer RV). (15) A suite file stops at its first failing unit, so a red unit hides every later one: on `283465a` the old measurement-point testset's four reds (unit U5's announced ones) left 81 of 156 `elements_tracking.jl` units unrun (82 of 83 pass extracted), and the declarations' stale count left three rounding testsets unrun, which unit U3 reported green (reviewer RV, lead RV-1; the lesson in `experiences.md`). |
| The simplification batch's first review pass: its Minor and Note leads | **closed 2026-12-12 by the simplification batch's third session ([record](simplification_batch_s3_2026_12_12.md)): RV-4 by units F2 and F7 (the guards compared in the op's own precision; F2 moved them to measured onsets, the second pass found B undeclared just beyond five of them (RV2-9) and F7 returned those to the base's edges with the factors stated, the Float32 many-steps edge to 20; the solenoid's and patch's edges F2's), RV-5, RV-7, RV-9, RV-12 and RV-17 by unit F1 (the scale over kept particles; a witness per suppressing branch; losses attributed to an aperture only, nothing judged red; every unjudged turn named; G through `_rounding_g` alone), RV-6, RV-10 and RV-16 by unit F3 (`SpectralNoise` tables and knob expressions widened, a tripwire on the spec; MPFR's caches warmed at load; the backend script's one accepted reason), RV-8 and RV-13 by unit F2 (marker rows on carriers that reach a kernel, the 10 mrad beyond rows kept out of the set as undeclared witnesses; bounds per cause and per coordinate), RV-11 by F1 (one rule for the suite and the triage) and F2 (the witness precisions derived, the hand list removed), RV-14 and RV-15 by unit F4 (every row's turns pinned; fixed stream ids for the drawing rows)** · **open (2026-12-12, the simplification batch's first review pass, reviewer RV; [leads](simplification_batch_s2_2026_12_11_evidence/RV/RV_leads.md) with each reproduction; for the batch's third session)** | Minor: (RV-4) seven of the eleven declarations hold inside instances that read A (5.8 to 64 ulps against bounds of 2048 to 65536): a guard broader than its B hides a future B there at 97 to 11,400 times the current reading. (RV-5) The element-boundary scale counts particles a later element loses: on a witness line the reader's scale is 10 times the survivors' own, and a 300-ulp CUDA defect reads 37.5 ulps (X passes it, G catches it by 17 %). (RV-6) The widening through T misses `SpectralNoise` tables and knob expressions resolved at compile (up to 5.3e-8 relative in a Float32 instance's reference); the leaf check is blind to both. (RV-7) Five branches of the reader that suppress a judgement (a line's declared member, a declared instance above its turns, category C, a declared no-route reason, a turn with no survivor) are reached by no instance and no testset; four driven by the reviewer behave as the note says, category C not reached. (RV-8) After unit U5 ten marker rows per precision compile to the bare marker and measure the identity, and no magnet row lies above the pitched-frame declaration's 10 mrad edge. (RV-14) The instance rows' turns are derived at run time from the survival check and pinned nowhere (14 rows per precision below 3 turns): a defect that shortens a magnet's survival lowers its row's turns silently instead of reading red. (RV-15) Six drawing rows take their stream id from the process counter: two whole builds in one process differ on them, and the five built alone through `labels=` differ from the whole set's. Note: (RV-9) the aperture exemption is per instance (a beam an aperture kills whole reads green with nothing judged), and a line holding a declared member skips X's comparison of the arms' losses; (RV-10) compile-time 256-bit design formation is threaded BigFloat outside `_with_exact_reference` (unit U6's eight-task testset forms designs concurrently; no deadlock reproduced); (RV-11) hand-copied lists with no tripwire: the witness table's `precisions`, the red-witness testset's seven todo rows (one named by no declaration since U3), and the triage's copy of the suite's rule differs on a no-route reason; (RV-12) a task-managed row's middle turns go unjudged and unnamed, and a `:cpu` row's G is not named NOT RUN; (RV-13) `_merge_declared` bounds coordinates by a cause that does not act on them; (RV-16) the backend script's per-instance arm passes NOT JUDGED for any reason; (RV-17) G has two implementations, the reader's and `_rounding_g`. |

The CI run since the last table (read from the public Actions API and the owner's download of its logs on 2026-12-12,
after the simplification batch's third session pushed; the minutes per file from the join's "Suite minutes per file"
notice, a check-run annotation):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 528 | 49041548370 | `bce06940` | the simplification batch's third session: units F1 to F7 (the reader's verification and scale, the declared bounds and guards, the widening, pinned turns and stream ids, the 0.1 m loss rule, the Float32 w(z)), the second review pass, the record and the handoff of the next session | 2026-12-12T23:41:40Z | 2026-12-13T00:39:17Z | 57 min 37 s | **failure**: shards 5 and 6 red at one assertion of unit F2's new tripwire `rounding_suite_declared_bounds` (`test/suite/common.jl:639`): with no GPU on the runner no instance reads CPU against CUDA, so each cause's CPU-against-CUDA bound was held to a rule of 0 (`32768 <= 0`, the quarter turn, both precisions; `4096 <= 0`, many steps, Float32); each file stopped there, 9 later units of `rounding_float64.jl` and 4 of `rounding_float32.jl` not run (the join's 15 violations); shards 1 to 4 green; the session's gate had run with CUDA active and never took that path. Fixed by `7ed58a5e` (the CPU-against-CUDA half named NOT JUDGED and skipped visibly without a CUDA arm), both files green with CUDA hidden on that tree ([record](simplification_batch_s3_2026_12_12.md), section 10); the other files' minutes: `elements_tracking.jl` 22.4, `mpi.jl` 40.7, `lattice_machine.jl` 24.4, `examples_validation.jl` 22.6 |

The CI run since the last table (read from the public Actions API on 2026-12-13, the same session; the minutes per file
from the join's "Suite minutes per file" notice, a check-run annotation):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 529 | 49066828101 | `95768e2c` | the fix of CI run 528 (`7ed58a5e`: the declared-bounds tripwire's CPU-against-CUDA half named NOT JUDGED without a CUDA arm), its record, lesson and the handoff brought up to date | 2026-12-13T04:29:17Z | 2026-12-13T05:23:01Z | 53 min 44 s | success: six shards (27 min 39 s to 53 min 21 s) and the accounting job; the first CI run with the two rounding files whole on the third session's code: `rounding_float64.jl` 19.2 min and `rounding_float32.jl` 12.8 against run 527's 12.9 and 12.2 (the per-coordinate nudge, 291 rows per precision); `mpi.jl` 47.7 (the longest job's file), `elements_tracking.jl` 22.6, `lattice_machine.jl` 17.6, `examples_validation.jl` 14.9 |

The CI run since the last table (read from the public Actions API on 2026-12-13, at the interview of the simplification
batch's fourth session; the minutes per file from the join's "Suite minutes per file" notice, a check-run annotation):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 530 | 49074904800 | `1295e006` | the parallel gate's default worker count derived from the measured minutes (CI's one-worker shards do not use it), `test/suite_minutes.tsv` rewritten, the third session's record section 11 | 2026-12-13T06:05:50Z | 2026-12-13T07:08:47Z | 62 min 57 s | success: six shards (28 min 20 s to 62 min 38 s) and the accounting job; `rounding_float64.jl` 15.9 min and `rounding_float32.jl` 16.0 against run 529's 19.2 and 12.8; `mpi.jl` 59.2 (the longest job's file, against 47.7: the runner's variance, no change to it), `examples_validation.jl` 21.9, `contracts_metadata.jl` 16.3, `elements_tracking.jl` 15.8, `lattice_machine.jl` 15.8 |

### Rows closed by the simplification batch's fourth session — closed 2026-12-13

| item | state | notes |
|---|---|---|
| The rounding policy's simplification batch | **closed 2026-12-13: the batch done in four sessions (the fourth, [record](simplification_batch_s4_2026_12_13.md): the third session's follow-ups as units W, the Float64 w(z) sized for Float64 and the near-round factor re-calibrated on it; D, the declarations' findings measured and decided; S, the solenoid's band and the small ones; P, the pitched frame's exact bounds where their B begins; and the third review pass, 4 Major and 7 Minor fixed before landing); the rows it leaves open name it (the declared regimes' rows, the wide strong beam, the proposed rewrites, the small observations)** · **2026-12-12, the third session done ([record](history/simplification_batch_s3_2026_12_12.md)): the first review pass's fixes as units F1 (the verification's per-coordinate nudge, the scale over kept particles, G once, losses attributed, a witness per suppressing branch, one rule for suite and triage), F2 (the bounds by the census's rule, the near-round 1024 and the skew body's Float32 1024 by the owner's answer 2, per-cause and per-coordinate bounds, marker rows replaced, the witness table derived), F3 (the widening through `SpectralNoise` and knob expressions, the backend script's reasons, MPFR's caches), F4 (turns pinned, stream ids fixed, the kick fingerprint across U3); the owner's answers 1 (unit F6: a Float32-accurate w(z) in Float32 arithmetic, 0.4989 eps, the Float32 GPU turn 5.04 to 5.47 ns) and 4 (unit F5: the warning's 0.1 m loss rule adopted) and 3 (the single-magnet limit documented; the ring-level check a later analysis); the second review pass (0 Critical, 2 Major, 4 Minor, 7 Note), its RV2-9 fixed by unit F7 (F2's narrowed guards back at edges with no B beyond them); the batch's three sessions done; its follow-ups the rows the third session opened** · **2026-12-12, the second session done ([record](history/simplification_batch_s2_2026_12_11.md)): unit U1 split in three, U1a (the reader `_rounding_read` of the note's section 1, the element-boundary scale, eleven `DeclaredClass`es after U3, `_lattice_survives`, `_rounding_instances` of 274 rows per precision, the two suite files `rounding_float64.jl` / `rounding_float32.jl`, 18.9 / 16.9 min), U1b (the per-kind classes and their machinery removed behind a removal tripwire, the element contract's G with its `:rounding_*` keys, the readers re-pointed, the label filter) and U1c (the triage and the fingerprint on the reader, the documents of section 9); U3 (one w(z) on both backends, Weideman N = 40, at most 4.1 eps; the device's algorithm declaration gone); U5 (the Forest-Ruth coefficients consistent in T, the misaligned identity); U7 (the warning at order 2); the review's first pass (RV: 3 Major, 7 Minor, 7 Note; RV-1 fixed in the session, the rest the rows "The 256-bit reference's verification cannot see a data path narrowed in code", "Two declared bounds are wider than the census's rule on the integrated tree" and "The simplification batch's first review pass: its Minor and Note leads"); the third session (the review's fixes, its second pass over U3 and U5, the gate) next** · **2026-12-11, the first session done ([record](history/simplification_batch_s1_2026_12_11.md)): units UF (the faces' b0 + kn[1], `67b1a4d`), U0 (the census, `3962dce`), U6 (the warning's survival criterion C3o, `5202a71`) and U2 (the 256-bit routes in `src/`, `c9269c2` to `ce09058`: the PSD check by Cholesky, a 256-bit `faddeeva_w` of four forms within 2^-256.1 of a 1024-bit series and 1.4 to 11 times faster per call than the note's prototype, the draw seam a scoped shadow type set only by `_with_exact_reference`, the turn table's BigFloat digest, the runtime rows' builder, `ParticleLinear6D` in BigFloat, the widening through T in `_cross_backend_in_precision`, the `_no_exact_route` hook with its tripwire both ways; the triage's fallbacks gone: every one of 580 instance-precisions routes and verifies through `src/` alone, the full triage 532 rows with every reference verified; the triage's quick mode 125 s); the second session (U1, U3, U5, the review) next** · **2026-12-11, the first session's census (unit U0, `3962dce`; evidence `history/simplification_batch_s1_2026_12_11_evidence/U0/`): every one of 289 instances in both precisions routes and verifies in 256 bits with unit M's seams and the widening through T (no-route list empty); the adopted metric moves 37 instance-turns B to A and none A to B; k = 16 confirmed (worst need 6.35 Float64, 13.5 Float32 order 4 at 3 turns, the latter rising with the turns through the Forest-Ruth constants, row "The Float32 order-4 integrator's Forest-Ruth coefficients ..."), 64 kept as the floor; the survival threshold 0.25 (no missed death on FX1's 15444 instances at 0.29 or below); the row rule keeps 166 of 194 rows per precision, nine edges survive as guards; the declared list (`out/declared.out`): the quarter / half turn, pitched frames, 1 cm translations, the solenoid at pi per step, damping in dispersion maps, the Float32 tilted face, the near-round strong beams (Float64), the device algorithm (Float64, until U3), the misaligned bend, the skew-content drift-kick row, and two regimes new to the table (row "The census's B regimes beyond the note's list"); the lens rows, R2-14, the Float32 off-h dipole and the drift-kick regimes (but the skew row and the 1.2 rad pass edge at 3 turns) A; the untouched check red only on misaligned markers (`x + dx - dx`); the lazy cost with the declarations 357 / 319 s at N = 2000 and 101 / 85 s at N = 400 (Float64 / Float32), the strong beams' 256-bit w(z) more than half of it** · **2026-12-11, the owner's answers at the interview of the simplification batch's first session, 2026-12-11, [handoff](HANDOFF.md) section 8: every default of the note's fifteen questions approved as written (its section 12; the "14 questions" of the entry beside this one were counted before the review added the fifteenth); R2-14's work in unit U5 conditional on the census (U0); the first session runs UF, then U0 and U6 in parallel, then U2** · **2026-12-11: the design note written ([note](design/rounding_simplification.md), proposed; [record](history/simplification_note_2026_12_11.md)): one reader (G, CPU against CUDA within 32 x max(envT, 1); X, each arm within max(64, 16 sqrt(P)) x max(envX, 1) of a 256-bit run built from the parameters rounded through T; an untouched-coordinate check), declared classes only for the B items and the elliptic beam's Float64 algorithm class, the 256-bit routes for the strong beams, the drawing kinds and the runtime rows measured (unit M), the warning's criterion C3o, the faces' b0 + kn[1] confirmed in PTC's source; staged in units UF, U0 to U6 over three sessions; its 14 questions for the owner at the next interview** · **2026-12-11, the owner's answers at the design note's interview ([record](history/simplification_note_2026_12_11.md)): the batch also takes the three items of the row "The `:exact` curved body's class off the curvature ..." (answer 3), the large-step warning's survival criterion (answer 1, row "The large-step warning's trigger ...") and the faces' dipole b0 + kn[1] (answer 2, row "The faces' dipole ..."); its design note written by that session** · **2026-12-10, plan step 9d ([record](history/designs_at_compile_2026_12_10.md)): the drift-kick body's regimes re-measured (order 4 and order 2 each 8192, survival and kick-dipole mismatch edges); the `:exact` body's class off the curvature with a gradient and the class point of strong long magnets carried to this batch (row "The `:exact` curved body's class off the curvature ...")** · **open by decision: after the design-signal batch (plan step 9b), with the adopted bound** (2026-12-08: the owner's answer 2 (c) at the rounding-triage interview, a later batch; the note adopted and answers (3), (5), (8) given at plan step 9's interview, [handoff](HANDOFF.md) section 8) | [`design/rounding_policy.md`](design/rounding_policy.md), section 7: the A-category per-element bounds replaced by the generic CPU-CUDA rule and an exact-reference check per kind; per-element classes kept for the B items until rewritten and for the strong beam's algorithm class; the CPU bitwise for refactors and thread counts; no CUDA bitwise claim across kernel shapes. Needs: a 256-bit route for the strong beams (`eigvals(::Symmetric{BigFloat})`, `erfcx(::Complex{BigFloat})`) and the drawing kinds (the RNG row above); the blast radius every reader of `_tracked_rounding_class` and `_cross_backend_judgement`; a design note first. **2026-12-08, the owner's answers at plan step 9's interview:** the note adopted with CPU against CUDA within 32 x max(envT, 1) and each backend within C_A = 64 x max(envX, 1) of the 256-bit result, X_C = 1024 (3); case L's accumulation (78 / 154 against 66 / 106 at 3 turns, 243 element passes) gets no scaling rule now: this batch's note derives a rule per element pass from two measured line lengths (5); the elliptic strong beam keeps its two-Faddeeva algorithm class until the 256-bit route exists, then one algorithm or two is decided here with each algorithm's distance from exact in hand, together with the BBSCL tabulated-Faddeeva row (8). **Measured 2026-12-08 at the owner's question (plan step 9 session; probe `faddeeva_vs_exact.jl` in [the session's evidence](history/plan_step9_2026_12_08_evidence/)):** against an exact w(z) (its Taylor series summed in 1024-bit BigFloat, 2508 points with x, y in [0, 14]) the host's `erfcx(-im z)` (openspecfun's Faddeeva package) is within 63 eps (median 0.6), the device's N = 32 Weideman form up to 1393 eps (3.1e-13, at z = 5 on the real axis; 99th percentile 1292); on the suite's 110 by 12 um elliptic beam to 10 sigma the host's Bassetti-Erskine kick is 10.5 / 3.5 ulps of Kx's / Ky's scale from exact, the device form's 560 / 244, CPU against CUDA 557.5 / 243.5: the algorithm class is the device approximation's own error; Float32 both within 3 eps (kick 2.3 to 6.4 ulps). The series is the 256-bit Faddeeva route this batch needs; the drawing rows keep none (the counter RNG refuses another type by name since plan step 9). |
| A stepped bend whose kick carries a gradient reads far beyond the quarter-turn declaration's bound inside its guard | **closed 2026-12-13 by the simplification batch's fourth session, unit D (`56c13f59`, `723322a1`, `49e84d64`; [record](simplification_batch_s4_2026_12_13.md), evidence `history/simplification_batch_s4_2026_12_13_evidence/D/`) and unit P (`f664917a`): a documented limit, not a declaration: the band around a quarter turn per step reaches 4.4e4 to 5.4e5 ulps (a bound by the rule of 2^21 to 2^22); the quarter turn's declaration narrowed to bodies without kicks (N = 0, NC = 0) turning at least 1.56 rad per pass, its bounds unchanged; the kicked body's limit stated by total angle per pass and step count (below the many-steps edge A up to 8 rad per pass, at most 0.978 / 0.998 at 6 rad with 24 steps; B beyond 8 rad, 1.11 to 2.29 at 12.4 rad; at 2 steps B from 8 rad); "more steps" withdrawn as a remedy (the reviewer's RV3-5: more steps read worse below 32); F2's magnet a beyond row asserted undeclared; the rewrite proposed in the row "Kernel rewrites proposed by the simplification batch's fourth session"** · **open (2026-12-12, the simplification batch's third session, unit F2's finding 1; `history/simplification_batch_s3_2026_12_12_evidence/F2/report.md`, probe `F2/probes/f2_read.jl <T> <N> scan:quarter`; category B, pre-existing, an owner question)** | `SBendSpec(L = 1.0, h = 6.282, b0 = 6.282, k1 = 0.1, nst = 2)` (1.5705 rad per step, a kick with a gradient) reads 1.87e5 / 2.69e5 ulps of scale from exact in Float64 and 2.29e5 / 3.58e5 in Float32 (400 / 2000 particles) against the quarter-turn declaration's 65536 / 32768; the plain bend's B starts at 1.5705 and a stepped body with k1 0.1 is already B at 1.56 (1.01 to 1.66), so F2 kept the guard's edge at 1.56 rad per step with the factor stated. No instance of the set holds it. Decide: widen the declaration's bound for a stepped body with a gradient (a cause of its own, with its row and witness), or a rewrite of the body near a quarter turn per step, or document the regime as outside every declaration (then a row of the set reads it red by design and is kept out, as the 10 mrad rows are). |
| A solenoid with a multipole reads beyond the solenoid declaration's bound, and its Float32 x is undeclared | **closed 2026-12-13 by the simplification batch's fourth session, unit S (`f1441b0b`, `100d088e`, `b896a66f`; [record](simplification_batch_s4_2026_12_13.md), evidence `history/simplification_batch_s4_2026_12_13_evidence/S/`): measured on 1432 band and 468 length instances (both precisions and arms, N 2000, every turn to 3): the pi band's declaration covers the plain solenoid and any solenoid at nst 1 (N == 0 || nst == 1; the reviewer's RV3-13), the band -0.13 / +0.16 rad about pi per body step (RV3-14: the plain solenoid read B undeclared at 3.25 rad on the base), its bound split on |ks| (RV3-17): 2048 up to 8.5 /m (worst 404 / 279 ulps), 16384 to 140 /m (worst 3012 / 3008), undeclared above (a 0.03 m solenoid at pi reads 4103: a documented limit); a solenoid with multipoles at nst >= 2 a documented limit (B from 1 to 1.5 rad per step, growing with nst), its beyond row the magnet at 3.14 rad per body step; six Float32 instances at nst 1 just above the band documented; this row's own solenoid sits at 1.57 rad per body step by `_solenoid_step_angle`, not 3.14 (S's finding); the rewrite proposed in the row "Kernel rewrites proposed ..."** · **open (2026-12-12, the simplification batch's third session, unit F2's finding 2; `history/simplification_batch_s3_2026_12_12_evidence/F2/report.md`, probe `F2/probes/f2_read.jl <T> <N> scan:solenoid`; category B, an owner question)** | `SolenoidSpec(L = 0.8, ks = 15.7, kn = (0.0, 0.2), nst = 2)` (inside the guard, within 0.1 rad of pi per step) reads px 1572 ulps (Float64) and 2685 (Float32) against the declaration's 1024; at 3.0 rad per step in Float32 its x reads B, a coordinate the declaration does not bound. The set's solenoid rows carry no multipole. Decide: a cause for a solenoid with multipole content (its bound by the census's rule over a scan of kn, x included in Float32), or keep the declaration to the plain solenoid and document the multipole case. Unit F7 (finding 3, `F7/probes/f7_read.jl <T> 2000 cpu solenoid`): a 4 m solenoid with kn (0, 0.2), nst 2 reads B outside F2's band too, on coordinates the cause does not bound: Float64 at 3.25 / 3.3 / 3.5 rad per step (1.05 / 1.13 / 1.29) on x, px, y and py; Float32 from 2.9 rad (1.09 to 1.34) on x, y and py; a 6 m solenoid without kn reads A everywhere (at most 0.67); the base's edge (3.0 and up) would not cover x, y or 2.9 rad, so F7 left the band; reviewer RV2 read a Float32 solenoid at 2.0 rad per step at y 1.05 (F7's 4 m solenoid 0.82 there). |
| The pitched frame: CPU and CUDA differ beyond G inside the guard, and a magnet pitched beyond 10 mrad reads B undeclared | **closed 2026-12-13 by the simplification batch's fourth session, units D (`ada71a6a`, `723322a1`) and P (`f664917a`; [record](simplification_batch_s4_2026_12_13.md), evidence `history/simplification_batch_s4_2026_12_13_evidence/D/`, `history/simplification_batch_s4_2026_12_13_evidence/P/`): (a) a declared CPU-against-CUDA bound on x, px, py, 16384 by the rule (worst 3348 / 3582), scaled by the quantum ulp(sin pitch) / ulp(sin 10 mrad) and declared from a pitch sine of 2^-14 (the reviewer's RV3-2: a bound constant in pitch let a planted 4096-ulp device defect through at 1e-6); a line holding a pitched member stays judged, its G bounded by the members' floor (RV3-12: the member rule had turned G NOT JUDGED on every such line); the momenta's exact bound 32768 declared from a pitch sine of 2^-15 (RV3-20: below it x, px, py read at most 0.46 / 0.26 of X on magnets to 10 m), the faces' s-offset on z a cause of its own (`L/2 - (L/2) cos p` formed as a difference: 8192 at any pitch in Float64, 4096 from 2^-15 in Float32); (b) beyond 10 mrad a documented limit (B growing with the pitch's quantum to 1.2e4 / 1.4e4 ulps at 40 to 70 mrad), the beyond rows kept; the rewrites (the exit face's momentum term and the faces' offset from small quantities) proposed in the row "Kernel rewrites proposed ..."** · **2026-12-12, explained by the second review pass's lead RV2-12 (its own row: G's envT reads 0 or a whole quantum on a coordinate quantized by ulp(0.01)); part (a) is that row's case** · **open (2026-12-12, the simplification batch's third session, unit F2's findings 3 and the 10 mrad beyond rows; `history/simplification_batch_s3_2026_12_12_evidence/F2/report.md`, probe `F2/probes/f2_read.jl <T> <N> scan:pitch`; an owner question; see also "Moderate cancellations the rounding triage found")** | (a) A 0.25 m sextupole pitched by 10 mrad (inside the pitched-frame declaration, which bounds no CPU-against-CUDA coordinate) reads 757 ulps CPU against CUDA at one turn and 1250 at two, envT 0: G fails on an instance the set does not hold. (b) A magnet pitched just beyond 10 mrad (asin(0.01) (1 + 1e-4)) reads B in both precisions (a 1 m sextupole px 1164 / 1126 ulps, a 0.4 m quadrupole py 761 / 578, Float64 / Float32), undeclared: F2 kept these rows out of the set in `_rounding_declaration_beyond_rows`, where the declarations' testsets assert them undeclared and X naming their B (the base's row "marker y_pitch beyond the 10 mrad edge" was inside the edge: sin(0.01 (1 + 1e-6)) < 0.01). Decide: a CPU-against-CUDA bound for the pitched frame (measured) or a kernel change that brings the two backends together; the range beyond 10 mrad declared, rewritten, or documented as outside. |
| The Float32-accurate w(z)'s prices: the CPU kick and the lower half plane | **closed 2026-12-13 by the owner's answer 3 at the interview of the simplification batch's fourth session ([handoff](../HANDOFF.md) of `04d71c19`, section 8): accepted, the slower Float32 CPU kick for one w(z) on both backends, the lower half plane's 36 eps kept documented (unit S scoped the docstring's "no Float64 operation" to above the real axis, RV2-13 (b))** · **open (2026-12-12, the simplification batch's third session, unit F6's surprises 4 and 5; `history/simplification_batch_s3_2026_12_12_evidence/F6/report.md`; owner items, no defect)** | (1) The Float32 CPU strong-beam kick costs 43 to 45 / 35 ns per particle per slice (1 / 5 slices, 16 threads) against 35 / 24 to 25 with the Float64 evaluation it replaced (one host call 111 to 120 ns against 73 to 81): the compensated Horner steps are cheap on the GPU and not on the host. Decide: accept, or a host-only Float64 evaluation for Float32 (which breaks the owner's "one w(z) on both backends" for Float32 and its bitwise host-device agreement). (2) Below the real axis (outside the strong beam's domain) the Float32 reflection reads up to 36 eps on 294 points, against 0.49 for the Float64 evaluation; documented in the docstring. Decide: a Float64 reflection for the lower half plane, a pair-of-Float32 exp, or keep it documented. |
| Johnson's continued fraction is not Float64-accurate at 20 <= |z| < 160, and the near-round Float64 factor calibrates it | **closed 2026-12-13 by the simplification batch's fourth session, unit W (`78ae28a9`, `2982862f`; [record](simplification_batch_s4_2026_12_13.md), evidence `history/simplification_batch_s4_2026_12_13_evidence/W/`), as the owner's answer 2 decided: the fraction at Johnson's count plus one level, 1.81 to 1.95 eps on RV2's region grid, 19036 random points and a dense zone grid of 108432 points (|z| 10 to 400) against 23.45 to 31.98, 1.7 to 2.4 ns a call more; six zone points in the suite at 2 eps, red on the base; the near-round Float64 factor re-calibrated on the fixed w to 8 (observed 3.32; the outer edge 4.4e-4 -> 2.62e-4; the script green, ratio 0.41), BigFloat's derived from Float64's, the theory note's sections 7, 9 and 11; then, on the reviewer's RV3-1, a Maclaurin series below |z| = 1 (0.25 to 3.15 eps against Weideman's 4.3 to 5.75, the device bitwise to the host); a tails row in the set as a coverage row, the Faddeeva testset the zone's guard (RV3-7)** · **open (2026-12-12, the simplification batch's second review pass, lead RV2-1, Major, pre-existing; [leads](history/simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md), probes `RV2/probes/rv2_w_cf_*.jl`, `rv2_near_round_cf_plus1.jl`; an owner question, for a later session)** | `_faddeeva_w_cf_reim` (`src/math/SpecialMath.jl`, the Float64 w(z) for large |z|) takes Johnson's fitted term count `nu = floor(3.9 + 11.398 / (0.08254 x + 0.1421 y + 0.2023))`, sized for about 1e-13 relative: over |z| in [5, 3e4) x 91 angles it reads 10.1 eps at [20, 40), 23.5 eps at [40, 80) (at (46.3, 44.7), nu = 4; 30.6 at a random point), 4.7 at [80, 160), within 2.8 elsewhere; the base's `erfcx(-im z)` read the same 23.47, so not a regression; U3's grids and the suite's 24 points miss the zone. One more term (nu + 1) reads 1.48 eps there at 14 to 25 ns a call. What reaches it: a near-round beam's tails (|z| about r / (2 sqrt(eta)) in sigma); the instance set's beams stay within about 1 sigma (largest |z| 28.5, every Float64 strong-beam row the same to the digit with nu + 1); narrow beams to 6 sigma: eta 0.001 from 23.52 to 8.41 ulps; every reading inside X. The near-round switch: in Float64 the blend's elliptic side runs at eta 2.2e-4 to 4.4e-4, |z| 24 to 34 per sigma, inside the zone; with nu + 1 `validation/near_round_gaussian_transition.jl`'s outer exact response error falls 2.04e-11 -> 1.93e-12 and its observed Float64 conditioning factor 40.53 -> 3.84, so the script's floor goes red against the nominal 64: the factor calibrates the fraction's truncation, not the conditioning the derivation balances. F6's Float32 function does not use the fraction. Decide: size the term count for Float64 (nu + 1, or refit Johnson's constants; a point such as (46.3, 44.7) in the suite) and, in the same change, re-calibrate the Float64 near-round factor on the fixed w, re-read the near-round declaration (RV2-5: its B is w's own 2 to 4 eps amplified) and give the set one near-round row whose beam reaches the tails. |
| The Faddeeva function's ForwardDiff rule loses digits as |z| grows | **closed 2026-12-13 by the simplification batch's fourth session, unit S (`6d671201`, `c29bc936`; [record](simplification_batch_s4_2026_12_13.md), evidence `history/simplification_batch_s4_2026_12_13_evidence/S/`): `_faddeeva_dw` picks its form by |z| (the identity below 1, the derivative of Weideman's form at N = 48 to |z|^2 45 / 25, the asymptotic series above, the reflection's derivative below the real axis): against the 256-bit w' at most 6.65 eps (Float64) and 0.49 (Float32) on |z| 1e-3 to 1e4, the base 2.5e8 / 1.9e8; second derivatives 12.8 / 6.7 (1.5e12); the kick's Jacobian at eta 0.001 82535 -> 8061 eps; the |z| = 1 seam's 8.6 / 20.4 stated (RV3-11); a testset red on the base** · **open (2026-12-12, the simplification batch's second review pass, lead RV2-2, Minor; [leads](history/simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md); the rule predates the batch)** | The dual rule `dw = -2 z w + 2i / sqrt(pi)` cancels as |z| grows (w -> i / (sqrt(pi) z)): 155 to 605 eps of the derivative at eta >= 0.2, up to 2.1e5 at eta 0.001; the elliptical kick's Jacobian reads 8.3e4 eps at eta 0.001. Decide: an asymptotic form of the derivative for large |z| (the series differentiated), or document the rule's accuracy. |
| A lattice magnet surviving fewer than 3 turns has no declaration at the turns it is read | **closed 2026-12-13 by the simplification batch's fourth session, unit D (`56c13f59`, `e77db998`; [record](simplification_batch_s4_2026_12_13.md), evidence `history/simplification_batch_s4_2026_12_13_evidence/D/`): every lattice-magnet declaration gated on survival over the turns the reader judges (up to 3), read through the one `_ROUNDING_SURVIVAL` hook on the magnet as tracked, its misalignment and tilt wraps included (the reviewer's RV3-3); the RV2-10 sbend red on the base (x 79.6 > 64), declared and green; the survival-edge bisection still calls `_lattice_survives` directly (the row "Small observations of the simplification batch's fourth session")** · **open (2026-12-12, the simplification batch's second review pass, lead RV2-10, Minor, pre-existing; [leads](history/simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md))** | Every lattice-magnet declaration is gated on the magnet's survival at 3 turns, while a row of the set is read at the turns it survives (unit F4's pins): an `:exact` sbend at nst 48 that survives 2 turns reads x 79.6 against 64 at its 2 turns, undeclared and red; bypassing the gate alone makes it declared and green. No row of the set is red today. Decide: gate the declaration on survival at the turns the instance is read, or state the 3-turn gate in the declarations. |
| One row off its pinned turns hides every judgement of its rounding file | **closed 2026-12-13 by the simplification batch's fourth session, unit S (`60c85020`; [record](simplification_batch_s4_2026_12_13.md), evidence `history/simplification_batch_s4_2026_12_13_evidence/S/`): `_rounding_instance_set(T; labels)` returns the rows with the moved and stale pins; the suite judges every row, a moved one at min(pinned, derived) turns, and the turns testset is red by name per moved row; the validation scripts keep the refusal; with F4's planted defect the judge read 1164 of 1164, the turns block red on exactly the 7 moved rows** · **open (2026-12-12, the simplification batch's second review pass, lead RV2-11, Note; [leads](history/simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md))** | Unit F4's pin check makes `_rounding_instances` throw when one row's derived turns differ from its pin, so every testset of that rounding file that builds the set errors and no row is judged (with F4's own synthetic defect: 6 of 6 Float32 blocks errored). Loud, but it hides the other 283 rows' verdicts. Decide: name the moved row and judge the rest (a red row of its own), or keep the throw. |
| G's envT misses a coordinate quantized by a large intermediate, so its verdict turns on the members' seeds | **closed 2026-12-13 by the simplification batch's fourth session, unit D (`ada71a6a`, `723322a1`; [record](simplification_batch_s4_2026_12_13.md)) for the case it explains: the pitched frame declares a CPU-against-CUDA bound scaled by its quantum, with a floor on lines (row "The pitched frame: ...", closed the same day); on the base G read red with envT 0 on 5 of 70 Float64 pitched instances and 1 Float32; envT itself unchanged (members moved one ulp), the 11 rows per precision resting on it elsewhere read with margin (RV2-12)** · **open (2026-12-12, the simplification batch's second review pass, lead RV2-12, Minor; [leads](history/simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md); it explains unit F2's finding 3, the row "The pitched frame: CPU and CUDA differ beyond G inside the guard ...")** | envT moves the inputs by one ulp; where a coordinate is quantized by a large intermediate (a pitched sextupole's px at ulp(0.01), 512 ulps of its scale) envT reads 0 or a whole quantum by chance: in Float64 at N = 400 envT reads 0 and G is red (757 / 1254 ulps against 32), at N = 2000 and in Float32 green. Decide: an envelope that sees the quantum (members nudged by more than one ulp, or the intermediate's ulp carried), or a declaration for the pitched frame's CPU against CUDA. |
| A strong translated quadrupole reads beyond the translation declaration's absolute bound while X passes it | **closed 2026-12-13 by the simplification batch's fourth session, unit D (`56c13f59`, `e77db998`, `723322a1`; [record](simplification_batch_s4_2026_12_13.md), evidence `history/simplification_batch_s4_2026_12_13_evidence/D/`): this row's magnet was a dying beam (the survival check tracked the bare magnet; the displaced beam lost 298 of 400 at turn 2: the reviewer's RV3-3); read on the magnet as tracked it reads 6.68 ulps at its one turn; as the owner's answer 4 decided, the translation's bound scaled by max(envX, 1) (`DeclaredClass`'s `exact_scaled`), 4096 on x, px, y, py (px read B on a 2 m quadrupole k1 2.5 from 0.1 mm, RV3-4); survivors reach envX <= 1.57, so a reader-level test drives the scaled branch (RV3-10)** · **open (2026-12-12, the simplification batch's third session, unit F7's finding 1; `history/simplification_batch_s3_2026_12_12_evidence/F7/report.md`, probe `F7/probes/f7_read.jl <T> 2000 cpu translation`; pre-existing, an owner question)** | A 2.5 m quadrupole (k1 2.5, nst 8, order 4) offset 0.45 mm in x and y reads 0.83 of C_A max(envX, 1) (envX about 400), y 20870 ulps (Float64) and 5351 (Float32) of scale from exact, beyond the translation declaration's exact bound 4096: the declared bound is absolute while X scales with envX, so a declared instance can read red where the undeclared rule would pass it (declared from 0.1 mm on the base too). Not a row of the set. Decide: a declared bound scaled by max(envX, 1) as X is, or a declaration that never tightens X (the larger of the two), or the magnet's own row. |
| Small observations of the simplification batch's third session | **closed 2026-12-13 by the simplification batch's fourth session ([record](simplification_batch_s4_2026_12_13.md)): (3) the Float32 face cause removed (unit D, the owner's answer 5); (4) the quarter turn's Float64 65536 kept at twice the rule (unit D: the 400-particle worst 5690 to 6647); (6) the moments' series sized to the precision (unit S: 256 bits 2^-58.5 -> 2^-252.6, Float32 and Float64 bitwise unchanged); (7) the reader's printing (unit S); (9) RV2-4 (unit S: the Forest-Ruth tripwire over every occurrence, 8 of 8 synthetic spellings), RV2-5 (unit W: the near-round declaration's `why`), RV2-13 (unit S); (10) measured by unit D (no new reading at the Float32 edge); (1), (2), (5), (8) carried to the row "Small observations of the simplification batch's fourth session"** · **open (2026-12-12, the units' reports, `history/simplification_batch_s3_2026_12_12_evidence/F*/report.md`; each small)** | (1) `RefTilted{Marker}` is an identity in exact arithmetic that still rounds (its roll and unroll; the second session's item (1), carried). (2) Zero-length kinds whose field is zero keep the misalignment's wrap (an L = 0 drift, a zero-strength thin multipole, a zero-zeta crab dispersion: the second session's item (2), carried); unit F2 found the consequence: any misaligned element whose exact map leaves x untouched reads red in the untouched check for an offset below 0.5 mm (x moved by one ulp), so U5's suggested carrier (the misaligned zero-zeta crab dispersion) could not replace the marker rows. (3) The Float32 face cause of the misaligned curved element never binds: it is reached only together with the misaligned curved element, whose 8192 bounds the same z (F2's finding 5; removing it is the owner's). (4) The quarter-turn declaration's Float64 bound 65536 sits at exactly twice the suite's rule (32768 from 6228 ulps at 400 particles), the 2000-particle worst (8946) setting it: F2's new tripwire has no margin there (F2's finding 8). (5) The large-step warning at 0.1 m names nst up to 62 for order-2 rectangular bends (96 of IG2b's warnings above 16; a warned compile 10 ms), their `:exact` twin a drift in x (unit F5). (6) `_near_round_moments_0_6` stops its q <= 2 series at 25 terms even in BigFloat: inside the 256-bit reference of the round sub-line of `cuda.jl` 715 of 1200 calls have q <= 2, where m1 is 4.7e-19 (2^-60.9) from the closed form (the other round rows 2^-214 to 2^-254); 2^-9 of a Float64 ulp, so no reading moves, and invisible to the nudge (smooth) and the 512-bit check (shared); `F1/probes/f1_round_series.jl` (unit F1's surprise 3). (7) The reader prints values like 1.2999999999999999e-73 (unit F1). (8) `src/contracts/Contracts.jl` still forms counter-relative stream ids for the particle-tune effectiveness trials and the artifact fixtures (each judged within one run, not a defect; unit F4). (9) The second review pass's notes ([leads](history/simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md)): RV2-3, the theory note quoted the old near-round factors (unit F7 makes it true); RV2-4, the Forest-Ruth source tripwire sees one spelling of a conversion; RV2-5, the near-round declaration's B is w's own 2 to 4 eps amplified by the difference, so its bound moves whenever w changes; RV2-6, the verification's 16 particles could miss a narrowing on a branch they do not reach (F1's spread sample catches the witnesses tried); RV2-7, at 0.1 m the warning names "no nst up to 64" for 3 m rectangular order-2 bends of 1.3 to 1.7 rad: loud, but no nst helps; RV2-13, unit F6's edges off the kick's path: `(Inf, Inf)` gives 0 in Float32 and NaN in Float64, the reflection below the real axis has two device double multiplies (sin and cos), the host-IR test sees helpers only while they inline. (10) The Float32 many-steps edge 20 (unit F7) has little margin: below it readings reach 0.85 at nst 16, above it nst 23 reads 0.99 on a 3 m body. |

The CI run since the last table (read from the public Actions API on 2026-12-13, in the session that read the fourth
session's handoff; the minutes per file from the join's "Suite minutes per file" notice, a check-run annotation):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 531 | 49133303639 | `02ed0a53` | the rounding simplification batch's fourth session (units W, D, S, P, the third review pass), its record, ledger and the handoff of step 10 | 2026-12-13T16:19:40Z | 2026-12-13T17:19:34Z | 59 min 54 s | success: six shards (34 min 45 s to 59 min 21 s) and the accounting job; `rounding_float64.jl` 25.0 min and `rounding_float32.jl` 14.0 against run 530's 15.9 and 16.0 (the fourth session added rows and reports moved pins; locally with CUDA hidden the same files read 20.6 / 16.8 min on its base and 22.4 / 18.6 on `02ed0a53`, so most of Float64's 9.1 min is the runner's: `lattice_machine.jl`, which the session did not touch, read 26.6 against 15.8); `mpi.jl` 46.2 (the longest job's file), `elements_tracking.jl` 22.6, `examples_validation.jl` 18.0, `contracts_metadata.jl` 13.7, `turn_modulation.jl` 13.5 |

### A row closed by the owner's answers at the faces' offset handoff's interview — closed 2026-12-13

| item | state | notes |
|---|---|---|
| The near-origin series costs the elliptic Float64 GPU kick 40% by warp divergence | **closed 2026-12-13, accepted (the owner's answer 2 at the interview of the session that read the faces' offset handoff, [record](turn_modulation_redesign_note_2026_12_13.md)): the rule's verdict kept, neither `uq` nor `q` adopted; the 40% on the elliptic Float64 GPU kick accepted** · **2026-12-13, the faces' offset session, unit H ([record](faces_offset_horner_2026_12_13.md), section 2.2; evidence `history/faces_offset_horner_2026_12_13_evidence/H/`): the 40% ACCEPTED by the owner's rule (a one-loop variant adopted only if faster on the elliptic, near-round and wide beams alike, w unchanged): every unified variant is faster on the elliptic beam (-27 to -28%) and near round (`uq` -20 / -19%) and slower on the all-series wide 1 mm beam (+0.7 to +1.5%, beyond the spread; device clock, CUDA events); `uq` bitwise the tree's w on host and device, +10.5% per host call in the series region; the row stays open for one owner question at the next interview: revisit the wide-beam condition for `uq` or `q`?** · **open (2026-12-13, the simplification batch's fourth session, unit W's cost probe and the third review pass's RV3-18; `history/simplification_batch_s4_2026_12_13_evidence/W/out/w_cost_series.out`, `RV3/out/rv3_w_cost_sorted*`; an owner item)** | Unit W's Maclaurin series below |z| = 1 (`2982862f`) makes the elliptic Float64 strong-beam kick on the GPU 4.41 to 4.56 ns per particle per slice against 3.15 with Weideman's form (F6's 110 x 12 um beam, 1e6 particles, RTX 4500 Ada); sorted by the side of |z| = 1 each argument falls on, 2.94 against 3.21 (the series 7% cheaper): the whole price is a warp evaluating both forms. Near round 6.44 / 7.28 against 6.33 / 6.68 ns (eta 0.001 / 0.01); the wide 1 mm beam 3.00 against 3.29. Decide: accept, or RV3-18's single Horner loop over per-lane coefficient tables (both forms are one loop of 39 to 40 complex steps on one argument, `Z = (L + iz) / (L - iz)` or `iz`; only a short prologue and epilogue branch), its price the coefficient loads, to measure. |

The CI run since the last table (read from the public Actions API on 2026-12-13, in the session that read the faces'
offset session's handoff; the minutes per file from the join's "Suite minutes per file" notice, a check-run annotation):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 532 | 49167567579 | `3d68b15f` | the faces' offset session (units F and H, the fourth review pass), its record, the re-recorded fingerprint rows, the ledger and the handoff of step 10 | 2026-12-13T21:40:56Z | 2026-12-13T22:49:24Z | 68 min 28 s | success: six shards (41 min 17 s to 68 min 7 s) and the accounting job; `rounding_float64.jl` 20.6 min and `rounding_float32.jl` 16.8 against run 531's 25.0 and 14.0 (the session added four set rows and replaced two beyond rows); `mpi.jl` 63.2 against 46.2 (the longest job's file; the session touched nothing MPI reads, so the runner's), `elements_tracking.jl` 26.0, `lattice_machine.jl` 24.2, `examples_validation.jl` 16.3, `contracts_metadata.jl` 12.3, `turn_modulation.jl` 12.3 |

The CI run since the last table (read from the public Actions API on 2026-12-14, in the session that pushed it; the
minutes per file from the join's "Suite minutes per file" notice, a check-run annotation):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 533 | 49180506518 | `a9de231b` | the turn-value note's session (the approval, CI run 532 recorded, the note `design/turn_values.md` proposed and reviewed, its record, the ledger and the next handoff); markdown only | 2026-12-13T23:44:02Z | 2026-12-14T00:40:48Z | 56 min 46 s | success: six shards (31 min 14 s to 56 min 21 s) and the accounting job; with no `.jl` file changed since run 532 the minutes measure the runner alone: `rounding_float64.jl` 25.3 against 20.6, `rounding_float32.jl` 15.9 against 16.8, `mpi.jl` 43.3 against 63.2, `elements_tracking.jl` 18.4 against 26.0, `lattice_machine.jl` 25.2 against 24.2 |

### A row closed by the independent audit of turn values — closed 2026-12-22

| item | state | notes |
|---|---|---|
| A continued file's probe-group refusal is raised on rank 0 alone under MPI | **closed 2026-12-22 by the turn-value audit ([record](audit_turn_values_2026_12_22.md)): every rank of a `TrackingTask` agrees on the observers' preparation, the artifact's window and the observers' last flush, as a `StrongStrongTask` already did. A duplicate probe name on two ranks left rank 1 waiting for 200 s, until the launcher was killed. Both ranks now refuse (`test/mpi_program_check.jl`)** · **→ a later batch (the owner's answer (3) to plan step 9 (c)'s questions, 2026-12-09: fix it; not plan step 9b's)** · **open (2026-12-09, found by plan step 9's part (c), unit SM; pre-existing)** | `_ra_bind_probe!` (`src/tasks/RunArtifact.jl`) returns at once on a non-root rank, so a continued file's probe group refused (a duplicate name, changed columns) is raised on rank 0 alone, inside the observers' prepare after the run artifact's prepare: the R2-2 hazard of plan step 9 (`docs/experiences.md`, "A verdict taken on one rank's data is a deadlock in waiting"). Fix: judge the probe groups in `_RA_PREPARE_CHECKS` (an entry gated on the task's probes) or broadcast the observers' prepare outcome as the prepare's is. The `/pic_mesh_cells` half of this row closed with fix unit FX1. |

The CI run of the audited commit (read from the public Actions API on 2026-12-22). The turn-value stage records hold
the runs since 533 that their sessions read:

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 545 | 51183110000 | `57fedefe` | the last turn-value stage (8) and the handoff that closes the sequence | 2026-12-22T22:11:08Z | 2026-12-22T23:36:21Z | 85 min 13 s | success: six shards (54 min 40 s to 84 min 34 s) and the accounting job |

The CI run since the last table (read from the public Actions API on 2026-12-23):

| run | id | commit | what | started (UTC) | completed (UTC) | wall | conclusion |
|---|---|---|---|---|---|---|---|
| 546 | 51254243568 | `f478730e` | the independent audit of turn values, its repairs and record | 2026-12-23T05:14:08Z | 2026-12-23T06:30:24Z | 76 min 16 s | success: six shards (38 min 18 s to 75 min 39 s) and the accounting job |

## Incomplete device comparison records — closed 2026-12-27

| Item | At opening | Evidence at opening |
|---|---|---|
| Incomplete device comparison records | Open, U2-1 and U2-2 confirmed 2026-12-27. | [Temporary-copy injections](audit_trajectory_2026_12_27.md#reader-defects-confirmed-outside-the-experiment) show that the standalone comparator accepts a missing second final digest under device floors and omits a truncated whole-window moment series from its floor. Require complete stage and beam coverage and matching finite control series. Preserve deliberate split-window suffixes. The eight archived CUDA spectral artifacts passed the shape replay. |

[Reader closure](audit_closure_2026_12_27.md#comparison-readers).
Both U2-1 and U2-2 are fixed. All 23 damaged inputs were refused,
including the missing second beam and the emptied control series.
The preserved floor is 3.1741556133719e-13. All 720 archived self-comparisons
passed and all 160 valid comparison reports retained their hashes.

## Deterministic CUDA spectral deposition — closed 2026-12-27

| Item | At opening | Evidence at opening |
|---|---|---|
| Deterministic CUDA spectral deposition | Both three-turn paths measured. Production decision open. | The [integer prototype](audit_trajectory_2026_12_27.md#full-trajectories) repeated every recorded coordinate, moment and luminosity with both deposits changed. Paired whole-window overhead was 3.7% in Float32 and 5.1% in Float64. Decide how to handle quantization bias and scale changes with slice population before considering a production option. Keep the [sorted diagnostic](audit_diagnostics_2026_12_27.md#spectral-cuda-deposition), production atomics, original bounds and per-turn captures. The [historical turn-1 exceptions](audit_numerical_2026_12_27.md#diagnostic-reproducibility) still lack intermediate coordinates. |

[Closed as a diagnostic](audit_closure_2026_12_27.md#production-decision)
under the owner's conditional decision. Fixed resolution and conserved
integer stencils removed the 511/512 jump and the original raw deficit.
Both 6D routes erased a 1.850375e-14 corner in a manufactured case.
Three-turn paired overhead across 36 windows per precision was 10.024%
in Float32 and 9.679% in Float64 with variable host load. The production
atomics, sorted diagnostic and historical limitations remain.

## Eight-cell exact-dipole reference at order 4 — closed 2026-12-27

| Item | At opening | Evidence at opening |
|---|---|---|
| Eight-cell exact-dipole reference at order 4 | Compensated product studied in isolation. Production decision open. | The [ring comparison](audit_trajectory_2026_12_27.md#ring-comparison) passed both symplecticity limits for all 24 compensated cases. At eight steps on axis the 4D ratio fell from 1.43953 to 0.20383. The largest Jacobian entry error rose in five cases. Decide whether to extend to Float32, device cost and parameter derivatives. Keep the shipped formula and unavailable reference tune. |

[Closed as a diagnostic](audit_closure_2026_12_27.md#sector-decision)
under the owner's conditional decision. The native compensated maps
passed 24/24 cases per dimension and precision. Public linearization
on Float32 coefficients still failed both limits in all 24. Five
Float64 peak errors increased despite lower worst error. The largest
paired GPU overhead was 1.783% or less. Retain the production formula
and keep the failed reference tune unavailable.

## Correctness and ledger review, 2026-12-28

The [opening ledger](https://github.com/xud929/Octopus.jl/blob/36b78dd48d9d4b894369baaadaf4cb8c5956e35c/docs/todo.md#L67-L122)
preserves the original text and evidence links. The [audit](audit_correctness_2026_12_28.md)
and its [row map](correctness_2026_12_28_evidence/ledger.tsv) distinguish
closed work, merged rows and remaining decisions. References below are
opening line numbers, after the approval commit added seven lines.

### Five corrections

* **92, floor plan.** A compiled 2 m drift followed by a 1 m spec returned
  only the 1 m exit. The survey now names the compiled type and asks for the
  spec. The two specs give exits at 2 and 3 m. Task arc lengths retain their
  separate runtime support.
* **102, static maps.** In Float32 and Float64, beta zero produced infinite
  gamma. Finite coefficients of 1e30 and 1e200 respectively overflowed the
  coupling determinant and excitation. The static and programmed builders
  now reject these results. Raw xi requires two entries, beta and alpha two
  or three. Infinite damping time still gives unit damping.
* **109, typed constructors.** Of 88 floating parameters in registry
  examples, 36 narrowed silently across nine kinds and ten cavity refusals
  named a promoted sibling. See the [paired census](correctness_2026_12_28_evidence/precision.tsv).
  The R6 rule still allows Float64 literals in Float32 elements.
* **106, runtime maps.** Before the fix a preceding callback ran once before
  the missing, nothing or numeric entry failed. Runtime inputs now reject
  bad operations on the host. Composition still omits nothing.
* **105, beam swap.** The original swap copied from an attached beam held
  inside another call. Conversely a second call started while the copy was
  stopped on the sixth array. The swap now reserves the source for the copy.
  A possible retirement is a separate decision.

### Two previously resolved rows

* **70, curved class and strong long magnets.** The [U0 census](simplification_batch_s1_2026_12_11_evidence/reports/U0_report.md)
  found zero of the 35 R2-14 cases beyond the adopted bound. The maximum
  was 0.805 of the bound and G at most 0.098. The other drift-kick issue
  was resolved by rounding through the instance type in c9269c2.
  The remaining survival check landed in bbb96ca8. Five probes include
  both signs of each transverse amplitude. At L = 2.5, k1 = 2.5, nst = 8,
  order 4, the second-pass readings were 0.16646096110343933 in Float32
  and 0.16646091443838207 in Float64. Both lie below 0.25 and the third
  pass returns Inf. Both instance horizons were two. The field-free curved
  frame and intentional aperture exemptions stand.
* **113, example cleanup.** The [parallel gate](parallel_gate_stage1_2026_12_05.md)
  in 69b1c1fa isolated temporary directories and left one writer of the
  examples' seed directory. The old state already began with “closed”.
  It was one of the 56 physical rows but excluded by the rounding reader.
  Running two independent suites together is still outside the supported
  procedure. Reopen before permitting that use.

### Consolidations and subitems

* **72 into 69.** The second report on the same fused whole-line z reading
  was 70.0/59.6 ulps on Float64 CPU/CUDA and 134/138 on Float32, inside
  234. Attribution remains open. The four earlier precision and reference
  items were resolved in [U2](simplification_batch_s1_2026_12_11.md).
* **121 into 115.** A file mirror and its inactive behavior for memory
  storage belong together. The image growth decision stays open. The
  [reader harness and multi-process save checks](audit_artifact_mpi_2026_12_26.md)
  remain the record of the completed subitems.
* **Rounding.** The [third](simplification_batch_s3_2026_12_12.md) and
  [fourth](simplification_batch_s4_2026_12_13.md) sessions superseded the
  trial thresholds on rows 71 and 74–78. A guard on a known cancellation
  leaves its rewrite open. The [face change](faces_offset_horner_2026_12_13.md)
  in 674dc1bb addressed the same z offset described on 68, 79(4) and
  80(17). Its straight-magnet test covered 0.2 to 30 m within 5.73 ulps
  of the displacement scale. It did not solve the momentum terms.
  The [marker fix](simplification_batch_s2_2026_12_11.md) in 98fb46f and
  the survival exemptions on 73 remain in force. The widening and no-route
  tests moved to the two rounding workers under U1b.
* **Testing and tools.** The primal b0 decision on 69(2) landed with
  [compile-time designs](designs_at_compile_2026_12_10.md). On 83(6),
  runs 524 and 525 shared source and tests, with MPI clocks of 61.3 and
  45.5 minutes respectively. For 83(5) the original gate measured 772.6 s
  after adding the twelve cases. The incoming full gate passed
  the 1800 s tracking watchdog in 1605.6 s after an earlier timeout.
  The 83(3) runner imports come from the driver's syntax since 8ee7c9b6.
  Test-only dependencies still need a suitable environment. On 96, the
  [watcher cleanup](machine_description_items_2026_12_09.md) and
  [artifact checks](audit_artifact_mpi_2026_12_26.md) cover items 7 and 1.
* **Twiss, metadata and performance.** The [hygiene batch](hygiene_batch_2026_12_06.md)
  applied the multiplier and cap decisions on 111. The owner accepted K11
  and c_inv as undecided. The maps header stays pending its regeneration.
  Units now have a vocabulary check and empty descriptions are refused
  (117). Element default checks do not answer the observer sentinel question
  on 116. For 118 the [instrumented correction](weak_strong_rerun_instrumented_2026_09_07.md)
  supersedes rates from separate wall clocks. On 122 the owner declined
  the tabulated w after its Float32-grade measurement. The
  [BBSCL comparison](bbscl_comparison_2026_11_22.md) corrects the GPU
  slope to 0.0113 s per turn, excluding the beam dump.

### MPI record formerly embedded in row 114

The [original entry](https://github.com/xud929/Octopus.jl/blob/36b78dd48d9d4b894369baaadaf4cb8c5956e35c/docs/todo.md#L114)
contains the full timeline, the two withdrawn measurements, the single-node
scope of Phase 0, ownership decisions and historical clocks. Those clocks
refer to their recorded configurations.

* [Step 1](weak_strong_allocation_2026_09_04.md) took the weak-strong
  allocation from 1.282 GiB per turn to below 0.001 at the recorded point.
  [MPI setup](mpi_environment_2026_09_04.md) resolved the two environment
  traps. [Tracking](multi_process_step3a_2026_09_04.md),
  [diagnostics](multi_process_step3b_2026_09_04.md) and
  [particle output](multi_process_step3c_2026_09_04.md) superseded the early
  refusal above one rank. [Balanced shards](multi_process_shard_option_2026_11_23.md)
  are opt-in. The default retains its divisibility rule. Read that record's
  section 6 for the gate on c17b717. The message of 78a7d47 had placeholders.
* The [CPU wavefront](soft_gaussian_wavefront_cpu_2026_09_04.md), the
  [paired task](multi_process_step4b_2026_09_05.md), [divided PIC](multi_process_step4c_pic_2026_09_05.md),
  [batched exchange](multi_process_pic_scaling_2026_09_05.md),
  [slice layout](multi_process_step4d_sliced_2026_09_05.md),
  [dataflow](multi_process_step4e_dataflow_2026_09_05.md),
  [allocation study](multi_process_pic_allocations_2026_09_05.md),
  [Gaussian PIC](multi_process_step4f_gpic_2026_09_05.md) and
  [spectral steps 4g–4h](multi_process_step4g_spectral_2026_09_05.md)
  cover all four solver families. The campaign's neighbour audit and
  October findings F-41, F-170, F-11, F-19, F-173 and F-183 are complete.
  The [harness change](harness_mpi_branch_2026_09_06.md) uses
  `OCTOPUS_USE_MPI`. Use package mode for the MPI extension.
* The all-sum now reuses buffers on both sides of the scatter threshold
  (c9e1682f, `ext/OctopusMPIExt.jl`). The migration leak was repaired in
  459004f. Merging migrations and rotating deals did not improve wall time.
  Retain the fixed-P and cross-P checks, the restriction on callbacks,
  the unresolved collective count and the performance questions in the
  [live ledger](../todo.md). No new distributed scaling claim is made.
