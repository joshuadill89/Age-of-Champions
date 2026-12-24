"""Bases and scenery of the campaign's two new lands: Frosthold (ice) and the Shadow Citadel. Usage: env4.py <ppu> <samples> <outdir> items..."""
import env,env2,env3; from env3 import *
P=lambda: env.P_
def pal4():
    pal3(); g=lambda k,*a,**kw: env.P_.__setitem__(k,mat('z'+k,*a,**kw))
    for i,c in enumerate(('#8fa9cc','#a6bfdf','#7a93b8')): g(f'i{i}',c,.7,0,.4,.25,edge=0,dark='#2c3f78')
    for i,c in enumerate(('#3f8fd8','#56a8ea','#2f76be')): g(f'q{i}',c,.35,0,.4,.5,edge=0,dark='#143a80')
    for i,c in enumerate(('#4a4360','#5a5274','#3a344e')): g(f'n{i}',c,.65,0,.45,.35,edge=0,dark='#120c26')
    for i,c in enumerate(('#8a2f6a','#a03d7c','#702456')): g(f'm{i}',c,.5,0,.4,.4,edge=0,dark='#2a0a30')
    g('snow','#f6fbff',.8,0,.35,.2,edge=0,dark='#86a6de'); g('ice','#8fe4ff',.12,0,.35,.8,edge=.7,dark='#2f78c8',emit=.12); g('void','#e04dff',.3,0,0,.3,edge=0,emit=1.7); g('sleaf','#3f8f7a',.6,0,.7,.2,edge=.4,dark='#0e3a52')
def shard(R,c,h,r,m='ice',tilt=(0,0),yaw=0): o=joint('sd',R,c); o.rotation_euler=rad(*tilt,yaw); lathe([(r*.8,-.1),(r,h*.35),(r*.62,h*.8),(0,h)],P()[m],o,(0,0,0),6)
def crown(R,c,m,n=5,s=1,seed=0):
    r=random.Random(seed)
    for i in range(n): a=i*6.283/n+.3; shard(R,(c[0]+math.cos(a)*.26*s,c[1]+math.sin(a)*.26*s,c[2]),s*r.uniform(.6,1.),.14*s,m,(-math.sin(a)*24,math.cos(a)*24),r.uniform(0,60))
