"""Bases, huts and scenery of the four new maps. Usage: env3.py <ppu> <samples> <outdir> items..."""
import env,env2; from env import *; from env2 import *
P=lambda: env.P_
def pal3():
    pal2(); g=lambda k,*a,**kw: env.P_.__setitem__(k,mat('y'+k,*a,**kw))
    for i,c in enumerate(('#7d74a8','#8d84b8','#6c6396')): g(f'c{i}',c,.8,0,.4,.2,edge=0,dark='#261c50')
    for i,c in enumerate(('#4b3a86','#5a47a0','#3e2f72')): g(f'v{i}',c,.55,0,.4,.35,edge=0,dark='#160c3c')
    for i,c in enumerate(('#e2b06e','#efc182','#cf9a58')): g(f's{i}',c,.85,0,.35,.15,edge=0,dark='#7a3a34')
    for i,c in enumerate(('#8fa08c','#a3b39c','#7a8c7c')): g(f'j{i}',c,.85,0,.4,.15,edge=0,dark='#2c4454',noise=.2,nscale=4)
    for i,c in enumerate(('#5a4a60','#6b586e','#493a50')): g(f'o{i}',c,.7,0,.5,.3,edge=.5,dark='#160c20',noise=.3)
    g('fel','#4dff7a',.4,0,0,.2,edge=0,emit=1.1); g('lava','#ff6a1a',.4,0,0,.2,edge=0,emit=1.5); g('lava2','#ffc83a',.4,0,0,.2,edge=0,emit=1.6); g('mud','#5d4a4a',.9,0,.4,.1,edge=0,dark='#241a2c',noise=.3); g('dbark','#6a5a6a',.85,0,.45,.15,edge=.4,dark='#241a34',noise=.35); g('moss','#7f9a4a',.8,0,.7,.1,edge=.4,dark='#2a4a42'); g('sandp','#e8bd78',.95,0,.3,.05,edge=0,dark='#a0603c',noise=.2)
    g('cact','#5fae4a',.6,0,.6,.25,edge=.5,dark='#1c5a50'); g('redr','#d07a4a',.8,0,.55,.15,edge=.6,dark='#6a2438'); g('jleaf','#35a852',.6,0,.75,.25,edge=.5,dark='#0c4a4e'); g('jleaf2','#6cc84a',.6,0,.75,.25,edge=.5,dark='#15604e'); g('char','#3f3440',.85,0,.5,.2,edge=.5,dark='#120a18',noise=.3); g('ember','#ff6a2a',.5,0,0,.1,edge=0,emit=1.8); g('obs','#4a3f66',.25,.1,.5,.7,edge=.8,dark='#120a28')
    for i,(c,d) in enumerate((('#e8432f','#6a0f2a'),('#ffb02e','#8a3d10'),('#5a4ab8','#1c1250'))): g(f'egg{i}',c,.35,0,.5,.5,edge=.3,dark=d)
    g('hidet','#b5653a',.8,0,.45,.15,edge=0,dark='#4a1a2c',noise=.2); g('teal','#1fb8a8',.6,0,.4,.3,edge=0,dark='#0d4a60')
def tri(k): p=P(); return [p[k+'0'],p[k+'0'],p[k+'1'],p[k+'2']]
def flame(R,c,s=1,a='fire',b='fire2'):
    p=P(); q=joint('flm',R,c); q.scale=(s,)*3; sculpt('f',lambda P_: smin(ell(P_,(0,0,.12),(.13,.13,.14)),U(cap(P_,(0,0,.18),(.04,0,.46),.09,.008),cap(P_,(-.07,0,.12),(-.12,0,.30),.05,.006)),.06),(-.26,-.22,-.05),(.22,.22,.55),p[a],q,res=.016); sculpt('f2',lambda P_: ell(P_,(0,-.06,.09),(.07,.09,.09)),(-.15,-.2,-.05),(.15,.2,.3),p[b],q,res=.014)
def brazier(R,c,h=.7,a='fire',b='fire2'): p=P(); lathe([(.12,0),(.07,.08),(.05,h*.7),(.16,h*.9),(.18,h),(.13,h),(0,h*.92)],p['iron'],R,c,18); flame(R,(c[0],c[1],h-.04),.9,a,b)
def tomb(R,c,yaw=0,s=1,kind=0):
    p=P(); q=joint('tb',R,c); q.rotation_euler=rad(4*(-1)**kind,3,yaw); q.scale=(s,)*3; m=p['c1'] if kind else p['c0']; sculpt('ts',lambda Q: smax(np.maximum(np.abs(Q[...,1])-.085,np.where(Q[...,2]>.42,np.sqrt(Q[...,0]**2+(Q[...,2]-.42)**2)-.25,np.maximum(np.abs(Q[...,0])-.25,-Q[...,2]-.05))),-cap(Q,(.12,-.09,.72),(.2,-.09,.5),.02),.02),(-.32,-.14,-.07),(.32,.14,.74),m,q,res=.018)
    rb((.62,.30,.12),p['c2'],q,(0,0,.04),bev=.04); 
    for z,w in((.44,.24),(.32,.28)): rb((w,.03,.045),p['c2'],q,(0,-.095,z),bev=.01)
