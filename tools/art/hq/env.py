from kit import *
import random
_mesh={}
def rb(sz,m,par,loc=(0,0,0),rot=(0,0,0),bev=.05,jit=0):
    k=(tuple(round(x,3) for x in sz),m.name,bev)
    if k not in _mesh:
        import bmesh; me=bpy.data.meshes.new('rb'); b=bmesh.new(); bmesh.ops.create_cube(b,size=1)
        for v in b.verts: v.co=Vector([v.co[i]*sz[i] for i in range(3)])
        bmesh.ops.bevel(b,geom=b.edges[:],offset=min(bev,min(sz)*.45),segments=3,profile=.5,affect='EDGES'); b.to_mesh(me); b.free(); me.polygons.foreach_set('use_smooth',[True]*len(me.polygons)); me.materials.append(m); _mesh[k]=me
    o=link(bpy.data.objects.new('rb',_mesh[k]),par,loc); o.rotation_euler=rot; return o
def lathe(prof,m,par,loc=(0,0,0),n=40):
    vs=[(r*math.cos(a),r*math.sin(a),z) for r,z in prof for a in [2*math.pi*i/n for i in range(n)]]
    fs=[(i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j) for i in range(len(prof)-1) for j in range(n)]
    o=poly('lathe',vs,fs,m,par,loc); s=o.modifiers.new('e','EDGE_SPLIT'); s.split_angle=math.radians(40); return o
def shing(ms,par,a,b,c,d,rows,cols,t=.07,rnd=random,over=1.35):
    """shingled roof plane: eave a->b, ridge c->d (c above a)"""
    a,b,c,d=map(Vector,(a,b,c,d)); nrm=(b-a).cross(c-a).normalized(); up=((c+d)/2-(a+b)/2); hl=up.length/rows
    for i in range(rows):
        v=(i+.4)/rows; l=a.lerp(c,v); r=b.lerp(d,v); w=(r-l).length; k=max(1,round(cols*w/max(.01,(b-a).length))); 
        if w<.05: continue
        cw=w/k; X=(r-l).normalized(); Y=nrm.cross(X).normalized(); M=Matrix((X,Y,nrm)).transposed()
        for j in range(k+(i%2)):
            u=(j+.5-(i%2)*.5)/k; u=min(max(u,.22/k),1-.22/k); ww=cw*.95*(.55 if (i%2 and j in(0,k)) else 1)
            o=rb((round(ww/ .02)*.02,round(hl*over/.02)*.02,t),rnd.choice(ms),par,l.lerp(r,u)+nrm*(t*.45),bev=.035)
            o.rotation_euler=(M@Euler((math.radians(-7+rnd.uniform(-2,2)),0,math.radians(rnd.uniform(-2.5,2.5)))).to_matrix()).to_euler()
def coneroof(ms,par,c,R,h,rows,t=.06,rnd=random,flare=.12):
    for i in range(rows):
        v=i/rows; r=R*(1-v)+flare*max(0,.3-v); n=max(6,round(2*math.pi*r/.24)); sl=math.atan2(h,R)
        for j in range(n):
            a=2*math.pi*(j+.5*(i%2))/n; w=2*math.pi*r/n
            o=rb((round(w*1.02/.02)*.02,round(h/rows/math.sin(sl)*1.5/.02)*.02,t),rnd.choice(ms),par,(c[0]+r*math.cos(a),c[1]+r*math.sin(a),c[2]+h*(v+.5/rows)),bev=.03)
            o.rotation_euler=Euler((sl-math.radians(6),0,a-math.pi/2+math.pi),'XYZ')
def stones(m,par,face,w,h,z0,off,n,rnd):
    """raised blocks scattered on a wall. face: '-y' or '-x'"""
    done=[]
    for _ in range(n*6):
        if len(done)>=n: break
        x=rnd.uniform(-w/2+.15,w/2-.15); z=z0+(int(rnd.uniform(0,h/.19))+.5)*.19
        if any(abs(x-a)<.34 and abs(z-b)<.1 for a,b in done): continue
        done.append((x,z)); s=(rnd.choice((.2,.26,.32)),.07,.15)
        if face=='-y': rb(s,m,par,(x,-off,z),bev=.03)
        else: rb((.07,s[0],.15),m,par,(-off,x,z),bev=.03)
