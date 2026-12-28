using Octopus
const O=Octopus
function check(T)
    thin = compile_runtime(O._thin_strong_beam_spec(T; kbb=1e-8, beta=(.82,.075), sigma=(110e-6,12e-6)))
    for (name,op) in ((:thin,thin),(:sliced,compile_runtime(GaussianStrongBeamSpec{T}(;
               ns=3,sigz=.007,kbb=1e-8,beta=(.82,.075),sigma=(110e-6,12e-6)))))
        try
            line=O.CompositeLine((compile_runtime(DriftSpec{T}(L=.5)),op))
            view=O.Adapt.adapt(O._StrongBeamDeviceViews{T}(64,nothing),line)
            @assert isbits(O.CUDA.cudaconvert(view))
            @assert try
                O.CompositeLine(view.ops)
                false
            catch e
                e isa ArgumentError
            end
            println(T," ",name," adapted to ",nameof(typeof(last(view.ops))),", direct input refused")
        catch err
            println(T," ",name," ",sprint(showerror,err))
        end
    end
end
println(VERSION, " ", Threads.nthreads()," ", O.CUDA.name(O.CUDA.device()))
check(Float32)
check(Float64)