def mound(R,r_=.9): sculpt('md',lambda Q: ell(Q,(0,0,-.05),(r_,r_,.22))+.02*np.sin(np.arctan2(Q[...,1],Q[...,0])*7),(-r_-.1,-r_-.1,-.03),(r_+.1,r_+.1,.25),P()['mud'],R,res=.035)
def ribs(R,c,yaw,s=1):
    q=joint('rb',R,c); q.rotation_euler=rad(0,0,yaw); q.scale=(s,)*3
    for i in range(3): sculpt('r',mirror_x(lambda Q: smin(cap(Q,(.30,0,0),(.34,0,.35),.055,.05),cap(Q,(.34,0,.35),(.08,0,.62),.05,.015),.05)),(-.45,-.1,-.05),(.45,.1,.72),P()['bone'],q,res=.02,loc=(0,i*.28,0))
def crypt(R):
    p=P(); r=random.Random(21); rb((4.1,4.1,.2),p['mud'],R,(0,0,.03),bev=.08)
    for i in range(3): rb((3.0-.25*i,3.0-.25*i,.16),p[f'c{2 if i%2==0 else 0}'],R,(0,0,.18+.15*i),bev=.04)
    rb((2.1,2.2,1.5),p['c0'],R,(0,0,1.3),bev=.05); stones(p['c1'],R,'-y',1.9,1.3,.65,1.12,12,r); stones(p['c1'],R,'-x',2.0,1.3,.65,1.07,12,r)
    for x in(-.88,-.42,.42,.88): lathe([(.15,.56),(.15,.66),(.105,.72),(.095,1.82),(.15,1.90),(.15,2.02)],p['c1'],R,(x,-1.32,0),20)
    for y in(-.8,0,.8): rb((.16,.24,1.4),p['c1'],R,(-1.10,y,1.3),bev=.04)
    # steep violet roof with the gable to the front
    e=1.42; z0,z1=2.0,3.35; y0,y1=-1.62,1.35; shing(tri('v'),R,(-e,y1,z0),(-e,y0,z0),(0,y1,z1),(0,y0,z1),8,11,rnd=r); shing(tri('v'),R,(e,y0,z0),(e,y1,z0),(0,y0,z1),(0,y1,z1),8,11,rnd=r); poly('gb',[(-e+.1,y0+.12,z0),(e-.1,y0+.12,z0),(0,y0+.12,z1-.1),(-e+.1,y1-.1,z0),(e-.1,y1-.1,z0),(0,y1-.1,z1-.1)],[(0,1,2),(3,5,4),(0,2,5,3),(1,4,5,2)],p['c0'],R,smooth=False); rb((2.75,.22,.17),p['c1'],R,(0,y0+.1,z0),bev=.04)
    for s in(-1,1): o=rb((.17,.18,math.hypot(e,z1-z0)+.1),p['c1'],R,(s*e/2,y0+.02,(z0+z1)/2),bev=.04); o.rotation_euler=(0,-s*math.atan2(e,z1-z0),0)
    skull(R,(0,y0-.02,2.42),.92,rad(-8,0,0),False); rb((.80,.2,1.15),p['dark'],R,(0,-1.12,1.12),bev=.08); rb((.56,.1,.95),p['fel'],R,(0,-1.18,1.05),bev=.06)
    for x in(-.24,-.08,.08,.24): rb((.045,.06,1.05),p['iron'],R,(x,-1.27,1.10),bev=.015)
    for y in(-.42,.42): o=joint('w',R,(-1.10,y,1.42)); rb((.10,.20,.52),p['fel'],o,bev=.05); rb((.06,.34,.68),p['c2'],o,(.03,0,0),bev=.05)
    for x,y in((-1.55,-1.55),(1.55,-1.55),(-1.55,1.5)):
        lathe([(.40,0),(.40,.25),(.32,.32),(.30,2.1),(.42,2.24),(.42,2.40),(0,2.4)],p['c0'],R,(x,y,.05),24); coneroof(tri('v'),R,(x,y,2.42),.52,1.35,6,rnd=r); lathe([(0,0),(.05,.02),(.03,.2),(0,.32)],p['bone'],R,(x,y,3.72),12)
        for a in(-math.pi/2,math.pi): slit(R,(x,y),.31,a,1.55,.34,'fel')
    for c in((-.62,-2.05,0),(.62,-2.05,0)): brazier(R,c,.75,'fel','fel')
    tomb(R,(-2.35,-.4,0),-80,.8); tomb(R,(-2.3,.5,0),-95,.72,1); tomb(R,(2.3,-1.9,0),12,.85,1); ribs(R,(1.75,-2.5,0),70,.6)
def grave(R):
    p=P(); mound(R,1.05); rb((1.0,1.35,.22),p['mud'],R,(0,-.1,.12),bev=.09); rb((.66,1.0,.12),p['dark'],R,(0,-.12,.21),bev=.05); rb((.5,.85,.06),p['fel'],R,(0,-.12,.245),bev=.03); tomb(R,(0,.66,.05),0,1.45); skull(R,(0,.50,.70),.36,rad(-6,0,0),False)
    h=joint('h',R,(-.12,-.25,.18)); sculpt('ha',lambda Q: smin(cap(Q,(0,0,0),(.03,-.03,.42),.075,.065),smin(ell(Q,(.03,-.04,.50),(.10,.06,.09)),U(*[cap(Q,(.03+x*.8,-.05,.54),(.03+x*1.7,-.09+abs(x)*.3,.72-abs(x)*.6),.028,.018) for x in(-.085,-.03,.03,.085)],cap(Q,(.10,-.05,.48),(.20,-.08,.55),.028,.018)),.03),.04),(-.25,-.25,-.05),(.32,.15,.8),p['moss'],h,res=.014)
    for i in range(5): t=-.75+i*.38; log(R,(-1.0,t*.9,0),(-1.03,t*.9,.5),.045,'iron',.12); 
    rb((.05,1.6,.05),p['iron'],R,(-1.0,0,.32),bev=.015); log(R,(.72,-.62,.0),(.88,-.45,1.0),.035,'wood'); rb((.26,.05,.32),p['steel'],R,(.70,-.65,.12),bev=.04); torch(R,(.85,.55),.8)