P_={}
def pal():
    global P_; g=lambda *a,**k: mat(*a,**k)
    P_=dict(stone=g('st','#cfd3dc',.8,0,.35,.2,edge=0,dark='#5b6390'),stone2=g('st2','#e3e2e2',.8,0,.35,.2,edge=0,dark='#6d709a'),stoneD=g('std','#8c93ad',.8,0,.4,.2,edge=0,dark='#363c6a'),
     cream=g('crm','#ffeccb',.8,0,.3,.15,edge=0,dark='#b98468',noise=.12,nscale=3),wood=g('wd','#a5642f',.7,0,.4,.2,edge=0,dark='#472236',noise=.3,nscale=7),woodD=g('wdd','#74412b',.7,0,.4,.2,edge=0,dark='#2d162a'),
     b1=g('rb1','#2f7ff2',.5,0,.4,.4,edge=0,dark='#1a2c90'),b2=g('rb2','#3f92ff',.5,0,.4,.4,edge=0,dark='#1d339c'),b3=g('rb3','#2468d6',.5,0,.4,.4,edge=0,dark='#182783'),gold=g('gold','#ffc02e',.28,.55,.4,.6,edge=.3,dark='#8a3d10'),
     red=g('red','#f0382f',.65,0,.5,.25,edge=0,dark='#7a1035'),win=g('win','#ffd35a',.4,0,0,.3,edge=0,emit=1.3),dark=g('dk','#2b2138',.8,0,0,.1,edge=0),iron=g('ir','#6b7391',.35,.5,.4,.5,edge=0,dark='#23264c'),
     leaf=g('lf','#6cc332',.65,0,.75,.2,edge=.5,dark='#17685a'),leaf2=g('lf2','#8fd43a',.65,0,.75,.2,edge=.5,dark='#2a7a4a'),pine=g('pn','#2fa45c',.65,0,.75,.2,edge=.5,dark='#0f4a63'),aut=g('au','#ffb52e',.65,0,.75,.2,edge=.5,dark='#b3422c'),
     bark=g('bk','#8f5a3a',.8,0,.4,.15,dark='#3c2038',noise=.3),cut=g('ct','#f2c98a',.8,0,.2,.15,edge=0,dark='#a8693f'),rock=g('rk','#a9b1c9',.75,0,.55,.25,edge=.7,dark='#454c80'),au=g('auu','#ffcf2b',.22,.45,.45,.8,edge=.8,dark='#b04a12',emit=.06),
     grass=g('gr','#8bd03c',.7,0,.2,.15,edge=0,dark='#3b8a3a'),grassd=g('grd','#6cb832',.7,0,.2,.15,edge=0,dark='#2f7a3c'),dirt=g('dt','#b98a52',.9,0,.3,.1,edge=0,dark='#6b4238',noise=.3),petal=g('pt','#ffffff',.6,0,.1,.2,edge=0),petal2=g('pt2','#ff7fb0',.6,0,.1,.2,edge=0),
     wool=g('wo','#fff6e6',.85,0,.6,.1,edge=.3,dark='#b59ac0'),sk=g('skd','#4a3a4a',.6,0,.4,.3,dark='#1d1428'),bone=g('gbone','#fff3d2',.4,0,.4,.4,dark='#b08a60'),thatch=g('th','#c79a4a',.85,0,.4,.1,edge=0,dark='#5e3340',noise=.3,nscale=8),th2=g('th2','#a8763c',.85,0,.4,.1,edge=0,dark='#4a2438'),hide=g('hd','#8d4fb8',.75,0,.4,.15,edge=0,dark='#3a1a66'),hide2=g('hd2','#7440a3',.75,0,.4,.15,edge=0,dark='#30165a'),fire=g('fi','#ff9a1f',.5,0,0,0,edge=0,emit=4),fire2=g('fi2','#ffe26a',.5,0,0,0,edge=0,emit=6))
    return P_
def blob(name,cl,m,par,seed=0,k=.05,res=.035,disp=.0):
    c=np.array(cl); lo=(c[:,:3]-c[:,3:4]).min(0)-.1; hi=(c[:,:3]+c[:,3:4]).max(0)+.1
    def f(P):
        d=None
        for x,y,z,r in cl:
            e=ell(P,(x,y,z),(r,r,r*.86)); d=e if d is None else smin(d,e,k)
        return d
    return sculpt(name,f,lo,hi,m,par,res=res,smooth=1)
def clump(rnd,c,R,n,r0,r1):
    """leaf tufts over an ellipsoid"""
    o=[(*c,R*.86)]
    for i in range(n):
        z=1-2*(i+.5)/n; a=i*2.39996+rnd.uniform(-.2,.2); q=math.sqrt(1-z*z)
        if z<-.55: continue
        r=rnd.uniform(r0,r1); o.append((c[0]+R*.84*q*math.cos(a),c[1]+R*.84*q*math.sin(a),c[2]+R*.78*z,r))
    return o
def oak(R,seed=0,m='leaf'):
    rnd=random.Random(seed); p=P_
    sculpt('tr',lambda P: smin(smin(cap(P,(0,0,-.05),(.03,0,.95),.19,.13),U(*[cap(P,(math.cos(a)*.34,math.sin(a)*.34,-.03),(0,0,.28),.05,.13) for a in(.3,1.7,2.9,4.1,5.3)]),.1),cap(P,(0,0,.7),(.4,-.1,1.15),.08),.08),(-.5,-.5,-.1),(.6,.5,1.3),p['bark'],R,res=.025)
    for i,(c,rr,n) in enumerate((((0,.0,1.72),.80,34),((-.52,-.18,1.35),.52,20),((.55,-.12,1.40),.50,20),((.05,-.42,1.22),.42,16))): blob(f'lv{i}',clump(rnd,c,rr,n,rr*.27,rr*.36),p[m],R,k=.035)
def pine(R,seed=0,h=2.7):
    rnd=random.Random(seed); p=P_; sculpt('tr',lambda P: cap(P,(0,0,-.05),(0,0,.6),.16,.12),(-.3,-.3,-.1),(.3,.3,.8),p['bark'],R,res=.025)
    for i in range(4):
        z=.42+i*(h-.75)/4; r=.82-.17*i; ht=.86-.06*i; ph=rnd.uniform(0,6)
        def f(P,z=z,r=r,ht=ht,ph=ph,n=9-i):
            a=np.arctan2(P[...,1],P[...,0]); q=np.sqrt(P[...,0]**2+P[...,1]**2); v=np.clip((P[...,2]-z)/ht,0,1); sc=np.abs(np.sin(a*n/2+ph))
            R_=r*(1-v)**.85*(1-.17*(1-sc)*(1-v))+.02; droop=z+.12*(1-sc)-.06*sc
            return smax(smax((q-R_)*.75,droop+.10*(1-q/r)*-1-P[...,2],.06),P[...,2]-z-ht,.05)
        sculpt(f'pn{i}',f,(-1,-1,z-.2),(1,1,z+ht+.1),p['pine'],R,res=.026,smooth=2)
