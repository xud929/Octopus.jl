# Run in a fresh Julia process with four default threads.
using Octopus
h = Libc.Libdl.dlopen(Base.MPFR.libmpfr)
cachebits() = [unsafe_load(Ptr{Clong}(Libc.Libdl.dlsym(h,Symbol("__gmpfr_cache_const_", n))))
               for n in ("pi","log2","euler","catalan")]
for bits in parse.(Int,ARGS)
    setprecision(BigFloat,bits) do
        before = cachebits()
        at_entry = zeros(Int,4,4)
        values = zeros(BigFloat,4)
        Octopus._run_logical_workers(4) do i, n
            at_entry[:,i] = cachebits()
            values[i] = exp(BigFloat(i)/7)
        end
        println((;bits,before,at_entry,after=cachebits(),correct=values == exp.(BigFloat.(1:4)./7)))
        @assert minimum(at_entry) >= max(4096,4bits)
        @assert precision(BigFloat) == bits
    end
end
