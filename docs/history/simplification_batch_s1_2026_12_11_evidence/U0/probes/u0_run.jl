# U0's census driver (tree 65d772b). Run from the worktree root, pinned to NUMA node 0, e.g.
#   U0_SET=c2 U0_N=2000 U0_TAG=c2_n2000 numactl --physcpubind=0-9 --membind=0 <jl-U0> --project=. --threads=10 u0_run.jl
# Env: U0_SET    c2 (R2-14's 35 instance-precisions, by label from N/twins_join.out) | main (the triage's 266 instances
#                and the note's added rows) | added (the added rows only) | a comma list of sets;
#      U0_SHARD  "i/n": the instances whose index is i mod n (default 0/1);
#      U0_N      particles (default 2000); U0_ONLY a label substring; U0_TAG the output name;
#      U0_ENVX   eager (default) | lazy (envX only where some arm is farther than C_A(P) = max(64, 16 sqrt(P)) at some turn,
#                in the larger of the two metrics' ulps; the decision is the reader's lazy rule, recorded per instance);
#      U0_PREC   Float64,Float32 (default both).
# Output: <OUT>/<tag>.inst.tsv (one line per instance-precision: times, reference checks, notes) and <OUT>/<tag>.rows.tsv
# (one line per instance-precision, turn and coordinate: the raw distances and scales), OUT =
# result/simplification_batch_s1_2026_12_11/U0.
include(joinpath(@__DIR__, "u0_census_lib.jl"))
const OUTDIR = "/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/U0"
const SETS = split(get(ENV, "U0_SET", "main"), ",")
const SHARD = parse.(Int, split(get(ENV, "U0_SHARD", "0/1"), "/"))
const NU = parse(Int, get(ENV, "U0_N", "2000"))
const ONLYU = get(ENV, "U0_ONLY", "")
const TAG = get(ENV, "U0_TAG", "u0")
const ENVX_MODE = get(ENV, "U0_ENVX", "eager")
const TURNS_OVERRIDE = haskey(ENV, "U0_TURNS") ? parse(Int, ENV["U0_TURNS"]) : nothing
const PRECS = [p == "Float64" ? Float64 : Float32 for p in split(get(ENV, "U0_PREC", "Float64,Float32"), ",")]

Pp(spec) = T -> O._cross_backend_in_precision(spec, T)
# ---- R2-14's twins (N/preexisting.jl, PART=twins: the 62 specs; the 35 instance-precisions of N/twins_join.out)
function twin_specs()
    specs = Any[]
    for order in (2, 4), a in (0.3, 1.0), k1 in (1.0, -1.0, 3.0), f in (0.5, 0.95, 1.0, 1.05, 1.5)
        push!(specs, ("exact o$order a$a k1 $k1 b0/h $f", SBendSpec(L=1.0, h=a, b0=f * a, k1=k1, nst=3, integrator_order=order, bend_fringe=false)))
    end
    for order in (2, 4), k1 in (1.0, 3.0)
        push!(specs, ("straight frame b0 0.3 o$order k1 $k1", SBendSpec(L=1.0, h=0.0, b0=0.3, k1=k1, nst=3, integrator_order=order, bend_fringe=false)))
        push!(specs, ("quadrupole b0 0.05 o$order k1 $k1", QuadrupoleSpec(L=1.0, b0=0.05, k1=k1, nst=3, integrator_order=order)))
    end
    return specs
end
function c2_list()
    join_out = joinpath(WT, "docs/history/simplification_note_2026_12_11_evidence/probes/N/twins_join.out")
    want = Set{Tuple{String,String}}()
    for line in eachline(join_out)
        m = match(r"^  (.+?)\s+(Float64|Float32)\s+[0-9.]+ ", line)
        m === nothing || push!(want, (strip(m.captures[1]), m.captures[2]))
    end
    length(want) == 35 || error("twins_join.out: $(length(want)) instance-precisions read, 35 expected")
    labels = Set(first.(collect(want)))
    out = Any[]
    for (label, spec) in twin_specs()
        label in labels || continue
        precs = [T for T in (Float64, Float32) if (label, string(T)) in want]
        push!(out, (Instance("R2-14 twin: " * label, "R2-14", "sbend", Pp(spec)), precs, nothing))
    end
    return out
