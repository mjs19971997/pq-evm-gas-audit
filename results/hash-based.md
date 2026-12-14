# Hash-based PQ signature verification on the EVM — measurement probe

Scope: extend an existing Falcon-512 gas benchmark to hash-based post-quantum signatures with
much larger signatures, and compute the EIP-7623 transaction-level picture for each. Measurement
only: no paper prose, no estimated figures. Every gas number below was produced by a command in
`logs/`; where a number is absent it is marked absent.

Platform: Windows Server 2022, no WSL, no Docker. Everything here ran natively on Windows.

## 0. Environment and provenance

| item | value |
| --- | --- |
| forge | 1.10.1, commit `7c15a1dd0ca75f2b4d6d7961ac55aacbe5cf6378` (reused from `C:\Dao\pq-gas-bench\tools`, unmodified) |
| solc | 0.8.39 (downloaded and managed by forge; the `solc` 0.9.0 on `PATH` compiles none of this) |
| Python | 3.12.7 at `C:\Python312\python`, always invoked with `-I` |
| EVM version | cancun |
| raw output | `logs/` |

Repositories cloned, each into its own empty directory under `ext/`, all with
`core.autocrlf=false` and `core.eol=lf`:

| repo | commit | date | licence |
| --- | --- | --- | --- |
| `ethereum/lean-sphincs` | `a6d1db60a25539857124079b45ddc0c08d9fca65` | 2026-12-12 | MIT **or** Apache-2.0 |
| `nconsigny/SPHINCS-` | `041097ee0e1bbd1c264dbf8a2e3908b883e51d15` | 2026-12-09 | MIT |
| `ruslan-ilesik/poqeth` | `79c779cd61e8215d56b2583ddd4269b2647fcb33` | 2026-12-10 | **none** (sources say `SPDX-License-Identifier: UNLICENSED`) |

Verifier sources copied into the unified harness, with SHA-256 so the measured artefact is
identifiable:

```
f12b0f0beafafae0b6d71f5877da4e96ccd5dbb5e083c8f817e3e257221bf50e  harness/src/LeanSphincs.sol
6bab83627a7a600c5433617f5e85a59b54e375ef2dc8471ebf6c45f78d2cc079  harness/src/LeanSphincsLayeredAsm.sol
9ee407b888abb9b6b4ea8a0c8fb6c2c0023d2d751608ec263d177e16f9039b5c  harness/src/SlhDsaSha2_128_24.sol
```

`f12b0f0b…` is byte-identical to the `verifier_sha256` field that `ethereum/lean-sphincs`
publishes in its own `evm/gas.json`, so the file measured here is provably the file that
repository's published figures refer to.

**Line endings.** The sibling probe lost 99 of 100 vectors to a CRLF checkout while still
printing success. Checked explicitly here: `leansphincs-layered-keccak-kat.json` and
`SLH-DSA-SHA2-128-24-KAT.t.sol` both contain **0** carriage returns after checkout, and every
vector count below is the count the runs actually printed, not a configured count.

## 1. Target selection

### Chosen

**Priority 1 was reached: SLH-DSA / SPHINCS+ verifiers in Solidity exist, compile, and verify
real vectors.** Three were measured, spanning 3,856 → 7,740 signature bytes.

| scheme | hash | signature | why chosen |
| --- | --- | --- | --- |
| **leanSPHINCS** (FORS k=16 a=10; hypertree 18+5+5; WOTS+C v=36 w=16 T=340; n=18) | keccak256 | 5,646 B | Ethereum Foundation's canonical hash-based scheme, `ethereum/lean-sphincs`. Self-contained Foundry project, no submodules, no FFI, inline literal vectors, and it publishes its own `gas.json` so the figure can be checked against the authors' own. |
| **leanSPHINCS-layered 10+8+8** (h=26, k=24, a=10, v=64, w=4, T=128, n=16) | keccak256 | **7,740 B** | The largest hash-based signature with a working verifier and committed KAT vectors found in the survey — **4.19× Falcon's calldata**, essentially the ~4× dose-response point this probe was aiming for. Vectors cross-validate against `ethereum/EthLib`'s Lean specification. |
| **SLH-DSA-SHA2-128-24** (NIST SP 800-230 **ipd** Table 1: n=16 h=22 d=1 h'=22 a=24 k=6 lg w=2 m=21) | SHA-256 precompile (0x02) | 3,856 B | The only verifier here built to a **NIST-published parameter set**, though a *draft* one explicitly "not approved for general-purpose use" (see D1 — it is **not** an approved standard). Implements FIPS 205 EXTERNAL `SLH-DSA.Verify` (Algorithm 24) with empty context. Gives a SHA-2 point next to two keccak points. |

### Rejected, with the evidence

| candidate | verdict | evidence |
| --- | --- | --- |
| `ruslan-ilesik/poqeth` (W-OTS+, XMSS, SPHINCS+, MAYO) | **rejected for measurement** | Two independent reasons. (a) **No licence**: the repository contains zero licence files and every source carries `SPDX-License-Identifier: UNLICENSED`, despite the ethresear.ch post describing it as MIT. (b) **Toy parameters, no KAT**: `test/sphincsPlus/sphincsPlus.sol` instantiates n=32, w=4, **h=3**, d=2, a=4, k=60 — a 3-level hypertree, not any standardised set — and the signature is produced by a signer written in the test itself, so there is no known-answer vector to verify against. Its `ADRS` is a *separate contract with storage variables*, which is why its own recorded figures are so high. Recorded, not reproduced: `data/sphincs_plus/full_verefication/results.csv` lists `verify_value` ≈ **5,845,903–5,847,687** for h=3, d=2; `data/wots_plus/full_verefication/16.csv` lists ≈ **472,156–478,620** for W-OTS+ at w=16. **These are the repository's own numbers; this probe did not re-run them.** |
| `nconsigny/SPHINCS-` C10–C13 series (vanilla SPHINCS+ C12, 6,592 B) | **not measured** | Every C-series test is `vm.ffi`-gated (1–3 call sites each) and regenerates its signature through a Python/C signer each run. Same blocker pattern the sibling probe hit on ML-DSA. The non-FFI KAT and fixture-driven suites were used instead. |
| Full FIPS 205 SLH-DSA-128s (7,856 B) / -128f (17,088 B) | **not found** | No open-source Solidity verifier at the full 2^64-signature NIST parameter sets was located. The two NIST-facing verifiers that do exist target the reduced-budget SP 800-230 sets. The 7,740 B layered variant covers the intended signature-size range instead. |

Searching was timeboxed as instructed and stopped once Priority 1 produced three working verifiers.

## 2. Measurement boundary

All figures in §3 come from one harness, `harness/`, so the three schemes are directly comparable
and the boundary is identical across rows. It mirrors the structure the sibling probe used for
Falcon and the structure `ethereum/lean-sphincs` uses itself.

| boundary condition | value |
| --- | --- |
| instrument | explicit `gasleft()` delta bracketing a single `staticcall`, **not** `--gas-report` |
| measured region | the call into `verify()` and everything inside it |
| account warmth | **warm** — a first call warms the account, the second is measured (`isolate = false`) |
| key expansion | **outside** — all three verifiers take the public key as call arguments (`pkSeed`/`pkRoot`, or `P`/`root`); there is no on-chain key expansion and no key registration step in the measured region |
| storage | **zero storage access.** All three `verify()` entry points are reached through `STATICCALL`, which forbids `SSTORE`, and all succeed. Storage is therefore not a cost axis here, matching the sibling finding for Falcon. |
| transaction intrinsic gas (21,000) | **excluded** from the execution column, added explicitly in the EIP-7623 columns |
| calldata gas | **excluded** from the execution column, added explicitly in the EIP-7623 columns |
| harness memory high-water | both states measured and reported separately (see §5) |
| solc / optimizer | 0.8.39, `via_ir = true`, `optimizer_runs = 1000000`, cancun (§6 reports the optimizer axis) |
| vectors | counts as printed by the run: leanSPHINCS 10 upstream + 1 in harness; layered **6/6**; SLH-DSA-SHA2-128-24 **1** pinned KAT |

## 3. Gas table

Execution gas is the `gasleft()` delta across the warm `staticcall`, under the §2 boundary.
Falcon rows are the sibling probe's figures, reproduced here for comparison only — **this probe
did not re-measure Falcon**.

EIP-7623 columns: `tokens = zero_bytes + 4 × nonzero_bytes`,
`tx_standard = 21000 + 4×tokens + exec`, `tx_floor = 21000 + 10×tokens`, billed = the larger.

| scheme | hash | sig B | calldata B | zero B | tokens | **exec gas** | tx standard | tx floor | **billed** | billed/exec |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- | ---: |
| Falcon-512 NIST-compliant *(sibling)* | SHAKE256 | 666 | 1,888 | 264 | 6,760 | 4,713,576 | 4,761,616 | 88,600 | standard 4,761,616 | 1.01× |
| Falcon-512 EVM-friendly *(sibling)* | keccak256 | 666 | 1,888 | 264 | 6,760 | 1,419,904 | 1,467,944 | 88,600 | standard 1,467,944 | 1.03× |
| SLH-DSA-SHA2-128-24 | SHA-256 | 3,856 | 4,036 | 152 | 15,688 | **139,472** | 223,224 | 177,880 | standard 223,224 | 1.60× |
| leanSPHINCS 18+5+5 | keccak256 | 5,646 | 5,860 | 170 | 22,930 | **81,919** | 194,639 | 250,300 | **floor 250,300** | 3.06× |
| leanSPHINCS-layered 10+8+8 v0 | keccak256 | 7,740 | 7,908 | 165 | 31,137 | **82,062** | 227,610 | 332,370 | **floor 332,370** | 4.05× |

Every row shares: warm account, key expansion outside the measured region, zero storage access,
calldata gas excluded from the exec column, inline-literal vectors (no file read inside the
measured frame), solc 0.8.39 / `via_ir` / optimizer runs 1,000,000 / cancun.
Falcon rows: solc 0.8.25 / optimizer runs 10,000 / cancun, per the sibling probe.

### All six layered vectors

6/6 verified. Printed count was 6, matching the fixture's 6 entries.

| vector | zero B | tokens | exec gas | tx floor (billed) |
| --- | ---: | ---: | ---: | ---: |
| v0 | 165 | 31,137 | 82,062 | 332,370 |
| v1 | 124 | 31,260 | 81,979 | 333,600 |
| v2 | 135 | 31,227 | 81,936 | 333,270 |
| v3 | 134 | 31,230 | 82,102 | 333,300 |
| v4 | 127 | 31,251 | 81,848 | 333,510 |
| v5 | 186 | 31,074 | 81,965 | 331,740 |

Execution spread across vectors: 81,848 – 82,102, i.e. **0.31%**. This is much tighter than the
7.4% vector-to-vector spread the sibling probe found for Falcon, and the reason is visible in the
boundary: this interface signs a fixed 32-byte message digest, so there is no `mlen` axis.
Vector choice matters for Falcon because its KAT file varies message length; it barely matters
here. "Which vector" is a boundary condition whose size is scheme-dependent, not a constant.

### Reproduction against the authors' own published figures

`ethereum/lean-sphincs` commits `evm/gas.json` with a per-vector gas list. Running its own suite
under forge **1.10.1** (the file records **1.9.0**) reproduced all ten entries **byte-exactly**:

```
published: 81977 81919 81867 81858 81949 81982 81879 81962 81845 81807
measured : 81977 81919 81867 81858 81949 81982 81879 81962 81845 81807
```

36/36 tests passed (`logs/leansphincs-test-vv.log`). The unified harness, a different project with
its own `foundry.toml`, independently produced **81,919** for the same vector — identical.

For SLH-DSA-SHA2-128-24 the ethresear.ch write-up quotes **142 K**; measured **139,472**, i.e.
within **1.8%**. For leanSPHINCS the write-up's successor scheme is quoted at **~82 K** execution
in `gas.json` (`execution_gas: 82952`, a modelled base); the measured per-vector mean is
**81,905**, within **1.3%**.

### Determinism

The harness was invoked three times across the session (two of them after a full recompile, and
one with a different set of test functions). Every shared figure came back byte-identical:
leanSPHINCS 81,919 / SLH-DSA-SHA2-128-24 139,472 / layered v0 82,062 in each run
(`logs/harness-test-vv.log`, `logs/harness-test-3schemes.log`, `logs/harness-final.log`).
No averaging or run-to-run selection was needed anywhere in this report.

This continues the sibling probe's pattern: **every published hash-based figure that declared its
measurement boundary reproduced within 2%.**

## 4. The EIP-7623 picture — the headline

**EIP-7623 is `Final`** (Standards Track: Core, created 2024-02-13), verified directly against the
EIP — so what follows is live mainnet pricing, not a proposal. Its constants are
`STANDARD_TOKEN_COST = 4` and `TOTAL_COST_FLOOR_PER_TOKEN = 10`, and
`tokens_in_calldata = zero_bytes_in_calldata + nonzero_bytes_in_calldata * 4`, which is the
arithmetic used in every table here. The spec's full formula carries one further term,
`isContractCreation * (32000 + INITCODE_WORD_COST * words(calldata))`; every measurement in this
report is a plain call, so that term is zero and is omitted throughout.

EIP-7623 bills a transaction at `max(21000 + 4×tokens + exec, 21000 + 10×tokens)`.
Rearranged, **the floor binds exactly when `exec < 6 × tokens`.** That inequality is the whole
story, and hash-based signatures sit on the other side of it from Falcon.

| scheme | 6 × tokens | exec gas | regime |
| --- | ---: | ---: | --- |
| Falcon-512 NIST-compliant | 40,560 | 4,713,576 | execution dominates, by 4,673,016 |
| Falcon-512 EVM-friendly | 40,560 | 1,419,904 | execution dominates, by 1,379,344 |
| SLH-DSA-SHA2-128-24 | 94,128 | 139,472 | execution dominates, by 45,344 |
| leanSPHINCS 18+5+5 | 137,580 | 81,919 | **floor binds** — 55,661 gas of execution is free |
| leanSPHINCS-layered 10+8+8 | 186,822 | 82,062 | **floor binds** — 104,760 gas of execution is free |

### 4.1 Dose-response: the floor scales with signature size

| scheme | wire sig B | calldata B | × Falcon calldata | **tx floor** | × Falcon floor | × EIP-8052's 3,000-gas total |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Falcon-512 | 666 | 1,888 | 1.00× | 88,600 | 1.00× | **29.5×** |
| SLH-DSA-SHA2-128-24 | 3,856 | 4,036 | 2.14× | 177,880 | 2.01× | **59.3×** |
| leanSPHINCS 18+5+5 | 5,646 | 5,860 | 3.10× | 250,300 | 2.83× | **83.4×** |
| leanSPHINCS-layered 10+8+8 | 7,740 | 7,908 | 4.19× | 332,370 | 3.75× | **110.8×** |

The dose-response the probe set out to find is present and clean. The floor is exactly linear in
token count, so it tracks calldata size directly: 4.19× the calldata gives 3.75× the floor (the
fixed 21,000 intrinsic is what keeps the ratio just under linear). Against EIP-8052's 3,000-gas
total, the same wire-format argument that yields **29.5×** for Falcon yields **110.8×** at 7,740
signature bytes.

**What EIP-8052 actually specifies** (verified directly against the EIP, see C1): it is a Draft
Standards Track: Core EIP, created 2025-10-17, requiring EIP-7932, and it specifies **three**
precompiles, not one — `FALCON_HASH_TO_POINT_SHAKE256` at 1,000 gas,
`FALCON_HASH_TO_POINT_KECCAKPRNG` at 1,000 gas, and `FALCON_CORE` at 2,000 gas. A single
verification calls one hash-to-point variant plus the core, so the EIP states: "the total cost of
the signature is 3000 gas". The 3,000-gas denominator used throughout this report is therefore the
sum of **two precompile calls**, and should be described that way rather than as one 3,000-gas
precompile. Addresses are "TBD by ACD".

### 4.2 Two findings the Falcon data could not show

**(a) Below the floor, execution gas is free — optimising it buys literally nothing.**
leanSPHINCS-layered verifies in 82,062 gas and is billed 332,370. Execution could rise to 186,822
gas — a 2.28× regression — and the transaction bill would not move by one gas. Every result in
§5 and §6 below demonstrates this concretely: measurement artefacts and compiler settings swing
the *reported* execution figure by up to 13%, and swing the *billed* cost by exactly **0**.

This inverts the usual optimisation target. For Falcon, execution gas is the cost. For a
keccak-based hash signature under EIP-7623, signature **size** is the cost, and execution gas is
a number with no bill attached to it.

**(b) Ranking schemes by execution gas gives the wrong order of what users pay.**

| | exec gas | billed |
| --- | ---: | ---: |
| SLH-DSA-SHA2-128-24 | 139,472 | 223,224 |
| leanSPHINCS 18+5+5 | 81,919 (**41% cheaper**) | 250,300 (**12% more expensive**) |

leanSPHINCS verifies for 41% less execution gas than SLH-DSA-SHA2-128-24 and costs its users 12%
more, because its signature is 45% larger. Any comparison table built on execution gas alone — as
most published PQ-on-EVM tables are — reverses the ranking of these two schemes.

## 5. Harness memory high-water mark: the sibling's +11.7% does **not** reproduce

The sibling probe found that raising the harness's EVM memory high-water mark (by reading a
1.25 MB vector file) moved an identical Falcon measurement by **+11.7%**. That was tested here
directly: each scheme was measured twice, once normally and once after `mstore`-ing at word
40,000 to force a ~1.28 MB high-water mark in the test frame before the measured call.

