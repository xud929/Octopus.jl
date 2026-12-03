# Stage 6A-0 / 6A-1 (plan 8.1, ruling 36): the bitwise fingerprint of every RF cavity spelling.
#   julia --project=. --threads=1 result/api_migration_2026_12_01/stage6/rf_fingerprint.jl > <out>
# Two sections per spelling: `OP` lines (the compiled runtime element's fields as bit patterns, the
# part that must be identical on the starting and the stage-6 tree) and `PARAMS` lines (the stored
# parameters, which 6A-1 changes by design for the voltage route). A `TWIN` line compiles the
# strength-built twin of each voltage-built spelling from the same numbers and says whether the two
# compiled elements are field-identical (the design's "bitwise identical to the strength-built
# element"). Knob-built spellings are compiled at two knob values. Task-compiled lines show the
# survey-bound cavities (a harmon cavity's k, ds_turn) through `_runtime_entries`.
using Octopus
const O = Octopus
bits(x::Float64) = "f64:" * string(reinterpret(UInt64, x); base=16, pad=16)
bits(x::Float32) = "f32:" * string(reinterpret(UInt32, x); base=16, pad=8)
bits(x::Integer) = "int:" * string(x)
bits(x::Bool) = "bool:" * string(x)
bits(x::O.AbstractKnobExpression) = "expr:" * string(x)
bits(x::Nothing) = "nothing"
bits(x) = "other:" * repr(x)
function opdump(io, prefix, op)
    if op isa O.TurnModulated
        println(io, prefix, " wrapper ", nameof(typeof(op)), " rule=", repr(op.rule))
        opdump(io, prefix * ".base", op.base)
        println(io, prefix, " inner===base ", op.inner === op.base)
        return
    end
    println(io, prefix, " ", nameof(typeof(op)), "{", join(map(string, typeof(op).parameters), ","), "}")
    for f in fieldnames(typeof(op))
        v = getfield(op, f)
        v isa O.AbstractTrackingMethod && continue
        println(io, prefix, "  ", f, " = ", bits(v))
    end
end
function paramdump(io, label, spec)
    p = O.params(spec)
    println(io, "PARAMS ", label, " numeric_type=", O.numeric_type(spec), " keys=", join(sort!(collect(string.(keys(p)))), ","))
    for k in sort!(collect(keys(p)); by=string)
        v = p[k]
        v isa O.AbstractTrackingMethod && continue
        println(io, "PARAMS ", label, "  ", k, " = ", bits(v))
    end
end
fieldequal(a, b) = typeof(a) === typeof(b) && all(f -> (x = getfield(a, f); y = getfield(b, f);
    x isa O.AbstractTrackingMethod || isequal(x, y)), fieldnames(typeof(a)))
