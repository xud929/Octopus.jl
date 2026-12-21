# Linux-only measurement prelude. Run with numactl --physcpubind=4-7 --membind=0
# and four Julia default threads. Fail if a thread misses its requested CPU.
let n = Threads.nthreads(:default)
    @assert n == 4
    current = zeros(Int,n)
    Threads.@threads :static for i in 1:n
        cpu = i+3
        mask = zeros(UInt64,16)
        mask[1] = UInt64(1)<<cpu
        @assert ccall(:sched_setaffinity,Cint,(Cint,Csize_t,Ptr{UInt64}),0,sizeof(mask),mask) == 0
        current[i] = ccall(:sched_getcpu,Cint,())
        @assert current[i] == cpu
    end
    println(stderr, "Julia ",VERSION," default workers on CPUs ", current," load ",chomp(read("/proc/loadavg",String)))
end
