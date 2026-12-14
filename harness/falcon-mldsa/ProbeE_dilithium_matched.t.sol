// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

// Matched-input compliant-vs-adapted comparison WITHIN one codebase.
//
// ZKNOX_dilithium and ZKNOX_ethdilithium import the SAME arithmetic
// (nttFw from ZKNOX_NTT_dilithium.sol, dilithiumCore1/dilithiumCore2 from
// ZKNOX_dilithium_core.sol) and differ only in the XOF:
//   NIST : sampleInBallNist + CtxShake/shakeUpdate/shakeDigest
//   ETH  : sampleInBallKeccakPrng + KeccakPrng/initPrng/refill
// Both verifiers are measured here on the SAME 32-byte message and the SAME
// seed, re-signed per mode, under the Addendum D immune bracket.

import {Test, console} from "forge-std/Test.sol";
import {TAU, q} from "../src/ZKNOX_dilithium_utils.sol";
import {sampleInBallKeccakPrng, sampleInBallNist} from "../src/ZKNOX_SampleInBall.sol";
import {DeployPKContract as DeployPKContractETH} from "../script/Deploy_MLDSAETH_PK.s.sol";
import {DeployPKContract} from "../script/Deploy_MLDSA_PK.s.sol";
import {Constants} from "./seed.sol";
import {ZKNOX_dilithium} from "../src/ZKNOX_dilithium.sol";
import {ZKNOX_ethdilithium} from "../src/ZKNOX_ethdilithium.sol";
import {PythonSigner} from "../src/ZKNOX_PythonSigner.sol";
import {CtxShake, shakeUpdate, shakeDigest} from "../src/ZKNOX_shake.sol";
import {KeccakPrng, initPrng, refill} from "../src/ZKNOX_keccak_prng.sol";