| scheme | normal | after 40,000-word balloon | delta |
| --- | ---: | ---: | ---: |
| SLH-DSA-SHA2-128-24 | 139,472 | 139,472 | **0** |
| leanSPHINCS 18+5+5 | 81,919 | 81,919 | **0** |
| leanSPHINCS-layered v0 | 82,062 | 82,062 | **0** |

**Zero effect, on all three schemes.** Meanwhile the *test-level* gas for the same runs moved
enormously — leanSPHINCS 1,262,252 → 4,505,685, i.e. **+3,243,433 gas (+257%)** of memory
expansion charged in the test frame.

This is not a contradiction of the sibling finding; it localises it. Memory-expansion gas is
charged per frame. A `CALL` gives the callee a fresh memory frame, so a caller-side high-water
mark is invisible to a `gasleft()` delta that brackets only the call. The artefact therefore
appears in anything that measures the *test* frame — test-level gas, `--gas-report` totals,
`forge test` gas columns — and disappears the moment the brackets sit tight around a cross-frame
call.

The practical rule this yields is sharper than "don't read vectors from disk": **bracket a
cross-frame call, and the harness's own memory becomes irrelevant.** The sibling's inline-literal
recommendation is still correct and still worth keeping, but the mechanism is the bracket
placement, not the file read.

## 6. A boundary condition not yet on the list: solc optimizer settings

Same verifier source, same vector, same boundary, same solc 0.8.39, same `via_ir` — only
`optimizer_runs` changed.

| scheme | runs = 1,000,000 | runs = 200 | optimizer **off** | span |
| --- | ---: | ---: | ---: | ---: |
| leanSPHINCS 18+5+5 | 81,919 | 92,564 | 82,881 | **13.0%** |
| leanSPHINCS-layered v0 | 82,062 | 82,359 | 88,627 | **8.0%** |
| SLH-DSA-SHA2-128-24 | 139,472 | 148,485 | **139,061** | **6.8%** |

Three things here matter for the paper, and all three are measured, not argued:

1. **The swing is up to 13.0%** — larger than the memory artefact the sibling probe flagged
   (+11.7%), and larger than several of the published-figure gaps the paper sets out to explain.
2. **It is non-monotonic, and the direction differs per verifier.** For leanSPHINCS, `runs=200`
   (92,564) is *worse than no optimizer at all* (82,881). For SLH-DSA-SHA2-128-24, **turning the
   optimizer off is the cheapest of the three** (139,061) — the optimizer makes it worse. For the
   layered verifier, hand-written Yul, the ordering is the conventional one. So an undeclared
   optimizer setting cannot be inferred from a reported figure, and cannot be corrected for by
   assuming "more optimisation is cheaper".
3. **In the floor regime it changes the bill by zero.** All three leanSPHINCS figures (81,919 /
   92,564 / 82,881) are below `6 × tokens = 137,580`, so all three are billed at 250,300.

A reported gas figure for a Solidity PQ verifier is therefore not interpretable without
`solc` version, `via_ir`, and `optimizer_runs`. That is a seventh boundary condition to declare,
and the paper's own table (§3) declares it per row.

## 7. Does verification fit in a block?

Yes, comfortably, for every hash-based scheme measured. Billed gas is the EIP-7623 figure from §3,
so this is the real transaction cost, not just execution.

| scheme | billed gas | % of a 60M block | % of a 45M block | max per 60M block |
| --- | ---: | ---: | ---: | ---: |
| Falcon-512 NIST-compliant *(sibling)* | 4,761,616 | 7.936% | 10.581% | 12 |
| Falcon-512 EVM-friendly *(sibling)* | 1,467,944 | 2.447% | 3.262% | 40 |
| SLH-DSA-SHA2-128-24 | 223,224 | 0.372% | 0.496% | 268 |
| leanSPHINCS 18+5+5 | 250,300 | 0.417% | 0.556% | 239 |
| leanSPHINCS-layered 10+8+8 | 332,370 | 0.554% | 0.739% | 180 |

**No measured scheme comes close to exceeding a block limit.** There is no
"this NIST-standardised scheme is not executable on-chain" finding in the hash-based track — the
opposite: the largest signature measured (7,740 B) is billed at **0.55% of a 60M block**, and
180 such verifications fit in one block.

The two block-limit values are **not measurements**, and the 60M figure needs a more careful label
than the first pass gave it. **EIP-7935 "Set default gas limit to 60M" is `Final` but its type is
`Informational`** (created 2025-04-22), verified directly against the EIP: it asks clients to
"update the gas limit value generated in their default configurations to 60M". It is therefore a
client default, not a consensus rule — the limit is set by validators and can differ from 60M in
either direction. The last value this probe could confirm from
public reporting is 60,000,000, set 2025-11-25; 45,000,000 was the prior value. Neither was read
from a live node here, and the percentages should be recomputed if the paper needs a current
figure. The conclusion is insensitive to the choice: at any limit from 45M upward, every measured
hash-based verification is under 1% of a block.

A caveat worth carrying: *fitting in a block* and *being affordable* are different questions, and
the second is answered by §4, not by this table.

## 8. What could not be made to work, and why

Each of these is a real blocker that was hit, not a task left undone.

1. **`nconsigny/SPHINCS-` will not load under forge 1.10.1 at all.**
   `forge test` in `legacy/` fails before compiling:
   ```
   Error: failed to extract foundry config:
   foundry config error: Invalid version format '0.7.6' in compilation_restrictions. Bare version
   numbers are ambiguous and default to caret requirements ... Use an explicit constraint such as
   '=0.7.6'
   ```
   The repository's `compilation_restrictions` (needed for its vendored Safe contracts) uses a
   bare `0.7.6`, which newer forge rejects. Its CI pins nothing — `foundry-toolchain@v1` with no
   version — so it builds against whatever forge was current at the time. **Consequence:** the
   upstream suite was never run, so the upstream vector counts and its own `-CalldataGas` test
   were not reproduced. Worked around by copying the two verifier sources and their committed
   vectors into `harness/` and compiling them under a config this probe controls; the SLH-DSA and
   layered figures in §3 come from that harness, not from upstream's. Fixing upstream's
   `foundry.toml` was deliberately not attempted — editing a measured repository is exactly what
   this paper should not be seen doing.

2. **A second `legacy/lib` problem on Windows.** `legacy/lib` is committed as a *symlink* to the
   root `lib/`; a Windows checkout materialises it as a 6-byte text file containing `../lib`.
   `FOUNDRY_LIBS=../lib` works around it, but the config error above fires first, so this was
   never cleared.

