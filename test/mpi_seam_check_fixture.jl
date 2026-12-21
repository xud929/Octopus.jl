# The lines, beams and signatures the multi-process checks compare across
# policies. A separate file because BOTH sides need them identically: the
# mpiexec child (`mpi_seam_check.jl`) under the multi-process policy, and the
# parent suite under `CPUThreadsExecutionPolicy` -- the comparison is only
# worth anything if neither side can drift from the other. Functions rather
# than constants so the parent can include this inside a `@testset` body.

import Logging   # the dropped-count logger below; the includers need not carry it

"""A short, fully deterministic line, built by formula so both sides get the
same one without sharing an RNG."""
_mpi_check_line() = (Octopus.CrabDispersionSpec{Float64}(zeta1=0.02, zeta3=-0.01),
                     Octopus.Linear6DSpec{Float64}(beta1=(1.0, 1.0, 1.0),
                                                   beta2=(1.0, 1.0, 1.0),
                                                   dmu=(0.31, 0.27, 0.02)))

_mpi_check_beam() = Octopus.Phase6DRep([1.0e-4 * sin(0.7i) for i in 1:64],
                                       [1.0e-5 * sin(0.7i + 0.3) for i in 1:64],
                                       [1.0e-4 * sin(0.7i + 0.9) for i in 1:64],
                                       [1.0e-5 * sin(0.7i + 1.2) for i in 1:64],
                                       [1.0e-3 * sin(0.7i + 2.1) for i in 1:64],
                                       [1.0e-4 * sin(0.7i + 2.5) for i in 1:64])

"""Every coordinate at full precision: the comparison is bitwise, so the
signature must not round."""
_mpi_check_signature(rep) =
    join((sprint(show, a) for a in Octopus.coordinate_arrays(rep)), " ")

# --- the sharded-tracking fixtures (step 3a) --------------------------------

"""The global macroparticle count every sharded check uses. Small, because the
comparison ships every coordinate through the child's stdout."""
_mpi_check_global_n() = 256

"""
A line that DRAWS PER PARTICLE. `LumpedRad` with excitation on keys its six
normal draws on the particle's index, so a shard that kept its own local
indices would track a different beam here while agreeing everywhere else --
which is precisely the failure this fixture exists to catch. No apertures and
no observers: those are step 3b, and a sharded run refuses them.
"""
_mpi_check_radiating_line() = (
    Octopus.Linear6DSpec{Float64}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0),
                                  dmu=(0.31, 0.27, 0.02)),
    Octopus.LumpedRadSpec{Float64}(damping_turns=(4000.0, 4000.0, 2000.0),
                                   beta=(1.0, 1.0, 1.0), alpha=(0.0, 0.0, 0.0),
                                   emit=(1.0e-4, 1.0e-5, 1.0e-3) .^ 2 ./ (1.0, 1.0, 1.0),
                                   is_damping=true, is_excitation=true,
                                   rng_id=101),
)

"""The strong-beam element whose luminosity fold spans ranks."""
_mpi_check_strong_beam() = Octopus.compile_runtime(
    Octopus.GaussianStrongBeamSpec{Float64}(
        kbb=1.0e-4, klum=1.0, beta=(1.0, 1.0), sigma=(1.06e-4, 9.5e-6),
        ns=5, sigz=1.0e-3, slice_method=:equal_area))

"""Build the beam the way a user would, under whichever policy is in force.
Under the multi-process policy this returns only this rank's shard."""
function _mpi_check_build_beam(policy, T=Float64)
    Octopus.set_global_rng!(seed=123456789, method=:philox)
    return Octopus.Beam(_mpi_check_global_n(), policy, T;
                        rng_id=1, beta=(1.0, 1.0, 1.0),
                        emit=(1.0e-9, 1.0e-9, 1.0e-6), cutoff=5.0)
end

"""One coordinate array as space-separated full-precision values. Compared by
string so the cross-rank concatenation involves no arithmetic at all, and a
bitwise claim stays bitwise."""
_mpi_check_values(a) = join((repr(v) for v in a), " ")

_mpi_check_shard_line(rep) =
    join((_mpi_check_values(a) for a in Octopus.coordinate_arrays(rep)), " | ")

# --- step 3b fixtures: the scalar diagnostics ------------------------------

"""
    _mpi_check_artifact_path(dir, step) -> String

The one output path every rank names for a step's run artifact, so "only
rank 0 wrote it" is a statement about one file rather than about P different
ones. `dir` is the child's per-launch directory (`_ARTIFACT_DIR` in
`mpi_seam_check.jl`): until the 2026-10-19 fix batch the five steps' files
were FIXED names under the shared `tempdir()`, and two children on one
machine overwrote each other's (F-223, measured when two suites ran at once).
"""
_mpi_check_artifact_path(dir::AbstractString, step::AbstractString) =
    joinpath(dir, "octopus_mpi_seam_check_$(step).h5")

