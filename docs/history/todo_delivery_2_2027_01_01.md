# TODO closure loop · delivery 2

The [delivered commit](https://github.com/xud929/Octopus.jl/commit/24a168d4b47df71379c1892632fc3bf5897a51b4) passed
the local full CUDA gate on acnlinj4 and [CI 568](https://github.com/xud929/Octopus.jl/actions/runs/53152622029),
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
| 71.3 | `27c0d203` | 2364.8 | [U1](audit_todo_magnet_strengths_2027_01_01_unit_reports/U1_report.md), [U2](audit_todo_magnet_strengths_2027_01_01_unit_reports/U2_report.md) |
| 71.6 | `b299ecb8` | 3679.0 | [U3](audit_todo_dual_cavities_2027_01_01_unit_reports/U3_report.md), [U4](audit_todo_dual_cavities_2027_01_01_unit_reports/U4_report.md) |
| OCT-RNG-TYPED-GLOBAL | `f8f83b40` | 1659.2 | [U5](audit_todo_typed_rng_2027_01_01_unit_reports/U5_report.md), [U6](audit_todo_typed_rng_2027_01_01_unit_reports/U6_report.md) |
| OCT-MIGRATION-FORMAT | `9fbebd21` | 3047.0 | [U7](audit_todo_migration_format_2027_01_01_unit_reports/U7_report.md), [U8](audit_todo_migration_format_2027_01_01_unit_reports/U8_report.md) |

The queue released the last writer at `9fbebd21`. The attended
coordinator added the [first delivery record](todo_delivery_1_2027_01_01.md),
its index entry and the handoff update. All four predicates passed
again on the assembled candidate. When the monitor resumed it found
the completed gate receipt. The original queue correctly refused a
different checkout tip. The restored queue, reports and verifier logs
matched the release commit in a separate clean checkout. The gate
covered its documentation child `24a168d4`. No job was repeated.

The two inherited tasks and the two findings from delivery 1 closed.
Separate follow-ups concern dual coordinates in beam factors,
dual fields in a reference chain, method argument types, typed
suite bindings and the particle counts in migration records.

Julia 1.12.4 on the RTX 4500 Ada, four threads, private first depot,
CUDA required. The gate ran from 2027-01-01T03:43:19-05:00 to
2027-01-01T04:56:36-05:00. All 30 files and 1113 units ran, each unit
exactly once. Worker assertions passed 211954 with one existing
`@elements` skip for the separately constructed line in
`test/suite/lattice_machine.jl`. Accounting passed 94/94.
The raw log and queue stay on the execution host. The JSON below
identifies the tree, command, log, jobs and report digests.

## CI evidence

The [observer](../guides/campaign.md#observe-a-push-across-handoffs)
checked the workflow job, six CPU shards, MPI launchers,
uploaded reports and the final join on the delivered SHA. The shards
recorded 203299 passing assertions and 193 broken or skipped assertions,
excluding their additional accounting rows. The join covered
1113 units in 30 files with none absent.
CI provides CPU coverage only.

The enclosing testsets and their skip counts match the
[CI 566 exclusion list](audit_deploy_delivery_2026_12_31.md#ci-exclusions) exactly.
The job identifiers below belong to this delivery.

## Receipt

```json
{
  "batch": "24fe436e29c949088dcfba26e87dc967",
  "plan": "6ffe601e04a37a7d98422b114cdd7d1f08a5944b70f6aa1ee5b14af9b79c0831",
  "schedule": "5e6bb9d25774bd4eaa78ec8e1df29b09a52eaa608095c6e4cf38d24a66ad33b0",
  "start": 1798781421.8917804,
  "deadline": 1798854119.8917804,
  "reserve": 18000,
  "tasks": [
    "71.3",
    "71.6",
    "OCT-RNG-TYPED-GLOBAL",
    "OCT-MIGRATION-FORMAT"
  ],
  "rounds": [
    {
      "task": "71.3",
      "base": "442414bce41ba36edb250eaa6cc06a4ff4754375",
      "head": "27c0d20356d9682e59feadc662cc32604487770b",
      "attempt": "95dcd2dac8a84642af71978b9d63673d",
      "client_hash": "746c53d4f2469cb47897e15adb8423d9b3e6036f75cbad5498b9667d0a303bed",
      "claimed": 1798781503.22277,
      "released": 1798783868.0257745,
      "checks": [
        {
          "task": "71.3",
          "exit": 0,
          "sha256": "8202b338b464d078d741bf8f1bfb4387049344b041d4bbfe91d6727b2c2c8e77",
          "verdict": "71.3 verified"
        }
      ],
      "jobs": [
        {
          "assignment": "04564aba0db144649f6d03d8de096be1",
          "client_hash": "b6c2da506440027c77607320057165734497eccbeb7896a47ab83f4b7dbabd47",
          "report": "docs/history/audit_todo_magnet_strengths_2027_01_01_unit_reports/U1_report.md",
          "sha256": "7d3f50900bbde921a56dac74f9f03c83f131219d07ec49fa85ecc17a7016fc46",
          "sent": 1798781520.3923736,
          "received": 1798781803.7244592,
          "review_times": [
            1798781546,
            1798781648
          ]
        },
        {
          "assignment": "0201f07bf1e444839cc40dcbbdb5b494",
          "client_hash": "23810468e873c331b10fadb00b9957519da77409f5a35369506e9a2e95f37a38",
          "report": "docs/history/audit_todo_magnet_strengths_2027_01_01_unit_reports/U2_report.md",
          "sha256": "666eb0ebfcc77ce1857f0900184f58e4e42ecae47d9720cbf6b296c39cc2a20f",
          "sent": 1798781547.4896681,
          "received": 1798781804.5394037,
          "review_times": [
            1798781574,
            1798781712
          ]
        }
      ]
    },
    {
      "task": "71.6",
      "base": "27c0d20356d9682e59feadc662cc32604487770b",
      "head": "b299ecb86e26d072857bf493cebff44e3909adb3",
      "attempt": "a4d7b2b915004753becc3fdd9767a531",
      "client_hash": "5410fc7a984b5f5e632c4ca7bf63f18b711d079a0ced080bc3a1a56fdb939371",
      "claimed": 1798783954.190148,
      "released": 1798787633.1910067,
      "checks": [
        {
          "task": "71.3",
          "exit": 0,
          "sha256": "2a4ea242c23435fdde87b3423a81c70404181005e3f7c11c6f3d35d651ea9591",
          "verdict": "71.3 verified"
        },
        {
          "task": "71.6",
          "exit": 0,
          "sha256": "e7ca93c0ec10e4eb0b1cc34df9597933f962a726560d19b8116c75a42a913c11",
          "verdict": "71.6 verified"
        }
      ],
      "jobs": [
        {
          "assignment": "5b78f7137c384cd985eb742e7550f82d",
          "client_hash": "232e8f6a8547ecfa3935349d08e01cb8d83fdc8545e57628c5a4d27d52b43ccd",
          "report": "docs/history/audit_todo_dual_cavities_2027_01_01_unit_reports/U3_report.md",
          "sha256": "f4026e3872c15392cdc27ebb2a41ec365d8c6e147747f2ccc4b0ed0d0ef9b208",
          "sent": 1798783979.435402,
          "received": 1798784444.8428547,
          "review_times": [
            1798784007,
            1798784385
          ]
        },
        {
          "assignment": "3f9e840e5b164e0c96f106eb8682a1f1",
          "client_hash": "4bc6f7537d34784ecd23e682239c025b600c0b5ce7599ebdda03b80f11c20383",
          "report": "docs/history/audit_todo_dual_cavities_2027_01_01_unit_reports/U4_report.md",
          "sha256": "3c5374982e260c2a593edbfa8e50d45e418a0abbfbc836ce523ee0ccae449fdd",
          "sent": 1798784006.713286,
          "received": 1798784530.9253547,
          "review_times": [
            1798784043,
            1798784450
          ]
        }
      ],
      "reservation": 1798783879.3621514
    },
    {
      "task": "OCT-RNG-TYPED-GLOBAL",
      "base": "b299ecb86e26d072857bf493cebff44e3909adb3",
      "head": "f8f83b40db29d1ae9ed4e8ae9babd3f999959bf7",
      "attempt": "b54ac4918edb4cb1a595edd79830be8d",
      "client_hash": "051f76a522656ea7c3c1b212cdd9d08e575ebf68f7865770fcd4bc960fed2054",
      "claimed": 1798787713.872309,
      "released": 1798789373.1171393,
      "checks": [
        {
          "task": "71.3",
          "exit": 0,
          "sha256": "bc70a4d914881eb6546c7531d68d4073ab239cc2ab30ad377dc0ee914b0c34a4",
          "verdict": "71.3 verified"
        },
        {
          "task": "71.6",
          "exit": 0,
          "sha256": "1b1032ef348a54c6e9616a084d8e0441197a737f746e2152ea2b9575bac9adb4",
          "verdict": "71.6 verified"
        },
        {
          "task": "OCT-RNG-TYPED-GLOBAL",
          "exit": 0,
          "sha256": "97b18f25ae6bc2d18f530dd934f042451cdd722b081a9a0539349c4aa7ff3c17",
          "verdict": "OCT-RNG-TYPED-GLOBAL verified"
        }
      ],
      "jobs": [
        {
          "assignment": "3e9c1950d20840e9b04c0baf9725998f",
          "client_hash": "bc06c1de0e91c5f55db53c430109da4ec387852610935ce57deb36cefbcb9436",
          "report": "docs/history/audit_todo_typed_rng_2027_01_01_unit_reports/U5_report.md",
          "sha256": "0bb5ef2674ed6701d638df01ced5b21a936bf2fd003ca7ef8591fa69cdf3ea50",
          "sent": 1798787744.1333861,
          "received": 1798787978.0108457,
          "review_times": [
            1798787772,
            1798787824
          ]
        },
        {
          "assignment": "218d8daf9b104538bb52ecdcf0eca273",
          "client_hash": "f9d33bccff3f741fc549ce8f4a1fea0878b031e3b2318d0511f27d7d0b323f1d",
          "report": "docs/history/audit_todo_typed_rng_2027_01_01_unit_reports/U6_report.md",
          "sha256": "46875605f447b0f071a5adead3a3b8a448ac20a6ce0845092acb5db6233a944c",
          "sent": 1798787746.2986093,
          "received": 1798787978.736654,
          "review_times": [
            1798787797,
            1798787881
          ]
        }
      ],
      "reservation": 1798787654.01318
    },
    {
      "task": "OCT-MIGRATION-FORMAT",
      "base": "f8f83b40db29d1ae9ed4e8ae9babd3f999959bf7",
      "head": "9fbebd21597d302c783dc55224a38d65e21a0ac1",
      "attempt": "d8628d4ba12a44adb7c299227c3f0684",
      "client_hash": "bfb4ef40521edb77e884918c9748206533476c5cda9122fd773cfaa012b04244",
      "claimed": 1798789441.8829572,
      "released": 1798792488.8869593,
      "checks": [
        {
          "task": "71.3",
          "exit": 0,
          "sha256": "e9fbe6caaff1276c11909a949628a81e4e3efae04a9335370de0ba05cd85512e",
          "verdict": "71.3 verified"
        },
        {
          "task": "71.6",
          "exit": 0,
          "sha256": "b39723552eaf7f73a5ce7f3da824b915d1197788597e4c8191fd11ef1533c051",
          "verdict": "71.6 verified"
        },
        {
          "task": "OCT-RNG-TYPED-GLOBAL",
          "exit": 0,
          "sha256": "97b18f25ae6bc2d18f530dd934f042451cdd722b081a9a0539349c4aa7ff3c17",
          "verdict": "OCT-RNG-TYPED-GLOBAL verified"
        },
        {
          "task": "OCT-MIGRATION-FORMAT",
          "exit": 0,
          "sha256": "888ed7940abe84430bf9db58352b8314842d3184ef9043f5cdd80b0a45b3e3e1",
          "verdict": "OCT-MIGRATION-FORMAT verified"
        }
      ],
      "jobs": [
        {
          "assignment": "cb8f77a2578a4705b0ff23ca257c9c36",
          "client_hash": "a463261c84b22d55b90cef2cc8649139fa7e6a402a3c9771385c1aebaf56ea9e",
          "report": "docs/history/audit_todo_migration_format_2027_01_01_unit_reports/U7_report.md",
          "sha256": "2df6ac3dae95c43e461fdff9f2464cba4b76822b0c7dec16148448e86035588f",
          "sent": 1798789474.1876059,
          "received": 1798789692.486371,
          "review_times": [
            1798789502,
            1798789557
          ]
        },
        {
          "assignment": "dec1737cd5de478aa9b6a8e48369182f",
          "client_hash": "34d0b62bc5281f586f0bbba87fbdad49aea09d5f2473cd136600e5edca06c665",
          "report": "docs/history/audit_todo_migration_format_2027_01_01_unit_reports/U8_report.md",
          "sha256": "11ad7b2d44bd5aa8740b5237525d30d055eaf558870f2025361ec0ae00d210ce",
          "sent": 1798789476.3734446,
          "received": 1798789693.259398,
          "review_times": [
            1798789524,
            1798789593
          ]
        }
      ],
      "reservation": 1798789391.9084733
    }
  ],
  "failures": [],
  "local_gate": {
    "tree": "ec2df039f53b5267ab7f02ca8b7e18c15d5810ab",
    "workers": 30,
    "units": 1113,
    "passed": 211954,
    "broken": 1,
    "accounting": 94,
    "cuda": true,
    "head": "24a168d4b47df71379c1892632fc3bf5897a51b4",
    "start": "2027-01-01T03:43:19-05:00",
    "end": "2027-01-01T04:56:36-05:00",
    "sha256": "111087d1b8114a4bc6388ae37805278fe204e9ee2dd601817dd4ea0124a57982",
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
        "suite": "704667f3dee1229c900ba932da15fe6f86c888d90e233014576d12677c9ebc6d",
        "units": 1113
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
        "artifact": "18410816033",
        "broken": 0,
        "files": [
          "mpi.jl"
        ],
        "passed": 4346,
        "sha256": "0c63247aafe0c698b9b42418d38606ed1b4d08207151d49c6a0955540b278fa0",
        "units": 25,
        "workers": 1
      },
      "shard-2": {
        "accounting": 19,
        "artifact": "18407654712",
        "broken": 59,
        "files": [
          "elements_tracking.jl",
          "machine_composition.jl",
          "madx_translator.jl",
          "element_constructors.jl",
          "reference_preparation.jl"
        ],
        "passed": 15865,
        "sha256": "17d83c8151a7d8622094873a0f7e618aa08107ca51855d06155ef64d239f3ba9",
        "units": 271,
        "workers": 5
      },
      "shard-3": {
        "accounting": 22,
        "artifact": "18407939860",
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
        "sha256": "da3f37cdde6887c6c4a6794c644250e79f7a7702cda96e3c3b2fc802f191afff",
        "units": 122,
        "workers": 6
      },
      "shard-4": {
        "accounting": 22,
        "artifact": "18411500455",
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
        "sha256": "60b14ea32b36edcfd6761c7f308b3b930b5f6b8bebc25a64fd1813a8a92f7308",
        "units": 275,
        "workers": 6
      },
      "shard-5": {
        "accounting": 22,
        "artifact": "18408789836",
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
        "sha256": "ccfb81d36356e7bd23400067cd460f9cbc7d4e4942038486cb19e0b4bd92de23",
        "units": 201,
        "workers": 6
      },
      "shard-6": {
        "accounting": 22,
        "artifact": "18410586820",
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
        "sha256": "a2edc7b6c26b1495717cf6fc571c481e9901766490d2b581d00ddd1118dc3886",
        "units": 219,
        "workers": 6
      },
      "verdict": [
        "SHARD JOIN: green: 6 shards, 30 files, 1113 testset units, each exactly once, one suite, one set of settings"
      ]
    },
    "issues": {},
    "jobs": {
      "harness": 164595020545,
      "join": 164625945003,
      "shard-1": 164595020076,
      "shard-2": 164595020392,
      "shard-3": 164595020526,
      "shard-4": 164595020402,
      "shard-5": 164595020345,
      "shard-6": 164595020441
    },
    "logs": {
      "harness": "a657bc04e61a5a41b479a610d8777b0536f7a350c50ec2ab242e282ebebbc2c5",
      "join": "466562af12407168207fad9d253f50dffc4856fef305df67d1a1ecb2169b6212",
      "shard-1": "3ddf4cfc33416ab5bc1e6a83e4de96af709e944e6dee55b4feae5df1fe3610dd",
      "shard-2": "fbc17a62cde4647c6931622ee640bf9c762f7b40db11801c00988d724326e8cd",
      "shard-3": "f1ada7cbf43bbd3092aa601e689bf1bc4b909616468009aae854409eaab29cfe",
      "shard-4": "6493a0bad574e207610770538cd3bfc21dac3c23fe4e4ceef159ef4cc36d8909",
      "shard-5": "026aa84beb56626aebc5b6192e19cab9d983a146142db09d6057350d66c9a100",
      "shard-6": "24079ac8c848e91254eff48d2ecc82c409bc0bf0632d3306c5a3e74f7aad4bb4"
    },
    "number": 568,
    "run_id": 53152622029,
    "sha": "24a168d4b47df71379c1892632fc3bf5897a51b4",
    "status": "completed",
    "verdict": "passed",
    "observation": "000012-6e5e84f996547972898d3432518a6d82a16b1363a9c7aa5a0900f7016ce0b3cc.json",
    "started": "2027-01-01T14:34:56Z",
    "updated": "2027-01-01T15:59:56Z"
  }
}
```