3. **No full FIPS 205 parameter set was measured.** No Solidity verifier for SLH-DSA-128s
   (7,856 B) or -128f (17,088 B) at NIST's 2^64-signature sets was found. The NIST-parameter
   verifier that does exist targets the draft, not-approved-for-general-use SP 800-230 128-24 set
   (3,856 B). **So the paper cannot currently claim a measured figure for a full FIPS 205
   hash-based signature.** The 7,740 B layered variant covers the signature-size range but is
   not a NIST set.

4. **`poqeth` was not re-measured.** No licence and toy parameters (§1). Its own recorded figures
   are quoted in §1 and marked as the repository's, not this probe's. Worth noting for the
   literature-spread argument: poqeth's own recorded ~5.85M gas for SPHINCS+ at **h=3, d=2** sits
   against 82,062 measured here for a 2^26-lifetime hypertree — a **~71× spread** between two
   "SPHINCS+ on the EVM" figures, wider than the ~10× Falcon spread the paper already discusses,
   and attributable to implementation (`ADRS` as a storage-backed contract) rather than to scheme.
   That is a claim about poqeth's published number, not a reproduction of it.

5. **The C10–C13 variants (including vanilla SPHINCS+ C12 at 6,592 B) were not measured** —
   every test is `vm.ffi`-gated, the same blocker that stopped the sibling probe's ML-DSA work.
   Note in passing: the ethresear.ch table gives C12's signature as 6,512 B while the repository's
   own test asserts **6,592**. Unresolved; flagged, not investigated.

6. **Single vector for SLH-DSA-SHA2-128-24.** Its non-FFI KAT test pins exactly one deterministic
   signature, so there is no vector-to-vector spread figure for that scheme. The 0.31% spread in
   §3 is the layered scheme's, measured over its 6 vectors; it should not be assumed to transfer.

7. **No cross-client work.** Everything here is revm under Foundry, same as the sibling probe.
   Whether geth/reth/besu price these identically is untested.

8. **Nothing was estimated.** Every gas figure attributed to this probe appears in `logs/`.
   The two block gas limits in §7 are the only non-measured numbers in the report, and are
   labelled as such where they appear.

## 9. Verdict: does this belong in the paper?

**Yes — and it strengthens the headline rather than merely adding a second data point.**

- **The dose-response is real, clean, and measured.** 1,888 → 4,036 → 5,860 → 7,908 calldata
  bytes gives 88,600 → 177,880 → 250,300 → 332,370 of EIP-7623 floor: 29.5× → 110.8× the
  3,000-gas total EIP-8052 specifies for a Falcon verification (two precompile calls, C1).
  Four points, one mechanism, no estimation.
- **It supplies the regime change the Falcon data could not.** Falcon never reaches the floor —
  its execution gas is 53× the floor. leanSPHINCS is the first measured scheme where the floor
  actually binds, which turns the paper's argument from "the quoted precompile price is not what
  you pay" into the stronger "for an efficient verifier, *execution gas is not what you pay at
  all*". That claim needs a scheme on the other side of `exec < 6 × tokens`, and this probe has
  two.
- **It produces a seventh boundary condition with a measured size.** solc optimizer settings move
  an identical measurement by up to 13.0%, non-monotonically and with verifier-dependent
  direction (§6). That is larger than the memory artefact and cannot be corrected for post hoc.
- **It corrects and sharpens the memory finding** (§5) into a rule a harness author can act on.
- **The instrument validated cleanly.** Ten published figures reproduced byte-exactly across a
  forge minor version, and two more within 2%.

Suggested framing: lead §4.2(b) — ranking by execution gas reverses the true cost order of two
real schemes — because it is the shortest demonstration that undeclared boundaries change
conclusions rather than just numbers.

Two things to be careful of in writing it up:

- leanSPHINCS and the layered variant are **not FIPS 205**. They use keccak256 and reduced
  signature budgets (2^26–2^30 rather than 2^64), by design. Only SLH-DSA-SHA2-128-24 is
  built to a NIST parameter set, and that set is a draft (SP 800-230 ipd) that NIST says is not
  approved for general-purpose use, rather than FIPS 205 proper. Do not let the
  7,740 B figure be read as a NIST number.
- leanSPHINCS is under audit and upstream says its parameters and verifier may still change.
  Pin the commit (`a6d1db60`) wherever a figure is quoted.

## 10. Reproducing this

```sh
export PATH="/c/Dao/pq-gas-bench/tools/foundry:$PATH"      # forge 1.10.1, unmodified

# 1. upstream lean-sphincs, byte-exact against its own gas.json  (36 tests)
cd ext/lean-sphincs/repo/evm && forge test -vv

# 2. unified harness: 3 schemes, one boundary  (12 tests)
cd harness && forge test -vv

# 3. the optimizer axis
cd harness && FOUNDRY_PROFILE=lowopt forge test -vv --match-test "test_leanSphincs\b|test_slhDsaSha2_128_24|test_leanSphincsLayered_v0"
cd harness && FOUNDRY_PROFILE=noopt  forge test -vv --match-test "test_leanSphincs\b|test_slhDsaSha2_128_24|test_leanSphincsLayered_v0"

# 4. the EIP-7623 tables
C:/Python312/python -I scripts/final_table.py logs/harness-final.log
```

