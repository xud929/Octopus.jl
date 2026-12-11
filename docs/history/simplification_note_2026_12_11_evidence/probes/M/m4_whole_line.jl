# M4 (7): the fingerprint's fused `whole_line` (validation/lattice_magnet_fingerprint.jl: 20 lattice-magnet members,
# one pass, 4096 particles of its sin/cos fill) on tree 634d7d3: each backend's distance from its 256-bit result
# (each member compiled from `_cross_backend_in_precision(spec, BigFloat)` and applied particle by particle, as
# unit DK's line_z_owner.jl did), envX (eight +-1-ulp perturbed inputs tracked in 256 bits) and envT (the same
# eight tracked on the CPU in T), CPU-CUDA; and the same for the line without its drift-kick member and for each
# member alone (CPU only), so the per-pass reading can be compared.
include(joinpath(@__DIR__, "m_common.jl"))
let src = read("/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-aebc18b9cdddd166b/validation/lattice_magnet_fingerprint.jl", String)
    include_string(Main, src[1:first(findfirst("mode = isempty(ARGS)", src)) - 1])
end
setprecision(BigFloat, 256)
@eval @knob lmfp.b0 = 0.0
@eval @knob lmfp.k1 = 0.3

fp_rep(::Type{T}) where {T} = Phase6DRep(initial(T)...)
function run_arm(ops, rep, backend)
    r = O._contract_rep_for_backend(Phase6DRep((copy(a) for a in coordinate_arrays(rep))...), backend)
    track!(r, ops, 1; policy=O._contract_policy(backend))
    return Phase6DRep((Array(a) for a in coordinate_arrays(r))...)
end
function run_big(opsB, rep)
    n = length(rep.x)
    outs = [Vector{BigFloat}(undef, n) for _ in 1:6]
    Threads.@threads for i in 1:n
        v = Tuple(BigFloat(a[i]) for a in coordinate_arrays(rep))
        for op in opsB
            v = op(v...)
        end
        for k in 1:6
            outs[k][i] = v[k]
        end
    end
    return Phase6DRep(outs...)
end
function line_measure(names, ::Type{T}; gpu=true) where {T}
    cT = Dict(cases(T))
    ops = Tuple(compile_runtime(cT[n]()) for n in names)
    opsB = Tuple(compile_runtime(O._cross_backend_in_precision(cT[n](), BigFloat)) for n in names)
    base = fp_rep(T)
    ref = run_big(opsB, base)
    c1 = run_arm(ops, base, CPUThreadsBackend)
    res = Dict{Symbol,Any}()
    res[:d_cpu] = nt_ulps(distance(c1, ref, base, T))
    if gpu && GPU_OK
        g1 = with_gpu_lock(() -> run_arm(ops, base, CUDABackend))
        res[:d_gpu] = nt_ulps(distance(g1, ref, base, T))
        res[:cc] = cc_ulps(O._cross_backend_agreement(c1, g1))
    end
    members = [perturbed(base, m) for m in 1:MEMBERS]
    res[:envT] = maxenv([distance(run_arm(ops, pb, CPUThreadsBackend), c1, base, T; scale_from=ref) for pb in members])
    res[:envX] = maxenv([distance(run_big(opsB, widen_rep(pb, BigFloat)), ref, base, T) for pb in members])
    res[:zscale] = getfield(distance(c1, ref, base, T), :z).scale
    res[:zin] = getfield(distance(c1, ref, base, T), :z).in_scale
    return res
end
nts(nt) = join((@sprintf("%s=%.4g", c, getfield(nt, c)) for c in COORDS), " ")
for T in (Float64, Float32)
    for (label, names, g) in (("whole_line (20 members)", LINE, true),
                              ("whole_line without sbend_dk_nst4_o4 (19)", Tuple(n for n in LINE if n != "sbend_dk_nst4_o4"), true))
        r = line_measure(names, T; gpu=g)
        println(@sprintf("LINE | %s | %s | cpu %s | gpu %s | cc %s | envT %s | envX %s | z scale %.3g (input %.3g) | z: d %.4g vs C_A max(envX_z,1) = %.4g",
            T, label, nts(r[:d_cpu]), haskey(r, :d_gpu) ? nts(r[:d_gpu]) : "-", haskey(r, :cc) ? nts(r[:cc]) : "-", nts(r[:envT]),
            nts(r[:envX]), r[:zscale], r[:zin], max(r[:d_cpu].z, haskey(r, :d_gpu) ? r[:d_gpu].z : 0.0), C_A * max(r[:envX].z, 1.0)))
        flush(stdout)
    end
    for n in LINE
        r = line_measure((n,), T; gpu=false)
        println(@sprintf("MEMBER | %s | %-24s | cpu %s | envX %s | z scale %.3g", T, n, nts(r[:d_cpu]), nts(r[:envX]), r[:zscale]))
        flush(stdout)
    end
end
println("M4 whole_line DONE")