def tuft(R,rnd,c,n=7,h=.4,m='grass'):
    for i in range(n):
        a=rnd.uniform(0,6.28); l=rnd.uniform(.6,1)*h; b=rnd.uniform(.1,.28); w=.055; d=Vector((math.cos(a),math.sin(a),0)); s=Vector((-d.y,d.x,0)); q=Vector(c)+d*rnd.uniform(0,.1)
        vs=[]; 
        for j in range(5):
            v=j/4; ctr=q+d*b*v*v+Vector((0,0,l*(v-.18*v*v))); ww=w*(1-v)**.7; vs+=[tuple(ctr-s*ww),tuple(ctr+d*-.02*(1-v)),tuple(ctr+s*ww)]
        poly('bl',vs,[(k*3+j,k*3+j+1,k*3+j+4,k*3+j+3) for k in range(4) for j in(0,1)],P_[m],R)
def flower(R,c,m):
    rb((.02,.02,.2),P_['grassd'],R,(c[0],c[1],.1),bev=.005)
    for i in range(5): a=i*1.257; sculpt('p',lambda P: ell(P,(math.cos(a)*.05,math.sin(a)*.05,0),(.045,.045,.022)),(-.12,-.12,-.05),(.12,.12,.05),P_[m],R,res=.012,loc=(c[0],c[1],.21))
    sculpt('pc',lambda P: sphere(P,(0,0,.015),.032),(-.06,-.06,-.05),(.06,.06,.08),P_['au'],R,res=.012,loc=(c[0],c[1],.21))
def rock(R,c,r,seed,m='rock',res=.03):
    rnd=np.random.RandomState(seed); pl=[]
    for i in range(15):
        v=rnd.normal(size=3); v/=np.linalg.norm(v); pl.append((v,rnd.uniform(.68,.98)))
    r=np.array(r)
    def f(P):
        q=(P-V(*c))/V(*r); d=L(q)-1
        for v,o in pl: d=smax(d,q@V(*v)-o,.05)
        return smax(d*min(r),-.03-P[...,2],.03)
    sculpt('rk',f,np.array(c)-r-.05,np.array(c)+r+.05,P_[m],R,res=res,smooth=1)
def rocks(R,s): 
    if s==0: rock(R,(0,0,.18),(.36,.32,.3),1); rock(R,(.33,-.18,.08),(.17,.16,.15),2)
    if s==1: rock(R,(0,0,.28),(.55,.42,.46),3); rock(R,(-.5,-.2,.12),(.24,.22,.2),4); rock(R,(.5,-.22,.1),(.2,.2,.17),5)
    if s==2: rock(R,(-.3,.1,.42),(.62,.5,.7),6); rock(R,(.42,-.05,.28),(.48,.42,.44),7); rock(R,(0,-.5,.12),(.26,.22,.2),8); tuft(R,random.Random(3),(.62,-.45,0),6,.3)
def deposit(R,gold=True,seed=0):
    r=random.Random(seed); m='au' if gold else 'rock'
    for i,(c,s) in enumerate((((-.62,.35,.55),(.85,.7,1.0)),((.62,.3,.42),(.78,.66,.8)),((0,-.35,.32),(.8,.55,.62)),((-1.15,-.2,.2),(.42,.38,.4)),((1.2,-.3,.18),(.38,.34,.36)))): rock(R,c,s,seed*20+i+30,'rock',.04)
    if gold:
        for i in range(17):
            a=r.uniform(0,6.28); q=r.uniform(.2,1.05); x=math.cos(a)*q*1.1; y=-abs(math.sin(a))*q*.75+.12; z=max(.1,1.05-.62*q-.5*max(0,-y))
            s=r.uniform(.2,.36); rock(R,(x,y,z),(s,s*.85,s),r.randrange(999),'au',.02)
        for i in range(9): a=r.uniform(3.3,6.1); s=r.uniform(.07,.13); rock(R,(math.cos(a)*r.uniform(.9,1.5),math.sin(a)*r.uniform(.8,1.1),s*.6),(s,s,s),r.randrange(999),'au',.016)
def stump(R):
    p=P_; sculpt('stp',lambda P: smax(smin(cap(P,(0,0,-.1),(0,0,.4),.24,.21),U(*[cap(P,(math.cos(a)*.38,math.sin(a)*.38,-.02),(0,0,.2),.05,.15) for a in(.2,1.5,2.8,4,5.2)]),.08),P[...,2]-.3,.02),(-.5,-.5,-.1),(.5,.5,.4),p['bark'],R,res=.02)
    for i,r in enumerate((.19,.13,.07)): lathe([(0,.302+i*.004),(r,.302+i*.004)],p['cut'] if i%2==0 else p['wood'],R)
    for x,y,z in((.62,-.2,.09),(.62,-.0,.09),(.62,-.1,.25)):
        o=joint('lg',R,(x,y,z)); o.rotation_euler=rad(0,90,18); lathe([(0,-.32),(.09,-.32),(.09,.32),(0,.32)],p['bark'],o,n=20); lathe([(0,.323),(.075,.323)],p['cut'],o,n=20); lathe([(.075,-.323),(0,-.323)],p['cut'],o,n=20)
