# Isolate deposit, transform and observer on the API preservation fixtures.
# Use the unchanged source, four Julia threads, backend=cuda out=<fresh>.
driver = abspath("validation/api_migration_preservation.jl")
include_string(Main, first(split(read(driver,String), "\nfunction main()")), driver)
const O = Octopus
const observations = Dict{Tuple{String,Int},Any}()
function O.observe!(o::MomentObserver, ctx::TrackingContext, rep::Phase6DRep{<:CUDA.CuArray})
    invoke(O.observe!,Tuple{MomentObserver,TrackingContext,Any},o,ctx,rep)
    key = (String(o.name),Int(ctx.turn))
    @assert !haskey(observations,key)
    observations[key] = map(Array,coordinate_arrays(rep))
    nothing
end

# Capture the first indexed and gathered solve before its source is kicked.
const solves = Dict{Symbol,Any}()
function O._cuda_spectral_potential_solve_idx!(w::O._SpectralCudaWS, phi, ex, ey,
        x::CUDA.CuArray, px, y, py, idx, drift, lx, ly)
    get!(solves,:indexed) do
        (map(Array,(x,px,y,py,idx)),drift,lx,ly,eltype(w.rho),w.Nx,w.Ny)
    end
    invoke(O._cuda_spectral_potential_solve_idx!,Tuple{O._SpectralCudaWS,Vararg{Any,11}},
           w,phi,ex,ey,x,px,y,py,idx,drift,lx,ly)
end
function O._cuda_spectral_potential_solve!(w::O._SpectralCudaWS, phi, ex, ey,
        x::AbstractVector, px, y, py, drift, lx, ly)
    get!(solves,:gathered) do
        (map(Array,(x,px,y,py)),drift,lx,ly,eltype(w.rho),w.Nx,w.Ny)
    end
    invoke(O._cuda_spectral_potential_solve!,Tuple{O._SpectralCudaWS,Vararg{Any,10}},
           w,phi,ex,ey,x,px,y,py,drift,lx,ly)
end
function isolate(route, sample)
    a,drift,lx,ly,T,nx,ny = sample
    source = map(CUDA.CuArray,a)
    ws = O._SpectralCudaWS(T,nx,ny)
    grids = ntuple(_ -> similar(ws.rho),3)
    ns = length(last(a))
    f = route == :indexed ? O._cuda_spectral_potential_solve_idx! : O._cuda_spectral_potential_solve!
    function step()
        f(ws,grids...,source...,drift,lx,ly)
        return Array(ws.rho),map(Array,grids)
    end
    rho, fields = step()
    rr = Set{String}()
    ff = Set{String}()
    maxrho = maxfield = 0.0
    for j in 1:32
        r, s = step()
        push!(rr,digest_arrays((r,)))
        push!(ff,digest_arrays(s))
        maxrho = max(maxrho,maximum(abs,r .- rho))
        maxfield = max(maxfield,maximum(maximum(abs,x.-y) for (x,y) in zip(fields,s)))
        # Replace only the atomic deposit. Always use the same original grid.
        copyto!(ws.rho,rho)
        O._cuda_spectral_solve_from_rho!(ws,grids...,2lx,2ly,ns)
        @assert isequal(fields,map(Array,grids))
    end
    @assert isequal(a,map(Array,source))
    println(join(("deposit",T,route,nx,ny,ns,drift,lx,ly,length(rr),length(ff),maxrho,maxfield,32),'\t'))
    flush(stdout)
end
function exercise(T,case)
    empty!(solves)
    first_inputs = nothing
    for repno in 1:4
        empty!(observations)
        task, bs = fixture(T,case,true,"$(case)_$(T)_$repno")
        initial = map(b->digest_arrays(host_arrays(b)),bs)
        repno==1 && (first_inputs=initial)
        @assert initial == first_inputs
        receipts = observed_run(task,bs; turns=3)
        outputs = read(TaskOutput(task.artifact.path),:all)
        @assert length(observations)==6
        for ((name,t),a) in sort!(collect(observations);by=first)
            b = parse(Int,last(name,1))
            t==2 && @assert isequal(a,host_arrays(bs[b]))
            rep = Phase6DRep(map(CUDA.CuArray,a)...)
            o = MomentObserver(name="fixed",orders=1:2)
            row() = O._moment_observer_row(TrackingContext(; turn=t),rep,o.moments,o)
            ref = row()
            @assert all(_->isequal(ref,row()),1:8)
            data = outputs.moments[name]
            @assert length(ref)==28
            for (c,v) in zip(o.column_names,ref)
                @assert getproperty(data,Symbol(c))[t+1] === v
            end
            key = "$(case)_$(T)_$(repno)_$(name)_$t"
            h = store_arrays(joinpath(OUT,key*".bin"),a)
            println(join(("observer",case,T,repno,name,t,h,digest_arrays((ref,)),initial[b],8),'\t'))
        end
        flush(stdout)
    end
    for route in (:indexed,:gathered)
        isolate(route,solves[route])
    end
end
@assert GPU && Threads.nthreads()==4
allow_lost_particles() do
    for T in (Float32,Float64), case in ("SpectralPoissonSolver","SpectralPoissonSolver_explicit")
        exercise(T,case)
    end
end
