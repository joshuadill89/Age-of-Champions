"""Goblin ranks and the giant rat (same interface as cast.py; cast.build/pose pick these up)."""
from kit import *
import goblin,cast,env
from cast import rm,glow,gold,aimto,staff
GAIM=((-.60,-.30,.72),(-.52,.05,.85))
def base(skin,dark,leath=None,ldark=None,loin=None,hairc=None):
    mat('gskin',skin,.5,0,.5,.35,sss=.08,edge=.45,dark=dark)
    if leath: mat('gleath',leath,.65,0,.5,.3,dark=ldark)
    if loin: mat('gdl',loin,.7,0,.5,.3,dark='#25152a')
    if hairc: mat('gpur',hairc,.7,0,.5,.2,dark='#4a1230')
    J=goblin.build(); J['mir']=bpy.data.objects['mir']; return J
def iron(): return mat('giron','#8f97b3',.35,.5,.45,.5,edge=.7,dark='#30345c')
def axe_warrior():
    J=base('#5fae35','#174f42','#8a3436','#3a1026','#4a3038'); HD,T,S=J['head'],J['torso'],J['sword']; rm('club','cb','cs','tkb',*[f'tkm{i}' for i in range(4)]); J['pl']=[]; I=iron(); bone=mat('gbone','#fff3d2'); g=gold()
    sculpt('helm',lambda P: smax(smin(smax(np.abs(ell(P,(0,.01,.30),(.445,.405,.36)))-.03,.375-P[...,2],.02),smax(np.abs(np.sqrt(P[...,0]**2+((P[...,1]-.01)*1.1)**2)-.435)-.045,np.abs(P[...,2]-.40)-.05,.02),.02),-.0-P[...,2],.01),(-.55,-.5,.3),(.55,.5,.72),I,HD,res=.014)
    sculpt('helmr',lambda P: smax(np.abs(ell(P,(0,.01,.30),(.46,.42,.375)))-.03,np.maximum(np.abs(P[...,0])-.045,.40-P[...,2]),.015),(-.1,-.5,.35),(.1,.5,.75),g,HD,res=.012)
    for s in(-1,1): 
        sculpt(f'hh{s}',lambda P: smin(smin(cap(P*V(s,1,1),(.34,.05,.52),(.52,.05,.60),.095,.08),cap(P*V(s,1,1),(.52,.05,.60),(.60,.0,.80),.08,.045),.04),cap(P*V(s,1,1),(.60,.0,.80),(.52,-.05,.94),.045,.008),.03),(-.75,-.2,.4),(.75,.25,1.),bone,HD,res=.013)
        for k in range(2): sculpt(f'rv{s}{k}',lambda P: sphere(P,(s*(.16+.15*k),-.435+.12*k,.40),.03),(-.4,-.5,.33),(.4,-.2,.47),g,HD,res=.01)
    sculpt('plate',lambda P: smax(np.abs(smin(ell(P,(0,-.02,.16),(.30,.28,.275)),ell(P,(0,.03,.34),(.28,.23,.195)),.1))-.028,smax(ell(P,(0,-.25,.28),(.20,.2,.17)),P[...,1]+.08,.01),.02),(-.4,-.4,-.05),(.4,.1,.55),I,T,res=.013)
    sculpt('padL',lambda P: smax(ell(P,(-.02,0,.03),(.185,.18,.15)),-.05-P[...,2],.02),(-.3,-.25,-.1),(.25,.25,.25),I,J['armL']); sculpt('spkL',lambda P: cap(P,(-.04,0,.12),(-.10,0,.30),.05,.008),(-.25,-.15,0),(.15,.15,.35),bone,J['armL'],res=.011)
    sculpt('hf',lambda P: cap(P,(0,.24,0),(0,-.80,0),.042,.04),(-.1,-.9,-.1),(.1,.32,.1),mat('gwood','#b9793a'),S,res=.011)
    def bl(P):
        y=-P[...,1]-.62; z=np.abs(P[...,2]); w=np.interp(z,[.0,.08,.34],[.07,.085,.24]).astype('f4'); th=np.interp(z,[0,.1,.35],[.065,.055,.005]).astype('f4'); return np.maximum(np.maximum(np.abs(y)-w,np.abs(P[...,0])-th),z-.34+1.3*y*y)*.6
    sculpt('ax2',bl,(-.1,-.95,-.4),(.1,-.3,.4),mat('steel','#b9c6da',.28,.55,.45,.6,edge=.6,dark='#3b4470'),S,res=.01,smooth=3); sculpt('axc',lambda P: U(cyl(P,(0,-.62,0),.085,.05,.02,1),cap(P,(0,-.78,0),(0,-.95,0),.04,.006)),(-.12,-1,-.12),(.12,-.5,.12),I,S,res=.011)
    return J
