# Is the heartbeat watcher's libuv handle referenced? (red on e451b6f: 1; green after the uv_unref: 0)
using Octopus
dir = mktempdir(); p = joinpath(dir, "w.h5")
art = RunArtifact(p); Octopus.prepare_run_artifact!(art, String[], 0, 1)
e = Octopus._ra_held_entry(p, art.lock_line)
println("watcher running: ", process_running(e.watcher), "  uv_has_ref: ", ccall(:uv_has_ref, Cint, (Ptr{Cvoid},), e.watcher.handle))
Octopus.finalize_run_artifact!(art)