def sheep(R):
    p=P_; r=random.Random(1); R2=joint('s',R); R2.rotation_euler=rad(0,0,60); blob('w',[(0,0,.45,.3)]+[(math.cos(a)*.0+ .20*math.cos(i*2.4)*1.0,.34*math.cos(1.2+i*.39),.46+.2*math.sin(i*2.4),.17) for i,a in enumerate(range(17))],p['wool'],R2,k=.03,res=.022)
    sculpt('h',lambda P: smin(ell(P,(0,-.50,.55),(.13,.19,.15)),mirror_x(lambda Q: ell(Q,(.17,-.40,.60),(.09,.04,.045)))(P),.03),(-.35,-.75,.3),(.35,-.25,.8),p['sk'],R2,res=.014)
    blob('fw',[(0,-.38,.70,.12),(-.07,-.36,.68,.09),(.07,-.36,.68,.09)],p['wool'],R2,res=.02)
    for s in(-1,1): sculpt('e',lambda P: ell(P,(s*.085,-.60,.60),(.032,.03,.042)),(-.2,-.7,.4),(.2,-.5,.7),mat('white','#ffffff',.2,0,0,.6,edge=0),R2,res=.009); sculpt('e2',lambda P: ell(P,(s*.085,-.628,.598),(.016,.012,.024)),(-.2,-.7,.5),(.2,-.55,.7),p['dark'],R2,res=.006)
    for x in(-.13,.13):
        for y in(-.2,.2): sculpt('l',lambda P: cap(P,(x,y,.05),(x,y,.3),.055),(-.25,-.3,-.03),(.25,.3,.4),p['sk'],R2,res=.02)
def flag(R,loc,m,h=.9,w=.6):
    p=P_; rb((.05,.05,h),p['woodD'],R,(loc[0],loc[1],loc[2]+h/2),bev=.02); sculpt('fb',lambda P: sphere(P,(0,0,0),.065),(-.1,)*3,(.1,)*3,p['gold'],R,res=.014,loc=(loc[0],loc[1],loc[2]+h+.03))
    # billows toward screen right
    d=Vector((.707,.707*-1,0)) if 0 else Vector((math.cos(math.radians(-45)),math.sin(math.radians(-45)),0)); s=Vector((-d.y,d.x,0)); n=12; vs=[]
    for i in range(n+1):
        v=i/n
        for k in range(5): u=k/4; c=Vector(loc)+d*(w*v)+s*(.09*math.sin(v*6.5)*v**.5)+Vector((0,0,h-.06-.42*u*(1-.15*v)-.07*v*(1 if 1 else 0)+(.10*(.5-abs(u-.5))*-0))); vs.append(tuple(c-(d*(.16*(1-abs(u-.5)*2)) if i==n else Vector((0,0,0)))))
    poly('fl',vs,[(i*5+k,i*5+k+1,(i+1)*5+k+1,(i+1)*5+k) for i in range(n) for k in range(4)],p[m],R,solid=.02,sub=1)
def window(R,face,x,z,off,w=.24,h=.36,lit=True):
    p=P_; q=joint('w',R,(x,-off,z) if face=='-y' else (-off,x,z)); q.rotation_euler=(0,0,0 if face=='-y' else -math.pi/2)
    rb((w,.05,h),p['win'] if lit else p['dark'],q,bev=.02); lathe([(0,0),(w/2,0)],p['win'],q).rotation_euler=(math.pi/2,0,0)
    q.children[-1].location=(0,-.026,h/2)
    for s in(-1,1): rb((.06,.12,h+.02),p['stoneD'],q,(s*(w/2+.02),-.02,0),bev=.02)
    rb((w+.2,.17,.07),p['stoneD'],q,(0,-.03,-h/2-.02),bev=.02)
    for i in range(5): a=math.pi*(i+.5)/5; o=rb((.10,.12,.085),p['stoneD'],q,(math.cos(a)*(w/2+.035),-.02,h/2+math.sin(a)*(w/2+.035)),bev=.02); o.rotation_euler=(0,-a+math.pi/2,0)
    rb((.03,.07,h+w*.4),p['woodD'],q,(0,-.02,.03),bev=.01); rb((w,.07,.03),p['woodD'],q,(0,-.02,.03),bev=.01)
def door(R,x,off,w,h,z=0,face='-y'):
    p=P_; q=joint('d',R,(x,-off,z) if face=='-y' else (-off,x,z)); q.rotation_euler=(0,0,0 if face=='-y' else -math.pi/2); n=5
    for i in range(n):
        u=(i+.5)/n*2-1; hh=h-w/2+math.sqrt(max(0,1-u*u*.9))*w/2; rb((w/n*.96,.08,round(hh,3)),p['wood'],q,(u*w/2,0,hh/2),bev=.02)
    for zz in(h*.22,h*.62): rb((w*.98,.05,.07),p['iron'],q,(0,-.05,zz),bev=.02)
    for i in range(3):
        for s in(-1,1): rb((.15,.2,(h-w/2)/3*.95),p['stone2'],q,(s*(w/2+.05),-.03,(i+.5)*(h-w/2)/3),bev=.035)
    for i in range(7): a=math.pi*(i+.5)/7; o=rb((.20,.22,w*.205),p['stone2'] if i!=3 else p['gold'],q,(math.cos(a)*(w/2+.06),-.03-(.03 if i==3 else 0),h-w/2+math.sin(a)*(w/2+.06)),bev=.035); o.rotation_euler=(0,-a+math.pi/2+math.pi/2,0)
    sculpt('kn',lambda P: sphere(P,(0,0,0),.045),(-.07,)*3,(.07,)*3,p['gold'],q,res=.012,loc=(w*.22,-.09,h*.42))
