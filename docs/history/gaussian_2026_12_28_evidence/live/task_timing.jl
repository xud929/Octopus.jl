function timed_window(context,turns)
    (;task,pair)=context
    sync()
    metrics = @timed begin
        if cfg.cuda
            # Stream span includes launch gaps, host-side coordination and
            # explicit completion. It does not isolate individual kernels.
            C.@elapsed begin
                execute!(task,pair...;turns)
                C.synchronize()
            end
        else
            execute!(task,pair...;turns)
            nothing
        end
    end
    @assert all(b->all(v->all(isfinite,v),b),map(snap,pair))
    (;wall=metrics.time,stream=metrics.value,bytes=metrics.bytes,gctime=metrics.gctime,
      compile=metrics.compile_time,states=map(snap,pair))
end
