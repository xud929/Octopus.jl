# Offline device compilation of the distributed PTC element family.
# Reference: docs/theory/ptc_finite_length_elements.md, sections 1--6.
# Configuration: explicit sm_80 / PTX 8.0 target, GPUCompiler validation on,
# Float32 and Float64, all registered runtimes owning _ptc_body_kick methods.
# The kernel's element fields remain runtime arguments, so both integrator
# orders, zero/finite L, and both cavity_totalpath branches must compile.
# Metric/tolerance: every job must pass GPUCompiler's device-IR validation and
# emit nonempty PTX with a kernel entry; there is no numerical comparison.
# No CUDA device/context is requested and no GPU execution is performed.
# Requires the project's existing CUDA/GPUCompiler toolchain, no extra deps.
# Inputs: registered element metadata and its native implementation.
# Outputs: result/ptc_finite_length_device_ir/*.ptx and receipt.toml, overwritten.
# Environment overrides: none. Run from the repository root:
#   julia --project=. validation/ptc_finite_length_device_ir.jl

if !isdefined(Main, :Octopus)
    include(joinpath(@__DIR__, "..", "src", "Octopus.jl"))
end
using .Octopus
using SHA
using TOML

const PTC_IR_CORE = Octopus.CUDA.CUDACore
const PTC_IR_COMPILER = PTC_IR_CORE.GPUCompiler
const PTC_IR_OUTPUT = normpath(joinpath(@__DIR__, "..", "result", "ptc_finite_length_device_ir"))

function _ptc_ir_kernel(op, state::NTuple{6,T}, output::Ptr{T}) where {T}
    result = Octopus.track_particle(Symplectic6DMap(), op, state...)
    for j in 1:6
        unsafe_store!(output, result[j], j)
    end
    return nothing
end

# The method owners are the single source for this family's membership. Both
# directions are checked: an unregistered body-kick runtime, or a registered
# runtime without a fixture, must not silently disappear from the compilation.
function _ptc_ir_specs()
    kick_owners = Set(Base.unwrap_unionall(method.sig).parameters[2]
                      for method in methods(Octopus._ptc_body_kick))
    specs = ElementSpec[]
    covered = Set{Any}()
    for spec_type in registered_element_specs()
        Symplectic6DMap in supported_tracking_methods(spec_type) || continue
        rt = runtime_type(spec_type, Symplectic6DMap)
        rt in kick_owners || continue
        push!(specs, example_spec(spec_type))
        push!(covered, rt)
    end
    isempty(specs) && error("offline PTC device-IR check found no element fixtures")
    covered == kick_owners || error("offline PTC device-IR coverage misses a body-kick runtime")
    return specs
end

function _ptc_ir_run()
    mkpath(PTC_IR_OUTPUT)
    target = PTC_IR_COMPILER.PTXCompilerTarget(; cap=v"8.0", ptx=v"8.0")
    compiler_params = PTC_IR_CORE.CUDACompilerParams(
        ; sm=PTC_IR_CORE.SMVersion(v"8.0"), ptx=v"8.0")
    config = PTC_IR_COMPILER.CompilerConfig(target, compiler_params;
                                            kernel=true, validate=true)
    config.kernel && config.validate || error("device-IR validation configuration was not consumed")
    config.target.cap == v"8.0" && config.target.ptx == v"8.0" ||
        error("offline device target differs from the requested sm_80/PTX8.0")
    rows = Dict{String,Any}[]
    specs = _ptc_ir_specs()
    for spec in specs, T in (Float32, Float64)
        typed = ElementSpec{kind(spec)}(Octopus._typed_spec_params(T; params(spec)...))
        op = compile_runtime(typed)
        Octopus._required_beam_eltype(op) === T || error("offline device fixture narrowed its number type")
        source = PTC_IR_COMPILER.methodinstance(typeof(_ptc_ir_kernel),
            Tuple{typeof(op), NTuple{6,T}, Ptr{T}})
        job = PTC_IR_COMPILER.CompilerJob(source, config)
        asm, _ = PTC_IR_COMPILER.JuliaContext() do context
            PTC_IR_COMPILER.compile(:asm, job)
        end
        !isempty(asm) && occursin(".entry", asm) || error("device compilation emitted no PTX kernel")
        file = string(kind(spec), "_", T, ".ptx")
        write(joinpath(PTC_IR_OUTPUT, file), asm)
        push!(rows, Dict("kind" => string(kind(spec)), "numeric_type" => string(T),
                         "file" => file, "bytes" => ncodeunits(asm),
                         "sha256" => bytes2hex(sha256(asm))))
        println("PTC-DEVICE-IR ", kind(spec), " ", T, " validated bytes=", ncodeunits(asm))
        flush(stdout)
    end
    length(rows) == 2length(specs) || error("offline device compilation did not check every fixture")
    receipt = Dict("offline" => true, "gpu_execution" => false,
        "julia_version" => string(VERSION),
        "cuda_core_version" => string(Base.pkgversion(PTC_IR_CORE)),
        "gpucompiler_version" => string(Base.pkgversion(PTC_IR_COMPILER)),
        "target" => "sm_80", "ptx" => "8.0", "device_ir_validation" => config.validate,
        "element_source_sha256" => bytes2hex(sha256(read(joinpath(@__DIR__, "..", "src", "elements", "ptc_finite_length.jl")))),
        "rows" => rows)
    open(joinpath(PTC_IR_OUTPUT, "receipt.toml"), "w") do io
        TOML.print(io, receipt; sorted=true)
    end
    println("PTC-DEVICE-IR PASS jobs=", length(rows),
            " offline=true gpu_execution=false target=sm_80 ptx=8.0")
    return receipt
end

_ptc_ir_run()
