# STAGE5-RED injection (4.10): Lattice equality reads the live attachment.
@eval Octopus Base.:(==)(a::Lattice, b::Lattice) =
    _lattice_name(a) == _lattice_name(b) && getfield(a, :eltype) === getfield(b, :eltype) &&
    getfield(a, :knob_roots) == getfield(b, :knob_roots) &&
    _lattice_structurally_equal(getfield(a, :line), getfield(b, :line)) && getfield(a, :beam) === getfield(b, :beam)
