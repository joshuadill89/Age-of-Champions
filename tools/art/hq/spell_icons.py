"""Building-spell icons (D-033 motifs) in the new look: a sculpted object on a painted tile.
python spell_icons.py OUTDIR [id ...]   -> OUTDIR/<id>.png (192 px)"""
import sys, os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from kit import *
from PIL import Image, ImageDraw, ImageFilter
S=192; SS=2; N=S*SS
TILE={'mana_surge':('#8a5cf0','#35187a'),'arcane_might':('#b05cf5','#4a1488'),'far_sight':('#37b7c9','#0f4a66'),'farther_sight':('#2f9fe0','#12397c'),
 'rally':('#f0583c','#8a1626'),'unyielding':('#e8493f','#74122a'),'invisibility':('#6f8fa8','#1f2c44'),'smoke_bomb':('#7f97a6','#2b3448'),
 'tangling_roots':('#8ed047','#24702f'),'suffocating_roots':('#6f58d8','#1d1450'),'cosmic_prayer':('#3f74e8','#1a2170'),'divine_intervention':('#ffd763','#c9731c')}
def M(k):
    T={'gold':('#f7b733',.32,.25,'#a85a12'),'steel':('#c3d0de',.35,.3,'#5a688c'),'steel2':('#8fa3bd',.4,.2,'#46527a'),'wood':('#a5683a',.7,0,'#5a2f22'),
     'bark':('#96603a',.8,0,'#4a2620'),'dbark':('#a0607a',.7,0,'#4a2050'),'red':('#f0384a',.28,0,'#8c1038'),'white':('#fbf6ee',.5,0,'#a9a6cc'),
     'crystal':('#58b4ff',.12,0,'#2246c8'),'orb':('#d17bff',.12,0,'#6a1fc0'),'teal':('#4fe3c8',.35,0,'#157d8a'),'eyew':('#fdf8ec',.2,0,'#b5a3b8'),
     'green':('#5fd63c',.2,0,'#1c7a2c'),'amber':('#ffae2b',.2,0,'#a84a08'),'black':('#1a1428',.15,0,'#0a0614'),'cloth':('#3f63d8',.75,0,'#1c2a80'),
     'cloak':('#8fb0b8',.8,0,'#33475c'),'dark':('#141a2c',.9,0,'#070a14'),'bomb':('#4b5670',.3,.1,'#1d2136'),'smoke':('#eef2f6',.9,0,'#8f9cba'),
     'leaf':('#8be03e',.5,0,'#2a7a2c'),'moon':('#ffdc62',.45,0,'#c97a1e'),'cream':('#fff0c2',.5,0,'#c98f4a')}
    if k=='geye': return mat(k,'#c9ff5a',.3,emit=2.2,grad=0,edge=0)
    if k=='spark': return mat(k,'#ffd24a',.3,emit=3,grad=0,edge=0)
    if k=='spark2': return mat(k,'#fff7d0',.3,emit=3,grad=0,edge=0)
    if k=='drop': return mat(k,'#a6f52e',.2,emit=.9,grad=.2)
    c,r,m,d=T[k]; return mat(k,c,r,m,dark=d,spec=.6 if r<.3 else .4,emit={'crystal':.18,'orb':.18,'red':.08}.get(k,0))
def heart(R,s=1,c=(0,0,0),k='red'):
    def f(P):
        Q=(P-V(*c))/s; Q=np.concatenate([np.sqrt(Q[...,:1]**2+.012),Q[...,1:2]*1.35,Q[...,2:]],-1)
        return smin(cap(Q,(0,0,-.62),(.36,0,.24),.10,.40),sphere(Q,(.36,0,.24),.40),.05)*s*.7
    sculpt('heart',f,(c[0]-.9*s,c[1]-.5*s,c[2]-.85*s),(c[0]+.9*s,c[1]+.5*s,c[2]+.8*s),M(k),R,res=.02)
def cross(R,c,s,k='white',w=.1,down=.36):
    sculpt('cross',lambda P: smin(box(P,(c[0],c[1],c[2]-(down-.3)*s*.5),(w*s,.09,(down+.3)*s*.5),.04*s),box(P,c,(.28*s,.09,w*s),.04*s),.03),(c[0]-.45*s,c[1]-.2,c[2]-.6*s),(c[0]+.45*s,c[1]+.2,c[2]+.5*s),M(k),R,res=.014)
