"""The other buildings, in the castle/house style. Usage: env2.py <ppu> <samples> <outdir> items..."""
import env; from env import *
P=lambda: env.P_
def pal2():
    g=lambda k,*a,**kw: env.P_.__setitem__(k,mat('x'+k,*a,**kw))
    for i,c in enumerate(('#8a5a34','#9c683c','#7a4c2e')): g(f'w{i}',c,.7,0,.4,.2,edge=0,dark='#36182a')
    for i,c in enumerate(('#7a4fd0','#8c60e6','#673fbb')): g(f'p{i}',c,.5,0,.4,.4,edge=0,dark='#2a1470')
    for i,c in enumerate(('#3b4364','#4a5478','#30375a')): g(f'k{i}',c,.6,0,.4,.3,edge=0,dark='#121430')
    for i,c in enumerate(('#e0a93c','#efbb4c','#cb9330')): g(f't{i}',c,.85,0,.4,.1,edge=0,dark='#7a3f2c')
    g('soil','#8a5836',.95,0,.4,.05,edge=0,dark='#3c1f2a',noise=.35); g('soil2','#a06a40',.95,0,.4,.05,edge=0,dark='#4a2830',noise=.3); g('wheat','#ffd24a',.7,0,.5,.2,edge=0,dark='#b0681f'); g('wheat2','#f5b938',.7,0,.5,.2,edge=0,dark='#a0581f'); g('sack','#e2c48e',.9,0,.4,.1,edge=.3,dark='#7a4e3c')
    g('marble','#fbf6ea',.55,0,.35,.3,edge=0,dark='#9a92c4'); g('pst','#a99cd0',.8,0,.4,.2,edge=0,dark='#443a80'); g('pst2','#c3b8e4',.8,0,.4,.2,edge=0,dark='#54489a'); g('cr','#38c8f5',.2,0,0,.6,edge=0,emit=.9); g('rune','#35e887',.4,0,0,.2,edge=0,emit=.9); g('tealc','#27c2b0',.7,0,.5,.2,edge=0,dark='#0f5f74'); g('steel','#c3cee0',.28,.5,.4,.6,edge=.4,dark='#3b4470'); g('dcream','#b9a48c',.8,0,.35,.15,edge=0,dark='#4a3048',noise=.25,nscale=3)
def roofc(k): p=P(); return [p[k+'0'],p[k+'0'],p[k+'1'],p[k+'2']]
def blues(): p=P(); return [p['b1'],p['b1'],p['b2'],p['b3']]
def gabled(R,w,d,z,h,rise,roof,r,wall='cream',beam='wood',ov=.28,base='stoneD',pos=(0,0),ridge=None,rows=7):
    """walls w(x) by d(y) from z to z+h with the gable on the -y side"""
    p=P(); Q=joint('gb',R,(*pos,0)); rb((w+.2,d+.2,z+.12),p[base],Q,(0,0,(z+.12)/2-.04),bev=.06); stones(p['stone'],Q,'-y',w+.1,max(.2,z),.04,d/2+.1,5,r); stones(p['stone'],Q,'-x',d+.1,max(.2,z),.04,w/2+.1,6,r)
    rb((w,d,h),p[wall],Q,(0,0,z+h/2),bev=.04); zt=z+h; zr=zt+rise; poly('g',[(-w/2,-d/2,zt-.03),(w/2,-d/2,zt-.03),(0,-d/2,zr-.08),(-w/2,d/2,zt-.03),(w/2,d/2,zt-.03),(0,d/2,zr-.08)],[(0,1,2),(3,5,4)],p[wall],Q,smooth=False)
    for x,y in((-w/2,-d/2),(w/2,-d/2),(-w/2,d/2)): rb((.14,.14,h),p[beam],Q,(x,y,z+h/2),bev=.03)
    rb((w+.16,.15,.13),p[beam],Q,(0,-d/2-.01,zt),bev=.03); rb((.15,d+.1,.13),p[beam],Q,(-w/2-.01,0,zt),bev=.03)
    k=rise/(w/2); e=w/2+ov; z0=zt-ov*k+.06; z1=zr+.06; y0,y1=-d/2-.2,d/2+.2; c=max(5,round((y1-y0)/.25))
    shing(roof,Q,(-e,y1,z0),(-e,y0,z0),(0,y1,z1),(0,y0,z1),rows,c,rnd=r); shing(roof,Q,(e,y0,z0),(e,y1,z0),(0,y0,z1),(0,y1,z1),rows,c,rnd=r)
    poly('un',[(-e,y0,z0),(e,y0,z0),(0,y0,z1),(-e,y1,z0),(e,y1,z0),(0,y1,z1)],[(0,2,5,3),(1,4,5,2)],p['woodD'],Q,smooth=False,solid=.05)
    for s in(-1,1): o=rb((.13,.13,math.hypot(e,z1-z0)+.06),p[beam],Q,(s*e/2,y0,(z0+z1)/2-.02),bev=.035); o.rotation_euler=(0,-s*math.atan2(e,z1-z0),0)
    n=round((y1-y0)/.27)
    for i in range(n): rb((.24,(y1-y0)/n*1.12,.15),ridge or roof[2],Q,(0,y0+(i+.5)*(y1-y0)/n,z1+.07),bev=.06)
    return Q
