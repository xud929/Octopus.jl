# Run with julia --project=. --threads=4 validation/ring_integration.jl
# Output is TSV on stdout. No files, external inputs or environment options.
# Compare static Float64 drift-kick rings against independently compiled
# :exact twins with identical gradients, order, step counts and faces.
# The historical U7 launch uses 400 deterministic particles and 1000 turns.
# Count survivors by six finite coordinates. Report signed fractional tune
# shifts, without a pass threshold on physical differences. Check an exact
# model rebuild, the original loss witnesses and the reference gradient's
# vertical half-trace against independent linear transport.
using Octopus, Test, Logging, LinearAlgebra
const O = Octopus
const ref = ReferenceParticle(; charge=1, mc2=PMASS_EV, E0=3.0e9)
function ring(kind, a, k, n, order, model; voltage=0.02)
    bend(h, g=0.0, face=0.0) = SBendSpec(L=1.0, angle=h, e1=face, e2=face, k1=g,
                                          nst=n, integrator_order=order, bend_model=model)
    if kind == :cf
        bf, bd, d = bend(pi/a,k), bend(pi/a,-k), DriftSpec(L=0.25)
        return BeamLine("CF",ntuple(i -> (bf,d,bd,d)[mod1(i,4)], 4Int(a))...)
    end
    qd = QuadrupoleSpec(L=0.25, k1=-1.1, nst=4, integrator_order=4)
    qf = QuadrupoleSpec(L=0.35, k1=1.5, nst=4, integrator_order=4)
    d = DriftSpec(L=0.6)
    b = bend(a,0.0,kind == :rect ? a/2 : 0.0)
    rf = ThinRFCavitySpec(400.0e6; strength=voltage,reference=ref)
    BeamLine("DBA",qd,d,b,d,qf,d,b,d,qd,rf)
end

# From the linear y'' = k1 y at the design orbit. The vertical map of
# an exact sector dipole is a drift. A finite-step reference still splits
# its gradient, so compare the continuum separately from the split map.
function continuum_trace(cells, k)
    q = sqrt(k)
    plus = [cosh(q) sinh(q)/q; q*sinh(q) cosh(q)]
    minus = [cos(q) sin(q)/q; -q*sin(q) cos(q)]
    d = [1.0 0.25; 0.0 1.0]
    return tr((d*minus*d*plus)^Int(cells))/2
end

function vertical_trace(op)
    M = one_turn_matrix(op).matrix
    return (M[3,3] + M[4,4])/2
end

show_tunes(x) = x === nothing ? "unavailable" : join(x ./ (2pi), ",")
function fields(arm)
    residual = arm.residual
    d = arm.optics === nothing ? 0 : size(arm.optics.matrix,1)
    err = d == 0 ? "unavailable" : maximum(abs, residual[1:d])
    return (arm.survivors,something(arm.first_loss,0),arm.tracked,arm.spectrum,arm.linear_status,
            arm.tune_status,show_tunes(arm.tunes),err,residual === nothing ? "unavailable" : residual[5])
end

function study(io)
    inputs = O._contract_default_initial_rep(400,Float64)
    a = RingIntegrationAnalysis(turns=1000)
    cases = ((:dba,0.6,0.0),(:dba,1.2,0.0),(:rect,0.4,0.0),(:cf,4,0.4),
             (:cf,8,0.75),(:cf,6,0.95),(:dba,0.8,0.0),(:rect,1.2,0.0),(:dba,0.2,0.0))
    armcols = ("alive","first_loss","tracked","spectrum","linear","status","tunes","residual","dz")
    println(io,join(("family","angle_or_cells","k1","order","nst","warnings","bends","survival",
                     ("$(arm)_$col" for arm in ("test","ref") for col in armcols)...,
                     "tune_shift","reference_cos_y","continuum_cos_y"),'\t'))
    for (kind, h, k) in cases, order in (2,4), n in (1,2,4,8)
        line = ring(kind,h,k,n,order,:drift_kick)
        logs,r = Test.collect_test_logs(()->analyze(a,line,inputs))
        warnings = count(l -> l.level == Logging.Warn && startswith(string(l.id),"lattice_dk_large_step"),logs)
        for l in logs
            startswith(string(l.id),"lattice_dk_large_step") || println(stderr,l.message)
        end
        @assert length(r.bends) == (kind == :cf ? 2h : 2)
        @assert all(b -> b.integrator_order == order && b.nst == n && b.h == b.reference_b0, r.bends)
        @assert r.particles == 400 && only(configuration_report(r)).resolved == 1000
        # Independent spec construction checks the assembled reference on
        # the axis, where all these exact rings have their fixed point.
        exact = compile_runtime(ring(kind,h,k,n,order,:exact))
        d = kind == :cf ? 4 : 6
        @assert one_turn_matrix(exact).matrix[1:d,1:d] == r.reference.optics.matrix
        c, b = r.candidate, r.reference
        @assert (r.tune_shift === nothing) == (c.tunes === nothing || b.tunes === nothing)
        @assert r.survival === :both_survive || r.tune_shift === nothing
        if order == 2 && n == 1 && ((kind == :dba && h in (0.6,1.2)) || (kind == :cf && h==4))
            @assert r.survival === :candidate_loss
        end
        cy = vertical_trace(exact)
        limit = kind == :cf ? continuum_trace(h,k) : "pure_dipole"
        if kind == :cf && h == 8 && order == 2 && n == 2
            # Independent one-cell second-order linear split. Allow 1e-12
            # absolute for roundoff in 16 products of the two halves.
            drift = [1.0 0.25; 0.0 1.0]
            step(g) = (drift * [1.0 0.0; g/2 1.0] * drift)^2
            @assert abs(cy - tr((drift * step(-k) * drift * step(k))^8)/2) < 1e-12
        end
        println(io,join((kind,h,k,order,n,warnings,length(r.bends),r.survival,
                         fields(c)...,fields(b)...,show_tunes(r.tune_shift),cy,limit),'\t'))
        flush(io)
    end
end
if abspath(PROGRAM_FILE) == @__FILE__
    study(stdout)
end
