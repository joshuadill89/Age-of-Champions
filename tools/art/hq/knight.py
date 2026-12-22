from kit import *
def build(face=36):
    steel=mat('steel','#b9c6da',.28,.55,.45,.6,edge=.6,dark='#3b4470'); gold=mat('gold','#ffc02e',.28,.55,.4,.6,edge=.6,dark='#8a3d10')
    blue=mat('blue','#2f7bf0',.7,0,.5,.2,dark='#1b2a86'); red=mat('red','#f0382f',.65,0,.5,.25,dark='#7a1035')
    leather=mat('leather','#9a5a2e',.6,0,.5,.3,dark='#3f1c22'); black=mat('black','#1c1b30',.8,0,0,.1,edge=0)
    skin=mat('skin','#f6b88a',.5,0,.3,.35,sss=.15,dark='#a24a3a'); white=mat('white','#ffffff',.2,0,0,.6,edge=0); pupil=mat('pupil','#1d1a2e',.15,0,0,.7,edge=0)
    blade=mat('blade','#dfeaf8',.2,.45,.3,.7,edge=.7,dark='#5a6aa6'); mail=mat('mail','#7b87a8',.45,.4,.5,.4,dark='#2a3058')
    J={}; R=J['root']=joint('root'); R.rotation_euler=rad(0,0,face); MR=joint('mir',R); MR.scale=(-1,1,1)
    H=J['hips']=joint('hips',MR,(0,0,.52)); T=J['torso']=joint('torso',H,(0,0,.05)); 
    HD=J['head']=joint('head',T,(0,0,.52))
    # torso: broad barrel chest, blue tabard, gold belt
    sculpt('chest',lambda P: smin(sell(P,(0,0,.30),(.37,.28,.31),2.6),ell(P,(0,0,.05),(.28,.23,.18)),.1),(-.5,-.4,-.25),(.5,.4,.7),mail,T)
    def tab(P):
        body=smin(sell(P,(0,0,.30),(.395,.305,.33),2.6),ell(P,(0,0,.02),(.33,.27,.24)),.1)
        side=np.abs(P[...,0])-.255-.05*np.clip(.3-P[...,2],0,1); return smax(body,side,.03)
    sculpt('tabard',tab,(-.5,-.4,-.3),(.5,.4,.75),blue,T)
    # emblem: gold chevron crown on the chest
    def emb(P):
        x=np.abs(P[...,0]); z=P[...,2]-.33; d=np.maximum(np.abs(z-.09+x*.9)-.038,x-.15); d=np.minimum(d,np.sqrt(x**2+(z+.10)**2)-.045)
        shell=np.abs(sell(P,(0,0,.30),(.40,.31,.335),2.6))-.022; return smax(smax(d,shell,.015),P[...,1],.01)
    sculpt('emblem',emb,(-.25,-.45,.1),(.25,0,.6),gold,T,res=.011)
    sculpt('belt',lambda P: smax(np.abs(ell(P,(0,0,.02),(.35,.29,.26)))-.035,np.abs(P[...,2]-.03)-.055,.03),(-.5,-.4,-.15),(.5,.4,.2),leather,T)
    sculpt('buckle',lambda P: smax(box(P,(0,-.30,.03),(.085,.035,.075),.03),-box(P,(0,-.33,.03),(.04,.05,.035),.01),.01),(-.15,-.4,-.1),(.15,-.2,.15),gold,T,res=.01)
    # tabard skirt flaps
    for s,n in((-1,'fl'),(1,'bk')):
        j=J[n]=joint(n,T,(0,s*.20,-.06))
        sculpt('skirt'+n,lambda P,s=s: smax(box(P,(0,s*.05,-.12),(.20+.0,.045,.17),.04,(s*.18,0,0)),-1.0+0*P[...,0],.01),(-.3,-.2,-.35),(.3,.2,.1),blue,j)
        sculpt('hem'+n,lambda P,s=s: box(P,(0,s*.075,-.255),(.215,.055,.035),.03,(s*.18,0,0)),(-.3,-.25,-.35),(.3,.25,-.15),gold,j)
    # collar
    sculpt('collar',lambda P: torus(P,(0,0,.56),.20,.07,sq=(1.15,1)),(-.4,-.4,.4),(.4,.4,.7),red,T)
    # head: great helm with a face opening
    c=(0,0,.36); r=(.41,.40,.42)
    helm=lambda P: smin(sell(P,c,r,2.7),cyl(P,(0,0,.12),.37,.12,.05),.08)
    def slot2(P):  # 2D opening in front view: eye band + nose/mouth stem flaring down
        x=np.abs(P[...,0]); z=P[...,2]
        eye=np.sqrt(np.maximum(x-.17,0)**2+(z-.37)**2)-.135
        st=np.maximum(x-(.13+.07*np.clip((.3-z)/.3,0,1)),np.maximum(z-.4,-z+.02)); return smin(eye,st,.04)
    def hl(P):
        sh=smax(helm(P),-(helm(P)+.06),.01); cut=smax(slot2(P),P[...,1]+.05,.01); return smax(sh,-cut,.025)
    sculpt('helm',hl,(-.5,-.5,-.1),(.5,.5,.85),steel,HD,res=.013)
    sculpt('trim',lambda P: smax(smax(np.abs(slot2(P)-.018)-.030,np.abs(helm(P))-.028,.02),P[...,1]+.05,.02),(-.5,-.55,-.1),(.5,.1,.7),gold,HD,res=.011)
    sculpt('band',lambda P: smax(np.abs(helm(P))-.03,np.abs(P[...,2]-.035)-.04,.02),(-.5,-.5,-.05),(.5,.5,.15),gold,HD)
    sculpt('crest',lambda P: smax(smax(np.abs(helm(P))-.04,np.abs(P[...,0])-.05,.02),.46-P[...,2],.02),(-.12,-.55,.35),(.12,.55,.9),gold,HD,res=.013)
    sculpt('rivets',mirror_x(lambda P: U(*[sphere(P,(.39,-.12,z),.032) for z in(.16,.28)],sphere(P,(.36,-.2,.55),.03))),(-.5,-.5,0),(.5,.2,.7),gold,HD,res=.011)
    sculpt('face',lambda P: smin(ell(P,(0,-.04,.33),(.33,.315,.35)),ell(P,(0,-.36,.27),(.075,.075,.07)),.04),(-.4,-.45,0),(.4,.3,.7),skin,HD)
    for s in(-1,1):
        sculpt(f'eye{s}',lambda P: ell(P,(s*.118,-.315,.385),(.088,.055,.105)),(-.25,-.4,.2),(.25,-.1,.5),white,HD,res=.009)
        sculpt(f'pup{s}',lambda P: ell(P,(s*.105,-.365,.375),(.044,.022,.058)),(-.25,-.4,.2),(.25,-.1,.5),pupil,HD,res=.007)
        sculpt(f'gl{s}',lambda P: sphere(P,(s*.105-.02,-.386,.40),.016),(-.25,-.4,.2),(.25,-.1,.5),white,HD,res=.005)
        sculpt(f'brow{s}',lambda P: cap(P,(s*.05,-.375,.475),(s*.21,-.325,.515),.036,.026),(-.3,-.45,.3),(.3,-.1,.6),leather,HD,res=.01)
    sculpt('stache',mirror_x(lambda P: smin(cap(P,(.02,-.385,.20),(.10,-.375,.175),.045,.04),cap(P,(.10,-.375,.175),(.19,-.34,.215),.04,.015),.03)),(-.3,-.45,.1),(.3,-.2,.3),leather,HD,res=.01)
    # plume: chain of overlapping tufts, each its own joint for follow-through
    p=HD; loc=(0,.04,.80); J['pl']=[]
    for i in range(6):
        j=joint(f'pl{i}',p,loc); J['pl'].append(j); rr=[.10,.145,.165,.155,.125,.085][i]
        sculpt(f'plm{i}',lambda P,rr=rr: smin(ell(P,(0,0,.05),(rr*.72,rr*1.05,rr)),cap(P,(0,.03,.05),(0,.12,-.10),rr*.6,.03),.05),(-.25,-.3,-.25),(.25,.3,.3),red,j)
        p=j; loc=(0,.115,.055-.022*i)
    # legs
    for s,n in((-1,'L'),(1,'R')):
        j=J['leg'+n]=joint('leg'+n,H,(s*.17,0,.0))
        sculpt('thigh'+n,lambda P: cap(P,(0,0,-.02),(0,0,-.22),.145,.125),(-.25,-.25,-.4),(.25,.25,.2),mail,j)
        k=J['knee'+n]=joint('knee'+n,j,(0,0,-.22))
        sculpt('greave'+n,lambda P: smin(cap(P,(0,0,-.02),(0,0,-.15),.135,.15),ell(P,(0,-.12,.0),(.09,.07,.09)),.04),(-.25,-.3,-.32),(.25,.25,.2),steel,k)
        sculpt('boot'+n,lambda P: smax(smin(ell(P,(0,-.07,-.24),(.155,.23,.13)),cap(P,(0,.02,-.15),(0,.02,-.22),.14),.06),-.30-P[...,2],.02),(-.25,-.4,-.35),(.25,.25,-.05),steel,k)
        sculpt('cuff'+n,lambda P: torus(P,(0,0,-.13),.14,.035),(-.25,-.25,-.25),(.25,.25,0),gold,k)
    # arms
    for s,n in((-1,'L'),(1,'R')):
        a=J['arm'+n]=joint('arm'+n,T,(s*.40,0,.43))
        def pa(P): 
            d=smax(ell(P,(s*.03,0,.02),(.235,.24,.20)),-.10-P[...,2],.03); return d
        sculpt('paul'+n,pa,(-.35,-.35,-.2),(.35,.35,.3),steel,a)
        sculpt('paulr'+n,lambda P: smax(np.abs(ell(P,(s*.03,0,.02),(.235,.24,.20)))-.032,np.abs(P[...,2]+.075)-.035,.02),(-.35,-.35,-.2),(.35,.35,.1),gold,a)
        sculpt('uparm'+n,lambda P: cap(P,(s*.03,0,0),(s*.06,0,-.22),.105,.10),(-.3,-.25,-.4),(.3,.25,.2),mail,a)
        f=J['elb'+n]=joint('elb'+n,a,(s*.06,0,-.22))
        sculpt('vam'+n,lambda P: smin(cap(P,(0,0,0),(0,-.0,-.16),.11,.135),torus(P,(0,0,-.17),.12,.035),.03),(-.25,-.25,-.35),(.25,.25,.2),steel,f)
        sculpt('hand'+n,lambda P: smin(sell(P,(0,0,-.29),(.135,.14,.125),2.5),cap(P,(-s*.09,-.06,-.26),(-s*.09,-.11,-.31),.05),.03),(-.25,-.3,-.5),(.25,.25,-.1),leather,f)
        J['hand'+n]=joint('hand'+n,f,(0,0,-.29))
    # sword: held in the fist, blade along -Y (forward)
    S=J['sword']=joint('sword',J['handR'])
    sculpt('grip',lambda P: cap(P,(0,.16,0),(0,-.14,0),.042),(-.1,-.25,-.1),(.1,.25,.1),leather,S,res=.01)
    sculpt('pommel',lambda P: sphere(P,(0,.21,0),.075),(-.12,.1,-.12),(.12,.32,.12),gold,S,res=.011)
    sculpt('guard',lambda P: smin(cap(P,(0,-.17,-.19),(0,-.17,.19),.05,.05),U(sphere(P,(0,-.18,.21),.068),sphere(P,(0,-.18,-.21),.068)),.03),(-.12,-.3,-.32),(.12,-.05,.32),gold,S,res=.011)
    def bl(P):
        y=-P[...,1]; w=np.where(y<.95,.125+.02*np.clip((y-.2)/.75,0,1),.145*np.clip((1.22-y)/.27,0,1)**.8)
        z=np.abs(P[...,2]); th=.045*np.clip(1-z/np.maximum(w,1e-3),0,1)+.004
        fuller=.018*np.clip(1-z/.035,0,1)*(y<.85)
        return np.maximum(np.maximum(np.abs(P[...,0])-th+fuller,z-w),np.maximum(.18-y,y-1.22))*.7
    sculpt('blade',bl,(-.08,-1.26,-.2),(.08,-.14,.2),blade,S,res=.01,smooth=1)
    # shield on the left forearm, heater shape, facing outward -Y
    D=J['shield']=joint('shield',J['handL'],(-.05,-.16,.06))
    def sh2(P):
        x=np.abs(P[...,0]); z=P[...,2]; w=np.where(z>0,.36,.36*np.sqrt(np.clip(1-(z/-.56)**2,0,1)))
        return np.maximum(np.maximum(x-w,z-.33),-.56-z)*.8
    sx=lambda P: P[...,1]-.55*P[...,0]**2-.12*P[...,2]**2
    sculpt('shb',lambda P: smax(sh2(P)+.05,np.abs(sx(P))-.035,.03),(-.5,-.2,-.65),(.5,.3,.45),blue,D,res=.014)
    sculpt('shr',lambda P: smax(np.abs(sh2(P)+.03)-.045,np.abs(sx(P))-.06,.03),(-.5,-.2,-.65),(.5,.3,.45),gold,D,res=.013)
    sculpt('shx',lambda P: smax(smax(np.minimum(np.abs(P[...,0])-.05,np.abs(P[...,2]-.05)-.05),sh2(P)+.05,.01),np.abs(sx(P)+.03)-.03,.02),(-.45,-.2,-.6),(.45,.3,.42),white if 0 else mat('cream','#fff1cf',.6,0,.4,.2,dark='#a06a50'),D,res=.013)
    sculpt('boss',lambda P: ell(P,(0,-.05,.05),(.12,.09,.12)),(-.2,-.2,-.1),(.2,.1,.2),gold,D,res=.012)
    # cape: animated grid
    n,m=11,13; verts=[(0,0,0)]*(n*m); faces=[(i*n+j,i*n+j+1,(i+1)*n+j+1,(i+1)*n+j) for i in range(m-1) for j in range(n-1)]
    J['cape']=poly('cape',[(j,i,0) for i in range(m) for j in range(n)],faces,red,T,sub=2,solid=.03); J['cape_n']=(n,m)
    return J
