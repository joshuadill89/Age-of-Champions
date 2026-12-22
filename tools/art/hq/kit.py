"""Sculpt/render kit: numpy signed-distance sculpting -> Blender meshes -> Cycles sprites."""
import bpy, math, numpy as np, os
from mathutils import Vector, Euler, Matrix
from skimage import measure
V=lambda *a: np.array(a,dtype=np.float32)
# ---------- SDF primitives (P: (...,3)) ----------
def L(v): return np.sqrt((v*v).sum(-1))
def sphere(P,c,r): return L(P-V(*c))-r
def ell(P,c,r):
    q=(P-V(*c)); r=V(*r); k0=L(q/r); k1=L(q/(r*r)); return k0*(k0-1)/np.maximum(k1,1e-6)
def box(P,c,b,r=0.03,rot=None):
    q=P-V(*c)
    if rot is not None: q=q@np.array(Euler(rot).to_matrix(),dtype=np.float32)
    q=np.abs(q)-(V(*b)-r); return L(np.maximum(q,0))+np.minimum(q.max(-1),0)-r
def cap(P,a,b,ra,rb=None):
    rb=ra if rb is None else rb; a=V(*a); b=V(*b); ab=b-a
    h=np.clip(((P-a)@ab)/(ab@ab),0,1); return L(P-a-h[...,None]*ab)-(ra+(rb-ra)*h)
def cyl(P,c,r,h,rd=0.02,axis=2):
    q=P-V(*c); o=[i for i in range(3) if i!=axis]
    d=np.stack([np.sqrt(q[...,o[0]]**2+q[...,o[1]]**2)-r+rd,np.abs(q[...,axis])-h+rd],-1)
    return np.minimum(d.max(-1),0)+L(np.maximum(d,0))-rd
def torus(P,c,R,r,axis=2,sq=(1,1)):
    q=P-V(*c); o=[i for i in range(3) if i!=axis]
    d=np.sqrt((q[...,o[0]]/sq[0])**2+(q[...,o[1]]/sq[1])**2)-R; return np.sqrt(d*d+q[...,axis]**2)-r
def sell(P,c,r,n=3.0):  # superellipsoid (chunky rounded volume)
    q=np.abs(P-V(*c))/V(*r); return ((q**n).sum(-1)**(1/n)-1)*min(r)
def smin(a,b,k=0.08):
    h=np.clip(.5+.5*(b-a)/k,0,1); return b+(a-b)*h-k*h*(1-h)
def smax(a,b,k=0.03): return -smin(-a,-b,k)
def U(*d): 
    o=d[0]
    for x in d[1:]: o=np.minimum(o,x)
    return o
# ---------- materials ----------
_m={}
def srgb(h):
    h=h.lstrip('#'); c=[int(h[i:i+2],16)/255 for i in (0,2,4)]
    return tuple((x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4) for x in c)
def mat(name,col,rough=.55,metal=0.,grad=.35,spec=.4,emit=0,sss=0,edge=.35,dark=None,noise=0,nscale=6):
    """Painted-look material: AO tinted creases, worn bright edges, vertical gradient."""
    if name in _m: return _m[name]
    m=bpy.data.materials.new(name); m.use_nodes=True; nt=m.node_tree; N=nt.nodes; K=nt.links
    b=[n for n in N if n.type=='BSDF_PRINCIPLED'][0]; c=srgb(col)
    dk=srgb(dark) if dark else tuple(x*y for x,y in zip(c,(.34,.30,.48)))
    lt=tuple(min(1,x*1.35+.07) for x in c)
    def mix(fac,a,bb,mode='MIX'):
        n=N.new('ShaderNodeMix'); n.data_type='RGBA'; n.blend_type=mode
        s=[i for i in n.inputs if i.enabled]
        for sock,v in zip(s,(fac,a,bb)):
            if hasattr(v,'links') or hasattr(v,'is_output'): K.new(v,sock)
            else: sock.default_value=v if not isinstance(v,tuple) else (*v,1)
        return [o for o in n.outputs if o.enabled][0]
    def ramp(src,p0,p1,v0=0,v1=1):
        r=N.new('ShaderNodeMapRange'); K.new(src,r.inputs[0])
        for i,v in zip((1,2,3,4),(p0,p1,v0,v1)): r.inputs[i].default_value=v
        r.interpolation_type='SMOOTHSTEP'; return r.outputs[0]
    geo=N.new('ShaderNodeNewGeometry')
    col_out=c
    if noise:
        tc=N.new('ShaderNodeTexCoord'); ns=N.new('ShaderNodeTexNoise'); ns.inputs['Scale'].default_value=nscale; ns.inputs['Detail'].default_value=3
        K.new(tc.outputs['Object'],ns.inputs['Vector']); col_out=mix(ramp(ns.outputs[0],.4,.62,0,noise),c,dk)
    if grad:
        sx=N.new('ShaderNodeSeparateXYZ'); K.new(geo.outputs['Normal'],sx.inputs[0])
        col_out=mix(ramp(sx.outputs[2],.5,-.7,0,grad),col_out,dk)
    ao=N.new('ShaderNodeAmbientOcclusion'); ao.inputs['Distance'].default_value=.16; ao.samples=8
    col_out=mix(ramp(ao.outputs['AO'],.85,.35,0,.75),col_out,dk)
    if edge: col_out=mix(ramp(geo.outputs['Pointiness'],.51,.6,0,edge),col_out,lt)
    if isinstance(col_out,tuple): b.inputs['Base Color'].default_value=(*col_out,1)
    else: K.new(col_out,b.inputs['Base Color'])
    b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal
    b.inputs['Specular IOR Level'].default_value=spec
    if sss: b.inputs['Subsurface Weight'].default_value=sss; b.inputs['Subsurface Radius'].default_value=(.12,.05,.03); b.inputs['Subsurface Scale'].default_value=.3
    if emit: b.inputs['Emission Color'].default_value=(*c,1); b.inputs['Emission Strength'].default_value=emit
    _m[name]=m; return m
