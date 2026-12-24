"""The other champions, built on the knight and villager bodies (recoloured, re-dressed) plus their own gear."""
from kit import *
import knight,villager,goblin,random
W=None
def rm(*pre):
    for o in list(bpy.data.objects):
        if any(o.name==p or o.name.startswith(p+'.') for p in pre): bpy.data.objects.remove(o)
def glow(n,c,e=3): return mat(n,c,.4,0,0,.3,edge=0,emit=e)
def gold(): return mat('gold','#ffc02e',.28,.55,.4,.6,edge=.6,dark='#8a3d10')
def body(skin='#f8bf92',hood='#a56a3c',tun='#2f9fd8',trim='#ffe6a8',pants='#7a5a4c',boot='#6d3b2a',hair='#e07a2a',d=None,scale=(1.1,1.1,1.16)):
    d=d or {}; mat('vskin',skin,.5,0,.35,.35,sss=.15,dark=d.get('skin','#a5503f')); mat('vck',d.get('cheek','#f2917a'),.55,0,.2,.3,dark='#a5503f'); mat('vhood',hood,.8,0,.5,.15,dark=d.get('hood')); mat('vtun',tun,.75,0,.5,.2,dark=d.get('tun')); mat('vtrim',trim,.6,0,.4,.3,dark=d.get('trim','#a86a45')); mat('vp',pants,.8,0,.5,.2); mat('vb',boot,.55,0,.5,.35); mat('vh',hair,.6,0,.5,.3,dark=d.get('hair'))
    J=villager.build(); rm('axe','haft','pouch'); bpy.data.objects['mir'].scale=(-scale[0],scale[1],scale[2]); J['mir']=bpy.data.objects['mir']; return J
def eyes_female(J):
    rm('vbw-1','vbw1','vface','ck'); hr=mat('vh','#e07a2a')
    sculpt('vface',lambda P: smin(smin(ell(P,(0,-.055,.28),(.295,.27,.28)),ell(P,(0,-.13,.12),(.15,.14,.09)),.06),ell(P,(0,-.335,.225),(.036,.035,.034)),.03),(-.4,-.5,-.1),(.4,.3,.6),mat('vskin','#f8bf92'),J['head'],res=.014)
    sculpt('ck',mirror_x(lambda P: ell(P,(.175,-.255,.195),(.055,.035,.036))),(-.3,-.4,.05),(.3,-.2,.3),mat('vck','#f2917a'),J['head'],res=.011)
    for s in(-1,1): sculpt(f'brow{s}',lambda P: smin(cap(P,(s*.06,-.325,.435),(s*.12,-.315,.465),.013),cap(P,(s*.12,-.315,.465),(s*.18,-.28,.445),.013,.006),.01),(-.3,-.45,.3),(.3,-.2,.55),hr,J['head'],res=.007)
    for s in(-1,1): sculpt(f'lash{s}',lambda P: smin(cap(P,(s*.05,-.345,.395),(s*.12,-.345,.415),.013),cap(P,(s*.12,-.345,.415),(s*.19,-.30,.40),.015,.006),.01),(-.3,-.45,.3),(.3,-.2,.5),mat('pupil','#1d1a2e',.15,0,0,.7,edge=0),J['head'],res=.007)
    sculpt('lips',lambda P: ell(P,(0,-.262,.125),(.05,.02,.018)),(-.1,-.35,.08),(.1,-.2,.18),mat('lip','#d8596a',.4,0,0,.5,edge=0),J['head'],res=.008)
def robe(J,col,dark,hem,hemd,L=.40,w=.40):
    rm('hem','vcfL','vcfR')
    m=mat('robe',col,.75,0,.5,.2,dark=dark); h=mat('robehem',hem,.45,.2,.4,.4,dark=hemd); s=J['skirt']=joint('skirt',J['hips'],(0,0,.06))
    def f(P):
        z=np.clip(-P[...,2]/L,0,1); a=np.arctan2(P[...,1],P[...,0]); r=.235+(w-.235)*z**.8+.016*z*np.cos(a*9); q=np.sqrt(P[...,0]**2+(P[...,1]*1.06)**2)
        return smax(smax(q-r,-(q-r+.05),.01),np.maximum(P[...,2]-.10,-L-P[...,2]),.02)*.8
    sculpt('robe',f,(-.6,-.6,-L-.05),(.6,.6,.2),m,s,res=.016)
    def g(P):
        a=np.arctan2(P[...,1],P[...,0]); q=np.sqrt(P[...,0]**2+(P[...,1]*1.06)**2)-(w+.016*np.cos(a*9)); return np.sqrt(q*q+(P[...,2]+L-.015)**2)-.036
    sculpt('robeh',g,(-.6,-.6,-L-.1),(.6,.6,-L+.1),h,s,res=.014)
    # wide sleeves
    for n,sd in(('L',-1),('R',1)): sculpt('slv'+n,lambda P: smax(smax(np.sqrt(P[...,0]**2+P[...,1]**2)-(.10+.42*np.clip(-P[...,2],0,1)),-(np.sqrt(P[...,0]**2+P[...,1]**2)-(.07+.42*np.clip(-P[...,2],0,1))),.01),np.maximum(P[...,2]-.03,-.165-P[...,2]),.015),(-.25,-.25,-.2),(.25,.25,.08),m,J['elb'+n],res=.013); sculpt('slh'+n,lambda P: torus(P,(0,0,-.155),.165,.02),(-.25,-.25,-.2),(.25,.25,-.1),h,J['elb'+n],res=.012)
def staff(J,wood='#9a5a2e',l=.85):
    S=J['sword']; sculpt('stf',lambda P: smax(np.sqrt((P[...,0]-.012*np.sin(P[...,1]*9))**2+P[...,2]**2)-.036-.006*np.sin(P[...,1]*23),np.maximum(P[...,1]-.62,-l-P[...,1]),.02)*.8,(-.09,-l-.05,-.09),(.09,.68,.09),mat('stfw',wood,.7,0,.5,.2,noise=.3,nscale=9),S,res=.011); return S
def chain(J,m,par,loc,n,r,step,key='pl',res=.013):
    p=par; J[key]=[]
    for i in range(n):
        j=joint(f'{key}{i}',p,loc); J[key].append(j); a=r*(1-.10*i); sculpt(f'{key}m{i}',lambda P: smin(ell(P,(0,0,0),(a,a*.5,a)),cap(P,(0,0,0),step,a*.62,a*.55),.03),(-.2,-.25,-.3),(.2,.3,.2),m,j,res=res); p=j; loc=step
