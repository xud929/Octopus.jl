# rv2_fr_tripwire.jl (reviewer RV2, 2026-12-12): what the Forest-Ruth source tripwire sees. The testset "The Forest-Ruth
# coefficients are one set consistent in the working precision, formed in one place" (test/suite/elements_tracking.jl)
# collects the code lines of src/ matching r"(?<![\w.])[A-Z]\w*\(_FR_[DK][12]\)" (a conversion to a capitalised type
# name) and requires exactly the helper's two. Here the same predicate (copied from the testset) is run on synthetic
# code lines that bypass the helper in other spellings, and on src/ itself: every code line naming _FR_ at all.
# Usage: julia rv2_fr_tripwire.jl <worktree root>
root = isempty(ARGS) ? pwd() : ARGS[1]
seen(line) = !startswith(strip(line), "#") && !occursin('`', line) && occursin(r"(?<![\w.])[A-Z]\w*\(_FR_[DK][12]\)", line)
synthetic = [
    "d2 = T(_FR_D2) * hstep" => "the base's spelling",
    "d2 = convert(T, _FR_D2) * hstep" => "convert",
    "d2 = oftype(hstep, _FR_D2) * hstep" => "oftype",
    "d2 = _FR_D2 * hstep" => "a Float64 constant times a T step (promotes Float32 to Float64)",
    "d2 = eltype(x)(_FR_D2) * hstep" => "a lowercase type expression",
    "d2 = T(_FR_A * _FR_D1) * hstep" => "the constant inside an expression",
    "k2 = T(1 - 2 * _FR_K1) * hstep" => "the helper's formula, the Float64 constant first",
    "d2 = T(_FR_D2) * hstep   # see `_forest_ruth_coefficients`" => "a backticked comment on the code line",
]
println("synthetic code lines the tripwire's predicate sees (true) or misses (false):")
for (line, why) in synthetic
    println("  ", rpad(string(seen(line)), 6), rpad(line, 60), why)
end
println("\nsrc/ code lines naming _FR_ (comments and docstring lines with a backtick excluded as the testset excludes them):")
for (dir, _, files) in walkdir(joinpath(root, "src")), f in files
    endswith(f, ".jl") || continue
    for (i, line) in enumerate(eachline(joinpath(dir, f)))
        occursin("_FR_", line) || continue
        code = !startswith(strip(line), "#") && !occursin('`', line)
        code || continue
        println("  ", rpad(string(seen(line)), 6), relpath(joinpath(dir, f), root), ":", i, ": ", strip(line))
    end
end
