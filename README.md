# pq-evm-gas-audit

A reproducible harness for measuring what post-quantum signature verification
actually costs on the EVM, under measurement boundaries that are stated rather
than assumed.

Published figures for on-chain post-quantum verification span roughly an order
of magnitude for the same scheme. This repository exists to find out why. The
short answer is that the figures are not wrong: they are incomparable, because
the conditions under which each was measured were never written down.

## What is measured

Seven verifier implementations across four signature schemes, every one of them
third-party code read at a pinned commit (see [PINNED.md](PINNED.md)). The
harness never modifies a measured verifier.

| Scheme | Implementation | Standing |
|---|---|---|
| Falcon-512 | ETHFALCON, NIST-compliant and EVM-friendly paths | FN-DSA, NIST draft |
| ML-DSA-44 | Fireblocks `evm-ml-dsa-verifier`, ETHDILITHIUM | FIPS 204 |
| SLH-DSA-SHA2-128s | `pq-multisig-slhdsa`, optimized and reference | FIPS 205 |
| SLH-DSA-SHA2-128-24 | SPHINCS- | NIST draft SP 800-230 (ipd), not approved for general use |
| leanSPHINCS, layered | `ethereum/lean-sphincs` | Non-standard; keccak256, reduced signature budgets |

Validation is against official vectors wherever official vectors exist, and the
reports say plainly where they do not. Falcon-512 verifies 200/200 NIST KAT
vectors. ML-DSA-44 runs 386 on-chain cases, of which 285 carry official NIST
ACVP verdicts and 262 must be rejected. SLH-DSA-SHA2-128s passes 28/28 ACVP.
Where a corpus is NIST-formatted but not NIST-produced, the reports say so.

## The measurement boundary is the result

Eight conditions were found to move a gas figure, several of them by more than
the gaps the literature argues about:

1. Which parameter set, and whether the implementation follows the standard or
   an EVM-friendly variant of it.
2. Whether public-key expansion happens inside or outside the measured region.
3. Whether calldata gas is counted.
4. Storage warmth — which turns out not to be a cost axis at all here, since
   verification performs zero storage accesses (measured, not assumed).
5. Compiler version.
6. Optimizer runs, worth up to 13% and not monotonic in the runs count.
7. **The free-memory pointer of the measuring frame.** Not its high-water mark:
   the pointer. A bracket enclosing only a cross-contract call is immune, and
   measured identically across a 40 KB to 3.8 MB range. A bracket that also
   encloses caller-side allocation inflates smoothly with the pointer, up to
   11.6% on Falcon-512. The contamination is a near-constant absolute quantity,
   which makes it negligible for an expensive verifier and severe for a cheap
   one.
8. The bracket's own code generation, worth around 12 gas — three orders below
   the rest, but enough to matter to anyone quoting final digits.

The harness therefore measures with a call-only bracket and reports preparation
cost separately, so that a verification figure does not depend on how its test
vectors reached memory.

## Reproducing

```sh
# 1. Fetch every measured verifier at its pinned commit
./scripts/fetch-verifiers.sh          # or: pwsh scripts/fetch-verifiers.ps1

# 2. Run the harness
forge test --match-path 'harness/**' -vv
```

Foundry is required; the harness manages its own solc. No archive node, no API
key, no paid data source. The measurements were produced on commodity hardware
and the analysis reruns offline.

## Layout

```
harness/       measurement contracts, grouped by scheme family
scripts/       pinned checkout of third-party verifiers
results/       full reports and the raw logs behind every figure
PINNED.md      exact upstream commit for every measured verifier
```

Every figure quoted in the reports is traceable to a file in `results/logs/`.

## Licence

MIT, see [LICENSE](LICENSE). Measured verifiers remain under their own licences;
projects without a stated licence were examined but excluded from the measured
set, and the reports record which and why.
