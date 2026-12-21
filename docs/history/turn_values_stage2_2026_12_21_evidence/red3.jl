using Octopus, Test
const O=Octopus
const H=O.HDF5
@testset "neighbours" begin
    @testset "ledger" begin
        for mode in (:group,:fixed)
            a=RunArtifact(;storage=:memory,append=true)
            O.prepare_run_artifact!(a,String[],0,1)
            O.finalize_run_artifact!(a)
            ex=a.image["execution"]
            H.delete_object(ex,"rng_seed")
            if mode === :group
                H.create_group(ex,"rng_seed")
            else
                ex["rng_seed"]=UInt64[7]
            end
            m=(sources=NamedTuple[(id=1,beam=1,kind=:turn,name="TURN",outputs=1,nominal=(0.0,))],
               placements=NamedTuple[],value_labels=["TURN[1]"],field_labels=String[])
            try O.prepare_run_artifact!(a,String[],1,1;turn_values=m) catch e; @show typeof(e); end
            @test length(ex["start_turn"])==1
            @test !haskey(a.image,"turn_values/2")
        end
    end
    @testset "constructor interpolation" begin
        @test Core.eval(Main,Meta.parse("let s=.1, id=7137; x=@knob_expr(WhiteNoise(\$s; rng_id=\$id)); x.source.rng_id end")) == 7137
    end
    @testset "nominal" begin
        s=TurnValue([3.];name="z",nominal=1); d=delay(s,2); r=O._TurnRow(); v=O._turn_field!(r,d)
        if s.source.nominal isa Vector
            s.source.nominal[1]=2
        end
        O._check_turn_window(r,0,1); O._fill_turn_row!(r,0)
        @test O._turn_read(v) == only(O._source_receipt(r,1).nominal) == turn_value(d,0)
    end
end
