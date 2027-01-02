# Mutants of the packed launch on its testset: the threshold moved, the packs never formed. Run from the tree under test.
using Octopus, Test; import CUDA
let c = read("test/suite/common.jl", String), a = first(findfirst("function least_allocated(", c))
    include_string(Main, c[a:last(findnext("\nend\n", c, a))])
end
const P = Octopus
txt = read("test/suite/cuda.jl", String)
block = txt[first(findfirst("@testset \"A launch with 32 or more", txt)):first(findfirst("@testset \"CUDA PIC routes give", txt))-1]
s = read(joinpath(pkgdir(P), "src", "tasks", "strongstrong", "pic_cuda.jl"), String)
a = first(findfirst("        @inline function _cuda_launch_capped!(", s)); launch = s[a:last(findnext("\n        end\n", s, a))]
at = "N >= 32 && return"
@assert length(findall(at, launch)) == 1
for n in (32, 33, 40, 46, 1000)
    Core.eval(P, Meta.parse(replace(launch, at => "N >= $n && return")))
    try Base.invokelatest(include_string, Main, block); println("mutant\tthreshold ", n, "\tpassed") catch e
        println("mutant\tthreshold ", n, "\tRED\t", first(split(sprint(showerror, e), "\n")))
    end
    flush(stdout)
end
