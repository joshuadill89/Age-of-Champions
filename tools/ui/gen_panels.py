#!/usr/bin/env python3
"""Draws the smooth parchment UI art for the new look: original art, no external images. Same sizes and 9-slice margins as
the pixel version (tools/ui/gen_parchment.py), so no panel changes size. usage: gen_panels.py [OUTDIR] (needs numpy, Pillow)"""
import sys; import numpy as np; from PIL import Image, ImageFilter
out=sys.argv[1] if len(sys.argv)>1 else "assets/ui/theme"; S=4; W,H=248,304; ML,MT=36,40; PX,PY=W-2*ML,H-2*MT
def grid(w,h): return np.meshgrid((np.arange(w*S)+.5)/S,(np.arange(h*S)+.5)/S)
def noise(x,y,cx,cy,seed):
    r=np.random.RandomState(seed).rand(cy,cx); fx=((x-ML)%PX)*cx/PX; fy=((y-MT)%PY)*cy/PY; x0=fx.astype(int); y0=fy.astype(int); t=fx-x0; u=fy-y0; t=t*t*(3-2*t); u=u*u*(3-2*u)
    g=lambda a,b: r[b%cy,a%cx]; return (g(x0,y0)*(1-t)+g(x0+1,y0)*t)*(1-u)+(g(x0,y0+1)*(1-t)+g(x0+1,y0+1)*t)*u
C=lambda h: np.array([int(h[i:i+2],16) for i in(0,2,4)],float); mix=lambda a,b,t: a*(1-t[...,None])+b*t[...,None]; sm=lambda a,b,v: (lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1)); cov=lambda d: np.clip(.5-d*S,0,1)
def comp(rgb,a,lay,la): na=la+a*(1-la); return (lay*la[...,None]+rgb*(a*(1-la))[...,None])/np.maximum(na,1e-6)[...,None],na
def save(rgb,a,p,rot=False):
    pm=np.dstack([rgb*a[...,None],a*255]); h,w=a.shape; pm=pm.reshape(h//S,S,w//S,S,4).mean((1,3)); al=pm[...,3:]/255; o=np.dstack([pm[...,:3]/np.maximum(al,1e-6),pm[...,3:]]); im=Image.fromarray(np.clip(o+.5,0,255).astype('uint8'),'RGBA'); (im.transpose(Image.Transpose.ROTATE_270) if rot else im).save(f'{out}/{p}')
def rbox(x,y,x0,y0,x1,y1,r): qx=np.abs(x-(x0+x1)/2)-(x1-x0)/2+r; qy=np.abs(y-(y0+y1)/2)-(y1-y0)/2+r; return np.hypot(np.maximum(qx,0),np.maximum(qy,0))+np.minimum(np.maximum(qx,qy),0)-r
def panel(name,plain=False,rot=False):
    x,y=grid(W,H); rgb=np.zeros((H*S,W*S,3)); a=np.zeros((H*S,W*S)); wob=0 if plain else 1.6*noise(x*0+ML,y,1,14,5)+.9*noise(x*0+ML,y,1,37,6); l=10+wob; r=W-10-(0 if plain else 1.6*noise(x*0+ML,y,1,14,8)+.9*noise(x*0+ML,y,1,37,9)); d=np.maximum(np.maximum(l-x,x-r),np.maximum(16-y,y-(H-16)))
    if not plain:
        s=np.exp(-np.maximum(np.maximum(np.maximum(l+2-x,x-r-3),0),0)**2/9)*((y>14)&(y<H-10)); rgb,a=comp(rgb,a,np.broadcast_to(C('2a1608'),rgb.shape),.35*s)
    m=.5*noise(x,y,3,4,1)+.3*noise(x,y,7,9,2)+.2*noise(x,y,18,22,3); k=.35 if plain else 1.; base=mix(C('fbeecb'),C('ecd3a0'),np.clip(sm(.35,.85,m)*k,0,1)); base=mix(base,C('d9b67c'),sm(.66,.95,noise(x,y,5,6,4))*.16*k); base*=(1+.018*(noise(x,y,86,112,7)-.5)*2*k)[...,None]
    if not plain: e=-d; base=mix(base,C('b9793c'),.62*np.exp(-np.maximum(e,0)/4.5)+.18*np.exp(-np.maximum(e,0)/12)); base=mix(base,C('6b3a1c'),np.clip(1.5-e,0,1)*.9)
    sh=np.exp(-np.maximum(y-23,0)/5)+.6*np.exp(-np.maximum(H-24-y,0)/4); base=mix(base,C('7a4a22'),np.clip(sh*.55,0,1)); rgb,a=comp(rgb,a,base,cov(d))
    for y0,f in((0,1),(H-24,-1)):
        v=(y-y0)/24; v=v if f>0 else v; ph=np.clip(v*2-1,-1,1); lx=np.cos(np.arcsin(ph)-np.arcsin(-.45)); body=mix(C('8a5426'),C('f7dca6'),np.clip(lx,0,1)**1.4); body=mix(body,C('fff6dc'),sm(.965,1.,lx)*.8); body=mix(body,C('5a3014'),sm(.72,1.,ph)*.75); body*=(1+.03*(noise(x,y*3,43,28,11)-.5)*2)[...,None]
        q=rbox(x,y,7,y0+2,W-7,y0+22,4); body=mix(body,C('4d2911'),np.clip(1.6+q,0,1)); rgb,a=comp(rgb,a,body,cov(q))
        for cx in(8,W-8):   # turned wooden end caps with a gold ring
            q=rbox(x,y,cx-7,y0+.5,cx+7,y0+23.5,6.5); c=mix(C('6d3a18'),C('d08a45'),np.clip(lx,0,1)**1.2); c=mix(c,C('ffd9a0'),sm(.95,1.,lx)*.7); g=np.abs(x-cx-(3.2 if cx<W/2 else -3.2)); gold=mix(C('9a5a12'),C('ffd65a'),np.clip(lx,0,1)); c=np.where((g<2.1)[...,None],gold,c); c=mix(c,C('3d1f0d'),np.clip(1.7+q,0,1)); rgb,a=comp(rgb,a,c,cov(q))
    save(rgb,a,name,rot)
panel('scroll.png'); panel('hscroll.png',rot=True); panel('hbar.png',plain=True,rot=True)
def button(name,top,bot,lip,out_c,press=False):
    n=64; x,y=grid(n,n); rgb=np.zeros((n*S,n*S,3)); a=np.zeros((n*S,n*S)); q=rbox(x,y,.5,.5,n-.5,n-.5,9); rgb,a=comp(rgb,a,np.broadcast_to(C(out_c),rgb.shape),cov(q))
    f0,f1=(4.5,n-2.5) if press else (2.5,n-6.5); rgb,a=comp(rgb,a,np.broadcast_to(C(lip),rgb.shape),cov(rbox(x,y,2.5,2.5,n-2.5,n-2.5,7))); q=rbox(x,y,2.5,f0,n-2.5,f1,7); c=mix(C(top),C(bot),np.clip((y-f0)/(f1-f0),0,1)); e=np.clip(1-np.abs(q+1.1),0,1); c=mix(c,C('fffbe8') if not press else C(lip),e*np.where(y<n/2,.85,.18)); rgb,a=comp(rgb,a,c,cov(q)); save(rgb,a,name)
button('button_normal.png','ffdf93','f0b24e','a8661f','4d2911'); button('button_pressed.png','cf8f3c','e0a24a','8a4f18','4d2911',True); button('button_disabled.png','d6cdbb','bfb39d','8d8270','5f5648')
print('wrote',out)
