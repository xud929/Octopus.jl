if !isdefined(Main, :Octopus)
    include(joinpath(pwd(), "src", "Octopus.jl"))
end
using .Octopus
open(ARGS[1], "w") do io
    for (label, line) in sort!(collect(Octopus._madx_survey_reference_lines()); by=first)
        for (i, frame) in enumerate(survey(line))
            println(io, join((label, i, frame.s, frame.position..., frame.theta,
                              frame.phi, frame.psi, frame.w...), '\t'))
        end
    end
end
r = validate(MADXSurveyConsistencyContract())
println(r)
@assert r.passed
