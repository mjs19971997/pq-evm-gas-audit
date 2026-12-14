# Pinned third-party sources

Every verifier measured in this study is third-party code, fetched at a fixed
commit. Nothing in this repository modifies a measured verifier: harness code
lives in `harness/`, and measured sources are read at the commits below.

| Project | Upstream | Commit | Role |
|---|---|---|---|
| ETHFALCON | `ZKNoxHQ/ETHFALCON` | `70ba38a006fd` | Falcon-512, NIST-compliant and EVM-friendly variants |
| ETHDILITHIUM | `ZKNoxHQ/ETHDILITHIUM` | `f04d3ed5d927` | ML-DSA / Dilithium |
| evm-ml-dsa-verifier | `fireblocks-labs/evm-ml-dsa-verifier` | `cca262b537a5` | ML-DSA-44 |
| lean-sphincs | `ethereum/lean-sphincs` | `a6d1db60a255` | leanSPHINCS and layered variant |
| pq-multisig-slhdsa | `dallonby/pq-multisig-slhdsa` | `2fe14b18cb4c` | SLH-DSA-SHA2-128s (FIPS 205) |
| SPHINCS- | `nconsigny/SPHINCS-` | `041097ee0e1b` | SLH-DSA-SHA2-128-24 |
| poqeth | `ruslan-ilesik/poqeth` | `79c779cd61e8` | Examined, not measured (see report) |

Run `scripts/fetch-verifiers.sh` or `scripts/fetch-verifiers.ps1` to check all of
them out at these commits into `vendor/`.

## Licence note

Measured verifiers were selected partly on licence. Projects without a stated
licence were examined but excluded from the measured set; the reports record
which, and why.
