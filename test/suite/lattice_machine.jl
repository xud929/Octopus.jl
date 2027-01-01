# ---------------------------------------------------------------------------
# The line layer and the machine description: `BeamLine`, `Lattice`,
# `Machine` (a Machine where a line is expected refused by name), the knob
# system and the derivative path, the TOML snapshot, `@elements`,
# `with_overrides`, the floor plan, patches and surveys, the reference ramp.
# Peeled from `legacy.jl` on 2026-12-05 by `test/move_testsets.jl` for stage
# 2 of the parallel gate (owner decision 2 of
# docs/history/owner_decisions_2026_12_05.md). Selectable alone through
# `only=lattice_machine`.
# ---------------------------------------------------------------------------

@testset "MAD-X survey consistency" begin
    # The arc survey against MAD-X's own expansion, element for element:
    # nesting, reflection (reverse here, -half there), heavy curvature (bend
    # L is the ARC in both codes), rbend-as-sbend-with-faces, cavities with
    # drift-space L. docs/theory/arc_survey_and_velocity_slip.md Sec. 1.
    r = validate(MADXSurveyConsistencyContract())
    @test r.status === :passed
    @test r.metrics[:cases] == length(Octopus._madx_survey_reference_lines())
    @test r.metrics[:max_deviation] <= 1e-12

    # The floor plan's own invariants, independent of the committed table
    # (docs/theory/floor_plan_survey.md). The extraction identity is the
    # note's load-bearing anchor: the angles of W = R_s(0.3) R_y(-0.5)
    # R_s(-0.3) must be the MAD-X-measured triple to the last digit.
    ft = survey((SBendSpec(L=2.0, angle=0.5, ref_tilt=0.3),))[end]
    @test isapprox(ft.theta, -0.4810158446769440; atol=1e-15)
    @test isapprox(ft.phi, -0.1421582627151752; atol=1e-15)
    @test isapprox(ft.psi, -0.0349203257492635; atol=1e-15)
    # Ring closure: eight 45-degree bends with drifts return the frame to
    # the origin -- the global integration no per-element comparison gives.
    ring = Tuple(vcat([[SBendSpec(L=1.0, angle=pi/4), DriftSpec(L=2.0)]
                       for _ in 1:8]...))
    fr = survey(ring)[end]
    @test maximum(abs, fr.position) < 1e-13
    @test abs(fr.theta) < 1e-13         # atan2 wraps -2pi to 0
    # Misalignments and body tilt never move the survey; ref_tilt does.
    fm = survey((SBendSpec(L=2.0, angle=0.5, x_offset=1e-3, tilt=0.2),))[end]
    f0 = survey((SBendSpec(L=2.0, angle=0.5),))[end]
    @test fm.position == f0.position && fm.psi == f0.psi
    # The patch's geometric step and its tracking map are ONE transformation
    # read two ways (floor-plan note §4 item 2): a particle launched on the
    # new reference — old-frame direction along the new s-hat, transverse
    # position back-projected through the longitudinal offset — must track
    # to transverse zeros, in BOTH conventions and with all angles nonzero
    # (single rotations cannot distinguish the composition orders).
    for conv in (:bmad, :madx)
        pspec = PatchSpec(dx=0.01, dy=-0.02, dz=0.03, angle_x=0.05,
                          angle_y=-0.04, angle_s=0.08, convention=conv)
        d, R = Octopus._floor_step(pspec)
        pop = compile_runtime(pspec)
        out = pop(d[1] - d[3] * R[3] / R[9], R[3],
                  d[2] - d[3] * R[6] / R[9], R[6], 0.0, 0.0)
        @test maximum(abs, out[1:4]) < 1e-14
    end

    # Discriminating power, the PTC precedent: a table missing a case must
    # fail naming it, and a corrupted length must fail on the numbers.
    source = Octopus._madx_survey_reference_path(MADXSurveyConsistencyContract())
    mktempdir() do dir
        truncated = joinpath(dir, "survey_madx_truncated.tsv")
        open(truncated, "w") do io
            for line in eachline(source)
                startswith(line, "curved_heavy\t") && continue
                println(io, line)
            end
        end
        narrowed = validate(MADXSurveyConsistencyContract(path=truncated))
        @test narrowed.status === :failed
        @test occursin("curved_heavy", narrowed.message)

        corrupted = joinpath(dir, "survey_madx_corrupted.tsv")
        open(corrupted, "w") do io
            for line in eachline(source)
                println(io, startswith(line, "flat_fodo\t1\t") ?
                    replace(line, "0.45" => "0.46") : line)
            end
        end
        bad = validate(MADXSurveyConsistencyContract(path=corrupted))
        @test bad.status === :failed
        @test occursin("flat_fodo", bad.message)
    end

    # RBendSpec's MAD-X bridge: `chord` folds to the arc at construction
    # (L = chord·(θ/2)/sin(θ/2), MAD-X RBARC semantics) and the stored L is
    # the arc, like every Octopus element. The physical agreement with a true
    # MAD-X rbend is the contract's rbend_chord fixture above (deviation 0.0
    # at full TFS precision); these pin the constructor semantics around it.
    rb = RBendSpec(chord=2.0, angle=0.5)
    @test Octopus.param(rb, :L) == 2.0 * 0.25 / sin(0.25)
    @test Octopus.param(RBendSpec(chord=1.3, angle=0.0), :L) == 1.3
    @test_throws ArgumentError RBendSpec(chord=2.0, L=2.02, angle=0.5)
    @test_throws ArgumentError RBendSpec(angle=0.5)
    # `chord` is folded and never stored, so a placement override named
    # `chord` would be a silent no-op; the guard refuses it with the
    # conversion in the message (the `angle` precedent).
    line = BeamLine("rbline", rb, DriftSpec(L=1.0))
    entry = Octopus.line_entries(line)[1]
    err = try
        entry.chord = 1.9
        nothing
    catch e
        e
    end
    @test err isa ArgumentError && occursin("sin(angle/2)", sprint(showerror, err))
end
@testset "knob_report over a container reports the wiring" begin
    # The container-scoped overload (2026-08-14): the registry view lists the
    # knob NAMESPACE; this one answers what a knob actually drives in a given
    # line -- both directions, expression text and evaluated value per site,
    # derived on demand from the specs (never registered, so never stale).
    # Reference designs measured first: Tao's lord/slave tables and Xsuite's
    # xdeps controlled_targets; MAD-X has forward only, elegant neither.
    @knob krw_report.bus::Float64 = 2.0
    @knob krw_report.trim::Float64 = 0.1
    qf = ElementSpec{:quadrupole}(; L=0.4,
                                  kn=(0.0, @knob_expr(0.5 * krw_report.bus)))
    qd = ElementSpec{:quadrupole}(; L=0.4, kn=(0.0, -0.3))
    line = BeamLine("krwline", qf, DriftSpec(L=1.0), qd)
    # the trim-supply pattern: an OVERRIDE that is an expression
    Octopus.line_entries(line)[3].kn =
        (0.0, @knob_expr(-0.5 * krw_report.bus + krw_report.trim))
    buf = IOBuffer()
    knob_report(line; io=buf)
    out = String(take!(buf))
    @test occursin("By knob:", out) && occursin("By site:", out)
    @test occursin("krwline/QUADRUPOLE :: kn[2] = 0.5 * krw_report.bus  (= 1.0)",
                   out)
    @test occursin("krwline/QUADRUPOLE[2]", out)     # override site, by path
    @test occursin("krw_report.trim", out)
    # a bare KnobRef binding is a wiring edge to that knob (knob_dependencies
    # reports a ref's OWN deps, empty for an independent knob; the report
    # must not lose the site)
    knob_report((ElementSpec{:multipole}(; L=0.3,
                     kn=(0.0, @knob_expr(krw_report.bus), 8.0)),); io=buf)
    tup = String(take!(buf))
    @test occursin("elements[1] (multipole) :: kn[2] = krw_report.bus", tup)
    @test occursin("[knobs: krw_report.bus]", tup)
    # prefix keeps only sites reading a matching knob
    knob_report(line; prefix="krw_report.trim", io=buf)
    filtered = String(take!(buf))
    @test occursin("QUADRUPOLE[2]", filtered)
    @test !occursin("kn[2] = 0.5 *", filtered)
    # loud empties
    knob_report((DriftSpec(L=1.0),); io=buf)
    @test occursin("No knob-driven parameters", String(take!(buf)))
    knob_report(line; prefix="krw_report.nosuch", io=buf)
    @test occursin("No knob-driven parameters under", String(take!(buf)))
    # The prefix is a NAMESPACE, not a string prefix: the wiring view filters
    # through the one predicate `_knob_under_prefix` that `list_knobs` and the
    # registry's `knob_report(; prefix)` use (fix batch 3, 2026-10-21: unit M
    # introduced the predicate, unit K found the wiring view's own `startswith`;
    # the integrator joined them). "krw_report.tri" selects nothing although it
    # is a string prefix of "krw_report.trim"; "krw_report" selects both sites.
    knob_report(line; prefix="krw_report.tri", io=buf)
    @test occursin("No knob-driven parameters under", String(take!(buf)))
    knob_report(line; prefix="krw_report", io=buf)
    both = String(take!(buf))
    @test occursin("kn[2] = 0.5 * krw_report.bus", both) && occursin("QUADRUPOLE[2]", both)
end
if _lane_gate("script mode picks up the ForwardDiff rules")
@testset "script mode picks up the ForwardDiff rules" begin
    # The `_HAS_FORWARDDIFF_SCRIPT_MODE` branch in src/Octopus.jl is dead under
    # every committed invocation: `--project=.` cannot import ForwardDiff (it is
    # a weak dependency and is not in the Manifest), and the suite runs in
    # package mode where the flag is false by design and the extension takes
    # over. So the branch was executed by no gate at all -- correct today,
    # verified by hand, protected by nothing (2026-08-05_b audit, U12-20).
    #
    # Exercised in a subprocess with its OWN environment, because that is the
    # only configuration in which the branch is reachable: a user project that
    # happens to carry ForwardDiff. Skipped rather than failed when the
    # environment cannot be built (no network on a CI runner), and the skip is
    # LOUD -- an @info, not silence.
    if get(ENV, "OCTOPUS_SKIP_SCRIPT_MODE_TEST", "0") == "1"
        @info "script-mode ForwardDiff test skipped by OCTOPUS_SKIP_SCRIPT_MODE_TEST"
        @test_skip "OCTOPUS_SKIP_SCRIPT_MODE_TEST=1: the script-mode ForwardDiff branch was not exercised this run"
    else
        root = pkgdir(Octopus)
        script = """
        import Pkg
        Pkg.activate(temp = true, io = devnull)
        Pkg.add(["ForwardDiff", "CUDA", "FFTW", "HDF5", "JLD2", "NVTX",
                 "SpecialFunctions", "Adapt"], io = devnull)
        include(joinpath("$(root)", "src", "Octopus.jl"))
        using .Octopus
        println("FLAG=", Octopus._HAS_FORWARDDIFF_SCRIPT_MODE)
        println("META=", validate_element_metadata().passed)
        """
        out = try
            # An explicit JULIA_LOAD_PATH: `Pkg.test` runs its child with the
            # variable set to empty, and `Base.julia_cmd()` inherits the
            # environment, so a naive subprocess cannot even find `Pkg`.
            cmd = addenv(`$(Base.julia_cmd()) --startup-file=no -e $script`,
                         "JULIA_LOAD_PATH" => "@:@v#.#:@stdlib",
                         "JULIA_PROJECT" => nothing)
            read(cmd, String)
        catch err
            @info "script-mode ForwardDiff environment could not be built; \
                   branch NOT exercised this run" err
            ""
        end
        if !isempty(out)
            # The flag must be TRUE: if it is false the environment did not
            # actually carry ForwardDiff and the test proved nothing.
            @test occursin("FLAG=true", out)
            @test occursin("META=true", out)
        else
            @test_broken false      # visible in the summary, unlike a silent skip
        end
    end
end
end # _lane_gate("script mode picks up the ForwardDiff rules")
if _lane_gate("ForwardDiff differentiates the lattice")
@testset "ForwardDiff differentiates the lattice" begin
    # Octopus takes NO runtime dependency on ForwardDiff. It works because the
    # element layer is generic in its number type, so this testset is here to
    # keep it that way -- and to reach two things complex-step cannot:
    # second derivatives, and the solenoid, whose kernel already uses complex
    # arithmetic internally so the complex-step trick cannot nest inside it.
    u = [1.0e-3, 1.0e-4, -0.5e-3, 2.0e-4, 0.0, 1.0e-3]
    S6 = kron(Matrix{Float64}(I, 3, 3), [0.0 1.0; -1.0 0.0])
    qf = QuadrupoleSpec(L=0.4, k1=1.7, nst=4)
    qd = QuadrupoleSpec(L=0.4, k1=-1.7, nst=4)
    dr = DriftSpec(L=0.6)
    bend = SBendSpec(L=1.1, angle=0.198, k1=0.3, e1=0.05, e2=0.05, nst=4)
    ops = [compile_runtime(e) for e in BeamLine("CELL", qf, dr, bend, dr, qd, dr)]
    track(v) = collect(foldl((c, o) -> o(c...), ops; init=Tuple(v)))

    # 1. the transfer matrix, against the complex step the suite already trusts
    J = ForwardDiff.jacobian(track, u)
    Jcs = zeros(6, 6)
    for j in 1:6
        v = ComplexF64.(u)
        v[j] += 1e-30im
        Jcs[:, j] = imag.(collect(foldl((c, o) -> o(c...), ops; init=Tuple(v)))) ./ 1e-30
    end
    @test maximum(abs, J .- Jcs) < 1.0e-13
    @test maximum(abs, J' * S6 * J - S6) < 1.0e-13

    # 2. derivatives with respect to PARAMETERS, which is what the number-type
    #    sweep bought and what a transfer matrix alone cannot give.
    obj(p) = begin
        line = BeamLine("CELL",
            QuadrupoleSpec(L=0.4, k1=p[1], nst=4), DriftSpec(L=0.6),
            SBendSpec(L=1.1, h=p[2], b0=p[2], k1=0.3, e1=0.05, e2=0.05, nst=4),
            DriftSpec(L=0.6), QuadrupoleSpec(L=0.4, k1=-p[1], nst=4, x_offset=p[3]),
            DriftSpec(L=0.6))
        o = foldl((c, e) -> compile_runtime(e)(c...), line; init=Tuple(eltype(p).(u)))
        return o[1]^2 + o[3]^2
    end
    p0 = [1.7, 0.18, 1.0e-4]
    g = ForwardDiff.gradient(obj, p0)
    for (i, h) in ((1, 1e-6), (2, 1e-6), (3, 1e-8))
        e = zeros(3); e[i] = h
        @test g[i] ≈ (obj(p0 .+ e) - obj(p0 .- e)) / 2h rtol = 1.0e-5
    end

    # 3. a Hessian. Complex-step is first order only and cannot check this at
    #    all, so nesting is genuinely new coverage -- it also exercises
    #    ForwardDiff's tag machinery, which is what stops an inner perturbation
    #    leaking into the outer one.
    H = ForwardDiff.hessian(obj, p0)
    # Near-exact, not bit-exact: nested-dual Hessians are not guaranteed
    # bit-symmetric, and the u^8 series terms the 2026-08-05 campaign added
    # to the curvature helpers (U10-5/6) round one ij/ji pair differently at
    # 4.3e-19 — one ulp at this scale. The old `== 0.0` held only by
    # arithmetic accident; the FD value pins below carry the discriminating
    # power.
    @test maximum(abs, H .- H') <= 8 * eps() * max(1.0, maximum(abs, H))
    @test all(isfinite, H)
    #    Symmetric and finite alone cannot see a wrong-but-finite value, so pin
    #    every column against a central finite difference of the gradient --
    #    which item 2 already pinned against differences of obj itself.
    #    Measured agreement 4e-9..9e-8, so rtol=1e-5 leaves >100x headroom.
    for (j, h) in ((1, 1e-5), (2, 1e-5), (3, 1e-7))
        e = zeros(3); e[j] = h
        @test H[:, j] ≈ (ForwardDiff.gradient(obj, p0 .+ e) .-
                         ForwardDiff.gradient(obj, p0 .- e)) ./ 2h rtol = 1.0e-5
    end

    # 4. the solenoid, invisible to complex-step because its own kernel builds
    #    `complex(a, b)` internally. A dual reaches it, so this is the only
    #    guard that a Float64 pin there would trip.
    for (mk, v, h) in ((L -> SolenoidSpec(L=L, ks=0.35), 1.3, 1e-7),
                       (k -> SolenoidSpec(L=1.3, ks=k), 0.35, 1e-7))
        d = ForwardDiff.derivative(x -> collect(compile_runtime(mk(x))(u...)), v)
        fd = (collect(compile_runtime(mk(v + h))(u...)) .-
              collect(compile_runtime(mk(v - h))(u...))) ./ 2h
        @test maximum(abs, d .- fd) / max(maximum(abs, fd), 1e-8) < 1.0e-5
    end

    # 5. several knobs at once. Each must land in its OWN partial slot; seeding
    #    two knobs with a scalar partial silently sums their derivatives into
    #    one, and `gradient` is what makes that impossible.
    let
        @knob fd_qa::Real
        @knob fd_qb::Real
        run() = foldl((c, e) -> compile_runtime(e)(c...),
                      (ElementSpec{:quadrupole}(; L=0.4, nst=4, kn=(0.0, @knob_expr fd_qa)),
                       DriftSpec(L=0.6),
                       ElementSpec{:quadrupole}(; L=0.4, nst=4, kn=(0.0, @knob_expr -fd_qb)),
                       DriftSpec(L=0.6)); init=Tuple(u))[1]
        gk = ForwardDiff.gradient(p -> (set_knob!(:fd_qa, p[1]);
                                        set_knob!(:fd_qb, p[2]); run()), [1.7, 1.5])
        set_knob!(:fd_qa, 1.7); set_knob!(:fd_qb, 1.5)
        one(i, h) = (e = zeros(2); e[i] = h; e)
        f2(p) = (set_knob!(:fd_qa, p[1]); set_knob!(:fd_qb, p[2]); r = run();
                 set_knob!(:fd_qa, 1.7); set_knob!(:fd_qb, 1.5); r)
        for i in 1:2
            e = one(i, 1e-6)
            @test gk[i] ≈ (f2([1.7, 1.5] .+ e) - f2([1.7, 1.5] .- e)) / 2e-6 rtol = 1.0e-5
        end
        # the two are genuinely independent, not a directional derivative
        @test gk[1] != gk[2]
    end
end
end # _lane_gate("ForwardDiff differentiates the lattice")
@testset "BeamLine composes, addresses and tracks" begin
    u = (1.0e-3, 1.0e-4, -0.5e-3, 2.0e-4, 0.0, 1.0e-3)
    qf = QuadrupoleSpec(L=0.4, k1=1.7, nst=4, name="QF")
    qd = QuadrupoleSpec(L=0.4, k1=-1.7, nst=4, name="QD")
    dr = DriftSpec(L=0.6, name="DR")

    # Nesting is construction syntax: it expands away, leaving provenance.
    fodo = BeamLine("FODO", qf, dr, qd, dr)
    ring = BeamLine("RING", fodo, fodo)
    @test length(fodo) == 4 && length(ring) == 8
    @test entry_path(ring[1]) == "RING/FODO/QF"
    @test entry_path(ring[5]) == "RING/FODO[2]/QF"
    @test entry_path(ring[4]) == "RING/FODO/DR[2]"
    @test s_positions(ring) == [0.0, 0.4, 1.0, 1.4, 2.0, 2.4, 3.0, 3.4]

    # A line tracks exactly as the equivalent bare tuple. This is the check that
    # the container is a construction convenience and not a physics change.
    mk() = Phase6DRep([1.0e-3, 2.0e-3], [0.0, 1.0e-4], [0.5e-3, -1.0e-3],
                      [0.0, -1.0e-4], [0.0, 0.0], [1.0e-3, 0.0])
    let a = mk(), b = mk()
        execute!(TrackingTask(ring), a; turns=3)
        execute!(TrackingTask((qf, dr, qd, dr, qf, dr, qd, dr)), b; turns=3)
        @test collect(a[1]) == collect(b[1]) && collect(a[2]) == collect(b[2])
    end
    # ... including a weak-strong line, which is a different tracking method.
    let ip = GaussianStrongBeamSpec(kbb=1.0e-4, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3), ns=1)
        a = Phase6DRep([1.0e-3], [0.0], [2.0e-3], [0.0], [0.0], [0.0])
        b = Phase6DRep([1.0e-3], [0.0], [2.0e-3], [0.0], [0.0], [0.0])
        execute!(TrackingTask(BeamLine("IR", ip, DriftSpec(L=0.5))), a; turns=2)
        execute!(TrackingTask((ip, DriftSpec(L=0.5))), b; turns=2)
        @test collect(a[1]) == collect(b[1])
    end

    # Selection: one entry point, XPath-shaped, instead of a family of lookups.
    let cqs = BeamLine("CQS", qf, qd), arc = BeamLine("ARC1", cqs, dr, cqs, dr)
        @test find_entries(arc, sel"ARC1/CQS[2]") == [4, 5]
        @test find_entries(arc, sel"ARC1//QF") == [1, 4]
        @test find_entries(arc, sel"ARC1/CQS[*]/QD") == [2, 5]
        @test find_entries(arc, sel"*/CQS[1]/QF") == [1]
        @test find_entries(arc, r"ARC1/DR") == [3, 6]
        @test find_entries(arc, e -> getparam(e, :L, 0.0) > 0.5) == [3, 6]
        @test find_entries(arc, ElementSpec{:drift}) == [3, 6]
        # Selecting an assembly selects everything in it, not a node standing
        # for it, which is why matching is against a path PREFIX.
        @test length(find_entries(arc, sel"ARC1")) == length(arc)
        @test isempty(find_entries(arc, sel"NOPE"))
    end
    @test_throws ArgumentError Octopus._parse_selector("")
    @test_throws ArgumentError Octopus._parse_selector("A[0]")
    @test_throws ArgumentError Octopus._parse_selector("A[x]")

    # Cross-cutting tags: a magnet is in a cryostat AND on a power supply, and
    # those do not nest. A set, not a second path.
    let l = BeamLine("PS", BeamLine("M", qf; tags=(:cryo,)); tags=(:ps7,))
        @test entry_tags(l[1]) == Set([:cryo, :ps7])
        @test find_entries(l, :cryo) == [1] && find_entries(l, :ps7) == [1]
    end

    # Shared spec, private placement. Both occurrences follow qf until one is
    # overridden, after which it is detached -- the behaviour a trim supply
    # would NOT want, which is what knob expressions are for.
    let line = BeamLine("L", qf, dr, qf)
        base = collect(compile_runtime(line[3])(u...))
        line[3].x_offset = 1.0e-3
        @test collect(compile_runtime(line[1])(u...)) == base   # sibling untouched
        @test collect(compile_runtime(line[3])(u...)) != base   # this one moved
        for (k, v) in ((:kn, (0.0, 1.9)), (:nst, 16), (:tilt, 0.02))
            e = Octopus.LineEntry(qf, [("QF", 1)], Set{Symbol}(), Dict{Symbol,Any}(k => v))
            @test collect(compile_runtime(e)(u...)) != base
        end
    end
    # A named strength is folded into kn at construction, so an override naming
    # it would be written, reported, and never read. Rejected where it is
    # written rather than silently ignored.
    let line = BeamLine("L", qf, dr)
        @test_throws ArgumentError line[1].k1 = 1.9
        @test_throws ArgumentError line[1].spec = qd
        line[1].kn = (0.0, 1.9)
        @test getparam(line[1], :kn) == (0.0, 1.9)
    end

    # Reflection is ORDER ONLY, as MAD-X and Bmad both define it.
    let rev = reverse(BeamLine("CELL", qf, dr, qd))
        @test [entry_path(e) for e in rev] == ["CELL/QD", "CELL/DR", "CELL/QF"]
    end
    @test length(repeat(BeamLine("CELL", qf, dr, qd), 3)) == 9
    @test_throws ArgumentError repeat(BeamLine("CELL", qf), 0)

    # Registered like any other element kind, which is the point of a line
    # being an ElementSpec rather than a new core object.
    @test :line in summarize_registry().elements
    @test validate_element_metadata().passed
    @test haskey(parameter_schema(ElementSpec{:line}), :x_offset)
    @test example_spec(ElementSpec{:line}) isa ElementSpec{:line}
    # The keyword form is what reflection needs and what turns a slice into a
    # line; it takes placements ready-made instead of expanding children.
    let arc = BeamLine("ARC1", qf, dr, qd, dr)
        head = BeamLine(; name="HEAD", entries=arc[1:2])
        @test length(head) == 2
        @test [entry_path(e) for e in head] == ["ARC1/QF", "ARC1/DR"]
    end

    # A line carrying state of its own does not dissolve: it is a cryostat, and
    # misaligning it moves its contents RIGIDLY. This is the design note's claim
    # that assembly misalignment falls out of _misalignment_wrap for free.
    let q1 = QuadrupoleSpec(L=0.4, k1=1.2, nst=4, name="Q1"),
        q2 = QuadrupoleSpec(L=0.4, k1=-1.2, nst=4, name="Q2"),
        d = 2.0e-4

        aligned = BeamLine("CRYO", q1, DriftSpec(L=0.3), q2)
        cryo = BeamLine("CRYO", q1, DriftSpec(L=0.3), q2; x_offset=d)
        lat = BeamLine("LAT", DriftSpec(L=0.2, name="A"), cryo)
        @test length(lat) == 2                       # the cryostat stays whole
        @test compile_runtime(cryo) isa MisalignedElement
        @test compile_runtime(aligned) isa Octopus.CompositeLine

        ra = collect(compile_runtime(aligned)(u...))
        @test maximum(abs, collect(compile_runtime(cryo)(u...)) .- ra) > 1.0e-6
        # Rigidity: displace the girder and the beam together and nothing
        # changes. Every magnet inside must have moved by the same amount.
        shifted = collect(compile_runtime(cryo)(u[1] + d, u[2], u[3], u[4], u[5], u[6]))
        shifted[1] -= d
        @test maximum(abs, shifted .- ra) < 1.0e-15
    end
end
# [MD2-A] Machine description stage 2, unit A: the Lattice record, ReferenceParticle, the
# knob-root and numeric-type tripwires, and the task and analysis acceptance of a lattice.

@testset "Machine description: ReferenceParticle builds from E0 or p0c and refuses by name" begin
    # A Pythagorean triple, so the p0c form's sqrt(p0c^2 + mc2^2) is EXACT and
    # the two forms compare bitwise: mc2 = 3e8, p0c = 4e8, E0 = 5e8 (all in eV).
    by_energy = ReferenceParticle(charge=1.0, mc2=3.0e8, E0=5.0e8)
    by_momentum = ReferenceParticle(charge=1, mc2=3.0e8, p0c=4.0e8)
    @test isbits(by_energy)
    # One particle physically (the exact triple), two stored parameters: the
    # typed key is kept since R4 (2026-11-26), so `==` is structural.
    @test by_energy != by_momentum && by_energy.E0 == by_momentum.E0 == 5.0e8 && by_energy.p0c == by_momentum.p0c == 4.0e8
    @test by_energy.energy_key === :E0 && by_momentum.energy_key === :p0c
    @test by_energy.E0 == 5.0e8 && by_momentum.charge === 1.0
    # Anti-vacuity: a different momentum is a different reference.
    @test by_energy != ReferenceParticle(charge=1.0, mc2=3.0e8, p0c=4.5e8)
    # The relativistic factors come from the existing accessors, unchanged.
    proton = ReferenceParticle(charge=1.0, mc2=PMASS_EV, E0=3.0e9)
    @test reference_beta_gamma(proton) == reference_beta_gamma(3.0e9, PMASS_EV)
    @test reference_beta(proton) == reference_beta(3.0e9, PMASS_EV)
    @test reference_gamma(proton) == reference_gamma(3.0e9, PMASS_EV)
    @test reference_gamma(proton) > 3.0            # 3 GeV total over 0.938 GeV rest
    @test occursin("charge = 1.0", sprint(show, proton)) && occursin("E0 = 3.0e9 eV", sprint(show, proton))

    # Every refusal of the docstring, shown red by the field it names.
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    @test occursin("`charge`", msg(() -> ReferenceParticle(charge=0.0, mc2=1.0, E0=2.0)))
    @test occursin("`charge`", msg(() -> ReferenceParticle(charge=NaN, mc2=1.0, E0=2.0)))
    @test occursin("`mc2`", msg(() -> ReferenceParticle(charge=1.0, mc2=-1.0, E0=2.0)))
    @test occursin("`mc2`", msg(() -> ReferenceParticle(charge=1.0, mc2=Inf, E0=2.0)))
    let both = msg(() -> ReferenceParticle(charge=1.0, mc2=1.0, E0=2.0, p0c=1.0))
        @test occursin("`E0`", both) && occursin("`p0c`", both) && occursin("exactly one of", both)   # R4 (2026-11-26): one of four energy spellings
    end
    let neither = msg(() -> ReferenceParticle(charge=1.0, mc2=1.0))
        @test occursin("`E0`", neither) && occursin("`p0c`", neither) && occursin("neither", neither)
    end
    @test occursin("`E0`", msg(() -> ReferenceParticle(charge=1.0, mc2=1.0, E0=1.0)))   # at rest
    @test occursin("`E0`", msg(() -> ReferenceParticle(charge=1.0, mc2=1.0, E0=Inf)))
    @test occursin("`p0c`", msg(() -> ReferenceParticle(charge=1.0, mc2=1.0, p0c=0.0)))
    @test occursin("`p0c`", msg(() -> ReferenceParticle(charge=1.0, mc2=1.0, p0c=NaN)))
    # The guard is the keyword constructor: a valid call does reach `ACCEPTED`.
    @test msg(() -> ReferenceParticle(charge=-1.0, mc2=EMASS_EV, E0=1.0e10)) == "ACCEPTED"
end
@testset "Machine description: the reference particle derives its quantities once, takes presets and four energy spellings, and refuses by name" begin
    # R4 of docs/design/machine_description_followups.md (2026-11-26): the
    # richer immutable record. Every assertion below was red on c52d80e
    # (result/gates/cp1/red/u2_red.log): no presets, no derived fields, no
    # p0c/gamma0/brho beyond p0c, no expression energy, no typed key.
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    # (a) The presets name the shared constants (the tripwire: every preset
    # number is one of them, by identity), the energy still required.
    @test Octopus._REFERENCE_SPECIES.proton.mc2 === PMASS_EV && Octopus._REFERENCE_SPECIES.proton.charge === 1.0
    @test Octopus._REFERENCE_SPECIES.electron.mc2 === EMASS_EV && Octopus._REFERENCE_SPECIES.electron.charge === -1.0
    @test Octopus._REFERENCE_SPECIES.positron.mc2 === EMASS_EV && Octopus._REFERENCE_SPECIES.positron.charge === 1.0
    for preset in values(Octopus._REFERENCE_SPECIES)
        @test (preset.mc2 === PMASS_EV || preset.mc2 === EMASS_EV) && abs(preset.charge) === 1.0
    end
    p = ReferenceParticle(:proton; E0=275.0e9)
    @test p == ReferenceParticle(; charge=1.0, mc2=PMASS_EV, E0=275.0e9) && p isa ReferenceParticle{Float64} && isbits(p)
    let none = msg(() -> ReferenceParticle(:proton))
        @test occursin("exactly one of", none) && occursin("neither was given", none)
    end
    let unknown = msg(() -> ReferenceParticle(:muon; E0=1.0e9))
        @test occursin("unknown species", unknown) && occursin(":positron", unknown) && occursin("explicit form", unknown)
    end
    @test occursin("fixed by the species preset", msg(() -> ReferenceParticle(:proton; E0=1.0e9, mc2=PMASS_EV)))
    # (b) The derived fields against hand formulas at 1e-15 relative, an
    # electron at 10 GeV and a proton at 275 GeV; the accessors read the
    # fields, and the fields are the accessors' old formulas bit for bit.
    for (ref, q, m, E0) in ((ReferenceParticle(:electron; E0=10.0e9), -1.0, EMASS_EV, 10.0e9),
                            (p, 1.0, PMASS_EV, 275.0e9))
        g = E0 / m
        @test ref.E0 == E0 && ref.charge == q && ref.mc2 == m && ref.energy_key === :E0
        @test isapprox(ref.gamma0, g; rtol=1e-15) && isapprox(ref.beta0, sqrt(1 - 1 / g^2); rtol=1e-15)
        @test isapprox(ref.p0c, sqrt(E0^2 - m^2); rtol=1e-15)
        @test isapprox(ref.brho, sqrt(E0^2 - m^2) / (CLIGHT * abs(q)); rtol=1e-15)
        @test ref.r0 == RE * ME0 / m
        @test reference_beta(ref) === ref.beta0 === reference_beta(E0, m)
        @test reference_gamma(ref) === ref.gamma0 === reference_gamma(E0, m)
        @test reference_beta_gamma(ref) === (ref.beta0, ref.gamma0) === reference_beta_gamma(E0, m)
    end
    @test isapprox(p.brho, 917.3; rtol=2.0e-4)                   # 3.3356 T m per GeV/c
    @test ReferenceParticle(:electron; E0=10.0e9).r0 == RE       # (RE * ME0) / EMASS_EV is RE to the bit
    # (c) The four spellings of one particle: each keeps its typed key and
    # value as given, the other fields agree to a few ulps (the inversions
    # are exact in exact arithmetic), and they are structurally distinct.
    pe = ReferenceParticle(:proton; p0c=p.p0c)
    pg = ReferenceParticle(:proton; gamma0=p.gamma0)
    pb = ReferenceParticle(:proton; brho=p.brho)
    @test pe.energy_key === :p0c && pg.energy_key === :gamma0 && pb.energy_key === :brho
    @test pe.p0c === p.p0c && pg.gamma0 === p.gamma0 && pb.brho === p.brho
    @test reference_energy(pe) === p.p0c && reference_energy(p) === p.E0
    for other in (pe, pg, pb)
        for f in (:E0, :p0c, :gamma0, :beta0, :brho)
            @test isapprox(getfield(other, f), getfield(p, f); rtol=4.0e-16)
        end
        @test other.r0 == p.r0 && other != p && hash(other) != hash(p)
        @test _same_reference(other, p)     # one physics across keys (ruling 17, test support in common.jl)
    end
    @test occursin("p0c = ", sprint(show, pe)) && endswith(sprint(show, pe), " eV)")
    @test occursin("gamma0 = ", sprint(show, pg)) && !occursin("eV)", sprint(show, pg))
    @test occursin("brho = ", sprint(show, pb)) && endswith(sprint(show, pb), " T m)")
    # (d) Every refusal by name.
    @test occursin("`gamma0`", msg(() -> ReferenceParticle(:proton; gamma0=1.0))) && occursin("exceed 1", msg(() -> ReferenceParticle(:proton; gamma0=0.5)))
    @test occursin("`brho`", msg(() -> ReferenceParticle(:proton; brho=0.0))) && occursin("positive", msg(() -> ReferenceParticle(:proton; brho=-1.0)))
    @test occursin("`p0c`", msg(() -> ReferenceParticle(:proton; p0c=Inf))) && occursin("finite", msg(() -> ReferenceParticle(:proton; p0c=Inf)))
    let two = msg(() -> ReferenceParticle(:proton; E0=1.0e12, brho=900.0))
        @test occursin("exactly one of", two) && occursin("E0 = 1.0e12", two) && occursin("brho = 900.0", two)
    end
    @test occursin("number or a knob expression", msg(() -> ReferenceParticle(:proton; E0="275 GeV")))
    @test occursin("`charge`", msg(() -> ReferenceParticle(; charge="1", mc2=PMASS_EV, E0=1.0e12)))
    @test occursin("`mc2`", msg(() -> ReferenceParticle(; charge=1, mc2=nothing, E0=1.0e12)))
    # (e) A knob expression as the energy: the derived fields are expression
    # trees over it (design D10) that resolve to the numeric reference's
    # values and follow the knob; the knob-root rule covers it where it is
    # saved (the machine's design references; the lattice's own tripwire until
    # API migration stage 4C, when a lattice stopped carrying a reference).
    @knob md6_ref.E0 = 275.0e9
    kp = ReferenceParticle(:proton; E0=@knob_expr(md6_ref.E0))
    @test kp isa ReferenceParticle{AbstractKnobExpression} && !isbits(kp) && kp.energy_key === :E0
    @test kp.E0 isa KnobRef && kp.p0c isa KnobCall && kp.gamma0 isa KnobCall && kp.beta0 isa KnobCall && kp.brho isa KnobCall
    @test kp.r0 == p.r0 && kp.charge == 1.0 && kp.mc2 === PMASS_EV
    for f in (:E0, :p0c, :gamma0, :beta0, :brho)
        @test Octopus._resolve_knob_param(getfield(kp, f)) == getfield(p, f)
    end
    @test reference_beta_gamma(kp) === (kp.beta0, kp.gamma0)
    @test kp == ReferenceParticle(:proton; E0=@knob_expr(md6_ref.E0)) && kp != p
    set_knob!("md6_ref.E0", 100.0e9)
    @test Octopus._resolve_knob_param(kp.gamma0) == 100.0e9 / PMASS_EV
    set_knob!("md6_ref.E0", 275.0e9)
    saved_k(lat) = Machine(lat; data=Dict(:design_references => Dict{Symbol,Any}(:md6_REF => kp)))
    let m = msg(() -> machine_toml(saved_k(Lattice(BeamLine("md6_REF", DriftSpec(L=1.0))))))
        @test occursin("reads knob md6_ref.E0", m) && occursin("under none of the knob roots", m) && occursin("(none)", m)
    end
    let m = msg(() -> machine_toml(saved_k(Lattice(BeamLine("md6_REF", DriftSpec(L=1.0)); knob_root=:other))))
        @test occursin("knob md6_ref.E0", m) && occursin("saved ReferenceParticle's E0", m) && occursin("(other)", m)
    end
    @test parse_machine(machine_toml(saved_k(Lattice(BeamLine("md6_REF", DriftSpec(L=1.0)); knob_root=:md6_ref)))).data[:design_references][:md6_REF] == kp
    @test occursin("no longer a lattice option", msg(() -> Lattice(BeamLine("md6_REF", DriftSpec(L=1.0)); reference=kp, knob_root=:md6_ref)))
    # A cavity built from the expression reference stores expression trees and
    # compiles to the numeric reference's cavity bit for bit once resolved.
    rf_num = ThinRFCavitySpec(400.0e6; strength=0.01, reference=p)
    rf_kn = ThinRFCavitySpec(400.0e6; strength=0.01, reference=kp)
    @test !hasparam(rf_kn, :beta0) && param(rf_kn, :gamma0) isa KnobCall   # gamma0 its one reference input (owner decision 4)
    @test compile_runtime(rf_kn).beta0 === compile_runtime(rf_num).beta0 === p.beta0
    # (f) Since API migration stage 4C a design reference is saved data (format 3,
    # `data[:design_references]`): the energy under the typed key, read back
    # exact, for every key and for the expression (beam_reference.jl pins the
    # saved table). A lattice reference of a format-1 or -2 file reads only
    # through `migrate_references = true`, by the lattice codec's rules, which
    # still refuse two keys, none, an unknown key and an energy at rest, by name.
    snap = Lattice(BeamLine("md6_SNAP", DriftSpec(L=1.0)))
    for ref in (p, pe, pg, pb)
        text = machine_toml(Machine(snap; data=Dict(:design_references => Dict{Symbol,Any}(:md6_SNAP => ref))))
        @test occursin("energy_key = \"$(ref.energy_key)\"", text)
        back = parse_machine(text).data[:design_references][:md6_SNAP]
        @test back == ref && back.energy_key === ref.energy_key && reference_energy(back) === reference_energy(ref)
    end
    let text = machine_toml(Machine(Lattice(BeamLine("md6_REF", DriftSpec(L=1.0)); knob_root=:md6_ref);
                                    data=Dict(:design_references => Dict{Symbol,Any}(:md6_REF => kp))))
        @test occursin("md6_ref.E0", text) && occursin("expr", text)
        @test parse_machine(text).data[:design_references][:md6_REF] == kp
    end
    # The lattice codec's own line, as a writer of format 1 or 2 put it in the lattice table.
    refline = strip(sprint(Octopus._toml_emit, Octopus._TomlBlock("reference" =>
        Octopus._toml_reference_table(p, Octopus._TomlContext(Float64, Dict{String,Any}(), String[])))))
    base = replace(replace(machine_toml(Machine(snap)), "format = 3\n" => "format = 1\n"),
                   "[lattices.md6_SNAP]\n" => "[lattices.md6_SNAP]\n" * refline * "\n")
    @test parse_machine(base; migrate_references=true).data[:design_references][:md6_SNAP] == p
    e0text = match(r"E0 = [0-9.eE+-]+", refline).match
    edited(repl) = replace(base, refline => replace(refline, e0text => repl))
    bad(text) = msg(() -> parse_machine(text; migrate_references=true))
    @test occursin("exactly one of E0, p0c, gamma0, brho", bad(edited(e0text * ", brho = 900.0"))) && occursin("got E0, brho", bad(edited(e0text * ", brho = 900.0")))
    @test occursin("exactly one of E0, p0c, gamma0, brho", bad(replace(base, refline => replace(refline, ", " * e0text => ""))))
    @test occursin("unknown key \"beta0\"", bad(edited("beta0 = 0.99")))
    @test occursin("must exceed", bad(edited("E0 = 1.0"))) && occursin("ReferenceParticle", bad(edited("E0 = 1.0")))
    @test occursin("number or a knob expression", bad(edited("E0 = \"275 GeV\"")))
end
@testset "Machine description: the beam derives its classical radius and carries its reference; the strong-strong preflight refuses a zero or defaulted kick factor by name" begin
    # R3 and R5 of docs/design/machine_description_followups.md (2026-11-26),
    # closing the audit's C-5. Red on c52d80e (result/gates/cp1/red/u2_red.log).
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    cpu = CPUThreadsExecutionPolicy(threads=1)
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    rid2 = Octopus._unheld_rng_id(rid + 1)
    old_seed, old_method = global_rng_seed(), global_rng_method()
    try
        set_global_rng!(seed=20261126, method=:philox)
        ref = ReferenceParticle(:proton; E0=275.0e9)
        # (a) r0 is derived, bit for bit the hand-typed value, from the
        # reference or from a flat mc2; the keyword is refused by name with
        # the remedy; the beam carries its reference and whether npart was given.
        viaref = Beam(64, cpu; rng_id=rid, reference=ref, npart=1.0e11)
        flat = Beam(64, cpu; rng_id=rid, charge=1, mc2=PMASS_EV, E0=275.0e9, npart=1.0e11)
        @test Octopus._beam_scalars(viaref).r0 === RE * ME0 / PMASS_EV === Octopus._beam_scalars(flat).r0 && Octopus._beam_scalars(viaref) === Octopus._beam_scalars(flat)
        @test viaref.reference === ref && flat.reference == ref && flat.reference_spelling === :flat   # the flat triple builds it (stage 4)
        @test viaref.npart_given && flat.npart_given && !Beam(16, cpu; rng_id=rid, reference=ref).npart_given
        let bare = Beam(16, cpu; rng_id=rid)
            @test Octopus._beam_scalars(bare).r0 == 0.0 && bare.reference === nothing && bare.reference_spelling === :none && !bare.npart_given
        end
        let m = msg(() -> Beam(16, cpu; rng_id=rid, reference=ref, npart=1.0e11, r0=RE * ME0 / PMASS_EV))
            @test occursin("`r0` is not an input", m) && occursin("RE * ME0 / mc2", m) && occursin("kbb1", m)
        end
        @test occursin("`r0` is not an input", msg(() -> Beam(16, cpu; rng_id=rid, charge=1, mc2=PMASS_EV, E0=275.0e9, r0=1.0e-18)))
        @test occursin("`r0` is not an input", msg(() -> Beam(cpu; lower=(-1.0, 0.0, 0.0, 0.0, 0.0, 0.0), upper=(1.0, 0.0, 0.0, 0.0, 0.0, 0.0), grid_size=(2, 1, 1, 1, 1, 1), r0=1.0)))
        # The positional form is gone (API migration stage 4): the representation-adopting form
        # takes the physics as keywords and records whether npart was given.
        pos = Beam(flat.rep, CPUThreadsBackend; reference=flat.reference, npart=flat.npart)
        @test pos.reference === flat.reference && pos.npart_given && Octopus._beam_scalars(pos) === Octopus._beam_scalars(flat)
        # A knob-given energy resolves at construction; the beam holds numbers.
        @knob md6_beam.E0 = 275.0e9
        kb = Beam(16, cpu; rng_id=rid, reference=ReferenceParticle(:proton; E0=@knob_expr(md6_beam.E0)), npart=1.0e11)
        @test Octopus._beam_scalars(kb) === Octopus._beam_scalars(Beam(16, cpu; rng_id=rid, reference=ref, npart=1.0e11)) && kb.reference == ref && kb.reference isa ReferenceParticle{Float64}
        # (b) The preflight. The fixtures: two one-element lines sharing a
        # marker, a soft-Gaussian solver that derives its kick, small beams.
        mkip(; kw...) = StrongStrongCollision(:md6; poisson_solver=GaussianPoissonSolver(; kw...))
        task(ip=mkip()) = StrongStrongTask((DriftSpec(L=0.1), ip), (DriftSpec(L=0.1), ip); policy=cpu)
        good(id; kw...) = Beam(64, cpu; rng_id=id, beta=(0.5, 0.5, 10.0), alpha=(0.0, 0.0, 0.0),
                               emit=(1.0e-4, 1.0e-4, 1.0e-2) .^ 2 ./ (0.5, 0.5, 10.0), cutoff=5.0, kw...)
        e_ref = ReferenceParticle(:electron; E0=10.0e9)
        b1 = good(rid; reference=e_ref, npart=1.7e11)
        b2 = good(rid2; reference=ref, npart=0.7e11)
        snapshot(b) = map(copy, coordinate_arrays(b.rep))
        unchanged(b, before) = all(map(==, before, coordinate_arrays(b.rep)))
        # The two partial flat sets this probe built until API migration stage 4
        # (mc2 left at 0, charge left at 0) are refused at construction by name,
        # with both remedies, before anything is drawn (amendment 24). A zero
        # factor of a derived kick keeps its probe on a coordinate-only beam, the
        # source of kbb1 with no charge: refused by name with the beam, the factor
        # and both remedies, the beams untouched. (A kicked beam's zero mc2 or r0
        # has no constructor left: a beam with a reference has mc2 > 0, and a
        # coordinate-only kicked beam is refused at its E0 first, below.) The E0
        # refusal of the 2026-10-20 batch keeps its message and runs first.
        for (kw, absent) in (((charge=-1.0, E0=10.0e9, npart=1.7e11), "`mc2`"), ((mc2=PMASS_EV, E0=275.0e9, npart=0.7e11), "`charge`"))
            m = msg(() -> good(rid; kw...))
            @test occursin("spell the beam's reference all three together", m) && occursin("given without $(absent)", m)
            @test occursin("reference = ReferenceParticle(...)", m) && occursin("coordinate-only", m) && occursin("kbb1 =", m)
        end
        let x2 = good(rid2; npart=0.7e11)
            s1, s2 = snapshot(b1), snapshot(x2)
            m = msg(() -> execute!(task(), b1, x2; turns=1))
            @test occursin("kick scale kbb1", m) && occursin("GaussianPoissonSolver", m) && occursin("beam 2's `charge` is 0.0", m)
            @test occursin("reference = ReferenceParticle(...)", m) && occursin("kbb1 = ", m) && occursin("when kbb1 is not specified", m)
            @test unchanged(b1, s1) && unchanged(x2, s2)
        end
        let m = msg(() -> execute!(task(), good(rid), b2; turns=1))
            @test occursin("beam1 E0 must be finite and nonzero when kbb1 is not specified", m)
        end
        # A reference-built beam without npart: refused by name (the owner's
        # rule of 2026-11-26); with npart, or with kbb on the solver, it runs.
        let m = msg(() -> execute!(task(), b1, good(rid2; reference=ref); turns=1))
            @test occursin("beam 2 was built from a ReferenceParticle without `npart`", m) && occursin("macro-particle count (64.0)", m) &&
                  occursin("npart = <bunch population>", m) && occursin("kbb1 = ", m)
        end
        @test msg(() -> execute!(task(), b1, b2; turns=1)) == "ACCEPTED"
        @test msg(() -> execute!(task(mkip(kbb1=1.0e-6, kbb2=1.0e-6)), good(rid; reference=e_ref), good(rid2; reference=ref); turns=1)) == "ACCEPTED"
        # A flat beam without npart warns ONCE per task (both beams, each once),
        # and not again on the same task's next execute!; a second task warns
        # anew; an explicit npart is silent.
        f1 = good(rid; charge=-1.0, mc2=EMASS_EV, E0=10.0e9)
        f2 = good(rid2; charge=1.0, mc2=PMASS_EV, E0=275.0e9)
        t_warn = task()
        logs, _ = Test.collect_test_logs(() -> (execute!(t_warn, f1, f2; turns=1); execute!(t_warn, f1, f2; turns=1)))
        npart_warnings = filter(l -> occursin("`npart` defaults to its macro-particle count", string(l.message)), logs)
        @test length(npart_warnings) == 2 && any(l -> occursin("beam 1's", string(l.message)), npart_warnings) && any(l -> occursin("beam 2's", string(l.message)), npart_warnings)
        logs2, _ = Test.collect_test_logs(() -> execute!(task(), f1, f2; turns=1))
        @test count(l -> occursin("`npart` defaults", string(l.message)), logs2) == 2
        logs3, _ = Test.collect_test_logs(() -> execute!(task(), good(rid; charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11), good(rid2; charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11); turns=1))
        @test count(l -> occursin("`npart` defaults", string(l.message)), logs3) == 0
        # (c) The derived scales are reported: the solver's entries in
        # configuration_report carry them as :inherited with the formula, an
        # explicit kbb stays :resolved, a beam the derivation refuses leaves
        # the value nothing with the refusal as the reason; the collision
        # receipt carries both scales.
        solver = GaussianPoissonSolver()
        rep = configuration_report(task(), b1, b2)
        entry(r, name) = only(filter(e -> e.name === name, collect(only(r.solvers))))
        @test entry(rep, :kbb1).status === :inherited && entry(rep, :kbb1).requested === nothing &&
              entry(rep, :kbb1).resolved === Octopus._strong_strong_kbb1(solver, b1, b2) && entry(rep, :kbb1).resolved != 0
        @test entry(rep, :kbb2).resolved === Octopus._strong_strong_kbb2(solver, b1, b2) && occursin("derived from the beams", entry(rep, :kbb2).reason)
        rep_x = configuration_report(task(mkip(kbb1=1.0e-6, kbb2=2.0e-6)), b1, b2)
        @test entry(rep_x, :kbb1).status === :resolved && entry(rep_x, :kbb1).resolved == 1.0e-6
        rep_bad = configuration_report(task(), good(rid), b2)
        @test entry(rep_bad, :kbb1).resolved === nothing && occursin("cannot be derived", entry(rep_bad, :kbb1).reason) && occursin("E0", entry(rep_bad, :kbb1).reason)
        audit = ExecutionAudit()
        with_execution_audit(audit) do; execute!(task(), b1, b2; turns=2); end
        collisions = filter(r -> r.consumer === :strong_strong_collision, execution_receipts(audit))
        @test length(collisions) == 2 && all(r -> r.values.kbb1 === Octopus._strong_strong_kbb1(solver, b1, b2) &&
                                                   r.values.kbb2 === Octopus._strong_strong_kbb2(solver, b1, b2), collisions)
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
end
@testset "Machine description: a typed element refuses a value wider than Float64 by name and keeps narrowing Float64 to Float32" begin
    # R6 of docs/design/machine_description_followups.md (2026-11-26), closing
    # the audit's B-11. Red on c52d80e (result/gates/cp1/red/u3_red.log): the
    # typed form converted big"..." to Float64 silently on every route.
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    wide = big"0.30000000000000000001"
    # (a) The typed friendly form, by keyword and by type parameter, lengths,
    # strengths and placements, scalars and tuples.
    for f in (() -> QuadrupoleSpec(; numeric_type=Float64, L=wide, k1=1.0),
              () -> QuadrupoleSpec{Float64}(L=wide, k1=1.0),
              () -> QuadrupoleSpec{Float32}(L=0.3, k1=wide),
              () -> QuadrupoleSpec{Float64}(L=0.3, kn=(0.0, wide)),
              () -> DriftSpec{Float64}(L=0.5, x_offset=wide))
        m = msg(f)
        @test occursin("cannot hold", m) && occursin("BigFloat", m) && occursin("without losing digits", m) &&
              occursin("numeric_type = BigFloat", m) && occursin("untyped form", m) && occursin("R6", m)
    end
    @test occursin("parameter `L`", msg(() -> QuadrupoleSpec{Float64}(L=wide, k1=1.0)))
    @test occursin("parameter `kn`", msg(() -> QuadrupoleSpec{Float64}(L=0.3, kn=(0.0, wide))))
    # The intended narrowings stay: a Float64 literal on a Float32 element
    # compiles to Float32 (the suite's standing pin), Float16 too, and a
    # BigFloat into a BigFloat element; the untyped form promotes as before.
    @test getparam(DriftSpec{Float32}(L=0.7), :L) === 0.7f0 && compile_runtime(DriftSpec{Float32}(L=0.7)) isa Octopus.LatticeMagnet{Symplectic6DMap,Float32}
    @test Octopus.numeric_type(QuadrupoleSpec{Float32}(L=Float16(0.5), k1=1.0)) === Float32
    @test Octopus.numeric_type(QuadrupoleSpec{BigFloat}(L=wide, k1=1.0)) === BigFloat && getparam(QuadrupoleSpec{BigFloat}(L=wide, k1=1.0), :L) == wide
    @test Octopus.numeric_type(QuadrupoleSpec(L=wide, k1=1.0)) === BigFloat
    # (b) The predicate and the widest-type helper.
    @test Octopus._numeric_type_holds(Float32, Float64) && Octopus._numeric_type_holds(Float64, Float16) &&
          Octopus._numeric_type_holds(BigFloat, BigFloat) && Octopus._numeric_type_holds(BigFloat, Float64)
    @test !Octopus._numeric_type_holds(Float64, BigFloat) && !Octopus._numeric_type_holds(Float32, BigFloat)
    @test Octopus._widest_float_type((0.0, wide)) === BigFloat && Octopus._widest_float_type((1, :a)) === nothing &&
          Octopus._widest_float_type([0.5f0, 1.0f0]) === Float32 && Octopus._widest_float_type(((0.0, 1.0f0), wide)) === BigFloat
    # (c) Every route into a Lattice refuses with one message: an in-place
    # override on a typed element, with_overrides, the spec route, the
    # flexible form, a typed line's own offset.
    q = QuadrupoleSpec(; numeric_type=Float64, name="Q", L=0.3, k1=1.0)
    lt = BeamLine("T", q, DriftSpec(; numeric_type=Float64, name="D", L=0.5))
    @test msg(() -> Lattice(lt)) == "ACCEPTED"
    lt[1].L = wide
    let m = msg(() -> Lattice(lt))
        @test occursin("T/Q (quadrupole): numeric_type = Float64 cannot hold parameter `L`'s BigFloat value", m)
    end
    lt[1].L = 0.3
    lattice = Lattice(lt)
    let m = msg(() -> with_overrides(lattice, sel"T/Q" => (L = wide,)))
        @test occursin("T/Q (quadrupole)", m) && occursin("cannot hold parameter `L`'s BigFloat value", m)
    end
    let dl = with_overrides(lattice, sel"T/Q" => (L = 0.31,)).line
        @test getparam(line_entries(dl)[only(find_entries(dl, sel"T/Q"))], :L) == 0.31   # the Float64 override still lands
    end
    q2 = QuadrupoleSpec(; numeric_type=Float64, name="Q2", L=0.3, k1=1.0)
    q2.L = wide                                                          # the spec route stores it; the lattice refuses it
    @test occursin("S/Q2 (quadrupole): numeric_type = Float64 cannot hold parameter `L`", msg(() -> Lattice(BeamLine("S", q2))))
    raw = ElementSpec{:quadrupole}(Dict{Symbol,Any}(:numeric_type => Float64, :L => wide, :kn => (0.0, 1.0), :name => "R"))
    @test occursin("R/R (quadrupole): numeric_type = Float64 cannot hold parameter `L`", msg(() -> Lattice(BeamLine("R", raw))))
    let m = msg(() -> Lattice(BeamLine("TOP", DriftSpec{Float32}(L=0.5), BeamLine("CRYO", DriftSpec{Float32}(L=0.3); x_offset=wide, numeric_type=Float32)); eltype=Float32))
        @test occursin("TOP/CRYO (line): numeric_type = Float32 cannot hold parameter `x_offset`'s BigFloat value", m)
    end
    # (d) The untyped case's remedy no longer names a typed form R6 refuses.
    let m = msg(() -> Lattice(BeamLine("U", QuadrupoleSpec(; name="Q", L=wide, k1=1.0))))
        @test occursin("compiles in BigFloat", m) && occursin("Float64 or narrower", m) && occursin("eltype=BigFloat", m) && !occursin("numeric_type = Float64", m)
    end
    let m = msg(() -> Lattice(BeamLine("V", DriftSpec(L=0.5)); eltype=Float32))
        @test occursin("compiles in Float64", m) && occursin("numeric_type = Float32", m)     # a Float64 into Float32 keeps the typed-form remedy
    end
end
@testset "Machine description: a collision marker in a single-beam line is inert, counted, never an error" begin
    # R2 of docs/design/machine_description_followups.md (2026-11-26), closing
    # the audit's B-1b. Red on c52d80e (result/gates/cp1/red/u4_red.log): the
    # marker was pushed as a physics entry and called as a map at the first
    # turn (MethodError: not callable), and the analysis refused it as an
    # in-line hook.
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    ip = StrongStrongCollision(:md8_ip; poisson_solver=GaussianPoissonSolver())
    q = QuadrupoleSpec(; name="Q", L=0.3, k1=1.2); d = DriftSpec(; name="D", L=0.7); qd = QuadrupoleSpec(; name="QD", L=0.3, k1=-1.2)
    without = Lattice(BeamLine("L", q, d, qd, d))
    with1 = Lattice(BeamLine("L", q, d, ip, qd, d))
    with2 = Lattice(BeamLine("L", ip, q, d, qd, d, ip))
    rep() = Phase6DRep([1.0e-4, -2.0e-4, 3.0e-4], [0.0, 1.0e-5, -1.0e-5], [1.0e-4, 0.0, 2.0e-4],
                       [0.0, 0.0, 1.0e-5], [0.0, 1.0e-3, -1.0e-3], [0.0, 0.0, 1.0e-4])
    cpu = CPUThreadsExecutionPolicy(threads=1)
    function tracked(elements)
        r = rep(); execute!(TrackingTask(elements; policy=cpu), r; turns=5)
        return map(copy, coordinate_arrays(r))
    end
    base = tracked(without)
    @test base != map(copy, coordinate_arrays(rep()))                          # it tracked
    @test tracked(with1) == base && tracked(with2) == base                     # bitwise, CPU
    @test tracked((q, d, ip, qd, d)) == base && tracked((ip, q, d, qd, d, ip)) == base   # the tuple spelling
    # A marker inside a line kept whole (an offset girder) is inert in the composite too.
    g1 = Lattice(BeamLine("T", BeamLine("G", q, d, ip, qd, d; x_offset=1.0e-4)))
    g0 = Lattice(BeamLine("T", BeamLine("G", q, d, qd, d; x_offset=1.0e-4)))
    @test tracked(g1) == tracked(g0) != base
    # The analyses: the same matrix, the same result.
    @test one_turn_matrix(with1).matrix == one_turn_matrix(without).matrix == one_turn_matrix(with2).matrix
    @test one_turn_matrix(g1).matrix == one_turn_matrix(g0).matrix
    r0 = analyze(TwissDispersionAnalysis(strict=false), without); r1 = analyze(TwissDispersionAnalysis(strict=false), with1)
    @test r1.status === r0.status && r1.matrix == r0.matrix
    # The receipt and the report count the markers: 0, 1 and 2; nothing warns.
    for (lat, n) in ((without, 0), (with1, 1), (with2, 2), (g1, 1))
        task = TrackingTask(lat; policy=cpu)
        audit = ExecutionAudit()
        logs, _ = Test.collect_test_logs(() -> with_execution_audit(audit) do; execute!(task, rep(); turns=1); end)
        @test isempty(logs)
        b = only(filter(r -> r.consumer === :tracking_line_binding, execution_receipts(audit))).values
        @test b.collision_markers == n && b.apertures == 0 && b.circumference == Octopus.total_length(lat.line)
        @test configuration_report(task, rep()).binding == (apertures=0, collision_markers=n)
    end
    @test Octopus._collision_marker_count((q, ip, [d, ip], BeamLine("N", ip, q))) == 3
    # The strong-strong task still pairs the markers (its pins elsewhere); its
    # binding receipt carries the count per line.
    audit_ss = ExecutionAudit()
    mkb(id) = Beam(32, cpu; rng_id=id, emit=(1.0e-4, 1.0e-4, 1.0e-2) .^ 2, reference=ReferenceParticle(:proton; E0=275.0e9), npart=1.0e11)
    with_execution_audit(audit_ss) do
        execute!(StrongStrongTask(with1, with1; policy=cpu), mkb(Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)),
                 mkb(Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_001)); turns=1)
    end
    bs = filter(r -> r.consumer === :strong_strong_line_binding, execution_receipts(audit_ss))
    @test length(bs) == 2 && all(r -> r.values.collision_markers == 1, bs)
    if CUDA_TESTS_ACTIVE
        # CUDA: the same deterministic kernels, bitwise with and without the marker.
        gpu = CUDAExecutionPolicy()
        function tracked_gpu(elements)
            set_global_rng!(seed=20261126, method=:philox)
            b = Beam(64, gpu, Float64; rng_id=7, emit=(1.0e-4, 1.0e-4, 1.0e-2) .^ 2)
            execute!(TrackingTask(elements; policy=gpu), b; turns=5)
            return map(a -> Array(a), coordinate_arrays(b))
        end
        gbase = tracked_gpu(without)
        @test tracked_gpu(with1) == gbase && tracked_gpu(with2) == gbase
        set_global_rng!(seed=0x5eed, method=:philox)
    end
end
@testset "Machine description: the accelerating-cavity flag is fixed at construction, EveryNSteps prints stop only when given, and a bad moment name is refused by name" begin
    # R8c and R8d of docs/design/machine_description_followups.md
    # (2026-11-26), closing the audit's C-3 and C-6. Red on c52d80e
    # (result/gates/cp1/red/u6_red.log): the lattice spelling allocated 416 B
    # more per execute! than the tuple spelling, the snapshot printed stop =
    # 9223372036854775807, and Moment("m1a0000") died in parse(Int, ...).
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    q = QuadrupoleSpec(; name="Q", L=0.3, k1=1.2); d = DriftSpec(; name="D", L=0.7); qd = QuadrupoleSpec(; name="QD", L=0.3, k1=-1.2)
    cpu = CPUThreadsExecutionPolicy(threads=1)
    tuple_task = TrackingTask((q, d, qd, d); policy=cpu)
    lattice_task = TrackingTask(Lattice(BeamLine("L", q, d, qd, d)); policy=cpu)
    @test !tuple_task.has_accelerating_cavity && !lattice_task.has_accelerating_cavity
    acc = TrackingTask((DriftSpec(L=1.0), ThinAcceleratingCavitySpec(1.3e9; voltage=25.0e6, e0=1.0e9, mc2=EMASS_EV)); policy=cpu)
    @test acc.has_accelerating_cavity && Octopus._has_accelerating_cavity(acc.elements)
    one() = Phase6DRep([1.0e-4], [0.0], [1.0e-4], [0.0], [0.0], [0.0])
    @test occursin("SINGLE-PASS", msg(() -> execute!(acc, one(); turns=2)))     # the refusal reads the flag
    @test msg(() -> execute!(acc, one(); turns=1)) == "ACCEPTED"
    # The cost pin, structural (an allocation equality between the tuple and
    # the lattice spelling does not hold: the whole-line runtime and the element
    # tuple are different shapes, measured 17520 vs 17488 bytes per single-turn
    # execute!, 2026-11-26): the window executor reads the flag the constructor
    # fixed and names no per-call survey of the elements.
    tasks_src = read(joinpath(pkgdir(Octopus), "src", "tasks", "Tasks.jl"), String)
    window = match(r"\nfunction _execute_tracking_window!\(.*?\nend\n"s, tasks_src)
    @test window !== nothing && occursin("task.has_accelerating_cavity", window.match) &&
          !occursin("_has_accelerating_cavity(", window.match)
    n = 64
    rep() = Phase6DRep(collect(range(-1.0e-4, 1.0e-4; length=n)), zeros(n), fill(3.0e-5, n), zeros(n), fill(1.0e-2, n), zeros(n))
    r1, r2 = rep(), rep()
    execute!(tuple_task, r1; turns=1); execute!(lattice_task, r2; turns=1)
    @test coordinate_arrays(r1) == coordinate_arrays(r2)                       # the two spellings track alike
    # EveryNSteps: `stop` is printed only when one was given; the default reads back.
    ctx = Octopus._TomlContext(Float64, nothing, String[])
    t1 = Octopus._toml_encode_object(EveryNSteps(step=2), ctx)
    @test !haskey(t1, "stop") && t1["step"] == 2 && t1["start"] == 0 && t1["type"] == "EveryNSteps"
    @test Octopus._toml_decode_object(t1, ctx) == EveryNSteps(step=2) && Octopus._toml_decode_object(t1, ctx).stop == typemax(Int)
    t2 = Octopus._toml_encode_object(EveryNSteps(start=1, stop=10, step=3), ctx)
    @test t2["stop"] == 10 && Octopus._toml_decode_object(t2, ctx) == EveryNSteps(start=1, stop=10, step=3)
    lat = Lattice(BeamLine("md9_S", q, ScheduledObserver(MomentObserver(; name="md9_m"), EveryNSteps(step=2)), d))
    text = machine_toml(Machine(lat))
    @test !occursin("stop", text) && occursin("step = 2", text) && parse_machine(text)[:md9_S] == lat
    lat_stop = Lattice(BeamLine("md9_T", q, ScheduledObserver(MomentObserver(; name="md9_m"), EveryNSteps(step=2, stop=9)), d))
    @test occursin("stop = 9", machine_toml(Machine(lat_stop))) && parse_machine(machine_toml(Machine(lat_stop)))[:md9_T] == lat_stop
    # Moment: a power that is not a nonnegative integer is refused by name, with the text.
    for bad in ("m1a0000", "m1_a_0_0_0_0", "m1_-1_0_0_0_0")
        m = msg(() -> Moment(bad))
        @test occursin("moment name $(bad)", m) && occursin("not a nonnegative integer", m) && occursin("m100000", m)
    end
    @test Moment("m1_0_0_0_0_0") == Moment("m100000") == Moment(; x=1)
end
@testset "Machine description: an explicit stream id reaches the registry on every route into the flexible form, and the kind's own id passes silently" begin
    # R8b of docs/design/machine_description_followups.md (2026-11-26), closing
    # the audit's B-6a. Red on c52d80e (result/gates/cp1/red/u5_red.log): the
    # flexible form claimed nothing, so a snapshot's explicit id was unheld after
    # the reload and a reload onto another class's id was silent; ElementMeta had
    # no rng_consumer. The claim is the friendly constructor's (`claim_rng_id!`
    # under the kind's class); the kind's own id -- the stream the constructor
    # resolved for rng_id = 0 and stored, or its own explicit claim -- passes the
    # form again silently on every rebuild (the knob resolve, the retyping, a
    # derived lattice's copy), which `_rng_id_held_by` answers.
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    fresh() = Octopus._unheld_rng_id(next_rng_id!() + 1_000_000)
    warnings(f) = filter(r -> r.level == Base.CoreLogging.Warn, first(Test.collect_test_logs(f)))
    dt = (1000.0, 1000.0, 500.0)
    # (a) The declaration, registry-derived: a kind declaring rng_id declares the
    # class, only such a kind does, and the validator holds the equivalence.
    with_id = Set(k for (k, m) in Octopus.ELEMENT_META_BY_KIND if haskey(Octopus.parameter_schema(m.spec_type), :rng_id))
    with_class = Set(k for (k, m) in Octopus.ELEMENT_META_BY_KIND if m.rng_consumer !== nothing)
    @test with_id == with_class && !isempty(with_id)
    @test Octopus.ELEMENT_META_BY_KIND[:lumped_radiation].rng_consumer === :lumped_radiation
    @test Octopus.ELEMENT_META_BY_KIND[:linear6d].rng_consumer === :particle_tunes
    @test validate_element_metadata().passed
    # (b) The flexible form -- the snapshot reader's route -- claims an unheld
    # explicit id under the class; the same class again is the silent handle.
    b = fresh()
    @test !Octopus._rng_id_held(b)
    @test isempty(warnings(() -> ElementSpec{:lumped_radiation}(; damping_turns=dt, rng_id=b)))
    @test Octopus._rng_id_held(b) && Octopus._rng_id_held_by(b, :lumped_radiation) && !Octopus._rng_id_held_by(b, :beam)
    @test isempty(warnings(() -> ElementSpec{:lumped_radiation}(; damping_turns=dt, rng_id=b)))
    # (c) A reload onto another class's explicit id warns, naming both classes.
    c = fresh(); claim_rng_id!(c; consumer=:beam)
    w = warnings(() -> ElementSpec{:lumped_radiation}(; damping_turns=dt, rng_id=c))
    @test length(w) == 1 && occursin("claimed explicitly by a lumped_radiation consumer", w[1].message) &&
          occursin("by a beam consumer (explicit)", w[1].message)
    # (d) ... and onto another class's auto-assigned id (S1-6's shape, through the reader).
    a = next_rng_id!(consumer=:beam)
    w = warnings(() -> ElementSpec{:lumped_radiation}(; damping_turns=dt, rng_id=a))
    @test length(w) == 1 && occursin("by a beam consumer (auto-assigned at construction)", w[1].message)
    # (e) The kind's own stored id passes every rebuild silently: the raw rebuild,
    # the retyping, a derived lattice's copy; the registry reads it as the class's.
    own = LumpedRadSpec(damping_turns=dt)
    oid = getparam(own, :rng_id)
    @test oid > 0 && Octopus._rng_id_held(oid) && Octopus._rng_id_held_by(oid, :lumped_radiation)
    @test !Octopus._rng_id_held_by(oid, :beam) && !Octopus._rng_id_held_by(0, :lumped_radiation)
    @test isempty(warnings(() -> ElementSpec{:lumped_radiation}(copy(getfield(own, :params)))))
    @test isempty(warnings(() -> Octopus._with_numeric_type(own, Float64)))
    line = BeamLine("md8R", DriftSpec(; name="D", L=1.0), LumpedRadSpec(damping_turns=dt; name="RAD"))
    lat = Lattice(line)
    @test isempty(warnings(() -> with_overrides(lat, sel"md8R/D" => (L = 1.5,))))
    # (f) The override routes claim too: the spec route, the in-place placement
    # override, the derived lattice; another class's id warns through them.
    d1 = fresh(); own.rng_id = d1
    @test Octopus._rng_id_held(d1) && getparam(own, :rng_id) == d1
    d2 = fresh(); line[2].rng_id = d2
    @test Octopus._rng_id_held(d2)
    d3 = fresh(); dl = with_overrides(lat, sel"md8R/RAD" => (rng_id = d3,))
    @test Octopus._rng_id_held(d3) && getparam(line_entries(dl.line)[2], :rng_id) == d3
    d4 = fresh(); claim_rng_id!(d4; consumer=:beam)
    w = warnings(() -> (line[2].rng_id = d4))
    @test length(w) == 1 && occursin("by a beam consumer (explicit)", w[1].message)
    d5 = fresh(); claim_rng_id!(d5; consumer=:beam)
    w = warnings(() -> with_overrides(lat, sel"md8R/RAD" => (rng_id = d5,)))
    @test length(w) == 1 && occursin("by a beam consumer (explicit)", w[1].message)
    # (g) Nothing is claimed for rng_id = 0 (the fresh-stream request, refused at
    # compile as before), a non-integer, or a key that is not rng_id.
    z = fresh()
    @test ElementSpec{:lumped_radiation}(; damping_turns=dt, rng_id=0) isa ElementSpec && !Octopus._rng_id_held(z)
    @test ElementSpec{:lumped_radiation}(; damping_turns=dt, rng_id=1.5) isa ElementSpec
    @test isempty(warnings(() -> (line[1].L = 2.0))) && !Octopus._rng_id_held(z)
    @test occursin("rng_id = 0", msg(() -> compile_runtime(ElementSpec{:lumped_radiation}(; damping_turns=dt, rng_id=0))))
end
@testset "Machine description: read_lattice reads a one-lattice snapshot and read_machine assembles a machine from several files" begin
    # R10 of docs/design/machine_description_followups.md (2026-11-26), probe 4:
    # the multi-file description as a reader over one-lattice snapshots. Red on
    # c52d80e (result/gates/cp1/red/u7_red.log): no read_lattice, no multi-path
    # read_machine. Two lattices under their own roots and one shared root; the
    # shared knob is written identically into both files and reads once.
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    @knob md10s.k1 = 0.4
    @knob md10a.k1 = 1.2
    @knob md10b.k1 = -1.1
    QS = QuadrupoleSpec(; name="QS", numeric_type=Float64, L=0.2, k1=@knob_expr(md10s.k1))
    QA = QuadrupoleSpec(; name="QA", numeric_type=Float64, L=0.3, k1=@knob_expr(md10a.k1))
    QB = QuadrupoleSpec(; name="QB", numeric_type=Float64, L=0.3, k1=@knob_expr(md10b.k1))
    D = DriftSpec(; name="D", numeric_type=Float64, L=1.0)
    a = Lattice(BeamLine("A", QA, D, QS, D); knob_root=(:md10a, :md10s))    # a lattice reference until API migration stage 4C
    b = Lattice(BeamLine("B", QB, D, QS, D); knob_root=(:md10b, :md10s))
    m = Machine("md10_M"; lattices=(a, b), knob_root=:md10s)
    dir = mktempdir()
    pa, pb, pm = joinpath(dir, "a.toml"), joinpath(dir, "b.toml"), joinpath(dir, "m.toml")
    write_machine(pa, a); write_machine(pb, b); write_machine(pm, m)
    @test occursin("[knobs.md10s]\nk1 = 0.4\n", read(pa, String)) && occursin("[knobs.md10s]\nk1 = 0.4\n", read(pb, String))
    # read_lattice: the lattice, equal and distinct; the receipt on request; a
    # two-lattice file refused by name with the remedy.
    la = read_lattice(pa)
    @test la == a && la !== a
    lb, r = read_lattice(pb; receipt=true)
    @test lb == b && r.lattices == ["B"] && r.format == 3
    e = msg(() -> read_lattice(pm))
    @test occursin("holds 2 lattices (A, B)", e) && occursin("read_machine(path)[:A]", e)
    # read_machine over the files: equal to the original, its snapshot
    # byte-identical (probe 4), the receipt the union with the files.
    m2 = read_machine(pa, pb; name="md10_M", knob_root=:md10s)
    @test m2 == m && m2 !== m && machine_toml(m2) == machine_toml(m) == read(pm, String)
    @test m2[:A] == a && m2[:B] == b && collect(keys(m2)) == ["A", "B"]
    m3, r3 = read_machine(pa, pb; name="md10_M", knob_root=:md10s, receipt=true)
    @test m3 == m && r3.files == [pa, pb] && r3.lattices == ["A", "B"] && r3.format == 3
    @test count(x -> occursin("md10s", string(x)), r3.existing) == 2        # the shared knob, present in both files, kept twice
    @test knob_value("md10s.k1") == 0.4
    # The one-file reader is unchanged: the file's own implicit machine.
    @test read_machine(pa) == Machine(a)
    # Refused by name: no name; the same lattice name from two files; a root two
    # files declare that the assembled machine does not declare shared (the
    # machine's own tripwire, which the multi-file reader inherits).
    @test occursin("needs a `name`", msg(() -> read_machine(pa, pb)))
    e = msg(() -> read_machine(pa, pa; name="X"))
    @test e != "ACCEPTED" && occursin("A", e)
    e = msg(() -> read_machine(pa, pb; name="md10_N"))
    @test occursin("knob root md10s is declared by 2 lattices", e) && occursin("knob_root = :md10s", e)
end
@testset "Machine description: the class form derives a spec from a template of its kind on every friendly constructor, and the flexible form folds a named strength" begin
    # R11 of docs/design/machine_description_followups.md (2026-11-26, owner
    # decision). Red on c52d80e (result/gates/cp1/red/u8_red.log): no template
    # method on any constructor, and the flexible form stored `k1` unfolded, a
    # declared key the compile never reads (section 4, probe 3). The class-form
    # methods are installed by the registration itself (`_install_class_form!`),
    # so the aperture -- registered after Elements.jl -- has one too.
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    same_value(a, b) = a == b || (a isa Number && b isa Number && isapprox(a, b; rtol=1e-12, atol=0)) ||
        (a isa Tuple && b isa Tuple && length(a) == length(b) && all(map(same_value, a, b)))
    params_of(s) = getfield(s, :params)
    # (a) Registry-derived: every kind with a type as its friendly constructor
    # has the class form, and a no-change derivation of the metadata example
    # equals it up to the name and the class form's `template` label (the
    # all-keyword form accepts every stored key; the label is the example's
    # name, no key for an unnamed example: plan step 9 part (c)).
    checked = Symbol[]
    let
        for k in sort!(collect(keys(Octopus.ELEMENT_META_BY_KIND)))
            meta = Octopus.ELEMENT_META_BY_KIND[k]
            ctor = meta.friendly_constructor
            (ctor isa Type && k !== :line) || continue
            @test hasmethod(ctor, Tuple{ElementSpec{k}})
            ex = meta.example
            ex isa ElementSpec || continue
            d = ctor(ex; name="md11_derived")
            @test d !== ex && getparam(d, :name) == "md11_derived" && Octopus.kind(d) === k
            exname = get(params_of(ex), :name, "")
            @test get(params_of(d), :template, nothing) == (isempty(exname) ? nothing : exname)
            p0 = copy(params_of(ex)); p1 = copy(params_of(d)); delete!(p0, :name); delete!(p1, :name)
            delete!(p1, :template)
            @test keys(p0) == keys(p1) && all(kk -> same_value(p0[kk], p1[kk]), keys(p0))
            push!(checked, k)
        end
    end
    @test length(checked) >= 30 && :aperture in checked && :sbend in checked && :thin_crab_cavity in checked
    @test !hasmethod(BeamLine, Tuple{ElementSpec{:line}})                       # the line composes, it does not derive
    # (b) A named strength replaces exactly its slot; the template is untouched;
    # the tuple spelling replaces the tuple; the thin kinds and the solenoid
    # through their own tables.
    q = QuadrupoleSpec(; name="Q", L=0.3, k1=1.2, nst=4)
    qf = QuadrupoleSpec(q; name="QF", k1=2.0)
    @test getparam(qf, :kn) == (0.0, 2.0) && getparam(qf, :L) == 0.3 && getparam(qf, :nst) == 4
    @test getparam(q, :kn) == (0.0, 1.2) && getparam(q, :name) == "Q"
    qs = QuadrupoleSpec(qf; name="QS", k1s=0.1)
    @test getparam(qs, :ks) == (0.0, 0.1) && getparam(qs, :kn) == (0.0, 2.0)
    @test getparam(SextupoleSpec(SextupoleSpec(; name="S", L=0.2, k2=3.0); name="S2", k2=-3.0), :kn) == (0.0, 0.0, -3.0)
    @test getparam(QuadrupoleSpec(q; name="QX", kn=(0.0, 0.0, 0.3)), :kn) == (0.0, 0.0, 0.3)
    @test getparam(MultipoleSpec(MultipoleSpec(; name="M", L=0.1, k1=1.0); name="M2", k3=0.5), :kn) == (0.0, 1.0, 0.0, 0.5)
    @test getparam(ThinQuadrupoleSpec(ThinQuadrupoleSpec(; name="TQ", k1l=0.05); name="TQ2", k1l=0.07), :knl) == (0.0, 0.07)
    so = SolenoidSpec(SolenoidSpec(; name="SO", L=1.0, ks=0.1, k1=0.5); name="SO2", k1s=0.2)
    @test getparam(so, :kskew) == (0.0, 0.2) && getparam(so, :kn) == (0.0, 0.5) && getparam(so, :ks) == 0.1
    # (c) The bends: a sector bend's new angle resets h and b0 (no angle is
    # stored); a given h replaces h alone; the RBEND alias reads its template
    # as an RBEND -- faces refolded at the new angle, chord replacing the arc,
    # a no-change derivation equal -- while the sector-bend form keeps the
    # faces as stored, and a template with h != b0 is refused by name.
    bd = SBendSpec(; name="B", L=1.0, angle=0.1)
    b2 = SBendSpec(bd; name="B2", angle=0.2)
    @test getparam(b2, :h) == getparam(b2, :b0) == 0.2 && !haskey(params_of(b2), :angle)
    b3 = SBendSpec(bd; name="B3", h=0.3)
    @test getparam(b3, :h) == 0.3 && getparam(b3, :b0) == 0.1
    rb = RBendSpec(; name="R", L=1.0, angle=0.1)
    @test getparam(rb, :e1) == getparam(rb, :e2) == 0.05 && Octopus.kind(rb) === :sbend
    r2 = RBendSpec(rb; name="R2", angle=0.2)
    @test getparam(r2, :e1) ≈ 0.1 && getparam(r2, :e2) ≈ 0.1 && getparam(r2, :h) ≈ 0.2 && getparam(r2, :L) == 1.0
    r3 = RBendSpec(rb; name="R3")
    @test all(kk -> kk === :name || same_value(getparam(r3, kk), getparam(rb, kk)), keys(params_of(rb)))
    @test getparam(r3, :template) == "R" && !haskey(params_of(rb), :template)
    rf = RBendSpec(RBendSpec(; name="RF", L=1.0, angle=0.1, e1=0.01); name="RF2", angle=0.2)
    @test getparam(rf, :e1) ≈ 0.11 && getparam(rf, :e2) ≈ 0.1
    rc = RBendSpec(; name="RC", chord=1.0, angle=0.1)
    @test getparam(RBendSpec(rc; name="RC2", chord=2.0), :L) ≈ 2 * getparam(rc, :L)
    @test getparam(SBendSpec(rb; name="S2", angle=0.2), :e1) == 0.05
    e = msg(() -> RBendSpec(SBendSpec(; name="S", L=1.0, h=0.1, b0=0.2); name="X"))
    @test occursin("h = 0.1 and b0 = 0.2 differ", e) && occursin("SBendSpec(template; ...)", e)
    # (d) Refused by name: a wrong kind (with the right form named), a mixed
    # numeric type, a missing name. The types: an untyped template takes the
    # given type, a typed one is inherited.
    e = msg(() -> QuadrupoleSpec(DriftSpec(; name="D", L=1.0); name="X"))
    @test occursin("the template is a drift spec, not a quadrupole", e) && occursin("DriftSpec(template; ...)", e)
    e = msg(() -> QuadrupoleSpec(QuadrupoleSpec{Float32}(; name="Q32", L=0.3, k1=1.0); name="X", numeric_type=Float64))
    @test occursin("stores numeric_type = Float32 and numeric_type = Float64 was given", e)
    @test occursin("`name` is required", msg(() -> QuadrupoleSpec(q)))
    t32 = QuadrupoleSpec(q; name="T32", numeric_type=Float32)
    @test Octopus.numeric_type(t32) === Float32 && getparam(t32, :kn) === (0.0f0, 1.2f0)
    d32 = QuadrupoleSpec(QuadrupoleSpec{Float32}(; name="Q32", L=0.3, k1=1.0); name="D32", k1=2.0)
    @test Octopus.numeric_type(d32) === Float32 && getparam(d32, :kn) === (0.0f0, 2.0f0)
    # (e) A chain and an expression value.
    @knob md11.k1 = 1.5
    qe = QuadrupoleSpec(qf; name="QE", k1=@knob_expr(md11.k1))
    @test getparam(qe, :kn)[2] isa Octopus.AbstractKnobExpression && compile_runtime(qe).kn[2] == 1.5
    qq = QuadrupoleSpec(qe; name="QQ", L=0.4)
    @test getparam(qq, :L) == 0.4 && getparam(qq, :kn) == getparam(qe, :kn) && getparam(qf, :kn) == (0.0, 2.0)
    # (f) The @elements block: the positional template passes through, the
    # binding name and the header type apply (rules 1, 3, 6); the derived
    # lattice's snapshot is flat and round-trips, each derived element's table
    # holding its `template` label (plan step 9 part (c); until then the
    # snapshot recorded no provenance and this line pinned "no template").
    sandbox = Module(:md11_elements)
    Core.eval(sandbox, :(using Octopus))
    Core.eval(sandbox, quote
        const Q = QuadrupoleSpec(; name = "Q", L = 0.3, k1 = 1.2)
        @elements begin
            QF = quadrupole(Q; k1 = 1.0)
            QD = quadrupole(Q; k1 = -1.0)
            CELL = line(QF, drift(L = 1.0), QD)
        end
    end)
    QF, QD, CELL = Core.eval(sandbox, :QF), Core.eval(sandbox, :QD), Core.eval(sandbox, :CELL)
    @test getparam(QF, :name) == "QF" && getparam(QF, :kn) == (0.0, 1.0) && Octopus.numeric_type(QF) === Float64
    @test params_of(QF) == params_of(QuadrupoleSpec(Core.eval(sandbox, :Q); name="QF", numeric_type=Float64, k1=1.0))
    @test getparam(QD, :kn) == (0.0, -1.0) && getparam(Core.eval(sandbox, :Q), :kn) == (0.0, 1.2)
    lat = Lattice(CELL)
    text = machine_toml(Machine(lat))
    @test occursin("kn = [0.0, 1.0]", text) && occursin("kn = [0.0, -1.0]", text)
    @test !occursin("k1", text) && !occursin("base", text)
    @test count("template = \"Q\"", text) == 2 && count("template", text) == 2
    @test parse_machine(text)[:CELL] == lat
    # (g) The flexible form folds a named strength as the constructors do:
    # stored as the tuple, compiled, both spellings refused, the typed form
    # narrowed, a sector bend's angle folded; a hand-written `k1 = 1.0`
    # through the snapshot reader reads as meant and is written back as `kn`.
    f = ElementSpec{:quadrupole}(; name="F", L=0.3, k1=1.0)
    @test getparam(f, :kn) == (0.0, 1.0) && !haskey(params_of(f), :k1)
    @test compile_runtime(f).kn == compile_runtime(QuadrupoleSpec(; name="F", L=0.3, k1=1.0)).kn == (0.0, 1.0)
    @test occursin("both set the same strength", msg(() -> ElementSpec{:quadrupole}(; name="F", L=0.3, k1=1.0, kn=(0.0, 1.0))))
    @test getparam(ElementSpec{:quadrupole}(; name="F32", numeric_type=Float32, L=0.3, k1=1.0), :kn) === (0.0f0, 1.0f0)
    fb = ElementSpec{:sbend}(; name="FB", L=1.0, angle=0.1)
    @test getparam(fb, :h) == getparam(fb, :b0) == 0.1 && !haskey(params_of(fb), :angle)
    @test getparam(ElementSpec{:thin_quadrupole}(; name="FT", k1l=0.05), :knl) == (0.0, 0.05)
    @test getparam(ElementSpec{:solenoid}(; name="FS", L=1.0, ks=0.1, k1s=0.2), :kskew) == (0.0, 0.2)
    @test params_of(ElementSpec{:quadrupole}(copy(params_of(qf)))) == params_of(qf)     # a folded dictionary is left as it is
    hand = replace(text, "kn = [0.0, 1.0]" => "k1 = 1.0"; count=1)
    @test hand != text
    reread = parse_machine(hand)[:CELL]
    @test getparam(line_entries(reread.line)[1], :kn) == (0.0, 1.0) && machine_toml(Machine(reread)) == text
end
@testset "Spec labels: every consumer of the kind-independent stored keys reads the one table, each deciding per key (plan step 9 part (c), item (a))" begin
    # Item (a) of the addendum after D18 (docs/design/machine_description.md): the class form's `template` label is a
    # kind-independent stored key beside `name` and `numeric_type`, read from ONE table by every consumer of those
    # keys. Until then each reader spelled `name` and `numeric_type` by hand (the snapshot's declared keys, the
    # contract's carried keys, the line's own-state rule), so a third key would have been one more hand copy per
    # reader. Each consumer is CALLED here on every key of the table, for every registered kind, so a reader that
    # spells its own list fails on the key it forgot (the synthetic omission is recorded in the unit's report).
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    @test O._KIND_INDEPENDENT_SPEC_KEYS == (:name, :numeric_type, :template)
    @test all(k -> k in O._KIND_INDEPENDENT_SPEC_KEYS, O._SPEC_LABEL_KEYS) && O._SPEC_LABEL_KEYS == (:name, :template)
    @test keys(O._KIND_INDEPENDENT_PARAMS) == O._KIND_INDEPENDENT_SPEC_KEYS
    # `name` and `numeric_type` are declared by every kind's schema, `template` by none (the class form's provenance,
    # described on element_help's class-form line).
    valid(k, ex) = k === :name ? "LBL" : k === :template ? "TPL" : O.numeric_type(ex)
    kinds = sort!(collect(keys(O.ELEMENT_META_BY_KIND)))
    @test length(kinds) >= 35
    for k in kinds
        meta = O.ELEMENT_META_BY_KIND[k]
        @test haskey(meta.parameters, :name) && haskey(meta.parameters, :numeric_type) && !haskey(meta.parameters, :template)
        ex = meta.example
        for key in O._KIND_INDEPENDENT_SPEC_KEYS
            @testset let kind = k, key = key
                # the snapshot codec: declared, and decoded by an entry of its own
                @test key in O._toml_declared_keys(meta)
                @test O._toml_element_hint(meta, key) isa O.ParamMeta
                # the unknown-key warning: silent on the key
                @test_logs min_level=Base.CoreLogging.Warn O._warn_unknown_spec_keys(ElementSpec{k}, Dict{Symbol,Any}(key => valid(key, ex)))
                # the contract's carried keys: the labels, each with its reason
                @test haskey(O.CARRIED_ELEMENT_PARAMS, key) == (key in O._SPEC_LABEL_KEYS)
                if ex isa ElementSpec
                    # Element-only template labels are refused on lines.
                    spec = ElementSpec{k}(copy(O.params(ex)))
                    if k === :line && key === :template
                        @test_throws "template" setproperty!(spec, key, valid(key, ex))
                    else
                        @test msg(() -> setproperty!(spec, key, valid(key, ex))) == "ACCEPTED" && getparam(spec, key) == valid(key, ex)
                    end
                    # a placement override: a label refused (name by its own guards, template by `_guard_spec_label`),
                    # the number type accepted
                    m = msg(() -> O._check_placement_override(ElementSpec{k}(copy(O.params(ex))), key, valid(key, ex), "P/X"))
                    @test (m == "ACCEPTED") == !(key in O._SPEC_LABEL_KEYS)
                end
            end
        end
    end
    # the line's own state: a label keeps no line whole, the number type does
    @test !O._line_has_own_state(BeamLine("SL", DriftSpec(; L=1.0)))
    @test O._line_has_own_state(BeamLine("SL", DriftSpec(; L=1.0); numeric_type=Float64))
    @test O.CARRIED_ELEMENT_PARAMS == Dict{Symbol,String}(k => String(v) for (k, v) in pairs(O._SPEC_LABELS))
end
@testset "The class form's `template` label: stored by every kind's class form, kept by every route that copies stored parameters, a non-empty string on every route, never read by a compile (plan step 9 part (c), item (a))" begin
    # Item (a) of the addendum after D18 (docs/design/machine_description.md). Red on 362b5f2: the class form
    # stored no label (R11 recorded no provenance), and a `template` given by hand was an unknown key, warned of,
    # accepted in any shape and refused by the snapshot's writer (the unit's report holds the log).
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    quiet(f) = Base.CoreLogging.with_logger(f, Base.CoreLogging.NullLogger())
    # Structural, bit-for-bit equality of two compiled runtimes (floats by `===`, so -0.0 and NaN payloads count).
    function same_bits(a, b)
        typeof(a) === typeof(b) || return false
        a === b && return true
        a isa Number && return a === b
        a isa Union{AbstractString,Symbol,Function,Type,Nothing} && return isequal(a, b)
        if a isa AbstractArray
            return size(a) == size(b) && all(same_bits(x, y) for (x, y) in zip(a, b))
        elseif a isa Tuple || a isa NamedTuple
            return length(a) == length(b) && all(same_bits(x, y) for (x, y) in zip(a, b))
        elseif a isa AbstractDict
            return keys(a) == keys(b) && all(same_bits(a[k], b[k]) for k in keys(a))
        end
        n = fieldcount(typeof(a))
        n == 0 && return isequal(a, b)
        return all(i -> (isdefined(a, i) == isdefined(b, i)) && (!isdefined(a, i) || same_bits(getfield(a, i), getfield(b, i))), 1:n)
    end
    # (1) Registry-derived, every kind with a friendly constructor: through the class form (every kind but the line)
    #     the label is the template's name, a chain records the immediate template, an unnamed template gives no key,
    #     and the keyword rebuild, the flexible form, the knob resolution and the numeric retyping keep it; for every
    #     element kind a spec with and without the label compiles to runtimes equal bit for bit that move the contract's probe
    #     coordinates identically on the CPU (the effectiveness contract's working point, `_effectiveness_probe`).
    contract = O.ElementParameterEffectivenessContract()
    u = (2.3e-3, 4.1e-4, -1.7e-3, -3.2e-4, 1.5e-3, 9.0e-4)
    derived = Symbol[]; compiled = Symbol[]
    for k in sort!(collect(keys(O.ELEMENT_META_BY_KIND)))
        meta = O.ELEMENT_META_BY_KIND[k]
        ctor = meta.friendly_constructor
        ctor === nothing && continue
        probe = O._effectiveness_probe(contract, meta.spec_type, meta)
        probe === nothing && continue
        @testset let kind = k
            plain = quiet(() -> ctor(; probe...))
            if ctor isa Type && k !== :line
                tpl = ElementSpec{k}(merge(copy(O.params(plain)), Dict{Symbol,Any}(:name => "TPL")))
                d = quiet(() -> ctor(tpl; name="D"))
                @test getparam(d, :template) == "TPL" && getparam(d, :name) == "D"
                @test getparam(quiet(() -> ctor(d; name="D2")), :template) == "D"                  # the immediate template
                unnamed = ElementSpec{k}(filter(p -> first(p) !== :name, copy(O.params(plain))))
                @test !haskey(O.params(quiet(() -> ctor(unnamed; name="D3"))), :template)          # no name, no key
                @test O.params(quiet(() -> ctor(; O.params(d)...))) == O.params(d)                  # the keyword rebuild
                @test O.params(ElementSpec{k}(copy(O.params(d)))) == O.params(d)                    # the flexible form
                @test getparam(O.resolve_knobs(d), :template) == "TPL"                              # the knob resolution
                T32 = O._with_numeric_type(d, Float32)                                               # the numeric retyping
                @test getparam(T32, :template) == "TPL" && O.numeric_type(T32) === Float32
                push!(derived, k)
            end
            if k === :line
                @test_throws "template" ctor(; probe..., template="TPL")
            else
                labelled = quiet(() -> ctor(; probe..., template="TPL"))
                @test getparam(labelled, :template) == "TPL"
                @test same_bits(compile_runtime(plain), compile_runtime(labelled))
                @test isequal(O._element_metadata_probe(plain, u), O._element_metadata_probe(labelled, u))
                push!(compiled, k)
            end
        end
    end
    @test length(derived) >= 33 && :aperture in derived && :sbend in derived && !(:line in derived)
    @test Set(compiled) == Set(k for (k, m) in O.ELEMENT_META_BY_KIND if k !== :line &&
        m.friendly_constructor !== nothing && O._effectiveness_probe(contract, m.spec_type, m) !== nothing)
    @test :thin_crab_cavity in compiled && :quadrupole in compiled
    # the RBEND alias (its own class-form method) and the sector-bend form over an RBEND template
    rb = RBendSpec(; name="RB", L=1.0, angle=0.1)
    @test getparam(RBendSpec(rb; name="RB2", angle=0.2), :template) == "RB"
    @test getparam(SBendSpec(rb; name="SB2"), :template) == "RB"
    @test getparam(RBendSpec(RBendSpec(rb; name="RB2"); name="RB3"), :template) == "RB2"
    # the typed forms keep a given label
    @test getparam(QuadrupoleSpec{Float32}(; L=1.0, k1=1.0, template="Q"), :template) == "Q"
    # Normalize at every storage boundary, including a hand-built dictionary.
    label = SubString("QF", 1, 1)
    for s in (QuadrupoleSpec(; L=0.4, k1=1.0, template=label),
              ElementSpec{:quadrupole}(Dict{Symbol,Any}(:L=>0.4, :template=>label)),
              DriftSpec{Float32}(L=1, template=label))
        @test getparam(s, :template) === "Q"
        s.template = SubString("QF", 2, 2)
        @test getparam(s, :template) === "F"
        set_param!(s, :template, label)
        @test getparam(s, :template) === "Q"
    end
    d = DriftSpec(L=1.0, name="D", template=label)
    plainline = BeamLine("LL", d)
    back = parse_machine(machine_toml(Machine(Lattice(plainline))))[:LL]
    @test getparam(only(line_entries(back.line)).spec, :template) === "Q"
    @test_throws "template" BeamLine("LL", d; template="ARC")
    @test_throws "template" BeamLine(; name="LL", entries=line_entries(plainline), template=label)
    @test_throws "template" ElementSpec{:line}(; template=label)
    @test_throws "template" plainline.template = label
    @test_throws "template" set_param!(plainline, :template, label)
    @test !hasparam(plainline, :template)
    # (2) Refused by name on every route: a Symbol, an empty string, a number, `nothing`; the class form refuses a
    #     given `template` (it records the label itself), and an override on a placement is refused.
    q = QuadrupoleSpec(; name="Q", L=0.4, k1=1.0)
    for bad in (:Q, "", 3, nothing)
        needle = "template = $(repr(bad))::$(typeof(bad)) is not a label"
        @test occursin(needle, msg(() -> QuadrupoleSpec(; L=0.4, k1=1.0, template=bad)))
        @test occursin(needle, msg(() -> ElementSpec{:quadrupole}(Dict{Symbol,Any}(:L => 0.4, :template => bad))))
        @test_throws "template" BeamLine("LB", DriftSpec(; L=1.0); template=bad)
        s = QuadrupoleSpec(q; name="QS")
        @test occursin(needle, msg(() -> (s.template = bad))) && getparam(s, :template) == "Q"
        @test occursin(needle, msg(() -> set_param!(s, :template, bad))) && getparam(s, :template) == "Q"
    end
    m = msg(() -> QuadrupoleSpec(q; name="QX", template="OTHER"))
    @test occursin("template = \"OTHER\" was given, but the class form records the template it derives from itself", m)
    # ... and the remedy the message writes works: the keyword form stores a label as given
    @test getparam(QuadrupoleSpec(; O.params(q)..., name="QX", template="OTHER"), :template) == "OTHER"
    line = BeamLine("PL", QuadrupoleSpec(q; name="QF"), DriftSpec(; L=1.0))
    m = msg(() -> (line_entries(line)[1].template = "Z"))
    @test occursin("`template` cannot be overridden on the placement PL/QF", m) && isempty(getfield(line_entries(line)[1], :overrides))
    m = msg(() -> with_overrides(Lattice(line), "PL/QF" => (template = "Z",)))
    @test occursin("with_overrides(\"PL\"): placement PL/QF", m) && occursin("`template` cannot be overridden", m)
    # (3) An assignment of a valid label is accepted and bumps the recompile epoch, as every assignment does
    s = QuadrupoleSpec(q; name="QA")
    e0 = O._spec_epoch()
    s.template = "Q2"
    @test getparam(s, :template) == "Q2" && O._spec_epoch() > e0
end
@testset "Machine snapshot: the class form's `template` label is written in the element's table and read back as written, a hand-written one outside a non-empty string refused at its path (plan step 9 part (c), item (a))" begin
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    sandbox = Module(:tl_template_elements)
    Core.eval(sandbox, :(using Octopus))
    Core.eval(sandbox, :(module RHIC
        using Octopus
        @elements begin
            Q = quadrupole(L = 1.0)
            D = drift(L = 0.5)
        end
    end))
    Core.eval(sandbox, quote
        const RB = RBendSpec(; name = "RB", L = 2.0, angle = 0.01)
        @elements begin
            QF = quadrupole(RHIC.Q; k1 = 1.0)
            QD = quadrupole(RHIC.Q; k1 = -1.0)
            QF2 = quadrupole(QF; k1 = 1.2)
            CELL = line(QF, RHIC.D, QD, RHIC.D, QF2, RB, RBendSpec(RB; name = "RB2", angle = 0.02))
        end
    end)
    CELL = Core.eval(sandbox, :CELL)
    lat = Lattice(CELL)
    text = machine_toml(Machine(lat))
    # each derived element's table holds its label; the template Q is not placed in the file, the label is
    # written as it is (the reader never looks it up); the format number stays 3
    @test count("template = \"Q\"", text) == 2 && count("template = \"QF\"", text) == 1 && count("template = \"RB\"", text) == 1
    @test count("template = ", text) == 4 && occursin("format = 3", text) && !occursin("[lattices.CELL.elements.Q]", text)
    back = parse_machine(text)[:CELL]
    @test back == lat && machine_toml(Machine(back)) == text
    @test [get(O.params(e.spec), :template, nothing) for e in line_entries(back.line)] ==
          ["Q", nothing, "Q", nothing, "QF", nothing, "RB"]
    # a label naming an element the file does not hold is read as written
    hand = replace(text, "template = \"QF\"" => "template = \"NOWHERE\""; count=1)
    @test getparam(line_entries(parse_machine(hand)[:CELL].line)[5].spec, :template) == "NOWHERE"
    # machine_diff shows a label difference
    diff = machine_diff(lat, parse_machine(hand)[:CELL])
    @test length(diff) == 1 && diff[1].change === :changed && endswith(diff[1].path, ".template") &&
          diff[1].before == "QF" && diff[1].after == "NOWHERE"
    # a derived lattice keeps the label (its placements share the specs)
    v = with_overrides(lat, "CELL/QF" => (x_offset = 1.0e-4,))
    @test count("template = \"Q\"", machine_toml(Machine(v))) == 2
    # a hand-written table with `template = 3`, `""` or a Symbol marker: refused by name at the key's path
    at = "lattices.CELL.elements.QF2.template"
    for (lit, needle) in (("3", "an integer 3"), ("\"\"", "template = \"\"::String is not a label"),
                          ("{ symbol = \"QF\" }", "QF"))
        m = msg(() -> parse_machine(replace(text, "template = \"QF\"" => "template = $(lit)"; count=1)))
        @test occursin("machine snapshot: at $(at)", m) && occursin(needle, m)
    end
    # the writer refuses what its reader refuses: a label put past every door through the raw dictionary
    raw = Lattice(BeamLine("RAW", QuadrupoleSpec(Core.eval(sandbox, :QF); name = "QR")))
    getfield(line_entries(raw.line)[1].spec, :params)[:template] = :QF
    m = msg(() -> machine_toml(Machine(raw)))
    @test occursin("template = :QF::Symbol is not a label", m) && occursin("at lattices.RAW.elements.QR.template", m)
    # Refuse at the line table path on both read and write.
    sub = BeamLine("SUB", QuadrupoleSpec(; name="GQ", L=0.4, k1=1.0); y_offset=0.0)
    girder = Lattice(BeamLine("GIRD", sub, DriftSpec(; L=1.0)))
    gt = machine_toml(Machine(girder))
    key = "[lattices.GIRD.lines.SUB]"
    @test occursin(key, gt) && parse_machine(gt)[:GIRD] == girder
    m = msg(() -> parse_machine(replace(gt, key => key * "\ntemplate = \"ARC\"")))
    @test occursin("lattices.GIRD.lines.SUB.template", m) && occursin("not supported on a line", m)
    getfield(sub, :params)[:template] = "ARC"
    @test occursin("lattices.GIRD.lines.SUB.template", msg(() -> machine_toml(Machine(girder))))
end
@testset "The class form's reference replaces the template's stored reference keys on every kind whose constructor takes one (plan step 5b, lead R1-3)" begin
    # Plan step 4's review, lead R1-3: `RFCavitySpec(template; name, reference = ref)` over a template storing
    # `gamma0` was refused with "`gamma0` was given beside `reference` ... drop `gamma0`", a key the caller never
    # gave (the template's was merged in); the thin cavities alike. Decided: the form works, by the class form's
    # own rule (R11: a keyword that spells a stored key replaces it, as `angle` resets a bend's `h` and `b0`):
    # a given `reference` drops the template's stored reference keys (`_class_form_reference_keys`).
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    ref = ReferenceParticle(:proton; E0=3.2 * O.PMASS_EV)
    # (1) Both routes of a thin cavity, and a PTC cavity (the strength route stores gamma0, the voltage route e0, mc2, charge),
    #     and the compiled cavity is the reference's.
    pt = RFCavitySpec(; L=0.6, frequency=197.0e6, strength=0.003, gamma0=5.0, name="PT")
    @test msg(() -> RFCavitySpec(pt; name="P2", reference=ref)) == "ACCEPTED"
    st = ThinRFCavitySpec(400.8e6; strength=1.0e-3, gamma0=100.0, name="ST")
    @test msg(() -> ThinRFCavitySpec(st; name="S2", reference=ref)) == "ACCEPTED"
    vt = ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=O.PMASS_EV, name="VT")
    @test getparam(ThinRFCavitySpec(st; name="S2", reference=ref), :gamma0) === ref.gamma0
    v2 = ThinRFCavitySpec(vt; name="V2", reference=ref)
    @test getparam(v2, :e0) === ref.E0 && getparam(v2, :mc2) === ref.mc2 && getparam(v2, :voltage) === 12.0e6
    @test compile_runtime(v2).gamma0 == compile_runtime(ThinRFCavitySpec(400.8e6; voltage=12.0e6, reference=ref)).gamma0
    # (2) The independent enumeration, through the registry: the kinds whose friendly constructor refuses its
    #     own example's stored keys beside `reference` (so it takes `reference` and stores what it spells) are
    #     exactly the kinds that declare class-form reference keys.
    takes = Set{Symbol}()
    declared = Set{Symbol}()
    Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
        for (k, meta) in O.ELEMENT_META_BY_KIND
            ctor = meta.friendly_constructor
            (ctor === nothing || !(meta.example isa ElementSpec)) && continue
            isempty(O._class_form_reference_keys(Val(k))) || push!(declared, k)
            m = msg(() -> ctor(; O.params(meta.example)..., reference=ref))
            occursin("beside `reference`", m) && push!(takes, k)
        end
    end
    @test !isempty(takes) && takes == declared
    # (3) Each such kind: the class form with `reference` builds, equal to the constructor given the template's
    #     other keys and `reference`; the table's keys are exactly those the constructor refuses beside
    #     `reference` (a key the caller gives with it is still refused: the caller wrote the pair).
    for k in sort!(collect(declared))
        meta = O.ELEMENT_META_BY_KIND[k]
        ctor = meta.friendly_constructor
        t = ElementSpec{k}(merge(copy(O.params(meta.example)), Dict{Symbol,Any}(:name => "T")))
        keys_k = O._class_form_reference_keys(Val(k))
        @testset let k = k
            derived = ctor(t; name="D", reference=ref)
            rest = Dict{Symbol,Any}(q => v for (q, v) in O.params(t) if !(q in keys_k) && q !== :name)
            # the class form also stores its label, the template's name (plan step 9 part (c), item (a))
            @test O.params(derived) == O.params(ctor(; rest..., name="D", reference=ref, template="T"))
            stored = [q for q in keys_k if haskey(O.params(t), q)]
            @test !isempty(stored)
            for q in stored
                @test occursin("`$(q)`", msg(() -> ctor(t; name="D", reference=ref, (q => O.params(t)[q],)...))) &&
                      occursin("beside `reference`", msg(() -> ctor(t; name="D", reference=ref, (q => O.params(t)[q],)...)))
            end
            # `reference = nothing`, the constructors' documented default "no reference given", keeps the
            # template's stored reference keys (plan step 5b's review, lead R1-9: they were dropped whatever
            # `reference` held, and a cavity declared at gamma0 = 5 became the physical-input form).
            kept = ctor(t; name="D", reference=nothing)
            @test all(q -> haskey(O.params(kept), q) && O.params(kept)[q] === O.params(t)[q], stored)
            @test O.params(kept) == O.params(ctor(t; name="D"))
        end
    end
    # (4) R1-9's three cases by route (the examples above hold one route per kind), and a `reference` that is
    #     no ReferenceParticle refused by the constructor's own type rule, not by a "beside" a caller never wrote.
    @test getparam(RFCavitySpec(pt; name="P3", reference=nothing), :gamma0) === 5.0
    @test getparam(ThinRFCavitySpec(st; name="S3", reference=nothing), :gamma0) === 100.0
    v3 = ThinRFCavitySpec(vt; name="V3", reference=nothing)
    @test getparam(v3, :e0) === 275.0e9 && getparam(v3, :mc2) === O.PMASS_EV && !O._takes_reference_context(v3)
    @test occursin("must be a ReferenceParticle", msg(() -> RFCavitySpec(pt; name="P4", reference=:proton)))
    @test occursin("must be a ReferenceParticle", msg(() -> ThinRFCavitySpec(vt; name="V4", reference=:proton)))
end
@testset "A stored nothing on a cavity's reference key reads as absent on every door (plan step 5b's review, lead R1-3)" begin
    # The schema declares each reference key (`_class_form_reference_keys`: a thin cavity's gamma0, e0, mc2,
    # charge; a PTC finite-length cavity's gamma0) `Union{Nothing,Real}` with the default `nothing`, the form
    # without it. Until plan step 5b's review a stored `nothing` passed every door (the flexible form,
    # `spec.k = v`, `entry.k = v`, `with_overrides`, the snapshot reader) and died at compile with an unnamed
    # `MethodError: real(::Nothing)`. Decided: it reads as absent on every door (`_reference_key_reads_absent`)
    # where the spec stores no value; written over a value the spec stores it is refused by name on every door
    # (`_refuse_masking_reference_key`, lead R1-14: an override `gamma0 = nothing` moved a declared cavity to the
    # beam's reference without a word).
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    ref = ReferenceParticle(:proton; E0=3.2 * O.PMASS_EV)
    named(s, n) = ElementSpec{kind(s)}(merge(copy(O.params(s)), Dict{Symbol,Any}(:name => n)))
    # (1) Every kind that declares reference keys (the registry), its example and, for the thin RF cavity, its
    #     other route; every stored reference key; every door. Accepted means the key absent, exactly as the
    #     spec built without it; a refusal is by name (the stray-key rule); nothing answers unnamed.
    declared = sort!([k for k in keys(O.ELEMENT_META_BY_KIND) if !isempty(O._class_form_reference_keys(Val(k)))])
    @test declared == [:crab_cavity, :rf_cavity, :thin_accelerating_cavity, :thin_rf_cavity]
    templates = [named(O.ELEMENT_META_BY_KIND[k].example, "C") for k in declared]
    push!(templates, ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=O.PMASS_EV, charge=1, name="C"),
                     ThinRFCavitySpec(400.8e6; strength=1.0e-3, gamma0=100.0, name="C"))
    rows = 0
    for s in templates, q in O._class_form_reference_keys(Val(kind(s)))
        haskey(O.params(s), q) || continue
        rows += 1
        k = kind(s)
        absent = O.params(ElementSpec{k}(Dict{Symbol,Any}(p => v for (p, v) in O.params(s) if p !== q)))
        @testset let kind = k, key = q, route = haskey(O.params(s), :voltage) ? :voltage : :strength
            # the flexible form (every constructor, the reader, a knob resolve and a placement's compile)
            @test O.params(ElementSpec{k}(merge(copy(O.params(s)), Dict{Symbol,Any}(q => nothing)))) == absent
            # over the stored value, every door that writes over a spec refuses by name and changes nothing (R1-14)
            drop = "would drop the `$(q) = $(repr(O.params(s)[q]))`"
            c = named(s, "C"); m = msg(() -> set_param!(c, q, nothing))                    # `set_param!`
            @test occursin(drop, m) && O.params(c) == O.params(named(s, "C"))
            c = named(s, "C"); m = msg(() -> setproperty!(c, q, nothing))                  # `spec.k = nothing`
            @test occursin(drop, m) && O.params(c) == O.params(named(s, "C"))
            line = BeamLine("RN", named(s, "C")); e = line_entries(line)[1]                 # `entry.k = nothing`
            m = msg(() -> setproperty!(e, q, nothing))
            @test occursin(drop, m) && occursin("placement RN/C", m) && isempty(getfield(e, :overrides))
            lat = Lattice(BeamLine("RN", named(s, "C")))                                   # `with_overrides`
            m = msg(() -> with_overrides(lat, "RN/C" => Dict{Symbol,Any}(q => nothing)))
            @test occursin(drop, m) && occursin("placement RN/C", m)
            # where the spec stores no value it reads as absent: `set_param!` leaves the spec as it was
            c = ElementSpec{k}(copy(absent)); set_param!(c, q, nothing)
            @test O.params(c) == absent
            # the absent form compiles or is refused by name (with the reference in scope when it takes one)
            a = ElementSpec{k}(copy(absent))
            @test msg(() -> O._takes_reference_context(a) ? compile_runtime(a; reference=ref) : compile_runtime(a)) isa String
        end
    end
    @test rows >= 7
    # (2) An override `gamma0 = nothing` on a DECLARED PTC cavity is refused (R1-14: it tracked as at the beam's
    #     reference); on the physical-input cavity, which stores none, it is the absent key: the cavity compiles
    #     against the beam's reference, as the friendly physical-input form does, bit for bit, and the snapshot's
    #     `{ nothing = true }` override reads back to the same.
    kw = (L=0.6, frequency=197.0e6, strength=0.003, phase=0.2, nst=2)
    lat = Lattice(BeamLine("L2", DriftSpec(; name="D", L=0.5), RFCavitySpec(; kw..., name="C", gamma0=3.2)))
    @test occursin("would drop the `gamma0 = 3.2`", msg(() -> with_overrides(lat, "L2/C" => (gamma0=nothing,))))
    lat = Lattice(BeamLine("L2", DriftSpec(; name="D", L=0.5), RFCavitySpec(; kw..., name="C")))
    v = with_overrides(lat, "L2/C" => (gamma0=nothing,))
    @test compile_runtime(O._effective_spec(line_entries(v.line)[2]); reference=ref) ===
          compile_runtime(RFCavitySpec(; kw..., name="C"); reference=ref)
    text = machine_toml(Machine(v))
    @test occursin("overrides = { gamma0 = { nothing = true } }", text)
    @test parse_machine(text)[:L2] == v
    b1 = Beam(4, CPUThreadsBackend; reference=ref, npart=1.0e10, emit=(1.0e-9, 1.0e-9, 1.0e-6))
    b2 = deepcopy(b1)
    execute!(TrackingTask(v; policy=CPUThreadsExecutionPolicy(threads=1), loss_report=false), b1; turns=1)
    phys = Lattice(BeamLine("L2", DriftSpec(; name="D", L=0.5), RFCavitySpec(; kw..., name="C")))
    execute!(TrackingTask(phys; policy=CPUThreadsExecutionPolicy(threads=1), loss_report=false), b2; turns=1)
    @test all(getfield(b1.rep, f) == getfield(b2.rep, f) for f in (:x, :px, :y, :py, :z, :pz))
    # (3) A bare compile of the result names what is missing (no reference in scope; a strength route's gamma0).
    @test occursin("no reference is in scope", msg(() -> compile_runtime(O._effective_spec(line_entries(v.line)[2]))))
    st0 = ThinRFCavitySpec(400.8e6; strength=1.0e-3, gamma0=100.0)
    st = ElementSpec{:thin_rf_cavity}(merge(copy(O.params(st0)), Dict{Symbol,Any}(:gamma0 => nothing)))
    @test !haskey(O.params(st), :gamma0) && occursin("gamma0", msg(() -> compile_runtime(st)))
    # (4) The friendly constructors' KEYWORD keeps its own rule: a given `nothing` is refused by name.
    @test occursin("`gamma0` must be a number", msg(() -> RFCavitySpec(; kw..., gamma0=nothing)))
    @test occursin("`e0` must be a number", msg(() -> ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=nothing, mc2=O.PMASS_EV)))
end
@testset "A nothing written over a reference value the PLACEMENT declares is refused by name on every route (plan step 6, review lead R2-4)" begin
    # Plan step 6's review, lead R2-4 (pre-existing, a neighbour of the owner's answer 6): the masking refusal
    # (`_refuse_masking_reference_key`) judged the SPEC's stored keys only, so on a spec without the key (a PTC
    # cavity's or a thin cavity's physical-input form) a placement that declared the reference by override
    # (`entry.gamma0 = 5.0`) took a later `entry.gamma0 = nothing` or `with_overrides(..., gamma0 = nothing)`
    # without a word, and compiled against the executing beam's reference: the harm the rule names. Now the
    # placement route hands the guard list the placement's override table before the write (`held`), and a
    # `nothing` over a value it declares is refused by name, naming the value, on both routes that write over a
    # placement (`entry.k =`, `with_overrides`, its earlier pairs in the same call included). The routes that
    # build a table whole (a hand-built `LineEntry`, a snapshot's member override) have nothing to write over.
    # Every kind declaring reference keys (the registry), every stored key, from the form without it.
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    ref = ReferenceParticle(:proton; E0=3.2 * O.PMASS_EV)
    named(s, n) = ElementSpec{kind(s)}(merge(copy(O.params(s)), Dict{Symbol,Any}(:name => n)))
    declared = sort!([k for k in keys(O.ELEMENT_META_BY_KIND) if !isempty(O._class_form_reference_keys(Val(k)))])
    @test declared == [:crab_cavity, :rf_cavity, :thin_accelerating_cavity, :thin_rf_cavity]
    templates = [named(O.ELEMENT_META_BY_KIND[k].example, "C") for k in declared]
    push!(templates, ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=O.PMASS_EV, charge=1, name="C"),
                     ThinRFCavitySpec(400.8e6; strength=1.0e-3, gamma0=100.0, name="C"))
    rows = 0
    for s in templates, q in O._class_form_reference_keys(Val(kind(s)))
        haskey(O.params(s), q) || continue
        k = kind(s); v = O.params(s)[q]
        absent() = ElementSpec{k}(Dict{Symbol,Any}(p => x for (p, x) in O.params(s) if p !== q))
        line = BeamLine("RP", absent()); e = line_entries(line)[1]
        msg(() -> setproperty!(e, q, v)) == "ACCEPTED" || continue      # the placement declares the value
        rows += 1
        drop = "would drop the `$(q) = $(repr(v))` this placement's override declares"
        @testset let kind = k, key = q, route = haskey(O.params(s), :voltage) ? :voltage : :strength
            # `entry.k = nothing` over the placement's value: refused by name, the placement unchanged
            m = msg(() -> setproperty!(e, q, nothing))
            @test occursin(drop, m) && occursin("placement RP/C", m) && getfield(e, :overrides) == Dict(q => v)
            # `with_overrides` over the placement's value, at its location
            m = msg(() -> with_overrides(Lattice(line), "RP/C" => Dict{Symbol,Any}(q => nothing)))
            @test occursin(drop, m) && occursin("with_overrides(\"RP\"): placement RP/C", m)
            @test count("RP/C", m) == 1       # named once (plan step 6, review lead R2b-4: "placement RP/C: placement RP/C:")
            # ... and over a value an earlier pair of the same call writes
            fresh = Lattice(BeamLine("RP", absent()))
            m = msg(() -> with_overrides(fresh, "RP/C" => Dict{Symbol,Any}(q => v), "RP/C" => Dict{Symbol,Any}(q => nothing)))
            @test occursin(drop, m)
            # where neither the spec nor the placement holds a value this refusal does not fire (answer 6: it
            # reads as absent; a form whose other keys need this one, the voltage route's `mc2` and `charge`
            # without `e0`, is the stray-key rule's, as before)
            e2 = line_entries(BeamLine("RP", absent()))[1]
            m2 = msg(() -> setproperty!(e2, q, nothing))
            @test !occursin("would drop", m2) && (m2 == "ACCEPTED" ? getparam(e2, q) === nothing : occursin("stores", m2))
            # the remedy the message writes, built as written: the element placed again without the override
            # passes every door and compiles against the reference in scope, or is refused by name without it
            again = line_entries(BeamLine("RP", absent()))[1]
            @test isempty(getfield(again, :overrides)) && getparam(again, q) === nothing
            a = O._effective_spec(again)
            @test msg(() -> O._takes_reference_context(a) ? compile_runtime(a; reference=ref) : compile_runtime(a)) isa String
        end
    end
    @test rows >= 5
end
@testset "Machine description: every element parameter declares its value class, the validator holds the declaration, and element_help prints it" begin
    # R8d, batch B of docs/design/machine_description_followups.md (2026-11-26).
    # Red on cb4045e (result/gates/pmb/red/b1_red.log): ParamMeta had no `type`
    # field. The declaration is the one source the snapshot codec coerces by
    # (the next testset), so the validator holds it to the default, the
    # alternatives and the example's stored value, and refuses an undeclared
    # parameter on every registered kind.
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    holds = Octopus._param_type_holds
    # (a) Registry-derived: every parameter of every kind is typed, and the
    # real registry validates.
    untyped = [(k, key) for (k, m) in Octopus.ELEMENT_META_BY_KIND for (key, pm) in pairs(m.parameters) if pm.type === nothing]
    @test isempty(untyped)
    @test validate_element_metadata().passed
    @test all(pm.type !== nothing for pm in values(Octopus._PLACEMENT_PARAMS))
    @test Octopus._PLACEMENT_PARAMS.x_offset.type === Real && Octopus._PLACEMENT_PARAMS.misalign_convention.type === Symbol &&
          Octopus._PLACEMENT_PARAMS.numeric_type.type === Type && Octopus._PLACEMENT_PARAMS.name.type === AbstractString
    @test Octopus._placement_param(:tilt; meaning="probe").type === Real          # the per-kind placement entry carries the table's type
    # (b) The class rules (`?ParamMeta`): a real class admits numbers and knob
    # expressions, never a flag; an integer class admits integers only; a tuple
    # class its items; a union any member; Any everything; nothing is the
    # undeclared state and admits everything too (the validator refuses it).
    @knob pmb1.k = 1.5
    e = @knob_expr(pmb1.k)
    @test holds(Real, 1) && holds(Real, 1.0) && holds(Real, 1.0f0) && holds(Real, e) && holds(Real, UInt64(3))
    @test !holds(Real, true) && !holds(Real, "1.0") && !holds(Real, nothing) && !holds(Real, (1.0,))
    @test holds(Integer, 4) && holds(Integer, UInt64(4)) && !holds(Integer, 4.0) && !holds(Integer, e) && !holds(Integer, true)
    @test holds(Bool, true) && !holds(Bool, 1) && holds(Symbol, :bmad) && !holds(Symbol, "bmad")
    # a flag on a knob expression (read where it resolves, plan step 6), with or without `nothing` admitted
    @test holds(Bool, e) && holds(Union{Nothing,Bool}, e)
    @test holds(AbstractString, "QF") && !holds(AbstractString, :QF) && holds(Type, Float32) && !holds(Type, 1.0)
    @test holds(Tuple{Vararg{Real}}, ()) && holds(Tuple{Vararg{Real}}, (0.0, 1)) && holds(Tuple{Vararg{Real}}, (0.0, e))
    @test !holds(Tuple{Vararg{Real}}, [0.0, 1.0]) && !holds(Tuple{Vararg{Real}}, (0.0, "a")) && !holds(Tuple{Vararg{Real}}, (true,))
    @test holds(NTuple{3,Real}, (1, 2, 3)) && !holds(NTuple{3,Real}, (1, 2)) && holds(Tuple, (1, "a"))
    @test holds(Union{Nothing,Real}, nothing) && holds(Union{Nothing,Real}, 2.0) && !holds(Union{Nothing,Real}, "2")
    @test holds(Union{Nothing,Tuple{Vararg{Real}}}, nothing) && holds(Union{Nothing,Tuple{Vararg{Real}}}, (1.0,))
    @test holds(Any, nothing) && holds(Any, "x") && holds(nothing, "x") && holds(Union{Symbol,Octopus.AbstractVirtualDrift}, :hirata)
    @test holds(AbstractTrackingMethod, Symplectic6DMap()) && !holds(AbstractTrackingMethod, :symplectic)
    @test holds(Tuple{Vararg{Union{Nothing,Real}}}, (nothing, WhiteNoise(1.0e-3; rng_id=0x17c08)))
    # (c) The validator's four refusals, each by name, on a temporarily
    # registered kind (removed in `finally`; the real registry re-validates).
    registry_saved = _element_registry_state()
    try
        Octopus.register_element_meta!(Octopus.ElementMeta(;
            kind=:pmb1_probe, spec_type=ElementSpec{:pmb1_probe}, runtime_type=Octopus.LatticeMagnet,
            description="probe", keywords=[:placeholder], construction_help="probe",
            parameters=(untyped=Octopus.ParamMeta(; meaning="no type"),
                        bad_default=Octopus.ParamMeta(; type=Integer, default=1.5, meaning="float default on an integer class"),
                        bad_alt=Octopus.ParamMeta(; type=Symbol, default=:a, alternatives=(:a, "b"), meaning="a string alternative"),
                        bad_example=Octopus.ParamMeta(; type=Real, meaning="the example stores a string"),
                        not_a_type=Octopus.ParamMeta(; type=:Real, meaning="a symbol where a type belongs"),
                        fine=Octopus.ParamMeta(; type=Union{Nothing,Real}, meaning="an optional real")),
            example=ElementSpec{:pmb1_probe}(Dict{Symbol,Any}(:bad_example => "0.3", :fine => nothing))))
        r = validate_element_metadata()
        @test !r.passed
        named(words...) = any(e -> all(w -> occursin(w, e), words), r.errors)
        @test named("pmb1_probe", "parameter untyped declares no type")
        @test named("pmb1_probe", "parameter bad_default declares default 1.5::Float64 outside its declared type Integer")
        @test named("pmb1_probe", "parameter bad_alt declares alternative \"b\"::String outside its declared type Symbol")
        @test named("pmb1_probe", "example stores bad_example = \"0.3\"::String outside the declared type Real")
        @test named("pmb1_probe", "parameter not_a_type declares type :Real, which is not a Type")
        @test !any(e -> occursin("pmb1_probe", e) && occursin("fine", e) && occursin("type", e), r.errors)
    finally
        _restore_element_registry!(registry_saved)
    end
    @test validate_element_metadata().passed                                   # the registry restored
    # (d) element_help prints the class, on both query forms, before the unit.
    text_k = sprint(io -> element_help(:quadrupole; io=io)); text_T = sprint(io -> element_help(QuadrupoleSpec; io=io))
    for needle in ("- kn (optional; type=Tuple{Vararg{Real}};", "- nst (optional; type=Integer; default=1;",
                   "- L (required; type=Real;", "- bend_model (optional; type=Symbol;",
                   "- x_offset (optional; type=Real; unit=m; default=0;", "- numeric_type (optional; type=Type;",
                   "- tracking_method (optional; type=AbstractTrackingMethod;")
        @test occursin(needle, text_k) && occursin(needle, text_T)
    end
    @test occursin("- particle_tunes (optional; type=Any;", sprint(io -> element_help(:linear6d; io=io)))
    @test occursin("- curved (optional; type=Union{Nothing, Bool};", text_k)
    # (e) The five-field positional form still builds (undeclared) and the
    # keyword form stores the type.
    @test Octopus.ParamMeta(false, "m", 0, "legacy", ()).type === nothing
    @test Octopus.ParamMeta(; type=Real, default=0, meaning="x").type === Real
end
@testset "Machine description: the snapshot coerces by the declared type, keeps the marker forms for untyped keys and old files, and refuses a value outside the class by name" begin
    # R8d, batch B (2026-11-26), closing the stage-5 audit's C-6: a
    # `Linear6DSpec` built from optics points printed every optics tuple as
    # `{ tuple = [...] }` because no default, alternative or example spoke for
    # the key's class. Red on cb4045e (result/gates/pmb/red/b2_red.log).
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    o1 = LinearOptics(; beta=(1.1, 0.05, 80.0), alpha=(-0.1, 0.4, 0.0))
    o2 = LinearOptics(; beta=(2.2, 0.10, 80.0), alpha=(0.3, -0.2, 0.0))
    tr = Linear6DSpec{Float64}(o1, o2; dmu=(pi / 2, 0.1, 0.0), name="TR")
    q = QuadrupoleSpec(; name="Q", numeric_type=Float64, L=0.3, k1=1.2, nst=4)
    lat = Lattice(BeamLine("pmb2", tr, q))
    text = machine_toml(Machine(lat))
    # (a) The plain forms: the optics tuples as arrays, no marker anywhere in
    # this lattice; the round trip equal; the arrays read back as tuples.
    @test occursin("beta1 = [1.1, 0.05, 80.0]", text) && occursin("alpha2 = [0.3, -0.2, 0.0]", text) && occursin("dmu = [", text)
    @test !occursin("{ tuple = ", text) && !occursin("{ symbol = ", text) && !occursin("{ type_name = ", text)
    @test occursin("kn = [0.0, 1.2]", text) && occursin("misalign_convention", text) == false   # defaults are not stored
    m2 = parse_machine(text)
    @test m2[:pmb2] == lat
    tr2 = getfield(line_entries(m2[:pmb2].line)[1], :spec)
    @test getparam(tr2, :beta1) === (1.1, 0.05, 80.0) && getparam(tr2, :dmu) isa Tuple && getparam(tr, :beta1) === (1.1, 0.05, 80.0)
    # (b) A hand-written file in the plain forms reads by the declaration:
    # an array for a tuple class, a bare string for a Symbol class, a type
    # name; and the marker forms of a file written before the types still
    # read on every key.
    hand = replace(text, "beta1 = [1.1, 0.05, 80.0]" => "beta1 = [1.1, 0.05, 80.0]\nbend_model_probe = 0"; count=0)   # (no-op guard)
    edit(from, to) = (t = replace(text, from => to; count=1); @assert t != text; t)
    @test getparam(getfield(line_entries(parse_machine(edit("kn = [0.0, 1.2]", "kn = { tuple = [0.0, 1.2] }"))[:pmb2].line)[2], :spec), :kn) === (0.0, 1.2)
    @test getparam(getfield(line_entries(parse_machine(edit("nst = 4", "nst = 4\nmisalign_convention = { symbol = \"madx\" }"))[:pmb2].line)[2], :spec), :misalign_convention) === :madx
    @test getparam(getfield(line_entries(parse_machine(edit("nst = 4", "nst = 4\nmisalign_convention = \"madx\""))[:pmb2].line)[2], :spec), :misalign_convention) === :madx
    @test getparam(getfield(line_entries(parse_machine(edit("numeric_type = \"Float64\"\n", "numeric_type = { type_name = \"Float64\" }\n"))[:pmb2].line)[1], :spec), :numeric_type) === Float64
    @test getparam(getfield(line_entries(parse_machine(edit("nst = 4", "nst = 4\ncurved = { nothing = true }"))[:pmb2].line)[2], :spec), :curved) === nothing
    # (c) Refused by name at read: a value outside the declared class.
    @test occursin("a float 4.0 where the kind declares Integer; write an integer (4)", msg(() -> parse_machine(edit("nst = 4", "nst = 4.0"))))
    @test occursin("a bare string \"4\" where the kind declares Integer", msg(() -> parse_machine(edit("nst = 4", "nst = \"4\""))))
    @test occursin("an integer 7 where the kind declares Symbol", msg(() -> parse_machine(edit("nst = 4", "nst = 4\nbend_model = 7"))))
    @test occursin("a boolean true where the kind declares Real", msg(() -> parse_machine(edit("L = 0.3", "L = true"))))
    @test occursin("a stored nothing where the kind declares Real", msg(() -> parse_machine(edit("L = 0.3", "L = { nothing = true }"))))
    @test occursin("a bare string \"0.3\" where the kind declares Real; write the number as a TOML number", msg(() -> parse_machine(edit("L = 0.3", "L = \"0.3\""))))
    @test occursin("an array where the kind declares Real", msg(() -> parse_machine(edit("L = 0.3", "L = [0.3]"))))
    @test occursin("outside the type Tuple{Vararg{Real}}", msg(() -> parse_machine(edit("kn = [0.0, 1.2]", "kn = { symbol = \"kn\" }"))))
    # (d) Refused by name at write: a raw spec storing a class the kind does
    # not declare (the reader would refuse the file).
    raw = ElementSpec{:quadrupole}(; name="R", L=0.3, nst=4.0)
    e = msg(() -> machine_toml(Machine(Lattice(BeamLine("pmb2w", raw)))))
    @test occursin("the stored parameter nst = 4.0::Float64 is outside the type Integer", e) && occursin("raw ElementSpec{:quadrupole}", e)
    # (e) The marker forms stay where the declaration is `Any` or ambiguous:
    # the strong beam's `coupling` (Any) as a 4 x 4 matrix prints as
    # `{ matrix = ... }` and reads back equal; the matrix form of Linear6DSpec
    # stores a 36-tuple and prints it as a plain array.
    mt = Linear6DSpec{Float64}(matrix=Matrix(1.0I, 6, 6), name="MT")
    tm = machine_toml(Machine(Lattice(BeamLine("pmb2m", mt))))
    @test occursin("matrix = [1.0, 0.0, 0.0", tm) && parse_machine(tm)[:pmb2m] == Lattice(BeamLine("pmb2m", mt))
    # (f) The stage-4 guarantee stands: every registered kind's example round-trips (the per-kind testset) -- here the thin kinds and the solenoid, whose
    # tuples declare their own tables, and a Float32 element whose arrays re-narrow.
    for s in (ThinQuadrupoleSpec(; name="TQ", k1l=0.05), SolenoidSpec(; name="SO", L=1.0, ks=0.1, k1=0.5),
              QuadrupoleSpec{Float32}(; name="Q32", L=0.3, k1=1.0))
        l = Lattice(BeamLine("pmb2k", s); eltype=Octopus.numeric_type(s) === nothing ? Float64 : Octopus.numeric_type(s))
        t = machine_toml(Machine(l))
        @test !occursin("{ tuple = ", t) && parse_machine(t)[:pmb2k] == l
    end
end
@testset "Machine description: a Lattice wraps a line and is accepted where the line is" begin
    # The DBA ring of examples/twiss_dispersion_dba_ring.jl closed by a thin RF
    # cavity, with the focusing strength on a knob so the wiring report has a
    # site to show (the knob's value is the example's literal 1.5; the flexible
    # constructor spells the stored `kn` tuple directly; the friendly form
    # accepts the expression too since D10).
    @knob md2a_dba.kf = 1.5
    beta0, gamma0 = reference_beta_gamma(3.0e9, PMASS_EV)
    qd   = QuadrupoleSpec(L=0.25, kn=(0.0, -1.1), nst=4, integrator_order=4)
    qf   = ElementSpec{:quadrupole}(; L=0.35, kn=(0.0, @knob_expr(md2a_dba.kf)), nst=4, integrator_order=4)
    d    = DriftSpec(L=0.6)
    bend = SBendSpec(L=1.0, h=0.2, b0=0.2, nst=4, integrator_order=4)
    rf   = ThinRFCavitySpec(400.0e6; strength=0.02, gamma0=gamma0)
    ring = BeamLine("DBA", qd, d, bend, d, qf, d, bend, d, qd, rf)
    lattice = Lattice(ring; knob_root=:md2a_dba)    # a lattice reference until API migration stage 4C
    @test lattice.name == "DBA" && lattice.line === ring
    @test lattice.knob_roots === (:md2a_dba,) && eltype(lattice) === Float64

    # The task sees exactly the placements the bare line gives (D15): the same
    # LineEntry objects, entry for entry.
    let tl = Octopus._element_tuple(lattice), tr = Octopus._element_tuple(ring)
        @test length(tl) == 10 && length(tl) == length(tr)
        @test all(x === y for (x, y) in zip(tl, tr))
    end
    # ... so it tracks bitwise like the line (which tracks like the bare tuple,
    # the BeamLine testset). Anti-vacuity: the particles did move.
    mk() = Phase6DRep([1.0e-3, 2.0e-3], [0.0, 1.0e-4], [0.5e-3, -1.0e-3],
                      [0.0, -1.0e-4], [0.0, 0.0], [1.0e-3, 0.0])
    let a = mk(), b = mk()
        execute!(TrackingTask(lattice), a; turns=3)
        execute!(TrackingTask(ring), b; turns=3)
        @test collect(a[1]) == collect(b[1]) && collect(a[2]) == collect(b[2])
        @test collect(a[1]) != collect(mk()[1])
    end
    # The analysis route: one and the same one-turn matrix (bitwise; the
    # `LinearizedMap` record itself has identity `==`), the same Twiss status.
    let Ml = one_turn_matrix(lattice).matrix, Mr = one_turn_matrix(ring).matrix
        @test Ml == Mr && size(Ml) == (6, 6) && Ml != one(Ml)
        # ... and one provenance: the lattice is described and classed as its
        # line (`_describe_map`, `_source_kind`), not as a bare callable, so the
        # fingerprint of the converted DBA example matches the flat script's
        # (the stage 2 record, section 3).
        let pl = one_turn_matrix(lattice).provenance, pr = one_turn_matrix(ring).provenance
            @test pl.source_kind === :element_spec && pr.source_kind === :element_spec
            @test pl.source == pr.source && occursin("DBA", pl.source)
        end
        @test analyze(TwissDispersionAnalysis(strict=false), lattice).status ==
              analyze(TwissDispersionAnalysis(strict=false), ring).status
    end
    # StrongStrongTask takes two lattices through the same one site
    # (`_element_tuple`): the task built from the lattices stores, entry for
    # entry, the LineEntry objects the task built from the lines stores. The
    # smallest pair: a drift and a collision marker each way round.
    let ip = StrongStrongCollision(:ip),
        l1 = BeamLine("B1", DriftSpec(L=0.5), ip), l2 = BeamLine("B2", ip, DriftSpec(L=0.25)),
        tl = StrongStrongTask(Lattice(l1), Lattice(l2)),
        tr = StrongStrongTask(l1, l2)
        @test length(tl.line1) == 2 && length(tl.line2) == 2
        @test all(x === y for (x, y) in zip(tl.line1, tr.line1)) && all(x === y for (x, y) in zip(tl.line2, tr.line2))
        @test !any(x === y for (x, y) in zip(tl.line1, tl.line2))     # anti-vacuity: two different lines
    end
    # The forwards to the line.
    @test line_entries(lattice) === line_entries(ring)
    @test s_positions(lattice) == s_positions(ring) && s_positions(lattice)[end] > 0
    @test find_entries(lattice, sel"DBA/QUADRUPOLE[*]") == [1, 5, 9]
    @test find_entries(lattice, sel"DBA/SBEND[2]") == [7]
    let bl = IOBuffer(), br = IOBuffer()
        knob_report(lattice; io=bl)
        knob_report(ring; io=br)
        text = String(take!(bl))
        @test text == String(take!(br))
        @test occursin("md2a_dba.kf", text) && occursin("DBA/QUADRUPOLE[2] :: kn[2]", text)
    end

    # Refusals, each by name, with the remedy.
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    # Since API migration stage 2 a name with `line = input` is the forwarding
    # composition (the design's input-form table, row 11): a tuple, a bare
    # element and a vector compose under the name; without a name only a single
    # BeamLine supplies one, and each of them is refused by name.
    @test [entry_path(e) for e in line_entries(Lattice("T"; line=(qd, d)).line)] == ["T/QUADRUPOLE", "T/DRIFT"]
    @test [entry_path(e) for e in line_entries(Lattice("T"; line=qd).line)] == ["T/QUADRUPOLE"]
    @test [entry_path(e) for e in line_entries(Lattice("T"; line=[qd, d]).line)] == ["T/QUADRUPOLE", "T/DRIFT"]
    let m = msg(() -> Lattice(; line=(qd, d)))
        @test occursin("only a single BeamLine", m) && occursin("Tuple of 2", m) && occursin("Lattice(\"NAME\"", m)
    end
    let m = msg(() -> Lattice(; line=qd))
        @test occursin("only a single BeamLine", m) && occursin("bare ElementSpec{:quadrupole}", m) &&
              occursin("Lattice(BeamLine(", m)
    end
    @test occursin("Vector of 2", msg(() -> Lattice(; line=[qd, d])))
    let m = msg(() -> Lattice(ring; eltype=String))
        @test occursin("`eltype`", m) && occursin("String", m) && occursin("Number", m)
    end
    # An abstract eltype would void the one-type rule (promote_type(Number, X)
    # is Number): refused by name as abstract, for Number and Real alike.
    for T in (Number, Real)
        let m = msg(() -> Lattice(ring; eltype=T))
            @test occursin("concrete Number type", m) && occursin("got $(T) (abstract", m) && occursin("ONE type", m)
        end
    end
    @test occursin("not a concrete type", msg(() -> Lattice(ring; eltype=Complex)))   # a UnionAll
    @test occursin("`knob_root` is empty", msg(() -> Lattice(ring; knob_root="")))
    # A root is a dotted name of Julia identifiers (a trailing `!` is one, as
    # `@knob` accepts it), and never one
    # of the expression language's reserved constant names (`@knob` refuses
    # those too); the dot rules keep their "malformed" message.
    @test occursin("\"1abc\" is not a knob name", msg(() -> Lattice(ring; knob_root="1abc")))
    @test occursin("\"pi\" is a reserved name", msg(() -> Lattice(ring; knob_root=:pi)))
    @test occursin("malformed", msg(() -> Lattice(ring; knob_root="a..b")))
    let plain = BeamLine("P", qd, d)   # knob-free, so a declared root is accepted on the name alone
        @test Lattice(plain; knob_root="ring").knob_roots === (:ring,)
        @test Lattice(plain; knob_root="ring!").knob_roots === (Symbol("ring!"),)   # a trailing ! is a legal identifier
        @test Lattice(plain; knob_root="esr.power").knob_roots === (Symbol("esr.power"),)
        @test Lattice(plain; knob_root=:ip).knob_roots === (:ip,)
        @test Lattice(plain; knob_root="consts.pi").knob_roots === (Symbol("consts.pi"),)   # namespaced: `@knob`'s own remedy
    end
    @test occursin("malformed", msg(() -> Lattice(ring; knob_root=".a")))
    @test occursin("malformed", msg(() -> Lattice(ring; knob_root="a.")))
    @test occursin("got nothing", msg(() -> Lattice(ring; knob_root=(:a, nothing))))
    # A root under another declared root names one namespace twice (stage 3): refused
    # naming both roots and the remedy, before the dependency check runs.
    let m = msg(() -> Lattice(ring; knob_root=(:ring, "ring.arc")))
        @test startswith(m, "ArgumentError: Lattice: `knob_root` ring.arc sits under ring") && occursin("declare only ring", m)
    end
    @test occursin("`knob_root` must be", msg(() -> Lattice(ring; knob_root=3)))
    @test occursin("empty tuple", msg(() -> Lattice(ring; knob_root=())))
    # The guard is the constructor: the ring without its knob reaches ACCEPTED with no root.
    @test msg(() -> Lattice(BeamLine("DBA", qd, d, bend, d, qd, d, bend, d, qd, rf))) == "ACCEPTED"
end
@testset "Machine description: the knob-root tripwire refuses a dependency outside the declared roots" begin
    # Declared at the testset's top level through the macro forms, which
    # resolve paths by name and never read the root constant (knob_control.md,
    # F-184). `md2a_ring.dep` is a ring knob whose INPUT lives under md2a_ip.
    @knob md2a_ring.k1 = 1.5
    @knob md2a_ip.angle = 0.0125
    @knob md2a_ring.dep = md2a_ip.angle * 2
    @knob md2a_ringx.z = 1.0
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    # The flexible constructor carries an expression inside `kn` (the friendly
    # form accepts one too since D10; this testset is about the roots).
    quad(expr) = ElementSpec{:quadrupole}(; L=0.35, kn=(0.0, expr))

    ring_line = BeamLine("L1", quad(@knob_expr(md2a_ring.k1)), DriftSpec(L=0.5))
    # No root declared: any dependency is refused, naming the remedy and the site.
    let m = msg(() -> Lattice(ring_line))
        @test occursin("knob_root=", m) && occursin("md2a_ring.k1", m) && occursin("L1/QUADRUPOLE :: kn[2]", m)
    end
    # The ring's knob under the ring root: accepted, the root as a Symbol or a String.
    @test Lattice(ring_line; knob_root=:md2a_ring).knob_roots === (:md2a_ring,)
    @test Lattice(ring_line; knob_root="md2a_ring").knob_roots === (:md2a_ring,)
    # A site under another namespace: refused by path, parameter, expression, knob and roots.
    ip_line = BeamLine("L2", quad(@knob_expr(md2a_ip.angle)))
    let m = msg(() -> Lattice(ip_line; knob_root=:md2a_ring))
        @test occursin("knob md2a_ip.angle, read at L2/QUADRUPOLE :: kn[2] = ", m) &&
              occursin("outside the declared knob root(s) md2a_ring", m)
    end
    @test Lattice(ip_line; knob_root=(:md2a_ring, :md2a_ip)).knob_roots === (:md2a_ring, :md2a_ip)
    # Transitive: the dependent knob sits under the ring root; its input does not.
    dep_line = BeamLine("L3", quad(@knob_expr(md2a_ring.dep)))
    let m = msg(() -> Lattice(dep_line; knob_root=:md2a_ring))
        @test occursin("md2a_ip.angle (a dependency of knob md2a_ring.dep)", m) &&
              occursin("L3/QUADRUPOLE :: kn[2]", m)
    end
    @test msg(() -> Lattice(dep_line; knob_root=(:md2a_ring, :md2a_ip))) == "ACCEPTED"
    # A placement override is a site too (the merged view): the same line is
    # accepted before the override is written and refused after.
    ovr_line = BeamLine("L4", QuadrupoleSpec(L=0.35, k1=1.0), DriftSpec(L=0.5))
    @test msg(() -> Lattice(ovr_line; knob_root=:md2a_ring)) == "ACCEPTED"
    ovr_line[1].x_offset = @knob_expr(md2a_ip.angle)
    let m = msg(() -> Lattice(ovr_line; knob_root=:md2a_ring))
        @test occursin("L4/QUADRUPOLE :: x_offset", m) && occursin("md2a_ip.angle", m)
    end
    @test msg(() -> Lattice(ovr_line; knob_root=:md2a_ip)) == "ACCEPTED"
    # The dot rule: md2a_ringx.z is not under md2a_ring (prefix match on the dot).
    dot_line = BeamLine("L5", quad(@knob_expr(md2a_ringx.z)))
    @test occursin("knob md2a_ringx.z, read at", msg(() -> Lattice(dot_line; knob_root=:md2a_ring)))
    @test msg(() -> Lattice(dot_line; knob_root=:md2a_ringx)) == "ACCEPTED"
    # A line's OWN knob-driven parameter (a girder on a knob) is a site as well.
    girder = BeamLine("G", DriftSpec(L=0.5); x_offset=@knob_expr(md2a_ip.angle))
    @test occursin("read at G :: x_offset", msg(() -> Lattice(girder; knob_root=:md2a_ring)))
end
@testset "Machine description: the numeric-type tripwire follows the compile rule" begin
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    # The compile's own answer: an untyped element compiles in the promotion of
    # its stored numeric parameters over a Float64 FLOOR (`numeric_type`), so a
    # Float64 lattice takes untyped Float64 elements, the marker (no numeric
    # value) and an Int literal alike, and refuses a wider literal by path,
    # computed type and the keyword remedy.
    @test eltype(Lattice(BeamLine("F64", MarkerSpec(), QuadrupoleSpec(L=0.3, k1=1.0), DriftSpec(L=1)))) === Float64
    let m = msg(() -> Lattice(BeamLine("F64", DriftSpec(L=0.5), ElementSpec{:drift}(; L=big"0.5"))))
        # Since R6 (2026-11-26) the remedy for a value wider than Float64 is the
        # value in Float64 or a lattice of its type, never the typed form, which
        # would narrow it.
        @test occursin("F64/DRIFT[2] (drift) compiles in BigFloat", m) && occursin("numeric type Float64", m) &&
              occursin("Float64 or narrower", m) && occursin("eltype=BigFloat", m) && !occursin("DriftSpec(...; numeric_type = Float64)", m)
    end
    # A typed Float32 element in a Float64 lattice: a stored type must be exactly eltype.
    let m = msg(() -> Lattice(BeamLine("MIX", QuadrupoleSpec{Float32}(L=0.3, k1=1.0), DriftSpec(L=0.5))))
        @test occursin("MIX/QUADRUPOLE (quadrupole) stores numeric_type = Float32", m) &&
              occursin("numeric type is Float64", m) && occursin("QuadrupoleSpec(...; numeric_type = Float64)", m)
    end
    # A Float32 lattice refuses EVERY untyped element, the marker included
    # (the review's P1: the lattice accepted this line and the task then
    # refused the Float32 beam at the marker, which had compiled Float64), a
    # Float32 literal and an Int parameter too: the floor never narrows. Each
    # names the path, the computed type and the keyword remedy, `@elements`
    # included.
    let m = msg(() -> Lattice(BeamLine("F32", DriftSpec{Float32}(L=0.5), MarkerSpec()); eltype=Float32))
        @test occursin("F32/MARKER (marker) compiles in Float64", m) && occursin("numeric type Float32", m) &&
              occursin("MarkerSpec(...; numeric_type = Float32)", m) && occursin("@elements Float32", m)
    end
    @test occursin("F32/DRIFT (drift) compiles in Float64", msg(() -> Lattice(BeamLine("F32", ElementSpec{:drift}(; L=0.5f0)); eltype=Float32)))
    @test occursin("F32/DRIFT (drift) compiles in Float64", msg(() -> Lattice(BeamLine("F32", ElementSpec{:drift}(; L=0.5f0, nst=4)); eltype=Float32)))
    let m = msg(() -> Lattice(BeamLine("B", DriftSpec(L=0.5)); eltype=Float32))
        @test occursin("B/DRIFT (drift) compiles in Float64", m) && occursin("DriftSpec(...; numeric_type = Float32)", m)
    end
    # The dictionary rule is `numeric_type`'s own fold from the Float64 floor:
    # the empty fold, a Float32 literal and an Int all report Float64.
    @test isempty(Octopus.params(MarkerSpec())) && Octopus._lattice_params_numeric_type(Octopus.params(MarkerSpec())) === Float64
    @test Octopus._lattice_params_numeric_type(Dict{Symbol,Any}(:L => 0.5f0, :nst => 4, :name => "Q", :on => true)) === Float64
    @test Octopus._lattice_params_numeric_type(Dict{Symbol,Any}(:L => big"0.5")) === BigFloat
    @test Octopus._lattice_params_numeric_type(Octopus.params(DriftSpec(L=0.5))) === Octopus.numeric_type(DriftSpec(L=0.5))
    # The remedy is the keyword route every kind accepts, never `Name{T}(...)`:
    # `ThinCrabCavitySpec{Float32}(f)` reads Float32 as the harmonic count N and
    # is refused by name (stage 1 of the API migration).
    let m = msg(() -> Lattice(BeamLine("C", Octopus.element_meta(:thin_crab_cavity).example); eltype=Float32))
        @test occursin("(thin_crab_cavity) compiles in Float64", m) && occursin("ThinCrabCavitySpec(...; numeric_type = Float32)", m) &&
              !occursin("ThinCrabCavitySpec{Float32}", m)
    end
    # The typed route passes and TRACKS: an `@elements Float32` block types
    # every element it emits, the marker included, and the lattice's task takes
    # a Float32 beam (two particles, one turn; anti-vacuity: they moved and
    # stayed Float32).
    @elements Float32 begin
        M = marker()
        D = drift(L = 0.5)
        Q = quadrupole(L = 0.3, k1 = 1.0)
        L = line(M, D, Q)
    end
    rep32() = Phase6DRep(Float32[1.0e-3, -5.0e-4], Float32[2.0e-4, 1.0e-4], Float32[5.0e-4, -1.0e-3],
                         Float32[0.0, -1.0e-4], Float32[0.0, 0.0], Float32[1.0e-3, 0.0])
    let lat32 = Lattice(L; eltype=Float32), a = rep32()
        @test eltype(lat32) === Float32 && Octopus.numeric_type(M) === Float32
        execute!(TrackingTask(lat32), a; turns=1)
        @test eltype(a.x) === Float32 && collect(a.x) != collect(rep32().x)
    end
    # A nested line kept whole follows the wrap's own rule (`_wrap_numeric_type`):
    # built in its members' type while its own parameters promote to the floor,
    # so a Float64 girder offset on Float32 members PASSES and tracks a Float32
    # beam; a BigFloat offset widens the wrap and is refused at the line's path
    # with `BeamLine(...; numeric_type = Float32)` as the remedy, which then
    # passes; a stored type on the line must be eltype; a Float64 member inside
    # is found at its own path; a line with no element member has only its own
    # type.
    let cryo = BeamLine("CRYO", DriftSpec{Float32}(L=0.3), QuadrupoleSpec{Float32}(L=0.3, k1=1.0); x_offset=1.0e-3),
        top = Lattice(BeamLine("TOP", DriftSpec{Float32}(L=0.5), cryo); eltype=Float32), b = rep32()
        @test eltype(top) === Float32 && Octopus._line_has_own_state(cryo)
        execute!(TrackingTask(top), b; turns=1)
        @test eltype(b.x) === Float32 && collect(b.x) != collect(rep32().x)
    end
    # ... and since R6 (2026-11-26) the remedy for a value wider than Float64
    # is the value in Float64 or a lattice of its type, never a typed form,
    # which would narrow it (the typed line below is refused for that).
    let m = msg(() -> Lattice(BeamLine("TOP", DriftSpec{Float32}(L=0.5), BeamLine("CRYO", DriftSpec{Float32}(L=0.3); x_offset=big"1.0e-3")); eltype=Float32))
        @test occursin("TOP/CRYO (line) compiles in BigFloat", m) && occursin("Float64 or narrower", m) &&
              occursin("eltype=BigFloat", m) && !occursin("numeric_type = Float32", m)
    end
    # The `:line` kind declares `numeric_type` (the remedy's keyword; it was
    # undeclared until this stage although `_wrap_numeric_type` reads it), so
    # the remedy constructs silently -- for a Float64 offset, which it narrows;
    # a BigFloat offset on the typed line is refused by name at the lattice (R6).
    let typed_cryo = @test_nowarn BeamLine("CRYO", DriftSpec{Float32}(L=0.3); x_offset=1.0e-3, numeric_type=Float32)
        @test eltype(Lattice(BeamLine("TOP", DriftSpec{Float32}(L=0.5), typed_cryo); eltype=Float32)) === Float32
    end
    let wide_cryo = BeamLine("CRYO", DriftSpec{Float32}(L=0.3); x_offset=big"1.0e-3", numeric_type=Float32),
        m = msg(() -> Lattice(BeamLine("TOP", DriftSpec{Float32}(L=0.5), wide_cryo); eltype=Float32))
        @test occursin("TOP/CRYO (line): numeric_type = Float32 cannot hold parameter `x_offset`'s BigFloat value", m)
    end
    let cryo64 = @test_nowarn BeamLine("CRYO", DriftSpec{Float32}(L=0.3); numeric_type=Float64)
        @test occursin("TOP/CRYO (line) stores numeric_type = Float64", msg(() -> Lattice(BeamLine("TOP", DriftSpec{Float32}(L=0.5), cryo64); eltype=Float32)))
    end
    @test occursin("CRYO/DRIFT (drift) compiles in Float64", msg(() -> Lattice(BeamLine("TOP", DriftSpec{Float32}(L=0.5), BeamLine("CRYO", DriftSpec(L=0.3); x_offset=1.0f-3)); eltype=Float32)))
    @test occursin("TOP/EMPTY (line) compiles in Float64", msg(() -> Lattice(BeamLine("TOP", DriftSpec{Float32}(L=0.5), BeamLine("EMPTY"; x_offset=1.0e-3)); eltype=Float32)))
    # A placement override is a stored value too (the merged view): the same
    # line is accepted before a BigFloat offset is written on one placement and
    # refused at that placement's path after ...
    let line = BeamLine("OVR", DriftSpec(L=0.5), DriftSpec(L=0.5))
        @test msg(() -> Lattice(line)) == "ACCEPTED"
        line[2].x_offset = big"1.0e-3"
        @test occursin("OVR/DRIFT[2] (drift) compiles in BigFloat", msg(() -> Lattice(line)))
    end
    # ... while on a TYPED element the stored type wins, as in `numeric_type`
    # (the compile converts the override to the element's type).
    let line = BeamLine("TYPED", DriftSpec{Float32}(L=0.5))
        line[1].x_offset = 1.0e-3
        @test eltype(Lattice(line; eltype=Float32)) === Float32
    end
    # The top-level line's own parameters are checked when it carries state of
    # its own (it then compiles whole, `_element_tuple`), by the same wrap rule:
    # a Float64 offset on Float32 members passes and tracks, a BigFloat one is
    # refused under the line's name in a Float32 and in a Float64 lattice; a
    # line with nothing of its own dissolves and is no element to check.
    let g = BeamLine("G", DriftSpec{Float32}(L=0.5), QuadrupoleSpec{Float32}(L=0.3, k1=1.0); x_offset=1.0e-3), c = rep32()
        execute!(TrackingTask(Lattice(g; eltype=Float32)), c; turns=1)
        @test eltype(c.x) === Float32 && collect(c.x) != collect(rep32().x)
    end
    @test occursin("G (line) compiles in BigFloat", msg(() -> Lattice(BeamLine("G", DriftSpec{Float32}(L=0.5); x_offset=big"1.0e-3"); eltype=Float32)))
    @test occursin("G (line) compiles in BigFloat", msg(() -> Lattice(BeamLine("G", DriftSpec(L=0.5); x_offset=big"1.0e-3"))))
end
@testset "Machine description: lattice equality is structural and the record prints" begin
    @knob md2a_eq.k1 = 1.5
    proton = ReferenceParticle(charge=1.0, mc2=PMASS_EV, E0=3.0e9)
    quad(; nst=4) = ElementSpec{:quadrupole}(; L=0.25, kn=(0.0, @knob_expr(md2a_eq.k1)), nst=nst, integrator_order=4)
    mkline(; name="A", L=0.6, tags=(), swap=false) = swap ?
        BeamLine(name, DriftSpec(L=L; name="D1"), quad(); tags=tags) :
        BeamLine(name, quad(), DriftSpec(L=L; name="D1"); tags=tags)
    # A lattice carries no reference since API migration stage 4C (the beam's; a design
    # reference is saved machine data), so the reference is no ingredient of `==` any more.
    a = Lattice(mkline(); knob_root=:md2a_eq)
    b = Lattice(mkline(); knob_root=:md2a_eq)
    @test a.line !== b.line                   # independently built ...
    @test a == b && hash(a) == hash(b)        # ... yet equal, with equal hashes
    # Each ingredient changes the verdict.
    @test a != Lattice(mkline(name="B"); knob_root=:md2a_eq)                  # the name
    @test a != Lattice(mkline(); knob_root=(:md2a_eq, :md2a_ip))    # the roots
    @test a != Lattice(mkline(L=0.7); knob_root=:md2a_eq)           # an element parameter
    @test a != Lattice(mkline(tags=(:md2a_t,)); knob_root=:md2a_eq) # a tag
    @test a != Lattice(mkline(swap=true); knob_root=:md2a_eq)       # the order
    let line = mkline()
        line[2].x_offset = 1.0e-4
        @test a != Lattice(line; knob_root=:md2a_eq)                 # a placement override
    end
    # One line, two numeric types: eltype alone decides. The empty line is the
    # one line both types accept (an element is typed by exactly one of them,
    # the numeric-type testset).
    let m = BeamLine("M")
        @test Lattice(m) == Lattice(m) && Lattice(m) != Lattice(m; eltype=Float32)
    end
    # A knob expression compares as a tree: separately built expressions are
    # equal, a different tree is not; the walker sees specs by content while
    # the specs' own `==` stays identity (defined on Lattice ONLY).
    @test @knob_expr(2 * md2a_eq.k1) == @knob_expr(2 * md2a_eq.k1)
    @test @knob_expr(2 * md2a_eq.k1) != @knob_expr(3 * md2a_eq.k1)
    @test quad() != quad() && Octopus._lattice_structurally_equal(quad(), quad())
    @test !Octopus._lattice_structurally_equal(quad(), quad(nst=8))
    @test Octopus._lattice_structurally_equal((1.0, NaN, :x, nothing), (1.0, NaN, :x, nothing))   # isequal on numbers
    @test !Octopus._lattice_structurally_equal([1.0, 2.0], (1.0, 2.0))                           # a vector is not a tuple
    # A primitive parameter compares by identity: an `@enum` has no fields, so
    # the field walk found every pair of its values equal, and two lattices
    # differing only in the coupling mode (Edwards-Teng form 1 or 2) were `==`.
    let xa() = BeamLine("X", XYCouplingSpec(r1=0.1, mode=XY_MODEA)), xb() = BeamLine("X", XYCouplingSpec(r1=0.1, mode=XY_MODEB))
        @test isprimitivetype(typeof(XY_MODEB)) && getparam(getfield(line_entries(xb())[1], :spec), :mode) === XY_MODEB
        @test Lattice(xa()) == Lattice(xa())
        @test Lattice(xa()) != Lattice(xb())
    end
    # The record prints on one line with the name and the placement count.
    let s = sprint(show, a)
        @test occursin("Lattice(\"A\": 2 placements, 0.85 m, Float64, knob roots (md2a_eq,))", s) &&
              !occursin("reference", s) && !occursin('\n', s)
    end
    let s = sprint(show, Lattice(BeamLine("M", MarkerSpec())))
        @test occursin("1 placement, 0.0 m, Float64, no knob roots)", s) && !occursin("reference", s)
    end
    # A knob-valued length whose knob is declared and not yet assigned is a
    # legal lattice (design D10); its display prints the length as pending with
    # the knob's own message instead of throwing, and prints the number once the
    # knob has a value.
    @knob md2a_show.len
    let klat = Lattice(BeamLine("K", ElementSpec{:drift}(; L=@knob_expr(md2a_show.len))); knob_root=:md2a_show)
        s = sprint(show, klat)
        @test occursin("length pending (knob md2a_show.len has no value", s) && occursin("knob roots (md2a_show,)", s) && !occursin('\n', s)
        @knob md2a_show.len = 0.75
        @test occursin("1 placement, 0.75 m", sprint(show, klat))
    end
end
@testset "Machine description: the wiring walker sees the knobs the compile resolves inside a nested spec or a NamedTuple" begin
    # `_param_has_knob` and `_resolve_knob_param` (src/knobs/Knobs.jl) descend a
    # NamedTuple value and a nested spec (the Gaussian strong beam's `thin`
    # kernel, where `GaussianStrongBeamSpec(kbb=@knob_expr(...))` stores its
    # knob, design D10); the wiring walker `_knob_value_sites!` did not, so
    # `knob_report` answered "No knob-driven parameters" for a knob the compile
    # resolved and the lattice's knob-root tripwire never saw it (stage 2
    # review, F3). The keyword set is the kind's registry example's.
    @knob md2a_gsb.k = 1.0e-4
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    gsb = GaussianStrongBeamSpec(kbb=@knob_expr(md2a_gsb.k), beta=(1.0, 1.0), sigma=(1e-3, 1e-3), ns=3, sigz=0.01)
    @test Octopus.params(gsb)[:thin] isa ElementSpec && Octopus._param_has_knob(Octopus.params(gsb)[:thin])
    gline = BeamLine("G", gsb)
    let buf = IOBuffer()
        knob_report(gline; io=buf)
        text = String(take!(buf))
        @test occursin("G/GAUSSIAN_STRONG_BEAM :: thin.kbb = md2a_gsb.k", text) && !occursin("No knob-driven", text)
    end
    let m = msg(() -> Lattice(gline))
        @test occursin("reads knob md2a_gsb.k at G/GAUSSIAN_STRONG_BEAM :: thin.kbb", m) && occursin("knob_root=:md2a_gsb", m)
    end
    @test Lattice(gline; knob_root=:md2a_gsb).knob_roots === (:md2a_gsb,)
    @test occursin("outside the declared knob root(s) md2a_other", msg(() -> Lattice(gline; knob_root=:md2a_other)))
    # The NamedTuple shape, through the walker directly: one site per field
    # holding a knob, labelled `param.field`; a knob-free field is no site; the
    # shapes compose (a NamedTuple inside a tuple).
    sites() = NamedTuple{(:site, :param, :expr),Tuple{String,String,Any}}[]
    let out = sites()
        Octopus._knob_value_sites!(out, "s", "p", (a=@knob_expr(md2a_gsb.k), b=1.0))
        @test length(out) == 1 && out[1].site == "s" && out[1].param == "p.a" && out[1].expr == @knob_expr(md2a_gsb.k)
    end
    let out = sites()
        Octopus._knob_value_sites!(out, "s", "p", (1.0, (q=(2.0, @knob_expr(md2a_gsb.k)),)))
        @test map(x -> x.param, out) == ["p[2].q[2]"]
    end
    # The property over every registered kind's example, derived from the
    # registry (ELEMENT_META_BY_KIND): planting a knob expression at the first
    # numeric leaf of each container- or spec-shaped parameter (Tuple,
    # NamedTuple, Array, nested ElementSpec, any nesting) makes `_param_has_knob`
    # true AND yields a site labelled under that key, while the knob-free
    # original yields none: the walker and the resolver agree on every shape
    # the registry ships. A scalar is the one-step case and needs no planting;
    # a value with no numeric leaf (a tuple of `nothing`s) is skipped.
    plant(v) = nothing
    plant(v::Bool) = nothing
    plant(v::Number) = @knob_expr(md2a_gsb.k)
    function plant(v::Tuple)
        i = findfirst(x -> plant(x) !== nothing, v)
        return i === nothing ? nothing : ntuple(j -> j == i ? plant(v[j]) : v[j], length(v))
    end
    function plant(v::NamedTuple)
        t = plant(Tuple(v))
        return t === nothing ? nothing : NamedTuple{keys(v)}(t)
    end
    function plant(v::AbstractArray)
        i = findfirst(x -> plant(x) !== nothing, v)
        i === nothing && return nothing
        out = collect(Any, v)
        out[i] = plant(v[i])
        return out
    end
    function plant(v::ElementSpec)
        ps = copy(Octopus.params(v))
        for (key, x) in sort!(collect(ps); by=p -> string(p[1]))
            px = plant(x)
            px === nothing && continue
            ps[key] = px
            return ElementSpec{Octopus.kind(v)}(ps)
        end
        return nothing
    end
    planted = Symbol[]
    failures = String[]
    shapes = Set{Symbol}()
    for (k, meta) in sort!(collect(Octopus.ELEMENT_META_BY_KIND); by=first)
        ex = meta.example
        ex isa ElementSpec || continue
        for (key, v) in sort!(collect(Octopus.params(ex)); by=p -> string(p[1]))
            v isa Union{Tuple,NamedTuple,AbstractArray,ElementSpec} || continue
            pv = plant(v)
            pv === nothing && continue
            push!(planted, Symbol("$(k).$(key)"))
            push!(shapes, v isa Tuple ? :Tuple : v isa NamedTuple ? :NamedTuple : v isa ElementSpec ? :ElementSpec : :Array)
            with_knob = sites()
            Octopus._knob_value_sites!(with_knob, "s", string(key), pv)
            without = sites()
            Octopus._knob_value_sites!(without, "s", string(key), v)
            ok = Octopus._param_has_knob(pv) && !isempty(with_knob) &&
                 all(startswith(x.param, string(key)) for x in with_knob) &&
                 !Octopus._param_has_knob(v) && isempty(without)
            ok || push!(failures, "$(k).$(key) :: $(typeof(v)) -> has_knob=$(Octopus._param_has_knob(pv)) sites=$(map(x -> x.param, with_knob)) knob-free sites=$(length(without))")
        end
    end
    @test isempty(failures)
    @test length(planted) >= 10 && :Tuple in shapes && :ElementSpec in shapes   # anti-vacuity: the sweep ran over both shapes of the finding
    @test Symbol("gaussian_strong_beam.thin") in planted
end
# [MD2-E] Machine description stage 2, unit E: the shipped DBA example as a declarative
# lattice module.

@testset "Machine description: the shipped DBA lattice module builds an equal lattice when included twice" begin
    # examples/twiss_dispersion_dba_ring.jl declares its ring in `module DBARing`
    # (declarations only: a ReferenceParticle, the knob ring.qf_k1 under the
    # lattice's root, an @elements block, the Lattice record), the precedent for
    # a lattice module (design D8). Included twice into two fresh sandbox modules
    # it builds two distinct but equal lattices; the script's two analyses run
    # each time (about a second), printing to devnull. The knob registry is
    # process-global, so the second include redeclares `ring.qf_k1 = 1.5` over
    # the first: the same value, an accepted redefinition.
    script = joinpath(pkgdir(Octopus), "examples", "twiss_dispersion_dba_ring.jl")
    include_dba() = begin
        m = Module(gensym(:DBA))
        Core.eval(m, :(const Octopus = $Octopus))
        redirect_stdout(devnull) do
            Base.include(m, script)
        end
        m
    end
    m1 = include_dba()
    m2 = include_dba()
    # Bindings created by include are read back through eval: the testset body
    # runs in the world age it started in (Julia 1.12).
    l1 = Core.eval(m1, :(DBARing.lattice))
    l2 = Core.eval(m2, :(DBARing.lattice))
    @test l1 isa Lattice && l2 isa Lattice
    @test l1 == l2
    @test hash(l1) == hash(l2)
    @test l1 !== l2
    @test l1.line !== l2.line
    @test l1.knob_roots == (:ring,)
    # The module's reference is its own value (the cavity's and the analysis's); the lattice carries none
    # (API migration stage 4C: the reference is the beam's, a design reference is saved data).
    ref1 = Core.eval(m1, :(DBARing.reference))
    @test ref1 == ReferenceParticle(; charge = 1, mc2 = PMASS_EV, E0 = 3.0e9)
    # The top-level `lattice` the script's two `analyze` calls read is the record.
    @test Core.eval(m1, :lattice) === l1
    # The focusing strength is the knob expression, not its number: kn[2] of the
    # QF placement prints as the knob path and evaluates to the declared value.
    qf = l1.line[5]
    @test entry_path(qf) == "DBA_RING/QF"
    k = getparam(getfield(qf, :spec), :kn)[2]
    @test k isa AbstractKnobExpression && string(k) == "ring.qf_k1"
    @test knob_value(k) == 1.5
    # Anti-vacuity: the same declarations by hand are equal to the shipped
    # lattice with QF's k1 as the knob expression and NOT equal with k1 = 1.6,
    # so the equality above compares the parameters, trees included.
    beta0, gamma0 = reference_beta_gamma(ref1)
    QD = QuadrupoleSpec(; name = "QD", numeric_type = Float64, L = 0.25, kn = (0.0, -1.1), nst = 4, integrator_order = 4)
    D = DriftSpec(; name = "D", numeric_type = Float64, L = 0.6)
    BEND = SBendSpec(; name = "BEND", numeric_type = Float64, L = 1.0, h = 0.2, b0 = 0.2, nst = 4, integrator_order = 4)
    # (the shipped RF is built with `reference`, which stores its particle beside gamma0 since rounding-triage unit CP)
    RF = ThinRFCavitySpec(400.0e6; name = "RF", numeric_type = Float64, strength = 0.02, gamma0,
                          mc2 = ref1.mc2, charge = ref1.charge)
    by_hand(qf) = Lattice(BeamLine("DBA_RING", QD, D, BEND, D, qf, D, BEND, D, QD, RF); knob_root = :ring)
    @test by_hand(QuadrupoleSpec(; name = "QF", numeric_type = Float64, L = 0.35, k1 = @knob_expr(ring.qf_k1),
                                 nst = 4, integrator_order = 4)) == l1
    @test by_hand(QuadrupoleSpec(; name = "QF", numeric_type = Float64, L = 0.35, k1 = 1.6,
                                 nst = 4, integrator_order = 4)) != l1
end
# [MD3-A] Machine description stage 3, unit A: the `Machine` namespace (lattices by name, the
# shared knob roots and the machine-level root tripwire, readers, structural equality, show),
# the implicit one-lattice machine, and the machine accepted where a line is (`_element_tuple`,
# the one-turn-matrix helpers, the two StrongStrongTask machine forms) with the compiled
# runtime and the tracked coordinates of the tuple spelling.

@testset "Machine description: a Machine holds lattices by name and the implicit one-lattice machine equals the explicit one" begin
    # Knob-free lines, so a declared root is accepted on its name alone (the
    # stage 2 Lattice testset); two placements in B1, three in B2.
    mk1(L) = Lattice(BeamLine("B1", DriftSpec(L=L), QuadrupoleSpec(L=0.3, k1=1.0)); knob_root=:md3a_b1)
    mk2()  = Lattice(BeamLine("B2", DriftSpec(L=0.25), QuadrupoleSpec(L=0.3, k1=-1.0), DriftSpec(L=0.25)))
    l1, l2 = mk1(0.5), mk2()
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end

    # Construction from a tuple, a vector and a single Lattice; the readers.
    mt = Machine("md3a_EIC"; lattices=(l1, l2))
    mv = Machine("md3a_EIC"; lattices=[l1, l2])
    ms = Machine("md3a_ONE"; lattices=l1)
    @test mt.name == "md3a_EIC" && mt.lattices === (l1, l2) && mt.knob_roots === ()
    @test mv.lattices === (l1, l2) && ms.lattices === (l1,)
    @test keys(mt) == ("B1", "B2") && keys(ms) == ("B1",)
    @test mt[:B1] === l1 && mt["B2"] === l2
    @test haskey(mt, :B2) && haskey(mt, "B1") && !haskey(mt, :B3) && !haskey(ms, "B2")
    @test length(mt) == 2 && length(ms) == 1
    @test collect(mt) == [l1, l2] && all(x === y for (x, y) in zip(mt, (l1, l2)))
    @test eltype(Machine) === Lattice && eltype(mt) === Lattice

    # The implicit one-lattice machine equals the explicit one, and equal
    # machines hash equal: two lattices built independently (not ===) and
    # structurally equal make equal machines.
    @test Machine(l1) == Machine("B1"; lattices=(l1,))
    @test Machine(l1).lattices === (l1,)
    let l1b = mk1(0.5)
        @test l1b !== l1 && l1b == l1
        @test Machine("md3a_EIC"; lattices=(l1b, mk2())) == mt
        @test hash(Machine("md3a_EIC"; lattices=(l1b, mk2()))) == hash(mt)
    end
    # Anti-vacuity: a changed element parameter, a changed name, a changed
    # shared root and a reordering each break the equality.
    @test Machine("md3a_EIC"; lattices=(mk1(0.51), l2)) != mt
    @test Machine("md3a_EIC2"; lattices=(l1, l2)) != mt
    @test Machine("md3a_EIC"; lattices=(l1, l2), knob_root=:md3a_shared) != mt
    @test Machine("md3a_EIC"; lattices=(l2, l1)) != mt

    # `show` is one line naming the machine, each lattice with its placement
    # count, and the shared roots (none, one, two).
    @test sprint(show, Machine("md3a_EIC"; lattices=(l1, l2), knob_root=:md3a_shared)) ==
          "Machine(\"md3a_EIC\": 2 lattices B1 (2 placements), B2 (3 placements), shared knob roots (md3a_shared,))"
    @test sprint(show, ms) == "Machine(\"md3a_ONE\": 1 lattice B1 (2 placements), no shared knob roots)"
    @test sprint(show, Machine("md3a_EIC"; lattices=(l1, l2), knob_root=(:md3a_s1, "md3a_s2"))) ==
          "Machine(\"md3a_EIC\": 2 lattices B1 (2 placements), B2 (3 placements), shared knob roots (md3a_s1, md3a_s2))"

    # Refusals, each by name, with the remedy.
    let m = msg(() -> Machine("T"; lattices=()))
        @test startswith(m, "ArgumentError: Machine(\"T\"):") && occursin("empty tuple", m) && occursin("at least one Lattice", m)
    end
    @test occursin("empty vector", msg(() -> Machine("T"; lattices=Lattice[])))
    let m = msg(() -> Machine("T"; lattices=(l1, l2.line)))
        @test startswith(m, "ArgumentError: Machine(\"T\"):") && occursin("entry 2", m) && occursin("bare BeamLine \"B2\"", m) &&
              occursin("Lattice(", m)
    end
    let m = msg(() -> Machine("T"; lattices=(DriftSpec(L=0.5), QuadrupoleSpec(L=0.3, k1=1.0))))
        @test occursin("entry 1", m) && occursin("bare ElementSpec{:drift}", m) && occursin("Lattice(", m)
    end
    let m = msg(() -> Machine("T"; lattices=((DriftSpec(L=0.5), QuadrupoleSpec(L=0.3, k1=1.0)),)))
        @test occursin("Tuple of 2 element(s)", m) && occursin("Lattice(", m)
    end
    let m = msg(() -> Machine("T"; lattices=l2.line))
        @test occursin("`lattices` must be a Lattice", m) && occursin("bare BeamLine \"B2\"", m)
    end
    @test occursin("a value of type Int64", msg(() -> Machine("T"; lattices=3)))
    let m = msg(() -> Machine("T"; lattices=(l1, l2, mk1(0.7))))
        @test startswith(m, "ArgumentError: Machine(\"T\"):") && occursin("two lattices named \"B1\"", m) &&
              occursin("entries 1 and 3", m) && occursin("must be unique", m)
    end
    let m = msg(() -> mt[:B3])
        @test startswith(m, "ArgumentError: Machine(\"md3a_EIC\"):") && occursin("no lattice named \"B3\"", m) &&
              occursin("\"B1\", \"B2\"", m) && occursin("machine[:B1]", m)
    end
    @test occursin("no lattice named \"b1\"", msg(() -> mt["b1"]))   # keys are case-sensitive strings
    # The root spellings are `Lattice`'s, refused by name under the machine's own label.
    let m = msg(() -> Machine("T"; lattices=(l1,), knob_root="a..b"))
        @test startswith(m, "ArgumentError: Machine:") && occursin("malformed", m)
    end
    @test startswith(msg(() -> Machine("T"; lattices=(l1,), knob_root=:pi)), "ArgumentError: Machine: `knob_root` \"pi\" is a reserved name")
    @test startswith(msg(() -> Machine("T"; lattices=(l1,), knob_root=(:a, 2))), "ArgumentError: Machine: every entry of `knob_root`")
    @test startswith(msg(() -> Machine("T"; lattices=(l1,), knob_root=())), "ArgumentError: Machine: `knob_root` is an empty tuple")
    # The guard is the constructor: the same spellings reach ACCEPTED on a Lattice.
    @test Lattice(l1.line; knob_root="md3a_b1").knob_roots === (:md3a_b1,)
end
@testset "Machine description: the machine-level knob-root tripwire refuses an undeclared shared root and overlapping roots" begin
    # Declared at the testset's top level through the macro forms
    # (knob_control.md, F-184); the registry is process-global, hence the tag.
    @knob md3a_ip.angle = 0.0125
    @knob md3a_ring.k1 = 1.5
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    quad(expr) = ElementSpec{:quadrupole}(; L=0.35, kn=(0.0, expr))
    # Two lattices both reading a knob under md3a_ip: each passes the
    # Lattice-level check on its own ...
    lip1 = Lattice(BeamLine("B1", quad(@knob_expr(md3a_ip.angle)), DriftSpec(L=0.5)); knob_root=:md3a_ip)
    lip2 = Lattice(BeamLine("B2", DriftSpec(L=0.25), quad(@knob_expr(md3a_ip.angle))); knob_root=:md3a_ip)
    @test lip1.knob_roots === (:md3a_ip,) && lip2.knob_roots === (:md3a_ip,)
    # ... and the machine refuses the pair until the sharing is declared, by
    # the root, the lattices and both remedies.
    let m = msg(() -> Machine("md3a_M"; lattices=(lip1, lip2)))
        @test startswith(m, "ArgumentError: Machine(\"md3a_M\"):") && occursin("knob root md3a_ip is declared by 2 lattices", m) &&
              occursin("(lattice \"B1\", lattice \"B2\")", m) && occursin("knob_root = :md3a_ip", m) &&
              occursin("root of its own", m)
    end
    let m = Machine("md3a_M"; lattices=(lip1, lip2), knob_root=:md3a_ip)
        @test m.knob_roots === (:md3a_ip,) && m.lattices === (lip1, lip2)
    end
    @test Machine("md3a_M"; lattices=(lip1, lip2), knob_root=("md3a_ip", :md3a_other)).knob_roots === (:md3a_ip, :md3a_other)
    # Three lattices, one pair sharing: the pair is named, the third is not.
    lring = Lattice(BeamLine("B3", quad(@knob_expr(md3a_ring.k1))); knob_root=:md3a_ring)
    let m = msg(() -> Machine("md3a_M"; lattices=(lip1, lring, lip2)))
        @test occursin("declared by 2 lattices (lattice \"B1\", lattice \"B2\")", m) && !occursin("\"B3\"", m)
    end
    # Overlapping roots, md3a_ring beside md3a_ring.arc: two lattices, either
    # order, ...
    plain(name) = BeamLine(name, DriftSpec(L=0.5))
    la = Lattice(plain("A"); knob_root=:md3a_ring)
    lb = Lattice(plain("B"); knob_root="md3a_ring.arc")
    let m = msg(() -> Machine("md3a_M"; lattices=(la, lb)))
        @test startswith(m, "ArgumentError: Machine(\"md3a_M\"):") &&
              occursin("knob roots md3a_ring (declared by lattice \"A\") and md3a_ring.arc (declared by lattice \"B\") overlap", m) &&
              occursin("dotted prefix", m) && occursin("do not nest", m)
    end
    @test occursin("md3a_ring.arc (declared by lattice \"B\") and md3a_ring (declared by lattice \"A\") overlap",
                   msg(() -> Machine("md3a_M"; lattices=(lb, la))))
    # ... a lattice root beside a shared root, ...
    let m = msg(() -> Machine("md3a_M"; lattices=(la,), knob_root="md3a_ring.arc"))
        @test occursin("md3a_ring (declared by lattice \"A\")", m) &&
              occursin("md3a_ring.arc (declared by the machine's shared knob roots)", m)
    end
    # (Two nesting roots of ONE lattice never reach the machine: `Lattice`
    # refuses them itself, the stage 2 Lattice testset's arm.)
    # The dot rule: md3a_ringx is not under md3a_ring, so that pair is accepted.
    let lx = Lattice(plain("X"); knob_root=:md3a_ringx)
        @test Machine("md3a_M"; lattices=(la, lx)).lattices === (la, lx)
    end
    # Accepted: a shared root only one lattice declares, one no lattice
    # declares, and two lattices of distinct non-nesting roots with nothing shared.
    let lnone = Lattice(plain("N"))
        @test Machine("md3a_M"; lattices=(la, lnone), knob_root=:md3a_ring).knob_roots === (:md3a_ring,)
        @test Machine("md3a_M"; lattices=(lnone,), knob_root=:md3a_unused).knob_roots === (:md3a_unused,)
        @test Machine("md3a_M"; lattices=(la, lip1)).knob_roots === ()
    end
end
@testset "Machine description: a Machine where a line is expected is refused by name, one lattice or several; the analysis conveniences keep the one-lattice machine" begin
    # The knob-free DBA ring of the stage 2 Lattice testset, closed by a thin
    # RF cavity, as a bare spec tuple and as a one-lattice machine.
    beta0, gamma0 = reference_beta_gamma(3.0e9, PMASS_EV)
    qd   = QuadrupoleSpec(L=0.25, kn=(0.0, -1.1), nst=4, integrator_order=4)
    qf   = QuadrupoleSpec(L=0.35, kn=(0.0, 1.5), nst=4, integrator_order=4)
    d    = DriftSpec(L=0.6)
    bend = SBendSpec(L=1.0, h=0.2, b0=0.2, nst=4, integrator_order=4)
    rf   = ThinRFCavitySpec(400.0e6; strength=0.02, gamma0=gamma0)
    specs = (qd, d, bend, d, qf, d, bend, d, qd, rf)
    proton = ReferenceParticle(charge=1.0, mc2=PMASS_EV, E0=3.0e9)
    lattice = Lattice(BeamLine("md3a_DBA", specs...))    # a lattice reference until API migration stage 4C; the beam's is `proton`
    machine = Machine(lattice)
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end

    # A Machine is not a line (API migration stage 7, ruling 46): until stage 5 a one-lattice machine was
    # accepted where a line is, stage 5 deprecated the spelling, stage 7 refuses it by name at the one site
    # every task's line input arrives (`_element_tuple`), naming the machine, its count and names, both
    # replacements and the stage; the same refusal for one lattice as for several (below).
    let m = msg(() -> TrackingTask(machine))
        @test startswith(m, "ArgumentError: a Machine is not a line: Machine(\"md3a_DBA\") holds 1 lattice (\"md3a_DBA\")") &&
              occursin("TrackingTask(machine[:NAME]; machine = machine)", m) &&
              occursin("TrackingTask(machine[:md3a_DBA]; machine = machine)", m) && occursin("API migration stage 7", m)
        @test msg(() -> Octopus._element_tuple(machine)) == m
    end
    # The explicit selection sees exactly the placements the lattice's line gives (D15, one site).
    @test all(x === y for (x, y) in zip(Octopus._element_tuple(machine[:md3a_DBA]), Octopus._element_tuple(lattice))) &&
          length(Octopus._element_tuple(lattice)) == 10
    # Identically built beams (the global seed reset before each build, one
    # explicit stream id) track bitwise alike through the machine and through
    # the bare tuple; anti-vacuity: a fresh build of the same beam differs
    # from the tracked one.
    mkb() = begin
        set_global_rng!(seed=20261125, method=:philox)
        Beam(64, CPUThreadsBackend, Float64; beta=(1.0, 1.0, 1.0), alpha=(0.0, 0.0, 0.0),
             emit=(1.0e-4, 1.0e-4, 1.0e-3) .^ 2 ./ (1.0, 1.0, 1.0), rng_id=4101, reference=proton)
    end
    coords(b) = [collect(getproperty(b.rep, f)) for f in (:x, :px, :y, :py, :z, :pz)]
    let bm = mkb(), bt = mkb()
        @test coords(bm) == coords(bt)
        execute!(TrackingTask(lattice; machine=machine), bm; turns=3)     # the explicit selection (API migration stage 5)
        execute!(TrackingTask(specs), bt; turns=3)
        @test coords(bm) == coords(bt)
        @test coords(bm) != coords(mkb())
    end
    # The analysis route: one and the same one-turn matrix and provenance, the
    # same Twiss verdict and matrix.
    let om = one_turn_matrix(machine), ol = one_turn_matrix(lattice)
        @test om.matrix == ol.matrix && size(om.matrix) == (6, 6) && om.matrix != one(om.matrix)
        @test om.provenance.source_kind === ol.provenance.source_kind === :element_spec &&
              om.provenance.source == ol.provenance.source
    end
    let rm = analyze(TwissDispersionAnalysis(strict=false), machine),
        rl = analyze(TwissDispersionAnalysis(strict=false), lattice)
        @test rm.status == rl.status && rm.matrix == rl.matrix
    end

    # A machine of two lattices handed where one line is wanted: refused by
    # name in all three consumers, with the machine, its count and names, the
    # consumer, and the remedies.
    two = Machine("md3a_TWO"; lattices=(lattice, Lattice(BeamLine("md3a_DBA2", specs...))))
    let m = msg(() -> TrackingTask(two))
        @test startswith(m, "ArgumentError: a Machine is not a line: Machine(\"md3a_TWO\") holds 2 lattices (\"md3a_DBA\", \"md3a_DBA2\")") &&
              occursin("TrackingTask(machine[:md3a_DBA]; machine = machine)", m) &&
              occursin("StrongStrongTask(machine[:md3a_DBA], machine[:md3a_DBA2]; machine = machine)", m) &&
              occursin("API migration stage 7", m)
    end
    let m = msg(() -> one_turn_matrix(two))
        @test startswith(m, "ArgumentError: Machine(\"md3a_TWO\"):") && occursin("one_turn_matrix takes one line", m) && occursin("machine[:", m)
    end
    let m = msg(() -> analyze(TwissDispersionAnalysis(strict=false), two))
        @test startswith(m, "ArgumentError: Machine(\"md3a_TWO\"):") && occursin("machine[:", m)
    end
    # The remedy works: the named lattice goes through.
    @test one_turn_matrix(two[:md3a_DBA2]).matrix == one_turn_matrix(lattice).matrix
end
@testset "Machine description: StrongStrongTask takes a machine and compiles the runtime the tuple spelling compiles" begin
    # Two short lines sharing one soft-Gaussian collision marker, a Linear6D
    # map each (the run-artifact testset's pair), as bare tuples and as the
    # lattices of one machine.
    ip = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver())
    L6s(b, t) = Linear6DSpec{Float64}(; beta1=b, beta2=b, alpha1=(0.0, 0.0, 0.0),
                                      alpha2=(0.0, 0.0, 0.0), dmu=2pi .* t)
    l6a = L6s((0.55, 0.056, 12.7), (0.08, 0.14, -0.069))
    l6b = L6s((0.8, 0.072, 90.9), (0.228, 0.210, -0.01))
    tuple1, tuple2 = (ip, l6a), (ip, l6b)
    lat1 = Lattice(BeamLine("B1", ip, l6a))
    lat2 = Lattice(BeamLine("B2", ip, l6b))
    machine = Machine("md3a_EIC"; lattices=(lat1, lat2))
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    spec(entry) = getfield(entry, :spec)

    tt = StrongStrongTask(tuple1, tuple2)
    # The explicit selection with the machine as provenance (API migration stage 5, ruling 31); the
    # retired machine forms forward to it, pinned in test/suite/task_selection.jl.
    tm = StrongStrongTask(machine[:B1], machine[:B2]; machine=machine)
    tb = StrongStrongTask(lat1, lat2; machine=machine)
    # The machine task's entries carry the very spec objects of the tuples;
    # the bare machine form holds the same entries; anti-vacuity: the two
    # lines hold two different maps.
    @test length(tm.line1) == 2 && length(tm.line2) == 2
    @test all(spec(e) === s for (e, s) in zip(tm.line1, tuple1)) && all(spec(e) === s for (e, s) in zip(tm.line2, tuple2))
    @test all(x === y for (x, y) in zip(tb.line1, tm.line1)) && all(x === y for (x, y) in zip(tb.line2, tm.line2))
    @test spec(tm.line1[2]) !== spec(tm.line2[2])

    # Field-by-field equality of two compiled runtime trees: numbers by
    # isequal, containers elementwise, structs and closures field by field
    # (two compiles make two closure instances of one type), locks, tasks and
    # weak references by type alone; a tree deeper than 64 levels is an error,
    # never a pass.
    function same(a, b, depth=0)
        depth > 64 && error("md3a: the runtime comparison went deeper than 64 levels")
        typeof(a) === typeof(b) || return false
        a isa Number && return isequal(a, b)
        a isa Union{Symbol,AbstractString,Nothing,Type,Module} && return a == b
        (a isa Base.AbstractLock || a isa Task || a isa WeakRef) && return true
        # The blocks container is a vector by interface; its three derived
        # fields (physics, observers, binding) are compared as well.
        a isa Octopus.StrongStrongBlocks &&
            return all(same(getfield(a, f), getfield(b, f), depth + 1) for f in 1:fieldcount(typeof(a)))
        if a isa AbstractDict
            length(a) == length(b) || return false
            return all(haskey(b, k) && same(v, b[k], depth + 1) for (k, v) in a)
        elseif a isa AbstractArray
            size(a) == size(b) || return false
            return all(same(x, y, depth + 1) for (x, y) in zip(a, b))
        elseif a isa Union{Tuple,NamedTuple}
            length(a) == length(b) || return false
            return all(same(x, y, depth + 1) for (x, y) in zip(a, b))
        elseif a isa Base.RefValue
            isassigned(a) == isassigned(b) || return false
            return !isassigned(a) || same(a[], b[], depth + 1)
        end
        isprimitivetype(typeof(a)) && return a === b
        return all(same(getfield(a, f), getfield(b, f), depth + 1) for f in 1:fieldcount(typeof(a)))
    end
    # Identically built beams: the global seed reset before each build, one
    # explicit stream id per beam.
    mkb(rng_id, charge, mc2, E0, beta) = begin
        set_global_rng!(seed=20261125, method=:philox)
        Beam(200, CPUThreadsExecutionPolicy(), Float64; beta=beta, alpha=(0.0, 0.0, 0.0),
             emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ beta, cutoff=5.0, rng_id=rng_id,
             charge=charge, mc2=mc2, E0=E0, npart=1.0e10)
    end
    beams() = (mkb(4111, -1.0, EMASS_EV, 10.0e9, (0.55, 0.056, 12.7)), mkb(4112, 1.0, PMASS_EV, 275.0e9, (0.8, 0.072, 90.9)))
    coords(b) = [collect(getproperty(b.rep, f)) for f in (:x, :px, :y, :py, :z, :pz)]
    b1t, b2t = beams()
    b1m, b2m = beams()
    # The configuration report of the machine-built task equals the
    # tuple-built one's field by field (policy, output, diagnostics, solvers,
    # each line's binding); anti-vacuity: other diagnostics report differently.
    let rt = configuration_report(tt, b1t, b2t), rm = configuration_report(tm, b1m, b2m)
        @test same(rt, rm)
        @test !same(rt, configuration_report(StrongStrongTask(lat1, lat2; machine=machine, diagnostics=StrongStrongDiagnostics(record_turn_times=true)),
                                             b1m, b2m))
    end
    # The compiled runtime blocks of both routes, bound for the beams about to
    # be tracked as execute! binds them: identical block types, equal field by
    # field; anti-vacuity: beam 1's blocks differ from beam 2's.
    let kt1 = Octopus._strong_strong_runtime_blocks(tt, 1, b1t.rep), km1 = Octopus._strong_strong_runtime_blocks(tm, 1, b1m.rep),
        kt2 = Octopus._strong_strong_runtime_blocks(tt, 2, b2t.rep), km2 = Octopus._strong_strong_runtime_blocks(tm, 2, b2m.rep)
        @test length(kt1) == length(km1) == 2 && all(typeof(x) === typeof(y) for (x, y) in zip(kt1, km1))
        @test all(typeof(x) === typeof(y) for (x, y) in zip(kt2, km2))
        @test same(kt1, km1) && same(kt2, km2)
        @test !same(kt1, kt2)
    end
    # Three turns through both routes: bitwise the same final coordinates for
    # both beams, and not the initial ones.
    execute!(tt, b1t, b2t; turns=3)
    execute!(tm, b1m, b2m; turns=3)
    @test coords(b1t) == coords(b1m) && coords(b2t) == coords(b2m)
    let (b1b, b2b) = beams()
        execute!(tb, b1b, b2b; turns=3)
        @test coords(b1b) == coords(b1t) && coords(b2b) == coords(b2t)
    end
    let (b10, b20) = beams()
        @test coords(b1t) != coords(b10) && coords(b2t) != coords(b20)
    end

    # Refusals by name: the bare machine form on one and on three lattices, an
    # unknown name; the same name twice is two beams in one ring.
    let m = msg(() -> StrongStrongTask(Machine(lat1)))
        @test startswith(m, "ArgumentError: StrongStrongTask(machine):") && occursin("Machine(\"B1\") holds 1 lattice (\"B1\")", m) &&
              occursin("StrongStrongTask(machine[:B1], machine[:B1]; machine = machine", m)   # the explicit selection (API migration stage 5)
    end
    let lat3 = Lattice(BeamLine("B3", ip, l6a)),
        m = msg(() -> StrongStrongTask(Machine("md3a_3"; lattices=(lat1, lat2, lat3))))
        @test occursin("Machine(\"md3a_3\") holds 3 lattices (\"B1\", \"B2\", \"B3\")", m) &&
              occursin("StrongStrongTask(machine[:B1], machine[:B2]; machine = machine", m)
    end
    let m = msg(() -> StrongStrongTask(machine, :B1, :B9))
        # The three-argument Machine form is refused as a form since API migration stage 7 (ruling 46), before
        # any name is looked up; an unknown name reaches `machine[:B9]`'s own refusal on the explicit form.
        @test startswith(m, "ArgumentError: StrongStrongTask(machine, :B1, :B9):") && occursin("API migration stage 7", m) &&
              occursin("\"B1\", \"B2\"", m)
        @test occursin("no lattice named \"B9\"", msg(() -> StrongStrongTask(machine[:B1], machine[:B9]; machine=machine)))
    end
    let t = StrongStrongTask(machine["B1"], machine[:B1]; machine=machine)
        @test all(spec(e) === s for (e, s) in zip(t.line1, tuple1)) && all(spec(e) === s for (e, s) in zip(t.line2, tuple1))
    end
    # The constructor's duplicate-stream check walks the lattices' LineEntry
    # lines as it walks the tuples: one LumpedRadSpec object placed in both
    # lattices warns by rng_id through the machine form as through the tuple form.
    let rad = LumpedRadSpec(; damping_turns=(1.0, 1.0, 1.0), beta=(1.0, 1.0, 1.0), alpha=(0.0, 0.0, 0.0),
                            emit=(1.0e-4, 1.0e-5, 1.0e-2) .^ 2 ./ (1.0, 1.0, 1.0), rng_id=4113),
        mrad = Machine("md3a_RAD"; lattices=(Lattice(BeamLine("R1", ip, l6a, rad)),
                                              Lattice(BeamLine("R2", ip, l6b, rad))))
        @test_logs (:warn, r"radiation placements share an rng_id") StrongStrongTask(mrad[:R1], mrad[:R2]; machine=mrad)
        @test_logs (:warn, r"radiation placements share an rng_id") StrongStrongTask((ip, l6a, rad), (ip, l6b, rad))
    end
end
# [MD3-B] Machine description stage 3, unit B: the shipped strong-strong example declared
# through two lattices and a machine.

@testset "Machine description: the shipped strong-strong example declares two lattices in a machine whose placements the task holds" begin
    # examples/strong_strong_tracking.jl declares each ring as a BeamLine of its
    # elements (the moment probe placed in-line), gives each its Lattice, saves
    # each ring's design ReferenceParticle as machine data (`data[:design_references]`,
    # API migration stage 4C), gathers both in Machine("EIC") and builds
    # the task through StrongStrongTask(machine[:ESR], machine[:HSR]; machine = machine) (design D5, D15;
    # stage 3). Included here into a fresh sandbox module at its default size
    # (200 + 200 macro-particles, 2 turns), printing to devnull.
    # The example's `execution = :auto` imports CUDA by name, a package the test
    # environment does not list (CUDA reaches the suite through Octopus), so the
    # include maps that one keyword to :threads -- the fingerprint recipe's own
    # edit -- and asserts it happened exactly once: a reworded config line fails
    # here instead of running whatever it now says. The `result_dir` of its
    # `input` block is mapped the same way, once, to a directory of this
    # testset's own, removed after:
    # the examples testset owns `result/<seed>/` and holds its listing to what
    # the example runs recorded, so a write there from another testset (in
    # another worker of the parallel gate, at the same moment) would read as
    # their leftover -- and it once made that listing pass by ordering (CI run
    # 502, 2026-11-28, the examples testset's comment).
    script = joinpath(pkgdir(Octopus), "examples", "strong_strong_tracking.jl")
    outdir = mktempdir()
    retargeted = Ref(0)
    redirected = Ref(0)
    retarget(ex) = begin
        if ex isa Expr && ex.head === :(=) && ex.args[1] in (:config, :input) && ex.args[2] isa Expr
            block = ex.args[1]
            for (i, kw) in pairs(ex.args[2].args)
                kw isa Expr && kw.head === :(=) || continue
                if block === :config && kw.args[1] === :execution &&
                   kw.args[2] isa QuoteNode && kw.args[2].value === :auto
                    ex.args[2].args[i] = Expr(:(=), :execution, QuoteNode(:threads))
                    retargeted[] += 1
                elseif block === :input && kw.args[1] === :result_dir
                    ex.args[2].args[i] = Expr(:(=), :result_dir, outdir)
                    redirected[] += 1
                end
            end
        end
        ex
    end
    m = Module(gensym(:SSMachine))
    Core.eval(m, :(const Octopus = $Octopus))
    redirect_stdout(devnull) do
        Base.include(retarget, m, script)
    end
    @test retargeted[] == 1
    @test redirected[] == 1
    # Bindings created by include are read back through eval: the testset body
    # runs in the world age it started in (Julia 1.12).
    machine = Core.eval(m, :machine)
    task = Core.eval(m, :task)
    @test startswith(Core.eval(m, :artifact_path), outdir)      # the redirect was read, not only written
    @test machine isa Machine
    @test keys(machine) == ("ESR", "HSR")
    esr, hsr = machine[:ESR], machine[:HSR]
    # The design references are the machine's saved data, each the one its ring's beam was built on
    # (a lattice carried them until API migration stage 4C).
    refs = machine.data[:design_references]
    @test refs[:ESR] isa ReferenceParticle && refs[:HSR] isa ReferenceParticle
    @test refs[:ESR] != refs[:HSR]    # the electron's and the proton's: two references, not one copied
    @test Core.eval(m, :beam_ele).reference == refs[:ESR] && Core.eval(m, :beam_pro).reference == refs[:HSR]
    # The task holds exactly the placements the two lattices' lines give (D15):
    # the same placed objects in order, as many as the former tuples held (13
    # electron-side, 12 proton-side: the electron line has the radiation
    # element), the in-line moment probes included.
    e_entries, p_entries = line_entries(esr), line_entries(hsr)
    @test length(task.line1) == length(e_entries) == 13
    @test length(task.line2) == length(p_entries) == 12
    @test all(getfield(a, :spec) === getfield(b, :spec) for (a, b) in zip(task.line1, e_entries))
    @test all(getfield(a, :spec) === getfield(b, :spec) for (a, b) in zip(task.line2, p_entries))
    @test getfield(task.line1[1], :spec) !== getfield(task.line2[1], :spec)   # anti-vacuity: the two rings' transports are distinct objects
    @test getfield(last(task.line1), :spec) isa ScheduledObserver && getfield(last(task.line2), :spec) isa ScheduledObserver
    # The collision marker is ONE object placed in both lines, as the bare
    # tuples placed it: the pairing reads one solver.
    markers1 = filter(e -> getfield(e, :spec) isa StrongStrongCollision, collect(task.line1))
    markers2 = filter(e -> getfield(e, :spec) isa StrongStrongCollision, collect(task.line2))
    @test length(markers1) == 1 && length(markers2) == 1
    @test getfield(markers1[1], :spec) === getfield(markers2[1], :spec)
    # The run went through the machine form: the artifact's luminosity channel
    # holds one row per turn of the default config, every value a collision's.
    lum = read(TaskOutput(Core.eval(m, :artifact_path)), :luminosity; name = "ip")
    @test length(lum.turn) == 2 && length(lum.value) == 2
    @test all(v -> isfinite(v) && v > 0, lum.value)
    rm(outdir; recursive=true, force=true)
end
# [MD4-A] Machine description stage 4, unit A: the TOML snapshot's core codec (write_machine,
# machine_toml, read_machine, parse_machine; elements by stored parameters, the value rules,
# lines with members, knobs by path, references, lattices, the machine; the deterministic
# emitter; the refusals).

@testset "Machine description: the snapshot round-trips a lattice and its knobs and the emitter is deterministic" begin
    # The DBA ring by hand (the stage-2 DBA testset's declarations) with one
    # independent and one dependent knob under md4a_dba, a tag and a placement
    # override on one placement, QD and a kept-whole cell (own state: an offset)
    # each placed twice.
    @knob md4a_dba.qf_k1 = 1.5
    @knob md4a_dba.qd_k1 = -md4a_dba.qf_k1 * 0.8
    ref = ReferenceParticle(; charge = 1, mc2 = PMASS_EV, E0 = 3.0e9)
    beta0, gamma0 = reference_beta_gamma(ref)
    QF = QuadrupoleSpec(; name = "QF", numeric_type = Float64, L = 0.35, k1 = @knob_expr(md4a_dba.qf_k1), nst = 4, integrator_order = 4)
    QD = QuadrupoleSpec(; name = "QD", numeric_type = Float64, L = 0.25, k1 = @knob_expr(md4a_dba.qd_k1), nst = 4, integrator_order = 4)
    D = DriftSpec(; name = "D", numeric_type = Float64, L = 0.6)
    BEND = SBendSpec(; name = "BEND", numeric_type = Float64, L = 1.0, h = 0.2, b0 = 0.2, nst = 4, integrator_order = 4)
    RF = ThinRFCavitySpec(400.0e6; name = "RF", numeric_type = Float64, strength = 0.02, gamma0)
    build(qf_L_override) = begin
        cell = BeamLine("CELL", D, BEND, D; x_offset = 1.0e-4)          # own state: kept whole
        ring = BeamLine("DBA_RING", QD, cell, BeamLine("QFT", QF; tags = (:cryostat,)), cell, QD, RF)
        ring[3].L = qf_L_override                                           # a placement override on QF
        Machine(Lattice(ring; knob_root = :md4a_dba))    # a lattice reference until API migration stage 4C (format 3)
    end
    m = build(0.36)
    entries = line_entries(m[:DBA_RING].line)
    @test entry_path(entries[3]) == "DBA_RING/QFT/QF" && entry_tags(entries[3]) == Set([:cryostat])
    @test getfield(entries[3], :overrides) == Dict(:L => 0.36)

    # The text promises its shapes: the fixed order of the tables, the element by
    # its stored (folded) parameters, the knob expression as { expr }, the knobs
    # by path with the dependent one as its expression, members with path, tags
    # and overrides, the kept-whole cell as its own line with its offset.
    text = machine_toml(m)
    for needle in ("format = 3\n\n[machine]\nname = \"DBA_RING\"\nknob_roots = []\nlattices = [\"DBA_RING\"]\n",
                   "[knobs.md4a_dba]\nqd_k1 = { expr = \"(-md4a_dba.qf_k1) * 0.8\" }\nqf_k1 = 1.5\n",
                   "[lattices.DBA_RING]\neltype = \"Float64\"\nknob_roots = [\"md4a_dba\"]\nline = \"DBA_RING\"\n",
                   "[lattices.DBA_RING.elements.QF]\nkind = \"quadrupole\"\nL = 0.35\nintegrator_order = 4\nkn = [0.0, { expr = \"md4a_dba.qf_k1\" }]\nname = \"QF\"\nnst = 4\nnumeric_type = \"Float64\"\n",
                   "  { ref = \"QF\", path = \"DBA_RING/QFT/QF\", tags = [\"cryostat\"], overrides = { L = 0.36 } },\n",
                   "  { ref = \"CELL\", path = \"DBA_RING/CELL\" },\n", "  { ref = \"CELL\", path = \"DBA_RING/CELL[2]\" },\n",
                   "[lattices.DBA_RING.lines.CELL]\nmembers = [\n  { ref = \"D\", path = \"CELL/D\" },\n  { ref = \"BEND\", path = \"CELL/BEND\" },\n  { ref = \"D\", path = \"CELL/D[2]\" },\n]\nx_offset = 0.0001\n",
                   "tracking_method = { type = \"Symplectic6DMap\" }\n")
        @test occursin(needle, text)
    end
    @test !occursin("phase_noise", text) && !occursin("strength_noise", text)
    # Elements in first-placement order, each distinct object once.
    at(header) = first(findfirst(header, text))
    @test at("[lattices.DBA_RING.elements.QD]") < at("[lattices.DBA_RING.elements.D]") < at("[lattices.DBA_RING.elements.BEND]") <
          at("[lattices.DBA_RING.elements.QF]") < at("[lattices.DBA_RING.elements.RF]") < at("[lattices.DBA_RING.lines.DBA_RING]") <
          at("[lattices.DBA_RING.lines.CELL]")
    @test count("kind = \"quadrupole\"", text) == 2 && count("kind = \"drift\"", text) == 1
    @test !occursin("[lattices.DBA_RING.hooks]", text) && !occursin("[lattices.DBA_RING.markers]", text)

    # Deterministic: two renderings and two writes are byte-identical; the text
    # moves with the machine (anti-vacuity).
    @test machine_toml(m) == text
    @test machine_toml(build(0.37)) != text && occursin("overrides = { L = 0.37 }", machine_toml(build(0.37)))
    dir = mktempdir()
    path = joinpath(dir, "dba.toml")
    @test write_machine(path, m) === path
    @test read(path, String) == text
    @test write_machine(joinpath(dir, "dba2.toml"), m[:DBA_RING]) == joinpath(dir, "dba2.toml")   # a Lattice: the implicit machine
    @test read(joinpath(dir, "dba2.toml"), String) == text
    @test !isfile(joinpath(dir, "dba.tables.h5"))                       # no bulk table, no sidecar

    # Read back in the same process: the knobs exist with the same definitions
    # (reported as existing, none declared), the machine and lattice are equal,
    # the lines structurally equal, the shared objects are shared again, the
    # paths verbatim, and the reloaded machine renders byte-identically.
    m2, rc = read_machine(path; receipt = true)
    @test rc.format == 3 && rc.declared == Symbol[] && rc.tables == String[] && rc.lattices == ["DBA_RING"]
    @test rc.existing == [Symbol("md4a_dba.qd_k1"), Symbol("md4a_dba.qf_k1")]
    @test m2 == m && m2[:DBA_RING] == m[:DBA_RING] && m2 !== m
    @test Octopus._lattice_structurally_equal(m2[:DBA_RING].line, m[:DBA_RING].line)
    @test m2 != build(0.37)
    e2 = line_entries(m2[:DBA_RING].line)
    @test [entry_path(e) for e in e2] == [entry_path(e) for e in entries]
    @test [getfield(e, :path) for e in e2] == [getfield(e, :path) for e in entries]
    @test getfield(e2[2], :spec) === getfield(e2[4], :spec) && getfield(e2[1], :spec) === getfield(e2[5], :spec)
    @test getfield(e2[2], :spec) !== getfield(entries[2], :spec)
    @test entry_tags(e2[3]) == Set([:cryostat]) && getfield(e2[3], :overrides) == Dict(:L => 0.36)
    @test getparam(getfield(e2[3], :spec), :kn)[2] == @knob_expr(md4a_dba.qf_k1)
    @test knob_value(getparam(getfield(e2[1], :spec), :kn)[2]) == knob_value("md4a_dba.qd_k1") == -1.5 * 0.8
    @test getparam(getfield(e2[2], :spec), :x_offset) == 1.0e-4 && line_name(getfield(e2[2], :spec)) == "CELL"
    @test machine_toml(m2) == text
    @test read_machine(path) == m

    # The fresh-declaration path: the same text under an undeclared root
    # declares the independent knob and the dependent one (as its expression,
    # not its number), with equal values; a second parse finds them existing.
    text2 = replace(text, "md4a_dba" => "md4a_dba2")
    @test !haskey(Octopus._KNOB_TABLE, Symbol("md4a_dba2.qf_k1"))
    m3, rc3 = parse_machine(text2; receipt = true)
    @test rc3.declared == [Symbol("md4a_dba2.qd_k1"), Symbol("md4a_dba2.qf_k1")] && rc3.existing == Symbol[]
    @test knob_value("md4a_dba2.qf_k1") == knob_value("md4a_dba.qf_k1") == 1.5
    @test knob_value("md4a_dba2.qd_k1") == knob_value("md4a_dba.qd_k1") == -1.5 * 0.8
    @test knob_dependencies("md4a_dba2.qd_k1") == [Symbol("md4a_dba2.qf_k1")]
    @test knob_dependencies("md4a_dba2.qf_k1") == Symbol[]
    @test m3[:DBA_RING].knob_roots == (:md4a_dba2,) && string(getparam(getfield(line_entries(m3[:DBA_RING].line)[3], :spec), :kn)[2]) == "md4a_dba2.qf_k1"
    @test machine_toml(m3) == text2
    rc4 = parse_machine(text2; receipt = true)[2]
    @test rc4.declared == Symbol[] && rc4.existing == [Symbol("md4a_dba2.qd_k1"), Symbol("md4a_dba2.qf_k1")]
    # The dependent knob follows its input after the reload (a live knob, not a number).
    set_knob!("md4a_dba2.qf_k1", 2.0)
    @test knob_value("md4a_dba2.qd_k1") == -2.0 * 0.8 && knob_value("md4a_dba.qd_k1") == -1.5 * 0.8
end
@testset "Machine description: every registered element kind round-trips through the snapshot or is refused by name" begin
    # Derived from the registry: each kind's `example`, placed alone in a lattice
    # of its numeric type, written and parsed back. Three outcomes, each pinned:
    # the round trip holds (== on the lattice, structural equality of the lines,
    # a second rendering byte-identical); the kind's example holds a function
    # and the writer refuses naming the parameter path (none today: the stated
    # list is empty, and a kind that starts holding one fails here by name);
    # the example holds an object no snapshot rule is registered for (the
    # strong beams' virtual drift, unit B's registration) and the writer
    # refuses naming the path -- a kind may leave this list as rules land, never
    # join it. A kind without an example is listed, not silently passed.
    holds(v, T) = v isa T || (v isa Octopus.ElementSpec && any(x -> holds(x, T), values(Octopus.params(v)))) ||
                  (v isa Union{Tuple,AbstractArray} && any(x -> holds(x, T), v))
    msg(f) = try; f(); nothing; catch err; sprint(showerror, err); end
    refused_by_function = Symbol[]
    deferred = Symbol[]
    without_example = Symbol[]
    round_tripped = Symbol[]
    kernels = Symbol[]
    dir = mktempdir()
    for k in sort(collect(keys(Octopus.ELEMENT_META_BY_KIND)); by = string)
        k === :line && continue
        ex = Octopus.ELEMENT_META_BY_KIND[k].example
        ex === nothing && (push!(without_example, k); continue)
        # A stored kernel (`ElementMeta.stored_kernel_of`, the API cleanup's ruling of 2026-12-05) is no line
        # element: refused by name in a line, it round-trips inside its owner's example, which holds one.
        owner = Octopus.ELEMENT_META_BY_KIND[k].stored_kernel_of
        if owner !== nothing
            push!(kernels, k)
            @test occursin("is not a line element", something(msg(() -> BeamLine("K", ex)), ""))
            @test holds(Octopus.ELEMENT_META_BY_KIND[owner].example, ElementSpec{k})
            continue
        end
        lat = Lattice(BeamLine("K", ex); eltype = Octopus.numeric_type(ex))
        m = Machine(lat)
        err = msg(() -> machine_toml(m))
        if holds(ex, Function)
            push!(refused_by_function, k)
            @test err !== nothing && occursin("function-valued", err) && occursin("lattices.K.elements.", err)
        elseif err !== nothing && occursin("no snapshot rule is registered", err)
            push!(deferred, k)
            @test occursin("lattices.K.elements.", err)
        else
            @test err === nothing || error(err)                            # shown red with the message when refused
            err === nothing || continue
            text = machine_toml(m)
            m2 = parse_machine(text)
            @test m2[:K] == lat
            @test Octopus._lattice_structurally_equal(m2[:K].line, lat.line)
            @test Octopus.kind(getfield(line_entries(m2[:K].line)[1], :spec)) === k
            @test machine_toml(m2) == text
            p1, p2 = joinpath(dir, "$(k)_1.toml"), joinpath(dir, "$(k)_2.toml")
            write_machine(p1, m); write_machine(p2, m)
            @test read(p1, String) == read(p2, String) == text
            @test read_machine(p1) == m
            push!(round_tripped, k)
        end
    end
    isempty(without_example) || println("kinds without an example, not round-tripped: ", join(without_example, ", "))
    @test refused_by_function == Symbol[]
    @test issubset(deferred, [:gaussian_strong_beam])
    @test length(round_tripped) + length(deferred) + length(refused_by_function) + length(without_example) +
          length(kernels) + 1 == length(Octopus.ELEMENT_META_BY_KIND)
    @test length(round_tripped) >= 29
    # Anti-vacuity: the comparison reads the parameters, so a changed example
    # is not equal to the reloaded original.
    let ex = Octopus.ELEMENT_META_BY_KIND[:drift].example
        lat = Lattice(BeamLine("K", ex))
        m2 = parse_machine(machine_toml(Machine(lat)))
        @test m2[:K] == lat
        @test m2[:K] != Lattice(BeamLine("K", DriftSpec(; L = getparam(ex, :L) + 0.1)))
    end
    # The function-valued classes refuse at write naming the parameter path: a
    # TuneFunction (alone and inside a NamedTuple) and an aperture callback.
    let ex = Octopus.ELEMENT_META_BY_KIND[:linear6d].example
        tunes = Octopus.ElementSpec{:linear6d}(merge(copy(Octopus.params(ex)),
                    Dict{Symbol,Any}(:name => "LM", :particle_tunes => TuneFunction((args...) -> 0.2; planes = (:nux,)))))
        e = msg(() -> machine_toml(Machine(Lattice(BeamLine("K", tunes)))))
        @test e !== nothing && occursin("at lattices.K.elements.LM.particle_tunes", e) && occursin("function-valued", e) && occursin("TuneFunction", e)
        nt = Octopus.ElementSpec{:linear6d}(merge(copy(Octopus.params(ex)),
                    Dict{Symbol,Any}(:name => "LM", :particle_tunes => (nux = TuneFunction((args...) -> 0.2),))))
        e2 = msg(() -> machine_toml(Machine(Lattice(BeamLine("K", nt)))))
        @test e2 !== nothing && occursin("at lattices.K.elements.LM.particle_tunes", e2) && occursin("function-valued", e2)
    end
    let ap = ApertureSpec(alive = (x, px, y, py, z, pz) -> abs(z) < 0.1, name = "Z")
        e = msg(() -> machine_toml(Machine(Lattice(BeamLine("K", ap)))))
        @test e !== nothing && occursin("at lattices.K.elements.Z.alive", e) && occursin("function-valued", e)
    end
end
@testset "Machine description: every knob operator round-trips through the snapshot" begin
    # Derived from the whitelist `_KNOB_OPERATORS`: for every operator, an
    # expression of its minimal arity and (where it takes two) of two arguments
    # over the md4a_ops knobs, stored in a drift's L through the flexible form,
    # written and parsed back; the rebuilt tree is == the original and
    # evaluates to the same number. The named constants ride along as literals
    # (pi folds to its value in the tree; NaN and Inf print as their names). A
    # tripwire pins that every whitelisted operator appeared.
    @knob md4a_ops.a = 0.3
    @knob md4a_ops.b = 0.7
    A = KnobRef(Symbol("md4a_ops.a"))
    B = KnobRef(Symbol("md4a_ops.b"))
    seen = Set{Symbol}()
    round_trip(e) = begin
        lat = Lattice(BeamLine("OPS", DriftSpec(; name = "D", L = e)); knob_root = :md4a_ops)
        text = machine_toml(Machine(lat))
        m2 = parse_machine(text)
        e2 = getparam(getfield(line_entries(m2[:OPS].line)[1], :spec), :L)
        @test occursin("L = { expr = $(repr(string(e))) }", text)
        @test e2 == e
        @test isequal(knob_value(e2), knob_value(e))
        @test machine_toml(m2) == text
        e2
    end
    for (op, (_, arity)) in sort(collect(Octopus._KNOB_OPERATORS); by = p -> string(p[1]))
        for n in unique((first(arity), min(2, last(arity))))
            args = n == 1 ? Octopus.AbstractKnobExpression[A] : Octopus.AbstractKnobExpression[A, B]
            e2 = round_trip(KnobCall(op, args))
            @test e2 isa KnobCall && e2.op === op && length(e2.args) == n
            push!(seen, op)
        end
    end
    @test seen == Set(keys(Octopus._KNOB_OPERATORS))
    # Nested same-precedence calls keep their parentheses, literals and the
    # named constants survive, and a unary minus on a literal reads back.
    nested = KnobCall(:*, Octopus.AbstractKnobExpression[KnobCall(:+, Octopus.AbstractKnobExpression[A, KnobConst(1.5)]),
                                                         KnobCall(:-, Octopus.AbstractKnobExpression[B, KnobConst(-2.0)])])
    @test string(round_trip(nested)) == "(md4a_ops.a + 1.5) * (md4a_ops.b - (-2.0))"
    @test round_trip(@knob_expr(md4a_ops.a * pi + Inf)) == @knob_expr(md4a_ops.a * pi + Inf)
    @test round_trip(KnobCall(:^, Octopus.AbstractKnobExpression[KnobCall(:^, Octopus.AbstractKnobExpression[A, B]), KnobConst(2.0)])) ==
          KnobCall(:^, Octopus.AbstractKnobExpression[KnobCall(:^, Octopus.AbstractKnobExpression[A, B]), KnobConst(2.0)])
    # Anti-vacuity: a different tree is not equal, and the text differs.
    @test round_trip(KnobCall(:+, Octopus.AbstractKnobExpression[A, B])) != KnobCall(:+, Octopus.AbstractKnobExpression[B, A])
    @test machine_toml(Machine(Lattice(BeamLine("OPS", DriftSpec(; name = "D", L = KnobCall(:+, Octopus.AbstractKnobExpression[A, B]))); knob_root = :md4a_ops))) !=
          machine_toml(Machine(Lattice(BeamLine("OPS", DriftSpec(; name = "D", L = KnobCall(:+, Octopus.AbstractKnobExpression[B, A]))); knob_root = :md4a_ops)))
end
@testset "Machine description: the snapshot reader refuses by name" begin
    # Each refusal of the format, caught and checked for what it must name: the
    # table or key, the offending value and, where the format promises one, the
    # list of what would have been accepted.
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    base = machine_toml(Machine(Lattice(BeamLine("K", DriftSpec(; name = "D", L = 0.5)))))
    @test occursin("[lattices.K.elements.D]\nkind = \"drift\"\nL = 0.5\nname = \"D\"\n", base)   # the text the variants edit
    edit(from, to) = (@test occursin(from, base); replace(base, from => to))
    # Not TOML; an unknown format; a missing [machine]; an unknown top-level key.
    @test occursin("not valid TOML", msg(() -> parse_machine("format = \n")))
    # The writer writes format 3 (API migration stage 4C); formats 1 and 2 without a lattice reference read as before.
    @test parse_machine(edit("format = 3", "format = 2")) == parse_machine(base) == parse_machine(edit("format = 3", "format = 1"))
    let m = msg(() -> parse_machine(edit("format = 3", "format = 99")))
        @test occursin("unknown snapshot format 99", m) && occursin("format = 1, 2 or 3", m)
    end
    @test occursin("no `format`", msg(() -> parse_machine(edit("format = 3\n", ""))))
    @test occursin("no [machine] table", msg(() -> parse_machine(edit("[machine]\nname = \"K\"\nknob_roots = []\nlattices = [\"K\"]\n", ""))))
    @test occursin("unknown top-level key \"extra\"", msg(() -> parse_machine(base * "\n[extra]\nx = 1\n")))
    @test occursin("[machine].lattices names \"Q\" but there is no [lattices.Q] table", msg(() -> parse_machine(edit("lattices = [\"K\"]", "lattices = [\"K\", \"Q\"]"))))
    @test occursin("the lattice table \"Q\" is not listed in [machine].lattices", msg(() -> parse_machine(base * "\n[lattices.Q]\neltype = \"Float64\"\nline = \"Q\"\n")))
    # An unknown kind names the registry; an unknown key names the kind's keys.
    let m = msg(() -> parse_machine(edit("kind = \"drift\"", "kind = \"driftx\"")))
        @test occursin("at lattices.K.elements.D", m) && occursin("unknown element kind \"driftx\"", m)
        for k in keys(Octopus.ELEMENT_META_BY_KIND)
            k === :line || @test occursin(string(k), m)
        end
    end
    let m = msg(() -> parse_machine(edit("L = 0.5\n", "L = 0.5\nLx = 0.5\n")))
        @test occursin("at lattices.K.elements.D.Lx", m) && occursin("unknown key \"Lx\" for the kind \"drift\"", m)
        @test occursin("L, b0, bend_fringe", m) && occursin("x_offset", m) && occursin("numeric_type", m)
    end
    # A bare string where a number belongs (L: the example's evidence; x_offset:
    # the default's); an undefined knob reference, in an element and in [knobs].
    let m = msg(() -> parse_machine(edit("L = 0.5\n", "L = \"0.5\"\n")))
        @test occursin("at lattices.K.elements.D.L", m) && occursin("bare string \"0.5\" where the kind declares Real", m)   # the declared-type wording (R8d, 2026-11-26)
    end
    @test occursin("at lattices.K.elements.D.x_offset: a bare string", msg(() -> parse_machine(edit("L = 0.5\n", "L = 0.5\nx_offset = \"1e-3\"\n"))))
    @test getparam(getfield(line_entries(parse_machine(edit("L = 0.5\n", "L = 0.5\nmisalign_convention = \"madx\"\n"))[:K].line)[1], :spec),
                   :misalign_convention) === :madx                                                    # a Symbol key takes a bare string
    let m = msg(() -> parse_machine(edit("L = 0.5\n", "L = { expr = \"md4a_undef.q * 2.0\" }\n")))
        @test occursin("at lattices.K.elements.D.L", m) && occursin("unknown knob md4a_undef.q", m)
    end
    knobs(block) = replace(base, "[lattices.K]\n" => block * "\n[lattices.K]\n")
    let m = msg(() -> parse_machine(knobs("[knobs.md4a_undef]\ny = { expr = \"md4a_undef.x * 2.0\" }\n")))
        @test occursin("at knobs.md4a_undef.y", m) && occursin("references the knob md4a_undef.x, which the file does not define", m)
    end
    # A conflicting knob: the same path with a different value, expression or type.
    first_text = knobs("[knobs.md4a_cf]\nx = 1.0\ny = { expr = \"md4a_cf.x * 2.0\" }\nz = { type = \"Int\", value = 3 }\nu = { type = \"Float32\", unset = true }\n")
    rc = parse_machine(first_text; receipt = true)[2]
    @test rc.declared == [Symbol("md4a_cf.u"), Symbol("md4a_cf.x"), Symbol("md4a_cf.y"), Symbol("md4a_cf.z")] && rc.existing == Symbol[]
    @test knob_value("md4a_cf.y") == 2.0 && knob_value("md4a_cf.z") === 3 && list_knobs("md4a_cf") == rc.declared
    @test parse_machine(first_text; receipt = true)[2].existing == rc.declared
    for (from, to, what) in (("x = 1.0", "x = 1.5", "md4a_cf.x"), ("md4a_cf.x * 2.0", "md4a_cf.x * 3.0", "md4a_cf.y"),
                             ("type = \"Int\", value = 3", "value = 3", "md4a_cf.z"), ("type = \"Float32\", unset = true", "type = \"Float64\", unset = true", "md4a_cf.u"),
                             ("x = 1.0", "x = { expr = \"md4a_cf.z * 1.0\" }", "md4a_cf.x"))
        m = msg(() -> parse_machine(replace(first_text, from => to)))
        @test occursin("at knobs.$(what)", m) && occursin("already exists in this process with a different definition", m)
        @test knob_value("md4a_cf.x") == 1.0                              # nothing was rewired
    end
    @test occursin("dependency cycle", msg(() -> parse_machine(knobs("[knobs.md4a_cy]\na = { expr = \"md4a_cy.b * 2.0\" }\nb = { expr = \"md4a_cy.a * 2.0\" }\n"))))
    @test !haskey(Octopus._KNOB_TABLE, Symbol("md4a_cy.a"))              # refused before anything was installed
    @test occursin("unknown type name \"Int32\"", msg(() -> parse_machine(knobs("[knobs.md4a_ty]\nn = { type = \"Int32\", value = 3 }\n"))))
    # A member ref naming nothing; a { type = "..." } of a name nothing registered.
    let m = msg(() -> parse_machine(edit("ref = \"D\"", "ref = \"Dx\"")))
        @test occursin("at lattices.K.lines.K.members[1]", m) && occursin("ref \"Dx\" names no element, hook, marker or line", m) && occursin("its ids are D", m)
    end
    let m = msg(() -> parse_machine(edit("[lattices.K.lines.K]", "[lattices.K.hooks.H]\ntype = \"NoSuchObject\"\n\n[lattices.K.lines.K]")))
        @test occursin("at lattices.K.hooks.H", m) && occursin("unknown object type \"NoSuchObject\"", m) && occursin("Symplectic6DMap", m)
    end
    @test occursin("unknown key \"x\" for the object type Symplectic6DMap", msg(() -> parse_machine(edit("L = 0.5\n", "L = 0.5\ntracking_method = { type = \"Symplectic6DMap\", x = 1 }\n"))))
    @test occursin("unknown enum type \"Nope\"", msg(() -> parse_machine(edit("L = 0.5\n", "L = 0.5\nmisalign_convention = { enum = \"Nope\", value = \"a\" }\n"))))
    @test occursin("the top-level line \"Q\" is not one of the lattice's lines", msg(() -> parse_machine(edit("line = \"K\"", "line = \"Q\""))))
    # The bulk-table seam: no tables, an absent digest, an altered table; and
    # read_machine without the sidecar the text references.
    ctx0 = Octopus._TomlContext(; tables = nothing)
    @test occursin("no tables were given", msg(() -> Octopus._toml_table(ctx0, "ab")))
    tables = Dict{String,Any}()
    ctx = Octopus._TomlContext(; tables)
    digest = Octopus._toml_store_table!(ctx, [1.0, 2.0, 3.0])
    @test digest == bytes2hex(Octopus.sha256(reinterpret(UInt8, [1.0, 2.0, 3.0]))) && tables[digest] == [1.0, 2.0, 3.0]
    @test Octopus._toml_table(ctx, digest) == [1.0, 2.0, 3.0]
    @test occursin("that the tables given do not hold", msg(() -> Octopus._toml_table(ctx, "0"^64)))
    tables[digest][2] = 9.0
    let m = msg(() -> Octopus._toml_table(ctx, digest))
        @test occursin("hashes to", m) && occursin("altered", m) && occursin(digest, m)
    end
    let dir = mktempdir(), path = joinpath(dir, "t.toml")
        write(path, edit("[lattices.K.lines.K]", "[lattices.K.hooks.H]\ntype = \"TurnTable\"\nsha256 = \"$(digest)\"\n\n[lattices.K.lines.K]"))
        m = msg(() -> read_machine(path))
        @test occursin("references 1 bulk table(s)", m) && occursin(digest, m) && occursin("t.tables.h5", m) && occursin("does not exist", m)
    end
    # At write: a function-valued parameter, by its path.
    let m = msg(() -> machine_toml(Machine(Lattice(BeamLine("K", ApertureSpec(alive = (x, px, y, py, z, pz) -> abs(z) < 0.1, name = "Z"))))))
        @test occursin("at lattices.K.elements.Z.alive", m) && occursin("function-valued", m)
    end
end
# [MD4-B] Machine description stage 4, unit B: the objects beside the elements (hooks, markers,
# solvers, schedules, turn rules and the tables sidecar) through the codec, and the
# registry-derived tripwire over every object type.

@testset "Machine description: every hook, marker, solver, schedule and rule type round-trips through the snapshot or is refused by name" begin
    O = Octopus
    same(a, b) = O._lattice_structurally_equal(a, b)
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    # The tripwire, DERIVED: every concrete type under the four roots the
    # registry knows, plus every Octopus type the four solver schemas'
    # option types reference (abstract ones by their concrete subtypes) and
    # the one element type `backend_configurations` accepts (the PIC
    # constructor's own check), is registered in _TOML_OBJECT_TYPES or on the
    # refusal list, never both and never neither.
    roots = (O.AbstractBeamObserver, O.AbstractSchedule, O.AbstractBeamAction, O.AbstractPoissonSolver)
    types = Any[]
    for root in roots
        append!(types, O._concrete_octopus_subtypes(root))
    end
    for S in O._concrete_octopus_subtypes(O.AbstractPoissonSolver), (_, meta) in pairs(solver_option_schema(S)),
        M in Base.uniontypes(meta.option_type)
        (M isa DataType || M isa UnionAll) || continue
        if isabstracttype(M) && parentmodule(M) === O
            append!(types, O._concrete_octopus_subtypes(M))
        elseif M isa DataType && isstructtype(M) && parentmodule(M) === O
            push!(types, M)
        end
    end
    push!(types, CUDAPICLaunchConfig)
    roster = unique!([string(nameof(T)) for T in types])
    registered = Set(keys(O._TOML_OBJECT_TYPES))
    refused = Set(string(nameof(T)) for T in O._toml_refused_object_types())
    @test "PICPoissonSolver" in roster && "UnsafeVirtualDrift" in roster
    @test isempty(intersect(registered, refused))
    @test isempty([n for n in roster if !(n in registered) && !(n in refused)])
    @test refused == Set(["PredicateSchedule"])
    @test issubset(refused, roster)

    # One instance per registered type with NON-default options, encoded in a
    # context and decoded through the dispatch: equal by the structural walk
    # Machine's == uses, and by the reports where they compare.
    ctx = O._TomlContext()
    rt(x) = O._toml_decode_object(O._toml_encode_object(x, ctx), ctx)
    rng_a, rng_b, rng_c = 0x4d444201, 0x4d444202, 0x4d444203
    sl = LongitudinalSlicing(; nslices=3, method=:specified, positions=[-0.4, 0.6], center_position=:midpoint, resolution=50)
    launch = CUDAPICLaunchConfig(; kick_threads=128, luminosity_threads=64)
    pic = PICPoissonSolver(; grid=(32, 48), slicing=sl, slicing1=LongitudinalSlicing(nslices=2),
                           luminosity_schedule=EveryNSteps(step=10), backend_configurations=(launch,),
                           luminosity_grid=(16, 16), min_transverse_extent=(1e-6, 2e-6), deposit_method=:TSC)
    gauss = GaussianPoissonSolver(; field_evaluator=:quadrature, virtual_drift=ChromaticDrift(), luminosity_schedule=AtTurns([1, 2]),
                                  include_sigma_xy=true, kbb1=0.5, slicing=sl, batch_mode=:sequential)
    spectral = SpectralPoissonSolver(; grid=(16, 24), domain_factor=8.0, method=:grid_free, slicing2=sl)
    gpic = GaussianPICPoissonSolver(; field_evaluator=:quadrature, grid=(16, 16), margin_sigma=4.0, deposit_method=:TSC, coupling_tol=0.5, slicing=sl)
    instances = Any[
        AlwaysSchedule(), EveryNSteps(start=3, stop=20, step=5), AtTurns(Set([1, 4, 9])),
        MomentObserver(; name="md4b_moments", orders=(1,), extra=(Moment(; z=2), Moment(; x=1, px=1))),
        CoordinateSnapshotObserver(; name="md4b_snapshot", npart=50),
        BPMObserver("md4b_bpm"; x_offset=1e-3, tilt=0.01, x_noise=1e-6, rng_id=rng_a, artifact=true),
        sl, launch,
        HirataParaxialDrift(), ChromaticDrift(), ExactHamiltonianDrift(),
        UnsafeVirtualDrift(:chromatic_frozen_energy), O._ChromaticFrozenEnergyDrift(), O._ParaxialFrozenLongitudinalDrift(),
        pic, gauss, spectral, gpic,
        StrongStrongCollision(:md4b_ip; poisson_solver=pic), StrongStrongCollision(:md4b_bare),
        ScheduledObserver(MomentObserver(; name="md4b_hooked"), EveryNSteps(step=3)),
    ]
    covered = Set(string(nameof(typeof(x))) for x in instances)
    # The sole remaining action carries a function. Both the bare
    # action and its scheduled wrapper exercise that refusal below.
    @test isempty(setdiff(intersect(registered, Set(roster)), covered))
    @test issubset(Set(["ScheduledObserver", "ScheduledAction", "StrongStrongCollision"]), registered)
    @test "ScheduledObserver" in covered && "StrongStrongCollision" in covered
    @test !("ReferenceRamp" in registered)
    retired = Dict{String,Any}("type" => "ReferenceRamp", "start_turn" => 0)
    @test occursin("reference_program", msg(() -> O._toml_decode_object(retired, ctx)))
    @test occursin("reference_program", msg(() -> O._toml_decode_object(
        Dict("type" => "ScheduledAction", "action" => retired, "schedule" => Dict("type" => "AlwaysSchedule")), ctx)))
    for x in instances
        tbl = O._toml_encode_object(x, ctx)
        @test tbl["type"] == string(nameof(typeof(x)))
        y = rt(x)
        @test typeof(y) === typeof(x) && same(y, x)
    end
    @test same(configuration_report(rt(instances[2])), configuration_report(instances[2]))
    @test same(configuration_report(rt(instances[4])), configuration_report(instances[4]))
    @test rt(instances[4]).moments == instances[4].moments && length(instances[4].moments) == 8
    # The constructor route the reader uses: `moments` given alone is
    # canonicalised (sorted, unique); combined with a selection keyword it is
    # refused by name.
    @test MomentObserver(; name="md4b_route", moments=("m000020", "m100000", "m100000")).moments == (Moment(; x=1), Moment(; z=2))
    @test occursin("give it alone", msg(() -> MomentObserver(; name="md4b_route", moments=("m100000",), orders=1)))
    @test solver_configuration(rt(pic)) == solver_configuration(pic)
    @test solver_configuration(rt(spectral)) == solver_configuration(spectral)
    @test solver_configuration(rt(gpic)) == solver_configuration(gpic)
    @test rt(pic).requested_slicing1 == LongitudinalSlicing(nslices=2) && rt(pic).requested_slicing2 === nothing
    @test rt(gauss).virtual_drift === ChromaticDrift() && rt(gauss).luminosity_schedule.turns == Set([1, 2])
    @test rt(instances[6]).rng_id == rng_a && rt(instances[6]).artifact
    # Anti-vacuity: the walk tells options apart, and the reports do too.
    @test !same(rt(EveryNSteps(step=5)), EveryNSteps(step=6))
    @test !same(rt(pic), PICPoissonSolver(; grid=(32, 48), slicing=sl))
    @test !same(rt(sl), LongitudinalSlicing(; nslices=3, method=:specified, positions=[-0.4, 0.5]))
    @test !same(configuration_report(rt(instances[4])), configuration_report(MomentObserver(; name="md4b_moments")))

    # Turn values have their own expression grammar. Compare its examples
    # with the full tree of source types, including refused generators and functions.
    table = TurnValue([0.1, -0.2, 0.3, -0.4, 0.5, -0.6, 0.7]; name="md4b_table")
    white = WhiteNoise(1f-3; rng_id=rng_b, lane=8, name="transverse")
    correlated = CorrelatedNoise([1.0 0.2; 0.2 0.5]; rng_id=rng_c, lanes=(3, 6))
    sources = (TURN, TurnProgram([1,2,3]), table, delay(table, 5), white,
               PinkNoise(1.0e-3; rng_id=rng_c, lane=4, octaves=8), correlated[2])
    generators = (TurnValue(((i,-i) for i in 1:3); name="joint orbit", nominal=(0,0))[2],
                  RandomWalk(0.001; rng_id=rng_c, name="walk"),
                  OrnsteinUhlenbeck(0.02, 3; rng_id=rng_c, name="drift"))
    refused_sources = (TurnValue(identity; name="pulse", nominal=0), generators...,
                       SpectralNoise(1.0e-5, (1.0e-3, 1.0e-1), :pink; rng_id=rng_c, turns=2^16))
    @test Set(nameof(typeof(v.source)) for v in (sources..., refused_sources...)) ==
          Set(nameof(T) for T in O._concrete_octopus_subtypes(O._TurnInput))
    encoded(v, c=ctx) = O.TOML.parse(sprint(O._toml_emit, O._TomlBlock("expr" => O._toml_expression(v,c))))["expr"]
    for c in (ctx, O._TomlContext(numeric_type=Float32)), v in sources
        back = O._toml_decode_knob_expression(encoded(v, c), c)
        @test back == v
        @test turn_value(back, 2) === turn_value(v, 2)
    end
    ttbl = encoded(table)
    @test ttbl["name"] == "md4b_table" && haskey(ctx.tables, ttbl["sha256"])
    @test ctx.tables[ttbl["sha256"]] == vec(table.source.values)
    @test occursin(ttbl["sha256"], msg(() -> O._toml_decode_knob_expression(ttbl, O._TomlContext(Float64, nothing, String[]))))
    @test occursin("TurnValue", msg(() -> O._toml_decode_object(Dict("type"=>"TurnTable"), ctx)))
    @test occursin("pulse", msg(() -> O._toml_expression(first(refused_sources), ctx)))
    @test occursin("SpectralNoise", msg(() -> O._toml_expression(last(refused_sources), ctx)))
    for v in generators, node in (v, 1 + delay(v, 2))
        err = msg(() -> O._toml_expression(node, ctx))
        @test occursin(v.source.name, err) && occursin("TurnValue table", err)
    end
    # Refused by name: function holders, an unknown key, a value of the
    # wrong class and an option the constructor refuses.
    @test occursin("PredicateSchedule", msg(() -> O._toml_encode_object(PredicateSchedule(c -> true), ctx)))
    @test occursin("_CountingTurnAction", msg(() -> O._toml_encode_object(_CountingTurnAction(), ctx)))
    @test occursin("_CountingTurnAction", msg(() -> O._toml_encode_object(
        ScheduledAction(_CountingTurnAction(), AlwaysSchedule()), ctx)))
    let bad = O._toml_encode_object(EveryNSteps(step=2), ctx)
        bad["foo"] = 1
        @test occursin("start, stop, step", msg(() -> O._toml_decode_object(bad, ctx)))
    end
    @test occursin("Int64", msg(() -> O._toml_decode_object(Dict{String,Any}("type" => "EveryNSteps", "step" => 2.5), ctx)))
    @test occursin("step must be positive", msg(() -> O._toml_decode_object(Dict{String,Any}("type" => "EveryNSteps", "step" => 0), ctx)))
    @test occursin("not a AbstractBeamObserver", msg(() -> O._toml_decode_object(
        Dict{String,Any}("type" => "ScheduledObserver", "observer" => Dict{String,Any}("type" => "AlwaysSchedule"),
                         "schedule" => Dict{String,Any}("type" => "AlwaysSchedule")), ctx)))
    @test O._toml_encode_object(PICPoissonSolver{Float32}(), ctx)["numeric_type"] == "Float32"
    @test occursin("Float64", msg(() -> O._toml_encode_object(PICPoissonSolver{Float64}(),
                                                              O._TomlContext(numeric_type=Float32))))
end
@testset "Machine description: the strong-strong example's machine round-trips and the reloaded task compiles the tuple spelling's runtime" begin
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    # The two rings of examples/strong_strong_tracking.jl at small size: the
    # example's shapes (Linear6D transports from LinearOptics points, the
    # three-harmonic crab cavities, the Lorentz boost pair, one shared PIC
    # collision marker with normal-quantile slicing, in-line moment probes,
    # the electron ring's chromaticity kick and radiation), a 32x32 grid and
    # three slices; the electron ring's first crab cavity carries a seven-turn
    # phase table, the bulk data the sidecar holds.
    half_angle = 12.5e-3
    crab_kick(beta_cc, beta_star) = tan(half_angle) / sqrt(beta_cc * beta_star)
    ele = (charge=-1.0, mass=EMASS_EV, energy=10.0e9, n_particle=1.7203e11, cutoff=5.0,
           sigma=(106.0e-6, 9.5e-6, 0.7e-2), beta=(0.55, 0.056, 0.7e-2 / 5.5e-4), alpha=(0.0, 0.0, 0.0),
           crab_beta=(150.0, 30.0, 0.7e-2 / 5.5e-4), tune=(0.08, 0.14, -0.069), chromaticity=(1.0, 1.0),
           crab_frequency=394.0e6, radiation_damping_turns=(4000.0, 4000.0, 2000.0))
    pro = (charge=1.0, mass=PMASS_EV, energy=275.0e9, n_particle=0.6881e11, cutoff=5.0,
           sigma=(95.0e-6, 8.5e-6, 6.0e-2), beta=(0.8, 0.072, 6.0e-2 / 6.6e-4), alpha=(0.0, 0.0, 0.0),
           crab_beta=(1300.0, 30.0, 6.0e-2 / 6.6e-4), tune=(0.228, 0.210, -0.01), chromaticity=(2.0, 2.0),
           crab_frequency=197.0e6)
    ele_ref = ReferenceParticle(; charge=ele.charge, mc2=ele.mass, E0=ele.energy)
    pro_ref = ReferenceParticle(; charge=pro.charge, mc2=pro.mass, E0=pro.energy)
    ele_ip = LinearOptics(; beta=ele.beta, alpha=ele.alpha)
    ele_crab = LinearOptics(; beta=ele.crab_beta, alpha=ele.alpha)
    pro_ip = LinearOptics(; beta=pro.beta, alpha=pro.alpha)
    pro_crab = LinearOptics(; beta=pro.crab_beta, alpha=pro.alpha)
    slicing = LongitudinalSlicing(; method=:normal_quantile, nslices=3, center_position=:centroid)
    solver = PICPoissonSolver(; slicing=slicing, grid=(32, 32), deposit_method=:CIC, green_type=:integrated,
                              green_cache=true, green_cache_min_ratio=0.50,
                              green_cache_growth=0.25, longitudinal_kick=true)
    ip = StrongStrongCollision(:ip; poisson_solver=solver)
    lb = LorentzBoostSpec(half_angle)
    rlb = RevLorentzBoostSpec(half_angle)
    e_tccb2ip = Linear6DSpec{Float64}(ele_crab, ele_ip; dmu=(pi / 2.0, 0.0, 0.0))
    e_tccb2ip_inv = Linear6DSpec{Float64}(matrix=inv(Matrix(Linear6D(e_tccb2ip))))
    e_ip2tcca = Linear6DSpec{Float64}(ele_ip, ele_crab; dmu=(pi / 2.0, 0.0, 0.0))
    e_ip2tcca_inv = Linear6DSpec{Float64}(matrix=inv(Matrix(Linear6D(e_ip2tcca))))
    e_kick = (crab_kick(ele.crab_beta[1], ele.beta[1]), 0.0, 0.0)
    table = TurnValue([1.0e-4, -2.0e-4, 3.0e-4, -4.0e-4, 5.0e-4, -6.0e-4, 7.0e-4]; name="md4b_crab_phase")
    e_tccb = ThinCrabCavitySpec{3}(ele.crab_frequency; strengthX=e_kick, strengthY=(0.0, 0.0, 0.0),
                                   phase=(table, 0.0, 0.0))
    e_tcca = ThinCrabCavitySpec{3}(ele.crab_frequency; strengthX=e_kick, strengthY=(0.0, 0.0, 0.0), phase=(0.0, 0.0, 0.0))
    e_one_turn = Linear6DSpec{Float64}(ele_ip, ele_ip; dmu=2pi .* ele.tune)
    e_chrom = ChromaticityKickSpec{Float64}(; xi=ele.chromaticity, optics=ele_ip)
    e_rad = LumpedRadSpec{Float64}(; damping_turns=ele.radiation_damping_turns, optics=ele_ip, emit=ele.sigma .^ 2 ./ ele_ip.twiss.beta,
                                   is_damping=true, is_excitation=true, rng_id=0x4d444210)
    p_tccb2ip = Linear6DSpec{Float64}(pro_crab, pro_ip; dmu=(pi / 2.0, 0.0, 0.0))
    p_tccb2ip_inv = Linear6DSpec{Float64}(matrix=inv(Matrix(Linear6D(p_tccb2ip))))
    p_ip2tcca = Linear6DSpec{Float64}(pro_ip, pro_crab; dmu=(pi / 2.0, 0.0, 0.0))
    p_ip2tcca_inv = Linear6DSpec{Float64}(matrix=inv(Matrix(Linear6D(p_ip2tcca))))
    p_kick = (crab_kick(pro.crab_beta[1], pro.beta[1]) * 4.0 / 3.0, -crab_kick(pro.crab_beta[1], pro.beta[1]) / 3.0, 0.0)
    p_tccb = ThinCrabCavitySpec{3}(pro.crab_frequency; strengthX=p_kick, strengthY=(0.0, 0.0, 0.0), phase=(0.0, 0.0, 0.0))
    p_tcca = ThinCrabCavitySpec{3}(pro.crab_frequency; strengthX=p_kick, strengthY=(0.0, 0.0, 0.0), phase=(0.0, 0.0, 0.0))
    p_one_turn = Linear6DSpec{Float64}(pro_ip, pro_ip; dmu=2pi .* pro.tune)
    p_chrom = ChromaticityKickSpec{Float64}(; xi=pro.chromaticity, optics=pro_ip)
    sched = EveryNSteps(; start=0, step=1)
    e_obs = ScheduledObserver(MomentObserver(; name="electron"), sched)
    p_obs = ScheduledObserver(MomentObserver(; name="proton"), sched)
    line_e = BeamLine("ESR", e_tccb2ip_inv, e_tccb, e_tccb2ip, lb, ip, rlb, e_ip2tcca, e_tcca, e_ip2tcca_inv,
                      e_one_turn, e_chrom, e_rad, e_obs)
    line_p = BeamLine("HSR", p_tccb2ip_inv, p_tccb, p_tccb2ip, lb, ip, rlb, p_ip2tcca, p_tcca, p_ip2tcca_inv,
                      p_one_turn, p_chrom, p_obs)
    # The design references are saved data (a lattice carried them until API migration stage 4C).
    esr = Lattice(line_e)
    hsr = Lattice(line_p)
    design = Dict{Symbol,Any}(:ESR => ele_ref, :HSR => pro_ref)
    machine = Machine("md4b_EIC"; lattices=(esr, hsr), data=Dict(:design_references => design))

    # Written and read back: the text is the deterministic machine_toml, the
    # sidecar exists beside it and holds the table under the digest the text
    # references, the reloaded machine is equal and distinct; anti-vacuity: a
    # machine whose proton ring lacks its probe is not equal.
    dir = mktempdir()
    path = joinpath(dir, "md4b_eic.toml")
    @test write_machine(path, machine) == path
    text = read(path, String)
    @test text == machine_toml(machine)
    sidecar = splitext(path)[1] * ".tables.h5"
    @test isfile(sidecar)
    digest = match(r"sha256 = \"([0-9a-f]{64})\"", text)
    @test digest !== nothing && occursin("\"TurnValue\"", text)
    let tables = Dict{String,Any}()
        machine_toml(machine, tables)
        @test digest !== nothing && haskey(tables, digest[1]) && tables[digest[1]] == vec(table.source.values)
    end
    reloaded = read_machine(path)
    @test reloaded == machine && reloaded !== machine
    @test reloaded.data[:design_references] == design
    @test reloaded != Machine("md4b_EIC"; lattices=(esr, Lattice(BeamLine("HSR", p_tccb2ip_inv, p_tccb, p_tccb2ip, lb, ip, rlb,
                                                                           p_ip2tcca, p_tcca, p_ip2tcca_inv, p_one_turn, p_chrom))),
                                          data=Dict(:design_references => design))
    let entries = O.line_entries(reloaded[:ESR])
        crab = getfield(entries[2], :spec)
        rl_table = O.getparam(crab, :phase)[1]
        @test rl_table isa TurnValue && rl_table == table && rl_table.source !== table.source
        @test rl_table.source.values == table.source.values && rl_table.source.name == "md4b_crab_phase"
        hook = getfield(entries[end], :spec)
        @test hook isa ScheduledObserver && hook.observer.name == "electron" && hook.observer.moments == e_obs.observer.moments &&
              hook.schedule == sched
        marker = getfield(entries[5], :spec)
        @test marker isa StrongStrongCollision && marker.label === :ip && solver_configuration(marker.poisson_solver) == solver_configuration(solver)
        # The marker the two rings share is written once per lattice, so the
        # reload holds two equal markers, distinct objects; the task pairs
        # them by label and compares their solvers by configuration.
        other = getfield(O.line_entries(reloaded[:HSR])[5], :spec)
        @test other !== marker && other.label === marker.label &&
              solver_configuration(other.poisson_solver) == solver_configuration(marker.poisson_solver)
    end

    # The task from the reloaded machine against the task from the original:
    # the compiled runtime blocks of both beams are of identical types and
    # equal field by field (the stage-3 comparison helper), two turns from
    # identically seeded beams land bitwise on the same coordinates, which
    # are not the initial ones. Both tasks carry an in-memory artifact, the
    # sink the in-line moment probes bind to.
    function same(a, b, depth=0)
        depth > 64 && error("md3a: the runtime comparison went deeper than 64 levels")
        typeof(a) === typeof(b) || return false
        a isa Number && return isequal(a, b)
        a isa Union{Symbol,AbstractString,Nothing,Type,Module} && return a == b
        (a isa Base.AbstractLock || a isa Task || a isa WeakRef) && return true
        # The blocks container is a vector by interface; its three derived
        # fields (physics, observers, binding) are compared as well.
        a isa Octopus.StrongStrongBlocks &&
            return all(same(getfield(a, f), getfield(b, f), depth + 1) for f in 1:fieldcount(typeof(a)))
        if a isa AbstractDict
            length(a) == length(b) || return false
            return all(haskey(b, k) && same(v, b[k], depth + 1) for (k, v) in a)
        elseif a isa AbstractArray
            size(a) == size(b) || return false
            return all(same(x, y, depth + 1) for (x, y) in zip(a, b))
        elseif a isa Union{Tuple,NamedTuple}
            length(a) == length(b) || return false
            return all(same(x, y, depth + 1) for (x, y) in zip(a, b))
        elseif a isa Base.RefValue
            isassigned(a) == isassigned(b) || return false
            return !isassigned(a) || same(a[], b[], depth + 1)
        end
        isprimitivetype(typeof(a)) && return a === b
        return all(same(getfield(a, f), getfield(b, f), depth + 1) for f in 1:fieldcount(typeof(a)))
    end
    mkb(rng_id, p, optics, ref) = begin
        set_global_rng!(seed=20261125, method=:philox)
        Beam(200, CPUThreadsExecutionPolicy(), Float64; optics=optics, emit=p.sigma .^ 2 ./ optics.twiss.beta, cutoff=p.cutoff, rng_id=rng_id,
             reference=ref, npart=p.n_particle)
    end
    beams() = (mkb(0x4d444221, ele, ele_ip, ele_ref), mkb(0x4d444222, pro, pro_ip, pro_ref))
    coords(b) = [collect(getproperty(b.rep, f)) for f in (:x, :px, :y, :py, :z, :pz)]
    mktask(m) = StrongStrongTask(m[:ESR], m[:HSR]; machine=m, policy=CPUThreadsExecutionPolicy(), artifact=RunArtifact(; storage=:memory))
    task_o, task_r = mktask(machine), mktask(reloaded)
    b1o, b2o = beams()
    b1r, b2r = beams()
    @test coords(b1o) == coords(b1r) && coords(b2o) == coords(b2r)
    let ko1 = O._strong_strong_runtime_blocks(task_o, 1, b1o.rep), kr1 = O._strong_strong_runtime_blocks(task_r, 1, b1r.rep),
        ko2 = O._strong_strong_runtime_blocks(task_o, 2, b2o.rep), kr2 = O._strong_strong_runtime_blocks(task_r, 2, b2r.rep)
        @test 1 <= length(ko1) == length(kr1) <= 13 && all(typeof(x) === typeof(y) for (x, y) in zip(ko1, kr1))
        @test length(ko2) == length(kr2) && all(typeof(x) === typeof(y) for (x, y) in zip(ko2, kr2))
        @test same(ko1, kr1) && same(ko2, kr2)
        @test !same(ko1, ko2)
    end
    initial1, initial2 = coords(b1o), coords(b2o)
    execute!(task_o, b1o, b2o; turns=2)
    execute!(task_r, b1r, b2r; turns=2)
    @test coords(b1o) == coords(b1r) && coords(b2o) == coords(b2r)
    @test coords(b1o) != initial1 && coords(b2o) != initial2
end
# [MD4-C] Machine description stage 4, unit C: the run artifact embedding the snapshot (D14) and
# the shipped strong-strong example writing its machine.

@testset "Machine description: the run artifact embeds the machine snapshot and reads it back" begin
    # Design D14 (stage 4, 2026-11-25) in the layout of R9 (the follow-ups
    # note docs/design/machine_description_followups.md, 2026-11-26): a task
    # built from a Lattice or a Machine writes `machine_toml(machine)` ONCE
    # under /machine_snapshots/<sha256>, the digest of the text's bytes into
    # each execute!'s ledger row and the bulk tables under /machine_tables;
    # the readers give the description back from this layout and from the
    # 2026-11-25 one (the text in a `machine_toml` column); a tuple-built task
    # records "" and the readers refuse by name with the lattice spelling as
    # the remedy; `machine_snapshot = false` writes nothing of the machine and
    # the readers say so; the rendered text is cached on the task across
    # execute! calls until a knob or a spec moves.
    dir = mktempdir()
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    @knob md4c_art.kf = 1.5
    beta0, gamma0 = reference_beta_gamma(3.0e9, PMASS_EV)
    qd   = QuadrupoleSpec(L=0.25, kn=(0.0, -1.1), nst=4, integrator_order=4)
    qf   = ElementSpec{:quadrupole}(; L=0.35, kn=(0.0, @knob_expr(md4c_art.kf)), nst=4, integrator_order=4)
    d    = DriftSpec(L=0.6)
    lattice = Lattice(BeamLine("md4c_ART", qd, d, qf, d); knob_root=:md4c_art)    # a lattice reference until API migration stage 4C
    rep() = Phase6DRep([1.0e-4, -2.0e-4], [0.0, 1.0e-5], [1.0e-4, 0.0], [0.0, 0.0], [0.0, 1.0e-3], [0.0, 0.0])
    want = machine_toml(Machine(lattice))
    digest = bytes2hex(Octopus.SHA.sha256(Vector{UInt8}(codeunits(want))))
    # Anti-vacuity: the text is this lattice's (its knob, its table), and it is not another lattice's.
    @test occursin("md4c_art.kf", want) && occursin("md4c_ART", want)
    @test want != machine_toml(Machine(Lattice(BeamLine("md4c_ART2", qd, d, qf, d); knob_root=:md4c_art)))
    # The byte path and the string path agree on the VALUE (the byte path is the fast one; R9, table 1).
    @test Octopus._ra_text_digest(want) == digest == bytes2hex(Octopus.SHA.sha256(want))
    function audited(f)
        audit = ExecutionAudit()
        with_execution_audit(audit) do; f(); end
        return execution_receipts(audit)
    end
    ra_receipt(rs) = only(filter(r -> r.consumer === :run_artifact_output, rs)).values

    # (a) One execute! of two turns on CPU: the digest column in the table and
    # the file, the text under /machine_snapshots once, byte for byte the
    # writer's and the file's, the machine rebuilt equal; a second execute!
    # appends a row with the same digest and no second copy of the text.
    @test ("machine_sha256", String) in Octopus._RA_LEDGER_COLUMNS
    @test !any(c -> c[1] == "machine_toml", Octopus._RA_LEDGER_COLUMNS)   # the text is no longer a column
    p = joinpath(dir, "lattice.h5")
    task = TrackingTask(lattice; artifact=RunArtifact(p; append=true))
    @test task.machine == Machine(lattice) && task.machine_snapshot_cache[] === nothing
    rs = audited(() -> execute!(task, rep(); turns=2))
    @test ra_receipt(rs).machine_snapshot === true && ra_receipt(rs).machine_recorded === :snapshot
    ex = read(TaskOutput(p), :execution)
    @test ex.machine_sha256 == [digest] && !haskey(ex, :machine_toml)
    @test length(want) > 200 && length(digest) == 64
    @test read(TaskOutput(p), :machine) == want
    @test read(TaskOutput(p), :machine) == read(write_machine(joinpath(dir, "lattice.machine.toml"), lattice), String)
    @test read_machine(TaskOutput(p)) == Machine(lattice)
    let (m, receipt) = read_machine(TaskOutput(p); receipt=true)
        @test m == Machine(lattice) && collect(string.(receipt.lattices)) == ["md4c_ART"] &&
              any(string(k) == "md4c_art.kf" for k in receipt.existing)   # the knob was declared above, same definition
    end
    Octopus.HDF5.h5open(p, "r") do f
        @test haskey(f["execution"], "machine_sha256") && !haskey(f["execution"], "machine_toml")
        @test haskey(f, "machine_snapshots") && collect(String.(keys(f["machine_snapshots"]))) == [digest]
        @test read(f["machine_snapshots"][digest]) == want
        @test read(Octopus.HDF5.attributes(f["machine_snapshots"][digest])["bytes"]) == ncodeunits(want)
        @test !haskey(f, "machine_tables")          # no bulk table in this lattice: no group
    end
    # The cache: filled by the first execute!, reused by the second (the same
    # object), the file holding ONE copy of the text under two rows.
    cached = task.machine_snapshot_cache[]
    @test cached !== nothing && cached.digest == digest && cached.text == want
    execute!(task, rep(); turns=2)
    @test task.machine_snapshot_cache[] === cached
    ex2 = read(TaskOutput(p), :execution)
    @test ex2.machine_sha256 == [digest, digest] && ex2.start_turn == [0, 2]
    @test read(TaskOutput(p), :machine; slot=1) == read(TaskOutput(p), :machine; slot=2) == want
    @test read(TaskOutput(p), :all).execution.machine_sha256 == [digest, digest]
    @test !haskey(read(TaskOutput(p), :all), :machine_snapshots)   # not a product kind
    let toc = read(TaskOutput(p))
        @test "machine_sha256" in toc["execution"].columns && !haskey(toc, "machine_tables")
        @test toc["machine_snapshots"] == Dict(digest => ncodeunits(want))
    end
    Octopus.HDF5.h5open(p, "r") do f
        @test length(keys(f["machine_snapshots"])) == 1
    end
    # A retuned knob is a new machine state: the next execute! re-renders (a
    # new cache object, a new digest), the file gains a second snapshot, and
    # each row reads its own text.
    set_knob!("md4c_art.kf", 1.6)
    execute!(task, rep(); turns=2)
    want2 = machine_toml(Machine(lattice)); digest2 = Octopus._ra_text_digest(want2)
    @test want2 != want && occursin("1.6", want2)
    @test task.machine_snapshot_cache[] !== cached && task.machine_snapshot_cache[].digest == digest2
    @test read(TaskOutput(p), :execution).machine_sha256 == [digest, digest, digest2]
    @test read(TaskOutput(p), :machine; slot=1) == want && read(TaskOutput(p), :machine) == want2
    @test read(TaskOutput(p))["machine_snapshots"] == Dict(digest => ncodeunits(want), digest2 => ncodeunits(want2))
    set_knob!("md4c_art.kf", 1.5)
    let m = msg(() -> read(TaskOutput(p), :machine; slot=4))
        @test occursin("slot 4 is not a row", m) && occursin("(1:3)", m) && occursin(p, m)
    end
    let m = msg(() -> read(TaskOutput(p), :execution; slot=1))
        @test occursin("slot selects the ledger row of the :machine snapshot", m) && occursin("execution", m)
    end
    let m = msg(() -> read(TaskOutput(p), :machine; name="x"))
        @test occursin("machine is not a named group", m)
    end

    # (b) A tuple-built task's row holds "" in the digest column, no snapshot
    # group is created, the receipt says :none, and the readers refuse by name
    # with the remedy.
    pt = joinpath(dir, "tuple.h5")
    rst = audited(() -> execute!(TrackingTask((qd, d, qf, d); artifact=pt), rep(); turns=1))
    @test ra_receipt(rst).machine_snapshot === true && ra_receipt(rst).machine_recorded === :none
    @test read(TaskOutput(pt), :execution).machine_sha256 == [""]
    Octopus.HDF5.h5open(pt, "r") do f
        @test !haskey(f, "machine_snapshots")
    end
    for f in (() -> read(TaskOutput(pt), :machine), () -> read_machine(TaskOutput(pt)))
        m = msg(f)
        @test occursin("row 1 recorded no machine snapshot", m) && occursin("built from tuples", m) &&
              occursin("TrackingTask(lattice; artifact", m) && occursin(pt, m)
    end

    # (c) An old-format artifact, the ledger of the 2026-10-16 layout without
    # the digest column (built through the writer's own helpers): the column
    # reads `nothing` without an error, the machine readers refuse by name
    # naming the date, and continuing it is refused by name naming the digest
    # column's generation only.
    pold = joinpath(dir, "old.h5")
    old_rows = Dict("start_turn" => Int64[0], "turns" => Int64[1], "current_turn" => Int64[0],
                    "elapsed" => [0.0], "rng_seed" => UInt64[1], "rng_method" => ["philox"])
    Octopus.HDF5.h5open(pold, "w") do f
        Octopus.HDF5.attributes(f)["octopus_run_artifact"] = Int64(1)
        Octopus.HDF5.create_group(f, "luminosity")
        exg = Octopus.HDF5.create_group(f, "execution")
        for (name, T) in Octopus._RA_LEDGER_COLUMNS
            name == "machine_sha256" && continue
            Octopus._ra_append_rows!(Octopus._ra_extendable!(exg, name, T), old_rows[name])
        end
    end
    let exo = read(TaskOutput(pold), :execution)
        @test exo.machine_sha256 === nothing && exo.start_turn == [0] && exo.rng_method == ["philox"]
    end
    let m = msg(() -> read(TaskOutput(pold), :machine))
        @test occursin("no machine_sha256 column", m) && occursin("2026-11-25", m) && occursin(pold, m)
    end
    let m = msg(() -> execute!(TrackingTask((qd, d); artifact=RunArtifact(pold; append=true)), rep(); turns=1))
        @test occursin("machine_sha256 column(s)", m) && !occursin("machine_toml", m) && occursin("predates", m) &&
              occursin("2026-11-25", m) && !occursin("2026-10-16", m) && occursin("append=false", m)
    end
    @test read(TaskOutput(pold), :execution).start_turn == [0]      # left as found

    # (c2) A file of the 2026-11-25 layout, the text in a `machine_toml`
    # column beside the digest and no /machine_snapshots group: it reads (the
    # text checked against the digest), it is continued (the text column kept
    # aligned with an empty entry, the new row's text content-addressed), and
    # a text that does not hash to its digest is refused by name.
    stage4_rows = merge(old_rows, Dict("machine_toml" => [want], "machine_sha256" => [digest]))
    function stage4_file(path, rows)
        Octopus.HDF5.h5open(path, "w") do f
            Octopus.HDF5.attributes(f)["octopus_run_artifact"] = Int64(1)
            Octopus.HDF5.create_group(f, "luminosity")
            exg = Octopus.HDF5.create_group(f, "execution")
            for (name, T) in (Octopus._RA_LEDGER_COLUMNS..., ("machine_toml", String))
                Octopus._ra_append_rows!(Octopus._ra_extendable!(exg, name, T), rows[name])
            end
        end
        return path
    end
    p4 = stage4_file(joinpath(dir, "stage4.h5"), stage4_rows)
    @test read(TaskOutput(p4), :machine) == want && read_machine(TaskOutput(p4)) == Machine(lattice)
    @test read(TaskOutput(p4), :execution).machine_sha256 == [digest]
    set_knob!("md4c_art.kf", 1.6)
    execute!(TrackingTask(lattice; artifact=RunArtifact(p4; append=true)), rep(); turns=1)
    set_knob!("md4c_art.kf", 1.5)
    @test read(TaskOutput(p4), :execution).machine_sha256 == [digest, digest2]
    @test read(TaskOutput(p4), :machine; slot=1) == want && read(TaskOutput(p4), :machine; slot=2) == want2
    Octopus.HDF5.h5open(p4, "r") do f
        @test read(f["execution"]["machine_toml"]) == [want, ""]        # aligned; the new row's text is content-addressed
        @test collect(String.(keys(f["machine_snapshots"]))) == [digest2]
    end
    pbad = stage4_file(joinpath(dir, "stage4_bad.h5"),
                       merge(stage4_rows, Dict("machine_toml" => [want * "\n# edited by hand\n"])))
    @test occursin("does not hash to its machine_sha256", msg(() -> read(TaskOutput(pbad), :machine)))

    # (c3) A row whose digest the file holds no snapshot for (a file written
    # only partially) is refused by name.
    pmiss = joinpath(dir, "missing.h5")
    Octopus.HDF5.h5open(pmiss, "w") do f
        Octopus.HDF5.attributes(f)["octopus_run_artifact"] = Int64(1)
        Octopus.HDF5.create_group(f, "luminosity")
        exg = Octopus.HDF5.create_group(f, "execution")
        for (name, T) in Octopus._RA_LEDGER_COLUMNS
            Octopus._ra_append_rows!(Octopus._ra_extendable!(exg, name, T), stage4_rows[name])
        end
    end
    @test occursin("does not hold under /machine_snapshots", msg(() -> read(TaskOutput(pmiss), :machine)))

    # (d) StrongStrongTask(machine[:A], machine[:B]; machine = machine, artifact) of one turn embeds the
    # two-lattice machine and reads it back equal.
    ip = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver())
    L6s(b, t) = Linear6DSpec{Float64}(; beta1=b, beta2=b, alpha1=(0.0, 0.0, 0.0),
                                      alpha2=(0.0, 0.0, 0.0), dmu=2pi .* t)
    lat1 = Lattice(BeamLine("md4c_B1", ip, L6s((0.55, 0.056, 12.7), (0.08, 0.14, -0.069))))
    lat2 = Lattice(BeamLine("md4c_B2", ip, L6s((0.8, 0.072, 90.9), (0.228, 0.210, -0.01))))
    machine = Machine("md4c_EIC"; lattices=(lat1, lat2))
    mkb(rng_id, charge, mc2, E0, beta) = begin
        set_global_rng!(seed=20261125, method=:philox)
        Beam(100, CPUThreadsExecutionPolicy(), Float64; beta=beta, alpha=(0.0, 0.0, 0.0),
             emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ beta, cutoff=5.0, rng_id=rng_id,
             charge=charge, mc2=mc2, E0=E0, npart=1.0e10)
    end
    ps = joinpath(dir, "ss.h5")
    execute!(StrongStrongTask(machine[:md4c_B1], machine[:md4c_B2]; machine=machine, artifact=ps),
             mkb(4121, -1.0, EMASS_EV, 10.0e9, (0.55, 0.056, 12.7)),
             mkb(4122, 1.0, PMASS_EV, 275.0e9, (0.8, 0.072, 90.9)); turns=1)
    @test read(TaskOutput(ps), :machine) == machine_toml(machine) != want
    let m = read_machine(TaskOutput(ps))
        @test m == machine && keys(m) == ("md4c_B1", "md4c_B2") && m != Machine(lat1)
    end

    # (e) A table-driven element: its table under /machine_tables by
    # digest, once however many rows reference it, listed by the table of
    # contents; the reload's table equals the original.
    offsets = collect(0.001:0.001:0.012)
    table = TurnValue(offsets; name="md4c_amp")
    rf = ThinRFCavitySpec(400.0e6; strength=0.02, gamma0=gamma0, phase=table)
    lat_t = Lattice(BeamLine("md4c_TAB", qd, d, rf))
    ptab = joinpath(dir, "table.h5")
    task_t = TrackingTask(lat_t; artifact=RunArtifact(ptab; append=true))
    execute!(task_t, rep(); turns=2)
    execute!(task_t, rep(); turns=2)
    text_t = read(TaskOutput(ptab), :machine)
    digest_t = Octopus.HDF5.h5open(ptab, "r") do f
        @test haskey(f, "machine_tables") && length(keys(f["machine_tables"])) == 1
        dg = only(String.(keys(f["machine_tables"])))
        @test read(f["machine_tables"][dg]) == offsets && occursin(dg, text_t) && !occursin(dg, want)
        dg
    end
    @test read(TaskOutput(ptab))["machine_tables"] == Dict(digest_t => 12)
    @test length(read(TaskOutput(ptab), :execution).machine_sha256) == 2
    @test !haskey(read(TaskOutput(ptab), :all), :machine_tables)   # the tables are not a product kind
    let m = read_machine(TaskOutput(ptab)),
        spec = getfield(line_entries(m[:md4c_TAB].line)[3], :spec),
        rule = param(spec, :phase)
        @test rule isa TurnValue && rule == table && vec(rule.source.values) == offsets && rule.source.name == "md4c_amp"
        @test m == Machine(lat_t)
    end

    # (f) A machine the codec refuses to snapshot (a predicate schedule holds a
    # function) does not stop the run: the prepare warns by name, the row
    # records "", the receipt says :refused and the reader refuses by name.
    pw = joinpath(dir, "warned.h5")
    lat_w = Lattice(BeamLine("md4c_WARN", qd, d,
                    ScheduledObserver(MomentObserver(; name="md4c_m"), PredicateSchedule(ctx -> true))))
    rsw = Ref{Any}(nothing)
    @test_logs (:warn, r"md4c_WARN.*could not be snapshotted.*PredicateSchedule") match_mode=:any begin
        rsw[] = audited(() -> execute!(TrackingTask(lat_w; artifact=pw), rep(); turns=1))
    end
    @test ra_receipt(rsw[]).machine_snapshot === true && ra_receipt(rsw[]).machine_recorded === :refused
    @test read(TaskOutput(pw), :execution).machine_sha256 == [""] && read(TaskOutput(pw), :moments; name="md4c_m").turn == [0.0]
    @test occursin("could not be snapshotted", msg(() -> read(TaskOutput(pw), :machine)))

    # (g) The switch: `machine_snapshot = false` on either constructor writes
    # nothing of the machine (not even a render), the row reads "disabled",
    # the receipt carries the request beside the outcome, the readers refuse
    # by name naming the keyword, and a value that is not a Bool is refused
    # by name. The switch on, the same run writes the snapshot: the keyword's
    # effect at its consumer boundary.
    poff = joinpath(dir, "off.h5")
    art_off = RunArtifact(poff; machine_snapshot=false)
    @test art_off.machine_snapshot === false && RunArtifact(poff).machine_snapshot === true
    @test RunArtifact(; storage=:memory, machine_snapshot=false).machine_snapshot === false
    task_off = TrackingTask(lattice; artifact=art_off)
    rso = audited(() -> execute!(task_off, rep(); turns=1))
    @test ra_receipt(rso).machine_snapshot === false && ra_receipt(rso).machine_recorded === :disabled
    @test task_off.machine_snapshot_cache[] === nothing            # nothing was rendered
    @test read(TaskOutput(poff), :execution).machine_sha256 == [Octopus._RA_MACHINE_SNAPSHOT_DISABLED] == ["disabled"]
    Octopus.HDF5.h5open(poff, "r") do f
        @test !haskey(f, "machine_snapshots") && !haskey(f, "machine_tables")
    end
    for f in (() -> read(TaskOutput(poff), :machine), () -> read_machine(TaskOutput(poff)))
        m = msg(f)
        @test occursin("machine_snapshot = false", m) && occursin("machine_snapshot = true", m) && occursin(poff, m)
    end
    @test !haskey(read(TaskOutput(poff)), "machine_snapshots")
    let m = msg(() -> RunArtifact(poff; machine_snapshot=1))
        @test occursin("machine_snapshot must be true or false", m) && occursin("1", m)
    end
    @test occursin("machine_snapshot must be true or false", msg(() -> RunArtifact(; storage=:memory, machine_snapshot=nothing)))
    @test run_artifact_option_schema().machine_snapshot.default === true &&
          run_artifact_option_schema().machine_snapshot.consumer === :run_artifact_output &&
          :machine_snapshot in fieldnames(RunArtifact)
    pon = joinpath(dir, "on.h5")
    execute!(TrackingTask(lattice; artifact=RunArtifact(pon; machine_snapshot=true)), rep(); turns=1)
    @test read(TaskOutput(pon), :machine) == want

    set_global_rng!(seed=0x5eed, method=:philox)
end
@testset "Machine description: the task records the machine it was given, by spelling" begin
    # The `machine` field of both tasks (design D14): the machine by the
    # spelling of the input, never derived from the placements.
    qf = QuadrupoleSpec(L=0.35, kn=(0.0, 1.5), nst=4, integrator_order=4)
    d  = DriftSpec(L=0.6)
    line = BeamLine("md4c_R", qf, d)
    lat  = Lattice(line)
    # TrackingTask: tuples, vectors and bare lines carry no lattice context;
    # a lattice is its implicit machine; a machine is the given object.
    @test TrackingTask((qf, d)).machine === nothing
    @test TrackingTask([qf, d]).machine === nothing
    @test TrackingTask(line).machine === nothing
    @test TrackingTask(lat).machine == Machine(lat)
    @test TrackingTask(lat).machine != Machine(Lattice(BeamLine("md4c_SP1x", qf, d)))   # anti-vacuity: the name is in it
    let m = Machine("md4c_SP1M"; lattices=(lat,))
        @test TrackingTask(lat; machine=m).machine === m                        # the given object, its own name kept
    end
    # StrongStrongTask: the derived two-lattice machine, the one-lattice
    # machine for one object twice, the given machine for the machine forms,
    # nothing where no machine can hold the pair.
    ip = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver())
    l6 = Linear6DSpec{Float64}(; beta1=(0.55, 0.056, 12.7), beta2=(0.55, 0.056, 12.7),
                               alpha1=(0.0, 0.0, 0.0), alpha2=(0.0, 0.0, 0.0),
                               dmu=2pi .* (0.08, 0.14, -0.069))
    la = Lattice(BeamLine("md4c_A", ip, l6))
    lb = Lattice(BeamLine("md4c_B", ip, l6))
    @test StrongStrongTask((ip, l6), (ip, l6)).machine === nothing
    @test StrongStrongTask([ip, l6], (ip, l6)).machine === nothing
    @test StrongStrongTask(la, (ip, l6)).machine === nothing
    @test StrongStrongTask(la, la).machine == Machine(la)
    let m = StrongStrongTask(la, lb).machine
        @test m == Machine("md4c_A+md4c_B"; lattices=(la, lb))
        @test keys(m) == ("md4c_A", "md4c_B") && m[:md4c_A] === la && m.knob_roots === ()
        @test m != Machine("md4c_B+md4c_A"; lattices=(lb, la))                  # anti-vacuity: order and name
    end
    @test StrongStrongTask(la, Lattice(BeamLine("md4c_A", ip, l6))).machine === nothing
    let mach = Machine("md4c_SPEIC"; lattices=(la, lb))
        @test StrongStrongTask(mach[:md4c_A], mach[:md4c_B]; machine=mach).machine === mach
        @test StrongStrongTask(mach["md4c_B"], mach["md4c_A"]; machine=mach).machine === mach
        @test StrongStrongTask(mach["md4c_B"], mach["md4c_A"]; machine=mach).source_lattices === (lb, la)
    end
    # Roots: the roots both lattices declare become the derived machine's
    # shared roots (the D7 tripwire accepts the pair the lattices already read
    # together); roots that overlap as dotted prefixes make no machine.
    @knob md4c_sp_p.k = 1.0
    @knob md4c_sp_q.k = 2.0
    @knob md4c_sp_r.k = 3.0
    @knob md4c_sp_r.arc.k = 4.0
    let r1 = Lattice(BeamLine("md4c_R1", ip, l6); knob_root=(:md4c_sp_p, :md4c_sp_q)),
        r2 = Lattice(BeamLine("md4c_R2", ip, l6); knob_root=:md4c_sp_q),
        m = StrongStrongTask(r1, r2).machine
        @test m.knob_roots === (:md4c_sp_q,) &&
              m == Machine("md4c_R1+md4c_R2"; lattices=(r1, r2), knob_root=:md4c_sp_q)
    end
    let o1 = Lattice(BeamLine("md4c_O1", ip, l6); knob_root=:md4c_sp_r),
        o2 = Lattice(BeamLine("md4c_O2", ip, l6); knob_root=Symbol("md4c_sp_r.arc"))
        @test StrongStrongTask(o1, o2).machine === nothing
        @test_throws ArgumentError Machine("md4c_O"; lattices=(o1, o2))         # no machine can hold them
    end
end
# [MD5-A] Machine description stage 5, unit A: the derived lattice `with_overrides` (the copy, the
# selectors, the guards, the machine form, the variant's snapshot).

@testset "Machine description: with_overrides derives a lattice without touching the source" begin
    # The DBA ring by hand (the stage-2 DBA testset's declarations) under the
    # knob root md5a_ring, QF inside a tagged one-element line (no own state,
    # so it dissolves: path DBA_RING/QFT/QF): ten placements, QD at 1 and 9,
    # BEND at 3 and 7, D at 2, 4, 6, 8, QF at 5, RF at 10.
    @knob md5a_ring.qf_k1 = 1.5
    @knob md5a_ring.trim = 0.02
    ref = ReferenceParticle(; charge = 1, mc2 = PMASS_EV, E0 = 3.0e9)
    beta0, gamma0 = reference_beta_gamma(ref)
    QF = QuadrupoleSpec(; name = "QF", numeric_type = Float64, L = 0.35, k1 = @knob_expr(md5a_ring.qf_k1), nst = 4, integrator_order = 4)
    QD = QuadrupoleSpec(; name = "QD", numeric_type = Float64, L = 0.25, kn = (0.0, -1.1), nst = 4, integrator_order = 4)
    D = DriftSpec(; name = "D", numeric_type = Float64, L = 0.6)
    BEND = SBendSpec(; name = "BEND", numeric_type = Float64, L = 1.0, h = 0.2, b0 = 0.2, nst = 4, integrator_order = 4)
    RF = ThinRFCavitySpec(400.0e6; name = "RF", numeric_type = Float64, strength = 0.02, gamma0)
    build() = Lattice(BeamLine("DBA_RING", QD, D, BEND, D, BeamLine("QFT", QF; tags = (:cryostat,)), D, BEND, D, QD, RF); knob_root = :md5a_ring)
    source = build()
    s_entries = line_entries(source.line)
    @test length(s_entries) == 10 && entry_path(s_entries[5]) == "DBA_RING/QFT/QF" && entry_path(s_entries[9]) == "DBA_RING/QD[2]"
    no_overrides(lat) = all(isempty(getfield(e, :overrides)) for e in line_entries(lat.line))
    @test no_overrides(source)

    # One derivation through every selector kind; the last pair wins over the
    # QuadrupoleSpec pair on QD[2]'s nst.
    pairs = (sel"DBA_RING/QD[2]" => (kn = (0.0, -1.2),),
             r"^DBA_RING/BEND" => (nst = 8,),
             :cryostat => (L = 0.36,),
             QuadrupoleSpec => (nst = 6,),
             (e -> getparam(e, :L, 0.0) == 0.6) => (L = 0.61,),
             sel"DBA_RING/QD[2]" => (nst = 7,))
    variant = with_overrides(source, pairs...)
    v_entries = line_entries(variant.line)
    @test variant isa Lattice && length(v_entries) == 10
    @test getfield(v_entries[9], :overrides) == Dict(:kn => (0.0, -1.2), :nst => 7)
    @test v_entries[9].kn == (0.0, -1.2) && getparam(v_entries[9], :nst) == 7 && v_entries[9].L == 0.25
    @test getfield(v_entries[1], :overrides) == Dict(:nst => 6)                       # QD: the type pair only
    @test getfield(v_entries[5], :overrides) == Dict(:L => 0.36, :nst => 6)           # QF: the tag and the type
    @test getfield(v_entries[3], :overrides) == Dict(:nst => 8) == getfield(v_entries[7], :overrides)
    @test all(getfield(v_entries[i], :overrides) == Dict(:L => 0.61) for i in (2, 4, 6, 8))
    @test isempty(getfield(v_entries[10], :overrides))                                # RF: unselected
    # QF's stored focusing strength is still the knob expression (merged under the overrides).
    @test getparam(v_entries[5], :kn)[2] isa AbstractKnobExpression && knob_value(getparam(v_entries[5], :kn)[2]) == 1.5

    # The source is untouched: equal to a fresh build, no override anywhere, the
    # specs the same objects (the module's declarations), the placements distinct.
    @test source == build() && no_overrides(source)
    @test all(getfield(a, :spec) === getfield(b, :spec) for (a, b) in zip(v_entries, s_entries))
    @test all(a !== b for (a, b) in zip(v_entries, s_entries))
    @test map(entry_path, v_entries) == map(entry_path, s_entries) && entry_tags(v_entries[5]) == Set([:cryostat])
    @test variant.line !== source.line && line_name(variant.line) == "DBA_RING"
    # The record's other fields come from the source; the name is the source's unless given.
    @test variant.name == "DBA_RING" && variant.knob_roots == (:md5a_ring,) && eltype(variant) === Float64 &&
          propertynames(variant) == propertynames(source)     # the copy carries what the record holds (no reference since stage 4C)
    @test with_overrides(source, pairs[1]; name = "DBA_trim").name == "DBA_trim"
    # Structural equality: the variant differs from the source by its overrides
    # and equals a second identical derivation (anti-vacuity: a derivation with
    # one value changed is not equal).
    @test variant != source
    @test variant == with_overrides(source, pairs...) && hash(variant) == hash(with_overrides(source, pairs...))
    @test variant != with_overrides(source, pairs[1:5]..., sel"DBA_RING/QD[2]" => (nst = 5,))

    # A knob expression as the override value: QF's strength as the main knob
    # plus a trim, stored as the expression and evaluating to the sum. The
    # knob-root tripwire runs again on the variant: an override reading a knob
    # outside the declared roots is refused by name, with the site.
    trimmed = with_overrides(source, sel"DBA_RING/QFT/QF" => (kn = (0.0, @knob_expr(md5a_ring.qf_k1 + md5a_ring.trim)),))
    tk = getparam(line_entries(trimmed.line)[5], :kn)[2]
    @test tk isa AbstractKnobExpression && knob_value(tk) ≈ 1.52 && knob_value(tk) != 1.5
    @knob md5a_elsewhere.x = 1.0
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    m = msg(() -> with_overrides(source, sel"DBA_RING/QFT/QF" => (kn = (0.0, @knob_expr(md5a_elsewhere.x)),)))
    @test occursin("md5a_elsewhere.x", m) && occursin("knob root", m) && occursin("DBA_RING/QFT/QF", m)

    # The override reached the compile: the variant with QD[2] at kn = (0, -1.2)
    # tracks differently from the source and bitwise like a lattice built by
    # hand with the same override written in place (`entry.kn = v`), the two
    # routes agreeing structurally as well.
    v1 = with_overrides(source, sel"DBA_RING/QD[2]" => (kn = (0.0, -1.2),))
    by_hand = build()
    by_hand.line[9].kn = (0.0, -1.2)
    @test getfield(line_entries(by_hand.line)[9], :overrides) == Dict(:kn => (0.0, -1.2)) && by_hand == v1
    mk() = Phase6DRep([1.0e-3, 2.0e-3], [0.0, 1.0e-4], [0.5e-3, -1.0e-3], [0.0, -1.0e-4], [0.0, 0.0], [1.0e-3, 0.0])
    a, b, c = mk(), mk(), mk()
    execute!(TrackingTask(source), a; turns = 3)
    execute!(TrackingTask(v1), b; turns = 3)
    execute!(TrackingTask(by_hand), c; turns = 3)
    @test collect(a[1]) != collect(mk()[1])                                   # the particles moved
    @test collect(b[1]) != collect(a[1])                                      # the override changed the map
    @test collect(b[1]) == collect(c[1]) && collect(b[2]) == collect(c[2])    # bitwise the in-place route
    @test no_overrides(source) && source == build()                           # and the source is still pristine
end
@testset "Machine description: with_overrides refuses by name" begin
    # A ring with every placement a refusal needs: quadrupoles (a folded k1), a
    # kept-whole cell (own state: an offset), a hook placement and a marker;
    # an untyped quadrupole in a second lattice for the eltype tripwire.
    @knob md5a_ring.qf_k1 = 1.5
    QF = QuadrupoleSpec(; name = "QF", numeric_type = Float64, L = 0.35, k1 = @knob_expr(md5a_ring.qf_k1), nst = 4, integrator_order = 4)
    QD = QuadrupoleSpec(; name = "QD", numeric_type = Float64, L = 0.25, kn = (0.0, -1.1), nst = 4, integrator_order = 4)
    D = DriftSpec(; name = "D", numeric_type = Float64, L = 0.6)
    BEND = SBendSpec(; name = "BEND", numeric_type = Float64, L = 1.0, h = 0.2, b0 = 0.2, nst = 4, integrator_order = 4)
    IP = MarkerSpec(; name = "IP", numeric_type = Float64)
    cell = BeamLine("CELL", D, BEND, D; x_offset = 1.0e-4)
    hook = ScheduledObserver(MomentObserver(; name = "md5a_mom"), EveryNSteps(step = 2))
    children = (IP, QD, cell, QF, hook, cell, QD)
    source = Lattice(BeamLine("DBA_RING", children...); knob_root = :md5a_ring)    # a lattice reference until API migration stage 4C
    paths = map(entry_path, line_entries(source.line))
    @test paths == ["DBA_RING/IP", "DBA_RING/QD", "DBA_RING/CELL", "DBA_RING/QF", "DBA_RING/SCHEDULEDOBSERVER", "DBA_RING/CELL[2]", "DBA_RING/QD[2]"]
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    raw(f) = try; f(); "ACCEPTED"; catch err; err.msg; end                   # the message without the exception's name
    refused(pairs...; kwargs...) = msg(() -> with_overrides(source, pairs...; kwargs...))
    overrides_at(lat, i) = getfield(line_entries(lat.line)[i], :overrides)

    # No match: the selector's repr and every path of the line; no pair at all.
    m = refused(sel"DBA_RING/QX" => (kn = (0.0, 1.0),))
    @test startswith(m, "ArgumentError: with_overrides(\"DBA_RING\"):") && occursin("sel\"DBA_RING/QX\"", m) && occursin("matches no placement", m)
    @test all(occursin(p, m) for p in paths)
    @test occursin(":nowhere", refused(:nowhere => (L = 0.7,)))
    @test occursin("no `selector => overrides` pair", refused())
    # The in-place guards, their messages verbatim (the same text `entry.k = v`
    # throws on a fresh line) plus the placement: a folded strength with the
    # remedy kn; the cell's length and structure.
    fresh = line_entries(BeamLine("DBA_RING", children...))
    m = refused(sel"DBA_RING/QD[2]" => (k1 = -1.2,))
    @test occursin("Assign `kn` instead", m) && occursin("placement DBA_RING/QD[2]", m) && occursin(raw(() -> (fresh[7].k1 = -1.2)), m)
    for (key, needle) in ((:L, "arc length is computed from its entries"), (:entries, "structure of line \"CELL\""), (:name, "structure of line \"CELL\""))
        m = refused(sel"DBA_RING/CELL" => NamedTuple{(key,)}((0.5,)))
        @test occursin(needle, m) && occursin("placement DBA_RING/CELL", m)
    end
    @test occursin(raw(() -> (fresh[3].L = 0.5)), refused(sel"DBA_RING/CELL" => (L = 0.5,)))
    # ... while the cell's own state is overridable (anti-vacuity for the guard).
    @test overrides_at(with_overrides(source, sel"DBA_RING/CELL[2]" => (x_offset = 2.0e-4,)), 6) == Dict(:x_offset => 2.0e-4)
    # A key on the hook placement: not an element spec, nothing to override.
    m = refused(sel"DBA_RING/SCHEDULEDOBSERVER" => (step = 3,))
    @test occursin("placement DBA_RING/SCHEDULEDOBSERVER is a ScheduledObserver, not an element spec", m) && occursin("`step`", m)
    # A key the kind does not declare: L on the marker (its declared keys listed,
    # a placement key among them, and that one is accepted), a misspelling on
    # every quadrupole.
    m = refused(sel"DBA_RING/IP" => (L = 0.1,))
    @test occursin("`L` is not a parameter the kind :marker declares", m) && occursin("placement DBA_RING/IP", m) && occursin("x_offset", m)
    @test overrides_at(with_overrides(source, sel"DBA_RING/IP" => (x_offset = 1.0e-5,)), 1) == Dict(:x_offset => 1.0e-5)
    m = refused(QuadrupoleSpec => (nts = 8,))
    @test occursin("`nts` is not a parameter the kind :quadrupole declares", m) && occursin("element_help(:quadrupole)", m)
    # The table: empty, a non-Symbol key, a wrong right-hand type.
    @test occursin("is empty", refused(sel"DBA_RING/QD" => (;)))
    m = refused(sel"DBA_RING/QD" => Dict("nst" => 8))
    @test occursin("must be a Symbol", m) && occursin("\"nst\"", m)
    m = refused(sel"DBA_RING/QD" => 8)
    @test occursin("right-hand side", m) && occursin("got 8 of type Int64", m)
    # An eltype-violating value: a BigFloat on an untyped Float64 element is
    # refused by the lattice's eltype tripwire, which the derivation runs again.
    plain = Lattice(BeamLine("PLAIN", DriftSpec(; name = "D", L = 0.5), QuadrupoleSpec(; name = "Q", L = 0.3, k1 = 1.0)))
    m = msg(() -> with_overrides(plain, sel"PLAIN/Q" => (L = big"0.31",)))
    @test occursin("compiles in BigFloat, not the lattice's numeric type Float64", m) && occursin("PLAIN/Q", m)
    @test overrides_at(with_overrides(plain, sel"PLAIN/Q" => (L = 0.31,)), 2) == Dict(:L => 0.31)
    # The machine form's unknown name lists the keys.
    other = Lattice(BeamLine("md5a_OTHER", DriftSpec(; name = "D", numeric_type = Float64, L = 0.5)))
    m = msg(() -> with_overrides(Machine("md5a_M"; lattices = (source, other)), :NOPE, sel"DBA_RING/QD" => (nst = 8,)))
    @test startswith(m, "ArgumentError: with_overrides(\"md5a_M\"):") && occursin("no lattice named \"NOPE\"", m) && occursin("\"DBA_RING\", \"md5a_OTHER\"", m)
    # Nothing above touched the source.
    @test all(isempty(overrides_at(source, i)) for i in 1:7)
end
@testset "Machine description: the derived lattice's snapshot shows the overrides as placement data" begin
    # The DBA ring by hand (the stage-2 declarations); the variant moves QD[2].
    @knob md5a_ring.qf_k1 = 1.5
    ref = ReferenceParticle(; charge = 1, mc2 = PMASS_EV, E0 = 3.0e9)
    beta0, gamma0 = reference_beta_gamma(ref)
    QF = QuadrupoleSpec(; name = "QF", numeric_type = Float64, L = 0.35, k1 = @knob_expr(md5a_ring.qf_k1), nst = 4, integrator_order = 4)
    QD = QuadrupoleSpec(; name = "QD", numeric_type = Float64, L = 0.25, kn = (0.0, -1.1), nst = 4, integrator_order = 4)
    D = DriftSpec(; name = "D", numeric_type = Float64, L = 0.6)
    BEND = SBendSpec(; name = "BEND", numeric_type = Float64, L = 1.0, h = 0.2, b0 = 0.2, nst = 4, integrator_order = 4)
    RF = ThinRFCavitySpec(400.0e6; name = "RF", numeric_type = Float64, strength = 0.02, gamma0)
    source = Lattice(BeamLine("DBA_RING", QD, D, BEND, D, QF, D, BEND, D, QD, RF); knob_root = :md5a_ring)    # a lattice reference until API migration stage 4C
    moved = sel"DBA_RING/QD[2]" => (kn = (0.0, -1.2), nst = 8)
    variant = with_overrides(source, moved)
    # The text: the overrides as placement data on the selected member only, by
    # key in sorted order; the source's text has none.
    text = machine_toml(Machine(variant))
    @test occursin("  { ref = \"QD\", path = \"DBA_RING/QD[2]\", overrides = { kn = [0.0, -1.2], nst = 8 } },\n", text)
    @test occursin("  { ref = \"QD\", path = \"DBA_RING/QD\" },\n", text) && count("overrides = {", text) == 1
    @test !occursin("overrides", machine_toml(Machine(source)))
    mktempdir() do dir
        path = joinpath(dir, "variant.toml")
        write_machine(path, variant)
        back = read_machine(path)
        @test back isa Machine && back == Machine(variant) && back[:DBA_RING] == variant
        @test back[:DBA_RING] != source && getfield(line_entries(back[:DBA_RING].line)[9], :overrides) == Dict(:kn => (0.0, -1.2), :nst => 8)
        # The machine form: the named lattice replaced (by Symbol or String), the
        # other lattice kept as the same object, the name keyword, and the source
        # machine's lattice still without overrides; its snapshot round-trips.
        other = Lattice(BeamLine("md5a_OTHER", DriftSpec(; name = "D", numeric_type = Float64, L = 0.5)))
        mach = Machine("md5a_M"; lattices = (source, other))
        mv = with_overrides(mach, :DBA_RING, moved; name = "md5a_MV")
        @test mv isa Machine && mv.name == "md5a_MV" && keys(mv) == ("DBA_RING", "md5a_OTHER")
        @test mv[:DBA_RING] == variant && mv[:md5a_OTHER] === other && mv.knob_roots == mach.knob_roots
        @test with_overrides(mach, "DBA_RING", moved) == Machine("md5a_M"; lattices = (variant, other))
        @test all(isempty(getfield(e, :overrides)) for e in line_entries(mach[:DBA_RING].line))
        mpath = joinpath(dir, "machine.toml")
        write_machine(mpath, mv)
        @test read_machine(mpath) == mv
    end
end
# [MD5-B] Machine description stage 5, unit B: the neighbour audit's fixes in the lattice, machine,
# codec and task-constructor layer, each with its regression test.

@testset "Machine description audit: a placement override on a hook or marker placement is refused by name on every route" begin
    # Stage-3 lead, confirmed by measurement (unit B, 2026-11-25): `entry.name = "x"` on a
    # placement whose spec is an in-line hook or a collision marker was STORED (no guard
    # named it), bumped the spec epoch, and was never read -- the compile walk hands the
    # hook or marker itself to the run (`_append_runtime_line!`, `_append_strong_strong_line!`
    # unwrap the placement), so the compiled schedule stayed the spec's -- and the snapshot
    # wrote it and read it back. Three routes, one refusal: `setproperty!(::LineEntry, ...)`
    # (the guard family), the writer (a hand-built entry) and the reader (an edited text).
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    d = DriftSpec(; name="D", L=0.5)
    qf = QuadrupoleSpec(; name="QF", L=0.3, k1=1.2)
    obs = ScheduledObserver(MomentObserver(; name="md5b_hook"), EveryNSteps(step=2))
    ip = StrongStrongCollision(:md5b_ip)
    line = BeamLine("K", d, obs, qf, ip)
    entries = line_entries(line)
    @test getfield(entries[2], :spec) === obs && getfield(entries[4], :spec) === ip
    epoch0 = O._spec_epoch()
    for (entry, tname) in ((entries[2], "ScheduledObserver"), (entries[4], "StrongStrongCollision"))
        m = msg(() -> (entry.name = "x"))
        @test occursin("`name` cannot be overridden on this placement", m) && occursin(tname, m) &&
              occursin("Configure the object at its construction", m)
        @test isempty(getfield(entry, :overrides))
    end
    # A refused assignment leaves the spec epoch alone (no task recompiles for nothing);
    # anti-vacuity: an element placement still takes the key, stored, epoch bumped.
    @test O._spec_epoch() == epoch0
    entries[3].x_offset = 1.0e-3
    @test getfield(entries[3], :overrides) == Dict(:x_offset => 1.0e-3) && O._spec_epoch() == epoch0 + 1
    # A hand-built hook placement carrying an override is refused at the `LineEntry` door
    # (the one guard list, plan step 5b); the writer refuses one made past every door (the
    # raw override table, the one way left to make one), never printing it as placement data.
    let m = msg(() -> O.LineEntry(obs, [("K", 1), ("SCHEDULEDOBSERVER", 1)], Set{Symbol}(), Dict{Symbol,Any}(:name => "x")))
        @test occursin("`name` cannot be overridden on this placement", m) && occursin("ScheduledObserver", m)
    end
    handline = BeamLine(; name="K", entries=[entries[1], O.LineEntry(obs, [("K", 1), ("SCHEDULEDOBSERVER", 1)]), entries[3]])
    getfield(line_entries(handline)[2], :overrides)[:name] = "x"
    let m = msg(() -> machine_toml(Machine(Lattice(handline))))
        @test occursin("machine snapshot: at", m) && occursin("members[2].overrides", m) &&
              occursin("ScheduledObserver", m) && occursin("no compile reads", m)
    end
    # The reader: `overrides` on a hook member is refused by name; the same text without
    # it reads back (anti-vacuity of the edit).
    clean = BeamLine("K", d, obs, qf)
    text = machine_toml(Machine(Lattice(clean)))
    member = "{ ref = \"SCHEDULEDOBSERVER\", path = \"K/SCHEDULEDOBSERVER\" }"
    @test occursin(member, text)
    edited = replace(text, member => "{ ref = \"SCHEDULEDOBSERVER\", path = \"K/SCHEDULEDOBSERVER\", overrides = { name = \"x\" } }")
    let m = msg(() -> parse_machine(edited))
        @test occursin("members[2].overrides", m) && occursin("ScheduledObserver", m) && occursin("Drop `overrides`", m)
    end
    @test length(line_entries(parse_machine(text)[:K].line)) == 3
end
@testset "Machine description audit: StrongStrongTask refuses an unknown keyword by its own name on the line and machine forms" begin
    # Stage-4 lead, measured (unit B, 2026-11-25): since the line form became a wrapper over
    # `_strong_strong_task`, an unknown keyword's `MethodError` named the inner builder
    # (`no method matching _strong_strong_task(::Tuple, ::Tuple, ::Nothing; md5b_bogus=1)`),
    # not the constructor the caller wrote; the two machine forms forwarded the same way.
    # Now every public form refuses by name first, listing the keywords it takes -- a roster
    # read from the builder's method (`Base.kwarg_decl`), never hand-copied -- the retired
    # keywords included since each throws its own message naming the replacement.
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    ip = StrongStrongCollision(:md5b_kw)
    l6a = Linear6DSpec(; beta1=(0.55, 0.056, 12.7), dmu=2pi .* (0.08, 0.14, -0.069))
    l6b = Linear6DSpec(; beta1=(0.8, 0.072, 90.9), dmu=2pi .* (0.228, 0.210, -0.01))
    la = Lattice(BeamLine("md5b_KA", ip, l6a))
    lb = Lattice(BeamLine("md5b_KB", ip, l6b))
    machine = Machine("md5b_KM"; lattices=(la, lb))
    forms = (() -> StrongStrongTask((ip, l6a), (ip, l6b); md5b_bogus=1),
             () -> StrongStrongTask(la, lb; md5b_bogus=1))
    for f in forms
        m = msg(f)
        @test startswith(m, "ArgumentError: StrongStrongTask: unknown keyword `md5b_bogus`")
        @test !occursin("_strong_strong_task", m) && occursin("policy", m) && occursin("artifact", m)
    end
    # The Machine forms were removed in API migration stage 7 (ruling 46): they refuse as forms, whatever
    # keywords they are given, before any keyword roster is consulted.
    for f in (() -> StrongStrongTask(machine, :md5b_KA, :md5b_KB; md5b_bogus=1), () -> StrongStrongTask(machine; md5b_bogus=1))
        m = msg(f)
        @test startswith(m, "ArgumentError: StrongStrongTask(machine") && occursin("API migration stage 7", m)
    end
    # The roster is the builder's own keyword list; a known keyword still passes every form
    # (anti-vacuity), and a retired one still throws its own precise message, not this one.
    roster = O._STRONG_STRONG_KEYWORDS
    @test roster == Tuple(Base.kwarg_decl(only(methods(O._strong_strong_task)))) &&
          :policy in roster && :record_turn_times in roster && !(:md5b_bogus in roster)
    @test StrongStrongTask(machine[:md5b_KA], machine[:md5b_KB]; machine=machine, policy=CPUThreadsExecutionPolicy()).machine === machine
    let m = msg(() -> StrongStrongTask(la, lb; seed=1))
        @test occursin("seed keyword was retired", m) && !occursin("unknown keyword", m)
    end
end
@testset "Machine description audit: every tracking method and enum of the module is a registered snapshot object type" begin
    # src/lattice/toml.jl registers the tracking-method singletons and the module's enums by
    # `subtypes` at ITS include time (before the tasks), and the stage-4 tripwire's roster
    # derives observers, schedules, actions, solvers, rules and option types but neither
    # methods nor enums (an `Enum` is not a struct type), so a method or an enum defined
    # later in the include order would be missing until a write refused it by name.
    # Derived here at test time from the type tree; the injection arm shows the check
    # discriminates (unit B, 2026-11-25).
    O = Octopus
    registered(types) = all(get(O._TOML_OBJECT_TYPES, string(nameof(T)), nothing) === T for T in types)
    methods_ = O._concrete_octopus_subtypes(O.AbstractTrackingMethod)
    enums = [T for T in O.subtypes(Enum) if parentmodule(T) === O]
    @test length(methods_) >= 3 && length(enums) >= 1 && registered(methods_) && registered(enums)
    T0 = first(methods_)
    k0 = string(nameof(T0))
    delete!(O._TOML_OBJECT_TYPES, k0)
    @test !registered(methods_)
    O._TOML_OBJECT_TYPES[k0] = T0
    @test registered(methods_)
end
@testset "Machine description audit: an undeclared placement override key is refused by name where the spec route refuses it and is never written" begin
    # Unit A's lead (b), measured (unit B, 2026-11-25): `qf.bogus = 1` on the SPEC is refused by
    # name (`element kind :quadrupole has no parameter bogus; valid parameters: ...`), while
    # `line[1].bogus = 1` on the PLACEMENT was stored, read by nothing (the compile warned
    # "stored as descriptive metadata only"), written by the snapshot as
    # `overrides = { bogus = 1 }` and REFUSED by the reader (`unknown override key "bogus"`):
    # a snapshot that could not be read back. The placement route then mirrored the spec
    # route's check (the kind's declared parameters, the placement keys, a key the spec
    # already stores); since plan step 6 (the owner's answer 9) every placement route runs ONE
    # declared-key rule, the snapshot codec's table, so a key the spec stores as metadata is
    # refused on a placement too. The writer refuses an undeclared override key by name as the
    # element table refuses an undeclared stored key.
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    qf = QuadrupoleSpec(; name="QF", L=0.3, k1=1.2)
    d = DriftSpec(; name="D", L=0.5)
    line = BeamLine("U", qf, d)
    spec_msg = msg(() -> (QuadrupoleSpec(; name="QF2", L=0.3, k1=1.2).bogus = 1))
    @test startswith(spec_msg, "ArgumentError: element kind :quadrupole has no parameter bogus")
    let m = msg(() -> (line[1].bogus = 1))
        @test occursin("`bogus` is not a parameter the kind :quadrupole declares", m) &&
              occursin("its declared keys are", m) && occursin("placement U/QF", m)
        @test isempty(getfield(line[1], :overrides))
    end
    # A declared parameter and a placement key are accepted; a key the spec stores through
    # `set_param!` is refused on the placement (plan step 6, the owner's answer 9), where it
    # was accepted until then.
    line[1].L = 0.31
    line[1].x_offset = 1.0e-3
    noted = QuadrupoleSpec(; name="QN", L=0.3, k1=1.2)
    set_param!(noted, :note, "cryostat A")
    nline = BeamLine("N", noted, d)
    @test occursin("`note` is not a parameter the kind :quadrupole declares", msg(() -> (nline[1].note = "cryostat B")))
    @test getfield(line[1], :overrides) == Dict(:L => 0.31, :x_offset => 1.0e-3) &&
          isempty(getfield(nline[1], :overrides))
    # The writer: a placement carrying an undeclared override put past every door (the raw
    # table; the hand-built `LineEntry` refuses it since plan step 6) is refused by name (the
    # reader would refuse it); the reader's refusal stands, at its location.
    @test occursin("`bogus` is not a parameter", msg(() -> O.LineEntry(qf, [("U", 1), ("QF", 1)], Set{Symbol}(),
                                                                          Dict{Symbol,Any}(:bogus => 1))))
    hlat = Lattice(BeamLine("U", qf, d))
    getfield(line_entries(hlat.line)[1], :overrides)[:bogus] = 1
    let m = msg(() -> machine_toml(Machine(hlat)))
        @test occursin("members[1].overrides.bogus", m) && occursin("not declared by the kind :quadrupole", m) &&
              occursin("its declared keys are", m)
    end
    clean = BeamLine("U", qf, d)
    text = machine_toml(Machine(Lattice(clean)))
    member = "{ ref = \"QF\", path = \"U/QF\" }"
    @test occursin(member, text)
    let m = msg(() -> parse_machine(replace(text, member => "{ ref = \"QF\", path = \"U/QF\", overrides = { bogus = 1 } }")))
        @test occursin("members[1].overrides.bogus", m) && occursin("`bogus` is not a parameter the kind :quadrupole declares", m)
    end
    @test parse_machine(replace(text, member => "{ ref = \"QF\", path = \"U/QF\", overrides = { L = 0.31 } }")) isa Machine
end
# [MD5-C] Machine description stage 5, unit C: the neighbour audit's fixes in the artifact, observer,
# schedule and solver layer, each with its regression test.

@testset "Machine description audit: AtTurns compares by its set, so independently built solvers scheduling the same turns pair" begin
    # Lead C-1 of the stage-5 neighbour audit (carried by the stage-4 record): `AtTurns`
    # holds a `Set{Int}`, and a struct with a mutable field compares by identity unless
    # it defines `==`, so two `AtTurns(Set([1, 2]))` built separately were unequal,
    # `solver_configuration` of two solvers scheduling luminosity on them compared
    # unequal, and `_collision_solver` refused two lines built independently with equal
    # configurations. The precedent is `LongitudinalSlicing`'s `==`/`isequal`/`hash`
    # over its positions vector (src/tasks/strongstrong/interface.jl).
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    a, b = AtTurns(Set([1, 2])), AtTurns(Set([1, 2]))
    @test a !== b && a == b && isequal(a, b) && hash(a) == hash(b)
    @test AtTurns([2, 1]) == a && length(Set([a, b, AtTurns([2, 1])])) == 1
    @test a != AtTurns(Set([1, 3])) && a != AtTurns(Int[]) && hash(a) != hash(AtTurns(Set([1, 3])))   # anti-vacuity
    # The other schedules were value-equal already (Int fields, a singleton); a schedule of
    # another type is never equal to an AtTurns.
    @test EveryNSteps(step=2) == EveryNSteps(step=2) && AlwaysSchedule() == AlwaysSchedule() && a != AlwaysSchedule()
    s1 = GaussianPoissonSolver(luminosity_schedule=AtTurns(Set([1, 2])))
    s2 = GaussianPoissonSolver(luminosity_schedule=AtTurns(Set([1, 2])))
    @test s1 !== s2 && solver_configuration(s1) == solver_configuration(s2)
    @test solver_configuration(s1) != solver_configuration(GaussianPoissonSolver(luminosity_schedule=AtTurns(Set([1, 3]))))
    ip1 = StrongStrongCollision(:md5c_ip; poisson_solver=s1)
    ip2 = StrongStrongCollision(:md5c_ip; poisson_solver=s2)
    task = StrongStrongTask((ip1, DriftSpec(L=1.0)), (ip2, DriftSpec(L=1.0)))
    @test O._collision_solver(task, ip1, ip2) === s1                       # paired: line 1's solver, as for one object
    # A genuine mismatch of the schedule still refuses by name.
    ip3 = StrongStrongCollision(:md5c_ip; poisson_solver=GaussianPoissonSolver(luminosity_schedule=AtTurns(Set([1, 3]))))
    @test occursin("different Poisson solver configurations", msg(() -> O._collision_solver(task, ip1, ip3)))
    # The PIC solver pairs by the same comparison.
    p1, p2 = PICPoissonSolver(luminosity_schedule=AtTurns([3])), PICPoissonSolver(luminosity_schedule=AtTurns([3]))
    @test O._collision_solver(task, StrongStrongCollision(:md5c_ip; poisson_solver=p1),
                              StrongStrongCollision(:md5c_ip; poisson_solver=p2)) === p1
end
@testset "Machine description audit: a lattice whose observers have run is still equal to its pristine twin" begin
    # Lead C-2 of the stage-5 neighbour audit (carried by the stage-4 record): the
    # artifact-view observers keep run state in the object (a `MomentObserver`'s row
    # buffer, record count and artifact handle, a `BPMObserver`'s readings, a
    # `CoordinateSnapshotObserver`'s handle), and `Lattice`'s structural equality
    # walked every field, so a lattice that had run through a `TrackingTask` was no
    # longer `==` the same description built again. The walker compares an observer
    # with an option schema by its configuration view, the schema's values (what the
    # snapshot writes for it, design D6), and an observer without one by its fields.
    # (The lattices carried a reference until API migration stage 4C; nothing here read it.)
    rep() = Phase6DRep([1.0e-4, -2.0e-4], [0.0, 1.0e-5], [1.0e-4, 0.0], [0.0, 0.0], [0.0, 1.0e-3], [0.0, 0.0])
    mk(; name="md5c_eq", moments=("m100000", "m001000")) = Lattice(BeamLine("EQ", DriftSpec(L=1.0),
        ScheduledObserver(MomentObserver(; name=name, moments=moments), EveryNSteps()),
        ScheduledObserver(BPMObserver("md5c_eqbpm"; rng_id=0x6d35c0002), EveryNSteps()),
        ScheduledObserver(CoordinateSnapshotObserver(; name="md5c_eqsnap"), AtTurns([0]))))
    la, lb = mk(), mk()
    @test la == lb && hash(la) == hash(lb)
    task = TrackingTask(la; artifact=RunArtifact(; storage=:memory))
    execute!(task, rep(); turns=2)
    moments = getfield(line_entries(la)[2], :spec).observer
    bpm = getfield(line_entries(la)[3], :spec).observer
    @test moments.record_count == 2 && moments.artifact_ref !== nothing && bpm.turns == [0, 1]   # the run's state is in the objects
    @test la == lb && Machine(la) == Machine(lb) && task.machine == Machine(lb)
    # Anti-vacuity: the configuration view still decides -- another selection, another name.
    @test la != mk(moments=("m100000",)) && la != mk(name="md5c_eq2")
    # An observer type without an option schema (a user's) keeps the field walk, run
    # state included: the suite's TestTurnObserver records the turns it saw.
    ta, tb = TestTurnObserver(Int[]), TestTurnObserver(Int[])
    mkt(o) = Lattice(BeamLine("EQT", DriftSpec(L=1.0), ScheduledObserver(o, EveryNSteps())))
    @test mkt(ta) == mkt(tb)
    execute!(TrackingTask(mkt(ta)), rep(); turns=1)
    @test ta.turns == [0] && mkt(ta) != mkt(tb)
end
@testset "Every walker over the line agrees on what a container is" begin
    # Audit part 7, T1/T3/T4/T5: `_append_runtime_line!` walked nested vectors
    # and `LineEntry` placements while the sizing, arc-length, knob and
    # contract walks each missed one of them. The worst consequence was T3: an
    # aperture inside a nested vector was bound with a lattice-order id but not
    # counted when sizing `counts`, so its kill was an unchecked write past the
    # end of the vector -- and the summary reported the collimation as
    # `unattributed`. Each assertion below fails on the pre-fix code.

    # T3: the sizing walk sees a vector-nested aperture.
    nested = (DriftSpec(L=1.0), ApertureSpec(x_limit=2.0e-3, name="TOP"),
              [DriftSpec(L=2.5), ApertureSpec(y_limit=1.0e-3, name="NESTED")],
              DriftSpec(L=0.5))
    task = TrackingTask(nested)
    @test length(Octopus._aperture_specs(task.elements)) == 2
    rep = Phase6DRep([1.0e-3, 5.0e-3, 0.0, 0.0], zeros(4),
                     [0.0, 0.0, 4.0e-3, 0.0], zeros(4), zeros(4), zeros(4))
    allow_lost_particles(; enabled=true) do
        execute!(task, rep; turns=1)
    end
    @test loss_counts(loss_record(task)) == [1, 1]
    let s = loss_summary(rep, task)
        @test s.unattributed == 0
        @test s.names == ["TOP", "NESTED"]
        @test s.by_aperture == [1, 1]
    end

    # 2026-08-05_b audit, U15-5: `LossRecord`'s own docstring says "one per
    # BEAM", but the reuse test compared only shape -- count length, backend,
    # slot eltype, slot width -- so a second beam of the same size inherited the
    # first beam's cumulative counters and per-particle slots. Measured: after a
    # run that lost one particle, a second `execute!` on a PRISTINE two-particle
    # rep reported dead=0, logged=1, unattributed=-1 and warned "particles were
    # lost with no aperture responsible" for a beam that lost nothing.
    let t2 = TrackingTask(BeamLine("L", ApertureSpec(x_limit=1.0e-3, y_limit=1.0e-3, name="C"))),
        mk(xs) = Phase6DRep(collect(xs), zeros(length(xs)), zeros(length(xs)),
                            zeros(length(xs)), zeros(length(xs)), zeros(length(xs)))
        r1 = mk([5.0e-3, 0.0])
        allow_lost_particles(; enabled=true) do; execute!(t2, r1; turns=1) end
        rec1 = loss_record(t2)
        @test loss_counts(rec1) == [1]
        r2 = mk([0.0, 0.0])                       # pristine: nothing to lose
        allow_lost_particles(; enabled=true) do; execute!(t2, r2; turns=1) end
        @test loss_record(t2) !== rec1            # a different beam, a different record
        @test loss_counts(loss_record(t2)) == [0]
        @test loss_summary(r2, t2).unattributed == 0   # was -1
        # Counts must still ACCUMULATE across turns of the SAME beam, which is
        # what stepping one turn at a time relies on -- the discriminator is the
        # beam's identity, not the counter state.
        rec2 = loss_record(t2)
        allow_lost_particles(; enabled=true) do; execute!(t2, r2; turns=1) end
        @test loss_record(t2) === rec2
    end

    # 2026-08-05_b audit, U13-5: a knob-valued `:L` made every arc-length walk
    # over UNRESOLVED specs throw, because `Float64(::AbstractKnobExpression)`
    # raises the directed eager-conversion error. The walk that mattered runs
    # in the loss-file rewrite (then `_write_task_loss_log`, today the
    # artifact's /losses write), i.e. AFTER all tracking has finished, so a
    # run with a loss file requested tracked to completion and then died at
    # the reporting step. Knob-driven lengths are a documented first-class
    # feature.
    let
        reset_knobs!()
        @knob t_len.d = 0.5
        kdrift = ElementSpec{:drift}(; L = @knob_expr(t_len.d),
                                     tracking_method = Symplectic6DMap())
        kap = ApertureSpec(shape=:rectangle, x_limit=1.5e-3, y_limit=1.0, name="COLL")
        # Not merely non-throwing: the position must be the knob's VALUE, and
        # must follow it when the knob moves.
        @test Octopus._aperture_s_positions((kdrift, kap)) == [0.5]
        set_knob!("t_len.d", 1.25)
        @test Octopus._aperture_s_positions((kdrift, kap)) == [1.25]
        reset_knobs!()
    end

    # T4: elements inside the vector advance arc length.
    @test Octopus._aperture_s_positions(nested) == [1.0, 3.5]

    # T1: a knob assignment reaches a task built from a BeamLine. The tuple
    # twin of this test lives in the knob testset; before the fix the tuple
    # task recompiled and this one silently kept tracking the old value.
    @knob walker_knob = 0.25
    kspec = ElementSpec{:crab_dispersion}(; zeta1=@knob_expr(walker_knob),
        zeta2=0.0, zeta3=0.0, zeta4=0.0, tracking_method=Symplectic6DMap())
    bl_task = TrackingTask(BeamLine("KNOBLINE", kspec);
                           policy=CPUThreadsExecutionPolicy(threads=1))
    @test Octopus._has_knob_parameters(bl_task.elements)
    runbl() = (r = Phase6DRep([1e-4], [0.0], [0.0], [0.0], [1e-3], [0.0]);
               execute!(bl_task, r; turns=1); r.x[1])
    @test runbl() == 1e-4 + 0.25 * 1e-3
    set_knob!(:walker_knob, 0.5)
    @test runbl() == 1e-4 + 0.5 * 1e-3
    # A line kept whole (own state) is knob-dependent through its placements;
    # a knob-free line is not, or every line task would recompile every turn.
    @test Octopus._has_knob_parameters(BeamLine("CRYO", kspec; x_offset=1.0e-4))
    @test !Octopus._has_knob_parameters(BeamLine("PLAIN", DriftSpec(L=1.0)))

    # T5: contracts and analyses reach a BeamLine task and a nested vector.
    qspec = ElementSpec{:quadrupole}(; L=0.4, nst=4, kn=(0.0, 0.1))
    tuple_task = TrackingTask((qspec,))
    @test !isempty(tuple_task.contracts)
    @test TrackingTask(BeamLine("Q", qspec)).contracts == tuple_task.contracts
    @test TrackingTask(BeamLine("Q", qspec)).analyses == tuple_task.analyses
    @test TrackingTask((DriftSpec(L=1.0), [qspec])).contracts == tuple_task.contracts

    # 2026-10-18 comprehensive audit, F-75 (fix batch 3, unit F): a
    # hook-bearing placement. The compile walk (`_append_runtime_line!`)
    # routes a `LineEntry` whose spec is a hook to the hook path; the arc walk
    # (`_collect_spec_s!`) advanced past it without forwarding, so the probe
    # arm never saw a hook placed through `BeamLine`, and every probe view of
    # a `BeamLine`-built lattice was written without its `s` (probe map size
    # 0 against 1 for the same line as a flat tuple; probe_u12.jl P4).
    let hook = ScheduledObserver(MomentObserver(; name="m", orders=1)),
        flat = (DriftSpec(L=1.0), hook, DriftSpec(L=2.0)),
        placed = Octopus._element_tuple(BeamLine("RING", DriftSpec(L=1.0), hook, DriftSpec(L=2.0)))
        @test all(e -> e isa Octopus.LineEntry, placed)
        mflat, mline = Octopus._line_probe_s_map(flat), Octopus._line_probe_s_map(placed)
        @test length(mline) == length(mflat) == 1              # was 0 against 1
        @test mline[hook.observer] == mflat[hook.observer] == 1.0
        # A hook still advances nothing, through either container ...
        ap = ApertureSpec(x_limit=1.0e-3, name="A")
        @test Octopus._aperture_s_positions((DriftSpec(L=1.0), hook, ap)) ==
              Octopus._aperture_s_positions(Octopus._element_tuple(BeamLine("R2", DriftSpec(L=1.0), hook, ap))) ==
              [1.0]
        # ... and the compile walk builds the same entries either way.
        @test map(typeof, Octopus._runtime_line_entries(flat)) ==
              map(typeof, Octopus._runtime_line_entries(placed))
        # End to end: the probe view of a BeamLine-built task carries its arc position.
        path = tempname() * ".h5"
        task = TrackingTask(BeamLine("RING", DriftSpec(L=1.0), hook, DriftSpec(L=2.0)); artifact=path)
        execute!(task, Phase6DRep([1e-4], [0.0], [0.0], [0.0], [0.0], [0.0]); turns=1)
        @test read(TaskOutput(path), :moments; name="m").s == 1.0   # was nothing
        rm(path; force=true)
    end

    # F-81 (= F-240): a hook inside a line that compiles WHOLE -- an own-state
    # line placed bare, a line nested in a tuple, an own-state line inside a
    # line -- is refused by name (the bare own-state line at construction, the
    # rest at the compile walk, before any turn runs), where the first
    # `execute!` died with a raw `MethodError: no method matching
    # compile_runtime(::ScheduledObserver{...})` (probe_u12.jl P1): the
    # design's "no in-line hooks inside a composite assembly"
    # (docs/theory/beam_line_composition.md), now said by the code.
    let hook = ScheduledObserver(MomentObserver(; name="inner", orders=1)),
        d1 = DriftSpec(L=1.0), d2 = DriftSpec(L=2.0),
        rep() = Phase6DRep([1e-4], [0.0], [0.0], [0.0], [0.0], [0.0]),
        said(f) = (e = try f(); nothing catch err; err end;
                   e isa ArgumentError ? sprint(showerror, e) : "")
        own = said(() -> TrackingTask(BeamLine("CRYO", d1, hook, d2; x_offset=1.0e-4)))
        @test occursin("\"CRYO\"", own) && occursin("x_offset", own)
        @test occursin("ScheduledObserver(MomentObserver) at CRYO/SCHEDULEDOBSERVER", own)   # `entry_path`
        @test occursin("CompositeLine", own) && occursin("bare", own)
        nested = TrackingTask((BeamLine("RING", d1, hook, d2),))      # kept whole by the tuple
        @test occursin("\"RING\"", said(() -> execute!(nested, rep(); turns=1)))
        @test nested.next_turn[] == 0
        outer = TrackingTask(BeamLine("OUTER", d1, BeamLine("CRYO", d1, hook, d2; x_offset=1.0e-4)))
        @test occursin("\"CRYO\"", said(() -> execute!(outer, rep(); turns=1)))     # the sub-line kept whole
        # The hook test is the compile walk's own: a bare observer is a hook too.
        @test occursin("MomentObserver at", said(() -> Octopus._runtime_line_entries(
            (BeamLine("BARE", d1, MomentObserver(; name="bare", orders=1), d2),))))
        # The dissolving form, the documented one, compiles (and ran end to end above).
        @test Octopus._runtime_line_entries(Octopus._element_tuple(BeamLine("RING", d1, hook, d2))) isa Tuple
    end
end
# [MD2-B] Machine description stage 2, unit B: the @elements and @element block macro,
# its expansion fixtures and the registry-derived kind tripwire.

@testset "Machine description: @elements expands kind calls onto the friendly constructors" begin
    # The block macro is a syntactic map from kind names onto the friendly
    # constructors (design D9). Each fixture is checked on the Expr the macro
    # returns, expanded one level (inner macros such as @knob stay as written)
    # with line numbers stripped, so this tests the rewriting itself and not
    # what the constructors then do with the values.
    expand(ex) = Base.remove_linenums!(macroexpand(@__MODULE__, ex; recursive=false))
    single(ex) = only(expand(ex).args)
    kws(call) = [(e.args[1], e.args[2]) for e in call.args[2].args]   # the `;` block, in order
    refusal(ex) = try
        macroexpand(@__MODULE__, ex; recursive=false)
        "no refusal"
    catch err
        sprint(showerror, err isa LoadError ? err.error : err)
    end

    # Rules 1 and 3: the binding is the default name, the header the numeric
    # type; the constructor is spliced as the object, not as a name to import.
    let st = single(:(@elements Float32 begin QF = quadrupole(L = 0.35, k1 = 1.5) end))
        @test st.head === :(=) && st.args[1] === :QF
        call = st.args[2]
        @test call.args[1] === QuadrupoleSpec
        @test kws(call) == [(:name, "QF"), (:numeric_type, :Float32), (:L, 0.35), (:k1, 1.5)]
        @test length(call.args) == 2                        # no positional argument
    end
    # An explicit name wins (an imported name is not a Julia identifier); so
    # does an explicit numeric_type on one call.
    let call = single(:(@elements Float32 begin MQ = quadrupole(L = 0.1, name = "MQXA.1L5") end)).args[2]
        @test kws(call) == [(:numeric_type, :Float32), (:L, 0.1), (:name, "MQXA.1L5")]
    end
    let call = single(:(@elements Float32 begin Q = quadrupole(L = 0.1, numeric_type = Float64) end)).args[2]
        @test kws(call) == [(:name, "Q"), (:L, 0.1), (:numeric_type, :Float64)]
    end
    # No header: Float64. A positional argument (the cavity's frequency) stays in place.
    let call = single(:(@elements begin
                RF = thin_rf_cavity(400.0e6; strength = 0.02, gamma0 = 3.2)
            end)).args[2]
        @test call.args[1] === ThinRFCavitySpec
        @test call.args[3] == 400.0e6 && length(call.args) == 3
        @test kws(call) == [(:name, "RF"), (:numeric_type, :Float64),
                            (:strength, 0.02), (:gamma0, 3.2)]
    end
    # Rule 2: a line is BeamLine(name, children...; kws...) with no numeric_type;
    # an explicit name goes first; a nested line child gets the default name "line".
    @test single(:(@elements begin RING = line(QF, D, QD) end)) == :(RING = $BeamLine("RING", QF, D, QD))
    @test single(:(@elements begin A = line(QF; name = "ARC") end)) == :(A = $BeamLine("ARC", QF))
    @test single(:(@elements begin N = line(line(QF, D), QD; tags = (:a,)) end)) ==
          :(N = $BeamLine("N", $BeamLine("line", QF, D), QD; tags = (:a,)))
    # Rule 5: anything whose head is not a registered kind name is untouched.
    let src = quote
            X = helper(1, 2)
            C = ThinCrabCavitySpec{1}(400.0e6; strengthX = (0.1,))
            P = LinearOptics(; beta = (1.0, 1.0, 1.0))
            @knob md2b_ring.k1 = 1.5
            beta0, gamma0 = reference_beta_gamma(3.0e9, PMASS_EV)
        end
        expected = Base.remove_linenums!(deepcopy(src))
        @test length(expected.args) == 5
        @test expand(:(@elements $src)) == expected
    end
    # Statement forms: a bare call gets no name; `const` and a docstring are kept.
    @test single(:(@elements begin quadrupole(L = 0.1) end)) ==
          :($QuadrupoleSpec(; numeric_type = Float64, L = 0.1))
    @test single(:(@elements begin const CQ = quadrupole(L = 0.1) end)) ==
          :(const CQ = $QuadrupoleSpec(; name = "CQ", numeric_type = Float64, L = 0.1))
    let st = single(:(@elements begin
                "a doc"
                DQ = quadrupole(L = 0.1)
            end))
        @test st.head === :macrocall && st.args[1] == GlobalRef(Core, Symbol("@doc")) && st.args[3] == "a doc"
        @test st.args[4] == :(DQ = $QuadrupoleSpec(; name = "DQ", numeric_type = Float64, L = 0.1))
    end
    # Shapes: an empty block is allowed; everything else is refused by name.
    @test expand(:(@elements begin end)) == Expr(:block)
    @test occursin("one or two arguments", refusal(:(@elements 1 2 3)))
    let msg = refusal(:(@elements x))
        @test occursin("begin ... end", msg) && occursin("`x`", msg)
    end
    let msg = refusal(:(@elements 1 begin end))
        @test occursin("type expression", msg) && occursin("`1`", msg)
    end
    @test occursin("@elements", refusal(:(@element begin end)))
    # The single form, with and without the header.
    @test expand(:(@element Float32 QF = quadrupole(L = 0.35))) ==
          :(QF = $QuadrupoleSpec(; name = "QF", numeric_type = Float32, L = 0.35))
    @test expand(:(@element quadrupole(L = 0.35))) == :($QuadrupoleSpec(; numeric_type = Float64, L = 0.35))
    # Rule 5, the reserved positions (review finding F6): a kind call anywhere
    # the block does not rewrite -- a keyword value, a function body, a
    # `repeat` call, a tuple assignment, through `const` and the single form --
    # is refused at expansion, by name, with both remedies, instead of failing
    # at run time as `UndefVarError: marker` (or binding to a caller's variable).
    for (src, kind, spelled) in ((:(D = drift(L = 0.1, meta = marker())), "marker", "MarkerSpec(...)"),
                                 (:(cell(k) = line(quadrupole(k1 = k), D)), "line", "BeamLine(...)"),
                                 (:(R = repeat(line(QF, D), 4)), "line", "BeamLine(...)"),
                                 (:(A, B = drift(L = 1.0), drift(L = 2.0)), "drift", "DriftSpec(...)"),
                                 (:(const D = drift(L = 0.1, meta = marker())), "marker", "MarkerSpec(...)"))
        msg = refusal(:(@elements begin $src end))
        @test occursin("@elements: `$kind(...)` sits at a position the block does not rewrite", msg)
        @test occursin("Bind it at the top level first", msg) && occursin("constructor (`$spelled`)", msg)
    end
    @test occursin("`marker(...)`", refusal(:(@element D = drift(L = 0.1, meta = marker()))))
    # The walk looks through the docstring wrapper.
    @test occursin("`marker(...)`", refusal(:(@elements begin
                "a doc"
                D = drift(L = 0.1, meta = marker())
            end)))
    # A kind call inside a tuple or vector literal given as a positional child
    # IS a rewritten position: the inner call becomes the constructor object,
    # nameless, and the literal keeps its shape.
    @test single(:(@elements begin L = line((quadrupole(L = 0.1), D)) end)) ==
          :(L = $BeamLine("L", ($QuadrupoleSpec(; numeric_type = Float64, L = 0.1), D)))
    @test single(:(@elements begin V = line([QF, drift(L = 0.6)]) end)) ==
          :(V = $BeamLine("V", [QF, $DriftSpec(; numeric_type = Float64, L = 0.6)]))
    # A kind name inside another macro's call is that macro's business: the
    # macrocall is skipped by the tripwire and stays as written.
    let call = single(:(@elements begin Q = quadrupole(L = 0.1, k1 = @knob_expr(marker(md2b_ring.k1))) end)).args[2]
        @test call.args[1] === QuadrupoleSpec
        @test kws(call)[end][1] === :k1 && kws(call)[end][2].head === :macrocall
    end
    let src = quote
            @knob md2b_ring.k2 = marker(1)
        end
        @test expand(:(@elements $src)) == Base.remove_linenums!(deepcopy(src))
    end
end
@testset "Machine description: the @elements block builds the hand-written lattice" begin
    # The DBA ring of examples/twiss_dispersion_dba_ring.jl, built by hand with
    # the explicit `name =` and `numeric_type = Float64` the macro emits, and
    # through an @elements block evaluated in a sandbox module that only
    # imports Octopus (the expansion must not depend on the caller's imports;
    # the block's first statement is a tuple assignment that passes through
    # untouched). Element for element the specs are equal, the lines place the
    # same entries, and two turns track bitwise alike.
    beta0, gamma0 = reference_beta_gamma(3.0e9, PMASS_EV)
    QD = QuadrupoleSpec(; name = "QD", numeric_type = Float64, L = 0.25, kn = (0.0, -1.1), nst = 4, integrator_order = 4)
    QF = QuadrupoleSpec(; name = "QF", numeric_type = Float64, L = 0.35, kn = (0.0, 1.5), nst = 4, integrator_order = 4)
    D = DriftSpec(; name = "D", numeric_type = Float64, L = 0.6)
    BEND = SBendSpec(; name = "BEND", numeric_type = Float64, L = 1.0, h = 0.2, b0 = 0.2, nst = 4, integrator_order = 4)
    RF = ThinRFCavitySpec(400.0e6; name = "RF", numeric_type = Float64, strength = 0.02, gamma0)
    hand = BeamLine("RING", QD, D, BEND, D, QF, D, BEND, D, QD, RF)

    m = Module()
    Core.eval(m, :(using Main.Octopus))
    Core.eval(m, :(@elements begin
        beta0, gamma0 = reference_beta_gamma(3.0e9, PMASS_EV)
        QD = quadrupole(L = 0.25, kn = (0.0, -1.1), nst = 4, integrator_order = 4)
        QF = quadrupole(L = 0.35, kn = (0.0, 1.5), nst = 4, integrator_order = 4)
        D = drift(L = 0.6)
        BEND = sbend(L = 1.0, h = 0.2, b0 = 0.2, nst = 4, integrator_order = 4)
        RF = thin_rf_cavity(400.0e6; strength = 0.02, gamma0 = gamma0)
        RING = line(QD, D, BEND, D, QF, D, BEND, D, QD, RF)
    end))
    # Bindings created by eval are read back through eval: the testset body runs
    # in the world age it started in, where they do not exist yet (Julia 1.12).
    built(sym) = Core.eval(m, sym)
    for (a, sym) in ((QD, :QD), (QF, :QF), (D, :D), (BEND, :BEND), (RF, :RF))
        b = built(sym)
        @test Octopus.kind(a) == Octopus.kind(b)
        @test getfield(a, :params) == getfield(b, :params)
    end
    # Anti-vacuity: the params carry the physics, so a changed strength is seen.
    @test getfield(QuadrupoleSpec(; name = "QF", numeric_type = Float64, L = 0.35, kn = (0.0, 1.6),
                                  nst = 4, integrator_order = 4), :params) != getfield(built(:QF), :params)

    ring = built(:RING)
    @test Octopus.kind(ring) == :line && length(ring) == 10
    @test [entry_path(e) for e in Octopus.line_entries(ring)] ==
          [entry_path(e) for e in Octopus.line_entries(hand)]
    @test entry_path(ring[9]) == "RING/QD[2]" && entry_path(ring[10]) == "RING/RF"
    for i in 1:10
        @test getfield(getfield(ring[i], :spec), :params) == getfield(getfield(hand[i], :spec), :params)
    end

    mk() = Phase6DRep([1.0e-3, 2.0e-3], [0.0, 1.0e-4], [0.5e-3, -1.0e-3],
                      [0.0, -1.0e-4], [0.0, 0.0], [1.0e-3, 0.0])
    let a = mk(), b = mk(), c = mk()
        execute!(TrackingTask(hand), a; turns=2)
        execute!(TrackingTask(ring), b; turns=2)
        @test collect(a[1]) == collect(b[1]) && collect(a[2]) == collect(b[2])
        @test collect(a[1]) != collect(c[1])              # the particles moved
    end
end
@testset "Machine description: every registered kind expands through @elements, derived from the registry" begin
    # Derived from ELEMENT_META_BY_KIND, so a kind added later is covered without
    # anyone hand-copying the list (AGENTS.md: derive, add a tripwire). Two arms
    # per kind: the rewriting (the statement rewriter puts the kind's own
    # friendly constructor in the call, with numeric_type for every kind but
    # :line) and the build (the rewritten statement, with the kind's registry
    # example parameters spliced in as literal objects, is evaluated in a
    # sandbox module and yields the kind, the numeric type and the name).
    literal(v) = v isa Union{Symbol,Expr} ? QuoteNode(v) : v
    m = Module()
    Core.eval(m, :(using Main.Octopus))
    expanded = Symbol[]
    built = Symbol[]
    without_ctor = Symbol[]
    kernels = Symbol[]
    for (k, meta) in sort!(collect(Octopus.ELEMENT_META_BY_KIND); by = first)
        if meta.friendly_constructor === nothing
            push!(without_ctor, k)
            continue
        end
        # A stored kernel (`ElementMeta.stored_kernel_of`, the API cleanup's ruling of 2026-12-05): its kind-call is
        # refused by name at the rewrite, the remedy its owner's constructor.
        if meta.stored_kernel_of !== nothing
            msg = try
                Octopus._elements_rewrite_statement(:(X = $k()), :Float64)
                "no refusal"
            catch err
                sprint(showerror, err)
            end
            @test startswith(msg, "ArgumentError: @elements: `$(k)(...)`: ElementSpec{:$(k)} is not a line element")
            push!(kernels, k)
            continue
        end
        st = Octopus._elements_rewrite_statement(:(X = $k()), :Float64)
        call = st.args[2]
        @test st.head === :(=) && call.head === :call && call.args[1] === meta.friendly_constructor
        push!(expanded, k)
        if k === :line
            @test call == Expr(:call, BeamLine, "X")
            @test_skip "line: built by the lattice testset above, not from example params"   # a visible skip, once
            continue
        end
        @test any(e -> e.head === :kw && e.args[1] === :numeric_type && e.args[2] === :Float64, call.args[2].args)
        kw = [Expr(:kw, key, literal(v)) for (key, v) in Octopus.params(meta.example)
              if key ∉ (:numeric_type, :name, :entries)]
        stmt = Octopus._elements_rewrite_statement(Expr(:(=), :X, Expr(:call, k, Expr(:parameters, kw...))), :Float64)
        X = try
            Core.eval(m, stmt)               # the assignment's value is the element
        catch err
            @test "kind $k builds through @elements" == sprint(showerror, err)
            nothing
        end
        X === nothing && continue
        @test Octopus.kind(X) == k
        @test Octopus.numeric_type(X) == Float64
        @test Octopus.getparam(X, :name) == "X"
        push!(built, k)
    end
    @test length(without_ctor) == count(mm -> mm.friendly_constructor === nothing, values(Octopus.ELEMENT_META_BY_KIND))
    @test :line in expanded && length(built) >= 30
    @test !isempty(kernels) && length(expanded) + length(kernels) + length(without_ctor) == length(Octopus.ELEMENT_META_BY_KIND)
end
@testset "Machine description: @elements refuses a kind without a friendly constructor by name" begin
    # Rule 4 through the injectable registry argument: a fake ElementMeta with no
    # friendly constructor, never registered (the suite compares the registry
    # snapshot), seen by the kind lookup and by the statement rewriter.
    fake = Octopus.ElementMeta(; kind = :md2b_fake, spec_type = ElementSpec{:md2b_fake})
    registry = Dict{Symbol,Octopus.ElementMeta}(:md2b_fake => fake)
    @test fake.friendly_constructor === nothing
    msg = try
        Octopus._elements_kind_constructor(:md2b_fake, registry)
        "no refusal"
    catch err
        sprint(showerror, err)
    end
    @test occursin("`md2b_fake`", msg) && occursin("ElementSpec{:md2b_fake}(; ...)", msg)
    # The same refusal reaches a block statement through the rewriter.
    msg2 = try
        Octopus._elements_rewrite_statement(:(X = md2b_fake(L = 0.1)), :Float64; registry)
        "no refusal"
    catch err
        sprint(showerror, err)
    end
    @test occursin("`md2b_fake`", msg2) && occursin("friendly constructor", msg2)
    # Registration alone decides: the fake kind is unknown to the real registry
    # and a real kind to the fake one, and an unknown head passes through.
    @test Octopus._elements_kind_constructor(:md2b_fake) === nothing
    @test Octopus._elements_kind_constructor(:quadrupole, registry) === nothing
    @test Octopus._elements_rewrite_statement(:(X = md2b_fake(L = 0.1)), :Float64) == :(X = md2b_fake(L = 0.1))
end
@testset "Machine description: the @elements block builds tuple and vector children and names a nameless line" begin
    # The stage-2 review's F6 and F7 at run time, in a sandbox module that only
    # imports Octopus: a kind call inside a tuple or vector literal given as a
    # child is rewritten and the line appends its elements (BeamLine's own
    # tuple and vector rule), and a nameless nested line is named "line", so
    # its entries' paths read `N/line/QF`, `N/line[2]/QF` and never the empty
    # segment `N//QF` an empty name produced before the fix.
    m = Module()
    Core.eval(m, :(using Main.Octopus))
    Core.eval(m, :(@elements Float32 begin
        QF = quadrupole(L = 0.35, k1 = 1.5)
        D = drift(L = 0.6)
        TUP = line((quadrupole(L = 0.1), D))
        VEC = line([QF, drift(L = 0.7)])
        N = line(line(QF, D), line(QF, D))
    end))
    # Bindings created by eval are read back through eval (world age, Julia 1.12).
    built(sym) = Core.eval(m, sym)
    paths(sym) = [entry_path(e) for e in Octopus.line_entries(built(sym))]
    @test paths(:TUP) == ["TUP/QUADRUPOLE", "TUP/D"]
    @test paths(:VEC) == ["VEC/QF", "VEC/DRIFT"]
    # The inner calls are the declared elements, in the block's numeric type.
    let q = getfield(built(:TUP)[1], :spec), d = getfield(built(:VEC)[2], :spec)
        @test Octopus.kind(q) == :quadrupole && getparam(q, :L) == 0.1f0 && Octopus.numeric_type(q) === Float32
        @test Octopus.kind(d) == :drift && getparam(d, :L) == 0.7f0
    end
    @test paths(:N) == ["N/line/QF", "N/line/D", "N/line[2]/QF", "N/line[2]/D"]
end
@testset "Nested lines have length, reflection keeps state, folded sugar is rejected everywhere" begin
    # 2026-08-05 audit open-queue U11-1/2/3/4/8. An own-state sub-line
    # (cryostat) counted as ZERO length in every arc-length walker;
    # reverse() rebuilt positionally and dropped the line's own state; the
    # folded-strength override guard missed every thin kind; the same sugar
    # was assignable (stored-never-read) at spec level; and an aperture
    # inside a kept-whole line silently vanished from loss accounting.
    cryo = BeamLine("CRYO", QuadrupoleSpec(L=0.4, k1=1.0, nst=2),
                    DriftSpec(L=1.0); x_offset=2.0e-4)
    arc = BeamLine("ARC", cryo, DriftSpec(L=1.0))
    @test s_positions(arc) == [0.0, 1.4]
    @test Octopus.total_length(arc) == 2.4
    @test Octopus._aperture_s_positions(
        (cryo, DriftSpec(L=1.0), ApertureSpec(x_limit=1.0e-3, name="END"))) == [2.4]

    # 2026-08-05_b audit, U15-6: declaring `L` on `:line` re-opened the walker
    # split U11-1 closed. The arc-position walkers consult `hasparam(spec, :L)`
    # first, while `total_length` always re-sums the entries and
    # `compile_runtime`'s survey merge overwrites any stored `:L`. A user-set
    # value was therefore honoured by one set of walkers and ignored by the
    # other: measured total_length = 1.4 against _placement_length = 99.0 on the
    # same line, with the parent's s_positions reading [0.0, 99.0]. A bare `L=`
    # also silently stopped a structural line dissolving, since
    # `_line_has_own_state` counts any key but :name/:entries.
    @test_throws ArgumentError BeamLine("CRYOL", QuadrupoleSpec(L=0.4, k1=1.0, nst=1),
                                        DriftSpec(L=1.0); x_offset=1.0e-4, L=99.0)
    @test_throws ArgumentError BeamLine("PLAIN", DriftSpec(L=1.0); L=99.0)
    # The two walkers must now agree for a real girder, which is the property
    # the split broke; the survey still gets a real length internally.
    @test Octopus.total_length(cryo) == Octopus._placement_length(cryo)

    rev = reverse(cryo)
    @test getparam(rev, :x_offset, nothing) == 2.0e-4
    @test getparam(reverse(rev), :x_offset, nothing) == 2.0e-4

    # 2026-08-05_b audit, U15-3: the U11-2 fix above stopped reverse() from
    # dropping the line's own state, but did it by re-listing the SAME
    # LineEntry objects -- so the reflected line shared each placement's
    # `overrides` Dict and `path` Vector with its source. Measured:
    # `rev[1] === cryo[2]`, and `rev[1].k1 = 9.9` set
    # `getparam(cryo[2], :k1) == 9.9`. That contradicts the composition model,
    # which requires per-occurrence error parameters not to share
    # (theory/beam_line_composition §7b). Placements are copied now; the SPEC
    # is still shared, which is correct -- two placements of one magnet are one
    # magnet -- and only the per-placement mutable state is duplicated.
    ri, ci = line_entries(rev), line_entries(cryo)
    @test ri[1] !== ci[2]
    @test getfield(ri[1], :overrides) !== getfield(ci[2], :overrides)
    @test getfield(ri[1], :path) !== getfield(ci[2], :path)
    @test getfield(ri[1], :spec) === getfield(ci[2], :spec)   # order still reversed
    ri[1].x_offset = 9.9   # a placement key: an undeclared key is refused since the stage 5 audit
    @test getparam(ri[1], :x_offset) == 9.9
    @test getparam(ci[2], :x_offset, nothing) === nothing            # no write-through

    tq = ThinQuadrupoleSpec(k1l=0.05)
    entry = line_entries(BeamLine("L", tq, DriftSpec(L=1.0)))[1]
    @test_throws ArgumentError entry.k1l = 999.0
    q = QuadrupoleSpec(L=0.3, k1=1.2, nst=2)
    @test_throws ArgumentError q.k1 = 999.0

    # 2026-08-05_b audit, U15-7: the SIXTH fold site. `SolenoidSpec` folds
    # `_MULTIPOLE_NAMED` too, and was missing from `_FOLDED_NAMED_STRENGTHS`
    # one commit after the thin kinds were added for the identical reason, so
    # `entry.k1 = 999.0` on a solenoid placement was accepted, reported by
    # getparam, and never read (compile_runtime kept kn = (0.0, 0.5)).
    # 2026-08-05_b audit, U15-2 -- CLOSED 2026-08-16. A misaligned line
    # containing bends used to be surveyed STRAIGHT, its exit patch wrong at
    # first order in the bend angle (measured max|girder - element| = 1.0e-6
    # at angle 1e-3 rising to 4.05e-4 at 0.4, exactly dx*theta), and this
    # block asserted the loud warning plus the defect's magnitude. The wrap
    # now composes the line's floor-plan frames, so the SAME comparison is
    # the exactness pin, and the retired warning must stay retired: a
    # curved-girder compile is quiet because it is correct, not because the
    # limitation went silent again.
    bendy() = compile_runtime(
        BeamLine("G", SBendSpec(L=1.1, angle=0.2, k1=0.0, nst=8); x_offset=1.0e-3))
    saw(f) = begin
        buf = IOBuffer()
        with_logger(SimpleLogger(buf, Logging.Warn)) do; f(); end
        occursin("surveyed as STRAIGHT", String(take!(buf)))
    end
    @test !saw(bendy)
    # The defect this block used to measure at > 1.0e-5 is gone to roundoff.
    let q0 = (1.0e-3, 2.0e-4, -5.0e-4, 1.0e-4, 0.0, 1.0e-3), th = 0.2
        g = compile_runtime(BeamLine("G", SBendSpec(L=1.1, angle=th, k1=0.0, nst=8); x_offset=1.0e-3))
        e = compile_runtime(SBendSpec(L=1.1, angle=th, k1=0.0, nst=8, x_offset=1.0e-3))
        @test maximum(abs.(collect(g(q0...)) .- collect(e(q0...)))) < 5.0e-14
    end

    # A curved girder surveys its own geometry (U15-2 closed, 2026-08-16).
    # The wrap's faces come from the line's composed floor-plan frames, so a
    # rigid displacement of a girder whose contents bend is EXACT -- pinned
    # against the same rigid-displacement oracle the defect was measured
    # with, at the same angles, now at roundoff instead of dx*theta.
    let u0 = (1.0e-3, 2.0e-4, -5.0e-4, 1.0e-4, 0.0, 1.0e-3),
        mis = (x_offset=1.0e-3, y_offset=-8.0e-4, z_offset=2.0e-3,
               x_pitch=1.0e-3, y_pitch=-7.0e-4, tilt=0.02)
        # (1) Girder of one bend == the bend misaligned directly, at every
        # angle the defect was measured, all six DOF, BOTH conventions (the
        # centre reference lands mid-arc; the entrance reference pins the
        # trivial-sref path).
        for conv in (:bmad, :madx), th in (1.0e-3, 0.198, 0.4)
            g = compile_runtime(BeamLine("GC", SBendSpec(L=1.1, angle=th, nst=8);
                                         misalign_convention=conv, mis...))
            e = compile_runtime(SBendSpec(L=1.1, angle=th, nst=8;
                                          misalign_convention=conv, mis...))
            @test maximum(abs, collect(g(u0...)) .- collect(e(u0...))) < 5.0e-14
        end
        # (2) Split oracle: [bend] and [half-bend, half-bend] have identical
        # geometry AND identical maps (the exact pure dipole splits freely),
        # but the centre reference falls MID-ELEMENT in one and on a member
        # boundary in the other -- so this pins the partial floor step
        # against the boundary capture.
        g1 = compile_runtime(BeamLine("G1", SBendSpec(L=1.1, angle=0.3); mis...))
        g2 = compile_runtime(BeamLine("G2", SBendSpec(L=0.55, angle=0.15),
                                      SBendSpec(L=0.55, angle=0.15); mis...))
        @test maximum(abs, collect(g1(u0...)) .- collect(g2(u0...))) < 5.0e-14
        # (3) The girder walk and the survey export are the same geometry:
        # exit frame identical through a rolled bend, a drift and a patch.
        line = BeamLine("GF", SBendSpec(L=1.1, angle=0.3, ref_tilt=0.2),
                        DriftSpec(L=0.4), PatchSpec(angle_y=0.05, dz=0.01))
        fr = survey(line_entries(line))[end]
        _, _, We, Ve = Octopus._girder_design_frames(line, 0.0)
        @test maximum(abs, collect(We .- fr.w)) == 0.0
        @test maximum(abs, collect(Ve .- fr.position)) == 0.0
        # (3b) Design rolls of NESTED sub-lines (2026-08-18 neighbour audit).
        # A kept-whole sub-line's ref_tilt rolls its whole subtree; tracking
        # always conjugated it (RefTilted), but both geometry walkers ignored
        # it -- the survey laid a rolled cell's bends FLAT (measured 6.4e-2
        # exit-position error at ref_tilt=0.4, angle=0.3) and a misaligned
        # parent of a rolled sub-line CRASHED outright (`_inner_method` had
        # the MisalignedElement recursion but not its RefTilted twin -- the
        # U15-7 one-sibling-miss shape). All three now agree with the FLAT
        # spelling, which runs through the MAD-X-pinned per-element path.
        cell = BeamLine("CELL", SBendSpec(L=1.1, angle=0.3); ref_tilt=0.4)
        flat = SBendSpec(L=1.1, angle=0.3, ref_tilt=0.4)
        sn = survey(line_entries(BeamLine("P", cell)))[end]
        sf = survey(line_entries(BeamLine("P", flat)))[end]
        # Positions agree exactly. Orientations are compared through the
        # CLOSED exit frames: a per-element row INSIDE a rolled sub-line
        # rightly shows the rolled frame, and the sub-line boundary (zero
        # length, coincident with the last member's exit) then closes the
        # conjugation -- the closed frame is what parents attach to, what the
        # walk RETURNS, and what the flat spelling's own row carries.
        @test maximum(abs, collect(sn.position .- sf.position)) < 1.0e-15
        gp = compile_runtime(BeamLine("P", cell; mis...))       # crashed before
        gf = compile_runtime(BeamLine("P", flat; mis...))
        @test maximum(abs, collect(gp(u0...)) .- collect(gf(u0...))) < 5.0e-14
        # Two nesting levels compose: rolls about a shared entrance axis add.
        cc = BeamLine("O", BeamLine("I", SBendSpec(L=1.1, angle=0.3);
                                    ref_tilt=0.15); ref_tilt=0.25)
        sflat = survey((SBendSpec(L=1.1, angle=0.3, ref_tilt=0.4),))[end]
        snest = survey(line_entries(BeamLine("P", cc)))[end]
        @test maximum(abs, collect(snest.position .- sflat.position)) < 1.0e-15
        # The girder walk, the survey's closed exit, and the flat spelling
        # stay one geometry through the roll (the flat row IS closed, since
        # the per-element step carries its own trailing transpose).
        _, _, Wn, Vn = Octopus._girder_design_frames(BeamLine("P", cell), 0.0)
        _, _, Wf, Vf = Octopus._girder_design_frames(BeamLine("P", flat), 0.0)
        @test maximum(abs, collect(Wn .- Wf)) < 1.0e-15
        @test maximum(abs, collect(Vn .- Vf)) == 0.0
        @test maximum(abs, collect(Wf .- sf.w)) == 0.0
        @test maximum(abs, collect(Vf .- sf.position)) == 0.0

        # (4) The general frames form reproduces the single-arc closed form
        # -- the executable derive-check that lets the arc fast path keep its
        # closed form instead of delegating.
        W = Octopus._misalign_matrix(Float64, 1.0e-3, -7.0e-4, 0.02, false)
        Wd = Octopus._misalign_matrix_delta(Float64, 1.0e-3, -7.0e-4, 0.02, false)
        d = (1.0e-3, -8.0e-4, 2.0e-3)
        h, L, sref = 0.27, 1.1, 0.55
        old = Octopus._misalign_frames(Float64, W, Wd, d, h, L, sref)
        Aref, Xref = Octopus._survey_frame(Float64, h, sref)
        Aend, Xend = Octopus._survey_frame(Float64, h, L)
        new = Octopus._misalign_frames_from(Float64, W, Wd, d, Aref, Xref, Aend, Xend)
        @test maximum(maximum(abs, collect(a .- b)) for (a, b) in zip(old, new)) < 1.0e-15
    end

    sol = SolenoidSpec(L=1.0, ks=0.3, k1=0.5)
    @test !haskey(getfield(sol, :params), :k1)          # it really does fold
    sol_entry = line_entries(BeamLine("S", sol))[1]
    @test_throws ArgumentError sol_entry.k1 = 999.0
    # The message must name `kn`, NOT `ks`: on a solenoid `ks` is the solenoid
    # strength, so the default (:kn, :ks) advice would tell the user to
    # overwrite the element's defining parameter.
    sol_msg = try
        sol_entry.k1 = 999.0
        ""
    catch err
        sprint(showerror, err)
    end
    @test occursin("kn", sol_msg)
    @test !occursin("Assign `ks`", sol_msg)

    # U15-7 closure (2026-08-07): the guard's tables are no longer a
    # hand-list in beam_line.jl — they fell behind twice (the thin kinds,
    # then :solenoid one commit later). Each fold site now registers its own
    # entry beside its constants, and `_fold_named_strengths` verifies its
    # caller's kind against the registry at EVERY construction, so an
    # undeclared fold site fails its own @element_spec example at include
    # time. Injection: removing a declaration (or its tuple keys) fails the
    # kind's first construction, naming the kind.
    let saved = pop!(Octopus._FOLDED_NAMED_STRENGTHS, :solenoid)
        try
            err = try
                SolenoidSpec(L=1.0, ks=0.5, k1=0.1)
                nothing
            catch e
                e
            end
            @test err isa ArgumentError
            @test occursin("solenoid", sprint(showerror, err))
        finally
            Octopus._FOLDED_NAMED_STRENGTHS[:solenoid] = saved
        end
    end
    let savedk = pop!(Octopus._FOLDED_TUPLE_KEYS, :solenoid)
        try
            @test_throws ArgumentError SolenoidSpec(L=1.0, ks=0.5, k1=0.1)
        finally
            Octopus._FOLDED_TUPLE_KEYS[:solenoid] = savedk
        end
    end
    @test SolenoidSpec(L=1.0, ks=0.5, k1=0.1) isa ElementSpec   # restored
    # Coverage pin: exactly the ten folding kinds are declared. A new fold
    # site fails here (and at its own first construction) until it registers.
    @test sort(collect(keys(Octopus._FOLDED_NAMED_STRENGTHS))) ==
          [:multipole, :octupole, :quadrupole, :sbend, :sextupole, :solenoid,
           :thin_dipole, :thin_multipole, :thin_quadrupole, :thin_sextupole]
    # An empty fold list is exempt from declaration (nothing is foldable).
    @test DriftSpec(L=1.0) isa ElementSpec

    # An aperture inside an own-state (kept-whole) line used to warn at
    # construction as "outside loss accounting"; since 2026-10-18 (U2-5) the
    # aperture binder descends the compiled `CompositeLine` and the sizing
    # collector the line spec, so the placement is silent and sized in.
    hidden = BeamLine("CRYO2", ApertureSpec(x_limit=1.0e-3, name="HIDDEN"),
                      DriftSpec(L=0.5); x_offset=1.0e-4)
    @test_logs TrackingTask((hidden, DriftSpec(L=1.0)))
    @test length(Octopus._aperture_specs((hidden, DriftSpec(L=1.0)))) == 1
    @test_logs TrackingTask((ApertureSpec(x_limit=1.0e-3, name="OPEN"),
                             DriftSpec(L=1.0)))
end
@testset "Floor plan: ref_tilt from the merged placement, on a patch and on the top-level line (fix batch 3, F-127, F-128, F-129, F-232)" begin
    # 2026-10-18 comprehensive audit. Tracking applies a design roll from the
    # MERGED placement parameters through `_ref_tilt_wrap` for every kind the
    # compile reaches -- a kept-whole sub-line placed with a `ref_tilt`
    # override, a patch, the top-level line itself -- while the floor-plan
    # walkers read the sub-line's SPEC, ignored a patch's roll, and
    # `survey(line)` bypassed the line branch of the walk. Measured before
    # the fix (probe_findings_RED.log, unit K): exit positions 0.288 m apart
    # for a 0.4 rad roll (F-127, F-128), a rolled patch surveyed in the
    # unrolled plane (0.2995 m after a 3 m drift, F-129), and the girder
    # faces built from those frames moved a misaligned parent's tracking by
    # 2.3e-5 (F-128), 1.5e-2 (F-232) and 1.0e-4 (F-129) against the same
    # lattice spelled on the spec, whose members track bit-identically.
    u = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
    bend() = SBendSpec(L=1.0, h=0.3, b0=0.3)
    # (1) The top-level line's own ref_tilt: survey(line) is the tuple form's
    # walk, and agrees with the flat spelling, whose tracking the nested
    # spelling matches (pinned in "Nested lines have length ...").
    rolled = BeamLine("ROLLED", bend(), DriftSpec(L=2.0); ref_tilt=0.4)
    flat = (SBendSpec(L=1.0, h=0.3, b0=0.3, ref_tilt=0.4), DriftSpec(L=2.0))
    fl, ft, ff = survey(rolled)[end], survey((rolled,))[end], survey(flat)[end]
    @test length(survey(rolled)) == 2
    @test fl.position == ft.position && fl.w == ft.w
    @test maximum(abs, collect(fl.position .- ff.position)) < 1.0e-15
    @test fl.position[2] < -0.28              # the roll shows: the bend leaves the X-Z plane
    # (2) A kept-whole sub-line's ref_tilt given as a PLACEMENT override:
    # tracking honours it (the merged compile); the survey and the girder
    # frames read the same merged value.
    outA = BeamLine("OUT", BeamLine("CELL", bend(); ref_tilt=0.0), DriftSpec(L=2.0))
    outA[1].ref_tilt = 0.4
    outB = BeamLine("OUT", BeamLine("CELL", bend(); ref_tilt=0.4), DriftSpec(L=2.0))
    @test collect(compile_runtime(outA[1])(u...)) == collect(compile_runtime(outB[1])(u...))
    sA, sB = survey(outA)[end], survey(outB)[end]
    @test maximum(abs, collect(sA.position .- sB.position)) < 1.0e-15
    @test maximum(abs, collect(sA.w .- sB.w)) < 1.0e-15
    @test sA.position[2] < -0.28
    gA = BeamLine("G", BeamLine("CELL", bend(); ref_tilt=0.0), DriftSpec(L=1.0); x_offset=1.0e-3)
    gA[1].ref_tilt = 0.4
    gB = BeamLine("G", BeamLine("CELL", bend(); ref_tilt=0.4), DriftSpec(L=1.0); x_offset=1.0e-3)
    @test maximum(abs, collect(compile_runtime(gA)(u...)) .- collect(compile_runtime(gB)(u...))) < 5.0e-14
    # U49's shape: a misaligned parent with four degrees of freedom and a
    # misaligned, rolled sub-line placement inside it.
    mk(sub) = BeamLine("par", DriftSpec(L=1.0), sub, DriftSpec(L=3.0);
                       x_offset=1.0e-3, y_offset=-8.0e-4, x_pitch=1.0e-3, tilt=0.02)
    par_roll = mk(BeamLine("sub", SBendSpec(L=2.0, angle=0.5, nst=4); x_offset=2.0e-4, ref_tilt=0.4))
    par_over = mk(BeamLine("sub", SBendSpec(L=2.0, angle=0.5, nst=4); x_offset=2.0e-4))
    line_entries(par_over)[2].ref_tilt = 0.4
    @test maximum(abs, collect(compile_runtime(par_over)(u...)) .- collect(compile_runtime(par_roll)(u...))) < 5.0e-14
    # (3) A patch's ref_tilt: the rolled horizontal patch and the plain
    # vertical patch are one map (6e-18 apart), so their floor steps are one
    # geometry -- deflecting DOWN, as the vertical-bend convention MAD-X
    # pins -- and a girder holding either tracks alike.
    p_roll, p_vert = PatchSpec(angle_y=0.1, ref_tilt=pi / 2), PatchSpec(angle_x=-0.1)
    @test maximum(abs, collect(compile_runtime(p_roll)(u...)) .- collect(compile_runtime(p_vert)(u...))) < 1.0e-15
    sR, sV = survey((p_roll, DriftSpec(L=3.0)))[end], survey((p_vert, DriftSpec(L=3.0)))[end]
    @test maximum(abs, collect(sR.position .- sV.position)) < 1.0e-15
    @test maximum(abs, collect(sR.w .- sV.w)) < 1.0e-15
    @test sR.position[2] < -0.29 && abs(sR.position[1]) < 1.0e-15
    gR = BeamLine("GR", p_roll, DriftSpec(L=1.0); x_offset=1.0e-3)
    gV = BeamLine("GV", p_vert, DriftSpec(L=1.0); x_offset=1.0e-3)
    @test maximum(abs, collect(compile_runtime(gR)(u...)) .- collect(compile_runtime(gV)(u...))) < 5.0e-14
    # (4) The girder walk and the survey export stay one geometry through
    # both new roll sites (the nested-lines testset's pin (3), extended): a
    # rolled patch and a sub-line rolled by its placement, closed by a drift
    # so the last row carries the closed frame.
    gf = BeamLine("GF", p_roll, DriftSpec(L=0.4), BeamLine("CELL", bend(); ref_tilt=0.0), DriftSpec(L=0.2))
    gf[3].ref_tilt = 0.3
    fr = survey(gf)[end]
    _, _, We, Ve = Octopus._girder_design_frames(gf, 0.0)
    @test maximum(abs, collect(Ve .- fr.position)) < 1.0e-15
    @test maximum(abs, collect(We .- fr.w)) < 1.0e-15
    @test fr.position[2] < -0.1                # both rolls act
end
@testset "Floor plan: the patch convention normalises once and the arc sagitta is cancellation-free (fix batch 3, F-133, F-134)" begin
    # F-133: `Patch(spec)` normalised a String convention with `Symbol(...)`
    # while `_floor_step` tested `=== :madx`, so `convention="madx"` tracked
    # in the :madx order and surveyed in the :bmad order (5.9e-2 apart in the
    # rotation matrix at 0.2 and 0.3 rad), and a misspelt String was accepted
    # by the survey silently. One normaliser (`_patch_madx`) now serves both
    # consumers, refusing by name what it does not know. Since plan step 5b the
    # String is refused at construction (the one convention table, the owner's
    # answer 5), so the shared order is pinned on the Symbol and the String
    # reaches the normaliser only past every door (`set_param!`).
    s = PatchSpec(angle_x=0.2, angle_y=0.3, convention=:madx)
    @test Octopus.Patch(s).madx
    d, R = Octopus._floor_step(s)
    @test R == Octopus._fp_transpose(Octopus._patch_rotation(Float64, 0.2, 0.3, 0.0, true))
    # The geometric step and the tracking map are ONE transformation read two
    # ways (floor-plan note, section 4 item 2): a particle launched on the
    # new reference tracks to transverse zeros.
    pop = compile_runtime(s)
    out = pop(d[1] - d[3] * R[3] / R[9], R[3], d[2] - d[3] * R[6] / R[9], R[6], 0.0, 0.0)
    @test maximum(abs, out[1:4]) < 1.0e-14
    @test_throws ArgumentError PatchSpec(angle_x=0.1, convention="madx")
    for bad in ("madx", "bogus", :sideways)
        raw = PatchSpec(angle_x=0.1)
        set_param!(raw, :convention, bad)
        @test_throws ArgumentError Octopus._floor_step(raw)
        @test_throws ArgumentError compile_runtime(raw)
        @test_throws ArgumentError survey((raw,))
    end
    # F-134: `_floor_arc_step` formed the sagitta as rho (cos a - 1), which
    # loses every digit as a -> 0 (relative error 1.0 at h L = 1e-10, 8e-4
    # at 1e-7, 8e-8 at 1e-5; absolute error below 4e-15 m), where
    # `_survey_frame` and the drift route the same quantity through
    # `_curv_vers`; the docstring's "a single arc reproduces `_survey_frame`
    # identically" therefore held only above the small-angle regime. Both
    # route through the cancellation-free helpers now, so the identity holds
    # by construction and is pinned bitwise at every regime.
    for (h, ell) in ((1.0e-4, 1.0e-6), (1.0e-3, 1.0e-4), (1.0e-2, 1.0e-3), (0.3, 1.0))
        dd, RR = Octopus._floor_arc_step(SBendSpec(L=ell, h=h, b0=h), ell)
        A, o = Octopus._survey_frame(Float64, h, ell)
        @testset let h = h, ell = ell
            @test dd == o
            @test RR == A
            @test dd[1] < 0.0                  # a positive bend displaces toward -x at every size
        end
    end
end
@testset "Line placements refuse structural overrides at assignment, and the keyword form copies its placements (fix batch 3, F-131, F-132, F-138)" begin
    u = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
    inner = BeamLine("IN", QuadrupoleSpec(L=0.4, k1=1.7); y_offset=0.0)     # own state: kept whole
    outer = BeamLine("OUT", inner, DriftSpec(L=1.0))
    base = collect(compile_runtime(outer[1])(u...))
    # F-131: an `L` override on a line placement was stored at assignment and
    # refused only by the next arc-length walk (s_positions, total_length,
    # compile_runtime), against the docstring's "the placement refuses it
    # too". Refused where it is written, with the walker's own message; since
    # plan step 5b a hand-built entry is refused at the `LineEntry` door too
    # (the one guard list), and the walker keeps its refusal for a table
    # mutated past every door.
    @test_throws ArgumentError outer[1].L = 5.0
    @test isempty(getfield(outer[1], :overrides))
    @test s_positions(outer) == [0.0, 0.4]
    @test_throws ArgumentError Octopus.LineEntry(inner, [("IN", 1)], Set{Symbol}(), Dict{Symbol,Any}(:L => 5.0))
    hand = Octopus.LineEntry(inner, [("IN", 1)])
    getfield(hand, :overrides)[:L] = 5.0                     # past every door: the raw table
    @test_throws ArgumentError Octopus._placement_length(hand)
    # F-138: an `entries` override was stored and COMPILED by the placement
    # (a 7 m drift tracked in place of the 0.4 m quadrupole, x = 2.396e-3
    # against 9.39e-4) while total_length, s_positions and survey read the
    # spec (0.4 m). `entries` and `name` are a line's STRUCTURE
    # (`_line_has_own_state`), fixed with its provenance paths when it was
    # built; a different line is a different line.
    @test_throws ArgumentError outer[1].entries = line_entries(BeamLine("IN2", DriftSpec(L=7.0)))
    @test_throws ArgumentError outer[1].name = "RENAMED"
    @test isempty(getfield(outer[1], :overrides))
    @test collect(compile_runtime(outer[1])(u...)) == base
    @test Octopus.total_length(outer) == 1.4
    # Physics overrides on the line placement and on element placements keep
    # working: the refusal is for the three structural keys only.
    outer[1].x_offset = 1.0e-4
    @test compile_runtime(outer[1]) isa MisalignedElement
    outer[2].L = 2.0
    @test s_positions(outer) == [0.0, 0.4] && Octopus.total_length(outer) == 2.4
    # F-132: `BeamLine(; entries=arc[1:2])` stored the given LineEntry
    # objects, so an override written on the slice wrote the source line (one
    # overrides Dict), against the design note's "error parameters must not
    # share" -- the U15-3 defect of `reverse`, on the other constructor. The
    # placements are copied; their provenance paths stay (a slice says where
    # it came from, pinned in the BeamLine testset) and the spec is shared.
    arc = BeamLine("ARC", QuadrupoleSpec(L=0.4, k1=1.7), DriftSpec(L=1.0), QuadrupoleSpec(L=0.4, k1=-1.7))
    head = BeamLine(; name="HEAD", entries=arc[1:2])
    @test head[1] !== arc[1]
    @test getfield(head[1], :overrides) !== getfield(arc[1], :overrides)
    @test getfield(head[1], :path) !== getfield(arc[1], :path)
    @test getfield(head[1], :spec) === getfield(arc[1], :spec)
    head[1].x_offset = 1.0e-3
    @test getparam(head[1], :x_offset) == 1.0e-3
    @test getparam(arc[1], :x_offset, nothing) === nothing
    @test [entry_path(e) for e in head] == ["ARC/QUADRUPOLE", "ARC/DRIFT"]
    @test line_entries(head) isa Vector{Octopus.LineEntry}
end
@testset "A name override on an element placement is refused by name on every route; the name belongs to the spec the path was built from" begin
    # Fix batch 3 left it open (unit K's section 7) and owner decision 18 sent it
    # to the hygiene batch. Measured on the unfixed tree
    # (/tmp/claude-octopus-plan4/B1/probes/probe_name_red.log): `line[2].name =
    # "AP_RENAMED"` on an aperture placement was stored; the provenance path
    # stayed `NM/APERTURE`, a selector by the new name matched nothing, the
    # snapshot wrote it, and the loss record -- which reads the MERGED spec --
    # labelled the aperture AP_RENAMED: one occurrence carrying two names. A
    # line placement's `name` was refused at assignment already (F-138); an
    # element placement's is refused now on every route, the snapshot's
    # overrides and a hand-built `LineEntry` included (and a line placement's
    # through those two routes, which the assignment guard did not reach).
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    named(m) = occursin("`name`", m) && occursin("provenance path", m)
    ap = ApertureSpec(x_limit=5e-4, y_limit=1.0)
    line = BeamLine("NMO", DriftSpec(L=0.5), ap, DriftSpec(L=0.5))
    # (1) In place: refused before anything is stored or the epoch moves.
    epoch = Octopus._spec_epoch()
    m = msg(() -> (line[2].name = "AP_RENAMED"))
    @test named(m) && occursin("NMO/APERTURE", m) && occursin("AP_RENAMED", m)
    @test isempty(getfield(line[2], :overrides)) && Octopus._spec_epoch() == epoch
    # (2) The derived lattice, by type and by path.
    lat = Lattice(line)
    @test named(msg(() -> with_overrides(lat, ApertureSpec => (name="AP_W",))))
    @test named(msg(() -> with_overrides(lat, sel"NMO/APERTURE" => (name="AP_W",))))
    # (3) A hand-built placement and the keyword form that copies placements.
    @test named(msg(() -> Octopus.LineEntry(ap, [("NMO", 1), ("APERTURE", 1)], Set{Symbol}(),
                                            Dict{Symbol,Any}(:name => "AP_H"))))
    # (4) The snapshot's placement overrides, for an element and for a line placement.
    good = BeamLine("NMS", QuadrupoleSpec(; name="Q", L=0.4, k1=1.7))
    good[1].x_offset = 1e-3
    text = machine_toml(Machine(Lattice(good)))
    @test occursin("overrides = { x_offset = 0.001 }", text)
    bad = replace(text, "overrides = { x_offset = 0.001 }" => "overrides = { name = \"QX\", x_offset = 0.001 }")
    @test bad != text && named(msg(() -> parse_machine(bad)))
    inner = BeamLine("NMI", QuadrupoleSpec(; name="Q", L=0.4, k1=1.7); y_offset=0.0)
    outer = BeamLine("NMOUT", inner, DriftSpec(; name="D", L=1.0); expand=false)
    outer[1].x_offset = 1e-4
    ltext = machine_toml(Machine(Lattice(outer)))
    @test occursin("overrides = { x_offset = 0.0001 }", ltext)
    lbad = replace(ltext, "overrides = { x_offset = 0.0001 }" => "overrides = { name = \"NMX\", x_offset = 0.0001 }")
    @test lbad != ltext && occursin("structure of line", msg(() -> parse_machine(lbad)))
    # (5) The two remedies the message writes out build, and the name then is
    # ONE name: the path, a selector and the loss record agree.
    named_ap = ApertureSpec(x_limit=5e-4, y_limit=1.0, name="AP_RENAMED")
    own = ElementSpec{:aperture}(merge(Octopus.params(ap), Dict{Symbol,Any}(:name => "AP_OWN")))
    for (spec, label) in ((named_ap, "AP_RENAMED"), (own, "AP_OWN"))
        l = BeamLine("NMR", DriftSpec(L=0.5), spec, DriftSpec(L=0.5))
        @test entry_path(l[2]) == "NMR/$(label)"
        @test find_entries(l, "NMR/$(label)") == [2]
        task = TrackingTask(l)
        execute!(task, Phase6DRep([1e-3, 1e-4], zeros(2), zeros(2), zeros(2), zeros(2), zeros(2)); turns=1)
        @test loss_record(task).names == [label]
    end
    # (6) Every other override on an element placement keeps working, the
    # spec's own `name` assignment too (it renames the definition).
    line[2].x_offset = 1e-4
    @test getparam(line[2], :x_offset) == 1e-4
    q = QuadrupoleSpec(L=0.4, k1=1.7, name="QF")
    q.name = "QG"
    @test getparam(q, :name) == "QG"
end
@testset "Placement overrides: every route runs the one guard list, each refusal at its route's location (plan step 5b, leads R1-4 to R1-6)" begin
    # Plan step 4's review (leads R1-4, R1-5, R1-6): `with_overrides` ran two of the in-place route's six guards
    # by hand, so its `name` and `misalign_convention` refusals reached only the `LineEntry` constructor and lost
    # the `with_overrides(...)` prefix; the snapshot reader's refusals of a member's `name` and
    # `misalign_convention` (and of an element table's convention) carried no location, and it accepted a
    # member `k1` (stored, refused only at compile); the stray-key rule was not run at the `LineEntry` door.
    # Now ONE list (`_PLACEMENT_OVERRIDE_GUARDS`) that every route runs. (1) Every guard of the list has a case,
    # and every case is refused on every route, `with_overrides` and the reader at their location.
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; err isa ArgumentError ? sprint(showerror, err) : rethrow(); end
    obs = ScheduledObserver(MomentObserver(; name="gl5b_hook"), EveryNSteps(step=2))
    fresh() = BeamLine("GL", QuadrupoleSpec(; name="Q", L=0.4, k1=1.7), obs,
                       BeamLine("GLIN", QuadrupoleSpec(; name="QI", L=0.4, k1=1.7); y_offset=0.0),
                       PatchSpec(; name="P", angle_x=0.1, angle_y=0.2), DriftSpec(; name="D", L=0.5),
                       RFCavitySpec(; L=0.6, frequency=197.0e6, strength=0.003, phase=0.2, nst=2, name="C", gamma0=5.0),
                       LumpedRadSpec(; name="R", damping_turns=(4., 5., 6.));
                       expand=false)
    @test [entry_path(e) for e in line_entries(fresh())] == ["GL/Q", "GL/SCHEDULEDOBSERVER", "GL/GLIN", "GL/P", "GL/D", "GL/C", "GL/R"]
    cases = ((:_guard_hook_placement, 2, :name, "x", "ScheduledObserver"),
             (:_guard_folded_or_removed, 1, :k1, 1.9, "`kn`"),
             (:_guard_line_structure, 3, :name, "GLX", "structure of line"),
             (:_guard_element_name, 1, :name, "QX", "provenance path"),
             # the class form's label, a label of the spec (plan step 9 part (c), item (a)); a line placement too
             (:_guard_spec_label, 1, :template, "QX", "is a label of the spec"),
             (:_guard_spec_label, 3, :template, "QX", "not supported on a line"),
             (:_guard_convention, 1, :misalign_convention, :middle, "is not a misalignment convention"),
             (:_guard_convention, 4, :convention, :sideways, "is not a rotation-composition order"),
             # the element kinds' flag rule (plan step 5b's review, lead R1-10)
             (:_guard_bool_flag, 1, :bend_fringe, :yes, "bend_fringe must be true or false"),
             (:_guard_tracking_method, 7, :tracking_method, Symplectic6DMap(), "lumped_radiation.tracking_method"),
             # a `nothing` over a reference key the cavity stores (plan step 5b's review, lead R1-14)
             (:_guard_reference_mask, 6, :gamma0, nothing, "would drop the `gamma0 = 5.0`"),
             # a key the kind does not declare, one rule on every route (plan step 6, the owner's answer 9)
             (:_guard_declared_key, 5, :bogus, 1, "`bogus` is not a parameter the kind :drift declares"))
    # A Symbol flag reaches the reader's guard through the typed marker form (a bare string is refused earlier,
    # by the decoder, as a string where the kind declares Bool).
    toml_value(v::AbstractTrackingMethod) = "{ type = \"$(nameof(typeof(v)))\" }"
    toml_value(v) = v === nothing ? "{ nothing = true }" : v isa Union{AbstractString,Symbol} ? "\"$(v)\"" : string(v)
    toml_literal(guard, v) = guard === :_guard_bool_flag ? "{ symbol = \"$(v)\" }" : toml_value(v)
    text = machine_toml(Machine(Lattice(fresh())))
    for (guard, i, key, v, needle) in cases
        @testset let guard = guard, key = key
            line = fresh()
            e = line_entries(line)[i]
            path = entry_path(e)
            # the assignment, in place: refused before anything is stored
            @test occursin(needle, msg(() -> setproperty!(e, key, v))) && isempty(getfield(e, :overrides))
            # the derived lattice, at its location
            m = msg(() -> with_overrides(Lattice(fresh()), path => Dict{Symbol,Any}(key => v)))
            @test occursin(needle, m) && occursin("with_overrides(\"GL\"): placement $(path)", m)
            # the route's prefix names the placement once, whatever opening the guard's own message has
            # (plan step 6, review lead R2b-4: "placement P: placement P: an override", "placement P: a
            # placement override on P:")
            @test !occursin("placement $(path): placement $(path)", m) &&
                  !occursin("placement $(path): a placement override on $(path)", m)
            # the snapshot reader's member override, at its location
            member = "path = \"$(path)\" }"
            @test occursin(member, text)
            edited = replace(text, member => "path = \"$(path)\", overrides = { $(key) = $(toml_literal(guard, v)) } }")
            m = msg(() -> parse_machine(edited))
            @test occursin(needle, m) && occursin("machine snapshot: at lattices.GL.lines.GL.members[$(i)].overrides", m)
            # a hand-built placement, the last door
            @test occursin(needle, msg(() -> O.LineEntry(getfield(e, :spec), copy(getfield(e, :path)), Set{Symbol}(),
                                                         Dict{Symbol,Any}(key => v))))
        end
    end
    @test Set(nameof.(O._PLACEMENT_OVERRIDE_GUARDS)) == Set(first.(cases))    # a guard without a case fails here
    # (1b) The declared-key rule on the refusing side (plan step 6, the owner's answer 9): a key the spec STORES as
    #      metadata (`set_param!`) outside its kind's schema is refused on every placement route too; until then the
    #      in-place route and a hand-built placement took it while `with_overrides` and the reader refused it. The
    #      reader cannot meet such a spec (its element tables refuse an undeclared key), so its route is the case
    #      above. The remedy the message writes, the metadata on the spec, which every placement reads, works.
    noted = QuadrupoleSpec(; name="QN", L=0.4, k1=1.7)
    set_param!(noted, :note, "cryostat A")
    nl = BeamLine("NL", noted)
    needle = "`note` is not a parameter the kind :quadrupole declares"
    @test occursin(needle, msg(() -> (line_entries(nl)[1].note = "cryostat B"))) &&
          isempty(getfield(line_entries(nl)[1], :overrides))
    m = msg(() -> with_overrides(Lattice(BeamLine("NL", noted)), "NL/QN" => (note = "cryostat B",)))
    @test occursin(needle, m) && occursin("with_overrides(\"NL\"): placement NL/QN", m)
    @test occursin(needle, msg(() -> O.LineEntry(noted, [("NL", 1), ("QN", 1)], Set{Symbol}(),
                                                 Dict{Symbol,Any}(:note => "cryostat B"))))
    @test occursin("set_param!(spec, :note, value)", msg(() -> (line_entries(nl)[1].note = "cryostat B")))
    set_param!(noted, :note, "cryostat B")
    @test getparam(line_entries(nl)[1], :note) == "cryostat B"
    # (2) The element table's convention keys, at their location (R1-5's last case).
    for (elem, key) in (("Q", :misalign_convention), ("P", :convention))
        at = "[lattices.GL.elements.$(elem)]\n"
        @test occursin(at, text)
        m = msg(() -> parse_machine(replace(text, at => at * "$(key) = \"middle\"\n"; count=1)))
        @test occursin("machine snapshot: at lattices.GL.elements.$(elem).$(key)", m) && occursin(":middle", m)
    end
    # ... and a kept-whole LINE table's own convention, by the same located check (plan step 5b's review, R1-6).
    at = "[lattices.GL.lines.GLIN]\n"
    @test occursin(at, text)
    m = msg(() -> parse_machine(replace(text, at => at * "misalign_convention = \"middle\"\n"; count=1)))
    @test occursin("machine snapshot: at lattices.GL.lines.GLIN.misalign_convention", m) && occursin(":middle", m)
    # (2b) The flag rule on the placement routes (R1-10), the flexible form's rule (a flag is a Bool, the numbers
    #      0 and 1 refused too: plan step 6, the owner's answer 5): a String is refused at the door, so the snapshot
    #      never writes a file it cannot read; a number equal to 0 or 1 is refused there too (until plan step 6 it
    #      was taken and the writer refused it, so a lattice that tracked could not be written, R1-15); the writer
    #      still refuses by name, at write, a value put past every door outside the declared class (as for an
    #      element table) rather than writing one the reader refuses.
    @test occursin("curved must be true or false", msg(() -> with_overrides(Lattice(fresh()), "GL/Q" => (curved="yes",))))
    @test occursin("bend_fringe must be true or false; got 0.5", msg(() -> (line_entries(fresh())[1].bend_fringe = 0.5)))
    @test occursin("bend_fringe must be true or false; got 1.0", msg(() -> with_overrides(Lattice(fresh()), "GL/Q" => (bend_fringe=1.0,))))
    v1 = Lattice(fresh())
    getfield(line_entries(v1.line)[1], :overrides)[:bend_fringe] = 1.0      # past every door: the raw table
    m = msg(() -> machine_toml(Machine(v1)))
    @test occursin("at lattices.GL.lines.GL.members[1].overrides.bend_fringe", m) && occursin("outside the type Bool", m)
    # (3) The stray-key rule at the `LineEntry` door (R1-6): a strength-route thin cavity given `e0` by a
    # hand-built placement is refused there, with the placement's path, not at compile.
    cav = ThinRFCavitySpec(400.8e6; strength=1.0e-3, gamma0=100.0)
    m = msg(() -> O.LineEntry(cav, [("GS", 1), ("C", 1)], Set{Symbol}(), Dict{Symbol,Any}(:e0 => 1.0e9)))
    @test occursin("placement GS/C", m) && occursin("stores `strength` with `e0`", m)
    @test O.LineEntry(cav, [("GS", 1), ("C", 1)], Set{Symbol}(), Dict{Symbol,Any}(:x_offset => 1.0e-4)) isa O.LineEntry
    # (4) Anti-vacuity: an accepted override passes every route and lands.
    line = fresh()
    line_entries(line)[1].x_offset = 1.0e-4
    @test getfield(line_entries(line)[1], :overrides) == Dict(:x_offset => 1.0e-4)
    v = with_overrides(Lattice(fresh()), "GL/P" => (convention = :madx,))
    @test getparam(line_entries(v.line)[4], :convention) === :madx
    @test parse_machine(machine_toml(Machine(v)))[:GL] == v
    # (5) Placement routes must run the list. Only the two spec writers
    # call the fold guard directly, and both must do so.
    calls(names) = _src_expr_sites(ex -> ex.head === :call && _callee_name(ex.args[1]) in names, _src_jl_files())
    routes = Set((s.file, s.func) for s in calls((:_check_placement_override, :_check_placement_overrides)))
    for r in (("src/elements/beam_line.jl", :setproperty!), ("src/elements/beam_line.jl", :LineEntry),
              ("src/lattice/overrides.jl", :_overrides_check_key), ("src/lattice/toml.jl", :_toml_decode_line))
        @test r in routes
    end
    adapters = Set(nameof.(O._PLACEMENT_OVERRIDE_GUARDS))
    guards = (:_reject_hook_placement_override, :_reject_line_placement_override,
              :_reject_element_placement_name, :_reject_folded_override, :_reject_undeclared_override)
    direct = Set((s.file, s.func, _callee_name(s.expr.args[1])) for s in calls(guards)
                 if _callee_name(s.expr.args[1]) !== s.func && !(s.func in adapters))
    @test direct == Set(("src/knowledge/Knowledge.jl", f, :_reject_folded_override)
                        for f in (:setproperty!, :set_param!))
end
@testset "knob_report sees a line's own knob parameters and a placement's knob override (fix batch 3, F-130)" begin
    # A girder whose own x_offset is a knob expression, or whose placement
    # carries a knob override, compiles knob-dependent (`_has_knob_parameters`
    # true; the wrap reads the resolved value) while the wiring report said
    # "No knob-driven parameters": `_knob_binding_sites!` descended a line
    # placement without visiting the line's own merged parameters. The two
    # walkers over one container agree now, and the agreement is asserted
    # for every container shape the report accepts.
    @knob kfix3.gx::Float64 = 1.0e-3
    @knob kfix3.k::Float64 = 1.7
    report(c) = (buf = IOBuffer(); knob_report(c; io=buf); String(take!(buf)))
    agree(c) = Octopus._has_knob_parameters(c) == !occursin("No knob-driven parameters", report(c))
    cryo = BeamLine("CRYO", QuadrupoleSpec(L=0.4, k1=1.7); x_offset=@knob_expr(kfix3.gx))
    outer = BeamLine("OUTER", cryo, DriftSpec(L=1.0))
    @test occursin("OUTER/CRYO :: x_offset = kfix3.gx  (= 0.001)", report(outer))
    @test agree(outer) && agree(cryo) && agree((outer,)) && agree([cryo])
    # the override form: a knob written on the kept-whole placement itself
    outer2 = BeamLine("OUTER2", BeamLine("CRYO2", QuadrupoleSpec(L=0.4, k1=1.7); y_offset=0.0), DriftSpec(L=1.0))
    outer2[1].x_offset = @knob_expr(kfix3.gx)
    @test occursin("OUTER2/CRYO2 :: x_offset = kfix3.gx", report(outer2))
    @test agree(outer2)
    # a bare line spec: its own parameters report under its name
    @test occursin("CRYO :: x_offset = kfix3.gx", report(cryo))
    # members inside the girder still report, each once, at their own
    # provenance path: a kept-whole sub-line never dissolved into its parent,
    # so its members' paths stay rooted at the sub-line (`entry_path`), while
    # the placement itself sits at the parent's path.
    cryo3 = BeamLine("CRYO3", ElementSpec{:quadrupole}(; L=0.4, kn=(0.0, @knob_expr(kfix3.k)));
                     x_offset=@knob_expr(kfix3.gx))
    out3 = report(BeamLine("O3", cryo3, DriftSpec(L=1.0)))
    @test occursin("O3/CRYO3 :: x_offset = kfix3.gx", out3)
    @test occursin("CRYO3/QUADRUPOLE :: kn[2] = kfix3.k", out3)
    @test occursin("Knob-driven parameters (2 site(s)", out3)
    # the prefix filter sees the line-level site too (a full knob path, which
    # a string prefix and a namespace predicate select alike)
    buf = IOBuffer()
    knob_report(BeamLine("O3", cryo3, DriftSpec(L=1.0)); prefix="kfix3.gx", io=buf)
    filtered = String(take!(buf))
    @test occursin("O3/CRYO3 :: x_offset", filtered) && !occursin("kn[2]", filtered)
    # knob-free containers stay loud about it, and agree
    @test agree(BeamLine("PLAIN", DriftSpec(L=1.0))) && agree((DriftSpec(L=1.0),))
    # the nested-kernel shape (machine description stage 2, D10): a knob inside
    # the Gaussian strong beam's `thin` kernel, where `kbb=@knob_expr(...)` is
    # stored, is seen by both walkers in every container shape the report
    # accepts -- a tuple, a vector, a line and a nested line -- and the report
    # names the knob
    @knob md2c2_gsb.kbb = 1.0e-4
    gsb = GaussianStrongBeamSpec(kbb=@knob_expr(md2c2_gsb.kbb), beta=(1.0, 1.0), sigma=(1e-3, 1e-3), ns=3, sigz=0.01)
    @test Octopus._has_knob_parameters(gsb)
    @test agree((gsb,)) && agree([gsb]) && agree(BeamLine("GSB", gsb)) &&
          agree(BeamLine("OUTER4", BeamLine("GSB", gsb), DriftSpec(L=1.0)))
    @test occursin("kbb = md2c2_gsb.kbb", report(BeamLine("GSB", gsb)))
end
@testset "find_entries by friendly type, the design note's mutation recipe, and the in-line hook refusal (fix batch 3, F-240)" begin
    # (a) `find_entries(line, QuadrupoleSpec)` -- the design note's own
    # example -- returned Int[] silently: `ElementSpec{:quadrupole}` is not a
    # subtype of the friendly type, an abstract type the registry keys the
    # kind's metadata by. A Type selector now matches the registered kind of
    # a friendly constructor (aliases such as RBendSpec included) as well as
    # the stored spec's own type; derived from the registry for EVERY kind.
    qf = QuadrupoleSpec(L=0.4, k1=1.7)
    dr = DriftSpec(L=1.0)
    cell = BeamLine("CELL", qf, dr, qf)
    @test find_entries(cell, QuadrupoleSpec) == [1, 3]
    @test find_entries(cell, QuadrupoleSpec) == find_entries(cell, ElementSpec{:quadrupole})
    @test find_entries(cell, DriftSpec) == [2]
    # A stored kernel (`ElementMeta.stored_kernel_of`, the API cleanup) is no line element and its builder no public type.
    friendly = [(F, m.spec_type) for (F, m) in Octopus.ELEMENT_META_BY_FRIENDLY_TYPE
                if m.kind !== :line && m.stored_kernel_of === nothing]
    @test length(friendly) >= 25
    all_line = BeamLine("ALL", unique(example_spec(S) for (_, S) in friendly)...)
    for (F, S) in friendly
        @testset let friendly_type = F
            @test find_entries(all_line, F) == find_entries(all_line, S)
            @test !isempty(find_entries(all_line, F))
        end
    end
    # a hook type and an abstract supertype still match by `isa`
    hooked = BeamLine("H", qf, ScheduledObserver(BPMObserver("b")), dr)
    @test find_entries(hooked, ScheduledObserver) == [2]
    @test find_entries(hooked, Octopus.AbstractElementSpec) == [1, 3]
    # (b) The design note's "a later `qf.params[:k1] = 1.9`" recipe neither
    # bumped `_SPEC_EPOCH` (a raw Dict write) nor was read (`k1` is folded
    # into `kn` at construction), so a reader following it tracked a stale
    # compile. The note now gives the property form, which does both; pinned
    # so the note and the code cannot drift apart again.
    e0 = Octopus._spec_epoch()
    qf.kn = (0.0, 1.9)
    @test Octopus._spec_epoch() == e0 + 1
    @test getparam(qf, :kn) == (0.0, 1.9)
    @test_throws ArgumentError qf.k1 = 1.9            # the folded name is refused, not stored
    e1 = Octopus._spec_epoch()
    cell[3].kn = (0.0, 1.8)                            # the note's "one magnet is different" row
    @test Octopus._spec_epoch() == e1 + 1
    @test getparam(cell[3], :kn) == (0.0, 1.8) && getparam(cell[1], :kn) == (0.0, 1.9)
    # (c) An in-line hook inside a line that compiles WHOLE -- an own-state
    # line, or a structural one placed inside a tuple or vector, which
    # `_element_tuple` keeps whole -- died with a raw `MethodError: no method
    # matching compile_runtime(::ScheduledObserver)` at the first execute!.
    # The line compile refuses it by name and says where a hook is honoured:
    # the task's bare `elements` argument, where the line dissolves (F-81 is
    # the task walkers' row; this is the compile seam's own refusal).
    hookline = BeamLine("CRYO", qf, ScheduledObserver(BPMObserver("b")), dr; x_offset=1.0e-4)
    err = try
        compile_runtime(hookline)
        nothing
    catch e
        e
    end
    @test err isa ArgumentError
    @test occursin("ScheduledObserver", sprint(showerror, err)) && occursin("CRYO", sprint(showerror, err))
    mkrep() = Phase6DRep(zeros(2), zeros(2), zeros(2), zeros(2), zeros(2), zeros(2))
    structural() = BeamLine("CELL", qf, ScheduledObserver(BPMObserver("b")), dr)
    @test_throws ArgumentError execute!(TrackingTask((structural(),)), mkrep(); turns=1)
    r = mkrep()
    execute!(TrackingTask(structural()), r; turns=1)   # bare: the line dissolves, the hook runs
    @test all(isfinite, r.x)
end
@testset "Patch: the exact inverse restores the transverse state, and z shifts by the two reference paths (fix batch 3, F-135)" begin
    # The PatchSpec docstring claimed "composing a patch with its exact
    # inverse is the identity". It is, in (x, px, y, py, pz); in z the
    # composite shifts every particle by one constant, because each patch
    # measures z against ITS OWN entrance reference particle (Bmad's
    # convention, `_patch_map`): the first against the old frame's reference,
    # which reaches the new face after a path R1 = s1/W33 (s1 the new origin's
    # s-coordinate), the second against the new frame's reference, whose path
    # back to the old face is R2 = -dz/W33. The constant is
    # R1 + R2 = (W31 dx + W32 dy + (W33 - 1) dz)/W33, zero for a pure roll, a
    # pure translation, or a rotation with no offset. Measured -1.033905e-3
    # for the fixture below (audit U18-11), equal to the derivation.
    dx, dy, dz, ax, ay, as = 0.03, -0.02, 0.4, 0.02, 0.017, 0.05
    W = Octopus._patch_rotation(Float64, ax, ay, as, false)
    # the :madx order with negated angles IS the transpose
    @test maximum(abs, collect(Octopus._fp_transpose(W) .- Octopus._patch_rotation(Float64, -ax, -ay, -as, true))) < 1.0e-16
    dp = .-Octopus._patch_apply(W, dx, dy, dz)        # the old origin seen from the new frame
    fwd = compile_runtime(PatchSpec(dx=dx, dy=dy, dz=dz, angle_x=ax, angle_y=ay, angle_s=as))
    inv = compile_runtime(PatchSpec(dx=dp[1], dy=dp[2], dz=dp[3], angle_x=-ax, angle_y=-ay, angle_s=-as,
                                    convention=:madx))
    c = (W[7] * dx + W[8] * dy + (W[9] - 1) * dz) / W[9]
    @test abs(c) > 1.0e-3                              # a visible constant, not roundoff
    for u in ((0.0, 0.0, 0.0, 0.0, 0.0, 0.0), (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3),
              (-2.0e-3, 1.0e-4, 3.0e-4, -2.0e-4, -5.0e-3, -1.0e-3))
        v = collect(inv(fwd(u...)...))
        @test maximum(abs, (v .- collect(u))[[1, 2, 3, 4, 6]]) < 1.0e-16
        @test abs((v[5] - u[5]) - c) < 1.0e-15
    end
    # the documented remedy: carry the constant in the inverse's t_offset
    inv_t = compile_runtime(PatchSpec(dx=dp[1], dy=dp[2], dz=dp[3], angle_x=-ax, angle_y=-ay, angle_s=-as,
                                      convention=:madx, t_offset=-c))
    u = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
    @test maximum(abs, collect(inv_t(fwd(u...)...) .- u)) < 1.0e-15
    # The docstring now says so (the audit's F-135 claim was the unqualified
    # sentence; this pins the qualified one).
    @test occursin("transverse coordinates and momenta", string(@doc(PatchSpec)))
end
@testset "Floor-plan documentation and dead code (fix batch 3, F-136, F-137)" begin
    # F-136: the floor-plan file opened with a "Draft ... installed only after
    # the audit commit lands" header; the `survey` docstring called the
    # descent of kept-whole sub-lines "the opposite choice from the arc
    # walker" after the task's arc walker (`_collect_spec_s!`, 2026-10-18)
    # began descending them too; the aperture theory note still claimed
    # byte-identical CPU/CUDA loss logs the `LossRecord` docstring retracted;
    # the `:line` help no longer says the assembly survey is STRAIGHT (closed
    # by F-171's batch, pinned here). F-137: `_floor_children` and
    # `_patch_reference_length` had no caller.
    src = joinpath(pkgdir(Octopus), "src", "elements")
    @test !startswith(first(readlines(joinpath(src, "floor_plan.jl"))), "# Draft")
    @test !occursin("opposite choice from the arc walker", string(@doc(Octopus.survey)))
    @test occursin("arc walker", string(@doc(Octopus.survey)))     # the relation is still stated
    note = read(joinpath(pkgdir(Octopus), "docs", "theory", "aperture_and_particle_loss.md"), String)
    @test !occursin("logs are byte-identical", note)
    @test occursin("ulp", note)                                    # the retraction's measurement is there
    @test !occursin("STRAIGHT", sprint(io -> element_help(io, :line)))
    @test !isdefined(Octopus, :_floor_children)
    @test !isdefined(Octopus, :_patch_reference_length)
    # the one-reference rule: no source file names either retired symbol
    hits = String[]
    for (root, _, files) in walkdir(joinpath(pkgdir(Octopus), "src")), f in files
        endswith(f, ".jl") || continue
        for (i, l) in enumerate(eachline(joinpath(root, f)))
            (occursin("_floor_children", l) || occursin("_patch_reference_length", l)) &&
                push!(hits, "$(f):$(i)")
        end
    end
    @test isempty(hits)
end
@testset "Unknown spec keys warn, placement keys bind, set_param! bumps the epoch" begin
    # 2026-08-05 audit open-queue U3-10/U13-1/U13-2. Every friendly
    # constructor documents open keyword storage, so unknown keys stay LEGAL
    # — but a typo of a physics parameter looked identical and tracked
    # silently (an out-of-schema e1=0.2 on a quadrupole shifts tracking by
    # 7.7e-7); construction now warns once naming the keys. The placement
    # keys compile_runtime consumes for EVERY kind (offsets, pitches, tilt,
    # ref_tilt, misalign_convention) are exempt and are now accepted by the
    # documented `spec.key = value` binding path, which used to reject them
    # on 17 of 30 kinds while compiling them happily. set_param! is the
    # deliberate-metadata door that bumps the recompile epoch the raw
    # params-Dict write skips.
    @test_logs (:warn, r"unknown parameter") match_mode = :any QuadrupoleSpec(
        L=0.3, k1=1.2, this_keyword_does_not_exist=1.0)
    # The offending key travels in the structured kwargs, which @test_logs
    # regexes do not inspect — so the "check the kwarg below" this comment
    # promised is done HERE, and was missing entirely (2026-08-05_b audit,
    # U18-5): a regression that warned about the RIGHT thing while naming the
    # WRONG key satisfied every assertion in this testset.
    @test_logs (:warn, r"unknown parameter") match_mode = :any ElementSpec{:quadrupole}(; bogus=2.0)
    let logs = Test.collect_test_logs() do
            ElementSpec{:quadrupole}(; bogus=2.0, alsobogus=3.0)
        end
        rec = only(filter(r -> r.level === Logging.Warn &&
                               occursin("unknown parameter", r.message), logs[1]))
        named = Set(Symbol.(rec.kwargs[:unknown]))
        @test named == Set((:bogus, :alsobogus))     # the payload, by name
        @test rec.kwargs[:kind] === :quadrupole
    end
    @test_logs DriftSpec(L=0.5, x_offset=1.0e-3)          # placement: silent
    d = DriftSpec(L=0.5)
    d.x_offset = 1.0e-3
    @test compile_runtime(d) isa Octopus.MisalignedElement
    e0 = Octopus._spec_epoch()
    set_param!(d, :my_note, "hello")
    @test Octopus._spec_epoch() == e0 + 1
    @test d.params[:my_note] == "hello"
end
@testset "Patch: deliberate change of reference frame" begin
    u0 = (1.2e-3, 3.1e-4, -0.8e-3, -1.7e-4, 2.0e-3, 4.0e-3)
    p(; kw...) = compile_runtime(PatchSpec(; kw...))

    @test isbits(p(angle_x=0.01))
    @test p(angle_x=0.01) isa Patch          # must NOT be wrapped as a misalignment
    @test collect(p()(u0...)) == collect(u0)  # no parameters is the identity

    # A patch composed with its inverse is the identity. This is the cheapest
    # check that the frame rotation is composed in the right direction: an
    # inverted W passes almost everything else.
    for (fwd, inv) in ((( dx=1.0e-3, dy=-2.0e-3, dz=0.05), (dx=-1.0e-3, dy=2.0e-3, dz=-0.05)),
                       ((angle_x=0.012,),  (angle_x=-0.012,)),
                       ((angle_y=-0.008,), (angle_y=0.008,)),
                       ((angle_s=0.3,),    (angle_s=-0.3,)),
                       ((t_offset=0.02,),  (t_offset=-0.02,)))
        @test collect(p(; inv...)(p(; fwd...)(u0...)...)) ≈ collect(u0) atol=1e-16
    end

    # 2026-08-05_b audit, U16-4. Every case above is SINGLE-parameter (or a pure
    # translation), and that is exactly why the defect below survived: with no
    # rotation the reference length and the reference particle's actual path
    # coincide, so all of them round-tripped at <= 6.7e-18.
    #
    # The patch's reference-length helper (retired as dead code in the
    # 2026-10-18 audit's fix batch 3, F-137; its history is in the `_patch_map`
    # docstring) returned the new origin's displacement PROJECTED
    # onto the new s axis, while the on-axis particle drifts the UNPROJECTED
    # distance to reach the face. A patch carrying both a dz and a
    # transverse-axis rotation therefore moved z by exactly dz*(cos(theta) - 1):
    # measured -1.943e-5 at (dz=0.23, angle_y=0.013) and -2.498e-3 at
    # (dz=0.50, angle_y=0.100).
    #
    # The invariant is exact and needs no tolerance: the reference particle is
    # what z is measured against, so a patch must leave its z alone. (Composing
    # a combined patch with negated parameters is NOT its inverse -- translation
    # and rotation do not commute, residual 3e-3 -- so the single-parameter
    # inverse sweep above cannot be extended to cover this.)
    for kw in ((dz=0.23, angle_y=0.013), (dz=1.20, angle_y=0.0125),
               (dz=0.50, angle_y=0.100), (dx=0.05, angle_y=0.013),
               (dy=-0.04, angle_x=0.02), (dz=0.31, angle_x=0.02, angle_y=0.017),
               (dx=0.03, dy=-0.02, dz=0.4, angle_x=0.02, angle_y=0.017, angle_s=0.05))
        @test p(; kw...)(0, 0, 0, 0, 0, 0)[5] == 0.0
    end

    # 2026-08-05_b audit, U16-5: a patch angle and a misalignment angle of the
    # same value roll OPPOSITE ways. Both share `_misalign_matrix` but apply it
    # in opposite senses -- the patch forms W*a, the frame changes form W'*a --
    # so `PatchSpec(angle_s = +psi)` and `tilt = +psi` are inverses. Neither
    # side is wrong (the misalignments are pinned against PTC at 5e-13, the
    # patch follows Bmad's track_a_patch); what was missing was any statement
    # that sharing the matrix does not mean sharing the sense. Pinned by
    # measurement so the relationship cannot drift silently: the EXACT
    # equality is the assertion, the inequality is its control.
    let psi = 0.37, uu = (4.0e-4, 1.0e-4, -2.0e-4, -1.5e-4, 1.2e-3, 2.0e-4)
        qq = compile_runtime(QuadrupoleSpec(L=0.4, k1=0.9, nst=4))
        tilted = collect(compile_runtime(QuadrupoleSpec(L=0.4, k1=0.9, nst=4, tilt=psi))(uu...))
        minus_plus = collect(p(angle_s=psi)(qq(p(angle_s=-psi)(uu...)...)...))
        plus_minus = collect(p(angle_s=-psi)(qq(p(angle_s=psi)(uu...)...)...))
        @test maximum(abs.(tilted .- minus_plus)) == 0.0
        @test maximum(abs.(tilted .- plus_minus)) > 1.0e-5
    end

    # A purely longitudinal patch IS a drift: the drift-to-the-new-face step is
    # what gives a patch an effective length, so dz must reproduce DriftSpec
    # exactly rather than merely relabel s.
    @test collect(p(dz=0.4)(u0...)) == collect(compile_runtime(DriftSpec(L=0.4))(u0...))

    # Which frame changes a drift is invariant under, and which it is not.
    # Free propagation is invariant under a transverse shift and under a roll,
    # because it is translation- and axially-symmetric. It is NOT invariant
    # under a pitch, which tilts the propagation axis -- the endpoint moves by
    # about L*theta. Getting this backwards would mean the position was not
    # being rotated along with the momentum.
    drift = compile_runtime(DriftSpec(L=1.5))
    ref = collect(drift(u0...))
    sandwich(tr, inv) = collect(p(; inv...)(drift(p(; tr...)(u0...)...)...))
    @test sandwich((dx=3.0e-3, dy=-2.0e-3), (dx=-3.0e-3, dy=2.0e-3)) ≈ ref atol=1e-16
    @test sandwich((angle_s=0.2,), (angle_s=-0.2,)) ≈ ref atol=1e-16
    pitched = sandwich((angle_x=5.0e-3,), (angle_x=-5.0e-3,))
    @test !isapprox(pitched, ref; atol=1e-6)
    @test maximum(abs.(pitched .- ref)) ≈ 1.5 * 5.0e-3 rtol=0.2

    # The patch composes its rotation with the SAME routine misalignments use,
    # which is what stops the two from drifting apart. That routine's order and
    # signs are pinned against PTC by quad_mis_all / cfbend_mis_all (all three
    # angles, 5e-13), so the patch inherits a validated convention rather than
    # carrying an unvalidated one of its own.
    @test Octopus._patch_rotation(Float64, 0.012, -0.008, 0.3, false) ==
          Octopus._misalign_matrix(Float64, -0.008, -0.012, 0.3, false)

    # A single rotation is order-independent, so the two conventions must agree
    # exactly -- which is precisely why one-axis reference cases cannot pin the
    # convention and why the multi-axis PTC cases are the ones that matter.
    for one in ((angle_x=0.012,), (angle_y=-0.008,), (angle_s=0.3,))
        @test collect(p(; one...)(u0...)) == collect(p(; one..., convention=:madx)(u0...))
    end
    # With two angles they differ, and the size is the point: the discrepancy is
    # the PRODUCT of the angles, and it lands at full second-order magnitude
    # because the rotation acts on the three-momentum whose longitudinal
    # component is ~1. At angle_x = 0.012 and angle_s = 0.3 that is 3.6e-3 in
    # the transverse momenta, which are themselves ~3e-4 -- an order of
    # magnitude larger than the quantity it perturbs. This is why picking the
    # convention by guess is not survivable, and why single-axis reference cases
    # cannot catch it.
    two = (angle_x=0.012, angle_s=0.3)
    diff = maximum(abs.(collect(p(; two...)(u0...)) .-
                        collect(p(; two..., convention=:madx)(u0...))))
    @test collect(p(; two...)(u0...)) != collect(p(; two..., convention=:madx)(u0...))
    @test diff ≈ 0.012 * 0.3 rtol=0.05
    @test_throws ArgumentError compile_runtime(PatchSpec(angle_x=0.01, convention=:bogus))

    # Symplectic: a rigid frame change is a canonical transformation.
    J = Float64[0 1 0 0 0 0; -1 0 0 0 0 0; 0 0 0 1 0 0; 0 0 -1 0 0 0; 0 0 0 0 0 1; 0 0 0 0 -1 0]
    el = p(dx=1.0e-3, dy=-2.0e-3, dz=0.05, angle_x=0.012, angle_y=-0.008, angle_s=0.3)
    h = 1.0e-7; M = zeros(6, 6)
    for j in 1:6
        up = collect(u0); dn = collect(u0); up[j] += h; dn[j] -= h
        M[:, j] = (collect(el(up...)) .- collect(el(dn...))) ./ (2h)
    end
    @test maximum(abs.(M' * J * M .- J)) < 1.0e-8

    # A dead particle stays dead.
    @test all(isnan, collect(el(NaN, NaN, NaN, NaN, NaN, NaN)))
end
# [MD2-C] Machine description stage 2, unit C: the friendly constructors accepting knob
# expressions (design D10), the fold sites and the expression arm of the effectiveness contract.

@testset "Machine description: the friendly constructors accept knob expressions (D10)" begin
    @knob md2c_ring.k1 = 1.5
    @knob md2c_ring.angle = 0.3
    @knob md2c_ring.e1 = 0.05
    @knob md2c_ring.L2 = 2.0
    @knob md2c_ring.zeta = 0.01
    @knob md2c_ring.xi = 1.2
    @knob md2c_ring.turns = 1000.0
    @knob md2c_ring.v = 1.0e-3
    @knob md2c_ring.f = 4.0e8
    @knob md2c_ring.e0 = 275.0e9
    @knob md2c_ring.boost = 0.012
    @knob md2c_ring.kbb = 1.0e-3
    @knob md2c_ring.ks = 0.35
    @knob md2c_ring.beta = 10.0
    @knob md2c_ring.sz = 1.0e-2
    @knob md2c_ring.s = 1.0e-3
    u = (2.3e-3, 4.1e-4, -1.7e-3, -3.2e-4, 1.5e-3, 9.0e-4)
    track(spec) = collect(compile_runtime(spec)(u...))
    k1_ref = KnobRef(Symbol("md2c_ring.k1"))

    # The quadrupole: the named strength folds into the kn tuple as a tree
    # beside the number, compiles bitwise equal to the numeric magnet while the
    # knob holds its value, and follows the knob.
    q_expr = QuadrupoleSpec(L=0.35, k1=@knob_expr(md2c_ring.k1))
    q_num = QuadrupoleSpec(L=0.35, k1=1.5)
    @test getparam(q_expr, :kn) == (0.0, k1_ref)
    @test getparam(q_expr, :kn) isa Tuple{Float64,KnobRef}
    @test track(q_expr) == track(q_num)
    @test compile_runtime(q_expr) == compile_runtime(q_num)
    @test track(q_num) != track(QuadrupoleSpec(L=0.35, k1=1.6))     # the strength reaches the map
    set_knob!("md2c_ring.k1", 1.6)
    @test track(q_expr) == track(QuadrupoleSpec(L=0.35, k1=1.6))
    set_knob!("md2c_ring.k1", 1.5)
    # The typed form: the number lands in Float32, the tree stays a tree, the
    # stored type is honoured by the compile.
    q32_expr = QuadrupoleSpec{Float32}(L=0.35, k1=@knob_expr(md2c_ring.k1))
    @test getparam(q32_expr, :kn) == (0.0f0, k1_ref)
    @test getparam(q32_expr, :kn) isa Tuple{Float32,KnobRef}
    @test getparam(q32_expr, :numeric_type) === Float32
    @test track(q32_expr) == track(QuadrupoleSpec{Float32}(L=0.35, k1=1.5))
    @test track(q32_expr) != track(q_num)                            # Float32 rounding is visible
    @test compile_runtime(q32_expr) isa Octopus.LatticeMagnet{<:Any,Float32}
    # The kn spelling with a tree inside, and the general multipole's named order.
    @test getparam(QuadrupoleSpec(L=0.35, kn=(0.0, @knob_expr(md2c_ring.k1))), :kn) == (0.0, k1_ref)
    @test getparam(MultipoleSpec(L=0.1, k3=@knob_expr(md2c_ring.ks)), :kn) == (0.0, 0.0, 0.0, KnobRef(Symbol("md2c_ring.ks")))
    @test track(MultipoleSpec(L=0.1, k3=@knob_expr(md2c_ring.ks))) == track(MultipoleSpec(L=0.1, k3=0.35))
    # The two spellings of one strength stay contradictory with a tree on either side.
    for (kw, msg) in ((Dict(:k1 => 1.0, :kn => (0.0, @knob_expr(md2c_ring.k1))), "k1 and a nonzero kn[2]"),
                      (Dict(:k1 => @knob_expr(md2c_ring.k1), :kn => (0.0, 1.0)), "k1 and a nonzero kn[2]"))
        err = try
            QuadrupoleSpec(; L=0.35, kw...)
            nothing
        catch e
            e
        end
        @test err isa ArgumentError && occursin(msg, sprint(showerror, err))
    end

    # The sector bend: h = b0 = angle / L as one division tree, the angle
    # keyword consumed, the compile equal to the numeric bend.
    s_expr = SBendSpec(L=1.0, angle=@knob_expr(md2c_ring.angle))
    @test string(getparam(s_expr, :h)) == "md2c_ring.angle / 1.0"
    @test getparam(s_expr, :b0) == getparam(s_expr, :h) && !haskey(Octopus.params(s_expr), :angle)
    @test track(s_expr) == track(SBendSpec(L=1.0, angle=0.3))
    @test track(SBendSpec(L=1.0, angle=0.3)) != track(SBendSpec(L=1.0, angle=0.31))
    @test track(SBendSpec{Float32}(L=1.0, angle=@knob_expr(md2c_ring.angle))) == track(SBendSpec{Float32}(L=1.0, angle=0.3))
    set_knob!("md2c_ring.angle", 0.31)
    @test track(s_expr) == track(SBendSpec(L=1.0, angle=0.31))
    set_knob!("md2c_ring.angle", 0.3)
    # A knob length divides as well; the numeric zero length is still refused.
    s_L = SBendSpec(L=@knob_expr(md2c_ring.L2), angle=0.3)
    @test string(getparam(s_L, :h)) == "0.3 / md2c_ring.L2"
    @test track(s_L) == track(SBendSpec(L=2.0, angle=0.3))
    @test_throws ArgumentError SBendSpec(L=0.0, angle=0.3)
    # A knob length resolving to 0 is the division the numeric form refuses:
    # h = b0 = Inf at compile, refused there by name (the numeric path never
    # reaches the compile with it).
    set_knob!("md2c_ring.L2", 0.0)
    msg_L0 = sprint(showerror, try compile_runtime(s_L); nothing catch e; e end)
    set_knob!("md2c_ring.L2", 2.0)
    @test occursin("ElementSpec{:sbend}: h = Inf is not finite", msg_L0) && occursin("knob L at 0", msg_L0)
    @test track(s_L) == track(SBendSpec(L=2.0, angle=0.3))                  # restored, compiles again
    # A literal beside a knob expression becomes a Float64 tree literal only
    # when Float64 holds it exactly: a BigFloat third, which the numeric twin
    # keeps as a BigFloat h, is refused by name with the remedy; a Float64
    # folds, and so does a rational, which the fold site floats first exactly
    # as the numeric twin does.
    @knob md2c2_node.a = 0.3
    err_big = try
        SBendSpec(L=big"1"/3, angle=@knob_expr(md2c2_node.a))
        nothing
    catch e
        e
    end
    @test err_big isa ArgumentError
    msg_big = sprint(showerror, err_big)
    @test occursin("BigFloat as a literal", msg_big) && occursin("@knob_expr", msg_big) && occursin("wide value", msg_big)
    @test string(getparam(SBendSpec(L=1//2, angle=@knob_expr(md2c2_node.a)), :h)) == "md2c2_node.a / 0.5"
    @test_throws ArgumentError Octopus._knob_node(1//3)                        # the node rule itself, on a rational
    @test track(SBendSpec(L=1.0, angle=@knob_expr(md2c2_node.a))) == track(SBendSpec(L=1.0, angle=0.3))
    # A bare knob expression for the strength tuple is the 1-tuple a bare
    # number already is.
    @test getparam(ThinDipoleSpec(knl=@knob_expr(md2c2_node.a)), :knl) == (KnobRef(Symbol("md2c2_node.a")),)
    @test getparam(ThinDipoleSpec(knl=0.3), :knl) == (0.3,)
    @test track(ThinDipoleSpec(knl=@knob_expr(md2c2_node.a))) == track(ThinDipoleSpec(knl=0.3))
    # The rectangular bend: the half angle added to each face as a tree.
    r_expr = RBendSpec(L=1.0, angle=@knob_expr(md2c_ring.angle), e1=@knob_expr(md2c_ring.e1))
    @test string(getparam(r_expr, :e1)) == "md2c_ring.e1 + md2c_ring.angle / 2.0"
    @test string(getparam(r_expr, :e2)) == "0.0 + md2c_ring.angle / 2.0"
    @test track(r_expr) == track(RBendSpec(L=1.0, angle=0.3, e1=0.05))
    @test track(RBendSpec(L=1.0, angle=0.3, e1=0.05)) != track(RBendSpec(L=1.0, angle=0.3, e1=0.06))
    # The MAD-X chord: a knob chord folds to the arc through the numeric half
    # angle; a knob angle under the chord is refused by name, with the remedy.
    r_chord = RBendSpec(chord=@knob_expr(md2c_ring.L2), angle=0.3)
    @test string(getparam(r_chord, :L)) == "(md2c_ring.L2 * 0.15) / $(repr(sin(0.15)))"
    @test track(r_chord) == track(RBendSpec(chord=2.0, angle=0.3))
    err_chord = try
        RBendSpec(chord=2.0, angle=@knob_expr(md2c_ring.angle))
        nothing
    catch e
        e
    end
    @test err_chord isa ArgumentError
    msg_chord = sprint(showerror, err_chord)
    @test occursin("chord", msg_chord) && occursin("knob expression", msg_chord) && occursin("give L", msg_chord)

    # One representative per converted file. Each pair compiles bitwise equal
    # while the knob holds the number, and the knob reaches the map.
    # The linear maps (crab_dispersion stands for the three): the typed-by-hand
    # coefficient is stored as the tree, in the untyped and the Float32 form.
    cd_expr = CrabDispersionSpec(zeta1=@knob_expr(md2c_ring.zeta))
    @test getparam(cd_expr, :zeta1) == KnobRef(Symbol("md2c_ring.zeta"))
    @test track(cd_expr) == track(CrabDispersionSpec(zeta1=0.01))
    @test track(CrabDispersionSpec{Float32}(zeta1=@knob_expr(md2c_ring.zeta))) == track(CrabDispersionSpec{Float32}(zeta1=0.01))
    set_knob!("md2c_ring.zeta", 0.02)
    @test track(cd_expr) == track(CrabDispersionSpec(zeta1=0.02)) && track(cd_expr) != track(CrabDispersionSpec(zeta1=0.01))
    set_knob!("md2c_ring.zeta", 0.01)
    @test track(MomentumDispersionSpec(eta1=@knob_expr(md2c_ring.zeta))) == track(MomentumDispersionSpec(eta1=0.01))
    @test track(XYCouplingSpec(r1=@knob_expr(md2c_ring.zeta))) == track(XYCouplingSpec(r1=0.01))
    # The chromaticity kick: a tree inside the xi pair and inside the beta tuple.
    ck_expr = ChromaticityKickSpec(xi=(@knob_expr(md2c_ring.xi), 1.0), beta=(10.0, 10.0))
    @test getparam(ck_expr, :xi) == (KnobRef(Symbol("md2c_ring.xi")), 1.0)
    @test track(ck_expr) == track(ChromaticityKickSpec(xi=(1.2, 1.0), beta=(10.0, 10.0)))
    @test track(ChromaticityKickSpec(xi=(1.2, 1.0), beta=(@knob_expr(md2c_ring.beta), 10.0))) ==
          track(ChromaticityKickSpec(xi=(1.2, 1.0), beta=(10.0, 10.0)))
    @test track(ChromaticityKickSpec(xi=(1.2, 1.0), beta=(10.0, 10.0))) != track(ChromaticityKickSpec(xi=(1.3, 1.0), beta=(10.0, 10.0)))
    # The radiation element: a damping time as a tree (the deterministic
    # damping-only map, so the two fresh RNG streams play no part).
    lr_expr = LumpedRadSpec(damping_turns=(@knob_expr(md2c_ring.turns), 1000.0, 1000.0), is_excitation=false)
    @test getparam(lr_expr, :damping_turns) == (KnobRef(Symbol("md2c_ring.turns")), 1000.0, 1000.0)
    @test track(lr_expr) == track(LumpedRadSpec(damping_turns=(1000.0, 1000.0, 1000.0), is_excitation=false))
    # The crab cavity: a harmonic strength and the frequency as trees; the
    # frequency's finite-and-nonzero check moves to the compile.
    cc_num = ThinCrabCavitySpec(frequency=4.0e8, N=1, strengthX=(1.0e-3,))
    @test track(ThinCrabCavitySpec(frequency=4.0e8, N=1, strengthX=(@knob_expr(md2c_ring.v),))) == track(cc_num)
    @test track(ThinCrabCavitySpec(frequency=@knob_expr(md2c_ring.f), N=1, strengthX=(1.0e-3,))) == track(cc_num)
    @test track(ThinCrabCavitySpec{1,Float32}(@knob_expr(md2c_ring.f); strengthX=(@knob_expr(md2c_ring.v),))) ==
          track(ThinCrabCavitySpec{1,Float32}(4.0e8; strengthX=(1.0e-3,)))
    set_knob!("md2c_ring.f", 0.0)
    err_f = try
        track(ThinCrabCavitySpec(frequency=@knob_expr(md2c_ring.f), N=1, strengthX=(1.0e-3,)))
        nothing
    catch e
        e
    end
    set_knob!("md2c_ring.f", 4.0e8)
    @test err_f isa ArgumentError && occursin("frequency must be finite and nonzero", sprint(showerror, err_f))
    # The Lorentz boosts: the positional and the keyword angle.
    @test track(LorentzBoostSpec(@knob_expr(md2c_ring.boost))) == track(LorentzBoostSpec(0.012))
    @test track(LorentzBoostSpec(angle=@knob_expr(md2c_ring.boost))) == track(LorentzBoostSpec(0.012))
    @test track(LorentzBoostSpec{Float32}(@knob_expr(md2c_ring.boost))) == track(LorentzBoostSpec{Float32}(0.012))
    @test track(RevLorentzBoostSpec(@knob_expr(md2c_ring.boost))) == track(RevLorentzBoostSpec(0.012))
    @test track(LorentzBoostSpec(0.012)) != track(LorentzBoostSpec(0.013))
    # The solenoid: its own strength beside the folded multipole content.
    so_expr = SolenoidSpec(L=2.0, ks=@knob_expr(md2c_ring.ks))
    @test getparam(so_expr, :ks) == KnobRef(Symbol("md2c_ring.ks"))
    @test track(so_expr) == track(SolenoidSpec(L=2.0, ks=0.35))
    @test track(SolenoidSpec(L=2.0, ks=0.35)) != track(SolenoidSpec(L=2.0, ks=0.36))
    # The cavities: the strength directly, and the voltage derivation as the
    # trees of reference_beta_gamma and rf_strength when e0 is a knob.
    b0, g0 = Octopus.reference_beta_gamma(275.0e9, Octopus.PMASS_EV)
    rf_expr = ThinRFCavitySpec(4.0e8; strength=@knob_expr(md2c_ring.v), gamma0=g0)
    @test getparam(rf_expr, :strength) == KnobRef(Symbol("md2c_ring.v"))
    @test track(rf_expr) == track(ThinRFCavitySpec(4.0e8; strength=1.0e-3, gamma0=g0))
    @test track(ThinRFCavitySpec{Float32}(4.0e8; strength=@knob_expr(md2c_ring.v), gamma0=g0)) ==
          track(ThinRFCavitySpec{Float32}(4.0e8; strength=1.0e-3, gamma0=g0))
    # The voltage route stores the knob expression as its `e0` input and the other inputs as given (API
    # migration stage 6; until then it stored the trees of reference_beta_gamma and rf_strength); the
    # compile derives the triple from the resolved input, equal to the literal call's below.
    rf_volt = ThinRFCavitySpec(4.0e8; voltage=12.0e6, e0=@knob_expr(md2c_ring.e0), mc2=Octopus.PMASS_EV)
    @test getparam(rf_volt, :e0) == KnobRef(Symbol("md2c_ring.e0")) && getparam(rf_volt, :mc2) === Octopus.PMASS_EV &&
          getparam(rf_volt, :voltage) === 12.0e6 && getparam(rf_volt, :charge) === 1 &&
          !hasparam(rf_volt, :strength) && !hasparam(rf_volt, :beta0) && !hasparam(rf_volt, :gamma0)
    @test track(rf_volt) == track(ThinRFCavitySpec(4.0e8; voltage=12.0e6, e0=275.0e9, mc2=Octopus.PMASS_EV))
    @test track(rf_expr) != track(ThinRFCavitySpec(4.0e8; strength=1.1e-3, gamma0=g0))
    @test track(ThinAcceleratingCavitySpec(4.0e8; strength=@knob_expr(md2c_ring.v), gamma0=g0)) ==
          track(ThinAcceleratingCavitySpec(4.0e8; strength=1.0e-3, gamma0=g0))
    err_h = try
        ThinRFCavitySpec(; harmon=@knob_expr(md2c_ring.v), strength=1.0e-3, gamma0=g0)
        nothing
    catch e
        e
    end
    @test err_h isa ArgumentError
    @test occursin("harmon cannot be a knob expression", sprint(showerror, err_h)) && occursin("frequency", sprint(showerror, err_h))
    # The compile repeats the construction path's value checks on the values
    # it reads -- resolved knobs and the flexible form's literals alike -- by
    # name: the frequency positive and finite, gamma0 >= 1, and for the
    # accelerating cavity an exit pair above the rest energy. (Stage 2 review
    # of unit C, findings 3 and 4: a knob frequency of -1, a knob beta0 of 0.5
    # beside gamma0 = 293 and a knob strength of -5 all compiled and tracked
    # before. Since the API cleanup, owner decisions 4 and 6 of 2026-12-05, a
    # knob beta0 cannot be built at all: beta0 is derived from gamma0 at
    # compile, the pair spelling refused by name at construction.)
    @knob md2c2_rf.f = 4.0e8
    @knob md2c2_rf.g::Float64
    set_knob!("md2c2_rf.g", g0)                 # the @knob right-hand side is a knob expression, not a variable
    @knob md2c2_rf.s = 1.0e-3
    refusal(f) = sprint(showerror, try f(); nothing catch e; e end)
    rf_k = ThinRFCavitySpec(@knob_expr(md2c2_rf.f); strength=1.0e-3, gamma0=@knob_expr(md2c2_rf.g))
    @test track(rf_k) == track(ThinRFCavitySpec(4.0e8; strength=1.0e-3, gamma0=g0))
    set_knob!("md2c2_rf.f", -1.0)
    @test occursin("ThinRFCavitySpec: frequency must be positive and finite, got -1.0", refusal(() -> compile_runtime(rf_k)))
    set_knob!("md2c2_rf.f", 4.0e8)
    msg_pair = refusal(() -> ThinRFCavitySpec(@knob_expr(md2c2_rf.f); strength=1.0e-3, beta0=@knob_expr(md2c2_rf.g),
                                              gamma0=@knob_expr(md2c2_rf.g)))
    @test occursin("the `beta0` plus `gamma0` spelling", msg_pair) && occursin("removed in the API cleanup", msg_pair)
    set_knob!("md2c2_rf.g", -g0)            # no particle: refused by name at compile, never in a sqrt
    @test occursin("ThinRFCavitySpec: gamma0 = $(-g0) is below 1", refusal(() -> compile_runtime(rf_k)))
    set_knob!("md2c2_rf.g", g0)
    @test track(rf_k) == track(ThinRFCavitySpec(4.0e8; strength=1.0e-3, gamma0=g0))   # restored, compiles again
    # the flexible form: literals never checked at construction, refused at compile; its `beta0` refused by
    # name at construction (the removed spelling)
    flex_rf(; kw...) = ElementSpec{:thin_rf_cavity}(; frequency=4.0e8, strength=1.0e-3, gamma0=g0, kw...)
    @test track(flex_rf()) == track(rf_k)
    @test occursin("frequency must be positive and finite, got 0.0", refusal(() -> compile_runtime(flex_rf(frequency=0.0))))
    @test occursin("removed in the API cleanup", refusal(() -> flex_rf(beta0=0.99, gamma0=100.0)))
    @test occursin("gamma0 = 0.5 is below 1", refusal(() -> compile_runtime(flex_rf(gamma0=0.5))))
    # the Float32 typed form keeps gamma0 at the precision given and derives beta0 from it at compile, and the
    # untyped form given Float32 inputs derives a Float32 pair while compiling in Float64: both compile (no
    # pair check, owner decision 4)
    @test compile_runtime(ThinRFCavitySpec{Float32}(4.0e8; strength=1.0e-3, gamma0=g0)) isa Octopus.ThinRFCavity{<:Any,Float32}
    @test compile_runtime(ThinRFCavitySpec(4.008f8; voltage=1.2f7, e0=2.75f11, mc2=Float32(Octopus.PMASS_EV))) isa Octopus.ThinRFCavity{<:Any,Float64}
    # the accelerating cavity: a knob strength that decelerates the reference
    # to (-1: exit gamma near 0) or past (-5: exit gamma below -1) its rest
    # energy is refused by name, at both values
    acc_k = ThinAcceleratingCavitySpec(4.0e8; strength=@knob_expr(md2c2_rf.s), gamma0=g0)
    @test track(acc_k) == track(ThinAcceleratingCavitySpec(4.0e8; strength=1.0e-3, gamma0=g0))
    for s in (-1.0, -5.0)
        set_knob!("md2c2_rf.s", s)
        msg_acc = refusal(() -> compile_runtime(acc_k))
        @test occursin("ThinAcceleratingCavitySpec: the design gain decelerates the reference below its rest energy", msg_acc) &&
              occursin("strength = $(s)", msg_acc)
    end
    set_knob!("md2c2_rf.s", 1.0e-3)
    @test track(acc_k) == track(ThinAcceleratingCavitySpec(4.0e8; strength=1.0e-3, gamma0=g0))
    @test occursin("decelerates the reference below its rest energy",
                   refusal(() -> compile_runtime(ElementSpec{:thin_accelerating_cavity}(; frequency=4.0e8, strength=-5.0, gamma0=g0))))
    @test occursin("gamma0 = $(-g0) is below 1",
                   refusal(() -> compile_runtime(ElementSpec{:thin_accelerating_cavity}(; frequency=4.0e8, strength=1.0e-3, gamma0=-g0))))

    # The strong beam: kbb, a centroid component and sigz as trees; the knob
    # inside the nested thin kernel resolves with its parent and moves it.
    gs_num = GaussianStrongBeamSpec(kbb=1.0e-3, beta=(1.0, 1.0), sigma=(1.0e-4, 1.0e-4), ns=3, sigz=1.0e-2, center=(1.0e-3, 0.0, 0.0))
    gs_expr = GaussianStrongBeamSpec(kbb=@knob_expr(md2c_ring.kbb), beta=(1.0, 1.0), sigma=(1.0e-4, 1.0e-4), ns=3,
                                     sigz=@knob_expr(md2c_ring.sz), center=(@knob_expr(md2c_ring.s), 0.0, 0.0))
    @test getparam(getparam(gs_expr, :thin), :kbb) == KnobRef(Symbol("md2c_ring.kbb"))
    @test Octopus._has_knob_parameters(gs_expr)
    @test track(gs_expr) == track(gs_num)
    set_knob!("md2c_ring.kbb", 1.1e-3)
    @test track(gs_expr) != track(gs_num)
    set_knob!("md2c_ring.kbb", 1.0e-3)
    # The task-level arm for the nested kernel: a task over a line holding the
    # Gaussian strong beam tracks differently after `set_knob!` at its next
    # `execute!`, without being rebuilt -- the epoch gate sees the knob inside
    # the kernel. One particle, one turn, the same start each time.
    gs_task = TrackingTask((DriftSpec(L=0.5), gs_expr, DriftSpec(L=0.5)))
    run_gs() = (rep = Phase6DRep([2.0e-4], [0.0], [1.0e-4], [0.0], [0.0], [0.0]);
                execute!(gs_task, rep; turns=1);
                collect(Iterators.flatten(map(Array, Octopus.coordinate_arrays(rep)))))
    gs_before = run_gs()
    @test gs_before == run_gs()                               # a repeat at the same knob is identical
    set_knob!("md2c_ring.kbb", 1.1e-3)
    gs_moved = run_gs()
    set_knob!("md2c_ring.kbb", 1.0e-3)
    @test gs_moved != gs_before && run_gs() == gs_before      # the move reached the task, and reverts
    @test track(GaussianStrongBeamSpec(kbb=1.0e-3, beta=(1.0, 1.0), sigma=(1.0e-4, 1.0e-4), ns=3, sigz=1.0e-2, angle=(@knob_expr(md2c_ring.boost), 0.0, 0.0))) ==
          track(GaussianStrongBeamSpec(kbb=1.0e-3, beta=(1.0, 1.0), sigma=(1.0e-4, 1.0e-4), ns=3, sigz=1.0e-2, angle=(0.012, 0.0, 0.0)))
    # The covariance inputs are a derivation validated at construction: refused
    # by name, with the remedy; so is the inert longitudinal component.
    for (kw, needle) in ((Dict(:beta => (@knob_expr(md2c_ring.beta), 1.0)), "beta cannot be a knob expression"),
                         (Dict(:sigma => (@knob_expr(md2c_ring.s), 1.0e-4)), "sigma cannot be a knob expression"),
                         (Dict(:angle => (0.0, 0.0, @knob_expr(md2c_ring.boost))), "angle[3] cannot be a knob expression"))
        base = Dict{Symbol,Any}(:kbb => 1.0e-3, :beta => (1.0, 1.0), :sigma => (1.0e-4, 1.0e-4), :ns => 3, :sigz => 1.0e-2)
        err = try
            GaussianStrongBeamSpec(; merge(base, kw)...)
            nothing
        catch e
            e
        end
        @test err isa ArgumentError
        msg = sprint(showerror, err)
        @test occursin(needle, msg)
        @test occursin("ElementSpec{:thin_strong_beam}", msg) || occursin("transverse component", msg)
    end
    # A thin kind: the integrated strength tuple with a tree inside.
    tq_expr = ThinQuadrupoleSpec(knl=(0.0, @knob_expr(md2c_ring.ks)))
    @test getparam(tq_expr, :knl) == (0.0, KnobRef(Symbol("md2c_ring.ks")))
    @test track(tq_expr) == track(ThinQuadrupoleSpec(knl=(0.0, 0.35)))
    @test track(ThinQuadrupoleSpec(knl=(0.0, 0.35))) != track(ThinQuadrupoleSpec(knl=(0.0, 0.36)))
    # The optics point keeps refusing expressions, now by name and with the
    # measured numbers behind the decision (the untyped and the typed form).
    for build in (() -> LinearOptics(; beta=(@knob_expr(md2c_ring.beta), 1.0, 1.0)),
                  () -> LinearOptics{Float64}(; beta=(@knob_expr(md2c_ring.beta), 1.0, 1.0)),
                  () -> LinearOptics(; beta=(10.0, 1.0, 1.0), zeta=(@knob_expr(md2c_ring.zeta), 0.0, 0.0, 0.0)))
        err = try
            build()
            nothing
        catch e
            e
        end
        @test err isa ArgumentError
        msg = sprint(showerror, err)
        @test occursin("cannot hold a knob expression", msg) && occursin("flat keywords", msg)
        @test occursin("stage 2 decision rule", msg) && occursin("46 in all", msg) && occursin("machine_description_stage2_2026_11_25.md", msg)
    end
    @test occursin("LinearOptics: beta ", sprint(showerror, try LinearOptics(; beta=(@knob_expr(md2c_ring.beta), 1.0, 1.0)) catch e; e end))
    @test occursin("LinearOptics: zeta ", sprint(showerror, try LinearOptics(; beta=(10.0, 1.0, 1.0), zeta=(@knob_expr(md2c_ring.zeta), 0.0, 0.0, 0.0)) catch e; e end))
    @test LinearOptics(; beta=(10.0, 1.0, 1.0)) isa LinearOptics{Float64}
end
if _lane_gate("Machine description: the effectiveness contract's expression arm")
@testset "Machine description: the effectiveness contract's expression arm" begin
    @knob md2c_arm.angle = 0.3
    @knob md2c_arm.beta = 10.0
    r = validate(ElementParameterEffectivenessContract())
    @test r.passed
    for key in (:expression_checked, :expression_checked_names, :expression_refused, :expression_refused_unnamed,
                :expression_inapplicable, :expression_failures, :expression_kinds_checked,
                :expression_kinds_refused_only, :expression_kinds_without_candidates,
                :expression_kinds_without_constructor)
        @test haskey(r.metrics, key)
    end
    # The ratchet: today's count, measured 2026-11-24 on the probes the numeric
    # sweep uses (347 floating-point scalars and tuples across 30 kinds). Raise
    # it when a probe or a kind grows; never lower it.
    # The distributed family adds 32 expression-consumer checks (2026-11-29).
    @testset let expression_checked_floor = 379
        @test r.metrics[:expression_checked] >= expression_checked_floor
    end
    @test r.metrics[:expression_checked] == length(r.metrics[:expression_checked_names])
    @test "quadrupole.kn" in r.metrics[:expression_checked_names] && "sbend.angle" in r.metrics[:expression_checked_names]
    @test isempty(r.metrics[:expression_refused_unnamed])
    # The refusal classifier the arm applies, on the real refusals the
    # constructors keep: each names the parameter it refuses and a remedy, and
    # is unnamed when asked about a parameter it does not mention. The REAL
    # text of the generic eager-conversion error -- what a site never widened
    # throws -- says "knob expression" and offers two remedies, and stays
    # unnamed even for a key its remedy happens to spell (`param`); a remedy
    # without the phrase is unnamed too.
    for (build, key) in ((() -> RBendSpec(chord=2.0, angle=@knob_expr(md2c_arm.angle)), :angle),
                         (() -> GaussianStrongBeamSpec(kbb=1.0e-3, beta=(@knob_expr(md2c_arm.beta), 1.0), sigma=(1.0e-4, 1.0e-4), ns=3, sigz=1.0e-2), :beta),
                         (() -> LinearOptics(; beta=(@knob_expr(md2c_arm.beta), 1.0, 1.0)), :beta))
        msg = sprint(showerror, try build(); nothing catch e; e end)
        @test Octopus._expression_refusal_named(msg, key)
        @test !Octopus._expression_refusal_named(msg, :md2c_arm_absent)
    end
    generic = sprint(showerror, try Float64(KnobRef(Symbol("md2c_arm.angle"))); nothing catch e; e end)
    @test occursin("knob expression", generic) && occursin("knob_value", generic) && occursin(" param=", generic)
    @test !Octopus._expression_refusal_named(generic, :param)
    @test !Octopus._expression_refusal_named("give L instead", :L)
    # Every kind with a friendly constructor is accounted for exactly once:
    # checked, refused only, or without a floating-point candidate.
    with_ctor = sort!([m.kind for m in (Octopus._element_meta_or_nothing(T) for T in Octopus.registered_element_specs())
                       if m !== nothing && m.friendly_constructor !== nothing])
    accounted = vcat(r.metrics[:expression_kinds_checked], r.metrics[:expression_kinds_refused_only],
                     r.metrics[:expression_kinds_without_candidates])
    @test sort(accounted) == with_ctor && allunique(accounted)
    @test isempty(r.metrics[:expression_kinds_without_constructor])
    @test :quadrupole in r.metrics[:expression_kinds_checked] && :gaussian_strong_beam in r.metrics[:expression_kinds_checked]
    @test all(p -> last(p) isa Symbol, r.metrics[:expression_inapplicable])
    @test occursin("expression arm: $(r.metrics[:expression_checked]) parameters", r.message)
    # The arm's knobs are forgotten, whatever the verdict.
    @test isempty(list_knobs("md2c_effect"))
end

end # _lane_gate("Machine description: the effectiveness contract's expression arm")
# The flat reference-program boundary map and the numerical targets of
# docs/theory/reference_ramp.md. The program is part of the task, and the
# phase companion is an ordinary program knob on its cavity.
@testset "Reference ramp: the boundary map damps the emittance exactly, a flat program is the identity, and the receipts say so (targets 1, 4)" begin
    O = Octopus
    cpu = CPUThreadsExecutionPolicy(threads=1)
    # A linear 4D rotation (beta_x = 10 m, beta_y = 5 m, tunes 0.31 and 0.27)
    # beside R56 = -alpha_c C: exactly linear and symplectic, so the rms
    # emittance of ANY distribution is invariant through it to rounding, and
    # the ramp's boundary map is the only thing that moves it.
    C = 100.0; alpha_c = 0.2
    rot(beta, mu) = (cos(mu), beta * sin(mu), -sin(mu) / beta, cos(mu))
    ax, bx, cx, dx = rot(10.0, 2pi * 0.31); ay, by, cy, dy = rot(5.0, 2pi * 0.27)
    ring = Linear6DSpec(matrix=[ax bx 0 0 0 0; cx dx 0 0 0 0; 0 0 ay by 0 0; 0 0 cy dy 0 0;
                                0 0 0 0 1.0 -alpha_c * C; 0 0 0 0 0 1.0])
    # A staircase: 10 MeV every 10 turns, so the recompiles are countable and
    # the turns between steps are a control (the identity on epsilon P0).
    program = [2.5e9 + 1.0e7 * floor(n / 10) for n in 0:99]
    energy = @knob mdc1.E0 = TurnProgram(program; name="mdc1")
    ref = ReferenceParticle(:proton; E0=energy)
    # The design reference is the machine's saved data (a lattice carried it until API migration stage 4C;
    # amendment 26): the ramp's run check compares it with the ramp's reference, structurally.
    lat = Machine(Lattice(BeamLine("mdc1", ring); knob_root=:mdc1);
                  data=Dict(:design_references => Dict{Symbol,Any}(:mdc1 => ref)))
    N = 10_000
    function fresh(seed)
        rng = Random.MersenneTwister(seed)
        g(sig) = sig .* randn(rng, N)
        return Phase6DRep(g(1.0e-4), g(1.0e-5), g(5.0e-5), g(1.0e-5), g(1.0e-2), g(1.0e-4))
    end
    p0c(E) = sqrt((E - PMASS_EV) * (E + PMASS_EV))
    function emit(a, b)
        ma = sum(a) / N; mb = sum(b) / N
        saa = sum((a .- ma) .^ 2) / N; sbb = sum((b .- mb) .^ 2) / N; sab = sum((a .- ma) .* (b .- mb)) / N
        return sqrt(saa * sbb - sab^2)
    end
    rep = fresh(20261127)
    ex0, ey0, dz0 = emit(rep.x, rep.px), emit(rep.y, rep.py), emit(rep.z, rep.pz)^2
    P00 = p0c(2.5e9)
    task = TrackingTask(lat[:mdc1]; machine=lat, policy=cpu, reference_program=ref)
    audit = ExecutionAudit()
    worst = 0.0
    with_execution_audit(audit) do
        for chunk in 1:10
            # Turns 10(chunk-1) .. 10 chunk - 1; the step sits at the chunk's
            # last boundary. Inspect the next turn without mutating any knob.
            execute!(task, rep; turns=10)
            @test task.next_turn[] == chunk * 10
            E = turn_value(energy, task.next_turn[])
            @test E == program[clamp(10 * chunk + 1, 1, 100)]
            P = p0c(E)
            worst = max(worst, abs(emit(rep.x, rep.px) * P / (ex0 * P00) - 1),
                        abs(emit(rep.y, rep.py) * P / (ey0 * P00) - 1),
                        abs(emit(rep.z, rep.pz)^2 * P^2 / (dz0 * P00^2) - 1))
        end
    end
    @test worst < 1.0e-12                                  # target 1: epsilon P0 invariant, the longitudinal determinant by rho^2
    @test turn_value(energy, task.next_turn[]) == 2.59e9
    receipts = execution_receipts(audit)
    windows = [r.values for r in receipts if r.consumer === :turn_values]
    @test length(windows) == 10
    @test all(w -> w.recompiles == 0 && w.turns == w.fills == 10 && w.lookahead == 0, windows)
    ramps = [w.reference_program for w in windows]
    @test all(r -> r.sha256 == O._toml_digest(program) && r.knob === Symbol("mdc1.E0") &&
                   r.energy_key === :E0 && r.length == 100 && r.start_turn == 0 && r.name == "mdc1", ramps)
    @test [w.first_turn for w in windows] == collect(0:10:90)
    @test [r.steps for r in ramps] == vcat(fill(1, 9), [0])   # the last window ends on the flat top
    @test [r.E0_first for r in ramps] == [program[10k + 1] for k in 0:9]
    @test [r.E0_last for r in ramps] == [program[clamp(10k + 11, 1, 100)] for k in 0:9]
    # A single window reproduces the chunked run bit for bit.
    one = fresh(20261127)
    audit1 = ExecutionAudit()
    with_execution_audit(audit1) do
        execute!(TrackingTask(lat[:mdc1]; machine=lat, policy=cpu, reference_program=ref), one; turns=100)
    end
    @test coordinate_arrays(one) == coordinate_arrays(rep)
    r1 = only(filter(r -> r.consumer === :turn_values, execution_receipts(audit1))).values
    @test r1.recompiles == 0 && r1.fills == r1.turns == 100
    @test r1.reference_program.name == "mdc1" && r1.reference_program.steps == 9
    @test !any(r -> r.consumer === :hook_schedule, execution_receipts(audit1))
    # A flat program is the identity on the coordinates, moves no epoch,
    # and says so once.
    @knob mdc1.E0 = TurnProgram(fill(2.5e9, 100); name="flat")
    latf = Machine(Lattice(BeamLine("mdc1f", ring); knob_root=:mdc1);
                   data=Dict(:design_references => Dict{Symbol,Any}(:mdc1f => ref)))
    lat0 = Lattice(BeamLine("mdc1z", ring); knob_root=:mdc1)
    rf, r0 = fresh(20261127), fresh(20261127)
    epoch0 = knob_epoch()
    logs, _ = Test.collect_test_logs(() -> execute!(TrackingTask(latf[:mdc1f]; machine=latf, policy=cpu, reference_program=ref), rf; turns=100))
    @test length(logs) == 1 && occursin("steps nothing in this window", logs[1].message)
    execute!(TrackingTask(lat0; policy=cpu), r0; turns=100)
    @test coordinate_arrays(rf) == coordinate_arrays(r0)
    @test knob_epoch() == epoch0 && turn_value(energy, 100) == 2.5e9
end
@testset "Reference ramp: every misplacement and mismatch is refused by name" begin
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    cpu = CPUThreadsExecutionPolicy(threads=1)
    program = [2.5e9, 2.6e9, 2.7e9]
    energy = @knob mdc2.E0 = TurnProgram(program)
    @knob mdc2other.E0 = 2.5e9
    @knob mdc2out.phi = TurnProgram([0.1, 0.2, 0.3])
    ref = ReferenceParticle(:proton; E0=energy)
    C = 100.0
    ring = Linear6DSpec(matrix=[1.0 0 0 0 0 0; 0 1.0 0 0 0 0; 0 0 1.0 0 0 0; 0 0 0 1.0 0 0;
                                0 0 0 0 1.0 -0.2 * C; 0 0 0 0 0 1.0])
    cav = ThinRFCavitySpec(; harmon=1, voltage=2.0e5, phase=asin(0.5), reference=ref)
    D = DriftSpec(L=C)                                 # the harmon cavity resolves its frequency against the arc length
    one() = Phase6DRep([1.0e-4], [0.0], [0.0], [0.0], [0.0], [0.0])
    run(elements; kw...) = execute!(TrackingTask(elements; policy=cpu, reference_program=ref, kw...), one(); turns=1)
    run(m::Machine; kw...) = execute!(TrackingTask(only(collect(m)); machine=m, policy=cpu, reference_program=ref, kw...), one(); turns=1)

    @test occursin("reference_program", msg(() -> O.ReferenceRamp(program; reference=ref)))
    @test occursin("reference_program", msg(() -> O.ReferenceRamp(program; reference=ref, companions=())))
    @test occursin("at least one", msg(() -> TurnProgram(Float64[])))
    @test occursin("finite", msg(() -> TurnProgram([2.5e9, NaN])))
    @test occursin("finite", msg(() -> TurnProgram([0.1, Inf, 0.3])))
    bad = @knob mdc2.bad = TurnProgram([2.5e9, 1.0e8])
    @test occursin("reference_program entry 2", msg(() -> TrackingTask((D,);
        reference_program=ReferenceParticle(:proton; E0=bad))))
    for invalid in (2.5e9, @knob_expr(mdc2other.E0), 2 * energy, TurnProgram(program),
                    TurnValue(program; name="table"))
        @test occursin("program knob", msg(() -> TrackingTask((D,);
            reference_program=ReferenceParticle(:proton; E0=invalid))))
    end
    @test occursin("ReferenceParticle", msg(() -> TrackingTask((D,); reference_program=2.5e9)))
    @test_throws ArgumentError set_knob!(energy, 2.6e9)
    @test occursin("exceeds the voltage's reach", msg(() -> synchronous_phase_program(program, 2.0e5)))
    @test synchronous_phase_program(program, 2.0e8) == [asin(0.5), asin(0.5), 0.0]
    @test synchronous_phase_program(program, 2.0e8; charge=-1) == [-asin(0.5), -asin(0.5), 0.0]
    @test occursin("cannot share a line with a PhaseSpaceReset", msg(() -> run((PhaseSpaceResetSpec(), D, ring, cav))))
    tuned = Linear6DSpec(; beta1=(10.0, 5.0, 1.0), dmu=(0.7, 1.3, 0.1),
                         particle_tunes=(nux=0.7 / 2pi, nuy=1.3 / 2pi, nuz=-0.06 / 2pi))
    @test occursin("cannot share a line with particle tunes", msg(() -> run((D, tuned, cav))))
    fixed = ThinRFCavitySpec(; harmon=1, voltage=2.0e5, e0=2.5e9, mc2=PMASS_EV)
    @test occursin("a plain number, beside a reference_program", msg(() -> run((D, ring, fixed))))
    # A program reference is a live knob. Retyping it to a static value
    # between task construction and execution must not silently freeze it.
    stale = TrackingTask((D,); policy=cpu, reference_program=ref)
    @knob mdc2.E0 = 2.5e9
    @test occursin("program knob", msg(() -> execute!(stale, one(); turns=1)))
    @knob mdc2.E0 = TurnProgram(program)
    # The design reference the task's machine saves must be the ramp's (amendment 26 of the API migration design
    # note: the check's subject moved with the reference's home, from the lattice to the saved data; the beam is
    # never compared). Another knob under the same species, refused by name with the remedy:
    other = ReferenceParticle(:proton; E0=@knob_expr(mdc2other.E0))
    linem = Lattice(BeamLine("mdc2m", D, ring, ThinRFCavitySpec(; harmon=1, voltage=2.0e5, reference=other)); knob_root=(:mdc2, :mdc2other))
    saved(r) = Machine(linem; data=Dict(:design_references => Dict{Symbol,Any}(:mdc2m => r)))
    let m = msg(() -> run(saved(other)))
        @test occursin("is not the design reference saved for lattice \"mdc2m\"", m) && occursin("mdc2other.E0", m) &&
              occursin("reference_program", m)
    end
    # A numeric saved reference against the knob-built ramp's is unequal and refused, as a numeric lattice reference was.
    let m = msg(() -> run(saved(ReferenceParticle(:proton; E0=2.5e9))))
        @test occursin("is not the design reference saved for lattice \"mdc2m\"", m) && occursin("E0 = 2.5e9", m)
    end
    # A machine that saves no design reference skips the check (and since the 3+4 pair's correction batch,
    # amendment 27, warns once per process that it did; pinned in beam_reference.jl's ramp testset, this `msg`
    # captures no log); the cavity on another knob is then refused by the stronger guard of API migration stage 6
    # (ruling 37, amendment 26: every ring cavity's e0 reads the ramp's knob), naming both knobs. Until stage 6 it
    # ran, "ACCEPTED", its normalisation on the other knob's energy while the reference moved.
    let m = msg(() -> run(Machine(linem)))
        @test occursin("does not depend on the reference_program's knob mdc2.E0", m) && occursin("mdc2other.E0", m)
    end
    let mm = Machine(Lattice(BeamLine("mdc2c", D, ring, cav); knob_root=:mdc2);
                     data=Dict(:design_references => Dict{Symbol,Any}(:mdc2c => ref))),
        task = TrackingTask(mm[:mdc2c]; machine=mm, policy=cpu, reference_program=ref), r = one()
        @test msg(() -> execute!(task, r; turns=1)) == "ACCEPTED"
        @test task.next_turn[] == 1 && turn_value(energy, task.next_turn[]) == program[2]
        @test msg(() -> execute!(task, r; turns=1)) == "ACCEPTED"
        @test task.next_turn[] == 2 && turn_value(energy, task.next_turn[]) == program[3]
    end
    # A companion on another root is an ordinary live knob on the field.
    rc = ThinRFCavitySpec(; harmon=1, voltage=2.0e5, phase=@knob_expr(mdc2out.phi), reference=ref)
    @test occursin("lies outside the declared knob root(s) mdc2", msg(() -> Lattice(BeamLine("mdc2r", D, ring, rc); knob_root=:mdc2)))
    @test msg(() -> Lattice(BeamLine("mdc2r", D, ring, rc); knob_root=(:mdc2, :mdc2out))) == "ACCEPTED"
    ip() = StrongStrongCollision(:mdc2_ip; poisson_solver=GaussianPoissonSolver())
    @test occursin("reference_program", msg(() -> StrongStrongTask(
        BeamLine("a", D, ring, ip(), cav), BeamLine("b", D, ring, ip(), cav); policy=cpu, reference_program=ref)))
    @test msg(() -> run((D, ring, cav))) == "ACCEPTED"
    @test msg(() -> run(Machine(Lattice(BeamLine("mdc2ok", D, ring, cav); knob_root=:mdc2);
                                data=Dict(:design_references => Dict{Symbol,Any}(:mdc2ok => ref))))) == "ACCEPTED"
end
@testset "Reference ramp: the snapshot carries the program by digest and the metadata validator covers the actions" begin
    O = Octopus
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    cpu = CPUThreadsExecutionPolicy(threads=1)
    program = collect(range(2.5e9, 2.6e9; length=11))
    phis = synchronous_phase_program(program, 2.0e7)
    energy = @knob mdc3.E0 = TurnProgram(program; start_turn=5, name="mdc3")
    phase = @knob mdc3.phi = TurnProgram(phis; start_turn=5, name="mdc3_phi")
    ref = ReferenceParticle(:proton; E0=energy)
    C = 100.0
    ring = Linear6DSpec(matrix=[1.0 0 0 0 0 0; 0 1.0 0 0 0 0; 0 0 1.0 0 0 0; 0 0 0 1.0 0 0;
                                0 0 0 0 1.0 -0.2 * C; 0 0 0 0 0 1.0])
    cav = ThinRFCavitySpec(; name="RF", harmon=1, voltage=2.0e5, phase=@knob_expr(mdc3.phi), reference=ref)
    lat = Lattice(BeamLine("mdc3", DriftSpec(L=C), ring, cav); knob_root=:mdc3)
    tables = Dict{String,Any}()
    text = machine_toml(Machine(lat), tables)
    @test !occursin("ReferenceRamp", text)
    @test occursin("source = \"TurnProgram\"", text) && occursin("start_turn = 5", text) && occursin("name = \"mdc3\"", text)
    sha, phase_sha = O._toml_digest(program), O._toml_digest(phis)
    @test occursin(sha, text) && occursin(phase_sha, text)
    @test Set(keys(tables)) == Set([sha, phase_sha]) && tables[sha] == program && tables[phase_sha] == phis
    back = parse_machine(text; tables)
    @test back[:mdc3] == lat
    @test [turn_value(phase, i) for i in 5:15] == phis
    # The text is deterministic; without a container of its own the one-argument form fills a throwaway one.
    @test machine_toml(Machine(lat)) == text
    # The file form with its sidecar, and the seam's refusals.
    dir = mktempdir()
    path = joinpath(dir, "mdc3.machine.toml")
    write_machine(path, Machine(lat))
    @test isfile(path) && isfile(joinpath(dir, "mdc3.machine.tables.h5"))
    @test read_machine(path)[:mdc3] == lat
    bad = Dict{String,Any}(tables); bad[sha] = program .+ 1.0
    @test occursin("hashes to", msg(() -> parse_machine(text; tables=bad)))
    @test occursin("no tables were given", msg(() -> parse_machine(text)))
    @test occursin("unexpected field", msg(() -> parse_machine(
        replace(text, "start_turn = 5" => "start_turn = 5, bogus = 1"); tables)))
    @test occursin("start_turn", msg(() -> parse_machine(
        replace(text, "start_turn = 5" => "start_turn = -1"); tables)))
    @test occursin("the step from entry", msg(() -> synchronous_phase_program(program, 1.0e6)))
    # The run artifact embeds the machine, the ramp's tables under /machine_tables with it (R9).
    art = RunArtifact(; storage=:memory)
    logs, _ = Test.collect_test_logs(() -> execute!(TrackingTask(lat; policy=cpu, artifact=art, reference_program=ref),
                                                    Phase6DRep([1.0e-4], [0.0], [0.0], [0.0], [0.0], [0.0]); turns=2))
    # start_turn = 5: the window holds, and says so; `lat` is a lattice whose (implicit) machine saves no design
    # reference, so the ramp's design-reference check is skipped and says so too (amendment 27, the 3+4 pair's
    # correction batch; before it, the one record here was the window's).
    @test length(logs) == 2 && count(l -> occursin("steps nothing", l.message), logs) == 1 &&
          count(l -> occursin("runs without its design-reference check", l.message), logs) == 1
    @test turn_value(phase, 0) == phis[1]
    out = TaskOutput(art)
    @test occursin(sha, read(out, :machine)) && occursin(phase_sha, read(out, :machine))
    @test read_machine(out)[:mdc3] == lat
    @test validate_configuration_metadata()
    schema = tracking_task_option_schema().reference_program
    @test schema.consumer === :turn_values && schema.default === nothing
    @test all(T -> hasmethod(action_option_schema, Tuple{Type{T}}),
              O._concrete_octopus_subtypes(O.AbstractBeamAction))
end
@testset "Reference ramp: the synchronous particle is the fixed point of the ramped ring, and the device map is the host's bit for bit (target 3a, backends)" begin
    O = Octopus
    cpu = CPUThreadsExecutionPolicy(threads=1)
    C = 100.0; alpha_c = 0.2
    r56 = Linear6DSpec(matrix=[1.0 0 0 0 0 0; 0 1.0 0 0 0 0; 0 0 1.0 0 0 0; 0 0 0 1.0 0 0;
                               0 0 0 0 1.0 -alpha_c * C; 0 0 0 0 0 1.0])
    V = 2.0e5; dE = 1.0e5
    program = [2.5e9 + dE * n for n in 0:199]                    # 100 keV per turn: sin(phi_s) = 0.5
    energy = @knob mdc4.E0 = TurnProgram(program; name="mdc4")
    ref = ReferenceParticle(:proton; E0=energy)
    cav = ThinRFCavitySpec(; harmon=1, voltage=V, phase=asin(dE / V), reference=ref)
    line = (DriftSpec(L=C), r56, cav)
    # Two particles: the synchronous one at the origin, and a neighbour at
    # delta = 1e-4 whose oscillation stays bounded along the ramp.
    rep = Phase6DRep([0.0, 0.0], [0.0, 0.0], [0.0, 0.0], [0.0, 0.0], [0.0, 0.0], [0.0, 1.0e-4])
    task = TrackingTask(line; policy=cpu, reference_program=ref)
    zmax = 0.0; dmax = 0.0; nmax = 0.0
    for n in 1:199
        execute!(task, rep; turns=1)
        zmax = max(zmax, abs(rep.z[1])); dmax = max(dmax, abs(rep.pz[1])); nmax = max(nmax, abs(rep.z[2]))
    end
    @test zmax < 1.0e-9 && dmax < 1.0e-9                          # target 3a: the consistency relation held exactly
    @test turn_value(energy, 199) == program[200]
    @test 1.0e-3 < nmax < 0.2                                     # the neighbour oscillates (eta C delta ~ 0.6 mm per turn), bounded
    # A changing reference updates the prepared cavity once per turn
    # without mutating the knob registry or recompiling the line.
    epoch = knob_epoch()
    auditw = ExecutionAudit()
    with_execution_audit(auditw) do
        execute!(TrackingTask(line; policy=cpu, reference_program=ref), Phase6DRep([0.0], [0.0], [0.0], [0.0], [0.0], [0.0]); turns=100)
    end
    let rr = only(filter(r -> r.consumer === :turn_values, execution_receipts(auditw))).values
        @test rr.reference_program.steps == 100 && rr.fills == 100 && rr.recompiles == 0
        @test length(rr.fields) == 1 && rr.sources == 1
    end
    @test knob_epoch() == epoch
    if CUDA_TESTS_ACTIVE
        gpu = CUDAExecutionPolicy()
        steps = [2.5e9, 2.7e9, 2.9e9, 2.9e9, 3.4e9]
        g = @knob mdc4g.E0 = TurnProgram(steps)
        refg = ReferenceParticle(:proton; E0=g)
        function run_on(policy)
            set_global_rng!(seed=20261127, method=:philox)
            b = Beam(256, policy, Float64; rng_id=13, emit=(1.0e-4, 1.0e-4, 1.0e-2) .^ 2)
            execute!(TrackingTask((DriftSpec(L=0.0),); policy=policy, reference_program=refg), b; turns=5)
            return map(a -> Array(a), coordinate_arrays(b))
        end
        host = run_on(cpu); dev = run_on(gpu)
        @test host == dev                                         # two multiplications and one fma per particle: bit for bit
        @test turn_value(g, 5) == 3.4e9
        set_global_rng!(seed=20261127, method=:philox)
        b0 = map(copy, coordinate_arrays(Beam(256, cpu, Float64; rng_id=13, emit=(1.0e-4, 1.0e-4, 1.0e-2) .^ 2)))
        rho = ReferenceParticle(:proton; E0=2.5e9).p0c / ReferenceParticle(:proton; E0=3.4e9).p0c
        @test host[1] == b0[1] && host[3] == b0[3] && host[5] == b0[5]          # x, y, z untouched
        @test isapprox(host[2], rho .* b0[2]; rtol=1.0e-14) && isapprox(host[4], rho .* b0[4]; rtol=1.0e-14)
        @test isapprox(host[6], rho .* b0[6] .+ (rho - 1); rtol=1.0e-13)
        # The ramped ring on the device: the same fixed point.
        cu = O.CUDA.CuVector
        repg = Phase6DRep(cu([0.0, 0.0]), cu([0.0, 0.0]), cu([0.0, 0.0]), cu([0.0, 0.0]), cu([0.0, 0.0]), cu([0.0, 1.0e-4]))
        execute!(TrackingTask(line; policy=gpu, reference_program=ref), repg; turns=199)
        zg = Array(repg.z); dg = Array(repg.pz)
        @test abs(zg[1]) < 1.0e-9 && abs(dg[1]) < 1.0e-9 && 1.0e-3 < abs(zg[2]) < 0.2
        @test turn_value(energy, 199) == program[200]
        set_global_rng!(seed=0x5eed, method=:philox)
    end
end
@testset "Knob control" begin
    reset_knobs!()
    try
        @knob t_knob.brho = 81.1
        @knob t_knob.xfer = 0.05
        @knob t_knob.current = 1000.0
        @knob t_knob.k1 = t_knob.current * t_knob.xfer / t_knob.brho
        @knob t_knob.k1_alias = t_knob.k1

        # Evaluation, aliasing, memoized invalidation.
        @test knob_value("t_knob.k1") ≈ 1000.0 * 0.05 / 81.1
        @test knob_value("t_knob.k1_alias") == knob_value("t_knob.k1")
        set_knob!("t_knob.current", 400.0)
        @test knob_value("t_knob.k1") ≈ 400.0 * 0.05 / 81.1
        @test knob_value("t_knob.k1_alias") == knob_value("t_knob.k1")
        @test Symbol("t_knob.k1") in knob_dependents("t_knob.current")
        @test Symbol("t_knob.k1_alias") in knob_dependents("t_knob.current"; transitive=true)
        @test knob_dependencies("t_knob.k1") ==
              [Symbol("t_knob.brho"), Symbol("t_knob.current"), Symbol("t_knob.xfer")]

        # Namespace objects: string-free reads and plain assignment. The
        # `knobs` root is precompiled into Octopus, so it is usable from any
        # scope; the per-root constants (`t_knob` in Main) are exercised by
        # examples/knob_control.jl at top level.
        ns = Octopus.knobs.t_knob
        @test ns isa KnobNamespace
        @test ns.current == 400.0
        ns.current = 500.0
        @test knob_value("t_knob.current") == 500.0
        @test Octopus.knobs.t_knob.k1 ≈ 500.0 * 0.05 / 81.1
        set_knob!("t_knob.current", 400.0)
        @test_throws ArgumentError Octopus.knobs.t_knob.nonexistent
        @test_throws ArgumentError (Octopus.knobs.t_knob.nonexistent = 1.0)
        @test :current in propertynames(ns)
        @test :t_knob in propertynames(Octopus.knobs)

        # Typed knobs: declared type conversion, lossy-assignment rejection,
        # Int knobs in arithmetic, non-Real knobs as plain values.
        @knob t_knob.n_slices::Int = 15
        @test knob_value("t_knob.n_slices") === 15
        set_knob!("t_knob.n_slices", 21.0)          # exact conversion is fine
        @test knob_value("t_knob.n_slices") === 21
        @test_throws ArgumentError set_knob!("t_knob.n_slices", 1.5)
        @knob t_knob.scaled = t_knob.n_slices * 2.0
        @test knob_value("t_knob.scaled") === 42.0
        @knob t_knob.mode::Symbol = :fast
        @test knob_value("t_knob.mode") === :fast
        @test Octopus.knobs.t_knob.mode === :fast
        @knob t_knob.uses_mode = t_knob.mode + 1.0
        @test_throws ArgumentError knob_value("t_knob.uses_mode")
        @test_throws ArgumentError @knob(t_knob.bad_sym::Symbol = 3.0 * 2.0)

        # Definition-time guards: unknown reference, cycle, dependent set,
        # unset evaluation, non-whitelisted operator, eager conversion,
        # namespace/leaf collision.
        @test_throws ArgumentError Octopus._knob_define!(
            Symbol("t_knob.bad"), Meta.parse("t_knob.missing * 2.0"))
        @test_throws ArgumentError Octopus._knob_define!(
            Symbol("t_knob.brho"), Meta.parse("t_knob.k1 * 2.0"))
        @test_throws ArgumentError set_knob!("t_knob.k1", 1.0)
        @knob t_knob.unset
        @test_throws ArgumentError knob_value("t_knob.unset")
        @test_throws ArgumentError knob_expression("rand() * t_knob.k1")
        # The eager conversion of an expression OBJECT keeps its directed
        # error; the typed friendly constructor, which used to hit it, accepts
        # the expression since design D10 (machine description stage 2): the
        # stored parameter is the expression and `compile_runtime` resolves it.
        @test_throws ArgumentError Float64(@knob_expr(t_knob.k1))
        let cd = CrabDispersionSpec{Float64}(zeta1=@knob_expr(t_knob.k1))
            @test getparam(cd, :zeta1) == KnobRef(Symbol("t_knob.k1"))
            @test compile_runtime(cd) == compile_runtime(CrabDispersionSpec{Float64}(zeta1=knob_value("t_knob.k1")))
        end
        @test_throws ArgumentError Octopus._knob_define!(
            Symbol("t_knob.k1.sub"), Meta.parse("1.0"))
        @test_throws ArgumentError Octopus._knob_define!(Symbol("t_knob"), nothing)

        # Printing round-trips losslessly through the parser.
        for s in ("t_knob.k1 * t_knob.xfer / t_knob.brho",
                  "t_knob.brho - (t_knob.k1 - t_knob.xfer)",
                  "-(t_knob.k1 * t_knob.brho)", "-t_knob.k1 ^ 2.0",
                  "2.0 * sin(t_knob.k1) + t_knob.brho ^ 2.0",
                  "atan(t_knob.k1, t_knob.brho) + max(t_knob.k1, 2.0, t_knob.brho)")
            e = knob_expression(s)
            @test knob_expression(string(e)) == e
        end
        # ... and over EVERY operator in the whitelist, at every arity it
        # declares, nested one level. The hand-picked strings above cover 8 of
        # the 24 entries in `_KNOB_OPERATORS` (`* / - ^ + sin atan max`),
        # leaving `abs acos asin cbrt cos cosh exp inv log log10 min sign sinh
        # sqrt tan tanh` unswept -- in the block whose comment says the round
        # trip is "documented" (2026-08-05_b audit, U20-8).
        let arg(i) = i == 1 ? knob_expression("t_knob.k1") :
                     i == 2 ? knob_expression("2.0") : knob_expression("t_knob.brho"),
            covered = Set{Symbol}()
            for (op, (_, arities)) in Octopus._KNOB_OPERATORS
                for n in (first(arities), min(last(arities), 3))
                    e = Octopus.KnobCall(op, Octopus.AbstractKnobExpression[arg(i) for i in 1:n])
                    @test knob_expression(string(e)) == e
                    # One nesting level, so precedence and parenthesisation are
                    # exercised rather than only the leaf printer.
                    nested = Octopus.KnobCall(:+, Octopus.AbstractKnobExpression[
                        e, knob_expression("t_knob.xfer")])
                    @test knob_expression(string(nested)) == nested
                    push!(covered, op)
                end
            end
            @test covered == Set(keys(Octopus._KNOB_OPERATORS))
            @test length(covered) >= 24
        end

        # compile_runtime resolves scalar and tuple knob parameters, and a
        # knob assignment recompiles an already-built task through the epoch
        # cache.
        spec = ElementSpec{:crab_dispersion}(;
            zeta1=@knob_expr(t_knob.k1), zeta2=0.0, zeta3=0.0, zeta4=0.0,
            tracking_method=Symplectic6DMap())
        @test compile_runtime(spec).zeta1 == knob_value("t_knob.k1")
        cavity = ElementSpec{:thin_crab_cavity}(; N=2, frequency=394.0e6,
            strengthX=(@knob_expr(t_knob.k1 * 2.0), 0.0),
            strengthY=(0.0, 0.0), phase=(0.0, 0.0),
            tracking_method=Symplectic6DMap())
        @test compile_runtime(cavity).strengthX[1] == 2.0 * knob_value("t_knob.k1")
        knob_task = TrackingTask((spec,); policy=CPUThreadsExecutionPolicy(threads=1))
        run_once() = begin
            rep = Phase6DRep([1e-4], [0.0], [0.0], [0.0], [1e-3], [0.0])
            execute!(knob_task, rep; turns=1)
            rep.x[1]
        end
        x_before = run_once()
        Octopus.knobs.t_knob.current = 800.0
        @test run_once() == 1e-4 + knob_value("t_knob.k1") * 1e-3
        @test run_once() != x_before

        # Element parameters as properties: read, schema-validated assignment,
        # and post-construction knob binding that reaches an already-built
        # task through the spec-epoch cache invalidation.
        bind_spec = ElementSpec{:crab_dispersion}(;
            zeta1=0.25, zeta2=0.0, zeta3=0.0, zeta4=0.0,
            tracking_method=Symplectic6DMap())
        @test bind_spec.zeta1 == 0.25
        @test :zeta1 in propertynames(bind_spec)
        @test_throws ArgumentError bind_spec.not_a_param
        @test_throws ArgumentError (bind_spec.not_a_param = 1.0)
        bind_task = TrackingTask((bind_spec,); policy=CPUThreadsExecutionPolicy(threads=1))
        run_bind() = begin
            rep = Phase6DRep([1e-4], [0.0], [0.0], [0.0], [1e-3], [0.0])
            execute!(bind_task, rep; turns=1)
            rep.x[1]
        end
        @test run_bind() == 1e-4 + 0.25 * 1e-3
        bind_spec.zeta1 = @knob_expr(t_knob.k1)
        @test bind_spec.zeta1 isa KnobRef
        @test run_bind() == 1e-4 + knob_value("t_knob.k1") * 1e-3
        bind_spec.zeta1 = 0.125            # plain value update, same route
        @test run_bind() == 1e-4 + 0.125 * 1e-3

        # Native symbolic derivative: chained through the registry, and the
        # product/chain rules against a manual expression.
        d = knob_derivative("t_knob.k1", "t_knob.current")
        @test knob_value(d) ≈ 0.05 / 81.1
        e2 = knob_expression("sin(t_knob.k1) * t_knob.k1 ^ 2.0")
        k = knob_value("t_knob.k1")
        @test knob_value(knob_derivative(e2, "t_knob.k1"; through_registry=false)) ≈
              cos(k) * k^2 + sin(k) * 2k
        @test_throws ArgumentError knob_derivative(
            knob_expression("max(t_knob.k1, 2.0)"), "t_knob.k1")

        # Julia-Expr bridge, and the Symbolics adapter -- unconditional: the
        # suite loads Symbolics, so the weak-dep extension MUST have
        # activated. The previous version branched on availability and took
        # the unavailable branch on every package-mode run (part 6, R3).
        e3 = knob_expression("t_knob.k1 / t_knob.brho + 2.0")
        @test knob_expression(string(knob_to_expr(e3))) == e3
        # Through the PUBLIC query (2026-08-05 audit, U14-5): user scripts
        # branching on adapter availability must not need an internal.
        @test knob_symbolics_available()
        # Was `knob_symbolics_available() === _symbolics_adapter_active()`,
        # which compares a function to its own body (symbolic.jl defines the
        # former AS the latter) and so could never fail (2026-08-05_b audit,
        # U20-7). The real claim in the comment above is that a user script
        # must not need the internal -- i.e. that the public query is
        # exported. Assert that.
        @test :knob_symbolics_available in names(Octopus)
        e4 = knob_expression("t_knob.k1 * t_knob.brho + t_knob.k1")
        @test knob_value(knob_from_symbolic(knob_symbolic(e4))) ≈ knob_value(e4)

        # The consumer-boundary contract.
        result = validate(KnobEffectivenessContract())
        @test result.passed
        @test result.metrics[:knob_resolution_receipt]
    finally
        reset_knobs!()
    end
end
@testset "Knob registry atomicity and round-trip totality" begin
    # Pins the 2026-08-05 audit's U14 findings: a rejected knob call must leave
    # NO partial state (the registry's permanent epoch/mutation-path
    # discipline), and the documented string round trip must be total.
    reset_knobs!()
    try
        # 2026-08-05 audit, U14-1: `@knob dep::T` on an expression-defined knob
        # used to retype the entry and CONVERT its cached value before the
        # rejection throw, with no epoch bump -- knob_value then reported
        # 0.1f0::Float32 while dependent caches and every compiled runtime kept
        # 0.1, and nothing recompiled. The guard now precedes any mutation.
        @knob t_atom.a = 0.1
        @knob t_atom.b = t_atom.a * 1.0
        v0 = knob_value("t_atom.b")
        e0 = knob_epoch()
        @test_throws ArgumentError Octopus._knob_define!(
            Symbol("t_atom.b"), Float32, nothing, nothing)
        @test knob_value("t_atom.b") === v0     # value AND type untouched
        @test knob_epoch() == e0                # no bump from a rejected call
        # Same discipline on the redefinition branch: an rhs that fails to
        # lower must not leave a retype behind either.
        @test_throws ArgumentError Octopus._knob_define!(
            Symbol("t_atom.b"), Float32, Meta.parse("rand() * 2.0"), nothing)
        @test knob_value("t_atom.b") === v0
        @test knob_epoch() == e0
        # The legitimate retype of an INDEPENDENT knob still converts the value
        # and still bumps (the 2026-08-04 audit's R4 fix, re-pinned here).
        Octopus._knob_define!(Symbol("t_atom.a"), Float32, nothing, nothing)
        @test knob_value("t_atom.a") === 0.1f0
        @test knob_epoch() != e0

        # 2026-08-05 audit, U14-4: `@knob sin.x = 1.0` used to register the
        # knob and bump the epoch BEFORE _ensure_knob_root threw on the
        # collision with Base.sin; the root is now validated first.
        e4 = knob_epoch()
        @test_throws ArgumentError Core.eval(@__MODULE__, :(@knob sin.x = 1.0))
        @test !(Symbol("sin.x") in list_knobs())
        @test knob_epoch() == e4

        # 2026-08-05 audit, U14-3: a knob named like an expression-language
        # constant was declarable but silently unreachable (`@knob_expr(pi)`
        # lowers to KnobConst, so registry and expressions disagreed on one
        # name). Now rejected at declaration, for every named constant.
        # DERIVED from the authoritative dict, not hand-copied. The list used
        # to read `(:pi, :π, :ℯ, :NaN, :Inf)`, which is 5 of 5 today and would
        # stay green if a sixth constant were added -- in the testset whose name
        # claims totality (2026-08-05_b audit, U20-8).
        @test !isempty(Octopus._KNOB_NAMED_CONSTANTS)
        for name in keys(Octopus._KNOB_NAMED_CONSTANTS)
            @test_throws ArgumentError Octopus._knob_define!(name, Meta.parse("3.0"))
            @test !(name in list_knobs())
        end
        @test knob_epoch() == e4

        # 2026-08-05 audit, U14-2: `^` is right-associative, so a `^` nested as
        # the BASE of another `^` must keep its parentheses -- `(u^v)^w` used
        # to print as "u ^ v ^ w" and reparse as u^(v^w): 64 became 512 through
        # the documented knob_expression(string(e)) == e round trip.
        @knob t_atom.u = 2.0
        @knob t_atom.v = 3.0
        @knob t_atom.w = 2.0
        epow = knob_expression("(t_atom.u ^ t_atom.v) ^ t_atom.w")
        @test string(epow) == "(t_atom.u ^ t_atom.v) ^ t_atom.w"
        @test knob_expression(string(epow)) == epow
        @test knob_value(epow) == 64.0
        eright = knob_expression("t_atom.u ^ (t_atom.v ^ t_atom.w)")
        @test knob_expression(string(eright)) == eright
        @test knob_value(eright) == 512.0

        # 2026-08-05_b audit, U13-1: `@knob p::T` on an existing knob gated its
        # epoch bump on `!isequal(old, new)`. `isequal` compares ACROSS types,
        # so Float64 1.7 -> BigFloat reports "unchanged" while both
        # `entry.type` and `typeof(entry.value)` move. A knob's value type is
        # what `numeric_type(resolve_knobs(spec))` promotes over, so a fresh
        # compile then yields a different ELEMENT type while `_runtime_entries`
        # sees no epoch motion -- every already-built task keeps compiling at
        # the old precision indefinitely. Widening a knob's declared type is the
        # documented way to seed an AD or extended-precision sweep.
        # Its own namespace, and NO reset_knobs!() here: this block sits inside
        # a testset that declares t_atom.* above and uses them below, so
        # clearing the registry mid-testset destroys its neighbours.
        @knob t_rt.a::Real = 1.7
        let e_before = knob_epoch()
            spec_rt = ElementSpec{:quadrupole}(; L=0.4, nst=4,
                                               kn=(0.0, @knob_expr(t_rt.a)))
            ty_before = typeof(compile_runtime(Octopus.resolve_knobs(spec_rt)))
            @knob t_rt.a::BigFloat
            @test knob_epoch() != e_before                 # was unmoved
            @test typeof(knob_value("t_rt.a")) === BigFloat
            ty_after = typeof(compile_runtime(Octopus.resolve_knobs(spec_rt)))
            @test ty_after !== ty_before                   # the element retyped
            # A genuine no-op must still NOT bump, or every redeclaration
            # invalidates every task.
            let e_noop = knob_epoch()
                @knob t_rt.a::BigFloat
                @test knob_epoch() == e_noop
            end
        end

        # 2026-08-05_b audit, U20-2/U13-4: the class above regenerated one
        # operator to the left. `+` and `*` were printed WITHOUT parentheses
        # around a nested same-precedence child on the grounds that they
        # associate -- which they do not in floating point. `a + (b + c)` printed
        # "a + b + c", reparsed to a flat 3-ary call, and the value moved.
        #
        # The pin is the WHOLE binary x binary x operand-position grid rather
        # than a hand-picked sample, because the mixed same-precedence cases are
        # the ones a same-operator sweep misses: `u + (v - w)` and `u * (v / w)`
        # also re-associated, and the latter turned 1e300 into Inf through the
        # documented round trip. Operators come from `_KNOB_OPERATORS`, so a
        # newly whitelisted infix operator enters the grid the day it is added.
        infix = filter(op -> op in (:+, :-, :*, :/, :^),
                       sort!(collect(keys(Octopus._KNOB_OPERATORS))))
        @test length(infix) == 5          # tripwire: the table still has these
        assoc_fail = Tuple{Symbol,Symbol,Int}[]
        shapes = 0
        for outer in infix, inner in infix, pos in 1:2
            leaf_u = Octopus.KnobRef(Symbol("t_atom.u"))
            nested = Octopus.KnobCall(inner, [Octopus.KnobRef(Symbol("t_atom.v")),
                                              Octopus.KnobRef(Symbol("t_atom.w"))])
            ex = Octopus.KnobCall(outer, pos == 1 ? [nested, leaf_u] : [leaf_u, nested])
            shapes += 1
            (knob_expression(string(ex)) == ex) || push!(assoc_fail, (outer, inner, pos))
        end
        @test shapes == 50
        @test isempty(assoc_fail)
        # The value change that made this more than a structural nit: without
        # the parentheses this evaluates 0.0 before the round trip and 1.0 after.
        @knob t_atom.big = 1.0e16
        @knob t_atom.negbig = -1.0e16
        @knob t_atom.one = 1.0
        ecancel = knob_expression("t_atom.big + (t_atom.negbig + t_atom.one)")
        @test knob_value(ecancel) == 0.0
        @test knob_value(knob_expression(string(ecancel))) == 0.0
        # Precedence must still print naturally -- the fix must not parenthesize
        # across levels, only within one.
        @test string(knob_expression("t_atom.u + t_atom.v * t_atom.w")) ==
              "t_atom.u + t_atom.v * t_atom.w"
        # Non-finite constant folds (e.g. d(x/0.0)/dx) used to print as "NaN",
        # which reparsed as KnobRef(:NaN) -> "unknown knob NaN". NaN/Inf are
        # named constants to the parser now, `-Inf` folds back to one constant
        # (Julia has no negative literal for it), and KnobConst equality is
        # isequal-based so the NaN round trip is testable at all.
        dnan = knob_derivative(knob_expression("t_atom.u / 0.0"), Symbol("t_atom.u"))
        @test dnan isa Octopus.KnobConst
        @test knob_expression(string(dnan)) == dnan
        for c in (Octopus.KnobConst(Inf), Octopus.KnobConst(-Inf))
            @test knob_expression(string(c)) == c
        end

        # U14-7. Arithmetic now constructs the validated tree. Conversion
        # still refuses to freeze a live value.
        eexpr = knob_expression("2.0 * t_atom.u")
        @test 2 * eexpr == 2.0 * eexpr == @knob_expr(2 * (2.0 * t_atom.u))
        @test (1 // 2) * eexpr == @knob_expr(0.5 * (2.0 * t_atom.u))
        @test eexpr + 1 == @knob_expr(2.0 * t_atom.u + 1)
        @test eexpr / eexpr == @knob_expr((2 * t_atom.u) / (2 * t_atom.u))
        @test eexpr^2 == @knob_expr((2 * t_atom.u)^2)
        @test_throws ArgumentError eexpr + (1 // 3)
        @test_throws ArgumentError (big(2)^53 + 1) * eexpr
        @test_throws ArgumentError Int(eexpr)
        @test_throws ArgumentError Float64(eexpr)
    finally
        reset_knobs!()
    end
end
# A vector whose iteration moves a knob: stands in, deterministically, for a
# `set_knob!` arriving from another thread while `resolve_knobs` walks a spec
# (the receipt-epoch pin of the knob-edges testset below). Top level, because
# a struct cannot be declared inside a testset's block.
struct _KnobMutatingVector <: AbstractVector{Any}
    items::Vector{Any}
    knob::Symbol
end
Base.size(v::_KnobMutatingVector) = size(v.items)
function Base.getindex(v::_KnobMutatingVector, i::Int)
    set_knob!(v.knob, knob_value(v.knob) + 1.0)
    return v.items[i]
end
@testset "Knob edges: the derivative path, the namespace views, the constant right-hand side and the receipt epoch" begin
    # The knob rows of the 2026-10-18 comprehensive audit (F-181, F-182,
    # F-184; fix batch 3, unit M). One block per finding; every block was RED
    # on the unfixed tree for its finding's own reason (the unit report quotes
    # the runs). Private namespaces throughout; the registry is wiped after.
    reset_knobs!()
    try
        # --- F-181: the differentiation variable is looked up ----------------
        # `knob_derivative(e, path)` never consulted the registry for `path`,
        # so a typo gave the constant 0.0 -- a silent column of zeros in a
        # response matrix -- where set_knob!, knob_value, knob_dependents and
        # @knob_expr all refuse the same typo by name.
        @knob t_kd.brho = 81.1
        @knob t_kd.xfer = 0.05
        @knob t_kd.current = 1000.0
        @knob t_kd.k1 = t_kd.current * t_kd.xfer / t_kd.brho
        e = knob_expression("t_kd.k1 * t_kd.brho")
        # the correct call still chains through the dependent knob
        @test knob_value(knob_derivative(e, "t_kd.current")) ≈ 0.05
        @test knob_value(knob_derivative("t_kd.k1", "t_kd.current")) ≈ 0.05 / 81.1
        @test knob_derivative("t_kd.current", "t_kd.current") == Octopus.KnobConst(1.0)
        # a typo or an undeclared name, in both argument forms and both
        # modes: refused by name
        for bad in (Symbol("t_kd.curent"), "nosuch.knob"), through in (true, false)
            @test_throws ArgumentError knob_derivative(e, bad; through_registry=through)
        end
        err = try; knob_derivative(e, "t_kd.curent"); nothing; catch x; x; end
        @test err isa ArgumentError && occursin("unknown knob t_kd.curent", sprint(showerror, err))
        # a DEPENDENT differentiation variable: the total derivative is not
        # defined (which of its inputs moves?), and the old answer depended on
        # the spelling -- 0.0 for the knob's own expression, t_kd.brho for a
        # tree naming it. Refused with directions under through_registry=true...
        err = try; knob_derivative(e, "t_kd.k1"); nothing; catch x; x; end
        @test err isa ArgumentError && occursin("through_registry=false", sprint(showerror, err))
        @test_throws ArgumentError knob_derivative("t_kd.k1", "t_kd.k1")
        # ...and the partial derivative that treats it as a free symbol is
        # still there for the asking.
        @test knob_derivative(e, "t_kd.k1"; through_registry=false) ==
              Octopus.KnobRef(Symbol("t_kd.brho"))
        # a tree naming a FORGOTTEN knob: knob_value refuses it, and so does the
        # derivative that consults the registry (it used to answer `t_kd.b` as
        # if the name were an independent knob); the free-symbol partial stands
        @knob t_kd.a = 2.0
        @knob t_kd.b = 3.0
        ef = knob_expression("t_kd.a * t_kd.b")
        Octopus._forget_knob!("t_kd.b")
        @test_throws ArgumentError knob_value(ef)
        @test_throws ArgumentError knob_derivative(ef, "t_kd.a")
        @test knob_derivative(ef, "t_kd.a"; through_registry=false) ==
              Octopus.KnobRef(Symbol("t_kd.b"))

        # --- F-184: the docstring example runs ---------------------------------
        # `knob_derivative(:m.k1, :m.current)` parsed as getproperty(:m, :k1)
        # (a FieldError) and never declared m.current. The fenced example is
        # executed here, in a sandbox module, so it cannot rot unseen again.
        doc = string(Base.Docs.doc(Base.Docs.Binding(Octopus, :knob_derivative)))
        # the example is the fenced block declaring knobs (the signature block
        # renders fenced too)
        fenced = [m.captures[1] for m in eachmatch(r"```julia\n(.*?)```"s, doc)
                  if occursin("@knob", m.captures[1])]
        @test length(fenced) == 1
        if length(fenced) == 1
            sandbox = Module(:knob_derivative_docstring)
            Core.eval(sandbox, :(using Main.Octopus))
            @test (Core.eval(sandbox, Meta.parseall(only(fenced))); true)   # the example runs at all
            @test knob_value(Core.eval(sandbox, :dk1_dI)) ≈ 0.05 / 81.1
        end

        # --- F-182 (a): a negative-zero literal as the base of `^` ----------
        # printed without its parentheses, so the documented round trip
        # knob_expression(string(e)) == e re-associated it to -(0.0 ^ 2.0) and
        # the value flipped sign. `-0.0 < 0` is false; `signbit(-0.0)` is not.
        @knob t_kd.u = 2.0
        ez = Octopus.KnobCall(:^, Octopus.AbstractKnobExpression[
            Octopus.KnobConst(-0.0), Octopus.KnobConst(2.0)])
        @test string(ez) == "(-0.0) ^ 2.0"
        @test knob_expression(string(ez)) == ez
        @test knob_value(knob_expression(string(ez))) === knob_value(ez) === 0.0
        ezk = Octopus.KnobCall(:^, Octopus.AbstractKnobExpression[
            Octopus.KnobConst(-0.0), Octopus.KnobRef(Symbol("t_kd.u"))])
        @test knob_expression(string(ezk)) == ezk
        # at the top level the literal still prints bare and reads back as itself
        @test string(Octopus.KnobConst(-0.0)) == "-0.0"
        @test knob_expression("-0.0") == Octopus.KnobConst(-0.0)

        # --- F-182 (b): propertynames of a non-ASCII namespace ----------------
        # sliced a byte index by a character count: a root with one two-byte
        # character reported Symbol("") as its child, a root whose character
        # count lands inside a multi-byte character threw a StringIndexError.
        # The namespace itself always worked; only its property list lied.
        Octopus._knob_define!(Symbol("tΔ_kd.x"), Meta.parse("1.0"))
        Octopus._knob_define!(Symbol("tΔΔ.y"), Meta.parse("2.0"))
        @test propertynames(Octopus.knobs.tΔ_kd) == (:x,)
        @test propertynames(Octopus.knobs.tΔΔ) == (:y,)
        @test Symbol("tΔ_kd") in propertynames(Octopus.knobs)
        @test Octopus.knobs.tΔ_kd.x == 1.0

        # --- F-182 (c): a right-hand side over constants only -----------------
        # (`2pi`, `2 * 3`, `sqrt(16.0)`) installed a DEPENDENT knob with no
        # inputs: set_knob! then refused with "set its independent inputs
        # instead", and there were none. A knob that reads no knob is a value.
        @knob t_kd.twopi = 2pi
        @test knob_value("t_kd.twopi") == 2pi
        @test knob_dependencies("t_kd.twopi") == Symbol[]
        @test Octopus._KNOB_TABLE[Symbol("t_kd.twopi")].expression === nothing
        @test set_knob!("t_kd.twopi", 1.0) == 1.0
        @test knob_value("t_kd.twopi") == 1.0
        @knob t_kd.n::Int = 2 * 3
        @test knob_value("t_kd.n") === 6
        @test_throws ArgumentError @knob(t_kd.third::Int = 1 / 3)   # lossy, refused as any value is
        @test !(Symbol("t_kd.third") in list_knobs())
        # a constant redefinition of a dependent knob makes it independent too
        @knob t_kd.dep = t_kd.u * 2.0
        @test knob_dependents("t_kd.u") == [Symbol("t_kd.dep")]
        @knob t_kd.dep = sqrt(16.0)
        @test knob_value("t_kd.dep") == 4.0
        @test knob_dependents("t_kd.u") == Symbol[]
        @test set_knob!("t_kd.dep", 5.0) == 5.0

        # --- F-182 (d): list_knobs(prefix) and knob_report(; prefix) ----------
        # selected by STRING prefix: "t_ns" also took t_nsx.y, and "t_ns.power"
        # took t_ns.power_supply.arc_quad and t_ns.powerful.other although no
        # namespace of that name exists. A namespace prefix selects the knobs
        # under it (or the knob of exactly that path), the rule the registry's
        # structural walkers already apply.
        @knob t_ns.power_supply.arc_quad = 1000.0
        @knob t_ns.powerful.other = 1.0
        @knob t_nsx.y = 2.0
        @test list_knobs("t_ns") ==
              [Symbol("t_ns.power_supply.arc_quad"), Symbol("t_ns.powerful.other")]
        @test list_knobs("t_ns.power") == Symbol[]
        @test list_knobs("t_ns.power_supply") == [Symbol("t_ns.power_supply.arc_quad")]
        @test list_knobs("t_ns.powerful.other") == [Symbol("t_ns.powerful.other")]
        @test list_knobs("t_nsx") == [Symbol("t_nsx.y")]
        buf = IOBuffer()
        knob_report(prefix="t_ns", io=buf)
        report = String(take!(buf))
        @test occursin("t_ns.powerful.other", report) && !occursin("t_nsx.y", report)
        knob_report(prefix="t_ns.power", io=buf)
        @test occursin("No knobs are registered under \"t_ns.power\"", String(take!(buf)))

        # --- F-182 (e): knob_value on a plain number ---------------------------
        # cast it to Float64 -- against the docstring ("the result has the
        # knob's declared type") and against `_eval_knob_node`'s own refusal
        # to cast, which exists so a knob carrying a dual or a BigFloat keeps
        # it. A number passes through unchanged.
        @test knob_value(1) === 1
        @test knob_value(1.0f0) === 1.0f0
        @test knob_value(big(1.0)) isa BigFloat
        @test knob_value(3 // 4) === 3 // 4

        # --- F-184: declare-then-use inside ONE function body -----------------
        # The root constant a dotted @knob binds is created at run time, so a
        # function compiled before it existed reads it in an older world:
        # Julia 1.12 warns ("access to binding ... in a world prior to its
        # definition world") and a future version errors. The @knob docstring
        # and the design note now say so and name the forms safe from any
        # scope: the `knobs` root (precompiled into Octopus), knob_value and
        # set_knob!. Pinned: the safe form works where the warning would fire,
        # and the docstring carries the caveat.
        function _knob_declare_then_use()
            @knob t_kd_fn.x = 1.5
            Octopus.knobs.t_kd_fn.x = 2.5
            return Octopus.knobs.t_kd_fn.x + knob_value("t_kd_fn.x")
        end
        @test _knob_declare_then_use() == 5.0
        @test occursin("world age", string(Base.Docs.doc(Base.Docs.Binding(Octopus, Symbol("@knob")))))

        # --- F-184: the script-mode weak-dependency gate ------------------------
        # `const _HAS_SYMBOLICS_SCRIPT_MODE = try @eval import Symbolics; true
        # catch false end` turned a Symbolics that was importable but FAILED TO
        # LOAD into "adapter inactive, install Symbolics". The gate now closes
        # quietly only on the import's own not-available verdict (an
        # ArgumentError, which is also what package mode throws) and warns, by
        # package name and error, on anything else.
        @test isdefined(Octopus, :_script_mode_weakdep_gate)   # the gate is a function, not an inline try
        if isdefined(Octopus, :_script_mode_weakdep_gate)
            gate = Octopus._script_mode_weakdep_gate
            @test (@test_logs gate(:NoSuchWeakDep,
                                   () -> throw(ArgumentError("Package NoSuchWeakDep not found in current path")))) === false
            @test (@test_logs gate(:NoSuchWeakDep,
                                   () -> throw(ArgumentError("Package Octopus does not have NoSuchWeakDep in its dependencies")))) === false
            @test (@test_logs (:warn, r"BrokenWeakDep.*failed to load") match_mode=:any gate(
                      :BrokenWeakDep, () -> error("Failed to precompile BrokenWeakDep"))) === false
            @test gate(:FineWeakDep, () -> nothing) === true
        end
        @test Octopus._HAS_SYMBOLICS_SCRIPT_MODE isa Bool

        # --- F-184: the receipt's epoch is the one its values were read under --
        # `resolve_knobs` evaluated every parameter and only then read the
        # epoch, so a set_knob! interleaved between the two stamped the
        # :knob_resolution receipt with an epoch newer than its values. The
        # epoch is read first now, as the recompile gates read it before they
        # compile; the container above moves the knob on every access and
        # stands in for the concurrent mutator.
        @knob t_kd.r = 0.3
        spec_mv = ElementSpec{:quadrupole}(; L=0.4, nst=4,
            kn=_KnobMutatingVector(Any[0.0, knob_expression("t_kd.r")], Symbol("t_kd.r")))
        e_before = knob_epoch()
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            Octopus.resolve_knobs(spec_mv)
        end
        rec = only(filter(r -> r.consumer === :knob_resolution, execution_receipts(audit)))
        @test knob_epoch() > e_before                   # the mutator did move it during the walk
        @test rec.values.epoch == e_before              # the receipt names the epoch its walk began under
    finally
        reset_knobs!()
    end
end
@testset "Every script-mode weak-dependency import goes through the one gate" begin
    # The two script-mode twins of the package extensions (the Symbolics
    # adapter, src/knobs/symbolic.jl, and the ForwardDiff rules,
    # src/Octopus.jl) decide whether an optional package is active. Fix batch 3
    # (F-184) gave the Symbolics twin `_script_mode_weakdep_gate`, which closes
    # quietly only on the import's own not-available verdict and warns on a
    # package that is importable but fails to load; the ForwardDiff twin kept
    # the bare `try ... catch false end` that turns every load failure into
    # "not installed" (fix batch 3 units L and M, integrator notes; hygiene
    # batch, owner decision 18). The derived set is every `import` of a
    # `[weakdeps]` package the parser finds in `src/` (an independent
    # enumeration: Project.toml's table, not a list of gates), and each must
    # sit in the attempt of a `_script_mode_weakdep_gate(:<that package>, ...)`.
    project = Octopus.TOML.parsefile(joinpath(pkgdir(Octopus), "Project.toml"))
    weakdeps = Set(Symbol.(keys(get(project, "weakdeps", Dict{String,Any}()))))
    @test :ForwardDiff in weakdeps && :Symbolics in weakdeps
    # Every `import P` of a weak dependency in `ex`, with whether it is inside
    # the attempt of a gate call naming P.
    function weak_imports(ex, gated_for=Symbol[], out=Tuple{Symbol,Bool}[])
        if ex isa Expr
            if ex.head === :import || ex.head === :using
                for a in ex.args
                    path = a isa Expr && a.head === :(:) ? a.args[1] : a
                    if path isa Expr && path.head === :. && !isempty(path.args) &&
                       path.args[1] isa Symbol && path.args[1] in weakdeps
                        push!(out, (path.args[1], path.args[1] in gated_for))
                    end
                end
                return out
            end
            inner = gated_for
            if ex.head === :call && !isempty(ex.args) && ex.args[1] === :_script_mode_weakdep_gate &&
               length(ex.args) >= 3 && ex.args[2] isa QuoteNode && ex.args[2].value isa Symbol
                inner = vcat(gated_for, ex.args[2].value)
            end
            for a in ex.args
                weak_imports(a, inner, out)
            end
        end
        return out
    end
    # The module's own code: the include tree from src/Octopus.jl, read
    # through the parser (a standalone child script under src/contracts/ that
    # runs `using MPI` in its own process is not the module, and is not walked).
    function included_files(path, out=String[])
        path in out && return out
        push!(out, path)
        walk(ex) = ex isa Expr && (ex.head === :call && length(ex.args) == 2 && ex.args[1] === :include &&
                                   ex.args[2] isa String ?
                                   included_files(normpath(joinpath(dirname(path), ex.args[2])), out) :
                                   foreach(walk, ex.args))
        walk(Meta.parseall(read(path, String); filename=path))
        return out
    end
    files = included_files(joinpath(pkgdir(Octopus), "src", "Octopus.jl"))
    @test length(files) > 50 && any(endswith(joinpath("knobs", "symbolic.jl")), files)
    found = Tuple{String,Symbol,Bool}[]
    for path in files
        for (pkg, gated) in weak_imports(Meta.parseall(read(path, String); filename=path))
            push!(found, (relpath(path, pkgdir(Octopus)), pkg, gated))
        end
    end
    # Both twins are found (the walker is not vacuous), and every import is gated.
    @test Set(p for (_, p, _) in found) == Set((:ForwardDiff, :Symbolics))
    ungated = [(file, pkg) for (file, pkg, gated) in found if !gated]
    @test isempty(ungated)
    isempty(ungated) || @info "ungated script-mode weak-dependency imports" ungated
    # The walker can fail: the pre-fix spelling, a gate naming another package,
    # and a gated import are told apart.
    @test weak_imports(Meta.parse("const _HAS_FORWARDDIFF_SCRIPT_MODE = try @eval import ForwardDiff; true catch; false end")) ==
          [(:ForwardDiff, false)]
    @test weak_imports(Meta.parse("_script_mode_weakdep_gate(:Symbolics, () -> @eval import ForwardDiff)")) ==
          [(:ForwardDiff, false)]
    @test weak_imports(Meta.parse("_script_mode_weakdep_gate(:ForwardDiff, () -> @eval import ForwardDiff)")) ==
          [(:ForwardDiff, true)]
    # Both gates are Bool constants of the module.
    @test Octopus._HAS_FORWARDDIFF_SCRIPT_MODE isa Bool
    @test Octopus._HAS_SYMBOLICS_SCRIPT_MODE isa Bool
end

# Plan step 4, unit B2 (docs/todo.md, "The stored forms of the removed spellings: one rule for the snapshot, the
# flexible form and the overrides", decided by the owner 2026-12-05: refuse everywhere). The one table of the
# removed stored keys, `Octopus._REMOVED_STORED_KEYS` (kind => [(key, replacement, stamp, nothing_only)]), is (1)
# compared with an independent enumeration through the registry and the constructors' methods: a keyword a kind's
# friendly constructor refuses as removed (the API cleanup's stamp, or the hygiene batch's for the PTC cavities'
# `beta0`, folded into the table by the integration), and the kind's schema does not declare, is a removed stored
# key; a keyword the schema DOES declare (with a type admitting `nothing`) that the constructor refuses as removed
# when given `nothing` is a removed stored VALUE, a `nothing_only` row (plan step 6, the owner's answer 8: the
# Gaussian strong beam's four slice offsets, whose `nothing` the constructor stored until then); and (2) every row
# is refused by name, its replacement written out, on every route into a spec's stored
# parameters or a placement's overrides, before anything is stored: the flexible form, a spec assignment,
# `set_param!`, a placement assignment, `with_overrides`, a `LineEntry` built with overrides, the class form, the
# writer and the compile (a key put past every door through the raw dictionary), the snapshot reader's element
# tables and member overrides (the forms a file written before the cleanup holds included), and the snapshot a
# run artifact embeds under /machine_snapshots/<sha256>.
@testset "Removed stored keys: the one table equals the constructors' removed keywords, and every row is refused by name on every route" begin
    table = Octopus._REMOVED_STORED_KEYS
    stamps = (Octopus._REMOVED_IN_API_CLEANUP, Octopus._REMOVED_IN_HYGIENE_BATCH, Octopus._REMOVED_IN_TURN_VALUES)
    msgof(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    # (1) The independent enumeration, through the registry and reflection. A kind's candidate keywords are those
    #     its friendly constructor (and its typed form) declares, and those of every private Octopus method that
    #     takes at least three of the kind's parameters -- the forwarders a constructor hands its `kwargs...` to
    #     (the thin cavities' `beta0` is declared only by `_rf_cavity_params` and `_accelerating_cavity_params`).
    #     Each candidate outside the kind's schema is given to the constructor beside the kind's example: a refusal
    #     carrying a removal stamp marks a removed spelling, whose stored key the table must hold.
    #     (Measured 2026-12-06: 121 probes, about 11 s; the whole keyword vocabulary instead took over ten minutes.)
    private_decls = Set{Symbol}[]
    for n in names(Octopus; all=true)
        (startswith(string(n), "_") && isdefined(Octopus, n)) || continue
        f = getfield(Octopus, n)
        (f isa Function || f isa Type) || continue
        for m in methods(f)
            m.module === Octopus || continue
            d = Set{Symbol}(kw for kw in Base.kwarg_decl(m) if !endswith(string(kw), "..."))
            isempty(d) || push!(private_decls, d)
        end
    end
    derived = Set{Tuple{Symbol,Symbol}}()
    Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
        for (k, meta) in Octopus.ELEMENT_META_BY_KIND
            ctor = meta.friendly_constructor
            (ctor === nothing || !(meta.example isa ElementSpec)) && continue
            schema = Set{Symbol}(keys(meta.parameters))
            kws = Set{Symbol}()
            for c in (ctor isa UnionAll ? (ctor, ctor{Float64}) : (ctor,)), m in methods(c), kw in Base.kwarg_decl(m)
                endswith(string(kw), "...") || push!(kws, kw)
            end
            foreach(d -> count(in(schema), d) >= 3 && union!(kws, d), private_decls)
            base = Octopus.params(meta.example)
            for kw in setdiff(kws, schema)
                m = msgof(() -> ctor(; merge(copy(base), Dict{Symbol,Any}(kw => 1.0))...))
                any(st -> occursin(st, m), stamps) && push!(derived, (k, kw))
            end
        end
    end
    # The removed stored VALUES (`nothing_only` rows): a schema keyword whose declared type admits `nothing`, given
    # `nothing` to the friendly constructor beside the kind's example, refused with a removal stamp and by name.
    derived_nothing = Set{Tuple{Symbol,Symbol}}()
    admits_nothing(T) = T isa Union && Nothing in Base.uniontypes(T)
    Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
        for (k, meta) in Octopus.ELEMENT_META_BY_KIND
            ctor = meta.friendly_constructor
            (ctor === nothing || !(meta.example isa ElementSpec)) && continue
            for (kw, pm) in pairs(meta.parameters)
                (pm isa Octopus.ParamMeta && admits_nothing(pm.type)) || continue
                m = msgof(() -> ctor(; merge(copy(Octopus.params(meta.example)), Dict{Symbol,Any}(kw => nothing))...))
                (any(st -> occursin(st, m), stamps) && occursin("`$(kw)`", m)) && push!(derived_nothing, (k, kw))
            end
        end
    end
    rows = Set{Tuple{Symbol,Symbol}}((k, r.key) for (k, ps) in table for r in ps if !r.nothing_only)
    nothing_rows = Set{Tuple{Symbol,Symbol}}((k, r.key) for (k, ps) in table for r in ps if r.nothing_only)
    @test all(r -> r.stamp in stamps, (r for (_, ps) in table for r in ps))      # every row carries a removal stamp
    @test !isempty(derived) && derived == rows
    @test !isempty(derived_nothing) && derived_nothing == nothing_rows
    @test nothing_rows == Set((:gaussian_strong_beam, k) for k in Octopus._REMOVED_GAUSSIAN_OFFSET_KEYWORDS)
    # A removed keyword given as `nothing` is refused by its PRESENCE (the owner's answer 6 of 2026-12-06; the
    # default is `_NOT_GIVEN`, src/knowledge/Knowledge.jl), by name, like any other value: until plan step 5b
    # `LumpedRadSpec(; sigma = nothing)` and `GaussianStrongBeamSpec(; mean = nothing, hvoffset = nothing)` built.
    accepted_nothing = Tuple{Symbol,Symbol}[]
    Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
        for (k, kw) in derived
            meta = Octopus.ELEMENT_META_BY_KIND[k]
            m = msgof(() -> meta.friendly_constructor(; merge(copy(Octopus.params(meta.example)),
                                                               Dict{Symbol,Any}(kw => nothing))...))
            (any(st -> occursin(st, m), stamps) && occursin("`$(kw)`", m)) || push!(accepted_nothing, (k, kw))
        end
    end
    @test isempty(accepted_nothing)
    @test all(k -> haskey(Octopus.ELEMENT_META_BY_KIND, k), keys(table))
    # Every removed key has left its kind's schema (the snapshot's declared keys, `_toml_declared_keys`, too); every
    # removed value's key is still a parameter.
    @test all(((k, key),) -> !haskey(Octopus.ELEMENT_META_BY_KIND[k].parameters, key) &&
                             !(key in Octopus._toml_declared_keys(Octopus.ELEMENT_META_BY_KIND[k])), rows)
    @test all(((k, key),) -> haskey(Octopus.ELEMENT_META_BY_KIND[k].parameters, key), nothing_rows)
    # (2) Every route, for every row. A value per row (a new row without one fails here), and the forms a machine
    #     file written before the cleanup stores (`{ nothing = true }` is the stored `nothing`).
    removed_noise = [(k,r.key) for (k, ps) in table for r in ps if r.stamp == Octopus._REMOVED_IN_TURN_VALUES]
    @test Set(removed_noise) == Set((k, p) for k in (:thin_rf_cavity, :thin_crab_cavity) for p in (:phase_noise, :strength_noise))
    values = Dict{Tuple{Symbol,Symbol},Any}(
        (row => nothing for row in removed_noise)...,
        (:thin_rf_cavity, :beta0) => 0.95, (:thin_accelerating_cavity, :beta0) => 0.95,
        (:rf_cavity, :beta0) => 0.95, (:crab_cavity, :beta0) => 0.95,
        (:lumped_radiation, :sigma) => (1.0e-3, 2.0e-3, 3.0e-3),
        (:gaussian_strong_beam, :mean) => (1.0e-6, 0.0, 0.0, 0.0, 0.0, 0.0),
        (:gaussian_strong_beam, :hvoffset) => Dict(:coef => 1.0e-6, :frequency => 197.0e6),
        ((:gaussian_strong_beam, k) => nothing for k in Octopus._REMOVED_GAUSSIAN_OFFSET_KEYWORDS)...)
    file_values = Dict{Tuple{Symbol,Symbol},Any}(
        (row => (row[1] == :thin_crab_cavity ? [Dict("nothing" => true)] : Dict("nothing" => true)) for row in removed_noise)...,
        ((:gaussian_strong_beam, k) => Dict("nothing" => true) for k in Octopus._REMOVED_GAUSSIAN_OFFSET_KEYWORDS)...,
        (:lumped_radiation, :sigma) => [-1.0, -1.0, -1.0],
        (:gaussian_strong_beam, :mean) => Dict("nothing" => true),
        (:gaussian_strong_beam, :hvoffset) => Dict("nothing" => true))
    enc(x) = x isa Tuple ? collect(x) : x isa AbstractDict ? Dict(string(a) => enc(b) for (a, b) in x) : x
    for (k, ps) in table, (key, replacement, stamp, nothing_only) in ps
        @testset let row = "$(k).$(key)"
            @test haskey(values, (k, key))
            v = values[(k, key)]
            meta = Octopus.ELEMENT_META_BY_KIND[k]
            fresh() = ElementSpec{k}(merge(copy(Octopus.params(meta.example)), Dict{Symbol,Any}(:name => "E")))
            named(m) = occursin(stamp, m) && occursin("`$(key)`", m)               # the removed spelling, by name
            refused(m) = named(m) && occursin(replacement, m)                      # ...with the table's replacement
            # the flexible form, the one door of the friendly, typed and class forms and the reader's tables
            @test refused(msgof(() -> ElementSpec{k}(merge(copy(Octopus.params(meta.example)),
                                                            Dict{Symbol,Any}(:name => "E", key => v)))))
            s = fresh()
            @test refused(msgof(() -> setproperty!(s, key, v))) && !hasparam(s, key)       # spec.key = v
            @test refused(msgof(() -> set_param!(s, key, v))) && !hasparam(s, key)         # the metadata door
            line = BeamLine("RSK", DriftSpec(L=1.0), s)
            ent = line_entries(line)[2]
            @test refused(msgof(() -> setproperty!(ent, key, v))) && !haskey(ent.overrides, key)   # entry.key = v
            mw = msgof(() -> with_overrides(Lattice(line), "RSK/E" => Dict{Symbol,Any}(key => v)))
            @test refused(mw) && occursin("placement RSK/E", mw)
            @test refused(msgof(() -> Octopus.LineEntry(s, copy(ent.path), Set{Symbol}(), Dict{Symbol,Any}(key => v))))
            # the friendly constructor's keyword and the class form of a template holding the key past every
            # door (the raw dictionary): refused by the constructor's own message, by name
            @test named(msgof(() -> meta.friendly_constructor(; merge(copy(Octopus.params(meta.example)),
                                                                       Dict{Symbol,Any}(key => v))...)))
            raw = fresh()
            Octopus.params(raw)[key] = v
            @test named(msgof(() -> meta.friendly_constructor(raw; name="E2")))
            @test refused(msgof(() -> compile_runtime(raw)))                                  # the compile
            lat = Lattice(BeamLine("RSK", DriftSpec(L=1.0), fresh()))
            text = machine_toml(Machine("RSKM"; lattices=(lat,)))
            Octopus.params(line_entries(lat.line)[2].spec)[key] = v
            @test refused(msgof(() -> machine_toml(Machine("RSKM"; lattices=(lat,)))))        # the writer
            # the snapshot reader: an element table and a member override, at their location, with the remedy
            # for a file (re-export); the file forms of an older writer too
            doc = Octopus.TOML.parse(text)
            eid = only(i for (i, t) in doc["lattices"]["RSK"]["elements"] if t["kind"] == String(k))
            lid = doc["lattices"]["RSK"]["line"]
            members(d) = d["lattices"]["RSK"]["lines"][lid]["members"]
            mi = only(j for (j, m) in enumerate(members(doc)) if m["ref"] == eid)
            edit(f) = (d = Octopus.TOML.parse(text); f(d); sprint(Octopus.TOML.print, d))
            @test msgof(() -> parse_machine(text)) == "ACCEPTED"                              # the control
            # (a stored `nothing` has the file form alone)
            for fv in (v === nothing ? (file_values[(k, key)],) : (enc(v), get(file_values, (k, key), enc(v))))
                me = msgof(() -> parse_machine(edit(d -> (d["lattices"]["RSK"]["elements"][eid][string(key)] = fv))))
                @test refused(me) && occursin("elements.$(eid).$(key)", me) && occursin("re-export", me)
                mo = msgof(() -> parse_machine(edit(d -> (members(d)[mi]["overrides"] = Dict(string(key) => fv)))))
                @test refused(mo) && occursin("overrides.$(key)", mo) && occursin("re-export", mo)
            end
            # the snapshot a run artifact embeds: an artifact whose /machine_snapshots text an older writer wrote
            mktempdir() do dir
                path = joinpath(dir, "rsk.h5")
                drift = Lattice(BeamLine("RSKD", DriftSpec(L=1.0)))
                execute!(TrackingTask(drift; machine=Machine(drift), policy=CPUThreadsExecutionPolicy(threads=1),
                                      artifact=path), Phase6DRep(ntuple(_ -> zeros(4), 6)...); turns=1)
                old = edit(d -> (d["lattices"]["RSK"]["elements"][eid][string(key)] =
                                     v === nothing ? file_values[(k, key)] : enc(v)))
                Octopus.HDF5.h5open(path, "r+") do f
                    g = f["machine_snapshots"]
                    digest = only(keys(g))
                    Octopus.HDF5.delete_object(g, digest)
                    g[digest] = old
                end
                ma = msgof(() -> read_machine(TaskOutput(path)))
                @test refused(ma) && occursin("elements.$(eid).$(key)", ma) && occursin("re-export", ma)
            end
            # A removed stored VALUE's key stays a parameter: a value (the tuple `offset_slices!` writes) passes
            # every route a `nothing` is refused on, and the snapshot writes it and reads it back.
            if nothing_only
                ns = Octopus.params(meta.example)[:ns]
                t = ntuple(i -> 1.0e-7 * i, ns)
                @test msgof(() -> ElementSpec{k}(merge(copy(Octopus.params(meta.example)), Dict{Symbol,Any}(:name => "E", key => t)))) == "ACCEPTED"
                s2 = fresh()
                @test msgof(() -> setproperty!(s2, key, t)) == "ACCEPTED" && s2.params[key] == t
                @test msgof(() -> set_param!(fresh(), key, t)) == "ACCEPTED"
                l2 = BeamLine("RSK", DriftSpec(L=1.0), fresh())
                @test msgof(() -> setproperty!(line_entries(l2)[2], key, t)) == "ACCEPTED"
                @test msgof(() -> with_overrides(Lattice(BeamLine("RSK", DriftSpec(L=1.0), fresh())), "RSK/E" => Dict{Symbol,Any}(key => t))) == "ACCEPTED"
                shaped = Lattice(BeamLine("RSK", DriftSpec(L=1.0), offset_slices(fresh(), (hoffset = t, pyoffset = t))))
                @test parse_machine(machine_toml(Machine(shaped)))[:RSK] == shaped
            end
        end
    end
end

# [OV] Plan step 9 part (c), unit OV: overlay files (docs/design/machine_description.md, the addendum
# after D18, item (b)): the format, the order of apply_overlay (every check, then the knobs, then the
# record), the reserved saved-data key, the record in the run artifact. Knob roots of their own
# (ovl_*), every knob a testset moves restored before it ends.

@testset "Machine overlays: parse_overlay reads the format and refuses every malformed key by name" begin
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    text = """
    overlay = 1
    name = "ovl_scenario"
    machine = "OVLM"
    description = "a squeeze, step 3"

    [knobs]
    "ovl_p.k1" = 0.123
    ovl_p.arc.n = { type = "Int", value = 6 }

    [[overrides]]
    lattice = "OVLM"
    path = "OVLM/QF[2]"
    set = { kn = [0.0, 1.52] }

    [[overrides]]
    tag = "cryostat"
    set = { x_offset = 1.0e-4 }

    [[overrides]]
    kind = "drift"
    set = { L = 0.7 }
    """
    ov = parse_overlay(text; source="fixture")
    @test ov isa MachineOverlay && ov.name == "ovl_scenario" && ov.machine == "OVLM" &&
          ov.description == "a squeeze, step 3" && ov.source == "fixture" && ov.text == text
    @test ov.sha256 == bytes2hex(Octopus.SHA.sha256(Vector{UInt8}(codeunits(text)))) && length(ov.sha256) == 64
    # The knob values sorted by path, the typed spelling's type kept; the entries in file order, each
    # selector as with_overrides takes it.
    @test [k.path for k in ov.knobs] == [Symbol("ovl_p.arc.n"), Symbol("ovl_p.k1")]
    @test ov.knobs[1].value == 6 && ov.knobs[1].type === Int && ov.knobs[2].value == 0.123 && ov.knobs[2].type === nothing
    @test [e.by for e in ov.overrides] == [:path, :tag, :kind]
    @test ov.overrides[1].selector == "OVLM/QF[2]" && ov.overrides[1].lattice == "OVLM"
    @test ov.overrides[2].selector === :cryostat && ov.overrides[2].lattice === nothing
    @test ov.overrides[3].selector === ElementSpec{:drift} && ov.overrides[3].set == Dict("L" => 0.7)
    @test occursin("MachineOverlay(\"ovl_scenario\" for \"OVLM\": 2 knob values, 3 override entries", repr(ov))
    # The optional keys absent: nothing; the file route records the absolute path.
    let o = parse_overlay("overlay = 1\nname = \"n\"\n[knobs]\n\"ovl_p.k1\" = 1\n")
        @test o.machine === nothing && o.description === nothing && o.source == "<text>" && isempty(o.overrides)
    end
    mktempdir() do dir
        p = joinpath(dir, "scenario.toml")
        write(p, text)
        o = read_overlay(p)
        @test o.source == abspath(p) && o.text == text && o.sha256 == ov.sha256
        m = msg(() -> read_overlay(joinpath(dir, "missing.toml")))
        @test occursin("read_overlay: no file at", m) && occursin("parse_overlay(text)", m)
    end
    # Every refusal names the source, the key's path and the reason.
    base = "overlay = 1\nname = \"n\"\n"
    knob1 = "[knobs]\n\"ovl_p.k1\" = 1.0\n"
    cases = [
        ("overlay = 1\nname = ", "the text is not valid TOML"),
        ("name = \"n\"\n" * knob1, "at the top level: the text states no `overlay` format"),
        ("overlay = 2\nname = \"n\"\n" * knob1, "at overlay: unknown overlay format 2"),
        ("overlay = true\nname = \"n\"\n" * knob1, "at overlay: unknown overlay format true"),
        ("overlay = \"1\"\nname = \"n\"\n" * knob1, "at overlay: unknown overlay format \"1\""),
        ("overlay = 1\n" * knob1, "at name: an overlay needs `name`, a non-empty string"),
        ("overlay = 1\nname = \"  \"\n" * knob1, "at name: an overlay needs `name`"),
        ("overlay = 1\nname = 3\n" * knob1, "at name: an overlay needs `name`"),
        (base * "lattices = 1\n" * knob1, "at lattices: unknown key \"lattices\"; an overlay's keys are overlay, name, machine, description, knobs, overrides"),
        (base * "machine = 3\n" * knob1, "at machine: `machine` must be a non-empty string; got 3"),
        (base * "description = 1\n" * knob1, "at description: `description` must be a string; got 1"),
        (base * "knobs = 3\n", "at knobs: [knobs] must be a table"),
        (base * "[knobs]\n\"ovl_p.k1\" = { expr = \"ovl_p.k2 * 2.0\" }\n", "at knobs.ovl_p.k1: the knob ovl_p.k1 is given as a definition (expr)"),
        (base * "[knobs]\n\"ovl_p.k1\" = { type = \"Float64\", unset = true }\n", "is given as a definition (type, unset); an overlay moves the values"),
        (base * "[knobs]\n\"ovl_p.k1\" = true\n", "at knobs.ovl_p.k1: the knob ovl_p.k1 takes a number; got true"),
        (base * "[knobs]\n\"ovl_p.k1\" = \"1.0\"\n", "the knob ovl_p.k1 takes a number; got \"1.0\""),
        (base * "[knobs]\n\"ovl_p.k1\" = { type = \"Real\", value = 1.0 }\n", "unknown type name \"Real\"; the types a knob value names are"),
        (base * "[knobs]\n\"ovl_p.k1\" = { type = \"Int\" }\n", "a typed knob value needs both `type` and `value`"),
        (base * "[knobs]\n\"ovl_p.k1\" = { type = \"Int\", value = 1, note = \"x\" }\n", "unknown key \"note\" in a typed knob value"),
        (base * "[knobs]\n\"ovl_p.k1\" = 1.0\n[knobs.ovl_p]\nk1 = 2.0\n", "the knob ovl_p.k1 is given twice"),
        (base * "[knobs]\n[knobs.ovl_p]\n", "an empty table where a knob value or a namespace of knob values belongs"),
        (base * "[overrides]\npath = \"R/Q\"\nset = { L = 1.0 }\n", "at overrides: `overrides` must be an array of tables, each entry written [[overrides]]"),
        (base * "[[overrides]]\npath = \"R/Q\"\nvalues = { L = 1.0 }\n", "at overrides[1].values: unknown key \"values\" in an override entry; its keys are lattice, path, tag, kind, set"),
        (base * "[[overrides]]\nset = { L = 1.0 }\n", "at overrides[1]: an override entry names its placements by exactly one of path"),
        (base * "[[overrides]]\npath = \"R/Q\"\ntag = \"t\"\nset = { L = 1.0 }\n", "exactly one of path (a selector such as \"RING/QF[2]\"), tag (a placement tag) and kind (a registered kind name); got path and tag"),
        (base * "[[overrides]]\npath = \"R/Q[0]\"\nset = { L = 1.0 }\n", "at overrides[1].path: the selector does not parse: ordinals are 1-based"),
        (base * "[[overrides]]\npath = 3\nset = { L = 1.0 }\n", "at overrides[1].path: `path` must be a non-empty string; got 3"),
        (base * "[[overrides]]\nkind = \"quad\"\nset = { L = 1.0 }\n", "at overrides[1].kind: unknown element kind \"quad\"; the registered kinds are"),
        (base * "[[overrides]]\npath = \"R/Q\"\n", "at overrides[1]: an override entry needs `set`"),
        (base * "[[overrides]]\npath = \"R/Q\"\nset = 1.0\n", "at overrides[1].set: `set` must be a table of parameter = value; got 1.0"),
        (base * "[[overrides]]\nlattice = 3\npath = \"R/Q\"\nset = { L = 1.0 }\n", "at overrides[1].lattice: `lattice` must be the non-empty name"),
        (base, "at the top level: the overlay \"n\" sets no knob value and has no override entry"),
        (base * "[knobs]\n", "sets no knob value and has no override entry"),
    ]
    for (t, want) in cases
        m = msg(() -> parse_overlay(t; source="case"))
        ok = startswith(m, "ArgumentError: machine overlay \"case\": ") && occursin(want, m)
        ok || @info "overlay refusal" t want m
        @test ok
    end
    # Every registered kind is a valid `kind` (derived from the registry, not a list kept here).
    for k in keys(Octopus.ELEMENT_META_BY_KIND)
        @test only(parse_overlay(base * "[[overrides]]\nkind = \"$(k)\"\nset = { L = 1.0 }\n").overrides).selector === ElementSpec{k}
    end
end

@testset "Machine overlays: apply_overlay checks everything first, then sets the knobs and derives through with_overrides; a refused overlay changes nothing" begin
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    @knob ovl_a.k1 = 1.5
    @knob ovl_a.trim = 0.02
    @knob ovl_a.d = ovl_a.trim * 2.0
    @knob ovl_a.n::Int = 4
    @knob ovl_x.k = 1.0                              # declared, outside the machine's roots
    knob_paths = [Symbol("ovl_a.k1"), Symbol("ovl_a.trim"), Symbol("ovl_a.d"), Symbol("ovl_a.n"), Symbol("ovl_x.k")]
    original = Dict(p => knob_value(p) for p in knob_paths if p !== Symbol("ovl_a.d"))
    knobs_now() = Dict(p => knob_value(p) for p in knob_paths)
    restore!() = foreach(p -> set_knob!(p, original[p]), collect(keys(original)))
    QF  = QuadrupoleSpec(; name="QF", L=0.35, k1=@knob_expr(ovl_a.k1), nst=4, integrator_order=4)
    QD  = QuadrupoleSpec(; name="QD", L=0.25, kn=(0.0, -1.1), nst=4, integrator_order=4)
    D   = DriftSpec(; name="D", L=0.6)
    MK  = MarkerSpec(; name="MK")
    lat = Lattice(BeamLine("OVA", QF, D, QD, D, MK); knob_root=:ovl_a)
    m = Machine(lat)
    pristine = Lattice(BeamLine("OVA", QF, D, QD, D, MK); knob_root=:ovl_a)
    try
        # (1) An overlay that applies: two knob values (one typed), a tuple, a knob expression, a kind.
        text = """
        overlay = 1
        name = "ovl_trim"
        machine = "OVA"
        [knobs]
        "ovl_a.trim" = 0.05
        "ovl_a.n" = { type = "Int", value = 6 }
        [[overrides]]
        path = "OVA/QD"
        set = { kn = [0.0, -1.2], x_offset = { expr = "ovl_a.trim * 3.0" } }
        [[overrides]]
        kind = "drift"
        set = { L = 0.7 }
        [[overrides]]
        path = "OVA/D[2]"
        set = { L = 0.65 }
        """
        ov = parse_overlay(text; source="ovl_trim.toml")
        epoch = knob_epoch()
        derived = apply_overlay(m, ov)
        @test knob_value("ovl_a.trim") == 0.05 && knob_value("ovl_a.n") === 6 && knob_value("ovl_a.d") == 0.1
        @test knob_value("ovl_a.k1") == 1.5 && knob_epoch() > epoch
        es = line_entries(derived[:OVA].line)
        ovr(i) = getfield(es[i], :overrides)
        # The snapshot's value rules with the placement's kind hint: `kn` a tuple (the kind declares one), the
        # `{ expr }` a knob expression; a later entry wins on the same placement and key.
        @test ovr(3)[:kn] === (0.0, -1.2) && ovr(3)[:x_offset] isa AbstractKnobExpression &&
              knob_value(ovr(3)[:x_offset]) ≈ 0.15
        @test ovr(2)[:L] === 0.7 && ovr(4)[:L] === 0.65 && isempty(ovr(1)) && isempty(ovr(5))
        # The hand-built twin: with_overrides with the same pairs is the same lattice.
        twin = with_overrides(m, :OVA, "OVA/QD" => (kn=(0.0, -1.2), x_offset=@knob_expr(ovl_a.trim * 3.0)),
                              ElementSpec{:drift} => (L=0.7,), "OVA/D[2]" => (L=0.65,))
        @test derived[:OVA] == twin[:OVA] && derived.name == "OVA" && derived.knob_roots == m.knob_roots
        @test derived[:OVA] != lat                                     # anti-vacuity
        # The source untouched; the record attached.
        @test lat == pristine && m[:OVA] === lat && !haskey(m.data, :overlays)
        rec = only(derived.data[:overlays])
        @test rec == (name="ovl_trim", machine="OVA", description=nothing, source="ovl_trim.toml", sha256=ov.sha256, text=text)
        # The path form reads the file, and records its absolute path.
        restore!()
        mktempdir() do dir
            p = joinpath(dir, "ovl_trim.toml")
            write(p, text)
            d2 = apply_overlay(m, p)
            @test d2[:OVA] == derived[:OVA] && only(d2.data[:overlays]).source == abspath(p) &&
                  only(d2.data[:overlays]).sha256 == ov.sha256 && knob_value("ovl_a.trim") == 0.05
        end
        restore!()

        # (2) Refused overlays leave the machine, its lattices and the knob table as they were: the
        #     snapshot text, every knob value and the knob epoch read before and after each.
        refused(t, want) = begin
            before_text, before_knobs, before_epoch = machine_toml(m), knobs_now(), knob_epoch()
            r = msg(() -> apply_overlay(m, parse_overlay(t; source="case")))
            ok = startswith(r, "ArgumentError: machine overlay \"case\": ") && occursin(want, r)
            ok || @info "overlay refusal" t want r
            @test ok
            @test machine_toml(m) == before_text && knobs_now() == before_knobs && knob_epoch() == before_epoch
            @test lat == pristine && !haskey(m.data, :overlays)
        end
        hdr = "overlay = 1\nname = \"bad\"\n"
        good_override = "[[overrides]]\npath = \"OVA/QD\"\nset = { kn = [0.0, -1.3] }\n"
        good_knob = "[knobs]\n\"ovl_a.trim\" = 0.07\n"
        # A valid override with an invalid knob, and a valid knob with an invalid override.
        refused(hdr * "[knobs]\n\"ovl_a.nope\" = 1.0\n" * good_override,
                "at knobs.ovl_a.nope: the knob ovl_a.nope is not declared in this process")
        refused(hdr * good_knob * "[[overrides]]\npath = \"OVA/QD\"\nset = { k1 = 1.0 }\n",
                "at overrides[1]: with_overrides(\"OVA\"): placement OVA/QD: `k1` is folded into `kn[2]`")
        refused(hdr * good_knob * good_override * "[[overrides]]\npath = \"OVA/QX\"\nset = { L = 1.0 }\n",
                "at overrides[2]: with_overrides(\"OVA\"): the selector \"OVA/QX\" matches no placement of line \"OVA\"")
        # The knob checks.
        refused(hdr * "[knobs]\n\"ovl_a.d\" = 1.0\n", "the knob ovl_a.d is derived, defined by the expression ovl_a.trim * 2.0")
        refused(hdr * "[knobs]\n\"ovl_x.k\" = 2.0\n", "the knob ovl_x.k is under none of the knob roots the machine \"OVA\" and its lattices declare (ovl_a)")
        refused(hdr * "[knobs]\n\"ovl_a.n\" = 1.5\n", "knob ovl_a.n is declared ::Int64; cannot convert 1.5::Float64 to it")
        refused(hdr * "[knobs]\n\"ovl_a.trim\" = { type = \"Float32\", value = 1.0 }\n", "the knob ovl_a.trim is declared ::Float64, and the overlay types its value Float32")
        refused(hdr * "[knobs]\n\"ovl_a.trim\" = nan\n", "the knob ovl_a.trim takes a finite number")
        refused(hdr * "[knobs]\n\"ovl_a.trim\" = inf\n", "the knob ovl_a.trim takes a finite number")
        refused(hdr * "machine = \"EIC\"\n" * good_knob, "at machine: the overlay \"bad\" is written for the machine \"EIC\" and was applied on the machine \"OVA\"")
        # The override checks: by construction through with_overrides, and the value rules.
        refused(hdr * "[[overrides]]\nlattice = \"HSR\"\npath = \"OVA/QD\"\nset = { L = 1.0 }\n", "with_overrides(\"OVA\"): no lattice named \"HSR\"")
        refused(hdr * "[[overrides]]\npath = \"OVA/QD\"\nset = {}\n", "is empty, so the variant would change nothing")
        refused(hdr * "[[overrides]]\nkind = \"drift\"\nset = { voltage = 1.0 }\n", "placement OVA/D: `voltage` is not a parameter the kind :drift declares")
        refused(hdr * "[[overrides]]\npath = \"OVA/MK\"\nset = { L = 1.0 }\n", "placement OVA/MK: `L` is not a parameter the kind :marker declares")
        refused(hdr * "[[overrides]]\npath = \"OVA/QD\"\nset = { kn = \"a\" }\n", "at overrides[1].set.kn: a bare string \"a\" where the kind declares")
        refused(hdr * "[[overrides]]\npath = \"OVA/QD\"\nset = { name = \"QQ\" }\n", "placement OVA/QD: `name` cannot be overridden on the placement OVA/QD")
        # A selector matching several placements is one value when they decode it alike (two Float64
        # quadrupoles); a Float32 lattice narrows the value by its elements' stored type, as the snapshot does.
        let d = apply_overlay(m, parse_overlay(hdr * "[[overrides]]\nkind = \"quadrupole\"\nset = { kn = [0.0, 0.3] }\n"))
            @test [get(getfield(e, :overrides), :kn, nothing) for e in line_entries(d[:OVA].line)] ==
                  [(0.0, 0.3), nothing, (0.0, 0.3), nothing, nothing]
        end
        let l32 = Lattice(BeamLine("OV32", QuadrupoleSpec(; name="Q32", numeric_type=Float32, L=0.2, kn=(0.0f0, 0.5f0)),
                                   DriftSpec(; name="D32", numeric_type=Float32, L=0.5)); eltype=Float32),
            d = apply_overlay(Machine(l32), parse_overlay(hdr * "[[overrides]]\npath = \"OV32/Q32\"\nset = { kn = [0.0, 0.1] }\n"))
            v = getfield(line_entries(d[:OV32].line)[1], :overrides)[:kn]
            @test v === (0.0f0, 0.1f0)
            @test v === getfield(line_entries(parse_machine(machine_toml(d))[:OV32].line)[1], :overrides)[:kn]
        end
        # The refusal of a selector whose placements would decode one value differently: a guard for a kind
        # yet to come (pinned just below: no two registered kinds do, and the lattice's eltype tripwire
        # keeps one precision per lattice), driven with two placements given two readings.
        let rows = [r for r in placement_table(lat.line; leaves=false) if r.path in ("OVA/QF", "OVA/QD")],
            e = (lattice=nothing, by=:kind, selector=ElementSpec{:quadrupole}, set=Dict{String,Any}("kn" => [0.0, 0.3]))
            r = msg(() -> Octopus._overlay_refuse_mixed_decoding("case", "overrides[1]", e, rows[1],
                        Dict{Symbol,Any}(:kn => (0.0, 0.3)), rows[2], Dict{Symbol,Any}(:kn => (0.0f0, 0.3f0))))
            @test occursin("machine overlay \"case\": at overrides[1]: the kind selector \"quadrupole\" matches placements whose kinds or precisions decode `kn` differently", r) &&
                  occursin("OVA/QF (a quadrupole) reads kn = (0.0, 0.3), OVA/QD (a quadrupole) reads kn = (0.0f0, 0.3f0)", r) &&
                  occursin("give one entry per kind (kind = \"<kind>\") or per placement (path = \"...\")", r)
        end
        # The pin, derived from the registry: every pair of registered kinds, every key both declare, a set of
        # TOML values; where both kinds accept a value, they decode it to the same value of the same type.
        let samples = Any[[0.0, 1.0], 1.0, 1, "x", true, [1, 2], [[1.0, 0.0], [0.0, 1.0]]],
            ctx = Octopus._TomlContext(Float64, nothing, ["pin"]), metas = collect(Octopus.ELEMENT_META_BY_KIND),
            dec(meta, key, raw) = try; Octopus._toml_decode_value(raw, Octopus._toml_element_hint(meta, key), ctx); catch; :refused; end
            divergent, compared = Any[], 0
            for (ka, ma) in metas, (kb, mb) in metas
                string(ka) < string(kb) || continue
                for key in intersect(Set(Octopus._toml_declared_keys(ma)), Set(Octopus._toml_declared_keys(mb))), raw in samples
                    a, b = dec(ma, key, raw), dec(mb, key, raw)
                    (a === :refused || b === :refused) && continue
                    compared += 1
                    Octopus._overlay_same_value(a, b) || push!(divergent, (ka, kb, key, raw, a, b))
                end
            end
            @test compared > 1000 && isempty(divergent)
            isempty(divergent) || @info "kinds decoding one value differently" divergent
        end
        # One value rule for a placement override, through the parser: the snapshot reader's member overrides
        # and the overlay's entries both call `_toml_decode_member_override`, and the overlay's file holds no
        # copy of the rule (no direct `_toml_decode_value` or `_toml_element_hint` call).
        let sites(names) = _src_expr_sites(ex -> ex.head === :call && _callee_name(ex.args[1]) in names, _src_jl_files()),
            routes = Set((x.file, x.func) for x in sites((:_toml_decode_member_override,)))
            @test ("src/lattice/toml.jl", :_toml_decode_line) in routes && ("src/lattice/overlay.jl", :_overlay_derive) in routes
            @test isempty([(x.file, x.line) for x in sites((:_toml_decode_value, :_toml_element_hint)) if x.file == "src/lattice/overlay.jl"])
        end
        # A Lattice holds no saved data: refused by name, the remedy built and run.
        let r = msg(() -> apply_overlay(lat, ov))
            @test occursin("apply_overlay(Lattice(\"OVA\")): a Lattice holds no saved data", r) &&
                  occursin("apply_overlay(Machine(lattice), overlay)", r)
            @test knobs_now()[Symbol("ovl_a.trim")] == original[Symbol("ovl_a.trim")]
            @test apply_overlay(Machine(lat), ov)[:OVA] == derived[:OVA]
        end
        restore!()
        # A two-lattice machine: `lattice` is required; given, the other lattice is the same object.
        @knob ovl_b.k1 = 0.5
        lat_b = Lattice(BeamLine("OVB", QuadrupoleSpec(; name="QB", L=0.3, k1=@knob_expr(ovl_b.k1)), D); knob_root=:ovl_b)
        two = Machine("OV2"; lattices=(lat, lat_b))
        let r = msg(() -> apply_overlay(two, parse_overlay(hdr * "[[overrides]]\npath = \"OVB/QB\"\nset = { L = 0.4 }\n")))
            @test occursin("at overrides[1]: the machine \"OV2\" holds 2 lattices (\"OVA\", \"OVB\"), so an override entry names the one it writes: lattice = \"OVA\"", r)
        end
        let d = apply_overlay(two, parse_overlay(hdr * "[knobs]\n\"ovl_b.k1\" = 0.6\n[[overrides]]\nlattice = \"OVB\"\npath = \"OVB/QB\"\nset = { L = 0.4 }\n"))
            @test d[:OVA] === lat && d[:OVB] != lat_b && getfield(line_entries(d[:OVB].line)[1], :overrides)[:L] === 0.4
            @test knob_value("ovl_b.k1") == 0.6 && keys(d) == ("OVA", "OVB")
        end
        set_knob!("ovl_b.k1", 0.5)
    finally
        restore!()
    end
    @test knobs_now()[Symbol("ovl_a.trim")] == 0.02 && knob_value("ovl_a.n") === 4
end

@testset "Machine overlays: data[:overlays] is reserved, round-trips, is carried by with_overrides and appended by a second overlay; machine_diff lists the overlay's changes" begin
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    @knob ovl_c.trim = 0.02
    @knob ovl_c.k1 = 1.1
    QF = QuadrupoleSpec(; name="QF", L=0.35, k1=@knob_expr(ovl_c.k1), nst=4, integrator_order=4)
    D  = DriftSpec(; name="D", L=0.6)
    lat = Lattice(BeamLine("OVC", QF, D, QF, D); knob_root=:ovl_c)
    m = Machine(lat; data=Dict(:note => "base"))
    t1 = "overlay = 1\nname = \"first\"\ndescription = \"one\"\n[knobs]\n\"ovl_c.trim\" = 0.04\n[[overrides]]\npath = \"OVC/QF[2]\"\nset = { kn = [0.0, 1.3] }\n"
    t2 = "overlay = 1\nname = \"second\"\nmachine = \"OVC\"\n[[overrides]]\npath = \"OVC/D\"\nset = { L = 0.55 }\n"
    try
        mktempdir() do dir
            base_path = write_machine(joinpath(dir, "base.toml"), m)          # the knob values before the overlay
            d1 = apply_overlay(m, parse_overlay(t1; source="first.toml"))
            d2 = apply_overlay(d1, parse_overlay(t2; source="second.toml"))
            # A second overlay appends; the other saved data is kept.
            @test [r.name for r in d2.data[:overlays]] == ["first", "second"] && d2.data[:note] == "base"
            @test d2.data[:overlays][1] == only(d1.data[:overlays]) && d2.data[:overlays][2].machine == "OVC" &&
                  d2.data[:overlays][1].description == "one" && d2.data[:overlays][2].description === nothing
            # The record round-trips through every snapshot route, equal.
            @test parse_machine(machine_toml(d2)) == d2 && isequal(parse_machine(machine_toml(d2)).data[:overlays], d2.data[:overlays])
            p = write_machine(joinpath(dir, "d2.toml"), d2)
            @test read_machine(p) == d2 && read_machine(p).data[:overlays][2].text == t2
            # with_overrides carries it (it passes the machine's data).
            w = with_overrides(d2, :OVC, "OVC/D[2]" => (L=0.5,))
            @test isequal(w.data[:overlays], d2.data[:overlays])
            # machine_diff, in memory: exactly the overlay's overrides and the record (both sides read the
            # process's knob table, so the knob values do not differ); from the base's file: the knob too.
            changes = machine_diff(m, d1)
            paths = [c.path for c in changes]
            @test all(c -> c.change === :added, changes)
            @test filter(p -> !startswith(p, "data.overlays."), paths) ==
                  ["lattices.OVC.lines.OVC.members[3].overrides.kn[1]", "lattices.OVC.lines.OVC.members[3].overrides.kn[2]"]
            @test count(p -> startswith(p, "data.overlays."), paths) > 0 && !any(p -> startswith(p, "knobs."), paths)
            @test any(c -> c.path == "data.overlays.values[1].values[1]" && c.after == "first", changes)
            fchanges = machine_diff(base_path, d1)
            @test only(filter(c -> startswith(c.path, "knobs."), fchanges)) ==
                  (path="knobs.ovl_c.trim", change=:changed, before=0.02, after=0.04)
            @test Set(c.path for c in fchanges if !startswith(c.path, "knobs.")) == Set(paths)
        end
        # The reserved key refused by name in any other shape, on the constructor (so on every route).
        good = only(apply_overlay(m, parse_overlay(t1; source="first.toml")).data[:overlays])
        shape = "Machine data key :overlays is reserved to the overlays applied (apply_overlay)"
        for (bad, why) in ((5, "got a value of type Int64"),
                           ("text", "got a value of type String"),
                           (Any[], "got an empty vector"),
                           (Any[(name="x",)], "entry 1 is a named tuple with the fields (:name,)"),
                           (Any[good, 3], "entry 2 is a Int64"),
                           (Any[merge(good, (sha256=repeat("0", 64),))], "entry 1's `sha256`"),
                           (Any[merge(good, (name=:first,))], "entry 1's `name` is a Symbol, not a string"),
                           (Any[merge(good, (machine=3,))], "entry 1's `machine` is a Int64, not a string or nothing"),
                           (Any[merge(good, (name="other",))], "entry 1's name, machine and description"),
                           (Any[merge(good, (text="overlay = 2\n", sha256=bytes2hex(Octopus.SHA.sha256("overlay = 2\n"))))],
                            "entry 1's text is not an overlay"))
            for key in (:overlays, "overlays")
                r = msg(() -> Machine(lat; data=Dict(key => bad)))
                ok = occursin(shape, r) && occursin(why, r)
                ok || @info "reserved key" bad r
                @test ok
            end
        end
        # A concretely typed vector of good records is accepted, stored as the codec's Vector{Any}, written.
        let mm = Machine(lat; data=Dict(:overlays => [good]))
            @test mm.data[:overlays] isa Vector{Any} && mm.data[:overlays] == Any[good]
            @test parse_machine(machine_toml(mm)) == mm
        end
        # A snapshot whose record was edited is refused by the reader (the record's check runs there too).
        let txt = machine_toml(apply_overlay(m, parse_overlay(t1; source="first.toml")))
            @test occursin("description = \\\"one\\\"", txt)
            r = msg(() -> parse_machine(replace(txt, "description = \\\"one\\\"" => "description = \\\"two\\\"")))
            @test occursin(shape, r) && occursin("is not the digest of its text", r)
        end
    finally
        set_knob!("ovl_c.trim", 0.02)
    end
    @test knob_value("ovl_c.trim") == 0.02
end

@testset "Machine overlays: a run on an overlaid machine records the overlay in its artifact and tracks as the hand-built twin bit for bit" begin
    @knob ovl_t.k1 = 1.2
    @knob ovl_s.k1 = 0.4
    coords(r) = [collect(getproperty(r, f)) for f in (:x, :px, :y, :py, :z, :pz)]
    rep() = Phase6DRep([1.0e-4, -2.0e-4, 3.0e-4], [0.0, 1.0e-5, -1.0e-5], [1.0e-4, 0.0, -1.0e-4],
                       [0.0, 0.0, 2.0e-6], [0.0, 1.0e-3, -1.0e-3], [0.0, 1.0e-4, 0.0])
    cpu = CPUThreadsExecutionPolicy(threads=1)
    QF = QuadrupoleSpec(; name="QF", L=0.35, k1=@knob_expr(ovl_t.k1), nst=4, integrator_order=4)
    QD = QuadrupoleSpec(; name="QD", L=0.25, kn=(0.0, -1.1), nst=4, integrator_order=4)
    D  = DriftSpec(; name="D", L=0.6)
    lat = Lattice(BeamLine("OVT", QF, D, QD, D); knob_root=:ovl_t)
    m = Machine(lat)
    text = "overlay = 1\nname = \"ovl_run\"\nmachine = \"OVT\"\n[knobs]\n\"ovl_t.k1\" = 1.35\n" *
           "[[overrides]]\npath = \"OVT/QD\"\nset = { kn = [0.0, -1.25] }\n"
    try
        # The base run, for anti-vacuity.
        r0 = rep()
        execute!(TrackingTask(lat; policy=cpu), r0; turns=3)
        # (1) TrackingTask with the machine as provenance: the record, the knob value and the override in the
        #     artifact's machine; the tracked coordinates equal the hand-built twin's bit for bit.
        derived = apply_overlay(m, parse_overlay(text; source="ovl_run.toml"))
        art = RunArtifact(; storage=:memory)
        r1 = rep()
        execute!(TrackingTask(derived[:OVT]; machine=derived, policy=cpu, artifact=art), r1; turns=3)
        out = TaskOutput(art)
        rm = read_machine(out)
        @test rm == derived && only(rm.data[:overlays]).name == "ovl_run" && only(rm.data[:overlays]).text == text
        @test occursin("k1 = 1.35", read(out, :machine)) && occursin("overrides = { kn = [0.0, -1.25] }", read(out, :machine))
        # A task given only the lattice records the values and the overrides, not the overlay.
        art_l = RunArtifact(; storage=:memory)
        r1l = rep()
        execute!(TrackingTask(derived[:OVT]; policy=cpu, artifact=art_l), r1l; turns=3)
        let rl = read_machine(TaskOutput(art_l)), txt = read(TaskOutput(art_l), :machine)
            @test !haskey(rl.data, :overlays) && rl[:OVT] == derived[:OVT]
            @test occursin("k1 = 1.35", txt) && occursin("overrides = { kn = [0.0, -1.25] }", txt) && !occursin("ovl_run", txt)
        end
        @test coords(r1l) == coords(r1)
        # The hand-built twin: the knob back, then with_overrides and set_knob! by hand.
        set_knob!("ovl_t.k1", 1.2)
        twin = with_overrides(lat, "OVT/QD" => (kn=(0.0, -1.25),))
        set_knob!("ovl_t.k1", 1.35)
        r2 = rep()
        execute!(TrackingTask(twin; policy=cpu), r2; turns=3)
        @test coords(r2) == coords(r1) && coords(r1) != coords(r0)
        set_knob!("ovl_t.k1", 1.2)

        # (2) StrongStrongTask on two lattices of one machine: the knob of one, an override on the other.
        ip = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver())
        L6(b, t) = Linear6DSpec{Float64}(; beta1=b, beta2=b, alpha1=(0.0, 0.0, 0.0), alpha2=(0.0, 0.0, 0.0), dmu=2pi .* t)
        QS = QuadrupoleSpec(; name="QS", L=0.1, k1=@knob_expr(ovl_s.k1), nst=2, integrator_order=2)
        QH = QuadrupoleSpec(; name="QH", L=0.1, kn=(0.0, 0.2), nst=2, integrator_order=2)
        l1 = Lattice(BeamLine("OVS1", ip, QS, L6((0.55, 0.056, 12.7), (0.08, 0.14, -0.069))); knob_root=:ovl_s)
        l2 = Lattice(BeamLine("OVS2", ip, QH, L6((0.8, 0.072, 90.9), (0.228, 0.210, -0.01))))
        ms = Machine("OVS"; lattices=(l1, l2))
        stext = "overlay = 1\nname = \"ovl_ss\"\n[knobs]\n\"ovl_s.k1\" = 0.45\n" *
                "[[overrides]]\nlattice = \"OVS2\"\npath = \"OVS2/QH\"\nset = { kn = [0.0, 0.25] }\n"
        mkb(rng_id, charge, mc2, E0, beta) = begin
            set_global_rng!(seed=20261209, method=:philox)
            Beam(100, CPUThreadsExecutionPolicy(), Float64; beta=beta, alpha=(0.0, 0.0, 0.0),
                 emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ beta, cutoff=5.0, rng_id=rng_id,
                 charge=charge, mc2=mc2, E0=E0, npart=1.0e10)
        end
        beams() = (mkb(0x4f560001, -1.0, EMASS_EV, 10.0e9, (0.55, 0.056, 12.7)),
                   mkb(0x4f560002, 1.0, PMASS_EV, 275.0e9, (0.8, 0.072, 90.9)))
        b10, b20 = beams()
        execute!(StrongStrongTask(l1, l2; machine=ms, policy=CPUThreadsExecutionPolicy()), b10, b20; turns=2)
        sd = apply_overlay(ms, parse_overlay(stext; source="ovl_ss.toml"))
        @test sd[:OVS1] === l1 && sd[:OVS2] != l2
        sart = RunArtifact(; storage=:memory)
        b1, b2 = beams()
        execute!(StrongStrongTask(sd[:OVS1], sd[:OVS2]; machine=sd, policy=CPUThreadsExecutionPolicy(), artifact=sart), b1, b2; turns=2)
        let srm = read_machine(TaskOutput(sart))
            @test srm == sd && only(srm.data[:overlays]).name == "ovl_ss" && only(srm.data[:overlays]).source == "ovl_ss.toml"
            @test occursin("k1 = 0.45", read(TaskOutput(sart), :machine))
        end
        set_knob!("ovl_s.k1", 0.4)
        stwin = with_overrides(ms, :OVS2, "OVS2/QH" => (kn=(0.0, 0.25),))
        set_knob!("ovl_s.k1", 0.45)
        t1, t2 = beams()
        execute!(StrongStrongTask(stwin[:OVS1], stwin[:OVS2]; machine=stwin, policy=CPUThreadsExecutionPolicy()), t1, t2; turns=2)
        @test coords(t1.rep) == coords(b1.rep) && coords(t2.rep) == coords(b2.rep)
        @test coords(b1.rep) != coords(b10.rep) && coords(b2.rep) != coords(b20.rep)
    finally
        set_knob!("ovl_t.k1", 1.2)
        set_knob!("ovl_s.k1", 0.4)
    end
    @test knob_value("ovl_t.k1") == 1.2 && knob_value("ovl_s.k1") == 0.4
end

@testset "with_overrides and apply_overlay claim an rng_id override's stream only once the variant stands (plan step 9 part (c), the overlay route's neighbour audit)" begin
    # Until plan step 9 part (c) the derived route claimed an `rng_id` override's counter-RNG stream as it
    # copied the placement, before the `Lattice` tripwire ran: a variant refused for an override's knob
    # expression outside the declared roots left its stream claimed (a refusal after a mutation of the
    # process-global id registry). The overlay route builds every lattice's variant first.
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    @knob ovl_r_in.k = 1.0
    @knob ovl_r_out.k = 2.0
    held(id) = Octopus._rng_id_held_by(id, :lumped_radiation)
    mkrad() = ElementSpec{:lumped_radiation}(copy(getfield(element_meta(:lumped_radiation).example, :params)))
    lat = Lattice(BeamLine("OVR", mkrad(), DriftSpec(; name="D", L=1.0)); knob_root=:ovl_r_in)
    p = entry_path(line_entries(lat.line)[1])
    id1, id2, id3 = 0x4f56_7a01, 0x4f56_7a02, 0x4f56_7a03
    @test !held(id1) && !held(id2) && !held(id3)
    # (1) The lattice form and the machine form: refused by the knob-root tripwire, the id is not claimed.
    let r = msg(() -> with_overrides(lat, p => (rng_id=id1, x_offset=@knob_expr(ovl_r_out.k * 1.0e-6))))
        @test occursin("lies outside the declared knob root(s) ovl_r_in", r) && !held(id1)
    end
    let r = msg(() -> with_overrides(Machine(lat), :OVR, p => (rng_id=id1, x_offset=@knob_expr(ovl_r_out.k * 1.0e-6))))
        @test occursin("lies outside the declared knob root(s) ovl_r_in", r) && !held(id1)
    end
    # (2) An overlay over two lattices: the first lattice's entry claims, the second's is refused by the
    #     tripwire; nothing is claimed and the knob table does not move.
    lat2 = Lattice(BeamLine("OVR2", mkrad(), DriftSpec(; name="D", L=1.0)); knob_root=:ovl_r_in)
    two = Machine("OVR12"; lattices=(lat, lat2), knob_root=:ovl_r_in)
    text = "overlay = 1\nname = \"rng\"\n[knobs]\n\"ovl_r_in.k\" = 1.5\n" *
           "[[overrides]]\nlattice = \"OVR\"\npath = \"$(p)\"\nset = { rng_id = $(Int(id2)) }\n" *
           "[[overrides]]\nlattice = \"OVR2\"\npath = \"$(entry_path(line_entries(lat2.line)[1]))\"\nset = { x_offset = { expr = \"ovl_r_out.k * 1.0e-6\" } }\n"
    epoch = knob_epoch()
    let r = msg(() -> apply_overlay(two, parse_overlay(text; source="rng.toml")))
        @test occursin("machine overlay \"rng.toml\": at overrides[2] (lattice \"OVR2\")", r) &&
              occursin("lies outside the declared knob root(s) ovl_r_in", r)
        @test !held(id2) && knob_value("ovl_r_in.k") == 1.0 && knob_epoch() == epoch
    end
    # (3) Anti-vacuity: an accepted variant claims its stream, on both routes.
    v = with_overrides(lat, p => (rng_id=id1,))
    @test held(id1) && getfield(line_entries(v.line)[1], :overrides)[:rng_id] == id1
    try
        d = apply_overlay(two, parse_overlay(replace(text, r"\[\[overrides\]\]\nlattice = \"OVR2\".*"s => ""); source="rng.toml"))
        @test held(id2) && knob_value("ovl_r_in.k") == 1.5 && d[:OVR2] === lat2
    finally
        set_knob!("ovl_r_in.k", 1.0)
    end
    @test knob_value("ovl_r_in.k") == 1.0 && !held(id3)
end

@testset "Turn values: live knob arithmetic, programs, nominal values and source sharing" begin
    reset_knobs!()
    try
        voltage = @knob tv_src.V = 2.0
        values = Float32[0.25, 0.5, 1]
        v = TurnValue(values; name="series")
        values[1] = 0 # the plan owns its copy
        live = voltage * (1 + v)
        frozen = knobs.tv_src.V * (1 + v)
        @test live == @knob_expr(tv_src.V * (1 + $v))
        @test @knob_expr($v + $(1//2)) == v + 0.5
        @test_throws ArgumentError @knob_expr($v + $(1//3))
        @test_throws ArgumentError @knob_expr(rand($v))
        @test_throws ArgumentError @knob_expr(sin($v, 1))
        @test_throws ArgumentError @knob_expr(tv_src.missing + $v)
        @test_throws ArgumentError knob_value(live)
        @test_throws ArgumentError Float64(v)
        @test_throws ArgumentError Int(v)
        @test_throws ArgumentError convert(Float64, live)
        @test_throws ArgumentError Float32[v]
        @test_throws ArgumentError KnobRef(:tv_missing) + 1
        @test_throws ArgumentError @knob_expr($(KnobCall(:rand, AbstractKnobExpression[])))
        @test_throws ArgumentError turn_value(live, -1)
        @test_throws ArgumentError turn_value(live, 3)
        @test turn_value(live, 0) === 2.5
        @test Octopus._turn_nominal(live) === 2.0
        set_knob!(voltage, 4)
        @test turn_value(live, 1) === 6.0
        @test turn_value(frozen, 1) === 3.0
        @test turn_value(knob_derivative(live, voltage), 1) === 1.5
        @test knob_dependencies(live; turn_sources=true) ==
              (knobs=[voltage.path], sources=[v])
        @test deepcopy(v) === v
        @test knob_value(voltage * 2) === 8.0
        @test knob_expression(string(2 / voltage)) == 2 / voltage
        @test @knob_expr(TURN) === TURN
        @test turn_value(sqrt(TURN - 1), 2) === 1.0
        @test_throws DomainError Octopus._turn_nominal(sqrt(TURN - 1))
        @test_throws ArgumentError @knob_expr(9007199254740993 + TURN)
        @test turn_value(sin(TURN) + 1, 2) === sin(2.0) + 1
        @test TURN^-3 == @knob_expr(TURN^-3)
        @test turn_value(TURN^-3, 3) === turn_value(@knob_expr(TURN^-3), 3)
        power = @knob tv_src.base = 3.0
        @test power^-3 == @knob_expr(tv_src.base^-3)
        @test knob_value(power^-3) === knob_value(@knob_expr(tv_src.base^-3))
        @test_throws ArgumentError @knob(TURN = 3)

        p = [1, 5, 8]
        energy = @knob tv_src.E = TurnProgram(p; start_turn=2)
        derived = @knob tv_src.copy = tv_src.E * tv_src.V
        @test knobs.tv_src.E == energy
        @test knobs.tv_src.copy == derived
        @test knobs.tv_src.V === 4.0
        @test_throws ArgumentError knob_value(derived)
        @test_throws ArgumentError set_knob!(energy, 3)
        @test occursin("TurnProgram", sprint(io -> knob_report(io=io)))
        @test [turn_value(energy, i) for i in 0:6] == [1, 1, 1, 5, 8, 8, 8]
        @test turn_value(derived.path, 3) === 20.0
        @test Octopus._turn_nominal(derived) === 4.0
        @test length(knob_dependencies(derived; transitive=true, turn_sources=true).sources) == 1
        @test_throws ArgumentError TurnProgram(p; hold=:zeros)
        @test_throws ArgumentError TurnProgram(p; start_turn=-1)
        @test_throws ArgumentError TurnProgram(p; start_turn=true)
        @test_throws ArgumentError TurnProgram(Float64[])
        @test_throws ArgumentError TurnValue([NaN]; name="bad")
        mixed = Union{Float32,Float64}[1.0f0, 2.0]
        @test_throws ArgumentError TurnValue(mixed; name="mixed")
        @test_throws ArgumentError TurnProgram(mixed)
        @test_throws ArgumentError TurnValue([0.1]; name="")
        @test_throws ArgumentError TurnValue(identity; nominal=0)
        @test_throws ArgumentError TurnValue(identity; name="missing_nominal")
        @test_throws ArgumentError turn_value(TurnValue(i -> Inf; name="inf", nominal=0), 1)
        broken = TurnValue(i -> error("bad input"); name="wave", nominal=0)
        message = try turn_value(broken, 513); "" catch e; sprint(showerror, e) end
        @test all(s -> occursin(s, message), ("wave", "513", "bad input"))
        @test_throws ArgumentError turn_value(TurnValue(i -> (1, 2); name="shape", nominal=1), 0)

        # Instrument the call count, including a spec's deepcopy and an independent source.
        calls = Ref(0)
        f = i -> (calls[] += 1; (i + 1, 2i))
        a = TurnValue(f; name="joint", nominal=(1, 0))
        b = TurnValue(f; name="joint", nominal=(1, 0))
        row = Octopus._TurnRow()
        col = Octopus._turn_field!(row, a[1] * 3 + deepcopy(a)[2])
        extra = Octopus._turn_field!(row, b[2] - a[2])
        @test calls[] == 0
        @test Octopus._turn_read(col) === 3.0
        @test_throws ArgumentError Octopus._turn_field!(row, a)
        @test_throws ArgumentError a[3]
        Octopus._fill_turn_row!(row, 4)
        @test calls[] == 2
        @test Octopus._turn_read(col) === 23.0
        @test Octopus._turn_read(extra) === 0.0
        Octopus._reset_turn_row!(row)
        @test Octopus._turn_read(col) === 3.0
        @test calls[] == 2
        m = TurnValue([1.0 2.0; 3.0 4.0]; name="paired")
        @test turn_value(m, 1) === (3.0, 4.0)
        @test_throws ArgumentError m * 2
        @test_throws ArgumentError @knob(tv_src.bad = 1 + TurnValue([1.0 2.0]; name="multi"))
        @test_throws ArgumentError @knob_expr(1 + $m)
        @test !(Symbol("tv_src.bad") in list_knobs())
        raw = KnobCall(:+, AbstractKnobExpression[m, KnobConst(1.0)])
        @test_throws ArgumentError Octopus._toml_expression(raw, Octopus._TomlContext())
        @test_throws ArgumentError Octopus._toml_expression(
            KnobCall(:rand, AbstractKnobExpression[]), Octopus._TomlContext())
        @test turn_value(m[1] + m[2], 1) === 7.0
        @test @knob_expr($m[1] + $m[2]) == m[1] + m[2]
        @test @knob_expr(TurnProgram(p; start_turn=2) + 1) == TurnProgram(p; start_turn=2) + 1
        @test turn_value(@knob_expr(TurnValue(identity; name="n", nominal=0) + 1), 1) === 2.0
        Octopus._turn_field!(row, m[1])
        Octopus._check_turn_window(row, 1, 1)
        @test_throws ArgumentError Octopus._check_turn_window(row, 1, 2)
        for source in (TurnProgram([1.0, 2.0]), TurnValue([1.0, 2.0]; name="warm"))
            warm = Octopus._TurnRow()
            Octopus._turn_field!(warm, source)
            Octopus._check_turn_window(warm, 0, 1)
            source.source.values[2] = 3.0
            @test_throws ArgumentError Octopus._check_turn_window(warm, 1, 1)
        end
    finally
        reset_knobs!()
    end
end

@testset "Turn values: arithmetic and tape reproduce the operator whitelist" begin
    x = TurnValue([0.75, 0.875]; name="x", nominal=0.5)
    @test turn_value(@knob_expr(1e16 + (-1e16 + $x)), 0) === 0.0
    @test turn_value(@knob_expr(1e16 + -1e16 + $x), 0) === 0.75
    @test turn_value(@knob_expr(1e300 * 1e300 * 1e-300 * $x), 0) === Inf
    for (op, (f, arities)) in Octopus._KNOB_OPERATORS, n in arities
        args = ntuple(i -> i == 1 ? x : i / 128, n)
        node = Octopus._knob_arith(op, args...)
        @test turn_value(node, 0) === f(0.75, Base.tail(args)...)
        if n <= 2
            @test f(args...) == node
            n == 2 && @test f(0.25, x) == Octopus._knob_arith(op, 0.25, x)
        end
    end
end

@testset "Turn values: machine snapshots store data and refuse named functions" begin
    reset_knobs!()
    try
        p = [1e6, 2e6]
        @knob tv_snap.E = TurnProgram(p)
        e = @knob_expr(tv_snap.E)
        shift = TurnValue(Float32[1 2; 3 4]; name="signal", nominal=(0.5, 0.75))
        spec = ThinRFCavitySpec(name="C", frequency=4e8, phase=shift[2] + 3TURN, voltage=e)
        machine = Machine(Lattice(BeamLine("R", spec); knob_root=:tv_snap))
        tables = Dict{String,Any}()
        text = machine_toml(machine, tables)
        @test length(tables) == 2
        @test machine_toml(parse_machine(text; tables)) == text
        @test_throws ArgumentError parse_machine(text)
        @test_throws ArgumentError parse_machine(replace(text, "column = 2" => "column = 3"); tables)
        @test_throws ArgumentError parse_machine(replace(text, "op = \"+\"" => "op = \"rand\""); tables)
        reset_knobs!()
        restored = parse_machine(text; tables)
        @test machine_toml(restored) == text
        @test turn_value(e, 1) === 2e6
        @test turn_value(first(line_entries(restored[:R].line)).phase, 1) === 7.0
        @test occursin("TurnProgram", sprint(io -> knob_report(restored[:R]; io)))
        mktempdir() do dir
            path = joinpath(dir, "turn.toml")
            write_machine(path, restored)
            reset_knobs!()
            @test read_machine(path) == restored
        end
        f = TurnValue(identity; name="waveform", nominal=1)
        @knob tv_snap.F = $f
        problem = try machine_toml(restored); "" catch err; sprint(showerror, err) end
        @test occursin("waveform", problem) && occursin("table", problem)
    finally
        reset_knobs!()
    end
end

@testset "Turn values: dynamic expressions reject differentiable inputs" begin
    reset_knobs!()
    try
        d = ForwardDiff.Dual(2.0, 1.0)
        D = typeof(d)
        ref = @knob tv_ad.input::D
        set_knob!(ref, d)
        @test knob_value(ref) === d
        @test Octopus._turn_field!(Octopus._TurnRow(), ref) === d
        err = try turn_value(ref + TURN, 1); "" catch e; sprint(showerror, e) end
        @test occursin("dual", err) && occursin("tv_ad.input", err)
        @test_throws ArgumentError d + TURN
    finally
        reset_knobs!()
    end
end

@testset "Turn values: snapshot preserves derived Gaussian inputs and the PTC typed route" begin
    for T in (Float32, Float64)
        width = TurnValue(Float32[0.001, 0.002]; name="sx", nominal=0.001)
        gamma = TurnProgram([3.7, 3.8]; name="strength route")
        optics = LinearOptics(beta=(1.0, 2.0, 1.0))
        g = GaussianStrongBeamSpec{T}(; name="G", kbb=1.0e-6, ns=3, sigz=0.1,
                                       optics, sigma=(width, Float32(0.002)))
        c = RFCavitySpec{T}(; name="RF", L=0.8, frequency=197e6, strength=0.003,
                              phase=0.21, gamma0=gamma, nst=2)
        line = Lattice(BeamLine("PROGRAM", g, c); eltype=T)
        tables = Dict{String,Any}()
        text = machine_toml(Machine(line), tables)
        back = parse_machine(text; tables)[:PROGRAM]
        @test back == line
        @test machine_toml(Machine(back)) == text
        bg, bc = line_entries(back)
        inputs = getparam(bg.spec, :_turn_inputs)
        @test inputs.optics == optics
        @test turn_value(inputs.sigma[1], 1) === Float64(0.002f0)
        @test inputs.sigma[2] === Float32(0.002)
        @test Octopus._ptc_turn_narrows_gamma(bc.spec)
        @test getparam(bc.spec, :_turn_inputs).gamma0 === getparam(bc.spec, :gamma0)
    end
end

@testset "Turn values: snapshot projections preserve sharing independently of stored data" begin
    reset_knobs!()
    try
        vals = Float32[0.1 0.2; 0.3 0.4]
        a = TurnValue(vals; name="t")
        b = TurnValue(vals; name="t")
        ref = @knob tv_alias.column = $(a[1])
        spec = ThinCrabCavitySpec(394e6; strengthX=(a[1], a[2], b[1], b[2]), phase=(ref, 0, 0, 0))
        tables = Dict{String,Any}()
        text = machine_toml(Machine(Lattice(BeamLine("R", spec); knob_root=:tv_alias)), tables)
        for clean in (false,true)
            clean && reset_knobs!()
            loaded = parse_machine(text; tables)
            x, y, p, q = only(line_entries(loaded[:R])).strengthX
            @test x.source === y.source
            @test p.source === q.source
            @test x.source !== p.source
            @test only(knob_dependencies(ref; turn_sources=true).sources).source === x.source
            @test machine_toml(loaded) == text
        end
        @test length(tables) == 1
        @test_throws ArgumentError parse_machine(replace(text, "source_id = 1" => "source_id = 0"); tables)
        mktempdir() do dir
            path = joinpath(dir, "sources.toml")
            machine = parse_machine(text; tables)
            write_machine(path, machine; split=:section)
            reset_knobs!()
            restored = read_machine(path)
            x, y, p, q = only(line_entries(restored[:R])).strengthX
            @test x.source === y.source && p.source === q.source && x.source !== p.source
            @test only(knob_dependencies(ref; turn_sources=true).sources).source === x.source
        end
    finally
        reset_knobs!()
    end
end

@testset "Turn values: Gaussian construction overrides survive the machine snapshot" begin
    for T in (Float32, Float64)
        width = TurnValue([0.001, 0.002]; name="width", nominal=0.001)
        original = GaussianStrongBeamSpec{T}(; name="G", kbb=1.0e-6, ns=3, sigz=0.1,
                                              beta=(1.0, 2.0), sigma=(width, 0.002))
        replacement = GaussianStrongBeamSpec{T}(; kbb=1.0e-6, ns=3, sigz=0.1,
                                                 beta=(1.0, 2.0), sigma=(0.003, 0.002)).thin
        a = deepcopy(original)
        a.thin = replacement
        b = deepcopy(original)
        set_param!(b, :thin, replacement)
        c = GaussianStrongBeamSpec(original; thin=replacement, name="class")
        for spec in (a, b, c)
            line = Lattice(BeamLine("R", spec); eltype=T)
            tables = Dict{String,Any}()
            text = machine_toml(Machine(line), tables)
            @test occursin("_turn_overrides", text)
            back = parse_machine(text; tables)[:R]
            @test back == line
            loaded = only(line_entries(back)).spec
            @test getparam(loaded, :_turn_overrides) == (:thin,)
            @test Octopus._gaussian_turn_inputs(loaded) === nothing
            @test !Octopus._has_turn_value(loaded)
            @test Octopus._has_turn_value(original)
            @test machine_toml(Machine(back)) == text
            for bad in ("[]", "[\"bogus\"]", "[\"ns\"]", "[\"thin\", \"thin\"]", "[true]")
                corrupt = replace(text, "_turn_overrides = [\"thin\"]" => "_turn_overrides = " * bad)
                @test corrupt != text
                @test_throws ArgumentError parse_machine(corrupt; tables)
            end
            getfield(loaded, :params)[:_turn_overrides] = (:ns,)
            @test_throws ArgumentError machine_toml(Machine(back))
        end
    end
end

@testset "Turn noise and delayed columns preserve source identity through snapshots" begin
    reset_knobs!()
    try
        id = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
        a = WhiteNoise(1e-5; rng_id=id, lane=17, name="rf")
        b = WhiteNoise(1e-5; rng_id=id, lane=17, name="rf")
        @test a == b && a !== b
        n = @knob tv_noise.draw = $a
        joint = CorrelatedNoise([1.0 0.6; 0.6 1.5]; rng_id=id, lanes=(3,4))
        delayed = delay(joint, 2)
        crab = ThinCrabCavitySpec{2}(401e6; name="C", phase=(a,b),
            strengthX=(joint[1], delayed[1]), strengthY=(joint[2], delayed[2]))
        lat = Lattice(BeamLine("R", crab); knob_root=:tv_noise)
        doc = machine_toml(Machine(lat))
        @test occursin("CorrelatedNoise",doc) && occursin("lane = 17",doc)
        @test_throws ArgumentError parse_machine(replace(doc, "lane = 17" => "lane = 0"))
        @test_throws ArgumentError parse_machine(replace(doc, "lane = 17" => "lane = 19"; count=1))
        @test_throws ArgumentError parse_machine(replace(doc, "lanes = [3, 4]" => "lanes = [4, 4]"))
        @test_throws ArgumentError parse_machine(replace(doc, "source = \"delay\"" => "source = \"other\""))
        for fresh in (false,true)
            fresh && reset_knobs!()
            restored = parse_machine(doc)
            @test machine_toml(restored) == doc
            elem = first(line_entries(restored[:R].line))
            left,right = elem.phase
            @test left == right && left.source !== right.source
            @test only(knob_dependencies(n; turn_sources=true).sources).source === left.source
            @test elem.strengthX[1].source === elem.strengthY[1].source
            @test elem.strengthX[2].source === elem.strengthY[2].source
            @test elem.strengthX[2].source.source === elem.strengthX[1].source
            @test turn_value(elem.strengthX[2], 4) === turn_value(joint[1], 2)
        end
        spectral = SpectralNoise(1e-3,(0.1,0.5),:flat; rng_id=id, lane=7, turns=256, name="unportable")
        refused = Machine(Lattice(BeamLine("R", ThinCrabCavitySpec{1}(401e6;phase=(delay(spectral,1),)))))
        err = try machine_toml(refused); "" catch e; sprint(showerror,e) end
        @test all(part -> occursin(part,err), ("SpectralNoise","unportable","spectral_turn_table"))
    finally
        reset_knobs!()
    end
end

@testset "Noise source ids bind bijectively across live knobs and overlays" begin
    O = Octopus
    id = O._unheld_rng_id(O.next_rng_id!()+1_000_000)
    a = @knob_expr(WhiteNoise(0.1; rng_id=$id))
    x = @knob tv2snapshot.a = $a
    y = @knob tv2snapshot.b = $a
    try
        m = Machine(Lattice(BeamLine("R",ThinCrabCavitySpec{2}(401e6;phase=(x,y)));knob_root=:tv2snapshot))
        doc = machine_toml(m)
        @test machine_toml(parse_machine(doc)) == doc
        independent = @knob tv2snapshot.b = WhiteNoise(0.1; rng_id=$id)
        @test length(knob_dependencies(x+independent;transitive=true,turn_sources=true).sources) == 2
        @test_throws "source_id" parse_machine(doc)
    finally
        O._forget_knob!(x)
        O._forget_knob!(y)
    end
    id2 = O._unheld_rng_id(id+1)
    m = Machine(Lattice(BeamLine("R",KickerSpec(name="K"))))
    source = "{source=\"WhiteNoise\",source_id=1,name=\"test\",rng_id=$(Int(id2)),lane=1,sigma=0.1}"
    overlay = "overlay=1\nname=\"test\"\n[[overrides]]\nkind=\"kicker\"\n" *
              "set={hkick={expr=$source},vkick={expr=$source}}\n"
    @test_throws "source_id" apply_overlay(m,parse_overlay(replace(overlay,"sigma=0.1"=>"sigma=0.2";count=1)))
    @test !O._rng_id_held_by(id2,:turn_rule)
    e = only(line_entries(apply_overlay(m,parse_overlay(overlay))[:R]))
    @test e.hkick.source === e.vkick.source && O._rng_id_held_by(id2,:turn_rule)
    id3 = O._unheld_rng_id(id2+1)
    broken = "format=3\n[machine]\nname=\"R\"\nlattices=[\"R\"]\n[knobs.tv2snapshot]\n" *
             "a={expr=$(replace(source,string(id2)=>string(id3)))}\n"
    previous = (list_knobs(),knob_epoch())
    @test_throws "lattices" parse_machine(broken)
    @test (list_knobs(),knob_epoch()) == previous && !O._rng_id_held_by(id3,:turn_rule)
end

@testset "Floor survey refuses compiled geometry and keeps spec placements" begin
    d, tail = DriftSpec(L=2), DriftSpec(L=1)
    plain = survey((d, tail))
    @test getfield.(plain, :s) == [2.0, 3.0]
    @test survey((d, nothing, [tail])) == plain
    @test survey(BeamLine("hooks", d, _CountingTurnAction(), tail)) == plain
    for op in (compile_runtime(d), compile_runtime(SBendSpec(L=2, angle=0.5)),
               compile_runtime(BeamLine("cell", d, tail)))
        placed = BeamLine("outer", BeamLine("inner", op), tail; expand=false)
        for line in (op, (op, tail), (tail, [(op,)]), placed)
            err = try
                survey(line)
                nothing
            catch e
                e
            end
            @test err isa ArgumentError && occursin("survey", err.msg) &&
                  occursin(string(nameof(typeof(op))), err.msg) && occursin("spec", err.msg)
        end
    end
end