def crate(R,c,s,yaw=0):
    p=P(); q=joint('cr',R,(c[0],c[1],c[2]+s/2)); q.rotation_euler=rad(0,0,yaw); rb((s*.92,)*3,p['wood'],q,bev=.02)
    for a in(-1,1):
        for b in(-1,1): rb((s*.16,s*.16,s),p['woodD'],q,(a*s*.44,b*s*.44,0),bev=.02); rb((s,s*.16,s*.16),p['woodD'],q,(0,a*s*.44,b*s*.44),bev=.02); rb((s*.16,s,s*.16),p['woodD'],q,(a*s*.44,0,b*s*.44),bev=.02)
def sack(R,c,s=1,tilt=0):
    q=joint('sa',R,c); q.scale=(s,)*3; q.rotation_euler=rad(tilt,0,40*tilt); sculpt('sk',lambda P_: smin(smax(ell(P_,(0,0,.17),(.19,.17,.21)),-P_[...,2],.04),smin(ell(P_,(0,0,.38),(.045,.045,.05)),ell(P_,(0,0,.46),(.10,.09,.05)),.03),.05),(-.25,-.25,-.03),(.25,.25,.55),P()['sack'],q,res=.018); sculpt('skt',lambda P_: torus(P_,(0,0,.395),.06,.022),(-.12,-.12,.33),(.12,.12,.45),P()['woodD'],q,res=.012)
def disc(R,loc,rot,rings):
    q=joint('dc',R,loc); q.rotation_euler=rot
    for i,(r,m) in enumerate(rings): lathe([(r,-.05-.012*i),(r,.05+.012*i),(0,.05+.012*i)],P()[m],q,n=28)
    return q
def bush(R,x,y,s=.24,m='leaf',seed=0): blob('b',clump(random.Random(seed),(x,y,s*.5),s,12,s*.35,s*.46),P()[m],R,k=.02,res=.024)
def dirt(R,r=1.6): sculpt('dt',lambda Q: ell(Q,(0,0,-.02),(r,r,.07))+.02*np.sin(np.arctan2(Q[...,1],Q[...,0])*5),(-r-.1,-r-.1,-.03),(r+.1,r+.1,.1),P()['dirt'],R,res=.04)
def tball(R,loc,r,m='gold',tip=True): lathe([(0,0),(r*.6,0),(r*.4,r*.5),(r,r*1.2),(r*.7,r*2),(0,r*2.6)],P()[m],R,loc)
def farm(R):
    p=P(); r=random.Random(4); rb((2.35,2.35,.14),p['soil'],R,(0,0,.03),bev=.06)
    for i in range(6):
        x=-.95+i*.38; sculpt('fr',lambda Q: ell(Q,(0,0,0),(.15,1.10,.10)),(-.2,-1.15,-.02),(.2,1.15,.14),p['soil2'],R,res=.03,loc=(x,0,.09))
        for j in range(11):
            y=-1.0+j*.2+r.uniform(-.03,.03); 
            for k in range(3):
                h=r.uniform(.30,.40); a=r.uniform(-.09,.09); b=r.uniform(-.09,.09); q=(x+r.uniform(-.07,.07),y+r.uniform(-.06,.06),.14); t=(q[0]+a,q[1]+b,q[2]+h); log(R,q,t,.013,'wheat2'); o=rb((.075,.075,.19),p['wheat'] if (i+k)%2 else p['wheat2'],R,(t[0],t[1],t[2]+.03),bev=.035); o.rotation_euler=(b*2,a*2,r.uniform(0,3))
    for f in(0,1):
        for i in range(5): t=-1.2+i*.6; q=(t,1.24) if f==0 else (1.24,t); rb((.10,.10,.5),p['woodD'],R,(*q,.24),bev=.03)
        for z in(.2,.38): rb((2.5,.06,.08) if f==0 else (.06,2.5,.08),p['wood'],R,(0,1.24,z) if f==0 else (1.24,0,z),bev=.02)
    # scarecrow
    q=joint('sc',R,(.62,.72,0)); q.rotation_euler=rad(0,0,-45); log(q,(0,0,0),(0,0,1.0),.045,'woodD'); log(q,(-.38,0,.72),(.38,0,.72),.035,'woodD'); sculpt('sb',lambda Q: smin(cap(Q,(0,0,.45),(0,0,.72),.17,.12),cap(Q,(-.28,0,.72),(.28,0,.72),.07),.08),(-.4,-.25,.2),(.4,.25,.9),p['red'],q,res=.02); sculpt('sh',lambda Q: ell(Q,(0,0,.98),(.16,.15,.16)),(-.2,-.2,.75),(.2,.2,1.2),p['sack'],q,res=.018); lathe([(.30,1.06),(.28,1.09),(.14,1.12),(.05,1.36),(0,1.38)],p['t0'],q)
    for s in(-1,1): sculpt('se',lambda Q: sphere(Q,(s*.06,-.14,1.0),.022),(-.1,-.2,.95),(.1,-.1,1.05),p['dark'],q,res=.008); 
    for s in(-1,1): 
        for k in range(4): log(q,(s*.36,0,.72),(s*(.46+.02*k),-.03+.03*k,.66+.05*k),.011,'wheat')