io = stdout
println(io, "RF-FINGERPRINT head=", strip(read(`git rev-parse --short HEAD`, String)), " julia=", VERSION)
@knob fp6.E0 = 275.0e9
@knob fp6.p0c = 2.5e9
@knob fp6.V = 12.0e6
@knob fp6.ee0 = 10.0e9
const F = 400.8e6
const P = PMASS_EV
const E = EMASS_EV
ref_p = ReferenceParticle(:proton; E0=275.0e9)
ref_e = ReferenceParticle(:electron; p0c=10.0e9)
ref_k = ReferenceParticle(:proton; E0=@knob_expr(fp6.E0))
ref_kp = ReferenceParticle(:proton; p0c=@knob_expr(fp6.p0c))
ref_ke = ReferenceParticle(:electron; E0=@knob_expr(fp6.ee0))
b_p, g_p = reference_beta_gamma(275.0e9, P)
s_p = rf_strength(; voltage=12.0e6, e0=275.0e9, charge=1, beta0=b_p)
b_e, g_e = reference_beta_gamma(ref_e)
s_e = rf_strength(; voltage=12.0e6, e0=ref_e.E0, charge=-1, beta0=b_e)
# label => (voltage-built spec, strength-built twin or nothing)
spellings = Any[
    "N_f64" => (ThinRFCavitySpec(F; strength=s_p, beta0=b_p, gamma0=g_p, phase=0.3, L=0.5), nothing),
    "L_f64" => (ThinRFCavitySpec(F; voltage=12.0e6, e0=275.0e9, mc2=P, phase=0.3, L=0.5),
                ThinRFCavitySpec(F; strength=s_p, beta0=b_p, gamma0=g_p, phase=0.3, L=0.5)),
    "L_f64_charge3" => (ThinRFCavitySpec(F; voltage=1.1e6, e0=275.0e9, mc2=P, charge=3),
                        ThinRFCavitySpec(F; strength=rf_strength(; voltage=1.1e6, e0=275.0e9, charge=3, beta0=b_p), beta0=b_p, gamma0=g_p)),
    "L_ref_p" => (ThinRFCavitySpec(F; voltage=12.0e6, reference=ref_p, phase=0.3, L=0.5),
                  ThinRFCavitySpec(F; strength=s_p, beta0=b_p, gamma0=g_p, phase=0.3, L=0.5)),
    "L_ref_e" => (ThinRFCavitySpec(F; voltage=12.0e6, reference=ref_e),
                  ThinRFCavitySpec(F; strength=s_e, beta0=b_e, gamma0=g_e)),
    "N_ref_p" => (ThinRFCavitySpec(F; strength=s_p, reference=ref_p), nothing),
    "L_harmon" => (ThinRFCavitySpec(; harmon=360, voltage=12.0e6, reference=ref_p),
                   ThinRFCavitySpec(; harmon=360, strength=s_p, beta0=b_p, gamma0=g_p)),
    "L_f32typed_f64inputs" => (ThinRFCavitySpec{Float32}(F; voltage=12.0e6, e0=275.0e9, mc2=P, phase=0.3, L=0.5),
                               ThinRFCavitySpec{Float32}(F; strength=s_p, beta0=b_p, gamma0=g_p, phase=0.3, L=0.5)),
    "L_f32typed_ref" => (ThinRFCavitySpec{Float32}(; harmon=1, voltage=2.0e5, phase=asin(0.5), reference=ReferenceParticle(:proton; E0=2.5e9)),
                         ThinRFCavitySpec{Float32}(; harmon=1, strength=rf_strength(; voltage=2.0e5, e0=2.5e9, charge=1, beta0=reference_beta(2.5e9, P)), beta0=reference_beta(2.5e9, P), gamma0=2.5e9 / P, phase=asin(0.5))),
    "L_untyped_allf32" => (ThinRFCavitySpec(197.0f6; voltage=1.0f6, e0=275.0f9, mc2=Float32(P), phase=0.3f0),
                           ThinRFCavitySpec(197.0f6; strength=rf_strength(; voltage=1.0f6, e0=275.0f9, charge=1, beta0=reference_beta(275.0f9, Float32(P))),
                                            beta0=reference_beta(275.0f9, Float32(P)), gamma0=275.0f9 / Float32(P), phase=0.3f0)),
    "L_untyped_mixed" => (ThinRFCavitySpec(F; voltage=1.0f6, e0=275.0e9, mc2=P, charge=3),
                          ThinRFCavitySpec(F; strength=rf_strength(; voltage=1.0f6, e0=275.0e9, charge=3, beta0=b_p), beta0=b_p, gamma0=g_p)),
    "L_noise_white" => (ThinRFCavitySpec(F; voltage=12.0e6, reference=ref_p, phase_noise=WhiteNoise(1.0e-3; rng_id=9101)), nothing),
    "L_noise_table_f32" => (ThinRFCavitySpec{Float32}(F; voltage=12.0e6, e0=275.0e9, mc2=P, strength_noise=TurnTable([0.01f0, 0.02f0])), nothing),
    "K_E0" => (ThinRFCavitySpec(F; voltage=12.0e6, reference=ref_k, phase=0.3), nothing),
    "K_p0c" => (ThinRFCavitySpec(F; voltage=12.0e6, reference=ref_kp), nothing),
    "K_e_E0" => (ThinRFCavitySpec(F; voltage=12.0e6, reference=ref_ke), nothing),
    "K_flat_e0" => (ThinRFCavitySpec(F; voltage=12.0e6, e0=@knob_expr(fp6.E0), mc2=P), nothing),
    "K_knob_voltage" => (ThinRFCavitySpec(F; voltage=@knob_expr(fp6.V), reference=ref_p), nothing),
    "K_harmon_f32" => (ThinRFCavitySpec{Float32}(; harmon=1, voltage=2.0e5, phase=asin(0.5), reference=ref_k), nothing),
    "K_noise" => (ThinRFCavitySpec(F; voltage=12.0e6, reference=ref_k, phase_noise=WhiteNoise(1.0e-3; rng_id=9102)), nothing),
    "A_f64" => (ThinAcceleratingCavitySpec(1.3e9; voltage=25.0e6, e0=1.0e9, mc2=E),
                ThinAcceleratingCavitySpec(1.3e9; strength=rf_strength(; voltage=25.0e6, e0=1.0e9, charge=1, beta0=reference_beta(1.0e9, E)), beta0=reference_beta(1.0e9, E), gamma0=1.0e9 / E)),
    "A_ref_phase" => (ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=ReferenceParticle(:proton; E0=2.5e9), phase=0.2, L=0.3), nothing),
    "A_f32typed" => (ThinAcceleratingCavitySpec{Float32}(1.3e9; reference=ReferenceParticle(:proton; E0=2.5e9), voltage=1.0e8), nothing),
    "A_K" => (ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=ref_k), nothing),
    "A_N" => (ThinAcceleratingCavitySpec(1.3e9; strength=0.05, beta0=reference_beta(2.5e9, P), gamma0=2.5e9 / P), nothing),
]
for (label, (spec, twin)) in spellings
    paramdump(io, label, spec)
    for kv in (label[1] == 'K' || label[1:2] == "A_" && occursin("K", label) ? (275.0e9, 300.0e9) : (nothing,))
        if kv !== nothing
            set_knob!("fp6.E0", kv); set_knob!("fp6.p0c", kv / 110); set_knob!("fp6.ee0", kv / 27.5); set_knob!("fp6.V", kv / 22916.0)
        end
        tag = kv === nothing ? "" : "@E0=$(kv)"
        op = try compile_runtime(spec) catch err; err end
        if op isa Exception
            println(io, "OP ", label, tag, " THREW ", first(split(sprint(showerror, op), '\n')))
        else
            opdump(io, "OP " * label * tag, op)
        end
    end
    if twin !== nothing
        ta = compile_runtime(spec); tb = compile_runtime(twin)
        println(io, "TWIN ", label, " strength_built_fieldequal=", fieldequal(ta, tb))
    end
