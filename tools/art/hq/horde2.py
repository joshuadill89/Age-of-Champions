"""The campaign's two own enemies (D-071): the Frostborn of the snow land and The Shadow. Same interface as horde.py."""
from kit import *
import env,foes,random
from cast import rm,glow,gold,staff
from horde import BONE,BLK,STEEL,frame,eyes,brows,horns,crown,cape,pads,collar,axehead,haft,spear,skirt
ICE=lambda e=.25: mat('ice','#a8ecff',.08,.0,.2,.9,edge=.9,dark='#2a78c8',emit=e)
FUR=lambda: mat('ffur','#f2f6ff',.9,0,.6,.1,edge=.4,dark='#7a92c8')
NIGHT=lambda: mat('night','#3a3058',.35,.45,.5,.6,edge=.8,dark='#0c0820')
VOID=lambda e=2.4: glow('void','#c05aff',e)
def shard(P,a,b,r): # a faceted crystal from a to b
    a=np.array(a,float); b=np.array(b,float); L=np.linalg.norm(b-a); d=(b-a)/L; q=P-a; t=(q*d).sum(-1); u=np.cross(d,(0,1,.2)); u/=np.linalg.norm(u); v=np.cross(d,u); x=np.abs((q*u).sum(-1)); y=np.abs((q*v).sum(-1)); w=np.maximum(np.maximum(x,y),(x+y)*.72)
    return np.maximum(w-r*np.clip((L-t)/(L*.72),0,1)*np.clip(1+(t)/(L*.1),.7,1),np.maximum(-t-.02,t-L))*.75
def fface(J,skin,w=.30,mouth=True,s=1.):
    HD=J['head']; HD.scale=(s,)*3
    def hd(P):
        d=smin(ell(P,(0,0,.29),(w,.29,.28)),sell(P,(0,-.10,.10),(w*.78,.19,.13),2.4),.08); d=smin(d,ell(P,(0,-.30,.20),(.06,.06,.06)),.03)
        if mouth: d=smax(d,-np.maximum(np.maximum(np.abs(P[...,2]-.075+.6*P[...,0]**2)-.022,np.abs(P[...,0])-.12),P[...,1]+.18),.012)
        return d
    sculpt('fh',hd,(-.45,-.45,-.15),(.45,.42,.72),skin,HD,res=.013); sculpt('fe',lambda P: mirror_x(lambda Q: ell(Q,(w+.03,.02,.27),(.06,.04,.10)))(P),(-.48,-.12,.1),(.48,.16,.45),skin,HD,res=.012); return HD
def spikes(HD,m,pts,name='spk2'):
    sculpt(name,lambda P: U(*[shard(P,a,b,r) for a,b,r in pts]),(-.6,-.5,.0),(.6,.6,1.1),m,HD,res=.013,smooth=0)
def beard(HD,m,seed=2,w=.2): rd=random.Random(seed); env.P_=dict(env.__dict__.get('P_') or {},fur=m); env.blob('beard',[(x,-.27+.9*x*x+.02*k,.03-.085*k+.1*abs(x),.085-.012*k) for k in range(3) for x in [(i-2)*(w/2)*(1-.28*k) for i in range(5)]],m,HD,k=.03,res=.014)
# ------------------------------------------------------------------ Frostborn
def raider():
    J=frame('#8fc4ea','#2a4a9a','#5a78a8','#1a2658','#4a5a8a',arms=(1.12,1.12,1.05),belly=(1.08,1.04,1.04),vest=False); sk=mat('gskin','#8fc4ea'); HD=fface(J,sk); eyes(HD,.12,-.265,.31,.068,mat('fey','#f2fbff',.2,0,0,.6,edge=0),.03); brows(HD,FUR(),.12,-.30,.395,.05,.042); beard(HD,FUR()); collar(J,FUR()); 
    spikes(HD,ICE(),[((0,.02,.50),(0,.06,.86),.085),((-.12,.04,.46),(-.22,.08,.74),.07),((.12,.04,.46),(.22,.08,.74),.07),((0,.18,.44),(0,.40,.66),.07)])
    S=J['sword']; haft(S,.28,.84,.042,'#6a5a7a'); axehead(S,ICE(.35),.64,False,1.15); return J
