# ---------------------------------------------------------------------------
# CUDA infrastructure and cross-cutting parity: the elementwise walker,
# launch configuration and thread caps, lost-particle masking, aperture and
# solenoid parity. Peeled from `legacy.jl` on 2026-12-05 by
# `test/move_testsets.jl` for stage 2 of the parallel gate (owner decision 2
# of docs/history/owner_decisions_2026_12_05.md). Selectable alone through
# `only=cuda`.
# ---------------------------------------------------------------------------

@testset "The CUDA elementwise walker has one implementation and the contextless LumpedRad route runs the fused kernel (F-102, F-104)" begin
    # 2026-10-18 audit F-102 (U20-3) and F-104 (U20-5); fix batch 4b, unit TR. Two dead or
    # duplicated copies of the CUDA tracking route lived beside the live one: a second,
    # uncalled walker `_track_line_elementwise!` / `_flush_cuda_fused_segment!` (eleven
    # methods, 0 call sites, semantics that disagreed with `_track_cuda_policy_elementwise!`:
    # it dropped the context for a lifted element and flattened a nested tuple without a
    # flush), and a third copy of the grid-stride loop, `cuda_track_lumped_rad_kernel!`,
    # behind the deprecated `track!(rep, ::LumpedRad, turns, CUDABackend)`, with its own
    # context (no `index_offset`) and a hand-spelled `:auto` block rule
    # `min(cld(N, threads), 256)` that three strong-beam launch sites spelled again. Both
    # are gone: the deprecated entry takes the ONE deprecated route (`track!(rep, elems,
    # turns, CUDABackend)` of phase6d_track.jl), which builds its context once and fuses
    # the element -- measured bitwise equal to the removed kernel on 4096 particles, 3
    # turns (result/fix_batch4_2026_10_22/probes/TR/probe_cuda_f104_red.log) -- and the
    # per-element launch sites resolve `:auto` through `_cuda_resolve_coverage_blocks`,
    # the receipt naming the rule. The symbols stay absent (a dead twin of a routing
    # walker is where the next routing fix lands on the wrong function), and the cap rule
    # is spelled once in src/track. The deprecated entry itself, the backend-tag `track!`, was
    # removed in the API cleanup (owner decision 6, 2026-12-05) and is refused by name; the route
    # it took, the contextless resolved-policy `track!` inside the policy's scope, is called here
    # directly, exactly as the removed method called it.
    for sym in (:_track_line_elementwise!, :_flush_cuda_fused_segment!, :cuda_track_lumped_rad_kernel!)
        @testset let symbol = sym
            @test !isdefined(Octopus, sym)
        end
    end
    # Every `min(cld(` in the CODE of src/track (comment lines may quote the retired
    # spelling) sits inside one of the two block rules of phase6d_track.jl (the fused
    # route's occupancy rule, the coverage arithmetic `_cuda_coverage_blocks` that the
    # per-element rule `_cuda_resolve_coverage_blocks` calls since plan step 5b); the
    # enclosing `function` line is found by scanning back from the match.
    track_dir = joinpath(pkgdir(Octopus), "src", "track")
    resolvers = ("_cuda_fused_occupancy_blocks", "function _cuda_coverage_blocks")
    cap_sites = Tuple{String,Int,String}[]
    for file in filter(f -> endswith(f, ".jl"), readdir(track_dir))
        lines = readlines(joinpath(track_dir, file))
        for (i, line) in enumerate(lines)
            occursin("min(cld(", line) || continue
            startswith(lstrip(line), "#") && continue
            k = findlast(j -> startswith(lstrip(lines[j]), "function "), 1:i)
            push!(cap_sites, (file, i, k === nothing ? "" : strip(lines[k])))
        end
    end
    @testset let sites = cap_sites
        @test length(cap_sites) == length(resolvers)
        @test all(any(occursin(r, site[3]) for r in resolvers) for site in cap_sites)
    end
    auto64 = Octopus.ResolvedCUDAExecutionPolicy(0, 64, :auto)
    @test Octopus._cuda_resolve_coverage_blocks(auto64, 4096) == cld(4096, 64) == 64
    @test Octopus._cuda_resolve_coverage_blocks(auto64, 100_000) == Octopus._CUDA_COVERAGE_BLOCK_CAP == 256
    @test Octopus._cuda_resolve_coverage_blocks(auto64, 0) == 0
    @test Octopus._cuda_resolve_coverage_blocks(Octopus.ResolvedCUDAExecutionPolicy(0, 64, 5), 100_000) == 5
    @test Octopus._cuda_blocks_resolved_by(auto64) === :particle_coverage
    @test Octopus._cuda_blocks_resolved_by(Octopus.ResolvedCUDAExecutionPolicy(0, 64, 5)) === :explicit
    if CUDA_TESTS_ACTIVE
        CU = Octopus.CUDA
        set_global_rng!(seed=777, method=:philox)
        rad = compile_runtime(LumpedRadSpec(damping_turns=(20.0, 25.0, 30.0), beta=(0.7, 0.9, 1.1),
                                            alpha=(0.2, -0.1, 0.05), emit=(1.2e-3, 0.8e-3, 2.0e-3) .^ 2 ./ (0.7, 0.9, 1.1),
                                            rng_id=0x1234))
        n = 4096
        gdev() = begin
            s(scale, phase) = CU.CuArray([scale * sin(0.7 * i + phase) for i in 1:n])
            Phase6DRep(s(1e-4, 0.0), s(1e-5, 0.3), s(1e-4, 0.9), s(1e-5, 1.2), s(1e-3, 2.1), s(1e-4, 2.5))
        end
        receipts(f) = begin
            audit = ExecutionAudit()
            rep = gdev()
            with_execution_audit(audit) do
                f(rep)
                CU.synchronize()
            end
            return rep, execution_receipts(audit)
        end
        host(r) = map(Array, coordinate_arrays(r))
        # The contextless route records the fused launch, one per turn, and no other launch.
        contextless(rep) = begin
            pol = Octopus.ResolvedCUDAExecutionPolicy(CU.deviceid(CU.device(rep.x)), 256, 256)
            Octopus._with_execution_policy(() -> track!(rep, rad, 3, pol), pol)
        end
        dep, dep_r = receipts(contextless)
        fused_r = filter(r -> r.consumer === :cuda_fused_launch, dep_r)
        @test length(fused_r) == 3
        @test all(r -> r.values.threads == 256 && r.values.blocks == 256 && r.values.particles == n, fused_r)
        @test all(r -> r.consumer in (:cuda_device, :cuda_fused_launch), dep_r)
        # And it tracks the same BITS as the live keyword route over the same one-element
        # tuple (the walker fuses `(rad,)`, so the two launch the same compiled kernel), and
        # sits within the fused kernel's rounding of the host reference: the bare-element
        # kernel `track!(rep, rad, 3; policy=...)` is a different compiled kernel whose FMA
        # contraction parts 1 to 2 ulps of scale in px, py, pz from the tuple kernel, and
        # either device kernel parts 1 to 2 ulps of scale from the host (measured on these
        # 4096 particles, result/fix_batch4_2026_10_22/probes/TR/probe_cuda_routes_agreement.log);
        # the bound is the guide's rule, the measurement times four rounded up to a power of
        # two: 8 ulps of each coordinate's scale.
        live, _ = receipts(rep -> track!(rep, (rad,), 3; policy=CUDAExecutionPolicy(
            launch=CUDALaunchConfig(threads=256, blocks=256))))
        @test all(a == b for (a, b) in zip(host(dep), host(live)))
        ref = Phase6DRep(map(Array, coordinate_arrays(gdev()))...)
        for turn in 1:3
            ctx = with_turn(TrackingContext(), Int64(turn - 1))
            for i in 1:n
                ref[i] = Octopus._track_lumped_rad_context(rad.method, rad, ctx, i, ref[i]...)
            end
        end
        ulps_of_scale(a, b) = maximum(abs.(a .- b)) / eps(maximum(abs, b))
        @test all(ulps_of_scale(a, b) <= 8 for (a, b) in zip(host(dep), coordinate_arrays(ref)))
        # The per-element strong-beam launch names the rule that resolved its blocks.
        thin = compile_runtime(GaussianStrongBeamSpec(kbb=1.0e-8, beta=(1.0, 1.0), sigma=(1.0e-4, 1.0e-4), ns=1))
        for (launch, blocks, rule) in ((CUDALaunchConfig(threads=64, blocks=:auto), 64, :particle_coverage),
                                       (CUDALaunchConfig(threads=64, blocks=5), 5, :explicit))
            _, r = receipts(rep -> track!(rep, thin, 1; policy=CUDAExecutionPolicy(launch=launch)))
            ws = only(filter(x -> x.consumer === :cuda_weak_strong_launch, r))
            @testset let launch = launch
                @test ws.values.blocks == blocks && ws.values.resolved_by === rule
            end
        end
    else
        @test_skip "CUDA device not available: the contextless LumpedRad route and the per-element launch receipts are not checked"
    end
end
@testset "The strong-strong launch resolves blocks=:auto through the one coverage rule" begin
    # Plan step 4 (owner decision 18; fix batch 4b's lead TR): `_active_cuda_launch`
    # (src/policies/Policies.jl), the strong-strong kernels' launch, spelled the
    # `:auto` block rule by hand -- `min(cld(nitems, threads), 256)` and its own
    # `blocks isa Int` test for `resolved_by` -- beside the one function the
    # per-element launches call (`_cuda_resolve_coverage_blocks`, phase6d_track.jl),
    # and the walker above scanned src/track only, so nothing tied the copy to the
    # rule. It calls the rule now. (1) SOURCE, through the parser over the whole of
    # src/: every `<policy>.blocks isa Int` (the explicit-or-:auto test) and every
    # `min(cld(n, <policy>.threads), cap)` (the coverage arithmetic on a policy's
    # threads) sits inside one of the three block resolvers, and
    # `_active_cuda_launch` calls the coverage rule and its `resolved_by` twin.
    resolvers = (:_cuda_resolve_coverage_blocks, :_cuda_blocks_resolved_by, :_cuda_resolve_fused_blocks)
    field_of(ex, name) = ex isa Expr && ex.head === :. && ex.args[2] == QuoteNode(name)
    rule_sites = _src_expr_sites(_src_jl_files()) do ex
        ex.head === :call || return false
        explicit_test = ex.args[1] === :isa && length(ex.args) == 3 && field_of(ex.args[2], :blocks)
        coverage = ex.args[1] === :min && length(ex.args) == 3 && ex.args[2] isa Expr &&
                   ex.args[2].head === :call && ex.args[2].args[1] === :cld &&
                   length(ex.args[2].args) == 3 && field_of(ex.args[2].args[3], :threads)
        explicit_test || coverage
    end
    stray = ["$(s.file):$(s.line) in $(s.func)" for s in rule_sites if !(s.func in resolvers)]
    @testset let stray_block_rules = stray
        @test isempty(stray)
    end
    @test Set(s.func for s in rule_sites) == Set(resolvers)   # the scan sees the rule it protects
    launch_calls = Set(_callee_name(s.expr.args[1]) for s in _src_expr_sites(
        ex -> ex.head === :call, [joinpath(pkgdir(Octopus), "src", "policies", "Policies.jl")])
        if s.func === :_active_cuda_launch)
    @test :_cuda_resolve_coverage_blocks in launch_calls
    @test :_cuda_blocks_resolved_by in launch_calls
    # (2) BEHAVIOUR, on every machine (the launch is host code): for every
    # geometry the two consumers agree, the strong-strong launch adding only its
    # zero-item floor of one block, and the receipt names the rule's own verdict.
    for threads in (32, 64, 256), blocks in (:auto, 1, 7), n in (0, 1, 31, 4096, 10^6)
        policy = Octopus.ResolvedCUDAExecutionPolicy(0, threads, blocks)
        launched = Ref{Any}(nothing)
        audit = Octopus.with_execution_audit() do
            launched[] = Octopus._with_resolved_policy(() -> Octopus._active_cuda_launch(n), policy)
        end
        got = launched[]
        r = only(filter(x -> x.consumer === :cuda_strong_strong_launch, Octopus.execution_receipts(audit)))
        @testset let threads = threads, blocks = blocks, items = n
            @test got.threads == threads
            @test got.blocks == max(Octopus._cuda_resolve_coverage_blocks(policy, n), 1)
            @test r.values.blocks == got.blocks
            @test r.values.resolved_by === Octopus._cuda_blocks_resolved_by(policy)
        end
    end
end
@testset "Every coverage-capped block count in src/ comes from one function (plan step 5b)" begin
    # Plan step 4's lead A1-5: the CUDA moment observer (`_cuda_moment_workspace!`,
    # BeamObservers.jl) and the soft-Gaussian moment launch
    # (`_cuda_gaussian_moment_launch`, pic_cuda.jl) are fixed-geometry reductions
    # that read no policy, and each spelled the coverage rule and its cap by hand,
    # `max(min(cld(n, threads), 256), 1)`, beside the named
    # `_CUDA_COVERAGE_BLOCK_CAP` the policy rule uses; the policy-rule tripwire
    # above sees only `min(cld(n, <policy>.threads), cap)`. The arithmetic is ONE
    # function now, `_cuda_coverage_blocks` (phase6d_track.jl), which the policy
    # rule calls too. Through the parser over the whole of src/: every
    # `min(cld(a, b), cap)` whose cap is an integer literal or the named cap sits
    # in that function (the scan must see it), and the three consumers call it.
    capped_sites(files) = _src_expr_sites(files) do ex
        ex.head === :call && ex.args[1] === :min && length(ex.args) == 3 &&
            ex.args[2] isa Expr && ex.args[2].head === :call && ex.args[2].args[1] === :cld &&
            (ex.args[3] isa Integer || ex.args[3] === :_CUDA_COVERAGE_BLOCK_CAP)
    end
    sites = capped_sites(_src_jl_files())
    stray = ["$(x.file):$(x.line) in $(x.func)" for x in sites if x.func !== :_cuda_coverage_blocks]
    @testset let hand_spelled_caps = stray
        @test isempty(stray)
    end
    @test Set(x.func for x in sites) == Set([:_cuda_coverage_blocks])   # the scan sees the rule
    callers = Set(x.func for x in _src_expr_sites(_src_jl_files()) do ex
                      ex.head === :call && _callee_name(ex.args[1]) === :_cuda_coverage_blocks
                  end)
    @testset let callers = callers
        @test callers >= Set([:_cuda_moment_workspace!, :_cuda_gaussian_moment_launch,
                              :_cuda_resolve_coverage_blocks])
    end
    # behaviour, host code on every machine: the cap, the zero-item count, and the
    # policy rule agreeing with the arithmetic it calls
    @test Octopus._cuda_coverage_blocks(10^6, 256) == Octopus._CUDA_COVERAGE_BLOCK_CAP
    @test Octopus._cuda_coverage_blocks(4096, 64) == 64 && Octopus._cuda_coverage_blocks(0, 256) == 0
    for threads in (32, 256), n in (0, 1, 4096, 10^6)
        auto = Octopus.ResolvedCUDAExecutionPolicy(0, threads, :auto)
        @test Octopus._cuda_resolve_coverage_blocks(auto, n) == Octopus._cuda_coverage_blocks(n, threads)
    end
    if CUDA_TESTS_ACTIVE
        # the moment launch the soft-Gaussian kernels run, and its receipt
        for n in (0, 1, 10^6)
            launch = Octopus._cuda_gaussian_moment_launch(n)
            @test launch.threads == 256 && launch.blocks == max(Octopus._cuda_coverage_blocks(n, 256), 1)
        end
    else
        @test_skip "CUDA device not available: the moment launches' block counts are checked through the parser only"
    end
end
@testset "The CUDA deposit-method code is derived from the one deposit-method tuple" begin
    # Plan step 4 (owner decision 18; fix batch 3 unit E, section 7): eighteen CUDA
    # launch sites (fifteen in pic_cuda.jl, three in gaussian_pic_cuda.jl) encoded
    # the deposit method by hand, `Symbol(solver.deposit_method) == :CIC ? Int32(1)
    # : Int32(2)`, and the kernels decoded it by hand, `method_code == 1`, while
    # `_PIC_DEPOSIT_METHODS` (interface.jl, F-21/F-25) fed only the validators and
    # the messages: a reordered or extended tuple would have kept every refusal
    # right and handed a kernel the wrong stencil. The code is now the method's
    # position in the tuple, through `_pic_deposit_code`, and the kernels compare
    # against `_PIC_DEPOSIT_CODE_CIC`, derived from the same function.
    # (1) SOURCE, through the parser over src/: no ternary maps a deposit method
    #     to an Int32 literal, no comparison decodes `method_code` against a
    #     literal, and every `method_code = ...` launch site takes its value from
    #     `_pic_deposit_code` (the census counts them, so the scan cannot pass by
    #     finding nothing).
    is_lit(x) = x isa Integer || (x isa Expr && x.head === :call && x.args[1] === :Int32 &&
                                  length(x.args) == 2 && x.args[2] isa Integer)
    names_method(x) = x isa QuoteNode && x.value in Octopus._PIC_DEPOSIT_METHODS
    files = _src_jl_files()
    hand_encodings = _src_expr_sites(files) do ex
        ex.head === :if && length(ex.args) == 3 && is_lit(ex.args[2]) && is_lit(ex.args[3]) &&
            ex.args[1] isa Expr && ex.args[1].head === :call && ex.args[1].args[1] in (:(==), :(===)) &&
            any(names_method, ex.args[1].args[2:end])
    end
    hand_decodes = _src_expr_sites(files) do ex
        ex.head === :call && ex.args[1] in (:(==), :(===), :(!=)) && length(ex.args) == 3 &&
            :method_code in ex.args[2:3] && any(is_lit, ex.args[2:3])
    end
    @testset let hand_encodings = ["$(s.file):$(s.line) in $(s.func)" for s in hand_encodings],
                 hand_decodes = ["$(s.file):$(s.line) in $(s.func)" for s in hand_decodes]
        @test isempty(hand_encodings)
        @test isempty(hand_decodes)
    end
    code_sites = _src_expr_sites(ex -> ex.head === :(=) && ex.args[1] === :method_code,
                                 _src_jl_files(joinpath("src", "tasks", "strongstrong")))
    @test length(code_sites) >= 18
    underived = ["$(s.file):$(s.line) in $(s.func)" for s in code_sites
                 if !(s.expr.args[2] isa Expr && s.expr.args[2].head === :call &&
                      _callee_name(s.expr.args[2].args[1]) === :_pic_deposit_code)]
    @testset let underived = underived
        @test isempty(underived)
    end
    # (2) The values are the kernels' ABI and did not move: CIC 1, TSC 2, an
    #     isbits Int32 computed without allocating; an unknown method is refused.
    @test Octopus._pic_deposit_code.(Octopus._PIC_DEPOSIT_METHODS) == ntuple(Int32, length(Octopus._PIC_DEPOSIT_METHODS))
    @test Octopus._pic_deposit_code(:CIC) === Int32(1) && Octopus._pic_deposit_code(:TSC) === Int32(2)
    @test Octopus._PIC_DEPOSIT_CODE_CIC === Octopus._pic_deposit_code(:CIC)
    @test isbits(Octopus._PIC_DEPOSIT_CODE_CIC)
    Octopus._pic_deposit_code(:TSC)
    @test least_allocated(() -> Octopus._pic_deposit_code(:TSC)) == 0
    @test_throws ArgumentError Octopus._pic_deposit_code(:NGP)
