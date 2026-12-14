// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

// Two instrument checks:
//   (1) does vm.cool actually produce a cold-account charge in this Foundry build?
//   (2) how much does the measured cost vary across KAT vectors at a FIXED boundary?

import {Test, console} from "forge-std/Test.sol";
import "../src/ZKNOX_falcon_encodings.sol";
import "../src/ZKNOX_falcon.sol";
import "../src/ZKNOX_NTT_falcon.sol";
import {FalconKATFileTest} from "./falcon_KAT_file.t.sol";

contract Callee {
    uint256 public x = 7;
    function ping() external view returns (uint256) { return x; }
}

contract Probe2 is FalconKATFileTest {
    Callee c = new Callee();

    /// Calibrate vm.cool against a trivial callee, where the expected delta is known:
    /// cold account access 2600 vs warm 100 => +2500.
    function test_C1_coolCalibration() public {
        c.ping();                       // warm it
        uint256 g0 = gasleft();
        c.ping();
        uint256 warmCost = g0 - gasleft();

        c.ping();
        vm.cool(address(c));
        uint256 g1 = gasleft();
        c.ping();
        uint256 coolCost = g1 - gasleft();

        console.log("trivial callee warm STATICCALL cost:", warmCost);
        console.log("trivial callee after vm.cool      :", coolCost);
        console.log("delta (expected +2500 if cold)    :", int256(coolCost) - int256(warmCost) >= 0 ? "positive" : "NEGATIVE");
        console.log("  warm:", warmCost, " cooled:", coolCost);
    }

    /// Same boundary (full wire format, key expansion + decompression inside),
    /// 10 different NIST KAT vectors. Shows signature-dependent variance.
    function test_C2_perVectorSpread() public {
        string memory katFile = vm.readFile("test/falcon512-KAT.rsp");
        string[] memory vectors = splitByDoubleNewline(katFile);

        uint256 seen;
        uint256 minG = type(uint256).max;
        uint256 maxG;
        uint256 sum;
        for (uint256 i = 0; i < vectors.length && seen < 10; i++) {
            if (bytes(vectors[i]).length == 0) continue;
            KATVector memory k = parseKATVector(vectors[i]);
            if (k.msg.length == 0 || k.pk.length == 0 || k.sm.length == 0) continue;

            // warm-up on an independent copy (NTT helpers mutate in place)
            {
                (uint256[] memory a, uint256[] memory b, bytes memory s, bytes memory m) =
                    decompress_KAT(k.pk, k.sm, k.mlen);
                falcon.verify(m, s, _ZKNOX_NTT_Compact(b), _ZKNOX_NTT_Compact(_ZKNOX_NTTFW_vectorized(a)));
            }

            uint256 g0 = gasleft();
            (uint256[] memory kpub, uint256[] memory s2, bytes memory salt, bytes memory msg_) =
                decompress_KAT(k.pk, k.sm, k.mlen);
            uint256[] memory ntth = _ZKNOX_NTT_Compact(_ZKNOX_NTTFW_vectorized(kpub));
            uint256[] memory cs2 = _ZKNOX_NTT_Compact(s2);
            bool ok = falcon.verify(msg_, salt, cs2, ntth);
            uint256 used = g0 - gasleft();
            assertTrue(ok);

            console.log("  vector", k.count, "mlen", k.mlen);
            console.log("     sm_bytes", k.sm.length, "exec_gas", used);

            if (used < minG) minG = used;
            if (used > maxG) maxG = used;
            sum += used;
            seen++;
        }
        console.log("=== fixed boundary, 10 NIST KAT vectors ===");
        console.log("  n:", seen);
        console.log("  min exec_gas:", minG);
        console.log("  max exec_gas:", maxG);
        console.log("  mean exec_gas:", sum / seen);
        console.log("  spread max-min:", maxG - minG);
    }
}