def hunter():
    J=frame('#a8d2ee','#35559f','#7a6a9a','#241c50','#54609a',arms=(.92,.92,1.02),legs=(.94,.94,1.),belly=(.94,.92,1.)); sk=mat('gskin','#a8d2ee'); HD=fface(J,sk,.28); eyes(HD,.115,-.262,.30,.07,mat('fey','#f2fbff',.2,0,0,.6,edge=0),.032); brows(HD,mat('hbr','#2c3f8a',.8,0,.3,.1,edge=0),.115,-.30,.375,.055,.032); hood=mat('fhood','#4a6fc0',.8,0,.5,.15,dark='#16205a')
    sculpt('hd2',lambda P: smax(np.abs(smin(ell(P,(0,.03,.30),(.36,.35,.34)),cap(P,(0,.18,.50),(0,.42,.52),.16,.05),.10))-.03,-ell(P,(0,-.34,.25),(.25,.24,.27)),.03),(-.48,-.42,-.12),(.48,.6,.8),hood,HD,res=.014); env.P_=dict(env.__dict__.get('P_') or {},fur=FUR()); env.blob('hfr',[(math.sin(a)*.275,-.21-.04*math.cos(a),.265+math.cos(a)*.29,.068) for a in [i*2*math.pi/16 for i in range(16)]],FUR(),HD,k=.025,res=.014)
    S=J['sword']; spear(S,ICE(.4),a=.55,b=.64,L=.40); q=joint('quiv',J['torso'],(.05,.27,.30)); q.rotation_euler=rad(12,-28,0); sculpt('qv',lambda P: smax(cyl(P,(0,0,0),.11,.22,.03),-cyl(P,(0,0,.2),.085,.14,.01),.01),(-.2,-.2,-.3),(.2,.2,.3),mat('gdl','#54609a'),q,res=.014)
    for i,(x,y) in enumerate(((-.045,0),(.04,.035),(.03,-.045))): sculpt(f'jv{i}',lambda P: shard(P,(x,y,-.05),(x*1.7,y*1.7,.62),.045),(-.16,-.16,-.15),(.16,.16,.74),ICE(.4),q,res=.01,smooth=0)
    return J
def witch():
    J=frame('#b8d6f4','#4a5ab8','#3f5fc8','#141c60','#3a4a9a',arms=(.9,.9,1.)); sk=mat('gskin','#b8d6f4'); HD=fface(J,sk,.27); brows(HD,FUR(),.11,-.285,.375,.05,.030); eyes(HD,.11,-.255,.30,.062,glow('fwe','#6af0ff',2.2),0); skirt(J,'#3f5fc8','#141c60'); collar(J,FUR(),5); env.P_=dict(env.__dict__.get('P_') or {},fur=FUR())
    env.blob('whair',[(math.cos(a)*.20,.05+math.sin(a)*.20,.49,.13) for a in [i*.8 for i in range(8)]]+[(s*(.30+.01*k),-.02+.03*k,.36-.12*k,.10-.007*k) for s in(-1,1) for k in range(5)]+[(x,.24,z,.13) for x in(-.14,0,.14) for z in(.1,.28,.42)],FUR(),HD,k=.035,res=.015); horns(HD,BONE(),[(.13,.02,.54),(.26,.05,.70),(.25,.07,.90)],.045,.010); horns(HD,BONE(),[(.23,.045,.66),(.38,.03,.72),(.44,.03,.86)],.032,.008,'hb'); spikes(HD,ICE(.5),[((0,-.12,.50),(0,-.13,.76),.06)])
    S=staff(J,'#6a7ab0'); o=J['orb']=joint('orb',S,(0,-.98,0)); o.rotation_euler=rad(90,0,0); g=glow('fro','#7af0ff',1.5); sculpt('orb',lambda P: U(shard(P,(0,0,-.10),(0,0,.36),.10),shard(P,(0,0,-.06),(.22,0,.18),.06),shard(P,(0,0,-.06),(-.22,0,.18),.06),shard(P,(0,0,-.06),(0,.2,.16),.055)),(-.3,-.2,-.16),(.3,.3,.42),g,o,res=.011,smooth=0); J['spark']='#a8f4ff'; J['tail']=[]; return J