end
@testset "The CUDA Green-kernel code is derived from the one green-type tuple (plan step 5)" begin
    # Plan step 5 (the leftovers row's item d, the deposit codes' class): the two
    # CUDA Green launch sites (`_cuda_pic_build_green_fft`,
    # `_cuda_pic_build_wavefront_green_fft!`) encoded the kernel by hand,
    # `Symbol(solver.green_type) == :integrated ? Int32(1) : Int32(2)`, the two
    # kernels (`_cuda_pic_green_kernel!`, `_cuda_pic_green_stack_kernel!`) decoded
    # it by hand, `green_code == Int32(1)`, and the constructor and
    # `_validate_pic_solver` each spelled the list `(:integrated, :standard,
    # :lattice)`. The list is `_PIC_GREEN_TYPES` (interface.jl), the code its
    # position through `_pic_green_code`, the decode `_PIC_GREEN_CODE_INTEGRATED`.
    # (1) SOURCE, through the parser over src/: no ternary maps a green type to
    #     an Int32 literal, no comparison decodes `green_code` against a literal,
    #     every `green_code = ...` site takes its value from `_pic_green_code`
    #     (the census counts them, so the scan cannot pass by finding nothing),
    #     and no membership test spells the list.
    is_lit(x) = x isa Integer || (x isa Expr && x.head === :call && x.args[1] === :Int32 &&
                                  length(x.args) == 2 && x.args[2] isa Integer)
    names_green(x) = x isa QuoteNode && x.value in Octopus._PIC_GREEN_TYPES
    files = _src_jl_files()
    hand_encodings = _src_expr_sites(files) do ex
        ex.head === :if && length(ex.args) == 3 && is_lit(ex.args[2]) && is_lit(ex.args[3]) &&
            ex.args[1] isa Expr && ex.args[1].head === :call && ex.args[1].args[1] in (:(==), :(===)) &&
            any(names_green, ex.args[1].args[2:end])
    end
    hand_decodes = _src_expr_sites(files) do ex
        ex.head === :call && ex.args[1] in (:(==), :(===), :(!=)) && length(ex.args) == 3 &&
            :green_code in ex.args[2:3] && any(is_lit, ex.args[2:3])
    end
    hand_lists = _src_expr_sites(files) do ex
        ex.head === :tuple && length(ex.args) >= 2 && all(names_green, ex.args)
    end
    @testset let hand_encodings = ["$(s.file):$(s.line) in $(s.func)" for s in hand_encodings],
                 hand_decodes = ["$(s.file):$(s.line) in $(s.func)" for s in hand_decodes],
                 hand_lists = ["$(s.file):$(s.line) in $(s.func)" for s in hand_lists]
        @test isempty(hand_encodings)
        @test isempty(hand_decodes)
        # the one literal is the definition itself (a `const`, outside any function)
        @test length(hand_lists) == 1
    end
    @test all(s -> s.file == joinpath("src", "tasks", "strongstrong", "interface.jl") && s.func === nothing,
              hand_lists)
    code_sites = _src_expr_sites(ex -> ex.head === :(=) && ex.args[1] === :green_code,
                                 _src_jl_files(joinpath("src", "tasks", "strongstrong")))
    @test length(code_sites) >= 2
    underived = ["$(s.file):$(s.line) in $(s.func)" for s in code_sites
                 if !(s.expr.args[2] isa Expr && s.expr.args[2].head === :call &&
                      _callee_name(s.expr.args[2].args[1]) === :_pic_green_code)]
    @testset let underived = underived
        @test isempty(underived)
    end
    # The two refusals read the tuple (the census of membership tests against it).
    readers = _src_expr_sites(files) do ex
        ex.head === :call && ex.args[1] === :in && length(ex.args) == 3 && ex.args[3] === :_PIC_GREEN_TYPES
    end
    # (the constructor `PICPoissonSolver{T}(; ...)` is a curly signature, which the
    # walker names `nothing`; its site is held by file)
    @test any(s -> s.func === :_validate_pic_solver, readers)
    @test any(s -> s.file == joinpath("src", "tasks", "strongstrong", "interface.jl"), readers)
    # (2) The values are the kernels' ABI and did not move: integrated 1,
    #     standard 2 (lattice 3 never reaches a kernel), an isbits Int32 computed
    #     without allocating; an unknown kernel is refused, here and by the
    #     constructor naming the tuple.
    @test Octopus._pic_green_code.(Octopus._PIC_GREEN_TYPES) == ntuple(Int32, length(Octopus._PIC_GREEN_TYPES))
    @test Octopus._pic_green_code(:integrated) === Int32(1) && Octopus._pic_green_code(:standard) === Int32(2)
    @test Octopus._PIC_GREEN_CODE_INTEGRATED === Octopus._pic_green_code(:integrated)
    @test isbits(Octopus._PIC_GREEN_CODE_INTEGRATED)
    Octopus._pic_green_code(:standard)
    @test least_allocated(() -> Octopus._pic_green_code(:standard)) == 0
    @test_throws ArgumentError Octopus._pic_green_code(:lattice2)
    err = try PICPoissonSolver(green_type=:lattice2); nothing catch e; e end
    @test err isa ArgumentError && occursin(":integrated or :standard or :lattice", err.msg)
end
@testset "CUDA surveyed cavity matches CPU within the generic rounding rule G, and its dead cavity leaves five coordinates untouched" begin
    # The slip-corrected kick is a new branch reachable from the fused CUDA
    # kernels (AGENTS.md: every branch must compile as device IR), and the
    # backend-consistency validation compiles its cavity BARE, so without
    # this pin the surveyed branch would never build as device code in the
    # suite. WHAT THE PIN MAY CLAIM IS DERIVED, not observed: the RF kick's pz
    # goes through `sin` on each backend's libm and its z through the kicked
    # velocity, the drift's `x + px/ps0 L` fuses on the device, and the
    # coupling row `z - 0.2 C pz` of the Linear6D fuses too, so z and pz may
    # part in the last bits and the one-pass comparison is G, the rounding
    # policy's generic rule (CPU against CUDA within 32 x max(envT, 1) ulps of
    # each coordinate's scale, envT measured on the same line; the line's
    # per-kind class until the rounding simplification batch; fix I of the
    # 2026-10-16 crab-noise neighbour audit), not `===`. This testset was titled "bit for bit"
    # and pinned the first pass bitwise: true of z alone, by the fixture (one
    # particle starting with every momentum zero, so the fused coupling row
    # is exact), and of pz only until the kick's `sin` parts the backends
    # (1 ulp from the third turn; unit G's finding, 2026-10-16) -- a pin
    # written by observation. The 64-turn run keeps its own derived bound of
    # 16 ulp: a 1-ulp step per kick accumulating as a random walk over 64
    # turns stays within sqrt(64) = 8 ulp, doubled; a wrong slip constant
    # moves z by the shift itself, C (beta/beta0 - 1) ~ 1e-5, which is 1e14
    # ulp. The 16 is a per-particle ulp distance on the one tracked particle,
    # whose z and pz are far from zero, so it coincides with ulps of scale;
    # G judges the 64-turn run too.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        C = 100.0
        m = [1.0 0 0 0 0 0; 0 1.0 0 0 0 0; 0 0 1.0 0 0 0; 0 0 0 1.0 0 0;
             0 0 0 0 1.0 -0.2*C; 0 0 0 0 0 1.0]
        specs = (DriftSpec(L=C), Linear6DSpec(matrix=m),
                 ThinRFCavitySpec(2.99792458e6; voltage=1.0e6, e0=2.5e9,
                                  mc2=PMASS_EV))
        input() = Phase6DRep([0.0], [0.0], [0.0], [0.0], [1.0e-3], [0.0])
        function zrun(arr, specs)
            t = TrackingTask(specs)
            rep = Phase6DRep(arr([0.0]), arr([0.0]), arr([0.0]), arr([0.0]),
                             arr([1.0e-3]), arr([0.0]))
            execute!(t, rep; turns=1)
            first = (Array(rep.z)[1], Array(rep.pz)[1])
            for _ in 2:64
                execute!(t, rep; turns=1)
            end
            return first, (Array(rep.z)[1], Array(rep.pz)[1])
        end
        ulps(a, b) = abs(a - b) / eps(max(abs(a), abs(b)))
        # G on one pass and on the 64-turn run, from the test's own arms (`rounding_g_on_runs`, envT measured on the
        # same line and turns): the arms' coordinates as 1-particle beams
        as_rep(t) = Phase6DRep([0.0], [0.0], [0.0], [0.0], [t[1]], [t[2]])
        g_of(specs, first_or_run, turns) = rounding_g_on_runs(specs, input(), as_rep(first_or_run[1]), as_rep(first_or_run[2]);
                                                              turns=turns, label="the surveyed cavity's ring")
        first_cpu, run_cpu = zrun(identity, specs)
        first_gpu, run_gpu = zrun(Octopus.CUDA.CuArray, specs)
        for (turns, pair) in ((1, (first_cpu, first_gpu)), (64, (run_cpu, run_gpu)))
            g = g_of(specs, pair, turns)
            @testset let turns = turns, g_summary = g.summary
                @test g.judged && isempty(g.violations)
            end
        end
        @testset let z_ulp = ulps(run_cpu[1], run_gpu[1]), pz_ulp = ulps(run_cpu[2], run_gpu[2])
            @test z_ulp <= 16
            @test pz_ulp <= 16
        end
        # The surveyed cavity at ZERO voltage (F-91, fix batch 2026-10-19): the
        # same ring with its voltage on a cavity at s = 30 m and a dead one at
        # s = 100 m, so the second compiles survey-bound (ds_turn = 70) and its
        # kick is the slip shift alone -- the branch order the fix changed,
        # compiled here as device IR (the fused launch refuses an InvalidIRError)
        # and held to G on one pass and to the live ring's 64-turn bound: the
        # dead cavity writes z once more per turn, by
        # an ulp of a shift (70 m x 0.14 x 2e-6 of momentum amplitude, 2e-5)
        # that is a few per cent of z's ulp, so the random walk's 16 stands.
        # The dead cavity is read off the task-compiled line, not the bare one:
        # on the CPU it leaves x, px, y, py and pz bitwise (its slip writes z
        # alone), a structural claim the rounding files' untouched check makes
        # on every instance from the exact map.
        specs_off = (DriftSpec(L=30.0),
                     ThinRFCavitySpec(2.99792458e6; voltage=1.0e6, e0=2.5e9, mc2=PMASS_EV),
                     DriftSpec(L=70.0), Linear6DSpec(matrix=m),
                     ThinRFCavitySpec(2.99792458e6; voltage=0.0, e0=2.5e9, mc2=PMASS_EV))
        line_off = Octopus._physics_line(Octopus._runtime_entries(TrackingTask(specs_off)))
        cav_off = line_off[end]
        @test cav_off isa Octopus.ThinRFCavity && iszero(cav_off.strength) && cav_off.ds_turn == 70.0
        let spread = Octopus._contract_default_initial_rep(400, Float64), dead = Octopus._rounding_host(spread)
            track!(dead, (cav_off,), 1; policy=CPUThreadsExecutionPolicy())
            @test all(isequal(coordinate_arrays(dead)[k], coordinate_arrays(spread)[k]) for k in (1, 2, 3, 4, 6))
            @test coordinate_arrays(dead)[5] != coordinate_arrays(spread)[5]           # the slip moves z
        end
        first_cpu_off, run_cpu_off = zrun(identity, specs_off)
        first_gpu_off, run_gpu_off = zrun(Octopus.CUDA.CuArray, specs_off)
        let g = g_of(specs_off, (first_cpu_off, first_gpu_off), 1)
            @testset let g_summary = g.summary
                @test g.judged && isempty(g.violations)
            end
        end
        @testset let z_ulp = ulps(run_cpu_off[1], run_gpu_off[1]), pz_ulp = ulps(run_cpu_off[2], run_gpu_off[2])
            @test z_ulp <= 16
            @test pz_ulp <= 16
        end
    else
        @test_broken false      # visible in the summary, unlike a silent skip
    end
