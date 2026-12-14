import re, sys

BLOCK_LIMITS = {"60M (last confirmed, Nov 2025)": 60_000_000, "45M (prior)": 45_000_000}
FALCON = [
    ("Falcon-512 NIST-compliant", 666, 1888, 264, 4713576),
    ("Falcon-512 EVM-friendly",   666, 1888, 264, 1419904),
]

def parse(log):
    rows = {}
    order = []
    for line in open(log, encoding='utf-8', errors='replace'):
        m = re.match(r'\s+(.+?): (signature bytes|calldata bytes|calldata zero bytes|execution gas \(call, warm\)): (\d+)', line)
        if m:
            k = m.group(1)
            if k not in rows:
                rows[k] = {}; order.append(k)
            rows[k][m.group(2)] = int(m.group(3))
    return [(k, rows[k]['signature bytes'], rows[k]['calldata bytes'],
             rows[k]['calldata zero bytes'], rows[k]['execution gas (call, warm)'])
            for k in order]

def tok(cd, z): return z + 4*(cd - z)

def emit(rows, title):
    print(f"\n### {title}\n")
    print(f"| scheme | sig B | calldata B | zero B | tokens | exec gas | tx standard | tx floor | billed | billed/exec |")
    print(f"|---|---:|---:|---:|---:|---:|---:|---:|---|---:|")
    for lab, sb, cd, z, ex in rows:
        t = tok(cd, z); std = 21000 + 4*t + ex; flr = 21000 + 10*t
        which = "**floor**" if flr > std else "standard"
        print(f"| {lab} | {sb:,} | {cd:,} | {z} | {t:,} | {ex:,} | {std:,} | {flr:,} | {which} | {max(std,flr)/ex:.2f}x |")

if __name__ == '__main__':
    rows = parse(sys.argv[1])
    measured = [r for r in rows if 'mem 40k' not in r[0]]
    memrows  = [r for r in rows if 'mem 40k' in r[0]]
    emit(FALCON, "Falcon-512 (sibling probe, for comparison -- not re-measured here)")
    emit(measured, "Hash-based schemes measured in this probe")
    if memrows: emit(memrows, "Same measurements with a raised harness memory high-water mark")

    print("\n### Floor-regime test (floor binds iff exec < 6 x tokens)\n")
    print("| scheme | 6 x tokens | exec gas | verdict |")
    print("|---|---:|---:|---|")
    for lab, sb, cd, z, ex in FALCON + measured:
        t = tok(cd, z)
        v = (f"floor binds; {6*t-ex:,} gas of execution is free" if 6*t > ex
             else f"execution exceeds the floor threshold by {ex-6*t:,}")
        print(f"| {lab} | {6*t:,} | {ex:,} | {v} |")

    print("\n### Fit inside a block\n")
    print("| scheme | billed gas | " + " | ".join(f"% of {n}" for n in BLOCK_LIMITS) + " | max per block (60M) |")
    print("|---|---:|" + "---:|"*len(BLOCK_LIMITS) + "---:|")
    for lab, sb, cd, z, ex in FALCON + measured:
        t = tok(cd, z); billed = max(21000 + 4*t + ex, 21000 + 10*t)
        pcts = " | ".join(f"{100*billed/v:.3f}%" for v in BLOCK_LIMITS.values())
        print(f"| {lab} | {billed:,} | {pcts} | {60_000_000//billed} |")

    print("\n### Dose-response: calldata floor vs signature size\n")
    print("| scheme | wire sig B | calldata B | x Falcon calldata | tx floor | x Falcon floor | x EIP-8052 3,000 quote |")
    print("|---|---:|---:|---:|---:|---:|---:|")
    base_cd, base_flr = 1888, 21000 + 10*tok(1888, 264)
    for lab, sb, cd, z, ex in FALCON[:1] + measured:
        t = tok(cd, z); flr = 21000 + 10*t
        print(f"| {lab} | {sb:,} | {cd:,} | {cd/base_cd:.2f}x | {flr:,} | {flr/base_flr:.2f}x | {flr/3000:.1f}x |")
