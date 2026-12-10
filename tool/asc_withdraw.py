"""Withdraws the version waiting for App Review (and its subscriptions) and renames the editable version to VERSION,
so a newer build can go to review in its place. Uses the App Store Connect key (env ASC_*)."""
import os, sys, time
sys.path.insert(0, os.path.dirname(__file__))
import json, jwt, requests

K = os.environ
APP = "6840247268"
VERSION = K["VERSION"]


def token():
    now = int(time.time())
    return jwt.encode({"iss": K["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
                      K["ASC_KEY_P8"], algorithm="ES256", headers={"kid": K["ASC_KEY_ID"]})


def api(method, path, body=None):
    r = requests.request(method, "https://api.appstoreconnect.apple.com" + path,
                         headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"},
                         data=json.dumps(body) if body else None)
    if r.status_code >= 400:
        print(method, path, r.status_code, r.text[:600])
        return None
    return r.json() if r.text else {}


subs = (api("GET", f"/v1/apps/{APP}/reviewSubmissions?filter[platform]=IOS&filter[state]=WAITING_FOR_REVIEW,IN_REVIEW,READY_FOR_REVIEW,UNRESOLVED_ISSUES") if K.get("WITHDRAW") == "yes" else None) or {"data": []}
for s in subs["data"]:
    print("submission", s["id"], s["attributes"]["state"])
    if s["attributes"]["state"] in ("WAITING_FOR_REVIEW", "IN_REVIEW", "UNRESOLVED_ISSUES"):
        api("PATCH", f"/v1/reviewSubmissions/{s['id']}", {"data": {"type": "reviewSubmissions", "id": s["id"], "attributes": {"canceled": True}}})
        for _ in range(40):
            st = (api("GET", f"/v1/reviewSubmissions/{s['id']}") or {}).get("data", {}).get("attributes", {}).get("state")
            print("  now", st)
            if st in ("COMPLETE", "CANCELED", None):
                break
            time.sleep(15)

# The editable version takes the new number.
vs = api("GET", f"/v1/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=10") or {"data": []}
for v in vs["data"]:
    a = v["attributes"]
    print("version", a["versionString"], a.get("appStoreState") or a.get("appVersionState"))
    if a["versionString"] != VERSION and (a.get("appStoreState") in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED")):
        r = api("PATCH", f"/v1/appStoreVersions/{v['id']}", {"data": {"type": "appStoreVersions", "id": v["id"], "attributes": {"versionString": VERSION}}})
        print("  renamed to", VERSION, bool(r))

# The chosen build goes on the editable version (fastlane leaves the old one there).
BUILD = K.get("BUILD", "")
if BUILD:
    for _ in range(20):
        bl = api("GET", f"/v1/builds?filter[app]={APP}&filter[version]={BUILD}&filter[preReleaseVersion.version]={VERSION}") or {"data": []}
        if bl["data"] and bl["data"][0]["attributes"].get("processingState") == "VALID":
            break
        print("waiting for build", BUILD)
        time.sleep(30)
    vs = api("GET", f"/v1/apps/{APP}/appStoreVersions?filter[versionString]={VERSION}&filter[platform]=IOS") or {"data": []}
    if bl["data"] and vs["data"]:
        r = api("PATCH", f"/v1/appStoreVersions/{vs['data'][0]['id']}/relationships/build", {"data": {"type": "builds", "id": bl["data"][0]["id"]}})
        print("build", BUILD, "attached", r is not None)
    else:
        print("build", BUILD, "not found")