end
# ---- the note's added rows (section 2)
near_round(eta) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
    sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6)))
function added_list()
    A = Any[]
    add(label, spec; turns=nothing, kind="added") = push!(A, (Instance("added: " * label, "added", kind, spec isa Function ? spec : Pp(spec)), [Float64, Float32], turns))
    # the strong long magnets (section 6.2): judged at 1..3 here, their table turns read by survival
    h = 0.2 / 2.5
    add("strong long magnet dk o4 L2.5 k1 2.5 nst8", MultipoleSpec(L=2.5, h=h, kn=(h, 2.5), nst=8, integrator_order=4))
    add("strong long magnet dk o2 L2.5 k1 2.5 nst8", MultipoleSpec(L=2.5, h=h, kn=(h, 2.5), nst=8, integrator_order=2))
    add("strong long magnet exact twin o4 L2.5 a0.2 k1 2.5 nst8", SBendSpec(L=2.5, angle=0.2, k1=2.5, nst=8, integrator_order=4, bend_fringe=false))
    add("strong long magnet straight quadrupole o4 L2.5 k1 2.5 nst8", QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4))
    # the faces' twins with b0 and kn[1] (section 8; UF's uf_twins.jl, R1-3's (a) and (b))
    for (lab, kw) in (("faces 0.05, bend_fringe off", (bend_fringe=false, e1=0.05, e2=0.05)),
                      ("faces 0.05/-0.03 + bend fringe + fint/hgap", (e1=0.05, e2=-0.03, fint1=0.5, fint2=0.4, hgap1=0.02, hgap2=0.025)))
        for model in (:exact, :drift_kick)
            add("faces twin $(model): h 0.1 b0 0.08 kn1 0.02 nst 64 o4, $(lab)",
                SBendSpec(; L=1.0, h=0.1, b0=0.08, kn=(0.02,), nst=64, integrator_order=4, bend_model=model, kw...))
        end
    end
    add("faces twin (b): multipole h 0.1 b0 0 kn (0.1, 0.2) nst 4 faces 0.05", MultipoleSpec(L=1.0, h=0.1, b0=0.0, kn=(0.1, 0.2), nst=4, e1=0.05, e2=0.05))
    # the strong beams across eta (section 4.2; reviewer R's beams)
    for eta in (0.005, 0.02, 0.05, 0.1, 0.2)
        add("strong beam near round, eta $(eta)", near_round(eta); kind="gaussian_strong_beam")
    end
    add("strong beam elliptic 60 x 20 um (eta 0.8)", GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
        beta=(0.5, 0.2), alpha=(0.0, 0.0), sigma=(60.0e-6, 20.0e-6))); kind="gaussian_strong_beam")
    add("strong beam flat 200 x 3 um", GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
        beta=(1.0, 0.05), alpha=(0.0, 0.0), sigma=(200.0e-6, 3.0e-6))); kind="gaussian_strong_beam")
    # the Float32 drift-kick dipole off h and its neighbours (section 6.4, N/margins.jl)
    add("dk pure dipole o2 angle 0.01 nst 8", SBendSpec(L=1.0, angle=0.01, nst=8, bend_model=:drift_kick))
    add("dk pure dipole o4 angle 0.01 nst 6", SBendSpec(L=1.0, angle=0.01, nst=6, integrator_order=4, bend_model=:drift_kick))
    add("dk pure dipole o2 angle 0.01 nst 8, K0 0.999 h", MultipoleSpec(L=1.0, h=0.01, kn=(0.01 * 0.999,), nst=8))
    add("dk pure dipole o4 angle 0.01 nst 6, K0 1.001 h", MultipoleSpec(L=1.0, h=0.01, kn=(0.01 * 1.001,), nst=6, integrator_order=4))
    add("exact sector bend angle 1.0", SBendSpec(L=1.0, angle=1.0))
    add("exact sector bend angle 1.0 nst 3 order 4", SBendSpec(L=1.0, angle=1.0, nst=3, integrator_order=4))
    # the fingerprint's sbend_misaligned member (validation/lattice_magnet_fingerprint.jl:116)
    add("fingerprint sbend_misaligned", SBendSpec(L=1.0, angle=0.1, nst=2, x_offset=1.0e-4, tilt=0.01))
    return A
