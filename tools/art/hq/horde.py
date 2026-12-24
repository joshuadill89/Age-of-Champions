"""The four new enemy factions: zombies, minotaurs, lizardfolk and dragonkin (same interface as cast.py/foes.py)."""
from kit import *
import goblin,cast,env,foes,random
from cast import rm,glow,gold,aimto,staff
BONE=lambda: mat('gbone','#fff3d2',.4,0,.4,.4,dark='#b08a60')
BLK=lambda: mat('gblk','#1b1428',.3,0,0,.6,edge=0)
WHT=lambda: mat('white','#ffffff',.2,0,0,.6,edge=0)
STEEL=lambda: mat('steel','#b9c6da',.28,.55,.45,.6,edge=.6,dark='#3b4470')
IRON=foes.iron
def frame(skin,dark,leath='#6d4a3a',ldark='#2a1626',loin='#4a3038',arms=(1,1,1),legs=(1,1,1),belly=(1,1,1),weapon=False,pad=False,vest=True):
    """The shared short, stocky body without the goblin's head."""
    J=foes.base(skin,dark,leath,ldark,loin); rm('ghead','mouthin','teeth','nose','ring','tkb',*[f'tkm{i}' for i in range(4)],*[f'{a}{s}' for a in('ey','ep','eg','lid','tusk','er','eri') for s in(-1,1)]); J['pl']=[]
    if not weapon: rm('club','cb','cs','gwrap')
    if not pad: rm('pad','spk')
    if not vest: rm('vest')
    for n in('L','R'): J['arm'+n].scale=arms; J['arm'+n].location.x*=(1+belly[0])/2; J['leg'+n].scale=legs
    for o in('belly','vest','belt','bck'):
        if o in bpy.data.objects: bpy.data.objects[o].scale=belly
    return J
def eyes(HD,x,y,z,r=.075,col=None,pup=.035,slit=False,sizes=(1,1)):
    col=col or WHT()
    for s in(-1,1):
        q=r*sizes[s>0]; sculpt(f'he{s}',lambda P: ell(P,(s*x,y,z),(q,q*.75,q)),(-.42,y-.2,z-.2),(.42,y+.2,z+.2),col,HD,res=.009)
        if pup: sculpt(f'hp{s}',lambda P: ell(P,(s*x*.93,y-q*.70,z-.005),(pup*(.45 if slit else 1),.02,pup*(1.7 if slit else 1.15))),(-.42,y-.2,z-.2),(.42,y+.1,z+.2),BLK(),HD,res=.006)
def brows(HD,m,x,y,z,tilt=.05,r=.035): sculpt('hbrow',mirror_x(lambda P: cap(P,(x-.08,y-.02,z-tilt*.5),(x+.09,y+.04,z+tilt),r,r*.7)),(-.45,y-.15,z-.2),(.45,y+.2,z+.2),m,HD,res=.010)
def horns(HD,m,pts,r0,r1,name='horn'):
    n=len(pts)-1; R=[r0+(r1-r0)*(i/n)**1.2 for i in range(n+1)]; a=np.array(pts); lo=a.min(0)-r0-.05; hi=a.max(0)+r0+.05
    def f(P):
        q=np.concatenate([np.abs(P[...,:1]),P[...,1:]],-1); d=None
        for i in range(n): e=cap(q,pts[i],pts[i+1],R[i],R[i+1]); d=e if d is None else smin(d,e,.035)
        return d-.005*np.sin(q[...,2]*60)
    sculpt(name,f,(-hi[0],lo[1],lo[2]),hi,m,HD,res=.013)
def crown(HD,z=.46,r=.275,m=None,y=.04,tall=.2,gems=True):
    g=m or gold()
    def cr(P):
        a=np.arctan2(P[...,0],-(P[...,1]-y)); q=np.sqrt(P[...,0]**2+(P[...,1]-y)**2); tip=z+.12+tall*np.abs(np.cos(a*3.5))**1.5; return smax(np.abs(q-r-.25*(P[...,2]-z-.04))-.028,np.maximum(z-.01-P[...,2],P[...,2]-tip),.015)*.7
    sculpt('crown',cr,(-r-.2,-r-.2,z-.06),(r+.2,r+.28,z+tall+.2),g,HD,res=.012); sculpt('crr',lambda P: np.sqrt((np.sqrt(P[...,0]**2+(P[...,1]-y)**2)-r)**2+(P[...,2]-z-.02)**2)-.042,(-r-.1,-r-.1,z-.08),(r+.1,r+.2,z+.1),g,HD,res=.012)
    if gems:
        for i in range(7): a=(i-3)*math.pi*2/7; sculpt(f'jw{i}',lambda P: ell(P,(0,0,0),(.045,.045,.05)),(-.07,)*3,(.07,)*3,[glow('jr','#ff3a5a',.7),glow('jb','#3ad0ff',.7)][i%2],HD,res=.01,loc=(math.sin(a)*(r+.04),y-math.cos(a)*(r+.04),z+.09))
def cape(J,m,w=.34,L=.74,z=.44,rag=.05):
    T=J['torso']; k,n=9,9; vs=[]; cj=J['cape']=joint('capej',T,(0,.20,z))
    for i in range(n):
        v=i/(n-1)
        for j in range(k): u=j/(k-1)*2-1; vs.append((u*(w+.16*v),.10+.10*v+.035*math.cos(u*9)*v-.10*u*u,-L*v+(rag*abs(math.sin(j*2.1)) if i==n-1 else 0)))
    poly('cp',vs,[(i*k+j,i*k+j+1,(i+1)*k+j+1,(i+1)*k+j) for i in range(n-1) for j in range(k-1)],m,cj,sub=2,solid=.03)
def pads(J,m,trim,s=1,spike=True):
    for n,sd in(('L',-1),('R',1)):
        A=J['arm'+n]; sculpt('bpad'+n,lambda P: smax(ell(P,(sd*.03,0,.05),(.205*s,.195*s,.165*s)),-.05-P[...,2],.02),(-.3,-.3,-.1),(.3,.3,.28),m,A); sculpt('bpr'+n,lambda P: smax(np.abs(ell(P,(sd*.03,0,.05),(.205*s,.195*s,.165*s)))-.028,np.abs(P[...,2]+.02)-.03,.015),(-.3,-.3,-.1),(.3,.3,.08),trim,A,res=.013)
        if spike: sculpt('bsp'+n,lambda P: U(*[cap(P,(sd*.03+x,y,.17*s),(sd*.05+x*2.2,y*2,.36*s),.045,.007) for x,y in((0,0),(.09,-.07),(-.07,.08))]),(-.35,-.3,.1),(.35,.3,.42),BONE(),A,res=.012)
def collar(J,m,seed=3,r=.36):
    env.P_=dict(env.__dict__.get('P_') or {},fur=m); rd=random.Random(seed); env.blob('collar',[(math.cos(a)*r,.04+math.sin(a)*.28,.44+.04*math.sin(a),.115+rd.uniform(-.015,.02)) for a in [i*2*math.pi/15 for i in range(15)] if not(-2.1<a-2*math.pi*(a>math.pi)<-1.0)],m,J['torso'],k=.03,res=.018)
def tail(J,m,par,loc,n,r0,r1,step,scute=None):
    p=par; J['tail']=[]
    for i in range(n):
        j=joint(f'tl{i}',p,loc); J['tail'].append(j); a=r0+(r1-r0)*i/n; b=r0+(r1-r0)*(i+1)/n; sculpt(f'tlm{i}',lambda P: cap(P,(0,0,0),(0,step,0),a,b),(-a-.05,-a-.05,-a-.05),(a+.05,step+b+.05,a+.05),m,j,res=.012)
        if scute: sculpt(f'tls{i}',lambda P: cap(P,(0,step*.4,a*.7),(0,step*.75,a+.09*(1-i/n*.5)),.05*(1-i/n*.5),.008),(-.09,-.05,-.02),(.09,step+.12,a+.18),scute,j,res=.011)
        p=j; loc=(0,step*.92,0)
def axehead(S,m,y0=.62,both=True,s=1.,name='ax2'):
    def bl(P):
        y=-P[...,1]-y0; z=P[...,2]; side=np.zeros_like(z) if both else np.maximum(0,-z)*3; z=np.abs(z)/s; w=np.interp(z,[.0,.08,.34],[.07,.085,.24]).astype('f4')*s; th=np.interp(z,[0,.1,.35],[.065,.055,.005]).astype('f4'); return np.maximum(np.maximum(np.maximum(np.abs(y)-w,np.abs(P[...,0])-th),(z-.34+1.3*(y/s)**2)*s),side)*.6
    k=.42*s; sculpt(name,bl,(-.1,-y0-k,-k),(.1,-y0+k,k),m,S,res=.011,smooth=3)
