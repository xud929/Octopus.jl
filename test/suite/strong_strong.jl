# ---------------------------------------------------------------------------
# The strong-strong solvers (PIC, Gaussian-PIC, spectral, soft-Gaussian),
# slicing, the luminosity channels and schedules, the pair schedules, the
# coherent-mode physics, their CPU/CUDA parity: the host-side TSC weight pin
# and the device-gated CUDA parity block of sixteen testsets. Peeled from
# `legacy.jl` on 2026-12-05 by `test/move_testsets.jl` for stage 2 of the
# parallel gate (owner decision 2 of
# docs/history/owner_decisions_2026_12_05.md). Selectable alone through
# `only=strong_strong`.
# ---------------------------------------------------------------------------

# Hoisted OUT of the `CUDA.functional()` block (2026-08-05_b audit, U20-9):
# this compares `_cuda_pic_tsc_weights` against its CPU twin on the HOST, and
# `_HAS_CUDA` is true whenever CUDA.jl merely imports -- it is a hard dependency
# -- so the helper is defined and callable with no device present. Locking a
# pure host-side comparison behind a device check meant CI, which has no GPU,
# never ran the one test that pins this deposit's cross-backend agreement.
if Octopus._HAS_CUDA
    @testset "TSC weights are bit-identical across backends (U2-3)" begin
    # Self-contained rng: this block was hoisted above runtests.jl's own
    # `rng`, and a test that depends on ambient scope is how the U3-2 and
    # U23-13 pins failed the suite while passing alone.
    rng = MersenneTwister(20260805)
    # The CUDA kernel once derived w3 = 1 - w1 - w2 while the CPU uses
    # the closed form — a 1-ulp backend divergence in a deposit both
    # sides must agree on. The kernel helper is pure arithmetic, so it
    # is compared on the host, both branches and the edges included.
    # The dyadic grid alone cannot fail on the defect it names. Steps of
    # 15/256 and 32/256 have few significant bits, so for every one of its
    # 528 samples t = f*f, 0.75 - t and 0.125 + 0.5*(t +- f) are exact,
    # w1 + w2 + w3 sums to 1 exactly, and the complement w3 = 1 - w1 - w2
    # rounds to the closed form bit for bit. Measured: 0 of 528 samples
    # discriminate, against 68.3% of random u (2026-08-05_b audit, U20-1;
    # the recorded U2-3 defect re-injected into the kernel passed this
    # testset). Non-dyadic samples are therefore swept as well -- and the
    # testset asserts its own discriminating power rather than assuming it,
    # so a future grid change that quietly returns it to all-dyadic fails
    # here instead of going blind.
    rng = MersenneTwister(20260805)
    discriminating = 0
    mismatches = 0
    for n in (16, 33)
        dyadic = vcat(collect(range(0.0, n - 1.0; length=257)),
                      [0.5, 1.5, 7.25, 7.5, 7.75, n - 1.5, n - 1.0])
        nondyadic = [1.0 + (n - 2.0) * rand(rng) for _ in 1:256]
        for u in vcat(dyadic, nondyadic)
            base_cpu, w_cpu = Octopus._pic_tsc_weights(u, n)
            base_gpu, w1, w2, w3 = Octopus._cuda_pic_tsc_weights(u, Int32(n))
            (Int(base_gpu) == base_cpu && (w1, w2, w3) === w_cpu) ||
                (mismatches += 1)
            # Would this sample tell the closed form from the complement?
            w_cpu[3] === (1 - w_cpu[1] - w_cpu[2]) || (discriminating += 1)
        end
    end
    @test mismatches == 0
    # Coverage tripwire: without this the testset can pass while being
    # incapable of failing. ~68% of non-dyadic draws discriminate, so 512
    # draws make a zero here impossible unless the sweep itself regressed.
    @test discriminating > 100
end
else
    # The shape the header's own rule asks for (2026-10-18 audit F-150/U28-5): a
    # CUDA.jl that fails to import must leave a Broken row, not silence.
    @testset "TSC weights are bit-identical across backends (U2-3): CUDA.jl absent, skipped" begin
        @test_skip "CUDA.jl did not import (Octopus._HAS_CUDA is false): the host-side TSC weight pin was not run"
    end
end
@testset "Integrated Green kernel on the axes" begin
    # `_pic_atan_ratio` referenced a name this module never defines, so every
    # on-axis node of the DEFAULT :integrated Green kernel raised
    # UndefVarError. Reached only when a mesh puts a node exactly on an axis,
    # which is why it survived: found by running the solver-option contract
    # against a caller that had moved the global RNG.
    for (x, y) in ((0.0, 1.0), (1.0, 0.0), (0.0, 2.5), (-3.0, 0.0))
        # The half-pi is multiplied by the coordinate that is zero on that
        # branch, so the kernel is exactly zero there rather than merely finite.
        @test Octopus._pic_kernel_integral(x, y) == 0.0
    end
    @test Octopus._pic_atan_ratio(1.0, 0.0) ≈ pi / 2
    @test Octopus._pic_atan_ratio(-1.0, 0.0) ≈ -pi / 2
    @test Octopus._pic_atan_ratio(0.0, 0.0) == 0.0
    @test Octopus._pic_atan_ratio(1.0, 1.0) ≈ pi / 4
end
@testset "A launch config a bare collide! cannot apply is not discarded silently" begin
    # `_with_solver_execution_configuration` installs the resolved launch config as
    # a scoped value, and its only caller is the StrongStrongTask path. A bare
    # `collide!(solver, beam1, beam2, CUDABackend)` installs nothing, so every PIC
    # launch family falls back to a fixed thread count and the device
    # MAX_THREADS_PER_BLOCK validation never runs.
    #
    # Measured before this test existed: a solver carrying
    # CUDAPICLaunchConfig(kick=64, deposition=64, field=64) produced 0
    # :cuda_pic_launch receipts through a bare collide! and 12 (threads {64,128})
    # through a task. Same class as audit part 2's S1 -- a public tuning surface
    # that silently does nothing -- so it must at least be loud.
    cfg = CUDAPICLaunchConfig(kick_threads=64, deposition_threads=64, field_threads=64)
    s = PICPoissonSolver(; grid=(32, 32), backend_configurations=(cfg,))
    plain = PICPoissonSolver(; grid=(32, 32))

    # host-side predicate: fires only when a config exists AND cannot be applied
    @test_logs (:warn,) Octopus._warn_inactive_pic_launch_config(s)
    @test_logs Octopus._warn_inactive_pic_launch_config(plain)          # nothing to warn about
    @test Octopus._warn_inactive_pic_launch_config(GaussianPoissonSolver()) === nothing

    # the composed hybrid must unwrap to the same predicate -- this is the S1 shape,
    # where an `isa` test against the concrete solver missed the composing type
    let g = GaussianPICPoissonSolver(; grid=(32, 32), backend_configurations=(cfg,))
        @test_logs (:warn,) Octopus._warn_inactive_pic_launch_config(g)
    end

    # and it must stay silent on the path that DOES apply the configuration
    if CUDA_TESTS_ACTIVE
        set_global_rng!(seed=7, method=:philox)
        b = Beam(64, CUDAExecutionPolicy(), Float64; beta=(0.55, 0.056, 12.7),
                 alpha=(0.0, 0.0, 0.0), emit=(1.0e-4, 1.0e-5, 1.0e-2) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
                 rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.0e11)
        pol = Octopus._resolve_execution_policy(
            CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=128)), b.rep)
        @test_logs Octopus._with_solver_execution_configuration(s, pol) do
            Octopus._warn_inactive_pic_launch_config(s)
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "CUDA and CPU PIC cache keys cannot drift apart" begin
    # The CUDA workspace key embeds the mesh Green cache, so every solver
    # field the CPU's `_pic_green_cache!` key carries must appear in it too.
    # This has now gone wrong TWICE by hand-copying: U1-3 added three of the
    # four missing fields and stopped one short, and U1-2 added the fourth.
    # "Derive the missing fields from the other key rather than by hand" is the
    # rule; this is the tripwire that makes the rule enforceable, and it reads
    # the SOURCE so it works with no GPU present (2026-08-05_b audit, U2-3).
    # The blob is cut at the first line after the marker whose content is the
    # bare tuple closer `)`, whatever its indentation (2026-10-18 audit
    # F-213/U32-13: an indentation-keyed closer let a re-indented paren grow
    # the blob past the key -- 1624 to 3047 characters, measured -- where
    # another function's `solver.<field>` reads would weaken the subset check
    # silently), and the field counts are pinned EXACTLY, so over-capture is
    # as loud as a dropped field.
    key_blob(path, marker) = begin
        lines = readlines(joinpath(pkgdir(Octopus), path))
        i = findfirst(l -> occursin(marker, l), lines)
        j = findnext(l -> strip(l) == ")", lines, i)
        lines[i:j]
    end
    key_fields(blob) = begin
        # Strip comments: the U1-2/U1-3 rationale mentions field names in prose.
        stripped = join((first(split(line, "#")) for line in blob), "\n")
        Set(Symbol(m.captures[1]) for m in eachmatch(r"solver\.([a-z_0-9]+)", stripped))
    end
    cuda_blob = key_blob("src/tasks/strongstrong/pic_cuda.jl", ":cuda_pic_workspace,")
    cpu_blob = key_blob("src/tasks/strongstrong/pic_cpu.jl", ":cpu_pic_green_cache,")
    cuda_key, cpu_key = key_fields(cuda_blob), key_fields(cpu_blob)
    # Exact, not `>=`: a field added to either key, or a cut that swallowed a
    # neighbour, changes a number here rather than passing. Measured
    # 2026-10-20: 10 and 6 fields, 30 and 10 lines.
    @test length(cpu_key) == 6 && length(cpu_blob) == 10
    @test length(cuda_key) == 10 && length(cuda_blob) == 30
    @test :interaction_grid in cpu_key && :interaction_grid in cuda_key
    @test isempty(setdiff(cpu_key, cuda_key))      # the drift that happened twice
end
@testset "Phase-space reset: refused window preserves resolved spectral noise" begin
    spectral_reset_table(task) = only(Octopus._turn_plan(task).row.tables)
    saved_seed, saved_method = global_rng_seed(), global_rng_method()
    try
        mktempdir() do directory
            for output in (false, true)
                @testset let artifact=output
                    set_global_rng!(seed=1001, method=:philox)
                    rng_id = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
                    noise = SpectralNoise(1e-4, (1 / 64, 1 / 4), :flat; rng_id=rng_id, turns=256)
                    cavity = ThinCrabCavitySpec{1}(394e6; strengthX=(2e-3,), phase=(noise,))
                    artifact = output ? RunArtifact(joinpath(directory, "spectral.h5"); append=true,
                                                    record_turn_values=true) : nothing
                    task = TrackingTask((PhaseSpaceResetSpec(), cavity, CrabDispersionSpec(zeta1=0.1));
                                        artifact=artifact)
                    rep = Phase6DRep([1e-4], [0.0], [3e-5], [0.0], [1e-2], [0.0])
                    execute!(task, rep; turns=1)
                    previous_table = spectral_reset_table(task)
                    @test Octopus._turn_plan(task).row.seed == UInt64(1001)
                    previous_summary = phase_space_reset_summary(task)
                    set_global_rng!(seed=2002, method=:philox)
                    @test_throws ArgumentError execute!(task, rep; turns=1, start_turn=256)
                    @test phase_space_reset_summary(task) == previous_summary
                    @test task.next_turn[] == 1
                    audit = with_execution_audit() do
                        execute!(task, rep; turns=1)
                    end
                    current_table = spectral_reset_table(task)
                    @test current_table === previous_table
                    @test current_table.digest == previous_table.digest
                    @test Octopus._turn_plan(task).row.seed == UInt64(1001)
                    receipt = only(filter(r -> r.consumer === :turn_values, execution_receipts(audit))).values
                    @test only(receipt.source_metadata).sha256 == previous_table.digest
                end
            end
        end
    finally
        set_global_rng!(seed=saved_seed, method=saved_method)
    end
end
@testset "Slicing degenerate conventions and the spectral charge tripwire" begin
    # R7 (part 6): a zero-width z distribution used to land in slice 1 on the
    # CPU equal-width/equal-area paths and in slice `ns` everywhere a
    # boundary-comparison assignment ran (the CUDA routes, and the CPU
    # boundary-search methods) -- same beam, different slice, per backend.
    # One convention now: slice 1.
    whichslice(s) = [k for k in 1:length(s.indices) if !isempty(s.indices[k])]
    rep0() = Phase6DRep(zeros(8), zeros(8), zeros(8), zeros(8),
                        fill(1.5e-3, 8), zeros(8))
    for method in (:equal_area, :equal_width, :normal_quantile)
        sl = LongitudinalSlicing(nslices=4, method=method)
        @test whichslice(longitudinal_slices(rep0(), sl)) == [1]
    end
    if CUDA_TESTS_ACTIVE
        for method in (:equal_area, :equal_width)
            sl = LongitudinalSlicing(nslices=4, method=method)
            drep = Phase6DRep((Octopus.CUDA.CuArray(a)
                               for a in coordinate_arrays(rep0()))...)
            @test whichslice(Octopus._cuda_longitudinal_slices(drep, sl)) == [1]
        end
    else
        # The R7 degenerate-slice CUDA convention was the last silent gate in
        # the file's own header count (2026-08-05 audit, U16-6).
        @test_skip "CUDA device not available"
    end

    # R2 (part 6): :equal_count membership is by RANK. For continuous z the
    # reported boundaries and the index sets agree exactly; under ties the tie
    # group splits across slices and a tied particle sits exactly ON its
    # boundary -- documented behaviour, pinned here so the contract is tested
    # rather than assumed.
    sl9 = LongitudinalSlicing(nslices=9, method=:equal_count)
    violations(rep) = begin
        s = longitudinal_slices(rep, sl9)
        bad = Tuple{Int,Int}[]
        for k in 1:length(s.indices), i in s.indices[k]
            lb, rb = s.boundary[k], s.boundary[k + 1]
            inside = k == length(s.indices) ? (lb <= rep.z[i] <= rb) : (lb <= rep.z[i] < rb)
            inside || push!(bad, (k, i))
        end
        (s, bad)
    end
    zc = [2.0e-2 * sin(0.7 * i + 2.0) for i in 1:2000]
    _, bad_c = violations(Phase6DRep(zeros(2000), zeros(2000), zeros(2000),
                                     zeros(2000), zc, zeros(2000)))
    @test isempty(bad_c)
    zq = [round(2.0e-2 * sin(0.7 * i + 2.0); digits=3) for i in 1:2000]
    sq, bad_q = violations(Phase6DRep(zeros(2000), zeros(2000), zeros(2000),
                                      zeros(2000), zq, zeros(2000)))
    @test !isempty(bad_q)                       # ties DO split; that is the contract
    @test all(zq[i] == sq.boundary[k + 1] for (k, i) in bad_q)   # each sits ON its boundary

    # R9 (part 6): the spectral deposit clips silently at the Dirichlet wall,
    # and the box is sized ONCE from pre-collision coordinates -- so a strong
    # enough intra-collision kick pushes later slice-pair deposits out of the
    # box. The tripwire makes that a warning instead of silent charge loss;
    # measured on this exact configuration: 83% of a slice's charge was being
    # dropped with no signal at all.
    strong(n) = begin
        s(scale, phase) = [scale * sin(0.7 * i + phase) for i in 1:n]
        x = s(1.0e-4, 0.0); x[1] = 8.0e-4
        rep = Phase6DRep(x, s(1.0e-5, 0.3), s(1.0e-4, 0.9), s(1.0e-5, 1.2),
                         s(1.0e-2, 2.0), s(1.0e-4, 2.5))
        Beam(rep, CPUThreadsBackend; npart=n)   # coordinate-only (API migration stage 4): the solvers give kbb1, kbb2
    end
    sp64 = SpectralPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
        grid=(64, 64), slicing=LongitudinalSlicing(nslices=2, method=:equal_count))
    @test_logs (:warn, r"clipped charge at the Dirichlet wall") match_mode = :any collide!(
        sp64, strong(256), strong(256), CPUThreadsBackend)

    # R10 (part 6): the same overflow through :grid_free does not clip -- the
    # odd periodic extension mirrors the source back inside at exactly -1x,
    # silently. The guard turns that into a directed warning.
    gf = SpectralPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
        grid=(16, 16), method=:grid_free,
        slicing=LongitudinalSlicing(nslices=2, method=:equal_count))
    @test_logs (:warn, r"grid_free source outside the Dirichlet box") match_mode = :any collide!(
        gf, strong(256), strong(256), CPUThreadsBackend)
end
@testset "CPU solver stack is thread-count invariant" begin
    # Identical inputs must give bit-identical results at every worker
    # count. The original pin ran only BELOW the 4096-particle parallel
    # thresholds (n=1500), so the threaded deposit/moment/kick folds were
    # never inside the pinned envelope — and above them the chunk-ordered
    # reductions moved with the worker count (coordinates ~8e-15, moments to
    # 131,072 ulps; 2026-08-05 audit U5-1/2, U16-3). The reductions now use
    # FIXED chunk grids with the serial/chunked choice made by data size
    # only, so the second block below pins bit-equality at n=15000, above the
    # moment and kick thresholds, for 1/4/8 workers (measured exact, 0 ulp, at
    # zero collide-time cost: 3.06 s vs 3.10 s at n=1e6).
    #
    # "luminosity included" was in that sentence and is not true of every
    # solver: the spectral TRANSVERSE path still folds its luminosity over
    # worker-count-many chunks, and moves by ~1 ulp. It has its own block
    # below with the envelope that actually holds (U18-2). pic, gpic and
    # spectral_l are exact, luminosity included. The first block keeps the original sub-threshold pin;
    # its spectral-luminosity tolerance covers the historical 1-ulp fold-order
    # allowance, which equality also satisfies.
    #
    # This block no longer reaches the THREADED DEPOSIT, and saying so matters
    # more than the coverage it lost. The deposit threshold is now mesh-scaled
    # (U6-2: its fixed cost is grid-sized, so a particle count alone routed
    # small slices on big grids into a path 28x slower), and at these grids
    # that needs ~41k-164k particles per slice — far past what belongs in CI.
    # The deposit's own worker invariance is therefore pinned directly, on the
    # threaded entry point, in the third block below. Routing through collide!
    # at production sizes to reach it would trade minutes of CI for the same
    # assertion.
    mkr(n) = begin
        s(scale, phase) = [scale * sin(0.7 * i + phase) for i in 1:n]
        z = [2.0e-2 * sin(0.7 * i + 2.0) + 1.0e-3 * sin(3.1 * i) for i in 1:n]
        Phase6DRep(s(1.0e-4, 0.0), s(1.0e-5, 0.3), s(1.0e-4, 0.9),
                   s(1.0e-5, 1.2), z, s(1.0e-4, 2.5))
    end
    mkb(n) = begin
        rep = mkr(n)
        Beam(rep, CPUThreadsBackend; npart=n)   # coordinate-only (API migration stage 4): the solvers give kbb1, kbb2
    end
    workers(f, k, rep) = Octopus._with_execution_policy(f,
        Octopus._resolve_execution_policy(CPUThreadsExecutionPolicy(threads=k), rep))
    slc = LongitudinalSlicing(nslices=3, method=:equal_count)
    for (label, solver) in (
            ("pic", PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                grid=(16, 16), green_cache=false, slicing=slc)),
            ("gpic", GaussianPICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6,
                luminosity_scale=1.0, grid=(16, 16), green_cache=false, slicing=slc)),
            ("spectral_t", SpectralPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6,
                luminosity_scale=1.0, grid=(32, 32), longitudinal_kick=false, slicing=slc)),
            ("spectral_l", SpectralPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6,
                luminosity_scale=1.0, grid=(32, 32), slicing=slc)))
        outs = map((1, 4)) do k
            b1, b2 = mkb(1500), mkb(1500)
            lum = workers(k, b1.rep) do
                collide!(solver, b1, b2, CPUThreadsBackend)
            end
            (lum, map(copy, coordinate_arrays(b1.rep)), map(copy, coordinate_arrays(b2.rep)))
        end
        # The spectral arms carried an 8-ulp envelope for the worker-count-
        # chunked luminosity folds; the transverse fold is slice-indexed
        # (U6-5) and the longitudinal pair-batch fold is now pair-indexed
        # (U18-2 closure), so the fold order is a property of the data on
        # both paths and equality is the honest pin everywhere.
        @test outs[1][1] == outs[2][1]
        @test all(a == b for (a, b) in zip(outs[1][2], outs[2][2]))
        @test all(a == b for (a, b) in zip(outs[1][3], outs[2][3]))
    end

    # Above every parallel threshold: full bit-equality at 1/4/8 workers.
    for (label, solver) in (
            ("pic", PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                grid=(16, 16), green_cache=false, slicing=slc)),
            ("gpic", GaussianPICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6,
                luminosity_scale=1.0, grid=(16, 16), green_cache=false, slicing=slc)),
            ("spectral_l", SpectralPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6,
                luminosity_scale=1.0, grid=(32, 32), slicing=slc)))
        # Counts clamped to the pool: the policy refuses workers above
        # Threads.nthreads (measured at the suite's --threads=4 when this
        # block first asked for 8). Any two distinct counts prove the
        # invariance; 1/4/8 was verified out-of-suite on an 8-thread pool.
        counts = unique((1, 2, Threads.nthreads(:default)))
        outs = map(counts) do k
            b1, b2 = mkb(15000), mkb(15000)
            lum = workers(k, b1.rep) do
                collide!(solver, b1, b2, CPUThreadsBackend)
            end
            (lum, map(copy, coordinate_arrays(b1.rep)), map(copy, coordinate_arrays(b2.rep)))
        end
        for other in 2:length(outs)
            @test outs[1][1] == outs[other][1]
            @test all(a == b for (a, b) in zip(outs[1][2], outs[other][2]))
            @test all(a == b for (a, b) in zip(outs[1][3], outs[other][3]))
        end
    end

    # `spectral_t` (transverse-only spectral) was in the sub-threshold block
    # above and silently absent from this one, with nothing in the code or
    # comments recording the omission -- and it is precisely the arm the
    # omission mattered for (2026-08-05_b audit, U18-2). Its COORDINATES are
    # bit-identical across worker counts like everything else, but its
    # luminosity is not: `spectral.jl` still partitions that fold by
    # `_cpu_worker_count()` (the pair-batch reduction near line 1103), unlike
    # the PIC deposit and the moment reduction which use fixed chunk counts.
    #
    # Measured at n=15000: max|dL| = 8.0 at nslices=3 and 16.0 at nslices=15
    # across 1/2/4 workers, i.e. 1.7e-16 and 2.7e-16 relative -- about one ulp,
    # the signature of a chunk-ordered float fold whose chunk count moved.
    #
    # CLOSED (2026-08-05_b audit, U6-5). The envelope above was the honest pin
    # while the fold was worker-partitioned; it is now exact. `lum_parts` is
    # indexed by SLICE rather than by chunk, so `sum(lum_parts)` runs over n2
    # entries in j order at any worker count. The fixed-chunk-grid treatment
    # this note asked for was not usable directly -- `nchunks` also sizes the
    # spectral grid-workspace pool, and 64 workspaces is a memory cost this path
    # should not pay -- so the fold order was made a property of the DATA
    # instead, which is the same guarantee by a cheaper route.
    #
    # Negative control, executed: with the pre-fix code this arm reports
    # 7.912867394918645e29 at 1 worker against 7.912867394918643e29 at 4 and 8
    # (90,000 particles, 15 slices), and bit-identical everywhere after.
    let spec_t = SpectralPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6,
            luminosity_scale=1.0, grid=(32, 32), longitudinal_kick=false, slicing=slc)
        counts = unique((1, 2, Threads.nthreads(:default)))
        outs = map(counts) do k
            b1, b2 = mkb(15000), mkb(15000)
            lum = workers(k, b1.rep) do
                collide!(spec_t, b1, b2, CPUThreadsBackend)
            end
            (lum, map(copy, coordinate_arrays(b1.rep)), map(copy, coordinate_arrays(b2.rep)))
        end
        for other in 2:length(outs)
            @test all(a == b for (a, b) in zip(outs[1][2], outs[other][2]))
            @test all(a == b for (a, b) in zip(outs[1][3], outs[other][3]))
            # EXACT now, not an envelope: the fold no longer depends on the
            # worker count, so anything but equality is a real regression.
            @test outs[1][1] === outs[other][1]
        end
    end

    # The threaded deposit itself, entered directly. Since U6-2 made the
    # deposit threshold mesh-scaled, the collide! blocks above no longer route
    # here at CI-sized inputs, and an unexercised invariance claim is not a
    # claim (Measured Lesson: a check only counts while it executes).
    #
    # The path is chosen by data and mesh only, so the routing decision is
    # asserted to be worker-count-blind as well as the arithmetic: a future
    # `_cpu_worker_count()` creeping back into the predicate fails here.
    let nx = 8, ny = 8,
        # Derived from the threshold, not hardcoded: if the constant moves, this
        # input follows it instead of silently dropping to the serial path.
        n = Octopus._PIC_DEPOSIT_PARTICLES_PER_CELL * nx * ny
        x = [1.0e-4 * sin(0.7i) for i in 1:n]
        y = [1.0e-5 * sin(0.31i) for i in 1:n]
        px = [1.0e-6 * sin(1.1i) for i in 1:n]
        py = [1.0e-7 * sin(0.53i) for i in 1:n]
        x0, y0 = -2.0e-4, -2.0e-5
        hx, hy = 4.0e-4 / (2nx), 4.0e-5 / (2ny)
        counts = unique((1, 2, Threads.nthreads(:default)))
        # Exactly on the threshold, so this input is on the threaded side and
        # one particle fewer is not -- the boundary itself is pinned.
        @test Octopus._pic_deposit_parallel(n, nx, ny)
        @test !Octopus._pic_deposit_parallel(n - 1, nx, ny)
        for method in Octopus._PIC_DEPOSIT_METHODS      # the solver's own tuple (F-25)
            grids = map(counts) do k
                ws = Octopus._pic_cpu_workspace(Float64, nx, ny)
                ch = zeros(2nx, 2ny)
                Octopus._with_execution_policy(
                    Octopus.ResolvedCPUExecutionPolicy(k)) do
                    # The routing decision must not see the worker count.
                    @test Octopus._pic_deposit_parallel(n, nx, ny)
                    Octopus._pic_deposit_drifted_threaded!(
                        ch, method, x, px, y, py, 0.0, x0, y0, hx, hy, nx, ny, ws)
                end
                copy(ch)
            end
            for other in 2:length(grids)
                @test grids[1] == grids[other]     # bit-identical, not approx
            end
        end
    end

    # `_pic_map_particles`, entered directly. It is the one CPU strong-strong
    # partition that chunks by WORKER COUNT rather than by a fixed grid, which
    # is legal only because its callbacks fold nothing -- so what has to be
    # pinned is (a) that the partition tiles 1:n exactly at every worker count,
    # since a gap or an overlap would silently drop or double-kick particles,
    # and (b) that it really splits, or the collide!-level equality below is
    # asserting nothing (Measured Lesson: a check only counts while it
    # executes; a configuration you set is not one the code read).
    let n = 3 * Octopus._STRONG_STRONG_PARALLEL_KICK_MIN
        counts = unique((1, 2, Threads.nthreads(:default)))
        for k in counts
            seen = Tuple{Int,Int}[]
            guard = ReentrantLock()
            Octopus._with_execution_policy(Octopus.ResolvedCPUExecutionPolicy(k)) do
                Octopus._pic_map_particles(n) do first_i, last_i
                    lock(guard) do
                        push!(seen, (first_i, last_i))
                    end
                end
            end
            sort!(seen)
            @test first(first(seen)) == 1
            @test last(last(seen)) == n
            @test all(seen[i][2] + 1 == seen[i + 1][1] for i in 1:(length(seen) - 1))
            # Anti-vacuity: three chunks' worth of data on two or more workers
            # must produce two or more chunks. Without this the whole block
            # passes on a map that silently never threads.
            k == 1 || @test length(seen) >= 2
        end
        # Below the threshold it stays serial whatever the pool says, and the
        # boundary itself is pinned rather than assumed.
        Octopus._with_execution_policy(Octopus.ResolvedCPUExecutionPolicy(4)) do
            below = Tuple{Int,Int}[]
            Octopus._pic_map_particles(Octopus._STRONG_STRONG_PARALLEL_KICK_MIN - 1) do a, b
                push!(below, (a, b))
            end
            @test below == [(1, Octopus._STRONG_STRONG_PARALLEL_KICK_MIN - 1)]
        end
    end

    # The CPU PIC pair loop runs conflict-free batches of slice pairs
    # concurrently, each on its own scratch workspace. `collision_pair_batches`
    # preserves every slice's own collision order, and the luminosity fold and
    # per-pair trace are written by position in the COLLISION order and read
    # back in it, so the batched schedule must reproduce the sequential one
    # BIT FOR BIT -- not to a tolerance.
    #
    # What this has to defend against is concrete and was hit while writing it:
    # naming the per-worker workspace `ws`, the same name the sequential branch
    # uses, made one `Core.Box` shared by every worker and therefore one
    # workspace shared by every worker, and one pair's charge grid reached
    # another pair's field solve. The failure was an all-NaN slice, which is
    # loud -- but a subtler sharing bug would just move the answer.
    let solver = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                                  grid=(16, 16), green_cache=true, slicing=slc)
        counts = unique((1, 2, Threads.nthreads(:default)))
        schedules = Dict{Int,Any}()
        outs = map(counts) do k
            b1, b2 = mkb(9000), mkb(9000)
            audit = Octopus.ExecutionAudit()
            # `with_execution_audit` returns the AUDIT, not what the block
            # evaluated to, so the luminosity comes out through a Ref.
            lum = Ref(0.0)
            Octopus.with_execution_audit(audit) do
                workers(k, b1.rep) do
                    lum[] = collide!(solver, b1, b2, CPUThreadsBackend)
                end
            end
            schedules[k] = [r.values for r in Octopus.execution_receipts(audit)
                            if r.consumer === :pic_pair_schedule]
            (lum[], map(copy, coordinate_arrays(b1.rep)), map(copy, coordinate_arrays(b2.rep)))
        end
        for other in 2:length(outs)
            @test outs[1][1] == outs[other][1]
            @test all(a == b for (a, b) in zip(outs[1][2], outs[other][2]))
            @test all(a == b for (a, b) in zip(outs[1][3], outs[other][3]))
        end
        # Anti-vacuity, on what the run RECORDED: the one-worker run batches
        # too -- one pair at a time on a width-1 pool, since the keyword is
        # the schedule and the pool the width (2026-09-04) -- and the
        # many-worker run must have really batched wide enough for two pairs
        # to overlap. Without this the equality above is satisfied by a solver
        # that never batches. The sequential-vs-batched pin itself lives in
        # "batch_mode is one keyword".
        @test length(schedules[1]) == 1
        @test schedules[1][1].batch_mode === :wavefront
        @test schedules[1][1].pair_workers == 1
        if maximum(counts) > 1
            top = schedules[maximum(counts)]
            @test length(top) == 1
            @test top[1].batch_mode === :wavefront
            @test top[1].pair_workers >= 2
            @test top[1].widest_batch >= 2
            @test top[1].batches >= 1
        end
    end

    # `interaction_grid = :source_slice` must NEVER batch: its mesh is a union
    # over the whole partner beam taken at the source slice's first use, so its
    # value depends on how much of the turn has already been applied, and
    # batching preserves per-slice order but not global order. The rule lives in
    # `_pic_batchable`; this asserts both the predicate and what a real run does
    # with it, because the predicate being right is no use if the loop stops
    # consulting it.
    let seq_solver = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                                      grid=(16, 16), green_cache=true,
                                      interaction_grid=:source_slice, slicing=slc),
        batch_solver = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                                        grid=(16, 16), green_cache=true, slicing=slc)
        @test !Octopus._pic_batchable(seq_solver)
        @test Octopus._pic_batchable(batch_solver)
        @test Octopus._pic_pool_size(seq_solver) == 1
        b1, b2 = mkb(9000), mkb(9000)
        audit = Octopus.ExecutionAudit()
        Octopus.with_execution_audit(audit) do
            workers(Threads.nthreads(:default), b1.rep) do
                collide!(seq_solver, b1, b2, CPUThreadsBackend)
            end
        end
        sched = [r.values for r in Octopus.execution_receipts(audit)
                 if r.consumer === :pic_pair_schedule]
        @test length(sched) == 1
        @test sched[1].batch_mode === :sequential      # what ran
        @test sched[1].requested === :wavefront        # what was asked
    end

    # The workspace pool: cached across calls and GROWN rather than rebuilt, so
    # a later call wanting more workers does not strand the earlier pool (each
    # workspace is ~8 MB at grid 128). Entries must be distinct objects -- a
    # pool that handed the same workspace to two workers is exactly the sharing
    # bug above, wearing a pool's clothes.
    let cache = Dict{Any,Any}(),
        solver = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                                  grid=(8, 8), green_cache=true, slicing=slc)
        p2 = Octopus._pic_cpu_workspace_pool!(cache, :ip, solver, Float64, 2)
        @test length(p2) == 2
        @test p2[1] !== p2[2]
        first_ws = p2[1]
        p5 = Octopus._pic_cpu_workspace_pool!(cache, :ip, solver, Float64, 5)
        @test length(p5) == 5
        @test p5 === p2                       # grown in place, not replaced
        @test p5[1] === first_ws               # and the existing entries kept
        @test length(unique(objectid.(p5))) == 5
        # Asking for fewer never shrinks: the pool is reused across turns.
        @test length(Octopus._pic_cpu_workspace_pool!(cache, :ip, solver, Float64, 1)) == 5
    end

    # Slice index sets must be pairwise DISJOINT. Batching made this
    # load-bearing and it was not pinned anywhere: pairs in one batch write
    # different slices of the same beam concurrently, so two slices sharing a
    # particle index would be a data race on that particle rather than the
    # merely-wrong physics it would have been under the sequential loop. Checked
    # on the tie-splitting case too (`:equal_count` splits a tie group ACROSS
    # slices by rank, audit part 6 R2, which is exactly where an overlap would
    # come from if one ever did).
    let n = 4000
        s(scale, phase) = [scale * sin(0.7 * i + phase) for i in 1:n]
        z = [2.0e-2 * sin(0.7 * i + 2.0) + 1.0e-3 * sin(3.1 * i) for i in 1:n]
        for zz in (z, round.(z, digits=3))       # continuous, then heavy ties
            rep = Phase6DRep(s(1.0e-4, 0.0), s(1.0e-5, 0.3), s(1.0e-4, 0.9),
                             s(1.0e-5, 1.2), zz, s(1.0e-4, 2.5))
            for method in (:equal_area, :equal_count, :equal_width, :normal_quantile)
                sl = Octopus.longitudinal_slices(
                    rep, LongitudinalSlicing(nslices=7, method=method))
                flat = reduce(vcat, sl.indices)
                @test length(flat) == length(unique(flat))
                @test length(flat) == n          # and every particle is placed
            end
        end
    end

    # The workspace pool is STORAGE, not a worker count. It only grows, so its
    # length is the high-water mark of every policy the label has run under; the
    # pair width must be recomputed from the policy in force. Without this a
    # pool grown to N keeps spawning N pair workers after the caller asks for 2
    # -- a configuration set and not read, which is the failure mode the
    # execution receipts exist to make visible.
    let solver = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                                  grid=(16, 16), green_cache=true, slicing=slc)
        wide = [Octopus._pic_cpu_workspace(Float64, 16, 16) for _ in 1:8]
        b1, b2 = mkb(9000), mkb(9000)
        audit = Octopus.ExecutionAudit()
        Octopus.with_execution_audit(audit) do
            workers(1, b1.rep) do
                Octopus._pic_collide!(solver, b1, b2, nothing, wide, nothing)
            end
        end
        sched = [r.values for r in Octopus.execution_receipts(audit)
                 if r.consumer === :pic_pair_schedule]
        @test length(sched) == 1
        # One worker requested, eight workspaces available: the run must report
        # the policy, not the pool.
        @test sched[1].batch_mode === :wavefront
        @test sched[1].pair_workers == 1
    end

    # A worker's exception must surface as ITSELF, at every worker count.
    # `@sync` wraps a throw from a spawned task in
    # `CompositeException([TaskFailedException(...)])`, so once the PIC pair loop
    # started running pairs on workers, the non-finite chokepoints' `ArgumentError`
    # -- whose message names the slice pair, the count, the first offending
    # particle and `allow_lost_particles` -- stopped being visible to a caller
    # matching on `ArgumentError`. Caught by the "fail fast at solver
    # chokepoints" testset, and fixed in `_run_logical_workers` rather than in
    # that test, because burying the message hurts users, not just assertions.
    # The invariant is the general one: same input, same failure, whatever the
    # worker count.
    let counts = unique((1, 2, Threads.nthreads(:default)))
        for k in counts
            err = try
                Octopus._with_execution_policy(Octopus.ResolvedCPUExecutionPolicy(k)) do
                    Octopus._run_logical_workers(k) do w, n
                        w == n && throw(ArgumentError("worker failure probe"))
                    end
                end
                nothing
            catch e
                e
            end
            @test err isa ArgumentError
            @test err isa ArgumentError && err.msg == "worker failure probe"
        end
    end

    # And through public collide!, at a size where the kick and virtual-position
    # maps really do split: 3 slices x 10000 particles clears two chunks of
    # `_STRONG_STRONG_PARALLEL_KICK_MIN` per slice. The block above at n=15000
    # gives 5000/slice, which rounds to one chunk and leaves these maps serial.
    let solver = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                                  grid=(16, 16), green_cache=false, slicing=slc)
        counts = unique((1, 2, Threads.nthreads(:default)))
        outs = map(counts) do k
            b1, b2 = mkb(30000), mkb(30000)
            lum = workers(k, b1.rep) do
                collide!(solver, b1, b2, CPUThreadsBackend)
            end
            (lum, map(copy, coordinate_arrays(b1.rep)), map(copy, coordinate_arrays(b2.rep)))
        end
        for other in 2:length(outs)
            @test outs[1][1] == outs[other][1]
            @test all(a == b for (a, b) in zip(outs[1][2], outs[other][2]))
            @test all(a == b for (a, b) in zip(outs[1][3], outs[other][3]))
        end
    end
end
@testset "CPU strong-strong collide allocation does not scale with the pair count" begin
    # The suite's performance regression test, and it asserts ALLOCATION rather
    # than wall time on purpose.
    #
    # Wall time is what users care about, but a wall-clock bound here would be
    # the wrong instrument: this file aborts at its first failure, so one flake
    # on a loaded shared machine costs the whole gate — including the CUDA half,
    # which is the recorded dominant failure class. Timing belongs in
    # `profiling/benchmark_collide_cpu.jl`, which reports s/collide, GC share
    # and thread utilisation on demand.
    #
    # Allocation is the right proxy because it is (a) deterministic and
    # machine-independent, so it cannot flake, and (b) what the 2026-08-09
    # CPU-threading campaign actually bought: PIC went 41.03 -> 2.99 s/collide
    # at the production point, and the bulk of that came from removing memory
    # traffic, not from adding threads — the wall-time ceiling on that box was
    # measured to be memory bandwidth. See
    # `docs/history/cpu_threading_2026_08_09.md`.
    #
    # THE PROPERTY, which is stronger than any absolute number: the pair loop
    # holds each slice resident and copies once per pair instead of gathering,
    # copying and scattering per pair. So a collide's allocation is set by the
    # BEAM size, not by the number of slice pairs. Quadrupling the pairs (3 -> 6
    # slices is 9 -> 36 pairs) must therefore barely move it.
    #
    # Discriminating power, measured against the pre-campaign commit d0fb3f2:
    #
    #                          at HEAD      d0fb3f2
    #     3 slices, 9 pairs    6.1 x beam   110.7 x beam
    #     6 slices, 36 pairs   6.9 x beam   219.0 x beam
    #     growth 9 -> 36 pairs   1.14x         1.98x
    #
    # Both bounds below fail on the old code by a wide margin and pass now with
    # roughly 3x headroom, which is the room a future refactor has before it has
    # to think about this.
    n = 30000
    beam_bytes = 6 * n * sizeof(Float64)
    mkr_a(m) = begin
        s(scale, phase) = [scale * sin(0.7 * i + phase) for i in 1:m]
        z = [2.0e-2 * sin(0.7 * i + 2.0) + 1.0e-3 * sin(3.1 * i) for i in 1:m]
        Phase6DRep(s(1.0e-4, 0.0), s(1.0e-5, 0.3), s(1.0e-4, 0.9),
                   s(1.0e-5, 1.2), z, s(1.0e-4, 2.5))
    end
    mkb_a(m) = begin
        rep = mkr_a(m)
        Beam(rep, CPUThreadsBackend; npart=m)   # coordinate-only (API migration stage 4): the solvers give kbb1, kbb2
    end
    solvers = (
        ("pic", sl -> PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                                       grid=(16, 16), green_cache=true, slicing=sl)),
        ("gpic", sl -> GaussianPICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                                                grid=(16, 16), green_cache=true, slicing=sl)),
    )
    for (label, mk) in solvers
        results = map((3, 6)) do nslices
            solver = mk(LongitudinalSlicing(nslices=nslices, method=:equal_count))
            # Warm first: the first call compiles, and compilation allocates far
            # more than the collide does. Fresh beams for the measured call so it
            # solves the same problem the warm one did.
            wb1, wb2 = mkb_a(n), mkb_a(n)
            warm_lum = collide!(solver, wb1, wb2, CPUThreadsBackend)
            b1, b2 = mkb_a(n), mkb_a(n)
            bytes = least_allocated(() -> collide!(solver, b1, b2, CPUThreadsBackend))   # kbb 1e-6: each reading solves the same problem
            (bytes=bytes, lum=warm_lum)
        end
        # Anti-vacuity: a collide that did nothing would allocate nothing and
        # pass every bound below.
        @test all(r -> isfinite(r.lum) && r.lum > 0, results)
        for r in results
            @test r.bytes <= 20 * beam_bytes
        end
        @test results[2].bytes <= 1.5 * results[1].bytes
        # Reported so a failure says by how much, not just that it failed.
        for (nslices, r) in zip((3, 6), results)
            @info "$label collide allocation" nslices pairs=nslices^2 MiB=round(r.bytes / 2^20, digits=2) x_beam=round(r.bytes / beam_bytes, digits=2)
        end
    end
end
@testset "Slice membership is one formula on both backends: Float32 particles sitting on a boundary land in the CPU's slice under every method (F-28)" begin
    # 2026-10-18 audit F-28 (U3-2): the CPU's `:equal_width` slicing bins by division (`_slice_bin`), the CUDA
    # twin compared z against `collect(range(zmin, zmax; length = ns + 1))`, which rounds differently: 5 of 6
    # Float32 particles placed exactly on a boundary landed one slice apart (0 of 6 in Float64), while the suite's
    # parity pin on random beams said bit-identical. `_slice_bin` is now device-safe and both backends' equal-width
    # slicing (and the equal-area histogram) call it. (1) Through the parser: the CUDA equal-width slicing and the
    # equal-area histogram kernel call `_slice_bin`, and no CUDA kernel spells its own `floor(d)` bin. (2) The
    # function keeps the CPU's decisions: `clamp(floor(Int, d) + 1, 1, bins)` for every representable quotient.
    # (3) On the GPU: boundary-sitting particles, every method, both precisions, the same members per slice.
    O = Octopus
    cuda_file = joinpath(pkgdir(Octopus), "src", "tasks", "strongstrong", "pic_cuda.jl")
    calls = _src_expr_sites(ex -> ex.head === :call && _callee_name(ex.args[1]) === :_slice_bin, [cuda_file])
    broadcasts = _src_expr_sites(ex -> ex.head === :. && ex.args[1] === :_slice_bin, [cuda_file])
    @test Set(x.func for x in vcat(calls, broadcasts)) ==
          Set([:_cuda_equal_area_histogram_kernel!, :_cuda_equal_width_slices])
    floors = _src_expr_sites(ex -> ex.head === :call && _callee_name(ex.args[1]) === :unsafe_trunc &&
                                   any(a -> a isa Expr && a.head === :call && _callee_name(a.args[1]) === :floor,
                                       ex.args), [cuda_file])
    @testset let own_bin_formulas = ["$(x.file):$(x.line) $(x.func)" for x in floors]
        @test isempty(floors)
    end
    for d in (-1.0e30, -2.5, -0.0, 0.0, 0.3, 0.9999999, 1.0, 2.0f0, 6.9999995f0, 7.0, 7.2, 1.0e30), bins in (1, 7)
        d > -1.0e18 && d < 1.0e18 && @test O._slice_bin(d, zero(d), one(d), bins) == clamp(floor(Int, d) + 1, 1, bins)
    end
    @test O._slice_bin(1.0e30, 0.0, 1.0, 7) == 7 && O._slice_bin(-1.0e30, 0.0, 1.0, 7) == 1
    @test O._slice_bin(NaN, 0.0, 1.0, 7) == 0 && O._slice_bin(Inf32, 0.0f0, 1.0f0, 7) == 0
    if CUDA_TESTS_ACTIVE
        CuA = O.CUDA.CuArray
        for T in (Float32, Float64)
            zmin, zmax, ns = T(-3.1), T(2.7), 7
            boundary = collect(range(zmin, zmax; length=ns + 1))
            interior = T[zmin + (zmax - zmin) * T((k - 0.5) / 40) for k in 1:40]
            z = vcat(boundary, interior, boundary[2:end-1] .+ eps.(boundary[2:end-1]),
                     boundary[2:end-1] .- eps.(boundary[2:end-1]))
            n = length(z)
            o = zeros(T, n)
            rep = O.Phase6DRep(copy(o), copy(o), copy(o), copy(o), z, copy(o))
            drep = O.Phase6DRep(CuA(o), CuA(o), CuA(o), CuA(o), CuA(z), CuA(o))
            for method in (:equal_width, :equal_area, :equal_count, :normal_quantile, :specified)
                sl = method === :specified ?
                    LongitudinalSlicing(nslices=4, method=method, positions=[boundary[3], boundary[4], boundary[6]]) :
                    LongitudinalSlicing(nslices=ns, method=method)
                c = O.longitudinal_slices(rep, sl)
                g = O._cuda_longitudinal_slices(drep, sl)
                apart = [(s, setdiff(c.indices[s], Array(g.indices[s]))) for s in eachindex(c.indices)
                         if sort(c.indices[s]) != sort(Array(g.indices[s]))]
                @testset let T = T, method = method, slices_apart = apart
                    @test isempty(apart)
                    @test c.boundary == g.boundary && c.weight == g.weight
                end
            end
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "CUDA equal_area histogram matches the CPU membership rule" begin
    # R8 (part 6): the histogram is now one atomic kernel pass instead of a
    # device broadcast + reduction PER BIN (57.8 ms -> 3.2 ms at n=1e6,
    # ns=15). U2-2 then aligned its membership with the CPU `_slice_bin`
    # (division + clamp): the kernel must land every live finite particle in
    # the bin the CPU `_threaded_histogram` gives it, bit for bit -- the old
    # edge-comparison rule disagreed on ~0.8% of quantized-z samples and
    # dropped rounding orphans the CPU clamps into the extreme bins.
    if CUDA_TESTS_ACTIVE
        oracle(z_h, flags_h, zmin, width, bins) = begin
            counts = zeros(Int, bins)
            for (i, zi) in enumerate(z_h)
                flags_h === nothing || flags_h[i] || continue
                b = Octopus._slice_bin(zi, zmin, width, bins)
                b == 0 || (counts[b] += 1)
            end
            counts
        end
        kernel_counts(z_d, flags_d, zmin, width, bins) = begin
            counts_d = Octopus.CUDA.zeros(Int32, bins)
            threads = 256
            Octopus.CUDA.@cuda threads=threads blocks=cld(length(z_d), threads) Octopus._cuda_equal_area_histogram_kernel!(
                counts_d, z_d, flags_d, zmin, width, bins)
            Int.(Array(counts_d))
        end
        for (n, bins, quantize) in ((2000, 45, true), (2000, 45, false),
                                    (777, 10, true), (1000, 7, false))
            z_h = [2.0e-2 * sin(0.7 * i + 2.0) + 1.0e-3 * sin(3.1 * i) for i in 1:n]
            quantize && (z_h = round.(z_h; digits=3))
            flags_h = [i % 5 != 0 for i in 1:n]         # some dead
            zmin, zmax = extrema(z_h[flags_h])
            width = (zmax - zmin) / bins
            z_d = Octopus.CUDA.CuArray(z_h)
            flags_d = Octopus.CUDA.CuArray(flags_h)
            @test kernel_counts(z_d, flags_d, zmin, width, bins) ==
                  oracle(z_h, flags_h, zmin, width, bins)
            zmin2, zmax2 = extrema(z_h)
            width2 = (zmax2 - zmin2) / bins
            @test kernel_counts(z_d, nothing, zmin2, width2, bins) ==
                  oracle(z_h, nothing, zmin2, width2, bins)
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "Spectral solve/eval split is exact" begin
    # R12 (part 6): the transverse path now solves each source once and
    # evaluates the stored mesh per field slice. This pins the seam: a stored
    # mesh must evaluate bit-identically to the monolithic solve-and-eval.
    # (At the change itself, full transverse collides were captured pre- and
    # post-refactor and diffed bit-identical at 4 threads, ns=8.)
    #
    # `_spectral_field_grid!` IS the composition `solve!` then `eval`, so the
    # bitwise lines below cannot see a defect inside either half (2026-10-18
    # audit F-214/U33-1: an eval returning an all-zero field passed them). The
    # independent reference is the allocating `_spectral_field_grid`, a
    # separate implementation of the same deposit, DST solve and bilinear
    # evaluation (unit-charge normalisation before the transform, FFTW `r2r`
    # calls and `_spectral_cosderiv` instead of the workspace's padded plans),
    # so the two agree to roundoff and not by construction: 1e-12 of the
    # field's scale, two orders above the roundoff of a 32x32 DST pair.
    mkc(scale, phase, n) = [scale * sin(0.7 * i + phase) for i in 1:n]
    sx, sy = mkc(1.0e-4, 0.0, 500), mkc(1.0e-4, 0.9, 500)
    fx, fy = mkc(8.0e-5, 0.4, 300), mkc(8.0e-5, 1.3, 300)
    L = 2.0e-4
    ws1 = Octopus._SpectralGridWS(32, 32)
    ws2 = Octopus._SpectralGridWS(32, 32)
    Ex0, Ey0 = Octopus._spectral_field_grid!(ws1, sx, sy, fx, fy, L, L)
    Octopus._spectral_field_grid_solve!(ws2, sx, sy, L, L)
    Ex1, Ey1 = Octopus._spectral_field_grid_eval(copy(ws2.Exg), copy(ws2.Eyg),
                                                 32, 32, fx, fy, L, L)
    @test Ex1 == Ex0                      # a stored mesh evaluates as a live one
    @test Ey1 == Ey0
    Exr, Eyr = Octopus._spectral_field_grid(sx, sy, fx, fy, L, L, 32, 32)
    scale = max(maximum(abs, Exr), maximum(abs, Eyr))
    @test scale > 0                       # the reference saw a field
    @testset let rel_x = maximum(abs, Ex1 .- Exr) / scale, rel_y = maximum(abs, Ey1 .- Eyr) / scale
        @test rel_x <= 1.0e-12
        @test rel_y <= 1.0e-12
    end
end
@testset "Strong-strong lines bind the survey, the apertures and the reference chain as a TrackingTask line does" begin
    # 2026-10-19 fix batch, unit R: comprehensive audit 2026-10-18, F-4 (U6-1,
    # U6-2, U6-3). `_split_strong_strong_line` compiled every element straight
    # through `_append_runtime_line!` and never ran the three binding steps the
    # TrackingTask compile performs (`_bind_apertures`, `_bind_survey`,
    # `_validate_reference_chain`); the two compiles now share ONE
    # `_bind_line_entries` (src/tasks/Tasks.jl), each strong-strong line
    # surveyed against its own arc length (a collision marker has none).
    # Measured unfixed (result/comprehensive_audit_2026_10_18/probes/U6): a
    # ThinRFCavity in a strong-strong line tracked `ds_turn = NaN`, max|dz| =
    # 0.1986 against the TrackingTask twin at sigma_z = 1e-2 while the
    # cavity-free control was bitwise; the two-E0 lattice the TrackingTask
    # refuses was accepted and tracked; an aperture killed with no record, no
    # count, no /losses group, `loss_summary(rep, task)` threw a MethodError,
    # and the collision's refusal blamed "the beam particles".
    cpu = CPUThreadsExecutionPolicy(threads=1)
    refusal(f) = try f(); nothing catch e; e end
    function capture_stdout(f)   # drained on a task: a full pipe cannot deadlock the capture
        original = stdout
        rd, wr = redirect_stdout()
        reader = @async read(rd, String)
        try
            f()
        finally
            redirect_stdout(original)
            close(wr)
        end
        return fetch(reader)
    end
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    # A zero-strength soft-Gaussian kick adds exactly 0.0 to every coordinate,
    # but the slice-pair collision also drifts each particle to the collision
    # point and back (`_forward_virtual_drift`, then `_reverse_virtual_drift`:
    # y + S py, then - S py), which returns a coordinate within two ulps of
    # max(|y|, |S py|) and exactly for most particles. So the null collision is
    # the identity to rounding, not bitwise: measured 2026-12-05, one particle
    # of 64 one ulp off in y (0.01674380183542235 against ...345) for the
    # stream id 1000004 the counter handed out once the stage 2 peel of
    # legacy.jl changed this testset's predecessors, on the CPU and the CUDA
    # twin alike; exact for every id the gates before it drew. The twins below
    # therefore compare the LINES' compiles to within 8 ulps of each
    # coordinate's largest magnitude (fourfold headroom over one crossing per
    # turn; asserted by the control arm), where the defects they name moved z
    # by 0.1986: thirteen orders of magnitude apart.
    null = GaussianPoissonSolver(kbb1=0.0, kbb2=0.0)
    ip = StrongStrongCollision(:ip; poisson_solver=null)
    set_global_rng!(seed=11, method=:philox)
    coords(b) = Tuple(Array(getproperty(b.rep, c)) for c in (:x, :px, :y, :py, :z, :pz))
    # Each coordinate's largest difference between two beams, in ulps of the
    # coordinate's largest magnitude in the first.
    ulps_apart(a, b) = [maximum(abs.(x .- y); init=0.0) / eps(max(maximum(abs, x; init=0.0), floatmin(Float64)))
                        for (x, y) in zip(coords(a), coords(b))]

    # (1) The RF cavity twin. 1 GeV protons (beta0 = 0.346, 1/gamma0^2 = 0.88):
    # the velocity slip `ds_turn (beta/beta0 - 1)` the survey binds is of the
    # order of sigma_z here, so an unbound cavity is a different model.
    E0 = 1.0e9
    cav() = ThinRFCavitySpec(400.8e6; voltage=1.0e6, e0=E0, mc2=PMASS_EV)
    dr = DriftSpec(L=100.0)
    mk(id) = Beam(64, cpu, Float64; charge=1.0, mc2=PMASS_EV, E0=E0,
                  npart=1.0e11, rng_id=id, beta=(1.0, 1.0, 1.0e-2 / 1.0e-3),
                  alpha=(0.0, 0.0, 0.0), emit=(1.0e-4, 1.0e-4, 1.0e-2) .^ 2 ./ (1.0, 1.0, 1.0e-2 / 1.0e-3), cutoff=3.0)
    blocks = Octopus._strong_strong_runtime_blocks(StrongStrongTask((ip, dr, cav()), (ip, dr, cav())), 1)
    cav_ss = only(e for e in Octopus._strong_strong_physics_line(blocks) if e isa Octopus.ThinRFCavity)
    cav_tt = only(e.element for e in Octopus._runtime_entries(TrackingTask((dr, cav())))
                  if e isa Octopus.PhysicsEntry && e.element isa Octopus.ThinRFCavity)
    @test cav_tt.ds_turn == 100.0
    @test cav_ss.ds_turn == cav_tt.ds_turn          # was NaN: the one-cavity line's whole 100 m turn
    # What the compile bound, carried by the blocks: one cavity, the line's own
    # arc length as its circumference, no aperture, no record.
    @test blocks.binding == (apertures=0, loss_record=false, loss_rows=false,
                             rf_cavities=1, accelerating_cavities=0, circumference=100.0,
                             collision_markers=1)                  # the marker the line was cut at (R2, 2026-11-26)
    # Control: the cavity-free line is bitwise through both task kinds.
    a = mk(rid + 1); execute!(TrackingTask((dr,); policy=cpu), a; turns=1)
    b1 = mk(rid + 1); b2 = mk(rid + 2)
    execute!(StrongStrongTask((ip, dr), (ip, dr); policy=cpu), b1, b2; turns=1)
    @test all(<=(8), ulps_apart(a, b1))
    # The cavity line: the same bound op through the same fused kernel, to rounding.
    a = mk(rid + 1); execute!(TrackingTask((dr, cav()); policy=cpu), a; turns=1)
    b1 = mk(rid + 1); b2 = mk(rid + 2)
    execute!(StrongStrongTask((ip, dr, cav()), (ip, dr, cav()); policy=cpu), b1, b2; turns=1)
    @test all(<=(8), ulps_apart(a, b1))             # was max|dz| = 0.1986
    # The premise, so the equality cannot hold vacuously: the bare cavity (no
    # survey, `ds_turn = NaN`, the documented s = 0 boundary) tracks a model
    # more than one sigma_z (1e-2) away from the bound one at this working point.
    bare = mk(rid + 1)
    track!(bare.rep, (compile_runtime(dr), compile_runtime(cav())), 1; policy=cpu)
    @test isnan(compile_runtime(cav()).ds_turn)
    @test maximum(abs.(a.rep.z .- bare.rep.z)) > 1.0e-2
    # The harmon form resolves its frequency against the line's circumference
    # through the strong-strong compile too; it refused outright before,
    # naming the TrackingTask as the only way.
    hc = ThinRFCavitySpec(; harmon=134, voltage=1.0e6, e0=E0, mc2=PMASS_EV)
    hblocks = Octopus._strong_strong_runtime_blocks(StrongStrongTask((ip, dr, hc), (ip, dr, hc)), 1)
    cav_h = only(e for e in Octopus._strong_strong_physics_line(hblocks) if e isa Octopus.ThinRFCavity)
    @test isfinite(cav_h.k) && cav_h.k ≈ 2 * pi * 134 * cav_h.beta0 / 100.0
    b1 = mk(rid + 1); b2 = mk(rid + 2)
    execute!(StrongStrongTask((ip, dr, hc), (ip, dr, hc); policy=cpu), b1, b2; turns=1)
    @test all(isfinite, b1.rep.z)

    # (2) The two-E0 lattice (two ring cavities declaring different reference
    # energies in one line): refused by both task kinds with the chain message.
    c1 = ThinRFCavitySpec(400.8e6; voltage=1.0e6, e0=1.0e9, mc2=PMASS_EV)
    c2 = ThinRFCavitySpec(400.8e6; voltage=1.0e6, e0=2.0e9, mc2=PMASS_EV)
    err_tt = refusal(() -> execute!(TrackingTask((dr, c1, dr, c2); policy=cpu), mk(rid + 1); turns=1))
    err_ss = refusal(() -> execute!(StrongStrongTask((ip, dr, c1, dr, c2), (ip, dr, c1, dr, c2); policy=cpu),
                                    mk(rid + 1), mk(rid + 2); turns=1))
    @test err_tt isa ArgumentError && occursin("cavity reference chain broken", err_tt.msg)
    @test err_ss isa ArgumentError && occursin("cavity reference chain broken", err_ss.msg)   # was ACCEPTED

    # (3) An aperture in a strong-strong line: two of eight particles outside
    # |x| < 2 mm in beam 1; beam 2's line has no aperture.
    ap = ApertureSpec(x_limit=2.0e-3, name="COLL_A")
    mk8(id) = Beam(8, cpu, Float64; charge=1.0, mc2=PMASS_EV, E0=275.0e9,
                   npart=1.0e11, rng_id=id, beta=(0.8, 0.072, 6.0e-2 / 6.6e-4),
                   alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 6.0e-2 / 6.6e-4), cutoff=5.0)
    outside!(b) = (b.rep.x[1] = 5.0e-3; b.rep.x[2] = -3.0e-3; b)
    line1 = (ap, ip)
    line2 = (DriftSpec(L=1.0), ip)
    # (3a) Without allow_lost_particles the collision refuses the NaN corpses,
    # and the refusal names the aperture that made them, the beam and the
    # remedy, in front of the collision's own message.
    err = refusal(() -> execute!(StrongStrongTask(line1, line2; policy=cpu),
                                 outside!(mk8(rid + 1)), mk8(rid + 2); turns=1))
    @test err isa ArgumentError
    @test occursin("COLL_A", err.msg) && occursin("killed 2", err.msg) && occursin("beam 1", err.msg)
    @test occursin("allow_lost_particles", err.msg) && occursin("non-finite particle coordinate(s)", err.msg)
    # ... and with an artifact the refused run still delivers /losses/beam_1,
    # written by the crash flush from what the rank saw, unfolded (the
    # TrackingTask's rule: a crashed run flushes the losses recorded so far).
    pcrash = tempname() * ".h5"
    err_art = refusal(() -> execute!(StrongStrongTask(line1, line2; policy=cpu, artifact=pcrash),
                                     outside!(mk8(rid + 1)), mk8(rid + 2); turns=1))
    @test err_art isa ArgumentError && occursin("COLL_A killed 2", err_art.msg)
    lcr = read(TaskOutput(pcrash), :losses)
    @test propertynames(lcr) == (:beam_1,) && lcr.beam_1.aperture_counts == [2] &&
          lcr.beam_1.particle_id == [1, 2]
    @test lcr.beam_1.summary == (particles=8, live=6, dead=2, logged=2, folded=false, unattributed=0)
    rm(pcrash; force=true)
    # (3b) With the flag: a record per beam, counts by name, a summary that
    # identifies the beam by its storage, nothing for the aperture-free line.
    task = StrongStrongTask(line1, line2; policy=cpu)
    b1 = outside!(mk8(rid + 1)); b2 = mk8(rid + 2)
    out = capture_stdout() do
        allow_lost_particles() do; execute!(task, b1, b2; turns=1); end
    end
    @test count(isnan, b1.rep.x) == 2 && count(isnan, b2.rep.x) == 0
    @test loss_counts(loss_record(task, 1)) == [2]          # the record was never bound before
    @test loss_record(task, 2) === nothing
    @test_throws ArgumentError loss_record(task)             # two beams: say which
    s1 = loss_summary(b1.rep, task)                          # was a MethodError (no loss_counts method)
    @test s1 == (particles=8, live=6, dead=2, logged=2, unattributed=0, by_aperture=[2], names=["COLL_A"])
    @test loss_summary(b1, task) == s1 == loss_summary(b1.rep, task, 1) == loss_summary(b1, task, 1)
    @test loss_summary(b2.rep, task) == (particles=8, live=8, dead=0, logged=0, unattributed=0,
                                         by_aperture=Int[], names=String[])
    @test_throws ArgumentError loss_summary(mk8(rid + 3).rep, task)   # neither beam the task ran
    # No artifact: the summary goes to stdout, per beam and per collimator.
    @test occursin("beam 1", out) && occursin("2 of 8 particles lost", out) && occursin("COLL_A", out)
    # Stepping the same beam again accumulates on the same record (the
    # TrackingTask's rule); nothing new dies.
    rec1 = loss_record(task, 1)
    again = capture_stdout() do
        allow_lost_particles() do; execute!(task, b1, b2; turns=1); end
    end
    @test loss_record(task, 1) === rec1 && loss_counts(rec1) == [2]
    @test occursin("2 of 8 particles lost", again)   # cumulative, reported again
    # (3c) The artifact: /losses/beam_1 equal, field for field, to the /losses
    # the TrackingTask writes for the same beam through the same aperture; no
    # group for the aperture-free line 2; the console quiet; the readers serve
    # the per-beam layout.
    pss = tempname() * ".h5"
    ptt = tempname() * ".h5"
    b1 = outside!(mk8(rid + 1)); b2 = mk8(rid + 2); a = outside!(mk8(rid + 1))
    task_art = StrongStrongTask(line1, line2; policy=cpu, artifact=pss)
    audit = ExecutionAudit()
    quiet = capture_stdout() do
        allow_lost_particles() do
            with_execution_audit(audit) do; execute!(task_art, b1, b2; turns=1); end
            execute!(TrackingTask((ap,); policy=cpu, artifact=ptt), a; turns=1)
        end
    end
    @test isempty(quiet)
    lss = read(TaskOutput(pss), :losses)
    ltt = read(TaskOutput(ptt), :losses)
    @test propertynames(lss) == (:beam_1,)
    @test lss.beam_1 == ltt
    @test ltt.summary == (particles=8, live=6, dead=2, logged=2, folded=true, unattributed=0)
    @test lss.beam_1.aperture_names == ["COLL_A"] && lss.beam_1.aperture_counts == [2] &&
          lss.beam_1.particle_id == [1, 2] && lss.beam_1.aperture_s == [0.0]
    # `/beam_references` holds one row per execute! and beam in every artifact since API
    # migration stage 6 (ruling 41; only its RECEIPT is conditional on a movable reference).
    # ... and `/beam_recipes` with its texts since plan step 9 part (c).
    @test Octopus.HDF5.h5open(f -> sort(String.(keys(f))), pss) ==
          ["beam_recipe_texts", "beam_recipes", "beam_references", "execution", "gaussian_fields", "losses", "luminosity"]
    # The collision has zero strength but binds a Gaussian field for each
    # beam. The aperture-only control has no such binding.
    fields = read(TaskOutput(pss), :gaussian_fields)
    @test fields.beam == [1, 2] && fields.label == ["ip", "ip"]
    @test fields.requested == fields.actual == ["standard", "standard"]
    @test isempty(read(TaskOutput(ptt), :gaussian_fields).slot)
    @test !haskey(read(TaskOutput(ptt)), "gaussian_fields")
    @test read(TaskOutput(pss))["losses"].beam_1.apertures == ["COLL_A"]
    @test read(TaskOutput(pss), :all).losses == lss
    # The receipts say what each line's compile bound, per beam, with the
    # record decided at execute!; the report states the spec-level half.
    rs = execution_receipts(audit)
    bind = [r.values for r in rs if r.consumer === :strong_strong_line_binding]
    @test length(bind) == 2
    @test bind[1] == (beam=1, apertures=1, loss_record=true, loss_rows=true,
                      rf_cavities=0, accelerating_cavities=0, circumference=0.0, collision_markers=1)
    @test bind[2] == (beam=2, apertures=0, loss_record=false, loss_rows=false,
                      rf_cavities=0, accelerating_cavities=0, circumference=1.0, collision_markers=1)
    rep = configuration_report(task_art, b1, b2)
    @test rep.binding == (beam1=(apertures=1, rf_cavities=0, accelerating_cavities=0, circumference=0.0, collision_markers=1),
                          beam2=(apertures=0, rf_cavities=0, accelerating_cavities=0, circumference=1.0, collision_markers=1))
    rm(pss; force=true); rm(ptt; force=true)

    # (3d) Units R and S joined at integration (2026-10-19): the per-beam
    # groups follow the replay rule across task objects. A continued file
    # (append=true) written by a NEW StrongStrongTask keeps window 1's
    # /losses/beam_1 rows below the incoming window's first turn and appends
    # its own, the counts following the rows (`_ra_write_losses!` merging from
    # `_ra_existing_losses_group`); a task whose beam-1 line names another
    # aperture is refused by name at the prepare (`_ra_check_loss_apertures`,
    # the per-beam form), the file left as found.
    prepl = tempname() * ".h5"
    allow_lost_particles() do
        execute!(StrongStrongTask(line1, line2; policy=cpu, artifact=RunArtifact(prepl; append=true)),
                 outside!(mk8(rid + 1)), mk8(rid + 2); turns=1)
    end
    w1 = read(TaskOutput(prepl), :losses).beam_1
    @test w1.turn == [0, 0] && w1.particle_id == [1, 2] && w1.aperture_counts == [2]
    allow_lost_particles() do
        execute!(StrongStrongTask(line1, line2; policy=cpu, artifact=RunArtifact(prepl; append=true)),
                 outside!(mk8(rid + 1)), mk8(rid + 2); turns=1, start_turn=1)
    end
    w2 = read(TaskOutput(prepl), :losses).beam_1
    @test w2.turn == [0, 0, 1, 1] && w2.particle_id == [1, 2, 1, 2] && w2.aperture_counts == [4]
    @test w2.summary.logged == 2 && read(TaskOutput(prepl), :execution).start_turn == [0, 1]
    lineB = (ApertureSpec(x_limit=2.0e-3, name="COLL_B"), ip)
    errB = refusal(() -> execute!(StrongStrongTask(lineB, line2; policy=cpu,
                                                   artifact=RunArtifact(prepl; append=true)),
                                  outside!(mk8(rid + 1)), mk8(rid + 2); turns=1, start_turn=2))
    @test errB isa ArgumentError && occursin("/losses/beam_1", errB.msg) && occursin("COLL_B", errB.msg)
    @test read(TaskOutput(prepl), :losses).beam_1 == w2
    @test read(TaskOutput(prepl), :execution).start_turn == [0, 1]
    rm(prepl; force=true)

    # (4) The CUDA twin of (1) and (3b), small: the same bound line on the
    # device, the record on the beam's device. CPU against CUDA is not pinned
    # (libdevice `sin` is a few ulps off `Base.sin`); the two task kinds on
    # ONE backend run the same fused kernel over the same bound op (to the
    # collision's rounding, as in (1)).
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        gpu = CUDAExecutionPolicy()
        mkg(id) = Beam(64, gpu, Float64; charge=1.0, mc2=PMASS_EV, E0=E0,
                       npart=1.0e11, rng_id=id, beta=(1.0, 1.0, 1.0e-2 / 1.0e-3),
                       alpha=(0.0, 0.0, 0.0), emit=(1.0e-4, 1.0e-4, 1.0e-2) .^ 2 ./ (1.0, 1.0, 1.0e-2 / 1.0e-3), cutoff=3.0)
        ag = mkg(rid + 1); execute!(TrackingTask((dr, cav()); policy=gpu), ag; turns=1)
        g1 = mkg(rid + 1); g2 = mkg(rid + 2)
        execute!(StrongStrongTask((ip, dr, cav()), (ip, dr, cav()); policy=gpu), g1, g2; turns=1)
        @test all(<=(8), ulps_apart(ag, g1))
        mk8g(id) = Beam(8, gpu, Float64; charge=1.0, mc2=PMASS_EV, E0=275.0e9,
                        npart=1.0e11, rng_id=id, beta=(0.8, 0.072, 6.0e-2 / 6.6e-4),
                        alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 6.0e-2 / 6.6e-4), cutoff=5.0)
        g1 = mk8g(rid + 1)
        Octopus.CUDA.@allowscalar begin
            g1.rep.x[1] = 5.0e-3
            g1.rep.x[2] = -3.0e-3
        end
        g2 = mk8g(rid + 2)
        tg = StrongStrongTask(line1, line2; policy=gpu)
        outg = capture_stdout() do
            allow_lost_particles() do; execute!(tg, g1, g2; turns=1); end
        end
        @test occursin("beam 1", outg) && occursin("2 of 8 particles lost", outg)
        @test loss_counts(loss_record(tg, 1)) == [2] && !(loss_record(tg, 1).counts isa Array)
        @test loss_summary(g1.rep, tg) == s1
    else
        @test_skip "CUDA device not available: the strong-strong binding's CUDA twin is not checked"
    end
    set_global_rng!(seed=0x5eed, method=:philox)
end
@testset "StrongStrongTask loss_report reaches its consumer: every beam reconciled, or none" begin
    # Plan step 4 (owner decision 18; the 2026-10-19 fix batch's unit R left
    # it to the owner): `loss_report` is the TrackingTask's switch applied per
    # beam. On (the default) every execute! reconciles BOTH beams, aperture or
    # not -- an aperture-free line is exactly where a particle goes non-finite
    # with nothing to blame -- and reports: silent when nothing was lost,
    # stdout per beam without an artifact, the unattributed warning either
    # way. Off skips the reduction and with it the detection. Before the
    # option, an aperture-free strong-strong run that lost a particle under
    # allow_lost_particles printed NOTHING (this testset's first block was red
    # on that tree: no "beam 1: loss summary", no warning, and no
    # `loss_report` field on the receipt).
    cpu = CPUThreadsExecutionPolicy(threads=1)
    function capture_stdout(f)   # drained on a task: a full pipe cannot deadlock the capture
        original = stdout
        rd, wr = redirect_stdout()
        reader = @async read(rd, String)
        try
            f()
        finally
            redirect_stdout(original)
            close(wr)
        end
        return fetch(reader)
    end
    rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 2_000_000)
    mk8(id) = Beam(8, cpu, Float64; charge=1.0, mc2=PMASS_EV, E0=275.0e9,
                   npart=1.0e11, rng_id=id, beta=(0.8, 0.072, 6.0e-2 / 6.6e-4),
                   alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 6.0e-2 / 6.6e-4), cutoff=5.0)
    dead!(b) = (b.rep.x[3] = NaN; b)        # gone non-finite with nothing collimating
    ip = StrongStrongCollision(:ip)
    line = (DriftSpec(L=1.0), ip)
    output_receipt(audit) = only(r.values for r in execution_receipts(audit) if r.consumer === :strong_strong_output)
    function run(task, b1, b2)
        audit = ExecutionAudit()
        logs = Any[]
        out = capture_stdout() do
            collected, _ = Test.collect_test_logs(; min_level=Base.CoreLogging.Warn) do
                allow_lost_particles() do
                    with_execution_audit(audit) do
                        execute!(task, b1, b2; turns=1)
                    end
                end
            end
            append!(logs, collected)
        end
        return out, [string(l.message) for l in logs], output_receipt(audit)
    end
    # (1) The default, aperture-free lines, one particle of beam 1 lost:
    # reconciled, printed for beam 1 only, warned as unattributed; the
    # receipt carries the switch.
    task = StrongStrongTask(line, line; policy=cpu)
    @test task.loss_report === true === strong_strong_task_option_schema().loss_report.default
    out, warned, receipt = run(task, dead!(mk8(rid + 1)), mk8(rid + 2))
    @test occursin("beam 1: loss summary: 1 of 8 particles lost (7 live)", out)
    @test occursin("(unattributed)", out) && !occursin("beam 2", out)
    @test count(m -> occursin("beam 1: particles were lost with no aperture responsible", m), warned) == 1
    @test receipt.loss_report === true
    @test loss_record(task, 1) === nothing && loss_record(task, 2) === nothing   # no aperture: no record
    # (2) Off: the same run reconciles nothing, prints nothing, warns nothing.
    task_off = StrongStrongTask(line, line; policy=cpu, loss_report=false)
    out_off, warned_off, receipt_off = run(task_off, dead!(mk8(rid + 1)), mk8(rid + 2))
    @test isempty(out_off) && isempty(warned_off)
    @test receipt_off.loss_report === false
    # (3) On, nothing lost: silent (the "usable in a test suite" rule).
    out_clean, warned_clean, _ = run(StrongStrongTask(line, line; policy=cpu), mk8(rid + 1), mk8(rid + 2))
    @test isempty(out_clean) && isempty(warned_clean)
    # (4) An aperture and an artifact: the rows of /losses/beam_1 are written
    # either way; the summary attributes only with the switch on (the
    # TrackingTask's "detection off, records still written").
    ap = ApertureSpec(x_limit=2.0e-3, name="COLL_LR")
    outside!(b) = (b.rep.x[1] = 5.0e-3; b)
    for flag in (true, false)
        path = tempname() * ".h5"
        t = StrongStrongTask((ap, ip), line; policy=cpu, artifact=path, loss_report=flag)
        o, w, r = run(t, outside!(mk8(rid + 1)), mk8(rid + 2))
        @test isempty(o) && isempty(w)               # console-quiet with an artifact; all attributed
        @test r.loss_report === flag
        l = read(TaskOutput(path), :losses)
        @test propertynames(l) == (:beam_1,) && l.beam_1.aperture_counts == [1] && l.beam_1.particle_id == [1]
        if flag
            @test l.beam_1.summary == (particles=8, live=7, dead=1, logged=1, folded=true, unattributed=0)
        else
            @test l.beam_1.summary === nothing        # detection off, records still written
        end
        rm(path; force=true)
    end
    # (5) The report states it, beside the artifact entry; a value that is
    # not a Bool is refused by name, before anything is built.
    rep = configuration_report(task_off, mk8(rid + 1), mk8(rid + 2))
    @test [e.name for e in rep.output] == [:artifact, :loss_report]
    @test rep.output[2].requested === false && rep.output[2].consumer === :strong_strong_output &&
          occursin("skipped", rep.output[2].reason)
    err = try
        StrongStrongTask(line, line; loss_report=:yes)
        nothing
    catch e
        e
    end
    @test err isa ArgumentError && occursin("StrongStrongTask: loss_report must be true or false", err.msg) &&
          occursin(":yes", err.msg)
    # the twin keyword of the TrackingTask, the same refusal (Julia 1.12's
    # `::Bool` keyword said only "non-boolean (Symbol) used in boolean context")
    @test_throws "TrackingTask: loss_report must be true or false" TrackingTask((); loss_report=1)
end
@testset "The strong-strong physics line and observer tuples are cached per compilation and cost nothing per execute!" begin
    # 2026-10-17, fix J of the crab-cavity noise audit's second fix batch (fix
    # group F's open point; todo row "`_strong_strong_physics_line` still
    # boxes its 42 result elements"). `_strong_strong_physics_line` and
    # `_line_observers` rebuilt their tuples on every call -- the physics line
    # through a boxed `Any[]`, 12,064 B per call on the 41-element nine-type
    # pair, ten to twelve calls per `execute!` plus two of the observers' --
    # over blocks that are compiled once and cached. Both tuples are now built
    # once, when the blocks compile, and travel with them
    # (`StrongStrongBlocks`, src/tasks/strongstrong/interface.jl): a call is a
    # field read returning the same object every time, and a recompile -- a
    # knob assignment, a spec mutation -- replaces the blocks and the tuples
    # together. Measured on c061088 at 4 threads: 12,064 B and 32 B per call,
    # 507,056 B per `execute!(turns=1)`; fixed, 0 B, 0 B and 386,912 B
    # (result/audit_crab_noise_2026_10_16/fixes/J/repro_*.log). The pair is
    # batch 1's auditor/probe_ss_slope.jl fixture: 40 crab cavities of eight
    # harmonic counts plus a linear map per line, the collision first.
    set_global_rng!(seed=5, method=:philox)
    try
        crab(N) = ThinCrabCavitySpec{N}(394.0e6; strengthX=ntuple(_ -> 2.0e-6, N),
                                        strengthY=ntuple(_ -> 5.0e-7, N), phase=ntuple(_ -> 0.1, N))
        hetero = Tuple(crab(mod1(i, 8)) for i in 1:40)
        L6s(b, t) = Linear6DSpec{Float64}(; beta1=b, beta2=b, alpha1=(0.0, 0.0, 0.0),
                                          alpha2=(0.0, 0.0, 0.0), dmu=2pi .* t)
        l6a = L6s((0.55, 0.056, 12.7), (0.08, 0.14, -0.069))
        l6b = L6s((0.8, 0.072, 90.9), (0.228, 0.210, -0.01))
        ip = StrongStrongCollision(:ip)
        mkb(rng_id, charge, mc2, E0) = begin
            set_global_rng!(seed=5, method=:philox)
            Beam(64, CPUThreadsExecutionPolicy(), Float64;
                 beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                 emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0, rng_id=rng_id,
                 charge=charge, mc2=mc2, E0=E0, npart=1.0e10)
        end
        task = StrongStrongTask((ip, hetero..., l6a), (ip, hetero..., l6b))
        blocks1 = Octopus._strong_strong_runtime_blocks(task, 1)
        blocks2 = Octopus._strong_strong_runtime_blocks(task, 2)
        pl1 = Octopus._strong_strong_physics_line(blocks1)
        ob1 = Octopus._line_observers(blocks1)
        # The tuples are what the walks returned: the 41 elements in line
        # order, the eight cavity types then the map, no hook entry among
        # them, and no observer.
        @test length(pl1) == 41 && pl1[end] isa typeof(compile_runtime(l6a))
        @test [nameof(typeof(e)) for e in pl1[1:40]] == fill(:ThinCrabCavity, 40)
        @test length(unique(typeof.(pl1))) == 9
        @test ob1 === ()
        # (a) a call costs nothing after the first: a field read of the tuple
        # built at the fill (12,064 B and 32 B per call on c061088).
        f_sp(b) = least_allocated(() -> Octopus._strong_strong_physics_line(b))
        f_lo(b) = least_allocated(() -> Octopus._line_observers(b))
        for _ in 1:2
            f_sp(blocks1); f_lo(blocks1)
        end
        @testset let strong_strong_physics_line_bytes = f_sp(blocks1), line_observers_bytes = f_lo(blocks1)
            @test strong_strong_physics_line_bytes <= 64
            @test line_observers_bytes <= 64
        end
        # (b) the same object on every call, and an `execute!` -- which reads
        # the physics line ten times and the observers twice -- leaves the
        # blocks and the tuples as they were: nothing recompiles while no
        # epoch moves.
        @test Octopus._strong_strong_physics_line(blocks1) === pl1
        @test Octopus._line_observers(blocks1) === ob1
        b1, b2 = mkb(1, -1.0, EMASS_EV, 10.0e9), mkb(2, 1.0, PMASS_EV, 275.0e9)
        execute!(task, b1, b2; turns=1)
        @test Octopus._strong_strong_runtime_blocks(task, 1) === blocks1
        @test Octopus._strong_strong_runtime_blocks(task, 2) === blocks2
        @test Octopus._strong_strong_physics_line(blocks1) === pl1
        @test Octopus._strong_strong_physics_line(Octopus._strong_strong_runtime_blocks(task, 2)) ===
              Octopus._strong_strong_physics_line(blocks2)
        # (c) a recompile refreshes them. Line 1's cavity phase rides a knob
        # and line 2 holds a drift whose length is mutated in place: each
        # change moves its epoch, the next cache read replaces the blocks AND
        # the tuple, and the new tuple carries the new value. A read with no
        # change in between keeps both, and the knob assignment leaves the
        # knob-free line 2 as it was (the cache's own predicate): the negative
        # controls of a cache that never invalidates and one that never holds.
        @knob fixj_ss.phase = 0.1
        cav = ElementSpec{:thin_crab_cavity}(; N=1, frequency=394.0e6, strengthX=(2.0e-3,), strengthY=(0.0,),
                                              phase=(@knob_expr(fixj_ss.phase),))
        drift = DriftSpec(L=0.1)
        tk = StrongStrongTask((ip, cav, l6a), (ip, drift, l6b))
        k1 = Octopus._strong_strong_runtime_blocks(tk, 1)
        k2 = Octopus._strong_strong_runtime_blocks(tk, 2)
        p1 = Octopus._strong_strong_physics_line(k1)
        p2 = Octopus._strong_strong_physics_line(k2)
        @test p1[1].phase == (0.1,) && p2[1].L == 0.1
        set_knob!("fixj_ss.phase", 0.2)
        k1b = Octopus._strong_strong_runtime_blocks(tk, 1)
        p1b = Octopus._strong_strong_physics_line(k1b)
        @test k1b !== k1 && p1b !== p1
        @test p1b[1].phase == (0.2,)
        @test Octopus._strong_strong_runtime_blocks(tk, 2) === k2
        @test Octopus._strong_strong_runtime_blocks(tk, 1) === k1b &&
              Octopus._strong_strong_physics_line(k1b) === p1b
        drift.L = 0.2
        k2b = Octopus._strong_strong_runtime_blocks(tk, 2)
        p2b = Octopus._strong_strong_physics_line(k2b)
        @test k2b !== k2 && p2b !== p2
        @test p2b[1].L == 0.2
        @test Octopus._strong_strong_runtime_blocks(tk, 2) === k2b &&
              Octopus._strong_strong_physics_line(k2b) === p2b
    finally
        Octopus._forget_knob!("fixj_ss.phase")
        set_global_rng!(seed=0x5eed, method=:philox)
    end
end
@testset "Solver equality is by configuration" begin
    # U4 observation (2026-08-05 audit §7): _collision_solver compared the
    # two lines' solvers by identity, refusing structurally identical objects
    # built independently; solvers are immutable configuration records, so
    # equality is by type + resolved configuration. (This testset's sibling
    # half -- the text file's mixed-IP whole-row drop -- retired with the
    # text sink; the artifact's independent per-collision axes are pinned in
    # the run-artifact testset's dissolution case.)
    mkb(rng_id, charge, mc2, E0) = begin
        set_global_rng!(seed=5, method=:philox)
        Beam(300, CPUThreadsExecutionPolicy(), Float64;
            beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
            emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0, rng_id=rng_id,
            charge=charge, mc2=mc2, E0=E0, npart=1.0e10)
    end
    beams() = (mkb(1, -1.0, EMASS_EV, 10.0e9), mkb(2, 1.0, PMASS_EV, 275.0e9))
    L6s(b, t) = Linear6DSpec{Float64}(; beta1=b, beta2=b, alpha1=(0.0, 0.0, 0.0),
                                      alpha2=(0.0, 0.0, 0.0), dmu=2pi .* t)
    l6a = L6s((0.55, 0.056, 12.7), (0.08, 0.14, -0.069))
    l6b = L6s((0.8, 0.072, 90.9), (0.228, 0.210, -0.01))
    mkpic(; kw...) = PICPoissonSolver(; kbb1=1.0e-6, kbb2=1.0e-6,
        luminosity_scale=1.0, grid=(16, 16),
        slicing=LongitudinalSlicing(nslices=2, method=:equal_count), kw...)

    # (2) same configuration, distinct objects: accepted (threw
    # "different Poisson solver objects" before); a genuinely different
    # configuration still throws.
    t_eq = StrongStrongTask(
        (StrongStrongCollision(:ip; poisson_solver=mkpic()), l6a),
        (StrongStrongCollision(:ip; poisson_solver=mkpic()), l6b))
    b1, b2 = beams()
    @test (execute!(t_eq, b1, b2; turns=1); true)
    t_ne = StrongStrongTask(
        (StrongStrongCollision(:ip; poisson_solver=mkpic()), l6a),
        (StrongStrongCollision(:ip; poisson_solver=mkpic(grid=(24, 24))), l6b))
    b1, b2 = beams()
    @test_throws ArgumentError execute!(t_ne, b1, b2; turns=1)

    # U5-8 (2026-08-05_b audit): the identity-to-configuration change made
    # the turn loop rebuild and compare two solver_configuration NamedTuples
    # once per collision per TURN — measured 48 µs and 58,704 bytes per call
    # for distinct-but-equal solvers, pure waste since solvers are immutable
    # and the answer cannot change between turns. The preflight walk, which
    # already visits every collision once per execute!, now returns the
    # per-block resolved solvers and the turn loop indexes into them. This
    # pins the contract: one resolution, identical to what per-turn
    # resolution would produce, aligned with the blocks.
    let blocks1 = Octopus._strong_strong_runtime_blocks(t_eq, 1),
        blocks2 = Octopus._strong_strong_runtime_blocks(t_eq, 2)
        policy = Octopus._resolve_execution_policy(
            CPUThreadsExecutionPolicy(), b1.rep)
        # The beams too since the owner's rule of 2026-12-07: the walk resolves each
        # solver into their numeric type (`_resolve_solver_type`): here Float64 beams
        # under untyped solvers whose Float64 placeholder is already their type, so the
        # same solver marked `:derived` (plan step 7's fix unit FXC, lead R2-8).
        solvers = Octopus._preflight_solver_configurations!(
            t_eq, blocks1, blocks2, policy, b1, b2)
        @test length(solvers) == length(blocks1)
        for (k, (bl1, bl2)) in enumerate(zip(blocks1, blocks2))
            expect = bl1.collision === nothing ? nothing :
                Octopus._resolve_solver_type(Octopus._collision_solver(t_eq, bl1.collision, bl2.collision),
                                             b1, b2, "test")
            @test solvers[k] === expect
            expect === nothing || @test Octopus._solver_type_source(solvers[k]) === :derived
        end
        @test any(s -> s !== nothing, solvers)   # anti-vacuity: an IP resolved
    end
end
@testset "The standalone theory script's constants match the framework's" begin
    # 2026-08-05_b audit, U22-15. validation/coherent_mode_vlasov_theory.jl is
    # deliberately standalone -- LinearAlgebra and FFTW only, no Octopus import
    # -- so it hand-copies RE, the electron mass and the proton mass. They had
    # drifted to older CODATA values (2.8179403262e-15, 0.51099906e6,
    # 938.27231e6) while the framework moved on, so that script and
    # coherent_mode_eic_comparison.jl described the same EIC case with different
    # physical constants. The differences are ~1e-9 relative and changed no
    # reported digit, which is precisely why nobody noticed.
    script = read(joinpath(pkgdir(Octopus), "validation",
                           "coherent_mode_vlasov_theory.jl"), String)
    function literal(name)
        m = match(Regex("const " * name * " = ([0-9.e+-]+)"), script)
        m === nothing && return nothing
        parse(Float64, m.captures[1])
    end
    @test literal("RE_M") == Octopus.RE
    @test literal("EMASS") == Octopus.EMASS_EV
    @test literal("PMASS") == Octopus.PMASS_EV

    # Fix batch 4 (2026-10-22, F-243/U54-7): the Hann-window plus parabolic-
    # interpolation tune estimator had six hand copies across validation/.
    # Four scripts now call `Octopus._coherent_fractional_tune`; this script
    # and the BeamBeam3D post-processor load no package and keep a copy each,
    # held here to the framework's function by EVALUATION: the copy's text is
    # cut from the script, evaluated in a sandbox (FFTW from the package;
    # `mean(x) = sum(x)/length(x)`, which is Statistics' definition for a
    # vector -- that stdlib is not loadable under Pkg.test), and compared on
    # three two-tone signals. Same algorithm in the same arithmetic: equality
    # to round-off, stated as a relative bound. The regrowth tripwire: no
    # other validation script spells the interpolation `0.5 * (y1 - y3)`.
    estimator_sources = (
        ("coherent_mode_vlasov_theory.jl", r"^    tune\(sig\) = begin\n.*?^    end$"ms, :tune),
        ("coherent_beam_beam_modes_beambeam3d.jl",
         r"^function fractional_tune\(signal::AbstractVector\{<:Real\}\)\n.*?^end$"ms, :fractional_tune),
    )
    rng_est = Random.MersenneTwister(20261022)
    signals = [[cos(2pi * q1 * t + 0.3) + r * cos(2pi * q2 * t + 1.1) + 0.05 * randn(rng_est) for t in 1:4096]
               for (q1, q2, r) in ((0.31, 0.316, 0.5), (0.33, 0.337, 0.9), (0.305, 0.312, 0.2))]
    for (file, pattern, fname) in estimator_sources
        text = read(joinpath(pkgdir(Octopus), "validation", file), String)
        m = match(pattern, text)
        @testset let standalone_script = file
            @test m !== nothing
            if m !== nothing
                sandbox = Module(Symbol("EstimatorProbe_", replace(file, "." => "_")))
                Core.eval(sandbox, :(const FFTW = $(Octopus.FFTW)))
                Core.eval(sandbox, :(mean(x) = sum(x) / length(x)))
                Core.eval(sandbox, Meta.parseall(m.match))
                f = Base.invokelatest(getfield, sandbox, fname)   # a binding newer than this world (Julia 1.12)
                worst = maximum(abs(Base.invokelatest(f, sig) - Octopus._coherent_fractional_tune(sig)) /
                                abs(Octopus._coherent_fractional_tune(sig)) for sig in signals)
                @testset let worst_relative = worst
                    @test worst <= 1.0e-14
                end
            end
        end
    end
    spelling = r"0\.5\s*\*\s*\(y1\s*-\s*y3\)"
    strip_est(text) = replace(replace(text, r"#=.*?=#"s => " "), r"#[^\n]*" => "")
    carriers = [f for f in readdir(joinpath(pkgdir(Octopus), "validation")) if endswith(f, ".jl") &&
                occursin(spelling, strip_est(read(joinpath(pkgdir(Octopus), "validation", f), String)))]
    @test sort(carriers) == ["coherent_beam_beam_modes_beambeam3d.jl", "coherent_mode_vlasov_theory.jl"]
end
@testset "The reduced record is read through its accessors, not slot literals (F-43)" begin
    # 2026-10-18 audit F-43 (U9-3): `_sliced_owner_grids!` in gaussian_pic.jl
    # read the coordinator's reduced record through bare literals (`red[61]`,
    # `red[o + 9]`, `red[o + 21]`..`red[o + 24]`, `o = d == 1 ? 0 : 30`) copied
    # from pic_cpu_sliced.jl, with nothing tying the copy to the layout's
    # owner: a moved verdict slot would read zero and let a non-finite pair
    # proceed; a moved origin block would anchor the moments on the wrong
    # point, silently, inside the residual grid. The layout is owned by
    # `_pic_sliced_reduce` and read through named accessors now; the source
    # half forbids the literals outside the owner file, the round trip pins
    # what the accessors mean against a record built from a known part.
    for file in ("gaussian_pic.jl", "spectral_sliced.jl")
        lines = readlines(joinpath(pkgdir(Octopus), "src", "tasks", "strongstrong", file))
        hits = ["$(file):$(i)" for (i, l) in enumerate(lines)
                if !startswith(lstrip(l), "#") && occursin(r"red\[(61|o \+ 9|o \+ 2[1-4])\]", l)]
        @testset let file = file, slot_literals = hits
            @test isempty(hits)
        end
    end
    T = Float64
    solver = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(16, 16),
                              green_cache=true, slicing=LongitudinalSlicing(nslices=3, method=:equal_area))
    s(scale, phase, n) = [scale * sin(0.7 * i + phase) for i in 1:n]
    part1 = (x=s(1.0e-4, 0.0, 40), px=s(1.0e-5, 0.3, 40), y=s(1.0e-4, 0.9, 40), py=s(1.0e-5, 1.2, 40),
             z=s(1.0e-3, 2.0, 40), pz=s(1.0e-4, 2.5, 40))
    part2 = (x=s(1.0e-4, 0.4, 24), px=s(1.0e-5, 0.7, 24), y=s(1.0e-4, 1.3, 24), py=s(1.0e-5, 1.6, 24),
             z=s(1.0e-3, 2.4, 24), pz=s(1.0e-4, 2.9, 24))
    param1 = (weight=T(0.5), lb=T(-1.0e-2), center=T(0.0), rb=T(1.0e-2))
    param2 = (weight=T(0.5), lb=T(1.0e-2), center=T(2.0e-2), rb=T(3.0e-2))
    record(part, own, other) =
        Octopus._pic_sliced_record(zeros(T, Octopus._sliced_record_len(solver)), solver, part, own, other, nothing)
    reduce(r1, r2) =
        Octopus._pic_sliced_reduce(zeros(T, Octopus._sliced_reduced_len(solver)), solver, [r1], [r2])
    red = reduce(record(part1, param1, param2), record(part2, param2, param1))
    # Direction 1: group 1 is the source; direction 2: group 2 is. PIC's
    # record carries 2 * nsource (both drifted planes), and the origin is the
    # source group's first member.
    @test Octopus._pic_sliced_reduced_source_count(red, 1) == 2 * 40
    @test Octopus._pic_sliced_reduced_source_count(red, 2) == 2 * 24
    @test Octopus._pic_sliced_reduced_source_origin(red, 1) == (part1.x[1], part1.px[1], part1.y[1], part1.py[1])
    @test Octopus._pic_sliced_reduced_source_origin(red, 2) == (part2.x[1], part2.px[1], part2.y[1], part2.py[1])
    @test Octopus._pic_sliced_reduced_bad(red) == false
    @test Octopus._pic_sliced_direction_offset(1) == 0 && Octopus._pic_sliced_direction_offset(2) == 30
    bad_part = (x=[T(NaN), 1.0e-4], px=zeros(T, 2), y=zeros(T, 2), py=zeros(T, 2), z=zeros(T, 2), pz=zeros(T, 2))
    redb = reduce(record(part1, param1, param2), record(bad_part, param2, param1))
    @test Octopus._pic_sliced_reduced_bad(redb) == true
    @test Octopus._pic_sliced_pair_bad(solver, T, redb, param1, param2)
    # The owner file's own readers go through the same accessors, so the
    # extents agree with the round trip on the count.
    ext = Octopus._pic_sliced_extents(solver, T, red, 1, param1, param2)
    @test ext !== nothing && all(isfinite, ext)
end
@testset "The hybrid's inert PIC options are one table its refusals and its report both read (F-44)" begin
    # 2026-10-18 audit F-44 (U9-4): `_GPIC_INERT_PIC_OPTIONS` -- the seven PIC
    # options `configuration_report` marks `:inactive_dependency` for
    # `GaussianPICPoissonSolver` -- was a hand copy of two rejection sites
    # (`_require_linear_slice_interpolation`, the CUDA entry loop) with no
    # tripwire and no test: a rejection added at either site re-opened U10-1
    # silently, a rejection removed left the report calling a live option
    # inactive. One table now, `_GPIC_INERT_PIC_RULES` (option => the one
    # value the hybrid runs, where it is refused, and why); the refusals
    # iterate it, the report derives its inert set from it, and the table is
    # held here against the embedded PIC schema and against what `collide!`
    # refuses at its boundary.
    rules = Octopus._GPIC_INERT_PIC_RULES
    inert = Octopus._GPIC_INERT_PIC_OPTIONS
    @test Tuple(keys(rules)) == inert
    pic_schema = solver_option_schema(PICPoissonSolver)
    @test all(haskey(pic_schema, name) for name in inert)       # every rule names a PIC option
    for (name, rule) in pairs(rules)
        @test rule.backend in (:any, :cuda)
        @test rule.required === nothing || rule.required == pic_schema[name].default   # the hybrid runs PIC's default only
        @test !isempty(rule.reason)
    end
    # The report: every inert option is `:inactive_dependency` with the shared
    # reason prefix, at the default and at a non-default value, and nothing
    # else of PIC's is downgraded that way.
    # (PIC's own constructor refuses `grid_extent = :sigma` under
    # `interaction_grid = :node`, so the non-default values are spread over
    # constructions PIC accepts.)
    for g in (GaussianPICPoissonSolver(grid=(16, 16)),
              GaussianPICPoissonSolver(grid=(16, 16), grid_extent=:sigma, grid_extent_sigma=3.0,
                                       slice_interpolation=:quadratic),
              GaussianPICPoissonSolver(grid=(16, 16), interaction_grid=:node, cuda_async=false,
                                       cuda_batch_fft=false, cuda_wavefront_fft=false))
        report = configuration_report(g)
        by = Dict(e.name => e for e in report)
        for name in inert
            @test by[name].status === :inactive_dependency
            @test startswith(by[name].reason, "not read by GaussianPICPoissonSolver")
        end
        downgraded = Set(e.name for e in report if startswith(e.reason, "not read by GaussianPICPoissonSolver"))
        @test downgraded == Set(inert)
    end
    # The refusals, at the consumer boundary: each option the table says both
    # backends refuse is refused BY NAME by `collide!` at a non-default value,
    # before any kick lands.
    s(scale, phase, n) = [scale * sin(0.7 * i + phase) for i in 1:n]
    mkb(n) = begin
        rep = Phase6DRep(s(1.0e-4, 0.0, n), s(1.0e-5, 0.3, n), s(1.0e-4, 0.9, n), s(1.0e-5, 1.2, n),
                         s(1.0e-2, 2.0, n), s(1.0e-4, 2.5, n))
        Beam(rep, CPUThreadsBackend; npart=n)   # coordinate-only (API migration stage 4): the solvers give kbb1, kbb2
    end
    slc = LongitudinalSlicing(nslices=2, method=:equal_count)
    gpic(; kw...) = GaussianPICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(16, 16),
                                             green_cache=false, slicing=slc; kw...)
    both = [name for (name, rule) in pairs(rules) if rule.backend === :any && rule.required !== nothing]
    @test Set(both) == Set([:slice_interpolation, :interaction_grid, :grid_extent])
    nondefault = (slice_interpolation=:quadratic, interaction_grid=:node, grid_extent=:sigma)
    for name in both
        b1, b2 = mkb(200), mkb(200)
        before = map(copy, coordinate_arrays(b1.rep))
        err = try
            collide!(gpic(; name => nondefault[name]), b1, b2, CPUThreadsBackend)
            nothing
        catch e
            e
        end
        @test err isa ArgumentError && occursin(string(name), err.msg)
        @test all(a == b for (a, b) in zip(before, coordinate_arrays(b1.rep)))   # refused before any kick
    end
    @test isfinite(collide!(gpic(), mkb(200), mkb(200), CPUThreadsBackend))       # the default runs
    dependent = [name for (name, rule) in pairs(rules) if rule.required === nothing]
    @test dependent == [:grid_extent_sigma]
    cuda_only = [name for (name, rule) in pairs(rules) if rule.backend === :cuda]
    @test Set(cuda_only) == Set([:cuda_async, :cuda_batch_fft, :cuda_wavefront_fft])
    if CUDA_TESTS_ACTIVE
        for name in cuda_only
            b1 = Octopus._strong_strong_contract_beam(mkb(200), Octopus.CUDABackend)
            b2 = Octopus._strong_strong_contract_beam(mkb(200), Octopus.CUDABackend)
            err = try
                collide!(gpic(; name => false), b1, b2, Octopus.CUDABackend)
                nothing
            catch e
                e
            end
            @test err isa ArgumentError && occursin(string(name), err.msg)
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "The sliced pair's non-finite verdict is joint across its two directions" begin
    # 2026-10-18 audit F-11 (U5-1, latent): on the slice-aligned route the
    # coordinator's folded record carries one non-finite flag for the record
    # BOUNDS (red[61]), but each direction's owner then judged its own mesh
    # extents alone, so a pair whose `:sigma` estimator overflowed as a SOURCE
    # (nonzero drift) and not as a FIELD (zero drift) was finite in one
    # direction and `nothing` in the other. The members skip the pair on
    # either flag; the owner of the finite direction did not, and posted
    # receives for partials no member would send -- a deadlock, not the
    # agreed throw. The verdict is now taken from BOTH directions' extents on
    # every owner (`_pic_sliced_pair_bad`), so both owners and every member
    # agree. The fixture is the audit's probe: Float32, `grid_extent=:sigma`,
    # a two-member slice whose |px| ~ 1e22 overflows the shifted second moment
    # at the source drifts and not at the field's; coordinates no physical
    # beam reaches, which is why the row was priced latent.
    T = Float32
    set_global_rng!(seed=4242, method=:philox)
    mk(n, px) = (x=T.(1.0e-5 .* randn(n)), px=T.(px), y=T.(1.0e-5 .* randn(n)),
                 py=T.(1.0e-6 .* randn(n)), z=zeros(T, n), pz=zeros(T, n))
    part1 = mk(50, 1.0e-6 .* randn(50))                 # G1: ordinary
    part2 = mk(2, [1.0e22, -1.0e22])                    # G2: the overflowing pair
    part3 = mk(2, [1.0e-6, -1.0e-6])                    # G2: a finite control
    param1 = (weight=T(0.5), lb=T(-1.0e-2), center=T(0.0), rb=T(1.0e-2))
    param2 = (weight=T(0.5), lb=T(1.0e-2), center=T(2.0e-2), rb=T(3.0e-2))
    slc = LongitudinalSlicing(nslices=3, method=:equal_area)
    pic = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(16, 16),
                           green_cache=true, grid_extent=:sigma, grid_extent_sigma=4.0,
                           slicing=slc)
    # Gaussian-PIC forces `:extrema`, so the `:sigma` split cannot arise there;
    # it shares the verdict through PIC's record, and that is what its arm
    # below exercises (the folded flag and the finite control).
    gpic = GaussianPICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(16, 16),
                                    green_cache=true, slicing=slc)
    record(solver, part, own, other) =
        Octopus._pic_sliced_record(zeros(T, Octopus._sliced_record_len(solver)), solver, part, own, other, nothing)
    reduce(solver, r1, r2) =
        Octopus._pic_sliced_reduce(zeros(T, Octopus._sliced_reduced_len(solver)), solver, [r1], [r2])
    owner(solver, red, d, ws) = begin
        g = zeros(T, Octopus._sliced_grids_len(solver))
        (Octopus._sliced_owner_grids!(g, solver, T, red, d, param1, param2, ws, nothing, (1, 1, d)), g[1])
    end
    # PIC under `:sigma`: the audit's split. The precondition it measured --
    # the folded flag clear, the per-direction extents finite in direction 1
    # and not in direction 2 -- and then the verdict both owners now take.
    red = reduce(pic, record(pic, part1, param1, param2), record(pic, part2, param2, param1))
    @test red[61] == 0
    @test Octopus._pic_sliced_extents(pic, T, red, 1, param1, param2) !== nothing
    @test Octopus._pic_sliced_extents(pic, T, red, 2, param2, param1) === nothing
    @test Octopus._pic_sliced_pair_bad(pic, T, red, param1, param2)
    ws = Octopus._pic_cpu_workspace(T, 16, 16)
    for d in 1:2
        owned, flag = owner(pic, red, d, ws)
        @test owned === nothing                          # was: direction 1 built its grids
        @test flag == 1                                  # the members' skip flag
    end
    # Both solvers: a finite pair builds both owners' grids with the flag
    # clear, and the coordinator's folded flag (a non-finite record bound) is
    # bad on both owners.
    for solver in (pic, gpic)
        base = Octopus._sliced_pic(solver)
        red_ok = reduce(solver, record(solver, part1, param1, param2), record(solver, part3, param2, param1))
        @test !Octopus._pic_sliced_pair_bad(base, T, red_ok, param1, param2)
        for d in 1:2
            owned, flag = owner(solver, red_ok, d, ws)
            @test owned !== nothing && flag == 0
        end
        red_bad = copy(red_ok)
        red_bad[61] = one(T)
        @test Octopus._pic_sliced_pair_bad(base, T, red_bad, param1, param2)
        for d in 1:2
            owned, flag = owner(solver, red_bad, d, ws)
            @test owned === nothing && flag == 1
        end
    end
end
@testset "A finite extent whose Green table its type cannot represent is refused by name" begin
    # Plan step 4 (owner decision 18; fix batch 3 unit E's priced item): the
    # F-11 fixture's `:extrema` extents were FINITE (+-1.5e20 in Float32) but
    # the Float32 Green table they sized came out all-NaN -- separations
    # squared past floatmax(Float32) -- and the slice-aligned owner built it
    # silently (unit E's red log line 153: `ComplexF32[NaN32 ...]`); on CUDA
    # the NaN kicks surfaced one pair later as "non-finite particle
    # coordinate(s) ... in the beam1 particles", blaming the beam. Every
    # route's mesh comes from `_pic_interaction_grids`, which now refuses such
    # an extent by name before any table is built; the slice-aligned verdict
    # takes the same judgement for both directions, so every rank agrees and
    # the agreed throw carries the reason.
    T = Float32
    slc = LongitudinalSlicing(nslices=3, method=:equal_area)
    pic = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(16, 16),
                           green_cache=true, slicing=slc)
    gpic = GaussianPICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(16, 16),
                                    green_cache=true, slicing=slc)
    far = (T(-1.5e20), T(1.5e20), T(-1.0e-5), T(1.0e-5), T(-1.0e-5), T(1.0e-5), T(-1.0e-5), T(1.0e-5))
    # (1) the mesh sizing every route calls: refused by name, for every
    # non-lattice kernel and with or without the Green cache's growth
    for solver in (pic, PICPoissonSolver(grid=(16, 16), green_type=:standard, slicing=slc),
                   PICPoissonSolver(grid=(16, 16), green_cache=false, slicing=slc))
        err = try
            Octopus._pic_interaction_grids(solver, far...)
            nothing
        catch e
            e
        end
        @test err isa ArgumentError
        @test err isa ArgumentError && occursin("cannot be represented in Float32", err.msg) &&
              occursin("x=3.0e20", err.msg) && occursin("Float64", err.msg)
    end
    # The remedy as written: the same extents in Float64 size a mesh whose
    # table is finite, cell for cell, through the builder the routes use.
    far64 = Float64.(far)
    sg, fg = Octopus._pic_interaction_grids(pic, far64...)
    nx, ny = pic.grid
    table = Octopus._pic_green(pic.green_type, fg.x0, fg.y0, sg.x0, sg.y0,
                               sg.width / (nx - 1), sg.height / (ny - 1), nx, ny)
    @test all(isfinite, table)
    # and the predicate agrees with the table it judges: the Float32 table of
    # the Float32 mesh (built through the unchecked sizing) is non-finite
    sg32, fg32 = Octopus._pic_interaction_grids_unchecked(pic, far...)
    @test !Octopus._pic_green_representable(pic, T, sg32, fg32)
    table32 = Octopus._pic_green(pic.green_type, fg32.x0, fg32.y0, sg32.x0, sg32.y0,
                                 sg32.width / (nx - 1), sg32.height / (ny - 1), nx, ny)
    @test !all(isfinite, table32)
    # `:lattice` reads only the aspect ratio: Float32 extents this far out on
    # both axes (a round mesh) are representable there and accepted
    lat = PICPoissonSolver(grid=(16, 16), green_type=:lattice, green_cache=false, slicing=slc)
    farxy = (T(-1.5e20), T(1.5e20), T(-1.5e20), T(1.5e20), T(-1.5e20), T(1.5e20), T(-1.5e20), T(1.5e20))
    @test_throws ArgumentError Octopus._pic_interaction_grids(pic, farxy...)
    sgl, fgl = Octopus._pic_interaction_grids(lat, farxy...)
    @test all(isfinite, Octopus._pic_green(:lattice, fgl.x0, fgl.y0, sgl.x0, sgl.y0,
                                           sgl.width / (nx - 1), sgl.height / (ny - 1), nx, ny))
    # (2) the slice-aligned owners, the F-11 fixture under `:extrema` (PIC's
    # default; Gaussian-PIC forces it): direction 2's extents are finite and
    # its Float32 table is not, so the joint verdict is bad and BOTH owners
    # decline with the members' flag (was: direction 2's owner built an
    # all-NaN table, flag clear)
    set_global_rng!(seed=4242, method=:philox)
    rng = Random.Xoshiro(20261206)
    mk(n, px) = (x=T.(1.0e-5 .* randn(rng, n)), px=T.(px), y=T.(1.0e-5 .* randn(rng, n)),
                 py=T.(1.0e-6 .* randn(rng, n)), z=zeros(T, n), pz=zeros(T, n))
    part1 = mk(50, 1.0e-6 .* randn(rng, 50))
    part2 = mk(2, [1.0e22, -1.0e22])
    param1 = (weight=T(0.5), lb=T(-1.0e-2), center=T(0.0), rb=T(1.0e-2))
    param2 = (weight=T(0.5), lb=T(1.0e-2), center=T(2.0e-2), rb=T(3.0e-2))
    record(solver, part, own, other) =
        Octopus._pic_sliced_record(zeros(T, Octopus._sliced_record_len(solver)), solver, part, own, other, nothing)
    reduce2(solver, r1, r2) =
        Octopus._pic_sliced_reduce(zeros(T, Octopus._sliced_reduced_len(solver)), solver, [r1], [r2])
    ws = Octopus._pic_cpu_workspace(T, 16, 16)
    for solver in (pic, gpic)
        red = reduce2(solver, record(solver, part1, param1, param2), record(solver, part2, param2, param1))
        base = Octopus._sliced_pic(solver)
        @test red[61] == 0                                                   # the folded flag is clear
        ext2 = Octopus._pic_sliced_extents(base, T, red, 2, param2, param1)
        @test ext2 !== nothing && all(isfinite, ext2) && ext2[2] > 1.0f20  # finite, and far
        for d in 1:2
            g = zeros(T, Octopus._sliced_grids_len(solver))
            owned = Octopus._sliced_owner_grids!(g, solver, T, red, d, param1, param2, ws, nothing, (1, 1, d))
            @test owned === nothing                                          # was: direction 2 built a NaN table
            @test g[1] == 1
        end
        notes = String[]
        Base.ScopedValues.with(Octopus._PIC_SLICED_REFUSAL_NOTES => notes) do
            @test Octopus._pic_sliced_pair_bad(base, T, red, param1, param2)
        end
        @test length(notes) == 1 && occursin("direction 2", only(notes)) &&
              occursin("cannot be represented in Float32", only(notes))
    end
    # (2b) Gaussian-PIC's owner widens the source extent by its margin box
    # AFTER the joint verdict, so a slice the verdict passes can size a table
    # its type cannot represent on that owner alone (plan step 4's review, lead
    # R2-1): judged there without a throw, the pair flagged bad in the message
    # every member reads, the reason in the notes the agreed throw carries.
    # (Was: the checked sizing threw on the owner alone, its peers left waiting
    # at P > 1.) The fixture sits at half the representability boundary of an
    # x extent, found through the predicate itself, so the un-margined extents
    # pass and the 5-sigma box of a four-particle slice with one far particle
    # (about 2.4 times the outlier) does not.
    gbase = Octopus._sliced_pic(gpic)
    representable(X) = (gg = Octopus._pic_interaction_grids_unchecked(gbase, T(-X), T(X), far[3:end]...);
                        gg !== nothing && Octopus._pic_green_representable(gbase, T, gg...))
    xlo, xhi = 1.0, 1.0e30
    for _ in 1:200
        xmid = sqrt(xlo * xhi); representable(xmid) ? (xlo = xmid) : (xhi = xmid)
    end
    @test 1.0e17 < xlo < 1.0e20                                         # measured: 4.36e18 in Float32
    margin_part2 = mk(4, zeros(4))
    margin_part2.x .= T.([0.5 * xlo, 0.0, 1.0e-5, -1.0e-5])
    mred = reduce2(gpic, record(gpic, part1, param1, param2), record(gpic, margin_part2, param2, param1))
    mnotes = String[]
    Base.ScopedValues.with(Octopus._PIC_SLICED_REFUSAL_NOTES => mnotes) do
        @test !Octopus._pic_sliced_pair_bad(gbase, T, mred, param1, param2)   # the verdict passes the pair
        g = zeros(T, Octopus._sliced_grids_len(gpic))
        owned = Octopus._sliced_owner_grids!(g, gpic, T, mred, 2, param1, param2, ws, nothing, (1, 1, 2))
        @test owned === nothing && g[1] == 1                             # flagged, not thrown
    end
    @test length(mnotes) == 1 && occursin("margin", only(mnotes)) &&
          occursin("cannot be represented in Float32", only(mnotes))
    # (3) the CUDA routes size their meshes through the same function: the
    # collide refuses by name (was: NaN kicks, then a non-finite-coordinate
    # refusal one pair later naming the beam)
    if CUDA_TESTS_ACTIVE
        set_global_rng!(seed=7, method=:philox)
        for solver in (PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                                        grid=(16, 16), slicing=slc), pic, gpic)
            b1 = Beam(256, Octopus.CPUThreadsBackend, T; rng_id=1, beta=(1.0, 1.0, 1.0),
                      emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
            b2 = Beam(192, Octopus.CPUThreadsBackend, T; rng_id=2, beta=(1.0, 1.0, 1.0),
                      emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
            b2.rep.x[1] = T(1.5e20); b2.rep.x[2] = T(-1.5e20)
            g1 = Octopus._strong_strong_contract_beam(b1, Octopus.CUDABackend)
            g2 = Octopus._strong_strong_contract_beam(b2, Octopus.CUDABackend)
            err = try
                collide!(solver, g1, g2, Octopus.CUDABackend)
                nothing
            catch e
                e
            end
            @test err isa ArgumentError && occursin("cannot be represented in Float32", err.msg)
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "A :lattice mesh whose aspect ratio its table cannot be built for is refused by name (plan step 5b)" begin
    # Plan step 4's candidate A2-3: `green_type = :lattice` sizes its periodic
    # box as `round(Int, 8 * max(rho, 1/rho))` before clamping it to the cap,
    # so an absurd cell aspect ratio (x span 3e20, y span 2e-5: rho ~ 1.5e25)
    # threw an unlocated `InexactError: Int64(7.57e24)` from inside the table
    # build, on every route and in either precision (measured, probe
    # e3_lattice.jl). `_pic_green_representable` now judges the ratio the table
    # is keyed by (`_pic_lattice_rho_supported`), so `_pic_interaction_grids`
    # refuses it by name before any table, deposit or kick is built.
    slc = LongitudinalSlicing(nslices=3, method=:equal_area)
    unwrap(e) = e isa CompositeException ? unwrap(first(e.exceptions)) :
                e isa TaskFailedException ? unwrap(e.task.exception) : e
    for T in (Float64, Float32)
        lat = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(16, 16),
                               green_type=:lattice, green_cache=false, slicing=slc)
        far = (T(-1.5e20), T(1.5e20), T(-1.0e-5), T(1.0e-5), T(-1.5e20), T(1.5e20), T(-1.0e-5), T(1.0e-5))
        err = try
            Octopus._pic_interaction_grids(lat, far...)
            nothing
        catch e
            e
        end
        @testset let T = T
            @test err isa ArgumentError
            @test err isa ArgumentError && occursin("aspect ratio", err.msg) &&
                  occursin("lattice", err.msg) && occursin("green_type = :integrated", err.msg)
        end
        # the collide, in process and on the one-rank slice-aligned route: the
        # named refusal, not the InexactError from inside the build
        for policy in (CPUThreadsExecutionPolicy(threads=1), MultiProcessExecutionPolicy(threads=1))
            set_global_rng!(seed=7, method=:philox)
            b1 = Beam(256, CPUThreadsBackend, T; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
            b2 = Beam(192, CPUThreadsBackend, T; rng_id=2, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
            b2.rep.x[1] = T(1.5e20); b2.rep.x[2] = T(-1.5e20)
            ip = StrongStrongCollision(:ip; poisson_solver=lat)
            thrown = try
                execute!(StrongStrongTask((ip,), (ip,); policy=policy), b1, b2; turns=1)
                nothing
            catch e
                unwrap(e)
            end
            @testset let T = T, policy = nameof(typeof(policy))
                @test thrown isa ArgumentError && occursin("aspect ratio", sprint(showerror, thrown))
            end
        end
    end
    # The remedy as written: the same beams under green_type = :integrated, in
    # Float64 (the integrated table of a 3e20 m span needs it), run and stay finite.
    set_global_rng!(seed=7, method=:philox)
    b1 = Beam(256, CPUThreadsBackend, Float64; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
    b2 = Beam(192, CPUThreadsBackend, Float64; rng_id=2, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
    b2.rep.x[1] = 1.5e20; b2.rep.x[2] = -1.5e20
    integrated = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(16, 16),
                                  green_cache=false, slicing=slc)
    ip = StrongStrongCollision(:ip; poisson_solver=integrated)
    execute!(StrongStrongTask((ip,), (ip,); policy=CPUThreadsExecutionPolicy(threads=1)), b1, b2; turns=1)
    @test all(isfinite, b1.rep.x) && all(isfinite, b1.rep.px)
    # The boundary is the table's own: what was built before is still built (the
    # measured range ends at aspect 25, the capped box serves beyond it with a
    # warning, the owner's answer 4), and the
    # inputs the old `isfinite(rho) && rho > 0` refused are still refused.
    @test all(Octopus._pic_lattice_rho_supported, (1.0, 11.0, 25.0, 1.0e3, 1.0e17, 1.0e-17))
    @test !any(Octopus._pic_lattice_rho_supported, (1.0e19, 1.0e-19, 1.5e25, Inf, NaN, 0.0, -1.0))
    nx, ny = 16, 16
    for rho in (1.0e17, 1.0e-17)
        @test all(isfinite, Octopus._pic_lattice_green_table(nx, ny, Octopus._pic_lattice_rho_of_key(
            Octopus._pic_lattice_rho_key(rho))))
    end
end
@testset "A :lattice table beyond the measured cell aspect ratio warns by name once, is silent at 25, and the construction bound still refuses (the owner's answer 4)" begin
    # The owner's answer 4 of 2026-12-07 (plan step 5b's question 4): the `:lattice` kernel is measured through a
    # cell aspect ratio of 25 and refused only where its periodic box can no longer be sized (about 1.15e18).
    # Kept, and a table built beyond 25 now warns by name, once per process (`_pic_lattice_warn_aspect`, called
    # where every route, CPU and CUDA, fetches its table; one aspect function `_pic_lattice_aspect` for the bound,
    # the warning and the refusal's message). Counted through the test logger, which honours `maxlog`.
    O = Octopus
    id = :octopus_pic_lattice_aspect_beyond_measured
    warned(f) = count(r -> r.id === id, first(Test.collect_test_logs(f; min_level=Logging.Warn)))
    record(f) = only([r for r in first(Test.collect_test_logs(f; min_level=Logging.Warn)) if r.id === id])
    # At the consumer boundary: a collide whose mesh cells are about 30:1 (a beam 30 times wider than tall on a
    # 16 x 16 grid) warns once over two turns; about 10:1 is silent; and both remedies as written are silent.
    slc = LongitudinalSlicing(nslices=3, method=:equal_area)
    function collide_logs(ratio; kw...)
        set_global_rng!(seed=7, method=:philox)
        b1 = Beam(256, CPUThreadsBackend, Float64; rng_id=1, beta=(1.0, 1.0, 1.0),
                  emit=(1.0e-9 * ratio^2, 1.0e-9, 1.0e-6), npart=1.0e11)
        b2 = Beam(192, CPUThreadsBackend, Float64; rng_id=2, beta=(1.0, 1.0, 1.0),
                  emit=(1.0e-9 * ratio^2, 1.0e-9, 1.0e-6), npart=1.0e11)
        solver = PICPoissonSolver(; kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(16, 16),
                                  green_type=:lattice, green_cache=false, slicing=slc, kw...)
        ip = StrongStrongCollision(:ip; poisson_solver=solver)
        n = warned(() -> execute!(StrongStrongTask((ip,), (ip,); policy=CPUThreadsExecutionPolicy(threads=1)),
                                  b1, b2; turns=2))
        (n, all(isfinite, b1.rep.px) && all(isfinite, b2.rep.px))
    end
    old_seed, old_method = global_rng_seed(), global_rng_method()
    try
        @test collide_logs(30.0) == (1, true)
        @test collide_logs(10.0) == (0, true)
        @test collide_logs(30.0; green_type=:integrated) == (0, true)
        @test collide_logs(30.0; grid=(64, 16)) == (0, true)
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
    # The mechanism at its edges.
    @test O._PIC_LATTICE_MEASURED_ASPECT == 25
    @test O._pic_lattice_aspect(4.0) == O._pic_lattice_aspect(0.25) == 4.0
    # the mechanism at its edge: silent at 25 either way, once at 26 however often it is asked
    @test warned(() -> (O._pic_lattice_warn_aspect(25.0); O._pic_lattice_warn_aspect(1 / 25))) == 0
    @test warned(() -> (O._pic_lattice_warn_aspect(26.0); O._pic_lattice_warn_aspect(26.0);
                        O._pic_lattice_warn_aspect(1 / 30))) == 1
    r = record(() -> O._pic_lattice_warn_aspect(26.0))
    msg = string(r.message)
    @test r.level == Logging.Warn && r.kwargs[:aspect] == 26.0 && r.kwargs[:measured_aspect] == 25
    @test occursin("green_type = :lattice", msg) && occursin("= 26.0", msg) && occursin("aspect 25", msg) &&
          occursin("pic_free_space_kernels.md Section 3.4", msg) && occursin("green_type = :integrated", msg) &&
          occursin("grid = (nx, ny)", msg)
    # One fixed id for every aspect, once per process, said where it is read (plan step 6, review lead R2-5:
    # the docstring called the id content-keyed and named no rank); under MPI once per run from rank 0 (plan
    # step 7, the owner's answer 4d: until then once per rank; the MPI seam child's `MPI-PICASPECT` arm counts
    # the lines per rank, test/suite/mpi.jl).
    @test r.id === id && occursin("once per process, for the first such table (under MPI once per run, " *
                                  "from rank 0", msg) && !occursin("once per rank", msg)
    doc = string(@doc O._pic_lattice_warn_aspect)
    @test occursin(":octopus_pic_lattice_aspect_beyond_measured", doc) && occursin("not keyed by the aspect", doc) &&
          occursin("Rank 0 only under MPI", doc) && !occursin("each rank that builds", doc) &&
          !occursin("content-keyed `_id`", doc)
    # Outside a multi-process run nothing is pending and the collide's report is a no-op (no collective, no line).
    @test O._PIC_LATTICE_ASPECT_PENDING[] == 0.0
    @test warned(() -> O._pic_report_lattice_aspect(PICPoissonSolver(; kbb1=1.0e-6, kbb2=1.0e-6,
                                                                       luminosity_scale=1.0, grid=(16, 16),
                                                                       green_type=:lattice))) == 0
    # the table fetch, the one place every route builds from, warns; the build helper itself is not a route
    @test warned(() -> O._pic_lattice_green_cached(16, 16, 26.0)) == 1
    @test warned(() -> O._pic_lattice_green_cached(16, 16, 25.0)) == 0
    # the construction bound as before: built (with the warning) below it, refused by name beyond it
    @test O._pic_lattice_rho_supported(1.0e17) && !O._pic_lattice_rho_supported(1.0e19)
end
@testset "Gaussian-PIC profile buffers fit every legal grid" begin
    # 2026-10-18 audit F-41 (U9-1): `_gpic_profile_buffers` carved its three
    # length-ny profile vectors as `view(green, 1:ny, k)` -- along the FIRST
    # dimension of the 2nx x 2ny scratch, whose extent is 2nx -- so any legal
    # grid with ny > 2nx threw BoundsError on the multi-process route (measured:
    # (8, 32) and (5, 11) throw, (16, 16), (32, 8), (5, 10) run). The six
    # vectors are now carved as disjoint linear ranges of the scratch, which
    # always holds them: 3nx + 3ny <= 4 nx ny for every grid the constructor
    # accepts (nx, ny >= 5).
    for (nx, ny) in ((16, 16), (32, 8), (8, 32), (5, 11), (5, 10), (5, 5), (64, 5))
        ws = Octopus._pic_cpu_workspace(Float64, nx, ny)
        bufs = Octopus._gpic_profile_buffers(ws, nx, ny, Float64)          # was BoundsError for ny > 2nx
        @test map(length, bufs) == (nx, nx, nx, ny, ny, ny)
        # Disjoint storage: each buffer keeps its own fill.
        for (k, b) in enumerate(bufs)
            fill!(b, Float64(k))
        end
        @test all(all(==(Float64(k)), b) for (k, b) in enumerate(bufs))
        @test 3nx + 3ny <= length(ws.green)
    end
end
@testset "The CUDA spectral workspace gives the same mesh-width advisory as the CPU one (F-34)" begin
    # 2026-10-18 audit F-34 (U7-3): `_spectral_note_grid_size` ran from the CPU
    # workspace constructor only, with `CPUThreadsBackend` hard-coded into its
    # receipt; `_SpectralCudaWS` built cuFFT plans of the same logical size
    # `2(N + 1)` with no note and no receipt, and cuFFT pays the same
    # non-smooth-size tax (measured 2026-10-18 on an RTX 4500 Ada: a whole
    # `_cuda_spectral_field!` solve 529 us at (256,256) against 197 us at
    # (255,255), the dim-1 rfft 78.0 against 19.0 us). The advisory takes its
    # backend from the constructor that calls it, so the receipt names the
    # library that will pay.
    note(f) = begin
        audit = ExecutionAudit()
        logs, _ = Test.collect_test_logs() do
            with_execution_audit(audit) do
                f()
            end
        end
        rs = [r for r in execution_receipts(audit) if r.consumer === :spectral_grid_transform]
        (rs, count(l -> occursin("makes the DST slow", string(l.message)), logs))
    end
    cpu, ncpu = note(() -> Octopus._spectral_note_grid_size(64, 64))
    @test length(cpu) == 2 && all(r -> r.backend === CPUThreadsBackend, cpu) && ncpu == 2
    declared, ndeclared = note(() -> Octopus._spectral_note_grid_size(64, 64, Octopus.CUDABackend))
    @test length(declared) == 2 && all(r -> r.backend === Octopus.CUDABackend, declared) && ndeclared == 2
    # One shape across the backends: the same keys and the same numbers; the
    # message names the library.
    @test all(keys(a.values) == keys(b.values) && a.values == b.values for (a, b) in zip(cpu, declared))
    _, lcpu = Test.collect_test_logs(() -> Octopus._spectral_note_grid_size(64, 64)), nothing
    msgs(backend) = [string(l.message) for l in Test.collect_test_logs(() -> Octopus._spectral_note_grid_size(64, 64, backend))[1]]
    @test all(occursin("FFTW", m) && !occursin("cuFFT", m) for m in msgs(CPUThreadsBackend))
    @test all(occursin("cuFFT", m) && !occursin("FFTW", m) for m in msgs(Octopus.CUDABackend))
    if CUDA_TESTS_ACTIVE
        # The CUDA constructor itself, at a width whose logical size 130 =
        # 2*5*13 is not smooth: two receipts (x and y), backend CUDA, suggesting 63.
        rs, nwarn = note(() -> Octopus._SpectralCudaWS(Float64, 64, 64))
        @test length(rs) == 2
        @test all(r -> r.backend === Octopus.CUDABackend, rs)
        @test all(r -> r.values.suggested == 63 && r.values.largest_prime == 13 && r.values.smooth === false, rs)
        @test [r.values.axis for r in rs] == [:x, :y]
        @test nwarn == 2
        # A smooth width says nothing on CUDA either.
        rs_ok, nwarn_ok = note(() -> Octopus._SpectralCudaWS(Float64, 63, 63))
        @test isempty(rs_ok) && nwarn_ok == 0
    else
        @test_skip "CUDA device not available"
    end
end
@testset "The spectral mesh width says when it makes the DST slow" begin
    # A DST-I over N interior points has LOGICAL size 2(N+1), and FFTW is fast
    # only when that is smooth. Measured on one thread, RODFT00 on an N x N
    # array: N=63 (logical 128) 39.2us against N=64 (logical 130) 67.5us;
    # N=127 (256) 166.7us against N=128 (258) 663.2us; N=255 (512) 634.0us
    # against N=256 (514 = 2*257) 5602.7us. The solve is most of a 6D spectral
    # collide, so at 256 that is an 8.8x tax on the dominant term -- and
    # `2(2^k+1)` is twice a Fermat-ish number, so every power-of-two mesh is one
    # of the slow ones. Nothing about the option says so, hence the note.
    @test Octopus._spectral_max_prime(2 * (63 + 1)) == 2
    @test Octopus._spectral_max_prime(2 * (64 + 1)) == 13
    @test Octopus._spectral_max_prime(2 * (256 + 1)) == 257
    # The suggestion is the nearby width whose logical size IS smooth, and the
    # criterion is the largest prime factor rather than the power of two: 48
    # (logical 98 = 2*7^2) is smooth and 47 (96) is too, but 48 is not warned.
    @test Octopus._spectral_smooth_grid(64) == 63
    @test Octopus._spectral_smooth_grid(128) == 127
    @test Octopus._spectral_smooth_grid(256) == 255
    note(nx, ny) = begin
        audit = ExecutionAudit()
        with_logger(NullLogger()) do
            with_execution_audit(audit) do
                Octopus._spectral_note_grid_size(nx, ny)
            end
        end
        [r.values for r in execution_receipts(audit)
         if r.consumer === :spectral_grid_transform]
    end
    # A bad width is RECORDED, not only warned: a test asserts on what the run
    # said rather than on a log line.
    bad = note(128, 128)
    @test length(bad) == 2
    @test all(v -> v.smooth === false, bad)
    @test all(v -> v.largest_prime == 43, bad)
    @test all(v -> v.suggested == 127, bad)
    @test [v.axis for v in bad] == [:x, :y]
    # A smooth width says nothing, and neither does a width small enough that
    # the absolute cost would make the note noise (the suite's own 16 x 16).
    @test isempty(note(127, 127))
    @test isempty(note(16, 16))
    @test isempty(note(48, 48))
    # One axis bad, one good.
    one = note(127, 128)
    @test length(one) == 1 && one[1].axis === :y && one[1].points == 128
end
@testset "Strong-strong slicing reduces the whole beam" begin
    # Multi-process step 4a. At one rank every reduction below is what it was;
    # the divided halves are measured under a launcher. What is checkable here
    # is that the boundaries come from the beam's own distribution and that
    # the method needing a global ORDER is the one singled out.
    n = 4000
    rep = Phase6DRep([1.0e-4 * sin(0.7i) for i in 1:n], [0.0 for _ in 1:n],
                     [1.0e-4 * cos(0.7i) for i in 1:n], [0.0 for _ in 1:n],
                     [1.0e-3 * sin(0.3i) for i in 1:n], [0.0 for _ in 1:n])
    stats = Octopus._live_z_stats(rep.z, nothing)
    @test stats.n_live == n
    @test stats.zmin < stats.mean < stats.zmax
    # Equal-area boundaries are cut from a histogram of the beam, which is the
    # reduction that has to span the ranks; the weights it produces are the
    # evidence it saw the whole distribution.
    slices = longitudinal_slices(rep, LongitudinalSlicing(nslices=5, method=:equal_area))
    @test length(slices.weight) == 5
    @test sum(slices.weight) ≈ 1.0
    @test all(w -> 0.15 < w < 0.25, slices.weight)   # genuinely equal-area
    @test issorted(slices.boundary)

    # The slice moments shift by the slice's first member; at one rank that is
    # the member it has always been.
    moments = Octopus._slice_transverse_moments(rep, slices.indices[1], false, 1.0e-9,
                                                Val(false))
    @test isfinite(moments.mx) && moments.sx > 0
    @test Octopus._mp_global_count(7) == 7
    @test Octopus._mp_global_sum(2.5) == 2.5

    # A slice large enough to take the CHUNKED branch of the moment
    # reduction. The divided form of this crashed: the loops were bounded by
    # the slice's global member count while indexing a list holding only one
    # rank's members, and with `@inbounds` that is a segmentation fault. One
    # rank cannot reproduce it -- the two counts are equal here -- but it can
    # pin that the branch is entered and agrees with the serial one, which is
    # the property the divided form has to preserve.
    big = 12_000
    wide = Phase6DRep([1.0e-4 * sin(0.11i) for i in 1:big], [1.0e-5 * cos(0.13i) for i in 1:big],
                      [1.0e-4 * cos(0.17i) for i in 1:big], [1.0e-5 * sin(0.19i) for i in 1:big],
                      [1.0e-3 * sin(0.23i) for i in 1:big], [0.0 for _ in 1:big])
    all_members = collect(1:big)
    @test big >= Octopus._STRONG_STRONG_PARALLEL_MOMENT_MIN   # the branch is real
    chunked = Octopus._slice_transverse_moments(wide, all_members, false, 1.0e-12, Val(false))
    few = collect(1:(Octopus._STRONG_STRONG_PARALLEL_MOMENT_MIN - 1))
    serial = Octopus._slice_transverse_moments(wide, few, false, 1.0e-12, Val(false))
    @test isfinite(chunked.mx) && chunked.sx > 0
    @test isfinite(serial.mx) && serial.sx > 0
    # The CHUNKED branch over all the members against an independent serial
    # fold of the SAME members: the branch is chosen inside
    # `_slice_moment_local_sums!` from the member count, so the public call
    # cannot run both branches on one list, and the reference below is the
    # shifted two-pass algebra written out with the shift the production fold
    # uses (the first member). The line this replaces compared the serial call
    # with a repeat of itself (2026-10-18 audit F-217/U35-1). Measured by the
    # audit's probe: the widths agree to 1.9e-16 (sx) and 7.7e-16 (sy)
    # relative, the means to 2.4e-20 absolute on means of 1e-8 (a cancelled
    # quantity); pinned at 1e-13 relative on the widths and 1e-13 of the width
    # on the means -- two orders above the measurement, nine below the width.
    let x0 = wide.x[1], y0 = wide.y[1], sdx = 0.0, sdy = 0.0, sdx2 = 0.0, sdy2 = 0.0
        for i in all_members
            dx = wide.x[i] - x0; dy = wide.y[i] - y0
            sdx += dx; sdy += dy; sdx2 += dx * dx; sdy2 += dy * dy
        end
        invn = 1.0 / big
        ref_mx = x0 + sdx * invn; ref_my = y0 + sdy * invn
        ref_sx = sqrt(fma(-(sdx * invn), sdx * invn, sdx2 * invn))
        ref_sy = sqrt(fma(-(sdy * invn), sdy * invn, sdy2 * invn))
        @testset let rel_sx = abs(chunked.sx - ref_sx) / ref_sx, rel_sy = abs(chunked.sy - ref_sy) / ref_sy,
                     mx_gap = abs(chunked.mx - ref_mx) / ref_sx, my_gap = abs(chunked.my - ref_my) / ref_sy
            @test rel_sx <= 1.0e-13 && rel_sy <= 1.0e-13
            @test mx_gap <= 1.0e-13 && my_gap <= 1.0e-13
        end
    end

    # `_run_logical_workers` runs its grid inline when the pool holds one
    # thread, because spawning a task per chunk buys nothing there. The
    # property that makes it safe is that the workers write disjoint slots in
    # worker order, so inline and spawned produce the same array; assert that
    # directly, since the suite's own pool decides which branch runs here.
    seen = zeros(Int, 16)
    Octopus._run_logical_workers(16) do w, n
        seen[w] = w * 10 + n
    end
    @test seen == [w * 10 + 16 for w in 1:16]
    # And the one-worker case is the grid of one, not a special answer.
    solo = Int[]
    Octopus._run_logical_workers(1) do w, n
        push!(solo, w + n)
    end
    @test solo == [2]
    # NOTE the grid above ran on THIS process's pool, which the suite runs at
    # four threads, so it took the SPAWNING branch. The pool-of-one inline
    # branch is a different one, covered by the subprocess below.
end
@testset "Slice moments are a function of the beam, not of the launch geometry" begin
    # 2026-08-05_b audit, U3-1. `_cuda_gaussian_moment_launch` derived threads
    # and blocks from the active policy, so the PARTITION of a slice's particles
    # across threads and blocks -- which is the summation order of every moment
    # sum -- was a function of the launch geometry rather than of the beam.
    # Measured against threads=256 on identical data: threads=64 moved covxpx by
    # 44 ulps and mpy by 192; blocks=1024 moved covxpx by 5502 ulps.
    #
    # The CPU twin was deliberately rewritten to guarantee exactly this
    # invariant (U5-2, "the chunk-ordered fold must not depend on the worker
    # count"); the CUDA side never had it and nothing tested for it.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        n = 200_003                      # deliberately not a multiple of any tile
        z = [1.0e-2 * sin(0.013 * i) for i in 1:n]
        rep = Phase6DRep(
            Octopus.CUDA.CuArray([1.0e-4 * sin(0.017 * i) for i in 1:n]),
            Octopus.CUDA.CuArray([2.0e-5 * cos(0.011 * i + 0.3) for i in 1:n]),
            Octopus.CUDA.CuArray([8.0e-5 * sin(0.019 * i + 0.7) for i in 1:n]),
            Octopus.CUDA.CuArray([1.5e-5 * cos(0.023 * i + 1.1) for i in 1:n]),
            Octopus.CUDA.CuArray(z),
            Octopus.CUDA.CuArray([5.0e-4 * sin(0.029 * i + 1.7) for i in 1:n]))
        idx = Octopus.CUDA.CuArray(collect(1:n))
        nstats = Octopus._cuda_gaussian_moment_nstats(Val(false))
        partials = Octopus.CUDA.CuArray{Float64}(undef, nstats, 256, 1)
        moments_under(threads, blocks) = Octopus._with_resolved_policy(
            Octopus.ResolvedCUDAExecutionPolicy(0, threads, blocks)) do
            Octopus._cuda_slice_transverse_moments(rep, idx, partials,
                                                   false, 0.0, Val(false))
        end
        reference = moments_under(256, 256)
        fields = propertynames(reference)
        for (threads, blocks) in ((64, 256), (128, 256), (256, 512), (256, 1024))
            m = moments_under(threads, blocks)
            # BITWISE. An invariant stated as a tolerance is a different, weaker
            # claim, and the whole point is that the geometry must not enter.
            @test all(getproperty(m, f) === getproperty(reference, f) ||
                      isequal(getproperty(m, f), getproperty(reference, f))
                      for f in fields)
        end
        # The geometry really was varied: if the helper ignored its argument the
        # loop above would compare the reference against itself four times.
        @test Octopus._cuda_gaussian_moment_launch(n).threads == 256
        @test Octopus._cuda_gaussian_moment_launch(n).blocks ==
              max(min(cld(n, 256), 256), 1)
    else
        @test_skip "CUDA device required: this is a launch-geometry invariant"
    end
end
@testset "Equal-count slicing permits empty slices" begin
    rep = Phase6DRep([0.0], [0.0], [0.0], [0.0], [0.0], [0.0])
    slices = longitudinal_slices(rep, LongitudinalSlicing(nslices=3, method=:equal_count))
    @test length(slices.center) == 3
    @test sum(length, slices.indices) == 1
    @test issorted(slices.boundary)
    @test all(isfinite, slices.boundary)
end
function test_beam(rep)
    # Coordinate-only (API migration stage 4): every solver its users build gives
    # kbb1 and kbb2; the population is the macroparticle count, given.
    return Beam(rep, CPUThreadsBackend; npart=length(rep))
end
@testset "StrongStrongTask chunking preserves stochastic physics" begin
    n = 128
    phase = range(0.0, 2pi; length=n + 1)[1:n]
    rep1 = Phase6DRep(
        1.0e-3 .* sin.(phase), 2.0e-4 .* cos.(phase),
        0.7e-3 .* cos.(phase), 1.0e-4 .* sin.(2 .* phase),
        collect(range(-2.0e-3, 2.0e-3; length=n)),
        3.0e-4 .* cos.(2 .* phase),
    )
    rep2 = Phase6DRep(
        reverse(copy(rep1.x)), reverse(copy(rep1.px)),
        reverse(copy(rep1.y)), reverse(copy(rep1.py)),
        reverse(copy(rep1.z)), reverse(copy(rep1.pz)),
    )
    initial1, initial2 = test_beam(rep1), test_beam(rep2)
    radiation1 = LumpedRadSpec(
        damping_turns=(30.0, 35.0, 40.0),
        beta=(0.8, 1.1, 1.2), emit=(1.0e-3, 0.8e-3, 2.0e-3) .^ 2 ./ (0.8, 1.1, 1.2),
        rng_id=0x201,
    )
    radiation2 = LumpedRadSpec(
        damping_turns=(32.0, 37.0, 42.0),
        beta=(0.9, 1.0, 1.3), emit=(0.9e-3, 0.7e-3, 2.2e-3) .^ 2 ./ (0.9, 1.0, 1.3),
        rng_id=0x202,
    )
    solver = GaussianPoissonSolver(
        kbb1=1.0e-5, kbb2=-8.0e-6, luminosity_scale=1.0,
        slicing=LongitudinalSlicing(nslices=1, method=:equal_count),
    )
    ip = StrongStrongCollision(:ip; poisson_solver=solver)
    task() = StrongStrongTask((radiation1, ip), (radiation2, ip))

    continuous1, continuous2 = deepcopy(initial1), deepcopy(initial2)
    chunked1, chunked2 = deepcopy(initial1), deepcopy(initial2)
    set_global_rng!(seed=0x51a7, method=:philox)
    execute!(task(), continuous1, continuous2; turns=6)
    set_global_rng!(seed=0x51a7, method=:philox)
    chunked_task = task()
    execute!(chunked_task, chunked1, chunked2; turns=2)
    execute!(chunked_task, chunked1, chunked2; turns=4)
    for (expected_beam, actual_beam) in (
            (continuous1, chunked1), (continuous2, chunked2))
        for (expected, actual) in zip(
                coordinate_arrays(expected_beam), coordinate_arrays(actual_beam))
            @test actual == expected
        end
    end
end
@testset "Zero-width PIC slice remains finite" begin
    n = 16
    x = collect(range(-1.0e-3, 1.0e-3; length=n))
    y = reverse(copy(x))
    beam1 = test_beam(Phase6DRep(copy(x), zeros(n), copy(y), zeros(n), zeros(n), zeros(n)))
    beam2 = test_beam(Phase6DRep(copy(y), zeros(n), copy(x), zeros(n), zeros(n), zeros(n)))
    solver = PICPoissonSolver(
        kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
        grid=(16, 16), green_cache=false, longitudinal_kick=true,
        slicing=LongitudinalSlicing(nslices=1, method=:equal_count),
    )

    luminosity = collide!(solver, beam1, beam2, CPUThreadsBackend)
    @test isfinite(luminosity)
    @test all(array -> all(isfinite, array), coordinate_arrays(beam1))
    @test all(array -> all(isfinite, array), coordinate_arrays(beam2))
end
# Deterministic small beam with spread in every coordinate; optionally poison
# one coordinate of particle 5 with a non-finite value.
function nonfinite_test_rep(n; poison=nothing, value=NaN)
    s(scale, phase) = [scale * sin(0.7 * i + phase) for i in 1:n]
    coords = Dict(
        :x => s(1.0e-4, 0.0), :px => s(1.0e-5, 0.3),
        :y => s(1.0e-4, 0.9), :py => s(1.0e-5, 1.2),
        :z => s(1.0e-2, 2.0), :pz => s(1.0e-4, 2.5),
    )
    poison === nothing || (coords[poison][5] = value)
    return Phase6DRep(coords[:x], coords[:px], coords[:y], coords[:py],
                      coords[:z], coords[:pz])
end
function expect_nonfinite_error(f)
    err = try
        f()
        nothing
    catch e
        e
    end
    @test err isa ArgumentError
    @test err isa ArgumentError && occursin("non-finite", err.msg)
    return nothing
end
@testset "CUDA :equal_count is equal-count even when z has ties" begin
    # The CPU slices the sort PERMUTATION, so populations are exact by
    # construction. CUDA computed boundaries and then re-derived membership from
    # `z .>= lb .& z .< rb` -- and a comparison cannot split a tie: when several
    # particles share a z value the boundary lands on that value and they all fall
    # the same side.
    #
    # Measured before the fix, 2000 particles quantised to 64 distinct z:
    #   ns=5  CPU [400,400,400,400,400]      CUDA [400,337,460,394,409]   15.8%
    #   ns=9  CPU [222,222,222,222,223,...]  CUDA [211,189,255,...]       27.8%
    # in the slice WEIGHT, which multiplies kbb directly.
    #
    # Ties are measure-zero for continuous Float64 z, which is why this survived
    # every existing test -- but routine for a Float32 beam, for z loaded at
    # limited precision, and for any initial condition that puts z on a grid.
    #
    # The CPU half of the invariant needs no GPU, so it runs on every host --
    # only the CUDA parity half is gated.
    n = 2000
    mkb(pol) = begin
        set_global_rng!(seed=5, method=:philox)
        Beam(n, pol, Float64; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
             emit=(1.0e-4, 1.0e-5, 1.0e-2) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0, rng_id=1, charge=-1.0,
             mc2=EMASS_EV, E0=10.0e9, npart=1.0e11)
    end
    b = mkb(CPUThreadsBackend)
    z = round.(Array(b.rep.z) ./ 1.0e-3) .* 1.0e-3       # deliberate ties
    copyto!(b.rep.z, z)
    @test length(unique(z)) < n ÷ 10                      # the premise holds
    for ns in (5, 9)
        sl = LongitudinalSlicing(nslices=ns, method=:equal_count)
        sc = Octopus.longitudinal_slices(b.rep, sl)
        # exact equal-count even under ties, as the docstring promises
        cc = [length(i) for i in sc.indices]
        @test maximum(cc) - minimum(cc) <= 1
    end
    if CUDA_TESTS_ACTIVE
        g = mkb(CUDAExecutionPolicy())
        copyto!(g.rep.z, z)
        for ns in (5, 9)
            sl = LongitudinalSlicing(nslices=ns, method=:equal_count)
            sc = Octopus.longitudinal_slices(b.rep, sl)
            sg = Octopus._cuda_longitudinal_slices(g.rep, sl)
            # exact equal-count on the GPU too, and the same counts
            cc = [length(i) for i in sc.indices]
            cg = [length(i) for i in sg.indices]
            @test cg == cc
            # and the same particles, not merely the same counts
            @test [sort(Array(i)) for i in sg.indices] == [sort(Array(i)) for i in sc.indices]
            @test Array(sg.weight) == Array(sc.weight)
            @test Array(sg.center) == Array(sc.center)
        end
        # continuous z (no ties) must be untouched by the change
        b2 = mkb(CPUThreadsBackend); g2 = mkb(CUDAExecutionPolicy())
        for ns in (1, 4, 15)
            sl = LongitudinalSlicing(nslices=ns, method=:equal_count)
            sc = Octopus.longitudinal_slices(b2.rep, sl)
            sg = Octopus._cuda_longitudinal_slices(g2.rep, sl)
            @test [sort(Array(i)) for i in sg.indices] == [sort(Array(i)) for i in sc.indices]
            @test Array(sg.weight) == Array(sc.weight)
            @test Array(sg.boundary) == Array(sc.boundary)
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "The CUDA spectral Dirichlet box honours allow_lost_particles" begin
    # The box is sized from WHOLE coordinate arrays, not from slice membership, so
    # the live mask that slicing applies for free does not reach it and has to be
    # explicit. The CPU does that (`_masked_rms`/`_masked_ext`); the CUDA
    # re-implementation was written with unconditional reductions.
    #
    # Measured before the fix, four dead particles parked at |x| = 1e-1:
    #   CPU  half-width 1.5894818e-3
    #   CUDA half-width 1.5920522e-1     -- a factor of 100
    # Every slice pair then sees a different mesh, so every kick differs.
    #
    # Invisible to the existing tests because the CPU lost-particle test covers
    # SpectralPoissonSolver but the CUDA one covers only moments and slicing, and
    # the CPU/CUDA spectral parity test never enters allow_lost_particles. The
    # cross-product of two supported features, which is the shape this audit
    # series keeps finding.
    if CUDA_TESTS_ACTIVE
        mkpair(pol; poison=false) = begin
            set_global_rng!(seed=31, method=:philox)
            e = Beam(400, pol, Float64; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                emit=(1.0e-4, 1.0e-5, 1.0e-2) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0, rng_id=1, charge=-1.0,
                mc2=EMASS_EV, E0=10.0e9, npart=1.0e11)
            p = Beam(400, pol, Float64; beta=(0.8, 0.072, 90.9), alpha=(0.0, 0.0, 0.0),
                emit=(9.0e-5, 8.0e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0, rng_id=2, charge=1.0,
                mc2=PMASS_EV, E0=275.0e9, npart=7.0e10)
            if poison
                x = Array(e.rep.x); y = Array(e.rep.y); pz = Array(e.rep.pz)
                for i in 1:4
                    x[i] = 1.0e-1; y[i] = -1.0e-1; pz[i] = NaN
                end
                copyto!(e.rep.x, x); copyto!(e.rep.y, y); copyto!(e.rep.pz, pz)
            end
            (e, p)
        end
        s = SpectralPoissonSolver()
        for poison in (false, true)
            ec, pc = mkpair(CPUThreadsBackend; poison=poison)
            eg, pg = mkpair(CUDAExecutionPolicy(); poison=poison)
            bc = allow_lost_particles() do; Octopus._spectral_box(s, ec.rep, pc.rep) end
            bg = allow_lost_particles() do; Octopus._cuda_spectral_box(s, eg.rep, pg.rep) end
            bcd = allow_lost_particles() do; Octopus._spectral_box_drifted(s, ec.rep, pc.rep) end
            bgd = allow_lost_particles() do; Octopus._cuda_spectral_box_drifted(s, eg.rep, pg.rep) end
            @test isapprox(collect(bg), collect(bc); rtol=1e-12)
            @test isapprox(collect(bgd), collect(bcd); rtol=1e-12)
        end
        # fail-fast must survive: a NaN in a coordinate the box reduces, with the
        # flag OFF, still has to trip the chokepoint rather than be masked away
        let (e, p) = mkpair(CUDAExecutionPolicy())
            x = Array(e.rep.x); x[3] = NaN; copyto!(e.rep.x, x)
            @test_throws ArgumentError Octopus._cuda_spectral_box(s, e.rep, p.rep)
            # and with the flag ON and that particle marked dead, it is excluded
            pz = Array(e.rep.pz); pz[3] = NaN; copyto!(e.rep.pz, pz)
            box = allow_lost_particles() do; Octopus._cuda_spectral_box(s, e.rep, p.rep) end
            @test all(isfinite, collect(box))
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "Non-finite coordinates fail fast at solver chokepoints" begin
    n = 32
    sl = LongitudinalSlicing(nslices=2, method=:equal_count)
    pic(; kwargs...) = PICPoissonSolver(; kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
        grid=(16, 16), green_cache=false, slicing=sl, kwargs...)
    clean() = test_beam(nonfinite_test_rep(n))
    bad(field; value=NaN) = test_beam(nonfinite_test_rep(n; poison=field, value=value))

    # PIC, both beams, NaN and Inf, both extent estimators, all interaction grids.
    expect_nonfinite_error(() -> collide!(pic(), bad(:x), clean(), CPUThreadsBackend))
    expect_nonfinite_error(() -> collide!(pic(), clean(), bad(:py; value=Inf), CPUThreadsBackend))
    expect_nonfinite_error(() -> collide!(pic(grid_extent=:sigma), bad(:x), clean(), CPUThreadsBackend))
    expect_nonfinite_error(() -> collide!(pic(interaction_grid=:node), bad(:px), clean(), CPUThreadsBackend))
    expect_nonfinite_error(() -> collide!(pic(interaction_grid=:source_slice), clean(), bad(:y), CPUThreadsBackend))
    # NaN z is caught at the slicing chokepoint, the earliest scan of z.
    expect_nonfinite_error(() -> collide!(pic(), bad(:z), clean(), CPUThreadsBackend))
    # Soft-Gaussian solver (moment chokepoint).
    gaussian = GaussianPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0, slicing=sl)
    expect_nonfinite_error(() -> collide!(gaussian, bad(:y), clean(), CPUThreadsBackend))
    # Gaussian-subtracted PIC hybrid.
    gpic = GaussianPICPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
        grid=(16, 16), green_cache=false, slicing=sl)
    expect_nonfinite_error(() -> collide!(gpic, bad(:x; value=Inf), clean(), CPUThreadsBackend))
    # Spectral solver (Dirichlet-box chokepoint).
    spectral = SpectralPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
        grid=(16, 16), slicing=sl)
    expect_nonfinite_error(() -> collide!(spectral, bad(:x), clean(), CPUThreadsBackend))

    # The luminosity-schedule NaN sentinel means "not evaluated this turn" and
    # must NOT be mistaken for a numerical failure: a skipped turn still applies
    # finite kicks and returns NaN without throwing.
    sched = pic(luminosity_schedule=AtTurns([0]))
    b1 = clean()
    b2 = clean()
    lum = collide!(sched, b1, b2, CPUThreadsBackend, TrackingContext(turn=1))
    @test isnan(lum)
    @test all(array -> all(isfinite, array), coordinate_arrays(b1))
    @test all(array -> all(isfinite, array), coordinate_arrays(b2))

    # 2026-08-05_b audit, U5-2: the schedule was consulted TWICE per collision
    # per turn -- once by the file-writing gate and once by the solver, back to
    # back. For a pure predicate that is merely wasteful; for a STATEFUL
    # PredicateSchedule the two answers differ, and the gate writing
    # "evaluated" while the solver declined produces a row of NaN -- the value
    # this file reserves for "evaluated and numerically failed". Measured
    # before: 2 calls for one turn, gate = true, solver = false.
    let calls = Ref(0)
        stateful = PredicateSchedule(_ -> (calls[] += 1; isodd(calls[])))
        s = pic(luminosity_schedule=stateful)
        for t in 1:4
            c = TrackingContext(turn=t)
            gate = Octopus._strong_strong_luminosity_evaluated(s, c)
            solver = Octopus._pic_compute_luminosity(s, c)
            @test gate == solver          # one answer, not two
        end
        # One evaluation per turn, not two. The memo must also NOT freeze the
        # answer across turns: a stateful predicate alternating true/false has
        # to keep alternating, which a sticky cache would break.
        @test calls[] == 4
    end

    # EVERY solver, not just this one (2026-09-07). The check above covered PIC
    # alone, and the spectral solver did not share the memoized consult at all:
    # `_spectral_compute_luminosity` was a private copy of it with its own
    # `should_run`, its own receipt and NO memo, so U5-2 was still live there.
    # Measured before the fix, on this same alternating schedule: spectral
    # consulted 8 times over 4 turns and the gate disagreed with the solver on
    # every one of them, while the other three consulted 4 and agreed. A
    # per-solver property tested on one solver is a property tested nowhere.
    let slc = LongitudinalSlicing(nslices=3, method=:equal_area)
        solvers = (
            (:pic, sched -> PICPoissonSolver(grid=(16, 16), slicing=slc,
                                             luminosity_schedule=sched)),
            (:gpic, sched -> GaussianPICPoissonSolver(grid=(16, 16), slicing=slc,
                                                      luminosity_schedule=sched)),
            (:spectral, sched -> SpectralPoissonSolver(grid=(16, 16), slicing=slc,
                                                       luminosity_schedule=sched)),
            (:gaussian, sched -> GaussianPoissonSolver(slicing=slc,
                                                       luminosity_schedule=sched)),
        )
        # The list is every concrete solver, derived (2026-10-18 audit
        # F-219/U36-3: four hand lists in this file claim "every solver").
        @test Set(nameof(typeof(build(nothing))) for (_, build) in solvers) ==
              Set(nameof.(Octopus._concrete_octopus_subtypes(Octopus.AbstractPoissonSolver)))
        mkb(id, q, m, E) = (set_global_rng!(seed=4242, method=:philox);
                            Beam(64, CPUThreadsExecutionPolicy(), Float64; beta=(1.0, 1.0, 10.0), alpha=(0.0, 0.0, 0.0),
                                 emit=(106.0e-6, 9.5e-6, 1.0e-2) .^ 2 ./ (1.0, 1.0, 10.0), cutoff=5.0, rng_id=id, charge=q, mc2=m, E0=E, npart=1.7e11))
        for (name, build) in solvers
            # At the CONSUMER BOUNDARY (2026-10-18 audit F-219/U36-6: the lines
            # this replaces compared the file-writing gate with the solver's
            # own consult, and the gate IS a one-line forward to that consult,
            # so they agreed by construction and could fail only with the memo
            # removed). One strong-strong turn loop with an artifact: the
            # alternating predicate is consulted ONCE per turn by gate and
            # solver together, in turn order, and the artifact's luminosity
            # rows are exactly the turns it admitted -- 0 and 2 of four.
            consulted = Int[]
            stateful = PredicateSchedule(ctx -> (push!(consulted, ctx.turn); isodd(length(consulted))))
            ip = StrongStrongCollision(:ip; poisson_solver=build(stateful))
            path = tempname() * ".h5"
            execute!(StrongStrongTask((ip,), (ip,); artifact=path),
                     mkb(1, -1.0, EMASS_EV, 10.0e9), mkb(2, 1.0, PMASS_EV, 275.0e9); turns=4)
            rows = Octopus.HDF5.h5open(f -> read(f["luminosity"]["ip"]["turns"]), path, "r")
            rm(path; force=true)
            @testset let solver = name, consulted = consulted, rows = rows
                @test consulted == [0, 1, 2, 3]
                @test rows == [0, 2]
            end
        end
    end
    # 2026-10-18 audit F-6 (U6-4): the memo was keyed by (schedule, turn)
    # alone, so a second task sharing the schedule OBJECT inherited the first
    # task's verdict at the same turn without consulting it (measured: task A
    # turn 0 -> 1 predicate call, task B turn 0 -> 0), and a run repositioned
    # with `start_turn` onto a memoised turn did the same. The key now carries
    # the execute! -- an epoch every strong-strong run increments -- so each
    # run consults the shared schedule on its own turns in turn order; the
    # memo's own property, ONE consult per turn for gate and solver together,
    # holds inside each run, and no verdict crosses a run boundary. Three
    # ONE-TURN runs of two tasks on one schedule object, every run at turn 0
    # (the one-slot memo holds the LAST turn consulted, so a two-turn first run
    # would leave turn 1 in the slot and the second run's turn 0 would miss
    # even under the old key -- the audit's probe ran one turn each): three
    # consults, every (run, turn) exactly once.
    let consulted = Tuple{Int,Int}[], run_id = Ref(0)
        shared = PredicateSchedule(ctx -> (push!(consulted, (run_id[], ctx.turn)); true))
        mkb6(id, q, m, E) = (set_global_rng!(seed=4242, method=:philox);
                             Beam(64, CPUThreadsExecutionPolicy(), Float64; beta=(1.0, 1.0, 10.0), alpha=(0.0, 0.0, 0.0),
                                  emit=(106.0e-6, 9.5e-6, 1.0e-2) .^ 2 ./ (1.0, 1.0, 10.0), cutoff=5.0, rng_id=id, charge=q, mc2=m, E0=E, npart=1.7e11))
        ip6 = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver(
            slicing=LongitudinalSlicing(nslices=2, method=:equal_area), luminosity_schedule=shared))
        taskA = StrongStrongTask((ip6,), (ip6,))
        taskB = StrongStrongTask((ip6,), (ip6,))
        for (id, task, kw) in ((1, taskA, (turns=1,)), (2, taskB, (turns=1,)),
                               (3, taskA, (turns=1, start_turn=0)))
            run_id[] = id
            execute!(task, mkb6(1, -1.0, EMASS_EV, 10.0e9), mkb6(2, 1.0, PMASS_EV, 275.0e9); kw...)
        end
        @test consulted == [(1, 0), (2, 0), (3, 0)]   # was [(1, 0)]: B and the re-run hit A's memoised verdict
    end
end
@testset "Lost particles cannot influence a strong-strong collision" begin
    n = 4000
    dead = [5, 137, 2011]
    sl = LongitudinalSlicing(nslices=3, method=:equal_count)
    solvers = (
        ("PIC", PICPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
             grid=(64, 64), green_cache=false, slicing=sl)),
        ("PIC sigma", PICPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
             grid=(64, 64), green_cache=false, slicing=sl, grid_extent=:sigma)),
        ("Gaussian", GaussianPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4,
             luminosity_scale=1.0, slicing=sl)),
        ("GaussianPIC", GaussianPICPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4,
             luminosity_scale=1.0, grid=(64, 64), green_cache=false, slicing=sl)),
        # Spectral runs an order weaker than its siblings, and the reason is
        # measured (2026-08-05_b audit, U19-2). Its Dirichlet box is sized once
        # from pre-collision coordinates; at kbb = 1e-4 the intra-collision kick
        # carried particles outside it and the deposit tripwire fired on EVERY
        # solve with a clipped fraction between 0.216 and 1.0 -- including the
        # clean/clean arm, so it was the configuration clipping, not the
        # corpses. The three corpse variants were then equal because all three
        # were equally destroyed, and the arm validated a degenerate
        # configuration.
        #
        # It also spent the tripwire's process-wide `maxlog = 8` budget here:
        # this testset alone emitted ~30 such events, after which the R9
        # dropped-charge warning was SILENT for the rest of the Julia process,
        # including every later testset. Fixing the regime fixes that too.
        # Measured: 8 clip warnings at 1e-4, 4 at 1e-5, 0 at 1e-6.
        ("Spectral", SpectralPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6,
             luminosity_scale=1.0, grid=(64, 64), slicing=sl)),
    )
    # Every concrete solver is in the list (2026-10-18 audit F-219/U36-3).
    @test Set(nameof(typeof(s)) for (_, s) in solvers) ==
          Set(nameof.(Octopus._concrete_octopus_subtypes(Octopus.AbstractPoissonSolver)))
    clean_rep() = Phase6DRep((loss_test_coords(n)[k]
                              for k in (:x, :px, :y, :py, :z, :pz))...)
    # The same particles are dead in all three, but their corpses differ wildly:
    # rotating NaN/Inf coordinates, then all six NaN, then non-finite alongside
    # finite transverse values seven orders of magnitude outside the beam. If a
    # corpse leaked into a grid extent or a moment, the third would move the
    # answer by orders of magnitude.
    function corpse(variant)
        variant == 1 && return loss_test_rep(n, dead)
        variant == 2 && return loss_test_rep(n, dead; values=NaN)
        c = loss_test_coords(n)
        for d in dead
            c[:pz][d] = Inf; c[:x][d] = 1.0e3; c[:y][d] = -1.0e3
        end
        return Phase6DRep(c[:x], c[:px], c[:y], c[:py], c[:z], c[:pz])
    end
    for (name, solver) in solvers
        # The corpse-variant equality is only evidence if the arm is solving a
        # sane configuration. If the mesh is clipping most of the charge, all
        # three variants agree because all three are equally destroyed -- which
        # is what the Spectral arm did (U19-2). Assert the regime, so a coupling
        # or box change cannot quietly return it.
        buf = IOBuffer()
        values = with_logger(SimpleLogger(buf, Logging.Warn)) do
            allow_lost_particles() do
                [collide!(solver, test_beam(corpse(v)), test_beam(clean_rep()),
                          CPUThreadsBackend) for v in 1:3]
            end
        end
        @test !occursin("clipped charge", String(take!(buf)))
        @test all(isfinite, values)
        @test values[1] == values[2] == values[3]
        # Without the flag the deliberate loss is still reported as a failure.
        @test_throws ArgumentError collide!(solver, test_beam(corpse(1)),
                                            test_beam(clean_rep()), CPUThreadsBackend)
    end
end
@testset "Lost-particle charge semantics are pinned per solver family" begin
    # The two solver families implement DIFFERENT documented semantics for a
    # dead particle's share of the bunch charge, and the corpse-variant equality
    # above is blind to both by construction: a count-normalization defect is
    # corpse-content-independent, so all three variants move together. Pin each
    # family's semantics against a survivors-only reference so a silent change
    # on either side fails here.
    #
    # ONE convention since 2026-11-28 (owner ruling, record
    # history/strong_strong_loss_convention_2026_11_28.md): a dead macroparticle
    # takes its `npart / n_total` share of the bunch with it, in every family.
    # The slice weights are `members / total` (total the whole count, dead
    # included), so the soft-Gaussian and spectral kicks scale by the live
    # fraction as PIC's always did (`_pic_kbb1`/`_pic_kbb2` divide by the FULL
    # count; a dead particle stops depositing), and the default luminosity
    # scales divide by the whole count too. Until that day the Gaussian and
    # spectral solvers RENORMALIZED -- weights summing to one over the
    # survivors, a masked beam colliding bit-identically to a beam without the
    # corpses -- and this testset pinned the two semantics apart; it now pins
    # them together.
    #
    # kbb is tiny so the kick is linear and the live fraction is read off the
    # kick rms directly: measured masked/survivors kick rms ratio 0.899934 for
    # PIC against live_frac 0.9 (residual 7.3e-5). A renormalizing solver
    # lands at 1.0, 111x outside the rtol. The target's positions during the
    # collide differ between the arms by the kick difference, so no arm is
    # bitwise any more; the luminosity sums are held to 1e-4 as PIC's were.
    n = 4000
    dead = collect(1:10:n)                      # 10% dead, spread across z
    live_frac = (n - length(dead)) / n
    sl = LongitudinalSlicing(nslices=3, method=:equal_count)
    kbb = 1.0e-10
    rms(v) = sqrt(sum(abs2, v) / length(v))
    clean() = Phase6DRep((loss_test_coords(n)[k]
                          for k in (:x, :px, :y, :py, :z, :pz))...)
    # npart pinned equal on both arms so the beams differ ONLY by the corpses.
    mk(rep) = begin
        Beam(rep, CPUThreadsBackend; npart=n)   # coordinate-only (API migration stage 4): the solvers give kbb1, kbb2
    end
    function masked_vs_survivors(solver)
        masked_tgt = mk(clean())
        l_masked = allow_lost_particles() do
            collide!(solver, mk(loss_test_rep(n, dead)), masked_tgt,
                     CPUThreadsBackend)
        end
        surv_tgt = mk(clean())
        l_surv = collide!(solver, mk(loss_survivor_rep(n, dead)), surv_tgt,
                          CPUThreadsBackend)
        return l_masked, l_surv, masked_tgt, surv_tgt
    end

    lg_m, lg_s, gt_m, gt_s = masked_vs_survivors(GaussianPoissonSolver(
        kbb1=kbb, kbb2=kbb, luminosity_scale=1.0, slicing=sl))
    # The explicit scale and the same sampled survivors: the luminosity sums
    # agree to the kick difference's effect on the target's positions. The
    # kick on the target scales by the live fraction and by nothing else: the
    # slice moments are the survivors' on both arms, only the weights differ.
    @test isapprox(lg_m, lg_s; rtol=1.0e-4)                 # was bitwise equal (renormalized)
    z0g = clean()
    kick_g_masked = gt_m.rep.py .- z0g.py
    kick_g_surv = gt_s.rep.py .- z0g.py
    @test rms(kick_g_surv) > 0
    r_gauss = rms(kick_g_masked) / rms(kick_g_surv)
    @test isapprox(r_gauss, live_frac; rtol=1.0e-3)        # was 1.0 (renormalized)

    lp_m, lp_s, pt_m, pt_s = masked_vs_survivors(PICPoissonSolver(
        kbb1=kbb, kbb2=kbb, luminosity_scale=1.0, grid=(64, 64),
        green_cache=false, slicing=sl))
    z0 = clean()
    kick_masked = pt_m.rep.py .- z0.py
    kick_surv = pt_s.rep.py .- z0.py
    @test rms(kick_surv) > 0                    # the premise: a kick happened
    @test isapprox(rms(kick_masked) / rms(kick_surv), live_frac; rtol=1.0e-3)
    @test isapprox(lp_m, lp_s; rtol=1.0e-4)

    # 2026-08-05_b audit, U19-3: this pinned 2 of the 5 solver configurations
    # its sibling testset exercises, and the two it omitted were the two a
    # reader would most likely guess wrong (SpectralPoissonSolver renormalized
    # like Gaussian, GaussianPICPoissonSolver kept the live fraction like PIC).
    # The ratio is the instrument, not the family name: measured
    # masked/survivors kick rms 0.899981 for GaussianPIC against live_frac =
    # 0.9; since 2026-11-28 Spectral is held to the same fraction (it measured
    # 1.000000 while it renormalized), and a solver that renormalizes again
    # lands at 1.0, 111x outside this rtol.
    function kick_ratio(solver)
        m, s, tm, ts = masked_vs_survivors(solver)
        base = clean()
        return rms(tm.rep.py .- base.py) / rms(ts.rep.py .- base.py), m, s
    end

    r_gpic, lgp_m, lgp_s = kick_ratio(GaussianPICPoissonSolver(
        kbb1=kbb, kbb2=kbb, luminosity_scale=1.0, grid=(64, 64),
        green_cache=false, slicing=sl))
    @test isapprox(r_gpic, live_frac; rtol=1.0e-3)   # keeps the live fraction
    @test isapprox(lgp_m, lgp_s; rtol=1.0e-4)

    r_spec, lsp_m, lsp_s = kick_ratio(SpectralPoissonSolver(
        kbb1=kbb, kbb2=kbb, luminosity_scale=1.0, grid=(64, 64), slicing=sl))
    @test isapprox(r_spec, live_frac; rtol=1.0e-3)   # the dead take their charge (was 1.0: renormalized)
    @test isapprox(lsp_m, lsp_s; rtol=1.0e-4)
    # Every family on the one convention: the four kick ratios agree on the
    # live fraction. A solver that renormalized again would stand 0.1 apart.
    r_pic = rms(kick_masked) / rms(kick_surv)
    @test all(r -> isapprox(r, live_frac; rtol=1.0e-3), (r_gauss, r_pic, r_gpic, r_spec))

    # The DEFAULT luminosity scales. 2026-10-18 audit F-8 (U8-1): the two
    # renormalizing solvers divided theirs by the count INCLUDING the dead
    # while their kicks renormalized to the live count, so the luminosity fell
    # with the survival fraction and the kick did not (measured L/L0 = 0.49976
    # with half of the sampled beam dead against a kick rms ratio of 1.0013);
    # F-8 made the scale follow the kick (the live count). The owner's ruling
    # of 2026-11-28 made the kick follow the scale instead: every default
    # divides by the WHOLE count (`LongitudinalSlices.total`), so under the
    # default scale a masked beam's luminosity is the live fraction of the
    # survivors' -- to the sibling pins' 1e-4 for the Gaussian and for
    # spectral (the target's positions during the collide differ by the kick
    # difference; spectral's lane folds over the array see the corpses' slots
    # too) -- exactly as PIC's always was. The 1e-3 on the PIC ratios: the
    # sibling pins hold the two runs' overlap sums to 1e-4, and the effect
    # being discriminated is 0.1.
    lg_m0, lg_s0, _, _ = masked_vs_survivors(GaussianPoissonSolver(kbb1=kbb, kbb2=kbb, slicing=sl))
    @test isapprox(lg_m0 / lg_s0, live_frac; rtol=1.0e-4)   # was equal (renormalized)
    _, lsp_m0, lsp_s0 = kick_ratio(SpectralPoissonSolver(kbb1=kbb, kbb2=kbb, grid=(64, 64), slicing=sl))
    @test isapprox(lsp_m0 / lsp_s0, live_frac; rtol=1.0e-4)  # was equal (renormalized)
    _, lp_m0, lp_s0 = kick_ratio(PICPoissonSolver(kbb1=kbb, kbb2=kbb, grid=(64, 64),
                                                  green_cache=false, slicing=sl))
    @test isapprox(lp_m0 / lp_s0, live_frac; rtol=1.0e-3)      # keeps the live fraction
    _, lgp_m0, lgp_s0 = kick_ratio(GaussianPICPoissonSolver(kbb1=kbb, kbb2=kbb, grid=(64, 64),
                                                            green_cache=false, slicing=sl))
    @test isapprox(lgp_m0 / lgp_s0, live_frac; rtol=1.0e-3)
end
@testset "Lost particles are dropped from every slicing method" begin
    n = 400
    dead = [5, 137, 201]
    poisoned = loss_test_rep(n, dead)
    survivors = loss_survivor_rep(n, dead)
    keep = setdiff(1:n, dead)
    remap = Dict(orig => k for (k, orig) in enumerate(keep))
    z_poisoned = begin
        c = loss_test_coords(n)
        c[:z][5] = NaN
        Phase6DRep(c[:x], c[:px], c[:y], c[:py], c[:z], c[:pz])
    end
    for method in (:equal_area, :equal_count, :equal_width, :gaussian, :specified)
        sl = method === :specified ?
            LongitudinalSlicing(nslices=4, method=method, positions=[-0.6, 0.0, 0.6]) :
            LongitudinalSlicing(nslices=4, method=method)
        masked = allow_lost_particles() do
            Octopus.longitudinal_slices(poisoned, sl)
        end
        reference = Octopus.longitudinal_slices(survivors, sl)
        @test masked.center ≈ reference.center atol=1e-18
        # Weights are each slice's share of the WHOLE beam (owner ruling
        # 2026-11-28): the masked beam's are the survivors-only beam's times the
        # live fraction, and they sum to it; the record carries both counts.
        @test masked.weight ≈ reference.weight .* ((n - length(dead)) / n) atol=1e-15
        @test masked.boundary ≈ reference.boundary atol=1e-18
        @test sum(masked.weight) ≈ (n - length(dead)) / n
        @test masked.live == n - length(dead) && masked.total == n
        @test reference.live == reference.total == n - length(dead)
        # No dead particle joins any slice, under any method.
        @test sum(length, masked.indices) == n - length(dead)
        for s in 1:4
            @test sort([remap[i] for i in masked.indices[s]]) == sort(reference.indices[s])
        end
        # Without the flag, a non-finite z is still a hard failure. Slicing reads
        # only z, so that is the coordinate it can fail on; a particle that died
        # in x or py carries an ordinary z, passes through here, and is caught
        # by a downstream chokepoint instead.
        @test_throws ArgumentError Octopus.longitudinal_slices(z_poisoned, sl)
        # `isa Any` was true of every value including `nothing`, so this
        # asserted only "did not throw" while reading as a value pin
        # (2026-08-05_b audit, U19-6). Assert the shape instead: a rep
        # poisoned away from z must still produce a real slicing with the
        # requested number of slices.
        sliced_nonz = Octopus.longitudinal_slices(poisoned, sl)
        @test sliced_nonz !== nothing
        @test length(sliced_nonz.indices) == length(reference.indices)
    end
    # A beam with nothing left alive cannot be sliced, and says so plainly
    # rather than surfacing as a non-finite boundary.
    all_dead = loss_test_rep(8, 1:8)
    err = try
        allow_lost_particles() do
            Octopus.longitudinal_slices(all_dead, LongitudinalSlicing(nslices=2))
        end
        nothing
    catch e
        e
    end
    @test err isa ArgumentError && occursin("at least one live particle", err.msg)
end
@testset "Longitudinal slicing methods come from one table" begin
    # 2026-10-18 audit F-21 (U8-5): the accepted `LongitudinalSlicing.method`
    # symbols were enumerated twice -- the constructor's membership test and the
    # `longitudinal_slices` dispatch chain (a third time in the CUDA twin) -- so
    # a symbol added to one list and not the other reached the "unknown method"
    # throw at the first collision, and two of the three aliases
    # (`:equal_spaced`, `:Gaussian`) were exercised by no test. One table now,
    # `_LONGITUDINAL_SLICING_METHODS` (canonical method => its aliases), read by
    # the constructor and both dispatches; every alias constructs, slices, and
    # is bit-identical to its canonical method, and a symbol outside the table
    # is refused by name at construction AND at dispatch (the inner constructor
    # can still build one).
    table = Octopus._LONGITUDINAL_SLICING_METHODS
    @test keys(table) == (:equal_area, :equal_count, :equal_width, :normal_quantile, :specified)
    set_global_rng!(seed=4242, method=:philox)
    rep = Beam(400, CPUThreadsExecutionPolicy(), Float64; beta=(1.0, 1.0, 10.0), alpha=(0.0, 0.0, 0.0),
               emit=(1.0e-4, 1.0e-5, 1.0e-2) .^ 2 ./ (1.0, 1.0, 10.0), cutoff=5.0, rng_id=1).rep
    for (canonical, aliases) in pairs(table)
        @test first(aliases) === canonical
        positions = canonical === :specified ? [-0.6, 0.0, 0.6] : Float64[]
        ref = Octopus.longitudinal_slices(rep, LongitudinalSlicing(nslices=4, method=canonical, positions=positions))
        for alias in aliases
            @test Octopus._longitudinal_slicing_method(alias) === canonical
            s = Octopus.longitudinal_slices(rep, LongitudinalSlicing(nslices=4, method=alias, positions=positions))
            @test s.center == ref.center && s.weight == ref.weight &&
                  s.boundary == ref.boundary && s.indices == ref.indices && s.live == ref.live &&
                  s.total == ref.total
        end
    end
    @test Octopus._longitudinal_slicing_method(:bogus) === nothing
    @test_throws ArgumentError LongitudinalSlicing(nslices=2, method=:bogus)
    bogus = LongitudinalSlicing(2, :bogus, 100, :centroid, Float64[])
    @test_throws ArgumentError Octopus.longitudinal_slices(rep, bogus)
end
@testset "Specified slicing positions are finite at construction, and the clamp is documented (F-72)" begin
    # 2026-10-18 audit F-72 (U8-4): `LongitudinalSlicing(method=:specified)`
    # accepted a NaN or Inf position; the NaN reached `_finish_longitudinal_slices`
    # and was diagnosed as a non-finite DERIVED beam quantity ("all 500 beam
    # macroparticle coordinates (z) are finite ... inspect the slice separation
    # and the slice moments"), a message written for drift overflow, two calls
    # after the configuration that caused it. A non-finite position is refused
    # BY NAME at construction, before any beam is sliced (the "nothing is
    # accepted for its shape alone" rule of the 2026-10-20 fix batch).
    for pos in ([NaN, 0.0, 0.5, 1.0], [-Inf, 0.0, 0.5, Inf], [0.0, 0.5, NaN, 1.0])
        err = try
            LongitudinalSlicing(nslices=5, method=:specified, positions=pos)
            nothing
        catch e
            e
        end
        @test err isa ArgumentError
        @test err isa ArgumentError && occursin("positions", err.msg) && occursin("finite", err.msg)
    end
    # Finite positions still construct, in any order (they are sorted at use),
    # and a non-`:specified` method ignores the vector as before.
    @test LongitudinalSlicing(nslices=4, method=:specified, positions=[0.6, -0.6, 0.0]).positions == [0.6, -0.6, 0.0]
    @test LongitudinalSlicing(nslices=4, method=:equal_area, positions=[NaN]).positions == [NaN] ||
          LongitudinalSlicing(nslices=4, method=:equal_area).positions == Float64[]
    # The clamp the docstring now states: a position past the live beam's
    # extent is clamped to the extremum, so the slices beyond it are empty
    # except for the extremum particle, which `searchsortedlast` files into the
    # LAST slice (the audit's probe: positions [-0.5, 0.5, 100, 200] on 500
    # particles gave counts [163, 182, 154, 0, 1]). Documented, not changed:
    # the membership convention is the one every boundary-based method shares.
    set_global_rng!(seed=778, method=:philox)
    rep = Beam(500, CPUThreadsExecutionPolicy(threads=1), Float64; rng_id=1, beta=(1.0, 1.0, 1.0),
               emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11).rep
    s = Octopus.longitudinal_slices(rep, LongitudinalSlicing(nslices=5, method=:specified,
                                                             positions=[-0.5, 0.5, 100.0, 200.0]))
    zmax = maximum(rep.z)
    @test s.boundary[4] == s.boundary[5] == s.boundary[6] == zmax
    @test length(s.indices[4]) == 0 && length(s.indices[5]) == 1
    @test rep.z[only(s.indices[5])] == zmax
    @test sum(length, s.indices) == 500
end
@testset "Gathered CUDA PIC routes carry pz; :node refuses silent degradation" begin
    # 2026-08-05 audit F10/F11. F10: `_cuda_pic_extract_slice` built 5-field
    # slices when longitudinal_kick=false while the quadratic/node kick
    # launchers marshal `.pz` unconditionally — every gathered route crashed
    # with "type NamedTuple has no field pz" on a validated configuration the
    # CPU handles (the kernels themselves guard the pz WRITE by the flag).
    # F11: the non-indexed wavefront sub-routes never read the node caches,
    # so interaction_grid=:node silently degraded to :slice_pair there
    # (measured 1.2e-2 coordinate shift vs the honored route), including when
    # pic_timing_detail=true knocked the route off the async path at runtime
    # — a diagnostic changing physics. Now the gathered routes gather all six
    # coordinates (CPU parity measured 7.2e-15..1.4e-14, pinned at 1e-13) and
    # both the static gate and the runtime route guard refuse the
    # silently-degrading combinations.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        mkbp(policy, rng_id) = begin
            set_global_rng!(seed=5, method=:philox)
            Beam(512, policy, Float64;
                beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0, rng_id=rng_id,
                charge=1.0, mc2=PMASS_EV, E0=275.0e9,
                npart=1.0e10)
        end
        allc(b) = map(a -> Array(a), (b.rep.x, b.rep.px, b.rep.y, b.rep.py, b.rep.z, b.rep.pz))
        mdiff(c1, c2) = maximum(maximum(abs.(a .- b)) for (a, b) in zip(c1, c2))
        base = (kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(32, 32),
                slicing=LongitudinalSlicing(nslices=3, method=:equal_area))
        for mk in (
            () -> PICPoissonSolver(; base..., slice_interpolation=:quadratic,
                                   longitudinal_kick=false, cuda_indexed_wavefront=false),
            () -> PICPoissonSolver(; base..., slice_interpolation=:quadratic,
                                   longitudinal_kick=false, batch_mode=:sequential,
                                   cuda_async=false),
            () -> PICPoissonSolver(; base..., interaction_grid=:node,
                                   longitudinal_kick=false, batch_mode=:sequential,
                                   cuda_async=false),
        )
            bg1, bg2 = mkbp(CUDAExecutionPolicy(), 1), mkbp(CUDAExecutionPolicy(), 2)
            collide!(mk(), bg1, bg2, CUDABackend)
            bc1, bc2 = mkbp(CPUThreadsExecutionPolicy(), 1), mkbp(CPUThreadsExecutionPolicy(), 2)
            collide!(mk(), bc1, bc2, CPUThreadsBackend)
            @test mdiff(allc(bg1), allc(bc1)) < 1.0e-13
            @test mdiff(allc(bg2), allc(bc2)) < 1.0e-13
        end
        for kw in ((cuda_indexed_wavefront=false,), (cuda_wavefront_fft=false,),
                   (cuda_batch_fft=false,), (cuda_async=false,))
            s = PICPoissonSolver(; base..., interaction_grid=:node,
                                 batch_mode=:wavefront, kw...)
            @test_throws ArgumentError collide!(
                s, mkbp(CUDAExecutionPolicy(), 1), mkbp(CUDAExecutionPolicy(), 2),
                CUDABackend)
        end
        sND = PICPoissonSolver(; base..., interaction_grid=:node, batch_mode=:wavefront)
        ipc = StrongStrongCollision(:ip)
        L6c = Linear6DSpec{Float64}(; beta1=(0.55, 0.056, 12.7),
            beta2=(0.55, 0.056, 12.7), alpha1=(0.0, 0.0, 0.0),
            alpha2=(0.0, 0.0, 0.0), dmu=2pi .* (0.08, 0.14, -0.069))
        tD = StrongStrongTask((ipc, L6c), (ipc, L6c); poisson_solver=sND,
            diagnostics=StrongStrongDiagnostics(pic_timing_detail=true))
        @test_throws ArgumentError execute!(
            tD, mkbp(CUDAExecutionPolicy(), 1), mkbp(CUDAExecutionPolicy(), 2); turns=1)
    else
        @test_skip "CUDA device not available"
    end
end
@testset "CUDA last_luminosity is the final turn's value, as on CPU" begin
    # 2026-08-05 audit open-queue U7-2: the CUDA weak-strong kernels
    # accumulated luminosity across the in-kernel turn loop, so
    # last_luminosity came out ~turns × the CPU value (measured exactly 3.0×
    # at turns=3 for the thin element, with the CPU showing genuine per-turn
    # variation the sum erased). Pinned at multi-turn CPU parity.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        for kind in (:thin_strong_beam, :gaussian_strong_beam)
            spec = example_spec(ElementSpec{kind})
            mkrep() = Phase6DRep([1.0e-4, -2.0e-4, 3.0e-5], [1.0e-5, 0.0, -5.0e-6],
                                 [-0.5e-4, 2.0e-5, 1.0e-6], [2.0e-5, -1.0e-5, 0.0],
                                 [1.0e-3, -1.0e-2, 5.0e-3], [1.0e-4, 2.0e-4, -3.0e-4])
            ec = compile_runtime(spec)
            rc = mkrep()
            pol = Octopus.ResolvedCPUExecutionPolicy(4)
            Octopus._with_execution_policy(pol) do
                track!(rc, ec, 3, pol)
            end
            eg = compile_runtime(spec)
            rg = Phase6DRep((Octopus.CUDA.CuArray(a)
                             for a in coordinate_arrays(mkrep()))...)
            # The resolved route with turns = 3 in ONE launch, the in-kernel turn loop the defect lived in
            # (the API cleanup's neighbour review, lead R1-13: the public keyword route walks a bare strong
            # beam one turn per launch, so it could no longer see an accumulation inside the kernel; the
            # removed backend-tag spelling had been this pin's one-launch route).
            gpol = Octopus.ResolvedCUDAExecutionPolicy(Octopus.CUDA.deviceid(Octopus.CUDA.device(rg.x)), 256, 256)
            Octopus._with_execution_policy(() -> track!(rg, eg, 3, gpol), gpol)
            @test isapprox(Float64(eg.last_luminosity), Float64(ec.last_luminosity);
                           rtol=1.0e-12)
            # ... and the public route agrees with it (three one-turn launches).
            ep = compile_runtime(spec)
            rp = Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(mkrep()))...)
            track!(rp, ep, 3; policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=256, blocks=256)))
            @test isapprox(Float64(ep.last_luminosity), Float64(ec.last_luminosity); rtol=1.0e-12)
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "CUDA luminosity reduces on the device and honors the live mask" begin
    # The weak-strong CUDA reduction copied the full per-particle luminosity
    # buffer to the host and summed there -- 8 MB and 6.3 ms per observed turn
    # at 1M particles, the largest host-side gap in the weak-strong turn cycle
    # (2026-08-11, docs/history/weak_strong_cuda_luminosity_2026_08_11.md).
    # Now the reduction runs on the device and only the scalar crosses PCIe.
    # Pinned the same two ways as the U7-5 BPM twin of this defect:
    # numerically against the CPU fold, and by HOST ALLOCATION, which is what
    # regressed -- a returning `Array(lum)` shows up here as megabytes.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        for kind in (:thin_strong_beam, :gaussian_strong_beam)
            spec = example_spec(ElementSpec{kind})
            n = 200_000
            mkrep() = Phase6DRep([1.0e-4 * sin(0.7i) for i in 1:n],
                                 [1.0e-5 * sin(0.5i) for i in 1:n],
                                 [1.0e-5 * sin(0.3i) for i in 1:n],
                                 [1.0e-5 * cos(0.4i) for i in 1:n],
                                 [1.0e-3 * sin(0.1i) for i in 1:n],
                                 [1.0e-4 * cos(0.2i) for i in 1:n])
            kill!(r) = (for i in 1:97; r.x[11i] = NaN; end; r)
            togpu(r) = Phase6DRep((Octopus.CUDA.CuArray(a)
                                   for a in coordinate_arrays(r))...)
            # the keyword route at the removed backend-tag spelling's launch geometry
            # (the spelling refused by name since the API cleanup, owner decision 6)
            gpol = CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=256, blocks=256))

            # Default path: a non-finite coordinate must stay LOUD -- the sum
            # is NaN on both backends, not silently finite.
            ec, eg = compile_runtime(spec), compile_runtime(spec)
            rc, rg = kill!(mkrep()), togpu(kill!(mkrep()))
            pol = Octopus.ResolvedCPUExecutionPolicy(4)
            Octopus._with_execution_policy(pol) do
                track!(rc, ec, 1, pol)
            end
            track!(rg, eg, 1; policy=gpol)
            @test isnan(Float64(ec.last_luminosity))
            @test isnan(Float64(eg.last_luminosity))

            # Masked path: dead contributions are dropped inside the device
            # reduction, and the total matches the CPU fold.
            ec, eg = compile_runtime(spec), compile_runtime(spec)
            rc, rg = kill!(mkrep()), togpu(kill!(mkrep()))
            allow_lost_particles(; enabled=true) do
                Octopus._with_execution_policy(pol) do
                    track!(rc, ec, 1, pol)
                end
                track!(rg, eg, 1; policy=gpol)
            end
            @test isfinite(Float64(eg.last_luminosity))
            @test isapprox(Float64(eg.last_luminosity), Float64(ec.last_luminosity);
                           rtol=1.0e-12)

            # Allocation tripwire, both paths. The old host reduction copied
            # 8 B per particle back (1.6 MB at this n); the workspace reuse
            # also keeps the per-call CuArray churn out of this number. Warm
            # first so compilation does not count. `@allocated` reads a counter
            # every thread of the process adds to (measured on Julia 1.12: an
            # allocation-free loop read 1.5 MB while another thread allocated),
            # so a collection's finalizers or another task landing in the window
            # inflate one measurement, where a per-call host copy is in every
            # one: the least of three measures the call. One read of 3.58 MB in
            # the parallel gate's repeat run of 2026-12-06 (P3 of the stage 2
            # record), against 151 gate logs green before it.
            least_alloc(f) = least_allocated(f)          # the suite's one form since 2026-12-06 (common.jl)
            track!(rg, eg, 1; policy=gpol)
            @test least_alloc(() -> track!(rg, eg, 1; policy=gpol)) < 200_000
            masked_alloc = allow_lost_particles(; enabled=true) do
                track!(rg, eg, 1; policy=gpol)
                least_alloc(() -> track!(rg, eg, 1; policy=gpol))
            end
            @test masked_alloc < 200_000
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "PIC kbb override uses physical units" begin
    function kbb_pair()
        set_global_rng!(seed=42, method=:philox)
        e = Beam(2000, CPUThreadsBackend, Float64;
            beta=(0.55, 0.056, 0.7e-2 / 5.5e-4), alpha=(0.0, 0.0, 0.0),
            emit=(106.0e-6, 9.5e-6, 0.7e-2) .^ 2 ./ (0.55, 0.056, 0.7e-2 / 5.5e-4), cutoff=5.0, rng_id=1,
            charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7203e11)
        p = Beam(2000, CPUThreadsBackend, Float64;
            beta=(0.8, 0.072, 6.0e-2 / 6.6e-4), alpha=(0.0, 0.0, 0.0),
            emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 6.0e-2 / 6.6e-4), cutoff=5.0, rng_id=2,
            charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.6881e11)
        return e, p
    end
    sl = LongitudinalSlicing(method=:normal_quantile, nslices=3, center_position=:centroid)
    e, p = kbb_pair()
    base = PICPoissonSolver(slicing=sl, grid=(32, 32))
    phys1 = Octopus._strong_strong_kbb1(base, e, p)
    phys2 = Octopus._strong_strong_kbb2(base, e, p)
    over = PICPoissonSolver(slicing=sl, grid=(32, 32), kbb1=phys1, kbb2=phys2)
    # ABSOLUTE scale, not branch parity. Both `_pic_kbb1` branches divide by
    # the same `length(beam2.rep)`, so `over == base` is guaranteed by
    # construction for any COMMON-MODE defect -- including the one the comment
    # names: drop `/ length(beam2.rep)` from both branches and the two sides
    # still move together and both assertions still pass. What the test means
    # to claim is that kbb means the same thing here as for the Gaussian
    # solver, and that is a statement about the value (2026-08-05_b audit,
    # U19-4, re-raised from U17-4).
    @test Octopus._pic_kbb1(base, e, p) == phys1 / length(p.rep)
    @test Octopus._pic_kbb2(base, e, p) == phys2 / length(e.rep)
    # ... and the division is not vacuous: the two beams are macro-particle
    # ensembles, so the per-deposited-particle scale is smaller than the
    # physical one by exactly the macro count.
    @test length(p.rep) == 2000 && length(e.rep) == 2000
    @test Octopus._pic_kbb1(base, e, p) != phys1
    # Then, and only then, branch parity.
    @test Octopus._pic_kbb1(over, e, p) == Octopus._pic_kbb1(base, e, p)
    @test Octopus._pic_kbb2(over, e, p) == Octopus._pic_kbb2(base, e, p)
    # The explicit physical override reproduces the derived collision byte-for-byte.
    e1, p1 = kbb_pair()
    e2, p2 = kbb_pair()
    lum_derived = collide!(base, e1, p1, CPUThreadsBackend)
    lum_override = collide!(over, e2, p2, CPUThreadsBackend)
    @test lum_derived == lum_override
    @test all(a == b for (a, b) in zip(coordinate_arrays(e1.rep), coordinate_arrays(e2.rep)))
    @test all(a == b for (a, b) in zip(coordinate_arrays(p1.rep), coordinate_arrays(p2.rep)))
end
@testset "GaussianPIC hybrid accepts non-Float64 beams" begin
    # Audit part 7, G1 -- broader than reported: ANY non-Float64 rep threw a
    # MethodError, not only mixed-precision ones. The profile buffers are
    # allocated in the workspace's promoted scalar type (rep1, rep2, kbb1,
    # kbb2) while the drifted-solve helpers converted their scalars with
    # eltype(source.x), and _gpic_gaussian_profile! requires the two to agree.
    # The plain PIC solver survives the same beams because its deposit helpers
    # are generically typed. A Float32 rep is routine: it is what a Float32
    # beam loads at, and the solver's own kbb is Float64 by construction.
    mkbeam(T) = begin
        s(scale, phase) = T[T(scale * sin(0.7 * i + phase)) for i in 1:64]
        rep = Phase6DRep(s(1.0e-4, 0.0), s(1.0e-5, 0.3), s(1.0e-4, 0.9),
                         s(1.0e-5, 1.2), s(1.0e-2, 2.0), s(1.0e-4, 2.5))
        Beam(rep, CPUThreadsBackend; npart=64)   # coordinate-only (API migration stage 4): the solvers give kbb1, kbb2
    end
    sl = LongitudinalSlicing(nslices=2, method=:equal_count)
    mkgpic() = GaussianPICPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4,
        luminosity_scale=1.0, grid=(16, 16), green_cache=false, slicing=sl)
    b32a, b32b = mkbeam(Float32), mkbeam(Float32)
    lum32 = collide!(mkgpic(), b32a, b32b, CPUThreadsBackend)
    b64a, b64b = mkbeam(Float64), mkbeam(Float64)
    lum64 = collide!(mkgpic(), b64a, b64b, CPUThreadsBackend)
    @test isfinite(lum32)
    # Until the owner's answer 3 (2026-12-07) the solver's explicit Float64 kbb
    # promoted these Float32 beams to a Float64 working type, and this pinned
    # that promotion: the Float32 run's luminosity 6.0e-9 from the Float64 run,
    # below eps(Float32) (2026-08-05_b audit, U19-10). Since the owner's rule of
    # 2026-12-07 (one numeric type through a collision, plan step 7) the UNTYPED
    # solver is rebuilt in the beams' type (`_resolve_solver_type`), every given
    # value converted, so on Float32 beams it IS the Float32 solver: kicks and
    # luminosity bit for bit, the luminosity a Float32. The Float64 beams' answer
    # is reached at the Float32 class -- the second slice pair overlaps Float32-
    # kicked, Float32-drifted positions in a Float32 overlap: measured 2.5e-6
    # relative on this fixture (64 particles of a sine pattern, kbb 1e-4, grid
    # 16, 2 slices) before the rule, held at 1e-5.
    mkgpic32() = GaussianPICPoissonSolver{Float32}(kbb1=1.0f-4, kbb2=1.0f-4,
        luminosity_scale=1.0f0, grid=(16, 16), green_cache=false, slicing=sl)
    c32a, c32b = mkbeam(Float32), mkbeam(Float32)
    @test lum32 isa Float32 && collide!(mkgpic32(), c32a, c32b, CPUThreadsBackend) === lum32
    @test all(coordinate_arrays(c32a.rep) .== coordinate_arrays(b32a.rep)) &&
          all(coordinate_arrays(c32b.rep) .== coordinate_arrays(b32b.rep))
    @test isapprox(lum32, lum64; rtol=1.0e-5)
    @test all(all(isfinite, a) for a in coordinate_arrays(b32a.rep))
    @test all(all(isfinite, a) for a in coordinate_arrays(b32b.rep))
end
@testset "The luminosity of Float32 beams is a Float32 overlap on every CPU grid solver, the Float64 run's on the same coordinates widened at the Float32 class (the owner's rule of 2026-12-07, superseding plan step 6's R2-1)" begin
    # Plan step 6's review (lead R2-1) kept the luminosity scale unconverted so that Float32 beams under the
    # default (Float64) solver's stated scale kept a Float64 overlap: at ONE slice (identical beams: no virtual
    # drift, the overlap read before any kick) 0.0 relative from the same coordinates widened, and a scale of 1e40
    # finite. The owner's rule of 2026-12-07 supersedes it (docs/HANDOFF.md section 8, answer 1.1: "a user of
    # Float32 beams wants speed, so a Float64 luminosity makes no sense"): the untyped solver is rebuilt in the
    # beams' type, its luminosity_scale converted with its other values, so the overlap of Float32 beams is a
    # Float32 overlap on every route and the luminosity a Float32. On this fixture it is the Float64 run's at the
    # Float32 class: measured on plan step 7's tree (unit SS) 4.81e-7 relative for all four (PIC, Gaussian-PIC,
    # spectral 6D and transverse: the same Float32 overlap value, 1.02264406e12; d50fb93's Float32 overlap measured
    # 4.8e-7 on this fixture too), held at 1e-6 (8.4 eps(Float32), twice the measurement; deterministic CPU arithmetic);
    # plan step 6 measured the Float32 overlap 5.0e-7 to 5.1e-6 from the widened coordinates at 4000 to 100,000
    # particles and grids 32 to 256. A stated scale Float32 cannot hold is refused by name (the conversion's check)
    # rather than run as Inf.
    O = Octopus
    mkbeam(T) = begin
        s(scale, phase) = T.(Float32[Float32(scale * sin(0.7 * i + phase)) for i in 1:64])
        rep = Phase6DRep(s(1.0e-4, 0.0), s(1.0e-5, 0.3), s(1.0e-4, 0.9),
                         s(1.0e-5, 1.2), s(1.0e-2, 2.0), s(1.0e-4, 2.5))
        Beam(rep, CPUThreadsBackend; npart=64)
    end
    sl = LongitudinalSlicing(nslices=1, method=:equal_count)
    families = (
        (:pic, k -> PICPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=k, grid=(16, 16),
                                     green_cache=false, slicing=sl)),
        (:gaussian_pic, k -> GaussianPICPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=k, grid=(16, 16),
                                                      green_cache=false, slicing=sl)),
        (:spectral_6d, k -> SpectralPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=k, grid=(16, 16),
                                                  slicing=sl)),
        (:spectral_transverse, k -> SpectralPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=k,
                                                          grid=(16, 16), slicing=sl, longitudinal_kick=false)))
    quiet(f) = with_logger(f, NullLogger())     # the spectral box clips this tiny fixture's charge, by design
    for (family, mk) in families
        l32 = quiet(() -> collide!(mk(1.0), mkbeam(Float32), mkbeam(Float32), CPUThreadsBackend))
        l64 = quiet(() -> collide!(mk(1.0), mkbeam(Float64), mkbeam(Float64), CPUThreadsBackend))
        rel = abs(l32 - l64) / abs(l64)
        @testset let family = family, rel = rel
            @test l32 isa Float32 && l64 isa Float64 && isfinite(l32) && rel <= 1.0e-6
            err = try; quiet(() -> collide!(mk(1.0e40), mkbeam(Float32), mkbeam(Float32), CPUThreadsBackend)); nothing
                  catch e; e; end
            @test err isa ArgumentError && occursin("luminosity_scale = 1.0e40 is beyond its range", err.msg)
            @test isfinite(quiet(() -> collide!(mk(1.0e40), mkbeam(Float64), mkbeam(Float64), CPUThreadsBackend)))
        end
    end
    # The pool the task path builds sizes the overlap's buffers in the collide's one type, the beams'.
    pool(solver) = O._pic_cpu_workspace_pool!(Dict{Any,Any}(), :ip, solver, Float32, 1)
    @test eltype(first(pool(PICPoissonSolver{Float32}(kbb1=1.0f-4, kbb2=1.0f-4, luminosity_scale=1.0f0))).luminosity_q1) === Float32
    @test eltype(first(pool(PICPoissonSolver{Float32}())).luminosity_q1) === Float32
    @test O._pic_luminosity_type(PICPoissonSolver{Float32}(luminosity_scale=1.0f0), Float32) === Float32
    # `PICPoissonSolver`'s Precision paragraph states the rule and the Float32 overlap's measured class.
    precision_text = read(joinpath(pkgdir(Octopus), "src", "tasks", "strongstrong", "interface.jl"), String)
    @test occursin("Precision: one numeric type through a collision, the solver's (the owner's\nrules of 2026-12-07 and 2026-12-24)", precision_text) &&
          occursin("Float32 luminosity. On Float32 beams the overlap is therefore a Float32 overlap", precision_text)
end
@testset "Strong-strong shifted moments preserve small spreads" begin
    for T in (Float32, Float64), n in (8, 8192)
        offset = T === Float32 ? T(1.0e4) : T(1.0e8)
        xdev = repeat(T[-1, 1, -1, 1], n ÷ 4)
        pxdev = repeat(T[2, -2, 2, -2], n ÷ 4)
        ydev = repeat(T[-3, 3, -3, 3], n ÷ 4)
        pydev = repeat(T[4, -4, 4, -4], n ÷ 4)
        x = offset .+ xdev
        px = -T(2) * offset .+ pxdev
        y = T(3) * offset .+ ydev
        py = -T(4) * offset .+ pydev
        z = zeros(T, n)
        rep = Phase6DRep(x, px, y, py, z, copy(z))

        slice = Octopus._slice_transverse_moments(
            rep, collect(1:n), false, zero(T), Val(true))
        @test slice.mx ≈ offset
        @test slice.mpx ≈ -T(2) * offset
        @test slice.my ≈ T(3) * offset
        @test slice.mpy ≈ -T(4) * offset
        @test slice.moments.a0 ≈ T(1)
        @test slice.moments.b0 ≈ T(3)
        @test slice.moments.d0 ≈ T(9)
        @test slice.moments.bxx ≈ -T(2)
        @test slice.moments.bxpy ≈ -T(4)
        @test slice.moments.bypx ≈ -T(6)
        @test slice.moments.bypy ≈ -T(12)
        @test slice.moments.qxx ≈ T(4)
        @test slice.moments.qxy ≈ T(8)
        @test slice.moments.qyy ≈ T(16)

        gpic = Octopus._gpic_source_moments((x=x, px=px, y=y, py=py))
        @test gpic.mx ≈ offset
        @test gpic.varx ≈ T(1)
        @test gpic.cxpx ≈ -T(2)
        @test gpic.vary ≈ T(9)
        @test gpic.cxy ≈ T(3)
        @test gpic.cxpy ≈ -T(4)
        @test gpic.cypx ≈ -T(6)
        @test gpic.cpxpy ≈ T(8)

        origin = x[1]
        dx = x .- origin
        extent = Octopus._pic_axis_extent(
            :sigma, minimum(x), maximum(x), origin, sum(dx), sum(abs2, dx), n, T(2))
        @test extent[1] ≈ offset - T(2)
        @test extent[2] ≈ offset + T(2)
    end
end
@testset "The gpic cross-plane gate skips work without moving a bit" begin
    # 2026-08-05_b audit, U10-3. `_gpic_source_moments` accumulated all 14
    # sums unconditionally, including the four cross-plane ones that are
    # provably unreachable under the default coupling_tol = Inf
    # (`_gpic_control_variate_mode` short-circuits on isfinite before reading
    # bL.rxy) — a measured 26-33% overhead on the moment loop the CUDA twin
    # never paid, since it already selects 14-vs-10 device slots. The CPU now
    # gates on the same isfinite switch.
    #
    # The gate is a runtime Bool and NOT a Val, and this testset is why: a
    # Val parameter compiled second specializations of the moment loop and
    # the boundary, LLVM contracted their shared FMA-shaped arithmetic
    # differently, and mom.varx / bR.sigx came out 1 ulp apart from
    # bit-identical inputs — 1-ulp kick differences on ~27% of particles that
    # no read-the-code argument predicted. The end-to-end == below is the pin
    # that caught it.
    set_global_rng!(seed=33, method=:philox)
    let n = 20_000
        src = (x=randn(n) .* 1e-4, px=randn(n) .* 1e-5,
               y=randn(n) .* 1e-5, py=randn(n) .* 1e-6)
        mt = Octopus._gpic_source_moments(src)
        mg = Octopus._gpic_source_moments(src, false)
        for k in (:n, :mx, :mpx, :varx, :cxpx, :varpx, :my, :mpy, :vary, :cypy, :varpy)
            @test getproperty(mt, k) === getproperty(mg, k)
        end
        @test mg.cxy === 0.0 && mg.cpxpy === 0.0
        @test mt.cpxpy !== 0.0    # anti-vacuity: the full path computed them
    end
    mkb(rng_id, q, m, E) = begin
        Beam(10_000, Octopus.CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.7),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
            rng_id=rng_id, charge=q, mc2=m, E0=E, npart=1.0e11)
    end
    runtol(tol) = begin
        set_global_rng!(seed=97, method=:philox)
        e = mkb(1, -1.0, EMASS_EV, 10.0e9)
        p = mkb(2, 1.0, PMASS_EV, 275.0e9)
        g = GaussianPICPoissonSolver(; grid=(32, 32), luminosity_scale=1.0,
            kbb1=1.0e-6, kbb2=1.0e-6, coupling_tol=tol,
            slicing=LongitudinalSlicing(nslices=3, method=:normal_quantile))
        lum = collide!(g, e, p, Octopus.CPUThreadsBackend)
        (lum, e, p)
    end
    # Inf takes the gated path; a huge finite tolerance takes the ungated
    # path but still resolves :uncoupled — so every observable must be
    # BIT-identical between the two.
    lumI, eI, pI = runtol(Inf)
    lumF, eF, pF = runtol(1.0e9)
    @test lumI == lumF
    @test eI.rep.px == eF.rep.px && eI.rep.py == eF.rep.py
    @test eI.rep.x == eF.rep.x && eI.rep.pz == eF.rep.pz
    @test pI.rep.px == pF.rep.px && pI.rep.py == pF.rep.py
end
@testset "GaussianPIC solver construction and metadata" begin
    s = GaussianPICPoissonSolver(grid=(64, 64))
    @test s.margin_sigma == 5.0
    @test s.neutralize
    @test s.coupling_tol == Inf
    @test s.pic isa PICPoissonSolver
    sch = solver_option_schema(GaussianPICPoissonSolver)
    @test :margin_sigma in keys(sch)
    @test :neutralize in keys(sch)
    @test :coupling_tol in keys(sch)
    @test :grid in keys(sch)                       # PIC options are inherited
    @test solver_configuration(s).margin_sigma == 5.0
    @test GaussianPICPoissonSolver in build_registry().solvers
    @test_throws ArgumentError GaussianPICPoissonSolver(margin_sigma=-1.0)
    @test_throws ArgumentError GaussianPICPoissonSolver(coupling_tol=-1.0)
    # invalid PIC options are still rejected through the embedded solver
    @test_throws ArgumentError GaussianPICPoissonSolver(deposit_method=:BAD)
end
@testset "Zero-width GaussianPIC slice remains finite" begin
    n = 16
    x = collect(range(-1.0e-3, 1.0e-3; length=n))
    y = reverse(copy(x))
    beam1 = test_beam(Phase6DRep(copy(x), zeros(n), copy(y), zeros(n), zeros(n), zeros(n)))
    beam2 = test_beam(Phase6DRep(copy(y), zeros(n), copy(x), zeros(n), zeros(n), zeros(n)))
    solver = GaussianPICPoissonSolver(
        kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
        grid=(16, 16), green_cache=false, longitudinal_kick=true,
        slicing=LongitudinalSlicing(nslices=1, method=:equal_count),
    )
    luminosity = collide!(solver, beam1, beam2, CPUThreadsBackend)
    @test isfinite(luminosity)
    @test all(array -> all(isfinite, array), coordinate_arrays(beam1))
    @test all(array -> all(isfinite, array), coordinate_arrays(beam2))
end
@testset "Rank-deficient GaussianPIC reference falls back to PIC" begin
    # A line distribution has positive RMS in both x and y, so marginal-width
    # checks alone accept it, but its conditional Gaussian has zero variance.
    # The precision-derived rank test must reject both exact and numerically
    # unresolved conditional covariances.
    for T in (Float32, Float64)
        @test !Octopus._gpic_coupled_covariance_resolved(
            one(T), one(T), one(T))
        @test !Octopus._gpic_coupled_covariance_resolved(
            one(T), prevfloat(one(T)), one(T))
        resolved_rho = one(T) - T(2) * sqrt(eps(T))
        @test Octopus._gpic_coupled_covariance_resolved(
            one(T), resolved_rho, one(T))
    end

    n = 64
    x1 = collect(range(-1.0e-3, 1.0e-3; length=n))
    x2 = reverse(copy(x1))
    line_beam(x, slope) = test_beam(Phase6DRep(
        copy(x), zeros(n), slope .* x, zeros(n), zeros(n), zeros(n)))
    initial1 = line_beam(x1, 0.75)
    initial2 = line_beam(x2, -1.25)
    slicing = LongitudinalSlicing(nslices=1, method=:equal_count)
    common = (
        kbb1=1.0e-4, kbb2=-8.0e-5, luminosity_scale=1.0,
        grid=(16, 16), green_cache=false, longitudinal_kick=true,
        slicing=slicing,
    )
    pic1, pic2 = deepcopy(initial1), deepcopy(initial2)
    luminosity_pic = collide!(
        PICPoissonSolver(; common...), pic1, pic2, CPUThreadsBackend)
    for method in Octopus._GAUSSIAN_FIELDS
        gpic1, gpic2 = deepcopy(initial1), deepcopy(initial2)
        luminosity_gpic = collide!(
            GaussianPICPoissonSolver(; common..., coupling_tol=0.0, field_evaluator=method),
            gpic1, gpic2, CPUThreadsBackend)

        # CPU fallback directly invokes the embedded ordinary-PIC interaction, so
        # equality here also verifies the longitudinal-kick route.
        @test luminosity_gpic == luminosity_pic
        for (expected, actual) in zip(
                coordinate_arrays(pic1), coordinate_arrays(gpic1))
            @test actual == expected
        end
        for (expected, actual) in zip(
                coordinate_arrays(pic2), coordinate_arrays(gpic2))
            @test actual == expected
        end
    end
end
@testset "GaussianPIC beats PIC toward the soft-Gaussian kick" begin
    rms(v) = sqrt(sum(abs2, v) / length(v))
    function round_pair()
        set_global_rng!(seed=11, method=:philox)
        e = Beam(8000, CPUThreadsBackend, Float64;
            beta=(1.0, 1.0, 10.0), alpha=(0.0, 0.0, 0.0), emit=(1.0e-4, 1.0e-4, 1.0e-2) .^ 2 ./ (1.0, 1.0, 10.0),
            cutoff=5.0, rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        p = Beam(8000, CPUThreadsBackend, Float64;
            beta=(1.0, 1.0, 10.0), alpha=(0.0, 0.0, 0.0), emit=(1.0e-4, 1.0e-4, 1.0e-2) .^ 2 ./ (1.0, 1.0, 10.0),
            cutoff=5.0, rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=1.7e11)
        return e, p
    end
    sl = LongitudinalSlicing(nslices=1, method=:normal_quantile, center_position=:centroid)
    e0, _ = round_pair()
    px0 = copy(e0.rep.px)                       # identical initial px across solvers
    # Analytic Bassetti-Erskine reference kick (soft-Gaussian solver).
    eg, pg = round_pair()
    collide!(GaussianPoissonSolver(slicing=sl, longitudinal_kick=false), eg, pg, CPUThreadsBackend)
    kick_ref = eg.rep.px .- px0
    coarse = (48, 48)
    eh, ph = round_pair()
    collide!(GaussianPICPoissonSolver(slicing=sl, grid=coarse, green_cache=false,
                                      longitudinal_kick=false), eh, ph, CPUThreadsBackend)
    kick_h = eh.rep.px .- px0
    ep, pp = round_pair()
    collide!(PICPoissonSolver(slicing=sl, grid=coarse, green_cache=false,
                              longitudinal_kick=false), ep, pp, CPUThreadsBackend)
    kick_p = ep.rep.px .- px0
    err_h = rms(kick_h .- kick_ref) / rms(kick_ref)
    err_p = rms(kick_p .- kick_ref) / rms(kick_ref)
    # Hybrid reproduces the analytic kick to a few percent and, at a coarse grid,
    # beats PIC. The per-particle margin is modest because macroparticle shot noise
    # (identical for both) dominates the single-turn kick error; the large win is in
    # the systematic/coherent field (see validation/gaussian_pic_field_validation.jl).
    @test err_h < 0.03
    @test err_h < 0.95 * err_p
end
@testset "Spectral solver reproduces soft-Gaussian kick" begin
    rms(v) = sqrt(sum(abs2, v) / length(v))
    function round_pair()
        set_global_rng!(seed=7, method=:philox)
        e = Beam(8000, CPUThreadsBackend, Float64;
            beta=(1.0, 1.0, 10.0), alpha=(0.0, 0.0, 0.0), emit=(1.0e-4, 1.0e-4, 1.0e-2) .^ 2 ./ (1.0, 1.0, 10.0),
            cutoff=5.0, rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        p = Beam(8000, CPUThreadsBackend, Float64;
            beta=(1.0, 1.0, 10.0), alpha=(0.0, 0.0, 0.0), emit=(1.0e-4, 1.0e-4, 1.0e-2) .^ 2 ./ (1.0, 1.0, 10.0),
            cutoff=5.0, rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=1.7e11)
        return e, p
    end
    sl = LongitudinalSlicing(nslices=1, method=:normal_quantile, center_position=:centroid)
    e0, p0 = round_pair()
    px0 = copy(e0.rep.px)
    py0 = copy(p0.rep.py)
    eg, pg = round_pair()
    collide!(GaussianPoissonSolver(slicing=sl, longitudinal_kick=false), eg, pg, CPUThreadsBackend)
    kick_e_ref = eg.rep.px .- px0
    kick_p_ref = pg.rep.py .- py0
    # Both spectral variants reproduce the analytic Bassetti-Erskine kick (physical
    # kbb convention identical to GaussianPoissonSolver); the residual is the
    # deposition/mode-truncation shape error. Compare the per-particle KICK, not
    # final momenta: the proton-side kick is only ~5% of the intrinsic momentum
    # spread, so an rms-of-final-momenta ratio passed with the kick zeroed,
    # doubled, or sign-flipped (measured ratios 0.998 / 1.004 / 0.999 against
    # atol=0.03), and the electron side was blind to a sign flip (0.989). Against
    # the kick itself those same mutations give relative errors 1.0 / 0.96 / 2.0
    # on both beams, while the real residual is 0.017-0.027.
    for (method, grid) in ((:grid, (128, 128)), (:grid_free, (48, 48)))
        es, ps = round_pair()
        collide!(SpectralPoissonSolver(slicing=sl, method=method, grid=grid,
                                       domain_factor=16.0, longitudinal_kick=false),
                 es, ps, CPUThreadsBackend)
        kick_e = es.rep.px .- px0
        kick_p = ps.rep.py .- py0
        @test rms(kick_e .- kick_e_ref) / rms(kick_e_ref) < 0.05
        @test rms(kick_p .- kick_p_ref) / rms(kick_p_ref) < 0.05
    end
end
@testset "Spectral CPU workspaces are reentrant" begin
    lease1 = Octopus._acquire_spectral_grid_ws_pool(16, 24, 2)
    lease2 = Octopus._acquire_spectral_grid_ws_pool(16, 24, 2)
    try
        @test lease1 !== lease2
        @test all(lease1.workspaces[i] !== lease2.workspaces[i] for i in 1:2)
    finally
        Octopus._release_spectral_grid_ws_pool!(lease1)
        Octopus._release_spectral_grid_ws_pool!(lease2)
    end
    @test Octopus._spectral_grid_ws(8, 12) !==
          Octopus._spectral_grid_ws(8, 12)

    n = 768
    phase = range(0.0, 2pi; length=n + 1)[1:n]
    arrays1 = (
        1.0e-4 .* sin.(phase), 1.3e-4 .* cos.(2 .* phase),
        0.8e-4 .* cos.(phase), 1.1e-4 .* sin.(2 .* phase),
        collect(range(-7.0e-3, 7.0e-3; length=n)),
        4.0e-4 .* cos.(3 .* phase),
    )
    arrays2 = Tuple(reverse(copy(array)) for array in arrays1)
    pair() = (
        test_beam(Phase6DRep((copy(array) for array in arrays1)...)),
        test_beam(Phase6DRep((copy(array) for array in arrays2)...)),
    )
    solver = SpectralPoissonSolver(
        kbb1=1.0e-7, kbb2=-8.0e-8, luminosity_scale=1.0,
        grid=(24, 40), domain_factor=12.0, longitudinal_kick=true,
        slicing=LongitudinalSlicing(nslices=3, method=:equal_count),
    )
    expected1, expected2 = pair()
    expected_luminosity = collide!(
        solver, expected1, expected2, CPUThreadsBackend)
    actual1a, actual1b = pair()
    actual2a, actual2b = pair()
    # Best-effort overlap: the spawned pair exercises concurrent leases only
    # if the scheduler interleaves them — at nthreads() == 1 they serialize
    # and would pass with a shared-workspace defect present (2026-08-05
    # audit, U17-6). The deterministic variant below carries the claim.
    task1 = Threads.@spawn collide!(
        solver, actual1a, actual1b, CPUThreadsBackend)
    task2 = Threads.@spawn collide!(
        solver, actual2a, actual2b, CPUThreadsBackend)
    luminosity1, luminosity2 = fetch(task1), fetch(task2)
    for (actual_a, actual_b) in (
            (actual1a, actual1b), (actual2a, actual2b))
        for (expected, actual) in (
                (expected1, actual_a), (expected2, actual_b))
            for (reference, candidate) in zip(
                    coordinate_arrays(expected), coordinate_arrays(actual))
                @test candidate ≈ reference rtol=2.0e-13 atol=2.0e-18
            end
        end
    end
    @test luminosity1 ≈ expected_luminosity rtol=2.0e-13
    @test luminosity2 ≈ expected_luminosity rtol=2.0e-13

    # Deterministic reentrancy: hold a lease of the same workspace size for
    # the whole collide, forcing it onto a SECOND pool workspace on every
    # schedule, single-threaded included — no scheduler cooperation needed.
    held_lease = Octopus._acquire_spectral_grid_ws_pool(24, 40, 1)
    try
        held1, held2 = pair()
        held_luminosity = collide!(solver, held1, held2, CPUThreadsBackend)
        for (expected, actual) in ((expected1, held1), (expected2, held2))
            for (reference, candidate) in zip(
                    coordinate_arrays(expected), coordinate_arrays(actual))
                @test candidate ≈ reference rtol=2.0e-13 atol=2.0e-18
            end
        end
        @test held_luminosity ≈ expected_luminosity rtol=2.0e-13
    finally
        Octopus._release_spectral_grid_ws_pool!(held_lease)
    end
end
@testset "PIC field_derivative flag" begin
    # The option must (a) default to the historical second-order stencil
    # bit-for-bit, (b) actually reach the runtime consumer when set to :fourth,
    # and (c) reduce the field error against the exact Bassetti-Erskine kick.
    mkpair() = begin
        set_global_rng!(seed=77, method=:philox)
        e = Beam(6000, CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.0),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.0), cutoff=5.0,
            rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        p = Beam(6000, CPUThreadsBackend, Float64; beta=(0.8, 0.072, 90.0),
            alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0,
            rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
        return e, p
    end
    sl = LongitudinalSlicing(nslices=3, method=:normal_quantile, center_position=:centroid)
    run(; kw...) = begin
        e, p = mkpair()
        lum = collide!(PICPoissonSolver(; slicing=sl, grid=(64, 64), kw...), e, p, CPUThreadsBackend)
        (lum, vcat(coordinate_arrays(e)...), vcat(coordinate_arrays(p)...))
    end
    l_def, e_def, p_def = run()
    l_2nd, e_2nd, p_2nd = run(field_derivative=:second)
    l_4th, e_4th, p_4th = run(field_derivative=:fourth)
    @test e_def == e_2nd && p_def == p_2nd && l_def == l_2nd   # (a) default unchanged
    @test e_def != e_4th                                        # (b) reaches consumer
    @test all(isfinite, e_4th) && all(isfinite, p_4th)
    @test isapprox(l_4th, l_def; rtol=1e-3)                     # same physics, better derivative
    @test PICPoissonSolver(field_derivative=:fourth).field_derivative === :fourth
    @test_throws ArgumentError PICPoissonSolver(field_derivative=:sixth)
    @test GaussianPICPoissonSolver(field_derivative=:fourth).pic.field_derivative === :fourth

    # (c) accuracy: deterministic Gaussian quantile source, field vs exact BE.
    sig = 2.0e-3; n = 200
    u = ((1:n) .- 0.5) ./ n
    q = sqrt(2.0) .* Octopus.inverse_erf.(2 .* u .- 1)
    sx = Float64[]; sy = Float64[]
    for a in q, b in q; push!(sx, sig * a); push!(sy, sig * b); end
    xg = collect(range(-2sig, 2sig; length=41))
    errs = Dict{Symbol,Float64}()
    for fd in (:second, :fourth)
        solver = PICPoissonSolver(; grid=(64, 64), deposit_method=:CIC,
                                  green_type=:integrated, field_derivative=fd)
        sg, fg = Octopus._pic_interaction_grids(solver,
            minimum(sx), maximum(sx), minimum(sy), maximum(sy),
            minimum(xg), maximum(xg), minimum(xg), maximum(xg))
        hx = sg.width / 63; hy = sg.height / 63
        Q = zeros(128, 128)
        Octopus._pic_deposit!(Q, :CIC, sx, sy, sg.x0, sg.y0, hx, hy, 64, 64)
        gf = Octopus._pic_green_fft(solver, Float64, sg, fg)
        sp = ComplexF64.(Q); Octopus.FFTW.fft!(sp); sp .*= gf; Octopus.FFTW.ifft!(sp)
        phi = real.(sp[1:64, 1:64])
        Ex, Ey = Octopus._pic_field(phi, hx, hy, Octopus._pic_fourth_order(solver))
        ns = length(sx); e = Float64[]; nrm = Float64[]
        for y in xg, x in xg
            ekx, eky = gaussian_beambeam_kick(sig, sig, x, y)
            ax, ay, _ = Octopus._pic_interpolate_kick(solver, fg, x, y, phi, Ex, Ey, phi, Ex, Ey, 1.0, 0.0)
            push!(e, hypot(2ax / ns - ekx, 2ay / ns - eky)); push!(nrm, hypot(ekx, eky))
        end
        sort!(e)
        med = isodd(length(e)) ? e[(length(e) + 1) ÷ 2] :
              0.5 * (e[length(e) ÷ 2] + e[length(e) ÷ 2 + 1])
        errs[fd] = med / maximum(nrm)
    end
    @test errs[:fourth] < errs[:second]          # fourth order is more accurate
    @test errs[:fourth] < 0.75 * errs[:second]   # measured gain is ~1.6x
end
@testset "PIC slice_interpolation flag" begin
    # Three-node longitudinal reconstruction. The option must (a) default to the
    # historical two-node scheme bit-for-bit, (b) reach the runtime consumer when
    # set to :quadratic, (c) preserve the physics, (d) satisfy the interpolation
    # identities the derivation relies on, and (e) be refused rather than silently
    # ignored by paths that do not implement it.
    # Theory: docs/theory/slice_longitudinal_interpolation.md.
    mkpair() = begin
        set_global_rng!(seed=91, method=:philox)
        e = Beam(6000, CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.0),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.0), cutoff=5.0,
            rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        p = Beam(6000, CPUThreadsBackend, Float64; beta=(0.8, 0.072, 90.0),
            alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0,
            rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
        return e, p
    end
    sl = LongitudinalSlicing(nslices=3, method=:normal_quantile, center_position=:centroid)
    run(; kw...) = begin
        e, p = mkpair()
        lum = collide!(PICPoissonSolver(; slicing=sl, grid=(64, 64), kw...), e, p, CPUThreadsBackend)
        (lum, vcat(coordinate_arrays(e)...), vcat(coordinate_arrays(p)...))
    end
    l_def, e_def, p_def = run()
    l_lin, e_lin, p_lin = run(slice_interpolation=:linear)
    l_quad, e_quad, p_quad = run(slice_interpolation=:quadratic)
    @test e_def == e_lin && p_def == p_lin && l_def == l_lin   # (a) default unchanged
    @test e_def != e_quad && p_def != p_quad                    # (b) reaches consumer
    @test all(isfinite, e_quad) && all(isfinite, p_quad)
    @test isapprox(l_quad, l_def; rtol=1e-3)                    # (c) same physics
    @test PICPoissonSolver(slice_interpolation=:quadratic).slice_interpolation === :quadratic
    @test PICPoissonSolver().slice_interpolation === :linear
    @test_throws ArgumentError PICPoissonSolver(slice_interpolation=:cubic)
    @test GaussianPICPoissonSolver(slice_interpolation=:quadratic).pic.slice_interpolation === :quadratic

    # (d) interpolation identities, observed at the kernel boundary.
    solver = PICPoissonSolver(; grid=(8, 8), deposit_method=:CIC)
    sg, fg = Octopus._pic_interaction_grids(solver, -1.0, 1.0, -1.0, 1.0, -1.0, 1.0, -1.0, 1.0)
    rng_vals(k) = [sin(k * i + 0.3 * j) for i in 1:8, j in 1:8]
    phiL, ExL, EyL = rng_vals(1.0), rng_vals(1.1), rng_vals(1.2)
    phiM, ExM, EyM = rng_vals(2.0), rng_vals(2.1), rng_vals(2.2)
    phiR, ExR, EyR = rng_vals(3.0), rng_vals(3.1), rng_vals(3.2)
    quad(t) = Octopus._pic_interpolate_kick_quadratic(solver, fg, 0.13, -0.07,
        phiL, ExL, EyL, phiM, ExM, EyM, phiR, ExR, EyR, t)
    lin(zL) = Octopus._pic_interpolate_kick(solver, fg, 0.13, -0.07,
        phiL, ExL, EyL, phiR, ExR, EyR, zL, 1.0 - zL)

    # Endpoint collapse: at t=0 and t=1 only the boundary node contributes, which
    # is what keeps the transverse kick continuous across a shared slice boundary.
    @test all(isapprox.(quad(0.0)[1:2], lin(1.0)[1:2]; rtol=1e-12))
    @test all(isapprox.(quad(1.0)[1:2], lin(0.0)[1:2]; rtol=1e-12))
    # Mid-slice: the quadratic longitudinal kick reduces to the two-node constant.
    @test isapprox(quad(0.5)[3], lin(0.5)[3]; rtol=1e-12)
    # Transverse weights sum to 1: a z-independent field is reproduced exactly.
    flat = ones(8, 8)
    for t in (0.0, 0.25, 0.5, 0.75, 1.0)
        kx, ky, _ = Octopus._pic_interpolate_kick_quadratic(solver, fg, 0.13, -0.07,
            flat, flat, flat, flat, flat, flat, flat, flat, flat, t)
        @test isapprox(kx, 1.0; rtol=1e-12) && isapprox(ky, 1.0; rtol=1e-12)
    end
    # Longitudinal weights sum to 0: the arbitrary additive constant in the mesh
    # potential must cancel exactly, as it does in the two-node form.
    for t in (0.0, 0.25, 0.5, 0.75, 1.0)
        shift = 17.0
        _, _, kz0 = quad(t)
        _, _, kz1 = Octopus._pic_interpolate_kick_quadratic(solver, fg, 0.13, -0.07,
            phiL .+ shift, ExL, EyL, phiM .+ shift, ExM, EyM, phiR .+ shift, ExR, EyR, t)
        @test isapprox(kz0, kz1; atol=1e-12)
    end

    # (e) paths without a three-node implementation must refuse the request.
    let (e, p) = mkpair()
        @test_throws ArgumentError collide!(
            GaussianPICPoissonSolver(; slicing=sl, grid=(64, 64), slice_interpolation=:quadratic),
            e, p, CPUThreadsBackend)
    end

    # (f) the third field plane is allocated lazily: the two-node default must
    # never pay for it, and the three-node path must get a correctly sized one.
    let ws = Octopus._pic_cpu_workspace(Float64, 64, 64)
        @test ws.mid[] === nothing
        gc = Octopus._pic_green_cache(PICPoissonSolver(; slicing=sl, grid=(64, 64)), Float64)
        e, p = mkpair()
        Octopus._pic_collide!(PICPoissonSolver(; slicing=sl, grid=(64, 64)),
                              e, p, nothing, ws, gc)
        @test ws.mid[] === nothing                      # :linear allocated nothing
        e, p = mkpair()
        Octopus._pic_collide!(PICPoissonSolver(; slicing=sl, grid=(64, 64),
                                               slice_interpolation=:quadratic),
                              e, p, nothing, ws, gc)
        @test ws.mid[] isa Octopus._PICFieldWorkspace{Float64}
        @test size(ws.mid[].phi) == (64, 64)
        first_alloc = ws.mid[]
        e, p = mkpair()
        Octopus._pic_collide!(PICPoissonSolver(; slicing=sl, grid=(64, 64),
                                               slice_interpolation=:quadratic),
                              e, p, nothing, ws, gc)
        @test ws.mid[] === first_alloc                  # reused, not reallocated
        # A workspace sized for a different grid must be replaced, not reused.
        @test size(Octopus._pic_mid_field!(ws, 32, 32).phi) == (32, 32)
    end
end
@testset "PIC interaction_grid flag" begin
    # Sharing one interaction mesh across the field slices of a source slice
    # removes the transverse kick jump that per-slice-pair mesh sizing creates.
    # Theory: docs/theory/slice_longitudinal_interpolation.md Section 5.
    mkpair() = begin
        set_global_rng!(seed=53, method=:philox)
        e = Beam(6000, CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.0),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.0), cutoff=5.0,
            rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        p = Beam(6000, CPUThreadsBackend, Float64; beta=(0.8, 0.072, 90.0),
            alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0,
            rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
        return e, p
    end
    sl = LongitudinalSlicing(nslices=4, method=:normal_quantile, center_position=:centroid)
    run(; kw...) = begin
        e, p = mkpair()
        lum = collide!(PICPoissonSolver(; slicing=sl, grid=(64, 64), kw...), e, p, CPUThreadsBackend)
        (lum, vcat(coordinate_arrays(e)...), vcat(coordinate_arrays(p)...))
    end
    l_def, e_def, _ = run()
    l_sp, e_sp, _ = run(interaction_grid=:slice_pair)
    l_ss, e_ss, p_ss = run(interaction_grid=:source_slice)
    @test e_def == e_sp && l_def == l_sp          # default unchanged, bit-for-bit
    @test e_def != e_ss                            # reaches the consumer
    @test all(isfinite, e_ss) && all(isfinite, p_ss)
    @test isapprox(l_ss, l_def; rtol=1e-3)         # same physics
    @test PICPoissonSolver(interaction_grid=:source_slice).interaction_grid === :source_slice
    @test PICPoissonSolver().interaction_grid === :slice_pair
    @test_throws ArgumentError PICPoissonSolver(interaction_grid=:global)

    # The shared mesh must cover every field slice it serves: the union bounds
    # must contain each individual slice's own drifted bounding box.
    e, p = mkpair()
    s1 = Octopus.longitudinal_slices(e.rep, sl)
    s2 = Octopus.longitudinal_slices(p.rep, sl)
    src = Octopus._pic_extract_slice(e.rep, s1.indices[2])
    c = s1.center[2]
    ub = Octopus._pic_union_bounds(src, c, p.rep, s2.indices)
    @test ub !== nothing
    _, fb = ub
    for idx in s2.indices, i in idx
        s = 0.5 * (p.rep.z[i] - c)
        @test fb.xmin <= p.rep.x[i] + s * p.rep.px[i] <= fb.xmax
        @test fb.ymin <= p.rep.y[i] + s * p.rep.py[i] <= fb.ymax
    end

    # Not implemented off the CPU PIC path; must throw rather than be ignored.
    for mode in (:source_slice, :node)
        e2, p2 = mkpair()
        @test_throws ArgumentError collide!(
            GaussianPICPoissonSolver(; slicing=sl, grid=(64, 64), interaction_grid=mode),
            e2, p2, CPUThreadsBackend)
    end

    # --- :node ---------------------------------------------------------------
    # One mesh per interpolation node, shared by the two slices adjacent to it.
    l_nd, e_nd, p_nd = run(interaction_grid=:node)
    @test e_def != e_nd                                   # reaches the consumer
    @test all(isfinite, e_nd) && all(isfinite, p_nd)
    @test isapprox(l_nd, l_def; rtol=1e-3)                # same physics
    @test PICPoissonSolver(interaction_grid=:node).interaction_grid === :node

    # The defining property: the mesh belonging to a shared node must be one and
    # the same object for both adjacent slices, which is what makes the transverse
    # kick continuous across their common boundary.
    let e3, p3
        e3, p3 = mkpair()
        s1 = Octopus.longitudinal_slices(e3.rep, sl)
        s2 = Octopus.longitudinal_slices(p3.rep, sl)
        src = Octopus._pic_extract_slice(e3.rep, s1.indices[2])
        cache = Dict{Int,Any}()
        get_node(b) = Octopus._pic_node_grid!(cache, PICPoissonSolver(; slicing=sl, grid=(64, 64)),
            Float64, src, s1.center[2], p3.rep, s2.indices, s2.boundary, b)
        # The `continue` below used to be unguarded, and 18,036 of this
        # testset's 30,053 assertions live inside it. If `_pic_node_grid!` ever
        # started returning `nothing` -- an empty-slice guard, a changed
        # memoization key, a different slicing default -- every one of them
        # would disappear and the testset would still pass on its outer 17.
        # The neighbouring union-bounds block asserts `ub !== nothing` before
        # consuming it; this one did not (2026-08-05_b audit, U19-5).
        @test length(s2.boundary) - 2 == 3                 # the loop has a body
        materialised = 0
        for b in 2:length(s2.boundary)-1
            gb = get_node(b)
            @test gb !== nothing
            gb === nothing && continue
            materialised += 1
            @test get_node(b) === gb                       # memoized, identical object
            # node b's mesh must contain both adjacent slices' drifted particles
            nx = 64
            hx = gb.field_grid.width / (nx - 1)
            hy = gb.field_grid.height / (nx - 1)
            for adj in (b - 1, b), i in s2.indices[adj]
                sh = 0.5 * (p3.rep.z[i] - s1.center[2])
                xv = p3.rep.x[i] + sh * p3.rep.px[i]
                yv = p3.rep.y[i] + sh * p3.rep.py[i]
                @test gb.field_grid.x0 <= xv <= gb.field_grid.x0 + gb.field_grid.width
                @test gb.field_grid.y0 <= yv <= gb.field_grid.y0 + gb.field_grid.height
            end
        end
        @test materialised == 3                            # all three nodes ran
        # 2026-10-18 audit F-16 (U4-4): a node the cache did not hold came back
        # as `nothing`, and the pair loop then skipped the whole pair silently
        # (no kick, no luminosity, no warning) where its sibling check two lines
        # earlier is a loud invariant violation. The lookup now throws by name,
        # and the pair loop has no `nothing` left to skip on.
        @test_throws ErrorException get_node(length(s2.boundary) + 1)
    end
end
@testset "PIC grid_extent, grid_quantize and out-of-range deposition" begin
    # Phase 1-3 of the grid-determination program. Theory:
    # docs/theory/slice_longitudinal_interpolation.md Section 5.
    mkpair() = begin
        set_global_rng!(seed=64, method=:philox)
        e = Beam(6000, CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.0),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.0), cutoff=5.0,
            rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        p = Beam(6000, CPUThreadsBackend, Float64; beta=(0.8, 0.072, 90.0),
            alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0,
            rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
        return e, p
    end
    sl = LongitudinalSlicing(nslices=5, method=:normal_quantile)
    run(; kw...) = begin
        e, p = mkpair()
        lum = collide!(PICPoissonSolver(; slicing=sl, grid=(64, 64), kw...), e, p, CPUThreadsBackend)
        (lum, vcat(coordinate_arrays(e)...))
    end

    # (a) out-of-range and non-finite contribute NOTHING. Previously the index was
    # clamped while the weight was kept, smearing full charge onto the boundary
    # cell; and floor(Int, NaN) threw from inside the kernel.
    for u in (-2.0, 70.0, NaN, Inf, -Inf)
        _, wc = Octopus._pic_cic_weights(u, 64)
        _, wt = Octopus._pic_tsc_weights(u, 64)
        @test sum(wc) == 0.0
        @test sum(wt) == 0.0
    end
    @test sum(Octopus._pic_cic_weights(5.3, 64)[2]) ≈ 1.0
    @test sum(Octopus._pic_tsc_weights(5.3, 64)[2]) ≈ 1.0
    let Q = zeros(128, 128)
        # grid spans u in [0,63]: x in [-1e-3, -3.7e-4]. One of three is in range.
        Octopus._pic_deposit!(Q, :CIC, [-5.0e-4, NaN, -6.0e-4], [-5.0e-4, -5.0e-4, NaN],
                              -1.0e-3, -1.0e-3, 1.0e-5, 1.0e-5, 64, 64)
        @test all(isfinite, Q)
        @test isapprox(sum(Q), 1.0; atol=1e-12)     # NaN particles dropped, not smeared
    end

    # (a') the in-range top edge u == n-1 keeps its charge ON the boundary node.
    # The clamp used to move base inward while f was still computed from
    # floor(u), giving weights (1, 0) one cell inward — measured charge centre
    # of mass 3.0 for a particle AT u = 4 on a 5-node axis. The fraction is now
    # measured from the clamped base: weights (0, 1), centre of mass 4.0, and
    # interior weights are bit-identical (2026-08-05 audit, U5-7; the CUDA
    # `_cuda_pic_cic_weights` carries the same fix).
    for n in (5, 16, 64)
        @test Octopus._pic_cic_weights(float(n - 1), n) == (n - 1, (0.0, 1.0))
    end
    let Q = zeros(5, 5)
        Octopus._pic_deposit_serial!(Q, :CIC, [4.0], [4.0], 0.0, 0.0, 1.0, 1.0, 5, 5)
        @test sum(Q) == 1.0
        @test sum(Q[i, j] * (i - 1) for i in 1:5, j in 1:5) == 4.0
        @test Q[5, 5] == 1.0
    end
    @test Octopus._pic_cic_weights(2.25, 5) == (3, (0.75, 0.25))  # interior unchanged

    # (b) defaults bit-compatible
    l_def, e_def = run()
    l_ex, e_ex = run(grid_extent=:extrema, grid_quantize=0.0)
    @test e_def == e_ex && l_def == l_ex

    # (c) both options reach the consumer and preserve the physics
    for kw in ((; grid_extent=:sigma), (; grid_quantize=0.125),
               (; grid_extent=:sigma, grid_quantize=0.125))
        l, c = run(; kw...)
        @test e_def != c
        @test all(isfinite, c)
        @test isapprox(l, l_def; rtol=5e-3)
    end

    # (d) validation
    @test PICPoissonSolver(grid_extent=:sigma).grid_extent === :sigma
    @test PICPoissonSolver().grid_extent === :extrema
    @test PICPoissonSolver().grid_quantize == 0.0
    @test_throws ArgumentError PICPoissonSolver(grid_extent=:quantile)
    @test_throws ArgumentError PICPoissonSolver(grid_extent_sigma=-1.0)
    @test_throws ArgumentError PICPoissonSolver(grid_quantize=-0.5)

    # (e) :sigma is measurably stabler than :extrema, which is the whole point.
    let e2, p2
        e2, p2 = mkpair()
        sls = Octopus.longitudinal_slices(p2.rep, sl)
        widths(ge) = begin
            w = Float64[]
            for s in eachindex(sls.center)
                idx = sls.indices[s]; isempty(idx) && continue
                origin = p2.rep.x[idx[1]]
                lo, hi = Inf, -Inf; a, b = 0.0, 0.0
                for i in idx
                    v = p2.rep.x[i]
                    d = v - origin
                    lo = min(lo, v); hi = max(hi, v); a += d; b += d * d
                end
                ax = Octopus._pic_axis_extent(
                    ge, lo, hi, origin, a, b, length(idx), 6.0)
                push!(w, ax[2] - ax[1])
            end
            w
        end
        relvar(v) = begin
            m = sum(v) / length(v)
            sqrt(sum((v .- m) .^ 2) / length(v)) / m
        end
        @test relvar(widths(:sigma)) < relvar(widths(:extrema))
    end

    # (f) quantization collapses distinct meshes onto exactly equal values.
    let solver_q, solver_p, e3, p3
        e3, p3 = mkpair()
        s1 = Octopus.longitudinal_slices(e3.rep, sl)
        s2 = Octopus.longitudinal_slices(p3.rep, sl)
        distinct(q) = begin
            solver = PICPoissonSolver(; slicing=sl, grid=(64, 64), grid_extent=:sigma, grid_quantize=q)
            seen = Set{Any}()
            for i in eachindex(s1.center), j in eachindex(s2.center)
                (isempty(s1.indices[i]) || isempty(s2.indices[j])) && continue
                src = Octopus._pic_extract_slice(e3.rep, s1.indices[i]); c = s1.center[i]
                d0 = 0.5 * (c - s2.boundary[j]); d1 = 0.5 * (c - s2.boundary[j + 1])
                xorigin = src.x[1] + src.px[1] * d0
                yorigin = src.y[1] + src.py[1] * d0
                lo, hi = Inf, -Inf; a, b = 0.0, 0.0; n = 0
                ylo, yhi = Inf, -Inf; ya, yb = 0.0, 0.0
                for k in eachindex(src.x), d in (d0, d1)
                    xv = src.x[k] + src.px[k] * d; yv = src.y[k] + src.py[k] * d
                    dx = xv - xorigin; dy = yv - yorigin
                    lo = min(lo, xv); hi = max(hi, xv); a += dx; b += dx * dx
                    ylo = min(ylo, yv); yhi = max(yhi, yv); ya += dy; yb += dy * dy
                    n += 1
                end
                ax = Octopus._pic_axis_extent(
                    :sigma, lo, hi, xorigin, a, b, n, 6.0)
                ay = Octopus._pic_axis_extent(
                    :sigma, ylo, yhi, yorigin, ya, yb, n, 6.0)
                sg, _ = Octopus._pic_interaction_grids(solver, ax[1], ax[2], ay[1], ay[2],
                                                       ax[1], ax[2], ay[1], ay[2])
                push!(seen, (sg.width, sg.height))
            end
            length(seen)
        end
        @test distinct(0.125) < distinct(0.0)
    end
end
@testset "PIC luminosity overlap sums the full deposit extent" begin
    # `_pic_luminosity!` deposits onto (nx+1) x (ny+1) NODE arrays but the
    # overlap sum used to run 1:nx, 1:ny. The luminosity mesh puts particles at
    # u in [0.05, nx-1.05], so a TSC deposit's top-edge stencil reaches node
    # nx+1 (base = floor(u)+1 clamped, stencil base..base+2): that charge was
    # deposited and then excluded — measured 0.26% of a uniform beam's charge,
    # an 8.0e-5 relative luminosity deficit. CIC's stencil never passes node
    # nx, so CIC is bit-identical (2026-08-05 audit, U5-8; the three CUDA
    # overlap sums cover the same full extent).
    n = 200
    x1 = [1.0e-4 * (i - 1) / (n - 1) for i in 1:n]        # uniform: edge-heavy
    y1 = [1.0e-4 * ((i * 7) % n) / n for i in 1:n]
    x2 = copy(x1); y2 = reverse(y1)
    results = Dict{Symbol,Any}()
    for method in Octopus._PIC_DEPOSIT_METHODS      # the solver's own tuple (F-25)
        solver = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, grid=(16, 16),
                                  deposit_method=method)
        nx, ny = Octopus._pic_luminosity_grid(solver)
        q1 = zeros(nx + 1, ny + 1); q2 = zeros(nx + 1, ny + 1)
        lum = Octopus._pic_luminosity!(solver, x1, y1, x2, y2, 1.0, q1, q2)
        excluded = sum(q1[nx + 1, :]) + sum(q1[:, ny + 1]) - q1[nx + 1, ny + 1]
        full = sum(q1 .* q2)
        truncated = full - (sum(q1[nx + 1, :] .* q2[nx + 1, :]) +
                            sum(q1[:, ny + 1] .* q2[:, ny + 1]) -
                            q1[nx + 1, ny + 1] * q2[nx + 1, ny + 1])
        results[method] = (lum=lum, full=full, truncated=truncated, excluded=excluded)
    end
    # CIC provably never reaches the top row/column; TSC measurably does.
    @test results[:CIC].excluded == 0.0
    @test results[:TSC].excluded > 0.4                     # ~0.51 of 200 charges
    # The returned luminosity is built from the FULL overlap sum on both
    # methods: the mesh (hence the hx*hy scale) depends only on the particles,
    # so lum/full must agree across methods — it cannot if either still
    # truncates (the TSC truncation was 8.0e-5 relative, far above this rtol).
    @test isapprox(results[:CIC].lum / results[:CIC].full,
                   results[:TSC].lum / results[:TSC].full; rtol=1e-12)
    # and the recovered TSC charge is the measured 8.0e-5-relative deficit
    @test (results[:TSC].full - results[:TSC].truncated) / results[:TSC].full > 5e-5

    # 2026-08-05_b audit, U6-3: the luminosity deposit calls the WORKSPACE-LESS
    # `_pic_deposit!`, whose threaded branch allocates `_PIC_DEPOSIT_CHUNKS`
    # fresh (nx+1) x (ny+1) matrices per call -- the workspace's own
    # `local_charge` is sized for the INTERACTION mesh and is not usable here.
    # Above the old flat 4096-particle threshold that cost 4.08 MB and 3.05 ms
    # per call at grid 128, against 0 MB and 0.155 ms one particle below it:
    # ~0.9 GB of churn per turn at 15 slices.
    #
    # The mesh-scaled threshold from U6-2 closed this without a second change --
    # it needs 160*(nx+1)*(ny+1) ~ 2.7M particles per slice at grid 128, so the
    # allocating branch is now unreachable at realistic counts. Measured after:
    # 0 MB at every size, and grid 128 at 68k/slice went 13.391 -> 1.345 ms.
    #
    # Pinned by allocation because that is what regressed: a flat threshold
    # coming back would show up here as megabytes, and the bound is loose enough
    # (1 MB against the 4.08 MB defect) not to be brittle.
    let grid = 128, n = 68_000
        ws = Octopus._pic_cpu_workspace(Float64, grid, grid)
        sol = PICPoissonSolver(grid=(grid, grid))
        x1 = [1.0e-4 * sin(0.7i) for i in 1:n]; y1 = [1.0e-5 * sin(0.31i) for i in 1:n]
        x2 = [1.0e-4 * sin(1.1i) for i in 1:n]; y2 = [1.0e-5 * sin(0.53i) for i in 1:n]
        call() = Octopus._pic_luminosity(sol, x1, y1, x2, y2, 1.0, ws)
        call()                                   # warm
        @test least_allocated(call) < 1_000_000
    end
end
@testset "The CPU PIC workspace sizes its luminosity buffers from the luminosity grid" begin
    # 2026-10-18 audit F-26 (U4-2): `_pic_cpu_workspace` built `luminosity_q1/q2`
    # as (nx+1, ny+1) of the SOLVER grid while `_pic_luminosity` wants
    # `_pic_luminosity_grid(solver) .+ 1`, so any `luminosity_grid` differing
    # from `grid` failed the size check and fell back to the allocating method
    # for every slice pair of every turn, with no receipt (measured 68,336 B per
    # call at (64, 64) against 416 B when the grids matched; 21.6 MiB per
    # 225-pair collide against 6.2). The workspace and the pool now size the
    # buffers from the luminosity grid, and the pool is keyed by it. The
    # allocation bound below is the defect's own size: two fresh
    # (lnx+1) x (lny+1) Float64 grids.
    solver = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, grid=(32, 32), luminosity_grid=(64, 64),
                              slicing=LongitudinalSlicing(nslices=2, method=:equal_count))
    lnx, lny = Octopus._pic_luminosity_grid(solver)
    @test (lnx, lny) == (64, 64)
    pool = Octopus._pic_cpu_workspace_pool!(Dict{Any,Any}(), :ip, solver, Float64, 2)
    @test all(w -> size(w.luminosity_q1) == (lnx + 1, lny + 1), pool)     # was (33, 33)
    # The consumer takes the workspace path: well below two fresh grids.
    n = 300
    x1 = [1.0e-4 * sin(0.7i) for i in 1:n]; y1 = [1.0e-4 * sin(0.31i) for i in 1:n]
    x2 = [1.0e-4 * sin(1.1i) for i in 1:n]; y2 = [1.0e-4 * sin(0.53i) for i in 1:n]
    w = first(pool)
    Octopus._pic_luminosity(solver, x1, y1, x2, y2, 1.0, w)          # compile
    bytes = least_allocated(() -> Octopus._pic_luminosity(solver, x1, y1, x2, y2, 1.0, w))
    @test bytes < 2 * (lnx + 1) * (lny + 1) * sizeof(Float64)            # was 68,336 >= 67,600
    # Two solvers that differ only in the luminosity grid do not share a pool.
    cache = Dict{Any,Any}()
    Octopus._pic_cpu_workspace_pool!(cache, :ip, solver, Float64, 1)
    other = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, grid=(32, 32),
                             slicing=LongitudinalSlicing(nslices=2, method=:equal_count))
    Octopus._pic_cpu_workspace_pool!(cache, :ip, other, Float64, 1)
    @test length(cache) == 2
    # (keyed by the luminosity's type too since plan step 6, R2-1: `_pic_luminosity_type`)
    @test size(first(cache[(:cpu_pic_workspace_pool, :ip, Float64, Float64, (32, 32), (32, 32))]).luminosity_q1) == (33, 33)
    # The constructor states the grid it sizes for.
    ws = Octopus._pic_cpu_workspace(Float64, 32, 32; luminosity_grid=(lnx, lny))
    @test size(ws.luminosity_q1) == (lnx + 1, lny + 1) == size(ws.luminosity_q2)
end
@testset "Strong-strong solver stack: one source per convention, no dead twin" begin
    # 2026-10-18 audit, the strong-strong stack's Minor rows (F-13 to F-25).
    # Each check is a tripwire on a convention that lived in several hand
    # copies, a document that stated a superseded protocol, or a twin nothing
    # executed; the fix moved each to one source, corrected the text, or
    # deleted the twin, and the sweep fails if a copy comes back.
    root = pkgdir(Octopus)
    src_files = String[]
    for (dir, _, files) in walkdir(joinpath(root, "src")), f in files
        endswith(f, ".jl") && push!(src_files, joinpath(dir, f))
    end
    occurrences(needle; files=src_files) = Dict(
        relpath(f, root) => length(findall(needle, read(f, String)))
        for f in files if occursin(needle, read(f, String)))
    pic_family = [joinpath(root, "src", "tasks", "strongstrong", f) for f in
                  ("pic_cpu.jl", "pic_cuda.jl", "pic_cpu_sliced.jl", "gaussian_pic.jl", "gaussian_pic_cuda.jl")]
    # F-25: the PIC deposition methods are ONE tuple, `_PIC_DEPOSIT_METHODS`,
    # read by the solver constructor, `_validate_pic_solver` and the backend
    # contract; the literal appears in src/ once, at the definition.
    @test Octopus._PIC_DEPOSIT_METHODS == (:CIC, :TSC)
    @test occurrences("(:CIC, :TSC)") == Dict("src/tasks/strongstrong/interface.jl" => 1)   # was 3 sites
    @test_throws ArgumentError PICPoissonSolver(deposit_method=:NGP)
    @test_throws ArgumentError PICPoissonSolver(luminosity_deposit_method=:NGP)
    # F-14: the PIC luminosity overlap mesh (`nx - 1.1`, the 0.1-cell widening,
    # the 0.05-cell shift) lives in `_pic_luminosity_mesh` alone; the CUDA
    # routes call it instead of carrying hand copies.
    @test occurrences(" - 1.1)"; files=pic_family) == Dict("src/tasks/strongstrong/pic_cpu.jl" => 2)   # tx, ty; was 8 in 4 functions
    @test occurrences("_pic_luminosity_mesh("; files=pic_family)["src/tasks/strongstrong/pic_cuda.jl"] == 2
    # F-22: the moving-centroid pz term takes the drift's working type at every
    # site, as the weak-strong twins have since fix H (2026-10-16).
    @test isempty(occurrences("0.5 * ((px - px0)"))                                   # the bare literal; was 3 sites
    @test occurrences("oftype(S, 0.5) * ((px - px0)") == Dict(
        "src/tasks/strongstrong/gaussian.jl" => 1, "src/tasks/strongstrong/pic_cuda.jl" => 2,
        "src/elements/strong_beam.jl" => 1, "src/track/strong_beam_track.jl" => 1)
    # F-13, F-15, F-17, F-18: the dead twins are deleted, not kept honest by
    # nothing (CUDA names exist only where the extension loaded; the check is
    # then the deletion's, elsewhere vacuous).
    for name in (:_cuda_pic_solve_field_with_green_fft, :_cuda_pic_bounds_pair_combine,
                 :_cuda_pic_batched_luminosity_enabled, :_cuda_pic_wavefront_luminosity_batched,
                 :_cuda_pic_luminosity_wavefront_kernel!, :_cuda_pic_stack_cached_green_enabled,
                 :_cuda_pic_apply_green_plane!, :_cuda_pic_apply_green_plane_kernel!,
                 :_pic_sliced_migrate_in, :_pic_sliced_migrate_out!)
        @test !isdefined(Octopus, name)
    end
    @test length(methods(Octopus._pic_report_dropped)) == 1        # the pool form; the single-workspace twin is gone
    # F-20, F-23: a documented constructor is the constructor -- the signature
    # block names every keyword the struct takes.
    sig(doc) = first(split(string(doc), "\n\n"))
    @test occursin("luminosity_schedule", sig(@doc GaussianPoissonSolver))
    @test all(f -> occursin(string(f), sig(@doc SymplecticityContract)), fieldnames(SymplecticityContract))
    # F-24: the symplecticity tripwire's message and the guide state the rule
    # the code applies (tracking with `Symplectic6DMap`), not the superseded
    # declaration rule.
    @test !occursin("kinds declare SymplecticityContract", read(joinpath(root, "src", "contracts", "Contracts.jl"), String))
    @test !occursin("declare `SymplecticityContract`", read(joinpath(root, "docs", "guides", "contracts_and_analyses.md"), String))
    # F-19: the design note describes the protocol the code runs -- the reduced
    # record goes to the two DIRECTION owners, which tell the members.
    note = read(joinpath(root, "docs", "design", "multi_process_policy.md"), String)
    @test !occursin("every rank involved in the pair", note)
    @test !occursin("each PLANE of the pair", note)
    @test occursin("one per DIRECTION", note)
end
@testset "The luminosity overlap-mesh arithmetic lives in one function per solver family" begin
    # Plan step 4 (owner decision 18): the spectral family carried six hand
    # copies of the luminosity overlap-mesh arithmetic (`nx - 1.1`, the
    # 0.1-cell widening, the 0.05-cell shift) in `spectral.jl`,
    # `spectral_cuda.jl` and `spectral_sliced.jl` -- the F-14 class PIC's
    # `_pic_luminosity_mesh` closed for the PIC family (2026-10-18 audit, fix
    # batch 3 unit E). They now call `_spectral_luminosity_mesh`. The scan is
    # the PARSER's, over every file under src/: the innermost function
    # enclosing each `<expr> - 1.1` (the rule's signature subtraction), so a
    # copy pasted anywhere, in any spelling of the grid variable, names the
    # top-level function that carries it (a local closure is charged to the
    # function defining it). Each mesh function holds two (tx and ty).
    root = pkgdir(Octopus)
    sites = Dict{String,Int}()
    callers = Set{String}()
    function fname_of(sig)
        while sig isa Expr && sig.head in (:where, :(::))
            sig = sig.args[1]
        end
        return sig isa Expr && sig.head === :call ? string(sig.args[1]) : nothing
    end
    function walk(ex, fname)
        ex isa Expr || return nothing
        if ex.head === :function || (ex.head === :(=) && ex.args[1] isa Expr &&
                                     ex.args[1].head in (:call, :where))
            inner = fname_of(ex.args[1])
            (inner !== nothing && startswith(fname, "<top level")) && (fname = inner)
            for a in ex.args[2:end]          # the body; the signature is no call site
                walk(a, fname)
            end
            return nothing
        end
        if ex.head === :call && length(ex.args) == 3 && ex.args[1] === :- &&
           ex.args[3] isa Float64 && ex.args[3] == 1.1
            sites[fname] = get(sites, fname, 0) + 1
        end
        if ex.head === :call && ex.args[1] === :_spectral_luminosity_mesh
            push!(callers, fname)
        end
        for a in ex.args
            walk(a, fname)
        end
        return nothing
    end
    files = String[]
    for (dir, _, fs) in walkdir(joinpath(root, "src")), f in fs
        endswith(f, ".jl") && push!(files, joinpath(dir, f))
    end
    @test length(files) > 50
    for path in files
        parsed = Meta.parseall(read(path, String); filename=path)
        @test !any(a -> a isa Expr && a.head in (:error, :incomplete), parsed.args)
        walk(parsed, "<top level of $(relpath(path, root))>")
    end
    @test sites == Dict("_pic_luminosity_mesh" => 2, "_spectral_luminosity_mesh" => 2)
    # every spectral luminosity route reads the one function: the CPU pair and
    # slice-pair box, the two CUDA pairs (defined where the CUDA extension
    # loads, parsed here either way) and the slice-aligned coordinators of both
    # loops
    @test callers == Set(["_spectral_luminosity_pair", "_spectral_lum_box",
                          "_cuda_spectral_luminosity_pair", "_cuda_spectral_luminosity_idx_snap!",
                          "_spectral_collide_sliced!", "_spectral_collide_dataflow!"])
    # the function is the arithmetic the copies evaluated, in their order
    T = Float64
    m = Octopus._spectral_luminosity_mesh(T, -1.0e-4, -2.0e-5, 3.0e-4, 5.0e-5, 64, 32)
    tx = 3.0e-4 / T(64 - 1.1); ty = 5.0e-5 / T(32 - 1.1)
    @test m == (xmin=-1.0e-4 - T(0.05) * tx, ymin=-2.0e-5 - T(0.05) * ty,
                hx=(3.0e-4 + T(0.1) * tx) / 63, hy=(5.0e-5 + T(0.1) * ty) / 31)
end
@testset "Spectral field absolute normalization is derived, not fitted" begin
    # The spectral field scale must be the DERIVED constant (-2pi for :grid, +4pi
    # for :grid_free), so the beam-beam coupling does not depend on the mesh and
    # refining the grid converges to the correct force. Every other spectral check
    # -- including validation/spectral_poisson_field_validation.jl -- normalizes the
    # residual by a least-squares constant and is therefore BLIND to this error,
    # which is how a fitted scale with a spurious Nx*Ny/((Nx+1)(Ny+1)) factor
    # survived. This test deliberately does NOT remove any fitted constant.
    sig = 1.0e-4
    n1d = 240
    u = ((1:n1d) .- 0.5) ./ n1d
    q = sqrt(2.0) .* Octopus.inverse_erf.(2 .* u .- 1)
    sx = Float64[]; sy = Float64[]
    for a in q, b in q
        push!(sx, a * sig); push!(sy, b * sig)
    end
    fx = Float64[]; fy = Float64[]
    for k in 0:95, r in (0.25, 0.5, 0.75, 1.0)
        th = 2pi * k / 96
        push!(fx, r * sig * cos(th)); push!(fy, r * sig * sin(th))
    end
    exact = [gaussian_beambeam_kick(sig, sig, fx[i], fy[i]) for i in eachindex(fx)]
    Kx = getindex.(exact, 1); Ky = getindex.(exact, 2)
    # least-squares scale that the solver field WOULD need; must already be ~1.
    function needed_scale(Ex, Ey)
        num = sum(Ex .* Kx) + sum(Ey .* Ky)
        den = sum(Ex .* Ex) + sum(Ey .* Ey)
        return num / den
    end
    @test Octopus._SPECTRAL_FIELD_SCALE_GRID ≈ -2pi
    @test Octopus._SPECTRAL_FIELD_SCALE_FREE ≈ 4pi

    L = 16.0 * sig
    # Well-resolved mesh: the required scale must already be 1 to sub-percent.
    # (With the previous fitted constant this was 0.982 -- a 1.8% coupling error.)
    exg, eyg = Octopus._spectral_field_grid(sx, sy, fx, fy, L, L, 511, 511)
    @test isapprox(needed_scale(exg, eyg), 1.0; atol=0.005)

    exf, eyf = Octopus._spectral_field_free(sx, sy, fx, fy, L, L, 48, 48)
    @test isapprox(needed_scale(exf, eyf), 1.0; atol=0.002)

    # The coupling must not depend on the mesh: refining must reduce the required
    # scale correction toward zero, never move it away from 1.
    exg2, eyg2 = Octopus._spectral_field_grid(sx, sy, fx, fy, L, L, 127, 127)
    @test abs(needed_scale(exg, eyg) - 1) < abs(needed_scale(exg2, eyg2) - 1)
end
if _lane_gate("CUDA GaussianPIC coupled subtraction matches CPU")
@testset "CUDA GaussianPIC coupled subtraction matches CPU" begin
    # The coupled branch is implemented on the CPU path and on the default CUDA
    # indexed-wavefront route. This testset uses green_cache=false; the
    # Green cache is covered separately by "CUDA GaussianPIC honours
    # green_cache=true" below.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        mk(pol) = begin
            set_global_rng!(seed=91, method=:philox)
            e = Beam(8000, pol, Float64; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0, rng_id=1,
                charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            p = Beam(8000, pol, Float64; beta=(0.8, 0.072, 90.9), alpha=(0.0, 0.0, 0.0),
                emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0, rng_id=2,
                charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
            (e, p)
        end
        sl = LongitudinalSlicing(nslices=5, method=:normal_quantile, center_position=:centroid)
        flat(b) = vcat((Array(a) for a in coordinate_arrays(b))...)
        for lk in (true, false), tol in (Inf, 0.0)
            solver() = GaussianPICPoissonSolver(slicing=sl, grid=(64, 64), green_cache=false,
                                                coupling_tol=tol, longitudinal_kick=lk)
            ec, pc = mk(CPUThreadsBackend); lc = collide!(solver(), ec, pc, CPUThreadsBackend)
            eg, pg = mk(CUDAExecutionPolicy()); lg = collide!(solver(), eg, pg, CUDABackend)
            @test isapprox(flat(ec), flat(eg); rtol=1e-10, atol=1e-14)
            @test isapprox(flat(pc), flat(pg); rtol=1e-10, atol=1e-14)
            @test isapprox(lc, lg; rtol=1e-10)
        end
        # a finite coupling_tol must actually change the CUDA result
        sl2 = LongitudinalSlicing(nslices=5, method=:normal_quantile, center_position=:centroid)
        eu, pu = mk(CUDAExecutionPolicy())
        collide!(GaussianPICPoissonSolver(slicing=sl2, grid=(64,64), green_cache=false,
                                          coupling_tol=Inf), eu, pu, CUDABackend)
        ecp, pcp = mk(CUDAExecutionPolicy())
        collide!(GaussianPICPoissonSolver(slicing=sl2, grid=(64,64), green_cache=false,
                                          coupling_tol=0.0), ecp, pcp, CUDABackend)
        @test flat(eu) != flat(ecp)
        # the two CUDA routes that do not implement coupling must refuse, not ignore
        eb, pb = mk(CUDAExecutionPolicy())
        @test_throws ArgumentError collide!(
            GaussianPICPoissonSolver(slicing=sl2, grid=(64,64), coupling_tol=0.0,
                                     cuda_indexed_wavefront=false), eb, pb, CUDABackend)
    else
        # Without this the testset reports Total 0 on a CPU-only host: no pass,
        # no skip, nothing to notice (2026-08-05_b audit, U20-3).
        @test_skip "CUDA device not available"
    end
end
end # _lane_gate("CUDA GaussianPIC coupled subtraction matches CPU")
@testset "GaussianPIC coupled (rotated) subtraction" begin
    # docs/theory Section 7. Three things must hold:
    #  (a) coupling_tol=Inf (default) is bit-identical to before the branch existed
    #  (b) a finite coupling_tol changes the result (reaches its consumer)
    #  (c) the coupled deposition matches brute-force 2D quadrature of the tilted
    #      Gaussian far better than the axis-aligned formula
    sl = LongitudinalSlicing(nslices=3, method=:normal_quantile, center_position=:centroid)
    mk() = begin
        set_global_rng!(seed=91, method=:philox)
        e = Beam(3000, CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.7),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
            rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        p = Beam(3000, CPUThreadsBackend, Float64; beta=(0.8, 0.072, 90.0),
            alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0,
            rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
        (e, p)
    end
    run(tol) = begin
        e, p = mk()
        lum = collide!(GaussianPICPoissonSolver(; slicing=sl, grid=(64, 64), coupling_tol=tol),
                       e, p, CPUThreadsBackend)
        (lum, vcat(coordinate_arrays(e)...))
    end
    l_inf, c_inf = run(Inf)
    l_0, c_0 = run(0.0)                     # 0 forces the coupled path everywhere
    @test isfinite(l_inf) && all(isfinite, c_inf)
    @test all(isfinite, c_0)
    @test c_inf != c_0                                        # (b)
    @test isapprox(l_0, l_inf; rtol=5e-2)                     # same physics
    @test_throws ArgumentError GaussianPICPoissonSolver(coupling_tol=-1.0)

    # (c) node-level accuracy against brute-force 2D quadrature
    Wcic(u, h) = abs(u) >= h ? 0.0 : 1 - abs(u) / h
    function brute(xi, yj, hx, hy, mux, muy, a, b, d; n=400)
        det = a * d - b * b; ia = d / det; ib = -b / det; id = a / det
        nrm = 1 / (2pi * sqrt(det)); acc = 0.0
        for pq in 0:n, qq in 0:n
            x = xi - hx + 2hx * pq / n; y = yj - hy + 2hy * qq / n
            wx = Wcic(x - xi, hx) * ((pq == 0 || pq == n) ? 0.5 : 1.0)
            wy = Wcic(y - yj, hy) * ((qq == 0 || qq == n) ? 0.5 : 1.0)
            (wx == 0 || wy == 0) && continue
            dx = x - mux; dy = y - muy
            acc += wx * wy * nrm * exp(-0.5 * (ia * dx * dx + 2ib * dx * dy + id * dy * dy))
        end
        return acc * (2hx / n) * (2hy / n)
    end
    sigx = 2.0e-3; sigy = 1.0e-3; mux = 1.0e-4; muy = -2.0e-4
    for r in (0.05, 0.2)
        a = sigx^2; d = sigy^2; b = r * sigx * sigy
        hx = 0.55sigx; hy = 0.55sigy
        lam = b / a; sc = sqrt(d - b * b / a)
        worst_c = 0.0; worst_u = 0.0
        for xi in (mux - 1.3sigx, mux + 0.9sigx), yj in (muy - 1.1sigy, muy + 0.3sigy)
            bq = brute(xi, yj, hx, hy, mux, muy, a, b, d)
            W0, W1, W2 = Octopus._gpic_weighted_moments(xi, hx, mux, sigx, :CIC)
            dd = mux - xi
            M0 = W0; M1 = W1 - dd * W0; M2 = W2 - 2dd * W1 + dd * dd * W0
            g = zeros(1); Octopus._gpic_gaussian_profile!(g, yj, hy, muy, sc, :CIC)
            dg, ddg = Octopus._gpic_profile_mean_derivs(yj, hy, muy, sc, :CIC)
            cp = M0 * g[1] + lam * M1 * dg + 0.5 * lam^2 * M2 * ddg
            gxv = zeros(1); gyv = zeros(1)
            Octopus._gpic_gaussian_profile!(gxv, xi, hx, mux, sigx, :CIC)
            Octopus._gpic_gaussian_profile!(gyv, yj, hy, muy, sigy, :CIC)
            un = gxv[1] * gyv[1]
            worst_c = max(worst_c, abs(cp - bq) / abs(bq))
            worst_u = max(worst_u, abs(un - bq) / abs(bq))
        end
        @test worst_c < worst_u / 10        # at least 10x better than axis-aligned
        @test worst_c < 0.02
    end
end
@testset "domain_factor is finite at construction and an overflowed box names it (F-38)" begin
    # 2026-10-18 audit F-38 (U7-4): the constructor required `domain_factor > 0`
    # and not finite, so `Inf` was accepted and the collide then threw
    # `_nonfinite_coordinate_error`'s "DERIVED quantity ... a drifted position
    # that overflowed ... or a slice moment" text naming beam 2's coordinates
    # -- two causes, neither the real one -- on both backends; NaN was refused
    # only because `NaN > 0` is false. Refused by name at construction now, and
    # the runtime branch that meets a finite `d * sigma_max` overflowing
    # (`domain_factor = 1e308` on a beam of rms 7 is Inf) names `domain_factor`
    # rather than the beams, on both backends and both box routes.
    for d in (Inf, NaN, -Inf)
        err = try
            SpectralPoissonSolver(domain_factor=d, grid=(16, 16))
            nothing
        catch e
            e
        end
        @test err isa ArgumentError
        @test err isa ArgumentError && occursin("domain_factor", err.msg) && occursin("finite", err.msg)
    end
    @test_throws ArgumentError SpectralPoissonSolver(domain_factor=0.0, grid=(16, 16))
    @test_throws ArgumentError SpectralPoissonSolver(domain_factor=-1.0, grid=(16, 16))
    @test SpectralPoissonSolver(domain_factor=1.0e308, grid=(16, 16)).domain_factor == 1.0e308
    # The runtime overflow: finite coordinates, finite rms, `d * smax` = Inf.
    s(scale, phase, n) = [scale * sin(0.7 * i + phase) for i in 1:n]
    x1 = s(10.0, 0.0, 256); y1 = s(10.0, 0.9, 256); x2 = s(10.0, 0.3, 256); y2 = s(10.0, 1.2, 256)
    rep1 = Phase6DRep(x1, s(1.0e-5, 0.3, 256), y1, s(1.0e-5, 1.2, 256), s(1.0e-2, 2.0, 256), s(1.0e-4, 2.5, 256))
    rep2 = Phase6DRep(x2, s(1.0e-5, 0.6, 256), y2, s(1.0e-5, 1.5, 256), s(1.0e-2, 2.3, 256), s(1.0e-4, 2.8, 256))
    big = SpectralPoissonSolver(domain_factor=1.0e308, grid=(16, 16))
    caught(f) = try
        f()
        nothing
    catch e
        e
    end
    names_factor(e) = e isa ArgumentError && occursin("domain_factor", e.msg) && !occursin("DERIVED", e.msg)
    @test names_factor(caught(() -> Octopus._spectral_box(big, x1, y1, x2, y2)))
    @test names_factor(caught(() -> Octopus._spectral_box_drifted(big, rep1, rep2)))
    # A sane factor on the same beams builds a finite box: the guard is on the
    # overflow, not on the beams.
    sane = SpectralPoissonSolver(domain_factor=16.0, grid=(16, 16))
    @test all(isfinite, Octopus._spectral_box(sane, x1, y1, x2, y2))
    @test all(isfinite, Octopus._spectral_box_drifted(sane, rep1, rep2))
    if CUDA_TESTS_ACTIVE
        cu(rep) = Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(rep))...)
        g1 = cu(rep1); g2 = cu(rep2)
        @test names_factor(caught(() -> Octopus._cuda_spectral_box(big, g1, g2)))
        @test names_factor(caught(() -> Octopus._cuda_spectral_box_drifted(big, g1, g2)))
        @test all(isfinite, Octopus._cuda_spectral_box(sane, g1, g2))
    else
        @test_skip "CUDA device not available"
    end
end
@testset "Dropped spectral charge is recorded in a receipt, not only in a warning (F-36)" begin
    # 2026-10-18 audit F-36 (U7-8): the dropped-charge tripwire's only output
    # was a `@warn` with `maxlog = 8`, enforced per call site per logger
    # instance, so under a process-lifetime logger it fell silent for the rest
    # of the process after two R9 collides on the CPU (four solves clip per
    # collide) and eight collisions on CUDA; no receipt named dropped charge,
    # so neither the ExecutionAudit nor a reader of the run could see that
    # charge was dropped on later turns. The suite never saw the silence
    # because `Test.collect_test_logs` installs a fresh logger per call
    # (measured 2026-10-22: five collides under ONE block capture 8 of the 20
    # warnings). Each clipping event now records a `:spectral_box_coverage`
    # receipt (`event = :clipped_charge`, `dropped_fraction`, `nsource`,
    # `scope`, `box`) beside the warning, on both backends; the warning keeps
    # its budget, the receipts do not stop.
    strong(n) = begin
        s(scale, phase) = [scale * sin(0.7 * i + phase) for i in 1:n]
        x = s(1.0e-4, 0.0); x[1] = 8.0e-4
        rep = Phase6DRep(x, s(1.0e-5, 0.3), s(1.0e-4, 0.9), s(1.0e-5, 1.2), s(1.0e-2, 2.0), s(1.0e-4, 2.5))
        Beam(rep, CPUThreadsBackend; npart=n)   # coordinate-only (API migration stage 4): the solvers give kbb1, kbb2
    end
    sp64 = SpectralPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0, grid=(64, 64),
                                 slicing=LongitudinalSlicing(nslices=2, method=:equal_count))
    audit = ExecutionAudit()
    logs, _ = Test.collect_test_logs() do
        with_execution_audit(audit) do
            for _ in 1:5
                collide!(sp64, strong(256), strong(256), CPUThreadsBackend)
            end
        end
    end
    warned = [l for l in logs if occursin("clipped charge at the Dirichlet wall", string(l.message))]
    clipped = [r for r in execution_receipts(audit)
               if r.consumer === :spectral_box_coverage && r.values.event === :clipped_charge]
    @testset let warnings_seen = length(warned), receipts = length(clipped)
        @test 1 <= length(warned) <= 8               # the budget bites within five collides
        @test length(clipped) == 20                  # four clipping solves x five collides, every one recorded
    end
    @test all(r -> r.backend === CPUThreadsBackend && r.values.scope === :per_solve, clipped)
    @test all(r -> 0 < r.values.dropped_fraction <= 1 && r.values.nsource == 128, clipped)
    @test all(r -> r.values.box == clipped[1].values.box && length(r.values.box) == 2, clipped)
    # The warning's payload and the receipt's are the same numbers -- compared
    # as MULTISETS, not pair by pair (2026-11-04). `_spectral_box_coverage_event!`
    # records the receipt under the audit's lock and then logs the warning,
    # and one collide's four clipping solves run on the solver's worker
    # threads, so the audit's receipt order and the logger's warning order can
    # interleave differently: the positional `zip(warned, clipped[1:length(warned)])`
    # that stood here passed three lanes on 2026-11-03 and failed one on
    # 2026-11-04 with every other assertion green (todo ledger archive,
    # "Order-dependent pin in ... (F-36)"). The claim is that every warned
    # payload is some receipt's payload, with multiplicity -- the budget keeps
    # the warnings a subset of the receipts -- and that is what is checked,
    # once in emission order and once reversed, so order is visibly not the
    # claim; two negative controls show the check can fail.
    payload_counts(ps) = Dict(p => count(==(p), ps) for p in unique(ps))
    warned_payloads(ls) = [(Dict(l.kwargs)[:dropped_fraction], Dict(l.kwargs)[:nsource]) for l in ls]
    receipt_payloads(rs) = [(r.values.dropped_fraction, r.values.nsource) for r in rs]
    payloads_covered(ws, rs) = all(get(payload_counts(rs), p, 0) >= n for (p, n) in payload_counts(ws))
    rp = receipt_payloads(clipped)
    @test payloads_covered(warned_payloads(warned), rp)
    @test payloads_covered(warned_payloads(reverse(warned)), rp)
    @test !payloads_covered([(2.0, 128)], rp)                 # a fraction above 1 is no receipt's
    @test !payloads_covered(vcat(rp, rp[1:1]), rp)             # one copy more than the receipts hold
    if CUDA_TESTS_ACTIVE
        strong_cuda(n) = Octopus._strong_strong_contract_beam(strong(n), Octopus.CUDABackend)
        gaudit = ExecutionAudit()
        glogs, _ = Test.collect_test_logs() do
            with_execution_audit(gaudit) do
                for _ in 1:3
                    collide!(sp64, strong_cuda(256), strong_cuda(256), Octopus.CUDABackend)
                end
            end
        end
        gclipped = [r for r in execution_receipts(gaudit)
                    if r.consumer === :spectral_box_coverage && r.values.event === :clipped_charge]
        @test length(gclipped) == 3                  # one aggregate per collision
        @test all(r -> r.backend === Octopus.CUDABackend && r.values.scope === :collision_aggregate, gclipped)
        @test all(r -> r.values.nsource == 2048 && 0 < r.values.dropped_fraction <= 1, gclipped)
        @test keys(gclipped[1].values) == keys(clipped[1].values)      # one shape across the backends
    else
        @test_skip "CUDA device not available"
    end
end
@testset "A grid_free field point past the Dirichlet wall gets no mirrored field (F-35)" begin
    # 2026-10-18 audit F-35 (U7-6): `:grid_free` guarded a SOURCE outside the
    # Dirichlet box (`_spectral_mode_sum_guard`, R10) and evaluated a FIELD
    # point outside it through the same odd periodic extension with no guard,
    # so such a particle silently received the field of the sign-flipped image
    # beyond the wall: Phi(1.05 L) = -Phi(0.95 L) = -0.130 and Ex(1.05 L) =
    # +Ex(0.95 L) = +2.63e3, growing to 4.0e3 at 1.5 L, where the `:grid`
    # route's CIC stencil skips wall and outside nodes and returns 0 there (the
    # documented approximation). Reachable because the 6D field particles are
    # evaluated after earlier pairs' kicks. The field side now follows the
    # `:grid` convention -- Phi = Ex = Ey = 0 past the wall -- and says so: a
    # warning and a `:spectral_box_coverage` receipt (`event =
    # :grid_free_field`) per evaluation that masked a point. In-box values are
    # untouched to the bit.
    rng = MersenneTwister(5)
    Lx = Ly = 1.0e-3
    sx = 1.0e-4 .* randn(rng, 500); sy = 1.0e-4 .* randn(rng, 500)
    Nx = Ny = 24
    eval_at(xs) = begin
        audit = ExecutionAudit()
        out = Ref{Any}(nothing)        # `with_execution_audit` returns the audit, not the block's value
        logs, _ = Test.collect_test_logs() do
            with_execution_audit(audit) do
                out[] = Octopus._spectral_field_free_potential(sx, sy, xs, zeros(length(xs)), Lx, Ly, Nx, Ny)
            end
        end
        (out[]..., [r for r in execution_receipts(audit) if r.consumer === :spectral_box_coverage],
         count(l -> occursin("grid_free field", string(l.message)), logs))
    end
    Pin, Exin, Eyin, rin, win = eval_at([0.95Lx, 0.5Lx])
    @test isempty(rin) && win == 0
    @test Pin[1] > 0 && Exin[1] > 0                      # the interior field the probe measured (+0.1297, +2634)
    Pout, Exout, Eyout, rout, wout = eval_at([1.05Lx, 0.5Lx])
    @test Pout[1] == 0.0 && Exout[1] == 0.0 && Eyout[1] == 0.0   # was -Pin[1], +Exin[1]: the mirrored image
    @test wout == 1
    @test length(rout) == 1 && rout[1].values.event === :grid_free_field
    @test rout[1].values.outside == 1 && rout[1].values.box == (Lx, Ly)
    @test rout[1].values.max_abs_x == 1.05Lx && rout[1].values.max_abs_y == 0.0
    # The in-box point of a same-size batch is bitwise what it was beside an
    # in-box neighbour: masking touches only the masked rows.
    @test Pout[2] === Pin[2] && Exout[2] === Exin[2] && Eyout[2] === Eyin[2]
    # Several outside points: zero each, ONE receipt counting them.
    Pmix, Exmix, Eymix, rmix, wmix = eval_at([0.95Lx, 1.05Lx, 1.5Lx])
    @test Pmix[2:3] == [0.0, 0.0] && Exmix[2:3] == [0.0, 0.0] && Eymix[2:3] == [0.0, 0.0]
    @test length(rmix) == 1 && rmix[1].values.outside == 2 && wmix == 1
    @test isapprox(Pmix[1], Pin[1]; rtol=1.0e-12) && isapprox(Exmix[1], Exin[1]; rtol=1.0e-12)
    # The source guard records too, under its own event, so both wall
    # crossings are visible to a reader of the run.
    far = copy(sx); far[1] = 1.2Lx
    saudit = ExecutionAudit()
    Test.collect_test_logs() do
        with_execution_audit(saudit) do
            Octopus._spectral_field_free_potential(far, sy, [0.0], [0.0], Lx, Ly, Nx, Ny)
        end
    end
    src = [r for r in execution_receipts(saudit) if r.consumer === :spectral_box_coverage]
    @test length(src) == 1 && src[1].values.event === :grid_free_source && src[1].values.max_abs_x == 1.2Lx
end
@testset "The CUDA spectral luminosity allocates no per-pair device temporaries (F-40)" begin
    # 2026-10-18 audit F-40 (U7-7): the CUDA 6D luminosity materialized four
    # drifted copies of the beam-2 snapshot per slice pair for its extrema
    # (`minimum(v2x .+ v2px .* s2)` and three siblings) -- `4 * n1 * N2 * 8`
    # bytes per collide, 19.2 MiB at 40,000 particles and 15 slices -- and
    # the transverse route allocated two fresh `nx x ny` luminosity grids and
    # their product per pair (22.1 MiB of a 25.2 MiB collide). The drifts now
    # land in two pooled snapshot buffers and the transverse grids are the
    # workspace's `qlum1`/`qlum2`, through the same broadcasts and the same
    # reductions, so every value is bitwise what it was (pinned 2026-10-22
    # against the unfixed tree's luminosity and coordinate digests on both
    # routes at three sizes; probes/SS of fix batch 4). Measured here as the
    # growth that discriminates: particle count on the 6D route, pair count
    # on the transverse one (unfixed 2026-10-22: 1,348,560 and 3,049,716
    # bytes for the two differences below).
    if CUDA_TESTS_ACTIVE
        gauss(n, seed) = begin
            r = MersenneTwister(seed)
            arrs = (1.0e-4 .* randn(r, n), 1.0e-5 .* randn(r, n), 0.5e-4 .* randn(r, n),
                    0.5e-5 .* randn(r, n), 1.0e-2 .* randn(r, n), 1.0e-4 .* randn(r, n))
            rep = Phase6DRep((Octopus.CUDA.CuArray(a) for a in arrs)...)
            Beam(rep, Octopus.CUDABackend; npart=n)   # coordinate-only (API migration stage 4): the solvers give kbb1, kbb2
        end
        gpu_bytes(n, nsl, lk) = begin
            s = SpectralPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(64, 64),
                                      longitudinal_kick=lk,
                                      slicing=LongitudinalSlicing(nslices=nsl, method=:equal_count))
            collide!(s, gauss(n, 1), gauss(n, 2), Octopus.CUDABackend)   # compile; cache and grow the workspace
            Octopus.CUDA.synchronize()
            b1 = gauss(n, 1); b2 = gauss(n, 2)
            Octopus.CUDA.synchronize()
            Octopus.CUDA.@allocated collide!(s, b1, b2, Octopus.CUDABackend)
        end
        # 6D: 4,000 -> 16,000 particles at 3 slices. Unfixed, four drifted
        # copies of every beam-2 slice per pair: 4 * 3 * 12,000 * 8 = 1.15 MB
        # more; fixed, only the reductions' partials grow with N. The bound is
        # ONE copy's worth.
        d6 = gpu_bytes(16000, 3, true) - gpu_bytes(4000, 3, true)
        @testset let six_d_growth_bytes = d6
            @test d6 < 3 * 12000 * 8
        end
        # Transverse: 3 -> 6 slices (9 -> 36 pairs) at 4,000 particles.
        # Unfixed, 27 more pairs x 3 grids x 64 x 64 x 8 = 2.65 MB more plus
        # the per-slice solves; fixed, only those solves grow (the R12 hoist
        # keeps two mesh copies per extra slice, 6 x 2 x 32 KiB = 393 KiB).
        # The bound is one grid per extra pair.
        dt = gpu_bytes(4000, 6, false) - gpu_bytes(4000, 3, false)
        @testset let transverse_growth_bytes = dt
            @test dt < 27 * 64 * 64 * 8
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "Spectral 6D Dirichlet box contains the drifted source" begin
    # The 6D path deposits each source slice DRIFTED to the field-slice
    # boundaries, and _spectral_field_grid! silently drops particles outside the
    # box. _spectral_box_drifted must therefore bound the drifted extremes, and
    # must never shrink the box relative to the undrifted sizing.
    set_global_rng!(seed=13, method=:philox)
    e = Beam(4000, CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.7),
        alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
        rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
    p = Beam(4000, CPUThreadsBackend, Float64; beta=(0.8, 0.072, 90.0),
        alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0,
        rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
    for d in (2.0, 4.0, 8.0, 16.0)
        solver = SpectralPoissonSolver(; grid=(32, 64), domain_factor=d)
        L_plain = Octopus._spectral_box(solver, e.rep.x, e.rep.y, p.rep.x, p.rep.y)[1]
        L_drift = Octopus._spectral_box_drifted(solver, e.rep, p.rep)[1]
        @test L_drift >= L_plain                      # never shrinks
        # it must cover the worst-case drifted extreme of both beams
        sdrift = (maximum(abs, e.rep.z) + maximum(abs, p.rep.z)) / 2
        worst = max(maximum(abs, e.rep.x) + sdrift * maximum(abs, e.rep.px),
                    maximum(abs, e.rep.y) + sdrift * maximum(abs, e.rep.py),
                    maximum(abs, p.rep.x) + sdrift * maximum(abs, p.rep.px),
                    maximum(abs, p.rep.y) + sdrift * maximum(abs, p.rep.py))
        @test L_drift >= worst
    end
    # at the recommended production domain_factor the d*sigma term dominates, so
    # the guard must not perturb the recommended configuration
    big = SpectralPoissonSolver(; grid=(127, 383), domain_factor=8.0)
    @test Octopus._spectral_box_drifted(big, e.rep, p.rep)[1] ==
          Octopus._spectral_box(big, e.rep.x, e.rep.y, p.rep.x, p.rep.y)[1]
end
@testset "Spectral luminosity_schedule reaches its runtime consumer" begin
    # Effectiveness test (AGENTS.md): observe the option at the consumer boundary,
    # not just in the schema. Three things must hold on a skipped turn:
    #   (a) luminosity is NaN (intentionally not computed, not silently zero),
    #   (b) the beam-beam kicks are still applied -- identical coordinates,
    #   (c) StrongStrongTask omits the skipped turns from the luminosity file.
    mkbeams() = begin
        set_global_rng!(seed=31, method=:philox)
        e = Beam(2000, CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.0),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.0), cutoff=5.0,
            rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        p = Beam(2000, CPUThreadsBackend, Float64; beta=(0.8, 0.072, 90.0),
            alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0,
            rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
        return e, p
    end
    sl = LongitudinalSlicing(nslices=3, method=:normal_quantile, center_position=:centroid)

    for lk in (true, false)   # 6D and transverse-only variants both gate luminosity
        ev, pv = mkbeams()                                   # no schedule: every turn
        base = SpectralPoissonSolver(slicing=sl, method=:grid, grid=(32, 64),
                                     domain_factor=16.0, longitudinal_kick=lk)
        lum_every = collide!(base, ev, pv, CPUThreadsBackend, TrackingContext())

        es, ps = mkbeams()                                   # schedule that does NOT run
        sched = SpectralPoissonSolver(slicing=sl, method=:grid, grid=(32, 64),
                                      domain_factor=16.0, longitudinal_kick=lk,
                                      luminosity_schedule=AtTurns([7]))
        lum_skip = collide!(sched, es, ps, CPUThreadsBackend, TrackingContext())

        @test isfinite(lum_every)
        @test isnan(lum_skip)                                       # (a)
        for (a, b) in zip(coordinate_arrays(ev), coordinate_arrays(es))
            @test a == b                                            # (b) kicks unchanged
        end
        for (a, b) in zip(coordinate_arrays(pv), coordinate_arrays(ps))
            @test a == b
        end
        # a turn the schedule DOES run must recover the unscheduled value exactly
        er, pr = mkbeams()
        lum_run = collide!(SpectralPoissonSolver(slicing=sl, method=:grid, grid=(32, 64),
                               domain_factor=16.0, longitudinal_kick=lk,
                               luminosity_schedule=AtTurns([0])),
                           er, pr, CPUThreadsBackend, TrackingContext())
        @test lum_run == lum_every
    end

    # (c) the artifact's luminosity channel contains only evaluated turns
    path = tempname() * ".h5"
    try
        e, p = mkbeams()
        solver = SpectralPoissonSolver(slicing=sl, method=:grid, grid=(32, 64),
                                       domain_factor=16.0,
                                       luminosity_schedule=EveryNSteps(step=3))
        ip = StrongStrongCollision(:ip; poisson_solver=solver)
        task = StrongStrongTask((ip,), (ip,); artifact=path)
        execute!(task, e, p; turns=7)
        let series = read(TaskOutput(path), :luminosity; name="ip")
            @test series.turn == [0, 3, 6]
            @test all(isfinite, series.value)      # skipped turns leave no NaN marker
        end

        # A second call continues at turns 7:9. The default (append=false)
        # artifact represents the most recent call, so only scheduled
        # absolute turn 9 is present.
        execute!(task, e, p; turns=3)
        @test read(TaskOutput(path), :luminosity; name="ip").turn == [9]
    finally
        isfile(path) && rm(path)
    end
end
@testset "The gaussian solver takes the luminosity schedule (reporting-only)" begin
    # Owner direction (2026-08-19), re-pricing the old refusal: the artifact
    # made the schedule mean "which turns get a ROW", and that half applies
    # to every solver. The soft-Gaussian's evaluation is an inseparable free
    # by-product of the kick (~0% measured), so its schedule gates REPORTING
    # only -- unscheduled turns apply IDENTICAL kicks and return NaN by the
    # family convention, and the artifact channel keeps only scheduled turns.
    mkbeams() = begin
        set_global_rng!(seed=31, method=:philox)
        e = Beam(2000, CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.0),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.0), cutoff=5.0,
            rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        p = Beam(2000, CPUThreadsBackend, Float64; beta=(0.8, 0.072, 90.0),
            alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0,
            rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
        return e, p
    end
    sl = LongitudinalSlicing(nslices=3, method=:normal_quantile, center_position=:centroid)
    mksolver(sch) = GaussianPoissonSolver(slicing=sl, luminosity_schedule=sch)

    # (a) direct collide!: an unscheduled turn returns NaN with identical
    # kicks; a scheduled turn recovers the unscheduled value exactly.
    ev, pv = mkbeams()
    lum_every = collide!(mksolver(nothing), ev, pv, CPUThreadsBackend, TrackingContext())
    es, ps = mkbeams()
    lum_skip = collide!(mksolver(AtTurns([7])), es, ps, CPUThreadsBackend, TrackingContext())
    @test isfinite(lum_every) && lum_every > 0
    @test isnan(lum_skip)
    for (a, b) in zip(coordinate_arrays(ev.rep), coordinate_arrays(es.rep))
        @test a == b
    end
    for (a, b) in zip(coordinate_arrays(pv.rep), coordinate_arrays(ps.rep))
        @test a == b
    end
    er, pr = mkbeams()
    @test collide!(mksolver(AtTurns([0])), er, pr, CPUThreadsBackend, TrackingContext()) == lum_every

    # (b) the artifact channel keeps only the scheduled turns; an empty
    # schedule suppresses the channel entirely (the "how do I turn
    # luminosity output off" answer, uniform across solvers).
    let path = tempname() * ".h5"
        ip = StrongStrongCollision(:ip;
            poisson_solver=mksolver(EveryNSteps(step=3)))
        e, p = mkbeams()
        execute!(StrongStrongTask((ip,), (ip,); artifact=path), e, p; turns=7)
        @test read(TaskOutput(path), :luminosity; name="ip").turn == [0, 3, 6]
        rm(path; force=true)
    end
    let path = tempname() * ".h5"
        ip = StrongStrongCollision(:ip; poisson_solver=mksolver(AtTurns(Int[])))
        e, p = mkbeams()
        execute!(StrongStrongTask((ip,), (ip,); artifact=path), e, p; turns=3)
        @test isempty(read(TaskOutput(path), :luminosity; name="ip").turn)
        rm(path; force=true)
    end

    # (c) the option is declared metadata like its siblings.
    @test haskey(solver_option_schema(GaussianPoissonSolver), :luminosity_schedule)
    @test solver_configuration(mksolver(nothing)).luminosity_schedule === nothing
end
@testset "Spectral synchro-beam longitudinal map is finite" begin
    set_global_rng!(seed=17, method=:philox)
    e0 = Beam(1200, CPUThreadsBackend, Float64;
        beta=(0.55, 0.056, 12.0), alpha=(0.0, 0.0, 0.0),
        emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.0), cutoff=5.0, rng_id=1,
        charge=-1.0, mc2=EMASS_EV, E0=10.0e9,
        npart=1.7e11)
    p0 = Beam(1200, CPUThreadsBackend, Float64;
        beta=(0.8, 0.072, 90.0), alpha=(0.0, 0.0, 0.0),
        emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0, rng_id=2,
        charge=1.0, mc2=PMASS_EV, E0=275.0e9,
        npart=0.7e11)
    clone_beam(b) = begin
        rep = Phase6DRep((copy(a) for a in coordinate_arrays(b.rep))...)
        Octopus._beam_with_rep(b, rep, CPUThreadsBackend)
    end
    sl = LongitudinalSlicing(nslices=3, method=:normal_quantile, center_position=:centroid)
    transverse_e, transverse_p = clone_beam(e0), clone_beam(p0)
    full_e, full_p = clone_beam(e0), clone_beam(p0)
    transverse_lum = collide!(SpectralPoissonSolver(slicing=sl, method=:grid,
        grid=(32, 128), domain_factor=16.0, longitudinal_kick=false),
        transverse_e, transverse_p, CPUThreadsBackend)
    full_lum = collide!(SpectralPoissonSolver(slicing=sl, method=:grid,
        grid=(32, 128), domain_factor=16.0, longitudinal_kick=true),
        full_e, full_p, CPUThreadsBackend)
    @test isfinite(transverse_lum)
    @test isfinite(full_lum)
    @test all(array -> all(isfinite, array), coordinate_arrays(full_e))
    @test all(array -> all(isfinite, array), coordinate_arrays(full_p))
    @test maximum(abs, full_e.rep.pz .- e0.rep.pz) > 0
    @test maximum(abs, full_p.rep.pz .- p0.rep.pz) > 0
    @test maximum(abs, transverse_e.rep.pz .- e0.rep.pz) == 0
    @test maximum(abs, transverse_p.rep.pz .- p0.rep.pz) == 0

    # The spectral synchro-beam pz kick uses the same map as the PIC solver, so its
    # magnitude must match PIC. This guards the potential normalization: the grid
    # potential reconstruction carries a factor 2 relative to the field and needs an
    # explicit 1/2 to keep pz consistent with the transverse kick. A round beam on a
    # square grid converges to PIC to ~1%, so the comparison is meaningful (a missing
    # 1/2 would show up as a ~2x mismatch).
    rms(v) = sqrt(sum(abs2, v) / length(v))
    set_global_rng!(seed=23, method=:philox)
    er = Beam(3000, CPUThreadsBackend, Float64; beta=(1.0, 1.0, 10.0),
        alpha=(0.0, 0.0, 0.0), emit=(1.0e-4, 1.0e-4, 7.0e-3) .^ 2 ./ (1.0, 1.0, 10.0), cutoff=5.0, rng_id=1,
        charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
    pr = Beam(3000, CPUThreadsBackend, Float64; beta=(1.0, 1.0, 10.0),
        alpha=(0.0, 0.0, 0.0), emit=(1.0e-4, 1.0e-4, 6.0e-3) .^ 2 ./ (1.0, 1.0, 10.0), cutoff=5.0, rng_id=2,
        charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=1.7e11)
    sr = LongitudinalSlicing(nslices=3, method=:normal_quantile, center_position=:centroid)
    spec_e, spec_p = clone_beam(er), clone_beam(pr)
    pic_e, pic_p = clone_beam(er), clone_beam(pr)
    collide!(SpectralPoissonSolver(slicing=sr, method=:grid, grid=(128, 128),
                                   domain_factor=16.0, longitudinal_kick=true),
             spec_e, spec_p, CPUThreadsBackend)
    collide!(PICPoissonSolver(slicing=sr, grid=(128, 128), green_cache=false,
                              longitudinal_kick=true),
             pic_e, pic_p, CPUThreadsBackend)
    @test isapprox(rms(spec_e.rep.pz .- er.rep.pz),
                   rms(pic_e.rep.pz .- er.rep.pz); rtol=0.05)
    @test isapprox(rms(spec_p.rep.pz .- pr.rep.pz),
                   rms(pic_p.rep.pz .- pr.rep.pz); rtol=0.05)
end
@testset "Soft-Gaussian synchro-beam longitudinal map" begin
    moments = (
        mx=2.0e-5, sx=1.1e-4, mpx=3.0e-4, spx=0.0, covxpx=0.0,
        my=-1.0e-6, sy=8.0e-5, mpy=-2.0e-4, spy=0.0, covypy=0.0,
    )
    initial = (8.0e-5, 1.0e-4, 3.0e-6, -2.0e-4, 2.0e-3, 4.0e-4)
    with_longitudinal = Phase6DRep(([value] for value in initial)...)
    transverse_only = Phase6DRep(([value] for value in initial)...)

    Octopus._apply_slice_kick_one!(
        with_longitudinal, 1, moments, 1.0e-3, -2.0e-4, 1.0e-12, true, false)
    Octopus._apply_slice_kick_one!(
        transverse_only, 1, moments, 1.0e-3, -2.0e-4, 1.0e-12, false, false)

    @test with_longitudinal.x == transverse_only.x
    @test with_longitudinal.px == transverse_only.px
    @test with_longitudinal.y == transverse_only.y
    @test with_longitudinal.py == transverse_only.py
    @test transverse_only.pz[1] == initial[6]
    Fx = with_longitudinal.px[1] - initial[2]
    Fy = with_longitudinal.py[1] - initial[4]
    expected_dpz = (
        with_longitudinal.px[1]^2 + with_longitudinal.py[1]^2 -
        initial[2]^2 - initial[4]^2
    ) / 4 + (Fx * moments.mpx + Fy * moments.mpy) / 2
    @test with_longitudinal.pz[1] - initial[6] ≈ expected_dpz rtol=2e-13
    @test GaussianPoissonSolver().longitudinal_kick
    @test !GaussianPoissonSolver(longitudinal_kick=false).longitudinal_kick

    dynamic_moments = merge(moments, (
        spx=2.0e-4, covxpx=1.0e-8,
        spy=1.0e-4, covypy=-3.0e-9,
    ))
    function gaussian_map(q)
        rep = Phase6DRep(([value] for value in q)...)
        Octopus._apply_slice_kick_one!(
            rep, 1, dynamic_moments, 1.0e-3, -2.0e-8, 1.0e-12, true, false)
        return collect(rep[1])
    end
    q = collect(initial)
    h = 1.0e-8
    jacobian = hcat([(
        gaussian_map(q .+ (collect(1:6) .== column) .* h) -
        gaussian_map(q .- (collect(1:6) .== column) .* h)
    ) / (2 * h) for column in 1:6]...)
    symplectic_form = zeros(6, 6)
    for coordinate in (1, 3, 5)
        symplectic_form[coordinate, coordinate + 1] = 1
        symplectic_form[coordinate + 1, coordinate] = -1
    end
    symplectic_residual = transpose(jacobian) * symplectic_form * jacobian - symplectic_form
    @test norm(symplectic_residual, Inf) < 1.0e-8
end
@testset "Soft-Gaussian weak-strong map equivalence and coupling" begin
    covariance = [
        1.21e-8   1.0e-9   2.4e-9  -3.0e-10
        1.0e-9    4.0e-8   2.0e-10  1.5e-9
        2.4e-9    2.0e-10  6.4e-9  -6.0e-10
       -3.0e-10   1.5e-9  -6.0e-10  2.25e-8
    ]
    m = StrongTransverseMoments{Float64,true}(
        covariance[1, 1], covariance[1, 3], covariance[3, 3],
        covariance[1, 2], covariance[1, 4], covariance[3, 2],
        covariance[3, 4], covariance[2, 2], covariance[2, 4],
        covariance[4, 4])
    source = (
        mx=2.0e-5, sx=sqrt(m.a0), mpx=3.0e-4, spx=sqrt(m.qxx),
        covxpx=m.bxx, my=-1.0e-5, sy=sqrt(m.d0), mpy=-2.0e-4,
        spy=sqrt(m.qyy), covypy=m.bypy, moments=m,
    )
    q = (8.0e-5, 1.0e-4, 3.0e-6, -2.0e-4, 2.0e-3, 4.0e-4)
    center_z = 1.0e-3
    kbb = -2.0e-8
    for drift in (:hirata, :chromatic, :exact)
        rep = Phase6DRep(([value] for value in q)...)
        Octopus._apply_slice_kick_one!(
            rep, 1, source, center_z, kbb, 1.0e-12,
            Octopus._virtual_drift(drift), Val(true), false)
        thin = ThinStrongBeam(Octopus._thin_strong_beam_spec(;                 # the kernel's own runtime (stage 2)
            kbb=kbb, covariance=covariance,
            center=(source.mx, source.my, center_z),
            angle=(source.mpx, source.mpy, 0.0), virtual_drift=drift))
        @test collect(rep[1]) ≈ collect(thin(q...)) rtol=2e-14 atol=2e-18
    end

    rep = Phase6DRep(
        [1.0, -1.0, 0.5, -0.5], [0.2, -0.2, 0.1, -0.1],
        [0.6, -0.4, 0.8, -1.0], [0.3, -0.1, 0.4, -0.6],
        zeros(4), zeros(4))
    coupled = Octopus._slice_transverse_moments(
        rep, collect(1:4), false, 0.0, Val(true))
    @test coupled.moments isa StrongTransverseMoments{Float64,true}
    @test coupled.moments.b0 ≈ sum((rep.x .- coupled.mx) .* (rep.y .- coupled.my)) / 4
    @test coupled.moments.qxy ≈
          sum((rep.px .- coupled.mpx) .* (rep.py .- coupled.mpy)) / 4

    @test GaussianPoissonSolver().batch_mode == :wavefront
    @test !GaussianPoissonSolver().include_sigma_xy
    @test GaussianPoissonSolver(include_sigma_xy=true).include_sigma_xy
    @test GaussianPoissonSolver(virtual_drift=:exact).virtual_drift isa ExactHamiltonianDrift
    @test_throws ArgumentError GaussianPoissonSolver(batch_mode=:invalid)
    @test_throws ArgumentError GaussianPoissonSolver(virtual_drift=:invalid)
end
@testset "The CPU soft-Gaussian reads batch_mode and the two schedules agree" begin
    # `batch_mode` used to be a CUDA-only keyword; the CPU collide now reads the
    # same field, and the whole point of the wavefront schedule is that it is
    # free -- a batch repeats no beam-1 and no beam-2 slice, so each slice still
    # meets its partners in collision-time order, and the luminosity fold is by
    # position in that order rather than by arrival. So the assertion is
    # BITWISE, not approximate, and it is made on both the coordinates and the
    # luminosity, coupled and uncoupled.
    rng = Random.Xoshiro(4104)
    mkb(n, sz) = test_beam(Phase6DRep(
        randn(rng, n) .* 1.0e-4, randn(rng, n) .* 1.0e-5,
        randn(rng, n) .* 5.0e-6, randn(rng, n) .* 1.0e-6,
        randn(rng, n) .* sz,     randn(rng, n) .* 1.0e-4))
    ref1, ref2 = mkb(9000, 7.0e-3), mkb(5000, 6.0e-2)
    slc = LongitudinalSlicing(nslices=7, method=:equal_area)
    for coupled in (false, true)
        outs = map((:sequential, :wavefront)) do mode
            b1 = test_beam(Phase6DRep(map(copy, coordinate_arrays(ref1.rep))...))
            b2 = test_beam(Phase6DRep(map(copy, coordinate_arrays(ref2.rep))...))
            solver = GaussianPoissonSolver(; slicing1=slc, slicing2=slc,
                                           include_sigma_xy=coupled,
                                           kbb1=1.0e-8, kbb2=1.0e-8,
                                           batch_mode=mode)
            audit = Octopus.ExecutionAudit()
            lum = Ref(0.0)
            Octopus.with_execution_audit(audit) do
                lum[] = collide!(solver, b1, b2, CPUThreadsBackend)
            end
            sched = [r.values for r in Octopus.execution_receipts(audit)
                     if r.consumer === :gaussian_pair_schedule]
            (lum[], map(copy, coordinate_arrays(b1.rep)),
             map(copy, coordinate_arrays(b2.rep)), sched)
        end
        seq, wf = outs
        @test seq[1] === wf[1]
        @test all(a == b for (a, b) in zip(seq[2], wf[2]))
        @test all(a == b for (a, b) in zip(seq[3], wf[3]))
        # Anti-vacuity, on what each run RECORDED rather than on what it was
        # asked for: without this, a CPU path that ignored `batch_mode` -- which
        # is exactly what it did until 2026-09-04 -- satisfies every equality
        # above by never batching at all.
        @test length(seq[4]) == 1 && length(wf[4]) == 1
        @test seq[4][1].batch_mode === :sequential
        @test wf[4][1].batch_mode === :wavefront
        @test seq[4][1].batches == 0
        @test wf[4][1].batches < wf[4][1].pairs
        @test wf[4][1].widest_batch > 1
    end
end
@testset "batch_mode is one keyword: PIC, Gaussian-PIC and spectral read it on CPU" begin
    # Until 2026-09-04 `batch_mode` meant three different things: the
    # soft-Gaussian read it on both backends, the two PIC solvers declared it
    # CUDA-only while their CPU pair loops scheduled by `_pic_batchable` alone
    # (so `batch_mode=:sequential` on CPU still batched, silently through a bare
    # `collide!`), and the spectral solver had no such keyword -- its CPU 6D
    # loop always batched and its CUDA loop never did. Now every solver reads
    # it on CPU, and the claim is the same everywhere: `:wavefront` reproduces
    # `:sequential` BIT FOR BIT, luminosity included, because a batch repeats
    # no beam-1 and no beam-2 slice and the luminosity folds by position in the
    # collision order whichever schedule ran.
    #
    # Every equality below is paired with an assertion on what the run
    # RECORDED: without that, a loop that ignores the keyword -- which is what
    # the CPU PIC loops did -- satisfies "the two schedules agree" by never
    # batching at all.
    mkr(n) = begin
        s(scale, phase) = [scale * sin(0.7 * i + phase) for i in 1:n]
        z = [2.0e-2 * sin(0.7 * i + 2.0) + 1.0e-3 * sin(3.1 * i) for i in 1:n]
        Phase6DRep(s(1.0e-4, 0.0), s(1.0e-5, 0.3), s(1.0e-4, 0.9),
                   s(1.0e-5, 1.2), z, s(1.0e-4, 2.5))
    end
    mkb(n) = begin
        rep = mkr(n)
        Beam(rep, CPUThreadsBackend; npart=n)   # coordinate-only (API migration stage 4): the solvers give kbb1, kbb2
    end
    workers(f, k, rep) = Octopus._with_execution_policy(f,
        Octopus._resolve_execution_policy(CPUThreadsExecutionPolicy(threads=k), rep))
    slc = LongitudinalSlicing(nslices=5, method=:equal_count)
    nthr = Threads.nthreads(:default)
    run_collide(solver, k, consumer; n=9000) = begin
        b1, b2 = mkb(n), mkb(n)
        audit = Octopus.ExecutionAudit()
        lum = Ref(0.0)
        Octopus.with_execution_audit(audit) do
            workers(k, b1.rep) do
                lum[] = collide!(solver, b1, b2, CPUThreadsBackend)
            end
        end
        sched = [r.values for r in Octopus.execution_receipts(audit)
                 if r.consumer === consumer && r.backend === CPUThreadsBackend]
        (lum[], map(copy, coordinate_arrays(b1.rep)), map(copy, coordinate_arrays(b2.rep)), sched)
    end
    same(a, b) = a[1] == b[1] &&
        all(x == y for (x, y) in zip(a[2], b[2])) && all(x == y for (x, y) in zip(a[3], b[3]))
    families = (
        (:pic, (; kw...) -> PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                    grid=(16, 16), green_cache=true, slicing=slc; kw...), :pic_pair_schedule),
        (:gpic, (; kw...) -> GaussianPICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                    grid=(16, 16), green_cache=true, slicing=slc; kw...), :pic_pair_schedule),
        (:spectral, (; kw...) -> SpectralPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                    grid=(32, 32), slicing=slc; kw...), :spectral_pair_schedule),
    )
    # The families are the solver tree with ONE stated exemption (2026-10-18
    # audit F-219/U36-3): the soft Gaussian reads `batch_mode` on both backends
    # too and is pinned by the solver-option effectiveness contract and the
    # pair-schedule receipt testsets; its per-pair kick has no mesh, no cache
    # and no inner map to split, so the bitwise schedule claim made here is the
    # PIC family's and the spectral solver's. A fifth solver lands here red.
    @test Set(nameof(typeof(mk())) for (_, mk, _) in families) ==
          setdiff(Set(nameof.(Octopus._concrete_octopus_subtypes(Octopus.AbstractPoissonSolver))), Set([:GaussianPoissonSolver]))
    for (label, mk, consumer) in families
        seq = run_collide(mk(batch_mode=:sequential), nthr, consumer)
        wf = run_collide(mk(batch_mode=:wavefront), nthr, consumer)
        @test same(seq, wf)
        # The sequential reference is worker-invariant too (it is what the
        # thread-count pins elsewhere compare against).
        @test same(run_collide(mk(batch_mode=:sequential), 1, consumer), seq)
        # `batch_mode` in a receipt is what RAN (a literal in the branch that
        # executed) and `requested` is the field: an echo of the field would
        # satisfy the effectiveness contract's consumer check by construction.
        @test length(seq[4]) == 1 && length(wf[4]) == 1
        @test seq[4][1].batch_mode === :sequential
        @test seq[4][1].requested === :sequential
        @test seq[4][1].batches == 0
        @test wf[4][1].batch_mode === :wavefront
        @test wf[4][1].requested === :wavefront
        @test wf[4][1].pairs == 25 && seq[4][1].pairs == 25
        @test 1 <= wf[4][1].batches < wf[4][1].pairs
        @test wf[4][1].widest_batch >= 2
        # The keyword is the schedule and the pool is the width: `:wavefront`
        # batches at ONE worker too (a width-1 pool runs the batches one pair
        # at a time), so a schedule comparison is real at any thread count and
        # never degenerates into two sequential runs agreeing with themselves.
        wf1 = run_collide(mk(batch_mode=:wavefront), 1, consumer)
        @test same(wf1, seq)
        @test wf1[4][1].batch_mode === :wavefront
        @test wf1[4][1].batches == wf[4][1].batches
        # The PIC receipts carry the worker split; the spectral receipt has
        # none (its 6D loop has one schedule) -- an exemption asserted, not a
        # body skipped silently (2026-10-18 audit F-219/U36-4).
        @test haskey(wf1[4][1], :pair_workers) == (label !== :spectral)
        if haskey(wf1[4][1], :pair_workers)
            @test wf1[4][1].pair_workers == 1
            # ...and hands the inner maps the whole pool, as the sequential
            # loop does; at one worker that pool is one.
            @test wf1[4][1].inner_workers == 1
        end
    end

    # The sequential arm's per-particle maps only split above
    # `_STRONG_STRONG_PARALLEL_KICK_MIN` particles per slice (4096), so the
    # arms above (1800 per slice) never reach the chunked inner map. Size one
    # arm past it, and assert on the receipt that the sequential loop really
    # threaded its inner maps while the batched loop pinned them to one: the
    # bit-identity claim then covers the chunked map against the serial one,
    # which is the `_pic_map_particles` invariant on the collide path.
    let slc3 = LongitudinalSlicing(nslices=3, method=:equal_count)
        mk3(; kw...) = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                                        grid=(16, 16), green_cache=true, slicing=slc3; kw...)
        seq = run_collide(mk3(batch_mode=:sequential), nthr, :pic_pair_schedule; n=27000)
        wf = run_collide(mk3(batch_mode=:wavefront), nthr, :pic_pair_schedule; n=27000)
        @test same(seq, wf)
        @test seq[4][1].batch_mode === :sequential
        @test seq[4][1].inner_workers == nthr
        @test wf[4][1].batch_mode === :wavefront
        if nthr > 1
            @test wf[4][1].pair_workers > 1
            @test wf[4][1].inner_workers == 1
        else
            @test_skip "one thread: the sequential/batched worker split is not observable (2026-10-18 audit F-219/U36-5)"
        end
    end

    # `:sequential` sizes a one-workspace pool, and the request is read beside
    # the mesh constraint rather than instead of it.
    @test Octopus._pic_pool_size(PICPoissonSolver(slicing=slc, batch_mode=:sequential)) == 1
    @test !Octopus._pic_batching_requested(PICPoissonSolver(slicing=slc, batch_mode=:sequential))
    @test Octopus._pic_batching_requested(PICPoissonSolver(slicing=slc))
    @test !Octopus._pic_batching_requested(PICPoissonSolver(slicing=slc, interaction_grid=:source_slice))

    # `:source_slice` cannot batch whatever is asked: the receipt shows the
    # request beside the schedule that ran, and the report calls the option
    # inactive rather than resolved.
    let s = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(16, 16),
                             interaction_grid=:source_slice, slicing=slc)
        r = run_collide(s, nthr, :pic_pair_schedule)
        @test length(r[4]) == 1
        @test r[4][1].requested === :wavefront
        @test r[4][1].batch_mode === :sequential
        entry(solver, backend) = only(filter(e -> e.name === :batch_mode,
                                             collect(configuration_report(solver; backend=backend))))
        @test entry(s, CPUThreadsBackend).status === :inactive_dependency
        @test entry(PICPoissonSolver(slicing=slc), CPUThreadsBackend).status === :resolved
        @test entry(PICPoissonSolver(slicing=slc), Octopus.CUDABackend).status === :resolved
        @test entry(GaussianPICPoissonSolver(slicing=slc), CPUThreadsBackend).status === :resolved
        @test entry(GaussianPICPoissonSolver(slicing=slc), CPUThreadsBackend).consumer === :pic_pair_schedule

        # Spectral: the keyword is new there. Inert on the transverse-only map
        # (order-free by construction -- the receipt says so) and on CUDA (one
        # workspace, one schedule), and the report says both.
        @test SpectralPoissonSolver().batch_mode === :wavefront
        @test_throws ArgumentError SpectralPoissonSolver(batch_mode=:bogus)
        t = SpectralPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(32, 32),
                                  longitudinal_kick=false, batch_mode=:sequential, slicing=slc)
        rt = run_collide(t, nthr, :spectral_pair_schedule)
        @test length(rt[4]) == 1
        @test rt[4][1].batch_mode === :order_free
        @test rt[4][1].requested === :sequential
        @test entry(t, CPUThreadsBackend).status === :inactive_dependency
        @test entry(SpectralPoissonSolver(), CPUThreadsBackend).status === :resolved
        @test entry(SpectralPoissonSolver(), Octopus.CUDABackend).status === :inactive_backend
    end
end
@testset "Every solver's pair-schedule receipt has one shape" begin
    # DERIVED from the solver tree and from each schema's declared consumer,
    # so a new solver without the keyword, a renamed receipt, or a route that
    # copies the field into the receipt instead of recording what it RAN fails
    # here rather than drifting. `batch_mode` in the receipt is the schedule
    # that ran; the request sits beside it in `requested`.
    slc = LongitudinalSlicing(nslices=3, method=:equal_count)
    s(scale, phase, n) = [scale * sin(0.7 * i + phase) for i in 1:n]
    mkb(n) = begin
        z = [2.0e-2 * sin(0.7 * i + 2.0) + 1.0e-3 * sin(3.1 * i) for i in 1:n]
        rep = Phase6DRep(s(1.0e-4, 0.0, n), s(1.0e-5, 0.3, n), s(1.0e-4, 0.9, n),
                         s(1.0e-5, 1.2, n), z, s(1.0e-4, 2.5, n))
        Beam(rep, CPUThreadsBackend; npart=n)   # coordinate-only (API migration stage 4): the solvers give kbb1, kbb2
    end
    shape = (:batch_mode, :requested, :pairs, :batches, :widest_batch)
    solvers = Octopus._solver_contract_types()
    @test length(solvers) >= 4
    for T in solvers
        schema = solver_option_schema(T)
        @test haskey(schema, :batch_mode)
        haskey(schema, :batch_mode) || continue
        meta = schema.batch_mode
        @test CPUThreadsBackend in meta.supported_backends
        @test meta.category in (:execution, :performance)
        @test meta.consumer !== :solver_runtime && meta.consumer !== :unspecified
        for mode in (:sequential, :wavefront)
            kw = (kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, slicing=slc, batch_mode=mode)
            solver = haskey(schema, :grid) ? T(; grid=(16, 16), kw...) : T(; kw...)
            b1, b2 = mkb(3000), mkb(3000)
            audit = Octopus.ExecutionAudit()
            Octopus.with_execution_audit(audit) do
                collide!(solver, b1, b2, CPUThreadsBackend)
            end
            receipts = [r.values for r in Octopus.execution_receipts(audit)
                        if r.consumer === meta.consumer && r.backend === CPUThreadsBackend]
            @test length(receipts) == 1
            isempty(receipts) && continue
            v = receipts[1]
            @test all(k -> haskey(v, k), shape)
            @test v.requested === mode
            # At the defaults every solver honours the request on CPU, so what
            # ran IS what was asked; the two inactive cases are pinned above.
            @test v.batch_mode === mode
            @test v.pairs == 9
            @test (v.batch_mode === :wavefront) == (v.batches > 0)
        end
    end
end
@testset "The CUDA interaction routes are one derived source covering every solver (U37-10)" begin
    # Plan step 4 (owner decision 18; the 2026-10-18 audit's lead U37-10): src/ had
    # no route table -- the routes are the cross-product of PIC's four `cuda_*`
    # flags and `batch_mode`, Gaussian-PIC's `batch_mode` and indexed flag, the
    # soft-Gaussian's schedule and the spectral solver's 6D/transverse split -- so
    # six GPU testsets of this file and the pair-schedule arms below each re-listed
    # the subset their author remembered (five, three, three, three, six and four
    # option sets; a comment counted "five CUDA interaction routes" over a list of
    # six). The routes now come from ONE function, `_cuda_interaction_routes`,
    # derived from `_cuda_route` (the rule the CUDA collides branch on) over
    # `_cuda_route_selectors`; every route testset reads it, each keeping a subset
    # by a stated filter. This is its coverage tripwire, on every machine.
    solvers = Octopus._solver_contract_types()
    @test length(solvers) >= 4
    # (1) Every solver the contracts derive has routes. There is no fallback
    #     method, so a new solver without one is named here.
    missing_routes = [nameof(S) for S in solvers if !hasmethod(Octopus._cuda_route_selectors, Tuple{Type{S}})]
    @testset let missing_routes = missing_routes
        @test isempty(missing_routes)
    end
    @test Set(r.solver for r in Octopus._cuda_interaction_routes()) == Set(solvers)
    for S in solvers
        hasmethod(Octopus._cuda_route_selectors, Tuple{Type{S}}) || continue
        routes = Octopus._cuda_interaction_routes(S)
        schema = solver_option_schema(S)
        @test !isempty(routes) && isempty(first(routes).options)   # the default route first
        @test allunique([r.route for r in routes])
        @test all(k -> haskey(schema, k), keys(Octopus._cuda_route_selectors(S)))
        # each entry's keyword set selects its route
        @test all(r -> Octopus._cuda_route(S(; r.options...)) == r.route, routes)
        # (2) COVERAGE against an enumeration that does not read the selectors:
        #     every Bool option of the solver's schema and both schedules. A
        #     combination whose route is missing from the source fails here with
        #     its keywords named; a constructor refusal is counted, not skipped.
        dims = Pair{Symbol,Tuple}[n => (true, false) for (n, m) in pairs(schema) if m.option_type === Bool]
        haskey(schema, :batch_mode) && push!(dims, :batch_mode => (:wavefront, :sequential))
        known = Set(r.route for r in routes)
        unenumerated = Any[]
        refused = 0
        for combo in Iterators.product(last.(dims)...)
            kw = NamedTuple{Tuple(first.(dims))}(combo)
            solver = try
                S(; kw...)
            catch err
                err isa ArgumentError || rethrow()
                refused += 1
                continue
            end
            route = Octopus._cuda_route(solver)
            route in known || push!(unenumerated, kw => route)
        end
        @testset let solver = nameof(S), unenumerated = unenumerated, refused = refused
            @test isempty(unenumerated)
            @test refused == 0
        end
    end
    # (3) The PIC route rule is the collides' own: detailed timing (a run-time
    #     diagnostic, no solver option) turns the async routes off, so the
    #     default flags then run the synchronous wavefront route.
    @test Octopus._cuda_pic_route(PICPoissonSolver(); detailed_timing=true) ==
          only(r.route for r in Octopus._cuda_interaction_routes(PICPoissonSolver)
               if r.options == (cuda_async=false,))
    # (4) The configuration report's activity of the three dependent flags reads
    #     the same rule (`_pic_option_active`); held here to the documented
    #     dependency chain, written out, over all 32 flag combinations.
    for bm in (:wavefront, :sequential), a in (true, false), b in (true, false),
        w in (true, false), i in (true, false)
        s = PICPoissonSolver(batch_mode=bm, cuda_async=a, cuda_batch_fft=b,
                             cuda_wavefront_fft=w, cuda_indexed_wavefront=i)
        @test Octopus._pic_option_active(:cuda_batch_fft, s) == a
        @test Octopus._pic_option_active(:cuda_wavefront_fft, s) == (bm === :wavefront && a && b)
        @test Octopus._pic_option_active(:cuda_indexed_wavefront, s) == (bm === :wavefront && a && b && w)
    end
end
@testset "CUDA routes record the pair schedule for every solver" begin
    # The device half of the same claim: the receipt named by each schema's
    # consumer is emitted on CUDA too, carrying the requested mode, so the
    # effectiveness contract can certify the option on both backends through
    # ONE consumer name (`_solver_contract_receipt_carries` filters by backend
    # before it matches the name).
    #
    # The arms are EVERY CUDA interaction route of every solver, from the one
    # route source (`_cuda_interaction_routes`; until plan step 4 a hand list of
    # six, 2026-10-18 audit F-221/U37-10), and each run is held to the route the
    # source predicts: the pair-schedule receipt's `batch_mode` (what ran) and,
    # on the PIC family, the `:cuda_pic_algorithm` receipt's flags. Where the
    # request is inert on the device (the spectral solver: one schedule), the
    # other request runs too and must change nothing but `requested`.
    sl = LongitudinalSlicing(nslices=3, method=:normal_quantile, center_position=:centroid)
    arms = Octopus._cuda_interaction_routes()
    @test Set(r.solver for r in arms) == Set(Octopus._solver_contract_types())
    # Gaussian-PIC keeps `batch_mode` on its composed PIC solver
    requested(s) = s isa GaussianPICPoissonSolver ? s.pic.batch_mode : s.batch_mode
    mk(S, options) = haskey(solver_option_schema(S), :grid) ?
        S(; slicing=sl, grid=S <: SpectralPoissonSolver ? (32, 32) : (16, 16), options...) :
        S(; slicing=sl, options...)
    if CUDA_TESTS_ACTIVE
        function beams()
            set_global_rng!(seed=11, method=:philox)
            e = Beam(2000, CUDAExecutionPolicy(), Float64; beta=(1.0, 1.0, 10.0),
                     alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 1.0e-2) .^ 2 ./ (1.0, 1.0, 10.0), cutoff=5.0,
                     rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            p = Beam(2000, CUDAExecutionPolicy(), Float64; beta=(1.0, 1.0, 10.0),
                     alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 1.0e-2) .^ 2 ./ (1.0, 1.0, 10.0), cutoff=5.0,
                     rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=1.7e11)
            return e, p
        end
        for r in arms
            requests = Any[r.options]
            flipped = merge(r.options, (batch_mode=requested(mk(r.solver, r.options)) === :wavefront ?
                                                    :sequential : :wavefront,))
            Octopus._cuda_route(mk(r.solver, flipped)) == r.route && push!(requests, flipped)
            for options in requests
                solver = mk(r.solver, options)
                consumer = solver_option_schema(typeof(solver)).batch_mode.consumer
                e, p = beams()
                audit = Octopus.ExecutionAudit()
                Octopus.with_execution_audit(audit) do
                    collide!(solver, e, p, Octopus.CUDABackend)
                    Octopus.CUDA.synchronize()
                end
                receipts = [x.values for x in Octopus.execution_receipts(audit)
                            if x.consumer === consumer && x.backend === Octopus.CUDABackend]
                algorithm = [x.values for x in Octopus.execution_receipts(audit)
                             if x.consumer === :cuda_pic_algorithm && x.backend === Octopus.CUDABackend]
                @testset let solver_type = nameof(r.solver), options = options
                    @test length(receipts) == 1
                    if length(receipts) == 1
                        @test receipts[1].requested === requested(solver)
                        @test receipts[1].batch_mode === r.route.batch_mode
                        @test receipts[1].pairs == 9
                        @test (receipts[1].batch_mode === :wavefront) == (receipts[1].batches > 0)
                    end
                    if r.solver <: Union{PICPoissonSolver,GaussianPICPoissonSolver}
                        @test length(algorithm) == 1
                        length(algorithm) == 1 &&
                            @test all(k -> getproperty(algorithm[1], k) === getproperty(r.route, k), keys(r.route))
                        # and nothing beside the route but the timing switch: the
                        # Gaussian-PIC receipt echoed three flags its route refuses
                        # unless at their defaults until plan step 5b
                        length(algorithm) == 1 &&
                            @test isempty(setdiff(keys(algorithm[1]), (keys(r.route)..., :detailed_timing)))
                    end
                end
            end
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "The :cuda_pic_algorithm receipts carry their route, and the launch-config contract expects the route (plan step 5b)" begin
    # Plan step 5b, two hand copies of one source. (1) The Gaussian-PIC route's
    # `:cuda_pic_algorithm` receipt echoed `cuda_async`, `cuda_batch_fft` and
    # `cuda_wavefront_fft`, which that route refuses unless at their defaults,
    # so the three fields always read `true` and recorded nothing that ran (plan
    # step 4's lead A1-3; the owner's answer 9 dropped them): it records its
    # route, `_cuda_gpic_route`, now. (2) The launch-config effectiveness
    # contract spelled the expected flags of its two fixed solvers by hand
    # (lead A1-4); it asks `_cuda_pic_algorithm_ran`, which compares every key
    # of `_cuda_pic_route`. Through the parser, so a CPU-only process holds it:
    # (a) every `:cuda_pic_algorithm` receipt in src/ records either a literal
    # whose keys are the PIC route's plus `detailed_timing`, or the variable
    # `route` bound to `_cuda_gpic_route` in the same function; the scan sees
    # all three sites. (b) No code in src/contracts reads a route flag off a
    # receipt's `values` by hand, and the contract asks the derived check for
    # both of its solvers.
    pic_keys = Set((keys(Octopus._cuda_pic_route(PICPoissonSolver()))..., :detailed_timing))
    gpic_keys = Set(keys(Octopus._cuda_gpic_route(GaussianPICPoissonSolver())))
    receipt_violations(files) = begin
        sites = _src_expr_sites(files) do ex
            ex.head === :call && _callee_name(ex.args[1]) === :_record_execution! &&
                length(ex.args) == 4 && ex.args[2] == QuoteNode(:cuda_pic_algorithm)
        end
        bound = Set(x.func for x in _src_expr_sites(files) do ex
                        ex.head === :(=) && ex.args[1] === :route && ex.args[2] isa Expr &&
                            ex.args[2].head === :call && _callee_name(ex.args[2].args[1]) === :_cuda_gpic_route
                    end)
        bad = String[]
        for site in sites
            x = site.expr.args[4]
            ok = if x isa Expr && x.head === :tuple && all(a -> a isa Expr && a.head === :(=), x.args)
                Set(a.args[1] for a in x.args) == pic_keys
            else
                x === :route && site.func in bound
            end
            ok || push!(bad, "$(site.file):$(site.line) in $(site.func)")
        end
        (sites=length(sites), bad=bad)
    end
    found = receipt_violations(_src_jl_files())
    @test found.sites == 3                  # two PIC routes and the Gaussian-PIC route
    @testset let receipts_off_route = found.bad
        @test isempty(found.bad)
    end
    @test gpic_keys == Set((:batch_mode, :cuda_indexed_wavefront))
    hand_reads(files) = ["$(x.file):$(x.line) in $(x.func)" for x in _src_expr_sites(files) do ex
        ex.head === :. && length(ex.args) == 2 && ex.args[2] isa QuoteNode && ex.args[2].value in pic_keys &&
            ex.args[1] isa Expr && ex.args[1].head === :. && length(ex.args[1].args) == 2 &&
            ex.args[1].args[2] == QuoteNode(:values)
    end]
    contracts = _src_jl_files(joinpath("src", "contracts"))
    @testset let hand_spelled_flags = hand_reads(contracts)
        @test isempty(hand_reads(contracts))
    end
    asks = filter(x -> x.func !== :_cuda_pic_algorithm_ran,      # not its own signature
                  _src_expr_sites(ex -> ex.head === :call && _callee_name(ex.args[1]) === :_cuda_pic_algorithm_ran,
                                  contracts))
    @test length(asks) == 2
    # the derived check compares every key of the route: a receipt off by any one
    # flag, or missing one, is not the route
    solver = PICPoissonSolver(grid=(16, 16), cuda_indexed_wavefront=false)
    route = Octopus._cuda_pic_route(solver)
    @test Octopus._cuda_pic_algorithm_ran(merge(route, (detailed_timing=false,)), solver)
    for k in keys(route)
        v = getproperty(route, k)
        flipped = merge(route, NamedTuple{(k,)}((v isa Bool ? !v : v === :wavefront ? :sequential : :wavefront,)))
        missing_key = Base.structdiff(route, NamedTuple{(k,)})
        @testset let key = k
            @test !Octopus._cuda_pic_algorithm_ran(flipped, solver)
            @test !Octopus._cuda_pic_algorithm_ran(missing_key, solver)
        end
    end
end
@testset "The spectral pair-schedule receipt has one shape on every route and backend (F-39)" begin
    # 2026-10-18 audit F-39 (U7-5): the CPU spectral routes recorded eight keys
    # (`ranks`, `exchange`, `schedule` beside the five every solver shares) and
    # the two CUDA routes five, under a comment promising "one receipt shape
    # across the routes ... so a test reads the same key whichever ran": a
    # reader keyed on `exchange` or `schedule` saw nothing on CUDA. The shape
    # is ONE function now, `_spectral_pair_schedule_receipt`, that every site
    # builds through; the source half derives the sites from the three
    # spectral files, the route half reads the key set back on both backends.
    shape = keys(Octopus._spectral_pair_schedule_receipt(
        batch_mode=:sequential, requested=:sequential, pairs=1, batches=0, widest_batch=0,
        ranks=1, exchange=:none, schedule=:none))
    @test shape == (:batch_mode, :requested, :pairs, :batches, :widest_batch, :ranks, :exchange, :schedule)
    # (1) SOURCE: no site in the spectral files hands `_record_execution!` a
    #     literal pair-schedule tuple; every one goes through the builder.
    builder_sites = 0
    literal_sites = String[]
    for file in ("spectral.jl", "spectral_sliced.jl", "spectral_cuda.jl")
        lines = readlines(joinpath(pkgdir(Octopus), "src", "tasks", "strongstrong", file))
        for (i, line) in enumerate(lines)
            occursin("_record_execution!(:spectral_pair_schedule", line) || continue
            window = join(lines[i:min(i + 3, end)], " ")
            if occursin("_spectral_pair_schedule_receipt(", window)
                builder_sites += 1
            else
                push!(literal_sites, "$(file):$(i)")
            end
        end
    end
    @test builder_sites >= 5           # CPU transverse, CPU 6D, sliced, CUDA transverse, CUDA 6D
    @testset let literal_sites = literal_sites
        @test isempty(literal_sites)
    end
    # (2) The CPU routes, read back: transverse and 6D undivided carry the
    #     full shape with the undivided values.
    s(scale, phase, n) = [scale * sin(0.7 * i + phase) for i in 1:n]
    mkb(n) = begin
        z = [2.0e-2 * sin(0.7 * i + 2.0) + 1.0e-3 * sin(3.1 * i) for i in 1:n]
        rep = Phase6DRep(s(1.0e-4, 0.0, n), s(1.0e-5, 0.3, n), s(1.0e-4, 0.9, n),
                         s(1.0e-5, 1.2, n), z, s(1.0e-4, 2.5, n))
        Beam(rep, CPUThreadsBackend; npart=n)   # coordinate-only (API migration stage 4): the solvers give kbb1, kbb2
    end
    slc = LongitudinalSlicing(nslices=3, method=:equal_count)
    receipt(solver, backend, b1, b2) = begin
        audit = Octopus.ExecutionAudit()
        Octopus.with_execution_audit(audit) do
            collide!(solver, b1, b2, backend)
        end
        rs = [r.values for r in Octopus.execution_receipts(audit)
              if r.consumer === :spectral_pair_schedule && r.backend === backend]
        @test length(rs) == 1
        isempty(rs) ? nothing : rs[1]
    end
    for lk in (true, false)
        sp = SpectralPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(32, 32),
                                   slicing=slc, longitudinal_kick=lk)
        v = receipt(sp, CPUThreadsBackend, mkb(3000), mkb(3000))
        @test v !== nothing && keys(v) == shape
        v === nothing || @test v.exchange === :none && v.schedule === :none && v.ranks == 1
    end
    # (3) DEVICE: the same key set on CUDA, with the values the device can
    #     honestly give -- one rank, no exchange, no loop to choose.
    if CUDA_TESTS_ACTIVE
        to_cuda(b) = Octopus._strong_strong_contract_beam(b, Octopus.CUDABackend)
        for lk in (true, false)
            sp = SpectralPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(32, 32),
                                       slicing=slc, longitudinal_kick=lk)
            v = receipt(sp, Octopus.CUDABackend, to_cuda(mkb(3000)), to_cuda(mkb(3000)))
            @test v !== nothing && keys(v) == shape
            v === nothing || @test v.exchange === :none && v.schedule === :none && v.ranks == 1
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "No constant switch hides a live branch in the strong-strong solvers (plan step 4)" begin
    # Plan step 4 (owner decision 18: "a measured verdict: removed if unused,
    # declared otherwise"). `_cuda_pic_async_luminosity_enabled() = false`
    # (pic_cuda.jl) kept an `@async` luminosity branch at three sites (the PIC
    # gathered wavefront, both Gaussian-PIC wavefronts) that nothing could reach,
    # the class fix batch 3 removed twice (F-13, F-15). Measured with the switch
    # flipped by redefinition, interleaved, 500k particles per beam, 15 slices, six
    # pairs: the luminosity equal at the run-to-run floor, the per-turn medians
    # +1.4 %, -12.4 % and -2.6 % against the synchronous arm, under the 5 % the
    # verdict rule asked for -- removed. The last one, the always-on switch of the
    # fused wavefront Green build, went in plan step 5 by the same rule: per-pair
    # Green FFTs measured +11 % (non-indexed wavefront) and +61 % (indexed) per
    # turn at 500k particles, 15 slices, grid 128x128, `green_cache = false`,
    # equal within the run-to-run floor, so the fused build stayed as the plain
    # code (pic_cuda.jl, the comment "The last constant switch"). The
    # source half, through the parser: a zero-argument method of the
    # strong-strong files returning a Bool literal is such a switch; none is
    # allowed, so a new one fails by name.
    switches = _src_expr_sites(_src_jl_files(joinpath("src", "tasks", "strongstrong"))) do ex
        ex.head === :(=) && ex.args[1] isa Expr && ex.args[1].head === :call &&
            length(ex.args[1].args) == 1 && ex.args[2] isa Expr && ex.args[2].head === :block &&
            any(a -> a isa Bool, ex.args[2].args) && all(a -> a isa Bool || a isa LineNumberNode, ex.args[2].args)
    end
    names = sort([string(s.func) for s in switches])
    @testset let constant_switches = names
        @test isempty(names)
    end
    @test !isdefined(Octopus, :_cuda_pic_async_luminosity_enabled)
end
@testset "The CUDA PIC routes thread no dead cache argument (plan step 5b)" begin
    # Plan step 5's question 2, the owner's item (s): every CUDA PIC route took a
    # positional `green_cache` that `_cuda_pic_green_cache`/`_cuda_pic_green_cache!`
    # always set to `nothing` (the CUDA cache lives in the workspace), reported
    # by `_cuda_pic_report_green_cache` and forwarded to the mesh sizing by
    # `_cuda_pic_cached_interaction_grids`, which returned no Green FFT whatever
    # it got. All four helpers and the argument are gone; the live cache is the
    # workspace's `mesh_green_cache`, handed on as `mesh_cache`. Through the
    # parser, over the whole of src/ (it must SEE the CUDA files' routes): no
    # method defined in a CUDA file takes an argument named `green_cache`, and no
    # method of the four names is defined or called anywhere.
    argnames(ex) = begin
        sig = ex.args[1]
        while sig isa Expr && sig.head in (:where, :(::))
            sig = sig.args[1]
        end
        names = Symbol[]
        name_of(a) = a isa Symbol ? a :
                     a isa Expr && a.head in (:(::), :kw) && a.args[1] isa Symbol ? a.args[1] :
                     a isa Expr && a.head === :kw ? name_of(a.args[1]) : nothing
        for a in sig.args[2:end]
            if a isa Expr && a.head === :parameters
                foreach(k -> (n = name_of(k); n === nothing || push!(names, n)), a.args)
            else
                n = name_of(a); n === nothing || push!(names, n)
            end
        end
        names
    end
    dead_cache_sites(files) = begin
        cuda_files = filter(f -> occursin("cuda", basename(f)), files)
        defs = _src_expr_sites(ex -> _defined_function_name(ex) !== nothing, cuda_files)
        with_arg = ["$(d.file):$(d.line) $(d.func)" for d in defs if :green_cache in argnames(d.expr)]
        removed = (:_cuda_pic_green_cache, :_cuda_pic_green_cache!, :_cuda_pic_report_green_cache,
                   :_cuda_pic_cached_interaction_grids)
        named = ["$(x.file):$(x.line) $(x.func)" for x in _src_expr_sites(files) do ex
                     (_defined_function_name(ex) in removed) ||
                     (ex.head === :call && _callee_name(ex.args[1]) in removed)
                 end]
        (cuda_defs=length(defs), with_arg=with_arg, named=named)
    end
    found = dead_cache_sites(_src_jl_files())
    @test found.cuda_defs > 100                      # the scan sees the CUDA files' routes
    @testset let dead_cache_argument = found.with_arg, removed_helpers = found.named
        @test isempty(found.with_arg)
        @test isempty(found.named)
    end
    # the live cache is still threaded: the sequential route hands the workspace's
    # cache to the node meshes and the slice-pair lookups as `mesh_cache`
    mesh_args = _src_expr_sites(ex -> _defined_function_name(ex) !== nothing,
        [joinpath(pkgdir(Octopus), "src", "tasks", "strongstrong", "pic_cuda.jl")])
    @test count(d -> :mesh_cache in argnames(d.expr), mesh_args) >= 6
end
@testset "The CPU Green cache refuses a cache of another element type on every interaction grid (plan step 5b)" begin
    # Plan step 5's question 3, the owner's item (t): the slice-pair and
    # source-slice meshes (`_pic_cached_green!`) tested `cache isa
    # _PICGreenCache{T}` and, on a cache of another element type, ran
    # uncached without a word, where the node route asserted. Both ask
    # `_pic_green_cache_of` now: a loud internal error naming both types.
    slc = LongitudinalSlicing(nslices=3, method=:equal_area)
    T = Float32
    bounds = (T(-1.0e-4), T(1.0e-4), T(-2.0e-5), T(2.0e-5), T(-1.2e-4), T(1.1e-4), T(-2.1e-5), T(1.9e-5))
    sb = (xmin=bounds[1], xmax=bounds[2], ymin=bounds[3], ymax=bounds[4])
    fb = (xmin=bounds[5], xmax=bounds[6], ymin=bounds[7], ymax=bounds[8])
    for grid in (:slice_pair, :source_slice, :node)
        solver = PICPoissonSolver(grid=(16, 16), slicing=slc, interaction_grid=grid)
        sg, fg = Octopus._pic_interaction_grids(solver, bounds...)
        ws = Octopus._pic_cpu_workspace(T, 16, 16)
        cache64 = Octopus._pic_green_cache(solver, Float64)
        err = try
            grid === :node ?
                Octopus._pic_node_mesh(cache64, solver, T, (1, 1, 1), sg, fg, sb, fb) :
                Octopus._pic_cached_green!(ws, solver, T, cache64, (1, 1, 1), sg, fg, sb, fb)
            nothing
        catch e
            e
        end
        @testset let interaction_grid = grid
            @test err isa ErrorException
            @test err isa ErrorException && occursin("internal error", err.msg) &&
                  occursin("Float64 entries", err.msg) && occursin("Float32 mesh", err.msg) &&
                  occursin(repr(grid), err.msg)
            @test isempty(cache64.entries) && cache64.misses == 0     # nothing built into it
            # a cache of the mesh's own type still serves: a miss, then a hit
            cache32 = Octopus._pic_green_cache(solver, T)
            for _ in 1:2
                grid === :node ?
                    Octopus._pic_node_mesh(cache32, solver, T, (1, 1, 1), sg, fg, sb, fb) :
                    Octopus._pic_cached_green!(ws, solver, T, cache32, (1, 1, 1), sg, fg, sb, fb)
            end
            @test (cache32.hits, cache32.misses, cache32.rebuilds) == (1, 1, 0)
        end
    end
    # `nothing` (green_cache = false) and a missing key still run uncached
    solver = PICPoissonSolver(grid=(16, 16), slicing=slc, green_cache=false)
    sg, fg = Octopus._pic_interaction_grids(solver, bounds...)
    ws = Octopus._pic_cpu_workspace(T, 16, 16)
    @test Octopus._pic_cached_green!(ws, solver, T, nothing, (1, 1, 1), sg, fg, sb, fb)[3] isa Matrix{Complex{T}}
end
@testset "One explicit Float64 kick scale beside a derived Float32 one runs, both directions cached, on the CPU PIC and Gaussian-PIC collides (plan step 5b's review, lead R2-6)" begin
    # Float32 beams with `kbb1` explicit (Float64) and `kbb2` derived (Float32): the collide's working type is
    # Float64 and its Green cache `_PICGreenCache{Float64}`, while the `:slice_pair`/`:source_slice` direction
    # kicked by the raw derived scale sized its mesh in Float32. Before plan step 5b that direction ran uncached
    # without a word; after item (t) the collide threw the cache's internal error (red on 2b096fd:
    # "internal error: the PIC Green cache handed to a Float32 mesh ..."). Both scales were then converted to the
    # working type at the collide, so both directions meshed in it and were cached. Since the owner's answer 3 of
    # 2026-12-07 the working type is the beams' (`_collide_working_type`), so the one cache is Float32 here; since
    # the owner's rule of the same day (one numeric type, plan step 7) the untyped solver is rebuilt in the beams'
    # type before the collide (`_resolve_solver_type`), so the "explicit Float64" kbb1 enters as its Float32 value.
    O = Octopus
    slc = LongitudinalSlicing(nslices=3, method=:equal_area)
    L6(dmu) = Linear6DSpec{Float32}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0), dmu=dmu)
    line(solver) = (L6((0.31, 0.27, 0.02)), StrongStrongCollision(:ip; poisson_solver=solver), L6((0.11, 0.07, 0.01)))
    function beams()
        set_global_rng!(seed=4242, method=:philox)
        policy = CPUThreadsExecutionPolicy(threads=1)
        b1 = Beam(256, policy, Float32; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6),
                  npart=1.0e11, charge=-1.0, mc2=EMASS_EV, E0=10.0e9)
        b2 = Beam(192, policy, Float32; rng_id=2, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6),
                  npart=1.0e11, charge=1.0, mc2=PMASS_EV, E0=275.0e9)
        return b1, b2, policy
    end
    function run(solver)
        b1, b2, policy = beams()
        task = StrongStrongTask(line(solver), line(solver); policy=policy)
        err = try
            execute!(task, b1, b2; turns=2)
            nothing
        catch e
            e
        end
        return (; b1, b2, task, err)
    end
    coords(b) = (b.rep.x, b.rep.px, b.rep.y, b.rep.py, b.rep.z, b.rep.pz)
    cache_of(task) = only(v for v in values(task.runtime_cache) if v isa O._PICGreenCache)
    old_seed, old_method = global_rng_seed(), global_rng_method()
    try
        for (name, mk) in (("PIC :slice_pair", kw -> PICPoissonSolver(; grid=(16, 16), slicing=slc, kw...)),
                           ("PIC :source_slice", kw -> PICPoissonSolver(; grid=(16, 16), slicing=slc,
                                                                         interaction_grid=:source_slice, kw...)),
                           ("Gaussian-PIC", kw -> GaussianPICPoissonSolver(; grid=(16, 16), slicing=slc, kw...)))
            b1, b2, _ = beams()
            pic = mk(NamedTuple())
            pic = pic isa GaussianPICPoissonSolver ? pic.pic : pic
            k1 = O._strong_strong_kbb1(pic, b1, b2)                  # the derived physical scales, Float32
            k2 = O._strong_strong_kbb2(pic, b1, b2)
            mixed = run(mk((kbb1=Float64(k1),)))
            @testset let solver = name
                @test k1 isa Float32 && k2 isa Float32
                @test mixed.err === nothing
                # Both directions cached: entries of both directions in the one cache, in the beams' type
                # (whether turn 2 hits depends on how far this strong fixture moves the beams, so it is not
                # asserted).
                @test cache_of(mixed.task) isa O._PICGreenCache{Float32}
                @test Set(last(k) for k in keys(cache_of(mixed.task).entries)) == Set((1, 2))
                # The same configuration written with both scales explicit at the same values runs the same
                # working type, the same converted scales and the same cache: bit for bit.
                both = run(mk((kbb1=Float64(k1), kbb2=Float64(k2))))
                @test both.err === nothing
                @test all(coords(mixed.b1) .== coords(both.b1)) && all(coords(mixed.b2) .== coords(both.b2))
                # Against `green_cache = false` of the same configuration: at exact reuse (`green_cache_growth = 0`,
                # documented as the uncached result bit for bit on the CPU) the tolerance is zero. At the default
                # growth the cache evaluates the Green function on a larger mesh, a discretisation difference this
                # coarse fixture (grid 16) shows with both scales derived as well (measured: the same 0.70 of the
                # coordinates' rms at the worst particle, mixed or derived), so that arm is not compared here.
                exact = run(mk((kbb1=Float64(k1), green_cache_growth=0.0)))
                uncached = run(mk((kbb1=Float64(k1), green_cache=false)))
                @test exact.err === nothing && uncached.err === nothing
                @test all(coords(exact.b1) .== coords(uncached.b1)) && all(coords(exact.b2) .== coords(uncached.b2))
                @test Set(last(k) for k in keys(cache_of(exact.task).entries)) == Set((1, 2))
            end
        end
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
end
@testset "Every grid solver's collide runs in the beams' type: the untyped solver with scales stated in Float64 is the typed solver's run in the beams' type bit for bit, luminosity included, on every interaction grid (the owner's answer 3 and rule of 2026-12-07)" begin
    # The owner's answer 3 of 2026-12-07 (plan step 5b's question 3): the CPU collides converted no scale. An
    # explicit Float64 `kbb` (the default solver's type) promoted Float32 beams to a Float64 working type in the
    # PIC and Gaussian-PIC collides and to a Float64 kick in the spectral 6D map, and an explicit Float64
    # `luminosity_scale` a Float64 overlap, where every CUDA kernel converted them to the beams' type. Measured
    # on f726c0c with this fixture: 2364 (PIC), 2253 (Gaussian-PIC), 511 (spectral) of 2688 coordinates differ
    # between the two spellings of the same scales. Plan step 6 (unit JF) converted the kick scales at every
    # collide (`_collide_kick_scales`); the owner's rule of the same day (one numeric type through a collision,
    # plan step 7) goes further: a TYPED solver of another type than the beams' is refused (the testsets "One
    # numeric type through ..."), and the UNTYPED solver is rebuilt in the beams' type, every given value
    # converted, the luminosity scale included. So the untyped solver with its scales stated in Float64 is the
    # typed solver of the beams' type with the same values, bit for bit at the consumer boundary (the task's
    # coordinates, the recorded luminosity, the Green cache's type), on every interaction grid, for Float32 and
    # for Float64 beams. (Until the rule the Float32 beams' luminosity under the Float64 scale was a Float64
    # overlap, 9.4e-8 at most from the Float32 one on this fixture.)
    O = Octopus
    # The untyped constructor for `T === nothing`, the typed one otherwise.
    _ss_solver(F, T; kw...) = T === nothing ? F(; kw...) : F{T}(; kw...)
    slc = LongitudinalSlicing(nslices=3, method=:equal_area)
    line(solver, B) = (Linear6DSpec{B}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0), dmu=(0.31, 0.27, 0.02)),
                       StrongStrongCollision(:ip; poisson_solver=solver),
                       Linear6DSpec{B}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0), dmu=(0.11, 0.07, 0.01)))
    function run(solver, B)
        set_global_rng!(seed=4242, method=:philox)
        policy = CPUThreadsExecutionPolicy(threads=1)
        b1 = Beam(256, policy, B; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
        b2 = Beam(192, policy, B; rng_id=2, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
        path = tempname() * ".h5"
        task = StrongStrongTask(line(solver, B), line(solver, B); policy=policy, artifact=path)
        execute!(task, b1, b2; turns=2)
        lum = collect(read(TaskOutput(path), :luminosity; name="ip").value)
        rm(path; force=true)
        caches = [v for v in values(task.runtime_cache) if v isa O._PICGreenCache]
        return (coords=(map(copy, coordinate_arrays(b1.rep))..., map(copy, coordinate_arrays(b2.rep))...),
                lum=lum, caches=caches, b1=b1, b2=b2)
    end
    families = (
        (:pic_slice_pair, (T, s) -> _ss_solver(PICPoissonSolver, T; s..., grid=(16, 16), slicing=slc)),
        (:pic_source_slice, (T, s) -> _ss_solver(PICPoissonSolver, T; s..., grid=(16, 16), slicing=slc,
                                                            interaction_grid=:source_slice)),
        (:pic_node, (T, s) -> _ss_solver(PICPoissonSolver, T; s..., grid=(16, 16), slicing=slc, interaction_grid=:node)),
        (:gaussian_pic, (T, s) -> _ss_solver(GaussianPICPoissonSolver, T; s..., grid=(16, 16), slicing=slc)),
        (:spectral_grid, (T, s) -> _ss_solver(SpectralPoissonSolver, T; s..., grid=(16, 16), slicing=slc)),
        (:spectral_grid_free, (T, s) -> _ss_solver(SpectralPoissonSolver, T; s..., grid=(16, 16), slicing=slc,
                                                                   method=:grid_free)),
        (:spectral_transverse, (T, s) -> _ss_solver(SpectralPoissonSolver, T; s..., grid=(16, 16), slicing=slc,
                                                                    longitudinal_kick=false)))
    s32 = (kbb1=1.0f-6, kbb2=1.0f-6, luminosity_scale=1.0f0)
    s64 = map(Float64, s32)                       # the same values, stated in Float64
    old_seed, old_method = global_rng_seed(), global_rng_method()
    try
        for (family, mk) in families, B in (Float32, Float64)
            untyped = run(mk(nothing, s64), B)    # the untyped solver, its scales stated in Float64
            typed = run(mk(B, map(B, s32)), B)    # the typed solver of the beams' type, the same values
            @testset let family = family, beams = B
                @test eltype(first(untyped.coords)) === B && length(untyped.lum) == 2 && all(untyped.lum .> 0)
                @test all(a == b for (a, b) in zip(untyped.coords, typed.coords))
                @test untyped.lum == typed.lum
                # the luminosity recorded is of the beams' type, widened exactly
                @test all(v -> Float64(B(v)) === v, untyped.lum)
                # the kick scales the collide hands its directions, and the PIC Green cache, in the beams' type
                @test all(k -> k isa B, O._collide_kick_scales(
                    O._resolve_solver_type(mk(nothing, s64), untyped.b1, untyped.b2, "test"), untyped.b1, untyped.b2))
                @test all(c -> c isa O._PICGreenCache{B}, untyped.caches)
                family in (:pic_slice_pair, :pic_source_slice, :pic_node, :gaussian_pic) &&
                    @test length(untyped.caches) == 1
            end
        end
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
end
@testset "The grid solvers' collides read their scales only through the one precision rule, and every solver family is under it or named with its own (the owner's answer 3)" begin
    # `_collide_kick_scales`/`_collide_scale` (slicing.jl) are the rule; each grid solver family names its raw
    # scales in a method of `_collide_raw_kick_scales`. Two derived checks, each shown failing on a synthetic
    # omission: (1) over the solver registry (`_concrete_octopus_subtypes`), every concrete solver has a raw-scale
    # method or is named in `_COLLIDE_KICK_SCALE_OTHER_RULE` (the soft-Gaussian, whose U3-4 rule both backends
    # follow), and none is both; (2) through the parser over src/, a raw grid scale (`_pic_kbb1`, `_pic_kbb2`,
    # `_spectral_kbb1`, `_spectral_kbb2`) is read only inside a `_collide_raw_kick_scales` method, a raw luminosity
    # scale (`_pic_luminosity_scale`, `_spectral_luminosity_scale`) NEVER as the argument of `_collide_scale`,
    # which `_collide_kick_scales` alone calls (plan step 6, review lead R2-1; since the owner's rule of 2026-12-07
    # the solver and so its luminosity scale are in the beams' type before the collide, `_resolve_solver_type`,
    # so the discipline guards the reading order, not a type), and the derivation `_strong_strong_kbb1/2` only by the raw-scale functions,
    # the soft-Gaussian family's collides, the task's preflight and receipt, and the weak-strong-limit
    # contract's Gaussian reference.
    O = Octopus
    other = Dict(O._COLLIDE_KICK_SCALE_OTHER_RULE...)
    has_raw(S) = hasmethod(O._collide_raw_kick_scales, Tuple{S,Beam,Beam})
    coverage(solvers, other; has=has_raw) =
        (uncovered=[S for S in solvers if !haskey(other, S) && !has(S)],
         both=[S for S in solvers if haskey(other, S) && has(S)])
    solvers = O._concrete_octopus_subtypes(O.AbstractPoissonSolver)
    @test PICPoissonSolver in solvers && SpectralPoissonSolver in solvers && GaussianPoissonSolver in solvers
    found = coverage(solvers, other)
    @testset let uncovered = found.uncovered, under_two_rules = found.both
        @test isempty(found.uncovered) && isempty(found.both)
    end
    @test all(S -> S in solvers, keys(other))
    # the synthetic omissions: a family whose method is missing, a family named nowhere, a family under both
    @test coverage(solvers, other; has=S -> S !== SpectralPoissonSolver && has_raw(S)).uncovered ==
          [SpectralPoissonSolver]
    @test coverage(solvers, Dict{Any,String}()).uncovered == [GaussianPoissonSolver]
    @test coverage(solvers, Dict{Any,String}(PICPoissonSolver => "x", GaussianPoissonSolver => "y")).both ==
          [PICPoissonSolver]

    raw_kick = (:_pic_kbb1, :_pic_kbb2, :_spectral_kbb1, :_spectral_kbb2)
    raw_lum = (:_pic_luminosity_scale, :_spectral_luminosity_scale)
    derivation = (:_strong_strong_kbb1, :_strong_strong_kbb2)
    derivation_readers = Set([:_pic_kbb1, :_pic_kbb2, :_spectral_kbb1, :_spectral_kbb2,
                              :_cpu_gaussian_collide!, :_cuda_gaussian_collide_wavefront!,
                              :_cuda_gaussian_collide_sequential!, :_preflight_solver_kbb, :_solver_kick_scales,
                              :_wsl_weakstrong_reference!])
    sweep(files) = begin
        names = (raw_kick..., raw_lum..., derivation..., :_collide_scale)
        callee(x) = _callee_name(x.expr.args[1])
        # a definition's own signature parses as a call of its name: not a read
        sites = filter(x -> callee(x) !== x.func,
                       _src_expr_sites(ex -> ex.head === :call && _callee_name(ex.args[1]) in names, files))
        wrapped = Set{UInt}(objectid(a) for x in sites if callee(x) === :_collide_scale
                            for a in x.expr.args[2:end] if a isa Expr)
        (kick=["$(x.file):$(x.line) $(x.func)" for x in sites
               if callee(x) in raw_kick && x.func !== :_collide_raw_kick_scales],
         lum=["$(x.file):$(x.line) $(x.func)" for x in sites
              if callee(x) in raw_lum && objectid(x.expr) in wrapped],
         lum_reads=count(x -> callee(x) in raw_lum, sites),
         rule_callers=Set(x.func for x in sites if callee(x) === :_collide_scale),
         derivation=["$(x.file):$(x.line) $(x.func)" for x in sites
                     if callee(x) in derivation && !(x.func in derivation_readers)],
         readers=Set(x.func for x in sites if callee(x) in derivation))
    end
    src = sweep(_src_jl_files())
    @testset let raw_kick_reads = src.kick, converted_luminosity_scales = src.lum, derivation_reads = src.derivation
        @test isempty(src.kick) && isempty(src.lum) && isempty(src.derivation)
    end
    @test src.readers == derivation_readers          # no stale entry in the allowed list
    @test src.rule_callers == Set([:_collide_kick_scales])   # the rule converts the kick scales and nothing else
    @test src.lum_reads >= 11                        # the scan sees every collide's luminosity scale, CUDA's too
    # the synthetic omission: a collide that reads a raw scale, a converted luminosity scale, a derivation
    mktempdir() do dir
        file = joinpath(dir, "omission.jl")
        write(file, """
        function _fake_collide!(solver, beam1, beam2)
            kbb1 = _pic_kbb1(solver, beam1, beam2)
            klum = _pic_luminosity_scale(solver, beam1, beam2)
            k2 = _strong_strong_kbb2(solver, beam1, beam2)
            bad = _collide_scale(beam1, beam2, _spectral_luminosity_scale(solver, beam1, beam2, s1, s2))
        end
        """)
        fake = sweep([file])
        @test length(fake.kick) == 1 && occursin("_fake_collide!", only(fake.kick))
        @test length(fake.lum) == 1 && occursin(":5 ", only(fake.lum))
        @test fake.lum_reads == 2 && fake.rule_callers == Set([:_fake_collide!])
        @test length(fake.derivation) == 1 && occursin("_fake_collide!", only(fake.derivation))
    end
end
@testset "The PIC pair-schedule receipt has one shape on every route and backend" begin
    # Plan step 4 (owner decision 18; fix batch 4b's lead SS): the PIC family's
    # `:pic_pair_schedule` receipts were spelled by hand at eight sites in four
    # shapes -- nine keys on the undivided CPU loops (no `schedule`), ten on the
    # slice-aligned collide and the Gaussian-PIC CPU loops, five on the five CUDA
    # sites -- so a reader keyed on `pair_workers`, `exchange` or `schedule` saw
    # nothing on CUDA, and `mpi_seam_check_fixture.jl` papered over the gap with
    # `hasproperty(..., :schedule)`. The shape is ONE builder now,
    # `_pic_pair_schedule_receipt`, the spectral F-39 precedent. (1) ROUTES, read
    # back: every route of both backends records the same key set; on CUDA the
    # routes come from the one route source, `_cuda_interaction_routes`.
    slc = LongitudinalSlicing(nslices=3, method=:equal_count)
    gen(pol) = begin
        set_global_rng!(seed=17, method=:philox)
        (Beam(600, pol, Float64; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11),
         Beam(500, pol, Float64; rng_id=2, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11))
    end
    shapes = Dict{String,Any}()
    record!(label, pol, solver, backend) = begin
        b1, b2 = gen(pol)
        ip = StrongStrongCollision(:ip; poisson_solver=solver)
        audit = Octopus.ExecutionAudit()
        Octopus.with_execution_audit(audit) do
            execute!(StrongStrongTask((ip,), (ip,); policy=pol), b1, b2; turns=1)
        end
        rs = [r.values for r in Octopus.execution_receipts(audit)
              if r.consumer === :pic_pair_schedule && r.backend === backend]
        @testset let route = label
            @test length(rs) == 1
            # `device` says where the particle maps ran (the owner's answer of
            # 2026-12-06 to plan step 4's question 9): true on the device routes
            # only, so `inner_workers = 0` there reads as "on the device"
            isempty(rs) || @test rs[1].device === (backend === Octopus.CUDABackend)
        end
        isempty(rs) || (shapes[label] = keys(rs[1]))
        return rs
    end
    cpu = CPUThreadsExecutionPolicy(threads=1)
    one_rank = MultiProcessExecutionPolicy(threads=1)
    scales = (kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0)
    for (name, mk) in (("PIC", (; kw...) -> PICPoissonSolver(; scales..., slicing=slc, grid=(16, 16), kw...)),
                       ("GaussianPIC", (; kw...) -> GaussianPICPoissonSolver(; scales..., slicing=slc, grid=(16, 16), kw...)))
        for mode in (:wavefront, :sequential)
            record!("$(name) CPU $(mode)", cpu, mk(batch_mode=mode), CPUThreadsBackend)
        end
        # the multi-process policy at one rank runs the slice-aligned collide
        rs = record!("$(name) CPU one-rank multi-process", one_rank, mk(), CPUThreadsBackend)
        isempty(rs) || @test rs[1].ranks == 1
    end
    if CUDA_TESTS_ACTIVE
        for S in (PICPoissonSolver, GaussianPICPoissonSolver), r in Octopus._cuda_interaction_routes(S)
            rs = record!("$(nameof(S)) CUDA $(r.options)", CUDAExecutionPolicy(),
                         S(; scales..., slicing=slc, grid=(16, 16), r.options...), Octopus.CUDABackend)
            # what the device did: one host task drives the pairs, no host worker
            # maps particles, nothing is exchanged, no loop is chosen
            isempty(rs) || @test (rs[1].pair_workers, rs[1].inner_workers, rs[1].exchange, rs[1].schedule) ==
                                 (1, 0, :none, :none)
            isempty(rs) || @test rs[1].batch_mode === r.route.batch_mode
        end
    else
        @test_skip "CUDA device not available: the device routes' receipt shape is not read back"
    end
    @testset let shapes = shapes
        @test length(unique(values(shapes))) == 1
    end
    # (2) The builder: one shape, every key required, the values typed.
    shape = keys(Octopus._pic_pair_schedule_receipt(
        batch_mode=:sequential, requested=:sequential, pairs=1, batches=0, widest_batch=0,
        pair_workers=1, inner_workers=1, ranks=1, exchange=:none, schedule=:none, device=false))
    @test shape == (:batch_mode, :requested, :pairs, :batches, :widest_batch,
                    :pair_workers, :inner_workers, :ranks, :exchange, :schedule, :device)
    @test all(==(shape), values(shapes))
    @test_throws UndefKeywordError Octopus._pic_pair_schedule_receipt(
        batch_mode=:sequential, requested=:sequential, pairs=1, batches=0, widest_batch=0,
        pair_workers=1, inner_workers=1, ranks=1, exchange=:none, schedule=:none)
    # the device routes' half is one function and says `device = true`
    @test Octopus._cuda_pic_schedule_host().device === true && Octopus._cuda_pic_schedule_host().inner_workers == 0
    # (3) SOURCE, through the parser over src/: every `_record_execution!` of
    #     `:pic_pair_schedule` hands it the builder's result, and the census counts
    #     the sites so the scan cannot pass by finding nothing.
    sites = _src_expr_sites(_src_jl_files()) do ex
        ex.head === :call && _callee_name(ex.args[1]) === :_record_execution! &&
            length(ex.args) >= 2 && ex.args[2] == QuoteNode(:pic_pair_schedule)
    end
    @test length(sites) >= 8   # CPU wavefront, CPU sequential, sliced, Gaussian-PIC CPU x2, CUDA x5
    literal = ["$(s.file):$(s.line) in $(s.func)" for s in sites
               if !(length(s.expr.args) == 4 && s.expr.args[4] isa Expr && s.expr.args[4].head === :call &&
                    _callee_name(s.expr.args[4].args[1]) === :_pic_pair_schedule_receipt)]
    @testset let literal_sites = literal
        @test isempty(literal)
    end
end
@testset "Zero-width soft-Gaussian slice remains finite" begin
    n = 16
    zeros6 = ntuple(_ -> zeros(n), 6)
    beam1 = test_beam(Phase6DRep((copy(a) for a in zeros6)...))
    beam2 = test_beam(Phase6DRep((copy(a) for a in zeros6)...))
    solver = GaussianPoissonSolver(
        kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0, min_sigma=0.0,
        slicing=LongitudinalSlicing(nslices=1, method=:equal_count),
    )

    luminosity = collide!(solver, beam1, beam2, CPUThreadsBackend)
    @test luminosity == 0.0
    @test all(array -> all(isfinite, array), coordinate_arrays(beam1))
    @test all(array -> all(isfinite, array), coordinate_arrays(beam2))
end
@testset "Physical transverse scale controls" begin
    @test GaussianPoissonSolver().min_sigma == 0.0
    @test_throws ArgumentError GaussianPoissonSolver(min_sigma=-1.0)
    @test_throws ArgumentError GaussianPoissonSolver(min_sigma=Inf)
    @test_throws ArgumentError GaussianPoissonSolver(min_sigma=NaN)

    @test PICPoissonSolver().min_transverse_extent == (0.0, 0.0)
    @test PICPoissonSolver(min_transverse_extent=2.0e-4).min_transverse_extent ==
          (2.0e-4, 2.0e-4)
    @test_throws ArgumentError PICPoissonSolver(min_transverse_extent=(-1.0, 1.0))
    @test_throws ArgumentError PICPoissonSolver(min_transverse_extent=(1.0,))
    @test_throws ArgumentError PICPoissonSolver(min_transverse_extent=(1.0, Inf))
    @test_throws ArgumentError PICPoissonSolver(min_transverse_extent="1e-4")

    for T in (Float32, Float64)
        floor_x = T(2.0e-4)
        floor_y = T(4.0e-4)
        pic = PICPoissonSolver{T}(;
            grid=(16, 16), min_transverse_extent=(floor_x, floor_y))
        @test pic.min_transverse_extent isa Tuple{T,T}
        source_grid, field_grid = Octopus._pic_interaction_grids(
            pic, zero(T), zero(T), zero(T), zero(T),
            zero(T), zero(T), zero(T), zero(T))
        @test source_grid.width ≈ floor_x * T(1.25)
        @test source_grid.height ≈ floor_y * T(1.25)
        @test field_grid.width == source_grid.width
        @test field_grid.height == source_grid.height

        z = zeros(T, 8)
        luminosity = Octopus._pic_luminosity(pic, z, z, z, z, one(T))
        @test isfinite(luminosity)
        @test luminosity > zero(T)

        spectral = SpectralPoissonSolver{T}(;
            grid=(16, 16), min_domain_halfwidth=T(3.0e-4))
        @test spectral.min_domain_halfwidth isa T
        @test Octopus._spectral_box(spectral, z, z, z, z) ==
              (T(3.0e-4), T(3.0e-4))
        spectral_luminosity = Octopus._spectral_luminosity_pair(
            spectral, z, z, z, z, one(T), 16, 16)
        @test isfinite(spectral_luminosity)
        @test spectral_luminosity > zero(T)

        hx = T(2.5e-4)
        hy = T(4.0e-4)
        standard = Octopus._pic_green(
            :standard, zero(T), zero(T), zero(T), zero(T), hx, hy, 8, 8)
        integrated = Octopus._pic_green(
            :integrated, zero(T), zero(T), zero(T), zero(T), hx, hy, 8, 8)
        @test standard[1, 1] == integrated[1, 1]
        @test isfinite(standard[1, 1])
        @test Octopus._pic_kernel_integral(zero(T), zero(T)) == zero(T)
    end

    zero64 = zeros(8)
    @test_throws ArgumentError Octopus._pic_interaction_grids(
        PICPoissonSolver(grid=(16, 16)),
        0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
    @test_throws ArgumentError Octopus._pic_luminosity(
        PICPoissonSolver(grid=(16, 16)), zero64, zero64, zero64, zero64, 1.0)
    @test_throws ArgumentError Octopus._spectral_box(
        SpectralPoissonSolver(grid=(16, 16)), zero64, zero64, zero64, zero64)
    @test_throws ArgumentError Octopus._spectral_luminosity_pair(
        SpectralPoissonSolver(grid=(16, 16)),
        zero64, zero64, zero64, zero64, 1.0, 16, 16)
    @test_throws ArgumentError SpectralPoissonSolver(min_domain_halfwidth=-1.0)
    @test_throws ArgumentError SpectralPoissonSolver(min_domain_halfwidth=Inf)
    @test_throws ArgumentError SpectralPoissonSolver(min_domain_halfwidth=NaN)

    scale = 1.0e3
    pic1 = PICPoissonSolver(
        grid=(16, 16), min_transverse_extent=(2.0e-4, 4.0e-4))
    pic2 = PICPoissonSolver(
        grid=(16, 16), min_transverse_extent=scale .* (2.0e-4, 4.0e-4))
    grids1 = Octopus._pic_interaction_grids(
        pic1, -1.0e-4, 1.0e-4, -1.0e-4, 1.0e-4,
        -5.0e-5, 5.0e-5, -5.0e-5, 5.0e-5)
    grids2 = Octopus._pic_interaction_grids(
        pic2, -scale * 1.0e-4, scale * 1.0e-4,
        -scale * 1.0e-4, scale * 1.0e-4,
        -scale * 5.0e-5, scale * 5.0e-5,
        -scale * 5.0e-5, scale * 5.0e-5)
    for (grid1, grid2) in zip(grids1, grids2), name in (:x0, :y0, :width, :height)
        @test getproperty(grid2, name) ≈ scale * getproperty(grid1, name)
    end

    spectral_report = configuration_report(
        SpectralPoissonSolver(min_domain_halfwidth=1.0e-4);
        policy=CPUThreadsExecutionPolicy(threads=1), backend=CPUThreadsBackend)
    report_by_name = Dict(entry.name => entry for entry in spectral_report)
    @test report_by_name[:min_domain_halfwidth].resolved == 1.0e-4
end
# The `include` is INSIDE the testset. As a top-level statement a load
# error in the validation script aborted the whole file instead of failing
# one testset, taking every later testset with it -- including the physics
# backstops that run last (2026-08-05_b audit, U20-12, carried from U17-7).
@testset "High-energy weak-strong strong-strong limit" begin
    include(joinpath(pkgdir(Octopus), "validation", "high_energy_weakstrong_limit.jl"))
    # Tolerances re-derived from the measurement at THIS geometry (2026-10-18
    # audit F-220: 0.60 and 0.80 stood here, 7.5-10x the script's own 0.08,
    # and a PIC luminosity wrong by 1.5x passed). Measured 2026-10-20 (n=256,
    # nslices=3, grid=48): PIC luminosity 0.058, PIC size 4.2e-4, spectral
    # model luminosity 0.013, spectral model size 0.004 (grid and grid-free
    # alike; the beams are drawn from the seeded counter RNG, so the errors
    # are discretisation, not statistics, and do not move with the host).
    # Pinned at about twice the PIC luminosity error and four to twenty times
    # the others; a 1.5x PIC luminosity (relative error 0.59) fails by a
    # factor five, which the last line asserts outright.
    tols = (pic_luminosity_rtol=0.12, pic_size_rtol=0.01,
            spectral_model_luminosity_rtol=0.05, spectral_model_size_rtol=0.05)
    result = run_high_energy_weakstrong_limit(;
        n=256, nslices=3, grid=48,
        spectral_grid=(32, 64),
        spectral_free_grid=(16, 16),
        tols...,
        spectral_limit_atol=5.0e-12,
        spectral_limit_luminosity_rtol=1.0e-10,
    )
    @testset let pic_luminosity_relative_error = result.pic_luminosity_relative_error,
                 pic_proton_size_relative_error = result.pic_proton_size_relative_error,
                 gaussian_luminosity_relative_error = result.gaussian_luminosity_relative_error
        @test result.gaussian_passed
        @test result.pic_passed
        @test result.spectral_limit_passed
        @test result.spectral_model_passed
    end
    # The tolerances discriminate: a PIC luminosity 1.5x the reference fails them.
    wrong = abs(1.5 * result.pic_luminosity - result.reference_luminosity) / result.reference_luminosity
    @test wrong > tols.pic_luminosity_rtol
end
if Octopus._HAS_CUDA && Octopus.CUDA.functional()
    function cuda_round_gaussian_near_axis_kernel!(output, sigma, x, y)
        kx, ky = Octopus._cuda_gaussian_beambeam_kick(sigma, sigma, x, y)
        r2 = x * x + y * y
        expterm = exp(-r2 / (2 * sigma * sigma))
        hxx, hxy, hyy =
            Octopus._round_gaussian_hessian(one(sigma), sigma, x, y, expterm)
        output[1] = kx
        output[2] = ky
        output[3] = hxx
        output[4] = hxy
        output[5] = hyy
        return nothing
    end

    function cuda_near_round_gaussian_kernel!(output, sig1, sig2, x, y)
        Kx, Ky, H1, H2 = Octopus._cuda_gaussian_beambeam_kick_response(
            one(sig1), sig1, sig2, x, y)
        output[1] = Kx
        output[2] = Ky
        output[3] = H1
        output[4] = H2
        return nothing
    end

    @testset "CUDA round Gaussian near-axis stability" begin
        for (T, x, y) in (
                (Float32, 1.0f-4, -5.0f-5),
                (Float64, 1.0e-8, -5.0e-9))
            sigma = one(T)
            expected_kick = gaussian_beambeam_kick(sigma, sigma, x, y)
            expterm = exp(-(x * x + y * y) / (2 * sigma * sigma))
            expected_hessian =
                Octopus._round_gaussian_hessian(one(T), sigma, x, y, expterm)
            output = Octopus.CUDA.zeros(T, 5)
            Octopus.CUDA.@cuda threads=1 blocks=1 cuda_round_gaussian_near_axis_kernel!(
                output, sigma, x, y)
            Octopus.CUDA.synchronize()
            actual = Array(output)
            expected = T[expected_kick..., expected_hessian...]
            # Kick and Hessian are compared SEPARATELY, because they differ by
            # eight orders of magnitude here and `isapprox` on the joined vector
            # judges both against the norm -- which the O(1) Hessian sets. The
            # testset's named subject is the near-axis KICK, and under the joined
            # comparison a 2.7% (Float32) relative error in it passed
            # (2026-08-05_b audit, U20-5): tolerance 16eps(Float32)*1.414 =
            # 2.70e-6 against |kx| = 1.0e-4.
            @test actual[1:2] ≈ expected[1:2] rtol=16eps(T) atol=16eps(T)*abs(x)
            @test actual[3:5] ≈ expected[3:5] rtol=16eps(T) atol=16eps(T)
            @test actual[1] != zero(T)
            @test actual[2] != zero(T)
        end
    end

    @testset "CUDA near-round Gaussian transition matches CPU" begin
        for T in (Float32, Float64)
            inner, outer = Octopus._near_round_eta_bounds(zero(T))
            tolerance = T === Float32 ? 3.0e-5 : 3.0e-11
            for eta in (inner, T(0.75) * outer, outer, T(1.2) * outer, T(0.1))
                sig1, sig2 = sqrt(one(T) + eta), sqrt(one(T) - eta)
                for (x, y) in (
                        (T(1.0e-6), T(-5.0e-7)),
                        (T(0.2), T(-0.1)),
                        (T(1.3), T(0.7)),
                        (sqrt(T(0.0625)) * cos(T(pi / 16)),
                         sqrt(T(0.0625)) * sin(T(pi / 16))),
                        (sqrt(T(5)) * cos(T(15pi / 32)),
                         sqrt(T(5)) * sin(T(15pi / 32))))
                    expected = Octopus._gaussian_beambeam_kick_response(
                        one(T), sig1, sig2, x, y)
                    output = Octopus.CUDA.zeros(T, 4)
                    Octopus.CUDA.@cuda threads=1 blocks=1 cuda_near_round_gaussian_kernel!(
                        output, sig1, sig2, x, y)
                    Octopus.CUDA.synchronize()
                    act = Array(output)
                    exp4 = collect(expected)
                    # Kick (1:2) and Hessian (3:4) compared separately: joined,
                    # `isapprox` scales the absolute floor by the vector norm,
                    # which the O(1) Hessian sets, so at the near-axis point the
                    # kick's effective tolerance was 4.27e-5 against |Kx| ~
                    # 9.5e-7 -- 45x the quantity. Measured consequence: at
                    # Float32, 5 of 25 (eta, point) samples accepted a ZERO
                    # kick, and sign-flipped and 10x-wrong kicks passed too
                    # (2026-08-05_b audit, U20-4). The absolute floor for the
                    # kick is now scaled to the kick's own magnitude.
                    kick_floor = tolerance * max(maximum(abs, exp4[1:2]), eps(T))
                    @test act[1:2] ≈ exp4[1:2] rtol=tolerance atol=kick_floor
                    @test act[3:4] ≈ exp4[3:4] rtol=tolerance atol=tolerance
                end
            end
        end
    end

    @testset "CUDA strong-strong shifted moments preserve small spreads" begin
        for T in (Float32, Float64)
            n = 8192
            offset = T === Float32 ? T(1.0e4) : T(1.0e8)
            x = offset .+ repeat(T[-1, 1, -1, 1], n ÷ 4)
            px = -T(2) * offset .+ repeat(T[2, -2, 2, -2], n ÷ 4)
            y = T(3) * offset .+ repeat(T[-3, 3, -3, 3], n ÷ 4)
            py = -T(4) * offset .+ repeat(T[4, -4, 4, -4], n ÷ 4)
            z = zeros(T, n)
            rep = Phase6DRep(
                Octopus.CUDA.CuArray(x), Octopus.CUDA.CuArray(px),
                Octopus.CUDA.CuArray(y), Octopus.CUDA.CuArray(py),
                Octopus.CUDA.CuArray(z), Octopus.CUDA.CuArray(z))
            idx = Octopus.CUDA.CuArray(collect(1:n))
            launch = Octopus._cuda_gaussian_moment_launch(n)

            for coupled in (false, true)
                coupling = Val(coupled)
                partials = Octopus.CUDA.CuArray{T}(undef,
                    Octopus._cuda_gaussian_moment_nstats(coupling),
                    launch.blocks, 1)
                moments = Octopus._cuda_slice_transverse_moments(
                    rep, idx, partials, false, zero(T), coupling)
                @test moments.mx ≈ offset
                @test moments.moments.a0 ≈ T(1)
                @test moments.moments.d0 ≈ T(9)
                @test moments.moments.bxx ≈ -T(2)
                @test moments.moments.bypy ≈ -T(12)
                @test moments.moments.qxx ≈ T(4)
                @test moments.moments.qyy ≈ T(16)
                if coupled
                    @test moments.moments.b0 ≈ T(3)
                    @test moments.moments.bxpy ≈ -T(4)
                    @test moments.moments.bypx ≈ -T(6)
                    @test moments.moments.qxy ≈ T(8)
                end
            end

            gpic = Octopus._cuda_gpic_source_moments(
                (x=rep.x, px=rep.px, y=rep.y, py=rep.py))
            @test gpic.mx ≈ offset
            @test gpic.varx ≈ T(1)
            @test gpic.cxpx ≈ -T(2)
            @test gpic.vary ≈ T(9)
            @test gpic.cypy ≈ -T(12)
        end

        # Exercise the separate fused wavefront moment kernel through its solver.
        n = 1024
        offset = 1.0e8
        x = offset .+ repeat([-1.0, -1.0, 1.0, 1.0], n ÷ 4)
        px = 2offset .+ repeat([-3.0, 3.0, -3.0, 3.0], n ÷ 4)
        y = -offset .+ repeat([-2.0, 2.0, -2.0, 2.0], n ÷ 4)
        py = -2offset .+ repeat([4.0, 4.0, -4.0, -4.0], n ÷ 4)
        z = zeros(n)
        host_rep() = Phase6DRep(
            copy(x), copy(px), copy(y), copy(py), copy(z), copy(z))
        gpu_rep() = Phase6DRep(
            (Octopus.CUDA.CuArray(a) for a in coordinate_arrays(host_rep()))...)
        # Coordinate-only (API migration stage 4): the solver gives kbb1 = kbb2 = 0.
        cpu_beam(rep) = Beam(rep, CPUThreadsBackend; npart=n)
        gpu_beam(rep) = Beam(rep, Octopus.CUDABackend; npart=n)
        solver = GaussianPoissonSolver(
            kbb1=0.0, kbb2=0.0, luminosity_scale=1.0,
            slicing=LongitudinalSlicing(nslices=1, method=:equal_count),
            longitudinal_kick=false, batch_mode=:wavefront)
        cpu1 = cpu_beam(host_rep()); cpu2 = cpu_beam(host_rep())
        gpu1 = gpu_beam(gpu_rep()); gpu2 = gpu_beam(gpu_rep())
        cpu_luminosity = collide!(solver, cpu1, cpu2, CPUThreadsBackend)
        gpu_luminosity = collide!(solver, gpu1, gpu2, Octopus.CUDABackend)
        Octopus.CUDA.synchronize()
        @test isfinite(cpu_luminosity)
        @test gpu_luminosity ≈ cpu_luminosity rtol=2.0e-12
    end

    @testset "CUDA PIC field_derivative matches CPU" begin
        # The flag is consumed by three separate CUDA kernels (single, batched,
        # wavefront). Check parity for BOTH settings so a divergence in any of
        # them is caught, and check that :fourth actually changes the CUDA result.
        mkpair(backend) = begin
            set_global_rng!(seed=77, method=:philox)
            e = Beam(6000, backend, Float64; beta=(0.55, 0.056, 12.0),
                alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.0), cutoff=5.0,
                rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            p = Beam(6000, backend, Float64; beta=(0.8, 0.072, 90.0),
                alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0,
                rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
            return e, p
        end
        sl = LongitudinalSlicing(nslices=3, method=:normal_quantile, center_position=:centroid)
        flat(b) = vcat((Array(a) for a in coordinate_arrays(b))...)
        results = Dict{Symbol,Any}()
        for fd in (:second, :fourth), (name, backend, policy) in
                ((:cpu, CPUThreadsBackend, CPUThreadsBackend), (:gpu, CUDABackend, CUDAExecutionPolicy()))
            e, p = mkpair(policy)
            lum = collide!(PICPoissonSolver(; slicing=sl, grid=(64, 64), field_derivative=fd),
                           e, p, backend)
            results[Symbol(fd, :_, name)] = (lum, flat(e), flat(p))
        end
        for fd in (:second, :fourth)
            (lc, ec, pc) = results[Symbol(fd, :_cpu)]
            (lg, eg, pg) = results[Symbol(fd, :_gpu)]
            @test isapprox(ec, eg; rtol=1e-11, atol=1e-14)
            @test isapprox(pc, pg; rtol=1e-11, atol=1e-14)
            @test isapprox(lc, lg; rtol=1e-11)
        end
        @test results[:second_gpu][2] != results[:fourth_gpu][2]   # flag reaches CUDA
    end

    @testset "CUDA PIC slice_interpolation matches CPU" begin
        # :quadratic runs on the sequential non-async route and, via its own
        # 6-planes-per-pair path, on the batched-FFT routes including the
        # production indexed wavefront. Check parity for both settings on every
        # supported route, that the flag changes the CUDA result, and that the
        # one route which cannot carry a third field plane (non-batched async)
        # throws instead of silently dropping it.
        mkpair(backend) = begin
            set_global_rng!(seed=31, method=:philox)
            e = Beam(4000, backend, Float64; beta=(0.55, 0.056, 12.0),
                alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.0), cutoff=5.0,
                rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            p = Beam(4000, backend, Float64; beta=(0.8, 0.072, 90.0),
                alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0,
                rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
            return e, p
        end
        sl = LongitudinalSlicing(nslices=5, method=:normal_quantile, center_position=:centroid)
        flat(b) = vcat((Array(a) for a in coordinate_arrays(b))...)
        base = (; slicing=sl, grid=(32, 32), batch_mode=:sequential, cuda_async=false)
        res = Dict{Symbol,Any}()
        for si in (:linear, :quadratic), (name, backend, policy) in
                ((:cpu, CPUThreadsBackend, CPUThreadsBackend), (:gpu, CUDABackend, CUDAExecutionPolicy()))
            e, p = mkpair(policy)
            lum = collide!(PICPoissonSolver(; base..., slice_interpolation=si), e, p, backend)
            res[Symbol(si, :_, name)] = (lum, flat(e), flat(p))
        end
        for si in (:linear, :quadratic)
            (lc, ec, pc) = res[Symbol(si, :_cpu)]
            (lg, eg, pg) = res[Symbol(si, :_gpu)]
            @test isapprox(ec, eg; rtol=1e-11, atol=1e-14)
            @test isapprox(pc, pg; rtol=1e-11, atol=1e-14)
            @test isapprox(lc, lg; rtol=1e-11)
        end
        @test res[:linear_gpu][2] != res[:quadratic_gpu][2]   # flag reaches CUDA

        # The routes are the one route source's (`_cuda_interaction_routes`,
        # plan step 4, U37-10), split by the STATED rule: a route carries the
        # midpoint plane iff it batches the FFT (its own 6-plane path, planes
        # L/M/R per direction with a per-plane Green stack) or is the sequential
        # non-async route. Every carrying route must match the CPU :quadratic
        # result; every other one (the non-batched async routes, whose four
        # field streams carry two planes per direction, and the non-async
        # wavefront, which never had a third-plane path) must refuse it.
        pic_routes = Octopus._cuda_interaction_routes(PICPoissonSolver)
        carries_midpoint(route) = route.cuda_batch_fft || (route.batch_mode === :sequential && !route.cuda_async)
        @test count(r -> carries_midpoint(r.route), pic_routes) >= 4   # both filters keep a real subset
        @test count(r -> !carries_midpoint(r.route), pic_routes) >= 3
        let ref = res[:quadratic_cpu]
            for r in pic_routes
                carries_midpoint(r.route) || continue
                eg, pg = mkpair(CUDAExecutionPolicy())
                lum = collide!(PICPoissonSolver(; slicing=sl, grid=(32, 32),
                                                slice_interpolation=:quadratic, r.options...),
                               eg, pg, CUDABackend)
                @testset let route = r.options
                    @test isapprox(ref[2], flat(eg); rtol=1e-11, atol=1e-14)
                    @test isapprox(ref[3], flat(pg); rtol=1e-11, atol=1e-14)
                    @test isapprox(ref[1], lum; rtol=1e-11)
                end
            end
        end
        for r in pic_routes
            carries_midpoint(r.route) && continue
            e, p = mkpair(CUDAExecutionPolicy())
            @testset let route = r.options
                @test_throws ArgumentError collide!(
                    PICPoissonSolver(; slicing=sl, grid=(32, 32), slice_interpolation=:quadratic,
                                     r.options...), e, p, CUDABackend)
            end
        end
        # interaction_grid=:source_slice is CPU-only on every CUDA route.
        let (e, p) = mkpair(CUDAExecutionPolicy())
            @test_throws ArgumentError collide!(
                PICPoissonSolver(; slicing=sl, grid=(32, 32), interaction_grid=:source_slice),
                e, p, CUDABackend)
        end

        # interaction_grid=:node is implemented on the sequential non-async route.
        nres = Dict{Symbol,Any}()
        for (name, backend, policy) in
                ((:cpu, CPUThreadsBackend, CPUThreadsBackend), (:gpu, CUDABackend, CUDAExecutionPolicy()))
            e, p = mkpair(policy)
            lum = collide!(PICPoissonSolver(; base..., interaction_grid=:node), e, p, backend)
            nres[name] = (lum, flat(e), flat(p))
        end
        @test isapprox(nres[:cpu][2], nres[:gpu][2]; rtol=1e-11, atol=1e-14)
        @test isapprox(nres[:cpu][3], nres[:gpu][3]; rtol=1e-11, atol=1e-14)
        @test isapprox(nres[:cpu][1], nres[:gpu][1]; rtol=1e-11)
        @test nres[:gpu][2] != res[:linear_gpu][2]      # reaches the CUDA consumer

        # :node runs, by the STATED rule, on the indexed wavefront route (its own
        # 6-plane path) and on the sequential non-async route; both must match
        # CPU. Every other route assumes one mesh per slice pair and must refuse
        # :node rather than silently using the wrong mesh.
        runs_node(route) = route.cuda_indexed_wavefront || (route.batch_mode === :sequential && !route.cuda_async)
        @test count(r -> runs_node(r.route), pic_routes) == 2
        let ref = nothing
            e, p = mkpair(CPUThreadsBackend)
            collide!(PICPoissonSolver(; slicing=sl, grid=(32, 32), interaction_grid=:node),
                     e, p, CPUThreadsBackend)
            ref = flat(e)
            for r in pic_routes
                runs_node(r.route) || continue
                eg, pg = mkpair(CUDAExecutionPolicy())
                collide!(PICPoissonSolver(; slicing=sl, grid=(32, 32),
                                          interaction_grid=:node, r.options...), eg, pg, CUDABackend)
                @testset let route = r.options
                    @test isapprox(ref, flat(eg); rtol=1e-11, atol=1e-14)
                end
            end
        end
        for r in pic_routes
            runs_node(r.route) && continue
            e, p = mkpair(CUDAExecutionPolicy())
            @testset let route = r.options
                @test_throws ArgumentError collide!(
                    PICPoissonSolver(; slicing=sl, grid=(32, 32), interaction_grid=:node,
                                     r.options...), e, p, CUDABackend)
            end
        end
    end

    function test_gpu_beam(x, y)
        n = length(x)
        rep = Phase6DRep(
            Octopus.CUDA.CuArray(x), Octopus.CUDA.zeros(Float64, n),
            Octopus.CUDA.CuArray(y), Octopus.CUDA.zeros(Float64, n),
            Octopus.CUDA.zeros(Float64, n), Octopus.CUDA.zeros(Float64, n),
        )
        # Coordinate-only (API migration stage 4): its users' solvers give kbb1, kbb2.
        return Beam(rep, Octopus.CUDABackend; npart=n)
    end

    @testset "CUDA solver workspaces are exclusive and device-aware" begin
        device = Int(Octopus.CUDA.deviceid(Octopus.CUDA.device()))
        @test Octopus._spectral_cuda_cache_key(
            Float64, 16, 24, device) !=
              Octopus._spectral_cuda_cache_key(
                  Float64, 16, 24, device + 1)
        lease1 = Octopus._acquire_spectral_cuda_ws(Float64, 16, 24)
        lease2 = Octopus._acquire_spectral_cuda_ws(Float64, 16, 24)
        try
            @test lease1 !== lease2
            @test lease1.workspace !== lease2.workspace
            @test lease1.device == device
            @test lease2.device == device
            @test Int(Octopus.CUDA.deviceid(
                Octopus.CUDA.device(lease1.workspace.rho))) == device
        finally
            Octopus._release_spectral_cuda_ws!(lease1)
            Octopus._release_spectral_cuda_ws!(lease2)
        end

        cache = Dict{Any,Any}()
        pic = PICPoissonSolver(grid=(16, 16))
        Octopus._cuda_pic_workspace!(
            cache, :device_key_test, pic, Float64)
        key = only(keys(cache))
        @test key[1] === :cuda_pic_workspace
        @test key[3] == device
    end

    @testset "CUDA PIC wavefront workspace cache is capacity bounded" begin
        solver = PICPoissonSolver(grid=(16, 24))
        workspace = Octopus._cuda_pic_workspace(solver, Float64)
        batches = [collect(1:n) for n in (1, 3, 2)]

        Octopus._cuda_pic_reserve_wavefront_workspaces!(
            workspace, solver, Float64, batches,
        )
        @test collect(keys(workspace.wavefront_cache)) == [:standard]
        standard = workspace.wavefront_cache[:standard]
        @test standard.capacity == 12
        @test size(standard.arrays.charges) == (32, 48, 12)

        small = Octopus._cuda_pic_wavefront_workspace!(
            workspace, solver, Float64, 4,
        )
        @test size(small.charges) == (32, 48, 4)
        @test size(small.green_spectral) == (32, 48, 2)
        @test pointer(small.charges) == pointer(standard.arrays.charges)
        @test workspace.wavefront_cache[:standard] === standard
        @test length(workspace.wavefront_cache) == 1

        Octopus._cuda_pic_reserve_wavefront_workspaces!(
            workspace, solver, Float64, batches; node=true,
        )
        @test Set(keys(workspace.wavefront_cache)) == Set((:standard, :node))
        node = workspace.wavefront_cache[:node]
        @test node.capacity == 18
        node_small = Octopus._cuda_pic_wavefront_node_workspace!(
            workspace, solver, Float64, 6,
        )
        @test size(node_small.charges) == (32, 48, 6)
        @test pointer(node_small.charges) == pointer(node.arrays.charges)
        @test_throws ArgumentError Octopus._cuda_pic_wavefront_workspace!(
            workspace, solver, Float64, 6,
        )
        @test_throws ArgumentError Octopus._cuda_pic_wavefront_node_workspace!(
            workspace, solver, Float64, 4,
        )
    end

    @testset "CUDA spectral solver matches CPU" begin
        function to_gpu(b)
            rep = Phase6DRep(
                (Octopus.CUDA.CuArray(copy(a)) for a in coordinate_arrays(b.rep))...)
            return Octopus._beam_with_rep(b, rep, Octopus.CUDABackend)
        end
        function flat_pair()
            set_global_rng!(seed=11, method=:philox)
            e = Beam(4000, CPUThreadsBackend, Float64;
                beta=(1.0, 1.0, 10.0), alpha=(0.0, 0.0, 0.0),
                emit=(106.0e-6, 9.5e-6, 1.0e-2) .^ 2 ./ (1.0, 1.0, 10.0), cutoff=5.0, rng_id=1,
                charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            p = Beam(4000, CPUThreadsBackend, Float64;
                beta=(1.0, 1.0, 10.0), alpha=(0.0, 0.0, 0.0),
                emit=(95.0e-6, 8.5e-6, 1.0e-2) .^ 2 ./ (1.0, 1.0, 10.0), cutoff=5.0, rng_id=2,
                charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=1.7e11)
            return e, p
        end
        sl = LongitudinalSlicing(nslices=3, method=:normal_quantile, center_position=:centroid)
        # Cover both the transverse-only map and the full 6D synchro-beam map (the
        # latter exercises the potential/pz path on both backends).
        for longitudinal_kick in (false, true)
            solver = SpectralPoissonSolver(slicing=sl, method=:grid, grid=(64, 512),
                                           domain_factor=16.0,
                                           longitudinal_kick=longitudinal_kick)
            ecpu, pcpu = flat_pair()
            egpu, pgpu = to_gpu(ecpu), to_gpu(pcpu)
            lum_cpu = collide!(solver, ecpu, pcpu, CPUThreadsBackend)
            lum_gpu = collide!(solver, egpu, pgpu, Octopus.CUDABackend)
            Octopus.CUDA.synchronize()
            # Same algorithm and particle data, so CPU and CUDA agree to round-off
            # (up to accumulation order across the backends' parallel reductions).
            # Measured 8.5e-16 on the coordinates and 2.2e-16 on the luminosity
            # (RTX 4500 Ada, 2026-08-07), in the norm-relative sense `isapprox`
            # uses. `rtol=1.0e-9` was six orders above that -- an absolute drift
            # of 6e-11 admitted on a z whose scale is 1e-2 (2026-08-05_b audit,
            # U20-13). 1e-12 keeps ~1000x for a different GPU or a different
            # reduction width, and is still three orders tighter than before.
            for (cpu_beam, gpu_beam) in ((ecpu, egpu), (pcpu, pgpu))
                for (expected, actual) in zip(coordinate_arrays(cpu_beam),
                                              coordinate_arrays(gpu_beam))
                    @test Array(actual) ≈ expected rtol=1.0e-12 atol=1.0e-18
                end
            end
            @test lum_gpu ≈ lum_cpu rtol=1.0e-12
        end
        # field_precision=:single runs the CUDA field solve in Float32: not
        # bit-parity with the CPU Float64 path, but the smooth field keeps the kick
        # accurate to ~1e-6 (well under the ~1% physics floor).
        single = SpectralPoissonSolver(slicing=sl, method=:grid, grid=(64, 512),
                                       domain_factor=16.0, longitudinal_kick=true,
                                       field_precision=:single)
        ecpu, pcpu = flat_pair(); egpu, pgpu = to_gpu(ecpu), to_gpu(pcpu)
        lum_single_cpu = collide!(single, ecpu, pcpu, CPUThreadsBackend)
        lum_single_gpu = collide!(single, egpu, pgpu, Octopus.CUDABackend); Octopus.CUDA.synchronize()
        for (cpu_beam, gpu_beam) in ((ecpu, egpu), (pcpu, pgpu))
            for (expected, actual) in zip(coordinate_arrays(cpu_beam),
                                          coordinate_arrays(gpu_beam))
                @test Array(actual) ≈ expected rtol=1.0e-5 atol=1.0e-16
            end
        end
        # The 6D luminosity under `:single` is declared, not bit-parity (2026-10-18 audit F-33): its accumulators
        # (`qlum1/2`) and the snapshot of the second beam's slice are the Float32 workspace's. Measured on the plan
        # step 6 tree (RTX 4500 Ada, 20,000 + 20,000 particles, grid 64 x 128, 5 slices): 6.6e-9 relative to the
        # `:double` and CPU luminosity, `:single` against itself 2.1e-9; the transverse luminosity is computed in
        # the coordinates' type and is `:double`'s bit for bit. Held at 1e-7 (fifteen times the reading).
        @test lum_single_gpu isa Float64 && abs(lum_single_gpu - lum_single_cpu) <= 1.0e-7 * abs(lum_single_cpu)
        # grid-free is CPU-only on CUDA
        gf = SpectralPoissonSolver(slicing=sl, method=:grid_free, grid=(48, 48),
                                   longitudinal_kick=false)
        ecpu, pcpu = flat_pair()
        egpu, pgpu = to_gpu(ecpu), to_gpu(pcpu)
        @test_throws ArgumentError collide!(gf, egpu, pgpu, Octopus.CUDABackend)
    end

    @testset "CUDA spectral deposit tripwire (R9, U9-1)" begin
        # Kernel-level: one fully-out-of-box particle among in-box ones leaves
        # exactly its unit charge in ws.dropped, for each of the three deposit
        # kernels. The negative control must be exactly 0.0, not merely small:
        # the clipped weight is a subset-sum difference in matching term
        # order, so a fully-deposited particle contributes nothing at all.
        lease = Octopus._acquire_spectral_cuda_ws(Float64, 16, 16)
        ws = lease.workspace
        try
            n = 64
            sx = Octopus.CUDA.CuArray([fill(1.0e-4, n - 1); 5.0e-3])
            sy = Octopus.CUDA.zeros(Float64, n)
            spx = Octopus.CUDA.zeros(Float64, n)
            spy = Octopus.CUDA.zeros(Float64, n)
            Lx = Ly = 1.0e-3
            dropped() = Array(ws.dropped)[1]
            Octopus.CUDA.fill!(ws.dropped, 0.0)
            Octopus._cuda_spectral_field!(ws, sx, sy, Lx, Ly)
            @test dropped() ≈ 1.0 atol = 1.0e-12
            Octopus.CUDA.fill!(ws.dropped, 0.0)
            Octopus._cuda_spectral_potential_solve!(
                ws, ws.PhigL, ws.ExgL, ws.EygL, sx, spx, sy, spy, 0.0, Lx, Ly)
            @test dropped() ≈ 1.0 atol = 1.0e-12
            idx = Octopus.CUDA.CuArray(collect(1:n))
            Octopus.CUDA.fill!(ws.dropped, 0.0)
            Octopus._cuda_spectral_potential_solve_idx!(
                ws, ws.PhigL, ws.ExgL, ws.EygL, sx, spx, sy, spy, idx, 0.0, Lx, Ly)
            @test dropped() ≈ 1.0 atol = 1.0e-12
            inside = Octopus.CUDA.CuArray(fill(1.0e-4, n))
            Octopus.CUDA.fill!(ws.dropped, 0.0)
            Octopus._cuda_spectral_field!(ws, inside, sy, Lx, Ly)
            @test dropped() == 0.0

            # A PARTIALLY clipped particle, which is what separates a charge
            # tally from a particle tally. Everything above uses a fully
            # out-of-box probe leaving exactly 1.0, and 1.0 is also what a
            # per-particle counter reports and what a "count only when nothing
            # was written" counter reports -- so two of the four defects
            # injected into these kernels went uncaught (2026-08-05_b audit,
            # U20-6). At x = 0.94*Lx the particle straddles the wall and leaves
            # a FRACTIONAL 0.49: a particle counter would say 1.0, a
            # fully-outside-only counter 0.0, and silent clipping 0.0.
            partial = Octopus.CUDA.CuArray([fill(1.0e-4, n - 1); 0.94 * Lx])
            Octopus.CUDA.fill!(ws.dropped, 0.0)
            Octopus._cuda_spectral_field!(ws, partial, sy, Lx, Ly)
            d_partial = dropped()
            @test isapprox(d_partial, 0.49; atol = 1.0e-3)
            # Stated as its own assertion so the discriminating property cannot
            # be lost to a tolerance widening: it must be neither 0 nor 1.
            @test 0.05 < d_partial < 0.95
        finally
            Octopus._release_spectral_cuda_ws!(lease)
        end

        # Collide-level: the CPU R9 configuration (box sized once from
        # pre-collision coordinates, strong intra-collision kick; the CPU
        # twin of this assert is in the slicing testset) warns through the
        # CUDA 6D path too -- one aggregate warning per collision where the
        # CPU path warns per solve (the two now carry the same `dropped_fraction`
        # and `nsource` keys plus a `scope` tag, and the CUDA denominator no
        # longer includes the luminosity deposits that cannot clip -- U11-2/3).
        #
        # The reason once given for having NO transverse-path assert was wrong
        # (2026-08-05_b audit, U11-6): "that map never moves x/y inside the
        # collision, so its deposits cannot clip". The premise is true and the
        # conclusion does not follow -- intra-collision motion is not the only
        # route to clipping. When the box is set by the `1.05*emax` branch
        # rather than by `d*sigma` (any beam whose extremum exceeds d/1.05
        # times its rms: an outlier or a halo), the 5% headroom is thinner than
        # one cell on a small grid -- the CPU tripwire's own docstring names
        # `Nx < ~41` -- and the outermost particle's CIC stencil straddles the
        # wall. The case is here now rather than argued away.
        strong_gpu(n) = begin
            s(scale, phase) = [scale * sin(0.7 * i + phase) for i in 1:n]
            x = s(1.0e-4, 0.0); x[1] = 8.0e-4
            rep = Phase6DRep((Octopus.CUDA.CuArray(a) for a in
                (x, s(1.0e-5, 0.3), s(1.0e-4, 0.9), s(1.0e-5, 1.2),
                 s(1.0e-2, 2.0), s(1.0e-4, 2.5)))...)
            Beam(rep, Octopus.CUDABackend; npart=n)   # coordinate-only (API migration stage 4): the solvers give kbb1, kbb2
        end
        sp64 = SpectralPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
            grid=(64, 64), slicing=LongitudinalSlicing(nslices=2, method=:equal_count))
        @test_logs (:warn, r"clipped charge at the Dirichlet wall") match_mode = :any collide!(
            sp64, strong_gpu(256), strong_gpu(256), Octopus.CUDABackend)
        # 2026-10-18 audit F-5 (U7-1): the 6D route added the luminosity
        # deposits -- which cannot clip: their mesh covers both slices'
        # drifted extrema -- to the tripwire denominator, while the transverse
        # route (U11-2) did not, so ONE dropped charge read two fractions
        # across a luminosity-schedule boundary (measured: nsource 3072 and
        # 9.729e-02 on a turn with luminosity, 2048 and 1.459e-01 on a turn
        # without, the same 298.876726 units dropped). The denominator is the
        # clippable deposits alone -- two drifted plane solves per direction
        # per non-empty pair -- DERIVED here from the slice populations, and
        # identical whether or not the schedule evaluated the luminosity.
        let sched = SpectralPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
                grid=(64, 64), slicing=LongitudinalSlicing(nslices=2, method=:equal_count),
                luminosity_schedule=AtTurns([0]))
            nsource(turn) = begin
                b1, b2 = strong_gpu(256), strong_gpu(256)
                s1 = Octopus._cuda_longitudinal_slices(b1.rep, sched.slicing1)
                s2 = Octopus._cuda_longitudinal_slices(b2.rep, sched.slicing2)
                expected = sum(2 * (length(i1) + length(i2))
                               for i1 in s1.indices, i2 in s2.indices
                               if !isempty(i1) && !isempty(i2))
                logs, lum = Test.collect_test_logs() do
                    collide!(sched, b1, b2, Octopus.CUDABackend, TrackingContext(turn=turn))
                end
                warns = [l for l in logs if occursin("clipped charge", string(l.message))]
                (expected, [l.kwargs[:nsource] for l in warns], lum)
            end
            exp0, ns0, lum0 = nsource(0)      # luminosity evaluated this turn
            exp1, ns1, lum1 = nsource(1)      # luminosity skipped
            @test !isnan(lum0) && isnan(lum1)                    # the schedule did act
            @test length(ns0) == 1 && length(ns1) == 1           # one aggregate warning each
            @test exp0 == exp1 == 2048
            @test ns0 == [exp0]                                   # was [3072]
            @test ns1 == [exp1]
        end

        # THE TRANSVERSE PATH, with `longitudinal_kick=false` so the 6D route
        # above cannot be what warns. Both backends must see it, or the
        # tripwire only guards one of them.
        strong_cpu(n) = begin
            s(scale, phase) = [scale * sin(0.7 * i + phase) for i in 1:n]
            x = s(1.0e-4, 0.0); x[1] = 8.0e-4          # the halo that sets 1.05*emax
            rep = Phase6DRep(x, s(1.0e-5, 0.3), s(1.0e-4, 0.9), s(1.0e-5, 1.2),
                             s(1.0e-2, 2.0), s(1.0e-4, 2.5))
            Beam(rep, CPUThreadsBackend; npart=n)   # coordinate-only (API migration stage 4): the solvers give kbb1, kbb2
        end
        transverse(grid, domain_factor) = SpectralPoissonSolver(
            kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
            grid=(grid, grid), domain_factor=domain_factor, longitudinal_kick=false,
            slicing=LongitudinalSlicing(nslices=2, method=:equal_count))
        # Measured 2026-08-07: CPU warns twice (once per solve) and CUDA once
        # (aggregated per collision) at every one of domain_factor/grid =
        # 4.0/16, 4.0/32, 5.0/32, 8.0/32.
        @test_logs (:warn, r"clipped charge at the Dirichlet wall") match_mode = :any collide!(
            transverse(32, 4.0), strong_cpu(256), strong_cpu(256), CPUThreadsBackend)
        @test_logs (:warn, r"clipped charge at the Dirichlet wall") match_mode = :any collide!(
            transverse(32, 4.0), strong_gpu(256), strong_gpu(256), Octopus.CUDABackend)
        # NEGATIVE CONTROL, or the assertions above would pass on a tripwire
        # that fires unconditionally: a box wide enough for the halo warns on
        # neither backend. Measured 0/0 at 2.0/64 and 16.0/8.
        for (backend, mk) in ((CPUThreadsBackend, strong_cpu),
                              (Octopus.CUDABackend, strong_gpu))
            logs = Test.collect_test_logs() do
                collide!(transverse(64, 2.0), mk(256), mk(256), backend)
            end[1]
            @test !any(r -> r.level === Logging.Warn &&
                            occursin("clipped charge", string(r.message)), logs)
        end
    end

    @testset "CUDA GaussianPIC solver matches CPU" begin
        to_gpu(b) = begin
            rep = Phase6DRep((Octopus.CUDA.CuArray(copy(a)) for a in coordinate_arrays(b.rep))...)
            Octopus._beam_with_rep(b, rep, Octopus.CUDABackend)
        end
        function gp_pair()
            set_global_rng!(seed=19, method=:philox)
            e = Beam(6000, CPUThreadsBackend, Float64;
                beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                emit=(106.0e-6, 9.5e-6, 0.7e-2) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0, rng_id=1,
                charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            p = Beam(6000, CPUThreadsBackend, Float64;
                beta=(0.8, 0.072, 90.0), alpha=(0.0, 0.0, 0.0),
                emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0, rng_id=2,
                charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
            return e, p
        end
        sl = LongitudinalSlicing(nslices=5, method=:normal_quantile, center_position=:centroid)
        # Cover the transverse-only and full 6D map, and both CUDA wavefront paths
        # (indexed default, and the non-indexed fallback).
        for longitudinal_kick in (false, true), indexed in (true, false)
            solver = GaussianPICPoissonSolver(slicing=sl, grid=(64, 64), green_cache=false,
                                              longitudinal_kick=longitudinal_kick,
                                              cuda_indexed_wavefront=indexed)
            ecpu, pcpu = gp_pair()
            egpu, pgpu = to_gpu(ecpu), to_gpu(pcpu)
            lum_cpu = collide!(solver, ecpu, pcpu, CPUThreadsBackend)
            lum_gpu = collide!(solver, egpu, pgpu, Octopus.CUDABackend)
            Octopus.CUDA.synchronize()
            for (cpu_beam, gpu_beam) in ((ecpu, egpu), (pcpu, pgpu))
                for (expected, actual) in zip(coordinate_arrays(cpu_beam),
                                              coordinate_arrays(gpu_beam))
                    # The only backend difference is the parallel-reduction order
                    # of the slice moments. The comment used to say "~1e-13 ...
                    # well within the 1e-10 contract" beside an `rtol=1.0e-9`
                    # assertion, i.e. an order LOOSER than the contract it cited
                    # (2026-08-05_b audit, U20-13). Re-measured here across both
                    # wavefront paths and both kick modes: 6.0e-14 on the
                    # coordinates, 4.1e-15 on the luminosity.
                    @test Array(actual) ≈ expected rtol=1.0e-11 atol=1.0e-18
                end
            end
            @test lum_gpu ≈ lum_cpu rtol=1.0e-12
        end
    end

    @testset "CUDA coupled weak-strong parity" begin
        coupling = XYCouplingSpec{Float64}(
            r1=0.08, r2=0.03, r3=-0.02, r4=0.05)
        q = (4.0e-4, 1.0e-4, -2.0e-4, -1.5e-4, 1.2e-3, 2.0e-4)
        for virtual_drift in (
                UnsafeVirtualDrift(:chromatic_frozen_energy),
                UnsafeVirtualDrift(:paraxial_frozen_longitudinal),
                :hirata, :chromatic, :exact)
            thin = ThinStrongBeam(Octopus._thin_strong_beam_spec(;          # the kernel's own runtime (stage 2)
                kbb=1.0e-7, beta=(0.8, 1.2), alpha=(0.3, -0.2),
                sigma=(1.1e-3, 0.7e-3), coupling=coupling,
                center=(2.0e-5, -1.0e-5, 3.0e-4),
                angle=(3.0e-4, -2.0e-4, 0.0),
                curvature=(2.0e-3, -1.0e-3, 0.0),
                virtual_drift=virtual_drift))
            expected_thin = thin(q...)
            thin_rep = Phase6DRep(
                (Octopus.CUDA.CuArray([value]) for value in q)...)
            track!(thin_rep, thin, 1; policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=32, blocks=1)))
            Octopus.CUDA.synchronize()
            actual_thin = Tuple(
                Array(array)[1] for array in coordinate_arrays(thin_rep))
            @test collect(actual_thin) ≈ collect(expected_thin) rtol=2.0e-14 atol=1.0e-18
        end

        transverse = transverse_covariance(;
            beta=(0.7, 0.9), alpha=(0.1, -0.2), sigma=(1.2e-3, 0.8e-3))
        covariance6 = gaussian_strong_beam_covariance(
            transverse, [4.0e-4 3.0e-5; 3.0e-5 9.0e-6];
            crab_dispersion=(0.12, -0.03, 0.04, 0.02),
            momentum_dispersion=(0.5, 0.1, -0.2, 0.3))
        gaussian = GaussianStrongBeam(GaussianStrongBeamSpec(;
            kbb=1.0e-7, ns=3, covariance=covariance6))                       # the 6 x 6 alone describes the beam (S6)
        expected_gaussian = gaussian(q...)
        gaussian_rep = Phase6DRep((Octopus.CUDA.CuArray([value]) for value in q)...)
        track!(gaussian_rep, gaussian, 1; policy=CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=32, blocks=1)))
        Octopus.CUDA.synchronize()
        actual_gaussian = Tuple(
            Array(array)[1] for array in coordinate_arrays(gaussian_rep))
        @test collect(actual_gaussian) ≈ collect(expected_gaussian) rtol=2.0e-14 atol=1.0e-18
    end

    @testset "CUDA coupled soft-Gaussian wavefront parity" begin
        n = 256
        phase = range(0.0, 2pi; length=n + 1)[1:n]
        arrays1 = (
            1.1e-4 .* sin.(phase), 1.8e-4 .* cos.(2 .* phase),
            8.0e-5 .* cos.(phase) .+ 1.0e-5 .* sin.(3 .* phase),
            1.4e-4 .* sin.(2 .* phase) .- 2.0e-5 .* cos.(phase),
            collect(range(-7.0e-3, 7.0e-3; length=n)),
            5.0e-4 .* cos.(3 .* phase),
        )
        arrays2 = Tuple(reverse(copy(array)) for array in arrays1)
        cpu1 = test_beam(Phase6DRep((copy(array) for array in arrays1)...))
        cpu2 = test_beam(Phase6DRep((copy(array) for array in arrays2)...))
        gpu_rep1 = Phase6DRep((Octopus.CUDA.CuArray(array) for array in arrays1)...)
        gpu_rep2 = Phase6DRep((Octopus.CUDA.CuArray(array) for array in arrays2)...)
        gpu1 = Octopus._beam_with_rep(cpu1, gpu_rep1, Octopus.CUDABackend)
        gpu2 = Octopus._beam_with_rep(cpu2, gpu_rep2, Octopus.CUDABackend)
        solver = GaussianPoissonSolver(
            kbb1=1.0e-8, kbb2=-8.0e-9, luminosity_scale=1.0,
            slicing=LongitudinalSlicing(nslices=3, method=:equal_count),
            include_sigma_xy=true, virtual_drift=:exact, batch_mode=:wavefront)
        cpu_luminosity = collide!(solver, cpu1, cpu2, CPUThreadsBackend)
        gpu_luminosity = collide!(solver, gpu1, gpu2, Octopus.CUDABackend)
        Octopus.CUDA.synchronize()
        for (cpu_beam, gpu_beam) in ((cpu1, gpu1), (cpu2, gpu2))
            for (expected, actual) in zip(
                    coordinate_arrays(cpu_beam), coordinate_arrays(gpu_beam))
                @test Array(actual) ≈ expected rtol=2.0e-12 atol=2.0e-18
            end
        end
        @test gpu_luminosity ≈ cpu_luminosity rtol=2.0e-12
    end

    @testset "CUDA zero-width PIC routes remain finite" begin
        n = 16
        x = collect(range(-1.0e-3, 1.0e-3; length=n))
        y = reverse(copy(x))
        # every CUDA PIC route, from the one route source (plan step 4, U37-10;
        # a hand list of three until then)
        for configuration in (r.options for r in Octopus._cuda_interaction_routes(PICPoissonSolver))
            beam1 = test_gpu_beam(x, y)
            beam2 = test_gpu_beam(y, x)
            solver = PICPoissonSolver(
                kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
                grid=(16, 16), green_cache=false, longitudinal_kick=true,
                slicing=LongitudinalSlicing(nslices=1, method=:equal_count);
                configuration...,
            )
            luminosity = collide!(solver, beam1, beam2, Octopus.CUDABackend)
            Octopus.CUDA.synchronize()
            @test isfinite(luminosity)
            @test all(array -> all(isfinite, Array(array)), coordinate_arrays(beam1))
            @test all(array -> all(isfinite, Array(array)), coordinate_arrays(beam2))
        end

        one_particle = test_gpu_beam([0.0], [0.0])
        slices = Octopus._cuda_longitudinal_slices(
            one_particle.rep, LongitudinalSlicing(nslices=3, method=:equal_count),
        )
        @test sum(length, slices.indices) == 1
        @test issorted(slices.boundary)

        gaussian_beam1 = test_gpu_beam([0.0], [0.0])
        gaussian_beam2 = test_gpu_beam([0.0], [0.0])
        gaussian_solver = GaussianPoissonSolver(
            kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0, min_sigma=0.0,
            slicing=LongitudinalSlicing(nslices=1, method=:equal_count),
        )
        gaussian_luminosity = collide!(
            gaussian_solver, gaussian_beam1, gaussian_beam2, Octopus.CUDABackend)
        Octopus.CUDA.synchronize()
        @test gaussian_luminosity == 0.0
        @test all(array -> all(isfinite, Array(array)), coordinate_arrays(gaussian_beam1))
        @test all(array -> all(isfinite, Array(array)), coordinate_arrays(gaussian_beam2))
    end

    @testset "CUDA GaussianPIC singular-reference fallback matches PIC" begin
        # Tolerance derivation (2026-08-19, after two in-suite failures at
        # atol=2e-18 with 0-of-20 bit-exact standalone repetitions under the
        # suite's own --check-bounds/--threads): the comparison is
        # deterministic in isolation and wobbles only with SUITE HISTORY --
        # the recorded CUDA atomic-deposition nondeterminism, entering here
        # through allocation-layout-dependent scheduling, retriggered
        # whenever testset composition shifts. The pin's purpose is ROUTE
        # equivalence: a wrong fallback diverges at O(kick) -- max|px| is
        # 0.13 on the rankone arm, so rtol = 2e-12 governs at 2.6e-13
        # absolute, not the 1e-15 this paragraph once claimed (2026-10-18
        # audit F-221/U37-6) -- wholesale, caught regardless of atol; atol
        # governs only the near-zero tail where the wobble lives, so 1e-16
        # (100x under kick scale) keeps the full discriminating power while
        # granting the backend its recorded ordering freedom. Ledger: the
        # CUDA near-identity wobble tally row.
        #
        # Revision (2026-08-19, observations 5-9 on that row, owner decision):
        # the capture trap fired on four consecutive full-suite gates and
        # MEASURED the ordering freedom the paragraph above only granted in
        # principle: the py column on the zero-width routes takes exactly TWO
        # bit-identical profiles A/B across processes and routes, with
        # norm(A-B) = 6.3e-16 -- above atol = 1e-16, so any straddling draw
        # failed the gate (straddle series 2,2,1,1,0 that night). atol is now
        # 2e-15: 3x above the measured wobble norm and far under the
        # wrong-route floor (a wrong fallback moves px by O(0.1), which
        # rtol = 2e-12 catches regardless of atol). The capture trap stays
        # armed: any mismatch above THIS bound
        # is a new phenomenon, not the tallied coin. Evidence arrays:
        # docs/history/gpic_wobble_capture_2026_08_19.txt.
        n = 64
        x1 = collect(range(-1.0e-3, 1.0e-3; length=n))
        x2 = reverse(copy(x1))
        slicing = LongitudinalSlicing(nslices=1, method=:equal_count)
        common = (
            kbb1=1.0e-4, kbb2=-8.0e-5, luminosity_scale=1.0,
            grid=(16, 16), green_cache=false, longitudinal_kick=true,
            slicing=slicing,
        )
        gpu_pair(y1, y2) =
            (test_gpu_beam(x1, y1), test_gpu_beam(x2, y2))
        host_arrays(beam) = map(Array, coordinate_arrays(beam))

        # WHAT THE TRAP CAPTURES, widened 2026-09-07 (member 2 of the CUDA
        # wobble ledger). The arrays alone are no longer the useful datum: two
        # bit-identical profiles A/B are exactly what the ledger already
        # records, so another dump of them says only "it happened again". What
        # is missing is the STATE at the moment of the draw.
        #
        # The standing account is allocation layout, and a device POINTER is
        # that account's direct observable -- if the straddling arms differ in
        # layout, the addresses say so, and if they do not, the account is
        # refuted by the firing itself rather than by another synthetic probe.
        # (A synthetic probe already reproduced the two-profile SHAPE at this
        # geometry and then failed to reproduce it on the real route: 160/160
        # bit-exact including deliberate pool growth and fragmentation. So a
        # standalone probe cannot produce this datum -- only a suite firing can.)
        #
        # The `:cuda_pic_launch` receipts are the second half, because the
        # launch geometry is not knowable from the source here:
        # `_cuda_pic_threads` returns a fixed 256 unless a task scope installs a
        # `ResolvedCUDAPICLaunchConfig`, so the block count at the deposit
        # depends on scope, and block count is what the measured ordering
        # freedom varies with. The receipt records what actually ran.
        arm_context = Ref{Any}(nothing)
        # `string` rather than a numeric conversion: a CuPtr prints its address
        # and this must never be the thing that throws inside a failure path.
        addresses(beam) = [string(pointer(a)) for a in coordinate_arrays(beam)]
        launch_receipts(audit) = [(; r.consumer, r.values) for r in
            execution_receipts(audit) if r.consumer === :cuda_pic_launch]

        # The ledger rule for near-identity CUDA wobbles: CAPTURE the data
        # before comparing away the evidence. On any mismatch the pair is
        # dumped whole, so the next in-suite failure is a mechanical diff
        # instead of a truncated-print ghost hunt.
        # MEASURED, not tuned (2026-09-07). `atol` was 2e-15, derived as "3x the
        # measured wobble norm" of a phenomenon the ledger called an A/B coin of
        # the gpic fallback. It is neither a coin nor gpic's: it is the CUDA PIC
        # route's own run-to-run nondeterminism, documented at the top of
        # `pic_cuda.jl` since 2026-08-05 with a measured spread of 6.9e-16 to
        # 8.3e-16 -- and this comparison's difference lands at 7.36e-16, inside
        # that band. So the tolerance is now DERIVED from the route's own
        # call-to-call spread, measured in this process at this geometry by a
        # second PIC draw at identical inputs, with the old constant kept as a
        # floor for the (common) case where two draws happen to coincide.
        #
        # This keeps the check discriminating for what it is FOR: a wrong
        # fallback diverges wholesale at O(kick), 0.13 in px, and is caught by
        # rtol = 2e-12 regardless. What it no longer does is fail because the
        # route drew a different ordering of the same atomic adds.
        function checked(actual, expected, tag, noise=0.0)
            ok = isapprox(actual, expected; rtol=2.0e-12, atol=max(2.0e-15, 4 * noise))
            if !ok
                dump = joinpath(mktempdir(; cleanup=false), "gpic_mismatch_$(tag).txt")
                open(dump, "w") do io
                    println(io, "expected = ", repr(expected))
                    println(io, "actual   = ", repr(actual))
                    println(io, "norm(actual - expected) = ",
                            norm(Float64.(actual) .- Float64.(expected)))
                    # The state at the draw (2026-09-07). `repr` on the whole
                    # context so a reader diffs two firings mechanically.
                    println(io, "context = ", repr(arm_context[]))
                end
                @info "GaussianPIC fallback mismatch captured" tag dump
            end
            return ok
        end

        # Positive marginal widths but rank-one covariance exercises the default
        # indexed-wavefront mode selected by a finite coupling tolerance.
        pic1, pic2 = gpu_pair(0.75 .* x1, -1.25 .* x2)
        gpic1, gpic2 = gpu_pair(0.75 .* x1, -1.25 .* x2)
        luminosity_pic = 0.0
        luminosity_gpic = 0.0
        pic_audit = with_execution_audit() do
            luminosity_pic = collide!(
                PICPoissonSolver(; common...), pic1, pic2, Octopus.CUDABackend)
        end
        gpic_audit = with_execution_audit() do
            luminosity_gpic = collide!(
                GaussianPICPoissonSolver(; common..., coupling_tol=0.0),
                gpic1, gpic2, Octopus.CUDABackend)
        end
        Octopus.CUDA.synchronize()
        # The route's own nondeterminism, measured rather than assumed.
        picN1, picN2 = gpu_pair(0.75 .* x1, -1.25 .* x2)
        with_execution_audit() do
            collide!(PICPoissonSolver(; common...), picN1, picN2, Octopus.CUDABackend)
        end
        Octopus.CUDA.synchronize()
        route_noise = max(
            maximum((norm(a .- b) for (a, b) in zip(host_arrays(pic1), host_arrays(picN1))); init=0.0),
            maximum((norm(a .- b) for (a, b) in zip(host_arrays(pic2), host_arrays(picN2))); init=0.0))
        # The instrument that sets the tolerance is itself bounded (2026-10-18
        # audit F-221/U37-6: nothing bounded it, so a route gone grossly
        # nondeterministic would have widened the comparison instead of
        # failing it): 6.2e-16 measured; the bound keeps `4 route_noise` two
        # orders under the rtol-governed scale, 2e-12 x 0.13.
        @test route_noise <= 1.0e-14
        arm_context[] = (arm="rankone", route_noise=route_noise,
                         pic_addresses=vcat(addresses(pic1), addresses(pic2)),
                         gpic_addresses=vcat(addresses(gpic1), addresses(gpic2)),
                         pic_launch=launch_receipts(pic_audit),
                         gpic_launch=launch_receipts(gpic_audit))
        @test luminosity_gpic ≈ luminosity_pic rtol=2.0e-12
        for (k, (expected, actual)) in enumerate(zip(host_arrays(pic1), host_arrays(gpic1)))
            @test checked(actual, expected, "rankone_b1c$(k)", route_noise)
        end
        for (k, (expected, actual)) in enumerate(zip(host_arrays(pic2), host_arrays(gpic2)))
            @test checked(actual, expected, "rankone_b2c$(k)", route_noise)
        end

        # A zero marginal width takes the ordinary-PIC fallback on all CUDA
        # routes -- every Gaussian-PIC route of the one route source (plan step
        # 4, U37-10; a hand list of three until then), the plain PIC run on the
        # same keywords. The sequential case also verifies that the slice-pair
        # Green cache is forwarded through the fallback.
        for gr in Octopus._cuda_interaction_routes(GaussianPICPoissonSolver)
            route = gr.route
            route_common = merge(common, (
                green_cache=true,
                min_transverse_extent=(2.0e-3, 2.0e-3),
            ), gr.options)
            pic1, pic2 = gpu_pair(zeros(n), zeros(n))
            gpic1, gpic2 = gpu_pair(zeros(n), zeros(n))
            route_pic_audit = with_execution_audit() do
                collide!(
                    PICPoissonSolver(; route_common...), pic1, pic2,
                    Octopus.CUDABackend)
            end
            route_gpic_audit = with_execution_audit() do
                collide!(
                    GaussianPICPoissonSolver(; route_common...),
                    gpic1, gpic2, Octopus.CUDABackend)
            end
            Octopus.CUDA.synchronize()
            rpicN1, rpicN2 = gpu_pair(zeros(n), zeros(n))
            with_execution_audit() do
                collide!(PICPoissonSolver(; route_common...), rpicN1, rpicN2,
                         Octopus.CUDABackend)
            end
            Octopus.CUDA.synchronize()
            route_noise = max(
                maximum((norm(a .- b) for (a, b) in zip(host_arrays(pic1), host_arrays(rpicN1))); init=0.0),
                maximum((norm(a .- b) for (a, b) in zip(host_arrays(pic2), host_arrays(rpicN2))); init=0.0))
            @test route_noise <= 1.0e-14               # bounded, as on the rankone arm (F-221/U37-6)
            arm_context[] = (arm=string(route.batch_mode, "_",
                                        route.cuda_indexed_wavefront),
                             pic_addresses=vcat(addresses(pic1), addresses(pic2)),
                             gpic_addresses=vcat(addresses(gpic1), addresses(gpic2)),
                             pic_launch=launch_receipts(route_pic_audit),
                             gpic_launch=launch_receipts(route_gpic_audit))
            for (k, (expected, actual)) in enumerate(zip(host_arrays(pic1), host_arrays(gpic1)))
                @test checked(actual, expected, "route_$(route.batch_mode)_$(route.cuda_indexed_wavefront)_b1c$(k)", route_noise)
            end
            for (k, (expected, actual)) in enumerate(zip(host_arrays(pic2), host_arrays(gpic2)))
                @test checked(actual, expected, "route_$(route.batch_mode)_$(route.cuda_indexed_wavefront)_b2c$(k)", route_noise)
            end
        end
    end

    @testset "CUDA non-finite coordinates fail fast at solver chokepoints" begin
        n = 32
        gpu_rep(; kwargs...) = begin
            host = nonfinite_test_rep(n; kwargs...)
            rep = Phase6DRep((Octopus.CUDA.CuArray(a) for a in coordinate_arrays(host))...)
            Beam(rep, Octopus.CUDABackend; npart=n)   # coordinate-only (API migration stage 4): the solvers give kbb1, kbb2
        end
        sl = LongitudinalSlicing(nslices=2, method=:equal_count)
        pic(; kwargs...) = PICPoissonSolver(; kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
            grid=(16, 16), green_cache=false, slicing=sl, kwargs...)

        # Every CUDA PIC route detects a poisoned coordinate (the routes from
        # the one route source, plan step 4, U37-10; a hand list of three until
        # then). Previously the NaN weight flowed into the atomic deposit and
        # poisoned the whole grid.
        for r in Octopus._cuda_interaction_routes(PICPoissonSolver)
            @testset let route = r.options
                expect_nonfinite_error(() -> collide!(
                    pic(; r.options...), gpu_rep(poison=:x), gpu_rep(), Octopus.CUDABackend))
            end
        end
        # Node interaction grid (wavefront route).
        expect_nonfinite_error(() -> collide!(
            pic(interaction_grid=:node), gpu_rep(poison=:px), gpu_rep(), Octopus.CUDABackend))
        # NaN z is caught at the slicing chokepoint.
        expect_nonfinite_error(() -> collide!(
            pic(), gpu_rep(poison=:z), gpu_rep(), Octopus.CUDABackend))
        # Soft-Gaussian fused wavefront and sequential routes (moment chokepoints).
        for mode in (:wavefront, :sequential)
            gaussian = GaussianPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4,
                luminosity_scale=1.0, slicing=sl, batch_mode=mode)
            expect_nonfinite_error(() -> collide!(
                gaussian, gpu_rep(), gpu_rep(poison=:py, value=Inf), Octopus.CUDABackend))
        end
        # Gaussian-subtracted PIC hybrid (indexed wavefront route).
        gpic = GaussianPICPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
            grid=(16, 16), green_cache=false, slicing=sl)
        expect_nonfinite_error(() -> collide!(
            gpic, gpu_rep(poison=:px), gpu_rep(), Octopus.CUDABackend))
        # Spectral solver (Dirichlet-box chokepoint).
        spectral = SpectralPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
            grid=(16, 16), slicing=sl)
        expect_nonfinite_error(() -> collide!(
            spectral, gpu_rep(poison=:x), gpu_rep(), Octopus.CUDABackend))
    end
else
    # This `if` guards the GPU-only block. Without an `else` the whole block
    # does not exist on a CPU-only host -- `Total 0`, no pass and no skip --
    # which is the failure class the header of this file forbids (2026-08-05_b
    # audit, U20-3). One visible skip stands in for the block, and its count
    # is READ from the suite's text rather than copied (2026-10-18 audit F-221/U37-1:
    # the copy said "17 testsets and 358 assertions" where the block held 15
    # and 415): the `@testset` lines one level in between this `if` and its
    # `else`. No assertion count: it belongs to a run, not to the source.
    @testset "CUDA GPU-only block" begin
        n_gpu_only = let lines = _suite_lines()
            i = findfirst(==("if Octopus._HAS_CUDA && Octopus.CUDA.functional()"), lines)
            j = i === nothing ? nothing : findnext(l -> l == "else" || l == "end", lines, i)
            (i === nothing || j === nothing) ? -1 :
                count(l -> startswith(l, "    @testset") && !startswith(l, "     "), lines[i:j])
        end
        @test n_gpu_only > 0
        @test_skip "CUDA device not available -- $(n_gpu_only) GPU-only testsets did not run"
    end
end
@testset "High-energy weak-strong limit: the PIC electron is judged and a failure names its arm (F-114)" begin
    # At a finite electron energy the limit does not hold and both solvers kick
    # the electron; the verdict must name the PIC electron among what failed.
    # Until this fix the PIC half asserted the proton's luminosity and size and
    # nothing about the electron (the metrics had no PIC electron entry; the
    # audit measured its change at 5.4e-20, unjudged), and the failure message
    # named no arm at all. Reduced size: the electron's immunity at 1e100 GeV
    # and its kick at 10 GeV do not depend on the particle count.
    small = (n_particles=2000, pic_grid=32)
    r = validate(HighEnergyWeakStrongLimitContract(; small..., electron_gev=10.0))
    @test !r.passed
    @test r.metrics[:pic_electron_max_abs_change] > 2.0e-14
    @test r.metrics[:gaussian_electron_max_abs_change] > 2.0e-14
    @test occursin("PIC electron", r.message) && occursin("soft-Gaussian electron", r.message)
    # and at the limit the PIC electron is a frozen source at the same absolute
    # tolerance as the soft-Gaussian one
    ok = validate(HighEnergyWeakStrongLimitContract(; small...))
    @test ok.metrics[:pic_electron_max_abs_change] <= HighEnergyWeakStrongLimitContract().gaussian_atol
    @test ok.metrics[:gaussian_electron_max_abs_change] <= HighEnergyWeakStrongLimitContract().gaussian_atol
end
@testset "Strong-strong physical parameter validation" begin
    rep1 = Phase6DRep([0.0], [0.0], [0.0], [0.0], [0.0], [0.0])
    rep2 = Phase6DRep([0.0], [0.0], [0.0], [0.0], [0.0], [0.0])
    beam1 = test_beam(rep1)
    beam2 = test_beam(rep2)
    solver = GaussianPoissonSolver(kbb1=0.0, kbb2=0.0)
    @test isfinite(collide!(solver, beam1, beam2, CPUThreadsBackend))

    # A coordinate-only beam has E0 = 0 (API migration stage 4: the zero-energy
    # BeamParams this replaces is no reference), so the derived kick refuses it.
    invalid_beam = Beam(rep1, CPUThreadsBackend; npart=1.0)
    @test_throws ArgumentError collide!(GaussianPoissonSolver(), invalid_beam, beam2, CPUThreadsBackend)
end
@testset "CUDA GaussianPIC honours green_cache=true" begin
    # Regression. GaussianPIC's three CUDA routes used to ignore green_cache
    # entirely: only the CPU expanded each slice-pair grid by
    # (1 + green_cache_growth), so the two backends solved on different
    # (both valid) grids and agreed only to ~3e-6 at the DEFAULT settings --
    # green_cache=true is the default. Diagnosed by setting growth=0.0,
    # which made the CPU expansion a no-op and restored 5e-17 parity, proving the
    # discrepancy was the missing expansion and not floating-point drift.
    #
    # The cache must be applied AFTER _cuda_gpic_augment_prep, which recomputes
    # the grid from the margin-enlarged source bounds; caching before it would be
    # silently discarded.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        sl = LongitudinalSlicing(nslices=4, method=:normal_quantile, center_position=:centroid)
        mk(pol) = begin
            set_global_rng!(seed=91, method=:philox)
            e = Beam(6000, pol, Float64; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0, rng_id=1,
                charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            p = Beam(6000, pol, Float64; beta=(0.8, 0.072, 90.9), alpha=(0.0, 0.0, 0.0),
                emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0, rng_id=2,
                charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
            (e, p)
        end
        flat(b) = vcat((Array(a) for a in coordinate_arrays(b))...)
        run_both(; kw...) = begin
            e1, p1 = mk(CPUThreadsBackend)
            l1 = collide!(GaussianPICPoissonSolver(; slicing=sl, grid=(64, 64), kw...), e1, p1, CPUThreadsBackend)
            e2, p2 = mk(CUDAExecutionPolicy())
            l2 = collide!(GaussianPICPoissonSolver(; slicing=sl, grid=(64, 64), kw...), e2, p2, CUDABackend)
            d = max(maximum(abs.(flat(e1) .- flat(e2))), maximum(abs.(flat(p1) .- flat(p2))))
            (d, l1, l2, flat(e2))
        end

        # all three CUDA routes, at the default green_cache
        d_idx, l1, l2, cu_default = run_both()
        @test d_idx < 1e-14
        @test isapprox(l1, l2; rtol=1e-12)

        d_noidx, _, _, _ = run_both(cuda_indexed_wavefront=false)
        @test d_noidx < 1e-14

        # also a regression for the sequential route calling the field kernel with
        # the pre-field_derivative arity, which made it fail to compile at all
        d_seq, _, _, _ = run_both(batch_mode=:sequential)
        @test d_seq < 1e-14

        # coupled branch on top of the cache
        d_cp, _, _, _ = run_both(coupling_tol=0.0)
        @test d_cp < 1e-14

        # effectiveness: the growth factor must reach its CUDA consumer, i.e. a
        # different expansion must produce a different (still valid) answer, and
        # growth=0 must reproduce the uncached grid.
        _, _, _, cu_growth = run_both(green_cache_growth=0.75)
        @test cu_default != cu_growth
        _, _, _, cu_zero = run_both(green_cache_growth=0.0)
        _, _, _, cu_none = run_both(green_cache=false)
        # Not bitwise: with the cache enabled the Green FFT comes from the
        # per-pair cached builder, with green_cache = false from the fused batched build inside
        # the solve, so they differ in the last ulp. The GRID is what must match,
        # and a wrong grid shows up at ~1e-3 relative (that was the original bug).
        @test maximum(abs.(cu_zero .- cu_none)) <= 1e-13 * maximum(abs, cu_none)
    else
        @test_skip "CUDA device not available"
    end
end
@testset "CUDA GaussianPIC emits PIC phase timing records" begin
    # Regression: pic_timing=true produced an empty pic_phase_timings for
    # GaussianPIC, because its CUDA routes never built a timing object and
    # passed `nothing` down every shared PIC helper. Plain PIC always worked.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        sl = LongitudinalSlicing(nslices=4, method=:normal_quantile, center_position=:centroid)
        build(solver) = begin
            set_global_rng!(seed=7, method=:philox)
            be = Beam(4000, CUDAExecutionPolicy(), Float64; beta=(0.55, 0.056, 12.7),
                alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
                rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            bp = Beam(4000, CUDAExecutionPolicy(), Float64; beta=(0.8, 0.072, 90.9),
                alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0,
                rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
            L6(b, t) = Linear6DSpec{Float64}(; beta1=b, beta2=b, alpha1=(0.0, 0.0, 0.0),
                                             alpha2=(0.0, 0.0, 0.0), dmu=2pi .* t)
            ip = StrongStrongCollision(:ip; poisson_solver=solver)
            task = StrongStrongTask((ip, L6((0.55, 0.056, 12.7), (0.08, 0.14, -0.069))),
                                    (ip, L6((0.8, 0.072, 90.9), (0.228, 0.210, -0.01)));
                                    diagnostics=StrongStrongDiagnostics(pic_timing=true))
            (be, bp, task)
        end

        be, bp, task = build(GaussianPICPoissonSolver(; slicing=sl, grid=(32, 32)))
        execute!(task, be, bp; turns=1)
        rec = pic_phase_timings(task)
        @test !isempty(rec)                                   # the actual regression
        r = rec[end]
        @test r.measured_total > 0
        @test r.interaction > 0
        # the two GaussianPIC-specific phases must be populated, not just present
        @test r.gpic_moments > 0
        @test r.gpic_profiles > 0
        # they are nested inside :interaction and must not inflate the total
        @test r.measured_total >= r.interaction

        # plain PIC still works and leaves the GaussianPIC-only counters at zero
        be2, bp2, task2 = build(PICPoissonSolver(; slicing=sl, grid=(32, 32)))
        execute!(task2, be2, bp2; turns=1)
        rec2 = pic_phase_timings(task2)
        @test !isempty(rec2)
        @test rec2[end].gpic_moments == 0
        @test rec2[end].gpic_profiles == 0
    else
        @test_skip "CUDA device not available"
    end
end
@testset "CUDA PIC parity across every execution route" begin
    # Two bugs found by sweeping the option space rather than by reading:
    #
    # 1. green_cache=true (the DEFAULT) was applied by only two of the five
    #    CUDA interaction routes then named. batch_mode=:sequential, cuda_batch_fft=false and
    #    cuda_wavefront_fft=false solved on the unexpanded grid while the CPU
    #    expanded by 1+green_cache_growth, giving 4.7e-6 coordinate error.
    #
    # 2. The luminosity was computed asynchronously but consumed AFTER the kicks,
    #    which rewrite the slice coordinates in place. It is a data dependency, not
    #    a completion wait. _cuda_pic_interaction_pair_batched_fft! reached the
    #    kicks fastest and read post-kick coordinates, giving a deterministic
    #    1.8e-4 luminosity error; the other routes were correct only by timing.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        sl = LongitudinalSlicing(nslices=5, method=:normal_quantile, center_position=:centroid)
        mk(pol) = begin
            set_global_rng!(seed=91, method=:philox)
            e = Beam(5000, pol, Float64; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0, rng_id=1,
                charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            p = Beam(5000, pol, Float64; beta=(0.8, 0.072, 90.9), alpha=(0.0, 0.0, 0.0),
                emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0, rng_id=2,
                charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
            (e, p)
        end
        flat(b) = vcat((Array(a) for a in coordinate_arrays(b))...)
        run_cuda(; kw...) = begin
            e, p = mk(CUDAExecutionPolicy())
            l = collide!(PICPoissonSolver(; slicing=sl, grid=(64, 64), kw...), e, p, CUDABackend)
            (l, flat(e))
        end
        e0, p0 = mk(CPUThreadsBackend)
        lum_cpu = collide!(PICPoissonSolver(; slicing=sl, grid=(64, 64)), e0, p0, CPUThreadsBackend)
        ref = flat(e0)

        # every CUDA execution route, all at the default green_cache=true:
        # the one route source's eight (plan step 4, U37-10; a hand list of six
        # until then, without the two non-batched sequential routes)
        for r in Octopus._cuda_interaction_routes(PICPoissonSolver)
            l, c = run_cuda(; r.options...)
            @testset let route = r.options
                @test maximum(abs.(c .- ref)) < 1e-13          # bug 1
                @test isapprox(l, lum_cpu; rtol=1e-11)         # bug 2
            end
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "PIC :standard alignment tie is resolved by rule, not by rounding noise" begin
    # Regression (2026-10-18 comprehensive audit, F-3). `_pic_align_grid_origins`
    # offsets the source and field origins of green_type=:standard by half a
    # cell, choosing between the two nearest half-cell separations by the SIGN
    # of the fractional separation. After the Green cache's expansion by
    # 1 + green_cache_growth (green_cache=true is the default) a
    # pre-expansion separation of k + 1/2 cells becomes (k + 1/2)/1.25 cells,
    # an INTEGER whenever k = 2 (mod 5): the fractional separation is then
    # exactly zero and the sign test read rounding noise. The device fuses the
    # slice bounds' `x + px*s` into one FMA (measured: 18373 of 100000 drifted
    # coordinates differ from the host's two roundings, 0 from `fma`), so CPU
    # and CUDA chose OPPOSITE half cells and solved on grids a whole cell apart:
    # 1e-2 relative coordinate divergence and 8e-3 CUDA run-to-run on a route
    # where :integrated and :lattice agree to 1e-13. The tie is now resolved by
    # rule (toward the larger separation) inside a band of
    # `_PIC_ALIGN_TIE_TOLERANCE` cells; outside the band the arithmetic is the
    # old one, bit for bit.
    h = 1.3e-5
    s0 = -2.0e-4
    sep(gt, s, f) = begin
        s1, f1 = Octopus._pic_align_grid_origins(gt, s, f, h)
        (f1 - s1) / h
    end
    frac_half(v) = abs(v - round(v - 0.5) - 0.5)   # distance from the nearest half-integer

    # (a) the tie itself: an integer separation perturbed by one ulp either way
    # must land on the SAME half-cell separation. Unfixed: n - 1/2 or n + 1/2,
    # decided by the perturbation's sign.
    for n in (0, 1, 2, 5)
        f0 = s0 + n * h
        seps = [sep(:standard, s0, f) for f in (f0, nextfloat(f0), prevfloat(f0))]
        @test all(v -> frac_half(v) < 1e-9, seps)
        @test maximum(seps) - minimum(seps) < 1e-9
        @test seps[1] ≈ n + 0.5 atol=1e-9         # the rule: toward the larger separation
    end
    # the wrap: a source origin on a whole cell makes its fractional part flip
    # between 0 and 1 under one ulp -- the same tie in a different costume
    for n in (2, 5)
        s = 3h
        f0 = s + n * h
        seps = [sep(:standard, sv, f0) for sv in (s, nextfloat(s), prevfloat(s))]
        @test maximum(seps) - minimum(seps) < 1e-9
        @test seps[1] ≈ n + 0.5 atol=1e-9
    end
    # (b) off the tie the rule is unchanged: the nearest half-integer
    for d in (0.3, 0.7, 1.2, 2.8, -0.4, -1.6)
        @test sep(:standard, s0, s0 + d * h) ≈ floor(d) + 0.5 atol=1e-9
    end
    # the integer-alignment branch (:lattice and the default :integrated) is
    # not touched: an exact integer separation, as before
    for gt in (:lattice, :integrated), d in (0.3, 2.0, 2.8, -1.6)
        v = sep(gt, s0, s0 + d * h)
        @test abs(v - round(v)) < 1e-9
    end
    # the band is a measured guard: far above the inputs' rounding noise (ulps
    # of origin/h, below 1e-10 cells here) and far below the smallest non-tie
    # residual at the default growth (0.2 cells)
    @test 1e-10 < Octopus._PIC_ALIGN_TIE_TOLERANCE < 0.2

    # (c) through the cache's expansion, for every k whose expanded separation
    # is an integer at the default growth
    nx = 32
    width = (nx - 1) * h
    for k in (2, 7, 12)
        @test isinteger((k + 0.5) / 1.25)     # the premise: this k hits the tie
        sg = (x0=s0, y0=s0, width=width, height=width)
        f0 = s0 + (k + 0.5) * h
        seps = map((f0, nextfloat(f0), prevfloat(f0))) do fx
            fg = (x0=fx, y0=fx, width=width, height=width)
            es = Octopus._pic_expand_grid_by(sg, 1.25)
            ef = Octopus._pic_expand_grid_by(fg, 1.25)
            es2, ef2 = Octopus._pic_realign_expanded_grids(:standard, es, ef, nx, nx)
            (ef2.x0 - es2.x0) / (es.width / (nx - 1))
        end
        @test maximum(seps) - minimum(seps) < 1e-9
        @test all(v -> frac_half(v) < 1e-9, seps)
    end

    # (d) end to end: CPU against CUDA, and CUDA against itself, on the default
    # cache. Tolerances: coordinates as max |a - b| over the component's own
    # scale max |a|, per-pair luminosity relative; 1e-11 is more than 100x the
    # controls' measured class (CPU/CUDA 2e-13, CUDA run-to-run 1.6e-13 against
    # the component's spread -- the deposit's float atomics, so a bitwise pin
    # would be a pin on their ordering) and 1e8 below the defect (7.8e-3 CPU
    # against CUDA, 1.8e-3 to 1e-2 run-to-run, 1.4e-4 per pair). :integrated
    # and :lattice are the controls; :standard is the regression.
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        sl = LongitudinalSlicing(nslices=5, method=:normal_quantile, center_position=:centroid)
        mk(pol) = begin
            set_global_rng!(seed=91, method=:philox)
            e = Beam(4000, pol, Float64; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0, rng_id=1,
                charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            p = Beam(4000, pol, Float64; beta=(0.8, 0.072, 90.9), alpha=(0.0, 0.0, 0.0),
                emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0, rng_id=2,
                charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
            (e, p)
        end
        run_pair(pol, gt) = begin
            e, p = mk(pol)
            solver = PICPoissonSolver(; slicing=sl, grid=(32, 32), green_type=gt,
                                        luminosity_schedule=nothing)
            ip = StrongStrongCollision(:ip; poisson_solver=solver)
            task = StrongStrongTask((ip,), (ip,))
            sink = Any[]
            Base.ScopedValues.with(Octopus._ACTIVE_PIC_LUMINOSITY_PAIR_SINK => sink) do
                execute!(task, e, p; turns=2)
            end
            Octopus.CUDA.synchronize()
            hist = pol isa CUDAExecutionPolicy ?
                Octopus._strong_strong_contract_cuda_cache_history(task) :
                Octopus._strong_strong_contract_cpu_cache_history(task)
            pairs = Dict((r.turn, r.i, r.j) => r.luminosity for r in sink)
            coords = [Array(a) for b in (e, p) for a in coordinate_arrays(b)]
            (coords=coords, pairs=pairs, hist=hist)
        end
        coord_rel(a, b) = maximum(maximum(abs.(ca .- cb)) / maximum(abs, ca)
                                  for (ca, cb) in zip(a.coords, b.coords))
        pair_rel(a, b) = keys(a.pairs) == keys(b.pairs) && !isempty(a.pairs) ?
            maximum(abs(b.pairs[k] - a.pairs[k]) / max(abs(a.pairs[k]), eps()) for k in keys(a.pairs)) : Inf
        for gt in (:integrated, :standard, :lattice)
            @testset let green_type = gt
                cpu = run_pair(CPUThreadsBackend, gt)
                gpu1 = run_pair(CUDAExecutionPolicy(), gt)
                gpu2 = run_pair(CUDAExecutionPolicy(), gt)
                @test length(cpu.pairs) == 50                 # 25 slice pairs x 2 turns compared
                @test coord_rel(cpu, gpu1) <= 1e-11            # CPU against CUDA
                @test pair_rel(cpu, gpu1) <= 1e-11
                @test cpu.hist == gpu1.hist                   # same cache hit/miss/rebuild history
                @test cpu.hist[1] > 0                         # with reuse actually exercised
                @test coord_rel(gpu1, gpu2) <= 1e-11           # CUDA run-to-run
                @test pair_rel(gpu1, gpu2) <= 1e-11
            end
        end
    else
        @test_skip "CUDA device not available"
    end
end
if _lane_gate("PIC green_type=:lattice")
@testset "PIC green_type=:lattice" begin
    # The lattice Green function inverts the five-point discrete Laplacian exactly
    # instead of discretizing the continuum -ln r. Derivation and measurements:
    # docs/theory/pic_free_space_kernels.md Section 3.4.
    nx = ny = 32

    # (a) the kernel must reproduce -ln r away from the origin, with the additive
    #     gauge constant C = gamma + (3/2)ln2 for the isotropic lattice
    tab = Octopus._pic_lattice_green_table(nx, ny, 1.0)
    at(m) = tab[m + 2nx + 1, 2ny + 1]
    C = -at(8) - log(8.0)
    @test isapprox(C, 0.5772156649015329 + 1.5 * log(2.0); atol=2e-3)
    for m in (12, 16)
        @test isapprox(at(m), -(log(m) + C); atol=5e-3)
    end
    # nearest neighbour is the exact lattice value 1/4 (in the 2pi convention)
    @test isapprox(abs(at(1)), pi / 2; rtol=1e-5)

    # (b) it depends only on the aspect ratio, not the absolute spacing -- this is
    #     what makes one cached table serve every slice pair
    g1 = Matrix{Float64}(undef, 2nx, 2ny)
    g2 = Matrix{Float64}(undef, 2nx, 2ny)
    Octopus._pic_green_lattice!(g1, 0.0, 0.0, 0.0, 0.0, 1.0e-4, 5.0e-5, nx, ny)
    Octopus._pic_green_lattice!(g2, 0.0, 0.0, 0.0, 0.0, 2.0e-4, 1.0e-4, nx, ny)
    @test g1 == g2                       # same rho => same table, exactly

    # (c) reaches its runtime consumer: a different kernel must change the answer
    sl = LongitudinalSlicing(nslices=4, method=:normal_quantile, center_position=:centroid)
    mk() = begin
        set_global_rng!(seed=91, method=:philox)
        e = Beam(3000, CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.7),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
            rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        p = Beam(3000, CPUThreadsBackend, Float64; beta=(0.8, 0.072, 90.9),
            alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0,
            rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
        (e, p)
    end
    run(gt) = begin
        e, p = mk()
        l = collide!(PICPoissonSolver(; slicing=sl, grid=(64, 64), green_type=gt), e, p, CPUThreadsBackend)
        (l, vcat(coordinate_arrays(e)...))
    end
    l_int, c_int = run(:integrated)
    l_lat, c_lat = run(:lattice)
    @test all(isfinite, c_lat) && isfinite(l_lat)
    @test c_int != c_lat                                   # reaches the consumer
    @test isapprox(l_lat, l_int; rtol=1e-3)                # same physics

    # (d) rejected cleanly rather than silently ignored
    @test_throws ArgumentError PICPoissonSolver(green_type=:bogus)

    # (d2) the EXPERIMENTAL label is part of the contract with users: :lattice is
    #      1.74x slower and ~645 MB at grid 128, so the option metadata (which
    #      solver_help renders) must keep saying so.
    @test occursin("EXPERIMENTAL", solver_option_schema(PICPoissonSolver).green_type.meaning)

    # (e) CPU/CUDA parity on every execution route
    if Octopus._HAS_CUDA && Octopus.CUDA.functional()
        flat(b) = vcat((Array(a) for a in coordinate_arrays(b))...)
        mkp(pol) = begin
            set_global_rng!(seed=91, method=:philox)
            e = Beam(3000, pol, Float64; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0, rng_id=1,
                charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            p = Beam(3000, pol, Float64; beta=(0.8, 0.072, 90.9), alpha=(0.0, 0.0, 0.0),
                emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0, rng_id=2,
                charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
            (e, p)
        end
        # every CUDA PIC route of the one route source (plan step 4, U37-10; a
        # hand list of four until then), plus the default route without the cache
        for kw in ((r.options for r in Octopus._cuda_interaction_routes(PICPoissonSolver))...,
                   (green_cache=false,))
            # The CPU reference must use the SAME options: green_cache and batch_mode
            # change the grid on both backends, so a fixed-default reference would be
            # comparing two different configurations.
            e0, p0 = mkp(CPUThreadsBackend)
            collide!(PICPoissonSolver(; slicing=sl, grid=(64, 64), green_type=:lattice, kw...),
                     e0, p0, CPUThreadsBackend)
            ref = flat(e0)
            e2, p2 = mkp(CUDAExecutionPolicy())
            collide!(PICPoissonSolver(; slicing=sl, grid=(64, 64), green_type=:lattice, kw...),
                     e2, p2, CUDABackend)
            @test maximum(abs.(flat(e2) .- ref)) < 1e-13
        end
    else
        # Part (e) alone is GPU-only; without this the testset shrinks from 15
        # assertions to 10 on a CPU-only host with nothing to show for it
        # (2026-08-05_b audit, U20-3).
        @test_skip "CUDA device not available"
    end
end
end # _lane_gate("PIC green_type=:lattice")
@testset "The lattice Green box is sized in physical units, not index units" begin
    # `_PIC_LATTICE_GREEN_MULT = 8` multiplied the padded extent on BOTH axes, which
    # is an index-unit criterion. The periodic box is `Mx*hx` by `My*hy`, so at
    # rho = hx/hy = 11 it was eleven times flatter than it was wide while the
    # separations it must cover are eleven times wider than tall in physical units.
    # Points far along x therefore saw their y-images. Measured end to end: at the
    # 11:1 production aspect ratio `:lattice` was 10.3x WORSE than the `:integrated`
    # default it exists to improve on (3.21e-2 vs 3.10e-3), and got worse with grid
    # refinement -- the signature of an error that is not discretization.

    # (a) the multiplier scales on the fine-spacing axis, symmetrically, and caps
    @test Octopus._pic_lattice_box_mult(1.0) == (8, 8)
    @test Octopus._pic_lattice_box_mult(5.0) == (8, 40)
    @test Octopus._pic_lattice_box_mult(0.2) == (40, 8)
    let (mx, my) = Octopus._pic_lattice_box_mult(25.0)
        @test mx == 8 && my == Octopus._PIC_LATTICE_GREEN_MULT_MAX   # the cap binds
    end
    # symmetric under rho -> 1/rho
    for rho in (2.0, 5.0, 11.0, 25.0)
        @test Octopus._pic_lattice_box_mult(rho) == reverse(Octopus._pic_lattice_box_mult(1 / rho))
    end

    # (b) the property the box controls: along the COARSE axis, where the physical
    # separation is large, the table must be -ln r + const. That is the part
    # box contamination destroys; the fine-axis deviation is the genuine
    # near-origin lattice correction and is expected to remain.
    nx = ny = 64
    for rho in (1.0, 5.0, 11.0, 25.0)
        tab = Octopus._pic_lattice_green_table(nx, ny, rho)
        at(m) = tab[m + 2nx + 1, 0 + 2ny + 1]
        C = -at(8) - log(8.0)
        worst = maximum(abs(at(m) + log(float(m)) + C) for m in (12, 16, 24, 32))
        # post-fix worst is 7.3e-4 (rho=1) to 5.1e-3 (rho=25, at the cap);
        # pre-fix it was 1.4e-1 at rho=11, so this bound is discriminating
        @test worst < 1.0e-2
    end

    # (c) rho = 1 is untouched, so every previously recorded isotropic result stands
    @test Octopus._pic_lattice_box_mult(1.0) == (8, 8)
    let tab = Octopus._pic_lattice_green_table(32, 32, 1.0)
        @test isapprox(abs(tab[1 + 2 * 32 + 1, 2 * 32 + 1]), pi / 2; rtol=1e-5)
    end
end
@testset "Source and field grids keep equal extent, which the field derivative assumes" begin
    # `E = -grad(phi)` is differenced with a cell size taken from the SOURCE grid
    # (pic_cpu.jl `_pic_solve_drifted_field_with_green_fft!` passes
    # `source_grid.width/(nx-1)` into `_pic_field!`), while `phi` is interpolated on
    # the FIELD grid (`_pic_interpolate_kick` uses `grid.width/(nx-1)`). Those agree
    # only because `_pic_interaction_grids` returns the same width/height for both
    # grids, differing in origin alone.
    #
    # That is an unstated invariant of exactly the shape audit part 3's S14 turned
    # out to be: established by one function, silently depended on by another. And
    # it is worse than S14 in one respect -- BOTH backends take the spacing from the
    # source grid, so a divergence would make them wrong identically and CPU/CUDA
    # parity could not see it. Hence a direct test of the invariant rather than of
    # any output.
    # Deterministic sweep rather than a seeded RNG: the claim is about an
    # invariant, so exhausting the option cross-product is both reproducible and
    # more pointed than sampling. Boxes are deliberately asymmetric between the
    # source and field beams, which is the case where equal extents are least
    # obvious -- `_pic_interaction_grids` takes the max span per axis.
    boxes = (
        (-1.0e-3, 1.0e-3, -1.0e-4, 1.0e-4, -2.0e-3, 2.0e-3, -3.0e-4, 3.0e-4),
        (-3.0e-4, 2.5e-4, -2.0e-5, 3.0e-5, -1.0e-4, 4.0e-4, -4.0e-5, 1.0e-5),
        (0.0, 5.0e-3, 0.0, 1.0e-5, -5.0e-3, 0.0, -1.0e-5, 0.0),
        (-7.0e-6, 7.0e-6, -9.0e-3, 9.0e-3, -1.0e-6, 1.0e-6, -1.0e-2, 1.0e-2),
    )
    for gt in (:integrated, :standard, :lattice),
        q in (0.0, 0.125),
        mte in ((0.0, 0.0), (2.0e-3, 2.0e-4)),
        b in boxes

        s = PICPoissonSolver(; grid=(64, 64), green_type=gt,
                               grid_quantize=q, min_transverse_extent=mte)
        sxmin, sxmax, symin, symax, fxmin, fxmax, fymin, fymax = b
        sg, fg = Octopus._pic_interaction_grids(s, sxmin, sxmax, symin, symax,
                                                   fxmin, fxmax, fymin, fymax)
        # (a) as produced
        @test sg.width == fg.width
        @test sg.height == fg.height
        # (b) after the Green cache's expansion, which scales both by one factor
        es = Octopus._pic_expand_grid_by(sg, 1.25)
        ef = Octopus._pic_expand_grid_by(fg, 1.25)
        @test es.width == ef.width
        @test es.height == ef.height
        # (c) after the part-3 realignment, which must move origins only
        ra, rb = Octopus._pic_realign_expanded_grids(gt, es, ef, 64, 64)
        @test ra.width == rb.width
        @test ra.height == rb.height
        @test ra.width == es.width && rb.width == ef.width
    end
    # negative control: the equality is a real constraint, not trivially
    # true. The old form asserted sg.width != fg.width * 1.01, which only
    # excludes width == 0 (2026-08-05 audit, U17-8). The real control: the
    # two beams' raw spans genuinely differ, so equal produced widths mean
    # the shared max-span rule did the work, not identical inputs.
    let s = PICPoissonSolver(; grid=(64, 64))
        sxmin, sxmax, symin, symax = -1e-3, 1e-3, -1e-4, 1e-4
        fxmin, fxmax, fymin, fymax = -2e-3, 2e-3, -3e-4, 3e-4
        @test (sxmax - sxmin) != (fxmax - fxmin)
        @test (symax - symin) != (fymax - fymin)
        sg, fg = Octopus._pic_interaction_grids(s, sxmin, sxmax, symin, symax,
                                                   fxmin, fxmax, fymin, fymax)
        @test sg.width == fg.width
        @test sg.height == fg.height
        @test sg.width > 0 && sg.height > 0
    end
end
if _lane_gate("Green-cache expansion preserves the grid alignment its kernels require")
@testset "Green-cache expansion preserves the grid alignment its kernels require" begin
    # `_pic_expand_grid_by` scales `width` with the node count fixed, so the cell
    # size grows while the origin separation does not: an exact k-cell separation
    # became k/(1+growth) cells. `:lattice` is tabulated by INTEGER separation and
    # `_pic_green_lattice!` rounded silently, so the cached Green function was that
    # of a source displaced by the residual -- measured 0.400 cells at the default
    # growth of 0.25, on both CPU and CUDA, which is why the parity test agreed.
    nx = ny = 64
    seps(s, sg, fg) = begin
        hx = sg.width / (nx - 1); hy = sg.height / (ny - 1)
        ((fg.x0 - sg.x0) / hx, (fg.y0 - sg.y0) / hy)
    end
    frac(v) = abs(v - round(v))

    for gt in (:lattice, :standard, :integrated)
        s = PICPoissonSolver(; grid=(nx, ny), green_type=gt)
        sg, fg = Octopus._pic_interaction_grids(s, -3.0e-4, 2.5e-4, -2.0e-5, 3.0e-5,
                                                   -1.0e-4, 4.0e-4, -4.0e-5, 1.0e-5)
        dx0, dy0 = seps(s, sg, fg)
        # what _pic_interaction_grids guarantees: integer for :lattice/:integrated,
        # a deliberate half cell for :standard
        want = gt === :standard ? 0.5 : 0.0
        @test frac(dx0 - want) < 1e-9
        @test frac(dy0 - want) < 1e-9

        sgE = Octopus._pic_expand_grid_by(sg, 1.25)
        fgE = Octopus._pic_expand_grid_by(fg, 1.25)
        # the expansion on its own destroys it -- this is the defect, kept as the
        # negative control so the test below cannot pass vacuously
        dxE, _ = seps(s, sgE, fgE)
        @test frac(dxE - want) > 0.1

        sgA, fgA = Octopus._pic_realign_expanded_grids(gt, sgE, fgE, nx, ny)
        dxA, dyA = seps(s, sgA, fgA)
        if gt === :integrated
            # deliberately untouched: its kernel is evaluated at real coordinates,
            # and moving the default mesh would change results that carry no defect
            @test (sgA.x0, fgA.x0) == (sgE.x0, fgE.x0)
        else
            @test frac(dxA - want) < 1e-9
            @test frac(dyA - want) < 1e-9
        end
    end

    # `_pic_green_lattice!` now refuses a fractional separation instead of rounding
    let s = PICPoissonSolver(; grid=(nx, ny), green_type=:lattice)
        sg, fg = Octopus._pic_interaction_grids(s, -3.0e-4, 2.5e-4, -2.0e-5, 3.0e-5,
                                                   -1.0e-4, 4.0e-4, -4.0e-5, 1.0e-5)
        hx = sg.width / (nx - 1); hy = sg.height / (ny - 1)
        g = Matrix{Float64}(undef, 2nx, 2ny)
        @test Octopus._pic_green_lattice!(g, fg.x0, fg.y0, sg.x0, sg.y0, hx, hy, nx, ny) === g
        @test_throws ArgumentError Octopus._pic_green_lattice!(
            g, fg.x0 + 0.4 * hx, fg.y0, sg.x0, sg.y0, hx, hy, nx, ny)
    end

    # end to end: the combination that carried the defect is the DEFAULT cache
    sl = LongitudinalSlicing(nslices=4, method=:normal_quantile, center_position=:centroid)
    mk() = begin
        set_global_rng!(seed=91, method=:philox)
        e = Beam(2000, CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.7),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
            rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        p = Beam(2000, CPUThreadsBackend, Float64; beta=(0.8, 0.072, 90.9),
            alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0,
            rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
        (e, p)
    end
    for gt in (:lattice, :standard, :integrated)
        e, p = mk()
        l = collide!(PICPoissonSolver(; slicing=sl, grid=(64, 64), green_type=gt,
                                        green_cache=true), e, p, CPUThreadsBackend)
        @test isfinite(l) && all(isfinite, vcat(coordinate_arrays(e)...))
    end
end
end # _lane_gate("Green-cache expansion preserves the grid alignment its kernels require")
@testset "grid_extent is rejected, not ignored, where no estimator runs" begin
    # `grid_extent` is consumed by `_pic_axis_extent`, which only the per-slice-pair
    # sizing path calls. `:source_slice` sizes from `_pic_union_bounds` and `:node`
    # from `_pic_build_node_grids!`, both plain min/max -- so a non-default value was
    # accepted and produced BIT-IDENTICAL results. Same class as the hybrid solver's
    # dropped `grid_extent` (audit part 2 S8), and rejected the same way.
    for ig in (:node, :source_slice)
        @test_throws ArgumentError PICPoissonSolver(interaction_grid=ig, grid_extent=:sigma)
        @test PICPoissonSolver(interaction_grid=ig).grid_extent === :extrema
        @test PICPoissonSolver(interaction_grid=ig, grid_extent=:extrema).interaction_grid === ig
    end
    # the mode that DOES read it keeps working -- otherwise the check above would
    # pass by forbidding the option outright
    @test PICPoissonSolver(interaction_grid=:slice_pair, grid_extent=:sigma).grid_extent === :sigma
end
@testset "Dropped PIC charge reaches a reader" begin
    # `_PICCPUWorkspace.dropped` documented itself as "Never silent", `grid_extent`'s
    # option metadata promises out-of-range particles are "dropped and counted", and
    # validation/README.md says the count must stay at zero in production. The
    # counter was incremented in `_pic_interaction!` and read by NOTHING in the
    # repository -- the one validation script with a `dropped` column recomputes its
    # own from `_pic_axis_extent`.
    sl = LongitudinalSlicing(nslices=4, method=:normal_quantile, center_position=:centroid)
    # Fresh stream ids (the suite's convention, `_unheld_rng_id`): the beams
    # claimed `rng_id = 1` and `2` explicitly, and the `@test_logs run()` below
    # asserts SILENCE, so the block's verdict depended on whether an earlier
    # block in the same process had auto-assigned those two ids to an observer
    # (the registry warns on an explicit claim of a held id). It had, under the
    # stage runner with "BPM reads a device number, not the truth" ahead of it
    # (fix batch 2 integration, 2026-10-20); the full suite's earlier explicit
    # claims hid the coupling. Computed once, so every `mk()` builds the same beams.
    dropped_id = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000)
    dropped_id2 = Octopus._unheld_rng_id(dropped_id + 1)
    # sigma = (106.0e-6, 9.5e-6, 7.0e-3) and (95.0e-6, 8.5e-6, 6.0e-2) until API migration
    # stage 3: the deprecated spelling's warning would break the `@test_logs run()` silence
    # pins below (found by the stage-4C close's only= run). The emit route's sizes sqrt(beta * emit) equal
    # these sigmas bit for bit (measured).
    mk() = begin
        set_global_rng!(seed=91, method=:philox)
        e = Beam(3000, CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.7),
            alpha=(0.0, 0.0, 0.0),
            emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
            rng_id=dropped_id, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        p = Beam(3000, CPUThreadsBackend, Float64; beta=(0.8, 0.072, 90.9),
            alpha=(0.0, 0.0, 0.0),
            emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0,
            rng_id=dropped_id2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
        (e, p)
    end
    run(; kw...) = begin
        e, p = mk()
        collide!(PICPoissonSolver(; slicing=sl, grid=(64, 64), kw...), e, p, CPUThreadsBackend)
    end
    # the default covers every particle by construction, so it must stay silent
    @test_logs run()
    @test_logs run(grid_extent=:extrema)
    # a deliberately under-covering estimator must not be silent, and the
    # count it reports must be a real one — the bare (:warn,) pin passed
    # with any message carrying any count (2026-08-05 audit, U17-8)
    dropped_logs, _ = Test.collect_test_logs() do
        run(grid_extent=:sigma, grid_extent_sigma=1.5)
    end
    dropped_warns = [l for l in dropped_logs
                     if occursin("dropped particles", string(l.message))]
    @test !isempty(dropped_warns)
    @test all(l -> l.kwargs[:dropped] isa Integer && l.kwargs[:dropped] > 0,
              dropped_warns)

    # and the count is against the MESH, not the estimator box: the mesh carries
    # 1.5 cells of margin, so a particle in the margin is interpolated, not dropped
    @test Octopus._pic_count_outside_box([0.5, 1.5, 2.5], [1.5, 1.5, 1.5],
                                         1.0, 2.0, 1.0, 2.0) == 2
    # A NaN coordinate counts as outside -- but note this assertion alone does
    # NOT pin the `isfinite` guard (2026-08-05_b audit, U20-10): every
    # comparison with NaN is already false, so `xlo <= NaN <= xhi` rejects the
    # particle on its own and removing the guard still passes. Measured by
    # injection: "NaN-blind" passes.
    @test Octopus._pic_count_outside_box([1.0, NaN, 2.0], [1.5, 1.5, 1.5],
                                         1.0, 2.0, 1.0, 2.0) == 1
    # THIS is what the guard is for, and what nothing exercised: with an
    # infinite bound the range test alone accepts a NaN (`-Inf <= NaN <= Inf`
    # is still false, but `isfinite` is what makes the intent explicit for the
    # infinite-box case the estimators can produce). A box that covers
    # everything must still reject a particle that is nowhere.
    @test Octopus._pic_count_outside_box([1.0, NaN, 2.0], [1.5, 1.5, 1.5],
                                         -Inf, Inf, -Inf, Inf) == 1
    # per PARTICLE, not per axis: a corner escapee — outside in both x and y —
    # used to increment the counter by 2 (2026-08-05 audit, U5-6)
    @test Octopus._pic_count_outside_box([5.0], [5.0], 1.0, 2.0, 1.0, 2.0) == 1
    # the drifted variant counts each source particle once, however many of the
    # sL/sR deposit planes (or axes) miss the box (2026-08-05 audit, U5-5/U5-6)
    @test Octopus._pic_count_outside_box_drifted(
        [1.5], [10.0], [1.5], [10.0], 0.1, -0.1, 1.0, 2.0, 1.0, 2.0) == 1

    # SOURCE-side drops are counted too: under grid_extent = :sigma a source
    # outlier's charge is dropped by the deposit's zero-weight branch, and that
    # used to leave dropped == 0 with ~1 particle-charge silently missing from
    # the field (2026-08-05 audit, U5-5).
    let nx = 32, ny = 32
        solver = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, grid=(nx, ny),
                                  green_cache=false, grid_extent=:sigma,
                                  grid_extent_sigma=2.0)
        nsrc = 4001
        sx = [i <= 2000 ? -1.0e-4 : 1.0e-4 for i in 1:4000]
        push!(sx, 3.0e-3)                        # one source outlier at ~30 sigma
        sy = [isodd(i) ? -1.0e-4 : 1.0e-4 for i in 1:nsrc]
        source = (x=sx, px=zeros(nsrc), y=sy, py=zeros(nsrc),
                  z=zeros(nsrc), pz=zeros(nsrc))
        nf = 1000
        fx = [isodd(i) ? -1.0e-4 : 1.0e-4 for i in 1:nf]
        fy = [i % 4 < 2 ? -1.0e-4 : 1.0e-4 for i in 1:nf]
        field = (x=fx, px=zeros(nf), y=fy, py=zeros(nf), z=zeros(nf), pz=zeros(nf))
        param = (weight=1.0, lb=-1.0e-3, center=0.0, rb=1.0e-3)
        ws = Octopus._pic_cpu_workspace(Float64, nx, ny)
        ws.dropped[] = 0
        Octopus._pic_interaction!(solver, source, param, field, param, 1.0e-6,
                                  ws, nothing, nothing)
        @test ws.dropped[] == 1                          # was 0
        @test isapprox(nsrc - sum(ws.charge), 1.0; atol=1e-9)  # the missing charge
    end

    # 2026-08-05_b audit, U6-1. Everything above runs on interaction_grid =
    # :slice_pair with grid_extent = :sigma. The counting used to be gated on
    # `grid_extent !== :extrema`, while `_validate_pic_solver` REJECTS any
    # non-:extrema grid_extent for :node and :source_slice -- so in exactly the
    # two modes whose meshes are built before the collision (at turn start, and
    # at the source slice's first use) and deposited into after the
    # intra-collision kicks, the tripwire was structurally unreachable. Measured
    # on an EIC-like pair: 2 of 1,800,000 source deposits outside the mesh under
    # :node with dropped == 0 and no warning.
    #
    # Reachability is what this pins, and it is asserted by injection rather
    # than by hoping a particle escapes: with the counters forced to report,
    # :node and :source_slice must produce a nonzero tally and :slice_pair must
    # not (there `:extrema` covers by construction, and the block is skipped on
    # purpose so the default path pays nothing).
    let nx = 8, ny = 8
        solver = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
            grid=(nx, ny), green_cache=false, interaction_grid=:node,
            slicing=LongitudinalSlicing(nslices=2, method=:equal_count))
        ns = 800
        sx = [1.0e-4 * sin(0.7i) for i in 1:ns]
        sy = [1.0e-4 * sin(0.31i) for i in 1:ns]
        source = (x=sx, px=zeros(ns), y=sy, py=zeros(ns),
                  z=zeros(ns), pz=zeros(ns), weight=fill(1.0, ns))
        nf = 400
        field = (x=[1.0e-4 * sin(1.1i) for i in 1:nf], px=zeros(nf),
                 y=[1.0e-4 * sin(0.53i) for i in 1:nf], py=zeros(nf),
                 z=zeros(nf), pz=zeros(nf))
        param = (weight=1.0, lb=-1.0e-3, center=0.0, rb=1.0e-3)
        cache = Dict{Int,Any}()
        Octopus._pic_build_node_grids!(cache, solver, Float64, source, 0.0,
                                       (x=field.x, px=field.px, y=field.y, py=field.py,
                                        z=field.z, pz=field.pz),
                                       [1:nf, 1:nf], [-1.0e-3, 0.0, 1.0e-3])
        gL, gR = cache[1], cache[2]
        ws = Octopus._pic_cpu_workspace(Float64, nx, ny)

        ws.dropped[] = 0
        Octopus._pic_interaction_node!(solver, source, param, field, param,
                                       1.0e-6, ws, gL, gR)
        before = ws.dropped[]
        # A whole-field node mesh drops nothing on the benign pass (2026-10-18
        # audit F-221/U37-4: `1:nf` handed `_pic_build_node_grids!` ONE field
        # particle per slice, collapsed the field boxes to points and dropped
        # 295 of the 800 deposits before anything was displaced; the CUDA half
        # below always built `[1:nf, 1:nf]` and measured 0).
        @test before == 0

        # The mechanism itself: the node mesh is built at TURN START and
        # deposited into after the intra-collision kicks have moved the
        # particles. Displacing one source particle far past the mesh
        # reproduces that, and it must be counted rather than vanishing through
        # the zero-weight branch. Before the fix this path carried no counting
        # call of any kind, so BOTH numbers were 0 and the difference could not
        # exist -- which is what makes the increase, not the absolute value,
        # the assertion worth pinning.
        source.x[1] = 1.0e3
        ws.dropped[] = 0
        Octopus._pic_interaction_node!(solver, source, param, field, param,
                                       1.0e-6, ws, gL, gR)
        @test ws.dropped[] > before
    end

    # 2026-10-18 audit F-9 (U4-1): the node tally counted the field side against
    # `gL.field_grid` only, never against `gR.field_grid` the kick blend also
    # reads, and never the longitudinal plane (node s+1 at drift sR deposited
    # onto gL's mesh for `phi_L - phi_Z`), so a field particle inside gL but
    # outside gR and a source particle inside gL at sL but outside it at sR both
    # vanished through the zero-weight branch uncounted (measured at kbb = 3e-7
    # on a graded beam: 1284 shipped, 117 right-mesh and 103 phi_Z escapes
    # uncounted). Every deposit and every interpolation is now counted against
    # the mesh IT reads -- five events per pair under the longitudinal kick --
    # and the expectation is DERIVED here from those five box tests on the
    # meshes the interaction read, so the pin is the definition, not a number.
    # The fixture makes the two meshes differ: an asymmetric source so one drift
    # can be inside where the other is outside, and a WIDE field slice 1 beside
    # a NARROW field slice 2, so node 2's field box (slices 1 and 2) exceeds
    # node 3's (slice 2 alone); field slice 2 reads gL = node 2, gR = node 3.
    node_fixture() = begin
        nx = 8; ny = 8
        solver = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
            grid=(nx, ny), green_cache=false, interaction_grid=:node,
            slicing=LongitudinalSlicing(nslices=2, method=:equal_count))
        ns = 800; nf = 400; half = nf ÷ 2
        source = (x=[1.0e-4 * (1 + sin(0.7i)) for i in 1:ns], px=zeros(ns),
                  y=[1.0e-4 * sin(0.31i) for i in 1:ns], py=zeros(ns),
                  z=zeros(ns), pz=zeros(ns))
        fx = [(i <= half ? 2.0e-4 : 1.0e-4) * sin(1.1i) for i in 1:nf]
        fy = [(i <= half ? 2.0e-4 : 1.0e-4) * sin(0.53i) for i in 1:nf]
        field_all = (x=fx, px=zeros(nf), y=fy, py=zeros(nf), z=zeros(nf), pz=zeros(nf))
        slice1 = (x=fx[1:half], px=zeros(half), y=fy[1:half], py=zeros(half),
                  z=zeros(half), pz=zeros(half))
        field = (x=fx[(half + 1):nf], px=zeros(nf - half), y=fy[(half + 1):nf],
                 py=zeros(nf - half), z=zeros(nf - half), pz=zeros(nf - half))
        boundary = [-1.0e-3, 0.0, 1.0e-3]
        psrc = (weight=1.0, lb=-1.0e-3, center=0.0, rb=1.0e-3)
        pfld = (weight=0.5, lb=0.0, center=5.0e-4, rb=1.0e-3)       # field slice 2
        (; nx, ny, solver, source, field_all, slice1, field, boundary, psrc, pfld, half, nf)
    end
    # The two injected escapes, placed from the BUILT meshes: a field particle
    # midway between gR's right edge and gL's (inside gL, outside gR), and a
    # source particle whose sR drift carries it half a mesh width past gL's
    # left edge while its sL drift (zero for this slice pair) leaves it put.
    function node_inject!(f, gL, gR)
        right(g) = g.x0 + g.width
        @test right(gL.field_grid) > right(gR.field_grid)          # the premise
        f.field.x[1] = 0.5 * (right(gR.field_grid) + right(gL.field_grid))
        sL = 0.5 * (f.psrc.center - f.pfld.lb)
        sR = 0.5 * (f.psrc.center - f.pfld.rb)
        @test sL == 0.0 && sR < 0.0
        f.source.x[1] = 1.0e-4
        f.source.px[1] = (gL.source_grid.x0 - 0.5 * gL.source_grid.width - f.source.x[1]) / sR
        return sL, sR
    end
    # The definition: each of the five deposits/interpolations against the
    # mesh it reads -- source at sL on gL, at sR on gR, at sR on gL (phi_Z),
    # field on gL and on gR.
    node_expected(f, gL, gR, sL, sR) = begin
        box(g) = (g.x0, g.x0 + g.width, g.y0, g.y0 + g.height)
        s = f.source
        Octopus._pic_count_outside_box_drifted(s.x, s.px, s.y, s.py, sL, sL, box(gL.source_grid)...) +
        Octopus._pic_count_outside_box_drifted(s.x, s.px, s.y, s.py, sR, sR, box(gR.source_grid)...) +
        Octopus._pic_count_outside_box_drifted(s.x, s.px, s.y, s.py, sR, sR, box(gL.source_grid)...) +
        Octopus._pic_count_outside_box(f.field.x, f.field.y, box(gL.field_grid)...) +
        Octopus._pic_count_outside_box(f.field.x, f.field.y, box(gR.field_grid)...)
    end
    let f = node_fixture()
        cache = Dict{Int,Any}()
        Octopus._pic_build_node_grids!(cache, f.solver, Float64, f.source, 0.0, f.field_all,
                                       [1:f.half, (f.half + 1):f.nf], f.boundary)
        gL, gR = cache[2], cache[3]
        ws = Octopus._pic_cpu_workspace(Float64, f.nx, f.ny)
        ws.dropped[] = 0
        Octopus._pic_interaction_node!(f.solver, f.source, f.psrc, f.field, f.pfld, 1.0e-6, ws, gL, gR)
        @test ws.dropped[] == 0                                      # benign: every mesh covers
        sL, sR = node_inject!(f, gL, gR)
        expected = node_expected(f, gL, gR, sL, sR)
        # The field escape once (outside gR alone); the source escape twice (at
        # sR it is outside gL's mesh AND gR's, which share the source extent).
        @test expected == 3
        ws.dropped[] = 0
        Octopus._pic_interaction_node!(f.solver, f.source, f.psrc, f.field, f.pfld, 1.0e-6, ws, gL, gR)
        @test ws.dropped[] == expected                               # was 1: the sR-on-gR count alone
    end

    # 2026-08-05_b audit, U1-5: the CUDA routes had no dropped-charge counter
    # of ANY kind -- `grep -c dropped pic_cuda.jl` found nothing but a comment
    # -- and because a dropped particle changes both backends' fields
    # identically, the parity contracts could never see the gap. On CUDA the
    # CPU counting gate is live exactly under interaction_grid = :node
    # (`_require_cuda_pic_options` forces grid_extent = :extrema and rejects
    # :source_slice), so the counters sit on the two node routes and count the
    # SAME event the CPU counts: a particle outside the final mesh box, once
    # per particle however many planes or axes miss. That definition is what
    # makes every assertion below an EQUALITY against the CPU, not a bare
    # "warns on CUDA too".
    if CUDA_TESTS_ACTIVE
        # The kernels count what `_pic_count_outside_box*` count, including
        # the NaN and both-planes-miss conventions, and the indexed variant
        # agrees with the CPU helper on the sliced arrays.
        let n = 512
            set_global_rng!(seed=17, method=:philox)
            hx = randn(n) .* 1e-4; hpx = randn(n) .* 1e-5
            hy = randn(n) .* 1e-4; hpy = randn(n) .* 1e-5
            hz = randn(n) .* 1e-3
            hx[7] = 25.0; hy[13] = -40.0; hx[99] = NaN
            grid = (x0=-2.0e-4, width=4.0e-4, y0=-2.0e-4, height=4.0e-4)
            sL, sR = 3.0e-3, -2.0e-3
            rep = (x=Octopus.CUDA.CuArray(hx), px=Octopus.CUDA.CuArray(hpx),
                   y=Octopus.CUDA.CuArray(hy), py=Octopus.CUDA.CuArray(hpy),
                   z=Octopus.CUDA.CuArray(hz))
            dropped = Octopus.CUDA.zeros(Int32, 1)
            Octopus._cuda_pic_count_outside_drifted!(dropped, rep, nothing, sL, sR, grid)
            @test Int(Array(dropped)[1]) == Octopus._pic_count_outside_box_drifted(
                hx, hpx, hy, hpy, sL, sR,
                grid.x0, grid.x0 + grid.width, grid.y0, grid.y0 + grid.height)
            idx = collect(Int32, 1:3:n)
            fill!(dropped, Int32(0))
            Octopus._cuda_pic_count_outside_drifted!(
                dropped, rep, Octopus.CUDA.CuArray(idx), sL, sR, grid)
            @test Int(Array(dropped)[1]) == Octopus._pic_count_outside_box_drifted(
                hx[idx], hpx[idx], hy[idx], hpy[idx], sL, sR,
                grid.x0, grid.x0 + grid.width, grid.y0, grid.y0 + grid.height)
            # Field side: drift by 0.5*(z - center) on host, then the plain
            # CPU box count is the reference.
            c0 = 1.0e-4
            xd = hx .+ hpx .* (0.5 .* (hz .- c0))
            yd = hy .+ hpy .* (0.5 .* (hz .- c0))
            fill!(dropped, Int32(0))
            Octopus._cuda_pic_count_outside_zdrift!(dropped, rep, nothing, c0, grid)
            @test Int(Array(dropped)[1]) == Octopus._pic_count_outside_box(
                xd, yd, grid.x0, grid.x0 + grid.width, grid.y0, grid.y0 + grid.height)
        end

        # The same U6-1 injection as the CPU block above, on identical
        # coordinates and identical whole-field node meshes: benign is 0 on
        # both backends, and the displaced particle's count is EQUAL, not
        # merely nonzero.
        let nx = 8, ny = 8
            solver = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                grid=(nx, ny), green_cache=false, interaction_grid=:node,
                batch_mode=:sequential, cuda_async=false,
                slicing=LongitudinalSlicing(nslices=2, method=:equal_count))
            ns = 800; nf = 400
            sxh = [1.0e-4 * sin(0.7i) for i in 1:ns]
            syh = [1.0e-4 * sin(0.31i) for i in 1:ns]
            fxh = [1.0e-4 * sin(1.1i) for i in 1:nf]
            fyh = [1.0e-4 * sin(0.53i) for i in 1:nf]
            param = (weight=1.0, lb=-1.0e-3, center=0.0, rb=1.0e-3)
            cpu_source = (x=copy(sxh), px=zeros(ns), y=copy(syh), py=zeros(ns),
                          z=zeros(ns), pz=zeros(ns), weight=fill(1.0, ns))
            cpu_field = (x=copy(fxh), px=zeros(nf), y=copy(fyh), py=zeros(nf),
                         z=zeros(nf), pz=zeros(nf))
            ccache = Dict{Int,Any}()
            Octopus._pic_build_node_grids!(ccache, solver, Float64, cpu_source, 0.0,
                cpu_field, [1:nf, 1:nf], [-1.0e-3, 0.0, 1.0e-3])
            cws = Octopus._pic_cpu_workspace(Float64, nx, ny)
            cpu_source.x[1] = 1.0e3
            cws.dropped[] = 0
            Octopus._pic_interaction_node!(solver, cpu_source, param, cpu_field, param,
                                           1.0e-6, cws, ccache[1], ccache[2])
            cpu_count = cws.dropped[]
            @test cpu_count > 0

            CuA = Octopus.CUDA.CuArray
            gsource = (x=CuA(sxh), px=CuA(zeros(ns)), y=CuA(syh), py=CuA(zeros(ns)),
                       z=CuA(zeros(ns)), pz=CuA(zeros(ns)))
            gfield = (x=CuA(fxh), px=CuA(zeros(nf)), y=CuA(fyh), py=CuA(zeros(nf)),
                      z=CuA(zeros(nf)), pz=CuA(zeros(nf)))
            gcache = Dict{Int,Any}()
            Octopus._cuda_pic_build_node_grids!(gcache, solver, Float64, gsource, 0.0,
                nothing, (1:1, 1:1), [-1.0e-3, 0.0, 1.0e-3], false, Any[gfield, gfield])
            gws = Octopus._cuda_pic_workspace(solver, Float64)
            fill!(gws.dropped, Int32(0))
            Octopus._cuda_pic_interaction_node!(solver, gsource, param, gfield, param,
                1.0e-6, gcache[1], gcache[2], gws.charges[1], nothing, gws.dropped)
            @test Int(Array(gws.dropped)[1]) == 0        # benign: mesh covers
            Octopus.CUDA.@allowscalar gsource.x[1] = 1.0e3
            fill!(gws.dropped, Int32(0))
            Octopus._cuda_pic_interaction_node!(solver, gsource, param, gfield, param,
                1.0e-6, gcache[1], gcache[2], gws.charges[1], nothing, gws.dropped)
            @test Int(Array(gws.dropped)[1]) == cpu_count
        end

        # F-9's twin: the same five-event fixture on identical meshes gives the
        # SAME count through `_cuda_pic_interaction_node!` -- the right-mesh and
        # phi_Z counts mirrored, not approximated.
        let f = node_fixture()
            ccache = Dict{Int,Any}()
            Octopus._pic_build_node_grids!(ccache, f.solver, Float64, f.source, 0.0, f.field_all,
                                           [1:f.half, (f.half + 1):f.nf], f.boundary)
            sL, sR = node_inject!(f, ccache[2], ccache[3])
            expected = node_expected(f, ccache[2], ccache[3], sL, sR)
            @test expected == 3
            CuA = Octopus.CUDA.CuArray
            dev(c) = (x=CuA(c.x), px=CuA(c.px), y=CuA(c.y), py=CuA(c.py), z=CuA(c.z), pz=CuA(c.pz))
            g = node_fixture()                       # undisplaced coordinates build the meshes
            gcache = Dict{Int,Any}()
            Octopus._cuda_pic_build_node_grids!(gcache, g.solver, Float64, dev(g.source), 0.0,
                nothing, (1:1, 1:1), g.boundary, true, Any[dev(g.slice1), dev(g.field)])
            # The same two escapes, placed from the device-built meshes.
            sLd, sRd = node_inject!(g, gcache[2], gcache[3])
            @test (sLd, sRd) == (sL, sR)
            @test node_expected(g, gcache[2], gcache[3], sLd, sRd) == expected
            gws = Octopus._cuda_pic_workspace(g.solver, Float64)
            fill!(gws.dropped, Int32(0))
            Octopus._cuda_pic_interaction_node!(g.solver, dev(g.source), g.psrc, dev(g.field), g.pfld,
                1.0e-6, gcache[2], gcache[3], gws.charges[1], nothing, gws.dropped)
            @test Int(Array(gws.dropped)[1]) == expected              # was 1, like the CPU twin
        end

        # End to end through the public collide!: on a config where the CPU
        # genuinely drops (node meshes built at turn start, deposits after the
        # intra-collision kicks), BOTH CUDA node routes must warn with the
        # SAME total the CPU reports; and the default :slice_pair route stays
        # silent, because there `:extrema` covers by construction and no
        # count kernel is ever launched. cpu_total > 0 is the anti-vacuity
        # check: if a solver change legitimately stops the drops, this fails
        # loudly and the arm gets recalibrated rather than pinning nothing.
        # Recalibrated in plan step 5 (owner decision 19): with the default
        # `green_cache = true` the :node meshes are cache entries, built 25 %
        # larger (`green_cache_growth`), and on this fixture they cover every
        # escapee, so the default drops nothing (cpu_total 0 on both backends);
        # the arm pins the turn-start meshes themselves, `green_cache = false`.
        let sl4 = LongitudinalSlicing(nslices=4, method=:normal_quantile,
                                      center_position=:centroid)
            mkb(backend) = begin
                set_global_rng!(seed=91, method=:philox)
                e = Beam(3000, backend, Float64; beta=(0.55, 0.056, 12.7),
                    alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
                    rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
                p = Beam(3000, backend, Float64; beta=(0.8, 0.072, 90.9),
                    alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0,
                    rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
                (e, p)
            end
            dropped_total(lg) = begin
                warns = [l for l in lg if occursin("dropped particles", string(l.message))]
                isempty(warns) ? 0 : sum(l.kwargs[:dropped] for l in warns)
            end
            runb(backend; kw...) = begin
                e, p = mkb(backend)
                s = PICPoissonSolver(; slicing=sl4, grid=(64, 64), kw...)
                lg, _ = Test.collect_test_logs() do
                    collide!(s, e, p, backend)
                end
                dropped_total(lg)
            end
            cpu_total = runb(Octopus.CPUThreadsBackend; interaction_grid=:node, green_cache=false,
                             batch_mode=:sequential, cuda_async=false)
            @test cpu_total > 0
            @test runb(Octopus.CUDABackend; interaction_grid=:node, green_cache=false,
                       batch_mode=:sequential, cuda_async=false) == cpu_total
            @test runb(Octopus.CUDABackend; interaction_grid=:node, green_cache=false) == cpu_total
            @test runb(Octopus.CUDABackend) == 0
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "Slice moments choose the solver's working precision on both backends" begin
    # 2026-08-05_b audit, U3-4 (and U3-7's return-type half). For a Float32
    # beam under the default GaussianPoissonSolver{Float64}, the CPU
    # `_slice_transverse_moments` promotes through `min_sigma::Float64` to
    # Float64 moments, while the CUDA twin followed the beam: measured
    # StrongTransverseMoments{Float32} against {Float64}, sx apart by 1.9e-8
    # relative, and the wavefront route even RETURNED a Float32 luminosity
    # where the CPU and the sequential route return Float64. The convention is
    # now decided and shared: the solver's explicit scalar type governs, on
    # both backends — the same principle as GaussianStrongBeamSpec{T}'s
    # explicit precision parameter — so `promote_type(eltype(rep.x),
    # typeof(solver.min_sigma))` sizes the CUDA moment partials, the fused
    # wavefront moment pipeline, and the luminosity accumulators, and the two
    # moment kernels convert coordinates BEFORE subtracting the anchor,
    # exactly as the CPU's `T(x[i]) - x0` does. A Float64 beam is untouched
    # (every conversion is an identity).
    #
    # What remains at Float32 end to end is NOT the moments: with identical
    # uploaded beams the kick still disagrees at ~6.4e-8 relative, dominated
    # by slice boundaries/centers computed with different reduction shapes —
    # that is the open U6-7 row, and the end-to-end Float32 parity pin
    # belongs with its fix.
    #
    # Since the owner's rule of 2026-12-07 (one numeric type through a
    # collision, plan step 7) the solver IS the beams' type at every collide:
    # the untyped `GaussianPoissonSolver()` is rebuilt in it
    # (`_resolve_solver_type`) and a typed one of another type is refused, so
    # the promote is the beams' type and Float32 beams give Float32 moments
    # and luminosity on both backends. The moment helpers below are called
    # directly with the untyped solver's Float64 `min_sigma` and still pin
    # the helpers' shared promote rule (the U3-4 parity) at that type.
    if CUDA_TESTS_ACTIVE
        mkf32() = begin
            set_global_rng!(seed=4242, method=:philox)
            Beam(20_000, Octopus.CPUThreadsBackend, Float32; beta=(0.55, 0.056, 12.7),
                alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
                rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        end
        solver = GaussianPoissonSolver(; slicing=LongitudinalSlicing(
            nslices=3, method=:normal_quantile))
        MT = promote_type(Float32, typeof(solver.min_sigma))
        @test MT === Float64
        e = mkf32()
        eg = Octopus._strong_strong_contract_beam(e, Octopus.CUDABackend)
        slc = longitudinal_slices(e.rep, solver.slicing1)
        slg = Octopus._cuda_longitudinal_slices(eg.rep, solver.slicing1)
        # Same membership is what makes the moment comparison meaningful at
        # all; boundaries/centers may still differ at Float32 ulps (U6-7).
        @test all(sort(slc.indices[k]) == sort(Array(slg.indices[k])) for k in 1:3)
        nstats = Octopus._cuda_gaussian_moment_nstats(Val(false))
        part = Octopus.CUDA.CuArray{MT}(undef, nstats, 256, 1)
        for k in 1:3
            mc = Octopus._slice_transverse_moments(
                e.rep, slc.indices[k], false, solver.min_sigma, Val(false))
            mg = Octopus._cuda_slice_transverse_moments(
                eg.rep, slg.indices[k], part, false, solver.min_sigma, Val(false))
            @test typeof(mg.moments) === typeof(mc.moments)   # was {Float32} vs {Float64}
            @test abs(mc.sx - mg.sx) / mc.sx <= 1e-12          # was 1.9e-8
            @test abs(mc.spx - mg.spx) / mc.spx <= 1e-12
            @test abs(mc.covxpx - mg.covxpx) <= 1e-11 * abs(mc.covxpx) + 1e-25
        end
        # Both CUDA routes return the beams' type, the CPU's answer, for the
        # untyped solver on Float32 beams (the owner's rule of 2026-12-07; it
        # was Float64 on both after U3-7, the wavefront route's Float32 before
        # it). This is also the observable that pins the MT buffer allocations
        # end to end.
        mkpair() = begin
            set_global_rng!(seed=4242, method=:philox)
            e2 = Beam(4000, Octopus.CPUThreadsBackend, Float32; beta=(0.55, 0.056, 12.7),
                alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
                rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            p2 = Beam(4000, Octopus.CPUThreadsBackend, Float32; beta=(0.8, 0.072, 90.9),
                alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0,
                rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
            (Octopus._strong_strong_contract_beam(e2, Octopus.CUDABackend),
             Octopus._strong_strong_contract_beam(p2, Octopus.CUDABackend))
        end
        for kw in ((batch_mode=:sequential,), NamedTuple())
            s = GaussianPoissonSolver(; slicing=LongitudinalSlicing(
                nslices=3, method=:normal_quantile), kw...)
            g1, g2 = mkpair()
            @test collide!(s, g1, g2, Octopus.CUDABackend) isa Float32
        end
        # 2026-10-18 audit F-30: under `GaussianPoissonSolver{Float32}` on Float32 beams the luminosity's type is
        # the solver's working type, Float32 (the docstring's rule, the CPU's answer and the wavefront route's),
        # where the sequential route's Float64 `TWOPI` promoted its sum to Float64 (red on f726c0c).
        for mode in (:sequential, :wavefront)
            s = GaussianPoissonSolver{Float32}(; slicing=LongitudinalSlicing(
                nslices=3, method=:normal_quantile), batch_mode=mode)
            g1, g2 = mkpair()
            @testset let batch_mode = mode
                @test collide!(s, g1, g2, Octopus.CUDABackend) isa Float32
            end
        end
    else
        @test_skip "CUDA device not available"
    end
    # The CPU twin of F-30's rule, on every lane and both batch modes, under the owner's rules of 2026-12-07 and
    # 2026-12-24: the luminosity is returned in the beams' type, by an untyped solver, by one of that type and by a
    # Float32 one on Float64 beams. A Float64 solver on Float32 beams is refused by name.
    for S in (Float32, Float64, nothing), B in (Float32, Float64), mode in (:sequential, :wavefront)
        set_global_rng!(seed=4242, method=:philox)
        b1 = Beam(2000, Octopus.CPUThreadsBackend, B; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                  emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
                  rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        b2 = Beam(2000, Octopus.CPUThreadsBackend, B; beta=(0.8, 0.072, 90.9), alpha=(0.0, 0.0, 0.0),
                  emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0,
                  rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
        skw = (slicing=LongitudinalSlicing(nslices=3, method=:normal_quantile), batch_mode=mode)
        s = S === nothing ? GaussianPoissonSolver(; skw...) : GaussianPoissonSolver{S}(; skw...)
        @testset let solver = S, beams = B, batch_mode = mode
            if (S, B) !== (Float64, Float32)
                @test collide!(s, b1, b2, Octopus.CPUThreadsBackend) isa B
            else
                err = try; collide!(s, b1, b2, Octopus.CPUThreadsBackend); nothing; catch e; e; end
                @test err isa ArgumentError &&
                      occursin("the GaussianPoissonSolver was constructed with the numeric type $(S)", err.msg)
            end
        end
    end
end
@testset "The wavefront Gaussian route applies the solver's min_sigma, not the beam's rounding of it (F-29)" begin
    # 2026-10-18 audit F-29 (U3-3): the wavefront CUDA Gaussian route handed
    # `_cuda_gaussian_build_moments_kernel!` `T(solver.min_sigma)` with `T` the
    # BEAM's element type, while the sequential route and the CPU twin pass the
    # solver's own scalar and square it at the working precision MT, so for a
    # Float32 beam under a Float64 solver the floors differed by
    # `Float64(Float32(m))^2 / m^2 - 1`: 5.1e-8 at m = 1e-5, 7.1e-8 at 3e-6,
    # 2.3e-8 at 1e-7; inert at the default 0 and for Float64 beams. The
    # luminosity is MT = Float64 on both routes and scales with 1/(sx*sy), so a
    # binding floor shows there -- measured 2026-10-22 on the unfixed tree with
    # 1e-6 rms beams: sequential against wavefront 6.0e-8 relative at m = 1e-5
    # and 6.5e-8 at 3e-6, 0 at m = 0, and 2e-16 or 0 for Float64 beams. The
    # kernel now receives `MT(solver.min_sigma)`, the number the sequential
    # route and the CPU square.
    if CUDA_TESTS_ACTIVE
        pair(T, n) = begin
            set_global_rng!(seed=4242, method=:philox)
            e = Beam(n, CPUThreadsBackend, T; beta=(1.0, 1.0, 10.0), alpha=(0.0, 0.0, 0.0),
                     emit=(1.0e-6, 1.0e-6, 1.0e-2) .^ 2 ./ (1.0, 1.0, 10.0), cutoff=5.0, rng_id=1, charge=-1.0,
                     mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            p = Beam(n, CPUThreadsBackend, T; beta=(1.0, 1.0, 10.0), alpha=(0.0, 0.0, 0.0),
                     emit=(1.0e-6, 1.0e-6, 1.0e-2) .^ 2 ./ (1.0, 1.0, 10.0), cutoff=5.0, rng_id=2, charge=1.0,
                     mc2=PMASS_EV, E0=275.0e9, npart=1.7e11)
            (Octopus._strong_strong_contract_beam(e, Octopus.CUDABackend),
             Octopus._strong_strong_contract_beam(p, Octopus.CUDABackend))
        end
        sl = LongitudinalSlicing(nslices=3, method=:normal_quantile)
        lum(T, ms, mode) = begin
            s = GaussianPoissonSolver(kbb1=1.0e-4, kbb2=1.0e-4, luminosity_scale=1.0,
                                      min_sigma=ms, slicing=sl, batch_mode=mode)
            e, p = pair(T, 4000)
            l = collide!(s, e, p, Octopus.CUDABackend)
            Octopus.CUDA.synchronize()
            l
        end
        rel(a, b) = abs(a - b) / max(abs(a), abs(b))
        # Since the owner's rule of 2026-12-07 (one numeric type through a
        # collision, plan step 7) a Float32 beam never meets a Float64 floor:
        # the untyped solver is rebuilt in Float32 (`_resolve_solver_type`), so
        # `MT(solver.min_sigma)` and the beam type's conversion are one number
        # and F-29's mismatch cannot arise; the routes' Float32 luminosities
        # (Float32, both) then agree at the Float32 class their different
        # reduction shapes leave: measured (plan step 7, unit SS, RTX 4500 Ada,
        # two repeats) 0.0 at m = 1e-5 and 7.49e-8 at 3e-6, held at 1e-6. The
        # Float64 arm keeps the binding floor's 1e-14 (two orders above the
        # measured 2e-16, six below the defect's 6e-8).
        for ms in (1.0e-5, 3.0e-6)
            seq32 = lum(Float32, ms, :sequential); wf32 = lum(Float32, ms, :wavefront)
            @test seq32 isa Float32 && wf32 isa Float32
            @testset let min_sigma = ms, rel_seq_wf_float32 = rel(seq32, wf32)
                @test rel_seq_wf_float32 <= 1.0e-6
            end
            seq64 = lum(Float64, ms, :sequential); wf64 = lum(Float64, ms, :wavefront)
            @testset let min_sigma = ms, rel_seq_wf_float64 = rel(seq64, wf64)
                @test rel_seq_wf_float64 <= 1.0e-14
            end
        end
        # Inert at the default floor: on Float64 beams, within the Float64
        # arm's 1e-14 above (measured 0.0 apart until the rounding
        # simplification batch's unit U3, 2026-12-11, gave the soft-Gaussian
        # kick one Faddeeva function with fma Horner steps on every backend:
        # the two routes' kernels then read 1.96e-16 apart, one ulp of the
        # luminosity, 1.0185809374664105e14 against ...103e14; the defect
        # this testset guards is 6e-8).
        # The Float32 arm is not run at m = 0: this fixture's kicks (kbb 1e-4
        # on 1e-6 rms beams, max |px| 30.9 in Float64) overflow Float32
        # coordinates when no floor binds, refused by name as non-finite on
        # both routes and on the CPU, for `GaussianPoissonSolver{Float32}` as
        # for the untyped solver; it was finite only while the untyped solver
        # widened Float32 beams to Float64 moments (plan step 7, unit SS).
        @testset let rel_seq_wf_float64_at_zero = rel(lum(Float64, 0.0, :sequential), lum(Float64, 0.0, :wavefront))
            @test rel_seq_wf_float64_at_zero <= 1.0e-14
        end
    else
        @test_skip "CUDA device not available"
    end
end
if _lane_gate("PIC-family luminosity returns the beams' type on every backend and precision")
@testset "PIC-family luminosity returns the beams' type on every backend and precision" begin
    # 2026-08-07 neighbour audit, N7. Nothing stable existed to key the
    # return type on: klum and kbb follow the beam's params type, so a
    # Float32 beam gave a Float32 klum, and which scalar happened to promote
    # differed by backend — the CPU returned Float64 (through its Float64
    # workspace), CUDA Float32 (beam-typed accumulators), and every
    # no-compute arm a beam-typed NaN. N7 made it Float64 everywhere; the
    # owner's rule of 2026-12-07 (one numeric type through a collision, plan
    # step 7) makes it the beams' type everywhere: the untyped solver is
    # rebuilt in the beams' type (`_resolve_solver_type`), and kicks, moments
    # and the luminosity are all in it, so Float32 beams give a Float32
    # luminosity on both backends ("a user of Float32 beams wants speed"). The
    # task records it widened to Float64 in the artifact's channel, exactly.
    # The measured Float32 cross-backend envelope (kick 1.55e-6, luminosity
    # ~1e-7 relative) is pinned here so a regression to garbage cannot hide
    # behind "Float32 is imprecise".
    mkbn(::Type{T}) where {T} = begin
        set_global_rng!(seed=4242, method=:philox)
        e = Beam(8000, Octopus.CPUThreadsBackend, T; beta=(0.55, 0.056, 12.7),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
            rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        p = Beam(8000, Octopus.CPUThreadsBackend, T; beta=(0.8, 0.072, 90.9),
            alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0,
            rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
        (e, p)
    end
    mkpic() = PICPoissonSolver(grid=(16, 16), green_cache=false,
        slicing=LongitudinalSlicing(nslices=2, method=:equal_count))
    mkgp() = GaussianPICPoissonSolver(grid=(16, 16), green_cache=false,
        slicing=LongitudinalSlicing(nslices=2, method=:equal_count))
    for T in (Float64, Float32), mk in (mkpic, mkgp)
        e1, p1 = mkbn(T)
        @test collide!(mk(), e1, p1, Octopus.CPUThreadsBackend) isa T
    end
    # The grid geometry follows the beam type (2026-08-08, solver-matrix
    # finding): promoting through the solver's Float64 fields gave
    # Float32 beams Float64 grid origins/spacings, and the per-particle
    # deposit/interp loops then paid mixed-precision promotion — measured
    # 1.5-1.6x SLOWER than Float64 on the CPU at production size,
    # recovered to parity by typing the grids from the bounds. A HOST check,
    # so it runs on CI (2026-10-18 audit F-221/U37-3: it sat inside the CUDA
    # gate, and the one lane that could catch the CPU regression never ran it).
    for T in (Float64, Float32)
        g1, g2 = Octopus._pic_interaction_grids(
            mkpic(), T(-1e-4), T(1e-4), T(-1e-5), T(1e-5),
            T(-1e-4), T(1e-4), T(-1e-5), T(1e-5))
        @test typeof(g1.x0) === T && typeof(g1.width) === T
        @test typeof(g2.x0) === T && typeof(g2.height) === T
    end
    if CUDA_TESTS_ACTIVE
        for T in (Float64, Float32), mk in (mkpic, mkgp)
            e2, p2 = mkbn(T)
            eg = Octopus._strong_strong_contract_beam(e2, Octopus.CUDABackend)
            pg = Octopus._strong_strong_contract_beam(p2, Octopus.CUDABackend)
            @test collide!(mk(), eg, pg, Octopus.CUDABackend) isa T
        end
        # The Float32 PIC cross-backend envelope, previously unpinned.
        e1, p1 = mkbn(Float32)
        e2, p2 = mkbn(Float32)
        eg = Octopus._strong_strong_contract_beam(e2, Octopus.CUDABackend)
        pg = Octopus._strong_strong_contract_beam(p2, Octopus.CUDABackend)
        s1, s2 = mkpic(), mkpic()
        lc = collide!(s1, e1, p1, Octopus.CPUThreadsBackend)
        lg = collide!(s2, eg, pg, Octopus.CUDABackend)
        Octopus.CUDA.synchronize()
        @test abs(lc - lg) <= 1.0e-5 * abs(lc)
        dpx = maximum(abs.(Array(eg.rep.px) .- e1.rep.px))
        @test dpx <= 1.0e-5 * maximum(abs.(e1.rep.px))
    else
        @test_skip "CUDA device not available"
    end
end
end # _lane_gate("PIC-family luminosity returns the beams' type on every backend and precision")
@testset "Float32 beams: CPU and CUDA PIC agree at the declared Float32 class at its two measured points, the size of CUDA's own run-to-run spread (F-27)" begin
    # 2026-10-18 audit F-27: on Float32 beams the CPU/CUDA PIC gap had no declared class. Plan step 6 (unit JF)
    # declared 2e-4 of a plane's largest value, 1e-5 norm-relative, 2e-6 in the luminosity from grid 32 and 4000 +
    # 4000 particles; its review (lead R2-2) found those exceeded at the default grid 128 (2x) and at 256 (up to 13x),
    # by CUDA against itself as much as by the CPU. Re-measured (plan step 6, unit FX2; RTX 4500 Ada; this fixture,
    # grids 32..256, 4000 and 50,000 particles, wavefront and sequential, three CUDA runs per point): the gap is
    # 0.6-1.5x CUDA's own run-to-run spread per plane and norm-relative, 0.6-4.8x in the luminosity, and the spread
    # grows as the grid refines and the particles per cell fall. So the class is declared at its measured points
    # (PICPoissonSolver's docstring, the PIC backend contract's): grid 32 with 4000 + 4000 particles, 2e-4 / 1e-5 /
    # 2e-6 (measured at most 5.2e-5 / 1.4e-6 / 3.8e-7, held on three routes); the default grid 128 with 50,000 +
    # 50,000, 2e-3 / 4e-5 / 1e-5 (measured at most 4.8e-4 / 9.0e-6 / 2.0e-6), held on two routes against three CUDA
    # runs, with the gap within four times the spread those runs show in this same run, per plane and globally
    # (measured at most 1.1x and 1.4x at this point, 1.5x anywhere; the luminosity's ratio, up to 4.8x at other
    # points, is not pinned). Float64 beams on the grid-32 fixture: 8e-14, 2.6e-15, 1.3e-15 (the contract's class).
    #
    # The spread multiple (plan step 6, review lead R2b-3): until then the default-grid point asserted
    # `spread.plane > 0 && g.plane <= 4 * spread.plane && ...`, which a DETERMINISTIC CUDA deposit (a spread of
    # zero, an improvement) failed, and which a wrong kernel with a deterministic error fails as surely as the
    # absolute bound does. The gap is now held, per plane and globally, to the larger of four times the spread
    # measured in the same run and the class declared at the nearest stated point (here the point itself), so a
    # deterministic CUDA is held to the class and never failed for its determinism. Checked on the host below.
    within_spread_or_class(g, spread, class) =
        g.plane <= max(4 * spread.plane, class.plane) && g.global_rel <= max(4 * spread.global_rel, class.global_rel)
    default_point_class = (plane=2.0e-3, global_rel=4.0e-5, lum=1.0e-5)
    @testset "the spread multiple holds a deterministic CUDA to the class (host)" begin
        zero_spread = (plane=0.0, global_rel=0.0, lum=0.0)
        @test within_spread_or_class((plane=4.8e-4, global_rel=9.0e-6, lum=2.0e-6), zero_spread, default_point_class)   # deterministic, within the class
        @test !within_spread_or_class((plane=5.0e-3, global_rel=9.0e-6, lum=2.0e-6), zero_spread, default_point_class)  # a deterministic wrong kernel
        @test within_spread_or_class((plane=4.8e-4, global_rel=9.0e-6, lum=2.0e-6),
                                     (plane=4.6e-4, global_rel=7.1e-6, lum=9.7e-7), default_point_class)              # FX2's measured row
    end
    if CUDA_TESTS_ACTIVE
        sl = LongitudinalSlicing(nslices=3, method=:normal_quantile)
        mkb(pol, id, n) = Beam(n, pol, Float32; beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
                               emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
                               rng_id=id, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        function run_once(pol, n, grid; kw...)
            solver = PICPoissonSolver(; slicing=sl, grid=grid, longitudinal_kick=true, kw...)
            set_global_rng!(seed=123, method=:philox)
            ip = StrongStrongCollision(:ip; poisson_solver=solver)
            path = tempname() * ".h5"
            b1, b2 = mkb(pol, 1, n), mkb(pol, 2, n)
            execute!(StrongStrongTask((ip,), (ip,); policy=pol, artifact=path), b1, b2; turns=2)
            lum = collect(read(TaskOutput(path), :luminosity; name="ip").value)
            rm(path; force=true)
            (c=[Float64.(Array(a)) for b in (b1, b2) for a in coordinate_arrays(b.rep)], lum=lum)
        end
        gap(a, b) = (plane=maximum(maximum(abs.(x .- y)) / maximum(abs.(x)) for (x, y) in zip(a.c, b.c)),
                     global_rel=sqrt(sum(sum(abs2, x .- y) for (x, y) in zip(a.c, b.c)) /
                                     sum(sum(abs2, x) for x in a.c)),
                     lum=maximum(abs.(a.lum .- b.lum) ./ abs.(a.lum)))
        worst(gs) = (plane=maximum(g.plane for g in gs), global_rel=maximum(g.global_rel for g in gs),
                     lum=maximum(g.lum for g in gs))
        old_seed, old_method = global_rng_seed(), global_rng_method()
        try
            # the grid-32 point: 4000 + 4000 particles, three routes
            for kw in ((batch_mode=:wavefront,), (batch_mode=:sequential,),
                       (batch_mode=:wavefront, interaction_grid=:node))
                cpu = run_once(CPUThreadsExecutionPolicy(threads=4), 4000, (32, 32); kw...)
                gpu = run_once(CUDAExecutionPolicy(), 4000, (32, 32); kw...)
                g = gap(cpu, gpu)
                @testset let point = (32, 4000), route = kw, gap = g
                    @test all(isfinite, gpu.lum) && length(gpu.lum) == 2
                    @test g.plane <= 2.0e-4 && g.global_rel <= 1.0e-5 && g.lum <= 2.0e-6
                end
            end
            # the default grid (128) with 50,000 + 50,000 particles, against three CUDA runs
            @test PICPoissonSolver().grid == (128, 128)
            for kw in ((batch_mode=:wavefront,), (batch_mode=:sequential,))
                cpu = run_once(CPUThreadsExecutionPolicy(threads=4), 50_000, (128, 128); kw...)
                gpus = [run_once(CUDAExecutionPolicy(), 50_000, (128, 128); kw...) for _ in 1:3]
                g = worst([gap(cpu, x) for x in gpus])
                spread = worst([gap(gpus[i], gpus[j]) for (i, j) in ((1, 2), (1, 3), (2, 3))])
                @testset let point = (128, 50_000), route = kw, gap = g, spread = spread
                    @test all(x -> all(isfinite, x.lum) && length(x.lum) == 2, gpus)
                    @test g.plane <= default_point_class.plane && g.global_rel <= default_point_class.global_rel &&
                          g.lum <= default_point_class.lum
                    @test within_spread_or_class(g, spread, default_point_class)
                end
            end
        finally
            set_global_rng!(seed=old_seed, method=old_method)
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "Flipping gaussian_when_luminosity moves luminosity and nothing else" begin
    # 2026-08-07 neighbour audit, N6. The Val{COMPUTE_LUMINOSITY} gate
    # compiled two specializations of the whole soft-Gaussian kick body to
    # gate only the returned density, and both were reachable for the same
    # beam by flipping gaussian_when_luminosity — the U10-3
    # second-specialization contraction mechanism, latent because nothing
    # pinned across the flip. The gate is a runtime Bool now (matching the
    # CUDA fused route's seg_complum discipline), and THIS is the pin: the
    # effectiveness contract documents the option as "meant to move
    # [luminosity] and nothing else", so coordinates must be bit-identical
    # across the flip on every route.
    mkgb(rng_id, q, m, E) = begin
        Beam(6000, Octopus.CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.7),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
            rng_id=rng_id, charge=q, mc2=m, E0=E, npart=1.0e11)
    end
    runflip(when, backend, kw) = begin
        set_global_rng!(seed=71, method=:philox)
        e = mkgb(1, -1.0, EMASS_EV, 10.0e9)
        p = mkgb(2, 1.0, PMASS_EV, 275.0e9)
        s = GaussianPoissonSolver(; slicing=LongitudinalSlicing(
                nslices=3, method=:normal_quantile),
            gaussian_when_luminosity=when, kw...)
        if backend === Octopus.CUDABackend
            e = Octopus._strong_strong_contract_beam(e, backend)
            p = Octopus._strong_strong_contract_beam(p, backend)
        end
        lum = collide!(s, e, p, backend)
        backend === Octopus.CUDABackend && Octopus.CUDA.synchronize()
        (lum, Array(e.rep.px), Array(p.rep.px), Array(e.rep.pz))
    end
    arms = CUDA_TESTS_ACTIVE ?
        ((Octopus.CPUThreadsBackend, NamedTuple()),
         (Octopus.CUDABackend, (batch_mode=:sequential,)),
         (Octopus.CUDABackend, NamedTuple())) :
        ((Octopus.CPUThreadsBackend, NamedTuple()),)
    CUDA_TESTS_ACTIVE ||
        @test_skip "CUDA device not available: the two CUDA arms of the flip did not run (2026-10-18 audit F-221/U37-2)"
    for (backend, kw) in arms
        l1, epx1, ppx1, epz1 = runflip(1, backend, kw)
        l2, epx2, ppx2, epz2 = runflip(2, backend, kw)
        @test epx1 == epx2
        @test ppx1 == ppx2
        @test epz1 == epz2
        @test l1 != l2      # anti-vacuity: the option does move luminosity
    end
end
@testset "The device lane folds spell their fma: no lane kernel leaves a multiply-add to the compiler (U37-7)" begin
    # 2026-10-18 audit U37-7: the host lane fold `_lane_z_moment` accumulates its second moment with an explicit
    # `fma(d, d, acc)`, and the device twin `_cuda_lane_z_moment_kernel!` wrote `acc += (zi - mu) * (zi - mu)`;
    # the bitwise pins of `_masked_rms` and of the slice sigma held because NVPTX contracts that into one fma, a
    # compiler choice. The kernel spells the fma now. Through the parser over the CUDA files: no `_cuda_lane_*`
    # function updates an accumulator with `+=` of an expression holding a multiply (red on f726c0c, the z-moment
    # kernel), and the z-moment kernel calls `fma`; shown failing on a synthetic kernel of the old shape.
    has_mul(ex) = ex isa Expr && ((ex.head === :call && _callee_name(ex.args[1]) === :*) || any(has_mul, ex.args))
    lane_madd(files) = ["$(x.file):$(x.line) $(x.func)" for x in _src_expr_sites(files) do ex
                            ex.head === :+= && has_mul(ex.args[2])
                        end if x.func isa Symbol && startswith(String(x.func), "_cuda_lane_")]
    cuda_files = filter(f -> occursin("cuda", basename(f)), _src_jl_files())
    @test length(cuda_files) >= 3                    # pic_cuda.jl, gaussian_pic_cuda.jl, spectral_cuda.jl
    @testset let contractible_lane_folds = lane_madd(cuda_files)
        @test isempty(lane_madd(cuda_files))
    end
    fmas = _src_expr_sites(ex -> ex.head === :call && _callee_name(ex.args[1]) === :fma, cuda_files)
    @test any(x -> x.func === :_cuda_lane_z_moment_kernel!, fmas)
    mktempdir() do dir
        file = joinpath(dir, "old_shape.jl")
        write(file, """
        function _cuda_lane_z_moment_kernel!(lane_sums, z, flags, μ, ::Val{POW}) where {POW}
            acc = zero(eltype(lane_sums))
            @inbounds zi = z[1]
            acc += POW == 2 ? (zi - μ) * (zi - μ) : zi
            return nothing
        end
        """)
        @test length(lane_madd([file])) == 1
    end
end
@testset "The spectral rms and Dirichlet box are bit-identical across backends" begin
    # 2026-08-07 neighbour audit, N5. `_masked_rms` fed the Dirichlet box
    # half-width L = max(d*smax, 1.05*emax) — the mesh every spectral kick is
    # solved on — with a serial CPU fold, a DIFFERENT pairwise CPU shape when
    # unmasked, and CUDA tree reductions: three shapes for one quantity, ulp
    # differences in L whenever the rms half dominates (the documented
    # production regime). Both backends now use the canonical U6-7 lane
    # fold; == is the property, on FIXED data: this drew from the unseeded
    # task RNG (`set_global_rng!` seeds only Octopus's counter RNG, not
    # `randn`), so the vector was a deterministic function of the SUITE
    # CONFIGURATION — dozens of gates tested one lucky draw, and the
    # 2026-08-18 run-artifact campaign's testset edits shifted the stream
    # onto a draw where the two folds genuinely differ by 1 ulp (recorded on
    # the ledger watch row; 0 of 5000 fresh draws reproduce it). A local
    # seeded rng makes the pin test the same vector everywhere, forever.
    probe_rng = Random.Xoshiro(61)
    v = randn(probe_rng, 30_000) .* 1.0e-4
    flags = collect(rand(probe_rng, 30_000) .> 0.03)
    @test Octopus._masked_rms(v, nothing) isa Float64
    if CUDA_TESTS_ACTIVE
        CuA = Octopus.CUDA.CuArray
        # Bitwise by construction since 2026-12-07 (2026-10-18 audit
        # F-221/U37-7): the host fold and the device lane kernel both spell
        # `fma(d, d, acc)` (the kernel relied on NVPTX contracting
        # `acc += (zi - mu) * (zi - mu)` until then, and this pin was a
        # one-ulp bound while it did); the lane order is the constant stride,
        # the lane sums fold serially on the host on both backends.
        @testset let host = Octopus._masked_rms(v, nothing), device = Octopus._cuda_masked_rms(CuA(v), nothing)
            @test host == device
        end
        @testset let host = Octopus._masked_rms(v, flags), device = Octopus._cuda_masked_rms(CuA(v), CuA(flags))
            @test host == device
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "The gpic direct collide! stamps real turns on CUDA" begin
    # 2026-08-07 neighbour audit, N1: the plain-PIC five-argument CUDA
    # collide! installs _ACTIVE_PIC_TIMING_CONTEXT because the per-pair
    # luminosity sink reads the SCOPED value, not the ctx argument (U1-4);
    # the gpic twin did not, so every record its routes push — records that
    # exist since U1-1 — was stamped turn = -1 while the CPU twin stamps
    # ctx.turn, collapsing any (turn, i, j)-keyed consumer onto one bucket.
    # Found by re-walking U1-1's neighbours, exactly where the "fix's
    # neighbours" lesson says to look.
    if CUDA_TESTS_ACTIVE
        set_global_rng!(seed=51, method=:philox)
        e = Beam(4000, Octopus.CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.7),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
            rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.0e11)
        p = Beam(4000, Octopus.CPUThreadsBackend, Float64; beta=(0.8, 0.072, 90.9),
            alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9), cutoff=5.0,
            rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=1.0e11)
        eg = Octopus._strong_strong_contract_beam(e, Octopus.CUDABackend)
        pg = Octopus._strong_strong_contract_beam(p, Octopus.CUDABackend)
        g = GaussianPICPoissonSolver(; grid=(16, 16), luminosity_scale=1.0,
            kbb1=1.0e-6, kbb2=1.0e-6,
            slicing=LongitudinalSlicing(nslices=2, method=:equal_count))
        sink = Any[]
        Base.ScopedValues.with(Octopus._ACTIVE_PIC_LUMINOSITY_PAIR_SINK => sink) do
            collide!(g, eg, pg, Octopus.CUDABackend, TrackingContext(turn=7))
        end
        Octopus.CUDA.synchronize()
        @test !isempty(sink)                        # the route pushes (U1-1)
        @test all(r -> r.turn == 7, sink)           # and stamps ctx.turn (N1)
    else
        @test_skip "CUDA device not available"
    end
end
@testset "The CUDA :node route keeps its Green meshes across turns on both node routes (owner decision 19)" begin
    # Owner decision 19 (plan step 5): with `green_cache` on, the :node meshes
    # come from the workspace's PERSISTENT Green cache under (i, b, dir), decided
    # at turn start by the one reuse rule (`_pic_green_entry_usable`) and built by
    # the one entry builder (`_pic_green_cache_grids`); until plan step 5 both
    # CUDA node routes built every node mesh and Green FFT afresh each collision
    # and never touched the cache, so its counters read (0, 0, 0). The beams are
    # the exact-reuse testset's (3000 particles, 3 slices, grid 32x32), rotated
    # between collisions at twice their beta so every slice's extent breathes.
    # Tolerance: the CUDA deposit's float atomics make two runs of the same tree
    # differ (pic_cuda.jl's header); measured on this fixture (RTX 4500 Ada,
    # 2026-12-06, four turns, four repetitions per route) the floor is 1.1e-15
    # relative in the coordinates and 5.3e-15 in the per-turn luminosity
    # (sequential; 1.1e-15 and 2.4e-15 indexed wavefront), and the CUDA
    # uncached route sits 1.3e-15 and 7.0e-15 from the CPU's, so `ntol` = 1e-12
    # is about 200 times the largest of them. The grown-mesh change it must
    # resolve is 6.8e-4 (coordinates) and 6.1e-3 (luminosity) on this
    # deliberately breathing fixture, 1e8 times the floor. Counts measured on
    # both routes: (hits, misses, rebuilds) = (18, 24, 54) at the default growth,
    # (0, 24, 72) at growth 0 (exact reuse never hits a breathing slice).
    if CUDA_TESTS_ACTIVE
        sl = LongitudinalSlicing(nslices=3, method=:normal_quantile, center_position=:centroid)
        mkpair() = begin
            set_global_rng!(seed=61, method=:philox)
            pol = CUDAExecutionPolicy()
            e = Beam(3000, pol, Float64; beta=(0.55, 0.056, 12.0),
                alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.0), cutoff=5.0,
                rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            p = Beam(3000, pol, Float64; beta=(0.8, 0.072, 90.0),
                alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0,
                rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
            return e, p
        end
        rotate!(b, mu, bx, by) = begin
            r = b.rep
            c, s = cos(mu), sin(mu)
            x, px, y, py = copy(r.x), copy(r.px), copy(r.y), copy(r.py)
            r.x .= c .* x .+ (bx * s) .* px; r.px .= (-s / bx) .* x .+ c .* px
            r.y .= c .* y .+ (by * s) .* py; r.py .= (-s / by) .* y .+ c .* py
        end
        flat(b) = vcat((Array(a) for a in coordinate_arrays(b))...)
        rel(a, b) = maximum(abs.(a .- b)) / maximum(abs.(b))
        # The routes the :node rule admits, from the suite's one route source
        # (the rule `_require_cuda_pic_options` states; the route testset's filter).
        runs_node(route) = route.cuda_indexed_wavefront || (route.batch_mode === :sequential && !route.cuda_async)
        node_routes = [r.options for r in Octopus._cuda_interaction_routes(PICPoissonSolver) if runs_node(r.route)]
        run(route, turns; kw...) = begin
            solver = PICPoissonSolver(; slicing=sl, grid=(32, 32), interaction_grid=:node,
                                      route..., kw...)
            e, p = mkpair()
            ws = Octopus._cuda_pic_workspace(solver, Float64)
            lums = Float64[]
            for _ in 1:turns
                push!(lums, Octopus._cuda_pic_collide!(solver, e, p, ws))
                rotate!(e, 0.7, 2 * 0.55, 2 * 0.056)
                rotate!(p, 0.9, 2 * 0.8, 2 * 0.072)
            end
            c = ws.mesh_green_cache
            return (lum=lums, e=flat(e), p=flat(p), counts=(c.hits, c.misses, c.rebuilds),
                    keys=Set(keys(c.entries)))
        end
        turns = 4
        ntol = 1.0e-12
        @test length(node_routes) == 2      # sequential non-async, fully indexed wavefront
        histories = Dict{Any,Any}()
        for route in node_routes
            off = run(route, turns; green_cache=false)
            exact = run(route, turns; green_cache=true, green_cache_growth=0.0)
            grown = run(route, turns; green_cache=true)
            histories[route] = grown.counts
            # one lookup per node mesh per collision: 3 source slices x 4 nodes x 2 directions
            lookups = turns * 3 * 4 * 2
            @testset let route = route, off_counts = off.counts, exact_counts = exact.counts,
                         grown_counts = grown.counts
                @test off.counts == (0, 0, 0) && isempty(off.keys)   # green_cache = false: no persistent state
                @test sum(exact.counts) == sum(grown.counts) == lookups
                # the key set is fixed by the slicing: (i, b, dir), bounded
                @test grown.keys == exact.keys ==
                      Set((i, b, dir) for i in 1:3, b in 1:4, dir in 1:2)
                @test grown.counts[2] == 3 * 4 * 2                     # one miss per key, the first turn
                @test grown.counts[1] > 0                               # reuse across turns (was 0: never written)
                # growth 0 is exact reuse: the uncached result within the floor
                @test rel(exact.e, off.e) <= ntol && rel(exact.p, off.p) <= ntol
                @test maximum(abs.(exact.lum .- off.lum) ./ abs.(off.lum)) <= ntol
                # sensitivity: the default growth solves on grown meshes and moves the result
                @test rel(grown.e, off.e) > 1.0e3 * ntol
            end
        end
        # Both routes take the same decision on the same turn-start boxes.
        @test length(unique(values(histories))) == 1
    else
        @test_skip "CUDA device not available: the CUDA :node Green cache is not checked"
    end
end
@testset "CPU and CUDA :node runs record the same Green-cache history and agree within the CUDA floor (owner decision 19)" begin
    # Owner decision 19, point 5: both backends decide on the same turn-start
    # boxes through the same host functions (`_pic_green_entry_usable`,
    # `_pic_green_cache_grids`), so a CPU and a CUDA run of the same beams record
    # the same (hits, misses, rebuilds) and agree within the CUDA run-to-run
    # floor, on both CUDA node routes, at the default growth and at growth 0
    # (exact reuse), across four turns. The CPU half is unit N1's (plan step 5);
    # the fixture and `ntol` are the CUDA testset's above.
    if CUDA_TESTS_ACTIVE
        sl = LongitudinalSlicing(nslices=3, method=:normal_quantile, center_position=:centroid)
        mkpair(pol) = begin
            set_global_rng!(seed=61, method=:philox)
            e = Beam(3000, pol, Float64; beta=(0.55, 0.056, 12.0),
                alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.0), cutoff=5.0,
                rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            p = Beam(3000, pol, Float64; beta=(0.8, 0.072, 90.0),
                alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0,
                rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
            return e, p
        end
        rotate!(b, mu, bx, by) = begin
            r = b.rep
            c, s = cos(mu), sin(mu)
            x, px, y, py = copy(r.x), copy(r.px), copy(r.y), copy(r.py)
            r.x .= c .* x .+ (bx * s) .* px; r.px .= (-s / bx) .* x .+ c .* px
            r.y .= c .* y .+ (by * s) .* py; r.py .= (-s / by) .* y .+ c .* py
        end
        flat(b) = vcat((Array(a) for a in coordinate_arrays(b))...)
        rel(a, b) = maximum(abs.(a .- b)) / maximum(abs.(b))
        # The routes the :node rule admits, from the suite's one route source
        # (the rule `_require_cuda_pic_options` states; the route testset's filter).
        runs_node(route) = route.cuda_indexed_wavefront || (route.batch_mode === :sequential && !route.cuda_async)
        node_routes = [r.options for r in Octopus._cuda_interaction_routes(PICPoissonSolver) if runs_node(r.route)]
        run(device, turns; route=(;), kw...) = begin
            solver = PICPoissonSolver(; slicing=sl, grid=(32, 32), interaction_grid=:node,
                                      (device === :cuda ? route : (;))..., kw...)
            if device === :cuda
                e, p = mkpair(CUDAExecutionPolicy())
                ws = Octopus._cuda_pic_workspace(solver, Float64)
                cache = ws.mesh_green_cache
                step = () -> Octopus._cuda_pic_collide!(solver, e, p, ws)
            else
                e, p = mkpair(CPUThreadsExecutionPolicy(threads=1))
                ws = Octopus._pic_cpu_workspace(Float64, 32, 32)
                cache = Octopus._pic_green_cache(solver, Float64)
                step = () -> Octopus._pic_collide!(solver, e, p, nothing, ws, cache)
            end
            lums = Float64[]
            for _ in 1:turns
                push!(lums, step())
                rotate!(e, 0.7, 2 * 0.55, 2 * 0.056)
                rotate!(p, 0.9, 2 * 0.8, 2 * 0.072)
            end
            counts = cache === nothing ? nothing : (cache.hits, cache.misses, cache.rebuilds)
            return (lum=lums, e=flat(e), p=flat(p), counts=counts)
        end
        turns = 4
        ntol = 1.0e-12
        cpu_off = run(:cpu, turns; green_cache=false)
        for growth in (0.25, 0.0)
            cpu = run(:cpu, turns; green_cache=true, green_cache_growth=growth)
            @test length(node_routes) == 2
            for route in node_routes
                gpu = run(:cuda, turns; route=route, green_cache=true, green_cache_growth=growth)
                @testset let growth = growth, route = route, cpu_counts = cpu.counts, gpu_counts = gpu.counts
                    @test cpu.counts == gpu.counts && cpu.counts[1] + cpu.counts[2] + cpu.counts[3] > 0
                    @test rel(gpu.e, cpu.e) <= ntol && rel(gpu.p, cpu.p) <= ntol
                    @test maximum(abs.(gpu.lum .- cpu.lum) ./ abs.(cpu.lum)) <= ntol
                    # growth 0 is exact reuse on both backends: the CPU uncached result
                    iszero(growth) && @test rel(gpu.e, cpu_off.e) <= ntol && rel(gpu.p, cpu_off.p) <= ntol
                end
            end
        end
    else
        @test_skip "CUDA device not available: the CPU/CUDA :node Green-cache parity is not checked"
    end
end
@testset "Slice geometry is bit-identical across backends" begin
    # 2026-08-05_b audit, U6-7. Slice MEMBERSHIP already agreed everywhere,
    # but boundaries and centers did not: `:normal_quantile`/`:specified`
    # boundaries differed by up to 1363 ulps and `:equal_count` centers by up
    # to 48,247 ulps, because the CPU folded its z mean/sigma serially and its
    # centroids pairwise while CUDA used device broadcast reductions and a
    # host view sum — different summation orders over the same data, upstream
    # of every kick, and at Float32 a ~1e-7 relative divergence that dominated
    # CPU/CUDA kick disagreement (measured 6.4e-8 on identical beams, U3-4).
    #
    # Every ORDER-DEPENDENT slicing statistic now takes one canonical shape on
    # both backends (`_SLICE_FOLD_LANES` in slicing.jl): 4096 fixed lanes,
    # lane t folding elements t, t+4096, … in order, lanes folded serially —
    # coalesced for the CUDA kernels, one cache-resident accumulator pass for
    # the CPU, and measured FASTER on CUDA than the broadcast reductions it
    # replaced (5.71 -> 4.36 ms at 2.56M/15 slices: the n-sized ifelse
    # temporaries are gone). min/max/count are order-independent and exact
    # under any shape, so each backend keeps its native reduction for those.
    #
    # The equalities below are ==, not isapprox: bit-identity is the property.

    # The lane fold degenerates to the plain left-to-right serial sum for
    # n <= 4096, so small CPU cases keep their pre-change values exactly.
    let z = collect(range(-0.7, 1.3; length=1000)) .^ 3
        @test Octopus._lane_z_moment(z, nothing, 0.0, Val(1)) == foldl(+, z)
        idx = collect(1:2:999)
        @test Octopus._lane_indexed_sum(z, idx) == foldl(+, z[idx])
    end

    if CUDA_TESTS_ACTIVE
        CuA = Octopus.CUDA.CuArray
        # Unit level, including the masked (dead-particle) path: the stats
        # 2026-10-18 audit F-21 (U8-5): the CUDA dispatch was the third hand
        # copy of the accepted slicing methods; it reads the one table now, so
        # every alias slices on the device exactly as its canonical method.
        let zc = collect(range(-0.7, 1.3; length=600)) .^ 3
            grep = Phase6DRep((CuA(a) for a in (zeros(600), zeros(600), zeros(600), zeros(600), zc, zeros(600)))...)
            for (canonical, aliases) in pairs(Octopus._LONGITUDINAL_SLICING_METHODS)
                positions = canonical === :specified ? [-0.6, 0.0, 0.6] : Float64[]
                ref = Octopus._cuda_longitudinal_slices(grep, LongitudinalSlicing(nslices=4, method=canonical, positions=positions))
                for alias in aliases
                    dev = Octopus._cuda_longitudinal_slices(grep, LongitudinalSlicing(nslices=4, method=alias, positions=positions))
                    @test dev.boundary == ref.boundary && dev.center == ref.center &&
                          dev.weight == ref.weight && dev.live == ref.live && dev.total == ref.total
                    @test all(Array(dev.indices[k]) == Array(ref.indices[k]) for k in 1:4)
                end
            end
        end
        # NamedTuples must agree field for field, bitwise.
        let n = 30_000
            set_global_rng!(seed=29, method=:philox)
            # Local Xoshiro, NOT the task RNG: `set_global_rng!` seeds only the
            # Octopus counter RNG, so a bare `randn(n)` here drew from the
            # per-run Test RNG -- 1-ulp roulette against the bit-identity pin
            # below, the exact defect class the spectral-rms flake closed with
            # a local Xoshiro(61). Fired 2026-08-19 (sigma off by 1 ulp,
            # outermost Xoshiro(0x805ec498f9fbe4ef, ...); wobble tally row,
            # observation 10). This pinned draw is verified bitwise equal on
            # both backends, both arms, under --check-bounds.
            test_rng = Random.Xoshiro(29)
            z = randn(test_rng, n) .* 7.0e-3
            flags = collect(rand(test_rng, n) .> 0.05)   # Vector{Bool}: _flag_live's type
            for (fh, fd) in ((nothing, nothing), (flags, CuA(flags)))
                sc = Octopus._live_z_stats(z, fh)
                sg = Octopus._cuda_live_z_stats(CuA(z), fd)
                # Discriminator trap (wobble row, observation 11): the pinned
                # vector's sigma still moved 1 ulp IN-SUITE on the masked arm
                # while bit-stable standalone, with the kernel launch-shape-
                # invariant by construction and the mean passing bitwise. On a
                # mismatch, recompute on device in-process before the evidence
                # is gone: a hardware transient (this GPU runs ECC-off) cannot
                # repeat; ambient process state must.
                if sc.sigma != sg.sigma
                    sg2 = Octopus._cuda_live_z_stats(CuA(z), fd)
                    @info "live_z_stats sigma discriminator" masked = (fh !== nothing) sc_sigma = repr(sc.sigma) sg_sigma = repr(sg.sigma) recompute_matches_cpu = (sg2.sigma == sc.sigma) recompute_matches_first_gpu = (sg2.sigma == sg.sigma)
                end
                @test sc.n_live == sg.n_live
                @test sc.zmin == sg.zmin && sc.zmax == sg.zmax
                @test sc.mean == sg.mean
                # BITWISE again, since 2026-09-07. This was relaxed to a 1-ulp
                # bound by owner decision on 2026-08-19 (wobble-row
                # observations 10-12) because the mechanism was unknown; it is
                # known now and fixed, so the weaker pin has no reason to
                # stand.
                #
                # The mechanism: the CUDA kernel writes
                # `acc += (zi - μ) * (zi - μ)` and the NVPTX backend contracts
                # that into ONE `fma.rn.f64` (measured in the kernel's PTX --
                # one fma, zero mul, zero add), while Julia's host codegen does
                # not contract, so the CPU rounded twice where the device
                # rounded once. Emulating the fold on the host with `fma`
                # reproduces the device value exactly and with `*` then `+`
                # reproduces the old host value exactly, which is what named
                # it. `_lane_z_moment`'s Val(2) branch now accumulates with
                # `fma`, so both backends round once and agree.
                #
                # It also explains why the three asserts above never moved:
                # count, extrema and the MEAN have no multiply to contract.
                # Record: docs/history/cuda_lastbit_fma_2026_09_07.md.
                #
                # Bitwise by construction since 2026-12-07 (2026-10-18 audit
                # F-221/U37-7): the device lane kernel spells the same `fma`
                # as the host fold, where it relied on the NVPTX contraction
                # of `(zi - mu) * (zi - mu)` before (and this pin was a
                # one-ulp bound while it did).
                @test sc.sigma == sg.sigma
            end
        end
        # Whole-structure equality for every method, Float64 and Float32, on
        # identical uploaded beams: boundaries, centers, weights bitwise.
        for T in (Float64, Float32)
            set_global_rng!(seed=4242, method=:philox)
            e = Beam(50_000, Octopus.CPUThreadsBackend, T; beta=(0.55, 0.056, 12.7),
                alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
                rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
            eg = Octopus._strong_strong_contract_beam(e, Octopus.CUDABackend)
            for method in (:normal_quantile, :equal_area, :equal_width,
                           :equal_count, :specified)
                sl = method == :specified ?
                    LongitudinalSlicing(nslices=4, method=method,
                                        positions=[-0.8, 0.0, 0.9]) :
                    LongitudinalSlicing(nslices=5, method=method)
                slc = longitudinal_slices(e.rep, sl)
                slg = Octopus._cuda_longitudinal_slices(eg.rep, sl)
                @test slc.boundary == slg.boundary
                @test slc.center == slg.center
                @test slc.weight == slg.weight
                @test all(sort(slc.indices[k]) == sort(Array(slg.indices[k]))
                          for k in eachindex(slc.indices))
            end
        end
        # End to end: with Float64 moments (U3-4, until the owner's rule of
        # 2026-12-07) a Float32 collision produced bit-identical kicked
        # coordinates on both backends, the Float64 moment differences
        # vanishing in the Float32 rounding. Under the rule the moments are
        # Float32 too and the per-backend moment folds reach the kick at the
        # Float32 class, stated below with its measurement.
        mk32(rng_id, charge, mc2, E0, betas, sigmas, npart) = begin
            Beam(20_000, Octopus.CPUThreadsBackend, Float32; beta=betas,
                alpha=(0.0, 0.0, 0.0), emit=sigmas .^ 2 ./ betas, cutoff=5.0, rng_id=rng_id,
                charge=charge, mc2=mc2, E0=E0, npart=npart)
        end
        basepair() = begin
            set_global_rng!(seed=4242, method=:philox)
            (mk32(1, -1.0, EMASS_EV, 10.0e9, (0.55, 0.056, 12.7),
                  (106.0e-6, 9.5e-6, 7.0e-3), 1.7e11),
             mk32(2, 1.0, PMASS_EV, 275.0e9, (0.8, 0.072, 90.9),
                  (95.0e-6, 8.5e-6, 6.0e-2), 0.7e11))
        end
        for kw in ((batch_mode=:sequential,), NamedTuple())
            s = GaussianPoissonSolver(; slicing=LongitudinalSlicing(
                nslices=3, method=:normal_quantile), kw...)
            e1, p1 = basepair()
            e2, p2 = basepair()
            eg = Octopus._strong_strong_contract_beam(e2, Octopus.CUDABackend)
            pg = Octopus._strong_strong_contract_beam(p2, Octopus.CUDABackend)
            lc = collide!(s, e1, p1, Octopus.CPUThreadsBackend)
            lg = collide!(s, eg, pg, Octopus.CUDABackend)
            Octopus.CUDA.synchronize()
            # Until the owner's rule of 2026-12-07 the untyped solver was a
            # Float64 one and these Float32 beams collided with Float64
            # moments: the two pipelines differed at 7e-10 (the sequential
            # route's luminosity) and 2e-13 (the moments), which Float32
            # rounding absorbed -- every coordinate within one Float32 ulp,
            # at most eight off at all (2026-10-18 audit F-221/U37-8). Under
            # the rule (one numeric type through a collision, plan step 7) the
            # untyped solver runs in Float32, moments included, so the two
            # backends' different reduction shapes now reach the kick at the
            # Float32 class. Measured (unit SS, RTX 4500 Ada, two repeats,
            # identical): 36277 of 60000 coordinates differ, at most 1.93e-7 of
            # each plane's largest magnitude (the per-value ulp count is no
            # measure here: 489892 ulps on a value near zero), the luminosity
            # 7.36e-8 (sequential) and 1.47e-7 (wavefront) relative; held at
            # 1e-6 for both (5x and 6.8x). The slice geometry above stays
            # bit for bit.
            worst = 0.0
            for (dev, host) in ((eg.rep.px, e1.rep.px), (eg.rep.py, e1.rep.py), (pg.rep.px, p1.rep.px))
                d = Array(dev)
                worst = max(worst, maximum(abs.(Float64.(d) .- Float64.(host))) / maximum(abs.(Float64.(host))))
            end
            lum_rel = abs(Float64(lc) - Float64(lg)) / abs(Float64(lc))
            @testset let route = kw, plane_relative = worst, luminosity_relative = lum_rel
                @test lc isa Float32 && lg isa Float32
                @test worst <= 1.0e-6 && lum_rel <= 1.0e-6
            end
        end
    else
        @test_skip "CUDA device not available"
    end
end
# The Green cache's breathing fixture (plan step 5, owner decision 19): EIC-like
# beams, three slices, a 32x32 mesh, and between collisions a rotation at TWICE
# the beams' beta, so every slice's extent breathes turn to turn. `run` collides
# through one persistent cache object and returns the luminosities, both beams'
# coordinates and the cache.
_gc_fixture_pair() = begin
    set_global_rng!(seed=61, method=:philox)
    e = Beam(3000, CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.0),
        alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.0), cutoff=5.0,
        rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
    p = Beam(3000, CPUThreadsBackend, Float64; beta=(0.8, 0.072, 90.0),
        alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0,
        rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
    return e, p
end
_gc_fixture_rotate!(b, mu, bx, by) = begin
    r = b.rep
    c, s = cos(mu), sin(mu)
    for i in eachindex(r.x)
        x, px, y, py = r.x[i], r.px[i], r.y[i], r.py[i]
        r.x[i] = c * x + bx * s * px; r.px[i] = -s / bx * x + c * px
        r.y[i] = c * y + by * s * py; r.py[i] = -s / by * y + c * py
    end
end
const _GC_FIXTURE_SLICING = LongitudinalSlicing(nslices=3, method=:normal_quantile, center_position=:centroid)
_gc_fixture_run(turns; breathe=true, kw...) = begin
    solver = PICPoissonSolver(; slicing=_GC_FIXTURE_SLICING, grid=(32, 32), kw...)
    e, p = _gc_fixture_pair()
    ws = Octopus._pic_cpu_workspace(Float64, 32, 32)
    gc = Octopus._pic_green_cache(solver, Float64)
    lums = Float64[]
    for _ in 1:turns
        push!(lums, Octopus._pic_collide!(solver, e, p, nothing, ws, gc))
        breathe || continue
        _gc_fixture_rotate!(e, 0.7, 2 * 0.55, 2 * 0.056)
        _gc_fixture_rotate!(p, 0.9, 2 * 0.8, 2 * 0.072)
    end
    return lums, vcat(coordinate_arrays(e)...), vcat(coordinate_arrays(p)...), gc
end
@testset "green_cache_growth = 0 is exact reuse: the uncached result bit for bit across turns (owner decision 19)" begin
    # Owner decision 19 (2026-12-05): "growth 0 is documented as exact reuse".
    # Until plan step 5 a growth-0 entry was reused for any later request it
    # covered, so a turn whose slice narrowed took a hit on the previous turn's
    # wider mesh: not the uncached result. Exact reuse (an entry serves only its
    # own mesh, `_pic_green_entry_usable`) makes the cache pure memoization at
    # growth 0. Between collisions a rotation at TWICE the beams' beta makes
    # every slice's extent breathe turn to turn, so a cover rule would hit and
    # the exact rule must not, unless a mesh repeats exactly (grid_quantize).
    sl = _GC_FIXTURE_SLICING
    run(turns; kw...) = _gc_fixture_run(turns; kw...)
    turns = 6
    # `:node` since plan step 5 (owner decision 19): its meshes come from the
    # same persistent cache, keyed (source slice, node, direction) and decided
    # at collide start; until then it never touched the cache, so its counters
    # stayed zero and the sensitivity arm below could not move it.
    for ig in (:slice_pair, :source_slice, :node)
        l0, e0, p0, none = run(turns; interaction_grid=ig, green_cache=false)
        lz, ez, pz, gz = run(turns; interaction_grid=ig, green_cache=true, green_cache_growth=0.0)
        lg, eg, pg, gg = run(turns; interaction_grid=ig, green_cache=true)
        @testset let interaction_grid = ig, exact = (gz.hits, gz.misses, gz.rebuilds),
                     grown = (gg.hits, gg.misses, gg.rebuilds)
            @test none === nothing
            @test lz == l0 && ez == e0 && pz == p0    # exact reuse: the uncached result, bit for bit
            @test gz.hits + gz.misses + gz.rebuilds == gg.hits + gg.misses + gg.rebuilds > 0
            # Sensitivity: the default growth reuses grown meshes and moves the result.
            @test gg.hits > 0 && eg != e0
        end
    end
    # Exact reuse reuses where meshes repeat: grid_quantize snaps them onto a
    # ladder, and without the rotation the slices barely move between collisions.
    # On every interaction grid, so the bit-for-bit claim is made over real
    # exact-reuse HITS on each (plan step 5's review, lead R1-1: the breathing
    # arms record none on :slice_pair and :node).
    for ig in (:slice_pair, :source_slice, :node)
        l0, e0, p0, _ = run(turns; breathe=false, interaction_grid=ig, green_cache=false, grid_quantize=0.25)
        lz, ez, pz, gz = run(turns; breathe=false, interaction_grid=ig, green_cache=true,
                             green_cache_growth=0.0, grid_quantize=0.25)
        @testset let interaction_grid = ig, quantized = (gz.hits, gz.misses, gz.rebuilds)
            @test lz == l0 && ez == e0 && pz == p0
            @test gz.hits > 0
        end
    end
    # The ratio is not read at growth 0, and the report says so.
    rep(s) = Dict(r.name => r.status for r in configuration_report(s))
    @test rep(PICPoissonSolver(; slicing=sl, green_cache_growth=0.0, green_cache_min_ratio=0.9))[:green_cache_min_ratio] !== :resolved
    @test rep(PICPoissonSolver(; slicing=sl, green_cache_min_ratio=0.9))[:green_cache_min_ratio] === :resolved
    @test rep(PICPoissonSolver(; slicing=sl, green_cache=false, green_cache_growth=0.6))[:green_cache_growth] !== :resolved
end
@testset "The :node meshes come from the cross-turn Green cache: node keys, bounded by the slicing, fixed after the first turn (owner decision 19)" begin
    # Plan step 5: under `interaction_grid = :node` the node meshes and their
    # Green FFTs were rebuilt at every collision's start into a per-collide
    # Dict, and the persistent cache the collide receives was never touched.
    # Now node `b` of source slice `i`, direction `dir`, is the cache entry
    # `(i, b, dir)`, decided at collide start through the one reuse rule. The
    # key set is fixed by the slicing -- `nslices1 * (nslices2 + 1) +
    # nslices2 * (nslices1 + 1)` in all -- so the cache cannot grow with the turn count
    # (docs/experiences.md, "A cache keyed by a quantity that changes every
    # turn is a leak with a long fuse").
    mkpair() = begin
        set_global_rng!(seed=67, method=:philox)
        e = Beam(3000, CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.0),
            alpha=(0.0, 0.0, 0.0), emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.0), cutoff=5.0,
            rng_id=1, charge=-1.0, mc2=EMASS_EV, E0=10.0e9, npart=1.7e11)
        p = Beam(3000, CPUThreadsBackend, Float64; beta=(0.8, 0.072, 90.0),
            alpha=(0.0, 0.0, 0.0), emit=(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.0), cutoff=5.0,
            rng_id=2, charge=1.0, mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)
        return e, p
    end
    # A matched linear one-turn map (the beams' own beta): the envelope is
    # kept and every particle moves, so every box changes a little per turn.
    rotate!(b, mu, bx, by) = begin
        r = b.rep
        c, s = cos(mu), sin(mu)
        for i in eachindex(r.x)
            x, px, y, py = r.x[i], r.px[i], r.y[i], r.py[i]
            r.x[i] = c * x + bx * s * px; r.px[i] = -s / bx * x + c * px
            r.y[i] = c * y + by * s * py; r.py[i] = -s / by * y + c * py
        end
    end
    ns1, ns2 = 3, 4
    solver = PICPoissonSolver(; slicing1=LongitudinalSlicing(nslices=ns1, method=:normal_quantile),
                              slicing2=LongitudinalSlicing(nslices=ns2, method=:normal_quantile),
                              grid=(32, 32), interaction_grid=:node)
    @test solver.green_cache && solver.green_cache_growth > 0      # the defaults this pins
    e, p = mkpair()
    ws = Octopus._pic_cpu_workspace(Float64, 32, 32)
    gc = Octopus._pic_green_cache(solver, Float64)
    turns = 5
    keysets = Set{Tuple{Int,Int,Int}}[]
    counts = NTuple{3,Int}[]
    for _ in 1:turns
        Octopus._pic_collide!(solver, e, p, nothing, ws, gc)
        push!(keysets, Set(keys(gc.entries)))
        push!(counts, (gc.hits, gc.misses, gc.rebuilds))
        rotate!(e, 2pi * 0.228, 0.55, 0.056)
        rotate!(p, 2pi * 0.31, 0.8, 0.072)
    end
    # Every slice is populated, so every node of every source slice is held:
    # direction 1 is beam 1's ns1 slices against beam 2's ns2 + 1 nodes,
    # direction 2 the converse; nothing else (no slice-pair or source-slice key).
    want = union(Set((i, b, 1) for i in 1:ns1, b in 1:(ns2 + 1)),
                 Set((j, b, 2) for j in 1:ns2, b in 1:(ns1 + 1)))
    nkeys = ns1 * (ns2 + 1) + ns2 * (ns1 + 1)
    @testset let counts = counts, entries = length(gc.entries)
        @test length(want) == nkeys
        @test keysets[1] == want
        @test all(==(want), keysets)                                 # bounded: no key after the first turn
        @test counts[1] == (0, nkeys, 0)                              # turn 1 fills every node once
        @test all(sum(counts[t]) == t * nkeys for t in 1:turns)      # one decision per node per collide
        @test gc.hits > 0                                             # the meshes are reused across turns
    end
    # The symmetric bound the brief states, nslices * (nslices + 1) * 2.
    @test nkeys <= max(ns1, ns2) * (max(ns1, ns2) + 1) * 2
    # The task route: the runtime cache is the persistent object across turns.
    L6(dmu) = Linear6DSpec{Float64}(beta1=(0.55, 0.056, 12.0), beta2=(0.8, 0.072, 90.0), dmu=dmu)
    e, p = mkpair()
    task = StrongStrongTask((StrongStrongCollision(:ip; poisson_solver=solver), L6((0.228, 0.31, 0.01))),
                            (StrongStrongCollision(:ip; poisson_solver=solver), L6((0.228, 0.31, 0.01)));
                            policy=CPUThreadsExecutionPolicy(threads=1))
    execute!(task, e, p; turns=3)
    caches = [v for v in values(task.runtime_cache) if v isa Octopus._PICGreenCache]
    @test length(caches) == 1
    tc = only(caches)
    @testset let task_counts = (tc.hits, tc.misses, tc.rebuilds)
        @test Set(keys(tc.entries)) == want
        @test tc.hits + tc.misses + tc.rebuilds == 3 * nkeys && tc.misses == nkeys && tc.hits > 0
    end
    # Loud, by name: a cache handed to the builder without the slice and
    # direction that key it, or a cache of another element type, is refused
    # rather than silently keyed (0, b, 0) or silently left unread.
    e, p = mkpair()
    s1 = Octopus.longitudinal_slices(e.rep, solver.slicing1)
    s2 = Octopus.longitudinal_slices(p.rep, solver.slicing2)
    src = Octopus._pic_extract_slice(e.rep, s1.indices[2])
    build(cache) = Octopus._pic_build_node_grids!(Dict{Int,Any}(), solver, Float64, src, s1.center[2],
                                                  p.rep, s2.indices, s2.boundary; green_cache=cache)
    err = try; build(Octopus._pic_green_cache(solver, Float64)); nothing; catch x; x; end
    @test err isa ArgumentError && occursin("PIC node Green cache key", sprint(showerror, err))
    # since plan step 5b the named internal error both cache routes share
    # (`_pic_green_cache_of`), where this was a bare typeassert's TypeError
    err32 = try; build(Octopus._pic_green_cache(solver, Float32)); nothing; catch x; x; end
    @test err32 isa ErrorException && occursin("Float32 entries", err32.msg) &&
          occursin("Float64 mesh", err32.msg) && occursin(":node", err32.msg)
end
@testset "A :node cache hit hands the pair loop its entry's own mesh with that mesh's Green FFT" begin
    # Plan step 5's review, lead R2-1: on a machine without a GPU nothing pinned
    # the PHYSICS of a CPU node-cache hit at positive growth (the exact-reuse arm
    # at growth 0 compares identical meshes; the node-keys testset counts; the
    # MPI arm compares two copies of the same code). An injected hit that handed
    # back the REQUEST mesh with the ENTRY's Green FFT passed all three (the
    # review's probe: 24 of 96 node meshes mismatched). The pairing invariant
    # sees it: every node mesh the prebuild hands the pair loop carries the Green
    # FFT of its own mesh, across breathing turns with hits at the default growth.
    solver = PICPoissonSolver(; slicing=_GC_FIXTURE_SLICING, grid=(32, 32), interaction_grid=:node)
    e, p = _gc_fixture_pair()
    gc = Octopus._pic_green_cache(solver, Float64)
    checked = 0
    bad = 0
    for _ in 1:4
        s1 = Octopus.longitudinal_slices(e.rep, solver.slicing1)
        s2 = Octopus.longitudinal_slices(p.rep, solver.slicing2)
        nc = Dict{Tuple{Int,Int},Dict{Int,Any}}()
        Octopus._pic_prebuild_node_caches!(nc, solver, Float64, e.rep, s1, p.rep, s2, 1; green_cache=gc)
        Octopus._pic_prebuild_node_caches!(nc, solver, Float64, p.rep, s2, e.rep, s1, 2; green_cache=gc)
        for (_, d) in nc, (_, g) in d
            checked += 1
            g.green_fft == Octopus._pic_green_fft(solver, Float64, g.source_grid, g.field_grid) || (bad += 1)
        end
        _gc_fixture_rotate!(e, 0.7, 2 * 0.55, 2 * 0.056)
        _gc_fixture_rotate!(p, 0.9, 2 * 0.8, 2 * 0.072)
    end
    @testset let checked = checked, counts = (gc.hits, gc.misses, gc.rebuilds)
        @test gc.hits > 0 && checked > 0        # anti-vacuity: hits at the default growth were checked
        @test bad == 0
    end
end
@testset "The PIC Green kernels decode exactly the device kernel types" begin
    # Plan step 5's review, lead R2-6: the encode is derived from one tuple
    # (`_PIC_GREEN_TYPES`, `_pic_green_code`), but the two CUDA kernels and the
    # CPU column builder evaluate two kernels each. A fourth entry in the tuple,
    # or a launch site losing its `:lattice` early return, would be computed as
    # `:standard` silently; now an undecoded code writes a NaN table on CUDA and
    # is refused on the CPU, and this pins the set the kernels decode.
    @test filter(!=(:lattice), Octopus._PIC_GREEN_TYPES) == (:integrated, :standard)
    @test Octopus._PIC_GREEN_CODE_INTEGRATED === Octopus._pic_green_code(:integrated)
    @test Octopus._PIC_GREEN_CODE_STANDARD === Octopus._pic_green_code(:standard)
    src = read(joinpath(pkgdir(Octopus), "src", "tasks", "strongstrong", "pic_cuda.jl"), String)
    for kernel in ("_cuda_pic_green_kernel!", "_cuda_pic_green_stack_kernel!")
        i = findfirst("function $(kernel)(", src)
        body = src[last(i):something(findnext("\n        end\n", src, last(i)), lastindex(src):lastindex(src))[1]]
        @testset let kernel = kernel
            @test occursin("_PIC_GREEN_CODE_INTEGRATED", body) && occursin("_PIC_GREEN_CODE_STANDARD", body)
            @test occursin("NaN", body)
        end
    end
    green = zeros(Float64, 16, 16)
    @test_throws ArgumentError Octopus._pic_green!(green, :bogus, 0.0, 0.0, 0.0, 0.0, 1e-3, 1e-3, 8, 8)
    @test all(isfinite, Octopus._pic_green!(green, :standard, 0.0, 0.0, 0.5e-3, 0.5e-3, 1e-3, 1e-3, 8, 8))
end
@testset "green_cache_min_ratio reaches its consumer on every interaction grid" begin
    # The ratio decides whether a cached entry still serves a request it covers
    # (`_pic_green_entry_usable`): an effect on the cache's history across
    # collisions, which the effectiveness contract's one-turn probe cannot see
    # (its inactive-by-design row points here). Plan step 5's review, lead R1-5:
    # nothing varied it, though it now governs :source_slice and :node too.
    for ig in (:slice_pair, :source_slice, :node)
        _, el, _, loose = _gc_fixture_run(6; interaction_grid=ig, green_cache_min_ratio=0.5)
        _, et, _, tight = _gc_fixture_run(6; interaction_grid=ig, green_cache_min_ratio=0.95)
        @testset let interaction_grid = ig, ratio_05 = (loose.hits, loose.misses, loose.rebuilds),
                     ratio_095 = (tight.hits, tight.misses, tight.rebuilds)
            @test loose.hits > tight.hits                      # a stricter ratio reuses less ...
            @test loose.rebuilds < tight.rebuilds              # ... and rebuilds more
            @test loose.hits + loose.misses + loose.rebuilds == tight.hits + tight.misses + tight.rebuilds
            @test el != et                                      # and the result follows the meshes
        end
    end
end
@testset "Removed option spellings: every row of the one table refused by name on every route of its owner (owner decision 19)" begin
    table = Octopus._REMOVED_OPTION_SPELLINGS
    stamp = Octopus._REMOVED_WITH_GREEN_CACHE_SWITCH
    msg(f) = try; f(); "ACCEPTED"; catch err; sprint(showerror, err); end
    # Coverage, DERIVED: every solver whose schema declares `green_cache`, and
    # every contract with a `green_cache` field, owns the switch's two value
    # rows; one declaring `green_cache_growth` owns the two knob rows too. A
    # new owner of the option cannot miss the table.
    expected = Dict{Symbol,Set{Tuple{Symbol,Any}}}()
    want(names) = begin
        rows = Set{Tuple{Symbol,Any}}()
        :green_cache in names && union!(rows, [(:green_cache, :slice_pair), (:green_cache, :none)])
        :green_cache_growth in names && union!(rows, [(:slice_pair_green_growth, nothing),
                                                      (:slice_pair_green_min_ratio, nothing)])
        rows
    end
    for S in Octopus._concrete_octopus_subtypes(Octopus.AbstractPoissonSolver)
        rows = want(keys(solver_option_schema(S)))
        isempty(rows) || (expected[nameof(S)] = rows)
    end
    for C in Octopus._concrete_octopus_subtypes(Octopus.AbstractContract)   # every contract (review lead R1-8)
        rows = want(fieldnames(C))
        isempty(rows) || (expected[nameof(C)] = rows)
    end
    @test Set(keys(expected)) == Set([:PICPoissonSolver, :GaussianPICPoissonSolver,
                                      :StrongStrongPICBackendConsistencyContract,
                                      :StrongStrongPICMultiProcessConsistencyContract])
    for (owner, rows) in expected
        @testset let owner = owner
            @test Set((r.key, r.value) for r in table[owner]) == rows
            @test all(r -> r.stamp == stamp, table[owner])
        end
    end
    # Route 1, the keyword constructor (the wrapper's own name first for
    # Gaussian-PIC): a removed key whatever its value, `nothing` included, and
    # a removed value; the message names the key, the stamp and the replacement.
    ctor = Dict(:PICPoissonSolver => PICPoissonSolver, :GaussianPICPoissonSolver => GaussianPICPoissonSolver,
                :StrongStrongPICBackendConsistencyContract => StrongStrongPICBackendConsistencyContract,
                :StrongStrongPICMultiProcessConsistencyContract => StrongStrongPICMultiProcessConsistencyContract)
    for (owner, rows) in table, r in rows
        values_ = r.value === nothing ? (0.25, nothing) : (r.value,)
        for v in values_
            m = msg(() -> ctor[owner](; r.key => v))
            @testset let owner = owner, key = r.key, value = v, message = m
                @test startswith(m, "ArgumentError: $(owner): `$(r.key)")
                @test occursin(stamp, m) && occursin(r.replacement, m)
            end
        end
    end
    # The kept spellings construct, and the doors refuse other mistakes by name.
    @test PICPoissonSolver(; green_cache=false, green_cache_growth=0.0, green_cache_min_ratio=0.9).green_cache === false
    @test StrongStrongPICBackendConsistencyContract(; green_cache=false, green_cache_growth=0.6).green_cache_growth == 0.6
    @test occursin("green_cache must be true or false; got 1", msg(() -> PICPoissonSolver(; green_cache=1)))
    @test occursin("green_cache must be true or false; got 1",
                   msg(() -> StrongStrongPICMultiProcessConsistencyContract(; green_cache=1)))
    @test occursin("unknown keyword `grid_size`", msg(() -> PICPoissonSolver(; grid_size=(8, 8))))
    @test occursin("unknown keyword `bogus`", msg(() -> StrongStrongPICBackendConsistencyContract(; bogus=1)))
    @test occursin("unknown keyword `green_cache_growth`",     # this contract never had the knobs
                   msg(() -> StrongStrongPICMultiProcessConsistencyContract(; green_cache_growth=0.2)))
    # The hybrid answers an unknown keyword under its own name, listing its own
    # keywords (review lead R1-6).
    let m = msg(() -> GaussianPICPoissonSolver(; margin_sigmaa=1.0))
        @test startswith(m, "ArgumentError: GaussianPICPoissonSolver: unknown keyword `margin_sigmaa`")
        @test occursin("margin_sigma", replace(m, "margin_sigmaa" => "")) && occursin("green_cache_growth", m)
    end
    # Route 3, the MPI PIC contract's child command line (review lead R1-2): a
    # removed word by name through the table, an unknown word by name, and a
    # Bool word other than true/false refused rather than parsed as "1".
    let c = StrongStrongPICMultiProcessConsistencyContract(; ranks=(1,)),
        args = Octopus._mpi_pic_contract_args(c, 1, "/tmp/never_written.h5"),
        spec(extra...) = Octopus._mpi_pic_contract_spec(vcat(args, collect(extra)))
        @test spec().green_cache === true                       # the control: the parent's words read
        swap(word) = [startswith(a, "green_cache=") ? "green_cache=$(word)" : a for a in args]
        for (word, owner_row) in (("slice_pair", :slice_pair), ("none", :none))
            m = msg(() -> Octopus._mpi_pic_contract_spec(swap(word)))
            @testset let word = word, message = m
                @test occursin("child command line", m) && occursin(stamp, m) && occursin("`green_cache", m)
            end
        end
        @test occursin("unknown keyword `slice_pair_green_growth`", msg(() -> spec("slice_pair_green_growth=0.0")))
        @test occursin("unknown keyword `bogus`", msg(() -> spec("bogus=1")))
        @test occursin("must read true or false; got \"1\"", msg(() -> Octopus._mpi_pic_contract_spec(swap("1"))))
    end
    # A hand-written `{ symbol = "..." }` value is the same word (review lead R1-10).
    let solver = PICPoissonSolver(; grid=(16, 16)),
        machine = Machine("rm_S"; lattices=(Lattice(BeamLine("RS", DriftSpec(; name="D", numeric_type=Float64, L=1.0),
                                                                 StrongStrongCollision(:rs_ip; poisson_solver=solver))),)),
        text = machine_toml(machine)
        m = msg(() -> parse_machine(replace(text, "green_cache = true" => "green_cache = { symbol = \"none\" }")))
        @test occursin(stamp, m) && occursin("green_cache = false", m)
    end
    # Route 2, the snapshot reader, for every solver owner: the written text
    # edited to an old spelling, read back, refused at its path by name with
    # the re-export remedy -- a machine file written before the removal.
    for owner in (:PICPoissonSolver, :GaussianPICPoissonSolver)
        solver = ctor[owner](; grid=(16, 16))
        ip = StrongStrongCollision(:rm_ip; poisson_solver=solver)
        machine = Machine("rm_M"; lattices=(Lattice(BeamLine("RM", DriftSpec(; name="D", numeric_type=Float64, L=1.0), ip)),))
        text = machine_toml(machine)
        @test parse_machine(text) == machine                     # the control: the text reads
        @test occursin("green_cache = true", text) && occursin("green_cache_growth = 0.25", text)
        for r in table[owner]
            bad = r.value === nothing ?
                replace(text, "green_cache_growth = 0.25" => "green_cache_growth = 0.25, $(r.key) = 0.25") :
                replace(text, "green_cache = true" => "green_cache = \"$(r.value)\"")
            @test bad != text
            m = msg(() -> parse_machine(bad))
            @testset let owner = owner, key = r.key, value = r.value, message = m
                @test occursin("`$(r.key)", m) && occursin(stamp, m) && occursin(r.replacement, m)
                @test occursin("re-export the machine", m)
            end
        end
    end
end
@testset "One numeric type through a collision: every CPU collide! method refuses a solver wider than the beams by name, runs an untyped one in the beams' type, and collides Float64 beams through Float32 copies under a Float32 one (the owner's rules of 2026-12-07 and 2026-12-24)" begin
    # docs/HANDOFF.md section 8, answer 1.1 (plan step 7, unit SS). Until the rule, every solver collided with
    # beams of any type: PIC and Gaussian-PIC returned a Float64 luminosity whatever the beams, spectral the
    # beams' type, the soft Gaussian the promote of the beams' with its own (measured on e3eb90d: Float32 beams
    # under PICPoissonSolver{Float64}, {Float32} and untyped all accepted, 9.389661909625e11 ::Float64).
    # Now (i) a Float64 solver on Float32 beams is refused by name, (ii) an UNTYPED one is rebuilt in the beams'
    # type, (iii) kicks, moments and luminosity in that type, (v) a Float32 solver on Float64 beams collides
    # Float32 copies and the beams receive the change, exactly. The sites are every method of `collide!` taking an
    # in-repo solver on the CPU, read from the methods table and each invoked AS ITSELF (`invoke`), so a method
    # added later without the rule fails here; the families are the solver registry's.
    O = Octopus
    mkbeam(T) = begin
        s(scale, phase) = T.(Float32[Float32(scale * sin(0.7 * i + phase)) for i in 1:64])
        rep = Phase6DRep(s(1.0e-4, 0.0), s(1.0e-5, 0.3), s(1.0e-4, 0.9),
                         s(1.0e-5, 1.2), s(1.0e-2, 2.0), s(1.0e-4, 2.5))
        Beam(rep, CPUThreadsBackend; npart=64)
    end
    sl = LongitudinalSlicing(nslices=2, method=:equal_count)
    opts = Dict{Any,NamedTuple}(
        PICPoissonSolver => (kbb1=1.0e-4, kbb2=1.0e-4, grid=(16, 16), green_cache=false, slicing=sl),
        GaussianPICPoissonSolver => (kbb1=1.0e-4, kbb2=1.0e-4, grid=(16, 16), green_cache=false, slicing=sl),
        SpectralPoissonSolver => (kbb1=1.0e-4, kbb2=1.0e-4, grid=(16, 16), domain_factor=40.0, slicing=sl),
        GaussianPoissonSolver => (kbb1=1.0e-4, kbb2=1.0e-4, slicing=sl))
    build(F, T) = T === nothing ? F(; opts[F]...) : F{T}(; opts[F]...)
    # The registry's solvers, an enumeration independent of the methods table and of `opts`.
    @test Set(keys(opts)) == Set(O.build_registry().solvers)
    sites = Any[]
    for m in methods(collide!)
        params = Base.unwrap_unionall(m.sig).parameters
        length(params) in (5, 6) || continue
        S = params[2]
        (S isa Type && S <: AbstractPoissonSolver) || continue
        backend = params[5]
        backend === Type{CUDABackend} && continue
        ctxT = length(params) == 6 ? params[6] : nothing
        fams = S === AbstractPoissonSolver ? collect(keys(opts)) :
               [F for F in keys(opts) if Base.unwrap_unionall(S).name === Base.unwrap_unionall(F).name]
        @test length(fams) >= 1    # a method on a solver the registry does not list fails here
        push!(sites, (m=m, fams=fams, ctx=ctxT))
    end
    # Every family has its 4-argument CPU entry and both context forms among the sites.
    for F in keys(opts)
        arities = Set(s.ctx for s in sites if F in s.fams)
        @test nothing in arities && TrackingContext in arities
    end
    call(site, solver, b1, b2) = site.ctx === nothing ?
        invoke(collide!, Base.tuple_type_tail(site.m.sig), solver, b1, b2, CPUThreadsBackend) :
        invoke(collide!, Base.tuple_type_tail(site.m.sig), solver, b1, b2, CPUThreadsBackend,
               site.ctx === Nothing ? nothing : TrackingContext(turn=0))
    coords(b) = copy.(coordinate_arrays(b.rep))
    for site in sites, F in site.fams
        # (i) A typed solver wider than the beams is refused by name before a coordinate moves.
        for (S, B) in ((Float64, Float32),)
            b1, b2 = mkbeam(B), mkbeam(B)
            before = (coords(b1), coords(b2))
            err = try; call(site, build(F, S), b1, b2); nothing; catch e; e; end
            @test err isa ArgumentError &&
                  occursin("the $(nameof(F)) was constructed with the numeric type $(S) ($(nameof(F)){$(S)}(; ...))", err.msg) &&
                  occursin("the beams are $(B)", err.msg) &&
                  occursin("Construct the solver untyped, $(nameof(F))(; ...)", err.msg) &&
                  occursin("or as $(nameof(F)){$(B)}(; ...)", err.msg)
            @test (coords(b1), coords(b2)) == before
        end
        # (iv) A mixed Float32/Float64 beam pair, whatever the solver (untyped, typed in either type), both orders:
        # refused by name before a coordinate moves (the owner's answer 2 of 2026-12-08, plan step 8; until then
        # the pair ran in the promotion under an untyped or a Float64 solver). Every site, from the methods table.
        for S in (nothing, Float32, Float64), (B1, B2) in ((Float32, Float64), (Float64, Float32))
            b1, b2 = mkbeam(B1), mkbeam(B2)
            before = (coords(b1), coords(b2))
            err = try; call(site, build(F, S), b1, b2); nothing; catch e; e; end
            @test err isa ArgumentError &&
                  occursin("collide!: beam 1 is $(B1) and beam 2 is $(B2), and the $(O._solver_type_label(build(F, S))) would collide them", err.msg)
            @test (coords(b1), coords(b2)) == before
        end
        # (ii) + (iii) The untyped solver (the refusal's first remedy, run as written) on Float32 beams is the
        # typed Float32 solver's run (the second remedy) bit for bit, its luminosity a Float32.
        u1, u2 = mkbeam(Float32), mkbeam(Float32)
        t1, t2 = mkbeam(Float32), mkbeam(Float32)
        lu = call(site, build(F, nothing), u1, u2)
        lt = call(site, build(F, Float32), t1, t2)
        @test lu isa Float32 && lt isa Float32 && isfinite(lu) && lu === lt
        @test coords(u1) == coords(t1) && coords(u2) == coords(t2)
        @test coords(u1) != coords(mkbeam(Float32))    # anti-vacuity: the collision kicked
        # (v) A Float32 solver on Float64 beams: every beam coordinate is its old value plus the change of the
        # Float32 collision of the converted beams, bit for bit. These solvers read no pz, so theirs starts at 0.
        # `spread` gives the beams digits a Float32 does not hold.
        spread(b) = (foreach(a -> a .*= 1 + 1/3, coordinate_arrays(b.rep)); b)
        w1, w2 = spread(mkbeam(Float64)), spread(mkbeam(Float64))
        old = (coords(w1), coords(w2))
        narrow(b) = Beam(Phase6DRep((Float32.(a) for a in coordinate_arrays(b.rep))...), CPUThreadsBackend; npart=64)
        n1, n2 = narrow(w1), narrow(w2)
        @test !O._collision_reads_pz(build(F, Float32))
        foreach(b -> fill!(b.rep.pz, 0), (n1, n2))
        start = (coords(n1), coords(n2))
        lw = call(site, build(F, Float32), w1, w2)
        ln = call(site, build(F, Float32), n1, n2)
        @test lw isa Float64 && lw == ln
        for (w, o, n, st) in zip((w1, w2), old, (n1, n2), start)
            @test collect(coords(w)) == [a .+ Float64.(b .- c) for (a, b, c) in zip(o, coords(n), st)]
            @test coords(w)[2] != o[2] && any(x -> Float64(Float32(x)) != x, coords(w)[2])
        end
        # On Float64 beams the untyped solver is the Float64 one and returns a Float64 luminosity.
        @test call(site, build(F, nothing), mkbeam(Float64), mkbeam(Float64)) isa Float64
    end
    @test length(sites) >= 9
    # A given value the beams' type cannot hold is refused by name, not converted to Inf or zero.
    for F in keys(opts), (name, value, word) in ((:kbb1, 1.0e40, "beyond its range"), (:kbb1, 1.0e-50, "below its range"))
        solver = F(; merge(opts[F], NamedTuple{(name,)}((value,)))...)
        err = try; collide!(solver, mkbeam(Float32), mkbeam(Float32), CPUThreadsBackend); nothing; catch e; e; end
        @test err isa ArgumentError && occursin("the untyped $(nameof(F)) takes the beams' type Float32", err.msg) &&
              occursin("$(name) = $(value) is $(word)", err.msg) && occursin("Build the beams in Float64", err.msg)
    end
    # Where the type came from is recorded: the configuration's `numeric_type`, the report's entry. An untyped
    # solver has no type until it meets beams (plan step 7's review, lead R2-8: it read Float64 before), and
    # reads the beams' type once resolved.
    for F in keys(opts)
        @test solver_configuration(build(F, nothing)).numeric_type == (type=:unresolved, source=:derived)
        resolved = O._resolve_solver_type(build(F, nothing), mkbeam(Float32), mkbeam(Float32), "test")
        @test solver_configuration(resolved).numeric_type == (type=Float32, source=:derived)
        e = only(filter(e -> e.name === :numeric_type, collect(configuration_report(resolved))))
        @test e.requested === :derived && e.resolved === Float32 && e.status === :inherited
        resolved64 = O._resolve_solver_type(build(F, nothing), mkbeam(Float64), mkbeam(Float64), "test")
        @test solver_configuration(resolved64).numeric_type == (type=Float64, source=:derived)
        @test solver_configuration(build(F, Float32)).numeric_type == (type=Float32, source=:chosen)
        e = only(filter(e -> e.name === :numeric_type, collect(configuration_report(build(F, nothing)))))
        @test e.requested === :derived && e.resolved === nothing && e.status === :unresolved
        e = only(filter(e -> e.name === :numeric_type, collect(configuration_report(build(F, Float32)))))
        @test e.requested === Float32 && e.resolved === Float32 && e.status === :resolved
    end
end
@testset "One numeric type through a StrongStrongTask: a typed solver of another type is refused before anything moves, an untyped one runs in the beams' type and the receipts, the report and the artifact say so (the owner's rule of 2026-12-07)" begin
    # The task's route of the rule (plan step 7, unit SS): `_refuse_strong_strong_solver_types` before the guard,
    # the admission and every collective; `_preflight_solver_configurations!` hands the turn loop the solver
    # rebuilt in the beams' type. Float32 beams give a Float32 luminosity; the artifact records it widened to
    # Float64 exactly, so every recorded value is a Float32.
    mkb(T, rng_id, charge, mc2, E0) = begin
        set_global_rng!(seed=5, method=:philox)
        Beam(300, CPUThreadsExecutionPolicy(), T;
            beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
            emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
            rng_id=rng_id, charge=charge, mc2=mc2, E0=E0, npart=1.0e10)
    end
    beams(T) = (mkb(T, 1, -1.0, EMASS_EV, 10.0e9), mkb(T, 2, 1.0, PMASS_EV, 275.0e9))
    L6s(T, b, t) = Linear6DSpec{T}(; beta1=b, beta2=b, alpha1=(0.0, 0.0, 0.0),
                                   alpha2=(0.0, 0.0, 0.0), dmu=2pi .* t)
    lines(T, solver) = ((StrongStrongCollision(:ip; poisson_solver=solver), L6s(T, (0.55, 0.056, 12.7), (0.08, 0.14, -0.069))),
                        (StrongStrongCollision(:ip; poisson_solver=solver), L6s(T, (0.8, 0.072, 90.9), (0.228, 0.210, -0.01))))
    sl = LongitudinalSlicing(nslices=3, method=:equal_count)
    coords(b) = copy.(coordinate_arrays(b.rep))
    for (F, kw) in ((PICPoissonSolver, (grid=(32, 32), slicing=sl)),
                    (GaussianPoissonSolver, (slicing=sl,)))
        # (i) Refused before anything moves: no artifact file, beams untouched, no receipt.
        path = tempname() * ".h5"
        task = StrongStrongTask(lines(Float32, F{Float64}(; kw...))...; artifact=path)
        b1, b2 = beams(Float32)
        before = (coords(b1), coords(b2))
        audit = Octopus.ExecutionAudit()
        err = try; Octopus.with_execution_audit(audit) do; execute!(task, b1, b2; turns=1); end; nothing; catch e; e; end
        @test err isa ArgumentError &&
              occursin("StrongStrongTask collision ip: the $(nameof(F)) was constructed with the numeric type Float64", err.msg) &&
              occursin("the beams are Float32", err.msg)
        @test (coords(b1), coords(b2)) == before && !isfile(path) && isempty(Octopus.execution_receipts(audit))
        rerr = try; configuration_report(task, b1, b2); nothing; catch e; e; end
        @test rerr isa ArgumentError && occursin("configuration_report(task, ...) collision ip: the $(nameof(F))", rerr.msg)
        # (ii) The untyped solver, the remedy as written: Float32 kicks and luminosity, the type on record.
        path = tempname() * ".h5"
        task = StrongStrongTask(lines(Float32, F(; kw...))...; artifact=path)
        b1, b2 = beams(Float32)
        report = only(configuration_report(task, b1, b2).solvers)
        e = only(filter(e -> e.name === :numeric_type, collect(report)))
        @test e.requested === :derived && e.resolved === Float32 && e.status === :inherited
        audit = Octopus.ExecutionAudit()
        Octopus.with_execution_audit(audit) do
            execute!(task, b1, b2; turns=2)
        end
        rs = [r.values for r in Octopus.execution_receipts(audit) if r.consumer === :strong_strong_collision]
        @test length(rs) == 2 && all(r -> r.numeric_type === Float32 && r.type_source === :derived, rs)
        @test all(r -> r.kbb1 isa Float32 && r.kbb2 isa Float32, rs)
        cfg = [r.values.configuration for r in Octopus.execution_receipts(audit) if r.consumer === :solver_runtime]
        @test !isempty(cfg) && all(c -> c.numeric_type == (type=Float32, source=:derived), cfg)
        series = read(TaskOutput(path), :luminosity; name="ip")
        @test series.turn == [0, 1] && all(isfinite, series.value) && all(>(0), series.value)
        @test all(v -> Float64(Float32(v)) === v, series.value)
        # Anti-vacuity: the same task on Float64 beams records values a Float32 cannot hold.
        path64 = tempname() * ".h5"
        b1, b2 = beams(Float64)
        execute!(StrongStrongTask(lines(Float64, F(; kw...))...; artifact=path64), b1, b2; turns=2)
        s64 = read(TaskOutput(path64), :luminosity; name="ip")
        @test any(v -> Float64(Float32(v)) !== v, s64.value)
        @test isapprox(s64.value, series.value; rtol=1.0e-4)
    end
end
# Two EIC-like beams of Float64 coordinates, on either backend from one draw.
function _f32_solver_beams(backend=CPUThreadsBackend; n=400)
    set_global_rng!(seed=77, method=:philox)
    Tuple(Octopus._strong_strong_contract_beam(
              Beam(n, CPUThreadsBackend, Float64; beta=(0.55, 0.056, 12.7), rng_id=i, cutoff=5.0,
                   emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), charge=q, mc2=m, E0=E, npart=1.0e11), backend)
          for (i, q, m, E) in ((1, -1.0, EMASS_EV, 10.0e9), (2, 1.0, PMASS_EV, 275.0e9)))
end
_f32_solver_coords(b) = Array.(coordinate_arrays(b.rep))
function _f32_solver_families(T; slicing=LongitudinalSlicing(nslices=3), kw...)
    grid = (32, 32)
    (PICPoissonSolver{T}(; slicing, grid, kw...), GaussianPICPoissonSolver{T}(; slicing, grid, kw...),
     SpectralPoissonSolver{T}(; slicing, grid, domain_factor=12.0, kw...), GaussianPoissonSolver{T}(; slicing, kw...))
end

@testset "Float64 beams on a Float32 solver: the task records both types, keeps one pair of copies and agrees with the Float64 solver at the Float32 level (the owner's rule of 2026-12-24)" begin
    O = Octopus
    backends = CUDA_TESTS_ACTIVE ? (CPUThreadsBackend, CUDABackend) : (CPUThreadsBackend,)
    CUDA_TESTS_ACTIVE || @test_skip "CUDA device not available"
    ring(b, nu) = Linear6DSpec{Float64}(; beta1=b, beta2=b, dmu=2pi .* nu)
    # Every solver on the CPU. On the device a mesh and an analytic one, the others being in the CUDA collide! sweep.
    for backend in backends, k in (backend === CPUThreadsBackend ? (1:4) : (1, 4))
        policy = backend === CPUThreadsBackend ? CPUThreadsExecutionPolicy() : CUDAExecutionPolicy()
        final = map((Float64, Float32)) do T
            solver = _f32_solver_families(T)[k]
            # A second collision with a Float64 soft-Gaussian solver: the types are the solvers' own.
            other = GaussianPoissonSolver{Float64}(; slicing=LongitudinalSlicing(nslices=2))
            line(nu) = (StrongStrongCollision(:a; poisson_solver=solver), ring((0.55, 0.056, 12.7), nu),
                        StrongStrongCollision(:b; poisson_solver=other))
            art = RunArtifact(; storage=:memory)
            task = StrongStrongTask(line((0.08, 0.14, -0.069)), line((0.228, 0.21, -0.01)); policy, artifact=art)
            b1, b2 = _f32_solver_beams(backend)
            entry = only(e for e in configuration_report(task, b1, b2).solvers[1] if e.name === :numeric_type)
            @test entry.resolved === T && entry.status === :resolved
            audit = with_execution_audit(() -> with_logger(() -> execute!(task, b1, b2; turns=3), NullLogger()))
            seen = [r.values for r in execution_receipts(audit) if r.consumer === :strong_strong_collision]
            @test [r.numeric_type for r in seen] == repeat([T, Float64], 3)
            @test all(r -> r.beam_type === Float64 && r.type_source === :chosen, seen)
            backend === CUDABackend || solver isa SpectralPoissonSolver || solver isa GaussianPoissonSolver ||
                @test all(r -> r.field_workspace_type === T, seen[1:2:end])
            held = get(task.runtime_cache, (:collision_copies, Float32), nothing)
            @test (held === nothing) == (T === Float64)
            if T === Float32
                @test all(c -> eltype(c.rep.x) === Float32 && length(c.rep) == 400, held)
                with_logger(() -> execute!(task, b1, b2; turns=1), NullLogger())
                @test task.runtime_cache[(:collision_copies, Float32)] === held
            else
                with_logger(() -> execute!(task, b1, b2; turns=1), NullLogger())
            end
            lum = read(TaskOutput(art), :luminosity; name="a").value
            @test eltype(b1.rep.x) === Float64 && all(isfinite, lum) && all(>(0), lum)
            @test (T === Float32) == all(v -> Float64(Float32(v)) === v, lum)
            (_f32_solver_coords(b1), _f32_solver_coords(b2), lum)
        end
        start = map(_f32_solver_coords, _f32_solver_beams())
        # The two types differ, by far less than the four turns moved the beams.
        for w in 1:2, j in (1, 2, 3, 4, 6)
            d = maximum(abs, final[2][w][j] .- final[1][w][j])
            @testset let backend = nameof(backend), family = k, beam = w, coordinate = j, difference = d
                @test 0 < d < 2.0e-3 * maximum(abs, start[w][j])
            end
        end
        @test isapprox(final[1][3], final[2][3]; rtol=1.0e-3)
    end
end

@testset "Float64 beams on a Float32 solver: pz is a change alone where the solver does not read it, and lost particles stay as they were (the owner's rule of 2026-12-24)" begin
    O = Octopus
    collided(solver, beams, backend) = (with_logger(() -> collide!(solver, beams..., backend), NullLogger()); beams)
    for solver in _f32_solver_families(Float64)
        # The claim `_collision_reads_pz` makes, on the Float64 solver: pz changes nothing but itself.
        @test !O._collision_reads_pz(solver)
        a, b = _f32_solver_beams(), _f32_solver_beams()
        foreach(x -> fill!(x.rep.pz, 0), b)
        foreach(s -> collided(solver, s, CPUThreadsBackend), (a, b))
        @test all(map(_f32_solver_coords, a)[w][k] == map(_f32_solver_coords, b)[w][k] for w in 1:2, k in 1:5)
    end
    # The other two drifts read pz. The copy then holds it.
    sl = LongitudinalSlicing(nslices=3)
    for drift in (:exact, :chromatic)
        solver(T) = GaussianPoissonSolver{T}(; slicing=sl, virtual_drift=drift)
        @test O._collision_reads_pz(solver(Float32))
        a, b, c = _f32_solver_beams(), _f32_solver_beams(), _f32_solver_beams()
        foreach(x -> fill!(x.rep.pz, 0), c)
        collided(solver(Float32), a, CPUThreadsBackend); collided(solver(Float64), b, CPUThreadsBackend)
        collided(solver(Float64), c, CPUThreadsBackend)
        gap(p, q) = maximum(abs, p[1].rep.x .- q[1].rep.x)
        @test gap(a, b) < 0.1 * gap(c, b)
        # The documented limit: the proton's change of pz is known to a fifth, 3e-7 of the energy spread.
        @test 0 < maximum(abs, a[2].rep.pz .- b[2].rep.pz) < 3.0e-6 * maximum(abs, b[2].rep.pz)
    end
    # A proton's change of pz survives in the sum with its energy deviation. Rounded to Float32 it would not.
    a, b, start = _f32_solver_beams(), _f32_solver_beams(), _f32_solver_beams()
    collided(GaussianPoissonSolver{Float32}(; slicing=sl), a, CPUThreadsBackend)
    collided(GaussianPoissonSolver{Float64}(; slicing=sl), b, CPUThreadsBackend)
    change = b[2].rep.pz .- start[2].rep.pz
    @test maximum(abs, a[2].rep.pz .- b[2].rep.pz) < 1.0e-3 * maximum(abs, change)
    @test maximum(abs, Float64.(Float32.(b[2].rep.pz)) .- b[2].rep.pz) > 1.0e-3 * maximum(abs, change)

    backends = CUDA_TESTS_ACTIVE ? (CPUThreadsBackend, CUDABackend) : (CPUThreadsBackend,)
    families = _f32_solver_families(Float32)    # on the device a mesh solver and the analytic one
    for backend in backends, solver in (backend === CPUThreadsBackend ? families : (families[1], families[4]))
        # A particle lost in one coordinate only is left as it was, and the others collide.
        broken(k) = begin
            beams = _f32_solver_beams()
            coordinate_arrays(beams[1].rep)[k][37] = NaN
            beams[2].rep.x[5] = Inf
            map(b -> O._strong_strong_contract_beam(b, backend), beams)
        end
        for k in (1, 6)
            beams = broken(k)
            before = map(_f32_solver_coords, beams)
            allow_lost_particles() do
                collided(solver, beams, backend)
            end
            after = map(_f32_solver_coords, beams)
            for (w, i) in ((1, 37), (2, 5))
                @test all(isequal(after[w][j][i], before[w][j][i]) for j in 1:6)
                @test count(after[w][2] .!= before[w][2]) == 399
            end
        end
        # Outside that scope the refusal names the beam's own particle, also when the copy is stored by slice,
        # and the beams have not moved.
        beams = broken(2)
        before = map(_f32_solver_coords, beams)
        err = try; collided(solver, beams, backend); nothing; catch e; e; end
        @test err isa ArgumentError && occursin("beam 1", err.msg) && occursin("first at index 37", err.msg)
        @test isequal(map(_f32_solver_coords, beams), before)
        # Finite beams that leave the range of Float32 in the copy: no particle is blamed, and nothing moves.
        beams = _f32_solver_beams(backend)
        beams[1].rep.x .*= 1.0e43
        before = map(_f32_solver_coords, beams)
        err = try; collided(solver, beams, backend); nothing; catch e; e; end
        @test err isa ArgumentError && occursin("although both beams are finite", err.msg) &&
              occursin("use a Float64 solver", err.msg)
        @test map(_f32_solver_coords, beams) == before
    end
end

@testset "Float64 beams on a Float32 solver: the CPU result does not depend on the thread count, and a device copy holds each slice in one piece (the owner's rule of 2026-12-24)" begin
    O = Octopus
    ip(s) = (StrongStrongCollision(:ip; poisson_solver=s),)
    for k in 1:4
        runs = map((1, 3, 4)) do threads
            beams = _f32_solver_beams(; n=3000)
            s = _f32_solver_families(Float32)[k]
            with_logger(NullLogger()) do
                execute!(StrongStrongTask(ip(s), ip(s); policy=CPUThreadsExecutionPolicy(; threads)), beams...; turns=2)
            end
            map(_f32_solver_coords, beams)
        end
        @test runs[1] == runs[2] == runs[3]
    end
    if CUDA_TESTS_ACTIVE
        beam = first(_f32_solver_beams(CUDABackend; n=5000))
        beam.rep.x[O.CUDA.CuArray([11, 4000])] .= NaN
        host = O._strong_strong_contract_beam(beam, CPUThreadsBackend)
        for method in (:normal_quantile, :equal_count, :equal_area, :equal_width), lost in (false, true)
            slicing = LongitudinalSlicing(; nslices=7, method)
            copy = O._new_collision_copy(Float32, beam.rep)
            load() = O._load_collision_copy!(copy, beam.rep, slicing, false)
            slices = lost ? allow_lost_particles(load) : load()
            order = Int.(Array(copy.order))
            @test sort(order) == 1:5000
            # The slices the slicer finds in the beam's own order, now contiguous and one after the other.
            natural = Beam(Phase6DRep((Float32.(a) for a in coordinate_arrays(beam.rep))...), CUDABackend)
            found = (f = () -> O._cuda_longitudinal_slices(natural.rep, slicing); lost ? allow_lost_particles(f) : f())
            stop = 0
            for (mine, theirs) in zip(slices.indices, found.indices)
                @test Array(mine) == stop+1:stop+length(theirs)
                @test order[Array(mine)] == Array(theirs)
                stop += length(theirs)
            end
            @test stop == (lost ? 4998 : 5000) && slices.center == found.center && slices.weight == found.weight
            for (c, h) in zip(coordinate_arrays(copy.rep)[1:5], coordinate_arrays(host.rep)[1:5])
                @test isequal(Array(c), Float32.(h[order]))
            end
            @test all(iszero, filter(isfinite, Array(copy.rep.pz)))
        end
        # The copy's two kernels take the policy's count, up to the device's 1024 (the red gate of 2026-12-24:
        # they were launched past the cap), and the particles do not depend on it.
        slicing = LongitudinalSlicing(; nslices=7)
        moved = map((32, 1024)) do threads
            target = first(_f32_solver_beams(CUDABackend; n=5000))
            copy = O._new_collision_copy(Float32, target.rep)
            audit = ExecutionAudit()
            with_execution_audit(audit) do
                O._with_solver_execution_configuration(PICPoissonSolver{Float32}(; slicing, grid=(32, 32)),
                        O._resolve_execution_policy(CUDAExecutionPolicy(launch=CUDALaunchConfig(; threads)), target.rep)) do
                    O._load_collision_copy!(copy, target.rep, slicing, false)
                    copy.rep.px .+= 1.0f-4
                    copy.rep.pz .+= 1.0f-6
                    O._store_collision_copy!(target.rep, copy, false)
                end
            end
            asked = [r.values.threads for r in execution_receipts(audit)
                     if r.consumer === :cuda_pic_launch && r.values.family === :gather_scatter]
            @test length(asked) >= 2 && all(==(threads), asked)
            map(Array, coordinate_arrays(target.rep))
        end
        start = map(Array, coordinate_arrays(first(_f32_solver_beams(CUDABackend; n=5000)).rep))
        @test moved[1] == moved[2]
        @test moved[1][1] == start[1]
        # px was added to in Float32: each particle within one rounding step of the largest.
        @test maximum(abs, moved[1][2] .- start[2] .- Float64(1.0f-4)) <= eps(Float32(maximum(abs, start[2]) + 1e-4))
        @test moved[1][6] == start[6] .+ Float64(1.0f-6)
    else
        @test_skip "CUDA device not available"
    end
end

@testset "Same-precision CUDA collisions preserve the original particle indices" begin
    O = Octopus
    # Host storage must never enter CUDA's ordered-copy redispatch.
    host = Beam(Phase6DRep(ntuple(_ -> zeros(Float32,1_000_000),6)...),CPUThreadsBackend)
    many = GaussianPoissonSolver{Float32}(;slicing=LongitudinalSlicing(nslices=15))
    @test !O._order_native_collision(many,host,host,CUDABackend)
    @test !O._order_native_collision(many,host,host,CPUThreadsBackend)
    if CUDA_TESTS_ACTIVE
        # A permutation only. Subtracting and adding the input loses a tiny
        # output, while applying the mixed pz rule loses the input itself.
        for T in (Float32, Float64)
            beams = map(_f32_solver_beams(CUDABackend; n=131)) do beam
                O._beam_with_rep(beam,Phase6DRep(map(a -> T.(a),coordinate_arrays(beam.rep))...), CUDABackend)
            end
            sl = LongitudinalSlicing(nslices=7, method=:equal_count)
            solver = GaussianPoissonSolver{T}(;slicing=sl)
            beams[1].rep.py[O.CUDA.CuArray([13])] .= T(NaN)
            before = map(_f32_solver_coords,beams)
            cache = Dict{Any,Any}()
            allow_lost_particles() do
                O._collide_on_copies(cache,solver,beams...) do b1,b2
                    for (i,b) in enumerate((b1,b2))
                        order = Array(cache[(:collision_copies,T)][i].order)
                        @test sort(order) == 1:131 && order != 1:131
                        @test all(isequal(a,c[order]) for (a,c) in zip(_f32_solver_coords(b),before[i]))
                        slices = O._cuda_longitudinal_slices(b.rep,sl)
                        @test vcat(Array.(slices.indices)...) == 1:slices.live
                        view(b.rep.pz,1:slices.live) .= T(1e-28)
                    end
                    zero(T)
                end
            end
            for (i,b) in enumerate(beams)
                after = _f32_solver_coords(b)
                @test isequal(after[1:5],before[i][1:5])
                @test after[6] == ifelse.(isfinite.(before[i][4]), T(1e-28), before[i][6])
            end
        end
        # The task and bare collide! both take the large-beam route. The
        # original, unsorted wavefront is an independent arithmetic reference.
        policy = CUDAExecutionPolicy()
        sl = LongitudinalSlicing(; nslices=15, method=:normal_quantile)
        solver = GaussianPoissonSolver{Float32}(; slicing=sl, batch_mode=:wavefront)
        line = (StrongStrongCollision(:ip; poisson_solver=solver),)
        task = StrongStrongTask(line,line; policy)
        beams = Tuple(Beam(1_000_000,policy,Float32; beta=(0.55,0.056,12.7),
                           rng_id=i, cutoff=5.0, npart=1.0e10, charge=q, mc2=m, E0=e,
                           emit=(106e-6,9.5e-6,7e-3).^2 ./ (0.55,0.056,12.7))
                      for (i,q,m,e) in ((1,-1.0,EMASS_EV,10e9),(2,1.0,PMASS_EV,275e9)))
        reference = map(b -> O._strong_strong_contract_beam(b,CUDABackend),beams)
        shorter = GaussianPoissonSolver{Float32}(;slicing=LongitudinalSlicing(nslices=14))
        @test !O._order_native_collision(shorter,beams...,CUDABackend)
        same() = all(all(isequal.(a,b)) for (lhs,rhs) in zip(beams,reference)
                     for (a,b) in zip(coordinate_arrays(lhs.rep),coordinate_arrays(rhs.rep)))
        for turn in 1:2
            lum = O._cuda_gaussian_collide_wavefront!(solver,reference...)
            @test !same()
            if turn == 1
                audit = with_execution_audit(() -> execute!(task,beams...))
                r = only(e.values for e in execution_receipts(audit) if e.consumer === :strong_strong_collision)
                @test r.slice_ordered && r.numeric_type === r.beam_type === Float32
                @test haskey(task.runtime_cache,(:collision_copies,Float32))
            else
                @test collide!(solver,beams...,CUDABackend) === lum
            end
            @test same()
        end
    else
        @test_skip "CUDA device not available"
    end
end

@testset "Float64 beams on a Float32 solver: the kick follows a station's local energy, and an overflowing luminosity names the solver (the owner's rule of 2026-12-24)" begin
    line(s) = (ThinAcceleratingCavitySpec(5.0e8; voltage=1.0e9), StrongStrongCollision(:ip; poisson_solver=s))
    sl = LongitudinalSlicing(nslices=3)
    ref(i) = i == 1 ? ReferenceParticle(; charge=-1, mc2=EMASS_EV, E0=10.0e9) : ReferenceParticle(:proton; E0=275.0e9)
    kicks = map((Float64, Float32)) do T
        s = GaussianPoissonSolver{T}(; slicing=sl)
        beams = map(b -> Beam(b.rep, CPUThreadsBackend; reference=ref(b === nothing ? 1 : 1), npart=1.0e11), _f32_solver_beams())
        audit = with_execution_audit(() -> execute!(StrongStrongTask(line(s), line(s)), beams...))
        r = only(r.values for r in execution_receipts(audit) if r.consumer === :strong_strong_collision)
        (r.E0_1, copy(beams[1].rep.px))
    end
    @test kicks[1][1] == kicks[2][1] != 10.0e9
    @test isapprox(kicks[1][2], kicks[2][2]; rtol=1.0e-5) && kicks[1][2] != kicks[2][2]
    s = GaussianPoissonSolver{Float32}(; slicing=sl, luminosity_scale=3.0f38)
    task = StrongStrongTask((StrongStrongCollision(:ip; poisson_solver=s),), (StrongStrongCollision(:ip; poisson_solver=s),);
                            artifact=RunArtifact(; storage=:memory))
    @test_logs (:warn, r"range ends at floatmax\(Float32\).*Use a Float64 solver for a luminosity") match_mode=:any execute!(
        task, _f32_solver_beams()...)
end

@testset "A non-finite luminosity warns once per task and collision by name, tracking continues and the artifact keeps the rows (the owner's rule of 2026-12-07, the Float32 overflow)" begin
    # The owner's answer 1.1 (iv): on Float32 beams the luminosity is Float32, so a scale times an overlap beyond
    # floatmax(Float32) = 3.4e38 is Inf. A stated luminosity_scale of 3e38 (representable in Float32, so the
    # untyped solver's conversion accepts it) times this fixture's overlap overflows at every turn. The warning
    # is a host check after the reduction, at the first occurrence, once per task and collision; the run goes on.
    mkb(T, rng_id, charge, mc2, E0) = begin
        set_global_rng!(seed=5, method=:philox)
        Beam(300, CPUThreadsExecutionPolicy(), T;
            beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
            emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
            rng_id=rng_id, charge=charge, mc2=mc2, E0=E0, npart=1.0e10)
    end
    beams(T) = (mkb(T, 1, -1.0, EMASS_EV, 10.0e9), mkb(T, 2, 1.0, PMASS_EV, 275.0e9))
    L6s(T, b, t) = Linear6DSpec{T}(; beta1=b, beta2=b, alpha1=(0.0, 0.0, 0.0),
                                   alpha2=(0.0, 0.0, 0.0), dmu=2pi .* t)
    mktask(T, path) = begin
        solver = PICPoissonSolver(grid=(32, 32), luminosity_scale=3.0e38,
                                  slicing=LongitudinalSlicing(nslices=2, method=:equal_count))
        StrongStrongTask((StrongStrongCollision(:ip; poisson_solver=solver), L6s(T, (0.55, 0.056, 12.7), (0.08, 0.14, -0.069))),
                         (StrongStrongCollision(:ip; poisson_solver=solver), L6s(T, (0.8, 0.072, 90.9), (0.228, 0.210, -0.01)));
                         artifact=path)
    end
    warned(f) = begin
        logger = Test.TestLogger(min_level=Base.CoreLogging.Warn)
        Base.CoreLogging.with_logger(f, logger)
        [l for l in logger.logs if occursin("luminosity is", string(l.message))]
    end
    path = tempname() * ".h5"
    task = mktask(Float32, path)
    b1, b2 = beams(Float32)
    logs = warned(() -> execute!(task, b1, b2; turns=3))
    @test length(logs) == 1
    msg = string(only(logs).message)
    @test occursin("collision ip's luminosity is non-finite (Inf) at turn 0 (PICPoissonSolver, Float32)", msg) &&
          occursin("floatmax(Float32) = 3.4028235e38", msg) && occursin("Build the beams in Float64", msg) &&
          occursin("Tracking continues and the run artifact keeps the row", msg)
    series = read(TaskOutput(path), :luminosity; name="ip")
    @test series.turn == [0, 1, 2] && all(isinf, series.value)
    @test all(a -> all(isfinite, a), coordinate_arrays(b1.rep))     # tracking continued, coordinates finite
    # Once per task and collision: a second window of the same task is silent, a new task warns again.
    @test isempty(warned(() -> execute!(task, b1, b2; turns=1)))
    b1, b2 = beams(Float32)
    @test length(warned(() -> execute!(mktask(Float32, tempname() * ".h5"), b1, b2; turns=1))) == 1
    # Anti-vacuity: the same scale on Float64 beams is finite and silent.
    path64 = tempname() * ".h5"
    b1, b2 = beams(Float64)
    @test isempty(warned(() -> execute!(mktask(Float64, path64), b1, b2; turns=2)))
    @test all(isfinite, read(TaskOutput(path64), :luminosity; name="ip").value)
    # The CUDA task route (plan step 7's review, lead R2-5): the CUDA PIC routes scale each overlap cell before
    # summing, so a cell of zero overlap times the Inf scale reads NaN where the CPU's sum-then-scale reads Inf;
    # the warning fires once all the same (it tests `isfinite`) and its text says non-finite and names both readings.
    if CUDA_TESTS_ACTIVE
        pathg = tempname() * ".h5"
        g1, g2 = map(b -> Octopus._strong_strong_contract_beam(b, CUDABackend), beams(Float32))
        glogs = warned(() -> execute!(mktask(Float32, pathg), g1, g2; turns=3))
        @test length(glogs) == 1
        gmsg = string(only(glogs).message)
        @test occursin("collision ip's luminosity is non-finite (NaN) at turn 0 (PICPoissonSolver, Float32)", gmsg) &&
              occursin("reads NaN where a zero cell meets an Inf scale", gmsg)
        gseries = read(TaskOutput(pathg), :luminosity; name="ip")
        @test gseries.turn == [0, 1, 2] && all(isnan, gseries.value)
    else
        @test_skip "CUDA device not available: the CUDA route's non-finite luminosity is not checked"
    end
end
@testset "A mixed Float32/Float64 beam pair is refused by name whatever the solver, naming both beams' types and the remedy (the owner's answer 2 of 2026-12-08; plan step 7's lead R2-1)" begin
    # Until plan step 8 a mixed pair ran in the beams' promotion under an untyped or a typed Float64 solver (measured
    # on 7def736: all four solvers, untyped and {Float64}, both orders, ACCEPTED through `collide!`, the luminosity a
    # Float64), and only a typed Float32 solver was refused, by the R2-1 message naming both beams and "their
    # promotion". Now the pair itself is refused (`_refuse_mixed_beam_pair`) before the solver is judged.
    O = Octopus
    mkbeam(T) = begin
        s(scale, phase) = T.(Float32[Float32(scale * sin(0.7 * i + phase)) for i in 1:64])
        rep = Phase6DRep(s(1.0e-4, 0.0), s(1.0e-5, 0.3), s(1.0e-4, 0.9),
                         s(1.0e-5, 1.2), s(1.0e-2, 2.0), s(1.0e-4, 2.5))
        Beam(rep, CPUThreadsBackend; npart=64)
    end
    coords(b) = copy.(coordinate_arrays(b.rep))
    sl = LongitudinalSlicing(nslices=2, method=:equal_count)
    for F in (PICPoissonSolver, GaussianPICPoissonSolver, SpectralPoissonSolver, GaussianPoissonSolver),
        S in (nothing, Float32, Float64), (B1, B2) in ((Float32, Float64), (Float64, Float32))
        solver = S === nothing ? F(; kbb1=1.0e-4, kbb2=1.0e-4, slicing=sl) : F{S}(; kbb1=1.0e-4, kbb2=1.0e-4, slicing=sl)
        b1, b2 = mkbeam(B1), mkbeam(B2)
        before = (coords(b1), coords(b2))
        err = try; collide!(solver, b1, b2, CPUThreadsBackend); nothing; catch e; e; end
        @testset let family = nameof(F), type = S, beam1 = B1, beam2 = B2
            @test err isa ArgumentError &&
                  occursin("collide!: beam 1 is $(B1) and beam 2 is $(B2), and the $(O._solver_type_label(solver)) would collide them", err.msg) &&
                  occursin("a pair of beams of two numeric types is refused rather than run in their promotion", err.msg) &&
                  occursin("Build both beams in one type: Beam(N, backend, $(B1); ...) for both, or Beam(N, backend, $(B2); ...) for both", err.msg) &&
                  !occursin("was constructed with the numeric type", err.msg)
            @test (coords(b1), coords(b2)) == before
        end
    end
    # The remedy as written: both beams built by `Beam(N, backend, T; ...)` in one type collide, in that type.
    for T in (Float32, Float64)
        set_global_rng!(seed=3, method=:philox)
        r1 = Beam(256, CPUThreadsBackend, T; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-8, 1.0e-9, 1.0e-6), npart=1.0e11)
        r2 = Beam(256, CPUThreadsBackend, T; rng_id=2, beta=(1.0, 1.0, 1.0), emit=(1.0e-8, 1.0e-9, 1.0e-6), npart=1.0e11)
        lum = collide!(PICPoissonSolver(; kbb1=1.0e-10, kbb2=1.0e-10, grid=(16, 16), slicing=sl), r1, r2, CPUThreadsBackend)
        @test lum isa T && isfinite(lum) && lum > 0
    end
    # One-type pairs keep the typed-solver refusal's short form ("the beams are T"), which no longer names a promotion.
    err = try; collide!(PICPoissonSolver{Float64}(slicing=sl), mkbeam(Float32), mkbeam(Float32), CPUThreadsBackend); nothing
          catch e; e; end
    @test err isa ArgumentError && occursin("and the beams are Float32:", err.msg) && !occursin("promotion", err.msg)
    # The resolution itself refuses before it reads the solver's type (`_resolve_solver_type` calls
    # `_refuse_mixed_beam_pair` first; a user-defined solver, whose numeric type is `nothing`, is refused alike -- not
    # built here, since a concrete solver type defined by a test would join the solver registry the suite enumerates).
    err = try; O._resolve_solver_type(PICPoissonSolver(slicing=sl), mkbeam(Float32), mkbeam(Float64), "site"); nothing; catch e; e; end
    @test err isa ArgumentError && occursin("site: beam 1 is Float32 and beam 2 is Float64", err.msg)
end
@testset "A StrongStrongTask refuses a mixed Float32/Float64 beam pair before anything moves, on execute! and configuration_report (the owner's answer 2 of 2026-12-08)" begin
    # The task's route: `_refuse_strong_strong_solver_types` (through `_resolve_solver_type`) before the per-task
    # guard, the storage admission, the policy and every collective -- no artifact file, no receipt, beams as given --
    # and `configuration_report(task, beam1, beam2)`; whatever the collision's solver, the default included.
    O = Octopus
    mkb(T, rng_id, charge, mc2, E0) = begin
        set_global_rng!(seed=5, method=:philox)
        Beam(300, CPUThreadsExecutionPolicy(), T;
            beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
            emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
            rng_id=rng_id, charge=charge, mc2=mc2, E0=E0, npart=1.0e10)
    end
    coords(b) = copy.(coordinate_arrays(b.rep))
    sl = LongitudinalSlicing(nslices=3, method=:equal_count)
    for solver in (PICPoissonSolver(grid=(32, 32), slicing=sl), PICPoissonSolver{Float64}(grid=(32, 32), slicing=sl),
                   GaussianPoissonSolver(slicing=sl), SpectralPoissonSolver{Float32}(slicing=sl), nothing),
        (B1, B2) in ((Float32, Float64), (Float64, Float32))
        ip = solver === nothing ? StrongStrongCollision(:ip) : StrongStrongCollision(:ip; poisson_solver=solver)
        path = tempname() * ".h5"
        task = StrongStrongTask((ip,), (ip,); artifact=path)
        b1, b2 = mkb(B1, 1, -1.0, EMASS_EV, 10.0e9), mkb(B2, 2, 1.0, PMASS_EV, 275.0e9)
        before = (coords(b1), coords(b2))
        audit = O.ExecutionAudit()
        err = try; O.with_execution_audit(audit) do; execute!(task, b1, b2; turns=1); end; nothing; catch e; e; end
        label = O._solver_type_label(O._collision_solver(task, ip, ip))
        @testset let solver = label, beam1 = B1, beam2 = B2
            @test err isa ArgumentError &&
                  occursin("StrongStrongTask collision ip: beam 1 is $(B1) and beam 2 is $(B2), and the $(label) would collide them", err.msg)
            @test (coords(b1), coords(b2)) == before && !isfile(path) && isempty(O.execution_receipts(audit))
            rerr = try; configuration_report(task, b1, b2); nothing; catch e; e; end
            @test rerr isa ArgumentError &&
                  occursin("configuration_report(task, ...) collision ip: beam 1 is $(B1) and beam 2 is $(B2)", rerr.msg)
        end
    end
end
@testset "Two lines' untyped soft-Gaussian solvers differing only in a flag are refused naming the flag and both values (plan step 7's review, lead R2-13; the owner's answer 4 of 2026-12-08)" begin
    # `GaussianPoissonSolver{T,D,Coupled,Longitudinal}` carries `include_sigma_xy`, `longitudinal_kick` and the
    # virtual drift in its type, so two untyped solvers differing only there are two types whose labels read alike;
    # until the fix the refusal named "GaussianPoissonSolver (untyped, a Float64 placeholder until it meets beams)"
    # twice (measured on 7def736). Now it names every differing option with both values.
    O = Octopus
    sl = LongitudinalSlicing(nslices=2, method=:equal_count)
    refusal(s1, s2) = begin
        c1 = StrongStrongCollision(:ip; poisson_solver=s1)
        c2 = StrongStrongCollision(:ip; poisson_solver=s2)
        try; O._collision_solver(StrongStrongTask((c1,), (c2,)), c1, c2); nothing; catch e; e; end
    end
    for (kw, clause) in (((include_sigma_xy=true,), "include_sigma_xy (false in line1, true in line2)"),
                         ((longitudinal_kick=false,), "longitudinal_kick (true in line1, false in line2)"))
        err = refusal(GaussianPoissonSolver(; slicing=sl), GaussianPoissonSolver(; slicing=sl, kw...))
        @testset let option = only(keys(kw))
            @test err isa ArgumentError &&
                  occursin("different Poisson solver types in line1 and line2: GaussianPoissonSolver (untyped, a Float64 " *
                           "placeholder until it meets beams) and GaussianPoissonSolver (untyped, a Float64 placeholder " *
                           "until it meets beams), which differ in $(clause); give both lines the same solver", err.msg)
        end
    end
    # Both flags: both named, in the schema's order; a typed pair of one type alike.
    err = refusal(GaussianPoissonSolver(; slicing=sl), GaussianPoissonSolver(; slicing=sl, include_sigma_xy=true, longitudinal_kick=false))
    @test err isa ArgumentError &&
          occursin("which differ in longitudinal_kick (true in line1, false in line2), include_sigma_xy (false in line1, true in line2);", err.msg)
    err = refusal(GaussianPoissonSolver{Float32}(; slicing=sl), GaussianPoissonSolver{Float32}(; slicing=sl, include_sigma_xy=true))
    @test err isa ArgumentError && occursin("GaussianPoissonSolver{Float32} (typed) and GaussianPoissonSolver{Float32} (typed), " *
                                            "which differ in include_sigma_xy (false in line1, true in line2)", err.msg)
    # Labels that already differ (two numeric types, two families) carry no option clause: their values are not
    # compared as given. The remedy as written: the same solver in both lines pairs.
    err = refusal(GaussianPoissonSolver(; slicing=sl), GaussianPoissonSolver{Float32}(; slicing=sl, include_sigma_xy=true))
    @test err isa ArgumentError && !occursin("which differ in", err.msg) && occursin("GaussianPoissonSolver{Float32} (typed)", err.msg)
    s = GaussianPoissonSolver(; slicing=sl, include_sigma_xy=true)
    @test refusal(s, GaussianPoissonSolver(; slicing=sl, include_sigma_xy=true)) === nothing
end
@testset "After resolution, two lines' solvers that differ are refused naming the differing options and both values, never a type source, and the receipt's type_source does not depend on the line order (plan step 8's review, leads R2-3 and R2-4)" begin
    # Since plan step 8 the two lines' solvers are compared after each is resolved into the beams' type
    # (`_resolved_collision_solver`), where an untyped solver and a typed one of the beams' type are no difference.
    # Until FX-SS (measured on 35ede04, review lead R2-3) an untyped `GaussianPoissonSolver` beside a typed one that
    # differs only in `include_sigma_xy` was refused as "...{Float64} (untyped, rebuilt in the beams' type) and
    # ...{Float64} (typed); give both lines the same solver": the flag unnamed (the owner's answer 4 asked it named)
    # and the blame on the one difference resolution removed. And the `:strong_strong_collision` receipt's
    # `type_source` was line 1's, so swapping the lines changed it (lead R2-4).
    O = Octopus
    sl = LongitudinalSlicing(nslices=2, method=:equal_count)
    mkbeams(T) = begin
        set_global_rng!(seed=13, method=:philox)
        Tuple(Beam(256, CPUThreadsBackend, T; rng_id=r, beta=(1.0, 1.0, 1.0), emit=(1.0e-8, 1.0e-9, 1.0e-6), npart=1.0e11)
              for r in 1:2)
    end
    opts = (kbb1=1.0e-10, kbb2=1.0e-10, luminosity_scale=1.0, slicing=sl)
    task_of(s1, s2) = StrongStrongTask((StrongStrongCollision(:ip; poisson_solver=s1),),
                                       (StrongStrongCollision(:ip; poisson_solver=s2),))
    refusals(task, T) = begin
        b1, b2 = mkbeams(T)
        (try; configuration_report(task, b1, b2); nothing; catch e; e; end,
         try; execute!(task, mkbeams(T)...; turns=1); nothing; catch e; e; end)
    end
    # (R2-3) a type-parameter flag, untyped beside typed of the beams' type, both orders, both precisions
    for T in (Float64, Float32), (kw, clause) in (((include_sigma_xy=true,), "include_sigma_xy (false in line1, true in line2)"),
                                                  ((longitudinal_kick=false,), "longitudinal_kick (true in line1, false in line2)"))
        for (s1, s2, c) in ((GaussianPoissonSolver(; opts...), GaussianPoissonSolver{T}(; opts..., kw...), clause),
                            (GaussianPoissonSolver{T}(; opts...), GaussianPoissonSolver(; opts..., kw...), clause))
            for err in refusals(task_of(s1, s2), T)
                @testset let beams = T, option = only(keys(kw)), line1 = O._solver_type_source(s1)
                    @test err isa ArgumentError &&
                          occursin("different Poisson solver types in line1 and line2: GaussianPoissonSolver{$(T)} and " *
                                   "GaussianPoissonSolver{$(T)}, which differ in $(c); give both lines the same solver", err.msg)
                    @test err isa ArgumentError && !occursin("untyped", err.msg) && !occursin("(typed)", err.msg)
                end
            end
        end
    end
    # (R2-3, the configuration branch) one type after resolution, a value option differing: named with both values
    for err in refusals(task_of(PICPoissonSolver(; opts...), PICPoissonSolver{Float32}(; opts..., kbb1=2.0e-10)), Float32)
        @test err isa ArgumentError &&
              occursin("different Poisson solver configurations in line1 and line2, which differ in kbb1 (1.0f-10 in line1, " *
                       "2.0f-10 in line2)", err.msg) && !occursin("untyped", err.msg)
    end
    # Unchanged: two typed solvers of different numeric types are two types (R2-10), named by their labels.
    err = first(refusals(task_of(PICPoissonSolver{Float64}(; opts...), PICPoissonSolver{Float32}(; opts...)), Float32))
    @test err isa ArgumentError && occursin("PICPoissonSolver{Float64} (typed) and PICPoissonSolver{Float32} (typed)", err.msg)
    # (R2-4) the receipt names the typed member's source whichever line carries it: the type the user wrote
    sources = map(((PICPoissonSolver(; opts...), PICPoissonSolver{Float32}(; opts...)),
                   (PICPoissonSolver{Float32}(; opts...), PICPoissonSolver(; opts...)))) do (s1, s2)
        audit = O.ExecutionAudit()
        O.with_execution_audit(audit) do
            execute!(task_of(s1, s2), mkbeams(Float32)...; turns=1)
        end
        only(unique(r.values.type_source for r in O.execution_receipts(audit) if r.consumer === :strong_strong_collision))
    end
    @test sources == (:chosen, :chosen)
end
@testset "Every solver records the type of its internal field workspace, the one each route ran in, read back off the run (the owner's answer 3 of 2026-12-08)" begin
    # The one-type rule covers the beam-facing quantities (kicks, moments, luminosity); an internal field workspace
    # is the solver's own numerics, recorded rather than refused: `:field_workspace_type` in the solver's
    # `configuration_report`, `field_workspace_type` in the `:strong_strong_collision` receipt. On 7def736 neither
    # existed, and the CPU spectral collide of Float32 beams solved in Float64 workspaces without a word. Here each
    # route's receipt is compared with the workspaces the run itself left behind: the CPU spectral lease cache
    # (`_SPECTRAL_WS_CACHE`, emptied first), the PIC pools in the task's runtime cache, the CUDA spectral cache keyed
    # by the workspace type (`_SPECTRAL_CUDA_WS_CACHE`) and the CUDA PIC workspaces; the soft Gaussian has none.
    O = Octopus
    sl = LongitudinalSlicing(nslices=2, method=:equal_count)
    opts = Dict{Any,NamedTuple}(
        PICPoissonSolver => (kbb1=1.0e-10, kbb2=1.0e-10, grid=(16, 16), slicing=sl),
        GaussianPICPoissonSolver => (kbb1=1.0e-10, kbb2=1.0e-10, grid=(16, 16), slicing=sl),
        SpectralPoissonSolver => (kbb1=1.0e-10, kbb2=1.0e-10, grid=(15, 15), slicing=sl),
        GaussianPoissonSolver => (kbb1=1.0e-10, kbb2=1.0e-10, slicing=sl))
    @test Set(keys(opts)) == Set(O.build_registry().solvers)     # every registered solver, from the registry
    mkbeams(T, backend) = begin
        set_global_rng!(seed=21, method=:philox)
        Tuple(Beam(512, backend, T; rng_id=r, beta=(1.0, 1.0, 1.0), emit=(1.0e-8, 1.0e-9, 1.0e-6), npart=1.0e11)
              for r in 1:2)
    end
    wtype(::Octopus._PICCPUWorkspace{W}) where {W} = W   # `Octopus.`: the suite worker failed to resolve the local `O` in a signature
    pic_types(task) = Set(wtype(w) for (k, v) in task.runtime_cache
                          if k isa Tuple && first(k) === :cpu_pic_workspace_pool for w in v)
    spectral_cpu_types() = Set(eltype(ws.rho) for leases in values(O._SPECTRAL_WS_CACHE)
                               for lease in leases for ws in lease.workspaces)
    function run(F, T, backend, policy; kw...)
        ip = StrongStrongCollision(:ip; poisson_solver=F(; opts[F]..., kw...))
        task = StrongStrongTask((ip,), (ip,); policy=policy)
        b1, b2 = mkbeams(T, backend)
        report = only(filter(e -> e.name === :field_workspace_type, collect(only(configuration_report(task, b1, b2).solvers))))
        audit = O.ExecutionAudit()
        with_logger(NullLogger()) do
            O.with_execution_audit(audit) do
                execute!(task, b1, b2; turns=1)
            end
        end
        r = only(x.values for x in O.execution_receipts(audit) if x.consumer === :strong_strong_collision)
        return (receipt=r.field_workspace_type, report=report, task=task)
    end
    for F in keys(opts), T in (Float32, Float64)
        F === SpectralPoissonSolver && lock(() -> empty!(O._SPECTRAL_WS_CACHE), O._SPECTRAL_WS_LOCK)
        x = run(F, T, CPUThreadsBackend, CPUThreadsExecutionPolicy(threads=2))
        ran = F === SpectralPoissonSolver ? spectral_cpu_types() :
              F in (PICPoissonSolver, GaussianPICPoissonSolver) ? pic_types(x.task) : Set()
        @testset let solver = nameof(F), beams = T, ran = ran
            want = F === SpectralPoissonSolver ? Float64 : F === GaussianPoissonSolver ? nothing : T
            @test x.receipt === want && x.report.resolved === want && x.report.status === :resolved
            @test want === nothing ? isempty(ran) : ran == Set([want])     # what the run's workspaces were built in
        end
    end
    # The bare report: an untyped solver's entry is unresolved until it meets beams where the type follows them; a
    # spectral report without a backend is unresolved (the backend decides it); the CPU one is Float64 either way.
    e(s; kw...) = only(filter(e -> e.name === :field_workspace_type, collect(configuration_report(s; kw...))))
    @test e(PICPoissonSolver()).status === :unresolved && e(PICPoissonSolver{Float32}()).resolved === Float32
    @test e(SpectralPoissonSolver()).status === :unresolved
    @test e(SpectralPoissonSolver(); backend=CPUThreadsBackend).resolved === Float64
    @test e(SpectralPoissonSolver{Float64}(field_precision=:single); backend=CUDABackend).resolved === Float32
    @test e(GaussianPoissonSolver()).resolved === nothing && e(GaussianPoissonSolver()).status === :resolved
    @test e(GaussianPICPoissonSolver{Float32}()).resolved === Float32 &&
          occursin("embedded PIC", e(GaussianPICPoissonSolver{Float32}()).reason)
    # The solver help prints the rule.
    @test occursin("Field workspace: the solver's own numerics", sprint(io -> solver_help(SpectralPoissonSolver; io=io)))
    if CUDA_TESTS_ACTIVE
        cuda_policy = CUDAExecutionPolicy()
        spectral_cuda_types() = Set(k[2] for k in keys(O._SPECTRAL_CUDA_WS_CACHE))
        cwtype(::Octopus._CUDAPICWorkspace{W}) where {W} = W
        cuda_pic_types(task) = Set(cwtype(v) for v in values(task.runtime_cache) if v isa O._CUDAPICWorkspace)
        for (F, kw, T, want) in ((SpectralPoissonSolver, (;), Float64, Float64), (SpectralPoissonSolver, (;), Float32, Float32),
                                 (SpectralPoissonSolver, (field_precision=:single,), Float64, Float32),
                                 (SpectralPoissonSolver, (field_precision=:single,), Float32, Float32),
                                 (PICPoissonSolver, (;), Float32, Float32), (PICPoissonSolver, (;), Float64, Float64),
                                 (GaussianPICPoissonSolver, (;), Float32, Float32), (GaussianPoissonSolver, (;), Float32, nothing))
            F === SpectralPoissonSolver && lock(() -> empty!(O._SPECTRAL_CUDA_WS_CACHE), O._SPECTRAL_CUDA_WS_LOCK)
            x = run(F, T, CUDABackend, cuda_policy; kw...)
            ran = F === SpectralPoissonSolver ? spectral_cuda_types() :
                  F === GaussianPoissonSolver ? Set() : cuda_pic_types(x.task)
            @testset let solver = nameof(F), options = kw, beams = T, ran = ran
                @test x.receipt === want && x.report.resolved === want
                F === GaussianPoissonSolver || @test ran == Set([want])
            end
        end
    else
        @test_skip "CUDA device not available: the CUDA routes' field_workspace_type is not read back"
    end
end
@testset "The PIC backend contract records the beam precision it validated, read from the run, and judges it (the owner's answer 4c of 2026-12-07)" begin
    # `beam_precision` builds the contract's beams in Float64 (the default) or Float32; under the one-type rule the
    # untyped solver runs in that type on both legs, and the result records what RAN (the beams each leg tracked, the
    # solver type each leg's `:strong_strong_collision` receipts carry) beside the field, passing only when all four
    # agree. A precision outside (Float64, Float32) is a `:failed` result naming it, before the CUDA gate.
    C = StrongStrongPICBackendConsistencyContract
    @test C().beam_precision === Float64 && C(beam_precision=Float32).beam_precision === Float32
    r = validate(C(beam_precision=Float16))
    @test r.status === :failed && occursin("beam_precision must be one of (Float64, Float32); got Float16", r.message)
    if CUDA_TESTS_ACTIVE
        r64 = validate(C())
        @test r64.passed && r64.metrics[:beam_precision] === Float64 && r64.metrics[:precision_passed] === true
        @test r64.metrics[:cpu_beam_eltype] === r64.metrics[:gpu_beam_eltype] === Float64
        @test r64.metrics[:cpu_solver_numeric_type] === r64.metrics[:gpu_solver_numeric_type] === Float64
        # Float32 at grid 32 with 4000 + 4000 particles (the declared Float32 class's first point, here on the
        # contract's EIC beams, 3 slices, 2 turns). Measured (plan step 7, unit SS; RTX 4500 Ada): max_allowed_ratio
        # 0.23 under atol 1e-7, rtol 1e-4 (max_abs_error 2.5e-8, global_rel_error 9.7e-7), the luminosity series
        # 3.0e-7 and the per-pair trace 2.4e-6 relative (the per-pair values are single slice-pair overlaps, noisier
        # than the class's 2e-6 total), identical cache histories (18, 18, 0); held at luminosity_rtol 1e-5 (4x the
        # per-pair measurement). The Float64 default measured 2.3e-15 global, 1.9e-15 luminosity, 9.6e-15 per pair.
        r32 = validate(C(beam_precision=Float32, n_particles=4000, grid=(32, 32), atol=1.0e-7, rtol=1.0e-4,
                         luminosity_rtol=1.0e-5))
        @test r32.metrics[:beam_precision] === Float32 && r32.metrics[:precision_passed] === true
        @test r32.metrics[:cpu_beam_eltype] === r32.metrics[:gpu_beam_eltype] === Float32
        @test r32.metrics[:cpu_solver_numeric_type] === r32.metrics[:gpu_solver_numeric_type] === Float32
        @test r32.passed
    else
        @test_skip "CUDA device not available"
    end
end
@testset "One numeric type through a collision on CUDA: every CUDA collide! method refuses a solver wider than the beams by name, runs an untyped one in the beams' type, and collides Float64 beams through Float32 copies under a Float32 one (the owner's rules of 2026-12-07 and 2026-12-24)" begin
    # The CUDA twin of "One numeric type through a collision: every CPU collide! method ...": the sites are every
    # method of `collide!` taking an in-repo solver and `Type{CUDABackend}`, read from the methods table and each
    # invoked as itself. The CUDA deposits reorder float atomics, so the untyped and the typed Float32 runs agree at
    # CUDA's own run-to-run spread rather than bit for bit: held at 1e-4 relative in the luminosity (the Float32 PIC
    # class at grid 32 is 2e-6 with 4000 particles; this fixture's 64 particles on a 16-cell grid are coarser).
    if CUDA_TESTS_ACTIVE
        O = Octopus
        mkbeam(T) = begin
            s(scale, phase) = T.(Float32[Float32(scale * sin(0.7 * i + phase)) for i in 1:64])
            rep = Phase6DRep(s(1.0e-4, 0.0), s(1.0e-5, 0.3), s(1.0e-4, 0.9),
                             s(1.0e-5, 1.2), s(1.0e-2, 2.0), s(1.0e-4, 2.5))
            O._strong_strong_contract_beam(Beam(rep, CPUThreadsBackend; npart=64), CUDABackend)
        end
        sl = LongitudinalSlicing(nslices=2, method=:equal_count)
        opts = Dict{Any,NamedTuple}(
            PICPoissonSolver => (kbb1=1.0e-4, kbb2=1.0e-4, grid=(16, 16), green_cache=false, slicing=sl),
            GaussianPICPoissonSolver => (kbb1=1.0e-4, kbb2=1.0e-4, grid=(16, 16), green_cache=false, slicing=sl),
            SpectralPoissonSolver => (kbb1=1.0e-4, kbb2=1.0e-4, grid=(16, 16), domain_factor=40.0, slicing=sl),
            GaussianPoissonSolver => (kbb1=1.0e-4, kbb2=1.0e-4, slicing=sl))
        build(F, T) = T === nothing ? F(; opts[F]...) : F{T}(; opts[F]...)
        @test Set(keys(opts)) == Set(O.build_registry().solvers)
        sites = Any[]
        for m in methods(collide!)
            params = Base.unwrap_unionall(m.sig).parameters
            length(params) in (5, 6) || continue
            S = params[2]
            (S isa Type && S <: AbstractPoissonSolver && params[5] === Type{CUDABackend}) || continue
            ctxT = length(params) == 6 ? params[6] : nothing
            fams = [F for F in keys(opts) if Base.unwrap_unionall(S).name === Base.unwrap_unionall(F).name]
            @test length(fams) == 1
            push!(sites, (m=m, fams=fams, ctx=ctxT))
        end
        @test Set(only(s.fams) for s in sites) == Set(keys(opts))    # every family has a CUDA entry
        call(site, solver, b1, b2) = site.ctx === nothing ?
            invoke(collide!, Base.tuple_type_tail(site.m.sig), solver, b1, b2, CUDABackend) :
            invoke(collide!, Base.tuple_type_tail(site.m.sig), solver, b1, b2, CUDABackend,
                   site.ctx === Nothing ? nothing : TrackingContext(turn=0))
        coords(b) = Array.(coordinate_arrays(b.rep))
        quiet(f) = with_logger(f, NullLogger())     # the spectral box clips this tiny fixture's charge, by design
        for site in sites, F in site.fams
            for (S, B) in ((Float64, Float32),)
                b1, b2 = mkbeam(B), mkbeam(B)
                before = (coords(b1), coords(b2))
                err = try; quiet(() -> call(site, build(F, S), b1, b2)); nothing; catch e; e; end
                @test err isa ArgumentError &&
                      occursin("the $(nameof(F)) was constructed with the numeric type $(S)", err.msg) &&
                      occursin("the beams are $(B)", err.msg)
                @test (coords(b1), coords(b2)) == before
            end
            # A mixed beam pair, whatever the solver: refused by name on every CUDA site (the owner's answer 2 of
            # 2026-12-08), nothing moved.
            for S in (nothing, Float32, Float64), (B1, B2) in ((Float32, Float64), (Float64, Float32))
                b1, b2 = mkbeam(B1), mkbeam(B2)
                before = (coords(b1), coords(b2))
                err = try; quiet(() -> call(site, build(F, S), b1, b2)); nothing; catch e; e; end
                @test err isa ArgumentError && occursin("collide!: beam 1 is $(B1) and beam 2 is $(B2), and the ", err.msg)
                @test (coords(b1), coords(b2)) == before
            end
            u1, u2 = mkbeam(Float32), mkbeam(Float32)
            t1, t2 = mkbeam(Float32), mkbeam(Float32)
            lu = quiet(() -> call(site, build(F, nothing), u1, u2))
            lt = quiet(() -> call(site, build(F, Float32), t1, t2))
            O.CUDA.synchronize()
            @testset let solver = nameof(F), ctx = site.ctx, rel = abs(lu - lt) / abs(lt)
                @test lu isa Float32 && lt isa Float32 && isfinite(lu) && rel <= 1.0e-4
                @test eltype(first(coords(u1))) === Float32
            end
            @test quiet(() -> call(site, build(F, nothing), mkbeam(Float64), mkbeam(Float64))) isa Float64
            # A Float32 solver on Float64 beams: the CPU's answer, particle by particle, though the copy is stored
            # in slice order. The bound is of each coordinate's largest change (64 particles on a 16-cell mesh).
            g1, g2, c1, c2 = mkbeam(Float64), mkbeam(Float64), mkbeam(Float64), mkbeam(Float64)
            old = coords(c1)
            hosts = map(b -> O._strong_strong_contract_beam(b, CPUThreadsBackend), (c1, c2))
            lg = quiet(() -> call(site, build(F, Float32), g1, g2))
            lc = quiet(() -> collide!(build(F, Float32), hosts..., CPUThreadsBackend))
            @testset let solver = nameof(F), ctx = site.ctx
                @test lg isa Float64 && isapprox(lg, lc; rtol=1.0e-3)
                for (g, h) in ((g1, hosts[1]), (g2, hosts[2])), k in 1:6
                    change = coords(h)[k] .- old[k]
                    @test maximum(abs, coords(g)[k] .- coords(h)[k]) <= 1.0e-3 * maximum(abs, change) + 1.0e-10
                end
                @test coords(g1)[2] != old[2]
            end
        end
    else
        @test_skip "CUDA device not available"
    end
end
@testset "The snapshot writes an untyped solver with numeric_type = derived and reads it back untyped; a typed solver keeps the lattice's type or says Float32 (the owner's rules of 2026-12-07 and 2026-12-24)" begin
    # Under the one-type rule the untyped solver takes the beams' type at compile, so a snapshot must say a solver
    # was untyped: `numeric_type = "derived"` beside its options, read back through the untyped constructor,
    # whatever the lattice's type (before the rule an untyped solver in a Float32 lattice was refused at write as a
    # Float64 solver). A table without the key is a typed solver in the lattice's type, as every earlier snapshot.
    O = Octopus
    sl = LongitudinalSlicing(nslices=2, method=:equal_count)
    for T in (Float32, Float64), F in (PICPoissonSolver, GaussianPoissonSolver, SpectralPoissonSolver, GaussianPICPoissonSolver)
        ctx = O._TomlContext(numeric_type=T)
        untyped = F(; kbb1=1.0e-4, slicing=sl)
        tbl = O._toml_encode_object(untyped, ctx)
        @test tbl["numeric_type"] == "derived"
        back = O._toml_decode_object(F, tbl, ctx)
        @test solver_configuration(back) == solver_configuration(untyped)
        @test solver_configuration(back).numeric_type == (type=:unresolved, source=:derived)
        typed = F{T}(; kbb1=1.0e-4, slicing=sl)
        ttbl = O._toml_encode_object(typed, ctx)
        @test !haskey(ttbl, "numeric_type")
        @test solver_configuration(O._toml_decode_object(F, ttbl, ctx)).numeric_type == (type=T, source=:chosen)
        if T === Float32
            err = try; O._toml_encode_object(F{Float64}(; slicing=sl), ctx); nothing; catch e; e; end
            @test err !== nothing && occursin("build the solver untyped, $(nameof(F))(; ...)", sprint(showerror, err))
        else
            # A Float32 solver of a Float64 lattice collides copies of its beams, and says so in the snapshot.
            narrow = F{Float32}(; kbb1=1.0e-4, slicing=sl)
            ntbl = O._toml_encode_object(narrow, ctx)
            @test ntbl["numeric_type"] == "Float32"
            nback = O._toml_decode_object(F, ntbl, ctx)
            @test nback isa typeof(narrow) && solver_configuration(nback) == solver_configuration(narrow)
        end
    end
    # A solver already rebuilt in the beams' type (`:derived`, which only a caller of the internal resolution
    # holds) is written as the typed solver of its type, so its read-back is the solver the task built, values
    # exact (plan step 7's review, lead R2-11: written untyped, its Float32-rounded kbb1 9.999999974752427e-7
    # read back as an untyped Float64 placeholder's).
    let ctx32 = O._TomlContext(numeric_type=Float32),
        mkb() = Beam(Phase6DRep((Float32[1.0f-4, -1.0f-4, 2.0f-4] for _ in 1:6)...), CPUThreadsBackend; npart=3)
        for F in (PICPoissonSolver, GaussianPoissonSolver, SpectralPoissonSolver, GaussianPICPoissonSolver)
            resolved = O._resolve_solver_type(F(; kbb1=1.0e-6, slicing=sl), mkb(), mkb(), "test")
            @test O._solver_type_source(resolved) === :derived
            tbl = O._toml_encode_object(resolved, ctx32)
            @test !haskey(tbl, "numeric_type")
            back = O._toml_decode_object(F, tbl, ctx32)
            @test back isa typeof(resolved) && solver_configuration(back).kbb1 === solver_configuration(resolved).kbb1 === 1.0f-6
            @test Base.structdiff(solver_configuration(back), NamedTuple{(:numeric_type,)}) ==
                  Base.structdiff(solver_configuration(resolved), NamedTuple{(:numeric_type,)})
            @test solver_configuration(back).numeric_type == (type=Float32, source=:chosen)
        end
    end
    bad = O._toml_encode_object(PICPoissonSolver(), O._TomlContext(numeric_type=Float64))
    for (marker, T) in (("Float64", Float64), ("Float16", Float64), ("Float32", Float32))
        bad["numeric_type"] = marker
        err = try; O._toml_decode_object(PICPoissonSolver, bad, O._TomlContext(numeric_type=T)); nothing; catch e; e; end
        @test err !== nothing && occursin("the values are \"derived\"", sprint(showerror, err))
    end
end
@testset "Two lines whose collision solvers are of different types are refused naming the types, not a missing schema (plan step 7's review, lead R2-10)" begin
    # `_collision_solver` compares the two lines' solvers by configuration when they are of one type; two types
    # were refused with "registers no solver_option_schema", false for every in-repo solver, and the message now
    # names the two types. Plan step 8 (the rule plan step 7's record, section 7 question 4, described and the owner
    # approved): every route compares the two lines' solvers AFTER resolving each into the beams' type
    # (`_resolved_collision_solver`), so an untyped solver beside a typed one of the beams' type with equal options
    # pairs and runs. Until then this testset pinned that pair's refusal ("... types in line1 and line2: F (untyped,
    # a Float64 placeholder until it meets beams) and F{Float32} (typed)") on every route; the pin is moved: the
    # pair now runs on Float32 beams. On Float64 beams the two resolve to different types and are refused as such,
    # and two typed solvers of different types keep R2-10's message.
    O = Octopus
    sl = LongitudinalSlicing(nslices=2, method=:equal_count)
    mkbeams(T) = begin
        set_global_rng!(seed=13, method=:philox)
        Tuple(Beam(256, CPUThreadsBackend, T; rng_id=r, beta=(1.0, 1.0, 1.0), emit=(1.0e-8, 1.0e-9, 1.0e-6), npart=1.0e11)
              for r in 1:2)
    end
    opts = (kbb1=1.0e-10, kbb2=1.0e-10, luminosity_scale=1.0, slicing=sl)
    task_of(s1, s2) = StrongStrongTask((StrongStrongCollision(:ip; poisson_solver=s1),),
                                       (StrongStrongCollision(:ip; poisson_solver=s2),))
    for F in (PICPoissonSolver, GaussianPoissonSolver, SpectralPoissonSolver, GaussianPICPoissonSolver)
        @testset let family = nameof(F)
            # (i) untyped beside typed-of-the-beams'-type, equal options, either order: pairs on every route and runs
            for (s1, s2) in ((F(; opts...), F{Float32}(; opts...)), (F{Float32}(; opts...), F(; opts...)))
                task = task_of(s1, s2)
                b1, b2 = mkbeams(Float32)
                report = try; configuration_report(task, b1, b2); catch e; e; end
                @test report isa NamedTuple && length(report.solvers) == 1
                err = try; with_logger(NullLogger()) do; execute!(task, b1, b2; turns=1); end; nothing; catch e; e; end
                @test err === nothing
                r = O._resolved_collision_solver(task, task.line1[1], task.line2[1], b1, b2, "site")
                @test O._solver_numeric_type(r) === Float32
            end
            # (ii) the same pair on Float64 beams: one solver collides them in Float64, the other in Float32
            b1, b2 = mkbeams(Float64)
            err = try; configuration_report(task_of(F(; opts...), F{Float32}(; opts...)), b1, b2); nothing; catch e; e; end
            @test err isa ArgumentError &&
                  occursin("collision ip specifies different Poisson solver types in line1 and line2", err.msg) &&
                  occursin("$(nameof(F)){Float64} and $(nameof(F)){Float32}", err.msg)
            # (iii) two typed solvers of different types: R2-10's message, on the route and beam-less alike
            c1 = StrongStrongCollision(:ip; poisson_solver=F{Float64}(; opts...))
            c2 = StrongStrongCollision(:ip; poisson_solver=F{Float32}(; opts...))
            for err in (try; configuration_report(StrongStrongTask((c1,), (c2,)), mkbeams(Float32)...); nothing; catch e; e; end,
                        try; O._collision_solver(StrongStrongTask((c1,), (c2,)), c1, c2); nothing; catch e; e; end)
                @test err isa ArgumentError &&
                      occursin("collision ip specifies different Poisson solver types in line1 and line2: " *
                               "$(nameof(F)){Float64} (typed) and $(nameof(F)){Float32} (typed)", err.msg) &&
                      !occursin("registers no solver_option_schema", err.msg)
            end
            # (iv) untyped beside typed-of-the-beams'-type with unequal options: refused after resolution
            err = try; configuration_report(task_of(F(; opts...), F{Float32}(; opts..., kbb1=2.0e-10)), mkbeams(Float32)...); nothing
                  catch e; e; end
            @test err isa ArgumentError && occursin("collision ip specifies different Poisson solver", err.msg)
        end
    end
    # Beam-less, the comparison is of the solvers as given: an untyped solver's placeholder beside a typed Float32
    # one is two types, named (the R2-10 message), since no beams say which type the untyped one takes.
    c1 = StrongStrongCollision(:ip; poisson_solver=PICPoissonSolver(; slicing=sl))
    c2 = StrongStrongCollision(:ip; poisson_solver=PICPoissonSolver{Float32}(; slicing=sl))
    err = try; O._collision_solver(StrongStrongTask((c1,), (c2,)), c1, c2); nothing; catch e; e; end
    @test err isa ArgumentError && occursin("PICPoissonSolver (untyped, a Float64 placeholder until it meets beams) and " *
                                            "PICPoissonSolver{Float32} (typed)", err.msg)
    # One type, other options: the configuration sentence, unchanged.
    c1 = StrongStrongCollision(:ip; poisson_solver=PICPoissonSolver(grid=(16, 16)))
    c2 = StrongStrongCollision(:ip; poisson_solver=PICPoissonSolver(grid=(24, 24)))
    err = try; O._collision_solver(StrongStrongTask((c1,), (c2,)), c1, c2); nothing; catch e; e; end
    @test err isa ArgumentError && err.msg == "collision ip specifies different Poisson solver configurations in line1 and line2"
end

@testset "A strong-strong task with no collision marker writes its run artifact with no luminosity channel, and a collision marker the strong-strong cut cannot see is refused by name before anything is written (plan step 9 (c), the owner's answer 5)" begin
    O = Octopus
    mkb(rng_id, charge, mc2, E0) = begin
        set_global_rng!(seed=5, method=:philox)
        Beam(64, CPUThreadsExecutionPolicy(), Float64;
             beta=(0.55, 0.056, 12.7), alpha=(0.0, 0.0, 0.0),
             emit=(106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7), cutoff=5.0,
             rng_id=rng_id, charge=charge, mc2=mc2, E0=E0, npart=1.0e10)
    end
    beams() = (mkb(1, -1.0, EMASS_EV, 10.0e9), mkb(2, 1.0, PMASS_EV, 275.0e9))
    L6s(b, t) = Linear6DSpec{Float64}(; beta1=b, beta2=b, alpha1=(0.0, 0.0, 0.0),
                                      alpha2=(0.0, 0.0, 0.0), dmu=2pi .* t)
    l6a = L6s((0.55, 0.056, 12.7), (0.08, 0.14, -0.069))
    l6b = L6s((0.8, 0.072, 90.9), (0.228, 0.210, -0.01))
    d = DriftSpec(L=0.5)
    ip = StrongStrongCollision(:ip)
    audited(f) = (a = ExecutionAudit(); with_execution_audit(f, a); execution_receipts(a))
    one(rs, c) = only(filter(r -> r.consumer === c, rs)).values
    coords(b) = [copy(Array(getfield(b.rep, k))) for k in (:x, :px, :y, :py, :z, :pz)]

    # (1) No collision marker is a valid task (the two beams tracked with no
    # collision; `StrongStrongTask((), ())` is the empty task): with an
    # artifact it died of `MethodError: prepare_run_artifact!(::RunArtifact,
    # ::Vector{Any}, ...)`, the labels comprehension untyped when empty. The run
    # writes its artifact with the luminosity channels the cut used (none), its
    # ledger row, and the same coordinates as the run without an artifact; a
    # continuation of the file runs too.
    for (l1, l2) in (((l6a,), (l6b,)), ((), ()))
        t0 = StrongStrongTask(l1, l2)
        @test isempty(O._strong_strong_collisions(t0.line1)) && isempty(O._strong_strong_collisions(t0.line2))
        r1, r2 = beams()
        execute!(t0, r1, r2; turns=2)
        p = tempname() * ".h5"
        t = StrongStrongTask(l1, l2; artifact=p)
        b1, b2 = beams()
        rs = audited(() -> execute!(t, b1, b2; turns=2))
        @test one(rs, :strong_strong_output).channels == String[]
        @test coords(b1) == coords(r1) && coords(b2) == coords(r2)
        @test isfile(p) && !isfile(p * ".lock")
        ta = StrongStrongTask(l1, l2; artifact=RunArtifact(p; append=true))
        rsa = audited(() -> execute!(ta, b1, b2; turns=1, start_turn=2))
        @test one(rsa, :strong_strong_output).channels == String[]
        Octopus.HDF5.h5open(p, "r") do f
            @test isempty(keys(f["luminosity"]))
            @test read(f["execution"]["start_turn"]) == [0, 2]
            @test read(f["execution"]["turns"]) == [2, 1]
            @test read(f["execution"]["current_turn"]) == [1, 2]
        end
    end

    # (2) A collision marker inside a sub-line the cut compiles WHOLE -- a line
    # placed in a tuple or a vector, a line carrying parameters of its own
    # (bare or nested), a structural sub-line inside one -- was invisible to the
    # cut: one line doing it gave the count-mismatch refusal, both lines doing
    # it ran with no collision at all, silently. Each is refused by name at
    # construction (the marker, the sub-line, the line, the remedy), before
    # anything is written.
    sub(nm) = BeamLine(nm, d, ip, d; expand=false)
    subo(nm) = BeamLine(nm, d, ip, d; x_offset=1.0e-6)
    nested(nm) = BeamLine(nm, d, BeamLine(nm * "_in", d, ip; expand=false); x_offset=1.0e-6)
    hidden = [
        ("a structural sub-line in a tuple, one line", (l6a, sub("S1")), (l6b, d, ip, d), 1, "S1"),
        ("a structural sub-line in a tuple, both lines", (l6a, sub("S1")), (l6b, sub("S2")), 1, "S1"),
        ("a structural sub-line in a vector, line 2", Any[l6a, ip, d], Any[l6b, sub("S2")], 2, "S2"),
        ("an own-state sub-line in a BeamLine, both", BeamLine("L1", l6a, subo("S1")), BeamLine("L2", l6b, subo("S2")), 1, "S1"),
        ("an own-state sub-line in a BeamLine, line 2", BeamLine("L1", l6a, ip), BeamLine("L2", l6b, subo("S2")), 2, "S2"),
        ("an own-state line given bare", subo("S1"), subo("S2"), 1, "S1"),
        ("a marker two lines deep in an own-state sub-line", BeamLine("L1", l6a, nested("N1")), BeamLine("L2", l6b, nested("N2")), 1, "N1"),
        ("an own-state sub-line in a Lattice", Lattice(BeamLine("L1", l6a, subo("S1"))), Lattice(BeamLine("L2", l6b, subo("S2"))), 1, "S1"),
        ("a structural sub-line whose occurrence carries overrides",
         with_overrides(Lattice(BeamLine("L1", l6a, sub("S1"); expand=false)), "L1/S1" => (x_offset=1.0e-6,)),
         with_overrides(Lattice(BeamLine("L2", l6b, sub("S2"); expand=false)), "L2/S2" => (x_offset=1.0e-6,)), 1, "S1"),
    ]
    for (tag, l1, l2, which, subname) in hidden
        p = tempname() * ".h5"
        err = try; StrongStrongTask(l1, l2; artifact=p); nothing; catch e; e; end
        @test err isa ArgumentError
        msg = err === nothing ? "" : sprint(showerror, err)
        ok = occursin("StrongStrongTask", msg) && occursin("line$(which)", msg) &&
             occursin("collision marker :ip", msg) && occursin(repr(subname), msg) &&
             occursin("top level", msg)
        ok || @info "hidden-marker refusal" tag msg
        @test ok
        @test !isfile(p) && !isfile(p * ".lock")
    end

    # The remedies the message names, built as written and run: the tuple's
    # structural sub-line dissolves when the line is a BeamLine; the own-state
    # sub-line is split around the marker, each part keeping the parameters.
    remedies = [
        (BeamLine("L1", l6a, sub("S1")), BeamLine("L2", l6b, sub("S2"))),
        ((l6a, line_entries(sub("S1"))...), (l6b, line_entries(sub("S2"))...)),
        (BeamLine("L1", l6a, BeamLine("S1a", d; x_offset=1.0e-6), ip, BeamLine("S1b", d; x_offset=1.0e-6)),
         BeamLine("L2", l6b, BeamLine("S2a", d; x_offset=1.0e-6), ip, BeamLine("S2b", d; x_offset=1.0e-6))),
    ]
    for (l1, l2) in remedies
        p = tempname() * ".h5"
        t = StrongStrongTask(l1, l2; artifact=p)
        @test [c.label for c in O._strong_strong_collisions(t.line1)] == [:ip]
        b1, b2 = beams()
        rs = audited(() -> execute!(t, b1, b2; turns=2))
        @test one(rs, :strong_strong_output).channels == ["ip"]
        lum = read(TaskOutput(p), :luminosity; name="ip")
        @test lum.turn == [0, 1] && all(isfinite, lum.value) && all(>(0), lum.value)
    end

    # The refusal's walk descends exactly the containers the cut descends: the
    # argument types of the cut's methods and of the walk's, read through
    # reflection, are one set (a container the cut learns to descend and the
    # walk does not would let a marker through it be refused while the cut sees
    # it, or the converse).
    argtype(m, i) = Base.unwrap_unionall(m.sig).parameters[i]
    cut_types = Set(argtype(m, 5) for m in methods(O._append_strong_strong_line!))
    walk_types = Set(argtype(m, 3) for m in methods(O._collect_hidden_collision_markers!))
    @test cut_types == walk_types
    @test StrongStrongCollision in cut_types && O.LineEntry in cut_types && length(cut_types) == 5

    # The TrackingTask twin is unchanged: a collision marker outside a
    # strong-strong task is inert and counted, a hidden one included (R2 of
    # docs/design/machine_description_followups.md).
    tt = TrackingTask(BeamLine("L1", l6a, subo("S1")))
    b1, _ = beams()
    @test configuration_report(tt, b1).binding.collision_markers == 1
    execute!(tt, b1; turns=1)
    @test all(c -> all(isfinite, c), coords(b1))
end

@testset "The hidden-marker refusal reads a line's own state from the one rule the cut uses: a sub-line carrying only a label is a plain line, refused for its placement and dissolved in a BeamLine (plan step 9 (c), review lead R1-4)" begin
    O = Octopus
    d = DriftSpec(L=0.5)
    ip = StrongStrongCollision(:ip)
    plain = BeamLine("SUB", d, ip, d; tags=(:arc,))
    own = BeamLine("SUB", d, ip, d; x_offset=1.0e-6)
    for line in (plain, own)
        @test_throws "template" setproperty!(line, :template, "T")
    end
    @test isempty(O._line_own_state_keys(plain)) && !O._line_has_own_state(plain)
    @test O._line_own_state_keys(own) == [:x_offset] && O._line_has_own_state(own)
    @test_throws "placed inside a tuple or a vector" StrongStrongTask((plain, d), (plain, d))
    t = StrongStrongTask(BeamLine("TOP", plain, d), BeamLine("TOP", plain, d))
    @test [c.label for c in O._strong_strong_collisions(t.line1)] == [:ip]
    @test_throws "parameters of its own (x_offset)" StrongStrongTask((own, d), (own, d))
end
@testset "Two programmed collision beams agree with new numeric tasks at every turn" begin
    policy = CPUThreadsExecutionPolicy(threads=4)
    energies = ([2.5e9, 2.6e9, 2.7e9], [3.5e9, 3.45e9, 3.4e9])
    a = @knob tv7a.energy = TurnProgram(energies[1])
    b = @knob tv7b.energy = TurnProgram(energies[2])
    refs = (ReferenceParticle(:proton; E0=a), ReferenceParticle(:electron; E0=b))
    ip = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver())
    task = StrongStrongTask((ip,), (ip,); policy, reference_programs=refs)
    live = ntuple(i -> Beam(64+i, policy, Float64; reference=refs[i], npart=1e9*i,
                            emit=(1e-8,2e-8,1e-6), rng_id=9120+i),2)
    oracle = deepcopy(live)
    audit = with_execution_audit(() -> execute!(task,live...;turns=2))
    actual = [r.values for r in execution_receipts(audit) if r.consumer === :strong_strong_collision]
    @test length(actual) == 2
    for n in 1:2
        numeric = StrongStrongTask((ip,), (ip,); policy)
        check = with_execution_audit(() -> execute!(numeric,oracle...))
        scales = only(r.values for r in execution_receipts(check) if r.consumer === :strong_strong_collision)
        @test (actual[n].kbb1,actual[n].kbb2) === (scales.kbb1,scales.kbb2)
        oracle = ntuple(2) do i
            next = ReferenceParticle(i==1 ? :proton : :electron; E0=energies[i][n+1])
            old = oracle[i]
            Octopus._ramp_rescale!(old.rep,old.reference.p0c/next.p0c)
            Beam(old.rep, CPUThreadsBackend; reference=next, npart=old.npart)
        end
    end
    @test actual[1].kbb1 != actual[2].kbb1 && actual[1].kbb2 != actual[2].kbb2
    for i in 1:2
        @test coordinate_arrays(live[i]) == coordinate_arrays(oracle[i])
        @test live[i].reference == oracle[i].reference
    end
end

# Two markers share the same solver, but sit on opposite sides of
# accelerating stations. Each numeric control uses explicit physical
# scales calculated without the task's scale helpers or plan.
function _paired_replay(T,policy,family,opts,overrides)
    ref1 = ReferenceParticle(:proton;E0=@knob_expr(tv7local.p))
    ref2 = ReferenceParticle(:electron;E0=@knob_expr(tv7local.e))
    refs = (ref1,ref2)
    n = (3.e9,2.e9)
    make() = ntuple(i -> Beam(33+i,policy,T;reference=refs[i],npart=n[i],
                               emit=(1e-8,2e-8,1e-6),rng_id=62070+i),2)
    pair = make()
    control = make()
    entrance(turn) = (2.5e9+1e8*turn,3.5e9-5e7*turn)
    function expected(turn,j)
        x,y = entrance(turn)
        e1 = j == 1 ? x : x+4e7
        e2 = j == 1 ? y-2e7 : y-5e7
        k1 = get(overrides,:kbb1,-T(ref1.r0)*T(n[2])*T(ref1.mc2)/T(e1))
        k2 = get(overrides,:kbb2,-T(ref2.r0)*T(n[1])*T(ref2.mc2)/T(e2))
        return e1,e2,T(k1),T(k2)
    end
    station(v) = ThinAcceleratingCavitySpec{T}(4.e8;voltage=v)
    function setup(s1,s2)
        left = StrongStrongCollision(:left;poisson_solver=s1)
        right = StrongStrongCollision(:right;poisson_solver=s2)
        StrongStrongTask((left,station(4e7),right,station(6e7)),
                         (station(2e7),left,station(3e7),right);policy,reference_programs=refs)
    end
    solver = family{T}(;opts...,overrides...)
    task = setup(solver,solver)
    audit = with_execution_audit(() -> execute!(task,pair...;turns=2))
    records(key) = [r.values for r in execution_receipts(audit) if r.consumer === key]
    hits = records(:strong_strong_collision)
    @test length(hits)==4 && [h.label for h in hits] == [:left,:right,:left,:right]
    @test all(h -> h.numeric_type === T && h.solver == nameof(family),hits)
    plans = records(:turn_values)
    @test [p.beam for p in plans] == [1,2]
    @test all(r -> r.reference_program.profile === :per_cavity && r.fills == 1,plans)
    configurations = records(:solver_runtime)
    @test length(configurations) == 4 && all(r -> r.configuration == solver_configuration(solver),configurations)
    if policy isa CUDAExecutionPolicy
        route = Octopus._cuda_route(solver)
        schedule = records(solver_option_schema(family).batch_mode.consumer)
        @test length(schedule) == 4 && all(r -> r.batch_mode === route.batch_mode && r.pairs == 4,schedule)
        if family <: Union{PICPoissonSolver,GaussianPICPoissonSolver}
            algorithms = records(:cuda_pic_algorithm)
            @test length(algorithms) == 4 && all(a -> all(k -> a[k] === route[k],keys(route)),algorithms)
        end
    end
    # Independent single-beam steps. With no intervening arc the
    # split stations have exactly the same zero velocity slip. Two
    # visits on each beam cover one full turn of its original program.
    p = ReferenceParticle(:proton;E0=@knob_expr(tv7local.steps1))
    e = ReferenceParticle(:electron;E0=@knob_expr(tv7local.steps2))
    function gain(i,v,n)
        execute!(TrackingTask((station(v),);policy,reference_program=i==1 ? p : e),
                 control[i];start_turn=n)
    end
    for turn in 0:1
        numeric = ntuple(2) do j
            h = hits[2turn+j]
            e1,e2,k1,k2 = expected(turn,j)
            @test (h.turn,h.E0_1,h.E0_2,h.kbb1,h.kbb2) === (turn,e1,e2,k1,k2)
            family{T}(;opts...,kbb1=k1,kbb2=k2)
        end
        gain(2,2e7,2turn)
        for j in 1:2
            if j == 2
                gain(1,4e7,2turn)
                gain(2,3e7,2turn+1)
            end
            # A zero-field Gaussian pair still drifts to the slice and
            # back. Keep that rounding via the ordinary numeric solver.
            marker = StrongStrongCollision(:numeric;poisson_solver=numeric[j])
            execute!(StrongStrongTask((marker,),(marker,);policy),control...;start_turn=turn)
        end
        gain(1,6e7,2turn+1)
    end
    @test solver_configuration(solver).kbb1 === get(overrides,:kbb1,nothing)
    @test solver_configuration(solver).kbb2 === get(overrides,:kbb2,nothing)
    for i in 1:2
        @test pair[i].reference == control[i].reference
        @test pair[i].reference.E0 == entrance(2)[i]
        for (a,b) in zip(coordinate_arrays(pair[i]),coordinate_arrays(control[i]))
            x,y = Array(a),Array(b)
            @test all(isfinite,x) && all(isfinite,y)
            if policy isa CUDAExecutionPolicy && family !== GaussianPoissonSolver
                # Atomic mesh sums may round differently in two launches.
                # The scale check above remains exact.
                @test maximum(abs,x-y) <= 128eps(T)*max(maximum(abs,x),maximum(abs,y))
            else
                @test x == y
            end
        end
    end
end

@testset "Collision scales follow both local station sequences on every solver" begin
    @knob tv7local.p = TurnProgram([2.5e9,2.6e9,2.7e9])
    @knob tv7local.e = TurnProgram([3.5e9,3.45e9,3.4e9])
    @knob tv7local.steps1 = TurnProgram([2.5e9,2.54e9,2.6e9,2.64e9,2.7e9])
    @knob tv7local.steps2 = TurnProgram([3.5e9,3.48e9,3.45e9,3.43e9,3.4e9])
    families = Octopus._solver_contract_types()
    for device in (false,true), T in (Float32,Float64)
        if device && !Octopus.CUDA.functional()
            @test_skip "CUDA unavailable for paired reference replay $T"
            continue
        end
        policy = device ? CUDAExecutionPolicy(turn_value_buffer=7) :
                 CPUThreadsExecutionPolicy(threads=4,turn_value_buffer=7)
        sl = LongitudinalSlicing(nslices=2,method=:normal_quantile)
        grid = (;grid=(16,16),slicing=sl)
        routes = Tuple{Any,NamedTuple}[]
        for family in families
            schema = solver_option_schema(family)
            common = haskey(schema,:grid) ? grid : (;slicing=sl)
            haskey(schema,:green_cache) && (common = (;common...,green_cache=false))
            if device
                for route in Octopus._cuda_interaction_routes(family)
                    push!(routes,(family,merge(common,route.options)))
                end
            else
                push!(routes,(family,common))
                haskey(schema,:batch_mode) && push!(routes,(family,(;common...,batch_mode=:sequential)))
                if family === SpectralPoissonSolver
                    push!(routes,(family,(;common...,longitudinal_kick=false)))
                    push!(routes,(family,(;common...,method=:grid_free)))
                end
            end
            if family === PICPoissonSolver
                push!(routes,(family,(;common...,interaction_grid=:node)))
                device || push!(routes,(family,(;common...,interaction_grid=:source_slice)))
            end
        end
        @test Set(first.(routes)) == Set(families)
        for (family,opts) in routes
            @testset let device=device, T=T, family=family, opts=opts
                _paired_replay(T,policy,family,opts,(;))
            end
        end
        for explicit in ((;kbb1=T(-1e-9)),(;kbb1=zero(T),kbb2=zero(T)))
            _paired_replay(T,policy,GaussianPoissonSolver,(;slicing=sl),explicit)
        end
    end
end

@testset "Programmed kicks keep the full source count after a loss" begin
    # A single pair isolates the source weight. With a full bunch on
    # each arm but only 3/4 of its slots alive in one, the live target
    # must receive 3/4 of the transverse kick. Turn off the reciprocal
    # kick to keep the two sources on the same trajectories.
    e = @knob tv7loss.p = TurnProgram([2.5e9,2.6e9])
    ref = ReferenceParticle(:proton;E0=e)
    n,dead = 256,1:4:256
    cpu = CPUThreadsExecutionPolicy(threads=1)
    source(rep) = Beam(rep,CPUThreadsBackend;reference=ref,npart=2.e9)
    target() = Beam(loss_test_rep(n,Int[]),CPUThreadsBackend;reference=ref,npart=3.e9)
    sl = LongitudinalSlicing(nslices=1)
    for S in Octopus._solver_contract_types()
        extra = haskey(solver_option_schema(S),:grid) ? (;grid=(32,32)) : (;)
        solver = S(;kbb1=0.,slicing=sl,extra...)
        ip = StrongStrongCollision(:ip;poisson_solver=solver)
        function run_pair(rep)
            b = target()
            t = StrongStrongTask((ip,),(ip,);policy=cpu,loss_report=false,
                                 reference_programs=(ref,nothing))
            audit = with_execution_audit() do
                allow_lost_particles() do
                    execute!(t,source(rep),b)
                end
            end
            hit = only(r.values for r in execution_receipts(audit) if r.consumer === :strong_strong_collision)
            @test hit.kbb1 === 0. && hit.kbb2 == ref.r0*2.e9*ref.mc2/2.5e9
            return b.rep.py .- loss_test_coords(n)[:py]
        end
        masked = run_pair(loss_test_rep(n,dead))
        survivors = run_pair(loss_survivor_rep(n,dead))
        @test norm(survivors) > 0
        # Same criterion as the unprogrammed solver-family control.
        @test isapprox(norm(masked)/norm(survivors),0.75;rtol=1.e-3)
    end
end
@testset "Source-slice bounds distinguish empty field shards from invalid coordinates" begin
    O = Octopus
    source = (x=[1.0], px=[0.1], y=[2.0], py=[0.2])
    particle = (;source..., z=[0.5])
    vacant = map(empty, particle)
    # No local field member leaves +/-Inf extrema. They are neutral for the
    # distributed union. A global empty union still has no bounds.
    @test O._pic_union_bounds(source, 0.0, vacant, [Int[]]) === nothing
    @test O._pic_union_bounds(source, 0.0, [vacant], [Int[]]) === nothing
    @test O._pic_union_bounds(source, 0.0, [vacant], [Int[]]; divided=true) === nothing
    expected = O._pic_union_bounds(source, 0.0, particle, [[1]])
    @test O._pic_union_bounds(source, 0.0, [vacant, particle], [Int[], [1]]) == expected
    for bad in (merge(particle, (z=[Inf],)), merge(particle, (x=[NaN],)),
                merge(particle, (px=[floatmax(Float64)], z=[4.0])))
        @test_throws "source-slice union bounds" O._pic_union_bounds(source, 0.0, bad, [[1]])
        @test_throws "source-slice union bounds" O._pic_union_bounds(source, 0.0, [bad], [[1]])
    end
end

@testset "Typed solver scales reject range loss at construction" begin
    for F in build_registry().solvers, key in (:kbb1, :kbb2, :luminosity_scale)
        build(x) = F{Float32}(; NamedTuple{(key,)}((x,))...)
        for (x, reason) in ((1.e40, "beyond its range"), (-1.e-50, "below its range"))
            err = try
                build(x)
                nothing
            catch e
                e
            end
            @test err isa ArgumentError && occursin("$key = $x is $reason", err.msg) &&
                  occursin("Float32", err.msg)
        end
        for x in (nothing, 0., -1., 1.e-40, Float64(floatmax(Float32)))
            @test getproperty(solver_configuration(build(x)), key) === (x === nothing ? nothing : Float32(x))
        end
    end
end

@testset "Float32 lattice Green tables accept rounded integer offsets and reject displaced grids" begin
    O = Octopus
    nx = ny = 32
    g = Matrix{Float32}(undef, 2nx, 2ny)
    # The origin subtraction can lose several ulps of the offset. Even the
    # larger-origin allowance must still catch a real fractional translation.
    for origin in (0f0, -16f0, 65536f0), delta in (0.03125f0, 0.4f0)
        @test_throws "integer number" O._pic_green_lattice!(
            g, origin+delta, 0f0, origin, 0f0, 1f0, 1f0, nx, ny)
    end
    # An accurate small origin still has the original one-millionth-cell floor.
    @test_throws "integer number" O._pic_green_lattice!(
        g, 0f0, 1.00001f0, 0f0, 0f0, 1f0, 1f0, nx, ny)
    # Reproduce the review's 32 x 32 collision on native and copied beams.
    beta = (0.55, 0.056, 12.7)
    emit = (106.e-6, 9.5e-6, 7.e-3).^2 ./ beta
    for T in (Float32, Float64), cache in (false, true)
        set_global_rng!(seed=77, method=:philox)
        mk(i, q, m, e) = Beam(400, CPUThreadsBackend, T; beta, emit, rng_id=i, cutoff=5.0,
                                charge=q, mc2=m, E0=e, npart=1.e11)
        a, b = mk(1,-1.,EMASS_EV,10.e9), mk(2,1.,PMASS_EV,275.e9)
        solver = PICPoissonSolver{Float32}(; grid=(nx, ny), green_type=:lattice,
            green_cache=cache, slicing=LongitudinalSlicing(nslices=3))
        old = copy(a.rep.px)
        @test isfinite(collide!(solver, a, b, CPUThreadsBackend))
        @test a.rep.px != old
        @test all(x -> all(isfinite, x), (coordinate_arrays(a)..., coordinate_arrays(b)...))
    end
end

@testset "Gaussian kick choices reach both live beams and the analytic PIC add-back" begin
    O = Octopus
    function pair(policy)
        # Sample 16 radii with the same rms widths and zero cross moment.
        # At a single radius both accurate methods can round to the same py.
        # Keep the signs paired and the deposit order deterministic.
        function one_beam(w)
            u = w*sqrt(1.005/.995)
            radius = repeat(sqrt.(range(.1,1.9; length=16)); inner=4)
            x = radius .* repeat([u,u,-u,-u], 16)
            y = radius .* repeat([w,-w,w,-w], 16)
            z = collect(range(-.001,.001;length=64))
            arrays = (x,zeros(64),y,zeros(64),z,zeros(64))
            cuda = policy isa CUDAExecutionPolicy
            rep = Phase6DRep((cuda ? map(O.CUDA.CuArray,arrays) : arrays)...)
            Beam(rep, cuda ? CUDABackend : CPUThreadsBackend; npart=1e9)
        end
        return one_beam(1e-4), one_beam(.002)
    end
    function observe(family, policy, options, method, longitudinal)
        beams = pair(policy)
        extra = family === GaussianPICPoissonSolver ? (;grid=(16,16)) : (;)
        solver = family(; kbb1=1e-10,kbb2=1e-10,luminosity_scale=1.,
            slicing=LongitudinalSlicing(nslices=1,method=:equal_count), field_evaluator=method,
            longitudinal_kick=longitudinal, extra..., options...)
        ip = StrongStrongCollision(:select;poisson_solver=solver)
        art = RunArtifact(;storage=:memory,append=true)
        task = StrongStrongTask((ip,),(ip,); policy,artifact=art)
        n = isempty(options) && longitudinal ? 2 : 1
        for i in 1:n
            audit = with_execution_audit(() -> execute!(task,beams...;turns=1))
            receipt = only(r for r in execution_receipts(audit) if r.consumer === :gaussian_field)
            @test receipt.values.requested === receipt.values.field_evaluator === method
            @test receipt.values.solver === nameof(family)
            @test receipt.backend === backend_type(policy)
        end
        rows = read(TaskOutput(art), :gaussian_fields)
        @test rows.slot == repeat(1:n;inner=2)
        @test rows.beam == repeat([1,2],n)
        @test rows.requested == rows.actual == fill(String(method),2n)
        @test all(==("select"), rows.label)
        @test all(==(String(nameof(family))),rows.source)
        @test all(b -> all(a -> all(isfinite, Array(a)), coordinate_arrays(b)),beams)
        return map(b -> Array(b.rep.py), beams)
    end
    for family in (GaussianPoissonSolver, GaussianPICPoissonSolver)
        for policy in (CPUThreadsExecutionPolicy(), CUDAExecutionPolicy())
            cuda = policy isa CUDAExecutionPolicy
            if cuda && !(O._HAS_CUDA && O.CUDA.functional())
                @test_skip "CUDA Gaussian live evaluator routes require a device"
                continue
            end
            routes = cuda ? map(r -> r.options, O._cuda_interaction_routes(family)) :
                     ((;), (;batch_mode=:sequential))
            for options in routes, longitudinal in (false,true)
                a = observe(family,policy,options,:standard,longitudinal)
                b = observe(family,policy,options,:quadrature,longitudinal)
                # Compare the two methods at the same turn. A request reaching
                # neither kick or only the reverse one must fail here.
                @test a[1] != b[1]
                for i in 1:2
                    @test maximum(abs, a[i] .- b[i]) < 2e-11 * maximum(abs,a[i])
                end
            end
        end
    end
end

@testset "Gaussian PIC reports cache statistics and refuses unsupported coupling before recording a CUDA route" begin
    O = Octopus
    for r in O._cuda_interaction_routes(GaussianPICPoissonSolver)
        build(;kw...) = GaussianPICPoissonSolver(;grid=(16,16), kbb1=1e-12, kbb2=1e-12,
            slicing=LongitudinalSlicing(nslices=2, method=:normal_quantile), r.options..., kw...)
        coupled = build(coupling_tol=0.0)
        entry(backend) = only(e for e in configuration_report(coupled;backend) if e.name === :coupling_tol)
        @test entry(CPUThreadsBackend).status === :resolved
        available = r.route.cuda_indexed_wavefront
        @test entry(CUDABackend).status === (available ? :resolved : :inactive_dependency)
        if !(O._HAS_CUDA && O.CUDA.functional())
            @test_skip "Gaussian PIC route diagnostics need CUDA"
            continue
        end
        function fresh()
            set_global_rng!(seed=11, method=:philox)
            ntuple(i -> Beam(1024, CUDABackend, Float64; rng_id=i, beta=(1.,1.,1.),
                             emit=(1e-8,1e-8,1e-6), npart=2e9), 2)
        end
        if !available
            audit = ExecutionAudit()
            @test_throws ArgumentError with_execution_audit(audit) do
                collide!(coupled, fresh()..., CUDABackend)
            end
            @test !any(r -> r.consumer in (:cuda_pic_algorithm,:gaussian_field), execution_receipts(audit))
        end
        for (cache,stats) in ((true,true),(true,false),(false,true))
            ip = StrongStrongCollision(:ip;poisson_solver=build(green_cache=cache))
            t = StrongStrongTask((ip,), (ip,); policy=CUDAExecutionPolicy(),
                diagnostics=StrongStrongDiagnostics(cache_stats=stats))
            receipts, text = mktemp() do path, io
                a = redirect_stdout(io) do
                    with_execution_audit(() -> execute!(t,fresh()...;turns=1))
                end
                flush(io)
                (execution_receipts(a), read(path,String))
            end
            @test only(x.values for x in receipts if x.consumer === :cuda_pic_algorithm) == r.route
            @test only(x.values for x in receipts if x.consumer === :strong_strong_diagnostics).cache_stats === stats
            @test count("CUDA PIC Green cache:", text) == Int(cache && stats)
        end
    end
end
