# julia --project=. -t4 rejoin.jl [scratch-output-directory]
# In a fresh process at Octopus 0ca058ed, load the prior Horner controls.
# Measure the first kick with z=0, alpha=0, IP widths and all six coordinates.
# Only the selection code is changed for the "eager" arm. No tracking edits.
const OLD = "docs/history/gaussian_2026_12_28_evidence"
include_string(Main,first(split(read(joinpath(OLD,"horner.jl"),String),"function main()")))

# Turn each short-circuit operation in the continued-fraction guard into
# the corresponding eager operation on Booleans. Check the exact operator count.
function one_predicate(ex, seen)
    !(ex isa Expr) && return ex
    args = map(a -> one_predicate(a, seen), ex.args)
    if ex.head in (:&&, :||)
        push!(seen, ex.head)
        return Expr(:call, ex.head === :&& ? :& : :|, args...)
    end
    return Expr(ex.head, args...)
end
let seen = Symbol[]
    pure = deepcopy(H_VARIANTS["tree"])
    function edit!(expr)
        expr isa Expr || return
        if expr.head == :if
            expr.args[1] = one_predicate(expr.args[1], seen)
        else
            foreach(edit!, expr.args)
        end
    end
    edit!(pure)
    @assert count(==(:&&),seen)==2 && count(==(:||),seen)==3
    H_VARIANTS["eager"] = pure
end

# Record device code near the two entries to each continued fraction in the
# real kick. Assert all four inlined sites (two arguments in two calls).
function describe(name, k, args)
    tt = Tuple{map(a -> Core.Typeof(CU.cudaconvert(a)), args)...}
    sass = sprint(io -> CU.code_sass(io,O.cuda_track_gaussian_strong_beam_kernel!,tt;kernel=true))
    if !isempty(ARGS)
        mkpath(ARGS[1])
        write(joinpath(ARGS[1],"rejoin_$name.sass"),sass)
    end
    lines = [strip(line) for line in split(sass,'\n') if !isempty(line) && !startswith(line,';')]
    entries = findall(line->occursin(r"DSETP.*?, 20000, PT",line),lines)
    starts = findall(line->occursin(r"DSETP.*?, 7, ",line),lines)
    @assert length(entries) == length(starts) == 4
    @assert parse(Int,match(r"SHI_REGISTERS=(\d+)",sass).captures[1]) == CU.registers(k)
    println("# SASS ",name," regs=",CU.registers(k)," occupancy=",CU.occupancy(k.fun,256),
            " sha256=",bytes2hex(sha256(sass))," sites=",length(entries))
    for (j,(s,e)) in enumerate(zip(starts,entries))
        println("# site ",j," guard and fraction entry")
        # Include all control flow before the series/rational side and the
        # shared target before x+y > 20,000 (the remote-tail shortcut).
        for line in vcat(lines[s-7:s+16],lines[e-6:e])
            println("# ",line)
        end
    end
end
function compile_variant(input,name)
    r,_,elem,_ = input
    k,args,ws = O._cuda_strong_beam_kernel(r,elem,1)
    O._refresh_gaussian_slice_buffers!(ws,elem)
    describe(name,k,args)
    return k
end

function run_once(k,f)
    r,initial,elem,p = f
    _,args,ws = O._cuda_strong_beam_kernel(r,elem,1)
    O._refresh_gaussian_slice_buffers!(ws,elem)
    blocks = O._cuda_coverage_blocks(N,256)
    times = Float64[]
    for i in 1:9
        foreach(copyto!,coordinate_arrays(r),initial)
        CU.synchronize()
        dt = CU.@elapsed k(args...;threads=256,blocks=blocks)
        i>2 && push!(times,1e9*dt/N)
    end
    sig = bytes2hex(sha256(reinterpret(UInt8,vcat([Array(v)[p] for v in coordinate_arrays(r)]...))))
    return sig,times
end
function prepare(eta,synthetic)
    b = 1e-4
    a = b*sqrt((1+eta)/(1-eta))
    d = sqrt(2*(a*a-b*b))
    r = beam(N,b,b)
    fill!(r.z,0.)
    if synthetic
        # Both points trigger the fraction for both arguments. One does so
        # via y>7, the other via x>6. Both execute nine iterations each.
        for i in 1:N
            u,v = iseven(i) ? (10.,8.) : (14.,5.7)
            r.x[i],r.y[i] = d*u,d*v
        end
    end
    cls(x,y) = region(x,y)==2 ? (abs(y)>7 ? 2 : 3) : region(x,y)
    steps(x,y) = floor(Int,3.9+11.398/(0.08254*abs(x)+0.1421*abs(y)+0.2023))
    answers = map(r.x,r.y) do x,y
        u,v = x/d,y/d
        h,j = b/a*x/d,a/b*y/d
        g,t = cls(u,v),cls(h,j)
        synthetic && @assert g==t && g>=2 && steps(u,v)==steps(h,j)==9
        (g,t)
    end
    doublecf = findall(t->min(t...)>=2,answers)
    println("# eta=",eta," synthetic=",synthetic," both fractions=",length(doublecf))
    inputs = Dict()
    for oncf in (synthetic ? (true,) : (true,false))
        sel = oncf ? [doublecf[mod1(i,length(doublecf))] for i in 1:N] : collect(1:N)
        routes = answers[sel]
        coarse = [(min(t[1],2),min(t[2],2)) for t in routes]
        for order in (oncf ? ("mixed","fine") : ("mixed","coarse","fine"))
            p = order=="mixed" ? collect(1:N) : sortperm(order=="fine" ? routes : coarse)
            dev = Phase6DRep(map(z->CU.CuArray(z[sel[p]]),coordinate_arrays(r))...)
            key = (eta,synthetic,oncf,order)
            inputs[key] = (dev,map(copy,coordinate_arrays(dev)),compile_runtime(nearround(eta)),invperm(p))
            coarse_mixed = count(i->!allequal(@view coarse[p[i:i+31]]),1:32:N)
            # Count warps containing both CF entry routes, per argument.
            dual = ntuple(j->count(1:32:N) do i
                mask = 0
                for n in i:i+31
                    mask |= 1 << routes[p[n]][j]
                end
                mask & 12 == 12
            end,2)
            println("# ",key," mixed coarse=",coarse_mixed," both CF entrances=",dual," of ",N÷32)
        end
    end
    return inputs
end
function study()
    println("# Julia ",VERSION," CUDA ",CU.runtime_version()," GPU ",CU.name(CU.device()),
            " pid=",getpid()," N=",N," blocks=",O._cuda_coverage_blocks(N,256)," threads=256")
    inputs = merge(prepare(.001,true),prepare(.001,false),prepare(.01,false))
    modes = ["tree","q","tu","uq","eager"]
    kernels = Dict()
    for mode in modes
        install_variant(mode)
        kernels[mode] = Base.invokelatest(compile_variant,first(values(inputs)),mode)
    end
    # Each compiled handle names the old world it came from. The arguments
    # contain only the beam and map data. Use the same arrays for all arms.
    digests = Dict()
    for i in 1:5, mode in circshift(modes,1-i)
        for key in sort(collect(keys(inputs)))
            digest,times = Base.invokelatest(run_once,kernels[mode],inputs[key])
            @assert get!(digests,key[1:3],digest) == digest
            println(join((i,mode,key...,median(times),join(times,","),digest),'\t'))
        end
        flush(stdout)
    end
    println("# PASS same six-coordinate digests across permutations, modes and rounds")
end
study()