def lumber(R):
    p=P(); r=random.Random(6); dirt(R,1.65); gabled(R,1.35,1.5,.2,.85,.85,roofc('w'),r,'t2' if 0 else 'cream',pos=(.25,.25)); Q=R
    door(R,.25,.5,.46,.78,.18)
    # saw frame on the left face
    q=joint('sw',R,(-1.08,.42,.55)); q.rotation_euler=(0,0,-math.pi/2); n=16; vs=[(0,0,0)]; 
    for i in range(n*2): a=math.pi*i/n; rr=.46 if i%2==0 else .37; vs.append((rr*math.cos(a+.0),0,rr*math.sin(a)))
    poly('saw',vs,[(0,i+1,(i+1)%(n*2)+1) for i in range(n*2)],p['steel'],q,solid=.035,smooth=False); disc(q,(0,0,0),(math.pi/2,0,0),((.13,'red'),(.06,'gold'))); rb((1.25,.16,.14),p['woodD'],q,(0,.0,-.12),bev=.03); 
    for s in(-1,1): rb((.13,.2,.62),p['woodD'],q,(s*.55,0,-.36),bev=.03)
    log(R,(-.92,-.62,.46),(-.60,-.62+.3,.46),.0001)
    for x,y,z in((-.95,-.95,.13),(-.68,-.95,.13),(-.41,-.95,.13),(-.815,-.95,.36),(-.545,-.95,.36),(-.68,-.95,.59)): 
        o=joint('lg',R,(x,y+.1,z)); o.rotation_euler=rad(90,0,0); lathe([(0,-.42),(.13,-.42),(.13,.42),(0,.42)],p['bark'],o,n=18); lathe([(0,.424),(.112,.424)],p['cut'],o,n=18); lathe([(0,.428),(.06,.428)],p['wood'],o,n=18)
    rb((.34,.34,.26),p['bark'],R,(.95,-.88,.12),bev=.09); rb((.28,.28,.02),p['cut'],R,(.95,-.88,.255),bev=.01); log(R,(1.12,-.98,.62),(.95,-.88,.30),.025,'wood'); o=rb((.05,.22,.13),p['steel'],R,(.94,-.88,.31),bev=.02); o.rotation_euler=rad(20,0,30)
def granary(R):
    p=P(); r=random.Random(7); dirt(R,1.45)
    lathe([(.0,.0),(.92,0),(.92,.22),(.80,.28),(.86,1.0),(.84,1.35),(0,1.35)],p['cream'],R,(.15,.15,0)); lathe([(.90,-.02),(.95,0),(.95,.24),(.84,.30)],p['stoneD'],R,(.15,.15,0))
    for a in [i*math.pi/6 for i in range(12)]: c,s=math.cos(a),math.sin(a); o=rb((.11,.10,1.08),p['wood'],R,(.15+c*.85,.15+s*.85,.82),bev=.03); o.rotation_euler=(0,0,a)
    for z in(.55,1.05): lathe([(.87,z-.05),(.90,z-.05),(.90,z+.05),(.87,z+.05)],p['woodD'],R,(.15,.15,0))
    coneroof(roofc('t'),R,(.15,.15,1.28),1.18,1.10,7,.08,r,.12); tball(R,(.15,.15,2.36),.10); 
    door(R,.15,.72,.44,.72,.22)
    q=joint('hc',R,(-.70,.15,.80)); q.rotation_euler=(0,0,-math.pi/2); rb((.42,.1,.40),p['woodD'],q,(0,.02,0),bev=.03); rb((.30,.12,.28),p['dark'],q,(0,0,0),bev=.02); sculpt('gr',lambda Q: smin(ell(Q,(0,-.08,-.08),(.14,.12,.07)),ell(Q,(0,-.28,-.70),(.30,.24,.18)),.02),(-.35,-.6,-.82),(.35,.1,.05),p['wheat'],q,res=.024); poly('ch',[(-.13,-.02,-.12),(.13,-.02,-.12),(.11,-.30,-.42),(-.11,-.30,-.42)],[(0,1,2,3)],p['wood'],q,solid=.05,smooth=False)
    sack(R,(.95,-.85,0),1.05); sack(R,(.60,-1.05,0),.9); sack(R,(1.12,-.45,0),.85); sack(R,(-.45,-1.05,0),1.0,8)
