# The rounding reader in Float64 (docs/design/rounding_simplification.md, sections 1, 2, 4.1, 5 and 10; the
# rounding policy, docs/design/rounding_policy.md, as adopted 2026-12-08 with the owner's answers of 2026-12-11):
# every Float64 instance of `_rounding_instances` judged by `_rounding_read` (determinism, G, X with C_A(P), the
# untouched check, the declared classes), the declarations' tripwires, and the reader's own red witnesses. A worker of
# its own beside rounding_float32.jl, so the measurement runs beside the gate's critical path (the note's section 10).
# CUDA active: the CUDA arm runs on every row but the `:cpu` ones; on a host with no GPU (CI) the CPU halves run and the
# CUDA halves skip loudly. Built by the batch's unit U1a; the per-kind class testsets of elements_tracking.jl it
# replaced were removed by unit U1b, which moved unit U2's no-route tripwire and widening testset in here (their
# Float64 halves; the Float32 halves are in rounding_float32.jl).

@testset "The rounding reader judges every Float64 instance of the set: G, X with C_A(P), the untouched check and the declared classes (the rounding simplification batch, unit U1a)" begin
    rounding_suite_judge(Float64)
end

@testset "The declared classes in Float64: each reached inside and outside its guard, its rows open, its witness beyond C_A(P) max(envX, 1) (the rounding simplification batch, unit U1a)" begin
    rounding_suite_declarations(Float64)
end

@testset "A merged declaration bounds each coordinate by the causes that name it and names only the causes of its precision; the declarations' rows read without docs/todo.md skip loudly (the rounding simplification batch's third session, unit F2: RV-13, small observation (7))" begin
    O = Octopus
    # (RV-13) per coordinate: x by the larger of a and b, px by b alone, y by c alone; in Float64, c (a Float32-only
    # cause) bounds nothing and is not named
    da = O.DeclaredClass("a", (:x,), (nothing, 64), (128, nothing), 3, ("A",), "wa")
    db = O.DeclaredClass("b", (:px, :x), (32, nothing), (256, 512), 2, ("B",), "wb")
    dc = O.DeclaredClass("c", (:y,), (nothing, nothing), (nothing, 1024), 3, ("C",), "wc")
    m = O._merge_declared(O._merge_declared(da, db), dc)
    @test O._declared_causes(m) == (da, db, dc) && O._merge_declared(m, db).causes == (da, db, dc)
    @test m.coordinates == (:x, :px, :y) && m.turns == 2 && m.todo_rows == ("A", "B", "C")
    @test O._declared_exact(m, Float64, :x) == 256 && O._declared_exact(m, Float32, :x) == 512
    @test O._declared_exact(m, Float64, :y) === nothing && O._declared_exact(m, Float32, :y) == 1024
    @test O._declared_exact(m, Float32, :px) == 512 && O._declared_cpu_cuda(m, Float32, :px) === nothing
    @test O._declared_cpu_cuda(m, Float32, :x) == 64 && O._declared_cpu_cuda(m, Float64, :x) == 32
    @test O._declared_exact(m, Float64, :z) === nothing
    m64 = O._declared_for(m, Float64)
    @test O._declared_causes(m64) == (da, db) && !occursin("c", m64.regime) && m64.coordinates == (:x, :px)
    @test O._declared_for(m, Float32) === m && O._declared_for(dc, Float64) === nothing && O._declared_for(nothing, Float64) === nothing
    @test O._declared_for(O._merge_declared(dc, da), Float64) === da
    # on the instance that showed it (RV-13): the faced bend tilted 0.3 rad reads, in Float64, the translation and the
    # misaligned curved element only, y bounded by the translation's own bound
    row = only(O._rounding_instances(Float64; labels=["backlog: sbend faces 0.1 with tilt 0.3 (_rot_xz radicand)"]))
    r = Logging.with_logger(() -> O._rounding_read(row.label, row.element, Float64; turns=1, arms=:cpu), Logging.NullLogger())
    @test r.declared !== nothing && !occursin("Float32", r.declared.regime)
    ybound = O._declared_exact(O._declared_class(only(O._rounding_compiled_ops(row.element))), Float64, :y)
    @test any(n -> occursin(" y ", n) && occursin("within its declared class's $(ybound) ", n), r.notes)
    @test ybound == O._declared_exact(only(c for c in O._declared_causes(r.declared) if :y in c.coordinates), Float64)
    # (7) docs/todo.md absent: the rows read as `nothing`, never an empty table (a silent pass) nor an error
    @test O._todo_open_rows(O._todo_text(joinpath(mktempdir(), "todo.md"))) === nothing
    @test O._todo_text(O._todo_path()) !== nothing && !isempty(O._todo_open_rows())
    fine = (ratio=2.0, coordinate=:x, turn=1, arm="CPU", envX=1.0, ulps=128.0)
    @test isempty(O._rounding_declaration_problems(da, fine; open_rows=nothing))
