# CPU-only: compile every kernel of 32+ arguments in both forms (plain, packed) for sm_89 through CUDA.jl's own pipeline,
# run ptxas -v on the PTX, and compare registers, stack, throws, calls and the instruction stream.
# No device is opened. Argument types are the device types of the launch sites (checked against the GPU capture separately).
using Octopus
import CUDA
const O = Octopus; const CC = CUDA.CUDACore; const G = CC.GPUCompiler
struct FakeDev end
CC.capability(::FakeDev) = v"8.9"
const CFG = CC._compiler_config(FakeDev())
V(T) = CUDA.CuDeviceArray{T,1,1}; M(T) = CUDA.CuDeviceArray{T,2,1}
rep(X, n) = ntuple(_ -> X, n)
S(T) = SubArray{T,2,CUDA.CuDeviceArray{T,3,1},Tuple{UnitRange{Int},UnitRange{Int},Int},false}   # @view(phi[1:nx, 1:ny, k])
planes(T, n) = ntuple(i -> isodd(cld(i, 1)) && i % 3 == 1 ? S(T) : M(T), n)                    # phi, Ex, Ey, phi, Ex, Ey ...
function gtup(T, ev)
    Core.Typeof((evaluator=ev, ns=one(T), mpx=one(T), mpy=one(T), sigxL=one(T), sigyL=one(T), muxL=one(T), muyL=one(T), sigxR=one(T), sigyR=one(T),
        muxR=one(T), muyR=one(T), rxL=one(T), ryL=one(T), rxR=one(T), ryR=one(T), coupled=false, cmom=CMOM[], SL=one(T), SR=one(T)))
end
const CMOM = Ref{Any}(nothing)
cmom_of(T) = O.StrongTransverseMoments{T,true}(ntuple(_ -> one(T), 10)...)
function cases(T)
    I = Int32; v = V(T); m = M(T); ix = V(Int)
    ev = O._gaussian_field_tag(O._DEFAULT_GAUSSIAN_FIELD, T)
    # the coupled moments record of `_cuda_gpic_gtuple`
    CMOM[] = cmom_of(T)
    g = gtup(T, ev); e = Core.Typeof(ev)
    Dict(
      :pic_pair_long   => (O._cuda_pic_kick_pair_indexed_longitudinal_kernel!, (rep(v, 6)..., ix, rep(v, 6)..., ix, planes(T, 12)..., rep(T, 8)..., I, I, I, rep(T, 8)...)),
      :pic_pair        => (O._cuda_pic_kick_pair_indexed_kernel!, (rep(v, 5)..., ix, rep(v, 5)..., ix, planes(T, 12)..., rep(T, 8)..., I, I, I, rep(T, 8)...)),
      :pic_node        => (O._cuda_pic_kick_node_kernel!, (rep(v, 11)..., rep(m, 6)..., rep(T, 8)..., I, I, I, rep(T, 4)..., Bool)),
      :pic_quadratic   => (O._cuda_pic_kick_quadratic_kernel!, (rep(v, 11)..., planes(T, 9)..., rep(T, 4)..., I, I, I, rep(T, 4)..., Bool)),
      :gpic_pair_long  => (O._cuda_gpic_kick_pair_indexed_longitudinal_kernel!, (rep(v, 6)..., ix, rep(v, 6)..., ix, planes(T, 12)..., rep(T, 8)..., I, I, I, rep(T, 4)..., g, rep(T, 4)..., g)),
      :gpic_pair       => (O._cuda_gpic_kick_pair_indexed_kernel!, (rep(v, 5)..., ix, rep(v, 5)..., ix, planes(T, 12)..., rep(T, 8)..., I, I, I, rep(T, 4)..., g, rep(T, 4)..., g)),
      :gpic_long       => (O._cuda_gpic_kick_longitudinal_kernel!, (rep(v, 11)..., planes(T, 6)..., rep(T, 4)..., I, I, I, rep(T, 4)..., rep(T, 15)..., e)),
      :gpic            => (O._cuda_gpic_kick_kernel!, (rep(v, 9)..., planes(T, 6)..., rep(T, 4)..., I, I, I, rep(T, 4)..., rep(T, 9)..., e)),
    )