def mine(R):
    p=P(); r=random.Random(8); dirt(R,1.6)
    for i,(c,s) in enumerate((((.35,.45,.62),(1.0,.95,1.25)),((-.35,.55,.42),(.80,.75,.85)),((.95,-.15,.32),(.58,.60,.68)),((.1,.95,.5),(.8,.6,.9)))): rock(R,c,s,60+i,'rock',.04)
    q=joint('en',R,(-.02,-.62,0)); rb((.92,.5,1.0),p['dark'],q,(0,.2,.5),bev=.06)
    for s in(-1,1): rb((.17,.22,1.12),p['wood'],q,(s*.47,-.08,.56),bev=.04); rb((.09,.12,.34),p['woodD'],q,(s*.33,-.10,.98),bev=.02).rotation_euler=(0,s*-.8,0)
    rb((1.36,.26,.20),p['wood'],q,(0,-.08,1.2),bev=.05); rb((1.1,.6,.09),p['woodD'],q,(0,.12,1.33),bev=.03)
    for s in(-1,1): rb((.05,1.35,.05),p['iron'],q,(s*.17,-.38,.10),bev=.015)
    for i in range(6): rb((.56,.10,.06),p['woodD'],q,(0,.1-i*.21,.06),bev=.02)
    c=joint('ct',R,(-.02,-1.18,.16)); poly('cb',[(-.24,-.28,.06),(.24,-.28,.06),(.24,.28,.06),(-.24,.28,.06),(-.32,-.36,.42),(.32,-.36,.42),(.32,.36,.42),(-.32,.36,.42)],[(0,3,2,1),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],p['iron'],c,solid=.05,smooth=False)
    for a in(-1,1): rb((.70,.06,.07),p['steel'],c,(0,a*.37,.42),bev=.02); rb((.06,.78,.07),p['steel'],c,(a*.33,0,.42),bev=.02)
    for a in(-1,1):
        for b in(-1,1): o=lathe([(0,-.03),(.10,-.03),(.10,.03),(0,.03)],p['woodD'],c,(a*.20,b*.20,.04),16); o.rotation_euler=(0,math.pi/2,0)
    for i in range(9): a=i*2.4; rr=.21*math.sqrt(i/9); s=r.uniform(.11,.15); rock(c,(rr*math.cos(a)*1.1,rr*math.sin(a)*1.1,.46+.10*(1-i/9)),(s,s,s),700+i,'au',.018)
    q=joint('ln',R,(-.72,-.88,0)); log(q,(0,0,0),(0,0,.95),.045,'woodD'); log(q,(0,0,.9),(-.2,-.05,.92),.03,'woodD'); rb((.13,.13,.18),p['win'],q,(-.2,-.05,.74),bev=.03); lathe([(.12,.83),(.02,.92),(0,.92)],p['iron'],q,(-.2,-.05,0),8)
    log(R,(.85,-1.02,.02),(1.02,-.72,.66),.03,'wood'); sculpt('pk',lambda Q: smax(np.abs(np.sqrt(Q[...,0]**2+(Q[...,2]+.45)**2)-.47)-.035*(1-np.abs(Q[...,0])/.30),np.maximum(np.abs(Q[...,1])-.03,-.1-Q[...,2]),.01)*.7,(-.32,-.06,-.15),(.32,.06,.08),p['steel'],R,res=.012,loc=(1.02,-.72,.66)); tuft(R,r,(-1.2,-.3,0),6,.3)
def ring_crenel(R,c,rad_,z,n,m='stone2',s=(.24,.17,.24)):
    for i in range(n): a=2*math.pi*(i+.5)/n; o=rb(s,P()[m],R,(c[0]+rad_*math.cos(a),c[1]+rad_*math.sin(a),z),bev=.045); o.rotation_euler=(0,0,a+math.pi/2)
def towerstones(R,c,rad_,z0,z1,n,r,m='stone2'):
    for k in range(n): a=r.uniform(math.pi*.85,math.pi*1.95); q=rad_(0) if callable(rad_) else rad_; z=z0+int(r.uniform(0,(z1-z0)/.19))*.19; q=rad_(z) if callable(rad_) else rad_; o=rb((.28,.08,.16),P()[m],R,(c[0]+math.cos(a)*q,c[1]+math.sin(a)*q,z),bev=.03); o.rotation_euler=(0,0,a+math.pi/2)
def slit(R,c,q,a,z,h=.36,m='win'): o=joint('sl',R,(c[0]+math.cos(a)*q,c[1]+math.sin(a)*q,z)); o.rotation_euler=(0,0,a+math.pi/2); rb((.15,.10,h),P()[m],o,bev=.03); rb((.28,.08,h+.13),P()['stoneD'],o,(0,.02,0),bev=.04); return o
def guard(R):
    p=P(); r=random.Random(11); lathe([(.98,0),(.98,.20),(.86,.28),(.74,.5),(.70,1.95),(.90,2.18),(.94,2.42),(0,2.42)],p['stone'],R); towerstones(R,(0,0),.725,.5,1.9,16,r); lathe([(.94,2.24),(.98,2.28),(.98,2.38),(.94,2.44)],p['gold'],R); ring_crenel(R,(0,0),.85,2.54,12)
    for a in [math.pi/4+i*math.pi/2 for i in range(4)]: rb((.12,.12,.80),p['woodD'],R,(math.cos(a)*.60,math.sin(a)*.60,2.8),bev=.03)
    coneroof(blues(),R,(0,0,3.12),1.02,1.05,6,rnd=r); lathe([(.98,3.10),(0,3.16)],p['woodD'],R); tball(R,(0,0,4.12),.08); flag(R,(0,0,4.25),'red',.62,.55)
    door(R,0,.80,.46,.74,.12); slit(R,(0,0),.71,-math.pi/2,1.45); slit(R,(0,0),.71,math.pi,1.45); slit(R,(0,0),.73,math.pi,.85)
    torch(R,(.55,-.98),.7); bush(R,-.98,-.35,.22,seed=2); barrel(R,(-.72,-.78,0),.85)
def swordx(q,s=1):
    p=P()
    for a in(-1,1): o=joint('sx',q); o.rotation_euler=(0,a*.75,0); rb((.075*s,.03,.62*s),p['steel'],o,(0,-.02*a,.05*s),bev=.012); rb((.24*s,.05,.05*s),p['gold'],o,(0,-.02*a,-.22*s),bev=.015); rb((.05*s,.05,.15*s),p['woodD'],o,(0,-.02*a,-.31*s),bev=.015)