# ------------------------------------------------------------------ champions
def rogue():
    J=body(hood='#3a3f6b',tun='#46305f',trim='#27c2b0',pants='#2f2b47',boot='#2a2036',hair='#2c2338',d=dict(hood='#15163a',tun='#1d1238',trim='#0f5f74',hair='#120c20'),scale=(1.02,1.02,1.2)); HD,T=J['head'],J['torso']; rm('beard','fringe','ck','vbk')
    teal=mat('vtrim','#27c2b0'); mk=mat('mask','#27c2b0',.75,0,.5,.2,dark='#0f5f74'); lea=mat('rlea','#7a4a2c',.6,0,.5,.3,dark='#301a22'); bl=mat('blade','#dfeaf8',.2,.45,.3,.7,edge=.7,dark='#5a6aa6')
    sculpt('mask',lambda P: smax(smin(smin(ell(P,(0,-.055,.28),(.315,.29,.295)),ell(P,(0,-.13,.12),(.19,.17,.12)),.06),ell(P,(0,-.36,.21),(.085,.085,.075)),.04),P[...,2]-.235-.05*np.abs(P[...,0])/.2,.015),(-.4,-.5,-.1),(.4,.3,.4),mk,HD,res=.012)
    for s in(-1,1): sculpt(f'lidr{s}',lambda P: smax(ell(P,(s*.105,-.30,.318),(.076,.056,.094)),-(P[...,2]-.345+.35*(np.abs(P[...,0])-.10)),.008),(-.3,-.45,.2),(.3,-.1,.5),mat('vskin','#f8bf92'),HD,res=.009)
    sculpt('band',lambda P: smax(np.abs(ell(P,(0,-.0,.20),(.30,.26,.30)))-.028,np.abs(P[...,0]*.75+P[...,2]-.24)-.045,.02),(-.4,-.4,-.1),(.4,.4,.6),lea,T,res=.014)
    for i,x in enumerate((-.10,.0,.10)): sculpt(f'vial{i}',lambda P: ell(P,(x,-.27-.0*i,.24-.75*x),(.032,.03,.052)),(-.2,-.4,.05),(.2,-.15,.45),glow('vial','#6bff9a',.8) if i%2 else gold(),T,res=.009)
    chain(J,mk,T,(.05,.20,.50),4,.095,(.0,.13,-.07))
    def dag(P):
        y=-P[...,1]; w=.075*np.clip((.62-y)/.30,0,1)**.7; return np.maximum(np.maximum(np.abs(P[...,0])-.028*np.clip(1-np.abs(P[...,2])/np.maximum(w,1e-3),0,1)-.003,np.abs(P[...,2]-.10*np.clip(y,0,1)**2)-w),np.maximum(.10-y,y-.62))*.7
    J['sword2']=joint('sword2',J['handL'])
    for S in(J['sword'],J['sword2']):
        sculpt('dg',dag,(-.06,-.68,-.15),(.06,-.05,.22),bl,S,res=.009,smooth=1); sculpt('dgg',lambda P: cap(P,(0,-.10,-.10),(0,-.10,.10),.035),(-.1,-.2,-.18),(.1,0,.18),gold(),S,res=.01); sculpt('dgh',lambda P: cap(P,(0,.12,0),(0,-.08,0),.036),(-.08,-.15,-.08),(.08,.2,.08),lea,S,res=.01)
    return J
def archer():
    J=body(hood='#3f9f3c',tun='#a8703a',trim='#ffe08a',pants='#5b4a35',boot='#6d3b2a',hair='#ffb63d',d=dict(hood='#124a3c',tun='#4a2430',hair='#a3501f'),scale=(1.02,1.02,1.17)); HD,T=J['head'],J['torso']; rm('beard'); eyes_female(J)
    lea=mat('rlea','#7a4a2c',.6,0,.5,.3,dark='#301a22'); fe=mat('feath','#ff5a45',.7,0,.4,.2,dark='#8a1c3a'); hair=mat('vh','#ffb63d'); w=mat('gwood','#b9793a',.7,0,.5,.2,dark='#4a2526',noise=.35,nscale=9)
    sculpt('feather',lambda P: np.maximum(smin(cap(P,(.30,.02,.46),(.40,.18,.74),.05,.075),cap(P,(.40,.18,.74),(.34,.36,.92),.075,.01),.03),np.abs(P[...,0]-.36-.0*P[...,1])-.06),(.15,-.15,.35),(.55,.5,1.05),fe,HD,res=.013)
    chain(J,hair,HD,(-.20,-.24,.06),4,.072,(-.01,-.015,-.085))   # braid over the shoulder
    q=joint('quiv',T,(.08,.24,.30)); q.rotation_euler=rad(12,-28,0); sculpt('qv',lambda P: smax(cyl(P,(0,0,0),.105,.23,.03),-cyl(P,(0,0,.2),.08,.14,.01),.01),(-.2,-.2,-.3),(.2,.2,.3),lea,q,res=.014); sculpt('qvr',lambda P: U(torus(P,(0,0,.20),.105,.024),torus(P,(0,0,-.16),.105,.022)),(-.2,-.2,-.25),(.2,.2,.3),gold(),q,res=.012)
    for i,(x,y) in enumerate(((-.045,0),(.04,.035),(.03,-.045))): sculpt(f'qa{i}',lambda P: U(cap(P,(x,y,0),(x*1.3,y*1.3,.36),.012),np.maximum(ell(P,(x*1.3,y*1.3,.36),(.045,.045,.075)),np.minimum(np.abs(P[...,0]-x*1.3),np.abs(P[...,1]-y*1.3))-.01)),(-.15,-.15,0),(.15,.15,.5),fe,q,res=.009)
    sculpt('strap',lambda P: smax(np.abs(ell(P,(0,-.0,.20),(.30,.26,.30)))-.026,np.abs(P[...,0]*.8-P[...,2]+.24)-.035,.02),(-.4,-.4,-.1),(.4,.4,.6),lea,T,res=.014)
    B=J['bow']=joint('bow',J['mir'])
    def bw(P):
        z=np.abs(P[...,2]); y=-.17+.30*(z/.62)**2-.16*np.clip((z-.46)/.16,0,1)**2; r=np.interp(z,[0,.10,.14,.5,.62],[.05,.05,.040,.034,.022]).astype('f4'); return smax(np.sqrt((P[...,1]-y)**2*.75+P[...,0]**2)-r,z-.62,.01)*.75
    sculpt('bw',bw,(-.09,-.28,-.68),(.09,.25,.68),w,B,res=.012); sculpt('bwg',lambda P: U(torus(P,(0,-.165,.12),.045,.018),torus(P,(0,-.165,-.12),.045,.018)),(-.1,-.28,-.2),(.1,-.05,.2),gold(),B,res=.01)
    J['str']=poly('string',[(0,.0,.58),(0,0,0),(0,0,-.58),(.012,0,.58),(.012,0,0),(.012,0,-.58)],[(0,1,4,3),(1,2,5,4)],mat('strg','#fff6df',.6,0,0,.2,edge=0,emit=.3),B,solid=.012,smooth=False)
    A=J['arrow']=joint('arrow',B); sculpt('ar',lambda P: cap(P,(0,0,0),(0,-.72,0),.014),(-.05,-.8,-.05),(.05,.05,.05),w,A,res=.009); sculpt('arh',lambda P: np.maximum(cap(P,(0,-.70,0),(0,-.86,0),.055,.004),np.abs(P[...,0])-.02),(-.08,-.9,-.08),(.08,-.62,.08),mat('steel','#b9c6da',.28,.55,.45,.6,edge=.6,dark='#3b4470'),A,res=.008); sculpt('arf',lambda P: np.maximum(ell(P,(0,-.07,0),(.05,.09,.05)),np.minimum(np.abs(P[...,0]),np.abs(P[...,2]))-.008),(-.08,-.18,-.08),(.08,.05,.08),fe,A,res=.008)
    return J
