# Random search for both errors of the rule. usage: julia ... fuzz.jl TYPE ORDER LINES SEED  (TYPE Float64, Float32 or mixed)
# One plan of a line is evaluated twice by the same code. In BigFloat it gives the exact energies and partials, in the
# working precision it gives the numbers a user would write into the specs. The checks run through `walk`, the loop
# of the package. Reported: refused correct lines (own sums where terms cancel, and plain energies behind roundoff, which
# the strict rule refuses by decision, see remedy.jl), then the two false acceptances. A plain last energy behind a real
# derivative may pass only where the compiled exit has lost it (every partial exactly zero). A wrong partial may pass
# only within the tolerance of the values of the compiled exit.
include(joinpath(@__DIR__, "lib.jl"))
setprecision(BigFloat, 320)
const KIND, ORD, LINES, SEED = ARGS[1], parse(Int, ARGS[2]), parse(Int, ARGS[3]), parse(Int, ARGS[4])
const LOW = parse(Float64, get(ENV, "LOW", "-3"))      # smallest log10(gamma - 1) of the first cavity
each(f, x::FD.Dual{T}) where {T} = FD.Dual{T}(each(f, FD.value(x)), FD.Partials(map(y -> each(f, y), FD.partials(x).values)))
each(f, x) = f(x)
zipped(f, x::FD.Dual{T}, y::FD.Dual{T}) where {T} = FD.Dual{T}(zipped(f, FD.value(x), FD.value(y)), FD.Partials(map((a, b) -> zipped(f, a, b), FD.partials(x).values, FD.partials(y).values)))
zipped(f, x, y) = f(x, y)
f32(x) = Float64(Float32(x))
nparts = (3, 5, 3)[ORD]
# a literal: value and partials that every precision holds exactly
function lit(W, v, p)
    ORD == 1 && return D(W(v), W(p[1]), W(p[2]), W(p[3]))
    ORD == 2 && return D(D(W(v), W(p[1]), W(p[2])), D(W(p[1]), W(p[3]), W(p[4])), D(W(p[2]), W(p[4]), W(p[5])))
    return D(D(D(W(v), W(p[1])), D(W(p[1]), W(p[2]))), D(D(W(p[1]), W(p[2])), D(W(p[2]), W(p[3]))))
end
plain(W, v) = lit(W, v, zeros(nparts))
parts(rng, v; wide=ORD == 1 ? 6 : 2) = rand(rng) < 0.3 ? zeros(nparts) : [rand(rng) < 0.4 ? 0.0 : f32(v*randn(rng)*10.0^(wide*(2rand(rng) - 1))) for _ in 1:nparts]
function draw(rng)
    strength = rand(rng, Bool)
    m0 = f32(rand(rng, (938.27208816e6, 0.51099895e6, 1e9*rand(rng))))
    g0 = f32(1 + 10.0^(LOW + (4 - LOW)*rand(rng)))
    clock = rand(rng, Bool)                       # one seed is the time in seconds
    stations = Any[]
    for _ in 1:rand(rng, 1:4)
        size_ = f32((rand(rng, Bool) ? 1 : -1)*0.3*rand(rng)*(1 - 1/g0))
        st = (; size=size_, scaled=rand(rng) < 0.3, parts=parts(rng, size_), quarter=rand(rng, (0, 0, 1, 3, 2, 5)),
              periods=rand(rng, (0, 0, 1, rand(rng, 1:20), rand(rng, 1:1000))), offset=rand(rng) < 0.3 ? f32(rand(rng)) : 0.0,
              pparts=parts(rng, 1.0), clock, freq=rand(rng, (394.0e6, 2856.0e6)))
        # pairs that give the energy back leave only the roundoff of their partials
        pair = rand(rng) < 0.6 ? (rand(rng, Bool) ? :sign : :half) : :none
        push!(stations, merge(st, (; flip=:none)))
        pair === :none || push!(stations, merge(st, (; flip=pair)))
    end
    rand(rng) < 0.3 && shuffle!(rng, stations)
    # Most lines are written in one way. `noisy` keeps the roundoff of a phase with many periods, as the compiled exit
    # does, `clean` has exact energies at the stations, and `any` changes from one station to the next.
    family = rand(rng, (:noisy, :noisy, :clean, :clean, :any))
    pick_(from) = rand(rng, from)
    styles = [(; ring=rand(rng) < 0.3, ptc=rand(rng) < 0.3,
               style=family === :noisy ? pick_((:user, :copy)) : family === :clean ? :exact : pick_((:user, :copy, :exact)),
               rstyle=family === :noisy ? pick_((:user, :copy, :exact)) : family === :clean ? pick_((:copy, :exact)) : pick_((:user, :copy, :exact))) for _ in 1:length(stations) + 1]
    if get(ENV, "ONEWAY", "") != ""          # every energy of the line is written in the same way
        way = rand(rng, (:user, :copy, :exact))
        styles = [merge(s, (; style=way, rstyle=way)) for s in styles]; family = :noisy
    end
    return (; strength, m0, g0, mparts=parts(rng, m0), eparts=parts(rng, g0), together=rand(rng) < 0.6, stations, styles, family, clock,
              moved=rand(rng, 1:nparts), kind=KIND == "mixed" ? [rand(rng, (Float32, Float64)) for _ in 1:20] : [])