def arch_(R,x,y,w,h,m,d=.3): 
    rb((w,d,h),P()['dark'],R,(x,y,h/2),bev=.05)
    for i in range(7): a=math.pi*(i+.5)/7; o=rb((.24,d+.12,.26),P()[m],R,(x+math.cos(a)*w*.62,y-.05,h+math.sin(a)*w*.40-.05),bev=.05); o.rotation_euler=(0,-a+math.pi/2,0)
def bhorn(R,c,sd,s=1,yaw=0): q=joint('bh',R,c); q.rotation_euler=rad(0,0,yaw); q.scale=(s,)*3; sculpt('hn',lambda Q: smin(cap(Q*V(sd,1,1),(0,0,0),(.42,0,.10),.15,.12),smin(cap(Q*V(sd,1,1),(.42,0,.10),(.66,0,.46),.12,.07),cap(Q*V(sd,1,1),(.66,0,.46),(.60,0,.86),.07,.01),.04),.04),(-.85,-.2,-.2),(.85,.2,.95),P()['bone'],q,res=.024)
def gate(R):
    p=P(); r=random.Random(22); rb((4.4,4.4,.18),p['sandp'],R,(0,0,.03),bev=.08)
    for f in(0,1):
        for s in(-1,1): rb((3.5,.5,1.25) if f==0 else (.5,3.5,1.25),p['s2'],R,(0,s*1.5,.7) if f==0 else (s*1.5,0,.7),bev=.05)
    for i in range(8):
        t=-1.55+i*.44
        for s in(-1,1): rb((.27,.55,.24),p['s1'],R,(t,s*1.5,1.42),bev=.05); rb((.55,.27,.24),p['s1'],R,(s*1.5,t,1.42),bev=.05)
    stones(p['s0'],R,'-x',3.2,1.1,.15,1.77,20,r); 
    # little maze on the inner court
    for a in((-.7,.6,1.3,.2),(.2,.95,.2,.9),(.65,.1,.2,1.2),(-.3,.05,.9,.2),(-.75,-.3,.2,.9)): rb((a[2],a[3],.95),p['s1'],R,(a[0],a[1]+.15,.55),bev=.05)
    # gate house
    rb((2.3,1.0,2.5),p['s0'],R,(0,-1.45,1.3),bev=.06); stones(p['s1'],R,'-y',2.1,2.2,.3,1.97,20,r); rb((2.5,1.15,.24),p['gold'],R,(0,-1.45,2.42),bev=.05); rb((2.4,1.1,.3),p['s1'],R,(0,-1.45,2.68),bev=.05)
    for i in range(5): rb((.3,1.12,.28),p['s1'],R,(-.98+i*.49,-1.45,2.94),bev=.06)
    arch_(R,0,-1.92,.95,1.1,'s1'); 
    for x in(-.3,-.1,.1,.3): rb((.06,.06,1.25),p['iron'],R,(x,-2.10,.65),bev=.015)
    q=joint('bs',R,(0,-2.06,1.98)); q.scale=(1.2,)*3; sculpt('bsk',lambda Q: smax(smin(ell(Q,(0,0,.10),(.24,.14,.18)),cap(Q,(0,-.02,.0),(0,-.06,-.34),.14,.09),.08),-mirror_x(lambda W: ell(W,(.11,-.13,.08),(.06,.08,.055)))(Q),.02),(-.32,-.25,-.5),(.32,.2,.34),p['bone'],q,res=.018)
    for s in(-1,1): bhorn(q,(s*.18,0,.16),s,.72)
    for s in(-1,1):
        x=s*1.62; rb((.92,.92,3.0),p['s0'],R,(x,-1.55,1.5),bev=.06); stones(p['s1'],R,'-y',.8,2.6,.2,2.03,9,r) if 0 else None; rb((1.08,1.08,.2),p['s2'],R,(x,-1.55,2.95),bev=.05)
        for a in(-1,1):
            for b in(-1,1): rb((.32,.32,.3),p['s1'],R,(x+a*.36,-1.55+b*.36,3.16),bev=.06)
        flag(R,(x,-1.55,3.1),'red',.8,.6); bhorn(R,(x+s*.44,-1.55,2.45),s,.8); poly('bnr',[(-.24,0,.5),(.24,0,.5),(.24,0,-.42),(0,0,-.62),(-.24,0,-.42)],[(0,1,2,3,4)],p['red'],joint('b',R,(x,-2.05,1.7)),solid=.03,smooth=False); brazier(R,(s*.85,-2.45,0),.7)
        for i in range(6): rb((.30,.09,.18),p['s1'],R,(x+r.uniform(-.28,.28),-2.02,.35+i*.42),bev=.03)
    q=joint('b2',R,(-1.80,.2,1.0)); q.rotation_euler=(0,0,-math.pi/2); poly('bn2',[(-.3,0,.4),(.3,0,.4),(.3,0,-.4),(0,0,-.6),(-.3,0,-.4)],[(0,1,2,3,4)],p['red'],q,solid=.03,smooth=False)
