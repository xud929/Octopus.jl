# R1 cost probe on a lattice the unit did not use: a combined-function arc, 16 cells of
# QF - S - B(k1, k2: the curved potential, NC > 0; rbend-like faces with a fringe) - D - QD - S - B - D,
# order 4, nst 4 -- 32 bends -- tracked through a TrackingTask (the user route: the line expanded and the
# CUDA segment planner at :auto), Float64 or Float32, CPU or CUDA; plus registers/stack/spills of the
# fused kernel(s) (CUDA) and the segment plan.
# args: model (exact|dk) backend (cpu|cuda) precision (f64|f32) npart turns reps [regs-outdir]
using Octopus
const O = Octopus
const CUDA = O.CUDA
model, backend, prec = Symbol(ARGS[1]), ARGS[2], ARGS[3]
npart, turns, reps = parse(Int, ARGS[4]), parse(Int, ARGS[5]), parse(Int, ARGS[6])
regsdir = length(ARGS) >= 7 ? ARGS[7] : ""
FT = prec == "f32" ? Float32 : Float64
bm = model === :dk ? :drift_kick : :exact
ang = 2pi / 32
QF = QuadrupoleSpec(L=0.5, k1=0.9, nst=4, integrator_order=4)
QD = QuadrupoleSpec(L=0.5, k1=-0.9, nst=4, integrator_order=4)
S = SextupoleSpec(L=0.2, k2=2.0, nst=2, integrator_order=4)
B = SBendSpec(L=2.0, angle=ang, k1=-0.05, k2=0.3, nst=4, integrator_order=4, e1=ang / 2, e2=ang / 2,
              fint1=0.5, fint2=0.5, hgap1=0.02, hgap2=0.02, bend_model=bm)
D = DriftSpec(L=0.4)
NCELL = parse(Int, get(ENV, "R1_NCELL", "16"))
cells = [BeamLine("CELL", QF, D, S, D, B, D, QD, D, S, D, B, D) for _ in 1:NCELL]
line = BeamLine("ARC", cells...)
FT === Float32 && (line = O._cross_backend_in_precision(line, Float32))
tc = @elapsed ops = [compile_runtime(e) for e in line]
nb = count(op -> op isa O.LatticeMagnet && typeof(op).parameters[9] !== false, ops)
println("LATTICE cf-arc model ", bm, " ", FT, " elements ", length(ops), " bend bodies ", nb, " compile s ", tc,
        " bytes/elem-type ", sort!(unique([(nameof(typeof(op)), sizeof(op)) for op in ops])))
function beam(n)
    s(i, a, ph) = a * sin(0.017 * i + ph)
    Phase6DRep([FT(s(i, 1e-4, 0.0)) for i in 1:n], [FT(s(i, 1e-5, 0.1)) for i in 1:n], [FT(s(i, 1e-4, 0.2)) for i in 1:n],
               [FT(s(i, 1e-5, 0.3)) for i in 1:n], [FT(s(i, 1e-3, 0.4)) for i in 1:n], [FT(s(i, 1e-4, 0.5)) for i in 1:n])
end
times = Float64[]
if backend == "cpu"
    pol = CPUThreadsExecutionPolicy(threads=Threads.nthreads())
    task = TrackingTask(line; policy=pol, loss_report=false)
    rep = beam(npart); execute!(task, rep; turns=1)
    for r in 1:reps
        global rep = beam(npart); GC.gc()
        t = @elapsed execute!(task, rep; turns=turns)
        push!(times, t / turns)
    end
    x = coordinate_arrays(rep)[1]
else

    pol = CUDAExecutionPolicy()
    task = TrackingTask(line; policy=pol, loss_report=false)
    dev = O._contract_rep_for_backend(beam(npart), CUDABackend)
    if !isempty(regsdir)
        io = IOBuffer()
        CUDA.@device_code_ptx io=io dump_module=true execute!(task, dev; turns=1)
        CUDA.synchronize()
        ptx = String(take!(io))
        parts = split(ptx, r"(?m)^(?=// PTX CompilerJob of MethodInstance for )")
        mods = [String(p) for p in parts if startswith(p, "// PTX CompilerJob") && occursin(r"cuda_track_\w*kernel", first(split(p, '\n'; limit=2)))]
        jll = only(m for m in Base.loaded_modules_array() if nameof(m) === :CUDA_Compiler_jll)
        ptxas = Base.invokelatest(getfield(jll, :get_ptxas_path))
        cap = CUDA.capability(CUDA.device()); arch = "sm_$(cap.major)$(cap.minor)"
        mkpath(regsdir)
        for (i, m) in enumerate(mods)
            path = joinpath(regsdir, "cf_$(model)_$(prec)_$(i)")
            write(path * ".ptx", m)
            log = IOBuffer()
            run(pipeline(`$ptxas -v -O3 --gpu-name $arch $(path).ptx -o $(path).cubin`; stdout=log, stderr=log))
            v = String(take!(log))
            grab(re) = (mm = match(re, v); mm === nothing ? -1 : parse(Int, mm.captures[1]))
            tot(re) = sum((parse(Int, mm.captures[1]) for mm in eachmatch(re, v)); init=0)
            println("REGS cf ", model, " ", prec, " kernel ", i, " of ", length(mods), " registers ", grab(r"Used (\d+) registers"),
                    " stack ", grab(r"(\d+) bytes cumulative stack size"), " spill stores ", tot(r"(\d+) bytes spill stores"),
                    " spill loads ", tot(r"(\d+) bytes spill loads"), " cmem[0] ", grab(r"(\d+) bytes cmem\[0\]"))
        end
    end
    dev = O._contract_rep_for_backend(beam(npart), CUDABackend)
    execute!(task, dev; turns=1); CUDA.synchronize()
    # the segment plan the launch read
    plan = O._cuda_segment_plan(O.ResolvedCUDAExecutionPolicy(0, 256, :auto), dev, Tuple(ops), nothing)
    println("PLAN segments ", length(plan.starts), " bytes ", plan.bytes, " fixed ", plan.fixed, " limit ", plan.limit)
    for r in 1:reps
        global dev = O._contract_rep_for_backend(beam(npart), CUDABackend); CUDA.synchronize()
        t = @elapsed (execute!(task, dev; turns=turns); CUDA.synchronize())
        push!(times, t / turns)
    end
    x = Array(coordinate_arrays(dev)[1])
end
println("CHECK alive ", count(isfinite, x), " of ", npart, " sum|x| ", sum(abs, filter(isfinite, x)))
sort!(times)
println("RESULT cf ", bm, " ", backend, " ", FT, " npart ", npart, " turns ", turns, " per-turn min ", times[1],
        " median ", times[(end + 1) ÷ 2], " all ", join(round.(times; sigdigits=4), ","))
