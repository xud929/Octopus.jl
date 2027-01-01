# ---------------------------------------------------------------------------
# The effectiveness contracts, the configuration and element metadata
# validators, the physics contracts, the placeholder policy and the API
# cleanup's refusals of removed spellings (owner decision 6), the
# documentation pins outside `core.jl`. Peeled from `legacy.jl` on 2026-12-05
# by `test/move_testsets.jl` for stage 2 of the parallel gate (owner decision
# 2 of docs/history/owner_decisions_2026_12_05.md). Selectable alone through
# `only=contracts_metadata`.
# ---------------------------------------------------------------------------

if _lane_gate("Element parameter effectiveness")
@testset "Element parameter effectiveness" begin
    # Every declared element parameter must reach the map. Metadata validation
    # checks a parameter is declared and documented, not that anything reads it,
    # which is how thin elements came to accept x_offset and drop it silently
    # while validate_element_metadata still passed.
    r = validate(ElementParameterEffectivenessContract())
    @test r.status === :passed
    # Implied by `status === :passed` above (2026-08-05_b audit, U17b-5): the
    # contract fails whenever `ignored` is non-empty. Kept as documentation.
    @test r.metrics[:ignored] == 0
    # Today's exact count, not a round number 43% below it. At `> 200` against a
    # real 353 the floor tolerated losing 153 parameter checks in silence, which
    # is the same shape as a skip that reports as a pass (2026-08-05_b audit,
    # U17b-3). Raise this when a new differentiable parameter is registered;
    # never lower it. 369 -> 382 on 2026-08-14: thin_accelerating_cavity's
    # parameters, with its beta0/gamma0 checked JOINTLY like the ring
    # cavity's (a reference pair is one particle -- U14-4). 382 -> 414 on
    # 2026-08-15: the ParamMeta `alternatives` keystone -- Symbol/flag
    # parameters (misalign_convention on every kind, fringe, bend_model,
    # patch.convention, xy_coupling.mode) gained derived perturbations, and
    # every probe now carries all six placement DOF centrally so the
    # convention is observable (U4-12 closed). 414 -> 499 on 2026-08-15: the
    # lattice-magnet body schemas completed (U9-2) -- all 23 _LATTICE_BODY_KEYS
    # declared on all six kinds via one merged table, 83 new entries checked
    # at the _LATTICE_BODY_PROBE working point, plus drift.nst and
    # drift.integrator_order moving from documented-inactive to checked
    # because a loaded drift genuinely splits. 499 -> 500 on 2026-08-16: the
    # U4-1 aperture repair -- the count moved by one (aperture.shape, newly
    # perturbable through its declared alternatives) but the COVERAGE moved
    # by twelve: the 11 aperture parameters previously scored effective
    # through NaN arithmetic on a killed baseline are now genuinely decided
    # at the survivable corner probe, 9 of them by an alive/dead flip.
    # 500 -> 530 on 2026-10-16 (fix H, one precision rule): `numeric_type`
    # declared on every kind but `:line` through `_PLACEMENT_PARAMS`, with
    # `alternatives=(Float64, Float32)`, so the sweep compiles each probe's
    # Float32 typed form and sees its map move by Float32 rounding -- the
    # typed form reaching the map, measured, for all thirty kinds (the
    # marker's through its placement wraps). Unperturbable and rejected
    # moved by nothing (41 / 23). 530 -> 537 on 2026-10-20 (fix batch 2 unit
    # C, F-171): the seven thin kinds' and kickers' `misalign_convention`
    # gained the one table's `alternatives=(:bmad, :madx)` their hand-copied
    # entries had dropped, so the sweep perturbs it there too -- measured
    # bmad != madx on all seven with every placement DOF set (max |diff|
    # 2.2e-12 thin_sextupole .. 4.8e-10 thin_dipole: the rotation-composition
    # order, second order in the pitches, not last-bit hair). Unperturbable
    # 41 -> 34, rejected unchanged.
    # 537 -> 549 on 2026-10-20 (fix batch 2 unit A, F-107; the
    # two units' counts add, measured on the merged tree): twelve exemptions whose structural reasons the six-DOF probe
    # falsifies (the thin kicks' and the thin RF cavity's x/y offsets, the two
    # boosts' y offsets; movements 1e-8 to 2.3e-6 through the pitch and the
    # tilt) retired and swept. 549 -> 548 on 2026-10-22 (fix batch 4b unit
    # CT, F-112): the one lowering, and by structural rows, not lost coverage
    # -- `thin_accelerating_cavity.tilt` (the kick reads z and pz only and
    # scales px, py by one factor, so a roll about s commutes; measured
    # 8.7e-19, the conjugation's roundoff) and `marker.misalign_convention`
    # (the identity map cancels either composition order; 4.3e-19) joined the
    # inactive table beside the rows that already said the same of their
    # kinds, while `thin_rf_cavity.ref_tilt` LEFT it: the design roll
    # composes outside the pitches and turns their longitudinal displacement,
    # which the cavity reads (measured 2.9e-13, six orders above the marker's
    # roundoff class) -- a false exemption of F-107's kind. Net -2 +1.
    # 548 -> 549 on 2026-10-29: phase_space_reset.numeric_type is measured
    # through an actual typed capture/mutate/restore task witness.
    # 549 -> 551 on 2026-11-21: linear6d.form1 and form2 (the Edwards-Teng form
    # of each coupling block, docs/design/linear_optics.md D7) are measured
    # effective on the optics probe, whose R1/R2 are nonzero (deviations
    # 2.7e-4 and 1.1e-3; 553 checked on that tree).
    # 551 -> 553 on 2026-11-21 (second LinearOptics batch, D11): chromaticity_kick.form and
    # lumped_radiation.form are measured effective through the joint move of
    # _perturb_coupled_overrides (the probe re-spelled as a form-2 LinearOptics point, the
    # probes' R nonzero); 555 checked on that tree, the ratchet two below as before.
    # 555 -> 559 on 2026-11-28 (strong beam S8): charge and npart of the two strong-beam
    # kinds are measured effective through the coupled physics-form move of
    # _perturb_coupled_overrides, compiled under the probes' fixed tracked-beam factors
    # (_STRONG_BEAM_PROBE_FACTORS); rejected stays at its bound.
    # 608 measured on 2026-11-29: the distributed corrector/RF/crab kinds,
    # including legal beta0 perturbations and runtime integration controls.
    @test r.metrics[:checked] >= 608
    # Plan step 7 (c): `bend_fringe_model` on the six lattice kinds, checked then through a coupled
    # move (the probes carry fint * hgap, which :sad refused until plan step 8's unit SF) and, since
    # fix unit FXB (the review's lead R1-5), against a baseline with the same gaps withdrawn, so the
    # deviation is the MODEL's alone (both replaced by the per-key baseline below): measured 1.7e-12 (multipole)
    # to 3.1e-11 (drift); with the model ignored (`_fringe_bits` redefined to drop its bit) every one
    # reads 0.0 and the contract fails, where against the probe's baseline (ab1ae6f) the gaps' own
    # movement (1.4e-6 to 3.3e-6) kept this pin green (/tmp/claude-octopus-plan7/RC/logs/r15_*.log).
    # The suite's sweep at a gap-free point ("bend_fringe_model selects SAD's hard-edge dipole fringe
    # ...", elements_tracking.jl) remains the second proof.
    # Plan step 8 (the owner's answer 10 (iii)): the coupled move and its coupled baseline were replaced by a
    # PER-KEY BASELINE (`_effectiveness_key_baseline`): the model is proved by the generic :exact -> :sad move
    # alone from a gap-free point of its own, so the deviation is the model's (the same point the coupled
    # baseline measured from, the same numbers: /tmp/claude-octopus-plan8/CV/eff_*.txt).
    @test all(get(r.metrics[:deviations], "$(k).bend_fringe_model", 0.0) > 0
              for k in (:drift, :quadrupole, :sextupole, :octupole, :multipole, :sbend))
    # The per-key baseline's tripwire: the pairs the contract proved from a baseline of their own
    # (`metrics[:key_baselines]`, recorded where the sweep used one) are exactly the pairs derived from the
    # registry, every registered kind whose schema declares a key with a rule (`_EFFECTIVENESS_KEY_BASELINES`),
    # enumerated here through `parameter_schema`; each is checked above `atol`, none rejected. Shown red on a
    # synthetic omission (the rule withdrawn: the six bend_fringe_model pairs REJECTED, the contract failed;
    # plan step 8's record).
    let O = Octopus
        derived = sort!([string(O._element_meta_or_nothing(T).kind, ".", key)
                         for T in registered_element_specs() if O._element_meta_or_nothing(T) !== nothing
                         for key in keys(O._EFFECTIVENESS_KEY_BASELINES) if haskey(parameter_schema(T), key)])
        @test !isempty(derived) && r.metrics[:key_baselines] == derived
        @test all(name -> get(r.metrics[:deviations], name, 0.0) > ElementParameterEffectivenessContract().atol, derived)
        @test isempty(intersect(derived, r.metrics[:rejected_names]))
        @test Set(derived) ⊇ Set("$(k).bend_fringe_model" for k in (:drift, :quadrupole, :sextupole, :octupole, :multipole, :sbend))
    end

    # What the contract does NOT decide has to be visible, and bounded
    # (2026-08-05_b audit, U4-2). 112 of 501 declared parameters used to be
    # dropped by two `continue`s that left no trace in metrics, under a message
    # reading "every declared element parameter reached the map" -- an unrun
    # check reported as a pass, in the file whose job is to forbid that.
    @test haskey(r.metrics, :unperturbable) && haskey(r.metrics, :rejected)
    @test r.metrics[:undecided] == r.metrics[:unperturbable] + r.metrics[:rejected]
    # Ratchet, like the floor above: these may only go DOWN — except by the
    # explicit, commented widening that registering a NEW KIND brings, since
    # each kind contributes its structurally unperturbable parameters. They
    # fell from 83/29 to 73/23 when the perturbation stopped being a single
    # guess and the constructor started arbitrating validity (U4-3), which
    # moved 16 parameters from undecided to checked -- 353 -> 369; 73 -> 74
    # on 2026-08-14 for thin_accelerating_cavity's one structural entry
    # (rejected stayed 23: its beta0/gamma0 are coupled-perturbed, not
    # rejected, per U14-4); 74 -> 42 on 2026-08-15, the `alternatives`
    # keystone moving 32 formerly-Symbol-shaped parameters into checked.
    # The U9-2 schema completion (2026-08-15) added 83 sweep entries and
    # moved NEITHER count: every new body-key entry is checked, none
    # undecided -- the working-point measurements in _LATTICE_BODY_PROBE's
    # comment are what made that true. 42 -> 41 on 2026-08-16 (U4-1):
    # aperture.shape moved to checked through its declared alternatives.
    # 41 -> 34 on 2026-10-20 (fix batch 2 unit C, F-171): the seven
    # misalign_convention entries above moved to checked.
    # The new task-only kind contributes one single-choice method and the
    # eight explicitly unsupported placement requests. Pin their names so
    # these additions cannot conceal a previously checked parameter's loss.
    @test Set(filter(startswith("phase_space_reset."), r.metrics[:unperturbable_names])) ==
          Set(["phase_space_reset.tracking_method"])
    @test Set(filter(startswith("phase_space_reset."), r.metrics[:rejected_names])) ==
          Set("phase_space_reset.$key" for key in Octopus._PLACEMENT_PARAM_KEYS)
    # A new kind adds its method declaration, not headroom for a lost numeric
    # check. Derive those rows by NAME; keep the old nonmethod holes explicit.
    # The distributed family adds corrector/rf_cavity/crab_cavity tracking_method
    # (35 -> 38 total, 30 -> 33 method declarations), with no new numeric hole.
    declared_method_rows = Dict("$(m.kind).tracking_method" => :tracking_method
        for T in registered_element_specs()
        for m in (Octopus._element_meta_or_nothing(T),)
        if m !== nothing && haskey(parameter_schema(T), :tracking_method) &&
           !haskey(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS, (m.kind, :tracking_method)))
    # The strong beams' two enums (gaussian_strong_beam.slice_method,
    # thin_strong_beam.virtual_drift) left this table on 2026-12-06 (plan
    # step 4, owner decision 18): their ParamMeta declares `alternatives`
    # derived from the tables their consumers validate against.
    nonmethod_rows = Dict(
        "gaussian_strong_beam.thin" => :no_candidate_for_type,
        "line.entries" => :no_candidate_for_type,
        "thin_strong_beam.covariance" => :no_candidate_for_type)
    expected_unperturbable = merge(declared_method_rows, nonmethod_rows)
    @test r.metrics[:unperturbable_reasons] == expected_unperturbable
    @test r.metrics[:unperturbable] == length(expected_unperturbable)

    # The new single-method declarations have no numeric neighbourhood. Their
    # selection still reaches the runtime and call dispatch, and a stored
    # unsupported method must be refused rather than silently defaulted. The
    # body-kick owners derive this family's membership (also used by device IR).
    ptc_method_owners = Set(Base.unwrap_unionall(m.sig).parameters[2]
        for m in methods(Octopus._ptc_body_kick))
    ptc_method_specs = [T for T in registered_element_specs()
        if runtime_type(T, Symplectic6DMap) in ptc_method_owners]
    @test Set(runtime_type(T, Symplectic6DMap) for T in ptc_method_specs) == ptc_method_owners
    method_probe = (0.002, 0.004, -0.003, 0.002, 0.004, 0.001)
    for T in ptc_method_specs
        m = Octopus.element_meta(T)
        spec = example_spec(T)
        @test supported_tracking_methods(T) == [Symplectic6DMap]
        @test r.metrics[:unperturbable_reasons]["$(m.kind).tracking_method"] === :tracking_method
        @test tracking_method(spec) isa Symplectic6DMap
        op = compile_runtime(spec)
        explicit = compile_runtime(spec, Symplectic6DMap())
        @test op.method isa Symplectic6DMap
        @test op(method_probe...) == Octopus.track_particle(Symplectic6DMap(), op, method_probe...)
        @test explicit(method_probe...) == op(method_probe...)
        @test op(method_probe...) != method_probe
        unsupported = m.friendly_constructor(; merge(copy(params(spec)),
            Dict{Symbol,Any}(:tracking_method => NonSymplectic6DMap()))...)
        @test_throws MethodError compile_runtime(unsupported)
    end
    # 23 -> 24 on 2026-11-22 (strong-beam stage-2 neighbour audit, U1-1): `thin_strong_beam.alpha` moved from an
    # inactive exemption to rejected, since a nonzero alpha beside the probe's covariance is now refused by name.
    @test r.metrics[:rejected] <= 24 + length(Octopus._PLACEMENT_PARAM_KEYS)

    # `:name` is CARRIED by every kind and consumed by none, so it is exempt
    # kind-independently rather than through thirty copies of one reason in
    # `inactive` -- each of which would need its own staleness bookkeeping
    # (2026-08-05_b audit, U15-12). Counted, not dropped: what the contract
    # does not decide has to be visible.
    @test r.metrics[:carried] == length(registered_element_specs())
    @test haskey(Octopus.CARRIED_ELEMENT_PARAMS, :name)
    # ... and the per-kind exemption it replaced is gone, or it would read as
    # stale forever.
    @test !haskey(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS, (:aperture, :name))
    @test r.metrics[:stale_exemptions] == 0

    # A CONSTRAINED pair was perturbed jointly, not one field at a time:
    # `beta0` and `gamma0` on :thin_rf_cavity were two views of one reference
    # energy, and the generic perturbation once "checked" beta0 by setting it to
    # 0.99 + 0.13 = 1.12 -- faster than light (2026-08-05_b audit, U14-4).
    # Since the API cleanup (owner decisions 4 and 6, 2026-12-05) the cavities
    # take ONE reference input, `gamma0`, and derive beta0 at compile, so there
    # is no pair to keep on a manifold: `beta0` is no parameter (no move is
    # offered for it), and `gamma0` moves alone, re-spelled on the strength
    # route from a voltage-built probe, staying a particle (gamma0 > 1).
    let probe = Dict{Symbol,Any}(:voltage => 12.0e6, :e0 => 275.0e9, :mc2 => PMASS_EV, :charge => 1)
        @test Octopus._perturb_coupled_overrides(:thin_rf_cavity, :beta0, probe) === nothing
        @test !haskey(Octopus.ELEMENT_META_BY_KIND[:thin_rf_cavity].parameters, :beta0)
        coupled = Octopus._perturb_coupled_overrides(:thin_rf_cavity, :gamma0, probe)
        @test coupled !== nothing && !isempty(coupled)
        for override in coupled
            @test !haskey(override, :beta0) && haskey(override, :gamma0) && haskey(override, :strength)
            @test override[:gamma0] > 1 && override[:gamma0] != reference_gamma(275.0e9, PMASS_EV)   # it really moves
        end
        # Ordinary parameters are untouched by the coupling hook.
        @test Octopus._perturb_coupled_overrides(:quadrupole, :k1,
                                                 Dict{Symbol,Any}()) === nothing
        @test Octopus._perturb_coupled_overrides(:thin_rf_cavity, :phase,
                                                 Dict{Symbol,Any}()) === nothing
    end

    # U4-3's three named holes, each verified directly rather than by counting.
    # (a) A placement parameter declares an INTEGER default of 0 with unit "m",
    #     so the old `Int(current)+1` perturbed it by one metre and seven kinds
    #     threw DomainError inside the map and were dropped as "consumed by
    #     definition". The physical candidate comes first now.
    pm = Octopus.parameter_schema(SBendSpec)
    @test first(Octopus._perturb_candidates(:y_offset, 0, pm[:y_offset])) == 1.0e-3
    # (b) `curved` declares a default of `nothing`, which the caller replaced
    #     with 0.0, sending it to the Real branch and `InexactError: Bool(0.13)`.
    #     drift/sbend/solenoid `curved` -- audit F17's parameter -- were never
    #     verified. Both booleans are offered, because at the drift probe's
    #     h = 0.05 it is `false` that moves the map, not `true`.
    @test true in Octopus._perturb_candidates(:curved, nothing, pm[:curved])
    @test false in Octopus._perturb_candidates(:curved, nothing, pm[:curved])
    # (c) `integrator_order` accepts only (2, 4), so the single 2 -> 3 guess was
    #     rejected on five kinds while the inactive table's entry for drift read
    #     as a claim that the others were checked.
    @test 4 in Octopus._perturb_candidates(:integrator_order, 2, pm[:integrator_order])
    # Every element kind that has a friendly constructor is now probed, either
    # explicitly or through its own curated example.
    # Tightened from <= 3 (2026-08-05 audit): the three kinds this pin was
    # giving headroom to were BROKEN probe baselines (no keyword constructor
    # form), silently skipped; they now have keyword forms, the contract
    # reports broken kinds as failures, and the honest count is zero.
    @test r.metrics[:skipped_kinds] == 0
    # Implied by `status === :passed`, like `:ignored` above (U17b-5). The
    # substantive pin in this block is `skipped_kinds == 0`, which is not.
    @test r.metrics[:broken_kinds] == 0

    # The contract must be able to fail, or it is decoration. The original
    # control here asserted `status in (:passed, :failed)`, which cannot
    # fail (2026-08-05 audit, U16-2); the real control empties the
    # documented-inactive allowlist, so a genuinely inert exempted parameter
    # must be REPORTED as a failure. The exemplar moved from drift.nst to
    # thin_strong_beam.klum on 2026-08-15: completing the body schemas
    # (U9-2) gave the drift probe kick content, a loaded drift genuinely
    # splits, and nst became CHECKED. The exemplar is NOT one of the marker
    # placement entries, and measurably cannot be: those exemptions exist
    # because the placement conjugation moves the LAST BIT while being
    # physically inert, so an actual sweep scores them consumed -- the
    # emptied-allowlist run reports only the parameters invisible to one
    # deterministic call, and klum (a luminosity-diagnostic input, never in
    # the coordinate map) is structurally permanent among them.
    let bad = ElementParameterEffectivenessContract(
            inactive=empty(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS))
        r = validate(bad)
        @test r.status === :failed
        @test occursin("thin_strong_beam.klum", r.message)
    end
    @test haskey(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS, (:thin_strong_beam, :klum))
    # ... and the retired drift exemptions are really retired: an exemption
    # for an effective parameter would keep excusing it forever, silently.
    @test !haskey(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS, (:drift, :nst))
    @test !haskey(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS, (:drift, :integrator_order))
    # ... and so are the twelve placement rows the six-DOF probe falsified (F-107, fix batch 2): every
    # transverse offset of the thin kick kinds and the thin RF cavity, and the boosts' vertical offsets, are
    # swept now. With the placement wrap skipped for every kind the sweep names them (measured: 0 of the 12
    # named while exempt, all 12 after).
    for kind_ in (:thin_dipole, :hkicker, :vkicker, :kicker, :thin_rf_cavity), key_ in (:x_offset, :y_offset)
        @test !haskey(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS, (kind_, key_))
    end
    @test !haskey(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS, (:lorentz_boost, :y_offset))
    @test !haskey(Octopus.DEFAULT_INACTIVE_ELEMENT_PARAMS, (:rev_lorentz_boost, :y_offset))

    # U4-1 (2026-08-16): the aperture half can now FAIL. The old probe killed
    # its particle, `NaN <= atol` is false, and all 11 aperture parameters
    # fell through both comparisons into "checked" whatever the map did --
    # the row's directly-verified cannot-fail state. Re-running the sweep
    # WITH that killing probe must now report the limits as
    # declared-but-ignored: the NaN-aware `_probe_deviation` reads both-NaN
    # as UNCHANGED, and a dead baseline gives every perturbation the same
    # six NaNs.
    let probes = merge(copy(Octopus.DEFAULT_ELEMENT_PARAM_PROBES),
                       Dict{Symbol,Any}(:aperture => (shape=:ellipse,
                           x_limit=1.0e-4, y_limit=2.0e-4, dx=1.0e-5, dy=2.0e-5)))
        r = validate(ElementParameterEffectivenessContract(probes=probes))
        @test r.status === :failed
        @test occursin("aperture.x_limit", r.message)
    end
    # The comparator at its three corners: both-NaN is unchanged, an
    # alive/dead flip is a definite change, finite pairs compare as before.
    @test Octopus._probe_deviation((NaN, NaN, NaN, NaN, NaN, NaN),
                                   (NaN, NaN, NaN, NaN, NaN, NaN)) == 0.0
    @test Octopus._probe_deviation((1.0, NaN, 0.0, 0.0, 0.0, 0.0),
                                   (1.0, 2.0, 0.0, 0.0, 0.0, 0.0)) == Inf
    @test Octopus._probe_deviation((1.5, 2.0), (1.0, 2.0)) == 0.5
    # And the survivable corner probe really survives -- the flip evidence
    # above is only evidence because the baseline lives.
    let p = Octopus.DEFAULT_ELEMENT_PARAM_PROBES[:aperture]
        probe = merge((; p...), Octopus._PLACEMENT_PROBE_DOF)
        out = compile_runtime(ApertureSpec(; probe...))(2.3e-3, 4.1e-4, -1.7e-3,
                                                        -3.2e-4, 1.5e-3, 9.0e-4)
        @test all(isfinite, out)
    end

    # The two undecided buckets are NAMED and classified, not counted
    # (2026-10-18 audit, F-111): a reader of the pass message could not tell a
    # tracking-method declaration from an enum parameter whose legal values the
    # schema never declared, and the ratchets above pin the SIZE of the blind
    # spot, not its membership. The names and the reason each pair could not
    # be perturbed are in the metrics; the message states them by reason.
    # A FRESH result under its own name: the `let` blocks above reassign the
    # testset's `r` to their failing runs (the emptied allowlist, the killing
    # probe), which is what the first draft of this block read (0.1 s after
    # the warm-up above; the suite's 25 s on this contract is compile).
    r0 = validate(ElementParameterEffectivenessContract())
    @test r0.status === :passed
    @test sort(r0.metrics[:unperturbable_names]) == sort(collect(keys(r0.metrics[:unperturbable_reasons])))
    @test length(r0.metrics[:unperturbable_names]) == r0.metrics[:unperturbable]
    @test sort(r0.metrics[:rejected_names]) == sort(collect(keys(r0.metrics[:rejected_reasons])))
    @test length(r0.metrics[:rejected_names]) == r0.metrics[:rejected]
    @test all(in((:tracking_method, :undeclared_alternatives, :rule_or_object_tuple, :no_candidate_for_type)),
              values(r0.metrics[:unperturbable_reasons]))
    # the tracking-method declarations, DERIVED: every kind whose schema
    # carries one and whose row is not exempt (the marker's is)
    @test Set(name for (name, why) in r0.metrics[:unperturbable_reasons] if why === :tracking_method) ==
          Set(keys(declared_method_rows))
    # the audit's blind spot BY NAME: a Symbol parameter whose ParamMeta
    # declares no `alternatives` has no road into the sweep. The two the
    # audit named (gaussian_strong_beam.slice_method and
    # thin_strong_beam.virtual_drift) declare them since 2026-12-06 (plan
    # step 4: SLICE_METHODS and keys(_VIRTUAL_DRIFT_TYPES), the tables their
    # consumers validate against) and are CHECKED below; the list is empty,
    # and any name here is a new undeclared enum, to be declared, never
    # appended.
    @test r0.metrics[:undeclared_alternatives] == String[]
    @test Octopus.SLICE_METHODS == parameter_schema(ElementSpec{:gaussian_strong_beam})[:slice_method].alternatives
    @test Tuple(keys(Octopus._VIRTUAL_DRIFT_TYPES)) ==
          Tuple(parameter_schema(ElementSpec{:thin_strong_beam})[:virtual_drift].alternatives)
    for name in ("gaussian_strong_beam.slice_method", "thin_strong_beam.virtual_drift")
        @test haskey(r0.metrics[:deviations], name)
        @test get(r0.metrics[:deviations], name, 0.0) > r0.metrics[:weak_evidence_floor]
        @test !haskey(r0.metrics[:unperturbable_reasons], name)
        @test !haskey(r0.metrics[:rejected_reasons], name)
    end
    # Existing kinds refuse these candidates in their constructors. A
    # task-only reset refuses unsupported geometry at runtime compilation;
    # derive exactly that new partition rather than weakening the old pin.
    task_only_placements = Set("$(kind(T)).$(key)" for T in registered_element_specs()
        for key in Octopus._PLACEMENT_PARAM_KEYS if Octopus._requires_tracking_task(T))
    @test all(startswith(reason, name in task_only_placements ? "compile_or_map:" : "constructor:")
              for (name, reason) in r0.metrics[:rejected_reasons])
    @test !occursin("undeclared alternatives", r0.message)

    # Every candidate runs and the LARGEST movement is the evidence (2026-10-18
    # audit, F-112): the loop used to break at the first bit that moved, before
    # the scale-correct x1.37 candidate was tried, so `thin_rf_cavity.frequency`
    # (4.008e8 Hz) was credited by +0.13 Hz at 1.2e-16 and `multipole.k5` by
    # 2.8e-17; and a roll on an ISOTROPIC probe (the strong beams' round
    # example, the chromaticity kick's xi = (1, 1)) credited `tilt` on the
    # conjugation's roundoff. The per-parameter evidence is published, and what
    # moved only below the weak-evidence floor is listed, never silently
    # credited as if it were physics.
    @test haskey(r0.metrics, :deviations) && length(r0.metrics[:deviations]) == r0.metrics[:checked]
    @test all(d -> d > 0.0, values(r0.metrics[:deviations]))          # checked means moved (atol = 0)
    @test r0.metrics[:weak_evidence_floor] == ElementParameterEffectivenessContract().weak_evidence_floor == 1.0e-12
    weak = r0.metrics[:weak_evidence]
    @test weak isa Dict && all(d -> 0.0 < d < r0.metrics[:weak_evidence_floor], values(weak))
    @test issubset(keys(weak), keys(r0.metrics[:deviations]))
    @test r0.metrics[:weak_evidence_count] == length(weak)
    # the pairs the audit listed as credited on roundoff that a scale-correct
    # candidate or an anisotropic probe makes PHYSICAL (measured at or above
    # the floor on the fixed tree; the values are in the unit CT report)
    for name in ("thin_rf_cavity.frequency", "thin_accelerating_cavity.frequency",
                 "chromaticity_kick.tilt", "thin_strong_beam.tilt", "gaussian_strong_beam.tilt",
                 "multipole.k4", "multipole.k4s", "thin_multipole.k4l", "thin_multipole.k4sl")
        @test r0.metrics[:deviations][name] >= r0.metrics[:weak_evidence_floor]
    end
    # ... and the aperture's five boundary-relative rows stay weak by
    # construction (their shifts are O(px dz, theta^2) ~ 1e-5 against margins
    # of 1.3e-4, as the probe's comment derives) and are therefore LISTED
    for name in ("aperture.z_offset", "aperture.x_pitch", "aperture.y_pitch")
        @test haskey(weak, name)
    end
    @test isempty(weak) || occursin("weak evidence", r0.message)
