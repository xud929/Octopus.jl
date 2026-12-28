# Standalone process. The schema fault injections at the end are process-local.
using Octopus, SHA, Random
import CUDA
const O = Octopus
digest(b) = bytes2hex(sha256(reduce(vcat, [reinterpret(UInt8, Array(a)) for a in coordinate_arrays(b)])))
function draw(f)
    holder = Ref{Any}()
    audit = with_execution_audit() do
        holder[] = f()
    end
    r = only(r for r in execution_receipts(audit) if r.consumer == :beam_initialization)
    return holder[],get(r.values,:rebuilt,missing)
end
println("Julia ",VERSION, " threads ", Threads.nthreads()," ", CUDA.name(CUDA.device()))
set_global_rng!(seed=0x5eed,method=:philox)
for T in (Float32, Float64)
    p = CPUThreadsExecutionPolicy(threads=4)
    opts = (beta=(0.5,2.,3.),alpha=(0.1,-0.2,0.3),emit=(1e-9,2e-9,3e-6),
            R=(0.01,0.02,-0.03,0.04),mode=XY_MODEB,eta=(0.001,0.,0.002,0.),
            zeta=(0.1,0.01,0.,0.),initial_offset=(1e-4,0,-2e-4,0,0.01,1e-5),cutoff=2.2)
    b, fresh = draw(() -> Beam(96,p,T;opts...))
    gpu, rebuilt = draw(() -> Beam(b.recipe,CUDAExecutionPolicy()))
    println("mapped ",T," ",digest(b)," ",digest(gpu)," fresh=",fresh," rebuilt=",rebuilt)
    bounds = (lower=ntuple(i->0,6),upper=ntuple(i->1,6))
    for c in (Beam(64,p,T;distribution=:uniform,bounds...),Beam(p,T;grid_size=ntuple(i->2,6),bounds...))
        rb, flag = draw(() -> Beam(c.recipe,p))
        @assert digest(c)==digest(rb)
        println(c.recipe.form," ",T," ",digest(rb)," rebuilt=",flag)
    end
    println("explicit ", T," ",digest(Beam(96,p,T;opts...,rng=Xoshiro(1))))
end
println("line keys ",keys(machine_description_option_schema(:line)))
println("profile column ",any(c->first(c)=="profile",O._RA_BEAM_REFERENCE_COLUMNS))
println("bounded guard derived ",occursin(r"T in _COUNTER_RNG_FLOAT_TYPES .*bounded distributions",read("src/beam/Beam.jl",String)))
d = DriftSpec(L=0.25,name="D",template=SubString("Q1",1,1))
println("template stored ",typeof(getparam(d,:template)))
try
    BeamLine("R",d;template="Q")
    println("line template accepted")
catch e
    println(sprint(showerror,e))
end
mktempdir() do dir
    path = joinpath(dir,"test.madx")
    write(path,"beam,particle=proton,energy=100; k=2; q:quadrupole,l=.3,k1:=k; qf:q; f:qf,k1=3; ring:line=(q,qf,f); use,sequence=ring;")
    t=translate_madx(path)
    for n in ("q","qf","f")
        s=resolve_knobs(t.elements[n])
        println(n," ",getparam(s,:kn)[2]," ",get(O.params(s),:template,nothing))
    end
end
struct UnknownLength <: O.AbstractTrackOp end
try
    O._refuse_unknown_arc((UnknownLength(),),"ds_turn","test")
catch e
    println(sprint(showerror,e))
end
@assert validate_configuration_metadata()
for (fn,extra) in ((:tracking_task_option_schema,:policy),(:strong_strong_task_option_schema,:policy))
    original=getfield(O,fn)()
    for fake in (Base.structdiff(original,(;loss_report=nothing)),merge(original,NamedTuple{(extra,)}((original.artifact,))))
        @eval O $fn() = $fake
        try
            Base.invokelatest(validate_configuration_metadata)
            println(fn," drift accepted")
        catch e
            println(fn," ",sprint(showerror,e))
        end
    end
    @eval O $fn() = $original
end
