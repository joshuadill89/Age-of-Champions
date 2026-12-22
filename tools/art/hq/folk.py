"""Villager with a tool for each job and a load for each resource. Anims: idle<load>, run<load>, hit<tool>."""
from kit import *
import villager,env
from cast import gold,aimto
AIM=((-.52,-.30,.80),(-.60,-.15,.70)); G={}
def grp(key,before): G[key]=[o for o in bpy.data.objects if o not in before]
def build():
    J=villager.build(); J['mir']=bpy.data.objects['mir']; G.clear(); S,T=J['sword'],J['torso']; G['axe']=[bpy.data.objects['axe'],bpy.data.objects['haft']]; wood=mat('gwood','#b9793a'); st=mat('steel','#b9c6da'); snap=lambda: set(bpy.data.objects)
    b=snap(); sculpt('ph',lambda P: cap(P,(0,.24,0),(0,-.52,0),.038,.034),(-.08,-.6,-.08),(.08,.32,.08),wood,S,res=.011)
    def pk(P): y=-P[...,1]; z=P[...,2]; r=np.sqrt((y-.0)**2+z**2); w=np.clip(1-np.abs(z)/.36,0,1); return np.maximum(np.maximum(np.abs(r-.50)-.015-.05*w**.7,np.abs(P[...,0])-.015-.035*w**.7),np.maximum(np.abs(z)-.36,-y))*.7
    sculpt('pkh',pk,(-.08,-.62,-.4),(.08,-.25,.4),st,S,res=.01); grp('pick',b)
    b=snap(); sculpt('hh',lambda P: cap(P,(0,.18,0),(0,-.40,0),.038,.036),(-.08,-.5,-.08),(.08,.28,.08),wood,S,res=.011); sculpt('hhd',lambda P: smin(box(P,(0,-.42,0),(.085,.085,.10),.03),U(cyl(P,(0,-.42,-.15),.105,.055,.03),cyl(P,(0,-.42,.13),.08,.04,.03)),.03),(-.16,-.6,-.25),(.16,-.25,.22),st,S,res=.011); grp('hammer',b)
    b=snap(); sculpt('sk',lambda P: cap(P,(0,.12,0),(0,-.14,0),.038),(-.08,-.2,-.08),(.08,.2,.08),wood,S,res=.011)
    def sic(P): y=-P[...,1]-.40; z=P[...,2]+.0; a=np.arctan2(z,y); r=np.sqrt(y*y+z*z); f=np.clip((a+math.pi)/(math.pi*1.45),0,1); f=np.where(a+math.pi>math.pi*1.45,1.2,f); w=.055*(1-f)**.6+.004; return np.maximum(np.maximum(np.abs(r-.23)-w,np.abs(P[...,0])-.022),(f-1)*.3)*.7
    sculpt('skb',sic,(-.05,-.72,-.32),(.05,-.1,.32),st,S,res=.009); grp('knife',b)
    # loads ride on the right shoulder
    L=J['load']=joint('load',T,(.20,.10,.66)); env.P_.update(bark=mat('bk','#8f5a3a',.8,0,.4,.15,dark='#3c2038',noise=.3),cut=mat('ct','#f2c98a',.8,0,.2,.15,edge=0,dark='#a8693f'),au=mat('auu','#ffcf2b',.22,.45,.45,.8,edge=.8,dark='#b04a12',emit=.06),rock=mat('rk','#a9b1c9',.75,0,.55,.25,edge=.7,dark='#454c80')); sk=mat('sackm','#d9b47a',.9,0,.4,.1,edge=.3,dark='#6b3f34')
    b=snap()
    for x,z in((-.09,0),(.09,0),(0,.15)):
        o=joint('lg',L,(x,.02,z)); o.rotation_euler=rad(90,0,0); env.lathe([(0,-.40),(.095,-.40),(.095,.40),(0,.40)],env.P_['bark'],o,n=18)
        for q in(-1,1): env.lathe([(0,q*.403),(.08,q*.403)][::q],env.P_['cut'],o,n=18)
    sculpt('rp',lambda P: smax(np.abs(smin(cap(P,(-.09,0,0),(.09,0,0),.115),cap(P,(0,0,0),(0,0,.15),.115),.05))-.018,np.abs(P[...,1])-.03,.01),(-.3,-.06,-.2),(.3,.06,.35),mat('vtrim','#ffe6a8'),L,res=.013); grp('wood',b)
    def tray(P): return smax(smin(ell(P,(0,.05,.02),(.23,.25,.20)),ell(P,(0,.05,.18),(.20,.21,.07)),.05),P[...,2]-.19,.02)
    for key,m in(('gold','au'),('stone','rock')):
        b=snap(); sculpt('sa'+key,tray,(-.3,-.3,-.25),(.3,.4,.3),sk,L,res=.016); sculpt('sr'+key,lambda P: np.sqrt((np.sqrt(P[...,0]**2+(P[...,1]-.05)**2)-.20)**2+(P[...,2]-.18)**2)-.04,(-.3,-.25,.1),(.3,.35,.26),sk,L,res=.014)
        for i in range(8): a=i*2.4; q=.16*math.sqrt(i/8); s=.10-.004*i; env.rock(L,(q*math.cos(a),.05+q*math.sin(a),.24+.06*(1-i/8)),(s,s,s),300+i,m,.015)
        grp(key,b)
    b=snap(); sculpt('ham',lambda P: smin(ell(P,(0,-.02,.08),(.17,.24,.17)),cap(P,(0,.15,.08),(0,.30,.08),.08,.05),.08),(-.3,-.35,-.15),(.3,.4,.35),mat('meat','#d9603f',.45,0,.45,.4,dark='#6a1a2c'),L,res=.014); sculpt('bn',lambda P: smin(cap(P,(0,.25,.08),(0,.46,.08),.04),U(sphere(P,(.04,.48,.08),.055),sphere(P,(-.04,.48,.08),.055)),.02),(-.15,.2,-.05),(.15,.6,.2),mat('gbone','#fff3d2',.4,0,.4,.4,dark='#b08a60'),L,res=.012); sculpt('hc',lambda P: smax(np.abs(ell(P,(0,-.02,.08),(.172,.242,.172)))-.012,P[...,1]+.14,.01),(-.25,-.35,-.15),(.25,0,.3),mat('meatc','#f7b8a0',.5,0,.3,.4,edge=0,dark='#a8483f'),L,res=.012); grp('meat',b)
    return J
def show(k):
    for n,os_ in G.items():
        for o in os_: o.hide_render=n!=k
def pose(J,a,t):
    if a.startswith('hit') or a=='attack':
        k=a[3:] or 'axe'; show(k); villager.pose(J,'attack',t); w=max(ease(max(0,1-t/.22)),ease(max(0,(t-.74)/.26)))
        if w>0: aimto(J,'sword',AIM[0],w)
        return
    b='run' if a.startswith('run') else 'idle'; k=a[len(b):]; show(k or 'none'); villager.pose(J,b,t); s=math.sin(t*2*math.pi*(2 if b=='run' else 1)); r=lambda n,*v: setattr(J[n],'rotation_euler',rad(*v))
    if k: r('armR',-150+3*s,-34,0); r('elbR',-62-3*s,0,-14); r('head',J['head'].rotation_euler.x*57.3,-13,J['head'].rotation_euler.z*57.3); J['load'].rotation_euler=rad(4*s-4,10,0); J['load'].location=(.27,.09,.62+.012*s)
