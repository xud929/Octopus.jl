#=
Bitwise fingerprint of every lattice-magnet route, CPU and CUDA, Float64 and
Float32, for holding a change to `LatticeMagnet` against the tree before it
(plan step 7 (a): "bitwise on every existing result").

Run it once per tree, each tree in its own process and its own depot (the
active project selects the tree: this script loads `using Octopus` from it and
prints `pathof(Octopus)`), then compare the two directories:

    julia --project=<base checkout> --threads=4 validation/lattice_magnet_fingerprint.jl run <dirA> cuda
    julia --project=.               --threads=4 validation/lattice_magnet_fingerprint.jl run <dirB> cuda
    julia validation/lattice_magnet_fingerprint.jl compare <dirA> <dirB>
    julia validation/lattice_magnet_fingerprint.jl stored <dirB>

`run <dir> [cpu|cuda]` tracks every case of `cases(T)` alone (4096 particles of a
deterministic sin/cos fill, x 1e-3, px 1e-4, y 8e-4, py 1.2e-4, z 1e-2, pz 1e-3;
3 turns; `track!` with the element-contract policy of each backend; 4 CPU threads)
and one fused 20-element line (one pass), and writes the six coordinate arrays
raw to `<dir>/<backend>_<T>/<case>.bin` and a digest row each to
`<dir>/digests.tsv`. A case the tree cannot compile (a keyword it predates) is
recorded `unsupported`, so a newer tree's case can be listed here; cases named
`new_*` exist to be fingerprinted on the new tree only. `cuda` adds the device
(under the machine's GPU lock where several sessions share it).

`compare <dirA> <dirB>` reads the raw arrays: each case bitwise (NaN patterns
included), or the worst |a - b| per coordinate in ulps of the coordinate's
scale (max |a| over the beam) and the particles that differ. Last line:
`FINGERPRINT: <n> bitwise, <m> differ, <k> new-only or unsupported`; exit 1 when
anything differs.

`stored <dir>` compares `<dir>/digests.tsv` with the committed table
`validation/lattice_magnet_fingerprint_digests.tsv`: the digests of the tree
named in its header on the machine it names. Digests are a property of the
device and of the CPU's libm path as much as of the source, so a mismatch on
another machine means "run the base tree there", not a defect. The table held
e3eb90d's digests (the tree before plan step 7 (a), which plan step 7 kept
bitwise) until plan step 8 moved the pole-faced magnets on purpose (unit KR: the
faces' composed momentum, the identity face pair left out, the dead-particle
guards of the bends' and wedges' direct branches); its header states every
moved array with its size in ulps of scale against 7def736, and a change meant
to be bitwise is held against the table as it stands.

The case list is the one plan step 7 (a)'s unit MA and fix unit FXA measured
(report: result/plan7_2026_12_07/units/, the record of plan step 7): every
lattice-magnet kind and route -- drift (straight, curved, curved = true at
h = 0, with faces), quadrupole, sextupole, sector bend `:exact` and
`:drift_kick`, combined-function bend at nst 1/2/4 and order 2/4, octupole,
general multipole, straight-frame and h != b0 bends, RBEND, every fringe
option, misaligned and ref-tilted magnets, knob-driven strengths and a b0 moved
through zero between compiles (signed zero included), the straight-frame bodies
WITH b0 inside the nst loop at order 4 (review lead R1-6), SF's explicit
`bend_fringe_model = :exact` bends and a `:sad` new-only row, and the four
bends whose dipole is split between the exact map and the kick (b0 and kn[1],
with and without faces, the `:drift_kick` twin, a total of zero; the
simplification batch's unit UF, which moved the faced `:exact` ones) -- plus a control
set of the shared drift's other callers (the PTC cavities and corrector, the
thin RF cavity with length, the solenoid), which a change to the magnet must
leave alone.

GATE-CUDA-ARM: excluded -- compares two trees (a base checkout and this one), each run in its own process and depot; a single-tree run has no verdict
=#
using Octopus
using SHA
import CUDA
const O = Octopus

const NP = 4096
const TURNS = 3
const STORED = joinpath(@__DIR__, "lattice_magnet_fingerprint_digests.tsv")
const NAMES = ("x", "px", "y", "py", "z", "pz")

