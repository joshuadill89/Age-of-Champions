import sys,importlib,json,time; from kit import *
from PIL import Image
# usage: anim.py name samples threads outdir anim:frames... ; frame 320px, 110 px/unit
name,samples,thr,out=sys.argv[1],int(sys.argv[2]),int(sys.argv[3]),sys.argv[4]; F=320; PPU=96 if name=='knight' else 110; os.makedirs(out,exist_ok=True)
m=importlib.import_module(name); up=.80 if name=='knight' else .60 # view centre height
s=reset(F,F/PPU,(0,0,up/math.cos(math.radians(30))),samples); s.render.threads_mode='FIXED'; s.render.threads=thr; J=m.build()
LEN={'knight':(.35,1.02),'goblin':(.35,.80),'villager':(.25,.62)}[name]; WIN={'knight':(.33,.60),'goblin':(.35,.56),'villager':(.39,.58)}[name]
def swoosh():
    mt=bpy.data.materials.new('sw'); mt.use_nodes=True; nt=mt.node_tree; N=nt.nodes; N.clear(); e=N.new('ShaderNodeEmission'); e.inputs[0].default_value=(1,.97,.85,1); e.inputs[1].default_value=1.15
    tr=N.new('ShaderNodeBsdfTransparent'); mx=N.new('ShaderNodeMixShader'); at=N.new('ShaderNodeAttribute'); at.attribute_name='a'; o=N.new('ShaderNodeOutputMaterial'); nt.links.new(at.outputs['Fac'],mx.inputs[0]); nt.links.new(tr.outputs[0],mx.inputs[1]); nt.links.new(e.outputs[0],mx.inputs[2]); nt.links.new(mx.outputs[0],o.inputs[0]); return mt
AIM={'knight':((-.50,-.30,.80),(-.66,-.10,.62)),'goblin':((-.60,-.30,.72),(-.52,.05,.85)),'villager':((-.52,-.30,.80),(-.60,-.15,.70))}[name]
def aim(a,t):
    S=J['sword']; S.rotation_mode='XYZ'; w=1. if a!='attack' else max(ease(max(0,1-t/.22)),ease(max(0,(t-.74)/.26)))
    if w<=0: return
    d=Vector(AIM[1 if a=='run' else 0]); f=(4*math.pi if a=='run' else 2*math.pi)*t; d=d+Vector((.05*math.sin(f),0,.07*math.sin(f+1)))
    bpy.context.view_layer.update(); l=(S.parent.matrix_world.to_3x3().inverted()@d).normalized(); q=Vector((0,-1,0)).rotation_difference(l); q0=S.rotation_euler.to_quaternion(); S.rotation_euler=q0.slerp(q,w).to_euler()
SW=None; swo=None
def trail(t):
    global swo,SW
    if swo: bpy.data.objects.remove(swo); swo=None
    if not(WIN[0]<t<WIN[1]+.14): return
    if SW is None: SW=swoosh()
    t1=min(t,WIN[1]); t0=max(WIN[0],t1-.15); fade=1-max(0,t-WIN[1])/.14; n=18; vs=[];al=[]
    for i in range(n+1):
        u=i/n; m.pose(J,'attack',lerp(t0,t1,u)); bpy.context.view_layer.update(); M=J['sword'].matrix_world
        for k in range(5): q=k/4; vs.append(tuple(M@Vector((0,-lerp(LEN[0],LEN[1],q),0)))); al.append(.85*fade*u**1.5*(.15+.85*q))
    swo=poly('sw',vs,[(i*5+k,i*5+k+1,(i+1)*5+k+1,(i+1)*5+k) for i in range(n) for k in range(4)],SW); a=swo.data.attributes.new('a','FLOAT','POINT'); a.data.foreach_set('value',al); swo.visible_shadow=False; swo.visible_glossy=False; swo.visible_diffuse=False
for spec in sys.argv[5:]:
    a,fr=spec.split(':'); fr=[float(x) for x in fr.split(',') if x] if ',' in fr else [i/int(fr) for i in range(int(fr))]; o=Image.new('RGBA',(F*len(fr),F)); t0=time.time()
    for i,t in enumerate(fr):
        if a=='attack': trail(t)
        m.pose(J,a,t); aim(a,t); p=f'{out}/_{name}.png'; render(p); im=np.array(Image.open(p)); al=im[...,3].astype(float); im[...,3]=np.clip((al-12)*255/243,0,255); im[im[...,3]==0]=0; o.paste(Image.fromarray(im),(i*F,0))
    if a=='attack' and swo: trail(9)
    o.save(f'{out}/{name}_{a}.png'); print(name,a,len(fr),round(time.time()-t0,1),flush=True)