end
packtypes(ts) = Tuple((Tuple{ts[lo:min(lo + 15, end)]...} for lo in 1:16:length(ts)))
function build(f, tt)
    job = G.CompilerJob(CC.methodinstance(typeof(f), tt), CFG)
    asm, ndecl = CC.JuliaContext() do ctx
        a, meta = CC.invoke_frozen(G.compile, :asm, job)
        a, [CC.LLVM.name(x) for x in CC.LLVM.functions(meta.ir) if CC.LLVM.isdeclaration(x) && !startswith(CC.LLVM.name(x), "llvm.")]
    end
    p = tempname() * ".ptx"; o = p * ".cubin"; write(p, asm)
    io = IOBuffer()
    ok = success(pipeline(`$(CC.CUDA_Compiler.ptxas()) --verbose --generate-line-info --gpu-name sm_89 --output-file $o $p`; stdout=io, stderr=io))
    log = String(take!(io)); sz = ok ? filesize(o) : -1; rm(p; force=true); rm(o; force=true)
    return (; asm, log, ok, ndecl, sz)
end
function facts(r)
    L = filter(!isempty, strip.(split(r.log, '\n')))
    i = findfirst(l -> occursin(r"(Function properties for|Compiling entry function) *'?_Z", l), L)
    lg = i === nothing ? join(L, " | ") : join(L[i:min(i + 3, end)], " | ")
    lg = join([m.match for m in eachmatch(r"[uU]sed [^|]*|\d+ bytes stack frame[^|]*|\d+ bytes cumulative stack size", lg)], " | ")
    body = split(r.asm, '\n')
    ins = [first(split(strip(l))) for l in body if occursin(r"^\t[a-z]", l)]
    cnt = Dict{String,Int}(); for i in ins; cnt[i] = get(cnt, i, 0) + 1; end
    (; log=lg * (r.ok ? "" : " PTXAS FAILED"), ninstr=length(ins), calls=count(l -> occursin(r"^\s*call", l), body),
       depot=[strip(l) for l in body if occursin("__local_depot", l) && occursin(".local", l)], exc=count(l -> occursin("exception", l), body), decls=r.ndecl, cnt, sz=r.sz)
end

# mutant: the same wrapper without the call-site @inline
struct NoInline{F}; f::F; end
@generated function (kernel::NoInline)(packs::Vararg{Tuple,MM}) where {MM}
    args = [:(packs[$m][$i]) for m in 1:MM for i in 1:fieldcount(packs[m])]
    return :(kernel.f($(args...)); return nothing)
end
build_obj(k, tt) = build(k, tt)
norm(asm) = [replace(strip(l), r"%[a-z]+\d+" => "%r", r"\$L__BB\d+_\d+" => "L", r"param_\d+(\+\d+)?" => "param", r"\[[^\]]*param[^\]]*\]" => "[param]") for l in split(asm, '\n') if occursin(r"^\t[a-z]", l)]
println("# ", pathof(O), " bounds ", Base.JLOptions().check_bounds, " ", CFG)
const WHICH = isempty(ARGS) ? nothing : Symbol.(split(ARGS[1], ","))
for T in (Float32, Float64), (name, (f, ts)) in sort(collect(cases(T)); by=x -> string(x[1]))
    WHICH === nothing || name in WHICH || continue
    length(ts) >= 32 || error("short")
    try
        a = build(f, Tuple{ts...}); b = build(O._CUDAPackedKernel(f), Tuple{packtypes(ts)...}); c = build(NoInline(f), Tuple{packtypes(ts)...})
        fa, fb, fc = facts(a), facts(b), facts(c)
        na, nb = norm(a.asm), norm(b.asm)
        da = filter(x -> !startswith(x, "ld.param") && !startswith(x, "mov"), na); db = filter(x -> !startswith(x, "ld.param") && !startswith(x, "mov"), nb)
        ops = sort([k => (get(fa.cnt, k, 0), get(fb.cnt, k, 0)) for k in union(keys(fa.cnt), keys(fb.cnt)) if get(fa.cnt, k, 0) != get(fb.cnt, k, 0)])
        println("ptx\t", T, "\t", name, "\targs ", length(ts), "\n   plain    ", fa.log, " calls ", fa.calls, " exc ", fa.exc, " depot ", fa.depot, " ninstr ", fa.ninstr, " decl ", fa.decls,
                "\n   packed   ", fb.log, " calls ", fb.calls, " exc ", fb.exc, " depot ", fb.depot, " ninstr ", fb.ninstr, " decl ", fb.decls,
                "\n   noinline ", fc.log, " calls ", fc.calls, " exc ", fc.exc, " depot ", fc.depot, " ninstr ", fc.ninstr,
                "\n   body same without ld.param and mov: ", da == db, "; opcode counts that differ plain/packed ", ops)
    catch e
        println("FAILED\t", T, "\t", name, "\t", first(sprint(showerror, e), 1500))
    end
    flush(stdout)
end
