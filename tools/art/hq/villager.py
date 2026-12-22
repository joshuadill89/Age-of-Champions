from kit import *
def build(face=36):
    skin=mat('vskin','#f8bf92',.5,0,.35,.35,sss=.15,dark='#a5503f'); cheek=mat('vck','#f2917a',.55,0,.2,.3,dark='#a5503f'); hood=mat('vhood','#a56a3c',.8,0,.5,.15,dark='#48233a',noise=.18,nscale=5)
    tun=mat('vtun','#2f9fd8',.75,0,.5,.2,dark='#1b3a86'); trim=mat('vtrim','#ffe6a8',.7,0,.4,.2,dark='#a86a45'); pants=mat('vp','#7a5a4c',.8,0,.5,.2,dark='#33203a'); boot=mat('vb','#6d3b2a',.55,0,.5,.35,dark='#2a1426')
    hair=mat('vh','#e07a2a',.6,0,.5,.3,dark='#7a2a1a'); white=mat('white','#ffffff',.2,0,0,.6,edge=0); blk=mat('pupil','#1d1a2e',.15,0,0,.7,edge=0); steel=mat('steel','#b9c6da',.28,.55,.45,.6,edge=.6,dark='#3b4470'); wood=mat('gwood','#b9793a',.7,0,.5,.2,dark='#4a2526',noise=.35,nscale=9)
    J={}; R=J['root']=joint('root'); R.rotation_euler=rad(0,0,face); MR=joint('mir',R); MR.scale=(-1,1,1); H=J['hips']=joint('hips',MR,(0,0,.42)); T=J['torso']=joint('torso',H,(0,0,.02)); HD=J['head']=joint('head',T,(0,-.02,.46))
    body=lambda P,g=0: smin(ell(P,(0,-.02,.17),(.27+g,.25+g,.25+g)),ell(P,(0,0,.36),(.22+g,.19+g,.16+g)),.10)
    sculpt('tun',lambda P: smin(body(P),smax(smax(np.sqrt(P[...,0]**2+P[...,1]**2)-(.27-.25*P[...,2]),P[...,2]-.12,.03),-.15-P[...,2],.03),.05),(-.45,-.45,-.25),(.45,.45,.6),tun,T)
    sculpt('hem',lambda P: torus(P,(0,0,-.13),.295,.032),(-.4,-.4,-.2),(.4,.4,0),trim,T,res=.014)
    sculpt('vbelt',lambda P: smax(np.abs(body(P,.012))-.028,np.abs(P[...,2]-.06)-.045,.02),(-.4,-.4,-.05),(.4,.4,.2),boot,T,res=.014)
    sculpt('vbk',lambda P: smax(box(P,(0,-.275,.06),(.06,.03,.055),.02),-box(P,(0,-.30,.06),(.028,.05,.025),.005),.008),(-.12,-.35,-.05),(.12,-.2,.15),mat('gold','#ffc02e',.28,.55,.4,.6,edge=.6,dark='#8a3d10'),T,res=.009)
    sculpt('pouch',lambda P: smin(ell(P,(.27,-.10,-.0),(.075,.085,.095)),ell(P,(.28,-.12,.05),(.075,.085,.045)),.01),(.1,-.3,-.2),(.45,.1,.15),boot,T,res=.013)
    # hood + shoulder mantle
    sculpt('mantle',lambda P: smax(smax(np.abs(ell(P,(0,0,.28),(.345,.30,.27)))-.03,.27-P[...,2]-.04*np.abs(np.sin(np.arctan2(P[...,1],P[...,0])*4)),.02),P[...,2]-.60,.02),(-.45,-.4,.1),(.45,.4,.7),hood,T,res=.015)
    fc=lambda P: ell(P,(0,-.34,.265),(.245,.30,.245))
    def hd(P):
        d=smin(ell(P,(0,.02,.30),(.375,.36,.36)),cap(P,(0,.16,.52),(0,.42,.50),.20,.05),.12); d=smin(d,cyl(P,(0,.02,.03),.26,.08,.05),.08); return smax(d,-fc(P),.035)
    sculpt('hood',hd,(-.5,-.5,-.15),(.5,.6,.85),hood,HD,res=.015)
    sculpt('hoodrim',lambda P: smax(np.abs(fc(P)-.006)-.036,np.abs(ell(P,(0,.02,.30),(.375,.36,.36)))-.035,.025),(-.4,-.5,-.05),(.4,.1,.65),trim,HD,res=.012)
    sculpt('vface',lambda P: smin(smin(ell(P,(0,-.055,.28),(.30,.275,.28)),ell(P,(0,-.13,.12),(.17,.15,.10)),.06),ell(P,(0,-.355,.225),(.075,.075,.065)),.025),(-.4,-.5,-.1),(.4,.3,.6),skin,HD,res=.014)
    sculpt('ck',mirror_x(lambda P: ell(P,(.165,-.27,.185),(.07,.045,.05))),(-.3,-.4,.05),(.3,-.2,.3),cheek,HD,res=.011)
    for s in(-1,1):
        sculpt(f've{s}',lambda P: ell(P,(s*.105,-.300,.315),(.066,.045,.085)),(-.25,-.4,.15),(.25,-.2,.45),white,HD,res=.009)
        sculpt(f'vp{s}',lambda P: ell(P,(s*.095,-.337,.31),(.036,.02,.052)),(-.25,-.4,.2),(.25,-.2,.45),blk,HD,res=.007)
        sculpt(f'vg{s}',lambda P: sphere(P,(s*.095-.015,-.355,.332),.014),(-.25,-.4,.2),(.25,-.2,.45),white,HD,res=.005)
        sculpt(f'vbw{s}',lambda P: smin(cap(P,(s*.045,-.33,.425),(s*.11,-.325,.445),.024),cap(P,(s*.11,-.325,.445),(s*.17,-.285,.415),.024,.014),.02),(-.3,-.45,.3),(.3,-.2,.55),hair,HD,res=.009)
    sculpt('beard',lambda P: smax(smin(ell(P,(0,-.17,.075),(.225,.17,.12)),mirror_x(lambda Q: cap(Q,(.02,-.335,.155),(.15,-.30,.135),.05,.03))(P),.05),-ell(P,(0,-.34,.115),(.06,.05,.018)),.01),(-.35,-.45,-.1),(.35,.1,.3),hair,HD,res=.012)
    sculpt('fringe',lambda P: U(*[cap(P,(x,-.27,.52),(x*1.3+.03,-.315,.455),.045,.012) for x in(-.09,-.02,.05,.11)]),(-.25,-.4,.35),(.25,-.1,.6),hair,HD,res=.011)
    for s,n in((-1,'L'),(1,'R')):
        j=J['leg'+n]=joint('leg'+n,H,(s*.13,0,0)); sculpt('vt'+n,lambda P: cap(P,(0,0,0),(0,0,-.18),.115,.10),(-.2,-.2,-.35),(.2,.2,.2),pants,j); k=J['knee'+n]=joint('knee'+n,j,(0,0,-.18))
        sculpt('vbt'+n,lambda P: smax(smin(cap(P,(0,.01,-.03),(0,.01,-.14),.105,.10),ell(P,(0,-.07,-.18),(.115,.18,.095)),.06),-.236-P[...,2],.02),(-.2,-.35,-.28),(.2,.2,.15),boot,k,res=.015)
        sculpt('vct'+n,lambda P: torus(P,(0,.01,-.03),.105,.032),(-.2,-.2,-.1),(.2,.2,.05),trim,k,res=.014)
        a=J['arm'+n]=joint('arm'+n,T,(s*.25,0,.36)); sculpt('vua'+n,lambda P: smin(sphere(P,(0,0,0),.115),cap(P,(0,0,0),(s*.05,0,-.17),.10,.10),.04),(-.25,-.2,-.35),(.25,.2,.2),tun,a)
        f=J['elb'+n]=joint('elb'+n,a,(s*.05,0,-.17)); sculpt('vfa'+n,lambda P: cap(P,(0,0,0),(0,0,-.14),.075,.08),(-.2,-.2,-.3),(.2,.2,.15),skin,f)
        sculpt('vcf'+n,lambda P: torus(P,(0,0,-.02),.09,.038),(-.2,-.2,-.12),(.2,.2,.08),trim,f,res=.014)
        sculpt('vh'+n,lambda P: smin(sell(P,(0,0,-.215),(.10,.105,.095),2.4),cap(P,(-s*.07,-.045,-.19),(-s*.07,-.09,-.235),.037),.03),(-.2,-.2,-.35),(.2,.2,-.08),skin,f,res=.014); J['hand'+n]=joint('hand'+n,f,(0,0,-.215))
    S=J['sword']=joint('sword',J['handR'])
    sculpt('haft',lambda P: cap(P,(0,.24,0),(0,-.50,0),.038,.034),(-.08,-.6,-.08),(.08,.32,.08),wood,S,res=.011)
    def axe(P):
        y=-P[...,1]-.42; z=-P[...,2]; h=np.interp(z,[-.08,.05,.30],[.075,.07,.20]).astype(np.float32); yy=y-.04*np.clip(z/.3,0,1); th=np.interp(z,[-.08,.05,.31],[.06,.055,.006]).astype(np.float32)
        return np.maximum(np.maximum(np.abs(yy)-h,np.abs(P[...,0])-th),np.maximum(-.09-z,z-.30+ .9*yy*yy))*.6
    sculpt('axe',axe,(-.1,-.75,-.36),(.1,-.15,.15),steel,S,res=.009,smooth=3)
    J['pl']=[]; return J