def fur_tufts(J,m,seed=4):
    rd=random.Random(seed); env.P_=dict(env.__dict__.get('P_') or {},fur=m); T=J['torso']
    env.blob('ftb',[(math.cos(a)*(.36+.03*(k%2)),.02+math.sin(a)*.31,.02+.13*k,.10+rd.uniform(-.01,.025)) for k in range(4) for a in [(i+.5*(k%2))*2*math.pi/12 for i in range(12)] if not(k<3 and -2.15<a-2*math.pi*(a>math.pi)<-.99)],m,T,k=.04,res=.018)
def yeti():
    J=frame('#8fa8dc','#2c3a86','#c8d8f8','#5a74b8','#5a6ab0',arms=(1.42,1.42,1.18),legs=(1.3,1.25,1.),belly=(1.30,1.22,1.12),vest=False); sk=mat('gskin','#8fa8dc'); HD=fface(J,sk,.27,s=1.04); fur_tufts(J,FUR()); eyes(HD,.105,-.262,.31,.055,glow('yey','#ffe25a',1.2),0); brows(HD,FUR(),.11,-.29,.395,.06,.05)
    env.P_=dict(env.__dict__.get('P_') or {},fur=FUR()); env.blob('ymn',[(math.sin(a)*.29,.03+.05*math.cos(a),.29+math.cos(a)*.27,.11) for a in [i*2*math.pi/14 for i in range(14)]]+[(x,.18,z,.17) for x in(-.13,.13) for z in(.2,.4)]+[(x,-.17+.8*x*x,-.02,.085) for x in(-.14,-.05,.05,.14)],FUR(),HD,k=.04,res=.016)
    horns(HD,mat('yhorn','#4a5a9a',.4,0,.4,.5,edge=.7,dark='#141a48'),[(.20,.02,.47),(.40,.04,.50),(.50,-.06,.64),(.46,-.14,.78)],.095,.012); sculpt('fng',mirror_x(lambda P: cap(P,(.065,-.285,.05),(.075,-.30,.155),.028,.006)),(-.16,-.38,0),(.16,-.2,.2),BONE(),HD,res=.008)
    for n,s in(('L',-1),('R',1)):
        env.blob('yaf'+n,[(math.cos(a)*.13,math.sin(a)*.13,-.05-.075*k,.075) for k in range(3) for a in [i*2*math.pi/7+k*.4 for i in range(7)]],FUR(),J['elb'+n],k=.03,res=.015)
        sculpt('ycl'+n,lambda P: U(*[cap(P,(x,-.09,-.31),(x*1.3,-.17,-.44),.034,.006) for x in(-.085,-.025,.035,.095)]),(-.2,-.28,-.5),(.2,.05,-.22),ICE(.3),J['elb'+n],res=.010)
    return J
