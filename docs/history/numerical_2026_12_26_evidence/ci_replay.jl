# Usage: julia --startup-file=no ci_replay.jl ROOT
# Evaluate the actual launch scheduler on a synthetic clock. The four
# start offsets are the rounded cumulative times in run 552. The fifth
# duration is a local control on the original source, not a remote time.
include(joinpath(only(ARGS),"test","suite_structure.jl"))
src = read(joinpath(only(ARGS),"test","suite","mpi.jl"),String)
units = suite_units(src)
clock = Module(:DeadlineReplay)
Core.eval(clock,quote
    const now = Ref(UInt64(0))
    time_ns() = now[]
end)
for name in ("_side_by_side","_bounded_seam")
    Core.eval(clock,only(u.expr for u in units if u.name==name))
end
# Extract both launch order and the rank weights used by the test.
block = only(u for u in units if u.name=="The multi-process seam runs under an MPI launcher")
function assignment(name,x)
    x isa Expr || return nothing
    x.head == :(=) && x.args[1] === name && return x
    for a in x.args
        r=assignment(name,a)
        r===nothing || return r
    end
end
for name in (:threads_per_rank,:launches,:weights)
    Core.eval(clock,assignment(name,block.expr))
end
stops = [parse(Float64,m.captures[1]) for m in eachmatch(r"\(([\d.]+) s into the seam\)",read(joinpath(@__DIR__,"ci552.txt"),String))]
@assert length(stops)==4
limits=Float64[]
function replay()
    local_case = read(joinpath(@__DIR__,"mpi-case.txt"), String)
    elapsed = parse(Float64, only(match(r"seconds=([0-9.]+) ok=true",local_case).captures))
    durations = [diff([0.;stops]); elapsed; 60.]
    try
        clock._bounded_seam(clock.launches,clock.weights;budget=4) do item,limit
            i=length(limits)+1
            push!(limits,limit)
            println("item=",item," at=",clock.now[]*1e-9," limit=",limit," replay=",durations[i])
            durations[i] > limit && error("shared deadline interrupted launch $i")
            clock.now[] += round(UInt64,1e9*durations[i])
        end
    catch e
        println(sprint(showerror,e))
        return 1
    end
    @assert length(limits)==length(clock.launches)
    @assert limits[5]==1800
    return 0
end
exit(replay())