def pose(J,anim,t):
    tau=2*math.pi; r=lambda n,*a: setattr(J[n],'rotation_euler',rad(*a)); J['root'].location=(0,0,0); J['root'].scale=(1,1,1)
    if anim=='idle':
        s=math.sin(t*tau); c=math.sin(t*tau-.9); J['hips'].location=(0,0,.42-.012*s); r('hips',0,0,-8); r('torso',2+1.5*s,0,0); r('head',-2+2*c,3*s,8+5*math.sin(t*tau-.5))
        r('legL',-3,-6,0); r('kneeL',3,0,0); r('legR',4,6,14); r('kneeR',2,0,0); r('armR',-16-2*c,-24,0); r('elbR',-76,0,-16); r('sword',-6+3*s,0,58); r('armL',4+3*c,24,0); r('elbL',-28,0,10)
    elif anim=='run':
        p=t*tau; s=math.sin(p); b=abs(math.cos(p)); J['hips'].location=(0,0,.40+.09*b); r('hips',10,3*s,-10*s); r('torso',6,0,16*s); r('head',-12+4*math.cos(2*p-.6),0,-6*s); J['root'].scale=(1-.02*b,1-.02*b,.98+.05*b)
        for n,q in(('L',p),('R',p+math.pi)): r('leg'+n,-46*math.sin(q)-4,0,0); r('knee'+n,10+54*max(0,math.cos(q)),0,0)
        r('armR',30*s-14,-22,0); r('elbR',-76,0,-10); r('sword',-10+8*math.sin(2*p),0,56); r('armL',-42*s-4,18,0); r('elbL',-62,0,8)
    elif anim=='attack':
        E=lambda ks: keys(t,ks); q=E([(0,1),(.36,1.04),(.52,.92),(.66,1)]); J['root'].scale=(1+(1-q)*.5,1+(1-q)*.5,q)
        tw=E([(0,6),(.38,46),(.52,-28),(.64,-26),(1,6)]); ln=E([(0,6),(.38,-8),(.52,26),(.64,24),(1,6)]); J['hips'].location=(0,0,E([(0,.41),(.38,.42),(.52,.36),(.64,.37),(1,.41)]))
        r('hips',ln*.3,0,tw*.4); r('torso',ln,0,tw*.6); r('head',-ln*.7,0,-tw*.8); r('legL',-22,-8,0); r('kneeL',E([(0,20),(.52,32),(1,20)]),0,0); r('legR',18,8,10); r('kneeR',8,0,0)
        r('armR',E([(0,-30),(.38,-150),(.52,-70),(.64,-62),(1,-30)]),E([(0,-16),(.38,-30),(.52,6),(1,-16)]),0); r('elbR',E([(0,-60),(.38,-66),(.52,-10),(.64,-14),(1,-60)]),0,0); r('sword',E([(0,-10),(.38,-30),(.52,28),(.64,30),(1,-10)]),0,0)
        r('armL',E([(0,-40),(.38,-110),(.52,-60),(.64,-56),(1,-40)]),E([(0,-8),(.38,-20),(1,-8)]),0); r('elbL',-60,0,30)