def titan():
    J=frame('#5f9ae0','#16286e','#3a5ab0','#101c58','#2f4488',arms=(1.38,1.38,1.14),legs=(1.3,1.25,1.),belly=(1.30,1.2,1.12),vest=False); sk=mat('gskin','#5f9ae0',.35,0,.5,.6,edge=.8,dark='#16286e'); HD=fface(J,sk,.28,s=1.02); T,S=J['torso'],J['sword']; eyes(HD,.112,-.262,.31,.058,glow('tey','#9afcff',2.6),0); brows(HD,ICE(.2),.115,-.29,.395,.07,.05); beard(HD,FUR(),3,.23)
    spikes(HD,ICE(.45),[((math.sin(a)*.21,.02-math.cos(a)*.21,.46),(math.sin(a)*.34,.03-math.cos(a)*.32,.46+(.52 if i==0 else .40 if i in(1,6) else .32)),.085) for i,a in enumerate([k*2*math.pi/7 for k in range(7)])],'icr'); sculpt('tband',lambda P: np.sqrt((np.sqrt(P[...,0]**2+(P[...,1]-.02)**2)-.265)**2+((P[...,2]-.455)*.6)**2)-.032,(-.36,-.36,.36),(.36,.4,.56),gold(),HD,res=.012)
    for n,sd in(('L',-1),('R',1)): sculpt('ipd'+n,lambda P: U(ell(P,(sd*.03,0,.04),(.21,.20,.15)),shard(P,(sd*.02,.02,.10),(sd*.10,.05,.50),.10),shard(P,(sd*.12,-.05,.08),(sd*.34,-.09,.38),.085),shard(P,(-sd*.08,.04,.10),(-sd*.10,.10,.36),.07)),(-.45,-.3,-.15),(.45,.3,.56),ICE(.3),J['arm'+n],res=.014,smooth=0)
    cape(J,mat('tcape','#2f5ad0',.75,0,.5,.2,dark='#0c1658'),.36,.80,rag=.1); collar(J,FUR(),7,.38); sculpt('trib',lambda P: U(shard(P,(0,-.30,.16),(0,-.37,.44),.07),shard(P,(-.11,-.28,.18),(-.15,-.33,.36),.05),shard(P,(.11,-.28,.18),(.15,-.33,.36),.05)),(-.25,-.45,.1),(.25,-.2,.5),glow('tco','#7af0ff',1.4),T,res=.010,smooth=0)
    haft(S,.32,.98,.05,'#5a5a88'); sculpt('ham',lambda P: smax(sell(P,(0,-.86,0),(.19,.20,.33),4.),np.abs(P[...,2])-.30,.02),(-.25,-1.12,-.38),(.25,-.60,.38),ICE(.25),S,res=.015,smooth=1); sculpt('hms',lambda P: U(*[shard(P,(x,-.86+y,s*.24),(x*1.8,-.86+y*1.8,s*.50),.085) for s in(-1,1) for x,y in((0,0),(.09,.09),(-.09,-.09))]),(-.3,-1.15,-.56),(.3,-.55,.56),ICE(.45),S,res=.013,smooth=0); sculpt('hmr',lambda P: U(torus(P,(0,-.86,.17),.215,.028),torus(P,(0,-.86,-.17),.215,.028)),(-.28,-1.12,-.24),(.28,-.6,.24),gold(),S,res=.012); return J
# ------------------------------------------------------------------ The Shadow
def helm(HD,m,trim,slit=True,w=.30,k=0):
    def f(P): d=smin(ell(P,(0,.02,.30),(w,.31,.30)),sell(P,(0,-.10,.13),(w*.78,.22,.17),2.6),.07); return smax(d,-np.maximum(np.maximum(np.abs(P[...,2]-.285-.25*np.abs(P[...,0]))-.045,np.abs(P[...,0])-.20),P[...,1]+.12),.015)
    sculpt('hlm',f,(-.42,-.45,-.1),(.42,.42,.7),m,HD,res=.012); sculpt('hlr',lambda P: smax(np.abs(P[...,0])-.030,np.maximum(np.abs(smin(ell(P,(0,.02,.30),(w,.31,.30)),sell(P,(0,-.10,.13),(w*.78,.22,.17),2.6),.07))-.03,-np.maximum(P[...,2]-.36,.20-P[...,2])*1.),.01),(-.08,-.45,-.1),(.08,.42,.7),trim,HD,res=.011); sculpt('hdk',lambda P: ell(P,(0,-.06,.27),(w*.86,.20,.15)),(-.35,-.32,.05),(.35,.2,.5),BLK(),HD); eyes(HD,.105,-.225,.305,.050,VOID(3.2),0)
