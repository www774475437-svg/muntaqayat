"""Copies accepted profile backgrounds from the app's database into bg/.

The app keeps a picture as text in `backgrounds/{uid}` until it is accepted. Records that are
accepted («approved») or removed («removed») and not yet settled («stored» false) are readable
without an account; this script writes each accepted one to bg/{uid}_{v}.jpg, clears the older
files of the same account, and clears every file of a removed one. The app then drops its own copy.
"""
import base64
import glob
import json
import os
import re
import urllib.request

PROJECT = 'muntaqayat'
KEY = 'AIzaSyDGy7PPhEtyp5J5PNn9f2waBwEblfD1Ntg'  # the app's public web key (not a secret)
URL = f'https://firestore.googleapis.com/v1/projects/{PROJECT}/databases/(default)/documents:runQuery?key={KEY}'
SAFE = re.compile(r'^[A-Za-z0-9_-]{6,64}$')
MAX = 1_000_000


def waiting(status):
    q = {
        'structuredQuery': {
            'from': [{'collectionId': 'backgrounds'}],
            'where': {
                'compositeFilter': {
                    'op': 'AND',
                    'filters': [
                        {'fieldFilter': {'field': {'fieldPath': 'status'}, 'op': 'EQUAL', 'value': {'stringValue': status}}},
                        {'fieldFilter': {'field': {'fieldPath': 'stored'}, 'op': 'EQUAL', 'value': {'booleanValue': False}}},
                    ],
                }
            },
            'limit': 200,
        }
    }
    req = urllib.request.Request(URL, data=json.dumps(q).encode(), headers={'content-type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            rows = json.load(r)
    except Exception as e:  # the database refused or was unreachable: nothing to do this round
        print('could not read', status, '-', e)
        return []
    out = []
    for row in rows:
        doc = row.get('document')
        if not doc:
            continue
        f = doc.get('fields', {})
        out.append({
            'uid': doc['name'].rsplit('/', 1)[-1],
            'v': f.get('v', {}).get('integerValue'),
            'data': f.get('data', {}).get('stringValue'),
        })
    return out


def is_image(b):
    return b[:3] == b'\xff\xd8\xff'


def main():
    os.makedirs('bg', exist_ok=True)
    for d in waiting('approved'):
        uid, v, data = d['uid'], d['v'], d['data']
        if not SAFE.match(uid) or not v or not str(v).isdigit() or not data:
            continue
        target = f'bg/{uid}_{v}.jpg'
        if not os.path.exists(target):
            try:
                raw = base64.b64decode(data, validate=True)
            except Exception:
                continue
            if len(raw) > MAX or not is_image(raw):
                continue
            with open(target, 'wb') as f:
                f.write(raw)
            print('added', target)
        for old in glob.glob(f'bg/{uid}_*.jpg'):
            if old != target:
                os.remove(old)
                print('cleared', old)
    for d in waiting('removed'):
        uid = d['uid']
        if not SAFE.match(uid):
            continue
        for old in glob.glob(f'bg/{uid}_*.jpg'):
            os.remove(old)
            print('removed', old)
    # The list the app reads (no database read needed): account → number of its picture.
    index = {}
    for path in sorted(glob.glob('bg/*.jpg')):
        m = re.match(r'^bg/([A-Za-z0-9_-]{6,64})_([0-9]+)\.jpg$', path)
        if m:
            index[m.group(1)] = int(m.group(2))
    text = json.dumps(index, separators=(',', ':'), sort_keys=True)
    if not os.path.exists('bg/index.json') or open('bg/index.json').read() != text:
        with open('bg/index.json', 'w') as f:
            f.write(text)


if __name__ == '__main__':
    main()
