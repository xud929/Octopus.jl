# Watches every cuFFT handle: is its last transform complete when it is given back, and when another stream runs it?
Core.eval(F, quote
    const U5_MAX = 1 << 14
    const U5_EV = Any[nothing for _ in 1:U5_MAX]      # the event recorded behind the handle's last transform
    const U5_SID = Any[nothing for _ in 1:U5_MAX]     # the stream of that transform
    const U5_N = Dict(k => Threads.Atomic{Int}(0) for k in (:exec, :give_done, :give_busy, :cross_done, :cross_busy))
    const U5_OFF = Ref(false)
    u5busy(h) = !U5_OFF[] && U5_EV[h] !== nothing && !CUDACore.isdone(U5_EV[h])
    function unsafe_execute!(plan::CuFFTPlan{T,S,K,inplace}, x::DenseCuArray{S}, y::DenseCuArray{T}) where {T,S,K,inplace}
        h = Int(plan.handle); s = stream()
        if U5_SID[h] !== nothing && U5_SID[h] != s
            Threads.atomic_add!(U5_N[u5busy(h) ? :cross_busy : :cross_done], 1)
        end
        update_stream(plan)
        cufftXtExec(plan, x, y, K)
        e = CUDACore.CuEvent(CUDACore.EVENT_DISABLE_TIMING)
        CUDACore.record(e, s)
        U5_EV[h] = e; U5_SID[h] = s
        Threads.atomic_add!(U5_N[:exec], 1)
        return
    end
    function CUDACore.unsafe_free!(plan::CuFFTPlan)
        if plan.handle != C_NULL
            h = Int(plan.handle)
            h > 0 && U5_EV[h] !== nothing && Threads.atomic_add!(U5_N[u5busy(h) ? :give_busy : :give_done], 1)
            context!(plan.ctx) do
                cufftReleasePlan(plan.handle)
            end
            plan.handle = C_NULL
        end
        if !isnothing(plan.buffer)
            CUDACore.unsafe_free!(plan.buffer)
        end
    end
end)
u5reset() = foreach(a -> a[] = 0, values(F.U5_N))
u5counts() = join((string(k, " ", F.U5_N[k][]) for k in (:exec, :give_done, :give_busy, :cross_done, :cross_busy)), "  ")
atexit(() -> (F.U5_OFF[] = true))
