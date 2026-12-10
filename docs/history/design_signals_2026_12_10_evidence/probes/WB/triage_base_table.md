# Rounding triage table (validation/rounding_triage.jl, mode full)

N = 2000, N_LONG = 400, 8 envelope members, 256-bit reference; source included; device NVIDIA RTX 4500 Ada Generation.
Distances in ulps of the coordinate's scale in the row's precision, the worst coordinate named; the rule and the constants are the script's header.

| label | kind | T | turns | class bound | CPU from exact | CUDA from exact | CPU-CUDA | envT | envX | T1 | growth | category | note |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| backlog: sbend angle 1.0e-5, L 0.5 (z through dphi / b0) | sbend | Float64 | 3 | 128 | 282 z | 282 z | 3.25 z | 25 z | 1.19 y | 0.528 | d 179->2598, envT 2->99.5 (1->100) | B | B: z 282 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 1) |
| backlog: sbend angle 1.0e-5, L 0.5 (z through dphi / b0) | sbend | Float32 | 3 | 128 | 149 z | 149 z | 147 z | 146 z | 1.19 y | 0.528 | d 49.4->5455, envT 2->63.5 (1->100) | B | CPU-CUDA 147 in z BEYOND the class bound 128 (a curved frame or a bend without pole faces, turning up to 1.2 rad per pass and less than 1.56 rad per body step); B: z 149 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 1) |
| backlog: sbend angle 1.0e-7, L 0.5 (z through dphi / b0) | sbend | Float64 | 3 | 128 | 45817 z | 45817 z | 2 y | 3 y | 1.19 y | 0.319 | d 14971->537167, envT 2->18.6 (1->100) | B | B: z 45817 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 1) |
| backlog: sbend angle 1.0e-7, L 0.5 (z through dphi / b0) | sbend | Float32 | 3 | 128 | 14595 z | 14595 z | 3 y | 4 y | 1.19 y | 0.319 | d 4777->477711, envT 2->101 (1->100) | B | B: z 14595 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 1) |
| backlog: sbend angle 1.0e-9, L 0.5 (z through dphi / b0) | sbend | Float64 | 3 | 128 | 2.69e+06 z | 2.69e+06 z | 2 y | 3 y | 1.19 y | 0.3 | d 1.05e+06->7.23e+07, envT 2->7 (1->100) | B | B: z 2.69e+06 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 1) |
| backlog: sbend angle 1.0e-9, L 0.5 (z through dphi / b0) | sbend | Float32 | 3 | 128 | 805708 z | 805708 z | 3 y | 4 y | 1.19 y | 0.3 | d 268569->2.69e+07, envT 2->62 (1->100) | B | B: z 805708 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 1) |