def shaman():
    J=base('#4fbf8a','#174a62','#6a3f8f','#24103f','#7a3f2c','#ff7a2e'); HD,T,S=J['head'],J['torso'],J['sword']; rm('club','cb','cs','gwrap','pad','spk'); bone=mat('gbone','#fff3d2'); g=glow('hex','#ff5ad0',2.6); feats=[mat('fe1','#ff5a45',.7,0,.4,.2,dark='#8a1c3a'),mat('fe2','#ffc93a',.7,0,.4,.2,dark='#a3501f'),mat('fe3','#3fb8ff',.7,0,.4,.2,dark='#1d3a9c')]
    for i in range(7):
        a=(i-3)*.36; sculpt(f'fth{i}',lambda P: np.maximum(smin(cap(P,(math.sin(a)*.32,.10,.30+math.cos(a)*.24),(math.sin(a)*.62,.20,.30+math.cos(a)*.58),.05,.085),cap(P,(math.sin(a)*.62,.20,.30+math.cos(a)*.58),(math.sin(a)*.78,.24,.30+math.cos(a)*.78),.085,.01),.03),np.abs(P[...,1]-.10-.3*(np.sqrt(P[...,0]**2+(P[...,2]-.3)**2)-.35))-.03),(-.9,-.1,.25),(.9,.45,1.2),feats[i%3],HD,res=.014)
    sculpt('hband',lambda P: smax(np.abs(ell(P,(0,0,.27),(.415,.37,.325)))-.035,np.abs(P[...,2]-.46-.1*P[...,1])-.045,.02),(-.5,-.45,.35),(.5,.45,.6),mat('gleath','#6a3f8f'),HD,res=.013)
    sculpt('beads',lambda P: U(*[sphere(P,(math.sin(a)*.30,-.02-math.cos(a)*.31,.36-.16*math.cos(a)),.045) for a in [(i-3)*.42 for i in range(7)]]),(-.4,-.42,.1),(.4,.2,.45),bone,T,res=.012); sculpt('amul',lambda P: ell(P,(0,-.36,.14),(.06,.035,.07)),(-.1,-.42,.04),(.1,-.28,.24),g,T,res=.01)
    for s in(-1,1): sculpt(f'paint{s}',lambda P: smax(np.abs(smin(ell(P,(0,0,.27),(.37,.32,.29)),ell(P,(0,-.10,.12),(.29,.26,.17)),.10)-.0)-.014,ell(P,(s*.235,-.24,.165),(.028,.12,.06)),.005) ,(-.35,-.4,.05),(.35,-.05,.3),mat('white','#ffffff'),HD,res=.008)
    # hide skirt
    m=mat('gskirt','#7a3f2c',.8,0,.5,.15,dark='#2c1022',noise=.3,nscale=6); q=J['skirt']=joint('skirt',J['hips'],(0,0,.06))
    def f(P): a=np.arctan2(P[...,1],P[...,0]); z=np.clip(-P[...,2]/.3,0,1); qd=np.sqrt(P[...,0]**2+P[...,1]**2)-(.25+.10*z+.014*z*np.cos(a*8)); return smax(np.abs(qd)-.022,np.maximum(P[...,2]-.05,-.29+.06*np.abs(np.sin(a*5))-P[...,2]),.015)*.8
    sculpt('hsk',f,(-.5,-.5,-.34),(.5,.5,.1),m,q,res=.015)
    staff(J,'#7a5236'); env.P_.update(bone=bone,dark=mat('dk','#2b2138',.8,0,0,.1,edge=0),fire=g,th2=mat('gwood','#b9793a')); o=J['orb']=joint('orb',S,(0,-1.0,0)); o.rotation_euler=rad(90,0,0); env.skull(o,(0,0,-.08),.42)
    sculpt('fl',lambda P: smin(ell(P,(0,.02,.18),(.10,.09,.09)),U(cap(P,(0,.02,.2),(.02,.04,.42),.08,.008),cap(P,(-.06,.02,.16),(-.11,.03,.32),.05,.006)),.05),(-.25,-.2,.05),(.25,.25,.5),g,o,res=.013); J['spark']='#ff6ad8'; return J