def haft(S,a=.24,b=.80,r=.042,col='#8a5a34'): sculpt('hf',lambda P: cap(P,(0,a,0),(0,-b,0),r,r*.95),(-.1,-b-.1,-.1),(.1,a+.1,.1),mat('gwood',col,.7,0,.5,.2,dark='#3a1f2a'),S,res=.011)
def spear(S,m,tip='steel',a=.5,b=.80,L=.30):
    haft(S,a,b,.032); sculpt('sph',lambda P: np.maximum(np.abs(P[...,0])-.03*np.clip((b+L+P[...,1])/L,0,1)-.004,np.maximum(np.abs(P[...,2])-.10*np.clip((b+L+P[...,1])/L,0,1)**.8*np.clip((-P[...,1]-b+.10)/.10,0,1),-b-L-P[...,1]))*.7,(-.06,-b-L-.03,-.14),(.06,-b+.08,.14),m,S,res=.009,smooth=1); sculpt('spr',lambda P: cyl(P,(0,-b+.02,0),.05,.05,.02,1),(-.1,-b-.1,-.1),(.1,-b+.12,.1),mat('gdl','#4a3038'),S,res=.01)
# ------------------------------------------------------------------ zombies
def zhead(J,skin,w=.31,jaw=.10,teeth=True,open_=.055,hair=None,seed=1):
    HD=J['head']
    def hd(P):
        d=smin(ell(P,(0,0,.30),(w,.30,.30)),ell(P,(0,-.11,.09),(w*.72,.20,.13+jaw*.3)),.08); d=smax(d,-mirror_x(lambda Q: ell(Q,(.125,-.30,.31),(.095,.10,.09)))(P),.03); d=smax(d,-ell(P,(0,-.335,.205),(.035,.05,.04)),.015)
        m=np.maximum(np.abs(P[...,2]-.065-.05*np.sin(P[...,0]*14))-open_*np.clip(1-(P[...,0]/.17)**2,0,1),np.abs(P[...,0])-.17); return smax(d,-np.maximum(m,P[...,1]+.17),.015)
    sculpt('zh',hd,(-.45,-.45,-.15),(.45,.42,.72),skin,HD,res=.013); sculpt('zmi',lambda P: ell(P,(0,-.08,.10),(w*.66,.18,.13)),(-.3,-.35,-.1),(.3,.2,.3),BLK(),HD)
    if teeth: sculpt('zt',lambda P: U(*[cap(P,(x,-.265+.6*x*x,.125),(x,-.27+.6*x*x,.075),.022,.012) for x in(-.10,-.035,.07)],*[cap(P,(x,-.27+.6*x*x,.0),(x,-.275+.6*x*x,.055),.022,.012) for x in(-.06,.02,.11)]),(-.2,-.35,-.05),(.2,-.15,.2),BONE(),HD,res=.009)
    if hair: env.blob('zhair',[(math.cos(a)*.20,.08+math.sin(a)*.17,.50+.05*math.cos(3*a),.115) for a in [i*.9 for i in range(7)]]+[(-.05,-.17,.56,.09),(.10,-.15,.55,.07)],hair,HD,k=.03,res=.016)
    for s in(-1,1): sculpt(f'zear{s}',lambda P: smax(ell(P,(s*(w+.02),.02,.26),(.05,.075,.10)),-ell(P,(s*(w+.05),-.03,.26),(.03,.05,.06)),.01),(-.45,-.15,.1),(.45,.2,.42),skin,HD,res=.012)
def shambler():
    J=frame('#93b86a','#33545c','#4a6fae','#1d2658','#5a4634',arms=(.95,.95,1.12)); sk=mat('gskin','#93b86a'); zhead(J,sk,hair=mat('zhr','#5a3a52',.8,0,.5,.15,dark='#22122e')); HD,T=J['head'],J['torso']; eyes(HD,.125,-.275,.31,.082,mat('zey','#fff2b0',.2,0,0,.6,edge=0),.026,sizes=(1.18,.86)); brows(HD,sk,.13,-.30,.415,-.03,.03)
    sculpt('ribs',lambda P: U(*[torus(P,(.10,-.16,.20+.07*i),.10,.018) for i in range(3)]),(-.05,-.32,.1),(.25,-.02,.42),BONE(),T,res=.01)
    sculpt('patch',lambda P: smax(np.abs(ell(P,(0,-.02,.16),(.29,.27,.265)))-.016,np.maximum(np.abs(P[...,0]+.17)-.07,np.abs(P[...,2]-.18)-.07),.01),(-.35,-.35,.05),(0,.1,.32),mat('zpt','#c98a4a',.8,0,.4,.1,dark='#5a3040'),T,res=.011); return J
def claws(J,m,l=.16):
    for n,s in(('L',-1),('R',1)): sculpt('clw'+n,lambda P: U(*[smin(cap(P,(x,-.07,-.30),(x*1.35,-.12,-.30-l*.6),.028,.02),cap(P,(x*1.35,-.12,-.30-l*.6),(x*1.4,-.07,-.30-l),.02,.004),.02) for x in(-.075,-.02,.035,.09)]),(-.2,-.25,-.35-l),(.2,.1,-.2),m,J['elb'+n],res=.010)
def ghoul():
    J=frame('#b7abd0','#4a3a78','#5b4a72','#22163e','#43324e',arms=(.82,.82,1.25),legs=(.86,.86,1.05),belly=(.86,.84,1),vest=False); sk=mat('gskin','#b7abd0'); HD,T=J['head'],J['torso']; zhead(J,sk,w=.29,open_=.085); eyes(HD,.12,-.27,.31,.062,glow('zred','#ff4a3a',2.6),0); brows(HD,sk,.12,-.30,.385,.055,.03); claws(J,BONE(),.20)
    horns(HD,sk,[(.27,.03,.28),(.40,.08,.38),(.50,.14,.56)],.09,.012,'gear')
    sculpt('spn',lambda P: U(*[cap(P,(0,.17+.02*i,.10+.10*i),(0,.31,.16+.11*i),.045,.01) for i in range(4)]),(-.1,.05,0),(.1,.4,.6),BONE(),T,res=.012); sculpt('grb',mirror_x(lambda P: U(*[cap(P,(.03,-.262+.01*i,.12+.075*i),(.17,-.19,.15+.075*i),.018) for i in range(3)])),(-.25,-.35,.05),(.25,-.1,.42),BONE(),T,res=.01); return J
def spitter():
    J=frame('#a8c23e','#35603a','#6b4a7a','#28164a','#5a3a62',belly=(1.28,1.30,1.12),arms=(.9,.9,.95),vest=False); sk=mat('gskin','#a8c23e'); HD,T=J['head'],J['torso']; zhead(J,sk,w=.33,teeth=False,open_=.11); eyes(HD,.135,-.285,.34,.07,mat('zey','#fff2b0',.2,0,0,.6,edge=0),.024,sizes=(.9,1.15)); g=glow('acid','#8fe82a',.9)
    sculpt('spm',lambda P: ell(P,(0,-.17,.065),(.15,.12,.085)),(-.2,-.32,-.05),(.2,0,.2),g,HD,res=.012); sculpt('drool',lambda P: U(cap(P,(.06,-.28,.01),(.07,-.30,-.14),.028,.036),cap(P,(-.05,-.29,.0),(-.05,-.30,-.07),.022,.028)),(-.12,-.36,-.22),(.14,-.2,.06),g,HD,res=.009)
    for i,(x,y,z,r) in enumerate(((.20,-.24,.24,.075),(-.17,-.30,.13,.09),(.04,-.33,.27,.055),(-.27,-.12,.30,.06),(.29,-.10,.10,.06))): sculpt(f'boil{i}',lambda P: ell(P,(0,0,0),(r,r,r)),(-.12,)*3,(.12,)*3,g,T,res=.011,loc=(x,y,z)); sculpt(f'boir{i}',lambda P: ell(P,(0,.02,0),(r*1.25,r,r*1.25)),(-.14,)*3,(.14,)*3,sk,T,res=.012,loc=(x,y+.02,z))
    blast(J,HD,(0,-.30,.06),glow('acid','#8fe82a',.9),(0,-1,-.12)); return J
def blast(J,par,loc,m,d,n=7,r=.10,core=None):
    """a jet of blobs (acid, fire) that only shows during the attack"""
    J['jet']=[]; J['jetd']=Vector(d).normalized(); o=J['jeto']=joint('jeto',par,loc)
    for i in range(n): j=joint(f'jt{i}',o); sculpt(f'jtm{i}',lambda P: smin(sphere(P,(0,0,0),r),cap(P,(0,0,0),(.0,r*1.2,r*.8),r*.6,.01),.03),(-r*1.7,)*3,(r*1.7,r*2.4,r*2),m if (core is None or i%2) else core,j,res=r/6); j.scale=(.001,)*3; J['jet'].append(j)
