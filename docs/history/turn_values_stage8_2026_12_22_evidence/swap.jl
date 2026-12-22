# julia --startup-file=no --project=. --threads=4 swap.jl
# Process-local counting method. Forward each call to the unmodified
# generic implementation. Timing covers a full one-turn call including
# admission and checking the stored digest, excluding beam attachment.
using Octopus, SHA
const O = Octopus
@eval Octopus begin
    const _calls = Ref(0)
    function _spectral_synthesis(p::NamedTuple, seed::UInt64, id::UInt64,
                                 lane::Int, a::Symbol, t::Type{T}, name) where T<:AbstractFloat
        _calls[] += 1
        invoke(_spectral_synthesis, Tuple{Any,UInt64,UInt64,Int,Symbol,Type{T},Any},
               p,seed,id,lane,a,t,name)
    end
end
function sample(T, aperture, N)
    set_global_rng!(seed=42, method=:philox)
    id = 1678291
    band = (1/64, 0.5)
    source = SpectralNoise(1e-5,band,:flat; turns=N,rng_id=id,lane=7)
    kick = HKickerSpec{T}(;hkick=source)
    parts = aperture ? (kick,ApertureSpec{T}(;x_limit=1.,y_limit=1.)) : (kick,)
    lat = Lattice(BeamLine("swap",parts...);eltype=T)
    policy = CPUThreadsExecutionPolicy(threads=4)
    beams = ntuple(i->Beam(Phase6DRep((zeros(T,10000) for _ in 1:6)...), CPUThreadsBackend; reference=ReferenceParticle(:proton;E0=275e9), npart=1e10),2)
    task = TrackingTask(lat;policy)
    lat.beam = first(beams)
    execute!(task;turns=1)
    function measure(arm,trial)
        count = O._calls[]
        prev = only(O._turn_plan(task).row.tables)
        line = task.runtime_entries_cache[]
        if arm == :swap
            lat.beam = lat.beam === beams[1] ? beams[2] : beams[1]
        end
        if arm == :synthesis
            m = @timed spectral_turn_table(:flat,1e-5,band;turns=N,seed=42,rng_id=id,lane=7)
            @assert m.value.source.digest == prev.digest && O._calls[] == count+1
        else
            m = @timed execute!(task;turns=1)
        end
        tab = only(O._turn_plan(task).row.tables)
        @assert tab.digest == prev.digest
        @assert (line !== task.runtime_entries_cache[]) == (aperture && arm == :swap)
        @assert all(a -> all(isfinite,a),coordinate_arrays(lat.beam.rep))
        hash = bytes2hex(sha256(reinterpret(UInt8,vcat(coordinate_arrays(lat.beam.rep)...))))
        trial > 0 && println(join((T,aperture,N,trial,arm,round(Int,1e9*m.time),m.bytes,
              O._calls[]-count,prev===tab,tab.digest,hash),'\t'))
    end
    for j in -1:9
        for arm in (isodd(j) ? (:warm,:swap,:synthesis) : (:synthesis,:swap,:warm))
            measure(arm,j)
        end
    end
    flush(stdout)
end
println("T\taperture\tN\ttrial\tarm\tns\tbytes\tcalls\tsame\ttable\tcoordinates")
for T in (Float64,Float32), ap in (false,true), N in (4096,262144)
    sample(T,ap,N)
end
