if !isdefined(Main, :Octopus)
    include(joinpath(@__DIR__, "..", "src", "Octopus.jl"))
end
using .Octopus
using Printf
using Random
using Serialization

#=
The rounding triage (the owner's rounding direction of 2026-12-08; docs/todo.md,
"Rounding triage: few-ulp divergences against design signals"): sort every
cross-backend disagreement Octopus declares into the owner's categories A to F,
with numbers, judging each backend against an EXACT evaluation (256-bit
BigFloat) and against the problem's own conditioning, never against the other
backend. It measures; it changes no kernel and no class.

Run from the project root (the GPU is used when visible; the full mode is the
study, the quick mode the gate's CUDA arm):

    julia --project=. --threads=8 validation/rounding_triage.jl
    OCTOPUS_TRIAGE_MODE=quick OCTOPUS_REQUIRE_GPU_CONTRACT=1 julia --project=. --threads=4 validation/rounding_triage.jl

Environment variables (defaults in brackets):

    OCTOPUS_TRIAGE_MODE    [full]   `full` (every instance below, T4 to 100 turns) or
                                    `quick` (a few instances per category, 1 and the
                                    class's turns, the `suite` count of particles)
    OCTOPUS_TRIAGE_OUT     []       a directory: the full table (markdown) and the TSV
                                    of every coordinate are written there
                                    (rounding_triage_table.md, rounding_triage.tsv);
                                    empty: printed only
    OCTOPUS_TRIAGE_N       [gate in full, suite in quick] particles of the class-turn
                                    measurement: a count or a reader name resolved by
                                    `Octopus._cross_backend_particles` (gate = 2000)
    OCTOPUS_TRIAGE_N_LONG  [suite]  particles of the T4 turn series (suite = 400)
    OCTOPUS_TRIAGE_ONLY    []       a substring: only the instances whose label holds it
    OCTOPUS_TRIAGE_GPU_LOCK []      a lock file (flock) the script holds around each
                                    instance's CUDA work and releases for the CPU and
                                    256-bit work, so a shared GPU is not held for hours
    OCTOPUS_TRIAGE_RECLASSIFY []    the records file a run wrote beside its table
                                    (rounding_triage_records.jls): classify those
                                    measurements again under this script's constants,
                                    measuring nothing (Julia's Serialization: read it
                                    with the Julia version that wrote it)
    OCTOPUS_REQUIRE_GPU_CONTRACT=1  a missing CUDA device is an error (the gate's arm)

GATE-CUDA-ARM: env OCTOPUS_TRIAGE_MODE=quick OCTOPUS_REQUIRE_GPU_CONTRACT=1 ; verdict "ROUNDING TRIAGE COMPLETE"

WHAT IS MEASURED, per instance and precision T (Float64, Float32; every element
built in T, `_cross_backend_in_precision`), on the first N particles of
`_contract_default_initial_rep(N, T)` drawn at `_cross_backend_point_rng()`:

- T2, the exact reference: the T instance and the T beam widened to BigFloat at
  256 bits (`Octopus._cross_backend_exact_reference(el, T)`, the one builder in
  src/: every stored parameter rounded through T, then widened exactly, so the
  reference solves the arm's problem, every derived constant recomputed in 256
  bits; a runtime row of the regime table by its own builder) and tracked on
  the CPU through the same protocol (`_cross_backend_track!`), build and run
  inside `Octopus._with_exact_reference(T)` (the draw seam: a drawing element
  draws the arm's numbers, widened exactly). Checked three ways that it really
  ran in 256 bits: every float leaf of the compiled line is a BigFloat; a
  2^-180 relative change of the inputs moves the output by an amount below
  2^-100 (a narrowed data path moves it by 0 or by >= 2^-53); and on 16
  particles a 512-bit run (the reference rebuilt from the T instance at 512
  bits) agrees to below 2^-100 of each coordinate's scale. Every instance has
  a route since 2026-12-11 (the rounding simplification batch, unit U2: the
  strong beams, the drawing kinds, the turn-table cavity, the runtime rows and
  the particle-tune map, the seams in src/); there is no fallback: a build that
  fails is an error by name, unless the kind declares why it has none
  (`Octopus._no_exact_route`; no kind does), when the row records "no 256-bit
  reference: declared: <the reason>". Until then the strong beams, the drawing
  rows and the runtime rows had none, and a Float32 row was judged against a
  Float64 proxy.
- The parameters' column (Float32 rows of a spec or a line): the distance of
  the LITERAL problem's reference (the stored Float64 literals widened, the
  reference until 2026-12-11) from the T problem's, in ulps of scale in T: the
  rounding of the literals to Float32, the physics of choosing Float32 (the
  owner's question 11), reported in the note column and the TSV
  (`literal_reference_from_exact_ulps`), never judged. Absent where the
  literal problem has no 256-bit build (a turn table or a rule kept in T).
- The arms: CPU and CUDA (`_contract_policy`), each arm's distance from the
  reference per coordinate in ulps of the coordinate's scale in T (scale = max
  |reference| over the particles finite on both; the class metric of
  `_cross_backend_agreement`, scale from the reference), and CPU against CUDA
  directly by `_cross_backend_agreement` (the class's own quantity), beside the
  class and its bound in T (`_tracked_rounding_class`, `_cross_backend_bound`).
  Where a coordinate's scale collapses (output scale below 1/8 of the input's)
  the distance is also given in ulps of max(input scale, output scale) (the
  zero-crossing rule of docs/experiences.md, "An exact kernel breaks the pins").
- T3, the envelopes: 8 members, each input coordinate of each particle moved to
  its next or previous float in T (a fixed seed per member). envT: the members
  tracked on the CPU in T, the largest distance from the unperturbed CPU run (the
  brief's T3: the problem's sensitivity AT that precision, including the
  kernel's own rounding of a perturbed input). envX: the same perturbed T inputs
  tracked EXACTLY (256 bits), the largest distance from the exact reference:
  the exact map's own conditioning, with no kernel rounding in it. Both in ulps
  of the reference's scale in T. The classification reads envX: a cancellation
  amplifies the kernel's rounding of a perturbed input as much as that of the
  unperturbed one, so envT is large wherever an arm is far from exact and would
  read a formula's cancellation as sensitive physics; envX does not see the
  kernel at all. envT is kept for T4 and for the generic bound (CPU against CUDA
  against the envelope, the owner's proposal).
- E: CPU twice and CUDA twice at the class's turns, bitwise or not.
- T1, precision scaling: per arm and coordinate, the Float32 distance from exact
  over the Float64 distance, each in its own ulps (rounding gives a ratio of
  order one; a dropped term or a Float32-only defect a ratio far above). The
  table prints the ratio furthest from one over the coordinates where the larger
  distance reaches T1_FLOOR, and 1 where none does (both rounding-small).
- T4, turn growth: the distances from exact, envT and CPU-CUDA at 1, the class's
  turns, 10 and 100 turns (one `execute!` of one turn after another on one task,
  the same protocol on every arm) on the first N_LONG particles.

THE CATEGORIES AND THE RULE (per instance and precision; the worst coordinate
decides, every coordinate is in the TSV). d = the larger of the CPU and CUDA
distances from exact, X = envX, both in ulps of scale at the class's turns:

    E  a backend not bitwise against itself.
    D  an arm with a relative error >= REL_D (0.1: no digit) on a coordinate, a
       particle non-finite on an arm and finite in the reference, or an instance
       whose 256-bit build or run overflows or is refused for range.
    F  T1 outside [1/T1_WINDOW, T1_WINDOW] (16) on a coordinate where the larger
       of the two distances is at least T1_FLOOR (8) ulps; or one backend far
       (d > C_A max(X, 1)) while the other is within C_A max(X, 1) and the two
       differ by more than T1_WINDOW times (a backend-specific term: a logic
       difference or a second algorithm; the note says which arm).
    B  d > C_A max(X, 1) while X <= X_C: an arm far from exact on a problem the
       exact map is insensitive to (a cancellation); the coordinate is named.
    C  X > X_C (the exact map amplifies a 1-ulp input change by more than X_C
       ulps of scale): sensitive physics, judged by observables, not ulps.
    A  otherwise: every arm within C_A max(X, 1) of exact, CPU-CUDA with it. The
       T4 series flags "growth" (a design signal, listed beside B) where an arm's
       distance from exact grows from 1 to the last turn count more than GROWTH
       times faster than both envT's growth and linear accumulation (one turn's
       rounding added every turn: a running sum such as z through a drift adds
       its rounding each turn while envT, whose members share that rounding,
       stays flat) and ends above C_A max(envT, 1).
    No 256-bit reference (a kind declaring `_no_exact_route` only): classed
    from E, T3 (envT) and CPU-CUDA (against C_A max(envT, 1)), and marked
    "no ref".
    An instance that DRAWS random numbers (its CPU output moves when the global
    RNG's seed does: the radiation element's excitation, a white-noise rule) is
    judged against its reference like any other: the reference consumes the
    arm's draws (the draw seam), so its distance holds the kernel's arithmetic,
    not the draw's rounding. Until 2026-12-11 such a row was classed without a
    reference and marked "draws" (the Float32 radiation element read 92 ulps of
    pz from a Float64 proxy drawing its own numbers, a draw, not a
    cancellation); the note column still says "draws random numbers".

The constants (stated with why; the measured distribution that placed them is
printed in the summary):

    C_A = 64      placed from the pilot run's distribution of d / max(envX, 1)
                  over every instance with a 256-bit reference (2026-12-08, the
                  summary prints it): there is no empty gap, but every row up to
                  50 is an accumulation of many ordinary roundings (the six
                  lattice cells, 3 turns of 7 to 20 elements, 18 to 47; a curved
                  drift turning 0.5 rad per pass 42; a bend 0.75 rad per body
                  step 24), while every row above 64 has a named cancellation
                  (the solenoid near pi per step and damping inside a map, 70 to
                  140; a pitched or rolled frame 370 to 830; the R1-1 lens
                  composition 664; the drift-kick split 2070; a bend turning a
                  quarter or a half turn per pass 5600 to 13700; a weak bend's
                  z 3e3 to 1.9e6). 64 is the power of two between; the owner's
                  generic CPU-CUDA rule (four times the envelope) is a separate
                  number, read from the generic-bound data below.
    X_C = 1024    ten bits lost to the problem itself (1-ulp inputs moving the
                  exact output by 2^10 ulps of scale) before a result is called
                  sensitive physics.
    REL_D = 0.1   "no digit" in Float32 (a relative error of order one).
    T1_WINDOW = 16, T1_FLOOR = 8   the brief's "within about 16 either way", over
                  distances large enough that a ratio is not quantization noise.
    GROWTH = 4    the owner's factor for the generic bound.

THE GENERIC BOUND DATA (the owner's proposal: four times the envelope per
precision and turn count): for the A rows, per precision and turn count, the
largest envT, the largest CPU-CUDA and the largest ratio of CPU-CUDA to max(envT,
1) are printed and written.

THE INSTANCES: every registered kind (`ELEMENT_META_BY_KIND`) at its class
point (`_example_measurement_point`, a stored kernel inside its owner as one
slice), every row of `_cross_backend_regime_instances(T)` in both precisions, the
new registry examples of the kinds whose class point is frozen
(`_FROZEN_EXAMPLE_POINTS`: does the class hold there?), and the backlog of the
todo row, each named "backlog: ...": weak bends (1e-5, 1e-7, 1e-9 rad), the
drift-kick body, boosts beyond 0.05 rad, faces beyond 0.5 rad, the exact fringe at
large FINT*HGAP, faced magnets with a tilt and the patch (the plain radicands of
`_patch_map` and `_rot_xz`), the solenoid|patch|drift and the mixed-context lines
with their CUDA split arms (`SegmentCuts`), and case L (the BBSCL ring at 8 cells,
`_cuda_split_point_lines`) at 1 and 20 turns.

THE GATE'S CUDA ARM: the quick mode (`QUICK_SET`: the drift at its class point,
the faced bend and the SuperKEKB boost rows (A), the 1e-9 rad bend (B), the
registry strong beam (its 256-bit route since 2026-12-11); the
suite's 400 particles; 1 and the class's turns; measured runtime in validation/README.md)
runs there. Its verdict line is printed when every instance measured, every
256-bit reference expected of a quick instance ran and verified, and the
classifier's self-test (synthetic records of each category) passed; any other
outcome exits 1. A category is a finding, never a failure: a new B is a todo
row, not a red gate.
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
const MEMBERS = 8
const C_A = 64.0
const X_C = 1024.0
const REL_D = 0.1
const T1_WINDOW = 16.0
const T1_FLOOR = 8.0
const GROWTH = 4.0
const COORDS = O._COORDINATE_NAMES
const PRECISIONS = O._CROSS_BACKEND_POINT_PRECISIONS
const RNG_POINT = O._cross_backend_point_rng()
const CPU = O._contract_policy(CPUThreadsBackend)
const GPU_OK, GPU_REASON = O._contract_backends_available(CUDABackend)
O._require_gpu_contract() && !GPU_OK && error("rounding triage: the CUDA arm was required but is unavailable: $(GPU_REASON)")
const GPU = GPU_OK ? O._contract_policy(CUDABackend) : nothing
setprecision(BigFloat, BITS)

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

host(rep) = Phase6DRep((Array(a) for a in coordinate_arrays(rep))...)
prefix(rep, n) = Phase6DRep((a[1:n] for a in coordinate_arrays(rep))...)
widen_rep(rep, ::Type{W}) where {W} = Phase6DRep((W.(a) for a in coordinate_arrays(rep))...)
to_backend(rep, policy) = policy isa CUDAExecutionPolicy ?
    Phase6DRep((O.CUDA.CuArray(copy(a)) for a in coordinate_arrays(rep))...) :
    Phase6DRep((copy(a) for a in coordinate_arrays(rep))...)

"""The beam of member `m` of an envelope: each coordinate of each particle moved to its next or
previous float in its own type, the sign drawn from a fixed seed per member."""
function perturbed(rep, m::Int)
    rng = Random.Xoshiro(0x0074726961676500 + UInt64(m))
    return Phase6DRep((map(v -> rand(rng, Bool) ? nextfloat(v) : prevfloat(v), a) for a in coordinate_arrays(rep))...)
end

"""The stored kernel of a kind tracked inside its owner as one slice (the class testset's rule,
derived from `ElementMeta.stored_kernel_of`)."""
as_line_element(kind::Symbol, spec) = let owner = O.ELEMENT_META_BY_KIND[kind].stored_kernel_of
    owner === nothing ? spec :
    owner === :gaussian_strong_beam ? GaussianStrongBeamSpec(; thin=spec, ns=1) :
    error("a stored kernel of :$(owner): teach the rounding triage its owner")
end

"""The 256-bit reference of an instance built in `T`: `Octopus._cross_backend_exact_reference` (every stored
parameter rounded through `T`, then widened exactly; a runtime row through its own builder, by its label), the
one builder in src/. Build it, and track it, inside `exact(T)` (the draw seam)."""
widen_big(el, ::Type{T}; label=nothing) where {T} = O._cross_backend_exact_reference(el, T; label=label)
"""`f()` with the 256-bit reference's draw seam set to the arm's type `T` (`Octopus._with_exact_reference`)."""
exact(f, ::Type{T}) where {T} = O._with_exact_reference(f, T)

"""The LITERAL widening of a spec instance built in `T` (the numeric type BigFloat stored, the stored Float64 literals
kept: the reference until 2026-12-11), for the parameters' column only: the distance between the literal problem's
reference and the T problem's is the rounding of the literals to `T`, the physics of choosing `T`, reported and not
judged (the owner's question 11 of the rounding simplification batch). Throws where the literal problem has no
256-bit build (a turn table or a rule kept in `T`)."""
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


"""Every float leaf type of a compiled line (for the 256-bit check), with one path per type."""
function float_leaves!(acc::Dict{DataType,String}, x, path::String, depth::Int=0)
    depth > 14 && return acc
    if x isa AbstractFloat
        haskey(acc, typeof(x)) || (acc[typeof(x)] = path)
    elseif x isa AbstractArray{<:AbstractFloat}
        haskey(acc, eltype(x)) || (acc[eltype(x)] = path)
    elseif x isa Union{Tuple,NamedTuple,AbstractArray}
        for (i, v) in pairs(x)
            float_leaves!(acc, v, path * "[$(i)]", depth + 1)
        end
    elseif isstructtype(typeof(x)) && !(x isa Union{Module,Function,DataType,Symbol,AbstractString,Task,IO})
        for f in fieldnames(typeof(x))
            isdefined(x, f) && float_leaves!(acc, getfield(x, f), path * "." * string(f), depth + 1)
        end
    end
    return acc
end
compiled_line(el) = el isa O.AbstractTrackOp ? el :
    O._physics_line(O._runtime_entries(TrackingTask(el isa Tuple ? el : (el,))))

"""Track a copy of `rep` through `el` for `turns` turns by the class protocol; host arrays back."""
function tracked(el, policy, rep, turns; seed=RNG_POINT.seed)
    r = to_backend(rep, policy)
    set_global_rng!(seed=seed, method=RNG_POINT.method)
    O._cross_backend_track!(r, el, policy, turns)
    return host(r)
end

"""The T4 series: one turn at a time on one task (or `track!` for a runtime op), snapshots at `turn_list`."""
function series(el, policy, rep, turn_list)
    r = to_backend(rep, policy)
    set_global_rng!(seed=RNG_POINT.seed, method=RNG_POINT.method)
    snaps = Dict{Int,Any}()
    step! = if el isa O.AbstractTrackOp
        () -> track!(r, (el,), 1; policy=policy)
    else
        task = TrackingTask(el isa Tuple ? el : (el,); policy=policy, loss_report=false)
        () -> execute!(task, r; turns=1)
    end
    for t in 1:maximum(turn_list)
        step!()
        t in turn_list && (snaps[t] = host(r))
    end
    return snaps
end

"""Per coordinate: the largest distance of `arm` from `ref` over particles finite on both, in ulps
of the reference's scale in `T` (`ulps`), relative to that scale (`rel`), in ulps of max(input
scale, output scale) (`io`), the scales, and the particles non-finite on one side only."""
function distance(arm, ref, inp, ::Type{T}; scale_from=ref) where {T}
    rows = Any[]
    for (k, name) in enumerate(COORDS)
        a = coordinate_arrays(arm)[k]
        r = coordinate_arrays(ref)[k]
        s = coordinate_arrays(scale_from)[k]
        x0 = coordinate_arrays(inp)[k]
        dmax = 0.0
        scale = 0.0
        sin_ = 0.0
        lost = 0
        gained = 0
        for i in eachindex(a)
            fa, fr = isfinite(a[i]), isfinite(r[i])
            if !(fa && fr)
                fr && !fa && (lost += 1)
                fa && !fr && (gained += 1)
                continue
            end
            d = r[i] isa BigFloat || a[i] isa BigFloat ? Float64(abs(big(a[i]) - big(r[i]))) :
                abs(Float64(a[i]) - Float64(r[i]))
            dmax = max(dmax, d)
            isfinite(s[i]) && (scale = max(scale, abs(Float64(s[i]))))
            sin_ = max(sin_, abs(Float64(x0[i])))
        end
        ulp(v) = Float64(eps(T(v)))
        ulps = scale == 0 ? (dmax == 0 ? 0.0 : Inf) : dmax / ulp(scale)
        io = max(scale, sin_) == 0 ? (dmax == 0 ? 0.0 : Inf) : dmax / ulp(max(scale, sin_))
        push!(rows, name => (ulps=ulps, rel=scale == 0 ? (dmax == 0 ? 0.0 : Inf) : dmax / scale, io=io,
                             scale=scale, in_scale=sin_, lost=lost, gained=gained))
    end
    return (; rows...)
end
worst_of(dist) = begin
    k = argmax([getfield(dist, c).ulps for c in COORDS])
    (coord=COORDS[k], ulps=getfield(dist, COORDS[k]).ulps)
end
cc_ulps(agreement) = (; (c => (getfield(agreement, c).bitwise ? 0.0 : getfield(agreement, c).ulps_of_scale) for c in COORDS)...)
bitwise_all(agreement) = all(getfield(agreement, c).bitwise for c in COORDS)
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

# ----------------------------------------------------------------------------------------------
# The instances
# ----------------------------------------------------------------------------------------------
struct Instance
    label::String
    group::String
    kind::String
    build::Function            # T -> the instance in T
    bigbuild::Function         # (el_T, T) -> the instance in BigFloat (throws with the reason when none)
    long_turns::Vector{Int}    # extra turn counts of the T4 series beyond 1, the class's, 10, 100
    splits::Vector{Vector{Int}}   # CUDA SegmentCuts arms of a line
end
Instance(label, group, kind, build; bigbuild=(el, T) -> widen_big(el, T), long_turns=Int[], splits=Vector{Int}[]) =
    Instance(label, group, kind, build, bigbuild, long_turns, splits)
kind_of(el) = el isa ElementSpec ? string(O.kind(el)) : el isa Tuple ? "line ($(length(el)))" : string(nameof(typeof(el)))

const REGIME = Dict{DataType,Any}()
regime_rows(::Type{T}) where {T} = get!(() -> O._cross_backend_regime_instances(T), REGIME, T)
regime_row(T, label) = only(r for r in regime_rows(T) if r.label == label)
P(spec) = T -> O._cross_backend_in_precision(spec, T)

function all_instances()
    list = Instance[]
    kinds = sort!(collect(keys(O.ELEMENT_META_BY_KIND)))
    for k in kinds
        push!(list, Instance(string(k), "kind", string(k), P(as_line_element(k, O._example_measurement_point(k)))))
    end
    for k in sort!(collect(keys(O._FROZEN_EXAMPLE_POINTS)))
        push!(list, Instance("new example: $(k)", "new example", string(k),
                             P(as_line_element(k, O.ELEMENT_META_BY_KIND[k].example))))
    end
    for row in regime_rows(Float64)
        label = row.label
        push!(list, Instance(label, "regime", kind_of(row.element), T -> regime_row(T, label).element;
                             bigbuild=(el, T) -> widen_big(el, T; label=label)))
    end
    B(label, spec; kw...) = push!(list, Instance("backlog: " * label, "backlog", kind_of(spec), P(spec); kw...))
    for a in (1.0e-5, 1.0e-7, 1.0e-9)
        B("sbend angle $(a), L 0.5 (z through dphi / b0)", SBendSpec(L=0.5, angle=a))
    end
    B("drift-kick body with faces and fint", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05,
                                                       fint1=0.5, hgap1=0.02))
    for a in (0.06, 0.1, 0.3)
        B("lorentz boost $(a)", LorentzBoostSpec(a))
        B("inverse lorentz boost $(a)", RevLorentzBoostSpec(a))
    end
    B("quad pole faces 0.7, every fringe, soft edge", QuadrupoleSpec(L=0.3, k1=1.2, e1=0.7, e2=0.7, fringe=:all, va=0.03,
                                                                      vs=1.0e-4, nst=2))
    B("sbend k1 pole faces 0.7, every fringe, soft edge", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.7, e2=0.7, fringe=:all,
                                                                    va=0.03, vs=1.0e-4, nst=2))
    B("drift, an entry pole face at 0.7", DriftSpec(L=0.5, e1=0.7))
    for (fint, hgap) in ((0.5, 0.02), (0.5, 0.1), (1.0, 0.2))
        B("exact fringe, faces 0.05, FINT*HGAP $(fint * hgap)", SBendSpec(L=1.0, angle=0.1, e1=0.05, e2=0.05, fint1=fint,
                                                                          fint2=fint, hgap1=hgap, hgap2=hgap))
    end
    B("sbend faces 0.1 with tilt 0.3 (_rot_xz radicand)", SBendSpec(L=1.0, angle=0.1, e1=0.1, e2=0.1, tilt=0.3))
    B("quad face 0.1 with tilt 0.3 (_rot_xz radicand)", QuadrupoleSpec(L=0.3, k1=1.2, e1=0.1, tilt=0.3))
    B("patch angles 0.05 with offsets (_patch_map radicand)", PatchSpec(dx=1.0e-4, dy=-5.0e-5, dz=0.2, angle_x=0.05,
                                                                       angle_y=-0.03, angle_s=0.05))
    sol_patch = (O._example_measurement_point(:solenoid), O._example_measurement_point(:patch),
                 O._example_measurement_point(:drift))
    push!(list, Instance("backlog: solenoid | patch | drift (the split residual)", "backlog", "line (3)",
                         T -> map(s -> O._cross_backend_in_precision(s, T), sol_patch); splits=[[2], [3], [2, 3]]))
    mixed = (QuadrupoleSpec(L=0.3, k1=1.6, nst=2, x_offset=1.0e-4, y_offset=-5.0e-5),
             SBendSpec(L=0.3, angle=0.01, k1=0.05, e1=0.004, e2=0.003, fringe=:all, nst=2, ref_tilt=0.05),
             PatchSpec(dx=1.0e-6, dz=2.0e-6, angle_x=1.0e-5, angle_s=0.01))
    push!(list, Instance("backlog: misaligned quad | ref-tilted faced bend | patch (the mixed context)", "backlog", "line (3)",
                         T -> map(s -> O._cross_backend_in_precision(s, T), mixed); splits=[[2], [3]]))
    push!(list, Instance("backlog: case L, BBSCL ring at 8 cells (81 elements)", "backlog", "line (81)",
                         T -> only(l for (n, l) in O._cuda_split_point_lines(T) if n == "BBSCL case L, 8 cells");
                         long_turns=[20]))
    return list
end

# The quick mode's instances (a few per category) and whether each must carry a 256-bit reference.
const QUICK_SET = Dict("drift" => true, "gaussian_strong_beam" => true, "sbend pole faces 0.1" => true,
                       "lorentz boost at 41.5 mrad (SuperKEKB)" => true,
                       "backlog: sbend angle 1.0e-9, L 0.5 (z through dphi / b0)" => true)

# ----------------------------------------------------------------------------------------------
# The measurement of one instance in one precision
# ----------------------------------------------------------------------------------------------
function measure(inst::Instance, ::Type{T}, base, base_long) where {T}
    rec = Dict{Symbol,Any}(:label => inst.label, :group => inst.group, :kind => inst.kind, :T => T, :notes => String[],
                           :error => nothing)
    el = try
        inst.build(T)
    catch err
        rec[:error] = "build: " * short(err)
        return rec
    end
    cls = O._tracked_rounding_class(el)
    ct = cls.turns
    rec[:turns] = ct
    rec[:bound] = O._cross_backend_bound(cls, T)
    rec[:regime] = cls.regime
    rec[:measured] = cls.measured
    long_list = sort!(unique!(vcat(QUICK ? [1, ct] : [1, ct, 10, 100], inst.long_turns)))
    task_managed = el isa ElementSpec && O._requires_tracking_task(typeof(el))
    task_managed && (long_list = Int[]; push!(rec[:notes], "task-managed: no T4 series (mutate and restore)"))
    rec[:long_list] = long_list
    # ---- CUDA first, under the lock
    gpu = nothing
    if GPU !== nothing
        try
            gpu = with_gpu_lock() do
                g1 = tracked(el, GPU, base, ct)
                g2 = tracked(el, GPU, base, ct)
                gs = isempty(long_list) ? Dict{Int,Any}() : try
                    series(el, GPU, base_long, long_list)
                catch err
                    err isa ArgumentError || rethrow()
                    push!(rec[:notes], "T4 not run on CUDA: " * short(err))
                    Dict{Int,Any}()
                end
                splits = Any[]
                for cuts in inst.splits
                    sp = CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=SegmentCuts(cuts...)))
                    push!(splits, cuts => tracked(el, sp, base, ct))
                end
                (g1=g1, g2=g2, series=gs, splits=splits)
            end
        catch err
            rec[:error] = "CUDA: " * short(err)
            return rec
        end
    end
    # ---- CPU in T
    c1 = c2 = nothing
    cs = Dict{Int,Any}()
    try
        c1 = tracked(el, CPU, base, ct)
        c2 = tracked(el, CPU, base, ct)
        cs = isempty(long_list) ? cs : try
            series(el, CPU, base_long, long_list)
        catch err
            err isa ArgumentError || rethrow()
            push!(rec[:notes], "T4 not run: " * short(err))
            Dict{Int,Any}()
        end
    catch err
        rec[:error] = "CPU: " * short(err)
        return rec
    end
    rec[:E_cpu] = !bitwise_all(O._cross_backend_agreement(c1, c2))
    # an instance that draws random numbers (its output moves with the global RNG's seed): its reference consumes
    # the arm's draws (the draw seam, `exact(T)`), so it is judged against the reference like any other row
    rec[:draws] = !bitwise_all(O._cross_backend_agreement(c1, tracked(el, CPU, base, ct; seed=RNG_POINT.seed + 1)))
    rec[:draws] && push!(rec[:notes], "draws random numbers: the reference consumes the arm's draws (the draw seam)")
    rec[:E_gpu] = gpu === nothing ? missing : !bitwise_all(O._cross_backend_agreement(gpu.g1, gpu.g2))
    rec[:cc] = gpu === nothing ? missing : cc_ulps(O._cross_backend_agreement(c1, gpu.g1))
    # ---- the exact reference
    ref = nothing
    ref_series = Dict{Int,Any}()
    big_el = nothing
    rec[:ref] = :none
    declared = O._no_exact_route(el)
    try
        exact(T) do
            big_el = inst.bigbuild(el, T)
            ref = tracked(big_el, CPU, widen_rep(base, BigFloat), ct)
        end
        rec[:ref] = :big256
    catch err
        msg = short(err)
        rec[:ref_reason] = msg
        (err isa OverflowError || err isa DomainError) && push!(rec[:notes], "D? the 256-bit build or run refused for range: " * msg)
        # no fallback (2026-12-11): a failed build is a failure by name unless the kind declares why it has none
        declared === nothing && (rec[:error] = "no 256-bit reference and no declared reason (_no_exact_route): " * msg)
        declared === nothing || (rec[:ref_reason] = "declared: " * declared * "; the build: " * msg)
        declared === nothing && return rec
    end
    if ref !== nothing
        declared === nothing || push!(rec[:notes], "STALE DECLARATION: _no_exact_route says $(repr(declared)) and the build ran")
        exact(T) do
            verify_reference!(rec, big_el, base, ct, () -> inst.bigbuild(el, T))
            if !isempty(long_list)
                try
                    ref_series = series(big_el, CPU, widen_rep(base_long, BigFloat), long_list)
                catch err
                    err isa ArgumentError || rethrow()
                end
            end
            # the parameters' column: the literal problem's reference against this one (T instances; reported, not judged)
            if T !== Float64 && el isa Union{ElementSpec,Tuple}
                try
                    lit = tracked(widen_literal(el), CPU, widen_rep(base, BigFloat), ct)
                    rec[:d_literal] = distance(lit, ref, base, T)
                catch err
                    push!(rec[:notes], "no literal reference: " * short(err))
                end
            end
        end
    end
    scale_ref = ref === nothing ? c1 : ref
    # ---- the arms against the reference
    if ref !== nothing
        rec[:d_cpu] = distance(c1, ref, base, T)
        gpu === nothing || (rec[:d_gpu] = distance(gpu.g1, ref, base, T))
        gpu === nothing || (rec[:d_splits] = [cuts => worst_of(distance(s, ref, base, T)) for (cuts, s) in gpu.splits])
    elseif gpu !== nothing
        rec[:d_splits] = [cuts => worst_of(distance(s, c1, base, T)) for (cuts, s) in gpu.splits]
        push!(rec[:notes], "split arms against the CPU run (no reference)")
    end
    # ---- T3: the envelopes
    members = [perturbed(base, m) for m in 1:MEMBERS]
    rec[:envT] = maxenv([distance(tracked(el, CPU, pb, ct), c1, base, T; scale_from=scale_ref) for pb in members])
    if ref !== nothing
        rec[:envX] = try
            exact(T) do
                maxenv([distance(tracked(big_el, CPU, widen_rep(pb, BigFloat), ct), ref, base, T) for pb in members])
            end
        catch err
            push!(rec[:notes], "envX failed: " * short(err))
            nothing
        end
    else
        rec[:envX] = nothing
    end
    # ---- T4: the series
    if !isempty(cs)
        long_members = [perturbed(base_long, m) for m in 1:MEMBERS]
        env_series = try
            [series(el, CPU, pb, long_list) for pb in long_members]
        catch err
            err isa ArgumentError || rethrow()
            nothing
        end
        rows = Dict{Int,Any}()
        for t in long_list
            haskey(cs, t) || continue
            sref = get(ref_series, t, cs[t])
            row = Dict{Symbol,Any}()
            haskey(ref_series, t) && (row[:d_cpu] = nt_ulps(distance(cs[t], ref_series[t], base_long, T)))
            haskey(ref_series, t) && gpu !== nothing && haskey(gpu.series, t) &&
                (row[:d_gpu] = nt_ulps(distance(gpu.series[t], ref_series[t], base_long, T)))
            env_series === nothing || (row[:envT] = maxenv([distance(m[t], cs[t], base_long, T; scale_from=sref) for m in env_series]))
            gpu !== nothing && haskey(gpu.series, t) && (row[:cc] = cc_ulps(O._cross_backend_agreement(cs[t], gpu.series[t])))
            rows[t] = row
        end
        rec[:series] = rows
    end
    return rec