end
phase(W, s) = begin
    piW = W(pi)
    # whole periods as 2 pi n, or as 2 pi f t with f t = n
    whole = s.clock ? W(2)*piW*W(s.freq)*(W(s.periods)/W(s.freq)) : W(2)*piW*W(s.periods)
    turns = (W(s.quarter + (s.flip === :half ? 2 : 0))*piW/W(2) + whole) + W(s.offset)
    p = s.clock ? [Float64(0); zeros(nparts - 1)] : s.pparts
    x = lit(W, 0.0, p) + turns
    s.clock && (x = x + W(2)*piW*W(s.freq)*lit(W, 0.0, [1.0; zeros(nparts - 1)]))
    return x
end
amp(W, s, scale) = (a = s.scaled ? plain(W, s.size) : lit(W, s.size, s.clock ? [f32(s.size*1e-4); zeros(nparts - 1)] : s.parts); s.flip === :sign ? -a*scale : a*scale)
mom(g) = sqrt((g - 1)*(g + 1))
sz(x) = each(abs, x)
function szcos(p)
    c, s, q = abs(cos(O._primal(p))), abs(sin(O._primal(p))), sz(p - O._primal(p))
    (c < 1e-70) && (c = zero(c)); (s < 1e-70) && (s = zero(s))
    return c*cosh(q) + s*sinh(q)
end
# the exact cosine: at a quarter period one factor is zero, and not the rounding of pi
function coswave(p)
    c, s = cos(O._primal(p)), sin(O._primal(p)); q = p - O._primal(p)
    abs(c) < 1e-70 && (c = zero(c)); abs(s) < 1e-70 && (s = zero(s))
    return c*cos(q) - s*sin(q)
end
# the exact line, and the size of everything that was added
function exact(plan)
    W = BigFloat
    m = lit(W, plan.m0, plan.mparts)
    e = plan.strength ? lit(W, plan.g0, plan.eparts) : plan.together ? W(plan.g0)*m : lit(W, plan.m0, plan.mparts)*W(plan.g0) + lit(W, 0.0, plan.eparts .* plan.m0)
    out = [e]; scale = plan.strength ? sz(e) : sz(e)/(2O._primal(m) - sz(m)); sizes = [scale]
    for s in plan.stations
        p = phase(W, s)
        if plan.strength
            a = amp(W, s, 1); scale = scale + sz(a)*sz(mom(e))*szcos(p); e = e + a*mom(e)*coswave(p)
        else
            v = amp(W, s, m*W(plan.g0)); scale = scale + sz(v)*szcos(p)/(2O._primal(m) - sz(m)); e = e + v*coswave(p)
        end
        push!(out, e); push!(sizes, scale)
    end
    # a component that cancels exactly is the rounding of pi in 320 bits
    clean(x, s) = zipped((a, b) -> abs(a) <= 1e-60*b ? zero(a) : a, x, s)
    out = map((x, s) -> clean(x, plan.strength ? s : s*sz(m)), out, sizes)
    return m, out, sizes
