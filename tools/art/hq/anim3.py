"""Final frames for the cast.py characters: anim3.py <name> <samples> <threads> <outdir> anim:frames..."""
import sys,time; from kit import *; import cast; from PIL import Image
name,samples,thr,out=sys.argv[1],int(sys.argv[2]),int(sys.argv[3]),sys.argv[4]; F=320; os.makedirs(out,exist_ok=True)
PPU,UP=cast.VIEW.get(name,(96,.8)); s=reset(F,F/PPU,(0,0,UP/math.cos(math.radians(30))),samples); s.render.threads_mode='FIXED'; s.render.threads=thr; J=cast.build(name)
TR=cast.TRAIL.get(name,[]); mt=None; objs=[]
def trail(t):
    global mt
    for o in objs: bpy.data.objects.remove(o)
    objs.clear()
    for key,(l0,l1),(w0,w1) in TR:
        if not(w0<t<w1+.12): continue
        if mt is None:
            mt=bpy.data.materials.new('sw'); mt.use_nodes=True; nt=mt.node_tree; N=nt.nodes; N.clear(); e=N.new('ShaderNodeEmission'); e.inputs[0].default_value=(1,.97,.85,1); e.inputs[1].default_value=1.15
            tr=N.new('ShaderNodeBsdfTransparent'); mx=N.new('ShaderNodeMixShader'); at=N.new('ShaderNodeAttribute'); at.attribute_name='a'; o=N.new('ShaderNodeOutputMaterial'); nt.links.new(at.outputs['Fac'],mx.inputs[0]); nt.links.new(tr.outputs[0],mx.inputs[1]); nt.links.new(e.outputs[0],mx.inputs[2]); nt.links.new(mx.outputs[0],o.inputs[0])
        t1=min(t,w1); t0=max(w0,t1-.13); fade=1-max(0,t-w1)/.12; n=18; vs=[]; al=[]
        for i in range(n+1):
            u=i/n; cast.pose(J,A,lerp(t0,t1,u)); bpy.context.view_layer.update(); M=J[key].matrix_world
            for k in range(5): q=k/4; vs.append(tuple(M@Vector((0,-lerp(l0,l1,q),0)))); al.append(.85*fade*u**1.5*(.15+.85*q))
        o=poly('sw',vs,[(i*5+k,i*5+k+1,(i+1)*5+k+1,(i+1)*5+k) for i in range(n) for k in range(4)],mt); a=o.data.attributes.new('a','FLOAT','POINT'); a.data.foreach_set('value',al); o.visible_shadow=o.visible_glossy=o.visible_diffuse=False; objs.append(o)
for spec in sys.argv[5:]:
    a,n=spec.split(':'); n=int(n);  A=a; once=a in('attack','death'); o=Image.new('RGBA',(F*n,F)); t0=time.time()
    for i in range(n):
        t=i/n if a!='death' else i/(n-1)
        if a=='attack' or a.startswith('hit'): trail(t)
        cast.pose(J,a,t); p=f'{out}/_{name}.png'; render(p); im=np.array(Image.open(p)); al=im[...,3].astype(float); im[...,3]=np.clip((al-12)*255/243,0,255); im[im[...,3]==0]=0; o.paste(Image.fromarray(im),(i*F,0))
    if a=='attack' or a.startswith('hit'): trail(9)
    o.save(f'{out}/{name}_{a}.png'); print('DONE',name,a,n,round(time.time()-t0,1),flush=True)
os.remove(f'{out}/_{name}.png')
