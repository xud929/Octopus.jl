if !isdefined(Main, :Octopus)
    include(joinpath(@__DIR__, "..", "src", "Octopus.jl"))
end
using .Octopus
using Logging
using Printf
using Random
using Serialization

#=
The rounding triage (the owner's rounding direction of 2026-12-08; docs/todo.md,
"Rounding triage: few-ulp divergences against design signals"): sort every
instance of the rounding reader's set into the owner's categories A to F, with
numbers, judging each backend against an EXACT evaluation (256-bit BigFloat) and
against the problem's own conditioning, never against the other backend, and
print beside each the rounding reader's own verdict on it. It measures; it
changes no kernel and no declaration. Since the rounding simplification batch's
second session (2026-12-12, docs/design/rounding_simplification.md, sections 1
and 9) it reads the reader of src/contracts/rounding_reader.jl: its instance set,
its metric, its members, its 256-bit reference and its verification, its
constants; what it adds is the study (T1 to T4, eager envelopes, the parameters'
column, the categories), which the gate's readers do not judge.

Run from the project root (the GPU is used when visible; the full mode is the
study, the quick mode the gate's CUDA arm):

    julia --project=. --threads=16 validation/rounding_triage.jl
    OCTOPUS_TRIAGE_MODE=quick OCTOPUS_REQUIRE_GPU_CONTRACT=1 julia --project=. --threads=4 validation/rounding_triage.jl

Environment variables (defaults in brackets):

    OCTOPUS_TRIAGE_MODE    [full]   `full` (every instance of the set, T4 to 100 turns) or
                                    `quick` (`QUICK_SET`, 1 and the instance's turns, the
                                    `suite` count of particles)
    OCTOPUS_TRIAGE_OUT     []       a directory: the full table (markdown), the TSV of every
                                    coordinate and the records are written there
                                    (rounding_triage_table.md, rounding_triage.tsv,
                                    rounding_triage_records.jls); empty: printed only
    OCTOPUS_TRIAGE_N       [gate in full, suite in quick] particles of the measurement at
                                    the instance's turns and of the reader's verdict: a count
                                    or a reader name resolved by
                                    `Octopus._cross_backend_particles` (gate = 2000)
    OCTOPUS_TRIAGE_N_LONG  [suite]  particles of the T4 turn series (suite = 400); equal to
                                    OCTOPUS_TRIAGE_N, the two share their runs
    OCTOPUS_TRIAGE_ONLY    []       a substring: only the instances whose label holds it
    OCTOPUS_TRIAGE_GPU_LOCK []      a lock file (flock) the script holds around each
                                    instance's CUDA work and releases for the CPU and
                                    256-bit work, so a shared GPU is not held for hours
    OCTOPUS_TRIAGE_RECLASSIFY []    the records file a run of THIS version wrote beside its
                                    table (rounding_triage_records.jls): classify those
                                    measurements again, measuring nothing (Julia's
                                    Serialization: read it with the Julia version that
                                    wrote it); a file written before the reader landed
                                    (distances in the turn-end scale) is refused by name
    OCTOPUS_REQUIRE_GPU_CONTRACT=1  a missing CUDA device is an error (the gate's arm)

GATE-CUDA-ARM: env OCTOPUS_TRIAGE_MODE=quick OCTOPUS_REQUIRE_GPU_CONTRACT=1 ; verdict "ROUNDING TRIAGE COMPLETE"

THE INSTANCES: `Octopus._rounding_instances(T)`, the set the suite's two rounding
files judge (the note's section 2: every registered kind's class point, the
registry examples of the frozen-point kinds, the kept rows of the regime rows,
the rows the census and the owner's answers added, the triage's backlog, case L
at 8 and 32 cells), each `(label, element, turns, arms, runtime_label,
aperture)`, built in each precision; an instance is paired with its twin of the
same label in the other precision for T1. The row's `turns` are the turns
measured and judged (`_rounding_survival_turns`; a row with 0 turns, a lattice
magnet failing at one pass, is measured at 1 turn and its reader verdict reads
red, as the suite reads it). The full mode runs the `:cpu` rows (case L) on both
arms (G on case L is this study's: their CUDA compile, minutes, is part of its
cost; the suite judges them on the CPU arm alone). Two triage-only extras by
label, each an error when its label is not in the set: `SPLITS` (CUDA
`SegmentCuts` arms of the two backlog lines, each judged against the exact
reference) and `EXTRA_TURNS` (case L at 8 cells also at 20 turns in T4).

WHAT IS MEASURED, per instance and precision T, on the first N particles of
`_contract_default_initial_rep(N, T)` at `_cross_backend_point_rng()`, every arm
by the reader's protocol (`Octopus._rounding_series`: one turn at a time on one
task, a snapshot after each turn; a task-managed kind by the class protocol's
single run, at its turns only):

- T2, the exact reference: `Octopus._rounding_exact_run`, the reader's own (the
  T instance with every parameter rounded through T, then widened exactly,
  `_cross_backend_exact_reference`, a runtime row by its label; run in 256 bits
  inside `_with_exact_reference(T)` with the element-boundary scale recorded op
  by op inside its run, `_rounding_reference_series`; verified by
  `_exact_reference_check`: every float leaf a BigFloat, each input coordinate
  nudged alone by 2^-180 and by +-2^-40 on 16 particles the reference keeps, every
  output's response scaling with the step (`_NUDGE_TOLERANCE`; a narrowed data
  path does not), a 512-bit run on the same particles within 2^-100 of scale,
  the numbers printed per row (CHECK) and in the TSV (`reference_check`); the run's plan asserted elementwise). A failed
  verification is a failure of the run by name. An instance whose kind declares
  `_no_exact_route` is not built (the reader's rule) and is marked "no ref".
- The metric: every distance in ulps, in T, of the coordinate's ELEMENT-BOUNDARY
  scale (`_rounding_distance`, the scale `S_c(t)` the reference recorded: the
  largest |c| at the input and at every element exit up to turn t; with no
  reference, the larger of the input's and the CPU arm's at t, as the reader's G
  takes it). Until the reader landed the triage counted ulps of the turn-end
  scale and gave a "scale collapsed" note in ulps of max(input, output); the
  element-boundary scale holds the input's, so that note is gone. `rel` (for D)
  is the distance over the reference's TURN-END scale (|c| at the turn read):
  "no digit" is relative to the value read.
- The parameters' column (Float32 rows of a spec or a line): the distance of the
  LITERAL problem's reference (the stored Float64 literals widened) from the T
  problem's, in the same scale: the rounding of the literals to Float32, the
  physics of choosing Float32 (the note's question 11), reported in the note
  column and the TSV (`literal_reference_from_exact_ulps`), never judged.
- The arms: CPU and CUDA (`_contract_policy`), each arm's distance from the
  reference per coordinate, and CPU against CUDA (`cc`, the reader's G quantity,
  `_rounding_distance` of the CUDA arm from the CPU arm in the same scale; a
  particle lost on one backend only is noted).
- T3, the envelopes, EAGER (the reader's are lazy): `_ROUNDING_MEMBERS` members
  (`_rounding_member`: each coordinate of each particle moved to its next or
  previous float in T, a fixed seed per member). envT: the members on the CPU in
  T against the unperturbed CPU run (the problem's sensitivity at that
  precision, the kernel's rounding included). envX: the same members tracked in
  256 bits against the reference (the exact map's own conditioning). The
  classification reads envX; envT feeds T4 and the generic bound's data.
- E: CPU twice (every turn up to the instance's) and CUDA twice (at its turns),
  bitwise or not.
- T1, precision scaling: per arm and coordinate, the Float32 distance from exact
  over the Float64 one, each in its own ulps; the ratio furthest from one over
  the coordinates where the larger distance reaches T1_FLOOR (1 where none does).
- T4, turn growth: the distances from exact (in the element-boundary scale at each
  turn), envT and CPU-CUDA at 1, the instance's turns, 10 and 100 turns on the
  first N_LONG particles (a line holding an accelerating cavity, single-pass
  since the task refuses a second traversal, at 1 turn only; a task-managed
  kind none).
- THE READER'S VERDICT: `Octopus._rounding_read` on the same instance, precision,
  turns and N, its CUDA arm the triage's own CUDA run (`cuda_series`), judged by
  the suite's rule, the one function both call (`Octopus._rounding_verdict`): green
  when the row's turns are at least 1, the reference verified (or the kind declares
  no route, named), no violation, and the CPU arm's beam alive at every judged turn
  (the losses an aperture stopped exempt); red otherwise, with the reader's first violation; its
  NAMED (NOT JUDGED, NOT RUN) count beside it, every sentence in the TSV
  (`reader_violation`, `reader_named`). It is the reader's own runs (a second CPU
  pair and its own 256-bit reference: the triage's records are not passed to
  it), so the column is exactly what the suite judges, at this N.

THE CATEGORIES AND THE RULE (per instance and precision; the worst coordinate
decides, every coordinate is in the TSV). d = the larger of the CPU and CUDA
distances from exact, X = envX, both at the instance's turns t; P = the
instance's element specs (`_rounding_spec_count`) times t; C_A(P) =
`_rounding_C_A(P)` = max(64, 16 sqrt(P)):

    E  a backend not bitwise against itself.
    D  an arm with a relative error >= REL_D (0.1: no digit) on a coordinate, a
       particle non-finite on an arm and finite in the reference, or an instance
       whose 256-bit build or run overflows or is refused for range.
    F  T1 outside [1/T1_WINDOW, T1_WINDOW] (16) on a coordinate where the larger
       of the two distances is at least T1_FLOOR (8) ulps; or one backend far
       (d > C_A(P) max(X, 1)) while the other is within it and the two differ by
       more than T1_WINDOW times (a backend-specific term: a logic difference or a
       second algorithm; the note says which arm); with no reference, CPU-CUDA
       beyond G max(envT, 1).
    B  d > C_A(P) max(X, 1) while X <= X_C: an arm far from exact on a problem the
       exact map is insensitive to (a cancellation); the coordinate is named. A
       declared instance reads B here where X would: its declaration (the reader's
       column names it) is what keeps the suite green.
    C  X > X_C (the exact map amplifies a 1-ulp input change by more than X_C ulps
       of scale): sensitive physics, judged by observables, not ulps.
    A  otherwise. The T4 series flags "growth" (a design signal, listed beside B)
       where an arm's distance from exact grows from 1 to the last turn count more
       than GROWTH times faster than both envT's growth and linear accumulation and
       ends above C_A(P at the last turn) max(envT, 1).
    No 256-bit reference (a kind declaring `_no_exact_route` only): classed from
    E, T3 (envT) and CPU-CUDA, and marked "no ref".
    An instance that DRAWS random numbers (its CPU output moves with the global
    RNG's seed) is judged against its reference like any other: the reference
    consumes the arm's draws (the draw seam); the note column says "draws random
    numbers".

The constants: G = `_ROUNDING_G` (32), C_A(P) = `_rounding_C_A`
(`_ROUNDING_C_A_FLOOR` 64, `_ROUNDING_C_A_K` 16), X_C = `_ROUNDING_X_C` (1024)
and the members `_ROUNDING_MEMBERS` (8) are read from Octopus
(src/track/Track.jl, one place; the policy, docs/design/rounding_policy.md, and
the note's sections 1 and 5 state why). The triage's own, not judged by any gate
reader: REL_D = 0.1 ("no digit" in Float32); T1_WINDOW = 16, T1_FLOOR = 8 (the
brief's "within about 16 either way", over distances large enough that a ratio
is not quantization noise); GROWTH = 4 (the growth flag's factor). The summary
prints the distribution of d / max(envX, 1) the policy's 64 was placed from
(2026-12-08) and the A rows closest to C_A(P).

THE GENERIC BOUND DATA: for the A rows, per precision and turn count, the largest
envT, the largest CPU-CUDA, the largest ratio of CPU-CUDA to max(envT, 1), and
how many points G (32 x max(envT, 1), the adopted rule) holds, the rest by name.

THE GATE'S CUDA ARM: the quick mode (`QUICK_SET`: the drift's and the registry
strong beam's class points, the faced bend and the SuperKEKB boost rows, the
1e-9 rad bend of the backlog; each a label of the set, a name the set does not
hold an error; none a `:cpu` row; the suite's 400 particles; 1 and the
instance's turns; measured runtime in validation/README.md) runs there. Its
verdict line is printed when every instance measured, every 256-bit reference
expected of a quick instance ran and verified, and the classifier's self-test
(synthetic records of each category) passed; any other outcome exits 1. A
category is a finding, never a failure (a new B is a todo row, not a red gate),
and so is the reader's verdict here: the suite's rounding files judge it.
=#

const O = Octopus

# ----------------------------------------------------------------------------------------------
# Configuration
# ----------------------------------------------------------------------------------------------
const MODE = get(ENV, "OCTOPUS_TRIAGE_MODE", "full")
MODE in ("full", "quick") || error("OCTOPUS_TRIAGE_MODE = $(repr(MODE)): give `full` or `quick`")
const QUICK = MODE == "quick"
const OUT = get(ENV, "OCTOPUS_TRIAGE_OUT", "")
const NPART = O._cross_backend_particles(get(ENV, "OCTOPUS_TRIAGE_N", QUICK ? "suite" : "gate"))
const NLONG = O._cross_backend_particles(get(ENV, "OCTOPUS_TRIAGE_N_LONG", "suite"))
const ONLY = get(ENV, "OCTOPUS_TRIAGE_ONLY", "")
const GPU_LOCK = get(ENV, "OCTOPUS_TRIAGE_GPU_LOCK", "")
const RECLASSIFY = get(ENV, "OCTOPUS_TRIAGE_RECLASSIFY", "")
const BITS = 256
# the reader's constants, read from Octopus (one place: src/track/Track.jl)
const MEMBERS = O._ROUNDING_MEMBERS
const G_RULE = Float64(O._ROUNDING_G)
const X_C = Float64(O._ROUNDING_X_C)
C_A(P::Integer) = O._rounding_C_A(P)
# the triage's own (the header says why)
const REL_D = 0.1
const T1_WINDOW = 16.0
const T1_FLOOR = 8.0
const GROWTH = 4.0
const METRIC = :element_boundary      # the records' metric; RECLASSIFY refuses any other
const COORDS = O._COORDINATE_NAMES
const PRECISIONS = O._CROSS_BACKEND_POINT_PRECISIONS
const RNG_POINT = O._cross_backend_point_rng()
const CPU = O._contract_policy(CPUThreadsBackend)
const GPU_OK, GPU_REASON = O._contract_backends_available(CUDABackend)
O._require_gpu_contract() && !GPU_OK && error("rounding triage: the CUDA arm was required but is unavailable: $(GPU_REASON)")
const GPU = GPU_OK ? O._contract_policy(CUDABackend) : nothing
setprecision(BigFloat, BITS)

# The quick mode's instances (labels of `_rounding_instances`; a label the set does not hold is an error) and whether
# each must carry a 256-bit reference.
const QUICK_SET = Dict("class point: drift" => true, "class point: gaussian_strong_beam" => true,
                       "sbend pole faces 0.1" => true, "lorentz boost at 41.5 mrad (SuperKEKB)" => true,
                       "backlog: sbend angle 1.0e-9, L 0.5 (z through dphi / b0)" => true)
# The triage-only extras, by label (each an error when the set does not hold it): CUDA SegmentCuts arms, T4 turns.
const SPLITS = Dict("backlog: solenoid | patch | drift (the split residual)" => [[2], [3], [2, 3]],
                    "backlog: misaligned quad | ref-tilted faced bend | patch (the mixed context)" => [[2], [3]])
const EXTRA_TURNS = Dict("backlog: case L, BBSCL ring at 8 cells (81 elements)" => [20])

# ----------------------------------------------------------------------------------------------
# Helpers
# ----------------------------------------------------------------------------------------------
"""Hold `OCTOPUS_TRIAGE_GPU_LOCK` (flock, exclusive) around `f`, when it is set."""
function with_gpu_lock(f)
    isempty(GPU_LOCK) && return f()
    io = open(GPU_LOCK, "a")
    try
        fdnum = reinterpret(Cint, fd(io))
        ccall(:flock, Cint, (Cint, Cint), fdnum, 2) == 0 || error("flock($(GPU_LOCK)) failed")
        try
            return f()
        finally
            ccall(:flock, Cint, (Cint, Cint), fdnum, 8)
        end
    finally
        close(io)
    end
end

widen_rep(rep, ::Type{W}) where {W} = Phase6DRep((W.(Array(a)) for a in coordinate_arrays(rep))...)
"""`f()` inside the reader's 256-bit scope: the draw seam at `T` (`_with_exact_reference`), 256 bits."""
exact(f, ::Type{T}) where {T} = O._with_exact_reference(() -> setprecision(f, BigFloat, BITS), T)

"""The reader's protocol (`Octopus._rounding_series`): a snapshot after every turn 1..`turns`."""
series(el, policy, rep, turns; rng=RNG_POINT) = O._rounding_series(el, policy, rep, turns; rng=rng)

"""The LITERAL widening of a spec instance built in `T` (the numeric type BigFloat stored, the stored Float64 literals
kept: the reference until 2026-12-11), for the parameters' column only: the distance between the literal problem's
reference and the T problem's is the rounding of the literals to `T`, the physics of choosing `T`, reported and not
judged (the note's question 11). Throws where the literal problem has no 256-bit build (a turn table or a rule kept in
`T`)."""
function widen_literal(el)
    el isa Tuple && return map(widen_literal, el)
    el isa ElementSpec || throw(ArgumentError("a $(nameof(typeof(el))) has no literal widening"))
    el isa ElementSpec{:line} || return O._with_numeric_type(el, BigFloat)
    params = copy(getfield(el, :params))
    params[:entries] = O.LineEntry[O.LineEntry(widen_literal(getfield(e, :spec)), copy(getfield(e, :path)),
                                               copy(getfield(e, :tags)), copy(getfield(e, :overrides))) for e in params[:entries]]
    params[:numeric_type] = BigFloat
    return ElementSpec{:line}(params)
end

maxabs(rep) = collect(O._rounding_maxabs(rep))
"""The reader's metric (`Octopus._rounding_distance`, in ulps of `scale` in `T`) with `rel`, the distance over the
reference's turn-end scale `end_scale` (D's "no digit")."""
function distance(arm, ref, scale, ::Type{T}; end_scale=maxabs(ref)) where {T}
    d = O._rounding_distance(arm, ref, scale, T)
    return (; (c => (ulps=getfield(d, c).ulps, max_abs=getfield(d, c).max_abs,
                     rel=end_scale[k] == 0 ? (getfield(d, c).max_abs == 0 ? 0.0 : Inf) : getfield(d, c).max_abs / end_scale[k],
                     scale=Float64(scale[k]), lost=getfield(d, c).lost, gained=getfield(d, c).gained)
                for (k, c) in enumerate(COORDS))...)
end
worst_of(dist) = begin
    k = argmax([getfield(dist, c).ulps for c in COORDS])
    (coord=COORDS[k], ulps=getfield(dist, COORDS[k]).ulps)
end
bitwise(a, b) = all(k -> isequal(coordinate_arrays(a)[k], coordinate_arrays(b)[k]), 1:6)
maxenv(dists) = (; (c => maximum(getfield(d, c).ulps for d in dists; init=0.0) for c in COORDS)...)
nt_ulps(dist) = (; (c => getfield(dist, c).ulps for c in COORDS)...)
nt_max(a, b) = (; (c => max(getfield(a, c), getfield(b, c)) for c in COORDS)...)
nt_worst(nt) = begin
    k = argmax([getfield(nt, c) for c in COORDS])
    (coord=COORDS[k], ulps=getfield(nt, COORDS[k]))
end
short(err) = first(replace(sprint(showerror, err), r"\s+" => " "), 240)
fmt(v) = v isa Number ? (isnan(v) ? "nan" : isinf(v) ? "inf" : v == 0 ? "0" : v < 0.01 ? @sprintf("%.1e", v) :
                         v < 100 ? @sprintf("%.3g", v) : v < 1e6 ? @sprintf("%.0f", v) : @sprintf("%.2e", v)) : string(v)
kind_of(el) = el isa ElementSpec ? string(O.kind(el)) : el isa Tuple ? "line ($(length(el)))" : string(nameof(typeof(el)))
group_of(label) = startswith(label, "class point: ") ? "class point" : startswith(label, "example: ") ? "example" :
                  startswith(label, "added: ") ? "added" : startswith(label, "backlog: ") ? "backlog" : "row"
const GROUPS = ("class point", "example", "row", "added", "backlog")

# ----------------------------------------------------------------------------------------------
# The measurement of one instance in one precision
# ----------------------------------------------------------------------------------------------
function measure(row, ::Type{T}, base, base_long) where {T}
    el = row.element
    rec = Dict{Symbol,Any}(:label => row.label, :group => group_of(row.label), :kind => kind_of(el), :T => T,
                           :notes => String[], :error => nothing, :metric => METRIC, :row_turns => row.turns,
                           :arms => row.arms, :aperture => row.aperture, :ref => :none)
    ct = max(row.turns, 1)
    row.turns >= 1 || push!(rec[:notes], "the row's turns are $(row.turns) (a lattice magnet fails the survival check at " *
                                         "one pass): measured at 1 turn")
    rec[:turns] = ct
    P1 = O._rounding_spec_count(el)
    rec[:P1] = P1
    task_managed = O._rounding_task_managed(el)
    long_list = sort!(unique!(vcat(QUICK ? [1, ct] : [1, ct, 10, 100], get(EXTRA_TURNS, row.label, Int[]))))
    task_managed && (long_list = Int[]; push!(rec[:notes], "task-managed: no T4 series (mutate and restore)"))
    # a line holding an accelerating cavity is single-pass (the task refuses a second traversal; the set gives it 1 turn)
    single_pass = !task_managed && !(el isa O.AbstractTrackOp) && TrackingTask(el isa Tuple ? el : (el,)).has_accelerating_cavity
    single_pass && (long_list = [1]; push!(rec[:notes], "single-pass (an accelerating cavity): T4 at 1 turn only"))
    rec[:long_list] = long_list
    # the T4 series is the main runs' own where it lies within them (the quick mode), else runs of its own, which a
    # window the task refuses (a turn table shorter than 100 turns) stops by name, noted, as the series alone
    shared = NLONG == NPART && (isempty(long_list) || maximum(long_list) <= ct)
    tmain = ct
    long_runs(f, what) = try
        f()
    catch err
        err isa ArgumentError || rethrow()
        push!(rec[:notes], "T4 not run$(what): " * short(err))
        nothing
    end
    # ---- CUDA first, under the lock (every row, the `:cpu` ones included: G on them is this study's)
    gpu = nothing
    if GPU !== nothing
        try
            gpu = with_gpu_lock() do
                g1 = series(el, GPU, base, tmain)
                g2 = series(el, GPU, base, ct)
                gs = (shared || isempty(long_list)) ? g1 :
                     long_runs(() -> series(el, GPU, base_long, maximum(long_list)), " on CUDA")
                splits = Any[]
                for cuts in get(SPLITS, row.label, Vector{Int}[])
                    sp = CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=SegmentCuts(cuts...)))
                    push!(splits, cuts => series(el, sp, base, ct)[ct])
                end
                (g1=g1, g2=g2, series=gs, splits=splits)
            end
        catch err
            rec[:error] = "CUDA: " * short(err)
            return rec
        end
    end
    # ---- CPU in T
    local c1, c2, cs
    try
        c1 = series(el, CPU, base, tmain)
        c2 = series(el, CPU, base, ct)
        cs = (shared || isempty(long_list)) ? c1 : long_runs(() -> series(el, CPU, base_long, maximum(long_list)), "")
    catch err
        rec[:error] = "CPU: " * short(err)
        return rec
    end
    judged = task_managed ? [ct] : collect(1:ct)
    rec[:E_cpu] = !all(t -> bitwise(c1[t], c2[t]), judged)
    # an instance that draws random numbers (its output moves with the global RNG's seed): its reference consumes the
    # arm's draws (the draw seam), so it is judged against the reference like any other row
    rec[:draws] = !bitwise(c1[ct], series(el, CPU, base, ct; rng=(seed=RNG_POINT.seed + 1, method=RNG_POINT.method))[ct])
    rec[:draws] && push!(rec[:notes], "draws random numbers: the reference consumes the arm's draws (the draw seam)")
    rec[:E_gpu] = gpu === nothing ? missing : !bitwise(gpu.g1[ct], gpu.g2[ct])
    # ---- the exact reference: the reader's own build, run, scale and verification
    ex = nothing
    rec[:ref] = :none
    declared = O._no_exact_route(el)
    if declared !== nothing
        rec[:ref_reason] = "declared: " * declared
    else
        try
            ex = O._rounding_exact_run(el, T, base, tmain, row.runtime_label, RNG_POINT)
        catch err
            msg = short(err)
            rec[:ref_reason] = msg
            (err isa OverflowError || err isa DomainError) && push!(rec[:notes], "D? the 256-bit run refused for range: " * msg)
            rec[:error] = "the 256-bit reference's run threw: " * msg
            return rec
        end
        if ex.big_el === nothing
            # no fallback: a failed build is a failure by name unless the kind declares why it has none
            rec[:ref_reason] = ex.problem
            rec[:error] = ex.problem
            return rec
        end
        rec[:ref] = :big256
        rec[:ref_ok] = ex.verified
        rec[:ref_check] = ex.verified ? "256-bit verified (_exact_reference_check: $(ex.check); the scale recorded op by op, plan $(unique(ex.ref.plan)))" :
                          ex.problem * " (" * ex.check * ")"
    end
    ref = ex === nothing ? nothing : ex.ref
    scale_at(t, arm) = ref === nothing ? max.(maxabs(base), maxabs(arm)) : ref.scale[t]
    S = scale_at(ct, c1[ct])
    # ---- the arms against the reference, CPU against CUDA
    if ref !== nothing
        rec[:d_cpu] = distance(c1[ct], ref.snaps[ct], S, T)
        gpu === nothing || (rec[:d_gpu] = distance(gpu.g1[ct], ref.snaps[ct], S, T))
        gpu === nothing || (rec[:d_splits] = [cuts => worst_of(distance(s, ref.snaps[ct], S, T)) for (cuts, s) in gpu.splits])
    elseif gpu !== nothing
        rec[:d_splits] = [cuts => worst_of(distance(s, c1[ct], S, T)) for (cuts, s) in gpu.splits]
        push!(rec[:notes], "split arms against the CPU run (no reference)")
    end
    if gpu === nothing
        rec[:cc] = missing
    else
        cc = O._rounding_distance(gpu.g1[ct], c1[ct], S, T)
        rec[:cc] = (; (c => getfield(cc, c).ulps for c in COORDS)...)
        lost = [c for c in COORDS if getfield(cc, c).lost + getfield(cc, c).gained > 0]
        isempty(lost) || push!(rec[:notes], "a particle lost on one backend only in " * join(string.(lost), ", "))
    end
    # ---- T3: the envelopes (eager), envT's member runs to the instance's turns (T4 reads them when shared)
    members = [O._rounding_member(base, m) for m in 1:MEMBERS]
    envT_runs = [series(el, CPU, pb, tmain) for pb in members]
    rec[:envT] = maxenv([distance(m[ct], c1[ct], S, T) for m in envT_runs])
    rec[:envX] = nothing
    if ref !== nothing && rec[:ref_ok]
        rec[:envX] = try
            exact(T) do
                maxenv([distance(series(ex.big_el, CPU, widen_rep(pb, BigFloat), ct)[ct], ref.snaps[ct], S, T) for pb in members])
            end
        catch err
            push!(rec[:notes], "envX failed: " * short(err))
            nothing
        end
        # the parameters' column: the literal problem's reference against this one (T instances; reported, not judged)
        if T !== Float64 && el isa Union{ElementSpec,Tuple}
            try
                lit = exact(T) do
                    series(widen_literal(el), CPU, widen_rep(base, BigFloat), ct)[ct]
                end
                rec[:d_literal] = distance(lit, ref.snaps[ct], S, T)
            catch err
                push!(rec[:notes], "no literal reference: " * short(err))
            end
        end
    end
    # ---- T4: the series (none where the task refused its window on the CPU, noted above)
    if !isempty(long_list) && cs !== nothing
        tlong = maximum(long_list)
        gs = gpu === nothing ? nothing : gpu.series
        ref_long = nothing
        if ref !== nothing && rec[:ref_ok]
            ref_long = shared ? ref : try
                exact(T) do
                    O._rounding_reference_series(ex.big_el, base_long, tlong; rng=RNG_POINT)
                end
            catch err
                push!(rec[:notes], "T4's 256-bit series failed: " * short(err))
                nothing
            end
        end
        env_long = shared ? envT_runs : long_runs(() -> [series(el, CPU, O._rounding_member(base_long, m), tlong) for m in 1:MEMBERS], " (envT)")
        rows = Dict{Int,Any}()
        for t in long_list
            Sl = ref_long === nothing ? max.(maxabs(base_long), maxabs(cs[t])) : ref_long.scale[t]
            r = Dict{Symbol,Any}()
            ref_long === nothing || (r[:d_cpu] = nt_ulps(distance(cs[t], ref_long.snaps[t], Sl, T)))
            ref_long === nothing || gs === nothing || (r[:d_gpu] = nt_ulps(distance(gs[t], ref_long.snaps[t], Sl, T)))
            env_long === nothing || (r[:envT] = maxenv([distance(m[t], cs[t], Sl, T) for m in env_long]))
            gs === nothing || (r[:cc] = nt_ulps(distance(gs[t], cs[t], Sl, T)))
            rows[t] = r
        end
        rec[:series] = rows
    end
    # ---- the reader's verdict, on the same instance, turns and N, its CUDA arm the triage's own run (the suite's rule)
    rd = try
        Logging.with_logger(Logging.NullLogger()) do
            O._rounding_read(row.label, el, T; turns=ct, arms=row.arms, n=NPART, runtime_label=row.runtime_label,
                             cuda_series=gpu === nothing ? nothing : (_ -> gpu.g1))
        end
    catch err
        rec[:error] = "the rounding reader threw: " * short(err)
        return rec
    end
    # THE suite's rule, one function (`_rounding_verdict`; the review lead RV-11: this copy of it exempted a declared
    # no-route reason from "the reference did not verify" where the suite's did not)
    verdict = O._rounding_verdict(rd; row_turns=row.turns)
    reasons = verdict.reasons
    rec[:reader] = verdict.green ? "green" : "red"
    rec[:reader_reasons] = reasons
    rec[:reader_named] = rd.named
    rec[:reader_notes] = rd.notes
    rec[:reader_declared] = rd.declared === nothing ? nothing : rd.declared.regime
    rec[:reader_members] = [string(nameof(typeof(op)), " in \"", d.regime, "\"") for (op, d) in rd.members]
    return rec
end

# ----------------------------------------------------------------------------------------------
# The classification
# ----------------------------------------------------------------------------------------------
"""The category of one record (header, THE CATEGORIES AND THE RULE), given its twin in the other
precision (for T1); returns (category, reason, flags)."""
function classify(rec, twin)
    rec[:error] === nothing || return ("?", "not measured: " * rec[:error], String[])
    flags = String[]
    reasons = String[]
    T = rec[:T]
    P = rec[:P1] * rec[:turns]
    has_ref = haskey(rec, :d_cpu)
    dc = has_ref ? nt_ulps(rec[:d_cpu]) : nothing
    dg = has_ref && haskey(rec, :d_gpu) ? nt_ulps(rec[:d_gpu]) : nothing
    X = rec[:envX]
    envT = rec[:envT]
    # E
    E = rec[:E_cpu] || (rec[:E_gpu] !== missing && rec[:E_gpu])
    E && push!(reasons, "E: " * join([s for (s, f) in (("CPU", rec[:E_cpu]), ("CUDA", rec[:E_gpu] === true)) if f], " and ") *
                        " not bitwise against itself")
    # D
    D = false
    if has_ref
        for (arm, d) in (("CPU", rec[:d_cpu]), ("CUDA", get(rec, :d_gpu, nothing)))
            d === nothing && continue
            for c in COORDS
                q = getfield(d, c)
                q.rel >= REL_D && (D = true; push!(reasons, "D: $(arm) $(c) relative error $(fmt(q.rel)) (no digit)"))
                q.lost > 0 && (D = true; push!(reasons, "D: $(arm) $(c) non-finite on $(q.lost) particle(s) the reference keeps"))
            end
        end
    end
    any(n -> startswith(n, "D?"), rec[:notes]) && (D = true; push!(reasons, "D: the 256-bit build refused for range"))
    # T1 and F
    F = false
    t1 = nothing
    if has_ref && twin !== nothing && twin[:error] === nothing && haskey(twin, :d_cpu) && rec[:ref] === twin[:ref]
        r32, r64 = T === Float32 ? (rec, twin) : (twin, rec)
        worst = 1.0
        for (arm, key) in (("CPU", :d_cpu), ("CUDA", :d_gpu))
            (haskey(r32, key) && haskey(r64, key)) || continue
            for c in COORDS
                a, b = getfield(r32[key], c).ulps, getfield(r64[key], c).ulps
                max(a, b) >= T1_FLOOR || continue
                ratio = a / max(b, 0.5)
                abs(log(ratio)) > abs(log(worst)) && (worst = ratio)
                if ratio > T1_WINDOW || ratio < 1 / T1_WINDOW
                    F = true
                    push!(reasons, "F: T1 $(arm) $(c) Float32/Float64 = $(fmt(a))/$(fmt(b)) ulps = $(fmt(ratio))")
                end
            end
        end
        t1 = worst
    end
    rec[:T1] = t1
    # the distances against the conditioning
    cat = "A"
    if has_ref && X !== nothing
        thr = (c -> C_A(P) * max(getfield(X, c), 1.0))
        d = dg === nothing ? dc : nt_max(dc, dg)
        far = [c for c in COORDS if getfield(d, c) > thr(c)]
        Xw = nt_worst(X)
        if !isempty(far)
            c = far[argmax([getfield(d, k) / thr(k) for k in far])]
            one_sided = dg !== nothing && (min(getfield(dc, c), getfield(dg, c)) <= thr(c)) &&
                        max(getfield(dc, c), getfield(dg, c)) > T1_WINDOW * max(min(getfield(dc, c), getfield(dg, c)), 1.0)
            if one_sided
                F = true
                arm = getfield(dc, c) > getfield(dg, c) ? "CPU" : "CUDA"
                push!(reasons, "F: only $(arm) far from exact in $(c): CPU $(fmt(getfield(dc, c))), CUDA $(fmt(getfield(dg, c))) " *
                               "against $(fmt(thr(c))) (a backend-specific term or a second algorithm)")
            elseif getfield(X, c) <= X_C
                cat = "B"
                push!(reasons, "B: $(c) $(fmt(getfield(d, c))) ulps of scale from exact against C_A($(P)) max(envX, 1) = " *
                               "$(fmt(thr(c))) (envX $(fmt(getfield(X, c))))")
            end
        end
        Xw.ulps > X_C && (cat = cat == "B" ? "B" : "C"; push!(reasons, "C: envX $(fmt(Xw.ulps)) in $(Xw.coord) > X_C"))
    elseif rec[:cc] !== missing
        # no reference: CPU-CUDA against G on the T envelope
        cc = rec[:cc]
        far = [c for c in COORDS if getfield(cc, c) > G_RULE * max(getfield(envT, c), 1.0)]
        isempty(far) || push!(reasons, "no ref: CPU-CUDA beyond G max(envT, 1) in " * join(string.(far), ", ") *
                                       " (" * join((fmt(getfield(cc, c)) for c in far), ", ") * " ulps)")
        isempty(far) || (F = true)
    end
    # T4 growth
    if haskey(rec, :series) && length(rec[:long_list]) >= 2
        t0, t1_ = first(rec[:long_list]), last(rec[:long_list])
        s = rec[:series]
        if haskey(s, t0) && haskey(s, t1_) && haskey(s[t1_], :d_cpu) && haskey(s[t0], :d_cpu) && haskey(s[t1_], :envT)
            for c in COORDS
                a0 = max(getfield(s[t0][:d_cpu], c), haskey(s[t0], :d_gpu) ? getfield(s[t0][:d_gpu], c) : 0.0)
                a1 = max(getfield(s[t1_][:d_cpu], c), haskey(s[t1_], :d_gpu) ? getfield(s[t1_][:d_gpu], c) : 0.0)
                e0 = getfield(s[t0][:envT], c)
                e1 = getfield(s[t1_][:envT], c)
                g = a1 / max(a0, 1.0)
                ge = e1 / max(e0, 1.0)
                if g > GROWTH * max(ge, t1_ / t0) && a1 > C_A(rec[:P1] * t1_) * max(e1, 1.0)
                    push!(flags, "growth")
                    push!(reasons, "growth: $(c) from exact x$(fmt(g)) over turns $(t0)->$(t1_) against envT x$(fmt(ge)) " *
                                   "and linear accumulation x$(fmt(t1_ / t0))")
                    break
                end
            end
        end
    end
    letter = E ? "E" : D ? "D" : F ? "F" : cat
    has_ref || (letter *= " (no ref)")
    return (letter, join(reasons, "; "), flags)
end

"""The classifier's self-test: synthetic records of each category must come back as that category."""
function classifier_selftest()
    z = (; (c => 0.0 for c in COORDS)...)
    d(v; c=:px, rel=1e-14, lost=0) = (; (k => (ulps=(k === c ? v : 0.5), max_abs=0.0, rel=(k === c ? rel : 1e-16), scale=1.0,
                                                lost=(k === c ? lost : 0), gained=0) for k in COORDS)...)
    nt(v; c=:px) = (; (k => (k === c ? v : 0.5) for k in COORDS)...)
    base(T; dc, dg, X, E=false) = Dict{Symbol,Any}(:label => "selftest", :error => nothing, :T => T, :notes => String[],
        :d_cpu => dc, :d_gpu => dg, :envX => X, :envT => nt(1.0), :E_cpu => E, :E_gpu => false, :cc => z, :ref => :big256,
        :P1 => 1, :turns => 1)
    cases = [
        ("A", base(Float64; dc=d(30.0), dg=d(40.0), X=nt(1.0)), base(Float32; dc=d(20.0), dg=d(30.0), X=nt(1.0))),
        ("B", base(Float64; dc=d(5000.0), dg=d(4000.0), X=nt(1.0)), base(Float32; dc=d(3000.0), dg=d(3500.0), X=nt(1.0))),
        ("C", base(Float64; dc=d(5000.0), dg=d(4000.0), X=nt(3000.0)), base(Float32; dc=d(3000.0), dg=d(3500.0), X=nt(3000.0))),
        ("D", base(Float32; dc=d(2.0e6; rel=0.5), dg=d(2.0e6; rel=0.5), X=nt(1.0)), base(Float64; dc=d(2.0e6), dg=d(2.0e6), X=nt(1.0))),
        ("E", base(Float64; dc=d(3.0), dg=d(3.0), X=nt(1.0), E=true), base(Float32; dc=d(3.0), dg=d(3.0), X=nt(1.0))),
        ("F", base(Float32; dc=d(4000.0), dg=d(4000.0), X=nt(1.0)), base(Float64; dc=d(9.0), dg=d(9.0), X=nt(1.0))),
        ("F", base(Float64; dc=d(3.0), dg=d(900.0), X=nt(1.0)), base(Float32; dc=d(3.0), dg=d(3.0), X=nt(1.0))),
    ]
    bad = String[]
    for (want, rec, twin) in cases
        got = first(classify(rec, twin))
        got == want || push!(bad, "a synthetic $(want) came back $(got)")
    end
    # C_A(P) leaves its floor on a line: 100 ulps is B at P = 1 x 3 (C_A 64) and A at P = 81 x 3 (C_A 249)
    long(P1) = merge(base(Float64; dc=d(100.0), dg=d(100.0), X=nt(1.0)), Dict{Symbol,Any}(:P1 => P1, :turns => 3))
    first(classify(long(1), nothing)) == "B" || push!(bad, "100 ulps at P = 3 did not come back B")
    first(classify(long(81), nothing)) == "A" || push!(bad, "100 ulps at P = 243 did not come back A")
    return bad
end

# ----------------------------------------------------------------------------------------------
# The run
# ----------------------------------------------------------------------------------------------
"""Every label `names` holds is a label of `labels`, else an error naming the rest (a name that no longer exists is an
error, not a skip)."""
function require_labels(what, names, labels)
    missing_ = sort!([n for n in names if !(n in labels)])
    isempty(missing_) || error("rounding triage: $(what) names an instance `_rounding_instances` does not hold: " *
                               join(repr.(missing_), ", "))
end

function main()
    t_start = time()
    bad = classifier_selftest()
    isempty(bad) || error("rounding triage: the classifier's self-test failed: " * join(bad, "; "))
    println("ROUNDING TRIAGE mode=", MODE, " N=", NPART, " N_LONG=", NLONG, " members=", MEMBERS, " bits=", BITS,
            " threads=", Threads.nthreads(), " gpu=", GPU_OK ? O.CUDA.name(O.CUDA.device()) : "none (" * GPU_REASON * ")",
            " source=", something(pathof(Octopus), "included"), " rng=", RNG_POINT)
    println("constants (Octopus's): G=", G_RULE, " C_A(P)=max(", O._ROUNDING_C_A_FLOOR, ", ", O._ROUNDING_C_A_K, " sqrt(P)) X_C=",
            X_C, " members=", MEMBERS, "; the triage's: REL_D=", REL_D, " T1_WINDOW=", T1_WINDOW, " T1_FLOOR=", T1_FLOOR,
            " GROWTH=", GROWTH, "; metric ", METRIC, "; classifier self-test passed (A, B, C, D, E, F, a one-sided F, C_A(P))")
    if !isempty(RECLASSIFY)
        # the measurements of an earlier run of this version, classified again
        recs = deserialize(RECLASSIFY)
        bad_metric = count(r -> get(r, :metric, nothing) !== METRIC, recs)
        bad_metric == 0 || error("rounding triage: $(bad_metric) of the $(length(recs)) records of $(RECLASSIFY) carry no " *
                                 "`:metric => :$(METRIC)`: written before the rounding reader landed (distances in the " *
                                 "turn-end scale), they cannot be classified under C_A(P); measure again")
        println("reclassifying ", length(recs), " records of ", RECLASSIFY)
        byk = Dict((r[:label], r[:T]) => r for r in recs)
        for r in recs
            r[:category], r[:reason], r[:flags] = classify(r, get(byk, (r[:label], r[:T] === Float64 ? Float32 : Float64), nothing))
        end
        for (j, r) in enumerate(recs)
            print_row(j, r)
        end
        summary(recs)
        isempty(OUT) || write_outputs(recs)
        println("ROUNDING TRIAGE RECLASSIFIED: ", length(recs), " rows")
        return
    end
    t_set = time()
    # The quick mode (the gate's CUDA arm) builds its named rows alone (`labels=`, unit U1b's filter: each row as the
    # whole set builds it, an unknown label refused by name), not the 274 per precision (166 to 203 s of first compile,
    # unit U1c); the full mode builds the whole set and checks every name list against it.
    sets = Dict(T => Logging.with_logger(() -> QUICK ? O._rounding_instances(T; labels=collect(keys(QUICK_SET))) :
                                                O._rounding_instances(T), Logging.NullLogger()) for T in PRECISIONS)
    println("the instance set `_rounding_instances` built in both precisions in ", round(time() - t_set; digits=1), " s")
    labels = String[]
    for T in PRECISIONS, r in sets[T]
        r.label in labels || push!(labels, r.label)
    end
    for T in PRECISIONS
        only_here = setdiff(labels, [r.label for r in sets[T]])
        isempty(only_here) || println("not in the $(T) set (measured in the other precision alone): ", join(only_here, "; "))
    end
    require_labels("QUICK_SET", keys(QUICK_SET), labels)
    QUICK || require_labels("SPLITS", keys(SPLITS), labels)         # full-mode lists: read against the whole set
    QUICK || require_labels("EXTRA_TURNS", keys(EXTRA_TURNS), labels)
    QUICK && (labels = [l for l in labels if haskey(QUICK_SET, l)])
    QUICK && any(r -> r.label in labels && r.arms === :cpu, sets[Float64]) && error("rounding triage: QUICK_SET holds a `:cpu` row")
    isempty(ONLY) || (labels = [l for l in labels if occursin(ONLY, l)])
    println("instances: ", length(labels), " (", join(("$(g) $(count(l -> group_of(l) == g, labels))" for g in GROUPS), ", "),
            "), of ", QUICK ? "the quick set's rows built alone, " : "the set's ", join(("$(length(sets[T])) in $(T)" for T in PRECISIONS), " and "))
    bases = Dict(T => O._contract_default_initial_rep(NPART, T) for T in PRECISIONS)
    bases_long = Dict(T => O._contract_default_initial_rep(NLONG, T) for T in PRECISIONS)
    old_seed, old_method = global_rng_seed(), global_rng_method()
    records = Dict{Tuple{String,DataType},Any}()
    try
        for (j, label) in enumerate(labels)
            here = [T for T in PRECISIONS if any(r -> r.label == label, sets[T])]
            for T in here
                t0 = time()
                rec = measure(only(r for r in sets[T] if r.label == label), T, bases[T], bases_long[T])
                rec[:seconds] = time() - t0
                records[(label, T)] = rec
            end
            for T in here
                rec = records[(label, T)]
                twin = get(records, (label, T === Float64 ? Float32 : Float64), nothing)
                rec[:category], rec[:reason], rec[:flags] = classify(rec, twin)
                print_row(j, rec)
            end
            flush(stdout)
        end
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
    recs = [records[(l, T)] for l in labels for T in PRECISIONS if haskey(records, (l, T))]
    summary(recs)
    isempty(OUT) || write_outputs(recs)
    isempty(OUT) || serialize(joinpath(OUT, "rounding_triage_records.jls"), recs)
    # the verdict
    failures = String[]
    for r in recs
        r[:error] === nothing || push!(failures, "$(r[:label]) [$(r[:T])]: $(r[:error])")
        if r[:ref] === :big256 && !get(r, :ref_ok, false)
            push!(failures, "$(r[:label]) [$(r[:T])]: the 256-bit reference did not verify: $(get(r, :ref_check, "?"))")
        end
        if QUICK && get(QUICK_SET, r[:label], false) && r[:ref] !== :big256
            push!(failures, "$(r[:label]) [$(r[:T])]: a quick instance expected to carry a 256-bit reference has none: " *
                            get(r, :ref_reason, "?"))
        end
    end
    elapsed = time() - t_start
    println("runtime: ", round(elapsed; digits=1), " s after the package load")
    isempty(failures) || error("rounding triage: not every instance measured:\n  " * join(failures, "\n  "))
    counts = Dict{String,Int}()
    for r in recs
        counts[first(r[:category], 1)] = get(counts, first(r[:category], 1), 0) + 1
    end
    println("ROUNDING TRIAGE COMPLETE: ", length(recs), " instance-precision rows classified (",
            join(("$(k) $(counts[k])" for k in sort!(collect(keys(counts)))), ", "), "), every 256-bit reference verified; ",
            "the reader: green ", count(r -> r[:reader] == "green", recs), ", red ", count(r -> r[:reader] == "red", recs))
end

function arm_text(rec, key)
    haskey(rec, key) || return "-"
    w = worst_of(rec[key])
    return "$(fmt(w.ulps)) $(w.coord)"
end
nt_text(nt) = nt === nothing || nt === missing ? "-" : (w = nt_worst(nt); "$(fmt(w.ulps)) $(w.coord)")
reader_text(rec) = get(rec, :reader, "-") * (isempty(get(rec, :reader_named, String[])) ? "" : " ($(length(rec[:reader_named])) named)")
function growth_text(rec)
    haskey(rec, :series) || return "-"
    s = rec[:series]
    l = rec[:long_list]
    (haskey(s, first(l)) && haskey(s, last(l))) || return "-"
    a0 = haskey(s[first(l)], :d_cpu) ? nt_worst(s[first(l)][:d_cpu]).ulps : NaN
    a1 = haskey(s[last(l)], :d_cpu) ? nt_worst(s[last(l)][:d_cpu]).ulps : NaN
    e0 = haskey(s[first(l)], :envT) ? nt_worst(s[first(l)][:envT]).ulps : NaN
    e1 = haskey(s[last(l)], :envT) ? nt_worst(s[last(l)][:envT]).ulps : NaN
    return "d $(fmt(a0))->$(fmt(a1)), envT $(fmt(e0))->$(fmt(e1)) ($(first(l))->$(last(l)))"
end
function note_text(rec)
    parts = copy(rec[:notes])
    rec[:ref] === :none && push!(parts, "no 256-bit reference: " * get(rec, :ref_reason, "?"))
    haskey(rec, :d_literal) && push!(parts, "parameters' rounding (literal reference from this one): " * arm_text(rec, :d_literal))
    haskey(rec, :ref_ok) && !rec[:ref_ok] && push!(parts, "REFERENCE: " * rec[:ref_check])
    haskey(rec, :d_splits) && !isempty(rec[:d_splits]) &&
        push!(parts, "splits " * join(("cut $(c): $(fmt(w.ulps)) $(w.coord)" for (c, w) in rec[:d_splits]), ", "))
    get(rec, :reader_declared, nothing) === nothing || push!(parts, "declared: \"$(rec[:reader_declared])\"")
    isempty(get(rec, :reader_members, String[])) || push!(parts, "declared members: " * join(rec[:reader_members], "; "))
    isempty(get(rec, :reader_reasons, String[])) || push!(parts, "READER RED: " * first(rec[:reader_reasons]) *
        (length(rec[:reader_reasons]) > 1 ? " (+$(length(rec[:reader_reasons]) - 1) more)" : ""))
    isempty(rec[:reason]) || push!(parts, rec[:reason])
    return join(parts, "; ")
end
function print_row(j, rec)
    rec[:error] === nothing || (println(@sprintf("%3d %-62s %-7s ERROR %s", j, first(rec[:label], 62), rec[:T], rec[:error])); return)
    println(@sprintf("%3d %-62s %-7s t=%d P=%d C_A=%s cpu=%s gpu=%s cc=%s envT=%s envX=%s T1=%s -> %s  reader %s  (%.1f s)",
                     j, first(rec[:label], 62), rec[:T], rec[:turns], rec[:P1] * rec[:turns], fmt(C_A(rec[:P1] * rec[:turns])),
                     arm_text(rec, :d_cpu), arm_text(rec, :d_gpu), nt_text(rec[:cc]), nt_text(rec[:envT]), nt_text(rec[:envX]),
                     rec[:T1] === nothing ? "-" : fmt(rec[:T1]), rec[:category] * (isempty(rec[:flags]) ? "" : " +" * join(rec[:flags], "+")),
                     reader_text(rec), rec[:seconds]))
    isempty(rec[:reason]) || println("      ", rec[:reason])
    haskey(rec, :ref_check) && println("      CHECK ", rec[:ref_check])   # the reference's verification, its numbers
    foreach(v -> println("      READER RED ", v), get(rec, :reader_reasons, String[]))
    foreach(v -> println("      READER NAMED ", v), get(rec, :reader_named, String[]))
end

function summary(recs)
    println("\nSUMMARY")
    for T in PRECISIONS
        rs = [r for r in recs if r[:T] === T]
        counts = Dict{String,Int}()
        for r in rs
            counts[r[:category]] = get(counts, r[:category], 0) + 1
        end
        println("  ", T, ": ", join(("$(k) $(counts[k])" for k in sort!(collect(keys(counts)))), ", "),
                "; the reader: green ", count(r -> get(r, :reader, "") == "green", rs), ", red ", count(r -> get(r, :reader, "") == "red", rs),
                ", not read ", count(r -> !haskey(r, :reader), rs))
    end
    println("  generic-bound data (the A rows with a 256-bit reference or none, every turn count measured; a point ",
            "whose envT exceeds X_C is sensitive at that turn count (C there) and left out, counted; per precision and turn ",
            "count: largest envT, largest CPU-CUDA, largest CPU-CUDA / max(envT, 1) and its instance):")
    points(r) = begin
        pts = Tuple{Int,Any,Any}[]
        r[:cc] === missing || push!(pts, (r[:turns], r[:cc], r[:envT]))
        if haskey(r, :series)
            for (t, row) in r[:series]
                (haskey(row, :cc) && haskey(row, :envT)) && push!(pts, (t, row[:cc], row[:envT]))
            end
        end
        pts
    end
    for T in PRECISIONS
        rows = Dict{Int,Any}()
        for r in recs
            (r[:T] === T && r[:error] === nothing && startswith(r[:category], "A")) || continue
            for (t, cc, env) in points(r)
                v = get!(rows, t, Any[0.0, 0.0, 0.0, "", 0, 0])
                if nt_worst(env).ulps > X_C
                    v[6] += 1
                    continue
                end
                v[5] += 1
                v[1] = max(v[1], nt_worst(env).ulps)
                v[2] = max(v[2], nt_worst(cc).ulps)
                q = maximum(getfield(cc, c) / max(getfield(env, c), 1.0) for c in COORDS)
                q > v[3] && (v[3] = q; v[4] = r[:label])
            end
        end
        for t in sort!(collect(keys(rows)))
            v = rows[t]
            println(@sprintf("    %-8s turns %-4d points %-4d (left out %d) envT %-10s CPU-CUDA %-10s ratio %-6s (%s)",
                             T, t, v[5], v[6], fmt(v[1]), fmt(v[2]), fmt(v[3]), v[4]))
        end
    end
    # G (the adopted rule) read directly on those points: how many it holds, and the rest by name
    for T in PRECISIONS
        n = 0
        beyond = Tuple{Float64,String}[]
        for r in recs
            (r[:T] === T && r[:error] === nothing && startswith(r[:category], "A")) || continue
            for (t, cc, env) in points(r)
                nt_worst(env).ulps > X_C && continue
                n += 1
                q = maximum(getfield(cc, c) / max(getfield(env, c), 1.0) for c in COORDS)
                q > G_RULE && push!(beyond, (q, "$(r[:label]) at $(t)"))
            end
        end
        sort!(beyond; rev=true)
        println("    ", T, ": CPU-CUDA within G = ", Int(G_RULE), " x max(envT, 1) at ", n - length(beyond), " of ", n,
                " points; beyond: ", join(("$(l) ($(fmt(q)))" for (q, l) in beyond), "; "))
    end
    # the distribution the policy's 64 was placed from (2026-12-08): d / max(envX, 1) over every row with a reference
    hist = Dict{Int,Int}()
    close = Tuple{Float64,String}[]
    for r in recs
        (r[:error] === nothing && r[:ref] === :big256 && haskey(r, :d_cpu) && r[:envX] !== nothing) || continue
        d = haskey(r, :d_gpu) ? nt_max(nt_ulps(r[:d_cpu]), nt_ulps(r[:d_gpu])) : nt_ulps(r[:d_cpu])
        q = maximum(getfield(d, c) / max(getfield(r[:envX], c), 1.0) for c in COORDS)
        b = q <= 1 ? 0 : ceil(Int, log2(q))
        hist[b] = get(hist, b, 0) + 1
        startswith(r[:category], "A") && push!(close, (q / C_A(r[:P1] * r[:turns]), "$(r[:label]) [$(r[:T])]"))
    end
    println("  d / max(envX, 1) over the rows with a 256-bit reference (both precisions; bin <= 2^k: rows): ",
            join(("2^$(k): $(hist[k])" for k in sort!(collect(keys(hist)))), ", "))
    println("  the A rows closest to C_A(P) (d / (C_A(P) max(envX, 1)), the eight largest):")
    for (q, l) in first(sort!(close; rev=true), 8)
        println("    ", fmt(q), "  ", l)
    end
    println("  B, D, F and growth (the design signals; a declared instance's B is its declaration's, named beside it):")
    for r in recs
        r[:error] === nothing || continue
        (first(r[:category], 1) in ("B", "D", "F") || !isempty(r[:flags])) || continue
        println("    ", r[:category], isempty(r[:flags]) ? "" : " +" * join(r[:flags], "+"), "  ", r[:label], " [", r[:T], "]: ",
                r[:reason], get(r, :reader_declared, nothing) === nothing ? "" : " (declared: \"$(r[:reader_declared])\")")
    end
    println("  the reader's red rows:")
    for r in recs
        get(r, :reader, "") == "red" || continue
        println("    ", r[:label], " [", r[:T], "]: ", join(r[:reader_reasons], " | "))
    end
    println("  no 256-bit reference:")
    for r in recs
        (r[:error] === nothing && r[:ref] !== :big256) || continue
        println("    ", r[:label], " [", r[:T], "]: ", get(r, :ref_reason, "?"))
    end
end

function write_outputs(recs)
    mkpath(OUT)
    md = joinpath(OUT, "rounding_triage_table.md")
    open(md, "w") do io
        println(io, "# Rounding triage table (validation/rounding_triage.jl, mode ", MODE, ")\n")
        if isempty(RECLASSIFY)
            println(io, "N = ", NPART, ", N_LONG = ", NLONG, ", ", MEMBERS, " envelope members, ", BITS, "-bit reference; source ",
                    something(pathof(Octopus), "included"), "; device ", GPU_OK ? O.CUDA.name(O.CUDA.device()) : "none", ".")
        else
            println(io, "Classified again from ", RECLASSIFY, ": the particle counts, the device and the source are those of ",
                    "the run that wrote it.")
        end
        println(io, "Distances in ulps of the coordinate's element-boundary scale in the row's precision, the worst coordinate ",
                "named; P the element specs times the turns, C_A(P) = max(64, 16 sqrt(P)); the rule and the constants are the ",
                "script's header; the reader column the rounding reader's verdict by the suite's rule.\n")
        println(io, "| label | kind | T | turns | P | C_A(P) | CPU from exact | CUDA from exact | CPU-CUDA | envT | envX | T1 | growth | category | reader | note |")
        println(io, "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
        cell(s) = replace(s, "|" => "\\|")
        for r in recs
            if r[:error] !== nothing
                println(io, "| ", cell(r[:label]), " | ", cell(r[:kind]), " | ", r[:T], " | | | | | | | | | | | ? | | ", cell(r[:error]), " |")
                continue
            end
            P = r[:P1] * r[:turns]
            println(io, "| ", cell(r[:label]), " | ", cell(r[:kind]), " | ", r[:T], " | ", r[:turns], " | ", P, " | ", fmt(C_A(P)),
                    " | ", arm_text(r, :d_cpu), " | ", arm_text(r, :d_gpu), " | ", nt_text(r[:cc]), " | ", nt_text(r[:envT]),
                    " | ", nt_text(r[:envX]), " | ", r[:T1] === nothing ? "-" : fmt(r[:T1]), " | ", growth_text(r), " | ",
                    r[:category], isempty(r[:flags]) ? "" : " +" * join(r[:flags], "+"), " | ", reader_text(r), " | ",
                    cell(note_text(r)), " |")
        end
    end
    tsv = joinpath(OUT, "rounding_triage.tsv")
    open(tsv, "w") do io
        println(io, join(["label", "group", "kind", "precision", "turns", "quantity", "x", "px", "y", "py", "z", "pz",
                          "category", "C_A", "reference", "reader"], '\t'))
        for r in recs
            r[:error] === nothing || continue
            tail(t) = [r[:category], fmt(C_A(r[:P1] * t)), string(r[:ref]), get(r, :reader, "-")]
            line(t, q, nt) = println(io, join([r[:label], r[:group], r[:kind], string(r[:T]), string(t), q,
                                               (string(getfield(nt, c)) for c in COORDS)..., tail(t)...], '\t'))
            text(q, s) = println(io, join([r[:label], r[:group], r[:kind], string(r[:T]), string(r[:turns]), q,
                                           replace(s, '\t' => ' '), "", "", "", "", "", tail(r[:turns])...], '\t'))
            haskey(r, :d_cpu) && line(r[:turns], "cpu_from_exact_ulps", nt_ulps(r[:d_cpu]))
            haskey(r, :d_literal) && line(r[:turns], "literal_reference_from_exact_ulps", nt_ulps(r[:d_literal]))
            haskey(r, :d_gpu) && line(r[:turns], "cuda_from_exact_ulps", nt_ulps(r[:d_gpu]))
            haskey(r, :d_cpu) && line(r[:turns], "cpu_from_exact_rel", (; (c => getfield(r[:d_cpu], c).rel for c in COORDS)...))
            haskey(r, :d_cpu) && line(r[:turns], "element_boundary_scale", (; (c => getfield(r[:d_cpu], c).scale for c in COORDS)...))
            r[:cc] === missing || line(r[:turns], "cpu_cuda_ulps", r[:cc])
            line(r[:turns], "envT_ulps", r[:envT])
            r[:envX] === nothing || line(r[:turns], "envX_ulps", r[:envX])
            if haskey(r, :series)
                for t in sort!(collect(keys(r[:series])))
                    row = r[:series][t]
                    haskey(row, :d_cpu) && line(t, "series_cpu_from_exact_ulps", row[:d_cpu])
                    haskey(row, :d_gpu) && line(t, "series_cuda_from_exact_ulps", row[:d_gpu])
                    haskey(row, :envT) && line(t, "series_envT_ulps", row[:envT])
                    haskey(row, :cc) && line(t, "series_cpu_cuda_ulps", row[:cc])
                end
            end
            haskey(r, :ref_check) && text("reference_check", r[:ref_check])
            foreach(s -> text("reader_violation", s), get(r, :reader_reasons, String[]))
            foreach(s -> text("reader_named", s), get(r, :reader_named, String[]))
        end
    end
    println("wrote ", md, " and ", tsv)
end

main()