def shield(R,loc,rot,s=1):
    p=P(); q=joint('sh',R,loc); q.rotation_euler=rot; q.scale=(s,)*3; f=lambda Q,k=0: np.maximum(np.maximum(np.abs(Q[...,0])-(np.where(Q[...,2]>0,.30,.30*np.sqrt(np.clip(1-(Q[...,2]/.46)**2,0,1)))-k),Q[...,2]-.26+k),-.46+k-Q[...,2])*.8; sculpt('s1',lambda Q: smax(f(Q),np.abs(Q[...,1])-.04,.02),(-.36,-.1,-.5),(.36,.1,.32),p['gold'],q,res=.018); sculpt('s2',lambda Q: smax(f(Q,.05),np.abs(Q[...,1]+.02)-.05,.02),(-.36,-.1,-.5),(.36,.1,.32),p['red'],q,res=.018); return q
def barracks(R):
    p=P(); r=random.Random(12); rb((2.75,2.55,.2),p['stoneD'],R,(0,0,.06),bev=.07); gabled(R,1.75,2.1,.2,1.15,.95,blues(),r,'stone2',pos=(.22,.1),rows=8); 
    # front corner towers
    for x,y in((-.72,-.98),(1.16,-.98)):
        lathe([(.42,0),(.42,.22),(.35,.30),(.34,1.72),(.44,1.84),(.45,2.0),(0,2.0)],p['stone'],R,(x,y,0)); ring_crenel(R,(x,y),.38,2.08,8,s=(.17,.13,.18)); towerstones(R,(x,y),.345,.45,1.6,7,r); slit(R,(x,y),.345,-math.pi/2 if x>0 else math.pi,1.3,.28)
    door(R,.22,.99,.72,.98,.1); q=joint('em',R,(.22,-1.10,1.62)); shield(q,(0,.02,.0),(0,0,0),.72); swordx(q,1.0)
    stones(p['stone'],R,'-x',1.6,1.0,.3,.67,9,r); window(R,'-x',.25,.90,.68,.26,.34); 
    q=joint('bn',R,(-.74,.82,.95)); q.rotation_euler=(0,0,-math.pi/2); poly('bnr',[(-.17,0,.38),(.17,0,.38),(.17,0,-.25),(0,0,-.40),(-.17,0,-.25)],[(0,1,2,3,4)],p['red'],q,solid=.03,smooth=False); rb((.46,.07,.06),p['gold'],q,(0,0,.39),bev=.02); flag(R,(.22,-1.12,2.42),'red',.7,.6)
    # training dummy + rack
    q=joint('dm',R,(-1.18,.42,0)); q.rotation_euler=rad(0,0,-60); log(q,(0,0,0),(0,0,.95),.05,'woodD'); log(q,(-.32,0,.66),(.32,0,.66),.04,'woodD'); sculpt('db',lambda Q: smin(ell(Q,(0,0,.55),(.18,.15,.24)),ell(Q,(0,0,.93),(.13,.13,.14)),.03),(-.25,-.2,.25),(.25,.2,1.12),p['sack'],q,res=.02); 
    q=joint('rk',R,(-1.18,-.42,0)); q.rotation_euler=(0,0,-math.pi/2); rb((.75,.07,.07),p['wood'],q,(0,0,.5),bev=.02)
    for s in(-1,1): rb((.08,.08,.6),p['woodD'],q,(s*.36,0,.3),bev=.02)
    for i in range(3): x=-.2+i*.2; log(q,(x,-.16,0),(x,-.02,.95),.022,'wood'); o=rb((.07,.03,.2),p['steel'],q,(x,.0,1.02),bev=.02)
def target(R,loc,yaw,s=1):
    q=joint('tg',R,loc); q.rotation_euler=rad(0,0,yaw); q.scale=(s,)*3
    for a in(-1,1): log(q,(a*.36,-.12,0),(a*.06,.06,1.12),.035,'woodD')
    log(q,(0,.45,0),(0,.06,1.1),.035,'woodD'); d=disc(q,(0,-.06,.66),(math.radians(78),0,0),((.44,'t0'),(.40,'petal'),(.31,'red'),(.21,'petal'),(.11,'red')))
    for x,z in((.06,.05),(-.12,.14)): log(d,(x,z,.05),(x*1.2,z*1.2,.36),.014,'wood'); rb((.07,.012,.10),env.P_['b2'],d,(x*1.2,z*1.2,.34),bev=.004); rb((.012,.07,.10),env.P_['b2'],d,(x*1.2,z*1.2,.34),bev=.004)
def archery(R):
    p=P(); r=random.Random(13); dirt(R,1.85); gabled(R,1.35,1.7,.2,.95,.80,blues(),r,pos=(.62,.30)); door(R,.62,.56,.46,.80,.18)
    q=joint('bw',R,(.62,-.68,1.52)); sculpt('bow',lambda Q: smax(np.abs(np.sqrt((Q[...,0]*1.0)**2+(Q[...,2]+.22)**2)-.40)-.035,np.maximum(np.abs(Q[...,1])-.035,-.04-Q[...,2]),.01),(-.45,-.06,-.1),(.45,.06,.25),p['wood'],q,res=.014); rb((.70,.02,.02),p['petal'],q,(0,0,-.03),bev=.005); log(q,(0,-.03,-.20),(0,-.03,.32),.018,'woodD'); rb((.09,.03,.10),p['gold'],q,(0,-.03,.34),bev=.02)
    target(R,(-.78,.60,0),-55,1.0); target(R,(-.95,-.42,0),-50,.92)
    # straw bales, fence and quiver barrel
    for x,y,z,yw in((-.25,-1.02,.16,10),(-.20,-1.0,.46,-14),(-.80,1.25,.16,40)): o=joint('ha',R,(x,y,z)); o.rotation_euler=rad(0,0,yw); rb((.56,.36,.30),p['t1'],o,bev=.07); [rb((.05,.38,.32),p['woodD'],o,(s*.15,0,0),bev=.02) for s in(-1,1)]
    barrel(R,(1.15,-.92,0),1.0); [log(R,(1.15+.05*math.cos(a),-.92+.05*math.sin(a),.3),(1.15+.13*math.cos(a),-.92+.13*math.sin(a),.78),.013,'wood') or rb((.05,.05,.12),p['red'] if i%2 else p['b2'],R,(1.15+.13*math.cos(a),-.92+.13*math.sin(a),.76),bev=.01) for i,a in enumerate((0,1.3,2.6,3.9,5.2))]; bush(R,1.5,-.45,.2,seed=5); flag(R,(.62,-.68,1.98),'red',.7,.5)