def boss():
    J=base('#6cbf35','#1a5a45','#b8322f','#4a0f2a','#5a2f3a'); HD,T,S=J['head'],J['torso'],J['sword']; rm('tkb',*[f'tkm{i}' for i in range(4)]); J['pl']=[]; g=gold(); I=iron(); bone=mat('gbone','#fff3d2'); fur=mat('fur','#6b4a3f',.9,0,.6,.1,edge=.5,dark='#251228'); red=mat('bcape','#c4262f',.7,0,.5,.2,dark='#4a0a2a')
    for o in('belly','vest','belt','bck'): bpy.data.objects[o].scale=(1.28,1.22,1.12)
    for n in('L','R'): J['arm'+n].scale=(1.22,1.22,1.12); J['arm'+n].location.x*=1.22; J['leg'+n].scale=(1.25,1.2,1.0)
    HD.location.z+=.05; HD.location.y-=.03; HD.scale=(1.05,1.05,1.05)
    def cr(P):
        a=np.arctan2(P[...,0],-(P[...,1]-.04)); q=np.sqrt(P[...,0]**2+((P[...,1]-.04)*1.05)**2); tip=.60+.20*np.abs(np.cos(a*3.5))**1.5; return smax(np.abs(q-.275-.25*(P[...,2]-.5))-.028,np.maximum(.45-P[...,2],P[...,2]-tip),.015)*.7
    sculpt('crown',cr,(-.5,-.45,.4),(.5,.5,.86),g,HD,res=.012); sculpt('crr',lambda P: np.sqrt((np.sqrt(P[...,0]**2+((P[...,1]-.04)*1.05)**2)-.28)**2+(P[...,2]-.485)**2)-.042,(-.42,-.4,.4),(.42,.45,.56),g,HD,res=.012)
    for i in range(7):
        a=(i-3)*math.pi*2/7; sculpt(f'jw{i}',lambda P: ell(P,(0,0,0),(.045,.045,.05)),(-.07,)*3,(.07,)*3,[glow('jr','#ff3a5a',.7),glow('jb','#3ad0ff',.7)][i%2],HD,res=.01,loc=(math.sin(a)*.315,.04-math.cos(a)*.30,.56)); sculpt(f'jt{i}',lambda P: sphere(P,(0,0,0),.04),(-.06,)*3,(.06,)*3,g,HD,res=.01,loc=(math.sin(a)*.345,.04-math.cos(a)*.33,.80))
    env.P_.update(fur=fur); rd=__import__('random').Random(3); env.blob('collar',[(math.cos(a)*.36,.04+math.sin(a)*.28,.44+.04*math.sin(a),.115+rd.uniform(-.015,.02)) for a in [i*2*math.pi/15 for i in range(15)] if not(-2.1<a-2*math.pi*(a>math.pi)<-1.0)],fur,T,k=.03,res=.018)
    for n,s in(('L',-1),('R',1)):
        sculpt('bpad'+n,lambda P: smax(ell(P,(s*.03,0,.05),(.215,.205,.17)),-.05-P[...,2],.02),(-.3,-.3,-.1),(.3,.3,.28),I,J['arm'+n]); sculpt('bpr'+n,lambda P: smax(np.abs(ell(P,(s*.03,0,.05),(.215,.205,.17)))-.028,np.abs(P[...,2]+.02)-.03,.015),(-.3,-.3,-.1),(.3,.3,.08),g,J['arm'+n],res=.013); sculpt('bsp'+n,lambda P: U(*[cap(P,(s*.03+x,y,.17),(s*.05+x*2.2,y*2,.36),.045,.007) for x,y in((0,0),(.09,-.07),(-.07,.08))]),(-.35,-.3,.1),(.35,.3,.42),bone,J['arm'+n],res=.012)
    k,m_=9,9; verts=[]; cj=J['cape']=joint('capej',T,(0,.20,.44))
    for i in range(m_):
        v=i/(m_-1)
        for j in range(k): u=j/(k-1)*2-1; verts.append((u*(.34+.16*v),.10+.10*v+.035*math.cos(u*9)*v-.10*u*u,-.74*v+(.05*abs(math.sin(j*2.1)) if i==m_-1 else 0)))
    poly('cp',verts,[(i*k+j,i*k+j+1,(i+1)*k+j+1,(i+1)*k+j) for i in range(m_-1) for j in range(k-1)],red,cj,sub=2,solid=.03)
    sculpt('bskull',lambda P: smax(ell(P,(0,-.36,.03),(.085,.05,.085)),-mirror_x(lambda Q: ell(Q,(.032,-.40,.04),(.02,.04,.024)))(P),.008),(-.13,-.45,-.1),(.13,-.28,.15),g,T,res=.009); S.scale=(1.3,1.18,1.3)
    return J