def drift(R,c,r): sculpt('dr',lambda Q: ell(Q,(0,0,0),r),(-r[0]-.05,-r[1]-.05,-.02),(r[0]+.05,r[1]+.05,r[2]+.05),P()['snow'],R,res=.03,loc=c)
def icekeep(R):
    p=P(); r=random.Random(41); sculpt('sg',lambda Q: ell(Q,(0,0,-.05),(2.35,2.35,.26))+.03*np.sin(np.arctan2(Q[...,1],Q[...,0])*7),(-2.5,-2.5,-.03),(2.5,2.5,.3),p['snow'],R,res=.05)
    rb((3.1,3.1,.5),p['i2'],R,(0,0,.35),bev=.07); rb((2.5,2.5,1.5),p['i0'],R,(0,0,1.2),bev=.06); stones(p['i1'],R,'-y',2.3,1.4,.6,1.28,12,r); stones(p['i1'],R,'-x',2.3,1.4,.6,1.28,14,r)
    for t in range(5):
        for s in(-1,1): rb((.36,.3,.3),p['i1'],R,(-1.0+t*.5,s*1.18,2.06),bev=.05); rb((.3,.36,.3),p['i1'],R,(s*1.18,-1.0+t*.5,2.06),bev=.05)
    rb((1.5,1.5,1.1),p['i0'],R,(0,.1,2.4),bev=.05); stones(p['i1'],R,'-y',1.4,.8,2.1,.68,6,r); coneroof([p['q0'],p['q1'],p['q2']],R,(0,.1,2.95),1.15,1.5,7,rnd=r); shard(R,(0,.1,4.3),.7,.13); drift(R,(0,-.5,2.15),(.6,.25,.14))
    for x,y,h in((-1.45,-1.45,2.5),(1.45,-1.45,2.5),(-1.45,1.4,2.8)):
        lathe([(.52,0),(.52,.3),(.42,.38),(.40,h-.3),(.54,h-.12),(.54,h+.08),(0,h+.08)],p['i0'],R,(x,y,.05),26); coneroof([p['q0'],p['q1'],p['q2']],R,(x,y,h+.12),.62,1.2,6,rnd=r); shard(R,(x,y,h+1.2),.45,.08)
        for a in(-math.pi/2,math.pi): slit(R,(x,y),.42,a,h*.62,.34,'cr')
        blob('sn',[(x+math.cos(a)*.5,y+math.sin(a)*.5,h+.10,.13) for a in [i*.6 for i in range(5,11)]],p['snow'],R,k=.06,res=.03)
    arch_(R,0,-1.26,.95,1.1,'i1'); 
    for x in(-.28,-.09,.09,.28): shard(R,(x,-1.42,.1),1.15,.07)
    skull(R,(0,-1.42,2.0),.8,rad(-8,0,0),True)
    for i in range(9): t=-1.0+i*.25; o=joint('ic',R,(t,-1.36,1.86)); o.rotation_euler=rad(180,0,0); lathe([(.05,0),(.03,.15),(0,r.uniform(.25,.42))],p['ice'],o,n=8)
    crown(R,(2.0,-.7,0),'ice',5,1.0,1); crown(R,(-2.05,-.3,0),'ice',5,.9,2); crown(R,(.95,-2.15,0),'ice',4,.55,3); drift(R,(-1.0,-1.95,.1),(.6,.35,.22)); drift(R,(1.4,-1.95,.05),(.5,.3,.18))
def citadel(R):
    p=P(); r=random.Random(42); rock(R,(0,0,.1),(2.55,2.5,.62),50,'n2',.05); rb((3.0,3.0,.6),p['n2'],R,(0,0,.65),bev=.08); rb((2.4,2.4,1.5),p['n0'],R,(0,0,1.6),bev=.06); stones(p['n1'],R,'-y',2.2,1.4,1.0,1.23,12,r); stones(p['n1'],R,'-x',2.2,1.4,1.0,1.23,14,r)
    roof=[p['m0'],p['m1'],p['m2']]
    lathe([(.98,2.2),(.98,2.5),(.80,2.6),(.70,4.0),(.95,4.25),(.95,4.5),(0,4.5)],p['n0'],R,n=10)
    for i in range(10): a=i*.6283; shard(R,(math.cos(a)*.88,math.sin(a)*.88,4.4),.8,.13,'n1',(-math.sin(a)*-14,math.cos(a)*-14),0)
    shard(R,(0,0,4.7),1.5,.34,'void'); 
    for i in range(6): a=i*1.047-.26; slit(R,(0,0),.76,a,3.2,.6,'void')
    for x,y,h in((-1.4,-1.4,2.9),(1.4,-1.4,2.9),(-1.4,1.35,3.4)):
        lathe([(.54,.2),(.50,.6),(.38,.75),(.34,h-.4),(.52,h-.1),(.52,h+.1),(0,h+.1)],p['n0'],R,(x,y,.05),10); coneroof(roof,R,(x,y,h+.12),.60,1.7,8,rnd=r); shard(R,(x,y,h+1.65),.5,.07,'n1')
        for a in(-math.pi/2,math.pi): slit(R,(x,y),.37,a,h*.62,.40,'void')
        for a in(-2.3,-.8,2.3): shard(R,(x+math.cos(a)*.42,y+math.sin(a)*.42,h),.55,.09,'n1',(-math.sin(a)*-38,math.cos(a)*-38),0)
    for t in range(4):
        for f in(0,1): shard(R,(-.75+t*.5,-1.12,2.25) if f==0 else (-1.12,-.75+t*.5,2.25),.55,.13,'n1')
    arch_(R,0,-1.22,.95,1.6,'n1'); rb((.62,.1,1.25),p['void'],R,(0,-1.34,1.05),bev=.08)
    for x in(-.2,0,.2): rb((.05,.06,1.35),p['iron'],R,(x,-1.42,1.1),bev=.015)
    skull(R,(0,-1.40,2.55),.95,rad(-8,0,0),True)
    for i in range(5): rb((1.0+.12*i,.3,.16),p['n1'],R,(0,-1.65-.24*i,.78-.15*i),bev=.03)
    for s in(-1,1): crown(R,(s*2.0,-1.5+(.5 if s<0 else 0),.2),'void',4,.75,5+s); brazier(R,(s*.85,-2.15,.25),.75,'void','void')