initial(::Type{T}) where {T} = begin
    s(i, a, ph) = T(a) * T(sin(0.017 * i + ph)); c(i, a, ph) = T(a) * T(cos(0.013 * i + ph))
    (T[s(i, 1.0e-3, 0.0) for i in 1:NP], T[c(i, 1.0e-4, 0.1) for i in 1:NP], T[s(i, 8.0e-4, 0.2) for i in 1:NP],
     T[c(i, 1.2e-4, 0.3) for i in 1:NP], T[s(i, 1.0e-2, 0.4) for i in 1:NP], T[c(i, 1.0e-3, 0.5) for i in 1:NP])
end

# Each case is a thunk, so a keyword the tree predates fails at its own row.
function cases(::Type{T}) where {T}
    c = Pair{String,Any}[]
    add(n, f) = push!(c, n => f)
    ex(k) = Dict{Symbol,Any}(O.ELEMENT_META_BY_KIND[k].example.params)
    add("drift", () -> DriftSpec{T}(L=0.5))
    add("drift_L035", () -> DriftSpec{T}(L=0.35))
    add("drift_L100", () -> DriftSpec{T}(L=100.0))
    add("drift_misaligned", () -> DriftSpec{T}(L=0.35, x_offset=1.0e-4, tilt=0.01))
    add("drift_curved_true_h0", () -> DriftSpec{T}(L=0.5, curved=true))
    add("drift_curved_h", () -> DriftSpec{T}(L=1.0, h=0.05))
    add("drift_faces_e1e2", () -> DriftSpec{T}(L=0.5, e1=0.03, e2=-0.02))
    for nst in (1, 2, 4), ord in (2, 4)
        add("quad_nst$(nst)_o$(ord)", () -> QuadrupoleSpec{T}(L=0.4, k1=1.7, nst=nst, integrator_order=ord))
        add("sext_nst$(nst)_o$(ord)", () -> SextupoleSpec{T}(L=0.25, k2=14.0, nst=nst, integrator_order=ord))
        add("sbend_exact_nst$(nst)_o$(ord)", () -> SBendSpec{T}(L=1.0, angle=0.1, nst=nst, integrator_order=ord))
        add("sbend_dk_nst$(nst)_o$(ord)", () -> SBendSpec{T}(L=1.0, angle=0.1, nst=nst, integrator_order=ord, bend_model=:drift_kick))
        add("combined_nst$(nst)_o$(ord)", () -> SBendSpec{T}(L=1.0, angle=0.1, kn=[0.0, 0.3, 2.0], nst=nst, integrator_order=ord))
    end
    add("quad_curved_true_h0", () -> QuadrupoleSpec{T}(L=0.4, k1=1.7, nst=4, curved=true))
    add("quad_curved_h", () -> QuadrupoleSpec{T}(L=0.4, k1=1.7, nst=4, h=0.02))
    add("quad_dipole_kn", () -> QuadrupoleSpec{T}(L=0.4, nst=2, kn=[1.0e-3, 1.7]))
    add("oct", () -> OctupoleSpec{T}(L=0.3, k3=50.0, nst=2))
    add("multipole", () -> MultipoleSpec{T}(L=0.3, kn=[0.0, 0.5, 3.0, 20.0], ks=[0.0, 0.1, 0.0, 1.0], nst=3, integrator_order=4))
    add("sbend_straight_frame", () -> SBendSpec{T}(L=1.0, h=0.0, b0=0.05, nst=2))
    add("sbend_h_ne_b0", () -> SBendSpec{T}(L=1.0, h=0.1, b0=0.12, nst=2))
    add("sbend_curved_true_h0_b0", () -> SBendSpec{T}(L=1.0, h=0.0, b0=0.05, curved=true))
    add("rbend", () -> RBendSpec{T}(L=1.0, angle=0.1, nst=2))
    add("quad_fringe_all", () -> QuadrupoleSpec{T}(L=0.4, k1=1.7, nst=2, fringe=:all, va=0.01, vs=0.005))
    add("quad_fringe_multipole_hf", () -> QuadrupoleSpec{T}(L=0.4, k1=1.7, nst=2, fringe=:multipole, highest_fringe=1))
    add("quad_fringe_soft", () -> QuadrupoleSpec{T}(L=0.4, k1=1.7, nst=2, fringe=:soft_quad, va=0.01, vs=0.005))
    add("quad_bend_fringe_on", () -> QuadrupoleSpec{T}(L=0.4, nst=2, bend_fringe=true, kn=[1.0e-3, 1.7], fint1=0.5, hgap1=0.02))
    add("sbend_fringe_all_faces", () -> SBendSpec{T}(L=1.0, angle=0.1, nst=2, fringe=:all, e1=0.04, e2=0.03, fint1=0.5, fint2=0.4,
                                                    hgap1=0.02, hgap2=0.025, hface1=0.1, hface2=-0.1, wedge_coeff=(1, 1)))
    add("sbend_nofringe", () -> SBendSpec{T}(L=1.0, angle=0.1, nst=2, bend_fringe=false))
    add("sbend_kill_ent", () -> SBendSpec{T}(L=1.0, angle=0.1, nst=2, fint1=0.5, hgap1=0.02, kill_ent_fringe=true))
    add("sbend_dk_fringe_faces", () -> SBendSpec{T}(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02))
    add("quad_misaligned", () -> QuadrupoleSpec{T}(L=0.4, k1=1.7, nst=2, x_offset=1.0e-4, y_offset=-5.0e-5, tilt=0.02, x_pitch=1.0e-4))
    add("sbend_misaligned", () -> SBendSpec{T}(L=1.0, angle=0.1, nst=2, x_offset=1.0e-4, tilt=0.01))
    add("sext_ref_tilt", () -> SextupoleSpec{T}(L=0.25, k2=14.0, nst=2, ref_tilt=0.01))
    add("sbend_knob_k1", () -> SBendSpec{T}(L=1.0, h=0.1, b0=0.1, kn=[0.0, @knob_expr(lmfp.k1)], nst=2))
    # a dipole split between the exact map (b0) and the kick (kn[1]) with pole faces and the dipole fringe, its
    # :drift_kick twin, the same magnet without faces or edge, and a total of zero with faces (the simplification
    # batch's unit UF: the faces and the edge read b0 + kn[1] since, where they read b0 alone before)
    add("sbend_b0_kn1_faces", () -> SBendSpec{T}(L=1.0, h=0.1, b0=0.08, kn=[0.02], nst=4, e1=0.05, e2=-0.03,
                                                fint1=0.5, hgap1=0.02))
    add("sbend_b0_kn1_faces_dk", () -> SBendSpec{T}(L=1.0, h=0.1, b0=0.08, kn=[0.02], nst=4, e1=0.05, e2=-0.03,
                                                   fint1=0.5, hgap1=0.02, bend_model=:drift_kick))
    add("sbend_b0_kn1_nofringe", () -> SBendSpec{T}(L=1.0, h=0.1, b0=0.08, kn=[0.02], nst=4, bend_fringe=false))
    add("sbend_b0_kn1_total_zero_faces", () -> SBendSpec{T}(L=1.0, h=0.1, b0=0.1, kn=[-0.1], nst=4, e1=0.05, e2=0.05))
    # straight-frame bodies with b0 inside the nst loop (review lead R1-6)
    for nst in (1, 2, 3, 4)
        add("quad_b0_nst$(nst)_o4", () -> QuadrupoleSpec{T}(L=0.4, k1=1.7, b0=0.02, nst=nst, integrator_order=4))
    end
    add("quad_b0_nst3_o2", () -> QuadrupoleSpec{T}(L=0.4, k1=1.7, b0=0.02, nst=3, integrator_order=2))
    add("multipole_b0_o4", () -> MultipoleSpec{T}(L=0.3, kn=[0.0, 0.5, 3.0], b0=0.01, nst=3, integrator_order=4))
    add("sext_b0_o4", () -> SextupoleSpec{T}(L=0.25, k2=14.0, b0=0.01, nst=2, integrator_order=4))
    add("quad_b0_misaligned_o4", () -> QuadrupoleSpec{T}(L=0.4, k1=1.7, b0=0.02, nst=2, integrator_order=4, x_offset=1.0e-4, tilt=0.02))
    # plan step 7 (c): the explicit default face map, and the SAD face map (new only)
    add("sbend_fringe_model_exact", () -> SBendSpec{T}(L=1.1, angle=0.198, bend_fringe_model=:exact))
    add("sbend_fringe_model_exact_faces", () -> SBendSpec{T}(L=1.0, angle=0.1, nst=2, e1=0.04, e2=0.03, fint1=0.5, hgap1=0.02, bend_fringe_model=:exact))
    add("new_sbend_fringe_model_sad", () -> SBendSpec{T}(L=1.1, angle=0.198, bend_fringe_model=:sad))
    # the control set: the shared straight drift's other callers and the solenoid. The PTC cavities' rows are the
    # registry examples as they stood until plan step 8 (the owner's answer 14 moved the examples to machine values
    # at 275 GeV protons), written out so the committed digests keep measuring the instance they were taken at.
    ptc_rf = Dict{Symbol,Any}(:L => 0.6, :frequency => 197.0e6, :strength => 0.003, :phase => 0.2, :gamma0 => 3.2, :nst => 2)
    ptc_crab = Dict{Symbol,Any}(:L => 0.6, :frequency => 197.0e6, :strengthX => 0.002, :strengthY => -0.001, :phase => 0.2,
                                :gamma0 => 3.2, :nst => 2)
    add("ctl_rf_cavity_ptc", () -> ElementSpec{:rf_cavity}(; ptc_rf..., numeric_type=T))
    add("ctl_rf_cavity_ptc_o4", () -> ElementSpec{:rf_cavity}(; ptc_rf..., integrator_order=4, nst=3, numeric_type=T))
    add("ctl_crab_cavity_ptc", () -> ElementSpec{:crab_cavity}(; ptc_crab..., numeric_type=T))
    add("ctl_corrector_ptc", () -> CorrectorSpec{T}(L=0.5, hkick=1.0e-4, vkick=-1.0e-4, nst=2))
    add("ctl_thin_rf_cavity_L", () -> ElementSpec{:thin_rf_cavity}(; ex(:thin_rf_cavity)..., L=0.35, numeric_type=T))
    add("ctl_solenoid", () -> SolenoidSpec{T}(L=2.0, ks=0.35))
    add("ctl_solenoid_nst", () -> SolenoidSpec{T}(L=0.35, ks=0.35, nst=3))
    return c