# ---------- objects ----------
def link(o,parent=None,loc=None):
    bpy.context.scene.collection.objects.link(o)
    if parent: o.parent=parent
    if loc: o.location=loc
    return o
def joint(name,parent=None,loc=(0,0,0)): return link(bpy.data.objects.new(name,None),parent,loc)
def sculpt(name,fn,lo,hi,m,parent=None,res=.018,loc=None,smooth=2):
    lo=np.array(lo,float); hi=np.array(hi,float)
    ax=[np.arange(lo[i],hi[i]+res,res,dtype=np.float32) for i in range(3)]
    P=np.stack(np.meshgrid(*ax,indexing='ij'),-1); D=fn(P)
    v,f,_,_=measure.marching_cubes(D,0,spacing=(res,)*3); v=v+lo
    me=bpy.data.meshes.new(name); me.from_pydata(v.tolist(),[],f[:,::-1].tolist()); me.update()
    me.polygons.foreach_set('use_smooth',[True]*len(me.polygons)); me.materials.append(m)
    o=link(bpy.data.objects.new(name,me),parent,loc)
    if smooth: s=o.modifiers.new('s','SMOOTH'); s.factor=.5; s.iterations=smooth
    return o
def mirror_x(fn): return lambda P: fn(np.concatenate([np.abs(P[...,:1]),P[...,1:]],-1))
def poly(name,verts,faces,m,parent=None,loc=None,sub=0,solid=0,bevel=0,smooth=True):
    me=bpy.data.meshes.new(name); me.from_pydata(verts,[],faces); me.update(); me.materials.append(m)
    if smooth: me.polygons.foreach_set('use_smooth',[True]*len(me.polygons))
    o=link(bpy.data.objects.new(name,me),parent,loc)
    if solid: s=o.modifiers.new('so','SOLIDIFY'); s.thickness=solid; s.offset=0
    if bevel: s=o.modifiers.new('b','BEVEL'); s.width=bevel; s.segments=3
    if sub: s=o.modifiers.new('su','SUBSURF'); s.levels=sub; s.render_levels=sub
    return o
# ---------- scene ----------
def light(name,typ,rot,energy,col,size=.3):
    l=bpy.data.lights.new(name,typ); l.energy=energy; l.color=col
    if typ=='SUN': l.angle=size
    o=link(bpy.data.objects.new(name,l)); o.rotation_euler=[math.radians(a) for a in rot]; return o
def reset(size=256,ortho=3.2,target=(0,0,.9),samples=40,shadow=True,elev=30,out=None):
    bpy.ops.wm.read_factory_settings(use_empty=True); _m.clear()
    s=bpy.context.scene; s.render.engine='CYCLES'; s.cycles.samples=samples
    s.cycles.use_adaptive_sampling=True; s.cycles.adaptive_threshold=.03
    s.cycles.use_denoising=True
    try: s.cycles.denoiser='OPENIMAGEDENOISE'
    except Exception as e: s.cycles.use_denoising=False; print('no denoise',e)
    s.cycles.max_bounces=4; s.render.film_transparent=True; s.render.use_persistent_data=True
    if isinstance(size,int): size=(size,size)
    s.render.resolution_x,s.render.resolution_y=size
    s.view_settings.view_transform='Standard'; s.view_settings.look='None'
    s.render.image_settings.file_format='PNG'; s.render.image_settings.color_mode='RGBA'
    w=bpy.data.worlds.new('w'); s.world=w; w.use_nodes=True
    bg=[n for n in w.node_tree.nodes if n.type=='BACKGROUND'][0]; bg.inputs[0].default_value=(.42,.56,.85,1); bg.inputs[1].default_value=.62
    cam=bpy.data.cameras.new('c'); cam.type='ORTHO'; cam.ortho_scale=ortho; cam.clip_end=200
    o=link(bpy.data.objects.new('cam',cam)); e=math.radians(elev); d=40
    o.location=Vector(target)+Vector((0,-d*math.cos(e),d*math.sin(e))); o.rotation_euler=(math.radians(90-elev),0,0); s.camera=o
    light('key','SUN',(42,-30,0),3.7,(1,.93,.80),.10)      # warm, from upper left/front
    light('rim','SUN',(-62,25,0),2.4,(.75,.88,1),.2).data.use_shadow=False        # cool back light
    if shadow:
        me=bpy.data.meshes.new('g'); me.from_pydata([(-9,-9,0),(9,-9,0),(9,9,0),(-9,9,0)],[],[(0,1,2,3)]); g=link(bpy.data.objects.new('ground',me)); g.is_shadow_catcher=True
    return s
def render(path): bpy.context.scene.render.filepath=os.path.abspath(path); bpy.ops.render.render(write_still=True)
# ---------- animation ----------
def rad(*a): return tuple(math.radians(x) for x in a)
def lerp(a,b,t): return a+(b-a)*t
def ease(t): return t*t*(3-2*t)
def keys(t,ks,e=ease):
    """ks: [(time, value|tuple)...] eased interpolation"""
    if t<=ks[0][0]: return ks[0][1]
    for (a,va),(b,vb) in zip(ks,ks[1:]):
        if t<=b:
            u=e((t-a)/(b-a)); 
            return tuple(lerp(x,y,u) for x,y in zip(va,vb)) if isinstance(va,tuple) else lerp(va,vb,u)
    return ks[-1][1]
