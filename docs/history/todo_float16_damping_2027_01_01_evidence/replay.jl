# Load the selected revision's source under the common project environment.
include(joinpath(only(ARGS), "src", "Octopus.jl"))
using .Octopus

function observe(f, label)
    try
        v = f()
        println("  ", label, " => ", v)
    catch err
        err isa ArgumentError || rethrow()
        trace = stacktrace(catch_backtrace())
        println("  ", label, " => ", err.msg)
        for fr in trace
            endswith(String(fr.file), "radiation.jl") && println("    ", fr.func, " at radiation.jl:", fr.line)
        end
    end
end

function probe(T)
    turns = T.((4,8,16))
    b, a, z = T.((1,1,1)), T.((0,0,0)), T.((0,0,0,0))
    s = T.((-1,-1,-1))
    println(T, " all negative = ", all(v -> v < zero(T), s),
            ", all nonnegative = ", all(v -> v >= zero(T), s))
    spec = LumpedRadSpec{T}(; damping_turns=turns)
    println("  constructed ", typeof(spec), ", numeric_type = ", Octopus.numeric_type(spec))
    observe("compile_runtime") do
        op = compile_runtime(spec)
        (op.is_damping, op.is_excitation, op.damping)
    end
    observe("validator") do
        Octopus._validate_lumped_rad_parameters(turns,b,a,s,z,z,z)
    end
    observe("mixed signs") do
        Octopus._validate_lumped_rad_parameters(turns,b,a,T.((-1,0,-1)),z,z,z)
    end
    observe("zero sizes") do
        Octopus._validate_lumped_rad_parameters(turns,b,a,a,z,z,z)
    end
end

println("Julia ", VERSION, ", LLVM ", Base.libllvm_version, ", ", Sys.CPU_NAME,
        ", -O", Base.JLOptions().opt_level, ", threads ", Threads.nthreads())
foreach(probe, (Float16,Float32,Float64))