def shade():
    J=frame('#5a4a80','#120a2c','#463a70','#0c0622','#2a2050',arms=(.95,.95,1.05),legs=(.94,.94,1.),belly=(.94,.92,1.)); HD,S=J['head'],J['sword']; hood=mat('shood','#4a3c7a',.8,0,.6,.15,edge=.7,dark='#0e0828')
    sculpt('shd2',lambda P: smax(np.abs(smin(ell(P,(0,.03,.29),(.35,.35,.35)),cap(P,(0,.12,.54),(0,.36,.74),.14,.02),.12))-.032,-ell(P,(0,-.36,.24),(.225,.25,.25)),.03),(-.48,-.42,-.14),(.48,.6,.9),hood,HD,res=.014); sculpt('sfc',lambda P: ell(P,(0,-.03,.26),(.27,.22,.26)),(-.33,-.3,-.05),(.33,.25,.58),BLK(),HD); eyes(HD,.105,-.235,.30,.062,VOID(3.2),0); cape(J,hood,.30,.62,rag=.2)
    sculpt('sbl',lambda P: np.maximum(np.maximum(np.abs(P[...,0])-.026*np.clip((P[...,2]+.10+.35*(P[...,1]+.5)**2*0+.14)/.2,.1,1),np.abs(P[...,2]-.30*(P[...,1]+.12)**2)-.085*np.clip((P[...,1]+.98)/.35,0,1)),np.maximum(-P[...,1]-.98,P[...,1]+.12))*.7,(-.06,-1.0,-.14),(.06,-.08,.40),mat('sbm','#8a6ad8',.25,.4,.3,.6,edge=.8,dark='#2a1470',emit=.3),S,res=.010,smooth=1); haft(S,.16,.12,.04,'#2a2040'); return J
def stalker():
    J=frame('#3f3466','#0a0520','#2a2048','#080418','#1f1840',arms=(.86,.86,1.32),legs=(.88,.88,1.08),belly=(.84,.82,1.),vest=False); sk=mat('gskin','#3f3466',edge=.8,dark='#0a0520'); HD,T=J['head'],J['torso']
    sculpt('sth',lambda P: smax(smin(ell(P,(0,.02,.29),(.27,.29,.25)),sell(P,(0,-.20,.16),(.16,.20,.10),2.4),.09),-np.maximum(np.maximum(np.abs(P[...,2]-.115-.02*np.abs(np.sin(P[...,0]*46)))-.022,np.abs(P[...,0])-.15),P[...,1]+.16),.01),(-.4,-.5,-.05),(.4,.4,.62),sk,HD,res=.012); sculpt('stm',lambda P: sell(P,(0,-.18,.115),(.13,.17,.05),2.4),(-.2,-.4,.0),(.2,.05,.22),VOID(1.4),HD); eyes(HD,.115,-.225,.33,.058,VOID(3.4),0); horns(HD,NIGHT(),[(.15,.05,.44),(.22,.24,.58),(.20,.46,.62),(.14,.60,.74)],.075,.010)
    for n,s in(('L',-1),('R',1)): sculpt('scl'+n,lambda P: U(*[smin(cap(P,(x,-.07,-.30),(x*1.35,-.13,-.44),.030,.02),cap(P,(x*1.35,-.13,-.44),(x*1.45,-.06,-.58),.02,.004),.02) for x in(-.075,-.02,.035,.09)]),(-.2,-.25,-.62),(.2,.1,-.2),mat('scm','#a878ff',.2,.2,.3,.7,edge=.7,dark='#3a1890',emit=.5),J['elb'+n],res=.010)
    sculpt('ssp',lambda P: U(*[shard(P,(0,.18+.015*i,.08+.12*i),(0,.44,.16+.15*i),.06) for i in range(4)]),(-.12,.05,-.02),(.12,.5,.75),mat('ssm','#8a5ae8',.15,.1,.3,.8,edge=.9,dark='#2a1080',emit=.5),T,res=.012,smooth=0); return J
