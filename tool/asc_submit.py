"""Before the version goes to review: each subscription of «منتقيات+» gets its review screenshot and its Arabic name,
and is submitted, so App Review sees it with the app version. Uses the App Store Connect key (env ASC_*)."""
import hashlib, json, os, sys, time
import jwt, requests

K = os.environ
APP = "6840247268"
SUBS = {"6844425420": ("منتقيات+ شهري", "مزايا المشتركين كاملة، ويدعم إثراء الديوان"),
        "6844426198": ("منتقيات+ سنوي", "سنة كاملة من مزايا المشتركين بسعر أوفر")}
SHOT = "store/appstore/review/plus.png"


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


data = open(SHOT, "rb").read()
for sid, (name, desc) in SUBS.items():
    sub = api("GET", f"/v1/subscriptions/{sid}")
    print(sid, sub and sub["data"]["attributes"].get("state"))
    # Arabic name and description
    locs = api("GET", f"/v1/subscriptions/{sid}/subscriptionLocalizations") or {"data": []}
    if not any(l["attributes"]["locale"] == "ar-SA" for l in locs["data"]):
        api("POST", "/v1/subscriptionLocalizations", {"data": {"type": "subscriptionLocalizations",
            "attributes": {"locale": "ar-SA", "name": name, "description": desc},
            "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}}}}})
        print("  Arabic name added")
    # review screenshot
    cur = api("GET", f"/v1/subscriptions/{sid}/appStoreReviewScreenshot")
    if not (cur and cur.get("data")):
        r = api("POST", "/v1/subscriptionAppStoreReviewScreenshots", {"data": {"type": "subscriptionAppStoreReviewScreenshots",
            "attributes": {"fileName": "plus.png", "fileSize": len(data)},
            "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}}}}})
        if r:
            shot = r["data"]
            for op in shot["attributes"]["uploadOperations"]:
                part = data[op["offset"]: op["offset"] + op["length"]]
                requests.request(op["method"], op["url"], headers={h["name"]: h["value"] for h in op["requestHeaders"]}, data=part)
            api("PATCH", f"/v1/subscriptionAppStoreReviewScreenshots/{shot['id']}", {"data": {"type": "subscriptionAppStoreReviewScreenshots", "id": shot["id"],
                "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
            print("  review screenshot uploaded")
    time.sleep(3)
    r = api("POST", "/v1/subscriptionSubmissions", {"data": {"type": "subscriptionSubmissions",
        "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}}}}})
    print("  submitted" if r else "  not submitted (see above)")
