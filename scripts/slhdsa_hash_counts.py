"""Hash-invocation counts for one SLH-DSA verification, from FIPS 205.

Counts how many times a single `slh_verify` call invokes each hash primitive,
split by primitive (SHA-256 / SHA-512 / SHAKE256) and by component (WOTS+
chains, WOTS+ compression, FORS, XMSS trees, hypertree, message hash). No
verifier needs to exist: the counts follow from the parameter set alone.

Why the split by primitive matters. FIPS 205 instantiates SHA-2 differently by
security category (Sec. 11.2.1 for n=16, Sec. 11.2.2 for n=24 and n=32, p.43).
At categories 3 and 5 only H, T_l and H_msg become SHA-512 -- F, the Winternitz
chain function and by far the most-called primitive, stays SHA-256. "Levels 3
and 5 use SHA-512" is therefore true but misleading: the dominant work never
leaves SHA-256.

PROVENANCE OF EVERY CONSTANT
  Parameter sets      FIPS 205 Table 2, p.43 (n, h, d, h', a, lg w, k, m,
                      security category, pk bytes, sig bytes). All twelve
                      approved sets; the SHA2 and SHAKE rows of Table 2 share
                      parameters and differ only in instantiation.
  len1, len2, len     FIPS 205 Sec. 5, Eq. (5.1)-(5.2):
                      len1 = ceil(8n / lg w), len2 = floor(lg(len1(w-1))/lg w)+1.
  Signature size      FIPS 205 Sec. 11, |SIG| = (1 + k(1+a) + h + d*len) * n.
                      Checked against Table 2 for all twelve sets (see _self_test).
  Instantiations      Sec. 11.1 (SHAKE, all categories), Sec. 11.2.1 (SHA2,
                      category 1), Sec. 11.2.2 (SHA2, categories 3 and 5).
  Call sites          Alg. 5  chain               -- F per chain step
                      Alg. 8  wots_pkFromSig      -- line 10 chains, line 15 T_len
                      Alg. 11 xmss_pkFromSig      -- line 5 WOTS, lines 8-18 h' x H
                      Alg. 13 ht_verify           -- d layers of Alg. 11
                      Alg. 17 fors_pkFromSig      -- line 6 k x F, lines 8-18 k*a x H,
                                                     line 24 T_k
                      Alg. 20 slh_verify_internal -- H_msg, then Alg. 17 and Alg. 13
                      Alg. 24 slh_verify          -- external wrapper
  ADRS width          22 bytes compressed (ADRS_c) for SHA2, 32 bytes for SHAKE;
                      Sec. 11.2 and Sec. 4.3.
  MGF1 block count    H_msg under SHA2 is MGF1 over a hash of digest size 32
                      (category 1) or 64 (categories 3, 5), so it costs one
                      inner hash plus ceil(m / digest) mask blocks. Under SHAKE,
                      H_msg is a single SHAKE256 call (Sec. 11.1).

WHAT THIS DOES NOT COVER
  The number of Winternitz chain steps depends on the message digest, so only
  its worst case is exact. The expectation printed alongside assumes uniformly
  distributed base-w digits, which is not exactly true: the len2 checksum digits
  are not uniform, and the figure for any given signature lies between the two.
  Both are printed and labelled. Do not read the expectation as a bound.

  The expectation printed here is the raw uniform-digit one and is deliberately
  uncalibrated. An empirical count taken on real signatures at category 1 came
  out a few percent above it, so a calibrated figure will be slightly higher
  than this script's; the two are not in conflict and neither is a bound. Only
  the worst case is safe to quote as one.

  Counts are per logical hash invocation. An implementation that reuses a
  midstate across calls performs fewer compressions than this reports; one that
  re-hashes a common prefix performs more.

  These are counts, not costs. Hash counts fix a reliable lower bound on gas and
  do not predict a total: the per-call overhead around each hash is an
  implementation property and has been measured to differ by more than 3x
  between two implementations of the same scheme.

Usage
  python slhdsa_hash_counts.py                      # all FIPS 205 sets
  python slhdsa_hash_counts.py SLH-DSA-SHA2-192s    # one preset
  python slhdsa_hash_counts.py --params n=16,h=22,d=1,hp=22,a=24,k=6,lgw=2,m=21 \
                               --family sha2 --name SLH-DSA-SHA2-128-24

No dependencies beyond the standard library.
"""