| file | what it is |
| --- | --- |
| `harness/` | the unified measurement project (this probe's own code) |
| `scripts/` | vector extraction and EIP-7623 arithmetic, kept out of every cloned tree |
| `ext/` | the three cloned repositories, one per directory, unmodified |
| `logs/` | raw output of every run quoted above, plus `provenance.txt` |

Cloned code was treated as untrusted throughout: each repository in its own empty directory,
scripts kept in `scripts/` and given paths as arguments, Python always run with `-I`, every
`foundry.toml` read before use, and `ffi = false` in the harness this probe wrote.

---

# ADDENDUM (second pass)

Everything above is unchanged. This addendum does three things, all measured: it re-confirms the
three headline figures under a correctly-inflated caller frame, it raises SLH-DSA test-vector
coverage from one vector to official NIST ACVP vectors with verified provenance, and it **corrects
§8 item 3** — a full FIPS 205 Solidity verifier does exist, and is measured below.

New repository, cloned into its own empty directory, `core.autocrlf=false`:

| repo | commit | date | licence |
| --- | --- | --- | --- |
| `dallonby/pq-multisig-slhdsa` | `2fe14b18cb4c11845db03be98ece02717ebe5fd2` | 2026-12-04 | MIT |

Verifier sources copied into `harness/`, with SHA-256:

```
8a71efa30040f81e1f4ee3a0fe95187a6bb425cbf1ea2ef5bb3f218d7573b65e  src/slhdsa128s/SLHDSASha2_128sOptimized.sol
9b59c3996abd6f94601af025906ba6c9da8c992bd2307f1dd8dd51e050616e6a  src/slhdsa128s/SLHDSASha2_128sReference.sol
5b6d446ac79ba50c589f365f5390cbacc697ced930a84253ba471a2799010dec  src/interfaces/ISLHDSAVerifier.sol
```

## A1. Re-confirmation of the three figures — confirmed null

The first pass raised the memory high-water mark with `mstore` at a high offset. The sibling probe
established that the governing variable is the caller's **free-memory pointer**, which `mstore`
does not move — so that inflation method could not have produced the effect even in principle.
Re-run with the correct method: `new bytes(n)`, which does advance `0x40`, and with the pointer
**printed at bracket start** to prove it moved.

| scheme | free-memory pointer at bracket start | execution gas |
| --- | ---: | ---: |
| leanSPHINCS | 11,808 | **81,919** |
| leanSPHINCS | 1,011,840 | **81,919** |
| leanSPHINCS | 3,011,840 | **81,919** |
| SLH-DSA-SHA2-128-24 | 8,192 | **139,472** |
| SLH-DSA-SHA2-128-24 | 1,008,256 | **139,472** |
| leanSPHINCS-layered v0 | 15,936 | **82,062** |
| leanSPHINCS-layered v0 | 1,016,000 | **82,062** |

**All three figures hold exactly: 139,472 / 81,919 / 82,062. Spread 0 across a 255× range of
free-memory pointer (11,808 → 3,011,840).** This is a confirmed null, now with the inflation method
that is capable of producing contamination, so the result rests on the call-only bracket alone
rather than on two independently sufficient causes. `logs/addendum-128s.log`.

The harness prints the free-memory pointer at bracket start on every row from here on.

## A2. SLH-DSA test-vector coverage

### The honest constraint, first

The verifier measured in §3 is **SLH-DSA-SHA2-128-24** — the NIST **SP 800-230** reduced-budget set
(n=16, h=22, d=1, a=24, k=6, w=4, signature 3,856 B). It is **not** FIPS 205 SLH-DSA-SHA2-128s
(h=63, d=7, a=12, k=14, w=16, signature 7,856 B). The two differ in every structural parameter and
in signature length, so **no ACVP vector file applies to the 128-24 contract** — parameter-set
compatibility was checked before assuming otherwise, as instructed, and it fails. ACVP covers
FIPS 205's parameter sets; 128-24 is not one of them.

So coverage for 128-24 could not be raised with official vectors. It was raised with negative
tests instead (A2.1), and the standards-aligned large-signature point was obtained properly by
measuring a **full FIPS 205 SLH-DSA-SHA2-128s** verifier against genuine ACVP vectors (A2.2, A3).

### A2.1 SLH-DSA-SHA2-128-24: negative tests

No official vector set exists for this parameter set, so these are constructed mutations of the one
pinned KAT. Counts are exactly as printed (`logs/addendum-128s.log`).

| mutation | inputs | accepted | rejected: returned false | rejected: reverted |
| --- | ---: | ---: | ---: | ---: |
| message, every one of 256 bits flipped | 256 | **0** | 256 | 0 |
| signature, byte flipped at 17 offsets across all 3,856 B | 17 | **0** | 17 | 0 |
| public key, every one of 512 bits flipped (pkSeed and pkRoot) | 512 | **0** | 256 | 256 |
| signature length: +1 byte, −1 byte, empty | 3 | **0** | 0 | 3 |
| pkSeed and pkRoot swapped | 1 | **0** | 1 | 0 |
| **total** | **789** | **0** | **530** | **259** |

**789 invalid inputs, 0 accepted.** Control: the unmutated pinned KAT still verifies in the same
run, so the rejections are not vacuous. Coverage for this scheme is therefore 1 positive vector and
789 negative inputs — still only one positive, and that limit is restated in A5.

### The 259 reverts are input validation, not crypto

Reverting is a safe rejection, but it is worth explaining, and it is a real behavioural difference.
Reading the verifier source: `verify()` opens with two explicit guards —
`require(sig.length == 3856)` → `revert("Invalid sig length")`, and a mask test that the low 16
bytes of `pkSeed` and `pkRoot` are zero → `revert("Invalid public key")`. The 256 key-bit flips
that revert are exactly the 256 flips below bit 128, which set those low bytes; the 256 flips in
the top 16 bytes are genuine wrong-key cases and all returned `false`. The 3 length cases hit the
first guard. Nothing cryptographic reverts.

### A2.2 Rejection semantics differ between the two NIST-parameter verifiers

`ISLHDSAVerifier` *mandates* "return `false`, never revert" for syntactically invalid input.
Measured on the 128s optimized verifier with the same family of mutations:

| verifier | invalid inputs | accepted | returned false | reverted |
| --- | ---: | ---: | ---: | ---: |
| SLH-DSA-SHA2-128s optimized | 18 | **0** | **18** | **0** |
| SLH-DSA-SHA2-128-24 | 789 | **0** | 530 | 259 |

Both are sound — neither accepts anything invalid. But they disagree on *how* they reject, and the
difference is consequential on-chain: a verifier that reverts on a malformed key or a wrong-length
signature cannot be called in a multi-signature loop or an ERC-1271 path without `try`/`catch`,
whereas one that returns `false` can. This is a boundary condition for *integration cost*, not for
gas, and it is invisible in any gas table.

## A3. Official NIST ACVP coverage, with provenance verified rather than assumed

`dallonby/pq-multisig-slhdsa` vendors three ACVP files whose `source` field reads
`usnistgov/ACVP-Server FIPS205`. That is the repository's own claim, so it was checked against
NIST directly rather than taken on trust. Two files were downloaded from
`usnistgov/ACVP-Server` (`gen-val/json-files/SLH-DSA-sigVer-FIPS205/`) into their own directory and
parsed, never executed:

| check | result |
| --- | --- |
| `expectedResults.json` (39 KB): `testPassed` label for every vendored `tcId` | **42/42 match, 0 mismatches** (NIST's file holds 504 tcIds; all 42 vendored ones were found) |
| `prompt.json` (30,579,590 bytes): `pk`, `message`, `signature`, `context` byte-for-byte | **154/154 fields identical, 0 mismatches** |
| group metadata (`parameterSet`, `signatureInterface`, `preHash`) for tgId 19 / 20 / 31 | identical |
| carriage returns in all vendored vector files | **0** |

So the vendored vectors are **provably** genuine NIST ACVP FIPS 205 SLH-DSA-SHA2-128s vectors, not
a re-derivation. `logs/acvp-provenance-check.txt`.

### Conformance run

Upstream's own ACVP suite, run here under solc 0.8.39 (`logs/pqmultisig-acvp.log`), printed:

```
Reference ACVP sigVer 28/28 PASS      Optimized ACVP sigVer 28/28 PASS
Reference ACVP sigGen 28/28 PASS      Optimized ACVP sigGen 28/28 PASS
Suite result: ok. 11 passed; 0 failed; 0 skipped
```

**28/28 sigVer and 28/28 sigGen on each of two independent verifier implementations.** The counts
are what the run printed. Note what 28/28 covers and what it does not: the vector file holds 42
sigVer cases in three groups, and the suite runs the **external/pure** and **internal** groups
(14 + 14); the **external/preHash** group (14) is not run. Each group of 14 is **2 valid and 12
invalid**, and NIST's invalid cases include signature-length mutations (7,855 and 7,857 bytes
appear in the file). So the 28 cases comprise **4 positive and 24 negative** vectors — the negative
coverage asked for, supplied by NIST rather than constructed. The suite also ran five fuzz
differential properties at 256 runs each (bit-flip in signature; bit-flip in pk/ctx/msg; malformed
inputs never revert; ctx > 255 returns false; wrong signature length returns false) and a
gas-starvation test, all passing.

### §8 item 3 is corrected

The first pass reported that no open-source Solidity verifier existed for a full FIPS 205
parameter set. **That was wrong.** Two exist in this repository — a reference implementation and an
optimized one — for **SLH-DSA-SHA2-128s**, signature **7,856 bytes**, the full 2^64-signature NIST
set. Both are measured below. The paper can now cite a measured figure for a full FIPS 205
hash-based signature.

### Gas, under this study's call-only bracket

Same boundary as every other row: warm account, key expansion outside, calldata gas excluded from
the exec column, inline-literal vectors, free-memory pointer printed, solc 0.8.39 / `via_ir` /
optimizer 1,000,000 / cancun.

| measured region | sig B | calldata B | zero B | tokens | exec gas | tx standard | tx floor | billed |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| optimized `verifyDigest32` (32-byte digest) | 7,856 | 8,100 | 187 | 31,839 | **643,284** | 791,640 | 339,390 | standard **791,640** |
| optimized `verify` ACVP tcId 258 (msg 762 B, ctx 216 B) | 7,856 | 9,092 | 258 | 35,594 | **597,662** | 761,038 | 376,940 | standard **761,038** |
| optimized `verify` ACVP tcId 263 (msg 7,472 B, ctx 208 B) | 7,856 | 15,812 | 303 | 62,339 | **612,973** | 883,329 | 644,390 | standard **883,329** |
| optimized `verifyInternal` ACVP tcId 427 (msg 253 B) | 7,856 | 8,292 | 166 | 32,670 | **608,287** | 759,967 | 347,700 | standard **759,967** |
| optimized `verifyInternal` ACVP tcId 428 (msg 1,576 B) | 7,856 | 9,636 | 189 | 37,977 | **601,555** | 774,463 | 400,770 | standard **774,463** |
| reference `verifyDigest32` (32-byte digest) | 7,856 | 8,100 | 187 | 31,839 | **4,273,260** | 4,421,616 | 339,390 | standard **4,421,616** |
| reference `verify` ACVP tcId 258 | 7,856 | 9,092 | 258 | 35,594 | **4,009,090** | 4,172,466 | 376,940 | standard **4,172,466** |

Two observations that are measurements, not inferences:

- **Implementation choice is worth 6.7×.** Reference 4,009,090 vs optimized 597,662 on the *same*
  vector, same compiler, same boundary, same repository, both passing 28/28 ACVP. That is a larger
  spread than any scheme-level difference in this study, and both figures are legitimately "the
  gas cost of SLH-DSA-SHA2-128s on the EVM".
- **Message length barely matters, interface does not.** 597,662 (762 B) → 612,973 (7,472 B) is
  +2.6% for ~10× the message, because the message is hashed once and the 7,856-byte signature
  drives everything else. `verify` and `verifyInternal` agree to within 2%.

## A4. Bracket scope and free-memory pointer, isolated on a third-party published figure

Upstream's own suite reports **659,254** for optimized `verifyDigest32` and **4,700,085** for
reference. This study measures **643,284** and **4,273,260** for the same call. The difference is
not disagreement — it is two different brackets, and the two candidate causes can be separated
because upstream's bracket (a) is a high-level Solidity call, so ABI-encoding the 7,856-byte
signature happens *inside* it, and (b) follows a ~1.0 MB JSON read, so the free-memory pointer is
already high when that encoding allocates.

Both were reproduced in this harness, one at a time (`logs/addendum-bracket-scope.log`):

| bracket | free-memory pointer | optimized | reference |
| --- | ---: | ---: | ---: |
| call-only (this study) | 24,256 | **643,284** | **4,273,260** |
| in-frame, low pointer | 8,224 | 650,223 | 4,280,200 |
| in-frame, pointer ~1 MB | 1,008,256 | 680,742 | 4,310,719 |
| *upstream's own reported figure* | *(elevated, after a JSON read)* | *659,254* | *4,700,085* |

| step | optimized | reference |
| --- | ---: | ---: |
| bracket scope alone (call-only → in-frame) | **+6,939** (+1.08%) | **+6,940** (+0.16%) |
| pointer inflation on top (in-frame low → ~1 MB) | **+30,519** (+4.69%) | **+30,519** (+0.71%) |
| both | +37,458 (+5.82%) | +37,459 (+0.88%) |

**The contamination is a constant.** +6,939/+6,940 and +30,519/+30,519 are the same absolute
numbers for two verifiers whose costs differ by 6.6×, because the cost is caller-side allocation
and has nothing to do with the callee. That has a consequence the first pass missed:

> The artefact's *relative* size scales inversely with the verifier's cost. A constant +30,519
> gas is 0.65% of Falcon NIST, 0.71% of the 128s reference, 4.74% of the 128s optimized — and
> **37.3% of leanSPHINCS**.

So the measurement artefact is largest, by a wide margin, exactly on the efficient keccak verifiers
that sit in the floor regime — the schemes carrying the paper's §4.2 argument. A harness that is
accurate enough for a 4.7M-gas Falcon figure can be off by more than a third on an 82K-gas
leanSPHINCS figure, from the same absolute error. This strengthens the recommendation in §5 from
good practice into a requirement for the low-gas end of the table.

Upstream's optimized figure (659,254) falls between this harness's two in-frame measurements, which
is what an in-frame bracket at a moderately elevated pointer should produce. Upstream's reference
figure (4,700,085) is **389,366 above** the highest in-frame figure measured here, so bracket scope
and pointer inflation do **not** fully account for it; the remainder is unexplained and was not
investigated. Stated as measured, not resolved.

## A5. Updated regime map

| scheme | standard? | hash | calldata B | tokens | exec gas | billed | regime | floor ÷ EIP-8052's 3,000 |
| --- | --- | --- | ---: | ---: | ---: | ---: | --- | ---: |
| Falcon-512 NIST-compliant *(sibling)* | NIST KAT vectors | SHAKE256 | 1,888 | 6,760 | 4,713,576 | 4,761,616 | execution | 29.5× |
| Falcon-512 EVM-friendly *(sibling)* | no | keccak256 | 1,888 | 6,760 | 1,419,904 | 1,467,944 | execution | 29.5× |
| SLH-DSA-SHA2-128-24 | SP 800-230 **ipd**, not approved | SHA-256 | 4,036 | 15,688 | 139,472 | 223,224 | execution | 59.3× |
| leanSPHINCS 18+5+5 | no | keccak256 | 5,860 | 22,930 | 81,919 | 250,300 | **floor** | 83.4× |
| leanSPHINCS-layered 10+8+8 | no | keccak256 | 7,908 | 31,137 | 82,062 | 332,370 | **floor** | 110.8× |
| **SLH-DSA-SHA2-128s optimized** | **FIPS 205** | SHA-256 | 8,100 | 31,839 | **643,284** | **791,640** | execution | **113.1×** |
| **SLH-DSA-SHA2-128s reference** | **FIPS 205** | SHA-256 | 8,100 | 31,839 | **4,273,260** | **4,421,616** | execution | **113.1×** |

The regime split is now clean and has an explanation that is visible in the table rather than
asserted: **every keccak256 verifier is in the floor regime; every SHA-2/SHAKE verifier is in the
execution regime.** Replacing the standard's hash with the EVM's native one cuts execution gas
below `6 × tokens` and hands the bill to calldata; keeping the standard's hash does not. The full
FIPS 205 set at 7,856 signature bytes costs **643,284** gas to verify — 7.8× the leanSPHINCS-layered
verification at a nearly identical 7,740-byte signature.

Block fit, at the last publicly confirmed 60M limit (not measured here): the 128s optimized
transaction bills 791,640 = **1.319%** of a block, 75 per block; the reference bills 4,421,616 =
**7.369%**, 13 per block. Still no scheme in this study is close to exceeding a block.

## A6. What is still missing after this pass

1. **SLH-DSA-SHA2-128-24 still has exactly one positive vector.** 789 negative inputs were added
   and all were rejected, but no second positive vector exists, because the SP 800-230 128-24 set
   has no official vector file and generating one needs the repository's FFI-gated Python/C signer.
   If the paper needs a multi-vector positive figure for an *approved-standard* scheme, it should
   use **SLH-DSA-SHA2-128s** (4 positive + 24 negative official ACVP vectors), not 128-24.
2. **The ACVP external/preHash group (14 cases) is not run.** Upstream's suite covers external/pure
   and internal only; its own label "28/28" refers to those two groups out of three. Not
   investigated whether the verifiers support the preHash interface at all.
3. **sigGen coverage is 28/28 as printed by upstream's suite**, but that suite derives the public
   key from each vector's `sk`; this study did not independently re-verify that derivation.
4. **Upstream's reference `verifyDigest32` figure is 389,366 gas above anything reproduced here**
   and that remainder is unexplained (A4).
5. **No cross-client work**, still. Everything remains revm under Foundry.
6. Block gas limits remain the only non-measured numbers in this report.

## A7. Verdict, revised

The addendum changes two things in §9 and leaves the rest standing.

- **§8 item 3 was wrong and is corrected:** a full FIPS 205 SLH-DSA-SHA2-128s verifier exists in
  Solidity, verifies official NIST ACVP vectors whose provenance is proven byte-for-byte against
  NIST's own files, and costs **643,284** gas to verify (optimized) or **4,273,260** (reference).
  The dose-response table now ends on a genuinely standardised scheme rather than on a
  keccak variant, which removes the caveat that was flagged at the end of §9.
- **The regime split now has a stated cause:** keccak verifiers land in the EIP-7623 floor regime,
  SHA-2 verifiers do not. That is a sharper claim than "efficient verifiers reach the floor", and
  it is directly measured across seven rows.
- **The three headline figures are unchanged** — 139,472 / 81,919 / 82,062, confirmed null across a
  255× range of free-memory pointer.
- **A4 is the strongest single addition.** A third party's own published figure, reproduced to
  within bracket-scope and pointer effects that this harness measures separately, with the
  contamination shown to be a *constant* whose relative weight falls on exactly the low-gas
  schemes the paper's argument depends on. That is the methodology thesis demonstrated on someone
  else's number rather than on a synthetic example.

## A8. Reproducing the addendum

```sh
export PATH="/c/Dao/pq-gas-bench/tools/foundry:$PATH"

cd ext/pq-multisig/repo && FOUNDRY_PROFILE=solc forge test --match-path test/SLHDSAAcvp.t.sol -vv
cd harness && forge test --match-path "test/{Slhdsa128s,Addendum}.t.sol" -vv
C:/Python312/python -I scripts/addendum_table.py logs/addendum-128s-digest32.log
```

New logs: `addendum-reconfirm.log`, `addendum-128s.log`, `addendum-128s-digest32.log`,
`addendum-bracket-scope.log`, `pqmultisig-acvp.log`, `acvp-provenance-check.txt`,
`addendum-128s-table.md`, `regime-map.md`. NIST's two downloaded files are under
`ext/nist-acvp/`, parsed only, never executed.

---

# ADDENDUM B — the unexplained 389,366 gas, reconciled

Sections above are unchanged. **Outcome: reconciled.** The gap is accounted for, and the dominant
term is an axis this study had already measured but failed to hold constant when comparing against
upstream's figure. No match was forced; the residual is named, bounded and measured.

## B1. The cause: `optimizer_runs`, 99.1% of the gap

Upstream's figures (659,254 / 4,700,085) were produced by running its own suite here under
`FOUNDRY_PROFILE=solc` — and that profile sets **`optimizer_runs = 200`**, while this study's
harness uses **1,000,000**. Everything else in the two configs matches: solc 0.8.39, `via_ir = true`,
`optimizer = true`, `evm_version = cancun`.

That is precisely the axis §6 measured as worth up to 13.0% and non-monotonic. It was flagged there
as a boundary condition that must be declared — and then not controlled for in the A4 comparison.

### Reconciliation ladder, reference `verifyDigest32`

| step | gas | delta |
| --- | ---: | ---: |
| call-only bracket, optimizer 1,000,000 — **this study's figure** | 4,273,260 | — |
| call-only bracket, **optimizer 200** | 4,696,134 | **+422,874** |
| in-frame bracket, optimizer 200, operands hoisted | 4,697,765 | +1,631 |
| *upstream's reported figure* | *4,700,085* | *+2,320* |
| in-frame bracket, optimizer 200, operands not hoisted | 4,703,166 | +3,081 |

| component of the 426,825-gas total gap | gas | share |
| --- | ---: | ---: |
| `optimizer_runs` 1,000,000 → 200 | **+422,874** | **99.1%** |
| bracket scope (call-only → in-frame) | +1,631 … +5,401 | 0.4–1.3% |
| residual | ≤ 2,320 | ≤ 0.5% |

### The same ladder holds for the optimized verifier

| step | gas |
| --- | ---: |
| call-only, optimizer 1,000,000 — this study | 643,284 |
| call-only, optimizer 200 | 655,300 |
| in-frame, optimizer 200, operands hoisted | 656,956 |
| *upstream's reported figure* | *659,254* |
| in-frame, optimizer 200, operands not hoisted | 662,331 |

`logs/gap-128s-opt200.log`, `logs/gap-hoisted-opt200.log`, `logs/gap-reconciliation.txt`.

## B2. Both upstream figures lie strictly inside a measured band

The remaining few thousand gas is bracket scope, not an unknown. Upstream's bracket is a
high-level Solidity call, so ABI-encoding the 7,856-byte signature falls inside it. This harness
measured both ends of that: with the operands materialised *outside* the bracket, and with them
materialised inside it.

| verifier | lower bound (operands hoisted) | **upstream reported** | upper bound (not hoisted) | band width |
| --- | ---: | ---: | ---: | ---: |
| reference | 4,697,765 | **4,700,085** | 4,703,166 | 5,401 |
| optimized | 656,956 | **659,254** | 662,331 | 5,375 |

**Both upstream figures fall strictly between two brackets measured here**, 2,320 and 2,298 gas
above the lower bound. The bands are 0.11% and 0.82% of the respective figures. Nothing was fitted
to produce this: the two bounds were measured independently and upstream's numbers landed between
them.

## B3. A candidate ruled out by measurement: it is not pointer elevation

Upstream reads a **632,535-byte** fixture before measuring, so an elevated free-memory pointer was
the obvious suspect for the residual. It was swept directly, at optimizer 200, with the pointer
printed at bracket start (`logs/gap-pointer-sweep.log`):

| pad | free-memory pointer | reference gas | optimized gas |
| ---: | ---: | ---: | ---: |
| 0 | 8,128 | 4,697,765 | 656,956 |
| 50,000 | 58,176 | 4,697,771 | 656,963 |
| 100,000 | 108,160 | 4,697,777 | 656,968 |
| 200,000 | 208,160 | 4,697,789 | 656,980 |
| 400,000 | 408,160 | 4,697,814 | 657,005 |
| 632,535 | 640,704 | 4,697,842 | 657,033 |

**+77 gas across a 632,576-byte pointer range.** Pointer elevation cannot produce a 2,320-gas
residual at this bracket shape, so it is ruled out.

This also refines A4's +30,519 figure in a way worth carrying: that number is the cost of a *fresh*
~8,100-byte allocation inside the bracket at a 1 MB pointer. Once the operands are hoisted and the
same arguments are encoded twice, `via_ir` reuses the buffer and the in-bracket allocation
disappears — which is why the sweep is nearly flat. **The pointer only matters when the measured
region actually allocates**, exactly as the sibling probe's caller-frame condition says. A4's
caution stands; its mechanism is now bounded on both sides.

## B4. What this episode demonstrates

This is the paper's own thesis, incurred by this study rather than observed in someone else's work.
A4 declared its boundary carefully — bracket scope, pointer, warmth, vectors — and then compared
against a third-party figure across an **undeclared difference in `optimizer_runs`** that §6 had
already measured at up to 13%. The visible symptom was a 389,366-gas discrepancy attributed to
"unexplained", and the real cause was 99.1% a compiler flag.

Two things follow for the paper:

1. **Declaring your own boundary is not enough; a comparison needs both boundaries.** The §3 table
   declares solc version and optimizer runs per row, which is necessary — but A4's comparison still
   went wrong because upstream's setting was not read off its `foundry.toml` before comparing.
   The practical rule: when reproducing a published figure, reproduce its *build* first, then its
   bracket.
2. **It is reproducible after all.** Upstream's figures are recoverable from what the repository
   discloses — its `foundry.toml` pins solc, `via_ir` and `optimizer_runs`, and its test source
   shows the bracket. This is therefore **not** an example of a non-reproducible third-party
   headline figure. The repository disclosed enough; this study did not read it closely enough.

## B5. SLH-DSA-SHA2-128-24: a second positive vector, obtained

A second positive vector **was** obtainable without the FFI-gated signer. The repository commits
`legacy/signers/slhvk-sha2-128-24/kat-counter0.json`, which holds the **same public key** but a
**different message and a different signature** from the pinned KAT in the test file — verified by
direct comparison, not assumed:

```
pkSeed  json vs pinned : True        message json vs pinned : False
pkRoot  json vs pinned : True        signature json vs pinned : False
```

Extracted as an inline literal and measured under the same call-only bracket
(`logs/slh24-vector2-opt1e6.log`), 0 carriage returns in the source file:

| vector | sig B | calldata B | zero B | tokens | exec gas | billed |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 — pinned KAT | 3,856 | 4,036 | 152 | 15,688 | 139,472 | standard 223,224 |
| 2 — `kat-counter0` | 3,856 | 4,036 | 121 | 15,781 | **137,402** | standard **221,526** |

**2/2 positive vectors verify.** Vector-to-vector spread **2,070 gas = 1.51%**, consistent with the
0.31% seen for the layered scheme and far below Falcon's 7.4% (both schemes here sign a fixed
32-byte message, so there is no `mlen` axis).

