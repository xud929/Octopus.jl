# A single fresh, sequential process. Specialize just the three host
# routines issuing the four 6D deposits. Keep the caller, geometry, buffer
# clears, disabled-luminosity logic and original kernels from this tree.
const mode = Ref(:atomic)
const active_type = Ref{DataType}(Float64)
const active_grid = Ref((31,47))
const counts = zeros(Int,4,3) # indexed and gathered for fields, then luminosity
const spaces = Dict{Tuple{DataType,Int,Int,Int},Any}()
const arms = (:atomic,:field,:fixed,:sorted)
function select!(which,T,grid)
    @assert which in arms
    mode[] = which
    active_type[] = T
    active_grid[] = grid
    fill!(counts,0)
end

function dispatch!(::Val{slot},rho,x,px,y,py,args...) where slot
    idx = isodd(slot) ? args[1] : nothing
    tail = isodd(slot) ? Base.tail(args) : args
    d,lx,ly,hx,hy,nx,ny,dropped = tail
    geo = (d,lx,ly,hx,hy,nx,ny)
    T = eltype(rho)
    @assert T==active_type[]==eltype(x) && (nx,ny)==size(rho)
    slot<=2 && @assert size(rho)==active_grid[]
    n = length(isnothing(idx) ? x : idx)
    which = mode[]
    if which==:atomic || (which==:field && slot>2)
        counts[slot,1]+=1
        if isodd(slot)
            CUDA.@cuda threads=NT blocks=cld(n,NT) O._cuda_spectral_deposit_idx_kernel!(
                rho,x,px,y,py,idx,geo...,dropped)
        else
            CUDA.@cuda threads=NT blocks=cld(n,NT) O._cuda_spectral_deposit_drift_kernel!(
                rho,x,px,y,py,geo...,dropped)
        end
    elseif which==:sorted
        counts[slot,3]+=1
        buf = get!(spaces,(T,nx,ny,n)) do
            scratch(T,n,nx,ny)
        end
        sorted!((;rho,dropped,Nx=nx),buf,x,px,y,py,idx,geo)
    else
        counts[slot,2]+=1
        key = (T,nx,ny,0)
        buf = get(spaces,key,nothing)
        if isnothing(buf) || length(buf.loss)*32<n
            buf = spaces[key] = Bins(n,nx,ny)
        end
        fixed!(rho,dropped,buf,x,px,y,py,idx,geo)
    end
    nothing
end

# Derive launch arguments from the very functions to be exercised. Fail
# closed if their count, buffer identities or 256-thread shapes change.
function instrument()
    path = joinpath(pkgdir(O),"src/tasks/strongstrong/spectral_cuda.jl")
    text = read(path,String)
    row("source",bytes2hex(sha256(text)),bytes2hex(sha256(read(history_path))))
    seen = Int[]
    for (name,extra) in (("_cuda_spectral_potential_solve_idx!", "x, px"=>"x::CUDA.CuArray, px"),
                         ("_cuda_spectral_potential_solve!", "sx, spx"=>"sx::AbstractVector, spx"),
                         ("_cuda_spectral_luminosity_idx_snap!", "rep1, idx1"=>"rep1, idx1::AbstractVector"))
        start = first(only(findall("function "*name*"(",text)))
        finish = first(findnext("\n        end",text,start))
        body = text[start:finish+11]
        @assert count("threads = 256",body)==1 && NT==256
        body = replace(body,extra;count=1)
        if !occursin("luminosity",name)
            # Narrow the captured-solve overload from the previous probe.
            body = replace(body,"Phig, Exg"=>"Phig::CUDA.CuMatrix, Exg";count=1)
        end
        launch = r"CUDA\.@cuda threads=threads blocks=cld\([^\n]+ _cuda_spectral_deposit_(idx|drift)_kernel!\(\n +ws\.(rho|qlum1|qlum2),[^\n]+\)"
        function hook(call)
            m = match(launch,call)
            route,grid = m.captures
            slot = (grid=="rho" ? 0 : 2)+(route=="idx" ? 1 : 2)
            @assert grid==("rho","rho","qlum1","qlum2")[slot]
            push!(seen,slot)
            return "Main.dispatch!(Val($slot), "*last(split(call,"_kernel!("))
        end
        body = replace(body,launch=>hook)
        @assert !occursin("CUDA.@cuda",body)
        Base.include_string(O,body,path)
    end
    @assert seen==1:4
end
instrument()

function check_calls(pairs)
    expected = zeros(Int,size(counts))
    for slot in axes(counts,1)
        col = mode[]==:atomic || (mode[]==:field && slot>2) ? 1 : mode[]==:sorted ? 3 : 2
        expected[slot,col] = pairs*(slot<=2 ? 2 : 1)
    end
    @assert expected==counts
end
