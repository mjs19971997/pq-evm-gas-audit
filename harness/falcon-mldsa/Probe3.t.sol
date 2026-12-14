// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

// Does a warm-up call in the same test frame change the measured cost of the
// region that follows it? Memory-expansion gas is charged on the frame's
// high-water mark, so a prior identical call should make the SECOND run look
// more expensive, not less. Same boundary in both tests; only the warm-up differs.

import {Test, console} from "forge-std/Test.sol";
import "../src/ZKNOX_falcon_encodings.sol";
import "../src/ZKNOX_falcon.sol";
import "../src/ZKNOX_NTT_falcon.sol";
import {FalconKATFileTest} from "./falcon_KAT_file.t.sol";

contract Probe3 is FalconKATFileTest {
    function _vec0() internal view returns (bytes memory pk, bytes memory sm, uint256 mlen) {
        string memory katFile = vm.readFile("test/falcon512-KAT.rsp");
        string[] memory vectors = splitByDoubleNewline(katFile);
        for (uint256 i = 0; i < vectors.length; i++) {
            if (bytes(vectors[i]).length == 0) continue;
            KATVector memory k = parseKATVector(vectors[i]);
            if (k.msg.length == 0 || k.pk.length == 0 || k.sm.length == 0) continue;
            return (k.pk, k.sm, k.mlen);
        }
        revert("no vector");
    }

    function _measureFullWireFormat(bytes memory pk, bytes memory sm, uint256 mlen)
        internal
        view
        returns (uint256)
    {
        uint256 g0 = gasleft();
        (uint256[] memory kpub, uint256[] memory s2, bytes memory salt, bytes memory m) =
            decompress_KAT(pk, sm, mlen);
        uint256[] memory ntth = _ZKNOX_NTT_Compact(_ZKNOX_NTTFW_vectorized(kpub));
        uint256[] memory cs2 = _ZKNOX_NTT_Compact(s2);
        bool ok = falcon.verify(m, salt, cs2, ntth);
        uint256 used = g0 - gasleft();
        require(ok, "verify failed");
        return used;
    }

    /// No prior call in this frame.
    function test_D1_noWarmup() public view {
        (bytes memory pk, bytes memory sm, uint256 mlen) = _vec0();
        uint256 used = _measureFullWireFormat(pk, sm, mlen);
        console.log("D1 full wire format, NO warm-up in frame :", used);
    }

    /// One identical call already executed in this frame.
    function test_D2_withWarmup() public view {
        (bytes memory pk, bytes memory sm, uint256 mlen) = _vec0();
        uint256 first = _measureFullWireFormat(pk, sm, mlen);
        uint256 second = _measureFullWireFormat(pk, sm, mlen);
        console.log("D2 first  call in frame                  :", first);
        console.log("D2 second call in frame (same boundary)  :", second);
        console.log("D2 inflation of 2nd vs 1st               :", second - first);
    }

    /// Three in a row, to show the trend is monotone and not a one-off.
    function test_D3_threeInARow() public view {
        (bytes memory pk, bytes memory sm, uint256 mlen) = _vec0();
        uint256 a = _measureFullWireFormat(pk, sm, mlen);
        uint256 b = _measureFullWireFormat(pk, sm, mlen);
        uint256 c = _measureFullWireFormat(pk, sm, mlen);
        console.log("D3 call #1:", a);
        console.log("D3 call #2:", b);
        console.log("D3 call #3:", c);
    }
}