def wizard(R):
    p=P(); r=random.Random(14); prof=[(.92,0),(.92,.18),(.78,.30),(.62,.6),(.55,1.3),(.56,1.75),(.78,2.0),(.80,2.55),(.86,2.62),(0,2.62)]; lathe(prof,p['pst'],R); q=lambda z: float(np.interp(z,[.3,.6,1.3,1.75],[.78,.62,.55,.56]))+.02; towerstones(R,(0,0),q,.42,1.7,16,r,'pst2'); lathe([(.80,2.02),(.84,2.06),(.84,2.14),(.80,2.18)],p['gold'],R); lathe([(.95,.14),(.97,.18),(.95,.24)],p['gold'],R)
    # crooked hat roof
    n=10
    for i in range(n):
        v=i/n; rr=1.08*(1-v)**1.05+.05; cx,cy=.0+.42*v**2.4,-.0-.30*v**2.4; z=2.62+1.85*v; k=max(6,round(2*math.pi*rr/.25)); sl=math.atan2(1.85,1.08)
        for j in range(k): a=2*math.pi*(j+.5*(i%2))/k; o=rb((round(2*math.pi*rr/k*1.04/.02)*.02,.30,.06),r.choice(roofc('p')),R,(cx+rr*math.cos(a),cy+rr*math.sin(a),z+.08),bev=.03); o.rotation_euler=Euler((sl-.1,0,a+math.pi/2),'XYZ')
    sculpt('cor',lambda Q: smin(cap(Q,(0,0,2.75),(.10,-.07,3.7),.80,.26),cap(Q,(.10,-.07,3.7),(.40,-.28,4.45),.26,.05),.1),(-1,-1,2.6),(1,1,4.6),p['p2'],R,res=.05); tball(R,(.42,-.30,4.44),.09)
    for a in(-math.pi/2,math.pi,-math.pi*.75): slit(R,(0,0),.80,a,2.32,.32,'cr')
    slit(R,(0,0),.57,math.pi,1.15,.34,'cr'); door(R,0,.74,.46,.80,.14)
    # floating crystals
    for x,y,z,s in((-1.15,-.55,1.05,1.0),(.72,-1.05,1.35,.75),(-.55,-1.15,.55,.6)): o=joint('cy',R,(x,y,z)); o.scale=(s,)*3; o.rotation_euler=(.15,.2,.4); poly('c',[(math.cos(i*math.pi/3)*.14,math.sin(i*math.pi/3)*.14,0) for i in range(6)]+[(0,0,.34),(0,0,-.24)],[(i,(i+1)%6,6) for i in range(6)]+[((i+1)%6,i,7) for i in range(6)],p['cr'],o,smooth=False)
    o=joint('bk',R,(.95,-.55,0)); [rb(s,p[m],o,l,bev=.02) for s,m,l in(((.32,.24,.08),'red',(0,0,.05)),((.30,.23,.08),'b1',(.02,.01,.13)),((.26,.2,.07),'gold',(-.01,0,.205)))]
def thieves(R):
    p=P(); r=random.Random(15); dirt(R,1.6); Q=joint('tilt',R); Q.rotation_euler=rad(0,2.5,0); gabled(Q,1.55,1.65,.14,.80,1.0,roofc('k'),r,'dcream','woodD',pos=(.2,.2),base='stoneD'); door(Q,.2,.64,.50,.74,.10)
    window(R,'-x',.45,.62,.60,.26,.26); o=rb((.42,.04,.07),p['woodD'],R,(-.68,.45,.66),bev=.02); o.rotation_euler=(.5,0,math.pi/2); o=rb((.42,.04,.07),p['woodD'],R,(-.68,.45,.60),bev=.02); o.rotation_euler=(-.4,0,math.pi/2)
    # patched awning, hanging sign with a dagger
    q=joint('sg',Q,(.72,-.86,1.42)); log(q,(0,.22,0),(0,-.32,0),.03,'woodD'); o=joint('sb',q,(0,-.18,-.27)); o.rotation_euler=(0,0,math.pi/2*0); rb((.36,.06,.38),p['woodD'],o,bev=.04); rb((.07,.03,.22),p['steel'],o,(0,-.05,-.04),bev=.02); rb((.17,.04,.045),p['gold'],o,(0,-.05,.07),bev=.01); rb((.045,.04,.10),p['tealc'],o,(0,-.05,.13),bev=.01)
    poly('aw',[(-.32,-.66,1.02),(.62,-.66,1.02),(.66,-1.10,.80),(.16,-1.13,.76),(-.36,-1.10,.80)],[(0,1,2,3,4)],p['tealc'],R,solid=.04,smooth=False); 
    for x in(-.34,.64): log(R,(x,-1.09,0),(x,-1.09,.8),.03,'woodD')
    crate(R,(-.75,-.88,0),.42,20); crate(R,(-.80,-.82,.42),.30,-15); crate(R,(-1.02,-.35,0),.36,5); barrel(R,(1.12,-.72,0),1.05); barrel(R,(1.32,-.38,0),.9)
    q=joint('ln',R,(-.52,-1.22,0)); rb((.14,.14,.18),p['rune'],q,(0,0,.13),bev=.03); lathe([(.12,.22),(.03,.31),(0,.31)],p['iron'],q,n=8)
    o=joint('lt',R,(.98,-1.12,0)); sack(o,(0,0,0),.75,6); [rock(o,(.18+.07*math.cos(i*2.1),-.05+.07*math.sin(i*2.1),.04),(.045,.045,.03),900+i,'au',.012) for i in range(5)]
    for x,y in((.95,.25),): rb((.28,.28,.75),p['stoneD'],R,(x,y+.3,1.95),bev=.05); 