def rat():
    fur=mat('ratf','#4a4458',.85,0,.6,.15,edge=.55,dark='#1a1226',noise=.4,nscale=7); pk=mat('ratp','#d98a94',.5,0,.4,.3,dark='#6a2a4a'); red=glow('rate','#ff2a2a',2.4); bone=mat('gbone','#fff3d2',.4,0,.4,.4,dark='#b08a60'); blk=mat('gblk','#1b1428',.3,0,0,.6,edge=0); sore=mat('sore','#a8475a',.5,0,.3,.4,edge=0,dark='#5a1a34')
    J={}; R=J['root']=joint('root'); R.rotation_euler=rad(0,0,55); MR=J['mir']=joint('mir',R); MR.scale=(-1,1,1); H=J['hips']=joint('hips',MR,(0,.0,.26)); HD=J['head']=joint('head',H,(0,-.34,.07))
    sculpt('rb',lambda P: smin(smin(ell(P,(0,.18,.03),(.27,.31,.25)),ell(P,(0,-.14,.04),(.21,.26,.20)),.12),U(*[cap(P,(.02*(-1)**i,.34-.12*i,.22+.02*math.sin(i)),(.03*(-1)**i,.42-.12*i,.35+.03*(i%2)),.05,.006) for i in range(6)]),.045),(-.4,-.5,-.3),(.4,.6,.5),fur,H,res=.014)
    for i,(x,y,z,r_) in enumerate(((.225,.10,.08,.05),(.17,.33,.12,.04),(-.22,.16,.06,.05))): sculpt(f'so{i}',lambda P: ell(P,(x,y,z),(r_*.7,r_,r_)),(x-.1,y-.1,z-.1),(x+.1,y+.1,z+.1),sore,H,res=.011)
    def hd(P): d=smin(ell(P,(0,-.02,.03),(.165,.18,.155)),cap(P,(0,-.12,.0),(0,-.33,-.045),.105,.05),.08); return smax(d,-np.maximum(np.abs(P[...,2]+.085+.12*(P[...,1]+.2))-.014,P[...,1]+.15),.01)
    sculpt('rh',hd,(-.25,-.45,-.2),(.25,.25,.25),fur,HD,res=.011); sculpt('rn',lambda P: ell(P,(0,-.385,-.03),(.045,.035,.036)),(-.08,-.45,-.1),(.08,-.3,.04),pk,HD,res=.008); sculpt('rt',lambda P: U(*[np.maximum(cap(P,(x,-.335,-.075),(x,-.345,-.155),.02,.012),0*P[...,0]-1) for x in(-.018,.018)]),(-.06,-.4,-.2),(.06,-.28,-.04),bone,HD,res=.007)
    for s in(-1,1):
        e=J['ear'+('L' if s<0 else 'R')]=joint(f'ear{s}',HD,(s*.12,.02,.13)); sculpt(f'rea{s}',lambda P: smax(ell(P,(s*.05,.0,.08),(.105,.04,.115)),-ell(P,(s*.05,-.05,.08),(.075,.045,.085)),.01),(-.2,-.1,-.08),(.2,.1,.24),fur,e,res=.01); sculpt(f'rei{s}',lambda P: ell(P,(s*.05,-.004,.08),(.082,.03,.09)),(-.2,-.1,-.08),(.2,.1,.24),pk,e,res=.01)
        sculpt(f'rey{s}',lambda P: ell(P,(s*.105,-.13,.065),(.034,.036,.034)),(-.2,-.25,0),(.2,-.05,.15),red,HD,res=.007); sculpt(f'reb{s}',lambda P: cap(P,(s*.05,-.18,.10),(s*.15,-.09,.125),.02,.02),(-.2,-.25,0),(.2,-.03,.2),fur,HD,res=.009)
        for k in range(3): sculpt(f'wh{s}{k}',lambda P: cap(P,(s*.03,-.34,-.04),(s*.17,-.36+.05*k,-.06+.04*k),.006,.004),(-.2,-.42,-.12),(.2,-.2,.08),bone,HD,res=.006)
        for n,y in(('F',-.20),('B',.24)):
            j=J[('L' if s<0 else 'R')+n]=joint(f'rl{s}{n}',H,(s*(.13 if n=='F' else .18),y,-.04)); sculpt(f'rlg{s}{n}',lambda P: cap(P,(0,.0,.0),(s*.02,-.02,-.15),.09 if n=='B' else .065,.045),(-.2,-.2,-.25),(.2,.2,.15),fur,j,res=.012); sculpt(f'rft{s}{n}',lambda P: smin(ell(P,(s*.02,-.05,-.195),(.045,.08,.025)),U(*[cap(P,(s*.02+x,-.10,-.195),(s*.02+x*1.6,-.155,-.205),.018,.007) for x in(-.025,0,.025)]),.01),(-.12,-.2,-.25),(.12,.08,-.1),pk,j,res=.009)
    J['tail']=[]; p=H; loc=(0,.45,.02)
    for i in range(7): j=joint(f'tl{i}',p,loc); J['tail'].append(j); a=.052-.0062*i; sculpt(f'tlm{i}',lambda P: cap(P,(0,0,0),(0,.125,0),a,a-.006),(-.1,-.1,-.1),(.1,.22,.1),pk,j,res=.009); p=j; loc=(0,.115,0)
    J['sword']=joint('swd',HD); J['pl']=[]; return J
