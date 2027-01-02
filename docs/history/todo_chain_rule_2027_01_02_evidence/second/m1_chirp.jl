# First order, seed = time in seconds. Stations whose phase terms cancel and a slow drift of volts behind or beside
# them, then a cavity by voltage with a PLAIN e0. Synchronous particle (z = 0). Electrons, 2.856 GHz.
#   chirp: n stations of V (1 + r t) at phases +phi, -phi, +phi ... + 2 pi f t
#   erl:   an injector of 5 MV (1 + r t) on crest, n stations +V and n stations -V at the same phase phi, a dump cavity
#   zero:  two bunchers at +pi/2 and -pi/2, then a station of V (1 + r t) on crest
include(joinpath(@__DIR__, "lib.jl"))
const ME, FS = 0.51099895e6, 2.856e9
const U = (1e-4, 1e-6, -1e-4, -3e-6, 0.0, 1e-3)
function build(kind_, ::Type{V}, t, r, phi, n, follow; w=V(2pi)*V(FS), vmain=V(5e8), vin=V(5e6)) where {V}
    TT = typeof(t); E1 = kind_ === :erl ? V(1e7) : V(1e8); e = E1 + zero(t); s = Any[]
    add(v, p) = (push!(s, ThinAcceleratingCavitySpec(V(FS); voltage=v, e0=e, mc2=V(ME), phase=p, numeric_type=TT)); e = e + v*cos(p))
    if kind_ === :chirp
        for k in 1:n; add(vmain*(1 + V(r)*t), (isodd(k) ? 1 : -1)*V(phi) + w*t); end
    elseif kind_ === :zero
        add(vmain/5, V(pi/2) + w*t); add(vmain/5, -V(pi/2) + w*t); add(vmain/5*(1 + V(r)*t), w*t)
    else
        add(vin*(1 + V(r)*t), w*t)
        for _ in 1:n; add(vmain, V(phi) + w*t); end
        for _ in 1:n; add(-vmain, V(phi) + w*t); end
    end
    push!(s, ThinRFCavitySpec(V(FS); voltage=kind_ === :erl ? V(5e6) : vmain, e0=follow ? e : O._primal(e), mc2=V(ME), phase=V(0.2), numeric_type=TT))
    return Tuple(s)
end
p1(x) = x isa FD.Dual ? Float64(FD.partials(x)[1]) : 0.0
seed(::Type{V}) where {V} = FD.Dual{Nothing}(zero(V), one(V))
hiding(kind_, V, phi, n, rule; kw...) = begin          # largest accepted relative drift, by bisection on the walk
    f(r) = (w = walk(build(kind_, V, seed(V), r, phi, n, false; kw...)); all(x -> getproperty(x, rule), w))
    lo, hi = -14.0, 9.0
    f(10.0^lo) || return 0.0
    for _ in 1:30; m = (lo + hi)/2; f(10.0^m) ? (lo = m) : (hi = m); end
    10.0^lo
end
cases = [(:chirp, V, phi, n) for V in (Float64, Float32) for (phi, n) in ((0.0, 10), (0.01, 10), (0.05, 2), (0.35, 2), (0.35, 10), (1.0, 10))]
append!(cases, [(:erl, V, phi, n) for V in (Float64, Float32) for (phi, n) in ((0.0, 2), (0.05, 2), (0.35, 2), (0.35, 5))])
append!(cases, [(:zero, V, 0.0, 0) for V in (Float64, Float32)])
println("largest relative drift r (1/s) of the volts that a plain e0 still passes: patch | compiled exit alone | followed alone | strict | local")
for (k, V, phi, n) in cases
    println(rpad("$k $V phi=$phi n=$n", 34), join([@sprintf("%10.3g", hiding(k, V, phi, n, q)) for q in (:new, :compiled, :followed, :strict, :local_)], " |")); flush(stdout)
end
println("\nreal tasks at 0.8 of that drift, plain e0 against the followed line and against central differences with the phases held")
for (k, V, phi, n) in ((:chirp, Float64, 0.35, 2), (:chirp, Float64, 0.35, 10), (:chirp, Float32, 0.35, 2), (:erl, Float64, 0.35, 2), (:erl, Float32, 0.35, 2), (:erl, Float64, 0.05, 2), (:zero, Float64, 0.0, 0), (:zero, Float32, 0.0, 0))
    r = 0.8hiding(k, V, phi, n, :new); t = seed(V)
    (tp, y), (tf, x) = go(build(k, V, t, r, phi, n, false); u=U), go(build(k, V, t, r, phi, n, true); u=U)
    h = 1e-3/r
    num(s) = last(go(build(k, Float64, s, r, phi, n, true; w=0.0); u=U))[6]
    nd = (num(h) - num(-h))/2h
    a, b = p1(y[6]), p1(x[6])
    @printf("%-6s %-8s phi=%-5g n=%-3d r=%-9.3g plain: %s pz'=%-12.5g follow: %s pz'=%-12.5g numeric %-12.5g | error plain %6.1f %%  followed %8.2g %%\n", k, V, phi, n, r, short(tp), a, short(tf), b, nd, 100abs(a/nd - 1), 100abs(b/nd - 1)); flush(stdout)
end