def castle(R):
    p=P_; r=random.Random(5); B=[p['b1'],p['b1'],p['b2'],p['b3']]
    rb((4.5,4.5,.22),p['stoneD'],R,(0,0,.08),bev=.08); 
    for i in range(11):
        for ax in(0,1): t=-2.05+i*.41; rb((.38,.26,.2) if ax==0 else (.26,.38,.2),r.choice((p['stone'],p['stoneD'])),R,(t,-2.2,.14) if ax==0 else (-2.2,t,.14),bev=.05)
    # curtain walls
    for f in('-y','-x','+y','+x'):
        a={'-y':(0,-1.62),'-x':(-1.62,0),'+y':(0,1.62),'+x':(1.62,0)}[f]; s=(3.2,.42,1.25) if f[1]=='y' else (.42,3.2,1.25); rb(s,p['stone'],R,(a[0],a[1],.78),bev=.05)
        for i in range(6): t=-1.15+i*.46; rb((.27,.46,.26) if f[1]=='y' else (.46,.27,.26),p['stone2'],R,(t,a[1],1.52) if f[1]=='y' else (a[0],t,1.52),bev=.05)
        rb((3.0,.5,.1) if f[1]=='y' else (.5,3.0,.1),p['stoneD'],R,(a[0],a[1],1.34),bev=.03)
    stones(p['stone2'],R,'-y',2.4,1.05,.2,1.83,16,r); stones(p['stone2'],R,'-x',2.4,1.05,.2,1.83,18,r)
    # keep
    rb((2.35,2.35,2.6),p['stone2'],R,(0,0,1.5),bev=.06); rb((2.6,2.6,.16),p['gold'],R,(0,0,2.72),bev=.05)
    stones(p['stone'],R,'-y',2.1,1.2,1.5,1.19,9,r); stones(p['stone'],R,'-x',2.1,1.2,1.5,1.19,9,r)
    for x in(-.62,.62): window(R,'-y',x,2.12,1.2); window(R,'-x',x,2.12,1.2)
    e=1.52; z0,z1=2.72,4.35; q=[(-e,-e,z0),(e,-e,z0),(e,e,z0),(-e,e,z0)]; tp=.10; w=[(-tp,-tp,z1),(tp,-tp,z1),(tp,tp,z1),(-tp,tp,z1)]
    for i in range(4): shing(B,R,q[i],q[(i+1)%4],w[i],w[(i+1)%4],8,9,rnd=r); poly('u',[q[i],q[(i+1)%4],w[(i+1)%4],w[i]],[(0,1,2,3)],p['b3'],R,smooth=False)
    for i in range(4): 
        a,b=Vector(q[i]),Vector(w[i]); n=7
        for k in range(n): v=(k+.5)/n; o=rb((.17,.17,(b-a).length/n*1.12),p['gold'],R,a.lerp(b,v)+Vector((a.x,a.y,0)).normalized()*.03+Vector((0,0,.05)),bev=.06); o.rotation_euler=(b-a).to_track_quat('Z','Y').to_euler()
    lathe([(0,.0),(.2,.0),(.2,.1),(.1,.18),(.13,.3),(0,.36)],p['gold'],R,(0,0,4.3)); flag(R,(0,0,4.6),'red',.85,.75)
    # crest banner on the left face of the keep
    for f in('-y','-x'):
        b=joint('bn',R,(0,-1.27,1.95) if f=='-y' else (-1.27,0,1.95)); b.rotation_euler=(0,0,0 if f=='-y' else -math.pi/2)
        poly('bnr',[(-.24,0,.45),(.24,0,.45),(.24,0,-.35),(0,0,-.52),(-.24,0,-.35)],[(0,1,2,3,4)],p['red'],b,solid=.03,smooth=False); rb((.62,.08,.07),p['gold'],b,(0,0,.46),bev=.03)
        sculpt('cr',lambda P: np.maximum(np.abs(P[...,1])-.03,np.minimum(np.maximum(np.abs(P[...,2]+.05)-.05,np.abs(P[...,0])-.14),np.maximum(np.abs(np.abs(P[...,0])*1.0)-.14,np.maximum(-P[...,2]-.05,P[...,2]-.02-.12*np.abs(np.cos(P[...,0]*22)))))),(-.2,-.06,-.15),(.2,.06,.2),p['gold'],b,res=.012,loc=(0,-.02,.08))
    door(R,0,1.86,.95,1.12,.1)
    rb((1.3,.5,.12),p['stone2'],R,(0,-2.2,.2),bev=.04); rb((1.5,.4,.1),p['stone'],R,(0,-2.5,.08),bev=.04)
    # corner towers
    for x,y in((1.75,1.75),(-1.75,1.75),(1.75,-1.75),(-1.75,-1.75)):
        lathe([(.72,0),(.72,.25),(.62,.32),(.60,1.75),(.74,1.88),(.76,2.12),(.0,2.12)],p['stone'],R,(x,y,.05)); lathe([(.775,2.0),(.80,2.03),(.80,2.10),(.775,2.14)],p['gold'],R,(x,y,.02))
        for k in range(16): a=r.uniform(0,6.28); o=rb((.26,.08,.15),p['stone2'],R,(x+math.cos(a)*.605,y+math.sin(a)*.605,.5+int(r.uniform(0,7))*.18),bev=.03); o.rotation_euler=(0,0,a+math.pi/2)
        coneroof(B,R,(x,y,2.12),.86,1.25,7,rnd=r); lathe([(0,0),(.09,0),(.06,.1),(.09,.17),(0,.27)],p['gold'],R,(x,y,3.32))
        if y<0 or x<0:
            for a in(-math.pi/2,math.pi): 
                q_=joint('sl',R,(x+math.cos(a)*.6,y+math.sin(a)*.6,1.35)); q_.rotation_euler=(0,0,a+math.pi/2); rb((.14,.08,.36),p['win'],q_,bev=.03); rb((.26,.06,.48),p['stoneD'],q_,(0,.02,0),bev=.04)
    rr=random.Random(2)
    for c in((-2.3,-2.55),(2.5,-1.0),(-2.55,.7)): blob('b',clump(rr,(c[0],c[1],.12),.26,12,.09,.12),p['leaf'],R,k=.02,res=.025)
