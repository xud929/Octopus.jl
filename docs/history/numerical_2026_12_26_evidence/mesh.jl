# Run from the unchanged source with --threads=4, backend=cpu threads=4 out=<fresh>.
# Reuse the archival fixture and receipt assertions. This process alone adds
# a more specific recorder under the same reentrant lock as the real update.
driver = abspath("validation/api_migration_preservation.jl")
include_string(Main, first(split(read(driver,String), "\nfunction main()")),driver)
const O = Octopus
const trace = [NTuple{6,Float64}[] for _ in 1:2]
function O._pic_record_mesh_cell!(solver::Union{PICPoissonSolver,GaussianPICPoissonSolver},
                                  d::Integer, requested, used, cached::Bool)
    rec = O._ACTIVE_PIC_MESH_CELL_SINK[]
    rec === nothing && return nothing
    lock(rec.lock) do
        invoke(O._pic_record_mesh_cell!,Tuple{Any,Integer,Any,Any,Bool},solver,d,requested,used,cached)
        nx,ny = solver.grid
        rx,ry = Float64(requested.width)/(nx-1),Float64(requested.height)/(ny-1)
        ex,ey = Float64(used.width)/(nx-1),Float64(used.height)/(ny-1)
        push!(trace[d],(rx,ry,ex,ey,ex/rx,ey/ry))
    end
    nothing
end
function trials(T,case)
    cols = (:requested_cell_x,:requested_cell_y,:effective_cell_x,:effective_cell_y,:ratio_x_mean,:ratio_y_mean)
    baseline = nothing
    for j in 1:8
        foreach(empty!,trace)
        task,bs = fixture(T,case,true,"$(case)_$(T)_$j")
        initial = map(b->digest_arrays(host_arrays(b)),bs)
        receipts = observed_run(task,bs;turns=3)
        final = map(b->digest_arrays(host_arrays(b)),bs)
        out = read(TaskOutput(task.artifact.path),:all)
        rows = out.pic_mesh_cells
        @assert rows.source_beam == [1,2] && rows.solves == length.(trace)
        canonical = sort.(trace)
        invariant = (initial,final,canonical,rows.cached_solves,rows.ratio_x_min,rows.ratio_x_max,rows.ratio_y_min,rows.ratio_y_max)
        j==1 && (baseline=invariant)
        @assert isequal(invariant,baseline)
        for d in 1:2
            @assert rows.solves[d] > 0
            fold(v,i) = foldl((s,t)->s+t[i],v;init=0.0)/length(v)
            for (i,c) in pairs(cols)
                actual = getproperty(rows,c)[d]
                @assert fold(trace[d],i) === actual
                println(join((case,T,j,d,c,length(trace[d]),actual,fold(canonical[d],i),fold(reverse(canonical[d]),i),
                              final[d]),'\t'))
            end
        end
        flush(stdout)
    end
end
@assert !GPU && !MPI_MODE && Threads.nthreads()==REQUESTED_THREADS==4
allow_lost_particles() do
    for T in (Float32,Float64), S in (PICPoissonSolver,GaussianPICPoissonSolver), suffix in ("","_explicit")
        trials(T,string(nameof(S),suffix))
    end
end