def tent(R):
    p=P(); r=random.Random(23); lathe([(1.0,0),(1.0,.05),(0,.08)],p['sandp'],R)
    def f(Q): a=np.arctan2(Q[...,1],Q[...,0]); z=np.clip(Q[...,2]/1.75,0,1); rr=.98*(1-z)**1.12*(1+.05*np.cos(a*8))+.05; return smax(smax((np.sqrt(Q[...,0]**2+Q[...,1]**2)-rr)*.8,np.maximum(-Q[...,2],Q[...,2]-1.75),.02),-smax(np.abs(Q[...,0])-.27*(1-Q[...,2]/1.05),Q[...,1]+.35,.01),.02)
    sculpt('tn',f,(-1.15,-1.15,-.03),(1.15,1.15,1.8),p['hidet'],R,res=.026); rb((.5,.05,.8),p['dark'],R,(0,-.42,.42),bev=.02)
    for i in range(8): a=(i+.5)*math.pi/4; log(R,(math.cos(a)*1.0,math.sin(a)*1.0,0),(math.cos(a)*-.10,math.sin(a)*-.10,1.98),.034,'wood',.06)
    lathe([(.60,.72),(.66,.70),(.60,.84),(.55,.86)],p['red'],R); 
    for s in(-1,1): bhorn(R,(s*.05,0,1.62),s,.55)
    axes=joint('ax',R,(.92,-.55,0)); log(axes,(0,0,0),(-.12,.1,1.0),.03,'woodD'); rb((.05,.34,.24),p['steel'],axes,(-.1,.0,.86),bev=.03); shield(R,(-.86,-.62,.42),rad(-18,0,-28),.85); rock(R,(1.0,.1,.08),(.2,.18,.16),4,'redr')
def temple(R):
    p=P(); r=random.Random(24); rb((4.5,4.5,.14),p['moss'],R,(0,0,.03),bev=.06); W=[(3.9,.85),(2.9,.85),(1.95,.8)]; z=.08
    for i,(w,h) in enumerate(W):
        rb((w,w,h),p['j0'],R,(0,0,z+h/2),bev=.06); rb((w+.14,w+.14,.14),p['j1'],R,(0,0,z+h-.04),bev=.04); n=int(w*4)
        for f in('-y','-x'): stones(p['j1'],R,f,w-.2,h-.25,z+.08,w/2+.02,n,r)
        for k in range(3): t=r.uniform(-w/2+.2,w/2-.3); blob('vine',[(t,-w/2-.05,z+h-.02-.12*j,.09-.012*j) for j in range(5)] if k%2 else [(-w/2-.05,t,z+h-.02-.12*j,.09-.012*j) for j in range(5)],p['jleaf2'],R,k=.03,res=.024)
        z+=h
    # stair
    n=14
    for i in range(n): u=i/(n-1); rb((1.0,.26,.24),p['j1'],R,(0,-2.42+u*1.42,.06+u*2.36),bev=.03); [rb((.2,.28,.36),p['j2'],R,(s*.60,-2.42+u*1.42,.10+u*2.36),bev=.04) for s in(-1,1)]
    # shrine
    rb((1.25,1.25,.9),p['j1'],R,(0,.05,z+.42),bev=.05); rb((.5,.1,.68),p['dark'],R,(0,-.60,z+.36),bev=.05); rb((.10,.45,.45),p['dark'],R,(-.60,.05,z+.45),bev=.05)
    for a in(-1,1):
        for b in(-1,1): lathe([(.10,0),(.08,.05),(.08,.9),(.11,.95)],p['teal'],R,(a*.62,b*.62+.05,z),14)
    coneroof(roofc('t'),R,(0,.05,z+.92),1.12,1.05,6,.09,r,.14); tball(R,(0,.05,z+1.92),.11); sculpt('sund',lambda Q: U(smax(np.sqrt(Q[...,0]**2+Q[...,2]**2)-.20,np.abs(Q[...,1])-.04,.02),*[cap(Q,(math.cos(a)*.22,0,math.sin(a)*.22),(math.cos(a)*.34,0,math.sin(a)*.34),.045,.01) for a in [i*math.pi/4 for i in range(8)]]),(-.4,-.08,-.4),(.4,.08,.4),p['gold'],R,res=.018,loc=(0,-.98,z+1.18))
    # serpent heads by the stair, banners, torches
    for s in(-1,1):
        q=joint('sp',R,(s*1.08,-2.25,.0)); sculpt('sph',lambda Q: smax(smin(smin(cap(Q,(0,.2,.1),(0,.05,.55),.20,.18),ell(Q,(0,-.12,.68),(.23,.34,.17)),.08),mirror_x(lambda W: ell(W,(.15,-.05,.83),(.07,.10,.07)))(Q),.04),-np.maximum(np.abs(Q[...,2]-.60)-.028,Q[...,1]+.12),.015),(-.35,-.55,-.05),(.35,.5,1.0),p['j1'],q,res=.026); sculpt('spe',mirror_x(lambda Q: sphere(Q,(.19,-.13,.83),.05)),(-.3,-.25,.7),(.3,0,.95),p['gold'],q,res=.014)
    for s in(-1,1): poly('bnr',[(-.24,0,.4),(.24,0,.4),(.24,0,-.3),(.12,0,-.45),(0,0,-.3),(-.12,0,-.45),(-.24,0,-.3)],[tuple(range(7))],p['teal'],joint('b',R,(s*1.55,-2.0,.62)),solid=.03,smooth=False)
    q=joint('b2',R,(-2.0,.4,.62)); q.rotation_euler=(0,0,-math.pi/2); poly('bn2',[(-.26,0,.4),(.26,0,.4),(.26,0,-.3),(.12,0,-.45),(0,0,-.3),(-.12,0,-.45),(-.26,0,-.3)],[tuple(range(7))],p['teal'],q,solid=.03,smooth=False)
    for c in((-.85,-1.15,1.78),(.85,-1.15,1.78)): brazier(joint('bz',R,(0,0,c[2])),(c[0],c[1],0),.5)