def grove(R):
    p=P(); r=random.Random(16); sculpt('md',lambda Q: ell(Q,(0,0,-.03),(1.55,1.55,.12))+.03*np.sin(np.arctan2(Q[...,1],Q[...,0])*7),(-1.7,-1.7,-.03),(1.7,1.7,.14),mat('moss','#58a02c',.8,0,.3,.1,edge=0,dark='#2c6a35',noise=.5,nscale=2.2),R,res=.04)
    tr=lambda Q: smin(smin(cap(Q,(0,.15,-.05),(.04,.15,1.35),.50,.30),U(*[cap(Q,(math.cos(a)*.95,.15+math.sin(a)*.95,.0),(0,.15,.55),.09,.28) for a in(.2,1.3,2.4,3.35,4.15,5.35)]),.14),U(cap(Q,(0,.15,1.2),(.70,.0,1.85),.17,.09),cap(Q,(0,.15,1.2),(-.65,.05,1.8),.17,.09)),.1)+.02*np.abs(np.sin(np.arctan2(Q[...,1]-.15,Q[...,0])*6+Q[...,2]*2))
    sculpt('tr',tr,(-1.1,-1,-.05),(1.1,1.2,2.0),p['bark'],R,res=.03); rnd=random.Random(5)
    for i,(c,rr,n) in enumerate((((0,.15,2.45),.95,40),((-.78,.0,1.98),.60,24),((.80,-.05,2.02),.60,24),((.05,-.45,1.98),.52,20))): blob(f'lv{i}',clump(rnd,c,rr,n,rr*.25,rr*.34),p['leaf' if i%2==0 else 'leaf2'],R,k=.04,res=.032)
    q=joint('dr',R,(.0,-.40,.10)); rb((.42,.2,.52),p['dark'],q,(0,0,.28),bev=.05); lathe([(0,0),(.21,0)],p['dark'],q,(0,-.101,.54)).rotation_euler=(math.pi/2,0,0); sculpt('ar',lambda Q: smax(np.abs(np.maximum(np.abs(Q[...,0])-.0,0)*0+np.where(Q[...,2]>.5,np.sqrt(Q[...,0]**2+(Q[...,2]-.5)**2),np.abs(Q[...,0]))-.26)-.05,np.maximum(np.abs(Q[...,1]+.05)-.10,-Q[...,2]),.03),(-.4,-.25,-.02),(.4,.15,.9),p['wood'],q,res=.018); rb((.30,.03,.36),p['rune'],q,(0,-.09,.24),bev=.03)
    for i,a in enumerate((math.pi*1.02,math.pi*1.22,math.pi*1.42,math.pi*1.62,math.pi*1.82,math.pi*2.0)):
        if i in(3,) : continue
        x,y=math.cos(a)*1.38,math.sin(a)*1.38; h=(.80,.62,.72,0,.66,.80)[i]; o=joint('ss',R,(x,y,0)); o.rotation_euler=(r.uniform(-.08,.08),r.uniform(-.08,.08),a+math.pi/2); rb((.36,.24,h),p['stone'],o,(0,0,h/2),bev=.08); sculpt('ru',lambda Q: U(np.sqrt((np.sqrt(Q[...,0]**2+Q[...,2]**2)-.085)**2+Q[...,1]**2)-.02,sphere(Q,(0,0,0),.032),*[cap(Q,(math.cos(k)*.085,0,math.sin(k)*.085),(math.cos(k)*.135,0,math.sin(k)*.135),.014) for k in(.5,2.6,4.7)]),(-.17,-.04,-.17),(.17,.04,.17),p['rune'],o,res=.011,loc=(0,-.12,h*.56))
    for x,y in((.35,-1.2),(-.3,-1.0),(-1.05,-.05),(1.1,-.75)): flower(R,(x,y,0),r.choice(('petal','petal2'))); tuft(R,r,(x+.15,y+.1,.02),5,.24)
    for i in range(3): lathe([(.05,0),(.045,.14),(.0,.14)],p['cream'],R,(-.55+.14*i,-.72-.05*(i%2),.08),10); sculpt('mu',lambda Q: smax(ell(Q,(0,0,0),(.11,.11,.09)),-Q[...,2]-.02,.01),(-.13,)*3,(.13,)*3,p['red'],R,res=.014,loc=(-.55+.14*i,-.72-.05*(i%2),.23))
