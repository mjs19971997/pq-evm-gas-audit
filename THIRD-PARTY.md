# Third-party code and attribution

This repository measures verifier implementations written by other people. Some
of their sources are reproduced here so that a measurement can be rerun without
first reconstructing the exact file that was measured. Every such file is MIT
licensed upstream, and the notices below are preserved as that licence requires.

Nothing here is a fork or an improvement of the work it cites. The measurements
report what each implementation does, and any figure that reflects a
configuration its authors did not choose is labelled as such in the reports.

## Reproduced sources

| Upstream | Copyright | Licence | Pinned |
|---|---|---|---|
| [`ethereum/lean-sphincs`](https://github.com/ethereum/lean-sphincs) | the lean-sphincs authors | MIT / Apache-2.0 | `a6d1db60a255` |
| [`nconsigny/SPHINCS-`](https://github.com/nconsigny/SPHINCS-) | Copyright (c) 2026 Nicolas Consigny | MIT | `041097ee0e1b` |
| [`dallonby/pq-multisig-slhdsa`](https://github.com/dallonby/pq-multisig-slhdsa) | the pq-multisig-slhdsa authors | MIT | `2fe14b18cb4c` |

## Measured but not reproduced

Fetched at a pinned commit by `scripts/fetch-verifiers`, never copied into this
tree:

- [`ZKNoxHQ/ETHFALCON`](https://github.com/ZKNoxHQ/ETHFALCON) — `70ba38a006fd`
- [`ZKNoxHQ/ETHDILITHIUM`](https://github.com/ZKNoxHQ/ETHDILITHIUM) — `f04d3ed5d927`
- [`fireblocks-labs/evm-ml-dsa-verifier`](https://github.com/fireblocks-labs/evm-ml-dsa-verifier) — `cca262b537a5`

## Examined and excluded

- [`ruslan-ilesik/poqeth`](https://github.com/ruslan-ilesik/poqeth) — the
  repository carries **no licence file**, so no rights are granted to
  redistribute it. It was read but is neither reproduced here nor included in
  the measured set. The associated peer-reviewed paper is cited in the usual
  way, which requires no licence.
- `lfglabs-dev/SPHINCS-` and `ethereum/leanxmss-evm-verifier` — no licence
  stated at the time of examination. The second is the most roadmap-relevant
  implementation found during the survey, and the absence of a licence is the
  only reason it is not measured here.

## Test vectors

Official validation material is retrieved from NIST's own ACVP repository and
is not redistributed in this tree. Vector provenance, and the distinction
between genuine NIST material and corpora that merely follow its format, is
recorded in the reports.