end
@testset "CUDA tracks a wrapped strong beam elementwise and matches CPU within the generic rounding rule G" begin
    # Fix M, 2026-10-18, the todo row "Misaligned strong beam on CUDA is a
    # `KernelError`" (found 2026-10-12 in the turn-modulation review). A strong
    # beam is lifted out of the fused CUDA launch by `_requires_cuda_elementwise`
    # because the MUTABLE element cannot cross to the device; the predicate had
    # no wrapper method, so a beam behind a misalignment, a design roll, a
    # turn-modulation wrap or a kept-whole sub-line answered the generic
    # `false`, reached the fused launch as a kernel argument and failed it
    # (`KernelError: passing non-bitstype argument`) through bare `track!` and
    # through `execute!` alike -- on every wrapped shape below, while the bare
    # beam beside it tracked (measured on the unfixed tree 2026-10-18). Now the
    # four wrappers forward the predicate in both of its forms, a lifted
    # `CompositeLine` is walked member by member under the same context, and a
    # lifted frame or turn-modulation wrapper launches the whole wrapper with
    # the beams inside it as isbits device views
    # (`_track_cuda_wrapped_strong_beam!`, src/track/strong_beam_track.jl).
    # WHAT THE PIN MAY CLAIM IS DERIVED, not observed: each shape's CPU/CUDA
    # comparison is held to G, the rounding policy's generic rule, on its own
    # runs (`rounding_g_on_runs`, the element contract's one implementation:
    # CPU against CUDA within 32 x max(envT, 1) ulps of each coordinate's
    # scale, envT measured on the same line, turns and draws), as the
    # backend-consistency script holds every instance of the rounding set
    # (until the rounding simplification batch, each shape's per-kind class).
    # Every shape is JUDGED: since one w(z) serves both backends (the batch's
    # unit U3) no strong beam declares a CPU-CUDA bound, so no shape is a line
    # holding a member so declared (which G would name NOT JUDGED, the owner's
    # answer 15 of 2026-12-11), the elliptic beam between drifts included.
    eye = (1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0)
    # The thin kind's own wrapped route (its public constructor was removed in the API cleanup:
    # the internal builder), the Gaussian in its self-contained form.
    elliptic(; kw...) = Octopus._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.82, 0.075),
                                                       alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6), kw...)
    round_beam(; kw...) = Octopus._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(1.0, 1.0),
                                                         sigma=(1.0e-4, 1.0e-4), kw...)
    sliced(; kw...) = GaussianStrongBeamSpec(kbb=1.0e-8, klum=1.0, beta=(0.82, 0.075), alpha=(0.01, -0.02),
                                             sigma=(110.0e-6, 12.0e-6), ns=3, sigz=7.0e-3,
                                             slice_method=:equal_area; kw...)
    # A kernel in a line or a task is refused since the API cleanup (the owner's ruling of 2026-12-05): there
    # the shapes place it as a one-slice Gaussian, bit for bit the kernel; bare `track!` keeps the kernel.
    one_slice(kernel; kw...) = GaussianStrongBeamSpec(; thin=kernel, ns=1, kw...)
    ctx0 = Octopus.TrackingContext()
    beam = compile_runtime(elliptic())
    drift = compile_runtime(DriftSpec(L=0.5))
    rad = compile_runtime(LumpedRadSpec(damping_turns=(1000.0, 1000.0, 500.0),
                                        emit=(1.0e-4, 8.0e-5, 1.0e-2) .^ 2))
    # (a) The predicate forwards through every wrapper, by name, in BOTH forms.
    # The two forms differ for `LumpedRad` (true contextless, so a context is
    # built; false with one, so it fuses), and a wrapper must carry that
    # asymmetry rather than answer the contextless form for both.
    @test Octopus._requires_cuda_elementwise(rad) && !Octopus._requires_cuda_elementwise(rad, ctx0)
    wraps = (("MisalignedElement", inner -> Octopus.MisalignedElement(inner, eye, (0.0, 0.0, 0.0), eye, (0.0, 0.0, 0.0))),
             ("RefTilted", inner -> Octopus.RefTilted(inner, 1.0, 0.0)),
             ("TurnModulated", inner -> TurnModulated(inner,inner,Octopus._TurnCell(inner,nothing))),
             ("CompositeLine", inner -> Octopus.CompositeLine((drift, inner, drift))))
    for (name, wrap) in wraps
        @testset let wrapper = name
            @test Octopus._requires_cuda_elementwise(wrap(beam))
            @test Octopus._requires_cuda_elementwise(wrap(beam), ctx0)
            @test !Octopus._requires_cuda_elementwise(wrap(drift))
            @test !Octopus._requires_cuda_elementwise(wrap(drift), ctx0)
            @test Octopus._requires_cuda_elementwise(wrap(rad))
            @test !Octopus._requires_cuda_elementwise(wrap(rad), ctx0)
            @test Octopus._requires_cuda_elementwise(wrap(wrap(beam)), ctx0)      # nested
        end
    end
    # The walk is in the wrapper-walk tripwire's single source ("Turn
    # modulation: rules, wrapper and the pure hook", test 7), so a fifth wrapper
    # without a forward fails there by name.
    @test occursin("(Octopus._requires_cuda_elementwise, 1)",
                   _suite_text())
    if CUDA_TESTS_ACTIVE
        CU = Octopus.CUDA
        base = Octopus._contract_default_initial_rep(Octopus._CROSS_BACKEND_SUITE_PARTICLES, Float64)   # a measured count
        hostrep() = Phase6DRep((copy(a) for a in coordinate_arrays(base))...)
        devrep() = Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(base))...)
        coords(rep) = Tuple(Array(a) for a in coordinate_arrays(rep))
        bitwise(ra, rb) = all(all(a .=== b) for (a, b) in zip(coords(ra), coords(rb)))
        # The point's RNG state is part of the point (plan step 7): every run here draws at it.
        point_rng = Octopus._cross_backend_point_rng()
        at_point_rng!() = set_global_rng!(seed=point_rng.seed, method=point_rng.method)
        function tracked(spec, policy, turns)
            rep = policy isa CUDAExecutionPolicy ? devrep() : hostrep()
            at_point_rng!()
            audit = ExecutionAudit()
            with_execution_audit(audit) do
                execute!(TrackingTask((spec,); policy=policy), rep; turns=turns)
            end
            CU.synchronize()
            return rep, audit
        end
        # (b) The defect: every wrapped shape launches through bare `track!`
        # (the call that threw) and through `execute!`, and three turns on
        # both backends from the same state agree within the shape's declared
        # class. The receipt names the route the run took: the wrapped kernel
        # per turn, with the wrapper and its beam count, for a frame wrapper;
        # the bare thin launch for the sub-line walked member by member.
        shapes = (("misaligned one-slice", one_slice(elliptic(); x_offset=1.0e-4), Octopus.MisalignedElement),
                  ("misaligned sliced", sliced(x_offset=1.0e-4), Octopus.MisalignedElement),
                  ("ref-tilted one-slice", one_slice(elliptic(); ref_tilt=0.3), Octopus.RefTilted),
                  ("sub-line, round beam between drifts",
                   Octopus._cross_backend_strong_beam_line(:round_between_drifts), Octopus.CompositeLine),
                  ("misaligned sub-line, elliptic beam between drifts",
                   Octopus._cross_backend_strong_beam_line(:elliptic_between_drifts), Octopus.MisalignedElement))
        println("wrapped strong beams on CUDA, 400 particles, 3 turns, CPU against CUDA (G on the test's runs):")
        for (label, spec, W) in shapes
            elem = compile_runtime(spec)
            dev1 = devrep()
            track!(dev1, (elem,), 1; policy=CUDAExecutionPolicy())
            CU.synchronize()
            host, _ = tracked(spec, CPUThreadsExecutionPolicy(), 3)
            dev, audit = tracked(spec, CUDAExecutionPolicy(), 3)
            g = rounding_g_on_runs((spec,), hostrep(), host, dev; turns=3, rng=point_rng, label=label)
            println("    ", rpad(label, 52), g.judged ? g.summary : g.note)
            launches = filter(r -> r.consumer === :cuda_weak_strong_launch, execution_receipts(audit))
            @testset let case = label, note = g.note, violations = g.violations
                @test g.judged
                @test elem isa W
                @test Octopus._requires_cuda_elementwise(elem) && Octopus._requires_cuda_elementwise(elem, ctx0)
                @test all(all(isfinite, a) for a in coords(dev1))
                @test any(any(a .!= b) for (a, b) in zip(coords(dev1), coords(base)))     # the kick happened
                @test isempty(violations)
                @test length(launches) == 3
                if W === Octopus.CompositeLine
                    @test all(r -> r.values.element === :gaussian, launches)   # the one-slice beam's bare launch
                else
                    @test all(r -> r.values.element === :wrapped && r.values.wrapper === nameof(W) &&
                                   r.values.strong_beams == 1, launches)
                end
            end
        end
        # (c) MEASURED, not assumed: a wrapper that does not move the beam gives
        # the bare launch's numbers to the bit -- coordinates and
        # `last_luminosity` -- for the thin and the sliced beam, through every
        # wrapper and a nested pair: the wrapped kernel's per-particle body is
        # the bare kernels' with the same arguments in the same order, and the
        # fold is the same device sum.
        identity_wraps = (("MisalignedElement(identity)", inner -> Octopus.MisalignedElement(inner, eye, (0.0, 0.0, 0.0), eye, (0.0, 0.0, 0.0))),
                          ("RefTilted(1, 0)", inner -> Octopus.RefTilted(inner, 1.0, 0.0)),
                          ("TurnModulated(inactive)", inner -> TurnModulated(inner,inner,Octopus._TurnCell(inner,nothing))),
                          ("CompositeLine((beam,))", inner -> Octopus.CompositeLine((inner,))),
                          ("MisalignedElement(RefTilted(beam))",
                           inner -> Octopus.MisalignedElement(Octopus.RefTilted(inner, 1.0, 0.0), eye, (0.0, 0.0, 0.0), eye, (0.0, 0.0, 0.0))))
        for (label, mkspec) in (("thin", elliptic), ("sliced", sliced))
            bare = compile_runtime(mkspec())
            rb = devrep()
            track!(rb, (bare,), 1; policy=CUDAExecutionPolicy())
            CU.synchronize()
            @test bare.last_luminosity > 0.0
            for (name, wrap) in identity_wraps
                inner = compile_runtime(mkspec())
                rw = devrep()
                track!(rw, (wrap(inner),), 1; policy=CUDAExecutionPolicy())
                CU.synchronize()
                @testset let beam_kind = label, wrapper = name
                    @test bitwise(rb, rw)
                    @test inner.last_luminosity === bare.last_luminosity
                end
            end
        end
        # (d) ATTRIBUTION: two beams in one misaligned sub-line keep separate
        # numbers in LINE ORDER (the collector's order is `fusedTrackLuminous`'
        # accumulator order, so a crossed order would put beam 2's number on
        # beam 1), and each agrees with the CPU fused route
        # (`luminosity_tracking = :fused`, the CPU-only task route that carries
        # luminosity through wrappers) at physics level: the two folds differ
        # in order (the host chunk fold against the device sum) and the second
        # beam reads ulp-class coordinates, so rtol = 1e-12 (measured 1.3e-16
        # and 1.2e-14). The first beam sees the translated, untouched bunch, so
        # its number is the lone misaligned beam's to the bit.
        two = Octopus._cross_backend_strong_beam_line(:two_beams)   # a row of the rounding instance set
        elem2 = compile_runtime(two)
        rep2 = devrep()
        at_point_rng!()
        track!(rep2, (elem2,), 1; policy=CUDAExecutionPolicy())
        CU.synchronize()
        beams2 = Octopus._collect_strong_beams!(Any[], elem2)
        lone = compile_runtime(one_slice(elliptic(); x_offset=1.0e-4))
        repl = devrep()
        track!(repl, (lone,), 1; policy=CUDAExecutionPolicy())
        CU.synchronize()
        @test length(beams2) == 2 && all(b -> b.last_luminosity > 0.0, beams2)
        @test beams2[1].last_luminosity != beams2[2].last_luminosity
        @test beams2[1].last_luminosity === only(Octopus._collect_strong_beams!(Any[], lone)).last_luminosity
        task2 = TrackingTask((two,); artifact=RunArtifact(joinpath(mktempdir(), "wrapped_cuda.h5")),
                             luminosity_tracking=:fused)
        hrep2 = hostrep()
        at_point_rng!()
        execute!(task2, hrep2; turns=1)
        cpu_beams = Octopus._strong_beams_of(Octopus._physics_line(Octopus._runtime_entries(task2, hrep2)))
        @test length(cpu_beams) == 2
        for k in 1:2
            @test isapprox(beams2[k].last_luminosity, cpu_beams[k].last_luminosity; rtol=1.0e-12)
        end
        # G on these runs (the task's fused CPU route and the bare CUDA launch, one turn): judged, since one w(z)
        # serves both backends (the batch's unit U3; until then the two elliptic beams were members whose declared
        # algorithm class bounded CPU against CUDA in Float64, and G named the line NOT JUDGED)
        g2 = rounding_g_on_runs((two,), hostrep(), hrep2, rep2; turns=1, rng=point_rng, label="two beams, one misaligned sub-line")
        println("    two beams, one misaligned sub-line: ", g2.judged ? g2.summary : g2.note)
        @testset let note = g2.note, violations = g2.violations
            @test g2.judged
            @test isempty(g2.violations)
        end
        # (e) The sibling the single-element entry closes: a bare beam NOT in a
        # tuple through the keyword `track!` (the context-taking policy method)
        # was a MethodError on CUDA; it is the one-element line now.
        rk = devrep()
        track!(rk, compile_runtime(elliptic()), 1; policy=CUDAExecutionPolicy())
        rt = devrep()
        track!(rt, (compile_runtime(elliptic()),), 1; policy=CUDAExecutionPolicy())
        CU.synchronize()
        @test bitwise(rk, rt)
        # (f) The fallback is loud: an element lifted out without a route of
        # its own throws by name instead of re-entering `track!`.
        policy = Octopus._resolve_execution_policy(CUDAExecutionPolicy(), rk)
        err = try
            Octopus._track_cuda_elementwise!(rk, drift, policy, ctx0, nothing)
            nothing
        catch e
            e
        end
        @test err isa ArgumentError && occursin("LatticeMagnet", sprint(showerror, err)) &&
              occursin("_track_cuda_elementwise!", sprint(showerror, err))
    else
        @test_skip "CUDA not active: wrapped strong beams on CUDA are not tracked"
    end
end
@testset "Every register-heavy kick launch goes through the thread cap" begin
    # Measured Lesson 4, applied to launch sites (2026-08-05_b audit, U3-2). The
    # first fix here capped four kick launches and left EIGHT uncapped, which is
    # how the pin above passed standalone and failed in the full suite -- a
    # different route reached a kernel the cap never saw. A hand-maintained list
    # of launch sites has nothing to keep it honest, so the source is the list.
    #
    # This is deliberately a SOURCE check: the uncapped sites are unreachable
    # without a GPU, so no runtime test on CI could ever see them.
    #
    # The file list is DERIVED from the directory (2026-10-18 audit
    # F-215/U34-2: two files were listed, and the spectral solver's kick
    # kernels -- `_cuda_spectral_interp_scatter_kernel!` and its 6D twin, no
    # "kick" in their names -- launch raw at the file's fixed count in a
    # third). Those two ARE the spectral kick: they are exempt from the cap
    # here by name because their count is fixed, never policy-handed, and the
    # launch-site tripwire below pins them with that count and measures their
    # ceiling against it; the exemption is asserted LIVE, so it cannot outlive
    # the kernels it names.
    cuda_files = sort(filter(f -> endswith(f, "_cuda.jl"),
                             readdir(joinpath(pkgdir(Octopus), "src", "tasks", "strongstrong"))))
    @test length(cuda_files) >= 3
    spectral_kick = ("_cuda_spectral_interp_scatter_kernel!", "_cuda_spectral_interp_scatter_6d_kernel!")
    seen_spectral_kick = Set{String}()
    for file in cuda_files
        path = joinpath(pkgdir(Octopus), "src", "tasks", "strongstrong", file)
        raw = String[]
        for (i, line) in enumerate(eachline(path))
            occursin("CUDA.@cuda", line) || continue
            for k in spectral_kick
                occursin(k * "(", line) && push!(seen_spectral_kick, k)
            end
            occursin("kick", lowercase(line)) && push!(raw, "$(file):$(i)")
        end
        @testset let file = file, raw_kick_launches = raw
            @test isempty(raw)
        end
    end
    @test seen_spectral_kick == Set(spectral_kick)        # the exemption names live launches
end
@testset "Every kernel launched through the thread cap is grid-strided (F-42)" begin
    # 2026-10-18 audit F-42 (U9-2): `_cuda_launch_capped!` rescales `blocks`
    # when it lowers `threads`, and its comment calls that "a partition change,
    # not a coverage requirement" because "every kernel routed here is
    # grid-strided" -- while the two gpic indexed kick kernels it launched
    # computed one `index` and ran two `if index <= length(...)` bodies with no
    # stride loop, so for them the rescale WAS the coverage guarantee (the
    # longitudinal one is capped 1024 -> 256 on every launch under
    # `kick_threads = 1024`, measured 2026-10-18). A later cap policy that
    # bounded blocks would have skipped three quarters of the kicked particles
    # on the hybrid alone. DERIVED from the source: every kernel named in a
    # `_cuda_launch_capped!(` call in the solver files carries the stride
    # idiom in its body; the device half is the CUDA Gaussian-PIC parity
    # testset, which compiles and runs both indexed kernels against the CPU.
    # Every file of the directory: a fixed list of three did not see a new file's launches (2026-12-24).
    files = filter(endswith(".jl"), readdir(joinpath(pkgdir(Octopus), "src", "tasks", "strongstrong")))
    text = Dict(f => readlines(joinpath(pkgdir(Octopus), "src", "tasks", "strongstrong", f)) for f in files)
    routed = Set{Symbol}()
    for f in files, line in text[f]
        m = match(r"_cuda_launch_capped!\(\s*(_cuda_[A-Za-z0-9_]+!)", line)
        m === nothing || push!(routed, Symbol(m.captures[1]))
    end
    @test length(routed) >= 14         # the PIC, Gaussian and gpic kick, moment and bounds kernels, and the copy's two
    # The collision copy's kernels take the policy's count and are launched this way only.
    @test issubset((:_cuda_collision_gather_kernel!, :_cuda_collision_scatter_kernel!), routed)
    kernel_body(name) = begin
        for f in files
            lines = text[f]
            s = findfirst(l -> occursin(Regex("function\\s+" * string(name) * "\\("), l), lines)
            s === nothing && continue
            indent = length(lines[s]) - length(lstrip(lines[s]))
            e = findnext(==(" "^indent * "end"), lines, s)
            return "$(f):$(s)", join(lines[s:e], "\n")
        end
        return nothing, ""
    end
    # The idiom: `stride = CUDA.gridDim().x * <block width>` where the block
    # width is `CUDA.blockDim().x` itself or a local bound to it (the fused
    # Gaussian kick kernel writes `threads = CUDA.blockDim().x` first), and a
    # `while <index> <= ...` loop stepping by `stride`.
    strided(body) = begin
        m = match(r"stride\s*=\s*CUDA\.gridDim\(\)\.x\s*\*\s*([A-Za-z_][A-Za-z0-9_.()]*)", body)
        m === nothing && return false
        width = m.captures[1]
        width == "CUDA.blockDim().x" ||
            occursin(Regex("\\b" * replace(width, "." => "\\.") * "\\s*=\\s*CUDA\\.blockDim\\(\\)\\.x"), body) ||
            return false
        return occursin(r"while\s+\w+\s*<=", body) && occursin(r"\+=\s*stride", body)
    end
    for name in sort!(collect(routed); by=string)
        site, body = kernel_body(name)
        @testset let kernel = name, defined_at = site
            @test site !== nothing
            @test strided(body)
        end
    end
