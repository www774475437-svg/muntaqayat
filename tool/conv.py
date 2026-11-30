import sys,re,json;sys.path.insert(0,'/tmp/kfx')
from ion import load
ents=load(sys.argv[1])
content={};story={};sect={};order=None
for eid,et,v in ents:
    v=v[0]
    if isinstance(v,dict) and '@' in v: v=v['v']
    if et==145: content[v['$4']]=v['$146']
    if et==259: story[v['$176']]=v
    if et==260: sect[v['$174']]=v
    if et==538: order=v['$169'][0]['$170']
HEAD={958,959,1007,1013,986,1004,1005,1057,1065,991,990,993,1037}
NOTE={1000,1014,1040}
Z=re.compile('[​‌‎‏‪-‮﻿]')
def clean(t): return re.sub(r'\s+',' ',Z.sub('',t.replace('\n',' '))).strip()
def text_of(n):
    t=content[n['$145']['$4']][n['$145']['$403']]
    refs=sorted([s for s in n.get('$142',[]) if s.get('$144',9)<=2 and re.fullmatch('[٠-٩]+',t[s['$143']:s['$143']+s['$144']]) and s['$143']>0 and t[s['$143']-1] not in ' (٠١٢٣٤٥٦٧٨٩'],key=lambda s:-s['$143'])
    for s in refs:
        a=s['$143'];b=a+s['$144'];t=t[:a]+' ['+t[a:b]+']'+t[b:]
    return t
def cell_text(n):
    out=[]
    def w(x):
        if '$145' in x and isinstance(x['$145'],dict): out.append(clean(text_of(x)))
        for c in x.get('$146',[]):
            if isinstance(c,dict): w(c)
    w(n);return ' '.join(o for o in out if o)
def walk(n,out):
    ty=n.get('$159')
    if ty==278:
        rows=[]
        def rw(x):
            if x.get('$159')==279:
                rows.append([cell_text(c) for c in x.get('$146',[]) if isinstance(c,dict)])
            else:
                for c in x.get('$146',[]):
                    if isinstance(c,dict): rw(c)
        rw(n)
        rows=[r for r in rows if any(r)]
        if rows: out.append(['t',rows])
        return
    if '$145' in n and isinstance(n['$145'],dict):
        st=n.get('$157')
        raw=content[n['$145']['$4']][n['$145']['$403']]
        hem=[s for s in n.get('$142',[]) if s.get('$157')==1019]
        if len(hem)>=2:
            parts=[clean(raw[s['$143']:s['$143']+s['$144']]) for s in hem]
            out.append(['v',parts[0],' '.join(parts[1:]),st])
        else:
            t=clean(text_of(n))
            if t: out.append(['h' if st in HEAD else 'p',t,st])
    for c in n.get('$146',[]):
        if isinstance(c,dict): walk(c,out)
secs={}
for s in order:
    out=[]
    for tpl in sect[s]['$141']:
        st=story.get(tpl.get('$176'))
        if st: walk(st,out)
    secs[s]=out
T=re.compile('[\u064b-\u0652\u0640]')
def split_notes(bl):
    for i,b in enumerate(bl):
        if b[0]=='p' and ((b[-1] in NOTE and re.match('^[١-٩]',b[1])) or b[1].startswith('١ ')):
            body,nb=bl[:i],bl[i:];break
    else: return bl,{}
    notes={};cur=None
    for b in nb:
        m=re.match('^([٠-٩]+) (.*)$',b[1]) if b[0] in('p','h') else None
        if m and (not notes or int(m.group(1))==int(cur)+1):
            cur=m.group(1);notes[cur]=[['p',m.group(2)]]
        elif cur: notes[cur].append(b[:3] if b[0]=='v' else b[:2])
    return body,notes
def strip(b): return b[:3] if b[0]=='v' else b[:2]
def mkunit(title,blocks,notes,traw=''):
    refs=re.findall(r'\[([٠-٩]+)\]',traw)
    for b in blocks:
        for x in ([b[1]] if b[0] in('p','h') else []):
            refs+=re.findall(r'\[([٠-٩]+)\]',x)
    u={'t':title,'b':[strip(b) for b in blocks]}
    nn=[[r]+notes[r] for r in dict.fromkeys(refs) if r in notes]
    if nn: u['n']=nn
    return u
def notitle(t): return re.sub(r'\s*\[[٠-٩]+\]','',t).strip()
def split_units(bl,rx,notes,first=None):
    units=[];cur=None;pre=[]
    for b in bl:
        if b[0] in('h','p') and re.match(rx,b[1]):
            if cur: units.append(cur)
            cur=[re.sub(r'^\(\S+\)\s*','',notitle(b[1])),[],b[1]]
        elif cur: cur[1].append(b)
        else: pre.append(b)
    if cur: units.append(cur)
    res=[mkunit(t,b,notes,r) for t,b,r in units]
    have={n[0] for u in res for n in u.get('n',[])}
    last=0
    for k in notes:
        if k in have:
            last=[i for i,u in enumerate(res) if any(n[0]==k for n in u.get('n',[]))][0];continue
        rx2=re.compile('[^ (٠-٩\\[]'+k+'(?![٠-٩])')
        idx=None
        nt=T.sub('',notes[k][0][1])
        for i in range(len(res)):
            mm=re.match(r'^البحر \S+ ?\S*: (\S+)',T.sub('',res[i]['t']))
            if mm and ('بحر '+mm.group(1)) in nt: idx=i;break
        for i in ([] if idx is not None else range(last,len(res))):
            if rx2.search(json.dumps(res[i]['b'],ensure_ascii=False)): idx=i;break
        if idx is None: idx=last
        res[idx].setdefault('n',[]).append([k]+notes[k]);res[idx]['n'].sort(key=lambda n:int(n[0]));last=idx
    if first and any(b[0]!='h' for b in pre): res.insert(0,mkunit(first,[b for b in pre if not(b[0]=='h' and b[-1] in(958,959))],notes))
    return res