end
@testset "A lattice magnet's declaration is gated on its survival over the turns it is read, through the one survival hook; a declared exact bound may scale by max(envX, 1) as X does (review lead RV2-10, the owner's answer 4; the rounding simplification batch's fourth session, unit D)" begin
    O = Octopus
    # (RV2-10) an `:exact` body of 48 steps that survives 2 turns: declared (many steps) at the 2 turns it is read, not at
    # 3, where its beam dies; the one-argument form reads the declarations' 3 turns; a wrapper passes the turns on
    rv2 = SBendSpec(L=3.0, angle=0.3, k1=1.0, nst=48, integrator_order=4)
    for T in (Float64, Float32)
        op = compile_runtime(O._cross_backend_in_precision(rv2, T))
        @testset let T = T, survival = [O._lattice_survives(op, t) for t in 1:3]
            @test survival[2] <= O._LATTICE_SURVIVAL_THRESHOLD < survival[3]
            @test O._rounding_survival_turns(O._cross_backend_in_precision(rv2, T)) == 2
            d2 = O._declared_class(op, 2)
            @test d2 !== nothing && startswith(d2.regime, "a curved body with kicks of 32 or more body steps")
            @test O._declared_class(op, 3) === nothing && O._declared_class(op) === nothing
            @test O._declared_class(op, 7) === nothing                # the gate reads up to the declarations' 3 turns
            @test O._declared_class(op, 1).regime == d2.regime
            # through the hook the set's turns read (`_ROUNDING_SURVIVAL`): a magnet dying at its first pass declares nothing
            @test Base.ScopedValues.with(() -> O._declared_class(op, 1), O._ROUNDING_SURVIVAL => (m, t) -> Inf) === nothing
            # the reader's member rule at the read's turns, and a misaligned wrapper's inner declaration with it
            @test O._rounding_declared_of(Any[op], T, 1; turns=2).declared.regime == d2.regime
            @test O._rounding_declared_of(Any[op], T, 1; turns=3).declared === nothing
            mis = only(O._rounding_compiled_ops(O._cross_backend_in_precision(SBendSpec(L=3.0, angle=0.3, k1=1.0, nst=48,
                                                                                         integrator_order=4, z_offset=1.0e-3), T)))
            @test mis isa O.MisalignedElement && any(c -> c.regime == d2.regime, O._declared_causes(O._declared_class(mis, 2)))
            @test O._declared_class(mis, 3) === nothing          # dying at 3 as tracked: no cause, the frame's neither
        end
    end
    # a declared exact bound scaled by max(envX, 1) (`exact_scaled`): per coordinate, the larger over the causes naming it
    a = O.DeclaredClass("a", (:x, :y), (nothing, nothing), (64, 128), 3, ("A",), "wa"; exact_scaled=true)
    b = O.DeclaredClass("b", (:x, :px), (nothing, nothing), (1024, nothing), 3, ("B",), "wb")
    m = O._merge_declared(a, b)
    @test a.exact_scaled && !b.exact_scaled && m.exact_scaled
    @test O._declared_exact_scaled(m, Float64, :y) && O._declared_exact_scaled(m, Float64, :x) && !O._declared_exact_scaled(m, Float64, :px)
    @test O._declared_exact_limit(m, Float64, :y, 400.0) == 64 * 400 && O._declared_exact_limit(m, Float64, :y, 0.5) == 64
    @test O._declared_exact_limit(m, Float64, :x, 4.0) == 1024 && O._declared_exact_limit(m, Float64, :x, 100.0) == 6400
    @test O._declared_exact_limit(m, Float32, :x, 100.0) == 12800 && O._declared_exact_limit(m, Float64, :z, 3.0) === nothing
    @test O._declared_exact_limit(m, Float64, :px, 1.0e6) == 1024
    @test_throws ArgumentError O.DeclaredClass("c", (:x,), (64, nothing), (nothing, nothing), 3, ("C",), "wc"; exact_scaled=true)
    # the translation scales, as X does (a strong magnet's displaced beam sets its exact map's sensitivity); no other
    # cause the set declares does (their envX at most 2.9 on every coordinate they bound, `D/out/base_declset_*`)
    tr = O._declared_class(only(O._rounding_compiled_ops(OctupoleSpec(L=0.15, k3=80.0, nst=2, x_offset=1.0e-2, y_offset=1.0e-2))))
    @test tr !== nothing && startswith(tr.regime, "a transverse translation") && tr.exact_scaled
    @test O._declared_exact_limit(tr, Float64, :y, 395.0) == 4096 * 395
    scaled_regimes = Set{String}()
    for r in rounding_suite_instances(Float64)      # the set the judge built in this process
        for (_, d) in O._rounding_declared_members(O._rounding_compiled_ops(r.element), Float64; turns=max(r.turns, 1)), k in O._declared_causes(d)
            k.exact_scaled && push!(scaled_regimes, k.regime)
        end
    end
    @test scaled_regimes == Set([tr.regime])
    # (RV2-10) the 48-step body at the 2000 particles it was read at (CPU arm; its row of the set reads 400, within the
    # base's rule too): x beyond C_A(2) = 64, undeclared and red on the base (`D/out/cand_base_witnesses_Float64_n2000.out`),
    # declared and green here
    let el = O._cross_backend_in_precision(rv2, Float64)
        r = Logging.with_logger(Logging.NullLogger()) do
            O._rounding_read("RV2-10", el, Float64; turns=O._rounding_survival_turns(el), arms=:cpu, n=2000)
        end
        worst = maximum(row.d_cpu for row in r.rows if row.c == :x)
        @testset let case = "RV2-10 at 2000 particles", worst = worst, violations = r.violations
            @test r.turns == 2 && r.declared !== nothing && worst > 64
            @test O._rounding_verdict(r).green
        end
    end
    # (the fourth session's reviewer, on F7's finding 1) survival is read on the magnet as the line tracks it, its
    # misalignment included: a strong quadrupole translated 0.45 mm keeps the bare magnet's probes at 2 turns (0.166) and
    # loses its displaced beam there (400 -> 102 on the reader's CPU arm); its row reads 1 turn (2 on the base, red by the
    # CPU arm's losses), and its declaration is gated on that survival too (the frame's causes with the magnet's)
    f7 = O._cross_backend_in_precision(QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4, x_offset=0.45e-3, y_offset=0.45e-3), Float64)
    mis = only(O._rounding_compiled_ops(f7))
    @test mis isa O.MisalignedElement && O._survival_magnet(mis) === mis.inner
    @test O._lattice_survives(mis.inner, 2) <= O._LATTICE_SURVIVAL_THRESHOLD < O._lattice_survives(mis, 2)
    @test O._lattice_survives(mis, 1) <= O._LATTICE_SURVIVAL_THRESHOLD
    @test only(O._rounding_magnets(Any[mis])) === mis && O._rounding_survival_turns(f7) == 1
    @test O._declared_class(mis, 2) === nothing && O._declared_class(mis, 1) !== nothing
    let r = Logging.with_logger(() -> O._rounding_read("F7", f7, Float64; turns=1, arms=:cpu), Logging.NullLogger())
        @test r.alive[1] == 400 && O._rounding_verdict(r).green
    end
    # (the session's reviewer's RV3-10) the scaled exact bound's branch, which no surviving instance of the set or the
    # scans reaches (F7's finding 1 was a dying beam: its 20870 ulps the displaced beam's blow-up at the second turn the
    # bare magnet's survival check kept), read on a synthetic CUDA arm: F7's quadrupole at its second turn, the survival
    # gate bypassed through its hook, the CUDA arm the CPU arm's series with y moved at that turn. Past the absolute 4096
    # and within 4096 x max(envX, 1) (envX about 58 there) it is green with the scaled sentence; past that, red with it.
    # Red with the scaling disabled (`D/out/scaled_branch_redfirst.out`).
    let base = O._contract_default_initial_rep(400, Float64)
        function moved(C1, k)
            out = Dict{Int,Any}()
            for (t, rep) in C1
                r = O._rounding_host(rep)
                if t == 2
                    a = coordinate_arrays(r)[3]
                    q = eps(O._rounding_maxabs(rep)[3])
                    for i in eachindex(a)
                        isfinite(a[i]) && (a[i] += (isodd(i) ? 1 : -1) * k * q)
                    end
                end
                out[t] = r
            end
            return out
        end
        readk(k) = Base.ScopedValues.with(O._ROUNDING_SURVIVAL => (m, t) -> 0.0) do
            Logging.with_logger(Logging.NullLogger()) do
                O._rounding_read("the scaled branch, y moved $(k) ulps at turn 2", f7, Float64; turns=2, cuda_series=C1 -> moved(C1, k))
            end
        end
        xy(v) = occursin("CUDA y ", v) && occursin("from the 256-bit result", v)
        r1 = readk(32768)
        @test r1.declared !== nothing && r1.declared.exact_scaled
        @testset let case = "y moved 32768 ulps", violations = r1.violations
            @test !any(xy, r1.violations)
            @test any(n -> occursin("CUDA y ", n) && occursin("within its declared class's 4096 x max(envX ", n), r1.notes)
        end
        r2 = readk(2^24)
        @testset let case = "y moved 2^24 ulps", violations = r2.violations
            @test any(v -> xy(v) && occursin("exceeds its declared class's 4096 x max(envX ", v), r2.violations)
        end
    end
    # (the session's reviewer, on the pitched frame's CPU-against-CUDA bound) the difference it bounds is a quantum of
    # ulp(sin pitch), so the bound applies times ulp(sin pitch) / ulp(sin 10 mrad) and only from a pitch sine of 2^-14:
    # a device defect planted on px (the reader's CUDA arm the CPU arm's series, px moved 256 ulps of its scale) is caught
    # at 1e-6 by G (envT) and at 1e-4 by the bound at its scale, 128; a bound constant in the pitch (16384) let it pass at
    # every pitch (`RV3/probes/rv3_plant_g.jl`); unplanted, both read green
    pitched(p) = O._cross_backend_in_precision(SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=p), Float64)
    # (below a pitch sine of 2^-15 nothing is declared since the faces' offset session removed z's cause: read as `nothing`)
    ccbound(p) = (d = O._declared_class(only(O._rounding_compiled_ops(pitched(p))));
                  d === nothing ? nothing : O._declared_cpu_cuda(d, Float64, :px))
    @test ccbound(1.0e-6) === nothing && ccbound(5.0e-5) === nothing && ccbound(1.0e-4) == 128
    @test ccbound(1.0e-3) == 2048 && ccbound(5.0e-3) == 8192 && ccbound(0.0099) == 16384
    let base = O._contract_default_initial_rep(400, Float64)
        function planted(C1, k)
            out = Dict{Int,Any}()
            for (t, rep) in C1
                r = O._rounding_host(rep)
                a = coordinate_arrays(r)[2]
                q = eps(max(O._rounding_maxabs(base)[2], O._rounding_maxabs(rep)[2]))
                for i in eachindex(a)
                    isfinite(a[i]) && (a[i] += (isodd(i) ? 1 : -1) * k * q)
                end
                out[t] = r
            end
            return out
        end
        for p in (1.0e-6, 1.0e-4), k in (0, 256)
            r = Logging.with_logger(Logging.NullLogger()) do
                O._rounding_read("planted px $(k) at pitch $(p)", pitched(p), Float64; turns=3, cuda_series=C1 -> planted(C1, k))
            end
            caught = any(v -> occursin("CPU against CUDA px", v), r.violations)
            @testset let pitch = p, k = k, violations = r.violations
                @test caught == (k > 0)
            end
        end
        # (the session's reviewer, on lines) a line holding a pitched magnet stays judged by G, the pitched frame's
        # bound a floor on the coordinates it names (`cpu_cuda_line_floor`), where a line holding any member declaring a
        # CPU-against-CUDA bound was NOT JUDGED whole: a FODO cell of pitched, offset quadrupoles with the same planted px
        # defect is caught at 1e-4 (4096 ulps of the turn-end scale) and at 1e-3 (8192: a plant of 4096 ulps of the turn-end
        # scale reads within the floor, 2048, in the cell's element-boundary scale), and its unplanted run reads green;
        # red on 2f3f04b6, where the cell read "G NOT JUDGED" from a pitch of 6.1e-5 (the reviewer's
        # `RV3/probes/rv3_plant_line.jl`)
        fodo(p) = Tuple(O._cross_backend_in_precision(s, Float64) for s in
                        (QuadrupoleSpec(L=0.5, k1=0.36, nst=2, x_pitch=p, x_offset=2.0e-5), DriftSpec(L=1.0),
                         QuadrupoleSpec(L=0.5, k1=-0.36, nst=2, x_pitch=p, x_offset=2.0e-5), DriftSpec(L=1.0)))
        for (p, kp) in ((1.0e-4, 4096), (1.0e-3, 8192)), k in (0, kp)
            r = Logging.with_logger(Logging.NullLogger()) do
                O._rounding_read("FODO pitched $(p), planted px $(k)", fodo(p), Float64; turns=3, cuda_series=C1 -> planted(C1, k))
            end
            caught = any(v -> occursin("CPU against CUDA px", v), r.violations)
            @testset let pitch = p, k = k, violations = r.violations, named = r.named
                @test !isempty(r.members) && !any(n -> occursin("G NOT JUDGED", n), r.named)
                @test caught == (k > 0)
            end
        end
    end