end
end # _lane_gate("Element parameter effectiveness")
if _lane_gate("Solver option effectiveness")
@testset "Solver option effectiveness" begin
    # The solver-level analogue. Element parameters had a mechanical sweep and
    # solver options did not, which is how GaussianPICPoissonSolver came to
    # discard every CUDAPICLaunchConfig and the inherited policy thread count
    # while configuration_report called them resolved.
    r = validate(SolverOptionEffectivenessContract())
    # `:skipped` only without a GPU -- see U18-3 note below. Without a GPU the
    # contract's CPU half ran (a CPU failure returns `:failed` before any
    # `:skipped`) and its device half did not: the summary says so instead of
    # recording the unrun leg as a pass (2026-10-18 audit F-218/U35-4; the
    # `status === :passed || (status === :skipped && !CUDA_TESTS_ACTIVE)` form
    # printed a GPU-less run byte for byte like a real one).
    if CUDA_TESTS_ACTIVE
        @test r.status === :passed
    else
        @test r.status === :skipped
        @test_skip "CUDA device not available: the device half of the solver-option contract did not run"
    end
    @test r.metrics[:cpu_options_checked] > 60
    # The device half must keep checking an option the CPU ALSO reads. When
    # the CPU soft-Gaussian learned `batch_mode` (2026-09-04) a filter keyed
    # on CPU-invisibility silently dropped it from this half, and the count
    # barely moved; the same day PIC and Gaussian-PIC followed. Derive the
    # set of both-backend execution options from the schemas and require the
    # device count to cover them on top of the CUDA-only ones.
    if CUDA_TESTS_ACTIVE
        both = 0
        alts = Octopus._default_solver_option_alternatives()
        for T in Octopus._solver_contract_types(), (name, meta) in pairs(solver_option_schema(T))
            CPUThreadsBackend in meta.supported_backends &&
                Octopus.CUDABackend in meta.supported_backends &&
                Octopus._solver_option_is_execution(meta) &&
                !haskey(Octopus.DEFAULT_INACTIVE_SOLVER_OPTIONS, (nameof(T), name)) &&
                haskey(get(alts, nameof(T), Dict{Symbol,Any}()), name) &&
                (both += 1)
        end
        # Anti-vacuity: the three solvers whose `batch_mode` both backends read.
        @test both >= 3
        @test r.metrics[:cuda_options_checked] == r.metrics[:cuda_only_options] + both
    else
        @test_skip "CUDA device not available: the device option count is not checked (2026-10-18 audit F-213/U32-7)"
    end

    # Every declared option must be judged or exempted with a reason; an option
    # with neither fails, so the tables cannot fall behind the schema.
    let alts = copy(Octopus._default_solver_option_alternatives())
        alts[:SpectralPoissonSolver] = Dict{Symbol,Any}()
        bad = validate(SolverOptionEffectivenessContract(alternatives=alts))
        @test bad.status === :failed
        @test occursin("no declared alternative", bad.message)
    end

    # An alternative equal to the probe's own value would compare a solver
    # against itself and pass vacuously. (The guard judges the BASELINE value
    # since fix batch 4b, F-109 -- the probe's value here, the schema default
    # in the testset below -- and names which it was.)
    let alts = copy(Octopus._default_solver_option_alternatives())
        alts[:GaussianPICPoissonSolver] =
            merge(alts[:GaussianPICPoissonSolver], Dict{Symbol,Any}(:deposit_method => :TSC))
        bad = validate(SolverOptionEffectivenessContract(alternatives=alts))
        @test bad.status === :failed
        @test occursin("GaussianPICPoissonSolver.deposit_method declares an alternative equal to its baseline value", bad.message)
        @test occursin("its own probe value", bad.message)
    end
end
end # _lane_gate("Solver option effectiveness")
@testset "Solver option effectiveness: baseline-equal alternatives, NaN slots and the configuration dump (F-109, F-110, F-113)" begin
    # F-109: the vacuity guard compares a declared alternative with the
    # BASELINE its half runs against -- the probe's value when the probe sets
    # the option, the schema default it leaves in place otherwise -- on every
    # process, CUDA-only options included. Until this fix it compared with the
    # probe's value only, so an alternative equal to a default the probe did
    # not set compared the solver against itself and counted as checked
    # (measured on the unfixed tree with `batch_mode => :wavefront`: no guard
    # message, the option "checked"). Every other option is given no
    # alternative here, so the sweep refuses each without a collision and the
    # four baselines are the only runs.
    let alts = Dict{Symbol,Any}(nameof(T) => Dict{Symbol,Any}() for T in Octopus._solver_contract_types())
        @test !haskey(Octopus._default_solver_option_probes()[:PICPoissonSolver], :batch_mode)
        @test PICPoissonSolver().batch_mode === :wavefront
        alts[:PICPoissonSolver] = Dict{Symbol,Any}(:batch_mode => :wavefront)
        bad = validate(SolverOptionEffectivenessContract(n_particles=16, alternatives=alts))
        @test bad.status === :failed
        @test occursin("PICPoissonSolver.batch_mode declares an alternative equal to its baseline value", bad.message)
        @test occursin("schema default", bad.message)
        # a CUDA-only option is guarded on this process too, device or not
        @test PICPoissonSolver().cuda_async === true
        @test !(CPUThreadsBackend in solver_option_schema(PICPoissonSolver).cuda_async.supported_backends)
        alts[:PICPoissonSolver] = Dict{Symbol,Any}(:cuda_async => true)
        bad_cuda = validate(SolverOptionEffectivenessContract(n_particles=16, alternatives=alts))
        @test bad_cuda.status === :failed
        @test occursin("PICPoissonSolver.cuda_async declares an alternative equal to its baseline value", bad_cuda.message)
    end

    # F-110: `_solver_contract_spread` propagated NaN through `max`, and the
    # device half's `spread > cuda_floor` is false for NaN, so an option that
    # turned a coordinate into NaN passed "must not move" and a NaN in a
    # calibration baseline made the floor NaN (measured on the unfixed tree:
    # `NaN false NaN`). The rule is `_probe_deviation`'s (U4-1): a slot where
    # both sides are NaN is unchanged, a NaN against a finite value is a
    # definite change (Inf), finite pairs compare as before; a floor that
    # cannot be calibrated is `nothing`, which the device half fails by name.
    @test Octopus._solver_contract_spread(([1.0, NaN], [1.0]), ([1.0, 2.0], [1.0])) == Inf
    @test Octopus._solver_contract_spread(([1.0], [NaN]), ([1.0], [1.0])) == Inf
    @test Octopus._solver_contract_spread(([NaN, 1.0], [NaN]), ([NaN, 1.0], [NaN])) == 0.0
    @test Octopus._solver_contract_spread(([1.0, 2.0], [3.0]), ([1.0, 2.0 * (1 + 1e-6)], [3.0])) ≈ 1e-6 rtol=1e-5
    let a = ([1.0, 2.0], [3.0])
        @test Octopus._solver_contract_cuda_floor(a, a) == 1.0e-10          # a repeatable baseline floors at the repository's class
        @test Octopus._solver_contract_cuda_floor(a, ([1.0, 2.0 * (1 + 1e-6)], [3.0])) ≈ 1e-4 rtol=1e-5   # 100x the repeat spread
        @test Octopus._solver_contract_cuda_floor(a, ([1.0, NaN], [3.0])) === nothing   # a NaN disagreement calibrates nothing
        @test Octopus._solver_contract_cuda_floor(([NaN, 2.0], [3.0]), ([NaN, 2.0], [3.0])) == 1.0e-10   # both-NaN agrees
    end

    # F-113: the `:configuration` branch of `_solver_contract_receipt_carries`
    # read the requested value back out of the `:solver_runtime` receipt -- a
    # dump of the solver object under test -- a circular acceptance path,
    # dormant only because no execution option named that consumer. The branch
    # is gone (measured on the unfixed tree: `true` from a dump), and the
    # contract refuses by name an execution or performance option whose
    # declared consumer is `:solver_runtime` unless an `inactive` row covers it.
    dump = [Octopus.ExecutionAuditReceipt(:solver_runtime, Octopus.CUDABackend,
                                          (solver=:PICPoissonSolver, configuration=(cuda_async=false,)))]
    @test !Octopus._solver_contract_receipt_carries(dump, :solver_runtime, :cuda_async, false, Octopus.CUDABackend)
    direct = [Octopus.ExecutionAuditReceipt(:cuda_pic_algorithm, Octopus.CUDABackend,
                                            (batch_mode=:wavefront, cuda_async=false))]
    @test Octopus._solver_contract_receipt_carries(direct, :cuda_pic_algorithm, :cuda_async, false, Octopus.CUDABackend)
    @test !Octopus._solver_contract_receipt_carries(direct, :cuda_pic_algorithm, :cuda_async, false, CPUThreadsBackend)   # the backend filter (U12-13)
    exec_meta(; kw...) = Octopus.SolverOptionMeta(Bool, false, "probe"; category=:execution, kw...)
    @test Octopus._solver_contract_circular_consumer(exec_meta())                         # `consumer` defaults to :solver_runtime
    @test Octopus._solver_contract_circular_consumer(exec_meta(category=:performance))
    @test !Octopus._solver_contract_circular_consumer(exec_meta(consumer=:cuda_pic_algorithm))
    @test !Octopus._solver_contract_circular_consumer(Octopus.SolverOptionMeta(Bool, false, "probe"; category=:numerical))
    # the schema sweep: no non-exempt execution or performance option of any
    # concrete solver names the dump as its consumer
    circular = ["$(nameof(T)).$(name)" for T in Octopus._solver_contract_types()
                for (name, meta) in pairs(solver_option_schema(T))
                if Octopus._solver_contract_circular_consumer(meta) &&
                   !haskey(Octopus.DEFAULT_INACTIVE_SOLVER_OPTIONS, (nameof(T), name))]
    @test isempty(circular)
end
@testset "ParamMeta alternatives derive Symbol perturbations" begin
    # The keystone (2026-08-15): declared alternatives are the schema's
    # machine-readable enum, and the effectiveness contract derives its
    # perturbations from them -- the road to every Symbol/flag parameter,
    # which has no numeric neighbourhood (U4-12).
    pm = Octopus.parameter_schema(ElementSpec{:sbend})
    @test pm.misalign_convention.alternatives == (:bmad, :madx)
    @test Octopus._perturb_candidates(:misalign_convention, :bmad,
                                      pm.misalign_convention) == (:madx,)
    # the current value is excluded, not re-offered
    @test Octopus._perturb_candidates(:fringe, :all, pm.fringe) ==
          (:none, :multipole, :soft_quad)
    @test Octopus._perturb_candidates(:bend_model, :exact, pm.bend_model) ==
          (:drift_kick,)
    # declared alternatives REPLACE the generic rule for any value type, so
    # they also serve Real parameters whose only falsifiable moves are
    # specific values (the U4-1 direction)
    realmeta = ParamMeta(default=1.0, alternatives=(0.25, 4.0))
    @test Octopus._perturb_candidates(:whatever, 1.0, realmeta) == (0.25, 4.0)
    # no declaration: the generic rules stand, and a bare Symbol still has
    # no candidates
    plain = ParamMeta(default=:x)
    @test Octopus._perturb_candidates(:whatever, :x, plain) == ()
    # the U4-12 observable itself: with all six placement DOF, the two
    # conventions produce genuinely different maps on a quadrupole
    kw = merge((; Octopus.DEFAULT_ELEMENT_PARAM_PROBES[:quadrupole]...),
               Octopus._PLACEMENT_PROBE_DOF)
    mk(conv) = compile_runtime(QuadrupoleSpec(; kw..., misalign_convention=conv))
    u = (2.3e-3, 4.1e-4, -1.7e-3, -3.2e-4, 1.5e-3, 9.0e-4)
    @test collect(mk(:bmad)(u...)) != collect(mk(:madx)(u...))