def brute():
    J=frame('#7fa58c','#2a4a66','#7a4a3a','#30162a','#4a3a52',arms=(1.35,1.35,1.12),legs=(1.25,1.2,1.0),belly=(1.30,1.22,1.10)); sk=mat('gskin','#7fa58c'); HD,T,S=J['head'],J['torso'],J['sword']; zhead(J,sk,w=.27,jaw=.25); HD.scale=(.92,.92,.92); eyes(HD,.115,-.275,.31,.06,glow('zye','#e8ff6a',1.6),0); brows(HD,sk,.115,-.30,.38,.05,.045); st=mat('stitch','#3a2438',.7,0,0,.1,edge=0)
    sculpt('stt',lambda P: U(*[cap(P,(.06+.035*i,-.335+.02*i,.10+.055*i-.03),(.02+.035*i,-.335+.02*i,.10+.055*i+.035),.012) for i in range(6)],cap(P,(.02,-.33,.08),(.24,-.235,.40),.010)),(-.05,-.42,0),(.35,-.15,.5),st,T,res=.009); sculpt('bolt',mirror_x(lambda P: cap(P,(.20,.0,.06),(.33,.0,.06),.045,.055)),(-.42,-.1,-.05),(.42,.1,.16),IRON(),HD,res=.012); pads(J,IRON(),mat('gdl','#4a3a52'),.95,False)
    haft(S,.2,.36); sculpt('clv',lambda P: smax(np.maximum(np.maximum(np.abs(P[...,0])-.035*np.clip((P[...,2]+.36)/.36,.1,1),np.abs(P[...,1]+.66)-.32),np.maximum(-P[...,2]-.32,P[...,2]-.09)),-cyl(P,(0,-.88,.0),.045,.2,.01,0),.01)*.8,(-.08,-1.03,-.38),(.08,-.30,.14),STEEL(),S,res=.012,smooth=1); return J
def zlord():
    J=frame('#d9d2b8','#6a5a86','#4a2f86','#180c40','#33205e',arms=(1.15,1.15,1.15),legs=(1.1,1.1,1.0),belly=(1.12,1.08,1.10)); bone=BONE(); HD,T,S=J['head'],J['torso'],J['sword']; fel=glow('fel','#4dff7a',1.5); env.P_=dict(bone=bone,dark=BLK(),fire=fel,th2=mat('gwood','#8a5a34')); env.skull(HD,(0,-.02,.08),1.05,horns=False); HD.scale=(1.05,)*3; crown(HD,.52,.27,y=.0,tall=.24); pads(J,mat('zpad','#4a3a6e',.4,.3,.5,.5,edge=.7,dark='#160c30'),gold(),1.1); cape(J,mat('zcape','#6a34b8',.75,0,.5,.2,dark='#200a50'),.36,.80,rag=.16); collar(J,mat('zfur','#3a3050',.9,0,.6,.1,edge=.5,dark='#120a22'))
    sculpt('zrib',mirror_x(lambda P: U(*[cap(P,(.02,-.305+.02*i,.10+.085*i),(.21,-.23,.14+.085*i),.024) for i in range(4)])),(-.3,-.42,.02),(.3,-.1,.52),bone,T,res=.011); sculpt('zgem',lambda P: ell(P,(0,-.33,.30),(.06,.045,.075)),(-.1,-.42,.2),(.1,-.24,.4),fel,T,res=.01)
    sculpt('zsw',lambda P: np.maximum(np.maximum(np.abs(P[...,0])-.030*np.clip(1-np.abs(P[...,2])/.13,.1,1)-.004,np.abs(P[...,2])-.115-.02*np.sin(P[...,1]*26)),np.maximum(-P[...,1]-1.18+1.6*np.abs(P[...,2]),P[...,1]+.12))*.7,(-.07,-1.22,-.18),(.07,-.08,.18),mat('zbl','#8fe8c0',.25,.4,.3,.6,edge=.6,dark='#1f5a6a',emit=.35),S,res=.011,smooth=1); sculpt('zgd',lambda P: smin(cap(P,(0,-.10,-.22),(0,-.10,.22),.045,.045),ell(P,(0,-.10,0),(.07,.07,.08)),.03),(-.12,-.22,-.32),(.12,.02,.32),gold(),S,res=.012); haft(S,.26,.1,.045,'#4a2f5a'); return J
# ------------------------------------------------------------------ minotaurs
def bull(J,fur,dark,muz='#e2b48a',hpts=None,hr=.10,hornm=None,ring=True,eyec=None,s=1.):
    f=mat('gskin',fur); m=mat('muz',muz,.55,0,.4,.3,dark='#8a4a44'); HD=J['head']; HD.scale=(s,)*3; hm=hornm or BONE()
    def hd(P): d=smin(ell(P,(0,.02,.30),(.29,.29,.27)),ell(P,(0,-.17,.20),(.20,.20,.18)),.10); return smin(d,mirror_x(lambda Q: cap(Q,(.06,-.25,.385),(.22,-.18,.43),.06,.045))(P),.04)
    sculpt('bh',hd,(-.42,-.5,-.05),(.42,.42,.68),f,HD,res=.014)
    def mz(P): d=smin(sell(P,(0,-.34,.13),(.185,.14,.125),2.4),ell(P,(0,-.27,.03),(.14,.13,.075)),.05); d=smax(d,-mirror_x(lambda Q: ell(Q,(.075,-.475,.165),(.033,.04,.026)))(P),.012); return smax(d,-np.maximum(np.abs(P[...,2]-.045-.5*P[...,0]**2)-.012,P[...,1]+.30),.01)
    sculpt('bmz',mz,(-.28,-.55,-.10),(.28,-.05,.32),m,HD,res=.012); eyes(HD,.145,-.235,.325,.056,eyec or mat('beye','#ffe23a',.15,0,0,.6,edge=0),.028)
    if ring: sculpt('bring',lambda P: torus(P,(0,-.49,.075),.058,.017,axis=1),(-.1,-.55,-.02),(.1,-.42,.17),gold(),HD,res=.008)
    for sd,n in((-1,'L'),(1,'R')): e=J['ear'+n]; e.location=(sd*.25,.06,.30); sculpt('bear'+n,lambda P: smax(smin(cap(P*V(sd,1,1),(0,0,0),(.13,.03,-.03),.06,.075),cap(P*V(sd,1,1),(.13,.03,-.03),(.27,.06,-.09),.075,.02),.04),np.abs(P[...,1]-.2*np.abs(P[...,0]))-.035,.02),(-.38,-.15,-.22),(.38,.2,.14),f,e,res=.013)
    horns(HD,hm,hpts or [(.19,.04,.47),(.40,.05,.52),(.55,-.03,.66),(.55,-.10,.84)],hr,.014)
    env.blob('forelock',[(0,-.12,.55,.12),(-.09,-.05,.57,.11),(.09,-.05,.57,.11),(0,.06,.58,.14),(0,-.20,.50,.08)],mat('mane',dark,.85,0,.6,.15,edge=.4,dark='#160a18'),HD,k=.03,res=.016)
    rm('ftL','ftR','wrapL','wrapR'); hoof=mat('hoof','#3b2f3c',.5,0,.4,.4,dark='#140c1a')
    for n in('L','R'): sculpt('hoof'+n,lambda P: smax(smax(cap(P,(0,-.02,-.12),(0,-.05,-.22),.10,.14),-.236-P[...,2],.015),-np.maximum(np.abs(P[...,0])-.014,P[...,1]+.10),.01),(-.2,-.25,-.27),(.2,.2,0),hoof,J['knee'+n],res=.013); env.blob('fet'+n,[(math.cos(a)*.085,-.01+math.sin(a)*.085,-.115,.055) for a in [i*1.05 for i in range(6)]],mat('mane',dark),J['knee'+n],k=.02,res=.015)
    tail(J,f,J['hips'],(0,.20,.02),4,.045,.028,.11); env.blob('tuft',[(0,.12,0,.075),(0,.19,-.01,.06)],mat('mane',dark),J['tail'][-1],k=.03,res=.014)
def mframe(fur,fd,leath,ld,loin,b=1.,**k): return frame(fur,fd,leath,ld,loin,arms=(1.18*b,1.18*b,1.08),legs=(1.05*b,1.05*b,1.),belly=(1.14*b,1.08*b,1.06),**k)
def strap(J,m,col=None): sculpt('mstr',lambda P: smax(np.abs(smin(ell(P,(0,-.02,.16),(.315,.285,.275)),ell(P,(0,.03,.34),(.295,.235,.20)),.1))-.024,np.abs(P[...,0]*.75+P[...,2]-.24)-.045,.02),(-.42,-.4,-.1),(.42,.4,.6),m,J['torso'],res=.014)
def mwarrior():
    J=mframe('#a8623a','#46203a','#b8322f','#4a0f2a','#8a2a34',vest=False); bull(J,'#a8623a','#5a2f2a'); strap(J,mat('gdl','#8a2a34')); pads(J,IRON(),gold(),.92,False); S=J['sword']; haft(S,.28,.86); axehead(S,STEEL(),.66,False,1.1); return J