def spine(R,seed=0,h=1.):
    p=P(); r=random.Random(seed); lathe([(.14,-.05),(.10,.6)],p['bark'],R,n=12)
    for i in range(4):
        z=.42+i*.42*h; q=.80-.17*i; sculpt('st',lambda Q: smax(np.sqrt(Q[...,0]**2+Q[...,1]**2)-(q*(1-np.clip((Q[...,2])/.72,0,1))+.03*np.sin(np.arctan2(Q[...,1],Q[...,0])*7+i)),-Q[...,2]-.04,.05),(-.95,-.95,-.08),(.95,.95,.8),p['sleaf'],R,res=.035,loc=(0,0,z)); sculpt('ss',lambda Q: smax(np.sqrt(Q[...,0]**2+Q[...,1]**2)-(q*.86*(1-np.clip((Q[...,2]-.10)/.68,0,1))+.05*np.sin(np.arctan2(Q[...,1],Q[...,0])*7+i)),-Q[...,2]+.13,.05),(-.95,-.95,.05),(.95,.95,.85),p['snow'],R,res=.035,loc=(0,0,z))
def cloud(R,seed=0):
    r=random.Random(seed); cl=[(x+r.uniform(-.1,.1),r.uniform(-.25,.25),.32+(1-abs(x)/1.7)*r.uniform(0,.45),.34+(1-abs(x)/1.7)*r.uniform(.2,.42)) for x in np.linspace(-1.4,1.4,13)]; blob('cl',cl,P()['snow'],R,k=.10,res=.045)
def shrine(R): # the Shadow's hut: a dark shrine around a floating crystal
    p=P(); r=random.Random(61); rock(R,(0,0,.0),(1.05,1.0,.24),61,'n2',.05); lathe([(.78,.1),(.78,.32),(.66,.36),(0,.36)],p['n1'],R,n=8)
    for i in range(6): a=i*1.047+.26; shard(R,(math.cos(a)*.66,math.sin(a)*.66,.22),1.15 if i%2 else 1.5,.17,'n0',(-math.sin(a)*-13,math.cos(a)*-13),i*20)
    shard(R,(0,0,.62),1.05,.24,'void'); o=joint('sd2',R,(0,0,.62)); o.rotation_euler=rad(180,0,0); lathe([(.19,-.02),(.10,.16),(0,.34)],p['void'],o,n=6); brazier(R,(-.15,-1.0,.05),.5,'void','void'); skull(R,(.42,-.80,.28),.42,rad(-8,0,18),True)