def mage():
    J=body(hood='#3a55d8',tun='#3a55d8',trim='#ffcf4a',hair='#f4f1ff',boot='#4a2f5a',d=dict(hood='#1a1f7a',tun='#1a1f7a',hair='#9a8fc4',trim='#a8561a')); HD,T=J['head'],J['torso']; rm('hood','hoodrim','fringe','beard'); robe(J,'#3a55d8','#1a1f7a','#ffcf4a','#a8561a')
    hat=mat('hat','#4566ee',.75,0,.5,.2,dark='#1d2286'); wh=mat('vh','#f4f1ff'); st=glow('star','#ffe26a',1.0)
    def h(P):
        z=P[...,2]; a=np.clip((z-.50)/.75,0,1); cx=.10*a**2; cy=.05+.34*a**2.4; q=np.sqrt((P[...,0]-cx)**2+(P[...,1]-cy)**2); cone=np.maximum(q-(.345*(1-a)**.9+.03)-.012*np.sin(z*26)*(1-a),np.maximum(.46-z,z-1.25)); brim=smax(np.sqrt(P[...,0]**2+(P[...,1]-.02)**2)-.56,np.abs(z-.50-.10*(P[...,0]**2+P[...,1]**2)*np.cos(np.arctan2(P[...,1],P[...,0])*2+.6)*2)-.03,.03); return smin(cone,brim,.05)*.75
    sculpt('hat',h,(-.65,-.62,.36),(.65,.65,1.32),hat,HD,res=.016); sculpt('hatb',lambda P: smax(np.abs(np.sqrt(P[...,0]**2+(P[...,1]-.05)**2)-.335)-.03,np.abs(P[...,2]-.575)-.045,.02),(-.45,-.4,.45),(.45,.5,.7),mat('vtrim','#ffcf4a'),HD,res=.014)
    def star(P,c,r): x=P[...,0]-c[0]; z=P[...,2]-c[1]; a=np.arctan2(x,z); q=np.sqrt(x*x+z*z); return np.maximum(q-r*(.66+.34*np.cos(a*5)),P[...,1]-.02)
    sculpt('hstar',lambda P: np.maximum(star(P,(0,.585),.095),np.abs(P[...,1]+.30)-.05),(-.15,-.4,.45),(.15,-.2,.72),st,HD,res=.009)
    sculpt('hairb',lambda P: smax(ell(P,(0,.05,.26),(.345,.32,.33)),-(P[...,1]+.12),.03),(-.45,-.35,-.15),(.45,.5,.65),wh,HD,res=.015)
    sculpt('lbeard',lambda P: smax(smin(smin(ell(P,(0,-.17,.08),(.235,.18,.13)),cap(P,(0,-.27,.05),(.03,-.33,-.30),.17,.03),.08),mirror_x(lambda Q: smin(cap(Q,(.02,-.345,.165),(.13,-.33,.12),.05,.04),cap(Q,(.13,-.33,.12),(.24,-.27,.16),.04,.012),.03))(P),.03),-ell(P,(0,-.34,.118),(.05,.05,.014)),.01),(-.35,-.55,-.42),(.35,.1,.3),wh,HD,res=.012)
    sculpt('bbrow',mirror_x(lambda P: cap(P,(.05,-.345,.42),(.20,-.30,.455),.042,.018)),(-.3,-.45,.33),(.3,-.2,.55),wh,HD,res=.01)
    S=staff(J); cr=glow('crys','#5fd8ff',2.2)
    sculpt('claw',lambda P: smax(U(*[smin(cap(P,(0,-.80,0),(x*.13,-.92,z*.13),.035,.03),cap(P,(x*.13,-.92,z*.13),(x*.06,-1.10,z*.06),.03,.008),.03) for x,z in((1,0),(-1,0),(0,1),(0,-1))]),-1-P[...,1]*0,.01),(-.22,-1.15,-.22),(.22,-.72,.22),gold(),S,res=.011)
    J['orb']=joint('orb',S,(0,-.98,0)); sculpt('orb',lambda P: smax(sphere(P,(0,0,0),.105),np.abs(P).sum(-1)*.6-.085,.01),(-.15,-.15,-.15),(.15,.15,.15),cr,J['orb'],res=.011); J['spark']='#7fe4ff'; return J