end
function caseL32()
    inst = Instance("added: case L, BBSCL ring at 32 cells (321 elements) [:cpu]", "added", "line (321)",
                    T -> begin
                        P_(s) = O._cross_backend_in_precision(s, T)
                        beta0, _ = reference_beta_gamma(275.0e9, PMASS_EV)
                        angle = 2pi / 16
                        qf = P_(QuadrupoleSpec(; L=0.5, k1=0.36, nst=1, integrator_order=2, fringe=:none))
                        qd = P_(QuadrupoleSpec(; L=0.5, k1=-0.36, nst=1, integrator_order=2, fringe=:none))
                        sf = P_(SextupoleSpec(; L=0.2, k2=1.0, nst=1, integrator_order=2, fringe=:none))
                        sd = P_(SextupoleSpec(; L=0.2, k2=-2.0, nst=1, integrator_order=2, fringe=:none))
                        d18, d20 = P_(DriftSpec(; L=1.8)), P_(DriftSpec(; L=2.0))
                        bend = P_(SBendSpec(; L=3.0, angle=angle, nst=1, integrator_order=2, bend_fringe=true, fringe=:none))
                        rf = P_(ThinRFCavitySpec(320 * beta0 * 299792458.0 / (8 * 15.0); voltage=2.0e6, e0=275.0e9, mc2=PMASS_EV,
                                                 charge=1, phase=0.0))
                        (rf, ntuple(i -> (qf, sf, d18, bend, d20, qd, sd, d18, bend, d20)[mod1(i, 10)], 320)...)
                    end)
    return [(inst, [Float64, Float32], 3, :cpu)]
end

# the census's supplementary instances (added after the first readings; the census's own scans): the drift-kick body
# across its step count (the faces' drift-kick twin at nst 64, order 4 read B), small and large pitches, translations
# between 1e-4 and 1e-2 m, and the particle-tune rows with their tune sources widened through T
function supp_list()
    A = Any[]
    add(label, spec) = push!(A, (Instance("supp: " * label, "supp", "supp", Pp(spec)), [Float64, Float32], nothing))
    for order in (2, 4), nst in (8, 16, 32, 64)
        add("dk body h 0.1 K0 h nst $(nst) o$(order)", SBendSpec(L=1.0, angle=0.1, nst=nst, integrator_order=order, bend_model=:drift_kick))
    end
    add("exact body h 0.1 nst 64 o4", SBendSpec(L=1.0, angle=0.1, nst=64, integrator_order=4))
    add("dk body h 0.1 b0 0.08 kn1 0.02 nst 64 o4 (the faces twin without faces, bend fringe off)",
        SBendSpec(L=1.0, h=0.1, b0=0.08, kn=(0.02,), nst=64, integrator_order=4, bend_model=:drift_kick, bend_fringe=false))
    for p in (1.0e-4, 2.0e-4, 3.0e-4, 5.0e-4, 3.0e-2)
        add("marker y_pitch $(p)", MarkerSpec(y_pitch=p))
    end
    for dx in (3.0e-4, 1.0e-3, 3.0e-3)
        add("sextupole x_offset $(dx) (the R1-8 sextupole)", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=dx))
        add("octupole x and y offsets $(dx) (the R1-8 octupole)", OctupoleSpec(L=0.15, k3=80.0, nst=2, x_offset=dx, y_offset=dx))
    end
    return A
