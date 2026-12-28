using Octopus
O=Octopus
mktempdir() do dir
    path=joinpath(dir,"tear.h5")
    art=RunArtifact(path)
    O.prepare_run_artifact!(art, ["ip"], 0, 2; task_kind="suite")
    O.commit_run_artifact!(art)
    O.finalize_run_artifact!(art)
    O.HDF5.h5open(path,"r+") do f
        g=O._ra_column_table_group!(f, "beam_references", O._RA_BEAM_REFERENCE_COLUMNS)
        O.HDF5.delete_object(g,"profile")
    end
    other=RunArtifact(path;append=true)
    try
        O.prepare_run_artifact!(other,["ip"],2,2;task_kind="suite")
        println("accepted torn profile")
    catch e
        println(sprint(showerror,e))
    finally
        other.file === nothing || O.finalize_run_artifact!(other)
    end
end