def mcharger():
    J=mframe('#4a4358','#171026','#8a2a34','#3a0d22','#5a2030',b=1.12,vest=False); bull(J,'#4a4358','#2a2036',muz='#8f7f96',hpts=[(.19,-.02,.46),(.40,-.06,.50),(.52,-.22,.54),(.50,-.44,.60)],hr=.115,eyec=glow('mred','#ff5a2a',2.),s=1.10); HD=J['head']; pads(J,IRON(),mat('gdl','#5a2030'),1.)
    sculpt('brw',lambda P: smax(smax(np.abs(smin(ell(P,(0,.02,.30),(.31,.31,.29)),ell(P,(0,-.17,.22),(.205,.215,.19)),.1))-.028,np.abs(P[...,0])-.10,.02),np.maximum(.30-P[...,2],P[...,1]),.02),(-.2,-.5,.25),(.2,.1,.7),IRON(),HD,res=.013); strap(J,mat('gdl','#5a2030')); return J
def mhurler():
    J=mframe('#d0965a','#6a3440','#5f7f3a','#24382a','#6a5a34',b=.94); bull(J,'#d0965a','#7a4a2a',hpts=[(.19,.05,.47),(.33,.10,.58),(.36,.10,.74)],hr=.085); S=J['sword']; spear(S,STEEL(),a=.55,b=.62); q=joint('quiv',J['torso'],(.05,.27,.30)); q.rotation_euler=rad(12,-28,0); sculpt('qv',lambda P: smax(cyl(P,(0,0,0),.11,.22,.03),-cyl(P,(0,0,.2),.085,.14,.01),.01),(-.2,-.2,-.3),(.2,.2,.3),mat('gdl','#6a5a34'),q,res=.014)
    for i,(x,y) in enumerate(((-.045,0),(.04,.035),(.03,-.045))): sculpt(f'jv{i}',lambda P: U(cap(P,(x,y,-.1),(x*1.5,y*1.5,.50),.018),cap(P,(x*1.5,y*1.5,.50),(x*1.6,y*1.6,.68),.045,.004)),(-.16,-.16,-.15),(.16,.16,.74),[mat('gwood','#8a5a34'),STEEL()][i%2],q,res=.01)
    return J
def skirt(J,col,dark,hem=None,L=.29,w=.36):
    m=mat('gskirt',col,.8,0,.5,.15,dark=dark); q=J['skirt']=joint('skirt',J['hips'],(0,0,.06)); rm('loinfl','loinbk')
    def f(P): a=np.arctan2(P[...,1],P[...,0]); z=np.clip(-P[...,2]/L,0,1); qd=np.sqrt(P[...,0]**2+P[...,1]**2)-(.27+(w-.27)*z+.014*z*np.cos(a*8)); return smax(np.abs(qd)-.022,np.maximum(P[...,2]-.05,-L+.04*np.abs(np.sin(a*5))-P[...,2]),.015)*.8
    sculpt('hsk',f,(-.55,-.55,-L-.05),(.55,.55,.1),m,q,res=.015)
def mshaman():
    J=mframe('#cfc6d8','#6a5a8a','#2f7f9a','#123a5a','#2a5a72'); bull(J,'#cfc6d8','#f4eefc',muz='#f0c0b0'); skirt(J,'#2f7f9a','#123a5a'); HD,T,S=J['head'],J['torso'],J['sword']; staff(J,'#8a5a34'); o=J['orb']=joint('orb',S,(0,-1.0,0)); o.rotation_euler=rad(90,0,0); g=glow('sun','#ffb52e',2.6); env.P_=dict(bone=BONE(),dark=BLK(),fire=g,th2=mat('gwood','#8a5a34')); env.skull(o,(0,0,-.05),.42); J['spark']='#ffd35a'
    sculpt('beads',lambda P: U(*[sphere(P,(math.sin(a)*.32,-.02-math.cos(a)*.33,.36-.16*math.cos(a)),.045) for a in [(i-3)*.42 for i in range(7)]]),(-.42,-.44,.1),(.42,.2,.45),gold(),T,res=.012); sculpt('mrun',lambda P: smax(ell(P,(0,-.365,.13),(.075,.04,.085)),0*P[...,0]-1,.01),(-.12,-.44,.02),(.12,-.28,.25),g,T,res=.01); return J
def mking():
    J=mframe('#8a4a34','#36142e','#b8322f','#4a0f2a','#7a2030',b=1.14); bull(J,'#8a4a34','#3a1a22',hpts=[(.20,.04,.47),(.46,.06,.50),(.68,-.02,.64),(.72,-.10,.92)],hr=.13,s=1.08); HD,T,S=J['head'],J['torso'],J['sword']; crown(HD,.56,.20,y=.03,tall=.18); pads(J,IRON(),gold(),1.12); cape(J,mat('bcape','#c4262f',.7,0,.5,.2,dark='#4a0a2a')); collar(J,mat('fur','#e8d8b8',.9,0,.6,.1,edge=.5,dark='#8a5a4a')); haft(S,.34,1.0,.05); axehead(S,mat('kaxe','#ffcf5a',.28,.5,.4,.6,edge=.6,dark='#8a3d10'),.78,True,1.25)
    sculpt('hornb',mirror_x(lambda P: torus(P,(.55,.02,.56),.115,.03,axis=0)),(-.65,-.18,.4),(.65,.2,.74),gold(),HD,res=.012); return J
# ------------------------------------------------------------------ lizardfolk
def liz(J,skin,belly='#e8dc8a',snout=.30,wide=.15,eye='#ffd23a',crest='#ff6a3a',bumps=False,tl=(.12,.03,6),s=1.,bd='#8a7a3a'):
    sk=mat('gskin',skin); be=mat('lbelly',belly,.55,0,.4,.3,dark=bd); HD=J['head']; T=J['torso']; HD.scale=(s,)*3; ye=-.12-snout
    def hd(P):
        d=smin(ell(P,(0,.03,.30),(.27,.29,.24)),smin(sell(P,(0,-.10-snout*.45,.23),(wide+.045,.10+snout*.62,.085),2.6),ell(P,(0,ye,.25),(wide*.92,.09,.085)),.05),.09); d=smin(d,mirror_x(lambda Q: ell(Q,(.155,-.10,.44),(.095,.115,.10)))(P),.05); d=smax(d,-mirror_x(lambda Q: ell(Q,(.05,ye-.075,.30),(.02,.03,.018)))(P),.01)
        if bumps: d=d-.012*np.maximum(0,np.sin(P[...,0]*42)*np.sin(P[...,1]*34))*(P[...,2]>.28)
        return d
    sculpt('lh',hd,(-.42,ye-.18,.05),(.42,.42,.62),sk,HD,res=.013)
    sculpt('ljaw',lambda P: smin(sell(P,(0,-.08-snout*.45,.085),(wide+.02,.08+snout*.60,.055),2.6),ell(P,(0,.04,.12),(.20,.19,.12)),.06),(-.35,ye-.12,-.08),(.35,.3,.3),be,HD,res=.013)
    n=5 if snout<.34 else 7; sculpt('lt',mirror_x(lambda P: U(*[cap(P,(wide*(.55+.45*min(1,i/2)),ye+.02+i*(snout+.08)/n,.165),(wide*(.60+.45*min(1,i/2)),ye+.01+i*(snout+.08)/n,.095),.026,.006) for i in range(n)])),(-.3,ye-.08,.05),(.3,.05,.22),BONE(),HD,res=.009)
    for sd in(-1,1): sculpt(f'ley{sd}',lambda P: ell(P,(sd*.175,-.155,.455),(.072,.075,.07)),(-.3,-.3,.35),(.3,0,.56),mat('leye',eye,.15,0,0,.6,edge=0),HD,res=.009); sculpt(f'lep{sd}',lambda P: ell(P,(sd*.195,-.222,.455),(.017,.018,.055)),(-.3,-.3,.35),(.3,-.15,.56),BLK(),HD,res=.006)
    brows(HD,sk,.17,-.18,.525,.02,.035)
    if crest:
        c=mat('crest',crest,.6,0,.4,.25,dark='#7a1a3a')
        for i in range(5): z0,y0=[(.50,-.08),(.53,.06),(.50,.20),(.40,.30),(.26,.34)][i]; dz,dy=[(.20,.06),(.26,.14),(.24,.22),(.16,.26),(.06,.24)][i]; sculpt(f'cr{i}',lambda P: np.maximum(cap(P,(0,y0,z0),(0,y0+dy,z0+dz),.075,.012),np.abs(P[...,0])-.03),(-.06,y0-.12,z0-.12),(.06,y0+dy+.06,z0+dz+.06),c,HD,res=.011)
    rm('wrapL','wrapR'); sculpt('lbel',lambda P: smax(np.abs(smin(ell(P,(0,-.02,.16),(.28,.262,.258)),ell(P,(0,.03,.34),(.26,.21,.18)),.1))-.018,smax(np.abs(P[...,0])-.17,P[...,1]+.05,.02),.02)+.006*np.sin(P[...,2]*70),(-.35,-.36,-.1),(.35,.05,.55),be,T,res=.012); bpy.data.objects['lbel'].scale=bpy.data.objects['belly'].scale
    tail(J,sk,J['hips'],(0,.17,.0),tl[2],tl[0],tl[1],.115,mat('crest',crest or '#6a8a3a'))