import math
import sys

# FIPS 205 Table 2, p.43. Each row covers the SHA2 and the SHAKE set of that
# name; `cat` is the claimed security category, `pk` and `sig` are bytes.
PRESETS = {
    "128s": dict(n=16, h=63, d=7,  hp=9, a=12, k=14, lgw=4, m=30, cat=1, pk=32, sig=7_856),
    "128f": dict(n=16, h=66, d=22, hp=3, a=6,  k=33, lgw=4, m=34, cat=1, pk=32, sig=17_088),
    "192s": dict(n=24, h=63, d=7,  hp=9, a=14, k=17, lgw=4, m=39, cat=3, pk=48, sig=16_224),
    "192f": dict(n=24, h=66, d=22, hp=3, a=8,  k=33, lgw=4, m=42, cat=3, pk=48, sig=35_664),
    "256s": dict(n=32, h=64, d=8,  hp=8, a=14, k=22, lgw=4, m=47, cat=5, pk=64, sig=29_792),
    "256f": dict(n=32, h=68, d=17, hp=4, a=9,  k=35, lgw=4, m=49, cat=5, pk=64, sig=49_856),
}

PARAM_KEYS = ("n", "h", "d", "hp", "a", "k", "lgw", "m")


def wots_lengths(n, lgw):
    """FIPS 205 Sec. 5, Eq. (5.1)-(5.2). Returns (w, len1, len2, len)."""
    w = 1 << lgw
    len1 = math.ceil(8 * n / lgw)
    len2 = math.floor(math.log2(len1 * (w - 1)) / lgw) + 1
    return w, len1, len2, len1 + len2


def signature_bytes(p):
    """FIPS 205 Sec. 11: |SIG| = (1 + k(1+a) + h + d*len) * n."""
    length = wots_lengths(p["n"], p["lgw"])[3]
    return (1 + p["k"] * (1 + p["a"]) + p["h"] + p["d"] * length) * p["n"]


def instantiation(n, family):
    """Which primitive each function uses, and the byte length it hashes.

    SHAKE (Sec. 11.1): every function is SHAKE256; ADRS is the full 32 bytes.
    SHA2 category 1, n=16 (Sec. 11.2.1): every function is SHA-256; F, H and
      T_l pad PK.seed to 64 bytes and use the 22-byte compressed ADRS_c.
    SHA2 categories 3 and 5, n=24 or 32 (Sec. 11.2.2): F stays SHA-256 with the
      64-byte pad; H and T_l become SHA-512 with a 128-byte pad; H_msg becomes
      MGF1-SHA-512.
    """
    if family == "shake":
        return dict(
            F=("SHAKE256", 32 + 2 * n),
            H=("SHAKE256", 32 + 3 * n),
            T=lambda ell: ("SHAKE256", 32 + n + ell * n),
            Hmsg=("SHAKE256", None),
            hmsg_digest=None,          # single call, no MGF1
        )
    if n == 16:                        # Sec. 11.2.1
        return dict(
            F=("SHA-256", 86 + n),
            H=("SHA-256", 86 + 2 * n),
            T=lambda ell: ("SHA-256", 86 + ell * n),
            Hmsg=("SHA-256", None),
            hmsg_digest=32,
        )
    return dict(                       # Sec. 11.2.2
        F=("SHA-256", 86 + n),
        H=("SHA-512", 150 + 2 * n),
        T=lambda ell: ("SHA-512", 150 + ell * n),
        Hmsg=("SHA-512", None),
        hmsg_digest=64,
    )


