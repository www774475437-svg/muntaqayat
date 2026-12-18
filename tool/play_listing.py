"""The Google Play page: its title, short and full descriptions (store/play/*.txt) and, when there
are any, its phone pictures (store/play/screenshots/*.png). SHOW=1 only prints what is there now."""
import glob, json, os, sys, urllib.request

PKG, TOKEN = os.environ['PKG'], os.environ['TOKEN']
A = f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PKG}'
UP = f'https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{PKG}'


def call(method, url, body=None, ctype='application/json'):
    data = body if isinstance(body, (bytes, type(None))) else json.dumps(body).encode()
    r = urllib.request.Request(url, data=data, method=method, headers={'Authorization': 'Bearer ' + TOKEN, 'Content-Type': ctype})
    try:
        with urllib.request.urlopen(r) as f:
            t = f.read()
            return json.loads(t) if t else {}
    except urllib.error.HTTPError as e:
        print('ERROR', method, url.split('/edits/')[-1][:60], e.code, e.read().decode()[:400])
        return None


edit = call('POST', A + '/edits')['id']
ls = call('GET', f'{A}/edits/{edit}/listings') or {}
langs = [x['language'] for x in ls.get('listings', [])]
for x in ls.get('listings', []):
    print('NOW', x['language'], '|', x.get('title'), '|', x.get('shortDescription'), '|', len(x.get('fullDescription', '')), 'chars')
if os.environ.get('SHOW') == '1' or not langs:
    sys.exit(0)
read = lambda n: open(f'store/play/{n}.txt', encoding='utf-8').read().strip()
ok = True
for lang in langs:
    r = call('PUT', f'{A}/edits/{edit}/listings/{lang}', {'language': lang, 'title': read('title'), 'shortDescription': read('short'), 'fullDescription': read('full')})
    ok = ok and r is not None
    pics = sorted(glob.glob('store/play/screenshots/*.png'))
    if pics:
        call('DELETE', f'{A}/edits/{edit}/listings/{lang}/phoneScreenshots')
        for p in pics[:8]:
            r = call('POST', f'{UP}/edits/{edit}/listings/{lang}/phoneScreenshots?uploadType=media', open(p, 'rb').read(), 'image/png')
            ok = ok and r is not None
            print('picture', os.path.basename(p), 'ok' if r else 'FAILED')
if not ok:
    sys.exit('not saved: something was refused')
c = call('POST', f'{A}/edits/{edit}:commit')
print('SAVED' if c else 'NOT SAVED')
sys.exit(0 if c else 1)