end
@testset "The validators check every key: declared defaults beyond the example, discrete defaults in their alternatives, runtime maps against method lists, free text non-empty, placement entries against the one table, a method-less kind's answers, policy defaults against constructed policies" begin
    # 2026-10-18 comprehensive audit, fix batch 2 unit C (F-168, F-169, F-171,
    # F-172, F-174). Every injection below validated CLEAN on main b9c1253;
    # the unit's probe log quotes each MISSED verdict beside the fixed tree's
    # CAUGHT (result/fix_batch2_2026_10_20/probes/C/{unfixed,fixed}_validators.log).
    # Each registry mutation is restored in a `finally` and the registry is
    # re-validated at the end, as the K3/K6 controls above do.
    rebuild(m; parameters=m.parameters, runtime_types=m.runtime_types,
            runtime_variants=m.runtime_variants, variant_examples=m.variant_examples,
            tracking_methods=m.tracking_methods, description=m.description,
            keywords=m.keywords, construction_help=m.construction_help, example=m.example) =
        Octopus.ElementMeta(m.kind, m.spec_type, m.friendly_constructor, m.runtime_type,
                            runtime_types, runtime_variants, variant_examples,
                            description, keywords, tracking_methods,
                            m.contracts, m.analyses, parameters, example, construction_help,
                            m.rng_consumer,   # the stream class kept (R8b, 2026-11-26)
                            m.stored_kernel_of)   # the stored-kernel declaration kept (API cleanup, 2026-12-05)
    withmeta(p; required=p.required, unit=p.unit, default=p.default, meaning=p.meaning,
             alternatives=p.alternatives, type=p.type) =
        ParamMeta(required, unit, default, meaning, alternatives, type)   # the declared type kept (R8d, 2026-11-26)
    function with_replaced_meta(f, kind, newmeta)
        old, registry_saved = Octopus.ELEMENT_META_BY_KIND[kind], _element_registry_state()
        try
            Octopus.ELEMENT_META_BY_KIND[kind] = newmeta
            Octopus.ELEMENT_META_BY_SPEC_TYPE[old.spec_type] = newmeta
            old.friendly_constructor === nothing ||
                (Octopus.ELEMENT_META_BY_FRIENDLY_TYPE[old.friendly_constructor] = newmeta)
            f()
        finally
            _restore_element_registry!(registry_saved)
        end
    end
    naming(r, words...) = filter(e -> all(w -> occursin(w, e), words), r.errors)
    drift = Octopus.ELEMENT_META_BY_KIND[:drift]
    quad = Octopus.ELEMENT_META_BY_KIND[:quadrupole]
    line = Octopus.ELEMENT_META_BY_KIND[:line]

    @testset "runtime variant declarations have independent failing controls" begin
        linear = Octopus.ELEMENT_META_BY_KIND[:linear6d]
        @test runtime_variants(:linear6d, Symplectic6DMap) == (Linear6D, ParticleLinear6D)
        rows = runtime_examples(:linear6d)
        @test Set(row.runtime for row in rows) == Set((Linear6D, ParticleLinear6D))
        missing = copy(linear.variant_examples)
        delete!(missing, ParticleLinear6D)
        with_replaced_meta(:linear6d, rebuild(linear; variant_examples=missing)) do
            result = validate_element_metadata()
            @test !result.passed
            @test !isempty(naming(result, "ParticleLinear6D", "needs a representative"))
        end
        wrong = copy(linear.variant_examples)
        wrong[ParticleLinear6D] = linear.example
        with_replaced_meta(:linear6d, rebuild(linear; variant_examples=wrong)) do
            result = validate_element_metadata()
            @test !result.passed
            @test !isempty(naming(result, "ParticleLinear6D", "representative compiles"))
        end
        absent_default = copy(linear.runtime_variants)
        absent_default[Symplectic6DMap] = (ParticleLinear6D,)
        with_replaced_meta(:linear6d, rebuild(linear; runtime_variants=absent_default)) do
            result = validate_element_metadata()
            @test !result.passed
            @test !isempty(naming(result, "default runtime", "absent"))
        end
        restored = validate_element_metadata()
        @test restored.passed
        @test restored.runtime_variant_pairs == restored.runtime_variants_checked
        @test restored.runtime_variant_pairs > 0
        # A row's method reaches the executable probe, not only compilation.
        # Excitation is disabled: the original Radiation method damps, while
        # the selected Diffusion method is exactly inert. Retaining the
        # original representative's method therefore fails the identity pin.
        representative = LumpedRadSpec(damping_turns=(4.0, 5.0, 6.0),
                                        is_excitation=false)
        method_probe = Octopus._runtime_variant_probe_spec(representative, Diffusion6DMap)
        q = (0.002, 0.001, -0.003, 0.002, 0.004, -0.001)
        diffusion = Octopus._element_metadata_probe(method_probe, q)
        @test diffusion == collect(q)
        @test Octopus._element_metadata_probe(representative, q) != diffusion
        @test tracking_method(representative) isa Radiation6DMap
    end

    # F-168 (a), the real tree: EVERY declared default compared, none skipped.
    # The old `haskey(base, key)` gate compared 77 of 608; the identity below
    # is what a skip breaks, and the pair count may only grow, except where a
    # declared default was a lie (2026-10-20: 607, the 608 less `line.L`, which
    # declares no default now because `BeamLine` refuses one on every base;
    # 2026-10-22: 599, fix batch 3 unit H having removed the eight literal
    # defaults of the Linear6D optics parameters that the constructor never
    # applied -- the exit parameters follow their entrance partners by the rule
    # the schema states, the entrance parameters declare none -- so a default
    # the code does not read is no longer declared; the gate of batch 3b found
    # this ratchet at 607).
    r = validate_element_metadata()
    @test r.passed
    # 599 -> 610 on 2026-10-29: the reset kind's eleven defaults are
    # exercised through its task lifecycle, including exact restoration.
    @test r.default_pairs >= 610
    @test r.defaults_checked == r.default_pairs
    # The weaker base (the example's required parameters alone) is used exactly
    # where the constructor refuses the declared default beside the example --
    # the two-spellings refusals -- and that is re-derived here rather than
    # hand-listed: each listed key's declared default IS refused beside its
    # example, and the list is not empty (the folded strength sugar is).
    @test !isempty(r.defaults_on_required_base)
    for (kind, key) in r.defaults_on_required_base
        m = Octopus.ELEMENT_META_BY_KIND[kind]
        p = Dict{Symbol,Any}(Octopus.params(m.example))
        p[key] = m.parameters[key].default
        @test_throws ArgumentError m.friendly_constructor(; p...)
    end
    # F-168 (b), the gate shown open, together with F-171 and F-172 on one
    # lying drift: `h` is absent from the drift example (the old gate never
    # compared it; its default moved to 1), `misalign_convention` defaults to
    # a value outside (:bmad, :madx), `x_offset` lost the table's unit and
    # `y_offset` the table's default, `L` has no meaning, the runtime map
    # carries a method the list does not, the description and the keywords
    # are empty.
    @test !haskey(Octopus.params(drift.example), :h)
    let rt = copy(drift.runtime_types)
        rt[Damping6DMap] = first(values(drift.runtime_types))
        liar = rebuild(drift;
            parameters=merge(drift.parameters, (
                # h = 1 on the example's L = 0.5: a curved drift the compile
                # accepts (|h L| = 0.5 < pi/2) and a map that differs from the
                # straight one. It was 6 until fix batch 3b (2026-10-22): unit H's
                # quarter-turn refusal (F-167) then refused the injected default
                # at compile instead of compiling it to a different map, and the
                # gate found this testset asserting the old shape.
                h=withmeta(drift.parameters.h; default=1),
                misalign_convention=withmeta(drift.parameters.misalign_convention; default=:elegant),
                x_offset=withmeta(drift.parameters.x_offset; unit=""),
                y_offset=withmeta(drift.parameters.y_offset; default=1),
                L=withmeta(drift.parameters.L; meaning=""))),
            runtime_types=rt, description="", keywords=Symbol[])
        with_replaced_meta(:drift, liar) do
            r = validate_element_metadata()
            @test !r.passed
            @test !isempty(naming(r, "drift", " h ", "different map"))
            @test !isempty(naming(r, "drift", "misalign_convention", "outside its alternatives"))
            @test !isempty(naming(r, "drift", "x_offset", "_PLACEMENT_PARAMS"))
            @test !isempty(naming(r, "drift", "y_offset", "_PLACEMENT_PARAMS"))
            @test !isempty(naming(r, "drift", " L ", "empty meaning"))
            @test !isempty(naming(r, "drift", "Damping6DMap", "does not declare it"))
            @test !isempty(naming(r, "drift", "empty description"))
            @test !isempty(naming(r, "drift", "no physics keywords"))
            # The injected `:elegant` is refused by the constructor itself since
            # the hygiene batch (U31-6: an invalid convention is refused at
            # construction whether or not an offset is set, where the inactive
            # path used to accept it and compile the default map), so that ONE
            # pair is reported, by name, and left unchecked ...
            @test !isempty(naming(r, "drift", "misalign_convention", "constructor refuses", "not a misalignment convention"))
            # ... and the real defaults the lie left alone still compare clean.
            @test r.defaults_checked == r.default_pairs - 1
        end
    end
    # The docstring's own discriminating example, `quadrupole.nst`, is absent
    # from the quadrupole example and was therefore never compared; and a
    # folded sugar key (`k1`, refused beside the example's `kn`) is compared on
    # the required-only base rather than skipped.
    @test !haskey(Octopus.params(quad.example), :nst)
    with_replaced_meta(:quadrupole, rebuild(quad; parameters=merge(quad.parameters, (
            nst=withmeta(quad.parameters.nst; default=7),
            k1=withmeta(quad.parameters.k1; default=3))))) do
        r = validate_element_metadata()
        hits = naming(r, "quadrupole", "nst", "different map")
        @test !isempty(hits) && !any(e -> occursin("required parameters alone", e), hits)
        @test !isempty(naming(r, "quadrupole", "k1", "different map", "required parameters alone"))
    end
    # A declared default nothing can pass is an error, not a skip: the very
    # entry the live registry carried (`line.L = 0.0`, refused by `BeamLine`
    # on every base) and corrected in this batch.
    with_replaced_meta(:line, rebuild(line; parameters=merge(line.parameters, (
            L=withmeta(line.parameters.L; default=0.0),)))) do
        r = validate_element_metadata()
        @test !isempty(naming(r, "line", " L ", "refuses", "metadata lie"))
    end
    @test line.parameters.L.default === nothing
    # The numeric exemption of the alternatives rule, stated: the aperture's
    # limits default to Inf against shrunken perturbation values (U4-1).
    @test Octopus.parameter_schema(ApertureSpec).x_limit.default == Inf
    @test !(Inf in Octopus.parameter_schema(ApertureSpec).x_limit.alternatives)

    # F-172: an emptied method list over an intact runtime map is refused too
    # (the map is what compile_runtime executes).
    with_replaced_meta(:drift, rebuild(drift; tracking_methods=DataType[])) do
        r = validate_element_metadata()
        @test !isempty(naming(r, "drift", "Symplectic6DMap", "does not declare it"))
    end

    # F-171, the real tree: every kind's placement entries agree with
    # `_PLACEMENT_PARAMS` in everything but the meaning. 13 kinds had copied
    # them by hand and 79 copies had drifted -- every unit lost, and the seven
    # thin kinds' and kickers' `misalign_convention` without the alternatives
    # the effectiveness contract derives its Symbol perturbations from.
    for T in registered_element_specs()
        schema = Octopus.parameter_schema(T)
        isempty(keys(schema)) && continue
        for key in Octopus._PLACEMENT_PARAM_KEYS
            @test haskey(schema, key)
            haskey(schema, key) || continue
            entry, ref = schema[key], Octopus._PLACEMENT_PARAMS[key]
            @test (entry.required, entry.unit, entry.default, entry.alternatives) ==
                  (ref.required, ref.unit, ref.default, ref.alternatives)
        end
    end
    # The consumer this was about: the convention is perturbable on those
    # kinds now, from the table's alternatives (the candidate rule returned
    # `()` for a Symbol without alternatives).
    for ctor in (ThinDipoleSpec, ThinMultipoleSpec, ThinQuadrupoleSpec, ThinSextupoleSpec,
                 HKickerSpec, VKickerSpec, KickerSpec)
        pm = Octopus.parameter_schema(ctor).misalign_convention
        @test pm.alternatives == (:bmad, :madx)
        @test Octopus._perturb_candidates(:misalign_convention, :bmad, pm) == (:madx,)
    end
    # And `element_help` prints the table's unit on a kind that declares its
    # own meaning.
    let io = IOBuffer()
        element_help(:sbend; io=io)
        text = String(take!(io))
        @test occursin(r"- y_offset \(optional; type=Real; unit=m; default=0; misalignment", text)   # type= since 2026-11-26 (R8d)
    end

    # F-174: a kind that declares no tracking method answers none. The line
    # answered `Symplectic6DMap()` from both `tracking_method` and
    # `default_method` while `compile_runtime(line, Symplectic6DMap())` refused
    # the request (K8 above).
    let bl = BeamLine("L", DriftSpec(L=1.0))
        @test isempty(supported_tracking_methods(ElementSpec{:line}))
        @test_throws ArgumentError tracking_method(bl)
        @test_throws ArgumentError default_method(ElementSpec{:line})
        @test compile_runtime(bl) isa Octopus.CompositeLine     # the one-argument compile is untouched
        # a stored method still wins over the fallback, and the fallback still
        # answers for a kind that declares methods
        @test tracking_method(DriftSpec(L=1.0, tracking_method=Symplectic6DMap())) isa Symplectic6DMap
        @test default_method(ElementSpec{:drift}) isa Symplectic6DMap
        @test default_method(ElementSpec{:aperture}) isa NonSymplectic6DMap   # a kind's own override
    end
    # ... and the validator holds every kind to it: a method-less kind whose
    # example answers a method is refused by name.
    registry_saved = _element_registry_state()
    try
        Octopus.register_element_meta!(Octopus.ElementMeta(;
            kind=:c_methodless, spec_type=ElementSpec{:c_methodless},
            description="probe", keywords=[:placeholder], construction_help="probe",
            example=ElementSpec{:c_methodless}(Dict{Symbol,Any}(:tracking_method => Symplectic6DMap()))))
        r = validate_element_metadata()
        @test !isempty(naming(r, "c_methodless", "declares no tracking method",
                              "tracking_method(example)", "answers Symplectic6DMap"))
    finally
        _restore_element_registry!(registry_saved)
    end
    @test validate_element_metadata().passed      # registry restored

    # F-169: the policy defaults are compared with CONSTRUCTED default
    # policies, so a keyword-default drift on the CPU and the CUDA
    # constructors is refused by name -- both passed the validator (with the
    # legacy GPU policy's, whose type and check were removed in the API
    # cleanup, owner decision 6, 2026-12-05) when the schema was compared with
    # literal copies of itself. In a CHILD
    # PROCESS, like the two validator controls below: redefining a keyword
    # constructor on `Octopus` is a session-wide edit. The project is the
    # package's own directory, which is the same answer under `Pkg.test` and
    # under a runner that includes this block as a string.
    let root = pkgdir(Octopus)
        script = """
            using Octopus
            using Octopus: validate_configuration_metadata
            refused(words...) = begin
                caught = try
                    validate_configuration_metadata()
                    ""
                catch err
                    sprint(showerror, err)
                end
                all(w -> occursin(w, caught), words)
            end
            println("CLEAN ", validate_configuration_metadata())
            @eval Octopus CPUThreadsExecutionPolicy(; threads=1, turn_value_buffer=0) =
                CPUThreadsExecutionPolicy(threads, turn_value_buffer)
            println("CPU-DRIFT-REFUSED ", refused("CPU policy metadata threads default"))
            @eval Octopus CPUThreadsExecutionPolicy(; threads=:auto, turn_value_buffer=7) =
                CPUThreadsExecutionPolicy(threads, turn_value_buffer)
            println("BUFFER-DRIFT-REFUSED ", refused("turn_value_buffer metadata default"))
            @eval Octopus CPUThreadsExecutionPolicy(; threads=:auto, turn_value_buffer=0) =
                CPUThreadsExecutionPolicy(threads, turn_value_buffer)
            @eval Octopus CUDAExecutionPolicy(; device=0, launch::CUDALaunchConfig=CUDALaunchConfig(),
                                               turn_value_buffer=0) =
                CUDAExecutionPolicy(device, launch, turn_value_buffer)
            println("CUDA-DEVICE-DRIFT-REFUSED ", refused("CUDA device metadata default"))
            @eval Octopus CUDAExecutionPolicy(; device=nothing, launch::CUDALaunchConfig=CUDALaunchConfig(),
                                               turn_value_buffer=0) =
                CUDAExecutionPolicy(device, launch, turn_value_buffer)
            println("RESTORED ", validate_configuration_metadata())
            """
        buf = IOBuffer()
        cmd = `$(Base.julia_cmd()) --startup-file=no --project=$(root) -e $(script)`
        proc = run(pipeline(cmd; stdout=buf, stderr=buf); wait=false)
        waited = wait_or_kill(proc, 600; label="policy-default child", out=buf)
        text = String(take!(buf))
        waited.ok || @info "the policy-default child failed" out=last(text, 3000)
        @test waited.ok
        @test occursin("CLEAN true", text)
        @test occursin("CPU-DRIFT-REFUSED true", text)
        @test occursin("BUFFER-DRIFT-REFUSED true", text)
        @test occursin("CUDA-DEVICE-DRIFT-REFUSED true", text)
        @test occursin("RESTORED true", text)
    end
end
@testset "The configuration validator's tree walks reach concrete types at any depth" begin
    using InteractiveUtils: subtypes
    # The 2026-08-05 "enumerates types by hand" row, re-measured 2026-09-07.
    # Everything the row NAMED is already closed -- the solver and observer
    # loops were totalized by U3-4, the policy and schedule loops by U12-3, and
    # `Contracts.jl`'s solver roster is derived by U4-7. What was left is the
    # difference BETWEEN those repairs: two of the four walks recursed and two
    # did not. `subtypes` returns direct children only, and the two one-level
    # loops SKIPPED abstract children (`isabstracttype(T) && continue`) instead
    # of descending, so a concrete solver or observer under an intermediate
    # abstract type was invisible to the guard that exists to find it.
    #
    # The mechanism is not hypothetical, and it is pinned here on REAL types
    # rather than an injected tree: the execution-policy tree is genuinely two
    # deep, and a one-level walk over it misses the policy that matters most
    # (two until `GPUExecutionPolicy` was removed in the API cleanup, owner
    # decision 6, 2026-12-05). That is the trap U12-3 fixed there, shown live.
    direct = subtypes(Octopus.AbstractExecutionPolicy)
    @test Octopus.AbstractGPUExecutionPolicy in direct
    @test !(Octopus.CUDAExecutionPolicy in direct)      # hidden by the abstract parent
    walked = Octopus._concrete_octopus_subtypes(Octopus.AbstractExecutionPolicy)
    @test Octopus.CUDAExecutionPolicy in walked         # the recursive walk finds them
    @test !any(isabstracttype, walked)

    # And the walk keeps the filter it had: types defined in `Main` -- which
    # this very file defines several of -- stay out, or the public-configuration
    # contract fails in suite context only.
    @test TestNoopObserver <: Octopus.AbstractBeamObserver
    @test !(TestNoopObserver in
            Octopus._concrete_octopus_subtypes(Octopus.AbstractBeamObserver))

    # Why the solver and observer swaps change no result TODAY, asserted rather
    # than assumed: neither tree has an abstract intermediate yet. The day one
    # appears, this assertion is what stops being true -- and the guards now
    # descend through it instead of reporting clean.
    @test all(!isabstracttype, subtypes(Octopus.AbstractPoissonSolver))
    @test all(!isabstracttype, subtypes(Octopus.AbstractBeamObserver))
    @test Set(Octopus._concrete_octopus_subtypes(Octopus.AbstractPoissonSolver)) ==
          Set((Octopus.PICPoissonSolver, Octopus.GaussianPoissonSolver,
               Octopus.SpectralPoissonSolver, Octopus.GaussianPICPoissonSolver))
end
@testset "perturbs_timing is declared consistently across schemas" begin
    # 2026-09-07. `perturbs_timing` moved onto `ConfigurationOptionMeta` so a
    # task option can say what its diagnostics twin already said. A declared
    # fact with no consumer is the shape this campaign keeps closing, so it has
    # one: cross-schema AGREEMENT. `record_turn_times` is declared twice -- as a
    # DiagnosticsOptionMeta on the strong-strong diagnostics and as a
    # ConfigurationOptionMeta on TrackingTask -- and one keyword with one
    # meaning cannot perturb timing on one task and not the other.
    @test ConfigurationOptionMeta(Bool, false, "x").perturbs_timing === false
    @test diagnostics_option_schema().record_turn_times.perturbs_timing === true
    @test tracking_task_option_schema().record_turn_times.perturbs_timing === true
    # The property itself, in process.
    let ss = diagnostics_option_schema(), tt = tracking_task_option_schema()
        shared = intersect(Set(keys(ss)), Set(keys(tt)))
        @test !isempty(shared)      # the check above is not vacuous
        for name in shared
            @test getproperty(ss, name).perturbs_timing ==
                  getproperty(tt, name).perturbs_timing
        end
    end
end
@testset "A perturbs_timing disagreement fails the validator" begin
    # The negative control, in a CHILD PROCESS for the same reason the hidden
    # solver's is: making the two schemas disagree means redefining a method on
    # `Octopus`, which cannot be undone and would fail every later
    # `validate_configuration_metadata()` in the session.
    root = pkgdir(Octopus)
    script = """
        using Octopus
        using Octopus: validate_configuration_metadata, ConfigurationOptionMeta
        @eval Octopus tracking_task_option_schema() = (
            record_turn_times=ConfigurationOptionMeta(Bool, false, "probe";
                category=:diagnostics, consumer=:tracking_turn_timing,
                perturbs_timing=false),)
        caught = try
            validate_configuration_metadata()
            ""
        catch err
            sprint(showerror, err)
        end
        println("DISAGREEMENT-REFUSED ",
                occursin("record_turn_times", caught) && occursin("one keyword", caught))
        """
    buf = IOBuffer()
    cmd = `$(Base.julia_cmd()) --startup-file=no --project=$(root) -e $(script)`
    proc = run(pipeline(cmd; stdout=buf, stderr=buf); wait=false)
    waited = wait_or_kill(proc, 600; label="perturbs_timing child", out=buf)
    text = String(take!(buf))
    waited.ok || @info "the perturbs_timing child failed" out=last(text, 2000)
    @test waited.ok
    @test occursin("DISAGREEMENT-REFUSED true", text)
end
@testset "A solver hidden under an abstract intermediate fails the validator" begin
    # The negative control for the walk above, and it runs in a CHILD PROCESS
    # for a reason worth stating: the only way to show this guard failing is to
    # define a bogus concrete solver inside `Octopus`, and a type definition
    # cannot be undone. Injected in-process it would persist for the rest of the
    # session and fail every later `validate_configuration_metadata()` -- the
    # suite's own line 170, and the public-configuration contract -- turning one
    # control into a session-wide breakage. The child exits and takes it away.
    root = pkgdir(Octopus)
    script = """
        using Octopus
        using InteractiveUtils: subtypes
        # An abstract intermediate with a concrete leaf: the shape the one-level
        # walk could not see.
        @eval Octopus abstract type _TreeProbeSolver <: AbstractPoissonSolver end
        @eval Octopus struct _TreeProbeHidden <: _TreeProbeSolver end
        # The premise, asserted rather than assumed: the leaf is NOT a direct
        # subtype, so a bare `subtypes` walk genuinely cannot reach it.
        println("HIDDEN-FROM-DIRECT ",
                !(Octopus._TreeProbeHidden in subtypes(Octopus.AbstractPoissonSolver)))
        println("FOUND-BY-WALK ",
                Octopus._TreeProbeHidden in
                Octopus._concrete_octopus_subtypes(Octopus.AbstractPoissonSolver))
        # And the guard therefore fires, naming the type that has no block.
        caught = try
            Octopus.validate_configuration_metadata()
            ""
        catch err
            sprint(showerror, err)
        end
        println("VALIDATOR-REFUSED ",
                occursin("_TreeProbeHidden", caught) &&
                occursin("no validate_configuration_metadata block", caught))
        """
    buf = IOBuffer()
    cmd = `$(Base.julia_cmd()) --startup-file=no --project=$(root) -e $(script)`
    proc = run(pipeline(cmd; stdout=buf, stderr=buf); wait=false)
    waited = wait_or_kill(proc, 600; label="hidden-solver child", out=buf)
    text = String(take!(buf))
    waited.ok || @info "the hidden-solver child failed" out=last(text, 2000)
    @test waited.ok
    @test occursin("HIDDEN-FROM-DIRECT true", text)
    @test occursin("FOUND-BY-WALK true", text)
    @test occursin("VALIDATOR-REFUSED true", text)
end
@testset "The Runtime Objects section is complete" begin
    # 2026-08-05_b audit, U12-19. `_runtime_object_types` derives most of its
    # content from element metadata and then hand-appends a list of types with no
    # owning meta -- a fourth hand-maintained piece the `OctopusRegistry`
    # docstring did not declare, with nothing failing when the next wrapper or
    # beam-scale runtime type is forgotten. U13-6 fixed that list's staleness
    # and left its structure.
    missing_types = Octopus.runtime_object_types_missing_from_snapshot()
    isempty(missing_types) ||
        @info("runtime objects absent from the snapshot: " *
              join(string.(nameof.(missing_types)), ", "))
    @test isempty(missing_types)

    # The check must be able to fail, or it is decoration: the instrument fed
    # a registry missing an element kind reports that kind's runtime type
    # (2026-10-18 audit F-216/U34-3: the line below only asserted that the
    # universe is non-empty).
    @test !isempty(Octopus._subtypes_recursive(Octopus.AbstractTrackOp))
    let reg = Octopus.build_registry(), fields = fieldnames(Octopus.OctopusRegistry)
        plant(f, v) = Octopus.OctopusRegistry((g === f ? v : getfield(reg, g) for g in fields)...)
        @test :elements in fields && length(reg.elements) >= 2
        @test !isempty(Octopus.runtime_object_types_missing_from_snapshot(plant(:elements, reg.elements[2:end])))
    end