def path(R,pts,r0,r1,k,name='p',res=.02,knots=0):
    pts=[np.array(p,float) for p in pts]; n=len(pts)-1
    def f(P):
        d=None
        for i in range(n):
            a=lerp(r0,r1,i/n); b=lerp(r0,r1,(i+1)/n); q=cap(P,pts[i],pts[i+1],a,b); d=q if d is None else smin(d,q,.05)
        return d+knots*np.sin(P[...,2]*17+P[...,0]*11)
    A=np.array(pts); m=max(r0,r1)+.08
    sculpt(name,f,A.min(0)-m,A.max(0)+m,M(k),R,res=res)
def curve(p,n=12):  # Catmull-Rom through p
    p=[np.array(x,float) for x in p]; p=[2*p[0]-p[1]]+p+[2*p[-1]-p[-2]]; o=[]
    for i in range(1,len(p)-2):
        for j in range(n):
            t=j/n; a,b,c,d=p[i-1:i+3]; o.append(.5*(2*b+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3))
    return o+[p[-2]]
def leaf(R,c,ang,s=.3,k='leaf'):
    q=joint('l',R,c); q.rotation_euler=rad(0,ang,0)
    sculpt('leaf',lambda P: smax(sphere(P,(.36*s,0,.55*s),.68*s),smax(sphere(P,(-.36*s,0,.55*s),.68*s),np.abs(P[...,1]+.25*np.abs(P[...,0]))-.045,.02),.02),(-.5*s,-.2,-.2*s),(.5*s,.1,1.3*s),M(k),q,res=.013)
def star4(d,x,y,r,col):
    pts=[]
    for i in range(8):
        a=math.pi/4*i; q=r if i%2==0 else r*.24; pts.append((x+math.sin(a)*q,y-math.cos(a)*q))
    d.polygon(pts,fill=col)
def eye(R,iris,s=1):
    def alm(P,g): Q=P*V(1,1,1); return smax(sphere(Q,(0,0,-.55*s),(1.13+g)*s),sphere(Q,(0,0,.55*s),(1.13+g)*s),.05)
    sculpt('rim',lambda P: smax(smax(alm(P,.10),-alm(P,-.03),.04),np.abs(P[...,1]+.05)-.17,.05),(-1.25,-.35,-.8),(1.25,.3,.8),M('gold'),R,res=.018)
    sculpt('w',lambda P: smax(alm(P,-.02),ell(P,(0,.25,0),(1.2,.42,.9)),.02),(-1.1,-.3,-.7),(1.1,.1,.7),M('eyew'),R,res=.018)
    sculpt('i',lambda P: ell(P,(0,-.12,0),(.44*s,.16,.44*s)),(-.5,-.4,-.5),(.5,.1,.5),M(iris),R,res=.013)
    sculpt('p',lambda P: ell(P,(0,-.22,0),(.21*s,.10,.21*s)),(-.3,-.4,-.3),(.3,0,.3),M('black'),R,res=.01)
    sculpt('g',lambda P: sphere(P,(-.13*s,-.31,.16*s),.075),(-.3,-.45,0),(.05,-.2,.3),mat('glint','#ffffff',.2,emit=2,grad=0,edge=0),R,res=.008)
def arc(R,rad_,r,a0,a1,k,y=0,head=0,n=40):
    A=[math.radians(lerp(a0,a1,i/n)) for i in range(n+1)]; pts=[(math.sin(a)*rad_,y,math.cos(a)*rad_) for a in A]
    path(R,pts[::2],r*.45,r,k,'arc',.022)
    if head:
        a=A[-1]; t=1 if a1>a0 else -1; p=np.array(pts[-1]); u=np.array((math.cos(a)*t,0,-math.sin(a)*t)); w=np.array((math.sin(a),0,math.cos(a)))
        v=[p+w*head,p-w*head,p+u*head*1.35]; pr=[tuple(q+np.array((0,s,0))) for s in (-.1,.1) for q in v]
        poly('hd',pr,[(0,1,2),(5,4,3),(0,3,4,1),(1,4,5,2),(2,5,3,0)],M(k),R,bevel=.045,smooth=False)
def prism(R,pts,k,y=0,t=.1,bev=.04):
    n=len(pts); v=[(x,y-t,z) for x,z in pts]+[(x,y+t,z) for x,z in pts]
    poly('pr',v,[tuple(range(n)),tuple(reversed(range(n,2*n)))]+[(i,i+n,(i+1)%n+n,(i+1)%n) for i in range(n)],M(k),R,bevel=bev,smooth=False)
