"""Dilligent Studios mascot: a pickle that drops in, then gives a thumbs up.  pickle_logo.py <outdir> <samples> <threads> <size> <fps> frames...|all"""
import sys,random; from kit import *
DUR=2.5
def tube(name,m,r,parent=None):
    c=bpy.data.curves.new(name,'CURVE'); c.dimensions='3D'; c.bevel_depth=r; c.bevel_resolution=5; c.use_fill_caps=True; c.resolution_u=16; c.materials.append(m)
    s=c.splines.new('BEZIER'); s.bezier_points.add(1); return link(bpy.data.objects.new(name,c),parent)
def bend(o,a,mid,b):  # a quadratic arc from a to b pulled towards mid
    a,mid,b=Vector(a),Vector(mid),Vector(b); p=o.data.splines[0].bezier_points
    for q in p: q.handle_left_type=q.handle_right_type='FREE'
    p[0].co=a; p[0].handle_right=a+(mid-a)*.67; p[0].handle_left=a; p[1].co=b; p[1].handle_left=b+(mid-b)*.67; p[1].handle_right=b
def build():
    J={}; G=mat('pick','#74ad2b',.36,0,.45,.5,dark='#1c5a2e',edge=.45,noise=.28,nscale=3.2); LG=mat('limb','#5aa328',.45,0,.3,.4,dark='#1c5a2e'); W=mat('wht','#ffffff',.45,0,.25,.4,dark='#8fa3cf'); K=mat('blk','#1d1a2b',.25,0,0,.6,edge=0)
    red=mat('shoe','#e8402f',.4,0,.3,.5,dark='#7a1030'); mouth=mat('mth','#6b1226',.6,0,0,.2,edge=0); tong=mat('tng','#ff6f7d',.5,0,.2,.3,edge=0); chk=mat('chk','#a6dc55',.5,0,0,.3,edge=0); stem=mat('stm','#8a9a35',.6,0,.3,.2,dark='#3d4a1c')
    R=J['root']=joint('root'); B=J['body']=joint('body',R,(0,0,.52))
    rd=random.Random(11); bumps=[]
    while len(bumps)<54:
        a=rd.uniform(-math.pi,math.pi); z=rd.uniform(.16,1.62); r=.47*math.sqrt(max(0,1-max(0,(z-1.24)/.47,(.47-z)/.47)**2)); p=(math.sin(a)*r,-math.cos(a)*r,z)
        if abs(a)<.95 and .58<z<1.46: continue
        if all((Vector(p)-Vector(q)).length>.17 for q in bumps): bumps.append(p)
    def off(z): return .15*((z-.8)/.8)**2
    def core(P): Q=P.copy(); Q[...,0]=P[...,0]-off(P[...,2]); return Q
    def base(P): Q=core(P); return cap(Q,(0,0,.46),(0,0,1.24),.485,.445)
    def body(P):
        Q=core(P); d=base(P)
        for b in bumps: d=smin(d,sphere(Q,(b[0]*1.01,b[1]*1.01,b[2]),.052),.055)
        return d
    sculpt('body',body,(-.62,-.62,-.08),(.75,.62,1.82),G,B,res=.016)
    sculpt('stem',lambda P: smin(cap(core(P),(0,0,1.64),(.02,0,1.76),.075,.05),cap(core(P),(.02,0,1.76),(.10,0,1.84),.05,.055),.03),(-.2,-.2,1.55),(.45,.2,1.95),stem,B,res=.012)
    def shell(P,lift,shape,th=.012): return smax(np.abs(base(P)-lift)-th,np.maximum(shape,P[...,1]),.006)
    def half(P,g=0): x,z=P[...,0],P[...,2]; return smax((np.sqrt((x/.235)**2+((z-.88)/.235)**2)-1)*.2-g,z-.86-.16*x*x-g,.03)
    lo,hi=(-.36,-.6,.55),(.36,0,.98)
    sculpt('lip',lambda P: shell(P,.004,half(P,.018)),lo,hi,mat('lip','#2f7a2c',.5,0,0,.3,edge=0),B,res=.009); sculpt('mouth',lambda P: shell(P,.012,half(P)),lo,hi,mouth,B,res=.009)
    sculpt('teeth',lambda P: shell(P,.022,smax(half(P,-.012),.80-P[...,2],.015)),lo,hi,W,B,res=.008); sculpt('tong',lambda P: shell(P,.020,smax(half(P,-.014),np.sqrt((P[...,0]-.02)**2+((P[...,2]-.64)*1.1)**2)-.115,.01)),lo,hi,tong,B,res=.008)
    for s,n in((-1,'L'),(1,'R')):
        E=J['eye'+n]=joint('eye'+n,B,(s*.165,-.40,1.13)); sculpt('ew'+n,lambda P: ell(P,(0,0,0),(.155,.095,.195)),(-.2,-.15,-.25),(.2,.15,.25),W,E,res=.012)
        U_=J['pup'+n]=joint('pup'+n,E); sculpt('pu'+n,lambda P: ell(P,(-s*.025,-.045,-.01),(.082,.062,.115)),(-.15,-.15,-.2),(.15,.1,.2),K,U_,res=.01); sculpt('hl'+n,lambda P: U(ell(P,(-s*.025+.03,-.098,.045),(.028,.018,.036)),ell(P,(-s*.025-.03,-.10,-.055),(.014,.012,.017))),(-.12,-.16,-.12),(.12,-.05,.12),mat('hl','#ffffff',.2,emit=.9,grad=0,edge=0),U_,res=.006)
        c=J['shut'+n]=joint('shut'+n,B,(s*.165,-.45,1.10)); sculpt('sh'+n,lambda P: U(cap(P,(-.13,.02,-.03),(-.06,-.02,.045),.026),cap(P,(-.06,-.02,.045),(.06,-.02,.045),.026),cap(P,(.06,-.02,.045),(.13,.02,-.03),.026)),(-.2,-.1,-.1),(.2,.1,.12),K,c,res=.009)
        b=J['brow'+n]=joint('brow'+n,B,(s*.18,-.42,1.40)); sculpt('br'+n,lambda P: np.sqrt((np.sqrt(P[...,0]**2+(P[...,2]+.17)**2)-.19)**2*.55+(P[...,1]+.01)**2+np.maximum(np.abs(P[...,0])-.085,0)**2*1.0)-.036,(-.18,-.1,-.12),(.18,.1,.12),mat('brow','#1f5a26',.6),b,res=.01)
        sculpt('ck'+n,lambda P: shell(P,.006,np.sqrt((P[...,0]-s*.315)**2+((P[...,2]-.90)*1.25)**2)-.062),(-.45,-.55,.8),(.45,0,1.0),chk,B,res=.009)
    # hands: a fist with the thumb up (R, viewer's right) and a plain fist for the hip (L)
    def fist(P,th):
        d=sell(P,(0,0,0),(.155,.125,.15),2.8)
        for i in range(4): d=smin(d,cap(P,(-.085,-.105,.095-i*.066),(.075,-.12,.095-i*.066),.041),.012)
        if th: d=smin(d,smin(cap(P,(.03,-.03,.10),(.035,-.03,.24),.07,.066),cap(P,(.035,-.03,.24),(.01,-.03,.33),.066,.07),.03),.03)
        return d
    H=J['handR']=joint('handR',R); sculpt('fR',lambda P: fist(P,1),(-.25,-.25,-.25),(.25,.25,.45),W,H,res=.0105); sculpt('cR',lambda P: torus(P,(0,0,0),.085,.045,2),(-.16,-.16,-.06),(.16,.16,.06),W,H,res=.011,loc=(0,.01,-.165))
    H=J['handL']=joint('handL',R); sculpt('fL',lambda P: fist(P,0),(-.25,-.25,-.25),(.25,.25,.25),W,H,res=.0105); sculpt('cL',lambda P: torus(P,(0,0,0),.085,.045,2),(-.16,-.16,-.06),(.16,.16,.06),W,H,res=.011,loc=(0,.01,.165))
    for n in 'LR':
        F=J['foot'+n]=joint('foot'+n,R); sculpt('sh_'+n,lambda P: smax(smin(ell(P,(0,-.10,.09),(.145,.22,.13)),ell(P,(0,.05,.14),(.115,.13,.14)),.05),.045-P[...,2],.02),(-.2,-.36,0),(.2,.25,.32),red,F,res=.012); sculpt('so_'+n,lambda P: smax(ell(P,(0,-.06,.035),(.165,.275,.12)),np.abs(P[...,2]-.035)-.032,.015),(-.22,-.4,-.02),(.22,.28,.1),W,F,res=.012)
        sculpt('sk_'+n,lambda P: torus(P,(0,.05,.27),.075,.035,2),(-.15,-.1,.2),(.15,.2,.34),W,F,res=.011)
        J['arm'+n]=tube('arm'+n,LG,.062); J['leg'+n]=tube('leg'+n,LG,.072)
    return J
