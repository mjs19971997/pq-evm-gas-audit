// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {SLH_DSA_SHA2_128_24_Verifier} from "../src/SlhDsaSha2_128_24.sol";
import {Vectors} from "./Vectors.sol";
import {Slh24Vector2} from "./Slh24Vector2.sol";

/// A second positive vector for SLH-DSA-SHA2-128-24, measured under the same call-only bracket.
contract Slh24Vector2Test {
    event log_named_uint(string key, uint256 val);

    SLH_DSA_SHA2_128_24_Verifier sd = new SLH_DSA_SHA2_128_24_Verifier();

    function fmp() internal pure returns (uint256 p) { assembly { p := mload(0x40) } }

    function run(address a, bytes memory cd) internal view returns (bool ok, uint256 used) {
        uint256 g = gasleft();
        assembly {
            let success := staticcall(gas(), a, add(cd, 32), mload(cd), 0, 32)
            ok := and(success, mload(0))
        }
        used = g - gasleft();
    }

    function report(string memory label, bytes memory cd, uint256 sigLen) internal {
        uint256 ptr = fmp();
        (bool ok,) = run(address(sd), cd);
        require(ok, string.concat(label, ": a valid vector was REJECTED"));
        uint256 used;
        (ok, used) = run(address(sd), cd);
        require(ok);
        uint256 zeros;
        for (uint256 i = 0; i < cd.length; i++) if (cd[i] == 0) zeros++;
        emit log_named_uint(string.concat(label, ": signature bytes"), sigLen);
        emit log_named_uint(string.concat(label, ": calldata bytes"), cd.length);
        emit log_named_uint(string.concat(label, ": calldata zero bytes"), zeros);
        emit log_named_uint(string.concat(label, ": free-memory pointer at bracket start"), ptr);
        emit log_named_uint(string.concat(label, ": execution gas (call, warm)"), used);
    }

    function test_slh24_vector2_kat_counter0() public {
        report("SLH-DSA-SHA2-128-24 vector 2 (kat-counter0)",
            abi.encodeCall(sd.verify, (Slh24Vector2.SEED, Slh24Vector2.ROOT, Slh24Vector2.MSG, Slh24Vector2.sig())),
            Slh24Vector2.sig().length);
    }

    /// The two vectors must be genuinely distinct, and each signature must be bound to its own
    /// message: swapping them across vectors must be rejected.
    function test_slh24_two_vectors_are_distinct_and_bound() public view {
        require(Slh24Vector2.MSG != Vectors.SD_MSG, "messages identical: not a second vector");
        require(keccak256(Slh24Vector2.sig()) != keccak256(Vectors.sdSig()), "signatures identical");
        require(Slh24Vector2.SEED == Vectors.SD_SEED && Slh24Vector2.ROOT == Vectors.SD_ROOT, "key differs");

        // vector 1's signature under vector 2's message, and vice versa: both must fail
        (bool a, bytes memory ra) = address(sd).staticcall(abi.encodeWithSelector(
            sd.verify.selector, Vectors.SD_SEED, Vectors.SD_ROOT, Slh24Vector2.MSG, Vectors.sdSig()));
        require(a && !abi.decode(ra, (bool)), "cross-pair 1 accepted");
        (bool b, bytes memory rb) = address(sd).staticcall(abi.encodeWithSelector(
            sd.verify.selector, Vectors.SD_SEED, Vectors.SD_ROOT, Vectors.SD_MSG, Slh24Vector2.sig()));
        require(b && !abi.decode(rb, (bool)), "cross-pair 2 accepted");
    }
}
