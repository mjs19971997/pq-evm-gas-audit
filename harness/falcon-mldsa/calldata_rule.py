"""Exact EIP-7623 accounting for a Falcon-512 verification transaction.

Breaks the calldata down byte by byte under several candidate inclusion rules,
so the difference between 88,600 and 96,520 is attributable rather than argued.
Uses the real NIST KAT vector 0 parsed from the ETHFALCON repo.
"""
import sys, os

ETHFALCON = sys.argv[1]
rsp = open(os.path.join(ETHFALCON, 'test/falcon512-KAT.rsp')).read()
blk = [b for b in rsp.split('\n\n') if 'count =' in b][0]
rec = dict(l.split(' = ', 1) for l in blk.strip().split('\n') if ' = ' in l)
pk = bytes.fromhex(rec['pk'])
sm = bytes.fromhex(rec['sm'])
mlen = int(rec['mlen'])
msg = sm[-mlen:]
sig = sm[:len(sm) - mlen]          # salt || compressed s2, as the KAT encodes it

print("=== source bytes (NIST KAT vector 0) ===")
print(f"  pk                 : {len(pk)} B")
print(f"  sm (sig||msg)      : {len(sm)} B")
print(f"  mlen               : {mlen} B")
print(f"  sig = sm minus msg : {len(sig)} B")
print(f"  nominal Falcon-512 signature size (spec) : 666 B")
print()

def pad32(n):
    return (32 - (n % 32)) % 32

def enc_dynamic(b):
    """ABI tail for one dynamic bytes arg: 32-byte length word + data + padding."""
    return b'\x00' * 31 + bytes([len(b) >> 0 & 0xff]) if False else (
        len(b).to_bytes(32, 'big') + b + b'\x00' * pad32(len(b)))

def abi_encode_bytes_args(args, selector=False):
    """Mimic abi.encode(bytes,bytes,...) : head of offset words, then tails."""
    head = b''
    tail = b''
    base = 32 * len(args)
    for a in args:
        head += (base + len(tail)).to_bytes(32, 'big')
        tail += enc_dynamic(a)
    out = head + tail
    if selector:
        out = b'\xaa\xbb\xcc\xdd' + out      # 4-byte selector, non-zero bytes
    return out

def tokens_actual(b):
    return sum(1 if x == 0 else 4 for x in b)

def tokens_worstcase(b):
    return 4 * len(b)

def report(name, cd):
    z = sum(1 for x in cd if x == 0)
    ta, tw = tokens_actual(cd), tokens_worstcase(cd)
    print(f"{name}")
    print(f"    calldata bytes            : {len(cd)}")
    print(f"    zero bytes                : {z}   ({100*z/len(cd):.1f}%)")
    print(f"    tokens, ACTUAL  (z + 4nz) : {ta:>7}   floor = 21000+10t = {21000+10*ta:>8}")
    print(f"    tokens, WORST   (4 x len) : {tw:>7}   floor = 21000+10t = {21000+10*tw:>8}")
    print()
    return len(cd), z, ta, tw

print("=== candidate inclusion rules ===")
print()
r1 = report("R1  abi.encode(pk, sm, msg), NO selector   [Addendum B / 4.5 as published]",
            abi_encode_bytes_args([pk, sm, msg]))
r2 = report("R2  selector + abi.encode(pk, sig, msg)    [full tx calldata, key shipped]",
            abi_encode_bytes_args([pk, sig, msg], selector=True))
r3 = report("R3  selector + abi.encode(sig, msg)        [key pre-registered on-chain]",
            abi_encode_bytes_args([sig, msg], selector=True))
r4 = report("R4  raw concatenation pk||sig||msg, no ABI [theoretical minimum]",
            pk + sig + msg)
r5 = report("R5  raw concatenation sig||msg, no ABI     [minimum, key pre-registered]",
            sig + msg)

print("=== where 88,600 and 96,520 come from ===")
cd1 = abi_encode_bytes_args([pk, sm, msg])
print(f"  Both used the SAME byte string: R1, {len(cd1)} bytes.")
print(f"  88,600 = 21000 + 10 * {tokens_actual(cd1)}  (ACTUAL zero/non-zero split)")
print(f"  96,520 = 21000 + 10 * {tokens_worstcase(cd1)}  (WORST case, every byte counted non-zero)")
print(f"  difference = {21000+10*tokens_worstcase(cd1) - (21000+10*tokens_actual(cd1))} gas,"
      f" entirely from {sum(1 for x in cd1 if x==0)} zero bytes counted at 4 instead of 1.")
