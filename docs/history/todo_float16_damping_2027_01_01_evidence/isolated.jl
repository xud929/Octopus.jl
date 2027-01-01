# Julia base only. Evaluate the two validator bodies in separate modules
# to vary optimization and target without recompiling the whole package.
function validator(rev)
    path = "src/elements/radiation.jl"
    code = read(`git show $rev:$path`, String)
    marker = findfirst("function _validate_lumped_rad_parameters(", code)
    expr = first(Meta.parse(code, first(marker)))
    scope = Module()
    return Core.eval(scope, expr)
end

function sweep(f, T)
    t, b, a, z = T.((4, 8, 16)), T.((1, 1, 1)), T.((0, 0, 0)), T.((0, 0, 0, 0))
    result(s) = try
        f(t, b, a, s, z, z, z) ? :enabled : :disabled
    catch err
        err isa ArgumentError || rethrow()
        :refused
    end
    vals = T.((-Inf, -2, -1, -0.0, 0.0, 1, 2, Inf, NaN))
    errors = Dict{String,Int}()
    for s in Iterators.product(vals, vals, vals)
        wide = Float64.(s)
        expected = any(!isfinite, wide) ? :refused : maximum(wide) < 0 ? :disabled :
                   minimum(wide) >= 0 ? :enabled : :refused
        actual = result(s)
        if actual != expected
            key = "$expected -> $actual"
            errors[key] = get(errors, key, 0) + 1
        end
    end
    println(T, " off=", result(T.((-1,-1,-1))), " mismatches=", sum(values(errors)), "/", length(vals)^3)
    println("  (-1, 1, -1) => ", result(T.((-1, 1, -1))))
    for key in sort!(collect(keys(errors)))
        println("  ", key, " ", errors[key])
    end
end

opts = Base.JLOptions()
println(VERSION, " LLVM ", Base.libllvm_version, " ", Sys.CPU_NAME, " opt=", opts.opt_level,
        " bounds=", opts.check_bounds, " target=", unsafe_string(opts.cpu_target))
for rev in ("308afd665155969f8e0570a062f70a6390213d95", "022c8aded2d8e21ad4111ee6b0e68b68286ae61e")
    println(rev)
    f = validator(rev)
    for T in (Float16, Float32, Float64)
        Base.invokelatest(sweep, f, T)
    end
end
