# Run with --project=<tree> --threads=4 and one argument, old or new.
# Exercise the host recorder only, with precomputed grids. The two orders
# have the same contributions. Count a fresh record separately from reuse.
using Octopus, SHA
const O = Octopus
const ordered = isdefined(O, :_pic_begin_mesh_pairs!)
@assert ARGS == [ordered ? "new" : "old"]
@assert Threads.nthreads() == 4
function record!(solver, pos, work)
    ordered && (rec = O._pic_begin_mesh_pairs!(solver, pos))
    for (key, a, b) in work
        if ordered
            O._pic_record_mesh_cell!(solver, key[3], a, b, true, key)
        else
            O._pic_record_mesh_cell!(solver, key[3], a, b, true)
        end
    end
    ordered && O._pic_finish_mesh_pairs!(rec)
    nothing
end
function point(n)
    solver = PICPoissonSolver(; grid=(128,128), batch_mode=:wavefront)
    pos = Dict((i,j)=>(i-1)*n+j for i=1:n for j=1:n)
    work = [((i,j,d), (width=i/j, height=d/i), (width=1.25i/j, height=1.25d/i))
            for i=1:n for j=1:n for d=1:2]
    rev = reverse(work)
    newrecord() = O._PICMeshCellRecord()
    function result(orders)
        r = newrecord()
        Base.ScopedValues.with(O._ACTIVE_PIC_MESH_CELL_SINK => r) do
            for batch in orders
                record!(solver, pos, batch)
            end
        end
        (r.solves, r.cached, r.sums, r.ratio_min, r.ratio_max)
    end
    ref = result((work,))
    @assert ref[1] == ref[2] == [n*n, n*n]
    same = ref == result((rev,))
    @assert same == ordered
    # Reuse with just one direction on two pairs, then an empty local turn.
    sparse = [work[3], work[end]]
    actual = result((work, sparse, empty(work)))
    @assert actual[1] == [n*n+1, n*n+1]
    extra = result((sparse,))
    @assert actual[3] == ref[3] + extra[3]
    @assert actual[4] == ref[4] && actual[5] == ref[5]
    if ordered
        @assert actual == result((rev, reverse(sparse), empty(work)))
        r = newrecord()
        Base.ScopedValues.with(O._ACTIVE_PIC_MESH_CELL_SINK => r) do
            duplicate = try
                record!(solver, pos, [work[1], work[1]])
                false
            catch e
                occursin("duplicate PIC mesh settlement", sprint(showerror,e))
            end
            @assert duplicate
        end
    end
    rec = newrecord()
    Base.ScopedValues.with(O._ACTIVE_PIC_MESH_CELL_SINK => rec) do
        record!(solver, pos, rev)
        println("state\t",n,"\t",same,"\t",bytes2hex(sha256(reinterpret(UInt8,vec(ref[3])))),
                "\t",Base.summarysize(rec),"\t",@allocated(record!(solver,pos,rev)))
        for block=1:11
            timed = @timed for _=1:1000
                record!(solver, pos, rev)
            end
            println("block\t", n, "\t", block, "\t", timed.time*1e3, "\t", timed.bytes)
        end
    end
end
println(join((ARGS[1], VERSION, Threads.nthreads(), pathof(O)), '\t'))
foreach(point, (3,15))
