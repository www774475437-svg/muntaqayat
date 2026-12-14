"""The macOS page of the app in App Store Connect: texts, pictures, build, review contact; then sent for review.
DO=prepare fills everything; DO=submit also sends it. Pictures come from mac_store/*.png (2880x1800)."""
import glob, hashlib, json, os, sys, time, urllib.request, urllib.error
import jwt

e = os.environ
tok = jwt.encode({'iss': e['ASC_ISSUER_ID'], 'iat': int(time.time()), 'exp': int(time.time()) + 1100, 'aud': 'appstoreconnect-v1'},
                 e['ASC_KEY_P8'], algorithm='ES256', headers={'kid': e['ASC_KEY_ID'], 'typ': 'JWT'})
SITE = e.get('SITE', 'https://muntaqayat.com/')
BID = e.get('BID', 'com.muntaqayat.muntaqayat')
STORE = e.get('STORE_DIR', 'store/appstore/metadata/ar-SA/')
DO = e.get('DO', 'prepare')
PLAT = e.get('PLAT', 'MAC_OS')            # MAC_OS or TV_OS
TV = PLAT == 'TV_OS'
PICS = 'tv_store/*.png' if TV else e.get('PICS', 'mac_store/*.png')
KIND = 'APP_APPLE_TV' if TV else 'APP_DESKTOP'


def api(method, path, body=None):
    req = urllib.request.Request('https://api.appstoreconnect.apple.com' + path, method=method,
                                 data=json.dumps(body).encode() if body else None,
                                 headers={'Authorization': 'Bearer ' + tok, 'Content-Type': 'application/json'})
    try:
        r = urllib.request.urlopen(req, timeout=60).read()
        return json.loads(r) if r else {}
    except urllib.error.HTTPError as x:
        msg = x.read().decode()[:3000]
        print('HTTP', x.code, method, path.split('?')[0], msg)
        return {'error': x.code, 'msg': msg}


def ok(r, what):
    good = 'error' not in r
    print(('done: ' if good else 'FAILED: ') + what)
    return good


def rd(name):
    return open(STORE + name, encoding='utf-8').read().strip()


app = api('GET', f'/v1/apps?filter[bundleId]={BID}')['data'][0]
aid = app['id']
vs = api('GET', f'/v1/apps/{aid}/appStoreVersions?limit=20')['data']
for v in vs:
    print('version', v['attributes']['platform'], v['attributes']['versionString'], v['attributes'].get('appStoreState'))
_open = ('PREPARE_FOR_SUBMISSION', 'REJECTED', 'METADATA_REJECTED', 'DEVELOPER_REJECTED', 'INVALID_BINARY')
mac = next((v for v in vs if v['attributes']['platform'] == PLAT and (v['attributes'].get('appStoreState') or '') in _open), None) or next((v for v in vs if v['attributes']['platform'] == PLAT), None)
ios = next((v for v in vs if v['attributes']['platform'] == 'IOS'), None)  # the newest iPhone version: its texts are copied
if not mac:
    print('FAILED: no version for', PLAT)
    sys.exit(1)
vid = mac['id']
ok(api('PATCH', f'/v1/appStoreVersions/{vid}', {'data': {'type': 'appStoreVersions', 'id': vid,
   'attributes': {'copyright': '2026 أبو عبد الرحمن الأثري', 'releaseType': 'AFTER_APPROVAL'}}}), 'copyright and release after approval')

# the newest Mac build that Apple has finished checking
build_ok = False
for _ in range(int(e.get('WAIT_MIN', '0')) * 2 + 1):
    bs = [b for b in api('GET', f'/v1/builds?filter[app]={aid}&filter[preReleaseVersion.platform]={PLAT}&sort=-uploadedDate&limit=5').get('data', [])]
    for b in bs:
        print('build', b['attributes']['version'], b['attributes']['processingState'])
    good = [b for b in bs if b['attributes']['processingState'] == 'VALID' and not b['attributes'].get('expired') and int(b['attributes']['version']) >= int(e.get('MIN_BUILD') or 0)]
    if good:
        b = good[0]
        api('PATCH', f"/v1/builds/{b['id']}", {'data': {'type': 'builds', 'id': b['id'], 'attributes': {'usesNonExemptEncryption': False}}})
        build_ok = ok(api('PATCH', f'/v1/appStoreVersions/{vid}/relationships/build', {'data': {'type': 'builds', 'id': b['id']}}),
                      'build ' + b['attributes']['version'] + ' attached')
        break
    if bs and any(b['attributes']['processingState'] == 'INVALID' and int(b['attributes']['version']) >= int(e.get('MIN_BUILD') or 0) for b in bs[:1]):
        print('FAILED: the newest Mac build was refused by Apple')
        break
    time.sleep(30)
if not build_ok:
    print('FAILED: no ready Mac build yet')

# the page texts: the same as the iPhone page
src = {}
if ios:
    for l in api('GET', f"/v1/appStoreVersions/{ios['id']}/appStoreVersionLocalizations").get('data', []):
        src[l['attributes']['locale']] = l['attributes']
locs = api('GET', f'/v1/appStoreVersions/{vid}/appStoreVersionLocalizations').get('data', [])
if not locs:
    for loc in (src or {'ar-SA': {}}):
        r = api('POST', '/v1/appStoreVersionLocalizations', {'data': {'type': 'appStoreVersionLocalizations', 'attributes': {'locale': loc},
                'relationships': {'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': vid}}}}})
        if 'data' in r:
            locs.append(r['data'])