end
function build_list()
    L = Any[]
    for s in SETS
        if s == "c2"
            append!(L, [(i, p, t, :both) for (i, p, t) in c2_list()])
        elseif s == "main" || s == "triage"
            append!(L, [(i, [Float64, Float32], nothing, :both) for i in all_instances()])
            s == "main" && append!(L, [(i, p, t, :both) for (i, p, t) in added_list()])
            s == "main" && append!(L, caseL32())
        elseif s == "added"
            append!(L, [(i, p, t, :both) for (i, p, t) in added_list()])
            append!(L, caseL32())
        elseif s == "supp"
            append!(L, [(i, p, t, :both) for (i, p, t) in supp_list()])
        elseif s == "tunes"
            append!(L, [(i, [Float64, Float32], nothing, :both) for i in all_instances() if occursin(r"particle tunes|composed line", i.label)])
        elseif s == "supp2"
            S2 = Any[]
            add2(label, spec) = push!(S2, (Instance("supp2: " * label, "supp2", "supp2", Pp(spec)), [Float64, Float32], nothing, :both))
            add2("sbend angle 0.1 nst 2 x_offset 1e-4", SBendSpec(L=1.0, angle=0.1, nst=2, x_offset=1.0e-4))
            add2("sbend angle 0.1 nst 2 tilt 0.01", SBendSpec(L=1.0, angle=0.1, nst=2, tilt=0.01))
            add2("sbend angle 0.1 nst 2 x_offset 1e-4 tilt 0.01 (the fingerprint member)", SBendSpec(L=1.0, angle=0.1, nst=2, x_offset=1.0e-4, tilt=0.01))
            add2("sbend angle 0.1 nst 2 x_offset 1e-3 tilt 0.01", SBendSpec(L=1.0, angle=0.1, nst=2, x_offset=1.0e-3, tilt=0.01))
            add2("quadrupole L 0.4 k1 0.8 x_offset 1e-4 tilt 0.01", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, x_offset=1.0e-4, tilt=0.01))
            add2("dk pure dipole o2 angle 0.01 nst 8, K0 0.999 h", MultipoleSpec(L=1.0, h=0.01, kn=(0.01 * 0.999,), nst=8))
            add2("dk pure dipole o4 angle 0.01 nst 6, K0 1.001 h", MultipoleSpec(L=1.0, h=0.01, kn=(0.01 * 1.001,), nst=6, integrator_order=4))
            append!(L, S2)
        elseif s == "caseL32"
            append!(L, caseL32())
        else
            error("unknown set $(s)")
        end
    end
    isempty(ONLYU) || (L = [x for x in L if occursin(Regex(ONLYU), x[1].label)])
    return [x for (j, x) in enumerate(L) if (j - 1) % SHARD[2] == SHARD[1]]
end

