import re, sys, json
log = sys.argv[1]
rows = {}
for line in open(log, encoding='utf-8', errors='replace'):
    m = re.match(r'\s+(\S+): (signature bytes|calldata bytes|calldata zero bytes|execution gas \(call, warm\)): (\d+)', line)
    if m:
        rows.setdefault(m.group(1), {})[m.group(2)] = int(m.group(3))

def tokens(total, zeros):
    return zeros + 4 * (total - zeros)

print(f"{'vector':<26}{'sigB':>6}{'cdB':>6}{'zero':>5}{'tokens':>8}{'exec':>8}{'std':>9}{'floor':>9}  billed")
agg = []
for k in sorted(rows):
    r = rows[k]
    cd, z, ex = r['calldata bytes'], r['calldata zero bytes'], r['execution gas (call, warm)']
    t = tokens(cd, z)
    std = 21000 + 4*t + ex
    flr = 21000 + 10*t
    billed = 'FLOOR' if flr > std else 'standard'
    agg.append((t, ex, std, flr))
    print(f"{k:<26}{r['signature bytes']:>6}{cd:>6}{z:>5}{t:>8}{ex:>8}{std:>9}{flr:>9}  {billed}")

n = len(agg)
print(f"\nmean over {n} vectors: tokens={sum(a[0] for a in agg)/n:.1f} exec={sum(a[1] for a in agg)/n:.1f} "
      f"std={sum(a[2] for a in agg)/n:.1f} floor={sum(a[3] for a in agg)/n:.1f}")
print(f"min/max exec: {min(a[1] for a in agg)} / {max(a[1] for a in agg)}")
print(f"min/max floor: {min(a[3] for a in agg)} / {max(a[3] for a in agg)}")
