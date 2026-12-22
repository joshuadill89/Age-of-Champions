from kit import *
def build(face=36,boss=False):
    skin=mat('gskin','#7ccf3a',.5,0,.5,.35,sss=.08,edge=.45,dark='#1f6a45'); pink=mat('gpink','#e98a8f',.5,0,.3,.3,dark='#8a2f55')
    leather=mat('gleath','#a4622f',.65,0,.5,.3,dark='#40202a'); dleath=mat('gdl','#5f3a34',.7,0,.5,.3,dark='#25152a'); iron=mat('giron','#8f97b3',.35,.5,.45,.5,edge=.7,dark='#30345c')
    wood=mat('gwood','#b9793a',.7,0,.5,.2,dark='#4a2526',noise=.35,nscale=9); yel=mat('gyel','#ffe23a',.15,0,0,.6,edge=0); blk=mat('gblk','#1b1428',.3,0,0,.6,edge=0); bone=mat('gbone','#fff3d2',.4,0,.4,.4,dark='#b08a60')
    purp=mat('gpur','#9b3fd0',.7,0,.5,.2,dark='#3a1a72'); white=mat('white','#ffffff',.2,0,0,.6,edge=0)
    J={}; R=J['root']=joint('root'); R.rotation_euler=rad(0,0,face); MR=joint('mir',R); MR.scale=(-1,1,1)
    H=J['hips']=joint('hips',MR,(0,0,.40)); T=J['torso']=joint('torso',H,(0,0,.02)); HD=J['head']=joint('head',T,(0,-.10,.44))
    sculpt('belly',lambda P: smin(ell(P,(0,-.02,.16),(.27,.25,.25)),ell(P,(0,.03,.34),(.25,.20,.17)),.10),(-.4,-.4,-.2),(.4,.4,.6),skin,T)
    def vest(P): 
        b=smin(ell(P,(0,-.02,.16),(.29,.27,.265)),ell(P,(0,.03,.34),(.27,.22,.185)),.10); 
        return smax(smax(b,-(np.abs(P[...,0])-.10-.10*np.clip((P[...,2]-.1)/.3,0,1)-(P[...,1]>-.02)*-9*0),.03) if 0 else np.maximum(b,-np.maximum(np.abs(P[...,0])-.11,P[...,1])),.0-P[...,2]-.02,.02)
    sculpt('vest',vest,(-.4,-.4,-.2),(.4,.4,.6),leather,T,res=.014)
    sculpt('belt',lambda P: smax(np.abs(ell(P,(0,-.02,.10),(.29,.275,.28)))-.03,np.abs(P[...,2]-.0)-.05,.03),(-.4,-.4,-.15),(.4,.4,.15),dleath,T)
    sculpt('bck',lambda P: smin(ell(P,(0,-.28,.01),(.075,.04,.07)),cap(P,(0,-.29,-.03),(0,-.29,-.07),.045,.035),.02),(-.15,-.4,-.15),(.15,-.2,.15),bone,T,res=.01)
    for s,n in((-1,'fl'),(1,'bk')):
        j=J[n]=joint(n,T,(0,s*.18,-.03))
        def fl(P,s=s):
            x=np.abs(P[...,0]); z=P[...,2]; w=.19; zig=.20+.045*np.abs(((P[...,0]*9)%1)-.5)*2
            return np.maximum(np.maximum(x-w,np.abs(P[...,1]-s*.04+s*.2*z)-.03),np.maximum(z-.05,-z-zig))*.8
        sculpt('loin'+n,fl,(-.25,-.2,-.3),(.25,.2,.1),dleath,j,res=.013)
    # head: wide wedge, long ears, hooked nose, big grin
    def hd(P):
        d=smin(ell(P,(0,0,.27),(.37,.32,.29)),ell(P,(0,-.10,.12),(.29,.26,.17)),.10)
        d=smin(d,mirror_x(lambda Q: cap(Q,(.045,-.335,.345),(.26,-.215,.475),.045,.035))(P),.04)
        d=smin(d,mirror_x(lambda Q: ell(Q,(.22,-.20,.17),(.11,.11,.09)))(P),.05)     # cheeks
        eye=mirror_x(lambda Q: ell(Q,(.135,-.33,.29),(.10,.10,.08)))(P); d=smax(d,-eye,.03)
        mouth=np.maximum(np.abs(P[...,2]-(.055+1.1*P[...,0]**2))-.06*np.clip(1-(P[...,0]/.21)**2,0,1),np.abs(P[...,0])-.21)
        return smax(d,-np.maximum(mouth,P[...,1]+.24),.02)
    sculpt('ghead',hd,(-.5,-.5,-.15),(.5,.45,.7),skin,HD,res=.014)
    sculpt('mouthin',lambda P: ell(P,(0,-.10,.10),(.26,.215,.13)),(-.35,-.4,-.1),(.35,.2,.3),blk,HD)
    sculpt('teeth',lambda P: U(*[cap(P,(x,-.30+.5*x*x,.105+1.1*x*x),(x,-.31+.5*x*x,.055+1.1*x*x),.024,.008) for x in(-.09,-.045,0,.045,.09)]),(-.2,-.4,-.05),(.2,-.2,.25),bone,HD,res=.009)
    sculpt('nose',lambda P: smin(smin(cap(P,(0,-.30,.27),(0,-.45,.20),.05,.07),ell(P,(0,-.48,.175),(.068,.068,.062)),.05),mirror_x(lambda Q: sphere(Q,(.058,-.41,.185),.038))(P),.03),(-.2,-.65,0),(.2,-.2,.4),skin,HD,res=.011)
    for s in(-1,1):
        sculpt(f'ey{s}',lambda P: ell(P,(s*.14,-.262,.285),(.102,.078,.095)),(-.3,-.45,.15),(.3,-.1,.45),yel,HD,res=.009)
        sculpt(f'ep{s}',lambda P: ell(P,(s*.115,-.332,.272),(.034,.02,.046)),(-.2,-.4,.2),(.2,-.25,.4),blk,HD,res=.007)
        sculpt(f'eg{s}',lambda P: sphere(P,(s*.115-.014,-.35,.292),.013),(-.2,-.4,.2),(.2,-.25,.4),white,HD,res=.005)
        sculpt(f'lid{s}',lambda P: smax(ell(P,(s*.135,-.25,.295),(.112,.088,.095)),-(P[...,2]-.345-.75*(np.abs(P[...,0])-.12)),.01),(-.3,-.45,.2),(.3,-.1,.5),skin,HD,res=.01)
        sculpt(f'tusk{s}',lambda P: cap(P,(s*.12,-.315,.045),(s*.135,-.345,.135),.034,.012),(-.25,-.45,-.05),(.25,-.2,.25),bone,HD,res=.009)
        e=J['ear'+('L' if s<0 else 'R')]=joint(f'ear{s}',HD,(s*.31,.02,.28))
        def ear(P): 
            q=P*V(s,1,1); d=smin(cap(q,(0,0,0),(.24,.05,.10),.12,.09),cap(q,(.24,.05,.10),(.50,.12,.24),.09,.018),.05)
            d=np.maximum(d,np.abs(P[...,1]-.22*q[...,0])-.05); return smax(d,-(smin(cap(q,(.04,-.05,.0),(.24,0,.10),.07,.055),cap(q,(.24,0,.10),(.42,.04,.20),.055,.008),.04)),.015)
        sculpt(f'er{s}',ear,(-.6,-.2,-.2),(.6,.3,.4),skin,e,res=.013)
        sculpt(f'eri{s}',lambda P: np.maximum(smin(cap(P*V(s,1,1),(.04,.0,.0),(.24,.05,.10),.075,.06),cap(P*V(s,1,1),(.24,.05,.10),(.44,.1,.21),.06,.012),.04),np.abs(P[...,1]-.22*s*P[...,0])-.03),(-.6,-.2,-.2),(.6,.3,.4),pink,e,res=.013)
    sculpt('ring',lambda P: torus(P,(.36,.07,.075),.05,.016,axis=1),(.25,-.05,-.05),(.5,.2,.2),mat('gold','#ffc02e',.28,.55,.4,.6,edge=.6,dark='#8a3d10'),J['earR'],res=.008)
    # topknot
    p=HD; loc=(0,.06,.53); J['pl']=[]
    for i in range(4):
        j=joint(f'tk{i}',p,loc); J['pl'].append(j); r_=[.085,.10,.085,.055][i]
        sculpt(f'tkm{i}',lambda P,r_=r_: smin(ell(P,(0,0,.03),(r_,r_,r_*1.1)),cap(P,(0,.02,.03),(0,.09,-.05),r_*.6,.02),.04),(-.2,-.2,-.2),(.2,.25,.2),purp,j,res=.013); p=j; loc=(0,.055,.085-.03*i)
    sculpt('tkb',lambda P: torus(P,(0,.06,.54),.07,.03),(-.15,-.1,.45),(.15,.2,.62),bone,HD,res=.01)
    for s,n in((-1,'L'),(1,'R')):
        j=J['leg'+n]=joint('leg'+n,H,(s*.15,0,0)); sculpt('th'+n,lambda P: cap(P,(0,0,0),(s*.03,-.02,-.16),.105,.085),(-.2,-.2,-.35),(.25,.2,.2),skin,j)
        k=J['knee'+n]=joint('knee'+n,j,(s*.03,-.02,-.16)); 
        sculpt('sh'+n,lambda P: cap(P,(0,0,0),(0,.02,-.15),.085,.075),(-.2,-.2,-.3),(.2,.2,.15),skin,k)
        sculpt('wrap'+n,lambda P: U(torus(P,(0,.015,-.10),.078,.022),torus(P,(0,.018,-.14),.078,.022)),(-.2,-.2,-.25),(.2,.2,0),bone,k,res=.012)
        def ft(P): 
            d=smin(ell(P,(0,-.08,-.19),(.10,.17,.065)),cap(P,(0,.02,-.12),(0,.02,-.18),.075),.05)
            for x in(-.065,0,.065): d=smin(d,ell(P,(x,-.23,-.195),(.04,.055,.042)),.02)
            return smax(d,-.236-P[...,2],.015)
        sculpt('ft'+n,ft,(-.2,-.35,-.28),(.2,.2,0),skin,k,res=.012)
        a=J['arm'+n]=joint('arm'+n,T,(s*.27,.02,.36))
        sculpt('ua'+n,lambda P: smin(sphere(P,(0,0,0),.115),cap(P,(0,0,0),(s*.05,0,-.20),.09,.075),.04),(-.25,-.2,-.35),(.25,.2,.2),skin,a)
        if n=='R': 
            sculpt('pad',lambda P: smax(ell(P,(s*.02,0,.03),(.185,.18,.15)),-.05-P[...,2],.02),(-.25,-.25,-.1),(.3,.25,.25),iron,a)
            sculpt('spk',lambda P: U(*[cap(P,(x,y,.12),(x*1.8+.02,y*1.8,.26),.04,.008) for x,y in((0,0),(.10,-.07),(.10,.07))]),(-.25,-.25,0),(.35,.25,.35),bone,a,res=.011)
        f=J['elb'+n]=joint('elb'+n,a,(s*.05,0,-.20)); sculpt('fa'+n,lambda P: cap(P,(0,0,0),(0,0,-.17),.075,.095),(-.2,-.2,-.35),(.2,.2,.15),skin,f)
        sculpt('br'+n,lambda P: cyl(P,(0,0,-.13),.11,.05,.03),(-.2,-.2,-.25),(.2,.2,0),dleath,f)
        sculpt('hd'+n,lambda P: smin(sell(P,(0,0,-.26),(.115,.12,.105),2.4),cap(P,(-s*.08,-.05,-.23),(-s*.08,-.10,-.28),.042),.03),(-.2,-.25,-.42),(.2,.2,-.1),skin,f)
        J['hand'+n]=joint('hand'+n,f,(0,0,-.26))
    S=J['sword']=joint('sword',J['handR'])
    def club(P):
        y=-P[...,1]; rr=np.interp(y,[-.2,-.12,.1,.35,.62,.78],[.05,.042,.045,.085,.135,.12]).astype(np.float32); d=np.sqrt(P[...,0]**2+P[...,2]**2)-rr*(1+.05*np.sin(np.arctan2(P[...,2],P[...,0])*5+y*6)); return smax(d,np.maximum(y-.78,-.2-y),.06)*.8
    sculpt('club',club,(-.2,-.85,-.2),(.2,.25,.2),wood,S,res=.013)
    sculpt('cb',lambda P: U(cyl(P,(0,-.42,0),.112,.03,.015,1),cyl(P,(0,-.66,0),.148,.032,.015,1)),(-.2,-.75,-.2),(.2,-.3,.2),iron,S,res=.012)
    sp=[(math.cos(a),math.sin(a),y) for y,o in((-.54,0),(-.70,.5)) for a in [o+i*2*math.pi/5 for i in range(5)]]
    sculpt('cs',lambda P: U(*[cap(P,(x*.10,y,z*.10),(x*.235,y,z*.235),.038,.006) for x,z,y in sp]),(-.27,-.8,-.27),(.27,-.45,.27),iron,S,res=.012)
    sculpt('gwrap',lambda P: cyl(P,(0,-.0,0),.055,.11,.02,1),(-.1,-.15,-.1),(.1,.15,.1),dleath,S,res=.01)
    return J