def barrel(R,c,s=1):
    p=P_; lathe([(0,0),(.15*s,0),(.19*s,.2*s),(.15*s,.4*s),(.12*s,.4*s),(.12*s,.36*s),(0,.36*s)],p['wood'],R,c,24); 
    for z,rr in((.08,.178),(.32,.178)): lathe([(rr*s,(z-.025)*s),((rr+.012)*s,z*s),(rr*s,(z+.025)*s)],p['iron'],R,c,24)
def house(R):
    p=P_; r=random.Random(3); B=[p['b1'],p['b1'],p['b2'],p['b3']]; w,d=1.55,1.85   # gable on -y
    rb((w+.22,d+.22,.3),p['stoneD'],R,(0,0,.12),bev=.06); stones(p['stone'],R,'-y',w+.1,.2,.05,d/2+.11,5,r); stones(p['stone'],R,'-x',d+.1,.2,.05,w/2+.11,6,r)
    rb((w,d,1.1),p['cream'],R,(0,0,.75),bev=.04); poly('gb',[(-w/2,-d/2,1.28),(w/2,-d/2,1.28),(0,-d/2,2.2),(-w/2,d/2,1.28),(w/2,d/2,1.28),(0,d/2,2.2)],[(0,1,2),(3,5,4)],p['cream'],R,smooth=False)
    for x in(-w/2,w/2): rb((.14,.14,1.1),p['wood'],R,(x,-d/2,.78),bev=.03)
    rb((.14,.14,1.1),p['wood'],R,(-w/2,d/2,.78),bev=.03); rb((w+.16,.15,.13),p['wood'],R,(0,-d/2-.01,1.28),bev=.03); rb((.15,d+.1,.13),p['wood'],R,(-w/2-.01,0,1.28),bev=.03)
    for s in(-1,1): o=rb((.1,.12,.55),p['wood'],R,(s*.26,-d/2-.01,1.52),bev=.02); o.rotation_euler=(0,s*-.55,0)
    o=rb((.1,.1,.78),p['wood'],R,(-w/2-.01,.62,.8),bev=.02); o.rotation_euler=(.5,0,0)
    e=1.08; z0=1.12; z1=2.42; y0,y1=-d/2-.22,d/2+.22
    shing(B,R,(-e,y1,z0),(-e,y0,z0),(0,y1,z1),(0,y0,z1),7,9,rnd=r); shing(B,R,(e,y0,z0),(e,y1,z0),(0,y0,z1),(0,y1,z1),7,9,rnd=r)
    poly('un',[(-e,y0,z0),(e,y0,z0),(0,y0,z1),(-e,y1,z0),(e,y1,z0),(0,y1,z1)],[(0,2,5,3),(1,4,5,2)],p['woodD'],R,smooth=False,solid=.05)
    for s in(-1,1):
        o=rb((.13,.13,math.hypot(e,z1-z0)+.06),p['wood'],R,(s*e/2,y0,(z0+z1)/2-.02),bev=.035); o.rotation_euler=(0,-s*math.atan2(e,z1-z0),0)
    for i in range(8): rb((.24,.31,.15),p['b2'],R,(0,y0+.12+i*(y1-y0-.2)/7,z1+.07),bev=.06)
    door(R,.0,d/2+.0,.5,.86,.24); lathe([(0,0),(.13,0)],p['win'],R,(0,-d/2-.03,1.72)).rotation_euler=(math.pi/2,0,0); o=lathe([(.12,-.03),(.18,-.03),(.18,.04),(.12,.04)],p['wood'],R,(0,-d/2-.03,1.72)); o.rotation_euler=(math.pi/2,0,0)
    window(R,'-x',-.38,.86,w/2+.02,.27,.3); window(R,'-x',.3,.86,w/2+.02,.27,.3)
    rb((.36,.36,1.2),p['stone'],R,(.45,.45,3.0),bev=.05); rb((.46,.46,.12),p['stoneD'],R,(.45,.45,2.7),bev=.04)
    barrel(R,(.95,-1.12,0)); 
    rr=random.Random(4); blob('b',clump(rr,(-1.0,-1.0,.13),.24,12,.08,.11),p['leaf'],R,k=.02,res=.022); flower(R,(-.72,-1.22,0),'petal2'); flower(R,(-1.05,-.62,0),'petal')
def torch(R,c,h=.9):
    p=P_; rb((.09,.09,h),p['woodD'],R,(c[0],c[1],h/2),bev=.02); lathe([(.06,0),(.13,.12),(.10,.12),(0,.06)],p['iron'],R,(c[0],c[1],h-.04),16)
    sculpt('f',lambda P: smin(ell(P,(0,0,.12),(.11,.11,.13)),cap(P,(0,0,.18),(.04,0,.40),.07,.008),.06),(-.2,-.2,-.05),(.2,.2,.5),p['fire'],R,res=.016,loc=(c[0],c[1],h+.04)); sculpt('f2',lambda P: ell(P,(0,-.05,.09),(.06,.08,.09)),(-.15,-.2,-.05),(.15,.2,.3),p['fire2'],R,res=.014,loc=(c[0],c[1],h+.04))
