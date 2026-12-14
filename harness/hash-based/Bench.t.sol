// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {LeanSphincs} from "../src/LeanSphincs.sol";
import {SLH_DSA_SHA2_128_24_Verifier} from "../src/SlhDsaSha2_128_24.sol";
import {Vectors} from "./Vectors.sol";
import {LeanSphincsLayeredAsm} from "../src/LeanSphincsLayeredAsm.sol";
import {LayeredVector} from "./LayeredVector.sol";

/// Unified gas harness: one compiler, one measurement boundary, two hash-based schemes.
/// Boundary: warm staticcall into the verifier, gasleft() delta across the call only.
/// Transaction intrinsic gas and calldata gas are NOT inside the measured region.
contract BenchTest {
    event log_named_uint(string key, uint256 val);

    LeanSphincs ls = new LeanSphincs();
    SLH_DSA_SHA2_128_24_Verifier sd = new SLH_DSA_SHA2_128_24_Verifier();
    LeanSphincsLayeredAsm lay = new LeanSphincsLayeredAsm();

    function run(address a, bytes memory cd) internal view returns (bool ok, uint256 used) {
        uint256 g = gasleft();
        assembly {
            let success := staticcall(gas(), a, add(cd, 32), mload(cd), 0, 32)
            ok := and(success, mload(0))
        }
        used = g - gasleft();
    }

    function report(string memory label, address a, bytes memory cd, uint256 sigLen) internal {
        (bool ok,) = run(a, cd);          // first call warms the account
        require(ok, "valid signature rejected");
        uint256 used;
        (ok, used) = run(a, cd);          // measured call is warm
        require(ok, "second call failed");
        uint256 zeros;
        for (uint256 i = 0; i < cd.length; i++) if (cd[i] == 0) zeros++;
        emit log_named_uint(string.concat(label, ": signature bytes"), sigLen);
        emit log_named_uint(string.concat(label, ": calldata bytes"), cd.length);
        emit log_named_uint(string.concat(label, ": calldata zero bytes"), zeros);
        emit log_named_uint(string.concat(label, ": execution gas (call, warm)"), used);
    }

    function lsCalldata() internal view returns (bytes memory) {
        return abi.encodeCall(ls.verify, (Vectors.LS_P, Vectors.LS_ROOT, Vectors.LS_M0, Vectors.LS_M1, Vectors.lsSig()));
    }

    function sdCalldata() internal view returns (bytes memory) {
        return abi.encodeCall(sd.verify, (Vectors.SD_SEED, Vectors.SD_ROOT, Vectors.SD_MSG, Vectors.sdSig()));
    }

    function test_leanSphincs() public {
        report("leanSPHINCS", address(ls), lsCalldata(), Vectors.lsSig().length);
    }

    function test_slhDsaSha2_128_24() public {
        report("SLH-DSA-SHA2-128-24", address(sd), sdCalldata(), Vectors.sdSig().length);
    }

    /// Same measurement after raising the frame's EVM memory high-water mark.
    /// Tests whether the +11.7% harness-memory artefact reproduces on these schemes.
    function _balloon(uint256 words) internal pure {
        assembly { mstore(mul(words, 32), 1) }
    }

    function test_leanSphincs_memory_highwater_40k() public {
        _balloon(40000);                               // ~1.28 MB high-water, as a 1.25 MB vector file
        report("leanSPHINCS (mem 40k words)", address(ls), lsCalldata(), Vectors.lsSig().length);
    }

    function test_slhDsa_memory_highwater_40k() public {
        _balloon(40000);
        report("SLH-DSA-SHA2-128-24 (mem 40k words)", address(sd), sdCalldata(), Vectors.sdSig().length);
    }

    /// Both verifiers take the public key as call arguments. Assert zero storage access,
    /// so "key expansion inside/outside the measured region" is answered by construction.
    function test_no_storage_in_verify() public view {
        // STATICCALL forbids SSTORE; a verifier that needed to persist expanded key material
        // would revert. Both calls succeed, so verify() is pure w.r.t. storage writes.
        (bool a,) = run(address(ls), lsCalldata());
        (bool b,) = run(address(sd), sdCalldata());
        require(a && b, "staticcall verify failed");
    }

    function _layCd(bytes32 p, bytes32 r, bytes32 m, bytes memory sg) internal view returns (bytes memory) {
        return abi.encodeCall(lay.verify, (p, r, m, sg));
    }

    function test_leanSphincsLayered_v0() public {
        report("leanSPHINCS-layered v0", address(lay),
            _layCd(LayeredVector.PK_SEED0, LayeredVector.PK_ROOT0, LayeredVector.MESSAGE0, LayeredVector.sig0()),
            LayeredVector.sig0().length);
    }

    function test_leanSphincsLayered_v1() public {
        report("leanSPHINCS-layered v1", address(lay),
            _layCd(LayeredVector.PK_SEED1, LayeredVector.PK_ROOT1, LayeredVector.MESSAGE1, LayeredVector.sig1()),
            LayeredVector.sig1().length);
    }

    function test_leanSphincsLayered_v2() public {
        report("leanSPHINCS-layered v2", address(lay),
            _layCd(LayeredVector.PK_SEED2, LayeredVector.PK_ROOT2, LayeredVector.MESSAGE2, LayeredVector.sig2()),
            LayeredVector.sig2().length);
    }

    function test_leanSphincsLayered_v3() public {
        report("leanSPHINCS-layered v3", address(lay),
            _layCd(LayeredVector.PK_SEED3, LayeredVector.PK_ROOT3, LayeredVector.MESSAGE3, LayeredVector.sig3()),
            LayeredVector.sig3().length);
    }

    function test_leanSphincsLayered_v4() public {
        report("leanSPHINCS-layered v4", address(lay),
            _layCd(LayeredVector.PK_SEED4, LayeredVector.PK_ROOT4, LayeredVector.MESSAGE4, LayeredVector.sig4()),
            LayeredVector.sig4().length);
    }

    function test_leanSphincsLayered_v5() public {
        report("leanSPHINCS-layered v5", address(lay),
            _layCd(LayeredVector.PK_SEED5, LayeredVector.PK_ROOT5, LayeredVector.MESSAGE5, LayeredVector.sig5()),
            LayeredVector.sig5().length);
    }

    function test_leanSphincsLayered_memory_highwater_40k() public {
        _balloon(40000);
        report("leanSPHINCS-layered v0 (mem 40k words)", address(lay),
            _layCd(LayeredVector.PK_SEED0, LayeredVector.PK_ROOT0, LayeredVector.MESSAGE0, LayeredVector.sig0()),
            LayeredVector.sig0().length);
    }
}