def scaleguard():
    J=frame('#4fae4a','#134a4a','#b98a3a','#4a2a2a','#7a4a2c',vest=False); liz(J,'#4fae4a'); S=J['sword']; spear(S,mat('obs','#3fd8c0',.2,.1,.3,.7,edge=.6,dark='#12505a'),a=.5,b=.72); sh=J['shd']=joint('sh',J['elbL'],(-.12,-.10,-.16)); sh.rotation_euler=rad(0,-14,-30); rim=mat('shr','#d8b05a',.6,0,.4,.3,dark='#5a3320')
    sculpt('shell',lambda P: smax(ell(P,(0,.03,0),(.33,.17,.37)),P[...,1]-.03,.02)-.014*np.maximum(np.abs(np.sin(P[...,0]*14+1.57)),np.abs(np.sin(P[...,2]*12))),(-.4,-.22,-.45),(.4,.1,.45),mat('shl','#8a5f34',.55,0,.5,.35,edge=.6,dark='#321a2a'),sh,res=.014); sculpt('shsp',lambda P: U(*[cap(P,(x,-.08+.25*(x*x+z*z),z),(x*1.15,-.24+.25*(x*x+z*z),z*1.15),.075,.012) for x,z in((0,0),(.17,.13),(-.17,.13),(.17,-.15),(-.17,-.15))]),(-.32,-.3,-.32),(.32,.1,.32),rim,sh,res=.013); sculpt('shrim',lambda P: torus(P,(0,.02,0),.335,.04,axis=1,sq=(1,1.10)),(-.45,-.08,-.48),(.45,.12,.48),rim,sh,res=.014); return J
def dartfang():
    J=frame('#35b8b0','#0f4a72','#7a4a8a','#2a1650','#5a3a6a',arms=(.88,.88,1.02),legs=(.92,.92,1.05),belly=(.90,.88,1.),vest=False); liz(J,'#35b8b0','#f0e2a8',snout=.22,wide=.13,crest='#ffb52e',tl=(.095,.022,7)); S=J['sword']; w=mat('gwood','#c79a4a',.7,0,.5,.2,dark='#5a3320'); sculpt('bg',lambda P: smax(U(cap(P,(0,.24,0),(0,-.86,0),.040),*[torus(P,(0,y,0),.042,.016,axis=1) for y in(-.8,-.5,-.2,.18)]),-cap(P,(0,-.8,0),(0,-1,0),.024),.005),(-.09,-.95,-.09),(.09,.32,.09),w,S,res=.010); strap(J,mat('gdl','#5a3a6a')); sculpt('fth',lambda P: np.maximum(cap(P,(.0,-.52,0),(.0,-.44,-.24),.02,.05),np.abs(P[...,0])-.015),(-.05,-.62,-.32),(.05,-.35,.05),mat('crest','#ffb52e'),S,res=.01); blast(J,S,(0,-.9,0),glow('dart','#ffe26a',1.6),(0,-1,0),3,.045); return J
def seer():
    J=frame('#8fcf4a','#2a6a4a','#2f6f8a','#10305a','#2a4a6a',arms=(.95,.95,1),vest=True); liz(J,'#8fcf4a',crest=None,snout=.26); skirt(J,'#2f6f8a','#10305a'); HD,T,S=J['head'],J['torso'],J['sword']; cols=[mat('fe1','#ff5a45',.7,0,.4,.2,dark='#8a1c3a'),mat('fe2','#ffc93a',.7,0,.4,.2,dark='#a3501f'),mat('fe3','#3fe0c8',.7,0,.4,.2,dark='#106a7a')]
    for i in range(7): a=(i-3)*.38; sculpt(f'fth{i}',lambda P: np.maximum(smin(cap(P,(math.sin(a)*.24,.16,.34+math.cos(a)*.18),(math.sin(a)*.50,.26,.34+math.cos(a)*.52),.045,.08),cap(P,(math.sin(a)*.50,.26,.34+math.cos(a)*.52),(math.sin(a)*.62,.30,.34+math.cos(a)*.70),.08,.01),.03),np.abs(P[...,1]-.16-.3*(np.sqrt(P[...,0]**2+(P[...,2]-.34)**2)-.2))-.028),(-.75,-.0,.3),(.75,.5,1.15),cols[i%3],HD,res=.014)
    sculpt('beads',lambda P: U(*[sphere(P,(math.sin(a)*.30,-.02-math.cos(a)*.31,.36-.16*math.cos(a)),.045) for a in [(i-3)*.42 for i in range(7)]]),(-.4,-.42,.1),(.4,.2,.45),BONE(),T,res=.012); staff(J,'#8a6a3a'); g=glow('heal','#4affc8',2.4); o=J['orb']=joint('orb',S,(0,-.98,0)); sculpt('orb',lambda P: sphere(P,(0,0,0),.12),(-.16,)*3,(.16,)*3,g,o,res=.012); J['spark']='#7affd8'
    sculpt('snk',lambda P: smin(cap(P,(0,-.74,0),(0,-.86,.13),.05,.045),smin(cap(P,(0,-.86,.13),(0,-1.04,.16),.045,.045),cap(P,(0,-1.04,.16),(0,-1.17,.05),.045,.06),.04),.04),(-.1,-1.26,-.08),(.1,-.66,.26),mat('snk','#c79a2e',.4,.4,.4,.5,dark='#6a3a14'),S,res=.011); return J
def crocb():
    J=frame('#5f8a4a','#1c3f4a','#6a4a3a','#2a1626','#5a4634',arms=(1.32,1.32,1.08),legs=(1.22,1.2,1.),belly=(1.28,1.2,1.08),vest=False); liz(J,'#5f8a4a','#d8c88a',snout=.44,wide=.17,bumps=True,crest='#3f6a3a',tl=(.17,.04,6)); strap(J,mat('gdl','#5a4634')); S=J['sword']; haft(S,.26,.84,.05); sculpt('maul',lambda P: smax(sell(P,(0,-.78,0),(.19,.18,.30),3.2)+.02*np.sin(P[...,2]*21)*np.sin(P[...,1]*17),np.abs(P[...,2])-.27,.03),(-.25,-1.05,-.36),(.25,-.52,.36),mat('stn','#9aa3b8',.8,0,.5,.2,edge=.6,dark='#3b4270'),S,res=.015); sculpt('mlr',lambda P: U(torus(P,(0,-.78,.12),.20,.03),torus(P,(0,-.78,-.12),.20,.03)),(-.26,-1.05,-.2),(.26,-.5,.2),mat('gdl','#5a4634'),S,res=.013); return J
def crocking():
    J=frame('#3f9a5a','#0f3f50','#c98a2e','#5a2a1a','#b8322f',arms=(1.30,1.30,1.12),legs=(1.25,1.2,1.),belly=(1.30,1.2,1.1),vest=False); liz(J,'#3f9a5a','#f2dc8a',snout=.42,wide=.17,bumps=True,crest='#ff5a3a',tl=(.18,.045,6),s=1.06); HD,T,S=J['head'],J['torso'],J['sword']; crown(HD,.52,.21,y=.08,tall=.12); pads(J,gold(),mat('teal','#1fb8a8',.5,0,.4,.3,dark='#0d4a60'),1.08,False); cols=[mat('fe1','#ff5a45',.7,0,.4,.2,dark='#8a1c3a'),mat('fe3','#1fd8c0',.7,0,.4,.2,dark='#106a7a')]
    for i in range(7): a=(i-3)*.30; sculpt(f'fth{i}',lambda P: np.maximum(smin(cap(P,(math.sin(a)*.20,.28,.50+math.cos(a)*.10),(math.sin(a)*.46,.40,.50+math.cos(a)*.44),.05,.09),cap(P,(math.sin(a)*.46,.40,.50+math.cos(a)*.44),(math.sin(a)*.58,.45,.50+math.cos(a)*.64),.09,.012),.03),np.abs(P[...,1]-.28-.3*(np.sqrt(P[...,0]**2+(P[...,2]-.5)**2)-.1))-.03),(-.75,.1,.4),(.75,.65,1.3),cols[i%2],HD,res=.015)
    cape(J,mat('bcape','#1f8f9a',.7,0,.5,.2,dark='#0a2f50')); sculpt('kpec',lambda P: smax(np.abs(ell(P,(0,.0,.36),(.40,.36,.20)))-.03,np.maximum(P[...,1]-.05,.20-P[...,2]),.02),(-.5,-.45,.1),(.5,.15,.62),gold(),T,res=.015); sculpt('kgem',lambda P: ell(P,(0,-.37,.30),(.07,.05,.08)),(-.12,-.46,.18),(.12,-.28,.42),glow('kg','#3affd8',1.6),T,res=.011)
    def cl(P): y=-P[...,1]; return np.maximum(np.maximum(np.abs(P[...,0])-.055,np.abs(P[...,2])-np.interp(y,[.0,.2,.9,1.05],[.05,.07,.19,.15])),np.maximum(y-1.05,-.26-y))-.02
    sculpt('kcl',cl,(-.12,-1.12,-.26),(.12,.32,.26),mat('gwood','#a8642f',.7,0,.5,.2,dark='#3a1f2a'),S,res=.013); sculpt('kob',lambda P: U(*[np.maximum(cap(P,(0,-.32-.15*i,s*(.10+.022*i)),(0,-.36-.15*i,s*(.24+.024*i)),.07,.012),np.abs(P[...,0])-.03) for i in range(5) for s in(-1,1)]),(-.06,-1.12,-.40),(.06,-.2,.40),mat('obs','#2a3a52',.15,.2,.3,.8,edge=.8,dark='#0c1024'),S,res=.012); return J