end

# One of each route in one fused kernel, one pass (thirty strong quadrupoles in a row lose the beam).
const LINE = ("drift", "drift_curved_h", "quad_nst4_o4", "drift_curved_true_h0", "sext_nst1_o2", "sbend_exact_nst2_o2",
              "sbend_dk_nst4_o4", "combined_nst4_o4", "oct", "multipole", "rbend", "quad_fringe_all",
              "sbend_fringe_all_faces", "quad_misaligned", "sbend_misaligned", "sext_ref_tilt", "sbend_straight_frame",
              "sbend_h_ne_b0", "quad_curved_h", "sbend_kill_ent")
const KNOB_B0 = (0.0, 1.0e-3, -0.0, -2.0e-2, 0.0)

function run_tree(outdir, use_cuda)
    println("pathof(Octopus) = ", pathof(Octopus))
    use_cuda && (CUDA.functional() || error("lattice_magnet_fingerprint.jl: `run <dir> cuda` needs a CUDA device"))
    @eval @knob lmfp.b0 = 0.0
    @eval @knob lmfp.k1 = 0.3
    backends = use_cuda ? (CPUThreadsBackend, CUDABackend) : (CPUThreadsBackend,)
    mkpath(outdir)
    rows = String[]
    for T in (Float64, Float32), backend in backends
        dir = joinpath(outdir, "$(nameof(backend))_$(T)"); mkpath(dir)
        policy = O._contract_policy(backend)
        record(name, ops; turns=TURNS) = begin
            rep = O._contract_rep_for_backend(Phase6DRep(initial(T)...), backend)
            track!(rep, ops, turns; policy=policy)
            backend === CUDABackend && CUDA.synchronize()
            host = [Array(a) for a in coordinate_arrays(rep)]
            open(io -> foreach(a -> write(io, a), host), joinpath(dir, name * ".bin"), "w")
            digest = bytes2hex(sha1(reinterpret(UInt8, reduce(vcat, host))))[1:16]
            push!(rows, join((nameof(backend), T, name, digest, count(isfinite, host[1]), typeof(ops[1]).name.name), '\t'))
            println(rows[end])
        end
        built = Dict{String,Any}()
        for (name, thunk) in cases(T)
            spec = try
                thunk()
            catch err
                push!(rows, join((nameof(backend), T, name, "unsupported", 0, first(split(sprint(showerror, err), '\n'))), '\t'))
                println(rows[end]); continue
            end
            op = try
                compile_runtime(spec)
            catch err
                push!(rows, join((nameof(backend), T, name, "unsupported", 0, first(split(sprint(showerror, err), '\n'))), '\t'))
                println(rows[end]); continue
            end
            built[name] = op
            record(name, (op,))
        end
        for (k, v) in enumerate(KNOB_B0)
            set_knob!("lmfp.b0", v)
            record("knob_b0_$(k)", (compile_runtime(SBendSpec{T}(L=1.0, h=0.05, b0=@knob_expr(lmfp.b0), nst=2)),))
            record("knob_b0_quad_$(k)", (compile_runtime(QuadrupoleSpec{T}(L=0.4, k1=1.7, b0=@knob_expr(lmfp.b0), nst=2)),))
        end
        record("whole_line", Tuple(built[n] for n in LINE); turns=1)
    end
    open(joinpath(outdir, "digests.tsv"), "w") do io
        println(io, "# backend\tT\tcase\tsha1-16\tlive\truntime  (", pathof(Octopus), ")")
        foreach(r -> println(io, r), rows)
    end
