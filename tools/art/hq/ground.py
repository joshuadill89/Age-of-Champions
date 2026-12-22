import numpy as np, math, random
from PIL import Image, ImageDraw, ImageFilter
rng=np.random.default_rng(3); random.seed(3)
def tn(n,f,p=1.6):
    k=np.fft.fftfreq(n)*n; r=np.hypot(*np.meshgrid(k,k)); h=np.fft.fft2(rng.normal(size=(n,n)))*np.exp(-((r/f)**2)); x=np.real(np.fft.ifft2(h)); x-=x.mean(); return np.clip(.5+x/x.std()*.2,0,1)
n=1024; a=tn(n,4); b=tn(n,13); c=tn(n,40)
lo=np.array([96,170,44.]); mid=np.array([125,194,52.]); hi=np.array([158,214,66.])
v=np.clip(.45*a+.35*b+.2*c,0,1)[...,None]; v=np.clip((v-.32)/.36,0,1); col=np.where(v<.5,lo+(mid-lo)*v*2,mid+(hi-mid)*(v*2-1))
im=Image.fromarray(col.astype('uint8')); S=2; big=im.resize((n*S,n*S),Image.BICUBIC).convert('RGBA'); L=Image.new('RGBA',big.size,(0,0,0,0)); d=ImageDraw.Draw(L)
def blade(x,y,h,w,lean,colr):
    for ox in(-n*S,0,n*S):
        for oy in(-n*S,0,n*S):
            X=x+ox;Y=y+oy
            if -60<X<n*S+60 and -60<Y<n*S+60: d.polygon([(X-w,Y),(X+w,Y),(X+lean*.6+w*.5,Y-h*.6),(X+lean,Y-h),(X+lean*.45-w*.6,Y-h*.55)],fill=colr)
for i in range(520):
    x,y=random.uniform(0,n*S),random.uniform(0,n*S); k=random.random(); light=k<.6
    for j in range(random.choice((2,3,3,4))): blade(x+random.uniform(-14,14),y+random.uniform(-3,3),random.uniform(13,26),random.uniform(2,3.4),random.uniform(-11,11),(190,232,92,120) if light else (66,140,44,105))
big.alpha_composite(L); big.resize((n,n),Image.LANCZOS).convert('RGB').save('assets/tilesets/hq_grass.png')
r=(np.stack([tn(256,5),tn(256,14),tn(256,30)],-1)*255).astype('uint8'); Image.fromarray(r).save('assets/tilesets/hq_noise.png')