def build(id,R):
    if id=='mana_surge':
        n=6; r=.40; v=[(0,0,.86)]+[(math.cos(i*math.pi/3+.35)*r,math.sin(i*math.pi/3+.35)*r,.34) for i in range(n)]+[(math.cos(i*math.pi/3+.35)*r*.86,math.sin(i*math.pi/3+.35)*r*.86,-.32) for i in range(n)]+[(0,0,-.86)]
        f=[(0,1+i,1+(i+1)%n) for i in range(n)]+[(1+i,7+i,7+(i+1)%n,1+(i+1)%n) for i in range(n)]+[(13,7+(i+1)%n,7+i) for i in range(n)]
        o=poly('cr',v,f,M('crystal'),R,bevel=.025,smooth=False); o.rotation_euler=rad(0,8,0)
        arc(R,.93,.10,25,165,'teal',.05,.25); arc(R,.93,.10,205,345,'teal',.05,.25)
    elif id=='arcane_might':
        path(R,[(-.82,0,-.95),(-.45,0,-.42),(-.02,0,.12)],.095,.085,'wood','st',knots=.008)
        sculpt('orb',lambda P: sphere(P,(.24,0,.46),.42),(-.25,-.5,-.02),(.75,.5,.95),M('orb'),R)
        for a,b in (((-.12,-.05,.02),(-.2,-.12,.50)),((.02,-.18,-.02),(.24,-.40,.20)),((.1,-.05,-.04),(.58,-.15,.18))): path(R,curve([a,(np.array(a)*.35+np.array(b)*.65+np.array((.0,-.06,-.07))),b],5),.075,.03,'gold','cl',.014)
        path(R,[(-.58,0,-.62),(-.50,0,-.50)],.125,.125,'gold','b1',.014)
        prism(R,[(.62,-.98),(.84,-.98),(.84,-.42),(1.06,-.42),(.73,.02),(.40,-.42),(.62,-.42)],'gold',-.3,.1,.05)
    elif id in('far_sight','farther_sight'):
        far=id!='far_sight'; q=joint('q',R); q.scale=(.80,)*3 if far else (1.0,)*3; eye(q,'amber' if far else 'green')
        if far:
            sculpt('ring',lambda P: torus(P,(0,.15,0),.93,.075,1),(-1.1,-.05,-1.1),(1.1,.35,1.1),M('gold'),R,res=.02)
            for a in range(4): t=a*math.pi/2+math.pi/4; sculpt('stud',lambda P: ell(P,(math.sin(t)*.93,.08,math.cos(t)*.93),(.14,.14,.14)),(math.sin(t)*.93-.2,-.15,math.cos(t)*.93-.2),(math.sin(t)*.93+.2,.3,math.cos(t)*.93+.2),M('crystal'),R,res=.014)
    elif id=='rally':
        path(R,[(-.68,0,-1.0),(-.68,0,.92)],.07,.07,'wood','pole'); sculpt('kn',lambda P: sphere(P,(-.68,0,.98),.13),(-.9,-.2,.8),(-.5,.2,1.2),M('gold'),R)
        n=22; m=12; W=1.42; vs=[]; 
        for j in range(m+1):
            for i in range(n+1):
                u=i/n; w=j/m; x=-.64+u*W-(.26*(1-abs(2*w-1))*max(0,(u-.6)/.4)); vs.append((x,.13*math.sin(u*7.5+.4)*u**.6,.80-w*.86+.07*math.sin(u*6)*u))
        poly('fl',vs,[(j*(n+1)+i,j*(n+1)+i+1,(j+1)*(n+1)+i+1,(j+1)*(n+1)+i) for j in range(m) for i in range(n)],M('cloth'),R,solid=.06,sub=1)
        prism(R,[(-.02+math.sin(i*math.pi/5)*(.25 if i%2==0 else .11),.40+math.cos(i*math.pi/5)*(.25 if i%2==0 else .11)) for i in range(10)],'gold',-.16,.06,.02)
        for x in (-.28,.22): prism(R,[(x,-.98),(x+.28,-.98),(x+.58,-.62),(x+.28,-.26),(x,-.26),(x+.30,-.62)],'gold',-.2,.1,.045)
    elif id=='unyielding':
        def sh(P,g):
            Q=np.concatenate([np.abs(P[...,:1]),P[...,1:]],-1); d=smax(L(Q[...,[0,2]]-V(-.42,.32))-(1.24+g),Q[...,2]-(.80+g),.04); return d
        dome=lambda P: P[...,1]+.36-.30*(P[...,0]**2+P[...,2]**2)
        sculpt('rim',lambda P: smax(smax(sh(P,.06),-sh(P,-.11),.03),np.abs(dome(P)-.12)-.15,.05),(-1,-.6,-1.05),(1,.5,.95),M('gold'),R)
        sculpt('body',lambda P: smax(sh(P,-.06),np.abs(dome(P)-.16)-.09,.02),(-1,-.6,-1.05),(1,.5,.95),M('steel'),R)
        sculpt('cr',lambda P: smax(smin(box(P,(0,0,-.03),(.115,.6,.56),.03),box(P,(0,0,.2),(.46,.6,.115),.03),.03),np.abs(dome(P)-.06)-.07,.03),(-.6,-.6,-.8),(.6,.2,.7),M('gold'),R,res=.016)
        sculpt('boss',lambda P: ell(P,(0,-.42,.2),(.17,.13,.17)),(-.25,-.6,0),(.25,-.2,.4),M('red'),R,res=.012)
    elif id=='invisibility':
        def cl(P):
            Q=P*V(1,1.25,1); h=smin(sphere(Q,(0,0,.38),.50),cap(Q,(0,.10,.72),(.10,.22,1.0),.24,.05),.22); b=cap(Q,(0,0,.0),(0,0,-1.0),.56,.92)
            d=smin(h,b,.22); a=np.arctan2(P[...,1],P[...,0]); return d+.035*np.sin(a*9)*np.clip(.1-P[...,2],0,1)
        hole=lambda P: ell(P,(0,-.48,.36),(.33,.42,.38))
        sculpt('ck',lambda P: smax(cl(P),-hole(P),.05),(-1.05,-.9,-1.05),(1.05,.9,1.1),M('cloak'),R,res=.024)
        sculpt('in',lambda P: smax(cl(P)+.07,hole(P)-.05,.02),(-.6,-.8,-.2),(.6,.3,.9),M('dark'),R,res=.024)
        for s in(-1,1):
            q=joint('e',R,(s*.145,-.36,.36)); q.rotation_euler=rad(0,s*20,0); sculpt('ey',lambda P: ell(P,(0,0,0),(.105,.05,.06)),(-.15,-.1,-.1),(.15,.1,.1),M('geye'),q,res=.008)
        sculpt('br',lambda P: ell(P,(0,-.52,-.14),(.14,.09,.14)),(-.2,-.7,-.35),(.2,-.4,.05),M('gold'),R,res=.012)
    elif id=='smoke_bomb':
        sculpt('b',lambda P: sphere(P,(-.06,0,.10),.60),(-.75,-.7,-.6),(.65,.7,.8),M('bomb'),R)
        q=joint('n',R,(.30,0,.58)); q.rotation_euler=rad(0,38,0); sculpt('nk',lambda P: cyl(P,(0,0,.02),.20,.13,.04),(-.3,-.3,-.2),(.3,.3,.25),M('gold'),q,res=.014)
        path(R,curve([(.38,0,.70),(.52,0,.90),(.74,0,.86),(.84,0,.70)],6),.05,.045,'cream','fu',.012)
        prism(R,[(.86+math.sin(i*math.pi/8)*(.25 if i%2==0 else .11),.62+math.cos(i*math.pi/8)*(.25 if i%2==0 else .11)) for i in range(16)],'spark',-.12,.03,.0)
        sculpt('sp',lambda P: sphere(P,(.86,-.2,.62),.09),(.7,-.35,.5),(1,-.05,.75),M('spark2'),R,res=.01)
        B=[(-.78,-.15,-.62,.30),(-.38,-.45,-.68,.36),(.12,-.5,-.70,.34),(.58,-.35,-.66,.33),(.88,-.05,-.55,.24),(-.98,.1,-.42,.19)]
        def pf(P):
            d=None
            for x,y,z,r in B: e=sphere(P,(x,y,z),r); d=e if d is None else smin(d,e,.05)
            return d
        sculpt('pf',pf,(-1.25,-1,-1.1),(1.2,.4,-.15),M('smoke'),R,res=.022)
    elif id=='tangling_roots':
        for i,p in enumerate([[(-.92,-.2,-.98),(-.78,-.15,-.3),(-.30,0,.12),(.02,.05,.40),(-.02,0,.95)],[(.92,-.2,-.98),(.80,-.1,-.25),(.34,0,.10),(.02,.1,.30),(.32,0,.88)],[(-.32,-.35,-1.0),(-.40,-.35,-.55),(-.05,-.25,-.12),(.02,0,.3),(.0,0,.5)],[(.42,-.35,-1.0),(.28,-.4,-.62),(.40,-.25,-.25),(.12,0,.2),(.0,0,.45)]]):
            path(R,curve(p,7),.17-.02*(i>1),.07,'bark','r%d'%i,.022,.010)
        for c,a,s in (((-.02,-.05,.92),-35,.36),((.32,-.05,.86),40,.36),((-.62,-.1,.02),-75,.33),((.66,-.1,.05),70,.33),((.18,-.12,.52),10,.26)): leaf(R,c,a,s)
        sculpt('gd',lambda P: ell(P,(0,0,-1.05),(1.15,.6,.2))+.02*np.sin(P[...,0]*13),(-1.3,-.75,-1.3),(1.3,.75,-.75),M('bark'),R,res=.03)
    elif id=='suffocating_roots':
        sp=[(-.80,-.1,-1.0),(-.86,-.1,-.3),(-.62,0,.42),(0,.05,.80),(.62,.05,.50),(.74,0,-.10),(.36,-.05,-.52),(-.16,-.1,-.42),(-.32,-.1,.02),(-.04,-.15,.30),(.24,-.18,.10)]
        C=curve(sp,8); path(R,C,.21,.07,'dbark','sp',.022,.010)
        for k,i in enumerate(range(5,len(C)-8,8)):
            p=C[i]; t=C[i+1]-C[i-1]; t/=np.linalg.norm(t); w=np.array((-t[2],0,t[0]))*(1 if k%3 else -1); r=lerp(.21,.07,i/len(C)); path(R,[p+w*r*.6,p+w*(r+.2)],.075,.008,'cream','th',.012)
        for x,z,s in((-.42,.98,.12),(.92,.62,.14),(.02,-.86,.15),(.86,-.62,.11)): sculpt('dr',lambda P: smin(sphere(P,(x,-.2,z),s),cap(P,(x,-.2,z),(x,-.2,z+s*2.1),s*.7,.01),.03),(x-.25,-.45,z-.25),(x+.25,.05,z+.4),M('drop'),R,res=.012)
    elif id=='cosmic_prayer':
        q=joint('q',R,(.14,-.2,-.16)); heart(q,.98); cross(q,(0,-.36,.05),.95)
        sculpt('mo',lambda P: smax(sphere(P*V(1,1.6,1),(-.42,0,.42),.60),-sphere(P*V(1,1,1),(-.10,-.1,.62),.52),.04),(-1.1,-.45,-.25),(.3,.45,1.1),M('moon'),R)
    elif id=='divine_intervention':
        heart(R,.88,(0,-.1,-.24))
        for s in(-1,1):
            q=joint('w',R,(s*.46,.12,-.12)); q.scale=(s,1,1)
            F=[((0,0,.08),(.34,0,.50),.17,.13),((.12,.02,.06),(.60,0,.34),.15,.11),((.12,.04,-.06),(.62,0,.10),.14,.10),((.08,.06,-.16),(.52,0,-.14),.13,.09),((.02,.08,-.24),(.36,0,-.34),.11,.07)]
            for i,(a,b,r,r2) in enumerate(F): path(q,[np.array(a)+np.array((0,i*.035,0)),np.array(b)+np.array((0,i*.035,0))],r,r2,'white','f%d'%i,.016)
        o=joint('h',R,(0,-.05,.80)); o.rotation_euler=rad(-24,0,0); sculpt('ha',lambda P: torus(P,(0,0,0),.40,.075,2),(-.55,-.55,-.12),(.55,.55,.12),mat('halo','#ffcf3f',.25,.2,emit=.35,dark='#c07010'),o,res=.015)