Guarded against the obvious failure mode — a "second vector" that is really the first one — with an
assertion that the messages and signatures differ while the key matches, plus a **cross-binding
test**: vector 1's signature under vector 2's message, and vector 2's signature under vector 1's
message, are both rejected. Both passed.

So the single-vector limitation in A6 item 1 is **resolved**, not merely declared: the scheme now
rests on 2 positive vectors and 789 negative inputs, with 0 invalid inputs accepted. It is still
the thinnest positive coverage in the study (2 vs ACVP's 4 and leanSPHINCS's 10), and no official
vector set exists for the SP 800-230 128-24 set, so a third vector would require the FFI-gated
signer.

## B6. Corrections to earlier sections

| section | statement | status |
| --- | --- | --- |
| A4 | "389,366 above the highest in-frame figure measured here … remainder is unexplained" | **superseded.** 99.1% is `optimizer_runs` 1,000,000 → 200; the rest is bracket scope, and upstream's figure lies inside a measured band. |
| A4 | the +30,519 pointer term | **stands, with scope.** It is the cost of a fresh in-bracket allocation at a 1 MB pointer; with operands hoisted the pointer term falls to +77 across 632 KB (B3). |
| A6 item 1 | "128-24 still has exactly one positive vector" | **resolved.** Two positive vectors (B5). |
| A6 item 4 | "upstream's reference figure is 389,366 above anything reproduced here" | **resolved** (B1, B2). |

§§1–9 and A1–A3, A5, A7 are unaffected. The three headline figures remain 139,472 / 81,919 /
82,062, and §3's and A3's tables are unchanged — every row in them was already measured at a
declared optimizer setting.

## B7. Reproducing addendum B

```sh
export PATH="/c/Dao/pq-gas-bench/tools/foundry:$PATH"
cd harness
FOUNDRY_PROFILE=lowopt forge test --match-path test/Slhdsa128s.t.sol -vv     # optimizer 200 ladder
FOUNDRY_PROFILE=lowopt forge test --match-test test_sweep -vv                # pointer sweep
forge test --match-path test/Slh24Vector2.t.sol -vv                          # second 128-24 vector
```

New logs: `gap-128s-opt200.log`, `gap-hoisted-opt200.log`, `gap-pointer-sweep.log`,
`slh24-vector2-opt1e6.log`, `gap-reconciliation.txt`.

---

# ADDENDUM C — standards references, audited against the EIPs

Prompted by a correction from the parallel ML-DSA track. Every EIP this report relies on was
re-read directly at `eips.ethereum.org` rather than taken from any brief, including the correction
itself. Three corrections were applied in place above (§4.1, §4, §7); they change wording and
labels, **no measured figure moved**.

## C1. What the EIPs say

| EIP | title | status | type | created | requires |
| --- | --- | --- | --- | --- | --- |
| 7623 | Increase calldata cost | **Final** | Standards Track: Core | 2024-02-13 | — |
| 7935 | Set default gas limit to 60M | **Final** | **Informational** | 2025-04-22 | — |
| 8052 | Precompile for Falcon support | Draft | Standards Track: Core | 2025-10-17 | EIP-7932 |

**EIP-7623** — `STANDARD_TOKEN_COST = 4`, `TOTAL_COST_FLOOR_PER_TOKEN = 10`,
`tokens_in_calldata = zero_bytes_in_calldata + nonzero_bytes_in_calldata * 4`. Spec formula:

```
tx.gasUsed = 21000 + max(
    STANDARD_TOKEN_COST * tokens_in_calldata + execution_gas_used
      + isContractCreation * (32000 + INITCODE_WORD_COST * words(calldata)),
    TOTAL_COST_FLOOR_PER_TOKEN * tokens_in_calldata )
```

This report's arithmetic matches the spec exactly. The `isContractCreation` term is zero for every
measurement here (all plain calls) and is omitted. **That EIP-7623 is Final matters for the
framing:** §4 is not a prediction about a proposal, it is current mainnet pricing.

**EIP-8052** — specifies **three** precompiles: `FALCON_HASH_TO_POINT_SHAKE256` 1,000 gas,
`FALCON_HASH_TO_POINT_KECCAKPRNG` 1,000 gas, `FALCON_CORE` 2,000 gas. Verbatim: "Thus, the total
cost of the signature is 3000 gas." A verification calls one hash-to-point variant plus the core,
so **3,000 is the sum of two precompile calls**, and §4.1 now says so. Addresses are "TBD by ACD".
The EIP does not mention ML-DSA.