end

read_digests(path) = Dict((p[1], p[2], p[3]) => p[4] for p in (split(l, '\t') for l in eachline(path)
                          if !startswith(l, "#") && !isempty(l)))

function compare_dirs(a, b)
    nbit = ndiff = nskip = 0
    da = read_digests(joinpath(a, "digests.tsv")); db = read_digests(joinpath(b, "digests.tsv"))
    for key in sort!(collect(union(keys(da), keys(db))))
        backend, Tn, name = key
        ha = get(da, key, "missing"); hb = get(db, key, "missing")
        if startswith(name, "new_") || ha in ("missing", "unsupported") || hb in ("missing", "unsupported")
            nskip += 1; println("NOT COMPARED ", join(key, " "), ": A ", ha, ", B ", hb); continue
        end
        T = Tn == "Float32" ? Float32 : Float64
        ra = read(joinpath(a, "$(backend)_$(Tn)", name * ".bin")); rb = read(joinpath(b, "$(backend)_$(Tn)", name * ".bin"))
        if ra == rb
            nbit += 1; continue
        end
        ndiff += 1
        va = reinterpret(T, ra); vb = reinterpret(T, rb); n = length(va) ÷ 6
        parts = String[]
        for k in 1:6
            xa = va[(k-1)*n+1:k*n]; xb = vb[(k-1)*n+1:k*n]
            isequal(xa, xb) && continue
            scale = maximum(abs, filter(isfinite, xa); init=zero(T))
            d = maximum(abs.(xa .- xb); init=zero(T))
            push!(parts, "$(NAMES[k]) $(round(d / eps(scale); sigdigits=4)) ulps of scale on $(count(xa .!== xb)) particles")
        end
        println("DIFFERS ", join(key, " "), ": ", join(parts, "; "))
    end
    println("FINGERPRINT: $(nbit) bitwise, $(ndiff) differ, $(nskip) new-only or unsupported")
    return ndiff == 0