def counts(p, family="sha2"):
    """Invocations of each primitive, by component, for one verification."""
    n, d, hp, a, k = p["n"], p["d"], p["hp"], p["a"], p["k"]
    w, len1, len2, length = wots_lengths(n, p["lgw"])
    inst = instantiation(n, family)

    # --- exact, message-independent --------------------------------------
    fors_leaves = k                      # Alg. 17 line 6:  k x F
    fors_tree_h = k * a                  # Alg. 17 lines 8-18: a per tree, k trees
    fors_root_t = 1                      # Alg. 17 line 24: T_k over the k roots
    xmss_tree_h = d * hp                 # Alg. 11 lines 8-18, once per Alg. 13 layer
    wots_comp_t = d                      # Alg. 8 line 15: T_len, once per layer
    if inst["hmsg_digest"] is None:      # Sec. 11.1
        hmsg = 1
    else:                                # Sec. 11.2.1 / 11.2.2: inner hash + MGF1
        hmsg = 1 + math.ceil(p["m"] / inst["hmsg_digest"])

    # --- message-dependent: Winternitz chain steps ------------------------
    # Alg. 8 line 10 runs chain(.., msg[i], w-1-msg[i], ..), i.e. w-1-msg[i]
    # applications of F, for each of `len` chains, on each of `d` layers.
    wots_chain_worst = d * length * (w - 1)
    wots_chain_uniform = d * length * (w - 1) / 2

    by_primitive = {}

    def add(primitive, component, calls):
        by_primitive.setdefault(primitive, {})
        by_primitive[primitive][component] = by_primitive[primitive].get(component, 0) + calls

    add(inst["F"][0], "WOTS+ chains (worst case)", wots_chain_worst)
    add(inst["F"][0], "FORS leaves", fors_leaves)
    add(inst["T"](length)[0], "WOTS+ compression T_len", wots_comp_t)
    add(inst["H"][0], "FORS trees", fors_tree_h)
    add(inst["H"][0], "XMSS/hypertree", xmss_tree_h)
    add(inst["T"](k)[0], "FORS root T_k", fors_root_t)
    add(inst["Hmsg"][0], "message hash H_msg", hmsg)

    return dict(
        w=w, len1=len1, len2=len2, length=length, inst=inst,
        fors_leaves=fors_leaves, fors_tree_h=fors_tree_h, fors_root_t=fors_root_t,
        xmss_tree_h=xmss_tree_h, wots_comp_t=wots_comp_t, hmsg=hmsg,
        wots_chain_worst=wots_chain_worst,
        wots_chain_uniform=round(wots_chain_uniform),
        h_total_exact=fors_tree_h + xmss_tree_h,
        by_primitive=by_primitive,
        sig=signature_bytes(p),
    )


def report(name, p, family):
    c = counts(p, family)
    inst = c["inst"]
    print("\n" + "=" * 78)
    print(f"{name}   (security category {p.get('cat', '?')}, family {family})")
    print(f"  parameters : n={p['n']} h={p['h']} d={p['d']} h'={p['hp']} "
          f"a={p['a']} k={p['k']} lg(w)={p['lgw']} m={p['m']}")
    print(f"  derived    : w={c['w']} len1={c['len1']} len2={c['len2']} len={c['length']}"
          f"  | signature {c['sig']:,} B")

    print("\n  EXACT counts (message-independent), by component:")
    rows = [
        ("FORS leaves              (Alg. 17 l.6)",    inst["F"][0],              c["fors_leaves"]),
        ("FORS trees               (Alg. 17 l.8-18)", inst["H"][0],              c["fors_tree_h"]),
        ("FORS root compression    (Alg. 17 l.24)",   inst["T"](p["k"])[0],      c["fors_root_t"]),
        ("WOTS+ compression T_len  (Alg. 8 l.15)",    inst["T"](c["length"])[0], c["wots_comp_t"]),
        ("XMSS trees / hypertree   (Alg. 11, 13)",    inst["H"][0],              c["xmss_tree_h"]),
        ("message hash H_msg       (Alg. 20)",        inst["Hmsg"][0],           c["hmsg"]),
    ]
    for label, prim, v in rows:
        print(f"    {label:42} {prim:<9} {v:>8,}")
    print(f"    {'H total = k*a + d*h-prime':42} {inst['H'][0]:<9} {c['h_total_exact']:>8,}")

    print("\n  MESSAGE-DEPENDENT: Winternitz chain steps (Alg. 5 via Alg. 8 l.10)")
    print(f"    worst case  (EXACT bound) : {c['wots_chain_worst']:>9,}  {inst['F'][0]}")
    print(f"    uniform-digit EXPECTATION : {c['wots_chain_uniform']:>9,}  {inst['F'][0]}"
          "   <-- expectation, NOT a bound")

    print("\n  Totals per primitive (chains counted at their worst case):")
    for prim in sorted(c["by_primitive"]):
        parts = c["by_primitive"][prim]
        print(f"    {prim:<9} {sum(parts.values()):>9,}   "
              + ", ".join(f"{kk} {vv:,}" for kk, vv in parts.items()))

    if inst["H"][0] == "SHA-512":
        tot = c["h_total_exact"] + c["wots_comp_t"] + c["fors_root_t"] + c["hmsg"]
        print(f"\n  SHA-512 invocations, TOTAL and EXACT: {c['h_total_exact']} + "
              f"{c['wots_comp_t']} + {c['fors_root_t']} + {c['hmsg']} = {tot}")
        print(f"  input bytes per call: H {inst['H'][1]} B, "
              f"T_len {inst['T'](c['length'])[1]:,} B, T_k {inst['T'](p['k'])[1]} B")


