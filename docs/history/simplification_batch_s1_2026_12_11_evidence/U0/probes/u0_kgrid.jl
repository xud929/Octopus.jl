# U0, C3: the per-pass rule's need on its grid (the note's section 5; tree 65d772b). CPU arm (the CUDA arm on the 8-cell
# case L lines only), both precisions, the Float32 reference built from the Float32-rounded parameters (`bigT`).
# The need k = max over coordinates of d_c / (sqrt(P) max(envX_c, 1)) in the element-boundary scale (the largest |c| of
# the 256-bit reference at the input and every element exit up to turn t, recorded inside the reference's own run by
# the census library's hook), P = element specs x t. envX is NOT run here: it is taken as 1, the strict floor (envX only
# shrinks in a larger scale, so the need with envX = 1 bounds the need with envX from above); the census (C1) runs envX
# on the case L rows of its table.
# Lines: case L (reviewer R's `case_l_var`: a thin RF cavity and `cells` cells of ten elements, its magnets at `nst` and
# `order`) at 8, 16, 32 cells, orders 2 and 4, nst 1, 2, 4, 8; the lattice cell DBA+sext repeated 16 times
# (R/r2_element_scale.jl); the six lattice cells and the two lens rows (the regime table's). Turns 1, 3, 10, 20 (one
# turn-by-turn run to 20, snapshots read at each). N = U0_KN (default 400: the 20-turn points' cost; the census reads the
# table's case L rows at 2000 up to 3 turns).
# Env: U0_KN, U0_KWHICH (cells,caseL), U0_KTAG, U0_KGPU (1: the CUDA arm on the 8-cell lines).
include(joinpath(@__DIR__, "u0_census_lib.jl"))
const KN = parse(Int, get(ENV, "U0_KN", "400"))
const KTURNS = [1, 3, 10, 20]
const KWHICH = split(get(ENV, "U0_KWHICH", "cells,caseL"), ",")
const KTAG = get(ENV, "U0_KTAG", "c3_kgrid")
const KGPU = get(ENV, "U0_KGPU", "1") == "1"
const KENVX = get(ENV, "U0_KENVX", "0") == "1"       # 1: envX too (the 8 members tracked in 256 bits to the last turn)
const KONLY = get(ENV, "U0_KONLY", "")               # a regex on the line's name
function case_l_var(::Type{T}, ncell::Int; nst::Int=1, order::Int=2) where {T}
    P_(s) = O._cross_backend_in_precision(s, T)
    beta0, _ = reference_beta_gamma(275.0e9, PMASS_EV)
    angle = 2pi / 16
    qf = P_(QuadrupoleSpec(; L=0.5, k1=0.36, nst=nst, integrator_order=order, fringe=:none))
    qd = P_(QuadrupoleSpec(; L=0.5, k1=-0.36, nst=nst, integrator_order=order, fringe=:none))
    sf = P_(SextupoleSpec(; L=0.2, k2=1.0, nst=nst, integrator_order=order, fringe=:none))
    sd = P_(SextupoleSpec(; L=0.2, k2=-2.0, nst=nst, integrator_order=order, fringe=:none))
    d18, d20 = P_(DriftSpec(; L=1.8)), P_(DriftSpec(; L=2.0))
    bend = P_(SBendSpec(; L=3.0, angle=angle, nst=nst, integrator_order=order, bend_fringe=true, fringe=:none))
    rf = P_(ThinRFCavitySpec(320 * beta0 * 299792458.0 / (8 * 15.0); voltage=2.0e6, e0=275.0e9, mc2=PMASS_EV,
                             charge=1, phase=0.0))
    return (rf, ntuple(i -> (qf, sf, d18, bend, d20, qd, sd, d18, bend, d20)[mod1(i, 10)], 10 * ncell)...)
