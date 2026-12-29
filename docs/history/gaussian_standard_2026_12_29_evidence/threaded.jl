# Fresh process per precision. Warm-up, then a real threaded strong-beam
# turn outside _with_exact_reference. Compare one and four workers.
using Octopus
const O=Octopus
function check(p)
    setprecision(BigFloat,p) do
        g=compile_runtime(GaussianStrongBeamSpec{BigFloat}(; kbb=1.e-9,
            ns=1, sigma=(1.2e-3,1.e-3),beta=(1.,1.)))
        function run(n)
            rep=Phase6DRep((fill(BigFloat(x),128) for x in (1.e-4,2.e-6,-.00012,0.,.001,0.))...)
            result=with_execution_audit(()->track!(rep,(g,),1;policy=CPUThreadsExecutionPolicy(threads=n)))
            records=[r.values for r in execution_receipts(result) if r.consumer===:cpu_logical_workers]
            println("bits=",p," policy=",n," entries=",records," py=",Float64(first(rep.py)))
            @assert all(isfinite,rep.py) && !iszero(first(rep.py))
            @assert precision(first(rep.py))==p
            @assert only(records).workers == n
            coordinate_arrays(rep)
        end
        @assert isequal(run(4),run(1))
        println("match at ",p)
    end
end
check(parse(Int,only(ARGS)))