"""A beam with four particles deliberately poisoned, so the loss accounting
has something to count and the moment reductions have something to mask."""
function _mpi_check_poisoned_beam(policy)
    beam = _mpi_check_build_beam(policy)
    # Global indices, chosen to fall in different ranks' shards at P = 2 and 4
    # under the default shard rule and at P = 3 under the balanced one (the
    # anti-vacuity check below derives that from the rule in force).
    #
    # The shard resolution must happen INSIDE the execution-policy scope.
    # `_mp_resolve_shard` reads the policy in force and all-sums the ranks'
    # counts; outside a scope it takes its early return and hands back offset 0
    # on every rank, so every rank poisoned its own LOCAL 7 and 70 and the
    # "different ranks' shards" the comment promises never happened. The dead
    # totals came out the same either way, which is why the pin below still
    # passed -- a check that cannot tell a correct `_mp_resolve_shard` from a
    # broken one (2026-09-06 neighbour audit; docs/experiences.md, "A collective
    # outside its scope is a silent no-op").
    Octopus._with_execution_policy(
            Octopus._resolve_execution_policy(policy, beam.rep)) do
        # `_mp_resolve_shard(local_n) -> (offset, GLOBAL_n)`. The second value is
        # the whole beam's count, never this rank's array length -- bound the
        # write with `length(beam.rep)`.
        offset, _global_n = Octopus._mp_resolve_shard(length(beam.rep))
        # Anti-vacuity: at more than one rank at least one rank must have a
        # non-zero offset, or the scope was not in force after all.
        Octopus._mp_nranks() == 1 || Octopus._mp_rank() == 0 || offset != 0 ||
            error("MPI-CHECK FAIL poisoned beam resolved offset 0 off rank 0")
        # And the four indices fall in at least two ranks' shards under the
        # rule in force (the context's), so "spans the ranks" is measured.
        if Octopus._mp_nranks() > 1
            nranks, shard = Octopus._mp_nranks(), Octopus._multi_process_context().shard
            owner(g) = findfirst(r -> g in Octopus._mp_shard_range(_global_n, nranks, r; shard=shard), 0:(nranks - 1))
            length(unique(owner(g) for g in (7, 70, 150, 249))) >= 2 ||
                error("MPI-CHECK FAIL the poisoned indices all fall in one rank's shard at $(nranks) ranks")
        end
        for g in (7, 70, 150, 249)
            local_i = g - offset
            1 <= local_i <= length(beam.rep) || continue
            for a in Octopus.coordinate_arrays(beam.rep)
                a[local_i] = NaN
            end
        end
    end
    return beam
end

# --- step 3c fixtures: the per-particle output -----------------------------

"""A line with an aperture tight enough to kill a good fraction of the beam,
so the loss rows are worth gathering, plus a snapshot observer whose `npart`
counts the WHOLE beam."""
_mpi_check_walled_line() = (Octopus.ApertureSpec(shape=:ellipse,
                                                 x_limit=6.0e-5, y_limit=6.0e-5),)

"""Snapshot and loss identities as the file records them, sorted, so a
comparison is about WHICH particles were recorded and not about the order the
ranks happened to arrive in."""
function _mpi_check_perparticle_signature(path)
    out = Octopus.TaskOutput(path)
    snap = read(out, :snapshot)["snap"]
    losses = read(out, :losses)
    return (snapshot_ids=sort(Int.(snap.particle_id)),
            snapshot_turns=sort(unique(Int.(snap.turn))),
            loss_ids=sort(Int.(losses.particle_id)),
            summary=losses.summary)
end

# --- step 4a fixtures: the soft-Gaussian collide ---------------------------

"""Two beams and a soft-Gaussian solver, built by formula so both sides get
the same ones. `:equal_area` because its boundaries come from a histogram of
the beam, which is the reduction that has to span the ranks."""
function _mpi_check_collide_beams(policy)
    mk() = begin
        Octopus.set_global_rng!(seed=1234, method=:philox)
        Octopus.Beam(4096, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0),
                     emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
    end
    return mk(), mk()
end

_mpi_check_gaussian_solver(; batch_mode=:wavefront) = Octopus.GaussianPoissonSolver(
    kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, batch_mode=batch_mode,
    slicing=Octopus.LongitudinalSlicing(nslices=5, method=:equal_area))

"""
A compact fingerprint of a collided beam: the kicks' extreme and their
root-mean-square, at full precision, over the WHOLE beam.

Compact because the comparison ships through a child's stdout, and sufficient
because the kick is what the collide does. Global because a shard's own
root-mean-square is not the beam's -- an early version of this compared local
ones and reported a 1.6% disagreement that was entirely the fingerprint's.
"""
function _mpi_check_collide_signature(rep)
    px, py, pz = Array(rep.px), Array(rep.py), Array(rep.pz)
    n = Octopus._mp_global_count(length(px))
    total(v) = Octopus._mp_global_sum(sum(abs2, v))
    peak = Octopus._mp_allminmax(maximum(abs, px), maximum(abs, px))[2]
    # `rmspz` is what sees the longitudinal kick: PIC's `longitudinal_kick`
    # writes pz and nothing else, so a fingerprint of px and py alone found
    # the transverse-only arm equal to the default (4c review).
    return (maxpx=peak, rmspx=sqrt(total(px) / n), rmspy=sqrt(total(py) / n),
            rmspz=sqrt(total(pz) / n))
end

# --- step 4b fixtures: the strong-strong task -------------------------------

