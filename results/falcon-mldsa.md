# Post-quantum signature verification on the EVM — gas measurement feasibility probe

Status: exploratory probe, completed. Purpose was to establish (a) whether published
gas figures for on-chain PQ signature verification reproduce at all, and (b) whether a
full multi-scheme benchmark harness is tractable on the available hardware.

Every number below was produced by a command run on this machine and copied from its
output. Nothing here is estimated or extrapolated. Where a figure could not be
measured it is marked *not measured*, not filled in from a publication.

## 1. Environment and toolchain

| Item | Value |
| --- | --- |
| OS | Windows Server 2022 Standard, 10.0.20348 |
| Shell | Git Bash (MSYS2) and PowerShell both available; all runs via Git Bash |
| Foundry | `forge` 1.10.1, commit `7c15a1dd0ca75f2b4d6d7961ac55aacbe5cf6378`, build 2026-11-26 |
| Foundry install method | prebuilt `foundry_v1.10.1_win32_amd64.zip` from the GitHub release, SHA-256 verified against the published `.sha256` (`997c006f…46d8e`), unzipped to a local folder and put on `PATH` |
| Solidity compiler | `0.8.25+commit.b61c2a91`, fetched automatically by `forge` |
| Python | 3.12.7 (used only for file generation and parsing, always with `-I`) |
| Node / npm | v20.18.0 / 10.8.2 (present, not needed) |
| Disk before | 43 GB free; whole probe consumed well under 1 GB |

`foundryup` was **not** used. It is a shell installer that mutates the user profile and
re-resolves toolchains on every invocation, which is the opposite of what a reproducible
measurement wants. The pinned, checksum-verified release archive was used instead. This
is the recommended approach for the real harness too: it makes the Foundry version a
declared input rather than whatever `foundryup` resolved on the day.

Note: a `solc` 0.9.0 was already on `PATH` from a Python package. It was not used and
must not be — none of the verifiers surveyed compile under 0.9.x. Foundry ignores the
`PATH` compiler and manages its own, which is another reason to prefer it here.

## 2. Implementations surveyed

| Repository | Scheme(s) | Licence | Used | Reason |
| --- | --- | --- | --- | --- |
| `ZKNoxHQ/ETHFALCON` @ `70ba38a0` | Falcon-512 (NIST), ETHFALCON, Epervier, ETHEpervier | MIT | **yes** | permissive, ships NIST KAT `.rsp` files, has both a NIST-compliant and an EVM-friendly variant in one tree |
| `fireblocks-labs/evm-ml-dsa-verifier` @ `cca262b5` | ML-DSA-44 | MIT | **partly** | builds and its component tests pass, but end-to-end verification is blocked on Windows (§4.7) |
| `ruslan-ilesik/poqeth` | W-OTS+, XMSS, SPHINCS+, MAYO | **none stated** | no | no licence file, so it cannot go into a released harness; and it covers neither ML-DSA nor Falcon, so it is out of scope for the two schemes targeted here. Its `data/*/results.csv` files hold the paper's own gas numbers and would be a good re-measurement target later |
| `nlordell/pqkeys` | vendors the Fireblocks ML-DSA verifier | LGPL-3.0 | no | derivative of a source already in the set; copyleft complicates redistribution |

`ZKNoxHQ/ETHDILITHIUM` (ML-DSA, MIT) was identified as a lead but not cloned, on the
grounds that one ML-DSA implementation (Fireblocks) was already queued and the Falcon
side had already produced a complete result set.

Cloned code was treated as untrusted: each repository went into its own empty
subdirectory, every build/test config was read before anything was executed, and all
Python ran with `-I`. The Fireblocks project sets `ffi = true` in its default profile
(its tests shell out to a Python reference implementation), so it was built with
`FOUNDRY_FFI=false` in the environment.

## 3. Correctness before cost — the test-vector result

This is the load-bearing result of the probe. A gas figure from an implementation that
has not been shown to verify a real signature is not worth recording.

```
forge test --match-path "test/*KAT_file.t.sol" -vv
```

| Suite | Vectors | Result |
| --- | --- | --- |
| `falcon_KAT_file.t.sol` — NIST Falcon-512 against `falcon512-KAT.rsp` | 100 | **100 / 100 pass** |
| `ethfalcon_KAT_file.t.sol` — ETHFALCON against `ethfalcon512-KAT.rsp` | 100 | **100 / 100 pass** |

`Suite result: ok. 2 passed; 0 failed; 0 skipped` for both, 200 `PASSED: Test vector N`
lines and zero `FAILED` lines. These are the official NIST Known Answer Test vectors
parsed from the wire format at run time, not pre-digested fixtures.

### 3.1 A Windows-specific reproducibility defect, found and fixed

On the first run both all-vector tests failed with `Total test vectors found: 1`. Cause:
Git's global `core.autocrlf=true` rewrote the KAT `.rsp` files to CRLF on checkout, and
the test's `splitByDoubleNewline` parser splits on `"\n\n"`, which no longer matches.
The repository ships no `.gitattributes`, so this happens on any Windows checkout with
the common default.

The failure mode is the dangerous kind: `test_verifyKATVector0` still **passed**, and the
all-vector test still printed `Passed: 1 / 1`. A reader skimming for green would conclude
the verifier was validated against 100 vectors when it had seen one. Fixed by setting
`core.autocrlf=false` for that clone and re-checking out the three KAT files; the working
tree then matched the git blob byte for byte (1,250,115 bytes, versus 1,251,123 with CRLF).

This belongs in the paper as an instance of the general argument, not as a footnote: the
measurement environment silently changed what was being validated, and the harness
reported success anyway.

## 4. Measured gas

All figures: solc 0.8.25, `optimizer = true`, `optimizer_runs = 10000`,
`evm_version = cancun`, `via_ir = false`, Foundry 1.10.1. Input is NIST KAT vector 0
(pk 897 B, compressed sig 691 B, message 33 B) unless stated. "exec gas" means a
`gasleft()` delta measured inside the test, which excludes the 21,000 intrinsic
transaction cost and all calldata gas.

### 4.1 Verification, by declared boundary

| # | Scheme / variant | Compliance | Key expansion | Sig decompression | Account | Calldata | exec gas |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | Falcon-512 | NIST-compliant | outside | outside | warm | excluded | **3,770,636** |
| 2 | Falcon-512 | NIST-compliant | **inside** | **inside** | first touch | excluded | **4,713,576** |
| 3 | Falcon-512, ERC-7913 entry point | NIST-compliant | outside (key pre-registered via `setKey`, read back from contract code inside) | outside | first touch | excluded | **3,685,406** |
| 4 | ETHFALCON-512 | **EVM-friendly** | outside | outside | warm | excluded | **1,419,904** |
| 5 | ETHFALCON-512, ERC-7913 entry point | EVM-friendly | outside (key pre-registered via `setKey`, read back from contract code inside) | outside | first touch | excluded | **1,334,625** |
| 6 | ETHEpervier (pubkey recovery) | EVM-friendly | n/a (recovers key) | inside | first touch | excluded | **1,576,883** |

Rows 1–6 are from the repository's own `test/Benchmarks.t.sol`, reproduced locally.
Rows 2 and 4 are the two figures most often quoted in the literature, and they differ by
**3.3×** for the same signature scheme on the same machine. Neither is wrong; they answer
different questions.

### 4.2 Component costs — where the NIST/EVM gap actually comes from

| Component | exec gas |
| --- | --- |
| hash-to-point, NIST (SHAKE256 in Solidity) | **2,184,166** |
| hash-to-point, EVM-friendly (keccak-based) | **93,811** |
| NTT (forward) | 497,562 |
| iNTT | 529,086 |
| signature decompression from wire format | 450,514 |
| decompression + NTT-compact | 944,714 |
| Falcon core (verification arithmetic only) | 1,314,942 |

The single component `hash-to-point` accounts for 2,090,355 gas of difference between the
NIST and EVM-friendly variants, against a measured end-to-end difference of 2,350,732
(row 1 − row 4). **The compliant-vs-friendly gap is almost entirely SHAKE256-in-Solidity.**
The NIST hash-to-point alone (2.18M) costs more than the entire EVM-friendly verification
(1.42M). Any comparison that does not state which hash is used is not comparing verifiers.

### 4.3 Per-call external costs (`forge test --gas-report`)

| Contract | Function | Gas |
| --- | --- | --- |
| `ZKNOX_falcon` | `verify(bytes,bytes,uint256[],uint256[])` | 3,685,937 – 3,687,870 |
| `ZKNOX_falcon` | `verify(bytes,bytes32,bytes)` (ERC-7913) | 3,684,279 |
| `ZKNOX_falcon` | `setKey` | 293,894 |
| `ZKNOX_falcon` | deployment | 2,355,612 (10,709 bytes) |
| `ZKNOX_ethfalcon` | `verify(bytes,bytes,uint256[],uint256[])` | 1,335,213 |
| `ZKNOX_ethfalcon` | `verify(bytes,bytes32,bytes)` (ERC-7913) | 1,333,506 |
| `ZKNOX_ethfalcon` | `setKey` | 293,894 |
| `ZKNOX_ethfalcon` | deployment | 1,587,216 (7,164 bytes) |
| `ZKNOX_ethepervier` | `recover` | 1,561,394 |
| `ZKNOX_ethepervier` | deployment | 991,615 (4,393 bytes) |

Note that `--gas-report` figures sit *below* the matching `gasleft()` figures (e.g.
3,685,937 vs 3,770,636): the gas report measures the callee frame only, while a
`gasleft()` delta in the caller also pays for marshalling the arguments into memory.
That is a seventh boundary, and it is never declared in any publication reviewed.

### 4.4 Cold vs warm storage — not a cost axis here

Measured directly with `vm.record()` / `vm.accesses()` on the four-argument entry point
`verify(bytes,bytes,uint256[],uint256[])`:

```
F3 storage slots read by verify() : 0
F3 storage slots written          : 0
```

That entry point performs **zero** storage accesses: the public key arrives as an
argument, so the cold/warm *storage* distinction does not apply to it at all. What does
exist is a one-time key-registration cost — `setKey` at **293,894 gas**.

The ERC-7913 entry point `verify(bytes,bytes32,bytes)` is different in kind: `setKey`
stores the expanded key as contract code (SSTORE2) and `verify` reads it back *inside*
the measured region via code access rather than `SLOAD`, which `vm.accesses` does not
report. So rows 3 and 5 of §4.1 do contain a cold code-read that rows 1 and 4 do not —
yet they measure ~85,000 gas **cheaper** (3,685,406 vs 3,770,636; 1,334,625 vs
1,419,904), because the caller passes a fixed-size `uint256[32]` instead of two dynamic
arrays and so marshals less memory. Two boundary differences of opposite sign, netting
out to about 2 %: a worked example of why single-number comparisons fail. Designs that
deploy a large expanded key as code pay a one-time deposit cost instead of `setKey`;
that cost was not measured here (§6).

Cold vs warm *account* access was measured as first-versus-subsequent call in the same
frame at a low memory high-water mark:

```
F1 call #1 (verifier account COLD): 4,713,582
F1 call #2 (WARM)                 : 4,718,323
F1 call #3 (WARM)                 : 4,723,319
```

The later calls are *more* expensive, by ~5,000 gas each, which is memory growth, not
account warmth. The ≤2,500 gas cold-account premium is not resolvable against that noise.

**`vm.cool` must not be used to measure this.** Calibrated against a trivial callee where
the answer is known (cold 2,600 vs warm 100, so +2,500 expected):

```
trivial callee warm STATICCALL cost: 7,258
trivial callee after vm.cool      : 5,255
```

A delta of **−2,003** where physics requires **+2,500**. In Foundry 1.10.1 this cheatcode
does not produce a cold-account charge in a `gasleft()`-measured region. `--isolate` is
not a substitute either: re-running the suite under `--isolate` returned numbers
identical to the default run, because it changes test-level gas attribution and not
`gasleft()` deltas. A harness that needs true cold/warm accounting has to measure at the
transaction level with an explicit access list.

### 4.5 Calldata, and the floor that EIP quotes omit

For the NIST wire format (pk 897 B + compressed sig 691 B + message), encoded as a call:

| Quantity | Value |
| --- | --- |
| calldata | 1,860 bytes |
| EIP-7623 tokens (1/zero byte, 4/non-zero) | 6,645 |
| exec gas | 4,713,582 |
| tx standard = 21,000 + 4·tokens + exec | **4,761,162** |
| tx floor = 21,000 + 10·tokens | 87,450 |
| billed = max(standard, floor) | **4,761,162** |
| calldata share of billed | **0.56 %** |

