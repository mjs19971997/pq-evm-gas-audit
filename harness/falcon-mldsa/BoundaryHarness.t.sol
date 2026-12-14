// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

// Gas-boundary harness for Falcon-512 on the EVM.
//
// Every figure below is an explicitly scoped measurement. The point is that a
// single "Falcon-512 verification gas cost" does not exist: the number depends
// on where the measurement boundary is drawn. Each stage states its own scope.
//
// Inputs are NIST KAT vector 0, parsed at run time from test/falcon512-KAT.rsp
// (wire format), so no figure depends on a pre-digested fixture.

import {Test, console} from "forge-std/Test.sol";
import "../src/ZKNOX_falcon_encodings.sol";
import "../src/ZKNOX_falcon.sol";
import "../src/ZKNOX_ethfalcon.sol";
import "../src/ZKNOX_NTT_falcon.sol";
import {FalconKATFileTest} from "./falcon_KAT_file.t.sol";

contract BoundaryHarness is FalconKATFileTest {
    ZKNOX_ethfalcon ethfalcon = new ZKNOX_ethfalcon();

    // EIP-7623 constants (Prague).
    uint256 constant STANDARD_TOKEN_COST = 4;
    uint256 constant TOTAL_COST_FLOOR_PER_TOKEN = 10;
    uint256 constant TX_BASE = 21000;

    struct Vec {
        bytes pk;
        bytes sm;
        bytes msgRaw;
        uint256 mlen;
    }

    function _loadVector0() internal view returns (Vec memory v) {
        string memory katFile = vm.readFile("test/falcon512-KAT.rsp");
        string[] memory vectors = splitByDoubleNewline(katFile);
        for (uint256 i = 0; i < vectors.length; i++) {
            if (bytes(vectors[i]).length == 0) continue;
            KATVector memory k = parseKATVector(vectors[i]);
            if (k.msg.length == 0 || k.pk.length == 0 || k.sm.length == 0) continue;
            return Vec({pk: k.pk, sm: k.sm, msgRaw: k.msg, mlen: k.mlen});
        }
        revert("no KAT vector parsed");
    }

    /// @dev EIP-7623 calldata token count: 1 per zero byte, 4 per non-zero byte.
    function _tokens(bytes memory data) internal pure returns (uint256 t) {
        for (uint256 i = 0; i < data.length; i++) {
            t += (data[i] == 0) ? 1 : 4;
        }
    }

    function _report(string memory label, uint256 execGas, bytes memory calldataBlob) internal pure {
        uint256 tk = _tokens(calldataBlob);
        uint256 standard = TX_BASE + STANDARD_TOKEN_COST * tk + execGas;
        uint256 floorCost = TX_BASE + TOTAL_COST_FLOOR_PER_TOKEN * tk;
        console.log("---------------------------------------------");
        console.log(label);
        console.log("  exec_gas (gasleft delta, no calldata, no base):", execGas);
        console.log("  calldata_bytes:", calldataBlob.length);
        console.log("  calldata_tokens (EIP-7623):", tk);
        console.log("  tx_total_standard = 21000 + 4*tokens + exec:", standard);
        console.log("  tx_total_floor    = 21000 + 10*tokens      :", floorCost);
        console.log("  billed = max(standard, floor):", standard > floorCost ? standard : floorCost);
    }

    // ===================== NIST-compliant Falcon-512 =====================

    /// Stage 1: verify only. Public key already in NTT/compact form, signature
    /// already decompressed. Account warm. This is the narrowest possible scope.
    function test_B1_NIST_expandedKey_warm() public {
        Vec memory v = _loadVector0();
        (uint256[] memory kpub, uint256[] memory s2, bytes memory salt, bytes memory m) =
            decompress_KAT(v.pk, v.sm, v.mlen);
        uint256[] memory ntth = _ZKNOX_NTT_Compact(_ZKNOX_NTTFW_vectorized(kpub));
        uint256[] memory cs2 = _ZKNOX_NTT_Compact(s2);

        falcon.verify(m, salt, cs2, ntth); // warm the account
        uint256 g0 = gasleft();
        bool ok = falcon.verify(m, salt, cs2, ntth);
        uint256 used = g0 - gasleft();
        assertTrue(ok);
        _report("B1 NIST Falcon-512 | key expansion OUTSIDE | decompression OUTSIDE | WARM", used, abi.encode(m, salt, cs2, ntth));
    }

    /// Stage 2: same as B1 but the verifier account is cold.
    function test_B2_NIST_expandedKey_cold() public {
        Vec memory v = _loadVector0();
        (uint256[] memory kpub, uint256[] memory s2, bytes memory salt, bytes memory m) =
            decompress_KAT(v.pk, v.sm, v.mlen);
        uint256[] memory ntth = _ZKNOX_NTT_Compact(_ZKNOX_NTTFW_vectorized(kpub));
        uint256[] memory cs2 = _ZKNOX_NTT_Compact(s2);

        falcon.verify(m, salt, cs2, ntth);
        vm.cool(address(falcon));
        uint256 g0 = gasleft();
        bool ok = falcon.verify(m, salt, cs2, ntth);
        uint256 used = g0 - gasleft();
        assertTrue(ok);
        _report("B2 NIST Falcon-512 | key expansion OUTSIDE | decompression OUTSIDE | COLD", used, abi.encode(m, salt, cs2, ntth));
    }

    /// Stage 3: public-key NTT expansion moved INSIDE the measured region.
    function test_B3_NIST_keyExpansionInside() public {
        Vec memory v = _loadVector0();
        (uint256[] memory kpub, uint256[] memory s2, bytes memory salt, bytes memory m) =
            decompress_KAT(v.pk, v.sm, v.mlen);

        // Warm up with an independent copy: the NTT helpers transform their
        // input array in place, so reusing kpub/s2 here would corrupt them.
        {
            (uint256[] memory a, uint256[] memory b, bytes memory c, bytes memory d) =
                decompress_KAT(v.pk, v.sm, v.mlen);
            falcon.verify(d, c, _ZKNOX_NTT_Compact(b), _ZKNOX_NTT_Compact(_ZKNOX_NTTFW_vectorized(a)));
        }
        uint256 g0 = gasleft();
        uint256[] memory ntth = _ZKNOX_NTT_Compact(_ZKNOX_NTTFW_vectorized(kpub));
        uint256[] memory cs2 = _ZKNOX_NTT_Compact(s2);
        bool ok = falcon.verify(m, salt, cs2, ntth);
        uint256 used = g0 - gasleft();
        assertTrue(ok);
        _report("B3 NIST Falcon-512 | key expansion INSIDE | decompression OUTSIDE | WARM", used, abi.encode(m, salt, s2, kpub));
    }

    /// Stage 4: full wire format. Compressed signature + encoded public key go in,
    /// boolean comes out. This is what an on-chain account would actually have to do.
    function test_B4_NIST_fullWireFormat() public {
        Vec memory v = _loadVector0();
        {
            (uint256[] memory a, uint256[] memory b, bytes memory c, bytes memory d) =
                decompress_KAT(v.pk, v.sm, v.mlen);
            falcon.verify(d, c, _ZKNOX_NTT_Compact(b), _ZKNOX_NTT_Compact(_ZKNOX_NTTFW_vectorized(a)));
        }
        uint256 g0 = gasleft();
        (uint256[] memory kpub, uint256[] memory s2, bytes memory salt, bytes memory m) =
            decompress_KAT(v.pk, v.sm, v.mlen);
        uint256[] memory ntth = _ZKNOX_NTT_Compact(_ZKNOX_NTTFW_vectorized(kpub));
        uint256[] memory cs2 = _ZKNOX_NTT_Compact(s2);
        bool ok = falcon.verify(m, salt, cs2, ntth);
        uint256 used = g0 - gasleft();
        assertTrue(ok);
        _report("B4 NIST Falcon-512 | key expansion INSIDE | decompression INSIDE | WARM", used, abi.encode(v.pk, v.sm, v.msgRaw));
    }

    // ===================== EVM-friendly ETHFALCON =====================

    /// Stage 5: ETHFALCON (keccak-based hash-to-point instead of SHAKE256),
    /// expanded key, warm. Directly comparable in scope to B1.
    function test_B5_ETHFALCON_expandedKey_warm() public {
        Vec memory v = _loadVector0();
        string memory katFile = vm.readFile("test/ethfalcon512-KAT.rsp");
        string[] memory vectors = splitByDoubleNewline(katFile);
        KATVector memory k;
        for (uint256 i = 0; i < vectors.length; i++) {
            if (bytes(vectors[i]).length == 0) continue;
            k = parseKATVector(vectors[i]);
            if (k.msg.length != 0 && k.pk.length != 0 && k.sm.length != 0) break;
        }
        v; // silence
        (uint256[] memory kpub, uint256[] memory s2, bytes memory salt, bytes memory m) =
            decompress_KAT(k.pk, k.sm, k.mlen);
        uint256[] memory ntth = _ZKNOX_NTT_Compact(_ZKNOX_NTTFW_vectorized(kpub));
        uint256[] memory cs2 = _ZKNOX_NTT_Compact(s2);

        ethfalcon.verify(m, salt, cs2, ntth);
        uint256 g0 = gasleft();
        bool ok = ethfalcon.verify(m, salt, cs2, ntth);
        uint256 used = g0 - gasleft();
        assertTrue(ok);
        _report("B5 ETHFALCON-512 (EVM-friendly) | key expansion OUTSIDE | decompression OUTSIDE | WARM", used, abi.encode(m, salt, cs2, ntth));
    }

    // ===================== Hypothetical precompile =====================

    /// Stage 6: what a precompile-priced verification would actually cost as a
    /// transaction. No verification is performed; this isolates the floor that
    /// EIP-level gas quotes omit. Wire-format calldata, draft EIP-8052 price.
    function test_B6_precompilePriceVsCalldataFloor() public view {
        Vec memory v = _loadVector0();
        bytes memory blob = abi.encode(v.pk, v.sm, v.msgRaw);
        uint256 tk = _tokens(blob);
        uint256 quoted = 3000; // EIP-8052 draft price for Falcon verification
        console.log("=============================================");
        console.log("B6 Hypothetical Falcon precompile, wire-format calldata");
        console.log("  quoted precompile exec price (EIP-8052 draft):", quoted);
        console.log("  calldata_bytes:", blob.length);
        console.log("  calldata_tokens:", tk);
        console.log("  tx_total_standard = 21000 + 4*tokens + 3000:", TX_BASE + STANDARD_TOKEN_COST * tk + quoted);
        console.log("  tx_total_floor    = 21000 + 10*tokens      :", TX_BASE + TOTAL_COST_FLOOR_PER_TOKEN * tk);
        uint256 billed = TX_BASE + STANDARD_TOKEN_COST * tk + quoted;
        uint256 fl = TX_BASE + TOTAL_COST_FLOOR_PER_TOKEN * tk;
        if (fl > billed) billed = fl;
        console.log("  billed:", billed);
        console.log("  ratio billed/quoted (x1000):", (billed * 1000) / quoted);
    }
}