def vtree(R,seed=0,h=1.):
    p=P(); r=random.Random(70+seed); br=[((0,0,-.05),(.08*(-1)**seed,0,.95*h),.17,.10)]; tip=[]
    for i in range(6): a=i*1.05+r.uniform(-.3,.3); z=.55*h+.11*i*h; b=(math.cos(a)*r.uniform(.5,.8),math.sin(a)*r.uniform(.4,.7),z+r.uniform(.35,.7)*h); br.append(((.05*(-1)**seed*z,0,z),b,.085,.025)); tip.append(b); c=(b[0]*1.25+r.uniform(-.1,.1),b[1]*1.2,b[2]+r.uniform(.15,.35)); br.append((b,c,.035,.008)); br.append((b,(b[0]*.7,b[1]*1.3,b[2]+.28),.03,.007))
    for i in range(4): a=i*1.6+.4; br.append(((0,0,.08),(math.cos(a)*.36,math.sin(a)*.36,-.05),.10,.03))
    def f(Q):
        d=None
        for a,b,q,w in br: e=cap(Q,a,b,q,w); d=e if d is None else smin(d,e,.05)
        return d
    sculpt('vt',f,(-1.15,-1.1,-.06),(1.15,1.1,2.1*h),p['n2'],R,res=.026)
    for i,b in enumerate(tip[::2]): shard(R,(b[0],b[1],b[2]-.05),.30,.075,'void',(0,180),0)
def cage(R,back): # holds a captive champion: the game draws the champion between the back (floor, far bars) and the front
    p=P(); far=(1,) if back else (-1,)
    if back: rb((1.5,1.5,.12),p['hidet'],R,(0,0,.06),bev=.04)
    for x in(-.68,.68):
        for y in(-.68,.68):
            if (x>0 and y>0)==back: rb((.13,.13,1.75),p['dbark'],R,(x,y,.92),bev=.04)
    for s in far:
        for z in(.22,1.72): rb((1.5,.10,.12),p['dbark'],R,(0,s*.68,z),bev=.04); rb((.10,1.5,.12),p['dbark'],R,(s*.68,0,z),bev=.04)
        for i in(-.4,0,.4): lathe([(.028,.2),(.028,1.7)],p['iron'],R,(i,s*.68,0),10); lathe([(.028,.2),(.028,1.7)],p['iron'],R,(s*.68,i,0),10)
    if back: return
    for i in range(5): rb((1.62,.16,.07),p['hidet'],R,(0,-.62+.31*i,1.83),bev=.03)
    rb((.2,.08,.24),p['iron'],R,(.15,-.77,.95),bev=.03)
N4=dict(icekeep=(icekeep,45,5.4,5.6),citadel=(citadel,45,5.6,6.6),icehut=(lambda R:(sculpt('ig',lambda Q: smax(smax(ell(Q,(0,0,0),(1.,1.,.95)),-ell(Q,(0,0,0),(.8,.8,.8)),.03),-Q[...,2]-.03,.02),(-1.1,-1.1,-.05),(1.1,1.1,1.05),P()['snow'],R,res=.035),arch_(R,0,-.95,.55,.45,'i1',.5),crown(R,(0,.1,.80),'ice',4,.5,8),skull(R,(0,-1.0,1.0),.32,rad(-10,0,0),True)),45,2.6,2.3),
 shrine=(shrine,45,2.6,2.6),vtree1=(lambda R:vtree(R,0),0,2.6,2.8),vtree2=(lambda R:vtree(R,1,.85),40,2.6,2.6),cage=(lambda R:cage(R,False),45,2.6,2.8),cage_back=(lambda R:cage(R,True),45,2.6,2.8),
 spine1=(lambda R:spine(R,1),0,2.,2.8),spine2=(lambda R:spine(R,2,.8),30,2.,2.6),shards=(lambda R:(crown(R,(0,0,0),'ice',5,1.,4),drift(R,(0,-.1,0),(.6,.5,.2))),0,1.8,1.6),voids=(lambda R:(crown(R,(0,0,0),'void',5,.9,4),rock(R,(0,0,0),(.55,.5,.25),51,'n2')),0,1.8,1.5),cloud1=(lambda R:cloud(R,1),0,4.,2.4),cloud2=(lambda R:cloud(R,7),0,4.,2.4))
ITEMS.update({n:((lambda R,f=f:(pal4(),f(R))),*v) for n,(f,*v) in N4.items()})
if __name__=='__main__': import sys; go(sys.argv[4:],int(sys.argv[1]),int(sys.argv[2]),1,sys.argv[3])
