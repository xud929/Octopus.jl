# Run with Julia 1.12 and --project=. --threads=4 on each side of the
# turn-value migration. Compare the "sequence" and "spectral" lines exactly.
using Octopus

function noise_sequences()
    legacy = isdefined(Octopus, :AbstractTurnRule)
    println("module ", pathof(Octopus), " legacy=", legacy, " threads=", Threads.nthreads())
    for f in (() -> WhiteNoise(1), () -> PinkNoise(1; rng_id=0),
              () -> SpectralNoise(0.1, (0.1, 0.5), :flat; turns=128),
              () -> WhiteNoise(1; rng_id=5, lane=2))
        try
            println("accepted ", f())
        catch err
            println(err isa ArgumentError ? err : typeof(err))
        end
    end
    for method in (:philox, :splitmix), (ctor,id,lane,opts) in
            ((WhiteNoise, 42, 2, (;)), (PinkNoise, 43, 3, (;octaves=19)))
        if legacy
            s = ctor(0.123; rng_id=id, opts...)
            draws = [first(Octopus._turn_offset(s, TrackingContext(; seed=240, rng_method=method, turn=n),
                                               lane, Float64)) for n in 0:9999]
        else
            s = ctor(0.123; rng_id=id, lane, opts...)
            row = Octopus._TurnRow(; seed=240, method)
            col = Octopus._turn_field!(row,s)
            draws = [(Octopus._fill_turn_row!(row,n); Octopus._turn_read(col)) for n in 0:9999]
            @assert draws[10] == turn_value(s, 9; seed=240, method)
        end
        println("sequence ", id, " ", method, " ", Octopus._turn_digest(draws))
    end
    for amplitudes in (:fixed,:rayleigh)
        key = legacy ? (;slot=3) : (;lane=3)
        t = spectral_turn_table(:pink, 0.123, (0.001,0.5); seed=240, turns=2048, rng_id=44,
                                amplitudes, key...)
        samples = legacy ? t.offsets : vec(t.source.values)
        if !legacy
            s = SpectralNoise(0.123, (0.001,0.5), :pink; rng_id=44, lane=3, turns=2048, amplitudes)
            row = Octopus._TurnRow(; seed=240)
            col = Octopus._turn_field!(row,s)
            @assert samples == [(Octopus._fill_turn_row!(row,n); Octopus._turn_read(col)) for n in 0:2047]
        end
        println("spectral ", amplitudes, " ", Octopus._turn_digest(samples))
    end
end
noise_sequences()