end

function compare_stored(dir)
    ds = read_digests(STORED); dt = read_digests(joinpath(dir, "digests.tsv"))
    nbit = ndiff = nskip = 0
    for key in sort!(collect(keys(dt)))
        hs = get(ds, key, "missing"); ht = dt[key]
        if startswith(key[3], "new_") || hs in ("missing", "unsupported") || ht == "unsupported"
            nskip += 1; continue
        end
        hs == ht ? (nbit += 1) : (ndiff += 1; println("DIFFERS from the stored digest: ", join(key, " ")))
    end
    println("FINGERPRINT (stored): $(nbit) equal, $(ndiff) differ, $(nskip) new-only or unsupported")
    return ndiff == 0
end

mode = isempty(ARGS) ? "" : ARGS[1]
if mode == "run" && length(ARGS) >= 2
    run_tree(ARGS[2], length(ARGS) >= 3 && ARGS[3] == "cuda")
elseif mode == "compare" && length(ARGS) == 3
    compare_dirs(ARGS[2], ARGS[3]) || exit(1)
elseif mode == "stored" && length(ARGS) == 2
    compare_stored(ARGS[2]) || exit(1)
else
    error("usage: lattice_magnet_fingerprint.jl run <dir> [cpu|cuda] | compare <dirA> <dirB> | stored <dir>")
end
