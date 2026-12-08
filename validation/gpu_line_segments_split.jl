#=
The CUDA split class (docs/design/gpu_line_segments.md, D13): a line cut into fused segments
(`CUDALaunchConfig(segments = ...)`) against the same line in one kernel, on CUDA, measured at the class's
point and turned into the bound `_CUDA_SPLIT_BOUNDS` (src/track/Track.jl) by the x4 rule. The committed
instrument of the measurement behind that bound and its regression check: re-run it after any change to a
kernel the lines track (unit KR's face and `_rot_xz` rewrites of plan step 8 among them), and the bound
moves by a re-run, never by hand.

The point (`Octopus._cuda_split_point_lines(T)`, the one source the class's reader keys): the FODO, DBA and
TBA cells with a sextupole, the stage-0 cycle x 8 (64 operations), the BBSCL case L ring at 8 cells (81) and
the mixed line (misaligned quadrupoles, turn-modulated ring and crab cavities, a ref-tilted bend with faces,
a patch: the line the class's maximum lies on); Float64 and Float32; the first 10000 particles of
`_contract_default_initial_rep`, the point's RNG (`_cross_backend_point_rng()`); every turn count from 1 to
`_CUDA_SPLIT_TURNS` (20). Each line runs through `execute!` of a `TrackingTask`, one turn per call: the
reference under `segments = :auto` (one kernel; a line of the point fits), twice (the floor: the fused
kernel has no atomics, it must be bitwise), and one arm per cut set under `SegmentCuts(starts...)`: equal
splits at k = 2, 3, 4, one cut at the first occurrence of every adjacent kind pair, and a cut at every
boundary. After each turn every arm is compared with the reference by `_cross_backend_agreement` (ulps of
each coordinate's scale over the beam); an arm's value is its worst coordinate over every turn, the class
in a precision the worst arm of every line, and the bound 4 x that, rounded up to a power of two (at least
4; 0 when every arm is bitwise).

Run (the GPU, under the machine's GPU lock where sessions share it):

    julia --project=. --threads=4 validation/gpu_line_segments_split.jl            # the full point
    julia --project=. --threads=4 validation/gpu_line_segments_split.jl --write    # ... and write the bound

Environment: OCTOPUS_SPLIT_LINES (default `all`; a comma list of fodo, dba, tba, stage0, caseL, mixed: a
reduced run, which judges each arm against the declared bound and leaves the bound alone),
OCTOPUS_SPLIT_TURNS (default 20; fewer is a reduced run), OCTOPUS_SPLIT_OUT (default
result/gpu_line_segments_split/: one TOML table per run). Verdict lines: `SPLIT-CLASS VERDICT within`
(every arm within the declared bound of its precision) or `SPLIT-CLASS VERDICT beyond` (exit 1); on the
full point also `SPLIT-CLASS BOUND derived ... declared ...`, exit 1 when they differ and `--write` was not
given. Measured 2026-12-08 on the merged tree 35ede04 (KR's face rewrites in): 128 arms, 120 bitwise, the 8
moving ones on the mixed line; 243.5 (Float64) and 264.0 (Float32) ulps of scale at turn 20, bound 1024 and
2048 (result/plan8_2026_12_08/gates/split_full_35ede04.log). On 7def736's kernels the phase-1 probe read 2733.5
and 3173.9 (turn 17; the design note, section 3.5), bound 16384 in both.

GATE-CUDA-ARM: env OCTOPUS_SPLIT_LINES=fodo OCTOPUS_SPLIT_TURNS=2 OCTOPUS_SPLIT_OUT=@TMP@/split ; verdict "SPLIT-CLASS VERDICT within"
=#
if !isdefined(Main, :Octopus)
    include(joinpath(@__DIR__, "..", "src", "Octopus.jl"))
end
using .Octopus
using CUDA
using Printf
using TOML
const O = Octopus
CUDA.functional() || error("validation/gpu_line_segments_split.jl measures CUDA splits: no functional CUDA device")

const KEYS = ("fodo", "dba", "tba", "stage0", "caseL", "mixed")
const LINE_SETTING = strip(get(ENV, "OCTOPUS_SPLIT_LINES", "all"))
const SELECTED = LINE_SETTING == "all" ? collect(KEYS) : String.(strip.(split(LINE_SETTING, ',')))
all(in(KEYS), SELECTED) || error("OCTOPUS_SPLIT_LINES names a line outside $(KEYS): $(LINE_SETTING)")
const TURNS = parse(Int, get(ENV, "OCTOPUS_SPLIT_TURNS", string(O._CUDA_SPLIT_TURNS)))
const FULL = Set(SELECTED) == Set(KEYS) && TURNS == O._CUDA_SPLIT_TURNS
const WRITE = "--write" in ARGS
WRITE && !FULL && error("--write needs the full point (every line, $(O._CUDA_SPLIT_TURNS) turns)")
const OUT = abspath(get(ENV, "OCTOPUS_SPLIT_OUT", joinpath(@__DIR__, "..", "result", "gpu_line_segments_split")))
mkpath(OUT)
const RNG = O._cross_backend_point_rng()
const NPART = O._CUDA_SPLIT_PARTICLES

kind(s) = s isa O.ElementSpec ? String(typeof(s).parameters[1]) : String(nameof(typeof(s)))
policy(seg) = CUDAExecutionPolicy(launch=CUDALaunchConfig(segments=seg))

# one turn per execute!, the host arrays after each
function per_turn(specs, ::Type{T}, seg) where {T}
    set_global_rng!(seed=RNG.seed, method=RNG.method)
    h = O._cuda_split_point_beam(T)
    beam = Beam(Phase6DRep((CuArray(a) for a in O.coordinate_arrays(h))...), CUDAExecutionPolicy();
                reference=ReferenceParticle(:proton; E0=275.0e9))
    task = TrackingTask(specs; policy=policy(seg), loss_report=false)
    snaps = Vector{Any}(undef, TURNS)
    for t in 1:TURNS
        execute!(task, beam; turns=1)
        CUDA.synchronize()
        snaps[t] = Phase6DRep((Array(a) for a in O.coordinate_arrays(beam))...)
    end
    return snaps
end
worst(agreement) = maximum(getfield(agreement, k).bitwise ? 0.0 : getfield(agreement, k).ulps_of_scale
                           for k in (:x, :px, :y, :py, :z, :pz))
x4(w) = w == 0 ? 0 : max(4, nextpow(2, ceil(Int, 4 * w)))

line_key(label) = label == "FODO cell + sextupole" ? "fodo" : label == "DBA cell + sextupole" ? "dba" :
                  label == "TBA cell + sextupole" ? "tba" : label == "stage-0 cycle x 8" ? "stage0" :
                  label == "BBSCL case L, 8 cells" ? "caseL" : label == "mixed line" ? "mixed" :
                  error("a point line this script does not name: $(label)")

# The tree measured, by its source and its commit (reviewer R3's lead R3-9: an included source has no
# `pathof`, so the log of the class's measurement named no tree): the source file Octopus was loaded from, and
# `git rev-parse HEAD` of its checkout with `+dirty` when the checkout has changes.
const SOURCE = something(pathof(Octopus), abspath(joinpath(@__DIR__, "..", "src", "Octopus.jl")))
const TREE = let root = dirname(dirname(SOURCE))
    try
        head = readchomp(`git -C $(root) rev-parse HEAD`)
        isempty(readchomp(`git -C $(root) status --porcelain --untracked-files=no`)) ? head : head * "+dirty"
    catch
        "unknown (no git checkout at $(root))"
    end
end
println("SPLIT-CLASS device=", CUDA.name(CUDA.device()), " source=", SOURCE, " tree=", TREE, " lines=",
        join(SELECTED, ","), " turns=", TURNS, " particles=", NPART, " full_point=", FULL)
table = Dict{String,Any}()
class = Dict{DataType,Float64}()
beyond = String[]
for T in O._CROSS_BACKEND_POINT_PRECISIONS
    class[T] = 0.0
    bound = O._cuda_split_bound(T)
    for (label, specs) in O._cuda_split_point_lines(T)
        line_key(label) in SELECTED || continue
        n = length(specs)
        reference = per_turn(specs, T, :auto)
        again = per_turn(specs, T, :auto)
        floor = maximum(worst(O._cross_backend_agreement(again[t], reference[t])) for t in 1:TURNS)
        floor == 0 || error("the floor moved: the one-kernel route ran twice on $(label) ($(T)) differs by $(floor) " *
                            "ulps of scale; a split cannot be measured against it")
        kinds = map(kind, specs)
        arms = Pair{String,Vector{Int}}[]
        for k in (2, 3, 4)
            k <= n && push!(arms, "k=$(k)" => unique!([round(Int, j * n / k) + 1 for j in 1:(k - 1)]))
        end
        seen = Set{Tuple{String,String}}()
        for i in 1:(n - 1)
            p = (kinds[i], kinds[i + 1])
            p in seen && continue
            push!(seen, p)
            push!(arms, "cut $(p[1])|$(p[2]) before $(i + 1)" => [i + 1])
        end
        push!(arms, "every boundary" => collect(2:n))
        for (arm, starts) in arms
            snaps = per_turn(specs, T, SegmentCuts(starts...))
            by_turn = [worst(O._cross_backend_agreement(snaps[t], reference[t])) for t in 1:TURNS]
            w = maximum(by_turn)
            class[T] = max(class[T], w)
            over = bound !== nothing && w > bound
            over && push!(beyond, "$(label) ($(T)) $(arm): $(w) > $(bound)")
            table["$(T)/$(label)/$(arm)"] = Dict("starts" => starts, "max_ulps_of_scale" => w, "by_turn" => by_turn,
                                                 "worst_turn" => argmax(by_turn))
            println(@sprintf("SPLIT-CLASS %s %-24s %-44s max over turns 1-%d = %9.1f (turn %d)%s", T, label, arm, TURNS,
                             w, argmax(by_turn), over ? "  BEYOND the declared $(bound)" : ""))
            flush(stdout)
        end
    end
end
derived = Dict(T => x4(class[T]) for T in keys(class))
table["class"] = Dict(string(T) => class[T] for T in keys(class))
table["derived_bound"] = Dict(string(T) => derived[T] for T in keys(derived))
table["declared_bound"] = Dict(string(T) => O._cuda_split_bound(T) for T in keys(derived))
open(io -> TOML.print(io, table; sorted=true), joinpath(OUT, "split_class.toml"), "w")
for T in sort!(collect(keys(class)); by=string)
    println(@sprintf("SPLIT-CLASS %s class %.1f ulps of scale, x4 -> %d, declared %s", T, class[T], derived[T],
                     string(O._cuda_split_bound(T))))
end
status = 0
if isempty(beyond)
    println("SPLIT-CLASS VERDICT within: every arm within the declared bound of its precision")
else
    println("SPLIT-CLASS VERDICT beyond: ", join(beyond, "; "))
    status = 1
end
if FULL
    same = all(derived[T] == O._cuda_split_bound(T) for T in keys(derived))
    println("SPLIT-CLASS BOUND derived (Float64 = $(derived[Float64]), Float32 = $(derived[Float32])) declared ",
            "(Float64 = $(O._cuda_split_bound(Float64)), Float32 = $(O._cuda_split_bound(Float32)))", same ? " equal" : " DIFFER")
    if !same && WRITE
        path = joinpath(@__DIR__, "..", "src", "track", "Track.jl")
        text = read(path, String)
        pattern = r"const _CUDA_SPLIT_BOUNDS = \(Float64 = \d+, Float32 = \d+\)"
        occursin(pattern, text) || error("the `_CUDA_SPLIT_BOUNDS` line was not found in $(path)")
        write(path, replace(text, pattern => "const _CUDA_SPLIT_BOUNDS = (Float64 = $(derived[Float64]), " *
                                             "Float32 = $(derived[Float32]))"))
        println("SPLIT-CLASS wrote the derived bound into ", path, "; commit it with this run's table")
    elseif !same
        println("SPLIT-CLASS the declared bound is not this measurement's: re-run with --write, or look at what moved")
        status = 1
    end
end
println("SPLIT-CLASS table ", joinpath(OUT, "split_class.toml"))
exit(status)