"""
Two beams of DIFFERENT sizes, both chunk-alignable at one and two ranks
(64 | 256 and 64 | 192 whole chunks), because a run holding two beams is
where a single scoped shard went wrong: the second beam was handed the first
beam's offset. Built the way a user would, under whichever policy is in
force, so under the multi-process policy each is this rank's shard.
"""
function _mpi_check_ss_beams(policy)
    Octopus.set_global_rng!(seed=4242, method=:philox)
    b1 = Octopus.Beam(256, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0),
                      emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
    b2 = Octopus.Beam(192, policy, Float64; rng_id=2, beta=(1.0, 1.0, 1.0),
                      emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
    return b1, b2
end

"""
One strong-strong line: a linear map, a radiating element that DRAWS PER
PARTICLE (keyed on the beam's GLOBAL index, so a line tracking under the
wrong beam's offset draws different noise), a line-placed moment observer
(a collective reduction, written by rank 0), the collision, and a second
linear map. `which` picks the beam's own radiation stream and observer name.
"""
_mpi_check_ss_line(which::Integer; solver=_mpi_check_gaussian_solver(),
                   observers::Bool=true) = (
    Octopus.Linear6DSpec{Float64}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0),
                                  dmu=(0.31, 0.27, 0.02)),
    Octopus.LumpedRadSpec{Float64}(damping_turns=(4000.0, 4000.0, 2000.0),
                                   beta=(1.0, 1.0, 1.0), alpha=(0.0, 0.0, 0.0),
                                   emit=(1.0e-4, 1.0e-5, 1.0e-3) .^ 2 ./ (1.0, 1.0, 1.0),
                                   is_damping=true, is_excitation=true,
                                   rng_id=200 + which),
    (observers ? (Octopus.MomentObserver(name="m$(which)", orders=1:2),) : ())...,
    Octopus.StrongStrongCollision(:ip; poisson_solver=solver),
    Octopus.Linear6DSpec{Float64}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0),
                                  dmu=(0.11, 0.07, 0.01)),
)

_mpi_check_ss_task(policy, path; solver=_mpi_check_gaussian_solver(),
                   observers::Bool=true) =
    Octopus.StrongStrongTask(_mpi_check_ss_line(1; solver=solver, observers=observers),
                             _mpi_check_ss_line(2; solver=solver, observers=observers);
                             policy=policy, artifact=path)

# The fixture kick is deliberately unphysical: kbb = 1e-6 at sigma = 3.2e-5
# multiplies the rms momentum by ~500 in one collide, so three turns are one
# very strong nonlinear kick followed by nearly kick-free turns. Agreement
# across rank counts is as good at kbb = 1e-10 (measured during the 4b design
# review); the strong kick is kept because it makes any wrong shift origin or
# wrong radiation key unmistakable, not because it is a beam-beam regime.