end
@testset "Every raw CUDA PIC launch site is pinned and its kernel fits the device thread ceiling" begin
    # 2026-10-18 comprehensive audit, F-2 / F-12 / F-45. The testset above
    # requires zero raw KICK launches and nothing watched the other sixty
    # `CUDA.@cuda` sites of the two files, so the one non-kick kernel that cannot
    # be launched at the device's 1024-thread ceiling
    # (`_cuda_pic_force_luminosity_bounds_indexed_kernel!`, 68 registers, ceiling
    # 896 on an RTX 4500 Ada) sat behind a raw launch on the default route and a
    # legal `threads=1024` crashed it. Two halves:
    #
    # (1) SOURCE, on every machine. The raw launch sites are derived from the
    #     files of src/tasks/strongstrong/ (three named ones until 2026-12-24)
    #     -- every `CUDA.@cuda` line that is not the cap's own
    #     `launch = false` compile -- and must equal the pinned table below per
    #     (file, kernel, count). A new raw launch fails here with its site named;
    #     so does a pinned site that disappeared, so the table cannot go stale.
    #     The cap's compile line is pinned to exactly one, so a kernel object
    #     compiled elsewhere and launched by calling it is not a way around this.
    # (2) DEVICE, with a GPU. Every pinned raw kernel (the routes below compile
    #     them all, since 2026-12-05) must have a launchable ceiling at or above the device's
    #     MAX_THREADS_PER_BLOCK, because the raw sites take whatever thread count
    #     the policy or a CUDAPICLaunchConfig hands them (up to 1024). A kernel
    #     whose register count grows past 64 fails here on the GPU gate and must
    #     move behind `_cuda_launch_capped!`. This half measures the kernels
    #     AS THE TEST PROCESS COMPILES THEM: `Pkg.test` runs it with
    #     `--check-bounds=yes`, `@inbounds` is void there, and a kernel costs
    #     more registers than in a production process (bounds checks `auto`).
    #     The stricter ceiling is the right side to be on -- a kernel that
    #     fits under check-bounds fits without -- and the first full gate of
    #     the fix batch (2026-10-19) showed why it is measured here and not in
    #     a plain process: `_cuda_gaussian_build_moments_kernel!` read 66
    #     registers and a ceiling of 896 under the flag (56 and 1024 without),
    #     the unit's plain-process census had passed it, and the launch moved
    #     behind the cap. The ceilings are read from EVERY instance the process
    #     has compiled, the minimum per kernel.
    #
    # Each row: file, kernel, raw-site count, and the thread count the launch can
    # hand the kernel -- `:device` when it comes from the policy or a
    # CUDAPICLaunchConfig family (anything up to MAX_THREADS_PER_BLOCK), or the
    # fixed count the site launches with, DERIVED from the component that owns
    # it and tied to the launch line by the token the line must carry. The
    # register comments are documentation: the 2026-10-19 census on an RTX 4500
    # Ada with CUDA.jl 6.3.1 at Float64 (fix batch 2026-10-19, unit P). They are
    # not asserted -- a register count belongs to the compiler, not the source
    # -- and half (2) re-measures the only property that matters.
    moment_fixed = (token="threads=moment_threads",
                    threads=Octopus._cuda_gaussian_moment_launch(1).threads)
    partials_fixed = (token="threads=launch.threads",
                      threads=Octopus._cuda_gaussian_moment_launch(1).threads)
    bounds_fixed = (token="threads=block_cap", threads=Octopus._CUDA_PIC_BOUNDS_PARTIAL_BLOCKS)
    # spectral_cuda.jl launches at ONE fixed count: every `threads = N`
    # assignment and every inline `threads=N` literal in the file must carry
    # the same N, derived here and tied to each launch line by its token.
    spectral_src = read(joinpath(pkgdir(Octopus), "src", "tasks", "strongstrong", "spectral_cuda.jl"), String)
    spectral_counts = unique(vcat([parse(Int, m.captures[1]) for m in eachmatch(r"^\s*threads = (\d+)\s*$"m, spectral_src)],
                                  [parse(Int, m.captures[1]) for m in eachmatch(r"CUDA\.@cuda threads=(\d+)\b", spectral_src)]))
    @test length(spectral_counts) == 1
    spectral_n = isempty(spectral_counts) ? 0 : maximum(spectral_counts)
    spectral_fixed = (token="threads=threads", threads=spectral_n)
    spectral_inline = (token="threads=$(spectral_n)", threads=spectral_n)
    pinned = [
        ("pic_cuda.jl", :_cuda_pic_gather_slice_longitudinal_kernel!, 1, :device),          # 40 regs
        ("pic_cuda.jl", :_cuda_pic_scatter_slice_longitudinal_kernel!, 1, :device),         # 26
        ("pic_cuda.jl", :_cuda_pic_scatter_slice_kernel!, 1, :device),                      # 26
        ("pic_cuda.jl", :_cuda_indices_from_mask_kernel!, 1, :device),                      # 17
        ("pic_cuda.jl", :_cuda_gaussian_fused_moment_kernel!, 1, moment_fixed),             # 56
        ("pic_cuda.jl", :_cuda_gaussian_reduce_partials_kernel!, 1, :device),               # 40
        ("pic_cuda.jl", :_cuda_pic_init_wavefront_bounds_partials_kernel!, 1, :device),     # 8
        ("pic_cuda.jl", :_cuda_pic_finalize_force_luminosity_bounds_kernel!, 1, bounds_fixed), # 66 (ceiling 896)
        ("pic_cuda.jl", :_cuda_pic_finalize_force_bounds_kernel!, 1, bounds_fixed),         # 54
        ("pic_cuda.jl", :_cuda_pic_count_outside_drifted_kernel!, 1, :device),              # 24
        ("pic_cuda.jl", :_cuda_pic_count_outside_zdrift_kernel!, 1, :device),               # 24
        ("pic_cuda.jl", :_cuda_pic_deposit_nomask_kernel!, 2, :device),                     # 48 (3 before F-13 deleted the caller-less solve)
        ("pic_cuda.jl", :_cuda_pic_field_kernel!, 1, :device),                              # 40 (2 before F-13)
        ("pic_cuda.jl", :_cuda_pic_deposit_drifted_nomask_kernel!, 1, :device),             # 48
        ("pic_cuda.jl", :_cuda_pic_apply_green_batch_kernel!, 1, :device),                  # 36
        ("pic_cuda.jl", :_cuda_pic_field_batch_kernel!, 1, :device),                        # 40
        ("pic_cuda.jl", :_cuda_pic_multiply_spectral_perplane_kernel!, 3, :device),         # 22
        ("pic_cuda.jl", :_cuda_pic_field_wavefront_kernel!, 5, :device),                    # 40
        ("pic_cuda.jl", :_cuda_gpic_subtract_coupled_kernel!, 2, :device),                  # 38
        ("pic_cuda.jl", :_cuda_gpic_subtract_kernel!, 2, :device),                          # 36
        ("pic_cuda.jl", :_cuda_pic_multiply_spectral_stack_kernel!, 4, :device),            # 36
        ("pic_cuda.jl", :_cuda_pic_green_stack_kernel!, 1, :device),                        # 53
        ("pic_cuda.jl", :_cuda_pic_deposit_drifted_plane_kernel!, 1, :device),              # 56 (3 before F-15 deleted the batched luminosity)
        ("pic_cuda.jl", :_cuda_pic_deposit_drifted_indexed_plane_kernel!, 3, :device),      # 56
        ("pic_cuda.jl", :_cuda_pic_deposit_drifted_indexed_plane_pair_kernel!, 1, :device), # 64, at the edge
        ("pic_cuda.jl", :_cuda_pic_green_kernel!, 1, :device),                              # 61
        ("pic_cuda.jl", :_cuda_pic_luminosity_overlap_partials_kernel!, 1, :device),        # 38, power-of-two threads (2 before F-15)
        ("pic_cuda.jl", :_cuda_lane_z_moment_kernel!, 4, :device),                          # 24
        ("pic_cuda.jl", :_cuda_equal_area_histogram_kernel!, 1, :device),                   # 23
        ("pic_cuda.jl", :_cuda_lane_indexed_sum_kernel!, 1, :device),                       # 28
        ("pic_cuda.jl", :_cuda_gaussian_moment_partials_kernel!, 1, partials_fixed),        # 64
        ("gaussian_pic_cuda.jl", :_cuda_gaussian_reduce_partials_kernel!, 1, :device),      # 40
        ("gaussian_pic_cuda.jl", :_cuda_pic_deposit_drifted_nomask_kernel!, 1, :device),    # 48
        ("gaussian_pic_cuda.jl", :_cuda_pic_field_kernel!, 1, :device),                     # 40
        # spectral_cuda.jl (joined 2026-10-20, F-215): the two interp-scatter
        # kernels are the spectral solver's beam-beam kick (62 registers at
        # Float64, raw at the file's fixed count); the lane-moment kernel takes
        # the policy's gather/scatter count like its pic_cuda.jl twin.
        ("spectral_cuda.jl", :_cuda_ext1_kernel!, 1, spectral_inline),
        ("spectral_cuda.jl", :_cuda_ext2_kernel!, 1, spectral_inline),
        ("spectral_cuda.jl", :_cuda_extract1_kernel!, 1, spectral_inline),
        ("spectral_cuda.jl", :_cuda_extract2_kernel!, 1, spectral_inline),
        ("spectral_cuda.jl", :_cuda_spectral_snap4_kernel!, 1, spectral_inline),
        ("spectral_cuda.jl", :_cuda_spectral_deposit_kernel!, 3, spectral_fixed),
        ("spectral_cuda.jl", :_cuda_spectral_deposit_drift_kernel!, 2, spectral_fixed),
        ("spectral_cuda.jl", :_cuda_spectral_deposit_idx_kernel!, 2, spectral_fixed),
        ("spectral_cuda.jl", :_cuda_spectral_interp_scatter_kernel!, 2, spectral_fixed),      # 62, the transverse kick
        ("spectral_cuda.jl", :_cuda_spectral_interp_scatter_6d_kernel!, 2, spectral_fixed),   # the 6D kick
        ("spectral_cuda.jl", :_cuda_lane_z_moment_kernel!, 2, :device),
    ]
    expected = Dict((file, kernel) => count for (file, kernel, count, _) in pinned)
    @test length(expected) == length(pinned)                     # no duplicate rows
    found = Dict{Tuple{String,Symbol},Int}()
    sites = Dict{Tuple{String,Symbol},Vector{Int}}()
    site_text = Dict{Tuple{String,Symbol},Vector{String}}()
    compile_sites = String[]
    for file in filter(endswith(".jl"), readdir(joinpath(pkgdir(Octopus), "src", "tasks", "strongstrong")))
        path = joinpath(pkgdir(Octopus), "src", "tasks", "strongstrong", file)
        for (i, line) in enumerate(eachline(path))
            # A launch is the macro followed by a keyword (`threads=`, `launch=`,
            # ...); prose in a comment or docstring that names the macro is not.
            occursin(r"CUDA\.@cuda\s+\w+\s*=", line) || continue
            startswith(strip(line), "#") && continue
            if occursin(r"launch\s*=\s*false", line)
                push!(compile_sites, "$(file):$(i): $(strip(line))")
                continue
            end
            # The kernel is the `_cuda_*!(` AFTER the macro: spectral_cuda.jl's
            # one-line builders (`_cuda_ext1_build!(ws, A, sign) = (CUDA.@cuda ...`)
            # put a helper's own name before it.
            m = match(r"CUDA\.@cuda.*?(_cuda_[A-Za-z0-9_]+!)\(", line)
            kernel = m === nothing ? :UNPARSED : Symbol(m.captures[1])
            found[(file, kernel)] = get(found, (file, kernel), 0) + 1
            push!(get!(sites, (file, kernel), Int[]), i)
            push!(get!(site_text, (file, kernel), String[]), line)
        end
    end
    # Exactly one compile-only site, `_cuda_launch_capped!`'s own.
    @test length(compile_sites) == 1 &&
          startswith(compile_sites[1], "pic_cuda.jl:") &&
          endswith(compile_sites[1], "kernel = CUDA.@cuda launch = false f(args...)")
    # Both directions, each site named: a raw launch not in the table (or more
    # of a pinned kernel than the table says) and a pinned row the source no
    # longer has.
    for key in sort(collect(union(keys(found), keys(expected))); by=k -> (k[1], string(k[2])))
        @testset let site = "$(key[1]) $(key[2]) at lines $(get(sites, key, Int[]))"
            @test get(found, key, 0) == get(expected, key, 0)
        end
    end
    # A fixed-count row holds only while its launch line still carries the
    # token and the token is still assigned from the component the row derives
    # its number from.
    pic_src = read(joinpath(pkgdir(Octopus), "src", "tasks", "strongstrong", "pic_cuda.jl"), String)
    @test occursin("moment_threads = _cuda_gaussian_moment_launch(1).threads", pic_src)
    @test occursin("block_cap = _CUDA_PIC_BOUNDS_PARTIAL_BLOCKS", pic_src)
    @test occursin(r"launch = _cuda_gaussian_moment_launch\(length\(idx\)\)\n(.*\n){0,3}.*CUDA\.@cuda threads=launch\.threads .*_cuda_gaussian_moment_partials_kernel!\(",
                   pic_src)
    for (file, kernel, _, needs) in pinned
        needs === :device && continue
        @testset let kernel = kernel, token = needs.token
            @test all(l -> occursin(token, l), get(site_text, (file, kernel), String[]))
        end
    end
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        CUDA = Octopus.CUDA
        # Populate the compiled-kernel cache with routes that between them
        # launch every pinned raw kernel, so the device half measures all of them
        # whatever ran before it in this process. Until 2026-12-05 it ran the
        # four default routes (PIC, Gaussian-PIC, the spectral 6D map and its
        # transverse route) and measured "every pinned kernel this process has
        # compiled": 34 of 41 inside legacy.jl's worker, 40 of 41 at the end of
        # the sequential suite, 24 of 41 once the stage 2 peel ran this file
        # alone in a worker of its own -- coverage that depended on the order,
        # and one kernel no gate had ever measured. The nine routes below were
        # found by a probe (record docs/history/parallel_gate_stage2_2026_12_05.md):
        # the soft-Gaussian wavefront (the fused moments), PIC's sequential
        # mode with and without the batched FFT and without the longitudinal
        # kick (the scatter and gather of the slice planes), no Green cache,
        # quadratic slice interpolation, equal-area slicing, the node
        # interaction grid, the coupled Gaussian-PIC, and a turn whose
        # luminosity is not scheduled (the bounds' non-luminosity finalize).
        let sl = LongitudinalSlicing(nslices=3, method=:normal_quantile)
            mkb(pol) = Beam(2000, pol, Float64; beta=(0.55, 0.056, 12.7),
                alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
                rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            for solver in (PICPoissonSolver(; slicing=sl, grid=(16, 16)),
                           GaussianPICPoissonSolver(; slicing=sl, grid=(16, 16)),
                           SpectralPoissonSolver(; slicing=sl, grid=(16, 16)),
                           SpectralPoissonSolver(; slicing=sl, grid=(16, 16), longitudinal_kick=false),
                           GaussianPoissonSolver(; slicing=sl),
                           PICPoissonSolver(; slicing=sl, grid=(16, 16), batch_mode=:sequential, cuda_batch_fft=false),
                           PICPoissonSolver(; slicing=sl, grid=(16, 16), batch_mode=:sequential, longitudinal_kick=false),
                           PICPoissonSolver(; slicing=sl, grid=(16, 16), green_cache=false),
                           PICPoissonSolver(; slicing=sl, grid=(16, 16), slice_interpolation=:quadratic),
                           PICPoissonSolver(; slicing=LongitudinalSlicing(nslices=3, method=:equal_area), grid=(16, 16)),
                           PICPoissonSolver(; slicing=sl, grid=(16, 16), interaction_grid=:node),
                           GaussianPICPoissonSolver(; slicing=sl, grid=(16, 16), coupling_tol=0.0),
                           PICPoissonSolver(; slicing=sl, grid=(16, 16), luminosity_schedule=AtTurns([7])))
                pol = CUDAExecutionPolicy()
                set_global_rng!(seed=123, method=:philox)
                ip = StrongStrongCollision(:ip; poisson_solver=solver)
                execute!(StrongStrongTask((ip,), (ip,); policy=pol), mkb(pol), mkb(pol); turns=1)
            end
            CUDA.synchronize()
        end
        # CUDA.jl 6.3.1 keeps every compiled HostKernel in this Dict; if a CUDA.jl
        # upgrade moves it, this fails loudly rather than skipping the device half.
        @test isdefined(CUDA, :CUDACore) && isdefined(CUDA.CUDACore, :_kernel_instances)
        if isdefined(CUDA, :CUDACore) && isdefined(CUDA.CUDACore, :_kernel_instances)
            device_max = CUDA.attribute(CUDA.device(), CUDA.DEVICE_ATTRIBUTE_MAX_THREADS_PER_BLOCK)
            ceilings = Dict{Symbol,Int}()
            for k in values(CUDA.CUDACore._kernel_instances)
                name = k.f isa Function ? nameof(k.f) : nameof(typeof(k.f))
                ceilings[name] = min(get(ceilings, name, typemax(Int)), CUDA.maxthreads(k))
            end
            required = Dict{Symbol,Int}()
            for (_, kernel, _, needs) in pinned
                need = needs === :device ? device_max : needs.threads
                required[kernel] = max(get(required, kernel, 0), need)
            end
            raw_kernels = collect(keys(required))
            measured = filter(k -> haskey(ceilings, k), raw_kernels)
            unmeasured = setdiff(raw_kernels, measured)
            # Every pinned kernel is measured: the routes above launch them all,
            # so the count no longer depends on what ran before (a new pinned
            # kernel no route reaches fails here, naming it: add a route).
            isempty(unmeasured) || @info "pinned raw kernels no route above compiled" unmeasured
            @test isempty(unmeasured)
            println("raw-launch ceiling check: ", length(measured), " of ", length(raw_kernels),
                    " pinned kernels compiled in this process; not measured here: ", unmeasured)
            for k in sort(measured; by=string)
                @testset let kernel = k, ceiling = ceilings[k], required = required[k]
                    @test ceiling >= required
                end
            end
        end
    else
        @test_skip "CUDA device required for the per-kernel launch ceilings"
    end
end
@testset "A launch with 32 or more arguments packs them in order" begin
    # Row 70.1 (2027-01-01): Base's `map` of a tuple of 32 or more is not
    # inferred, CUDA.jl forms the launch signature with it, and the 45-argument
    # pair kick then cost 83 us and 160 kB of host work per launch.
    for n in (32, 33, 45, 47, 48, 49)
        args = ntuple(i -> isodd(i) ? i : Float32(i), n)
        packs = @inferred Octopus._cuda_packs(args)
        @test all(p -> length(p) <= 16, packs) && sum(length, packs) == n
        seen = Ref{Any}()
        kernel = Octopus._CUDAPackedKernel((a...) -> (seen[] = a; nothing))
        @test kernel(packs...) === nothing
        @test seen[] === args
    end
    @test Octopus._cuda_kernel_name(Octopus._CUDAPackedKernel(sin)) === :sin
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        # The host bytes of a launch do not jump at 32 arguments. The arguments are
        # views of device arrays beside numbers, as the kicks have them. In tuples 32
        # and 45 take a tenth of a plain launch of 31. Plain, they take two and four
        # times as much.
        idle(a...) = nothing
        launch = (threads=1, blocks=1)
        field = Octopus.CUDA.zeros(Float32, 4, 4, 2)
        arguments(n) = ntuple(i -> isodd(i) ? view(field, :, :, 1) : Float32(i), n)
        bytes(args) = least_allocated(() -> Octopus._cuda_launch_capped!(idle, launch, nothing, args...); readings=8)
        short = bytes(arguments(31))
        for n in (32, 45)
            @testset let count = n, long = bytes(arguments(n)), short = short
                @test long < short
            end
        end
        Octopus.CUDA.synchronize()
    else
        @test_skip "CUDA device required for the host cost of a launch"
    end
end
@testset "CUDA PIC routes give their FFT handles back and keep the device form of long kernels" begin
    # Row 70.1 (2027-01-01). Every `fft(x, dims)` took a cuFFT handle that only
    # the collector gives back, and above 32 CUDA.jl runs the collector to get
    # one. Each count is one turn of a task of its own with the collector off, so
    # that a handle the turn does not return stays active: one taken per
    # transform and one kept in the task's workspace both show. Three routes still
    # plan per call and are not listed (row OCT-PIC-CALL-PLANS).
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        CUDA = Octopus.CUDA
        cache = CUDA.cuFFT.idle_handles
        idle() = sum(length, values(cache.idle_handles); init=0)
        sl = LongitudinalSlicing(nslices=3, method=:normal_quantile)
        pol = CUDAExecutionPolicy()
        mkb() = Beam(2000, pol, Float64; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                     emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
                     rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        function task(solver)
            set_global_rng!(seed=123, method=:philox)
            ip = StrongStrongCollision(:ip; poisson_solver=solver)
            return StrongStrongTask((ip,), (ip,); policy=pol)
        end
        # Handles one call keeps, and those idle after it. The idle ones are
        # destroyed first, so a count above zero shows that transforms ran.
        function handles(f)
            empty!(cache)
            prior = GC.enable(false)
            try
                before = length(cache.active_handles)
                f()
                return (kept=length(cache.active_handles) - before, returned=idle())
            finally
                GC.enable(prior)
            end
        end
        for (name, solver) in (
                "indexed wavefront" => PICPoissonSolver(; slicing=sl, grid=(16, 16)),
                "indexed wavefront, Float32" => PICPoissonSolver{Float32}(; slicing=sl, grid=(16, 16)),
                "transverse only" => PICPoissonSolver(; slicing=sl, grid=(16, 16), longitudinal_kick=false),
                "no Green cache" => PICPoissonSolver(; slicing=sl, grid=(16, 16), green_cache=false),
                "gathered wavefront" => PICPoissonSolver(; slicing=sl, grid=(16, 16), cuda_indexed_wavefront=false),
                "node meshes" => PICPoissonSolver(; slicing=sl, grid=(16, 16), interaction_grid=:node),
                "quadratic" => PICPoissonSolver(; slicing=sl, grid=(16, 16), slice_interpolation=:quadratic),
                "gathered quadratic" => PICPoissonSolver(; slicing=sl, grid=(16, 16), slice_interpolation=:quadratic,
                                                         cuda_indexed_wavefront=false),
                "sequential" => PICPoissonSolver(; slicing=sl, grid=(16, 16), batch_mode=:sequential),
                "hybrid" => GaussianPICPoissonSolver(; slicing=sl, grid=(16, 16)),
                "hybrid, transverse only" => GaussianPICPoissonSolver(; slicing=sl, grid=(16, 16), longitudinal_kick=false),
                "gathered hybrid" => GaussianPICPoissonSolver(; slicing=sl, grid=(16, 16), cuda_indexed_wavefront=false),
                "gathered hybrid, transverse only" => GaussianPICPoissonSolver(; slicing=sl, grid=(16, 16),
                                                         cuda_indexed_wavefront=false, longitudinal_kick=false))
            execute!(task(solver), mkb(), mkb(); turns=1)          # compiles
            fresh, beams = task(solver), (mkb(), mkb())
            count = handles(() -> execute!(fresh, beams...; turns=1))
            @testset let route = name, count = count
                @test count.kept == 0 && count.returned > 0
            end
            # A collision that stops in its first batch, at a pair's luminosity, holds
            # the plan of its Green tables. It gives that back, and the task runs on.
            name in ("indexed wavefront", "hybrid") || continue
            closed = Channel{Any}(1)
            close(closed)
            again = task(solver)
            stopped = handles() do
                @test_throws InvalidStateException Base.ScopedValues.with(Octopus._ACTIVE_PIC_LUMINOSITY_PAIR_SINK => closed) do
                    execute!(again, mkb(), mkb(); turns=1)
                end
            end
            after = handles(() -> execute!(again, mkb(), mkb(); turns=1))
            @testset let route = name, stopped = stopped, after = after
                @test stopped.kept == 0 && stopped.returned > 0
                @test after.kept == 0 && after.returned > 0
            end
        end
        # Each kernel launched in tuples compiles to what it is without them. The
        # kernels are those the capped launch is given with 32 arguments or more.
        # The routes above compile them all but one, the sequential node kick.
        execute!(task(PICPoissonSolver(; slicing=sl, grid=(16, 16), interaction_grid=:node, batch_mode=:sequential,
                                       cuda_async=false, cuda_batch_fft=false)), mkb(), mkb(); turns=1)
        dir = joinpath(pkgdir(Octopus), "src", "tasks", "strongstrong")
        capped = Set(Symbol(m.captures[1]) for f in filter(endswith(".jl"), readdir(dir))
                     for m in eachmatch(r"_cuda_launch_capped!\(\s*(_cuda_[A-Za-z0-9_]+!)", read(joinpath(dir, f), String)))
        long = filter(k -> first(methods(getproperty(Octopus, k))).nargs - 1 >= 32, capped)
        @test length(long) >= 8
        packed = Dict{Symbol,Any}()
        for k in values(CUDA.CUDACore._kernel_instances)
            k.f isa Octopus._CUDAPackedKernel && get!(packed, nameof(k.f.f), k)
        end
        for kernel in sort!(collect(long); by=string)
            form(k) = (registers=CUDA.registers(k), threads=CUDA.maxthreads(k), stack=first(CUDA.memory(k)))
            k = get(packed, kernel, nothing)
            plain, tuples = k === nothing ? (nothing, missing) :
                (form(CUDA.cufunction(k.f.f, Tuple{Iterators.flatten(map(fieldtypes, fieldtypes(typeof(k).parameters[2])))...})), form(k))
            @testset let kernel = kernel, plain = plain, tuples = tuples
                @test plain === tuples
            end
        end
    else
        @test_skip "CUDA device required for the FFT handle count and the device form"
    end
end
@testset "Slicing a CUDA beam frees its scratch arrays" begin
    # Row 70.1 (2027-01-02). Each slice took two integers per particle and left
    # them to the collector. Without the collection that the FFT plans had forced
    # every turn, they piled up to half the card. With the collector off a slicing
    # of 15 slices left 263 bytes per particle, and now leaves 8 to 17, of which
    # the index lists are 8.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        n = 20_000
        beam = Beam(n, CUDAExecutionPolicy(), Float64; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                    emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
                    rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        for method in (:normal_quantile, :equal_area, :equal_width, :equal_count)
            slicing = LongitudinalSlicing(nslices=15, method=method)
            Octopus._cuda_longitudinal_slices(beam.rep, slicing)
            Octopus.CUDA.synchronize()
            prior = GC.enable(false)
            slices, left = try
                before = Octopus.CUDA.used_memory()
                found = Octopus._cuda_longitudinal_slices(beam.rep, slicing)
                Octopus.CUDA.synchronize()
                found, (Octopus.CUDA.used_memory() - before) / n
            finally
                GC.enable(prior)
            end
            @testset let method = method, bytes_per_particle = left
                @test sum(length, slices.indices) == n
                @test left < 60
            end
        end
    else
        @test_skip "CUDA device required for the scratch of a slicing"
    end
end
@testset "A launch the device accepts but the kernel cannot run" begin
    # 2026-08-05_b audit, U3-2. The thread count reaching the strong-strong kick
    # kernels was the raw policy value, and the only upstream validation compares
    # it against DEVICE_ATTRIBUTE_MAX_THREADS_PER_BLOCK (1024), which cannot see
    # register pressure. Measured on an RTX 4500 Ada: _cuda_slice_kick_kernel!
    # needs 149 registers/thread, _cuda_gaussian_fused_kick_kernel! 163, the
    # indexed PIC kick 130 -- so threads=512 died with
    # ERROR_LAUNCH_OUT_OF_RESOURCES on three of the four strong-strong routes,
    # after the run had started and fifteen CUDA frames deep. OCTOPUS_CUDA_THREADS
    # accepts 512 and the launch-geometry contract sweeps it.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        sl512 = LongitudinalSlicing(nslices=3, method=:normal_quantile)
        mkb(pol) = Beam(4000, pol, Float64; beta=(0.55, 0.056, 12.7),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
            rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        run512(solver) = begin
            pol = CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=512))
            set_global_rng!(seed=123, method=:philox)
            ip = StrongStrongCollision(:ip; poisson_solver=solver)
            task = StrongStrongTask((ip,), (ip,); policy=pol)
            audit = ExecutionAudit()
            with_execution_audit(audit) do
                execute!(task, mkb(pol), mkb(pol); turns=1)
            end
            audit
        end
        # All three previously-failing routes must now complete at 512. That
        # completion IS the regression: before the cap they threw
        # ERROR_LAUNCH_OUT_OF_RESOURCES here.
        #
        # The cap receipt is asserted CONDITIONALLY, on what the run actually
        # requested rather than on what this testset asked for. The kick thread
        # count reaches the Gaussian routes from the policy
        # (`_active_cuda_launch`) but the PIC routes from
        # `_cuda_pic_threads(:kick)`, which reads a process-global config and
        # falls back to 256 when none is installed -- so in a full-suite run,
        # after other testsets have touched that global, a route can legitimately
        # launch at 256 and have nothing to cap. Asserting unconditionally is how
        # the first version of this pin passed standalone and failed in the suite.
        requested_any = Int[]
        caps_any = Any[]
        for solver in (GaussianPoissonSolver(; slicing=sl512, longitudinal_kick=true,
                                             batch_mode=:sequential),
                       GaussianPoissonSolver(; slicing=sl512, longitudinal_kick=true,
                                             batch_mode=:wavefront),
                       PICPoissonSolver(; slicing=sl512, grid=(32, 32),
                                        longitudinal_kick=true, batch_mode=:wavefront,
                                        backend_configurations=(
                                            CUDAPICLaunchConfig(kick_threads=512),)))
            audit = run512(solver)
            rs = execution_receipts(audit)
            requested = vcat(
                [r.values.threads for r in rs if r.consumer === :cuda_strong_strong_launch],
                [r.values.threads for r in rs
                     if r.consumer === :cuda_pic_launch && r.values.family === :kick])
            append!(requested_any, requested)
            caps = filter(r -> r.consumer === :cuda_strong_strong_thread_cap, rs)
            append!(caps_any, caps)
            # Whatever was capped must be coherently capped. Note this does NOT
            # require a cap: the launchable ceiling is per KERNEL, so a route
            # whose kick kernel happens to fit at 512 legitimately caps nothing.
            # Requiring one per route is what made the previous version of this
            # pin fail in the suite while passing alone.
            @test all(r -> r.values.resolved < r.values.requested, caps)
        end
        # Two anti-vacuity checks, because "no cap recorded" is also what a
        # broken cap looks like: some route must really have asked for 512, and
        # the mechanism must really have fired somewhere.
        @test any(>(384), requested_any)
        @test !isempty(caps_any)

        # The cap must not fire when it is not needed: a default-sized launch has
        # to run byte-for-byte the path it always ran, with no receipt at all.
        audit256 = let pol = CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=256))
            set_global_rng!(seed=123, method=:philox)
            ip = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver(;
                slicing=sl512, longitudinal_kick=true, batch_mode=:sequential))
            task = StrongStrongTask((ip,), (ip,); policy=pol)
            a = ExecutionAudit()
            with_execution_audit(a) do
                execute!(task, mkb(pol), mkb(pol); turns=1)
            end
            a
        end
        @test isempty(filter(r -> r.consumer === :cuda_strong_strong_thread_cap,
                             execution_receipts(audit256)))
    else
        @test_skip "CUDA device required: this pin is about a real kernel launch"
    end
