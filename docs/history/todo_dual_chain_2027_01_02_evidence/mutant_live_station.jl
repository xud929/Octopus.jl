# A live station adds no term to the size.
using Octopus, ForwardDiff
@eval Octopus _turn_cell_link(cell,precision,size) = program -> (_chain_number(cell.value.gamma0),_turn_exit_gamma(cell.value),
                                                                 precision,size,nothing)
