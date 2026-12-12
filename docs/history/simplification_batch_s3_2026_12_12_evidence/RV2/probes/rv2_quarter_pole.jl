# rv2_quarter_pole.jl (reviewer RV2, 2026-12-12): unit F2's finding (1) (its report: a stepped body with a kick at
# 1.5705 rad per body step reads 1.87e5 to 3.58e5 ulps inside the quarter turn's guard, against its bounds 65536 /
# 32768) read across the step angle a towards and past pi/2: is it a value near an edge or a pole, where no finite
# bound holds? Per a, the stepped body of F2's scan (L 1, h = b0 = 4a, k1 0.1, nst 2, order 2: a rad per body step)
# and the plain bend (L 1, h = b0 = a, one step, no kick), Float64, the CPU arm, N = 400, 1 turn: the worst distance
# from exact in ulps of the element-boundary scale, its coordinate, and that over the declared bound 65536; then
# (pi/2 - a) times the worst, constant where the error goes as 1/(pi/2 - a). Usage: julia --project=. rv2_quarter_pole.jl
using Octopus, Printf, Logging
const O = Octopus
const T = Float64
as = (1.5600, 1.5690, 1.5700, 1.5704, 1.5705, 1.5706, 1.5707, 1.57075, 1.57078, 1.570795, Float64(pi) / 2, 1.5708, 1.5710,
      1.5720, 1.5800)
for (name, mk) in (("stepped body with a kick (h = b0 = 4a, k1 0.1, nst 2)", a -> SBendSpec(L=1.0, h=4a, b0=4a, k1=0.1, nst=2)),
                   ("plain bend (h = b0 = a)", a -> SBendSpec(L=1.0, h=a, b0=a)))
    println("# ", name)
    for a in as
        el = O._cross_backend_in_precision(mk(a), T)
        r = with_logger(NullLogger()) do
            O._rounding_read("quarter pole a $(a)", el, T; turns=1, arms=:cpu, n=400)
        end
        j = argmax([isnan(x.d_cpu) ? 0.0 : x.d_cpu for x in r.rows]); w = r.rows[j]
        @printf("  a %-18s pi/2 - a %+.3e  declared %-5s worst %10.4g ulps (%s), over 65536 %8.3g, (pi/2 - a) x worst %+.3g\n",
                repr(a), pi / 2 - a, r.declared !== nothing, w.d_cpu, w.c, w.d_cpu / 65536, (pi / 2 - a) * w.d_cpu)
        flush(stdout)
    end
end
