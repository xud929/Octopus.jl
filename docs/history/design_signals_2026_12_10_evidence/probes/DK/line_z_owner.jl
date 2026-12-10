# DK: which member of the fingerprint's whole_line carries its z distance from the 256-bit result (Float64, CPU,
# the fingerprint's beam, one pass): each member alone, and the line without the drift-kick member.
let src = read(joinpath(pwd(), "validation", "lattice_magnet_fingerprint.jl"), String)
    include_string(Main, src[1:first(findfirst("mode = isempty(ARGS)", src)) - 1])
end
setprecision(BigFloat, 256)
function zfar(names; T=Float64)
    cT = Dict(cases(T))
    ops = Tuple(compile_runtime(cT[n]()) for n in names)
    opsB = Tuple(compile_runtime(O._cross_backend_in_precision(cT[n](), BigFloat)) for n in names)
    init = initial(T)
    worst = zeros(6); sc = zeros(6)
    res = Vector{Any}(undef, NP); ref = Vector{Any}(undef, NP)
    for i in 1:NP
        v = Tuple(init[k][i] for k in 1:6); vb = Tuple(BigFloat(init[k][i]) for k in 1:6)
        for op in ops; v = op(v...); end
        for op in opsB; vb = op(vb...); end
        res[i] = v; ref[i] = vb
    end
    out = String[]
    for k in (1, 2, 5)
        s = maximum(i -> isfinite(ref[i][k]) ? abs(Float64(ref[i][k])) : 0.0, 1:NP)
        d = maximum(i -> isfinite(res[i][k]) ? Float64(abs(BigFloat(res[i][k]) - ref[i][k])) : 0.0, 1:NP)
        push!(out, "$(NAMES[k]) $(round(d / eps(T(s)); sigdigits=3)) (scale $(round(s; sigdigits=3)))")
    end
    join(out, " ")
end
println(rpad("whole line", 26), zfar(LINE))
println(rpad("without sbend_dk_nst4_o4", 26), zfar(Tuple(n for n in LINE if n != "sbend_dk_nst4_o4")))
for n in LINE
    println(rpad(n, 26), zfar((n,)))
end