end

"""The three checks that a reference ran in 256 bits (header, T2); `build` rebuilds the reference from the T
instance (called at 512 bits for the third). Run inside `exact(T)`."""
function verify_reference!(rec, big_el, base, ct, build)
    problems = String[]
    leaves = try
        float_leaves!(Dict{DataType,String}(), compiled_line(big_el), "line")
    catch err
        push!(problems, "leaf walk failed: " * short(err))
        Dict{DataType,String}()
    end
    narrow = [string(t, " at ", p) for (t, p) in leaves if t !== BigFloat]
    isempty(narrow) || push!(problems, "float leaves not BigFloat: " * join(narrow, "; "))
    n = min(16, length(base.x))
    b16 = prefix(base, n)
    r0 = tracked(big_el, CPU, widen_rep(b16, BigFloat), ct)
    nudged = Phase6DRep((map(v -> big(v) * (1 + big(2.0)^-180), a) for a in coordinate_arrays(b16))...)
    r1 = tracked(big_el, CPU, nudged, ct)
    moved = 0.0
    for (a, b) in zip(coordinate_arrays(r0), coordinate_arrays(r1))
        for i in eachindex(a)
            (isfinite(a[i]) && isfinite(b[i]) && a[i] != 0) || continue
            moved = max(moved, Float64(abs(b[i] - a[i]) / abs(a[i])))
        end
    end
    moved < 2.0^-100 || push!(problems, "a 2^-180 input change moved the output by $(fmt(moved)) relative (a narrowed data path)")
    r512 = setprecision(BigFloat, 512) do
        tracked(build(), CPU, widen_rep(b16, BigFloat), ct)
    end
    gap = 0.0
    for (a, b) in zip(coordinate_arrays(r0), coordinate_arrays(r512))
        sc = maximum(v -> isfinite(v) ? abs(Float64(v)) : 0.0, a; init=0.0)
        sc == 0 && continue
        for i in eachindex(a)
            (isfinite(a[i]) && isfinite(b[i])) || continue
            gap = max(gap, Float64(abs(b[i] - a[i])) / sc)
        end
    end
    gap < 2.0^-100 || push!(problems, "the 512-bit run differs by $(fmt(gap)) of scale")
    rec[:ref_check] = isempty(problems) ? "256-bit verified (leaves, 2^-180 nudge $(fmt(moved)), 512-bit gap $(fmt(gap)))" :
                      join(problems, "; ")
    rec[:ref_ok] = isempty(problems)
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
    has_ref = haskey(rec, :d_cpu)
    dc = has_ref ? nt_ulps(rec[:d_cpu]) : nothing
    dg = has_ref && haskey(rec, :d_gpu) ? nt_ulps(rec[:d_gpu]) : nothing
    X = rec[:envX] === nothing ? nothing : rec[:envX]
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
        thr = (c -> C_A * max(getfield(X, c), 1.0))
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
                push!(reasons, "B: $(c) $(fmt(getfield(d, c))) ulps of scale from exact against C_A max(envX, 1) = $(fmt(thr(c))) " *
                               "(envX $(fmt(getfield(X, c))))")
            end
        end
        Xw.ulps > X_C && (cat = cat == "B" ? "B" : "C"; push!(reasons, "C: envX $(fmt(Xw.ulps)) in $(Xw.coord) > X_C"))
    elseif rec[:cc] !== missing
        # no reference: CPU-CUDA against the T envelope
        cc = rec[:cc]
        far = [c for c in COORDS if getfield(cc, c) > C_A * max(getfield(envT, c), 1.0)]
        isempty(far) || push!(reasons, "no ref: CPU-CUDA beyond C_A max(envT, 1) in " * join(string.(far), ", ") *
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
                if g > GROWTH * max(ge, t1_ / t0) && a1 > C_A * max(e1, 1.0)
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
    d(v; c=:px, rel=1e-14, lost=0) = (; (k => (ulps=(k === c ? v : 0.5), rel=(k === c ? rel : 1e-16), io=0.0, scale=1.0,
                                                in_scale=1.0, lost=(k === c ? lost : 0), gained=0) for k in COORDS)...)
    nt(v; c=:px) = (; (k => (k === c ? v : 0.5) for k in COORDS)...)
    base(T; dc, dg, X, E=false) = Dict{Symbol,Any}(:label => "selftest", :error => nothing, :T => T, :notes => String[],
        :d_cpu => dc, :d_gpu => dg, :envX => X, :envT => nt(1.0), :E_cpu => E, :E_gpu => false, :cc => z, :ref => :big256)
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
    return bad
end

# ----------------------------------------------------------------------------------------------
# The run
# ----------------------------------------------------------------------------------------------
function main()
    t_start = time()
    bad = classifier_selftest()
    isempty(bad) || error("rounding triage: the classifier's self-test failed: " * join(bad, "; "))
    println("ROUNDING TRIAGE mode=", MODE, " N=", NPART, " N_LONG=", NLONG, " members=", MEMBERS, " bits=", BITS,
            " threads=", Threads.nthreads(), " gpu=", GPU_OK ? O.CUDA.name(O.CUDA.device()) : "none (" * GPU_REASON * ")",
            " source=", something(pathof(Octopus), "included"), " rng=", RNG_POINT)
    println("constants: C_A=", C_A, " X_C=", X_C, " REL_D=", REL_D, " T1_WINDOW=", T1_WINDOW, " T1_FLOOR=", T1_FLOOR,
            " GROWTH=", GROWTH, "; classifier self-test passed (A, B, C, D, E, F and a one-sided F)")
    if !isempty(RECLASSIFY)
        # the measurements of an earlier run, classified again under this script's constants
        recs = deserialize(RECLASSIFY)
        println("reclassifying ", length(recs), " records of ", RECLASSIFY)
        byk = Dict((r[:label], r[:T]) => r for r in recs)
        for (j, r) in enumerate(recs)
            r[:category], r[:reason], r[:flags] = classify(r, get(byk, (r[:label], r[:T] === Float64 ? Float32 : Float64), nothing))
        end
        for (j, r) in enumerate(recs)
            print_row(cld(j, 2), r)
        end
        summary(recs)
        isempty(OUT) || write_outputs(recs)
        println("ROUNDING TRIAGE RECLASSIFIED: ", length(recs), " rows")
        return
    end
    instances = all_instances()
    QUICK && (instances = [i for i in instances if haskey(QUICK_SET, i.label)])
    QUICK && length(instances) != length(QUICK_SET) &&
        error("rounding triage: the quick set names an instance the list does not build: " *
              join(setdiff(keys(QUICK_SET), [i.label for i in instances]), ", "))
    isempty(ONLY) || (instances = [i for i in instances if occursin(ONLY, i.label)])
    println("instances: ", length(instances), " (", join(("$(g) $(count(i -> i.group == g, instances))" for g in
                                                           ("kind", "new example", "regime", "backlog")), ", "), ")")
    bases = Dict(T => O._contract_default_initial_rep(NPART, T) for T in PRECISIONS)
    bases_long = Dict(T => O._contract_default_initial_rep(NLONG, T) for T in PRECISIONS)
    old_seed, old_method = global_rng_seed(), global_rng_method()
    records = Dict{Tuple{String,DataType},Any}()
    try
        for (j, inst) in enumerate(instances)
            for T in PRECISIONS
                t0 = time()
                rec = measure(inst, T, bases[T], bases_long[T])
                rec[:seconds] = time() - t0
                records[(inst.label, T)] = rec
            end
            for T in PRECISIONS
                rec = records[(inst.label, T)]
                twin = records[(inst.label, T === Float64 ? Float32 : Float64)]
                rec[:category], rec[:reason], rec[:flags] = classify(rec, twin)
                print_row(j, rec)
            end
            flush(stdout)
        end
    finally
        set_global_rng!(seed=old_seed, method=old_method)
    end
    recs = [records[(i.label, T)] for i in instances for T in PRECISIONS]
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
            join(("$(k) $(counts[k])" for k in sort!(collect(keys(counts)))), ", "), "), every 256-bit reference verified")