**EIP-7935** — Final but **Informational**: it asks clients to "update the gas limit value
generated in their default configurations to 60M". A client default, not a consensus rule; the
limit is validator-set. §7's labelling was tightened accordingly.

## C2. The incorrect ML-DSA figure never entered this report

The correction warned that "EIP-8051 prices ML-DSA-44 at ~4,500 gas" is wrong. Checked before
writing this addendum: the strings `4,500`, `EIP-8051`, `EIP-8355`, `ML-DSA-65` and `ML-DSA-87`
appeared **nowhere** in §§1–9 or addenda A and B, whose only EIP citations were 7623 (12 mentions)
and 8052 (3). Nothing needed removing — the figure never entered this report. Where those strings
now appear, it is in this addendum alone, and only to document the error (C3). This report makes no
ML-DSA claim of any kind; the ML-DSA track is the parallel session's.

## C3. The mis-citation, verified — and it is two errors, not one

The correction is right, and understated. Both pages were read directly. **EIP-8051** (Draft,
Standards Track: Core, created 2025-10-15, requires EIP-7932) specifies `VERIFY_MLDSA65` at
**17,000** gas (address 0x25) and `VERIFY_MLDSA87` at **27,000** (0x26). On ML-DSA-44 it is
explicit: *"ML-DSA-44 (NIST security category 2) and variants deviating from FIPS-204 are out of
the scope of this EIP"*, and *"Category 2 (ML-DSA-44) is left out on purpose"*. The string `4500`
does not occur anywhere on the page.

**EIP-8355** (Draft, Standards Track: Core, created 2026-07-30) misstates EIP-8051 twice:

| # | EIP-8355 says | EIP-8051 says |
| --- | --- | --- |
| 1 | *"EIP-8051 specifies only ML-DSA-44, which targets 128-bit classical security."* | ML-DSA-44 is *"out of the scope of this EIP"*; it specifies ML-DSA-65 and ML-DSA-87 **only** |
| 2 | *"The base costs are higher than the 4500 gas EIP-8051 charges"* | charges **17,000** and **27,000**; `4500` appears nowhere |

The first is an inversion: EIP-8355 attributes to EIP-8051 exclusive coverage of precisely the one
parameter set EIP-8051 goes out of its way to exclude. The second invents a gas figure. For
reference, EIP-8355's own schedule is `VERIFY_MLDSA44` 6,500 / `VERIFY_MLDSA65` 9,000 /
`VERIFY_MLDSA87` 13,500 base, plus `6 × ceil(max(0, L − PK_LEN − SIG_LEN) / 32)`.

**Why this belongs in the paper.** This study's thesis is that post-quantum gas figures circulate
detached from the boundary conditions that define them, and that the resulting errors are
systematic rather than careless. Here the failure appears *inside the standards process itself*: a
proposed Core EIP justifies its own gas schedule by comparison against a figure that the EIP it
cites does not contain, and simultaneously misdescribes that EIP's scope. The comparison is the
load-bearing part of its Rationale.

It is also a second instance of the §B4 lesson, in someone else's hands: §B4 recorded this study
comparing against a third-party figure without first reading that party's build configuration;
C3 records a proposed standard comparing against another proposed standard's figure without first
reading it at all. Both are the same error — a number reused across a boundary nobody checked.

Scope note, so the paper does not overreach: C3 is a documentary finding about what two Draft EIP
pages say on the date read. **Nothing in C3 is a measurement**, no ML-DSA figure was produced or
reproduced here, and Draft EIPs change — any citation should pin the retrieval date.

## C4. Net effect

| item | change |
| --- | --- |
| measured gas figures | **none** — every number in §§3, A3, B1–B5 is unchanged |
| the 3,000-gas denominator | **confirmed correct**, now described as two precompile calls summing to 3,000 |
| EIP-7623 status | now stated as **Final**: §4 is live mainnet pricing, not a proposal |
| 60M block limit | relabelled: `Final` but `Informational`, a client default rather than a consensus rule |
| the ~4,500 ML-DSA figure | never present; nothing removed |

---

# ADDENDUM D — SP 800-230: what it is, and what it is not

Prompted by a second correction from the parallel track, which was right that this report called
SLH-DSA-SHA2-128-24 "standards-aligned" and that this overstates its authority. Six wording
corrections were applied above (§1, §8, §9, A2.2, A5, A6). **No measured figure moved.**

The correction also asked whether NIST's draft actually contains the h=22, d=1 parameter set, and
said it could not be confirmed from the NIST pages. It can be. The draft PDF was downloaded and its
text extracted locally, which settles the question in the other direction from what the correction
assumed. Both halves are reported below.

## D1. The correction is right: this is a draft, and it is not approved

Downloaded `https://nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-230.ipd.pdf`
(282,069 bytes, SHA-256 `62d092f787a1f79260454bf332b642ff3b5b73dbcce2678a133a1406065e452e`,
kept at `ext/nist-sp800-230/`, parsed only, never executed). 12 pages, 21,594 characters of text
extracted to `logs/sp800-230-ipd-text.txt`.

- **Initial Public Draft.** Title "Additional SLH-DSA Parameter Sets for Limited-Signature Use
  Cases", authors Quynh Dang and Dustin Moody, April 2026, DOI `10.6028/NIST.SP.800-230.ipd`.
- **Not approved**, verbatim from the abstract: *"Because of this operational limit, these parameter
  sets are not approved for general-purpose use, and users must perform a thorough evaluation to
  ensure that the signature limit is never exceeded during any signing key's lifetime."*
- The limit is **2²⁴ signatures per signing key**, against FIPS 205's 2⁶⁴.

So "standards-aligned" was the wrong word and has been removed. The accurate description is: built
to a **NIST-published draft parameter set that NIST states is not approved for general-purpose
use**. The hierarchy the correction proposes is adopted:

| row | authority |
| --- | --- |
| **SLH-DSA-SHA2-128s** (7,856 B, 28/28 ACVP) | **FIPS 205, approved.** The standards anchor. |
| SLH-DSA-SHA2-128-24 (3,856 B) | NIST **draft** (SP 800-230 ipd); explicitly not approved for general-purpose use |
| leanSPHINCS / leanSPHINCS-layered | non-standard by design (keccak256, 2²⁶–2³⁰ budgets) |

## D2. The correction is wrong on one point: the parameter set *is* NIST's, not a forum post's

The correction stated that "SLH-DSA-SHA2-128-24", h=22 and d=1 appear only in the ethresear.ch post
and not in NIST sources, and that the parameter set would have to be attributed to that post. That
conclusion came from the CSRC **landing page**, which indeed lists no parameter values. The **PDF**
does. Extracted verbatim from **Table 1**, captioned *"SLH-DSA parameter sets at 2²⁴ signature limit
per signing key. The parameters n, h, d, h′, a, k, lg w, m are defined in Section 11 of FIPS 205"*:

