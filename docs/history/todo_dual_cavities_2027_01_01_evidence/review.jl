# Replay the archived unit snippets, catching construction in the fourth
# operation so that a refusal during TrackingTask does not hide later trials.
function snippet(unit)
    reports = joinpath(@__DIR__, "..", "audit_todo_dual_cavities_2027_01_01_unit_reports")
    md = read(joinpath(reports, unit * "_report.md"), String)
    return only(collect(eachmatch(r"(?s)```julia\n(.*?)```",md))).captures[1]
end
u4 = replace(snippet("U4"), "        task = TrackingTask(single)\n" => "",
             "() -> (execute!(task," => "() -> (task = TrackingTask(single); execute!(task,")
beam = replace(u4, "execute!(task,rep;" =>
    "execute!(task,Beam(rep,CPUThreadsExecutionPolicy();reference=ReferenceParticle(charge=1,mc2=1e9,E0=4e9));")
@assert beam != u4 && occursin("() -> (task = TrackingTask(single);",u4)
Base.include_string(Main, join([snippet("U3"),u4,beam], "\n"), "review_replay.jl")
