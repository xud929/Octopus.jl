# rv4_w_dual.jl (reviewer RV4, the faces' offset and Horner loop session, 2026-12-13): the ForwardDiff rule's
# derivatives through the Float64 w(z) (`ext/OctopusForwardDiffRules.jl`: the primal `faddeeva_w(zv)` read by w' at
# |z| < 1, the formed w' elsewhere), first and second, and the elliptic strong-beam kick's Jacobian on the host, digested
# per region, so two trees (the base and a unit's) can be compared by their digests: equal digests, every value equal to
# the bit. Grids: the series' region (|z| < 1), Weideman's (1 <= |z|, below the fraction), the fraction's, below the axis;
# the kick on F6's elliptic beam's particles (110 x 12 um).
# Usage: JULIA_LOAD_PATH=@:<env with ForwardDiff>:@stdlib [RV4_PRELUDE=<file>] jl --project=<tree> rv4_w_dual.jl
using Octopus, ForwardDiff, Printf, Random
const O = Octopus
haskey(ENV, "RV4_PRELUDE") && include(ENV["RV4_PRELUDE"])
tree = try readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`) catch; "?" end
println("# rv4_w_dual.jl on $(pkgdir(Octopus)) at $(tree); prelude ", get(ENV, "RV4_PRELUDE", "none"),
        "; the extension loaded: ", Base.get_extension(Octopus, :OctopusForwardDiffExt) !== nothing)
digest(v) = foldl((h, x) -> hash(reinterpret(UInt64, Float64(x)), h), v; init=UInt64(0))
w1(x, y) = ForwardDiff.jacobian(u -> collect(reim(faddeeva_w(complex(u[1], u[2])))), [x, y])
w2(x, y) = ForwardDiff.jacobian(u -> vec(ForwardDiff.jacobian(v -> collect(reim(faddeeva_w(complex(v[1], v[2])))), u)), [x, y])
rng = Random.Xoshiro(20261213)
pts = [(r * cos(t), r * sin(t)) for r in vcat(10.0 .^ range(-6, log10(0.999); length=60), range(1.0, 6.0; length=40),
       range(6.5, 30; length=20)) for t in range(0.0, pi; length=37)]
append!(pts, [(x, -y) for (x, y) in pts if y > 0.01])
for (lab, sel) in (("series |z| < 1, upper", p -> hypot(p...) < 1 && p[2] >= 0), ("1 <= |z| < 6.5, upper", p -> 1 <= hypot(p...) < 6.5 && p[2] >= 0),
                   ("|z| >= 6.5, upper", p -> hypot(p...) >= 6.5 && p[2] >= 0), ("below the axis", p -> p[2] < 0))
    q = filter(sel, pts)
    j1 = reduce(vcat, [vec(w1(p...)) for p in q]); j2 = reduce(vcat, [vec(w2(p...)) for p in q])
    @printf("DUAL %-24s %5d points  first derivatives digest %016x  second %016x\n", lab, length(q), digest(j1), digest(j2))
end
base = O._contract_default_initial_rep(400, Float64)
sig1, sig2 = 110.0e-6, 12.0e-6
J = reduce(vcat, [vec(ForwardDiff.jacobian(u -> collect(O._elliptic_gaussian_kick_principal(sig1, sig2, u[1], u[2])), [x, y]))
                  for (x, y) in zip(base.x, base.y)])
@printf("KICK elliptic 110 x 12 um, %d particles: Jacobian digest %016x\n", length(base.x), digest(J))