def cape(J,sway=0,lift=0,phase=0,amp=.03):
    n,m=J['cape_n']; me=J['cape'].data
    co=[]
    for i in range(m):
        v=i/(m-1)
        for j in range(n):
            u=j/(n-1)*2-1; w=.27+.17*v; 
            a=lift*v; y=.27+.06*v+math.sin(a)*.72*v+amp*v*math.sin(phase-v*4+u*1.2)+.035*v*math.cos(u*9)-.10*u*u*(1-v*.4)
            z=.56-.80*v*math.cos(a)
            co+=[u*w+sway*v*v,y,z]
    me.vertices.foreach_set('co',co); me.update()
def pose(J,anim,t):
    """t in 0..1 over the clip"""
    tau=2*math.pi; r=lambda n,*a: setattr(J[n],'rotation_euler',rad(*a))
    def plume(b,w,ph):
        for i,j in enumerate(J['pl']): j.rotation_euler=rad(b+w*math.sin(ph-i*.7),0,w*.4*math.sin(ph-i*.6))
    J['hips'].location=(0,0,.52); J['root'].scale=(1,1,1); J['root'].location=(0,0,0)
    if anim=='idle':
        s=math.sin(t*tau); c=math.sin(t*tau-.9)
        J['hips'].location=(0,0,.52-.012*s); r('hips',0,0,-12); r('torso',2+1.5*s,0,-4); J['torso'].scale=(1+.012*s,1+.02*s,1+.02*s)
        r('head',-3+2*c,0,8+3*math.sin(t*tau-.5)); r('legL',-6,-7,0); r('legR',6,7,12); r('kneeL',4,0,0); r('kneeR',4,0,0)
        r('armR',-12-3*c,-34,0); r('elbR',-70-4*c,0,-22); r('sword',10+2*s,0,62)
        r('armL',-32+3*c,18,0); r('elbL',-58,0,20); r('shield',62,0,8)
        plume(-6,5,t*tau); cape(J,.02*c,.10+.03*s,t*tau,.025); r('fl',-2+2*s,0,0); r('bk',4,0,0)
    elif anim=='run':
        p=t*tau; s=math.sin(p); b=abs(math.cos(p))
        J['hips'].location=(0,0,.50+.085*b); r('hips',14,0,-10*s); r('torso',6,3*s,16*s); J['torso'].scale=(1,1,1)
        J['root'].scale=(1-.02*b,1-.02*b,1+.045*b-.03)
        r('head',-14+4*math.cos(2*p-.6),0,-6*s)
        for n,q in(('L',p),('R',p+math.pi)):
            r('leg'+n,-46*math.sin(q)-6,0,0); r('knee'+n,14+52*max(0,math.cos(q))**1.0,0,0)
        r('armR',30*s-6,-30,0); r('elbR',-70,0,-14); r('sword',14+8*math.sin(2*p),0,58)
        r('armL',-26*s-26,20,0); r('elbL',-66,0,22); r('shield',70,0,6)
        plume(16,11,2*p); cape(J,.05*s,.95+.14*math.sin(2*p),2*p,.07); r('fl',-26-14*b,0,0); r('bk',30+12*b,0,0)
    elif anim=='attack':
        # anticipation .0-.32, strike .32-.48, follow-through + settle
        E=lambda ks: keys(t,ks)
        tw=E([(0,-12),(.32,50),(.46,-18),(.60,-52),(.72,-54),(1,-12)]); ln=E([(0,2),(.32,-12),(.46,22),(.62,20),(1,2)])
        J['root'].location=Vector(J['root'].rotation_euler.to_matrix()@Vector((0,E([(0,0),(.32,.10),(.46,-.26),(.64,-.26),(1,0)]),0)))
        sq=E([(0,1),(.28,.93),(.42,1.06),(.52,.96),(.7,1)]); J['root'].scale=(2-sq,2-sq,sq) if 0 else (1+(1-sq)*.5,1+(1-sq)*.5,sq)
        J['hips'].location=(0,0,E([(0,.52),(.32,.49),(.46,.44),(.64,.45),(1,.52)])); r('hips',ln*.4,0,tw*.45); r('torso',ln,0,tw*.55); J['torso'].scale=(1,1,1)
        r('head',-ln*.8-3,0,-tw*.75)
        r('legL',E([(0,-6),(.32,4),(.46,-42),(.64,-42),(1,-6)]),-7,0); r('kneeL',E([(0,4),(.46,36),(.64,36),(1,4)]),0,0)
        r('legR',E([(0,6),(.32,-10),(.46,34),(.64,34),(1,6)]),7,8); r('kneeR',E([(0,4),(.32,16),(.46,8),(1,4)]),0,0)
        r('armR',E([(0,-12),(.32,-168),(.46,-66),(.60,-28),(.72,-26),(1,-12)]),E([(0,-34),(.32,-34),(.46,-4),(.62,24),(1,-34)]),0)
        r('elbR',E([(0,-70),(.32,-62),(.46,-8),(.62,-14),(1,-70)]),0,E([(0,-22),(.32,-8),(.62,-8),(1,-22)]))
        r('sword',E([(0,10),(.32,-20),(.46,26),(.62,30),(1,10)]),0,E([(0,62),(.32,10),(.62,0),(1,62)]))
        r('armL',E([(0,-32),(.32,-62),(.46,10),(.64,8),(1,-32)]),E([(0,18),(.46,38),(1,18)]),0); r('elbL',-58,0,20); r('shield',62,0,8)
        lag=keys(t,[(0,-6),(.34,20),(.48,-34),(.60,26),(.75,-12),(1,-6)])
        for i,j in enumerate(J['pl']): j.rotation_euler=rad(lag*(1+.15*i)*.6,0,0)
        cape(J,E([(0,0),(.32,-.16),(.52,.24),(.75,-.05),(1,0)]),E([(0,.10),(.32,.25),(.5,.95),(.75,.3),(1,.10)]),t*tau*2,.05)
        r('fl',E([(0,-2),(.46,-30),(1,-2)]),0,0); r('bk',E([(0,4),(.46,30),(1,4)]),0,0)
