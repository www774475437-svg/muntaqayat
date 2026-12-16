"""«ابن الشابرة» on the App Store: content rights, free price, all countries, the new pictures and
preview, the newest build, then App Review. Uses the App Store Connect key (env ASC_*)."""
import glob, hashlib, json, os, sys, time
import jwt, requests

K = os.environ
APP = "6840542244"
VERSION_BUILD = K.get("BUILD_VERSION", "4.13.0")
PICS = K.get("PICS", "yes") == "yes"
D = os.path.dirname(os.path.abspath(__file__))


def token():
    now = int(time.time())
    return jwt.encode({"iss": K["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
                      K["ASC_KEY_P8"], algorithm="ES256", headers={"kid": K["ASC_KEY_ID"]})


def api(method, path, body=None, quiet=False):
    r = requests.request(method, "https://api.appstoreconnect.apple.com" + path,
                         headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"},
                         data=json.dumps(body) if body else None)
    if r.status_code >= 400:
        if not quiet:
            print("!!", method, path, r.status_code, r.text[:900])
        return None
    return r.json() if r.text else {}


def every(path):
    out = []
    while path:
        r = api("GET", path)
        if not r:
            break
        out += r["data"]
        nxt = r.get("links", {}).get("next")
        path = nxt.replace("https://api.appstoreconnect.apple.com", "") if nxt else None
    return out


# ---------------------------------------------------------------- out of review first (CANCEL=yes)
# A version waiting for review cannot take new pictures or a new build: take it out, wait until
# Apple gives it back as editable, then go on as usual.
if K.get("CANCEL", "no") == "yes":
    for sub in (api("GET", f"/v1/reviewSubmissions?filter[app]={APP}&filter[platform]=IOS&limit=20") or {"data": []})["data"]:
        if sub["attributes"].get("state") in ("WAITING_FOR_REVIEW", "IN_REVIEW", "UNRESOLVED_ISSUES"):
            r = api("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {"type": "reviewSubmissions", "id": sub["id"], "attributes": {"canceled": True}}})
            print("taken out of review:", sub["id"], r is not None)
    for _ in range(30):
        st = [v["attributes"]["appStoreState"] for v in api("GET", f"/v1/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=5")["data"]]
        print("states:", st, flush=True)
        if not any(x in ("WAITING_FOR_REVIEW", "IN_REVIEW") for x in st):
            break
        time.sleep(20)

# ---------------------------------------------------------------- the version
vs = api("GET", f"/v1/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=5")["data"]
EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED")
ver = next((v for v in vs if v["attributes"]["appStoreState"] in EDITABLE), None)
if ver is None:
    # The last version is already on sale: open the next one (an update).
    ver = api("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions",
              "attributes": {"platform": "IOS", "versionString": VERSION_BUILD},
              "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})["data"]
elif ver["attributes"]["versionString"] != VERSION_BUILD:
    api("PATCH", f"/v1/appStoreVersions/{ver['id']}", {"data": {"type": "appStoreVersions", "id": ver["id"],
        "attributes": {"versionString": VERSION_BUILD}}})
V = ver["id"]
print("version", VERSION_BUILD, V, ver["attributes"]["appStoreState"])

# «ما الجديد» (asked for every update after the first version)
WHATS_NEW = K.get("WHATS_NEW") or 'هوية جديدة «حبر وذهب»: أزرق الحبر وذهب العناوين، بالوضعين الفاتح والداكن. شريط سفلي عائم بزجاج شفاف أنقى، تمرّ الصفحة تحته بلطف دون أن تزاحم أيقوناته. صفحات الفتاوى والمقالات والكتب باقية على خلفيتها الصافية لوضوح القراءة. وتُختار الألوان السابقة متى شئت من الإعدادات. وعادت بطاقات المصحف والختمة وأوقات الصلاة والأذكار في «المزيد» بألوان متناسقة.'
for loc in api("GET", f"/v1/appStoreVersions/{V}/appStoreVersionLocalizations")["data"]:
    r = api("PATCH", f"/v1/appStoreVersionLocalizations/{loc['id']}", {"data": {"type": "appStoreVersionLocalizations",
            "id": loc["id"], "attributes": {"whatsNew": WHATS_NEW}}}, quiet=True)
    print("what's new", loc["attributes"]["locale"], "ok" if r is not None else "skipped")

# ---------------------------------------------------------------- content rights
r = api("PATCH", f"/v1/apps/{APP}", {"data": {"type": "apps", "id": APP,
        "attributes": {"contentRightsDeclaration": "USES_THIRD_PARTY_CONTENT"}}})
print("content rights:", "ok" if r is not None else "failed")

# ---------------------------------------------------------------- free price
if not api("GET", f"/v1/apps/{APP}/appPriceSchedule?include=manualPrices", quiet=True) or True:
    pts = every(f"/v1/apps/{APP}/appPricePoints?filter[territory]=USA&limit=200")
    free = next((p for p in pts if float(p["attributes"].get("customerPrice") or 0) == 0), None)
    if free:
        r = api("POST", "/v1/appPriceSchedules", {
            "data": {"type": "appPriceSchedules", "relationships": {
                "app": {"data": {"type": "apps", "id": APP}},
                "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
                "manualPrices": {"data": [{"type": "appPrices", "id": "${p0}"}]}}},
            "included": [{"type": "appPrices", "id": "${p0}", "attributes": {"startDate": None},
                          "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": free["id"]}}}}]})
        print("free price:", "ok" if r is not None else "failed")

# ---------------------------------------------------------------- all countries
if not api("GET", f"/v1/apps/{APP}/appAvailabilityV2", quiet=True):
    terr = every("/v1/territories?limit=200")
    inc = [{"type": "territoryAvailabilities", "id": f"${{t{i}}}", "attributes": {"available": True},
            "relationships": {"territory": {"data": {"type": "territories", "id": t["id"]}}}} for i, t in enumerate(terr)]
    r = api("POST", "/v2/appAvailabilities", {"data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True},
            "relationships": {"app": {"data": {"type": "apps", "id": APP}},
                              "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": x["id"]} for x in inc]}}},
            "included": inc})
    print("countries:", len(terr), "ok" if r is not None else "failed")
