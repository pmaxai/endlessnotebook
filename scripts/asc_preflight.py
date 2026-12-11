#!/usr/bin/env python3
"""Checks the App Store Connect API key before a release build.

Prints only the shape of each secret (lengths, line counts) and the API's answers, never the
values themselves. Exits non-zero, with a GitHub error annotation, when the key cannot sign
and upload: it does not authenticate, the app is missing, or the key lacks the Admin role
that cloud signing needs.

Needs: pip install pyjwt cryptography
"""
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt

BUNDLE_ID = "com.antalyse.endlessnotebook"
API = "https://api.appstoreconnect.apple.com"

key_id = os.environ.get("ASC_KEY_ID", "").strip()
issuer_id = os.environ.get("ASC_ISSUER_ID", "").strip()
team_id = os.environ.get("APPLE_TEAM_ID", "").strip()
p8 = os.environ.get("ASC_KEY_P8", "").replace("\r", "").strip() + "\n"

problems = []


def error(title, message):
    problems.append(title)
    print(f"::error title={title}::{message}")


def describe(name, value, expected_length, note):
    ok = len(value) == expected_length
    print(f"{name}: {len(value)} characters, expected {expected_length} ({note}){'' if ok else '  <-- check this'}")
    if not ok:
        error(name, f"{name} has {len(value)} characters; {note} has {expected_length}.")


print("== Secret shapes")
describe("APPLE_TEAM_ID", team_id, 10, "a Team ID")
describe("ASC_KEY_ID", key_id, 10, "an API key ID")
describe("ASC_ISSUER_ID", issuer_id, 36, "an issuer ID, which is a UUID")
lines = p8.strip().splitlines()
print(f"ASC_KEY_P8: {len(lines)} lines, BEGIN line: {'BEGIN PRIVATE KEY' in p8}, END line: {'END PRIVATE KEY' in p8}")
if "BEGIN PRIVATE KEY" not in p8 or "END PRIVATE KEY" not in p8:
    error("ASC_KEY_P8", "ASC_KEY_P8 must be the full text of the .p8 file, including the BEGIN and END lines.")

try:
    now = int(time.time())
    token = jwt.encode(
        {"iss": issuer_id, "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
        p8,
        algorithm="ES256",
        headers={"kid": key_id, "typ": "JWT"},
    )
except Exception as exc:  # malformed key text
    error("ASC_KEY_P8", f"The .p8 key could not be read: {type(exc).__name__}.")
    sys.exit(1)


def get(path, params=None):
    url = API + path + ("?" + urllib.parse.urlencode(params) if params else "")
    request = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return response.status, json.load(response)
    except urllib.error.HTTPError as exc:
        text = exc.read().decode(errors="replace")
        try:
            return exc.code, json.loads(text)
        except ValueError:
            return exc.code, {"raw": text[:300]}


def details(body):
    return "; ".join(
        f"{item.get('code', '')}: {item.get('detail') or item.get('title', '')}" for item in body.get("errors", [])
    ) or json.dumps(body)[:300]


print("\n== Authentication and app record")
status, body = get("/v1/apps", {"filter[bundleId]": BUNDLE_ID, "fields[apps]": "name,bundleId,sku"})
print(f"GET /v1/apps -> HTTP {status}")
if status == 401:
    # Tell the usual mix-ups apart: an Individual key, or Team ID and Key ID swapped.
    def probe(claims, kid):
        global token
        saved = token
        now = int(time.time())
        token = jwt.encode(
            {**claims, "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
            p8,
            algorithm="ES256",
            headers={"kid": kid, "typ": "JWT"},
        )
        result = get("/v1/apps", {"limit": "1"})[0]
        token = saved
        return result

    individual = probe({"sub": "user"}, key_id)
    swapped = probe({"iss": issuer_id}, team_id)
    print(f"Probe as Individual key -> HTTP {individual}; probe with Team ID and Key ID swapped -> HTTP {swapped}")
    if individual == 200:
        error(
            "Individual key",
            "ASC_KEY_P8 is an Individual API key. Xcode signing needs a Team key: App Store Connect > Users and "
            "Access > Integrations > App Store Connect API > Team Keys, role Admin. Replace ASC_KEY_ID and ASC_KEY_P8.",
        )
        sys.exit(1)
    if swapped == 200:
        error("Secrets swapped", "APPLE_TEAM_ID and ASC_KEY_ID hold each other's value. Swap the two secrets.")
        sys.exit(1)
    error(
        "API key rejected",
        "App Store Connect rejected the key (401). Check that ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_P8 "
        "belong to the same Team key (Users and Access > Integrations > Team Keys) and that it is not revoked. "
        f"Apple says: {details(body)}",
    )
    sys.exit(1)
if status != 200:
    error("App lookup failed", f"HTTP {status}: {details(body)}")
else:
    apps = body.get("data", [])
    if apps:
        attributes = apps[0]["attributes"]
        print(f"App found: name={attributes.get('name')!r} sku={attributes.get('sku')!r}")
    else:
        error("App not found", f"No app with bundle ID {BUNDLE_ID} in App Store Connect. Create it under Apps > +.")

status, body = get("/v1/bundleIds", {"filter[identifier]": BUNDLE_ID, "fields[bundleIds]": "identifier,platform"})
registered = status == 200 and any(item["attributes"]["identifier"] == BUNDLE_ID for item in body.get("data", []))
print(f"GET /v1/bundleIds -> HTTP {status}, registered: {registered}")
if status == 200 and not registered:
    error("Bundle ID not registered", f"Register {BUNDLE_ID} under Certificates, Identifiers & Profiles > Identifiers.")

print("\n== Role")
status, body = get("/v1/users", {"limit": "1"})
print(f"GET /v1/users -> HTTP {status} (200 means the key has the Admin role)")
if status == 403:
    error(
        "API key is not Admin",
        "Cloud signing needs an App Store Connect API key with the Admin role. Create a new Team key with "
        "the Admin role and replace ASC_KEY_ID and ASC_KEY_P8.",
    )

status, body = get("/v1/certificates", {"limit": "200", "fields[certificates]": "certificateType"})
if status == 200:
    counts = {}
    for item in body.get("data", []):
        kind = item["attributes"].get("certificateType", "?")
        counts[kind] = counts.get(kind, 0) + 1
    print(f"Certificates on the team by type: {counts or 'none'}")
else:
    print(f"GET /v1/certificates -> HTTP {status}")

if problems:
    print(f"\nPreflight found {len(problems)} problem(s): {', '.join(problems)}")
    sys.exit(1)
print("\nPreflight passed.")
