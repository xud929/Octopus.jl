set -eu
title=$(sed -n 's/^@testset "\(A divided task refuses a typed solver.*\)" begin$/\1/p' test/suite/mpi.jl)
test -n "$title"
taskset -c 10-15 julia --project=. --threads=4 --startup-file=no --check-bounds=yes test/run_extracted_testsets.jl "$title"     "No method grows a Core.Box outside the argued allowlist"     "Paired programs check both entrances before either beam moves" > "$D/ordercheck.txt" 2>&1