files = sorted(glob.glob(PICS))
for l in locs:
    lid, loc = l['id'], l['attributes']['locale']
    s = src.get(loc) or next(iter(src.values()), {})
    ok(api('PATCH', f'/v1/appStoreVersionLocalizations/{lid}', {'data': {'type': 'appStoreVersionLocalizations', 'id': lid, 'attributes': {
        'description': rd('tv_description.txt') if TV else (s.get('description') or rd('description.txt')),
        'keywords': s.get('keywords') or rd('keywords.txt'),
        'promotionalText': rd('tv_promo.txt') if TV else (s.get('promotionalText') or ''),
        'supportUrl': s.get('supportUrl') or SITE, 'marketingUrl': s.get('marketingUrl') or SITE,
        **({'whatsNew': s.get('whatsNew')} if s.get('whatsNew') and e.get('FIRST') != '1' else {})}}}), 'page texts ' + loc)
    if not files:
        print('FAILED: no Mac pictures')
        continue
    sets = api('GET', f'/v1/appStoreVersionLocalizations/{lid}/appScreenshotSets').get('data', [])
    st = next((x for x in sets if x['attributes']['screenshotDisplayType'] == KIND), None)
    if st:
        for sh in api('GET', f"/v1/appScreenshotSets/{st['id']}/appScreenshots").get('data', []):
            api('DELETE', f"/v1/appScreenshots/{sh['id']}")
    else:
        st = api('POST', '/v1/appScreenshotSets', {'data': {'type': 'appScreenshotSets', 'attributes': {'screenshotDisplayType': KIND},
                 'relationships': {'appStoreVersionLocalization': {'data': {'type': 'appStoreVersionLocalizations', 'id': lid}}}}}).get('data')
    if not st:
        print('FAILED: the pictures set')
        continue
    up = 0
    for f in files:
        blob = open(f, 'rb').read()
        r = api('POST', '/v1/appScreenshots', {'data': {'type': 'appScreenshots', 'attributes': {'fileName': os.path.basename(f), 'fileSize': len(blob)},
                'relationships': {'appScreenshotSet': {'data': {'type': 'appScreenshotSets', 'id': st['id']}}}}}).get('data')
        if not r:
            continue
        for op in r['attributes']['uploadOperations']:
            q = urllib.request.Request(op['url'], method=op['method'], data=blob[op['offset']:op['offset'] + op['length']],
                                       headers={h['name']: h['value'] for h in op['requestHeaders']})
            urllib.request.urlopen(q, timeout=180).read()
        c = api('PATCH', f"/v1/appScreenshots/{r['id']}", {'data': {'type': 'appScreenshots', 'id': r['id'],
                'attributes': {'uploaded': True, 'sourceFileChecksum': hashlib.md5(blob).hexdigest()}}})
        up += 'error' not in c
    print('done: pictures uploaded %d of %d' % (up, len(files)))

# the review contact and notes: the same as the iPhone version
attrs = {'demoAccountRequired': False}
od = {}
if ios:
    od = (api('GET', f"/v1/appStoreVersions/{ios['id']}/appStoreReviewDetail").get('data') or {}).get('attributes', {})
    attrs.update({k: od.get(k) for k in ('contactFirstName', 'contactLastName', 'contactPhone', 'contactEmail') if od.get(k)})
attrs['notes'] = ('This is the Apple TV version of the same app (universal purchase). It plays complete Quran recitations by well-known reciters '
                  '(public audio from mp3quran.net). Pick a reciter, then a surah. No account, no purchases.') if TV else (
    (od.get('notes') or '') + '\n\nThis is the macOS version of the same app (universal purchase). It runs on Intel and Apple silicon Macs.')
rdv = api('GET', f'/v1/appStoreVersions/{vid}/appStoreReviewDetail').get('data')
if rdv:
    ok(api('PATCH', f"/v1/appStoreReviewDetails/{rdv['id']}", {'data': {'type': 'appStoreReviewDetails', 'id': rdv['id'], 'attributes': attrs}}), 'review contact and notes')
else:
    ok(api('POST', '/v1/appStoreReviewDetails', {'data': {'type': 'appStoreReviewDetails', 'attributes': attrs,
       'relationships': {'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': vid}}}}}), 'review contact and notes')

if DO == 'submit':
    print('================ submit')
    if not build_ok:
        print('FAILED: not sent, the build is not attached')
        sys.exit(1)
    subs = api('GET', f'/v1/apps/{aid}/reviewSubmissions?filter[state]=READY_FOR_REVIEW,UNRESOLVED_ISSUES&filter[platform]={PLAT}&limit=5').get('data', [])
    sub = subs[0] if subs else api('POST', '/v1/reviewSubmissions', {'data': {'type': 'reviewSubmissions', 'attributes': {'platform': PLAT},
                                   'relationships': {'app': {'data': {'type': 'apps', 'id': aid}}}}}).get('data')
    if not sub:
        print('FAILED: the review request could not be opened')
        sys.exit(1)
    if not api('GET', f"/v1/reviewSubmissions/{sub['id']}/items").get('data'):
        it = api('POST', '/v1/reviewSubmissionItems', {'data': {'type': 'reviewSubmissionItems', 'relationships': {
            'reviewSubmission': {'data': {'type': 'reviewSubmissions', 'id': sub['id']}},
            'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': vid}}}}})
        if 'error' in it:
            print('FAILED: the version could not be added to the review request')
            sys.exit(1)
    r = api('PATCH', f"/v1/reviewSubmissions/{sub['id']}", {'data': {'type': 'reviewSubmissions', 'id': sub['id'], 'attributes': {'submitted': True}}})
    ok(r, 'SENT FOR REVIEW (' + PLAT + ')')
