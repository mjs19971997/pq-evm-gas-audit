// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

// Resolves the memory high-water question definitively.
//
// Two bracket styles, two ways of raising memory, six baselines:
//
//   METHOD A  bracket contains ONLY a raw staticcall. Calldata is built BEFORE
//             the bracket; return data goes to scratch space (0x00..0x20), which
//             is below any existing high-water mark. ZERO allocation inside.
//             (This is the sibling harness's method.)
//   METHOD B  bracket contains the in-frame pipeline: decompress_KAT + two NTT
//             transforms + the call. Allocates ~thousands of words inside.
//
//   RAISE-FMP  real Solidity allocation, so the FREE MEMORY POINTER moves up and
//              later allocations must extend the high-water mark further.
//   BALLOON    assembly mstore at a high offset: raises the HIGH-WATER MARK but
//              leaves the free memory pointer low, so later Solidity allocations
//              land in memory that has ALREADY been paid for.
//
// These two are not the same condition, which is the crux of the disagreement.

import {Test, console} from "forge-std/Test.sol";
import "../src/ZKNOX_falcon_encodings.sol";
import "../src/ZKNOX_falcon.sol";
import "../src/ZKNOX_NTT_falcon.sol";

contract Probe6 is Test {
    ZKNOX_falcon falcon = new ZKNOX_falcon();

    function _fmp() internal pure returns (uint256 p) { assembly { p := mload(0x40) } }

    /// Raise the FREE MEMORY POINTER by genuine Solidity allocation.
    function _raiseFmp(uint256 targetBytes) internal pure {
        while (_fmp() < targetBytes) {
            uint256 need = targetBytes - _fmp();
            if (need > 65536) need = 65536;
            bytes memory filler = new bytes(need);
            assembly { pop(filler) }
        }
    }

    /// Raise the HIGH-WATER MARK only, leaving the free memory pointer untouched.
    function _balloon(uint256 words) internal pure {
        assembly { mstore(mul(words, 32), 1) }
    }

    function _vec() internal pure returns (bytes memory pk_, bytes memory sm_) {
        // forgefmt: disable-next-line
        pk_=hex"096BA86CB658A8F445C9A5E4C28374BEC879C8655F68526923240918074D0147C03162E4A49200648C652803C6FD7509AE9AA799D6310D0BD42724E0635920186207000767CA5A8546B1755308C304B84FC93B069E265985B398D6B834698287FF829AA820F17A7F4226AB21F601EBD7175226BAB256D8888F009032566D6383D68457EA155A94301870D589C678ED304259E9D37B193BC2A7CCBCBEC51D69158C44073AEC9792630253318BC954DBF50D15028290DC2D309C7B7B02A6823744D463DA17749595CB77E6D16D20D1B4C3AAD89D320EBE5A672BB96D6CD5C1EFEC8B811200CBB062E473352540EDDEF8AF9499F8CDD1DC7C6873F0C7A6BCB7097560271F946849B7F373640BB69CA9B518AA380A6EB0A7275EE84E9C221AED88F5BFBAF43A3EDE8E6AA42558104FAF800E018441930376C6F6E751569971F47ADBCA5CA00C801988F317A18722A29298925EA154DBC9024E120524A2D41DC0F18FD8D909F6C50977404E201767078BA9A1F9E40A8B2BA9C01B7DA3A0B73A4C2A6B4F518BBEE3455D0AF2204DDC031C805C72CCB647940B1E6794D859AAEBCEA0DEB581D61B9248BD9697B5CB974A8176E8F910469CAE0AB4ED92D2AEE9F7EB50296DAF8057476305C1189D1D9840A0944F0447FB81E511420E67891B98FA6C257034D5A063437D379177CE8D3FA6EAF12E2DBB7EB8E498481612B1929617DA5FB45E4CDF893927D8BA842AA861D9C50471C6D0C6DF7E2BB26465A0EB6A3A709DE792AAFAAF922AA95DD5920B72B4B8856C6E632860B10F5CC08450003671AF388961872B466400ADB815BA81EA794945D19A100622A6CA0D41C4EA620C21DC125119E372418F04402D9FA7180F7BC89AFA54F8082244A42F46E5B5ABCE87B50A7D6FEBE8D7BBBAC92657CBDA1DB7C25572A4C1D0BAEA30447A865A2B1036B880037E2F4D26D453E9E913259779E9169B28A62EB809A5C744E04E260E1F2BBDA874F1AC674839DDB47B3148C5946DE0180148B7973D63C58193B17CD05D16E80CD7928C2A338363A23A81C0608C87505589B9DA1C617E7B70786B6754FBB30A5816810B9E126CFCC5AA49326E9D842973874B6359B5DB75610BA68A98C7B5E83F125A82522E13B83FB8F864E2A97B73B5D544A7415B6504A13939EAB1595D64FAF41FAB25A864A574DE524405E878339877886D2FC07FA0311508252413EDFA1158466667AFF78386DAF7CB4C9B850992F96E20525330599AB601D454688E294C8C3E";
        // forgefmt: disable-next-line
        sm_=hex"026833B3C07507E4201748494D832B6EE2A6C93BFF9B0EE343B550D1F85A3D0DE0D704C6D17842951309D81C4D8D734FCBFBEADE3D3F8A039FAA2A2C9957E835AD55B22E75BF57BB556AC8290765843D1E460D17A527D2BCA405BD55BBC7DA09A8C620BE0AF4A767D9DB96B80F55E466676751EAABA7B93B86D71132DAA0EB376782B9EEE37519CE10FDD33FE9F29312C31D8736206D165CF4C528AA3DDC017845E1F0DD5B0A44FF961C42D874A95533E5B438982F524CA954D87533BFBE42C63FF2ABC77A34C79DB55A99171BBCB72C842A6530AF2F753F0C34AC632F9F1E7949F0BF6C67665B27722A8857D626B6FF1A136D923A39F4069B7477FF946E5247A6627791D49B59EDC9E2525A860E6E9828D18F64A9F17222E8166A02453859BBDA0B8186D8C9928BB571E4146401D7430E225904673AD21CCAC54C146C248A1DD69AB6491E901D6D71B152155BE97DE057F3916A3F1B4273308C29B2F4D9697167B90681B1583ED930A71E990467DEA368134BECEEBD597F9BEC922E816F1B0570D728F4AE0464C1F797657F87A4E52DCDCAEB9272662EA66D7C6CD8781B31AF555AD93F5F65E75816CB8DC306BB67E592B5261BACA7C509629EA2AF8ABB80CBA89EE535B76DFD9CCBBE3BF48F2BC8AA34B26E1103291053F5CB8DE3A45AFA5A76DF8B2122ED2C82FBCF2259290D41A14F86B12F35F5D49762B34CFF13EE7E42EDEC70201D7F37C33316288FA3078E36E58108865C3CFE263D563692043DECC62F3426F86061285B7B1B336F56FF41BB65E9CD6D9B92FD90F864AA1C923CB8C755F5CDE1770D862595427149D7721AAAB5D194AEA9ACDECA15BE43CBA6A62B5A33909E9FC4DA1C5814FBD7CD6A2FA572E318B42C6C319140B86E66392580A11A2B431F44C1F9270E4F7B2490F3B325A9977A71A575915636635B9969DBD6D220B24C3D99CEBBBD834B88222BD08C3ABE124E80";
    }

    /// METHOD A: bracket encloses only the staticcall. Nothing is allocated inside.
    function _measureCallOnly(bytes memory cd) internal view returns (uint256 used, bool ok) {
        address a = address(falcon);
        uint256 g = gasleft();
        assembly {
            let s := staticcall(gas(), a, add(cd, 32), mload(cd), 0, 32)
            ok := and(s, mload(0))
        }
        used = g - gasleft();
    }

    /// METHOD B: bracket encloses the in-frame pipeline and the call.
    function _measureFull(bytes memory pk_, bytes memory sm_) internal view returns (uint256 used) {
        uint256 g = gasleft();
        (uint256[] memory kpub, uint256[] memory s2, bytes memory salt, bytes memory m) =
            decompress_KAT(pk_, sm_, 33);
        uint256[] memory ntth = _ZKNOX_NTT_Compact(_ZKNOX_NTTFW_vectorized(kpub));
        uint256[] memory cs2 = _ZKNOX_NTT_Compact(s2);
        bool ok = falcon.verify(m, salt, cs2, ntth);
        used = g - gasleft();
        require(ok, "verify failed");
    }

    function _buildCalldata(bytes memory pk_, bytes memory sm_) internal pure returns (bytes memory) {
        (uint256[] memory kpub, uint256[] memory s2, bytes memory salt, bytes memory m) =
            decompress_KAT(pk_, sm_, 33);
        uint256[] memory ntth = _ZKNOX_NTT_Compact(_ZKNOX_NTTFW_vectorized(kpub));
        uint256[] memory cs2 = _ZKNOX_NTT_Compact(s2);
        return abi.encodeWithSignature("verify(bytes,bytes,uint256[],uint256[])", m, salt, cs2, ntth);
    }

    // ---------------- Q2: is falcon.verify a real cross-contract CALL? ----------------

    /// If it is a cross-contract staticcall, driving it by raw assembly to
    /// address(falcon) must give essentially the same gas as the high-level call,
    /// and the callee must be a distinct account with its own code.
    function test_G0_isCrossContractCall() public view {
        (bytes memory pk_, bytes memory sm_) = _vec();
        bytes memory cd = _buildCalldata(pk_, sm_);
        (uint256 rawFirst,) = _measureCallOnly(cd);
        (uint256 rawWarm, bool ok) = _measureCallOnly(cd);
        assertTrue(ok, "raw staticcall rejected a valid signature");
        console.log("G0 callee address          :", address(falcon));
        console.log("G0 this (caller) address   :", address(this));
        console.log("G0 callee extcodesize      :", address(falcon).code.length);
        console.log("G0 raw staticcall, 1st     :", rawFirst);
        console.log("G0 raw staticcall, warm    :", rawWarm);
        console.log("G0 cold-warm delta         :", rawFirst - rawWarm);
    }

    // ---------------- Q3: the sweep ----------------

    function _sweepPoint(uint256 targetBytes, bool useBalloon) internal {
        (bytes memory pk_, bytes memory sm_) = _vec();
        bytes memory cd = _buildCalldata(pk_, sm_);
        _measureCallOnly(cd);                 // warm the account

        if (useBalloon) { _balloon(targetBytes / 32); } else { _raiseFmp(targetBytes); }

        (uint256 aGas, bool ok) = _measureCallOnly(cd);
        require(ok, "call-only failed");
        uint256 bGas = _measureFull(pk_, sm_);

        console.log("  target_bytes:", targetBytes, useBalloon ? "| BALLOON (fmp low)" : "| RAISE-FMP");
        console.log("    free memory pointer:", _fmp());
        console.log("    A call-only gas:", aGas);
        console.log("    B in-frame  gas:", bGas);
    }

    function test_G1_sweep_raiseFmp_40KB()   public { _sweepPoint(40000,   false); }
    function test_G2_sweep_raiseFmp_256KB()  public { _sweepPoint(256000,  false); }
    function test_G3_sweep_raiseFmp_512KB()  public { _sweepPoint(512000,  false); }
    function test_G4_sweep_raiseFmp_1280KB() public { _sweepPoint(1280000, false); }
    function test_G5_sweep_raiseFmp_2500KB() public { _sweepPoint(2500000, false); }
    function test_G6_sweep_raiseFmp_3760KB() public { _sweepPoint(3760000, false); }

    /// The sibling's exact condition: high-water 40,000 words, free memory pointer low.
    function test_G7_sweep_balloon_1280KB()  public { _sweepPoint(1280000, true); }
    function test_G8_sweep_balloon_3760KB()  public { _sweepPoint(3760000, true); }
}
