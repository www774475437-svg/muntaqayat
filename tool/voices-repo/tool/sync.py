"""Copies accepted readers' recitations from the app's database into v/<id>/<n>.m4a.

The app keeps a recitation in `voices/{id}` (one sound, and where each verse starts in it) until it is accepted. Records
that are accepted («approved») and not yet settled («stored» false) are readable without an
account; this script writes the sound to v/<id>/all.m4a and lists the recitation in index.json, which the
app reads instead of the database. A recitation the developer later removes («removed») is cleared.
"""
import base64
import json
import os
import re
import shutil
import urllib.request

PROJECT = 'muntaqayat'
KEY = 'AIzaSyDGy7PPhEtyp5J5PNn9f2waBwEblfD1Ntg'  # the app's public web key (not a secret)
URL = f'https://firestore.googleapis.com/v1/projects/{PROJECT}/databases/(default)/documents:runQuery?key={KEY}'
SAFE = re.compile(r'^[A-Za-z0-9_-]{6,120}$')
MAX = 1_000_000


def waiting(status):
    filters = [{'fieldFilter': {'field': {'fieldPath': 'status'}, 'op': 'EQUAL', 'value': {'stringValue': status}}}]
    if status == 'approved':
        filters.append({'fieldFilter': {'field': {'fieldPath': 'stored'}, 'op': 'EQUAL', 'value': {'booleanValue': False}}})
    q = {'structuredQuery': {'from': [{'collectionId': 'voices'}], 'where': {'compositeFilter': {'op': 'AND', 'filters': filters}}, 'limit': 50}}
    req = urllib.request.Request(URL, data=json.dumps(q).encode(), headers={'content-type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=90) as r:
            rows = json.load(r)
    except Exception as e:  # the database refused or was unreachable: nothing to do this round
        print('could not read', status, '-', e)
        return []
    return [row['document'] for row in rows if row.get('document')]


def text(f, k):
    return f.get(k, {}).get('stringValue', '')


def main():
    os.makedirs('v', exist_ok=True)
    try:
        items = json.load(open('index.json'))['items']
    except Exception:
        items = []
    by = {x['id']: x for x in items}
    for doc in waiting('approved'):
        vid = doc['name'].rsplit('/', 1)[-1]
        f = doc.get('fields', {})
        parts = [p.get('bytesValue') for p in f.get('parts', {}).get('arrayValue', {}).get('values', [])]
        if not SAFE.match(vid) or not parts or not all(parts):
            continue
        try:
            raw = [base64.b64decode(p) for p in parts]
        except Exception:
            continue
        # m4a files only (an «ftyp» box at the start), and not more than the app allows
        if sum(map(len, raw)) > MAX or any(b[4:8] != b'ftyp' for b in raw):
            continue
        d = f'v/{vid}'
        shutil.rmtree(d, ignore_errors=True)
        os.makedirs(d)
        open(f'{d}/all.m4a', 'wb').write(raw[0])
        nums = lambda k: [int(x.get('integerValue', 0)) for x in f.get(k, {}).get('arrayValue', {}).get('values', [])]
        by[vid] = {'id': vid, 'key': text(f, 'key')[:80], 'title': text(f, 'title')[:200], 'poet': text(f, 'poet')[:120], 'name': text(f, 'name')[:80],
                   't': nums('t')[:400], 'dur': int(f.get('dur', {}).get('integerValue', 0))}
        print('added', d)
    for doc in waiting('removed'):
        vid = doc['name'].rsplit('/', 1)[-1]
        if SAFE.match(vid) and vid in by:
            shutil.rmtree(f'v/{vid}', ignore_errors=True)
            del by[vid]
            print('removed', vid)
    out = json.dumps({'items': [by[k] for k in sorted(by) if os.path.isdir(f'v/{k}')]}, ensure_ascii=False, separators=(',', ':'))
    if not os.path.exists('index.json') or open('index.json', encoding='utf8').read() != out:
        open('index.json', 'w', encoding='utf8').write(out)


if __name__ == '__main__':
    main()
