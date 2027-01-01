# TODO closure loop · delivery 4

The [delivered commit](https://github.com/xud929/Octopus.jl/commit/4282e8811732ff624a77333816a90288fb3280e9) passed
the local full CUDA gate on acnlinj4 and [CI 570](https://github.com/xud929/Octopus.jl/actions/runs/53202786592),
attempt 1. The original attended writer checked the upstream
tip and fast-forwarded main. This record follows the delivery.
The final record remains local for the next authorized batch.

## Transfer and verification

The reviewed queue held 3 completed tasks, 6 independent reviews and
6 successful cumulative check results. Each coordinator rechecked
the completed tasks on the assembled commit before releasing the writer.
The report links below point to the reviewed leads, reproductions,
controls and exclusions. A review interval describes the reader's
reported work. The receiving coordinator checked its own claim
against the launch reservation. The client hashes distinguish jobs
without disclosing private client names.

| Task | Result | Seconds from claim to release | Reviews |
|---|---|---:|---|
| OCT-RADIATION-METHOD | `bd71f8d8` | 2771.2 | [U1](audit_todo_radiation_method_2027_01_01_unit_reports/U1_report.md), [U2](audit_todo_radiation_method_2027_01_01_unit_reports/U2_report.md) |
| OCT-RNG-SIGNATURE | `d6967b43` | 1295.4 | [U3](audit_todo_rng_signature_2027_01_01_unit_reports/U3_report.md), [U4](audit_todo_rng_signature_2027_01_01_unit_reports/U4_report.md) |
| OCT-RADIATION-SIGMA-HINT | `3259e5fa` | 1420.8 | [U5](audit_todo_radiation_hint_2027_01_01_unit_reports/U5_report.md), [U6](audit_todo_radiation_hint_2027_01_01_unit_reports/U6_report.md) |

The frozen pool had four tasks. The last forecast returned no
successor. At release, 1,556 seconds remained before the reserve
against 2,280 required for OCT-SUITE-BINDINGS. The parent checked
the terminal queue and the restored backup. The first assembly
replay passed all three released tasks and then tried to open
the absent verifier of the deferred task. The corrected replay
checked the task keys against the three verified rows and one
explicit deferral. All three released tasks passed again on the
candidate with the previous delivery record. The deferred task
was never launched and earned no coverage.

Julia 1.12.4 on the RTX 4500 Ada, four threads, private first depot,
CUDA required. The gate ran from 2027-01-01T15:24:26-05:00 to
2027-01-01T16:31:39-05:00. All 30 files and 1118 units ran, each unit
exactly once. Worker assertions passed 212257 with one existing
`@elements` skip for the separately constructed line in
`test/suite/lattice_machine.jl`. Accounting passed 94/94.
The raw log and queue stay on the execution host. The JSON below
identifies the tree, command, log, jobs and report digests.

## CI evidence

The [observer](../guides/campaign.md#observe-a-push-across-handoffs)
checked the workflow job, six CPU shards, MPI launchers,
uploaded reports and the final join on the delivered SHA. The shards
recorded 203589 passing assertions and 194 broken or skipped assertions,
excluding their additional accounting rows. The join covered
1118 units in 30 files with none absent.
CI provides CPU coverage only.

The testsets and counts match [CI 569](todo_delivery_3_2027_01_01.md#ci-evidence),
including the additional GPU precision skip. They were read from
the six job logs and compared with each shard's accounting.

## Receipt

```json
{
  "batch": "016cbccd777e41d680af43057b79f6ba",
  "plan": "1445be25d383e6d5b5aea8f78017bdf426307ce56edad421e9d7589f59dd350f",
  "schedule": "14537ccac186114f3a9951d25da3902a480f2f1878315995f3829534d5bae90b",
  "start": 1798828837.1397135,
  "deadline": 1798854120.1397135,
  "reserve": 18000,
  "tasks": [
    "OCT-RADIATION-METHOD",
    "OCT-RNG-SIGNATURE",
    "OCT-RADIATION-SIGMA-HINT",
    "OCT-SUITE-BINDINGS"
  ],
  "rounds": [
    {
      "task": "OCT-RADIATION-METHOD",
      "base": "ce3a242c3f84a60eac04275ec0295ee3c4408cec",
      "head": "bd71f8d8a3e38c9a2ef189e2bdf2fd5752a48572",
      "attempt": "33c56e22f5a1421484f122c248ddce56",
      "client_hash": "1296544dc4eecad88b1c0c08f8b7e5156c46abb9b472ed060fc29332dd0be1bd",
      "claimed": 1798828916.9669049,
      "released": 1798831688.1944883,
      "checks": [
        {
          "task": "OCT-RADIATION-METHOD",
          "exit": 0,
          "sha256": "34b5dbd00596c1a7867087bc428479f1e4993e44816ba1f5166485b351a38b1d",
          "verdict": "OCT-RADIATION-METHOD verified"
        }
      ],
      "jobs": [
        {
          "assignment": "8092a07d49074698b08e64d7e471d071",
          "client_hash": "c4d3286564db42b1afd06c2a4f769909cd7664250dbff22dea873b2f54f02d9c",
          "report": "docs/history/audit_todo_radiation_method_2027_01_01_unit_reports/U1_report.md",
          "sha256": "eb79a5f4f9787434ca67d2bdbd5ece83f9d5da4f5750d2a6077751e6833a9d89",
          "sent": 1798828948.2954142,
          "received": 1798829272.1612918,
          "review_times": [
            1798828977,
            1798829082
          ]
        },
        {
          "assignment": "99475bf496154e0795e9d7adb7142382",
          "client_hash": "6aceb0072243afa3e98ac39da8f99b71a9a0648488fbe22077c04cb24246912b",
          "report": "docs/history/audit_todo_radiation_method_2027_01_01_unit_reports/U2_report.md",
          "sha256": "1a0a2ea8a995c9c91d807f924169a44e45392f67ccc8a1d9799057f522492106",
          "sent": 1798828975.8012912,
          "received": 1798829272.7729928,
          "review_times": [
            1798829005,
            1798829120
          ]
        }
      ]
    },
    {
      "task": "OCT-RNG-SIGNATURE",
      "base": "bd71f8d8a3e38c9a2ef189e2bdf2fd5752a48572",
      "head": "d6967b4391b387207be7d8f594f1a058fa4ea75a",
      "attempt": "0b8570d413c14a69874247bb8a86a580",
      "client_hash": "267a3402f22ccbee75cc51c34ccfd121db1abb0d17d64577bc0584c75cb6222c",
      "claimed": 1798831765.07521,
      "released": 1798833060.4420285,
      "checks": [
        {
          "task": "OCT-RADIATION-METHOD",
          "exit": 0,
          "sha256": "649c09956439a082b9b0cdb4f7f0890e39dd817eeab5662fc4e5a0fb39c9e1e8",
          "verdict": "OCT-RADIATION-METHOD verified"
        },
        {
          "task": "OCT-RNG-SIGNATURE",
          "exit": 0,
          "sha256": "11276df09b77989a99c3636b967d7e6a37304fbd9192b5dde15212cd81cd544b",
          "verdict": "OCT-RNG-SIGNATURE verified"
        }
      ],
      "jobs": [
        {
          "assignment": "125ace1ecaad473585a231c92ca5c631",
          "client_hash": "e3f27803d321a6e7000356bc7454a0c38bdc0c63e3b8cbb19a79ff0ee6247c7e",
          "report": "docs/history/audit_todo_rng_signature_2027_01_01_unit_reports/U3_report.md",
          "sha256": "6dd5d1b5e4ab724eb68df1e9d22f13f19414276048e83252893045d799954fcf",
          "sent": 1798831782.4509535,
          "received": 1798832057.905821,
          "review_times": [
            1798831815,
            1798831914
          ]
        },
        {
          "assignment": "c598718601604db2a4f2aa25c6b1782f",
          "client_hash": "2a2441317124f71f4bc8b7e3a794df8c60ec52329a469e30f8a888b3a0edbe27",
          "report": "docs/history/audit_todo_rng_signature_2027_01_01_unit_reports/U4_report.md",
          "sha256": "098bfba64b7382e93b572415afab5475c9962fa7aa0f147170869e74bc057a05",
          "sent": 1798831784.1748214,
          "received": 1798832058.2231934,
          "review_times": [
            1798831847,
            1798831891
          ]
        }
      ],
      "reservation": 1798831701.982568
    },
    {
      "task": "OCT-RADIATION-SIGMA-HINT",
      "base": "d6967b4391b387207be7d8f594f1a058fa4ea75a",
      "head": "3259e5fa41452cf9b007c32aa3bed79cdaf1b37a",
      "attempt": "e6fc2ff8365b4f9cb3ea59c452ba943d",
      "client_hash": "ef449019698dea9009855dbc33c6c72b50eaf0dae0341c37dc90bb641d7f47ae",
      "claimed": 1798833143.297423,
      "released": 1798834564.1299503,
      "checks": [
        {
          "task": "OCT-RADIATION-METHOD",
          "exit": 0,
          "sha256": "5fe897a36cfa147f223acbbaf663c758e0592b0d5a0e553d897c9240d528cbd9",
          "verdict": "OCT-RADIATION-METHOD verified"
        },
        {
          "task": "OCT-RNG-SIGNATURE",
          "exit": 0,
          "sha256": "c2af8c37c686f6849f7da4a0c5bd00daf8361e1baaa8a992a2562d27e44878fe",
          "verdict": "OCT-RNG-SIGNATURE verified"
        },
        {
          "task": "OCT-RADIATION-SIGMA-HINT",
          "exit": 0,
          "sha256": "1e69ec9710d259833590310d98227e285b354e22cca76cf39e68e2267783d37c",
          "verdict": "OCT-RADIATION-SIGMA-HINT verified"
        }
      ],
      "jobs": [
        {
          "assignment": "66ceb069fb0f45518d357dc2f4bba05a",
          "client_hash": "bec06caf17c07f6064ab697126ac3d92a39ac7e320dd65c3b6fcd54a6db35e41",
          "report": "docs/history/audit_todo_radiation_hint_2027_01_01_unit_reports/U5_report.md",
          "sha256": "52d554be35bc70293b71fbd94679dcd5a0c4276812ae4ffa0dfcbfce04476898",
          "sent": 1798833170.1902113,
          "received": 1798833478.11575,
          "review_times": [
            1798833203,
            1798833279
          ]
        },
        {
          "assignment": "5b86129b080f4b0092e06d8e655684c8",
          "client_hash": "95ab5bc4c8284bea041639c8265e8e2106e7a691a65c3640c13b3569930023cb",
          "report": "docs/history/audit_todo_radiation_hint_2027_01_01_unit_reports/U6_report.md",
          "sha256": "f905b714dcca695305fb1b78262aa165c9cd528c4b2545467756fd7ddd6a36b8",
          "sent": 1798833172.2602668,
          "received": 1798833478.4076452,
          "review_times": [
            1798833226,
            1798833327
          ]
        }
      ],
      "reservation": 1798833080.6166651
    }
  ],
  "failures": [],
  "local_gate": {
    "tree": "e4aab973770436808f4384560dc00385464fb3ce",
    "workers": 30,
    "units": 1118,
    "passed": 212257,
    "broken": 1,
    "accounting": 94,
    "cuda": true,
    "head": "4282e8811732ff624a77333816a90288fb3280e9",
    "start": "2027-01-01T15:24:26-05:00",
    "end": "2027-01-01T16:31:39-05:00",
    "sha256": "821ccd2db1726399cf30b8c2e3144fd1c42b655905d5441ed2dd9f126ecc1942",
    "args": "julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"parallel=8\"], julia_args=[\"--threads=4\"])'"
  },
  "ci": {
    "attempt": 1,
    "checks": {
      "harness": "passed",
      "join": "passed",
      "mpi": "passed",
      "shard-1": "passed",
      "shard-2": "passed",
      "shard-3": "passed",
      "shard-4": "passed",
      "shard-5": "passed",
      "shard-6": "passed"
    },
    "conclusion": "success",
    "details": {
      "harness": {
        "tests": [
          17,
          112
        ]
      },
      "join": {
        "files": 30,
        "suite": "bae850aac144cd249eb953910214b5235a9a951015bf4513b9c6efbfcc321a62",
        "units": 1118
      },
      "mpi": {
        "passed": [
          3085,
          16,
          10,
          25,
          12
        ],
        "shard": "shard-1"
      },
      "not_run": [],
      "shard-1": {
        "accounting": 7,
        "artifact": "18431337387",
        "broken": 0,
        "files": [
          "mpi.jl"
        ],
        "passed": 4346,
        "sha256": "26f83eeaca6eab32db358ae0c453976adfafc8985b2ca0d6373f62e49121c681",
        "units": 25,
        "workers": 1
      },
      "shard-2": {
        "accounting": 19,
        "artifact": "18429567231",
        "broken": 59,
        "files": [
          "elements_tracking.jl",
          "machine_composition.jl",
          "madx_translator.jl",
          "element_constructors.jl",
          "reference_preparation.jl"
        ],
        "passed": 15945,
        "sha256": "384c89da2ba7da7418a489bfc3f9ac3db209d82c0795ffdc2c78992ee6f11fab",
        "units": 272,
        "workers": 5
      },
      "shard-3": {
        "accounting": 22,
        "artifact": "18429072461",
        "broken": 14,
        "files": [
          "artifact_observers.jl",
          "madx_geometry.jl",
          "lattice_identity.jl",
          "emittance_interface.jl",
          "beam_reference.jl",
          "rounding_float64.jl"
        ],
        "passed": 9980,
        "sha256": "008ff99cedad90d9ac7440ea4a3084c1e0af5df2a19f078d178f40c70be5d0c4",
        "units": 125,
        "workers": 6
      },
      "shard-4": {
        "accounting": 22,
        "artifact": "18429312050",
        "broken": 26,
        "files": [
          "core.jl",
          "lattice_machine.jl",
          "turn_modulation.jl",
          "strong_beam_scales.jl",
          "madx_reference.jl",
          "task_selection.jl"
        ],
        "passed": 17490,
        "sha256": "6a0aa0f84dddc97ae95218af6d1dfdea1d4e6e699dda29cf3988c9692e87f2dc",
        "units": 275,
        "workers": 6
      },
      "shard-5": {
        "accounting": 22,
        "artifact": "18430012325",
        "broken": 28,
        "files": [
          "analysis_twiss.jl",
          "cuda.jl",
          "contracts_metadata.jl",
          "madx_ptc.jl",
          "large_lattice_execution.jl",
          "examples_validation.jl"
        ],
        "passed": 113777,
        "sha256": "3b7ec1cd37bfef78cbadfc38d78949c9744186f816d0ea41984ae647b950e6d3",
        "units": 202,
        "workers": 6
      },
      "shard-6": {
        "accounting": 22,
        "artifact": "18429548553",
        "broken": 67,
        "files": [
          "beam_core.jl",
          "strong_strong.jl",
          "madx_expressions.jl",
          "ptc_elements.jl",
          "cuda_validation.jl",
          "rounding_float32.jl"
        ],
        "passed": 42051,
        "sha256": "6e209bab5fe3d198328f414a05f8ab6811fa200b4c56668c01eeaf7778cb64c4",
        "units": 219,
        "workers": 6
      },
      "verdict": [
        "SHARD JOIN: green: 6 shards, 30 files, 1118 testset units, each exactly once, one suite, one set of settings"
      ]
    },
    "issues": {},
    "jobs": {
      "harness": 164753525376,
      "join": 164788432910,
      "shard-1": 164753525714,
      "shard-2": 164753525768,
      "shard-3": 164753525762,
      "shard-4": 164753525858,
      "shard-5": 164753525710,
      "shard-6": 164753525846
    },
    "logs": {
      "harness": "30417204848f588a7d4ead2b814b6df214d1bf39f877bd54247040eaed66f4ca",
      "join": "a11a193f2e5dc107a8100c6e9857251fadd9f18c9022897cfbed4f516834b75e",
      "shard-1": "e839257137c787e8514f77463c5d2b453040dc7ff41178dc26031cf2920230ad",
      "shard-2": "1b90bd17d59b9d7f413bc3ee5ed1c4db6a9ddca26470c89f22e51c43c50d3763",
      "shard-3": "4d344d96c6cc07dbe2c7045192d550581b99c99d8ec406344dcf74b0c6ca1e47",
      "shard-4": "9a39d9d94bbce74f440b55538722272ab08198084e98ed80c5cfc2c8e93e9dd0",
      "shard-5": "8cf64dc076fb475754bf9562687114f6aa4a57e03ac49eecedd9d03e76be7840",
      "shard-6": "2a23293fa465d359bcd4f782a3089be95bab0fe4e9711eb30bb5ebf36d80447d"
    },
    "number": 570,
    "run_id": 53202786592,
    "sha": "4282e8811732ff624a77333816a90288fb3280e9",
    "status": "completed",
    "verdict": "passed",
    "observation": "000011-060f97c58502b91ad2cf9c5ee95550e2aae21e607b2452b57a98d24c3950fd78.json",
    "started": "2027-01-01T21:32:07Z",
    "updated": "2027-01-01T23:06:29Z"
  }
}
```