def caller():
    J=frame('#6a5a94','#160c34','#5a2a90','#160638','#3a1c68',arms=(.9,.9,1.)); HD=J['head']; skirt(J,'#5a2a90','#160638'); hood=mat('shood','#6a34a8',.8,0,.6,.15,edge=.6,dark='#160638'); sculpt('chd',lambda P: smax(np.abs(smin(ell(P,(0,.03,.29),(.36,.35,.36)),cap(P,(0,.10,.58),(0,.30,.92),.15,.015),.14))-.032,-ell(P,(0,-.36,.24),(.235,.25,.26)),.03),(-.48,-.42,-.14),(.48,.55,1.05),hood,HD,res=.014); sculpt('sfc',lambda P: ell(P,(0,-.03,.26),(.28,.22,.27)),(-.33,-.3,-.05),(.33,.25,.58),BLK(),HD)
    eyes(HD,.105,-.235,.30,.060,VOID(3.2),0); sculpt('ctr',lambda P: np.sqrt((np.sqrt((P[...,0]/.245)**2+((P[...,2]-.24)/.27)**2)*.255-.255)**2+(P[...,1]+.235-.3*P[...,0]**2)**2)-.026,(-.34,-.36,-.1),(.34,-.12,.6),gold(),HD,res=.012); env.P_=dict(bone=BONE(),dark=BLK(),fire=VOID(1.6),th2=mat('gwood','#4a3a5a')); S=staff(J,'#4a3a5a'); o=J['orb']=joint('orb',S,(0,-.98,0)); o.rotation_euler=rad(90,0,0); sculpt('orb',lambda P: sphere(P,(0,0,.06),.13),(-.18,-.18,-.1),(.18,.18,.24),VOID(2.),o,res=.012); sculpt('crs',lambda P: U(*[cap(P,(s*.10,0,-.12),(s*.21,0,.06),.035,.03) for s in(-1,1)],*[cap(P,(s*.21,0,.06),(s*.10,0,.30),.03,.006) for s in(-1,1)]),(-.28,-.08,-.18),(.28,.08,.36),gold(),o,res=.011); J['spark']='#d08aff'; J['tail']=[]; pads(J,NIGHT(),gold(),.85,False); return J
def dread():
    J=frame('#4a3f6a','#100a26','#3a3058','#0c0820','#4a1c5a',arms=(1.28,1.28,1.08),legs=(1.22,1.2,1.),belly=(1.22,1.16,1.08)); HD,T,S=J['head'],J['torso'],J['sword']; ar=NIGHT(); tr=mat('strim','#b08ae8',.3,.5,.4,.6,edge=.6,dark='#3a2070'); helm(HD,ar,tr); horns(HD,ar,[(.24,.02,.42),(.42,.04,.46),(.52,-.02,.62),(.50,-.04,.80)],.085,.010); pads(J,ar,tr,1.15); cape(J,mat('dcape','#6a1f8a',.75,0,.5,.2,dark='#1a0530'),.34,.74,rag=.14)
    sculpt('dpl',lambda P: smax(np.abs(ell(P,(0,-.02,.24),(.375,.34,.30)))-.035,np.maximum(P[...,1]-.12,np.maximum(P[...,2]-.46,.05-P[...,2])),.02),(-.5,-.5,-.05),(.5,.25,.6),ar,T,res=.015); sculpt('dgm',lambda P: shard(P,(0,-.36,.14),(0,-.385,.42),.075),(-.12,-.5,.08),(.12,-.25,.46),VOID(1.8),T,res=.01,smooth=0)
    gsword(S,1.10,.13); return J
def gsword(S,L,w,m=None):
    sculpt('gsw',lambda P: np.maximum(np.maximum(np.abs(P[...,0])-.036*np.clip(1-np.abs(P[...,2])/(w+.02),.1,1)-.004,np.abs(P[...,2])-w*(1-.25*np.clip(-P[...,1]/L,0,1))-.018*np.abs(np.sin(P[...,1]*14))),np.maximum(-P[...,1]-L+1.4*np.abs(P[...,2]),P[...,1]+.12))*.7,(-.07,-L-.05,-w-.06),(.07,-.08,w+.06),m or mat('gsm','#4a3a78',.25,.4,.4,.7,edge=.9,dark='#120a30'),S,res=.011,smooth=1); sculpt('gsg',lambda P: np.maximum(np.maximum(np.abs(P[...,0])-.046,np.abs(P[...,2])-.026),np.maximum(-P[...,1]-L*.82,P[...,1]+.2)),(-.08,-L,-.06),(.08,-.1,.06),VOID(2.2),S,res=.010); sculpt('gsq',lambda P: smin(cap(P,(0,-.10,-w-.10),(0,-.10,w+.10),.045,.045),ell(P,(0,-.10,0),(.07,.08,.09)),.03),(-.12,-.22,-w-.2),(.12,.02,w+.2),mat('strim','#b08ae8',.3,.5,.4,.6,edge=.6,dark='#3a2070'),S,res=.012); haft(S,.28,.1,.045,'#2a2040')
