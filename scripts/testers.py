#!/usr/bin/env python3
"""After an upload: make sure the app has an internal TestFlight group that gets every build, with the account
holder in it, then wait for Apple to finish processing this build. Internal testing needs no Apple review.

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH, BUILD_NUMBER. Prints no email addresses.
"""
import json, os, sys, time, urllib.error, urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.bonflower.ios"
GROUP = "Internal"
key_pem = open(os.environ["ASC_KEY_PATH"]).read()


def call(method, path, body=None, ok=(200, 201, 204)):
    now = int(time.time())
    tok = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                     key_pem, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + tok, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return r.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        if e.code in ok:
            return e.code, {}
        return e.code, {"error": text[:600]}


def main():
    _, apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}")
    app = next(a for a in apps["data"] if a["attributes"]["bundleId"] == BUNDLE)
    app_id = app["id"]

    _, groups = call("GET", f"/v1/apps/{app_id}/betaGroups?limit=50")
    group = next((g for g in groups.get("data", []) if g["attributes"].get("isInternalGroup") and g["attributes"]["name"] == GROUP), None)
    if not group:
        st, r = call("POST", "/v1/betaGroups", {"data": {"type": "betaGroups",
            "attributes": {"name": GROUP, "isInternalGroup": True, "hasAccessToAllBuilds": True},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})
        if "error" in r:
            sys.exit(f"Couldn't make the internal group: {st} {r['error']}")
        group = r["data"]
        print(f"Made internal TestFlight group '{GROUP}'")
    gid = group["id"]

    _, users = call("GET", "/v1/users?limit=100")
    holders = [u for u in users.get("data", []) if "ACCOUNT_HOLDER" in u["attributes"].get("roles", [])] or users.get("data", [])[:1]
    _, members = call("GET", f"/v1/betaGroups/{gid}/betaTesters?limit=200")
    have = {m["attributes"].get("email", "").lower() for m in members.get("data", [])}
    for u in holders:
        a = u["attributes"]
        email = a["username"]
        if email.lower() in have:
            print("Account holder is already in the group")
            continue
        st, r = call("POST", "/v1/betaTesters", {"data": {"type": "betaTesters",
            "attributes": {"email": email, "firstName": a.get("firstName") or "", "lastName": a.get("lastName") or ""},
            "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": gid}]}}}})
        if "error" in r:
            # Already a tester elsewhere: link the existing one to this group.
            _, found = call("GET", f"/v1/betaTesters?filter[email]={urllib.request.quote(email)}")
            if found.get("data"):
                st, r2 = call("POST", f"/v1/betaGroups/{gid}/relationships/betaTesters",
                              {"data": [{"type": "betaTesters", "id": found["data"][0]["id"]}]})
                print("Added the account holder to the group" if "error" not in r2 else f"Couldn't add tester: {st} {r2['error']}")
            else:
                print(f"Couldn't add tester: {st} {r['error']}")
        else:
            print("Added the account holder to the group (TestFlight sends the invite)")

    build_no = os.environ.get("BUILD_NUMBER")
    if not build_no:
        return
    deadline = time.time() + 40 * 60
    while time.time() < deadline:
        _, b = call("GET", f"/v1/builds?filter[app]={app_id}&filter[version]={build_no}&limit=1")
        if b.get("data"):
            state = b["data"][0]["attributes"].get("processingState")
            print(f"Build {build_no}: {state}")
            if state == "VALID":
                bid = b["data"][0]["id"]
                call("POST", f"/v1/betaGroups/{gid}/relationships/builds", {"data": [{"type": "builds", "id": bid}]})
                print("BUILD_READY=1")
                return
            if state in ("FAILED", "INVALID"):
                sys.exit(f"Apple rejected build {build_no} during processing ({state}); check App Store Connect email.")
        else:
            print(f"Build {build_no}: not visible yet")
        time.sleep(60)
    print(f"Build {build_no} still processing after 40 minutes; it will reach the group when Apple finishes.")


if __name__ == "__main__":
    main()
