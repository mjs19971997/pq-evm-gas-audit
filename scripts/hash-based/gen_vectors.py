import re, sys
ls_test, sm_test, out = sys.argv[1], sys.argv[2], sys.argv[3]

src = open(ls_test, encoding='utf-8').read()
# check("python_key0_0", P, root, m0, m1, hex"....");
m = re.search(r'check\("python_key0_0",\s*(0x[0-9a-fA-F]+),\s*(0x[0-9a-fA-F]+),\s*(0x[0-9a-fA-F]+),\s*(0x[0-9a-fA-F]+),\s*\n?\s*hex"([0-9a-f]+)"\)', src)
assert m, "leanSphincs vector not found"
P, root, m0, m1, sig = m.groups()
assert len(sig) % 2 == 0
print(f"leanSphincs sig bytes = {len(sig)//2}")

src2 = open(sm_test, encoding='utf-8').read()
def const(name):
    mm = re.search(rf'bytes32 constant {name}\s*=\s*(0x[0-9a-fA-F]+);', src2)
    assert mm, name
    return mm.group(1)
SEED, ROOT, MSG = const('SEED'), const('ROOT'), const('MSG')
mm = re.search(r'bytes constant SIG = hex"([0-9a-f]+)";', src2)
assert mm, "slh sig"
sig2 = mm.group(1)
print(f"SLH-DSA-SHA2-128-24 sig bytes = {len(sig2)//2}")

with open(out, 'w', encoding='utf-8', newline='\n') as f:
    f.write('// SPDX-License-Identifier: MIT\n')
    f.write('// Vectors extracted verbatim from the upstream test suites; see REPORT.md for provenance.\n')
    f.write('pragma solidity 0.8.39;\n\n')
    f.write('library Vectors {\n')
    f.write(f'    bytes32 internal constant LS_P    = {P};\n')
    f.write(f'    bytes32 internal constant LS_ROOT = {root};\n')
    f.write(f'    bytes32 internal constant LS_M0   = {m0};\n')
    f.write(f'    bytes32 internal constant LS_M1   = {m1};\n')
    f.write(f'    function lsSig() internal pure returns (bytes memory) {{ return hex"{sig}"; }}\n\n')
    f.write(f'    bytes32 internal constant SD_SEED = {SEED};\n')
    f.write(f'    bytes32 internal constant SD_ROOT = {ROOT};\n')
    f.write(f'    bytes32 internal constant SD_MSG  = {MSG};\n')
    f.write(f'    function sdSig() internal pure returns (bytes memory) {{ return hex"{sig2}"; }}\n')
    f.write('}\n')
print("wrote", out)
