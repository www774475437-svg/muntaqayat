"""Prints the iPhone versions with their builds and states, and the open review submissions."""
import json, os, time
import jwt, requests

K = os.environ
APP = "6840247268"


def api(path):
    now = int(time.time())
    t = jwt.encode({"iss": K["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
                   K["ASC_KEY_P8"], algorithm="ES256", headers={"kid": K["ASC_KEY_ID"]})
    r = requests.get("https://api.appstoreconnect.apple.com" + path, headers={"Authorization": "Bearer " + t})
    return r.json() if r.ok else {"data": []}


for v in api(f"/v1/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=3")["data"]:
    b = api(f"/v1/appStoreVersions/{v['id']}/build").get("data") or {}
    print("version", v["attributes"]["versionString"], v["attributes"].get("appStoreState"), "build", (b.get("attributes") or {}).get("version"))
for s in api(f"/v1/apps/{APP}/reviewSubmissions?filter[platform]=IOS&limit=3")["data"]:
    print("submission", s["id"], s["attributes"]["state"], s["attributes"].get("submittedDate"))