end
@testset "The placeholder policy actually runs, and the removed GPUExecutionPolicy is refused by name" begin
    # 2026-08-05_b audit, U12-14. `PlaceholderPolicy` and the deprecated
    # `GPUExecutionPolicy` were exported public types with real behaviour and
    # ZERO coverage outside `src/`. The placeholder's error contract is pinned
    # here; `GPUExecutionPolicy`, its compatibility adapter
    # (`_legacy_cuda_policy`), its schema and its `:deprecated` report status
    # were removed in the API cleanup (owner decision 6, 2026-12-05): the name
    # is an exported function that refuses every call by name with the
    # `CUDAExecutionPolicy` spelling written out (the API-cleanup refusal
    # testset below pins its texts).
    @test_throws ErrorException backend_type(PlaceholderPolicy())
    @test_throws ErrorException execute!(
        TrackingTask((DriftSpec(L=1.0),); policy=PlaceholderPolicy()),
        Phase6DRep([1.0e-4], [0.0], [0.0], [0.0], [0.0], [0.0]); turns=1)
    @test :GPUExecutionPolicy in names(Octopus)                      # a refusal, not an UndefVarError
    @test !(GPUExecutionPolicy isa Type)
    @test !isdefined(Octopus, :_legacy_cuda_policy) && !isdefined(Octopus, :_LEGACY_GPU_POLICY_OPTION_SCHEMA)
    @test Set(Octopus._concrete_octopus_subtypes(Octopus.AbstractExecutionPolicy)) ==
          Set([CPUThreadsExecutionPolicy, MultiProcessExecutionPolicy, CUDAExecutionPolicy, PlaceholderPolicy])
    @test CUDAExecutionPolicy <: Octopus.AbstractGPUExecutionPolicy                # the family keeps its member
    @test :deprecated ∉ Octopus.CONFIGURATION_STATUSES
end
@testset "API cleanup: the backend-tag and positional-policy track!, GPUExecutionPolicy and the TrackingTask actions and observers keywords are refused by name with their replacements, nothing built, no warning (owner decision 6)" begin
    # Owner decision 6 (2026-12-05, docs/history/owner_decisions_2026_12_05.md): a replaced
    # spelling is removed in the batch that replaces it and refused by name with its
    # replacement, as API migration stage 7 refused the Machine-taking task spellings. Each
    # spelling below is judged under `collect_test_logs` (no warning may precede the refusal)
    # and against its full message, the remedy included; then the remedy is built and run.
    removed = "removed in the API cleanup (owner decision 6, 2026-12-05)"
    judged(f) = begin
        msg = Ref("ACCEPTED")
        logs, _ = Test.collect_test_logs(min_level=Base.CoreLogging.Debug) do
            try
                f()
            catch err
                msg[] = sprint(showerror, err)
            end
        end
        return msg[], logs
    end
    mkrep() = Phase6DRep([1.0e-4, -2.0e-4], [1.0e-5, -3.0e-5], [0.0, 3.0e-5],
                         [2.0e-5, 0.0], [1.0e-3, 0.0], [0.0, 1.0e-4])
    bits(r) = map(copy, coordinate_arrays(r))
    line = (compile_runtime(DriftSpec(L=2.0)),)
    # --- the backend-tag and positional-policy track! -------------------------------------------
    keyword_cpu = "`track!(rep, elems, turns; policy = CPUThreadsExecutionPolicy(), context = "
    tracks = (
        ("track!(rep, line, 1, CPUThreadsBackend)", r -> track!(r, line, 1, CPUThreadsBackend),
         "ArgumentError: `track!(rep, elems, turns, CPUThreadsBackend)`, the backend-tag spelling, was $(removed): " *
         "pass the execution policy and the context by keyword, " * keyword_cpu * "TrackingContext())`"),
        ("track!(rep, line, 1, CPUThreadsBackend, ctx)", r -> track!(r, line, 1, CPUThreadsBackend, TrackingContext()),
         "ArgumentError: `track!(rep, elems, turns, CPUThreadsBackend, ctx)`, the backend-tag spelling, was $(removed): " *
         "pass the execution policy and the context by keyword, " * keyword_cpu * "ctx)`"),
        ("track!(rep, line, 1, CUDABackend; threads=32, blocks=1)", r -> track!(r, line, 1, CUDABackend; threads=32, blocks=1),
         "ArgumentError: `track!(rep, elems, turns, CUDABackend; threads, blocks)`, the backend-tag spelling, was $(removed): " *
         "pass the execution policy and the context by keyword, `track!(rep, elems, turns; policy = " *
         "CUDAExecutionPolicy(launch = CUDALaunchConfig(threads = 32, blocks = 1)), context = TrackingContext())`"),
        ("track!(rep, line, 1, CUDABackend, ctx; stream)", r -> track!(r, line, 1, CUDABackend, TrackingContext(); stream=nothing),
         "ArgumentError: `track!(rep, elems, turns, CUDABackend, ctx; stream)`, the backend-tag spelling, was $(removed): " *
         "pass the execution policy and the context by keyword, `track!(rep, elems, turns; policy = " *
         "CUDAExecutionPolicy(launch = CUDALaunchConfig(threads = 256, blocks = 256)), context = ctx)`; " *
         "the public route takes no `stream` keyword"),
        ("track!(rep, line, 1, CPUThreadsExecutionPolicy())", r -> track!(r, line, 1, CPUThreadsExecutionPolicy()),
         "ArgumentError: `track!(rep, elems, turns, policy)`, an execution policy (here a CPUThreadsExecutionPolicy) " *
         "passed positionally, was $(removed): pass it by keyword, `track!(rep, elems, turns; policy = policy, " *
         "context = TrackingContext())`"),
        ("track!(rep, line, 1, CUDAExecutionPolicy(), ctx)", r -> track!(r, line, 1, CUDAExecutionPolicy(), TrackingContext()),
         "ArgumentError: `track!(rep, elems, turns, policy, ctx)`, an execution policy (here a CUDAExecutionPolicy) " *
         "passed positionally, was $(removed): pass it by keyword, `track!(rep, elems, turns; policy = policy, " *
         "context = ctx)`"),
    )
    for (spelling, call, expected) in tracks
        r = mkrep()
        before = bits(r)
        m, logs = judged(() -> call(r))
        @testset let spelling = spelling
            @test m == expected
            @test isempty(logs)
            @test bits(r) == before                                      # nothing tracked
        end
    end
    # The CPU remedy runs, and gives the bits the removed spelling's route gave: the contextless
    # resolved-policy `track!` inside the policy's scope, which the removed method called.
    r_new, r_old = mkrep(), mkrep()
    track!(r_new, line, 1; policy=CPUThreadsExecutionPolicy(), context=TrackingContext())
    pol = Octopus.ResolvedCPUExecutionPolicy(Threads.nthreads(:default))
    Octopus._with_execution_policy(() -> track!(r_old, line, 1, pol), pol)
    @test bits(r_new) == bits(r_old) && bits(r_new) != bits(mkrep())
    # The CUDA remedy builds the launch the call asked for (no device needed to construct it).
    remedy = CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=32, blocks=1))
    @test remedy.launch.threads == 32 && remedy.launch.blocks == 1 && remedy.device === nothing
    # The strong beams' CUDA launch is internal now (it was the one backend-tag method that never
    # warned): the public backend-tag form on a strong beam meets the same refusal.
    thin = compile_runtime(GaussianStrongBeamSpec(kbb=1.0e-8, beta=(1.0, 1.0), sigma=(1.0e-4, 1.0e-4), ns=1))
    r = mkrep(); before = bits(r)
    m, logs = judged(() -> track!(r, thin, 1, CUDABackend; threads=32, blocks=1))
    @test startswith(m, "ArgumentError: `track!(rep, elems, turns, CUDABackend; threads, blocks)`, the backend-tag spelling") &&
          isempty(logs) && bits(r) == before
    @test isdefined(Octopus, :_track_strong_beam_cuda!)
    # --- GPUExecutionPolicy ----------------------------------------------------------------------
    gpus = (
        ("GPUExecutionPolicy()", () -> GPUExecutionPolicy(),
         "CUDAExecutionPolicy(device = nothing, launch = CUDALaunchConfig(threads = 256, blocks = 256))"),
        ("GPUExecutionPolicy(threads=32, blocks=5, device=0)", () -> GPUExecutionPolicy(threads=32, blocks=5, device=0),
         "CUDAExecutionPolicy(device = 0, launch = CUDALaunchConfig(threads = 32, blocks = 5))"),
        ("GPUExecutionPolicy(64, 8)", () -> GPUExecutionPolicy(64, 8),
         "CUDAExecutionPolicy(device = nothing, launch = CUDALaunchConfig(threads = 64, blocks = 8))"),
    )
    for (spelling, call, replacement) in gpus
        m, logs = judged(call)
        @testset let spelling = spelling
            @test m == "ArgumentError: `GPUExecutionPolicy(...)` was $(removed): use `$(replacement)`"
            @test isempty(logs)
        end
    end
    built = CUDAExecutionPolicy(device = 0, launch = CUDALaunchConfig(threads = 32, blocks = 5))   # the remedy, as written
    @test built.device == 0 && built.launch.threads == 32 && built.launch.blocks == 5
    # --- the TrackingTask keywords actions and observers -----------------------------------------
    # Two radiation placements sharing an rng_id: the constructor warns about them once it gets that
    # far (the control), so an empty log shows the refusal came first.
    rad = LumpedRadSpec(damping_turns=(1.0e3, 1.0e3, 1.0e3), emit=(1.0e-6, 1.0e-6, 1.0e-6), rng_id=0x7c01)
    shared = (DriftSpec(L=1.0), rad, rad)
    _, control_logs = judged(() -> TrackingTask(shared; hooks=()))
    @test any(l -> occursin("share an rng_id", string(l.message)), control_logs)
    obs = BPMObserver("api_cleanup_bpm")                                         # no artifact needed
    act = ScheduledAction(_CountingTurnAction(), AtTurns([500]))      # never fires in this testset
    hooks_texts = (
        ("actions=()", () -> TrackingTask(shared; actions=()),
         "ArgumentError: the TrackingTask keyword `actions`, a compatibility alias of `hooks`, was $(removed): " *
         "give every task-level action and observer through `hooks`, `TrackingTask(elements; hooks = ())`"),
        ("observers=obs", () -> TrackingTask(shared; observers=obs),
         "ArgumentError: the TrackingTask keyword `observers`, a compatibility alias of `hooks`, was $(removed): " *
         "give every task-level action and observer through `hooks`, `TrackingTask(elements; hooks = (BPMObserver(...),))`"),
        ("actions=(act,), observers=[obs]", () -> TrackingTask(shared; actions=(act,), observers=[obs]),
         "ArgumentError: the TrackingTask keywords `actions` and `observers`, compatibility aliases of `hooks`, were $(removed): " *
         "give every task-level action and observer through `hooks`, " *
         "`TrackingTask(elements; hooks = (ScheduledAction(...), BPMObserver(...)))`"),
        # The call's own hooks stay in the remedy, first (the neighbour review's lead R1-4: unfixed, 5be9a7a,
        # the remedy read `hooks = (BPMObserver(...),)` and, built as written, dropped the given action).
        ("hooks=(act,), observers=obs", () -> TrackingTask(shared; hooks=(act,), observers=obs),
         "ArgumentError: the TrackingTask keyword `observers`, a compatibility alias of `hooks`, was $(removed): " *
         "give every task-level action and observer through `hooks`, " *
         "`TrackingTask(elements; hooks = (ScheduledAction(...), BPMObserver(...)))`"),
    )
    for (spelling, call, expected) in hooks_texts
        m, logs = judged(call)
        @testset let spelling = spelling
            @test m == expected
            @test isempty(logs)
        end
    end
    # The remedy builds and runs: the hooks are classified into the task's storage fields, which
    # `hooks` alone writes now.
    task = TrackingTask((DriftSpec(L=1.0),); hooks=(act, obs))
    @test length(task.actions) == 1 && task.actions[1] === act
    @test length(task.observers) == 1 && task.observers[1].observer === obs
    observed = TrackingTask((DriftSpec(L=1.0),); hooks=(obs,))
    r = mkrep()
    @test execute!(observed, r; turns=2) === r && bits(r) != bits(mkrep())
    @test !hasmethod(Octopus.classify_task_hooks, Tuple{Any,Any,Any})   # classify_task_hooks(hooks): no alias arguments
end
function _with_fixture_registry(f)
    O = Octopus
    # The public reset deliberately forgets holders. Restore the caller's entire
    # registry, including the class window, even if a probe throws.
    counter = O._GLOBAL_RNG_ID_COUNTER[]
    registry = O._RNG_ID_REGISTRY
    saved = deepcopy(registry)
    try
        f(registry)
    finally
        O._GLOBAL_RNG_ID_COUNTER[] = counter
        for name in fieldnames(typeof(registry))
            setfield!(registry, name, getfield(saved, name))
        end
    end
end