end
to(V, x) = each(y -> V(y), x)
function specs(plan, V, m_, ideal, sizes_; last_=:style, shift=nothing)
    T = typeof(lit(V === Float32 && KIND == "Float32" ? Float32 : Float64, 1.0, zeros(nparts)))
    W(k) = KIND == "mixed" ? plan.kind[k] : V
    U = KIND == "mixed" ? Float64 : V
    m = lit(W(1), plan.m0, plan.mparts)
    e = plan.strength ? lit(U, plan.g0, plan.eparts) : plan.together ? U(plan.g0)*m : lit(U, plan.m0, plan.mparts)*U(plan.g0) + lit(U, 0.0, plan.eparts .* plan.m0)
    list = Any[]; prev = nothing
    # `prev` is the exit of the last cavity as its compile holds it
    declare(style, k) = style === :copy && prev !== nothing ? (plan.strength ? prev : prev*m) : style === :exact && k > 1 ? to(W(k + 1), ideal[k]) : to(W(k + 1), e)
    ringspec(x, k, ptc) = plan.strength ? (ptc ? RFCavitySpec(; L=0.25, frequency=F, strength=0.02, gamma0=x, numeric_type=T) : ThinRFCavitySpec(F; strength=0.02, gamma0=x, numeric_type=T)) :
        ptc ? RFCavitySpec(; L=0.25, frequency=F, voltage=1e6, e0=x, mc2=m, numeric_type=T) : ThinRFCavitySpec(F; voltage=1e6, e0=x, mc2=m, numeric_type=T)
    for (k, s) in enumerate(plan.stations)
        st = plan.styles[k]
        if st.ring
            r = ringspec(declare(st.rstyle, k), k, st.ptc); push!(list, r)
            prev === nothing && (prev = st.ptc ? O._ptc_chain_gamma(r, nothing)[1] : compile_runtime(r).gamma0)
        end
        x = declare(st.style, k); p = phase(U, s)
        if plan.strength
            a = amp(U, s, 1)
            push!(list, ThinAcceleratingCavitySpec(F; strength=a, gamma0=x, phase=p, numeric_type=T)); e = e + a*mom(e)*cos(p)
        else
            v = amp(U, s, m*U(plan.g0))
            push!(list, ThinAcceleratingCavitySpec(F; voltage=v, e0=x, mc2=m, phase=p, numeric_type=T)); e = e + v*cos(p)
        end
        prev = compile_runtime(list[end]).gamma1
    end
    k = length(plan.stations) + 1; st = plan.styles[k]
    if last_ === :style
        push!(list, ringspec(declare(st.rstyle, k), k, st.ptc))
    else
        gamma = plan.strength ? ideal[end] : ideal[end]/m_
        gamma = plan.strength ? gamma : zipped((a, b) -> abs(a) <= 1e-60*b ? zero(a) : a, gamma, sizes_[end])
        x = last_ === :plain ? to(W(k + 1), O._primal(gamma)) : to(W(k + 1), gamma)
        shift === nothing || (x = each(identity, x) + shift)
        push!(list, ThinRFCavitySpec(F; strength=0.02, gamma0=x, numeric_type=T))
    end
    return Tuple(list), T
end
function unit(k)   # the dual with a one in partial k
    z = zeros(nparts); z[k] = 1.0
    return lit(Float64, 0.0, z)
