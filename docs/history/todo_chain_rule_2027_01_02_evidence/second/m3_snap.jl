# The snapping and the "either of two exits". Seeds in the phase (1 rad) or in time (s).
include(joinpath(@__DIR__, "lib.jl"))
const T64 = typeof(D(1.0, 1.0)); const T32 = FD.Dual{Nothing,Float32,1}
p1(x) = Float64(FD.partials(x)[1])
ok(l, r=:new) = all(w -> w.ok && getproperty(w, r), walk(l))
println("1. Largest distance from crest (rad) at which a plain energy passes although the phase is seeded")
for (name, V, T) in (("Float64", Float64, T64), ("Float32", Float32, T32)), n in (1, 100, 2000, 6000, 10^5, 10^8, 10^11, 3*10^12)
    V === Float32 && n > 10^5 && continue
    best = 0.0; lost = 0.0; rel = 0.0
    for k in 0:40
        base = V(2pi*big(n)); p = base
        for _ in 1:k; p = nextfloat(p); end
        d = Float64(rem2pi(big(p), RoundNearest))
        s = acc(V(0.01), T(p, FD.Partials((one(V),))); g=V(3), numeric_type=T)
        e = g1(s); l = (s, ring(FD.value(e); a=V(0.02), phase=V(0.2), numeric_type=T))
        ok(l) && abs(d) > best && (best = abs(d); lost = p1(e); rel = Float64(d))
    end
    println("  $name n=$n: $best rad = $(rad2deg(best)) deg, lost dgamma/dphase = $lost of $(0.01*3*sqrt(8)/3) on the slope; one unit of the phase is $(eps(V(2pi*big(n))))")
end
println("2. A Float32 line, phase 2 pi 6000 + d. Real task, derivative in the phase, particle at z = 0. Central differences in Float64 at the same Float32 phase")
for k in (1, 2)
    p = Float32(2pi*6000); for _ in 1:k; p = nextfloat(p); end
    s = acc(0.01f0, T32(p, FD.Partials((1f0,))); g=3f0, numeric_type=T32); e = g1(s)
    (tp, y), (tf, x) = go((s, ring(FD.value(e); a=0.02f0, phase=0.2f0, numeric_type=T32)); u=AT0), go((s, ring(e; a=0.02f0, phase=0.2f0, numeric_type=T32)); u=AT0)
    num(h) = last(go((q = acc(0.01, Float64(p) + h); (q, ring(g1(q)))); u=AT0))[6]
    nd = (num(1e-4) - num(-1e-4))/2e-4
    println("  offset $(Float64(rem2pi(big(p), RoundNearest))) rad: plain $(short(tp)) pz'=$(p1(y[6])) | follow $(short(tf)) pz'=$(p1(x[6])) | numeric $nd | strict rule on plain: $(ok((s, ring(FD.value(e); a=0.02f0, phase=0.2f0, numeric_type=T32)), :strict))")
end
println("3. A Float32 phase stored in Float64, 2 pi n rounded to Float32, plain energy (the offset is real in the stored number)")
for n in (1, 10, 100, 1000)
    s = acc(0.01, D(Float64(Float32(2pi*n)), 1.0)); e = g1(s)
    println("  n=$n offset $(Float64(rem2pi(big(Float32(2pi*n)), RoundNearest))): patch ", ok((s, ring(FD.value(e); numeric_type=T64))), " follow ", ok((s, ring(e))))
end
println("4. Either of two: the linac of R1 with k whole periods in station k, and a drift that equals the roundoff of the phases")
const ME, E1, V0, FS = 0.51099895e6, 1e8, 5e8, 2.856e9
function linac(t, r, follow; w=2pi*FS, per=k -> 2pi*k)
    TT = typeof(t); e = E1 + zero(t); s = Any[]
    for k in 1:10
        v, p = V0*(1 + r*t), w*t + per(k)
        push!(s, ThinAcceleratingCavitySpec(FS; voltage=v, e0=e, mc2=ME, phase=p, numeric_type=TT)); e = e + v*cos(p)
    end
    push!(s, ThinRFCavitySpec(FS; voltage=V0, e0=follow ? e : O._primal(e), mc2=ME, phase=0.2, numeric_type=TT)); Tuple(s)
end
U = (1e-4, 1e-6, -1e-4, -3e-6, 0.0, 1e-3); t = D(0.0, 1.0)
for (name, per) in (("2 pi k", k -> 2pi*k), ("2 pi 20 k", k -> 2pi*20k), ("2 pi 3", k -> 2pi*3), ("2 pi 1000", k -> 2pi*1000))
    w0 = walk(linac(t, 0.0, false; per))[end]; R = comps(w0.b)[2]; r0 = -R/(10V0/ME)
    acc_ = [f for f in range(0.0, 2.0; length=4001) if ok(linac(t, f*r0, false; per)) && f != 0]
    isempty(acc_) && (println("  $name: residue as a drift $r0 /s, no other drift passes"); continue)
    r = acc_[argmin(abs.(acc_ .- 1))]*r0
    (tp, y), (tf, x) = go(linac(t, r, false; per); u=U), go(linac(t, r, true; per); u=U)
    num(s) = last(go(linac(s, r, true; w=0.0, per=k -> 0.0); u=U))[6]; h = 1e-3/abs(r); nd = (num(h) - num(-h))/2h
    println("  $name: drifts from $(minimum(acc_)*r0) to $(maximum(acc_)*r0) /s pass. At $r: plain $(short(tp)) pz'=$(p1(y[6])) follow $(short(tf)) pz'=$(p1(x[6])) numeric $nd error $(100abs(p1(y[6])/nd - 1)) %, strict accepts: $(ok(linac(t, r, false; per), :strict))")
end
println("5. L and f seeded, n periods: f seeded in Hz with phase 2 pi f t0")
for (t0, d) in ((1e-6, 0.0), (1e-3, 1e-9), (1.0, 1e-6), (1.0, 4e-6), (100.0, 4e-4))
    f = D(FS, 1.0); p = 2pi*f*t0 + d; s = ThinAcceleratingCavitySpec(f; strength=0.01, gamma0=3.0, phase=p); e = g1(s)
    println("  t0=$t0 s, offset from crest $(Float64(rem2pi(big(O._primal(p)), RoundNearest))) rad: dgamma/df=$(p1(e)) plain passes: patch ", ok((s, ring(FD.value(e); numeric_type=T64))), " strict ", ok((s, ring(FD.value(e); numeric_type=T64)), :strict))
end
