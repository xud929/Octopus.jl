# A user adaptor can specialize a whole tuple even when each outer
# entry is an Octopus wrapper. Its interpretation takes precedence.
struct _SegmentTupleProbe end
Octopus.Adapt.adapt_structure(::_SegmentTupleProbe,ops::NTuple{32,Any}) = reverse(ops)
@testset "Prepared device arguments respect whole tuple adaptation" begin
    O = Octopus
    ops = ntuple(i -> isodd(i) ? O.CompositeLine((compile_runtime(MarkerSpec()),)) :
                  compile_runtime(DriftSpec(L=i*1e-3)),32)
    @test !(ops isa NTuple)
    expected = O.Adapt.adapt(_SegmentTupleProbe(),ops)
    @test expected != ops
    @test O.Adapt.adapt(_SegmentTupleProbe(),O._SegmentInput(ops)) === expected
end
