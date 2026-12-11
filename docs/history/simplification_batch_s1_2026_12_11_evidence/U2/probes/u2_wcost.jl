# U2: the 256-bit w(z)'s cost on the strong beam's costliest rows (unit U0's c6_costs: "strong beam round at IP, 3 slices
# (F-118)" Float64, 21.1 s of 256-bit run and 165.6 s of envX at N = 2000; "strong beam elliptic", the 110 x 12 um beam):
# the reference run at the class's turns on N particles, after a warm-up, with (a) U2's `faddeeva_w(::Complex{BigFloat})`
# and (b) unit M's `w_big` (Taylor's series below R_A at adaptive precision, the same asymptotic series above) installed
# in its place by `@eval` (probe only).
# Usage: U2_N=2000 jl-U2 --project=<tree> --threads=16 u2_wcost.jl <tree>
const TREE = ARGS[1]
ENV["OCTOPUS_TRIAGE_ONLY"] = "__u2_no_instance__"
using Octopus, Printf
const O = Octopus
redirect_stdout(devnull) do
    include(joinpath(TREE, "validation", "rounding_triage.jl"))
end
setprecision(BigFloat, 256)
const NU = parse(Int, get(ENV, "U2_N", "2000"))
const LOG2E = 1.4426950408889634
function w_taylor_m(z::Complex{BigFloat}, p::Int)
    r2 = Float64(abs2(z))
    wp = p + ceil(Int, LOG2E * r2 + 2 * log2(sqrt(r2) + 2)) + 40
    return setprecision(BigFloat, wp) do
        iz = im * Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
        iz2 = iz * iz
        te = one(Complex{BigFloat}); to = iz * 2 / sqrt(BigFloat(pi)); s = te + to; n = 0
        tol = BigFloat(2)^(-(p + 20))
        while true
            te *= iz2 / (BigFloat(n) / 2 + 1); to *= iz2 / (BigFloat(n + 1) / 2 + 1); s += te + to; n += 2
            (n > 4 * r2 + 20 && abs(te) + abs(to) < tol * abs(s)) && break
        end
        s
    end
end
function w_big_m(z::Complex{BigFloat})
    p = precision(BigFloat)
    r = abs(z) >= O._faddeeva_big_asymptotic_radius(p) ? O._faddeeva_big_asymptotic(z, p) : w_taylor_m(z, p)
    return Complex{BigFloat}(BigFloat(real(r)), BigFloat(imag(r)))
end
const ZS = Float64[]
const ZLOCK = ReentrantLock()
insts = Dict(i.label => i for i in all_instances())
function run_row(label, T)
    inst = insts[label]
    el = inst.build(T)
    ct = O._tracked_rounding_class(el).turns
    base = O._contract_default_initial_rep(NU, T)
    exact(T) do
        big_el = inst.bigbuild(el, T)
        tracked(big_el, CPU, widen_rep(prefix(base, 4), BigFloat), ct)        # warm-up
        t0 = time()
        tracked(big_el, CPU, widen_rep(base, BigFloat), ct)
        return time() - t0, ct
    end
end
rows = ("strong beam round at IP, 3 slices (F-118)", "strong beam elliptic", "strong beam round at IP, alpha (F-118)")
println("U2 w(z) cost: N = ", NU, ", threads ", Threads.nthreads(), ", tree ", TREE)
res = Dict{Tuple{String,Symbol},Float64}()
for label in rows
    t, ct = run_row(label, Float64)
    res[(label, :u2)] = t
    @printf("U2  | %-45s | Float64 | t=%d | 256-bit run %.2f s\n", label, ct, t)
    flush(stdout)
end
println("installing M's w_big")
@eval O.faddeeva_w(z::Complex{BigFloat}) = Main.w_big_m(z)
for label in rows
    t, ct = run_row(label, Float64)
    res[(label, :m)] = t
    @printf("M   | %-45s | Float64 | t=%d | 256-bit run %.2f s | U2 / M = %.3f\n", label, ct, t, res[(label, :u2)] / t)
    flush(stdout)
end
println("DONE")