def whole(s,title=None):
    body,notes=split_notes(secs[s])
    hs=[b[1] for b in body if b[0]=='h' and b[-1] in(958,959,1007)]
    t=title or (hs[1] if len(hs)>1 else hs[0])
    body=[b for b in body if not(b[0]=='h' and b[-1] in(958,959,1007))]
    return mkunit(notitle(t),body,notes)
# drop the example the author himself labels forbidden
b843=secs[843]
i=[k for k,b in enumerate(b843) if b[0]=='p' and 'كقول أبي نواس' in b[1]][0]
print('DROP',b843[i:i+3])
del b843[i:i+3]
groups=[]
groups.append({'t':'مدخل','units':[whole(873),whole(843,'تعريف علم العروض')]})
body,notes=split_notes(secs[845])
groups.append({'t':'مقدمات علم العروض','units':split_units(body,r'^\(\S+\) المقدمة',notes)})
body,notes=split_notes(secs[875])
us=split_units(body,r'^\(\S+\) (البحر |خاتمة)|^أسئلة على بحور الشعر المتقدمة',notes,first='تمهيد')
groups.append({'t':'البحور الستة عشر','units':us})
groups.append({'t':'علم القافية','units':[whole(847,'تعريف القافية')]+[whole(s) for s in(849,851,853,855,857,859)]+[whole(861)]})
groups.append({'t':'فنون الشعر','units':[whole(863,'تمهيد')]+[whole(s) for s in(865,867,869)]})
# bahr keys from the closing chapter
kh=[u for u in us if u['t']=='خاتمة'][0]
kb=kh['b'];st=[k for k,b in enumerate(kb) if b[0]=='p' and 'صفي' in b[1]][0]
keys=[];cur=None
for b in kb[st+1:]:
    if b[0]=='h': cur={'name':b[1],'d':[]};keys.append(cur)
    elif cur is not None:
        if b[0]=='v' and 'k' not in cur: cur['k']=[b[1],b[2]]
        elif b[0]=='p': cur['d'].append(b[1])
print(len(keys),[k['name'] for k in keys])
T=re.compile('[ً-ْـ]')
bi=0
for u in us:
    m=re.match(r'^البحر (\S+ ?\S*): (.+)$',u['t'])
    if m:
        k=keys[bi];bi+=1
        u['bahr']={'i':bi,'name':m.group(2),'key':k.get('k'),'sum':' '.join(k['d'])}
        fv=[b for b in u['b'] if b[0]=='v'][0]
        u['bahr']['w']=[fv[1],fv[2]]
        assert T.sub('',k['name'])[:4]==T.sub('',m.group(2))[:4],(k['name'],m.group(2))
kh['t']='نظم أوزان البحور'
data={'title':'ميزان الذهب في صناعة شعر العرب','author':'السيد أحمد الهاشمي','groups':groups}
json.dump(data,open('/tmp/kfx/arud.json','w'),ensure_ascii=False,separators=(',',':'))
for g in groups:
    print('#',g['t'])
    for u in g['units']: print('   ',u['t'],len(u['b']),len(u.get('n',[])),u.get('bahr',{}).get('w'))
import os;print(os.path.getsize('/tmp/kfx/arud.json'))
PAT={'مفاعيلن':('مَفَاعِيلُنْ','//o/o/o'),'مفاعلتن':('مُفَاعَلَتُنْ','//o///o'),'فاعلاتن':('فَاعِلَاتُنْ','/o//o/o'),'مستفعلن':('مُسْتَفْعِلُنْ','/o/o//o'),'متفاعلن':('مُتَفَاعِلُنْ','///o//o'),'مفعولات':('مَفْعُولَاتُ','/o/o/o/'),'مفتعلن':('مُفْتَعِلُنْ','/o///o'),'فعولن':('فَعُولُنْ','//o/o'),'فاعلن':('فَاعِلُنْ','/o//o')}
for u in us:
    if 'bahr' in u:
        s=T.sub('',u['bahr']['w'][0]).replace(' ','');f=[]
        while s:
            for k in sorted(PAT,key=len,reverse=True):
                if s.startswith(k): f.append(list(PAT[k]));s=s[len(k):];break
            else: raise Exception(s)
        u['bahr']['f']=f;del u['bahr']['w']
        print(u['bahr']['name'],[x[0] for x in f])
json.dump(data,open('/home/claude/muntaqayat/assets/data/arud.json','w'),ensure_ascii=False,separators=(',',':'))