end
pick(x) = comps(x)[2:end]
function main()
    V = KIND == "Float32" ? Float32 : Float64; ep = KIND == "Float64" ? eps() : Float64(eps(Float32))
    lost = lostaccepted = lostleft = 0; lostworst = 0.0; lostplan = nothing
    hardn = hardrefused = anyn = anyrefused = 0; n = refused = plain_ok = plain_n = skipped = 0; closest = 0.0; shown = 0
    moved = hidden = offexit = 0; worst = 0.0; worstrel = 0.0; least = Inf; badrel = 0; worstbad = 0.0; leastkeep = Inf; worstplan = nothing
    for i in 1:LINES
        rng = MersenneTwister(1_000_000SEED + i)
        plan = draw(rng)
        m, ideal, sizes = exact(plan)
        all(x -> O._primal(plan.strength ? x : x/m) > 1.0005, ideal) || (skipped += 1; continue)
        gamma = plan.strength ? ideal[end] : zipped((a, b) -> abs(a) <= 1e-60*b ? zero(a) : a, ideal[end]/m, sizes[end])
        S = pick(to(Float64, sizes[end])); P = pick(to(Float64, gamma))
        # off a quarter period the rounding of a phase with many periods is no part of the rule
        hard = any(s -> s.offset != 0 && (s.periods > 0 || s.flip === :half || s.quarter > 1), plan.stations)
        none = all(j -> abs(P[j]) <= 1e-60*S[j], eachindex(P))
        for last_ in (:style, none ? :plain : :ideal)
            l, T = try specs(plan, V, m, ideal, sizes; last_) catch err; err isa ArgumentError || rethrow(); skipped += 1; break end
            ws = try walk(l) catch err; err isa ArgumentError || rethrow(); skipped += 1; break end
            all(w -> w.ok, ws) || (skipped += 1; break)
            hard && (hardn += 1; hardrefused += !all(w -> w.agree, ws); continue)
            plan.family === :any && (anyn += 1; anyrefused += !all(w -> w.agree, ws); continue)
            n += 1; last_ === :plain && (plain_n += 1)
            foreach(w -> w.agree && (closest = max(closest, w.q)), ws)
            if !all(w -> w.agree, ws)
                refused += 1
                if (shown += 1) <= 3
                    w = ws[findfirst(w -> !w.agree, ws)]
                    println("  refused correct line $i last=$last_ strength=$(plan.strength) link $(findfirst(w -> !w.agree, ws)) of $(length(ws)) gamma=$(O._primal(w.b)) a=$(pick(w.a)) b=$(pick(w.b)) bound=$(16w.e .* pick(w.S)) styles=$(map(s -> (s.ring, s.style, s.rstyle), plan.styles)) stations=$(map(s -> (s.size, s.scaled, s.quarter, s.periods, s.offset, s.flip, s.clock), plan.stations))")
                end
            end
        end
        # A plain last energy behind a derivative that is not zero.
        if !none
            l, T = try specs(plan, V, m, ideal, sizes; last_=:plain) catch err; err isa ArgumentError || rethrow(); continue end
            ws = try walk(l) catch err; err isa ArgumentError || rethrow(); continue end
            if all(w -> w.ok, ws) && all(w -> w.agree, ws[1:end-1])
                lost += 1
                if ws[end].agree
                    lostaccepted += 1; lostleft += any(!iszero, pick(ws[end].b))
                    for j in eachindex(P)
                        Sj = S[j] + sum(w -> abs(pick(w.a)[j]), ws); P[j] == 0 && continue
                        abs(P[j])/Sj/ep > lostworst && (lostworst = abs(P[j])/Sj/ep; lostplan = (i, j, P[j], S[j], pick(ws[end].b)[j]))
                    end
                end
            end
        end
        # A wrong partial in the last declaration.
        k = plan.moved; S[k] > 0 || continue
        for _ in 1:3
            delta = S[k]*10.0^(-19 + 19rand(rng))*(rand(rng, Bool) ? 1 : -1)
            l, T = try specs(plan, V, m, ideal, sizes; last_=:ideal, shift=delta*unit(k)) catch err; err isa ArgumentError || rethrow(); break end
            ws = try walk(l) catch err; err isa ArgumentError || rethrow(); break end
            all(w -> w.ok, ws) && all(w -> w.agree, ws[1:end-1]) || break
            moved += 1
            j = findfirst(!=(0), pick(unit(k)))
            a_ = pick(O._chain_number(O.param(l[end], :gamma0)))[j]
            true_ = Float64(abs(BigFloat(a_) - comps_big(gamma)[1 + j]))
            true_ == 0 && continue
            # the terms and the declared energies, which may carry the noise of a phase with many periods
            Sj = S[j] + sum(w -> abs(pick(w.a)[j]), ws)
            rel = true_/abs(P[j])
            if ws[end].agree
                b_ = pick(ws[end].b)[j]
                c_ = pick(ws[end].a)[j]; offexit += abs(c_ - b_) > (1e-10 + 4ws[end].e)*(abs(c_) + abs(b_))*(1 + 1e-12)   # as compiled
                over = true_ - 2e-10*abs(P[j]) - 8ep*abs(P[j])   # what the tolerance of the values does not cover
                over > 0 && (worst = max(worst, over/Sj/ep); hidden += 1)
                noise = Float64(abs(BigFloat(pick(ws[end].b)[j]) - comps_big(gamma)[1 + j]))   # of the line that copies every exit
                rel > 1e-6 && true_ > 2noise && (badrel += 1; true_/Sj/ep > worstbad && (worstbad = true_/Sj/ep; worstplan = (i, j, true_, P[j], S[j], a_, pick(ws[end].b)[j], 16ws[end].e*pick(ws[end].S)[j])))
            else
                least = min(least, rel); leastkeep = min(leastkeep, true_/Sj/ep)
            end
        end
    end
    println("$KIND order $ORD seed $SEED: $n correct lines ($plain_n with a plain last energy, $skipped skipped), refused $refused, and refused $hardrefused of $hardn with a large phase off a quarter period, $anyrefused of $anyn that change the way, closest to the limit $(round(closest; sigdigits=3)) | ",
            "$moved wrong partials: accepted farther than the tolerance from the compiled exit $offexit, accepted beyond the tolerance of the values $hidden, largest $(round(worst; sigdigits=3)) eps of the terms; of these wrong by more than 1e-6 of the partial and by more than twice the error of the followed line $badrel, largest $(round(worstbad; sigdigits=3)) eps; ",
            "smallest refused error $(round(least; sigdigits=3)) of the partial, $(round(leastkeep; sigdigits=3)) eps of the terms")
    println("    a plain last energy behind a real derivative: $lost lines, accepted $lostaccepted, of these with a partial left in the compiled exit $lostleft, the largest partial lost $(round(lostworst; sigdigits=3)) eps of the terms $lostplan")
    println("    worst (line, partial, error, exact partial, size of the terms, declared, exit, bound): $worstplan")
end
comps_big(x::FD.Dual) = BigFloat[comps_big(FD.value(x)); reduce(vcat, map(comps_big, collect(FD.partials(x).values)))]
comps_big(x) = [BigFloat(x)]
main()
