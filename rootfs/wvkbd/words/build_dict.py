import sys,re,bz2,subprocess,collections,math
dl,out=sys.argv[1],sys.argv[2]
ok=re.compile(r'^[a-záéíóúüñ]+$')
freq={}
for l in open(dl+'/freq/es_full.txt',encoding='utf-8'):
    w,c=l.split(); c=int(c)
    if c<8: break
    if ok.match(w) and len(w)<=24: freq[w]=c
dic=dl+'/hun/usr/share/hunspell/es_ES'
def good(ws):
    # -G prints the correct words
    r=subprocess.run(['hunspell','-i','utf-8','-d',dic,'-G'],input='\n'.join(ws)+'\n',capture_output=True,text=True,env={'LC_ALL':'C.UTF-8','PATH':'/usr/bin'})
    return set(r.stdout.split())
g=good(freq)
rest=[w for w in freq if w not in g and freq[w]>=150]
G=good([w.capitalize() for w in rest])
words={w:freq[w] for w in freq if w in g and (len(w)>1 or w in 'aeouy')}
names={w.capitalize():freq[w] for w in rest if w.capitalize() in G}
print(len(freq),len(words),len(names),file=sys.stderr)
# Tatoeba: followers
tok=re.compile(r"[a-záéíóúüñ]+|[^\sa-záéíóúüñ]",re.I)
low={n.lower():n for n in names}
big=collections.defaultdict(collections.Counter)
start=collections.Counter()
for l in bz2.open(dl+'/tato/spa.tsv.bz2','rt',encoding='utf-8'):
    prev=None
    s=l.rstrip('\n').split('\t')[2]
    first=True
    for t in tok.findall(s):
        w=t.lower()
        if w in words: cur=w
        elif w in low: cur=low[w]
        else: cur=None
        if cur and prev: big[prev][cur]+=1
        prev=cur
with open(out+'/es.words','w',encoding='utf-8') as f:
    al=sorted([*words.items(),*names.items()],key=lambda x:-x[1])[:120000]
    for w,c in al: f.write(f'{w} {c}\n')
n=0
keep={w for w,_ in al}
with open(out+'/es.next','w',encoding='utf-8') as f:
    for p in sorted(big):
        if p not in keep: continue
        if p in('Tom','Mary','María'): pass
        L=[(w,c) for w,c in big[p].most_common(12) if c>=3 and w in keep and w not in('Tom','Mary')][:8]
        if L: f.write(p+' '+' '.join(w for w,_ in L)+'\n'); n+=1
print(len(al),n,file=sys.stderr)
