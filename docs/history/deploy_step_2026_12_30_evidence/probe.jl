# From the root, in a fresh process, with Julia 1.12 and the project manifest:
# julia --startup-file=no --project=. --threads=4 docs/history/deploy_step_2026_12_30_evidence/probe.jl > trace.toml
# No inputs. Capture static compile warnings and track Float64 exits on CPU
# under independently constructed models. verify.py compares the pass numbers,
# metadata and first silent step counts exactly under the F5 survival rule.
using Octopus, SHA, Test, TOML

const ROOT = pkgdir(Octopus)
@assert realpath(ROOT) == realpath(dirname(Base.active_project()))
@assert isempty(ARGS) && Threads.nthreads() == 4
const FILES = ("Project.toml", "Manifest.toml", "src/elements/lattice_magnets.jl",
               "src/knobs/Knobs.jl", relpath(@__FILE__, ROOT))
digests() = Dict(path => bytes2hex(sha256(read(joinpath(ROOT, path)))) for path in FILES)
const BEFORE = digests()
const START = (1e-4, 0.0, 1e-4, 0.0, 0.0, 0.0)

function magnet(shape, n, model)
    angle = shape == "cap" ? 1.53 : shape == "above" ? 1.55 : 1.5
    order = shape == "fourth" ? 4 : 2
    args = (; angle, bend_model=model, nst=n, integrator_order=order)
    shape == "chord" && return RBendSpec(; chord=2sin(0.75)/0.75, args...)
    shape == "faces" && return SBendSpec(; L=2.0, e1=0.75, e2=0.75, args...)
    shape == "sector" && return SBendSpec(; L=2.0, args...)
    RBendSpec(; L=shape == "short" ? 1.9 : 2.0, args...)
end

# No call to the warning's pass, loss, verdict, rebuild or twin helpers.
# One number per completed exit. Infinity encodes a nonfinite 6D vector.
function trace(m, threshold=0.1)
    v = START
    values = Float64[]
    for _ in 1:100
        v = m(v...)
        a = all(isfinite, v) ? max(abs(v[1]), abs(v[3])) : Inf
        push!(values, a)
        a > threshold && break
    end
    values
end

function capture(spec)
    logs, m = Test.collect_test_logs(() -> compile_runtime(spec); min_level=Base.CoreLogging.Warn)
    @assert m isa LatticeMagnet{Symplectic6DMap,Float64}
    meta = typeof(m).parameters
    settings = Dict("nst"=>m.nst, "L"=>m.L, "h"=>m.h, "b0"=>m.b0, "kn"=>collect(m.kn),
                    "order"=>meta[4], "bits"=>meta[5], "route"=>string(meta[9]),
                    "faces"=>[m.e1,m.e2], "curved"=>meta[8])
    warnings = map(logs) do log
        @assert log.level == Base.CoreLogging.Warn && startswith(string(log.id), "lattice_dk_large_step_")
        fields = Dict{String,Any}(string(k) => (isnothing(v) ? "none" : v isa Symbol ? string(v) : v)
                                  for (k,v) in log.kwargs)
        fields["message"] = string(log.message)
        fields
    end
    m, settings, warnings
end

function measure(shape, counts)
    rows = Dict{String,Any}[]
    twin_trace = Float64[]
    for n in counts
        m, settings, warnings = capture(magnet(shape, n, :drift_kick))
        t, exact, twin_warnings = capture(magnet(shape, n, :exact))
        @assert isempty(twin_warnings)
        # A pure exact dipole has no kick and takes its entire arc at once.
        # Verify the redundancy before storing one trace for the group.
        values = trace(t)
        isempty(rows) ? append!(twin_trace, values) : (@assert values == twin_trace)
        row = Dict{String,Any}("compiled"=>settings, "exact"=>exact, "warnings"=>warnings,
                               "exits"=>trace(m), "step"=>m.L/m.nst)
        if shape in ("arc","faces","chord") && n in (2,3)
            row["old_exits"] = trace(m, 1.0)
        end
        push!(rows, row)
    end
    Dict("rows"=>rows, "twin_exits"=>twin_trace)
end

function main()
    data = Dict{String,Any}("julia"=>string(VERSION), "cpu"=>Sys.CPU_NAME,
                            "threads"=>Threads.nthreads(), "start"=>collect(START), "sources"=>BEFORE)
    data["arc"] = measure("arc", 1:65)
    for shape in ("faces", "chord")
        data[shape] = measure(shape, [2,60,61,62,63,64])
    end
    data["sector"] = measure("sector", 1:5)
    data["fourth"] = measure("fourth", [1:13; 61:64])
    for shape in ("short", "cap", "above")
        data[shape] = measure(shape, 59:65)
    end
    # Same logger, two spellings of one magnet, then a distinct magnet.
    logs, _ = Test.collect_test_logs(; min_level=Base.CoreLogging.Warn, respect_maxlog=true) do
        for (shape,n) in (("arc",61), ("faces",61), ("arc",60))
            compile_runtime(magnet(shape, n, :drift_kick))
        end
    end
    data["shared_logger"] = [l.kwargs[:nst] for l in logs]
    data["fresh_logger"] = [w["nst"] for w in last(capture(magnet("arc",61,:drift_kick)))]

    # Test the actual predicate separately at representable boundaries.
    inputs = [(i,s*a) for i in (1,3) for s in (-1,1) for a in (prevfloat(0.1),0.1,nextfloat(0.1))]
    append!(inputs, [(i,v) for i in 1:6 for v in (NaN,Inf,-Inf)])
    append!(inputs, [(i,1.0) for i in (2,4,5,6)])
    data["lost"] = [Octopus._dk_survival_lost(ntuple(j -> j == i ? x : 0.0, 6)) for (i,x) in inputs]
    # U10-1, a separate observation on the numeric chord fold.
    data["chord_limit"] = [getparam(RBendSpec(chord=0.625, angle=a), :L)
                           for a in (0.0, 2nextfloat(0.0), 1e-300)]
    @assert digests() == BEFORE
    TOML.print(stdout, data; sorted=true)
end

main()
