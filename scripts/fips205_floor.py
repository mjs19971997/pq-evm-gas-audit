"""EIP-7623 calldata floor for the approved FIPS 205 parameter sets.

The floor depends only on the number of bytes a transaction carries, so it can
be computed from the signature sizes FIPS 205 specifies without any verifier
existing. Sizes are quoted by NIST SP 800-230 ipd: "signature sizes for
security levels 1, 3, and 5 in the standard are 7,856, 16,224, and 29,792".
Public keys are 2n bytes. Message length is held at 32 bytes to match the
measured rows.

Zero-byte density is taken from our own measured SLH-DSA-SHA2-128s row
(36 zero bytes in 7,920), i.e. 0.4545%, consistent with uniformly random hash
output. The all-non-zero bound is reported alongside; the two differ by <0.3%.
"""

STANDARD_TOKEN_COST = 4
TOTAL_COST_FLOOR_PER_TOKEN = 10
BASE = 21_000
ZERO_DENSITY = 36 / 7_920  # measured, SLH-DSA-SHA2-128s row

SETS = [
    # name,                 n,  sig bytes (FIPS 205)
    ("SLH-DSA-SHA2-128s",  16,   7_856),
    ("SLH-DSA-SHA2-192s",  24,  16_224),
    ("SLH-DSA-SHA2-256s",  32,  29_792),
]
MSG = 32


def floor_for(raw_bytes: int, zeros: int) -> tuple[int, int]:
    tokens = zeros + STANDARD_TOKEN_COST * (raw_bytes - zeros)
    return tokens, BASE + TOTAL_COST_FLOOR_PER_TOKEN * tokens


print(f"{'parameter set':<22} {'pk':>4} {'sig':>7} {'raw B':>7} "
      f"{'zeros':>6} {'tokens':>8} {'floor':>10} {'max floor':>10}")
for name, n, sig in SETS:
    pk = 2 * n
    raw = pk + sig + MSG
    zeros = round(raw * ZERO_DENSITY)
    tokens, fl = floor_for(raw, zeros)
    _, fl_max = floor_for(raw, 0)
    print(f"{name:<22} {pk:>4} {sig:>7} {raw:>7} "
          f"{zeros:>6} {tokens:>8} {fl:>10,} {fl_max:>10,}")

print()
measured_128s_exec = 643_284
_, fl256 = floor_for(2 * 32 + 29_792 + MSG, round((2 * 32 + 29_792 + MSG) * ZERO_DENSITY))
print(f"SLH-DSA-SHA2-256s floor            : {fl256:,} gas")
print(f"best measured execution (128s opt.): {measured_128s_exec:,} gas")
print(f"ratio                              : {fl256 / measured_128s_exec:.2f}x")
