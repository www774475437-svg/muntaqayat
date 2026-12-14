"""The Mac version in App Store Connect: installer certificate, App ID platform, macOS version of the app."""
import base64, json, os, sys, time, urllib.request, urllib.error
import jwt

e = os.environ
tok = jwt.encode({'iss': e['ASC_ISSUER_ID'], 'iat': int(time.time()), 'exp': int(time.time()) + 1100, 'aud': 'appstoreconnect-v1'},
                 e['ASC_KEY_P8'], algorithm='ES256', headers={'kid': e['ASC_KEY_ID'], 'typ': 'JWT'})
BID = e.get('BID', 'com.muntaqayat.muntaqayat')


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


cmd = sys.argv[1]
if cmd == 'cert':
    # the certificate that signs the installer package (.pkg) sent to the Mac App Store
    csr = open(sys.argv[2]).read()
    r = api('POST', '/v1/certificates', {'data': {'type': 'certificates', 'attributes': {'certificateType': 'MAC_INSTALLER_DISTRIBUTION', 'csrContent': csr}}})
    open(sys.argv[3], 'wb').write(base64.b64decode(r['data']['attributes']['certificateContent']))
    print('certificate', r['data']['id'])
elif cmd == 'probe':
    for b in api('GET', f'/v1/bundleIds?filter[identifier]={BID}').get('data', []):
        print('bundle id', b['attributes']['identifier'], 'platform', b['attributes']['platform'])
    for c in api('GET', '/v1/certificates?limit=50').get('data', []):
        a = c['attributes']
        print('cert', a['certificateType'], a.get('displayName'), a.get('expirationDate'))
    app = api('GET', f'/v1/apps?filter[bundleId]={BID}')['data'][0]
    aid = app['id']
    vs = api('GET', f'/v1/apps/{aid}/appStoreVersions?limit=20').get('data', [])
    for v in vs:
        a = v['attributes']
        print('version', a['platform'], a['versionString'], a.get('appStoreState'))
    plat = e.get('PLAT', 'MAC_OS')
    OPEN = ('PREPARE_FOR_SUBMISSION', 'REJECTED', 'METADATA_REJECTED', 'DEVELOPER_REJECTED', 'INVALID_BINARY', 'WAITING_FOR_REVIEW', 'IN_REVIEW')
    if not any(v['attributes']['platform'] == plat and (v['attributes'].get('appStoreState') or '') in OPEN for v in vs):
        r = api('POST', '/v1/appStoreVersions', {'data': {'type': 'appStoreVersions',
              'attributes': {'platform': plat, 'versionString': e.get('MAC_VER', '1.7.13')},
              'relationships': {'app': {'data': {'type': 'apps', 'id': aid}}}}})
        print(plat + ' version made:', r.get('data', {}).get('id'))
