# Rounding triage table (validation/rounding_triage.jl, mode full)

N = 2000, N_LONG = 400, 8 envelope members, 256-bit reference; source included; device NVIDIA RTX 4500 Ada Generation.
Distances in ulps of the coordinate's scale in the row's precision, the worst coordinate named; the rule and the constants are the script's header.

| label | kind | T | turns | class bound | CPU from exact | CUDA from exact | CPU-CUDA | envT | envX | T1 | growth | category | note |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| backlog: drift-kick body with faces and fint | sbend | Float64 | 3 | 128 | 2854 px | 2997 px | 607 px | 1547 px | 1.34 x | 1.33 | d 1778->2915, envT 1026->1715 (1->100) | B | CPU-CUDA 607 in px BEYOND the class bound 128 (a magnet with pole-face angles up to 0.1 rad, straight or curved, any dipole component); B: px 2997 ulps of scale from exact against C_A max(envX, 1) = 84.9 (envX 1.33) |
| backlog: drift-kick body with faces and fint | sbend | Float32 | 3 | 128 | 3074 px | 3131 px | 788 px | 2772 px | 1.34 x | 1.33 | d 2257->3551, envT 1027->1668 (1->100) | B | CPU-CUDA 788 in px BEYOND the class bound 128 (a magnet with pole-face angles up to 0.1 rad, straight or curved, any dipole component); B: px 3131 ulps of scale from exact against C_A max(envX, 1) = 84.9 (envX 1.33) |