def king():
    J=frame('#4a3f6a','#0e0824','#2f2650','#080418','#4a1c5a',arms=(1.28,1.28,1.12),legs=(1.2,1.18,1.),belly=(1.18,1.12,1.10)); HD,T,S=J['head'],J['torso'],J['sword']; ar=mat('night','#2f2650',.3,.5,.5,.7,edge=.9,dark='#080418'); tr=gold(); helm(HD,ar,tr,w=.31); HD.scale=(1.06,)*3; horns(HD,ar,[(.24,.04,.44),(.46,.08,.48),(.62,.04,.68),(.56,.0,.94)],.095,.010); pads(J,ar,tr,1.28); cape(J,mat('kcape','#8a1fb0',.7,0,.5,.25,dark='#1c0436'),.40,.86,rag=.18); collar(J,mat('kfur','#2a2244',.9,0,.6,.1,edge=.7,dark='#080418'),9,.38)
    a0=[(-1.05,.0),(-.52,.03),(0.,.09),(.52,.03),(1.05,.0)] # the stolen crown: golden shards that float above the helmet
    sculpt('kcr',lambda P: U(*[smin(shard(P,(math.sin(a)*.25,.02-math.cos(a)*.25,.63+h),(math.sin(a)*.29,.02-math.cos(a)*.29,.92+h*1.6),.085),shard(P,(math.sin(a)*.25,.02-math.cos(a)*.25,.66+h),(math.sin(a)*.24,.02-math.cos(a)*.24,.53+h),.08),.01) for a,h in a0+[(2.1,.0),(3.14,.03),(-2.1,.0)]]),(-.45,-.45,.45),(.45,.5,1.15),mat('gold','#ffc02e',.2,.55,.4,.7,edge=.8,dark='#8a3d10',emit=.35),HD,res=.012,smooth=0)
    sculpt('kpl',lambda P: smax(np.abs(ell(P,(0,-.02,.24),(.375,.34,.31)))-.035,np.maximum(P[...,1]-.12,np.maximum(P[...,2]-.47,.03-P[...,2])),.02),(-.5,-.5,-.05),(.5,.25,.6),ar,T,res=.015); sculpt('kgm',lambda P: ell(P,(0,-.37,.26),(.085,.055,.10)),(-.15,-.48,.12),(.15,-.26,.40),VOID(2.2),T,res=.010); sculpt('kgr',lambda P: np.sqrt((np.sqrt((P[...,0]/.10)**2+((P[...,2]-.26)/.115)**2)*.107-.107)**2+(P[...,1]+.365)**2)-.026,(-.18,-.46,.1),(.18,-.28,.44),tr,T,res=.010)
    gsword(S,1.28,.155,mat('ksm','#3a2a70',.2,.5,.4,.8,edge=1.,dark='#0c0628',emit=.1)); return J
CAST=('frost_witch','void_caller')
EXTRA=dict(frost_raider=raider,frost_hunter=hunter,frost_witch=witch,frost_yeti=yeti,frost_titan=titan,shade=shade,shade_stalker=stalker,void_caller=caller,dread_knight=dread,shadow_king=king)
VIEW=dict(frost_raider=(92,.74),frost_hunter=(86,.80),frost_witch=(80,1.),frost_yeti=(84,.78),frost_titan=(74,.92),shade=(90,.76),shade_stalker=(98,.70),void_caller=(80,1.),dread_knight=(80,.82),shadow_king=(70,.98))
TRAIL=dict(frost_raider=[('sword',(.42,1.),(.35,.56))],frost_titan=[('sword',(.5,1.12),(.35,.56))],shade=[('sword',(.30,.95),(.35,.56))],dread_knight=[('sword',(.35,1.08),(.35,.56))],shadow_king=[('sword',(.4,1.24),(.35,.56))])
LIKE=dict(frost_raider='minotaur_warrior',frost_hunter='minotaur_hurler',frost_yeti='zombie_ghoul',frost_titan='croc_king',shade='minotaur_warrior',shade_stalker='zombie_ghoul',dread_knight='croc_king',shadow_king='zombie_lord')  # moves like