"""
A pair sized so every rank's slices enter the CHUNKED moment and kick
branches at 1, 2 and 4 ranks (and at 3 balanced ranks: 32768 per rank per
beam, three slices): `_STRONG_STRONG_PARALLEL_MOMENT_MIN` and
`_STRONG_STRONG_PARALLEL_KICK_MIN` are 4096 members per slice, and the 256/192
pair above never reaches them -- the 4a segfault appeared only when a divided
run first met a slice big enough to chunk (64 x 1536 and 64 x 1280 particles,
three slices: 8192 and 6827 per slice on a rank at four ranks).
"""
function _mpi_check_ss_big_beams(policy)
    Octopus.set_global_rng!(seed=4243, method=:philox)
    b1 = Octopus.Beam(98304, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0),
                      emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
    b2 = Octopus.Beam(81920, policy, Float64; rng_id=2, beta=(1.0, 1.0, 1.0),
                      emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
    return b1, b2
end

_mpi_check_ss_big_solver() = Octopus.GaussianPoissonSolver(
    kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
    slicing=Octopus.LongitudinalSlicing(nslices=3, method=:equal_area))

"""
The spectral solver the step-4g checks run: a 16 x 16 mesh and three
equal-area slices, matching the PIC fixture so the two solvers' divided
arms see the same slicing.

This is also the solver the task-level arm runs where the undivided-solver
refusal used to fire: spectral was the last solver the campaign had not
divided, so what that arm asserts now is that it RUNS at every rank count.
"""
_mpi_check_spectral_solver(; kw...) = Octopus.SpectralPoissonSolver(
    kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(16, 16),
    slicing=Octopus.LongitudinalSlicing(nslices=3, method=:equal_area); kw...)

"""
The spectral arms, `(name, solver, threads, same_as)`.

`same_as` names an arm this one must equal bit for bit at the same rank count:
the two schedules of the 6D map agree by construction, and the thread count
changes no fold. The two routes are BOTH here because they divide by different
means -- the 6D map on the slice-aligned layout, the transverse-only map on the
home layout -- and each method is here because the payload a field member
evaluates differs (a solved mesh for `:grid`, folded mode sums for
`:grid_free`).
"""
_mpi_check_spectral_variants() = (
    (:spec, _mpi_check_spectral_solver(), 1, nothing),
    (:spec_seq, _mpi_check_spectral_solver(batch_mode=:sequential), 1, :spec),
    (:spec_threads, _mpi_check_spectral_solver(), 2, :spec),
    (:spec_free, _mpi_check_spectral_solver(method=:grid_free), 1, nothing),
    (:spec_skew, _mpi_check_spectral_solver(slicing=_mpi_check_pic_skewed_slicing()), 1, nothing),
    (:spec_trans, _mpi_check_spectral_solver(longitudinal_kick=false), 1, nothing),
    (:spec_trans_free, _mpi_check_spectral_solver(longitudinal_kick=false, method=:grid_free), 1, nothing),
    (:spec_trans_threads, _mpi_check_spectral_solver(longitudinal_kick=false), 2, :spec_trans),
    # `luminosity_scale = nothing` is the arm that actually RUNS
    # `_spectral_luminosity_scale`: every other arm pins the scale and
    # short-circuits it, so the shard-count fix step 4g claims (the beams'
    # macroparticle counts, not this rank's) was executed by no test.
    (:spec_lumscale, _mpi_check_spectral_solver(luminosity_scale=nothing), 1, nothing),
    # A NON-SQUARE mesh: every other arm is 16 x 16, under which an (Nx, Ny)
    # transposition in a buffer only the divided routes allocate -- the deposit
    # planes, the payloads, the luminosity grids -- cannot be seen.
    (:spec_rect, _mpi_check_spectral_solver(grid=(8, 24)), 1, nothing),
    (:spec_trans_rect, _mpi_check_spectral_solver(grid=(8, 24), longitudinal_kick=false), 1, nothing),
    # Sixty-four slices over 256 and 192 particles: at two and four ranks a rank
    # holds NO member of many populated slices, which is the case the transverse
    # route's global-count gate exists for -- a rank must still apply that
    # slice's kick to the particles it does hold, and must not skip the folds
    # its peers are in. On the home layout, so it costs n1+n2 solves, not
    # n1*n2 pairs of them.
    (:spec_trans_sparse,
     _mpi_check_spectral_solver(longitudinal_kick=false,
                                slicing=_mpi_check_pic_sparse_slicing()), 1, nothing),
)

"""
One divided spectral collide, reported the way the PIC one is: the signature
line, the luminosity every rank must agree on, whether `z` came home bit for
bit, and the receipts that say WHICH route ran (`exchange = :sliced` for the
6D map, `:order_free` for the transverse one) and how much of the work this
rank did.
"""
function _mpi_check_spectral_collide_line(policy, solver; beams=_mpi_check_ss_beams,
                                         loop::Symbol=:auto)
    b1, b2 = beams(policy)
    resolved = Octopus._resolve_execution_policy(policy, b1.rep)
    audit = Octopus.ExecutionAudit()
    # The collide never writes `z`, so `z` must come back to its home slot bit
    # for bit: the migration's own check, layout-independent.
    z1 = copy(Array(b1.rep.z)); z2 = copy(Array(b2.rep.z))
    return Octopus._with_execution_policy(resolved) do
        lum = Ref{Float64}(NaN)
        Base.ScopedValues.with(Octopus._SPECTRAL_SLICED_LOOP => loop) do
            Octopus.with_execution_audit(audit) do
                lum[] = Octopus.collide!(solver, b1, b2, Octopus.CPUThreadsBackend)
            end
        end
        sched = [r.values for r in Octopus.execution_receipts(audit)
                 if r.consumer === :spectral_pair_schedule]
        length(sched) == 1 ||
            error("expected one spectral pair-schedule receipt, got $(length(sched))")
        exch = [r.values for r in Octopus.execution_receipts(audit)
                if r.consumer === :spectral_slice_exchange]
        restored = Array(b1.rep.z) == z1 && Array(b2.rep.z) == z2
        Octopus._with_beam_shards(b1.rep, b2.rep) do
            s1 = _mpi_check_collide_signature(b1.rep)
            s2 = _mpi_check_collide_signature(b2.rep)
            (line=join((repr(v) for v in (lum[], s1.maxpx, s1.rmspx, s1.rmspy, s1.rmspz,
                                          s2.maxpx, s2.rmspx, s2.rmspy, s2.rmspz)), " "),
             lum=repr(lum[]),
             batch_mode=Symbol(sched[1].batch_mode),
             exchange=Symbol(sched[1].exchange),
             schedule=Symbol(sched[1].schedule),
             planes_solved=isempty(exch) ? 0 : Int(exch[1].planes_solved),
             pairs_coordinated=isempty(exch) ? 0 : Int(exch[1].pairs_coordinated),
             restored=restored)
        end
    end
end

# --- step 4c fixtures: the PIC collide ---------------------------------------

"""The PIC solver the divided-PIC checks run: a 16 x 16 mesh, three equal-area
slices, the mesh Green cache so its reuse decisions run divided too."""
_mpi_check_pic_solver(; kw...) = Octopus.PICPoissonSolver(
    kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(16, 16),
    green_cache=true,
    slicing=Octopus.LongitudinalSlicing(nslices=3, method=:equal_area); kw...)

"""
The PIC option variants a divided run must honour, each with the route it
selects and the thread count its policy runs at: the node and source-slice
meshes (built from global extrema), the `:sigma` extent (a shared shift
origin), the quadratic interpolation (a third plane), TSC deposition, no Green
cache, a separate luminosity mesh, the fourth-order field derivative,
quantized meshes, the lattice Green function, the transverse-only map; then
the three arms the 4c review asked for -- `:sparse`, 64 equal-area slices on
these beams, so that at two ranks a rank holds NO member of a slice that is
globally populated (10 such (rank, slice) pairs on beam 1 and 9 on beam 2;
85 and 104 at four ranks) and the empty-shard branches of the pair are
reached rather than dead; `:lumscale`, the DEFAULT luminosity scale, whose
`npart / (n1 n2)` reads the beam's counts and is hidden by the explicit
`luminosity_scale = 1.0` of every other arm; and `:threads2`, a two-thread
policy, under which a divided run must force ONE pair worker (the pairs
issue collectives and MPI is `:funneled`) and hand the inner maps both
threads -- pinned from the schedule receipt, since at one thread the forcing
changes nothing and cannot be seen (under the batched exchange of the
performance phase the forcing applies to the node mesh alone, which still
runs the per-pair exchange, so `:node2` is the two-thread node arm). Each
tuple's fourth entry names the arm this one must EQUAL bit for bit at both
rank counts, or `nothing` when it must DIFFER from the default -- asserted
both ways, so a variant that changed nothing cannot pass by running the
default twice and a schedule arm cannot pass by changing the physics: the
two-thread policies equal their one-thread twins (the CPU PIC collide is
thread-count invariant by construction, and so must its divided form be),
and `:sequential` -- the per-pair exchange -- equals the default's batched
exchange, which is the claim that the batched exchange re-associates
nothing.
"""
_mpi_check_pic_variants() = (
    (:default, _mpi_check_pic_solver(), 1, nothing),
    (:node, _mpi_check_pic_node_solver(), 1, nothing),
    (:source_slice, _mpi_check_pic_solver(interaction_grid=:source_slice), 1, nothing),
    (:sigma, _mpi_check_pic_solver(grid_extent=:sigma, grid_extent_sigma=4.0), 1, nothing),
    (:quadratic, _mpi_check_pic_solver(slice_interpolation=:quadratic), 1, nothing),
    (:tsc, _mpi_check_pic_solver(deposit_method=:TSC), 1, nothing),
    (:green_none, _mpi_check_pic_solver(green_cache=false), 1, nothing),
    (:lumgrid, _mpi_check_pic_solver(luminosity_grid=(24, 24), luminosity_deposit_method=:TSC), 1, nothing),
    (:fourth, _mpi_check_pic_solver(field_derivative=:fourth), 1, nothing),
    (:quantize, _mpi_check_pic_solver(grid_quantize=0.125), 1, nothing),
    (:lattice, _mpi_check_pic_solver(green_type=:lattice), 1, nothing),
    (:transverse, _mpi_check_pic_solver(longitudinal_kick=false), 1, nothing),
    (:sparse, _mpi_check_pic_solver(slicing=_mpi_check_pic_sparse_slicing()), 1, nothing),
    (:lumscale, _mpi_check_pic_solver(luminosity_scale=nothing), 1, nothing),
    (:threads2, _mpi_check_pic_solver(), 2, :default),
    (:sequential, _mpi_check_pic_solver(batch_mode=:sequential), 1, :default),
    (:node2, _mpi_check_pic_node_solver(), 2, :node),
    (:skewed, _mpi_check_pic_solver(slicing=_mpi_check_pic_skewed_slicing()), 1, nothing),
)

"""
The `:node` and `:node2` arms' solver: the node mesh at `green_cache_growth = 0`,
EXACT reuse (plan step 5). Those arms are the ones that DROP particles at this
coarse grid -- the node mesh is built at turn start and deposited into after
the kicks -- and the dropped count's cross-rank sum is asserted on them. At the
default growth the node meshes come from the Green cache grown by 25%, which
covers the escapees (measured: `dropped` 0 on both arms, and the in-process
task's documented node warning gone), so the arms would stop exercising that
sum. Growth 0 builds the uncached mesh bit for bit, the drop included; the
default growth's node cache is `_mpi_check_pic_node_cache_line`'s arm.
"""
_mpi_check_pic_node_solver() = _mpi_check_pic_solver(interaction_grid=:node, green_cache_growth=0.0)

_mpi_check_pic_sparse_slicing() = Octopus.LongitudinalSlicing(nslices=64, method=:equal_area)

"""The slicing an arm's solver uses, whichever solver it is: Gaussian-PIC
carries the PIC solver its slicing belongs to."""
_mpi_check_arm_slicing(solver) = hasproperty(solver, :slicing1) ? solver.slicing1 :
                                 solver.pic.slicing1

"""
The Gaussian-PIC arms (step 4f). gpic is PIC with a control variate fitted
to the SOURCE SLICE, so what it adds to the divided collide is the slice's
moments, the mode they imply and the analytic add-back -- and the arms are
the routes those take: the default (the uncoupled subtraction), the coupled
one (`coupling_tol = 1e-3` resolves every slice of this fixture to
`:coupled`, measured), no Gaussian margin on the mesh, the un-neutralised
amplitude -- the one route whose subtraction does NOT read the folded grid
total, and so the one that would still be right if a rank subtracted its own
share -- and the sequential schedule, which must MATCH the default because
it is the same physics on the other loop. The mode's `:pic` fallback needs a
coupling that is requested and cannot be resolved, which these round beams
never produce; it is covered by the in-process arms rather than here.
"""
_mpi_check_gpic_solver(; kw...) = Octopus.GaussianPICPoissonSolver(
    kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(16, 16),
    green_cache=true,
    slicing=Octopus.LongitudinalSlicing(nslices=3, method=:equal_area); kw...)

_mpi_check_gpic_variants() = (
    (:gpic, _mpi_check_gpic_solver(), 1, nothing),
    (:gpic_coupled, _mpi_check_gpic_solver(coupling_tol=1.0e-3), 1, nothing),
    (:gpic_nomargin, _mpi_check_gpic_solver(margin_sigma=0.0), 1, nothing),
    (:gpic_noneutral, _mpi_check_gpic_solver(neutralize=false), 1, nothing),
    (:gpic_seq, _mpi_check_gpic_solver(batch_mode=:sequential), 1, :gpic),
)

"""
The slice-aligned layout (step 4d) of `rep` under `slicing` at `nranks`
ranks, from the global slice counts and the layout rule alone -- what the
launcher child's ranks derive for themselves, recomputed here so the
parent's premises (which arm exercises which regime) and expectations (how
many partial planes a collide must move) come from the same rule.
"""
function _mpi_check_pic_layout(rep, slicing, nranks::Integer)
    slices = Octopus.longitudinal_slices(rep, slicing)
    return Octopus._pic_sliced_layout([length(idx) for idx in slices.indices], Int(nranks))
end

"""Group sizes per slice: 1 for a whole slice on one rank, more for a slice
split across a group, 0 for an empty slice."""
_mpi_check_pic_groups(rep, slicing, nranks::Integer) =
    [length(g) for g in _mpi_check_pic_layout(rep, slicing, nranks).groups]

"""The partial planes a collide of `solver` moves at `nranks` ranks: for every
pair with members on both sides, the planes per direction times the two
groups' sizes -- one interior per member per plane."""
function _mpi_check_pic_partials(b1, b2, solver, nranks::Integer)
    l1 = _mpi_check_pic_layout(b1.rep, solver.slicing1, nranks)
    l2 = _mpi_check_pic_layout(b2.rep, solver.slicing2, nranks)
    nplanes = solver.slice_interpolation === :quadratic ? 3 : 2
    total = 0
    for i in eachindex(l1.counts), j in eachindex(l2.counts)
        (l1.counts[i] == 0 || l2.counts[j] == 0) && continue
        total += nplanes * (length(l1.groups[i]) + length(l2.groups[j]))
    end
    return total
end

"""The smallest part of any slice on any rank at `nranks` ranks."""
function _mpi_check_pic_min_part(rep, slicing, nranks::Integer)
    layout = _mpi_check_pic_layout(rep, slicing, nranks)
    smallest = typemax(Int)
    for parts in layout.parts, part in parts
        smallest = min(smallest, length(part))
    end
    return smallest
end

"""
A logger that keeps the mesh's dropped-particle count out of the warning the
collide raises (`_pic_report_dropped`: the BEAM's count, warned once by rank
0) and swallows everything else, so the child's stdout stays the lines the
parent parses.
"""
struct _MPICheckDroppedLogger <: Logging.AbstractLogger
    dropped::Base.RefValue{Int}
end
Logging.min_enabled_level(::_MPICheckDroppedLogger) = Logging.Info
Logging.shouldlog(::_MPICheckDroppedLogger, level, _module, group, id) = true
Logging.catch_exceptions(::_MPICheckDroppedLogger) = false
function Logging.handle_message(l::_MPICheckDroppedLogger, level, message, _module, group, id,
                                file, line; kwargs...)
    haskey(kwargs, :dropped) && (l.dropped[] += Int(kwargs[:dropped]))
    return nothing
end

"""
One PIC collide of a fresh beam pair, its luminosity and both beams'
whole-beam fingerprints as one line of full-precision values, plus what the
run recorded around it: the luminosity alone (every rank computes it
redundantly from the all-summed grids, and the child prints it from every
rank so the parent can hold them to the same bits), the dropped-particle
count (the beam's, from rank 0's warning), and the pair schedule's worker
split.
"""
function _mpi_check_pic_collide_line(policy, solver; beams=_mpi_check_ss_beams)
    b1, b2 = beams(policy)
    resolved = Octopus._resolve_execution_policy(policy, b1.rep)
    logger = _MPICheckDroppedLogger(Ref(0))
    audit = Octopus.ExecutionAudit()
    # The collide never writes `z`, so `z` must come back to its home slot
    # bit for bit: the migration's own check (step 4d), layout-independent.
    z1 = copy(Array(b1.rep.z)); z2 = copy(Array(b2.rep.z))
    # INSIDE the policy scope: a bare collide outside it sees a communicator of
    # one and collides this rank's shard alone as if it were the beam (the
    # first draft of this did exactly that, and its luminosity fell as 1/P^2).
    return Octopus._with_execution_policy(resolved) do
        # `with_execution_audit` returns the AUDIT, not the block's value.
        lum = Ref{Float64}(NaN)
        Logging.with_logger(logger) do
            Octopus.with_execution_audit(audit) do
                lum[] = Octopus.collide!(solver, b1, b2, Octopus.CPUThreadsBackend)
            end
        end
        lum = lum[]
        sched = [r.values for r in Octopus.execution_receipts(audit)
                 if r.consumer === :pic_pair_schedule]
        length(sched) == 1 || error("expected one PIC pair-schedule receipt, got $(length(sched))")
        restored = Array(b1.rep.z) == z1 && Array(b2.rep.z) == z2
        Octopus._with_beam_shards(b1.rep, b2.rep) do
            s1 = _mpi_check_collide_signature(b1.rep)
            s2 = _mpi_check_collide_signature(b2.rep)
            (line=join((repr(v) for v in (lum, s1.maxpx, s1.rmspx, s1.rmspy, s1.rmspz,
                                          s2.maxpx, s2.rmspx, s2.rmspy, s2.rmspz)), " "),
             lum=repr(lum), dropped=logger.dropped[],
             pair_workers=Int(sched[1].pair_workers),
             inner_workers=Int(sched[1].inner_workers),
             exchange=Symbol(sched[1].exchange),
             # every PIC route records `schedule` (`_pic_pair_schedule_receipt`, one shape)
             schedule=Symbol(sched[1].schedule),
             restored=restored)
        end
    end
end

"""
A logger that counts the `:lattice` Green table's aspect warning
(`_pic_lattice_warn_aspect`, id `:octopus_pic_lattice_aspect_beyond_measured`)
the way the console logger shows it: `maxlog` honoured per id, everything else
swallowed, so the count is the number of lines a user of this rank would read.
"""
struct _MPICheckAspectLogger <: Logging.AbstractLogger
    seen::Dict{Any,Int}
    warned::Base.RefValue{Int}
end
_MPICheckAspectLogger() = _MPICheckAspectLogger(Dict{Any,Int}(), Ref(0))
Logging.min_enabled_level(::_MPICheckAspectLogger) = Logging.Warn
Logging.shouldlog(::_MPICheckAspectLogger, level, _module, group, id) = true
Logging.catch_exceptions(::_MPICheckAspectLogger) = false
function Logging.handle_message(l::_MPICheckAspectLogger, level, message, _module, group, id,
                                file, line; maxlog=nothing, kwargs...)
    id === :octopus_pic_lattice_aspect_beyond_measured || return nothing
    n = get(l.seen, id, 0)
    maxlog isa Integer && n >= maxlog && return nothing
    l.seen[id] = n + 1
    l.warned[] += 1
    return nothing
end

"""
The `:lattice` aspect warning's rank rule (plan step 7, the owner's answer 4d
of 2026-12-07): two collides of a flat pair whose mesh cells are about 30:1 on
the solver's 16 x 16 grid (beyond the measured aspect 25) with
`green_type = :lattice`, inside the policy scope, under a fresh counting
logger. Returns this rank's count of the warning: under the multi-process
policy the ranks that build a table beyond 25 record it, the collide's end
agrees the largest aspect across the ranks, and rank 0 alone warns -- one line
per run, not one per rank (before plan step 7 every rank that built such a
table printed it). At one rank the fetch warns as it always did.
"""
function _mpi_check_pic_aspect_line(policy)
    Octopus.set_global_rng!(seed=4244, method=:philox)
    ratio = 30.0
    b1 = Octopus.Beam(256, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0),
                      emit=(1.0e-9 * ratio^2, 1.0e-9, 1.0e-6), npart=1.0e11)
    b2 = Octopus.Beam(192, policy, Float64; rng_id=2, beta=(1.0, 1.0, 1.0),
                      emit=(1.0e-9 * ratio^2, 1.0e-9, 1.0e-6), npart=1.0e11)
    solver = _mpi_check_pic_solver(green_type=:lattice, green_cache=false)
    resolved = Octopus._resolve_execution_policy(policy, b1.rep)
    logger = _MPICheckAspectLogger()
    Octopus._with_execution_policy(resolved) do
        Logging.with_logger(logger) do
            for _ in 1:2
                Octopus.collide!(solver, b1, b2, Octopus.CPUThreadsBackend)
            end
        end
    end
    return (warned=logger.warned[],)