def fern(R,c,s=1,n=9,m='jleaf2',seed=0,up=.55):
    r=random.Random(seed)
    for i in range(n):
        a=i*6.283/n+r.uniform(-.2,.2); d=Vector((math.cos(a),math.sin(a),0)); sd=Vector((-d.y,d.x,0)); L_=s*r.uniform(.8,1.05); vs=[]; k=7
        for j in range(k): v=j/(k-1); w=s*.17*math.sin(math.pi*min(1,.12+v*.88))**.7*(1-.15*(j%2)); q=Vector(c)+d*L_*v+Vector((0,0,L_*(up*1.9*v-1.45*up*v*v*1.15))); vs+=[tuple(q-sd*w+Vector((0,0,-.05*s))),tuple(q),tuple(q+sd*w+Vector((0,0,-.05*s)))]
        poly('fr',vs,[(j*3+t,j*3+t+1,j*3+t+4,j*3+t+3) for j in range(k-1) for t in(0,1)],P()[m],R,solid=.02)
def stilt(R):
    p=P(); r=random.Random(25); lathe([(1.12,0),(1.12,.03),(0,.05)],p['moss'],R)
    for x in(-.62,0,.62):
        for y in(-.62,.62): log(R,(x*1.12,y*1.12,0),(x,y,.85),.065,'woodD')
    for a,b in(((-.68,-.68,.1),(0,-.64,.75)),((.68,-.68,.1),(0,-.64,.75)),((-.68,-.68,.1),(-.64,0,.75)),((-.68,.68,.1),(-.64,0,.75))): log(R,a,b,.04,'wood')
    for i in range(8): rb((.22,1.75,.09),r.choice((p['wood'],p['th2'])),R,(-.78+i*.223,0,.88),bev=.025)
    rb((1.15,1.15,.75),p['thatch'],R,(0,.08,1.28),bev=.05)
    for i in range(7): t=-.54+i*.18; log(R,(t,-.53,.92),(t,-.53,1.64),.055,'th2'); log(R,(-.61,t+.08,.92),(-.61,t+.08,1.64),.055,'th2')
    rb((.40,.12,.58),p['dark'],R,(0,-.58,1.22),bev=.05); coneroof(roofc('t'),R,(0,.08,1.58),1.12,.98,6,.09,r,.14); skull(R,(0,-.84,1.86),.36,rad(-15,0,0),False)
    for s in(-1,1): log(R,(s*.16,-1.25,0),(s*.16,-.84,.92),.03,'woodD')
    for i in range(4): log(R,(-.17,-1.18+i*.10,.15+i*.22),(.17,-1.18+i*.10,.15+i*.22),.025,'wood')
    fern(R,(-.95,-.75,0),.42,8,'jleaf2',2); fern(R,(.95,-.6,0),.36,8,'jleaf',3); torch(R,(.95,-.98),.75)
