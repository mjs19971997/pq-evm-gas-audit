// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

// Cross-check of the memory high-water rule on a SECOND scheme (ML-DSA-44).
// Inherits PROFILE_E2ETest purely to reuse its ffi-built fixture and setUp.
// ML-DSA's verify() takes the public key as a data-contract ADDRESS plus two
// byte strings, so the CALLER allocates very little to marshal the call --
// unlike Falcon, whose caller builds two 512-element uint256 arrays. The rule
// predicts a small effect here even for the high-level-call bracket.

import {console2} from "forge-std/Test.sol";
import {PROFILE_E2ETest} from "./PROFILE_E2E.t.sol";

contract Probe8MLDSA is PROFILE_E2ETest {
    function _fmp() internal pure returns (uint256 p) { assembly { p := mload(0x40) } }

    function _raiseFmp(uint256 targetBytes) internal pure {
        while (_fmp() < targetBytes) {
            uint256 need = targetBytes - _fmp();
            if (need > 65536) need = 65536;
            bytes memory filler = new bytes(need);
            assembly { pop(filler) }
        }
    }

    /// Method A: raw staticcall, calldata pre-built outside the bracket.
    function _mA(bytes memory cd) internal view returns (uint256 used) {
        address a = address(opt);
        bool ok;
        uint256 g = gasleft();
        assembly {
            let s := staticcall(gas(), a, add(cd, 32), mload(cd), 0, 32)
            ok := and(s, mload(0))
        }
        used = g - gasleft();
        require(ok, "A rejected");
    }

    /// Method B: high-level call; Solidity abi-encodes the args into new memory.
    function _mB(bytes memory s_) internal view returns (uint256 used) {
        uint256 g = gasleft();
        bool ok = opt.verify(optPk, FFI_MSG, s_);
        used = g - gasleft();
        require(ok, "B rejected");
    }

    function _runAt(uint256 target) internal {
        bytes memory s_ = sig;
        bytes memory cd = abi.encodeWithSignature(
            "verify(address,bytes,bytes)", optPk, FFI_MSG, s_);
        _mA(cd); // warm
        _raiseFmp(target);
        console2.log("  fmp at measure:", _fmp());
        console2.log("    A raw staticcall (no caller alloc):", _mA(cd));
        console2.log("    B high-level call (marshal+call)  :", _mB(s_));
    }

    function test_J1_mldsa_low()  public { console2.log("J1 ML-DSA-44 LOW baseline");  _runAt(40000); }
    function test_J2_mldsa_high() public { console2.log("J2 ML-DSA-44 HIGH baseline"); _runAt(3760000); }
}