end
@testset "The declared guards reach the B's the second review pass read just outside the edges unit F2 had narrowed them to, in each precision the B is declared in (review lead RV2-9; the rounding simplification batch's third session, unit F7)" begin
    # Each instance read B (beyond C_A(P) max(envX, 1)) undeclared on F2's guards and is declared on the guards unit F7
    # restored (the base's edges, each B not monotonic in the guard's quantity; F7/out/): the pitched frame at any pitch
    # (a 3 m quadrupole B down to a pitch of 1e-7, z's alone there, the faces' offset: within X since the faces' offset
    # session formed it from small quantities), the translation above 0.1 mm, the drift-kick body's content beyond
    # the dipole and a normal gradient at either order, the curved body with kicks from 32 steps in Float64 and from 20 in
    # Float32 (below F2's 24, a 1 m body of 22 steps read B), the Gaussian
    # ceiling below eta 0.2 (now checked in addition to X). Their readings are the instance set's rows "(RV2-9)", judged by the set's testset.
    O = Octopus
    causes_of(spec, T) = (d = O._declared_for(O._declared_class(only(O._rounding_compiled_ops(O._cross_backend_in_precision(spec, T)))), T);
                          d === nothing ? String[] : [c.regime for c in O._declared_causes(d)])
    dkb(; kw...) = SBendSpec(; bend_model=:drift_kick, integrator_order=4, kw...)
    sig(eta) = (100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6)
    near_round(eta) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0), sigma=sig(eta)))
    coupled = O.transverse_covariance(; beta=(1.0, 1.0), sigma=sig(0.1))
    coupled[1, 4] = coupled[4, 1] = 0.3 * sqrt(coupled[1, 1] * coupled[4, 4])
    both = (Float64, Float32)
    cases = (("a 3 m quadrupole pitched 0.07 mrad in x and y", QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=0.7e-4, y_pitch=0.7e-4), "a pitched frame", both),
             # (a 3 m quadrupole pitched 1e-7 in x and y, below a pitch sine of 2^-15, read B on Float64's z alone, the
             # faces' offset: declared in Float64 until the faces' offset session formed it from small quantities, and
             # read within X since, undeclared: the testset after this one)
             ("a 2 m sextupole pitched 0.05 mrad", SextupoleSpec(L=2.0, k2=6.0, nst=4, x_pitch=0.5e-4), "a pitched frame", both),
             ("a 0.5 m octupole of k3 300 at 0.45 mm", OctupoleSpec(L=0.5, k3=300.0, nst=4, x_offset=0.45e-3, y_offset=0.45e-3),
              "a transverse translation", both),
             ("a skew body of k1s 0.025 under Forest-Ruth", dkb(L=1.0, angle=0.3, k1s=0.025, nst=3), "a drift-kick body whose kick", both),
             ("a 2 m skew body of k1s 0.01 under Forest-Ruth", dkb(L=2.0, angle=0.5, k1s=0.01, nst=4), "a drift-kick body whose kick", both),
             ("a 1 m body of 56 steps", dkb(L=1.0, angle=0.1, nst=56), "a curved body with kicks", (Float64,)),
             ("a 3 m body of 40 steps", dkb(L=3.0, angle=0.3, k1=0.2, nst=40), "a curved body with kicks", (Float64,)),
             ("a 1 m body of 22 steps", dkb(L=1.0, angle=0.1, nst=22), "a curved body with kicks", (Float32,)),
             )
    for spec in (near_round(0.085), GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, covariance=coupled)))
        op = only(O._rounding_compiled_ops(spec))
        @test O._declared_class(op) === nothing
        @test only(O._gaussian_rounding_limits(op)).ulps == 1024
    end
    for (label, spec, regime, Ts) in cases, T in Ts
        @testset let case = label, T = T, causes = causes_of(spec, T)
            @test any(c -> startswith(c, regime), causes)
        end
    end
    # the edges themselves: the base's, but the Float32 many-steps edge, 20 (the base's 32, F2's 24)
    @test O._DECLARED_TRANSLATION == 1.0e-4 && O._DECLARED_NEAR_ROUND_ETA == 0.2
    @test O._DECLARED_MANY_STEPS == (Float64=32, Float32=20) && O._DECLARED_DK_EXTRA_CONTENT == 0
end

@testset "The pitched frame in Float64: its momenta declared from a pitch sine of 2^-15, a binade under where their B begins, z declared by none (its faces' offset formed from small quantities); below, X reads a planted defect the base's bound at any pitch let pass (review lead RV3-20; the rounding simplification batch's fourth session, unit P; the faces' offset session, unit F)" begin
    rounding_suite_pitched_frame(Float64)
end

@testset "The 256-bit reference rounds every stored parameter through T before it widens, in Float64 (the owner's question 11; the rounding simplification batch, unit U2; moved here by unit U1b)" begin
    rounding_suite_widening(Float64)
end

@testset "Every Float64 instance has a 256-bit route or declares why (_no_exact_route, both ways; the rounding simplification batch, unit U2; moved here by unit U1b)" begin
    rounding_suite_routes(Float64)
end

@testset "The Float64 instance set is one set in every build: every row alone, a few named together and a second whole build equal to it, the drawing rows' stream ids fixed, an unknown label refused by name (the rounding simplification batch, unit U1b; every row and the stream ids, unit F4 of the third session)" begin
    rounding_suite_labels(Float64)
end

