# Independent check of OCT-DUAL-BEAM. It fails on a tree without the repair (MethodError) and on one that drops the
# derivative of an exit energy the Beam has to store as a plain number.
include(joinpath(@__DIR__, "common.jl"))
const REF = ReferenceParticle(; charge=1.0, mc2=1.0e9, E0=3.0e9)
function through(line, carrier, q::NTuple{6,T}) where {T}
    r = Phase6DRep(map(v -> [v], q)...)
    obj = carrier === :bare ? r : carrier === :coordinate ? Beam(r, CPUThreadsBackend) : Beam(r, CPUThreadsBackend; reference=REF, npart=1.0e10)
    execute!(TrackingTask(line), obj; turns=1)
    return [only(c) for c in (r.x, r.px, r.y, r.py, r.z, r.pz)]
end
cavity(s) = ThinRFCavitySpec(394e6; strength=s, gamma0=3.0, phase=0.31)
point(z) = ntuple(i -> i == 5 ? z : oftype(z, Q[i]), 6)
for carrier in (:bare, :coordinate, :referenced)
    f(v) = through((cavity(v[1]),), carrier, point(v[2]))
    at = [0.01, Q[5]]
    J = D.jacobian(f, at)
    fd = hcat([(f(at .+ H .* (1:2 .== k)) .- f(at .- H .* (1:2 .== k))) ./ 2H for k in 1:2]...)
    need(maximum(abs, fd) > 0.1 && maximum(abs, J .- fd) < 1e-8, "$carrier: derivative in strength and z")
    need(f(at) == through((cavity(0.01),), :bare, Q), "$carrier: numeric run equals the bare one")
    need(J == D.jacobian(v -> through((cavity(v[1]),), :bare, point(v[2])), at), "$carrier: same derivative as bare")
end
T = D.Dual{Nothing,Float64,1}
station(s) = (ThinAcceleratingCavitySpec(394e6; strength=s, gamma0=3.0, phase=0.31),)
r = Phase6DRep(map(v -> [T(v)], Q)...)
e = refused(() -> execute!(TrackingTask(station(D.Dual(0.01, 1.0))), Beam(r, CPUThreadsBackend; reference=REF, npart=1.0e10)))
need(e isa ArgumentError && all(map((c, v) -> D.value(only(c)) == v, (r.x, r.px, r.y, r.py, r.z, r.pz), Q)),
     "a seeded exit energy is refused before any coordinate moves")
need(through(station(D.Dual(0.01, 1.0)), :bare, map(T, Q)) isa Vector, "the remedy, bare coordinates, tracks")
println("BEAM VERIFIED")