end
set_knob!("fp6.E0", 275.0e9)
# Task-compiled lines: the survey binding (ds_turn, a harmon cavity's k) on the compiled cavities.
cpu = CPUThreadsExecutionPolicy(threads=1)
for (label, elems) in Any[
        "T_harmon_ref" => (DriftSpec(L=100.0), ThinRFCavitySpec(; harmon=1, voltage=2.0e5, phase=asin(0.5), reference=ref_p)),
        "T_harmon_K_noise" => (DriftSpec(L=100.0), ThinRFCavitySpec(; harmon=1, voltage=2.0e5, phase=asin(0.5), reference=ref_k, phase_noise=WhiteNoise(1.0e-5; rng_id=9103))),
        "T_two_harmon_K_f32" => (DriftSpec{Float32}(L=100.0), ThinRFCavitySpec{Float32}(; harmon=1, voltage=2.0e5, reference=ref_k),
                                 ThinRFCavitySpec{Float32}(; harmon=2, voltage=2.0e5, reference=ref_k)),
        "T_acc_then_ring" => (ThinAcceleratingCavitySpec(1.3e9; voltage=1.0e8, reference=ReferenceParticle(:proton; E0=2.5e9)),
                              DriftSpec(L=10.0))]
    task = TrackingTask(elems; policy=cpu, loss_report=false)
    entries = try O._runtime_entries(task) catch err; err end
    if entries isa Exception
        println(io, "OP ", label, " TASK-COMPILE THREW ", first(split(sprint(showerror, entries), '\n')))
        continue
    end
    i = 0
    for e in entries
        e isa O.PhysicsEntry || continue
        el = e.element
        (el isa O.ThinRFCavity || el isa O.ThinAcceleratingCavity || el isa O.TurnModulated) || continue
        i += 1
        opdump(io, "OP $(label)[$(i)]", el)
    end
end
println(io, "RF-FINGERPRINT END")
