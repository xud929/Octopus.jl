# R2 addendum-2 probe: survival first, on instances BETWEEN fix unit FX1's grid points. Random drift-kick-window
# magnets (both orders, L 0.4 to 2.5, angle 0.005 to 1.45 per pass, nst 1 to 9, k1 -3.5 to 3.5, K0/h near 1 or anywhere
# in the window, curved_order 8, sextupole sometimes), both precisions: the tree's class, the class point's survival
# (2000 particles, the class's turns, CPU), the on-axis departure. Reports every MEASURED class over a beam that loses
# a particle, and the counts per class family. SEED and N from ENV.
using Octopus, Random
const O = Octopus
Random.seed!(parse(Int, get(ENV, "SEED", "11")))
N = parse(Int, get(ENV, "N", "1500"))
alive(op, turns, T) = begin
    rep = O._contract_default_initial_rep(2000, T)
    track!(rep, (op,), turns; policy=CPUThreadsExecutionPolicy())
    x = coordinate_arrays(rep)
    count(i -> all(k -> isfinite(x[k][i]), 1:6), 1:2000)
end
fam = Dict{String,Int}()
bad = 0; nmeas = 0
for i in 1:N
    order = rand((2, 4)); L = rand((0.4, 1.0, 1.0, 2.5)); a = exp(log(0.005) + rand() * (log(1.45) - log(0.005)))
    nst = rand(1:9); k1 = rand() < 0.2 ? 0.0 : (rand() * 7 - 3.5)
    kf = rand() < 0.6 ? 1 + (rand() * 2 - 1) * 0.0015 : 0.5 + rand()
    k2 = rand() < 0.1 ? rand() * 10 - 5 : 0.0
    h = a / L
    kn = k2 == 0 ? (k1 == 0 ? (kf * h,) : (kf * h, k1)) : (kf * h, k1, k2)
    for T in (Float64, Float32)
        spec = O._cross_backend_in_precision(MultipoleSpec(L=L, h=h, kn=kn, nst=nst, integrator_order=order), T)
        op = try
            Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
                compile_runtime(spec)
            end
        catch e
            continue
        end
        route = typeof(op).parameters[9]
        (route === :drift_kick || O._dk_design_dies(op)) || continue
        c = O._cross_backend_rounding(op)
        key = (c.measured ? "measured " : "UNMEASURED ") * string(c.ulp_bound) * " " * first(c.regime, 40)
        fam[key] = get(fam, key, 0) + 1
        c.measured || continue
        global nmeas += 1
        n = alive(op, c.turns, T)
        if n < 2000
            global bad += 1
            println("MEASURED-DEAD order ", order, " L ", L, " angle ", a, " nst ", nst, " k1 ", k1, " K0/h ", kf, " k2 ", k2, " ", T,
                    " bound ", c.ulp_bound, " alive ", n, " departure ", O._dk_design_departure(op, 3), " regime ", first(c.regime, 60))
        end
    end
end
for (k, v) in sort(collect(fam); by=last, rev=true)
    println(v, "  ", k)
end
println("instances with a measured class ", nmeas, "; measured over a beam losing a particle ", bad)