back=lambda t:1+2.2*(t-1)**3+1.2*(t-1)**2 if t<1 else 1  # overshoot
def pose(J,t):
    E=lambda *k: keys(t,list(k)); lin=lambda x:x
    # drop in, squash, small hop, settle, wind up, thumbs up, hold
    z=keys(t,[(0,2.9),(.30,0)],lambda u:u*u) if t<.30 else E((.30,0),(.42,0),(.60,.34),(.78,0),(3,0)) if t<.78 else 0
    sq=E((0,1.16),(.27,1.14),(.36,.66),(.46,1.10),(.60,1.05),(.77,1.03),(.86,.84),(.98,1.04),(1.10,1.0),(1.22,.90),(1.36,1.08),(1.50,.98),(1.62,1.0)); hold=max(0,t-1.6); sq+=.012*math.sin(hold*7)
    lean=E((.8,0),(1.18,-9),(1.38,7),(1.55,4),(3,4)); tw=E((.8,0),(1.2,16),(1.38,-10),(1.6,-6)); J['root'].location=(0,0,0); w=1/math.sqrt(sq)
    B=J['body']; B.location=(0,0,.52*min(1,.35+.65*sq)); B.scale=(w,w,sq); B.rotation_euler=rad(0,lean,tw)
    bpy.context.view_layer.update(); M=B.matrix_local
    air=E((0,1),(.28,1),(.36,0),(.44,0),(.58,.8),(.78,0))
    for n,s in(('L',-1),('R',1)):
        F=J['foot'+n]; F.location=(s*(.23+.10*air),-.02,-.02*air); F.rotation_euler=rad(-18*air,0,s*(16+12*air)); a=M@Vector((s*.21,0,.10)); b=F.location+Vector((0,.05,.24)); bend(J['leg'+n],a,((a.x+b.x)/2+s*.10,-.10,(a.z+b.z)/2),b); J['leg'+n].parent=J['root']; J['arm'+n].parent=J['root']
    shR=M@Vector((.43,-.05,.86)); shL=M@Vector((-.43,-.05,.80))
    up=E((0,1),(.28,1),(.40,0),(.60,.7),(.82,0)); idleR=Vector((.80,-.10,.95+.95*up)); wind=Vector((.72,.12,.72)); thumb=Vector((.98,-.55,1.62))
    a=E((.88,0),(1.16,1)); hR=idleR.lerp(wind,a)
    if t>1.18: hR=wind.lerp(thumb,back(min(1,(t-1.18)/.26))); hR.z+=.02*math.sin(hold*7)
    H=J['handR']; H.location=hR; k=back(min(1,max(0,(t-1.18)/.26))); H.scale=(1,)*3 if t<1.18 else (1+.22*k,)*3; H.rotation_euler=rad(-10*k,E((0,40),(.4,70),(1.16,80),(1.36,-6),(1.5,8),(1.7,4)),E((1.1,-40),(1.36,-12)))
    H.rotation_euler.y*=1; bend(J['armR'],shR,(max(shR.x,hR.x)+.16,-.05,min(shR.z,hR.z)-.06),hR+(H.rotation_euler.to_matrix()@Vector((0,.01,-.17)))*H.scale[0])
    hipL=M@Vector((-.56,-.20,.42)); hL=Vector((-.82,-.10,.95+.95*up)).lerp(hipL,E((.85,0),(1.15,1))); H=J['handL']; H.location=hL; H.rotation_euler=rad(0,E((0,140),(.4,70),(.85,60),(1.15,58)),20); bend(J['armL'],shL,(min(shL.x,hL.x)-.42,.02,(shL.z+hL.z)/2+.05),hL+(H.rotation_euler.to_matrix()@Vector((0,.01,.17))))
    wink=1.46<t; blink=.33<t<.43 or .92<t<.99
    for n in 'LR': shut=blink or (wink and n=='L'); [setattr(o,'hide_render',shut) for o in J['eye'+n].children_recursive]; [setattr(o,'hide_render',not shut) for o in J['shut'+n].children]
    for n,s in(('L',-1),('R',1)): J['pup'+n].location=(E((.5,0),(.62,.035),(.9,.035),(1.1,0)),0,E((0,-.05),(.3,-.05),(.5,0))); J['brow'+n].location.z=1.40+E((0,.07),(.3,.07),(.36,-.02),(.5,.03),(1.1,-.01),(1.36,.07),(3,.05))-(.075 if wink and n=='L' else 0); J['brow'+n].rotation_euler=rad(0,s*E((0,-14),(.4,8),(1.1,10),(1.36,-8)),0)
if __name__=='__main__':
    out,sm,th,F,fps=sys.argv[1],*map(int,sys.argv[2:6]); os.makedirs(out,exist_ok=True); s=reset(F,2.86,(.13,0,1.36),sm,elev=9,shadow=False); s.render.threads_mode='FIXED'; s.render.threads=th
    J=build(); N=46; fr=range(N) if sys.argv[6]=='all' else [] if sys.argv[6]=='part' else [int(x) for x in sys.argv[6:]]
    if sys.argv[6]=='part': k,n=int(sys.argv[7]),int(sys.argv[8]); fr=[i for i in range(5,N) if i%n==k]
    for i in fr: pose(J,i/fps); render(f'{out}/f{i:03d}.png')