end

function arm_text(rec, key)
    haskey(rec, key) || return "-"
    w = worst_of(rec[key])
    return "$(fmt(w.ulps)) $(w.coord)"
end
nt_text(nt) = nt === nothing || nt === missing ? "-" : (w = nt_worst(nt); "$(fmt(w.ulps)) $(w.coord)")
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
    if haskey(rec, :d_cpu)
        for c in COORDS
            q = getfield(rec[:d_cpu], c)
            (q.in_scale > 0 && q.scale < q.in_scale / 8 && q.ulps > 4) &&
                push!(parts, "$(c) scale collapsed ($(fmt(q.scale)) from $(fmt(q.in_scale))): CPU $(fmt(q.io)) ulps of max(in, out)")
        end
    end
    rec[:measured] || push!(parts, "class unmeasured")
    if rec[:cc] !== missing && rec[:bound] !== nothing
        w = nt_worst(rec[:cc])
        w.ulps > rec[:bound] && push!(parts, "CPU-CUDA $(fmt(w.ulps)) in $(w.coord) BEYOND the class bound $(rec[:bound]) " *
                                             "($(rec[:regime]))")
    end
    isempty(rec[:reason]) || push!(parts, rec[:reason])
    return join(parts, "; ")
end
function print_row(j, rec)
    rec[:error] === nothing || (println(@sprintf("%3d %-62s %-7s ERROR %s", j, first(rec[:label], 62), rec[:T], rec[:error])); return)
    println(@sprintf("%3d %-62s %-7s t=%d bound=%s cpu=%s gpu=%s cc=%s envT=%s envX=%s T1=%s -> %s  (%.1f s)",
                     j, first(rec[:label], 62), rec[:T], rec[:turns], something(rec[:bound], "-"), arm_text(rec, :d_cpu),
                     arm_text(rec, :d_gpu), nt_text(rec[:cc]), nt_text(rec[:envT]), nt_text(rec[:envX]),
                     rec[:T1] === nothing ? "-" : fmt(rec[:T1]), rec[:category] * (isempty(rec[:flags]) ? "" : " +" * join(rec[:flags], "+")),
                     rec[:seconds]))
    isempty(rec[:reason]) || println("      ", rec[:reason])
