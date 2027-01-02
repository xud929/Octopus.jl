# Which statement stops a dual accelerating station before a collision?
using Octopus, ForwardDiff
const O, D = Octopus, ForwardDiff
const P = CPUThreadsExecutionPolicy(threads=4)
const R1 = ReferenceParticle(:proton; E0=3.0e9)
const R2 = ReferenceParticle(:electron; E0=3.0e9)
d(x, p=1.0) = D.Dual{Nothing}(x, p)
const DT = D.Dual{Nothing,Float64,1}
function pair(::Type{T}; refs=(R1, R2)) where {T}
    map((1, 2)) do i
        b = Beam(64, P; reference=refs[i], npart=1e9, emit=(1e-8, 2e-8, 1e-6), rng_id=7700 + i)
        rep = Phase6DRep(map(c -> T.(Array(c)), coordinate_arrays(b.rep))...)
        refs[i] === nothing ? Beam(rep, P; npart=1e9) : Beam(rep, P; reference=refs[i], npart=1e9)
    end
end
where_(bt) = (fs = filter(f -> occursin("/src/", string(f.file)) && occursin(r"Tasks|turn_plan|strongstrong|lattice_magnets", string(f.file)), stacktrace(bt)); join(["$(f.func):$(basename(string(f.file))):$(f.line)" for f in fs[1:min(3, end)]], " < "))
function try_(label, line1, line2, T; slicing=nothing, turns=1, kw...)
    b = pair(T; kw...)
    before = map(c -> copy(Array(c)), coordinate_arrays(b[1].rep))
    moved() = any(map((x, y) -> any(D.value.(x) .!= D.value.(y)), before, coordinate_arrays(b[1].rep)))
    try
        execute!(StrongStrongTask(line1, line2; policy=P), b...; turns)
        println("OK      ", label, " E0=", b[1].reference === nothing ? nothing : b[1].reference.E0, " moved=", moved(), " px1=", b[1].rep.px[1])
    catch e
        println("STOPPED ", label, " moved=", moved(), " ", first(first(split(sprint(showerror, e), '\n')), 150), "\n        at ", where_(catch_backtrace()))
    end
    flush(stdout)
end
ip(s) = StrongStrongCollision(:ip; poisson_solver=s)
g(; kw...) = GaussianPoissonSolver(; kw...)
tv(x) = TurnValue([x]; nominal=x, name="s")
station(::Type{T}, s; kw...) where {T} = ThinAcceleratingCavitySpec{T}(4e8; strength=s, reference=R1, kw...)
for (sl, s) in (("default", g()), ("ewidth", g(slicing=LongitudinalSlicing(5; method=:equal_width))))
    c = ip(s)
    try_("$sl numeric static", (station(Float64, 0.01), c), (c,), Float64)
    try_("$sl numeric live", (station(Float64, tv(0.01)), c), (c,), Float64)
    try_("$sl dual no station", (c,), (c,), DT)
    try_("$sl dual zero static", (station(DT, d(0.01, 0.0)), c), (c,), DT)
    try_("$sl dual zero live", (station(DT, d(0.01, 0.0); phase=tv(0.1)), c), (c,), DT)
    try_("$sl dual ACTIVE static", (station(DT, d(0.01)), c), (c,), DT)
    try_("$sl dual ACTIVE live", (station(DT, d(0.01); phase=tv(0.1)), c), (c,), DT)
    try_("$sl dual ACTIVE no reference", (station(DT, d(0.01)), c), (c,), DT; refs=(nothing, nothing))
end