end
@testset "The wavefront bounds reduction is exact at every block size, warp multiple or not" begin
    # 2026-10-18 comprehensive audit, F-1. `_cuda_pic_bounds_block_reduce` shuffled
    # with the full warp mask, so a block whose thread count is not a multiple of
    # 32 read lanes that do not exist (0.0 on an RTX 4500 Ada) and folded them
    # into the min/max interaction-grid bounds. Every such count is legal:
    # `CUDAPICLaunchConfig` accepts any `field_threads` in 1:1024, and the
    # launch-geometry sweeps only ever tried 64/128/256/512. Measured unfixed:
    # threads 100/48/20/16/7/1 wrong on every repeat, every warp multiple from 32
    # to 1024 bitwise equal to the host reference.
    #
    # BITWISE against a host fold of the same scalar functions: min and max are
    # exact, so no launch geometry may enter a correct reduction at all, and a
    # tolerance here would be a weaker claim than the invariant.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        CUDA = Octopus.CUDA
        n = 10_007
        rng = MersenneTwister(11)
        block_cap = Octopus._CUDA_PIC_BOUNDS_PARTIAL_BLOCKS
        sL = 0.3; sR = -0.2; opp = 0.004; half = 0.5; lum_drift = 0.05
        # Strictly positive, then strictly negative coordinates: a stray 0.0 is a
        # wrong minimum in the first set and a wrong maximum in the second. A
        # centred beam absorbs it (min < 0 < max), which is how it stayed hidden.
        for shift in (5.0, -5.0)
            x = shift .+ 0.5 .* rand(rng, n); px = 0.01 .* randn(rng, n)
            y = shift .+ 0.5 .* rand(rng, n); py = 0.01 .* randn(rng, n)
            z = 0.01 .* randn(rng, n)
            ref8 = Octopus._cuda_pic_bounds_pair_neutral(Float64)
            ref12 = (ref8..., Octopus._cuda_pic_bounds_neutral(Float64)...)
            for i in 1:n
                ref8 = Octopus._cuda_pic_bounds_tuple_combine(ref8,
                    Octopus._cuda_pic_source_field_bounds_value(
                        x[i], px[i], y[i], py[i], z[i], sL, sR, opp, half))
                ref12 = Octopus._cuda_pic_bounds_tuple_combine(ref12,
                    Octopus._cuda_pic_source_field_luminosity_bounds_value(
                        x[i], px[i], y[i], py[i], z[i], sL, sR, opp, half, lum_drift))
            end
            dx, dpx, dy, dpy, dz = CUDA.CuArray.((x, px, y, py, z))
            idx = CUDA.CuArray(collect(1:n))
            partials = CUDA.CuArray{Float64}(undef, 12, block_cap, 2)
            bounds = CUDA.CuArray{Float64}(undef, 12, 2)
            # This testset launches the kernels directly, so its largest counts
            # are read off the kernels' own launchable ceilings (896 for the
            # 68-register luminosity variant on an RTX 4500 Ada; the F-2 cap is
            # the production route's business, not this probe's).
            top = min(
                CUDA.maxthreads(Octopus.CUDA.@cuda launch=false Octopus._cuda_pic_force_bounds_indexed_kernel!(
                    partials, Int32(1), dx, dpx, dy, dpy, dz, idx, sL, sR, opp, half)),
                CUDA.maxthreads(Octopus.CUDA.@cuda launch=false Octopus._cuda_pic_force_luminosity_bounds_indexed_kernel!(
                    partials, Int32(2), dx, dpx, dy, dpy, dz, idx, sL, sR, opp, half, lum_drift)))
            @test top >= 512 && top % 32 == 0
            # Blocks smaller than a warp, partial last warps of several residues
            # (including one just under the ceiling), and the warp multiples that
            # always worked.
            for threads in (1, 7, 16, 20, 33, 48, 100, 250, top - 23, 32, 64, 128, 256, 512, top)
                blocks = min(cld(n, threads), block_cap)
                Octopus.CUDA.@cuda threads=256 blocks=cld(length(partials), 256) Octopus._cuda_pic_init_wavefront_bounds_partials_kernel!(
                    partials)
                Octopus.CUDA.@cuda threads=threads blocks=blocks Octopus._cuda_pic_force_bounds_indexed_kernel!(
                    partials, Int32(1), dx, dpx, dy, dpy, dz, idx, sL, sR, opp, half)
                Octopus.CUDA.@cuda threads=threads blocks=blocks Octopus._cuda_pic_force_luminosity_bounds_indexed_kernel!(
                    partials, Int32(2), dx, dpx, dy, dpy, dz, idx, sL, sR, opp, half, lum_drift)
                Octopus.CUDA.@cuda threads=block_cap blocks=2 Octopus._cuda_pic_finalize_force_luminosity_bounds_kernel!(
                    bounds, partials)
                host = Array(bounds)
                @testset let threads = threads, shift = shift
                    @test Tuple(host[1:8, 1]) == ref8
                    @test Tuple(host[1:12, 2]) == ref12
                end
            end
        end
    else
        @test_skip "CUDA device required: the reduction under test is a warp shuffle"
    end