def tile(id):
    a,b=[np.array([int(h[i:i+2],16) for i in(1,3,5)],float) for h in TILE[id]]
    y,x=np.mgrid[0:N,0:N]/(N-1.); d=np.clip(np.hypot(x-.5,y-.42)/.72,0,1)[...,None]**1.1; c=a*(1-d)+b*d
    ang=np.arctan2(y-.5,x-.5); ray=(np.sin(ang*12+.4)>0)*np.clip(1-np.hypot(x-.5,y-.5)/.62,0,1); c=c+(255-c)*(ray*.16)[...,None]
    im=Image.fromarray(np.clip(c,0,255).astype('uint8')).convert('RGBA'); r=int(N*.17); e=int(N*.035)
    def rr(i,q,w=N): m=Image.new('L',(N,N),0); ImageDraw.Draw(m).rounded_rectangle((i,i,N-1-i,N-1-i),q,fill=255); return m
    out=Image.new('RGBA',(N,N),(0,0,0,0)); out.paste((43,24,22,255),mask=rr(0,r))
    g=np.linspace(0,1,N)[:,None,None]; fr=np.array((255,222,128))*(1-g)+np.array((176,98,28))*g; out.paste(Image.fromarray(np.broadcast_to(fr,(N,N,3)).astype('uint8')),mask=rr(int(e*.42),r-int(e*.4)))
    out.paste((66,34,22,255),mask=rr(int(e*1.45),r-int(e*1.3))); inn=rr(int(e*1.85),r-int(e*1.7)); out.paste(im,mask=inn)
    sh=Image.new('L',(N,N),0); sh.paste(120,mask=inn); k=inn.filter(ImageFilter.GaussianBlur(N*.03)); a_=np.array(inn)/255*(1-np.array(k)/255)*1.1  # inner shade
    out=Image.alpha_composite(out,Image.merge('RGBA',[Image.new('L',(N,N),v) for v in(20,8,30)]+[Image.fromarray((np.clip(a_,0,1)*255).astype('uint8'))])); return out,inn
