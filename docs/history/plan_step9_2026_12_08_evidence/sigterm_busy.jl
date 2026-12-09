# What a SIGTERM'd Julia process runs while busy: atexit hooks (with the exit code), finally blocks.
# usage: julia --threads=N sigterm_busy.jl <dir> <mode>   mode = spin | threads | sleep
dir, mode = ARGS[1], ARGS[2]
fa = joinpath(dir, "atexit_$mode"); ff = joinpath(dir, "finally_$mode")
touch(ff)
atexit(code -> write(fa, "code=$code t=$(time())\n"))
println("ready ", getpid(), " threads=", Threads.nthreads()); flush(stdout)
function spin(n)
    s = 0.0
    for i in 1:n
        s += sin(i * 1e-9)
    end
    s
end
try
    if mode == "spin"
        while true; spin(10^9); end
    elseif mode == "threads"
        while true
            Threads.@threads for k in 1:Threads.nthreads()
                spin(10^9)
            end
        end
    else
        while true; sleep(0.5); end
    end
finally
    rm(ff; force=true)
end
