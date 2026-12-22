#!/usr/bin/env python3
"""Revoke old CI-minted development certificates before archiving.

Each CI archive with -allowProvisioningUpdates on an ephemeral runner mints
a new "Created via API" development certificate; Apple caps development
certificates and builds fail when the cap is hit. This revokes only certs
matching ALL of: development type, name exactly "Created via API", (all of them: their private keys died with the ephemeral runners). Personal and
Distribution certificates can never match. Failure only logs a warning and
never blocks the build (always exits 0). DRY_RUN=1 logs without deleting.
"""
import base64
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.request

KEEP_NEWEST = 0  # ephemeral runner keys are lost; keeping CI certs only eats the cap
API = "https://api.appstoreconnect.apple.com/v1/certificates"


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def make_jwt(key_pem: bytes, key_id: str, issuer_id: str) -> str:
    header = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    now = int(time.time())
    payload = {"iss": issuer_id, "iat": now, "exp": now + 1200,
               "aud": "appstoreconnect-v1"}
    signing_input = f"{b64url(json.dumps(header).encode())}.{b64url(json.dumps(payload).encode())}"
    with tempfile.NamedTemporaryFile(suffix=".p8", delete=False) as f:
        f.write(key_pem)
        key_path = f.name
    try:
        # openssl emits DER ECDSA signature; JWT needs raw r||s.
        der = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", key_path],
            input=signing_input.encode(), capture_output=True, check=True).stdout
    finally:
        os.unlink(key_path)
    # Parse DER SEQUENCE of two INTEGERs.
    assert der[0] == 0x30
    idx = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    ints = []
    for _ in range(2):
        assert der[idx] == 0x02
        length = der[idx + 1]
        ints.append(der[idx + 2:idx + 2 + length].lstrip(b"\x00").rjust(32, b"\x00"))
        idx += 2 + length
    return f"{signing_input}.{b64url(ints[0] + ints[1])}"


def select_to_revoke(certs):
    """certs: list of dicts with id/name/certificateType/expirationDate."""
    ci = [c for c in certs
          if c.get("name") == "Created via API"
          and "DEVELOPMENT" in (c.get("certificateType") or "")]
    ci.sort(key=lambda c: c.get("expirationDate") or "", reverse=True)
    return ci[KEEP_NEWEST:]


def main():
    try:
        key_id = os.environ["KEY_ID"]
        issuer_id = os.environ["ISSUER_ID"]
        key_pem = base64.b64decode(os.environ["KEY_B64"])
        token = make_jwt(key_pem, key_id, issuer_id)
        headers = {"Authorization": f"Bearer {token}"}
        certs, url = [], f"{API}?limit=200"
        while url:
            req = urllib.request.Request(url, headers=headers)
            with urllib.request.urlopen(req, timeout=60) as resp:
                body = json.load(resp)
            for item in body.get("data", []):
                attrs = item.get("attributes", {})
                certs.append({"id": item["id"], "name": attrs.get("name"),
                              "certificateType": attrs.get("certificateType"),
                              "expirationDate": attrs.get("expirationDate")})
            url = (body.get("links") or {}).get("next")
        for c in certs:
            print(f"  cert name={c['name']!r} type={c['certificateType']} expires {c['expirationDate']}")
        targets = select_to_revoke(certs)
        print(f"certificates: {len(certs)} total, revoking {len(targets)} old CI dev certs")
        for cert in targets:
            print(f"  revoke {cert['id']} expires {cert['expirationDate']}")
            if os.environ.get("DRY_RUN") == "1":
                continue
            req = urllib.request.Request(f"{API}/{cert['id']}",
                                         headers=headers, method="DELETE")
            with urllib.request.urlopen(req, timeout=60):
                pass
    except Exception as exc:  # never block the build
        print(f"::warning::CI certificate cleanup skipped: {exc}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