# ------------------------------------------------------------------ dragonkin
def kob(J,skin,snout=.22,hc=None,crest='#ffb52e'):
    liz(J,skin,'#ffd98a',snout=snout,wide=.13,eye='#fff06a',crest=crest,tl=(.09,.02,6),bd='#a3501f'); horns(J['head'],hc or BONE(),[(.15,.10,.47),(.22,.24,.60),(.24,.42,.66)],.065,.010)
def kobold():
    J=frame('#e8622f','#6a1438','#5a4a6a','#1f1636','#4a3048',arms=(.9,.9,1.),legs=(.92,.92,1.),belly=(.92,.90,1.)); kob(J,'#e8622f'); S=J['sword']; spear(S,STEEL(),a=.5,b=.68); sculpt('kpad',lambda P: smax(ell(P,(-.02,0,.03),(.17,.165,.14)),-.05-P[...,2],.02),(-.25,-.25,-.1),(.25,.25,.25),IRON(),J['armL']); return J
def flamecaller():
    J=frame('#b8324a','#3f0a3a','#3a2a52','#120a28','#2a1c40',arms=(.95,.95,1.)); kob(J,'#b8324a',crest='#ff8a2a'); skirt(J,'#3a2a52','#120a28',L=.30); HD,T,S=J['head'],J['torso'],J['sword']; g=glow('flm','#ff8a1f',3.2); staff(J,'#4a3040'); o=J['orb']=joint('orb',S,(0,-.98,0)); o.rotation_euler=rad(90,0,0); sculpt('fl',lambda P: smin(ell(P,(0,0,.06),(.13,.12,.13)),U(cap(P,(0,0,.1),(.02,.03,.40),.10,.008),cap(P,(-.08,.0,.05),(-.14,.02,.26),.055,.006),cap(P,(.08,0,.05),(.15,.02,.24),.055,.006)),.05),(-.28,-.2,-.12),(.28,.22,.5),g,o,res=.013); sculpt('clw',lambda P: U(*[smin(cap(P,(0,0,-.16),(x*.15,y*.15,-.04),.035,.03),cap(P,(x*.15,y*.15,-.04),(x*.17,y*.17,.12),.03,.006),.03) for x,y in((1,0),(-1,0),(0,1),(0,-1))]),(-.25,-.25,-.24),(.25,.25,.18),gold(),o,res=.012); J['spark']='#ffb03a'
    m=mat('mantle','#ff7a2a',.7,0,.5,.2,dark='#8a1c2a'); sculpt('mant',lambda P: smax(np.abs(ell(P,(0,.02,.34),(.36,.31,.20)))-.026,np.maximum(.30+.05*np.abs(np.sin(np.arctan2(P[...,1],P[...,0])*5))-P[...,2],0*P[...,0]-1),.02),(-.45,-.4,.2),(.45,.42,.6),m,T,res=.014); return J
def wing(J,par,n,sd,m,bone,span,loc):
    """bat wing: an arm, a hand joint and a scalloped membrane"""
    A=J['wng'+n]=joint('wng'+n,par,loc); B=J['wn2'+n]=joint('wn2'+n,A,(sd*span*.42,.04,span*.22)); s=span
    sculpt('wa'+n,lambda P: cap(P,(0,0,0),(sd*s*.42,.04,s*.22),.055,.045),(-s*.5-.1,-.1,-.1),(s*.5+.1,.15,s*.3+.1),bone,A,res=.014)
    tips=[(sd*s*.72,.10,s*.42),(sd*s*.78,.20,-.02*s),(sd*s*.52,.26,-.36*s),(sd*s*.12,.24,-.52*s)]
    sculpt('wf'+n,lambda P: U(*[cap(P,(0,0,0),t,.040,.010) for t in tips[:3]],cap(P,(0,0,0),(sd*.02,-.03,.16),.035,.004)),(-s*.9,-.1,-s*.65),(s*.9,.35,s*.6),bone,B,res=.014)
    q=[Vector(t) for t in tips]; root=Vector((-sd*s*.42,.10,-s*.42)); q.append(root+Vector((0,.05,0))); vs=[(0,0,0)]; fs=[]
    for i in range(4):
        for k in range(5): u=k/5; p=q[i].lerp(q[i+1],u); p=p*(1-.22*math.sin(u*math.pi)); vs.append(tuple(p))
    vs.append(tuple(q[4])); vs.append((-sd*s*.40,.0,-s*.20)); nn=len(vs); fs=[(0,i,i+1) for i in range(1,nn-1)]; poly('wm'+n,vs,fs,m,B,solid=.022,smooth=False)
