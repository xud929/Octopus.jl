# rv2_w_nearround_rows.jl (reviewer RV2, 2026-12-12): what the continued fraction's term count costs the instance set's
# Float64 strong-beam rows. Each near-round row (and two elliptic controls) read by the rounding reader on the CPU arm
# (`_rounding_read`, N = 2000, 3 turns, the element-boundary scale): the worst of px and py from the 256-bit result, in
# ulps of the scale, per turn, (1) on the tree and (2) with `_faddeeva_w_cf_reim` given one more term (nu + 1; an `@eval`
# in this process only, the 256-bit reference untouched: it never calls the Float64 function).
# Usage: julia --project=. --threads=4 rv2_w_nearround_rows.jl
using Octopus, Printf, Logging
const O = Octopus
labels = ["strong beam near round, eta 3e-4 (the series blend)", "strong beam near round, eta 5e-4", "strong beam near round, eta 0.001",
          "strong beam near round, eta 0.002", "added: strong beam near round, eta 0.005", "strong beam near round at the 0.01 eta edge",
          "strong beam near round beyond the 0.01 eta edge", "added: strong beam near round, eta 0.02", "added: strong beam near round, eta 0.05",
          "added: strong beam near round, eta 0.1", "added: strong beam near round, eta 0.2", "strong beam round at IP, alpha (F-118)",
          "strong beam round at IP, x-py (F-118)", "added: strong beam elliptic 60 x 20 um (eta 0.8)", "added: strong beam flat 200 x 3 um"]
insts = with_logger(() -> O._rounding_instances(Float64; labels=labels), NullLogger())
println("rows built: ", length(insts), " of ", length(labels))
function readall(tag)
    res = Dict{String,Vector{Float64}}()
    for inst in insts
        t0 = time()
        r = with_logger(NullLogger()) do
            O._rounding_read(inst.label, inst.element, Float64; turns=3, arms=:cpu, n=2000)
        end
        w = [maximum(x.d_cpu for x in r.rows if x.t == t && x.c in (:px, :py)) for t in 1:3]
        res[inst.label] = w
        @printf("  %-8s %-58s verified %-5s declared %-5s | px/py worst t1 %7.2f  t2 %7.2f  t3 %7.2f ulps of scale (%.0f s)\n",
                tag, inst.label, r.verified, r.declared !== nothing, w..., time() - t0)
        flush(stdout)
    end
    res
end
tree = readall("tree")
@eval O @inline function _faddeeva_w_cf_reim(zr::T, zi::T) where {T<:Real}
    ispi = T(FADDEEVA_WEIDEMAN_INVSQRTPI)
    x = abs(zr); y = zi; xs = zr
    if x + y > T(2.0e4)
        if x + y > T(2.0e8)
            if x > y
                yax = y / xs; denom = ispi / (xs + yax * y); return denom * yax, denom
            else
                xya = xs / y; denom = ispi / (xya * xs + y); return denom, denom * xya
            end
        else
            dr = xs * xs - y * y - T(0.5); di = 2 * xs * y; denom = ispi / (dr * dr + di * di)
            return denom * (xs * di - y * dr), denom * (xs * dr + y * di)
        end
    end
    c0, c1, c2, c3, c4 = T(3.9), T(11.398), T(0.08254), T(0.1421), T(0.2023)
    nu = floor(c0 + c1 / (c2 * x + c3 * y + c4)) + one(T)          # the one change: one more term
    wr = xs; wi = y
    nu = T(0.5) * (nu - one(T))
    while nu > T(0.4)
        invden = nu / (wr * wr + wi * wi)
        wr, wi = xs - wr * invden, y + wi * invden
        nu -= T(0.5)
    end
    invden = ispi / (wr * wr + wi * wi)
    return invden * wi, invden * wr
end
plus1 = Base.invokelatest(readall, "nu + 1")
println("summary: worst over t1..t3, tree -> nu + 1 (ratio)")
for inst in insts
    a = maximum(tree[inst.label]); b = maximum(plus1[inst.label])
    @printf("  %-58s %8.2f -> %8.2f  (%.2f)\n", inst.label, a, b, b / a)
end
