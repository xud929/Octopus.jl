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
| drift-kick body, integrator order 4 | sbend | Float64 | 3 | 32768 | 11.6 x | 9.12 px | 8 x | 7 x | 1.32 x | 2.27 | d 4.52->203, envT 3->56 (1->100) | A |  |
| drift-kick body, integrator order 4 | sbend | Float32 | 3 | 32768 | 16.9 x | 11.2 px | 13 x | 7 px | 1.32 x | 2.27 | d 5.58->224, envT 4->43 (1->100) | A |  |
| drift-kick combined-function body | sbend | Float64 | 3 | 128 | 8.16 px | 6.13 px | 6 px | 4 y | 1 z | 0.787 | d 4.52->0, envT 4->0 (1->100) | A |  |
| drift-kick combined-function body | sbend | Float32 | 3 | 128 | 6.53 x | 5.34 z | 6.5 x | 4 y | 1 z | 0.787 | d 6.19->0, envT 3->0 (1->100) | A |  |
| curved multipole, K0 at h/2 (the drift-kick body) | multipole | Float64 | 3 | 128 | 10.5 x | 9.79 x | 9 x | 2 y | 1 py | 0.764 | d 4.41->70.8, envT 3->20 (1->100) | A |  |
| curved multipole, K0 at h/2 (the drift-kick body) | multipole | Float32 | 3 | 128 | 8.36 x | 7.47 x | 7 x | 2.5 y | 1 py | 0.764 | d 3.82->113, envT 3->26 (1->100) | A |  |
| drift-kick body under Forest-Ruth, k1 1.0, nst 3 (R1-2) | sbend | Float64 | 3 | 32768 | 442 px | 382 px | 356 px | 353 px | 1.41 y | 1.75 | d 112->0, envT 64->0 (1->100) | B | B: px 442 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 0.969) |
| drift-kick body under Forest-Ruth, k1 1.0, nst 3 (R1-2) | sbend | Float32 | 3 | 32768 | 506 px | 486 px | 407 px | 352 px | 1.41 y | 1.75 | d 192->0, envT 105->0 (1->100) | B | B: px 506 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 0.969) |
| drift-kick body under Forest-Ruth, k1 0.3, nst 3 | sbend | Float64 | 3 | 32768 | 50.8 px | 46.3 px | 26.5 px | 27.9 px | 1 px | 2.31 | d 59.8->0, envT 24.5->0 (1->100) | A |  |
| drift-kick body under Forest-Ruth, k1 0.3, nst 3 | sbend | Float32 | 3 | 32768 | 104 x | 89.8 px | 31 px | 26 px | 1 px | 2.31 | d 104->0, envT 28->0 (1->100) | B | B: x 104 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 0.846) |
| drift-kick body under Forest-Ruth, k1 3, nst 6, at the 1.2 rad per pass edge (the grid's worst) | sbend | Float64 | 3 | 32768 | 5055 px | 4401 px | 3914 px | 3748 px | 1.31 py | 2.42 | d 102->0, envT 48->0 (1->100) | B | B: px 5055 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 0.67) |
| drift-kick body under Forest-Ruth, k1 3, nst 6, at the 1.2 rad per pass edge (the grid's worst) | sbend | Float32 | 3 | 32768 | 5247 px | 4497 px | 4627 px | 3489 px | 1.31 py | 2.42 | d 149->0, envT 50->0 (1->100) | B | B: px 5247 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 0.67) |
| drift-kick pure dipole under Forest-Ruth, 0.6 rad per step, at the 1.2 rad per pass edge | sbend | Float64 | 3 | 32768 | 145 z | 140 z | 152 z | 62 z | 1 pz | 1.79 | d 17.3->0, envT 7->0 (1->100) | B | B: z 145 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 0.276) |
| drift-kick pure dipole under Forest-Ruth, 0.6 rad per step, at the 1.2 rad per pass edge | sbend | Float32 | 3 | 32768 | 203 z | 175 z | 142 z | 154 z | 1 pz | 1.79 | d 17.7->0, envT 11->0 (1->100) | B | B: z 203 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 0.276) |
| drift-kick pure dipole under Forest-Ruth, beyond the 1.2 rad per pass edge | sbend | Float64 | 3 | 65536 | 225 z | 196 z | 142 z | 80 z | 1 pz | 1.55 | d 16.2->0, envT 7->0 (1->100) | B | class unmeasured; B: z 225 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 0.276) |
| drift-kick pure dipole under Forest-Ruth, beyond the 1.2 rad per pass edge | sbend | Float32 | 3 | - | 276 z | 282 z | 148 z | 160 z | 1 pz | 1.55 | d 21.1->0, envT 9->0 (1->100) | B | class unmeasured; B: z 282 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 0.276) |
| drift-kick body under Forest-Ruth, its design term at the 0.25 rad per step edge | sbend | Float64 | 3 | 32768 | 39.6 px | 36.9 px | 51 px | 33 px | 1 pz | 1.51 | d 14.7->0, envT 9->0 (1->100) | A |  |
| drift-kick body under Forest-Ruth, its design term at the 0.25 rad per step edge | sbend | Float32 | 3 | 32768 | 55.6 px | 55.6 px | 44 px | 32 px | 1 pz | 1.51 | d 22.3->0, envT 7->0 (1->100) | A |  |
| drift-kick body under Forest-Ruth, its design term beyond the 0.25 rad per step edge | sbend | Float64 | 3 | 65536 | 39.8 px | 35 px | 47 px | 40 px | 1 pz | 1.49 | d 15.1->0, envT 5->0 (1->100) | A | class unmeasured |
| drift-kick body under Forest-Ruth, its design term beyond the 0.25 rad per step edge | sbend | Float32 | 3 | - | 50.1 px | 51.1 px | 48 px | 25 px | 1 pz | 1.49 | d 19.7->0, envT 4->0 (1->100) | A | class unmeasured |
| drift-kick body under Forest-Ruth, its step focusing at the edge 1 | sbend | Float64 | 3 | 32768 | 125 px | 114 px | 112 px | 80 px | 1.19 y | 0.926 | d 30.1->0, envT 11->0 (1->100) | B | B: px 125 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 0.0426) |
| drift-kick body under Forest-Ruth, its step focusing at the edge 1 | sbend | Float32 | 3 | 32768 | 130 px | 106 px | 124 px | 112 px | 1.19 y | 0.926 | d 27.7->0, envT 15->0 (1->100) | B | B: px 130 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 0.0426) |
| drift-kick body under Forest-Ruth, its step focusing beyond the edge 1 | sbend | Float64 | 3 | 65536 | 108 px | 111 px | 131 px | 64 px | 1.19 y | 0.74 | d 31.8->0, envT 14->0 (1->100) | B | class unmeasured; B: px 111 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 0.0426) |
| drift-kick body under Forest-Ruth, its step focusing beyond the edge 1 | sbend | Float32 | 3 | - | 124 px | 140 px | 113 px | 80 px | 1.19 y | 0.74 | d 29.5->0, envT 10->0 (1->100) | B | class unmeasured; B: px 140 ulps of scale from exact against C_A max(envX, 1) = 64 (envX 0.0426) |
| backlog: drift-kick body with faces and fint | sbend | Float64 | 3 | 128 | 11.9 x | 11.2 px | 9 x | 5 x | 1.34 x | 0.725 | d 5.49->195, envT 3->20 (1->100) | A |  |
| backlog: drift-kick body with faces and fint | sbend | Float32 | 3 | 128 | 11.3 x | 10.2 y | 10 x | 6 x | 1.34 x | 0.725 | d 5.65->172, envT 5->18 (1->100) | A |  |
