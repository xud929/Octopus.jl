# With MPI.jl and Octopus loaded in package mode. Two external profiles.
# Compare a separate task with explicit scales at each turn on these
# same shards. Keep the global number of slots, including one dead slot.
using Octopus,MPI,SHA
MPI.Initialized() || MPI.Init(threadlevel=:funneled)
@assert Base.get_extension(Octopus,:OctopusMPIExt)!==nothing
rank,ranks = MPI.Comm_rank(MPI.COMM_WORLD),MPI.Comm_size(MPI.COMM_WORLD)
@assert ranks == 2
set_global_rng!(seed=3311,method=:philox)
function variants()
    out = Tuple{Any,NamedTuple}[]
    for S in Octopus._solver_contract_types()
        if S === SpectralPoissonSolver
            for method in (:grid,:grid_free), longitudinal_kick in (true,false)
                push!(out,(S,(;method,longitudinal_kick)))
            end
        elseif S === PICPoissonSolver
            for interaction_grid in (:slice_pair,:source_slice,:node)
                push!(out,(S,(;interaction_grid,green_cache=false)))
            end
        elseif S === GaussianPICPoissonSolver
            for green_cache in (false,true)
                push!(out,(S,(;green_cache,)))
            end
        else
            push!(out,(S,(;)))
        end
    end
    @assert Set(first.(out)) == Set(Octopus._solver_contract_types())
    out
end
function point(f,T,S,opts)
    policy = MultiProcessExecutionPolicy(ranks=ranks,threads=2,turn_value_buffer=7)
    energies = ([2.5e9,2.6e9,2.7e9],[3.5e9,3.4e9,3.3e9])
    refs = ntuple(i -> ReferenceParticle(i==1 ? :proton : :electron;
                      E0=Octopus._knob_define!(gensym(:p),TurnProgram(energies[i]))),2)
    beams = ntuple(i -> Beam(256+i,policy,T;reference=refs[i],npart=i*1.e9,
         emit=(1.e-8,2.e-8,1.e-6),rng_id=65180+i),2)
    rank==0 && (beams[1].rep.py[1] = NaN)
    control = deepcopy(beams)
    grid = haskey(solver_option_schema(S),:grid) ? (;grid=(16,16)) : (;)
    kwargs = (;grid...,opts...,slicing=LongitudinalSlicing(nslices=3,method=:normal_quantile))
    marker(s) = StrongStrongCollision(:ip;poisson_solver=s)
    ip = marker(S{T}(;kwargs...))
    task = StrongStrongTask((ip,),(ip,);reference_programs=refs,policy,loss_report=false)
    audit = with_execution_audit(()->execute!(task,beams...;turns=2))
    rows(c) = [r.values for r in execution_receipts(audit) if r.consumer === c]
    comm = only(rows(:multi_process_communicator))
    @assert comm.rank==rank && comm.nranks==ranks
    hits = rows(:strong_strong_collision)
    @assert length(hits)==2
    schedules = rows(solver_option_schema(S).batch_mode.consumer)
    @assert length(schedules)==2
    cfg = rows(:solver_runtime)
    @assert length(cfg)==2 && all(r -> all(k -> r.configuration[k]==opts[k],keys(opts)),cfg)
    previous = nothing
    uncached = get(opts,:green_cache,false) ? deepcopy(control) : nothing
    for n in 1:2
        k(i) = -T(refs[i].r0)*T(beams[3-i].npart)*T(refs[i].mc2)/T(energies[i][n])
        @assert (hits[n].kbb1,hits[n].kbb2) === (k(1),k(2))
        other = marker(S{T}(;kwargs...,kbb1=k(1),kbb2=k(2)))
        fresh = StrongStrongTask((other,),(other,);policy,loss_report=false)
        # The Green table can hold an earlier wider mesh. Preserve only
        # runtime scratch in this arm, and price the reset separately.
        if uncached !== nothing
            previous === nothing || merge!(fresh.runtime_cache,previous)
            execute!(StrongStrongTask((other,),(other,);policy,loss_report=false),uncached...;start_turn=n-1)
        end
        execute!(fresh,control...;start_turn=n-1)
        previous=fresh.runtime_cache
        for i in 1:2
            after = ReferenceParticle(i==1 ? :proton : :electron;E0=energies[i][n+1])
            Octopus._ramp_rescale!(control[i].rep,control[i].reference.p0c/after.p0c)
            Octopus._transition_reference!(control[i],after)
            if uncached !== nothing
                Octopus._ramp_rescale!(uncached[i].rep,uncached[i].reference.p0c/after.p0c)
                Octopus._transition_reference!(uncached[i],after)
            end
        end
    end
    delta(a,b) = maximum(abs(x-y) for i in 1:2 for (col,ref) in zip(coordinate_arrays(a[i]),coordinate_arrays(b[i]))
                          for (x,y) in zip(col,ref) if isfinite(x) && isfinite(y))
    reset = uncached === nothing ? missing : delta(beams,uncached)
    @assert all(i -> isequal(coordinate_arrays(beams[i]),coordinate_arrays(control[i])) &&
        beams[i].reference == control[i].reference,1:2)
    coords = vcat((v for b in beams for v in coordinate_arrays(b))...)
    @assert count(!isfinite,coords)==(rank==0 ? 1 : 0)
    println(f,join((rank,ranks,T,S,opts,schedules[1].batch_mode,get(schedules[1],:exchange,:none),
                    delta(beams,control),reset,bytes2hex(sha256(reinterpret(UInt8,coords)))),'\t'))
    flush(f)
end
open(joinpath(ENV["OUTPUT"],"solver$rank.tsv"),"w") do f
    println(f,"rank\tranks\ttype\tsolver\toptions\tbatch\texchange\tmax_abs\treset_max_abs\tsha256")
    allow_lost_particles() do
        for T in (Float32,Float64), (S,opts) in variants()
            try
                point(f,T,S,opts)
            catch err
                open(joinpath(ENV["OUTPUT"],"rank$rank.txt"),"w") do file
                    println(file,(T,S,opts))
                    showerror(file,err,catch_backtrace())
                end
                rethrow()
            end
        end
    end
end
MPI.Barrier(MPI.COMM_WORLD)