end
@testset "Offset beams see the same CUDA PIC kick at field_threads=100 and 128" begin
    # 2026-10-18 comprehensive audit, F-1, through the entry a run uses. The
    # wavefront bounds kernels read `_cuda_pic_threads(:field)`, so a
    # `CUDAPICLaunchConfig(field_threads=100)` on a StrongStrongTask reached the
    # broken reduction. Measured unfixed with both beams displaced by 1 mm (ten
    # widths) in x and y: max|dpx|/max|px| = 3.8e-2, max|dpy|/max|py| = 0.199 and
    # a luminosity 45 % below the field_threads=128 run, while 96 and 64 agreed
    # with 128 to 1.6e-15, 2.7e-14 and 0 (the CUDA route's atomic-deposit spread;
    # see the file comment on run-to-run reproducibility in pic_cuda.jl).
    #
    # Pin: 1e-10 relative on each of the three, four decades above the measured
    # spread and eight below the defect; the accepted-x10 / rejected-/10 window
    # is [2.7e-13, 3.8e-3]. The luminosity is read from the per-pair trace sink
    # the backend-consistency contract uses, summed over the pairs of the turn.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        CUDA = Octopus.CUDA
        offset = 1.0e-3
        kicked = function (field_threads)
            pol = CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=128))
            set_global_rng!(seed=4242, method=:philox)
            e = Beam(8000, pol, Float64; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                     emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0, rng_id=1, charge=-1.0,
                     mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            p = Beam(8000, pol, Float64; beta=(0.8, 0.072, 90.9), alpha=(0.0, 0.0, 0.0),
                     emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0, rng_id=2, charge=1.0,
                     mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
            e.rep.x .+= offset; e.rep.y .+= offset
            p.rep.x .+= offset; p.rep.y .+= offset
            solver = PICPoissonSolver(; grid=(32, 32),
                slicing=LongitudinalSlicing(nslices=3, method=:equal_area),
                backend_configurations=(CUDAPICLaunchConfig(field_threads=field_threads),))
            ip = StrongStrongCollision(:ip; poisson_solver=solver)
            task = StrongStrongTask((ip,), (ip,); policy=pol)
            audit = ExecutionAudit()
            sink = Any[]
            with_execution_audit(audit) do
                Base.ScopedValues.with(Octopus._ACTIVE_PIC_LUMINOSITY_PAIR_SINK => sink) do
                    execute!(task, e, p; turns=1)
                end
            end
            CUDA.synchronize()
            fields = unique(r.values.threads for r in execution_receipts(audit)
                            if r.consumer === :cuda_pic_launch && r.values.family === :field)
            return (px=Array(e.rep.px), py=Array(e.rep.py),
                    lum=sum(r.luminosity for r in sink), fields=fields)
        end
        ref = kicked(128)
        @test ref.fields == [128]
        @test !isempty(ref.px) && isfinite(ref.lum) && ref.lum > 0
        for field_threads in (100, 96)
            r = kicked(field_threads)
            @testset let field_threads = field_threads
                # The option really reached the consumer: the request as recorded.
                @test r.fields == [field_threads]
                @test maximum(abs.(r.px .- ref.px)) / maximum(abs.(ref.px)) <= 1.0e-10
                @test maximum(abs.(r.py .- ref.py)) / maximum(abs.(ref.py)) <= 1.0e-10
                @test abs(r.lum - ref.lum) / abs(ref.lum) <= 1.0e-10
            end
        end
    else
        @test_skip "CUDA device required: field_threads reaches a CUDA kernel only"
    end
end
@testset "A field thread count the device accepts but the bounds kernel cannot run is capped, not fatal" begin
    # 2026-10-18 comprehensive audit, F-2. The indexed wavefront bounds launches
    # took the raw `:field` thread count, and
    # `_cuda_pic_force_luminosity_bounds_indexed_kernel!` compiles to 68
    # registers (launchable ceiling 896 on an RTX 4500 Ada), so
    # `CUDAPICLaunchConfig(field_threads=1024)` -- and a plain
    # `CUDALaunchConfig(threads=1024)`, which every PIC family inherits -- died on
    # the DEFAULT route (indexed wavefront, luminosity on) with "Block register
    # count exceeds device limit" after the run had started. Measured unfixed:
    # 896 RAN, 1024 FAILED, policy 1024 FAILED, 1024 with luminosity off RAN (the
    # 48-register kernel fits). The cap that the 2026-08-05_b audit introduced
    # for the kick kernels existed and was not applied here.
    #
    # Completion IS the regression. The cap receipt is asserted against the
    # kernel's ceiling MEASURED on this device, so a GPU where the kernel fits at
    # 1024 is required to cap nothing rather than failing a pin written for Ada.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        CUDA = Octopus.CUDA
        device_max = CUDA.attribute(CUDA.device(), CUDA.DEVICE_ATTRIBUTE_MAX_THREADS_PER_BLOCK)
        sl = LongitudinalSlicing(nslices=3, method=:normal_quantile)
        mkb(pol) = Beam(4000, pol, Float64; beta=(0.55, 0.056, 12.7),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
            rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        default_route = function (solver, threads)
            pol = CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=threads))
            set_global_rng!(seed=123, method=:philox)
            ip = StrongStrongCollision(:ip; poisson_solver=solver)
            task = StrongStrongTask((ip,), (ip,); policy=pol)
            audit = ExecutionAudit()
            b1 = mkb(pol); b2 = mkb(pol)
            with_execution_audit(audit) do
                execute!(task, b1, b2; turns=1)
            end
            CUDA.synchronize()
            return execution_receipts(audit), b1
        end
        pic(; kw...) = PICPoissonSolver(; slicing=sl, grid=(32, 32), longitudinal_kick=true,
                                         batch_mode=:wavefront, kw...)
        ceiling = let k = Octopus.CUDA.@cuda launch=false Octopus._cuda_pic_force_luminosity_bounds_indexed_kernel!(
                CUDA.zeros(Float64, 12, Octopus._CUDA_PIC_BOUNDS_PARTIAL_BLOCKS, 2), Int32(1),
                CUDA.zeros(Float64, 8), CUDA.zeros(Float64, 8), CUDA.zeros(Float64, 8),
                CUDA.zeros(Float64, 8), CUDA.zeros(Float64, 8), CUDA.CuArray(collect(1:8)),
                0.1, 0.2, 0.0, 0.5, 0.05)
            CUDA.maxthreads(k)
        end
        for (label, solver, threads) in (
                ("field_threads at the device maximum",
                 pic(backend_configurations=(CUDAPICLaunchConfig(field_threads=device_max),)), 256),
                ("policy threads at the device maximum, every family inherited", pic(), device_max))
            @testset let label = label
                rs, b1 = default_route(solver, threads)
                @test all(isfinite, Array(b1.rep.px))
                # The request, as recorded by the consumer: every :field launch asked
                # for the device maximum, so the bounds kernels really saw it.
                fields = [r.values.threads for r in rs
                          if r.consumer === :cuda_pic_launch && r.values.family === :field]
                @test !isempty(fields) && all(==(device_max), fields)
                caps = [r for r in rs if r.consumer === :cuda_strong_strong_thread_cap &&
                        r.values.kernel === :_cuda_pic_force_luminosity_bounds_indexed_kernel!]
                if ceiling < device_max
                    @test !isempty(caps)
                    @test all(r -> r.values.requested == device_max &&
                                   r.values.resolved == ceiling, caps)
                else
                    @test isempty(caps)
                end
                # Whatever was capped was capped coherently, and the 48-register
                # bounds kernel is capped only where its own ceiling demands it.
                @test all(r -> r.values.resolved < r.values.requested,
                          filter(r -> r.consumer === :cuda_strong_strong_thread_cap, rs))
            end
        end
    else
        @test_skip "CUDA device required: this pin is about a real kernel launch"
    end
end
@testset "count_live on a device beam is a device reduction: the host count, one integer back, no host copy" begin
    # Plan step 4's review, lead R2-4: `StrongStrongTask`'s `loss_report` (on by
    # default) reconciles every beam at the end of every `execute!` through
    # `count_live`, which copied the six device arrays to the host (48 bytes per
    # Float64 particle). The device count maps the kernels' own `is_live` over
    # the six arrays and sums on the device.
    if CUDA_TESTS_ACTIVE
        n = 100_000
        dead = [1, 2, 777, 50_000, n]
        host = loss_test_rep(n, dead)
        device = Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(host))...)
        @test count_live(host) == n - length(dead)
        @test count_live(device) == count_live(host) && count_dead(device) == length(dead)
        count_live(device)
        bytes = least_allocated(() -> count_live(device))
        @test bytes < 6 * 8 * n ÷ 100          # measured: a few hundred bytes; a host copy is 4.8e6
    else
        @test_skip "CUDA device required: count_live's device route"
    end
end
@testset "Lost-particle masking agrees between CPU and CUDA" begin
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        n = 500
        dead = [5, 77, 133]
        host = loss_test_rep(n, dead)
        survivors = loss_survivor_rep(n, dead)
        device = Phase6DRep((Octopus.CUDA.CuArray(a)
                             for a in coordinate_arrays(host))...)

        ms = (Moment((1, 0, 0, 0, 0, 0)), Moment((0, 0, 1, 0, 0, 0)),
              Moment((2, 0, 0, 0, 0, 0)), Moment((1, 1, 0, 0, 0, 0)),
              Moment((0, 0, 0, 0, 2, 0)), Moment((0, 0, 0, 0, 0, 2)))
        ctx = TrackingContext(turn=3)
        observer = MomentObserver(; name="cuda_mask", orders=2)

        cuda_masked = allow_lost_particles() do
            Octopus._moment_observer_row(ctx, device, ms, observer)
        end
        reference = Octopus._moment_observer_row(ctx, survivors, ms)
        @test cuda_masked ≈ reference atol=1e-18
        @test cuda_masked[1] == 3.0
        # Unmasked, the CUDA reduction is poisoned just like the CPU one.
        @test any(!isfinite,
                  Octopus._moment_observer_row(ctx, device, ms, observer)[2:end])

        # Slicing: the device path drops the dead under every method, and the
        # broadcast comparisons alone would not have -- Inf survives `z <= rb`
        # when rb is itself infinite, and a particle killed through px or py
        # carries an ordinary z.
        for method in (:equal_area, :equal_count, :equal_width, :gaussian)
            sl = LongitudinalSlicing(nslices=4, method=method)
            cuda_slices = allow_lost_particles() do
                Octopus._cuda_longitudinal_slices(device, sl)
            end
            cpu_slices = Octopus.longitudinal_slices(survivors, sl)
            @test cuda_slices.center ≈ cpu_slices.center atol=1e-15
            # The CPU slicing here is of the survivors-only beam, so the masked
            # device weights are its times the live fraction (whole-count
            # shares, owner ruling 2026-11-28).
            @test cuda_slices.weight ≈ cpu_slices.weight .* ((n - length(dead)) / n) atol=1e-15
            @test sum(length, cuda_slices.indices) == n - length(dead)
            @test sum(cuda_slices.weight) ≈ (n - length(dead)) / n
            @test cuda_slices.live == n - length(dead) && cuda_slices.total == n
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "Aperture losses are identical on CPU and CUDA" begin
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        n = 500
        mkline(rec) = (
            compile_runtime(DriftSpec(L=0.5)),
            compile_runtime(ApertureSpec(shape=:rectangle, x_limit=2.0e-3, y_limit=1.0,
                                         name="A", element_id=1, loss_record=rec)),
            compile_runtime(ThinQuadrupoleSpec(k1l=0.05)),
            compile_runtime(ApertureSpec(shape=:ellipse, x_limit=3.0e-3, y_limit=1.5e-3,
                                         name="B", element_id=2, loss_record=rec)))

        cpu = aperture_beam(n)
        cpu_record = LossRecord(["A", "B"], n, cpu.rep)
        track!(cpu.rep, mkline(cpu_record), 5; policy=CPUThreadsExecutionPolicy())

        host = aperture_beam(n)
        device = Phase6DRep((Octopus.CUDA.CuArray(a)
                             for a in coordinate_arrays(host.rep))...)
        gpu_record = LossRecord(["A", "B"], n, device)
        track!(device, mkline(gpu_record), 5; policy=CUDAExecutionPolicy())

        @test loss_counts(gpu_record) == loss_counts(cpu_record)
        c, g = loss_records(cpu_record), loss_records(gpu_record)
        # Byte-identical, which is what the private-slot layout buys over an
        # atomic append: slot i is particle i on both backends, so there is no
        # scheduling-dependent ordering to reconcile.
        @test g.particle_id == c.particle_id
        @test g.turn == c.turn
        @test g.element_id == c.element_id
        @test all(g[k] == c[k] for k in (:x, :px, :y, :py, :z, :pz))
        @test coords_identical(device, cpu.rep)
    else
        @test_skip "CUDA device not available"
    end
end
@testset "Solenoid agrees on CPU and CUDA" begin
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        n = 5000
        mk() = begin
            set_global_rng!(seed=11, method=:philox)
            Beam(n, CPUThreadsBackend, Float64; beta=(0.5, 0.5, 10.0), alpha=(0.0, 0.0, 0.0),
                 emit=(1.0e-3, 1.0e-3, 1.0e-2) .^ 2 ./ (0.5, 0.5, 10.0), cutoff=4.0, rng_id=1,
                 charge=-1.0, mc2=EMASS_EV, E0=1.0e10, npart=1.0e11)
        end
        line = (compile_runtime(SolenoidSpec(L=1.3, ks=1.7)),
                compile_runtime(ThinQuadrupoleSpec(k1l=0.05)),
                compile_runtime(SolenoidSpec(L=0.8, ks=-0.9)))
        cpu = mk(); track!(cpu.rep, line, 20; policy=CPUThreadsExecutionPolicy())
        host = mk()
        device = Phase6DRep((Octopus.CUDA.CuArray(a)
                             for a in coordinate_arrays(host.rep))...)
        track!(device, line, 20; policy=CUDAExecutionPolicy())
        scale = maximum(maximum(abs.(a)) for a in coordinate_arrays(cpu.rep))
        diff = maximum(maximum(abs.(Array(x) .- y))
                       for (x, y) in zip(coordinate_arrays(device), coordinate_arrays(cpu.rep)))
        @test diff / scale < 1.0e-13
        @test all(all(isfinite, a) for a in coordinate_arrays(cpu.rep))
    else
        @test_skip "CUDA device not available"
    end
end
@testset "The CUDA PIC routes record the cells their solves ran on as the CPU does (the owner's answer 14)" begin
    # Plan step 7: `/pic_mesh_cells` is written from what each route settled (per direction since plan step 8,
    # each route naming the direction it settled: its cache key's last entry, `prep12`/`prep21`), and the CUDA routes settle
    # their meshes at their own sites (`_cuda_pic_cached_green_prep!` with a cache, an `else` branch beside
    # each cache guard without one, the node mesh's two methods). Two windows of one CPU and one CUDA task
    # per route family, cache on and off: the same settlement counts, the same cells and ratios to the
    # backends' extent rounding (rtol 1e-9; measured worst 4.0e-15 over the 21 CUDA cases of the plan step 7 probe,
    # result in the unit's report). The CPU side is asserted against its solver in artifact_observers.jl.
    if CUDA_TESTS_ACTIVE
        nx = 16
        function cells(backend; gpic=false, kw...)
            set_global_rng!(seed=11, method=:philox)
            b1 = Beam(2048, backend, Float64; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-8, 1.0e-9, 1.0e-6), npart=1.0e11)
            b2 = Beam(1536, backend, Float64; rng_id=2, beta=(1.0, 1.0, 1.0), emit=(1.0e-8, 1.0e-9, 1.0e-6), npart=1.0e11)
            common = (kbb1=1.0e-10, kbb2=1.0e-10, luminosity_scale=1.0, grid=(nx, nx),
                      slicing=LongitudinalSlicing(nslices=3, method=:equal_area))
            solver = gpic ? GaussianPICPoissonSolver(; common..., kw...) : PICPoissonSolver(; common..., kw...)
            ip = StrongStrongCollision(:ip; poisson_solver=solver)
            lin = Linear6DSpec{Float64}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0), dmu=(0.31, 0.27, 0.02))
            p = tempname() * ".h5"
            policy = backend === CUDABackend ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=2)
            task = StrongStrongTask((ip, lin), (ip, lin); policy=policy, artifact=RunArtifact(p; append=true))
            execute!(task, b1, b2; turns=1)
            execute!(task, b1, b2; turns=1)
            rows = read(TaskOutput(p), :pic_mesh_cells)
            rm(p; force=true)
            return rows
        end
        old_seed, old_method = global_rng_seed(), global_rng_method()
        try
            for (name, kw) in (("wavefront", (;)), ("sequential", (; batch_mode=:sequential)),
                               ("non-indexed", (; cuda_indexed_wavefront=false)),
                               ("quadratic", (; slice_interpolation=:quadratic)),
                               ("node", (; interaction_grid=:node)), ("gpic", (; gpic=true)),
                               ("gpic sequential", (; gpic=true, batch_mode=:sequential)))
                for cache in (true, false)
                    c = cells(CPUThreadsBackend; green_cache=cache, kw...)
                    g = cells(CUDABackend; green_cache=cache, kw...)
                    @testset let route = name, green_cache = cache
                        # one row per window and direction (plan step 8, the owner's answer 5 of 2026-12-08)
                        @test g.slot == c.slot == [1, 1, 2, 2] && g.source_beam == c.source_beam == [1, 2, 1, 2]
                        @test g.solves == c.solves && all(>(0), g.solves)
                        @test g.cached_solves == c.cached_solves == (cache ? c.solves : [0, 0, 0, 0])
                        for k in (:requested_cell_x, :requested_cell_y, :effective_cell_x, :effective_cell_y,
                                  :ratio_x_min, :ratio_x_mean, :ratio_x_max, :ratio_y_min, :ratio_y_mean, :ratio_y_max)
                            @test isapprox(getproperty(g, k), getproperty(c, k); rtol=1.0e-9)
                        end
                        cache || @test all(==(1.0), g.ratio_x_max) && all(==(1.0), g.ratio_y_min)
                    end
                end
            end
        finally
            set_global_rng!(seed=old_seed, method=old_method)
        end
    else
        @test_skip "CUDA device not available: the CUDA routes' /pic_mesh_cells records are not checked"
    end
