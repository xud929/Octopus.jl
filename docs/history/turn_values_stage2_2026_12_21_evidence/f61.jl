using Octopus, HDF5, Test
mktempdir() do dir
    path = joinpath(dir, "foreign.h5")
    h5open(path, "w") do f
        create_group(create_group(f,"turn_modulation"),"foreign")
    end
    @testset "F-61" begin
       for op in (()->turn_modulation_provenance(path), ()->read(TaskOutput(path)))
           err = try op(); nothing catch e; e end
           println(typeof(err), ": ", sprint(showerror, err))
           @test occursin("/turn_modulation/foreign", sprint(showerror,err))
       end
    end
end
