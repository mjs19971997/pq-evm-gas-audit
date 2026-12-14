"""Recompute the EIP-7623 floor on the R4 inclusion rule: raw pk||sig||msg, no ABI framing.
Vectors are read from the upstream sources, not retyped. Zero bytes are counted, never assumed."""
import re, sys, json

SM = 'ext/sphincs-minus/repo/legacy'
LS = 'ext/lean-sphincs/repo/evm'

def word(hexstr):
    h = hexstr.lower().removeprefix('0x')
    assert len(h) == 64, (hexstr, len(h))
    return bytes.fromhex(h)

def top(b, n, label):
    """Take the top n bytes of a 32-byte word; assert the remainder is zero (lossless)."""
    assert len(b) == 32
    assert all(x == 0 for x in b[n:]), f"{label}: low {32-n} bytes are NOT zero -> truncation would lose data"
    return b[:n]

rows = []

# ---- 1. SLH-DSA-SHA2-128-24 : n=16 -> pk = PK.seed(16) || PK.root(16) = 32 B (NIST Table 1: pk 32 B)
src = open(f'{SM}/test/SLH-DSA-SHA2-128-24-KAT.t.sol', encoding='utf-8').read()
c = lambda n: word(re.search(rf'bytes32 constant {n}\s*=\s*(0x[0-9a-fA-F]+);', src).group(1))
sd_sig = bytes.fromhex(re.search(r'bytes constant SIG = hex"([0-9a-f]+)";', src).group(1))
assert len(sd_sig) == 3856
sd_pk = top(c('SEED'), 16, 'SLH24 pkSeed') + top(c('ROOT'), 16, 'SLH24 pkRoot')
sd_msg = c('MSG')                       # full 32-byte word is the message M
rows.append(("SLH-DSA-SHA2-128-24", sd_pk, sd_sig, sd_msg, 139472,
             {'pk': '16+16 (n=16)', 'msg': '32 (full word)'}))

# ---- 2. leanSPHINCS 18+5+5 : n=18 -> pk = P(18) || root(18) = 36 B ; msg = m0(32) || m1(4) = 36 B
t = open(f'{LS}/test/LeanSphincs.t.sol', encoding='utf-8').read()
m = re.search(r'check\("python_key0_0",\s*(0x[0-9a-fA-F]+),\s*(0x[0-9a-fA-F]+),\s*(0x[0-9a-fA-F]+),\s*(0x[0-9a-fA-F]+),\s*\n?\s*hex"([0-9a-f]+)"\)', t)
P, root, m0, m1, lsig = m.groups()
ls_sig = bytes.fromhex(lsig); assert len(ls_sig) == 5646
ls_pk = top(word(P), 18, 'leanSPHINCS P') + top(word(root), 18, 'leanSPHINCS root')
ls_msg = word(m0) + top(word(m1), 4, 'leanSPHINCS m1')
rows.append(("leanSPHINCS 18+5+5", ls_pk, ls_sig, ls_msg, 81919,
             {'pk': '18+18 (n=18)', 'msg': '32+4 (m0||m1)'}))

# ---- 3. leanSPHINCS-layered 10+8+8 : n=16 -> pk = 32 B ("Public key 32 bytes (root || P)")
fx = json.load(open(f'{SM}/test/fixtures/leansphincs-layered-keccak-kat.json', encoding='utf-8'))
v = fx['vectors'][0]
lay_sig = bytes.fromhex(v['sig'][2:]); assert len(lay_sig) == 7740
lay_pk = top(word(v['pkSeed']), 16, 'layered pkSeed') + top(word(v['pkRoot']), 16, 'layered pkRoot')
lay_msg = word(v['message'])
rows.append(("leanSPHINCS-layered 10+8+8 v0", lay_pk, lay_sig, lay_msg, 82062,
             {'pk': '16+16 (n=16)', 'msg': '32 (full word)'}))

print("R4 basis: raw pk||sig||msg, no ABI framing, no selector, no offset/length words")
print("Zero bytes counted from the concatenated raw bytes.\n")
print(f"{'scheme':<30}{'pk':>5}{'sig':>7}{'msg':>5}{'raw B':>8}{'zero':>6}{'tokens':>9}{'floor':>10}{'exec':>10}{'6*tok':>10}  regime")
out = []
for lab, pk, sig, msg, ex, notes in rows:
    raw = pk + sig + msg
    z = raw.count(0)
    tok = z + 4 * (len(raw) - z)
    floor = 21000 + 10 * tok
    std = 21000 + 4 * tok + ex
    regime = 'FLOOR binds' if floor > std else 'exec dominates'
    print(f"{lab:<30}{len(pk):>5}{len(sig):>7}{len(msg):>5}{len(raw):>8}{z:>6}{tok:>9}{floor:>10}{ex:>10}{6*tok:>10}  {regime}")
    out.append(dict(scheme=lab, pk=len(pk), sig=len(sig), msg=len(msg), raw=len(raw), zero=z,
                    tokens=tok, floor=floor, std=std, exec=ex, billed=max(std, floor), regime=regime,
                    notes=notes))

print("\nper-component zero-byte breakdown (sanity):")
for (lab, pk, sig, msg, ex, _), r in zip(rows, out):
    print(f"  {lab:<30} pk {pk.count(0):>3} + sig {sig.count(0):>4} + msg {msg.count(0):>3} = {(pk+sig+msg).count(0):>4}")

print("\nABI basis (already in the report) vs R4, same schemes:")
abi = {"SLH-DSA-SHA2-128-24": (4036, 152), "leanSPHINCS 18+5+5": (5860, 170),
       "leanSPHINCS-layered 10+8+8 v0": (7908, 165)}
for r in out:
    cd, z = abi[r['scheme']]
    at = z + 4*(cd - z); af = 21000 + 10*at
    print(f"  {r['scheme']:<30} ABI {cd:>5} B -> floor {af:>8,}   R4 {r['raw']:>5} B -> floor {r['floor']:>8,}"
          f"   delta {r['floor']-af:>+8,} ({100*(r['floor']-af)/af:+6.2f}%)")

json.dump(out, open(sys.argv[1], 'w', encoding='utf-8'), indent=1)
print(f"\nwrote {sys.argv[1]}")