def priest():
    J=body(hood='#f1e6d2',tun='#f1e6d2',trim='#ffc02e',hair='#8a4a26',boot='#c98a3a',d=dict(hood='#a98f9f',tun='#a99ac0',trim='#9a4d12',hair='#3a1620')); HD,T=J['head'],J['torso']; rm('beard'); eyes_female(J); robe(J,'#f1e6d2','#a99ac0','#ffc02e','#9a4d12')
    hair=mat('vh','#8a4a26'); 
    for s in(-1,1): sculpt(f'lock{s}',lambda P: smin(cap(P,(s*.21,-.23,.38),(s*.255,-.27,.12),.065,.075),cap(P,(s*.255,-.27,.12),(s*.21,-.31,-.14),.075,.02),.05),(-.4,-.45,-.25),(.4,0,.55),hair,HD,res=.012)
    sculpt('circ',lambda P: smax(np.abs(ell(P,(0,.0,.30),(.345,.335,.33)))-.03,np.abs(P[...,2]-.505)-.028,.015),(-.45,-.45,.4),(.45,-.12,.62),gold(),HD,res=.011); sculpt('gem',lambda P: ell(P,(0,-.335,.52),(.045,.035,.06)),(-.1,-.42,.42),(.1,-.25,.62),glow('gemr','#ff5a7a',.9),HD,res=.008)
    st=mat('stole','#ffc02e',.6,.2,.4,.3,dark='#9a4d12')
    for s in(-1,1): sculpt(f'stole{s}',lambda P: smax(smax(np.abs(smin(ell(P,(0,-.02,.17),(.30,.28,.28)),ell(P,(0,0,.36),(.25,.22,.19)),.1))-.022,np.abs(P[...,0]-s*.115)-.045,.015),P[...,1],.01),(-.25,-.4,-.10),(.25,.05,.48),st,T,res=.012)
    S=staff(J,'#e9d5a8'); 
    J['orb']=joint('orb',S,(0,-1.02,0)); sculpt('sun',lambda P: U(torus(P,(0,0,0),.13,.028,axis=0),*[cap(P,(0,math.cos(a)*.16,math.sin(a)*.16),(0,math.cos(a)*.245,math.sin(a)*.245),.03,.006) for a in [i*math.pi/4 for i in range(8)]]),(-.06,-.28,-.28),(.06,.28,.28),gold(),J['orb'],res=.011); sculpt('sunc',lambda P: sphere(P,(0,0,0),.082),(-.12,)*3,(.12,)*3,glow('sung','#fff0a0',2.4),J['orb'],res=.012); J['spark']='#fff0a0'; return J
def warlock():
    J=body(skin='#8f86b8',hood='#3b1f55',tun='#4a2470',trim='#7dff4a',hair='#20102e',boot='#1e1028',d=dict(skin='#2f2358',cheek='#8f86b8',hood='#120824',tun='#180a34',trim='#1f7a3a')); HD,T=J['head'],J['torso']; rm('beard','fringe','ck',*[f'v{a}{s}' for a in('e','p','g','bw') for s in(-1,1)]); robe(J,'#4a2470','#180a34','#7dff4a','#1f7a3a')
    g=glow('fel','#8dff4a',3.0); bone=mat('gbone','#fff3d2',.4,0,.4,.4,dark='#b08a60')
    for s in(-1,1):
        sculpt(f'fe{s}',lambda P: smax(ell(P,(s*.115,-.315,.30),(.082,.045,.062)),-(.345-P[...,2]-.45*(np.abs(P[...,0])-.03)*-1-.085),.01) if 0 else np.maximum(ell(P,(s*.115,-.315,.30),(.085,.045,.065)),P[...,2]-.30-.45*(np.abs(P[...,0])-.08)),(-.3,-.42,.18),(.3,-.2,.42),g,HD,res=.008)
        def horn(P): q=P*V(s,1,1); return smin(smin(cap(q,(.24,.0,.50),(.46,.0,.60),.10,.08),cap(q,(.46,0,.60),(.58,-.06,.80),.08,.05),.04),cap(q,(.58,-.06,.80),(.50,-.16,.98),.05,.008),.03)-.006*np.sin(P[...,2]*70)
        sculpt(f'horn{s}',horn,(-.75,-.3,.3),(.75,.2,1.05),bone,HD,res=.013)
    sculpt('jaw',lambda P: smin(ell(P,(0,-.20,.09),(.16,.13,.10)),cap(P,(0,-.30,.05),(0,-.36,-.07),.05,.01),.04),(-.25,-.45,-.12),(.25,0,.25),mat('vh','#20102e'),HD,res=.012)
    for s in(-1,1): sculpt(f'spad{s}',lambda P: U(smax(ell(P,(s*.29,0,.44),(.18,.19,.13)),.40-P[...,2],.02),cap(P,(s*.34,0,.50),(s*.47,0,.70),.05,.006)),(-.55,-.25,.3),(.55,.25,.75),mat('wpad','#2a1a3a',.4,.3,.5,.5,edge=.7,dark='#0e0618'),T,res=.013)
    S=staff(J,'#3a2434'); import env; env.P_.update(bone=bone,dark=mat('dk','#2b2138',.8,0,0,.1,edge=0),fire=g); q=J['orb']=joint('orb',S,(0,-1.0,0)); q.rotation_euler=rad(90,0,0); env.skull(q,(0,0,-.08),.42,horns=False)
    sculpt('fl',lambda P: smin(ell(P,(0,.02,.16),(.11,.10,.10)),U(cap(P,(0,.02,.2),(.02,.04,.44),.08,.008),cap(P,(-.07,.02,.16),(-.12,.03,.32),.05,.006),cap(P,(.07,.02,.16),(.13,.03,.30),.05,.006)),.05),(-.25,-.2,0),(.25,.25,.5),g,q,res=.013); J['spark']='#9dff5a'; return J