if _lane_gate("Contract coverage guards: declared kinds, solver tree, broken baselines, unrun contracts")
@testset "Contract coverage guards: declared kinds, solver tree, broken baselines, unrun contracts" begin
    # 2026-08-05 audit open-queue items U3-3/4/6/7. The symplecticity case
    # list now carries the solenoid (the one kind that DECLARES the
    # contract) and a declaration↔case tripwire; the configuration-metadata
    # validator derives solver/observer completeness from the type trees;
    # the effectiveness contract fails a probe-less solver; a throwing
    # baseline is a reported failure, not a silent skip; and the contracts
    # nothing used to execute run here.
    r = validate(SymplecticityContract())
    @test r.passed
    @test r.metrics[:kinds_declaring_without_case] == 0
    @test r.metrics[:runtime_variants_declaring_without_case] == 0
    @test haskey(r.metrics, :ParticleLinear6D_residual)
    @test r.metrics[:ParticleLinear6D_source_calls] == 1
    @test haskey(r.metrics, :Solenoid_residual)
    @test haskey(r.metrics, :SolenoidCurvedMultipole_residual)

    # 2026-08-05_b audit, U4-8: the obligation is derived from
    # `Symplectic6DMap ∈ tracking_methods`, not from `meta.contracts`. The old
    # set was measured to be exactly ONE kind (:solenoid), so eleven of the
    # twelve cases could have been deleted without tripping anything. The
    # structural set is 22 kinds, of which 7 had a case; all 22 do now.
    @test haskey(r.metrics, :Drift_residual)          # thick family, was uncovered
    @test haskey(r.metrics, :SBend_residual)
    @test haskey(r.metrics, :SBendSADFringe_residual)   # plan step 7 (c), bend_fringe_model = :sad
    @test haskey(r.metrics, :Kicker_residual)         # covered by neither PTC nor this
    @test haskey(r.metrics, :ThinRFCavity_residual)
    let declaring = 0
        for T in Octopus.registered_element_specs()
            m = Octopus._element_meta_or_nothing(T)
            m === nothing && continue
            any(M -> M === Symplectic6DMap, m.tracking_methods) && (declaring += 1)
        end
        @test declaring >= 22          # the guarded set, ratcheted
    end

    # Tripwire control: a temporarily registered kind declaring Symplectic6DMap
    # with an uncovered runtime type must FAIL the contract by name. Declaring
    # it through `tracking_methods` is the point -- that is the set the wire now
    # derives from, and a `contracts=[SymplecticityContract]` declaration alone
    # no longer obliges anything (U4-8).
    registry_saved = _element_registry_state()
    try
        Octopus.register_element_meta!(Octopus.ElementMeta(;
            kind=:symp_liar, spec_type=ElementSpec{:symp_liar},
            tracking_methods=[Symplectic6DMap], runtime_type=Base.RefValue))
        rl = validate(SymplecticityContract())
        @test !rl.passed
        @test occursin("symp_liar", rl.message)
    finally
        _restore_element_registry!(registry_saved)
    end
    @test validate(SymplecticityContract()).passed        # registry restored

    # Broken-baseline control (U3-7): a probe whose baseline throws must fail
    # the parameter contract naming the kind, not vanish into the skip count.
    let probes = copy(Octopus.DEFAULT_ELEMENT_PARAM_PROBES)
        probes[:quadrupole] = (L="not a length",)
        rb = validate(ElementParameterEffectivenessContract(probes=probes))
        @test rb.status === :failed
        @test occursin("quadrupole", rb.message)
        @test rb.metrics[:broken_kinds] == 1
    end

    # Probe-less-solver control (U3-4 sibling): the sweep must refuse to run
    # with a solver missing from its probe table.
    let probes = copy(Octopus._default_solver_option_probes())
        delete!(probes, :SpectralPoissonSolver)
        rs = validate(SolverOptionEffectivenessContract(probes=probes))
        @test rs.status === :failed
        @test occursin("SpectralPoissonSolver", rs.message)
    end

    # 2026-08-05_b audit, U12-11: `_active_cuda_launch` is a SECOND consumer of
    # CUDAExecutionPolicy's threads/blocks -- it launches the strong-strong
    # kernels -- and it emitted no receipt at all, so `configuration_report`
    # under-reported where the value goes and the effectiveness contracts could
    # not observe it here. It also resolves :auto by a different rule than the
    # fused tracker (particle coverage capped at 256, not occupancy) and
    # substitutes a fixed (256, 256) when no CUDA policy is in scope, both
    # silently. The receipt now records which rule ran.
    let a = Octopus.with_execution_audit(() -> Octopus._active_cuda_launch(10_000))
        r = only(filter(x -> x.consumer === :cuda_strong_strong_launch,
                        Octopus.execution_receipts(a)))
        @test r.values.resolved_by === :no_active_policy   # the silent fallback, now visible
        @test r.values.threads == 256 && r.values.blocks == 256
    end
    let a = Octopus.with_execution_audit() do
            Octopus._with_resolved_policy(Octopus.ResolvedCUDAExecutionPolicy(0, 128, :auto)) do
                Octopus._active_cuda_launch(10_000)
            end
        end
        r = only(filter(x -> x.consumer === :cuda_strong_strong_launch,
                        Octopus.execution_receipts(a)))
        # The requested threads reach the kernels, and :auto resolves by
        # particle coverage -- cld(10000, 128) = 79, not an occupancy figure.
        @test r.values.threads == 128
        @test r.values.blocks == cld(10_000, 128)
        @test r.values.resolved_by === :particle_coverage
    end

    # Multi-process step 4c: without a launcher the three-way PIC contract
    # is a SKIP that names the legs it did not run, never a pass; a rank
    # count the shard rule refuses fails before any process is launched; and
    # the child rebuilds the contract from the words the parent passes it.
    let c = StrongStrongPICMultiProcessConsistencyContract()
        r0 = validate(c)
        @test r0.status === :skipped
        @test !r0.passed
        @test occursin("NOT exercised", r0.message)
        @test r0.metrics[:mpi_status] === :skipped
        r3 = validate(StrongStrongPICMultiProcessConsistencyContract(ranks=(1, 3), mpiexec="mpiexec"))
        @test r3.status === :failed
        @test occursin("cannot divide", r3.message)
        # `shard` (2026-11-23): a rule outside the policy's fails by name before any launch; the divisor
        # check on `ranks` is the :chunk_aligned rule's, so (1, 3) is refused under the default and clears
        # the launch checks under :balanced on the validate path (the result is then the launcher SKIP, not
        # the refusal), with the request recorded in the metrics either way.
        @test r3.metrics[:shard] === :chunk_aligned
        rbad = validate(StrongStrongPICMultiProcessConsistencyContract(shard=:spiral, mpiexec="mpiexec"))
        @test rbad.status === :failed && occursin(":spiral", rbad.message) && occursin("shard", rbad.message)
        r3b = validate(StrongStrongPICMultiProcessConsistencyContract(ranks=(1, 3), shard=:balanced))
        @test r3b.status === :skipped && !occursin("cannot divide", r3b.message)
        @test r3b.metrics[:shard] === :balanced && r3b.metrics[:mpi_status] === :skipped
        @test validate(StrongStrongPICMultiProcessConsistencyContract(ranks=(0,), shard=:balanced, mpiexec="mpiexec")).status === :failed
        # the refusal under the default IS the policy's (`_mp_shard_range` at that rank count), and :balanced
        # clears every count the policy's balanced rule shards -- checked against the policy, not a second list
        for p in 1:9
            policy_refuses = try; Octopus._mp_shard_range(64, p, 0); false; catch e; e isa ArgumentError || rethrow(); true; end
            @test (validate(StrongStrongPICMultiProcessConsistencyContract(ranks=(p,))).status === :failed) == policy_refuses
            @test validate(StrongStrongPICMultiProcessConsistencyContract(ranks=(p,), shard=:balanced)).status === :skipped
            @test length(Octopus._mp_shard_range(64, p, 0; shard=:balanced)) >= 1
        end
        # The forwarded fields are DERIVED (2026-10-18 audit, F-53; fix batch 2): every field of the contract
        # is either kept by the launch (`_MPI_PIC_CONTRACT_OWN_FIELDS`) or forwarded, every forwarded field is
        # a field of the PIC contract, and the child's command line round-trips each one -- a loop over the
        # derived tuple, where four hand copies (base, args, spec, this test) used to agree by luck.
        forwarded = Octopus._mpi_pic_contract_forwarded()
        @test Set(fieldnames(StrongStrongPICMultiProcessConsistencyContract)) ==
              union(Set(Octopus._MPI_PIC_CONTRACT_OWN_FIELDS), Set(forwarded))
        @test isempty(intersect(Set(Octopus._MPI_PIC_CONTRACT_OWN_FIELDS), Set(forwarded)))
        @test all(f -> f in fieldnames(StrongStrongPICBackendConsistencyContract), forwarded)
        @test :green_type in forwarded && :seed in forwarded && !(:atol in forwarded)     # the CUDA leg keeps its own tolerances
        spec = Octopus._mpi_pic_contract_spec(Octopus._mpi_pic_contract_args(c, 2, "out.h5"))
        for f in forwarded
            @test isequal(spec[f], getfield(c, f))
        end
        @test spec.threads_per_rank == c.threads_per_rank
        @test spec.ranks == 2 && spec.out == "out.h5"
        # `shard` and `threads_per_rank` are LAUNCH fields (the CUDA leg has no rank shard), carried to the
        # child's command line and parsed back by the contract's own field type through one declared list
        @test :shard in Octopus._MPI_PIC_CONTRACT_OWN_FIELDS && !(:shard in forwarded)
        child_fields = Octopus._mpi_pic_contract_child_policy_fields()
        @test :shard in child_fields && :threads_per_rank in child_fields
        @test all(f -> f in Octopus._MPI_PIC_CONTRACT_OWN_FIELDS, child_fields)
        @test spec.shard === :chunk_aligned     # the default travels, not only a non-default
        csh = StrongStrongPICMultiProcessConsistencyContract(shard=:balanced, threads_per_rank=2)
        ssh = Octopus._mpi_pic_contract_spec(Octopus._mpi_pic_contract_args(csh, 3, "o.h5"))
        @test ssh.shard === :balanced && ssh.threads_per_rank == 2 && ssh.ranks == 3
        @test_throws ArgumentError Octopus._mpi_pic_contract_spec(filter(w -> !startswith(w, "shard="), Octopus._mpi_pic_contract_args(csh, 3, "o.h5")))
        base = Octopus._mpi_pic_contract_base(c)
        @test all(f -> isequal(getfield(base, f), getfield(c, f)), forwarded)
        # a value that is not the default travels: the derivation forwards the FIELD, not the default
        cst = StrongStrongPICMultiProcessConsistencyContract(green_type=:standard, nslices=4)
        sst = Octopus._mpi_pic_contract_spec(Octopus._mpi_pic_contract_args(cst, 2, "o.h5"))
        @test sst.green_type === :standard && sst.nslices == 4 && Octopus._mpi_pic_contract_base(cst).green_type === :standard
        # a word the child never received, and a field type without a parser, fail by name
        @test_throws ArgumentError Octopus._mpi_pic_contract_spec(filter(w -> !startswith(w, "nslices="), Octopus._mpi_pic_contract_args(c, 2, "o.h5")))
        @test_throws ArgumentError Octopus._mpi_pic_contract_parse(Vector{Int}, "1,2")
        @test StrongStrongPICMultiProcessConsistencyContract in required_contracts(StrongStrongTask)
        @test isfile(joinpath(pkgdir(Octopus), "src", "contracts", "mpi_pic_consistency_child.jl"))
    end

    # Fix batch 2 (2026-10-20), the contracts' own guards, each cheap and each red before its fix:
    # F-48: a type that is not a backend is refused at construction and by the availability check, never
    # reported as `:skipped` (the status an unavailable device earns).
    let line48 = (CrabDispersionSpec{Float64}(zeta1=0.02, zeta3=-0.01),)
        # the field type `Type{<:AbstractExecutionBackend}` refuses the conversion (a MethodError from the
        # kwdef constructor's convert), before any validate could call it `:skipped`
        @test_throws MethodError ElementTrackingBackendConsistencyContract(line=line48, backend_b=Float64)
        @test_throws ArgumentError Octopus._contract_backends_available(Float64)
        @test Octopus._contract_backends_available(CPUThreadsBackend) == (true, "")
    end
    # F-10: the public-configuration contract refuses an override equal to the fallback it displaces, and
    # SolverOptionEffectivenessContract a launch request equal to its policy's thread count.
    let r10 = validate(PublicConfigurationEffectivenessContract(cuda_pic_threads=128))
        @test r10.status === :failed && occursin("must be a power of two different from", r10.message)
        r10b = validate(SolverOptionEffectivenessContract(cuda_threads=Octopus._SOLVER_CONTRACT_CUDA_POLICY_THREADS))
        @test r10b.status === :failed && occursin("equals the contract's CUDA policy thread count", r10b.message)
        @test PublicConfigurationEffectivenessContract().cuda_pic_threads != PublicConfigurationEffectivenessContract().cuda_threads
        @test SolverOptionEffectivenessContract().cuda_threads != Octopus._SOLVER_CONTRACT_CUDA_POLICY_THREADS
    end
    # F-52: the output-boundary coverage count is derived from the schemas and is zero when nothing declares
    # `:output`; the contract fails on zero (its probe is the full validate, run below).
    let schemas = Pair{Symbol,Any}[:RunArtifact => run_artifact_option_schema(), :TrackingTask => tracking_task_option_schema()]
        consumers = Set(m.consumer for (_, s) in schemas for m in s if m.category === :output)
        @test !isempty(consumers)
        @test Octopus._output_receipt_pairs(schemas) == sum(count(m -> m.consumer in consumers, s) for (_, s) in schemas)
        @test Octopus._output_receipt_pairs(schemas) > 0
        @test Octopus._output_receipt_pairs(Pair{Symbol,Any}[]) == 0
        flipped = Pair{Symbol,Any}[o => NamedTuple{keys(s)}(map(m -> m.category === :output ?
            typeof(m)((f === :category ? :execution : getfield(m, f) for f in fieldnames(typeof(m)))...) : m, values(s)))
            for (o, s) in schemas]
        @test Octopus._output_receipt_pairs(flipped) == 0
        @test isempty(Octopus._output_receipt_gaps(Octopus.ExecutionAuditReceipt[], flipped))   # the pass the count refuses
    end
    # green_type on the PIC backend contract (batch 1 unit Q's open gap): a kernel the solver refuses is a
    # `:failed` result naming it, judged before the CUDA gate, so a CPU-only process sees it too.
    let rgt = validate(StrongStrongPICBackendConsistencyContract(green_type=:bogus))
        @test rgt.status === :failed && occursin("green_type", rgt.message)
        @test StrongStrongPICBackendConsistencyContract().green_type === :integrated
        @test Octopus._strong_strong_contract_solver(StrongStrongPICBackendConsistencyContract(green_type=:standard)).green_type === :standard
    end
    # F-108: the solver contract's stale-exemption tripwire runs on every process, device or not: a row for
    # an option that does not exist is `:failed` by name, where a CPU-only process used to return `:skipped`
    # before the tripwire. A small beam keeps the sweep cheap; the stale verdict comes first whatever else the
    # sweep found at that size.
    let stale = merge(Octopus.DEFAULT_INACTIVE_SOLVER_OPTIONS,
                      Dict((:PICPoissonSolver, :no_such_option) => "a stale entry for a parameter that does not exist"))
        r108 = validate(SolverOptionEffectivenessContract(n_particles=16, inactive=stale))
        @test r108.status === :failed && occursin("stale exemptions", r108.message) && occursin("PICPoissonSolver.no_such_option", r108.message)
        @test r108.metrics[:stale_exemptions] == 1 && r108.metrics[:exemptions_declared] == length(stale)
    end

    # Leave the beam probe two streams, then only five for the six CPU
    # consumers. Check the public call before any histogram or output claim.
    _with_fixture_registry() do _
        top = typemax(UInt64)
        reset_rng_id_counter!(top - 1_000_128)
        for id in top-128:top-7
            claim_rng_id!(id; consumer=:beam)
        end
        short = validate(PublicConfigurationEffectivenessContract())
        @test short.status === :failed && occursin("rng_id", short.message)
        @test short.metrics[:beam_initialization_cpu][:receipts_checked] == 15
        @test all(id -> Octopus._rng_id_held_by(id, :beam), (top-6, top-5))
        @test all(id -> !Octopus._rng_id_held(id), top-4:top)
        @test !haskey(short.metrics, :particle_tunes_cpu)
    end

    # U3-6/U21-13: these contracts were executed by no test and no CI.
    rp = validate(PublicConfigurationEffectivenessContract())
    rp.status === :passed ||
        @info "public-configuration contract result" rp.status rp.message rp.metrics
    # Without a GPU the contract's CPU half ran and its CUDA half did not
    # (`:skipped` means exactly that); the summary says so instead of recording
    # the unrun leg as a pass (2026-10-18 audit F-218/U35-4). A single-threaded
    # Julia would also be a SKIP naming the worker-invariance comparison (F-47),
    # which this suite, run at four threads, never takes.
    if CUDA_TESTS_ACTIVE
        @test rp.status === :passed
    else
        @test rp.status === :skipped
        @test_skip "CUDA device not available: the CUDA half of the public-configuration contract did not run"
    end
    # the worker comparison ran (four threads); the output boundary is counted, not only gapped (F-52);
    # the derived-kbb refusal fires before any element tracks (F-54)
    @test rp.metrics[:reference_program_effective] === true
    @test rp.metrics[:reference_programs_effective] === true
    for backend in (CPUThreadsBackend, CUDABackend)
        backend === CUDABackend && !CUDA_TESTS_ACTIVE && continue  # skip recorded above
        checked = rp.metrics[backend === CUDABackend ? :turn_value_buffer_cuda : :turn_value_buffer_cpu]
        expected = Set(nameof(P) for P in Octopus._concrete_octopus_subtypes(AbstractExecutionPolicy)
                       if P !== PlaceholderPolicy && backend_type(P()) === backend)
        @test !isempty(expected) && Set(keys(checked)) == expected
        for rows in values(checked)
            @test (rows[0].rows, rows[1].rows, rows[7].rows, rows[:auto].rows) == (1, 1, 7, 9)
            @test (rows[0].fills, rows[1].fills, rows[7].fills, rows[:auto].fills) == (9, 9, 2, 1)
            @test rows[:inactive] == (active=false, rows=0, fills=0, bytes=0)
        end
    end
    @test rp.metrics[:cpu_worker_effective] === true
    @test rp.metrics[:output_receipt_pairs_checked] > 0 && isempty(rp.metrics[:output_receipt_gaps])
    @test rp.metrics[:derived_kbb_refusal_rejected] === true && rp.metrics[:derived_kbb_refusal_unchanged] === true
    if CUDA_TESTS_ACTIVE
        # F-10: the launch-family override read on every family, the fallback observed to differ
        @test rp.metrics[:cuda_pic_launch_effective] === true
        @test all(v -> v == [rp.metrics[:cuda_pic_threads_requested]], values(rp.metrics[:cuda_pic_threads_observed]))
        @test all(v -> v == [PublicConfigurationEffectivenessContract().cuda_threads], values(rp.metrics[:cuda_pic_fallback_observed]))
        @test Set(keys(rp.metrics[:cuda_pic_fallback_observed])) == Set(Octopus._CUDA_PIC_LAUNCH_FAMILIES)
        rpic = validate(StrongStrongPICBackendConsistencyContract())
        @test rpic.passed
        # `passed` alone did not mean the per-pair luminosity trace was
        # compared: that comparison was gated on `batch_mode == :wavefront` and,
        # when skipped, still reported success having compared nothing
        # (2026-08-05_b audit, U1-1). The count is now asserted, so a contract
        # that certifies backend equivalence while comparing an empty set fails
        # here instead of passing quietly -- and since fix batch 2 (F-46) the
        # contract derives the expected count from its own configuration,
        # `nslices^2 * turns`, and fails on its own when the CPU trace is short.
        @test rpic.metrics[:slice_pair_luminosity_records_compared] > 0
        @test rpic.metrics[:slice_pair_luminosity_records_compared] ==
              rpic.metrics[:slice_pair_luminosity_cpu_records]
        @test rpic.metrics[:slice_pair_luminosity_records_expected] == rpic.metrics[:nslices]^2 * rpic.metrics[:turns]
        @test rpic.metrics[:slice_pair_luminosity_records_compared] == rpic.metrics[:slice_pair_luminosity_records_expected]
        # green_type reaches the solver: the :standard kernel under the default cache passes at the
        # controls' class (F-3's route, unit Q), and the CPU reference luminosity moves between the kernels
        rstd = validate(StrongStrongPICBackendConsistencyContract(green_type=:standard))
        @test rstd.passed && rstd.metrics[:green_type] === :standard && rpic.metrics[:green_type] === :integrated
        @test rstd.metrics[:cpu_luminosity] != rpic.metrics[:cpu_luminosity]
        @test rstd.metrics[:cpu_cache_history] == rstd.metrics[:gpu_cache_history] && rstd.metrics[:cpu_cache_history][1] > 0
        # 2026-08-07 (U1-1 remainder, archived todo row): only the indexed wavefront
        # sub-route populated the GPU per-pair luminosity sink, so this
        # contract FAILED at `batch_mode=:sequential` — 18 CPU records against
        # 0 GPU, relative error Inf — and nothing in the suite ran that
        # public configuration. Every CUDA route now pushes through
        # `_cuda_pic_push_pair_luminosity!`; this pins the once-red mode.
        rseq = validate(StrongStrongPICBackendConsistencyContract(batch_mode=:sequential))
        @test rseq.passed
        @test rseq.metrics[:slice_pair_luminosity_records_compared] > 0
        @test rseq.metrics[:slice_pair_luminosity_records_compared] ==
              rseq.metrics[:slice_pair_luminosity_cpu_records]
        # The contract's two batch modes reach only the batched-FFT pair
        # route and the indexed wavefront route. The other push sites are
        # selected by CUDA-only solver flags the contract does not expose, so
        # pin each remaining site directly: same beams both backends, sink
        # installed, traces compared key-by-key. An empty GPU trace here is
        # exactly the regression this guards against.
        let contract = StrongStrongPICBackendConsistencyContract()
            slicing = LongitudinalSlicing(method=:normal_quantile, nslices=contract.nslices,
                                          center_position=:centroid)
            trace_for = function (backend, solver)
                Octopus.set_global_rng!(seed=contract.seed, method=:philox)
                base1, base2 = Octopus._strong_strong_contract_base_beams(contract)
                b1 = Octopus._strong_strong_contract_beam(base1, backend)
                b2 = Octopus._strong_strong_contract_beam(base2, backend)
                ip = StrongStrongCollision(:ip; poisson_solver=solver)
                task = StrongStrongTask((ip,), (ip,))
                sink = Any[]
                Base.ScopedValues.with(Octopus._ACTIVE_PIC_LUMINOSITY_PAIR_SINK => sink) do
                    execute!(task, b1, b2; turns=2)
                end
                backend === Octopus.CUDABackend && Octopus.CUDA.synchronize()
                return Dict((r.turn, r.i, r.j) => r.luminosity for r in sink)
            end
            mk = (; kw...) -> PICPoissonSolver(; slicing=slicing, grid=contract.grid,
                                               longitudinal_kick=true,
                                               luminosity_schedule=nothing, kw...)
            gmk = (; kw...) -> GaussianPICPoissonSolver(; slicing=slicing, grid=contract.grid,
                                                        longitudinal_kick=true,
                                                        luminosity_schedule=nothing, kw...)
            # (name, cpu solver, gpu solver) per remaining CUDA push site: every
            # PIC route of the one route source the contract's two batch modes do
            # not reach, and every Gaussian-PIC route (plan step 4, U37-10; a hand
            # list of five PIC and one Gaussian-PIC route until then, without the
            # non-batched async wavefront and the Gaussian-PIC gathered
            # wavefront). The CPU reference runs the default flags: the CPU
            # schedules are bit-identical and the CUDA flags are device-only.
            reached = Set(Octopus._cuda_route(mk(batch_mode=m)) for m in (:wavefront, :sequential))
            arms = (((r.options, mk(), mk(; r.options...))
                     for r in Octopus._cuda_interaction_routes(PICPoissonSolver) if !(r.route in reached))...,
                    ((merge((gpic=true,), r.options), gmk(), gmk(; r.options...))
                     for r in Octopus._cuda_interaction_routes(GaussianPICPoissonSolver))...)
            @test length(arms) >= 7
            for (name, cpu_solver, gpu_solver) in arms
                cpu_map = trace_for(Octopus.CPUThreadsBackend, cpu_solver)
                gpu_map = trace_for(Octopus.CUDABackend, gpu_solver)
                @test !isempty(cpu_map)
                @test keys(cpu_map) == keys(gpu_map)
                if keys(cpu_map) == keys(gpu_map) && !isempty(cpu_map)
                    rel = maximum(abs(gpu_map[k] - cpu_map[k]) /
                                  max(abs(cpu_map[k]), eps()) for k in keys(cpu_map))
                    @test rel <= contract.luminosity_rtol
                end
            end
        end
        @test validate(StrongStrongGaussianBackendConsistencyContract()).passed
    else
        @test_skip "CUDA device not available"
    end
end
end # _lane_gate("Contract coverage guards: declared kinds, solver tree, broken baselines, unrun contracts")
@testset "The multi-process PIC contract's timeout bounds a leg whose launcher ignores SIGTERM, and the leg fails by the watchdog's line (plan step 9b)" begin
    # The contract's `timeout` at its consumer (`_mpi_pic_contract_launch`, through
    # `Octopus._wait_or_kill`): a launcher that ignores SIGTERM and never exits (a
    # shell trapping it; the contract's `-n P julia ... child` words become its
    # positional arguments, unread) is stopped at the bound by SIGKILL, and the leg
    # is a failure naming the watchdog. Under the SIGTERM watchdog it replaced, this
    # validate never returned (plan step 9b, red on c9d57f8 in the unit's record).
    if !Sys.islinux() || Sys.which("sh") === nothing
        @test_skip false          # the bound's tree is read from /proc
    else
        stubborn = `sh -c "trap '' TERM; sleep 600"`
        t = time()
        r = validate(StrongStrongPICMultiProcessConsistencyContract(n_particles=256, turns=1, ranks=(1,),
                                                                    mpiexec=stubborn, timeout=3.0, cuda=false))
        @test r.status === :failed
        @test r.metrics[:mpi_1_status] === :failed && r.metrics[:mpi_ranks_checked] == 0
        @test occursin("the 1-rank child failed or timed out", r.message)
        @test occursin("killed by the watchdog after 3.0 s", r.message)
        @test time() - t < 600                       # the bound held: the launcher would sleep 600 s
    end
end
@testset "The PIC backend contract takes interaction_grid, and :node is contracted on both backends (plan step 5b)" begin
    # Plan step 5's question 1, the owner's item (r): the CPU/CUDA parity of the
    # `:node` route's cross-turn Green cache lived only in the suite, because
    # `StrongStrongPICBackendConsistencyContract` had no `interaction_grid`.
    # The field is the solver's, `:slice_pair` by default (inactive nowhere: it
    # picks the meshes on both backends). INVALID: a value the solver refuses is
    # `:failed` by the solver's message, and `:source_slice`, which the CUDA PIC
    # backend does not implement, is `:failed` by the CUDA route's own refusal --
    # both judged before the CUDA gate, so a CPU-only process sees them.
    C = StrongStrongPICBackendConsistencyContract
    @test C().interaction_grid === :slice_pair
    @test :interaction_grid in fieldnames(C) && Octopus._PIC_BACKEND_CONTRACT_DEFAULTS.interaction_grid === :slice_pair
    let r = validate(C(interaction_grid=:bogus))
        @test r.status === :failed && occursin("interaction_grid", r.message) && occursin("bogus", r.message)
    end
    let r = validate(C(interaction_grid=:source_slice))
        @test r.status === :failed && occursin("CUDA PIC backend refused", r.message) &&
              occursin(":source_slice", r.message) && occursin("interaction_grid = :slice_pair", r.message)
    end
    # the remedy as written passes the same two judgements, and so does :node on
    # both batch modes: the solver it builds is the one the CUDA route accepts
    # (`batch_mode = :sequential` takes the non-async route, the one sequential
    # CUDA route that reads node meshes)
    for (grid, mode) in ((:slice_pair, :wavefront), (:node, :wavefront), (:node, :sequential))
        solver = Octopus._strong_strong_contract_solver(C(interaction_grid=grid, batch_mode=mode))
        @testset let interaction_grid = grid, batch_mode = mode
            @test solver.interaction_grid === grid
            @test Octopus._require_cuda_pic_options(solver) === nothing
            @test solver.cuda_async == !(grid === :node && mode === :sequential)
            # the fixed flag's one source, which the receipt records (the owner's answer 10)
            @test Octopus._pic_contract_cuda_async(C(interaction_grid=grid, batch_mode=mode)) ===
                  (grid === :node && mode === :sequential ? false : nothing)
        end
    end
    # EFFECTIVENESS, at the consumer boundary, on the device: the contract run at
    # `:node` exercises the node route on both backends, shown by what it records
    # -- the cache holds one entry per NODE mesh on each backend
    # (2 * nslices * (nslices + 1), against 2 * nslices^2 slice-pair meshes),
    # the histories agree with reuse, and the physics differs from `:slice_pair`.
    if CUDA_TESTS_ACTIVE && (!(@isdefined _lane_full) || _lane_full())
        rpair = validate(C())
        @test rpair.passed
        # `cuda_route` is the CUDA collides' own `:cuda_pic_algorithm` receipt (plan step 5b's review, lead
        # R2-9), shown by the field only the receipt carries (`detailed_timing`), not the solver's request.
        @test rpair.metrics[:cuda_route] isa NamedTuple && rpair.metrics[:cuda_route].detailed_timing === false
        @test haskey(rpair.metrics, :cuda_async_fixed) && rpair.metrics[:cuda_async_fixed] === nothing
        n = rpair.metrics[:nslices]
        @test rpair.metrics[:interaction_grid] === :slice_pair
        @test rpair.metrics[:cpu_cache_entries] == rpair.metrics[:gpu_cache_entries] == 2 * n^2
        for mode in (:wavefront, :sequential)
            rnode = validate(C(interaction_grid=:node, batch_mode=mode))
            @testset let batch_mode = mode, message = rnode.message
                @test rnode.passed
                @test rnode.metrics[:interaction_grid] === :node
                @test rnode.metrics[:cuda_route].batch_mode === mode
                @test hasproperty(rnode.metrics[:cuda_route], :detailed_timing) &&
                      rnode.metrics[:cuda_route].cuda_async == (mode === :wavefront)
                # the fixed flag recorded beside the route that ran (the owner's answer 10)
                @test rnode.metrics[:cuda_async_fixed] === (mode === :sequential ? false : nothing)
                @test rnode.metrics[:cpu_cache_entries] == rnode.metrics[:gpu_cache_entries] == 2 * n * (n + 1)
                @test rnode.metrics[:cpu_cache_history] == rnode.metrics[:gpu_cache_history]
                @test rnode.metrics[:cpu_cache_history][1] > 0
                @test rnode.metrics[:slice_pair_luminosity_records_compared] ==
                      rnode.metrics[:slice_pair_luminosity_records_expected]
                @test rnode.metrics[:cpu_luminosity] != rpair.metrics[:cpu_luminosity]
            end
        end
    else
        @test_skip "CUDA device not available (or the fast lane): the :node contract run is not executed"
    end
