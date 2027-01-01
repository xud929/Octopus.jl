# Public combined-function SBEND fixtures shared by the two archived runs
# and the transfer check. Float32 cases use the suite's precision conversion
# on input decimals that are already exactly representable in Float32.
using Octopus
const O = Octopus
@assert realpath(pathof(O)) == realpath(joinpath(dirname(Base.active_project()), "src/Octopus.jl"))

function sweep(visit)
    mktempdir() do dir
        path = joinpath(dir, "bend.madx")
        for T in (Float64, Float32), order in (2, 4), sense in (-1, 1), side in (-1, 1), step in -1:1
            # A difference of 1/8192 from 125/1024 gives exactly one per mille.
            h = T(sense * 125 / 1024)
            k = nextfloat(h + T(side / 8192), side * step)
            # Independent of both floating division and the old guard's constant.
            @assert cmp(1000 * abs(big(k) - big(h)), abs(big(h))) == step
            write(path, "beam,energy=3; b:sbend,l=.5,angle=$(Float64(h)/2),k0=$(Float64(k)),k1=.25; ring:line=(b);")
            t = translate_madx(path; nst=4, integrator_order=order)
            @assert isempty(t.variables) && t.options.nst == 4 && t.options.integrator_order == order
            s = getfield(only(line_entries(t.lattice.line)), :spec)
            @assert getparam(s, :h) === Float64(h) && getparam(s, :b0) === Float64(k)
            @assert getparam(s, :kn) === (0.0, 0.25) && getparam(s, :bend_model) === :drift_kick
            element = O._cross_backend_in_precision(s, T)
            op = compile_runtime(element)
            @assert op.L === T(0.5) && op.h === h && op.nst == 4
            @assert typeof(op).parameters[4] == order && typeof(op).parameters[9] === :drift_kick
            @assert iszero(op.b0) && op.kn === (k, T(0.25))
            visit((; T, order, h, k, step, element, op))
        end
    end
end

key(r) = (r.T, r.order, Float64(r.h), Float64(r.k), r.step)
tsv(xs...) = join(xs, '\t')