def _self_test():
    """Assertions that run on every execution, so the script demonstrates its
    own correctness rather than asking to be trusted."""
    # 1. Signature size must reproduce FIPS 205 Table 2 from the parameters
    #    alone, for all twelve approved sets. Catches a mistyped parameter.
    for key, p in PRESETS.items():
        got = signature_bytes(p)
        assert got == p["sig"], f"{key}: computed |SIG| {got} != Table 2 {p['sig']}"

    # 2. The closed form H = k*a + d*h' reproduced the instrumented counts of
    #    two independent reference implementations exactly:
    #      SLH-DSA-SHA2-128s                          -> 231
    #      SLH-DSA-SHA2-128-24 (NIST SP 800-230 ipd
    #        Table 1: n=16 h=22 d=1 h'=22 a=24 k=6
    #        lg w=2 m=21 -- a DRAFT set, explicitly
    #        not approved for general-purpose use)    -> 166
    assert counts(PRESETS["128s"])["h_total_exact"] == 231, "128s anchor broken"
    p24 = dict(n=16, h=22, d=1, hp=22, a=24, k=6, lgw=2, m=21, cat=1)
    assert counts(p24)["h_total_exact"] == 166, "128-24 anchor broken"

    # 3. At categories 3 and 5 the chain function must still be SHA-256 while H
    #    is SHA-512 (Sec. 11.2.2). A regression here would silently move the
    #    dominant term to the wrong primitive.
    for key in ("192s", "256s"):
        inst = instantiation(PRESETS[key]["n"], "sha2")
        assert inst["F"][0] == "SHA-256", f"{key}: F must stay SHA-256"
        assert inst["H"][0] == "SHA-512", f"{key}: H must be SHA-512"
    assert instantiation(16, "sha2")["H"][0] == "SHA-256", "category 1 H must be SHA-256"
    assert instantiation(32, "shake")["F"][0] == "SHAKE256", "SHAKE family must use SHAKE256"


def _parse_params(text):
    out = {}
    for item in text.split(","):
        key, _, val = item.partition("=")
        key = key.strip()
        if key not in PARAM_KEYS:
            raise SystemExit(f"unknown parameter {key!r}; expected {', '.join(PARAM_KEYS)}")
        out[key] = int(val)
    missing = [k for k in PARAM_KEYS if k not in out]
    if missing:
        raise SystemExit(f"missing parameter(s): {', '.join(missing)}")
    return out


def main(argv):
    _self_test()
    print("self-test: signature sizes reproduce FIPS 205 Table 2 for all 12 sets;")
    print("           H = k*a + d*h-prime reproduces both instrumented anchors (231, 166);")
    print("           primitive assignment matches Sec. 11.1 / 11.2.1 / 11.2.2.")

    if "--params" in argv:
        i = argv.index("--params")
        p = _parse_params(argv[i + 1])
        family = argv[argv.index("--family") + 1] if "--family" in argv else "sha2"
        name = argv[argv.index("--name") + 1] if "--name" in argv else "custom parameter set"
        report(name, p, family)
        return

    wanted = [a for a in argv[1:] if not a.startswith("-")]
    for key, p in PRESETS.items():
        for family in ("sha2", "shake"):
            name = f"SLH-DSA-{'SHA2' if family == 'sha2' else 'SHAKE'}-{key}"
            if wanted and name not in wanted and key not in wanted:
                continue
            report(name, p, family)


if __name__ == "__main__":
    main(sys.argv)