else:
    print("countries: already set")


# China mainland asks for a security assessment first; the app is offered everywhere else.
av = api("GET", f"/v1/apps/{APP}/appAvailabilityV2", quiet=True)
if av:
    for ta in every(f"/v2/appAvailabilities/{av['data']['id']}/territoryAvailabilities?include=territory&limit=200"):
        if ta["relationships"]["territory"]["data"]["id"] == "CHN" and ta["attributes"].get("available"):
            r = api("PATCH", f"/v1/territoryAvailabilities/{ta['id']}", {"data": {"type": "territoryAvailabilities", "id": ta["id"], "attributes": {"available": False}}})
            print("China mainland off:", r is not None)

# ---------------------------------------------------------------- pictures and preview
def upload(kind, set_type, set_id, path, mime=None):
    data = open(path, "rb").read()
    attrs = {"fileName": os.path.basename(path), "fileSize": len(data)}
    if mime:
        attrs["mimeType"] = mime
    r = api("POST", f"/v1/{kind}", {"data": {"type": kind, "attributes": attrs,
            "relationships": {set_type: {"data": {"type": set_type + "s", "id": set_id}}}}})
    if not r:
        return False
    item = r["data"]
    for op in item["attributes"]["uploadOperations"]:
        part = data[op["offset"]: op["offset"] + op["length"]]
        requests.request(op["method"], op["url"], headers={h["name"]: h["value"] for h in op["requestHeaders"]}, data=part)
    ok = api("PATCH", f"/v1/{kind}/{item['id']}", {"data": {"type": kind, "id": item["id"],
             "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    return ok is not None


for loc in (api("GET", f"/v1/appStoreVersions/{V}/appStoreVersionLocalizations")["data"] if PICS else []):
    L = loc["id"]
    print("language", loc["attributes"]["locale"])
    sets = api("GET", f"/v1/appStoreVersionLocalizations/{L}/appScreenshotSets?include=appScreenshots&limit=50")
    by_type = {s["attributes"]["screenshotDisplayType"]: s for s in sets["data"]}
    print("  sets:", list(by_type))
    iphone = next((t for t in by_type if t.startswith("APP_IPHONE")), "APP_IPHONE_61")
    for typ, folder in ((iphone, "m"), ("APP_IPAD_PRO_3GEN_129", "ipad")):
        s = by_type.get(typ)
        if s:
            for sh in s["relationships"]["appScreenshots"]["data"]:
                api("DELETE", f"/v1/appScreenshots/{sh['id']}")
            sid = s["id"]
        else:
            sid = api("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": typ},
                      "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": L}}}}})["data"]["id"]
        n = sum(upload("appScreenshots", "appScreenshotSet", sid, f) for f in sorted(glob.glob(f"{D}/{folder}/*.jpg")))
        print(f"  {typ}: {n} pictures")
    # the preview video
    ptype = iphone.replace("APP_", "")
    psets = api("GET", f"/v1/appStoreVersionLocalizations/{L}/appPreviewSets?include=appPreviews") or {"data": []}
    ps = next((s for s in psets["data"] if s["attributes"]["previewType"] == ptype), None)
    if ps:
        for pv in ps["relationships"]["appPreviews"]["data"]:
            api("DELETE", f"/v1/appPreviews/{pv['id']}")
        pid = ps["id"]
    else:
        r = api("POST", "/v1/appPreviewSets", {"data": {"type": "appPreviewSets", "attributes": {"previewType": ptype},
                "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": L}}}}})
        pid = r and r["data"]["id"]
    if pid:
        print("  preview:", upload("appPreviews", "appPreviewSet", pid, f"{D}/preview.mp4", "video/mp4"))