So for *pure-Solidity* verifiers, calldata is a rounding error and omitting it changes a
published figure by well under 1 %. This cuts against the assumption that calldata is a
major term, and it is worth stating plainly.

The picture inverts completely for a precompile. Using the draft EIP-8052 price of 3,000
gas for Falcon verification with the same wire-format calldata:

| Quantity | Value |
| --- | --- |
| quoted precompile price | 3,000 |
| tx standard = 21,000 + 4·tokens + 3,000 | 51,040 |
| tx floor = 21,000 + 10·tokens | **88,600** |
| billed | **88,600** |
| billed ÷ quoted | **29.5×** |

A transaction invoking a Falcon precompile cannot cost less than ~88,600 gas,
because the EIP-7623 calldata floor dominates by a factor of 29.5. **[Superseded — see
Addendum F §F.2: the figures in this table use the R1 basis, an ABI-encoded call that also
double-counts the message. On the R4 basis a precompile actually receives — raw bytes, no ABI
framing — the floor is 84,340 and the ratio 28.1×. The 3,000 gas is EIP-8052's
`FALCON_HASH_TO_POINT` 1,000 plus `FALCON_CORE` 2,000, not a single precompile.]** The precompile prices
quoted in draft EIPs (EIP-8052 3,000 for Falcon; EIP-8355 6,500/9,000/13,500 for
ML-DSA-44/65/87) are execution prices for the verification itself and are
not transaction costs. **[Corrected — see Addendum G: an earlier version of this sentence
attributed a 4,500 gas ML-DSA-44 price to EIP-8051. EIP-8051 does not price ML-DSA-44 at
all and excludes it by name.]** Comparing them directly against a ~1.4M or ~4.7M Solidity figure,
as several summaries do, compares two different quantities.

### 4.6 Two undeclared boundaries discovered by the probe

These were not on the original list of boundary conditions. Both were found by trying to
reconcile the probe's own numbers with the repository's, and both move the measurement by
more than the difference between several published figures.

**(a) The harness's memory high-water mark.** An independent harness was written that
reads KAT vector 0 from the `.rsp` file at run time instead of using inline literals.
Same vector, same contracts, same compiler settings, same measured region — and the number
came out ~556k gas higher. The cause is EVM memory-expansion gas, which is charged on the
frame's high-water mark and grows quadratically: reading a 1.25 MB file into EVM memory
makes every later allocation inside the measured region far more expensive. Isolated:

| Variant | free-memory pointer before measuring | exec gas | Δ vs inline |
| --- | --- | --- | --- |
| inline hex literal | 38,404 B | **4,713,598** | — |
| after `vm.readFile` of the 1.25 MB KAT file | 2,502,596 B | **5,082,087** | +368,489 |
| after read **and** split into 102 substrings | 3,760,516 B | **5,267,428** | **+553,830** |

The inline-literal figure reproduces the repository's own `testBenchVerifyNISTCompliant`
result (4,713,576) to within **22 gas**. So the entire half-million-gas discrepancy was an
artefact of how the harness obtained its input — **+11.7 % on the same verifier, same
vector, same boundary.** Any harness that loads vectors from disk, which a reproducible
harness must, silently inflates every figure it reports unless it resets memory or
measures in a fresh frame.

**(b) Which test vector was used.** At one fixed boundary (full wire format, expansion and
decompression inside), across the first 10 NIST KAT vectors:

| | exec gas |
| --- | --- |
| min (vector 0, mlen 33, sig 691 B) | 5,239,795 |
| max (vector 9, mlen 330, sig 988 B) | 5,628,627 |
| mean | 5,427,071 |
| **spread** | **388,832 (7.4 %)** |

Falcon signatures are variable-length after compression and the message length varies, so
the cost rises monotonically with message and signature size. A paper that quotes a single
Falcon gas number without naming the vector has an undeclared ±4 % on it. Note that the
official KAT file deliberately varies `mlen` from 33 to 3,300, so "we used the NIST KAT
vectors" does not pin this down either — only "vector N" does.

### 4.7 ML-DSA-44 (Fireblocks): builds, component tests pass, end-to-end blocked

`fireblocks-labs/evm-ml-dsa-verifier` @ `cca262b5`, MIT, solc 0.8.30, `via_ir = true`,
`optimizer_runs = 10000`, `evm_version = osaka`.

**The build succeeded** (`EXIT=0`), after about 62 minutes of wall time on this machine.
It was confirmed to be progressing rather than hung part-way through (the `solc-0.8.30`
process was resident at 729 MB and still accumulating CPU). The via-IR pipeline over 87
files including a 62 KB `Decode.sol` and a 52 KB `Ntt.sol` is simply slow.

Running the fourteen suites that do not require `vm.ffi`: **97 of 98 tests pass.** That
establishes the verifier's kernels are functional on this platform — SHAKE-256 KATs,
NTT/inverse-NTT equivalence sweeps, Barrett reduction, hint decoding and `sampleInBall`
all pass, several as 256-run fuzz tests.

Measured component costs (`gasleft()` brackets, same settings):

