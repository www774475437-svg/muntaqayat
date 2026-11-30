import struct,sys,json
class Sym(int): pass
def varuint(d,p):
    v=0
    while True:
        b=d[p];p+=1;v=(v<<7)|(b&0x7f)
        if b&0x80:return v,p
def parse(d,p,end):
    out=[]
    while p<end:
        v,p=val(d,p); 
        if v is not PAD: out.append(v)
    return out
PAD=object()
def val(d,p):
    td=d[p];p+=1;t=td>>4;l=td&15
    if t==1: return (l==1),p
    if l==15: return None,p
    if t==13 and l==1: l,p=varuint(d,p)
    elif l==14: l,p=varuint(d,p)
    e=p+l
    if t==0: return PAD,e
    if t==2: return int.from_bytes(d[p:e],'big'),e
    if t==3: return -int.from_bytes(d[p:e],'big'),e
    if t==4: return (struct.unpack('>d',d[p:e])[0] if l==8 else (struct.unpack('>f',d[p:e])[0] if l==4 else 0.0)),e
    if t in(5,6): return ('dec',d[p:e].hex()),e
    if t==7: return Sym(int.from_bytes(d[p:e],'big')),e
    if t==8: return d[p:e].decode('utf-8'),e
    if t in(9,10): return ('blob',l),e
    if t in(11,12): return parse(d,p,e),e
    if t==13:
        o={}
        while p<e:
            k,p=varuint(d,p); v,p=val(d,p)
            if v is not PAD: o['$%d'%k]=v
        return o,e
    if t==14:
        al,p=varuint(d,p); ae=p+al; an=[]
        while p<ae:
            a,p=varuint(d,p); an.append(a)
        v,p=val(d,p)
        return {'@':an,'v':v},e
    raise Exception('t%d'%t)
def load(path):
    d=open(path,'rb').read()
    assert d[:4]==b'CONT'
    ver,hl,cio,cil=struct.unpack('<HIII',d[4:18])
    ci=parse(d,cio+4 if d[cio:cio+4]==b'\xe0\x01\x00\xea' else cio,cio+cil)[0]
    if '@' in ci: ci=ci['v']
    ito,itl=ci['$413'],ci['$414']
    ents=[]
    for i in range(itl//24):
        eid,et,off,ln=struct.unpack('<IIQQ',d[ito+24*i:ito+24*i+24])
        s=hl+off
        assert d[s:s+4]==b'ENTY',d[s:s+4]
        ev,ehl=struct.unpack('<HI',d[s+4:s+10])
        body=d[s+ehl:s+ln]
        if body[:4]==b'\xe0\x01\x00\xea':
            try: v=parse(body,4,len(body))
            except Exception as ex: v=('ERR',str(ex))
        else: v=('raw',len(body))
        ents.append((eid,et,v))
    return ents
if __name__=='__main__':
    ents=load(sys.argv[1])
    from collections import Counter
    print(Counter(e[1] for e in ents))
    for eid,et,v in ents:
        if et in (259,260,538,145):
            s=json.dumps(v,ensure_ascii=False)
            print(et,eid,s[:700]); 