def pose_rat(J,a,t):
    tau=2*math.pi; p=t*tau; s=math.sin(p); r=lambda k,*v: setattr(J[k],'rotation_euler',rad(*v)); E=lambda *ks: keys(t,list(ks)); J['root'].location=(0,0,0); J['mir'].rotation_euler=(0,0,0)
    def tail(w,ph,up):
        for i,j in enumerate(J['tail']): j.rotation_euler=rad(up*(1 if i<3 else -.75),0,w*math.sin(ph-i*.8))
    for k in('LF','RF','LB','RB'): r(k,0,0,0)
    r('earL',0,0,0); r('earR',0,0,0)
    if a=='idle': J['hips'].location=(0,0,.26-.008*s); r('hips',0,0,0); r('head',4*math.sin(2*p)-2,3*s,10*math.sin(p-.7)); tail(16,p,3); r('earL',0,6*math.sin(2*p),0); r('earR',0,-6*math.sin(2*p),0)
    elif a=='run':
        b=math.sin(p); J['hips'].location=(0,0,.27+.06*max(0,b)); r('hips',9*math.cos(p),0,0); r('head',-10*math.cos(p-.3),0,0); tail(8,2*p,8+8*math.cos(p-.6)); r('earL',-18,0,0); r('earR',-18,0,0)
        for k,o in(('LF',0),('RF',.5),('LB',2.7),('RB',3.2)): r(k,48*math.sin(p+o),0,0)
    elif a=='attack':
        d=E((0,0),(.32,.12),(.48,-.26),(.62,-.22),(1,0)); J['root'].location=J['root'].rotation_euler.to_matrix()@Vector((0,d,0)); J['hips'].location=(0,0,E((0,.26),(.32,.22),(.45,.36),(.6,.27),(1,.26))); r('hips',E((0,0),(.32,14),(.46,-20),(.62,6),(1,0)),0,0); r('head',E((0,0),(.32,14),(.46,-26),(.56,20),(1,0)),0,0); tail(10,p*2,E((0,3),(.4,16),(1,3)))
        for k in('LF','RF'): r(k,E((0,0),(.32,16),(.46,-70),(.62,-20),(1,0)),0,0)
        for k in('LB','RB'): r(k,E((0,0),(.32,-20),(.46,44),(.62,16),(1,0)),0,0)
    else:
        f=E((0,0),(.25,-14),(.62,100),(.78,94),(1,97)); J['mir'].rotation_euler=rad(0,f,0); J['hips'].location=(0,0,E((0,.26),(.25,.36),(.62,.22),(1,.21))); r('hips',0,0,0); r('head',E((0,0),(.3,-24),(1,16)),0,0); tail(E((0,14),(1,3)),t*6,4)
        for i,k in enumerate(('LF','RF','LB','RB')): r(k,E((0,0),(.4,(-40,30,40,-30)[i]),(1,(-34,-20,30,18)[i])),0,0)
EXTRA=dict(goblin_axe_warrior=axe_warrior,goblin_shaman=shaman,goblin_boss=boss,giant_rat=rat)
def pose(J,n,a,t):
    if n=='giant_rat': return pose_rat(J,a,t)
    goblin.pose(J,a,t); w=1. if a!='attack' else max(ease(max(0,1-t/.22)),ease(max(0,(t-.74)/.26)))
    if w>0: f=(4 if a=='run' else 2)*math.pi*t; aimto(J,'sword',Vector(GAIM[a=='run'])+Vector((.05*math.sin(f),0,.07*math.sin(f+1))),w)
    if n=='goblin_boss':
        J['hips'].location.z+=.02; f=t*2*math.pi; J['cape'].rotation_euler=rad(-(38+8*math.sin(2*f)) if a=='run' else -8-3*math.sin(f) if a=='idle' else -keys(t,[(0,8),(.34,20),(.5,60),(.75,20),(1,8)]),0,0)
