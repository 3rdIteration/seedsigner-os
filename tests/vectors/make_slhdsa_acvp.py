#!/usr/bin/env python3
"""Regenerate tests/vectors/slhdsa_acvp_sha2.json.gz from NIST's ACVP-Server.

The extract keeps only the SLH-DSA-SHA2-* test groups (all six SHA2 sets) from the three
FIPS 205 internalProjection.json files (keyGen, sigGen, sigVer), trimmed to keep
the repo small: every keyGen case; for sigVer, one case per distinct failure
`reason` in the pure-interface group of each FULL_SIGVER set (so every kind of
tampering NIST tests stays covered there) and one valid + one invalid case in
every other group; and the first SIGGEN_PER_GROUP cases of each sigGen group - every group for the
FULL_SIGVER sets, only the deterministic pure one for 192f / 256f. The full upstream
set can still be run: SLHDSA_ACVP_DIR=<dir of the three files> pytest ... Each upstream
file is fetched from a PINNED commit and checked against a PINNED SHA-256 before
anything is taken from it, and the extract is written deterministically (sorted
keys, gzip mtime 0), so re-running this reproduces the committed file byte for
byte - test_slhdsa.py pins its SHA-256 too.

  python3 tests/vectors/make_slhdsa_acvp.py            # fetch + rebuild
  python3 tests/vectors/make_slhdsa_acvp.py --dir D    # use already-fetched files
"""
import argparse, gzip, hashlib, io, json, os, sys, urllib.request

COMMIT = "c719d09ba78c58c8a2083f0967c23fafb2e088bc"
URL = ("https://raw.githubusercontent.com/usnistgov/ACVP-Server/%s/gen-val/json-files/"
       "SLH-DSA-%s-FIPS205/internalProjection.json")
UPSTREAM_SHA256 = {
    "keyGen": "37e3005b8c9592ea602157e46eb7d9cd17d95455b9c5fc0c1a1a4726609c8592",
    "sigGen": "88ebee9d9aa95a38cd4ecf6c0bb63668782c3af9a931acbcd6364f86e6693347",
    "sigVer": "fc63f0985992bad1e68d24a74b3eec2b82199b4a94b06ba7195b61c44ec092d0",
}
KEEP = tuple("SLH-DSA-SHA2-%s" % x for x in ("128s", "128f", "192s", "192f", "256s", "256f"))
SIGGEN_PER_GROUP = 1
# sets whose pure-interface sigVer group keeps one case per NIST failure reason;
# every other sigVer group keeps one valid and one invalid case
FULL_SIGVER = ("SLH-DSA-SHA2-128s", "SLH-DSA-SHA2-192s", "SLH-DSA-SHA2-256s", "SLH-DSA-SHA2-128f")
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "slhdsa_acvp_sha2.json.gz")


def fetch(mode, d):
    if d:
        with open(os.path.join(d, mode + ".json"), "rb") as f:
            raw = f.read()
    else:
        with urllib.request.urlopen(URL % (COMMIT, mode), timeout=120) as r:
            raw = r.read()
    got = hashlib.sha256(raw).hexdigest()
    if got != UPSTREAM_SHA256[mode]:
        sys.exit("%s: sha256 %s != pinned %s" % (mode, got, UPSTREAM_SHA256[mode]))
    return json.loads(raw)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", help="directory holding keyGen.json / sigGen.json / sigVer.json")
    a = ap.parse_args()
    out = {"source": {"repo": "https://github.com/usnistgov/ACVP-Server", "commit": COMMIT,
                      "urls": {m: URL % (COMMIT, m) for m in UPSTREAM_SHA256},
                      "sha256": UPSTREAM_SHA256}}
    for mode in sorted(UPSTREAM_SHA256):
        j = fetch(mode, a.dir)
        groups = [g for g in j["testGroups"] if g["parameterSet"] in KEEP]
        for g in groups:
            if mode == "sigGen":
                keep = (g["parameterSet"] in FULL_SIGVER
                        or (g["deterministic"] and g["preHash"] == "pure"))
                g["tests"] = g["tests"][:SIGGEN_PER_GROUP] if keep else []
            elif mode == "sigVer":
                full = (g["preHash"] == "pure" and g["parameterSet"] in FULL_SIGVER)
                seen, keep = set(), []
                for t in g["tests"]:
                    key = t["reason"] if full else t["testPassed"]
                    if key not in seen:
                        seen.add(key)
                        keep.append(t)
                g["tests"] = keep
        out[mode] = [g for g in groups if g["tests"]]
    blob = json.dumps(out, sort_keys=True, separators=(",", ":")).encode()
    bio = io.BytesIO()
    with gzip.GzipFile(fileobj=bio, mode="wb", mtime=0, compresslevel=9, filename="") as g:
        g.write(blob)
    with open(OUT, "wb") as f:
        f.write(bio.getvalue())
    print("wrote %s (%d bytes) sha256 %s" % (OUT, len(bio.getvalue()),
                                              hashlib.sha256(bio.getvalue()).hexdigest()))


if __name__ == "__main__":
    main()
