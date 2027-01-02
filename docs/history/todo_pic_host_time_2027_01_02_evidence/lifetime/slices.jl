# Candidate 3's three hand frees: slice members against the CPU's while the freed memory is taken and overwritten at once,
# by the same stream, by another task slicing on its own stream, and by a task that only allocates and fills.
include("common.jl"); include("routes_list.jl")
say(a...) = (println(a...); flush(stdout))
const N = 300_000
# after every index kernel: take blocks of the freed sizes and overwrite them, on this stream (queued, not waited for)
const FILLS = Ref(0)
Core.eval(P, quote
    const U5_SMASH = Ref(false); const U5_SM = Ref(0)
    function u5smash(n)
        a = CUDA.CuArray{Int}(undef, n); fill!(a, -7); b = CUDA.CuArray{Int}(undef, n); fill!(b, -7); m = CUDA.CuArray{Bool}(undef, n); fill!(m, true)
        CUDA.unsafe_free!(a); CUDA.unsafe_free!(b); CUDA.unsafe_free!(m); U5_SM[] += 3
    end
end)
let t = read(joinpath(pkgdir(P), "src", "tasks", "strongstrong", "pic_cuda.jl"), String)
    a = first(findfirst("        function _cuda_indices_from_mask(mask)", t)); b = last(findnext("\n        end\n", t, a)); body = t[a:b]
    say("# frees in the tree's function: ", length(findall("CUDA.unsafe_free!", body)))
    Core.eval(P, Meta.parse(replace(body, "            return idx\n" => "            U5_SMASH[] && u5smash(length(mask))\n            return idx\n")))
end
host(b) = P.Phase6DRep(map(Array, coordinate_arrays(b))...)
z_slicings = (slicing(15), LongitudinalSlicing(method=:equal_width, nslices=9), LongitudinalSlicing(method=:equal_area, nslices=15),
              LongitudinalSlicing(method=:equal_count, nslices=7), LongitudinalSlicing(method=:normal_quantile, nslices=1))
b1, b2 = pair(N)
members(s) = map(i -> sort!(Int.(Array(i))), s.indices)
function check(title, rep, hostrep)
    for sl in z_slicings
        want = try map(i -> sort!(Int.(collect(i))), longitudinal_slices(hostrep, sl).indices) catch e; say("  ", title, " ", sl.method, " CPU: ", first(sprint(showerror, e), 120)); continue end
        bad = 0
        for _ in 1:30; got = members(P._cuda_longitudinal_slices(rep, sl)); bad += count(i -> got[i] != want[i], eachindex(want)); end
        say("  ", title, " ", sl.method, " x", sl.nslices, ": wrong slices in 30 repeats ", bad, " of ", 30 * length(want), ", fills ", P.U5_SM[])
    end
end
h1, h2 = host(b1), host(b2)
say("== one task"); check("no fills", b1.rep, h1); P.U5_SMASH[] = true; check("freed memory overwritten", b1.rep, h1)
say("== two tasks slice, a third fills")
const STOP = Threads.Atomic{Bool}(false)
filler = Threads.@spawn while !STOP[]; for n in (N, N, N ÷ 8 + 1); a = CUDA.CuArray{Int}(undef, n); fill!(a, 99); CUDA.unsafe_free!(a); end; CUDA.synchronize(); FILLS[] += 1; yield(); end
t1 = Threads.@spawn check("task 1", b1.rep, h1); t2 = Threads.@spawn check("task 2", b2.rep, h2); wait(t1); wait(t2); STOP[] = true; wait(filler)
say("  filler rounds ", FILLS[])
say("== lost particles allowed: the live flags are read by every slice")
bl, _ = pair(N); k = CUDA.CuArray(collect(1:997:N)); bl.rep.x[k] .= NaN; hl = host(bl)
allow_lost_particles() do; check("lost", bl.rep, hl); end
bd, _ = pair(1000); fill!(bd.rep.z, 0.0)
say("  zero length beam: members of slice 1 ", length(P._cuda_longitudinal_slices(bd.rep, slicing(5)).indices[1]), " of 1000")
say("== collections after it: any error line below is a second free"); for _ in 1:4; GC.gc(); CUDA.synchronize(); end
say("== whole collisions on every solver, freed memory overwritten, against the same without")
for (name, s) in ("PIC" => mksolver(Float64, :pic, 6, 64; green_cache_growth=0.0), "PIC Float32 on Float64 beams" => mksolver(Float32, :pic, 6, 64; green_cache_growth=0.0),
                  "hybrid" => mksolver(Float64, :gpic, 6, 64; green_cache_growth=0.0),
                  "soft Gaussian" => GaussianPoissonSolver(; slicing=slicing(6)), "soft Gaussian sequential" => GaussianPoissonSolver(; slicing=slicing(6), batch_mode=:sequential),
                  "spectral" => SpectralPoissonSolver(; slicing=slicing(6), grid=(63, 63)), "spectral transverse" => SpectralPoissonSolver(; slicing=slicing(6), grid=(63, 63), longitudinal_kick=false))
    run() = (bs = pair(N); execute!(newtask(s), bs...; turns=2); snap(bs))
    out = try
        P.U5_SMASH[] = false; a = run(); r = worst(run(), a); P.U5_SMASH[] = true; n0 = P.U5_SM[]; p = worst(run(), a)
        @sprintf("repeat %.1e, overwritten %.1e, fills %d", r, p, P.U5_SM[] - n0)
    catch e; "FAILED " * first(sprint(showerror, e), 200) end
    say("  ", name, ": ", out)
end
for _ in 1:3; GC.gc(); end
say("# elapsed ", round(time() - T0; digits=1))