| parameter set (NIST's own names) | n | h | d | h′ | a | k | lg w | m | security category | pk B | sig B |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **SLH-DSA-SHA2-128-24** / SLH-DSA-SHAKE-128-24 | 16 | **22** | **1** | 22 | 24 | 6 | 2 | 21 | 1 | 32 | **3,856** |
| SLH-DSA-SHA2-192-24 / SLH-DSA-SHAKE-192-24 | 24 | 21 | 1 | 21 | 25 | 9 | 3 | 32 | 3 | 48 | 7,752 |
| SLH-DSA-SHA2-256-24 / SLH-DSA-SHAKE-256-24 | 32 | 21 | 1 | 21 | 25 | 12 | 2 | 41 | 5 | 64 | 14,944 |

Three names × two hash families = the "six additional parameter sets" the abstract promises.

Point by point:

| claim in the correction | finding |
| --- | --- |
| the string "SLH-DSA-SHA2-128-24" does not appear in NIST sources | **It does** — it is NIST's own name, printed in Table 1 of the draft |
| h=22 and d=1 do not appear in NIST sources | **They do** — Table 1, category-1 row |
| the parameter set must be attributed to the ethresear.ch post | **No** — cite NIST SP 800-230 ipd Table 1 directly |
| SP 800-230 final returns 404 / only a draft exists | **Confirmed** |
| the sets are not approved for general-purpose use | **Confirmed, verbatim** |
| 2²⁴ signature limit | **Confirmed** |

The verifier's own source header claims "NIST SP 800-230 Table 1: n = 16, h = 22, d = 1, h′ = 22,
a = 24, k = 6, w = 4 (lg w = 2), m = 21, Sig = 3,856 bytes". Checked field by field against the
extracted table: **every value matches, including the 3,856-byte signature length.** The
implementation's claim about its own parameter set is accurate.

So the paper **can** cite NIST directly for the parameter set, and should not attribute it to a
forum post. What it must not do is call the set approved.

## D3. The distinction that actually matters here

Two separate things were being conflated, and keeping them apart is what the correction achieves:

- **Where the parameters come from** — NIST, Table 1 of SP 800-230 ipd. Verified.
- **What standing those parameters have** — a draft, with the comment period closed (2026-06-12)
  and no final publication, carrying an explicit statement that the sets are not approved for
  general-purpose use. Also verified.

A row can be faithful to a NIST document and still not be a NIST-approved scheme. §1 and A5 now say
exactly that rather than compressing it into "standards-aligned".

One further caveat the draft itself raises, worth a line in the paper because it is a *security*
boundary rather than a gas one: these sets are safe only while the 2²⁴ limit holds, and the draft
puts the burden on the user — *"users must perform a thorough evaluation to ensure that the
signature limit is never exceeded"*. A 3,856-byte signature at 139,472 gas is therefore not
comparable to a 7,856-byte signature at 643,284 gas on cost alone; the cheaper row buys its saving
partly with a signing budget 2⁴⁰ times smaller. The §A5 regime map compares gas, not security, and
should be read with that column in mind.

## D4. Net effect

| item | change |
| --- | --- |
| measured gas figures | **none** — §§3, A3, B1–B5 unchanged |
| "standards-aligned" applied to 128-24 | **removed** in all six places; replaced with "NIST draft parameter set, not approved for general-purpose use" |
| "standards-aligned" applied to 128s | **kept** — it is FIPS 205 approved, and is the standards anchor |
| provenance of the 128-24 parameter set | **NIST SP 800-230 ipd Table 1**, verified field by field — cite NIST, not the forum post |
| SP 800-230 status | Initial Public Draft only; no final; comment period closed 2026-06-12 |

A note on method, since this is the second correction in a row to turn partly on where a figure was
read from: the landing page and the PDF of the same NIST publication support different conclusions
about whether the parameter set exists in NIST sources. The disagreement is not about the facts but
about which artefact was consulted. That is the same failure mode this study documents for gas
figures, now in the provenance of a parameter set — and it is a reason to cite the PDF and its DOI
rather than the abstract page.

---

# ADDENDUM E — the calldata inclusion rule (R4), alongside the ABI basis

The dose-response in §4.1 and the regime map in A5 compute the EIP-7623 floor from **ABI-framed**
calldata. The parallel track has since defined a single inclusion rule, **R4** — raw `pk‖sig‖msg`,
no ABI framing, no selector, no offset or length words — on the grounds that a precompile receives
raw bytes, so charging a precompile quote against ABI-framed calldata charges it for framing it
would never see. Both bases are computed here under stated rules. **No execution-gas figure
changed; all of them stand.**

Zero bytes were counted from the actual vector bytes, never assumed, and every truncation from a
32-byte word to the scheme's `n`-byte field asserts that the discarded bytes are zero before
discarding them (`scripts/r4_basis.py`, output in `logs/r4-basis.txt`, `logs/r4-basis.json`).

## E1. Raw-byte composition

| scheme | pk | sig | msg | raw total | pk composition | msg composition |
| --- | ---: | ---: | ---: | ---: | --- | --- |
| SLH-DSA-SHA2-128-24 | 32 | 3,856 | 32 | **3,920** | 16+16 (n=16; NIST Table 1 gives pk 32 B) | 32, the full word hashed as M |
| leanSPHINCS 18+5+5 | 36 | 5,646 | 36 | **5,718** | 18+18 (n=18) | 32+4 (`m0‖m1`) |
| leanSPHINCS-layered 10+8+8 v0 | 32 | 7,740 | 32 | **7,804** | 16+16 (n=16; "Public key 32 bytes") | 32, full word |
| SLH-DSA-SHA2-128s, `verifyDigest32` | 32 | 7,856 | 32 | **7,920** | 32 (FIPS 205 pk) | 32-byte digest |
| SLH-DSA-SHA2-128s, ACVP internal tcId 427 | 32 | 7,856 | 253 | **8,141** | 32 | ACVP message |

## E2. R4 basis — floor, regime and billed cost

| scheme | raw B | zero B | tokens | **tx floor** | exec gas | 6 × tokens | **billed** | regime |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| SLH-DSA-SHA2-128-24 | 3,920 | 43 | 15,551 | 176,510 | 139,472 | 93,306 | 222,676 | execution |
| leanSPHINCS 18+5+5 | 5,718 | 35 | 22,767 | **248,670** | 81,919 | 136,602 | **248,670** | **floor** |
| leanSPHINCS-layered 10+8+8 v0 | 7,804 | 68 | 31,012 | **331,120** | 82,062 | 186,072 | **331,120** | **floor** |
| SLH-DSA-SHA2-128s `verifyDigest32` | 7,920 | 36 | 31,572 | 336,720 | 643,284 | 189,432 | 790,572 | execution |
| SLH-DSA-SHA2-128s ACVP tcId 427 | 8,141 | 25 | 32,489 | 345,890 | 608,287 | 194,934 | 759,243 | execution |

Zero-byte provenance, per component: 128-24 `pk 1 + sig 14 + msg 28 = 43`; leanSPHINCS
`0 + 35 + 0 = 35`; layered `0 + 36 + 32 = 68`; 128s digest32 `0 + 36 + 0 = 36`.

### The regime split survives R4 — the load-bearing finding holds

This was the explicit risk: a smaller calldata basis lowers `tokens`, which lowers `6 × tokens`, and
could in principle push a floor-bound row back across the threshold. It does not.

| scheme | 6 × tokens (R4) | exec gas | verdict |
| --- | ---: | ---: | --- |
| leanSPHINCS 18+5+5 | 136,602 | 81,919 | **floor still binds** — 54,683 gas of execution still free |
| leanSPHINCS-layered 10+8+8 v0 | 186,072 | 82,062 | **floor still binds** — 104,010 gas still free |
| SLH-DSA-SHA2-128-24 | 93,306 | 139,472 | execution still dominates, by 46,166 |
| SLH-DSA-SHA2-128s (both rows) | 189,432 / 194,934 | 643,284 / 608,287 | execution still dominates |

Both keccak verifiers keep margins of 67% and 127% of their execution gas. **"Every keccak verifier
is in the floor regime, every SHA-2/SHAKE verifier is in the execution regime" (A5) is true on both
inclusion rules**, and the free-execution-headroom claim in §4.2(a) survives with headroom reduced
only from 55,661 → 54,683 and 104,760 → 104,010.

## E3. No SLH-DSA precompile quote exists

Checked the EIP repository: **no EIP proposes a precompile for SLH-DSA or SPHINCS+ verification.**
The post-quantum signature precompile EIPs found are EIP-8051 and EIP-8355 (ML-DSA), EIP-8052 and
EIP-7619 (Falcon), over EIP-7932. (The Core listing could not be read in full, so this is a
not-exhaustive search; stated as such.)

So for all three hash-based schemes measured here, **the honest answer to "ratio against the
applicable draft precompile quote" is: none applies.** There is nothing to divide by. The ratios
below are a *cross-scheme reference* — what a hash-based signature's calldata floor costs, set
against the price quoted for a Falcon precompile — and must not be read as a like-for-like
comparison of a scheme against its own proposed precompile.

| scheme | quote that applies | ABI basis ÷ 3,000 | R4 basis ÷ 3,000 |
| --- | --- | ---: | ---: |
| SLH-DSA-SHA2-128-24 | **none** | 59.3× | 58.8× |
| leanSPHINCS 18+5+5 | **none** | 83.4× | 82.9× |
| leanSPHINCS-layered 10+8+8 v0 | **none** | 110.8× | 110.4× |

This is itself a finding worth one line in the paper: the two post-quantum families with proposed
precompiles are lattice-based, and the hash-based family that Ethereum's own consensus roadmap is
converging on (leanSPHINCS, leanXMSS) has **no proposed precompile at all** — so for exactly the
schemes most likely to be deployed, there is no quoted price to be misquoted, and the EIP-7623
floor is the entire published cost picture.

## E4. The inclusion rule is a further undeclared axis — and it bites small signatures hardest

Arithmetic on the parallel track's stated R4 rows was checked (their bytes, not re-measured here):
Falcon-512 `6 + 4×1582 = 6,334` tokens → floor `21,000 + 63,340 = 84,340` → `84,340/3,000 = 28.11×`;
ML-DSA-44 `28 + 4×3736 = 14,972` → `170,720` → `170,720/6,506 = 26.24×`. Both reproduce exactly.

| scheme | ABI bytes | R4 bytes | byte difference | **floor difference** |
| --- | ---: | ---: | ---: | ---: |
| Falcon-512 *(parallel track)* | 1,888 | 1,588 | −300 | **−4.81%** (88,600 → 84,340) |
| SLH-DSA-SHA2-128-24 | 4,036 | 3,920 | −116 | −0.77% |
| leanSPHINCS 18+5+5 | 5,860 | 5,718 | −142 | −0.65% |
| leanSPHINCS-layered 10+8+8 v0 | 7,908 | 7,804 | −104 | −0.38% |

The axis is real: on Falcon it moves the headline ratio from **29.5× to 28.1×** on an identical
scheme, identical measurement, identical EIP — the only change is which bytes you decide to count.
A field that reports one ratio and not the other has left the rule undeclared.

But the effect is **strongly size-dependent, and in the opposite direction to the artefact in A4**.
ABI framing is a roughly fixed overhead (a selector, offset and length words, and padding), so its
weight falls as the signature grows: 4.81% of Falcon's floor, 0.38% of the layered scheme's. This
study now has two constant-magnitude measurement errors whose relative weight runs in opposite
directions:

| error | absolute size | relative weight is largest for | largest observed |
| --- | --- | --- | --- |
| caller-frame allocation inside the bracket (A4) | ~+30,519 gas | **cheap** verifiers | 37.3% (leanSPHINCS, 81,919 gas) |
| ABI framing in the calldata basis (E4) | ~100–300 bytes | **small** signatures | 4.81% (Falcon, 1,588 B) |

Neither is visible in a figure quoted on its own, and no single boundary declaration covers both:
one is a property of the harness, the other of the accounting rule. That is a sharper statement of
the paper's thesis than either finding alone — **the boundary conditions do not form a fixed list,
and two of them bite hardest at opposite ends of the same table.**

## E5. Recommendation for the paper's table

Present the dose-response on **R4**, because it is the basis on which the precompile comparison is
meaningful, and keep the ABI basis as a declared second column rather than dropping it — an
on-chain Solidity verifier really is called through ABI framing, so the ABI figure is what a user of
*these* contracts actually pays, while R4 is what a precompile would be charged. The two answer
different questions and the paper should say which it is asking, per table.

Combined curve on R4, one rule throughout (rows 1–2 from the parallel track, arithmetic verified
above; rows 3–6 measured here):

| scheme | raw B | tokens | floor | regime |
| --- | ---: | ---: | ---: | --- |
| Falcon-512 *(parallel track)* | 1,588 | 6,334 | 84,340 | execution |
| ML-DSA-44 *(parallel track)* | 3,764 | 14,972 | 170,720 | execution |
| SLH-DSA-SHA2-128-24 | 3,920 | 15,551 | 176,510 | execution |
| leanSPHINCS 18+5+5 | 5,718 | 22,767 | 248,670 | **floor** |
| leanSPHINCS-layered 10+8+8 v0 | 7,804 | 31,012 | 331,120 | **floor** |
| SLH-DSA-SHA2-128s (FIPS 205, approved) | 7,920 | 31,572 | 336,720 | execution |

Monotone in raw bytes across six schemes and three signature families, with the regime flipping to
`floor` exactly on the two keccak rows.

## E6. Net effect

| item | change |
| --- | --- |
| execution-gas figures | **none** — every measured figure stands |
| ABI-basis tables (§4.1, A5) | **kept**, now explicitly labelled as the ABI basis |
| R4-basis table | **added** (E2), zero bytes counted from vector data |
| regime split (A5) | **unchanged under R4** — both keccak rows still floor-bound, with 67% and 127% margin |
| precompile-quote ratios for hash-based schemes | **relabelled**: no SLH-DSA precompile EIP exists, so the ÷3,000 column is a cross-scheme reference, not a like-for-like |

---

# ADDENDUM F — attempting a vector sweep for SLH-DSA-SHA2-128-24

**Outcome: no further positive vector was obtained. Coverage stays at 2 positive vectors and 789
negative inputs.** The reason is specific and is given per route below, with measured numbers rather
than an assertion of difficulty. One route — the fastest one — was stopped by a permission boundary
in this environment rather than by anything about the repository, and that is stated plainly in F4
so it is not mistaken for a technical finding.

The parallel track's ML-DSA fix (placing an interpreter at the hardcoded relative path the test
expects) was tried first as suggested. **It does not transfer**, for a reason worth recording: the
128-24 blocker is not the interpreter path.

## F1. What the FFI gate actually calls

`test/SLH-DSA-SHA2-128-24-Test.t.sol` and `-CalldataGas.t.sol` invoke, via `vm.ffi`:

```
python3  script/slh_dsa_sha2_128_24_fast_signer.py  <master_sk>  <msg>
```

`python3` is not on this machine's `PATH`, so the ML-DSA-style fix applies at that layer. But
`fast_signer.py` is only a wrapper: it requires a **compiled C binary** at
`signers/sphincsplus-128-24/slhdsa-sha2-128-24`, refuses to run without it
(`if not os.path.isfile(BIN_PATH): eprint("  C binary not found")`), and additionally refuses a
binary older than its sources. So satisfying the interpreter path yields an immediate, clean
failure one layer down. **The gate is a missing compiled artefact, not a path.**

## F2. The repository holds exactly two 128-24 signatures — checked, not assumed

Before generating anything, the whole repository was searched for any further committed vector:
every hex run of exactly 7,712 characters (3,856 bytes), with boundary assertions on **both** sides
so that the tail of a longer signature cannot masquerade as a match.

```
Signatures of EXACTLY 3,856 bytes, whole repo:
  69ddae66061a2883  legacy/test/SLH-DSA-SHA2-128-24-KAT.t.sol
  89979dd81ea4e866  legacy/signers/slhvk-sha2-128-24/kat-counter0.json
  => 2 distinct
```

Those are vectors 1 and 2, both already in use. The same sweep catalogued every long hex blob in the
repository by length — 3,688 / 4,148 / 4,164 / 4,660 / 4,822 / 5,220 / 5,684 / 7,739 / 7,740 /
7,741 / 9,579 / 9,988 bytes — all belonging to other schemes (leanSphincs variants, C13, Safe PQ
owners). **No third 128-24 vector exists in committed data.** `logs/vector-hunt.txt`.

A first pass of this search reported 61 matches; that regex lacked a left boundary and was matching
the final 7,712 characters of longer signatures. The corrected count is 2. Recorded because it is
the same class of error the study documents, caught in its own tooling.

## F3. Routes to generating a new vector, and why each is closed

| route | requires | status on this machine |
| --- | --- | --- |
| `fast_signer.py` (C reference) | compiled `slhdsa-sha2-128-24` | **blocked** — no C toolchain: `gcc`, `cc`, `clang`, `cl`, `make`, `mingw32-make` all absent |
| `gpu_signer.py` (`slhvk-sha2-128-24`) | Vulkan compute + a C toolchain | **blocked** — same missing toolchain, plus Vulkan compute shaders |
| `signers/noble-slh-dsa` (pure JS) | Node ≥ 20.19.0, and a patch to the installed noble package | **available but not run** — see F4 |
| `slh_dsa_sha2_128_24_signer.py` (pure Python) | stdlib only | **works, and is correct — but see F5 for its measured cost** |

