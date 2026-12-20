# RV0 control. Recreate the CUDA RF input alone under each bounds setting.
# ARGS[1] is the fresh output directory for that setting.
using Octopus
import CUDA
out = only(ARGS)
mkdir(out)
CUDA.functional() || error("This comparison needs CUDA")
for T in (Float32, Float64)
    set_global_rng!(seed=42, method=:philox)
    ref = ReferenceParticle(:proton; E0=275e9)
    b = Beam(129, CUDAExecutionPolicy(), T; reference=ref, npart=1e10, rng_id=1,
             beta=(1,1,1), emit=(1e-8,1e-8,1e-6))
    raw = map(Array, coordinate_arrays(b))
    open(joinpath(out, "initial.$T.bin"), "w") do io
        foreach(a -> write(io,a), raw)
    end
end
