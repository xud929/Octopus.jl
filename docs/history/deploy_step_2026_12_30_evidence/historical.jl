# F5's timing labels compare against df4f7f0. Load that revision's archived
# source as a script, with the matching project and manifest (see report).
# julia --startup-file=no --project=. --threads=4 historical.jl ARCHIVE > historical.toml
# On CPU compare the actual 1 m warnings with independently tracked exits.
using SHA, TOML, Test
const BASE = abspath(only(ARGS))
@assert Threads.nthreads() == 4
for path in ("Project.toml", "Manifest.toml")
    @assert read(joinpath(BASE, path)) == read(path)
end
include(joinpath(BASE, "src/Octopus.jl"))
using .Octopus

function exits(m)
    v = (1e-4, 0.0, 1e-4, 0.0, 0.0, 0.0)
    a = Float64[]
    for k in 1:100
        v = m(v...)
        push!(a, all(isfinite,v) ? max(abs(v[1]), abs(v[3])) : Inf)
        last(a) > 1 && break
    end
    a
end
function sample(n)
    spec(model) = SBendSpec(L=2.0, angle=1.5, e1=0.75, e2=0.75, nst=n,
                            integrator_order=2, bend_model=model)
    logs, m = Test.collect_test_logs(() -> compile_runtime(spec(:drift_kick)))
    tl, t = Test.collect_test_logs(() -> compile_runtime(spec(:exact)))
    @assert isempty(tl) && length(logs) <= 1 && m.nst == t.nst == n
    @assert m.L == 2.0 && m.h == m.kn[1] == t.b0 == m.e1 == m.e2 == 0.75
    @assert typeof(m).parameters[4] == 2
    twin = exits(t)
    @assert length(twin) == 100 && maximum(twin) <= 1
    d = Dict{String,Any}("nst"=>n, "exits"=>exits(m), "twin_max"=>maximum(twin),
                         "warned"=>!isempty(logs))
    if !isempty(logs)
        w = only(logs)
        @assert w.level == Base.CoreLogging.Warn && startswith(string(w.id), "lattice_dk_large_step")
        d["lost"] = w.kwargs[:lost_pass]
        d["needed"] = w.kwargs[:nst_needed]
        d["twin"] = w.kwargs[:twin_pass]
    end
    d
end
TOML.print(stdout, Dict("julia"=>string(VERSION), "threads"=>Threads.nthreads(),
    "source"=>bytes2hex(sha256(read(joinpath(BASE, "src/elements/lattice_magnets.jl")))),
    "driver"=>bytes2hex(sha256(read(@__FILE__))), "rows"=>[sample(n) for n in 1:16]); sorted=true)
