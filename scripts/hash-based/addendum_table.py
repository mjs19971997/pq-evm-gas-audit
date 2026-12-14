import re, sys
rows = {}
order = []
for log in sys.argv[1:]:
    for line in open(log, encoding='utf-8', errors='replace'):
        m = re.match(r'\s+(.+?): (signature bytes|calldata bytes|calldata zero bytes|execution gas \(call, warm\)|free-memory pointer at bracket start): (\d+)', line)
        if m:
            k = m.group(1)
            if k not in rows: rows[k] = {}; order.append(k)
            rows[k][m.group(2)] = int(m.group(3))

print(f"| measured region | sig B | calldata B | zero B | tokens | exec gas | tx standard | tx floor | billed | 6xtokens vs exec |")
print(f"|---|---:|---:|---:|---:|---:|---:|---:|---|---|")
for k in order:
    r = rows[k]
    if 'calldata bytes' not in r: continue
    cd, z, ex = r['calldata bytes'], r['calldata zero bytes'], r['execution gas (call, warm)']
    t = z + 4*(cd - z)
    std = 21000 + 4*t + ex
    flr = 21000 + 10*t
    regime = f"floor binds (+{6*t-ex:,} free)" if 6*t > ex else f"exec dominates (+{ex-6*t:,})"
    which = "**floor** " + f"{flr:,}" if flr > std else "standard " + f"{std:,}"
    print(f"| {k} | {r.get('signature bytes',0):,} | {cd:,} | {z} | {t:,} | {ex:,} | {std:,} | {flr:,} | {which} | {regime} |")