@testset "The rounding reader's constants, metric, members, element-boundary scale and survival check (the rounding simplification batch, unit U1a)" begin
    O = Octopus
    # the constants in one place (src/track/Track.jl), the policy's numbers
    @test (O._ROUNDING_G, O._ROUNDING_C_A_FLOOR, O._ROUNDING_C_A_K, O._ROUNDING_X_C, O._ROUNDING_MEMBERS) == (32, 64, 16, 1024, 8)
    @test O._rounding_C_A(1) == 64 && O._rounding_C_A(16) == 64 && O._rounding_C_A(17) > 64
    @test O._rounding_C_A(963) == 16 * sqrt(963.0)
    @test_throws ArgumentError O._rounding_C_A(0)
    let defs = [f for f in _src_jl_files() if occursin(r"^const _ROUNDING_(G|C_A_FLOOR|C_A_K|X_C|MEMBERS) ="m, read(f, String))]
        @test length(defs) == 1 && endswith(only(defs), joinpath("track", "Track.jl"))
    end
    # the reference's per-coordinate nudge (review lead RV-2; its numbers measured on every instance of the set in both
    # precisions, docs/history/simplification_batch_s3_2026_12_12_evidence/F1/): the steps, the floor above the 256-bit
    # rounding of the output's scale, the tolerance on |log2(ratio) - 140|, the particles
    @test (O._NUDGE_STEPS, O._NUDGE_FLOOR, O._NUDGE_TOLERANCE, O._NUDGE_PARTICLES) == ((-180, -40), 32, 2.0^-20, 16)
    # the reader's numbers print with their significant digits alone (the third session's small observation (7):
    # `string(round(1.3e-73; sigdigits=2))` printed 1.2999999999999999e-73); red on 04d71c19
    @test O._rounding_fmt(1.3e-73) == "1.3e-73" && O._rounding_fmt(1.2999999999999999e-73) == "1.3e-73"
    @test O._rounding_fmt(1.1e-73) == "1.1e-73" && O._rounding_fmt(1024.0) == "1020.0" && O._rounding_fmt(68.8123) == "68.8"
    @test O._rounding_fmt(0.00456) == "0.0046" && O._rounding_fmt(1.07f0) == "1.07" && O._rounding_fmt(2.5e7) == "2.5e7"
    @test (O._rounding_fmt(64), O._rounding_fmt(NaN), O._rounding_fmt(-Inf), O._rounding_fmt(0.0)) == ("64", "nan", "inf", "0")
    @test O._rounding_fmt(-0.0123) == "-0.0123"
    # the metric: the difference formed in BigFloat, ulps in the precision passed, a zero scale
    a = Phase6DRep([1.0f0], [0.0f0], [0.0f0], [0.0f0], [0.0f0], [0.0f0])
    r = Phase6DRep(BigFloat[nextfloat(1.0f0)], BigFloat[0], BigFloat[0], BigFloat[0], BigFloat[0], BigFloat[0])
    d = O._rounding_distance(a, r, ntuple(_ -> 1.0, 6), Float32)
    @test d.x.ulps == Float64(nextfloat(1.0f0) - 1.0f0) / Float64(eps(1.0f0)) && d.px.ulps == 0.0
    @test O._rounding_distance(a, r, (0.0, 1.0, 1.0, 1.0, 1.0, 1.0), Float32).x.ulps == Inf
    lost = Phase6DRep([NaN], [0.0], [0.0], [0.0], [0.0], [0.0])
    @test O._rounding_distance(lost, Phase6DRep([1.0], [0.0], [0.0], [0.0], [0.0], [0.0]), ntuple(_ -> 1.0, 6), Float64).x.lost == 1
    # the members: each coordinate of each particle one float away, a fixed seed per member
    base = O._contract_default_initial_rep(64, Float32)
    m1, m1b, m2 = O._rounding_member(base, 1), O._rounding_member(base, 1), O._rounding_member(base, 2)
    @test all(isequal(coordinate_arrays(m1)[k], coordinate_arrays(m1b)[k]) for k in 1:6)
    @test any(!isequal(coordinate_arrays(m1)[k], coordinate_arrays(m2)[k]) for k in 1:6)
    @test all(all(v == nextfloat(b) || v == prevfloat(b) for (v, b) in zip(coordinate_arrays(m1)[k], coordinate_arrays(base)[k])) for k in 1:6)
    # the survival probes sit at the point beam's amplitudes, and the check reads the strong long magnets alive at two
    # passes and dead at three (the owner's answer 5), a field-free curved frame exempt
    big_beam = O._contract_default_initial_rep(O._CROSS_BACKEND_POINT_PARTICLES, Float64)
    @test isapprox(maximum(abs, big_beam.x), O._LATTICE_SURVIVAL_AMPLITUDES.x; rtol=1e-6)
    @test isapprox(maximum(abs, big_beam.y), O._LATTICE_SURVIVAL_AMPLITUDES.y; rtol=1e-6)
    long = compile_runtime(QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4))
    @test O._lattice_survives(long, 2) <= O._LATTICE_SURVIVAL_THRESHOLD < O._lattice_survives(long, 3)
    @test O._rounding_survival_turns((QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4),)) == 2
    @test O._lattice_survival_exempt(compile_runtime(DriftSpec(L=1.0, h=0.5)))
    @test !O._lattice_survival_exempt(compile_runtime(SBendSpec(L=1.0, angle=0.5)))
    # case L at 8 cells is the contracts' case L
    @test O._line_key(O._rounding_case_l(Float64, 8)) ==
          O._line_key(only(l for (n, l) in O._cuda_split_point_lines(Float64) if n == "BBSCL case L, 8 cells"))
    # the element-boundary scale: recorded op by op on the CPU route's elementwise plan, the run bitwise the unhooked
    # one, the scale at least the input's and the turn end's, the same at one worker and at four (a concurrency
    # surface: the hook runs on the route's worker tasks, each particle's peak raised by the one task whose stride
    # holds it, no reduction across tasks)
    line = (ThinQuadrupoleSpec{BigFloat}(k1l=-100.0, k1sl=0.1), ThinQuadrupoleSpec{BigFloat}(k1l=100.0))
    inp = O._rounding_widen(O._contract_default_initial_rep(64, Float64), BigFloat)
    function hooked(threads)
        rec = O._ElementBoundaryScale(inp)
        audit = O.ExecutionAudit()
        rep = O._rounding_host(inp)
        task = TrackingTask(line; policy=CPUThreadsExecutionPolicy(threads), loss_report=false)
        Base.ScopedValues.with(O._ELEMENT_BOUNDARY_SCALE => rec) do
            O.with_execution_audit(audit) do
                execute!(task, rep; turns=2)
            end
        end
        return rec, rep, [rc.values.strategy for rc in O.execution_receipts(audit) if rc.consumer === :cpu_tracking_plan]
    end
    rec1, rep1, plan1 = hooked(1)
    rec4, rep4, plan4 = hooked(min(4, Threads.nthreads()))
    plain = O._rounding_host(inp)
    execute!(TrackingTask(line; policy=CPUThreadsExecutionPolicy(1), loss_report=false), plain; turns=2)
    println("  element-boundary scale: receipts $(plan1) at one worker, $(plan4) at four; exits $(rec1.exits), $(rec4.exits)")
    @test !isempty(plan1) && all(==(:elementwise), plan1) && !isempty(plan4) && all(==(:elementwise), plan4)
    @test rec1.exits == 4 && rec4.exits == 4                        # two specs, two turns
    @test all(isequal(coordinate_arrays(rep1)[k], coordinate_arrays(plain)[k]) for k in 1:6)
    # each particle's peak, and the scale over the particles kept (all of them here), the same at one worker and at four
    s1, s4 = O._element_boundary_scale(rec1, O._rounding_kept(rep1)), O._element_boundary_scale(rec4, O._rounding_kept(rep4))
    @test rec1.peak == rec4.peak && s1 == s4                       # thread-count invariant, particle by particle
    @test all(s1 .>= collect(O._rounding_maxabs(inp))) && all(s1 .>= collect(O._rounding_maxabs(rep1)))
    @test s1[4] > 10 * O._rounding_maxabs(rep1)[4]                 # R1-7's py passes far above where it ends
    @test O._element_boundary_scale(rec1, Int[]) == zeros(6)       # no particle kept: no scale
    # a Float64 batch inside the scope is not routed: the eltype test is a constant of the batch's type
    let r64 = O._contract_default_initial_rep(8, Float64), rec = O._ElementBoundaryScale(r64)
        Base.ScopedValues.with(O._ELEMENT_BOUNDARY_SCALE => rec) do
            execute!(TrackingTask((DriftSpec(L=1.0),); loss_report=false), r64; turns=1)
        end
        @test rec.exits == 0
    end
    # DeclaredClass refuses an unbounded, a non-power-of-two, a rowless or a coordinate-less declaration; merging keeps
    # the larger bounds, both rows, the smaller turns
    rowd = "Moderate cancellations the rounding triage found"
    @test_throws ArgumentError O.DeclaredClass("r", (:x,), (nothing, nothing), (nothing, nothing), 3, (rowd,), "w")
    @test_throws ArgumentError O.DeclaredClass("r", (:x,), (nothing, nothing), (100, nothing), 3, (rowd,), "w")
    @test_throws ArgumentError O.DeclaredClass("r", (:x,), (nothing, nothing), (128, nothing), 3, (), "w")
    @test_throws ArgumentError O.DeclaredClass("r", (:q,), (nothing, nothing), (128, nothing), 3, (rowd,), "w")
    da = O.DeclaredClass("a", (:x,), (nothing, 64), (128, nothing), 3, ("A",), "wa")
    db = O.DeclaredClass("b", (:px, :x), (32, nothing), (256, 512), 2, ("B",), "wb")
    m = O._merge_declared(da, db)
    @test m.coordinates == (:x, :px) && m.cpu_cuda_bound == (32, 64) && m.exact_bound == (256, 512) && m.turns == 2
    @test m.todo_rows == ("A", "B") && O._merge_declared(nothing, da) === da
