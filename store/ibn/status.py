import os, time, json, jwt, requests
K = os.environ; APP = "6840542244"
def tok():
    n = int(time.time())
    return jwt.encode({"iss": K["ASC_ISSUER_ID"], "iat": n, "exp": n + 600, "aud": "appstoreconnect-v1"}, K["ASC_KEY_P8"], algorithm="ES256", headers={"kid": K["ASC_KEY_ID"]})
def g(p): return requests.get("https://api.appstoreconnect.apple.com" + p, headers={"Authorization": "Bearer " + tok()}).json()
for v in g(f"/v1/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=3")["data"]:
    print("APPLE version", v["attributes"]["versionString"], v["attributes"]["appStoreState"])
for s in g(f"/v1/apps/{APP}/reviewSubmissions?filter[platform]=IOS&limit=3")["data"]:
    print("APPLE submission", s["attributes"]["state"], s["attributes"].get("submittedDate"))