end
_segments_probe_kernel(x) = nothing
@testset "GPU line segments: the parameter limit is CUDA.jl's, and every form changes the launch at its consumer" begin
    # docs/design/gpu_line_segments.md (plan step 8), D3, D5 to D11. (1) The limit is a copy of CUDA.jl's rule
    # (`_cuda_param_limit`); held to the original here: a kernel whose arguments total exactly the limit
    # compiles, one byte more is refused with CUDA.jl's own message. (2) On the FODO cell (+ sextupole), each
    # form changes what the launch does, read off the `:cuda_fused_launch` and `:tracking_turn_timing`
    # receipts, and the tracked coordinates are bitwise those of `:auto`'s one kernel (these kinds split
    # bitwise in the probe of the note's section 3.2). (3) `SegmentCuts` by name and `SubLines` on a ring of
    # cells; their refusals by name before any turn. (4) A bare `track!` refuses an explicit form before it
    # tracks anything; `MaxSegment` there is the one kernel's arithmetic, with a context and without.
    if CUDA_TESTS_ACTIVE
        CU = Octopus.CUDA
        lim = Octopus._cuda_param_limit(0)
        ks = Base.aligned_sizeof(Octopus._cuda_core().KernelState)
        compiles(N) = try
            Octopus.CUDA.@cuda launch=false _segments_probe_kernel(ntuple(_ -> 0x01, N))
            true
        catch err
            occursin("too much parameter memory", sprint(showerror, err)) || rethrow()
            false
        end
        @test compiles(lim - ks)
        @test !compiles(lim - ks + 1)
        gbeam() = (h = Octopus._cuda_split_point_beam(Float64);   # CUDA against CUDA: no cross-backend reader
            Beam(Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(h))...), CUDAExecutionPolicy();
                 reference=ReferenceParticle(:proton; E0=275.0e9)))
        host(b) = Tuple(Array(a) for a in coordinate_arrays(b))
        function run(line, seg; turns=3)
            b = gbeam()
            audit = ExecutionAudit()
            task = TrackingTask(line; policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=seg)), loss_report=false)
            with_execution_audit(audit) do
                execute!(task, b; turns=turns)
                CU.synchronize()
            end
            r = execution_receipts(audit)
            return host(b), [x.values for x in r if x.consumer === :cuda_fused_launch],
                   only(x.values for x in r if x.consumer === :tracking_turn_timing)
        end
        fodo = Octopus._lattice_cell_specs(:fodo; sextupole=true)
        ref, fa, ta = run(fodo, :auto)
        @test length(fa) == 3 && all(v -> v.segments == 1 && v.segment_starts == (1,) && v.segment_rule === :auto, fa)
        @test all(v -> v.fixed_bytes + only(v.segment_bytes) <= v.limit_bytes == lim, fa) && ta.fast_path && ta.segment_cuts == ()
        one_op = maximum(fa[1].segment_bytes)   # the whole line's bytes; each operation's is smaller
        for (seg, segments, starts, cuts) in ((MaxSegment(elements=1), 5, (1, 2, 3, 4, 5), ()),
                                             (MaxSegment(elements=2), 3, (1, 3, 5), ()),
                                             (MaxSegment(bytes=one_op - 1), nothing, nothing, ()),
                                             (SegmentCuts(3), 1, (1,), (3,)),
                                             (SegmentCuts(2, 4), 1, (1,), (2, 4)))
            x, f, t = run(fodo, seg)
            @testset let form = seg
                @test x == ref                                   # bitwise: a split of these kinds
                @test t.segment_cuts == cuts && t.fast_path == isempty(cuts)
                if segments === nothing
                    @test all(v -> v.segments > 1 && all(<=(one_op - 1), v.segment_bytes), f)
                else
                    @test all(v -> v.segments == segments && v.segment_starts == starts, f)
                    @test length(f) == 3 * (length(cuts) + 1)    # one launch per piece per turn
                end
            end
        end
        cell = BeamLine("CELL", QuadrupoleSpec(L=0.3, k1=1.6, nst=2), DriftSpec(L=1.2),
                        QuadrupoleSpec(L=0.3, k1=-1.6, nst=2), DriftSpec(L=1.2))
        girder = BeamLine("GIRDER", QuadrupoleSpec(L=0.2, k1=0.1), DriftSpec(L=0.2); x_offset=1.0e-5)
        ring = BeamLine("RING", cell, cell, cell, girder, cell)
        rref, _, _ = run(ring, :auto)
        for (seg, cuts, first_paths) in ((SubLines(), (5, 9, 13, 14), "operation 5, RING/CELL[2]/QUADRUPOLE"),
                                         (SubLines(per_segment=2), (9, 14), "operation 9, RING/CELL[3]/QUADRUPOLE"),
                                         (SegmentCuts("RING/CELL[2]"), (5,), "operation 5, RING/CELL[2]/QUADRUPOLE"),
                                         (SegmentCuts("RING/GIRDER"), (13,), "operation 13, RING/GIRDER"))
            x, f, t = run(ring, seg)
            @testset let form = seg
                @test x == rref && t.segment_cuts == cuts && t.segment_paths[2] == first_paths && t.segment_fallback == ()
                @test length(f) == 3 * (length(cuts) + 1)
                # the requested form in its own spelling on the timing receipt (the launch sees `:auto`; R3-8)
                @test t.segment_rule == seg && all(v -> v.segment_rule === :auto, f)
            end
        end
        refusal(f) = try
            f(); "ACCEPTED"
        catch err
            err isa ArgumentError ? sprint(showerror, err) : rethrow()
        end
        for (seg, line, words, remedy) in (
                (SegmentCuts("RING/GIRDER/QUADRUPOLE"), ring, "reaches a member of the kept-whole line `RING/GIRDER`", SegmentCuts("RING/GIRDER")),
                (SegmentCuts("RING/NOPE"), ring, "matches no placement", SegmentCuts("RING/CELL[2]")),
                (SegmentCuts(99), ring, "has 17 operations; a cut is the position", SegmentCuts(17)),
                (SegmentCuts(5, "RING/CELL[2]"), ring, "reaches position 5 twice", SegmentCuts(5)),
                (SubLines(level=2), ring, "has no sub-line at level 2 (its deepest is 1)", SubLines(level=1)),
                (SubLines(), fodo, "has no sub-line at any level", MaxSegment(elements=2)))
            b = gbeam()
            before = host(b)
            m = refusal(() -> execute!(TrackingTask(line; policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=seg)),
                                                    loss_report=false), b; turns=1))
            @testset let form = seg
                @test occursin(words, m) && host(b) == before          # refused before any turn
                @test refusal(() -> run(line, remedy; turns=1)) == "ACCEPTED"
            end
        end
        elems = Tuple(compile_runtime(s) for s in fodo)
        b = gbeam()
        before = host(b)
        m = refusal(() -> track!(b.rep, elems, 1; policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=SegmentCuts(3)))))
        @test occursin("on a bare `track!`: `SegmentCuts` and `SubLines` are resolved against", m) && host(b) == before
        for with_context in (true, false)
            b1, b2 = gbeam(), gbeam()
            if with_context
                track!(b1.rep, elems, 4; policy=CUDAExecutionPolicy(), context=TrackingContext())
                track!(b2.rep, elems, 4; policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=MaxSegment(elements=2))),
                       context=TrackingContext())
            else
                pa = Octopus.ResolvedCUDAExecutionPolicy(0, 256, :auto)
                pb = Octopus.ResolvedCUDAExecutionPolicy(0, 256, :auto, MaxSegment(elements=2))
                Octopus._with_execution_policy(() -> track!(b1.rep, elems, 4, pa), pa)
                Octopus._with_execution_policy(() -> track!(b2.rep, elems, 4, pb), pb)
            end
            CU.synchronize()
            @testset let with_context = with_context
                @test host(b1) == host(b2)
            end
        end
    else
        @test_skip "CUDA device not available: the segmented launch, its receipts and its refusals are not checked"
    end
end
@testset "GPU line segments: the 1024-operation fixture launches above the old one-kernel cap, and a moving split is within its class" begin
    # The large-tuple row's closure (docs/design/gpu_line_segments.md, D14): the stage-0 fixture of 1024
    # operations, refused until plan step 8 ("35.242 KiB exceeds the 31.996 KiB limit" in Float32, 66.242 in
    # Float64), launches under `segments = :auto` in 2 segments (Float32) and 3 (Float64), every segment
    # within the limit, the turn advanced, and its coordinates held against the CPU's (the large-line host
    # plan) to a bound stated here, not a row of the then regime table (the coordinator's decision of 2026-12-08:
    # a row cost every reader of the table, the gate's CUDA arm and the class testset minutes for one
    # fixture; the owner's direction: a fixture's few-ulp agreement is a stated tolerance). The bound is the
    # x4 rule on the measurement of 2026-12-08 (tree 7def736 + unit SG's phase 2, NVIDIA RTX 4500 Ada; the
    # fixture as below, CPU threads against CUDA `:auto`, every turn count 1 to 3, the counts the per-kind
    # classes were measured at then (400, 1024, 2000, 10000), the point's beam and RNG; script and log unit SG's
    # /tmp/claude-octopus-plan8/SG/p2/d14_measure.jl and .log): the worst coordinate 175 ulps of its scale in
    # Float64 (px, 3 turns, 10000 particles) and 48.5 in Float32 (x, 2 turns, 10000), so 1024 and 256. This
    # check runs inside that point: one turn, the suite's count, the point's RNG.
    # And the split class (D13) on the line its maximum lies on: the mixed line cut before its patch moves in
    # both precisions within two turns (on 7def736's kernels 25 and 26 ulps of px's scale after one; on the
    # merged tree 35ede04 4.0 in Float64 and 1.0 in Float32 at turn 2, Float32 bitwise at turn 1) and is
    # JUDGED within `_cuda_split_bound` at the class's point.
    if CUDA_TESTS_ACTIVE
        CU = Octopus.CUDA
        rng = Octopus._cross_backend_point_rng()
        for T in (Float32, Float64)
            fixture = map(sp -> Octopus._cross_backend_in_precision(sp, T), Octopus._cuda_split_stage0_fixture(Float64))
            bound = T === Float64 ? 1024 : 256          # ulps of a coordinate's scale, the x4 rule above
            # a CPU/CUDA reader of the suite: the suite's count (`_cross_backend_reader_particles().suite`)
            base = Octopus._contract_default_initial_rep(Octopus._CROSS_BACKEND_SUITE_PARTICLES, T)
            run(policy) = begin
                set_global_rng!(seed=rng.seed, method=rng.method)
                rep = policy isa CUDAExecutionPolicy ? Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(base))...) :
                                                        Phase6DRep((copy(a) for a in coordinate_arrays(base))...)
                audit = ExecutionAudit()
                task = TrackingTask(fixture; policy=policy, loss_report=false)
                with_execution_audit(audit) do
                    execute!(task, rep; turns=1)
                    CU.synchronize()
                end
                (Phase6DRep((Array(a) for a in coordinate_arrays(rep))...), task.next_turn[],
                 [x.values for x in execution_receipts(audit) if x.consumer === :cuda_fused_launch])
            end
            device, turn_d, receipts = run(CUDAExecutionPolicy())
            host, turn_h, _ = run(CPUThreadsExecutionPolicy())
            v = only(receipts)
            agreement = Octopus._cross_backend_agreement(host, device)
            coords = (:x, :px, :y, :py, :z, :pz)
            worst = maximum(getfield(agreement, k).bitwise ? 0.0 : getfield(agreement, k).ulps_of_scale for k in coords)
            lost = sum(getfield(agreement, k).lost_one_backend for k in coords)
            @testset let precision = T
                @test v.segments == (T === Float32 ? 2 : 3) && v.segment_starts == (T === Float32 ? (1, 929) : (1, 494, 985))
                @test all(b -> b + v.fixed_bytes <= v.limit_bytes, v.segment_bytes) && length(v.blocks) == v.segments
                @test turn_d == turn_h == 1
                @test lost == 0 && worst <= bound
            end
        end
        # Two turns: on 35ede04 (KR's face rewrites) the Float32 cut before the patch is bitwise at turn 1 and
        # moves at turn 2 (by_turn 0.0, 1.0, 7.0, ...; Float64 2.0, 4.0, ...: the coordinator's full split point,
        # result/gpu_line_segments_split/split_class.toml, and reviewer R3's lead R3-11), so one turn left the
        # Float32 anti-vacuity red. Re-read the first moving turn from the class table at every `--write`.
        pin_turns = 2
        for T in (Float32, Float64)
            mixed = only(l for (k, l) in Octopus._cuda_split_point_lines(T) if k == "mixed line")
            base = Octopus._cuda_split_point_beam(T)
            run(seg) = begin
                set_global_rng!(seed=rng.seed, method=rng.method)
                b = Beam(Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(base))...), CUDAExecutionPolicy();
                         reference=ReferenceParticle(:proton; E0=275.0e9))
                execute!(TrackingTask(mixed; policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=seg)),
                                      loss_report=false), b; turns=pin_turns)
                CU.synchronize()
                Phase6DRep((Array(a) for a in coordinate_arrays(b))...)
            end
            agreement = Octopus._cross_backend_agreement(run(SegmentCuts(11)), run(:auto))
            judgement = Octopus._cuda_split_judgement(agreement; elements=mixed, turns=pin_turns, beam=base, rng=rng)
            @testset let precision = T
                @test !all(k -> getfield(agreement, k).bitwise, (:x, :px, :y, :py, :z, :pz))   # the cut moves (anti-vacuity)
                @test judgement.judged && isempty(judgement.violations)
            end
        end
    else
        @test_skip "CUDA device not available: the 1024-operation fixture and the split class are not checked"
    end
end

@testset "Every CUDA launch and kernel compile in src/ and ext/ takes a checked, capped or fixed thread count (a parser pin)" begin
    # Reviewer R3's leads R3-7 and R3b-4 (fix units FX-SG, FX-SG2): every `CUDA.@cuda` line under src/ (every
    # directory, src/tasks/strongstrong/ included) and ext/ is classified. A LAUNCH is in a function this table
    # names, or in a strong-strong CUDA file whose launch sites the pins above enumerate one by one ("Every raw
    # CUDA PIC launch site is pinned ...", the thread-cap pins). A COMPILE (`launch = false`) is in a function
    # this table names: a compiled kernel launched later with the policy's count must have its count checked,
    # so a compile-then-launch elsewhere fails here by name. Host-only: runs on every lane.
    root = pkgdir(Octopus)
    function jl_files(dir)
        out = String[]
        isdir(dir) || return out
        for (d, _, fs) in walkdir(dir), f in fs
            endswith(f, ".jl") && push!(out, joinpath(d, f))
        end
        return out
    end
    files = vcat(jl_files(joinpath(root, "src")), jl_files(joinpath(root, "ext")))
    launchers = Dict(
        "_cuda_launch_track_kernel!" => "the fused tracker's launch, reached only after `_cuda_check_fused_threads` " *
                                        "(and the pre-flight) checked its kernel against the policy's count",
        "_moment_observer_row" => "the fused moment kernel: a fixed `_CUDA_MOMENT_THREADS`, not the policy's count")
    compilers = Dict(
        "_cuda_check_fused_threads" => "the fused tracker's thread check itself (reads `maxthreads`)",
        "_cuda_fused_occupancy_blocks" => "the occupancy query; the kernel launches through `_cuda_launch_track_kernel!`",
        "_cuda_strong_beam_kernel" => "a weak-strong kernel's builder; its launch and the pre-flight call " *
                                      "`_cuda_check_kernel_threads` on it",
        "_cuda_wrapped_strong_beam_kernel" => "the wrapped weak-strong kernel's builder; checked the same way",
        "_cuda_launch_capped!" => "the strong-strong launch that caps the count at the kernel's `maxthreads` (F-2)")
    strong_strong_pinned = ("pic_cuda.jl", "gaussian_pic_cuda.jl", "spectral_cuda.jl")
    function classify(text, file)
        text_lines = split(text, '\n')
        n_compile, by_launcher, unnamed = 0, Dict{String,Int}(), String[]   # names apart from the totals below
        for (i, line) in enumerate(text_lines)
            code = strip(line)
            (occursin("CUDA.@cuda", code) && !startswith(code, "#")) || continue
            k = findlast(j -> match(r"^\s*(?:(?:Base\.)?@\w+\s+)*function\s+([A-Za-z_][A-Za-z_0-9!]*)\(", text_lines[j]) !== nothing, 1:i)
            name = k === nothing ? "(top level)" : match(r"function\s+([A-Za-z_][A-Za-z_0-9!]*)\(", text_lines[k]).captures[1]
            if occursin(r"launch\s*=\s*false", code)
                n_compile += 1
                haskey(compilers, name) || push!(unnamed, "$(basename(file)):$(i) compiles in $(name)")
            elseif haskey(launchers, name)
                by_launcher[name] = get(by_launcher, name, 0) + 1
            elseif !(basename(file) in strong_strong_pinned)
                push!(unnamed, "$(basename(file)):$(i) launches in $(name)")
            end
        end
        return (compiles=n_compile, launches=by_launcher, unclassified=unnamed)
    end
    compiles, launches, unclassified = 0, Dict{String,Int}(), String[]
    for file in files
        r = classify(read(file, String), file)
        compiles += r.compiles
        mergewith!(+, launches, r.launches)
        append!(unclassified, r.unclassified)
    end
    @testset let unclassified_cuda_sites = unclassified
        @test isempty(unclassified)
    end
    @test launches == Dict("_cuda_launch_track_kernel!" => 4, "_moment_observer_row" => 2)
    @test compiles >= 8          # the fused check and occupancy (4), the weak-strong builders (3), the capped launch (1)
    # every directory under src/ was read, the ones the first pin missed among them (R3b-4)
    @test all(d -> any(f -> occursin(joinpath("src", d) * "/", f), files),
              ("beam", "analysis", "elements", "track", "tasks", joinpath("tasks", "strongstrong"), "knobs", "lattice"))
    @test occursin("threads = _CUDA_MOMENT_THREADS", read(joinpath(root, "src", "tasks", "BeamObservers.jl"), String))
    # the weak-strong launches run the kernel their builder compiled, after the check
    weak = read(joinpath(root, "src", "track", "strong_beam_track.jl"), String)
    @test count("_cuda_check_kernel_threads(kernel", weak) == 3
    # synthetic omissions: a new launch with the policy's count, and a compile-then-launch, in unclassified
    # functions and in a directory the first pin did not read, are named
    @test classify("function new_launch!(rep, policy)\n    CUDA.@cuda threads=policy.threads blocks=1 k!(rep)\nend",
                   "src/beam/synthetic.jl").unclassified == ["synthetic.jl:2 launches in new_launch!"]
    @test classify("function compile_then_launch!(rep, policy)\n    k = CUDA.@cuda launch=false k!(rep)\n" *
                   "    k(rep; threads=policy.threads)\nend", "src/analysis/synthetic.jl").unclassified ==
          ["synthetic.jl:2 compiles in compile_then_launch!"]
end

@testset "The pre-flight checks every kind the CUDA elementwise walker lifts, through the launch's own walker" begin
    # Reviewer R3's lead R3b-4 (fix unit FX-SG2): the pre-flight (`_cuda_preflight!`) and the launch walk a
    # line through ONE walker, `_cuda_walk_elementwise`, so they cut it into the same fused runs and lifted
    # elements by construction; the per-kind handlers are two method sets, `_track_cuda_elementwise!` (the
    # launch) and `_cuda_preflight_elementwise!` (the check), held equal here, and a kind with no pre-flight
    # method is refused by name at the pre-flight (never a silent pass). Host-only.
    kinds(f) = Set(m.sig.parameters[3] for m in methods(f) if m.sig.parameters[3] !== Any)
    launch_kinds = kinds(Octopus._track_cuda_elementwise!)
    check_kinds = kinds(Octopus._cuda_preflight_elementwise!)
    @test !isempty(launch_kinds)
    @testset let lifted_without_preflight = setdiff(launch_kinds, check_kinds), preflight_without_launch = setdiff(check_kinds, launch_kinds)
        @test isempty(lifted_without_preflight) && isempty(preflight_without_launch)
    end
    # synthetic omission: a kind the launch learns and the check does not is named
    struct _SyntheticLifted end
    @test setdiff(union(launch_kinds, Set([_SyntheticLifted])), check_kinds) == Set([_SyntheticLifted])
    # the fallback refuses by name
    err = try
        Octopus._cuda_preflight_elementwise!(nothing, _SyntheticLifted(), nothing, nothing); nothing
    catch e
        e
    end
    @test err isa ArgumentError && occursin("owns no `_cuda_preflight_elementwise!` method", sprint(showerror, err))
    # both walks are the one walker's users (read off the source, so a hand copy fails here)
    src = read(joinpath(pkgdir(Octopus), "src", "track", "phase6d_track.jl"), String)
    @test occursin(r"_cuda_preflight_walk!\(rep, elems, policy, ctx\) =\s*\n\s*_cuda_walk_elementwise\(", src)
    @test occursin(r"_track_cuda_policy_elementwise!\(rep, elems::Tuple, policy, ctx, stream\) =\s*\n\s*_cuda_walk_elementwise\(", src)
    @test count("function _cuda_walk_elementwise(", src) == 1 && count("elseif _requires_cuda_elementwise(elem, ctx)", src) == 1