def lair(R):
    p=P(); r=random.Random(26); lathe([(2.6,0),(2.5,.06),(0,.1)],p['mud'],R)
    for i,(c,s) in enumerate((((.35,.55,1.0),(1.55,1.35,1.9)),((-.95,.55,.75),(1.0,1.05,1.3)),((1.35,-.45,.6),(.85,.95,1.15)),((-1.35,-.55,.4),(.75,.8,.85)),((.5,.4,2.35),(.72,.68,.95)),((-.15,.0,1.75),(.95,.72,.85)))): rock(R,c,s,90+i,f'o{i%3}',.05)
    lathe([(.42,3.02),(.50,3.10),(.36,3.22),(.30,3.12),(0,3.10)],p['o0'],R,(.5,.4,.05),14); lathe([(.30,3.16),(0,3.2)],p['lava2'],R,(.5,.4,.04),14); flame(R,(.5,.4,3.15),1.4,'lava','lava2')
    for a in(((.38,-.18,3.0),(.12,-.62,2.3),(.35,-.88,1.75)),((-.02,.35,2.9),(-.62,.30,2.1),(-.98,-.05,1.7))):
        sculpt('lv',lambda Q: U(*[cap(Q,a[i],a[i+1],.085-.015*i,.07-.015*i) for i in range(len(a)-1)]),(-1.3,-1.2,1.5),(.7,.6,3.2),p['lava'],R,res=.026)
    # cave mouth with a huge dragon skull over it and the hoard inside
    rb((1.35,.6,1.2),p['dark'],R,(-.05,-1.12,.6),bev=.22); q=joint('dsk',R,(-.05,-1.52,1.45)); q.scale=(1.35,)*3; q.rotation_euler=rad(10,0,0)
    sculpt('ds',lambda Q: smax(smin(ell(Q,(0,.10,.14),(.36,.30,.24)),sell(Q,(0,-.24,.03),(.21,.32,.13),2.5),.10),-mirror_x(lambda W: ell(W,(.21,-.10,.20),(.09,.12,.075)))(Q),.03),(-.5,-.65,-.2),(.5,.5,.5),p['bone'],q,res=.024); sculpt('dst',mirror_x(lambda Q: U(*[cap(Q,(.17-.02*(i==0),-.50+.13*i,-.06),(.18-.02*(i==0),-.52+.13*i,-.24),.045,.006) for i in range(4)])),(-.28,-.62,-.3),(.28,0,.02),p['bone'],q,res=.016)
    for s in(-1,1): sculpt('dse',lambda Q: sphere(Q,(s*.20,-.09,.19),.055),(-.3,-.2,.1),(.3,.02,.28),p['lava'],q,res=.014); sculpt('dsh',lambda Q: smin(cap(Q*V(s,1,1),(.22,.22,.28),(.46,.42,.42),.10,.075),cap(Q*V(s,1,1),(.46,.42,.42),(.56,.52,.80),.075,.01),.04),(-.75,.05,.1),(.75,.7,.95),p['th2'],q,res=.022)
    sculpt('hoard',lambda Q: ell(Q,(-.05,-1.45,.0),(.66,.42,.34))+.018*np.sin(Q[...,0]*38)*np.sin(Q[...,1]*33)*np.sin(Q[...,2]*30),(-.8,-1.95,-.02),(.7,-.95,.45),p['au'],R,res=.022)
    for i in range(6): a=r.uniform(0,6.28); rock(R,(-.05+math.cos(a)*.5,-1.55+math.sin(a)*.22,.27),(.07,.07,.08),300+i,('red','teal','fel')[i%3],.014)
    for s,x in((-1,-1.0),(1,.92)): sculpt('tk',lambda Q: smin(cap(Q,(x,-1.75,0),(x-s*-.06,-1.95,.8),.17,.13),cap(Q,(x+s*.06,-1.95,.8),(x-s*.42,-1.85,1.5),.13,.02),.06),(-1.4,-2.3,-.05),(1.4,-1.4,1.7),p['bone'],R,res=.028)
    for x,y,h in((-2.0,-.9,1.0),(-2.2,.1,1.3),(1.9,-1.5,.9),(2.15,-.9,1.2),(-1.75,-1.6,.7)): o=joint('ob',R,(x,y,0)); o.rotation_euler=rad(r.uniform(-14,14),r.uniform(-14,14),r.uniform(0,90)); lathe([(.20,0),(.24,h*.3),(.13,h*.8),(0,h)],p['obs'],o,(0,0,0),6)
    for x in(-1.55,1.5): flag(R,(x,-1.95,0),'red',1.7,.55)
def egg(R,c,s,k,rot=(0,0,0)):
    q=joint('eg',R,c); q.scale=(s,)*3; q.rotation_euler=rad(*rot); f=lambda Q: ell(Q,(0,0,0),(.27,.27,.37))+.06*Q[...,2]; sculpt('e',f,(-.35,-.35,-.42),(.35,.35,.48),P()[f'egg{k}'],q,res=.02); rr=random.Random(k+7); pts=[(math.cos(a)*.24,-abs(math.sin(a))*.24,z) for a,z in [(rr.uniform(0,3.14),rr.uniform(-.1,.24)) for _ in range(6)]]; sculpt('es',lambda Q: np.maximum(np.abs(f(Q))-.014,U(*[sphere(Q,t,.07) for t in pts])),(-.35,-.35,-.42),(.35,.35,.48),P()[('au','cream','lava')[k]],q,res=.015)
def eggs(R):
    p=P(); r=random.Random(27); lathe([(1.1,0),(1.1,.05),(0,.08)],p['mud'],R)
    for i in range(46): a=r.uniform(0,6.28); q=r.uniform(.70,.92); z=.10+r.uniform(0,.30); b=a+r.uniform(.5,.9); log(R,(math.cos(a)*q,math.sin(a)*q,z),(math.cos(b)*q,math.sin(b)*q,z+r.uniform(-.06,.10)),.045,('woodD','char','wood')[i%3],.06)
    sculpt('nst',lambda Q: ell(Q,(0,0,.08),(.72,.72,.14)),(-.8,-.8,-.03),(.8,.8,.3),p['thatch'],R,res=.035); egg(R,(-.32,-.12,.52),1.12,0,(4,-10,0)); egg(R,(.30,.20,.56),1.2,2,(-6,10,30)); egg(R,(.24,-.34,.42),.86,1,(8,14,60)); 
    for x,y,h in((-.95,.45,.9),(.95,.45,1.0),(1.02,-.3,.55)): o=joint('ob',R,(x,y,0)); o.rotation_euler=rad(8,-12 if x>0 else 12,20); lathe([(.15,0),(.18,h*.3),(.10,h*.8),(0,h)],p['obs'],o,(0,0,0),6)
    flag(R,(-.55,.75,0),'red',1.5,.55); torch(R,(-.95,-.62),.7)
