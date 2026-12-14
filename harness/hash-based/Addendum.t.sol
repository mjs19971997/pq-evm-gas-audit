// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {LeanSphincs} from "../src/LeanSphincs.sol";
import {SLH_DSA_SHA2_128_24_Verifier} from "../src/SlhDsaSha2_128_24.sol";
import {LeanSphincsLayeredAsm} from "../src/LeanSphincsLayeredAsm.sol";
import {Vectors} from "./Vectors.sol";
import {LayeredVector} from "./LayeredVector.sol";

/// Addendum: (a) re-confirm the three figures under the call-only bracket while printing the
/// caller's free-memory pointer at bracket start, and (b) negative tests for the 128-24 verifier,
/// for which no official vector set exists.
contract AddendumTest {
    event log_named_uint(string key, uint256 val);
    event log_named_string(string key, string val);

    LeanSphincs ls = new LeanSphincs();
    SLH_DSA_SHA2_128_24_Verifier sd = new SLH_DSA_SHA2_128_24_Verifier();
    LeanSphincsLayeredAsm lay = new LeanSphincsLayeredAsm();

    function fmp() internal pure returns (uint256 p) {
        assembly { p := mload(0x40) }
    }

    /// Call-only bracket: gasleft() delta encloses exactly one cross-contract staticcall.
    function run(address a, bytes memory cd) internal view returns (bool ok, uint256 used, uint256 ptr) {
        ptr = fmp();
        uint256 g = gasleft();
        assembly {
            let success := staticcall(gas(), a, add(cd, 32), mload(cd), 0, 32)
            ok := and(success, mload(0))
        }
        used = g - gasleft();
    }

    function report(string memory label, address a, bytes memory cd) internal {
        (bool ok,,) = run(a, cd);
        require(ok, "valid signature rejected");
        uint256 used; uint256 ptr;
        (ok, used, ptr) = run(a, cd);
        require(ok);
        emit log_named_uint(string.concat(label, ": free-memory pointer at bracket start"), ptr);
        emit log_named_uint(string.concat(label, ": execution gas (call, warm)"), used);
    }

    function lsCd() internal view returns (bytes memory) {
        return abi.encodeCall(ls.verify, (Vectors.LS_P, Vectors.LS_ROOT, Vectors.LS_M0, Vectors.LS_M1, Vectors.lsSig()));
    }
    function sdCd() internal view returns (bytes memory) {
        return abi.encodeCall(sd.verify, (Vectors.SD_SEED, Vectors.SD_ROOT, Vectors.SD_MSG, Vectors.sdSig()));
    }
    function layCd() internal view returns (bytes memory) {
        return abi.encodeCall(lay.verify,
            (LayeredVector.PK_SEED0, LayeredVector.PK_ROOT0, LayeredVector.MESSAGE0, LayeredVector.sig0()));
    }

    // ---- (a) re-confirmation, baseline free-memory pointer -------------------------------

    function test_reconfirm_leanSphincs()       public { report("leanSPHINCS", address(ls), lsCd()); }
    function test_reconfirm_slhDsa_128_24()     public { report("SLH-DSA-SHA2-128-24", address(sd), sdCd()); }
    function test_reconfirm_leanSphincsLayered() public { report("leanSPHINCS-layered v0", address(lay), layCd()); }

    /// Advance the caller's FREE-MEMORY POINTER (not merely the high-water mark) before measuring.
    /// `new bytes(n)` moves 0x40; an `mstore` at a high offset does not.
    function _advancePointer(uint256 nBytes) internal pure returns (bytes memory b) {
        b = new bytes(nBytes);
        b[0] = 0x01;
        b[nBytes - 1] = 0x01;
    }

    function test_reconfirm_leanSphincs_fmp_1MB() public {
        bytes memory pad = _advancePointer(1_000_000);
        require(pad.length == 1_000_000);
        report("leanSPHINCS (fmp advanced ~1 MB)", address(ls), lsCd());
    }
    function test_reconfirm_slhDsa_fmp_1MB() public {
        bytes memory pad = _advancePointer(1_000_000);
        require(pad.length == 1_000_000);
        report("SLH-DSA-SHA2-128-24 (fmp advanced ~1 MB)", address(sd), sdCd());
    }
    function test_reconfirm_layered_fmp_1MB() public {
        bytes memory pad = _advancePointer(1_000_000);
        require(pad.length == 1_000_000);
        report("leanSPHINCS-layered v0 (fmp advanced ~1 MB)", address(lay), layCd());
    }
    function test_reconfirm_leanSphincs_fmp_3MB() public {
        bytes memory pad = _advancePointer(3_000_000);
        require(pad.length == 3_000_000);
        report("leanSPHINCS (fmp advanced ~3 MB)", address(ls), lsCd());
    }

    // ---- (b) negative tests for SLH-DSA-SHA2-128-24 --------------------------------------
    // No official vector set exists for the SP 800-230 128-24 parameter set, so these are
    // constructed mutations of the one pinned KAT. Each must be REJECTED (return false, not revert).

    uint256 internal nAccepted;
    uint256 internal nReturnedFalse;
    uint256 internal nReverted;

    /// Classify an invalid input into: ACCEPTED (a real soundness failure), rejected by
    /// returning false, or rejected by reverting. Reverting is a safe rejection, but differs
    /// from the "MUST return false, never revert" contract the 128s verifier follows.
    function _classify(bytes32 seed, bytes32 root, bytes32 m, bytes memory sig, string memory what) internal {
        (bool s, bytes memory r) = address(sd).staticcall(
            abi.encodeWithSelector(sd.verify.selector, seed, root, m, sig));
        if (!s) { nReverted++; return; }
        require(r.length >= 32, string.concat(what, ": short return data"));
        if (abi.decode(r, (bool))) { nAccepted++; revert(string.concat(what, ": ACCEPTED an invalid signature")); }
        nReturnedFalse++;
    }

    function test_neg_slhDsa_mutated_signature_every_byte_boundary() public {
        // first byte, last byte, and one byte in each 256-byte stride
        for (uint256 off = 0; off < 3856; off += 241) {
            bytes memory s = Vectors.sdSig();
            s[off] ^= 0x01;
            _classify(Vectors.SD_SEED, Vectors.SD_ROOT, Vectors.SD_MSG, s, "signature byte flipped");
        }
        bytes memory last = Vectors.sdSig();
        last[3855] ^= 0x80;
        _classify(Vectors.SD_SEED, Vectors.SD_ROOT, Vectors.SD_MSG, last, "signature last byte flipped");
        _emitCounts("mutated signature");
    }

    function test_neg_slhDsa_mutated_message_every_bit() public {
        for (uint256 b = 0; b < 256; b++) {
            bytes32 m = bytes32(uint256(Vectors.SD_MSG) ^ (uint256(1) << b));
            _classify(Vectors.SD_SEED, Vectors.SD_ROOT, m, Vectors.sdSig(), "message bit flipped");
        }
        _emitCounts("mutated message (256 bit flips)");
    }

    function test_neg_slhDsa_wrong_public_key_every_bit() public {
        for (uint256 b = 0; b < 256; b++) {
            bytes32 seed = bytes32(uint256(Vectors.SD_SEED) ^ (uint256(1) << b));
            _classify(seed, Vectors.SD_ROOT, Vectors.SD_MSG, Vectors.sdSig(), "pkSeed bit flipped");
            bytes32 root = bytes32(uint256(Vectors.SD_ROOT) ^ (uint256(1) << b));
            _classify(Vectors.SD_SEED, root, Vectors.SD_MSG, Vectors.sdSig(), "pkRoot bit flipped");
        }
        _emitCounts("wrong public key (512 bit flips)");
    }

    function test_neg_slhDsa_wrong_signature_length() public {
        bytes memory longer = bytes.concat(Vectors.sdSig(), hex"00");
        _classify(Vectors.SD_SEED, Vectors.SD_ROOT, Vectors.SD_MSG, longer, "signature one byte longer");
        bytes memory s = Vectors.sdSig();
        assembly { mstore(s, sub(mload(s), 1)) }
        _classify(Vectors.SD_SEED, Vectors.SD_ROOT, Vectors.SD_MSG, s, "signature one byte shorter");
        _classify(Vectors.SD_SEED, Vectors.SD_ROOT, Vectors.SD_MSG, hex"", "empty signature");
        _emitCounts("wrong signature length");
    }

    function test_neg_slhDsa_swapped_key_halves() public {
        _classify(Vectors.SD_ROOT, Vectors.SD_SEED, Vectors.SD_MSG, Vectors.sdSig(), "pkSeed/pkRoot swapped");
        _emitCounts("swapped key halves");
    }

    function _emitCounts(string memory label) internal {
        emit log_named_uint(string.concat(label, ": accepted (must be 0)"), nAccepted);
        emit log_named_uint(string.concat(label, ": rejected by returning false"), nReturnedFalse);
        emit log_named_uint(string.concat(label, ": rejected by reverting"), nReverted);
    }

    /// Control: the unmutated vector still verifies, so the rejections above are not vacuous.
    function test_neg_control_pinned_vector_still_verifies() public view {
        (bool okCall, bytes memory r) = address(sd).staticcall(abi.encodeWithSelector(
            sd.verify.selector, Vectors.SD_SEED, Vectors.SD_ROOT, Vectors.SD_MSG, Vectors.sdSig()));
        require(okCall && r.length >= 32 && abi.decode(r, (bool)), "control: pinned KAT must verify");
    }
}
