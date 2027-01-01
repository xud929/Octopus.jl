# TODO closure loop · delivery 1

The [delivered commit](https://github.com/xud929/Octopus.jl/commit/9ce676c172207c5ba755f674998d4694585a101d) passed
the local full CUDA gate on acnlinj4 and [CI 567](https://github.com/xud929/Octopus.jl/actions/runs/53094635893),
attempt 1. The original attended writer checked the upstream
tip and fast-forwarded main. This record follows the delivery.
Its own verification belongs to the next batch.

## Transfer and verification

The reviewed queue held 4 completed tasks, 8 independent reviews and
10 successful cumulative check results. Each coordinator rechecked
the completed tasks on the assembled commit before releasing the writer.
The report links below point to the reviewed leads, reproductions,
controls and exclusions. A review interval describes the reader's
reported work. The receiving coordinator checked its own claim
against the launch reservation. The client hashes distinguish jobs
without disclosing private client names.

| Task | Result | Seconds from claim to release | Reviews |
|---|---|---:|---|
| OCT-SHARD-HEADER | `a6190c5d` | 1175.3 | [U1](audit_todo_shard_header_2026_12_31_unit_reports/U1_report.md), [U2](audit_todo_shard_header_2026_12_31_unit_reports/U2_report.md) |
| OCT-MIGRATION-REPEATS | `4b713778` | 1117.0 | [U3](audit_todo_migration_repeats_2026_12_31_unit_reports/U3_report.md), [U4](audit_todo_migration_repeats_2026_12_31_unit_reports/U4_report.md) |
| OCT-MIGRATION-ARITY | `7a01c9d1` | 2700.9 | [U5](audit_todo_migration_arity_2026_12_31_unit_reports/U5_report.md), [U6](audit_todo_migration_arity_2026_12_31_unit_reports/U6_report.md) |
| OCT-FIXTURE-RANGE | `9ce676c1` | 3759.6 | [U7](audit_todo_fixture_range_2026_12_31_unit_reports/U7_report.md), [U8](audit_todo_fixture_range_2026_12_31_unit_reports/U8_report.md) |

The first batch also included the owner-requested
[scheduler change](audit_todo_schedule_2026_12_31.md) in `0b8ffc95`,
separate from the four original ledger closures. The five earlier local
Markdown commits and approval were included in the gate. The review
opened OCT-RNG-TYPED-GLOBAL and OCT-MIGRATION-FORMAT. A monitoring
interruption occurred during the gate. The process matched the original
receipt by host, boot, PID namespace, PID and start time. The same
run finished. There was no second gate or duplicate push.

Julia 1.12.4 on the RTX 4500 Ada, four threads, private first depot,
CUDA required. The gate ran from 2026-12-31T23:14:36-05:00 to
2027-01-01T00:28:31-05:00. All 30 files and 1109 units ran, each unit
exactly once. Worker assertions passed 211514 with one existing
`@elements` skip for the separately constructed line in
`test/suite/lattice_machine.jl`. Accounting passed 94/94.
The raw log and queue stay on the execution host. The JSON below
identifies the tree, command, log, jobs and report digests.

## CI evidence

The [observer](../guides/campaign.md#observe-a-push-across-handoffs)
checked the workflow job, six CPU shards, MPI launchers,
uploaded reports and the final join on the delivered SHA. The shards
recorded 202859 passing assertions and 193 broken or skipped assertions,
excluding their additional accounting rows. The join covered
1109 units in 30 files with none absent.
CI provides CPU coverage only.

The enclosing testsets and their skip counts match the
[CI 566 exclusion list](audit_deploy_delivery_2026_12_31.md#ci-exclusions) exactly.
The job identifiers below belong to this delivery.

## Receipt

```json
{
  "batch": "60ad040651f74fda8d8105d2f8e7dd2b",
  "plan": "ed42607a5d5b9817967a7bd8fcb5def9f7f34522c4325ec29a5c085811e2fdd6",
  "schedule": "f3841dccfde59cfbc0cdee40156d3e92fb02ceba843699c6f554c07dbd54acef",
  "start": 1798767866.4183612,
  "deadline": 1798854125.4183612,
  "reserve": 18000,
  "tasks": [
    "OCT-SHARD-HEADER",
    "OCT-MIGRATION-REPEATS",
    "OCT-MIGRATION-ARITY",
    "OCT-FIXTURE-RANGE"
  ],
  "rounds": [
    {
      "task": "OCT-SHARD-HEADER",
      "base": "7837e0303cf0353ddb4e5c802a7672e45cdc3b87",
      "head": "a6190c5d7e846eccff958ec71e17d72453e8f4c1",
      "attempt": "751af5a73f9d4057a5f3fec8d27d2092",
      "client_hash": "9d0575b68a9d3dcc0e92bdb186746f3737f75eba8bb79646cd281e1f3e374704",
      "claimed": 1798767867.260111,
      "released": 1798769042.5792248,
      "checks": [
        {
          "task": "OCT-SHARD-HEADER",
          "exit": 0,
          "sha256": "37990d82ae89ea4bf4e0a93ea0ee342772cc02bd3105fcb675a399b9f2a47306",
          "verdict": "OCT-SHARD-HEADER verified"
        }
      ],
      "jobs": [
        {
          "assignment": "a8aebafc58c64d66a3b79efa89442644",
          "client_hash": "f4e453b97d0cf68c1f5bed020f4661b2ce36050eca81572dbf3debf462e53893",
          "report": "docs/history/audit_todo_shard_header_2026_12_31_unit_reports/U1_report.md",
          "sha256": "dacde5355920a2fc665d028e352f48eb402f18649f7216651d15d6b3d5e8e283",
          "sent": 1798767870.2173107,
          "received": 1798768491.826276,
          "review_times": [
            1798767894,
            1798767941
          ]
        },
        {
          "assignment": "94b1a2da99fa4cdab32b98a1c1814b84",
          "client_hash": "a96fadcf839fe904afcbdc72d44d1a7be866d17a9f508e41fc3a7d202d94555e",
          "report": "docs/history/audit_todo_shard_header_2026_12_31_unit_reports/U2_report.md",
          "sha256": "17c476a823bde9540e5faeb49c49b4e5ddb855e05feef388e9ec06293cb726c6",
          "sent": 1798767872.2234433,
          "received": 1798768492.0768654,
          "review_times": [
            1798767911,
            1798768092
          ]
        }
      ]
    },
    {
      "task": "OCT-MIGRATION-REPEATS",
      "base": "a6190c5d7e846eccff958ec71e17d72453e8f4c1",
      "head": "4b71377831cc0c5fe5eeabf3495fa08edfb5a150",
      "attempt": "d59dfdac05f446e689dce2ef44a79364",
      "client_hash": "4f51af8da17a750d4d4dcace9618b56ef1c922fd111f68405de6576aa8e1c84c",
      "claimed": 1798769112.8675268,
      "released": 1798770229.9171517,
      "checks": [
        {
          "task": "OCT-SHARD-HEADER",
          "exit": 0,
          "sha256": "237bd90f35c5ec10ec020922825f3bda97c1c557d4ece3973c58fd90967d017b",
          "verdict": "OCT-SHARD-HEADER verified"
        },
        {
          "task": "OCT-MIGRATION-REPEATS",
          "exit": 0,
          "sha256": "373585223df3e064f2b491b62661b2d22f18b945d88bd91ddecaeb2c2320187e",
          "verdict": "OCT-MIGRATION-REPEATS verified"
        }
      ],
      "jobs": [
        {
          "assignment": "edf014b53ca24cecacb62b25514ed69a",
          "client_hash": "58363c944e2e159d7d6bbf759ea1b92512f7c7cba85ebdcd1de804439e5a15e9",
          "report": "docs/history/audit_todo_migration_repeats_2026_12_31_unit_reports/U3_report.md",
          "sha256": "242a95d0cbf3980e0acb2b877ada9175ef9d6950106e5ea5e3deaf75029ae41d",
          "sent": 1798769137.3025565,
          "received": 1798769363.0959187,
          "review_times": [
            1798769164,
            1798769211
          ]
        },
        {
          "assignment": "d0bccfe622114d4390b12c2cd1cc8b60",
          "client_hash": "5720f6361087469ee83d9407f8044aa452d4af8d32bd1851e3c080e9ee845696",
          "report": "docs/history/audit_todo_migration_repeats_2026_12_31_unit_reports/U4_report.md",
          "sha256": "185af93537f6586e76511c788419af45be7351971ec427b19bc2f1cefde99e3d",
          "sent": 1798769139.517182,
          "received": 1798769365.9527576,
          "review_times": [
            1798769188,
            1798769240
          ]
        }
      ],
      "reservation": 1798769043.263764
    },
    {
      "task": "OCT-MIGRATION-ARITY",
      "base": "4b71377831cc0c5fe5eeabf3495fa08edfb5a150",
      "head": "7a01c9d1451c0db5cc74fa4a088046d1e19554d6",
      "attempt": "78535b3e6eee4616a032d5dc20376cda",
      "client_hash": "afac4cd300e12798f6200dda3d1b02ebc7c5d7b138a27cea33611d620904b3b8",
      "claimed": 1798770286.1396496,
      "released": 1798772986.992976,
      "checks": [
        {
          "task": "OCT-SHARD-HEADER",
          "exit": 0,
          "sha256": "237bd90f35c5ec10ec020922825f3bda97c1c557d4ece3973c58fd90967d017b",
          "verdict": "OCT-SHARD-HEADER verified"
        },
        {
          "task": "OCT-MIGRATION-REPEATS",
          "exit": 0,
          "sha256": "373585223df3e064f2b491b62661b2d22f18b945d88bd91ddecaeb2c2320187e",
          "verdict": "OCT-MIGRATION-REPEATS verified"
        },
        {
          "task": "OCT-MIGRATION-ARITY",
          "exit": 0,
          "sha256": "ceb6e0976bd4e316b6ee689ffe950a1ca13509683b3aaeceb6535ba7a7f86caa",
          "verdict": "OCT-MIGRATION-ARITY verified"
        }
      ],
      "jobs": [
        {
          "assignment": "3e49b63925aa4308ac78eb8685ead960",
          "client_hash": "44adca4385bb313c0c70946403130e780bf209a71bf7f55b30759298f5709625",
          "report": "docs/history/audit_todo_migration_arity_2026_12_31_unit_reports/U5_report.md",
          "sha256": "eb69b05a9c2b3aff3d1ff3265435270053609ba8eb9f59b58bd21f7678bb3984",
          "sent": 1798770322.730324,
          "received": 1798770533.8327222,
          "review_times": [
            1798770350,
            1798770381
          ]
        },
        {
          "assignment": "4434da8d10a04f4090ec8eb07243bb10",
          "client_hash": "f4a658fe6a7624f5c95241613acc260c84f21e4f0e5888d0e02a258a0a330371",
          "report": "docs/history/audit_todo_migration_arity_2026_12_31_unit_reports/U6_report.md",
          "sha256": "394458457bb529e1e6e6b1b5b08cb461884207f50510980461166d75e7b6ef31",
          "sent": 1798770324.5664747,
          "received": 1798770534.1721077,
          "review_times": [
            1798770377,
            1798770444
          ]
        }
      ],
      "reservation": 1798770240.7545116
    },
    {
      "task": "OCT-FIXTURE-RANGE",
      "base": "7a01c9d1451c0db5cc74fa4a088046d1e19554d6",
      "head": "9ce676c172207c5ba755f674998d4694585a101d",
      "attempt": "c83d02e53a8a4fa0b7e510e30859d467",
      "client_hash": "e81d6bba2db9c0325080401f8f183fc735e458d067f1f487ea340cd715c9d7d0",
      "claimed": 1798773051.2182484,
      "released": 1798776810.8522885,
      "checks": [
        {
          "task": "OCT-SHARD-HEADER",
          "exit": 0,
          "sha256": "f4022713526d00fd4ae0e0bf9618c7a7693afbb1ab81dd553707d2a8041abd32",
          "verdict": "OCT-SHARD-HEADER verified"
        },
        {
          "task": "OCT-MIGRATION-REPEATS",
          "exit": 0,
          "sha256": "373585223df3e064f2b491b62661b2d22f18b945d88bd91ddecaeb2c2320187e",
          "verdict": "OCT-MIGRATION-REPEATS verified"
        },
        {
          "task": "OCT-MIGRATION-ARITY",
          "exit": 0,
          "sha256": "10b5fa107de601469ece55f9d1a4b0a8724ee3b6da84d0370c308143968c9bbc",
          "verdict": "OCT-MIGRATION-ARITY verified"
        },
        {
          "task": "OCT-FIXTURE-RANGE",
          "exit": 0,
          "sha256": "18299fad6f99278de80858de348dc07300e488022d3631cfb6ef68a22fff8c1f",
          "verdict": "OCT-FIXTURE-RANGE verified"
        }
      ],
      "jobs": [
        {
          "assignment": "90e00c3d98794fe2a3e0c299ea8dc255",
          "client_hash": "0fab17da9bdcf2e7c9e819f68311a67186c22c4ef334aa8f9177df21879af7e1",
          "report": "docs/history/audit_todo_fixture_range_2026_12_31_unit_reports/U7_report.md",
          "sha256": "5964a975c49b202b2758769753ce571b2aec607c19c04d82ba0497cc8d40199d",
          "sent": 1798773080.363364,
          "received": 1798773334.0221324,
          "review_times": [
            1798773109,
            1798773235
          ]
        },
        {
          "assignment": "26e64e254d284d6d8c4684fec9ce44f2",
          "client_hash": "512c1c9cfc957c041c2e2f1f5a4246371f1edf30ab25ad2e41bdcb5c895a1635",
          "report": "docs/history/audit_todo_fixture_range_2026_12_31_unit_reports/U8_report.md",
          "sha256": "c8690bb145650baa43df470443597cfbd951caaeb9146cc6037e701490b69148",
          "sent": 1798773082.049123,
          "received": 1798773336.2739284,
          "review_times": [
            1798773136,
            1798773238
          ]
        }
      ],
      "reservation": 1798772998.6887355
    }
  ],
  "failures": [],
  "local_gate": {
    "tree": "0ab31bfaff2bca7b675804c13f1b4725a1a7c6e4",
    "workers": 30,
    "units": 1109,
    "passed": 211514,
    "broken": 1,
    "accounting": 94,
    "cuda": true,
    "head": "9ce676c172207c5ba755f674998d4694585a101d",
    "start": "2026-12-31T23:14:36-05:00",
    "end": "2027-01-01T00:28:31-05:00",
    "sha256": "5fc96160dd42066d55bfdc112d85132358e4d826c89a383dddf5aa92655d738e",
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
        "suite": "43dee43f69e24565efeb211f35cb905bf2b908ca8bbc9bb55730a1bb188dfbd0",
        "units": 1109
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
        "artifact": "18388601976",
        "broken": 0,
        "files": [
          "mpi.jl"
        ],
        "passed": 4346,
        "sha256": "0bc739631ee3c6471277c3c4c2ba7479dd80bdc4954ed04533fb4e8be36708b9",
        "units": 25,
        "workers": 1
      },
      "shard-2": {
        "accounting": 19,
        "artifact": "18385452760",
        "broken": 59,
        "files": [
          "elements_tracking.jl",
          "machine_composition.jl",
          "madx_translator.jl",
          "element_constructors.jl",
          "reference_preparation.jl"
        ],
        "passed": 15865,
        "sha256": "69dda9cd01cc4af61625c961502ec4c800a18cd5a27cab1e23698897a830e682",
        "units": 271,
        "workers": 5
      },
      "shard-3": {
        "accounting": 22,
        "artifact": "18386091900",
        "broken": 14,
        "files": [
          "artifact_observers.jl",
          "madx_geometry.jl",
          "lattice_identity.jl",
          "emittance_interface.jl",
          "beam_reference.jl",
          "rounding_float64.jl"
        ],
        "passed": 9793,
        "sha256": "35dc77a7e3e9fabef4979756da158bb78cd02148c2627be39aa15f9fd4f58bb5",
        "units": 122,
        "workers": 6
      },
      "shard-4": {
        "accounting": 22,
        "artifact": "18386101308",
        "broken": 26,
        "files": [
          "core.jl",
          "lattice_machine.jl",
          "turn_modulation.jl",
          "strong_beam_scales.jl",
          "madx_reference.jl",
          "task_selection.jl"
        ],
        "passed": 17043,
        "sha256": "b4d33735a82b5ff2021a662532a29b526d7a3f48430b06bf4c9bf3fa29550be4",
        "units": 271,
        "workers": 6
      },
      "shard-5": {
        "accounting": 22,
        "artifact": "18385339469",
        "broken": 27,
        "files": [
          "analysis_twiss.jl",
          "cuda.jl",
          "contracts_metadata.jl",
          "madx_ptc.jl",
          "large_lattice_execution.jl",
          "examples_validation.jl"
        ],
        "passed": 113761,
        "sha256": "f9f3c006ce3a867a52428a8cc41d118aff6b517742650ea22b3fa9459ff8db37",
        "units": 201,
        "workers": 6
      },
      "shard-6": {
        "accounting": 22,
        "artifact": "18384664445",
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
        "sha256": "e0a8057f442989ad14b462d8a6b0d1948c2ef566e5522f60188a51d7cc3626ae",
        "units": 219,
        "workers": 6
      },
      "verdict": [
        "SHARD JOIN: green: 6 shards, 30 files, 1109 testset units, each exactly once, one suite, one set of settings"
      ]
    },
    "issues": {},
    "jobs": {
      "harness": 164413768534,
      "join": 164453799094,
      "shard-1": 164413768709,
      "shard-2": 164413768704,
      "shard-3": 164413768781,
      "shard-4": 164413768776,
      "shard-5": 164413768750,
      "shard-6": 164413768780
    },
    "logs": {
      "harness": "15fd2b5cf3718c58419594fd474b474d9a75a3d50acb5db5afc2fb7e628642e2",
      "join": "272e39946a2f5a016200eeb7e33fc1588c5b88f0ae72b7ef5d36a6037935e95c",
      "shard-1": "457bd0998b617ed81e9449990309593203c1e6aa23b342ab6475699a43e4329c",
      "shard-2": "77bb75d6ac6b0c25f353040f1a8accd675253b66fac48d20b218cf872669ce8d",
      "shard-3": "3160c6f7292948a896b465eb5b9df58cecbbb887bb7fd1b2e0792751d288374b",
      "shard-4": "a8da07b1c6f5a375d47d82914d231be84787b65e526dc8ea178866d907a671ce",
      "shard-5": "9d30eb3718262242def12a8833a6e80892b8b22f4b759f16e9df395a43f166d7",
      "shard-6": "549ef94ddd2819ea10dc6b40fe445995bca3f2f8eff3f3f25b6f89d719dbc463"
    },
    "number": 567,
    "run_id": 53094635893,
    "sha": "9ce676c172207c5ba755f674998d4694585a101d",
    "status": "completed",
    "verdict": "passed",
    "observation": "000014-505ed3404e654250efff0ec95be555568f00bffa29395b388f4ee5b0b67e7c0d.json",
    "started": "2027-01-01T05:29:05Z",
    "updated": "2027-01-01T07:33:45Z"
  }
}
```
