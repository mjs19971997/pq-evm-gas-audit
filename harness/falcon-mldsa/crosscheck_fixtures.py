"""Independent cross-check of the pre-built ML-DSA-44 fixture shards.

Run from the verifier repo root. Parses the corpus file directly (not through
the repo's builder), verifies record 0 with dilithium_py, and ties it to the
already-passing E2E suite by comparing against that suite's KAT_PK constant.
"""
import re, sys, os
root = os.path.abspath(sys.argv[1])
sys.path.insert(0, os.path.join(root, 'pythonref'))
from dilithium_py.dilithium.default_parameters import Dilithium2 as D
from dilithium_py.shake.shake_wrapper import shake128, shake256
from eth_abi import decode as abi_decode

# --- 1. parse the corpus independently -------------------------------------
rsp = open(os.path.join(root, 'pythonref/assets/PQCsignKAT_Dilithium2.rsp')).read()
blocks = [b for b in rsp.split('\n\n') if 'count =' in b]
print(f"corpus records parsed independently : {len(blocks)}")
rec = dict(l.split(' = ', 1) for l in blocks[0].strip().split('\n') if ' = ' in l)
pk0 = bytes.fromhex(rec['pk']); sm0 = bytes.fromhex(rec['sm']); mlen0 = int(rec['mlen'])
msg0 = sm0[-mlen0:] if len(sm0) > mlen0 else b''
sig0 = sm0[:len(sm0)-mlen0]
print(f"record 0: pk={len(pk0)}B sm={len(sm0)}B mlen={mlen0} -> sig={len(sig0)}B msg={len(msg0)}B")

# --- 2. verify it with the Python reference, independently ------------------
ok = D.verify(pk0, msg0, sig0, _xof=shake256, _xof2=shake128)
print(f"dilithium_py verifies record 0      : {ok}")
assert ok, "corpus record 0 does not verify under the Python reference"

# --- 3. tie it to the already-passing E2E suite -----------------------------
e2e = open(os.path.join(root, 'test/E2E.t.sol')).read()
m = re.search(r'bytes constant KAT_PK\s*=\s*((?:\s*hex"[0-9a-fA-F]*")+)\s*;', e2e)
kat_pk = bytes.fromhex(''.join(re.findall(r'hex"([0-9a-fA-F]*)"', m.group(1))))
print(f"E2E.t.sol KAT_PK constant           : {len(kat_pk)}B")
print(f"MATCHES corpus record 0 pk          : {kat_pk == pk0}")
assert kat_pk == pk0, "E2E KAT_PK does not match corpus record 0"

# --- 4. decode a pre-built shard and check it against the same record -------
hexs = open(os.path.join(root, 'test/fixtures/kat_0.hex')).read().strip()
blob = bytes.fromhex(hexs)
# fx_common encodes the shard as ONE wrapped tuple: abi_encode([type_str], [value])
(pkBlobs, pkIdx, msgs, sigs, expect, labels), = abi_decode(
    ['(bytes[],uint256[],bytes[],bytes[],bool[],string[])'], blob)
print(f"shard kat_0.hex records             : {len(msgs)}")
print(f"  expanded pk blobs                 : {len(pkBlobs)} x {len(pkBlobs[0])}B")
print(f"  all MUST-ACCEPT (expect all true) : {all(expect)}")
print(f"  labels[0]                         : {labels[0]}")
i = labels.index('kat/0') if 'kat/0' in labels else 0
print(f"  shard msg[{i}] == corpus msg0      : {msgs[i] == msg0}")
print(f"  shard sig[{i}] == corpus sig0      : {sigs[i] == sig0}")
assert msgs[i] == msg0 and sigs[i] == sig0, "shard record 0 differs from the corpus"
# every shard signature must verify under the Python reference
# every signature in the shard must verify under the Python reference
pkmap = {}
for b in range(len(blocks)):
    r = dict(l.split(' = ', 1) for l in blocks[b].strip().split('\n') if ' = ' in l)
    pkmap[b] = bytes.fromhex(r['pk'])
good = bad = 0
for j in range(len(msgs)):
    idx = int(re.search(r'(\d+)', labels[j]).group(1))
    if D.verify(pkmap[idx], msgs[j], sigs[j], _xof=shake256, _xof2=shake128):
        good += 1
    else:
        bad += 1
        print(f"  SHARD RECORD {labels[j]} FAILS under dilithium_py")
print(f"  shard signatures verifying under dilithium_py: {good} good, {bad} bad")
assert bad == 0, "a shard record does not verify under the Python reference"
print("CROSS-CHECK PASSED: shard record 0 is byte-identical to the independently")
print("parsed corpus record 0, that record verifies under dilithium_py, and its")
print("public key is the same one the already-passing E2E suite uses.")