end

"""
The beams of the `:big` arm: large enough that every rank's share of every
slice reaches the THREADED deposit (`_pic_deposit_parallel`: at least 4096
particles and 160 per cell, on the smallest mesh the solver accepts, 5 x 5)
at two ranks -- 32768 per beam, three slices, ~5461 per slice per rank. The
256/192-particle fixture is ~480x short of that path, so without this arm the
divided run only ever exercised the serial deposit.
"""
function _mpi_check_pic_big_beams(policy)
    Octopus.set_global_rng!(seed=4243, method=:philox)
    b1 = Octopus.Beam(32768, policy, Float64; rng_id=3, beta=(1.0, 1.0, 1.0),
                      emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
    b2 = Octopus.Beam(32768, policy, Float64; rng_id=4, beta=(1.0, 1.0, 1.0),
                      emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
    return b1, b2
end

_mpi_check_pic_big_solver() = _mpi_check_pic_solver(grid=(5, 5))

_mpi_check_pic_big_line(policy) =
    _mpi_check_pic_collide_line(policy, _mpi_check_pic_big_solver(); beams=_mpi_check_pic_big_beams)

"""
    _mpi_check_pic_node_cache_line(policy; turns=3) -> (line, counts, keys)

The `:node` mesh's cross-turn Green cache, divided (plan step 5, owner
decision 19). One beam pair collides `turns` times through ONE persistent
cache, as a task's runtime cache holds it, with a linear rotation of every
particle between collisions so each turn's boxes differ from the last. The
cache decides every node at collide start from the EXCHANGED boxes
(`_pic_build_node_grids!`), so every rank must take the same decisions and
hold the same entries, and a run at any rank count the same ones as one rank:
`counts` is `hits=.. misses=.. rebuilds=.. entries=..` and `keys` the sorted
entry keys, both printed by every rank; `line` is the per-turn luminosities
and both beams' fingerprints at full precision, as the variant arms print.
The bare `collide!` the variant arms run builds a fresh cache per call, so
none of them can see a reuse decision.
"""
function _mpi_check_pic_node_cache_line(policy; turns::Int=3)
    solver = _mpi_check_pic_solver(interaction_grid=:node)
    b1, b2 = _mpi_check_ss_beams(policy)
    resolved = Octopus._resolve_execution_policy(policy, b1.rep)
    T = Float64
    gc = Octopus._pic_green_cache(solver, T)
    gc === nothing && error("the node-cache arm needs the Green cache on")
    ws = [Octopus._pic_cpu_workspace(T, solver.grid...;
                                     luminosity_grid=Octopus._pic_luminosity_grid(solver))
          for _ in 1:Octopus._pic_pool_size(solver)]
    rotate!(rep, mu) = begin
        c, s = cos(mu), sin(mu)
        x, px, y, py = rep.x, rep.px, rep.y, rep.py
        for i in eachindex(x)
            x[i], px[i] = c * x[i] + s * px[i], -s * x[i] + c * px[i]
            y[i], py[i] = c * y[i] + s * py[i], -s * y[i] + c * py[i]
        end
    end
    lums = Float64[]
    return Octopus._with_execution_policy(resolved) do
        Logging.with_logger(_MPICheckDroppedLogger(Ref(0))) do
            Octopus._with_beam_shards(b1.rep, b2.rep) do
                for _ in 1:turns
                    push!(lums, Octopus._pic_collide!(solver, b1, b2, nothing, ws, gc))
                    rotate!(b1.rep, 2pi * 0.31)
                    rotate!(b2.rep, 2pi * 0.27)
                end
            end
        end
        Octopus._with_beam_shards(b1.rep, b2.rep) do
            s1 = _mpi_check_collide_signature(b1.rep)
            s2 = _mpi_check_collide_signature(b2.rep)
            (line=join((repr(v) for v in (lums..., s1.maxpx, s1.rmspx, s1.rmspy, s1.rmspz,
                                          s2.maxpx, s2.rmspx, s2.rmspy, s2.rmspz)), " "),
             counts="hits=$(gc.hits) misses=$(gc.misses) rebuilds=$(gc.rebuilds) " *
                    "entries=$(length(gc.entries))",
             keys=join(("$(k[1]),$(k[2]),$(k[3])" for k in sort!(collect(keys(gc.entries)))), ";"))
        end
    end
end

"""The smallest part of a slice any rank holds for the `:big` beams at
`nranks` ranks under the slice-aligned layout: the number that must clear
the threaded-deposit floor for the arm to test what it claims."""
function _mpi_check_pic_big_min_local_slice(nranks::Integer)
    b1, b2 = _mpi_check_pic_big_beams(Octopus.CPUThreadsExecutionPolicy(threads=1))
    solver = _mpi_check_pic_big_solver()
    return min(_mpi_check_pic_min_part(b1.rep, solver.slicing1, nranks),
               _mpi_check_pic_min_part(b2.rep, solver.slicing2, nranks))
end

"""The `:skewed` arm's slicing: boundaries at -1.5 and 1.5 sigma, so the
middle slice holds most of the beam and, at four ranks, is split over the
two ranks the end slices leave (each end slice needs one of its own) -- a
group beside whole slices, the two regimes of the sliced layout in one arm,
and the arm the child runs twice for fixed-rank repeatability."""
_mpi_check_pic_skewed_slicing() =
    Octopus.LongitudinalSlicing(nslices=3, method=:specified, positions=[-1.5, 1.5])

"""
    _mpi_check_swap_provider(beam) -> (provider, calls)

A `BeamSwapAction` provider that hands back `beam` -- built under the same
policy as the beam being tracked, so it is the same shard on every rank --
and counts its calls in `calls`, so the child's one-rank half can show the
action RAN (once per tracked turn) and the divided half that the refusal
fired before it could (zero). Zero-argument on purpose: `_call_provider`
hands a provider that accepts the context the context itself, which is how
`BeamSwapAction(identity)` came to swap a `TrackingContext` in for the beam
and throw at one rank (F-222).
"""
function _mpi_check_swap_provider(beam)
    calls = Ref(0)
    provider = () -> (calls[] += 1; beam)
    return provider, calls
end

"""
The strong-strong task with a line ACTION in line 1, the one thing left that
a divided run refuses; `provider` is the action's (see
`_mpi_check_swap_provider`). No line observers and no artifact: a
`MomentObserver` is an artifact view, and with the observers in and the
artifact out this task threw the artifact-view `ArgumentError` at one rank,
which the child's inline fold read as "ran" until the 2026-10-19 fix batch
(F-222).
"""
_mpi_check_ss_task_with_action(policy, provider) = Octopus.StrongStrongTask(
    (Octopus.BeamSwapAction(provider), _mpi_check_ss_line(1; observers=false)...),
    _mpi_check_ss_line(2; observers=false); policy=policy)

"""Rank 0's view of what the strong-strong run recorded: the luminosity series
and both line observers' last rows, at full precision."""
function _mpi_check_ss_record(path)
    out = Octopus.TaskOutput(path)
    series = read(out, :luminosity; name="ip")
    m1 = read(Octopus.MomentOutput(path; name="m1"))
    m2 = read(Octopus.MomentOutput(path; name="m2"))
    return (turns=Int.(series.turn), values=Float64.(series.value),
            m1rows=size(m1, 1), m2rows=size(m2, 1),
            m1=Float64.(m1[end, :]), m2=Float64.(m2[end, :]))
end

"""
The run's `/pic_mesh_cells` rows (plan step 7, the owner's answer 14) as one
line: per row `label solves cached_solves` and the ten cell and ratio columns at
full precision, rows joined by ` | `. Read from the artifact FILE on rank 0,
after the divided task wrote it: the cross-rank reduction
(`_record_strong_strong_mesh_cells!`) is what the parent holds against the
undivided run's row -- counts summed over the ranks, each mesh counted once (by
its owner rank on the slice-aligned route, by rank 0 on the per-pair `:node`
route where every rank settles it), so the undivided count; cells and
ratios within the 1e-12 class of this section.
"""
function _mpi_check_mesh_cells_line(path)
    r = read(Octopus.TaskOutput(path), :pic_mesh_cells)
    floats = (:requested_cell_x, :requested_cell_y, :effective_cell_x, :effective_cell_y,
              :ratio_x_min, :ratio_x_mean, :ratio_x_max, :ratio_y_min, :ratio_y_mean, :ratio_y_max)
    return join((join((r.label[i], r.source_beam[i], r.solves[i], r.cached_solves[i],
                       (repr(getproperty(r, k)[i]) for k in floats)...), " ")
                 for i in eachindex(r.slot)), " | ")
end