def paladin():
    mat('steel','#f4efe2',.3,.25,.45,.6,edge=.5,dark='#8f7fa8'); mat('blue','#ffffff',.7,0,.5,.2,dark='#9aa0cc'); mat('red','#2f6bf0',.65,0,.5,.25,dark='#14247a'); mat('mail','#c9a45a',.4,.45,.5,.5,dark='#5a3320'); mat('cream','#ffc02e',.3,.5,.4,.6,dark='#8a3d10')
    J=knight.build(); rm('blade','guard','grip','pommel','stache',*[f'plm{i}' for i in range(6)]); J['mir']=bpy.data.objects['mir']; HD=J['head']; g=gold(); wh=mat('wing','#ffffff',.6,0,.5,.3,dark='#8f9ad0')
    for s in(-1,1):
        def wing(P):
            q=P*V(s,1,1); d=U(*[smin(cap(q,(.40,.0+.03*i,.40-.055*i),(.52+.02*i,.20+.03*i,.62-.05*i),.055,.06),cap(q,(.52+.02*i,.20+.03*i,.62-.05*i),(.55,.42-.05*i,.98-.20*i),.06,.012),.03) for i in range(4)]); return d
        sculpt(f'wing{s}',wing,(-.75,-.1,.1),(.75,.6,1.05),wh,HD,res=.014); sculpt(f'wb{s}',lambda P: ell(P,(s*.41,.0,.36),(.05,.10,.10)),(-.5,-.15,.2),(.5,.15,.5),g,HD,res=.012)
    sculpt('gbeard',lambda P: smax(smin(ell(P,(0,-.30,.10),(.17,.12,.13)),cap(P,(0,-.36,.05),(0,-.40,-.08),.09,.03),.05),-ell(P,(0,-.43,.155),(.05,.05,.014)),.01),(-.3,-.55,-.2),(.3,-.1,.3),mat('blond','#ffcf5a',.6,0,.5,.3,dark='#a3601f'),HD,res=.011)
    S=J['sword']; lea=mat('leather','#9a5a2e'); sculpt('hh',lambda P: cap(P,(0,.30,0),(0,-.86,0),.045),(-.1,-.95,-.1),(.1,.4,.1),lea,S,res=.012); sculpt('hhg',lambda P: U(sphere(P,(0,.33,0),.07),torus(P,(0,-.16,0),.05,.022,axis=1),torus(P,(0,-.55,0),.05,.022,axis=1)),(-.12,-.62,-.12),(.12,.45,.12),g,S,res=.011)
    sculpt('ham',lambda P: smin(box(P,(0,-.90,0),(.155,.15,.20),.04),U(box(P,(0,-.90,.24),(.185,.185,.085),.05),box(P,(0,-.90,-.24),(.185,.185,.085),.05)),.02),(-.25,-1.15,-.4),(.25,-.65,.4),mat('steel','#f4efe2'),S,res=.013); sculpt('hamg',lambda P: U(smax(np.abs(box(P,(0,-.90,0),(.155,.15,.20),.04))-.02,np.abs(P[...,2])-.035,.01),ell(P,(0,-1.07,0),(.07,.05,.07)),ell(P,(.165,-.9,0),(.03,.085,.085)),ell(P,(-.165,-.9,0),(.03,.085,.085))),(-.25,-1.2,-.12),(.25,-.7,.12),g,S,res=.011)
    return J
def treant():
    bk=mat('tbk','#94603a',.85,0,.6,.15,edge=.6,dark='#3a1e34',noise=.45,nscale=5); lf=mat('lf','#6cc332',.65,0,.75,.2,edge=.5,dark='#17685a'); lf2=mat('lf2','#93d83c',.65,0,.75,.2,edge=.5,dark='#2a7a4a'); ey=glow('tey','#ffd84a',2.2); dk=mat('dk','#24142a',.8,0,0,.1,edge=0); import env; env.P_.update(leaf=lf,leaf2=lf2)
    J={}; R=J['root']=joint('root'); R.rotation_euler=rad(0,0,36); MR=J['mir']=joint('mir',R); MR.scale=(-1,1,1); H=J['hips']=joint('hips',MR,(0,0,.44)); T=J['torso']=joint('torso',H,(0,0,.02)); HD=J['head']=joint('head',T,(0,-.04,.66)); rd=random.Random(3)
    groove=lambda P,k=11: .014*np.abs(np.sin(np.arctan2(P[...,1],P[...,0])*k/2+P[...,2]*3))
    def tr(P):
        d=smin(ell(P,(0,0,.10),(.31,.27,.26)),ell(P,(0,.0,.46),(.45,.34,.34)),.14); d=smin(d,smax(np.sqrt(P[...,0]**2+P[...,1]**2)-.30,np.abs(P[...,2]-.62)-.18,.05),.08)
        eye=mirror_x(lambda Q: ell(Q,(.145,-.335,.56),(.085,.10,.06)))(P); mo=np.maximum(np.abs(P[...,2]-.34-.9*P[...,0]**2)-.045*np.clip(1-(P[...,0]/.2)**2,0,1),np.abs(P[...,0])-.2)
        return smax(smax(d+groove(P),-eye,.03),-np.maximum(mo,P[...,1]+.22),.02)
    sculpt('ttr',tr,(-.6,-.5,-.25),(.6,.5,.95),bk,T,res=.016); sculpt('tin',lambda P: ell(P,(0,-.05,.45),(.33,.225,.26)),(-.4,-.35,.1),(.4,.3,.8),dk,T,res=.03)
    for s in(-1,1): sculpt(f'tey{s}',lambda P: ell(P,(s*.145,-.285,.555),(.058,.045,.050)),(-.3,-.4,.45),(.3,-.2,.65),ey,T,res=.009); sculpt(f'tbr{s}',lambda P: cap(P,(s*.05,-.345,.60),(s*.27,-.28,.70),.05,.035),(-.4,-.45,.5),(.4,-.15,.8),bk,T,res=.012)
    sculpt('tnose',lambda P: cap(P,(0,-.31,.53),(0,-.46,.42),.05,.035),(-.1,-.55,.3),(.1,-.2,.65),bk,T,res=.012)
    env.blob('crown',env.clump(rd,(0,.05,.36),.50,30,.14,.19),lf,HD,k=.03,res=.024); env.blob('crown2',env.clump(rd,(-.36,.0,.17),.24,14,.08,.11)+env.clump(rd,(.36,.02,.2),.25,14,.08,.11)+env.clump(rd,(.1,-.05,.75),.25,14,.08,.11),lf2,HD,k=.025,res=.022)
    env.blob('beard',env.clump(rd,(0,-.31,.20),.15,12,.055,.075),lf2,T,k=.02,res=.016)
    for i,(x,y,z) in enumerate(((.2,-.40,.45),(-.28,-.34,.55),(.42,-.22,.25),(-.05,-.45,.62))): sculpt(f'apple{i}',lambda P: ell(P,(x,y,z),(.06,.06,.058)),(x-.09,y-.09,z-.09),(x+.09,y+.09,z+.09),mat('red','#f0382f',.35,0,.5,.5,edge=0,dark='#7a1035'),HD,res=.011)
    for s,n in((-1,'L'),(1,'R')):
        j=J['leg'+n]=joint('leg'+n,H,(s*.19,0,0)); sculpt('tth'+n,lambda P: cap(P,(0,0,.02),(0,0,-.19),.15,.13)+groove(P,7),(-.25,)*3,(.25,.25,.2),bk,j); k=J['knee'+n]=joint('knee'+n,j,(0,0,-.19))
        sculpt('tsh'+n,lambda P: smax(smin(cap(P,(0,0,0),(0,0,-.16),.13,.15),U(*[cap(P,(0,0,-.14),(math.sin(a)*.24,-math.cos(a)*.24,-.23),.09,.035) for a in(-.7,0,.7,2.2,-2.2)]),.05),-.26-P[...,2],.02)+groove(P,7)*.6,(-.35,-.35,-.3),(.35,.35,.2),bk,k,res=.015)
        a=J['arm'+n]=joint('arm'+n,T,(s*.44,0,.52)); sculpt('tua'+n,lambda P: smin(sphere(P,(0,0,0),.17),cap(P,(0,0,0),(s*.07,0,-.28),.12,.12),.06)+groove(P,7)*.7,(-.35,-.3,-.45),(.35,.3,.25),bk,a,res=.016); env.blob('tsl'+n,env.clump(rd,(s*.03,0,.10),.19,12,.07,.095),lf,a,k=.02,res=.018)
        f=J['elb'+n]=joint('elb'+n,a,(s*.07,0,-.28)); sculpt('tfa'+n,lambda P: smin(cap(P,(0,0,0),(0,0,-.24),.12,.18),smin(sell(P,(0,0,-.36),(.19,.20,.17),2.4),U(*[cap(P,(x,-.12,-.38),(x*1.1,-.17,-.50),.07,.055) for x in(-.11,0,.11)]),.04),.06)+groove(P,7)*.7,(-.35,-.35,-.62),(.35,.35,.2),bk,f,res=.016); J['hand'+n]=joint('hand'+n,f,(0,0,-.36))
    J['sword']=joint('sword',J['handR']); J['pl']=[]; return J