def sanctum(R):
    p=P(); r=random.Random(17); rb((2.45,2.75,.16),p['stoneD'],R,(.05,.1,.05),bev=.06); rb((2.2,2.5,.16),p['stone2'],R,(.05,.1,.18),bev=.05); gabled(R,1.55,2.0,.26,1.15,1.05,blues(),r,'marble','gold',pos=(.1,.2),ridge=p['gold'],rows=8)
    # bell spire over the front
    c=(.1,-.55); rb((.86,.86,2.35),p['marble'],R,(*c,1.35),bev=.05); rb((1.02,1.02,.12),p['gold'],R,(*c,2.42),bev=.03)
    for x in(-.36,.36):
        for y in(-.36,.36): rb((.17,.17,.62),p['marble'],R,(c[0]+x,c[1]+y,2.78),bev=.04)
    lathe([(.05,.30),(.12,.26),(.16,.08),(.21,0),(0,0)],p['gold'],R,(*c,2.62)); rb((1.0,1.0,.11),p['gold'],R,(*c,3.12),bev=.03); e=.62; z0,z1=3.14,4.45; q=[(c[0]+a*e,c[1]+b*e,z0) for a,b in((-1,-1),(1,-1),(1,1),(-1,1))]; w=[(c[0]+a*.03,c[1]+b*.03,z1) for a,b in((-1,-1),(1,-1),(1,1),(-1,1))]
    for i in range(4): shing(blues(),R,q[i],q[(i+1)%4],w[i],w[(i+1)%4],7,5,rnd=r); poly('u',[q[i],q[(i+1)%4],w[(i+1)%4],w[i]],[(0,1,2,3)],p['b3'],R,smooth=False)
    tball(R,(*c,4.40),.09); o=joint('sun',R,(*c,4.85)); o.rotation_euler=(0,0,math.radians(-45)); sculpt('sn',lambda Q: U(ell(Q,(0,0,0),(.13,.05,.13)),*[cap(Q,(math.cos(a)*.14,0,math.sin(a)*.14),(math.cos(a)*.27,0,math.sin(a)*.27),.035,.008) for a in [i*math.pi/4 for i in range(8)]]),(-.3,-.08,-.3),(.3,.08,.3),p['gold'],o,res=.014)
    door(R,.1,.99,.52,.92,.26)
    q=joint('rw',R,(.1,-.99,1.78)); disc(q,(0,0,0),(math.pi/2,0,0),((.27,'gold'),(.215,'cr'))); [setattr(rb((.035,.05,.42),p['gold'],q,(0,-.07,0),bev=.01),'rotation_euler',(0,a,0)) for a in(0,math.pi/4,math.pi/2,-math.pi/4)]
    q=joint('rx',R,(-.34,-.55,1.78)); q.rotation_euler=(0,0,-math.pi/2); disc(q,(0,0,0),(math.pi/2,0,0),((.24,'gold'),(.19,'cr'))); [setattr(rb((.03,.05,.36),p['gold'],q,(0,-.07,0),bev=.01),'rotation_euler',(0,a,0)) for a in(0,math.pi/4,math.pi/2,-math.pi/4)]
    for y in(.25,.80): 
        q=joint('sw',R,(-.70,y,.95)); q.rotation_euler=(0,0,-math.pi/2); rb((.24,.06,.52),p['cr'],q,bev=.03); rb((.36,.05,.66),p['gold'],q,(0,.02,0),bev=.05); rb((.03,.09,.52),p['gold'],q,bev=.01); rb((.24,.09,.03),p['gold'],q,bev=.01)
    for x in(-.62,.82): lathe([(.12,0),(.14,.05),(.07,.12),(.07,.42),(.16,.5),(.13,.52),(0,.50)],p['marble'],R,(x,-1.18,.0)); sculpt('fl',lambda Q: smin(ell(Q,(0,0,.08),(.08,.08,.09)),cap(Q,(0,0,.1),(0,0,.28),.05,.006),.04),(-.12,-.12,-.02),(.12,.12,.32),p['fire2'],R,res=.016,loc=(x,-1.18,.52))
    rb((.9,.3,.10),p['stone2'],R,(.1,-1.32,.05),bev=.03); bush(R,-1.02,-.72,.2,seed=8); bush(R,1.2,-.72,.2,seed=9); flower(R,(-1.12,-.35,0),'petal2')
def deposit2(R):
    P()['rock']=mat('rkw','#b98f63',.8,0,.55,.2,edge=.6,dark='#5a3040'); env.deposit(R,True,1)
B=dict(farm=(farm,45,3.0,1.6),lumber_mill=(lumber,45,3.1,2.4),granary=(granary,45,2.9,2.7),mine=(mine,45,3.2,2.2),guard_tower=(guard,45,4.2,5.2),barracks=(barracks,45,3.7,3.3),archery_range=(archery,45,3.6,3.0),wizards_tower=(wizard,45,4.3,4.9),thieves_den=(thieves,45,3.2,2.4),grove=(grove,45,3.3,3.6),sanctum=(sanctum,45,4.4,5.3),gold=(deposit2,0,2.6,1.9))
ITEMS.update({n:((lambda R,f=f:(pal2(),f(R))),*v) for n,(f,*v) in B.items()})
if __name__=='__main__': import sys; go(sys.argv[4:],int(sys.argv[1]),int(sys.argv[2]),1,sys.argv[3])