| Component | gas |
| --- | --- |
| `unpackZStrict` (2304 B) | 138,599 |
| `unpackZPacked` (shipped variant) | 82,834 |
| `useHintFast2` (+ `w1Encode`) | 166,284 |
| `nttFwV3` | 45,753 |
| `nttInvV3` | 54,473 |
| four transforms (the verifier's budget) | 217,676 |
| `shake256` 832 B → 32 B (7 permutations) | 341,724 |
| `shake256Fast170` 832 B → 32 B (7 permutations) | 319,752 |
| `sampleInBall` end-to-end (incl. 1 permutation) | 71,355 |
| `macCompactLazy` (1 of 16) | 14,211 |

**But no end-to-end ML-DSA-44 verification figure was obtained,** and none is reported.
Every suite that verifies a complete signature against a real vector — `KAT_MLDSA44`,
`ACVP_MLDSA44`, `E2E`, `SEC2_Wycheproof`, `PROFILE_E2E` — obtains its fixtures through
`vm.ffi`, which shells out to the repository's Python reference implementation. The
command is hardcoded as:

```
"pythonref/myenv/bin/python" "tools/fixtures/kat_build.py" <shard>
```

That is a POSIX virtualenv layout. On Windows a virtualenv places the interpreter at
`myenv/Scripts/python.exe`, so the path cannot resolve, and no `myenv` exists in the clone
at all. The observed failure is exactly that:

```
vm.ffi: failed to execute command "pythonref/myenv/bin/python" "pythonref/sig_sol.py" ...
The system cannot find the path specified. (os error 3)
```

To measure ML-DSA-44 end to end would need **either** WSL or a Linux host, **or** creating
the virtualenv plus patching the hardcoded interpreter path in every test that calls
`vm.ffi` (16 call sites across 14 files). Patching a verifier's test harness to obtain its
own test vectors is not something to do casually in a probe whose whole subject is
measurement integrity, and on Windows it is the larger of the two jobs. **Recommendation:
measure ML-DSA on Linux or under WSL rather than patching.** This is the clearest
platform-specific finding of the probe.

A related safety note: setting `FOUNDRY_FFI=false` in the environment did **not** override
`ffi = true` in the project's `foundry.toml` — the `vm.ffi` call was still attempted, as
the error above shows. What actually prevented host execution was the broken interpreter
path, not the intended guard. Anyone running untrusted verifier repositories should not
rely on that environment variable; edit the profile or run with an explicitly overridden
config instead.

## 5. Comparison with published figures

| Published claim | Source type | This probe | Assessment |
| --- | --- | --- | --- |
| Falcon-512 ~1.55M, "EVM-friendly" | arXiv 2611.08108 | **1,419,904** exec (1,335,213 call-only) | **Reproduces.** Within 8 % of the quoted figure; residual is boundary choice |
| ETHFALCON 1,480,158 "execution gas" | NVMpy repo baseline | **1,419,904** | **Reproduces.** 4 % apart, consistent with a different commit |
| Falcon-512 ~4.8M, "NIST-compliant" | arXiv 2611.08108 | **4,713,576** | **Reproduces.** Within 2 % |
| Falcon-512 ~6.6M, pure Solidity | academic paper | 4,713,576 (compliant) | Not reproduced at that level. Plausibly an earlier commit or a SHAKE implementation less optimised than the current one; the NIST hash-to-point at 2.18M is where such a difference would live |
| ETHFALCON ~1.9M | ZKNox post, Mar 2025 | 1,419,904 | Consistent with the repo having been optimised since; the same post's 8.8M ETHDILITHIUM figure is of that vintage too |
| Falcon-512 ~500M | older claim | 4,713,576 | **Not reproduced.** Two orders of magnitude away from any boundary measured here. Not explicable as a boundary difference |
| Falcon precompile 3,000 | draft EIP-8052 (1,000 hash-to-point + 2,000 core) | 84,340 billed minimum (Addendum F, R4) | Not comparable as stated: the quote is an execution price, the floor is 28.1× it |
| ML-DSA-44 1.23M / 8.09M / 13.5M | Fireblocks blog / prior best / academic | *not measured end-to-end* | Build and component tests pass (§4.7); the end-to-end path is `vm.ffi`-gated and unreachable on Windows. Neither confirmed nor contradicted |

The headline: **the Falcon numbers that declare their boundary all reproduce within
2–8 %.** The spread in the literature is not measurement error and not hardware — it is
boundary choice, and for Falcon the dominant term is which hash-to-point is used
(2.18M vs 0.09M), followed by whether public-key expansion is inside the measured region
(944,714 for expansion + decompression).

## 6. What could not be done, and why

1. **No end-to-end ML-DSA-44 verification cost was measured** — see §4.7. The tree builds
   and 97 of 98 component tests pass, but every suite that verifies a complete signature
   against a real vector is gated behind `vm.ffi` with a hardcoded POSIX interpreter path.
   **The 1.23M ML-DSA-44 claim is therefore neither confirmed nor contradicted here.**
2. **Cold/warm account access was not cleanly isolated** — see §4.4. `vm.cool` is
   demonstrably unusable for it in Foundry 1.10.1 and `--isolate` does not affect
   `gasleft()` deltas. Resolving this needs transaction-level measurement.
3. **The Fireblocks ~4.1M one-time key-deposit cost was not verified**, since it depends
   on the build above. Only ETHFALCON's `setKey` (293,894) was measured.
4. **`ZKNoxHQ/ETHDILITHIUM` was not attempted** — a deliberate scope decision, not a failure.
5. **poqeth was not built** — no licence, and its schemes are out of scope (§2).
6. **No on-chain or cross-client measurement.** Everything here is `revm` under Foundry.
   Whether `geth`, `reth` and `besu` price these identically is a separate question and is
   the one that actually matters for the node-DoS framing.
7. **The 6.6M and 500M figures were not traced to their commits.** Confirming the
   explanation in §5 would mean checking out the historical revisions and re-measuring.

## 7. Verdict on tractability

**A full harness is clearly tractable on this machine, and the probe has already produced
more than a feasibility answer.** Foundry installs on Windows Server 2022 from a pinned,
checksum-verified archive with no system changes; disk use is under 1 GB against 43 GB
free, which is the constraint that ruled out on-chain measurement studies; and the entire
Falcon result set above — four variants, six boundaries, 200 passing NIST KAT vectors and
two newly identified boundary conditions — was produced in a single session. Measurement
runs take seconds once built. The real cost is compilation: 9 minutes for ETHFALCON and
62 for the via-IR Fireblocks tree, which means the harness should build each
implementation once into a cached artifact set and run measurements against that, rather
than rebuilding per run.

The honest scope note is that the multi-scheme claim still rests on one completed scheme.
Falcon is done across four variants and six boundaries. ML-DSA-44 builds and passes 97 of
98 component tests, which is most of the way there, but its end-to-end verification is
unreachable on Windows (§4.7) — so the second scheme is blocked on platform, not on build
time or capability. That is a cheap fix (WSL or a Linux host) but it is a real
prerequisite, and it should be settled before the harness design is frozen, because it
determines whether the harness can be Windows-native at all. On present evidence it
cannot: it should target Linux, with Windows as a consumer of the results.

Two findings suggest the paper's contribution is stronger than "collect numbers under one
boundary". First, the boundary conditions originally enumerated are incomplete: the
harness's own memory high-water mark (+11.7 %) and the choice of test vector (7.4 %) both
exceed the gap between several published figures, and neither appears in any methodology
section reviewed. Second, the measurement tooling is itself unreliable in a way that is
easy to miss — `vm.cool` reported a cold-access delta of the wrong sign, and a CRLF
checkout quietly reduced a 100-vector validation to one vector while still printing
success. A harness that declares its boundary but does not calibrate its instruments
would reproduce exactly the problem the paper is about. Recommended additions to the
planned design: pin and checksum the toolchain; record solc version, optimizer runs,
`via_ir` and `evm_version` per row; name the test vector per row; measure in a fresh
frame or report the memory high-water mark; ship a `.gitattributes`; and include
calibration tests that assert known costs so a broken cheatcode fails loudly instead of
silently shifting every number.

## 8. Reproducing this

```
# toolchain (pinned, checksum-verified)
tools/foundry/forge --version        # 1.10.1, 7c15a1dd

# ETHFALCON @ 70ba38a0
cd repos/ethfalcon
git config core.autocrlf false        # REQUIRED on Windows, see 3.1
git submodule update --init --recursive --depth 1
forge build                          # ~9 min, solc 0.8.25, optimizer runs=10000, cancun

forge test --match-path "test/*KAT_file.t.sol" -vv     # 200/200 NIST KAT vectors
forge test --match-path test/Benchmarks.t.sol -vv      # table 4.1 and 4.2
forge test --match-path test/Benchmarks.t.sol --gas-report   # table 4.3
forge test --match-path test/Probe4.t.sol -vv          # memory high-water, 4.6(a)
forge test --match-path test/Probe2.t.sol -vv          # vm.cool calibration + vector spread
forge test --match-path test/Probe5.t.sol -vv          # cold/warm, storage, calldata

# ML-DSA-44 @ cca262b5 (builds; end-to-end blocked on Windows, see 4.7)
cd ../fireblocks-mldsa
git config core.autocrlf false
git submodule update --init --recursive --depth 1
forge build                                          # ~62 min, solc 0.8.30, via_ir, osaka
forge test --match-path "test/{Stages,Kernels,NttMicro,FV_Kernels,FV3_NttLaneBounds,\
FV6_NttRegionCoverage,SEC_sampleinball,SEC3_HintPaddingGrid,ZZZ_calib,ZZZ_decode,\
ZZZ_invntt,ZZZ_fastkeccak170,ZZZ_opkeccak,ZZZR_size}.t.sol" -vv   # 97/98 pass
```

Harness sources authored for this probe are in `harness/` and are copied into
`repos/ethfalcon/test/` to run, so they compile against that tree's sources. Raw
tool output for every figure quoted above is in `logs/`.

| File | Contents |
| --- | --- |
| `logs/ethfalcon_kat_lf.log` | 200/200 KAT vectors passing |
| `logs/ethfalcon_kat.log` | the CRLF failure of §3.1, before the fix |
| `logs/ethfalcon_bench.log` | tables 4.1, 4.2 |
| `logs/gas_report.log` | table 4.3 |
| `logs/probe4.log` | memory high-water isolation, §4.6(a) |
| `logs/probe2.log` | `vm.cool` calibration and per-vector spread, §4.4, §4.6(b) |
| `logs/probe3.log` | first-vs-subsequent call in frame |
| `logs/probe5.log` | cold/warm, storage accesses, calldata accounting |
| `logs/boundary_harness2.log` | six-stage boundary sweep incl. precompile floor |
| `logs/isolate.log` | `--isolate` producing identical figures |
| `logs/fireblocks_build.log` | the ML-DSA build, `EXIT=0` |
| `logs/fireblocks_ffifree.log` | ML-DSA component tests, 97/98 pass, and the `vm.ffi` path failure of §4.7 |

---

# Addendum A — ML-DSA-44 unblocked on Windows, and measured

Added after §1–8. Nothing above this line was altered. This addendum supersedes §4.7
and §6 item 1 only in so far as it reports measurements those sections said were missing;
the boundary analysis and platform findings in §4.7 still stand.

## A.1 What the block actually was, and how it was cleared

§4.7 reported that every full-signature ML-DSA suite was `vm.ffi`-gated behind a hardcoded
POSIX interpreter path. Rather than patch the 16 `vm.ffi` call sites, the path the code
already asks for was satisfied:

1. `python -m venv pythonref/myenv` — on Windows this produces `Scripts/python.exe`, not
   `bin/python`.
2. Installed the reference stack **into** that venv: `pycryptodome==3.23.0`,
   `eth_abi==5.2.0`, and `polyntt` from the pinned commit
   `3ac5f5dc0b204e91df4f68e347ade2bd4a82bb37` of `ZKNoxHQ/NTT` (built a wheel cleanly on
   Windows). `z3-solver==5.0.0.0` was **not** installed — it is used only by the formal
   gates, not by any fixture builder.
3. Created the missing directory and copied the interpreter to the exact relative path the
   ffi calls use: `pythonref/myenv/bin/python.exe`.
4. Confirmed it ran standalone before involving `forge`: correct `sys.prefix`, and
   `tools/fixtures/e2e_pk.py seed …` produced a key blob.

**`bin/python.exe` alone was sufficient.** Windows `CreateProcess` appends `.exe` to an
extensionless program name, so the literal string `pythonref/myenv/bin/python` in the test
resolves to it. No extensionless copy and no `.bat` shim were needed. A venv interpreter
placed in `myenv/bin/` still resolves `pyvenv.cfg` correctly, because `bin/` sits at the
same depth as `Scripts/`.

This is a four-command fix with no modification to the verifier or its tests. §4.7's
recommendation to "measure ML-DSA on Linux rather than patching" was therefore too
pessimistic for the end-to-end path, and is corrected here. It remains correct for the
KAT/ACVP suites (§A.4).

## A.2 Measured ML-DSA-44 verification cost

`fireblocks-labs/evm-ml-dsa-verifier` @ `cca262b5`, solc 0.8.30, `via_ir = true`,
`optimizer_runs = 10000`, `evm_version = osaka`.

**Declared boundary**, stated in the same terms as §4.1: public-key expansion **outside**
the measured region (the expanded key is deployed once as a data contract and read back
*inside* via `EXTCODECOPY`); signature decompression **inside**; signature supplied in
FIPS 204 wire format; calldata and the 21,000 intrinsic **excluded**; `gasleft()` bracket
around one external call.

| Contract | Measured by | exec gas |
| --- | --- | --- |
| `MLDSA44Verifier.verify()` | `PROFILE_E2E::test_profile_00_verify` | **1,231,163** |
| `MLDSA44Verifier.verify()` | `E2E::test_e2e_10_seed_vector_accepts_and_gas` | **1,228,811** |
| `ZZZ_E2ERef.verify()` (unoptimised reference in-tree) | same test | **1,746,858** |

The two harnesses differ by **2,352 gas (0.19 %)** on the *same contract and same
fixture* — the memory high-water effect of §4.6(a) again, an order of magnitude smaller
here than for Falcon because neither harness reads a megabyte-scale file.

Stage attribution from `test_profile_10_stages` (sums to 1,232,305 against 1,229,368 for
the external call on the same fixture, a 2,937 residual the test itself reports):

| Stage | gas |
| --- | --- |
| final hash (batched, 7 permutations) | 294,149 |
| matvec, 4 rows (+ pk row copy) | 223,415 |
| `nttInv` ×4 (reduce folded in) | 214,448 |
| `nttFw(z)`, 4 transforms | 180,745 |
| `unpackZ` + norm (2304 B) | 77,364 |
| `useHint` + `w1Encode` | 72,048 |
| `sampleInBall` (1 permutation) | 64,129 |
| `mu` (batched SHAKE, 1 call) | 48,152 |
| `nttFw(c)`, 1 transform | 44,924 |
| `unpackH` (84 B) | 8,147 |
| pk size check (lazy blob) | 4,784 |

Unlike Falcon, no single component dominates: hashing is 406,430 of 1,231,163 (33 %)
across `mu`, `sampleInBall` and the final hash, and the NTT/matvec arithmetic is 663,532
(54 %). **The §4.2 finding that the hash dominates is specific to Falcon's SHAKE256
hash-to-point and does not generalise to ML-DSA.** This is worth stating explicitly,
because it is the kind of over-generalisation the paper should avoid.

## A.3 Correctness, and the one-time key cost

`E2E::test_e2e_11_nist_kat_vector_accepts` **passes** — a NIST KAT vector accepted
end-to-end by the shipped verifier. Also passing: a second independent key, a
vecgen-derived vector, a 734-byte message at the `mu` batch boundary, the
`prepare`-generated public-key blob, and `test_e2e_20_negative_mutations` (mutated
signatures rejected). Seven of eight E2E tests pass; the eighth is a file-content pin
check that shells out to `/bin/cat` (§A.4).

That is weaker evidence than Falcon's 200/200 (§3): it is a handful of vectors, not a
full KAT sweep, because the sweep itself is still blocked (§A.4). It is enough to say the
verifier is functionally correct on real vectors, and not enough to call it KAT-validated.

**One-time expanded-key deposit.** The blob emitted by `e2e_pk.py` measures **20,544
bytes**; `prepare.py` prepends one `0x00` byte for EIP-3541, giving **20,545 bytes**,
which fits under the EIP-170 24,576-byte limit. At 200 gas per byte of deployed code the
deposit is **4,109,000 gas**, plus 32,000 for `CREATE`. *This figure is arithmetic from the
measured blob size, not a measured deployment* — flagged as such because the distinction is
the whole subject of this report. It does reproduce the ~4.1M figure quoted alongside the
1.23M claim, and it is **3.3× the verification cost it enables**, which no comparison of
per-verification figures surfaces.

## A.4 Still blocked, and why

| Suite | Tests | Blocker |
| --- | --- | --- |
| `KAT_MLDSA44` | 4 shards | `kat_build.py` → `import fx_common` → **`import fcntl`**, POSIX-only |
| `ACVP_MLDSA44` | 11 | same import chain |
| `SEC2_Wycheproof` | — | same import chain (not re-run) |
| `E2E::test_helper_hex_matches_pin` | 1 | hardcoded `"/bin/cat"` as the ffi command |

`fx_common.py` imports `fcntl` at module level for advisory file locking around its fixture
cache, and also fetches ACVP vectors over the network. Satisfying it on Windows would mean
supplying a fake `fcntl` module, i.e. silently removing the locking the author put there.
That is a behavioural patch to a verifier's own test harness, and this report declines it
on the same grounds as before. **For the KAT and ACVP sweeps, Linux remains the right
answer.** The end-to-end path, by contrast, needed no patch at all.

## A.5 Comparison with the published ML-DSA-44 figures

| Published claim | Source | Measured here | Assessment |
| --- | --- | --- | --- |
| **1.23M** ML-DSA-44 verification | Fireblocks blog | **1,228,811 / 1,231,163** | **Reproduces to within 0.2 %.** Same boundary: expanded key pre-deployed, decompression inside, calldata excluded |
| ~4.1M one-time key deposit | same | 4,109,000 (arithmetic, from a 20,545-byte blob) | Consistent |
| 8.09M "previous best" (ETHDILITHIUM) | cited as prior art | not measured | `ZKNoxHQ/ETHDILITHIUM` still not built |
| ~13.5M ML-DSA-44 | academic paper | not reproduced | No boundary measured here lands near it |

So the two headline claims in that blog post both hold up. Note that the 6.6× improvement
it claims is 8.09M ÷ 1.23M, i.e. **a measured number of theirs against a cited number of
someone else's**, and this probe has now reproduced only the numerator's replacement. The
8.09M end of that ratio remains unverified, and until ETHDILITHIUM is measured under the
same boundary the speed-up factor itself is not reproduced — only the cost.

## A.6 Calldata and the floor, for ML-DSA-44

Signature and key sizes measured from a signature generated by the repository's own
reference implementation: **pk 1,312 B, signature 2,420 B**.

| Quantity | Value |
| --- | --- |
| calldata (signature + 32 B message; key pre-deployed) | 2,452 bytes |
| EIP-7623 tokens, actual byte distribution | 9,730 |
| exec gas | 1,231,163 |
| tx standard = 21,000 + 4·tokens + exec | **1,291,083** |
| tx floor = 21,000 + 10·tokens | 118,300 |
| billed | **1,291,083** |
| calldata share of billed | **3.0 %** |

Shipping the key per call instead of pre-deploying it raises calldata to 3,764 bytes and
the floor to 170,720. **[Corrected — see Addendum G.]** A precompile must receive the key,
so that is the right basis; against the **EIP-8355** `VERIFY_MLDSA44` price of **6,506 gas**
for this input (base 6,500 + 6 per message word), the floor is **26.2×** the quote — the same
inversion as §4.5, confirmed on a second scheme. The earlier version of this sentence cited a
4,500 gas price from EIP-8051, which does not price ML-DSA-44.

---

# Addendum B — scouting survey: which PQ schemes have a usable EVM verifier today

Go/no-go scouting pass only. **Nothing in this addendum was cloned, built or run.** Every
figure attributed to a repository is that project's own claim, read from its metadata or
its README, and is **unverified**. Licence, last-push date, file counts and the presence of
vector files were read from the GitHub API, so those are reliable; gas numbers are not.
Raw scouting output: `logs/survey_scout.log`.

## B.1 Why signature size is the axis worth spanning

The EIP-7623 calldata floor is `21,000 + 10 × tokens`, and tokens scale with the bytes you
must ship. It is arithmetic, not a measurement, so it can be computed exactly for any
signature size. Taking the worst case of all-non-zero bytes (4 tokens/byte):

| Scheme | signature B | calldata B | tokens | **floor gas** | precompile quote | floor ÷ quote |
| --- | --- | --- | --- | --- | --- | --- |
| Falcon-512 | 691 *(measured)* | 1,888 | 7,552 | **96,520** | 3,000 (EIP-8052) | 32.2× |
| ML-DSA-44 | 2,420 *(measured)* | 2,452 | 9,808 | **119,080** | ~~4,500 (EIP-8051)~~ | ~~26.5×~~ |
| leanXMSS (Keccak) | 2,404 | 2,436 | 9,744 | **118,440** | — | — |
| XMSS RFC 8391 h=10 | 2,500 | 2,532 | 10,128 | **122,280** | — | — |
| SLH-DSA-128s | 7,856 | 7,888 | 31,552 | **336,520** | — | — |
| SLH-DSA-256s | 29,792 | 29,824 | 119,296 | **1,213,960** | — | — |

**[Corrected — see Addendum G.]** The ML-DSA-44 precompile quote and ratio in this table are
struck through: they cited a 4,500 gas price attributed to EIP-8051, which does not price
ML-DSA-44. The correct comparator is EIP-8355 at 6,500 base; the Falcon row's 96,520 is also
superseded by Addendum F (worst-case rather than actual token counting). The *floor* column
is unaffected by either correction.

Only the two signature sizes marked *(measured)* were obtained on this machine (§4.5, §A.6);
the rest are the schemes' standard parameter sizes. The §4.5 and §A.6 floors (88,600 and
118,300) are lower than the 96,520 and 119,080 here because those used the *actual* byte
distributions, which contain some zero bytes, rather than the worst case.