end

@testset "The rounding reader's red witnesses: G, the untouched check, the metric's scale, a stale declaration, a closed row, a failed verification (the rounding simplification batch, unit U1a)" begin
    O = Octopus
    T = Float64
    quiet(f) = Logging.with_logger(f, Logging.NullLogger())
    P(s) = O._cross_backend_in_precision(s, T)
    # move one coordinate of the first particle of every snapshot by `k` ulps of the coordinate's value
    moved(series, k::Integer, coordinate::Int) = Dict(t => begin
            arrays = [copy(a) for a in coordinate_arrays(rep)]
            v = arrays[coordinate][1]
            for _ in 1:k
                v = nextfloat(v)
            end
            arrays[coordinate][1] = v
            Phase6DRep(arrays...)
        end for (t, rep) in series)
    quad = P(QuadrupoleSpec(L=0.3, k1=1.2))
    # (1) a synthetic CPU/CUDA pair beyond 32 x max(envT, 1) reads red under G; the same arm bitwise reads nothing
    r = quiet(() -> O._rounding_read("quadrupole, a synthetic CUDA arm px moved 400 ulps", quad, T; turns=1, cuda_series=s -> moved(s, 400, 2)))
    @test any(v -> occursin("CPU against CUDA px", v) && occursin("exceeds 32 x max(envT", v), r.violations)
    r0 = quiet(() -> O._rounding_read("quadrupole, a synthetic CUDA arm bitwise", quad, T; turns=1, cuda_series=s -> moved(s, 0, 2)))
    @test isempty(r0.violations)
    # (2) a CUDA arm moving an untouched coordinate (a drift's px) by one ulp reads red by name
    drift = P(DriftSpec(L=0.35))
    r = quiet(() -> O._rounding_read("drift, a synthetic CUDA arm px moved one ulp", drift, T; turns=1, cuda_series=s -> moved(s, 1, 2)))
    @test any(v -> occursin("CUDA moved px, which the exact map leaves untouched (1 particles", v) && !occursin("inf ulp", v), r.violations)
    # (3) R1-1 reads red in today's metric (the scale at the turn's end) and A in the adopted one (the element boundary)
    r11 = only(x for x in rounding_suite_instances(T) if x.label == "thin lens k1l 100 then a 1 cm drift (R1-1)")
    today = quiet(() -> O._rounding_read(r11.label, r11.element, T; turns=3, arms=:cpu, scale=:turn_end))
    adopted = quiet(() -> O._rounding_read(r11.label, r11.element, T; turns=3, arms=:cpu))
    println("  R1-1, today's metric: ", isempty(today.violations) ? "none" : first(today.violations))
    @test any(v -> occursin("a design signal (category B)", v), today.violations)
    @test isempty(adopted.violations)
    # (4) case L at 16 cells with order-4 magnets sliced nst 8 (review lead R-4): red under a turn-end scale, A under the
    # element-boundary scale (the CPU arm; envX run where the distance exceeds C_A(P))
    caseL = O._rounding_case_l(T, 16; order=4, nst=8)
    t0 = time()
    # (one turn: the turn-end scale's red is at the first; U1a/out/caseL16_n400_t3_nst8.out, x 477 ulps against
    # C_A(161) max(envX 1.30, 1) = 264 at one turn, 57 of px's element-boundary scale at most)
    turn_end = quiet(() -> O._rounding_read("case L 16 cells order 4 nst 8", caseL, T; turns=1, arms=:cpu, scale=:turn_end))
    boundary = quiet(() -> O._rounding_read("case L 16 cells order 4 nst 8", caseL, T; turns=1, arms=:cpu))
    println("  case L 16 cells, order 4, nst 8 (", round(time() - t0; digits=1), " s): turn-end scale ",
            isempty(turn_end.violations) ? "none" : first(turn_end.violations))
    @test any(v -> occursin("a design signal (category B)", v), turn_end.violations)
    @test isempty(boundary.violations) && boundary.verified
    # (5) a stale declaration (its witness inside C_A(P) max(envX, 1)) reads red: the bend AT the quarter-turn edge lies
    # inside the quarter-turn declaration and reads A
    edge = only(x for x in rounding_suite_instances(T) if x.label == "sbend at the quarter-turn edge")
    w = quiet(() -> O._rounding_read(edge.label, edge.element, T; turns=3, arms=:cpu, witness=true))
    @test w.declared !== nothing && w.witness.ratio < 1
    @test any(p -> occursin("a stale declaration", p), O._rounding_declaration_problems(w.declared, w.witness))
    # (6) a declaration naming a closed or a missing docs/todo.md row reads red
    text = "| item | state | notes |\n|---|---|---|\n| An open row | **open (2026-12-11)** | n |\n| A closed row | **closed 2026-12-11** | n |\n"
    rows = O._todo_open_rows(text)
    @test haskey(rows, "An open row") && !haskey(rows, "A closed row")
    fine = (ratio=2.0, coordinate=:x, turn=1, arm="CPU", envX=1.0, ulps=128.0)
    for row in ("A closed row", "No such row")
        d = O.DeclaredClass("r", (:x,), (nothing, nothing), (1024, nothing), 3, (row,), "w")
        @test any(p -> occursin("which is not an open row", p), O._rounding_declaration_problems(d, fine; open_rows=rows))
    end
    @test isempty(O._rounding_declaration_problems(O.DeclaredClass("r", (:x,), (nothing, nothing), (1024, nothing), 3, ("An open row",), "w"),
                                                   fine; open_rows=rows))
    # every declared row is an open row of the tree's docs/todo.md: checked per declaration, its rows read off the
    # declaration itself, in rounding_suite_declarations (the declarations' testsets of both files); the hand-copied
    # list of titles that stood here, one of them named by no declaration since unit U3, is gone (review lead RV-11,
    # unit F2 of the batch's third session)
    # (7) a failed verification reads red by name, never a skip: a reference whose compiled line keeps Float64 leaves
    r = quiet(() -> O._rounding_read("drift, a narrowed reference", drift, T; turns=1, arms=:cpu,
                                     exact_build=() -> compile_runtime(DriftSpec(L=0.35))))
    @test !r.verified && any(v -> occursin("the 256-bit reference failed its verification: float leaves not BigFloat", v), r.violations)
    # (8) a data path narrowed in CODE (the simplification batch's review lead RV-2): a thin kick whose 256-bit run reads
    # x through Float64 has every leaf a BigFloat and a 512-bit run sharing the narrowing, and the nudge of every input
    # together could not see it; the per-coordinate nudge reads it red by name (its responses to x answer 2^-40 and not
    # 2^-180), its genuine twin verified within the tolerance, the numbers in the reader's output. Red on df4f7f0: the
    # reader verified the narrowed kick.
    kick(::Type{K}; narrowed::Bool) where {K} = RoundingNudgeKick{K,narrowed}(K(2.0e7))
    base400 = O._contract_default_initial_rep(400, T)
    checks = O._with_exact_reference(T) do
        setprecision(BigFloat, 256) do
            [O._exact_reference_check(kick(BigFloat; narrowed=nw), base400, 1, () -> kick(BigFloat; narrowed=nw)) for nw in (false, true)]
        end
    end
    println("  RV-2, the genuine kick: ", checks[1].sentence)
    println("  RV-2, the narrowed kick: ", something(checks[2].problem, "verified"))
    @test checks[1].problem === nothing && checks[1].nudge.judged > 0 && checks[1].nudge.worst <= O._NUDGE_TOLERANCE
    @test occursin("a narrowed data path", something(checks[2].problem, "")) && checks[2].nudge.silent > 0
    @test isempty(checks[2].leaves) && checks[2].gap < 2.0^-100      # the leaf check and the 512-bit run cannot see it
    r = quiet(() -> O._rounding_read("a thin kick whose 256-bit run reads x through Float64", kick(T; narrowed=true), T; turns=1,
                                     arms=:cpu, exact_build=() -> kick(BigFloat; narrowed=true)))
    @test !r.verified &&
          any(v -> occursin("the 256-bit reference failed its verification: a narrowed data path", v), r.violations)
    @test occursin("each input coordinate nudged alone by 2^-180 and by +-2^-40", r.reference_check)
    # (9) the element-boundary scale over the survivors (the review lead RV-5): a thin quadrupole k1l 99, a 1 m drift and a
    # 1 mm aperture keep 30 of 400 particles; px's scale is the survivors' own peak (px is set by the lens and kept by the
    # drift and the aperture, so the peak of each survivor is the larger of its input and its turn's end), and a CUDA arm
    # moving every survivor's px by 200 ulps of that scale reads red under X and G. Red on df4f7f0: the scale counted the
    # particles the aperture loses (ten times the survivors' in px), and the same arm read 20 ulps, green.
    witness = (ThinQuadrupoleSpec(k1l=99.0), DriftSpec(L=1.0), ApertureSpec(shape=:rectangle, x_limit=1.0e-3, y_limit=1.0))
    plain = quiet(() -> O._rounding_read("RV-5's line", witness, T; turns=1, arms=:cpu))
    in400 = O._contract_default_initial_rep(400, T)
    out400 = O._rounding_series(witness, O._contract_policy(CPUThreadsBackend), in400, 1)[1]
    kept = O._rounding_kept(out400)
    px_survivors = maximum(max(abs(in400.px[i]), abs(out400.px[i])) for i in kept)
    px_scale = only(row.scale for row in plain.rows if row.t == 1 && row.c === :px)
    println("  RV-5's line: $(length(kept)) of 400 kept; px's scale $(px_scale), the survivors' peak $(px_survivors)")
    @test 0 < length(kept) < 400 && isapprox(px_scale, px_survivors; rtol=1.0e-12)
    shift = 200 * eps(px_scale)
    lifted(series) = Dict(t => (a = [copy(v) for v in coordinate_arrays(rep)]; a[2] .= ifelse.(isfinite.(a[2]), a[2] .+ shift, a[2]);
                                Phase6DRep(a...)) for (t, rep) in series)
    r = quiet(() -> O._rounding_read("RV-5's line, a CUDA arm moving the survivors' px by 200 ulps", witness, T; turns=1,
                                     cuda_series=lifted))
    @test any(v -> occursin("CUDA px", v) && occursin("a design signal (category B)", v), r.violations)
    @test any(v -> occursin("CPU against CUDA px", v) && occursin("exceeds 32 x max(envT", v), r.violations)
    # (10) G has one implementation (the review lead RV-17): the reader judges G through `_rounding_g` at each judged turn,
    # its scale and its member series passed in, so its G sentences are `_rounding_g`'s on the same runs, word for word;
    # and a particle lost on one backend only stays red where G's ulps are not judged (a CUDA arm losing every particle
    # the CPU keeps; a line holding a member whose declaration bounds CPU against CUDA). Red on df4f7f0: `_rounding_g`
    # took neither a scale nor a member series, and named both losses NOT JUDGED.
    cpu = O._contract_policy(CPUThreadsBackend)
    b400 = O._contract_default_initial_rep(O._CROSS_BACKEND_SUITE_PARTICLES, T)   # the reader's beam
    r = quiet(() -> O._rounding_read("quadrupole, a synthetic CUDA arm px moved 400 ulps", quad, T; turns=2, cuda_series=s -> moved(s, 400, 2)))
    c = O._rounding_series(quad, cpu, b400, 2)
    members = [O._rounding_series(quad, cpu, O._rounding_member(b400, m), 2) for m in 1:O._ROUNDING_MEMBERS]
    for t in 1:2
        S = [only(row.scale for row in r.rows if row.t == t && row.c === x) for x in O._COORDINATE_NAMES]
        g = O._rounding_g(O._rounding_compiled_ops(quad), b400, c[t], moved(c, 400, 2)[t], nothing; turns=t,
                          label="quadrupole, a synthetic CUDA arm px moved 400 ulps", scale=S, member_run=m -> members[m][t])
        reader_g = [v for v in r.violations if occursin("[$(T), $(t) turn", v) && occursin("CPU against CUDA", v)]
        @testset let turn = t, g_violations = g.violations, reader_g = reader_g
            @test g.judged && reader_g == g.violations && (t > 1 || !isempty(g.violations))
        end
    end
    c1 = O._rounding_series(quad, cpu, b400, 1)[1]
    dead = Phase6DRep((fill(NaN, length(a)) for a in coordinate_arrays(c1))...)
    gd = O._rounding_g(O._rounding_compiled_ops(quad), b400, c1, dead, nothing; turns=1)
    @test gd.judged && any(v -> occursin("a particle lost on one backend only", v), gd.violations) &&
          occursin("no particle is finite on both arms", something(gd.reason, ""))
    qline = (P(DriftSpec(L=0.5)), P(SBendSpec(L=1.0, h=2.5, b0=2.5)))
    cq = O._rounding_series(qline, cpu, b400, 1)[1]
    one_lost = O._rounding_host(cq); one_lost.x[3] = NaN
    gl = O._rounding_g(O._rounding_compiled_ops(qline), b400, cq, one_lost, nothing; turns=1)
    @test gl.judged && any(v -> occursin("a particle lost on one backend only", v), gl.violations) &&
          occursin("holds a member whose declared class bounds CPU against CUDA", something(gl.reason, ""))
    # (11) nothing passes unjudged and unnamed (the review leads RV-9 and RV-12). Red on df4f7f0: the reader recorded no
    # loss attribution (the suite exempted an aperture row's every loss), a beam killed whole read no violation, a line
    # holding a declared member skipped the arms' loss comparison with the reference, a task-managed kind's middle turn
    # and a `:cpu` row's G went unnamed.
    # (a) the losses an aperture stops are told from any other by the task's loss record: RV-5's line loses 370 to its
    #     aperture; an aperture keeping every particle before a lens that turns some past the plane, lost in the drift
    #     after it, loses none to the aperture
    rw = quiet(() -> O._rounding_read("RV-5's line", witness, T; turns=1, arms=:cpu))
    @test rw.losses[1].dead == rw.losses[1].stopped > 0
    lensloss = (ApertureSpec(shape=:rectangle, x_limit=1.0, y_limit=1.0), ThinQuadrupoleSpec(k1l=2.0e4), DriftSpec(L=1.0))
    rl = quiet(() -> O._rounding_read("an aperture keeping every particle, then a lens turning some past the plane", lensloss, T;
                                      turns=1, arms=:cpu))
    println("  RV-9: RV-5's line loses $(rw.losses[1].dead), $(rw.losses[1].stopped) to its aperture; the lens line loses ",
            "$(rl.losses[1].dead), $(rl.losses[1].stopped) to its aperture")
    @test rl.losses[1].dead > 0 && rl.losses[1].stopped == 0
    # (b) a beam an aperture kills whole: every turn named, and the read red by name, nothing judged
    killed = (DriftSpec(L=0.1), ApertureSpec(shape=:ellipse, x_limit=1.0e-9, y_limit=1.0e-9))
    rk = quiet(() -> O._rounding_read("a drift and a 1 nm aperture", killed, T; turns=2, arms=:cpu))
    @test isempty(rk.judged_turns) && any(v -> occursin("nothing judged", v), rk.violations)
    @test count(v -> occursin("NOT JUDGED: no survivor on the CPU arm", v), rk.named) == 2
    @test rk.losses[2].dead == rk.losses[2].stopped == O._CROSS_BACKEND_SUITE_PARTICLES
    # (c) a line holding a declared member still compares each arm's losses with the reference's (X not judged there)
    lose3(series) = Dict(t => (a = [copy(v) for v in coordinate_arrays(rep)]; foreach(v -> v[3] = NaN, a); Phase6DRep(a...))
                         for (t, rep) in series)
    rq = quiet(() -> O._rounding_read("a line holding a quarter-turn bend, a CUDA arm losing one particle", qline, T; turns=1,
                                      cuda_series=lose3))
    @test any(v -> occursin("CUDA loses or keeps particles the 256-bit reference does not", v), rq.violations)
    @test any(v -> occursin("exact check NOT JUDGED", v) && occursin("the line holds a declared member", v), rq.named)
    # (d) a task-managed kind read at its last turn names every other turn; (e) a `:cpu` row names its G NOT RUN
    psr = only(x for x in rounding_suite_instances(T) if x.label == "class point: phase_space_reset")
    rp = quiet(() -> O._rounding_read(psr.label, psr.element, T; turns=3, arms=:cpu))
    @test [t for t in 1:3 if any(v -> occursin("[$(T), $(t) turn", v) && occursin("NOT JUDGED", v), rp.named)] == [1, 2]
    @test rp.judged_turns == [3]
    @test any(v -> occursin("CPU against CUDA NOT RUN: the row runs the CPU arm alone", v), rp.named)
    # (12) a witness per branch that suppresses a judgement (the review lead RV-7): each reached, its NAMED sentence
    # asserted, and nothing else suppressed (the named list holds those sentences alone; a defect the branch does not
    # cover still reads red). The CUDA arm is synthetic (`cuda_series`: the CPU arm itself, or edited), so every witness
    # runs on a host with no GPU. Red on df4f7f0 where the branch's sentence or its neighbour changed (the turns above a
    # declared instance's, the loss comparison beside a declared member, a no-route kind's rule, the beam killed whole).
    same(series) = Dict(t => O._rounding_host(rep) for (t, rep) in series)
    named_at(r, t, words) = count(v -> occursin("[$(r.T), $(t) turn", v) && occursin(words, v), r.named)
    # (a) a line holding a declared member, in each precision: X (and the untouched check) NOT JUDGED at every turn, G NOT
    #     JUDGED where the member's declaration bounds CPU against CUDA in that precision; the losses still compared
    for TT in (Float64, Float32)
        PP(s) = O._cross_backend_in_precision(s, TT)
        line = (PP(DriftSpec(L=0.5)), PP(SBendSpec(L=1.0, h=2.5, b0=2.5)), PP(DriftSpec(L=0.5)))
        dec = O._rounding_declared_of(O._rounding_compiled_ops(line), TT, 3)
        blocked = any(O._declared_cpu_cuda(d, TT) !== nothing for (_, d) in dec.members)
        ra = quiet(() -> O._rounding_read("RV-7 (a): a quarter-turn bend between drifts", line, TT; turns=2, cuda_series=same))
        rb = quiet(() -> O._rounding_read("RV-7 (a): the same, a CUDA arm losing one particle", line, TT; turns=2, cuda_series=lose3))
        @testset let T = TT, named = ra.named, violations = ra.violations
            @test dec.declared === nothing && !isempty(dec.members) && isempty(ra.violations)
            @test all(t -> named_at(ra, t, "exact check NOT JUDGED (and the untouched check NOT RUN): the line holds a declared member") == 1, 1:2)
            @test all(t -> named_at(ra, t, "G NOT JUDGED: CPU against CUDA: the line holds a member") == (blocked ? 1 : 0), 1:2)
            @test length(ra.named) == 2 * (1 + blocked)
            @test all(t -> any(v -> occursin("[$(TT), $(t) turn", v) && occursin("CUDA loses or keeps particles the 256-bit reference does not", v),
                               rb.violations), 1:2)
        end
    end
    # (b) a declared instance read at its declared turns + 1: judged within its class up to them, NOT JUDGED above (X, the
    #     untouched check, and G where the declaration bounds CPU against CUDA), the losses still compared above
    quarter = P(SBendSpec(L=1.0, h=2.5, b0=2.5))
    dq = O._rounding_declared_of(O._rounding_compiled_ops(quarter), T, 1).declared
    D = dq.turns
    rd = quiet(() -> O._rounding_read("RV-7 (b): a quarter-turn bend alone", quarter, T; turns=D + 1, cuda_series=same))
    rd2 = quiet(() -> O._rounding_read("RV-7 (b): the same, a CUDA arm losing one particle", quarter, T; turns=D + 1, cuda_series=lose3))
    @testset let declared_turns = D, named = rd.named, violations = rd.violations
        @test isempty(rd.violations) && rd.judged_turns == collect(1:D + 1)
        @test all(t -> count(v -> occursin("[$(T), $(t) turn", v), rd.named) == 0, 1:D)
        @test named_at(rd, D + 1, "exact check NOT JUDGED (and the untouched check NOT RUN): above its declared class's $(D) turns") == 1
        @test named_at(rd, D + 1, "G NOT JUDGED: above its declared class's $(D) turns") == (O._declared_cpu_cuda(dq, T) !== nothing ? 1 : 0)
        @test length(rd.named) == 1 + (O._declared_cpu_cuda(dq, T) !== nothing)
        @test any(v -> occursin("[$(T), $(D + 1) turns", v) && occursin("loses or keeps particles the 256-bit reference does not", v), rd2.violations)
        @test any(v -> occursin("[$(T), $(D + 1) turns", v) && occursin("a particle lost on one backend only", v), rd2.violations)
    end
    # (c) a map whose exact map is sensitive beyond X_C (category C): a thin RF cavity of strength 1e-2 at 100 THz, whose
    #     pt += s sin(k z + phase) moves with z by s k (k |z| of order 2e4 rad on the beam's z): pz's exact map reads envX
    #     about 2e4 and each arm about 4e4 ulps from exact, named C and not judged in ulps (B is not read on it), the
    #     reference verified (the large step both ways: one-sided, such a map's curvature read as a narrowed path); the
    #     coordinates the cavity leaves untouched still checked bitwise. (A thin crab cavity hardly moves with z: envX 1.2
    #     to 1.5 up to 20 THz; the reviewer's sextupole did not reach C either; probes/f1_rv7_category_c.jl.)
    rfC = P(ThinRFCavitySpec(1.0e14; voltage=2.75e9, e0=275.0e9, mc2=PMASS_EV, phase=0.3))
    nudge_x(series) = Dict(t => (a = [copy(v) for v in coordinate_arrays(rep)]; a[1][1] = nextfloat(a[1][1]); Phase6DRep(a...))
                           for (t, rep) in series)
    rc = quiet(() -> O._rounding_read("RV-7 (c): a thin RF cavity at 100 THz", rfC, T; turns=1, cuda_series=same))
    rc2 = quiet(() -> O._rounding_read("RV-7 (c): the same, a CUDA arm moving x one ulp", rfC, T; turns=1, cuda_series=nudge_x))
    println("  RV-7 (c): ", join(rc.named, "; "))
    @testset let named = rc.named, violations = rc.violations
        @test rc.verified && isempty(rc.violations)
        @test named_at(rc, 1, "pz's exact map is sensitive") == 1
        @test all(v -> occursin("category C, judged by its observables, NOT JUDGED in ulps", v), rc.named)
        @test only(row.d_cpu for row in rc.rows if row.c === :pz) > O._rounding_C_A(1)   # C suppressed what X reads B
        @test any(v -> occursin("CUDA moved x, which the exact map leaves untouched", v), rc2.violations)
    end
    # (d) a kind declaring no 256-bit route (a test kind, `RoundingNoRouteKick`): the exact check NOT RUN with the declared
    #     reason, named; nothing verified, no violation; G still judged
    nr = RoundingNoRouteKick{T}(T(2.0e7))
    rn = quiet(() -> O._rounding_read("RV-7 (d): a kind with no 256-bit route", nr, T; turns=1, cuda_series=same))
    rn2 = quiet(() -> O._rounding_read("RV-7 (d): the same, a CUDA arm px moved 400 ulps", nr, T; turns=1, cuda_series=s -> moved(s, 400, 2)))
    @testset let named = rn.named, violations = rn.violations
        @test !rn.verified && rn.no_route == O._no_exact_route(nr) && isempty(rn.violations)
        @test rn.named == ["RV-7 (d): a kind with no 256-bit route [$(T), 1 turn, $(O._CROSS_BACKEND_SUITE_PARTICLES) particles]: " *
                           "exact check NOT RUN: no 256-bit route ($(O._no_exact_route(nr)))"]
        @test any(v -> occursin("CPU against CUDA px", v) && occursin("exceeds 32 x max(envT", v), rn2.violations)
    end
    # (e) a beam an aperture kills whole: (11)(b) above (every turn named, the read red: nothing judged)
    # (13) one rule for the suite and the triage (the review lead RV-11, its third part): `_rounding_verdict`, which both
    # call. A declared no-route reason is named and green (the note's section 1, item 5; the suite's `@test r.verified`
    # read it red, the triage green); a beam killed whole and a loss no aperture stopped are red; RV-5's line, its
    # losses its aperture's, green. Red on df4f7f0: no such function, two copies of the rule.
    vn = O._rounding_verdict(rn; row_turns=1)
    @test vn.green && vn.checks.reference && any(v -> occursin("exact check NOT RUN: no 256-bit route", v), vn.named)
    vk = O._rounding_verdict(rk; row_turns=2)
    @test !vk.green && any(v -> occursin("nothing judged", v), vk.reasons) && vk.checks.losses
    vl = O._rounding_verdict(rl; row_turns=1)
    @test !vl.green && !vl.checks.losses && any(v -> occursin("loses particles no aperture stopped at turns [1]", v), vl.reasons)
    @test O._rounding_verdict(rw; row_turns=1).green
    @test !O._rounding_verdict(rw; row_turns=0).checks.turns
    for file in (joinpath("test", "suite", "common.jl"), joinpath("validation", "rounding_triage.jl"))
        text = read(joinpath(pkgdir(Octopus), file), String)
        @testset let file = file
            @test occursin("O._rounding_verdict(", text) && !occursin("dying = ", text) && !occursin("rd.verified ||", text)
        end
    end