function main_u0()
    list = build_list()
    mkpath(OUTDIR)
    cmd = "U0_SET=$(join(SETS, ",")) U0_SHARD=$(SHARD[1])/$(SHARD[2]) U0_N=$(NU) U0_TAG=$(TAG) U0_ENVX=$(ENVX_MODE) U0_PREC=$(join(string.(PRECS), ",")) U0_TURNS=$(something(TURNS_OVERRIDE, "-")) U0_ONLY=$(repr(ONLYU)) jl-U0 --threads=$(Threads.nthreads()) u0_run.jl (tree 65d772b)"
    io_i = open(joinpath(OUTDIR, TAG * ".inst.tsv"), "w"); io_r = open(joinpath(OUTDIR, TAG * ".rows.tsv"), "w")
    println(io_i, "# ", cmd); println(io_r, "# ", cmd)
    println(io_i, INST_HEADER); println(io_r, ROW_HEADER)
    println("U0 census: ", length(list), " instances, N = ", NU, ", threads ", Threads.nthreads(), ", gpu ", GPU_OK, ", envX ", ENVX_MODE, "; ", cmd)
    bases = Dict(T => O._contract_default_initial_rep(NU, T) for T in (Float64, Float32))
    t_all = time()
    for (inst, precs, turns0, arms) in list
        turns = TURNS_OVERRIDE === nothing ? turns0 : TURNS_OVERRIDE
        for T in precs
            T in PRECS || continue
            t0 = time()
            rec = if ENVX_MODE == "eager"
                census(inst, T, bases[T]; turns=turns, gpu=(arms === :both))
            else
                r = census(inst, T, bases[T]; turns=turns, gpu=(arms === :both), envx=false)
                need = lazy_need(r)
                r[:lazy_envx] = need
                if need
                    r2 = census(inst, T, bases[T]; turns=turns, gpu=(arms === :both), envx=true)
                    r2[:lazy_envx] = true
                    r2[:times][:first_pass] = sum(values(r[:times]))
                    r = r2
                end
                r
            end
            rec[:times][:total] = time() - t0
            write_rec(io_r, io_i, rec)
            println(@sprintf("DONE | %-70s | %s | %6.1f s | ref %s | %s", inst.label, T, time() - t0, rec[:ref],
                             rec[:error] === nothing ? "" : rec[:error]))
            flush(stdout)
        end
    end
    close(io_i); close(io_r)
    println(@sprintf("U0 census DONE in %.1f s", time() - t_all))
end
"""The reader's lazy rule for envX: some arm farther than C_A(P) at some turn in either metric's ulps."""
function lazy_need(rec)
    rec[:error] === nothing || return false
    haskey(rec, :rows) || return false
    T = rec[:T]
    for r in rec[:rows]
        P = rec[:P1] * r.t
        CA = max(64.0, 16 * sqrt(P))
        for d in (r.d_cpu, r.d_gpu)
            isnan(d) && continue
            for S in (r.S_turn, r.S_elem)
                (isnan(S) || S == 0) && continue
                d / Float64(eps(T(S))) > CA && return true
            end
        end
    end
    return false
end
"""U0_MODE=survival: the note's five-probe survival check (u0_survival.jl's `lattice_survives_series`) on every single
lattice-magnet instance of the list, per precision, at 1, 2, 3 passes, beside the CPU beam's survival per turn (N)."""
function survival_u0()
    include(joinpath(@__DIR__, "u0_survival_fns.jl"))
    list = build_list()
    out = joinpath(OUTDIR, TAG * ".surv.tsv")
    open(out, "w") do io
        println(io, "# U0_MODE=survival U0_SET=$(join(SETS, ",")) U0_N=$(NU) jl-U0 u0_run.jl (tree 65d772b)")
        println(io, join(["label", "T", "op", "q", "alive"], '\t'))
        for (inst, precs, turns0, arms) in list, T in precs
            el = try quiet(() -> inst.build(T)) catch err; println(io, join([inst.label, T, "BUILD FAILED", "-", "-"], '\t')); continue end
            el isa ElementSpec || continue
            op = try quiet(() -> compile_runtime(el)) catch; continue end
            inner = op
            while inner isa Union{Octopus.MisalignedElement,Octopus.RefTilted,Octopus.TurnModulated}
                inner = inner.inner
            end
            inner isa Octopus.LatticeMagnet || continue
            q = Base.invokelatest(lattice_survives_series, inner, 3)
            base = O._contract_default_initial_rep(NU, T)
            al = Int[]
            r = to_backend(base, CPU)
            for t in 1:3
                quiet(() -> track!(r, (op,), 1; policy=CPU))
                push!(al, alive(r))
            end
            println(io, join(Any[inst.label, T, nameof(typeof(inner)), join([isinf(x) ? "inf" : string(round(x; sigdigits=4)) for x in q], ","), join(al, ",")], '\t'))
            flush(io)
        end
    end
    println("survival DONE")
end
get(ENV, "U0_MODE", "census") == "survival" ? survival_u0() : main_u0()