**The dose-response holds, and it bites hardest at the top.** For SLH-DSA-256s the calldata
floor alone — 1,213,960 gas, before a single hash is computed — **exceeds the entire
measured ML-DSA-44 verification cost of 1,231,163**. A precompile cannot price that away:
it is charged for the bytes, not the work. That is the strongest form of the argument and
it needs one real SLH-DSA measurement to anchor it.

A caution on the framing: the floor rises with signature size, but so does the *verification*
cost, so `floor ÷ quote` need not blow up — it is 32.2× for Falcon and 26.5× for ML-DSA
because each draft EIP scales its quote with the work. The claim that survives is about
**absolute floor**, not about the ratio growing.

## B.2 Candidates

### SLH-DSA / SPHINCS+ — the size end

| Repository | Licence | Last push | Parameter set | Vectors | Foundry | Effort |
| --- | --- | --- | --- | --- | --- | --- |
| **`dallonby/pq-multisig-slhdsa`** | **MIT** | 2026-12-04 | FIPS 205 **SLH-DSA-SHA2-128s** | **yes** — `test/vectors/acvp/*.json`, incl. `sha2_128s_keyGen.json`; `SLHDSAAcvp.t.sol` | yes, 12 `.sol` / 4 `.t.sol` | **Low–moderate.** Best SLH-DSA pick |
| `CruzMolina/lean-sphincs-evm` | MIT | 2026-12-05 | leanSPHINCS + **Keccak** SLH-DSA-256s | 23 `.t.sol`; the 17 "vector-ish" hits are all inside `lib/forge-std`, so own vectors unconfirmed | yes, 68 `.sol` | Moderate. Yul-heavy; the 256s variant is the largest signature in the survey |
| `lfglabs-dev/SPHINCS-` | **none** | 2026-10-24 | SLH-DSA-SHA2-128-24, Keccak-128-24 (reduced) | yes — `kat-counter0.json`, two KAT test files | yes, 34 `.sol` / 17 `.t.sol` | **Blocked on licence.** Also a reduced parameter set, not standard FIPS 205 |
| `nconsigny/SPHINCS-` | NOASSERTION | 2026-12-09 | research variants | — | — | Licence unclear; author describes it as a superseded experiment |

Note the SHA-256 trap: FIPS 205's SHA2 parameter sets need the SHA-256 precompile, whereas
the Keccak variants use the native opcode. Several projects report roughly a 2× gas
difference on that choice alone — the **same compliant-vs-EVM-friendly axis as Falcon's
SHAKE-vs-keccak (§4.2)**, and it must be a declared column, not a footnote.

### XMSS / LMS / WOTS — hash-based, roadmap-relevant

| Repository | Licence | Last push | Scheme | Vectors | Foundry | Effort |
| --- | --- | --- | --- | --- | --- | --- |
| **`skalenetwork/xmss-solidity`** | **MIT** | 2026-10-08 | **XMSS RFC 8391**, SHA2_h_256, h=10 and h=20 | **yes** — `test/vectors/xmss_h10.json`, `xmss_h20.json`, plus a draft-EIP vector | yes, 15 `.sol` / 7 `.t.sol` | **Low. Strongest overall candidate** |
| **`skalenetwork/lms-solidity`** | **MIT** | 2026-10-08 | **LMS/HSS RFC 8554** | **yes** — `test/vectors`, `py/rfc_vectors.py`, `scripts/check_vectors.py` | yes, 4 `.sol` / 2 `.t.sol` | **Low.** Smallest tree in the survey (250 KB) |
| `ethereum/leanxmss-evm-verifier` | **none stated** | 2026-12-13 | **leanXMSS** (EIP-8483 / EIP-8530) | **yes, extensively** — a `vectors/` tree, 1,505 matching paths, `Vectors.t.sol` | yes, 19 `.sol` / 7 `.t.sol` | Moderate. **Highest relevance to Ethereum's actual roadmap**; licence must be resolved first |
| `QuipNetwork/hashsigs-solidity` | **AGPL-3.0** | 2026-12-11 | WOTS+ (keccak, w=16, 67 chains) + "SHRINCS" | yes — `HashSuiteKat.t.sol`, 26 matching paths | yes, 100 `.sol` / 49 `.t.sol` | **Avoid: AGPL-3.0.** Also 89 MB. Not a fork; 11,193 stars per the API, which is anomalous for its age and worth treating sceptically |
| `dzimbeck/LadderOTS` | **none** | 2026-09-25 | non-standard Winternitz ("ladder checksum") | **none** | **no** — 1 `.sol`, no `foundry.toml`, no tests | **No-go.** Unlicensed, non-standard, untested |

**Solana's Winternitz vault: no EVM verifier found, and none should be expected** — it is
Rust/BPF for the Solana runtime, not Solidity. Nothing in this survey addresses it. If the
paper wants it, that is a different measurement instrument entirely (Solana compute units,
not EVM gas), and it should be scoped out rather than approximated.

## B.3 Recommendation — pick three

1. **`skalenetwork/xmss-solidity`** (MIT, RFC 8391, JSON vectors for h=10 *and* h=20,
   Foundry-native, 15 `.sol`). Two parameter sets in one tree gives a within-scheme size
   axis for free. Its self-reported ~712k/745k gas also sits in a band no verifier measured
   here occupies, which is useful spread.
2. **`dallonby/pq-multisig-slhdsa`** (MIT, FIPS 205 SLH-DSA-SHA2-128s, ACVP JSON vectors,
   Foundry). This is the one that anchors the 7,856-byte signature and the 336,520-gas
   floor — the measurement B.1 actually needs. Its own README reportedly quotes ~2,618k gas
   for a reference `verifyDigest32`, so expect a large number, which is the point.
3. **`skalenetwork/lms-solidity`** (MIT, RFC 8554, RFC vectors, 250 KB, 4 `.sol`). Cheapest
   integration in the whole survey and covers the stateful hash-based family.

All three are MIT, Foundry-native, ship vectors, and were pushed within the last ten weeks.
Taken with Falcon-512 and ML-DSA-44 already measured, that spans **691 B to 7,856 B of
signature** across five schemes and three hash families.

**Deliberately excluded:** `lfglabs-dev/SPHINCS-` and `ethereum/leanxmss-evm-verifier` on
licence grounds (none stated — absence of a licence means no grant of rights, so neither can
go into a released harness until the authors clarify; `leanxmss-evm-verifier` is worth an
issue, given its roadmap relevance); `QuipNetwork/hashsigs-solidity` on AGPL-3.0;
`dzimbeck/LadderOTS` and `nconsigny/SPHINCS-` on quality and licence.

**Caveats.** None of this was built, so "buildable with the pinned toolchain" means only
that a `foundry.toml` is present and the tree looks conventional — the same was true of the
Fireblocks repo, which then took 62 minutes to compile and had a blocked test path. Two of
the three recommended repositories have **zero stars and no external contributors**, so
their correctness claims rest entirely on their own formal-proof assertions (Halmos for
both SKALE repos), which this probe has not checked. Expect at least one of the three to
fail or need real work; that is what a go/no-go pass can and cannot tell you.

---

## Addendum C — raw output index for Addenda A and B

| File | Contents |
| --- | --- |
| `logs/mldsa_profile_e2e.log` | ML-DSA-44 `verify()` = 1,231,163 and the full stage attribution (§A.2) |
| `logs/mldsa_kat_attempt.log` | E2E 7/8 passing incl. the NIST KAT vector; the `fcntl` and `/bin/cat` failures (§A.3, §A.4) |
| `logs/mldsa_sizes.log` | key-blob and wire-size derivations, reference self-verify, calldata arithmetic (§A.3, §A.6) |
| `logs/mldsa_pkblob.hex` | the 20,544-byte expanded public-key blob itself |
| `logs/pip_polyntt.log` | the pinned `polyntt` wheel build on Windows (§A.1) |
| `logs/survey_scout.log` | GitHub API scouting output for Addendum B |

---

# Addendum D — resolving the memory high-water disagreement

Written to settle a conflict between this probe's §4.6(a) (+11.7 % from harness memory)
and a sibling probe on hash-based schemes that measured **zero** effect under deliberate
memory inflation. Sections §1–8 and Addenda A–C are unchanged.

**Outcome: both probes measured correctly, and neither result was wrong. The general form
of §4.6(a) was too broad and is retracted below and replaced with a narrower rule that
predicts both sets of measurements.**

## D.1 Reproduction

`Probe4` re-run unchanged, same forge 1.10.1 / solc 0.8.25 / optimizer 10000 / cancun:

```
E1 inline literal, mem high-water low  : 4713598   (free memory pointer 38,404)
E2 same region after file read         : 5082087   (2,502,596)
E3 same region after read+split        : 5267428   (3,760,516)
```

Byte-identical to the original run. The finding reproduces; `logs/probe4_rerun.log`.

## D.2 Is the measured call a real cross-contract call? Yes

The sibling's explanation depends on the callee receiving a fresh memory frame. Evidence
that `falcon.verify(...)` is a genuine cross-contract `STATICCALL` (`logs/probe6_sweep.log`):

| Check | Value |
| --- | --- |
| caller (`address(this)`) | `0x7FA9385bE102ac3EAc297483Dd6233D62b3e1496` |
| callee (`address(falcon)`) | `0x5615dEB798BB3E4dFa0139dFa1b3D433Cc23b72f` |
| callee `extcodesize` | 10,681 bytes |
| driven by hand-written `staticcall` to that address | succeeds, returns `true` |

Distinct account, its own code, drivable by raw assembly. **The sibling's premise is
correct**, and the callee's memory accounting is indeed independent of the caller's.

## D.3 The sweep — the effect is continuous, not binary, and not flat below 1.28 MB

One unchanged Falcon-512 verification, measured two ways at six caller-memory baselines.
*Method A* brackets **only** a raw `staticcall`, with calldata built before the bracket and
return data written to scratch space below the existing high-water mark — **zero allocation
inside the bracket**, which is the sibling harness's method. *Method B* brackets the
in-frame pipeline (`decompress_KAT` + two NTT transforms) plus the call, as §4.6(a) did.

