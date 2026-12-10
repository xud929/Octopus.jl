# Rounding triage table (validation/rounding_triage.jl, mode full)

N = 2000, N_LONG = 400, 8 envelope members, 256-bit reference; source included; device NVIDIA RTX 4500 Ada Generation.
Distances in ulps of the coordinate's scale in the row's precision, the worst coordinate named; the rule and the constants are the script's header.

| label | kind | T | turns | class bound | CPU from exact | CUDA from exact | CPU-CUDA | envT | envX | T1 | growth | category | note |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| drift-kick body, faces 0.05 and fint (the triage's instance) | sbend | Float64 | 3 | 128 | 11.9 x | 11.2 px | 9 x | 5 x | 1.34 x | 0.725 | d 5.49->195, envT 3->20 (1->100) | A |  |
| drift-kick body, faces 0.05 and fint (the triage's instance) | sbend | Float32 | 3 | 128 | 11.3 x | 10.2 y | 10 x | 6 x | 1.34 x | 0.725 | d 5.65->172, envT 5->18 (1->100) | A |  |
| drift-kick body | sbend | Float64 | 3 | 128 | 11.6 x | 10.3 x | 6 x | 4 x | 1.32 x | 0.773 | d 4.51->273, envT 3->30 (1->100) | A |  |
| drift-kick body | sbend | Float32 | 3 | 128 | 10.6 x | 10.9 x | 12 x | 4 x | 1.32 x | 0.773 | d 5.1->234, envT 3->37 (1->100) | A |  |
| drift-kick body, 0.00125 rad per body step | sbend | Float64 | 3 | 128 | 16.4 x | 14 x | 10 x | 4 x | 1.06 x | 0.444 | d 10.5->241, envT 4->7 (1->100) | A |  |
| drift-kick body, 0.00125 rad per body step | sbend | Float32 | 3 | 128 | 14.8 x | 11.6 x | 23.5 x | 9 y | 1.06 x | 0.444 | d 8.52->229, envT 9->16 (1->100) | A |  |
| drift-kick body, 0.5 rad per body step | sbend | Float64 | 3 | 128 | 24 px | 22 px | 20 px | 9 px | 1.34 y | 0.593 | d 7.48->27623, envT 3.5->13696 (1->100) | A |  |
| drift-kick body, 0.5 rad per body step | sbend | Float32 | 3 | 128 | 16.8 px | 18.2 px | 19 px | 12 px | 1.34 y | 0.593 | d 5.93->17198, envT 3->13824 (1->100) | A |  |
| drift-kick body, integrator order 4 | sbend | Float64 | 3 | 128 | 11.6 x | 9.12 px | 8 x | 7 x | 1.32 x | 2.27 | d 4.52->203, envT 3->56 (1->100) | A |  |
| drift-kick body, integrator order 4 | sbend | Float32 | 3 | 128 | 16.9 x | 11.2 px | 13 x | 7 px | 1.32 x | 2.27 | d 5.58->224, envT 4->43 (1->100) | A |  |
| drift-kick combined-function body | sbend | Float64 | 3 | 128 | 8.16 px | 6.13 px | 6 px | 4 y | 1 z | 0.787 | d 4.52->0, envT 4->0 (1->100) | A |  |
| drift-kick combined-function body | sbend | Float32 | 3 | 128 | 6.53 x | 5.34 z | 6.5 x | 4 y | 1 z | 0.787 | d 6.19->0, envT 3->0 (1->100) | A |  |
| curved multipole, K0 at h/2 (the drift-kick body) | multipole | Float64 | 3 | 128 | 10.5 x | 9.79 x | 9 x | 2 y | 1 py | 0.764 | d 4.41->70.8, envT 3->20 (1->100) | A |  |
| curved multipole, K0 at h/2 (the drift-kick body) | multipole | Float32 | 3 | 128 | 8.36 x | 7.47 x | 7 x | 2.5 y | 1 py | 0.764 | d 3.82->113, envT 3->26 (1->100) | A |  |
| backlog: drift-kick body with faces and fint | sbend | Float64 | 3 | 128 | 11.9 x | 11.2 px | 9 x | 5 x | 1.34 x | 0.725 | d 5.49->195, envT 3->20 (1->100) | A |  |
| backlog: drift-kick body with faces and fint | sbend | Float32 | 3 | 128 | 11.3 x | 10.2 y | 10 x | 6 x | 1.34 x | 0.725 | d 5.65->172, envT 5->18 (1->100) | A |  |