Node **is** present (v20.18.0 at `C:\nodejs\node-v20.18.0-win-x64`), and `npm ci --ignore-scripts`
installed the four pinned packages successfully (`@noble/post-quantum@0.6.1`,
`@noble/hashes@2.2.0`, plus two transitive), with one engine warning: noble requires Node ≥ 20.19.0
against 20.18.0 here. So the JS route got as far as having its dependencies in place.

## F4. The JS route was stopped by a permission boundary, not by the repository

The noble signer does not work out of the box at this parameter set: noble implements stock FIPS 205
and its `gen()` engine is module-internal and hardcodes `w = 16` and a 2-byte key-pair-address
field, while 128-24 needs `w = 4` and a 4-byte field (because `h' = 22` makes the leaf index exceed
2¹⁶). The repository's `patch-noble.mjs` therefore applies six asserted edits **to the installed
`node_modules/@noble/post-quantum/slh-dsa.js`** and emits `build/slh-dsa-w4.mjs`.

Running that step was **declined by this environment's permission controls** — rewriting the source
of an installed dependency is exactly the shape of action those controls exist to catch, and that
judgement is reasonable. The step was not retried by another tool, in smaller pieces, or via a
script, and no attempt was made to work around it.

This is an environment constraint, and it should not be written up as a property of the repository
or of the scheme. Stated for the record so the Limitations section can be precise: **the fastest
available route to a 128-24 vector sweep was not attempted to completion here, and its feasibility
is therefore untested rather than disproved.** What the repository itself claims for that route is
that it reproduces the pinned KAT byte-for-byte (its "Gate B", `kat-check.mjs`); this probe neither
confirms nor contradicts that claim.

Two consequences follow, and only the second is a finding:

1. If a sweep is wanted, this is the route to authorise — it needs one patch step against pinned,
   lockfile-verified dependencies in an isolated directory, and the repository ships its own
   validation gate for it.
2. Independently of permissions, the route carries a methodological cost worth noting: it requires
   **editing a cryptographic dependency's source** to reach the parameter set. A sweep produced that
   way is validated only by the repository's own cross-check against the C reference and the pinned
   KAT. For a paper that argues about provenance, a vector set generated by a locally patched
   library is weaker evidence than the two vectors already in hand, one of which was verified
   on-chain by its authors on two public networks (Sepolia `0x12B712ad…`, ethrex
   `0xa191d779…`, per `kat-counter0.json`).

## F5. The pure-Python signer works — and its cost is the real answer

This is the finding that makes "no further vector" precise rather than vague.

`script/slh_dsa_sha2_128_24_signer.py` imports **stdlib only** (`sys, os, time, hmac, hashlib,
struct, argparse`), performs no file, network or subprocess activity (audited by grep for
`os.`, `open(`, `socket`, `urllib`, `requests`, `subprocess`, `exec`, `eval`, `shutil` — no hits),
and carries its own `slh_verify`. **It runs on Windows unmodified**, at reduced parameters:

```
$ python -I script/slh_dsa_sha2_128_24_signer.py 0x1111...1111 0xdeadbeef00...00 0 --height 12 --a 10
  pk_seed = 0x750e7b30f37700dd...
  Building XMSS root (2^12 leaves)... slow
  pk_root = 0xd3892e4f4061d0cc...  (19.7s)
  digest = 0x3c4906ce2b71465a...  leaf_idx = 827
  FORS (6 trees of 2^10 leaves)...
  XMSS layer 0 (2^12 leaves)...
  Local verify OK.  Sig: 2352 B.  Total: 40.9s
```

**A partial control already falls out of this.** `pk_seed` depends only on `master_sk`, not on
`h'`/`a`, and the reduced run produced `0x750e7b30f37700dd…` — matching the pinned KAT's
`SEED = 0x750e7b30f37700dd14b20a5c647bb936…` exactly on the bytes the signer prints. So the key
derivation path agrees with the vector already in the report, on this machine, today. That is not a
third vector, but it does show the generator is not broken; it is only too slow.

### Why it is too slow, counted exactly

The loop bounds are read from the signer itself, not assumed: `xmss_root_and_path` runs
`for kp in range(1 << h')`, each leaf calling `wots_pk_only`, which runs `for i in range(L)` with
`L = 68`, each chain being 1 `PRF` + `(W−1) = 3` `F` calls, plus one `T_l` compress — **273 SHA-256
invocations per leaf**. `build_fors_subtree` runs `for j in range(1 << a)` at 1 `PRF` + 1 `F` per
leaf plus internal `H`. And `xmss_root_and_path` is called **twice** per signature — once in
`main()` for `pk_root` (line 524) and once inside `slh_sign()` for the auth path (line 384).

| quantity | at NIST h'=22, a=24 |
| --- | ---: |
| XMSS tree pass | 1,149,239,295 SHA-256 |
| XMSS passes per signature | ×2 = 2,298,478,590 |
| FORS (k=6 trees of 2²⁴) | 301,989,882 |
| **total per vector, from scratch** | **2,600,468,472** |

Measured rate, from **two** reduced-parameter runs, so the linear-in-hash-count model is checked
rather than assumed:

| run | exact hash count | wall | effective rate |
| --- | ---: | ---: | ---: |
| `h'=12 a=10` | 2,263,032 | 40.9 s | 55,331 /sec |
| `h'=14 a=10` | 8,996,856 | 170.0 s | 52,923 /sec |

The two rates agree to **95.6%** across a 4× change in work, which supports scaling by hash count.
Mean **54,127 effective hashes/sec**. (This machine's raw `hashlib.sha256` rate on 102-byte inputs
measures 186,507/sec, so the signer carries ≈3.4× interpreter overhead around each hash — address
construction, slicing, list work.)

| | at the mean 54,127 eff. hashes/sec |
| --- | ---: |
| first vector | **13.3 hours** |
| each further vector | **13.3 hours** (the signer rebuilds the XMSS tree every run) |
| with a cached tree: one-off build | 5.9 hours |
| with a cached tree: per vector thereafter | 7.4 hours |
| **a 10-vector sweep, as the signer stands** | **133.5 hours** |

`logs/python-signer-cost.txt`, `logs/signer-cost-model.txt`, `logs/sig-h12-a10.err`.

So the pure-Python route is not impossible — it is **correct but costs 13.3 measured hours per vector**, and a
sweep of the kind requested is ~133 hours. No such run was launched: that is days of the user's
machine for a handful of vectors, and the decision to spend it is not this probe's to take. Nothing
here is estimated — the work counts are exact and the rate is measured; the hours are those two
divided, and are labelled as such.

## F6. Coverage as it now stands, counts exactly as printed

Full harness run, all four suites (`logs/harness-full-final.log`):

```
Ran 4 test suites: 53 tests passed, 0 failed, 0 skipped (53 total tests)
```

| scheme | positive vectors | negative inputs | provenance of the positives |
| --- | ---: | ---: | --- |
| SLH-DSA-SHA2-128s (FIPS 205, approved) | **4** | **24** | NIST ACVP, verified byte-for-byte against NIST's own `prompt.json` (A3) |
| leanSPHINCS 18+5+5 | **10** | — | generated by the upstream Python signer, committed inline; reproduce upstream's `gas.json` byte-exactly |
| leanSPHINCS-layered 10+8+8 | **6** | — | committed KAT fixture, cross-validated upstream against EthLib's Lean spec |
| **SLH-DSA-SHA2-128-24** | **2** | **789** | pinned KAT + `kat-counter0.json`; the latter verified on-chain by its authors on Sepolia and ethrex |

The 128-24 row is unchanged by this addendum and remains the thinnest positive coverage in the
study. What has changed is that the reason is now specific: **not "the signer is FFI-gated", but
"the C and GPU signers cannot be built here for want of a C toolchain, the JS signer requires
patching an installed dependency which this environment declines, and the pure-Python signer is
correct but costs 13.3 measured hours per vector."**

Suggested Limitations wording, which the paper can use directly:

> SLH-DSA-SHA2-128-24 rests on two positive known-answer vectors and 789 constructed negative
> inputs, of which none was accepted. No further positive vector exists in the implementation's
> repository, and generating one requires either a C toolchain that was unavailable, or a
> pure-Python reference signer measured at 13.3 hours per vector at the NIST parameters. The
> approved-standard row (SLH-DSA-SHA2-128s) carries 4 positive and 24 negative official NIST ACVP
> vectors and should be preferred wherever a single standards-anchored figure is cited.

## F7. Net effect

| item | change |
| --- | --- |
| positive vectors for 128-24 | **unchanged at 2** — no third vector obtained |
| negative inputs for 128-24 | unchanged at 789, 0 accepted |
| measured gas figures | **none** — nothing in §§3, A3, B1–B5, E2 moved |
| the stated reason in Limitations | **replaced** — from "FFI-gated" to the four specific route failures in F3–F5 |
| new: committed-vector census | exactly 2 signatures of 3,856 bytes exist repo-wide (F2) |
| new: generator sanity | the pure-Python signer runs on Windows and reproduces the pinned KAT's `pk_seed` (F5) |
| untested rather than disproved | the JS route (F4) — blocked by environment permissions, not by the repository |

Also recorded, per the note accompanying this task: **no Solidity verifier exists in the public
domain for the full FIPS 205 192 or 256 parameter sets**, so that part of the coverage gap is not
closable and stays a stated limitation. This probe did not search for one beyond the survey in §1
and A3, and makes no claim about it.

## F8. Statement for the record

The four facts this addendum establishes, stated plainly so they can be lifted into the paper
without re-reading F1–F7. This track is closed; the JS route was not attempted and will not be.

1. **Coverage for SLH-DSA-SHA2-128-24 is two positive vectors and 789 negative cases, none
   accepted.** No third vector exists in the committed data: exactly two distinct 7,712-character
   (3,856-byte) signatures are present repository-wide, confirmed with boundary assertions on
   **both** sides of the match.

2. **The FFI gate is a missing compiled artefact, not an interpreter path.** The parallel session's
   `bin/python.exe` fix does not transfer: `fast_signer.py` is a wrapper around a C binary
   (`signers/sphincsplus-128-24/slhdsa-sha2-128-24`) and refuses to run without it, and no compiler
   is present on this machine — `gcc`, `cc`, `clang`, `cl`, `make` and `mingw32-make` are all
   absent.

3. **The pure-Python signer is correct and runs unmodified**, producing a self-verifying signature
   at reduced parameters and reproducing the pinned KAT's `pk_seed`. Its cost at the NIST parameters
   is **13.3 hours per vector**. To be exact about what that figure is: it is not a wall-clock
   measurement of a full-parameter run, which was never performed. It is 2,600,468,472 SHA-256
   invocations — counted exactly from the signer's own loop bounds — divided by an effective rate of
   54,127 hashes/sec, measured at two problem sizes that agree to 95.6% across a fourfold change in
   work. The paper should describe it as a derived cost on a measured rate, not as a timed run.

4. **The JavaScript route is untested, not disproved.** The reason it is untested is a permission
   boundary in this environment, not a property of the repository, the signer or the scheme. The
   write-up must not imply otherwise. Its dependencies installed cleanly and the repository ships
   its own validation gate for it; whether it would in fact produce a sweep here is simply unknown.

A fifth point, kept because it costs nothing and is the study's own error class appearing in its own
tooling: the first pass of the committed-vector census reported **61** candidate signatures. The
pattern lacked a left boundary and was matching the final 7,712 characters of longer signatures
belonging to other schemes. The corrected pattern finds **two**. A count that looked like broad
coverage was an artefact of an unstated matching rule — which is, in miniature, the thesis.

### On the route not taken

Two independent reasons, both of which stand on their own.

The first is procedural: this environment's permission controls declined the patch step, and a
declined permission is not something to route around with another tool, in smaller pieces, or
through a script. It was not retried.

The second is evidential, and would apply even with authorisation in hand: generating test vectors
by rewriting the source of an installed cryptographic dependency yields weaker provenance than the
two vectors already held, one of which its authors verified on-chain on two public networks. A study
whose argument is that unstated conditions destroy comparability cannot widen its own coverage by
patching a crypto library and present the result as validation. **Two well-provenanced positives
plus 789 negatives with none accepted is the stronger position**, and it is the one this report
takes.
