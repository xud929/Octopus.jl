# (U7, 2026-12-11: unit U6's lib.jl, copied unchanged from ../../../simplification_batch_s1_2026_12_11_evidence/U6/probes/lib.jl)
# U6 probe library (the simplification batch's first session, 2026-12-11): the large-step warning's survival
# criterion C3o measured on grids it was not tuned on. CPU only, Float64.
#
# A probe particle (a, 0, a, 0, 0, 0) is tracked through ONE element repeated, pass after pass, under the
# drift-kick model and under its `:exact` twin (the same magnet with its kick's dipole moved into the exact map,
# b0 + K0, no kick dipole). Two loss definitions are recorded per probe: R1's (non-finite, or |x| or |y| > 1 m) and
# the kernel's own (non-finite only). 0 = kept through NPASS passes.
using Octopus, Logging, Printf
const O = Octopus
const NPASS = 100
const AMPS = (1.0e-6, 1.0e-5, 1.0e-4, 1.0e-3)

quiet(f) = with_logger(f, NullLogger())
build(spec) = quiet(() -> compile_runtime(spec))
bare(op) = (while op isa O.MisalignedElement || op isa O.RefTilted; op = op.inner; end; op)
route(op) = typeof(op).parameters[9]
order_of(op) = typeof(op).parameters[4]
pass(op, v) = O.track_particle(op.method, op, v...)

# (pass lost under R1's definition, pass lost under the kernel's), 0 = kept through npass
function probe(op, amp; npass=NPASS)
    v = (amp, 0.0, amp, 0.0, 0.0, 0.0)
    kr = 0
    for k in 1:npass
        v = pass(op, v)
        if any(x -> !isfinite(x), v)
            kr == 0 && (kr = k)
            return (kr, k)
        end
        kr == 0 && (abs(v[1]) > 1 || abs(v[3]) > 1) && (kr = k)
    end
    return (kr, 0)
end

# the class point's beam (`_contract_default_initial_rep`), alive (all six finite) after `passes`
# (alive under the kernel's loss, alive under R1's: never beyond |x| or |y| = 1 m at a pass's end)
function beam_alive(op, n, passes)
    rep = O._contract_default_initial_rep(n, Float64)
    far = falses(n)
    for _ in 1:passes
        track!(rep, (op,), 1; policy=CPUThreadsExecutionPolicy(threads=1))
        x = coordinate_arrays(rep)
        for i in 1:n
            (abs(x[1][i]) > 1 || abs(x[3][i]) > 1) && (far[i] = true)
        end
    end
    x = coordinate_arrays(rep)
    fin = [all(k -> isfinite(x[k][i]), 1:6) for i in 1:n]
    return count(fin), count(i -> fin[i] && !far[i], 1:n)
end

# today's trigger (C0) on the base tree: in scope and q = |g| |h - b0| (L/nst)^3 > 0.25
function c0(op)
    op isa O.LatticeMagnet || return (false, NaN, false)
    M, T, N, ORDER, F, MC, NC, C = typeof(op).parameters[1:8]
    scope = C && (N > 0 || NC > 0) && !iszero(real(O._dk_dipole(op.kn, op.psi)))
    scope || return (false, NaN, false)
    hstep = abs(op.L) / op.nst
    q = abs(O._dk_kick_design_gradient(op)) * abs(op.h - op.b0) * hstep^3
    return (true, q, ORDER == 4 && q > 0.25)
end

# The twin from a compiled Float64 magnet's own values (used where no spec-level twin exists: the regime rows, the
# ESR's bodies, the lattices): b0 + kn[1] in the exact map, kn[1] = 0, the curved potential re-formed from the
# remaining content, the route and design formed as `_lattice_magnet` forms them. Also the magnet at another nst.
function rebuild(op::O.LatticeMagnet; b0=op.b0, kn=op.kn, ks=op.ks, nst=op.nst)
    M, T, N, ORDER, F, MC, NC, C = typeof(op).parameters[1:8]
    h, L = op.h, op.L
    knv, ksv = O._strength_tuples(T, collect(T, kn), collect(T, ks))
    combined = O._needs_curved_potential(knv, ksv, h)
    mc = combined ? (MC > 0 ? MC : 8) : 0
    psi = combined ? O._curved_potential_coeffs(T, knv, ksv, h, mc) : ()
    bend = !(b0 == 0)
    O._dk_route(bend, C, h, knv, ksv, psi, L, nst, ORDER) && (bend = :drift_kick)
    design = bend === true ? O._bend_body_design(T, h, b0, L, nst, ORDER, isempty(knv) && isempty(psi)) :
             bend === :drift_kick ? O._dk_body_design(T, h, knv, ksv, psi, L, nst, ORDER) : nothing
    return O.LatticeMagnet{M,T,length(knv),ORDER,F,mc,length(psi),C,bend,typeof(design)}(
        op.method, L, h, b0, knv, ksv, psi, nst, op.e1, op.e2, op.fint1, op.fint2, op.hgap1, op.hgap2,
        op.hface1, op.hface2, op.va, op.vs, op.wc1, op.wc2, op.hf, op.kill1, op.kill2, design)
end
twin_of(op) = isempty(op.kn) ? nothing :
    rebuild(op; b0=op.b0 + op.kn[1], kn=(zero(op.kn[1]), op.kn[2:end]...))

# one magnet: (route, c0 scope, q, c0 warned, per amplitude (kd_r1, kd_k, kt_r1, kt_k), beam400 dk/twin at 100,
# beam2000 dk/twin at 3)
function measure(op, tw; beams=true)
    sc, q, w0 = c0(op)
    pr = [(probe(op, a)..., probe(tw, a)...) for a in AMPS]
    b = beams ? (beam_alive(op, 400, NPASS)..., beam_alive(tw, 400, NPASS)..., beam_alive(op, 2000, 3)..., beam_alive(tw, 2000, 3)...) :
                (-1, -1, -1, -1, -1, -1, -1, -1)
    return (; route=route(op), sc, q, w0, pr, b)
end
fmt(m) = join(Any[m.route, Int(m.sc), @sprintf("%.6g", m.q), Int(m.w0),
                  join([join(p, ",") for p in m.pr], ";"), join(m.b, ",")], "\t")
