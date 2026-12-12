# Unit U3 (2026-12-11), PROBE ONLY: the continued fraction's far region, |z| from 40 to 1e9 at 31 angles in [0, pi/2],
# against the 256-bit w (src/): Johnson's two shortcuts (|x| + y > 4000: w = i z / (sqrt(pi) (z^2 - 1/2)), relative
# error about 1/(2 |z|^4); > 1e7: w = i / (sqrt(pi) z), about 1/(2 |z|^2)) as src/ has them ("src"), and with the
# thresholds moved to 2e4 and 2e8 (src/ after the edit; "src" in a run on the edited tree).
# Run: numactl --cpunodebind=0 --membind=0 jl-U3 --project=. --threads=1 u3_far.jl
using Octopus, Printf
const O = Octopus
setprecision(BigFloat, 256)
@inline function cf_moved(zr::T, zi::T, t2, t1) where {T}
    ispi = T(O.FADDEEVA_WEIDEMAN_INVSQRTPI)
    x = abs(zr); y = zi; xs = zr
    if x + y > T(t2)
        if x + y > T(t1)
            if x > y
                yax = y / xs; denom = ispi / (xs + yax * y); return denom * yax, denom
            else
                xya = xs / y; denom = ispi / (xya * xs + y); return denom, denom * xya
            end
        else
            dr = xs * xs - y * y - T(0.5); di = 2 * xs * y
            denom = ispi / (dr * dr + di * di)
            return denom * (xs * di - y * dr), denom * (xs * dr + y * di)
        end
    end
    return O._faddeeva_w_cf_reim(zr, zi)
end
radii = [40.0, 100.0, 1.0e3, 3.0e3, 3999.0, 4001.0, 6.0e3, 9999.0, 1.0e4 + 1, 1.5e4, 2.0e4 - 1, 2.0e4 + 1, 3.0e4, 1.0e5, 1.0e6, 9.99e6, 1.001e7, 3.0e7, 9.99e7, 1.001e8, 2.0e8 - 1, 2.0e8 + 1, 1.0e9, 1.0e154, 1.0e300]
for T in (Float64, Float32)
    for (name, f) in (("src", (x, y) -> faddeeva_w_upper_reim(x, y)), ("moved 2e4/2e8 (test of the edit)", (x, y) -> cf_moved(x, y, 2.0e4, 2.0e8)))
        for r in radii
            isfinite(T(r)) || continue
            worst = 0.0
            for th in range(0, pi / 2; length=31)
                x, y = T(r * cos(th)), T(r * sin(th))
                ref = faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
                wr, wi = f(x, y)
                worst = max(worst, Float64(abs(Complex{BigFloat}(BigFloat(wr), BigFloat(wi)) - ref) / abs(ref)) / eps(T))
            end
            @printf("%-7s %-14s |z| = %-10g max %8.3g eps\n", T, name, r, worst)
        end
    end
end
