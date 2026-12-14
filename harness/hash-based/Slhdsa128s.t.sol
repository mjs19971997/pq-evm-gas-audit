// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {SLHDSASha2_128sOptimized} from "../src/slhdsa128s/SLHDSASha2_128sOptimized.sol";
import {SLHDSASha2_128sReference} from "../src/slhdsa128s/SLHDSASha2_128sReference.sol";
import {Acvp128s} from "./Acvp128s.sol";

/// Full FIPS 205 SLH-DSA-SHA2-128s (7,856-byte signature) under the SAME call-only bracket used
/// for every other row in this study, with inline-literal vectors (no file read anywhere).
contract Slhdsa128sTest {
    event log_named_uint(string key, uint256 val);

    SLHDSASha2_128sOptimized opt = new SLHDSASha2_128sOptimized();
    SLHDSASha2_128sReference ref = new SLHDSASha2_128sReference();

    function fmp() internal pure returns (uint256 p) { assembly { p := mload(0x40) } }

    function run(address a, bytes memory cd) internal view returns (bool ok, uint256 used) {
        uint256 g = gasleft();
        assembly {
            let success := staticcall(gas(), a, add(cd, 32), mload(cd), 0, 32)
            ok := and(success, mload(0))
        }
        used = g - gasleft();
    }

    function report(string memory label, address a, bytes memory cd, uint256 sigLen) internal {
        uint256 ptr = fmp();
        (bool ok,) = run(a, cd);                 // warms the account
        require(ok, string.concat(label, ": a valid ACVP signature was rejected"));
        uint256 used;
        (ok, used) = run(a, cd);
        require(ok);
        uint256 zeros;
        for (uint256 i = 0; i < cd.length; i++) if (cd[i] == 0) zeros++;
        emit log_named_uint(string.concat(label, ": signature bytes"), sigLen);
        emit log_named_uint(string.concat(label, ": calldata bytes"), cd.length);
        emit log_named_uint(string.concat(label, ": calldata zero bytes"), zeros);
        emit log_named_uint(string.concat(label, ": free-memory pointer at bracket start"), ptr);
        emit log_named_uint(string.concat(label, ": execution gas (call, warm)"), used);
    }

    // ---- verifyDigest32: 32-byte message, directly comparable to the other rows -----------

    function test_128s_optimized_digest32() public {
        report("SLH-DSA-SHA2-128s optimized verifyDigest32", address(opt),
            abi.encodeCall(opt.verifyDigest32, (Acvp128s.D32_PK, Acvp128s.D32_DIGEST, Acvp128s.d32Ctx(), Acvp128s.d32Sig())),
            Acvp128s.d32Sig().length);
    }

    function test_128s_reference_digest32() public {
        report("SLH-DSA-SHA2-128s reference verifyDigest32", address(ref),
            abi.encodeCall(ref.verifyDigest32, (Acvp128s.D32_PK, Acvp128s.D32_DIGEST, Acvp128s.d32Ctx(), Acvp128s.d32Sig())),
            Acvp128s.d32Sig().length);
    }

    // ---- ACVP external/pure, the standard-conformant entry point --------------------------

    function test_128s_optimized_acvp_external_tc258() public {
        report("SLH-DSA-SHA2-128s optimized verify ACVP tcId 258 (msg 762B, ctx 216B)", address(opt),
            abi.encodeCall(opt.verify, (Acvp128s.E0_PK, Acvp128s.e0Msg(), Acvp128s.e0Ctx(), Acvp128s.e0Sig())),
            Acvp128s.e0Sig().length);
    }

    function test_128s_optimized_acvp_external_tc263() public {
        report("SLH-DSA-SHA2-128s optimized verify ACVP tcId 263 (msg 7472B, ctx 208B)", address(opt),
            abi.encodeCall(opt.verify, (Acvp128s.E1_PK, Acvp128s.e1Msg(), Acvp128s.e1Ctx(), Acvp128s.e1Sig())),
            Acvp128s.e1Sig().length);
    }

    function test_128s_reference_acvp_external_tc258() public {
        report("SLH-DSA-SHA2-128s reference verify ACVP tcId 258 (msg 762B, ctx 216B)", address(ref),
            abi.encodeCall(ref.verify, (Acvp128s.E0_PK, Acvp128s.e0Msg(), Acvp128s.e0Ctx(), Acvp128s.e0Sig())),
            Acvp128s.e0Sig().length);
    }

    // ---- ACVP internal ---------------------------------------------------------------------

    function test_128s_optimized_acvp_internal_tc427() public {
        report("SLH-DSA-SHA2-128s optimized verifyInternal ACVP tcId 427 (msg 253B)", address(opt),
            abi.encodeCall(opt.verifyInternal, (Acvp128s.I0_PK, Acvp128s.i0Msg(), Acvp128s.i0Sig())),
            Acvp128s.i0Sig().length);
    }

    function test_128s_optimized_acvp_internal_tc428() public {
        report("SLH-DSA-SHA2-128s optimized verifyInternal ACVP tcId 428 (msg 1576B)", address(opt),
            abi.encodeCall(opt.verifyInternal, (Acvp128s.I1_PK, Acvp128s.i1Msg(), Acvp128s.i1Sig())),
            Acvp128s.i1Sig().length);
    }

    /// Rejection semantics: this verifier's interface mandates "return false, never revert".
    /// Confirm on the same mutations the 128-24 verifier is subjected to.
    function test_128s_rejection_semantics() public {
        uint256 returnedFalse; uint256 reverted; uint256 accepted;
        bytes memory sig = Acvp128s.d32Sig();
        for (uint256 off = 0; off < 7856; off += 491) {
            bytes memory s2 = Acvp128s.d32Sig();
            s2[off] ^= 0x01;
            (bool ok, bytes memory r) = address(opt).staticcall(abi.encodeWithSelector(
                opt.verifyDigest32.selector, Acvp128s.D32_PK, Acvp128s.D32_DIGEST, Acvp128s.d32Ctx(), s2));
            if (!ok) reverted++;
            else if (abi.decode(r, (bool))) accepted++;
            else returnedFalse++;
        }
        // wrong length
        (bool ok2, bytes memory r2) = address(opt).staticcall(abi.encodeWithSelector(
            opt.verifyDigest32.selector, Acvp128s.D32_PK, Acvp128s.D32_DIGEST, Acvp128s.d32Ctx(), bytes.concat(sig, hex"00")));
        if (!ok2) reverted++; else if (abi.decode(r2, (bool))) accepted++; else returnedFalse++;
        // wrong key
        (bool ok3, bytes memory r3) = address(opt).staticcall(abi.encodeWithSelector(
            opt.verifyDigest32.selector, bytes32(uint256(Acvp128s.D32_PK) ^ 1), Acvp128s.D32_DIGEST, Acvp128s.d32Ctx(), sig));
        if (!ok3) reverted++; else if (abi.decode(r3, (bool))) accepted++; else returnedFalse++;
        emit log_named_uint("128s optimized: accepted (must be 0)", accepted);
        emit log_named_uint("128s optimized: rejected by returning false", returnedFalse);
        emit log_named_uint("128s optimized: rejected by reverting", reverted);
        require(accepted == 0, "128s accepted an invalid signature");
    }

    // ---- Bracket-scope experiment ---------------------------------------------------------
    // Upstream's own test reports 659,254 for `optimized verifyDigest32` and 4,700,085 for
    // `reference`. Its bracket is a HIGH-LEVEL Solidity call, so caller-side ABI encoding of the
    // 7,856-byte signature happens INSIDE the bracket; and it reads its vectors from a ~1.0 MB
    // JSON file first, so the free-memory pointer is already high when that encoding allocates.
    // Separate the two causes.

    function _inFrame(string memory label, bool optimized) internal {
        uint256 ptr = fmp();
        bool ok;
        if (optimized) ok = opt.verifyDigest32(Acvp128s.D32_PK, Acvp128s.D32_DIGEST, Acvp128s.d32Ctx(), Acvp128s.d32Sig());
        else           ok = ref.verifyDigest32(Acvp128s.D32_PK, Acvp128s.D32_DIGEST, Acvp128s.d32Ctx(), Acvp128s.d32Sig());
        require(ok, "warm-up rejected");
        ptr = fmp();
        uint256 g = gasleft();
        if (optimized) ok = opt.verifyDigest32(Acvp128s.D32_PK, Acvp128s.D32_DIGEST, Acvp128s.d32Ctx(), Acvp128s.d32Sig());
        else           ok = ref.verifyDigest32(Acvp128s.D32_PK, Acvp128s.D32_DIGEST, Acvp128s.d32Ctx(), Acvp128s.d32Sig());
        uint256 used = g - gasleft();
        require(ok);
        emit log_named_uint(string.concat(label, ": free-memory pointer at bracket start"), ptr);
        emit log_named_uint(string.concat(label, ": execution gas (in-frame bracket)"), used);
    }

    function _pad(uint256 n) internal pure returns (bytes memory b) { b = new bytes(n); b[0] = 0x01; b[n-1] = 0x01; }

    function test_bracket_optimized_inframe_lowFmp()  public { _inFrame("128s optimized digest32, in-frame bracket, low fmp", true); }
    function test_bracket_reference_inframe_lowFmp()  public { _inFrame("128s reference digest32, in-frame bracket, low fmp", false); }

    function test_bracket_optimized_inframe_highFmp() public {
        bytes memory pad = _pad(1_000_000); require(pad.length == 1_000_000);
        _inFrame("128s optimized digest32, in-frame bracket, fmp ~1 MB", true);
    }
    function test_bracket_reference_inframe_highFmp() public {
        bytes memory pad = _pad(1_000_000); require(pad.length == 1_000_000);
        _inFrame("128s reference digest32, in-frame bracket, fmp ~1 MB", false);
    }

    // Upstream holds `sig` and `ctx` in memory already (read from JSON before its bracket), so its
    // bracket pays only for ABI encoding. The _inFrame variant above re-materialises the hex
    // literals inside the bracket as well. Hoist that out and the brackets become equivalent.
    function _inFrameHoisted(string memory label, bool optimized) internal {
        bytes memory sig = Acvp128s.d32Sig();      // materialised OUTSIDE the bracket, as upstream
        bytes memory ctx = Acvp128s.d32Ctx();
        bytes32 pk = Acvp128s.D32_PK;
        bytes32 dig = Acvp128s.D32_DIGEST;
        bool ok = optimized ? opt.verifyDigest32(pk, dig, ctx, sig) : ref.verifyDigest32(pk, dig, ctx, sig);
        require(ok, "warm-up rejected");
        uint256 ptr = fmp();
        uint256 g = gasleft();
        ok = optimized ? opt.verifyDigest32(pk, dig, ctx, sig) : ref.verifyDigest32(pk, dig, ctx, sig);
        uint256 used = g - gasleft();
        require(ok);
        emit log_named_uint(string.concat(label, ": free-memory pointer at bracket start"), ptr);
        emit log_named_uint(string.concat(label, ": execution gas (in-frame, operands hoisted)"), used);
    }

    function test_bracket_optimized_inframe_hoisted() public { _inFrameHoisted("128s optimized digest32, in-frame, operands hoisted", true); }
    function test_bracket_reference_inframe_hoisted() public { _inFrameHoisted("128s reference digest32, in-frame, operands hoisted", false); }

    /// Sweep the caller's free-memory pointer across the range upstream's own 632,535-byte
    /// fixture read would plausibly reach, with operands hoisted (its bracket shape). If
    /// upstream's figure falls inside the swept range, the residual is explained by pointer
    /// elevation without fitting a single value to it.
    function _sweep(uint256 padBytes, bool optimized) internal {
        if (padBytes > 0) { bytes memory pad = new bytes(padBytes); pad[0] = 0x01; pad[padBytes-1] = 0x01; }
        bytes memory sig = Acvp128s.d32Sig();
        bytes memory ctx = Acvp128s.d32Ctx();
        bytes32 pk = Acvp128s.D32_PK;
        bytes32 dig = Acvp128s.D32_DIGEST;
        bool ok = optimized ? opt.verifyDigest32(pk, dig, ctx, sig) : ref.verifyDigest32(pk, dig, ctx, sig);
        require(ok);
        uint256 ptr = fmp();
        uint256 g = gasleft();
        ok = optimized ? opt.verifyDigest32(pk, dig, ctx, sig) : ref.verifyDigest32(pk, dig, ctx, sig);
        uint256 used = g - gasleft();
        require(ok);
        emit log_named_uint("sweep pad bytes", padBytes);
        emit log_named_uint("  free-memory pointer at bracket start", ptr);
        emit log_named_uint(optimized ? "  optimized gas" : "  reference gas", used);
    }

    function test_sweep_ref_000k() public { _sweep(0,       false); }
    function test_sweep_ref_050k() public { _sweep(50_000,  false); }
    function test_sweep_ref_100k() public { _sweep(100_000, false); }
    function test_sweep_ref_200k() public { _sweep(200_000, false); }
    function test_sweep_ref_400k() public { _sweep(400_000, false); }
    function test_sweep_ref_633k() public { _sweep(632_535, false); }
    function test_sweep_opt_000k() public { _sweep(0,       true); }
    function test_sweep_opt_050k() public { _sweep(50_000,  true); }
    function test_sweep_opt_100k() public { _sweep(100_000, true); }
    function test_sweep_opt_200k() public { _sweep(200_000, true); }
    function test_sweep_opt_400k() public { _sweep(400_000, true); }
    function test_sweep_opt_633k() public { _sweep(632_535, true); }
}