def drake(skin,dark,belly,scale=1.,wings=None,neck=.17,crest='#ffb52e',horn=None,fat=1.,legs=1.,headr=1.,fly=False,crownit=False,tn=6):
    sk=mat('gskin',skin,.5,0,.5,.35,sss=.08,edge=.45,dark=dark); be=mat('lbelly',belly,.55,0,.4,.3,dark='#a3501f'); bone=BONE(); blk=BLK(); cr=mat('crest',crest,.6,0,.4,.25,dark='#7a1a3a'); J={'pl':[]}; R=J['root']=joint('root'); R.rotation_euler=rad(0,0,52); MR=J['mir']=joint('mir',R); MR.scale=(-scale,scale,scale); h=.44*legs if not fly else .85
    J['h']=h; H=J['hips']=joint('hips',MR,(0,.06,h)); f=fat
    sculpt('db',lambda P: smin(ell(P,(0,.10,.02),(.27*f,.36,.27*f)),ell(P,(0,-.20,.09),(.24*f,.25,.25*f)),.14),(-.45,-.55,-.4),(.45,.6,.5),sk,H,res=.015); sculpt('dbb',lambda P: smax(np.abs(smin(ell(P,(0,.10,.02),(.275*f,.365,.275*f)),ell(P,(0,-.20,.09),(.245*f,.255,.255*f)),.14))-.016,smax(np.abs(P[...,0])-.15*f,P[...,2]+.02+.35*(P[...,1]+.25),.02),.02)+.005*np.sin(P[...,1]*60),(-.45,-.55,-.4),(.45,.6,.5),be,H,res=.013)
    for i in range(5): y=-.24+.16*i; sculpt(f'dsp{i}',lambda P: np.maximum(cap(P,(0,0,0),(0,.09,.17),.07,.01),np.abs(P[...,0])-.035),(-.09,-.12,-.1),(.09,.2,.25),cr,H,res=.012,loc=(0,y,.27*f+.05-.25*abs(y-.02)**1.5))
    p=H; loc=(0,-.32,.20); J['neck']=[]
    for i in range(3): j=joint(f'nk{i}',p,loc); J['neck'].append(j); a=.17-.018*i; sculpt(f'nkm{i}',lambda P: cap(P,(0,0,0),(0,0,neck),a*f,(a-.018)*f),(-.27,-.27,-.27),(.27,.27,neck+.25),sk,j,res=.014); sculpt(f'nkb{i}',lambda P: smax(np.abs(cap(P,(0,-.012,0),(0,-.012,neck),a*f,(a-.018)*f))-.012,smax(P[...,1]+a*.55,np.abs(P[...,0])-.10,.01),.01),(-.2,-.28,-.2),(.2,.05,neck+.2),be,j,res=.013); sculpt(f'nks{i}',lambda P: np.maximum(cap(P,(0,a*.8,neck*.5),(0,a+.14,neck*.5+.10),.055,.01),np.abs(P[...,0])-.03),(-.07,0,0),(.07,.36,neck+.25),cr,j,res=.012); p=j; loc=(0,0,neck)
    HD=J['head']=joint('head',p,(0,-.02,neck+.02)); HD.scale=(headr,)*3; HD.location=(0,-.02,neck)
    def hd(P): d=smin(ell(P,(0,.0,.08),(.215,.22,.18)),sell(P,(0,-.27,.045),(.125,.20,.085),2.5),.09); d=smin(d,mirror_x(lambda Q: cap(Q,(.05,-.20,.19),(.17,-.05,.24),.055,.045))(P),.04); d=smin(d,mirror_x(lambda Q: ell(Q,(.055,-.42,.10),(.045,.05,.04)))(P),.03); return smax(d,-mirror_x(lambda Q: ell(Q,(.06,-.465,.11),(.018,.03,.015)))(P),.01)
    sculpt('dh',hd,(-.35,-.6,-.2),(.35,.35,.42),sk,HD,res=.012); sculpt('dt',mirror_x(lambda P: U(*[cap(P,(.095-.012*(i==0),-.43+.075*i,-.01),(.10-.012*(i==0),-.435+.075*i,-.08),.022,.005) for i in range(4)])),(-.17,-.5,-.12),(.17,-.12,.05),bone,HD,res=.008); jw=J['jaw']=joint('jaw',HD,(0,-.02,-.03)); sculpt('dj',lambda P: smin(sell(P,(0,-.22,-.03),(.105,.19,.045),2.5),ell(P,(0,.02,.0),(.15,.12,.08)),.05),(-.25,-.48,-.14),(.25,.2,.14),be,jw,res=.012); sculpt('djt',lambda P: ell(P,(0,-.20,.012),(.07,.16,.022)),(-.12,-.4,-.03),(.12,0,.06),glow('mth','#ff6a2a',1.4),jw,res=.011)
    for s in(-1,1): sculpt(f'de{s}',lambda P: ell(P,(s*.145,-.155,.145),(.058,.062,.055)),(-.27,-.28,.05),(.27,-.05,.25),glow('dey','#ffe23a',.9),HD,res=.009); sculpt(f'dp{s}',lambda P: ell(P,(s*.168,-.205,.142),(.014,.016,.042)),(-.27,-.28,.05),(.27,-.12,.25),blk,HD,res=.006); sculpt(f'dfr{s}',lambda P: np.maximum(U(*[cap(P,(s*.17,.02,.05),(s*(.36-.03*i),.16+.03*i,.12-.13*i),.05,.01) for i in range(3)]),0*P[...,0]-1),(-.45,-.08,-.25),(.45,.3,.22),cr,HD,res=.012)
    horns(HD,horn or bone,[(.11,.08,.20),(.17,.25,.30),(.19,.42,.30),(.17,.54,.40)] if not fly else [(.11,.08,.20),(.15,.20,.28),(.16,.32,.30)],.062,.010)
    if crownit: crown(HD,.22,.15,y=.0,tall=.12)
    for s in(-1,1):
        for n,y in(('F',-.20),('B',.22)):
            j=J[('L' if s<0 else 'R')+n]=joint(f'dl{s}{n}',H,(s*.20*f,y,-.02)); u=(h-.10)*.52 if not fly else .13; k=J[('L' if s<0 else 'R')+n+'2']=joint(f'dk{s}{n}',j,(s*.03,-.03 if n=='B' else .03,-u)); tr=.13*f if n=='B' else .11*f; tr=tr if not fly else .075
            sculpt(f'dth{s}{n}',lambda P: smin(ell(P,(0,0,-.02),(tr,tr*1.25,tr*1.3)),cap(P,(0,0,0),(s*.03,0,-u),tr*.85,tr*.65),.05),(-.25,-.25,-.4),(.25,.25,.25),sk,j,res=.013)
            def lo(P): d=cap(P,(0,0,0),(0,-.02,-u+.02),tr*.66,tr*.55); d=smin(d,ell(P,(0,-.05,-u-.03),(tr*.85,tr*1.15,.055)),.04); return smax(d,-u-.075-P[...,2],.015)
            sculpt(f'dsh{s}{n}',lo,(-.25,-.3,-.45),(.25,.25,.2),sk,k,res=.013); sculpt(f'dcl{s}{n}',lambda P: U(*[cap(P,(x*tr/.11,-.05-tr,-u-.035),(x*1.15*tr/.11,-.13-tr,-u-.065),.028,.006) for x in(-.06,0,.06)]),(-.2,-.4,-u-.12),(.2,-.05,-u+.05),bone,k,res=.009)
    tail(J,sk,H,(0,.38,.02),tn,.15*f,.03,.15,cr); 
    sculpt('tltip',lambda P: np.maximum(smin(cap(P,(0,.10,0),(0,.34,.02),.11,.01),cap(P,(0,.12,.0),(0,.05,.0),.05,.02),.03),np.abs(P[...,0])-.03),(-.05,-.1,-.16),(.05,.4,.16),cr,J['tail'][-1],res=.012)
    if wings:
        wm=mat('wmem',wings,.6,0,.3,.25,sss=.1,edge=0,dark='#5a0f3a'); sp=1.15 if not fly else .92
        for n,s in(('L',-1),('R',1)): wing(J,H,n,s,wm,sk,sp,(s*.15*f,-.12,.26*f))
    J['sword']=joint('swd',HD); blast(J,HD,(0,-.46,.0),glow('fire','#ff7a1a',1.15),(0,-1,-.18),9,.095,glow('fire2','#ffc83a',1.1)); return J
def wyrmling(): return drake('#ff8a3a','#8a1f3a','#ffe6a0',scale=.92,wings='#ffc04a',neck=.10,crest='#ff4a5a',fat=.82,headr=1.25,fly=True,tn=5)
def firedrake(): return drake('#5a4a78','#1a0f36','#ff9a4a',scale=1.,neck=.10,crest='#ff7a2a',fat=1.12,headr=1.15,legs=.88)
def elder(): return drake('#d8323a','#4f0a36','#ffcf7a',scale=1.0,wings='#ff7a3a',neck=.21,crest='#ffc02e',fat=1.15,headr=1.12,crownit=True,horn=mat('dhorn','#4a3a52',.4,0,.4,.5,edge=.7,dark='#160c22'),legs=1.1,tn=7)
def pose_drake(J,n,a,t):
    tau=2*math.pi; p=t*tau; s=math.sin(p); r=lambda k,*v: setattr(J[k],'rotation_euler',rad(*v)); E=lambda *ks: keys(t,list(ks)); fly=n=='wyrmling'; h=J['h']; big=n=='elder_dragon'; J['root'].location=(0,0,0)
    def nk(b,w,ph,hd):
        for i,j in enumerate(J['neck']): j.rotation_euler=rad(b[i]+w*math.sin(ph-i*.6),0,w*.8*math.sin(ph-1-i*.5))
        r('head',hd,0,0)
    def tl(w,ph,up):
        for i,j in enumerate(J['tail']): j.rotation_euler=rad(up[min(i,len(up)-1)],0,w*math.sin(ph-i*.7))
    def wg(u,v,back=0):
        for k,sd in(('L',-1),('R',1)):
            if 'wng'+k in J: J['wng'+k].rotation_euler=rad(back,-sd*u,-sd*back*.5); J['wn2'+k].rotation_euler=rad(0,-sd*v,0)
    base=(28,6,-6) if not big else (26,4,-14); hd0=-sum(base)+6
    for k in('LF','RF','LB','RB'): r(k,0,0,0); r(k+'2',0,0,0)
    r('jaw',4,0,0); up=(-14,-6,4,8,8,6) if not fly else (-10,4,8,8,6)
    if fly:
        fl=math.sin((2 if a!='attack' else 2)*p); J['hips'].location=(0,.06,h-.07*fl); wg(8+38*fl,-12+22*math.sin(2*p-.9)); [r(k,38,0,0) for k in('LF','RF','LB','RB')]; [r(k+'2',-50+8*fl,0,0) for k in('LF','RF','LB','RB')]
    else: wg(14+5*s,-6+6*math.sin(p-.8))
    if a=='idle':
        if not fly: J['hips'].location=(0,.06,h-.012*s)
        J['hips'].rotation_euler=rad(-6 if fly else 0,0,0); nk(base,3,p,hd0+3*math.sin(p-1)); tl(12,p,up)
    elif a=='run':
        if fly: J['hips'].rotation_euler=rad(12,0,0); nk((40,14,0),3,2*p,-44); tl(10,2*p,(-4,2,2))
        else:
            b=abs(math.sin(p)); J['hips'].location=(0,.06,h+.045*b); J['hips'].rotation_euler=rad(3*math.cos(2*p),3*s,4*s); nk((36,8,-6),4,2*p,-34); tl(16,p,up); wg(22+10*math.sin(2*p),-18)
            for k,o in(('LF',0),('RB',.3),('RF',math.pi),('LB',math.pi+.3)): r(k,34*math.sin(p+o),0,0); r(k+'2',-34*max(0,math.cos(p+o)),0,0)
    else:
        w=E((0,0),(.30,1),(.42,-1),(.70,-.9),(1,0)); J['hips'].rotation_euler=rad(-9*w if not fly else -14*w,0,0); J['root'].location=J['root'].rotation_euler.to_matrix()@Vector((0,.10*w,0))
        if not fly: J['hips'].location=(0,.06,h+.03*max(0,w))
        nk(tuple(b-(22,14,8)[i]*w for i,b in enumerate(base)),0,0,hd0+(30*w if w>0 else 26*w)); r('jaw',E((0,4),(.30,8),(.40,40),(.70,38),(.85,4)),0,0); tl(8,p,tuple(x-6*w for x in up))
        if not fly: wg(14+34*max(0,w)-10*min(0,w),-6-16*w)
    jet(J,a,t,(1.75 if big else 1.15 if n=='fire_drake' else .55),(.40,.80),big)
