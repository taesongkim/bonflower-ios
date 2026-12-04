#!/usr/bin/env python3
"""App Store signing through the App Store Connect API, for CI (testflight.yml).

xcodebuild's own automatic signing with an API key fails on the CI runners ("Authentication failed") even though
the same key works against the API, so this does what Xcode would: make sure the bundle IDs exist, keep one Apple
Distribution certificate, and make App Store provisioning profiles for the app and the widget.

The certificate's private key has to survive between runs (Apple allows only a few distribution certificates per
team, so making a new one every run isn't an option). It's kept in this repo as signing/distribution.p12, encrypted
with a password derived from the API key secret (ASC_KEY_P8), so it's only usable by someone who holds that secret.
When a new certificate is made, the workflow commits it.

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH. Writes to OUT_DIR (default ./build/signing): distribution.p12,
p12-password.txt, *.mobileprovision, and profiles.json ({bundleId: profileName}). Prints NEW_CERT=1 when it made one.
"""
import base64, hashlib, json, os, sys, time, urllib.error, urllib.request

import jwt
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.hazmat.primitives.serialization import pkcs12
from cryptography.x509.oid import NameOID

API = "https://api.appstoreconnect.apple.com"
TEAM = "SPJZZKVU87"
APPS = [  # (bundle id, name in the developer portal, profile name)
    ("com.bonflower.ios", "Bonflower", "Bonflower App Store"),
    ("com.bonflower.ios.widget", "Bonflower Widget", "Bonflower Widget App Store"),
]
REPO_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "signing")
P12_PATH = os.path.join(REPO_DIR, "distribution.p12")
META_PATH = os.path.join(REPO_DIR, "distribution.json")
OUT = os.environ.get("OUT_DIR", "build/signing")

key_pem = open(os.environ["ASC_KEY_PATH"]).read()
key_body = "".join(l.strip() for l in key_pem.splitlines() if "-----" not in l)
P12_PASSWORD = hashlib.sha256(("bonflower-distribution:" + key_body).encode()).hexdigest().encode()


def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                      key_pem, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        sys.exit(f"{method} {path} failed: {e.code} {e.read().decode()[:800]}")


def bundle_id(identifier, name):
    for d in call("GET", f"/v1/bundleIds?filter[identifier]={identifier}&limit=200")["data"]:
        if d["attributes"]["identifier"] == identifier:
            return d["id"]
    print(f"Registering bundle ID {identifier}")
    return call("POST", "/v1/bundleIds", {"data": {"type": "bundleIds", "attributes": {
        "identifier": identifier, "name": name, "platform": "IOS"}}})["data"]["id"]


def certificate():
    """(certificate id, p12 bytes, made_new)."""
    live = {d["id"]: d for d in call("GET", "/v1/certificates?filter[certificateType]=DISTRIBUTION,IOS_DISTRIBUTION&limit=200")["data"]}
    if os.path.exists(P12_PATH) and os.path.exists(META_PATH):
        meta = json.load(open(META_PATH))
        if meta.get("certificateId") in live:
            p12 = open(P12_PATH, "rb").read()
            try:
                pkcs12.load_key_and_certificates(p12, P12_PASSWORD)   # still opens with this API key's password
                print(f"Using distribution certificate {meta['certificateId']}")
                return meta["certificateId"], p12, False
            except ValueError:
                print("Stored certificate doesn't open with this API key (the key was replaced?); making a new one")
        else:
            print("Stored certificate was revoked or expired; making a new one")
    if len(live) >= 3:
        sys.exit("This team already has 3 distribution certificates. Revoke one you don't use at "
                 "developer.apple.com/account/resources/certificates and run again.")
    priv = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    csr = (x509.CertificateSigningRequestBuilder()
           .subject_name(x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "Bonflower CI"),
                                    x509.NameAttribute(NameOID.COUNTRY_NAME, "US")]))
           .sign(priv, hashes.SHA256()))
    d = call("POST", "/v1/certificates", {"data": {"type": "certificates", "attributes": {
        "certificateType": "DISTRIBUTION", "csrContent": csr.public_bytes(serialization.Encoding.PEM).decode()}}})["data"]
    cert = x509.load_der_x509_certificate(base64.b64decode(d["attributes"]["certificateContent"]))
    # Legacy PKCS#12 algorithms: macOS `security import` can't read OpenSSL 3's AES defaults.
    enc = (serialization.PrivateFormat.PKCS12.encryption_builder().kdf_rounds(50000)
           .key_cert_algorithm(pkcs12.PBES.PBESv1SHA1And3KeyTripleDESCBC).hmac_hash(hashes.SHA1()).build(P12_PASSWORD))
    p12 = pkcs12.serialize_key_and_certificates(b"Bonflower CI", priv, cert, None, enc)
    os.makedirs(REPO_DIR, exist_ok=True)
    open(P12_PATH, "wb").write(p12)
    json.dump({"certificateId": d["id"], "serialNumber": d["attributes"].get("serialNumber"),
               "expires": d["attributes"].get("expirationDate")}, open(META_PATH, "w"), indent=2)
    print(f"Made distribution certificate {d['id']}")
    return d["id"], p12, True


def profile(name, bid, cert_id):
    """A fresh App Store profile each run: cheap, and it always matches the current certificate."""
    for d in call("GET", f"/v1/profiles?filter[name]={urllib.request.quote(name)}&limit=200")["data"]:
        if d["attributes"]["name"] == name:
            call("DELETE", f"/v1/profiles/{d['id']}")
    d = call("POST", "/v1/profiles", {"data": {"type": "profiles", "attributes": {"name": name, "profileType": "IOS_APP_STORE"},
        "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bid}},
                          "certificates": {"data": [{"type": "certificates", "id": cert_id}]}}}})["data"]
    return d["attributes"]["uuid"], base64.b64decode(d["attributes"]["profileContent"])


def main():
    os.makedirs(OUT, exist_ok=True)
    cert_id, p12, new = certificate()
    open(os.path.join(OUT, "distribution.p12"), "wb").write(p12)
    open(os.path.join(OUT, "p12-password.txt"), "wb").write(P12_PASSWORD)
    names = {}
    for identifier, portal_name, profile_name in APPS:
        bid = bundle_id(identifier, portal_name)
        uuid, content = profile(profile_name, bid, cert_id)
        open(os.path.join(OUT, f"{uuid}.mobileprovision"), "wb").write(content)
        names[identifier] = profile_name
        print(f"Profile '{profile_name}' ({uuid}) for {identifier}")
    json.dump(names, open(os.path.join(OUT, "profiles.json"), "w"))
    apps = call("GET", "/v1/apps?filter[bundleId]=com.bonflower.ios")["data"]
    print("APP_RECORD=" + ("1" if any(a["attributes"]["bundleId"] == "com.bonflower.ios" for a in apps) else "0"))
    if new:
        print("NEW_CERT=1")


if __name__ == "__main__":
    main()
