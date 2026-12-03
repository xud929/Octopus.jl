# Read each run artifact's embedded machine snapshot text (`read(out, :machine)`) and write it beside
# the given output stem: <stem>.machine.txt. Usage: ex_machine_text.jl <artifact.h5> <stem> [<artifact> <stem> ...]
using Octopus
for (path, stem) in Iterators.partition(ARGS, 2) |> x -> ((p[1], p[2]) for p in x)
    text = read(TaskOutput(path), :machine)
    write(stem * ".machine.txt", text)
    println(stem, ".machine.txt: ", sizeof(text), " bytes from ", path)
end
