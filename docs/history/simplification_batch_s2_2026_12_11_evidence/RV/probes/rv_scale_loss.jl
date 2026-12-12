# numactl --cpunodebind=1 --membind=1 jl-RV --project=. --threads=4 rv_scale_loss.jl (reviewer RV, 2026-12-12): the
# element-boundary scale counts the particles a later element loses. The reader's scale S_c(t) is the largest |c| of the
# 256-bit run at the input and every element exit up to turn t over all particles finite there
# (`_record_element_boundary!`), while its distances are taken over the particles finite at turn t
# (`_rounding_distance`). Here the recorder is `@eval`-extended (in this process only) to keep each particle's own
# largest |c| as well, so the scale over the particles alive at turn t, S_surv, sits beside the reader's S. (1) A witness
# line: a thin quadrupole k1l 99, a 1 m drift, a 1 mm aperture (the beam's large-x particles cross the aperture and die;
# the survivors are those near the axis), Float64, 400 particles, one turn: S / S_surv per coordinate, and the reader on
# a synthetic CUDA arm that moves every survivor's px by 300 ulps of the survivors' own px scale (`cuda_series`): the
# reader's verdict, the distance it reports, and the same distance in the survivors' scale. (2) The aperture rows of
# the instance set (Float64): S / S_surv per coordinate at each judged turn.
using Octopus, Logging, Printf
const O = Octopus
println("# tree $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse HEAD`)), threads $(Threads.nthreads())")
const PP = Ref{Union{Nothing,Matrix{Float64}}}(nothing)
@eval O function _record_element_boundary!(rec::_ElementBoundaryScale, arrays, nworkers::Int)
    size(rec.partial, 2) == nworkers || (rec.partial = zeros(6, nworkers))
    partial = rec.partial
    fill!(partial, 0.0)
    _run_logical_workers(nworkers) do worker, n
        for k in 1:6
            a = arrays[k]
            m = 0.0
            for i in worker:n:length(a)
                v = abs(Float64(@inbounds a[i]))
                (isfinite(v) && v > m) && (m = v)
            end
            @inbounds partial[k, worker] = m
        end
    end
    for k in 1:6, w in 1:nworkers
        partial[k, w] > rec.scale[k] && (rec.scale[k] = partial[k, w])
    end
    rec.exits += 1
    M = Main.PP[]
    if M !== nothing
        for k in 1:6, i in eachindex(arrays[k])
            v = abs(Float64(arrays[k][i]))
            (isfinite(v) && v > M[k, i]) && (M[k, i] = v)
        end
    end
    return nothing
end

function scales(el, ::Type{T}, turns, n) where {T}
    base = O._contract_default_initial_rep(n, T)
    O._with_exact_reference(T) do
        setprecision(BigFloat, 256) do
            bel = O._cross_backend_exact_reference(el, T)
            res = Any[]
            for t in 1:turns
                PP[] = [abs(Float64(coordinate_arrays(base)[k][i])) for k in 1:6, i in 1:n]
                ref = Base.invokelatest(O._rounding_reference_series, bel, base, t)
                snap = ref.snaps[t]
                alive = [all(k -> isfinite(coordinate_arrays(snap)[k][i]), 1:6) for i in 1:n]
                Ssurv = [maximum(PP[][k, alive]; init=0.0) for k in 1:6]
                push!(res, (t=t, alive=count(alive), S=ref.scale[t], Ssurv=Ssurv))
            end
            PP[] = nothing
            res
        end
    end
end
ratio_line(s) = join(("$(c) $(s.Ssurv[k] == 0 ? "-" : @sprintf("%.3g", s.S[k] / s.Ssurv[k]))" for (k, c) in enumerate(O._COORDINATE_NAMES)), " ")

# (1) the witness line
T = Float64
line = (ThinQuadrupoleSpec(k1l=99.0), DriftSpec(L=1.0), ApertureSpec(shape=:rectangle, x_limit=1.0e-3, y_limit=1.0))
s1 = only(scales(line, T, 1, 400))
println("(1) witness line, Float64, 400 particles, 1 turn: $(s1.alive) of 400 alive; S / S_surv: ", ratio_line(s1))
k_px = 2
shift = 300 * eps(T(s1.Ssurv[k_px]))
inject(series) = Dict(t => begin
        a = [copy(v) for v in coordinate_arrays(rep)]
        for i in eachindex(a[k_px])
            isfinite(a[k_px][i]) && (a[k_px][i] += shift)
        end
        O.Phase6DRep(a...)
    end for (t, rep) in series)
r = with_logger(NullLogger()) do
    O._rounding_read("witness: thin quad k1l 99, 1 m drift, 1 mm aperture; CUDA arm px + 300 ulps of the survivors' px scale",
                     line, T; turns=1, cuda_series=inject)
end
row = only(x for x in r.rows if x.t == 1 && x.c === :px)
@printf("    the reader: verified %s, %d violations; CUDA px %.3g ulps from exact and CPU against CUDA %.3g ulps of its scale %.3g (C_A %.0f); in the survivors' px scale %.3g: %.3g and %.3g ulps\n",
        r.verified, length(r.violations), row.d_cuda, row.cc, row.scale, row.C_A, s1.Ssurv[k_px],
        row.d_cuda * Float64(eps(T(row.scale))) / Float64(eps(T(s1.Ssurv[k_px]))), row.cc * Float64(eps(T(row.scale))) / Float64(eps(T(s1.Ssurv[k_px]))))
foreach(v -> println("      RED ", v), r.violations)
foreach(v -> println("      NAMED ", v), r.named)

# (2) the instance set's aperture rows
for TT in (Float64,)
    inst = with_logger(() -> O._rounding_instances(TT), NullLogger())
    for x in inst
        x.aperture || continue
        x.element isa O.AbstractTrackOp && continue
        ss = scales(x.element, TT, max(x.turns, 1), 400)
        for s in ss
            println("(2) $(x.label) [$(TT)] t$(s.t): $(s.alive) of 400 alive; S / S_surv: ", ratio_line(s))
        end
    end
end