def skull(R,loc,s=1,rot=(0,0,0),horns=True):
    p=P_; q=joint('sk',R,loc); q.scale=(s,s,s); q.rotation_euler=rot
    def f(P):
        d=smin(ell(P,(0,0,.2),(.34,.30,.30)),box(P,(0,-.12,-.08),(.19,.17,.13),.06),.10); e=mirror_x(lambda Q: ell(Q,(.135,-.27,.15),(.09,.14,.10)))(P); d=smax(d,-e,.03); d=smax(d,-cap(P,(0,-.36,.02),(0,-.2,-.0),.04),.02)
        for x in(-.1,-.03,.04,.11): d=smax(d,-np.maximum(np.abs(P[...,0]-x)-.01,np.maximum(P[...,2]+.10,P[...,1]+.18)),.012)
        return d
    sculpt('skl',f,(-.45,-.45,-.3),(.45,.4,.6),p['bone'],q,res=.018); sculpt('ski',lambda P: ell(P,(0,-.02,.13),(.26,.17,.18)),(-.35,-.35,-.2),(.35,.3,.4),p['dark'],q,res=.03)
    for x in(-.135,.135): sculpt('ge',lambda P: sphere(P,(x,-.17,.14),.05),(-.25,-.3,0),(.25,-.05,.25),p['fire'],q,res=.014)
    if horns:
        for x in(-1,1): sculpt('hn',lambda P: smin(cap(P*V(x,1,1),(.25,0,.3),(.55,0,.38),.10,.075),cap(P*V(x,1,1),(.55,0,.38),(.72,-.05,.74),.075,.01),.04),(-.9,-.3,.1),(.9,.3,.9),p['th2'],q,res=.018)
def log(R,a,b,r,m='wood',tip=0):
    a,b=Vector(a),Vector(b); l=(b-a).length; o=joint('l',R,a); o.rotation_euler=(b-a).to_track_quat('Z','Y').to_euler(); lathe([(0,0),(r,0),(r,l-tip),(0 if tip else r,l),(0,l)],P_[m],o,n=14)
def hall(R):
    p=P_; r=random.Random(8); rb((4.0,4.0,.12),p['dirt'],R,(0,0,.03),bev=.06)
    # log walls
    for i in range(12):
        t=-1.32+i*.24
        for f in(0,1): h=1.35+r.uniform(-.08,.1); log(R,(t,-1.45,0) if f==0 else (-1.45,t,0),(t+r.uniform(-.02,.02),-1.45,h) if f==0 else (-1.45,t,h),.13,r.choice(('wood','woodD','wood')))
    rb((2.7,2.7,1.3),p['woodD'],R,(0,0,.65),bev=.05)
    for f in(0,1):
        for z in(.45,1.05): log(R,(-1.6,-1.6,z) if f==0 else (-1.6,-1.6,z),(1.6,-1.6,z) if f==0 else (-1.6,1.6,z),.07,'th2')
    # sagging hide + thatch roof
    T=[p['thatch'],p['thatch'],p['th2']]; H=[p['hide'],p['hide2']]; e=1.95; z0,z1=1.2,3.35; q=[(-e,-e,z0),(e,-e,z0),(e,e,z0),(-e,e,z0)]; t=.22; w=[(-t,-t,z1),(t,-t,z1),(t,t,z1),(-t,t,z1)]; m=[tuple(Vector(a).lerp(Vector(b),.45)-Vector((0,0,.16))) for a,b in zip(q,w)]
    for i in range(4):
        shing(T,R,q[i],q[(i+1)%4],m[i],m[(i+1)%4],4,11,t=.10,rnd=r,over=1.7); shing(H,R,m[i],m[(i+1)%4],w[i],w[(i+1)%4],5,6,t=.07,rnd=r,over=1.6)
        poly('u',[q[i],q[(i+1)%4],m[(i+1)%4],m[i],w[i],w[(i+1)%4]],[(0,1,2,3),(3,2,5,4)],p['woodD'],R,smooth=False)
        log(R,(q[i][0]*1.02,q[i][1]*1.02,z0),(w[i][0]*-1.6,w[i][1]*-1.6,z1+.62),.085,'wood',.18)
    skull(R,(0,-1.62,1.62),1.25,rad(-12,0,0)); 
    # doorway
    rb((.95,.2,1.15),p['dark'],R,(0,-1.55,.6),bev=.1)
    for s in(-1,1): sculpt('tk',lambda P: smin(cap(P,(s*.62,-1.72,0),(s*.66,-1.86,.7),.13,.10),cap(P,(s*.66,-1.86,.7),(s*.28,-1.80,1.28),.10,.02),.06),(-1,-2.1,-.05),(1,-1.5,1.5),p['bone'],R,res=.026); torch(R,(s*1.25,-2.0),1.0)
    # palisade spikes + war banner on the left
    for i in range(5): t=-1.7+i*.36; log(R,(-2.0,t,0),(-2.22,t,.85+r.uniform(0,.2)),.095,'wood',.28)
    for i in range(3): t=1.35+i*.3; log(R,(t,-1.95+i*.05,0),(t+.05,-2.15,.8+r.uniform(0,.2)),.09,'wood',.28)
    b=joint('bn',R,(-1.62,.55,1.0)); b.rotation_euler=(0,0,-math.pi/2); poly('bnr',[(-.32,0,.3),(.32,0,.3),(.30,0,-.35),(.15,0,-.2),(0,0,-.5),(-.15,0,-.24),(-.3,0,-.42)],[tuple(range(7))],p['red'],b,solid=.03,smooth=False); skull(b,(0,-.06,-.02),.36,horns=False)
    skull(R,(-2.35,-2.2,.1),.5,rad(0,0,-25),False); barrel(R,(2.05,-1.0,0),1.2); barrel(R,(2.2,-.55,0),1)