def pose(J,anim,t):
    tau=2*math.pi; r=lambda n,*a: setattr(J[n],'rotation_euler',rad(*a))
    def tk(b,w,ph):
        for i,j in enumerate(J['pl']): j.rotation_euler=rad(b+w*math.sin(ph-i*.8),0,w*.5*math.sin(ph-i))
    J['root'].location=(0,0,0); J['root'].scale=(1,1,1)
    if anim=='idle':
        s=math.sin(t*tau); c=math.sin(t*tau-1)
        J['hips'].location=(.02*s,0,.40-.018*abs(s)); r('hips',4,2*s,-10); r('torso',14+2*c,0,0); r('head',-14+3*c,4*s,10+5*math.sin(t*tau-.6))
        r('earL',0,8*c,-8); r('earR',0,-8*c,8); r('legL',-10,-8,0); r('kneeL',10,0,0); r('legR',4,8,14); r('kneeR',8,0,0)
        r('armR',-20-3*c,-30,0); r('elbR',-62-5*c,0,-24); r('sword',4+4*s,0,62); r('armL',-6+4*c,26,0); r('elbL',-48,0,14)
        tk(-8,8,t*tau); r('fl',2*s,0,0); r('bk',3,0,0)
    elif anim=='run':
        p=t*tau; s=math.sin(p); b=abs(math.cos(p))
        J['hips'].location=(.03*s,0,.38+.11*b); r('hips',10,5*s,-12*s); r('torso',18,0,20*s); r('head',-26+5*math.cos(2*p-.6),0,-10*s); J['root'].scale=(1-.03*b,1-.03*b,.97+.06*b)
        ef=24*math.sin(2*p-1); r('earL',0,ef,-26); r('earR',0,-ef,26)
        for n,q in(('L',p),('R',p+math.pi)): r('leg'+n,-52*math.sin(q)-4,0,0); r('knee'+n,10+60*max(0,math.cos(q)),0,0)
        r('armR',34*s-34,-34,0); r('elbR',-66,0,-14); r('sword',-6+10*math.sin(2*p),0,60); r('armL',-44*s-6,34,0); r('elbL',-54,0,10)
        tk(24,14,2*p); r('fl',-24-14*b,0,0); r('bk',28+14*b,0,0)
    elif anim=='attack':
        E=lambda ks: keys(t,ks)
        J['root'].location=J['root'].rotation_euler.to_matrix()@Vector((0,E([(0,0),(.34,.12),(.48,-.24),(.64,-.24),(1,0)]),E([(0,0),(.30,0),(.40,.18),(.48,0),(1,0)])))
        q=E([(0,1),(.28,.90),(.40,1.08),(.50,.90),(.68,1)]); J['root'].scale=(1+(1-q)*.6,1+(1-q)*.6,q)
        J['hips'].location=(0,0,.40); tw=E([(0,0),(.34,34),(.48,-22),(.62,-26),(1,0)]); ln=E([(0,14),(.34,-10),(.48,40),(.64,38),(1,14)])
        r('hips',4,0,-10+tw*.4); r('torso',ln,0,tw*.6); r('head',-ln,0,10-tw*.7)
        ea=keys(t,[(0,0),(.34,-20),(.46,36),(.6,-18),(.8,6),(1,0)]); r('earL',0,ea,-8); r('earR',0,-ea,8)
        r('legL',E([(0,-10),(.34,6),(.48,-44),(.64,-44),(1,-10)]),-8,0); r('kneeL',E([(0,10),(.48,38),(.64,38),(1,10)]),0,0)
        r('legR',E([(0,4),(.34,-14),(.48,36),(.64,36),(1,4)]),8,14); r('kneeR',E([(0,8),(.34,24),(.48,10),(1,8)]),0,0)
        r('armR',E([(0,-20),(.34,-178),(.48,-66),(.64,-58),(1,-20)]),E([(0,-30),(.34,-16),(.48,0),(1,-30)]),0); r('elbR',E([(0,-62),(.34,-58),(.48,-6),(.64,-10),(1,-62)]),0,E([(0,-24),(.34,0),(.64,0),(1,-24)]))
        r('sword',E([(0,4),(.34,-34),(.48,32),(.64,34),(1,4)]),0,E([(0,62),(.34,10),(.64,0),(1,62)]))
        r('armL',E([(0,-6),(.34,-70),(.48,50),(.64,46),(1,-6)]),30,0); r('elbL',-48,0,14)
        lag=keys(t,[(0,-8),(.34,26),(.48,-40),(.62,28),(.8,-14),(1,-8)])
        for j in J['pl']: j.rotation_euler=rad(lag*.7,0,0)
        r('fl',E([(0,0),(.48,-34),(1,0)]),0,0); r('bk',E([(0,3),(.48,34),(1,3)]),0,0)
