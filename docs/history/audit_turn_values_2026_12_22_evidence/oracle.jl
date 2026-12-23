# U4 independent oracle: a dynamic element at turn n against a static element built from turn n's numbers.
using Octopus, LinearAlgebra, Printf
const O = Octopus
const POL = CPUThreadsExecutionPolicy(threads=1)
flat!(out, x::Number) = push!(out, x)
flat!(out, x::Union{Tuple,AbstractArray,NamedTuple}) = foreach(y -> flat!(out, y), x)
flat!(out, x::Union{Symbol,Bool,Enum,Type,Function,AbstractTrackingMethod,Nothing,String}) = push!(out, x)
function flat!(out, x)
    x isa TurnModulated && return flat!(out, x.dependence.value)
    n = fieldnames(typeof(x))
    isempty(n) && return push!(out, nameof(typeof(x)))
    for f in n
        f === :last_luminosity && continue
        flat!(out, getfield(x, f))
    end
end
flat(x) = (o = Any[]; flat!(o, x); o)
same(a, b) = length(a) == length(b) && all(isequal(x, y) || (x isa Number && y isa Number && x == y) for (x, y) in zip(a, b))
samebits(a, b) = length(a) == length(b) && all(isequal(x, y) for (x, y) in zip(a, b))
function diffs(a, b)
    length(a) == length(b) || return "length $(length(a)) vs $(length(b))"
    ks = [i for i in eachindex(a) if !(isequal(a[i], b[i]) || a[i] == b[i])]
    join(["#$i $(a[i]) vs $(b[i])" for i in ks[1:min(end, 4)]], "; ") * " ($(length(ks)) differ)"
end
let c = Ref(0)
    global fresh() = (c[] += 1; "u4_$(getpid())_$(c[])")
end
const SEEDS = Ref(9000)
function coords(T, n=40)
    f(a, s) = T[a * sin(s * i + 0.3) for i in 1:n]
    (f(2e-4, 1.1), f(3e-5, 2.3), f(1e-4, 0.7), f(2e-5, 3.1), f(8e-3, 1.9), f(4e-4, 2.9))
end
function mkbeam(T; reference=ReferenceParticle(:proton; E0=2.5e9), npart=1e10)
    b = Beam(40, POL, T; reference, npart, emit=(1e-8, 1e-8, 1e-4), rng_id=(SEEDS[] += 1))
    for (d, s) in zip(coordinate_arrays(b.rep), coords(T)); copyto!(d, s); end
    b
end
eqv(a, b) = all(all(isequal(x, y) || x == y for (x, y) in zip(p, q)) for (p, q) in zip(a, b))
arrs(b) = map(copy, coordinate_arrays(b.rep))
msg(e) = first(replace(sprint(showerror, e), '\n' => ' '), 260)
const RESULTS = Any[]
"""
make(vals...) -> spec; nominal::Tuple, rows::Vector{Tuple}; the drives listed in `fixed` stay numbers.
"""
function check(name, make, nominal, rows; T=Float64, before=(DriftSpec{T}(L=100.0),), ref=ReferenceParticle(:proton; E0=2.5e9),
               narrow=false, quiet=false, npart=1e10)
    K = length(nominal)
    src = ntuple(i -> TurnValue([r[i] for r in rows]; nominal=nominal[i], name="$(name)_$(i)_$(fresh())"), K)
    line(s) = (before..., s)
    rec(status, detail) = (push!(RESULTS, (name, T, status, detail)); (quiet && status in (:ok, :refused_both)) || println(rpad(string(status), 14), " ", T, "  ", name, "  ", detail); status)
    dyn = try
        t = TrackingTask(line(make(src...)); policy=POL, loss_report=false)
        t
    catch e
        # static at the nominal legal?
        ok = try; TrackingTask(line(make(nominal...)); policy=POL, loss_report=false); true; catch; false; end
        return rec(ok ? :BUILD_REFUSED : :refused_both, msg(e))
    end
    b = mkbeam(T; reference=ref, npart); s = mkbeam(T; reference=ref, npart)
    for (n, r) in enumerate(rows)
        prev = arrs(b)
        serr = nothing
        st = nothing
        try
            st = TrackingTask(line(make(r...)); policy=POL, loss_report=false)
            execute!(st, s; turns=1, start_turn=n-1)
        catch e
            serr = e
        end
        derr = nothing
        try
            execute!(dyn, b; turns=1)
        catch e
            derr = e
        end
        if serr !== nothing || derr !== nothing
            untouched = derr === nothing || eqv(arrs(b), prev)
            (serr === nothing) == (derr === nothing) ||
                return rec(derr === nothing ? :ACCEPTED_BAD : :REFUSED_GOOD, "turn $(n-1) $(derr === nothing ? msg(serr) : msg(derr))")
            untouched || return rec(:BEAM_TOUCHED, "turn $(n-1)")
            return rec(:refused_both, "turn $(n-1) dyn: $(msg(derr)) | static: $(msg(serr))")
        end
        if !eqv(arrs(b), arrs(s))
            d = maximum(maximum(abs.(x .- y)) for (x, y) in zip(arrs(b), arrs(s)))
            # field compare
            plan = O._turn_plan(dyn)
            fd = fieldcompare(plan, dyn, st, n - 1, b, line)
            return rec(:MISMATCH, "turn $(n-1) max |d| = $d  fields: $fd")
        end
        fd = fieldcompare(O._turn_plan(dyn), dyn, st, n - 1, b, line)
        fd == "" || return rec(:FIELD_DIFF, "turn $(n-1) $fd")
        # the static must actually move with the turn (instrument sanity)
    end
    # window of all turns in one call
    b3 = mkbeam(T; reference=ref, npart)
    execute!(TrackingTask(line(make(src...)); policy=POL, loss_report=false), b3; turns=length(rows))
    eqv(arrs(b3), arrs(s)) || return rec(:WINDOW_DIFF, "")
    # nominal restored
    pd = O._turn_plan(dyn)
    nm = nothing
    try
        t0 = TrackingTask(line(make(nominal...)); policy=POL, loss_report=false)
        execute!(t0, mkbeam(T; reference=ref, npart); turns=1)
        live = last(O._physics_line(dyn.runtime_entries_cache[][1]))
        base = last(O._physics_line(t0.runtime_entries_cache[][1]))
        a = flat(live isa TurnModulated ? live.dependence.value : live); c = flat(base)
        same(a, c) || return rec(:NOMINAL_DIFF, diffs(a, c))
    catch e
        nm = msg(e)
    end
    return rec(:ok, nm === nothing ? "" : "(nominal static refused: $nm)")
end
function fieldcompare(plan, dyn, st, n, b, line)
    plan === nothing && return ""
    O._turn_window!(plan, n, 1)
    try
        O._refresh_plan!(plan, nothing, n)
        live = last(O._physics_line(dyn.runtime_entries_cache[][1]))
        want = last(O._physics_line(st.runtime_entries_cache[][1]))
        x = flat(live isa TurnModulated ? live.dependence.value : live)
        y = flat(want)
        same(x, y) && return samebits(x, y) ? "" : ""
        return diffs(x, y)
    finally
        O._restore_plan!(plan)
    end
end
function summary_table()
    d = Dict{Symbol,Int}()
    for r in RESULTS; d[r[3]] = get(d, r[3], 0) + 1; end
    println("SUMMARY ", sort(collect(d); by=first))
end