def hut(R):
    p=P_; r=random.Random(9); lathe([(.92,0),(.92,.08),(0,.1)],p['dirt'],R)
    for i in range(20): a=i*6.283/20; log(R,(math.cos(a)*.72,math.sin(a)*.72,0),(math.cos(a)*.70,math.sin(a)*.70,.9+r.uniform(0,.08)),.12,r.choice(('wood','woodD')))
    coneroof([p['thatch'],p['thatch'],p['th2']],R,(0,0,.78),1.06,.80,5,.09,r,.1); coneroof([p['hide'],p['hide2']],R,(0,0,1.32),.55,.62,4,.06,r,.05)
    for a in(.5,2.2,3.9,5.4): log(R,(math.cos(a)*.25,math.sin(a)*.25,1.6),(-math.cos(a)*.24,-math.sin(a)*.24,2.35),.05,'wood',.1)
    rb((.55,.2,.78),p['dark'],R,(0,-.76,.42),bev=.08); skull(R,(0,-1.02,.88),.55,rad(-15,0,0)); torch(R,(.72,-.95),.7)
    for i in range(3): log(R,(-.95,-.55+i*.26,0),(-1.18,-.6+i*.26,.55),.07,'wood',.2)
ITEMS={ # name: (builder, yaw, world half-width, height)
 'oak1':(lambda R:oak(R,1),0,2.4,2.9),'oak2':(lambda R:oak(R,7,'leaf2'),120,2.4,2.9),'autumn':(lambda R:oak(R,4,'aut'),60,2.4,2.9),'pine1':(lambda R:pine(R,1),0,2.1,3.2),'pine2':(lambda R:pine(R,2,2.35),30,2.0,2.9),
 'bush1':(lambda R:[blob('b0',clump(random.Random(1),(0,0,.25),.42,20,.13,.17),P_['leaf'],R,k=.025,res=.028),blob('b1',clump(random.Random(2),(.42,-.12,.14),.26,14,.09,.12),P_['leaf2'],R,k=.025,res=.025)],0,1.5,1),
 'bush2':(lambda R:[blob('b0',clump(random.Random(3),(0,0,.18),.32,16,.1,.13),P_['leaf2'],R,k=.025,res=.025)]+[sculpt('by',lambda P: sphere(P,(0,0,0),.05),(-.07,)*3,(.07,)*3,P_['red'],R,res=.015,loc=(math.cos(a)*.27,-abs(math.sin(a))*.26-.05,.18+.13*math.sin(a*3))) for a in(.2,.7,1.2,1.7,2.3,2.9)],0,.8,.9),
 'tuft1':(lambda R:[tuft(R,random.Random(1),(0,0,0),9,.42),tuft(R,random.Random(2),(.22,-.1,0),6,.28,'grassd')],0,.7,.7),'tuft2':(lambda R:[tuft(R,random.Random(5),(0,0,0),7,.3),flower(R,(.2,-.12),'petal'),flower(R,(-.18,-.15),'petal'),flower(R,(.05,.18),'petal2')],0,.7,.6),
 'rock1':(lambda R:rocks(R,0),0,.9,.8),'rock2':(lambda R:rocks(R,1),0,1.5,1),'rock3':(lambda R:rocks(R,2),0,1.8,1.4),'gold':(lambda R:deposit(R,True,1),0,2.6,1.9),'stone':(lambda R:deposit(R,False,2),0,2.6,1.9),'stump':(stump,0,1.2,.6),'sheep':(sheep,0,1.3,1),
 'castle':(castle,45,5.6,5.7),'house':(house,45,3.0,3.1),'hall':(hall,45,5.0,4.4),'hut':(hut,45,2.6,2.7)}
def go(names,ppu,samples,thr,out):
    import json,time; os.makedirs(out,exist_ok=True)
    from PIL import Image
    for n in names:
        t0=time.time(); f,yaw,hw,h=ITEMS[n]; elev=math.radians(30); up=h*math.cos(elev)+hw*.5; dn=hw*.62; W=int(hw*2*ppu); H=int((up+dn)*ppu); W+=W%2; H+=H%2
        s=reset((W,H),max(W,H)/ppu,(0,0,(up-dn)/2/math.cos(elev)),samples); s.render.threads_mode='FIXED'; s.render.threads=thr; _mesh.clear(); pal(); R=joint('R'); R.rotation_euler=rad(0,0,yaw); f(R)
        render(f'{out}/{n}.png'); im=Image.open(f'{out}/{n}.png'); 
        # clean faint catcher haze, then crop
        a=np.array(im); al=a[...,3].astype(float); a[...,3]=np.clip((al-12)*255/243,0,255); im=Image.fromarray(a); bb=im.getbbox(); ax,ay=W/2,H/2+(up-dn)/2*ppu; im=im.crop(bb); im.save(f'{out}/{n}.png'); json.dump(dict(w=im.width,h=im.height,ax=ax-bb[0],ay=ay-bb[1],ppu=ppu),open(f'{out}/{n}.json','w')); print(n,im.size,round(time.time()-t0,1),flush=True)
if __name__=='__main__':
    import sys; go(sys.argv[4:],int(sys.argv[1]),int(sys.argv[2]),1,sys.argv[3])
