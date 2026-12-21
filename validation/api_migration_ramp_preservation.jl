#=
Frozen API-migration reference-program controls (initial source 7e0b74a).
Run: julia --project=. --threads=4 validation/api_migration_ramp_preservation.jl backend=cpu out=result/api-ramp
Arguments: backend=cpu|cuda, precision=32|64|both, turns=6, n=257, out=result/api-ramp.
Records every continued window's coordinates, actual boundary energy, saved
beam reference/typed parameters, compiled weak-beam factors and recompiles.
The whole-window and split-window endpoints must match bitwise on each backend.
The live-energy weak-strong scale is active. The legacy construction-energy
scale remains an independent counterfactual. The existing RF-local and
strong-strong ramp restrictions remain unchanged. Constant and changing programs
and a 162-operation host line have separate arms. The two-RF/noise case is required.
API migration stage 4 (plan 2.6): the saved typed E0 is read through `typed_params`, the `params`
field where the tree's `Beam` stores one (7e0b74a through stage 4B-2) and the derived view's
internal `_beam_scalars` where it does not (stage 4B-3 on); tested on the type at run time, never
on a version, so one spelling runs on every tree and no recorded value or key changes.
API cleanup (plan step 2, owner decision 6, 2026-12-05): the `Beam` keyword `sigma` and property `params`
are removed and refused by name. The beam takes `emit = sigma .^ 2 ./ beta` at the unit default beta, `.^ 2`
alone (each size round-trips bit for bit in both precisions, so every recorded coordinate is unchanged), and
`typed_params` reads the derived view's `_beam_scalars` alone: the field branch served the trees before stage
4B-3, which this live copy no longer runs on (an archive tree's arm is regenerated with the copy recorded
beside its record).
GATE-CUDA-ARM: args backend=cuda precision=both turns=3 n=17 out=@TMP@ ; verdict "API-RAMP-PRESERVATION COMPLETE"
=#
using Octopus, SHA, TOML, LinearAlgebra
import CUDA
const SETTINGS=Dict("backend"=>"cpu","precision"=>"both","turns"=>"6","n"=>"257","out"=>"result/api-ramp")
for arg in ARGS
    pair=split(arg,'=';limit=2)
    length(pair)==2 && haskey(SETTINGS,pair[1]) || error("unknown argument $(arg)")
    SETTINGS[pair[1]]=pair[2]
end
SETTINGS["backend"] in ("cpu","cuda") || error("invalid backend")
SETTINGS["precision"] in ("32","64","both") || error("invalid precision")
const DEVICE=SETTINGS["backend"]=="cuda"
DEVICE && (CUDA.functional() || error("CUDA requested but unavailable"))
const EXECUTION=DEVICE ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=1)
const NTURNS=parse(Int,SETTINGS["turns"])
const NM=parse(Int,SETTINGS["n"])
NTURNS>1 && NM>0 || error("turns must exceed one, n must be positive")
const DEST=abspath(SETTINGS["out"])
mkpath(DEST)
@knob api_migration_ramp.E0=2.5e9
const REF=ReferenceParticle(:proton;E0=@knob_expr(api_migration_ramp.E0))
arrays(b)=map(a->Array(a),coordinate_arrays(b))
typed_params(b)=Octopus._beam_scalars(b)
function digest(state)
    io=IOBuffer();foreach(a->write(io,reinterpret(UInt8,a)),state);bytes2hex(sha256(take!(io)))
end
function setup(T,case,flat)
    program=[2.5e9+(flat ? 0.0 : 1e5*i) for i in 0:NTURNS]
    @knob api_migration_ramp.E0 = TurnProgram(program; name="preservation")
    set_global_rng!(seed=123456789,method=:philox)
    b=Beam(NM,EXECUTION,T;reference=REF,npart=6.881e10,emit=(1e-4,5e-5,1e-2).^2,rng_id=87100)
    M=Matrix{T}(I,6,6);M[5,6]=-20.0
    kick=case=="weak_derived" ?
        (GaussianStrongBeamSpec{T}(;charge=-1,npart=1e9,beta=(1.0,1.0),sigma=(1e-3,1e-3),ns=1,sigz=1e-2),) : ()
    phase=flat ? 0.0 : asin(case=="two_noise" ? 0.25 : 0.5)
    noise=case=="two_noise" ? WhiteNoise(T(1e-5);rng_id=87200) : nothing
    rf=ThinRFCavitySpec{T}(;harmon=1,voltage=2e5,phase=noise === nothing ? phase : phase + noise,reference=REF)
    second=case=="two_noise" ? (ThinRFCavitySpec{T}(;harmon=2,voltage=2e5,reference=REF,
                   phase=phase+WhiteNoise(T(2e-5);rng_id=87201)),) : ()
    body=case=="large" ? ntuple(i->isodd(i) ? DriftSpec{T}(L=0.625) : ThinQuadrupoleSpec{T}(k1l=1e-5),160) : (DriftSpec{T}(L=100.0),)
    elems=case=="boundary" ? (Linear6DSpec{T}(matrix=M),) : (body...,Linear6DSpec{T}(matrix=M),kick...,rf,second...)
    task=TrackingTask(elems;reference_program=REF,policy=EXECUTION,loss_report=false)
    task,b,program,kick
