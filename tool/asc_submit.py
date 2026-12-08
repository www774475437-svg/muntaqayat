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


# ------------------------------------------------------------ the version, its watch pictures, and one submission for all
VERSION = os.environ.get("VERSION", "")
if not VERSION:
    sys.exit(0)
vs = api("GET", f"/v1/apps/{APP}/appStoreVersions?filter[versionString]={VERSION}&filter[platform]=IOS")
ver = vs["data"][0]["id"]
print("version", VERSION, ver, vs["data"][0]["attributes"]["appStoreState"])

# the Apple Watch screenshots (the build carries a watch app)
# one Apple Watch size only: the store makes the others from it
TYPES = {(410, 502): "APP_WATCH_ULTRA"}
locs = api("GET", f"/v1/appStoreVersions/{ver}/appStoreVersionLocalizations")["data"]
for loc in locs:
    sets = api("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")["data"]
    have = {x["attributes"]["screenshotDisplayType"]: x["id"] for x in sets}
    for (w, h), kind in TYPES.items():
        if kind in have and (api("GET", f"/v1/appScreenshotSets/{have[kind]}/appScreenshots") or {"data": []})["data"]:
            continue
        sid = have.get(kind) or api("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": kind},
            "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})["data"]["id"]
        for k in (1, 2):
            path = f"store/appstore/watch/{w}x{h}_{k}.png"
            b = open(path, "rb").read()
            r = api("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots", "attributes": {"fileName": f"watch{k}.png", "fileSize": len(b)},
                "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": sid}}}}})
            if not r:
                continue
            for op in r["data"]["attributes"]["uploadOperations"]:
                requests.request(op["method"], op["url"], headers={x["name"]: x["value"] for x in op["requestHeaders"]}, data=b[op["offset"]: op["offset"] + op["length"]])
            api("PATCH", f"/v1/appScreenshots/{r['data']['id']}", {"data": {"type": "appScreenshots", "id": r["data"]["id"],
                "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(b).hexdigest()}}})
        print("  watch screenshots", loc["attributes"]["locale"], kind)

time.sleep(20)  # the pictures are processed before the version can be submitted

# the subscriptions and their group, as versions (a draft already made is used as it is)
import re
LAST = {}


def make(path, body):
    r = requests.post("https://api.appstoreconnect.apple.com" + path, headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"}, data=json.dumps(body))
    if r.status_code < 400:
        return r.json()["data"]["id"]
    m = re.search(r"inflight version with id '([^']+)'", r.text)
    if m:
        return m.group(1)
    print(path, r.status_code, r.text[:400])
    return None


items = [("appStoreVersion", "appStoreVersions", ver)]
for sid in SUBS:
    v = make("/v1/subscriptionVersions", {"data": {"type": "subscriptionVersions", "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}}}}})
    if v:
        items.append(("subscriptionVersion", "subscriptionVersions", v))
g = make("/v1/subscriptionGroupVersions", {"data": {"type": "subscriptionGroupVersions", "relationships": {"subscriptionGroup": {"data": {"type": "subscriptionGroups", "id": "22677782"}}}}})
if g:
    items.append(("subscriptionGroupVersion", "subscriptionGroupVersions", g))
print("items", items)

# one review submission holding the app version, the two subscriptions and their group
subs = api("GET", f"/v1/apps/{APP}/reviewSubmissions?filter[platform]=IOS&filter[state]=READY_FOR_REVIEW,UNRESOLVED_ISSUES") or {"data": []}
rs = subs["data"][0]["id"] if subs["data"] else api("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
    "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})["data"]["id"]
print("review submission", rs)
for rel, typ, iid in items:
    r = api("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
        "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": rs}}, rel: {"data": {"type": typ, "id": iid}}}}})
    print("  item", rel, "added" if r else "not added")
r = requests.patch(f"https://api.appstoreconnect.apple.com/v1/reviewSubmissions/{rs}", headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"},
                   data=json.dumps({"data": {"type": "reviewSubmissions", "id": rs, "attributes": {"submitted": True}}}))
print(r.status_code, r.text[:3000])
r = r.status_code < 400
print("SUBMITTED" if r else "NOT SUBMITTED")
if not r:
    sys.exit(1)
