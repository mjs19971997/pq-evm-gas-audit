// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

// (1) Negative coverage the official ACVP corpus does NOT contain.
//     Its five sigVer reasons are: valid, modified message, and modified
//     signature in the commitment / z / hint regions. There is no
//     WRONG-PUBLIC-KEY case, so one is added here against a second, genuinely
//     independent key derived from a different seed.
// (2) Re-confirmation of the Addendum D immune-bracket figure for ML-DSA-44.
//
// Inherits PROFILE_E2ETest only to reuse its ffi-built fixture and setUp.

import {console2} from "forge-std/Test.sol";
import {PROFILE_E2ETest} from "./PROFILE_E2E.t.sol";
import {PK_SIZE} from "../src/MLDSA44Verifier.sol";

contract Probe9MLDSANegative is PROFILE_E2ETest {
    address wrongPk;

    /// Deploy a pk blob the same way setUp does: 0x00 (EIP-3541) || payload.
    function _deployPk(bytes memory blob) internal returns (address ptr) {
        bytes memory data = bytes.concat(hex"00", blob);
        bytes memory initCode = abi.encodePacked(
            bytes1(0x61), uint16(data.length), hex"600e600039",
            bytes1(0x61), uint16(data.length), hex"6000f3", data
        );
        assembly ("memory-safe") { ptr := create(0, add(initCode, 32), mload(initCode)) }
        require(ptr != address(0), "pk deploy failed");
    }

    function _secondKey() internal returns (address) {
        string[] memory cmds = new string[](4);
        cmds[0] = PY;
        cmds[1] = PKGEN;
        cmds[2] = "seed";
        // a different seed => a genuinely independent key, not a mutated one
        cmds[3] = "1111111111111111111111111111111111111111111111111111111111111111";
        bytes memory blob = vm.ffi(cmds);
        require(blob.length == PK_SIZE, "second pk blob size");
        return _deployPk(blob);
    }

    /// Control: the fixture must verify under its own key, or the negatives prove nothing.
    function test_N0_control_validAccepts() public {
        assertTrue(opt.verify(optPk, FFI_MSG, sig), "control: valid signature must be accepted");
        console2.log("N0 control valid signature accepted: true");
    }

    /// WRONG PUBLIC KEY -- absent from the ACVP corpus.
    function test_N1_wrongPublicKeyRejected() public {
        wrongPk = _secondKey();
        require(wrongPk != optPk, "second key must be a distinct contract");
        bool ok = opt.verify(wrongPk, FFI_MSG, sig);
        assertFalse(ok, "a valid signature must NOT verify under a different public key");
        console2.log("N1 valid sig under a DIFFERENT key -> rejected:", !ok);
    }

    /// Mutated message (independent of the ACVP class, on this fixture).
    function test_N2_mutatedMessageRejected() public {
        bytes memory m = FFI_MSG;
        m[0] = bytes1(uint8(m[0]) ^ 0x01);
        bool ok = opt.verify(optPk, m, sig);
        assertFalse(ok, "mutated message must be rejected");
        console2.log("N2 mutated message -> rejected:", !ok);
    }

    /// Mutated signature, one bit, in each of the three FIPS 204 regions.
    function test_N3_mutatedSignatureRegionsRejected() public {
        uint16[3] memory offsets = [uint16(0), uint16(100), uint16(2400)]; // c~, z, hint
        for (uint256 i = 0; i < 3; i++) {
            bytes memory s = bytes.concat(sig);
            s[offsets[i]] = bytes1(uint8(s[offsets[i]]) ^ 0x01);
            bool ok = opt.verify(optPk, FFI_MSG, s);
            assertFalse(ok, "mutated signature must be rejected");
            console2.log("N3 sig byte flipped at offset -> rejected:", offsets[i], !ok);
        }
    }

    /// Truncated and over-long signatures must be rejected, not mis-parsed.
    function test_N4_malformedLengthRejected() public {
        bytes memory shortSig = new bytes(2419);
        for (uint256 i = 0; i < 2419; i++) shortSig[i] = sig[i];
        (bool okCall, bytes memory ret) = address(opt).staticcall(
            abi.encodeWithSignature("verify(address,bytes,bytes)", optPk, FFI_MSG, shortSig));
        bool accepted = okCall && ret.length == 32 && abi.decode(ret, (bool));
        assertFalse(accepted, "truncated signature must not be accepted");
        console2.log("N4 truncated sig (2419B) accepted:", accepted, "(call reverted:", !okCall);
    }

    /// Addendum D re-confirmation: immune bracket, raw staticcall, nothing allocated inside.
    function test_N5_reconfirmImmuneBracket() public view {
        bytes memory cd = abi.encodeWithSignature(
            "verify(address,bytes,bytes)", optPk, FFI_MSG, sig);
        address a = address(opt);
        bool ok;
        uint256 used;
        // warm
        assembly { pop(staticcall(gas(), a, add(cd, 32), mload(cd), 0, 32)) }
        uint256 g = gasleft();
        assembly {
            let s := staticcall(gas(), a, add(cd, 32), mload(cd), 0, 32)
            ok := and(s, mload(0))
        }
        used = g - gasleft();
        require(ok, "verify rejected a valid signature");
        console2.log("N5 immune-bracket exec gas (expect 1225581):", used);
    }

    /// Same nominal measurement, but with Probe8's exact bracket structure
    /// (bracket inside its own internal function, no warm-up call in scope).
    /// Isolates whether the 12-gas delta is bracket CODE rather than state.
    function _mA(bytes memory cd) internal view returns (uint256 used) {
        address a = address(opt);
        bool ok;
        uint256 g = gasleft();
        assembly {
            let s := staticcall(gas(), a, add(cd, 32), mload(cd), 0, 32)
            ok := and(s, mload(0))
        }
        used = g - gasleft();
        require(ok, "rejected");
    }

    function test_N6_bracketStructureDelta() public view {
        bytes memory cd = abi.encodeWithSignature(
            "verify(address,bytes,bytes)", optPk, FFI_MSG, sig);
        _mA(cd); // warm
        uint256 viaFn = _mA(cd);
        console2.log("N6 Probe8-style bracket (internal fn):", viaFn);
    }
}