end
function run(T,case,flat,split)
    task,b,program,kick=setup(T,case,flat)
    initial=arrays(b); rows=Any[]; audit=ExecutionAudit()
    measure=@timed with_execution_audit(audit) do
        for count in (split ? fill(1,NTURNS) : [NTURNS])
            entrance=b.reference.E0
            @assert entrance == program[task.next_turn[]+1]
            factors=Octopus._strong_beam_factors(b)
            scale=isempty(kick) ? 0.0 : Base.ScopedValues.with(Octopus._STRONG_BEAM_FACTORS=>merge(factors,(;E0_current=factors.E0))) do
                compile_runtime(only(kick)).thin.kbb
            end
            # Evaluate the counterfactual through the real scale consumer,
            # retaining the old typed-parameter rounding at this precision.
            live_factors=merge(factors,(;E0_current=Float64(T(entrance))))
            live_scale=isempty(kick) ? 0.0 : Base.ScopedValues.with(Octopus._STRONG_BEAM_FACTORS=>live_factors) do
                compile_runtime(only(kick)).thin.kbb
            end
            execute!(task,b;turns=count)
            @assert b.reference.E0 == program[task.next_turn[]+1]
            if !isempty(kick)
                logged=only(last(filter(r->r.consumer===:strong_beam_scale,execution_receipts(audit))).values.elements)
                @assert logged.kbb == live_scale
            end
            DEVICE && CUDA.synchronize()
            state=arrays(b)
            # `construction_E0`: the reference the beam was built on, read through the record's
            # `construction_reference` where the tree holds one (API migration stage 6, where `reference`
            # becomes the current reference) and `reference` where it does not; a field test, one spelling.
            push!(rows,Dict("next_turn"=>task.next_turn[],"entrance_E0"=>entrance,"exit_E0"=>b.reference.E0,
                "beam_reference_E0"=>b.reference.E0,"typed_E0"=>typed_params(b).E0,"compiled_kbb"=>scale,
                "construction_E0"=>(hasfield(typeof(b),:construction_reference) ? b.construction_reference.E0 : b.reference.E0),
                "counterfactual_live_kbb"=>live_scale,
                "coordinates"=>collect(state),"digest"=>digest(state)))
        end
    end
    receipts=[Dict("consumer"=>String(r.consumer),"backend"=>string(r.backend),"values"=>repr(r.values;context=:limit=>false)) for r in execution_receipts(audit)]
    record=Dict("case"=>case,"precision"=>string(T),"flat"=>flat,"split"=>split,"initial"=>collect(initial),"initial_digest"=>digest(initial),
        "rows"=>rows,"receipts"=>receipts,"seconds"=>measure.time,"bytes"=>measure.bytes)
    open(io->TOML.print(io,record;sorted=true),joinpath(DEST,"$(case)_$(T)_flat$(flat)_split$(split).toml"),"w")
    arrays(b)
end
open(io->TOML.print(io,Dict("settings"=>SETTINGS,"source"=>pathof(Octopus),"julia"=>string(VERSION),
    "cuda"=>CUDA.functional(),"device"=>DEVICE ? CUDA.name(CUDA.device()) : "inactive",
    "driver_sha256"=>bytes2hex(sha256(read(@__FILE__))));sorted=true),joinpath(DEST,"environment.toml"),"w")
types=SETTINGS["precision"]=="both" ? (Float32,Float64) : SETTINGS["precision"]=="32" ? (Float32,) : (Float64,)
for T in types,case in ("boundary","ring","weak_derived","two_noise","large"),flat in (true,false)
    whole=run(T,case,flat,false);split=run(T,case,flat,true)
    @assert all(isequal(a,b) for (a,b) in zip(whole,split))
    println("API-RAMP case=$(case) type=$(T) flat=$(flat) split_exact=true digest=$(digest(whole))")
    flush(stdout)
end
println("API-RAMP-PRESERVATION COMPLETE")