BUILD=dict(rogue=rogue,archer=archer,mage=mage,priest=priest,warlock=warlock,paladin=paladin,treant=treant)
def build(name):
    global W; W=name; J=BUILD[name](); J.setdefault('mir',bpy.data.objects.get('mir')); 
    if 'orb' in J:
        m=glow('spk',J['spark'],4); J['sp']=[]
        for i in range(9): j=joint(f'sp{i}',J['orb']); sculpt(f'spm{i}',lambda P: sphere(P,(0,0,0),.05),(-.08,)*3,(.08,)*3,m,j,res=.014); J['sp'].append(j)
        h=J['halo']=joint('halo',J['orb']); hm=bpy.data.materials.new('halo'); hm.use_nodes=True; nt=hm.node_tree; N=nt.nodes; N.clear(); e=N.new('ShaderNodeEmission'); e.inputs[0].default_value=(*srgb(J['spark']),1); e.inputs[1].default_value=2.2; tr=N.new('ShaderNodeBsdfTransparent'); mx=N.new('ShaderNodeMixShader'); lw=N.new('ShaderNodeLayerWeight'); lw.inputs[0].default_value=.5; mr=N.new('ShaderNodeMapRange'); mr.inputs[1].default_value=.0; mr.inputs[2].default_value=.75; mr.inputs[3].default_value=.55; mr.inputs[4].default_value=0; nt.links.new(lw.outputs['Facing'],mr.inputs[0]); nt.links.new(mr.outputs[0],mx.inputs[0]); nt.links.new(tr.outputs[0],mx.inputs[1]); nt.links.new(e.outputs[0],mx.inputs[2]); o=N.new('ShaderNodeOutputMaterial'); nt.links.new(mx.outputs[0],o.inputs[0]); s=sculpt('halo',lambda P: sphere(P,(0,0,0),.3),(-.35,)*3,(.35,)*3,hm,h,res=.04); s.visible_shadow=False; s.visible_diffuse=False
        for o in bpy.data.objects:
            if o.name.startswith('spm'): o.visible_shadow=False
    return J
# ------------------------------------------------------------------ motion
UP=(-.12,-.10,1.)
def aimto(J,key,d,w=1.):
    S=J[key]; bpy.context.view_layer.update(); l=(S.parent.matrix_world.to_3x3().inverted()@Vector(d)).normalized(); q=Vector((0,-1,0)).rotation_difference(l); S.rotation_mode='XYZ'; S.rotation_euler=S.rotation_euler.to_quaternion().slerp(q,w).to_euler()