end

@testset "Every concrete track op of Octopus appears in the compiled line of an instance of the rounding set (the rounding simplification batch, unit U1a)" begin
    O = Octopus
    seen = Set{Any}()
    walk(x, depth=0) = begin
        depth > 8 && return
        if x isa O.AbstractTrackOp
            push!(seen, Base.unwrap_unionall(typeof(x)).name.wrapper)
            for f in fieldnames(typeof(x))
                isdefined(x, f) && walk(getfield(x, f), depth + 1)
            end
        elseif x isa Tuple
            foreach(v -> walk(v, depth + 1), x)
        end
        return nothing
    end
    for T in (Float64, Float32)
        for r in rounding_suite_instances(T)
            foreach(walk, O._rounding_compiled_ops(r.element))
        end
    end
    concrete = Set{Any}(Base.unwrap_unionall(S).name.wrapper for S in O._concrete_octopus_subtypes(O.AbstractTrackOp))
    @testset let unreached = sort!(string.(collect(setdiff(concrete, seen))))
        @test isempty(unreached)
    end
end

@testset "The Float64 instance set's turns are pinned: each row's derived turns equal its stated ones, a magnet surviving one pass less or more red by name (the rounding simplification batch's third session, unit F4)" begin
    rounding_suite_turns(Float64)
