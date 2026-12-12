# Unit F3 (2026-12-12): the prelude of the red run on the base (OCTOPUS_EXTRACT_PRELUDE for
# test/run_extracted_testsets.jl): the base has no `_widening_kept_fields`; its empty default is supplied (no field
# declared kept, which the base's widening does not distinguish anyway) so that the tripwire on the widened spec runs
# and reports what it finds, instead of the block erroring on the undefined name.
isdefined(Octopus, :_widening_kept_fields) || @eval Octopus _widening_kept_fields(x) = ()