end
@testset "Public keywords: every Bool keyword refuses a wrong type by name, every removed keyword a given nothing (plan step 5b, items (f) and (o))" begin
    # Item (f): Julia 1.12 checks a `kw::Bool` keyword before the body runs and answers `kw = :yes`
    # with "TypeError: non-boolean (Symbol) used in boolean context", naming neither the keyword nor
    # the remedy (unit T's survey: 65 of 80 Bool keyword slots on 40 public callables answered so).
    # Every public Bool keyword now passes through `_require_bool` (src/knowledge/Knowledge.jl). The
    # keywords are DERIVED, as the survey derived them: every exported callable's methods with
    # keywords (`Base.kwarg_decl`), each definition parsed at its file and line (`Meta.parseall`), a
    # keyword a Bool one when its default is a Bool literal, its annotation names Bool or its body
    # hands it to `_require_bool`; a `kwargs...` slot expanded from the table its consumer trusts.
    # Item (o): a removed keyword's default is `_NOT_GIVEN`, so a given `nothing` is refused too.
    O = Octopus
    PROBE = :bool_keyword_probe
    tmp = mktempdir()
    fname(x) = x isa Symbol ? x : x isa Expr && x.head in (:curly, :<:, :where, :(::)) ? fname(x.args[1]) :
               x isa Expr && x.head === :. ? fname(x.args[end]) : x isa QuoteNode ? fname(x.value) :
               x isa Expr && x.head === :call ? fname(x.args[1]) : Symbol(string(x))
    file_defs = Dict{String,Any}()
    # every function definition of a file, with its line: (line, name, expression)
    defs_in(file) = get!(file_defs, file) do
        found = Any[]
        lineno = Ref(0)
        function walk(x)
            if x isa LineNumberNode
                lineno[] = x.line
            elseif x isa Expr
                cur = lineno[]
                if x.head in (:function, :(=)) && !isempty(x.args)
                    sig = x.args[1]
                    while sig isa Expr && sig.head in (:where, :(::)); sig = sig.args[1]; end
                    sig isa Expr && sig.head === :call && push!(found, (cur, fname(sig.args[1]), x))
                end
                foreach(walk, x.args)
            end
        end
        walk(Meta.parseall(read(file, String); filename=file))
        found
    end
    kwinfo(p) = p isa Symbol ? (p, nothing, nothing) :
                p isa Expr && p.head === :kw ? (let (n, t, _) = kwinfo(p.args[1]); (n, t, p.args[2]) end) :
                p isa Expr && p.head === :(::) ? (p.args[1], p.args[2], nothing) : (Symbol(string(p)), nothing, nothing)
    # the keywords a body hands to `_require_bool(owner, :kw, value)`
    function required_bools!(acc, x)
        if x isa Expr
            x.head === :call && x.args[1] === :_require_bool && length(x.args) == 4 && x.args[3] isa QuoteNode &&
                push!(acc, x.args[3].value)
            foreach(a -> required_bools!(acc, a), x.args)
        end
        return acc
    end
    # a method's keywords, name => (annotation, default), and the keywords its body checks: the
    # nearest same-name definition at or above the method's line
    function method_keywords(m, name::Symbol)
        info = Dict{Symbol,Tuple}()
        checked = Set{Symbol}()
        file = string(m.file)
        isfile(file) || return info, checked
        cands = [d for d in defs_in(file) if d[2] === name && d[1] <= m.line]
        isempty(cands) && return info, checked
        best = maximum(d[1] for d in cands)
        for (_, _, x) in filter(d -> d[1] == best, cands)
            sig = x.args[1]
            while sig isa Expr && sig.head in (:where, :(::)); sig = sig.args[1]; end
            for a in sig.args
                a isa Expr && a.head === :parameters || continue
                for p in a.args
                    n, t, d = kwinfo(p)
                    info[n] = (t, d)
                end
            end
            required_bools!(checked, x)
        end
        return info, checked
    end
    is_bool_default(d) = d === true || d === false
    names_bool(t) = t !== nothing && occursin(r"\bBool\b", string(t))
    element_meta(f) = (i = findfirst(meta -> meta.friendly_constructor === f || meta.spec_type === f,
                                     collect(values(O.ELEMENT_META_BY_KIND)));
                       i === nothing ? nothing : collect(values(O.ELEMENT_META_BY_KIND))[i])
    # The sample positionals and required keywords of a callable whose Bool or removed keyword needs
    # them, by exported name; one with positionals and no sample FAILS below by name.
    machine_toml = joinpath(pkgdir(O), "examples", "machine_description.toml")
    sample_beam = Beam(16, CPUThreadsExecutionPolicy())
    line = BeamLine("bool_probe_line", DriftSpec(L=1.0))
    samples = Dict{Symbol,Any}(
        :allow_lost_particles => () -> ((identity,), (;)),
        :spectral_turn_table => () -> ((:flat,0.001,(1/128,.5)),(; turns=128,seed=11,rng_id=12)),
        :BeamLine => () -> (("bool_probe_line", DriftSpec(L=1.0)), (;)),
        :beam_statistics => () -> ((sample_beam.rep,), (;)),
        :BPMObserver => () -> (("bpm",), (;)),
        :CoordinateSnapshotObserver => () -> ((joinpath(tmp, "snap.h5"),), (;)),
        :MomentObserver => () -> ((joinpath(tmp, "mom.h5"),), (;)),
        :knob_dependencies => () -> ((line,), (;)),
        :knob_dependents => () -> ((line,), (;)),
        :knob_derivative => () -> ((1.0, "bool_probe.k"), (;)),
        :placement_table => () -> ((line,), (;)),
        :parse_machine => () -> ((read(machine_toml, String),), (;)),
        :read_lattice => () -> ((machine_toml,), (;)),
        :read_machine => () -> ((machine_toml,), (;)),
        :RunArtifact => () -> ((joinpath(tmp, "art.h5"),), (;)),
        :TrackingTask => () -> ((line,), (;)),
        :write_beam_coordinates => () -> ((joinpath(tmp, "coords.txt"), sample_beam), (;)),
        :LossRecord => () -> ((String["l"], 1, sample_beam.rep), (;)),
        :ConfigurationOptionMeta => () -> ((Bool, false, "a probe option"), (;)),
        :DiagnosticsOptionMeta => () -> ((Bool, false, "a probe option"), (;)),
        :StrongStrongTask => () -> (((DriftSpec(L=1.0),), (DriftSpec(L=1.0),)), (;)),
        :Beam => () -> ((16, CPUThreadsExecutionPolicy()), (;)),
    )
    # the required keywords of a keyword-only method with a probed keyword
    kw_samples = Dict{Symbol,Any}(:MomentObserver => (; name="m"))
    # a `kwargs...` slot read by a body elsewhere: the target whose keywords it forwards to
    forwarded = Dict{Any,Any}(StrongStrongTask => O._strong_strong_task, Beam => O._initialize_beam)
    function outcome(f, args, kws)
        try
            f(args...; kws...)
            return nothing
        catch err
            return err
        end
    end
    # (A) The derivation: every (exported callable, keyword) that is a Bool keyword or a removed one
    # (default `_NOT_GIVEN`), with the call that probes it.
    function public_keywords(callables)
        rows = Dict{Tuple{Symbol,Symbol},Any}()
        missing_sample = Symbol[]
        for (name, f) in callables
            (f isa Function || f isa Type) || continue
            # an element kind's friendly constructor: its explicit keywords here (its parameters, in
            # `kwargs...`, are section (C)'s), called beside its registered example's parameters
            emeta = element_meta(f)
            for m in methods(f)
                kws = Base.kwarg_decl(m)
                isempty(kws) && continue
                info, checked = method_keywords(m, name)
                npos = m.nargs - 1
                expanded = Symbol[]
                for kw in kws
                    endswith(string(kw), "...") || (push!(expanded, kw); continue)
                    if f isa Type && f <: O.AbstractPoissonSolver
                        for (k, v) in pairs(O.solver_option_schema(f))
                            push!(expanded, k)
                            v.default isa Bool && (info[k] = (Bool, v.default))
                        end
                    elseif haskey(forwarded, f)
                        g = forwarded[f]
                        for gm in methods(g)
                            ginfo, gchecked = method_keywords(gm, nameof(g))
                            for k in Base.kwarg_decl(gm)
                                endswith(string(k), "...") && continue
                                push!(expanded, k)
                                haskey(ginfo, k) && (info[k] = ginfo[k])
                            end
                            union!(checked, gchecked)
                        end
                    elseif f isa Type && isconcretetype(f) && npos == 0
                        obj = try f() catch; nothing end
                        for k in fieldnames(f)
                            push!(expanded, k)
                            obj !== nothing && getfield(obj, k) isa Bool && (info[k] = (Bool, getfield(obj, k)))
                        end
                    end
                end
                for kw in unique(expanded)
                    t, d = get(info, kw, (nothing, nothing))
                    class = (is_bool_default(d) || names_bool(t) || kw in checked) ? :bool :
                            d === :_NOT_GIVEN ? :removed : nothing
                    (class === nothing || haskey(rows, (name, kw))) && continue
                    sample = npos == 0 ? ((), emeta isa O.ElementMeta && emeta.example isa O.AbstractElementSpec ?
                                              NamedTuple(filter(p -> first(p) !== kw, getfield(emeta.example, :params))) :
                                              get(kw_samples, name, (;))) :
                             haskey(samples, name) ? samples[name]() : nothing
                    sample === nothing && (push!(missing_sample, name); continue)
                    rows[(name, kw)] = (f=f, kw=kw, class=class, args=sample[1], kws=sample[2])
                end
            end
        end
        return rows, unique(missing_sample)
    end
    # (B) The judgement of one row: a Bool keyword given a Symbol, or a removed keyword given
    # `nothing`, throws an ArgumentError naming the keyword; a retired method (its call with the
    # defaults is refused already as retired or removed) may refuse the probe with that same message.
    function judge(r)
        value = r.class === :bool ? PROBE : nothing
        err = outcome(r.f, r.args, (; r.kws..., r.kw => value))
        err isa ArgumentError || return "answered " * (err === nothing ? "nothing (accepted)" : sprint(showerror, err))
        # A Bool row's refusal must also be the flag rule's ("true or false"), so a sample call failing
        # for another reason that happens to contain the keyword as a substring (`log`, `strict`) does
        # not pass (plan step 5b's review, lead R1-13).
        occursin(string(r.kw), err.msg) && (r.class !== :bool || occursin("true or false", err.msg)) && return nothing
        base = outcome(r.f, r.args, r.kws)
        (base isa ArgumentError && occursin(r"retired|removed", base.msg) && err.msg == base.msg) && return nothing
        return "an ArgumentError not naming $(r.kw)" * (r.class === :bool ? " with the flag rule's \"true or false\"" : "") * ": " * err.msg
    end
    exported = [(n, getfield(O, n)) for n in sort(names(O)) if isdefined(O, n)]
    rows, missing_sample = public_keywords(exported)
    @testset "every public Bool keyword and removed keyword has a sample call" begin
        @test isempty(missing_sample)
    end
    bool_rows = sort!([k for (k, r) in rows if r.class === :bool])
    removed_rows = sort!([k for (k, r) in rows if r.class === :removed])
    failures = Tuple{Symbol,Symbol,String}[]
    for k in bool_rows
        why = judge(rows[k])
        why === nothing || push!(failures, (k..., why))
    end
    @testset "item (f): a Bool keyword given a Symbol is refused by name" begin
        # Unit T's survey's 80 slots less the element kinds' 21 (section C): 59 at plan step 5b, the
        # same set (knob_derivative's, which the survey listed unprobed, probed here). A floor, never
        # lowered: a drop is a derivation that stopped seeing keywords.
        @test length(bool_rows) >= 59
        @test isempty(failures)
    end
    # Item (o): the removed keywords outside the element files whose refusal tested `=== nothing`
    # (unit E's census and this batch's), each named, are in the derived set (their default is
    # `_NOT_GIVEN`), and every row of it refuses a given `nothing` by name.
    expected_removed = [(:BPMObserver, :capacity), (:BPMObserver, :path), (:Beam, :seed), (:Beam, :sigma),
                        (:MomentObserver, :capacity), (:spectral_turn_table, :slot), (:RunArtifact, :record_turn_modulation),
                        (:StrongStrongTask, :luminosity), (:StrongStrongTask, :luminosity_append),
                        (:StrongStrongTask, :luminosity_path), (:StrongStrongTask, :seed),
                        (:TrackingTask, :actions), (:TrackingTask, :loss_log), (:TrackingTask, :luminosity),
                        (:TrackingTask, :observers), (:TrackingTask, :seed)]
    removed_failures = Tuple{Symbol,Symbol,String}[]
    for k in removed_rows
        why = judge(rows[k])
        why === nothing || push!(removed_failures, (k..., why))
    end
    @testset "item (o): a removed keyword given nothing is refused by its presence" begin
        @test isempty(setdiff(expected_removed, removed_rows))
        @test isempty(removed_failures)
        # the remedies a given `nothing` writes: no hook, no seed
        @test_throws "`TrackingTask(elements; hooks = ())`" TrackingTask((line,); actions=nothing)
        @test_throws "set_global_rng!(seed=<a non-negative integer>)" TrackingTask((line,); seed=nothing)
        @test_throws "set_global_rng!(seed = <a non-negative integer>)" Beam(16, CPUThreadsExecutionPolicy(); seed=nothing)
    end
    # (C) The element kinds' flag parameters, from the registered schemas (a declared type that admits
    # Bool, or a Bool default): a Symbol is refused by name AT CONSTRUCTION, before anything is built
    # or claimed. A number is refused too, 0 and 1 included (plan step 6, the owner's answer 5: a flag is a
    # Bool; "Element flags given 0 or 1: ..." walks every route), and `nothing` is accepted where the declared
    # type admits it.
    admits_bool(T) = T === Bool || (T isa Union && Bool in Base.uniontypes(T))
    element_rows = Tuple{Symbol,Symbol}[]
    element_failures = Tuple{Symbol,Symbol,String}[]
    for (kind, meta) in sort!(collect(O.ELEMENT_META_BY_KIND); by=first)
        meta.example isa O.AbstractElementSpec || continue
        base = copy(getfield(meta.example, :params))
        for (p, pm) in pairs(meta.parameters)
            (pm isa ParamMeta && (admits_bool(pm.type) || pm.default isa Bool)) || continue
            push!(element_rows, (kind, p))
            err = outcome(meta.spec_type, (), (; base..., p => PROBE))
            (err isa ArgumentError && occursin(string(p), err.msg) && occursin("true or false", err.msg)) ||
                push!(element_failures, (kind, p, err === nothing ? "accepted" : sprint(showerror, err)))
        end
    end
    @testset "item (f): an element kind's flag parameter given a Symbol is refused by name at construction" begin
        # 29 at plan step 5b: the survey's 19, the cavities' 2, `curved` on the six lattice-magnet kinds and
        # the solenoid, and `is_excitation`. A floor, never lowered.
        @test length(element_rows) >= 29
        @test isempty(element_failures)
        d = DriftSpec(L=1.0)
        @test_throws "bend_fringe must be true or false; got :yes of type Symbol" (d.bend_fringe = :yes)
        @test_throws "kill_ent_fringe must be true or false; got 2 of type Int64" DriftSpec(L=1.0, kill_ent_fringe=2)
        @test_throws "is_damping must be true or false; got \"yes\"" LumpedRadSpec(; damping_turns=(1e3, 1e3, 1e3), is_damping="yes")
        @test compile_runtime(QuadrupoleSpec(L=1.0, k1=0.1, curved=nothing)) !== nothing
        # F-1 (plan step 5b) decided by the owner (answer 5 of 2026-12-07): a flag is a Bool, so a number equal
        # to 0 or 1 (an integer or a float) is refused by name like any other number.
        @test_throws "bend_fringe must be true or false; got 1 of type Int64" DriftSpec(L=1.0, bend_fringe=1)
        @test_throws "bend_fringe must be true or false; got 1.0 of type Float64" DriftSpec(L=1.0, bend_fringe=1.0)
        @test_throws "bend_fringe must be true or false; got 0.0 of type Float64" DriftSpec(L=1.0, bend_fringe=0.0)
        @test_throws "curved must be true or false; got 1.0 of type Float64" QuadrupoleSpec(L=1.0, k1=0.1, curved=1.0)
        @test_throws "bend_fringe must be true or false; got 2.0 of type Float64" DriftSpec(L=1.0, bend_fringe=2.0)
        @test_throws "bend_fringe must be true or false; got 0.5 of type Float64" DriftSpec(L=1.0, bend_fringe=0.5)
        @test_throws "is_damping must be true or false; got 0.5" LumpedRadSpec(; damping_turns=(1e3, 1e3, 1e3), is_damping=0.5)
        # R1-12: `cavity_totalpath` takes a Bool alone, ONE rule at the door and at the compile (every flag's
        # since plan step 6): 1 is refused at construction now (it built and every compile refused it), and the
        # compile keeps the same rule for a dictionary mutated past the doors.
        cav(; kw...) = RFCavitySpec(; L=0.6, frequency=1.97e8, phase=0.2, strength=0.003, nst=2, gamma0=3.2, kw...)
        @test_throws "ElementSpec{:rf_cavity}: cavity_totalpath must be true or false; got 1 of type Int64" cav(cavity_totalpath=1)
        @test_throws "cavity_totalpath must be true or false; got 1.0" cav(cavity_totalpath=1.0)
        @test_throws "cavity_totalpath must be true or false; got 0" (cav().cavity_totalpath = 0)
        @test_throws "set_param!: rf_cavity: cavity_totalpath must be true or false; got 1 of type Int64" set_param!(cav(), :cavity_totalpath, 1)
        c = cav(); O.params(c)[:cavity_totalpath] = 1                # past every door: the raw dictionary
        @test_throws "cavity_totalpath must be true or false; got 1 of type Int64" compile_runtime(c)
        # R1-11: past every door (the raw dictionary; `set_param!` judges a flag since plan step 6) a Symbol flag
        # is refused by name at the compile, not by an unnamed `Bool(:yes)`; a flag on a knob is refused where it
        # resolves, naming the element and the knob.
        q = QuadrupoleSpec(; name="QF1", L=0.4, k1=1.0); O.params(q)[:bend_fringe] = :yes
        @test_throws "compile_runtime(ElementSpec{:quadrupole}): bend_fringe must be true or false; got :yes" compile_runtime(q)
        @knob fx5b.flagsym::Symbol = :yes
        qk = QuadrupoleSpec(; name="QK", L=0.4, k1=1.0, bend_fringe=@knob_expr(fx5b.flagsym))
        # (the knob's value is what is wrong, so the refusal says so: plan step 6, review lead R2-6)
        @test_throws "ElementSpec{:quadrupole} \"QK\", the knob expression fx5b.flagsym on bend_fringe: the knob expression resolves to :yes" compile_runtime(qk)
    end
    # (D) The judgement shown failing on synthetic methods (the derivation and the probe above, run on a
    # module of three): a typed `::Bool` keyword and an untyped one read in a boolean context answer
    # unnamed and fail; one through `_require_bool` passes.
    synth = joinpath(tmp, "synthetic_bool_keywords.jl")
    write(synth, """
        typed_flag(; flag::Bool=false) = flag
        untyped_flag(; flag=false) = flag ? 1 : 2
        checked_flag(; flag=false) = Octopus._require_bool("checked_flag", :flag, flag)
        other_reason_flag(; flag=false) = throw(ArgumentError("other_reason_flag: a sample without its flag is incomplete"))
        """)
    mod = Module(:SyntheticBoolKeywords)
    Core.eval(mod, :(const Octopus = $O))
    Base.include(mod, synth)
    srows, smissing = public_keywords([(n, getfield(mod, n)) for n in (:typed_flag, :untyped_flag, :checked_flag, :other_reason_flag)])
    @testset "the judgement fails a synthetic typed or unchecked Bool keyword" begin
        @test isempty(smissing)
        @test sort!(collect(keys(srows))) == [(:checked_flag, :flag), (:other_reason_flag, :flag), (:typed_flag, :flag),
                                              (:untyped_flag, :flag)]
        @test judge(srows[(:checked_flag, :flag)]) === nothing
        @test occursin("non-boolean", something(judge(srows[(:typed_flag, :flag)]), ""))
        @test occursin("non-boolean", something(judge(srows[(:untyped_flag, :flag)]), ""))
        # An ArgumentError that names the keyword (here as a substring of the owner's name) for another reason is
        # no flag refusal: the judge also asks for the flag rule's "true or false" (plan step 5b's review, R1-13).
        @test occursin("not naming flag with the flag rule's \"true or false\"", something(judge(srows[(:other_reason_flag, :flag)]), ""))
    end