STARS={'mana_surge':[(.18,.2,.05),(.84,.84,.05)],'arcane_might':[(.2,.24,.07),(.86,.2,.05),(.17,.5,.035)],'invisibility':[(.17,.3,.05),(.85,.24,.06)],'cosmic_prayer':[(.78,.17,.075),(.16,.78,.06),(.88,.42,.035),(.14,.58,.03)],
 'farther_sight':[(.13,.13,.045),(.87,.87,.045)],'divine_intervention':[(.17,.2,.05),(.84,.2,.05),(.17,.84,.04),(.85,.82,.05)],'far_sight':[(.2,.2,.05),(.8,.8,.05)]}
def finish(id,obj):
    out,inn=tile(id); o=Image.open(obj).convert('RGBA').resize((N,N),Image.LANCZOS); a=np.array(o)
    if id=='invisibility': f=np.clip((.93-np.linspace(0,1,N))/.42,0,1)[:,None]; a[...,3]=(a[...,3]*(.12+.88*f)).astype('uint8')
    a[...,3]=np.minimum(a[...,3],np.array(inn)); o=Image.fromarray(a); al=o.split()[3]
    gl=Image.new('RGBA',(N,N),(255,255,240,0)); gl.putalpha(al.filter(ImageFilter.GaussianBlur(N*.05)).point(lambda v:int(v*.32))); 
    gl.putalpha(Image.fromarray(np.minimum(np.array(gl.split()[3]),np.array(inn)))); out=Image.alpha_composite(out,gl)
    ol=al.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(1.2)); d=Image.new('RGBA',(N,N),(34,16,40,0)); d.putalpha(Image.fromarray(np.minimum(np.array(ol),np.array(inn)))); 
    if id!='invisibility': out=Image.alpha_composite(out,d)
    st=Image.new('RGBA',(N,N),(0,0,0,0)); dr=ImageDraw.Draw(st)
    for x,y,r in STARS.get(id,[]): star4(dr,x*N,y*N,r*N,(255,250,215,255))
    out=Image.alpha_composite(out,st.filter(ImageFilter.GaussianBlur(5))); out=Image.alpha_composite(out,st); out=Image.alpha_composite(out,o)
    g=Image.new('L',(N,N),0); ImageDraw.Draw(g).ellipse((-N*.25,-N*.62,N*1.25,N*.30),fill=30); g=Image.fromarray(np.minimum(np.array(g),np.array(inn))); w=Image.new('RGBA',(N,N),(255,255,255,0)); w.putalpha(g)
    return Image.alpha_composite(out,w).resize((S,S),Image.LANCZOS)
if __name__=='__main__':
    od=sys.argv[1]; os.makedirs(od,exist_ok=True)
    for id in sys.argv[2:] or list(TILE):
        s=reset(N,2.62,(0,0,0),40,False,14); s.render.threads_mode='FIXED'; s.render.threads=1
        build(id,joint('R')); t=os.path.join(od,'_'+id+'.png'); render(t); finish(id,t).save(os.path.join(od,id+'.png')); os.remove(t); print('OK',id)