contract ProbeEMatched is Test {
    ZKNOX_dilithium dilithium = new ZKNOX_dilithium();
    ZKNOX_ethdilithium ethdilithium = new ZKNOX_ethdilithium();
    PythonSigner pythonSigner = new PythonSigner();

    // the SINGLE message used for both parameterisations: 32 bytes
    string constant DATA_STR = "0x1111222233334444111122223333444411112222333344441111222233334444";
    bytes constant DATA = hex"1111222233334444111122223333444411112222333344441111222233334444";

    function _immune(address a, bytes memory cd) internal view returns (uint256 used) {
        bool ok;
        assembly { pop(staticcall(gas(), a, add(cd, 32), mload(cd), 0, 32)) }   // warm
        uint256 g = gasleft();
        assembly {
            let s := staticcall(gas(), a, add(cd, 32), mload(cd), 0, 32)
            ok := and(s, mload(0))
        }
        used = g - gasleft();
        require(ok, "verifier rejected a freshly signed valid signature");
    }

    function _sig(string memory mode) internal returns (bytes memory) {
        (bytes memory cTilde, bytes memory z, bytes memory h) =
            pythonSigner.sign("pythonref", DATA_STR, mode, Constants.SEED_POSTQUANTUM_STR);
        bytes memory s = abi.encodePacked(cTilde, z, h);
        require(s.length == 2420, "sig length");
        return s;
    }

    /// NIST-compliant: SHAKE throughout. Matched 32-byte message.
    function test_K1_matched_NIST() public {
        address pkAddr = new DeployPKContract().run();
        bytes memory sig = _sig("NIST");
        bytes memory cd = abi.encodeWithSignature(
            "verify(bytes,bytes,bytes,bytes)", abi.encodePacked(pkAddr), DATA, sig, bytes(""));
        console.log("K1 NIST-compliant, msg 32 B, immune bracket:", _immune(address(dilithium), cd));
        console.log("   signature bytes:", sig.length);
    }

    /// EVM-adapted: keccak PRNG throughout. SAME message, SAME seed.
    function test_K2_matched_ETH() public {
        address pkAddr = new DeployPKContractETH().run();
        bytes memory sig = _sig("ETH");
        bytes memory cd = abi.encodeWithSignature(
            "verify(bytes,bytes,bytes,bytes)", abi.encodePacked(pkAddr), DATA, sig, bytes(""));
        console.log("K2 EVM-adapted,  msg 32 B, immune bracket:", _immune(address(ethdilithium), cd));
        console.log("   signature bytes:", sig.length);
    }

    // ---------------- decomposition: the three hash sites ----------------
    // Site 1  mu          = H(tr || mPrime)            -> 64 bytes
    // Site 2  finalHash   = H(mu || wPrimeBytes)       -> 32 bytes
    // Site 3  sampleInBall(cTilde)
    // Everything else (nttFw, dilithiumCore1/2) is the SAME code in both.

    function test_K3_hashSiteDecomposition() public view {
        bytes memory tr = new bytes(64);
        bytes memory mPrime = new bytes(32 + 2);
        bytes memory wPrimeBytes = new bytes(4 * 192);   // k=4 packed w1
        bytes memory cTilde = hex"cc501e9f471a004d2d3f60894d12aad3114e8abf62e413a800b7e7987ec5100b";
        uint256 g;

        // --- site 1: mu
        g = gasleft();
        {
            CtxShake memory c;
            c = shakeUpdate(c, tr);
            c = shakeUpdate(c, mPrime);
            bytes memory mu = shakeDigest(c, 64);
            assembly { pop(mu) }
        }
        uint256 muNist = g - gasleft();

        g = gasleft();
        {
            KeccakPrng memory p = initPrng(abi.encodePacked(tr, mPrime));
            refill(p);
            assembly { pop(p) }
        }
        uint256 muEth = g - gasleft();

        // --- site 2: final hash
        bytes memory mu64 = new bytes(64);
        g = gasleft();
        {
            CtxShake memory c2;
            c2 = shakeUpdate(c2, mu64);
            c2 = shakeUpdate(c2, wPrimeBytes);
            bytes32 fh = bytes32(shakeDigest(c2, 32));
            assembly { pop(fh) }
        }
        uint256 fhNist = g - gasleft();

        g = gasleft();
        {
            KeccakPrng memory p2 = initPrng(abi.encodePacked(mu64, wPrimeBytes));
            refill(p2);
            assembly { pop(p2) }
        }
        uint256 fhEth = g - gasleft();

        // --- site 3: sampleInBall
        g = gasleft();
        uint256[] memory cn = sampleInBallNist(cTilde, TAU, q);
        uint256 sibNist = g - gasleft();
        g = gasleft();
        uint256[] memory ce = sampleInBallKeccakPrng(cTilde, TAU, q);
        uint256 sibEth = g - gasleft();
        assembly { pop(cn) pop(ce) }

        console.log("K3 site 1 mu        NIST/ETH:", muNist, muEth);
        console.log("K3 site 2 finalHash NIST/ETH:", fhNist, fhEth);
        console.log("K3 site 3 sampleInB NIST/ETH:", sibNist, sibEth);
        console.log("K3 hash-term total  NIST    :", muNist + fhNist + sibNist);
        console.log("K3 hash-term total  ETH     :", muEth + fhEth + sibEth);
        console.log("K3 hash-term difference     :", (muNist + fhNist + sibNist) - (muEth + fhEth + sibEth));
    }

    // K3 measures all six sites in ONE frame, so later sites pay inflated
    // memory-expansion gas (Addendum D). K4 repeats each site in its OWN test
    // function, at a low free-memory pointer, which is the clean figure.

    function _tr() internal pure returns (bytes memory) { return new bytes(64); }
    function _mPrime() internal pure returns (bytes memory) { return new bytes(34); }
    function _w1() internal pure returns (bytes memory) { return new bytes(768); }
    bytes constant CT = hex"cc501e9f471a004d2d3f60894d12aad3114e8abf62e413a800b7e7987ec5100b";

    function test_K4a_mu_NIST() public view {
        bytes memory tr = _tr(); bytes memory m = _mPrime();
        uint256 g = gasleft();
        CtxShake memory c; c = shakeUpdate(c, tr); c = shakeUpdate(c, m);
        bytes memory mu = shakeDigest(c, 64);
        uint256 u = g - gasleft(); assembly { pop(mu) }
        console.log("K4a site1 mu        NIST:", u);
    }

    function test_K4b_mu_ETH() public view {
        bytes memory tr = _tr(); bytes memory m = _mPrime();
        uint256 g = gasleft();
        KeccakPrng memory p = initPrng(abi.encodePacked(tr, m)); refill(p);
        uint256 u = g - gasleft(); assembly { pop(p) }
        console.log("K4b site1 mu        ETH :", u);
    }

    function test_K4c_final_NIST() public view {
        bytes memory mu = new bytes(64); bytes memory w = _w1();
        uint256 g = gasleft();
        CtxShake memory c; c = shakeUpdate(c, mu); c = shakeUpdate(c, w);
        bytes32 fh = bytes32(shakeDigest(c, 32));
        uint256 u = g - gasleft(); assembly { pop(fh) }
        console.log("K4c site2 finalHash NIST:", u);
    }

    function test_K4d_final_ETH() public view {
        bytes memory mu = new bytes(64); bytes memory w = _w1();
        uint256 g = gasleft();
        KeccakPrng memory p = initPrng(abi.encodePacked(mu, w)); refill(p);
        uint256 u = g - gasleft(); assembly { pop(p) }
        console.log("K4d site2 finalHash ETH :", u);
    }

    function test_K4e_sib_NIST() public view {
        uint256 g = gasleft();
        uint256[] memory c = sampleInBallNist(CT, TAU, q);
        uint256 u = g - gasleft(); assembly { pop(c) }
        console.log("K4e site3 sampleInB NIST:", u);
    }

    function test_K4f_sib_ETH() public view {
        uint256 g = gasleft();
        uint256[] memory c = sampleInBallKeccakPrng(CT, TAU, q);
        uint256 u = g - gasleft(); assembly { pop(c) }
        console.log("K4f site3 sampleInB ETH :", u);
    }
}