end

function summary(recs)
    println("\nSUMMARY")
    for T in PRECISIONS
        rs = [r for r in recs if r[:T] === T]
        counts = Dict{String,Int}()
        for r in rs
            counts[r[:category]] = get(counts, r[:category], 0) + 1
        end
        println("  ", T, ": ", join(("$(k) $(counts[k])" for k in sort!(collect(keys(counts)))), ", "))
    end
    println("  generic-bound data (the A rows with a 256-bit reference or none, every turn count measured; a point ",
            "whose envT exceeds X_C is sensitive at that turn count (C there) and left out, counted; per precision and turn ",
            "count: largest envT, largest CPU-CUDA, largest CPU-CUDA / max(envT, 1) and its instance):")
    for T in PRECISIONS
        rows = Dict{Int,Any}()
        for r in recs
            (r[:T] === T && r[:error] === nothing && startswith(r[:category], "A")) || continue
            pts = Tuple{Int,Any,Any}[]
            r[:cc] === missing || push!(pts, (r[:turns], r[:cc], r[:envT]))
            if haskey(r, :series)
                for (t, row) in r[:series]
                    (haskey(row, :cc) && haskey(row, :envT)) && push!(pts, (t, row[:cc], row[:envT]))
                end
            end
            for (t, cc, env) in pts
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
    # the owner's proposal read directly: how many of those points a bound of GROWTH x envT holds, and the rest by name
    for T in PRECISIONS
        n = 0
        beyond = Tuple{Float64,String}[]
        for r in recs
            (r[:T] === T && r[:error] === nothing && startswith(r[:category], "A")) || continue
            pts = Tuple{Int,Any,Any}[]
            r[:cc] === missing || push!(pts, (r[:turns], r[:cc], r[:envT]))
            haskey(r, :series) && for (t, row) in r[:series]
                (haskey(row, :cc) && haskey(row, :envT)) && push!(pts, (t, row[:cc], row[:envT]))
            end
            for (t, cc, env) in pts
                nt_worst(env).ulps > X_C && continue
                n += 1
                q = maximum(getfield(cc, c) / max(getfield(env, c), 1.0) for c in COORDS)
                q > GROWTH && push!(beyond, (q, "$(r[:label]) at $(t)"))
            end
        end
        sort!(beyond; rev=true)
        println("    ", T, ": CPU-CUDA within ", Int(GROWTH), " x max(envT, 1) at ", n - length(beyond), " of ", n, " points; beyond: ",
                join(("$(l) ($(fmt(q)))" for (q, l) in beyond), "; "))
    end
    # the distribution C_A is placed from (header): d / max(envX, 1) over every row with a 256-bit reference
    hist = Dict{Int,Int}()
    for r in recs
        (r[:error] === nothing && r[:ref] === :big256 && haskey(r, :d_cpu) && r[:envX] !== nothing) || continue
        d = haskey(r, :d_gpu) ? nt_max(nt_ulps(r[:d_cpu]), nt_ulps(r[:d_gpu])) : nt_ulps(r[:d_cpu])
        q = maximum(getfield(d, c) / max(getfield(r[:envX], c), 1.0) for c in COORDS)
        b = q <= 1 ? 0 : ceil(Int, log2(q))
        hist[b] = get(hist, b, 0) + 1
    end
    println("  d / max(envX, 1) over the rows with a 256-bit reference (both precisions; bin <= 2^k: rows): ",
            join(("2^$(k): $(hist[k])" for k in sort!(collect(keys(hist)))), ", "))
    println("  the A rows closest to C_A (d / max(envX, 1), the eight largest):")
    close = Tuple{Float64,String}[]
    for r in recs
        (r[:error] === nothing && startswith(r[:category], "A") && haskey(r, :d_cpu) && r[:envX] !== nothing) || continue
        d = haskey(r, :d_gpu) ? nt_max(nt_ulps(r[:d_cpu]), nt_ulps(r[:d_gpu])) : nt_ulps(r[:d_cpu])
        q = maximum(getfield(d, c) / max(getfield(r[:envX], c), 1.0) for c in COORDS)
        push!(close, (q, "$(r[:label]) [$(r[:T])]"))
    end
    for (q, l) in first(sort!(close; rev=true), 8)
        println("    ", fmt(q), "  ", l)
    end
    println("  B, D, F and growth (the design signals):")
    for r in recs
        r[:error] === nothing || continue
        (first(r[:category], 1) in ("B", "D", "F") || !isempty(r[:flags])) || continue
        println("    ", r[:category], isempty(r[:flags]) ? "" : " +" * join(r[:flags], "+"), "  ", r[:label], " [", r[:T], "]: ", r[:reason])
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
        println(io, "Distances in ulps of the coordinate's scale in the row's precision, the worst coordinate named; ",
                "the rule and the constants are the script's header.\n")
        println(io, "| label | kind | T | turns | class bound | CPU from exact | CUDA from exact | CPU-CUDA | envT | envX | T1 | growth | category | note |")
        println(io, "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
        for r in recs
            if r[:error] !== nothing
                println(io, "| ", r[:label], " | ", r[:kind], " | ", r[:T], " | | | | | | | | | | ? | ", r[:error], " |")
                continue
            end
            cell(s) = replace(s, "|" => "\\|")
            println(io, "| ", cell(r[:label]), " | ", cell(r[:kind]), " | ", r[:T], " | ", r[:turns], " | ", something(r[:bound], "-"),
                    " | ", arm_text(r, :d_cpu), " | ", arm_text(r, :d_gpu), " | ", nt_text(r[:cc]), " | ", nt_text(r[:envT]),
                    " | ", nt_text(r[:envX]), " | ", r[:T1] === nothing ? "-" : fmt(r[:T1]), " | ", growth_text(r), " | ",
                    r[:category], isempty(r[:flags]) ? "" : " +" * join(r[:flags], "+"), " | ", cell(note_text(r)), " |")
        end
    end
    tsv = joinpath(OUT, "rounding_triage.tsv")
    open(tsv, "w") do io
        println(io, join(["label", "group", "kind", "precision", "turns", "quantity", "x", "px", "y", "py", "z", "pz",
                          "category", "class_bound", "reference"], '\t'))
        for r in recs
            r[:error] === nothing || continue
            line(t, q, nt) = println(io, join([r[:label], r[:group], r[:kind], string(r[:T]), string(t), q,
                                               (string(getfield(nt, c)) for c in COORDS)..., r[:category],
                                               string(something(r[:bound], "-")), string(r[:ref])], '\t'))
            haskey(r, :d_cpu) && line(r[:turns], "cpu_from_exact_ulps", nt_ulps(r[:d_cpu]))
            haskey(r, :d_literal) && line(r[:turns], "literal_reference_from_exact_ulps", nt_ulps(r[:d_literal]))
            haskey(r, :d_gpu) && line(r[:turns], "cuda_from_exact_ulps", nt_ulps(r[:d_gpu]))
            haskey(r, :d_cpu) && line(r[:turns], "cpu_from_exact_rel", (; (c => getfield(r[:d_cpu], c).rel for c in COORDS)...))
            haskey(r, :d_cpu) && line(r[:turns], "cpu_from_exact_ulps_of_max_in_out", (; (c => getfield(r[:d_cpu], c).io for c in COORDS)...))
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
        end
    end
    println("wrote ", md, " and ", tsv)
end

main()