def pose(J,a,t):
    n=W; tau=2*math.pi; r=lambda k,*v: setattr(J[k],'rotation_euler',rad(*v)) if k in J else None; E=lambda *ks: keys(t,list(ks))
    if n=='paladin':
        knight.pose(J,a,t)
        if a!='attack': f=(4 if a=='run' else 2)*math.pi*t; aimto(J,'sword',(-.42+.05*math.sin(f),-.25,.82))
        return
    J['root'].location=(0,0,0); J['root'].scale=(1,1,1); big=n=='treant'; z0=.44 if big else .42; s=math.sin(t*tau); c=math.sin(t*tau-.9); st=n in('mage','priest','warlock','goblin_shaman','minotaur_shaman','lizard_seer','flamecaller','frost_witch','void_caller'); p=t*tau; b=abs(math.cos(p))
    def ch(base,w,ph):
        for i,j in enumerate(J['pl']): j.rotation_euler=rad(base+w*math.sin(ph-i*.8),0,w*.5*math.sin(ph-i))
    cast=0
    if a=='idle':
        J['hips'].location=(0,0,z0-.012*s); r('hips',0,0,-8); r('torso',2+1.5*s,0,0); r('head',-2+2*c,3*s,8+5*math.sin(p-.5)); r('legL',-3,-6,0); r('kneeL',3,0,0); r('legR',4,6,14); r('kneeR',2,0,0); r('skirt',1.5*s,1.5*c,0); ch(6,7,p)
        if st: r('armR',-26-2*c,-30,0); r('elbR',-66,0,-6); r('armL',4+3*c,24,0); r('elbL',-34,0,12)
        elif n=='rogue': r('hips',6,0,-22); r('torso',10+1.5*s,0,-4); r('head',-14+2*c,0,24+4*s); r('legL',-14,-10,0); r('kneeL',16,0,0); r('legR',12,10,14); r('kneeR',12,0,0); J['hips'].location=(0,0,.40-.012*s); r('armR',-24-3*c,-30,0); r('elbR',-70,0,-20); r('armL',-40+3*c,26,0); r('elbL',-62,0,26)
        elif n=='archer': r('armR',2-2*c,-22,0); r('elbR',-34,0,-8); r('armL',-24+3*c,24,0); r('elbL',-48,0,14)
        elif big: r('armR',-8-4*c,-20,0); r('elbR',-34,0,0); r('armL',-8+4*c,20,0); r('elbL',-34,0,0); r('torso',4+2*s,0,0)
    elif a=='run':
        L=(26 if st else 46 if not big else 34); J['hips'].location=(0,0,z0-.02+(.05 if st else .09 if not big else .05)*b); r('hips',10 if not big else 5,3*s,-10*s); r('torso',7,0,14*s); r('head',-13+4*math.cos(2*p-.6),0,-6*s); J['root'].scale=(1-.02*b,1-.02*b,.98+.05*b)
        for k,q in(('L',p),('R',p+math.pi)): r('leg'+k,-L*math.sin(q)-4,0,0); r('knee'+k,8+L*1.15*max(0,math.cos(q)),0,0)
        r('skirt',12+5*math.sin(2*p),0,5*s); ch(38,14,2*p); r('armR',30*s-14,-22,0); r('elbR',-70,0,-10); r('armL',-42*s-4,18,0); r('elbL',-62,0,8)
        if st: r('armR',14*s-30,-26,0); r('elbR',-62,0,-6)
        if n=='rogue': r('torso',20,0,12*s); r('head',-28,0,-6*s); r('armR',26+14*s,-26,0); r('elbR',-22,0,0); r('armL',26-14*s,26,0); r('elbL',-22,0,0)
        if n=='archer': r('armL',-20*s-26,22,0); r('elbL',-50,0,10)
        if big: r('armR',38*s-8,-16,0); r('armL',-38*s-8,16,0); r('elbR',-36,0,0); r('elbL',-36,0,0)
    else:
        q=E((0,1),(.34,1.05),(.48,.93),(.62,1)); J['root'].scale=(1+(1-q)*.5,1+(1-q)*.5,q)
        if st:
            cast=E((0,0),(.18,0),(.40,1),(.56,1),(.85,0)); ln=E((0,2),(.38,-12),(.52,18),(.66,16),(1,2)); J['hips'].location=(0,0,E((0,z0),(.36,z0+.05),(.52,z0-.03),(1,z0))); r('hips',ln*.3,0,-8); r('torso',ln*.8,0,E((0,0),(.38,22),(.52,-14),(1,0))); r('head',-ln*.7,0,E((0,8),(.38,-6),(.52,14),(1,8))); r('legL',E((0,-3),(.5,-24),(.68,-24),(1,-3)),-6,0); r('kneeL',E((0,3),(.5,20),(1,3)),0,0); r('legR',E((0,4),(.5,18),(1,4)),6,14); r('kneeR',4,0,0); r('skirt',E((0,0),(.38,8),(.54,-10),(1,0)),0,0)
            r('armR',E((0,-26),(.38,-128),(.52,-88),(.66,-84),(1,-26)),E((0,-30),(.4,-14),(1,-30)),0); r('elbR',E((0,-66),(.38,-34),(.52,-12),(.66,-14),(1,-66)),0,-6); r('armL',E((0,4),(.38,-70),(.52,-96),(.66,-90),(1,4)),E((0,24),(.38,44),(.52,20),(1,24)),0); r('elbL',E((0,-34),(.38,-50),(.52,-14),(1,-34)),0,12)
        elif n=='rogue':
            tw=E((0,-10),(.26,46),(.42,-44),(.56,-40),(.72,44),(.84,34),(1,-10)); ln=E((0,14),(.26,4),(.42,28),(.72,30),(1,14)); J['root'].location=J['root'].rotation_euler.to_matrix()@Vector((0,E((0,0),(.26,.08),(.42,-.26),(.76,-.26),(1,0)),0)); J['hips'].location=(0,0,E((0,.40),(.42,.36),(.75,.36),(1,.40))); r('hips',6,0,tw*.4-10); r('torso',ln,0,tw*.6); r('head',-ln*.9,0,-tw*.8+12); r('legL',E((0,-14),(.42,-42),(.76,-40),(1,-14)),-10,0); r('kneeL',E((0,16),(.42,40),(1,16)),0,0); r('legR',E((0,12),(.42,34),(.76,34),(1,12)),10,14); r('kneeR',12,0,0)
            r('armR',E((0,-24),(.26,-100),(.42,-80),(.6,-40),(1,-24)),E((0,-30),(.26,-70),(.42,20),(.6,10),(1,-30)),0); r('elbR',E((0,-70),(.26,-60),(.42,-8),(.6,-40),(1,-70)),0,-10); r('armL',E((0,-40),(.45,-96),(.56,-100),(.72,-80),(.84,-60),(1,-40)),E((0,26),(.54,74),(.72,-20),(1,26)),0); r('elbL',E((0,-62),(.54,-60),(.72,-8),(.84,-20),(1,-62)),0,10); ch(20+tw*.3,16,p*2)
        elif n=='archer':
            d=J['draw']=E((0,0),(.18,0),(.46,1),(.56,1),(.565,0),(1,0)) if t<.56 else 0; w=E((0,0),(.2,1),(.74,1),(1,0)); J['hips'].location=(0,0,.42-.02*w); r('hips',0,0,lerp(-8,18,w)); r('torso',2-4*w,0,34*w); r('head',-2,0,lerp(8,-46,w)); r('legL',lerp(-3,-16,w),-8,-10*w); r('kneeL',6,0,0); r('legR',lerp(4,14,w),8,20); r('kneeR',4,0,0)
            r('armL',lerp(-24,-90,w),lerp(24,0,w),-50*w); r('elbL',lerp(-48,-4,w),0,lerp(14,0,w)); pull=d if t<.56 else E((.56,1.12),(.7,.9),(1,0)); r('armR',lerp(2,-20,w),lerp(-22,-20,w),0); r('elbR',lerp(-34,-60,w),0,-8*(1-w)); J['pull']=(w,pull); ch(6,8,p)
        elif big:
            ln=E((0,4),(.36,-20),(.50,36),(.66,34),(1,4)); J['hips'].location=(0,0,E((0,z0),(.36,z0+.02),(.5,z0-.08),(.66,z0-.07),(1,z0))); r('hips',ln*.4,0,0); r('torso',ln*.7,0,0); r('head',-ln*.3,0,0); r('legL',-16,-8,0); r('kneeL',E((0,8),(.5,34),(1,8)),0,0); r('legR',10,8,10); r('kneeR',E((0,6),(.5,26),(1,6)),0,0)
            for k,sg in(('R',-1),('L',1)): r('arm'+k,E((0,-8),(.36,-172),(.50,-64),(.66,-58),(1,-8)),sg*E((0,20),(.36,6),(.5,-10),(1,20)),0); r('elb'+k,E((0,-34),(.36,-46),(.5,-8),(.66,-10),(1,-34)),0,0)
    if st:
        f=(4 if a=='run' else 2)*math.pi*t; up=Vector((UP[0]+.03*math.sin(f),UP[1],1)); 
        if a=='attack': up=up.lerp(Vector((.45,-.55,.62)),E((0,0),(.38,-.35),(.52,1),(.66,.95),(1,0)))
        if a=='run': up=Vector((-.30+.05*math.sin(f),-.12,.9))
        aimto(J,'sword',up); k=cast; J['halo'].scale=(max(.001,.55*k+ (.15 if a=='idle' else 0)),)*3; J['halo'].scale=(max(.001,k*.95),)*3
        for i,j in enumerate(J['sp']):
            ph=(i/9+t*(2 if a=='attack' else 1))%1; an=i*2.4+t*tau; R=(.30-.22*ph) if t<.46 else .12+.40*ph; j.location=(R*math.cos(an),R*math.sin(an),R*math.sin(an*1.7+i)); e=k*(.5+.6*math.sin(ph*math.pi)); j.scale=(max(.001,e),)*3
    if n=='rogue':
        if a=='idle': aimto(J,'sword',(-.55+.03*s,-.55,.45)); aimto(J,'sword2',(.62,-.55,.42+.03*c))
        elif a=='run': aimto(J,'sword',(-.85,.1,.12)); aimto(J,'sword2',(-.75,.35,.2))
        else: r('sword',0,0,0); r('sword2',0,0,0); aimto(J,'sword',(-.55,-.55,.45),E((0,1),(.2,0),(.75,0),(1,1))); aimto(J,'sword2',(.62,-.55,.42),E((0,1),(.4,0),(.86,0),(1,1)))
    if n=='archer':
        w=E((0,0),(.2,1),(.74,1),(1,0)) if a=='attack' else 0; bpy.context.view_layer.update(); B=J['bow']; Mi=J['mir'].matrix_world.inverted(); hl=Mi@J['handL'].matrix_world.translation; hl_w=J['handL'].matrix_world.translation.copy(); B.location=hl
        rest=Euler(rad(-28,0,18) if a!='run' else rad(-60,0,18)); aimq=Euler((0,0,math.atan2(0,1))); B.rotation_euler=rest.to_quaternion().slerp(Euler(rad(0,0,2)).to_quaternion(),w).to_euler(); B.location=hl+B.rotation_euler.to_matrix()@Vector((0,.165,0))
        d=J.get('draw',0) if a=='attack' else 0
        if a=='attack':
            # reach the string with the drawing hand: solve the arm so the fist sits at the nock
            w_,pl=J['pull']; bpy.context.view_layer.update(); tgt=B.matrix_world@Vector((0,.13+.36*min(1.1,pl),0)); A_,E_=J['armR'],J['elbR']; qa,qe=A_.rotation_euler.to_quaternion(),E_.rotation_euler.to_quaternion()
            sh=A_.matrix_world.translation.copy(); l1=(E_.matrix_world.translation-sh).length; l2=(J['handR'].matrix_world.translation-E_.matrix_world.translation).length; v=tgt-sh; D=min(v.length,(l1+l2)*.995); v.normalize(); ca=max(-1,min(1,(l1*l1+D*D-l2*l2)/(2*l1*D))); fw=(tgt-hl_w).normalized() if (tgt-hl_w).length>1e-4 else v
            pole=(fw*1.0+Vector((0,0,.55))); pole=(pole-v*pole.dot(v)).normalized(); el=sh+v*(l1*ca)+pole*(l1*math.sqrt(1-ca*ca))
            def pt(o,child,d_): l=(o.parent.matrix_world.to_3x3().inverted()@d_).normalized(); return Vector(child).normalized().rotation_difference(l)
            A_.rotation_euler=qa.slerp(pt(A_,E_.location,el-sh),w_).to_euler(); bpy.context.view_layer.update(); E_.rotation_euler=qe.slerp(pt(E_,J['handR'].location,tgt-E_.matrix_world.translation),w_).to_euler()
        me=J['str'].data; y=.13+.36*d; co=[]; [co.extend(v) for v in((0,.0,.58),(0,y,0),(0,.0,-.58),(.012,.0,.58),(.012,y,0),(.012,.0,-.58))]; me.vertices.foreach_set('co',co); me.update(); J['arrow'].location=(0,y,0); vis=a=='attack' and .14<t<.56; J['arrow'].scale=(1,1,1) if vis else (.001,)*3
