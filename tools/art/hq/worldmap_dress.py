"""Puts bases and scenery (rendered sprites) on the campaign island. Usage: worldmap_dress.py <terrain.png> <sprite dir> [<sprite dir>...] <out.png>"""
import sys,json,random,math,os,numpy as np
from PIL import Image,ImageEnhance
T=Image.open(sys.argv[1]).convert('RGBA'); DIRS=sys.argv[2:-1]; OUT=sys.argv[-1]; K=T.width/1600; Z=np.load(sys.argv[1][:-4]+'.npz'); H=Z['H'].astype(float)
import re
src=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'worldmap.py')).read(); PTS=eval(re.search(r'^PTS=(.*)$',src,re.M)[1]); LANDS=eval(re.search(r'^LANDS=(.*)$',src,re.M)[1]); EXTRA=eval(re.search(r'^EXTRA=(.*)$',src,re.M)[1])
def h(x,y): return H[int((x+160)/2.6),int((y+190)/2.6)]
def spr(n):
    for d in DIRS:
        if os.path.exists(f'{d}/{n}.png'):
            i=Image.open(f'{d}/{n}.png').convert('RGBA'); j=f'{d}/{n}.json'; m=json.load(open(j)) if os.path.exists(j) else dict(ax=i.width*.46,ay=i.height*.80); return i,m
    raise SystemExit('missing '+n)
C={}
def put(n,x,y,w,flip=False,dim=1):
    """w: how wide the whole picture is, in screen px"""
    if n not in C: C[n]=spr(n)
    i,m=C[n]; k=w*K/i.width; q=i.resize((max(1,round(i.width*k)),max(1,round(i.height*k))),Image.LANCZOS); X=(x+160)*K-m['ax']*k; Y=(y-max(0,h(x,y))*61.6)*K-m['ay']*k
    T.alpha_composite(q,(max(0,round(X)),max(0,round(Y))))
items=[('castle',112,585,176),('hall',402,482,118),('hut',300,470,42),('hut',392,545,42),('crypt',300,225,128),('grave',172,262,44),('grave',232,350,44),('icekeep',610,205,140),('icehut',470,245,44),('icehut',428,335,42),('gate',668,560,128),('tent',560,480,46),('tent',560,625,44),('temple',895,520,128),('stilt',800,520,46),('stilt',905,600,46),('lair',1185,500,120),('eggs',1060,560,38),('eggs',1085,520,34),('citadel',972,232,168)]
B=[(x,y,w*.42) for n,x,y,w in items]
TR=dict(green=(('oak1',46),('oak2',42),('pine1',36),('pine2',40),('autumn',40),('bush1',20)),grave=(('dead1',36),('dead2',40),('willow',44),('tomb1',18),('tomb2',20),('dead1',32)),frost=(('spine1',44),('spine1',36),('spine1',30),('shards',28)),sun=(('cactus',28),('palm1',44),('cactus2',15),('redrock2',30),('cactus',24)),jungle=(('jungle1',54),('jungle2',50),('palm1',46),('fern1',20),('jungle1',46)),ember=(('char1',36),('char2',30),('obsid3',24),('obsid1',13),('char3',26)),void=(('voids',26),('dead1',34),('voids',18),('obsid3',26),('dead2',34)))
r=random.Random(7); seeds=[(v[0],k) for k,v in LANDS.items()]+EXTRA; got=[]; NUM=dict(green=46,grave=34,frost=26,sun=22,jungle=58,ember=30,void=20)
def spl(p,n=14):
    p=[p[0]]+p+[p[-1]]; o=[]
    for i in range(1,len(p)-2):
        for k in range(n): t=k/n; o.append(tuple(.5*((2*p[i][j])+(-p[i-1][j]+p[i+1][j])*t+(2*p[i-1][j]-5*p[i][j]+4*p[i+1][j]-p[i+2][j])*t*t+(-p[i-1][j]+3*p[i][j]-3*p[i+1][j]+p[i+2][j])*t**3) for j in(0,1)))
    return o
RD=spl(PTS); px=np.array(T.resize((1600,720)).crop((160,0,1440,720)).convert('RGB')).astype(int); cnt={k:0 for k in NUM}
for _ in range(9000):
    x=r.uniform(50,1235); y=r.uniform(80,665); k=min(seeds,key=lambda s:math.hypot(s[0][0]-x,(s[0][1]-y)*1.15))[1]
    if cnt[k]>=NUM[k]: continue
    if min(h(x+a,y+b) for a in(-24,0,24) for b in(-10,0,16))<.10 or max(abs(h(x+a,y)-h(x,y)) for a in(-14,14))>.14 or h(x,y)>.75: continue
    if min(math.hypot(a-x,(b-y)*1.3) for a,b in RD)<27 or min(math.hypot(a-x,b-y) for a,b in PTS)<48: continue
    if any(math.hypot(a-x,(b-y)*1.4)<c+6 for a,b,c in B) or any(math.hypot(a-x,(b-y)*1.5)<17 for a,b in got): continue
    if any(0<b-y<40 and abs(a-x)<30 and False for a,b in PTS): continue
    c=px[int(np.clip(y-h(x,y)*61.6,0,719)),int(x)]
    if (c[2]>c[0]+35 and k!='frost' and k!='void') or c[0]>240 and c[1]<190 and k=='ember' or (k=='void' and c[0]>150): continue
    n,w=r.choice(TR[k]); items.append((n,x,y,w*r.uniform(.88,1.12))); got.append((x,y)); cnt[k]+=1
print(cnt)
for i in sorted(items,key=lambda i:i[2]): put(*i)
im=ImageEnhance.Color(T.convert('RGB')).enhance(1.05); im.save(OUT)
# which land each pixel belongs to (for greying out the locked ones); 255 = sea. Mountains cover what is behind them.
ids=list(LANDS); gx,gy=np.meshgrid(np.arange(-160,1441,2.6)[:H.shape[0]],np.arange(-190,900,2.6)[:H.shape[1]],indexing='ij'); wx=gx+8*np.sin(gy/23.); wy=gy+8*np.sin(gx/27.)
d=np.stack([np.min([np.hypot(wx-s[0][0],(wy-s[0][1])*1.15) for s in seeds if s[1]==k],0) for k in ids]).argmin(0); M=np.full((721,1610),255,np.uint8)
for j in range(H.shape[1]):
    ok=(H[:,j]>.012); X=(gx[ok,j]+160).astype(int); top=np.clip(gy[ok,j]-H[ok,j]*61.6,0,720).astype(int); bot=np.clip(gy[ok,j]+3,0,720).astype(int); v=(d[ok,j]*32+16).astype(np.uint8)
    for a,t,b,q in zip(X,top,bot,v): M[t:b,a:a+4]=q
Image.fromarray(M[:720,:1600]).save(OUT[:-4]+'_lands.png')