end
# Plan step 6, the owner's answer 5 of 2026-12-07 (plan step 5b's F-1 and its review's lead R1-15): a flag is a
# Bool. Until then a flag given 0 or 1 (an integer or a float) read as `Bool(v)` at every door, while the
# snapshot writers refused it ("outside the type Bool"), so a lattice that tracked could not be written and a
# run artifact recorded no machine digest. The flags are derived through the registry (a declared type that
# admits Bool, or a Bool default), and each, given 0, 1, 0.0 and 1.0, is refused by name (the flag, the value,
# "true or false") on every route that writes a flag, before anything is stored, each route's control (the
# same flag given a Bool) accepted: the flexible form, the friendly constructor and its class form, an
# assignment, `set_param!`, a placement assignment, `with_overrides`, a hand-built `LineEntry`, and the
# snapshot reader's element table and member override, at their location. A knob expression is numeric data:
# its resolved 0 or 1 is read as the Bool (the MAD-X translator's live `kill_exi_fringe`), any other value
# refused naming the element and the knob.
@testset "Element flags given 0 or 1: refused by name on every route that writes a flag, a knob's resolved 0 or 1 read as the Bool (plan step 6, the owner's answer 5)" begin
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    admits_bool(T) = T === Bool || (T isa Union && Bool in Base.uniontypes(T))
    flags = Tuple{Symbol,Symbol}[]
    for (kind, meta) in sort!(collect(O.ELEMENT_META_BY_KIND); by=first)
        meta.example isa ElementSpec || continue
        for (p, pm) in pairs(meta.parameters)
            (pm isa O.ParamMeta && (admits_bool(pm.type) || pm.default isa Bool)) && push!(flags, (kind, p))
        end
    end
    @test length(flags) >= 29                      # 29 at plan step 6; a floor, never lowered
    numbers = (0, 1, 0.0, 1.0)
    named(m, p, v) = occursin("$(p) must be true or false; got $(repr(v)) of type $(typeof(v))", m)
    failures = String[]
    fail!(k, p, v, route, m) = push!(failures, "$(k).$(p) = $(repr(v)) on $(route): $(first(m, 200))")
    Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
        for (k, p) in flags
            meta = O.ELEMENT_META_BY_KIND[k]
            base = merge(copy(O.params(meta.example)), Dict{Symbol,Any}(:name => "E"))
            ctor = meta.friendly_constructor
            # the control: the flag given a Bool builds on the friendly route (`is_excitation = true` asks for an
            # emittance the example lacks, so the control there is `false`)
            ok = msg(() -> ctor(; base..., p => true)) == "ACCEPTED"
            msg(() -> ctor(; base..., p => ok)) == "ACCEPTED" || fail!(k, p, ok, "the friendly constructor (the control)", "refused")
            # the snapshot's lattice without the flag stored, so an edit adds the one line (the reader refuses a key
            # given twice as invalid TOML, before any of its own checks)
            lat = Lattice(BeamLine("FLG", ElementSpec{k}(delete!(copy(base), p))))
            text = machine_toml(Machine(lat))
            @test parse_machine(text)[:FLG] == lat                                   # the reader's control
            at = "[lattices.FLG.elements.E]\n"
            member = "path = \"FLG/E\" }"
            @test occursin(at, text) && occursin(member, text)
            for v in numbers
                routes = (
                    "the flexible form" => () -> ElementSpec{k}(merge(copy(base), Dict{Symbol,Any}(p => v))),
                    "the friendly constructor" => () -> ctor(; base..., p => v),
                    "the class form" => () -> ctor(ElementSpec{k}(copy(base)); name="E2", p => v),
                    "spec.k = v" => () -> setproperty!(ElementSpec{k}(copy(base)), p, v),
                    "set_param!" => () -> set_param!(ElementSpec{k}(copy(base)), p, v),
                    "entry.k = v" => () -> setproperty!(line_entries(BeamLine("FLG", ElementSpec{k}(copy(base))))[1], p, v),
                    "with_overrides" => () -> with_overrides(lat, "FLG/E" => Dict{Symbol,Any}(p => v)),
                    "LineEntry" => () -> O.LineEntry(ElementSpec{k}(copy(base)), [("FLG", 1), ("E", 1)], Set{Symbol}(),
                                                     Dict{Symbol,Any}(p => v)))
                for (route, f) in routes
                    m = msg(f)
                    named(m, p, v) || fail!(k, p, v, route, m)
                end
                # the snapshot reader, at its location: the element table and the member override
                lit = string(v)
                for (where, edited) in (("elements.E.$(p)", replace(text, at => at * "$(p) = $(lit)\n"; count=1)),
                                        ("members[1].overrides", replace(text, member => "path = \"FLG/E\", overrides = { $(p) = $(lit) } }")))
                    m = msg(() -> parse_machine(edited))
                    (occursin("machine snapshot: at lattices.FLG.", m) && occursin(where, m) && occursin(string(p), m) &&
                     occursin("the number $(v) where the kind declares the flag type", m) &&
                     occursin("write true or false", m)) || fail!(k, p, v, "the reader's $(where)", m)
                end
            end
            # every route's control: the flag given a Bool is accepted
            for (route, f) in ("the flexible form" => () -> ElementSpec{k}(merge(copy(base), Dict{Symbol,Any}(p => ok))),
                               "the class form" => () -> ctor(ElementSpec{k}(copy(base)); name="E2", p => ok),
                               "spec.k = v" => () -> setproperty!(ElementSpec{k}(copy(base)), p, ok),
                               "set_param!" => () -> set_param!(ElementSpec{k}(copy(base)), p, ok),
                               "entry.k = v" => () -> setproperty!(line_entries(BeamLine("FLG", ElementSpec{k}(copy(base))))[1], p, ok),
                               "with_overrides" => () -> with_overrides(lat, "FLG/E" => Dict{Symbol,Any}(p => ok)))
                m = msg(f)
                m == "ACCEPTED" || fail!(k, p, ok, route * " (the control)", m)
            end
        end
    end
    @test isempty(failures)
    isempty(failures) || (println(length(failures), " flag route failures; the first 20:"); foreach(println, first(failures, 20)))
    # The typed form, by its own door (the friendly constructor's `{T}` method).
    @test_throws "kill_ent_fringe must be true or false; got 0 of type Int64" QuadrupoleSpec{Float64}(L=0.4, k1=0.2, kill_ent_fringe=0)
    # A knob expression: the resolved 0 or 1 is the Bool, bit for bit the run built with it; any other value is
    # refused where it resolves, naming the element and the knob.
    @knob qe5flag.k::Float64 = 1.0
    qk = QuadrupoleSpec(; name="QK", L=0.4, k1=1.7, kill_ent_fringe=@knob_expr(qe5flag.k))
    @test getparam(resolve_knobs(qk), :kill_ent_fringe) === true
    @test compile_runtime(qk) == compile_runtime(QuadrupoleSpec(; name="QK", L=0.4, k1=1.7, kill_ent_fringe=true))
    set_knob!("qe5flag.k", 0.0)
    @test getparam(resolve_knobs(qk), :kill_ent_fringe) === false
    @test compile_runtime(qk) == compile_runtime(QuadrupoleSpec(; name="QK", L=0.4, k1=1.7, kill_ent_fringe=false))
    set_knob!("qe5flag.k", 0.5)
    @test_throws "ElementSpec{:quadrupole} \"QK\", the knob expression qe5flag.k on kill_ent_fringe: the knob expression resolves to 0.5" compile_runtime(qk)
    set_knob!("qe5flag.k", 1.0)
    # ... and a flag on a knob writes and reads back (the codec's class rule admits a knob expression on a flag
    # since plan step 6; it refused one at write and read while the doors and the compile took it).
    lk = Lattice(BeamLine("QK5", QuadrupoleSpec(; name="QK", L=0.4, k1=1.7, kill_ent_fringe=@knob_expr(qe5flag.k))); knob_root=:qe5flag)
    back = parse_machine(machine_toml(Machine(lk)))[:QK5]
    @test back == lk && compile_runtime(line_entries(back.line)[1]) == compile_runtime(line_entries(lk.line)[1])
    # R1-15's consequence closed: a lattice built with Bool flags writes and reads back.
    q1 = Lattice(BeamLine("QF1", DriftSpec(; name="D", L=0.5), QuadrupoleSpec(; name="Q", L=0.4, k1=0.2, bend_fringe=true)))
    @test parse_machine(machine_toml(Machine(q1)))[:QF1] == q1
end
@testset "A knob-driven flag resolving to neither 0 nor 1 is refused naming the knob, its value and a remedy that works as written (plan step 6, review lead R2-6)" begin
    # Plan step 6's review, lead R2-6: a flag on a knob that resolved to 0.5 was refused as "...: bend_fringe must
    # be true or false; got 0.5 of type Float64. Give bend_fringe = true or bend_fringe = false." -- the element's
    # spelling blamed and a literal offered where the expression stands, while the knob's VALUE is what is wrong.
    # Now (`_knob_flag_refusal`) the refusal names the knob expression, its resolved value and the remedy for the
    # knob's shape, and each remedy is built as written and run through the same compile: one independent numeric
    # knob (set it to 0 or 1), a dependent knob (set the independent knobs it reads), a Symbol-typed knob (it
    # cannot read as a flag: the literal in place of the expression), and a knob flag on a placement override.
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    @knob fx2flag.k::Float64 = 1.0
    @knob fx2flag.base::Float64 = 0.25
    @knob fx2flag.dep = 2 * fx2flag.base
    @knob fx2flag.sym::Symbol = :yes
    q(flag) = QuadrupoleSpec(; name="QR", L=0.4, k1=1.7, kill_ent_fringe=flag)
    ref(flag::Bool) = compile_runtime(q(flag))
    # (1) one independent numeric knob
    set_knob!("fx2flag.k", 0.5)
    m = msg(() -> compile_runtime(q(@knob_expr(fx2flag.k))))
    @test occursin("the knob expression fx2flag.k on kill_ent_fringe: the knob expression resolves to 0.5", m)
    @test occursin("the knob's value is what to fix", m) && occursin("set_knob!(\"fx2flag.k\", 0) or set_knob!(\"fx2flag.k\", 1)", m)
    @test occursin("kill_ent_fringe = true or kill_ent_fringe = false in place of the expression", m)
    @test !occursin("must be true or false", m)
    set_knob!("fx2flag.k", 1)                                     # the remedy, as written
    @test compile_runtime(q(@knob_expr(fx2flag.k))) == ref(true)
    set_knob!("fx2flag.k", 0)
    @test compile_runtime(q(@knob_expr(fx2flag.k))) == ref(false)
    # (2) a dependent knob: `set_knob!` refuses it, so the remedy names the independent knob it reads
    m = msg(() -> compile_runtime(q(@knob_expr(fx2flag.dep))))
    @test occursin("resolves to 0.5", m) && occursin("set the independent knobs it reads (fx2flag.base)", m)
    @test occursin("is defined by the expression", msg(() -> set_knob!("fx2flag.dep", 1)))   # why not the dependent
    set_knob!("fx2flag.base", 0.5)                                # the remedy: 2 * 0.5 = 1
    @test compile_runtime(q(@knob_expr(fx2flag.dep))) == ref(true)
    # (3) a Symbol-typed knob cannot read as a flag: the remedy is the literal, or a numeric knob
    m = msg(() -> compile_runtime(q(@knob_expr(fx2flag.sym))))
    @test occursin("resolves to :yes", m) && occursin("knob fx2flag.sym is Symbol-typed and cannot read as a flag", m)
    @test compile_runtime(q(true)) == ref(true)
    # (4) on a placement override, the same refusal from the merged compile
    set_knob!("fx2flag.k", 0.5)
    line = BeamLine("FX2R", QuadrupoleSpec(; name="QR", L=0.4, k1=1.7), DriftSpec(; name="D", L=1.0))
    line_entries(line)[1].kill_ent_fringe = @knob_expr(fx2flag.k)
    m = msg(() -> compile_runtime(line))
    @test occursin("resolves to 0.5", m) && occursin("set_knob!(\"fx2flag.k\", 1)", m)
    set_knob!("fx2flag.k", 1)
    @test msg(() -> compile_runtime(line)) == "ACCEPTED"
end
@testset "Configuration rejection" begin
    @test_throws ArgumentError CPUThreadsExecutionPolicy(threads=0)
    @test_throws ArgumentError CUDALaunchConfig(threads=0)
    @test_throws ArgumentError CUDAExecutionPolicy(device=-1)
end
@testset "Turn-value buffering preserves the request through policy resolution and measurement" begin
    policies = filter(!=(PlaceholderPolicy), Octopus._concrete_octopus_subtypes(AbstractExecutionPolicy))
    @test !isempty(policies)
    @test Octopus._TURN_VALUE_BUFFER_BUDGET == 64 * 1024^2
    @test Octopus._turn_value_buffer(nothing) === 0
    @test Octopus._turn_value_buffer(PlaceholderPolicy()) === 0
    @test CPUThreadsExecutionPolicy(1).turn_value_buffer === 0
    @test MultiProcessExecutionPolicy(1, 1, :balanced).turn_value_buffer === 0
    @test CUDAExecutionPolicy(nothing, CUDALaunchConfig()).turn_value_buffer === 0
    @test Octopus.ResolvedCPUExecutionPolicy(1).turn_value_buffer === 0
    @test Octopus.ResolvedCUDAExecutionPolicy(0, 64, :auto).turn_value_buffer === 0
    @test !hasfield(CUDALaunchConfig, :turn_value_buffer)
    base = Octopus._contract_default_initial_rep(16)
    buffer_entry(report) = only(e for e in report if e.name === :turn_value_buffer)
    for P in policies
        @testset let policy = P
            meta = policy_option_schema(P).turn_value_buffer
            backend = backend_type(P())
            @test meta.option_type === Union{Int,Symbol}
            @test meta.consumer === :turn_values && meta.supported_backends === (backend,)
            @test meta.category === :execution && !meta.perturbs_timing
            @test occursin("64 MiB", meta.meaning) && occursin("inactive", meta.meaning)
            @test meta.default === P().turn_value_buffer === 0
            for bad in (-1, true, false, 0.0, 1.0, 1.5, :other, "7", nothing, missing, typemax(UInt))
                err = try
                    P(; turn_value_buffer=bad)
                    nothing
                catch e
                    e
                end
                @test err isa ArgumentError && occursin("turn_value_buffer", sprint(showerror, err))
            end
            for (input, request) in ((UInt8(0), 0), (Int16(7), 7), (typemax(Int), typemax(Int)), (:auto, :auto))
                p = P(; turn_value_buffer=input)
                @test Octopus._turn_value_buffer(p) === request
                entry = buffer_entry(configuration_report(p))
                @test entry.requested === request && entry.consumer === meta.consumer
                @test entry.status === :unresolved && entry.resolved === nothing
            end
            if backend === CPUThreadsBackend || CUDA_TESTS_ACTIVE
                rep = Octopus._contract_rep_for_backend(base, backend)
                for request in (7, :auto)
                    p = P(; turn_value_buffer=request)
                    @test Octopus._turn_value_buffer(Octopus._resolve_execution_policy(p, rep)) === request
                    @test buffer_entry(configuration_report(p, rep)) == buffer_entry(configuration_report(p))
                    task_report = configuration_report(TrackingTask((DriftSpec(L=0.0),); policy=p), rep)
                    @test buffer_entry(task_report.policy).requested === request
                end
            else
                @test_skip "CUDA storage is unavailable for the turn_value_buffer resolution check"
            end
        end
    end
    # A task applies explicit placements before handing its policy to the launches.
    cut = Octopus.ResolvedCUDAExecutionPolicy(0, 128, 3, SegmentCuts(2), 7)
    launch = Octopus._with_segments(cut, :auto)
    @test launch.segments === :auto && launch.turn_value_buffer === 7
    @test Octopus._composed_cpu_policy(MultiProcessExecutionPolicy(turn_value_buffer=:auto)).turn_value_buffer === :auto
    for P in (CPUThreadsExecutionPolicy, CUDAExecutionPolicy)
        labels = [Octopus._measure_label(P(; turn_value_buffer=k)) for k in (0, 7, :auto)]
        @test allunique(labels) && occursin("turn_value_buffer=7", labels[2])
    end
    task = TrackingTask((CorrectorSpec{Float64}(hkick=2.0^-20 * TURN),))
    variants = [CPUThreadsExecutionPolicy(threads=1, turn_value_buffer=k) for k in (0, 7, :auto)]
    report = measure_execution(task, base; variants, turns=9, repeats=1)
    @test length(report.variants) == length(variants)
    for (v, p, fills) in zip(report.variants, variants, (9, 2, 1))
        receipt = only(r.values for r in v.receipts if r.consumer === :turn_values)
        @test v.matches && all(r -> r.bitwise, v.comparison)
        @test buffer_entry(v.configuration).requested === receipt.requested_turn_value_buffer === p.turn_value_buffer
        @test receipt.fills == fills
        @test Octopus._turn_value_buffer_applied(receipt, p.turn_value_buffer, 9, receipt.row_bytes)
        # The request is still present when the consumer counter is wrong.
        wrong = merge(receipt, (fills=fills + 1,))
        @test !Octopus._turn_value_buffer_applied(wrong, p.turn_value_buffer, 9, receipt.row_bytes)
    end
