"""Art for ability and spell effects.  python spell_fx.py 2d OUT  |  python spell_fx.py 3d OUT [name ...]
2d: white textures tinted in the game (numpy). 3d: sculpted sprites."""
import sys, os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from kit import *
import spell_icons as SI, env, env3
from PIL import Image
def grid(n,ss=2): m=n*ss; y,x=np.mgrid[0:m,0:m]; return (x+.5)/m*2-1,(y+.5)/m*2-1
def st(a,b,v): t=np.clip((v-a)/(b-a),0,1); return t*t*(3-2*t)
def save(o,name,a,l=None,n=None):
    l=np.ones_like(a) if l is None else l; rgb=np.clip(l,0,1)[...,None].repeat(3,-1); im=np.dstack([rgb,np.clip(a,0,1)]); i=Image.fromarray((im*255).astype('uint8')); i.resize((i.width//2,i.height//2),Image.LANCZOS).save(f'{o}/{name}.png')
def noise(m,f,seed):
    r=np.random.RandomState(seed); from scipy.ndimage import zoom
    g=r.rand(f,f); g=np.pad(g,((0,1),(0,1)),mode='wrap'); return zoom(g,(m/f),order=3,mode='nearest')[:m,:m]
def two_d(o):
    x,y=grid(128); r=np.hypot(x,y); a=np.arctan2(y,x)
    save(o,'glow',np.clip(1-r,0,1)**2.0)
    save(o,'orb',st(1,.35,r)*.55+st(.62,.5,r)*.6)
    s=np.clip(1-(np.abs(x)**.5+np.abs(y)**.5),0,1); save(o,'star',np.clip(s*3.5,0,1)+np.clip(.4-r,0,1)*.8)
    # stylised puff: overlapping balls, lit from the upper left
    A=np.zeros_like(r); Z=np.full_like(r,-9.)
    for bx,by,br in((0,.08,.56),(-.42,.18,.40),(.42,.16,.42),(-.18,-.30,.44),(.26,-.26,.40)):
        q=br*br-(x-bx)**2-(y-by)**2; z=np.sqrt(np.maximum(q,0)); lit=(-(x-bx)*.45-(y-by)*.75+z*.5)/br; A=np.maximum(A,st(0,.05,q)); Z=np.where((q>0)&(z>Z),lit,Z) if False else np.where(q>0,np.maximum(Z,lit),Z)
    save(o,'puff',A,.66+.34*st(-.3,.6,Z))
    # flame tongue
    w=.52*np.sqrt(np.clip((y+1)/1.55,0,1))*np.sqrt(np.clip((1-y)/.55,0,1)).clip(0,1); fx=x+.12*np.sin(y*4)
    d=np.abs(fx)/np.maximum(w,1e-3); save(o,'flame',st(1,.72,d)*(y<.98),.55+.45*st(.85,.25,d+.35*(1-(y+1)/2)))
    x,y=grid(256); r=np.hypot(x,y); a=np.arctan2(y,x)
    save(o,'ring',np.clip(st(.96,.94,r)*st(.905,.935,r)+st(.94,.93,r)*np.clip((r-.5)/.45,0,1)**3*.5,0,1))
    save(o,'shock',st(.98,.90,r)*np.clip((r-.70)/.22,0,1)**2*(.8+.2*np.sin(a*9+np.sin(a*4)*2)))
    # magic circle: rings, ticks, two squares, runes
    al=np.zeros_like(r)
    for q,wd in((.93,.018),(.80,.010),(.50,.012)): al=np.maximum(al,st(wd,wd*.5,np.abs(r-q)))
    for t in(0,np.pi/4):
        X=x*np.cos(t)+y*np.sin(t); Y=-x*np.sin(t)+y*np.cos(t); al=np.maximum(al,st(.012,.006,np.abs(np.maximum(np.abs(X),np.abs(Y))-.565)))
    k=16; seg=(a/(2*np.pi)*k)%1-.5; idx=np.floor(a/(2*np.pi)*k).astype(int)%k; u=seg*2*np.pi/k*.865; v=r-.865
    for i in range(k):
        g=(np.abs(u)<.011)&(np.abs(v)<.038) if i%4!=3 else (np.abs(np.hypot(u,v)-.025)<.007)
        if i%4==0: g|=(np.abs(v-.028)<.008)&(np.abs(u)<.035)
        if i%4==1: g|=(np.abs(v-u*.9)<.010)&(np.abs(u)<.03)
        if i%4==2: g|=(np.abs(v+np.abs(u)*.9-.02)<.010)&(np.abs(u)<.04)
        al=np.maximum(al,((idx==i)&g)*1.)
    from scipy.ndimage import gaussian_filter as gf
    save(o,'rune',np.clip(al*.95+gf(al,7)*.9,0,1)*(r<.99))
    # crescent slash, bright leading edge, thin tips
    r2=np.hypot(x+.30,y*.92); a1=st(.93,.90,np.hypot(x,y)); inn=st(.80,1.0,np.hypot((x+.34),y*1.0)); tip=st(.98,.55,np.abs(y)); c=a1*inn*tip*(x>-.3)
    save(o,'slash',c**.8,.7+.3*st(.75,.9,np.hypot(x,y)))
    # three spinning blades' trails, each a comet that thins out behind its edge
    wh=np.zeros_like(r)
    for i in range(3):
        for R_,w,g in((.86,.10,1.),(.62,.05,.7)): t=((a-i*2*np.pi/3-(1-R_)*2)%(2*np.pi/3))/(2*np.pi/3); wh=np.maximum(wh,g*t**1.6*st(w*(.15+.85*t),w*(.15+.85*t)*.35,np.abs(r-R_))*st(1,.97,t))
    save(o,'whirl',wh)
    # light rays
    ry=np.zeros_like(r); rs=np.random.RandomState(4)
    for i in range(18): t=rs.rand()*2*np.pi; w=.03+.07*rs.rand(); L_=.6+.4*rs.rand(); d=np.abs((a-t+np.pi)%(2*np.pi)-np.pi); ry=np.maximum(ry,st(w,0,d)*st(L_,.1,r))
    save(o,'rays',ry*st(.02,.15,r))
    # vortex
    sw=.5+.5*np.sin(a*3+np.log(r+.05)*5.5); save(o,'swirl',st(.98,.6,r)*(st(.35,.8,sw)*.9+.1)*st(.0,.2,r)+st(.3,.1,r)*.9)
    # bubble shield
    f=np.clip(r/.94,0,1)**4; hi=st(.30,.0,np.hypot((x+.36)*1.1,(y+.46)*1.8))*.9; hi2=st(.10,.0,np.hypot(x-.42,y-.48))*.6; hexa=.5+.5*np.cos(np.pi*7*x)*np.cos(np.pi*4*(y+x*.57)); 
    save(o,'bubble',st(.95,.92,r)*np.clip(.16+.75*f+hi+hi2+.10*hexa*r,0,1),.72+.28*np.clip(hi+f,0,1))
    # pillar of light (128x256 centre-bottom)
    m=256; yy,xx=np.mgrid[0:512,0:256]; X=(xx+.5)/128-1; Y=(yy+.5)/512; sv=np.clip(1-np.abs(X),0,1); save(o,'pillar',(sv**2*.6+st(.45,.2,np.abs(X))*.5)*st(0,.55,Y)*st(1,.90,Y+.10*X*X))
    # beam strip (tiles along x)
    yy,xx=np.mgrid[0:128,0:256]; X=(xx+.5)/256*2*np.pi; Y=(yy+.5)/64-1; c=np.exp(-((Y-.18*np.sin(X))/.16)**2)+np.exp(-((Y+.22*np.sin(X+1))/.10)**2)*.8+np.exp(-(Y/.42)**2)*.42; save(o,'beam',np.clip(c,0,1)*st(1,.7,np.abs(Y)))
    # taunt mark
    x,y=grid(96); b=(np.abs(x)<(.26-.10*st(-.8,.4,y)))&(y>-.85)&(y<.28); dt=np.hypot(x,y-.62)<.22; m_=(b|dt)*1.; ed=gf(m_,5)>.12; save(o,'mark',ed*1.,np.where(m_>0,1,.18))
def three_d(o,names):
    base=SI.M
    def M(k): return mat('vx','#5d2bb0',.5,emit=.05,dark='#1c0848') if k=='vx' else mat('pl','#5cf06a',.25,emit=.45,dark='#17a04a') if k=='pl' else base(k)
    SI.M=M; path=SI.path; curve=SI.curve
    def lump(R,seed,k,rr=.8,n=9):
        q=np.random.RandomState(seed); D=[(lambda v:v/np.linalg.norm(v))(q.randn(3)) for _ in range(n)]; H=[rr*(.62+.3*q.rand()) for _ in range(n)]
        sculpt('lump',lambda P: np.max([ (P*V(*d)).sum(-1)-h for d,h in zip(D,H)]+[L(P)-rr],0),(-rr-.1,)*3,(rr+.1,)*3,mat(*k),R,res=.03,smooth=3)
    def arrow(R):
        path(R,[(-.95,0,0),(.62,0,0)],.055,.055,'wood','s',.014); SI.prism(R,[(.55,.22),(1.05,0),(.55,-.22),(.66,0)],'steel',0,.05,.02)
        for s in(-1,1): SI.prism(R,[(-1.05,s*.04),(-1.2,s*.27),(-.80,s*.27),(-.62,s*.04)],'red',0,.03,.01)
    def hammer(R):
        path(R,[(0,0,-1.1),(0,0,.45)],.085,.085,'wood','h'); sculpt('hd',lambda P: box(P,(0,0,.62),(.66,.34,.32),.07),(-.8,-.5,.2),(.8,.5,1.05),mat('hg','#ffcf45',.25,.3,emit=.35,dark='#c0661a'),R)
        for s in(-1,1): sculpt('b',lambda P: box(P,(s*.50,0,.62),(.10,.39,.37),.05),(s*.5-.2,-.5,.15),(s*.5+.2,.5,1.1),M('white'),R)
        sculpt('g',lambda P: sphere(P,(0,-.34,.62),.16),(-.2,-.6,.4),(.2,-.1,.85),M('crystal'),R,res=.012); sculpt('k',lambda P: sphere(P,(0,0,-1.12),.14),(-.2,-.2,-1.3),(.2,.2,-.9),M('gold'),R)
    def shard(R):
        v=[(1.0,0,0)]+[(.15,math.cos(i*math.pi/2.5)*.28,math.sin(i*math.pi/2.5)*.28) for i in range(5)]+[(-.8,0,0)]; f=[(0,1+i,1+(i+1)%5) for i in range(5)]+[(6,1+(i+1)%5,1+i) for i in range(5)]; poly('s',v,f,mat('ice','#a8ecff',.1,emit=.35,dark='#3c8be0'),R,bevel=.02,smooth=False)
    def leaf(R): SI.leaf(R,(-.75,0,0),90,1.15)
    def plus(R): SI.cross(R,(0,0,0),2.6,'pl',.1,.27)
    def roots(R):
        q=np.random.RandomState(3)
        for i in range(8):
            a=i/8*2*math.pi+q.rand()*.4; b=.42+q.rand()*.3; h=.75+q.rand()*.65; x,y=math.cos(a),math.sin(a)
            path(R,curve([(x*b*1.5,y*b*1.5,-.15),(x*b*1.25,y*b*1.25,h*.45),(x*b*.55,y*b*.55,h*.85),(x*b*.1+y*.25,y*b*.1-x*.25,h*1.02)],5),.13,.035,'bark','r%d'%i,.024,.008)
            if i%2==0: SI.leaf(R,(x*b*1.0,y*b*1.0-.05,h*.62),70*(1 if x>0 else -1),.24)
    def thorns(R):
        q=np.random.RandomState(8)
        for i in range(5):
            a=i/5*2*math.pi+.3; x,y=math.cos(a),math.sin(a); h=.8+q.rand()*.7; C=curve([(x*.75,y*.6,-.15),(x*.8,y*.6,h*.5),(x*.35,y*.3,h),(x*-.15,y*-.1,h*.85),(x*.05,y*.05,h*.55)],5); path(R,C,.15,.05,'dbark','r%d'%i,.024,.008)
            for j in range(3,len(C)-3,4): p=C[j]; w=np.array((x,y*.3-.3,.35)); path(R,[p,p+w*.24],.06,.008,'cream','t',.016)
        for x,z in((-.5,.9),(.55,.6)): sculpt('dr',lambda P: sphere(P,(x,-.55,z),.1),(x-.15,-.7,z-.15),(x+.15,-.4,z+.15),M('drop'),R,res=.014)
    def grave(R):
        env3.mound(R,.80)
        st_=lambda Q: smax(np.maximum(np.abs(Q[...,1]-.18)-.15,np.where(Q[...,2]>.78,np.sqrt(Q[...,0]**2+(Q[...,2]-.78)**2)-.46,np.maximum(np.abs(Q[...,0])-.46,-Q[...,2]-.05))),-cap(Q,(.24,.0,1.30),(.40,.0,.92),.035,.02),.03)
        q=joint('t',R); q.rotation_euler=rad(-3,3,0); sculpt('st',st_,(-.6,-.1,-.08),(.6,.5,1.35),M('steel2'),q); sculpt('bs',lambda P: box(P,(0,.18,.08),(.62,.26,.13),.05),(-.75,-.2,-.1),(.75,.6,.3),M('steel2'),q)
        sculpt('cr',lambda P: U(box(P,(0,.02,.74),(.07,.05,.30),.02),box(P,(0,.02,.84),(.21,.05,.07),.02)),(-.3,-.1,.4),(.3,.15,1.1),M('gold'),q,res=.014)
        sculpt('ms',lambda P: smin(ell(P,(-.40,.0,.30),(.16,.12,.10)),ell(P,(-.28,-.04,.20),(.18,.12,.09)),.06),(-.7,-.3,.0),(.05,.3,.5),M('leaf'),q,res=.018)
        for x,y,c in((-.42,-.38,'red'),(-.22,-.48,'cream'),(.36,-.42,'cream')):
            path(R,[(x,y,.1),(x,y,.34)],.025,.02,'leaf','s',.012)
            for i in range(5): a=i*2*math.pi/5; sculpt('p',lambda P: sphere(P,(x+math.cos(a)*.065,y-.02,.38+math.sin(a)*.065),.05),(x-.15,y-.1,.22),(x+.15,y+.06,.54),M(c),R,res=.012)
            sculpt('c',lambda P: sphere(P,(x,y-.05,.38),.04),(x-.06,y-.12,.3),(x+.06,y+.02,.45),M('moon'),R,res=.01)
    def void_lord(R):
        vm=mat('vd','#7a3fd0',.5,emit=.10,dark='#240a5c'); v2=mat('vd2','#3a1a7c',.5,dark='#12052e'); hn=M('cream'); ey=mat('vey','#ff7af0',.3,emit=3,grad=0,edge=0)
        sculpt('bd',lambda P: smin(smin(ell(P,(0,0,1.18),(.62,.42,.48)),cap(P,(0,.02,1.0),(.06,.06,.10),.40,.05),.2),ell(P,(0,-.10,1.70),(.33,.31,.33)),.10)+.018*np.sin(P[...,2]*16+P[...,0]*6)*np.clip(1-P[...,2],0,1),(-.8,-.6,-.05),(.8,.6,2.15),vm,R,res=.026)
        for s in(-1,1):
            path(R,curve([(s*.56,0,1.34),(s*.92,-.1,1.05),(s*.98,-.36,.72)],6),.21,.15,'vx','a',.024)
            sculpt('sh',lambda P: ell(P,(s*.60,0,1.44),(.30,.29,.24)),(s*.6-.4,-.4,1.1),(s*.6+.4,.4,1.8),v2,R)
            for j in(-1,0,1): path(R,[(s*(.98+j*.09),-.40,.62),(s*(.98+j*.12),-.54,.40)],.065,.015,'cream','c',.014)
            path(R,curve([(s*.22,-.05,1.92),(s*.52,0,2.08),(s*.56,-.05,2.42)],6),.10,.015,'cream','h',.016)
            q=joint('e',R,(s*.13,-.40,1.73)); q.rotation_euler=rad(0,s*22,0); sculpt('e',lambda P: ell(P,(0,0,0),(.10,.05,.05)),(-.13,-.1,-.1),(.13,.1,.1),ey,q,res=.008)
        sculpt('co',lambda P: sphere(P,(0,-.38,1.20),.15),(-.2,-.6,1.0),(.2,-.2,1.4),ey,R,res=.014)
    def sapling(R):
        sculpt('bd',lambda P: smin(cap(P,(0,0,.18),(0,0,.80),.30,.24),U(*[cap(P,(s*.14,0,.2),(s*.24,-.08,.03),.12,.10) for s in(-1,1)]),.08)+.012*np.sin(np.arctan2(P[...,1],P[...,0])*9),(-.5,-.5,-.1),(.5,.5,1.2),M('bark'),R,res=.022)
        for s in(-1,1):
            path(R,curve([(s*.24,0,.62),(s*.46,-.08,.66),(s*.56,-.14,.88)],5),.075,.05,'bark','a',.018); SI.leaf(R,(s*.56,-.16,.86),s*25,.24)
            sculpt('e',lambda P: ell(P,(s*.11,-.24,.70),(.055,.05,.075)),(s*.11-.1,-.35,.55),(s*.11+.1,-.1,.85),M('black'),R,res=.009); sculpt('g',lambda P: sphere(P,(s*.11-.02,-.295,.73),.02),(s*.11-.06,-.35,.68),(s*.11+.04,-.24,.78),mat('gl','#ffffff',.2,emit=2,grad=0,edge=0),R,res=.006)
        for a in(-62,-28,0,30,64): SI.leaf(R,(a/64*.12,-.02+abs(a)*.001,1.0),a,.44)
        sculpt('sm',lambda P: smax(torus(P,(0,-.27,.60),.07,.016,1),P[...,2]-.585,.01),(-.12,-.35,.48),(.12,-.18,.62),M('black'),R,res=.007)
    def link(R): sculpt('l',lambda P: np.sqrt((np.sqrt(np.maximum(np.abs(P[...,0])-.42,0)**2+P[...,2]**2)-.34)**2+P[...,1]**2)-.13,(-1,-.2,-.6),(1,.2,.6),M('gold'),R)
    def ghost(R): env3.skull(R,(0,0,-.1),1.15,rad(0,0,0),False)
    # name: (fn, px, ortho, target z, elev)
    T=dict(arrow=(arrow,(96,32),2.55,0,20),hammer=(hammer,128,2.7,-.1,18),shard=(shard,64,2.15,0,15),leaf=(leaf,48,1.8,0,10),plus=(plus,64,2.0,0,8),link=(link,64,2.05,0,5),skull=(ghost,96,1.6,.05,12),
      rock1=(lambda R:lump(R,1,('rk','#a58763',.85,0)),48,1.8,0,25),rock2=(lambda R:lump(R,5,('rk2','#8d745c',.85,0)),48,1.8,0,25),roots=(roots,160,2.7,.45,30),thorns=(thorns,192,2.9,.55,30),grave=(grave,160,2.3,.55,30),void_lord=(void_lord,224,3.0,1.15,22),sapling=(sapling,128,1.9,.72,22))
    for n in names or T:
        fn,px,orth,tz,el=T[n]; px=(px,px) if isinstance(px,int) else px
        s=reset((px[0]*2,px[1]*2),orth,(0,0,tz),40,n=='grave',el); s.render.threads_mode='FIXED'; s.render.threads=1; env._mesh.clear(); env.pal(); env3.pal3()
        fn(joint('R')); render(f'{o}/{n}.png'); i=Image.open(f'{o}/{n}.png'); i.resize(px,Image.LANCZOS).save(f'{o}/{n}.png'); print('OK',n,flush=True)
if __name__=='__main__':
    os.makedirs(sys.argv[2],exist_ok=True); two_d(sys.argv[2]) if sys.argv[1]=='2d' else three_d(sys.argv[2],sys.argv[3:])
