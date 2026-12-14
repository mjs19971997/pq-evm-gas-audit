import sys
# (label, sig_bytes, calldata_bytes, zero_bytes, exec_gas)
rows = [
    ("Falcon-512 NIST-compliant (sibling probe)", 666, 1888, 264, 4713576),
    ("Falcon-512 EVM-friendly (sibling probe)",   666, 1888, 264, 1419904),
    ("SLH-DSA-SHA2-128-24 (this probe)",         3856, 4036, 152,  139472),
    ("leanSPHINCS (this probe)",                 5646, 5860, 170,   81919),
]
BLOCK_LIMIT = 45_000_000
print(f"{'scheme':<44}{'sigB':>6}{'cdB':>6}{'tokens':>8}{'exec':>10}{'std':>10}{'floor':>9}{'billed':>10}{'x_exec':>8}")
for lab, sb, cd, z, ex in rows:
    t = z + 4*(cd - z)
    std = 21000 + 4*t + ex
    flr = 21000 + 10*t
    billed = max(std, flr)
    which = 'FLOOR' if flr > std else 'standard'
    print(f"{lab:<44}{sb:>6}{cd:>6}{t:>8}{ex:>10}{std:>10}{flr:>9}{which:>10}{billed/ex:>8.2f}")

print()
print("Floor-regime test: the floor binds iff exec < 6*tokens")
for lab, sb, cd, z, ex in rows:
    t = z + 4*(cd - z)
    print(f"  {lab:<44} 6*tokens={6*t:>9}  exec={ex:>9}  "
          f"{'floor binds, free exec headroom = %d' % (6*t - ex) if 6*t > ex else 'exec exceeds floor by %d' % (ex - 6*t)}")

print()
print(f"Block gas limit assumed: {BLOCK_LIMIT:,}")
for lab, sb, cd, z, ex in rows:
    t = z + 4*(cd - z)
    billed = max(21000 + 4*t + ex, 21000 + 10*t)
    print(f"  {lab:<44} billed={billed:>10,}  = {100*billed/BLOCK_LIMIT:6.3f}% of block  "
          f"-> {BLOCK_LIMIT//billed:>5} per block")

print()
print("EIP-8052 Falcon precompile quote = 3,000 gas execution")
for lab, sb, cd, z, ex in rows[:1]:
    t = z + 4*(cd - z)
    print(f"  Falcon wire calldata floor = {21000 + 10*t:,} = {(21000 + 10*t)/3000:.1f}x the quoted 3,000")
t_ls = 170 + 4*(5860-170)
print(f"  leanSPHINCS wire calldata floor = {21000 + 10*t_ls:,} = {(21000 + 10*t_ls)/3000:.1f}x that same quote")