| free memory pointer | A: call-only | B: in-frame | B rise | B rise % |
| --- | --- | --- | --- | --- |
| 77,096 (~75 KB) | **3,690,515** | 4,719,259 | — | — |
| 292,680 (~286 KB) | **3,690,515** | 4,751,031 | +31,772 | +0.67 % |
| 548,680 (~536 KB) | **3,690,515** | 4,788,750 | +69,491 | +1.47 % |
| 1,316,680 (~1.28 MB) | **3,690,515** | 4,901,906 | +182,647 | **+3.87 %** |
| 2,536,680 (~2.48 MB) | **3,690,515** | 5,081,659 | +362,400 | +7.68 % |
| 3,796,680 (~3.62 MB) | **3,690,515** | 5,267,306 | +548,047 | **+11.61 %** |

**Method A varies by exactly 0 gas across the whole sweep** — not approximately, identically.
Method B rises smoothly and quadratically from the first step. So the curve is **not** flat
to 1.28 MB and rising after; it rises throughout. At the sibling's exact baseline the
in-frame bracket is already +3.87 %.

## D.4 The high-water mark is not the variable — the free-memory pointer is

This is the part that neither probe had isolated, and it matters because the two probes
raised memory by different mechanisms.

- **Raise-fmp** (this probe's original condition): genuine Solidity allocation, e.g.
  `vm.readFile` of a 1.25 MB file. The *free memory pointer* moves up, so every later
  allocation must extend the high-water mark further, at the quadratic rate.
- **Balloon** (the sibling's condition): `assembly { mstore(mul(words,32), 1) }`. This raises
  the **high-water mark** but leaves the free memory pointer low, so later Solidity
  allocations land in memory **already paid for**.

Measured, same Method B bracket:

| Condition | 1.28 MB | 3.62 MB |
| --- | --- | --- |
| balloon (high-water up, fmp low) | **4,706,841** | **4,706,841** |
| raise-fmp | 4,901,906 | 5,267,306 |

The balloon figures are identical to each other, and 12,418 gas *below* the 75 KB raise-fmp
baseline. **Ballooning cannot reproduce the effect even in principle.** The sibling's null
result was therefore over-determined: its bracket contained no caller allocation, *and* its
inflation method does not create the condition. Either alone yields zero. That is worth
stating because it means their experiment did not test the claim it appeared to refute —
while their stated explanation about per-frame accounting and bracket scope is nonetheless
correct and is confirmed by column A above.

## D.5 Attribution — where the gas actually goes

Four nested brackets at a low and a high free-memory pointer (`logs/probe7_attribution.log`).
Each bracket is in its own internal function; an internal call creates no EVM frame, so
memory accounting is identical to inlining.

| Bracket | fmp 40,100 | fmp 3,760,100 | rise | % |
| --- | --- | --- | --- | --- |
| P1 caller pipeline only, **no call at all** | 1,019,696 | 1,533,284 | **+513,588** | +50.37 % |
| P2 raw `staticcall` only | 3,690,515 | 3,690,515 | **+0** | 0.00 % |
| P3 high-level call (arg marshalling + call) | 3,699,585 | 3,734,096 | +34,511 | +0.93 % |
| P4 everything | 4,724,194 | 5,241,870 | +517,676 | +10.96 % |

Of the three candidate causes:

- **(a) the callee's own memory expansion — ruled out.** P2 is identical at both baselines.
  The callee frame starts at zero regardless of the caller.
- **(c) test-level accounting outside the real call — ruled out** by the same row.
- **(b) caller-side allocation — confirmed, and it is the whole effect.** It splits into the
  verification pipeline's own working memory (P1, +513,588, the dominant term) and argument
  marshalling for the dynamic arrays (P3, +34,511, about 7 % of the rise).

`rise(P1) + rise(P3) = 548,099` against `rise(P4) = 517,676`. The 30,423 gap is an artefact
of running the four brackets in sequence, which advances the pointer further before each
later bracket; the decomposition is therefore approximate in the third significant figure
and exact in its attribution.

## D.6 Cross-check on ML-DSA-44

Same two methods on the Fireblocks verifier (`logs/probe8_mldsa.log`), whose `verify()`
takes the public key as a data-contract **address** plus two byte strings — so the caller
marshals ~2.5 KB and runs no pipeline of its own.

| Bracket | fmp 40,032 | fmp 3,760,032 | rise | % |
| --- | --- | --- | --- | --- |
| A raw `staticcall` | **1,225,581** | **1,225,581** | **+0** | 0.00 % |
| B high-level call | 1,231,529 | 1,270,128 | +38,599 | **+3.13 %** |

Identical structure, different magnitude, exactly as the rule predicts: no caller pipeline
means no P1 term, so only the marshalling term survives — +3.13 % against Falcon's +11.61 %.
Falcon's own marshalling term (P3, +34,511) and ML-DSA's (+38,599) are close, as they should
be, since both marshal a couple of kilobytes.

This also explains the 2,352 gas spread between the two ML-DSA figures in §A.2
(1,228,811 vs 1,231,163): both are high-level-call brackets at modest and slightly
different caller-memory baselines.

## D.7 The rule, and the retraction

**Retracted.** §4.6(a) concluded: *"Any harness that loads vectors from disk, which a
reproducible harness must, silently inflates every figure it reports unless it resets memory
or measures in a fresh frame."* The clause after "unless" was right, but **"every figure it
reports" is false** and is withdrawn. A disk-loading harness inflates only those figures
whose measured region allocates in the caller's own frame. The §4.6(a) measurements stand;
the generalisation drawn from them does not.

**The rule, in the form a third party can apply.** A harness's memory state contaminates a
PQ verification gas measurement **if and only if both** of the following hold:

1. **The measured region allocates memory in the caller's frame** — the verification
   pipeline runs in-frame, or the bracket encloses high-level argument marshalling; **and**
2. **the caller's free-memory pointer is already high** when the bracket starts, because of
   genuine prior allocation. A high-water mark raised without moving the pointer does not
   count, since the memory is already paid for.

**Provably immune** (0 gas variation measured across 40 KB → 3.76 MB, on two schemes and two
codebases): a bracket enclosing only a cross-contract `CALL`/`STATICCALL`, with calldata
built before the bracket and return data written below the existing high-water mark. The
callee's frame begins at zero and cannot see the caller's memory. Use this and the question
disappears.

**If you must measure in-frame**, the contamination is continuous in the pointer, not
thresholded, and its size is set by how much the bracket allocates: +0.67 % at 286 KB,
+3.87 % at 1.28 MB, +11.61 % at 3.62 MB for Falcon's full pipeline; +3.13 % at 3.76 MB for
ML-DSA's marshalling alone. So a harness that measures in-frame **must report its
free-memory pointer at the start of the bracket** for the figure to mean anything.

**Practical guidance for the harness:** measure every scheme with the Method A bracket, and
report the caller-side pipeline — decompression and key expansion — as a separately
bracketed figure rather than folding it into the verification number. That yields a
caller-independent verification cost plus an explicitly attributed preparation cost, and it
is immune to how the harness obtained its vectors.

**What survives for the paper.** Not "harness memory inflates PQ gas measurements" — too
broad, and now measured to be false for the common bracket style. What survives is sharper
and still unreported elsewhere: **a Falcon-512 verification figure can differ by 11.6 %
between two harnesses that agree on every declared boundary condition — scheme, parameter
set, compliance variant, key-expansion placement, calldata treatment, storage warmth,
compiler and optimizer — because the free-memory pointer of the measuring frame is not
among the things anyone declares.** That is a boundary condition the literature does not
name, and §4.6(a)'s numbers remain the evidence for it. The narrower claim is the defensible
one, and it is the one to publish.

### Raw output

| File | Contents |
| --- | --- |
| `logs/probe4_rerun.log` | §D.1 reproduction, byte-identical to the original |
| `logs/probe6_crosscontract.log` | §D.2 cross-contract evidence (addresses, extcodesize, raw staticcall) |
| `logs/probe6_sweep.log` | §D.3 sweep and §D.4 balloon vs raise-fmp |
| `logs/probe7_attribution.log` | §D.5 four-bracket attribution |
| `logs/probe8_mldsa.log` | §D.6 ML-DSA-44 cross-check |
| `logs/probe_resolution_math.log` | the percentage arithmetic in this addendum |

Harness sources: `harness/Probe6.t.sol`, `harness/Probe7.t.sol`, `harness/Probe8_MLDSA.t.sol`.

---

# Addendum E — ML-DSA-44 test-vector coverage widened

§1–8 and Addenda A–D are unchanged. One correction to §A.3's wording is flagged in §E.4,
and one previously reported figure is re-confirmed unchanged in §E.6.

**Outcome: both previously blocked suites now run and pass. ML-DSA-44 coverage goes from
~7 end-to-end vectors to 386 on-chain cases, 262 of them negative.** No lock was faked and
the cloned repository was not modified.

## E.1 Route taken: the lock was avoided, not disabled

§A.4 declined to stub `fcntl` because that would silently remove the author's file locking.
Inspection showed a better route. `fcntl` appears in exactly two lines of the whole tree:

```
tools/fixtures/fx_common.py:18:  import fcntl
tools/fixtures/fx_common.py:535:     fcntl.flock(fh, fcntl.LOCK_EX)
```

and line 535 sits inside the **cache-miss** branch of `serve()` — it is reached only when a
fixture shard is *not already on disk*. The builders' own CLI exposes `--build`, which calls
`build_all()` directly and **never takes the lock at all**.

So: every shard was pre-built by `--build`, after which the cache-miss branch is never
entered and no lock is ever needed.

```
kat_build.py  --build  ->  kat_0..3.hex          (4 shards)
acvp_build.py --build  ->  ah_0..5.hex, at_0..3.hex  (10 shards)
```

That leaves only the module-level `import fcntl`, which fails on Windows regardless of which
branch runs. It is satisfied by a stub that **raises on every function**, including `flock`:

> `RuntimeError: fcntl.flock reached on Windows: a fixture shard was MISSING, so the
> cache-miss build path ran. Pre-build every shard with the builder's --build flag, then
> re-run. Refusing to continue without a real lock.`

This is the material difference from the shim §A.4 declined. A no-op stub would let the
build path proceed **unlocked and silent**; this one makes that path **abort loudly**. The
safety property is therefore checked by the run itself rather than assumed: all 15 tests
pass, so `flock` was never reached, so no shard was built under contention.

**Disclosures required for anyone relying on this:**

- File locking **is stubbed out** on this platform. It is not implemented, not emulated.
- This is safe here only because the run is **single-process**: `forge test` was invoked
  once, with no parallel builder, and every shard already existed.
- **Under concurrency it would break.** Two processes racing on a missing shard would both
  enter the cache-miss branch; with a real `flock` one waits, here both would hit the raising
  stub and fail. That is a loud failure rather than a corrupted fixture, but it *is* a
  failure — so this arrangement must not be used in CI with parallel jobs, or with
  `forge test` run concurrently against a cold `test/fixtures/` directory.
- Remedy for a concurrent setting: pre-build shards once as a serialised step, or run on
  Linux where `fcntl` is real.

The stub lives at `harness/winshim/fcntl.py`, **outside** the verifier's tree, and is injected
via `PYTHONPATH`. `git status` in the clone reports no modified tracked files — the
repository is byte-identical to its upstream checkout, with only this probe's own added test
files untracked.

## E.2 The fixtures were cross-checked before any pass was trusted

A fixture generator that silently produced garbage would make every test above vacuous.
Checked independently of the repo's builder (`logs/mldsa_fixture_crosscheck.log`):

| Check | Result |
| --- | --- |
| corpus records parsed by an independent parser | **100** |
| record 0 verifies under `dilithium_py` (not the EVM verifier) | **True** |
| `E2E.t.sol`'s `KAT_PK` constant vs corpus record 0 public key | **identical (1,312 B)** |
| shard `kat_0.hex` record 0 message and signature vs corpus record 0 | **byte-identical** |
| all 25 signatures in shard `kat_0.hex` verified under `dilithium_py` | **25 good, 0 bad** |

The third row is the one that matters most: it ties the newly built fixtures to the
**already-passing** end-to-end suite of §A.3, which used that same key. A broken generator
cannot masquerade as a passing test here, because the corpus was re-parsed, re-verified
against a third-party implementation, and matched to a vector that was already known good.

## E.3 Counts, exactly as printed

`logs/mldsa_kat_acvp_pass.log`, tallied in `logs/mldsa_vector_counts.log`.

| Suite | Tests | Cases | Must-accept | Must-reject |
| --- | --- | --- | --- | --- |
| `KAT_MLDSA44` (4 shards × 25) | 4 | **100** | 100 | 0 |
| `ACVP_MLDSA44` sigVer `ah_0..5` | 6 | 165 | 18 | 147 |
| `ACVP_MLDSA44` tr1 `at_0..3` | 4 | 120 | 5 | 115 |
| `ACVP_MLDSA44` EIP-3541 pk prefix | 1 | 1 | 1 | 0 |
| **total** | **15** | **386** | **124** | **262** |

```
Suite result: ok. 4 passed; 0 failed; 0 skipped      (KAT_MLDSA44)
Suite result: ok. 11 passed; 0 failed; 0 skipped     (ACVP_MLDSA44)
Ran 2 test suites: 15 tests passed, 0 failed, 0 skipped (15 total tests)
```

The KAT shards use **100 distinct public keys**, printed per shard as
`cases / distinct keys / must-accept: 25 25 25`.

## E.4 Correction to §A.3's provenance wording

§A.3 reported "a NIST KAT vector accepted end-to-end", following the name and assertion
message of `test_e2e_11_nist_kat_vector_accepts`. **That label overstates the corpus, and
the correction matters.** The repository itself is explicit, in `tools/fixtures/kat_build.py`:

> It is **NOT** a NIST artefact and carries no NIST authority. The file is in the NIST PQC
> KAT format and its seeds and messages are the ones the NIST KAT harness produces […] The
> keys and signatures, however, were generated by `pythonref/dilithium_py` under FIPS 204
> ML-DSA-44. […] What it therefore buys is BREADTH, not authority.

So `PQCsignKAT_Dilithium2.rsp` — the source of both that E2E test and the 100 `KAT_MLDSA44`
cases — is a **differential check against a third-party Python implementation at scale**, not
evidence that NIST accepts these signatures. The test count in §A.3 stands; its
characterisation does not, and is corrected here.

**The genuine NIST-authority coverage is the ACVP set**, and it is new in this addendum:
`ah_*` and `at_*` derive from `usnistgov/ACVP-Server` `internalProjection.json` files fetched
over HTTPS and checked against **pinned SHA-256 digests** in `fx_common.py`. Those 285 cases
carry official verdicts (ACVP `testPassed`), not locally generated ones. The corrected
position is therefore *stronger* than §A.3 claimed, not weaker: ML-DSA-44 now has 285 cases
of official NIST answer material plus 100 differential cases, where before it had seven
vectors of which none were NIST-authoritative.

For the same reason, Falcon's 200/200 in §3 is **not** directly comparable: those are
genuine NIST KAT `.rsp` files shipped by the ETHFALCON repo. Comparing "200 Falcon vectors"
with "386 ML-DSA cases" without this distinction would be exactly the category error this
report exists to warn about.

## E.5 Negative coverage, including a gap in the official corpus

The official ACVP sigVer corpus contains exactly five `reason` values, enumerated from
`acvp_data/mldsa44.json`:

```
    6  valid signature and message - signature should verify successfully
    6  modified message
    6  modified signature - commitment
    6  modified signature - z
    6  modified signature - hint
```

Expanded by the builder across keys, these give the **262 must-reject cases** of §E.3, plus
`:ctxbind` cases asserting that a non-empty ML-DSA context must not be accepted
(domain-separation coverage).

**There is no wrong-public-key case in the official corpus.** That gap is filled here
(`logs/mldsa_negative.log`), using a second key derived from a different seed — an
independent key, not a mutation of the first:

| Test | Assertion | Result |
| --- | --- | --- |
| N0 control | valid signature under its own key accepted | **true** |
| N1 **wrong public key** | valid signature under a *different* key rejected | **rejected** |
| N2 | mutated message rejected | **rejected** |
| N3 | signature byte flipped at offsets 0 (c̃), 100 (z), 2400 (hint) | **all three rejected** |
| N4 | truncated 2,419-byte signature not accepted | **not accepted** (returned false, no revert) |

N0 is included deliberately: without a passing control, five rejections prove only that the
verifier can say no.

## E.6 Addendum D figure re-confirmed, and the instrument's noise floor

**Confirmed unchanged.** Probe8 re-run under the immune call-only bracket
(`logs/probe8_reconfirm.log`):

```
J1 fmp 40,032    A raw staticcall: 1225581
J2 fmp 3,760,032 A raw staticcall: 1225581
```

**1,225,581 at both baselines, zero variation** — identical to Addendum D. §D.6 stands as
published.

One refinement, flagged because it touches a published figure without revising it. A second
implementation of the *same* immune bracket, written inline in the test body rather than in
its own internal function, measured **1,225,569** — 12 gas lower. Both were then run in the
same contract, same fixture, same invocation (`logs/mldsa_bracket_delta.log`):

```
N5 immune bracket, inline in test body        : 1225569
N6 immune bracket, Probe8 structure (internal fn): 1225581
```

So the 12 gas is the bracket's **own instruction sequence**, not caller memory, not state,
and not a correction to 1,225,581 — which N6 reproduces exactly. This is a useful
calibration number rather than a problem: **the immune bracket is invariant to caller memory
(0 gas across 40 KB → 3.76 MB) but not to its own codegen (12 gas, 0.001 %).** That sets the
instrument's noise floor three orders of magnitude below the in-frame memory effect of
up to 11.61 % (§D.3), so it threatens nothing in Addendum D — but a harness quoting figures
to the last digit should pin its bracket implementation, not just its boundary.

## E.7 Coverage across the study after this addendum

| Scheme | Vectors exercised on-chain | Authority |
| --- | --- | --- |
| Falcon-512 (NIST) | 100 | genuine NIST KAT `.rsp` |
| ETHFALCON-512 (EVM-friendly) | 100 | repo-generated KAT, EVM-friendly variant |
| **ML-DSA-44** | **386** (124 accept / 262 reject) | **285 official NIST ACVP** + 100 differential + 1 EIP-3541 |
| ML-DSA-44 negative, added here | 6 | wrong key, mutated message, 3 signature regions, truncation |

ML-DSA-44 is no longer the thin scheme; on official-answer material it is now the
best-covered in the study. SLH-DSA remains at 1 vector and is the weakest point — the
sibling probe is widening it.

### Raw output

| File | Contents |
| --- | --- |
| `logs/mldsa_katbuild.log`, `logs/mldsa_acvpbuild.log` | shard pre-generation via `--build`, no lock taken |
| `logs/mldsa_fixture_crosscheck.log` | §E.2 independent fixture verification |
| `logs/mldsa_kat_acvp_pass.log` | §E.3 the 15 passing tests, with per-shard counts |
| `logs/mldsa_vector_counts.log` | §E.3 tally arithmetic |
| `logs/mldsa_acvp_reasons.log` | §E.4, §E.5 ACVP reason tally, mutation classes, corpus provenance |
| `logs/mldsa_negative.log` | §E.5 negative tests incl. wrong public key |
| `logs/probe8_reconfirm.log` | §E.6 re-confirmation of 1,225,581 |
| `logs/mldsa_bracket_delta.log` | §E.6 the 12-gas bracket-codegen delta |

Harness sources: `harness/winshim/fcntl.py`, `harness/crosscheck_fixtures.py`,
`harness/Probe9_MLDSA_negative.t.sol`.

---

# Addendum F — the 6.6× ratio closed, and one calldata figure

§1–8 and Addenda A–E are unchanged. §F.2 withdraws one published number
(96,520) and supersedes another (88,600); both are flagged in place.

## F.1 ETHDILITHIUM measured — the ratio survives

`ZKNoxHQ/ETHDILITHIUM` @ `f04d3ed5` (2026-12-13), **MIT**, real ML-DSA-44 parameters
(`k = 4, l = 4` in `ZKNOX_dilithium_utils.sol`, not toy), KAT vectors committed in-tree.
Built and measured here; not abandoned and not unlicensed.

### Compiler settings, against the 1,225,581 figure

| | solc | optimizer runs | evm_version | via_ir |
| --- | --- | --- | --- | --- |
| Fireblocks `MLDSA44Verifier` (Addenda A, D, E) | 0.8.30+commit.73712a01 | 10,000 | osaka | **true** |
| `ZKNOX_dilithium`, `ZKNOX_ethdilithium` (here) | 0.8.30+commit.73712a01 | 10,000 | osaka | **false** |

Identical but for `via_ir`, which is the shipped setting of each project. Fireblocks'
own `foundry.toml` states via-IR buys it roughly 12 % on its NTT kernels, so part of
the gap below is codegen rather than algorithm. Flagged, not hidden (see §F.3).

### Which variant is which

`ZKNOX_dilithium` imports `ZKNOX_shake.sol` and hashes with SHAKE — **FIPS 204-compliant**.
`ZKNOX_ethdilithium` imports `ZKNOX_keccak_prng.sol` and its own header says it *"uses
Keccak-based PRNG instead of SHAKE"* — **not FIPS 204**. The Fireblocks verifier is
FIPS 204 (`shake256Fast170`, "ML-DSA.Verify, FIPS 204 Algorithm 3"). So only
`ZKNOX_dilithium` is a like-for-like comparator.

### Measured, under the Addendum D immune bracket

Raw `staticcall`, calldata built outside the bracket, return data to scratch space, nothing
allocated inside. Fixture is each repository's own committed KAT vector, unmodified — only
the bracket differs (`harness/ProbeD_*.t.sol`, `logs/ethdilithium_immune.log`).

| Verifier | Compliance | message | **immune bracket** | repo's high-level bracket | delta |
| --- | --- | --- | --- | --- | --- |
| `ZKNOX_dilithium` | **FIPS 204** | 33 B | **8,129,744** | 8,132,405 | +2,661 (+0.033 %) |
| `ZKNOX_ethdilithium` | keccak PRNG, **not** FIPS 204 | 528 B | **4,834,723** | 4,837,707 | +2,984 (+0.062 %) |
| Fireblocks `MLDSA44Verifier` | **FIPS 204** | 32 B | **1,225,581** | 1,231,529 | +5,948 (+0.485 %) |

Correctness, no ffi required: `dilithiumKATS` and `ethdilithiumKAT` both pass, and
`dilithium44_vectors` passes a sweep printing `vectors: 24 valid: 9` — 24 cases of which
9 must-accept and 15 must-reject, plus `testInterfaceSelector` asserting rejection of a
flipped digest and of a wrong public key.

### The ratio

| | numerator | denominator | ratio |
| --- | --- | --- | --- |
| **Published claim** | 8.09M | 1.23M | **6.58× ("6.6×")** |
| **Measured here** | **8,129,744** | **1,225,581** | **6.63×** |

Numerator **+0.49 %** against the cited 8.09M; denominator **−0.36 %** against the cited
1.23M (Addendum A). **The 6.6× claim survives measurement**, at 6.63×, with both ends
independently reproduced on one machine under one declared bracket. This is now the
first figure in the report where a published *ratio*, not merely a published cost, has
been checked end to end.

Two qualifications that a reader needs and the blog post does not give:

- **It is a compliant-vs-compliant ratio, and only that.** Against ZKNox's *fastest*
  verifier, `ZKNOX_ethdilithium` at 4,834,723, the ratio is **3.94×** — but that compares a
  FIPS 204 verifier against one that substitutes a keccak PRNG for SHAKE, which is the
  §4.2 error in a new costume. 6.63× is the defensible number; 3.94× is what you get by
  comparing the fastest things available regardless of what they compute.
- **The two ZKNox figures are not comparable to each other as measured.** Their committed
  KAT vectors carry different messages — 33 bytes for the NIST variant, **528 bytes** for
  the EVM-friendly one — and ML-DSA hashes the message, so 4,834,723 is inflated relative
  to a 33-byte run. The NIST-vs-EVM gap within ETHDILITHIUM is therefore **not** measured
  here, and the 4,834,723 figure must not be put in a ratio. Fixing this needs a matched
  (message, signature) pair, which means re-signing; it is left undone rather than guessed.

## F.2 One calldata figure, with the inclusion rule stated

Addendum B gave the Falcon-512 floor as 96,520; §4.5 and the sibling probe's table give
88,600. Both are mine. Resolved by byte-level accounting (`harness/calldata_rule.py`,
`logs/falcon_calldata_rule.log`) rather than argument.

**They are the same byte string.** Both used the 1,888-byte `abi.encode(pk, sm, msg)` of
§4.5. That string contains **264 zero bytes (14.0 %)**. EIP-7623 charges a zero byte
**1** token and a non-zero byte **4**:

```
88,600 = 21000 + 10 * 6760   tokens counted on the ACTUAL byte values
96,520 = 21000 + 10 * 7552   tokens counted as 4 x length (worst case)
difference = 7,920 gas, entirely from 264 zero bytes charged at 4 instead of 1
```

**EIP-7623 is not ambiguous here: zero bytes cost 1 token. The worst-case figure is a
bound, not a measurement, and 96,520 is withdrawn as a figure for Falcon-512.** It was
labelled as worst-case in B.1, but printing it in the same table as measured numbers
invited exactly this confusion.

The zero bytes are also not signature entropy — a raw concatenation of the same material
has only **6** zero bytes. They are ABI padding and offset/length words. So the worst-case
rule does not merely over-count; it over-counts precisely the bytes that are genuinely zero.

### The rule

> **Count the bytes of the transaction's `data` field exactly as submitted** — 4-byte
> function selector, then the ABI encoding of the arguments including offset words, length
> words, payload and zero padding to 32-byte boundaries. Classify each byte by its actual
> value: `tokens = (zero bytes × 1) + (non-zero bytes × 4)`. Then
> `floor = 21,000 + 10 × tokens`, and the transaction is billed
> `max(21,000 + 4 × tokens + execution_gas, floor)`. State whether the public key travels
> in calldata or is pre-registered on chain, because that choice changes the answer by more
> than any other.

Applied to NIST KAT vector 0 (pk 897 B, signature 658 B as the KAT encodes it, message
33 B; the nominal Falcon-512 signature size is 666 B — three different numbers circulate
and this report uses the measured 658 B):

| Scenario | calldata | zero B | tokens | **floor** |
| --- | --- | --- | --- | --- |
| **R2 contract call, key in calldata** — selector + `abi.encode(pk, sig, msg)` | 1,860 B | 264 | 6,648 | **87,480** |
| R3 contract call, key pre-registered on chain — selector + `abi.encode(sig, msg)` | 868 B | 168 | 2,968 | **50,680** |
| R4 precompile, raw `pk‖sig‖msg`, no ABI | 1,588 B | 6 | 6,334 | **84,340** |
| R5 precompile, key pre-registered, raw `sig‖msg` | 691 B | 0 | 2,764 | **48,640** |
| *(R1 as previously published — superseded)* | 1,888 B | 264 | 6,760 | *(88,600)* |

**R2 = 87,480 gas is the single canonical figure** for "a Falcon-512 verification
transaction that ships its public key", and it is what the paper should quote. R1's 88,600
is superseded not because of the token rule — on that it was right — but because
`abi.encode(pk, sm, msg)` passes `sm`, which already contains the message, *and* the
message again: it double-counts 33 bytes plus padding. The arithmetic was sound; the
encoding was redundant.

### Consequence for the precompile comparison

§4.5 and §B.1 stated the EIP-8052 Falcon precompile ratio as 29.5×, from R1's 88,600. A
precompile takes raw bytes, not an ABI-encoded contract call, so the correct scenario is
**R4**:

```
floor 84,340 / quoted 3,000 = 28.1x      (was stated as 29.5x)
```

**The claim is unchanged in substance and slightly smaller in size: a transaction invoking
a 3,000-gas Falcon precompile still cannot cost less than ~84,340 gas, 28.1× the quoted
price.** The same correction applies to ML-DSA-44: under R4 its figures should be
recomputed from raw bytes rather than §A.6's ABI-encoded 2,452, which is left as future
work rather than restated here.

## F.3 Open items

1. **via-IR fairness for ETHDILITHIUM.** The 6.63× compares a via-IR build against a
   legacy-codegen build, because that is how each project ships. A matched-codegen build
   was started; its result is not in this addendum.
2. **ETHDILITHIUM NIST-vs-EVM gap unmeasured** — mismatched message lengths in the
   committed vectors (§F.1).
3. **ML-DSA-44 calldata under R4** not recomputed (§F.2).

### Raw output

| File | Contents |
| --- | --- |
| `logs/ethdilithium_build.log` | ETHDILITHIUM build, `EXIT=0` |
| `logs/ethdilithium_kat.log` | KAT suites and the 24-vector sweep, 4/4 passing |
| `logs/ethdilithium_immune.log` | §F.1 immune-bracket figures for both variants |
| `logs/ratio_math.log` | §F.1 ratio arithmetic |
| `logs/falcon_calldata_rule.log` | §F.2 byte-level calldata accounting |

Harness sources: `harness/ProbeD_dilithiumKATS.t.sol`,
`harness/ProbeD_ethdilithiumKAT.t.sol`, `harness/calldata_rule.py`.

---

# Addendum G — correction: EIP-8051 does not price ML-DSA-44

§1–8 and Addenda A–F stand except where this addendum says otherwise. Five sites in the
report were corrected in place and each carries a marker pointing here; nothing was edited
silently.

**What was wrong.** This report cited a draft EIP-8051 price of ~4,500 gas for ML-DSA-44
verification. **That figure does not exist in EIP-8051.** The EIP excludes ML-DSA-44 by
name. The 4,500 number appears only inside a *different* draft, EIP-8355, which attributes
it to EIP-8051.

All four EIP pages were re-fetched from `eips.ethereum.org` and read directly rather than
taken on report, since a corrected figure accepted on trust would reproduce the exact failure
this report is about.

## G.1 What the EIPs actually say

| EIP | Title | Status | Created | Gas constants as published |
| --- | --- | --- | --- | --- |
| **8051** | Precompile for ML-DSA signature verification | Draft | 2025-10-15 | `VERIFY_MLDSA65` (0x25) **17,000**; `VERIFY_MLDSA87` (0x26) **27,000**; EIP-7932 `BASE_GAS` 14,000 / 24,000. **No ML-DSA-44 price. The string "4500" does not occur.** |
| **8052** | Precompile for Falcon support | Draft | 2025-10-17 | `FALCON_HASH_TO_POINT_SHAKE256` **1,000**; `FALCON_HASH_TO_POINT_KECCAKPRNG` **1,000**; `FALCON_CORE` **2,000** |
| **8355** | Precompiles for ML-DSA Verification | Draft | 2026-07-30 | `VERIFY_MLDSA44` (0x12) base **6,500**; `VERIFY_MLDSA65` (0x13) **9,000**; `VERIFY_MLDSA87` (0x14) **13,500**; **6** per message word |
| **7623** | Increase calldata cost | **Final** | 2024-02-13 | `STANDARD_TOKEN_COST` **4**; `TOTAL_COST_FLOOR_PER_TOKEN` **10** |

EIP-8051, verbatim: *"ML-DSA-44 (NIST security category 2) and variants deviating from
FIPS-204 are out of the scope of this EIP."* And: *"This EIP specifies ML-DSA-65 and
ML-DSA-87 only."*

EIP-8052 specifies **three** precompiles, not one. Its total, verbatim: *"Thus, the total
cost of the signature is 3000 gas"* — one hash-to-point variant at 1,000 plus `FALCON_CORE`
at 2,000. The report's 3,000 figure was right; its description of it as a single
3,000-gas precompile was loose, and is corrected.

EIP-8355's gas rule, verbatim: ``Gas is `BASE + 6 * ceil(max(0, L - PK_LEN - SIG_LEN) / 32)`,
where `BASE` depends on the parameter set.``

EIP-7623, verbatim: *"Let `tokens_in_calldata = zero_bytes_in_calldata +
nonzero_bytes_in_calldata * 4`"*, with
`tx.gasUsed = 21000 + max(4 * tokens + execution_gas_used + …, 10 * tokens)`.
**This is exactly what the harness computes**, so every floor figure in §4.5, §A.6, §B.1 and
Addendum F rests on the published Final text and the arithmetic is confirmed sound. The page
adds a point the report had not noted: a transaction whose gas limit is below
`21000 + 10 * tokens` is **invalid**, not merely under-priced — so the floor is an
admission threshold, which strengthens the §F.2 argument rather than weakening it.

## G.2 One draft mis-citing another — three times over, not once

The brief that prompted this correction reported a single mis-citation, the price. Reading
the pages turned up **three independent mis-descriptions of EIP-8051 inside EIP-8355**:

| EIP-8355 says of EIP-8051 | EIP-8051 actually says |
| --- | --- |
| *"the 4500 gas EIP-8051 charges"* | contains no 4,500; prices ML-DSA-65 at 17,000 and ML-DSA-87 at 27,000 |
| specifies **"only ML-DSA-44"** | specifies **only ML-DSA-65 and ML-DSA-87**, and excludes ML-DSA-44 by name |
| *"accepts a 20512-byte key with the matrix materialized"* | uses standard **1,952 / 2,592-byte** keys and recomputes the matrix per verification |

Verbatim from EIP-8355's rationale: *"The base costs are higher than the 4500 gas EIP-8051
charges because these precompiles expand the matrix from `ρ` rather than receiving it
pre-expanded."* That sentence's whole justification — a comparison of expanded-key against
on-the-fly matrix expansion — rests on a description of EIP-8051 that EIP-8051 does not
match. Which document is out of date cannot be determined from the pages themselves, and
this report does not guess; EIP-8355 is the newer of the two (2026-07-30 against 2025-10-15),
so the likeliest reading is that it describes an earlier revision of EIP-8051 or a different
design altogether.

Worth noting for the paper rather than buried: the 20,512-byte expanded key EIP-8355
attributes to EIP-8051 is within 33 bytes of the **20,545-byte** expanded key this report
measured in the Fireblocks verifier (§A.3). The description may well belong to that design
rather than to EIP-8051.

**This is the report's thesis appearing inside the standards process itself.** The argument
so far has been that *published measurements* are incomparable because boundaries go
undeclared. Here two *draft standards* price the same primitive on different schedules —
6,500/9,000/13,500 against 17,000/27,000, a 2.6× to 2.9× disagreement for the same
parameter sets — and one mis-states the other's price, scope and interface while using that
mis-statement to justify its own numbers. No measurement error is involved. This is a
stronger instance than anything in §5, because a mispriced precompile that reaches mainnet
is a node-level denial-of-service vector, and the pricing debate is being conducted partly
on figures that do not exist.

## G.3 ML-DSA-44 recomputed against the real comparator

Measured inputs: pk 1,312 B, signature 2,420 B, message 32 B
(`logs/mldsa_eip8355_recompute.log`). A precompile must receive the public key, so the
Addendum F **R4** basis — raw `pk‖sig‖msg`, no ABI framing — is the correct one.

| Quantity | Value |
| --- | --- |
| EIP-8355 `VERIFY_MLDSA44` for this input | 6,500 + 6 × 1 = **6,506 gas** |
| R4 precompile input, raw | 3,764 B, 28 zero bytes |
| tokens | 14,972 |
| **floor = 21,000 + 10 × tokens** | **170,720** |
| **floor ÷ EIP-8355 price** | **26.2×** |

For the Solidity design actually measured, where the expanded key is pre-deployed and the
transaction carries only an address plus message and signature (R3):

| Quantity | Value |
| --- | --- |
| calldata | 2,628 B, 9,993 tokens |
| floor | 120,930 |
| execution (immune bracket, §D.6/§E.6) | 1,225,581 |
| **billed** = max(21,000 + 4·t + exec, floor) | **1,286,553** |
| calldata share of billed | **3.11 %** |

**The conclusion is unchanged: 26.2× against 26.3× as previously stated.** That near-identity
is a coincidence worth admitting — the old figure paired a *too-low* price (4,500 instead of
6,506) with a *too-small* calldata basis (2,452 bytes, which omitted the public key a
precompile must receive). The two errors very nearly cancelled. The number was right by
accident; it is now right by derivation.

## G.4 A note on EIP-8052's two hash-to-point precompiles

EIP-8052 prices `FALCON_HASH_TO_POINT_SHAKE256` and `FALCON_HASH_TO_POINT_KECCAKPRNG` at
**1,000 gas each — identically**. In Solidity this report measured the same two operations
at **2,184,166** and **93,811** gas (§4.2), a 23× spread, which is the single largest term in
the NIST-vs-EVM-friendly gap for Falcon. Natively implemented they cost the same, so the
EVM-friendly variant's entire advantage is an artefact of SHAKE being expensive *in the EVM*,
and it disappears the moment a precompile exists. Any roadmap argument that prefers the
keccak variant on gas grounds is arguing from a cost that the precompile it is also asking
for would remove. This follows from figures already in the report; it is recorded here
because the EIP's equal pricing is what makes it visible.

## G.5 What changed, and where

| Site | Before | After |
| --- | --- | --- |
| §4.5 closing paragraph | "EIP-8051 ~4,500 for ML-DSA-44" | removed; EIP-8355 named as the ML-DSA-44 comparator |
| §5 comparison table, Falcon precompile row | 88,600 minimum, 29.5× | 84,340 minimum, 28.1× (Addendum F, R4); EIP-8052 described as 1,000 + 2,000 |
| §A.6 closing sentence | EIP-8051 at 4,500, floor 26.3× | EIP-8355 at 6,506, floor **26.2×** |
| §B.1 table, ML-DSA-44 row | quote 4,500 (EIP-8051), ratio 26.5× | struck through, with a note; floor column unaffected |
| §B.1 note | — | added, pointing here and to Addendum F |

Unaffected: every measured gas figure in this report. The correction touches only cited
third-party prices and the ratios computed from them. No verifier measurement changes.

### Raw output

| File | Contents |
| --- | --- |
| `logs/mldsa_eip8355_recompute.log` | §G.3 recomputation against EIP-8355's published price |
| `logs/falcon_calldata_rule.log` | the R2–R5 bases used here (Addendum F) |

EIP contents in §G.1–G.2 were read from `eips.ethereum.org`; they are quoted rather than
summarised so a reader can check them against the pages without re-deriving anything.

---

# Addendum H — closing §F.3 item 1: via-IR is not the explanation

§1–8 and Addenda A–G are unchanged. This closes the first open item of §F.3 and changes no
published figure.

§F.1 measured the 6.6× ratio with a via-IR Fireblocks build against a legacy-codegen
ETHDILITHIUM build, because that is how each project ships, and flagged the asymmetry as
possibly flattering Fireblocks. ETHDILITHIUM was therefore rebuilt with `via_ir = true`,
everything else held fixed (solc 0.8.30+commit.73712a01, `optimizer_runs = 10000`,
`evm_version = osaka`), and re-measured under the same immune bracket
(`logs/ethdilithium_viair_build.log`, `logs/ethdilithium_viair_measure.log`).

| Verifier | legacy codegen | via-IR | delta |
| --- | --- | --- | --- |
| `ZKNOX_dilithium` (FIPS 204, msg 33 B) | 8,129,744 | **8,292,246** | **+162,502 (+2.00 %)** |
| `ZKNOX_ethdilithium` (keccak PRNG, msg 528 B) | 4,834,723 | **4,911,162** | +76,439 (+1.58 %) |

**via-IR makes ETHDILITHIUM more expensive, not cheaper.** The concern is resolved against
itself:

| Basis | ratio |
| --- | --- |
| as each project ships (legacy numerator, via-IR denominator) — §F.1 | **6.63×** |
| matched codegen, both via-IR | **6.77×** |
| published claim | 6.58× |

Matching the codegen does not shrink the ratio; it grows it by 0.14×. **So the 6.63× reported
in §F.1 is the conservative figure, and the published 6.6× claim survives on either basis.**
§F.1 needs no revision.

The wider lesson is worth a line, because the report has been treating compiler settings as
a boundary condition to declare rather than a knob that reliably helps: **via-IR is not
universally an improvement.** Fireblocks' own `foundry.toml` records roughly 12 % gained from
via-IR, and its code is written for that pipeline — packed-SWAR kernels whose stack traffic
the Yul scheduler can remove. ZKNox's code is not, and on it the same flag costs 1.6–2.0 %.
A benchmark harness therefore cannot normalise implementations by forcing a common codegen
setting: doing so would measure each implementation away from the configuration its authors
tuned for. Declaring the setting per row, as this report does, is the only defensible option
— and `via_ir` belongs in the declared-boundary list alongside solc version and optimizer
runs, which §4 did not originally include.

§F.3's remaining items are unchanged: the ETHDILITHIUM NIST-vs-EVM gap is still unmeasured
(mismatched message lengths in the committed vectors, 33 B against 528 B), and ML-DSA-44's
calldata under R4 is now done in §G.3.

### Raw output

| File | Contents |
| --- | --- |
| `logs/ethdilithium_viair_build.log` | matched-codegen build, `EXIT=0` |
| `logs/ethdilithium_viair_measure.log` | immune-bracket figures under via-IR |
| `logs/viair_fairness_math.log` | the deltas and ratios above |

---

# Addendum I — ETHDILITHIUM compliant vs EVM-adapted, on matched input

Closes the last open item of §F.3. §1–8 and Addenda A–H are unchanged. **This addendum
qualifies a headline claim rather than confirming it; §I.5 states how.**

## I.1 Re-signing, and what made it possible

§F.1 could not pair `ZKNOX_dilithium` against `ZKNOX_ethdilithium` because the repository's
committed vectors carry a 33-byte message for one and a 528-byte message for the other, and
ML-DSA hashes the message.

No new signing code was needed. ETHDILITHIUM ships `pythonref/sig_sol.py`, which takes
`(message, mode, seed)` with `mode ∈ {NIST, ETH}` and re-signs **the same message under
either parameterisation**, and `src/ZKNOX_PythonSigner.sol` drives it through `vm.ffi`. The
Addendum E route applied unchanged: a venv at `pythonref/myenv`, its dependencies installed
(`pycryptodome==3.23.0`, `eth_abi`, `numpy`, `eth_account`, `polyntt` from the repository's
own git reference), and the interpreter copied to `pythonref/myenv/bin/python.exe` so the
hardcoded POSIX path resolves. No `fcntl` is involved here, so no stub was required at all.

Both verifiers are therefore measured on **the same 32-byte message
`0x1111…4444` and the same seed**, each signature freshly produced for its own mode.
Compiler configuration is each project's own shipped setting, declared per row as argued in
Addendum H.

## I.2 Matched-input figures

Addendum D immune bracket; solc 0.8.30+commit.73712a01, `optimizer_runs = 10000`,
`evm_version = osaka`, `via_ir = false` (ETHDILITHIUM's shipped configuration).

| Verifier | Hash construction | message | **immune bracket** |
| --- | --- | --- | --- |
| `ZKNOX_dilithium` | SHAKE-256 / SHAKE-128, **FIPS 204** | 32 B | **8,100,243** |
| `ZKNOX_ethdilithium` | Keccak-256 PRNG, **not FIPS 204** | 32 B | **4,833,397** |
| **gap** | | | **3,266,846 (1.68×)** |

The NIST figure differs from §F.1's 8,129,744 by 29,501 (0.36 %) because that was a different
committed vector with a 33-byte message and a different key; both stand, for their stated
inputs. The §F.1 ratio against Fireblocks is unchanged in substance: 8,100,243 ÷ 1,225,581 =
6.61× on this input, against 6.63× on the KAT vector.

## I.3 The gap is hash-attributable by construction

This is stronger than a percentage, and it is the reason the within-codebase comparison was
worth doing. Both contracts import **the same arithmetic**:

```
ZKNOX_dilithium.sol     ZKNOX_ethdilithium.sol
  nttFw                   nttFw                 <- ZKNOX_NTT_dilithium.sol
  dilithiumCore1,2        dilithiumCore1,2      <- ZKNOX_dilithium_core.sol
```

and differ **only** in the XOF:

| | `ZKNOX_dilithium` | `ZKNOX_ethdilithium` |
| --- | --- | --- |
| challenge sampling | `sampleInBallNist` | `sampleInBallKeccakPrng` |
| XOF primitives | `CtxShake`, `shakeUpdate`, `shakeDigest` | `KeccakPrng`, `initPrng`, `refill` |

There is no NTT or matrix-vector difference to find: it is literally the same functions,
compiled once. So **100 % of the 3,266,846 gap is attributable to the hash substitution and
its immediate plumbing**, with codebase, compiler, key format, message and bracket all held
fixed. That is the confounder-free version of the Falcon §4.2 comparison.

## I.4 Measured decomposition of the three hash sites

Each site measured in its **own test function at a low free-memory pointer**, applying this
report's own Addendum D discipline. A first attempt measuring all six in one frame inflated
the later ones — its `sampleInBall` figures came out 776,352 / 42,776 against the clean
543,665 / 25,980, a 43 % overstatement, which is Addendum D reproducing itself inside this
very measurement. The clean figures below match the repository's own benchmark
(543,752 / 25,975) to within 0.02 %, which is the cross-check that they are right.

| Site | NIST (SHAKE) | ETH (keccak PRNG) | delta |
| --- | --- | --- | --- |
| 1 · `mu = H(tr ‖ M′)` → 64 B | 228,076 | 803 | 227,273 |
| 2 · `finalHash = H(mu ‖ w1Encode)` → 32 B | **1,436,627** | 1,073 | **1,435,554** |
| 3 · `sampleInBall(cTilde)` | 543,665 | 25,980 | 517,685 |
| **total hash term** | **2,208,368** | **27,856** | **2,180,512** |

So the three principal hash sites account for **2,180,512 of the 3,266,846 gap = 66.7 %**,
measured. Site 2 alone is 44 % of the gap: absorbing 768 bytes of packed `w1` through a
Solidity SHAKE implementation is the single most expensive operation in the compliant
verifier.

**The remaining 33.3 % (1,086,334 gas) is hash-attributable by §I.3 but is not isolated by
these three brackets, and this report does not claim to have attributed it.** Three
synthetic single-call brackets on zero-filled inputs do not reproduce the hash-adjacent work
in situ: the PRNG refill loop inside `sampleInBall`'s rejection sampling at real `cTilde`
values, the byte packing that feeds each hash, and the differing output-squeeze paths. The
66.7 % is therefore a **measured lower bound** on the hash term, and 100 % is the structural
upper bound. Narrowing that interval would need instrumentation inside the verifier, which
would change the artefact being measured.

## I.5 Does the Falcon-specific conclusion survive? It needs qualifying

The draft claims that for Falcon the hash accounts for 89 % of the compliant-versus-adapted
gap, that the ML-DSA decomposition attributes only 33 % to hashing with 54 % in NTT and
matrix-vector work, and therefore that *"hashing dominates post-quantum verification cost"*
is Falcon-specific. **Those two percentages answer different questions, and putting them in
one sentence conflates them.**

**(A) Hash share of the compliant-versus-adapted gap:**

| Scheme | hash term | gap | share |
| --- | --- | --- | --- |
| Falcon-512 (§4.2) | 2,090,355 | 2,350,732 | **88.9 %** |
| ML-DSA-44, ETHDILITHIUM (§I.4) | ≥ 2,180,512 | 3,266,846 | **≥ 66.7 %**, 100 % structurally |

**This generalises.** In both schemes the hash choice is what separates a compliant verifier
from an EVM-adapted one, and in ML-DSA it is the *only* thing that separates them.

**(B) Hash share of one compliant verifier's absolute cost:**

| Verifier | hash term | total | share |
| --- | --- | --- | --- |
| Falcon-512 NIST (§4.1, §4.2) | 2,184,166 | 3,770,636 | **57.9 %** |
| ML-DSA-44, Fireblocks (§A.2) | 406,430 | 1,231,163 | **33.0 %** |
| ML-DSA-44, ETHDILITHIUM NIST (§I.4) | 2,208,368 | 8,100,243 | **27.3 %** |

**This is where the schemes genuinely differ**, and the new measurement *corroborates* the
draft's ML-DSA figure from an independent codebase: 27.3 % against Fireblocks' 33.0 %, two
unrelated implementations agreeing that hashing is roughly a quarter to a third of ML-DSA's
absolute verification cost, against Falcon's 58 %. Removing codebase as a confounder was the
point of the exercise, and it held.

**Recommended wording.** Not *"hashing dominates PQ verification cost, and that is
Falcon-specific"* — as stated it is half right and reads as wholly wrong. Instead, as two
claims:

> The choice between a standard-conformant hash and an EVM-native substitute accounts for
> most of the gap between a compliant and an EVM-adapted verifier in **both** schemes
> measured — 88.9 % for Falcon-512, and for ML-DSA-44 a measured 66.7 % of a gap that is
> 100 % hash-attributable by construction, since the two ETHDILITHIUM variants compile the
> same arithmetic. **What does not generalise is the hash's share of absolute cost**: 57.9 %
> for compliant Falcon-512, but 27.3 % and 33.0 % in two independent compliant ML-DSA-44
> verifiers, whose cost is dominated instead by NTT and matrix-vector work. A conclusion
> drawn from Falcon about where post-quantum verification spends its gas does not transfer
> to ML-DSA; a conclusion about what makes conformance expensive does.

The second half is, if anything, the more useful result for the roadmap, and it joins the
§G.4 observation: EIP-8052 prices the SHAKE-256 and keccak hash-to-point precompiles
identically at 1,000 gas, so the entire compliant-versus-adapted gap — 89 % of it for Falcon,
all of it for ML-DSA — is an artefact of the EVM lacking a SHAKE opcode, and would vanish
with the precompile that both camps are asking for.

### Raw output

| File | Contents |
| --- | --- |
| `logs/ethdil_venv.log` | signer environment setup |
| `logs/ethdilithium_bench_matched.log` | the repository's own matched-input benchmarks (high-level bracket) |
| `logs/ethdilithium_matched_immune.log` | §I.2 immune-bracket figures, and the one-frame decomposition |
| `logs/ethdilithium_hashsites_clean.log` | §I.4 fresh-frame hash-site figures |
| `logs/dilithium_gap_decomposition.log` | §I.4–I.5 arithmetic |

Harness source: `harness/ProbeE_dilithium_matched.t.sol`.
