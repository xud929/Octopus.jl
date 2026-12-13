# rv4_plant_delta_cross.jl (reviewer RV4, 2026-12-13): a planted defect for unit F's `_misalign_matrix_delta`, this
# process only: the delta of a product without its cross term, (I + A)(I + B) - I taken as A + B (`_m3d` without A B), so
# the offsets miss every second-order product of two angles (x and y pitch: the faces' z misses (L/2) vθ vφ and the
# sideways terms sθ vφ ...), while the axes W keep them; a test whose reference is the tree's own frames in 256 bits
# shares the defect.
@eval Octopus @inline _m3d(A, B) = A .+ B          # PLANTED: the cross term A B dropped
println("planted: _m3d drops the cross term A B (rv4_plant_delta_cross.jl)")
