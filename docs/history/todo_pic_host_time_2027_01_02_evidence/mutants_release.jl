# Mutants of the release on the handle half of the routes testset, PIC and hybrid. Run from the tree under test. The
# block keeps two routes of its list and drops the check of the device form, which these mutants do not touch.
using Octopus, Test, LinearAlgebra, Statistics, Random; import CUDA
const P = Octopus
txt = read("test/suite/cuda.jl", String)
block = txt[first(findfirst("@testset \"CUDA PIC routes give", txt)):first(findfirst("@testset \"Slicing a CUDA beam frees", txt))-1]
a = first(findfirst("        # Each kernel launched in tuples", block)); b = first(findfirst("    else\n        @test_skip \"CUDA device required for the FFT handle count", block))
block = block[1:a-1] * block[b:end]
at = "            execute!(task(solver), mkb(), mkb(); turns=1)          # compiles"
@assert length(findall(at, block)) == 1
block = replace(block, at => "            name in (\"indexed wavefront\", \"hybrid\") || continue\n" * at)
src = Dict(f => read(joinpath(pkgdir(P), "src", "tasks", "strongstrong", f), String) for f in ("pic_cuda.jl", "gaussian_pic_cuda.jl"))
function body(f, head)
    a = first(findfirst("        function " * head, src[f])); return src[f][a:last(findnext("\n        end\n", src[f], a))]
end
const PIC, HYBRID = ("pic_cuda.jl", "_cuda_pic_collide!("), ("gaussian_pic_cuda.jl", "_cuda_gpic_collide!(")
const RELEASE, TRANSFORMS = ("pic_cuda.jl", "_cuda_pic_release_plans!("), ("pic_cuda.jl", "_cuda_pic_forward_fft!(")
function put(x, edits...)
    t = body(x...)
    for (a, b) in edits; @assert length(findall(a, t)) == 1; t = replace(t, a => b); end
    Core.eval(P, Meta.parse(t))
end
function run(tag)
    t0 = time()
    try Base.invokelatest(include_string, Main, block); println("mutant\t", tag, "\tpassed\t", round(time() - t0)) catch e
        println("mutant\t", tag, "\tRED\t", first(split(sprint(showerror, e), "\n")), "\t", round(time() - t0))
    end
    flush(stdout)
end
const FINALLY = "            finally\n                _cuda_pic_release_plans!(workspace)\n"
CALL(f) = "return $(f)_on_route!("
run("none")
put(PIC, FINALLY => "            finally\n"); run("no release, PIC"); put(PIC)
put(HYBRID, FINALLY => "            finally\n"); run("no release, hybrid"); put(HYBRID)
put(PIC, "return _cuda_pic_collide_on_route!(solver, beam1, beam2, workspace, ctx)" => "r = _cuda_pic_collide_on_route!(solver, beam1, beam2, workspace, ctx); _cuda_pic_release_plans!(workspace); return r",
    FINALLY => "            finally\n"); run("release on the normal path only, PIC"); put(PIC)
put(HYBRID, "return _cuda_gpic_collide_on_route!(gsolver, beam1, beam2, workspace, ctx)" => "r = _cuda_gpic_collide_on_route!(gsolver, beam1, beam2, workspace, ctx); _cuda_pic_release_plans!(workspace); return r",
    FINALLY => "            finally\n"); run("release on the normal path only, hybrid"); put(HYBRID)
put(RELEASE, "finalize(pop!(plans).second)" => "pop!(plans)"); run("plans dropped and not finalized"); put(RELEASE)
put(TRANSFORMS, "_cuda_pic_plan!(plan_fft!, plans, spectral) * spectral" => "plan_fft!(spectral, (1, 2)) * spectral"); run("a plan per forward transform"); put(TRANSFORMS)
