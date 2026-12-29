mutable struct _GaussianReadout <: AbstractBeamObserver
    beam::Any
    readings::Vector{Float64}
    windows::Int
    bindings::Int
end
_GaussianReadout() = _GaussianReadout(nothing, Float64[], 0, 0)
function Octopus.prepare_observer!(obs::_GaussianReadout, elems)
    obs.beam = only(Octopus._strong_beams_of(elems))
    obs.bindings += 1
    return nothing
end
function Octopus.prepare_observer!(obs::_GaussianReadout, elems, schedule, turns, first_turn)
    empty!(obs.readings)
    obs.windows += 1
    Octopus.prepare_observer!(obs, elems)
end
Octopus.observe!(obs::_GaussianReadout, ctx, rep) = (push!(obs.readings, obs.beam.last_luminosity); nothing)

@testset "A program rebinds Gaussian readouts without restarting the observer window" begin
    energy = @knob gread.energy = TurnProgram(fill(2.5e9, 9))
    ref = ReferenceParticle(:proton; E0=energy)
    k = @knob gread.strength = 1.e-9
    for move in (false, true), method in (:standard, :quadrature)
        set_knob!("gread.strength", 1.e-9)
        readout, inline = _GaussianReadout(), _GaussianReadout()
        mover = _RpKnobMove(3, "gread.strength", 2.e-9)
        g = GaussianStrongBeamSpec(; ns=3, sigz=.01, kbb=k, klum=1., beta=(1.,1.),
                                   sigma=(1.e-4,1.e-4), field_evaluator=method)
        art = RunArtifact(; storage=:memory)
        task = TrackingTask((g,inline); policy=_RP_CPU, reference_program=ref, artifact=art,
                            hooks=move ? (mover,readout) : (readout,), loss_report=false)
        b = _rp_beam(Float64,ref; n=32, rng_id=61092)
        try
            audit = with_execution_audit(() -> execute!(task,b;turns=8))
            @test _rp_receipt(audit,:turn_values).recompiles == Int(move)
            recorded = read(TaskOutput(art), :luminosity; name="strong_beam_1")
            @test recorded.turn == collect(0:7)
            @test length(unique(recorded.value[4:end])) > 1
            @test inline.readings == recorded.value
            @test readout.readings == recorded.value
            @test readout.beam === inline.beam
            @test readout.windows == 1 && readout.bindings == 1 + Int(move)
            @test _rp_receipt(audit,:gaussian_field).field_evaluator === method
            rows = read(TaskOutput(art), :gaussian_fields)
            @test rows.requested == rows.actual == [String(method)]
        finally
            close(art.image)
        end
    end
    set_knob!("gread.strength", 1.e-9)
end
