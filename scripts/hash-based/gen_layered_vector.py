import json, sys
fx, out = sys.argv[1], sys.argv[2]
d = json.load(open(fx, encoding='utf-8'))
v = d['vectors'][0]
sig = v['sig'][2:]
print("declared sig_len:", d['sig_len'], " actual bytes:", len(sig)//2)
assert len(sig)//2 == d['sig_len']
print("vector keys:", sorted(v.keys()))
print("params:", d.get('params'))
with open(out, 'w', encoding='utf-8', newline='\n') as f:
    f.write('// SPDX-License-Identifier: MIT\n')
    f.write('// Extracted verbatim from leansphincs-layered-keccak-kat.json vectors[0]. See REPORT.md.\n')
    f.write('pragma solidity 0.8.39;\n\n')
    f.write('library LayeredVector {\n')
    f.write(f'    bytes32 internal constant PK_SEED = {v["pkSeed"]};\n')
    f.write(f'    bytes32 internal constant PK_ROOT = {v["pkRoot"]};\n')
    f.write(f'    bytes32 internal constant MESSAGE = {v["message"]};\n')
    f.write(f'    function sig() internal pure returns (bytes memory) {{ return hex"{sig}"; }}\n')
    f.write('}\n')
print("wrote", out)