def jet(J,a,t,L,win,big=False):
    n=len(J['jet']); t0,t1=win
    for i,j in enumerate(J['jet']):
        u=((t-t0)*3.2+i/n)%1. ; on=a=='attack' and t0<t<t1 and (t-t0)*3.2>u*.95-.05
        if not on: j.scale=(.001,)*3; continue
        fade=min(1,(t1-t)/.12); k=(.45+1.5*u)*(1-.55*max(0,u-.6)/.4)*(1.25 if big else 1)*fade; j.scale=(k,)*3; j.location=J['jetd']*(L*u)+Vector((.07*math.sin(i*2.4)*u,0,.10*u*u+.05*math.sin(i*1.7)*u)); j.rotation_euler=(i*1.3,i*.7,0)
FWD=Vector((.62,-.76,.20))
DR=('wyrmling','fire_drake','elder_dragon'); CAST=('minotaur_shaman','lizard_seer','flamecaller')
EXTRA=dict(zombie=shambler,zombie_ghoul=ghoul,zombie_spitter=spitter,zombie_brute=brute,zombie_lord=zlord,minotaur_warrior=mwarrior,minotaur_charger=mcharger,minotaur_hurler=mhurler,minotaur_shaman=mshaman,minotaur_king=mking,lizard_guard=scaleguard,lizard_dart=dartfang,lizard_seer=seer,croc_brute=crocb,croc_king=crocking,kobold=kobold,wyrmling=wyrmling,fire_drake=firedrake,flamecaller=flamecaller,elder_dragon=elder)
VIEW={n:(80,1.) for n in CAST}; VIEW.update(zombie=(104,.68),zombie_ghoul=(100,.68),zombie_spitter=(100,.68),zombie_brute=(82,.76),zombie_lord=(80,.82),minotaur_warrior=(92,.74),minotaur_charger=(92,.72),minotaur_hurler=(86,.80),minotaur_king=(76,.86),lizard_guard=(88,.72),lizard_dart=(88,.72),croc_brute=(78,.78),croc_king=(74,.88),kobold=(90,.72),wyrmling=(84,.85),fire_drake=(84,.62),elder_dragon=(66,.95))
TRAIL=dict(zombie_brute=[('sword',(.35,.95),(.35,.56))],zombie_lord=[('sword',(.35,1.15),(.35,.56))],minotaur_warrior=[('sword',(.42,1.),(.35,.56))],minotaur_king=[('sword',(.5,1.18),(.35,.56))],croc_brute=[('sword',(.5,1.),(.35,.56))],croc_king=[('sword',(.45,1.08),(.35,.56))])
AIM={'zombie_brute':((-.55,-.35,.70),(-.5,.05,.85)),'zombie_lord':((-.55,-.30,.85),(-.45,.25,.85))}
def pose(J,n,a,t):
    if n in DR: return pose_drake(J,n,a,t)
    import horde2; n=horde2.LIKE.get(n,n)
    goblin.pose(J,a,t); p=t*2*math.pi; r=lambda k,*v: setattr(J[k],'rotation_euler',rad(*v)); E=lambda *ks: keys(t,list(ks))
    w=1. if a!='attack' else max(ease(max(0,1-t/.22)),ease(max(0,(t-.74)/.26))); f=(2 if a=='run' else 1)*p
    if n in('zombie','zombie_spitter') and a!='attack':
        k=1 if a=='idle' else 1.6; r('armL',-74+5*k*math.sin(p),6,0); r('elbL',-12+5*math.sin(p-1),0,0); r('armR',-62+5*k*math.sin(p+1.2),-6,0); r('elbR',-18+5*math.sin(p),0,0); J['head'].rotation_euler.y+=math.radians(9+4*math.sin(p))
    elif n=='zombie':
        q=E((0,-70),(.34,-150),(.48,-38),(.64,-34),(1,-70)); r('armL',q,8,0); r('armR',q+6,-8,0); r('elbL',-14,0,0); r('elbR',-14,0,0)
    elif n=='zombie_ghoul':
        if a=='attack': q=E((0,-20),(.30,-150),(.42,-20),(.55,-10),(1,-20)); q2=E((0,-20),(.45,-20),(.58,-140),(.70,-16),(1,-20)); r('armR',q,-14,0); r('armL',q2,14,0); r('elbR',-22,0,0); r('elbL',-22,0,0)
        else: J['torso'].rotation_euler.x+=math.radians(12); J['head'].rotation_euler.x-=math.radians(12); a=='idle' and (r('armR',-22-4*math.sin(p),-22,0),r('elbR',-34,0,0),r('armL',-22+4*math.sin(p),22,0),r('elbL',-34,0,0))
    elif n=='zombie_spitter':
        lean=E((0,8),(.32,-22),(.44,30),(.66,26),(1,8)); r('torso',lean,0,0); r('head',-lean*.55+E((0,0),(.32,-14),(.44,4),(1,0)),0,0); r('armR',E((0,-62),(.32,10),(.44,30),(.7,26),(1,-62)),-24,0); r('armL',E((0,-74),(.32,10),(.44,30),(.7,26),(1,-74)),24,0); r('elbL',-20,0,0); r('elbR',-20,0,0)
    elif n=='minotaur_charger':
        if a=='attack': r('torso',E((0,14),(.34,-6),(.48,58),(.62,52),(1,14)),0,0); r('head',E((0,-14),(.34,16),(.46,10),(.58,-46),(1,-14)),0,0); r('armR',E((0,-20),(.34,-10),(.48,60),(.62,54),(1,-20)),-18,0); r('armL',E((0,-6),(.34,-10),(.48,60),(.62,54),(1,-6)),18,0); r('elbR',-40,0,0)
        elif a=='run': J['torso'].rotation_euler.x+=math.radians(24); J['head'].rotation_euler.x-=math.radians(4); r('armR',34*math.sin(p)-6,-22,0); r('elbR',-60,0,0)
        else: r('armR',-6-4*math.sin(p),-24,0); r('elbR',-46,0,0)
    elif n=='lizard_dart' and a=='attack':
        bpy.context.view_layer.update(); r('torso',E((0,14),(.30,-6),(.44,10),(1,14)),0,0); r('armR',E((0,-20),(.24,-104),(.70,-104),(1,-20)),-4,0); r('elbR',E((0,-62),(.24,-34),(.70,-34),(1,-62)),0,-10); r('armL',E((0,-6),(.24,-84),(.70,-84),(1,-6)),8,0); r('elbL',-26,0,20); r('head',E((0,-14),(.3,0),(.42,-6),(1,-14)),0,0); v=ease(min(1,t/.22)) if t<.5 else ease(max(0,min(1,(1-t)/.26))); aimto(J,'sword',FWD,v)
    if n in AIM or n in('lizard_guard','kobold','minotaur_hurler','minotaur_warrior','minotaur_king','croc_brute','croc_king') or (n=='lizard_dart'):
        ga=AIM.get(n,((-.35,-.42,.86),(-.40,-.25,.88)) if n in('lizard_guard','kobold','minotaur_hurler','lizard_dart') else foes.GAIM)[a=='run']
        if w>0 and not(n=='lizard_dart' and a=='attack'): aimto(J,'sword',Vector(ga)+Vector((.05*math.sin(f),0,.07*math.sin(f+1))),w)
        if n in('lizard_guard','kobold') and a=='attack': # a straight thrust instead of an overhead swing
            r('armR',E((0,-20),(.32,34),(.46,-84),(.60,-80),(1,-20)),E((0,-30),(.32,-20),(.46,0),(1,-30)),0); r('elbR',E((0,-62),(.32,-104),(.46,-6),(.60,-10),(1,-62)),0,0); r('torso',E((0,14),(.32,6),(.46,26),(.6,24),(1,14)),0,E((0,0),(.32,24),(.46,-18),(.6,-16),(1,0))); bpy.context.view_layer.update(); aimto(J,'sword',FWD,1-w)
    if 'shd' in J: aimto(J,'shd',Vector((.50,-.86,.12+.05*math.sin(p))))
    if 'tail' in J:
        up=(-24,-6,6,10,10,8) if 'minotaur' not in n else (-46,-10,8,8)
        for i,j in enumerate(J['tail']): j.rotation_euler=rad(up[min(i,len(up)-1)]+(10*math.sin(2*p-i) if a=='run' else 0),0,(14 if a!='run' else 18)*math.sin(p-i*.7))
    if 'cape' in J: J['cape'].rotation_euler=rad(-(38+8*math.sin(2*p)) if a=='run' else -8-3*math.sin(p) if a=='idle' else -E((0,8),(.34,20),(.5,60),(.75,20),(1,8)),0,0)
    if 'jet' in J: jet(J,a,t,1.0 if n=='zombie_spitter' else 1.3,(.42,.76))