end

# A task-level action for the thread testset below (reviewer R3's lead R3b-2): it moves px, so a refusal that
# leaves the beam untouched shows the pre-flight ran before the turn's actions.
struct _SegmentsTestKick <: Octopus.AbstractBeamAction end
Octopus.apply_action!(::_SegmentsTestKick, ctx::TrackingContext, rep) = (coordinate_arrays(rep)[2] .+= 1.0e-6; nothing)

@testset "GPU fused launch: a thread count the line's kernel cannot launch with is refused by name before the launch, every segment checked" begin
    # Found by unit ME (plan step 8) on case L, the class of the 2026-10-18 audit's F-2: the policy checks the
    # device's ceiling (1024), not the kernel's, and on 7def736's kernels case L's 81 operations compiled to
    # 172 registers, 256 threads per block at most (RTX 4500 Ada, plain process; fewer under
    # `--check-bounds=yes`; on the merged tree it launches at 512 in a plain process, so the count refused
    # here is read from CUDA, `maxthreads + 32`). Red on
    # 7def736 at threads 512 and 1024, task and bare `track!` alike: CUDA's "Grid dimensions CuDim3(0, 1, 1)
    # are not positive" (the occupancy rule's 0 blocks), an ErrorException after the run had started (unit SG's
    # /tmp/claude-octopus-plan8/SG/p2/threads_red.log). Now refused by name before the launch with the
    # kernel's own maximum and a thread count that launches, which is then shown to run; the beam and the turn
    # are untouched by the refusal; a cut launch checks every segment's kernel before any segment runs; an
    # explicit block count is refused the same way. The kernel's maximum is read here from CUDA, not copied.
    if CUDA_TESTS_ACTIVE
        CU = Octopus.CUDA
        caseL = only(l for (k, l) in Octopus._cuda_split_point_lines(Float64) if k == "BBSCL case L, 8 cells")
        gbeam() = (h = Octopus._cuda_split_point_beam(Float64);   # CUDA against CUDA: no cross-backend reader
            Beam(Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(h))...), CUDAExecutionPolicy();
                 reference=ReferenceParticle(:proton; E0=275.0e9)))
        host(b) = Tuple(Array(a) for a in coordinate_arrays(b))
        launch(threads; kw...) = CUDAExecutionPolicy(launch=CUDALaunchConfig(; threads=threads, kw...))
        probe = gbeam()
        elems = Octopus._physics_line(Octopus._runtime_entries(TrackingTask(caseL), probe.rep))
        kernel = Octopus.CUDA.@cuda launch=false Octopus.cuda_track_kernel!(probe.rep, elems, 1, TrackingContext())
        usable = CU.maxthreads(kernel)
        device_max = CU.attribute(CU.device(), CU.DEVICE_ATTRIBUTE_MAX_THREADS_PER_BLOCK)
        remedy = usable - usable % 32
        over = usable + 32
        if over > device_max
            @test_skip "case L's kernel launches at the device's ceiling ($(device_max)) on this device: no thread count to refuse"
        else
            refusal(f) = try
                f(); "ACCEPTED"
            catch err
                err isa ArgumentError ? sprint(showerror, err) : "NOT AN ArgumentError: " * sprint(showerror, err)
            end
            # a TrackingTask, the occupancy rule (`blocks = :auto`) and an explicit block count
            for kw in ((), (blocks=64,))
                b = gbeam()
                before = host(b)
                task = TrackingTask(caseL; policy=launch(over; kw...), loss_report=false)
                msg = Ref("")
                audit = with_execution_audit() do      # returns the audit, so the message is kept in a Ref
                    msg[] = refusal(() -> execute!(task, b; turns=1))
                end
                @testset let route = (:task, kw)
                    @test occursin("CUDALaunchConfig(threads = $(over)) cannot launch the fused tracking kernel of this line (81 operation(s))", msg[])
                    @test occursin("at most $(usable) threads per block", msg[]) && occursin("registers per thread", msg[])
                    @test occursin("`CUDALaunchConfig(threads = $(remedy))` or fewer", msg[])
                    @test host(b) == before && task.next_turn[] == 0
                    @test !any(r -> r.consumer === :cuda_fused_launch, execution_receipts(audit))
                end
            end
            # the bare track!, contextless and with a context
            let b = gbeam(), before = host(gbeam())
                @test occursin("at most $(usable) threads per block",
                               refusal(() -> track!(b.rep, elems, 1; policy=launch(over))))
                @test occursin("at most $(usable) threads per block",
                               refusal(() -> track!(b.rep, elems, 1; policy=launch(over), context=TrackingContext())))
                @test host(b) == before
            end
            # a cut launch: every segment's kernel is checked before any segment runs
            let b = gbeam(), before = host(gbeam())
                msg = refusal(() -> execute!(TrackingTask(caseL; policy=launch(over; segments=MaxSegment(elements=41)),
                                                          loss_report=false), b; turns=1))
                @test occursin(r"cannot launch segment \d of 2 of this line's cut launch \(operations \d+ to \d+\)", msg)
                @test host(b) == before
            end
            # the remedy launches, and is the default's arithmetic (each particle is tracked alone)
            ran = gbeam()
            execute!(TrackingTask(caseL; policy=launch(remedy), loss_report=false), ran; turns=2)
            default = gbeam()
            execute!(TrackingTask(caseL; policy=CUDAExecutionPolicy(), loss_report=false), default; turns=2)
            CU.synchronize()
            @test host(ran) == host(default)
        end
        # The neighbours: the weak-strong kernels take the policy's threads too (src/track/strong_beam_track.jl).
        # Measured on 7def736 at 512 threads, both died with CUDA's "Block register count exceeds device limit"
        # (the bare Gaussian beam's kernel 166 registers, the wrapped beam's 234; unit SG's
        # /tmp/claude-octopus-plan8/SG/p2/threads_neighbours.log); 166 x 512 exceeds the 65536 registers a
        # block holds on every CUDA device. Now refused by name, and the count the refusal names launches.
        # And refused BEFORE ANYTHING MOVES (reviewer R3's lead R3-13; red on 35ede04: the fused drift before
        # the beam had run when the beam's kernel was refused, "beam untouched? false; next_turn 0"): every
        # kernel of the call, and of a task's turn plan, is checked before the first launch
        # (`_cuda_preflight!`), on the fast loop, on a task's plan (here cut by `SegmentCuts(2)`, so the drift
        # and the beam are two plan segments) and on the bare `track!`.
        for (shape, which) in ((:round_between_drifts, "the Gaussian strong beam's kernel"),
                               (:elliptic_between_drifts, "the wrapped strong beam's kernel"))
            line = Octopus._cross_backend_strong_beam_line(shape)
            moved = Dict{Symbol,Any}()
            # (the misaligned elliptic line compiles to one kept-whole operation: no plan cut applies to it)
            for route in (shape === :round_between_drifts ? (:fast, :plan, :bare) : (:fast, :bare))
                b = gbeam()
                before = host(b)
                task = TrackingTask(line; policy=launch(512; (route === :plan ? (segments=SegmentCuts(2),) : ())...),
                                    loss_report=false)
                route_msg = try
                    if route === :bare
                        elems = Octopus._physics_line(Octopus._runtime_entries(TrackingTask(line), b.rep))
                        track!(b.rep, elems, 1; policy=launch(512), context=TrackingContext())
                    else
                        execute!(task, b; turns=1)
                    end
                    "ACCEPTED"
                catch err
                    err isa ArgumentError ? sprint(showerror, err) : "NOT AN ArgumentError: " * sprint(showerror, err)
                end
                moved[route] = (occursin("cannot launch $(which)", route_msg), host(b) == before, task.next_turn[] == 0)
            end
            @testset let weak_strong_untouched = (shape, moved)
                @test all(v -> v == (true, true, true), values(moved))
            end
            msg = try
                execute!(TrackingTask(line; policy=launch(512), loss_report=false), gbeam(); turns=1); "ACCEPTED"
            catch err
                err isa ArgumentError ? sprint(showerror, err) : "NOT AN ArgumentError: " * sprint(showerror, err)
            end
            m = match(r"`CUDALaunchConfig\(threads = (\d+)\)` or fewer", msg)
            @testset let weak_strong = shape
                @test occursin("CUDALaunchConfig(threads = 512) cannot launch $(which)", msg) && m !== nothing
                if m !== nothing
                    b = gbeam()
                    execute!(TrackingTask(line; policy=launch(parse(Int, m.captures[1])), loss_report=false), b; turns=1)
                    CU.synchronize()
                    @test all(a -> all(isfinite, Array(a)), coordinate_arrays(b))
                end
            end
        end
        # Before the turn's task-level actions (reviewer R3's lead R3b-2; red on bcbb08b: "untouched? false; px
        # moved by the action only? true"): an action that moves px, then a turn whose plan is refused.
        refused_text(f) = try
            f(); "ACCEPTED"
        catch err
            err isa ArgumentError ? sprint(showerror, err) : "NOT AN ArgumentError: " * sprint(showerror, err)
        end
        let line = Octopus._cross_backend_strong_beam_line(:round_between_drifts), b = gbeam(), before = host(b)
            task = TrackingTask(line; policy=launch(512), loss_report=false,
                                hooks=(ScheduledAction(_SegmentsTestKick(), AlwaysSchedule()),))
            msg = refused_text(() -> execute!(task, b; turns=1))
            @testset let route = :task_with_action
                @test occursin("cannot launch the Gaussian strong beam's kernel", msg)
                @test host(b) == before && task.next_turn[] == 0
            end
        end
        # A StrongStrongTask's turn (reviewer R3's lead R3b-1; red on bcbb08b: line block 1 and the collision ran
        # before block 2's kernel was refused, both beams moved): lines (thin quadrupole, IP, drift) for both beams,
        # a thread count the first block's kernel takes and the drift's does not, both read from CUDA.
        let probe_rep = gbeam().rep, ctx = TrackingContext()
            limit(specs) = (e = Tuple(compile_runtime(sp) for sp in specs);
                            CU.maxthreads(Octopus.CUDA.@cuda(launch=false, Octopus.cuda_track_kernel!(probe_rep, e, 1, ctx))))
            first_block, second_block = (ThinQuadrupoleSpec(k1l=1.0e-4),), (DriftSpec(L=0.5),)
            u1, u2 = limit(first_block), limit(second_block)
            if u2 + 32 > u1 - u1 % 32
                @test_skip "the drift's kernel launches wherever the thin quadrupole's does here ($(u2) / $(u1)): no strong-strong thread count to refuse"
            else
                ss_threads = u2 + 32
                ss_policy = CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=ss_threads))
                sl = LongitudinalSlicing(nslices=3, method=:normal_quantile)
                mkb() = Beam(4000, ss_policy, Float64; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                             emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
                             rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
                set_global_rng!(seed=123, method=:philox)
                b1, b2 = mkb(), mkb()
                before1, before2 = host(b1), host(b2)
                ip = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver(; slicing=sl))
                ss_task = StrongStrongTask((first_block..., ip, second_block...), (first_block..., ip, second_block...);
                                           policy=ss_policy)
                msg = refused_text(() -> execute!(ss_task, b1, b2; turns=1))
                CU.synchronize()
                @testset let route = (:strong_strong, ss_threads)
                    @test occursin("CUDALaunchConfig(threads = $(ss_threads)) cannot launch", msg)
                    @test host(b1) == before1 && host(b2) == before2
                end
            end
        end
    else
        @test_skip "CUDA device not available: the fused launch's thread check is not exercised"
    end
end

@testset "GPU line segments: measure_execution judges actual windows by G on both sides of the old calibration" begin
    if CUDA_TESTS_ACTIVE
        CU = Octopus.CUDA
        rng = Octopus._cross_backend_point_rng()
        mixed = only(l for (k, l) in Octopus._cuda_split_point_lines(Float64) if k == "mixed line")
        beam() = Beam(Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(Octopus._cuda_split_point_beam(Float64)))...),
                      CUDAExecutionPolicy(); reference=ReferenceParticle(:proton; E0=275.0e9))
        variants = ["one kernel" => CUDAExecutionPolicy(),
                    "cut before the patch" => CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=SegmentCuts(11)))]
        set_global_rng!(seed=rng.seed, method=rng.method)
        at = measure_execution(TrackingTask(mixed; loss_report=false), beam(); variants=variants, turns=1, repeats=1)
        v = at.variants[2]
        @test !all(r -> r.bitwise, v.comparison)                                  # the cut moves (anti-vacuity)
        @test v.matches && v.judged_by === :generic
        @test v.fit.other_turns == 2 && length(v.fit.other_calls) == 1
        turns_off = Octopus._CUDA_SPLIT_TURNS + 1
        off = measure_execution(TrackingTask(mixed; loss_report=false), beam(); variants=variants, turns=turns_off, repeats=1)
        w = off.variants[2]
        @test !all(r -> r.bitwise, w.comparison)
        @test w.judged_by === :generic && occursin("CPU perturbations", w.match_reason)
        @test w.matches == any(r -> r.label == w.label, best(off; planned_turns=10).ranked)
    else
        @test_skip "CUDA device not available: measure_execution's segment variants (D15) are not judged"
    end
end

@testset "A CUDA placement checks the first nonempty beam and each loss mask before actions" begin
    if !CUDA_TESTS_ACTIVE
        @test_skip "CUDA unavailable for moving-frame launch admission"
    else
        O = Octopus
        rep(n) = Phase6DRep(ntuple(_ -> O.CUDA.zeros(Float64,n),6)...)
        g = GaussianStrongBeamSpec(kbb=1e-9,beta=(1.,1.),sigma=(1e-3,1e-3),ns=1,x_offset=1e-5*TURN)
        t = TrackingTask((g,);policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=1024)),
                         loss_report=false,hooks=(_SegmentsTestKick(),))
        execute!(t,rep(0))
        b = rep(1)
        @test_throws "wrapped strong beam" execute!(t,b)
        @test Array(b.px) == [0.] && t.next_turn[] == 1
        p = CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=32))
        task = TrackingTask((g,);policy=p,loss_report=false,hooks=(_SegmentsTestKick(),))
        for enabled in (false,true)
            allow_lost_particles(;enabled) do
                execute!(task,b)
                @test O.active_live_mask() isa O.LiveMask{enabled}
            end
        end
        @test length(task.plan_cache) == 2
    end
end

@testset "Bare CUDA tracking checks precision before device compilation or luminosity changes" begin
    O = Octopus
    failure(f) = try
        f()
        nothing
    catch e
        e
    end
    # The resolved entries can exit on an empty representation without a
    # device. Even that path writes the stored luminosity on a valid turn.
    resolved = O.ResolvedCUDAExecutionPolicy(0, 256, :auto)
    for k in (:thin_strong_beam, :gaussian_strong_beam), args in ((), (TrackingContext(),))
        op = compile_runtime(example_spec(ElementSpec{k}))
        op.last_luminosity = 7
        empty32 = Phase6DRep(ntuple(_ -> Float32[], 6)...)
        err = failure(() -> track!(empty32, op, 1, resolved, args...))
        @test err isa ArgumentError && occursin(string(nameof(typeof(op))), err.msg)
        @test op.last_luminosity == 7
        empty64 = Phase6DRep(ntuple(_ -> Float64[], 6)...)
        @test track!(empty64, op, 1, resolved, args...) === nothing
        @test iszero(op.last_luminosity)
    end

    if CUDA_TESTS_ACTIVE
        CU = O.CUDA
        device(T) = Phase6DRep(ntuple(d -> CU.CuArray(T[1e-4*d*i for i in 1:3]), 6)...)
        snapshot(r) = map(Array, coordinate_arrays(r))
        spec = ThinRFCavitySpec{Float64}(197e6; gamma0=100.,
            strength=1e-4*(1 + WhiteNoise(5e-3; rng_id=O._unheld_rng_id(6804))))
        cavity = compile_runtime(spec)
        @test cavity isa TurnModulated && cavity.inner === cavity.base
        half = device(Float16)
        saved = snapshot(half)
        policy = CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=64))
        task = TrackingTask((spec,); policy)
        expected = failure(() -> execute!(task, half; turns=1))
        @test expected isa ArgumentError && all(occursin(s, expected.msg) for s in
            ("ThinRFCavity", "Float16", "Float64", "Remedy"))
        @test task.next_turn[] == 0 && isequal(snapshot(half), saved)

        drift = compile_runtime(DriftSpec{Float16}(L=0.5))
        rad = compile_runtime(LumpedRadSpec(damping_turns=(4000.,4000.,2000.),
            beta=(0.8,0.072,90.), alpha=(0.,0.,0.), emit=(1e-8,1e-9,1e-6),
            rng_id=O._unheld_rng_id(6805)))
        audit = with_execution_audit() do
            for call in (r -> track!(r, cavity, 1),
                         r -> track!(r, (drift, (cavity,)), 1; policy))
                r = device(Float16)
                err = failure(() -> call(r))
                @test err isa ArgumentError && err.msg == expected.msg
                @test isequal(snapshot(r), saved)
            end
            # Retain the more specific refusal for a draw in beam precision.
            err = failure(() -> track!(half, (drift, rad), 1; policy))
            @test err isa ArgumentError && all(occursin(s, err.msg) for s in
                ("counter RNG", "LumpedRad", "Float16"))
            @test isequal(snapshot(half), saved)
            err = failure(() -> track!(device(Float64), compile_runtime(MarkerSpec{Float32}()), 1; policy))
            @test err isa ArgumentError && occursin("Marker", err.msg)
        end
        @test !any(r -> r.consumer === :cuda_fused_launch, execution_receipts(audit))

        matched = device(Float64)
        before = snapshot(matched)
        receipt = with_execution_audit() do
            track!(matched, cavity, 1; policy)
        end
        launch = only(filter(r -> r.consumer === :cuda_fused_launch, execution_receipts(receipt)))
        @test launch.values.threads == 64 && launch.values.particles == length(matched)
        after = snapshot(matched)
        @test all(a -> all(isfinite, a), after) && after[6] != before[6]
    else
        @test_skip "CUDA device unavailable for the mixed and matched bare cavity calls"
    end
end
