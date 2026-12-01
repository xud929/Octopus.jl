function affinity()
    mask=zeros(UInt8,128)
    result=ccall(:sched_getaffinity,Cint,(Cint,Csize_t,Ptr{UInt8}),0,length(mask),mask)
    result==0 || error("sched_getaffinity failed")
    [cpu for cpu in 0:1023 if mask[cpu÷8+1] & (UInt8(1) << (cpu%8)) != 0]
end
function pin(cpu)
    mask=zeros(UInt8,128);mask[cpu÷8+1] |= UInt8(1) << (cpu%8)
    result=ccall(:sched_setaffinity,Cint,(Cint,Csize_t,Ptr{UInt8}),0,length(mask),mask)
    result==0 || error("sched_setaffinity failed")
    observed=affinity();observed==[cpu] || error("affinity request was not consumed")
    (;julia_thread=Threads.threadid(),os_thread=ccall(:gettid,Cint,()),cpus=observed)
end
allowed=affinity(); ni=Threads.nthreads(:interactive);nd=Threads.nthreads(:default)
@assert ni<=1
@assert length(allowed)>=nd+ni
main=pin(first(allowed));workers=Vector{Any}(undef,nd)
Threads.@threads :static for index in 1:nd
    workers[index]=pin(allowed[index+ni])
end
println((default_threads=nd,interactive_threads=ni,initial_cpus=allowed,main,workers,final_main=affinity()))