VIEW={k:(80,1.0) for k in('mage','priest','warlock','goblin_shaman')}
TRAIL=dict(villager=[('sword',(.25,.62),(.39,.58))],rogue=[('sword',(.15,.62),(.27,.52)),('sword2',(.15,.62),(.58,.80))],paladin=[('sword',(.5,1.08),(.33,.58))])
import foes
BUILD.update(foes.EXTRA); VIEW.update(goblin_axe_warrior=(104,.68),goblin_boss=(84,.80),giant_rat=(118,.45)); TRAIL.update(goblin_axe_warrior=[('sword',(.40,.95),(.35,.56))],goblin_boss=[('sword',(.35,.80),(.35,.56))])
_pose=pose
def pose(J,a,t):
    if W in foes.EXTRA and W!='goblin_shaman': return foes.pose(J,W,a,t)
    _pose(J,a,t)
    if W=='goblin_shaman':
        f=t*2*math.pi; J['hips'].location.z-=.02; e=8*math.sin(f-1) if a!='run' else 20*math.sin(2*f-1)
        for k,s in(('earL',1),('earR',-1)): J[k].rotation_euler=rad(0,s*e,-8*s)
        for k in('fl','bk'): J[k].rotation_euler=J['skirt'].rotation_euler
import folk
BUILD['villager']=folk.build; VIEW['villager']=(110,.60)
_pose2=pose
def pose(J,a,t):
    if W=='villager': return folk.pose(J,a,t)
    _pose2(J,a,t)
import horde,horde2
horde.CAST+=horde2.CAST; horde.EXTRA.update(horde2.EXTRA); horde.VIEW.update(horde2.VIEW); horde.TRAIL.update(horde2.TRAIL)
BUILD.update(horde.EXTRA); VIEW.update(horde.VIEW); TRAIL.update(horde.TRAIL)
_pose3=pose
def pose(J,a,t):
    if W in horde.EXTRA and W not in horde.CAST: return horde.pose(J,W,a,t)
    _pose3(J,a,t)
    if W in horde.CAST:
        f=t*2*math.pi; J['hips'].location.z-=.02
        for k in('fl','bk'): J[k].rotation_euler=J['skirt'].rotation_euler
        for i,j in enumerate(J.get('tail',[])): j.rotation_euler=rad(((-46,-10,8,8) if 'mino' in W else (-24,-6,6,10,10,8,8))[i],0,14*math.sin(f-i*.7))
