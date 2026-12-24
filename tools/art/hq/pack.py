"""Packs the finished renders into the game: one trimmed sheet per character and two atlases (map, buildings), so the
game draws few pixels and can batch. Usage: pack.py <game dir> <dir with the env renders> <dir with the unit strips>"""
import json,os,sys,glob; from PIL import Image; import numpy as np
G,ENV,UN=sys.argv[1:4]; K=.75; F=320; PAD=8
BLD=set('castle house hall hut farm lumber_mill granary mine guard_tower barracks archery_range wizards_tower thieves_den grove sanctum'.split())
def shrink(im,s):
    a=np.asarray(im.convert('RGBA')).astype('f4'); a[...,:3]*=a[...,3:]/255; w,h=max(1,round(im.width*s)),max(1,round(im.height*s))
    ch=[Image.fromarray(a[...,i],'F').resize((w,h),Image.LANCZOS) for i in range(4)]; b=np.stack([np.asarray(c) for c in ch],-1); al=np.clip(b[...,3:],0,255); b[...,:3]=np.where(al>0,b[...,:3]*255/np.maximum(al,1e-3),0); b[...,3:]=al; return Image.fromarray(np.clip(b+.5,0,255).astype('uint8'))
def shelf(items,W):  # items: (key,w,h) -> positions, height
    x=y=PAD; row=0; pos={}
    for k,w,h in sorted(items,key=lambda t:-t[2]):
        if x+w+PAD>W: x=PAD; y+=row+PAD; row=0
        pos[k]=(x,y); x+=w+PAD; row=max(row,h)
    return pos,(y+row+PAD+3)//4*4
os.makedirs(f'{G}/assets/sprites/hq',exist_ok=True)
def old(p): return json.load(open(p)) if os.path.exists(p) else {}
meta=old(f'{G}/assets/sprites/hq/meta.json')  # what isn't in the given dirs stays as it is; a sheet is only rewritten as a whole
THEME=dict(zombies='crypt grave tomb1 tomb2 dead1 dead2 willow',minotaurs='gate tent cactus cactus2 palm2 redrock1 redrock2',lizardfolk='temple stilt jungle1 jungle2 fern1 fern2 mossrock',dragons='lair eggs char1 char2 char3 obsid1 obsid2 obsid3',frostborn='icekeep icehut spine1 spine2 shards',shadow='citadel shrine voids vtree1 vtree2',cage='cage cage_back')
THEME={n:'map_'+t for t,v in THEME.items() for n in v.split()}  # each new map has its own sheet, so only the map being played is loaded
SHEETS=[('map',lambda n:n not in BLD and n not in THEME),('buildings',lambda n:n in BLD)]+[(t,lambda n,t=t:THEME.get(n)==t) for t in sorted(set(THEME.values()))]
for sheet,sel in SHEETS:
    ims={}
    for j in sorted(glob.glob(f'{ENV}/*.json')):
        n=os.path.basename(j)[:-5]
        if not sel(n): continue
        m=json.load(open(j)); im=shrink(Image.open(j[:-5]+'.png'),K); bb=im.getchannel('A').point(lambda v:255 if v>3 else 0).getbbox(); ims[n]=im.crop(bb); meta[n]=dict(ax=m['ax']*K-bb[0],ay=m['ay']*K-bb[1],w=ims[n].width,h=ims[n].height,ppu=m['ppu']*K,sheet=sheet)
    if not ims: continue
    W=2048 if sum(i.width*i.height for i in ims.values())>5e5 else 1024; pos,H=shelf([(n,i.width,i.height) for n,i in ims.items()],W); o=Image.new('RGBA',(W,H))
    for n,i in ims.items(): o.paste(i,pos[n]); meta[n]['x'],meta[n]['y']=pos[n]
    o.save(f'{G}/assets/sprites/hq/{sheet}.png'); print(sheet,o.size,len(ims))
json.dump(meta,open(f'{G}/assets/sprites/hq/meta.json','w'),indent=0,sort_keys=True)
f2=round(F*K); cells=old(f'{G}/assets/sprites/units/hq/cells.json')
for n in sorted({os.path.basename(p).rsplit('_',1)[0] for p in glob.glob(f'{UN}/[a-z]*_*.png')}):
    fr={}; 
    for p in sorted(glob.glob(f'{UN}/{n}_*.png')):
        a=os.path.basename(p)[len(n)+1:-4]
        if '_' in a: continue
        im=Image.open(p).convert('RGBA'); c=im.width//F; L=[shrink(im.crop((i*F,0,i*F+F,F)),K) for i in range(c)]
        al=np.max([np.asarray(x)[...,3] for x in L],0)>3; ys,xs=np.where(al); bb=(max(0,xs.min()-1),max(0,ys.min()-1),min(f2,xs.max()+2),min(f2,ys.max()+2)); fr[a]=(L,tuple(int(v) for v in bb))
    W=2048; items=[((a,i),b[2]-b[0],b[3]-b[1]) for a,(L,b) in fr.items() for i in range(len(L))]
    pos,H=shelf(items,W); o=Image.new('RGBA',(W,H)); cells[n]={}
    for a,(L,b) in fr.items():
        for i,x in enumerate(L): o.paste(x.crop(b),pos[(a,i)])
        cells[n][a]=dict(frames=len(L),size=[b[2]-b[0],b[3]-b[1]],at=[b[0],b[1]],cells=[pos[(a,i)] for i in range(len(L))])
    os.makedirs(f'{G}/assets/sprites/units/hq',exist_ok=True); o.save(f'{G}/assets/sprites/units/hq/{n}.png'); print(n,o.size)
json.dump(cells,open(f'{G}/assets/sprites/units/hq/cells.json','w'),separators=(',',':'))