# ---------------- scenery
def dead(R,seed,moss=False,m='dbark',ember=False,h=1.):
    r=random.Random(seed); segs=[]
    def br(a,d,l,rad_,dep):
        b=a+d*l; segs.append((tuple(a),tuple(b),rad_,rad_*.68))
        if dep==0: segs[-1]=(tuple(a),tuple(b),rad_,.012); return
        for k in range(2 if dep<3 else 3): e=(d+Vector((r.uniform(-.8,.8),r.uniform(-.8,.8),r.uniform(-.1,.45)))).normalized(); br(b,e,l*r.uniform(.62,.8),rad_*.66,dep-1)
    br(Vector((0,0,-.05)),Vector((.06,0,1)),.85*h,.19,3)
    def f(P_):
        d=U(*[cap(P_,(math.cos(a)*.42,math.sin(a)*.42,-.04),(0,0,.26),.04,.13) for a in(.4,1.8,3.2,4.6,5.6)])
        for s in segs: d=smin(d,cap(P_,*s),.05)
        return d
    a=np.array([s[1] for s in segs]); lo=np.minimum(a.min(0)-.15,(-.55,-.55,-.1)); hi=np.maximum(a.max(0)+.15,(.55,.55,1)); sculpt('dt',f,lo,hi,P()[m],R,res=.03,smooth=1); tips=[s[1] for s in segs if s[3]<.02]
    if moss:
        for t in tips[::2]: blob('mo',[(t[0],t[1],t[2]-.13*j,.12-.018*j) for j in range(5)],P()['moss'],R,k=.04,res=.03)
    if ember:
        for t in tips[::3]: rock(R,t,(.06,.06,.06),int(abs(t[0])*999),'ember',.016)
        sculpt('cr',lambda Q: smax(np.abs(smin(cap(Q,(0,0,0),(.05,0,.8*h),.19,.13),cap(Q,(0,0,0),(.05,0,.8*h),.19,.13),.01))-.012,np.abs(Q[...,0]+.05*np.sin(Q[...,2]*14))-.025,.005),(-.3,-.3,.12),(.3,0,.72*h),P()['lava'],R,res=.014)
def willow(R):
    r=random.Random(5); p=P(); sculpt('tr',lambda Q: smin(cap(Q,(0,0,-.05),(.05,0,1.2),.2,.13),U(*[cap(Q,(math.cos(a)*.38,math.sin(a)*.38,-.03),(0,0,.28),.05,.13) for a in(.3,1.7,2.9,4.1,5.3)]),.1),(-.5,-.5,-.1),(.5,.5,1.4),p['dbark'],R,res=.028); blob('wl',clump(r,(0,0,1.75),.72,26,.18,.24),p['moss'],R,k=.035)
    for i in range(16): a=i*.3927; q=.68+r.uniform(-.06,.06); blob('ws',[(math.cos(a)*q*(1+.03*j),math.sin(a)*q*(1+.03*j),1.62-.15*j,.13-.013*j) for j in range(r.randint(5,8))],p['moss'],R,k=.04,res=.035)
def palm(R,seed,h=2.0,lean=.45,m='jleaf2'):
    r=random.Random(seed); p=P(); pts=[(lean*(i/8)**1.7,0,h*i/8) for i in range(9)]; f=lambda Q: U(*[cap(Q,pts[i],pts[i+1],.145-.008*i+.02,.125-.008*i) for i in range(8)]); sculpt('pt',f,(min(0,lean)-.25,-.25,-.05),(max(0,lean)+.25,.25,h+.2),p['bark'],R,res=.024,smooth=1); t=(pts[-1][0],0,h+.03); fern(R,t,1.15,9,m,seed,.42); fern(R,(t[0],0,t[2]+.05),.85,6,'jleaf',seed+1,.70)
    for a in(3.6,4.7,5.6): sculpt('cc',lambda Q: sphere(Q,(0,0,0),.105),(-.13,)*3,(.13,)*3,p['woodD'],R,res=.02,loc=(t[0]+math.cos(a)*.16,math.sin(a)*.16,h-.10))
def cactus(R,big=True):
    p=P(); rib=lambda Q,cx,cy: .014*np.cos(np.arctan2(Q[...,1]-cy,Q[...,0]-cx)*10)
    if big: sculpt('ca',lambda Q: U(cap(Q,(0,0,0),(0,0,1.55),.25,.22)-rib(Q,0,0),smin(cap(Q,(.1,0,.65),(.52,0,.72),.13),cap(Q,(.52,0,.72),(.55,0,1.22),.135,.12),.06),smin(cap(Q,(-.1,0,.90),(-.46,0,.95),.12),cap(Q,(-.46,0,.95),(-.48,0,1.42),.125,.11),.06)),(-.72,-.35,-.05),(.8,.35,1.9),p['cact'],R,res=.022); [flower(joint('fl',R,(0,0,z-.12)),(x,-.06,0),'petal2') for x,z in((0,1.78),(.55,1.34),(-.48,1.53))]
    else: sculpt('ca',lambda Q: U(ell(Q,(0,0,.24),(.30,.30,.28))-rib(Q,0,0),ell(Q,(.36,-.12,.15),(.19,.19,.18))-rib(Q,.36,-.12)),(-.4,-.4,-.03),(.62,.4,.6),p['cact'],R,res=.018); flower(joint('fl',R,(0,0,.38)),(0,-.04,0),'petal2')
