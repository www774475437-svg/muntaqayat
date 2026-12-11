"""Counts iPhone downloads of the app from Apple's daily sales reports (needs VENDOR)."""
import gzip, io, os, time, datetime, csv
import jwt, requests
K = os.environ
def tok():
    n = int(time.time())
    return jwt.encode({"iss": K["ASC_ISSUER_ID"], "iat": n, "exp": n + 1100, "aud": "appstoreconnect-v1"}, K["ASC_KEY_P8"], algorithm="ES256", headers={"kid": K["ASC_KEY_ID"]})
vendor = K.get("VENDOR", "")
if not vendor:
    # try to find it: a bad vendor number makes Apple say which ones exist
    r = requests.get("https://api.appstoreconnect.apple.com/v1/salesReports", params={"filter[frequency]": "DAILY", "filter[reportType]": "SALES", "filter[reportSubType]": "SUMMARY", "filter[vendorNumber]": "0", "filter[reportDate]": (datetime.date.today()-datetime.timedelta(days=2)).isoformat()}, headers={"Authorization": "Bearer " + tok()})
    print(r.status_code, r.text[:800]); raise SystemExit
tot = {}; first = {}
d = datetime.date(2026, 11, 29)
while d < datetime.date.today():
    r = requests.get("https://api.appstoreconnect.apple.com/v1/salesReports", params={"filter[frequency]": "DAILY", "filter[reportType]": "SALES", "filter[reportSubType]": "SUMMARY", "filter[vendorNumber]": vendor, "filter[reportDate]": d.isoformat()}, headers={"Authorization": "Bearer " + tok()})
    if r.ok:
        for row in csv.DictReader(io.StringIO(gzip.decompress(r.content).decode()), delimiter="\t"):
            key = (row["Title"], row["Product Type Identifier"])
            tot[key] = tot.get(key, 0) + int(row["Units"])
    d += datetime.timedelta(days=1)
for k, v in sorted(tot.items()): print("TOTAL", k, v)
