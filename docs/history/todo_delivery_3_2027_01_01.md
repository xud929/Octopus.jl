# TODO closure loop · delivery 3

The [delivered commit](https://github.com/xud929/Octopus.jl/commit/0e60388cced727579b7f2619f207fb525e11b149) passed
the local full CUDA gate on acnlinj4 and [CI 569](https://github.com/xud929/Octopus.jl/actions/runs/53182067157),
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
| 68.4 | `0006bb70` | 4178.9 | [U1](audit_todo_cuda_precision_preflight_2027_01_01_unit_reports/U1_report.md), [U2](audit_todo_cuda_precision_preflight_2027_01_01_unit_reports/U2_report.md) |
| 68.3 | `ba3097e7` | 2050.2 | [U3](audit_todo_float16_damping_2027_01_01_unit_reports/U3_report.md), [U4](audit_todo_float16_damping_2027_01_01_unit_reports/U4_report.md) |
| OCT-MIGRATION-COORDINATES | `8b3e54fa` | 1715.1 | [U5](audit_todo_migration_coordinates_2027_01_01_unit_reports/U5_report.md), [U6](audit_todo_migration_coordinates_2027_01_01_unit_reports/U6_report.md) |
| 60.4 | `3b5d98df` | 1776.5 | [U7](audit_todo_translator_dipole_2027_01_01_unit_reports/U7_report.md), [U8](audit_todo_translator_dipole_2027_01_01_unit_reports/U8_report.md) |

The first coordinator resumed its own thread and claim after
a client interruption. Its original Julia process was still active
and both reviews were registered. The same test finished with no
failed block. There was no replacement assignment or new ticket.
The three inherited rows and one earlier follow-up closed. The
next ledger review picked up radiation method admission and the
migration hint. The excitation range and frame precision questions
remain separate.

The two historical Gaussian timings flagged by the source digest
check still describe their [original sources](audit_todo_cuda_precision_preflight_2027_01_01.md).
The strong-beam diff added host admission checks, with no new
timing measurement or speed claim.

Julia 1.12.4 on the RTX 4500 Ada, four threads, private first depot,
CUDA required. The gate ran from 2027-01-01T12:31:29-05:00 to
2027-01-01T13:39:30-05:00. All 30 files and 1116 units ran, each unit
exactly once. Worker assertions passed 212077 with one existing
`@elements` skip for the separately constructed line in
`test/suite/lattice_machine.jl`. Accounting passed 94/94.
The raw log and queue stay on the execution host. The JSON below
identifies the tree, command, log, jobs and report digests.

## CI evidence

The [observer](../guides/campaign.md#observe-a-push-across-handoffs)
checked the workflow job, six CPU shards, MPI launchers,
uploaded reports and the final join on the delivered SHA. The shards
recorded 203409 passing assertions and 194 broken or skipped assertions,
excluding their additional accounting rows. The join covered
1116 units in 30 files with none absent.
CI provides CPU coverage only.

The [CI 566 exclusion list](audit_deploy_delivery_2026_12_31.md#ci-exclusions)
accounts for 193 of these assertions, matched by enclosing testset
and count. The additional skip is the GPU-only assertion in
`Bare CUDA tracking checks precision before device compilation or luminosity changes`.
The local CUDA gate ran all 29 assertions in that block.

## Receipt

```json
{
  "batch": "d6f4b556c6a9404f80efa3342832c429",
  "plan": "dced0e6d7228c3cb5add5f5d7f787ccd8f4fdc09944e4bacb7660558c064be2d",
  "schedule": "9e7e5f0ee17a82ca7dcc8e6364a50ee9cf2944ddccea4485ce47ca494b93c680",
  "start": 1798814160.0333314,
  "deadline": 1798854120.0333314,
  "reserve": 18000,
  "tasks": [
    "68.4",
    "68.3",
    "OCT-MIGRATION-COORDINATES",
    "60.4"
  ],
  "rounds": [
    {
      "task": "68.4",
      "base": "59c5f2f72a376f662d0cea48421b5bb5d8bdd0df",
      "head": "0006bb706e02de0d6200929845b9d810fbcfcc32",
      "attempt": "e6018364ed8546b79f416d3fef2fdabf",
      "client_hash": "809df93eaa7ebbf46873a781abaea0307acd2cb0e372b9d6239708e22799e29a",
      "claimed": 1798814222.2687922,
      "released": 1798818401.1407924,
      "checks": [
        {
          "task": "68.4",
          "exit": 0,
          "sha256": "ea79a70630e42c12db266a7b24804a9112323fcec05ec417dae91da5c1bb6765",
          "verdict": "68.4 verified"
        }
      ],
      "jobs": [
        {
          "assignment": "fd18126c7efa457b88603b09bf49f4df",
          "client_hash": "103902cd3ea9f5d62011fc2cff07ce15e22a67a010dae5ca5bed12f09b41656f",
          "report": "docs/history/audit_todo_cuda_precision_preflight_2027_01_01_unit_reports/U1_report.md",
          "sha256": "15cb73379342f0850f9c0d5652e4d48d6897a159097299398b66f5636a782a5d",
          "sent": 1798814252.6647882,
          "received": 1798814627.0049164,
          "review_times": [
            1798814280,
            1798814396
          ]
        },
        {
          "assignment": "9c4c935efa1942efbd2837ea14165abd",
          "client_hash": "712bdffb4d65cbcb39c5cabf2bb8efa1208944912ae681e2dbdf5975e221bdd8",
          "report": "docs/history/audit_todo_cuda_precision_preflight_2027_01_01_unit_reports/U2_report.md",
          "sha256": "43e835268d4c18420d8dc84d81d20eac1c3cd954f18950e4c0427f8e086e1e45",
          "sent": 1798814254.3185892,
          "received": 1798814627.4079752,
          "review_times": [
            1798814310,
            1798814458
          ]
        }
      ]
    },
    {
      "task": "68.3",
      "base": "0006bb706e02de0d6200929845b9d810fbcfcc32",
      "head": "ba3097e725c52963295a4dbda2a5ce83bc36cc9d",
      "attempt": "9f8480e13fb94082b50dd74f73cb27eb",
      "client_hash": "ee92c5c9e593594ab34bc7d499986236b6fe474ef862c944ef05c84ee154e561",
      "claimed": 1798818497.93349,
      "released": 1798820548.1436646,
      "checks": [
        {
          "task": "68.4",
          "exit": 0,
          "sha256": "1c940f82a36ccbd00983893e61d7a6decaddf277804325f5d8323df6e82ab786",
          "verdict": "68.4 verified"
        },
        {
          "task": "68.3",
          "exit": 0,
          "sha256": "532d1e7fe945dd2b303f011c2862022764e1e70a62dabf25434057a814b58aab",
          "verdict": "68.3 verified"
        }
      ],
      "jobs": [
        {
          "assignment": "6d9ee1721aaa4e02aec3d40774011c0e",
          "client_hash": "a60446fd486739f575eaccc0942096983907a54ab0a99d21067f55ef22ec6180",
          "report": "docs/history/audit_todo_float16_damping_2027_01_01_unit_reports/U3_report.md",
          "sha256": "db91d7b6cd9ee135a7855cec61cfa4749af2945baa1c91fad0a2dbcf2fc5ddfe",
          "sent": 1798818520.8864713,
          "received": 1798819095.8856099,
          "review_times": [
            1798818557,
            1798818744
          ]
        },
        {
          "assignment": "4c7cbd04536b40af9745781c82ea8846",
          "client_hash": "47c4ad618e23524d3c9cea36aeadb8a73b2fffbdfd2a8ad8120090341b9dfc7f",
          "report": "docs/history/audit_todo_float16_damping_2027_01_01_unit_reports/U4_report.md",
          "sha256": "cfeb60b49063333a0ea9aaca415d01412a12deccfb95dd6f27770cc4997707bd",
          "sent": 1798818522.9028354,
          "received": 1798819262.5402832,
          "review_times": [
            1798818581,
            1798819120
          ]
        }
      ],
      "reservation": 1798818420.7249165
    },
    {
      "task": "OCT-MIGRATION-COORDINATES",
      "base": "ba3097e725c52963295a4dbda2a5ce83bc36cc9d",
      "head": "8b3e54fa8f3e18a625572672a3be6d5f2b0b8d22",
      "attempt": "3cbfb649c9c74410bd029a43e6056b99",
      "client_hash": "abe6133197f2e510698226a3efe03d653b246e395cac90c5c472a062cf0db7da",
      "claimed": 1798820642.631967,
      "released": 1798822357.7308135,
      "checks": [
        {
          "task": "68.4",
          "exit": 0,
          "sha256": "556e26204019a4b296ce78301278939396db2d21e44f124708ac40789dba6c5c",
          "verdict": "68.4 verified"
        },
        {
          "task": "68.3",
          "exit": 0,
          "sha256": "f5f99b12dadf80cd326cf7cee36ec8c05f33d49e146f8c6c3ef713cc8fffc4d7",
          "verdict": "68.3 verified"
        },
        {
          "task": "OCT-MIGRATION-COORDINATES",
          "exit": 0,
          "sha256": "5cee126796a209f3dfbf2030e0966e1627b07267ec59db7682f676bccb1eb956",
          "verdict": "OCT-MIGRATION-COORDINATES verified"
        }
      ],
      "jobs": [
        {
          "assignment": "75a205455ccd4447bd06695b8f302315",
          "client_hash": "10e272e3c7593c426df49344a8ba024ac7d58505ad03b2e3d3a2e5b2b53823a5",
          "report": "docs/history/audit_todo_migration_coordinates_2027_01_01_unit_reports/U5_report.md",
          "sha256": "5c51f843f729f73cfa7331bdab8c701cfb17d918f345675e2aaed3d862654a66",
          "sent": 1798820681.4437146,
          "received": 1798820914.2261126,
          "review_times": [
            1798820715,
            1798820797
          ]
        },
        {
          "assignment": "f132f5676de5414683104485e6be6d68",
          "client_hash": "9ed3f8f90416e3a0bd291ff9968d0693cdb76f9f1a2980e226c8bc6b5d1705b9",
          "report": "docs/history/audit_todo_migration_coordinates_2027_01_01_unit_reports/U6_report.md",
          "sha256": "14a2b818207b7d2c1e9e05a5e465ab9f4df843e51645e5a77f57b15935f404e7",
          "sent": 1798820683.2947955,
          "received": 1798820967.0354724,
          "review_times": [
            1798820741,
            1798820811
          ]
        }
      ],
      "reservation": 1798820572.84507
    },
    {
      "task": "60.4",
      "base": "8b3e54fa8f3e18a625572672a3be6d5f2b0b8d22",
      "head": "3b5d98dfecc5fd99b0ca6bad0bbb39b8b7233f7f",
      "attempt": "901e7bb48cf24aac89449932cc408b39",
      "client_hash": "2425b409b1df2630b994e2cd6aac69c06f14210e6e7c48eba8754c3c71a1e0d9",
      "claimed": 1798822433.641943,
      "released": 1798824210.1710825,
      "checks": [
        {
          "task": "68.4",
          "exit": 0,
          "sha256": "8bc924782cf06bbf190b94a1df181a36d842fd08c5e6b550fed60dd7c406d12a",
          "verdict": "68.4 verified"
        },
        {
          "task": "68.3",
          "exit": 0,
          "sha256": "0ec099018625dd658e690f3d390764b79072779f28a9c18b5761d7892b314ed3",
          "verdict": "68.3 verified"
        },
        {
          "task": "OCT-MIGRATION-COORDINATES",
          "exit": 0,
          "sha256": "5cee126796a209f3dfbf2030e0966e1627b07267ec59db7682f676bccb1eb956",
          "verdict": "OCT-MIGRATION-COORDINATES verified"
        },
        {
          "task": "60.4",
          "exit": 0,
          "sha256": "2df6109917cc7ea081cac90982e90a387626e644e6f684083fe347980c5c56d1",
          "verdict": "60.4 verified"
        }
      ],
      "jobs": [
        {
          "assignment": "84e9e7ce540542a28687a00217a366ac",
          "client_hash": "904a6e4633aaa738bf2d1b66092c5e01e0ceb859a647d51146875a0ed145d35c",
          "report": "docs/history/audit_todo_translator_dipole_2027_01_01_unit_reports/U7_report.md",
          "sha256": "cd448afca8eda9129ab3f3124b678fecfab517bbf91e2ac19981fde6b5db70a3",
          "sent": 1798822487.1627378,
          "received": 1798822810.8247054,
          "review_times": [
            1798822521,
            1798822652
          ]
        },
        {
          "assignment": "5163bba05b7a4baeafc1fcb9ec11fe68",
          "client_hash": "e301fe4e8fec5fb253b8bdbae170c808b473ce5abd092228c0f4467968fb6cc0",
          "report": "docs/history/audit_todo_translator_dipole_2027_01_01_unit_reports/U8_report.md",
          "sha256": "52a401a92dc6002a7cdad9ef1af308f21131e6bdea425f803299267456507088",
          "sent": 1798822489.3807118,
          "received": 1798822944.9242294,
          "review_times": [
            1798822550,
            1798822810
          ]
        }
      ],
      "reservation": 1798822379.083712
    }
  ],
  "failures": [],
  "local_gate": {
    "tree": "66940e247b3e2045bf781c373f886ac27d7043b8",
    "workers": 30,
    "units": 1116,
    "passed": 212077,
    "broken": 1,
    "accounting": 94,
    "cuda": true,
    "head": "0e60388cced727579b7f2619f207fb525e11b149",
    "start": "2027-01-01T12:31:29-05:00",
    "end": "2027-01-01T13:39:30-05:00",
    "sha256": "859d0d4549b22cf94d760728eedbf00347879ea33cd2b1c36b940fdf978c8d9f",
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
        "suite": "80f5d7618fbc0caea620fe695f0598dd6bf5ceb96fe516d4712de007692cb908",
        "units": 1116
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
        "artifact": "18422690858",
        "broken": 0,
        "files": [
          "mpi.jl"
        ],
        "passed": 4346,
        "sha256": "fbbd025434c2c7e5386f47d9563e29ce4dbc0e69d59dd047b4ec1b645aa2e690",
        "units": 25,
        "workers": 1
      },
      "shard-2": {
        "accounting": 19,
        "artifact": "18419449879",
        "broken": 59,
        "files": [
          "elements_tracking.jl",
          "machine_composition.jl",
          "madx_translator.jl",
          "element_constructors.jl",
          "reference_preparation.jl"
        ],
        "passed": 15945,
        "sha256": "8ca4550f73182febc26086dab79dfa9de3552aeed9ada5a5754724a14305b9c9",
        "units": 272,
        "workers": 5
      },
      "shard-3": {
        "accounting": 22,
        "artifact": "18421450465",
        "broken": 14,
        "files": [
          "artifact_observers.jl",
          "madx_geometry.jl",
          "lattice_identity.jl",
          "emittance_interface.jl",
          "beam_reference.jl",
          "rounding_float64.jl"
        ],
        "passed": 9807,
        "sha256": "cef6a2dab57b214325a1eee821335047147b7cbd1abd5abde83ee2fb9081f9a9",
        "units": 123,
        "workers": 6
      },
      "shard-4": {
        "accounting": 22,
        "artifact": "18420449518",
        "broken": 26,
        "files": [
          "core.jl",
          "lattice_machine.jl",
          "turn_modulation.jl",
          "strong_beam_scales.jl",
          "madx_reference.jl",
          "task_selection.jl"
        ],
        "passed": 17483,
        "sha256": "ec4dd43c5996cae6dc10886d3a952f73c4a01052e300470724e365c2b12ad531",
        "units": 275,
        "workers": 6
      },
      "shard-5": {
        "accounting": 22,
        "artifact": "18421940134",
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
        "sha256": "3f8aba57f475cda64a64a03e3b310a5d6a2f3f7e9e1af3911974f3bbeea49975",
        "units": 202,
        "workers": 6
      },
      "shard-6": {
        "accounting": 22,
        "artifact": "18420483340",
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
        "sha256": "7c48d97a9da64c299640b8a0913894ada8c51d852d060c071ef1136a509e645e",
        "units": 219,
        "workers": 6
      },
      "verdict": [
        "SHARD JOIN: green: 6 shards, 30 files, 1116 testset units, each exactly once, one suite, one set of settings"
      ]
    },
    "issues": {},
    "jobs": {
      "harness": 164687846546,
      "join": 164716283709,
      "shard-1": 164687846644,
      "shard-2": 164687846633,
      "shard-3": 164687846641,
      "shard-4": 164687846502,
      "shard-5": 164687846599,
      "shard-6": 164687846263
    },
    "logs": {
      "harness": "e43e5768d040c43a06ae3ec9371fb21dda2850baa8ea4c2dec9f2aeebec427bd",
      "join": "8e776431b60f9332444645baa7972cdc419fe5e84b311a26491b2939ebf0b28d",
      "shard-1": "3ae8a2a37c5358b6458bf673786c3fa3ddcc788672d83e9078bed2f3146b46bd",
      "shard-2": "618d20becdec500c11afdb1f8ee1a57656fd5674b245a2e31311aff12fa92975",
      "shard-3": "053d67410ea9d397f8a0acba701d5bb5b3ad5d97922719f8e3773ae91720dc3c",
      "shard-4": "3be3b55470dc350aa2429e24174ca2a04ebe2d26963be104cdd07b59657da19e",
      "shard-5": "12c4ec3043f01e9cbbc0176e4a473cdcabee69ca60c48c6c4a5924843c3f1cc8",
      "shard-6": "2737c29601e69970667d2560cff6b552c43873e8624b9871884cc2e629603301"
    },
    "number": 569,
    "run_id": 53182067157,
    "sha": "0e60388cced727579b7f2619f207fb525e11b149",
    "status": "completed",
    "verdict": "passed",
    "observation": "000010-0e18958dd1a41e79de84e7d979f03767dc502601d26f23e472734eab0a484851.json",
    "started": "2027-01-01T18:39:58Z",
    "updated": "2027-01-01T19:55:10Z"
  }
}
```