end
@testset "GPU line segments: the four forms are checked by name, the planner is the converted layout, the placement walk is the compile's" begin
    # docs/design/gpu_line_segments.md (plan step 8): `segments` on `CUDALaunchConfig`. The CPU half: every
    # form's construction refusals name the input and give a working spelling (built here as written); the
    # schema and the report carry the option; the layout rule and the greedy planner on synthetic members; the
    # task-side resolution's placement walk (`_physics_placements`) counted against the compiled line on every
    # line shape a task takes (it mirrors `_append_runtime_line!` without compiling, and `execute!` refuses a
    # disagreement by name); the sub-line grouping and the kept-whole test the refusals read.
    refusal(f) = try
        f(); "ACCEPTED"
    catch err
        err isa ArgumentError ? sprint(showerror, err) : rethrow()
    end
    for (bad, words, remedy) in (
            (() -> MaxSegment(), "exactly one of `elements = n` or `bytes = b`; got neither", () -> MaxSegment(elements=200)),
            (() -> MaxSegment(elements=4, bytes=8), "got both", () -> MaxSegment(bytes=16384)),
            (() -> MaxSegment(elements=0), "must be a positive integer", () -> MaxSegment(elements=200)),
            (() -> MaxSegment(bytes=true), "must be a positive integer", () -> MaxSegment(bytes=16384)),
            (() -> MaxSegment(elements=2.5), "each keyword is a positive integer", () -> MaxSegment(elements=200)),
            (() -> SegmentCuts(), "names no cut", () -> SegmentCuts(41)),
            (() -> SegmentCuts(1), "position 1 starts the line and cuts nothing", () -> SegmentCuts(41)),
            (() -> SegmentCuts(""), "an empty selector", () -> SegmentCuts("RING/CELL[5]")),
            (() -> SegmentCuts(3, 3), "repeats a cut", () -> SegmentCuts(3)),
            (() -> SegmentCuts(2.5), "a cut is a position", () -> SegmentCuts(41, "RING/CELL[5]")),
            (() -> SubLines(level=0), "level must be a positive integer", () -> SubLines(level=1, per_segment=1)),
            (() -> SubLines(per_segment=1.5), "both are positive integers", () -> SubLines(level=1, per_segment=1)),
            (() -> CUDALaunchConfig(segments=:fewest), "`segments` is `:auto`, `MaxSegment(...)`", () -> CUDALaunchConfig(segments=:auto)),
            (() -> CUDALaunchConfig(segments=3), "`segments` is `:auto`", () -> CUDALaunchConfig()))
        @testset let words = words
            @test occursin(words, refusal(bad))
            @test refusal(remedy) == "ACCEPTED"
        end
    end
    # printed in their own spelling (refusals, receipts and reports name the form as written)
    @test sprint(show, MaxSegment(elements=3)) == "MaxSegment(elements = 3)"
    @test sprint(show, MaxSegment(bytes=4096)) == "MaxSegment(bytes = 4096)"
    @test sprint(show, SegmentCuts(41, "RING/CELL[5]")) == "SegmentCuts(41, \"RING/CELL[5]\")"
    @test sprint(show, SubLines(level=2, per_segment=4)) == "SubLines(level = 2, per_segment = 4)"
    # the option: its default, its schema entry and consumer, the report row, the resolved policy's field
    @test CUDALaunchConfig().segments === :auto
    schema = policy_option_schema(CUDAExecutionPolicy).segments
    @test schema.default === :auto && schema.consumer === :cuda_fused_launch && CUDABackend in schema.supported_backends
    @test validate_configuration_metadata()
    seg_row(p) = only(e for e in configuration_report(p) if e.name === :segments)
    @test seg_row(CUDAExecutionPolicy()).status === :unresolved
    @test seg_row(CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=MaxSegment(bytes=4096)))).status === :resolved
    @test !hasfield(CPUThreadsExecutionPolicy, :segments) && !hasfield(MultiProcessExecutionPolicy, :segments)
    @test Octopus.ResolvedCUDAExecutionPolicy(0, 64, :auto).segments === :auto     # the three-argument form
    # an explicit form on a route without placements is refused by name (the bare `track!`, a StrongStrongTask)
    explicit = Octopus.ResolvedCUDAExecutionPolicy(0, 256, :auto, SegmentCuts(3))
    m = refusal(() -> Octopus._reject_explicit_segments(explicit, "a `StrongStrongTask`"))
    @test occursin("SegmentCuts(3)` on a `StrongStrongTask`", m) && occursin("TrackingTask(line; policy = CUDAExecutionPolicy(", m)
    @test refusal(() -> Octopus._reject_explicit_segments(Octopus.ResolvedCUDAExecutionPolicy(0, 256, :auto, MaxSegment(elements=2)), "x")) == "ACCEPTED"
    @test refusal(() -> Octopus._reject_explicit_segments(Octopus.ResolvedCPUExecutionPolicy(2), "x")) == "ACCEPTED"
    # the layout rule: Julia's tuple layout of the members (checked against a real tuple type)
    types = (Float64, Int32, Tuple{}, NTuple{3,Float32}, Int8, Float64)
    sizes = [sizeof(t) for t in types]
    aligns = [Base.datatype_alignment(t) for t in types]
    for (a, b) in ((1, 6), (2, 6), (2, 5), (3, 4), (5, 6))
        @testset let run = (a, b)
            @test Octopus._segment_layout_bytes(sizes, aligns, a, b) == Base.aligned_sizeof(Tuple{types[a:b]...})
        end
    end
    # the greedy planner: the fewest segments within the budget and the count, a member too large alone refused
    s8, a8 = [88, 24, 32, 0, 20, 16, 16, 84], [8, 4, 4, 1, 4, 4, 4, 4]          # the stage-0 cycle in Float32
    @test Octopus._greedy_segment_starts(repeat(s8, 4), repeat(a8, 4), 280, typemax(Int)) == [1, 9, 17, 25]
    @test Octopus._greedy_segment_starts(repeat(s8, 4), repeat(a8, 4), 10_000, 5) == collect(1:5:32)
    @test Octopus._greedy_segment_starts(repeat(s8, 4), repeat(a8, 4), 10_000, typemax(Int)) == [1]
    @test occursin("needs 504 bytes of kernel arguments alone",
                   refusal(() -> Octopus._greedy_segment_starts([10, 500, 10], [8, 8, 8], 100, typemax(Int))))
    # the placement walk against the compiled line, on every shape a task takes: a dissolved line with
    # sub-lines, a kept-whole (misaligned) sub-line, an in-line observer, a tuple of specs, nested tuples,
    # a compiled op, and every line of the split class's point
    cell = BeamLine("CELL", QuadrupoleSpec(L=0.3, k1=1.6), DriftSpec(L=1.0), QuadrupoleSpec(L=0.3, k1=-1.6), DriftSpec(L=1.0))
    girder = BeamLine("GIRDER", QuadrupoleSpec(L=0.2, k1=0.1), DriftSpec(L=0.2); x_offset=1.0e-4)
    ring = BeamLine("RING", ThinRFCavitySpec(1.0e8; voltage=1.0e5, e0=275.0e9, mc2=PMASS_EV), cell, cell,
                    ScheduledObserver(MomentObserver(; name="m"), EveryNSteps(start=0, step=1)), girder, cell)
    shapes = Any[("ring", ring), ("tuple of specs", (DriftSpec(L=1.0), MarkerSpec(), DriftSpec(L=2.0))),
                 ("nested tuples", (DriftSpec(L=1.0), (MarkerSpec(), DriftSpec(L=2.0)), compile_runtime(DriftSpec(L=0.5))))]
    append!(shapes, Octopus._cuda_split_point_lines(Float64))
    for (label, line) in shapes
        task = TrackingTask(line; loss_report=false)
        compiled = Octopus._physics_line(Octopus._runtime_entries(task, Octopus._contract_default_initial_rep(4, Float64)))
        @testset let shape = label
            @test length(Octopus._physics_placements(task.elements)) == length(compiled)
        end
    end
    placements = Octopus._physics_placements(TrackingTask(ring; loss_report=false).elements)
    paths = Any[p === nothing ? nothing : getfield(p, :path) for p in placements]
    @test [p === nothing ? "-" : entry_path(p) for p in placements][[1, 2, 10, 11]] ==
          ["RING/THIN_RF_CAVITY", "RING/CELL/QUADRUPOLE", "RING/GIRDER", "RING/CELL[3]/QUADRUPOLE"]
    @test Octopus._sub_line_groups(paths, 1:length(paths), 1) == [1:1, 2:5, 6:9, 10:10, 11:14]
    sel = Octopus._parse_selector("RING/CELL[2]")
    @test findall(p -> Octopus._entry_matches(p, sel), placements) == collect(6:9)
    @test Octopus._selector_inside_kept_whole(Octopus._parse_selector("RING/GIRDER/QUADRUPOLE"), placements) == "RING/GIRDER"
    @test Octopus._selector_inside_kept_whole(Octopus._parse_selector("RING/NOPE"), placements) === nothing
    # The task-side resolution's refusals (fix unit FX-SG, reviewer R3's leads), on the host: the ring's
    # converted layout and a budget. Every remedy a refusal prints is built and resolved through the same rule.
    rtask = TrackingTask(ring; loss_report=false)
    rops = Octopus._physics_line(Octopus._runtime_entries(rtask, Octopus._contract_default_initial_rep(4, Float64)))
    rsizes, raligns = Octopus._cuda_op_layout(rops)
    room(b) = (budget=b, fixed=248, limit=b + 248)
    device_room = room(32516)
    cut_of(seg; r=device_room) = Octopus._resolve_segment_cuts(seg, placements, rops, rsizes, raligns, r)
    # the remedy is the LAST `SegmentCuts(...)` of a refusal (the first is the request it refuses)
    remedy_of(msg) = (ms = collect(eachmatch(r"`(SegmentCuts\(.*?\))`", msg));
                      isempty(ms) ? nothing : Core.eval(Main, Meta.parse(last(ms).captures[1])))
    # R3-1: a selector whose only match starts the line cuts nothing: refused like `SegmentCuts(1)`, the
    # remedy (a cut after its run) accepted
    msg = refusal(() -> cut_of(SegmentCuts("RING/THIN_RF_CAVITY")))
    @test occursin("its only match starts the line", msg) && remedy_of(msg) == SegmentCuts(2) && cut_of(SegmentCuts(2)) == [2]
    # R3-2: a selector reaching a member of a kept-whole line is refused even when it also matches loose
    # placements; the remedy (its loose positions and a cut before the kept-whole line) accepted
    msg = refusal(() -> cut_of(SegmentCuts("RING//QUADRUPOLE")))
    @test occursin("reaches a member of the kept-whole line `RING/GIRDER`", msg) &&
          occursin("it also matches operation(s) 2, 4, 6, 8, 11, 13 outside it", msg)
    @test cut_of(remedy_of(msg)) == [2, 4, 6, 8, 10, 11, 13]
    # a selector naming the kept-whole line itself reaches its members by prefix and is a cut before it
    @test cut_of(SegmentCuts("RING/GIRDER")) == [10]
    # R3-6: every piece over the budget counts; the remedy is the union of their greedy cuts and is accepted
    one_cell = room(Octopus._segment_layout_bytes(rsizes, raligns, 2, 5) + 8)
    msg = refusal(() -> cut_of(SegmentCuts(6); r=one_cell))
    @test occursin("2 segment(s) do not fit", msg) && remedy_of(msg) !== nothing
    @test cut_of(remedy_of(msg); r=one_cell) isa Vector{Int}
    # R3-3: `SubLines(per_segment = 2)` whose pairs do not fit falls back to single sub-lines with one warning
    # and the fallback recorded
    starts, fallback = @test_logs (:warn, r"piece\(s\) did not fit") match_mode=:any Octopus._resolve_sub_lines(
        SubLines(per_segment=2), placements, rops, rsizes, raligns, one_cell)
    @test any(f -> occursin("cut back to single sub-lines", f), fallback) && starts == [2, 6, 10, 11]
    # R3-4: a kept-whole line is a level-1 sub-line: two adjacent girders are two groups, and a line made only
    # of girders has sub-lines
    g2 = BeamLine("G2", QuadrupoleSpec(L=0.2, k1=-0.1), DriftSpec(L=0.2); y_offset=1.0e-4)
    for (label, line, groups, sub_starts) in (("cell, girder, G2, cell", BeamLine("RING2", cell, girder, g2, cell),
                                               [1:4, 5:5, 6:6, 7:10], [5, 6, 7]),
                                              ("girders only", BeamLine("GIRDERS", girder, g2, girder, g2),
                                               [1:1, 2:2, 3:3, 4:4], [2, 3, 4]))
        t = TrackingTask(line; loss_report=false)
        o = Octopus._physics_line(Octopus._runtime_entries(t, Octopus._contract_default_initial_rep(4, Float64)))
        pl = Octopus._physics_placements(t.elements)
        kept = Bool[p !== nothing && getfield(p, :spec) isa ElementSpec{:line} for p in pl]
        sz, al = Octopus._cuda_op_layout(o)
        @testset let kept_whole = label
            @test Octopus._sub_line_groups(Any[getfield(p, :path) for p in pl], 1:length(o), 1, kept) == groups
            @test first(Octopus._resolve_sub_lines(SubLines(), pl, o, sz, al, device_room)) == sub_starts
        end
    end
    # R3-14: a line compiled to one operation (a kept-whole line given whole) is refused as such, remedy `:auto`
    ipm = TrackingTask(BeamLine("IPM", QuadrupoleSpec(L=0.2, k1=0.1), DriftSpec(L=0.2); x_offset=1.0e-4); loss_report=false)
    rep4 = Octopus._contract_default_initial_rep(4, Float64)
    ipm_ops = Octopus._physics_line(Octopus._runtime_entries(ipm, rep4))
    for form in (SegmentCuts(2), SubLines())
        msg = refusal(() -> Octopus._resolve_task_segment_cuts(ipm, Octopus.ResolvedCUDAExecutionPolicy(0, 256, :auto, form),
                                                                 ipm_ops, rep4))
        @testset let one_operation = form
            @test length(ipm_ops) == 1 && occursin("is one operation", msg) && occursin("IPM", msg) &&
                  occursin("use `segments = :auto`", msg)
        end
    end
    # R3-5: `MaxSegment(bytes = b)` below one operation's payload names a larger cap, which the planner accepts
    need = maximum(Octopus._segment_layout_bytes(rsizes, raligns, i, i) for i in eachindex(rsizes))
    msg = refusal(() -> Octopus._greedy_segment_starts(rsizes, raligns, 8, typemax(Int);
                                                       alone_remedy=() -> Octopus._max_segment_bytes_remedy(rsizes, raligns, 32516, typemax(Int))))
    @test occursin("`MaxSegment(bytes = $(need))`", msg) && !occursin("kept-whole line of that size", msg)
    @test Octopus._greedy_segment_starts(rsizes, raligns, need, typemax(Int)) isa Vector{Int}
    # the split class's bound, one per precision, and nothing in another; its judgement (D13): bitwise is a
    # pass anywhere, a difference is judged only at the class's point (a point line, the point's beam of 10000
    # particles, at most 20 turns, the point's RNG) and is a NOT JUDGED diagnostic elsewhere
    @test Octopus._cuda_split_bound(Float64) isa Int && Octopus._cuda_split_bound(Float32) isa Int
    @test Octopus._cuda_split_bound(Float16) === nothing
    rng = Octopus._cross_backend_point_rng()
    mixed = only(l for (k, l) in Octopus._cuda_split_point_lines(Float64) if k == "mixed line")
    beam = Octopus._cuda_split_point_beam(Float64)
    nudged(f) = Phase6DRep((f(a) for a in coordinate_arrays(beam))...)
    small = Octopus._cross_backend_agreement(nudged(a -> a .+ 8 .* eps.(a)), beam)      # a few ulps
    large = Octopus._cross_backend_agreement(nudged(a -> a .* (1 + 1.0e-9)), beam)     # ~ 4.5e6 ulps
    same = Octopus._cross_backend_agreement(beam, beam)
    judge(a; elements=mixed, turns=1, b=beam) = Octopus._cuda_split_judgement(a; elements=elements, turns=turns, beam=b, rng=rng)
    @test judge(same).judged && isempty(judge(same).violations) && judge(same).verdict === :match
    @test judge(small).judged && isempty(judge(small).violations) && judge(small).verdict === :match
    @test judge(large).judged && !isempty(judge(large).violations) && judge(large).verdict === :violation
    off_line = judge(small; elements=mixed[1:end-1])
    @test !off_line.judged && occursin("a line the class was not measured on", off_line.note)
    # off the point the verdict is NOT JUDGED whatever the size, never a match (reviewer R3's lead R3-10)
    @test off_line.verdict === :not_judged && judge(large; elements=mixed[1:end-1]).verdict === :not_judged
    off_turns = judge(small; turns=Octopus._CUDA_SPLIT_TURNS + 1)
    @test !off_turns.judged && occursin("above the measurement point", off_turns.note)
    off_beam = judge(small; b=Octopus._contract_default_initial_rep(1000, Float64))
    @test !off_beam.judged && occursin("outside the measurement point's beam", off_beam.note)
    @test Octopus._cuda_split_at_point(mixed; turns=1, beam=beam, rng=rng).at_point
    # the split's own beam check (the rounding simplification batch, unit U1b: until then it read the per-kind rounding
    # classes' point-beam check, removed with them): exactly `_CUDA_SPLIT_PARTICLES` particles, each bitwise the point
    # beam's, in a measured precision; a prefix, a nudged beam or another type lies off the point
    @test Octopus._cuda_split_point_beam_holds(beam) && Octopus._cuda_split_point_beam_holds(Octopus._cuda_split_point_beam(Float32))
    @test !Octopus._cuda_split_point_beam_holds(Octopus._contract_default_initial_rep(Octopus._CUDA_SPLIT_PARTICLES - 1, Float64))
    @test !Octopus._cuda_split_point_beam_holds(nudged(a -> a .+ 8 .* eps.(a)))
    @test !Octopus._cuda_split_point_beam_holds(Phase6DRep((Float16.(a) for a in coordinate_arrays(beam))...))
    @test !Octopus._cuda_split_at_point(mixed; turns=1, beam=Octopus._contract_default_initial_rep(2000, Float64), rng=rng).at_point
end
if _lane_gate("Physics contracts")
@testset "Physics contracts" begin
    sym = validate(SymplecticityContract())
    @test sym.passed
    @test sym.metrics[:GaussianStrongBeam_residual] <= 5.0e-7

    wsl = validate(HighEnergyWeakStrongLimitContract())
    @test wsl.passed
    @test wsl.metrics[:gaussian_proton_max_abs_error] <= 2.0e-14
    @test wsl.metrics[:pic_luminosity_relative_error] <= 0.08
    # the infinite-energy electron is judged in the PIC half too (2026-10-18
    # audit, F-114; the mirror script's F-239 since fix batch 2): measured
    # 5.4e-20 at the defaults, held at the limit's absolute tolerance
    @test wsl.metrics[:pic_electron_max_abs_change] <= 2.0e-14

    # ~1 min: two 1024-turn strong-strong runs. The contract states the
    # Vlasov-band Yokoya physics per solver: PIC must reproduce it, and the
    # soft-Gaussian moment closure must FAIL it — that failure is the
    # documented model limitation, asserted here on purpose (converged
    # values: PIC 1.20, gaussian 1.10, Vlasov band 1.2-1.3).
    coh = validate(CoherentModePhysicsContract())          # solver = :pic
    @test coh.passed
    gau = validate(CoherentModePhysicsContract(solver=:gaussian))
    @test !gau.passed
    @test gau.metrics[:lambda_x] < coh.metrics[:lambda_x]
    @test gau.metrics[:lambda_y] < coh.metrics[:lambda_y]
    @test abs(gau.metrics[:sigma_drift_x]) <= 2.0e-4   # closure still gets the sigma mode right

    # The THIRD solver branch. `solver=:gaussian_pic` is one of the three the
    # contract's docstring declares, and one it declares PASSING, and it was
    # executed by no test and no validation script -- the docstring's claim
    # "the PIC-based solvers pass" carried a runner for one of the two
    # (2026-08-05_b audit, U4-15). It does pass; that is what made it cheap
    # to close rather than a reason to leave it unrun.
    gpic = validate(CoherentModePhysicsContract(solver=:gaussian_pic))
    @test gpic.passed
    @test occursin("gaussian_pic", gpic.message)
    # It is a PIC-based solver, so it must land with :pic and not with the
    # soft-Gaussian closure that is documented to fail.
    @test gpic.metrics[:lambda_x] > gau.metrics[:lambda_x]
    @test gpic.metrics[:lambda_y] > gau.metrics[:lambda_y]

    # The physics identity contract of the Twiss and dispersion analysis
    # (stage 6): every expected diagnostic fires and the worst identity row at
    # its frozen multiplier stays under the tree-side pin `_ST6_PIN` (one half;
    # the constant and its rule sit above the stage 6 testset, which asserts
    # it per row, prints the full slug table and runs the negatives; ~1 s after
    # compile). This block kept its own literal one-tenth pin when 21bce7d
    # moved the stage 6 testset's two to one half, and CI run 437 (2026-09-13,
    # the ubuntu runner) was red here at 0.1537, the same worst ratio run 436
    # had shown:
    # the runner's CPU class puts three rows between 0.11 and 0.16 where both
    # measured arms stay under 0.095. One constant now, read by the stage 6
    # tripwire `_st6_pin_lines`, so the pin cannot move in one place only.
    idc = validate(TwissDispersionIdentityContract())
    @test idc.passed
    @testset let worst = idc.metrics[:worst_identity], ratio = idc.metrics[:worst_ratio]
        @test ratio <= _ST6_PIN
    end
    @test idc.metrics[:diagnostics_silent] == 0
    # The light external-reference contract (stage 8): re-runs the convention
    # rows of the MAD-X, PTC and xtrack benchmarks on the committed tables of
    # validation/reference/ (external optics against analyze of the converted
    # map); the twins and the nst ladders stay in the validation scripts.
    ext = validate(TwissExternalReferenceContract())
    @test ext.passed
    @test ext.metrics[:rows_madx] > 0
    @test ext.metrics[:rows_ptc] > 0
    @test ext.metrics[:rows_xtrack] > 0
    @test ext.metrics[:failed] == 0
    # every PTC row is read by one layer (stage 9, U10a-1-1): the coverage row fails when a layer label is not one the
    # reader knows, where before the rows vanished silently (97 of 111 in the stage 9 probe)
    let dir = Octopus._extref_reference_dir(TwissExternalReferenceContract()), c = TwissExternalReferenceContract()
        tab = Octopus._extref_read_wide(Octopus._extref_table_path(dir, "ptc_twiss_madx_"))
        rows0 = Octopus._ExtRefRow[]; Octopus._extref_ptc_rows!(rows0, c, tab)
        cov0 = rows0[findfirst(x -> x.quantity == "layer_rows_present", rows0)]
        @test cov0.passed && cov0.octopus == cov0.external == length(tab.rows) && length(tab.rows) == 10
        rows1 = Dict{String,String}[Dict(k => (k == "layer" && v == "5d" ? "5D" : v) for (k, v) in row) for row in tab.rows]
        rows = Octopus._ExtRefRow[]; Octopus._extref_ptc_rows!(rows, c, Octopus._ExtRefTable(tab.path, tab.header, tab.columns, rows1))
        cov = rows[findfirst(x -> x.quantity == "layer_rows_present", rows)]
        @test !cov.passed && cov.octopus == length(tab.rows) - 3 && cov.external == length(tab.rows) && length(rows) < length(rows0)
    end
    # the coupled rows' BETA12/BETA21 index-order gate fails when neither reading matches (stage 9, R2-5-1)
    let c = TwissExternalReferenceContract(), bm = [1.0 5.0; 7.0 1.0]
        rows = Octopus._ExtRefRow[]
        Octopus._extref_ptc_index_order_rows!(rows, c, "K2", Dict("BETA12_start" => "5", "BETA21_start" => "7"), bm, 1, 2)
        @test length(rows) == 2 && all(x.passed for x in rows)                  # decided (mode, plane) at TOL-C
        rows = Octopus._ExtRefRow[]
        Octopus._extref_ptc_index_order_rows!(rows, c, "K2", Dict("BETA12_start" => "2", "BETA21_start" => "3"), bm, 1, 2)
        @test length(rows) == 2 && !any(x.passed for x in rows)                 # both readings miss: the closer one is gated and fails
        rows = Octopus._ExtRefRow[]
        Octopus._extref_ptc_index_order_rows!(rows, c, "K2", Dict("BETA12_start" => "5", "BETA21_start" => "5"), [1.0 5.0; 5.0 1.0], 1, 2)
        @test isempty(rows)                                                     # both readings match: undecided, no gated row, as before
    end
    # No ratio pin here: `passed` requires `failed == 0`, and a row fails when
    # its difference exceeds its own class bound, so the worst ratio is at most
    # one by construction. `_st6_pin_lines` reads this block and requires every
    # `@test ... ratio <= ...` line to name `_ST6_PIN`; a literal pin on this
    # contract's ratio tripped it in the first stage 8 gate attempt (2026-09-15).
end
end # _lane_gate("Physics contracts")

@testset "Effectiveness fixtures refuse exhausted stream ranges before any claim" begin
    O = Octopus
    limit = typemax(UInt64)
    edge = limit - 1_000_000
    _with_fixture_registry() do registry
        for (start, occupied) in ((edge, ()), (edge-1, (limit,)), (edge, (limit,)),
                                  (edge+1, ()), (edge+2, ()), (limit, ()))
            reset_rng_id_counter!(start)
            for id in occupied
                claim_rng_id!(id; consumer=:beam)
            end
            result = O._particle_tune_effectiveness(CPUThreadsBackend)
            @test result.status === :failed && occursin("rng_id", result.message)
            @test result.metrics[:receipts_checked] == 7
            @test O._GLOBAL_RNG_ID_COUNTER[] == start
            @test Set(keys(registry.explicit)) == Set(occupied)
        end
        reset_rng_id_counter!(edge-2)
        claim_rng_id!(limit-1; consumer=:beam)
        result = O._particle_tune_effectiveness(CPUThreadsBackend)
        @test result.passed && result.metrics[:receipts_checked] == 9
        @test result.metrics[:streams] === (limit-2, limit)
        @test all(id -> O._rng_id_held_by(id, :particle_tunes), (limit-2, limit))
        @test registry.explicit[limit-1].classes == [:beam]
        @test O._GLOBAL_RNG_ID_COUNTER[] == edge-2

        # The beam probe normally advances the automatic sequence once. Its
        # two explicit streams must both fit before even that advance.
        for start in (edge-1, edge, edge+1, limit)
            reset_rng_id_counter!(start)
            beam = O._beam_initialization_effectiveness(CPUThreadsBackend)
            @test beam.status === :failed && occursin("rng_id", beam.message)
            @test beam.metrics[:receipts_checked] == 0
            @test O._GLOBAL_RNG_ID_COUNTER[] == start && isempty(registry.explicit)
        end
        reset_rng_id_counter!(edge-3)
        claim_rng_id!(edge-2; consumer=:turn_rule)
        beam = O._beam_initialization_effectiveness(CPUThreadsBackend)
        @test beam.passed && beam.metrics[:receipts_checked] == 15
        @test O._GLOBAL_RNG_ID_COUNTER[] == edge-1
        @test all(id -> O._rng_id_held_by(id, :beam), (edge-1, limit-1, limit))
        @test registry.explicit[edge-2].classes == [:turn_rule]
    end
end

@testset "Fixture stream groups match the free UInt64 range" begin
    _with_fixture_registry() do registry
        O = Octopus
        limit = typemax(UInt64)
        edge = limit - 1_000_000
        trials = O._tune_trial_builders()
        artifacts = O._ARTIFACT_STREAM_BUILDERS
        # An independent integer enumeration, including holes in the last
        # six candidates and both kinds of offset wrap (zero and positive).
        for (builders, classes) in (
                (trials, (:particle_tunes, :particle_tunes)),
                (artifacts, (:turn_rule, :bpm_observer, :turn_rule, :bpm_observer)),
                ((trials..., artifacts...), (:particle_tunes, :particle_tunes,
                    :turn_rule, :bpm_observer, :turn_rule, :bpm_observer)))
            n = length(classes)
            @test length(builders) == n
            for (start, busy) in ((65535, (1065535,1065537,1065540)),
                                  (edge-8, (limit-8, limit-6, limit-1)),
                                  (edge-(n-1), ()), (edge-(n-1), (limit,)),
                                  (edge-3, (limit-2,)), (edge-1, ()), (edge, ()),
                                  (edge, (limit,)), (edge+1, ()), (edge+2, ()),
                                  (edge+106, ()), (limit, ()))
                reset_rng_id_counter!(start)
                for id in busy
                    claim_rng_id!(id; consumer=:beam)
                end
                lo = big(start) + 1_000_000
                free = UInt64[i for i in lo:min(big(limit), lo+n+length(busy)-1) if i ∉ busy]
                expected = Dict{UInt64,Symbol}(id => :beam for id in busy)
                if length(free) < n
                    @test_throws "rng_id" O._fixture_streams(builders)
                else
                    actual = O._fixture_streams(builders)
                    # Read the constructors' stored ids separately from the registry.
                    ids = map(actual, classes) do consumer, kind
                        kind === :turn_rule && return consumer.source.rng_id
                        kind === :bpm_observer && return consumer.rng_id
                        @test first(consumer) == getparam(last(consumer), :rng_id)
                        first(consumer)
                    end
                    @test ids === Tuple(free[1:n])
                    merge!(expected, Dict(zip(ids, classes)))
                end
                @test O._GLOBAL_RNG_ID_COUNTER[] == start
                @test Dict(id => c.classes for (id,c) in registry.explicit) ==
                      Dict(id => [kind] for (id,kind) in expected)
            end
        end

        # With space for just one pair of outputs, competing callers must
        # produce exactly one whole group and one refusal.
        reset_rng_id_counter!(edge-3)
        requests = map(1:2) do _
            Threads.@spawn try
                O._fixture_streams(artifacts)
            catch err
                err
            end
        end
        results = fetch.(requests)
        @test count(r -> r isa Tuple && length(r) == 4, results) == 1
        @test count(r -> r isa ArgumentError && occursin("rng_id", r.msg), results) == 1
        @test length(registry.explicit) == 4 && O._GLOBAL_RNG_ID_COUNTER[] == edge-3
    end
end
