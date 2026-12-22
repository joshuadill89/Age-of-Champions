# map-picker pictures and the title castle: <repo> ; made from the rendered sprites
import sys,os,json
from PIL import Image,ImageDraw,ImageFilter,ImageEnhance
G=sys.argv[1]; W,H=408,536; R=lambda f:Image.open(f).convert('RGBA')
T=dict(goblins=((132,186,58),(190,232,250),(120,190,235),'hall','goblin_boss','goblin',('oak1','pine1')),zombies=((92,112,78),(150,160,170),(70,82,104),'crypt','zombie_lord','zombie',('dead1','willow')),
 minotaurs=((226,170,98),(255,226,170),(240,160,96),'gate','minotaur_king','minotaur_warrior',('cactus','palm1')),lizardfolk=((58,132,60),(200,240,200),(70,160,150),'temple','croc_king','lizard_guard',('jungle1','jungle2')),dragons=((88,72,80),(255,150,70),(110,40,50),'lair','elder_dragon','kobold',('char1','char2')))
def strip(n):
    for d in('full4','full2','full3','full'):
        f=f'{d}/{n}_idle.png'
        if os.path.exists(f): i=R(f); return i.crop((0,0,i.height,i.height))
def fit(i,h): i=i.crop(i.getbbox()); return i.resize((round(i.width*h/i.height),h),Image.LANCZOS)
os.makedirs(G+'/assets/ui/maps',exist_ok=True)
for t,(g,s1,s0,base,boss,grunt,trees) in T.items():
    im=Image.new('RGBA',(W,H)); d=ImageDraw.Draw(im); hz=190
    for y in range(H):
        a,b,k=(s0,s1,y/hz) if y<hz else (tuple(int(c*.82) for c in g),g,min(1,(y-hz)/200))
        d.line((0,y,W,y),fill=tuple(int(a[i]+(b[i]-a[i])*k) for i in range(3))+(255,))
    for n,x,y,h in((trees[0],-40,250,170),(trees[1],290,262,180)): i=fit(R(f'env_all/{n}.png'),h); im.alpha_composite(i,(max(0,x),y-h),(max(0,-x),0))
    b=R(f'env_all/{base}.png'); b=b.crop(b.getbbox()); k=min(400/b.width,300/b.height); b=b.resize((int(b.width*k),int(b.height*k)),Image.LANCZOS); im.alpha_composite(b,((W-b.width)//2+8,max(0,330-b.height)))
    for n,h,x,y in((grunt,130,18,505),(boss,235,150,528)):
        i=strip(n)
        if i is None: print('missing',n); continue
        i=fit(i,h); im.alpha_composite(i,(min(x,max(0,W-i.width)),y-h))
    m=Image.new('L',(W*2,H*2),0); ImageDraw.Draw(m).rounded_rectangle((0,0,W*2-1,H*2-1),44,fill=255); im.putalpha(m.resize((W,H),Image.LANCZOS)); im.save(f'{G}/assets/ui/maps/{t}.png',optimize=True)
c=R('env_all/castle.png'); c=c.crop(c.getbbox()); c.thumbnail((720,640),Image.LANCZOS); c.save(G+'/assets/ui/title_castle.png',optimize=True); print(c.size)
o=Image.new('RGB',(5*(W+12),H),(240,220,170))
for i,t in enumerate(T): p=R(f'{G}/assets/ui/maps/{t}.png'); o.paste(p,(i*(W+12),0),p)
o.save('cards.png')