def jungle(R,seed):
    r=random.Random(seed); p=P(); sculpt('tr',lambda Q: smin(cap(Q,(0,0,-.05),(.04,0,1.7),.19,.14),U(*[np.maximum(cap(Q,(math.cos(a)*.62,math.sin(a)*.62,-.05),(0,0,.75),.05,.12),0*Q[...,0]-1) for a in(.2,1.5,2.7,3.9,5.2)]),.08),(-.75,-.75,-.08),(.75,.75,1.9),p['bark'],R,res=.03)
    for i,(c,rr,n) in enumerate((((0,.0,2.15),.72,28),((-.62,-.12,1.72),.46,18),((.62,-.05,1.82),.48,18),((.1,-.5,1.62),.36,14))): blob(f'jl{i}',clump(r,(c[0],c[1],c[2]),rr,n,rr*.27,rr*.36),p['jleaf' if (i+seed)%2 else 'jleaf2'],R,k=.035)
    for i in range(6): a=3.3+i*.5; blob('vn',[(math.cos(a)*.62,math.sin(a)*.5,1.55-.16*j,.05) for j in range(r.randint(3,7))],p['jleaf2'],R,k=.03,res=.024)
    fern(R,(.35,-.42,0),.4,7,'jleaf2',seed)
def obsid(R,s=1,seed=0):
    r=random.Random(seed); p=P()
    for i in range(int(5*s)+1): a=i*2.4; q=.13*math.sqrt(i)*1.3; h=(1.0-.13*i)*s*r.uniform(.8,1.1)*.8+.12; o=joint('ob',R,(math.cos(a)*q*s,math.sin(a)*q*s,0)); o.rotation_euler=rad(-math.sin(a)*22*(i>0),math.cos(a)*22*(i>0),r.uniform(0,90)); lathe([(.17*s,-.05),(.20*s,h*.3),(.11*s,h*.82),(0,h)],p['obs'],o,(0,0,0),6)
N3=dict(crypt=(crypt,45,5.2,4.7),grave=(grave,45,2.6,1.9),gate=(gate,45,5.2,4.8),tent=(tent,45,2.6,2.6),temple=(temple,45,5.3,5.0),stilt=(stilt,45,2.7,2.9),lair=(lair,45,5.4,4.9),eggs=(eggs,45,2.6,2.0),
 dead1=(lambda R:dead(R,3),0,2.6,3.0),dead2=(lambda R:dead(R,8,True),40,2.6,3.0),willow=(willow,0,2.4,2.8),tomb1=(lambda R:(mound(R,.55),tomb(R,(0,.1,.05),-14,1.05)),0,1.4,1.2),tomb2=(lambda R:(mound(R,.6),tomb(R,(-.2,.1,.05),12,.85,1),tomb(R,(.32,-.05,.05),-20,.66),tuft(R,random.Random(3),(-.45,-.25,0),6,.3,'moss')),0,1.6,1.1),
 palm1=(lambda R:palm(R,2),0,2.8,3.4),palm2=(lambda R:palm(R,6,1.6,-.4),0,2.8,3.0),cactus=(cactus,0,1.6,2.2),cactus2=(lambda R:cactus(R,False),0,1.2,.9),redrock1=(lambda R:(rock(R,(0,0,.18),(.40,.34,.32),11,'redr'),rock(R,(.38,-.2,.08),(.18,.17,.15),12,'redr')),0,1.2,.9),redrock2=(lambda R:(rock(R,(-.2,.1,.50),(.62,.52,.85),16,'redr'),rock(R,(.46,-.05,.30),(.50,.44,.48),17,'redr'),rock(R,(-.1,-.5,.12),(.26,.22,.2),18,'redr')),0,2.,1.8),
 jungle1=(lambda R:jungle(R,1),0,2.4,3.3),jungle2=(lambda R:jungle(R,4),70,2.4,3.3),fern1=(lambda R:fern(R,(0,0,0),.62,10,'jleaf2',1),0,1.4,1.1),fern2=(lambda R:(fern(R,(0,0,0),.5,8,'jleaf',4),flower(R,(.22,-.24,0),'red'),flower(R,(-.2,-.28,0),'petal2')),0,1.3,1.),mossrock=(lambda R:(rocks(R,2),blob('ms',[(-.35,.05,1.0,.26),(-.05,.05,.95,.2),(.45,-.05,.66,.22),(-.6,-.1,.8,.16)],P()['jleaf2'],R,k=.05)),0,1.8,1.6),
 char1=(lambda R:dead(R,12,False,'char',True),0,2.6,3.),char2=(lambda R:dead(R,17,False,'char',True,.8),30,2.6,2.8),char3=(lambda R:(dead(R,21,False,'char',True,.65),obsid(joint('o',R,(.5,-.3,0)),.5,3)),80,2.4,2.6),obsid1=(lambda R:obsid(R,.7,1),0,1.4,1.2),obsid2=(lambda R:(rock(R,(0,0,.12),(.42,.36,.26),19,'o0'),rock(R,(.05,-.12,.20),(.18,.16,.16),20,'lava')),0,1.2,.9),obsid3=(lambda R:(obsid(R,1.25,5),rock(R,(.45,-.35,.12),(.3,.26,.24),21,'o1')),0,2.2,2.))
ITEMS.update({n:((lambda R,f=f:(pal3(),f(R))),*v) for n,(f,*v) in N3.items()})
if __name__=='__main__': import sys; go(sys.argv[4:],int(sys.argv[1]),int(sys.argv[2]),1,sys.argv[3])