end
const OUTK = "/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/U0"
io = open(joinpath(OUTK, KTAG * ".tsv"), "w")
println(io, "# U0_KN=$(KN) U0_KWHICH=$(join(KWHICH, ",")) U0_KGPU=$(KGPU) jl-U0 --threads=$(Threads.nthreads()) u0_kgrid.jl (tree 65d772b)")
println(io, join(["line", "T", "N", "specs", "t", "P", "c", "d_cpu", "d_gpu", "S_in", "S_turn", "S_elem", "alive_cpu", "alive_ref", "hook_ops", "seconds", "envX"], '\t'))
function krun(name, el, ::Type{T}, base; gpu=false) where {T}
    isempty(KONLY) || occursin(Regex(KONLY), name) || return
    el = el isa Tuple ? el : (el,)
    t0 = time()
    n = n_specs(el)
    maxT = maximum(KTURNS)
    cs = quiet(() -> series(el, CPU, base, KTURNS))
    gs = nothing
    if gpu && GPU !== nothing
        gs = try
            with_gpu_lock(() -> quiet(() -> series(el, GPU, base, KTURNS)))
        catch err
            println("CUDA failed on ", name, ": ", short(err)); nothing
        end
    end
    big_el = bigT(el, T)
    R, selem, nops = quiet(() -> ref_snaps(big_el, widen_rep(base, BigFloat), maxT, el))
    EX = KENVX ? [quiet(() -> series(big_el, CPU, widen_rep(perturbed(base, m), BigFloat), KTURNS)) for m in 1:MEMBERS] : nothing
    dt = time() - t0
    for t in KTURNS
        dc = absdist(cs[t], R[t])
        dg = gs === nothing ? nothing : absdist(gs[t], R[t])
        for k in 1:6
            println(io, join(Any[name, T, length(base.x), n, t, n * t, COORDS[k], repr(dc[k][1]), dg === nothing ? "nan" : repr(dg[k][1]),
                                 repr(maxabs(base, k)), repr(maxabs(R[t], k)), repr(selem[t][k]), alive(cs[t]), alive(R[t]), nops, @sprintf("%.1f", dt),
                                 EX === nothing ? "nan" : repr(maximum(absdist(m[t], R[t])[k][1] for m in EX))], '\t'))
        end
    end
    flush(io)
    # the need with envX = 1, printed per turn
    for t in KTURNS
        dc = absdist(cs[t], R[t])
        ex = EX === nothing ? ones(6) : [max(maximum(absdist(m[t], R[t])[k][1] for m in EX) / Float64(eps(T(selem[t][k]))), 1.0) for k in 1:6]
        ks = [dc[k][1] / Float64(eps(T(selem[t][k]))) / sqrt(n * t) / ex[k] for k in 1:6]
        kg = gs === nothing ? nothing : [absdist(gs[t], R[t])[k][1] / Float64(eps(T(selem[t][k]))) / sqrt(n * t) / ex[k] for k in 1:6]
        j = argmax(ks)
        println(@sprintf("K | %-34s | %s | N %d | t=%2d | P %5d | need k (CPU, envX %s) %6.3g on %-2s (envX %.3g)%s | alive %d/%d | %.1f s", name, T,
                         length(base.x), t, n * t, EX === nothing ? "1" : "run", ks[j], COORDS[j], ex[j], kg === nothing ? "" : @sprintf(" | CUDA %6.3g", maximum(kg)),
                         alive(cs[t]), length(base.x), dt))
    end
    flush(stdout)
end
function kmain()
for T in (Float64, Float32)
    base = O._contract_default_initial_rep(KN, T)
    if "cells" in KWHICH
        for label in ("thin lens k1l 100 then a 1 cm drift (R1-1)", "thin lens -100 with skew, then an exact +100 lens (R1-7)",
                      "lattice cell FODO", "lattice cell FODO+sext", "lattice cell DBA", "lattice cell DBA+sext",
                      "lattice cell TBA", "lattice cell TBA+sext")
            krun(label, regime_row(T, label).element, T, base)
        end
        cell = regime_row(T, "lattice cell DBA+sext").element
        krun("DBA+sext cell x 16", Tuple(Iterators.flatten(ntuple(_ -> cell, 16))), T, base)
    end
end
if "caseL" in KWHICH
    for cells in (8, 16, 32), order in (2, 4), nst in (1, 2, 4, 8), T in (Float64, Float32)
        base = O._contract_default_initial_rep(KN, T)
        krun("case L $(cells) cells nst $(nst) order $(order)", case_l_var(T, cells; nst=nst, order=order), T, base;
             gpu=(KGPU && cells == 8))
    end
end
close(io)
println("C3 kgrid DONE")
end
kmain()