end

@testset "A misaligned girder reads the wrapper bound only on its declared coordinates" begin
    O = Octopus
    label = "added: girder of two bends, 3 m, x_offset 1e-4 (RV4-4)"
    for T in (Float32, Float64)
        row = only(O._rounding_instances(T; labels=[label]))
        # Use the actual precision-specific line, including its three spec passes.
        line = row.element
        ops = O._rounding_compiled_ops(line)
        @test only(ops) isa O.MisalignedElement{<:O.CompositeLine}
        @test O._rounding_spec_count(line) == 3
        clean = O._rounding_read(label, line, T; turns=row.turns, cuda_series=deepcopy)
        @test clean.verified && clean.reference === :big256 && isempty(clean.violations)
        @test clean.judged_turns == [1, 2, 3] && all(r -> r.P == 3r.t, clean.rows)
        @test isempty(clean.members) && clean.declared !== nothing
        @test isempty(clean.named)
        @test all(c -> any(s -> occursin("CPU $c ", s) && occursin("within its declared class", s),
                           clean.notes), (:x, :px, :z))
        # Deliberately break each judge separately on one synthetic device snapshot.
        # CPU/CUDA disagreement by itself must not satisfy the exact-reference tests.
        function inject(series)
            copies = deepcopy(series)
            r = copies[1]
            scale(c) = T(only(v.scale for v in clean.rows if v.t == 1 && v.c === c))
            r.x[1] += 65536 * eps(scale(:x))
            r.y[2] += 2048 * eps(scale(:y))
            r.pz[3] = nextfloat(r.pz[3])
            return copies
        end
        bad = O._rounding_read(label, line, T; turns=1, cuda_series=inject)
        @test any(s -> occursin("CUDA x ", s) && occursin("exceeds its declared class", s), bad.violations)
        @test any(s -> occursin("CUDA y ", s) && occursin("exceeds C_A(3)", s), bad.violations)
        @test any(s -> occursin("CUDA moved pz", s), bad.violations)

        # The same wrapper holding an independently declared magnet is still a line.
        other = O._cross_backend_in_precision(BeamLine("members", DriftSpec(L=0.1),
            SBendSpec(L=1.0, h=2.5, b0=2.5); x_pitch=1e-7), T)
        control = O._rounding_read("declared member", other, T; turns=1, cuda_series=deepcopy)
        @test control.verified && control.declared === nothing && length(control.members) == 2
        @test any(s -> occursin("the line holds a declared member", s), control.named)
        # A design roll forwards the misalignment declaration and cannot
        # hide or double-count the distinct declaration inside the girder.
        rolled = O._cross_backend_in_precision(BeamLine("rolled", DriftSpec(L=0.1),
            SBendSpec(L=1.0, h=2.5, b0=2.5); x_pitch=1e-7, ref_tilt=0.01), T)
        dec = O._rounding_declared_of(O._rounding_compiled_ops(rolled), T, 2; turns=1)
        @test dec.declared === nothing && length(dec.members) == 2
        @test any(pair -> first(pair) isa O.LatticeMagnet, dec.members)

        # At turn four a pitched line has outlived the direct three-turn
        # bound. The line's G check must still catch a difference on pz.
        pitched = O._cross_backend_in_precision(BeamLine("P", DriftSpec(L=0.1),
            DriftSpec(L=0.2); x_pitch=1e-3), T)
        function late_error(series)
            x = deepcopy(series)
            x[4].pz[1] += 4096 * eps(maximum(abs, x[4].pz))
            return x
        end
        late = O._rounding_read("pitch", pitched, T; turns=4, cuda_series=late_error)
        @test any(s -> occursin("4 turns", s) && occursin("CPU against CUDA pz", s), late.violations)
        @test !any(s -> occursin("G NOT JUDGED", s), late.named)
    end
end

@testset "Declaration reports use the rounding reader's significant digits" begin
    for T in (Float32, Float64)
        ratio = T(1.0001)
        q = T(68.8123)
        witness = (; ratio, arm="CPU", coordinate=:px, turn=2, envX=T(.00456), ulps=q)
        key = ("example",:exact)
        inside, outside = (label="inside",), (label="outside",)
        text = rounding_declaration_line(T, first(key), inside, (;witness), outside)
        @test occursin("inside at 1.0 of C_A(P)", text)
        @test occursin("envX 0.0046)", text)
        bound = rounding_bound_line(T, key, Dict(key=>512), 512, q, "inside px")
        @test occursin("rule's 512 from 68.8 ulps", bound)
        @test isempty(Octopus._rounding_declaration_problems(
            Octopus.DeclaredClass("example", (:px,), (nothing,nothing), (512,512), 3, ("sample",), "test"),
            witness; open_rows=Dict("sample"=>"open")))
    end
end

@testset "Survival search, placed line and empty reference in Float64" begin
    rounding_suite_survival(Float64)
end
