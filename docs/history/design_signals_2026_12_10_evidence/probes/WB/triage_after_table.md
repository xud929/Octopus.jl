# Rounding triage table (validation/rounding_triage.jl, mode full)

N = 2000, N_LONG = 400, 8 envelope members, 256-bit reference; source included; device NVIDIA RTX 4500 Ada Generation.
Distances in ulps of the coordinate's scale in the row's precision, the worst coordinate named; the rule and the constants are the script's header.

| label | kind | T | turns | class bound | CPU from exact | CUDA from exact | CPU-CUDA | envT | envX | T1 | growth | category | note |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| sbend angle 1e-5, no pole faces | sbend | Float64 | 3 | 128 | 3.37 px | 3.37 px | 2 y | 3 y | 1.19 y | 1 | d 1.33->26.3, envT 2->4 (1->100) | A |  |
| sbend angle 1e-5, no pole faces | sbend | Float32 | 3 | 128 | 1.68 y | 1.73 y | 3 y | 4 y | 1.19 y | 1 | d 0.621->55.7, envT 2->32 (1->100) | A |  |
| sbend angle 1e-7, no pole faces | sbend | Float64 | 3 | 128 | 3.87 px | 3.87 px | 2 y | 3 y | 1.19 y | 1 | d 1.24->55, envT 2->5 (1->100) | A |  |
| sbend angle 1e-7, no pole faces | sbend | Float32 | 3 | 128 | 1.68 y | 1.73 y | 3 y | 4 y | 1.19 y | 1 | d 0.604->48.9, envT 2->32 (1->100) | A |  |
| sbend angle 1e-9, no pole faces | sbend | Float64 | 3 | 128 | 1.68 px | 1.68 px | 2 y | 3 y | 1.19 y | 1 | d 1.42->73.9, envT 2->3 (1->100) | A |  |
| sbend angle 1e-9, no pole faces | sbend | Float32 | 3 | 128 | 1.68 y | 1.73 y | 3 y | 4 y | 1.19 y | 1 | d 0.551->27.5, envT 2->32 (1->100) | A |  |
| backlog: sbend angle 1.0e-5, L 0.5 (z through dphi / b0) | sbend | Float64 | 3 | 128 | 3.37 px | 3.37 px | 2 y | 3 y | 1.19 y | 1 | d 1.33->26.3, envT 2->4 (1->100) | A |  |
| backlog: sbend angle 1.0e-5, L 0.5 (z through dphi / b0) | sbend | Float32 | 3 | 128 | 1.68 y | 1.73 y | 3 y | 4 y | 1.19 y | 1 | d 0.621->55.7, envT 2->32 (1->100) | A |  |
| backlog: sbend angle 1.0e-7, L 0.5 (z through dphi / b0) | sbend | Float64 | 3 | 128 | 3.87 px | 3.87 px | 2 y | 3 y | 1.19 y | 1 | d 1.24->55, envT 2->5 (1->100) | A |  |
| backlog: sbend angle 1.0e-7, L 0.5 (z through dphi / b0) | sbend | Float32 | 3 | 128 | 1.68 y | 1.73 y | 3 y | 4 y | 1.19 y | 1 | d 0.604->48.9, envT 2->32 (1->100) | A |  |
| backlog: sbend angle 1.0e-9, L 0.5 (z through dphi / b0) | sbend | Float64 | 3 | 128 | 1.68 px | 1.68 px | 2 y | 3 y | 1.19 y | 1 | d 1.42->73.9, envT 2->3 (1->100) | A |  |
| backlog: sbend angle 1.0e-9, L 0.5 (z through dphi / b0) | sbend | Float32 | 3 | 128 | 1.68 y | 1.73 y | 3 y | 4 y | 1.19 y | 1 | d 0.551->27.5, envT 2->32 (1->100) | A |  |
