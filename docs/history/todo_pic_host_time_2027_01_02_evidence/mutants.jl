# U6: the two new testsets of the tree in the current directory, evaluated unmutated and under each mutant, in one process.
# ARGS: comma list of steps: none, norelease_pic, norelease_gpic, normalonly, noinline, t33, t40, t46
# A job queued from the candidate 1 tree runs on the candidate 2 tree instead (same process, so its limit and the lock still hold).
if basename(pwd()) == "u6"
    ENV["U6_NOLOOP"] = "1"; cd(joinpath(@__DIR__, "c2"))
    a = [joinpath(Sys.BINDIR, "julia"), "--project=.", "--threads=4", "--startup-file=no", joinpath(@__DIR__, "mutants.jl"), "none,norelease_fn,oldtest,norelease_pic,norelease_gpic,normalonly,t40,t46"]
    ccall(:execv, Cint, (Cstring, Ptr{Cstring}), a[1], a); error("exec failed")
end
using Octopus, Test, Logging, Random, LinearAlgebra, Statistics
const O = Octopus; const T0 = time(); const ROOT = pkgdir(O)
const PIC = read(joinpath(ROOT, "src", "tasks", "strongstrong", "pic_cuda.jl"), String)
const SUITE = read(joinpath(ROOT, "test", "suite", "cuda.jl"), String)
const ONLY = get(ENV, "U6_ROUTES", "")
function block(title)
    a = first(findfirst("@testset \"" * title, SUITE)); t = SUITE[a:last(findnext("\nend\n", SUITE, a))]
    if get(ENV, "U6_NOLOOP", "") != "" && occursin("# Each kernel launched in tuples", t)   # the handle half only
        i = first(findfirst("        # Each kernel launched in tuples", t)); j = first(findnext("\n    else\n", t, i)); t = t[1:i-1] * t[j+1:end]
    end
    if get(ENV, "U6_KERNELS", "") != ""
        t = replace(t, "for kernel in sort!(collect(long); by=string)" => "for kernel in filter(k -> occursin(Regex(" * repr(ENV["U6_KERNELS"]) * "), string(k)), sort!(collect(long); by=string))"; count=1)
    end
    ONLY == "" && return t
    at = occursin("fresh, beams = task(solver)", t) ? "            execute!(task(solver), mkb(), mkb(); turns=1)" : "            set_global_rng!(seed=123, method=:philox)\n            ip ="
    return replace(t, at => "            name in split(" * repr(ONLY) * ", \";\") || continue\n" * at; count=1)
end
fn(head, indent=8, txt=PIC) = (a = first(findfirst(" "^indent * head, txt)); txt[a:last(findnext("\n" * " "^indent * "end\n", txt, a))])
put(s) = Core.eval(O, Meta.parse(s))
const HANDLES = occursin("CUDA PIC routes give their", SUITE) ? "CUDA PIC routes give their FFT handles back" : "A CUDA PIC collision gives its FFT handles back"
const PACK = "A launch with 32 or more arguments packs them in order"
const COMMON = read(joinpath(ROOT, "test", "suite", "common.jl"), String)
let a = first(findfirst("\nfunction least_allocated(", COMMON)) + 1; include_string(Main, COMMON[a:last(findnext("\nend\n", COMMON, a))]); end
const GPIC = read(joinpath(ROOT, "src", "tasks", "strongstrong", "gaussian_pic_cuda.jl"), String)
const C2 = occursin("_cuda_pic_collide_on_route!", PIC)
outer_pic = C2 ? fn("function _cuda_pic_collide!(") : ""; outer_gpic = C2 ? fn("function _cuda_gpic_collide!(", 8, GPIC) : ""; rel = fn("function _cuda_pic_release_plans!(")
nofinally(t) = (@assert occursin("finally", t); replace(t, r"\n\s*finally\n\s*_cuda_pic_release_plans!\(workspace\)\n\s*end\n" => "\n            finally\n            end\n"))
normal(t) = (u = replace(t, r"try\n\s*return (.*)\n\s*finally\n\s*(_cuda_pic_release_plans!\(workspace\))\n\s*end\n" => s"r = \1\n \2\n return r\n"); @assert !occursin("finally", u); u)
cap = fn("@inline function _cuda_launch_capped!(")
struct Quiet <: Test.AbstractTestSet; d::String; n::Ref{Int}; fails::Vector{String}; end
function evaluate(step, title)
    t = time(); log = tempname()
    r = open(log, "w") do io
        redirect_stdio(stdout=io, stderr=io) do
            try include_string(Main, block(title), title); "passed" catch e; (e = e isa LoadError ? e.error : e; e isa Test.TestSetException) ? "RED pass $(e.pass) fail $(e.fail) error $(e.error)" : "ERROR " * first(sprint(showerror, e), 300) end
        end
    end
    println("step\t", step, "\t", first(title, 45), "\t", r, "\tseconds ", round(time() - t; digits=1))
    ctx = [strip(l) for l in eachline(log) if occursin(r"^\s*(Context:|route =|taken =|count =|stopped =|again =|kernel =|plain =|tuples =|arguments =|long =|short =|Evaluated:)", l)]
    r == "passed" || foreach(l -> println("    ", first(l, 220)), ctx[1:min(end, 90)])
    flush(stdout)
end
const PATCH1 = read("/var/tmp/octopus-claude-20270102/candidates2/pic_host_time.patch", String)
const OLDTEST = let a = first(findfirst("+@testset \"A CUDA PIC collision gives its FFT handles back\"", PATCH1)), t = PATCH1[a:end]
    L = split(t, '\n'); e = findfirst(==("+end"), L); join((l[2:end] for l in L[1:e]), "\n") * "\n" end
println("# ", pathof(O), " bounds ", Base.JLOptions().check_bounds)
for s in split(ARGS[1], ",")
    if s == "oldtest"
        put("_cuda_pic_release_plans!(workspace::_CUDAPICWorkspace) = nothing")
        at = "            set_global_rng!(seed=123, method=:philox)\n            ip ="; @assert occursin(at, OLDTEST)
        r = try include_string(Main, replace(OLDTEST, at => "            name in (\"indexed wavefront\", \"hybrid\") || continue\n" * at; count=1), "candidate 1 testset"); "passed" catch e; "RED " * first(sprint(showerror, e), 200) end
        println("step\tcandidate 1's handle testset with no release anywhere\t", r); flush(stdout); put(rel); continue
    end
    if s == "norelease_pic"; put(nofinally(outer_pic))
    elseif s == "norelease_fn"; put("_cuda_pic_release_plans!(workspace::_CUDAPICWorkspace) = nothing")
    elseif s == "norelease_gpic"; put(nofinally(outer_gpic))
    elseif s == "normalonly"; put(normal(outer_pic)); put(normal(outer_gpic))
    elseif s == "noinline"; put("@generated function (kernel::_CUDAPackedKernel)(packs::Vararg{Tuple,M}) where {M}\n args = [:(packs[\$m][\$i]) for m in 1:M for i in 1:fieldcount(packs[m])]\n return :(kernel.f(\$(args...)); return nothing)\nend")
    elseif startswith(s, "t"); put(replace(cap, "N >= 32 && return" => "N >= $(s[2:end]) && return"))
    end
    s in ("none", "noinline") || startswith(s, "t") ? evaluate(s, PACK) : nothing
    startswith(s, "t") || evaluate(s, HANDLES)
    startswith(s, "nor") && (C2 && (put(outer_pic); put(outer_gpic)); put(rel)); startswith(s, "t") && put(cap)
end
println("# seconds ", round(time() - T0; digits=1))