# ---------------------------------------------------------------- the newest build
build = None
for _ in range(40):
    bl = api("GET", f"/v1/builds?filter[app]={APP}&filter[preReleaseVersion.version]={VERSION_BUILD}&sort=-uploadedDate&limit=5")
    good = [b for b in (bl or {"data": []})["data"] if b["attributes"]["processingState"] == "VALID"]
    if good:
        build = good[0]
        break
    print("waiting for the build to finish processing…")
    time.sleep(60)
if not build:
    sys.exit("no ready build " + VERSION_BUILD)
print("build", build["attributes"]["version"])
if build["attributes"].get("usesNonExemptEncryption") is None:
    api("PATCH", f"/v1/builds/{build['id']}", {"data": {"type": "builds", "id": build["id"], "attributes": {"usesNonExemptEncryption": False}}})
r = api("PATCH", f"/v1/appStoreVersions/{V}/relationships/build", {"data": {"type": "builds", "id": build["id"]}})
print("build chosen:", r is not None)

time.sleep(20)  # let the pictures finish processing

# ---------------------------------------------------------------- App Review
subs = api("GET", f"/v1/apps/{APP}/reviewSubmissions?filter[platform]=IOS&filter[state]=READY_FOR_REVIEW,UNRESOLVED_ISSUES") or {"data": []}
rs = subs["data"][0]["id"] if subs["data"] else api("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions",
        "attributes": {"platform": "IOS"}, "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})["data"]["id"]
api("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
    "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": rs}},
    "appStoreVersion": {"data": {"type": "appStoreVersions", "id": V}}}}})
r = api("PATCH", f"/v1/reviewSubmissions/{rs}", {"data": {"type": "reviewSubmissions", "id": rs, "attributes": {"submitted": True}}})
print("SENT TO APP REVIEW" if r is not None else "NOT SENT")
if r is None:
    sys.exit(1)
