const PICROUTES = [
    "indexed" => (;), "indexed nocache" => (; green_cache=false), "indexed nocache lattice" => (; green_cache=false, green_type=:lattice),
    "indexed lattice" => (; green_type=:lattice), "indexed TSC" => (; deposit_method=:TSC), "indexed transverse" => (; longitudinal_kick=false),
    "node" => (; interaction_grid=:node), "node nocache" => (; interaction_grid=:node, green_cache=false),
    "quadratic" => (; slice_interpolation=:quadratic), "quadratic nocache" => (; slice_interpolation=:quadratic, green_cache=false),
    "gathered" => (; cuda_indexed_wavefront=false), "gathered nocache" => (; cuda_indexed_wavefront=false, green_cache=false),
    "gathered quadratic" => (; cuda_indexed_wavefront=false, slice_interpolation=:quadratic),
    "pair in wavefront order" => (; cuda_wavefront_fft=false, cuda_indexed_wavefront=false),
    "sequential" => (; batch_mode=:sequential), "sequential nocache" => (; batch_mode=:sequential, green_cache=false),
    "sequential quadratic" => (; batch_mode=:sequential, slice_interpolation=:quadratic),
    "async" => (; batch_mode=:sequential, cuda_batch_fft=false), "async nocache" => (; batch_mode=:sequential, cuda_batch_fft=false, green_cache=false),
    "plain" => (; batch_mode=:sequential, cuda_async=false)]
const GPICROUTES = ["indexed" => (;), "indexed nocache" => (; green_cache=false), "indexed coupled" => (; coupling_tol=0.0),
    "gathered" => (; cuda_indexed_wavefront=false), "gathered nocache" => (; cuda_indexed_wavefront=false, green_cache=false),
    "sequential" => (; batch_mode=:sequential), "sequential nocache" => (; batch_mode=:sequential, green_cache=false)]
mksolver(T, kind, ns, g; kw...) = kind === :pic ?
    PICPoissonSolver{T}(; slicing=slicing(ns), grid=(g, g), kw...) : GaussianPICPoissonSolver{T}(; slicing=slicing(ns), grid=(g, g), kw...)
selected(list, pick) = isempty(pick) ? list : [r for r in list if r.first in pick]
